extends Node
## lg_probe.gd – PROBE AP5 „Grüppchen“ (Plan „Lebendige Stadt“, 2026-10-20). Treiber für tools/underground_tests/ug_boot.gd:
##   UG_MODE=free SW2_CITY_HALF=1 UG_FRAMES=200000 UG_DRIVER=res://tools/life_tests/lg_probe.gd python -I <scratch>/godot_run.py
##       --timeout 400 -- --headless --path . --script res://tools/underground_tests/ug_boot.gd
## Zwingt EIN Grüppchen aus 4 Leuten nahe am Kamera-Pivot (form_now), ohne Stadtleben-Drehscheibe (LifeGroups läuft dann im
## Rückfall und treibt sich selbst). Prüft: gebildet, angekommen, zur Mitte gedreht, Sprecher wechselt (Pose chat_talk am Sprecher,
## Zuhörer-Blick auf ihn, falls walker.look_point schon da ist), löst sich auf (gestaffelt), keine Spuren an den Ex-Mitgliedern.
## Dazu: Lachen blendet von selbst aus; statische Aufrufe über load()/call() (LifeSeed-Weg) und breaks.on_break über die Instanz.
## Ausgabe „LG_PROBE …“, am Ende PASS/FAIL. SCRIPT ERROR im Log zählt der Aufrufer.

const GROUPS_PATH := "res://scripts/characters/life_groups.gd"
const POSES_PATH := "res://scripts/characters/break_poses.gd"

var _main: Node = null
var _lg: Node = null
var _state := "wait"
var _t0 := 0
var _fails: Array[String] = []
var _checks := 0
var _members: Array = []
var _speakers := {}
var _arrived_ok := false
var _facing_ok := false
var _talk_ok := false
var _look_ok := false
var _look_seen := false
var _last_log := 0
var _laugh_p: Node3D = null
var _laugh_seen := false
var _tries := 0
var _max_here := 0
var _attempts := 0


func _say(text: String) -> void:
	print("LG_PROBE " + text)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails.append(what)


