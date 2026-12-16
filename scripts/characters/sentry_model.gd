extends RefCounted
## sentry_model.gd – Modell des AUFGESTELLTEN Cerberus IFF (Nutzerwunsch 2026-10-19: „Cerberus IFF verbessern. Grafisch aufmotzen.“).
## Vorher stand das Gürtelmodell (weapon_model._model_cerberus_iff, eine Handvoll Kästchen) fünffach vergrößert auf der Straße. Das
## Gürtelmodell bleibt für Hand und Inventar; aufgestellt steht jetzt ein eigener Wachroboter, rund 1,4 m hoch (Antenne 1,7 m), im
## Stil der Figuren und der Miliz-Spinne: glatte Lofts aus Querschnitten (figure_meshes.gd), Panzerplatten über character() (nachts
## lesbar, Eigenleuchten unter der Glow-Schwelle), schwarze Gelenke, Kleinteile in wenige Meshes je bewegtem Teil eingebacken.
## Hier stehen nur Bau und Pose, kein Spielzustand: Aufbau, Zielen, Feuern und Abbau macht sentries.gd über die Knoten im Rückgabewert.
##
## AUFBAU (Ursprung = Boden unter der Nabe, vorn = -Z):
##   root
##     Body          – Nabe (Dreipass: je Bein ein Wulst) mit Ladungsring auf dem Deckel. Hebt und senkt sich mit den Beinen
##                     (body_lift): eingeklappt liegt die Nabe auf dem Boden, ausgeklappt stemmen die Füße sie hoch.
##       Leg0..2     – Drehpunkt an der Hüfte, lokal -Z = nach außen; Klappwinkel um lokales X (0 = steht, LEG_FOLD = eingeklappt,
##                     die Beine stehen dann wie eine geschlossene Klaue nach oben)
##       Mast        – Außenrohr auf dem Deckel
##         Lift      – Teleskop, fährt beim Aufbau LIFT_UP hoch
##           Yaw     – Drehlager und Hals (Gieren)
##             Pitch – Kopf (Nicken): Panzerschale mit Kamm, rotes Sensorauge (eigenes Material + Licht), Status-LEDs und
##                     Antennenspitze (eigenes Material), IFF-Streifen in der Farbe der Seite, Antenne
##               BarrelL / BarrelR – Doppel-Pulslaser: Mantel, Lauf, Kühlrippen (eigenes Hitze-Material), Mündungsbremse.
##                     Rückstoß entlang lokal +Z (sentries.gd), die Marke "Muzzle" sitzt vor der Mündung.
## Zusammen 24 Draw Calls und ein Licht je Turm; Schatten werfen nur Nabe, Beine, Mast, Hals und Kopfschale.
##
## WARUM SO:
##   - Aus der 40-Grad-Kamera sieht man vor allem den KOPF von oben: Darum trägt er einen Panzerkamm, zwei leuchtende IFF-Streifen
##     (Freund oder Feind auf einen Blick: Farbe der Spielerfraktion bzw. Feindrot) und hinten drei Status-LEDs. Der Ladungsring
##     liegt auf dem Nabendeckel – der Kopf sitzt einen halben Meter höher und verdeckt ihn nicht.
##   - Die Nabe ist kein Zylinder, sondern ein Dreipass (figure_meshes-Falten, folds 3): Je Bein ein Wulst, aus dem die Hüfte kommt.
##   - Die Beine haben einen Kniebuckel nach oben und einen Hydraulikkolben darunter – eingeklappt bilden sie eine Klaue um den
##     gesenkten Kopf, beim Ausklappen schwingen sie herab, setzen auf und drücken die Nabe hoch.
##   - Eigener Mesh-Cache mit release() (sentries._exit_tree) statt dem von figure_meshes, der nie geleert wird.

const FM = preload("res://scripts/characters/figure_meshes.gd")
const Config = preload("res://scripts/config.gd")

# --- Maße (sentries.gd liest sie über den Preload) ---
const HUB_BOTTOM := 0.27
const HUB_TOP := 0.53
const HIP_R := 0.2                         # Hüften: so weit von der Mitte ...
const HIP_Y := 0.4                         # ... auf dieser Höhe (stehend)
## Beine: vorn rechts, hinten, vorn links (FM-Winkel: 0 = vorn -Z, 90° = rechts +X). Hinten eins, vorn zwei: Der Lauf hat freie Bahn.
const LEG_ANGLES := [PI / 3.0, PI, PI * 5.0 / 3.0]
const KNEE := Vector3(0.0, 0.07, -0.3)     # Bein-lokal: Knie über der Linie Hüfte–Fuß (Insektenbein)
const ANKLE := Vector3(0.0, -0.33, -0.52)
const FOOT := Vector3(0.0, -0.385, -0.54)  # Mitte der Fußplatte
const FOOT_LOW := -0.4                     # Unterkante der Fußplatte = Boden, wenn die Hüfte auf HIP_Y steht
const LEG_FOLD := 1.6                      # Klappwinkel eingeklappt (rad, um lokales X)
const DROP := 0.25                         # eingeklappt liegt die Nabe so viel tiefer (Unterkante knapp über dem Boden)
const LIFT_UP := 0.24                      # Hub des Teleskops
const YAW_Y := 0.245                       # Drehlager über dem Mastfuß (Lift-lokal)
const PITCH_Y := 0.1                       # Nickachse über dem Drehlager (Yaw-lokal)
const HEAD_Y := 0.115                      # Kopfmitte über der Nickachse (Pitch-lokal)
const EYE_POS := Vector3(0.0, 0.115, -0.33)   # Sensorauge (Pitch-lokal)
const BARREL_X := 0.19                     # Läufe links/rechts am Kopf
const BARREL_Y := 0.1
const MUZZLE_Z := -0.63
const GAUGE_SEGMENTS := 12                 # Ladungsring: so viele Felder
const GAUGE_R := Vector2(0.1, 0.15)        # innen/außen
const GAUGE_GAP := 0.09                    # rad zwischen zwei Feldern
const VIEW_RANGE := 160.0                  # Sichtweite aller Teile
const VIEW_MARGIN := 8.0

