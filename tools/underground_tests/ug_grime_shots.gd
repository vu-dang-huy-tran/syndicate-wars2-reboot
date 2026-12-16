extends Node
## ug_grime_shots.gd – BILDER für den Verfall unter Tage / auf Brücken / in Etagen (2026-11-30, Nutzer: „Tunnel, Etagen, Brücken
## sehen viel zu clean aus“). Testtreiber für ug_boot.gd im FREIEN SPIEL (UG_MODE=free): sucht einen Tunnel mit Keller-Ende,
## fährt Agent 0 über die echte Aufzugstafel nach B1 dieses Hauses (Bild Keller, Bild Tunnel mit Kamera auf der Röhre), dann
## auf Etage 1 (Bild Etage) und richtet zuletzt die Kamera auf eine Brücke (Bild Brücke). Bilder nach SHOT_DIR (Pflicht).
## Aufruf (Git-Bash, im FENSTER – nicht headless, nie zwei Godot gleichzeitig):
##   SHOT_DIR=<ordner> UG_MODE=free SW2_CITY_HALF=2 UG_DRIVER=res://tools/underground_tests/ug_grime_shots.gd UG_FRAMES=200000 \
##     <godot> --path <projekt> --script res://tools/underground_tests/ug_boot.gd
## Ausgabe: „UG_GRIME …“, zuletzt „UG_GRIME DONE shots=n“.

const B1 := 28
const SETTLE := 90
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
## Stadtteil-Stile in der Reihenfolge, in der ein Tunnel bevorzugt wird (UG_GRIME_STYLE=n erzwingt einen): Slums, Industrie,
## Vergnügen, Tempel, Wohnen, Arena, Zentrum, Regierung, Finanz – je eigener Look (Nutzer 2026-11-30: „je nach District“)
const STYLE_ORDER := [1, 2, 3, 7, 6, 4, 5, 9, 8]
const MAX_BRIDGES := 5
## STIL-REIHE (UG_GRIME_ALL=1): dieselbe Stelle in allen neun Stadtteil-Looks – die Stadtteil-Karte (sw2_district_a/b/c) wird
## dafür durch ein Texel mit dem Profil des Stils ersetzt (wie DistrictDecay.publish, nur eine Farbe für die ganze Welt).
const ALL_STYLES := [1, 2, 3, 4, 5, 6, 7, 8, 9]

var _main: Node
var _bi: Object
var _ec: Object
var _pass: Object
var _rig: Object
var _agent: Node3D
var _house: Object
var _tunnel: Dictionary = {}
var _bridge: Dictionary = {}
var _bridges: Array = []      # [info, style] je Stadtteil höchstens eine
var _bridge_i := 0
var _all := false
var _style_i := 0
var _keep: Array = []         # erzwungene Karten-Texturen am Leben halten
var _state := "wait"
var _frames := 0
var _arrived := {}
var _shot_dir := ""
var _shots := 0
var _pin := Vector3.ZERO


func _say(text: String) -> void:
	print("UG_GRIME " + text)


func _goto(state: String) -> void:
	_state = state
	_frames = 0


func _ready() -> void:
	_shot_dir = OS.get_environment("SHOT_DIR")
	_all = OS.get_environment("UG_GRIME_ALL") == "1"


## Ganze Welt auf das Profil eines Stils stellen (Shader-Globals), Rückgabe: Name des Profils
func _force_style(style: int) -> String:
	var key := ""
	for k: String in DistrictDecay.PROFILES:
		if int((DistrictDecay.PROFILES[k] as Dictionary).get("style", 0)) == style:
			key = k
	var p: Dictionary = DistrictDecay.profile(key)
	var a := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var b := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var c := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	a.set_pixel(0, 0, Color(p["decay"] / 2.0, p["rust"] / 2.0, p["moss"] / 2.0, p["soot"] / 2.0))
	b.set_pixel(0, 0, Color(p["graffiti"] / 2.0, p["litter"] / 2.0, p["boards"] / 2.0, p["cracks"] / 2.0))
	c.set_pixel(0, 0, Color(float(style * 16) / 255.0, p["windows"] / 2.0, p["roads"] / 2.0, 0.0))
	var ta := ImageTexture.create_from_image(a)
	var tb := ImageTexture.create_from_image(b)
	var tc := ImageTexture.create_from_image(c)
	RenderingServer.global_shader_parameter_set("sw2_district_a", ta)
	RenderingServer.global_shader_parameter_set("sw2_district_b", tb)
	RenderingServer.global_shader_parameter_set("sw2_district_c", tc)
	RenderingServer.global_shader_parameter_set("sw2_district_grid", Vector4(-20000.0, -20000.0, 40000.0, 40000.0))
	_keep = [ta, tb, tc]
	return key


