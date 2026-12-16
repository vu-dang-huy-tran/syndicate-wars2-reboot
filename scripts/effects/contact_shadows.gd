extends Node3D
## contact_shadows.gd – Weicher dunkler Fleck unter Figuren und Autos.
## Positionslichter werfen in der Stadt keine Schatten (zu teuer) und der Mondschatten reicht nur 120 m weit;
## im dunklen Bild würden Figuren deshalb über dem Boden zu schweben scheinen. Dieser Fleck setzt sie darauf.
## Figuren und Flugstreife teilen sich EIN MultiMesh (ein Draw Call), die Autos haben ein zweites mit Instanzfarbe:
## Ihr Fleck "atmet" mit dem Luftkissen (Größe und Deckkraft aus der Schwebehöhe) und rutscht unter den geneigten
## Wagen. Dazu ein drittes für den Flimmerring um schwebende Wagen (car_hover_haze.gdshader). Je Bild werden nur
## die wachen Figuren und Autos eingetragen (crowd.awake / traffic.awake), der Rest steht sowieso weit außerhalb
## des Bildes.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const HeatHaze = preload("res://scripts/effects/heat_haze.gd")
const HAZE_SHADER := preload("res://shaders/car_hover_haze.gdshader")

const RADIUS_PERSON := 0.78   # Durchmesser des Flecks unter einer Figur
## Die Flugstreife ist ein echter Streifenwagen und bekommt darum denselben länglichen Fleck wie ein Wagen
## auf der Straße – nur eben 6 m unter sich (RADIUS_CAR, gedreht). Ein runder Fleck verriet vorher nichts
## über ihre Richtung; das gedrehte Oval zeigt schon am Boden, wohin sie fährt.
## Oval (quer, längs) aus der Streife in VehicleBuilder.TYPES – im Original 2,3 × 4,6 m (2,22 × 4,60 m Wagen), seit die
## Wagen gleichmäßig größer sind (vehicle_builder.CAR_SCALE, Streife × 1,30) mitgewachsen auf 3,0 × 6,0 m.
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const RADIUS_CAR := Vector2(2.3 * float(VehicleBuilder.TYPES["police"]["width"]) / 2.22,
	4.6 * float(VehicleBuilder.TYPES["police"]["length"]) / 4.60)
const LIFT := 0.035           # knapp über dem Boden, damit er nicht mit ihm flimmert

