extends Node
## glass_g2_perf.gd – LEISTUNGSPROBE Paket G2 (glass_plan §7.4), Treiber für ug_boot.gd (UG_DRIVER) im freien Spiel auf der kleinen
## Karte, im Fenster, OHNE Aufnahmen (save_png hält Bilder an). Kamera fest über dem Trupp, Zoom 36 (Spielstart), VSync aus.
## Phasen abwechselnd in EINEM Lauf (Läufe gegeneinander streuen ±5 FPS, Memory godot-test-harness):
##   off    = wie Config.CAR_GLASS = false: an jedem Wagen Body.visibility_range_begin = 0 – „Body“ immer, BodyGlass/Cabin/Occ_*
##            hängen per visibility_parent daran und bleiben aus; CarOccupants steht still, Büsten verborgen
##   glass  = Glas und Kabine an, CarOccupants steht still, Büsten verborgen (= SW2_OCCUPANTS=0)
##   occ    = alles an (= SW2_OCCUPANTS=1); der Takt von CarOccupants läuft hier über diesen Treiber mit Stoppuhr (Skriptkosten)
## Ausgabe je Phase „G2P PHASE …“, am Ende „G2P SUMMARY …“ (Mittel über die Wiederholungen) und „G2P DONE“.
## Aufruf (über den Sperr-Läufer, OHNE --headless):
##   UG_MODE=free SW2_CITY_HALF=1 UG_FRAMES=100000 UG_DRIVER=res://tools/glass_tests/glass_g2_perf.gd \
##       python -I <scratchpad>/godot_run.py --timeout 900 -- --path . \
##       --script res://tools/underground_tests/ug_boot.gd

const ORDER := ["off", "glass", "occ", "off", "glass", "occ", "off", "glass", "occ", "off", "glass", "occ"]
const SETTLE := 360
const WARM := 45
const MEASURE := 200
const ZOOM := 36.0

var _main: Node = null
var _frames := 0
var _shown_at := -1
var _phase := -1
var _in_phase := 0
var _t_prev := 0
var _hidden: Array = []
var _occ: Node = null
var _acc := {}       # Phase -> [Summe ms, Bilder, Draw Calls, Primitive, Büsten, im Umkreis, Skript µs]
var _samples: Array = []


