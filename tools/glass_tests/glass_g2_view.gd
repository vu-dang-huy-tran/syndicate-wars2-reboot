extends Node
## glass_g2_view.gd – FENSTERLAUF Paket G2 „Insassen-Büsten“ (glass_plan §7.3–7.5), Treiber für ug_boot.gd (UG_DRIVER) im
## freien Spiel auf der kleinen Karte. Macht die Kontrollbilder mit der echten Renderkette (Nacht, Umriss, Palette):
##   g2_traffic_z20 / g2_traffic_z36   ein fahrender Wagen mit gedachten Mitfahrern (Kamera folgt ihm), Zoom 20 und 36
##   g2_police_2 / g2_police_1         Streifenwagen angehalten, Besatzung crews.register(car, "car", 2) -> 2 Büsten; nach
##                                     crews.deploy(…, 1, "scene") steht einer draußen -> 1 Büste
##   g2_sedan_4_z14 / g2_sedan_4_z20   die vier Agenten steigen in eine abgestellte Limousine (vehicle_control._embark) -> 4 Büsten
## Protokoll „G2V …“ je Schritt (Büsten je Wagen, Besatzung), am Ende „G2V DONE fails=N“ und quit.
## Aufruf (über den Sperr-Läufer, OHNE --headless):
##   UG_MODE=free SW2_CITY_HALF=1 UG_FRAMES=100000 UG_DRIVER=res://tools/glass_tests/glass_g2_view.gd GLASS_SHOTS=<Ordner> \
##       python -I <scratchpad>/godot_run.py --timeout 900 -- --path . \
##       --script res://tools/underground_tests/ug_boot.gd

const PITCH := 40.0
const YAW := 45.0
const SETTLE := 150          # Bilder nach dem Ladeschirm, bevor es losgeht
const SHOT_WAIT := 40        # Bilder nach dem Kameraschwenk bis zur Aufnahme (Takt 0,25 s + Büstenbau)

var _main: Node = null
var _out := ""
var _frames := 0
var _shown_at := -1
var _step := 0
var _wait := 0
var _fails := 0
var _follow = null           # Car, dem die Kamera folgt
var _zoom := 20.0
var _police = null
var _sedan = null
var _deployed := false
var _t_step := 0


func _ready() -> void:
	_out = OS.get_environment("GLASS_SHOTS").strip_edges()
	if _out != "" and not _out.ends_with("/"):
		_out += "/"
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)


func _process(_delta: float) -> void:
	_frames += 1
	if _main == null:
		_main = get_tree().current_scene
		return
	if _main.get("_intro") != null or _main.get("camera_rig") == null or _main.get("traffic") == null:
		return
	if _shown_at < 0:
		_shown_at = _frames
		print("G2V WORLD frame=%d occupants=%s" % [_frames, _main.get("car_occupants") != null])
		return
	if _frames - _shown_at < SETTLE:
		return
	if _follow != null and is_instance_valid(_follow.node):
		_aim(_follow.node.global_position + Vector3(0.0, 0.6, 0.0), _zoom)
	if _wait > 0:
		_wait -= 1
		return
	_t_step += 1
	match _step:
		0:
			_setup_view()
			_step = 1
		1:   # fahrender Wagen mit Mitfahrern
			_follow = _pick_traffic()
			if _follow == null:
				_fail("no moving traffic car near the camera")
				_step = 5
				return
			_zoom = 20.0
			_wait = SHOT_WAIT
			_step = 2
		2:
			_report_car("traffic", _follow)
			_shot("g2_traffic_z20")
			_zoom = 36.0
			_wait = SHOT_WAIT
			_step = 3
		3:
			_shot("g2_traffic_z36")
			_report_area(_follow.node.global_position, 40.0)
			_follow = null
			_step = 5
		5:   # Streifenwagen anhalten, Besatzung 2
			_police = _pick_police()
			if _police == null:
				_fail("no police car")
				_step = 10
				return
			_follow = _police
			_zoom = 16.0
			_t_step = 0
			_step = 6
		6:
			var traffic: Node = _main.get("traffic")
			traffic.call("wake_car", _police, 30.0)
			traffic.call("halt", _police, 40.0)
			if float(_police.speed) < 0.5 or _t_step > 600:
				var crews: Node = _main.get("police_crews")
				if crews == null:
					_fail("no PoliceCrews node")
					_step = 10
					return
				crews.call("register", _police, "car", 2)
				print("G2V POLICE %s speed=%.2f crew=%s" % [_police.node.name, float(_police.speed), crews.call("crew_info", _police)])
				_wait = SHOT_WAIT
				_step = 7
		7:
			var n := _busts(_police.node)
			print("G2V POLICE busts=%s (soll 2 auf Platz 0, 1)" % [n])
			if n != [0, 1]:
				_fail("police busts %s != [0, 1]" % [n])
			_shot("g2_police_2")
			var crews: Node = _main.get("police_crews")
			var got := int(crews.call("deploy", _police, {}, (_police.node as Node3D).global_position, 1, "scene"))
			print("G2V POLICE deploy=%d info=%s" % [got, crews.call("crew_info", _police)])
			if got != 1:
				_fail("deploy returned %d" % got)
			_t_step = 0
			_step = 8
		8:   # warten, bis die Figur an der Tür steht und die Büste weg ist
			var n := _busts(_police.node)
			if n.size() <= 1 or _t_step > 400:
				_wait = 45
				_step = 9
		9:
			var n := _busts(_police.node)
			var crews: Node = _main.get("police_crews")
			print("G2V POLICE after deploy busts=%s info=%s (soll [0])" % [n, crews.call("crew_info", _police)])
			if n != [0]:
				_fail("police busts after deploy %s != [0]" % [n])
			_shot("g2_police_1")
			_follow = null
			_step = 10
		10:  # vier Agenten in eine abgestellte Limousine
			_sedan = _pick_sedan()
			if _sedan == null:
				_fail("no sedan")
				_step = 20
				return
			var vc: Node = _main.get("vehicle_control")
			var squad: Node = _main.get("squad")
			for agent in squad.get("agents"):
				vc.call("_embark", agent, _sedan)
			print("G2V SEDAN %s model occupants=%d" % [_sedan.node.name, (_sedan.occupants as Array).size()])
			_follow = _sedan
			_zoom = 14.0
			_wait = SHOT_WAIT
			_step = 11
		11:
			var n := _busts(_sedan.node)
			print("G2V SEDAN busts=%s (soll [0, 1, 2, 3])" % [n])
			if n != [0, 1, 2, 3]:
				_fail("sedan busts %s" % [n])
			_report_car("sedan", _sedan)
			_shot("g2_sedan_4_z14")
			_zoom = 20.0
			_wait = SHOT_WAIT
			_step = 12
		12:
			_shot("g2_sedan_4_z20")
			_step = 20
		20:
			var occ: Node = _main.get("car_occupants")
			print("G2V STATS %s" % [occ.get("stats") if occ != null else {}])
			print("G2V DONE fails=%d" % _fails)
			get_tree().quit()
			_step = 99