## Autoflecken: eigene Obergrenze, großzügig über Verkehr, Parkern und Flugwagen (wach ist ohnehin nur ein Teil).
const CAR_SHADOW_CAP := 1024
## Das Schweben lesbar machen: Bei 40° Kamera und etwa 4 cm/px sind ±6 cm Heben nur 1–1,5 px – der Fleck trägt
## es mit. Höher als die Schwebehöhe = größer und blasser, tiefer = kleiner und dunkler (geparkt: "liegt auf").
const SHADOW_ALPHA := 0.5          # Deckkraft bei Schwebehöhe (wie der alte Fleck: ground_shadow hat 0,5)
const SHADOW_SPREAD := 1.2         # Größenänderung je Meter Abweichung von der Schwebehöhe
const SHADOW_FADE := 2.5           # Deckkraftänderung je Meter: bei ±0,12 m also 0,35 bis 0,65
const SHADOW_SWING := 0.12         # nur so viel Abweichung zählt (m); geparkt liegt er ganz unten: x0,86, 0,65
const SHADOW_LEAN_SHIFT := 0.45    # Versatz zur tiefen Seite = sin(Neigung) x 0,45 m (15° = 12 cm): unter den Wagen
## Flimmerring um schwebende Bodenwagen. Notschalter: false, wenn er in den Aufnahmen Palette oder Dither stört
## oder auf der GPU mehr als 0,1 ms kostet. Im Grafik-Panel hängt er am Schalter "Heat haze" (Gruppe "heat_haze").
const CAR_HAZE := true
const HAZE_SIZE := Vector2(1.45, 1.25)   # Ring im Verhältnis zum Schattenoval (quer, längs)
const HAZE_LIFT := 0.045                 # knapp über dem Schatten, damit beide nicht gegeneinander flimmern
const HAZE_CAP := Config.CAR_COUNT + 64  # nur fahrende Bodenwagen (Parker haben kein Luftkissen)
## LUFTSCHATTEN (Salto-Wende, traffic.gd / loop_turn.gd): eigener Fleck ohne Nebel (shaders/air_shadow.gdshader,
## eigenes kleines MultiMesh, ein Draw Call, nur solange jemand wendet), so lang und breit, wie die gedrehte Kiste von
## oben gerade ist (kurz, wenn der Wagen senkrecht steht), als abgerundetes Rechteck. Kein Flimmerring.
## Geschichte: Runde 1 „in keinem Bild zu sehen“ (verblasste mit der Höhe bis 0,14), Immelmann-Prüfung „zu schwach“ (runder
## Kern), Salto-Prüfung: „oben pechschwarz und scharf, unten nichts – und kurz vor dem Aufsetzen ploppt er in 6 Bildern
## weg; im Schweben (HOLD) gar kein Schatten“. Jetzt:
##   - WER ihn bekommt, entscheidet traffic über car.air_shadow (0..1): In der Wende 1 (beim Abheben in 0,2 s
##     eingeblendet), nach dem Aufsetzen klingt er in 0,45 s ab, während die Karosserie ihn schon zudeckt – der normale
##     Bodenfleck blendet gegengleich ein. Keine Höhenschwelle mehr, darum auch im HOLD und beim Absetzen.
##   - Deckkraft nach der Höhe der Mitte über der Schwebelage: bis AIR_NEAR am dunkelsten (AIR_ALPHA_NEAR), bis AIR_FAR
##     heller (AIR_ALPHA_FAR); Weichheit gegengleich von AIR_SOFT_NEAR auf AIR_SOFT_FAR. Die Größe wächst mit der
##     Weichheit so, dass die halbe Deckkraft auf dem Umriss des Grundrisses liegt (Halbschatten nach außen und innen).
const AIR_CAP := 16
const AIR_ALPHA_NEAR := 0.92
const AIR_ALPHA_FAR := 0.72       # (0,62 im ersten Lauf: unter dem schmalen Müllwagen in 3–5 m nur 23 % dunkler)
const AIR_SOFT_NEAR := 0.3
const AIR_SOFT_FAR := 0.6
const AIR_NEAR := 1.2
const AIR_FAR := 4.5
const AIR_GROW := 0.03             # je Meter Höhe so viel größer (Halbschatten)
const AIR_LIFT := 0.04             # knapp über den Autoflecken
const AIR_SHADER := preload("res://shaders/air_shadow.gdshader")

var _squad
var _crowd
var _traffic
var _drones
var _multi: MultiMesh
var _car_multi: MultiMesh
var _haze_multi: MultiMesh
var _haze_node: MultiMeshInstance3D
var _air_multi: MultiMesh
var _airs := 0


