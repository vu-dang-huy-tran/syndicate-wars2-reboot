extends Node
## ug_pillar_driver.gd – ABNAHMETEST TRAGPFEILER (Nutzer 2026-10-20: „Bau noch im Keller vier Pfeiler ein, wenn man eines von denen
## beschädigt wie durch eine trigger explosive, normale explosive dann stürzt das Gebäude ein in die Richtung wo der Pfeiler gesprengt
## wurde. Einstürzende Gebäude können Objekte innen und außen töten.“). Testtreiber für ug_boot.gd (UG_DRIVER), Mission
## missions/ug_test.json, Haus A = B020 (40 | −12,65), 12 × 12 × 12 m, zwei Keller. Testplan §8 des Bauvertrags:
##   Vorlauf   B1 bauen (prepare_level), Pfeilerzahl = PillarKit.spots, Körper auf LAYER_BUILDINGS (mit Meta house_body), drei Wege
##             über floor_map quer durch B1 ohne Wegpunkt/Strecke in einem Pfeiler. Proben am −X-Pfeiler: Ionen-Entladung direkt
##             daran (push_loose = false) → INTACT; Rakete aus 3 m (Radius 4,5, Schaden 110) → DAMAGED, Gesundheit 24 ± 4.
##   Figuren   Lebenspunkte 500 (nur der Einsturz tötet): Agent 1 auf Etage 1, Agent 2 in B1 (> 3,5 m vom Ziel), ein Zivilist im
##             Erdgeschoss (unbeobachtet), ein Bewohner per watch_resident in B1, Agenten 0 und 3 sicher auf der Straße, in der
##             Fallzone ein Passant und ein Parkwagen, dazu eine Kontrollfigur auf der anderen Seite.
##   Fall      UG_PILLAR_CASE (oder UG_CASE) = he: Sprengladung von Agent 0 innen am +Z-Pfeiler (combat._place_charge, echte 10 s
##             Zünder) → Sturz nach +Z (Straße). = remote: Remote Explosive von Agent 0 an der Innenfläche des −Z-Pfeilers
##             (remote_bombs.test_attach), Agent 0 ausgewählt, Waffe gesetzt, request_detonate → Sturz nach −Z (Hof hinter A);
##             Passant, Wagen und Kontrolle gespiegelt. = tower (Zusatz des Integrators, nicht im Plan): Sprengladung am
##             +X-Pfeiler des 24-m-Turms B023 – dort ist die Bahn frei, der Turm muss in Paketen KIPPEN (mode topple); dieselben
##             Figuren und Prüfungen, Lage relativ zur Fassade der Fallseite.
##   Prüfungen Zielpfeiler DESTROYED im Bild der Explosion, pillar_destroyed (Haus, Seite); bis +1,4 s nur collapsing, alle Insassen
##             leben; im Sturz mode lean/topple (bzw. Block) und das oberste Paket neigt und rückt zur Fallseite (waagerechter Anteil
##             von basis.y · dir > 0,08, Versatz · dir > 0,3 m, quer jeweils < halb so groß); alle Insassen tot, im Bild des
##             Abmeldens gestorben (= _entomb, das vorher „collapse“ als Treffer setzt), Meta "sunk", unsichtbar bis zum Schluss;
##             kein door_passed(·, false) für Agent 1/2; Passant und Wagen in last_fall_zone und tot bzw. aus traffic.cars;
##             Kontrolle lebt; building_collapsed ≤ 8 s nach der Explosion (Echtzeit, wie notoriety rechnet); HE: Aufmerksamkeit
##             von Agent 0 steigt beim Einsturz-Signal, Remote: unverändert; Kamera-Pivot wieder an der Oberfläche; Bildzeit über
##             12 s nach der Explosion: max < 250 ms, Mittel < 50 ms (headless).
## SCRIPT ERROR zählt der Aufrufer im Log (grep). Kettenreaktion der Nachbarn (B022/B026/B021) ist zulässig und wird nur gedruckt.
## Ausgabe: Zeilen „UG_PILLAR …“, zuletzt „UG_PILLAR PASS“ oder „UG_PILLAR FAIL: <Gründe>“; danach endet das Spiel.
## Aufruf (Git-Bash, über den Sperr-Läufer):
##   UG_MISSION=res://missions/ug_test.json UG_DRIVER=res://tools/underground_tests/ug_pillar_driver.gd UG_PILLAR_CASE=he \
##     UG_FRAMES=400000 python -I <scratchpad>/godot_run.py --timeout 900 --log <log> -- --headless \
##       --path . --script res://tools/underground_tests/ug_boot.gd
## Zeiten in SPIELZEIT (Summe der Physik-Deltas), außer der 8-s-Grenze (Echtzeit) und der Bildzeit.

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const PillarKit = preload("res://scripts/world/underground/pillar_kit.gd")