func _finish() -> void:
	if _state == "done":
		return
	_state = "done"
	if _fails.is_empty():
		_say("PASS checks=%d" % _checks)
	else:
		_say("FAIL: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)


func _ms() -> int:
	return Time.get_ticks_msec() - _t0


func _process(_delta: float) -> void:
	match _state:
		"wait":
			_wait_world()
		"form":
			_form()
		"watch":
			_watch()
		"after":
			_after()
		"laugh":
			_laugh()


func _wait_world() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	# Ruhige Stadt für die Probe: Straßenkriminalität (Punks schießen gleich zu Beginn, die halbe Straße flieht) aus
	var crime: Variant = scene.get("street_crime")
	if crime is Node and (crime as Node).process_mode != Node.PROCESS_MODE_DISABLED:
		(crime as Node).process_mode = Node.PROCESS_MODE_DISABLED
		_say("street_crime disabled for the probe")
	if scene.get("_intro") != null:
		return
	var crowd: Variant = scene.get("crowd")
	if not (crowd is Object) or (crowd as Object).get("awake") == null or ((crowd as Object).get("awake") as Array).size() < 6:
		return
	_main = scene
	_t0 = Time.get_ticks_msec()
	_state = "form"


func _form() -> void:
	if _ms() < 3000 or Time.get_ticks_msec() - _last_log < 2000:
		return   # Stadt einschwingen lassen; Versuche alle 2 s
	_last_log = Time.get_ticks_msec()
	_tries += 1
	if _tries > 1:
		_retry_form()
		return
	# Statische Aufrufe über die Instanz bzw. das Skript (der Weg, den LifeGroups für LifeSeed und breaks.on_break nimmt)
	var terrain: Script = load("res://scripts/world/terrain.gd")
	var has := false
	for info: Dictionary in terrain.get_script_method_list():
		if str(info.get("name", "")) == "above_ground":
			has = true
	_check(has, "get_script_method_list sees static above_ground")
	var v: Variant = terrain.call("above_ground", Vector3(0.0, 1.0, 0.0))
	_check(v is float, "Script.call(static) returns %s" % str(v))
	var breaks: Variant = _main.get("breaks")
	if breaks is Object and (breaks as Object).has_method("on_break"):
		var any: Variant = ((_main.get("crowd") as Object).get("awake") as Array)[0]
		var r: Variant = (breaks as Object).call("on_break", any)
		_check(r is bool, "breaks.on_break via instance call -> %s" % str(r))
	var city := _main.get_node_or_null("CityLife")
	var script: Script = load(GROUPS_PATH)
	if city != null and city.get_node_or_null("LifeGroups") != null:
		_lg = city.get_node("LifeGroups")
		_say("using existing CityLife/LifeGroups – natural stats so far: %s" % str(_lg.get("stats")))
		for g: Variant in (_lg.get("_groups") as Array).duplicate():
			_lg.call("_dissolve", g)
	else:
		_lg = script.new()
		_main.add_child(_lg)
		_say("LifeGroups added under main (no CityLife=%s)" % str(city == null))
	_lg.set("form_enabled", false)
	_lg.set("chat_time", Vector2(12.0, 14.0))
	_retry_form()


func _retry_form() -> void:
	if _tries > 40:
		_check(false, "no calm moment with 4 free civilians in 80 s")
		_finish()
		return
	# Mitte: ein freier Zivilist IRGENDWO in der wachen Stadt mit den meisten freien Leuten in 30 m und ohne Panik/Gefecht in 45 m
	# (in der halben Stadt schießt es zu Beginn oft); die Kamera fährt dorthin (in_view hängt am Bildausschnitt).
	var rig: Node3D = _main.get("camera_rig")
	var awake: Array = (_main.get("crowd") as Object).get("awake")
	_lg.call("_ensure")
	var best: Node3D = null
	var best_n := -1
	var tested := 0
	for p: Variant in awake:
		if tested >= 40:
			break
		if not (p is Node3D) or not bool(_lg.call("_free", p)):
			continue
		if _attempts > 0 and _members.has(p):
			continue
		tested += 1
		var pos := (p as Node3D).global_position
		if bool(_lg.call("_fight_near", pos)):
			continue   # dort wird gerade geschossen (fight_near, 35 m) – das Grüppchen löste sich gleich wieder auf
		var calm := true
		for q: Variant in awake:
			if _tries <= 15 and q is Node3D and (q as Node3D).global_position.distance_to(pos) < 25.0 					and float((q as Node3D).get("panic_time")) > 0.0:
				calm = false   # später nimmt die Probe auch eine unruhige Stelle
				break
		if not calm:
			continue
		var n := 0
		for q: Variant in (_lg.call("_free_near", pos, 30.0, 12) as Array):
			if bool(_lg.call("_same_block", (q as Node3D).global_position, pos)):
				n += 1
		if n > best_n:
			best_n = n
			best = p
	if best == null or best_n < 4:
		if _tries == 1 or _tries % 10 == 0:
			_diagnose(awake, rig.global_position)
		_say("try %d: best calm cluster %d free (awake=%d) – waiting" % [_tries, best_n, awake.size()])
		return
	var center := best.global_position
	rig.set_process(false)
	rig.global_position = Vector3(center.x, rig.global_position.y, center.z)
	_say("camera moved to %s, center=%s free_near=%d" % [str(rig.global_position), str(center), best_n])
	var activity: Variant = _main.get("activity")
	if activity is Object and (activity as Object).has_method("update_now"):
		(activity as Object).call("update_now")
	var ok := bool(_lg.call("form_now", center, 4, "landmark"))
	if not ok:
		_say("form_now(4) refused here – next try")
		return
	_check(true, "form_now(4) formed")
	var groups: Array = _lg.get("_groups")
	var g: Object = groups[groups.size() - 1]
	var claimed: Array = []
	for m: Variant in (g.get("members") as Array):
		claimed.append((m as Object).get("p"))
	_members.append_array(claimed)
	var held := 0
	for p: Variant in claimed:
		if ("life_hold" in p and bool(p.get("life_hold"))) or float(p.get("_wait_time")) > 1000.0:
			held += 1
	_say("attempt %d: claimed %d, held %d" % [_attempts + 1, claimed.size(), held])
	if held != claimed.size():
		_check(false, "every member held (life_hold / wait)")
	_t0 = Time.get_ticks_msec()
	_state = "watch"


## Warum ist kaum jemand frei? Je wacher Figur die Merkmale, die _free prüft.
func _diagnose(awake: Array, pivot: Vector3) -> void:
	var total: Array = (_main.get("crowd") as Object).get("pedestrians")
	_say("diag awake=%d population=%d" % [awake.size(), total.size()])
	for p: Variant in awake:
		var n := p as Node3D
		if not ["civilian", "doctor"].has(str(n.get("role"))):
			continue
		var agent: NavigationAgent3D = n.get("nav_agent")
		var metas := ",".join(n.get_meta_list())
		_say("  %d role=%s d=%.0f home=%s weapon='%s' layers=%d asleep=%s ctrl=%s hold=%s panic=%.1f metas=%s free=%s" % [
			n.get_instance_id() % 10000, str(n.get("role")), Vector2(n.global_position.x - pivot.x, n.global_position.z - pivot.z).length(),
			str((n.get("home") as Vector3).is_finite()), str(n.get("weapon_name")), agent.navigation_layers, str(n.get("asleep")),
			str(n.get("controlled")), str(n.get("hold_still")), float(n.get("panic_time")), metas, str(_lg.call("_free", n))])


func _watch() -> void:
	var groups: Array = _lg.get("_groups")
	if groups.is_empty() and not (_talk_ok and _arrived_ok) and _attempts < 5:
		# Alarm in der Nähe (die halbe Stadt flieht oft): neuer Versuch an anderer Stelle – Spuren prüft "after" für alle
		_attempts += 1
		_say("group ended early (why=%s) – attempt %d" % [str((_lg.get("stats") as Dictionary).get("why")), _attempts + 1])
		_speakers.clear()
		_max_here = 0
		_tries = 1
		_last_log = Time.get_ticks_msec()
		_state = "form"
		return
	if groups.is_empty():
		_check(_talk_ok, "speaker rotated (changes=%d distinct=%d)" % [int(_lg.get("stats")["speaker_changes"]), _speakers.size()])
		_check(_arrived_ok, "members arrived (most at once: %d of %d)" % [_max_here, _members.size()])
		_check(_facing_ok, "arrived members face the centre")
		if _look_seen:
			_check(_look_ok, "listeners look at the speaker (look_point)")
		else:
			_say("note: walker.look_point not present yet (AP1) – look check skipped")
		_t0 = Time.get_ticks_msec()
		_state = "after"
		return
	var g: Object = groups[0]
	var center: Vector3 = g.get("center")
	var here := 0
	var faced := 0
	var line := ""
	var speaker: Object = g.get("speaker")
	var speaker_p: Node3D = speaker.get("p") if speaker != null else null
	for mv: Variant in (g.get("members") as Array):
		var m := mv as Object
		var p: Node3D = m.get("p")
		var st := int(m.get("state"))
		var slot: Vector3 = m.get("slot")
		var dir := center - p.global_position
		var err := absf(angle_difference(p.rotation.y, atan2(-dir.x, -dir.z)))
		if st >= 2:
			here += 1
			if err < 0.75:
				faced += 1
		var pose := str(load(POSES_PATH).call("active", p))
		line += " [%d st=%d d=%.2f yaw_err=%.0f pose=%s]" % [p.get_instance_id() % 10000, st,
			Vector2(p.global_position.x - slot.x, p.global_position.z - slot.z).length(), rad_to_deg(err), pose]
		if st == 1 and Time.get_ticks_msec() - _last_log > 1000:
			var agent: NavigationAgent3D = p.get("nav_agent")
			var tgt := agent.target_position
			var path := agent.get_current_navigation_path()
			var end := path[path.size() - 1] if path.size() > 0 else Vector3.INF
			line += "{v=%.2f tgt_slot=%.2f path=%d end_me=%.2f end_slot=%.2f fin=%s tdd=%.2f pdd=%.2f lay=%d guard=%s cap=%.1f sf=%.2f slow=%.2f pm=%d phys=%s hop=%s}" % [
				(p.get("velocity") as Vector3).length(), Vector2(tgt.x - slot.x, tgt.z - slot.z).length(), path.size(),
				p.global_position.distance_to(end) if end.is_finite() else -1.0, Vector2(end.x - slot.x, end.z - slot.z).length() if end.is_finite() else -1.0,
				str(agent.is_navigation_finished()), agent.target_desired_distance, agent.path_desired_distance, agent.navigation_layers,
				str(p.get("_guard_stop")), float(p.get("_speed_cap")), float(p.get("speed_factor")), float(p.get("slow")),
				int(p.process_mode), str(p.is_physics_processing()), str(p.get("hop_goal"))]
			line += "{hs=%s rest_on=%s resting=%s avoid=%s det=%.2f floor=%s nv=%.2f down=%s jam=%.1f park=%s ctrl=%s}" % [str(p.get("hold_still")),
				str(p.get("_rest_on")), str(p.get("resting")), str(agent.avoidance_enabled), float(p.get("_detour_left")),
				str(p.is_on_floor()), agent.velocity.length(), str(p.get("is_down")), float(p.get("_jam_for")), str(p.get("parked")),
				str(p.get("controlled"))]
		if "look_point" in p and speaker_p != null and p != speaker_p and st >= 2:
			_look_seen = true
			var lp: Vector3 = p.get("look_point")
			if lp.is_finite() and Vector2(lp.x - speaker_p.global_position.x, lp.z - speaker_p.global_position.z).length() < 0.3:
				_look_ok = true
		if pose == "laugh":
			_laugh_seen = true
	_max_here = maxi(_max_here, here)
	if here >= 2:
		_arrived_ok = true
	if here >= 2 and faced == here and _ms() > 2000:
		_facing_ok = true
	if speaker_p != null:
		_speakers[speaker_p.get_instance_id()] = true
		if str(load(POSES_PATH).call("active", speaker_p)) == "chat_talk" and _speakers.size() >= 2 \
				and int(_lg.get("stats")["speaker_changes"]) >= 2:
			_talk_ok = true
	if Time.get_ticks_msec() - _last_log > 1000:
		_last_log = Time.get_ticks_msec()
		_say("t=%.1f gstate=%d here=%d faced=%d speaker=%s%s" % [_ms() / 1000.0, int(g.get("state")), here, faced,
			str(speaker_p.get_instance_id() % 10000) if speaker_p != null else "-", line])
	if _ms() > 70000:
		_check(false, "group did not dissolve within 70 s (state=%d)" % int(g.get("state")))
		_finish()


func _after() -> void:
	if _ms() < 1500:
		return   # Pose-Ausblenden (BLEND_OUT 0,35 s) abwarten
	var poses: Script = load(POSES_PATH)
	var clean := true
	for p: Variant in _members:
		if not is_instance_valid(p):
			continue
		var n := p as Node3D
		var bad := ""
		if n.has_meta("life_group"):
			bad += " life_group"
		if ["chat_talk", "laugh"].has(str(poses.call("active", n))):
			bad += " pose"
		var city := _main.get_node_or_null("CityLife")
		if city != null:
			# Mit CityLife darf die NÄCHSTE Besorgung resting/life_hold setzen – nur die Bindung an "groups" muss weg sein
			var lives: Dictionary = city.get("_lives")
			var l: Variant = lives.get(n.get_instance_id())
			if l is Object and str((l as Object).get("claim")) == "groups":
				bad += " claim=groups"
		else:
			if n.has_meta("life_busy"):
				bad += " life_busy"
			if "life_hold" in n and bool(n.get("life_hold")):
				bad += " life_hold"
			elif float(n.get("_wait_time")) > 1000.0:
				bad += " wait"
			if "resting" in n and bool(n.get("resting")):
				bad += " resting"
			if "idle_turn_scale" in n and float(n.get("idle_turn_scale")) != 1.0:
				bad += " idle_turn_scale"
		if bad != "":
			clean = false
			_say("left over at %d:%s" % [n.get_instance_id() % 10000, bad])
	_check(clean, "no traces left on former members")
	var st: Dictionary = _lg.get("stats")
	_say("stats %s" % str(st))
	var city := _main.get_node_or_null("CityLife")
	if city != null:
		_say("citylife why %s" % str((city.get("stats") as Dictionary).get("why")))
		var t := Time.get_ticks_usec()
		var found: Array = city.call("free_people_near", (_main.get("camera_rig") as Node3D).global_position, 85.0, 24)
		_say("free_people_near(85 m, 24) = %d in %d us (awake %d)" % [found.size(), Time.get_ticks_usec() - t,
			((_main.get("crowd") as Object).get("awake") as Array).size()])
	_check(int(st["dissolved"]) >= 1 and int(st["groups"]) == 0, "group dissolved")
	if _laugh_seen:
		_say("a natural laugh was seen")
	# Lachen: an einem Ex-Mitglied auslösen, es muss von selbst wieder weg sein
	for i in range(_members.size() - 1, -1, -1):
		var p: Variant = _members[i]
		if is_instance_valid(p) and not bool((p as Node3D).get("is_dead")) and (p as Node3D).get("asleep") != true 				and (p as Node3D).is_inside_tree():
			_laugh_p = p
			break
	if _laugh_p == null:
		_finish()
		return
	poses.call("start", _laugh_p, "laugh", {})
	_check(str(poses.call("active", _laugh_p)) == "laugh", "laugh started")
	_t0 = Time.get_ticks_msec()
	_state = "laugh"


func _laugh() -> void:
	if _ms() < 2500:
		return
	var poses: Script = load(POSES_PATH)
	_check(str(poses.call("active", _laugh_p)) == "", "laugh ended by itself")
	_check(_laugh_p.get_node_or_null("Weapon_BreakPose") == null and _laugh_p.get_node_or_null("Weapon_BreakPose_Out") == null,
		"laugh helper node gone")
	_finish()