func setup(squad, crowd, traffic, materials, drones = null) -> void:
	name = "ContactShadows"
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_drones = drones
	var plane := MeshFactory.plane(Vector2.ONE)
	# Figuren und Flugstreife: runder bzw. gedrehter Fleck, alle gleich dunkel
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.mesh = plane
	_multi.instance_count = (Config.SQUAD_SIZE + Config.NPC_COUNT + Config.HOSTESS_COUNT
		+ Config.POLICE_DRONE_COUNT)
	_multi.visible_instance_count = 0
	_add_instance(_multi, materials.ground_shadow())

	# Autos: Deckkraft je Wagen über die Instanzfarbe. use_colors MUSS vor instance_count stehen (danach ignoriert
	# Godot den Schalter). Eine Kopie des Schattenmaterials (Ressource, kein Knoten), die die Farbe übernimmt; ihr
	# eigenes Alpha steht auf 1, damit SHADOW_ALPHA allein die Deckkraft bestimmt – das Dunkelblau bleibt.
	_car_multi = MultiMesh.new()
	_car_multi.transform_format = MultiMesh.TRANSFORM_3D
	_car_multi.use_colors = true
	_car_multi.mesh = plane
	_car_multi.instance_count = CAR_SHADOW_CAP
	_car_multi.visible_instance_count = 0
	var car_mat := (materials.ground_shadow() as StandardMaterial3D).duplicate() as StandardMaterial3D
	car_mat.vertex_color_use_as_albedo = true
	car_mat.albedo_color.a = 1.0
	_add_instance(_car_multi, car_mat)

	# Luftschatten (Salto-Wende): eigener Shader ohne Nebel, nach den Autoflecken gezeichnet (siehe AIR_*). Farbe
	# (Deckkraft) und Instanzdaten (Weichheit) MÜSSEN vor instance_count eingeschaltet sein.
	_air_multi = MultiMesh.new()
	_air_multi.transform_format = MultiMesh.TRANSFORM_3D
	_air_multi.use_colors = true
	_air_multi.use_custom_data = true
	_air_multi.mesh = plane
	_air_multi.instance_count = AIR_CAP
	_air_multi.visible_instance_count = 0
	var air_mat := ShaderMaterial.new()
	air_mat.shader = AIR_SHADER
	air_mat.set_shader_parameter("shadow_color", Vector3(car_mat.albedo_color.r, car_mat.albedo_color.g,
		car_mat.albedo_color.b))
	air_mat.render_priority = car_mat.render_priority + 1
	_add_instance(_air_multi, air_mat)

	if CAR_HAZE:
		# Flimmerring: Stärke und Phase je Wagen über die Instanzdaten (use_custom_data ebenfalls vor instance_count).
		# Zeichnet wie das Hitzeflimmern VOR den übrigen durchsichtigen Dingen (siehe car_hover_haze.gdshader).
		_haze_multi = MultiMesh.new()
		_haze_multi.transform_format = MultiMesh.TRANSFORM_3D
		_haze_multi.use_custom_data = true
		_haze_multi.mesh = plane
		_haze_multi.instance_count = HAZE_CAP
		_haze_multi.visible_instance_count = 0
		var haze_mat := ShaderMaterial.new()
		haze_mat.shader = HAZE_SHADER
		haze_mat.render_priority = HeatHaze.RENDER_PRIORITY
		_haze_node = _add_instance(_haze_multi, haze_mat)
		_haze_node.add_to_group("heat_haze")  # der Schalter "Heat haze" im Grafik-Panel blendet ihn mit aus
		_haze_node.visible = HeatHaze.enabled


func _add_instance(multi: MultiMesh, material: Material) -> MultiMeshInstance3D:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.set_meta("keep_visible", true)  # das MultiMesh umspannt die ganze Stadt, kein Sichtweiten-Limit
	add_child(instance)
	return instance


## Die Drohnen entstehen erst nach den Kontaktschatten (main.gd), darum werden sie nachträglich angemeldet.
func drones_from(drones) -> void:
	_drones = drones