const HOUSE_ID := "B020"          # Haus A (Fälle he, remote)
const TOWER_ID := "B023"          # Fall tower: 24-m-Turm, Pfeiler +X, freie Bahn nach +X -> KIPPEN (Paketmodus topple)
const B1 := 28
const FIRST_FLOOR := 1
const VICTIM_HEALTH := 500.0
const WAIT_INTRO_FRAMES := 2400
const BUILD_WAIT := 0.15          # nach prepare_level: Navigation beim Server (≥ 6 Physikbilder)
const SETTLE_TIME := 1.5          # Figuren gesetzt: Takt ordnet sie ein, Etagen-Sichtbarkeit, Ruhe
const FUSE_LIMIT := 16.0          # so lange darf es vom Legen/Zünden bis zum Pfeilerbruch dauern
const CREAK_CHECK := 1.4          # bis dahin steht das Haus und alle leben
const WATCH_TIME := 12.0          # so lange nach der Explosion beobachten (Bildzeit, Sturz, Kette)
const ANNOUNCE_LIMIT_MS := 8000   # notoriety._on_building_collapsed rechnet in Echtzeit
const CHARGE_INSET := 1.25        # Ladung so weit von der Pfeilermitte zur Hausmitte
const REMOTE_HEIGHT := 1.2        # Remote Explosive so hoch über dem B1-Boden
const AGENT2_MIN := 3.5           # Agent 2 und Bewohner so weit vom Ziel (Sprengladung tötet bis 2,5 m jeden)
const PROBE_GAP := 3.0            # Rakete so weit von der −X-Pfeilerfläche
const PROBE_RADIUS := 4.5
const ROCKET_DAMAGE := 110.0
const ROCKET_HEALTH := 24.0
const ROCKET_TOLERANCE := 4.0
const TILT_MIN := 0.08
const SHIFT_MIN := 0.3
const FRAME_MAX_MS := 250.0
const FRAME_MEAN_MS := 50.0

var _main: Node
var _bi: Object
var _d: Object          # destruction
var _combat: Object
var _squad: Object
var _crowd: Object
var _traffic: Object
var _noto: Object
var _a: Object          # Entry von Haus A
var _ab: Object         # destruction.Building von Haus A
var _a_body: Node3D
var _a_center := Vector3.ZERO     # Hausmitte VOR dem Sturz (der Körper kippt und sinkt im Blockmodus)
var _house_ids := {}              # Vector2i(x, z) der Grundrissmitte -> layout_id (Kette drucken)
var _collapsed_ids: Array[String] = []
var _case := "he"
var _fails: Array[String] = []
var _state := "wait"
var _frames := 0
var _t := 0.0
# Ziel
var _dir := Vector3.BACK          # erwartete Fallrichtung
var _target_index := -1
var _target_at := Vector3.ZERO    # Explosionsort (HE) bzw. Haftpunkt (Remote)
# Figuren
var _agents: Array = []
var _inner: Array = []            # [Node3D] Insassen: Agent 1, Agent 2, Zivilist, Bewohner
var _inner_names: Dictionary = {}
var _passer: Node3D
var _control: Node3D
var _car: Object
var _car_start := Vector3.ZERO
var _alive_prev := {}             # Figur -> lebte beim letzten Abfragen
# Ereignisse
var _boom_ms := -1
var _boom_t := -1.0
var _pillar_hits: Array = []      # [body, side, at, Zielzustand im Bild]
var _removed_seen := false
var _died_at_removal := {}        # Insasse -> im Bild des Abmeldens gestorben (lebte beim letzten Abfragen)
var _announce_ms := -1
var _announce_t := -1.0
var _zone_seen := AABB()
var _zone_victims := {}           # "passer"/"car" -> [in Zone, tot/weg]
var _door_out: Array[String] = []
var _noto_prev := 0.0
var _noto_before := 0.0
var _noto_jump := 0.0             # Anstieg im Bild des Einsturz-Signals
var _creak_ok := true
var _creak_checked := false
# Sturz
var _collapse_node: Object
var _mode := ""
var _top_start := Transform3D()
var _top_seen := false
var _block_start := Transform3D()
var _tilt_best := -INF
var _tilt_cross := 0.0
var _shift_best := -INF
var _shift_cross := 0.0
var _shift_vec := Vector3.ZERO
var _tilt_vec := Vector3.ZERO
# Bildzeit
var _frame_us := 0
var _frame_list: Array[float] = []
var _measuring := false


func _say(text: String) -> void:
	print("UG_PILLAR " + text)


func _check(ok: bool, what: String) -> bool:
	if ok:
		_say("ok   " + what)
	else:
		_say("FAIL " + what)
		_fails.append(what)
	return ok


func _goto(state: String) -> void:
	_state = state
	_t = 0.0


func _finish() -> void:
	if _fails.is_empty():
		_say("PASS (%s)" % _case)
	else:
		print("UG_PILLAR FAIL: " + "; ".join(_fails))
	_goto("done")
	get_tree().quit(0 if _fails.is_empty() else 1)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _measuring and _frame_us > 0:
		_frame_list.append((now - _frame_us) / 1000.0)
	_frame_us = now
	_poll_alive()


func _physics_process(delta: float) -> void:
	_frames += 1
	_t += delta
	_poll_alive()
	if _noto != null and not _agents.is_empty():
		_noto_prev = float(_noto.call("level", _agents[0]))
	match _state:
		"wait":
			_wait_world()
		"build":
			if _t >= BUILD_WAIT:
				_probe()
		"settle":
			if _t >= SETTLE_TIME:
				_arm()
		"fuse":
			_fuse()
		"creak":
			_creak()
		"fall":
			_fall()
		"done":
			pass


