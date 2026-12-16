extends SceneTree
## look_shots.gd – LOOK-GATE der Freiform-Straßen (Meilenstein 1a, Plan rendering §8): Fensteraufnahmen einer
## gezeichneten Karte bei Zoom 12 / 45 / 70, trocken und bei starkem Regen – für den A/B-Vergleich mit einem Rasterblock
## und die Abnahme durch den Nutzer.
##
## NUR IM FENSTER (headless rendert schwarz) und NUR in einer Scratch-Kopie des Projekts, wenn kein anderer Workflow
## Godot laufen lässt (Bildraten und Ladezeiten verfälschen sich sonst gegenseitig). tools/ trägt .gdignore – die Datei
## wird in die Kopie gelegt und dort als Skript gestartet:
##   godot --path <kopie> --script res://look_shots.gd
## Umgebung:
##   LOOK_MISSION  Pfad der Freiform-Mission (res://missions/…json oder absolut) – Pflicht
##   SHOT_DIR      Zielordner der PNGs (Pflicht)
##   LOOK_SHOTS    optional JSON-Liste [{"name": "cul_de_sac", "x": 120.0, "z": -40.0, "zooms": [12, 45, 70]}, …];
##                 fehlt sie, nimmt das Skript je eine Kreuzung, einen Wendekopf und eine Straßenmitte aus
##                 RoadGeometry.active (Paket B) und die Kartenmitte.
##   LOOK_YAW      optional Kameradrehung in Grad (Vorgabe: wie das Spiel startet)
## Die Plan-Liste (Eckpflaster r 1,5, Bandrückkante auf offenem Boden, Haussockel, Viertelgrenze, Wendekopf,
## Mittelblock-Zebrapaar, spitzes Y, Hangkreuzung, erster Strich im Editor, nasse SSR über Nähten) wird mit
## LOOK_SHOTS für die konkrete Testkarte als Punkte übergeben.

const Session = preload("res://scripts/mission/session.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const ROAD_GEOMETRY_PATH := "res://scripts/world/freeform/road_geometry.gd"

const SETTLE_SECONDS := 15.0     # Ladebildschirm + erstes Bild (~9 s) abwarten, dann erst aufnehmen
const FRAMES_PER_SHOT := 40      # Nässe und Kamera setzen sich (SSR, Temporal-Effekte)
const WEATHER := [["dry", 0.0, 0.0], ["rain", 1.0, 1.0]]

var _main: Node
var _shots: Array = []
var _queue: Array = []
var _elapsed := 0.0
var _frames := 0
var _dir := ""
var _started := false


func _initialize() -> void:
	var mission := OS.get_environment("LOOK_MISSION")
	_dir = OS.get_environment("SHOT_DIR")
	if mission == "" or _dir == "":
		push_error("look_shots: LOOK_MISSION und SHOT_DIR setzen")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_dir)
	Engine.set_meta(Session.META, {"mode": "mission", "path": mission})
	change_scene_to_file(Session.GAME_SCENE)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _main == null:
		_main = current_scene
		return false
	if not _started:
		if _elapsed < SETTLE_SECONDS or _main.get("camera_rig") == null:
			return false
		_started = true
		_prepare()
		return false
	if _queue.is_empty():
		print("look_shots: fertig, %d Aufnahmen in %s" % [_shots.size() * WEATHER.size(), _dir])
		quit()
		return true
	_frames += 1
	if _frames == 1:
		_apply(_queue[0])
	elif _frames >= FRAMES_PER_SHOT:
		var job: Dictionary = _queue.pop_front()
		var img := root.get_texture().get_image()
		var path := _dir.path_join("%s_z%d_%s.png" % [job["name"], int(job["zoom"]), job["weather"]])
		img.save_png(path)
		print("look_shots: ", path)
		_frames = 0
	return false


func _prepare() -> void:
	# Wetter von Hand: weather.gd darf die Nässe nicht zurückdrehen, und keine Blitze im Bild
	var weather: Node = _main.get("weather")
	if weather != null:
		weather.set_process(false)
		weather.set_physics_process(false)
	var rig: Node3D = _main.get("camera_rig")
	rig.set_process(false)
	_shots = _shot_list()
	for weather_def: Array in WEATHER:
		for shot: Dictionary in _shots:
			for zoom: Variant in shot.get("zooms", [12, 45, 70]):
				_queue.append({"name": shot["name"], "x": float(shot["x"]), "z": float(shot["z"]),
					"zoom": float(zoom), "weather": weather_def[0], "wet": weather_def[1], "rain": weather_def[2]})


func _apply(job: Dictionary) -> void:
	var materials: Object = _main.get("materials")
	if materials != null and materials.has_method("set_street_wetness"):
		materials.call("set_street_wetness", float(job["wet"]), float(job["rain"]))
	var rig: Node3D = _main.get("camera_rig")
	var x := float(job["x"])
	var z := float(job["z"])
	rig.position = Vector3(x, Terrain.ground_at(x, z), z)
	rig.set("distance", float(job["zoom"]))
	var yaw := OS.get_environment("LOOK_YAW")
	if yaw != "":
		rig.rotation_degrees.y = float(yaw)
	if rig.has_method("_update_offset"):
		rig.call("_update_offset")


func _shot_list() -> Array:
	var env := OS.get_environment("LOOK_SHOTS")
	if env != "":
		var parsed: Variant = JSON.parse_string(env)
		if parsed is Array and not (parsed as Array).is_empty():
			return parsed
	var out: Array = [{"name": "center", "x": 0.0, "z": 0.0}]
	if not ResourceLoader.exists(ROAD_GEOMETRY_PATH):
		return out
	var geo_script: Script = load(ROAD_GEOMETRY_PATH)
	var geo: Variant = geo_script.get("active") if geo_script != null else null
	if geo == null:
		return out
	var junctions: Variant = (geo as Object).get("junctions")
	var seen := {}
	if junctions is Dictionary:
		for id: Variant in junctions:
			var j: Dictionary = junctions[id]
			var kind := int(j.get("kind", 0))
			if seen.has(kind):
				continue
			seen[kind] = true
			var pos: Vector2 = j.get("pos", Vector2.ZERO)
			out.append({"name": ["junction", "cul_de_sac", "join"][clampi(kind, 0, 2)], "x": pos.x, "z": pos.y})
	var strokes: Variant = (geo as Object).get("strokes")
	if strokes is Array and not (strokes as Array).is_empty():
		var center: PackedVector2Array = (strokes as Array)[0].get("center", PackedVector2Array())
		if center.size() > 1:
			var mid := center[center.size() / 2]
			out.append({"name": "street", "x": mid.x, "z": mid.y})
	return out
