extends Node
## ug_stage2_driver.gd – ABNAHMETEST ETAPPE 2 (Tunnel und Brücken), Testtreiber für ug_boot.gd (UG_DRIVER).
## Spielt den Weg aus final.md §6 „Etappe 2“ mit missions/ug_test.json nach (Haus A = stripclub B020 mit 2 Kellern, Haus C =
## B022 mit 1 Keller, Tunnel B030 A.B1 <-> C.B1, Brücke B031 A.2 <-> C.2), über die ECHTEN Wege des Spiels:
##   a) Agent 0 ins Erdgeschoss von A, Taste F, Kachel BASEMENT 1 (floor_picker -> elevator_control -> interiors.ride).
##      Unten: Gegenende C.B1 vorab gebaut, Link B030 steht. NAVIGATIONSBEWEIS: map_get_path auf floor_map von A.B1 nach
##      C.B1 mit Link, ohne Link (link_set_enabled false) und wieder mit – gedruckt wird, wo der Weg jeweils endet.
##      click_target auf den Tunnelboden. Dann wie ein Kellerklick (squad.move_selected, snap = false, gehen) zu einem Punkt
##      tief in C.B1: kein Halt (Fortschritt je 60 Physikbilder), genau EIN door_passed-Paar (false A, true C) am Schott,
##      floor_of bleibt 28, auf der Hälfte: beide Häuser offen, underground_spaces mit Tunnel und beiden Kellern, Tunnel-
##      optik steht und ist sichtbar, portal_spot endlich beim door_passed(true).
##   b) In C zum Aufzug, Etage 2, über die Brücke zu einem Punkt tief in A.2: kein Halt, ein Paar (false C, true A), beide
##      Häuser offen, der Agent ist NIE versteckt, y bleibt auf dem Deck (kein Sturz).
##   c) Einsturz von C (destruction._collapse wie ein echter Einsturz, sonst interiors.remove_building): Link weg, die
##      Brückenhälfte an C fällt (wird freigegeben), der Tunnel bekommt eine Schuttwand, der Agent in A.2 steht ruhig weiter.
## UG_NO_LINK=1: alle Durchgangs-Links werden abgeschaltet, sobald sie entstehen – derselbe Lauf muss dann über den Rückfall
## (Netz-Überlappung der Hälften + Neuberechnung beim Besitzerwechsel) bestehen.
## Ausgabe: Zeilen „UG_STAGE2 …“, zuletzt „UG_STAGE2 PASS“ oder „UG_STAGE2 FAIL: <Gründe>“; danach endet das Spiel.
## Aufruf (Git-Bash, über den Sperr-Läufer):
##   UG_MISSION=res://missions/ug_test.json UG_DRIVER=res://tools/underground_tests/ug_stage2_driver.gd UG_FRAMES=200000 \
##     python -I <scratchpad>/godot_run.py --timeout 600 --log <log> -- --headless \
##       --path . --script res://tools/underground_tests/ug_boot.gd
## Zeitgrenzen zählen PHYSIKBILDER (60 je Spielsekunde).

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")

const TUNNEL_ID := "B030"
const BRIDGE_ID := "B031"
const WAIT_INTRO_FRAMES := 2400
const PIN_FRAMES := 30
const RIDE_FRAMES := 600
const WALK_FRAMES := 1500          # 25 s je Laufstück
const SAMPLE_FRAMES := 60          # Fortschritt je Sekunde ...
const MIN_PROGRESS := 0.5          # ... mindestens so viel (m, waagerecht), sonst ist das ein Halt
## HALT-REGEL: Auf dem Durchgang und bis PASSAGE_ZONE vor seinen Mündungen/der Teilung zählt JEDER Halt (das ist die eigentliche
## Prüfung: kein Stehenbleiben an der Teilung, an der Öffnung, am fehlenden Link). Anderswo im Haus zählt ein Halt nur, wenn
## kein anderer Läufer näher als YIELD_RANGE kam – Ausweichen vor einer Figur im Weg (RVO, gemessen: ein Polizist kam in C.2
## durch die Zwischentür entgegen) ist Spielverhalten, kein Fehler. Gegen ein verdecktes Hängen hält die Zeitgrenze
## (Weglänge / GAIT_SPEED * TIME_SLACK + TIME_GRACE Bilder).
const PASSAGE_ZONE := 2.0
const YIELD_RANGE := 2.0
const GAIT_SPEED := 3.0
const TIME_SLACK := 1.6
const TIME_GRACE := 120
const SETTLE_FRAMES := 45          # nach einer Ankunft: Takt, Vorab-Bau (1 je 0,1 s), Link, underground_changed
const BRIDGE_LEVEL := 2
const TUNNEL_LEVEL := 28