func _poll_alive() -> void:
	for w: Variant in _inner + [_passer, _control]:
		if w != null and is_instance_valid(w):
			_alive_prev[w] = not bool((w as Object).get("is_dead"))


# --- Welt, Haus A, Pfeiler ------------------------------------------------------------------------------------------------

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
	_combat = _main.get("combat")
	_crowd = _main.get("crowd")
	_traffic = _main.get("traffic")
	_noto = _main.get("notoriety")
	_d = _combat.get("destruction") if _combat != null else null
	var env := OS.get_environment("UG_PILLAR_CASE").strip_edges().to_lower()
	if env == "":
		env = OS.get_environment("UG_CASE").strip_edges().to_lower()
	_case = env if env in ["remote", "tower"] else "he"
	_dir = {"he": Vector3.BACK, "remote": Vector3.FORWARD, "tower": Vector3.RIGHT}[_case]
	var house_id := TOWER_ID if _case == "tower" else HOUSE_ID
	_say("world ready after %d physics frames, case %s, expected fall %s" % [_frames, _case, str(_dir)])
	if not _check(_d != null and _crowd != null and _traffic != null and _noto != null, "destruction, crowd, traffic, notoriety"):
		_finish()
		return
	for e: Variant in _bi.get("entries"):
		var body: Node3D = (e as Object).get("body")
		if body.has_meta("layout_id") and String(body.get_meta("layout_id")) == house_id:
			_a = e
	if not _check(_a != null, "house A (%s) found" % house_id):
		_finish()
		return
	_a_body = _a.get("body")
	_a_center = _a_body.global_position
	for b: Variant in _d.get("_buildings"):
		var hb: Variant = (b as Object).get("body")
		if hb is Node3D and (hb as Node).has_meta("layout_id"):
			var hp := (hb as Node3D).global_position
			_house_ids[Vector2i(roundi(hp.x), roundi(hp.z))] = String((hb as Node).get_meta("layout_id"))
	_ab = (_d.get("_by_body") as Dictionary).get(_a_body)
	if not _check(_ab != null, "house A registered in destruction"):
		_finish()
		return
	_print_box("world ready")
	_d.connect("pillar_destroyed", _on_pillar_destroyed)
	_d.connect("building_collapsed", _on_building_collapsed)
	_bi.connect("building_removed", _on_building_removed)
	_bi.connect("door_passed", _on_door_passed)
	var t0 := Time.get_ticks_usec()
	_check(bool(_bi.call("prepare_level", _a, B1)), "prepare A.B1")
	_check(bool(_bi.call("prepare_level", _a, FIRST_FLOOR)), "prepare A.1")
	_check(bool(_bi.call("prepare_level", _a, 0)), "prepare A.0")
	_say("A.B1 + A.1 + A.0 built in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	_goto("build")


## Paket-Einsturz möglich? (building_collapse.setup: erster BoxMesh-Kind des Körpers ≥ 12 m mit piece_mode-Shader) – nur gedruckt.
func _print_box(when: String) -> void:
	var box: Variant = _d.call("_box_of", _a_body)
	if not box is MeshInstance3D:
		_say("A facade box (%s): none" % when)
		return
	var mi := box as MeshInstance3D
	var mat := mi.material_override as ShaderMaterial
	var size: Vector3 = _ab.get("size")
	_say("A facade box (%s): %s mesh %s size %s, piece_mode shader %s, volume %.0f m3, piece collapses running %d" % [when, mi.name,
		mi.mesh.get_class(), str((mi.mesh as BoxMesh).size) if mi.mesh is BoxMesh else "-",
		str(mat != null and mat.shader != null and mat.shader.code.contains("piece_mode")), size.x * size.y * size.z,
		int(_d.get("_piece_collapses"))])


func _pillars() -> Array:
	return _a.get("pillars")


func _pillar_box(index: int) -> AABB:
	var p: Dictionary = _pillars()[index]
	var c: Vector2 = p["center"]
	var center := _a_body.global_position
	var floor_y := float(_bi.call("floor_world_y", _a, B1))
	var half := PillarKit.SIZE / 2.0
	return AABB(Vector3(center.x + c.x - half, floor_y, center.z + c.y - half), Vector3(PillarKit.SIZE, 3.3, PillarKit.SIZE))


func _index_of(side: Vector3) -> int:
	var pillars := _pillars()
	for i in pillars.size():
		if ((pillars[i] as Dictionary)["side"] as Vector3).is_equal_approx(side):
			return i
	return -1


func _probe() -> void:
	var pillars := _pillars()
	var spots := PillarKit.spots(_a.get("size"), _a.get("lift"), (_a.get("openings") as Dictionary).get(B1, []))
	var sides: Array[String] = []
	for p: Dictionary in pillars:
		sides.append("%s@%s" % [str(p["side"]), str(p["center"])])
	_say("A pillars %d (spots %d): %s" % [pillars.size(), spots.size(), ", ".join(sides)])
	# Integration 2026-10-20: Der Turm B023 hat seit dem Umbau der Platzsuche (an der Wand, nur entlang rutschen) an der −X-Wand,
	# (Aufzugsfreiraum, daneben der Mund von T003) keinen Pfeiler mehr – geprüft wird: gebaut = geplant, mindestens drei, Ziel dabei
	_check(pillars.size() == spots.size() and pillars.size() >= 3 and _index_of(_dir) >= 0,
		"A has the pillars PillarKit.spots plans (%d, >= 3, incl. the target side)" % pillars.size())
	for p: Dictionary in pillars:
		var body: Variant = p.get("body")
		var ok := body is StaticBody3D and is_instance_valid(body) and (body as StaticBody3D).collision_layer == Config.LAYER_BUILDINGS \
			and (body as Node).is_inside_tree()
		_check(ok, "pillar %s: body on LAYER_BUILDINGS, in tree" % str(p["side"]))
		if ok:
			_check((body as Node).has_meta("house_body") and (body as Node).get_meta("house_body") == _a_body,
				"pillar %s: meta house_body -> A" % str(p["side"]))
	if _case == "tower":
		_place_figures()   # Weg- und Schadensproben gehören dem Plan für Haus A (he/remote) – hier nur der Sturz
		return
	_nav_check()
	# PROBEN am −X-Pfeiler
	var li := _index_of(Vector3.LEFT)
	if not _check(li >= 0, "-X pillar exists"):
		_finish()
		return
	var box := _pillar_box(li)
	var floor_y := float(_bi.call("floor_world_y", _a, B1))
	var contact := Vector3(box.end.x + 0.2, floor_y + 1.0, box.get_center().z)
	_d.call("explosion", contact, PROBE_RADIUS, ROCKET_DAMAGE, false, false)
	var p_left: Dictionary = pillars[li]
	_check(int(p_left["state"]) == PillarKit.INTACT and is_equal_approx(float(p_left["health"]), PillarKit.HEALTH),
		"ion discharge (push_loose false) at the -X pillar: INTACT, health %.1f" % float(p_left["health"]))
	var probe := _rocket_point(li, box, floor_y + 1.0)
	if not _check(probe.is_finite(), "rocket probe point 3 m from -X pillar, other pillars out of reach"):
		_finish()
		return
	_say("rocket probe at %s (%.2f m from -X box)" % [str(probe), _box_distance(box, probe)])
	_d.call("explosion", probe, PROBE_RADIUS, ROCKET_DAMAGE, true, true)
	_check(int(p_left["state"]) == PillarKit.DAMAGED and absf(float(p_left["health"]) - ROCKET_HEALTH) <= ROCKET_TOLERANCE,
		"rocket 3 m: -X pillar DAMAGED, health %.1f (24 +- 4)" % float(p_left["health"]))
	for i in pillars.size():
		if i != li:
			_check(int((pillars[i] as Dictionary)["state"]) == PillarKit.INTACT, "probe left pillar %s INTACT" % str((pillars[i] as Dictionary)["side"]))
	_place_figures()


## Drei Wege über floor_map quer durch B1: kein Wegpunkt und kein Zwischenpunkt einer Strecke in einem Pfeiler.
func _nav_check() -> void:
	var rects := PillarKit.keep_rects(_pillars(), 0.0)
	var center := _a_body.global_position
	var map: RID = _bi.get("floor_map")
	var y := float(_bi.call("floor_world_y", _a, B1))
	var size: Vector3 = _a.get("size")
	var hx := size.x / 2.0 - 1.0
	var hz := size.z / 2.0 - 1.0
	for pair: Array in [[Vector2(-hx, 0.0), Vector2(hx, 0.0)], [Vector2(0.0, -hz), Vector2(0.0, hz)],
			[Vector2(-hx, hz), Vector2(hx, -hz)]]:
		var from := Vector3(center.x + pair[0].x, y + 0.25, center.z + pair[0].y)
		var to := Vector3(center.x + pair[1].x, y + 0.25, center.z + pair[1].y)
		var path := NavigationServer3D.map_get_path(map, from, to, true, Config.NAV_LAYER_INTERIOR)
		var inside := 0
		var prev := Vector3.INF
		for q: Vector3 in path:
			if _in(rects, Vector2(q.x - center.x, q.z - center.z)):
				inside += 1
			if prev.is_finite():
				for k in 10:
					var m := prev.lerp(q, float(k) / 10.0)
					if _in(rects, Vector2(m.x - center.x, m.z - center.z)):
						inside += 1
			prev = q
		var end: Vector3 = path[path.size() - 1] if path.size() > 0 else Vector3.INF
		_check(path.size() >= 2 and inside == 0 and Vector2(end.x - to.x, end.z - to.z).length() < 1.5,
			"B1 path %s -> %s: %d points, %d in a pillar, ends %.2f m from goal" % [str(pair[0]), str(pair[1]), path.size(), inside,
			Vector2(end.x - to.x, end.z - to.z).length() if end.is_finite() else INF])


## Ein Punkt PROBE_GAP von der −X-Pfeilerfläche im Grundriss, außer Reichweite aller anderen Pfeiler (sonst nähme die Probe sie mit).
func _rocket_point(li: int, box: AABB, y: float) -> Vector3:
	var center := _a_body.global_position
	var size: Vector3 = _a.get("size")
	var reach := minf(6.3, PROBE_RADIUS + 1.0)
	for d: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(1, -1), Vector2(1, 1), Vector2(1, 0)]:
		var n := d.normalized()
		var corner := Vector3(box.position.x if n.x < 0.0 else (box.end.x if n.x > 0.0 else box.get_center().x), y,
			box.position.z if n.y < 0.0 else (box.end.z if n.y > 0.0 else box.get_center().z))
		var p := corner + Vector3(n.x, 0.0, n.y) * PROBE_GAP
		if absf(p.x - center.x) > size.x / 2.0 - 0.35 or absf(p.z - center.z) > size.z / 2.0 - 0.35:
			continue
		var clear := true
		for i in _pillars().size():
			if i != li and _box_distance(_pillar_box(i), p) <= reach:
				clear = false
		if clear and absf(_box_distance(box, p) - PROBE_GAP) < 0.05:
			return p
	return Vector3.INF


