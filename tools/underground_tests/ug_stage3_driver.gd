extends Node
## ug_stage3_driver.gd – ABNAHMETEST ETAPPE 3 (Kellereingänge/Kiosks, lange Tunnel und Brücken), Testtreiber für ug_boot.gd
## (UG_DRIVER). Spielt final.md §6 „Etappe 3“ plus den Nutzerwunsch „es dürfen auch lange tunnel entstehen und brücken“ mit
## missions/ug_test.json nach (A = B020 stripclub, 2 Keller; C = B022, 1 Keller; D = B023 Turm gegenüber, 1 Keller;
## E = B024, F = B025; Kellerkiosk E001 an A, Platzkiosk E002 mit Tunnel T002 zu C.B1, langer Tunnel T003 A.B1 -> D.B1 mit
## Knick unter der Straße, Brücken S002 F.5 -> D.5 über die Straße und S003 D.5 -> E.5 mit 35 m Spannweite).
## Alles über die ECHTEN Wege des Spiels – der Klick geht durch main._handle_move_click mit einem projizierten Bildpunkt
## (hud.target_info.mouse_override zuerst, damit Zeiger und Klick dieselbe Tür sehen):
##   a) Agenten 0+1 auf der Straße, Klick auf die Kiosktür E001: Treppenzeiger, beide laufen hin und GEHEN DIE TREPPE SICHTBAR
##      HINUNTER (Etappe 3b, Nutzer: „treppe benutzen animation, nicht beamen“): nie unsichtbar (is_visible_in_tree), kein Sprung
##      über STEP_MAX je Physikbild, im Schacht fällt die Höhe jedes Reisenden stetig (nie mehr als RISE_TOL zurück), über viele
##      Bilder; solange einer unter der Straße auf der Treppe ist, liegt ein Schnittvolumen „stair“ (passages.stair_spaces) und der
##      Boden über ihm ist offen; der Kamera-Pivot folgt dem ersten Ausgewählten Stufe für Stufe; Kolonne: einer nach dem anderen
##      (Abstand ≥ COLUMN_GAP Bilder), im Schacht nie näher als STAIR_SPACING und nie überholt. Dann stehen beide in A.B1 (floor_of 28),
##      door_passed(true) genau einmal, Schnitt offen, Kamera unten.
##   b) Klick auf den leuchtenden EXIT unten: dieselbe Treppe sichtbar HINAUF (gleiche Prüfungen, Höhe steigt stetig), wieder auf
##      der Straße an E001 (floor_of -1), Schnitt zu, Kamera oben.
##   c) Klick auf den Platzkiosk E002: unten im Tunnel T002 (Haus C, B1), dann ohne Halt tief nach C.B1 (kein Türpaar:
##      der ganze Gang gehört C).
##   d) Langer Tunnel T003 A.B1 -> D.B1: kein Halt, genau ein Besitzwechsel (door_passed false A, true D), floor_of bleibt 28,
##      der Schnitt folgt (Fenster wandert, Boden über dem Agenten offen).
##   e) Lange Brücken S002 F.5 -> D.5 (über die Straße) und S003 D.5 -> E.5 (35 m): kein Halt, kein Sturz, nie versteckt.
##   f) Einsturz von D: Tunnel T003 bekommt die Schuttwand, die D-Hälften beider Brücken fallen, Agent in E.5 bleibt ruhig,
##      die Kiosks sind unberührt. Dann Einsturz von A: E001 ist tot (Schild aus), ein Klick darauf meldet
##      „ENTRANCE BLOCKED“, niemand läuft los; E002 (gehört C) lebt weiter.
## Ausgabe: Zeilen „UG_STAGE3 …“, zuletzt „UG_STAGE3 PASS“ oder „UG_STAGE3 FAIL: <Gründe>“; danach endet das Spiel.
## Aufruf (Git-Bash, über den Sperr-Läufer):
##   UG_MISSION=res://missions/ug_test.json UG_DRIVER=res://tools/underground_tests/ug_stage3_driver.gd UG_FRAMES=400000 \
##     python -I <scratchpad>/godot_run.py --timeout 900 --log <log> -- --headless \
##       --path . --script res://tools/underground_tests/ug_boot.gd
## UG_TRACE=1 druckt beim Laufen alle 20 Bilder die Lage. UG_CASE=c|d|e|f beginnt gleich mit diesem Teil (Fehlersuche; die
## Abnahme ist der volle Lauf ohne UG_CASE). Zeitgrenzen zählen PHYSIKBILDER (60 je Spielsekunde).

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")

const B1 := 28
const BRIDGE_LEVEL := 5
const CELLAR_KIOSK := "E001"
const PLAZA_KIOSK := "E002"
const PLAZA_TUNNEL := "T002"
const LONG_TUNNEL := "T003"
const STREET_BRIDGE := "S002"
const LONG_BRIDGE := "S003"
const LONG_TUNNEL_MIN := 24.0      # = UndergroundPlan.LONG_TUNNEL_LENGTH.x
const LONG_BRIDGE_MIN := 16.0      # = SkybridgeKit.LONG_SPAN
const WAIT_INTRO_FRAMES := 2400
const SETTLE_FRAMES := 45
const AIM_FRAMES := 24             # Zeiger ruht so lange auf der Tür, bevor geklickt wird (Türliste alle 0,25 s neu)
const CAMERA_FRAMES := 120
const TRANSIT_FRAMES := 1500       # Hinlaufen (bis ~35 m Renntempo in der Kolonne) + Config.ENTRANCE_TIME
const WALK_FRAMES := 2400          # 40 s je Laufstück (der lange Tunnel ist ~60 m Weg)
const SAMPLE_FRAMES := 60
const MIN_PROGRESS := 0.5
const PASSAGE_ZONE := 2.0
const YIELD_RANGE := 2.0
const GAIT_SPEED := 3.0
const TIME_SLACK := 1.6
const TIME_GRACE := 120
const COLLAPSE_FRAMES := 600
const DOOR_NEAR := 4.0             # nach dem Auftauchen höchstens so weit (m) von der Kiosktür
const SPOT_NEAR := 3.0             # nach dem Abtauchen höchstens so weit (m) vom Absetzpunkt unten
# Treppengang (Etappe 3b): Gehen statt Beamen
const STEP_MAX := 0.3              # größte Ortsänderung (m) einer Figur in einem Physikbild (Rennen 6 m/s = 0,1 m)
const SHAFT_BELOW := 0.3           # „im Schacht“: so weit (m) unter der Kiosk-Türschwelle
const RISE_TOL := 0.08             # im Schacht darf die Höhe so weit (m) gegen die Laufrichtung zurück (Rasten aufs Netz unten)
const SILL_TOL := 0.25             # oberhalb des Schachts: höchstens so weit (m) über der Türschwelle (Kioskboden 0,12 m)
const STAIR_MIN_FRAMES := 40       # so viele Bilder (mindestens) macht jeder im Schacht Höhe in Laufrichtung – seit 2026-10-20 läuft
                                   # die Treppe im Tempo draußen (Rennen 6 m/s: gemessen 57–60 Bilder; vorher 60 bei 1,4 m/s)
const COLUMN_GAP := 10             # Bilder zwischen zwei Reisenden der Kolonne: passages._gap_for = STAIR_SPACING 1,2 m / Tempo
                                   # (Rennen 6 m/s = 12 Bilder, Gehen 24; der Abstand selbst steht in STAIR_SPACING)
const BELOW_STREET := 1.0          # Schnitt-/Kamera-Prüfung: so weit (m) unter der Türschwelle
const PIVOT_NEAR := 0.3            # Pivot (pivot_abs_y) so nah (m) an der Fußhöhe des ersten Ausgewählten auf der Treppe
const STAIR_SPACING := 0.6         # Kolonne im Schacht: zwei Reisende nie näher (m) – sonst laufen sie ineinander (Kollision aus)

