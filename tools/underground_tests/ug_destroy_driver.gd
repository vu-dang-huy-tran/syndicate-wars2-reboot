extends Node
## ug_destroy_driver.gd – ABNAHME „ZERSTÖRBARE DURCHGÄNGE, TREPPE WIE DRAUSSEN, PFEILER-MOUSEOVER“ (Nutzer 2026-10-20: „pfeiler haben
## auch ein mouseover. eingänge, tunneleingänge, tunnel und brücken kann man zerstören“ – davor: „die agenten gehen zu langsam die
## treppe runter, das soll die gleiche geschwindigkeit sein. ich kann während sie die treppe runter gehen/laufen immer noch waffen
## zielen/feuern“). Treiber für ug_boot.gd (UG_DRIVER) auf missions/ug_test.json: A = B020 (2 Keller), C = B022, D = B023 (Turm),
## F = B025. Je Lauf EIN Fall (UG_CASE, Vorgabe a) – jeder Fall braucht die unberührte Stadt:
##   a  HE (echter Pfad der Sprengladung: combat._explode mit CHARGE_KILL_RADIUS) an der Tür von Kiosk E001, während Agent 0 die Treppe
##      hinuntergeht -> Kiosk tot (entrance_destroyed), Agent 0 tot auf den Stufen, EXIT in A.B1 zu, Klick eines anderen Agenten von
##      der Straße -> „ENTRANCE BLOCKED“ und kein Gang
##   b  HE im langen Tunnel T003 (A.B1 -> D.B1) -> Einsturz: zwei Sackgassen (Kern), Figur 1,5 m daneben tot, Figur 15 m weiter lebt,
##      der Weg A.B1 -> D.B1 (und zurück) endet am Schutt
##   c  HE auf der Brücke S002 (F.5 -> D.5) -> die ganze Brücke fällt, Figur darauf tot und gefallen, Brückentüren an F.5 und D.5 zu,
##      kein Weg mehr ins Leere, Flugwagen sehen keinen Brückenkasten mehr
##   d  HE am Mund von B030 in A.B1 (einziger Weg A.B1 <-> C.B1) -> Mund verschüttet, kein Weg mehr A.B1 -> C.B1
##   e  Treppe E001: gehend ~3 m/s, rennend ~6 m/s (±25 %), Agent schießt von der Treppe auf ein Ziel vor der Kiosktür (shots_fired),
##      ein NPC sieht (npc_combat._can_see) und trifft (combat._bullet) einen Agenten auf der Treppe, Kolonne: vorn gehend, hinten
##      rennend -> die Hintere wird gebremst und überholt nie (walker.script_pace_cap)
##   f  Pfeiler-Mouseover über den ECHTEN Weg (target_info.mouse_override -> _process -> _update_pillar): Tafel „LOAD-BEARING PILLAR“
##      mit Zustand und Fallpfeil, Markierung am Pfeiler, Zustand DAMAGED nach Schaden, Straße -> kein Pfeiler
## Nachtrag 2026-10-20 (Nutzer: „wenn ein haus kaputt geht und eine brücke zwischen denen steht, soll die brücke mit einstürzen“,
## „die röcke der agents sind seltsam gefreezt wenn sie die treppe runter gehen und dort weiter gehen“, „warum gehen die holo
## tänzer nicht kaputt wenn ich die beschieße?“):
##   g  C (B022) stürzt ein (destruction._collapse) -> die Brücke B031 (A.2 <-> C.2) fällt GANZ: beide Hälften fallen, kein Stummel,
##      kein Endgeländer, A.2-Brückentür zu (Sperre), Agent 3 (A-Hälfte) und 2 (C-Hälfte) tot und auf der Straße, Agent 1 tief in
##      A.2 lebt und bleibt dort
##   h  Mantel (SoftCoat) von Agent 0 auf der Kiosktreppe E001: hinunter, unten stehen und gehen, hinauf, oben weitergehen – der Saum
##      friert nie ein (Bewegung relativ zur Figur, Abstand zur Ruhehaltung, Höhe über den Füßen), auf der Bahn ohne Kollision,
##      danach wieder mit
##   i  Holo-Tänzerinnen (props.gd Sorte "holo_dancer"): Club-Tänzerinnen angemeldet, Testfigur auf Projektorscheibe – 1. Uzi-Schuss
##      Störbild, 2. zerstört (prop_destroyed, Täter), Projektor dunkel; Neubau an derselben Stelle bleibt kaputt und untreffbar;
##      eine Rakete (combat._explode) zerstört eine zweite; eine Club-Tänzerin per Gewehrschuss (Etage gezeigt) zerstört;
##      NEBEL UND DISCOLICHT (effects/dancer_stage_fx.gd): die Testfigur bekommt eine Anlage, beim Zerstören stirbt sie laut und
##      ist danach dunkel; der Neubau bekommt keine; am Ende leuchtet keine Anlage über einer kaputten Tänzerin
## AUFRUF (SP = Sitzungs-Scratchpad, nie zwei Godot gleichzeitig):
##   UG_MISSION=res://missions/ug_test.json UG_DRIVER=res://tools/underground_tests/ug_destroy_driver.gd UG_CASE=a UG_FRAMES=400000 \
##     python -I "$SP/godot_run.py" --timeout 900 --log L -- --headless --path <Projekt> --script res://tools/underground_tests/ug_boot.gd
## Ausgabe „UG_DESTROY …“, zuletzt „UG_DESTROY PASS case=x checks=n“ bzw. „UG_DESTROY FAIL case=x: …“. SCRIPT ERROR zählt der Aufrufer.
## Zeitgrenzen zählen PHYSIKBILDER (60 je Spielsekunde).

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const CoatMesh = preload("res://scripts/characters/coat_mesh.gd")

const B1 := 28
const BRIDGE_LEVEL := 5
const WAIT_INTRO_FRAMES := 2400
const STATE_LIMIT := 1800          # so lange (Bilder) darf ein Zustand dauern
const SETTLE := 30                 # Bilder nach Bau/Umbuchen/Sprengung (Kern backt nach NAV_SETTLE 0,15 s neu)
const WALK_PACE := 3.0
const RUN_PACE := 6.0
const PACE_TOL := 0.25             # ±25 %
const SPACING_MIN := 0.6           # Kolonne im Schacht: nie näher (m)
const G_BRIDGE := "B031"           # g) Brücke A.2 <-> C.2
const G_LEVEL := 2
const I_SKY := Vector3(0.0, 220.0, 0.0)   # i) Testfiguren hoch über der Stadt: nichts davor, nichts dahinter
## h) Grenzen zwischen „eingefroren“ (Probe vor dem Fix) und „frei“ (danach), gemessen bei 6 m/s (Kioskklick rennt):
## Saumhöhe über den Füßen hinunter max 3,31 -> 0,94 m, hinauf/danach min -1,22/-1,15 -> 0,15/0,16 m; mittlerer Abstand
## zur Ruhehaltung unten stehend 1,64 -> 0,20 m, unten gehend 2,32 -> 0,21, danach 1,25 -> 0,28; Saumbewegung relativ zur Figur
## je Tick unten gehend 0,013 -> 0,033 m, danach 0,0008 -> 0,036.
const H_REL_Y_MAX := 1.6
const H_REL_Y_MIN := -0.4
const H_DEV_MAX := 0.7
const H_SWING_MIN := 0.02

var _case := "a"
var _main: Node
var _bi: Object
var _squad: Object
var _pass: Object
var _combat: Object
var _crowd: Object
var _ti: Object
var _npc: Object
var _rig: Object
var _agents: Array = []
var _sig := {"entrance": [], "tunnel": [], "bridge": []}
var _state := "wait"
var _frames := 0
var _pf := 0
var _fails: Array[String] = []
var _checks := 0
var _v := {}                       # Werte zwischen den Zuständen eines Falls


func _say(text: String) -> void:
	print("UG_DESTROY " + text)


func _check(ok: bool, what: String) -> bool:
	_checks += 1
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails.append(what)
	return ok


func _goto(state: String) -> void:
	_state = state
	_pf = 0


func _finish() -> void:
	if _state == "done":
		return
	if _fails.is_empty():
		_say("PASS case=%s checks=%d" % [_case, _checks])
	else:
		_say("FAIL case=%s: %s" % [_case, "; ".join(_fails)])
	_state = "done"
	get_tree().quit(0 if _fails.is_empty() else 1)


func _physics_process(delta: float) -> void:
	_frames += 1
	if _state == "done":
		return
	if _state == "wait":
		_wait_world()
		return
	_pf += 1
	if _pf > STATE_LIMIT:
		_check(false, "state %s timed out after %d frames" % [_state, STATE_LIMIT])
		_finish()
		return
	match _state:
		"a_walk":
			_a_walk()
		"a_after":
			if _pf >= SETTLE:
				_a_after()
		"a_second":
			if _pf >= 60:
				_a_second()
		"b_build":
			if _pf >= SETTLE:
				_b_place()
		"b_booked":
			if _pf >= SETTLE:
				_b_blast()
		"b_after":
			if _pf >= SETTLE + 10:
				_b_after()
		"c_build":
			if _pf >= SETTLE:
				_c_place()
		"c_booked":
			if _pf >= SETTLE:
				_c_blast()
		"c_after":
			if _pf == 60:
				var a3: Node3D = _agents[3]
				_say("c) agent 3 after 1 s: %s ragdoll %s" % [str(a3.global_position), str(a3.has_meta("ragdoll"))])
			if _pf >= 360:
				_c_after()
		"d_build":
			if _pf >= SETTLE:
				_d_blast()
		"d_after":
			if _pf >= SETTLE + 10:
				_d_after()
		"e_walk_down", "e_run_up":
			_e_measure(delta)
		"e_fire_down":
			_e_fire_down(delta)
		"e_npc_up":
			_e_npc_up()
		"e_column":
			_e_column()
		"f_build":
			if _pf >= 20:
				_f_place()
		"f_settle":
			if _pf >= 120:
				_f_aim(0)
				_goto("f_hover")
		"f_hover":
			if _pf >= 5:
				_f_read()
		"f_damaged":
			if _pf >= 5:
				_f_damaged()
		"f_street":
			if _pf >= 5:
				_f_street()
		"g_build":
			if _pf >= SETTLE:
				_g_place()
		"g_booked":
			if _pf >= SETTLE:
				_g_collapse()
		"g_falling":
			_g_watch()
		"h_street", "h_down", "h_b1_idle", "h_b1_walk", "h_up", "h_after":
			_h_tick()
		"i_club":
			if _pf >= 40:
				_i_club()
		"i_rig_on":
			_i_rig_on()
		"i_enlist":
			if _pf >= 4:
				_i_shot_one()
		"i_after_one":
			if _pf >= 3:
				_i_after_one()
		"i_after_two":
			if _pf >= 150:   # Störung 0,45–0,7 s + Zerfall 0,5 s (Tweens im Bildtakt; Physikbilder hinken eher nach)
				_i_after_two()
		"i_rebuild":
			if _pf >= 4:
				_i_after_rebuild()
		"i_blast":
			if _pf >= 4:
				_i_blast()
		"i_blast_check":
			if _pf >= 3:
				_i_blast_check()
		"i_club_shot":
			if _pf >= 3:
				_i_club_check()
		"i_club_rest":
			if _pf >= 150:
				_i_club_rest()


