extends Node3D
## freeform_sky_traffic.gd – HIMMELSVERKEHR ÜBER DER FREIEN KARTE (Nutzer 2026-10-28: „die Stadt insgesamt ist mir nicht lebendig
## genug“). Die Rasterstadt hat flying_traffic.gd: Deko-Flieger ziehen geradeaus über den 66-m-Straßen. Über einer selbst
## gezeichneten Stadt flögen sie quer durch die Häuser – main._create_effects ließ sie dort darum ganz weg, der Himmel war leer.
## Hier fliegen sie das Netz der gezeichneten Straßen ab (freeform_flight_net.gd, dasselbe wie die Polizeistreife): eigene Netz-
## Instanz mit breiterem Spurversatz, Flughöhe HEIGHT über dem Gelände (über der Streife, POLICE_DRONE_ALTITUDE 5,8), jeder in
## seiner Höhe, damit Gegenläufer und Abbieger aneinander vorbeiziehen. Gelenkt wie die Streife: Route.steer liefert den Lenkpunkt,
## der Wagen dreht mit TURN_RATE dorthin. Kein Abtasten (nur Deko, kein Spielkörper), keine Kollision, kein Schlaf.
## Modelle und Lichter wie flying_traffic.gd. Zahl nach Netzlänge (PER_KM, höchstens MAX).
## Zufall: eigener Würfel aus der Lebens-Saat (LifeSeed, Salz SALT) – die Stadt (ctx.rng) bleibt unberührt.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")

const FLIGHT_NET_PATH := "res://scripts/characters/freeform_flight_net.gd"
const LIFE_SEED_PATH := "res://scripts/world/life_seed.gd"
const SALT := 8111
const LANE_OFFSET := 3.2
const HEIGHT := Vector2(12.0, 19.0)     # über dem Gelände; die Streife fliegt bei 5,8
const SPEED := Vector2(9.0, 15.0)
const TURN_RATE := 1.8                  # rad/s
const PER_KM := 5.0
const MAX := 22
const CLIMB := 2.0                      # m/s Höhenausgleich über Gelände

class Flyer:
	var node: Node3D
	var route
	var pos := Vector3.ZERO
	var heading := Vector2.RIGHT
	var speed := 10.0
	var height := 14.0

var _net = null
var _flyers: Array[Flyer] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "FreeformSkyTraffic"


## Netz bauen und die Flieger einsetzen. Gibt die Zahl zurück (0 = kein Netz, keine Straßen).
func spawn(materials) -> int:
	var script: Script = FreeformRuntime.script_of(FLIGHT_NET_PATH)
	var geo = FreeformRuntime.road_geometry()
	if script == null or geo == null:
		return 0
	_net = script.call("build", geo, LANE_OFFSET)
	if _net == null or int(_net.lane_count()) == 0:
		_net = null
		return 0
	_rng.seed = _seed()
	var count := mini(MAX, roundi(float(_net.length_km()) * PER_KM))
	var spots: Array = _net.spawn_spots(count, Vector2.ZERO, _rng)
	var i := 0
	for spot: Dictionary in spots:
		var f := Flyer.new()
		f.route = _net.start(int(spot["lane"]), float(spot["s"]))
		var p: Vector2 = spot["point"]
		f.heading = spot["dir"]
		f.height = _rng.randf_range(HEIGHT.x, HEIGHT.y)
		f.speed = _rng.randf_range(SPEED.x, SPEED.y)
		f.pos = Vector3(p.x, _ground(p) + f.height, p.y)
		f.node = _build_body(i, materials)
		add_child(f.node)
		_place(f)
		_flyers.append(f)
		i += 1
	return _flyers.size()


func _process(delta: float) -> void:
	if _net == null:
		return
	delta = minf(delta, 0.1)
	for f: Flyer in _flyers:
		_net.steer(f.route, f.pos, Vector3(f.heading.x, 0.0, f.heading.y), _rng)
		var p := Vector2(f.pos.x, f.pos.z)
		var to: Vector2 = f.route.target - p
		if to.length() > 0.05:
			var want := to.angle()
			var now := f.heading.angle()
			var turn := clampf(angle_difference(now, want), -TURN_RATE * delta, TURN_RATE * delta)
			f.heading = Vector2.from_angle(now + turn)
		var v := minf(f.speed, float(f.route.slow) * 1.6)
		p += f.heading * v * delta
		var goal_y := _ground(p) + f.height
		f.pos = Vector3(p.x, move_toward(f.pos.y, goal_y, CLIMB * delta + maxf(goal_y - f.pos.y, 0.0) * 0.5 * delta), p.y)
		_place(f)


func _place(f: Flyer) -> void:
	f.node.position = f.pos
	f.node.rotation.y = atan2(-f.heading.x, -f.heading.y)   # Vorwärts = -Z
	f.node.rotation.z = 0.0


static func _ground(p: Vector2) -> float:
	return Terrain.height_at(p.x, p.y) if Terrain.active else 0.0


## Rumpf wie flying_traffic.gd: SW-Modell reihum (kein Würfel), weiße Front-, rote Hecklichter.
func _build_body(i: int, mats) -> Node3D:
	var car := Node3D.new()
	car.name = "SkyFlyer"
	var model: int = VehicleBuilder.SKY_TRAFFIC_MODELS[i % VehicleBuilder.SKY_TRAFFIC_MODELS.size()]
	var shape := VehicleBuilder.model_shape(model)
	var body := VehicleBuilder.model_body(model, mats)
	body.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	car.add_child(body)
	for at: Vector3 in shape["front"]:
		car.add_child(MeshFactory.instance(
			MeshFactory.box(Vector3(0.35, 0.12, 0.05)), mats.emissive(Color(0.8, 0.9, 1.0), 8.0), at + Vector3(0.0, 0.0, -0.03), false))
	for at: Vector3 in shape["back"]:
		car.add_child(MeshFactory.instance(
			MeshFactory.box(Vector3(0.4, 0.12, 0.05)), mats.emissive(Color(1.0, 0.05, 0.05), 6.0), at + Vector3(0.0, 0.0, 0.03), false))
	return car


static func _seed() -> int:
	if ResourceLoader.exists(LIFE_SEED_PATH):
		var script: Variant = load(LIFE_SEED_PATH)
		if script is Script:
			for info: Dictionary in (script as Script).get_script_method_list():
				if str(info.get("name", "")) == "mix":
					return int((script as Script).call("mix", ["sky_traffic", SALT]))
	return hash([Config.CITY_SEED, SALT])