func _process(_delta: float) -> void:
	var count := 0
	for agent in _squad.agents:
		if agent.in_vehicle == null:  # Insassen: der Fleck des Autos steht schon da
			count = _place(count, agent.global_position, RADIUS_PERSON, 0.0)
	for person: Node3D in _crowd.awake:
		if person.in_vehicle == null:
			count = _place(count, person.global_position, RADIUS_PERSON, 0.0)
	# Flugstreifen: Der Fleck ist ihr Höhenanker – ohne ihn sieht ein fliegender Wagen aus, als stünde er
	# auf der Straße. Gleiches Oval und gleiche Drehung wie beim Verkehr darunter.
	if _drones != null:
		for d in _drones.drones:
			if not d.asleep and is_instance_valid(d.node):
				var at: Vector3 = d.node.global_position
				count = _place(count, Vector3(at.x, Terrain.height_at(at.x, at.z), at.z), 0.0, d.node.rotation.y)
	_multi.visible_instance_count = count

	var cars := 0
	var hazes := 0
	_airs = 0
	var haze_on := _haze_node != null and _haze_node.visible
	var terrain := Terrain.active
	for car in _traffic.awake:
		if not is_instance_valid(car.node):
			continue
		# Autos schweben: der Fleck gehört auf die Fahrbahn, nicht auf Wagenhöhe. Oval nach Wagengröße (SW-Modelle
		# 1,7 bis 3,5 m breit), im Verhältnis wie RADIUS_CAR zum alten 2,0 × 4,6 m.
		var at: Vector3 = car.node.global_position
		var size := Vector2(car.half_width * 2.3, car.half_length * 2.0)
		if car.flyer:
			# Flugwagen: Boden darunter, Drehung des Knotens, keine Hangneigung und kein Atmen (sky_cars schreibt selbst)
			cars = _place_car(cars, Vector3(at.x, Terrain.height_at(at.x, at.z), at.z), car.node.rotation.y, size,
				Vector2.ZERO, SHADOW_ALPHA)
			continue
		# Bodenwagen bringen Boden und Hangneigung aus traffic._place mit (ground_y, pitch, roll – ohne Gelände 0),
		# dazu die Abweichung von der Schwebehöhe (ride_off) und die sichtbare Drift (vis_yaw). Höher = größer und
		# blasser; die Neigung (bank, + = Dach nach links) schiebt den Fleck zur tiefen Seite unter den Wagen.
		# Salto-Wende (und kurz nach dem Aufsetzen): Luftschatten, Anteil car.air_shadow (traffic). Alle anderen Wagen
		# zahlen nur diesen einen Vergleich.
		var raw_off := float(car.ride_off)
		var air_w := float(car.air_shadow)
		if air_w > 0.0:
			cars = _place_loop_shadow(cars, car, at, raw_off, air_w, terrain)
			continue
		var dh := clampf(raw_off, -SHADOW_SWING, SHADOW_SWING)
		size *= 1.0 + SHADOW_SPREAD * dh
		var yaw := float(car.yaw) + float(car.vis_yaw)
		var shift := -sin(float(car.bank)) * SHADOW_LEAN_SHIFT
		var centre := Vector3(at.x + cos(yaw) * shift, float(car.ground_y), at.z - sin(yaw) * shift)
		var tilt := Vector2.ZERO
		if terrain:
			tilt = Vector2(float(car.pitch), float(car.roll))
		cars = _place_car(cars, centre, yaw, size, tilt, SHADOW_ALPHA * (1.0 - SHADOW_FADE * dh))
		# Flimmerring nur unter fahrbereiten Wagen mit Luftkissen: stärker mit Schwebehöhe und Tempo, eigene Phase
		if haze_on and not car.parked and float(car.lift) > 0.05 and hazes < HAZE_CAP:
			var basis := Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)) \
				* Basis.from_scale(Vector3(size.x * HAZE_SIZE.x, 1.0, size.y * HAZE_SIZE.y))
			_haze_multi.set_instance_transform(hazes, Transform3D(basis, centre + Vector3(0.0, HAZE_LIFT, 0.0)))
			var power := float(car.lift) * clampf(0.45 + float(car.speed) / 10.0, 0.45, 1.0)
			_haze_multi.set_instance_custom_data(hazes, Color(power, fposmod(float(car.phase), TAU), 0.0, 0.0))
			hazes += 1
	_car_multi.visible_instance_count = cars
	if _air_multi.visible_instance_count != _airs:
		_air_multi.visible_instance_count = _airs
	if _haze_multi != null:
		_haze_multi.visible_instance_count = hazes


## Einen Fleck eintragen. radius > 0: runder Fleck (Figur), sonst längliches Autooval car_size mit Drehung yaw.
## tilt (Nicken, Rollen): Hangneigung des Wagens darüber (Gelände) – der Fleck liegt dann schräg auf dem Hang.
func _place(index: int, pos: Vector3, radius: float, yaw: float, car_size := RADIUS_CAR, tilt := Vector2.ZERO) -> int:
	if index >= _multi.instance_count:
		return index
	var basis := Basis.IDENTITY if is_zero_approx(yaw) else Basis(Vector3.UP, yaw)
	if tilt != Vector2.ZERO:
		basis = Basis.from_euler(Vector3(tilt.x, yaw, tilt.y))
	var size := Vector3(radius, 1.0, radius) if radius > 0.0 else Vector3(car_size.x, 1.0, car_size.y)
	# ERST in eigenen Achsen skalieren, DANN drehen: basis.scaled() skaliert in Weltachsen, das Oval eines Wagens
	# auf einer Ost-West-Straße lag damit quer zur Fahrtrichtung
	_multi.set_instance_transform(index, Transform3D(basis * Basis.from_scale(size), pos + Vector3(0.0, LIFT, 0.0)))
	return index + 1


