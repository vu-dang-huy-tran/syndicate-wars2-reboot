extends Node3D
## pigeons.gd – TAUBEN (Nutzer 2026-10-28: „die Stadt insgesamt ist mir nicht lebendig genug“). Kleine Schwärme landen auf dem
## Gehweg nahe dem Kamera-Pivot, trippeln und picken – und fliegen mit Flügelklatschen auf, sobald jemand nah vorbeirennt
## (SCARE_RUN), ihnen zu nah kommt (SCARE_CLOSE), ein Wagen vorbeifährt (SCARE_CAR), in SCARE_SHOT geschossen wird oder in
## SCARE_BLAST etwas explodiert (combat.shots_fired / explosion_caused). Aufgeflogen steigen sie, ziehen davon und sind weg; ein
## neuer Schwarm landet nach SPAWN_EVERY woanders im Bild (immer aus der Luft – keiner taucht am Boden auf).
## EIN MultiMesh für alle Vögel (MAX_FLOCKS × BIRDS.y), Flügelschlag im Shader (pigeon.gdshader, INSTANCE_CUSTOM). Keine Physik,
## keine Navigation außer dem einen Einrasten des Landeplatzes. Zufall: eigener Würfel (Lebens-Saat, Salz SALT).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const SHADER := preload("res://shaders/pigeon.gdshader")
const SHADOW_SHADER := preload("res://shaders/pigeon_shadow.gdshader")
const LIFE_SEED_PATH := "res://scripts/world/life_seed.gd"

const SALT := 8123
const MAX_FLOCKS := 3
const BIRDS := Vector2i(5, 11)
const SPAWN_EVERY := Vector2(6.0, 16.0)
const SPAWN_RANGE := 26.0          # Landeplatz so weit um den Kamera-Pivot
const FLOCK_SPACING := 14.0
const DESPAWN := 75.0              # weiter vom Pivot: still weg
const SPREAD := 1.6                # Vögel um die Schwarmmitte
const SCARE_TICK := 0.15
const SCARE_RUN := 3.2             # jemand schneller als RUN_SPEED in diesem Umkreis
const RUN_SPEED := 2.4
const SCARE_CLOSE := 1.1           # ... oder überhaupt so nah
const SCARE_CAR := 6.5
const SCARE_SHOT := 24.0
const SCARE_BLAST := 45.0
const BIRD_SCALE := 1.25
const HEAD_THRUST := 0.022         # Kopf vor/zurück beim Nicken (m)
const PECK_TIME := 0.38
const STEP_RATE := 3.2             # Schritte je Sekunde beim Trippeln
const WALK_SPEED := 0.32
const FLAP_RATE := 34.0            # rad/s (gut 5 Schläge je Sekunde)
const LAND_TIME := 3.2

enum { F_LAND, F_GROUND, F_FLEE }
enum { B_GROUND, B_FLY }

class Bird:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var state := 0
	var goal := Vector3.ZERO        # Laufziel am Boden bzw. Landeplatz
	var start := Vector3.ZERO       # Landeanflug: von hier
	var wait := 0.0
	var peck := 0.0                 # > 0: pickt gerade
	var phase := 0.0
	var fly := 0.0                  # 0..1 Flügel gespreizt
	var step := 0.0                 # Schrittphase beim Gehen (Kopfnicken)
	var delay := 0.0                # Auffliegen: so lange noch am Boden (eigener Zähler – wait gehört dem Trippeln)

class Flock:
	var birds: Array[Bird] = []
	var center := Vector3.ZERO
	var state := 0
	var t := 0.0
	var first := 0                  # erster Platz im MultiMesh

var _main: Node = null
var _mm := MultiMesh.new()
var _shadows := MultiMesh.new()
var _flocks: Array = []             # Flock oder null je Platz
var _rng := RandomNumberGenerator.new()
var _spawn_at := 2.0
var _clock := 0.0
var _scare_acc := 0.0


func _init() -> void:
	name = "Pigeons"