var _main: Node
var _bi: Object
var _ec: Object
var _pass: Object
var _squad: Object
var _agent: Node3D
var _a: Object
var _c: Object
var _fails: Array[String] = []
var _state := "wait"
var _frames := 0
var _total := 0
var _no_link := false
var _pin := Vector3.ZERO
var _arrived := {}
var _ride_target := 0
var _next_after_ride := ""
# Laufstück
var _walk_name := ""
var _walk_from := Vector3.ZERO
var _walk_to := Vector3.ZERO
var _walk_level := 0
var _walk_floor_y := 0.0
var _walk_end: Object
var _walk_start: Object
var _walk_next := ""
var _walk_passage := ""
var _sample_at := Vector3.ZERO
var _stops: Array[String] = []
var _yields: Array[String] = []
var _near_min := INF            # nächster andere Läufer im laufenden Messfenster (m)
var _near_name := ""
var _walkers: Array = []        # CharacterBody3D der Szene (alle 120 Bilder neu gesammelt)
var _frame_limit := WALK_FRAMES
var _path_len := 0.0
var _levels_seen := {}
var _doors: Array = []          # [entered, building_of, portal_spot]
var _annex_seen := {}
var _both_open_all := true
var _on_annex_frames := 0
var _spaces_ok := false
var _visual_ok := false
var _hidden_frames := 0
## SICHT auf dem Durchgang (anwählbar, Kampfkasten – target_info._visible, derselbe Test wie beim Mausklick), je Stichprobe:
##   ok    – frei,
##   hover – verdeckt nur vom Körper eines AUFGESCHNITTENEN Hauses (dessen Kollision über der gezeigten Etage steht); frei,
##           sobald es das Haus unter der Maus ist (combat.hover_rids, so wie im Spiel beim Zeigen mit gezogener Waffe) –
##           dieselbe Regel wie heute für Figuren IN einer aufgeschnittenen Etage,
##   prop  – verdeckt von Straßenmöbeln (Stromverteiler, Kiosk …) zwischen Kamera und Figur: echte Verdeckung, nur gemeldet,
##   bad   – verdeckt von etwas, das der Schnitt durchsichtig machen muss (Durchgangs-Geometrie, Kellerdecke, Boden) oder
##           vom Haus auch mit Hover – das zählt als Fehler.
var _sees_ok := 0
var _sees_bad := 0
var _sees_hover := 0
var _sees_prop := 0
var _y_min := INF
var _y_max := -INF
# Einsturz
var _collapse_frames := 0
var _drop_body: Node3D
var _drop_y0 := 0.0
var _drop_fell := false
var _had_drop_body := false
var _trace := false             # UG_TRACE=1: Lage beim Laufen und beim Einsturz alle 20/30 Bilder drucken


func _say(text: String) -> void:
	print("UG_STAGE2 " + text)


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
	if _fails.is_empty():
		_say("PASS" + (" (no link: fallback)" if _no_link else ""))
	else:
		print("UG_STAGE2 FAIL: " + "; ".join(_fails))
	_goto("done")
	get_tree().quit(0 if _fails.is_empty() else 1)


func _physics_process(_delta: float) -> void:
	_frames += 1
	_total += 1
	if _no_link and _pass != null:
		_kill_links()
	match _state:
		"wait":
			_wait_world()
		"pin":
			_pin_agent()
		"ride_wait":
			_ride_wait()
		"at_b1":
			_at_b1()
		"nav_off":
			_nav_off()
		"nav_on":
			_nav_on()
		"walk":
			_walk()
		"to_lift_c":
			pass
		"at_c2":
			_at_c2()
		"collapse":
			_collapse_wait()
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
	_ec = _main.get("elevator_control")
	_no_link = OS.get_environment("UG_NO_LINK").strip_edges() == "1"
	_trace = OS.get_environment("UG_TRACE").strip_edges() == "1"
	_say("world ready after %d physics frames (no_link %s)" % [_frames, str(_no_link)])
	for e: Variant in _bi.get("entries"):
		var o: Object = e
		var body: Node3D = o.get("body")
		var id := String(body.get_meta("layout_id", "")) if body.has_meta("layout_id") else ""
		if id == "B020" or (_a == null and String(o.get("type_key")) == "stripclub"):
			_a = o
		elif id == "B022":
			_c = o
	if not _check(_a != null and _c != null, "houses A (B020) and C (B022) found"):
		_finish()
		return
	var p: Variant = _main.get("passages")
	_pass = p if p is Object and is_instance_valid(p) else null
	if not _check(_pass != null, "main.passages is set"):
		_finish()
		return
	# HARTE REGEL: Durchgangskollision nie unter einer Navigationswurzel (sonst ginge sie in den Bake)
	for root_name: String in ["sidewalks", "streets"]:
		var nav_root: Variant = (nav as Object).get(root_name)
		if nav_root is Node:
			_check(not (nav_root as Node).is_ancestor_of(_pass as Node), "Passages not under navigation.%s" % root_name)
	var stats: Dictionary = _pass.call("stats")
	_say("passages stats %s" % str(stats))
	var t: Dictionary = _pass.call("info", TUNNEL_ID)
	var b: Dictionary = _pass.call("info", BRIDGE_ID)
	if not _check(not t.is_empty() and not b.is_empty(), "tunnel %s and bridge %s registered" % [TUNNEL_ID, BRIDGE_ID]):
		_finish()
		return
	_say("tunnel %s ends %s split %s / bridge %s ends %s split %s" % [TUNNEL_ID, _ends_text(t), str(t["split"]),
		BRIDGE_ID, _ends_text(b), str(b["split"])])
	_check(_end_is(t, 0, _a, TUNNEL_LEVEL) and _end_is(t, 1, _c, TUNNEL_LEVEL), "tunnel ends A.B1 / C.B1")
	_check(_end_is(b, 0, _a, BRIDGE_LEVEL) and _end_is(b, 1, _c, BRIDGE_LEVEL), "bridge ends A.2 / C.2")
	_check(_annex_count(_a, TUNNEL_ID) >= 1 and _annex_count(_c, TUNNEL_ID) >= 1, "tunnel annex halves on A and C")
	_check(_annex_count(_a, BRIDGE_ID) >= 1 and _annex_count(_c, BRIDGE_ID) >= 1, "bridge annex halves on A and C")
	var fa := float(_bi.call("floor_world_y", _a, TUNNEL_LEVEL))
	var fc := float(_bi.call("floor_world_y", _c, TUNNEL_LEVEL))
	_check(absf(fa - fc) <= 0.3, "tunnel floors level (A %.2f, C %.2f)" % [fa, fc])
	_check(absf(float(_bi.call("floor_world_y", _a, BRIDGE_LEVEL)) - float(_bi.call("floor_world_y", _c, BRIDGE_LEVEL))) <= 0.3,
		"bridge floors level")
	_bi.connect("floor_changed", _on_floor_changed)
	_bi.connect("door_passed", _on_door_passed)
	_agent = (_squad.get("agents") as Array)[0]
	_squad.call("select", 0)
	_pin = _bi.call("lift_spot", _a, 0)
	_say("agent 0 -> A ground floor at %s" % str(_pin))
	_agent.global_position = _pin + Vector3(0.0, 0.05, 0.0)
	_agent.set("velocity", Vector3.ZERO)
	_agent.call("move_to", _pin)
	_goto("pin")