# --- Figuren --------------------------------------------------------------------------------------------------------------

func _place_figures() -> void:
	_agents = _squad.get("agents")
	if not _check(_agents.size() >= 4, "4 agents"):
		_finish()
		return
	var side := _dir
	_target_index = _index_of(side)
	if not _check(_target_index >= 0, "target pillar on side %s exists" % str(side)):
		_finish()
		return
	var box := _pillar_box(_target_index)
	var floor_y := float(_bi.call("floor_world_y", _a, B1))
	var pc := box.get_center()
	if _case != "remote":
		_target_at = Vector3(pc.x, floor_y, pc.z) - side * CHARGE_INSET
	else:
		_target_at = Vector3(pc.x, floor_y + REMOTE_HEIGHT, pc.z) - side * (PillarKit.SIZE / 2.0)
	_say("target pillar %s box %s, charge/bomb at %s" % [str(side), str(box), str(_target_at)])
	for agent: Variant in _agents:
		(agent as Object).set("max_health", VICTIM_HEALTH)
		(agent as Object).set("health", VICTIM_HEALTH)
	# Agent 1 auf Etage 1, Agent 2 in B1 fern vom Ziel
	var up: Array = _bi.call("floor_points", _a, FIRST_FLOOR, 6)
	var down := _b1_points()
	if not _check(not up.is_empty() and down.size() >= 2, "standing points A.1 (%d) and A.B1 (%d)" % [up.size(), down.size()]):
		_finish()
		return
	_put(_agents[1], up[0])
	_put(_agents[2], down[0])
	_put(_agents[0], Vector3(60.0, 0.1, 1.5))
	_put(_agents[3], Vector3(62.0, 0.1, 1.5))
	var ground: Array = _bi.call("floor_points", _a, 0, 6)
	if not _check(not ground.is_empty(), "standing point A.0"):
		_finish()
		return
	var civilian := _spawn_person(ground[0], "Pillar_Civilian")
	var resident := _spawn_person(down[1], "Pillar_Resident")
	_bi.call("watch_resident", resident, _a, B1)
	_inner = [_agents[1], _agents[2], civilian, resident]
	_inner_names = {_agents[1]: "agent1 (A.1)", _agents[2]: "agent2 (A.B1)", civilian: "civilian (A.0, unobserved)",
		resident: "resident (A.B1, watch_resident)"}
	for w: Variant in _inner:
		_say("inner %s at %s" % [_inner_names[w], str((w as Node3D).global_position)])
	# Draußen: Passant und Wagen in der Fallzone, Kontrolle gegenüber (Remote gespiegelt an der Hausmitte)
	# Für Haus A genau die Plan-Punkte (41,5 | −3,6), (40 | −2,2), (40 | −22,0), bei Remote an der Hausmitte gespiegelt – allgemein
	# ab der Fassade der Fallseite: Passant 3,05 m davor und 1,5 m seitlich, Wagen 4,45 m davor, Kontrolle 3,35 m hinter der Gegenseite
	var c := _a_body.global_position
	var size: Vector3 = _a.get("size")
	var half_along := absf(_dir.x) * size.x / 2.0 + absf(_dir.z) * size.z / 2.0
	var aside := Vector3(absf(_dir.z), 0.0, absf(_dir.x)) * 1.5
	# Integration 2026-10-20 (Pfeiler stehen jetzt an der Wand und rutschen an ihr entlang): Der Passant steht auf der Seite, von der
	# der Zielpfeiler WEG gerutscht ist – sonst stand er (Remote, Pfeiler 2,5 m seitlich) im Sprengradius, wurde weggestoßen und
	# war beim Einsturz nicht mehr in der Fallzone
	var lateral: Vector2 = ((_pillars()[_target_index] as Dictionary)["center"] as Vector2)
	if Vector2(aside.x, aside.z).dot(lateral) > 0.01:
		aside = -aside
	var passer_at := Vector3(c.x, 0.0, c.z) + _dir * (half_along + 3.05) + aside
	var car_at := Vector3(c.x, 0.0, c.z) + _dir * (half_along + 4.45)
	var control_at := Vector3(c.x, 0.0, c.z) - _dir * (half_along + 3.35)
	for at: Vector3 in [passer_at, control_at, car_at]:
		var inside: Variant = _bi.call("building_at", at)
		_check(inside == null, "outdoor spot %s not in a house footprint" % str(at))
	_passer = _spawn_person(passer_at, "Pillar_Passer")
	_control = _spawn_person(control_at, "Pillar_Control")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9967
	_car = _traffic.call("_spawn_parked_car", car_at, Vector3.RIGHT, rng, 997)
	if _check(_car != null and (_traffic.get("cars") as Array).has(_car), "parked car spawned"):
		_car_start = (_car.get("node") as Node3D).global_position
		_say("car at %s (half length %.2f)" % [str(_car_start), float(_car.get("half_length"))])
	# HE: Agent 2 ausgewählt (die Kamera taucht in B1 ab – nach dem Einsturz muss sie wieder hinauf). Remote: erst Agent 0 (Zünder).
	_squad.call("select", 0 if _case == "remote" else 2)
	_goto("settle")