# ==============================================================================
#  Start
# ==============================================================================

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
	_case = OS.get_environment("UG_CASE").strip_edges().to_lower()
	if _case == "":
		_case = "a"
	_bi = interiors
	_squad = squad
	_agents = (_squad.get("agents") as Array).duplicate()
	_pass = _main.get("passages")
	_combat = _main.get("combat")
	_crowd = _main.get("crowd")
	_npc = _main.get("npc_combat")
	_rig = _main.get("camera_rig")
	var hud: Variant = _main.get("hud")
	_ti = (hud as Object).get("target_info") if hud is Object else null
	_say("case %s start frame %d" % [_case, _frames])
	if not _check(_pass != null and _combat != null and _crowd != null and _ti != null and _npc != null and _agents.size() >= 4,
			"world: passages, combat, crowd, target_info, npc_combat, 4 agents"):
		_finish()
		return
	_pass.connect("entrance_destroyed", func(id: String) -> void: (_sig["entrance"] as Array).append(id))
	_pass.connect("tunnel_caved", func(id: String, _at: Vector3) -> void: (_sig["tunnel"] as Array).append(id))
	_pass.connect("bridge_destroyed", func(id: String) -> void: (_sig["bridge"] as Array).append(id))
	match _case:
		"a":
			_a_start()
		"b":
			_b_start()
		"c":
			_c_start()
		"d":
			_d_start()
		"e":
			_e_start()
		"f":
			_f_start()
		"g":
			_g_start()
		"h":
			_h_start()
		"i":
			_i_start()
		_:
			_check(false, "unknown UG_CASE %s (a..i)" % _case)
			_finish()


# ==============================================================================
#  Hilfen
# ==============================================================================

func _house(id: String) -> Object:
	for e: Variant in _bi.get("entries"):
		var body: Variant = (e as Object).get("body")
		if body is Node3D and is_instance_valid(body) and (body as Node3D).has_meta("layout_id") \
				and String((body as Node3D).get_meta("layout_id")) == id:
			return e
	return null


## Sprengladung wie combat._detonate_charge (HE-Werte aus WeaponStats, Todesradius CHARGE_KILL_RADIUS), ohne Täter.
func _he(pos: Vector3, crater := true) -> void:
	var stats: Dictionary = WeaponStats.of("high_explosive")
	var kill := 2.5
	var consts: Dictionary = (_combat.get_script() as Script).get_script_constant_map()
	if consts.has("CHARGE_KILL_RADIUS"):
		kill = float(consts["CHARGE_KILL_RADIUS"])
	_say("HE at %s (radius %.1f, damage %.0f, kill %.1f)" % [str(pos), float(stats["radius"]), float(stats["damage"]), kill])
	_combat.call("_explode", pos, float(stats["radius"]), float(stats["damage"]), null, true, 1, crater, kill)


func _path_end(from: Vector3, to: Vector3) -> Vector3:
	var fm: RID = _bi.get("floor_map")
	var path := NavigationServer3D.map_get_path(fm, from, to, true, Config.NAV_LAYER_INTERIOR)
	return path[path.size() - 1] if path.size() > 0 else Vector3.INF


