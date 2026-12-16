extends SceneTree
## ug_boot.gd – STARTSKRIPT FÜR KURZE HEADLESS-LÄUFE DER UNTERGRUND-ETAPPEN (Plan „Keller, Kellereingänge, Tunnel und
## Brücken“). Startet das ECHTE Spiel (res://node_3d.tscn mit main.gd) direkt aus dem Projekt – ohne Projektkopie und ohne
## Autoload-Zeile in project.godot: Den Auftrag an main.gd legt dieses Skript als Engine-Meta "sw2_session" ab, genau wie
## Menü und Editor es tun (scripts/mission/session.gd, Session.META). Ohne Auftrag bliebe ein Testlauf im Hauptmenü stehen
## und baute nie eine Stadt.
##
## AUFRUF (immer über den Sperr-Läufer godot_run.py, nie zwei Godot gleichzeitig; Umgebungsvariablen in Git-Bash davor):
##   UG_MODE=free SW2_CITY_HALF=1 UG_FRAMES=600 python -I <scratchpad>/godot_run.py --timeout 400 -- \
##       --headless --path . --script res://tools/underground_tests/ug_boot.gd
## tools/ trägt .gdignore: Der Editor importiert hier nichts und legt keine .uid an – geladen wird das Skript trotzdem,
## ResourceLoader liest .gd-Dateien unabhängig vom Editor-Dateisystem (2026-10-19 so gelaufen).
##
## UMGEBUNG
##   UG_MODE     "free" = freies Spiel ({"mode": "free"}, Rasterstadt). Sonst (Vorgabe) eine Mission:
##   UG_MISSION  res://-Pfad der Mission, Vorgabe res://missions/ug_test.json (entsteht in Etappe 1). Fehlt die Datei,
##               schickt main.gd ins Menü – der Lauf endet dann trotzdem nach UG_FRAMES (Warnzeile UG_BOOT WARN).
##   UG_FRAMES   so viele _process-Bilder, dann Ende (Vorgabe 900). Headless läuft ungebremst: 900 Bilder sind wenige
##               Sekunden Spielzeit, der Stadtbau selbst blockiert in wenigen langen Bildern.
##   UG_DRIVER   optional: res://-Pfad eines Node-Skripts (Testtreiber späterer Etappen). Es wird einmal instanziert und an
##               root gehängt, sobald die Spielszene steht (current_scene gesetzt) – es findet main.gd über
##               get_tree().current_scene.
##   SW2_CITY_HALF  wie immer (config.gd): 1 = nur 3x3 Blöcke – für jeden Lauf, der nicht ausdrücklich die ganze Stadt braucht.
##
## AUSGABE (für grep): "UG_BOOT START …", "UG_BOOT CITY READY frame=N" sobald main.navigation.is_ready() (die Weltkarte ist
## nach dem Bake abgeglichen – derselbe Test, mit dem main._settle_world auf die Karte wartet), "UG_BOOT WORLD SHOWN frame=N"
## sobald der Ladeschirm weg ist (main._intro wieder null), zuletzt "UG_BOOT DONE frames=N city_ready=…".
## Danach SCRIPT ERROR / Parse Error im Log zählen – das ist die eigentliche Prüfung.
##
## FALLEN: frame_post_draw feuert headless nie – hier wird nur in _process gezählt. Ein Bild kann sehr lang sein (Stadtbau),
## darum ist die Grenze eine Bildzahl und keine Uhrzeit; godot_run.py --timeout ist die Notbremse.

const GAME_SCENE := "res://node_3d.tscn"
const SESSION_META := "sw2_session"   # = Session.META (scripts/mission/session.gd) – bewusst nicht vorgeladen
const DEFAULT_MISSION := "res://missions/ug_test.json"
const DEFAULT_FRAMES := 900

var _frames := 0
var _limit := DEFAULT_FRAMES
var _driver_path := ""
var _driver_added := false
var _city_ready := false
var _world_shown := false
var _done := false


func _initialize() -> void:
	var mode := OS.get_environment("UG_MODE").strip_edges().to_lower()
	var request := {}
	if mode == "free":
		request = {"mode": "free"}
	else:
		var path := OS.get_environment("UG_MISSION").strip_edges()
		if path == "":
			path = DEFAULT_MISSION
		if not FileAccess.file_exists(path):
			print("UG_BOOT WARN mission missing: %s (main.gd falls back to the menu)" % path)
		request = {"mode": "mission", "path": path, "from_editor": false}
	Engine.set_meta(SESSION_META, request)
	var frames_text := OS.get_environment("UG_FRAMES").strip_edges()
	if frames_text.is_valid_int():
		_limit = maxi(1, frames_text.to_int())
	_driver_path = OS.get_environment("UG_DRIVER").strip_edges()
	print("UG_BOOT START request=%s frames=%d driver=%s city_half=%s" % [str(request), _limit,
		_driver_path if _driver_path != "" else "-", OS.get_environment("SW2_CITY_HALF")])
	var err := change_scene_to_file(GAME_SCENE)
	if err != OK:
		print("UG_BOOT FAIL change_scene_to_file: %s" % error_string(err))
		quit(1)


func _process(_delta: float) -> bool:
	_frames += 1
	var scene := current_scene
	if scene != null:
		if not _driver_added and _driver_path != "":
			_add_driver()
		if not _city_ready:
			var nav: Variant = scene.get("navigation")
			if nav is Object and is_instance_valid(nav) and (nav as Object).has_method("is_ready") \
					and bool((nav as Object).call("is_ready")):
				_city_ready = true
				print("UG_BOOT CITY READY frame=%d msec=%d" % [_frames, Time.get_ticks_msec()])
		elif not _world_shown and scene.get("_intro") == null:
			_world_shown = true
			print("UG_BOOT WORLD SHOWN frame=%d msec=%d" % [_frames, Time.get_ticks_msec()])
	if _frames >= _limit and not _done:
		_done = true
		print("UG_BOOT DONE frames=%d city_ready=%s world_shown=%s" % [_frames, _city_ready, _world_shown])
		quit()
	return false


## Testtreiber (UG_DRIVER) einmal anhängen. Ein kaputter Pfad beendet den Lauf nicht – er wird gemeldet.
func _add_driver() -> void:
	_driver_added = true
	var script: Variant = load(_driver_path)
	if not (script is Script) or not (script as Script).can_instantiate():
		print("UG_BOOT FAIL driver not loadable: %s" % _driver_path)
		return
	var driver: Variant = (script as Script).new()
	if not (driver is Node):
		print("UG_BOOT FAIL driver is not a Node: %s" % _driver_path)
		if driver is Object and not (driver is RefCounted):
			(driver as Object).free()
		return
	(driver as Node).name = "UGDriver"
	root.add_child(driver as Node)
	print("UG_BOOT DRIVER %s frame=%d" % [_driver_path, _frames])