func _fail(msg: String) -> void:
	_fails += 1
	print("G2V FAIL ", msg)


func _setup_view() -> void:
	var hud: Variant = _main.get("hud")
	if hud is Object and is_instance_valid(hud):
		(hud as Object).set("visible", false)   # Hud ist eine CanvasLayer
	var rig: Node = _main.get("camera_rig")
	rig.set_process(false)


func _aim(pivot: Vector3, zoom: float) -> void:
	var rig: Node = _main.get("camera_rig")
	rig.call("set_view", pivot, zoom, YAW, PITCH)


func _shot(label: String) -> void:
	if _out == "":
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out + label + ".png")
	print("G2V SHOT ", label)


func _agent_pos() -> Vector3:
	var squad: Node = _main.get("squad")
	for agent in squad.get("agents"):
		if is_instance_valid(agent):
			return (agent as Node3D).global_position
	return Vector3.ZERO


## Plätze mit sichtbarer Büste
func _busts(node: Node3D) -> Array:
	var out: Array = []
	for i in 8:
		var occ := node.get_node_or_null("Occ_%d" % i) as Node3D
		if occ != null and occ.visible:
			out.append(i)
	return out


## Fahrender Bodenwagen nahe am Trupp mit möglichst vielen Büsten (gedachte Mitfahrer)
func _pick_traffic():
	var at := _agent_pos()
	var best = null
	var best_score := -INF
	for car in _main.get("traffic").get("cars"):
		if car.flyer or car.parked or not car.node.visible or float(car.speed) < 2.0 or car.node.has_meta("charred"):
			continue
		var d := (car.node as Node3D).global_position.distance_to(at)
		if d > 70.0 or String(car.type_name) in ["police", "van", "fire", "garbage"]:
			continue
		var score := float(_busts(car.node).size()) * 30.0 - d
		if score > best_score:
			best_score = score
			best = car
	return best


## Frischer Streifenwagen (eine schon eingesetzte Besatzung nimmt register(…, 2) nicht mehr an): abgestellt auf der Spur eines
## fahrenden Wagens nahe am Trupp, 14 m hinter ihm
func _pick_police():
	var lane = _pick_traffic()
	if lane == null:
		return null
	var pos: Vector3 = (lane.node as Node3D).global_position - Vector3(lane.heading.x, 0.0, lane.heading.z).normalized() * 14.0
	return _main.get("traffic").call("spawn_type_at", "police", pos, true)


func _pick_sedan():
	var at := _agent_pos()
	var best = null
	var best_d := INF
	for car in _main.get("traffic").get("cars"):
		if not car.parked or String(car.type_name) != "sedan" or not car.node.visible or car.node.has_meta("charred") \
				or float(car.health) <= 0.0:
			continue
		var d := (car.node as Node3D).global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = car
	if best != null:
		return best
	return _main.get("traffic").call("spawn_type_at", "sedan", at + Vector3(4.0, 0.0, 0.0), true)


func _report_car(label: String, car) -> void:
	var looks := PackedStringArray()
	for i in _busts(car.node):
		var occ := car.node.get_node("Occ_%d" % i) as Node3D
		var look: Dictionary = occ.get_meta("occ_look") if occ.has_meta("occ_look") else {}
		looks.append("%d:%s%s" % [i, look.get("role", "?"), "(f)" if bool(look.get("female", false)) else ""])
	print("G2V CAR %s %s type=%s busts=%s" % [label, car.node.name, car.type_name, " ".join(looks)])


func _report_area(center: Vector3, radius: float) -> void:
	var lines := PackedStringArray()
	for car in _main.get("traffic").get("cars"):
		if not car.node.visible or (car.node as Node3D).global_position.distance_to(center) > radius:
			continue
		lines.append("%s:%d" % [car.type_name, _busts(car.node).size()])
	print("G2V AREA %s" % " ".join(lines))