var _main: Node
var _bi: Object
var _pass: Object
var _squad: Object
var _rig: Node3D
var _ti: Object
var _agents: Array = []
var _a: Object
var _c: Object
var _d: Object
var _e: Object
var _f: Object
var _fails: Array[String] = []
var _state := "wait"
var _frames := 0
var _trace := false
# Ereignisse (alle Agenten): [Bild, Agent, entered, Haus] bzw. [Bild, Agent, Ebene, Haus]
var _door_events: Array = []
var _floor_events: Array = []
# Klick über den echten Pfad
var _click_point := Vector3.ZERO
var _click_expect := ""            # "down" | "up" | "blocked"
var _click_next := ""
var _click_hint := ""
var _aim_frames := 0
var _settle_next := ""
# Durchfahrt
var _riders: Array = []
var _want_level := -1
var _want_entry: Object
var _transit_next := ""
var _hidden_at := {}               # Agent -> erstes Bild unsichtbar (visible false oder nicht is_visible_in_tree)
var _transit_seen := {}            # Agent -> in_transit gesehen
# Treppengang (Etappe 3b)
var _stair_door := Vector3.INF     # Türschwelle des benutzten Kiosks
var _stair_id := ""
var _prev_pos := {}                # Agent -> Lage im vorigen Physikbild
var _max_step := 0.0
var _max_step_text := ""
var _walk_seen := {}               # Agent -> in_walk_transit gesehen
var _path_start := {}              # Agent -> erstes Bild auf der Bahn (is_on_script_path)
var _path_end := {}                # Agent -> letztes Bild auf der Bahn
var _y_run := {}                   # Agent -> tiefste (hinunter) bzw. höchste (hinauf) Höhe im Schacht bisher
var _y_prev := {}                  # Agent -> Höhe im vorigen Bild auf der Bahn
var _steps := {}                   # Agent -> Bilder im Schacht mit Höhe in Laufrichtung
var _backs: Array[String] = []     # Bilder gegen die Laufrichtung im Schacht
var _sill_bad: Array[String] = []  # Bilder über der Türschwelle (+SILL_TOL)
var _below_frames := 0             # Bilder: ein Reisender auf der Treppe unter der Straße
var _below_space := 0              # ... davon mit Schnittvolumen kind "stair" dieses Kiosks
var _below_cut := 0                # ... davon mit offenem Boden über ihm
var _pivot_min := INF
var _pivot_frames := 0             # Bilder: erster Ausgewählter auf der Treppe im Schacht
var _pivot_follow := 0             # ... davon mit dem Pivot an seiner Fußhöhe
var _pair_min := INF               # kleinster Abstand zweier Reisender, solange beide im Schacht auf der Bahn sind
var _pair_text := ""
var _overtakes: Array[String] = [] # im Schacht überholt (die Spätere tiefer bzw. höher als die Frühere)
# Laufstück
var _agent: Node3D
var _walk_name := ""
var _walk_from := Vector3.ZERO
var _walk_to := Vector3.ZERO
var _walk_level := 0
var _walk_floor_y := 0.0
var _walk_start: Object
var _walk_end: Object
var _walk_passage := ""
var _walk_pairs := 1
var _walk_next := ""
var _walk_bridge := false
var _sample_at := Vector3.ZERO
var _stops: Array[String] = []
var _yields: Array[String] = []
var _near_min := INF
var _near_name := ""
var _walkers: Array = []
var _frame_limit := WALK_FRAMES
var _levels_seen := {}
var _hidden_frames := 0
var _y_min := INF
var _y_max := -INF
var _on_annex_frames := 0
var _cut_samples := 0
var _cut_open := 0
var _window_first := Vector3.INF
var _window_last := Vector3.INF
var _window_span := 0.0
var _chunks_max := 0
# Einsturz
var _collapse_target: Object
var _drop_bodies: Array = []
var _drop_y0: Array[float] = []
var _drop_done: Array[bool] = []
var _calm_agent: Node3D
var _calm_level := -1
var _calm_entry: Object


func _say(text: String) -> void:
	print("UG_STAGE3 " + text)


func _check(ok: bool, what: String) -> bool:
	if ok:
		_say("ok   " + what)
	else:
		_say("FAIL " + what)
		_fails.append(what)
	return ok


func _goto(state: String) -> void:
	_state = state
	_frames = 0


func _finish() -> void:
	if _ti != null:
		_ti.set("mouse_override", Vector2(-1.0, -1.0))
	if _fails.is_empty():
		_say("PASS")
	else:
		print("UG_STAGE3 FAIL: " + "; ".join(_fails))
	_goto("done")
	get_tree().quit(0 if _fails.is_empty() else 1)


func _physics_process(_delta: float) -> void:
	_frames += 1
	match _state:
		"wait":
			_wait_world()
		"settle":
			if _frames >= SETTLE_FRAMES:
				_after_settle()
		"aim":
			_aim()
		"transit":
			_transit()
		"walk":
			_walk()
		"settle_walk":
			_settle_walk()
		"collapse":
			_collapse_wait()
		"blocked_wait":
			_blocked_wait()
		"done":
			pass


# --- Welt, Häuser, Durchgänge ----------------------------------------------------------------------------------------

