extends Node
## ap2_probe.gd – PROBE AP2 „Stadtleben-Drehscheibe“ (Plan „Lebendige Stadt“, 2026-10-20). Treiber für
## tools/underground_tests/ug_boot.gd:
##   UG_MODE=free SW2_CITY_HALF=2 UG_FRAMES=400000 UG_DRIVER=res://tools/life_tests/ap2_probe.gd python -I <scratch>/godot_run.py
##       --timeout 500 -- --headless --path . --script res://tools/underground_tests/ug_boot.gd
## Wartet auf Stadt und Bevölkerung, findet main/CityLife (legt ihn an, falls main.gd ihn noch nicht anlegt), läuft AP2_SECONDS
## Spielzeit (Vorgabe 100) und druckt alle 10 s die Zahlen des Stadtlebens (eingehängt, Besorgungen je Art, versteckt, hinein,
## heraus, umgesiedelt), der Pausen und der Bevölkerung. Am Ende PASS/FAIL: Besorgungen vergeben, jemand versteckt und wieder
## herausgekommen, mindestens einer durch eine Tür hinein (dafür erzwingt die Probe sobald jemand im Bild ist bis zu vier
## Tür-Besorgungen: assign_errand mit genau dem Haus), Buchführung der Versteckten stimmt (keiner in crowd.pedestrians, alle
## unsichtbar und angehalten, niemand doppelt). Dazu eine Stichprobe „steht, obwohl er einen Weg hat“ (auch mit SW2_LIFE=0 zum
## Vergleich). SW2_LIFE_REG=0 schaltet den Regler aus (headless sagt die Bildzeit nichts). SCRIPT ERROR im Log zählt der Aufrufer.
## Gemessen 2026-10-20 (Free Roam, SW2_CITY_HALF=2, 90 s): 167 eingehängt, 121 Besorgungen, 3 hinein, 9 heraus, PASS.

var _main: Node = null
var _life: Node = null
var _t := 0.0
var _next := 10.0
var _limit := 100.0
var _pop0 := -1
var _stashed := {}
var _emerged := {}
var _done := false
var _sample := 0.0
var _walk_n := 0
var _stall_n := 0
var _stall_kinds := {}
var _forced := 0
var _forced_people: Array = []


func _say(text: String) -> void:
	print("AP2_PROBE " + text)


func _ready() -> void:
	var s := OS.get_environment("AP2_SECONDS").strip_edges()
	if s.is_valid_float():
		_limit = s.to_float()


func _process(delta: float) -> void:
	if _done:
		return
	if _main == null:
		var scene := get_tree().current_scene
		if scene == null or not ("crowd" in scene) or scene.get("crowd") == null:
			return
		_main = scene
	var crowd: Variant = _main.get("crowd")
	if crowd == null or (crowd.get("pedestrians") as Array).is_empty():
		return
	if _life == null:
		_life = _main.get_node_or_null("CityLife")
		if _life == null and OS.get_environment("SW2_LIFE") == "0":
			_life = Node.new()   # Vergleichslauf ohne Stadtleben: nur die Stichprobe
			_life.set_meta("dummy", true)
		if _life == null:
			var script: Script = load("res://scripts/characters/city_life.gd")
			_life = script.call("create", _main)
			_life.call("setup", _main)
			_say("CityLife angelegt (main.gd legt ihn nicht an)")
		_life.connect("person_stashed", func(_p: Variant, kind: String) -> void: _stashed[kind] = int(_stashed.get(kind, 0)) + 1)
		_life.connect("person_emerged", func(_p: Variant, kind: String) -> void: _emerged[kind] = int(_emerged.get(kind, 0)) + 1)
		var first: Variant = (crowd.get("pedestrians") as Array)[0]
		_say("start enabled=%s ap1_hook=%s pedestrians=%d" % [str(_life.get_script().get("enabled")), str("errand_hook" in first),
			(crowd.get("pedestrians") as Array).size()])
	_t += delta
	if _pop0 < 0 and _t > 3.0:
		_pop0 = _population()
	if _forced == 0 and _t >= 6.0 and int((_life.get("stats") as Dictionary).get("in_view", 0)) > 0 and not _life.has_meta("dummy"):
		_force_doors()
	_sample += delta
	if _sample >= 0.5:
		_sample = 0.0
		_sample_walkers()
	if _t >= _next:
		_next += 10.0
		_report()
	if _t >= _limit:
		_finish()