func _physics_process(_delta: float) -> void:
	_frames += 1
	match _state:
		"wait":
			_wait_world()
		"pin":
			_pin_agent()
		"ride_b1":
			if _arrived.has(B1) and _frames > 1:
				_goto("at_b1")
			elif _frames > 900:
				_fail("ride to B1")
		"at_b1":
			if _frames == SETTLE:
				_shoot("basement")
				var pts: Variant = _tunnel.get("pts")
				if pts != null and (pts as Array).size() > 0:
					var mid: Vector3 = (pts as Array)[(pts as Array).size() / 2]
					_rig.call("focus_on", mid)
				_goto("tunnel")
		"tunnel":
			if _frames == SETTLE:
				_shoot("tunnel")
				_rig.call("zoom_by", -8.0)
			elif _frames == SETTLE * 2:
				_shoot("tunnel_near")
				if _all:
					_style_i = 0
					_goto("tunnel_styles")
				else:
					_start_ride(1, "ride_f1")
		"tunnel_styles":
			if _style_i >= ALL_STYLES.size():
				_start_ride(1, "ride_f1")
			elif _frames == 1:
				_say("style %d = %s" % [ALL_STYLES[_style_i], _force_style(ALL_STYLES[_style_i])])
			elif _frames == 12:
				_shoot("tunnel_s%d" % ALL_STYLES[_style_i])
				_style_i += 1
				_frames = 0
		"ride_f1":
			if _arrived.has(1):
				_goto("at_f1")
			elif _frames > 900:
				_fail("ride to floor 1")
		"at_f1":
			if _frames == SETTLE:
				_rig.call("focus_on", _agent.global_position)
			elif _frames == SETTLE * 2:
				_shoot("floor")
				_style_i = 0
				_goto("floor_styles" if _all else "bridge")
		"floor_styles":
			if _style_i >= ALL_STYLES.size():
				_goto("bridge")
			elif _frames == 1:
				_force_style(ALL_STYLES[_style_i])
			elif _frames == 12:
				_shoot("floor_s%d" % ALL_STYLES[_style_i])
				_style_i += 1
				_frames = 0
		"bridge":
			if _bridge_i >= _bridges.size():
				_style_i = 0
				_goto("kiosk_real" if not _all else "done_now")
			elif _frames == 1:
				_bridge = _bridges[_bridge_i][0]
				_bridge_view(15.0)
			elif _frames == SETTLE:
				_shoot("bridge_style%d" % int(_bridges[_bridge_i][1]))
				if _all:
					_style_i = 0
					_goto("bridge_styles")
				else:
					_bridge_i += 1
					_frames = 0
		"kiosk_styles":
			_kiosk_styles()
		"kiosk_real":
			_kiosk_real()
		"done_now":
			_say("DONE shots=%d" % _shots)
			get_tree().quit(0)
		"bridge_styles":
			if _style_i >= ALL_STYLES.size():
				_bridge_i = _bridges.size()
				_style_i = 0
				_goto("kiosk_styles")
			elif _frames == 1:
				_force_style(ALL_STYLES[_style_i])
			elif _frames == 12:
				_shoot("bridge_s%d" % ALL_STYLES[_style_i])
				_style_i += 1
				_frames = 0


## Brücke: Regie-Kamera (begin_cinematic/set_view) mit dem Pivot AUF dem Deck – sonst schneidet das 13-m-Sichtband der
## Spielkamera die Brücke oben ab (Bild 1 dieses Treibers zeigte nur die Straße).
func _bridge_view(zoom: float) -> void:
	var pts: Variant = _bridge.get("pts")
	if pts == null or (pts as Array).is_empty():
		return
	var mid: Vector3 = (pts as Array)[(pts as Array).size() / 2]
	var floor_y := float(((_bridge["ends"] as Array)[0] as Dictionary).get("floor_y", mid.y))
	_rig.call("begin_cinematic")
	_rig.call("set_view", Vector3(mid.x, floor_y, mid.z), zoom, float(_rig.get("rotation_degrees").y) + 35.0,
		float(_rig.get("pitch_deg")))


## Kiosk-Eingang: Regie-Kamera nah an der ersten Kiosktür, dieselbe Stelle in allen Stilen. Die LICHTFARBE eines Kiosks steht
## beim Bau fest (DistrictDecay.light_tones) – in dieser Reihe wechselt nur das Material, nicht das Leuchten.
func _kiosk_styles() -> void:
	var doors: Array = _pass.call("all_entrances")
	if doors.is_empty() or _style_i >= ALL_STYLES.size():
		_say("DONE shots=%d" % _shots)
		get_tree().quit(0)
		return
	if _frames == 1:
		_force_style(ALL_STYLES[_style_i])
		var door: Vector3 = doors[0]
		_rig.call("begin_cinematic")
		_rig.call("set_view", door + Vector3(0.0, 1.2, 0.0), 11.0, float(_rig.get("rotation_degrees").y), float(_rig.get("pitch_deg")))
	elif _frames == 12:
		_shoot("kiosk_s%d" % ALL_STYLES[_style_i])
		_style_i += 1
		_frames = 0


## Kiosks in ihren ECHTEN Stadtteilen (Lichtfarbe wie gebaut), je Stil einer, höchstens 9
var _kiosk_list: Array = []