# --- Farben (character() hellt auf und gibt Eigenleuchten dazu) ---
const PLATE_COLOR := Color(0.34, 0.36, 0.41)
const JOINT_COLOR := Color(0.07, 0.07, 0.08)
const STEEL_COLOR := Color(0.5, 0.52, 0.57)
const HEAT_COLD := Color(0.16, 0.08, 0.06)   # Kühlrippen kalt: dunkles Kupfer
const CHARRED_COLOR := Color(0.045, 0.04, 0.04)
## Leuchtenergien nach der Faustregel der Bildkette (look-lighting-pipeline): kleine Teile 2–4, nichts Großes über 2.
const STRIPE_GLOW := 1.6
const GAUGE_GLOW := 2.2
const GAUGE_DIM_GLOW := 0.3
const LIGHT_RANGE := 3.0

## Loft-Achse drehen wie in spider_model.gd: FM.sheet loftet entlang +Y, Z_LOFT legt Loft-Y auf +Z.
const Z_LOFT := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO)

static var _cache := {}


## Statische Meshes freigeben (sentries._exit_tree), sonst meldet Godot beim Beenden Lecks.
static func release() -> void:
	_cache.clear()


# ==============================================================================
#  BAU
# ==============================================================================

## Baut einen Turm in der Aufstellpose (eingeklappt, siehe pose). mats = MaterialLibrary (deren Materialien werden nie verändert);
## side_color = IFF-Farbe der Seite (Streifen, Ladungsring), eye_color = Farbe von Auge und Laser.
## Rückgabe: root, body, legs (Array der Hüft-Drehpunkte), mast, lift, yaw, pitch, barrels, muzzles, eye_mat, led_mat, heat_mat,
## gauge_lit, gauge_dim, stripes, light, meshes (alle MeshInstance3D).
static func build(mats, side_color: Color, eye_color: Color) -> Dictionary:
	var plate: Material = mats.character(PLATE_COLOR, 0.42, 0.55)
	var joint: Material = mats.character(JOINT_COLOR, 0.5, 0.6)
	var steel: Material = mats.character(STEEL_COLOR, 0.3, 0.85)
	var stripe: Material = mats.emissive(side_color, STRIPE_GLOW)
	var gauge_on: Material = mats.emissive(side_color, GAUGE_GLOW)
	var gauge_off: Material = mats.emissive(side_color.darkened(0.35), GAUGE_DIM_GLOW)
	# Eigene Materialien je Turm (werden laufend verändert – NIE eins aus der Bibliothek, die sind geteilt)
	var eye_mat := own_emissive(eye_color, 0.0)
	var led_mat := own_emissive(Color(0.25, 1.0, 0.45), 0.0)
	var heat_mat := own_emissive(Color(1.0, 0.3, 0.08), 0.0)
	heat_mat.albedo_color = HEAT_COLD
	heat_mat.metallic = 0.7
	heat_mat.roughness = 0.35

	var meshes: Array[MeshInstance3D] = []
	var root := Node3D.new()
	root.name = "Sentry"
	var body := _node(root, "Body", Vector3.ZERO)
	_part(body, _hub_mesh(), plate, true, meshes, "Hub")
	_part(body, _hub_dark_mesh(), joint, false, meshes, "HubDark")
	var gauge_lit := _part(body, gauge_mesh(0, GAUGE_SEGMENTS), gauge_on, false, meshes, "GaugeLit")
	var gauge_dim := _part(body, gauge_mesh(0, GAUGE_SEGMENTS), gauge_off, false, meshes, "GaugeDim")
	gauge_dim.visible = false

	var legs: Array[Node3D] = []
	var leg_plate := _leg_mesh()
	var leg_dark := _leg_dark_mesh()
	for k in LEG_ANGLES.size():
		var a: float = LEG_ANGLES[k]
		var hip := _node(body, "Leg%d" % k, Vector3(sin(a) * HIP_R, HIP_Y, -cos(a) * HIP_R))
		_part(hip, leg_plate, plate, true, meshes, "Plate")
		_part(hip, leg_dark, joint, false, meshes, "Joint")
		legs.append(hip)

	var mast := _node(body, "Mast", Vector3(0.0, HUB_TOP, 0.0))
	_part(mast, _mast_mesh(), joint, true, meshes, "Tube")
	var lift := _node(mast, "Lift", Vector3.ZERO)
	_part(lift, _lift_mesh(), steel, false, meshes, "Inner")
	var yaw := _node(lift, "Yaw", Vector3(0.0, YAW_Y, 0.0))
	_part(yaw, _neck_mesh(), joint, true, meshes, "Neck")
	var pitch := _node(yaw, "Pitch", Vector3(0.0, PITCH_Y, 0.0))
	_part(pitch, _head_mesh(), plate, true, meshes, "Shell")
	_part(pitch, _head_dark_mesh(), joint, false, meshes, "Details")
	_part(pitch, _eye_mesh(), eye_mat, false, meshes, "Eye")
	_part(pitch, _led_mesh(), led_mat, false, meshes, "Leds")
	var stripes := _part(pitch, _stripe_mesh(), stripe, false, meshes, "Stripes")

	var barrels: Array[Node3D] = []
	var muzzles: Array[Node3D] = []
	var barrel_dark := _barrel_dark_mesh()
	var barrel_steel := _barrel_steel_mesh()
	var barrel_heat := _barrel_heat_mesh()
	for side: float in [-1.0, 1.0]:
		var barrel := _node(pitch, "BarrelL" if side < 0.0 else "BarrelR", Vector3(side * BARREL_X, BARREL_Y, 0.0))
		_part(barrel, barrel_dark, joint, false, meshes, "Shroud")
		_part(barrel, barrel_steel, steel, false, meshes, "Tube")
		_part(barrel, barrel_heat, heat_mat, false, meshes, "Coil")
		barrels.append(barrel)
		muzzles.append(_node(barrel, "Muzzle", Vector3(0.0, 0.0, MUZZLE_Z)))

	# Augenlicht: färbt den Boden vor dem Turm rot (nachts sieht man, wohin er schaut). Kein Schatten, wenig Nebel.
	var light := OmniLight3D.new()
	light.name = "EyeLight"
	light.light_color = eye_color
	light.light_energy = 0.0
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 0.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = VIEW_RANGE - 60.0
	light.distance_fade_length = 30.0
	light.position = EYE_POS + Vector3(0.0, 0.0, -0.18)
	light.visible = false
	pitch.add_child(light)

	var model := {"root": root, "body": body, "legs": legs, "mast": mast, "lift": lift, "yaw": yaw, "pitch": pitch,
		"barrels": barrels, "muzzles": muzzles, "eye_mat": eye_mat, "led_mat": led_mat, "heat_mat": heat_mat,
		"gauge_lit": gauge_lit, "gauge_dim": gauge_dim, "stripes": stripes, "light": light, "meshes": meshes}
	pose(model, LEG_FOLD, 0.0, 0.0, -0.6)
	return model