## Bevölkerung samt Versteckten (crowd.stats population zählt away_count mit) plus Nachschub-Warteschlange und fliegende Shuttles:
## Tote liegen in pedestrians und zählen weiter, Abgeräumte stehen in der Schlange – die Summe bleibt, wenn niemand verloren geht.
## Wer gerade einen Weg läuft (freier Zivilist/Arzt, wach, nicht geführt, Weg nicht zu Ende): steht er (< 0,3 m/s)? Läuft mit und
## ohne Stadtleben gleich (Vergleich SW2_LIFE=0).
func _sample_walkers() -> void:
	var crowd: Variant = _main.get("crowd")
	for person: Variant in (crowd.get("awake") as Array):
		if not is_instance_valid(person):
			continue
		var role := str(person.get("role"))
		if role != "civilian" and role != "doctor":
			continue
		if bool(person.get("controlled")) or bool(person.get("parked")) or bool(person.get("_stand")) or bool(person.get("resting")):
			continue
		if float(person.get("panic_time")) > 0.0 or bool(person.get("in_combat")) or bool(person.get("life_hold")):
			continue
		var agent: NavigationAgent3D = person.get("nav_agent")
		var path := agent.get_current_navigation_path()
		var idx := agent.get_current_navigation_path_index()
		if path.size() < 2 or idx >= path.size() - 1:
			continue
		_walk_n += 1
		var v: Vector3 = person.get("velocity")
		if Vector2(v.x, v.z).length() >= 0.3:
			continue
		_stall_n += 1
		var at: Vector3 = (person as Node3D).global_position
		var nxt := path[idx]
		var key := "idx%d:flat%.1f:dy%.1f" % [mini(idx, 3), snappedf(Vector2(nxt.x - at.x, nxt.z - at.z).length(), 0.5),
			snappedf(nxt.y - at.y, 0.1)]
		_stall_kinds[key] = int(_stall_kinds.get(key, 0)) + 1
		if _stall_n <= 12:
			var nav: Variant = _main.get("navigation")
			var snap: Vector3 = nav.closest_point(at)
			_say("  stall %s at=%s path0=%s snap_d=%.2f walkway=%s floor=%s guard_stop=%s jam=%.1f target=%s" % [
				(person as Node).name, str(at.snapped(Vector3.ONE * 0.01)), str(nxt.snapped(Vector3.ONE * 0.01)),
				snap.distance_to(at), str(nav.is_walkway(at)), str((person as CharacterBody3D).is_on_floor()),
				str(person.get("_guard_stop")), float(person.get("_jam_for")), str(agent.target_position.snapped(Vector3.ONE * 0.1))])


## Tür-Besorgungen erzwingen: je Tür im Bild der nächste freie Eingehängte (assign_errand "shop"/"bar" mit genau diesem Haus) –
## prüft Hingehen, Skriptbahn hinein, Verstecken unabhängig vom Würfel.
func _force_doors() -> void:
	_forced = -1
	var cam: Variant = _main.get("camera_rig")
	var center: Vector3 = (cam as Node3D).position
	var doors: Array = _life.call("pois", "door_public", center, 60.0, 12)
	for poi: Variant in doors:
		var d: Dictionary = poi
		var people: Array = _life.call("free_people_near", d["pos"], 35.0, 1)
		var view := bool(_life.call("_in_view", d["pos"], -3.0))
		var room := bool(_life.call("_stash_room"))
		var ok := bool(_life.call("_door_ok", d))
		_say("  door %s tag=%s users=%d view=%s room=%s ok=%s free_near=%d" % [str((d["pos"] as Vector3).snapped(Vector3.ONE)),
			String(d["tag"]), int(d["users"]), str(view), str(room), str(ok), people.size()])
		if people.is_empty() or _forced_people.has(people[0]):
			continue
		var kind := "bar" if String(d["tag"]) in ["bar", "club"] else "shop"
		if bool(_life.call("assign_errand", people[0], kind, {"entry": d["entry"]})):
			_forced_people.append(people[0])
			_forced = maxi(_forced, 0) + 1
		if _forced >= 4:
			break
	_say("forced door errands=%d (doors near camera %d)" % [_forced, doors.size()])


