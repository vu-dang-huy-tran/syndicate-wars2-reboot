extends Node
## editor_roundtrip.gd – RUNDREISE DES MISSIONSEDITORS AUF EINER FREIEN KARTE (Paket P1-I):
##   NEU → EMPTY GROUND → Straßen zeichnen (Strich mit Kurve, kreuzender Strich = X-Kreuzung, T-Einmündung) →
##   Häuser setzen (eingerastet) → Griff ziehen (Kreuzung verschieben, angehängte Häuser rücken mit) → RÜCKGÄNGIG/
##   WIEDERHOLEN → Speichern → Laden (Layout gleich) → F5 (Spiel baut dieselben Häuser) → zurück in den Editor
##   (Rückgängig-Verlauf noch da).
##
## Läuft nur in einer KOPIE des Projekts (tools/freeform_tests trägt .gdignore), als Autoload – wie freeform_smoke:
##   project.godot der Kopie, Abschnitt [autoload]:  EditorRoundtrip="*res://tools/freeform_tests/editor_roundtrip.gd"
##   godot --headless --path <kopie> --quit-after 20000
## Nie gleichzeitig mit einem anderen Godot-Lauf. Ausgabe: EDITOR_ROUNDTRIP PASS / FAIL mit Gründen, dazu die Dauer
## jeder Übernahme (Budget laut Plan ≤ 50 ms je Änderung).
##
## Der Test ruft die Werkzeug-Einstiege des Editors (city_edit, city_drag_*, Werkzeug-Methoden) statt Mausklicks zu
## simulieren: Headless ist der Bildausschnitt 64 px groß, Bildschirmpunkte wären dort bedeutungslos.

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Session = preload("res://scripts/mission/session.gd")

const PATH := "user://freeform_editor_roundtrip.json"
const WAIT_LIMIT := 3000   # Bilder je Schritt, dann FAIL

var _step := 0
var _wait := 0
var _fails: PackedStringArray = []
var _notes: PackedStringArray = []
var _editor_houses := {}   # id -> Vector3 (gerundet) im Editor
var _undo_count := 0
var _layout_json := ""
var _game_frames := 0


func _ready() -> void:
	# Kein Hauptmenü: gleich der Editor mit einer frischen leeren Karte (wie NEU → EMPTY GROUND)
	var fresh := MissionData.new_mission("freeform", "concrete")
	fresh["title"] = "ROUNDTRIP"
	var tree := get_tree()
	(func() -> void: Session.open_editor(tree, "", fresh, true)).call_deferred()


func _process(_delta: float) -> void:
	_wait += 1
	if _wait > WAIT_LIMIT:
		_fail("step %d timed out" % _step)
		_finish()
		return
	var scene := get_tree().current_scene
	match _step:
		0:
			if _editor_ready(scene):
				_next()
		1:
			_draw_streets(scene)
			_next()
		2:
			_place_houses(scene)
			_next()
		3:
			_drag_and_undo(scene)
			_next()
		4:
			_save_and_load(scene)
			_next()
		5:
			# F5: Arbeitsstand ablegen und die Mission spielen (wie _launch_test, ohne SAVE-AS-Dialog)
			scene.set("path", PATH)
			scene.call("_store_state", "test")
			Session.play_mission(get_tree(), PATH, true)
			_next()
		6:
			if scene != null and scene.scene_file_path == Session.GAME_SCENE:
				_game_frames += 1
				var found := _game_houses(scene)
				if found.size() >= _editor_houses.size() and _game_frames > 60:
					_compare_houses(found)
					Session.open_editor(get_tree(), PATH)
					_next()
		7:
			if _editor_ready(scene):
				var undo_now: int = (scene.get("_undo") as Array).size()
				if undo_now != _undo_count:
					_fail("undo history after F5: %d steps, expected %d" % [undo_now, _undo_count])
				var live = scene.get("city_live")
				if live == null:
					_fail("editor without live city after F5")
				elif int(live.roads().size()) < 3:
					_fail("streets lost after F5 (%d)" % int(live.roads().size()))
				_finish()


func _editor_ready(scene: Node) -> bool:
	return scene != null and scene.scene_file_path == Session.EDITOR_SCENE and bool(scene.get("_ready_done"))


func _next() -> void:
	_step += 1
	_wait = 0


func _fail(text: String) -> void:
	_fails.append(text)
	push_warning("EDITOR_ROUNDTRIP: " + text)


func _commit_ms(scene: Node, label: String) -> void:
	var live = scene.get("city_live")
	if live != null:
		_notes.append("%s %.1f ms" % [label, float(live.last_commit_ms)])


## Strich West–Ost mit Kurve, kreuzender Strich Nord–Süd (X-Kreuzung), kurzer Arm auf die Ost-West-Straße (T)
func _draw_streets(scene: Node) -> void:
	var live = scene.get("city_live")
	if live == null:
		_fail("no live city on an empty-ground map (FreeformBuilder missing?)")
		return
	var strokes: Array = [
		[PackedVector2Array([Vector2(-150.0, 0.0), Vector2(-40.0, 12.0), Vector2(60.0, -6.0), Vector2(160.0, 0.0)]), "curve"],
		[PackedVector2Array([Vector2(0.0, -140.0), Vector2(0.0, 140.0)]), "cross"],
		[PackedVector2Array([Vector2(100.0, 120.0), Vector2(100.0, 0.0)]), "tee"],
	]
	for s: Array in strokes:
		var pts: PackedVector2Array = s[0]
		var check: Dictionary = live.preview_stroke(pts, PackedInt32Array(), "street")
		if String(check.get("severity", "ok")) == "red":
			_fail("stroke %s red: %s" % [s[1], check.get("text", "")])
		scene.call("city_edit", "Draw street", func(model) -> void:
			model.connect_stroke(pts, PackedInt32Array(), "street"))
		_commit_ms(scene, "street " + String(s[1]))
	live.clear_preview()
	if int(live.roads().size()) < 5:
		_fail("expected ≥ 5 streets after crossing and T, got %d" % int(live.roads().size()))
	var junctions := 0
	for id: Variant in live.nodes():
		if int(live.degree(str(id))) >= 3:
			junctions += 1
	if junctions < 2:
		_fail("expected an X and a T junction, got %d junctions" % junctions)