func _wait_world() -> void:
	_main = get_tree().current_scene
	if _main == null:
		return
	var nav: Variant = _main.get("navigation")
	var interiors: Variant = _main.get("interiors")
	var squad: Variant = _main.get("squad")
	if not (nav is Object) or not (interiors is Object) or not (squad is Object):
		return
	if not bool((nav as Object).call("is_ready")):
		return
	if ((squad as Object).get("agents") as Array).is_empty() or ((interiors as Object).get("entries") as Array).is_empty():
		return
	if _main.get("_intro") != null and _frames < WAIT_INTRO_FRAMES:
		return
	_bi = interiors
	_squad = squad
	_rig = _main.get("camera_rig")
	var hud: Object = _main.get("hud")
	_ti = hud.get("target_info") if hud != null else null
	_trace = OS.get_environment("UG_TRACE").strip_edges() == "1"
	_agents = (_squad.get("agents") as Array).duplicate()
	_say("world ready after %d physics frames, %d agents" % [_frames, _agents.size()])
	for e: Variant in _bi.get("entries"):
		var o: Object = e
		var body: Node3D = o.get("body")
		var id := String(body.get_meta("layout_id", "")) if body.has_meta("layout_id") else ""
		match id:
			"B020":
				_a = o
			"B022":
				_c = o
			"B023":
				_d = o
			"B024":
				_e = o
			"B025":
				_f = o
	if not _check(_a != null and _c != null and _d != null and _e != null and _f != null, "houses A C D E F (B020/22/23/24/25) found"):
		_finish()
		return
	var p: Variant = _main.get("passages")
	_pass = p if p is Object and is_instance_valid(p) else null
	if not _check(_pass != null and _ti != null and _agents.size() >= 3, "main.passages, hud.target_info and 3+ agents"):
		_finish()
		return
	_say("passages stats %s" % str(_pass.call("stats")))
	# HARTE REGELN: Kiosk-Körper unter „Underground“ (Passages), nie unter einer Navigationswurzel; die Ausstanzung ist nach dem
	# Bake weg (BAKE_TEMP_GROUP)
	for root_name: String in ["sidewalks", "streets"]:
		var nav_root: Variant = (nav as Object).get(root_name)
		if nav_root is Node:
			_check(not (nav_root as Node).is_ancestor_of(_pass as Node), "Passages not under navigation.%s" % root_name)
			var carves := (nav_root as Node).find_children("KioskCarve*", "", true, false)
			_check(carves.is_empty(), "kiosk carve obstacles under navigation.%s freed after the bake (%d left)" % [root_name,
				carves.size()])
	var ug: Node = (_pass as Node).get_node_or_null("Underground")
	_check(ug != null and ug.get_node_or_null("Kiosk_" + CELLAR_KIOSK) != null and ug.get_node_or_null("Kiosk_" + PLAZA_KIOSK) != null,
		"kiosk bodies Kiosk_E001 / Kiosk_E002 under Passages/Underground")
	# Datensätze
	var k1: Dictionary = _pass.call("entrance_info", CELLAR_KIOSK)
	var k2: Dictionary = _pass.call("entrance_info", PLAZA_KIOSK)
	if not _check(not k1.is_empty() and not k2.is_empty(), "entrances %s and %s registered" % [CELLAR_KIOSK, PLAZA_KIOSK]):
		_finish()
		return
	_say("E001 %s" % _kiosk_text(k1))
	_say("E002 %s" % _kiosk_text(k2))
	_check(String(k1["kind"]) == "cellar" and k1["entry"] == _a and int(k1["level"]) == B1 and bool(k1["usable"]),
		"E001: cellar kiosk to A.B1, usable")
	_check(String(k2["kind"]) == "plaza" and k2["entry"] == _c and String(k2["tunnel"]) == PLAZA_TUNNEL and bool(k2["usable"]),
		"E002: plaza kiosk via T002 to C.B1, usable")
	var exit_info: Dictionary = _bi.call("opening_world", _a, B1, CELLAR_KIOSK)
	_check(not exit_info.is_empty() and not bool(exit_info["passable"]), "E001: closed EXIT opening in the A.B1 wall (passable false)")
	var t2: Dictionary = _pass.call("info", PLAZA_TUNNEL)
	var t3: Dictionary = _pass.call("info", LONG_TUNNEL)
	var s2: Dictionary = _pass.call("info", STREET_BRIDGE)
	var s3: Dictionary = _pass.call("info", LONG_BRIDGE)
	if not _check(not t2.is_empty() and not t3.is_empty() and not s2.is_empty() and not s3.is_empty(),
			"passages T002 T003 S002 S003 registered"):
		_finish()
		return
	_check(String(t2["entrance"]) == PLAZA_KIOSK and _end_is(t2, 0, _c, B1), "T002: from C.B1 to the plaza kiosk (dead end)")
	var end_t2: Dictionary = _bi.call("passage_end", _c, PLAZA_TUNNEL)
	_check(not end_t2.is_empty(), "T002: core knows its dead end (passage_end)")
	var t3_len := _len(t3["pts"])
	_check(_end_is(t3, 0, _a, B1) and _end_is(t3, 1, _d, B1) and t3_len >= LONG_TUNNEL_MIN and (t3["pts"] as PackedVector3Array).size() >= 3,
		"T003: long bent tunnel A.B1 -> D.B1 (%.1f m, %d points)" % [t3_len, (t3["pts"] as PackedVector3Array).size()])
	_check(_end_is(s2, 0, _f, BRIDGE_LEVEL) and _end_is(s2, 1, _d, BRIDGE_LEVEL), "S002: F.5 -> D.5 across the street (%.1f m)" % _len(s2["pts"]))
	var s3_len := _len(s3["pts"])
	_check(_end_is(s3, 0, _d, BRIDGE_LEVEL) and _end_is(s3, 1, _e, BRIDGE_LEVEL) and s3_len >= LONG_BRIDGE_MIN,
		"S003: long bridge D.5 -> E.5 (%.1f m)" % s3_len)
	_bi.connect("door_passed", _on_door_passed)
	_bi.connect("floor_changed", _on_floor_changed)
	# Wiring (main.gd -> passages.setup_play): Trupp und Banner
	_check(_pass.get("squad") == _squad, "passages knows the squad (setup_play)")
	var banner: Variant = _pass.get("banner")
	_check(banner is Object and is_instance_valid(banner) and (banner as Object).has_method("post"), "passages knows the banner")
	# a) Agenten 0 + 1 auswählen, Klick auf die Kiosktür
	_squad.call("select", 0)
	_squad.call("select", 1, true)
	match OS.get_environment("UG_CASE").strip_edges():
		"c":
			_riders = [_agents[0], _agents[1]]
			_want_level = B1
			_want_entry = _c
			_start_click(k2["door"], "down", "c_check", "ENTER TUNNEL")
			return
		"d":
			_d_start()
			return
		"e":
			_squad.call("select", 0)
			_e_start()
			return
		"f":
			_squad.call("select", 0)
			_bi.call("arrive_on_level", _agents[0], _e, BRIDGE_LEVEL)
			var spot: Vector3 = _bi.call("lift_spot", _e, BRIDGE_LEVEL)
			(_agents[0] as Node3D).global_position = spot + Vector3(0.0, 0.05, 0.0)
			(_agents[0] as Node3D).call("move_to", spot)
			_settle_next = "f_go"
			_goto("settle_walk")
			return
	for i in 2:
		_check(int(_bi.call("floor_of", _agents[i])) < 0, "agent %d starts on the street" % i)
	_start_click(k1["door"], "down", "a_check", "ENTER")
	_riders = [_agents[0], _agents[1]]
	_want_level = B1
	_want_entry = _a


func _kiosk_text(k: Dictionary) -> String:
	return "kind %s door %s stand %s mouth %s spot %s entry %s level %d alive %s" % [k["kind"], str(k["door"]), str(k["stand"]),
		str(k["mouth"]), str(k["spot"]), str(_bi.call("building_code", k["entry"])) if k["entry"] != null else "-",
		int(k["level"]), str(k["alive"])]


func _end_is(info: Dictionary, i: int, entry: Object, level: int) -> bool:
	var ends: Array = info["ends"]
	return ends.size() == 2 and (ends[i] as Dictionary)["entry"] == entry and int((ends[i] as Dictionary)["level"]) == level


func _len(pts: PackedVector3Array) -> float:
	var t := 0.0
	for k in range(1, pts.size()):
		t += Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).length()
	return t


func _on_door_passed(walker: Node3D, entered: bool) -> void:
	_door_events.append([_frames, walker, entered, _bi.call("building_of", walker)])
	if _trace:
		_say("trace door_passed %s %s in %s at %s" % [walker.name, str(entered), str(_bi.call("building_code",
			_bi.call("building_of", walker))), str(walker.global_position)])


func _on_floor_changed(walker: Node3D, entry, level: int) -> void:
	_floor_events.append([_frames, walker, level, entry])


func _doors_of(agent: Node3D) -> Array:
	var out: Array = []
	for ev: Array in _door_events:
		if ev[1] == agent:
			out.append(ev)
	return out


# --- Klick über main._handle_move_click ------------------------------------------------------------------------------

func _start_click(point: Vector3, expect: String, next: String, hint: String) -> void:
	_click_point = point
	_click_expect = expect
	_click_next = next
	_click_hint = hint
	_aim_frames = 0
	_door_events.clear()
	_floor_events.clear()
	_hidden_at.clear()
	_transit_seen.clear()
	_stair_reset(point)
	_rig.call("focus_on", point)
	_goto("aim")


## Bildpunkt (Fensterkoordinaten, wie InputEvent.position) eines Weltpunkts – Pixel-Look: Render-Viewport mal PIXEL_SCALE.
func _screen_of(world: Vector3) -> Vector2:
	var cam: Camera3D = _rig.get("camera")
	var scale := 1.0
	var render: Variant = _main.get("_render_viewport")
	if render is Viewport and render != _main.get_viewport():
		scale = float(Config.PIXEL_SCALE)
	return cam.unproject_position(world) * scale


func _aim() -> void:
	# Kamera fährt erst hin (focus_on, wie die Leertaste), dann ruht der Zeiger AIM_FRAMES auf der Tür
	var flat := Vector2(_rig.global_position.x - _click_point.x, _rig.global_position.z - _click_point.z).length()
	if flat > 1.0 and _frames < CAMERA_FRAMES:
		return
	var screen := _screen_of(_click_point)
	_ti.set("mouse_override", screen)
	_aim_frames += 1
	if _aim_frames < AIM_FRAMES:
		return
	var hovered: Vector3 = _ti.call("hovered_entrance")
	var cursor := int(_ti.get("_cursor"))
	_say("aim at %s (%s): screen %s, camera %s, cursor %d, hovered_entrance %s" % [str(_click_point), _click_expect,
		str(screen), str(_rig.global_position), cursor, str(hovered)])
	if _click_expect == "blocked":
		_check(not hovered.is_finite(), "dead kiosk: no stairs cursor over E001")
	else:
		var near := hovered.is_finite() and hovered.distance_to(_click_point) < 0.1
		_check(near, "stairs cursor over the %s door (%s)" % ["street" if _click_expect == "down" else "EXIT", _click_hint])
	# Treffer über den ECHTEN Klickpfad (Bodenstrahl, click_target, passages.handle_click vor dem Aufzug)
	var serials := {}
	for agent: Variant in _squad.call("selected_agents"):
		serials[agent] = int((agent as Object).get("order_serial"))
	var trips_before := (_pass.get("_trips") as Array).size()
	var banner_before := _banner_count("ENTRANCE BLOCKED")
	_main.call("_handle_move_click", screen, false)
	_ti.set("mouse_override", Vector2(-1.0, -1.0))
	var trips_after := (_pass.get("_trips") as Array).size()
	_say("click sent: trips %d -> %d, BLOCKED banners %d -> %d" % [trips_before, trips_after, banner_before,
		_banner_count("ENTRANCE BLOCKED")])
	if _click_expect == "blocked":
		_check(_banner_count("ENTRANCE BLOCKED") > banner_before, "click on dead E001 posts ENTRANCE BLOCKED")
		_check(trips_after == 0, "click on dead E001 starts no walk to the kiosk")
		_goto("blocked_wait")
		return
	_check(trips_after > trips_before or _transit_count() > 0, "click on the %s door started a kiosk trip" % _click_expect)
	_goto("transit")