func setup(main: Node) -> void:
	_main = main
	_rng.seed = _seed()
	_flocks.resize(MAX_FLOCKS)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = _bird_mesh()
	_mm.instance_count = MAX_FLOCKS * BIRDS.y
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
	for i in _mm.instance_count:
		_mm.set_instance_transform(i, hidden)
		_mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	inst.material_override = mat
	inst.custom_aabb = AABB(Vector3(-5000.0, -100.0, -5000.0), Vector3(10000.0, 400.0, 10000.0))
	add_child(inst)
	# Kontaktschatten: ein weicher dunkler Fleck je Vogel, flach am Boden
	_shadows.transform_format = MultiMesh.TRANSFORM_3D
	_shadows.use_custom_data = true
	_shadows.mesh = _shadow_mesh()
	_shadows.instance_count = _mm.instance_count
	for i in _shadows.instance_count:
		_shadows.set_instance_transform(i, hidden)
	var shade := MultiMeshInstance3D.new()
	shade.multimesh = _shadows
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := ShaderMaterial.new()
	smat.shader = SHADOW_SHADER
	shade.material_override = smat
	shade.custom_aabb = inst.custom_aabb
	add_child(shade)
	var combat: Variant = main.get("combat")
	if combat is Object and is_instance_valid(combat):
		if (combat as Object).has_signal("shots_fired"):
			(combat as Object).connect("shots_fired", func(_s, at: Vector3) -> void: _scare_near(at, SCARE_SHOT))
		if (combat as Object).has_signal("explosion_caused"):
			(combat as Object).connect("explosion_caused", func(_s, at: Vector3, r: float) -> void: _scare_near(at, maxf(SCARE_BLAST, r * 3.0)))


func _process(delta: float) -> void:
	if _main == null:
		return
	delta = minf(delta, 0.1)
	_clock += delta
	var pivot := _pivot()
	if _clock >= _spawn_at and pivot.is_finite():
		_spawn_at = _clock + _rng.randf_range(SPAWN_EVERY.x, SPAWN_EVERY.y)
		_try_spawn(pivot)
	_scare_acc += delta
	var check := _scare_acc >= SCARE_TICK
	if check:
		_scare_acc = 0.0
	for slot in MAX_FLOCKS:
		var f: Flock = _flocks[slot]
		if f == null:
			continue
		f.t += delta
		if pivot.is_finite() and _flat(f.center, pivot) > DESPAWN:
			_remove(slot)
			continue
		if check and f.state != F_FLEE:
			var threat := _threat(f)
			if threat.is_finite():
				_flee(f, threat)
		_step(f, delta)
		if f.state == F_FLEE and f.t > 7.0:
			_remove(slot)
			continue
		_draw(f)


# ==============================================================================
#  SCHWARM
# ==============================================================================

func _try_spawn(pivot: Vector3) -> void:
	var slot := _flocks.find(null)
	if slot < 0:
		return
	for attempt in 6:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(6.0, SPAWN_RANGE)
		var p := pivot + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var spot := _ground_spot(p)
		if not spot.is_finite() or not _clear(spot):
			continue
		_spawn(slot, spot)
		return


## Landeplatz auf dem Gehweg-Netz: eingerastet, dicht am Klickpunkt und auf Straßenhöhe (keine Etage, kein Dach)
func _ground_spot(p: Vector3) -> Vector3:
	var ground := Terrain.height_at(p.x, p.z) if Terrain.active else 0.0
	var map := get_world_3d().navigation_map
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return Vector3.INF
	var q := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, ground + 0.5, p.z))
	if _flat(q, p) > 2.0 or absf(q.y - ground) > 0.8:
		return Vector3.INF
	return q


func _clear(spot: Vector3) -> bool:
	for f: Variant in _flocks:
		if f != null and _flat((f as Flock).center, spot) < FLOCK_SPACING:
			return false
	var squad: Variant = _main.get("squad")
	if squad is Object and is_instance_valid(squad):
		for a: Variant in (squad as Object).get("agents"):
			if a is Node3D and is_instance_valid(a) and _flat((a as Node3D).global_position, spot) < 6.0:
				return false
	return true


func _spawn(slot: int, spot: Vector3) -> void:
	var f := Flock.new()
	f.center = spot
	f.state = F_LAND
	f.first = slot * BIRDS.y
	var n := _rng.randi_range(BIRDS.x, BIRDS.y)
	var from := Vector3(cos(_rng.randf() * TAU), 0.0, sin(_rng.randf() * TAU)).normalized()
	for i in n:
		var b := Bird.new()
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * SPREAD
		b.goal = spot + Vector3(cos(a) * r, 0.0, sin(a) * r)
		b.start = b.goal + from * _rng.randf_range(14.0, 22.0) + Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(12.0, 18.0), _rng.randf_range(-3.0, 3.0))
		b.pos = b.start
		b.state = B_FLY
		b.fly = 1.0
		b.phase = _rng.randf() * TAU
		b.wait = -_rng.randf_range(0.0, 0.8)   # gestaffelte Ankunft
		b.yaw = atan2(-(b.goal - b.start).x, -(b.goal - b.start).z)
		f.birds.append(b)
	_flocks[slot] = f


