extends SceneTree
## glass_g1_view.gd – Fensterlauf zu Paket G1 (durchsichtige Scheiben + Kabine): prüft das Umschalten nah/fern über
## visibility_parent (das kann nur ein echter Renderer) und macht zwei Kontrollbilder. Keine Spielszene, keine Stadt:
## eigene kleine Bühne mit Mondlicht, vier Wagen aus dem echten vehicle_builder, bunte Platzhalter-Kapseln auf den Sitzen.
## Aufruf (über den Sperr-Läufer, OHNE --headless):
##   GLASS_SHOTS=<Ordner> python -I <scratchpad>/godot_run.py --timeout 300 -- --path . \
##       --script res://tools/glass_tests/glass_g1_view.gd
## Ausgabe: „G1V PRIMS phase=… prims=…“ je Phase, „G1V FAIL …“, am Ende „G1V DONE fails=N“.
##   near   Kamera 20 m: Body aus, BodyGlass + Cabin an
##   far    Kamera 120 m: nur Body
##   band   Kamera 80 m (im Hysterese-Rand), Wagen NEU gebaut: darf nicht ganz verschwinden (Body ODER Glas)

const VB = preload("res://scripts/vehicles/vehicle_builder.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")

const STAGE := [["sedan", 0], ["police", 8], ["taxi", 14], ["van", 9]]

var _world: Node3D
var _cam: Camera3D
var _mats: MaterialLibrary
var _rng := RandomNumberGenerator.new()
var _builder: VB
var _cars: Array[Node3D] = []
var _probe: Node3D = null
var _frames := 0
var _step := 0
var _wait := 0
var _prims := {}
var _fails := 0
var _out := ""


func _initialize() -> void:
	_out = OS.get_environment("GLASS_SHOTS").strip_edges()
	if _out != "" and not _out.ends_with("/"):
		_out += "/"
	var lib_rng := RandomNumberGenerator.new()
	_mats = MaterialLibrary.new(lib_rng)
	_builder = VB.new(BuildContext.new(_rng, _mats, null))
	_world = Node3D.new()
	root.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.09)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.38, 0.5)
	env.environment.ambient_light_energy = 0.6
	_world.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	moon.light_energy = 0.7
	_world.add_child(moon)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.12, 0.14)
	ground.material_override = gm
	ground.position.y = -0.58
	_world.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_world.add_child(_cam)
	_cam.current = true
	for i in STAGE.size():
		var car := _build(STAGE[i][0], STAGE[i][1])
		car.position = Vector3((i - 1.5) * 6.0, 0.0, 0.0)
		car.rotation.y = -PI / 2.0
		_seat_markers(car)
		_cars.append(car)


## Wagen eines Typs mit genau diesem Modell (Saat suchen wie die Probe glass_driver._seed_for)
func _build(type_name: String, model: int) -> Node3D:
	var models: Array = VB.TYPES[type_name]["models"]
	var want := models.find(model)
	for s in 200:
		var r := RandomNumberGenerator.new()
		r.seed = s
		if r.randi() % models.size() == want:
			_rng.seed = s
			break
	var built: Dictionary = _builder.build(type_name)
	var car: Node3D = built["node"]
	for lamp: Node3D in built["lightbar"]:
		lamp.visible = false
	if built["beacon"] != null:
		(built["beacon"] as Node3D).visible = false
	car.set_meta("seats", built["seats"])
	car.set_meta("seat_scale", built["seat_scale"])
	_world.add_child(car)
	return car


## Platzhalter-Insassen (G2 baut die echten Büsten): Kapsel + Kopf je Sitz, hängt wie geplant per visibility_parent an Body
func _seat_markers(car: Node3D) -> void:
	var seats: Array = car.get_meta("seats", [])
	var k: float = car.get_meta("seat_scale", 1.0)
	var cols := [Color(0.9, 0.2, 0.15), Color(0.2, 0.6, 1.0), Color(0.95, 0.85, 0.2), Color(0.3, 0.9, 0.4)]
	for i in seats.size():
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.15 * k
		cap.height = 0.75 * k
		mi.mesh = cap
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i % cols.size()]
		m.emission_enabled = true
		m.emission = cols[i % cols.size()] * 0.4
		mi.material_override = m
		mi.position = (seats[i] as Vector3) + Vector3(0.0, 0.40 * k, 0.05)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(mi)
		mi.visibility_parent = mi.get_path_to(car.get_node("Body"))


func _look(target: Vector3, dist: float, yaw_deg: float) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var tilt := deg_to_rad(40.0)
	var dir := Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))
	_cam.global_position = target + dir * dist
	_cam.look_at(target, Vector3.UP)


func _only(index: int) -> void:
	for i in _cars.size():
		_cars[i].visible = (i == index)


func _shot(label: String) -> void:
	if _out == "":
		return
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out + "g1v_" + label + ".png")
	print("G1V SHOT ", label)


func _measure(label: String) -> void:
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_prims[label] = prims
	print("G1V PRIMS phase=%s prims=%d draws=%d" % [label, prims, draws])


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 20:
		return false
	if _wait > 0:
		_wait -= 1
		return false
	var c := Vector3.ZERO
	match _step:
		0:
			_look(c, 14.0, 45.0)
		1:
			_shot("z14_y45")
			_look(c, 14.0, 225.0)
		2:
			_shot("z14_y225")
			_look(_cars[1].position, 7.0, 60.0)
		3:
			_shot("police_close")
			_only(-1)
			_look(c, 20.0, 45.0)
		4:
			_measure("empty")
			_only(0)
			_look(_cars[0].position, 20.0, 45.0)
		5:
			_measure("near")
			_look(_cars[0].position, 120.0, 45.0)
		6:
			_measure("far")
			_look(_cars[0].position, 80.0, 45.0)
		7:
			_measure("band_old")
			# neu bauen, während die Kamera im Hysterese-Rand steht (Wagen entsteht dort)
			var pos := _cars[0].position
			_cars[0].free()
			_cars[0] = _build("sedan", 0)
			_cars[0].position = pos
			_cars[0].rotation.y = -PI / 2.0
			_seat_markers(_cars[0])
		8:
			_measure("band_new")
			_look(_cars[0].position, 20.0, 45.0)
		9:
			_measure("near_again")
			_evaluate()
			_cleanup()
			print("G1V DONE fails=%d" % _fails)
			quit()
	_step += 1
	_wait = 4
	return false


func _evaluate() -> void:
	var e := int(_prims["empty"])
	var near := int(_prims["near"]) - e
	var far := int(_prims["far"]) - e
	var band_new := int(_prims["band_new"]) - e
	var near2 := int(_prims["near_again"]) - e
	print("G1V near=%d far=%d band_old=%d band_new=%d near_again=%d (ohne Grund)" % [near, far,
		int(_prims["band_old"]) - e, band_new, near2])
	if near <= far:
		_fail("near (%d) should draw more than far (%d): glass + cabin + seat markers" % [near, far])
	if band_new < mini(near, far):
		_fail("band_new (%d) < min(near, far): car vanished in the hysteresis band" % band_new)
	if near2 != near:
		_fail("near_again (%d) != near (%d)" % [near2, near])


func _fail(msg: String) -> void:
	_fails += 1
	print("G1V FAIL ", msg)


func _cleanup() -> void:
	_world.free()
	_cars.clear()
	_builder = null
	_mats = null
	VB.release()
	MeshFactory.release()