## Leuchtmaterial NUR für diesen Turm (Auge, LEDs, Hitze): wie material_library.emissive, aber nie aus dem Cache.
static func own_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


static func _node(parent: Node3D, node_name: String, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = pos
	parent.add_child(node)
	return node


static func _part(parent: Node3D, mesh: Mesh, mat: Material, shadow: bool, meshes: Array[MeshInstance3D],
		part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bewegte Teile gehören nicht in die globale Beleuchtung (SDFGI würde jede Bewegung nachrechnen)
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = VIEW_RANGE
	part.visibility_range_end_margin = VIEW_MARGIN
	parent.add_child(part)
	meshes.append(part)
	return part


# ==============================================================================
#  POSE
# ==============================================================================

## Ganze Pose auf einmal: Klappwinkel aller Beine (die Nabe hebt sich passend, body_lift), Teleskop, Gieren (relativ zu root) und
## Nicken des Kopfes.
static func pose(model: Dictionary, fold: float, lift: float, yaw_local: float, pitch: float) -> void:
	var legs: Array = model["legs"]
	for k in legs.size():
		pose_leg(model, k, fold)
	(model["body"] as Node3D).position.y = body_lift(fold)
	(model["lift"] as Node3D).position.y = lift
	(model["yaw"] as Node3D).rotation.y = yaw_local
	(model["pitch"] as Node3D).rotation.x = pitch


## Ein Bein: Gieren nach außen (lokal -Z zeigt in Richtung LEG_ANGLES), Klappen um lokales X.
static func pose_leg(model: Dictionary, k: int, fold: float) -> void:
	var legs: Array = model["legs"]
	var a: float = LEG_ANGLES[k]
	(legs[k] as Node3D).basis = Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, fold)


## Höhe der Nabe (Body.y) zum Klappwinkel: Die Füße stehen auf dem Boden, bis die Nabe ganz unten liegt (-DROP). So drücken
## die ausschwingenden Beine den Rumpf sichtbar hoch, statt dass er schwebt oder die Füße im Asphalt stecken. Schwingen die
## Beine beim Einrasten über die Ruhelage hinaus (negativer Winkel), federt der Rumpf kurz darüber (bis BOB_MAX).
const BOB_MAX := 0.1
static func body_lift(fold: float) -> float:
	var foot_y := FOOT_LOW * cos(fold) - FOOT.z * sin(fold)   # Fußhöhe unter der Hüfte bei diesem Winkel
	return clampf(-foot_y - HIP_Y, -DROP, BOB_MAX)


## Ladungsring: lit Felder leuchten, der Rest glimmt in der dunklen Fassung. Meshes je Bereich gecacht (höchstens 2 × 13).
static func set_gauge(model: Dictionary, lit: int) -> void:
	lit = clampi(lit, 0, GAUGE_SEGMENTS)
	if int(model.get("gauge_shown", -1)) == lit:
		return
	model["gauge_shown"] = lit
	var on: MeshInstance3D = model["gauge_lit"]
	var off: MeshInstance3D = model["gauge_dim"]
	on.visible = lit > 0
	if lit > 0:
		on.mesh = gauge_mesh(0, lit)
	off.visible = lit < GAUGE_SEGMENTS
	if lit < GAUGE_SEGMENTS:
		off.mesh = gauge_mesh(lit, GAUGE_SEGMENTS)


## WRACK: alles verkohlt (ein dunkles Material für alle Teile), Licht aus.
static func char_model(model: Dictionary, mats) -> void:
	var charred: Material = mats.make(CHARRED_COLOR, 0.95, 0.1)
	for part: MeshInstance3D in model["meshes"]:
		if is_instance_valid(part):
			part.material_override = charred
	var light: OmniLight3D = model["light"]
	if is_instance_valid(light):
		light.visible = false


# ==============================================================================
#  MESHES
# ==============================================================================

## Mehrere Flächen zu EINEM Mesh mit einer Fläche (material_override fürs Wrack) und Detailstufen, im eigenen Cache.
static func _mesh(key: String, sheets: Array) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for part: Dictionary in sheets:
		var offset := vertices.size()
		vertices.append_array(part["v"])
		normals.append_array(part["n"])
		var part_indices: PackedInt32Array = part["i"]
		if offset == 0:
			indices.append_array(part_indices)
		else:
			for index in part_indices:
				indices.append(index + offset)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var mesh := importer.get_mesh()
	_cache[key] = mesh
	return mesh


## Loft entlang der Z-Achse (wie spider_model._zloft): Querschnitte [z, halbe Breite (X), halbe Höhe (Y), Mitte Y, Eckigkeit].
static func _zloft(rings: Array) -> Dictionary:
	var loft := []
	for ring: Array in rings:
		var entry := [ring[0], ring[1], ring[2], -float(ring[3]) if ring.size() > 3 else 0.0]
		if ring.size() > 4:
			entry.append(ring[4])
		loft.append(entry)
	return FM.transformed(FM.sheet(loft), Z_LOFT)


## Fläche, die entlang +Y gebaut ist (Ursprung unten), so legen, dass +Y von from nach to zeigt. side: lokales X liegt so nah wie
## möglich daran (Breite des Querschnitts), lokales Z = X × Y (Tiefe).
static func _along(part: Dictionary, from: Vector3, to: Vector3, side: Vector3) -> Dictionary:
	var y := (to - from).normalized()
	var x := side - y * side.dot(y)
	if x.length_squared() < 1e-6:
		x = Vector3.BACK - y * Vector3.BACK.dot(y)
	x = x.normalized()
	var z := x.cross(y)
	return FM.transformed(part, Transform3D(Basis(x, y, z), from))


## Strebe von from nach to. profile: [[Anteil 0..1 der Länge, halbe Breite, halbe Tiefe, Eckigkeit], ...], beide Enden flach zu.
static func _strut(from: Vector3, to: Vector3, profile: Array, side: Vector3) -> Dictionary:
	var length := from.distance_to(to)
	var rings := []
	for p: Array in profile:
		rings.append([float(p[0]) * length, p[1], p[2], 0.0, p[3] if p.size() > 3 else 2.0])
	return _along(FM.sheet(rings, 0.0, 360.0, true, true), from, to, side)


## Runder Stab (Achse, Kolben, Antenne): Radius r0 am Anfang, r1 am Ende.
static func _rod(from: Vector3, to: Vector3, r0: float, r1: float, side := Vector3.RIGHT) -> Dictionary:
	return _strut(from, to, [[0.0, r0, r0, 2.0], [1.0, r1, r1, 2.0]], side)


## Kurzer Ring entlang Z (Kühlrippe, Mündung) bei z, Radius r, Dicke thick.
static func _zring(z: float, r: float, thick: float, cy := 0.0) -> Dictionary:
	var h := thick * 0.5
	return _zloft([[z - h - 0.002, 0.002, 0.002, cy], [z - h, r, r, cy, 2.0], [z + h, r, r, cy, 2.0], [z + h + 0.002, 0.002, 0.002, cy]])


## Harte Flächen (Quader, Ringsegmente) mit eigenen Normalen: Dreieck mit vorgegebener Außennormale. Umlaufsinn wie
## figure_meshes (Godot: Vorderseite im Uhrzeigersinn, die Rechte-Hand-Normale des Dreiecks zeigt nach innen).
static func _tri(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3) -> void:
	var base := v.size()
	v.append(a)
	v.append(b)
	v.append(c)
	n.append(normal)
	n.append(normal)
	n.append(normal)
	if (b - a).cross(c - a).dot(normal) > 0.0:
		idx.append_array(PackedInt32Array([base, base + 2, base + 1]))
	else:
		idx.append_array(PackedInt32Array([base, base + 1, base + 2]))


## Viereck a-b-c-d (im Umlauf) als zwei Dreiecke.
static func _quad(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, normal: Vector3) -> void:
	_tri(v, n, idx, a, b, c, normal)
	_tri(v, n, idx, a, c, d, normal)


## Quader um center mit Kantenlängen size, gedreht um basis.
static func _box(center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var ax := basis.x.normalized()
	var ay := basis.y.normalized()
	var az := basis.z.normalized()
	var hx := ax * size.x * 0.5
	var hy := ay * size.y * 0.5
	var hz := az * size.z * 0.5
	var c := center
	_quad(v, n, idx, c + hx - hy - hz, c + hx + hy - hz, c + hx + hy + hz, c + hx - hy + hz, ax)
	_quad(v, n, idx, c - hx - hy - hz, c - hx - hy + hz, c - hx + hy + hz, c - hx + hy - hz, -ax)
	_quad(v, n, idx, c - hx + hy - hz, c - hx + hy + hz, c + hx + hy + hz, c + hx + hy - hz, ay)
	_quad(v, n, idx, c - hx - hy - hz, c + hx - hy - hz, c + hx - hy + hz, c - hx - hy + hz, -ay)
	_quad(v, n, idx, c - hx - hy + hz, c + hx - hy + hz, c + hx + hy + hz, c - hx + hy + hz, az)
	_quad(v, n, idx, c - hx - hy - hz, c - hx + hy - hz, c + hx + hy - hz, c + hx - hy - hz, -az)
	return {"v": v, "n": n, "i": idx}


## Richtung zum FM-Winkel a (0 = vorn -Z, im Uhrzeigersinn von oben gesehen nach +X).
static func _dir(a: float) -> Vector3:
	return Vector3(sin(a), 0.0, -cos(a))


## NABE: Dreipass-Trommel (folds 3, je Bein ein Wulst – um -30° gedreht, damit die Wülste bei 60°, 180°, 300° liegen) mit
## umlaufender Kante, flachem Deckel für den Ladungsring.
static func _hub_mesh() -> ArrayMesh:
	const KEY := "sentry_hub"
	if _cache.has(KEY):
		return _cache[KEY]
	var turn := Transform3D(Basis(Vector3.UP, -PI / 6.0), Vector3.ZERO)
	var drum := FM.sheet([
		[HUB_BOTTOM, 0.11, 0.11, 0.0, 2.2, 0.0],
		[0.29, 0.17, 0.17, 0.0, 2.4, 0.06],
		[0.33, 0.2, 0.2, 0.0, 2.6, 0.11],
		[0.4, 0.21, 0.21, 0.0, 2.6, 0.13],
		[0.46, 0.205, 0.205, 0.0, 2.6, 0.12],
		[0.505, 0.18, 0.18, 0.0, 2.4, 0.08],
		[HUB_TOP, 0.165, 0.165, 0.0, 2.2, 0.05]], 0.0, 360.0, true, true, Vector3.ZERO, 3.0)
	# Umlaufende Panzerkante: fängt Licht und Umrisslinie, die Trommel liest sich nicht als glattes Ei
	var rim := FM.sheet([
		[0.345, 0.212, 0.212, 0.0, 2.6, 0.12],
		[0.355, 0.226, 0.226, 0.0, 2.6, 0.125],
		[0.372, 0.226, 0.226, 0.0, 2.6, 0.13],
		[0.382, 0.213, 0.213, 0.0, 2.6, 0.13]], 0.0, 360.0, false, false, Vector3.ZERO, 3.0)
	return _mesh(KEY, [FM.transformed(drum, turn), FM.transformed(rim, turn)])


## NABE, dunkle Teile: Bodenring, Lüftungsgitter zwischen den Beinen, Mastfassung in der Mitte des Deckels.
static func _hub_dark_mesh() -> ArrayMesh:
	const KEY := "sentry_hub_dark"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(FM.sheet([[0.25, 0.08, 0.08, 0.0, 2.2], [0.262, 0.12, 0.12, 0.0, 2.4], [0.285, 0.13, 0.13, 0.0, 2.4],
		[0.3, 0.1, 0.1, 0.0, 2.2]], 0.0, 360.0, true, true))
	parts.append(FM.sheet([[HUB_TOP - 0.01, 0.09, 0.09, 0.0, 2.2], [HUB_TOP + 0.02, 0.09, 0.09, 0.0, 2.2],
		[HUB_TOP + 0.03, 0.08, 0.08, 0.0, 2.2]], 0.0, 360.0, true, true))
	# Gitter: drei Lamellen je Zwischenraum, außen knapp über der Trommel (dort ist sie zwischen den Wülsten schmal)
	for k in 3:
		var a := float(k) * TAU / 3.0
		var out := _dir(a)
		var along := Vector3(cos(a), 0.0, sin(a))
		var turn := Basis(Vector3.UP, -a)
		for off: float in [-0.032, 0.0, 0.032]:
			parts.append(_box(out * 0.183 + along * off + Vector3.UP * 0.405, Vector3(0.014, 0.085, 0.03), turn))
	return _mesh(KEY, parts)


## LADUNGSRING: Felder from..to-1 auf dem Nabendeckel (flache Ringstücke mit harten Kanten). null, wenn leer.
static func gauge_mesh(from: int, to: int) -> ArrayMesh:
	if from >= to:
		return null
	var key := "sentry_gauge_%d_%d" % [from, to]
	if _cache.has(key):
		return _cache[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var seg := TAU / float(GAUGE_SEGMENTS)
	for k in range(from, to):
		var a0 := float(k) * seg + GAUGE_GAP * 0.5
		var a1 := float(k + 1) * seg - GAUGE_GAP * 0.5
		_arc_slab(v, n, idx, GAUGE_R.x, GAUGE_R.y, a0, a1, HUB_TOP - 0.004, HUB_TOP + 0.013, 3)
	return _mesh(key, [{"v": v, "n": n, "i": idx}])


## Flaches Ringstück zwischen den Radien r0/r1 und den Winkeln a0/a1 (FM-Winkel), von y0 bis y1. Ohne Boden (liegt auf).
static func _arc_slab(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, r0: float, r1: float, a0: float,
		a1: float, y0: float, y1: float, steps: int) -> void:
	var lo := Vector3.UP * y0
	var hi := Vector3.UP * y1
	for s in steps:
		var b0 := lerpf(a0, a1, float(s) / float(steps))
		var b1 := lerpf(a0, a1, float(s + 1) / float(steps))
		var d0 := _dir(b0)
		var d1 := _dir(b1)
		var mid := _dir((b0 + b1) * 0.5)
		_quad(v, n, idx, d0 * r0 + hi, d0 * r1 + hi, d1 * r1 + hi, d1 * r0 + hi, Vector3.UP)
		_quad(v, n, idx, d0 * r1 + lo, d1 * r1 + lo, d1 * r1 + hi, d0 * r1 + hi, mid)
		_quad(v, n, idx, d0 * r0 + lo, d0 * r0 + hi, d1 * r0 + hi, d1 * r0 + lo, -mid)
	var e0 := _dir(a0)
	var e1 := _dir(a1)
	_quad(v, n, idx, e0 * r0 + lo, e0 * r1 + lo, e0 * r1 + hi, e0 * r0 + hi, -Vector3(cos(a0), 0.0, sin(a0)))
	_quad(v, n, idx, e1 * r0 + lo, e1 * r0 + hi, e1 * r1 + hi, e1 * r1 + lo, Vector3(cos(a1), 0.0, sin(a1)))


## BEIN, Panzer: Oberschenkel (breit und flach) mit Knieschild, Schienbein, Fußplatte. Bein-lokal: Hüfte im Ursprung, außen = -Z.
static func _leg_mesh() -> ArrayMesh:
	const KEY := "sentry_leg"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(_strut(Vector3.ZERO, KNEE, [[0.0, 0.05, 0.04, 2.6], [0.12, 0.068, 0.05, 2.8], [0.6, 0.062, 0.046, 2.8],
		[1.0, 0.046, 0.036, 2.6]], Vector3.RIGHT))
	parts.append(FM.blob(KNEE + Vector3(0.0, 0.03, -0.012), Vector3(0.11, 0.075, 0.1)))
	parts.append(_strut(KNEE, ANKLE, [[0.0, 0.048, 0.044, 2.6], [0.25, 0.056, 0.05, 2.8], [0.8, 0.036, 0.032, 2.6],
		[1.0, 0.03, 0.028, 2.4]], Vector3.RIGHT))
	var pad := FM.sheet([[FOOT_LOW, 0.068, 0.078, 0.0, 2.4], [FOOT_LOW + 0.012, 0.08, 0.09, 0.0, 2.6],
		[FOOT_LOW + 0.03, 0.062, 0.07, 0.0, 2.4]], 0.0, 360.0, true, true)
	parts.append(FM.transformed(pad, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, FOOT.z))))
	return _mesh(KEY, parts)


## BEIN, Gelenke: Hüftknöchel mit Achse, Kniegelenk mit Achse, Hydraulikkolben unter dem Oberschenkel, Fußgelenk, Kralle.
static func _leg_dark_mesh() -> ArrayMesh:
	const KEY := "sentry_leg_dark"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(FM.blob(Vector3.ZERO, Vector3(0.13, 0.11, 0.11)))
	parts.append(_rod(Vector3(-0.075, 0.0, 0.0), Vector3(0.075, 0.0, 0.0), 0.032, 0.032, Vector3.BACK))
	parts.append(FM.blob(KNEE, Vector3(0.09, 0.08, 0.08)))
	parts.append(_rod(KNEE - Vector3(0.06, 0.0, 0.0), KNEE + Vector3(0.06, 0.0, 0.0), 0.026, 0.026, Vector3.BACK))
	# Kolben: dicker Zylinder am Oberschenkel, dünne Stange zum Schienbein
	var top := Vector3(0.0, -0.06, -0.1)
	var bottom := ANKLE + Vector3(0.0, 0.06, 0.03)
	parts.append(_strut(top, bottom, [[0.0, 0.017, 0.017, 2.0], [0.48, 0.017, 0.017, 2.0], [0.5, 0.011, 0.011, 2.0],
		[1.0, 0.011, 0.011, 2.0]], Vector3.RIGHT))
	parts.append(FM.blob(ANKLE, Vector3(0.065, 0.065, 0.065)))
	parts.append(_rod(ANKLE, Vector3(0.0, FOOT_LOW + 0.03, FOOT.z), 0.022, 0.026))
	parts.append(_strut(Vector3(0.0, FOOT_LOW + 0.02, FOOT.z - 0.07), Vector3(0.0, FOOT_LOW + 0.004, FOOT.z - 0.13),
		[[0.0, 0.022, 0.012, 2.2], [1.0, 0.004, 0.004, 2.0]], Vector3.RIGHT))
	return _mesh(KEY, parts)


## MAST: Außenrohr mit Fußflansch und Kopfkragen (Mast-lokal, Fuß auf dem Nabendeckel).
static func _mast_mesh() -> ArrayMesh:
	const KEY := "sentry_mast"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [FM.sheet([[0.0, 0.075, 0.075, 0.0, 2.0], [0.03, 0.075, 0.075, 0.0, 2.0], [0.042, 0.062, 0.062, 0.0, 2.0],
		[0.2, 0.058, 0.058, 0.0, 2.0], [0.212, 0.07, 0.07, 0.0, 2.0], [0.234, 0.07, 0.07, 0.0, 2.0],
		[0.24, 0.052, 0.052, 0.0, 2.0]], 0.0, 360.0, true, true)])