func _remove(slot: int) -> void:
	var f: Flock = _flocks[slot]
	if f == null:
		return
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
	for i in BIRDS.y:
		_mm.set_instance_transform(f.first + i, hidden)
		_shadows.set_instance_transform(f.first + i, hidden)
	_flocks[slot] = null


# ==============================================================================
#  SCHRECK
# ==============================================================================

## Nächste Gefahr am Schwarm (INF = keine): Agenten und wache Passanten, die rennen oder zu nah sind, fahrende Wagen.
func _threat(f: Flock) -> Vector3:
	var lists: Array = []
	var squad: Variant = _main.get("squad")
	if squad is Object and is_instance_valid(squad):
		lists.append((squad as Object).get("agents"))
	var crowd: Variant = _main.get("crowd")
	if crowd is Object and is_instance_valid(crowd):
		lists.append((crowd as Object).get("awake"))
	for list: Variant in lists:
		if not (list is Array):
			continue
		for p: Variant in list:
			if not (p is Node3D) or not is_instance_valid(p):
				continue
			var at := (p as Node3D).global_position
			var d := _flat(at, f.center)
			if d > SCARE_RUN + SPREAD:
				continue
			if absf(at.y - f.center.y) > 2.5:
				continue
			if d < SCARE_CLOSE + SPREAD * 0.5:
				return at
			var v: Variant = (p as Node3D).get("velocity")
			if v is Vector3 and Vector2((v as Vector3).x, (v as Vector3).z).length() > RUN_SPEED:
				return at
	var traffic: Variant = _main.get("traffic")
	if traffic is Object and is_instance_valid(traffic):
		var cars: Variant = (traffic as Object).get("cars")
		if cars is Array:
			for c: Variant in cars:
				if c == null:
					continue
				var node: Variant = (c as Object).get("node")
				if node is Node3D and is_instance_valid(node) and absf(float((c as Object).get("speed"))) > 1.0:
					var at := (node as Node3D).global_position
					if _flat(at, f.center) < SCARE_CAR + SPREAD:
						return at
	return Vector3.INF


func _scare_near(at: Vector3, radius: float) -> void:
	for f: Variant in _flocks:
		if f != null and (f as Flock).state != F_FLEE and _flat((f as Flock).center, at) < radius:
			_flee(f as Flock, at)


func _flee(f: Flock, threat: Vector3) -> void:
	f.state = F_FLEE
	f.t = 0.0
	var away := Vector3(f.center.x - threat.x, 0.0, f.center.z - threat.z)
	away = away.normalized() if away.length() > 0.1 else Vector3(1.0, 0.0, 0.0)
	for b: Bird in f.birds:
		b.state = B_FLY
		var spread := away.rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9))
		b.vel = spread * _rng.randf_range(2.5, 4.5) + Vector3.UP * _rng.randf_range(3.5, 5.5)
		b.delay = _rng.randf_range(0.0, 0.25)   # nicht alle im selben Bild
	# lautlos: das Flattergeräusch nervte (Nutzer 28.10.)


# ==============================================================================
#  BEWEGUNG
# ==============================================================================

func _step(f: Flock, dt: float) -> void:
	var all_down := true
	for b: Bird in f.birds:
		match f.state:
			F_LAND:
				if b.state == B_GROUND:
					_ground_step(f, b, dt)   # schon gelandet, die anderen kommen noch
					continue
				b.wait += dt
				var k := clampf(b.wait / LAND_TIME, 0.0, 1.0)
				if k >= 1.0:
					b.pos = b.goal
					b.state = B_GROUND
					b.fly = move_toward(b.fly, 0.0, dt * 4.0)
					b.wait = _rng.randf_range(0.2, 2.0)
				else:
					all_down = false
					var e := 1.0 - pow(1.0 - k, 2.2)   # bremst zum Boden hin
					var p := b.start.lerp(b.goal, e)
					p.y = lerpf(b.start.y, b.goal.y, 1.0 - pow(1.0 - k, 3.0))
					b.pos = p
					b.fly = 1.0
					b.phase += dt * FLAP_RATE * (0.45 if k > 0.75 else 1.0)   # gleitet zuletzt
			F_GROUND:
				_ground_step(f, b, dt)
			F_FLEE:
				b.delay -= dt
				if b.delay > 0.0 and b.state == B_GROUND:   # wer noch landet, fliegt gleich weiter
					_ground_step(f, b, dt)
					continue
				b.fly = 1.0
				b.phase += dt * FLAP_RATE * 1.15
				var h := Vector3(b.vel.x, 0.0, b.vel.z)
				b.vel += h.normalized() * dt * 3.0 + Vector3.UP * dt * (1.5 if b.pos.y - f.center.y < 16.0 else -2.0)
				b.vel.y = clampf(b.vel.y, -1.0, 6.0)
				b.pos += b.vel * dt
				if h.length() > 0.2:
					b.yaw = lerp_angle(b.yaw, atan2(-h.x, -h.z), clampf(dt * 6.0, 0.0, 1.0))
	if f.state == F_LAND and all_down:
		f.state = F_GROUND