func _transit_count() -> int:
	return (_pass.get("_transits") as Array).size()


func _banner_count(text: String) -> int:
	var banner: Variant = _pass.get("banner")
	if not (banner is Object) or not is_instance_valid(banner):
		return 0
	var n := 0
	var messages: Variant = (banner as Object).get("_messages")
	if messages is Array:
		for m: Variant in messages:
			if m is Dictionary and String((m as Dictionary).get("text", "")) == text:
				n += 1
	return n


# --- Durchfahrt ------------------------------------------------------------------------------------------------------

func _transit() -> void:
	var all_there := true
	_stair_track()
	for w: Variant in _riders:
		var agent := w as Node3D
		if (not agent.visible or not agent.is_visible_in_tree()) and not _hidden_at.has(agent):
			_hidden_at[agent] = _frames
		if bool(_bi.call("in_transit", agent)):
			_transit_seen[agent] = true
		var level := int(_bi.call("floor_of", agent))
		var there: bool = agent.visible and level == _want_level and (_want_entry == null or _bi.call("building_of", agent) == _want_entry) \
			and not bool(agent.call("is_on_script_path"))
		if not there:
			all_there = false
	if _trace and _frames % 30 == 0:
		var banner: Variant = _pass.get("banner")
		var messages: Variant = (banner as Object).get("_messages") if banner is Object else []
		_say("trace transit f%d trips %d transits %d banner %s" % [_frames, (_pass.get("_trips") as Array).size(), _transit_count(),
			str((messages as Array).map(func(m: Dictionary) -> String: return String(m.get("text", "")))) if messages is Array else "-"])
		for w: Variant in _riders:
			var agent := w as Node3D
			var na: NavigationAgent3D = agent.get("nav_agent")
			_say("trace   %s at %s visible %s floor %d target %s serial %d" % [agent.name, str(agent.global_position),
				str(agent.visible), int(_bi.call("floor_of", agent)), str(na.target_position) if na != null else "-",
				int(agent.get("order_serial"))])
	if not all_there and _frames < TRANSIT_FRAMES:
		return
	var text := ""
	for w: Variant in _riders:
		var agent := w as Node3D
		text += "%s: floor %d in %s at %s hidden@%s transit %s; " % [agent.name, int(_bi.call("floor_of", agent)),
			str(_bi.call("building_code", _bi.call("building_of", agent))), str(agent.global_position),
			str(_hidden_at.get(agent, "-")), str(_transit_seen.get(agent, false))]
	_say("transit %s done after %d frames: %s" % [_click_expect, _frames, text])
	_check(all_there, "transit %s: every rider arrived (floor_of %d%s) within %d frames" % [_click_expect, _want_level,
		" in " + str(_bi.call("building_code", _want_entry)) if _want_entry != null else "", TRANSIT_FRAMES])
	_stair_verdict()
	_goto("settle")


# --- Treppengang (Etappe 3b): sichtbar gehen statt beamen ------------------------------------------------------------

## Messung je Klick zurücksetzen; der Kiosk ist der, dessen Tür bzw. EXIT angeklickt wird.
func _stair_reset(point: Vector3) -> void:
	_stair_door = Vector3.INF
	_stair_id = ""
	for id: String in [CELLAR_KIOSK, PLAZA_KIOSK]:
		var k: Dictionary = _pass.call("entrance_info", id)
		if k.is_empty():
			continue
		for key: String in ["door", "mouth"]:
			var q: Variant = k.get(key, Vector3.INF)
			if q is Vector3 and (q as Vector3).is_finite() and (q as Vector3).distance_to(point) < 0.1:
				_stair_id = id
				_stair_door = k["door"]
	_prev_pos.clear()
	_max_step = 0.0
	_max_step_text = ""
	_walk_seen.clear()
	_path_start.clear()
	_path_end.clear()
	_y_run.clear()
	_y_prev.clear()
	_steps.clear()
	_backs.clear()
	_sill_bad.clear()
	_below_frames = 0
	_below_space = 0
	_below_cut = 0
	_pivot_min = INF
	_pivot_frames = 0
	_pivot_follow = 0
	_pair_min = INF
	_pair_text = ""
	_overtakes.clear()


## Ein Physikbild der Durchfahrt messen: Sprünge, Bahn, Höhenverlauf im Schacht, Schnittvolumen, Kamera.
func _stair_track() -> void:
	if _click_expect != "down" and _click_expect != "up":
		return
	var down := _click_expect == "down"
	var top := _stair_door.y if _stair_door.is_finite() else 0.0
	var any_below := false
	var below_at := Vector3.INF
	for w: Variant in _riders:
		var agent := w as Node3D
		var at := agent.global_position
		if _prev_pos.has(agent):
			var step := at.distance_to(_prev_pos[agent])
			if step > _max_step:
				_max_step = step
				_max_step_text = "%s f%d %s -> %s" % [agent.name, _frames, str(_prev_pos[agent]), str(at)]
		_prev_pos[agent] = at
		if _bi.has_method("in_walk_transit") and bool(_bi.call("in_walk_transit", agent)):
			_walk_seen[agent] = true
		if not bool(agent.call("is_on_script_path")):
			continue
		if not _path_start.has(agent):
			_path_start[agent] = _frames
		_path_end[agent] = _frames
		if at.y > top - SHAFT_BELOW:
			if at.y > top + SILL_TOL and _sill_bad.size() < 4:
				_sill_bad.append("%s f%d y %.2f (sill %.2f)" % [agent.name, _frames, at.y, top])
			_y_prev.erase(agent)
			continue
		# im Schacht: Höhe läuft in Laufrichtung, nie mehr als RISE_TOL hinter dem bisher Erreichten zurück
		var run: float = _y_run.get(agent, at.y)
		var back := at.y > run + RISE_TOL if down else at.y < run - RISE_TOL
		if back and _backs.size() < 6:
			_backs.append("%s f%d y %.2f (reached %.2f)" % [agent.name, _frames, at.y, run])
		_y_run[agent] = minf(run, at.y) if down else maxf(run, at.y)
		if _y_prev.has(agent):
			var dy := at.y - float(_y_prev[agent])
			if (dy < -0.001 and down) or (dy > 0.001 and not down):
				_steps[agent] = int(_steps.get(agent, 0)) + 1
		_y_prev[agent] = at.y
		if at.y < top - BELOW_STREET:
			any_below = true
			if not below_at.is_finite():
				below_at = at
	# Kolonne im Schacht: Abstand und Reihenfolge (nach Losgehen) je Paar
	var in_shaft: Array = []
	for w: Variant in _riders:
		var agent := w as Node3D
		if _path_start.has(agent) and bool(agent.call("is_on_script_path")) and agent.global_position.y < top - SHAFT_BELOW:
			in_shaft.append(agent)
	in_shaft.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_path_start[a]) < int(_path_start[b]))
	for i in range(1, in_shaft.size()):
		var first := in_shaft[i - 1] as Node3D
		var later := in_shaft[i] as Node3D
		var d := first.global_position.distance_to(later.global_position)
		if d < _pair_min:
			_pair_min = d
			_pair_text = "%s/%s f%d at %s / %s" % [first.name, later.name, _frames, str(first.global_position), str(later.global_position)]
		var passed := later.global_position.y < first.global_position.y - 0.05 if down else later.global_position.y > first.global_position.y + 0.05
		if passed and _overtakes.size() < 4:
			_overtakes.append("%s passed %s f%d (y %.2f / %.2f)" % [later.name, first.name, _frames, later.global_position.y,
				first.global_position.y])
	if any_below:
		_below_frames += 1
		for sp: Dictionary in _pass.call("stair_spaces"):
			if String(sp.get("kind", "")) == "stair" and String(sp.get("entrance", "")) == _stair_id:
				_below_space += 1
				break
		if _ground_cut_over(below_at):
			_below_cut += 1
	# Kamera: der erste Ausgewählte (dem die Kamera folgt), solange er im Schacht auf der Bahn ist
	var picked: Array = _squad.call("selected_agents")
	var cam_agent: Node3D = picked[0] if not picked.is_empty() else null
	var abs_y: Variant = _rig.get("pivot_abs_y")
	if abs_y is float and is_finite(float(abs_y)):
		_pivot_min = minf(_pivot_min, float(abs_y))
	if cam_agent != null and bool(cam_agent.call("is_on_script_path")) and cam_agent.global_position.y < top - SHAFT_BELOW:
		_pivot_frames += 1
		if abs_y is float and is_finite(float(abs_y)) and absf(float(abs_y) - cam_agent.global_position.y) <= PIVOT_NEAR:
			_pivot_follow += 1