func _kiosk_real() -> void:
	if _kiosk_list.is_empty() and _frames == 1:
		var seen := {}
		for door: Vector3 in _pass.call("all_entrances"):
			var st := int(DistrictDecay.profile_at(door).get("style", 0))
			if not seen.has(st):
				seen[st] = true
				_kiosk_list.append([door, st])
		_say("kiosk styles %s" % str(seen.keys()))
	if _style_i >= _kiosk_list.size():
		_goto("done_now")
		return
	if _frames == 2:
		var door: Vector3 = _kiosk_list[_style_i][0]
		_rig.call("begin_cinematic")
		_rig.call("set_view", door + Vector3(0.0, 1.2, 0.0), 13.0, float(_rig.get("rotation_degrees").y), float(_rig.get("pitch_deg")))
	elif _frames == 40:
		_shoot("kiosk_real_style%d" % int(_kiosk_list[_style_i][1]))
		_style_i += 1
		_frames = 1


func _fail(what: String) -> void:
	_say("FAIL " + what)
	_say("DONE shots=%d" % _shots)
	get_tree().quit(1)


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
	if ((squad as Object).get("agents") as Array).is_empty():
		return
	if _main.get("_intro") != null and _frames < 2400:
		return
	_bi = interiors
	_ec = _main.get("elevator_control")
	_pass = _main.get("passages")
	_rig = _main.get("camera_rig")
	if _pass == null:
		_fail("main.passages")
		return
	var want := int(OS.get_environment("UG_GRIME_STYLE")) if OS.get_environment("UG_GRIME_STYLE") != "" else -1
	var tunnels := {}    # Stil -> info
	var bridge_styles := {}
	for id: String in _pass.call("passage_ids"):
		var info: Dictionary = _pass.call("info", id)
		if info.is_empty() or bool(info.get("destroyed", false)):
			continue
		var ends: Array = info["ends"]
		if ends.size() != 2 or (ends[0] as Dictionary)["entry"] == null:
			continue
		var lv := int((ends[0] as Dictionary)["level"])
		var pts: Array = info["pts"]
		var mid: Vector3 = pts[pts.size() / 2] if not pts.is_empty() else Vector3.ZERO
		var style := int(DistrictDecay.profile_at(mid).get("style", 0))
		if lv == B1:
			if not tunnels.has(style):
				tunnels[style] = info
		elif lv >= 2 and lv < B1 and not bridge_styles.has(style) and _bridges.size() < MAX_BRIDGES:
			bridge_styles[style] = true
			_bridges.append([info, style])
	_say("tunnel styles %s, bridge styles %s" % [str(tunnels.keys()), str(bridge_styles.keys())])
	var order: Array = [want] if want >= 0 else []
	order.append_array(STYLE_ORDER)
	order.append(0)
	for st: int in order:
		if tunnels.has(st):
			_tunnel = tunnels[st]
			_say("tunnel in style %d" % st)
			break
	_say("passages %s tunnel %s bridges %d" % [str(_pass.call("stats")), str(_tunnel.get("id", "-")), _bridges.size()])
	if _tunnel.is_empty():
		_fail("no tunnel with B1 end")
		return
	_house = (_tunnel["ends"][0] as Dictionary)["entry"]
	_bi.connect("floor_changed", _on_floor_changed)
	_agent = ((squad as Object).get("agents") as Array)[0]
	(squad as Object).call("select", 0)
	_pin = _bi.call("lift_spot", _house, 0)
	_agent.global_position = _pin + Vector3(0.0, 0.05, 0.0)
	_agent.set("velocity", Vector3.ZERO)
	_agent.call("move_to", _pin)
	_goto("pin")


func _pin_agent() -> void:
	var ready: bool = int(_bi.call("floor_of", _agent)) == 0 and _bi.call("building_of", _agent) == _house
	if not ready or _frames < 30:
		if _frames > 600:
			_fail("agent on ground floor")
			return
		_agent.global_position = _pin + Vector3(0.0, 0.05, 0.0)
		_agent.set("velocity", Vector3.ZERO)
		return
	_start_ride(B1, "ride_b1")


func _start_ride(level: int, next: String) -> void:
	_arrived.erase(level)
	var picker: Object = _ec.get("floor_picker")
	_ec.call("open_picker")
	if picker == null or not bool(picker.get("visible")):
		_fail("picker opens")
		return
	var stops: Array = picker.get("_stops")
	var items: Array = picker.get("_items")
	var index := stops.find(level)
	if index < 0 or index >= items.size() or items[index] == null:
		_fail("picker tile %d (stops %s)" % [level, str(stops)])
		return
	(items[index] as Button).pressed.emit()
	_goto(next)


func _on_floor_changed(walker: Node3D, _entry, level: int) -> void:
	if walker == _agent:
		_arrived[level] = true


func _shoot(tag: String) -> void:
	if _shot_dir == "":
		return
	var img := get_viewport().get_texture().get_image()
	var path := _shot_dir.path_join("grime_%s.png" % tag)
	img.save_png(path)
	_shots += 1
	_say("shot %s" % path)