func _process(delta: float) -> void:
	_frames += 1
	if _main == null:
		_main = get_tree().current_scene
		return
	if _main.get("_intro") != null or _main.get("camera_rig") == null or _main.get("traffic") == null:
		return
	if _shown_at < 0:
		_shown_at = _frames
		_occ = _main.get("car_occupants")
		print("G2P WORLD frame=%d occupants=%s" % [_frames, _occ != null])
		return
	if _frames - _shown_at < SETTLE:
		return
	if _phase < 0:
		_start()
		return
	var now := Time.get_ticks_usec()
	var name: String = ORDER[_phase]
	var script_us := 0
	if name == "occ" and _occ != null:
		var t0 := Time.get_ticks_usec()
		_occ.call("_process", delta)
		script_us = Time.get_ticks_usec() - t0
	if _in_phase >= WARM:
		var ms := float(now - _t_prev) / 1000.0
		var acc: Array = _acc.get(name, [0.0, 0, 0, 0, 0, 0, 0])
		acc[0] += ms
		acc[1] += 1
		acc[2] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		acc[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		acc[5] += int((_occ.get("stats") as Dictionary).get("in_range", 0)) if _occ != null else 0
		acc[6] += script_us
		_acc[name] = acc
		_samples.append(ms)
	_t_prev = now
	_in_phase += 1
	if _in_phase >= WARM + MEASURE:
		_end_phase()


func _start() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var hud: Variant = _main.get("hud")
	if hud is Object and is_instance_valid(hud):
		(hud as Object).set("visible", false)   # Hud ist eine CanvasLayer
	var rig: Node = _main.get("camera_rig")
	rig.set_process(false)
	var at := Vector3.ZERO
	for agent in _main.get("squad").get("agents"):
		if is_instance_valid(agent):
			at = (agent as Node3D).global_position
			break
	rig.call("set_view", at + Vector3(0.0, 0.6, 0.0), ZOOM, 45.0, 40.0)
	_phase = 0
	_begin_phase()


func _begin_phase() -> void:
	var name: String = ORDER[_phase]
	var glass_on := name != "off"
	var occ_on := name == "occ"
	for root in _vehicle_roots():
		var body := root.get_node_or_null("Body") as GeometryInstance3D
		if body != null and root.get_node_or_null("BodyGlass") != null:
			body.visibility_range_begin = 80.0 if glass_on else 0.0
	if _occ != null:
		# Im Treiber getaktet (Stoppuhr), nie selbst: so zählen die Skriptkosten nur in „occ“
		_occ.process_mode = Node.PROCESS_MODE_DISABLED
	if occ_on:
		for n in _hidden:
			if is_instance_valid(n):
				(n as Node3D).visible = true
		_hidden.clear()
	else:
		for root in _vehicle_roots():
			for child in root.get_children():
				if String(child.name).begins_with("Occ_") and (child as Node3D).visible:
					(child as Node3D).visible = false
					_hidden.append(child)
	_in_phase = 0
	_samples.clear()
	_t_prev = Time.get_ticks_usec()


func _end_phase() -> void:
	var name: String = ORDER[_phase]
	var sorted := _samples.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 0.0
	var mean := 0.0
	for v: float in _samples:
		mean += v
	mean /= maxf(1.0, float(_samples.size()))
	var busts := _count_busts()
	var acc: Array = _acc.get(name, [0.0, 0, 0, 0, 0, 0, 0])
	acc[4] += busts * maxi(_samples.size(), 1)   # je Phase einmal gezählt (nicht je Bild: das kostete selbst Zeit)
	_acc[name] = acc
	print("G2P PHASE %d %-5s mean=%.3f ms median=%.3f p95=%.3f busts=%d" % [_phase, name, mean, median, p95, busts])
	_phase += 1
	if _phase >= ORDER.size():
		_summary()
		return
	_begin_phase()


func _summary() -> void:
	var res := {}
	for name: String in ["off", "glass", "occ"]:
		var a: Array = _acc.get(name, [0.0, 1, 0, 0, 0, 0, 0])
		var n := float(maxi(int(a[1]), 1))
		res[name] = [float(a[0]) / n, float(a[2]) / n, float(a[3]) / n, float(a[4]) / n, float(a[5]) / n, float(a[6]) / n / 1000.0]
		print("G2P SUMMARY %-5s ms=%.3f draws=%.0f prims=%.0f busts=%.1f in_range=%.1f script_ms=%.3f" % [name, res[name][0],
			res[name][1], res[name][2], res[name][3], res[name][4], res[name][5]])
	print("G2P DIFF glass-off=%+.3f ms occ-glass=%+.3f ms occ-off=%+.3f ms (draws %+.0f / %+.0f)" % [
		res["glass"][0] - res["off"][0], res["occ"][0] - res["glass"][0], res["occ"][0] - res["off"][0],
		res["glass"][1] - res["off"][1], res["occ"][1] - res["glass"][1]])
	if _occ != null:
		_occ.process_mode = Node.PROCESS_MODE_INHERIT
		print("G2P STATS %s" % [_occ.get("stats")])
	print("G2P DONE")
	get_tree().quit()


func _vehicle_roots() -> Array:
	var out: Array = []
	for car in _main.get("traffic").get("cars"):
		if is_instance_valid(car.node):
			out.append(car.node)
	var drones: Variant = _main.get("police_drones").get("drones") if _main.get("police_drones") != null else null
	if drones is Array:
		for d in drones:
			if is_instance_valid(d.node):
				var hull: Node = (d.node as Node).get_node_or_null("Hull")
				if hull != null:
					out.append(hull)
	return out


func _count_busts() -> int:
	var n := 0
	for root in _vehicle_roots():
		for child in root.get_children():
			if String(child.name).begins_with("Occ_") and (child as Node3D).visible and (root as Node3D).is_visible_in_tree():
				n += 1
	return n