func _ends_text(info: Dictionary) -> String:
	var parts: Array[String] = []
	for e: Dictionary in info["ends"]:
		parts.append("%s.%s(y %.2f)" % [str(_bi.call("building_code", e["entry"])), Levels.short_label(int(e["level"])),
			float(e["floor_y"])])
	return " / ".join(parts)


func _end_is(info: Dictionary, i: int, entry: Object, level: int) -> bool:
	var ends: Array = info["ends"]
	return ends.size() == 2 and (ends[i] as Dictionary)["entry"] == entry and int((ends[i] as Dictionary)["level"]) == level


func _annex_count(entry: Object, id: String) -> int:
	var n := 0
	for annex: Variant in entry.get("annexes"):
		if annex is Dictionary and String((annex as Dictionary).get("passage", "")) == id:
			n += 1
	return n


## Link-RID eines Durchgangs (passages.gd, Passage.link) – nur für den Beweis „trägt der Link den Weg?“.
func _link_of(id: String) -> RID:
	var all: Variant = _pass.get("_passages")
	if not (all is Dictionary) or not (all as Dictionary).has(id):
		return RID()
	var p: Object = (all as Dictionary)[id]
	var link: Variant = p.get("link")
	return link if link is RID else RID()


func _kill_links() -> void:
	for id: String in [TUNNEL_ID, BRIDGE_ID]:
		var link := _link_of(id)
		if link.is_valid() and NavigationServer3D.link_get_enabled(link):
			NavigationServer3D.link_set_enabled(link, false)
			_say("UG_NO_LINK: link of %s disabled" % id)


func _pin_agent() -> void:
	var floors: Dictionary = _a.get("floors")
	var level := int(_bi.call("floor_of", _agent))
	var ready: bool = level == 0 and _bi.call("building_of", _agent) == _a and floors.has(0)
	if not ready or _frames < PIN_FRAMES:
		if _frames > 600:
			_check(false, "agent registered on A ground floor (floor_of %d)" % level)
			_finish()
			return
		_agent.global_position = _pin + Vector3(0.0, 0.05, 0.0)
		_agent.set("velocity", Vector3.ZERO)
		return
	_check(true, "agent on A ground floor")
	_start_ride(TUNNEL_LEVEL, "at_b1")


# --- Aufzug über die Tafel -------------------------------------------------------------------------------------------

func _start_ride(level: int, next: String) -> void:
	_ride_target = level
	_next_after_ride = next
	_arrived.erase(level)
	var picker: Object = _ec.get("floor_picker")
	_ec.call("open_picker")
	if not _check(picker != null and bool(picker.get("visible")), "floor picker opens (F) for ride to %s" % Levels.label(level)):
		_finish()
		return
	var stops: Array = picker.get("_stops")
	var items: Array = picker.get("_items")
	var index := stops.find(level)
	if not _check(index >= 0 and index < items.size() and items[index] != null, "picker has tile %s (stops %s)" % [
			Levels.label(level), str(stops)]):
		_finish()
		return
	(items[index] as Button).pressed.emit()
	_goto("ride_wait")


func _on_floor_changed(walker: Node3D, _entry, level: int) -> void:
	if walker == _agent:
		_arrived[level] = true


func _on_door_passed(walker: Node3D, entered: bool) -> void:
	if walker != _agent or _state != "walk":
		return
	var spot: Vector3 = _bi.call("portal_spot", walker)
	_doors.append([entered, _bi.call("building_of", walker), spot])