## B1-Stehpunkte, der fernste vom Ziel zuerst, alle > AGENT2_MIN vom Ziel und nicht neben einem Pfeiler.
func _b1_points() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var raw: Array = []
	for s: Dictionary in _bi.call("free_spots", _a, B1, 24, rng):
		raw.append(s["at"])
	raw.append_array(_bi.call("floor_points", _a, B1, 6))
	var goal := Vector2(_target_at.x, _target_at.z)
	var good: Array = []
	for p: Vector3 in raw:
		if Vector2(p.x, p.z).distance_to(goal) > AGENT2_MIN:
			good.append(p)
	good.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.z).distance_to(goal) > Vector2(b.x, b.z).distance_to(goal))
	# zwei Punkte mit Abstand zueinander (Agent 2 und Bewohner nicht ineinander)
	var picked: Array = []
	for p: Vector3 in good:
		var near := false
		for q: Vector3 in picked:
			if p.distance_to(q) < 1.5:
				near = true
		if not near:
			picked.append(p)
		if picked.size() >= 2:
			break
	return picked


func _put(agent: Variant, at: Vector3) -> void:
	var w := agent as Node3D
	w.global_position = at + Vector3(0.0, 0.05, 0.0)
	w.set("velocity", Vector3.ZERO)
	if w.has_method("move_to"):
		w.call("move_to", at)


