extends RefCounted
## district_lighting.gd – WOHLSTAND UND LICHT JE STADTTEIL: Ärmere Viertel leuchten weniger (Nutzerwunsch 2026-10-08).
##   * STRASSENLATERNEN: Ein Teil ist ausgefallen (dunkler Kopf, kein Lichtkegel), ein Teil flackert. Anteile aus
##     district_decay.gd ("lamps" = Anteil, der brennt, "flicker" = Anteil der brennenden, der flackert).
##   * NEONREKLAME: Schilder, Streifen, Ausleger, Bildschirme, Litfaßsäulen und ihre Lichter. Im Slum fällt der größte
##     Teil weg, was bleibt, ist gedimmt und flackert teilweise ("neon" in den Profilen).
##   * Fensterlicht und Fahrbahnmarkierungen laufen im Shader über die Stadtteil-Karte (grime.gdshaderinc, Karte C).
##
## RNG-INVARIANZ: Die Stadt hängt an EINEM Zufallsstrom. Reklame wird deshalb wie bisher GEBAUT (alle Würfe fallen wie
## immer) und erst danach verworfen (queue_free, NIE free() – siehe advertising_builder.facade_screen) oder gedimmt.
## Die Entscheidungen selbst kommen aus einem Ortshash, nicht aus dem Stadt-RNG: dieselbe Stelle gibt immer dasselbe Ergebnis.

const Config = preload("res://scripts/config.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")

const LAMP_OK := 0
const LAMP_FLICKER := 1
const LAMP_DEAD := 2


## Zahl in [0, 1) aus einer Position (auf 25 cm gerundet) und einem Salz. Ganzzahl-Hash statt sin() auf Fließkommazahlen:
## Die regelmäßigen Laternenpositionen (±14,8 m, ±29,6 m) streuten mit dem sin-Hash sichtbar schlecht (alle acht Laternen
## eines Slum-Blocks fielen auf kleine Werte, keine fiel aus).
static func hash01(at: Vector3, salt: float) -> float:
	var h := hash(Vector3i(roundi(at.x * 4.0), roundi(salt * 7.0), roundi(at.z * 4.0)))
	return float(h & 0xFFFFFF) / 16777216.0


## Zustand der Laterne an dieser Stelle: LAMP_OK, LAMP_FLICKER oder LAMP_DEAD
static func lamp_state(pos: Vector3) -> int:
	if not Config.DISTRICT_LIGHTING:
		return LAMP_OK
	var profile := DistrictDecay.profile_at(pos)
	if hash01(pos, 5.0) >= float(profile["lamps"]):
		return LAMP_DEAD
	if hash01(pos, 6.0) < float(profile["flicker"]):
		return LAMP_FLICKER
	return LAMP_OK


## Lichtstärke einer brennenden Laterne: arme Viertel sind auch bei den intakten Lampen etwas schwächer
static func lamp_energy_scale(pos: Vector3) -> float:
	if not Config.DISTRICT_LIGHTING:
		return 1.0
	return lerpf(0.7, 1.0, clampf(float(DistrictDecay.profile_at(pos)["lamps"]), 0.0, 1.0))


## Neon-Faktor an einer Weltstelle (1 = unverändert, 0,3 = Slum)
static func neon_factor(at: Vector3) -> float:
	if not Config.DISTRICT_LIGHTING:
		return 1.0
	return float(DistrictDecay.profile_at(at)["neon"])


## Reklame, die UNTER parent seit dem Kindindex first entstanden ist (die Kinder ab first), im armen Viertel verwerfen
## oder dimmen. at = Weltstelle der Reklame, serial = laufende Nummer des Aufrufs (zwei Schilder an einem Haus würfeln
## verschieden), materials = MaterialLibrary, lights = LightAnimator (darf null sein: dann flackert nichts).
## Rückgabe: true, wenn die Reklame verworfen wurde.
static func dim_new(parent: Node, first: int, at: Vector3, serial: int, materials, lights) -> bool:
	var factor := neon_factor(at)
	if factor >= 0.98 or parent.get_child_count() <= first:
		return false
	var roll := hash01(Vector3(at.x + float(serial) * 1.37, at.y, at.z + float(serial) * 0.71), 91.0)
	var fresh := parent.get_children().slice(first)
	if roll < clampf(1.0 - factor, 0.0, 0.85):
		for node: Node in fresh:
			parent.remove_child(node)
			node.queue_free()   # NIE free(): synchroner Render-Sync je Aufruf mitten im Stadtbau
		return true
	var dim := lerpf(0.55, 1.0, clampf(factor, 0.0, 1.0))
	var flicker := clampf((1.0 - factor) * 0.6, 0.0, 0.5)
	var counter := [0]
	for node: Node in fresh:
		_dim_tree(node, dim, flicker, at, serial, counter, materials, lights)
	return false


static func _dim_tree(node: Node, dim: float, flicker: float, at: Vector3, serial: int, counter: Array, materials, lights) -> void:
	if node is GeometryInstance3D:
		var mat: Variant = (node as GeometryInstance3D).material_override
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled and materials != null:
			var std := mat as StandardMaterial3D
			(node as GeometryInstance3D).material_override = materials.emissive(std.emission, std.emission_energy_multiplier * dim)
	if node is Label3D:
		var label := node as Label3D
		label.modulate = Color(label.modulate.r * dim, label.modulate.g * dim, label.modulate.b * dim, label.modulate.a)
	elif node is Light3D:
		var light := node as Light3D
		light.light_energy *= dim
		counter[0] += 1
		var pick := hash01(Vector3(at.x + float(serial) * 0.37 + float(counter[0]), at.y, at.z), 93.0)
		if lights != null and pick < flicker:
			lights.add_flicker(light)
	for child in node.get_children():
		_dim_tree(child, dim, flicker, at, serial, counter, materials, lights)