func _ride_wait() -> void:
	if _arrived.has(_ride_target):
		_say("arrived on %s after %d physics frames, y %.2f" % [Levels.label(_ride_target), _frames, _agent.global_position.y])
		_check(int(_bi.call("floor_of", _agent)) == _ride_target, "floor_of == %d after ride" % _ride_target)
		_goto(_next_after_ride)
		return
	if _frames > RIDE_FRAMES:
		_check(false, "ride to %s finished (floor_changed)" % Levels.label(_ride_target))
		_finish()


# --- a) Tunnel ---------------------------------------------------------------------------------------------------------

func _at_b1() -> void:
	if _frames < SETTLE_FRAMES:
		return
	var c_floors: Dictionary = _c.get("floors")
	_check(c_floors.has(TUNNEL_LEVEL), "far end C.B1 prefetched while standing in A.B1")
	var t: Dictionary = _pass.call("info", TUNNEL_ID)
	_check(bool(t["linked"]) or _no_link, "tunnel link exists once both ends are built")
	_check(_portal_cap_open(_a, TUNNEL_LEVEL), "A.B1 portal cap toward the tunnel is open (hidden)")
	# click_target auf den Tunnelboden der Hälfte von A (A zeigt B1, seine Hälfte gehört dazu)
	var half := _half_center(_a, TUNNEL_ID)
	var rig: Node3D = _main.get("camera_rig")
	var cam: Camera3D = rig.get("camera")
	var hit: Vector3 = _bi.call("click_target", cam.global_position, cam.global_position + (half - cam.global_position) * 3.0,
		Vector3(half.x, 0.0, half.z))
	_say("click_target on tunnel floor %s -> %s" % [str(half), str(hit)])
	_check(Vector2(hit.x - half.x, hit.z - half.z).length() < 1.0 and absf(hit.y - half.y) < 0.8, "click_target lands on the tunnel floor")
	_walk_to = _deep_point(_c, TUNNEL_LEVEL, t["split"])
	_check(_walk_to.is_finite(), "found a C.B1 floor point deep in the house")
	_nav_report("with link", TUNNEL_LEVEL)
	if _no_link:
		_goto("nav_on")   # Links sind ohnehin aus
		return
	var link := _link_of(TUNNEL_ID)
	if link.is_valid():
		NavigationServer3D.link_set_enabled(link, false)
	_goto("nav_off")


func _nav_off() -> void:
	if _frames < 3:   # Kartenabgleich im nächsten Physikschritt
		return
	_nav_report("link disabled", TUNNEL_LEVEL)
	var link := _link_of(TUNNEL_ID)
	if link.is_valid():
		NavigationServer3D.link_set_enabled(link, true)
	_goto("nav_on")


func _nav_on() -> void:
	if _frames < 3:
		return
	if not _no_link:
		var end := _nav_report("link enabled again", TUNNEL_LEVEL)
		_check(Vector2(end.x - _walk_to.x, end.z - _walk_to.z).length() < 0.6, "floor_map path A.B1 -> C.B1 carried by the link")
	_begin_walk("tunnel", _walk_to, TUNNEL_LEVEL, _a, _c, TUNNEL_ID, "c_lift")


## Weg auf floor_map vom Agenten zu _walk_to: druckt, wo er endet (und wie weit vom Ziel / von der Teilung).
func _nav_report(label: String, _level: int) -> Vector3:
	var map: RID = _bi.get("floor_map")
	var from := _agent.global_position + Vector3(0.0, 0.25, 0.0)
	var to := _walk_to
	var path := NavigationServer3D.map_get_path(map, from, to, true, Config.NAV_LAYER_INTERIOR)
	var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
	var split: Vector3 = (_pass.call("info", TUNNEL_ID) as Dictionary)["split"]
	_say("NAV %s: path n=%d end %s, to target %.2f m, to split %.2f m" % [label, path.size(), str(end),
		Vector2(end.x - to.x, end.z - to.z).length() if end.is_finite() else INF,
		Vector2(end.x - split.x, end.z - split.z).length() if end.is_finite() else INF])
	return end


## Kellerliner der Ebene: Gibt es Portal-Kappen, und ist die zur Tunnelöffnung versteckt (man sieht in den Tunnel)? Ohne Kappen
## am Liner (keine Öffnung im Liner) gilt das als Fehler – die Öffnung muss im Liner ausgespart sein.
func _portal_cap_open(entry: Object, level: int) -> bool:
	var storey: Variant = (entry.get("floors") as Dictionary).get(level)
	if not (storey is Object):
		return false
	var node: Node3D = (storey as Object).get("node")
	var liner: Node = node.get_node_or_null("BasementLiner") if node != null else null
	if liner == null:
		_say("no BasementLiner on %s" % Levels.label(level))
		return false
	var caps := 0
	var hidden := 0
	for child in liner.get_children():
		if String(child.name).begins_with("PortalCap_") and child is Node3D:
			caps += 1
			if not (child as Node3D).visible:
				hidden += 1
	_say("portal caps on %s: %d, hidden %d" % [Levels.label(level), caps, hidden])
	return caps >= 1 and hidden >= 1


