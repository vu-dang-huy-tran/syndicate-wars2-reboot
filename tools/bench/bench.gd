extends SceneTree
## BENCH v2 (feste Vergleichsmessung, seit 04.11.2026): ec01, Sequenz überspringen, VSync aus, Fenster 1600x900.
## UHR = Physik-Ticks seit Phasenbeginn (Engine.get_physics_frames), nicht das Bild. Die alte Fassung zählte Bilder, der
## langsamere Stand maß dadurch eine andere Strecke. Ein Bild kann mehrere oder keinen Tick enthalten, darum lösen Ereignisse beim
## ÜBERSCHREITEN ihres Ticks aus (next_*), nie auf Gleichheit.
##   STRASSE: Trupp läuft per Klick Richtung Safehouse, Kamera folgt: 300 Ticks Anlauf, 1500 Ticks Fenster, Klick alle 100 Ticks
##   GEFECHT: Trupp am Safehouse, Rechtsklick-Dauerfeuer erst auf die Wachen, dann auf Passanten im Bild (Panik, Polizei): 120 Ticks Anlauf, 1200 Ticks Fenster
## Ausgabe: BENCH-Zeilen wie bisher (fps = Bilder geteilt durch Fensterzeit), dahinter p99 und Ticks je Bild. BENCHEND = Endzustand der Szene
## (Truppmitte, Tote, Polizei). BENCHJSON = alles, dazu Profil je Sekunde Spielzeit (Bilder, Mittel ms, wach, Truppmitte):
## So lassen sich Aufwärmen und Strecke trennen. Alte Prozentwerte sind damit nicht vergleichbar.
const TICKS_S := 60                # Physik-Ticks je Sekunde (Projektstandard)
const STREET_LEAD := 300
const STREET_WINDOW := 1500
const STREET_CLICK := 100
const FIGHT_LEAD := 120
const FIGHT_WINDOW := 1200
const FIGHT_AIM := 30              # Zielwahl an Tick 2, 32, 62 ...
const FIGHT_AIM_FIRST := 2
const FIGHT_RELEASE_FIRST := 26    # Maus los an Tick 26, 56, 86 ...

var main = null
var r = null
var frame := 0
var phase := 0
var tick0 := 0                     # Engine.get_physics_frames() am Phasenbeginn
var next_click := 1
var next_aim := FIGHT_AIM_FIRST
var next_release := FIGHT_RELEASE_FIRST
var placed := false
var window_open := false
var tick_w0 := 0
var times: Array[float] = []
var awake_sum := 0
var last_us := 0
var quit_at := -1
var results := {}
var tag := ""
var prof: Array = []
var prof_sec := -1
var prof_frames := 0
var prof_ms := 0.0
var prof_awake := 0


func _initialize() -> void:
	tag = OS.get_environment("BENCH_TAG")
	seed(4711)   # globaler Zufall fest: Streuung, Panik, Polizei würfeln in jedem Lauf gleich
	Engine.set_meta("sw2_session", {"mode": "mission", "path": "res://missions/ec01_welcome_to_eurocorp.json", "from_editor": true})
	change_scene_to_file("res://node_3d.tscn")


func click(b: MouseButton, p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.position = p
	e.global_position = p
	e.pressed = down
	Input.parse_input_event(e)


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)


func awake() -> int:
	var crowd = main.get("crowd")
	return crowd.awake.size() if crowd != null and crowd.get("awake") != null else 0


func begin_phase() -> void:
	tick0 = Engine.get_physics_frames()
	window_open = false


func open_window() -> void:
	tick_w0 = Engine.get_physics_frames()
	window_open = true


func prof_flush() -> void:
	if prof_frames > 0:
		var c: Vector3 = main.squad.selection_center()
		prof.append({"s": prof_sec, "frames": prof_frames, "ms": snappedf(prof_ms / prof_frames, 0.01), "wach": snappedf(float(prof_awake) / prof_frames, 0.1),
			"x": snappedf(c.x, 0.01), "z": snappedf(c.z, 0.01), "mx": int(root.get_mouse_position().x), "my": int(root.get_mouse_position().y)})
	prof_frames = 0
	prof_ms = 0.0
	prof_awake = 0


func sample(sec: int) -> void:
	var now := Time.get_ticks_usec()
	if last_us > 0:
		var ms := (now - last_us) / 1000.0
		times.append(ms)
		var aw := awake()
		awake_sum += aw
		if sec != prof_sec:
			prof_flush()
			prof_sec = sec
		prof_frames += 1
		prof_ms += ms
		prof_awake += aw
	last_us = now


## Endzustand am Fensterende: Daran sieht man, ob beide Stände dieselbe Strecke gemessen haben.
func end_state() -> Dictionary:
	var c: Vector3 = main.squad.selection_center()
	var crowd = main.get("crowd")
	var dead := 0
	var alive := 0
	var police := 0
	var corpses := 0
	if crowd != null:
		corpses = crowd.corpses.size()
		for p in crowd.pedestrians:
			if not is_instance_valid(p):
				continue
			if p.is_dead:
				dead += 1
			else:
				alive += 1
				if p.role == "police":
					police += 1
	# Waffe und Munition je Agent: Sagt, ob in der Szene überhaupt geschossen wurde. Maus: target_info liest den echten Zeiger, der Treiber bewegt ihn nie.
	var squad_state := []
	for a in main.squad.agents:
		var left := 0
		for v in a.ammo.values():
			left += int(v)
		squad_state.append([str(a.weapon_name), bool(a.weapon_drawn), left])
	return {"center": [snappedf(c.x, 0.01), snappedf(c.y, 0.01), snappedf(c.z, 0.01)], "dead": dead, "corpses": corpses, "alive": alive, "police": police,
		"clock": snappedf(float(r.clock), 0.01), "agents": squad_state, "mouse": [int(root.get_mouse_position().x), int(root.get_mouse_position().y)]}