## Fleck unter einem Wagen in der Wende: unter der KAROSSERIEMITTE (der Ursprung ist die Unterseite – kopfüber läge er
## sonst 1 m daneben), so lang und breit, wie die gedrehte Kiste von oben gesehen gerade ist, entlang der flachen
## Bahnrichtung (heading). air = Höhe der Mitte über der Schwebelage (traffic: ride_off), w = Anteil Luftschatten;
## den Rest (1 − w) trägt der normale Bodenfleck. Nur für die paar Wagen im Manöver und kurz danach.
func _place_loop_shadow(index: int, car, at: Vector3, air: float, w: float, terrain: bool) -> int:
	var b: Basis = car.node.global_transform.basis
	var hh := float(car.half_height)
	var hl := float(car.half_length)
	var hw := float(car.half_width)
	var tilt := Vector2(float(car.pitch), float(car.roll)) if terrain else Vector2.ZERO
	if w < 1.0:
		# Bodenfleck wie bei jedem fahrenden Wagen, mit dem Rest der Deckkraft
		var dh := clampf(air, -SHADOW_SWING, SHADOW_SWING)
		var gyaw := float(car.yaw) + float(car.vis_yaw)
		index = _place_car(index, Vector3(at.x, float(car.ground_y), at.z), gyaw,
			Vector2(hw * 2.3, hl * 2.0) * (1.0 + SHADOW_SPREAD * dh), tilt, SHADOW_ALPHA * (1.0 - SHADOW_FADE * dh) * (1.0 - w))
	if _airs >= AIR_CAP:
		return index
	var c := at + b.y * hh
	var t: Vector3 = car.heading
	t.y = 0.0
	t = t.normalized() if t.length_squared() > 0.01 else Vector3.FORWARD
	var n := t.cross(Vector3.UP)
	var along := hl * absf(b.z.dot(t)) + hh * absf(b.y.dot(t)) + hw * absf(b.x.dot(t))
	var across := hl * absf(b.z.dot(n)) + hh * absf(b.y.dot(n)) + hw * absf(b.x.dot(n))
	var h := maxf(air, 0.0)
	var f := clampf((h - AIR_NEAR) / (AIR_FAR - AIR_NEAR), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var soft := lerpf(AIR_SOFT_NEAR, AIR_SOFT_FAR, f)
	var alpha := w * lerpf(AIR_ALPHA_NEAR, AIR_ALPHA_FAR, f)
	# halbe Deckkraft auf dem Umriss: Rand von (1 − soft) bis 1, Mitte davon = 1 − soft / 2
	var pad := (1.0 + AIR_GROW * h) / (1.0 - 0.5 * soft)
	var yaw := atan2(-t.x, -t.z)
	var basis := Basis(Vector3.UP, yaw) if tilt == Vector2.ZERO else Basis.from_euler(Vector3(tilt.x, yaw, tilt.y))
	var size := Vector2(2.0 * across, 2.0 * along) * pad
	_air_multi.set_instance_transform(_airs, Transform3D(basis * Basis.from_scale(Vector3(size.x, 1.0, size.y)),
		Vector3(c.x, float(car.ground_y) + AIR_LIFT, c.z)))
	_air_multi.set_instance_color(_airs, Color(1.0, 1.0, 1.0, alpha))
	_air_multi.set_instance_custom_data(_airs, Color(soft, 0.0, 0.0, 0.0))
	_airs += 1
	return index


## Einen Autofleck eintragen: Oval size (quer, längs) mit Drehung yaw, Hangneigung tilt (wie _place) und eigener
## Deckkraft alpha (Instanzfarbe, multipliziert mit dem Schattenmaterial).
func _place_car(index: int, pos: Vector3, yaw: float, size: Vector2, tilt: Vector2, alpha: float) -> int:
	if index >= _car_multi.instance_count:
		return index
	var basis := Basis(Vector3.UP, yaw) if tilt == Vector2.ZERO else Basis.from_euler(Vector3(tilt.x, yaw, tilt.y))
	# Wie in _place: erst in eigenen Achsen skalieren, dann drehen
	_car_multi.set_instance_transform(index, Transform3D(basis * Basis.from_scale(Vector3(size.x, 1.0, size.y)),
		pos + Vector3(0.0, LIFT, 0.0)))
	_car_multi.set_instance_color(index, Color(1.0, 1.0, 1.0, alpha))
	return index + 1