## TELESKOP: Innenrohr (steckt eingefahren ganz im Außenrohr) mit Kopfflansch, auf dem das Drehlager sitzt.
static func _lift_mesh() -> ArrayMesh:
	const KEY := "sentry_lift"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [FM.sheet([[-0.06, 0.042, 0.042, 0.0, 2.0], [0.2, 0.042, 0.042, 0.0, 2.0], [0.214, 0.058, 0.058, 0.0, 2.0],
		[YAW_Y, 0.058, 0.058, 0.0, 2.0]], 0.0, 360.0, true, true)])


## HALS (Yaw-lokal): Drehlager, Halsblock, Nickachse mit Achsmuttern.
static func _neck_mesh() -> ArrayMesh:
	const KEY := "sentry_neck"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(FM.sheet([[0.0, 0.085, 0.085, 0.0, 2.0], [0.012, 0.1, 0.1, 0.0, 2.2], [0.035, 0.1, 0.1, 0.0, 2.2],
		[0.045, 0.08, 0.08, 0.0, 2.0]], 0.0, 360.0, true, true))
	parts.append(_box(Vector3(0.0, 0.07, 0.02), Vector3(0.12, 0.06, 0.13)))
	parts.append(_rod(Vector3(-0.08, PITCH_Y, 0.0), Vector3(0.08, PITCH_Y, 0.0), 0.028, 0.028, Vector3.BACK))
	for side: float in [-1.0, 1.0]:
		parts.append(_rod(Vector3(side * 0.07, PITCH_Y, 0.0), Vector3(side * 0.095, PITCH_Y, 0.0), 0.04, 0.036, Vector3.BACK))
	return _mesh(KEY, parts)


