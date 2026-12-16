extends RefCounted
## build_context.gd – Gemeinsames Werkzeug für alle Builder: Zufall, Materialien, Licht-Animation.
## Alle Builder ziehen ihre Zufallszahlen aus demselben RNG -> die Stadt ist reproduzierbar.

const Config = preload("res://scripts/config.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const LightAnimator = preload("res://scripts/effects/light_animator.gd")

var rng: RandomNumberGenerator
var materials: MaterialLibrary
var lights: LightAnimator
## BuildingInteriors (begehbare Gebäude). Untypisiert, um zyklische preloads zu vermeiden;
## wird vom CityBuilder gesetzt, sobald die Navigation existiert.
var interiors
## Viertel, in dem gerade gebaut wird (Eintrag aus districts.gd): prägt Neonfarben, Fassaden und Bauhöhen.
## Leer = keine Vorgaben (z. B. Figuren, Autos).
## Stellplätze der Parkplätze in der Stadt: {"pos": Vector3, "yaw": float}. Der Stadtbau sammelt sie,
## main.gd füllt sie NACH dem Aufbau mit abgestellten Wagen (der Verkehr entsteht erst danach).
var parking_spots: Array[Dictionary] = []
var district: Dictionary = {}
## Wo welcher Bautyp steht (type_key -> Array[Vector3] Fußpunkte). building_builder trägt jedes Haus mit Bautyp
## ein, BEVOR seine Werbung entsteht; Plakate "in der Nähe von …" (ad_posters.gd "near_types") fragen hier.
## Es zählt, was bis dahin gebaut ist – das eigene Haus und die Blöcke davor.
var type_spots := {}
## Gebaute Häuser nach Rasterzelle (BODY_CELL): Vector2i -> Array[Node3D]. Für das Räumen vor Riesenwänden
## über Hausgrenzen hinweg (advertising_builder.clear_mega_neighbours).
var body_grid := {}
const BODY_CELL := 40.0
## Wo welches Werbebild schon hängt (Rasterzelle -> Array von [Vector3, int]): advertising_builder.image_for
## meidet dasselbe Motiv im Umkreis (Config.IMAGE_REPEAT_RADIUS) – sonst stand dieselbe Dose dreimal im Bild.
var image_grid := {}
## BESITZER DER EINTRÄGE (freie Karten, freeform/house_builder.gd): Der Editor baut dort einzelne Häuser ab und neu.
## Ohne Buchführung blieben ihre alten Einträge in type_spots, body_grid und image_grid stehen – das nächste Haus
## daneben mied dann Motive und Plakate eines Hauses, das es gar nicht mehr gibt, und sähe im Editor anders aus
## als nach F5. begin_owner(id) … end_owner() merkt sich, was dazwischen eingetragen wird; forget_owner(id) nimmt
## genau das wieder heraus. Die Rasterstadt ruft begin_owner nie auf: _owner bleibt leer, nichts wird gemerkt.
var _owner := ""
var _owned := {}   # Besitzer-ID -> Array von [Art, Schlüssel, Wert]


func _init(p_rng: RandomNumberGenerator, p_materials: MaterialLibrary, p_lights: LightAnimator) -> void:
	rng = p_rng
	materials = p_materials
	lights = p_lights


## Ab jetzt gehört jeder Eintrag (note_type, note_body, note_image) dem Besitzer id – bis end_owner().
func begin_owner(id: String) -> void:
	_owner = id


func end_owner() -> void:
	_owner = ""


## Alle Einträge des Besitzers id wieder entfernen (Haus im Editor abgerissen oder neu gebaut).
func forget_owner(id: String) -> void:
	var list: Array = _owned.get(id, [])
	_owned.erase(id)
	for record: Array in list:
		var bucket: Variant = null
		match String(record[0]):
			"type":
				bucket = type_spots.get(record[1])
			"body":
				bucket = body_grid.get(record[1])
			"image":
				bucket = image_grid.get(record[1])
		if bucket is Array:
			(bucket as Array).erase(record[2])


func _remember(kind: String, key: Variant, value: Variant) -> void:
	if not _owned.has(_owner):
		_owned[_owner] = []
	_owned[_owner].append([kind, key, value])


func note_type(type_key: String, at: Vector3) -> void:
	if type_key.is_empty():
		return
	if not type_spots.has(type_key):
		type_spots[type_key] = []
	type_spots[type_key].append(at)
	if _owner != "":
		_remember("type", type_key, at)


## Steht eines dieser Bautypen im Umkreis (waagerecht gemessen)?
func near_type(types: Array, at: Vector3, radius: float) -> bool:
	var limit := radius * radius
	for type_key in types:
		for spot: Vector3 in type_spots.get(type_key, []):
			if Vector2(spot.x - at.x, spot.z - at.z).length_squared() <= limit:
				return true
	return false


func note_body(body: Node3D, at: Vector3) -> void:
	var cell := Vector2i(floori(at.x / BODY_CELL), floori(at.z / BODY_CELL))
	if not body_grid.has(cell):
		body_grid[cell] = []
	body_grid[cell].append(body)
	if _owner != "":
		_remember("body", cell, body)


## Häuser aus den Rasterzellen um at (3 x 3 Zellen = mindestens BODY_CELL in jede Richtung).
func bodies_near(at: Vector3) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var center := Vector2i(floori(at.x / BODY_CELL), floori(at.z / BODY_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for body in body_grid.get(center + Vector2i(dx, dz), []):
				if is_instance_valid(body):
					result.append(body)
	return result


func note_image(pick: int, at: Vector3) -> void:
	var cell := Vector2i(floori(at.x / BODY_CELL), floori(at.z / BODY_CELL))
	if not image_grid.has(cell):
		image_grid[cell] = []
	var entry := [at, pick]
	image_grid[cell].append(entry)
	if _owner != "":
		_remember("image", cell, entry)


## Hängt dieses Bild schon im Umkreis (waagerecht, radius <= BODY_CELL)?
func image_near(pick: int, at: Vector3, radius: float) -> bool:
	var center := Vector2i(floori(at.x / BODY_CELL), floori(at.z / BODY_CELL))
	var limit := radius * radius
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for entry in image_grid.get(center + Vector2i(dx, dz), []):
				var spot: Vector3 = entry[0]
				if int(entry[1]) == pick and Vector2(spot.x - at.x, spot.z - at.z).length_squared() <= limit:
					return true
	return false


## Zufälliges Element aus einer Liste.
func pick(options: Array) -> Variant:
	return options[rng.randi() % options.size()]


## Neonfarbe – aus der Palette des aktuellen Viertels, sonst aus allen.
func pick_neon() -> Color:
	return pick(district.get("neon", Config.NEON_COLORS))


## Fassade – aus dem Vorrat des aktuellen Viertels, sonst irgendeine.
func pick_facade() -> ShaderMaterial:
	var pool: Array = district.get("facades", [])
	if pool.is_empty():
		return pick(materials.facades)
	return materials.facades[int(pick(pool)) % materials.facades.size()]


## Texte für Leuchtschilder bzw. senkrechte Ausleger – das Viertel kann eigene vorgeben (Rotlichtviertel).
func sign_texts() -> Array:
	return district.get("sign_texts", Config.SIGN_TEXTS)


func blade_texts() -> Array:
	return district.get("blade_texts", Config.BLADE_TEXTS)


## Motive für Bildschirme (key "screen_contents") bzw. Projektionen ("projection_contents"); sonst die Vorgabe.
func contents(key: String, fallback: Array) -> Array:
	return district.get(key, fallback)


## Wie viel dichter die Werbung im aktuellen Viertel hängt: 0 = normal, 1 = an jeder möglichen Stelle.
func ad_boost() -> float:
	return district.get("ads", 0.0)


## Bauhöhen-Faktor des aktuellen Viertels (Finanzviertel hoch, Slums niedrig).
func height_scale() -> float:
	return district.get("height", 1.0)


## Breitenfaktor des Viertels. Bis hierher skalierte "height" NUR die Höhe – das Finanzviertel (1,45)
## machte seine Türme also höher auf demselben schmalen Fuß und war damit ausgerechnet das Viertel mit
## den dünnsten Häusern. Die Breite zieht jetzt gedämpft mit (55 % des Höhenzuwachses): ein hohes
## Viertel wird spürbar breiter, bleibt aber schlanker als ein niedriges.
func width_scale() -> float:
	return 1.0 + (float(district.get("height", 1.0)) - 1.0) * 0.55
