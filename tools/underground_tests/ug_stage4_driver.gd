extends SceneTree
## ug_stage4_driver.gd – ABNAHMETEST ETAPPE 4 (Editor und KI, dazu die Nutzerwünsche W2 „Gebäudeeingänge entfernen, sodass manche
## Gebäude nur durch Tunnel zu erreichen sind“ und final.md §6 „Etappe 4“). Eigenständiges SceneTree-Skript – es öffnet erst den
## EDITOR und wechselt dann ins SPIEL, wie F5 es tut:
##   a) EDITOR auf einer KOPIE von missions/ug_test.json (Session.open_editor mit leerem Pfad: nichts landet in user://editor.cfg),
##      alles über die Einstiege der Werkzeuge (motion/press/release bzw. mission_editor._click mit projiziertem Bildpunkt):
##      Haus B (B021) BASEMENT 1, Tunnel B.B1 -> A.B1 (B020) zeichnen, alle Straßentüren von B versiegeln, eine Wache auf B1 stellen
##      (Werkzeug ENEMY bei gezeigtem B1), eine Brücke A.3 -> C.3 (B022). Speichern mit MissionData.save_file auf einen Temp-Pfad
##      (NIE save_as/save: die merken sich die Datei als letzte Mission des Nutzers), Datei neu lesen: "level": -1 auf der Platte,
##      intern 28, die neuen Sammlungen (houses[B021].basement/sealed, tunnels, bridges).
##   b) SPIEL mit dieser Datei (Session.play_mission): die Wache steht auf B1 und ist versteckt, solange B1 nicht gezeigt ist; B hat
##      auf der Weltkarte keine Straßentür (map_get_path von der Straße ins Erdgeschoss endet draußen, Gegenprobe A endet drinnen);
##      ein Agent, der von der Straße ins Erdgeschoss von B geschickt wird, kommt nie hinein; ein Agent erreicht B nur über
##      A.B1 -> neuer Tunnel (genau ein Besitzwechsel, über den Durchgang gelaufen), dort ist die Wache sichtbar; ein Agent im
##      Erdgeschoss von B, der auf die Straße geschickt wird, löst no_exit und das Banner „NO EXIT – USE THE LIFT“ aus und bleibt
##      jedes Bild im Grundriss (läuft nicht durch die Wand).
##   c) Tresor V (B026, in ug_test.json "sealed": "all") ist nur über T004 zu erreichen: alle Türen zu, kein Straßenweg, einziger
##      Durchgang T004, ein Agent geht A.B1 -> T004 -> V.B1.
## Ausgabe: Zeilen „UG_STAGE4 …“, zuletzt „UG_STAGE4 PASS“ oder „UG_STAGE4 FAIL: <Gründe>“; danach Ende (Temp-Datei gelöscht).
## Aufruf (Git-Bash, über den Sperr-Läufer, nie zwei Godot gleichzeitig):
##   python -I <scratchpad>/godot_run.py --timeout 900 --log <log> -- --headless \
##     --path . --script res://tools/underground_tests/ug_stage4_driver.gd
## Zeitgrenzen im Spiel zählen PHYSIKBILDER (60 je Spielsekunde), im Editor _process-Bilder. UG_TRACE=1 druckt beim Straßenklick
## in das versiegelte Haus alle 10 Bilder Lage, Karte und Weg des Agenten (so fiel der Inselsprung durch die Wand auf, walker._try_hop).

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Session = preload("res://scripts/mission/session.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Config = preload("res://scripts/config.gd")

const SAVE_PATH := "user://ug_stage4_probe.json"
const SOURCE := "res://missions/ug_test.json"
const A_ID := "B020"
const B_ID := "B021"
const C_ID := "B022"
const V_ID := "B026"
const VAULT_TUNNEL := "T004"
const B1 := 28
const BRIDGE_LEVEL := 3
const EDITOR_LIMIT := 30000        # _process-Bilder für den ganzen Editorteil
const STEP_WAIT := 8               # Bilder nach jedem Werkzeugschritt (dazu: city_live nicht mehr busy)
const WAIT_INTRO_FRAMES := 2400
const SETTLE_FRAMES := 90
const WALK_FRAMES := 1800
const OUTSIDE_FRAMES := 480        # Straßenklick in das versiegelte Haus: so lange beobachten
const NO_EXIT_FRAMES := 360        # Agent im Erdgeschoss von B schickt auf die Straße: so lange beobachten
const GUARD_ALERT := 1.0           # Alarmradius der Wache (m): klein, damit der Laufweg kein Gefecht wird (Prüfung ist die Ebene)
const GUARD_KEEP := 3.0            # Laufziel unten so weit (m) von der Wache

var _fails: Array[String] = []
var _phase := "editor"
var _frames := 0
var _step := 0
var _wait := 0
var _ready_frames := 0
var ed = null
var _counts := {}
var _tunnel_id := ""
var _bridge_id := ""
var _guard_id := ""
var _guard_point := Vector3.INF
# Spiel
var _main: Node
var _bi: Object
var _pass: Object
var _squad: Object
var _a: Object
var _b: Object
var _c: Object
var _v: Object
var _guard: Node3D
var _agents: Array = []
var _state := "wait"
var _pf := 0                       # Physikbilder im aktuellen Zustand
var _door_events: Array = []
var _no_exit_count := 0
# Laufstück
var _agent: Node3D
var _walk_name := ""
var _walk_to := Vector3.INF
var _walk_end: Object
var _walk_start: Object
var _walk_passage := ""
var _walk_next := ""
var _annex_frames := 0
var _levels_seen := {}
var _y_min := INF
var _y_max := -INF
var _inside_frames := 0
var _outside_frames := 0
var _no_exit_banner := 0


func _say(text: String) -> void:
	print("UG_STAGE4 " + text)


func _check(ok: bool, what: String) -> bool:
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails.append(what)
	return ok


func _finish() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	if _fails.is_empty():
		_say("PASS")
	else:
		print("UG_STAGE4 FAIL: " + "; ".join(_fails))
	_phase = "done"
	quit(0 if _fails.is_empty() else 1)


func _initialize() -> void:
	var data := MissionData.load_file(SOURCE)
	if data.is_empty():
		_check(false, "mission %s readable" % SOURCE)
		_finish()
		return
	_say("editor on a copy of %s (no path: user://editor.cfg untouched)" % SOURCE)
	Session.open_editor(self, "", data, false)


# =====================================================================================================================
# a) EDITOR
# =====================================================================================================================

func _look(p: Vector3, dist := 80.0, pitch := 62.0) -> void:
	ed.cam.pivot = p
	ed.cam.distance = dist
	ed.cam.pitch = pitch
	ed.cam.yaw = 30.0
	ed.cam.snap()


func _screen(p: Vector3) -> Vector2:
	var cam: Camera3D = ed.cam.camera
	return cam.unproject_position(p)


## Ein Klick über den Einstieg des Werkzeugs (wie die Maus: erst Bewegung, dann Drücken und Loslassen am selben Bildpunkt)
func _tool_click(tool_obj: Object, p: Vector3, mods := 0) -> void:
	var s := _screen(p)
	var hit: Dictionary = ed.world.pick_ground(ed.cam.camera, s)
	tool_obj.call("motion", s, hit, mods)
	tool_obj.call("press", s, hit, mods)
	tool_obj.call("release", s, hit, mods)


func _extra(kind: String) -> Array:
	var extra: Dictionary = ed.city_live.model.get("extra")
	return extra.get(kind, []) as Array


func _ids(kind: String) -> Array:
	var out: Array = []
	for d: Variant in _extra(kind):
		if d is Dictionary:
			out.append(String((d as Dictionary).get("id", "")))
	return out


func _new_id(kind: String) -> String:
	for id: Variant in _ids(kind):
		if not (_counts.get(kind, []) as Array).has(id):
			return String(id)
	return ""


func _process(_delta: float) -> bool:
	if _phase != "editor":
		return false
	_frames += 1
	if _frames > EDITOR_LIMIT:
		_check(false, "editor part finished within %d frames (stuck at step %d)" % [EDITOR_LIMIT, _step])
		_finish()
		return false
	ed = current_scene
	if ed == null or not bool(ed.get("_ready_done")) or ed.get("city_live") == null or ed.get("world") == null:
		return false
	_ready_frames += 1
	if _ready_frames < 30:
		return false
	if _wait > 0:
		_wait -= 1
		return false
	if ed.city_live.has_method("busy") and bool(ed.city_live.busy()):
		return false
	_editor_step()
	return false


func _editor_step() -> void:
	var ug: Object = ed.call("underground_tool")
	var live: Object = ed.city_live
	match _step:
		0:
			if not _check(ug != null, "editor: CITY › UNDERGROUND tool exists (underground_tool)"):
				_finish()
				return
			ed.set_tool("city")
			ed.brush["city_mode"] = "underground"
			ed.brush["ug_mode"] = "basement"
			ed.city_mode_changed()
			ed.ui.refresh_tool()
			_check(ed.city_tool() == ug, "editor: city_tool() is the underground tool")
			for kind: String in ["tunnels", "bridges", "entrances"]:
				_counts[kind] = _ids(kind)
			_say("editor: start collections tunnels %s bridges %s entrances %s" % [str(_counts["tunnels"]), str(_counts["bridges"]),
				str(_counts["entrances"])])
			var h: Dictionary = live.call("houses")[B_ID]
			_check(int(h.get("basement", 0)) == 0, "editor: house B (%s) starts without a basement" % B_ID)
			_look(Vector3(50.0, 0.0, -12.65))
			# BASEMENT: Klick auf B = 0 -> 1
			_tool_click(ug, Vector3(58.0, 6.0, -12.65))
		1:
			var h: Dictionary = live.call("houses")[B_ID]
			_check(int(h.get("basement", -1)) == 1, "editor: B basement field = 1 (got %s)" % str(h.get("basement")))
			var e = live.call("house_entry", B_ID)
			_check(e != null and int(ed.interiors.basements_of(e)) == 1, "editor: B rebuilt live with 1 basement")
			# TUNNEL B.B1 -> A.B1
			ed.brush["ug_mode"] = "tunnel"
			ed.ui.refresh_tool()
			_tool_click(ug, Vector3(58.0, 6.0, -12.65))
			_check(bool(ug.call("busy")), "editor: tunnel draft started at B")
			var s := _screen(Vector3(40.0, 12.0, -12.65))
			var hit: Dictionary = ed.world.pick_ground(ed.cam.camera, s)
			ug.call("motion", s, hit, 0)
			var ghost: Dictionary = ug.get("_ghost")
			_say("editor: tunnel ghost %s / %s · label %s" % [str(ghost.get("severity")), str(ghost.get("reason")),
				str((ug.call("cursor_label") as Dictionary).get("text", "")).replace("\n", " | ")])
			ug.call("press", s, hit, 0)
			ug.call("release", s, hit, 0)
		2:
			_tunnel_id = _new_id("tunnels")
			_check(_tunnel_id != "", "editor: tunnel added to layout.tunnels (%s)" % _tunnel_id)
			var p: Object = live.call("passages")
			var info: Dictionary = p.call("info", _tunnel_id) if p != null and _tunnel_id != "" else {}
			_check(not info.is_empty() and _ends_are(info, live.call("house_entry", B_ID), live.call("house_entry", A_ID), B1),
				"editor: tunnel %s built live between B.B1 and A.B1 (refused %s)" % [_tunnel_id, str(live.call("refused_passages"))])
			# DOORS: Klick auf das Haus = alle Türen zu
			ed.brush["ug_mode"] = "doors"
			ed.ui.refresh_tool()
			_tool_click(ug, Vector3(58.0, 6.0, -12.65))
		3:
			var h: Dictionary = live.call("houses")[B_ID]
			_check(String(h.get("sealed", "")) == "all", "editor: B sealed = \"all\" (got %s)" % str(h.get("sealed")))
			var e = live.call("house_entry", B_ID)
			_check(e != null and bool(ed.interiors.all_sealed(e)), "editor: interiors.all_sealed(B) after the live rebuild")
			_check(e != null and bool(ed.interiors.has_way_in(e)) and int(ug.call("way_in", B_ID, e)) > 0,
				"editor: B still has a way in (the new tunnel)")
			# WACHE auf B1: B1 von B zeigen, Werkzeug ENEMY, Klick auf den Kellerboden (mission_editor._click wie die Maus)
			ed.set_tool("enemy")
			ed.brush["enemy_behavior"] = "guard"
			ed.ui.refresh_tool()
			ed.call("select_building", e)
			ed.call("show_level", e, Levels.basement(1))
			_check(int(ed.world.get("shown_level")) == B1, "editor: B1 of B shown (shown_level %d)" % int(ed.world.get("shown_level")))
			_guard_point = _guard_spot(e)
			_counts["units"] = (ed.data["units"] as Array).map(func(u: Dictionary) -> String: return String(u.get("id", "")))
			_look(Vector3(_guard_point.x, _guard_point.y, _guard_point.z), 40.0, 70.0)
		4:
			# Kamera steht (snap) – jetzt klicken
			var s := _screen(_guard_point)
			var hit: Dictionary = ed.world.pick(ed.cam.camera, s)
			_say("editor: guard click at %s -> pick %s level %s" % [str(_guard_point), str(hit.get("pos", "-")), str(hit.get("level", "-"))])
			ed.call("_click", s, false)
			for u: Variant in ed.data["units"]:
				var id := String((u as Dictionary).get("id", ""))
				if not (_counts["units"] as Array).has(id):
					_guard_id = id
			if not _check(_guard_id != "", "editor: a guard unit was placed with the ENEMY tool"):
				_finish()
				return
			var unit: Dictionary = _unit(ed.data, _guard_id)
			_check(int(unit.get("level", -99)) == B1 and String(unit.get("behavior", "")) == "guard",
				"editor: guard %s on B1 in memory (level %s, behavior %s)" % [_guard_id, str(unit.get("level")), str(unit.get("behavior"))])
			var at := MissionData.v3(unit.get("pos"))
			_check(bool(ed.call("visible_at", at, B1)), "editor: guard marker visible while B1 is shown")
			# Alarmradius klein (wie im Inspektor): der Weg durch den Keller soll kein Gefecht werden
			ed.call("edit", "Guard alert", func() -> void: unit["alert"] = GUARD_ALERT)
			ed.call("show_level", e_or_null(live, B_ID), 0)
			_check(not bool(ed.call("visible_at", at, B1)), "editor: guard marker hidden while the ground floor is shown")
			ed.call("close_building")
			# BRÜCKE A.3 -> C.3 („falls möglich“: B hat nur 2 Etagen, Brücken beginnen auf Etage 2)
			ed.set_tool("city")
			ed.brush["city_mode"] = "bridges"
			ed.brush["bridge_mode"] = "draw"
			ed.city_mode_changed()
			ed.ui.refresh_tool()
			var br: Object = ed.call("bridges_tool")
			_check(br != null and ed.city_tool() == br, "editor: CITY › BRIDGES tool active")
			var ea = live.call("house_entry", A_ID)
			# Ohne offene Etage: der Zeiger auf dem Dach nahe der Westkante wählt die oberste Etage an der nächsten Wand (Etage 3)
			_check(ea != null and int(ea.floor_count) - 1 == BRIDGE_LEVEL, "editor: A's top floor is %d" % BRIDGE_LEVEL)
			_look(Vector3(30.0, 10.0, -14.5), 70.0)
		5:
			var br: Object = ed.call("bridges_tool")
			var ea = live.call("house_entry", A_ID)
			var top_a := float((ea.body as Node3D).global_position.y) + float(ea.size.y) / 2.0
			var ec = live.call("house_entry", C_ID)
			var top_c := float((ec.body as Node3D).global_position.y) + float(ec.size.y) / 2.0
			var sa := _screen(Vector3(34.6, top_a, -14.5))
			var hit_a: Dictionary = ed.world.pick_ground(ed.cam.camera, sa)
			br.call("motion", sa, hit_a, 0)
			_say("editor: bridge start hover %s ghost %s pick %s" % [str((br.get("_hover") as Dictionary).get("level", "-")),
				str(br.get("_ghost")), str(ed.world.pick_building_hit(ed.cam.camera, sa))])
			br.call("press", sa, hit_a, 0)
			br.call("release", sa, hit_a, 0)
			_say("editor: bridge start draft %s" % str((br.get("_draft") as Dictionary).get("level", "-")))
			_check(bool(br.call("busy")), "editor: bridge draft started on A's facade")
			var s := _screen(Vector3(28.0, top_c, -14.5))
			var hit: Dictionary = ed.world.pick_ground(ed.cam.camera, s)
			br.call("motion", s, hit, 0)
			_say("editor: bridge ghost %s" % str(br.get("_ghost")))
			br.call("press", s, hit, 0)
			br.call("release", s, hit, 0)
		6:
			_bridge_id = _new_id("bridges")
			var p: Object = live.call("passages")
			_check(_bridge_id != "" and p != null and not (p.call("info", _bridge_id) as Dictionary).is_empty(),
				"editor: bridge %s added and built live" % _bridge_id)
			ed.call("close_building")
			ed.set_tool("select")
			# SPEICHERN auf den Temp-Pfad (nie save/save_as) und neu lesen
			var err := MissionData.save_file(ed.data, SAVE_PATH)
			if not _check(err == OK, "editor: save_file to %s" % SAVE_PATH):
				_finish()
				return
			ed.set("dirty", false)
			_check_saved()
			_say("editor done after %d frames – switching to the game (Session.play_mission)" % _frames)
			_phase = "switch"
			_frames = 0
			Session.play_mission(self, SAVE_PATH, false)
			return
	_step += 1
	_wait = STEP_WAIT


func e_or_null(live: Object, id: String) -> Variant:
	return live.call("house_entry", id)


## Platz der Wache auf B1: der Bodenpunkt (Etagennavigation) am weitesten von der Fassade zu A (Tunnelmund) – Ecke gegenüber
func _guard_spot(e: Variant) -> Vector3:
	var floor_y := float(ed.interiors.floor_world_y(e, B1))
	var pts: Array = ed.interiors.floor_points(e, B1, 24)
	var best := Vector3.INF
	var best_x := -INF
	for q: Variant in pts:
		if q is Vector3 and (q as Vector3).x > best_x:
			best_x = (q as Vector3).x
			best = q
	if not best.is_finite():
		var c: Vector3 = (e.body as Node3D).global_position
		best = Vector3(c.x + 3.0, floor_y, c.z - 3.0)
	return Vector3(best.x, floor_y, best.z)


func _unit(data: Dictionary, id: String) -> Dictionary:
	for u: Variant in data.get("units", []):
		if u is Dictionary and String((u as Dictionary).get("id", "")) == id:
			return u
	return {}


func _ends_are(info: Dictionary, x: Variant, y: Variant, level: int) -> bool:
	var ends: Array = info.get("ends", [])
	if ends.size() != 2:
		return false
	var e0: Dictionary = ends[0]
	var e1: Dictionary = ends[1]
	var same: bool = (e0["entry"] == x and e1["entry"] == y) or (e0["entry"] == y and e1["entry"] == x)
	return same and int(e0["level"]) == level and int(e1["level"]) == level


## Die gespeicherte Datei roh (öffentliche Ebenen) und über MissionData (intern) prüfen
func _check_saved() -> void:
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var raw: Variant = JSON.parse_string(text)
	if not _check(raw is Dictionary, "saved file is JSON"):
		return
	var guard: Dictionary = _unit(raw as Dictionary, _guard_id)
	_check(not guard.is_empty() and int(guard.get("level", -99)) == -1, "saved file: guard %s has \"level\": -1 (got %s)" % [_guard_id,
		str(guard.get("level"))])
	var layout: Dictionary = (raw as Dictionary)["city"]["layout"]
	var house := {}
	for h: Variant in layout.get("houses", []):
		if h is Dictionary and String((h as Dictionary).get("id", "")) == B_ID:
			house = h
	_check(int(house.get("basement", -1)) == 1 and String(house.get("sealed", "")) == "all",
		"saved file: houses[%s] basement 1, sealed \"all\" (got %s / %s)" % [B_ID, str(house.get("basement")), str(house.get("sealed"))])
	var tunnel := {}
	for t: Variant in layout.get("tunnels", []):
		if t is Dictionary and String((t as Dictionary).get("id", "")) == _tunnel_id:
			tunnel = t
	var ends_ok := false
	if not tunnel.is_empty():
		var a: Dictionary = tunnel.get("a", {})
		var b: Dictionary = tunnel.get("b", {})
		var houses := [String(a.get("house", "")), String(b.get("house", ""))]
		ends_ok = houses.has(A_ID) and houses.has(B_ID) and int(a.get("level", 0)) == -1 and int(b.get("level", 0)) == -1
	_check(ends_ok, "saved file: tunnels[] has %s B.B1 <-> A.B1 with public levels -1 (%s)" % [_tunnel_id, JSON.stringify(tunnel)])
	var bridge := {}
	for t: Variant in layout.get("bridges", []):
		if t is Dictionary and String((t as Dictionary).get("id", "")) == _bridge_id:
			bridge = t
	_check(not bridge.is_empty() and int((bridge.get("a", {}) as Dictionary).get("level", 0)) == BRIDGE_LEVEL,
		"saved file: bridges[] has %s on floor %d (%s)" % [_bridge_id, BRIDGE_LEVEL, JSON.stringify(bridge)])
	_check((layout.get("tunnels", []) as Array).size() == (_counts["tunnels"] as Array).size() + 1
		and (layout.get("bridges", []) as Array).size() == (_counts["bridges"] as Array).size() + 1
		and (layout.get("entrances", []) as Array).size() == (_counts["entrances"] as Array).size(),
		"saved file: exactly one new tunnel and one new bridge, entrances unchanged")
	var back := MissionData.load_file(SAVE_PATH)
	var mem: Dictionary = _unit(back, _guard_id)
	_check(int(mem.get("level", -99)) == B1, "reloaded via MissionData.load_file: guard level 28 in memory (got %s)" % str(mem.get("level")))


# =====================================================================================================================
# b) + c) SPIEL
# =====================================================================================================================

func _physics_process(_delta: float) -> bool:
	if _phase == "switch":
		var scene := current_scene
		if scene != null and scene.scene_file_path == Session.GAME_SCENE:
			_phase = "game"
			_pf = 0
		return false
	if _phase != "game":
		return false
	_pf += 1
	match _state:
		"wait":
			_wait_world()
		"outside":
			_outside_wait()
		"settle":
			if _pf >= SETTLE_FRAMES:
				_after_settle()
		"walk":
			_walk()
		"no_exit":
			_no_exit_wait()
	return false


func _goto(state: String) -> void:
	_state = state
	_pf = 0


func _wait_world() -> void:
	_main = current_scene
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
	if _main.get("_intro") != null and _pf < WAIT_INTRO_FRAMES:
		return
	_bi = interiors
	_squad = squad
	_agents = (_squad.get("agents") as Array).duplicate()
	var p: Variant = _main.get("passages")
	_pass = p if p is Object and is_instance_valid(p) else null
	for e: Variant in _bi.get("entries"):
		var body: Node3D = (e as Object).get("body")
		var id := String(body.get_meta("layout_id", "")) if body.has_meta("layout_id") else ""
		match id:
			A_ID:
				_a = e
			B_ID:
				_b = e
			C_ID:
				_c = e
			V_ID:
				_v = e
	_say("game: world ready after %d physics frames, %d agents" % [_pf, _agents.size()])
	if not _check(_a != null and _b != null and _c != null and _v != null and _pass != null and _agents.size() >= 4,
			"game: houses A B C V, passages and 4 agents"):
		_finish()
		return
	_bi.connect("door_passed", func(walker: Node3D, entered: bool) -> void:
		_door_events.append([_pf, walker, entered, _bi.call("building_of", walker)]))
	# main.gd hängt sein Banner VOR diesem Treiber an no_exit – hier also schon zu sehen (die Meldung lebt nur 4,5 s)
	_bi.connect("no_exit", func(walker: Node3D, _entry) -> void:
		if walker == _agent:
			_no_exit_count += 1
			_no_exit_banner = maxi(_no_exit_banner, _banner_count("NO EXIT – USE THE LIFT")))
	# --- B: Keller, Siegel, Durchgänge ---
	_check(int(_bi.call("basements_of", _b)) == 1, "game: B has 1 basement")
	var doors: Array = _bi.call("door_list", _b)
	var sealed := 0
	for d: Variant in doors:
		if bool((d as Dictionary)["sealed"]):
			sealed += 1
	_check(bool(_bi.call("all_sealed", _b)) and (_bi.call("street_doors", _b) as Array).is_empty() and sealed == doors.size() and sealed > 0,
		"game: every street door of B sealed (%d of %d), no usable street door" % [sealed, doors.size()])
	_check(bool(_bi.call("has_way_in", _b)), "game: B has a way in (has_way_in)")
	var t: Dictionary = _pass.call("info", _tunnel_id)
	_check(not t.is_empty() and _ends_are(t, _b, _a, B1), "game: tunnel %s from the file links B.B1 and A.B1" % _tunnel_id)
	var br: Dictionary = _pass.call("info", _bridge_id)
	_check(not br.is_empty() and _ends_are(br, _a, _c, BRIDGE_LEVEL), "game: bridge %s from the file links A.%d and C.%d" % [_bridge_id,
		BRIDGE_LEVEL, BRIDGE_LEVEL])
	# --- Wache auf B1, versteckt ---
	var found := root.find_children("Mission_" + _guard_id, "", true, false)
	_guard = found[0] as Node3D if not found.is_empty() else null
	if _check(_guard != null, "game: guard %s spawned" % _guard_id):
		var fy := float(_bi.call("floor_world_y", _b, B1))
		_check(int(_bi.call("floor_of", _guard)) == B1 and _bi.call("building_of", _guard) == _b and absf(_guard.global_position.y - fy) < 0.4,
			"game: guard stands on B.B1 (floor_of %d, y %.2f / floor %.2f)" % [int(_bi.call("floor_of", _guard)), _guard.global_position.y, fy])
		_check(not _guard.is_visible_in_tree(), "game: guard hidden while B1 is not shown")
	# --- Weltkarte: kein Weg von der Straße ins Erdgeschoss von B bzw. V, Gegenprobe A ---
	_check(_street_path_inside(_a), "game: control – the world map leads from the street into A's ground floor")
	_check(not _street_path_inside(_b), "game: no world-map path from the street into B's ground floor (no door polygon)")
	_check(not _street_path_inside(_v), "game: no world-map path from the street into vault V's ground floor")
	# --- c) V nur über T004 ---
	_check(bool(_bi.call("all_sealed", _v)) and bool(_bi.call("has_way_in", _v)), "c) vault V: all doors sealed, has a way in")
	var links: Array = []
	for id: Variant in (_pass.get("_passages") as Dictionary).keys():
		var info: Dictionary = _pass.call("info", String(id))
		for end: Variant in info.get("ends", []):
			if end is Dictionary and (end as Dictionary).get("entry") == _v and not links.has(id):
				links.append(id)
	var kiosks := 0
	for id: Variant in _pass.call("entrance_ids"):
		var k: Dictionary = _pass.call("entrance_info", String(id))
		if k.get("entry") == _v:
			kiosks += 1
	_check(links == [VAULT_TUNNEL] and kiosks == 0, "c) vault V: the only passage is %s (passages %s, kiosks %d)" % [VAULT_TUNNEL,
		str(links), kiosks])
	# --- Straßenklick in das versiegelte B: Agent 3 kommt nie hinein ---
	_agent = _agents[3]
	_squad.call("select", 3)
	var c: Vector3 = (_b.get("body") as Node3D).global_position
	var into := Vector3(c.x, float(_bi.call("floor_world_y", _b, 0)), c.z)
	_squad.call("move_selected", into, false, true)
	_inside_frames = 0
	_say("game: agent 3 sent from the street into B's ground floor %s" % str(into))
	_goto("outside")


## Führt die Weltkarte von der Straße vor die (Haus-)Tür bis in die Mitte des Erdgeschosses? Weg endet im Grundriss (0,3 m innen).
func _street_path_inside(entry: Object) -> bool:
	var body: Node3D = entry.get("body")
	var c := body.global_position
	var size: Vector3 = entry.get("size")
	var door: Dictionary = (_bi.call("door_list", entry) as Array)[0]
	var n: Vector3 = door["normal"]
	var street: Vector3 = (door["point"] as Vector3) + n * 4.0
	var nav: Object = _main.get("navigation")
	var q: Vector3 = nav.call("closest_point", street + Vector3.UP * 0.3)
	if q != Vector3.ZERO:
		street = q
	var to := Vector3(c.x, float(_bi.call("floor_world_y", entry, 0)) + 0.1, c.z)
	var map: RID = (_main as Node3D).get_world_3d().navigation_map
	var layers: int = ((_agents[0] as Object).get("nav_agent") as NavigationAgent3D).navigation_layers
	var path := NavigationServer3D.map_get_path(map, street, to, true, layers)
	var end := path[path.size() - 1] if path.size() > 0 else street
	var inside := _in_footprint(entry, end, 0.3)
	_say("game: world path %s street %s -> %s: %d points, ends %s (%s)" % [str(_bi.call("building_code", entry)), str(street), str(to),
		path.size(), str(end), "inside" if inside else "outside"])
	return inside and size.x > 0.0


## UG_TRACE=1: Lage, Karte, Ziel und Weg-Ende einer Figur (Fehlersuche)
func _trace(w: Node3D) -> void:
	var na: NavigationAgent3D = w.get("nav_agent")
	var map_name := "-"
	if na != null:
		var m := na.get_navigation_map()
		map_name = "floor" if m == _bi.get("floor_map") else ("world" if m == (_main as Node3D).get_world_3d().navigation_map else str(m))
	var col: Node = w.get_node_or_null("Collision")
	_say("trace f%d %s at %s in %s floor %d map %s target %s next %s finished %s col_off %s vel %s" % [_pf, w.name, str(w.global_position),
		str(_bi.call("building_code", _bi.call("building_of", w))), int(_bi.call("floor_of", w)), map_name,
		str(na.target_position) if na != null else "-", str(na.get_next_path_position()) if na != null else "-",
		str(na.is_navigation_finished()) if na != null else "-", str(col.get("disabled")) if col != null else "-",
		str(w.get("velocity"))])


func _in_footprint(entry: Object, p: Vector3, inset: float) -> bool:
	var body: Node3D = entry.get("body")
	var size: Vector3 = entry.get("size")
	var local := body.global_transform.affine_inverse() * p
	return absf(local.x) <= size.x / 2.0 - inset and absf(local.z) <= size.z / 2.0 - inset


func _outside_wait() -> void:
	if _in_footprint(_b, _agent.global_position, 0.0) or _bi.call("building_of", _agent) == _b:
		_inside_frames += 1
	if OS.get_environment("UG_TRACE").strip_edges() == "1" and _pf % 10 == 0:
		_trace(_agent)
	if _pf < OUTSIDE_FRAMES:
		return
	_say("game: agent 3 after %d frames at %s, building %s, floor %d" % [_pf, str(_agent.global_position),
		str(_bi.call("building_code", _bi.call("building_of", _agent))), int(_bi.call("floor_of", _agent))])
	_check(_inside_frames == 0 and int(_bi.call("floor_of", _agent)) == Levels.OUTSIDE,
		"b) a street order into sealed B never gets in (%d frames inside)" % _inside_frames)
	# b) Agent 0 per Aufzugsankunft in A.B1, dann durch den neuen Tunnel nach B.B1
	_place_on(_agents[0], 0, _a, B1)
	_walk_next = "b_walk"
	_goto("settle")


## Agent i über die Aufzugsankunft auf entry.level absetzen (wie die Abnahmen der Etappen 2/3)
func _place_on(agent: Node3D, index: int, entry: Object, level: int) -> void:
	_squad.call("select", index)
	_bi.call("arrive_on_level", agent, entry, level)
	var spot: Vector3 = _bi.call("lift_spot", entry, level)
	agent.global_position = spot + Vector3(0.0, 0.05, 0.0)
	agent.set("velocity", Vector3.ZERO)
	agent.call("move_to", spot)


func _after_settle() -> void:
	match _walk_next:
		"b_walk":
			var t: Dictionary = _pass.call("info", _tunnel_id)
			_check(bool(t.get("linked", false)), "b) tunnel %s linked once both ends are built" % _tunnel_id)
			_begin_walk("b) A.B1 -> %s -> B.B1" % _tunnel_id, _agents[0], _deep_point(_b, B1, t.get("split", Vector3.ZERO), _guard),
				_a, _b, _tunnel_id, "b_arrived")
		"no_exit":
			_begin_no_exit()
		"c_walk":
			var t: Dictionary = _pass.call("info", VAULT_TUNNEL)
			_check(bool(t.get("linked", false)), "c) %s linked once both ends are built" % VAULT_TUNNEL)
			_begin_walk("c) A.B1 -> %s -> V.B1" % VAULT_TUNNEL, _agents[1], _deep_point(_v, B1, t.get("split", Vector3.ZERO), null),
				_a, _v, VAULT_TUNNEL, "c_done")


## Punkt der Etagennavigation tief im Haus: 4..9 m vom Bezugspunkt und GUARD_KEEP von der Wache, sonst der weiteste.
func _deep_point(entry: Object, level: int, from: Vector3, keep_from: Node3D) -> Vector3:
	var pts: Array = _bi.call("floor_points", entry, level, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4243
	pts.append_array(_bi.call("free_spots", entry, level, 16, rng))
	var best := Vector3.INF
	var best_d := -1.0
	for q: Variant in pts:
		if not (q is Vector3):
			continue
		var p := q as Vector3
		if keep_from != null and Vector2(p.x - keep_from.global_position.x, p.z - keep_from.global_position.z).length() < GUARD_KEEP:
			continue
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d >= 4.0 and d <= 9.0:
			return p
		if d > best_d:
			best_d = d
			best = p
	return best


func _begin_walk(walk_name: String, agent: Node3D, target: Vector3, start: Object, end: Object, passage: String, next: String) -> void:
	_agent = agent
	_walk_name = walk_name
	_walk_to = target
	_walk_start = start
	_walk_end = end
	_walk_passage = passage
	_walk_next = next
	_annex_frames = 0
	_levels_seen.clear()
	_door_events.clear()
	_y_min = INF
	_y_max = -INF
	_say("%s: walk from %s to %s" % [walk_name, str(agent.global_position), str(target)])
	if not _check(target.is_finite(), "%s: found a target deep in %s" % [walk_name, str(_bi.call("building_code", end))]):
		_finish()
		return
	_squad.call("move_selected", target, false, true)
	_goto("walk")


func _walk() -> void:
	var p := _agent.global_position
	_levels_seen[int(_bi.call("floor_of", _agent))] = true
	_y_min = minf(_y_min, p.y)
	_y_max = maxf(_y_max, p.y)
	var annex: Dictionary = _bi.call("annex_of", _agent)
	if not annex.is_empty() and String(annex.get("passage", "")) == _walk_passage:
		_annex_frames += 1
	var left := Vector2(p.x - _walk_to.x, p.z - _walk_to.z).length()
	var arrived: bool = left <= 0.8 and _bi.call("building_of", _agent) == _walk_end
	if not arrived and _pf < WALK_FRAMES:
		return
	var text := ""
	var mine: Array = []
	for ev: Array in _door_events:
		if ev[1] == _agent:
			mine.append(ev)
			text += "%s:%s " % [str(ev[2]), str(_bi.call("building_code", ev[3])) if ev[3] != null else "-"]
	_say("%s: done after %d frames at %s, left %.2f m, building %s, floors %s, doors %s, annex frames %d, y %.2f .. %.2f" % [_walk_name,
		_pf, str(p), left, str(_bi.call("building_code", _bi.call("building_of", _agent))), str(_levels_seen.keys()), text, _annex_frames,
		_y_min, _y_max])
	_check(arrived, "%s: reached the target within %d frames (left %.2f m)" % [_walk_name, WALK_FRAMES, left])
	_check(_levels_seen.size() == 1 and _levels_seen.has(B1), "%s: floor_of stayed B1 (%s)" % [_walk_name, str(_levels_seen.keys())])
	_check(mine.size() == 2 and not bool(mine[0][2]) and bool(mine[1][2]) and mine[1][3] == _walk_end,
		"%s: exactly one owner change (door_passed false, true), got %d" % [_walk_name, mine.size()])
	_check(_annex_frames > 0, "%s: walked over the passage (%d frames)" % [_walk_name, _annex_frames])
	var fy := float(_bi.call("floor_world_y", _walk_end, B1))
	_check(absf(_y_min - fy) < 0.35 and absf(_y_max - fy) < 0.35, "%s: stayed on the floor (y %.2f .. %.2f, floor %.2f)" % [_walk_name,
		_y_min, _y_max, fy])
	match _walk_next:
		"b_arrived":
			if _guard != null and is_instance_valid(_guard):
				_check(_guard.is_visible_in_tree() and int(_bi.call("floor_of", _guard)) == B1,
					"b) guard on B1 visible now that B.B1 is shown (agent there)")
				_say("b) guard dead %s at %s" % [str(_guard.get("is_dead")), str(_guard.global_position)])
			# Weiter: Agent 0 per Aufzugsankunft ins Erdgeschoss von B, dann auf die Straße schicken
			_place_on(_agents[0], 0, _b, 0)
			_walk_next = "no_exit"
			_goto("settle")
		"c_done":
			_finish()


func _banner_count(text: String) -> int:
	var hud: Variant = _main.get("hud")
	var banner: Variant = (hud as Object).get("notoriety_banner") if hud is Object else null
	if not (banner is Object) or not is_instance_valid(banner):
		return 0
	var n := 0
	var messages: Variant = (banner as Object).get("_messages")
	if messages is Array:
		for m: Variant in messages:
			if m is Dictionary and String((m as Dictionary).get("text", "")) == text:
				n += 1
	return n


func _begin_no_exit() -> void:
	_agent = _agents[0]
	_check(int(_bi.call("floor_of", _agent)) == 0 and _bi.call("building_of", _agent) == _b, "b) agent 0 on B's ground floor (lift)")
	var door: Dictionary = (_bi.call("door_list", _b) as Array)[0]
	var street: Vector3 = (door["point"] as Vector3) + (door["normal"] as Vector3) * 5.0
	street.y = float(_bi.call("floor_world_y", _b, 0))
	_no_exit_count = 0
	_no_exit_banner = 0
	_outside_frames = 0
	_squad.call("select", 0)
	_squad.call("move_selected", street, false, true)
	_say("b) agent 0 on B's ground floor sent to the street %s (behind the sealed door)" % str(street))
	_goto("no_exit")


func _no_exit_wait() -> void:
	if not _in_footprint(_b, _agent.global_position, 0.0) or _bi.call("building_of", _agent) != _b:
		_outside_frames += 1
	if _pf < NO_EXIT_FRAMES:
		return
	var banners := _no_exit_banner
	_say("b) no_exit: %d signals, %d banners, agent at %s floor %d, %d frames outside the footprint" % [_no_exit_count, banners,
		str(_agent.global_position), int(_bi.call("floor_of", _agent)), _outside_frames])
	_check(_no_exit_count >= 1, "b) clicking the street from B's ground floor emits no_exit (%d)" % _no_exit_count)
	_check(banners >= 1, "b) the HUD shows NO EXIT – USE THE LIFT (%d)" % banners)
	_check(_outside_frames == 0 and int(_bi.call("floor_of", _agent)) == 0,
		"b) the agent does not walk through the sealed wall (stays in B on the ground floor every frame)")
	# c) Agent 1 per Aufzugsankunft in A.B1, dann über T004 in den Tresor
	_place_on(_agents[1], 1, _a, B1)
	_walk_next = "c_walk"
	_goto("settle")