## Mitte der (ersten) Hälfte eines Durchgangs an einem Haus, y = Fußboden.
func _half_center(entry: Object, id: String) -> Vector3:
	for annex: Variant in entry.get("annexes"):
		if annex is Dictionary and String((annex as Dictionary).get("passage", "")) == id:
			var c: Vector2 = (annex as Dictionary)["center"]
			return Vector3(c.x, float((annex as Dictionary)["floor_y"]), c.y)
	return Vector3.INF


## Punkt der Etagen-Navigation tief im Haus: 4..9 m von der Teilung, sonst der weiteste.
func _deep_point(entry: Object, level: int, split: Vector3) -> Vector3:
	var pts: Array = _bi.call("floor_points", entry, level, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	pts.append_array(_bi.call("free_spots", entry, level, 16, rng))
	var best := Vector3.INF
	var best_d := -1.0
	for q: Variant in pts:
		if not (q is Vector3):
			continue
		var d := Vector2((q as Vector3).x - split.x, (q as Vector3).z - split.z).length()
		if d >= 4.0 and d <= 9.0:
			return q
		if d > best_d:
			best_d = d
			best = q
	return best


func _begin_walk(walk_name: String, target: Vector3, level: int, start: Object, end: Object, passage: String,
		next: String) -> void:
	_walk_name = walk_name
	_walk_from = _agent.global_position
	_walk_to = target
	_walk_level = level
	_walk_floor_y = float(_bi.call("floor_world_y", end, level))
	_walk_start = start
	_walk_end = end
	_walk_passage = passage
	_walk_next = next
	_sample_at = _walk_from
	_stops.clear()
	_yields.clear()
	_near_min = INF
	_near_name = ""
	_walkers.clear()
	_path_len = _nav_length(_walk_from, target)
	_frame_limit = mini(WALK_FRAMES, int(_path_len / GAIT_SPEED * 60.0 * TIME_SLACK) + TIME_GRACE)
	_levels_seen.clear()
	_doors.clear()
	_annex_seen.clear()
	_both_open_all = true
	_on_annex_frames = 0
	_sees_ok = 0
	_sees_bad = 0
	_sees_hover = 0
	_sees_prop = 0
	_spaces_ok = false
	_visual_ok = false
	_hidden_frames = 0
	_y_min = INF
	_y_max = -INF
	_say("%s: walk from %s to %s (%.1f m straight, %.1f m by path, frame limit %d)" % [walk_name, str(_walk_from),
		str(target), Vector2(target.x - _walk_from.x, target.z - _walk_from.z).length(), _path_len, _frame_limit])
	_squad.call("move_selected", target, false, true)
	_goto("walk")


## Warum sieht target_info den Punkt nicht? Derselbe Strahl (LAYER_BUILDINGS, dieselben Ausnahmen) – Treffer und Raum drucken,
## Einordnung siehe _sees_ok: "hover" | "prop" | "bad".
func _explain_blocked(ti: Object, point: Vector3) -> String:
	var cam: Camera3D = (_main.get("camera_rig") as Node).get("camera")
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, point, Config.LAYER_BUILDINGS)
	var skip: Array[RID] = []
	var combat: Variant = _main.get("combat")
	if combat is Object:
		skip.append_array((combat as Object).call("hover_rids"))
	var cellar: Variant = ti.get("_cellar_rids")
	if cellar is Array:
		skip.append_array(cellar)
	query.exclude = skip
	var space := cam.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	var what := "-"
	var kind := "bad"
	if not hit.is_empty():
		var col: Variant = hit["collider"]
		what = "%s @%s" % [str((col as Node).get_path()) if col is Node else str(col), str(hit["position"])]
		var house: Object = null
		for e: Variant in _bi.get("entries"):
			var body: Variant = (e as Object).get("body")
			if body is Node and is_instance_valid(body) and (body == col or (body as Node).is_ancestor_of(col as Node)):
				house = e
				break
		if house != null and bool(house.get("occupied")):
			# wie im Spiel beim Zeigen mit gezogener Waffe: das Haus unter der Maus ist Gitter, seine Körper fallen aus dem Strahl
			var rids: Array[RID] = skip.duplicate()
			for body in (house.get("body") as Node).find_children("*", "CollisionObject3D", true, false):
				rids.append((body as CollisionObject3D).get_rid())
			rids.append((house.get("body") as CollisionObject3D).get_rid())
			query.exclude = rids
			kind = "hover" if space.intersect_ray(query).is_empty() else "bad"
		elif house == null and col is Node and not (_pass as Node).is_ancestor_of(col as Node) 				and not String((col as Node).name).begins_with("Ground"):
			kind = "prop"
	_say("%s: camera_sees blocked at %s (annex frame %d) camera %s room %d hit %s -> %s" % [_walk_name, str(point),
		_on_annex_frames, str(cam.global_position), int(ti.call("_see_room_of", point)), what, kind])
	return kind


