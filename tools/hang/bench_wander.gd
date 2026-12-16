extends SceneTree
## BENCH (feste Vergleichsmessung): ec01, Sequenz überspringen, VSync aus, Fenster 1600x900.
##   STRASSE: Trupp läuft per Klick Richtung Safehouse, Kamera folgt (1500 Bilder Messfenster nach 300 Bildern Anlauf)
##   GEFECHT: Trupp am Safehouse, Rechtsklick-Dauerfeuer erst auf die Wachen, dann auf Passanten im Bild (Panik, Polizei) – 1200 Bilder
## Ausgabe: BENCH-Zeilen (Mittel, Median, p95, FPS, wache Figuren) und eine JSON-Zeile für die Auswertung.
var main = null
var r = null
var frame := 0
var phase := 0
var t_phase := 0
var times: Array[float] = []
var awake_sum := 0
var last_us := 0
var quit_at := -1
var results := {}
var tag := ""


func _initialize() -> void:
	tag = OS.get_environment("BENCH_TAG")
	seed(int(OS.get_environment("BENCH_SEED")) if OS.get_environment("BENCH_SEED") != "" else 4711)   # globaler Zufall fest: Streuung, Panik, Polizei würfeln in jedem Lauf gleich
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


func sample() -> void:
	var now := Time.get_ticks_usec()
	if last_us > 0:
		times.append((now - last_us) / 1000.0)
		awake_sum += awake()
	last_us = now


func finish(label: String) -> void:
	var sorted := times.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for x in sorted:
		total += x
	var mean := total / n
	var res := {"mean_ms": snappedf(mean, 0.01), "median_ms": snappedf(sorted[n / 2], 0.01), "p95_ms": snappedf(sorted[int(n * 0.95)], 0.01),
		"fps": snappedf(1000.0 / mean, 0.1), "awake": snappedf(float(awake_sum) / n, 0.1), "frames": n}
	results[label] = res
	print("BENCH %-8s %s | Mittel %.2f ms (%.1f FPS) | Median %.2f | p95 %.2f | wach %.1f" % [label, tag, mean, 1000.0 / mean, res["median_ms"], res["p95_ms"], res["awake"]])
	times.clear()
	awake_sum = 0
	last_us = 0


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
	# Hänger-Suche: Kamera springt zufällig über die Karte, damit andere Stadtteile aufwachen (wie eine echte Maus am Bildrand)
	if phase >= 2 and frame % 150 == 0:
		main.camera_rig.position = Vector3(randf_range(-260.0, 260.0), main.camera_rig.position.y, randf_range(-260.0, 260.0))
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
				var p: Vector2 = main.camera_rig.camera.unproject_position(step)
				click(MOUSE_BUTTON_LEFT, p, true)
				click(MOUSE_BUTTON_LEFT, p, false)
			if dt > 300:
				sample()
			if dt == 300 + 1500:
				finish("STRASSE")
				phase = 3
				t_phase = frame
		3:
			var dt := frame - t_phase
			if dt == 1:
				var i := 0
				for a in main.squad.agents:
					a.global_position = Vector3(76 + i * 1.5, 0.1, 30)
					i += 1
				main.camera_rig.position = Vector3(82, main.camera_rig.position.y, 28)
				key(KEY_TAB)
			# Dauerfeuer: Ziel = lebende Wache, sonst ein Passant im Bild (wechselt alle 60 Bilder)
			if dt % 30 == 2:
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
			if dt % 30 == 26:
				click(MOUSE_BUTTON_RIGHT, Vector2.ZERO, false)
			if dt > 120:
				sample()
			if dt == 120 + 1200:
				click(MOUSE_BUTTON_RIGHT, Vector2.ZERO, false)
				finish("GEFECHT")
				print("BENCHJSON " + JSON.stringify({"tag": tag, "results": results}))
				quit_at = frame + 5
	return false