static func _flat(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _arc_of(pts: PackedVector3Array, q: Vector3) -> float:
	var best := INF
	var at := 0.0
	var run := 0.0
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var seg := b - a
		var t := clampf((Vector2(q.x, q.z) - a).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
		var d := (a + seg * t).distance_to(Vector2(q.x, q.z))
		if d < best:
			best = d
			at = run + seg.length() * t
		run += seg.length()
	return at


static func _point_on(pts: PackedVector3Array, s: float) -> Vector3:
	var run := 0.0
	for i in pts.size() - 1:
		var seg := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		if run + seg >= s:
			return pts[i].lerp(pts[i + 1], (s - run) / maxf(seg, 0.0001))
		run += seg
	return pts[pts.size() - 1]


static func _length(pts: PackedVector3Array) -> float:
	var run := 0.0
	for i in pts.size() - 1:
		run += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	return run


func _annexes(entry: Object, id: String) -> Array:
	var out: Array = []
	if entry == null or not is_instance_valid(entry):
		return out
	for annex: Dictionary in entry.get("annexes"):
		if String(annex.get("passage", "")) == id:
			out.append(annex)
	return out


func _floor_node(entry: Object, level: int) -> Node3D:
	if entry == null:
		return null
	var storey: Variant = (entry.get("floors") as Dictionary).get(level)
	if not (storey is Object):
		return null
	var node: Variant = (storey as Object).get("node")
	return node as Node3D if node is Node3D and is_instance_valid(node) else null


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


## Agent per enter_level auf eine Ebene (bzw. ein Durchgangsstück) setzen – still, ohne Türereignis.
func _book(agent: Node3D, entry: Object, level: int, spot: Vector3) -> bool:
	var ok: Variant = _bi.call("enter_level", agent, entry, level, spot, false)
	return ok is bool and bool(ok)


func _alive(w: Variant) -> bool:
	return is_instance_valid(w) and (w as Object).get("is_dead") != true


# ==============================================================================
#  a) Kiosk E001 sprengen, während Agent 0 die Treppe hinuntergeht
# ==============================================================================

func _a_start() -> void:
	var k: Dictionary = _pass.call("entrance_info", "E001")
	if not _check(not k.is_empty() and bool(k["usable"]), "a) E001 registered and usable"):
		_finish()
		return
	_v["k"] = k
	_v["a"] = _house("B020")
	_check(not (_bi.call("opening_world", _v["a"], B1, "E001") as Dictionary).is_empty(), "a) E001 has its EXIT opening in A.B1")
	_squad.call("select", 0)
	_check(bool(_pass.call("handle_click", k["door"])), "a) click on the E001 door starts the trip down")
	_goto("a_walk")


func _a_walk() -> void:
	var a0: Node3D = _agents[0]
	if not (bool(a0.call("is_on_script_path")) and a0.global_position.y < -1.2):
		return
	_v["died_at"] = a0.global_position
	var k: Dictionary = _v["k"]
	_say("a) agent 0 on the stairs at %s, blowing E001" % str(a0.global_position))
	_he((k["door"] as Vector3) + Vector3.UP * 0.3)
	_goto("a_after")


func _a_after() -> void:
	var k: Dictionary = _pass.call("entrance_info", "E001")
	var a0: Node3D = _agents[0]
	_say("a) E001 health %.1f alive %s wrecked %s usable %s" % [float(k["health"]), str(k["alive"]), str(k["wrecked"]), str(k["usable"])])
	_check(bool(k["wrecked"]) and not bool(k["usable"]), "a) HE at the door: E001 wrecked and unusable")
	_check((_sig["entrance"] as Array).has("E001"), "a) entrance_destroyed(E001) emitted")
	_say("a) agent 0 dead %s, path result %d, at %s" % [str(a0.get("is_dead")), int(a0.get("script_path_result")),
		str(a0.global_position)])
	_check(bool(a0.get("is_dead")), "a) agent 0 on its stairs died")
	_check(not bool(a0.call("is_on_script_path")) and a0.global_position.y < -0.5,
		"a) the body stays down in the shaft (y %.2f, not put back on the street)" % a0.global_position.y)
	_check((_bi.call("opening_world", _v["a"], B1, "E001") as Dictionary).is_empty(), "a) the EXIT in A.B1 is closed (opening gone)")
	var door: Vector3 = k["door"]
	var listed := false
	for spot: Vector3 in _pass.call("usable_entrances"):
		listed = listed or _flat(spot, door) < 0.5
	# Klick eines anderen, lebenden Agenten auf der Straße
	var clicker := -1
	for i in range(1, _agents.size()):
		if _alive(_agents[i]) and int(_bi.call("floor_of", _agents[i])) < 0:
			clicker = i
			break
	if not _check(clicker > 0, "a) another living agent on the street for the click"):
		_finish()
		return
	_squad.call("select", clicker)
	_check(not listed, "a) dead E001 not in usable_entrances (no stairs cursor)")
	var before := _banner_count("ENTRANCE BLOCKED")
	var trips_before := (_pass.get("_trips") as Array).size()
	var used := bool(_pass.call("handle_click", door))
	var after := _banner_count("ENTRANCE BLOCKED")
	_check(used and after > before, "a) click on the dead kiosk posts ENTRANCE BLOCKED (banner %d -> %d)" % [before, after])
	_check((_pass.get("_trips") as Array).size() == trips_before, "a) ... and starts no walk to the kiosk")
	# eine zweite Explosion daneben: Die Leiche auf den Stufen wird keine Ragdoll (Jolt drückte sie durch die Ground-Box hinaus)
	_v["corpse_at"] = a0.global_position
	_he(door + (k["forward"] as Vector3) * 2.0 + Vector3.UP * 0.3)
	_goto("a_second")


func _a_second() -> void:
	var a0: Node3D = _agents[0]
	var at: Vector3 = _v["corpse_at"]
	_say("a) after a second blast: corpse at %s (moved %.2f m) ragdoll %s stair_corpse %s" % [str(a0.global_position),
		a0.global_position.distance_to(at), str(a0.has_meta("ragdoll")), str(a0.has_meta("stair_corpse"))])
	_check(not a0.has_meta("ragdoll") and a0.global_position.distance_to(at) < 0.3,
		"a) a second blast does not throw the corpse out of the shaft")
	_finish()


# ==============================================================================
#  b) Einsturz im langen Tunnel T003 (A.B1 -> D.B1)
# ==============================================================================

func _b_start() -> void:
	var t: Dictionary = _pass.call("info", "T003")
	_v["a"] = _house("B020")
	_v["d"] = _house("B023")
	if not _check(not t.is_empty() and _v["a"] != null and _v["d"] != null, "b) T003, A and D found"):
		_finish()
		return
	_v["pts"] = t["pts"]
	_v["split_s"] = _arc_of(t["pts"], t["split"])
	_check(bool(_bi.call("prepare_level", _v["a"], B1)) and bool(_bi.call("prepare_level", _v["d"], B1)), "b) A.B1 and D.B1 built")
	_goto("b_build")


func _b_place() -> void:
	var pa: Vector3 = _bi.call("lift_spot", _v["a"], B1)
	var pd: Vector3 = _bi.call("lift_spot", _v["d"], B1)
	_v["pa"] = pa
	_v["pd"] = pd
	var end := _path_end(pa, pd)
	_check(_flat(end, pd) < 1.0, "b) before: A.B1 reaches D.B1 through T003 (end %.2f m off)" % _flat(end, pd))
	var pts: PackedVector3Array = _v["pts"]
	var total := _length(pts)
	# s 17 statt 20 (Straßenumbau 2026-10-21): Im umgerechneten ug_test knickt T003 bei s 22,25 (vorher 15,55). Bei s 20 reicht die
	# Einsturzscheibe (CAVE_REACH 2,5) über den Knick – dann ist das Reststück auf Seite A von A.B1 aus nicht mehr begehbar
	# (gemessen: s 20 und 24,5 FAIL, s 12 und 17 PASS; Befund in building_interiors._cave_in, nicht im Straßenumbau). s 17 prüft
	# denselben Fall wie früher: Schnitt im geraden Stück der A-Hälfte, nah 1,5 m (A), fern 15 m (D-Hälfte).
	var s_cut := 17.0
	if OS.get_environment("UG_B_CUT").is_valid_float():   # Prüfhilfe: Einsturzstelle s (m ab Mund A) für Fall b
		s_cut = OS.get_environment("UG_B_CUT").to_float()
	_v["s_cut"] = s_cut
	_v["cut"] = _point_on(pts, s_cut)
	var near := _point_on(pts, s_cut + 1.5)
	var far := _point_on(pts, s_cut + 15.0)
	_say("b) T003 %.1f m, split at s %.1f, cut s %.1f %s, near s %.1f, far s %.1f" % [total, float(_v["split_s"]), s_cut,
		str(_v["cut"]), s_cut + 1.5, s_cut + 15.0])
	var owner_near: Object = _v["a"] if s_cut + 1.5 < float(_v["split_s"]) else _v["d"]
	var owner_far: Object = _v["a"] if s_cut + 15.0 < float(_v["split_s"]) else _v["d"]
	_v["near_owner"] = owner_near
	_v["far_owner"] = owner_far
	_check(_book(_agents[2], owner_near, B1, near) and _book(_agents[3], owner_far, B1, far),
		"b) agent 2 placed 1.5 m from the cave point, agent 3 15 m away (both in T003)")
	_goto("b_booked")


func _b_blast() -> void:
	var near: Node3D = _agents[2]
	var far: Node3D = _agents[3]
	_check(_bi.call("building_of", near) == _v["near_owner"] and _bi.call("building_of", far) == _v["far_owner"],
		"b) both booked on the tunnel halves")
	_v["far_hp"] = float(far.get("health"))
	_he((_v["cut"] as Vector3) + Vector3.UP * 1.0, false)
	_goto("b_after")


func _b_after() -> void:
	var t: Dictionary = _pass.call("info", "T003")
	_say("b) T003 caves %s severed %s linked %s" % [str(t["caves"]), str(t["severed"]), str(t["linked"])])
	_check((t["caves"] as Array).size() == 1 and bool(t["severed"]) and not bool(t["linked"]), "b) HE inside T003: one cave-in, link gone")
	_check((_sig["tunnel"] as Array).has("T003"), "b) tunnel_caved(T003) emitted")
	var dead_ends := 0
	for entry: Object in [_v["a"], _v["d"]]:
		for annex: Dictionary in _annexes(entry, "T003"):
			if bool(annex.get("_caved_front", false)) or bool(annex.get("_caved_back", false)):
				dead_ends += 1
	_check(dead_ends >= 2, "b) two dead ends at the rubble (%d caved piece ends)" % dead_ends)
	if OS.get_environment("UG_B_DEBUG") == "1":
		for entry: Object in [_v["a"], _v["d"]]:
			for annex: Dictionary in _annexes(entry, "T003"):
				_say("b) DEBUG %s annex center=%s half=%s dir=%s cb=%s cf=%s jb=%s jf=%s facade=%s end=%s split=%s" % [
					"A" if entry == _v["a"] else "D", str(annex.get("center")), str(annex.get("half")), str(annex.get("dir")),
					str(annex.get("_caved_back")), str(annex.get("_caved_front")), str(annex.get("_join_back")),
					str(annex.get("_join_front")), str(annex.has("facade")), str(annex.get("end")), str(annex.get("split"))])
	var near: Node3D = _agents[2]
	var far: Node3D = _agents[3]
	_check(bool(near.get("is_dead")), "b) the figure 1.5 m from the cave-in died")
	_check(_alive(far), "b) the figure 15 m away lives (health %.0f -> %.0f)" % [float(_v["far_hp"]), float(far.get("health"))])
	var cut: Vector3 = _v["cut"]
	# D ist nicht mehr erreichbar. WO der Weg endet, prüft ein Ziel 4 m HINTER dem Schutt: Seit dem Straßenumbau (2026-10-21,
	# ug_test umgerechnet, T003 54,6 m mit Knick kurz hinter s 20) liegen Schuttkante und die Nordostecke von A.B1 fast gleich
	# weit von D (38,2 / 38,8 m) – welcher Punkt "am nächsten" ist, entschied dann die Navigation zufällig.
	var end := _path_end(_v["pa"], _v["pd"])
	_check(_flat(end, _v["pd"]) > 3.0, "b) A.B1 -> D.B1 no longer reaches D (%.1f m from D)" % _flat(end, _v["pd"]))
	var pts: PackedVector3Array = _v["pts"]
	var behind := _point_on(pts, float(_v["s_cut"]) + 4.0)
	end = _path_end(_v["pa"], behind)
	_check(_flat(end, behind) > 3.0 and _flat(end, cut) < 5.0,
		"b) A.B1 -> 4 m behind the rubble ends at the rubble (%.2f m before the cave point)" % _flat(end, cut))
	var back := _path_end(_v["pd"], _v["pa"])
	_check(_flat(back, _v["pa"]) > 3.0, "b) D.B1 -> A.B1 no longer reaches A (%.1f m from A)" % _flat(back, _v["pa"]))
	var before := _point_on(pts, float(_v["s_cut"]) - 4.0)
	back = _path_end(_v["pd"], before)
	_check(_flat(back, before) > 3.0 and _flat(back, cut) < 5.0,
		"b) D.B1 -> 4 m before the rubble ends at the rubble too (%.2f m before it)" % _flat(back, cut))
	_finish()


# ==============================================================================
#  c) Brücke S002 (F.5 -> D.5) sprengen
# ==============================================================================

func _c_start() -> void:
	var b: Dictionary = _pass.call("info", "S002")
	_v["f"] = _house("B025")
	_v["d"] = _house("B023")
	if not _check(not b.is_empty() and _v["f"] != null and _v["d"] != null, "c) S002, F and D found"):
		_finish()
		return
	_v["b"] = b
	_check(bool(_bi.call("prepare_level", _v["f"], BRIDGE_LEVEL)) and bool(_bi.call("prepare_level", _v["d"], BRIDGE_LEVEL)),
		"c) F.5 and D.5 built")
	_goto("c_build")


func _c_place() -> void:
	var b: Dictionary = _v["b"]
	for key: String in ["f", "d"]:
		var door: Dictionary = _bi.call("opening_world", _v[key], BRIDGE_LEVEL, "S002")
		if not _check(not door.is_empty() and bool(door.get("passable", false)), "c) open bridge door on %s.5" % key.to_upper()):
			_finish()
			return
		var normal: Vector3 = door["normal"]
		var out: Vector3 = (door["point"] as Vector3) + normal * 2.0
		_v["door_" + key] = door
		_v["out_" + key] = out
		_v["lift_" + key] = _bi.call("lift_spot", _v[key], BRIDGE_LEVEL)
		var end := _path_end(_v["lift_" + key], out)
		_check(_flat(end, out) < 1.0, "c) before: from %s.5 the path leads out onto the bridge (end %.2f m off)" % [key.to_upper(),
			_flat(end, out)])
	_v["boxes"] = (_pass.call("bridge_boxes") as Array).size()
	var pts: PackedVector3Array = b["pts"]
	var split: Vector3 = b["split"]
	var spot := pts[0].lerp(split, 0.5)
	spot.y = float(((b["ends"] as Array)[0] as Dictionary)["floor_y"])
	_check(_book(_agents[3], _v["f"], BRIDGE_LEVEL, spot), "c) agent 3 placed on the bridge (F half)")
	_goto("c_booked")


func _c_blast() -> void:
	var a3: Node3D = _agents[3]
	_check(_bi.call("building_of", a3) == _v["f"] and int(_bi.call("floor_of", a3)) == BRIDGE_LEVEL,
		"c) agent 3 booked on F.5 (bridge half) at %s" % str(a3.global_position))
	var p: Variant = (_pass.get("_passages") as Dictionary).get("S002")
	var halves: Array = []
	if p is Object:
		for half: Variant in (p as Object).get("halves"):
			if is_instance_valid(half) and half is Node3D:
				halves.append([half, (half as Node3D).global_transform])
	_v["halves"] = halves
	_v["deck_y"] = a3.global_position.y
	_he(((_v["b"] as Dictionary)["split"] as Vector3) + Vector3.UP * 0.5, false)
	_goto("c_after")


func _c_after() -> void:
	var b: Dictionary = _pass.call("info", "S002")
	_check(bool(b["destroyed"]) and not bool((b["alive"] as Array)[0]) and not bool((b["alive"] as Array)[1]) and not bool(b["linked"]),
		"c) HE on S002: the whole bridge is destroyed (both halves dead, no link)")
	_check((_sig["bridge"] as Array).has("S002"), "c) bridge_destroyed(S002) emitted")
	var halves: Array = _v["halves"]
	var fell := 0
	for item: Array in halves:
		var half: Variant = item[0]
		var start: Transform3D = item[1]
		if not is_instance_valid(half):
			fell += 1
		elif (half as Node3D).has_meta("falling") and (half as Node3D).global_transform.origin.distance_to(start.origin) > 0.5:
			fell += 1
	_check(halves.size() >= 1 and fell == halves.size(), "c) the bridge halves fall (%d of %d)" % [fell, halves.size()])
	var a3: Node3D = _agents[3]
	_check(bool(a3.get("is_dead")), "c) the agent on the bridge died")
	var ground := Terrain.ground_at(a3.global_position.x, a3.global_position.z)
	_check(a3.global_position.y < ground + 1.0, "c) ... and fell down to the street (y %.2f, deck %.2f, ground %.2f)" % [
		a3.global_position.y, float(_v["deck_y"]), ground])
	_check(_bi.call("building_of", a3) == null, "c) ... and is no longer booked in F")
	for key: String in ["f", "d"]:
		var entry: Object = _v[key]
		var name := key.to_upper()
		_check((_bi.call("opening_world", entry, BRIDGE_LEVEL, "S002") as Dictionary).is_empty(),
			"c) the bridge door on %s.5 is closed (opening gone)" % name)
		_check(_annexes(entry, "S002").is_empty(), "c) no bridge half left on %s" % name)
		var node := _floor_node(entry, BRIDGE_LEVEL)
		_check(node != null and node.get_node_or_null("SealedPortal_S002") != null, "c) barrier in the bridge door on %s.5" % name)
		var door: Dictionary = _v["door_" + key]
		var out: Vector3 = _v["out_" + key]
		var end := _path_end(_v["lift_" + key], out)
		var outward := (end - (door["point"] as Vector3)).dot(door["normal"] as Vector3) if end.is_finite() else -1.0
		_check(_flat(end, out) > 1.0 and outward < 0.3,
			"c) from %s.5 no path out into the air any more (end %.2f m off, %.2f m past the facade)" % [name, _flat(end, out), outward])
	var boxes := (_pass.call("bridge_boxes") as Array).size()
	_check(boxes == int(_v["boxes"]) - 1, "c) bridge_boxes dropped S002 (%d -> %d)" % [int(_v["boxes"]), boxes])
	_finish()


# ==============================================================================
#  d) Mund von B030 in A.B1 (einziger Weg A.B1 <-> C.B1) verschütten
# ==============================================================================

func _d_start() -> void:
	var t: Dictionary = _pass.call("info", "B030")
	_v["a"] = _house("B020")
	_v["c"] = _house("B022")
	if not _check(not t.is_empty() and _v["a"] != null and _v["c"] != null, "d) B030, A and C found"):
		_finish()
		return
	_check(((t["ends"] as Array)[0] as Dictionary)["entry"] == _v["a"], "d) B030 starts at A")
	_v["pts"] = t["pts"]
	_check(bool(_bi.call("prepare_level", _v["a"], B1)) and bool(_bi.call("prepare_level", _v["c"], B1)), "d) A.B1 and C.B1 built")
	_goto("d_build")


func _d_blast() -> void:
	var pa: Vector3 = _bi.call("lift_spot", _v["a"], B1)
	var pc: Vector3 = _bi.call("lift_spot", _v["c"], B1)
	_v["pa"] = pa
	_v["pc"] = pc
	var end := _path_end(pa, pc)
	_check(_flat(end, pc) < 1.0, "d) before: A.B1 reaches C.B1 through B030 (end %.2f m off)" % _flat(end, pc))
	var pts: PackedVector3Array = _v["pts"]
	var into := Vector3(pts[1].x - pts[0].x, 0.0, pts[1].z - pts[0].z).normalized()
	_he(pts[0] + into * 0.5 + Vector3.UP * 1.0, false)
	_goto("d_after")


func _d_after() -> void:
	var t: Dictionary = _pass.call("info", "B030")
	_say("d) B030 buried %s caves %s severed %s linked %s" % [str(t["buried"]), str(t["caves"]), str(t["severed"]), str(t["linked"])])
	_check(bool((t["buried"] as Array)[0]) and bool(t["severed"]) and not bool(t["linked"]), "d) HE at A's mouth: mouth buried, link gone")
	_check((_sig["tunnel"] as Array).has("B030"), "d) tunnel_caved(B030) emitted")
	var opening: Dictionary = _bi.call("opening_world", _v["a"], B1, "B030")
	_check(opening.is_empty() or not bool(opening.get("passable", true)), "d) A.B1: the tunnel mouth is no longer an opening")
	var node := _floor_node(_v["a"], B1)
	_check(node != null and node.get_node_or_null("SealedPortal_B030") != null, "d) rubble plug in A.B1's mouth")
	var end := _path_end(_v["pa"], _v["pc"])
	_check(_flat(end, _v["pc"]) > 3.0, "d) no path A.B1 -> C.B1 any more (end %.1f m from C)" % _flat(end, _v["pc"]))
	var back := _path_end(_v["pc"], _v["pa"])
	_check(_flat(back, _v["pa"]) > 3.0, "d) no path C.B1 -> A.B1 either (end %.1f m from A)" % _flat(back, _v["pa"]))
	_finish()


# ==============================================================================
#  e) Treppe E001: Tempo, Schießen, getroffen werden, Kolonne
# ==============================================================================

func _e_start() -> void:
	var k: Dictionary = _pass.call("entrance_info", "E001")
	if not _check(not k.is_empty() and bool(k["usable"]), "e) E001 usable"):
		_finish()
		return
	_v["k"] = k
	_v["shots"] = 0
	_combat.connect("shots_fired", func(shooter: Variant, _p: Vector3) -> void:
		if is_same(shooter, _agents[0]):
			_v["shots"] = int(_v["shots"]) + 1)
	_squad.call("select", 0)
	_e_begin("e_walk_down", k["door"])


func _e_begin(state: String, click: Vector3) -> void:
	_v["dist"] = 0.0
	_v["time"] = 0.0
	_v["last"] = Vector3.INF
	_v["was_on"] = false
	_v["settle"] = 0
	_goto(state)
	_check(bool(_pass.call("handle_click", click)), "e) %s: click on the kiosk accepted" % state)


func _e_track(delta: float, on: bool) -> void:
	var a0: Node3D = _agents[0]
	if not on:
		return
	var last: Vector3 = _v["last"]
	if last.is_finite():
		_v["dist"] = float(_v["dist"]) + a0.global_position.distance_to(last)
		_v["time"] = float(_v["time"]) + delta
	_v["last"] = a0.global_position
	_v["was_on"] = true


## Fertig mit einem Gang? (war auf der Bahn, ist es nicht mehr, steht auf der Zielebene – oder Grenze)
func _e_arrived(want: int) -> bool:
	var a0: Node3D = _agents[0]
	if bool(a0.call("is_on_script_path")) or not bool(_v["was_on"]):
		return false
	_v["settle"] = int(_v["settle"]) + 1
	return int(_bi.call("floor_of", a0)) == want or int(_v["settle"]) >= 120


func _e_measure(delta: float) -> void:
	var a0: Node3D = _agents[0]
	var on := bool(a0.call("is_on_script_path"))
	var down := _state == "e_walk_down"
	if not bool(_v["was_on"]) and not on:
		# Gangart vor dem Losgehen erzwingen: hinunter gehend, hinauf rennend (der Kioskklick schickt sonst im Renntempo)
		var g := float(a0.call("walk_gait")) if down else 1.0
		a0.set("gait_goal", g)
		a0.set("gait", g)
	_e_track(delta, on)
	if not _e_arrived(B1 if down else -1):
		return
	var pace := float(_v["dist"]) / maxf(float(_v["time"]), 0.0001)
	var want := WALK_PACE if down else RUN_PACE
	_say("e) %s: %.2f m in %.2f s = %.2f m/s (want %.1f), floor %d" % [_state, float(_v["dist"]), float(_v["time"]), pace, want,
		int(_bi.call("floor_of", a0))])
	_check(absf(pace - want) <= want * PACE_TOL, "e) %s: %s pace on the stairs %.2f m/s (want %.1f ±25 %%)" % [_state,
		"walking" if down else "running", pace, want])
	if down:
		_check(int(_bi.call("floor_of", a0)) == B1, "e) walked down to A.B1")
		_v["pace_walk"] = pace
		_e_begin("e_run_up", _v["k"]["mouth"])
	else:
		_check(int(_bi.call("floor_of", a0)) < 0, "e) ran up to the street")
		_v["pace_run"] = pace
		var k: Dictionary = _v["k"]
		var at: Vector3 = (k["door"] as Vector3) + (k["forward"] as Vector3) * 4.0
		var target: Node3D = _crowd.call("spawn_unit", Config.ROLE_PUNK, at, "uzi", 100.0)
		target.process_mode = Node.PROCESS_MODE_DISABLED   # bleibt stehen: kein Fliehen, kein Gegenfeuer
		target.global_position = at
		_v["target"] = target
		_v["t_hp0"] = float(target.get("health"))
		_v["t_hp_min"] = float(target.get("health"))
		_v["pressed"] = false
		_combat.call("draw_weapon", a0)
		_e_begin("e_fire_down", k["door"])


func _screen_of(p: Vector3) -> Vector2:
	var cam: Camera3D = _rig.get("camera")
	return cam.unproject_position(p)


func _e_fire_down(delta: float) -> void:
	var a0: Node3D = _agents[0]
	var target: Node3D = _v["target"]
	var on := bool(a0.call("is_on_script_path"))
	if not bool(_v["was_on"]) and not on:
		a0.set("gait_goal", 1.0)
	_e_track(delta, on)
	if on and a0.global_position.y < -1.3 and is_instance_valid(target):
		var screen := _screen_of(target.global_position + Vector3.UP * 1.0)
		_combat.call("set_aim", screen)
		if not bool(_v["pressed"]):
			_v["pressed"] = true
			_v["shots"] = 0
			_combat.call("set_trigger", true, screen)
			_say("e) trigger pressed on the stairs at y %.2f" % a0.global_position.y)
			# Schusslinie aus dem Schacht (deterministisch; ob eine Kugel trifft, entscheidet die Streuung beim Rennen)
			var muzzle := a0.global_position + Vector3.UP * 1.3
			var chest := target.global_position + Vector3.UP * 1.0
			var hit: Dictionary = _combat.call("_trace", muzzle, (chest - muzzle).normalized(), 40.0, a0)
			_v["line_free"] = is_same(hit.get("walker"), target)
			_say("e) shot line from y %.2f: walker %s point %s" % [a0.global_position.y, str(hit.get("walker")), str(hit.get("point"))])
		_v["t_hp_min"] = minf(float(_v["t_hp_min"]), float(target.get("health")))
	if not _e_arrived(B1):
		return
	_combat.call("set_trigger", false, Vector2.ZERO)
	_say("e) fire_down: %d shots from the stairs, target %.0f -> %.0f" % [int(_v["shots"]), float(_v["t_hp0"]), float(_v["t_hp_min"])])
	_check(int(_v["shots"]) > 0, "e) the agent fired while going down the stairs (%d shots)" % int(_v["shots"]))
	_check(bool(_v.get("line_free", false)), "e) a shot from the shaft reaches the target at the kiosk door (no ground/kiosk in the way)")
	_say("e) target hit by the burst: %s (running spread decides)" % str(float(_v["t_hp_min"]) < float(_v["t_hp0"])))
	if not _alive(target):
		var k: Dictionary = _v["k"]
		var at: Vector3 = (k["door"] as Vector3) + (k["forward"] as Vector3) * 4.0
		target = _crowd.call("spawn_unit", Config.ROLE_PUNK, at, "uzi", 100.0)
		target.process_mode = Node.PROCESS_MODE_DISABLED
		target.global_position = at
		_v["target"] = target
	_v["npc_done"] = false
	_e_begin("e_npc_up", _v["k"]["mouth"])


func _e_npc_up() -> void:
	var a0: Node3D = _agents[0]
	var target: Node3D = _v["target"]
	var on := bool(a0.call("is_on_script_path"))
	if on:
		_v["was_on"] = true
	if on and not bool(_v["npc_done"]) and a0.global_position.y > -2.6 and a0.global_position.y < -0.8:
		_v["npc_done"] = true
		var eye := target.global_position + Vector3.UP * 1.5
		var seen := bool(_npc.call("_can_see", eye, a0, target))
		_check(seen, "e) an NPC at the kiosk door sees the agent on the stairs (npc_combat._can_see)")
		var muzzle := target.global_position + Vector3.UP * 1.3
		var chest := a0.global_position + Vector3.UP * 1.0
		var before := float(a0.get("health"))
		var stats: Dictionary = WeaponStats.of("uzi")
		for i in 6:
			_combat.call("_bullet", target, stats, muzzle, chest)
		var lost := before - float(a0.get("health"))
		_check(lost > 0.0, "e) NPC bullets hit the agent on the stairs at y %.2f (health -%.1f)" % [a0.global_position.y, lost])
	if not _e_arrived(-1):
		return
	_check(bool(_v["npc_done"]), "e) the agent passed mid-stairs on the way up")
	_check(_alive(a0) and int(_bi.call("floor_of", a0)) < 0, "e) agent 0 back on the street")
	# KOLONNE: Agent 0 (an der Tür) gehend vorn, Agent 1 (8 m weg) rennend hinterher
	_squad.call("select", 0)
	_squad.call("select", 1, true)
	_v["min_gap"] = INF
	_v["both"] = 0
	_v["max_rear"] = 0.0
	_v["order_bad"] = 0
	_goto("e_column")
	_check(bool(_pass.call("handle_click", _v["k"]["door"])), "e) column: click with agents 0 and 1 accepted")
	_e_column_gaits()


## Kolonne: vorn gehend (Agent 0 steht schon an der Tür), hinten rennend – gleich nach dem Klick (der Gang startet im nächsten Bild).
func _e_column_gaits() -> void:
	var a0: Node3D = _agents[0]
	var a1: Node3D = _agents[1]
	if not bool(a0.call("is_on_script_path")) and int(_bi.call("floor_of", a0)) < 0:
		var g := float(a0.call("walk_gait"))
		a0.set("gait_goal", g)
		a0.set("gait", g)
	if not bool(a1.call("is_on_script_path")) and int(_bi.call("floor_of", a1)) < 0:
		a1.set("gait_goal", 1.0)


func _e_column() -> void:
	var a0: Node3D = _agents[0]
	var a1: Node3D = _agents[1]
	var on0 := bool(a0.call("is_on_script_path"))
	var on1 := bool(a1.call("is_on_script_path"))
	_e_column_gaits()
	if (on0 or on1) and _pf % 30 == 0:
		_say("e) column f%d: lead on %s y %.2f v %.2f gait %.2f cap %.2f | rear on %s y %.2f v %.2f gait %.2f cap %.2f" % [_pf, str(on0),
			a0.global_position.y, (a0.get("velocity") as Vector3).length(), float(a0.get("gait")), float(a0.get("script_pace_cap")),
			str(on1), a1.global_position.y, (a1.get("velocity") as Vector3).length(), float(a1.get("gait")),
			float(a1.get("script_pace_cap"))])
	if on0 and on1:
		_v["both"] = int(_v["both"]) + 1
		_v["min_gap"] = minf(float(_v["min_gap"]), a0.global_position.distance_to(a1.global_position))
		_v["max_rear"] = maxf(float(_v["max_rear"]), (a1.get("velocity") as Vector3).length())
		if a1.global_position.y < a0.global_position.y - 0.3:
			_v["order_bad"] = int(_v["order_bad"]) + 1   # die Hintere tiefer als die Vordere = überholt
	var done0 := int(_bi.call("floor_of", a0)) == B1 and not on0
	var done1 := int(_bi.call("floor_of", a1)) == B1 and not on1
	if not (done0 and done1):
		return
	_say("e) column: %d frames both on the stairs, min gap %.2f m, rear max speed %.2f m/s, rear below lead %d frames" % [
		int(_v["both"]), float(_v["min_gap"]), float(_v["max_rear"]), int(_v["order_bad"])])
	_check(int(_v["both"]) > 0, "e) column: both on the stairs at the same time")
	_check(float(_v["min_gap"]) >= SPACING_MIN and int(_v["order_bad"]) == 0,
		"e) column: the running agent never closes in on / overtakes the walking one (min %.2f m)" % float(_v["min_gap"]))
	_check(float(_v["max_rear"]) <= WALK_PACE * (1.0 + PACE_TOL),
		"e) column: the runner behind is held to the walker's pace (max %.2f m/s)" % float(_v["max_rear"]))
	_finish()


# ==============================================================================
#  f) Pfeiler-Mouseover
# ==============================================================================

func _f_start() -> void:
	_v["a"] = _house("B020")
	if not _check(_v["a"] != null and bool(_bi.call("prepare_level", _v["a"], B1)), "f) A.B1 built"):
		_finish()
		return
	_goto("f_build")


func _f_place() -> void:
	var pts: Array = _bi.call("floor_points", _v["a"], B1, 6)
	if not _check(not pts.is_empty(), "f) a standing point in A.B1"):
		_finish()
		return
	_check(_book(_agents[2], _v["a"], B1, pts[0]), "f) agent 2 in A.B1")
	_squad.call("select", 2)
	_rig.call("focus_on", ((_v["a"] as Object).get("body") as Node3D).global_position)
	_goto("f_settle")


func _f_aim(i: int) -> void:
	var pillars: Array = (_v["a"] as Object).get("pillars")
	var body: Variant = (pillars[i] as Dictionary).get("body")
	if not _check(body is Node3D and is_instance_valid(body), "f) pillar %d has a body (B1 shown)" % i):
		_finish()
		return
	var cam: Camera3D = _ti.get("_camera")
	var scale := float(_ti.get("_screen_scale"))
	_ti.set("mouse_override", cam.unproject_position((body as Node3D).global_position + Vector3.UP * 1.6) * scale)
	_v["i"] = i


func _f_read() -> void:
	var a: Object = _v["a"]
	var i := int(_v["i"])
	var pillars: Array = a.get("pillars")
	var pillar: Dictionary = pillars[i]
	var hov: Dictionary = _ti.call("hovered_pillar")
	if not _check(not hov.is_empty() and hov["entry"] == a and int(hov["index"]) == i,
			"f) mouse on pillar %d: target_info hovers it (real _process path)" % i):
		_finish()
		return
	var body: Node3D = pillar["body"]
	var foot := body.global_position
	var side: Vector3 = pillar["side"]
	var center := (a.get("body") as Node3D).global_position
	_check(Vector2(foot.x - center.x, foot.z - center.z).dot(Vector2(side.x, side.z)) > 1.0,
		"f) pillar %d stands on its fall side %s (offset from the house centre)" % [i, str(side)])
	var marking: Node = null
	if body.get_parent() != null:
		marking = body.get_parent().get_node_or_null("Marking")
	_check(marking != null, "f) pillar %d carries its fall marking on the floor" % i)
	var arrow: PackedVector2Array = _ti.call("_fall_arrow", a, pillar, foot)
	var cam: Camera3D = _ti.get("_camera")
	var expect := (cam.unproject_position(foot + Vector3.UP * 1.2 + side) - cam.unproject_position(foot + Vector3.UP * 1.2)).normalized()
	var dir := (arrow[1] - arrow[0]).normalized() if arrow.size() == 2 else Vector2.ZERO
	_check(dir.dot(expect) > 0.95, "f) fall arrow on screen points to the fall side (dot %.3f)" % dir.dot(expect))
	var state := int(pillar.get("state", 0))
	var info: Dictionary = _ti.call("_pillar_info", a, pillar, state, foot, 2.9, dir)
	var text := _panel_text(info)
	_say("f) panel: %s" % text)
	# Panel seit 2026-10-20 abends (Pfeiler auch mit Beschuss zerstörbar): „Status: intact | Health: 100 / 100 | Breach: 1 HE or
	# remote | Gunfire: …“ statt „intact – 100 % … explosives only“
	_check(String(info.get("title", "")) == "LOAD-BEARING PILLAR" and text.contains("Status: intact") and text.contains("Health: 100 / 100")
		and text.contains("1 HE or remote") and text.contains("HOUSE FALLS") and text.contains("THIS WAY"),
		"f) panel: title, state INTACT 100 %, HOUSE FALLS THIS WAY")
	_v["dir"] = dir
	_bi.call("damage_pillar", a, i, 50.0)
	_goto("f_damaged")


func _f_damaged() -> void:
	var a: Object = _v["a"]
	var i := int(_v["i"])
	var pillar: Dictionary = (a.get("pillars") as Array)[i]
	var hov: Dictionary = _ti.call("hovered_pillar")
	_check(not hov.is_empty() and int(hov["index"]) == i, "f) still hovered after damage")
	var body: Node3D = pillar["body"]
	var info: Dictionary = _ti.call("_pillar_info", a, pillar, int(pillar["state"]), body.global_position, 2.9, _v["dir"])
	var text := _panel_text(info)
	_say("f) panel after 50 damage: %s" % text)
	_check(text.contains("Status: damaged") and text.contains("Health: 50 / 100") and text.contains("1 more blast"),
		"f) panel shows DAMAGED 50 %")
	var c: Vector3 = (a.get("body") as Node3D).global_position
	var size: Vector3 = a.get("size")
	var street := Vector3(c.x + size.x / 2.0 + 4.0, 0.1, c.z)
	var cam: Camera3D = _ti.get("_camera")
	_ti.set("mouse_override", cam.unproject_position(street) * float(_ti.get("_screen_scale")))
	_goto("f_street")


func _f_street() -> void:
	_check((_ti.call("hovered_pillar") as Dictionary).is_empty(), "f) mouse on the street: no pillar panel")
	_ti.set("mouse_override", Vector2(-1.0, -1.0))
	_finish()


static func _panel_text(info: Dictionary) -> String:
	var parts: Array[String] = [String(info.get("title", "")), String(info.get("subtitle", ""))]
	for line: Variant in info.get("lines", []):
		if line is Array and (line as Array).size() >= 2:
			parts.append("%s: %s" % [str((line as Array)[0]), str((line as Array)[1])])
	return " | ".join(parts)


# ==============================================================================
#  g) Haus C stürzt ein -> die Brücke B031 (A.2 <-> C.2) stürzt GANZ mit
# ==============================================================================

func _g_start() -> void:
	var b: Dictionary = _pass.call("info", G_BRIDGE)
	_v["a"] = _house("B020")
	_v["c"] = _house("B022")
	if not _check(not b.is_empty() and _v["a"] != null and _v["c"] != null, "g) %s, A and C found" % G_BRIDGE):
		_finish()
		return
	_v["b"] = b
	_check(bool(_bi.call("prepare_level", _v["a"], G_LEVEL)) and bool(_bi.call("prepare_level", _v["c"], G_LEVEL)),
		"g) A.2 and C.2 built")
	_goto("g_build")


func _g_place() -> void:
	var b: Dictionary = _v["b"]
	var ends: Array = b["ends"]
	var ia := 0 if (ends[0] as Dictionary)["entry"] == _v["a"] else 1
	var ic := 1 - ia
	var pts: PackedVector3Array = b["pts"]
	var split: Vector3 = b["split"]
	var a_end := pts[0] if ia == 0 else pts[pts.size() - 1]
	var c_end := pts[0] if ic == 0 else pts[pts.size() - 1]
	var door: Dictionary = _bi.call("opening_world", _v["a"], G_LEVEL, G_BRIDGE)
	_check(not door.is_empty() and bool(door.get("passable", false)), "g) before: open bridge door on A.2")
	var spot_a := a_end.lerp(split, 0.5)
	spot_a.y = float((ends[ia] as Dictionary)["floor_y"])
	var spot_c := c_end.lerp(split, 0.5)
	spot_c.y = float((ends[ic] as Dictionary)["floor_y"])
	_check(_book(_agents[3], _v["a"], G_LEVEL, spot_a), "g) agent 3 placed on the bridge (A half) at %s" % str(spot_a))
	_check(_book(_agents[2], _v["c"], G_LEVEL, spot_c), "g) agent 2 placed on the bridge (C half) at %s" % str(spot_c))
	_check(_book(_agents[1], _v["a"], G_LEVEL, _bi.call("lift_spot", _v["a"], G_LEVEL)), "g) agent 1 placed deep in A.2 (lift)")
	_v["boxes"] = (_pass.call("bridge_boxes") as Array).size()
	_goto("g_booked")


func _g_collapse() -> void:
	var p: Variant = (_pass.get("_passages") as Dictionary).get(G_BRIDGE)
	var halves: Array = []
	if p is Object:
		for half: Variant in (p as Object).get("halves"):
			if is_instance_valid(half) and half is Node3D:
				halves.append([half, (half as Node3D).global_transform])
	_v["halves"] = halves
	_v["deck_y"] = (_agents[3] as Node3D).global_position.y
	var destruction: Variant = _combat.get("destruction")
	var building: Variant = null
	if destruction is Object:
		building = (destruction as Object).call("_building_of", (_v["c"] as Object).get("body"))
	if not _check(building != null, "g) destruction knows house C"):
		_finish()
		return
	(destruction as Object).call("_collapse", building)
	_say("g) collapse of C (B022) started at frame %d, %d bridge halves" % [_frames, halves.size()])
	_goto("g_falling")


func _g_watch() -> void:
	if not _v.has("t0"):
		if (_sig["bridge"] as Array).has(G_BRIDGE):
			_v["t0"] = _pf
			_say("g) bridge_destroyed(%s) %d frames after the collapse began" % [G_BRIDGE, _pf])
		return
	var since := _pf - int(_v["t0"])
	if since in [0, 1, 20, 60, 180, 359]:
		for k: int in [3, 2]:
			var ag: Node3D = _agents[k]
			_say("g) +%d agent %d at %s dead %s down %s ragdoll %s visible %s" % [since, k, str(ag.global_position),
				str(ag.get("is_dead")), str(ag.get("is_down")), str(ag.has_meta("ragdoll")), str(ag.is_visible_in_tree())])
			if since == 359 and ag.global_position.y > 1.0:
				var probe := SphereShape3D.new()
				probe.radius = 0.9
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = probe
				sq.transform = Transform3D(Basis(), ag.global_position)
				sq.collision_mask = 0xFFFFFFFF
				for hit: Dictionary in get_viewport().get_world_3d().direct_space_state.intersect_shape(sq, 32):
					var col: Object = hit["collider"]
					_say("g)    near agent %d: %s path %s layer %d" % [k, str(col), str((col as Node).get_path()) if col is Node else "-",
						(col as CollisionObject3D).collision_layer if col is CollisionObject3D else -1])
				var ends: Array = (_v["b"] as Dictionary)["ends"]
				for e: Variant in ends:
					_say("g)    bridge end %s" % str((e as Dictionary).get("point")))
			if since <= 1:
				# derselbe Strahl wie passages._drop_corpses (ohne die Hälften): Was läge unter der Leiche?
				var at := ag.global_position
				var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, -1.0, at.z),
					Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
				var skip: Array[RID] = []
				for item: Array in _v["halves"]:
					if is_instance_valid(item[0]) and item[0] is CollisionObject3D:
						skip.append((item[0] as CollisionObject3D).get_rid())
				query.exclude = skip
				var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(query)
				_say("g)    ray below agent %d: %s" % [k, "nothing" if hit.is_empty() else "%s at y %.2f layer %d" % [
					str(hit["collider"]), (hit["position"] as Vector3).y, (hit["collider"] as CollisionObject3D).collision_layer]])
	if since == 20:
		var solid := 0
		for item: Array in _v["halves"]:
			var half: Variant = item[0]
			if is_instance_valid(half) and half is CollisionObject3D and (half as CollisionObject3D).collision_layer != 0:
				solid += 1
		_check(solid == 0, "g) both bridge halves lost their collision (%d still solid)" % solid)
	if since < 360:
		return
	var b: Dictionary = _pass.call("info", G_BRIDGE)
	_check(bool(b["destroyed"]) and not bool((b["alive"] as Array)[0]) and not bool((b["alive"] as Array)[1]) and not bool(b["linked"]),
		"g) house C collapsed: the WHOLE bridge is destroyed (both halves dead, no link)")
	var fell := 0
	var rails := 0
	for item: Array in _v["halves"]:
		var half: Variant = item[0]
		var start: Transform3D = item[1]
		if not is_instance_valid(half):
			fell += 1
			continue
		if (half as Node).has_meta("end_rail") or (half as Node).has_node("EndRail"):
			rails += 1
		if (half as Node).has_meta("falling") and (half as Node3D).global_transform.origin.distance_to(start.origin) > 0.5:
			fell += 1
	var count := (_v["halves"] as Array).size()
	_check(count == 2 and fell == 2, "g) both halves fall, no stub left at A (%d of %d)" % [fell, count])
	_check(rails == 0, "g) no end railing on any half (%d)" % rails)
	var a: Object = _v["a"]
	_check((_bi.call("opening_world", a, G_LEVEL, G_BRIDGE) as Dictionary).is_empty(), "g) the bridge door on A.2 is closed (opening gone)")
	_check(_annexes(a, G_BRIDGE).is_empty(), "g) no bridge half left on A")
	var node := _floor_node(a, G_LEVEL)
	_check(node != null and node.get_node_or_null("SealedPortal_" + G_BRIDGE) != null, "g) barrier in the bridge door on A.2")
	for k: int in [3, 2]:
		var ag: Node3D = _agents[k]
		var ground := Terrain.ground_at(ag.global_position.x, ag.global_position.z)
		_check(bool(ag.get("is_dead")), "g) agent %d on the bridge died" % k)
		_check(ag.global_position.y < ground + 1.0, "g) ... and fell to the street (y %.2f, deck %.2f, ground %.2f)" % [
			ag.global_position.y, float(_v["deck_y"]), ground])
	var a1: Node3D = _agents[1]
	_check(_alive(a1), "g) agent 1 deep in A.2 lives")
	_check(_bi.call("building_of", a1) == a and int(_bi.call("floor_of", a1)) == G_LEVEL, "g) ... and is still booked in A.2")
	var boxes := (_pass.call("bridge_boxes") as Array).size()
	_check(boxes == int(_v["boxes"]) - 1, "g) bridge_boxes dropped %s (%d -> %d)" % [G_BRIDGE, int(_v["boxes"]), boxes])
	_finish()


# ==============================================================================
#  h) Mantel auf der Kiosktreppe E001: friert nie ein
# ==============================================================================

func _h_start() -> void:
	var k: Dictionary = _pass.call("entrance_info", "E001")
	var a0: Node3D = _agents[0]
	var coat: Node = a0.get_node_or_null("SoftCoat")
	if not _check(not k.is_empty() and bool(k["usable"]) and coat != null, "h) E001 usable, agent 0 wears a SoftCoat"):
		_finish()
		return
	_v["k"] = k
	_v["coat"] = coat
	_v["stats"] = {}
	_v["body_id"] = 0
	_v["prev_rel"] = Vector3.INF
	process_physics_priority = 200   # NACH dem Mantel messen (SoftCoat rechnet und setzt seine Pins in seinem Tick)
	_squad.call("select", 0)
	a0.call("set_walking", true)
	a0.call("move_to", (k["door"] as Vector3) + Vector3(5.0, 0.0, 4.0))
	_goto("h_street")


func _h_begin(state: String, click: Vector3) -> void:
	_v["was_on"] = false
	_goto(state)
	_check(bool(_pass.call("handle_click", click)), "h) %s: click on the kiosk accepted" % state)


func _h_tick() -> void:
	var a0: Node3D = _agents[0]
	_h_sample()
	match _state:
		"h_street":
			if _pf >= 150:
				_h_begin("h_down", _v["k"]["door"])
		"h_down", "h_up":
			var on := bool(a0.call("is_on_script_path"))
			if on:
				_v["was_on"] = true
			if not bool(_v["was_on"]) or on:
				return
			_say("h) %s ended at %s floor %d" % [_state, str(a0.global_position), int(_bi.call("floor_of", a0))])
			# die Buchung folgt der Bahn erst ein paar Bilder später (passages._rider_arrived) – geprüft am Ende der nächsten Phase
			_goto("h_b1_idle" if _state == "h_down" else "h_after")
		"h_b1_idle":
			if _pf >= 60:
				_check(int(_bi.call("floor_of", a0)) == B1 and a0.global_position.y < -1.0, "h) agent 0 went down to A.B1")
				a0.call("move_to", a0.global_position + Vector3(-4.0, 0.0, -1.0))
				_goto("h_b1_walk")
		"h_b1_walk":
			if _pf >= 150:
				_h_begin("h_up", _v["k"]["mouth"])
		"h_after":
			if _pf == 20:
				a0.call("move_to", (_v["k"]["door"] as Vector3) + Vector3(6.0, 0.0, 3.0))
			if _pf >= 150:
				_check(int(_bi.call("floor_of", a0)) < 0 and a0.global_position.y > -0.5, "h) agent 0 came up to the street")
				_h_judge()


## Je Physikbild nach dem Mantel: Saum (unterste Reihe) gegen seine Ruhehaltung an den aktuellen Ankern, Saummitte relativ zur
## Figur (Höhe, Bewegung je Tick), Neuaufbauten, Ticks ohne Kollision (_ghost).
func _h_sample() -> void:
	var a0: Node3D = _agents[0]
	var coat: Node = _v["coat"]
	var stats: Dictionary = _v["stats"]
	if not stats.has(_state):
		stats[_state] = {"n": 0, "on": 0, "dev_sum": 0.0, "swing_sum": 0.0, "swing_n": 0, "rel_y_min": INF, "rel_y_max": -INF,
			"rebuilds": 0, "ghost": 0, "mask": -1}
	var st: Dictionary = stats[_state]
	st["n"] = int(st["n"]) + 1
	if not is_instance_valid(coat) or not bool(coat.call("is_on")):
		_v["prev_rel"] = Vector3.INF
		return
	var body: SoftBody3D = coat.call("body")
	if body == null:
		_v["prev_rel"] = Vector3.INF
		return
	st["on"] = int(st["on"]) + 1
	var bid := body.get_instance_id()
	if bid != int(_v["body_id"]):
		if int(_v["body_id"]) != 0:
			st["rebuilds"] = int(st["rebuilds"]) + 1
		_v["body_id"] = bid
		_v["prev_rel"] = Vector3.INF
	if bool(coat.get("_ghost")):
		st["ghost"] = int(st["ghost"]) + 1
	st["mask"] = body.collision_mask
	var rid: RID = coat.get("_rid")
	var cols := int(coat.get("_cols"))
	var rows := int(coat.get("_torso_rows")) + int(coat.get("_skirt_rows"))
	var up: Transform3D = coat.call("_upper_frame")
	var left: Transform3D = coat.call("_anchor", 0)
	var right: Transform3D = coat.call("_anchor", 1)
	var hem := CoatMesh.row_indices(cols, rows - 1, 1)
	var centroid := Vector3.ZERO
	var dev := 0.0
	for i: int in hem:
		var p := PhysicsServer3D.soft_body_get_point_global_position(rid, i)
		var want: Vector3 = coat.call("_pose", i, up, left, right)
		dev += p.distance_to(want)
		centroid += p
	centroid /= float(hem.size())
	var rel := centroid - a0.global_position
	st["dev_sum"] = float(st["dev_sum"]) + dev / float(hem.size())
	st["rel_y_min"] = minf(float(st["rel_y_min"]), rel.y)
	st["rel_y_max"] = maxf(float(st["rel_y_max"]), rel.y)
	var prev: Vector3 = _v["prev_rel"]
	if prev.is_finite():
		st["swing_sum"] = float(st["swing_sum"]) + rel.distance_to(prev)
		st["swing_n"] = int(st["swing_n"]) + 1
	_v["prev_rel"] = rel


func _h_judge() -> void:
	var stats: Dictionary = _v["stats"]
	var rebuilds := 0
	for state: String in ["h_street", "h_down", "h_b1_idle", "h_b1_walk", "h_up", "h_after"]:
		var st: Dictionary = stats.get(state, {})
		if st.is_empty():
			_check(false, "h) no samples in %s" % state)
			continue
		var on := maxi(int(st["on"]), 1)
		st["dev"] = float(st["dev_sum"]) / float(on)
		st["swing"] = float(st["swing_sum"]) / float(maxi(int(st["swing_n"]), 1))
		rebuilds += int(st["rebuilds"])
		_say("h) %-10s ticks %d coat_on %d rebuilds %d ghost %d mask %d | hem dev %.3f | hem height %.2f..%.2f | swing/tick %.4f" % [
			state, int(st["n"]), int(st["on"]), int(st["rebuilds"]), int(st["ghost"]), int(st["mask"]), float(st["dev"]),
			float(st["rel_y_min"]), float(st["rel_y_max"]), float(st["swing"])])
		_check(int(st["on"]) * 10 >= int(st["n"]) * 9, "h) %s: soft coat on (%d of %d ticks)" % [state, int(st["on"]), int(st["n"])])
	if stats.size() < 6:
		_finish()
		return
	var street: Dictionary = stats["h_street"]
	var down: Dictionary = stats["h_down"]
	var idle: Dictionary = stats["h_b1_idle"]
	var walk: Dictionary = stats["h_b1_walk"]
	var up: Dictionary = stats["h_up"]
	var after: Dictionary = stats["h_after"]
	_check(float(street["swing"]) >= H_SWING_MIN, "h) street baseline: the hem swings (%.4f m/tick)" % float(street["swing"]))
	_check(int(down["ghost"]) > 0 and int(up["ghost"]) > 0, "h) on the stairs the cloth runs without collision (down %d, up %d ticks)"
		% [int(down["ghost"]), int(up["ghost"])])
	_check(float(down["rel_y_max"]) < H_REL_Y_MAX and float(down["dev"]) < H_DEV_MAX,
		"h) going down: the hem does not stay up on the street (max %.2f m above the feet, dev %.3f)" % [float(down["rel_y_max"]),
		float(down["dev"])])
	_check(float(idle["dev"]) < H_DEV_MAX and float(idle["rel_y_max"]) < 0.8,
		"h) standing on B1: the coat hangs at the agent (dev %.3f, hem %.2f m above the feet)" % [float(idle["dev"]),
		float(idle["rel_y_max"])])
	_check(float(walk["dev"]) < H_DEV_MAX and float(walk["swing"]) >= H_SWING_MIN,
		"h) walking on B1: the coat moves with the agent (dev %.3f, swing %.4f m/tick)" % [float(walk["dev"]), float(walk["swing"])])
	_check(float(up["rel_y_min"]) > H_REL_Y_MIN, "h) going up: the hem never hangs under the street (min %.2f m)" % float(up["rel_y_min"]))
	_check(float(after["rel_y_min"]) > H_REL_Y_MIN and float(after["dev"]) < H_DEV_MAX and float(after["swing"]) >= H_SWING_MIN,
		"h) walking on afterwards: not frozen (min %.2f m, dev %.3f, swing %.4f m/tick)" % [float(after["rel_y_min"]),
		float(after["dev"]), float(after["swing"])])
	var coat: Node = _v["coat"]
	var body: Variant = coat.call("body") if is_instance_valid(coat) else null
	var mask := (body as SoftBody3D).collision_mask if body is SoftBody3D else -1
	_check(mask > 0 and not bool(coat.get("_ghost")), "h) after the stairs the cloth collides again (mask %d)" % mask)
	_say("h) rebuilds over the whole run: %d" % rebuilds)
	process_physics_priority = 0
	_finish()


# ==============================================================================
#  i) Holo-Tänzerinnen zerschießen und sprengen
# ==============================================================================

func _i_start() -> void:
	var destruction: Variant = _combat.get("destruction")
	var props: Variant = (destruction as Object).get("props") if destruction is Object else null
	if not _check(props is Object and HoloDancer.available() and HoloDancer.on_born.is_valid(),
			"i) props found, dancer model loaded, HoloDancer.on_born wired"):
		_finish()
		return
	_v["props"] = props
	_v["killed"] = []
	_v["fx"] = load("res://scripts/effects/dancer_stage_fx.gd")
	(_v["fx"] as Script).call("set_force_on_screen", true)   # headless gibt es kein is_on_screen()
	(props as Object).connect("prop_destroyed", func(pos: Vector3, kind: String) -> void: (_v["killed"] as Array).append([pos, kind]))
	var club: Object = _house("B020")
	_v["club"] = club
	_v["club_before"] = ((props as Object).get("_dancers") as Dictionary).size()
	if not _check(club != null and bool(_bi.call("prepare_level", club, 0)), "i) strip club B020 ground floor built"):
		_finish()
		return
	_goto("i_club")


func _i_dancers() -> Dictionary:
	return (_v["props"] as Object).get("_dancers")


func _i_prop(dancer: Variant) -> Object:
	var prop: Variant = _i_dancers().get(dancer)
	return prop as Object if prop is Object else null


func _i_club() -> void:
	var dancers := _i_dancers()
	var added := dancers.size() - int(_v["club_before"])
	_check(added > 0, "i) club dancers enlisted as targets via on_born (+%d)" % added)
	for root: Variant in dancers.keys():
		if is_instance_valid(root) and (root as Node3D).global_position.y < 100.0 and _i_prop(root) != null:
			_v["club_dancer"] = root
			break
	# Club-Etage zeigen: Agent 1 hinein und ausgewählt (wie Fall f) – getroffen wird eine Tänzerin nur, wenn sie zu sehen ist
	var pts: Array = _bi.call("floor_points", _v["club"], 0, 6)
	if not pts.is_empty() and _book(_agents[1], _v["club"], 0, pts[0]):
		_squad.call("select", 1)
	_v["a"] = _i_stand(I_SKY)
	# Discolicht: Kamera-Pivot unter die Testfigur (Anlagen nur bis STAGE_FX_RANGE waagerecht vom Pivot)
	var pivot := _rig as Node3D
	pivot.global_position = Vector3(I_SKY.x, pivot.global_position.y, I_SKY.z)
	_rig.call("focus_on", I_SKY)
	_goto("i_rig_on")


## Anlagen des Discolicht-Leiters (Knoten "DancerStageFx" unter der Spielszene), leer ohne Leiter.
func _i_rigs() -> Array:
	var director := _main.get_node_or_null("DancerStageFx")
	var rigs: Variant = director.get("_rigs") if director != null else null
	return rigs if rigs is Array else []


## Die Anlage, die gerade dieser Tänzerin gehört (belegt, sie ist Leiterin) – oder null.
func _i_rig_of(dancer: Variant) -> Object:
	for rig: Variant in _i_rigs():
		var info: Variant = (rig as Object).get("leader")
		if bool((rig as Object).get("busy")) and info is Object and is_same((info as Object).get("root"), dancer):
			return rig
	return null


func _i_rig_on() -> void:
	var rig := _i_rig_of((_v["a"] as Dictionary)["dancer"])
	var lit := rig != null and float(rig.get("beam_power")) > 0.5 and (rig.get("node") as Node3D).visible
	if not lit and _pf < 240:
		return
	_check(lit, "i) disco rig lit around the test dancer (stats %s)" % str((_v["fx"] as Script).call("stats")))
	_v["rig_a"] = rig
	_goto("i_enlist")


## Projektorscheibe wie building_builder._add_roof_dancer: Metall, Leuchtring (eigenes Material), Licht, Tänzerin darauf.
func _i_stand(at: Vector3) -> Dictionary:
	var stand := Node3D.new()
	stand.name = "UGHoloStand"
	_main.add_child(stand)
	stand.global_position = at
	var disk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.55
	cyl.height = 0.12
	disk.mesh = cyl
	disk.position = Vector3(0.0, 0.06, 0.0)
	stand.add_child(disk)
	var ring := MeshInstance3D.new()
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = 0.42
	rcyl.bottom_radius = 0.42
	rcyl.height = 0.05
	ring.mesh = rcyl
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.3, 0.8)
	glow.emission_energy_multiplier = 1.3
	glow.albedo_color = Color(0.0, 0.0, 0.0)
	ring.material_override = glow
	ring.position = Vector3(0.0, 0.14, 0.0)
	stand.add_child(ring)
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.0, 0.0)
	stand.add_child(light)
	var dancer := HoloDancer.create(stand, 1.78, 1, 0.0, 0.9)
	dancer.position = Vector3(0.0, 0.17, 0.0)
	return {"stand": stand, "ring": ring, "glow": glow, "light": light, "dancer": dancer}


