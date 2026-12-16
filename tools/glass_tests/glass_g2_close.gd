extends Node
## glass_g2_close.gd – FENSTERLAUF Paket G2 in RUHE (kleines Szenario statt Stadt): Nahaufnahmen der Insassen-Büsten mit der echten
## Renderkette. Mission = Kopie der Glas-Probe (eine Straße, keine Passanten, kein Verkehr, Polizei an), Treiber für ug_boot.gd.
## Der Treiber stellt selbst Wagen auf die Straße (traffic.spawn_type_at, quer zur Kamera ausgerichtet):
##   Streife   abgestellt, crews.register(car, "car", 2) -> 2 Büsten (Uniform); nach crews.deploy(…, 1, "scene") -> 1
##   Limousine abgestellt, die vier Agenten steigen ein (vehicle_control._embark) -> 4 Büsten im Agentenlook
##   Limousine + Taxi im Verkehr (nicht abgestellt, angehalten) -> gedachte Mitfahrer aus der Saat
## Bilder (GLASS_SHOTS): g2c_police_2_z14, g2c_police_1_z14, g2c_agents_z14, g2c_agents_z20, g2c_agents_z36, g2c_traffic_z14,
## g2c_row_z20 (alle nebeneinander), g2c_row_z36, g2c_row_y225 (andere Seite), g2c_agents_noglass (Kontrolle: BodyGlass aus).
## Aufruf: UG_MISSION=<…/g2_mission.json> UG_FRAMES=100000 UG_DRIVER=res://tools/glass_tests/glass_g2_close.gd GLASS_SHOTS=<Ordner>
##   python -I <scratchpad>/godot_run.py --timeout 900 -- --path <Projekt> --script res://tools/underground_tests/ug_boot.gd

const SETTLE := 120
const WAIT := 40
const ROW_Z := 1.5

var _main: Node = null
var _out := ""
var _f := 0
var _shown := -1
var _step := 0
var _wait := 0
var _fails := 0
var _police = null
var _agents_car = null
var _traffic_cars: Array = []
var _view := [Vector3.ZERO, 14.0, 45.0]


func _ready() -> void:
	_out = OS.get_environment("GLASS_SHOTS").strip_edges()
	if _out != "" and not _out.ends_with("/"):
		_out += "/"