## Drei Häuser, eingerastet an der Ost-West-Straße und am Nord-Süd-Arm
func _place_houses(scene: Node) -> void:
	var live = scene.get("city_live")
	if live == null:
		return
	for cursor: Vector2 in [Vector2(-80.0, 22.0), Vector2(-60.0, 24.0), Vector2(20.0, -70.0)]:
		var size := Vector3(10.0, 9.0, 12.0)
		var snap: Dictionary = live.snap_house(cursor, size, 0)
		if not bool(snap.get("ok", false)):
			_fail("house at %s not placeable: %s" % [cursor, snap.get("reason", "")])
			continue
		var house := {"p": snap["p"], "yaw": float(snap.get("yaw", 0.0)), "size": size, "type": "",
			"door": {"side": 0, "off": 0.0}, "roof": "auto", "faction": "", "district": "", "seed": 0,
			"anchor": snap.get("anchor", {})}
		scene.call("city_edit", "Place house", func(model) -> void: model.add_house(house))
		_commit_ms(scene, "house")
	if int(live.houses().size()) < 2:
		_fail("expected ≥ 2 houses, got %d" % int(live.houses().size()))
	var entries: Array = scene.get("interiors").entries
	var walkable := 0
	for entry in entries:
		if is_instance_valid(entry.body) and String(entry.body.name).begins_with("Building_H"):
			walkable += 1
	if walkable != int(live.houses().size()):
		_fail("walkable freeform houses %d != model %d" % [walkable, int(live.houses().size())])


## Kreuzung ziehen (ein Rückgängig-Schritt), angehängte Häuser rücken mit; RÜCKGÄNGIG und WIEDERHOLEN
func _drag_and_undo(scene: Node) -> void:
	var live = scene.get("city_live")
	if live == null:
		return
	var node := ""
	for id: Variant in live.nodes():
		if int(live.degree(str(id))) >= 3:
			node = str(id)
			break
	if node == "":
		_fail("no junction to drag")
		return
	var before: int = (scene.get("_undo") as Array).size()
	var start: Vector2 = live.node_pos(node)
	scene.call("city_drag_begin", "Move junction")
	for k in 5:
		var p := start + Vector2(2.0 * float(k + 1), 1.0 * float(k + 1))
		scene.call("city_drag_step", func(model) -> void: model.move_node(node, p))
	scene.call("city_drag_end", true)
	_commit_ms(scene, "drag")
	if (scene.get("_undo") as Array).size() != before + 1:
		_fail("a drag must be ONE undo step")
	var layout_after: String = JSON.stringify((scene.get("data") as Dictionary)["city"]["layout"], "", true)
	scene.call("undo")
	if (live.node_pos(node) as Vector2).distance_to(start) > 0.05 and live.nodes().has(node):
		_fail("undo did not bring the junction back")
	scene.call("redo")
	var layout_redo: String = JSON.stringify((scene.get("data") as Dictionary)["city"]["layout"], "", true)
	if layout_redo != layout_after:
		_fail("redo layout differs from the dragged layout")
	_undo_count = (scene.get("_undo") as Array).size()


func _save_and_load(scene: Node) -> void:
	var data: Dictionary = scene.get("data")
	_layout_json = JSON.stringify(data["city"]["layout"], "", true)
	var err := MissionData.save_file(data, PATH)
	if err != OK:
		_fail("save failed: %s" % error_string(err))
		return
	var loaded := MissionData.load_file(PATH)
	if loaded.is_empty():
		_fail("saved mission does not load")
		return
	if String(loaded["city"].get("base", "")) != "freeform":
		_fail("city.base lost on save")
	if JSON.stringify(loaded["city"].get("layout", {}), "", true) != _layout_json:
		_fail("layout changed by save/load")
	if int(loaded.get("version", 0)) < 2:
		_fail("mission format version %s < 2" % str(loaded.get("version")))
	var live = scene.get("city_live")
	for id: Variant in live.houses():
		var body: Node3D = live.house_body(str(id))
		if body != null:
			_editor_houses[str(id)] = body.global_position.snapped(Vector3.ONE * 0.05)


## Häuser "Building_H<id>" im Spiel (Name -> Lage)
func _game_houses(scene: Node) -> Dictionary:
	var out := {}
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and String(n.name).begins_with("Building_H"):
			out[String(n.name).substr(10)] = (n as Node3D).global_position.snapped(Vector3.ONE * 0.05)
			continue
		for child in n.get_children():
			stack.append(child)
	return out


## Editor-Ansicht = Bau nach F5: dieselben Häuser an denselben Stellen
func _compare_houses(game: Dictionary) -> void:
	for id: String in _editor_houses:
		if not game.has(id):
			_fail("house %s missing in the game" % id)
		elif (game[id] as Vector3).distance_to(_editor_houses[id]) > 0.1:
			_fail("house %s at %s in the game, %s in the editor" % [id, game[id], _editor_houses[id]])


func _finish() -> void:
	print("EDITOR_ROUNDTRIP commits: " + ", ".join(_notes))
	if _fails.is_empty():
		print("EDITOR_ROUNDTRIP PASS")
	else:
		print("EDITOR_ROUNDTRIP FAIL: " + " | ".join(_fails))
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	set_process(false)
	get_tree().quit()