## KOPFSCHALE (Pitch-lokal): flacher Keil mit gerundeten Kanten, vorn tiefer; Panzerkamm obenauf (von oben die Blickrichtung),
## Wangenstücke, an denen die Läufe hängen.
static func _head_mesh() -> ArrayMesh:
	const KEY := "sentry_head"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(_zloft([[-0.302, 0.002, 0.002, 0.098], [-0.295, 0.065, 0.045, 0.098, 2.2], [-0.265, 0.105, 0.068, 0.1, 2.6],
		[-0.2, 0.135, 0.09, 0.108, 3.0], [-0.08, 0.152, 0.108, 0.116, 3.2], [0.08, 0.155, 0.112, 0.118, 3.2],
		[0.19, 0.135, 0.095, 0.115, 2.8], [0.225, 0.08, 0.06, 0.112, 2.4], [0.235, 0.002, 0.002, 0.11]]))
	parts.append(_zloft([[-0.19, 0.002, 0.002, 0.212], [-0.15, 0.075, 0.028, 0.218, 3.0], [0.0, 0.085, 0.032, 0.225, 3.4],
		[0.16, 0.07, 0.025, 0.218, 3.0], [0.17, 0.002, 0.002, 0.215]]))
	for side: float in [-1.0, 1.0]:
		parts.append(_box(Vector3(side * 0.165, BARREL_Y, 0.03), Vector3(0.07, 0.075, 0.17)))
	return _mesh(KEY, parts)


