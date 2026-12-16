extends Node
## freeform_smoke.gd – RAUCHTEST DES FREIFORM-BAUS (Paket P1-D): baut eine feste freie Karte über den ECHTEN
## Spielstart (main.gd -> CityBuilder -> FreeformBuilder), lässt die Navigation backen und prüft das Ergebnis.
##
## Läuft nur in einer KOPIE des Projekts (tools/freeform_tests trägt .gdignore), als Autoload:
##   project.godot der Kopie, Abschnitt [autoload]:  FreeformSmoke="*res://tools/freeform_tests/freeform_smoke.gd"
##   godot --headless --path <kopie> --quit-after 6000
## Nie gleichzeitig mit einem anderen Godot-Lauf (Sperrdatei der Freeform-Tests).
##
## Karte: Straßenzug West–Ost mit Sackgasse im Westen, T-Kreuzung bei (0, 0) mit einem Arm nach Süden (Sackgasse),
## im Osten ein Ring aus drei Straßen (umschlossene, gepflasterte Fläche) und sechs Häuser (Reihenhauspaar, ein
## Laden-Typ, eine Polizeizentrale, eines mitten im Ring).
##
## Prüft: Navigation bereit binnen 300 Bildern nach dem Bau; Polygone in Gehweg-, Fahrbahn- und Zebrastreifen-
## Region; Zebrastreifen gebaut; genau 6 Häuser "Building_H*" in interiors.entries UND im Register der Zerstörung;
## jede Haustür von einem Gehwegpunkt aus erreichbar (Agenten-Ebenen). Ausgabe: FREEFORM_SMOKE PASS / FAIL.

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Config = preload("res://scripts/config.gd")

const PATH := "user://freeform_smoke.json"
const READY_LIMIT := 300
const DOOR_REACH := 2.0

var _frames := 0
var _built_at := -1
var _done := false


static func _road(id: String, a: String, b: String, pts: Array, road_seed: int) -> Dictionary:
	return {"id": id, "a": a, "b": b, "pts": pts, "sharp": [], "preset": "street", "w": 6.0, "lanes": [1, 1],
		"walk": [3.5, 3.5], "lamps": 30, "cross": [1, 1], "marks": true, "seed": road_seed}


static func _house(id: String, p: Array, side: int, size: Array, type_key: String, faction: String, house_seed: int) -> Dictionary:
	return {"id": id, "p": p, "yaw": 0, "size": size, "type": type_key, "door": {"side": side, "off": 0.0},
		"roof": "auto", "faction": faction, "district": "", "seed": house_seed, "anchor": {}}


static func layout() -> Dictionary:
	return {
		"v": 1,
		"map": {"size": 990, "ground": "concrete"},
		"nodes": [
			{"id": "A001", "p": [-150.0, 0.0]},     # Sackgasse West
			{"id": "A002", "p": [0.0, 0.0]},        # T-Kreuzung
			{"id": "A003", "p": [150.0, 0.0]},      # Ring-Knoten
			{"id": "A004", "p": [0.0, -120.0]},     # Sackgasse Süd
			{"id": "A005", "p": [270.0, -40.0]},
			{"id": "A006", "p": [210.0, -150.0]},
		],
		"roads": [
			_road("B001", "A001", "A002", [], 11001),
			_road("B002", "A002", "A003", [], 11002),
			_road("B003", "A002", "A004", [[6.0, -60.0]], 11003),
			_road("B004", "A003", "A005", [[215.0, -8.0]], 11004),
			_road("B005", "A005", "A006", [], 11005),
			_road("B006", "A006", "A003", [], 11006),
		],
		"houses": [
			_house("C001", [-80.0, 13.5], 2, [10.0, 0.0, 12.0], "", "", 21001),       # Reihenhauspaar nördlich
			_house("C002", [-70.0, 13.5], 2, [10.0, 0.0, 12.0], "", "", 21002),
			_house("C003", [60.0, -13.5], 0, [12.0, 9.0, 12.0], "", "police", 21003),  # Polizeizentrale
			_house("C004", [-110.0, -13.0], 0, [6.0, 0.0, 10.0], "nudelbar", "", 21004),
			_house("C005", [210.0, -63.0], 0, [14.0, 0.0, 14.0], "", "", 21005),       # im Ring (gepflastert)
			_house("C006", [26.0, -40.0], 3, [10.0, 0.0, 12.0], "", "", 21006),        # östlich des Südarms
		],
		"faces": [], "lots": [], "landmarks": [], "plazas": [], "skywalks": [], "districts": {},
	}