## Urteil über den Treppengang nach der Durchfahrt (hinunter und hinauf).
func _stair_verdict() -> void:
	if _click_expect != "down" and _click_expect != "up":
		return
	var tag := "transit %s via %s" % [_click_expect, _stair_id]
	var order: Array = _riders.duplicate()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_path_start.get(a, 1 << 30)) < int(_path_start.get(b, 1 << 30)))
	var text := ""
	for w: Variant in order:
		text += "%s path f%s..f%s steps %d walk %s; " % [(w as Node).name, str(_path_start.get(w, "-")), str(_path_end.get(w, "-")),
			int(_steps.get(w, 0)), str(_walk_seen.get(w, false))]
	_say("%s: %s max step %.3f m (%s), below-street frames %d (stair space %d, ground cut %d), pivot min %s follow %d/%d" % [tag,
		text, _max_step, _max_step_text, _below_frames, _below_space, _below_cut, str(_pivot_min), _pivot_follow, _pivot_frames])
	for b: String in _backs:
		_say("%s: against the walking direction %s" % [tag, b])
	for b: String in _sill_bad:
		_say("%s: above the kiosk sill %s" % [tag, b])
	_check(_hidden_at.is_empty(), "%s: nobody vanished, every rider visible the whole time (hidden %s)" % [tag, str(_hidden_at.values())])
	_check(_max_step <= STEP_MAX, "%s: no jump (largest move in one physics frame %.3f m <= %.2f)" % [tag, _max_step, STEP_MAX])
	var all_walked := true
	var all_steps := true
	for w: Variant in _riders:
		if not _path_start.has(w) or not bool(_walk_seen.get(w, false)):
			all_walked = false
		if int(_steps.get(w, 0)) < STAIR_MIN_FRAMES:
			all_steps = false
	_check(all_walked, "%s: every rider walked the stair path (follow_script_path + begin_walk_transit)" % tag)
	_check(all_steps and _backs.is_empty() and _sill_bad.is_empty(),
		"%s: height %s steadily on the stairs over many frames (>= %d each, %d back steps, %d above the sill)" % [tag,
		"falls" if _click_expect == "down" else "rises", STAIR_MIN_FRAMES, _backs.size(), _sill_bad.size()])
	_check(_below_frames >= 30 and _below_space >= _below_frames and float(_below_cut) >= float(_below_frames) * 0.9,
		"%s: below the street a 'stair' cut volume is active and the ground above is open (%d frames, space %d, cut %d)" % [tag,
		_below_frames, _below_space, _below_cut])
	_check(_pivot_frames >= 30 and float(_pivot_follow) >= float(_pivot_frames) * 0.9 and _pivot_min < -1.0,
		"%s: camera pivot follows the selected agent through the shaft (%d/%d frames, min %s)" % [tag, _pivot_follow, _pivot_frames,
		str(_pivot_min)])
	# Kolonne: einer nach dem anderen, im Schacht mit Abstand und ohne Überholen
	for t: String in _overtakes:
		_say("%s: overtaken in the shaft %s" % [tag, t])
	var column := order.size() == _riders.size()
	for i in range(1, order.size()):
		var a: Variant = order[i - 1]
		var b: Variant = order[i]
		if not _path_start.has(a) or not _path_start.has(b):
			column = false
			continue
		if int(_path_start[b]) - int(_path_start[a]) < COLUMN_GAP:
			column = false
	_check(column and _overtakes.is_empty() and _pair_min >= STAIR_SPACING,
		"%s: companions follow in column order (>= %d frames apart, closest pair in the shaft %.2f m >= %.2f, %d overtakes; %s)" % [tag,
		COLUMN_GAP, _pair_min, STAIR_SPACING, _overtakes.size(), _pair_text])


func _after_settle() -> void:
	match _click_next:
		"a_check":
			_a_check()
		"b_check":
			_b_check()
		"c_check":
			_c_check()
		_:
			_finish()


func _ground_cut_over(p: Vector3) -> bool:
	return UndergroundView.is_cut(Vector3(p.x, Terrain.ground_at(p.x, p.z), p.z))


## a) unten in A.B1
func _a_check() -> void:
	var k1: Dictionary = _pass.call("entrance_info", CELLAR_KIOSK)
	var lead := _agents[0] as Node3D
	var mate := _agents[1] as Node3D
	var floor_y := float(_bi.call("floor_world_y", _a, B1))
	for agent: Node3D in [lead, mate]:
		var d := Vector2(agent.global_position.x - (k1["spot"] as Vector3).x, agent.global_position.z - (k1["spot"] as Vector3).z).length()
		_check(int(_bi.call("floor_of", agent)) == B1 and _bi.call("building_of", agent) == _a and absf(agent.global_position.y - floor_y) < 0.4
			and d < SPOT_NEAR, "a) %s stands in A.B1 at the kiosk exit (%.1f m from the drop spot, y %.2f / floor %.2f)" % [
			agent.name, d, agent.global_position.y, floor_y])
	_check(_path_start.has(lead) and _path_start.has(mate), "a) companion (agent 1) came down the same stair (path start f%s / f%s)" % [
		str(_path_start.get(lead, "-")), str(_path_start.get(mate, "-"))])
	var doors := _doors_of(lead)
	_check(doors.size() == 1 and bool(doors[0][2]) and doors[0][3] == _a, "a) lead: exactly one door_passed(true) into A (%d events)" % doors.size())
	var floors := 0
	for ev: Array in _floor_events:
		if ev[1] == lead and int(ev[2]) == B1:
			floors += 1
	_check(floors >= 1, "a) floor_changed(B1) for the lead")
	_check(bool(_bi.call("is_underground", lead)), "a) is_underground(lead)")
	var spaces := 0
	for s: Dictionary in _bi.call("underground_spaces"):
		if String(s["kind"]) == "basement" and s["entry"] == _a:
			spaces += 1
	_check(spaces >= 1 and _ground_cut_over(lead.global_position), "a) underground view open over the lead (spaces %d, ground above cut %s)"
		% [spaces, str(_ground_cut_over(lead.global_position))])
	var abs_y: Variant = _rig.get("pivot_abs_y")
	_check(abs_y is float and is_finite(float(abs_y)) and float(abs_y) < -1.0, "a) camera pivot dived (pivot_abs_y %s)" % str(abs_y))
	var sound: Variant = _pass.get("sfx")
	if not (sound is Object):
		sound = _bi.get("sfx")
	_check(sound is Object and is_instance_valid(sound), "a) a sound player for the kiosk door exists")
	# b) EXIT unten anklicken
	_riders = [lead, mate]
	_want_level = Levels.OUTSIDE
	_want_entry = null
	_start_click(k1["mouth"], "up", "b_check", "EXIT TO STREET")


## b) wieder auf der Straße an E001
func _b_check() -> void:
	var k1: Dictionary = _pass.call("entrance_info", CELLAR_KIOSK)
	var door: Vector3 = k1["door"]
	for w: Variant in _riders:
		var agent := w as Node3D
		var d := Vector2(agent.global_position.x - door.x, agent.global_position.z - door.z).length()
		_check(int(_bi.call("floor_of", agent)) == Levels.OUTSIDE and _bi.call("building_of", agent) == null and agent.visible
			and d < DOOR_NEAR and absf(agent.global_position.y - door.y) < 0.6,
			"b) %s back on the street at E001 (%.1f m from the door, y %.2f)" % [agent.name, d, agent.global_position.y])
	var lead := _agents[0] as Node3D
	var doors := _doors_of(lead)
	_check(doors.size() == 1 and not bool(doors[0][2]), "b) lead: exactly one door_passed(false) (%d events)" % doors.size())
	var spaces: Array = _bi.call("underground_spaces")
	var mouth: Vector3 = k1["mouth"]
	_check(spaces.is_empty() and not _ground_cut_over(mouth + (k1["inward"] as Vector3) * 2.0) and not bool(_a.get("occupied")),
		"b) cut closed after leaving (spaces %d, A occupied %s)" % [spaces.size(), str(_a.get("occupied"))])
	var abs_y: Variant = _rig.get("pivot_abs_y")
	_check(not (abs_y is float and is_finite(float(abs_y))), "b) camera pivot back on the street (pivot_abs_y %s)" % str(abs_y))
	# c) Platzkiosk E002
	var k2: Dictionary = _pass.call("entrance_info", PLAZA_KIOSK)
	_riders = [_agents[0], _agents[1]]
	_want_level = B1
	_want_entry = _c
	_start_click(k2["door"], "down", "c_check", "ENTER TUNNEL")