## Am Boden: trippeln zu einem nahen Punkt, stehen, picken (Kopf nickt im Takt der Schritte).
func _ground_step(f: Flock, b: Bird, dt: float) -> void:
	b.state = B_GROUND
	b.fly = move_toward(b.fly, 0.0, dt * 4.0)
	if b.fly > 0.01:
		b.phase += dt * FLAP_RATE
	b.peck = maxf(b.peck - dt, 0.0)
	var to := b.goal - b.pos
	to.y = 0.0
	if to.length() > 0.05:
		var stepv := to.normalized() * minf(WALK_SPEED * dt, to.length())
		b.pos += stepv
		b.step += dt * STEP_RATE
		b.yaw = lerp_angle(b.yaw, atan2(-to.x, -to.z), clampf(dt * 8.0, 0.0, 1.0))
		return
	b.wait -= dt
	if b.wait > 0.0:
		if b.peck <= 0.0 and _rng.randf() < dt * 0.9:
			b.peck = PECK_TIME
		return
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * SPREAD
	b.goal = Vector3(f.center.x + cos(a) * r, f.center.y, f.center.z + sin(a) * r)
	b.wait = _rng.randf_range(0.8, 3.5)


func _draw(f: Flock) -> void:
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
	for i in BIRDS.y:
		if i >= f.birds.size():
			_mm.set_instance_transform(f.first + i, hidden)
			_shadows.set_instance_transform(f.first + i, hidden)
			continue
		var b: Bird = f.birds[i]
		var pitch := 0.0
		var bob := 0.0
		var peck := 0.0
		var lift := 0.0
		if b.state == B_GROUND:
			var walking := Vector2(b.goal.x - b.pos.x, b.goal.z - b.pos.z).length() > 0.05
			if b.peck > 0.0:
				peck = sin(b.peck / PECK_TIME * PI)
				pitch = -0.28 * peck
			elif walking:
				# Taubennicken: der Kopf bleibt im Raum stehen, während der Körper darunter weiterläuft, dann ruckt er vor
				var c := fposmod(b.step, 1.0)
				bob = lerpf(HEAD_THRUST, -HEAD_THRUST, c / 0.78) if c < 0.78 else lerpf(-HEAD_THRUST, HEAD_THRUST, (c - 0.78) / 0.22)
				lift = 0.004 * absf(sin(b.step * PI))   # Watscheln
		else:
			var hv := Vector2(b.vel.x, b.vel.z).length()
			pitch = clampf(atan2(b.vel.y, maxf(hv, 0.5)) * 0.6, -0.4, 0.6) if f.state == F_FLEE else -0.15
		var basis := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, pitch)
		_mm.set_instance_transform(f.first + i, Transform3D(basis.scaled(Vector3.ONE * BIRD_SCALE), b.pos + Vector3.UP * lift))
		_mm.set_instance_custom_data(f.first + i, Color(fmod(b.phase, TAU), b.fly, bob, peck))
		# Kontaktschatten: am Boden voll, beim Auffliegen schnell weg
		var h := b.pos.y - f.center.y
		var k := clampf(1.0 - h / 1.2, 0.0, 1.0)
		if k <= 0.01:
			_shadows.set_instance_transform(f.first + i, hidden)
		else:
			var sb := Basis(Vector3.UP, b.yaw).scaled(Vector3(0.24, 1.0, 0.36) * BIRD_SCALE * (0.6 + 0.4 * k))
			_shadows.set_instance_transform(f.first + i, Transform3D(sb, Vector3(b.pos.x, f.center.y + 0.015, b.pos.z)))
			_shadows.set_instance_custom_data(f.first + i, Color(k, 0.0, 0.0, 0.0))