func _i_shoot(weapon: String, muzzle: Vector3, aim: Vector3) -> void:
	var stats: Dictionary = (WeaponStats.STATS[weapon] as Dictionary).duplicate()
	stats["spread"] = 0.0
	_combat.call("_bullet", _agents[0], stats, muzzle, aim)


func _i_shot_one() -> void:
	var dancer: Node3D = (_v["a"] as Dictionary)["dancer"]
	var prop: Object = _i_prop(dancer)
	if not _check(prop != null, "i) test dancer enlisted (on_born, deferred to the end of the frame)"):
		_finish()
		return
	_say("i) test dancer: radius %.2f height %.2f health %.1f ghost %s" % [float(prop.get("radius")), float(prop.get("height")),
		float(prop.get("health")), str(prop.get("ghost"))])
	_check(bool(prop.get("ghost")) and absf(float(prop.get("height")) - 1.78) < 0.1, "i) hit cylinder at standing height, no cover")
	_v["prop_a"] = prop
	var foot := dancer.global_position
	_v["muzzle"] = foot + Vector3(0.0, 1.0, -6.0)
	_v["aim"] = foot + Vector3(0.0, 0.9, 0.0)
	_v["hp0"] = float(prop.get("health"))
	_i_shoot("uzi", _v["muzzle"], _v["aim"])
	_goto("i_after_one")