## c) unten im Tunnel T002 (Haus C), dann tief nach C.B1
func _c_check() -> void:
	var k2: Dictionary = _pass.call("entrance_info", PLAZA_KIOSK)
	var lead := _agents[0] as Node3D
	var annex: Dictionary = _bi.call("annex_of", lead)
	var d := Vector2(lead.global_position.x - (k2["spot"] as Vector3).x, lead.global_position.z - (k2["spot"] as Vector3).z).length()
	_check(String(annex.get("passage", "")) == PLAZA_TUNNEL and d < SPOT_NEAR,
		"c) lead dropped in tunnel T002 at the plaza exit (annex %s, %.1f m from the spot)" % [str(annex.get("passage", "")), d])
	var doors := _doors_of(lead)
	_check(doors.size() == 1 and bool(doors[0][2]) and doors[0][3] == _c, "c) lead: one door_passed(true) into C at the kiosk exit")
	var portal: Vector3 = _bi.call("portal_spot", lead)
	_check(portal.is_finite() and Vector2(portal.x - (k2["mouth"] as Vector3).x, portal.z - (k2["mouth"] as Vector3).z).length() < 1.5,
		"c) portal_spot = the tunnel's dead end (%s)" % str(portal))
	var info: Dictionary = _pass.call("info", PLAZA_TUNNEL)
	var visual := _visual_of(PLAZA_TUNNEL)
	_check(visual != null and visual.is_visible_in_tree(), "c) T002 tube built and visible")
	_check(_has_exit_cap(visual), "c) T002 dead end shows the green EXIT cap")
	_squad.call("select", 0)
	var target := _deep_point(_c, B1, info["pts"][0])
	_begin_walk("plaza tunnel T002 -> C.B1", lead, target, B1, _c, _c, PLAZA_TUNNEL, 0, false, "d_start")


func _visual_of(id: String) -> Node3D:
	# Optik heißt „Tunnel_<id>“ (passages._show_tunnel) – nicht TunnelSolid/TunnelRails/TunnelLid/TunnelRubble (Kollision)
	return (_pass as Node).get_node_or_null("Underground/Tunnel_" + id.validate_node_name()) as Node3D


func _has_exit_cap(visual: Node3D) -> bool:
	if visual == null:
		return false
	for cap in visual.find_children("PortalCap_*", "", true, false):
		if cap.has_meta("exit") and (cap as Node3D).is_visible_in_tree():
			return true
	return false


