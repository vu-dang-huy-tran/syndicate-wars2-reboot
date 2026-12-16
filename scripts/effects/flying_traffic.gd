extends Node3D
## flying_traffic.gd – Schwebende Fahrzeuge, die über den Straßen geradeaus fliegen
## und am Kartenrand auf der anderen Seite wieder auftauchen.
## GELÄNDE (terrain.gd): Die Höhe (12-16 m) zählt über dem Gelände. Je benutzter Spur wird EINMAL ein Höhenprofil
## gerechnet (_lane_profile: höchster Punkt im Umkreis TERRAIN_REACH, weich geglättet) – je Bild kostet das nur einen
## Blick in ein Array. Ohne Gelände gibt es keine Profile, und alles fliegt genau wie früher.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const WRAP_MARGIN := 15.0
const TERRAIN_STEP := 6.0         # Stützabstand des Höhenprofils (= Rasterweite von terrain.gd)
const TERRAIN_REACH := 24.0       # so weit vor und hinter dem Wagen zählt der höchste Punkt (gut eine Sekunde Flug)
const TERRAIN_SMOOTH := 3         # Glättungsdurchläufe über das Profil (gleitender Mittelwert über drei Stützen)

var _cars: Array[Dictionary] = []  # {node, dir, speed, height, profile}
var _profiles := {}                # Spur ("x:33" / "z:-99") -> PackedFloat32Array, nur mit Gelände


func _init() -> void:
	name = "FlyingTraffic"


func spawn(ctx: BuildContext, count: int) -> void:
	var rng := ctx.rng
	var mats := ctx.materials
	var half_blocks := Config.half_blocks()
	for i in count:
		# Die Neonfarbe wird nur noch gezogen, nicht mehr benutzt: Platte und Licht unter dem Rumpf sind weg (Nutzer
		# „entferne diesen glow“ gilt auch für den Deko-Flugverkehr) – der Zug bleibt, sonst verschöbe sich ctx.rng.
		ctx.pick_neon()
		var lane := (rng.randi_range(-half_blocks, half_blocks - 1) + 0.5) * Config.BLOCK_SPACING
		var along_x := rng.randf() < 0.5
		var dir := (Vector3.RIGHT if along_x else Vector3.BACK) * (1.0 if rng.randf() < 0.5 else -1.0)
		# 12-16 m (war 11-20): tiefer, wie der Spieler es will, aber über der Flugspur der Flugwagen (10 m, Oberkante
		# ~10,9), damit sie nicht durcheinander hindurchfliegen. randf_range zieht genau EINE Zahl – die Stadt bleibt gleich.
		var height := rng.randf_range(12.0, 16.0)

		var car := Node3D.new()
		car.name = "FlyingCar"
		car.position = (Vector3(0.0, height, lane) if along_x else Vector3(lane, height, 0.0)) \
			+ dir * rng.randf_range(-Config.city_size() / 2.0, Config.city_size() / 2.0)
		car.rotation.y = atan2(-dir.x, -dir.z)  # Vorwärts = -Z
		# Gelände: ohne Würfel (die Stadt bleibt gleich), das Profil hängt nur an der Spur
		var profile := _lane_profile(along_x, lane)
		if not profile.is_empty():
			car.position.y = height + _profile_at(profile, car.position.x if along_x else car.position.z)
		add_child(car)

		# Ein SW-Modell aus allem, was in SW auch fliegt – reihum und NICHT gezogen: eine zusätzliche Zufallszahl
		# verschöbe alles, was nach dem Flugverkehr aus ctx.rng gebaut wird.
		var model: int = VehicleBuilder.SKY_TRAFFIC_MODELS[i % VehicleBuilder.SKY_TRAFFIC_MODELS.size()]
		var shape := VehicleBuilder.model_shape(model)
		var body := VehicleBuilder.model_body(model, mats)
		# Sichtweite selbst setzen: level_of_detail begrenzt nur Meshes unter 6 m, der Zelotentransporter ist 6,1 m lang
		body.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
		car.add_child(body)
		for at: Vector3 in shape["front"]:
			car.add_child(MeshFactory.instance(
				MeshFactory.box(Vector3(0.35, 0.12, 0.05)), mats.emissive(Color(0.8, 0.9, 1.0), 8.0), at + Vector3(0.0, 0.0, -0.03), false))
		for at: Vector3 in shape["back"]:
			car.add_child(MeshFactory.instance(
				MeshFactory.box(Vector3(0.4, 0.12, 0.05)), mats.emissive(Color(1.0, 0.05, 0.05), 6.0), at + Vector3(0.0, 0.0, 0.03), false))

		_cars.append({"node": car, "dir": dir, "speed": rng.randf_range(8.0, 15.0), "height": height,
			"profile": profile, "along_x": along_x})


func _process(delta: float) -> void:
	var wrap_limit := Config.city_size() / 2.0 + WRAP_MARGIN   # kleinere Stadt einer Mission (city_size.gd): Wende am echten Stadtrand
	for car in _cars:
		var node: Node3D = car["node"]
		var dir: Vector3 = car["dir"]
		var p := node.position + dir * float(car["speed"]) * delta
		if p.dot(dir) > wrap_limit:
			p -= dir * wrap_limit * 2.0
		var profile: PackedFloat32Array = car["profile"]
		if not profile.is_empty():
			p.y = float(car["height"]) + _profile_at(profile, p.x if bool(car["along_x"]) else p.z)
		node.position = p


## Höhenprofil einer Spur (along_x: Spur läuft in x auf z = lane, sonst in z auf x = lane): je TERRAIN_STEP der höchste
## Geländepunkt im Umkreis TERRAIN_REACH, danach TERRAIN_SMOOTH-mal geglättet, damit die Wagen weich steigen und
## sinken statt an jedem Buckel zu hüpfen. Einmal je Spur gerechnet und geteilt. Leer ohne Gelände.
func _lane_profile(along_x: bool, lane: float) -> PackedFloat32Array:
	if not Terrain.active:
		return PackedFloat32Array()
	var key := "%s:%d" % ["x" if along_x else "z", roundi(lane)]
	if _profiles.has(key):
		return _profiles[key]
	var count := int(ceil(2.0 * Terrain.HALF_EXTENT / TERRAIN_STEP)) + 1
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var s := -Terrain.HALF_EXTENT + float(i) * TERRAIN_STEP
		raw[i] = Terrain.height_at(s, lane) if along_x else Terrain.height_at(lane, s)
	var window := int(ceil(TERRAIN_REACH / TERRAIN_STEP))
	var profile := PackedFloat32Array()
	profile.resize(count)
	for i in count:
		var top := -INF
		for k in range(maxi(i - window, 0), mini(i + window, count - 1) + 1):
			top = maxf(top, raw[k])
		profile[i] = top
	for pass_index in TERRAIN_SMOOTH:
		var smoothed := profile.duplicate()
		for i in range(1, count - 1):
			# nie unter den Rohwert: Glätten darf den Wagen nicht in eine Kuppe ziehen
			smoothed[i] = maxf((profile[i - 1] + profile[i] + profile[i + 1]) / 3.0, raw[i])
		profile = smoothed
	_profiles[key] = profile
	return profile


## Profilwert an der Stelle s entlang der Spur (linear zwischen den Stützen, außerhalb der Karte der Randwert)
static func _profile_at(profile: PackedFloat32Array, s: float) -> float:
	var f := clampf((s + Terrain.HALF_EXTENT) / TERRAIN_STEP, 0.0, float(profile.size() - 1))
	var i := mini(int(f), profile.size() - 2)
	return lerpf(profile[i], profile[i + 1], f - float(i))