## KOPF, dunkle Teile: Augenfassung, Stirnblende über dem Auge, Sensorkasten hinten, Antenne mit Sockel, Sensorohren.
static func _head_dark_mesh() -> ArrayMesh:
	const KEY := "sentry_head_dark"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(_zloft([[-0.322, 0.002, 0.002, EYE_POS.y], [-0.318, 0.052, 0.048, EYE_POS.y, 2.2],
		[-0.28, 0.06, 0.055, EYE_POS.y, 2.2], [-0.25, 0.002, 0.002, EYE_POS.y]]))
	parts.append(_box(Vector3(0.0, 0.172, -0.255), Vector3(0.17, 0.022, 0.07), Basis(Vector3.RIGHT, -0.4)))   # vorn tiefer, wie die Schale
	parts.append(_box(Vector3(0.0, 0.15, 0.225), Vector3(0.13, 0.07, 0.05)))
	parts.append(_box(Vector3(0.085, 0.232, 0.12), Vector3(0.035, 0.03, 0.035)))
	parts.append(_rod(Vector3(0.085, 0.245, 0.12), Vector3(0.105, 0.5, 0.17), 0.008, 0.005))
	for side: float in [-1.0, 1.0]:
		parts.append(FM.blob(Vector3(side * 0.13, 0.17, 0.15), Vector3(0.05, 0.055, 0.09)))
	return _mesh(KEY, parts)