## Weglänge auf floor_map (waagerecht), Luftlinie als Rückfall.
func _nav_length(from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(_bi.get("floor_map"), from + Vector3(0.0, 0.25, 0.0), to, true,
		Config.NAV_LAYER_INTERIOR)
	var total := 0.0
	for i in range(1, path.size()):
		total += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	return maxf(total, Vector2(to.x - from.x, to.z - from.z).length())


## Liegt p höchstens PASSAGE_ZONE vor einer Mündung (Fassadenende einer Hälfte) oder der Teilung des laufenden Durchgangs?
func _near_passage(p: Vector3) -> bool:
	for entry: Object in [_a, _c]:
		if entry == null:
			continue
		for annex: Variant in entry.get("annexes"):
			if not (annex is Dictionary) or String((annex as Dictionary).get("passage", "")) != _walk_passage:
				continue
			var mouth: Vector3 = (annex as Dictionary).get("facade", Vector3.INF)
			var split: Vector3 = (annex as Dictionary)["split"]
			for q: Vector3 in [mouth, split]:
				if q.is_finite() and Vector2(p.x - q.x, p.z - q.z).length() <= PASSAGE_ZONE:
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
	if not annex.is_empty() and String(annex.get("passage", "")) == _walk_passage:
		_on_annex_frames += 1
		_annex_seen[_bi.call("building_code", _bi.call("building_of", _agent))] = true
		if _on_annex_frames % 5 == 0:
			var hud: Object = _main.get("hud")
			var ti: Object = hud.get("target_info") if hud != null else null
			if ti != null and bool(ti.call("camera_sees", p + Vector3.UP)):
				_sees_ok += 1
			elif ti != null:
				match _explain_blocked(ti, p + Vector3.UP):
					"hover":
						_sees_hover += 1
					"prop":
						_sees_prop += 1
					_:
						_sees_bad += 1
			else:
				_sees_bad += 1
		if not (bool(_a.get("occupied")) and bool(_c.get("occupied"))):
			_both_open_all = false
		if _walk_name == "tunnel":
			var kinds := {}
			var houses := {}
			for s: Dictionary in _bi.call("underground_spaces"):
				kinds[String(s["kind"])] = int(kinds.get(String(s["kind"]), 0)) + 1
				if String(s["kind"]) == "basement":
					houses[s["entry"]] = true
			if int(kinds.get("tunnel", 0)) >= 1 and houses.has(_a) and houses.has(_c):
				_spaces_ok = true
			var visual := _tunnel_visual()
			if visual != null and visual.is_visible_in_tree():
				_visual_ok = true
	var left := Vector2(p.x - _walk_to.x, p.z - _walk_to.z).length()
	if _trace and _frames % 20 == 0:
		var nav_agent: NavigationAgent3D = _agent.get("nav_agent")
		_say("trace %s frame %d at %s vel %s next %s annex %s house %s" % [_walk_name, _frames, str(p),
			str(_agent.get("velocity")), str(nav_agent.get_next_path_position()) if nav_agent != null else "-",
			str(annex.get("passage", "")), str(_bi.call("building_code", _bi.call("building_of", _agent))) ])
		for other in get_tree().root.find_children("*", "CharacterBody3D", true, false):
			var o := other as Node3D
			if o != _agent and o.global_position.distance_to(p) < 2.5:
				_say("trace   near %s at %s vel %s visible %s" % [o.name, str(o.global_position), str(o.get("velocity")),
					str(o.visible)])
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
	var door_text := ""
	for d: Array in _doors:
		door_text += "%s:%s(portal %s) " % [str(d[0]), str(_bi.call("building_code", d[1])) if d[1] != null else "-", str(d[2])]
	_say("%s: done after %d frames at %s, left %.2f m, building %s, floor_of seen %s, doors %s, annex seen %s, annex frames %d, y %.2f .. %.2f, hidden frames %d"
		% [_walk_name, _frames, str(p), left, str(_bi.call("building_code", _bi.call("building_of", _agent))),
		str(_levels_seen.keys()), door_text, str(_annex_seen.keys()), _on_annex_frames, _y_min, _y_max, _hidden_frames])
	for s: String in _stops:
		_say("%s: stop %s" % [_walk_name, s])
	for s: String in _yields:
		_say("%s: yielded to a walker in the way (not counted) %s" % [_walk_name, s])
	_check(arrived, "%s: reached the target in %s within %d frames (left %.2f m)" % [_walk_name,
		str(_bi.call("building_code", _walk_end)), _frame_limit, left])
	_check(_stops.is_empty(), "%s: no stop on the way (%d stops)" % [_walk_name, _stops.size()])
	_check(_levels_seen.size() == 1 and _levels_seen.has(_walk_level), "%s: floor_of stayed %d (%s)" % [_walk_name,
		_walk_level, str(_levels_seen.keys())])
	_check(_doors.size() == 2 and not bool(_doors[0][0]) and bool(_doors[1][0]) and _doors[1][1] == _walk_end,
		"%s: exactly one door_passed pair (false %s, true %s), got %d" % [_walk_name, str(_bi.call("building_code", _walk_start)),
		str(_bi.call("building_code", _walk_end)), _doors.size()])
	if _doors.size() == 2:
		var spot: Vector3 = _doors[1][2]
		_check(spot.is_finite(), "%s: portal_spot finite at door_passed(true) (%s)" % [_walk_name, str(spot)])
	_check(_annex_seen.size() == 2, "%s: walked over both halves (%s)" % [_walk_name, str(_annex_seen.keys())])
	_check(_sees_ok > 0 and _sees_bad == 0, "%s: target_info sees the agent on the passage (%d free, %d free under hover, %d behind street props, %d blocked)"
		% [_walk_name, _sees_ok, _sees_hover, _sees_prop, _sees_bad])
	_check(_on_annex_frames > 0 and _both_open_all, "%s: both houses open while on the passage" % _walk_name)
	_check(absf(_y_min - _walk_floor_y) < 0.35 and absf(_y_max - _walk_floor_y) < 0.35,
		"%s: stayed on the floor/deck (y %.2f .. %.2f, floor %.2f)" % [_walk_name, _y_min, _y_max, _walk_floor_y])
	if _walk_name == "tunnel":
		_check(_spaces_ok, "tunnel: underground_spaces held tunnel + both basements on the passage")
		_check(_visual_ok, "tunnel: tunnel visual built and visible on the passage")
		_check(bool(_bi.call("is_underground", _agent)), "tunnel: is_underground in C.B1")
		# Einbruch/Zutritt: bystanders hat das door_passed(true) am Schott als Eintritt in C verbucht (Meldung oder ACCESS GRANTED)
		var bystanders: Variant = _main.get("bystanders")
		if bystanders is Object and (bystanders as Object).has_method("_trespass_known"):
			_check(bool((bystanders as Object).call("_trespass_known", _agent, _c)), "tunnel: bystanders booked the entry into C")
	else:
		_check(_hidden_frames == 0, "bridge: agent never hidden (%d hidden frames)" % _hidden_frames)
	match _walk_next:
		"c_lift":
			_walk_to_c_lift()
		"collapse":
			_start_collapse()
		_:
			_finish()


func _tunnel_visual() -> Node3D:
	var root: Node = (_pass as Node).get_node_or_null("Underground")
	if root == null:
		return null
	for child in root.get_children():
		if child is Node3D and String(child.name).contains(TUNNEL_ID) and String(child.name).begins_with("Tunnel"):
			if not String(child.name).begins_with("TunnelSolid") and not String(child.name).begins_with("TunnelRails"):
				return child as Node3D
	return null


# --- b) Brücke ---------------------------------------------------------------------------------------------------------

func _walk_to_c_lift() -> void:
	var spot: Vector3 = _bi.call("lift_spot", _c, TUNNEL_LEVEL)
	_say("walk to C lift on B1 at %s" % str(spot))
	_squad.call("move_selected", spot, false, true)
	_goto("to_lift_c")


func _process(_delta: float) -> void:
	if _state != "to_lift_c":
		return
	var spot: Vector3 = _bi.call("lift_spot", _c, TUNNEL_LEVEL)
	var p := _agent.global_position
	if Vector2(p.x - spot.x, p.z - spot.z).length() > 0.6 and _frames < WALK_FRAMES:
		return
	_check(Vector2(p.x - spot.x, p.z - spot.z).length() <= 0.6, "reached the lift of C on B1")
	_start_ride(BRIDGE_LEVEL, "at_c2")


func _at_c2() -> void:
	if _frames < SETTLE_FRAMES:
		return
	_check(_bi.call("building_of", _agent) == _c and int(_bi.call("floor_of", _agent)) == BRIDGE_LEVEL, "agent on C.2")
	_check((_a.get("floors") as Dictionary).has(BRIDGE_LEVEL), "far end A.2 prefetched while standing in C.2")
	var b: Dictionary = _pass.call("info", BRIDGE_ID)
	_check(bool(b["linked"]) or _no_link, "bridge link exists once both ends are built")
	var target := _deep_point(_a, BRIDGE_LEVEL, b["split"])
	if not _check(target.is_finite(), "found an A.2 floor point deep in the house"):
		_finish()
		return
	_walk_to = target
	var map: RID = _bi.get("floor_map")
	var path := NavigationServer3D.map_get_path(map, _agent.global_position + Vector3(0.0, 0.25, 0.0), target, true,
		Config.NAV_LAYER_INTERIOR)
	var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
	_say("NAV bridge: path n=%d end %s, to target %.2f m" % [path.size(), str(end),
		Vector2(end.x - target.x, end.z - target.z).length() if end.is_finite() else INF])
	if not _no_link:
		_check(end.is_finite() and Vector2(end.x - target.x, end.z - target.z).length() < 0.6,
			"floor_map path C.2 -> A.2 carried by the bridge link")
	_begin_walk("bridge", target, BRIDGE_LEVEL, _c, _a, BRIDGE_ID, "collapse")


# --- c) Einsturz von C -------------------------------------------------------------------------------------------------

func _start_collapse() -> void:
	var halves := _bridge_halves()
	_say("bridge halves before collapse: %s" % str(halves.map(func(h: Node3D) -> String: return "%s@%s" % [h.name, str(h.global_position)])))
	# die Hälfte an C: die näher an C liegende
	var c_at := (_c.get("body") as Node3D).global_position
	var best := INF
	for h: Node3D in halves:
		var d := Vector2(h.global_position.x - c_at.x, h.global_position.z - c_at.z).length()
		var aabb_center := _visual_center(h)
		d = Vector2(aabb_center.x - c_at.x, aabb_center.z - c_at.z).length()
		if d < best:
			best = d
			_drop_body = h
	_had_drop_body = _drop_body != null
	_drop_y0 = _visual_center(_drop_body).y if _had_drop_body else 0.0
	var destruction: Variant = null
	var combat: Variant = _main.get("combat")
	if combat is Object:
		destruction = (combat as Object).get("destruction")
	var body: Node3D = _c.get("body")
	var how := "interiors.remove_building"
	if destruction is Object and (destruction as Object).has_method("_building_of"):
		var building: Variant = (destruction as Object).call("_building_of", body)
		if building != null:
			(destruction as Object).call("_collapse", building)
			how = "destruction._collapse"
	if how == "interiors.remove_building":
		_bi.call("remove_building", body)
	_say("collapse C via %s; bridge half at C: %s" % [how, str(_drop_body.name) if _drop_body != null else "-"])
	_y_min = INF
	_y_max = -INF
	_hidden_frames = 0
	_goto("collapse")


func _bridge_halves() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var root: Node = (_pass as Node).get_node_or_null("Underground")
	if root == null:
		return out
	for child in root.get_children():
		if child is Node3D and String(child.name).begins_with("BridgeHalf") and String(child.name).ends_with(BRIDGE_ID):
			out.append(child as Node3D)
	return out


## Mitte der sichtbaren Teile eines Knotens (Welt) – die Hälften stehen mit dem Ursprung womöglich im Weltnullpunkt.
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
	var p := _agent.global_position
	_y_min = minf(_y_min, p.y)
	_y_max = maxf(_y_max, p.y)
	if not _agent.visible:
		_hidden_frames += 1
	# Erst is_instance_valid: Ein freigegebener Knoten ist mit == null nicht sicher zu erkennen
	if is_instance_valid(_drop_body):
		var y := _visual_center(_drop_body).y
		if y < _drop_y0 - 2.0:
			_drop_fell = true
		if _trace and _frames % 30 == 0:
			_say("trace collapse frame %d: half at C visual y %.2f (start %.2f)" % [_frames, y, _drop_y0])
	elif _had_drop_body:
		_drop_fell = true   # schon freigegeben (gefallen, gelegen, ausgeblendet)
	if _frames < 600:
		return
	var b: Dictionary = _pass.call("info", BRIDGE_ID)
	var t: Dictionary = _pass.call("info", TUNNEL_ID)
	_say("after collapse: bridge alive %s linked %s, tunnel alive %s linked %s, agent %s floor %d y %.2f .. %.2f" % [
		str(b.get("alive")), str(b.get("linked")), str(t.get("alive")), str(t.get("linked")),
		str(_bi.call("building_code", _bi.call("building_of", _agent))), int(_bi.call("floor_of", _agent)), _y_min, _y_max])
	_check(not (_bi.get("entries") as Array).has(_c), "C is gone from interiors.entries")
	# Seit 2026-10-20 (Nutzer: „wenn ein haus kaputt geht und eine brücke zwischen denen steht, soll die brücke mit einstürzen“)
	# stürzt die GANZE Brücke mit: beide Hälften tot, kein Stummel an A, A.2-Brückentür zu
	_check(not b.is_empty() and (b["alive"] as Array)[0] == false and (b["alive"] as Array)[1] == false and bool(b["destroyed"]),
		"bridge: whole bridge falls with C (both halves dead, destroyed)")
	_check(not b.is_empty() and not bool(b["linked"]), "bridge link freed")
	_check(not t.is_empty() and not bool(t["linked"]), "tunnel link freed")
	_check(_had_drop_body and _drop_fell, "bridge half at C dropped (fell or was freed)")
	var stubs := 0
	for half: Node3D in _bridge_halves():
		if not half.has_meta("falling"):
			stubs += 1
	_check(stubs == 0, "no bridge stub left standing at A (%d)" % stubs)
	_check((_bi.call("opening_world", _a, BRIDGE_LEVEL, BRIDGE_ID) as Dictionary).is_empty(), "A.2 bridge door closed (opening gone)")
	var all: Variant = _pass.get("_passages")
	var fixture: Variant = null
	if all is Dictionary and (all as Dictionary).has(TUNNEL_ID):
		fixture = ((all as Dictionary)[TUNNEL_ID] as Object).get("fixture")
	_check(fixture is Node3D and is_instance_valid(fixture), "tunnel got a rubble wall (fixture)")
	_check(_bi.call("building_of", _agent) == _a and int(_bi.call("floor_of", _agent)) == BRIDGE_LEVEL,
		"agent still in A.2 after the collapse")
	var floor_y := float(_bi.call("floor_world_y", _a, BRIDGE_LEVEL))
	_check(absf(_y_min - floor_y) < 0.35 and absf(_y_max - floor_y) < 0.35, "agent in A.2 did not fall (y %.2f .. %.2f)" % [
		_y_min, _y_max])
	_check(_hidden_frames == 0, "agent in A.2 stayed visible (%d hidden frames)" % _hidden_frames)
	_finish()