# ==============================================================================
#  MODELL
# ==============================================================================

## STADTTAUBE (Nutzer 2026-10-28: „gib dir Mühe bei den Tauben, das sieht billig aus“), vorn = -Z, 0,33 m lang vor BIRD_SCALE.
## Rundkörper aus Ellipsoiden (Rumpf mit voller Brust, Hals, Kopf), Kegelschnabel, Augen, Beine mit Zehen, Schwanzfächer aus
## sieben Federn, zwei Flügel aus Arm- und Handteil mit gezackten Schwungfedern. Die Flügel stehen im Mesh GESPREIZT;
## pigeon.gdshader legt sie am Boden nach hinten über den Rücken an und schlägt sie im Flug (Handteil knickt beim Aufschlag ab).
## COLOR.a = Bereich (pigeon.gdshader R_*), UV = Flügel: (Abstand von der Wurzel, Seite ±1), sonst (0, 0). Farben macht der Shader.
const R_BODY := 0.0
const R_NECK := 0.2
const R_HEAD := 0.4
const R_BEAK := 0.55
const R_EYE := 0.65
const R_TAIL := 0.75
const R_LEG := 0.85
const R_WING := 1.0
const WING_ROOT := Vector3(0.042, 0.128, -0.03)

static func _bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rumpf: vorn voller (Brust), hinten schlanker
	_ellipsoid(st, Vector3(0.0, 0.1, 0.005), Vector3(0.056, 0.058, 0.105), R_BODY, 10, 14, 0.25)
	# Hals (schillernd), Kopf, Schnabel, Augen
	_ellipsoid(st, Vector3(0.0, 0.138, -0.072), Vector3(0.033, 0.042, 0.036), R_NECK, 6, 10, 0.0)
	_ellipsoid(st, Vector3(0.0, 0.17, -0.1), Vector3(0.025, 0.025, 0.03), R_HEAD, 6, 10, 0.0)
	_cone(st, Vector3(0.0, 0.166, -0.124), Vector3(0.0, 0.158, -0.152), 0.0085, R_BEAK)
	for sx: float in [-1.0, 1.0]:
		_ellipsoid(st, Vector3(sx * 0.021, 0.175, -0.108), Vector3(0.0065, 0.0065, 0.0065), R_EYE, 4, 6, 0.0)
		# Beine: kurze Stelzen mit Zehen
		_box(st, Vector3(sx * 0.016, 0.022, 0.012), Vector3(0.007, 0.044, 0.007), R_LEG)
		_box(st, Vector3(sx * 0.016, 0.003, 0.0), Vector3(0.012, 0.006, 0.034), R_LEG)
	# Schwanzfächer: sieben Federn, Ende abgerundet
	for k in 7:
		var a := lerpf(-0.42, 0.42, float(k) / 6.0)
		var root := Vector3(0.0, 0.09, 0.09)
		var tip := root + Vector3(sin(a) * 0.115, -0.012, cos(a) * 0.115)
		var w := Vector3(cos(a), 0.0, -sin(a)) * 0.013
		_quad(st, root - w * 0.5, root + w * 0.5, tip + w, tip - w, Vector3.UP, R_TAIL, Vector2.ZERO)
	# Flügel, gespreizt: Vorderkante Wurzel–Ellbogen–Spitze, Hinterkante mit gezackten Arm- und Handschwingen
	for side: float in [-1.0, 1.0]:
		var lead := [Vector2(0.0, -0.005), Vector2(0.06, -0.012), Vector2(0.13, -0.008), Vector2(0.2, 0.0), Vector2(0.26, 0.018),
			Vector2(0.3, 0.04)]
		var trail := [Vector2(0.0, 0.095), Vector2(0.06, 0.1), Vector2(0.13, 0.105), Vector2(0.2, 0.1), Vector2(0.26, 0.085),
			Vector2(0.3, 0.06)]
		for i in lead.size() - 1:
			var l0: Vector2 = lead[i]
			var l1: Vector2 = lead[i + 1]
			var t0: Vector2 = trail[i]
			var t1: Vector2 = trail[i + 1]
			_wing_quad(st, side, l0, l1, t1, t0)
			# Federspitzen an der Hinterkante (Zacken)
			var mid := (t0 + t1) * 0.5 + Vector2(0.0, 0.016 if i < 3 else 0.022)
			_wing_tri(st, side, t0, t1, mid)
	st.index()
	return st.commit()