func _process(_d: float) -> void:
	_f += 1
	if _main == null:
		_main = get_tree().current_scene
		return
	if _main.get("_intro") != null or _main.get("traffic") == null or _main.get("camera_rig") == null:
		return
	if _shown < 0:
		_shown = _f
		print("G2C WORLD frame=%d occupants=%s crews=%s" % [_f, _main.get("car_occupants") != null, _main.get("police_crews") != null])
		return
	if _f - _shown < SETTLE:
		return
	_main.get("camera_rig").call("set_view", _view[0], _view[1], _view[2], 40.0)
	for car in _traffic_cars:   # im Verkehr, aber stehend
		_main.get("traffic").call("halt", car, 5.0)
	if _wait > 0:
		_wait -= 1
		return
	match _step:
		0:
			_main.get("hud").set("visible", false)
			_main.get("camera_rig").set_process(false)
			_police = _spawn("police", 44.0, true)
			_agents_car = _spawn("sedan", 52.0, true)
			_traffic_cars.append(_spawn("sedan", 60.0, false))
			_traffic_cars.append(_spawn("taxi", 69.0, false))
			_traffic_cars.append(_spawn("coupe", 78.0, false))
			var crews: Node = _main.get("police_crews")
			if crews != null:
				crews.call("register", _police, "car", 2)
			for agent in _main.get("squad").get("agents"):
				_main.get("vehicle_control").call("_embark", agent, _agents_car)
			_look(_police, 14.0)
			_wait = WAIT
			_step = 1
		1:
			_check("police", _police, [0, 1])
			_shot("g2c_police_2_z14")
			var crews: Node = _main.get("police_crews")
			var got := int(crews.call("deploy", _police, {}, (_police.node as Node3D).global_position + Vector3(0, 0, 4), 1, "scene")) \
				if crews != null else 0
			print("G2C POLICE deploy=%d info=%s" % [got, crews.call("crew_info", _police) if crews != null else {}])
			_wait = 70
			_step = 2
		2:
			_check("police after deploy", _police, [0])
			_shot("g2c_police_1_z14")
			_look(_agents_car, 14.0)
			_wait = WAIT
			_step = 3
		3:
			_check("agents", _agents_car, [0, 1, 2, 3])
			_shot("g2c_agents_z14")
			_look(_agents_car, 20.0)
			_wait = 20
			_step = 4
		4:
			_shot("g2c_agents_z20")
			_look(_agents_car, 36.0)
			_wait = 20
			_step = 5
		5:
			_shot("g2c_agents_z36")
			_look(_agents_car, 10.0)
			_wait = 20
			_step = 6
		6:
			var glass := _agents_car.node.get_node_or_null("BodyGlass") as Node3D
			if glass != null:
				glass.visible = false
			_wait = 3
			_step = 7
		7:
			_shot("g2c_agents_noglass_z10")
			var glass := _agents_car.node.get_node_or_null("BodyGlass") as Node3D
			if glass != null:
				glass.visible = true
			_look(_traffic_cars[0], 14.0)
			_wait = WAIT
			_step = 8
		8:
			for car in _traffic_cars:
				_check("traffic " + String(car.type_name), car, [])
			_shot("g2c_traffic_z14")
			_view = [Vector3(61.0, 0.6, 0.0), 22.0, 45.0]
			_wait = WAIT
			_step = 9
		9:
			_shot("g2c_row_z22")
			_view = [Vector3(61.0, 0.6, 0.0), 36.0, 45.0]
			_wait = 20
			_step = 10
		10:
			_shot("g2c_row_z36")
			_view = [Vector3(61.0, 0.6, 0.0), 22.0, 225.0]
			_wait = 20
			_step = 11
		11:
			_shot("g2c_row_y225_z22")
			var occ: Node = _main.get("car_occupants")
			print("G2C STATS %s" % [occ.get("stats") if occ != null else {}])
			print("G2C DONE fails=%d" % _fails)
			get_tree().quit()
			_step = 99


func _spawn(type_name: String, x: float, parked: bool):
	var car = _main.get("traffic").call("spawn_type_at", type_name, Vector3(x, 0.0, ROW_Z), parked)
	if car == null:
		_fails += 1
		print("G2C FAIL spawn %s" % type_name)
		return null
	if not parked:
		_main.get("traffic").call("halt", car, 5.0)
	_main.get("traffic").call("wake_car", car, 120.0)
	print("G2C SPAWN %s %s parked=%s at %s" % [type_name, car.node.name, parked, (car.node as Node3D).global_position])
	return car


func _look(car, zoom: float) -> void:
	_view = [(car.node as Node3D).global_position + Vector3(0.0, 0.6, 0.0), zoom, 45.0]


func _busts(node: Node3D) -> Array:
	var out: Array = []
	for i in 8:
		var o := node.get_node_or_null("Occ_%d" % i) as Node3D
		if o != null and o.visible:
			out.append(i)
	return out


## want = [] : nur protokollieren
func _check(label: String, car, want: Array) -> void:
	var n := _busts(car.node)
	var looks := PackedStringArray()
	for i in n:
		var o := car.node.get_node("Occ_%d" % i) as Node3D
		var look: Dictionary = o.get_meta("occ_look") if o.has_meta("occ_look") else {}
		looks.append("%d:%s%s" % [i, look.get("role", "?"), "(f)" if bool(look.get("female", false)) else ""])
	print("G2C CAR %s %s busts=%s %s" % [label, car.node.name, n, " ".join(looks)])
	if not want.is_empty() and n != want:
		_fails += 1
		print("G2C FAIL %s busts %s != %s" % [label, n, want])


func _shot(label: String) -> void:
	if _out == "":
		return
	get_viewport().get_texture().get_image().save_png(_out + label + ".png")
	print("G2C SHOT ", label)