func finish(label: String) -> void:
	prof_flush()
	var sorted := times.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for x in sorted:
		total += x
	var mean := total / n
	var win_ticks := Engine.get_physics_frames() - tick_w0
	var res := {"mean_ms": snappedf(mean, 0.01), "median_ms": snappedf(sorted[n / 2], 0.01), "p95_ms": snappedf(sorted[int(n * 0.95)], 0.01),
		"fps": snappedf(1000.0 / mean, 0.1), "awake": snappedf(float(awake_sum) / n, 0.1), "frames": n,
		"p99_ms": snappedf(sorted[int(n * 0.99)], 0.01), "window_ticks": win_ticks, "window_s": snappedf(total / 1000.0, 0.01),
		"ticks_per_frame": snappedf(float(win_ticks) / n, 0.001), "profile": prof.duplicate(), "end": end_state()}
	results[label] = res
	print("BENCH %-8s %s | Mittel %.2f ms (%.1f FPS) | Median %.2f | p95 %.2f | wach %.1f | p99 %.2f | Ticks/Bild %.3f" % [label, tag, mean, 1000.0 / mean, res["median_ms"], res["p95_ms"], res["awake"], res["p99_ms"], res["ticks_per_frame"]])
	print("BENCHEND %-8s %s | Truppmitte %s | Tote %d (Leichen %d) | lebend %d | Polizei %d | Missionsuhr %.2f s | Fenster %d Ticks in %.2f s | Agenten %s | Maus %s" % [label, tag, str(res["end"]["center"]), res["end"]["dead"], res["end"]["corpses"], res["end"]["alive"], res["end"]["police"], res["end"]["clock"], win_ticks, res["window_s"], str(res["end"]["agents"]), str(res["end"]["mouse"])])
	times.clear()
	awake_sum = 0
	last_us = 0
	prof.clear()
	prof_sec = -1


func _process(_d: float) -> bool:
	frame += 1
	if quit_at > 0:
		return frame >= quit_at
	main = current_scene
	if main == null:
		return false
	r = main.get("mission_runner")
	if r == null or not r.started:
		return false
	match phase:
		0:
			if r.clock > 3.0:
				key(KEY_SPACE)
				phase = 1
		1:
			if not main.camera_rig.cinematic and not main.input_locked:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
				phase = 2
				begin_phase()
				next_click = 1
		2:
			var dt := Engine.get_physics_frames() - tick0
			if dt >= next_click:
				next_click += STREET_CLICK
				var c: Vector3 = main.squad.selection_center()
				var step := c + (Vector3(88, 0, 25) - c).limit_length(25.0)
				var p: Vector2 = main.camera_rig.camera.unproject_position(step)
				click(MOUSE_BUTTON_LEFT, p, true)
				click(MOUSE_BUTTON_LEFT, p, false)
			if dt >= STREET_LEAD:
				if not window_open:
					open_window()
				sample(mini((dt - STREET_LEAD) / TICKS_S, STREET_WINDOW / TICKS_S - 1))
			if dt >= STREET_LEAD + STREET_WINDOW:
				finish("STRASSE")
				phase = 3
				begin_phase()
				placed = false
				next_aim = FIGHT_AIM_FIRST
				next_release = FIGHT_RELEASE_FIRST
		3:
			var dt := Engine.get_physics_frames() - tick0
			if dt >= 1 and not placed:
				placed = true
				var i := 0
				for a in main.squad.agents:
					a.global_position = Vector3(76 + i * 1.5, 0.1, 30)
					i += 1
				main.camera_rig.position = Vector3(82, main.camera_rig.position.y, 28)
				key(KEY_TAB)
			# Dauerfeuer: Ziel = lebende Wache, sonst ein Passant im Bild
			if dt >= next_aim:
				next_aim += FIGHT_AIM
				var target: Node3D = null
				for id in ["210E", "210F", "2110"]:
					var u = r.unit_node(id)
					if u != null and is_instance_valid(u) and not u.is_dead:
						target = u
						break
				if target == null:
					var crowd = main.get("crowd")
					var best := INF
					if crowd != null:
						for w in crowd.awake:
							if is_instance_valid(w) and not w.is_dead and (w as Node3D).global_position.distance_to(Vector3(82, 0, 28)) < best:
								best = (w as Node3D).global_position.distance_to(Vector3(82, 0, 28))
								target = w
				if target != null:
					var p: Vector2 = main.camera_rig.camera.unproject_position(target.global_position + Vector3.UP)
					click(MOUSE_BUTTON_RIGHT, p, true)
			if dt >= next_release:
				next_release += FIGHT_AIM
				click(MOUSE_BUTTON_RIGHT, Vector2.ZERO, false)
			if dt >= FIGHT_LEAD:
				if not window_open:
					open_window()
				sample(mini((dt - FIGHT_LEAD) / TICKS_S, FIGHT_WINDOW / TICKS_S - 1))
			if dt >= FIGHT_LEAD + FIGHT_WINDOW:
				click(MOUSE_BUTTON_RIGHT, Vector2.ZERO, false)
				finish("GEFECHT")
				print("BENCHJSON " + JSON.stringify({"tag": tag, "version": 2, "results": results}))
				quit_at = frame + 5
	return false