func _spawn_person(at: Vector3, label: String) -> Node3D:
	var person: Variant = _crowd.call("spawn_unit", Config.ROLE_CIVILIAN, at, "", VICTIM_HEALTH)
	var w := person as Node3D
	w.name = label
	if w.has_method("equip"):
		w.call("equip", "", null)   # spawn_unit baut immer ein Modell – unbewaffnet heißt ohne
	# Fest an ihrem Platz wie ein Posten: Explosion und Beben erschrecken Unbewaffnete (panic), und wer flieht, stünde nicht mehr
	# dort, wo der Plan ihn prüft. Die Prüfung selbst bleibt: der Einsturz muss sie DORT treffen bzw. verschonen.
	w.set("hold_still", true)
	return w


# --- Zünden ---------------------------------------------------------------------------------------------------------------

func _arm() -> void:
	for w: Variant in _inner + [_passer, _control]:
		_check(not bool((w as Object).get("is_dead")), "before: %s alive" % _name_of(w))
	var a0: Object = _agents[0]
	_noto_before = float(_noto.call("level", a0))
	_block_start = _a_body.global_transform
	_print_box("arm")
	if _case != "remote":
		_combat.call("_place_charge", a0, WeaponStats.of("high_explosive"), _target_at)
		_say("HE placed by agent 0 at %s (fuse 10 s), notoriety %.2f" % [str(_target_at), _noto_before])
	else:
		var bombs: Object = _combat.get("remote_bombs")
		var weapon_id := String(bombs.get_script().get_script_constant_map().get("WEAPON_ID", "remote_explosive"))
		var bomb: Dictionary = bombs.call("test_attach", a0, _target_at, -_dir)
		if not _check(not bomb.is_empty(), "remote explosive sticks to the -Z pillar"):
			_finish()
			return
		_squad.call("select", 0)
		a0.set("weapon_name", weapon_id)
		_check(bool(bombs.call("request_detonate")), "request_detonate (agent 0 selected, %s)" % weapon_id)
		_say("remote attached at %s and detonated, notoriety %.2f" % [str(_target_at), _noto_before])
	_goto("fuse")


func _fuse() -> void:
	if _boom_ms >= 0:
		if _case == "remote":
			_squad.call("select", 2)   # Kamera in B1 (Agent 2) – nach dem Einsturz muss sie wieder hinauf
		_goto("creak")
		return
	if _t > FUSE_LIMIT:
		_check(false, "pillar destroyed within %.0f s" % FUSE_LIMIT)
		_finish()


func _on_pillar_destroyed(body: Node3D, side: Vector3, at: Vector3) -> void:
	var state := int(_bi.call("pillar_state", _a, _target_index)) if _a != null else -1
	_pillar_hits.append([body, side, at, state])
	_say("pillar_destroyed house %s side %s at %s (target state %d) t %.2f" % [str(body.get_meta("layout_id", "?")) if is_instance_valid(body) else "?",
		str(side), str(at), state, _t])
	if body == _a_body and side.is_equal_approx(_dir) and _boom_ms < 0:
		_boom_ms = Time.get_ticks_msec()
		_boom_t = 0.0
		_measuring = true
		_frame_list.clear()