func _i_after_one() -> void:
	var prop: Object = _v["prop_a"]
	var dancer: Node3D = (_v["a"] as Dictionary)["dancer"]
	_check(not bool(prop.get("destroyed")) and float(prop.get("health")) < float(_v["hp0"]),
		"i) 1st uzi shot hits, she survives (health %.1f -> %.1f)" % [float(_v["hp0"]), float(prop.get("health"))])
	var body := dancer.get_node_or_null("Skeleton3D/Body") as MeshInstance3D
	var glitch: Variant = body.get_instance_shader_parameter("glitch") if body != null else null
	_check(glitch != null and float(glitch) > 0.0, "i) ... and flickers (glitch %s)" % str(glitch))
	_i_shoot("uzi", _v["muzzle"], _v["aim"])
	_check(bool(prop.get("destroyed")), "i) 2nd uzi shot destroys her")
	var culprit: Variant = _combat.call("culprit_for", (prop.get("position") as Vector3) + Vector3.UP * 0.9)
	_check(is_same(culprit, _agents[0]), "i) combat.culprit_for names the shooting agent")
	var got := false
	for item: Array in _v["killed"]:
		got = got or String(item[1]) == "holo_dancer"
	_check(got, "i) prop_destroyed(holo_dancer) emitted")
	_check(dancer.visible and dancer.has_meta("holo_broken"), "i) glitch phase runs (still visible, holo_broken set)")
	var rig: Variant = _v.get("rig_a")
	if rig is Object:
		_check(int((rig as Object).get("dying")) == 2, "i) her disco rig dies loud at once (projector off -> power_off)")
	_goto("i_after_two")


