extends SceneTree
## PERFPLAY: ec01, Sequenz überspringen, Trupp per Klick Richtung Safehouse schicken (Kamera folgt), danach das Gefecht.
## Misst je Fenster (ab "frei"): Bildzeit, Physik-/Prozesszeit, wache Figuren und die Stoppuhren aller instrumentierten Hooks.
const PC = preload("res://perf_counters.gd")
var main = null
var r = null
var frame := 0
var phase := 0
var t_phase := 0
var win_t0 := 0
var win_f0 := 0
var win := 0
var quit_at := -1


func _initialize() -> void:
	Engine.set_meta("sw2_session", {"mode": "mission", "path": "res://missions/ec01_welcome_to_eurocorp.json", "from_editor": true})
	change_scene_to_file("res://node_3d.tscn")


func click(b: MouseButton, p: Vector2, dbl := false) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.position = p
		e.global_position = p
		e.pressed = down
		e.double_click = dbl and down
		Input.parse_input_event(e)


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)


func report(label: String) -> void:
	var frames := frame - win_f0
	var ms := (Time.get_ticks_usec() - win_t0) / 1000.0
	var awake := 0
	var crowd = main.get("crowd")
	if crowd != null and crowd.get("awake") != null:
		awake = crowd.awake.size()
	print("=== FENSTER %s: %d Bilder, %.2f ms/Bild (%.0f FPS), wach %d" % [label, frames, ms / frames, 1000.0 * frames / ms, awake])
	var rows: Array = []
	var total := 0.0
	for k in PC.t:
		var per := float(PC.t[k]) / 1000.0 / frames
		total += per
		rows.append([per, k, float(PC.n[k]) / frames])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("    Summe aller Hooks %.2f ms/Bild (verschachtelt teils doppelt)" % total)
	for i in mini(28, rows.size()):
		print("    %7.3f ms  %6.1f Aufrufe/Bild  %s" % [rows[i][0], rows[i][2], rows[i][1]])


## Alte gegen neue Strahlsuche: dieselben Strahlen, gleiches Objekt und gleicher Abstand?
func compare_trace() -> void:
	var props = main.combat.destruction.props
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var same := 0
	var hits := 0
	var diff := 0
	var us_old := 0
	var us_new := 0
	var spots: Array[Vector3] = [main.camera_rig.camera.global_position, main.squad.selection_center(), Vector3(-88, 0, 186), Vector3(95, 0, 26), Vector3(20, 0, 70)]
	for i in 3000:
		var base: Vector3 = spots[i % spots.size()]
		var from := base + Vector3(rng.randf_range(-30, 30), rng.randf_range(0.3, 2.0), rng.randf_range(-30, 30))
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.15, 0.05), rng.randf_range(-1, 1)).normalized()
		if i % 3 == 0:
			from = main.camera_rig.camera.global_position + Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
			dir = Vector3(rng.randf_range(-0.6, 0.6), -1.0, rng.randf_range(-0.6, 0.6)).normalized()
		var dist := rng.randf_range(5.0, 90.0)
		var t := Time.get_ticks_usec()
		var box: AABB = main.combat.hover_box() if i % 2 == 0 else AABB()
		var a: Dictionary = props.trace_old(from, dir, dist, box)
		us_old += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		var b: Dictionary = props.trace(from, dir, dist, box)
		us_new += Time.get_ticks_usec() - t
		if a.is_empty() and b.is_empty():
			same += 1
		elif not a.is_empty() and not b.is_empty() and a["prop"] == b["prop"] and absf(float(a["distance"]) - float(b["distance"])) < 0.0001:
			same += 1
			hits += 1
		else:
			diff += 1
			if diff <= 5:
				print("    ABWEICHUNG alt %s / neu %s" % [str(a.get("distance", "-")), str(b.get("distance", "-"))])
	print("=== TRACE-VERGLEICH: %d Strahlen, gleich %d (davon Treffer %d), abweichend %d | alt %.1f µs, neu %.1f µs je Strahl | Rasterzellen %d" % [3000, same, hits, diff, us_old / 3000.0, us_new / 3000.0, props.grid_size()])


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
				t_phase = frame
		2:
			var dt := frame - t_phase
			if dt % 100 == 1:
				var c: Vector3 = main.squad.selection_center()
				var step := c + (Vector3(88, 0, 25) - c).limit_length(25.0)
				click(MOUSE_BUTTON_LEFT, main.camera_rig.camera.unproject_position(step))
			if dt == 300:
				PC.reset()
				win_t0 = Time.get_ticks_usec()
				win_f0 = frame
			if dt == 300 + 1500:
				report("STRASSE (Trupp läuft, Kamera folgt)")
				phase = 3
				t_phase = frame
		3:
			# Gefecht: Agenten feuern auf die Wachen (Regie: direkt hinstellen, damit es schnell geht)
			var dt := frame - t_phase
			if dt == 1:
				var i := 0
				for a in main.squad.agents:
					a.global_position = Vector3(76 + i * 1.5, 0.1, 30)
					i += 1
				main.camera_rig.position = Vector3(82, main.camera_rig.position.y, 28)
			if dt % 20 == 5:
				for id in ["210E", "210F", "2110"]:
					var u = r.unit_node(id)
					if u != null and is_instance_valid(u) and not u.is_dead:
						var p: Vector2 = main.camera_rig.camera.unproject_position((u as Node3D).global_position + Vector3.UP)
						var e := InputEventMouseButton.new()
						e.button_index = MOUSE_BUTTON_RIGHT
						e.position = p
						e.global_position = p
						e.pressed = true
						Input.parse_input_event(e)
						break
			if dt % 20 == 15:
				var e2 := InputEventMouseButton.new()
				e2.button_index = MOUSE_BUTTON_RIGHT
				e2.pressed = false
				Input.parse_input_event(e2)
			if dt == 60:
				PC.reset()
				win_t0 = Time.get_ticks_usec()
				win_f0 = frame
			if dt == 60 + 900:
				report("GEFECHT/NACHHER am Safehouse")
				compare_trace()
				quit_at = frame + 10
	return false