## AUGE: runde Linse vor der Fassung (eigenes Material je Turm).
static func _eye_mesh() -> ArrayMesh:
	const KEY := "sentry_eye"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [FM.blob(EYE_POS + Vector3(0.0, 0.0, 0.006), Vector3(0.078, 0.078, 0.026))])


## STATUS-LEDs: drei Punkte hinten auf dem Kamm (von oben zu sehen) und die Antennenspitze.
static func _led_mesh() -> ArrayMesh:
	const KEY := "sentry_leds"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	for x: float in [-0.035, 0.0, 0.035]:
		parts.append(_box(Vector3(x, 0.252, 0.1), Vector3(0.022, 0.01, 0.022)))
	parts.append(FM.blob(Vector3(0.105, 0.505, 0.17), Vector3(0.03, 0.03, 0.03)))
	return _mesh(KEY, parts)


## IFF-STREIFEN: zwei Leuchtstreifen links und rechts vom Kamm, der Wölbung der Schale nachgeneigt.
static func _stripe_mesh() -> ArrayMesh:
	const KEY := "sentry_stripes"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	for side: float in [-1.0, 1.0]:
		parts.append(_box(Vector3(side * 0.108, 0.219, 0.0), Vector3(0.022, 0.01, 0.22), Basis(Vector3.BACK, -side * 0.38)))
	return _mesh(KEY, parts)