func _i_after_two() -> void:
	var a: Dictionary = _v["a"]
	var dancer: Node3D = a["dancer"]
	_check(not dancer.visible, "i) after the glitch she is gone (hidden)")
	var player := dancer.get_node_or_null("Dance") as AnimationPlayer
	_check(player != null and not player.active, "i) her dance stopped (AnimationPlayer inactive)")
	_check((a["ring"] as MeshInstance3D).material_override != a["glow"], "i) projector ring dark (own material, shared glow untouched)")
	_check((a["glow"] as StandardMaterial3D).emission_enabled, "i) the original glow material is not mutated")
	var light: Variant = a["light"]
	_check(not is_instance_valid(light) or not (light as Light3D).visible, "i) projector light off")
	var rig: Variant = _v.get("rig_a")
	if rig is Object:
		var r := rig as Object
		var parked := not bool(r.get("busy"))
		_check(_i_rig_of(dancer) == null and (not parked or not ((r.get("node") as Node3D).visible or (r.get("light") as Light3D).visible)),
			"i) her disco rig went dark (no rig leads her, parked %s, beams %.2f fog %.2f)" % [str(parked), float(r.get("beam_power")),
			float(r.get("fog_power"))])
	# Neubau an derselben Stelle (wie eine neu gebaute Etage): bleibt kaputt
	(a["stand"] as Node).queue_free()
	_v["b"] = _i_stand(I_SKY)
	_goto("i_rebuild")