func _creak() -> void:
	if _t <= CREAK_CHECK:
		var standing := bool(_ab.get("collapsing")) and not bool(_ab.get("collapsed"))
		var alive := true
		for w: Variant in _inner:
			if bool((w as Object).get("is_dead")):
				alive = false
		if not standing or not alive:
			_creak_ok = false
		return
	if not _creak_checked:
		_creak_checked = true
		_check(_creak_ok, "until +%.1f s: A only collapsing (not collapsed), all inside alive" % CREAK_CHECK)
	_goto("fall")
	_t = CREAK_CHECK


func _fall() -> void:
	_track_fall()
	if _t >= WATCH_TIME:
		_report()


## Sturz verfolgen: der Steuerknoten (building_collapse.gd) des Hauses, sonst der Körper (Block).
func _track_fall() -> void:
	if not bool(_ab.get("collapsed")):
		return
	if _collapse_node == null:
		for child in (_d as Node).get_children():
			if child.get("_b") == _ab:
				_collapse_node = child
				_mode = String(child.get("mode_name"))
				_say("collapse node found: mode %s, pieces %d, forced %s, runway %.2f, fall_reach %.2f" % [_mode,
					(child.get("_pieces") as Array).size(), str(child.get("forced_dir")), float(child.get("_runway_m")),
					float(child.get("fall_reach"))])
				break
		if _collapse_node == null and _mode == "":
			_mode = "block"
			_say("no collapse node: block mode")
	var xf := Transform3D()
	var start := Transform3D()
	if _collapse_node != null and is_instance_valid(_collapse_node):
		var pieces: Array = _collapse_node.get("_pieces")
		if pieces.is_empty():
			return
		var top: Variant = pieces[pieces.size() - 1]
		var pivot: Variant = top.get("pivot")
		if not (pivot is Node3D) or not is_instance_valid(pivot):
			return
		xf = (pivot as Node3D).global_transform
		if not _top_seen:
			_top_seen = true
			_top_start = xf
		start = _top_start
	elif _mode == "block":
		if not is_instance_valid(_a_body):
			return
		xf = _a_body.global_transform
		start = _block_start
	else:
		return
	var cross := _dir.cross(Vector3.UP).normalized()
	var up := xf.basis.y.normalized()
	var tilt := up.dot(_dir)
	if tilt > _tilt_best:
		_tilt_best = tilt
		_tilt_cross = absf(up.dot(cross))
		_tilt_vec = Vector3(up.x, 0.0, up.z)
	var off := xf.origin - start.origin
	var shift := off.dot(_dir)
	if shift > _shift_best:
		_shift_best = shift
		_shift_cross = absf(off.dot(cross))
		_shift_vec = Vector3(off.x, 0.0, off.z)


func _on_building_removed(body: Node3D) -> void:
	if body != _a_body or _removed_seen:
		return
	_removed_seen = true
	for w: Variant in _inner:
		var dead := bool((w as Object).get("is_dead"))
		_died_at_removal[w] = dead and bool(_alive_prev.get(w, false))
	_say("A removed from interiors at t %.2f (state %s)" % [_t, _state])


func _on_building_collapsed(pos: Vector3) -> void:
	var near_a := Vector2(pos.x - _a_center.x, pos.z - _a_center.z).length() < 1.0
	var id := String(_house_ids.get(Vector2i(roundi(pos.x), roundi(pos.z)), "?"))
	_collapsed_ids.append(id)
	_say("building_collapsed %s at %s (A %s) t %.2f" % [id, str(pos), str(near_a), _t])
	if not near_a or _announce_ms >= 0:
		return
	_announce_ms = Time.get_ticks_msec()
	_announce_t = _t
	_noto_jump = float(_noto.call("level", _agents[0])) - _noto_prev
	_zone_seen = _d.get("last_fall_zone")
	var p_at := _passer.global_position
	_zone_victims["passer"] = [_zone_seen.grow(0.05).has_point(Vector3(p_at.x, _zone_seen.get_center().y, p_at.z)),
		bool(_passer.get("is_dead")), bool(_alive_prev.get(_passer, false))]
	var car_in := _zone_seen.grow(0.05).has_point(Vector3(_car_start.x, _zone_seen.get_center().y, _car_start.z))
	_zone_victims["car"] = [car_in, not (_traffic.get("cars") as Array).has(_car)]


func _on_door_passed(agent: Node3D, entered: bool) -> void:
	if _state in ["fuse", "creak", "fall"] and not entered and (agent == _agents[1] or agent == _agents[2]):
		_door_out.append(String(agent.name))


# --- Auswertung -----------------------------------------------------------------------------------------------------------