## Punkt der Etagen-Navigation tief im Haus: 4..9 m vom Bezugspunkt, sonst der weiteste.
func _deep_point(entry: Object, level: int, from: Vector3) -> Vector3:
	var pts: Array = _bi.call("floor_points", entry, level, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4243
	pts.append_array(_bi.call("free_spots", entry, level, 16, rng))
	var best := Vector3.INF
	var best_d := -1.0
	for q: Variant in pts:
		if not (q is Vector3):
			continue
		var d := Vector2((q as Vector3).x - from.x, (q as Vector3).z - from.z).length()
		if d >= 4.0 and d <= 9.0:
			return q
		if d > best_d:
			best_d = d
			best = q
	return best


# --- Laufstücke ------------------------------------------------------------------------------------------------------

func _begin_walk(walk_name: String, agent: Node3D, target: Vector3, level: int, start: Object, end: Object, passage: String,
		pairs: int, bridge: bool, next: String) -> void:
	_agent = agent
	_walk_name = walk_name
	_walk_from = agent.global_position
	_walk_to = target
	_walk_level = level
	_walk_floor_y = float(_bi.call("floor_world_y", end, level))
	_walk_start = start
	_walk_end = end
	_walk_passage = passage
	_walk_pairs = pairs
	_walk_bridge = bridge
	_walk_next = next
	_sample_at = _walk_from
	_stops.clear()
	_yields.clear()
	_near_min = INF
	_near_name = ""
	_walkers.clear()
	_levels_seen.clear()
	_door_events.clear()
	_hidden_frames = 0
	_y_min = INF
	_y_max = -INF
	_on_annex_frames = 0
	_cut_samples = 0
	_cut_open = 0
	_window_first = Vector3.INF
	_window_last = Vector3.INF
	_window_span = 0.0
	_chunks_max = 0
	var path_len := _nav_length(_walk_from, target)
	_frame_limit = mini(WALK_FRAMES, int(path_len / GAIT_SPEED * 60.0 * TIME_SLACK) + TIME_GRACE)
	_say("%s: walk from %s to %s (%.1f m by path, frame limit %d)" % [walk_name, str(_walk_from), str(target), path_len,
		_frame_limit])
	if not _check(target.is_finite(), "%s: found a target deep in %s" % [walk_name, str(_bi.call("building_code", end))]):
		_finish()
		return
	_squad.call("move_selected", target, false, true)
	_goto("walk")


func _nav_length(from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(_bi.get("floor_map"), from + Vector3(0.0, 0.25, 0.0), to, true,
		Config.NAV_LAYER_INTERIOR)
	var total := 0.0
	for i in range(1, path.size()):
		total += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
	_say("nav path %d points, ends %.2f m from the target" % [path.size(),
		Vector2(end.x - to.x, end.z - to.z).length() if end.is_finite() else INF])
	return maxf(total, Vector2(to.x - from.x, to.z - from.z).length())


func _near_passage(p: Vector3) -> bool:
	for entry: Object in [_walk_start, _walk_end]:
		if entry == null:
			continue
		for annex: Variant in entry.get("annexes"):
			if not (annex is Dictionary) or String((annex as Dictionary).get("passage", "")) != _walk_passage:
				continue
			for key: String in ["facade", "split"]:
				var q: Variant = (annex as Dictionary).get(key, Vector3.INF)
				if q is Vector3 and (q as Vector3).is_finite() and Vector2(p.x - (q as Vector3).x, p.z - (q as Vector3).z).length() <= PASSAGE_ZONE:
					return true
	return false


func _walk() -> void:
	var p := _agent.global_position
	_levels_seen[int(_bi.call("floor_of", _agent))] = true
	_y_min = minf(_y_min, p.y)
	_y_max = maxf(_y_max, p.y)
	if not _agent.visible:
		_hidden_frames += 1
	var annex: Dictionary = _bi.call("annex_of", _agent)
	var on_passage := not annex.is_empty() and String(annex.get("passage", "")) == _walk_passage
	if on_passage:
		_on_annex_frames += 1
		if not _walk_bridge and _on_annex_frames % 10 == 0:
			# der Schnitt folgt: Boden über dem Agenten offen, Fenster des Tunnels wandert mit
			_cut_samples += 1
			if _ground_cut_over(p):
				_cut_open += 1
			for s: Dictionary in _bi.call("underground_spaces"):
				if String(s["kind"]) == "tunnel" and String(s.get("passage", "")) == _walk_passage and int(s["focus"]) == 0:
					var c: Vector3 = s["center"]
					if not _window_first.is_finite():
						_window_first = c
					_window_last = c
					_window_span = maxf(_window_span, Vector2(c.x - _window_first.x, c.z - _window_first.z).length())
			var info: Dictionary = _pass.call("info", _walk_passage)
			_chunks_max = maxi(_chunks_max, int(info.get("chunks", 0)))
	var left := Vector2(p.x - _walk_to.x, p.z - _walk_to.z).length()
	if _trace and _frames % 20 == 0:
		_say("trace %s f%d at %s owner %s annex %s floor %d" % [_walk_name, _frames, str(p),
			str(_bi.call("building_code", _bi.call("building_of", _agent))), str(annex.get("passage", "")),
			int(_bi.call("floor_of", _agent))])
	if _frames % 120 == 1:
		_walkers = get_tree().root.find_children("*", "CharacterBody3D", true, false)
	if _frames % 5 == 0:
		for other: Variant in _walkers:
			if not is_instance_valid(other) or other == _agent or not (other as Node3D).is_visible_in_tree():
				continue
			var d := (other as Node3D).global_position.distance_to(p)
			if d < _near_min:
				_near_min = d
				_near_name = String((other as Node).name)
	if _frames % SAMPLE_FRAMES == 0:
		var moved := Vector2(p.x - _sample_at.x, p.z - _sample_at.z).length()
		if moved < MIN_PROGRESS and left > 0.8:
			var where := "on annex %s" % str(annex.get("passage", "")) if not annex.is_empty() else "in %s" % str(
				_bi.call("building_code", _bi.call("building_of", _agent)))
			var text := "frame %d at %s (%s, moved %.2f m, left %.2f m, nearest walker %s %.2f m)" % [_frames, str(p), where,
				moved, left, _near_name, _near_min]
			if not annex.is_empty() or _near_passage(p) or _near_min > YIELD_RANGE:
				_stops.append(text)
			else:
				_yields.append(text)
		_sample_at = p
		_near_min = INF
		_near_name = ""
	var arrived: bool = left <= 0.8 and _bi.call("building_of", _agent) == _walk_end
	if not arrived and _frames < _frame_limit:
		return
	var doors := _doors_of(_agent)
	var door_text := ""
	for ev: Array in doors:
		door_text += "%s:%s " % [str(ev[2]), str(_bi.call("building_code", ev[3])) if ev[3] != null else "-"]
	_say("%s: done after %d frames at %s, left %.2f m, building %s, floor_of seen %s, doors %s, annex frames %d, y %.2f .. %.2f, hidden %d"
		% [_walk_name, _frames, str(p), left, str(_bi.call("building_code", _bi.call("building_of", _agent))),
		str(_levels_seen.keys()), door_text, _on_annex_frames, _y_min, _y_max, _hidden_frames])
	for s: String in _stops:
		_say("%s: stop %s" % [_walk_name, s])
	for s: String in _yields:
		_say("%s: yielded to a walker in the way (not counted) %s" % [_walk_name, s])
	_check(arrived, "%s: reached the target in %s within %d frames (left %.2f m)" % [_walk_name,
		str(_bi.call("building_code", _walk_end)), _frame_limit, left])
	_check(_stops.is_empty(), "%s: no stop on the way (%d stops)" % [_walk_name, _stops.size()])
	_check(_levels_seen.size() == 1 and _levels_seen.has(_walk_level), "%s: floor_of stayed %d (%s)" % [_walk_name,
		_walk_level, str(_levels_seen.keys())])
	if _walk_pairs == 0:
		_check(doors.is_empty(), "%s: no door_passed (the whole passage belongs to %s), got %d" % [_walk_name,
			str(_bi.call("building_code", _walk_end)), doors.size()])
	else:
		_check(doors.size() == 2 and not bool(doors[0][2]) and bool(doors[1][2]) and doors[1][3] == _walk_end,
			"%s: exactly one owner change (door_passed false %s, true %s), got %d" % [_walk_name,
			str(_bi.call("building_code", _walk_start)), str(_bi.call("building_code", _walk_end)), doors.size()])
	_check(_on_annex_frames > 0, "%s: walked over the passage (%d frames)" % [_walk_name, _on_annex_frames])
	_check(absf(_y_min - _walk_floor_y) < 0.35 and absf(_y_max - _walk_floor_y) < 0.35,
		"%s: stayed on the floor/deck (y %.2f .. %.2f, floor %.2f)" % [_walk_name, _y_min, _y_max, _walk_floor_y])
	if _walk_bridge:
		_check(_hidden_frames == 0, "%s: never hidden (%d hidden frames)" % [_walk_name, _hidden_frames])
	elif _walk_passage == LONG_TUNNEL:
		_say("%s: cut over the agent open in %d of %d samples, window moved %.1f m (first %s last %s), tube chunks %d" % [
			_walk_name, _cut_open, _cut_samples, _window_span, str(_window_first), str(_window_last), _chunks_max])
		_check(_cut_samples > 0 and float(_cut_open) >= float(_cut_samples) * 0.9, "%s: the ground above the agent stays cut open (%d/%d)" % [
			_walk_name, _cut_open, _cut_samples])
		_check(_window_span >= 10.0, "%s: the tunnel window follows the agent (moved %.1f m)" % [_walk_name, _window_span])
		_check(_chunks_max >= 2, "%s: long tube built in pieces (%d)" % [_walk_name, _chunks_max])
	match _walk_next:
		"d_start":
			_d_start()
		"e_start":
			_e_start()
		"e_second":
			_e_second()
		"f_start":
			_f_start()
		_:
			_finish()


## d) langer Tunnel T003: Agent 0 per Aufzugsankunft in A.B1, dann tief nach D.B1
func _d_start() -> void:
	var agent := _agents[0] as Node3D
	_squad.call("select", 0)
	_bi.call("arrive_on_level", agent, _a, B1)
	var spot: Vector3 = _bi.call("lift_spot", _a, B1)
	agent.global_position = spot + Vector3(0.0, 0.05, 0.0)
	agent.set("velocity", Vector3.ZERO)
	agent.call("move_to", spot)
	_settle_next = "d_go"
	_goto("settle_walk")


func _e_start() -> void:
	var agent := _agents[0] as Node3D
	_bi.call("arrive_on_level", agent, _f, BRIDGE_LEVEL)
	var spot: Vector3 = _bi.call("lift_spot", _f, BRIDGE_LEVEL)
	agent.global_position = spot + Vector3(0.0, 0.05, 0.0)
	agent.set("velocity", Vector3.ZERO)
	agent.call("move_to", spot)
	_settle_next = "e_go"
	_goto("settle_walk")


func _e_second() -> void:
	var s3: Dictionary = _pass.call("info", LONG_BRIDGE)
	_begin_walk("long bridge S003 D.5 -> E.5", _agents[0], _deep_point(_e, BRIDGE_LEVEL, s3["split"]), BRIDGE_LEVEL, _d, _e,
		LONG_BRIDGE, 1, true, "f_start")


## Nach dem Absetzen am Aufzug: Takt, Vorab-Bau des Gegenendes (1 je 0,1 s), Link – dann das Laufstück
func _settle_walk() -> void:
	if _frames < SETTLE_FRAMES * 2:
		return
	match _settle_next:
		"d_go":
			var t3: Dictionary = _pass.call("info", LONG_TUNNEL)
			_check(bool(t3["linked"]), "d) T003 link exists once both ends are built")
			_begin_walk("long tunnel T003 A.B1 -> D.B1", _agents[0], _deep_point(_d, B1, t3["split"]), B1, _a, _d, LONG_TUNNEL, 1,
				false, "e_start")
		"f_go":
			_f_start()
		"e_go":
			var s2: Dictionary = _pass.call("info", STREET_BRIDGE)
			_check(bool(s2["linked"]), "e) S002 link exists once both ends are built")
			_begin_walk("street bridge S002 F.5 -> D.5", _agents[0], _deep_point(_d, BRIDGE_LEVEL, s2["split"]), BRIDGE_LEVEL, _f,
				_d, STREET_BRIDGE, 1, true, "e_second")


# --- f) Einstürze ----------------------------------------------------------------------------------------------------

func _f_start() -> void:
	_calm_agent = _agents[0]
	_calm_level = int(_bi.call("floor_of", _calm_agent))
	_calm_entry = _bi.call("building_of", _calm_agent)
	_drop_bodies.clear()
	_drop_y0.clear()
	_drop_done.clear()
	for id: String in [STREET_BRIDGE, LONG_BRIDGE]:
		var half := _bridge_half_at(id, _d)
		if half != null:
			_drop_bodies.append(half)
			_drop_y0.append(_visual_center(half).y)
			_drop_done.append(false)
	_say("collapse D: bridge halves at D %s, calm agent in %s.%d" % [str(_drop_bodies.map(func(h: Node3D) -> String: return String(h.name))),
		str(_bi.call("building_code", _calm_entry)), _calm_level])
	_collapse(_d)
	_collapse_target = _d
	_y_min = INF
	_y_max = -INF
	_hidden_frames = 0
	_goto("collapse")


func _collapse(entry: Object) -> void:
	var body: Node3D = entry.get("body")
	var how := "interiors.remove_building"
	var combat: Variant = _main.get("combat")
	var destruction: Variant = (combat as Object).get("destruction") if combat is Object else null
	if destruction is Object and (destruction as Object).has_method("_building_of"):
		var building: Variant = (destruction as Object).call("_building_of", body)
		if building != null:
			(destruction as Object).call("_collapse", building)
			how = "destruction._collapse"
	if how == "interiors.remove_building":
		_bi.call("remove_building", body)
	_say("collapse %s via %s" % [str(body.get_meta("layout_id", "?")), how])


func _bridge_half_at(id: String, entry: Object) -> Node3D:
	var root: Node = (_pass as Node).get_node_or_null("Underground")
	if root == null:
		return null
	var at := (entry.get("body") as Node3D).global_position
	var best: Node3D = null
	var best_d := INF
	for child in root.get_children():
		if child is Node3D and String(child.name).begins_with("BridgeHalf") and String(child.name).ends_with(id):
			var c := _visual_center(child as Node3D)
			var d := Vector2(c.x - at.x, c.z - at.z).length()
			if d < best_d:
				best_d = d
				best = child as Node3D
	return best


func _visual_center(node: Node3D) -> Vector3:
	if node == null or not is_instance_valid(node):
		return Vector3.INF
	var box := AABB()
	var first := true
	for child in node.find_children("*", "VisualInstance3D", true, false):
		var vi := child as VisualInstance3D
		var b := vi.global_transform * vi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.get_center() if not first else node.global_position


func _collapse_wait() -> void:
	var p := _calm_agent.global_position
	_y_min = minf(_y_min, p.y)
	_y_max = maxf(_y_max, p.y)
	if not _calm_agent.visible:
		_hidden_frames += 1
	# Erst is_instance_valid: Ein freigegebener Knoten ist mit == null nicht sicher zu erkennen
	for i in _drop_bodies.size():
		if _drop_done[i]:
			continue
		if not is_instance_valid(_drop_bodies[i]):
			_drop_done[i] = true   # schon freigegeben (gefallen, gelegen, ausgeblendet)
		elif _visual_center(_drop_bodies[i] as Node3D).y < _drop_y0[i] - 2.0:
			_drop_done[i] = true
	if _frames < COLLAPSE_FRAMES:
		return
	if _collapse_target == _d:
		_after_d()
	else:
		_after_a()


func _after_d() -> void:
	var t3: Dictionary = _pass.call("info", LONG_TUNNEL)
	var s2: Dictionary = _pass.call("info", STREET_BRIDGE)
	var s3: Dictionary = _pass.call("info", LONG_BRIDGE)
	_say("after collapse D: T003 alive %s linked %s, S002 alive %s, S003 alive %s, calm agent %s.%d y %.2f .. %.2f" % [
		str(t3.get("alive")), str(t3.get("linked")), str(s2.get("alive")), str(s3.get("alive")),
		str(_bi.call("building_code", _bi.call("building_of", _calm_agent))), int(_bi.call("floor_of", _calm_agent)), _y_min, _y_max])
	_check(not (_bi.get("entries") as Array).has(_d), "f) D is gone from interiors.entries")
	_check((t3["alive"] as Array)[0] == true and (t3["alive"] as Array)[1] == false and not bool(t3["linked"]),
		"f) T003: A side alive, D side dead, link freed")
	var all: Variant = _pass.get("_passages")
	var fixture: Variant = ((all as Dictionary)[LONG_TUNNEL] as Object).get("fixture") if all is Dictionary else null
	_check(fixture is Node3D and is_instance_valid(fixture), "f) T003 got a rubble wall")
	# Seit 2026-10-20 (Nutzer: „wenn ein haus kaputt geht und eine brücke zwischen denen steht, soll die brücke mit einstürzen“)
	# stürzen S002 und S003 GANZ mit D: beide Hälften tot, kein Stummel an F bzw. E
	for item: Array in [["S002", s2], ["S003", s3]]:
		var s: Dictionary = item[1]
		_check((s["alive"] as Array)[0] == false and (s["alive"] as Array)[1] == false and bool(s["destroyed"]),
			"f) %s: the whole bridge fell with D (both halves dead)" % String(item[0]))
	var fell := 0
	for done: bool in _drop_done:
		if done:
			fell += 1
	_check(_drop_bodies.size() == 2 and fell == 2, "f) both bridge halves at D dropped (%d of %d)" % [fell, _drop_bodies.size()])
	_check(_bi.call("building_of", _calm_agent) == _calm_entry and int(_bi.call("floor_of", _calm_agent)) == _calm_level
		and _hidden_frames == 0 and _y_max - _y_min < 0.35, "f) agent in E.5 stayed calm (y %.2f .. %.2f, hidden %d)" % [
		_y_min, _y_max, _hidden_frames])
	_check(bool((_pass.call("entrance_info", CELLAR_KIOSK) as Dictionary)["usable"])
		and bool((_pass.call("entrance_info", PLAZA_KIOSK) as Dictionary)["usable"]), "f) kiosks E001/E002 untouched by D's collapse")
	# Agent 2 weg von A (Trümmer) auf den Gehweg gegenüber, dann A einstürzen lassen
	var bystander := _agents[2] as Node3D
	var k1: Dictionary = _pass.call("entrance_info", CELLAR_KIOSK)
	var door: Vector3 = k1["door"]
	var far := Vector3(door.x + 2.0, 0.0, 4.5)
	far.y = Terrain.ground_at(far.x, far.z)
	var nav: Object = _main.get("navigation")
	var q: Vector3 = nav.call("closest_point", far + Vector3.UP * 0.3)
	if q != Vector3.ZERO:
		far = q
	bystander.global_position = far + Vector3(0.0, 0.05, 0.0)
	bystander.set("velocity", Vector3.ZERO)
	bystander.call("move_to", far)
	_collapse(_a)
	_collapse_target = _a
	_goto("collapse")


func _after_a() -> void:
	var k1: Dictionary = _pass.call("entrance_info", CELLAR_KIOSK)
	var k2: Dictionary = _pass.call("entrance_info", PLAZA_KIOSK)
	_say("after collapse A: E001 alive %s usable %s, E002 alive %s usable %s, C registered %s, E002 entry %s mouth %s" % [
		str(k1["alive"]), str(k1["usable"]), str(k2["alive"]), str(k2["usable"]), str((_bi.get("entries") as Array).has(_c)),
		str(_bi.call("building_code", k2["entry"])) if k2["entry"] != null and is_instance_valid(k2["entry"]) else "-", str(k2["mouth"])])
	_check(not bool(k1["usable"]), "f) E001 is dead after A collapsed")
	var look: Node = (_pass as Node).get_node_or_null("Underground/Kiosk_%s/Look" % CELLAR_KIOSK)
	_check(look != null and bool(look.get_meta("dead", false)), "f) E001 sign switched off (kiosk_set_dead)")
	# C steht 3 m neben A – reißt A es mit (destruction), stirbt E002 mit seinem Haus; sonst lebt es weiter
	var c_alive := (_bi.get("entries") as Array).has(_c)
	_check(bool(k2["usable"]) == c_alive, "f) E002 follows its own house C (C standing %s, E002 usable %s)" % [str(c_alive),
		str(k2["usable"])])
	var spots: Array = _pass.call("usable_entrances")
	var bystander := _agents[2] as Node3D
	_squad.call("select", 2)
	_check(int(_bi.call("floor_of", bystander)) == Levels.OUTSIDE and bool(bystander.call("is_alive")),
		"f) agent 2 alive on the street for the blocked click")
	spots = _pass.call("usable_entrances")
	var listed := false
	for s: Variant in spots:
		if s is Vector3 and (s as Vector3).distance_to(k1["door"]) < 0.1:
			listed = true
	_check(not listed, "f) dead E001 not in usable_entrances")
	_start_click(k1["door"], "blocked", "end", "BLOCKED")


func _blocked_wait() -> void:
	if _frames < 120:
		return
	var bystander := _agents[2] as Node3D
	_check(int(_bi.call("floor_of", bystander)) == Levels.OUTSIDE and bystander.visible and (_pass.get("_trips") as Array).is_empty()
		and _transit_count() == 0, "f) after the blocked click agent 2 is still on the street, no trip, no transit")
	_finish()