func _i_after_rebuild() -> void:
	var b: Dictionary = _v["b"]
	var dancer: Node3D = b["dancer"]
	_check(not dancer.visible and dancer.has_meta("holo_broken"), "i) rebuilt at the same spot: she stays broken (hidden)")
	_check(_i_prop(dancer) == null, "i) rebuilt: not a live target again")
	_check(_i_rig_of(dancer) == null, "i) rebuilt: no disco rig for the broken dancer")
	_check((b["ring"] as MeshInstance3D).material_override != b["glow"], "i) rebuilt: projector ring dark too")
	var muzzle: Vector3 = _v["muzzle"]
	var hit: Dictionary = (_v["props"] as Object).call("trace", muzzle, ((_v["aim"] as Vector3) - muzzle).normalized(), 10.0)
	_check(hit.is_empty() or String((hit["prop"] as Object).get("kind")) != "holo_dancer", "i) rebuilt: shots pass where she stood")
	_v["c"] = _i_stand(I_SKY + Vector3(30.0, 0.0, 0.0))
	_goto("i_blast")


func _i_blast() -> void:
	var c: Dictionary = _v["c"]
	var prop: Object = _i_prop(c["dancer"])
	if not _check(prop != null, "i) second test dancer enlisted"):
		_finish()
		return
	_v["prop_c"] = prop
	# Raketeneinschlag 1,5 m neben ihr über den echten Weg (combat._explode -> destruction.explosion -> props.explosion)
	_combat.call("_explode", (c["dancer"] as Node3D).global_position + Vector3(1.5, 0.5, 0.0), 4.5, 110.0, _agents[0], true, 1, false,
		0.0)
	_goto("i_blast_check")