func _report() -> void:
	_measuring = false
	# Pfeiler
	var hit_ok := false
	for h: Array in _pillar_hits:
		if h[0] == _a_body and (h[1] as Vector3).is_equal_approx(_dir) and int(h[3]) == PillarKit.DESTROYED:
			hit_ok = true
	_check(hit_ok, "target pillar DESTROYED in the blast frame, pillar_destroyed(A, %s)" % str(_dir))
	# Sturz
	_say("fall mode %s: top tilt along %.3f cross %.3f (horizontal up %s), shift along %.2f m cross %.2f m (%s)" % [_mode,
		_tilt_best, _tilt_cross, str(_tilt_vec), _shift_best, _shift_cross, str(_shift_vec)])
	var measured := _shift_vec.normalized() if _shift_vec.length() > 0.01 else Vector3.ZERO
	_say("MEASURED topple direction %s (expected %s)" % [str(measured.snapped(Vector3.ONE * 0.01)), str(_dir)])
	_check(_mode in ["lean", "topple", "block"], "collapse mode lean/topple/block (%s)" % _mode)
	_check(_tilt_best > TILT_MIN and _tilt_cross < 0.5 * _tilt_best, "top leans toward %s: %.3f > %.2f, cross %.3f < half" % [
		str(_dir), _tilt_best, TILT_MIN, _tilt_cross])
	_check(_shift_best > SHIFT_MIN and _shift_cross < 0.5 * _shift_best, "top moves toward %s: %.2f m > %.1f, cross %.2f < half" % [
		str(_dir), _shift_best, SHIFT_MIN, _shift_cross])
	# Insassen
	var dead_inside := 0
	for w: Variant in _inner:
		var o := w as Object
		var dead := bool(o.get("is_dead"))
		if dead:
			dead_inside += 1
		var node := w as Node3D
		_check(dead and bool(_died_at_removal.get(w, false)) and node.has_meta("sunk") and node.has_meta("weapons_spilled"),
			"%s killed by the collapse (died in the frame A was removed: %s, sunk %s)" % [_name_of(w),
			str(_died_at_removal.get(w, false)), str(node.has_meta("sunk"))])
		_check(not node.visible, "%s buried: invisible at the end" % _name_of(w))
	_check(_door_out.is_empty(), "no door_passed(false) for agent 1/2 (%s)" % str(_door_out))
	_check(_removed_seen and not (_bi.get("entries") as Array).has(_a), "A unregistered from interiors")
	# Draußen
	var pz: Array = _zone_victims.get("passer", [false, false, false])
	var cz: Array = _zone_victims.get("car", [false, false])
	_say("fall zone %s" % str(_zone_seen))
	_check(bool(pz[0]) and bool(pz[1]) and bool(pz[2]), "passer in last_fall_zone (%s), killed there (%s, alive just before %s)" % [
		str(pz[0]), str(pz[1]), str(pz[2])])
	_check(bool(cz[0]) and bool(cz[1]), "parked car in last_fall_zone (%s), crushed (not in traffic.cars: %s)" % [str(cz[0]), str(cz[1])])
	_check(not bool(_control.get("is_dead")), "control figure %s alive" % str(_control.global_position))
	_check(not bool((_agents[0] as Object).get("is_dead")) and not bool((_agents[3] as Object).get("is_dead")), "agents 0 and 3 alive")
	# Meldung und Schuld
	var announce := (_announce_ms - _boom_ms) if _announce_ms >= 0 else -1
	_check(_announce_ms >= 0 and announce <= ANNOUNCE_LIMIT_MS, "building_collapsed for A %d ms (game %.2f s) after the blast (<= 8000 ms)" % [
		announce, _announce_t])
	var noto_end := float(_noto.call("level", _agents[0]))
	if _case != "remote":
		_check(_noto_jump > 0.01, "HE: agent 0 notoriety rises at building_collapsed (+%.2f; %.2f -> %.2f)" % [_noto_jump, _noto_before, noto_end])
	else:
		_check(absf(_noto_jump) <= 0.001 and noto_end <= _noto_before + 0.001, "remote: agent 0 notoriety unchanged (%.2f -> %.2f, jump %.3f)" % [
			_noto_before, noto_end, _noto_jump])
	var rig: Variant = _main.get("camera_rig")
	if rig is Object:
		_check(is_nan(float((rig as Object).get("pivot_abs_y"))), "camera pivot back at the surface (pivot_abs_y NAN)")
	# Kette (nur gedruckt)
	_say("collapsed houses (building_collapsed order): %s" % str(_collapsed_ids))
	_say("KILLS inside %d/%d, outside passer %s car %s, control alive %s" % [dead_inside, _inner.size(), str(pz[1]), str(cz[1]),
		str(not bool(_control.get("is_dead")))])
	# Bildzeit
	var total := 0.0
	var worst := 0.0
	for ms: float in _frame_list:
		total += ms
		worst = maxf(worst, ms)
	var mean := total / maxf(float(_frame_list.size()), 1.0)
	_check(_frame_list.size() > 10 and worst < FRAME_MAX_MS and mean < FRAME_MEAN_MS, "frame time over %.0f s: %d frames, max %.1f ms, mean %.1f ms" % [
		WATCH_TIME, _frame_list.size(), worst, mean])
	_finish()


func _name_of(w: Variant) -> String:
	if _inner_names.has(w):
		return String(_inner_names[w])
	if w == _passer:
		return "passer"
	if w == _control:
		return "control"
	return str(w)


static func _box_distance(box: AABB, p: Vector3) -> float:
	return p.clamp(box.position, box.end).distance_to(p)


static func _in(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false