## LAUF, dunkle Teile (Lauf-lokal, Mündung bei -Z): Mantel, Kabelkanal oben, drei Kühlrippen vor dem Mantel, Mündungsbremse.
static func _barrel_dark_mesh() -> ArrayMesh:
	const KEY := "sentry_barrel_dark"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	parts.append(_zloft([[-0.19, 0.002, 0.002, 0.0], [-0.18, 0.038, 0.038, 0.0, 2.6], [-0.15, 0.048, 0.048, 0.0, 3.0],
		[0.08, 0.05, 0.05, 0.0, 3.0], [0.11, 0.04, 0.04, 0.0, 2.6], [0.12, 0.002, 0.002, 0.0]]))
	parts.append(_box(Vector3(0.0, 0.052, -0.03), Vector3(0.02, 0.02, 0.18)))
	for z: float in [-0.25, -0.29, -0.33]:
		parts.append(_zring(z, 0.034, 0.012))
	parts.append(_zloft([[-0.612, 0.002, 0.002, 0.0], [-0.606, 0.03, 0.03, 0.0, 2.4], [-0.548, 0.033, 0.033, 0.0, 2.4],
		[-0.542, 0.002, 0.002, 0.0]]))
	return _mesh(KEY, parts)


## LAUF, Stahl: das Rohr selbst.
static func _barrel_steel_mesh() -> ArrayMesh:
	const KEY := "sentry_barrel_steel"
	if _cache.has(KEY):
		return _cache[KEY]
	return _mesh(KEY, [_zloft([[-0.55, 0.002, 0.002, 0.0], [-0.545, 0.02, 0.02, 0.0, 2.0], [-0.17, 0.02, 0.02, 0.0, 2.0],
		[-0.165, 0.002, 0.002, 0.0]])])


## LAUF, Heizwendel: vier Rippen vor der Mündung, die nach dem Feuern glühen (eigenes Material je Turm).
static func _barrel_heat_mesh() -> ArrayMesh:
	const KEY := "sentry_barrel_heat"
	if _cache.has(KEY):
		return _cache[KEY]
	var parts := []
	for z: float in [-0.37, -0.41, -0.45, -0.49]:
		parts.append(_zring(z, 0.028, 0.02))
	return _mesh(KEY, parts)