func _population() -> int:
	var crowd: Variant = _main.get("crowd")
	if crowd != null and crowd.has_method("stats"):
		var cs: Dictionary = crowd.call("stats")
		return int(cs.get("population", -1)) + int(cs.get("queue", 0)) + int(cs.get("shuttle_pending", 0))
	return -1


func _report() -> void:
	var st: Dictionary = _life.get("stats")
	var line := "t=%.0f hooked=%d in_view=%d moving=%d idle=%d stash=%d entered=%d emerged=%d relocated=%d errands=%d aborted=%d tokens=%d buried=%d tick_max=%dus pois=%d target=%d" % [
		_t, int(st["hooked"]), int(st["in_view"]), int(st["moving_in_view"]), int(st["idle_in_view"]), int(st["stash"]),
		int(st["entered"]), int(st["emerged"]), int(st["relocated"]), int(st["errands"]), int(st["aborted"]),
		int(st["path_tokens"]), int(st["buried"]), int(st["tick_usec_max"]), int(st["pois"]), int(st["view_target"])]
	_say(line)
	_say("  kinds=%s stashed=%s emerged=%s" % [str(st.get("kinds", {})), str(_stashed), str(_emerged)])
	_say("  why=%s" % str(st.get("why", {})))
	var inside := 0
	for person: Variant in _forced_people:
		if is_instance_valid(person) and (person as Node).has_meta("life_away"):
			inside += 1
	_say("  forced=%d now_inside=%d" % [_forced, inside])
	_say("  walking samples=%d stalled=%d (%.0f %%) %s" % [_walk_n, _stall_n, 100.0 * _stall_n / maxf(_walk_n, 1.0),
		str(_stall_kinds)])
	var breaks: Variant = _main.get("breaks")
	if breaks is Object and is_instance_valid(breaks):
		var b: Dictionary = (breaks as Object).get("stats")
		_say("  breaks registered=%d started=%d real=%d virtual=%d finished=%d" % [int(b["registered"]), int(b["started"]),
			int(b["real"]), int(b["virtual"]), int(b["finished"])])
	var activity: Variant = _main.get("activity")
	if activity is Object and is_instance_valid(activity):
		_say("  activity=%s population=%d" % [str((activity as Object).get("stats")), _population()])
	var groups := _life.get_node_or_null("LifeGroups")
	if groups != null:
		_say("  groups=%s" % str(groups.get("stats")))
	var kiosks := _life.get_node_or_null("LifeKiosks")
	if kiosks != null:
		_say("  kiosks=%s" % str(kiosks.get("stats")))


func _finish() -> void:
	_done = true
	_report()
	var st: Dictionary = _life.get("stats")
	var fails: Array[String] = []
	if int(st["hooked"]) <= 0:
		fails.append("nobody hooked")
	if int(st["errands"]) <= 0:
		fails.append("no errands")
	if int(st["stash"]) + int(st["entered"]) + int(st["relocated"]) <= 0:
		fails.append("nobody stashed")
	if int(st["emerged"]) <= 0:
		fails.append("nobody emerged")
	if int(st["entered"]) <= 0:
		fails.append("nobody entered a door")
	# Buchführung: Versteckte stehen in KEINER Liste der Stadt, sind unsichtbar und angehalten – und niemand ist doppelt
	var crowd: Variant = _main.get("crowd")
	var listed: Array = crowd.get("pedestrians")
	var away: Dictionary = _life.get("_away")
	var bad := 0
	for rec: Variant in away.values():
		var person: Variant = (rec as Object).get("person")
		if not is_instance_valid(person):
			bad += 1
			continue
		var n := person as Node3D
		if listed.has(n) or n.visible or n.process_mode != Node.PROCESS_MODE_DISABLED or not n.has_meta("life_away"):
			bad += 1
	if bad > 0:
		fails.append("%d stash records inconsistent" % bad)
	var seen := {}
	for person: Variant in listed:
		var id := (person as Object).get_instance_id()
		if seen.has(id):
			fails.append("duplicate in crowd.pedestrians")
			break
		seen[id] = true
	var pop := _population()
	_say(("PASS" if fails.is_empty() else "FAIL " + ", ".join(fails)) + " (population+queue %d -> %d, away %d)" % [_pop0, pop,
		away.size()])
	get_tree().quit()