func _ready() -> void:
	var mission := MissionData.new_mission()
	var city: Dictionary = mission["city"]
	city["base"] = "freeform"
	city["layout"] = layout()
	var err := MissionData.save_file(mission, PATH)
	if err != OK:
		_finish(false, "Mission nicht speicherbar (%s)" % error_string(err))
		return
	Engine.set_meta("sw2_session", {"mode": "mission", "path": PATH})


func _process(_delta: float) -> void:
	if _done:
		return
	_frames += 1
	var main := get_tree().current_scene
	if main == null or not ("navigation" in main) or main.navigation == null or main.interiors == null:
		if _frames > 6000:
			_finish(false, "Stadt nach 6000 Bildern nicht gebaut")
		return
	if _built_at < 0:
		_built_at = _frames
	var navigation = main.navigation
	if not navigation.is_ready():
		if _frames - _built_at > READY_LIMIT:
			_finish(false, "Navigation nach %d Bildern nicht bereit" % READY_LIMIT)
		return
	_check(main, navigation)


func _check(main: Node, navigation) -> void:
	var problems: Array[String] = []
	var ready_after := _frames - _built_at
	if not navigation.has_meta("freeform"):
		_finish(false, "keine freie Karte gebaut (Meta 'freeform' fehlt an der Navigation)")
		return
	var builder = navigation.get_meta("freeform")

	var counts := {}
	for region_name: String in ["sidewalks", "streets", "crosswalks"]:
		var region: NavigationRegion3D = navigation.get(region_name)
		var polygons := region.navigation_mesh.get_polygon_count() if region != null and region.navigation_mesh != null else 0
		counts[region_name] = polygons
		if polygons <= 0:
			problems.append("keine Polygone in %s" % region_name)
	var crosswalks: int = builder.geo.crosswalks.size()
	if crosswalks <= 0:
		problems.append("keine Zebrastreifen")

	var entries := 0
	for entry in main.interiors.entries:
		if is_instance_valid(entry.body) and String(entry.body.name).begins_with("Building_H"):
			entries += 1
	if entries != 6:
		problems.append("interiors.entries: %d statt 6 Häuser" % entries)
	var registered := 0
	var destruction = main.combat.destruction if main.combat != null else null
	if destruction != null:
		for body in destruction._by_body:
			if is_instance_valid(body) and String(body.name).begins_with("Building_H"):
				registered += 1
	if registered != 6:
		problems.append("destruction._by_body: %d statt 6 Häuser" % registered)

	# Türen: Weg von einem Gehwegpunkt der T-Kreuzung (Agenten-Ebenen: Gehweg, Fahrbahn, Innenräume)
	var map: RID = navigation.get_world_3d().navigation_map
	var layers := Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD | Config.NAV_LAYER_INTERIOR
	var start := NavigationServer3D.map_get_closest_point(map, Vector3(-10.0, 0.1, 5.5))
	var doors: PackedVector2Array = builder.door_points()
	var unreachable := 0
	for door in doors:
		var goal := NavigationServer3D.map_get_closest_point(map, Vector3(door.x, 0.1, door.y))
		var path := NavigationServer3D.map_get_path(map, start, goal, true, layers)
		if path.is_empty() or path[path.size() - 1].distance_to(goal) > DOOR_REACH \
				or Vector2(goal.x, goal.z).distance_to(door) > DOOR_REACH:
			unreachable += 1
	if doors.size() < 6:
		problems.append("nur %d Türpunkte" % doors.size())
	if unreachable > 0:
		problems.append("%d von %d Türen nicht erreichbar" % [unreachable, doors.size()])

	var summary := "bereit nach %d Bildern · Polygone Gehweg %d, Fahrbahn %d, Zebrastreifen %d · %d Zebrastreifen · %d Häuser registriert · %d Türen" \
		% [ready_after, counts["sidewalks"], counts["streets"], counts["crosswalks"], crosswalks, registered, doors.size()]
	_finish(problems.is_empty(), summary + ("" if problems.is_empty() else " · " + "; ".join(problems)))


func _finish(ok: bool, text: String) -> void:
	_done = true
	print("FREEFORM_SMOKE %s: %s" % ["PASS" if ok else "FAIL", text])
	get_tree().quit(0 if ok else 1)