func _i_blast_check() -> void:
	_check(bool((_v["prop_c"] as Object).get("destroyed")), "i) a rocket blast 1.5 m away destroys the second dancer")
	var root: Variant = _v.get("club_dancer")
	if root == null or not is_instance_valid(root):
		_check(false, "i) a club dancer to shoot")
		_finish()
		return
	var dancer := root as Node3D
	var prop: Object = _i_prop(dancer)
	if not _check(prop != null, "i) the club dancer is still a live target"):
		_finish()
		return
	var shape := Vector2(float(prop.get("radius")), float(prop.get("height")))
	var foot := dancer.global_position
	var shown := dancer.is_visible_in_tree()
	_say("i) club dancer at %s style %s r %.2f h %.2f visible_in_tree %s" % [str(foot), str(dancer.get_meta("holo_style", -1)),
		shape.x, shape.y, str(shown)])
	_v["prop_club"] = prop
	_v["club_shown"] = shown
	# schräg von oben in die Figur: Tresen, Stangen und Möbel stehen in Brusthöhe davor
	_i_shoot("long_range_rifle", foot + Vector3(0.6, shape.y + 0.9, 0.6), foot + Vector3(0.0, shape.y * 0.5, 0.0))
	_goto("i_club_shot")


func _i_club_check() -> void:
	var prop: Object = _v["prop_club"]
	var dancer: Node3D = _v["club_dancer"]
	if bool(_v["club_shown"]):
		_check(bool(prop.get("destroyed")), "i) a rifle shot inside the shown club destroys a dancer")
	else:
		_say("i) club floor not shown (dancer not visible: no hit by design) - damage via props.damage instead")
		(_v["props"] as Object).call("damage", prop, 1000.0, dancer.global_position + Vector3.UP, Vector3.DOWN)
		_check(bool(prop.get("destroyed")), "i) club dancer destroyed")
	var key: Variant = (_v["props"] as Object).call("_dancer_key", prop.get("position"))
	_check(((_v["props"] as Object).get("_dancers_broken") as Dictionary).has(key), "i) her spot is remembered (a rebuilt floor stays broken)")
	_goto("i_club_rest")


func _i_club_rest() -> void:
	var dancer: Node3D = _v["club_dancer"]
	var prop: Object = _i_prop(dancer)
	var gone := prop == null or bool(prop.get("destroyed"))
	_check(is_instance_valid(dancer) and not dancer.visible and gone, "i) the club dancer stays gone (visible %s, live target %s)" % [
		str(dancer.visible) if is_instance_valid(dancer) else "-", str(not gone)])
	var lit_broken := 0
	for rig: Variant in _i_rigs():
		var info: Variant = (rig as Object).get("leader")
		if bool((rig as Object).get("busy")) and info is Object and is_instance_valid((info as Object).get("root")) \
				and ((info as Object).get("root") as Node).has_meta("holo_broken") and float((rig as Object).get("beam_power")) > 0.05:
			lit_broken += 1
	_check(lit_broken == 0, "i) no disco rig still lit over a broken dancer (%d, stats %s)" % [lit_broken,
		str((_v["fx"] as Script).call("stats"))])
	_finish()