## Ellipsoid aus Ringen (rings × segs). front_bulge: Brust – vorn (−z) dicker, hinten schlanker.
static func _ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, region: float, rings: int, segs: int, front_bulge: float) -> void:
	var pts: Array = []
	var nrm: Array = []
	for i in rings + 1:
		var th := PI * float(i) / float(rings)
		var row: Array = []
		var nrow: Array = []
		for j in segs + 1:
			var ph := TAU * float(j) / float(segs)
			var dir := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))   # y oben, x seitlich, z längs
			var s := 1.0 - front_bulge * dir.z * 0.5   # vorn (z < 0) größer
			row.append(c + Vector3(dir.x * r.x * s, dir.y * r.y * s, dir.z * r.z))
			nrow.append(Vector3(dir.x / r.x, dir.y / r.y, dir.z / r.z).normalized())
		pts.append(row)
		nrm.append(nrow)
	for i in rings:
		for j in segs:
			_v(st, pts[i][j], nrm[i][j], region, Vector2.ZERO)
			_v(st, pts[i + 1][j], nrm[i + 1][j], region, Vector2.ZERO)
			_v(st, pts[i + 1][j + 1], nrm[i + 1][j + 1], region, Vector2.ZERO)
			_v(st, pts[i][j], nrm[i][j], region, Vector2.ZERO)
			_v(st, pts[i + 1][j + 1], nrm[i + 1][j + 1], region, Vector2.ZERO)
			_v(st, pts[i][j + 1], nrm[i][j + 1], region, Vector2.ZERO)


static func _cone(st: SurfaceTool, base: Vector3, tip: Vector3, radius: float, region: float) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for k in 6:
		var a0 := TAU * float(k) / 6.0
		var a1 := TAU * float(k + 1) / 6.0
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		_v(st, base + n0 * radius, n0, region, Vector2.ZERO)
		_v(st, tip, axis, region, Vector2.ZERO)
		_v(st, base + n1 * radius, n1, region, Vector2.ZERO)


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, region: float) -> void:
	var h := size * 0.5
	var faces := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var ea: Vector3 = (f[1] as Vector3) * h
		var eb: Vector3 = (f[2] as Vector3) * h
		var o := c + n * h
		_quad(st, o - ea - eb, o - ea + eb, o + ea + eb, o + ea - eb, n, region, Vector2.ZERO)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, region: float, uv: Vector2) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		_v(st, p, n, region, uv)


## Flügelpunkt (Spannweite s, Profil z) der Seite side: gespreizt, waagerecht auf Wurzelhöhe
static func _wing_pt(side: float, q: Vector2) -> Vector3:
	return Vector3(side * (WING_ROOT.x + q.x), WING_ROOT.y, WING_ROOT.z + q.y)


static func _wing_quad(st: SurfaceTool, side: float, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for q: Vector2 in [a, b, c, a, c, d]:
		_v(st, _wing_pt(side, q), Vector3.UP, R_WING, Vector2(q.x, side))


static func _wing_tri(st: SurfaceTool, side: float, a: Vector2, b: Vector2, c: Vector2) -> void:
	for q: Vector2 in [a, b, c]:
		_v(st, _wing_pt(side, q), Vector3.UP, R_WING, Vector2(q.x, side))


static func _v(st: SurfaceTool, p: Vector3, n: Vector3, region: float, uv: Vector2) -> void:
	st.set_color(Color(0.0, 0.0, 0.0, region))
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


## Weicher Fleck für den Kontaktschatten (Quad flach am Boden)
static func _shadow_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.orientation = PlaneMesh.FACE_Y
	return q


# ==============================================================================
#  HILFEN
# ==============================================================================

func _pivot() -> Vector3:
	var rig: Variant = _main.get("camera_rig")
	if rig is Node3D and is_instance_valid(rig):
		return (rig as Node3D).global_position
	return Vector3.INF


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _seed() -> int:
	if ResourceLoader.exists(LIFE_SEED_PATH):
		var script: Variant = load(LIFE_SEED_PATH)
		if script is Script:
			for info: Dictionary in (script as Script).get_script_method_list():
				if str(info.get("name", "")) == "mix":
					return int((script as Script).call("mix", ["pigeons", SALT]))
	return hash([Config.CITY_SEED, SALT])
