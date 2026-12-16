extends MultiMeshInstance3D
## scope_trace.gd – ZIELFERNROHR (2026-11-25): Kugelspur VON HINTEN für den eigenen Visier-Schuss (Vertrag S/zielfernrohr/VERTRAG.md
## §4.5, Befund 5). Nur lokal: Für den eigenen Visier-Schützen baut combat Fx.tracer/bullet_wake/muzzle_flash nicht (das Band
## entartet von hinten zu einem Klecks) und meldet stattdessen combat.scope_shot(muzzle, path, stats). Hier entsteht daraus:
##   * K = clamp(Länge/3, 10, 60) zur Kamera gedrehte Scheiben entlang des Wegs (auch geknickt um Schwarze Löcher), Start 1,5 m vor
##     dem Auge (nicht an der Mündung), Darstell-Tempo 650 m/s (70 m dauern 0,11 s). Jede Scheibe erscheint, wenn die Kugel sie
##     passiert: r 0,12 -> 0,55 m in 0,5 s, radialer Bildversatz 0,018 -> 0, Mitte auf einer Schraube r 0,05 m ("Drall").
##   * Kern: blauweißer Kugelpunkt 0,05 m, Stärke 2,2, mit 0,6 m Schweif, nur die ersten 0,2 s.
## EIN MultiMesh, EIN Material, Alter/Stärke in INSTANCE_CUSTOM, EINE _process-Schleife, kein Tween je Scheibe (Staubwolken-Ruckler).
## Höchstens 2 Spuren zugleich; nach 0,8 s ist alles unsichtbar (visible_instance_count = 0).
## Netz und Material entstehen in _ready mit instance_count 64 (Nullskala) – pipeline_warmup braucht instance_count > 0.
## Modul-Schnittstelle §2.3: setup(main, rig) nach world_ready; Geschwister des Kamera-Pivots.

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const HeatHaze = preload("res://scripts/effects/heat_haze.gd")
const SHADER := preload("res://shaders/scope_trace.gdshader")

const SLOTS := 64              # Plätze im MultiMesh (eine Spur braucht höchstens 60 Scheiben + Kern + Schweif)
const MAX_TRACES := 2
const SPEED := 650.0           # Darstell-Tempo der Kugel (m/s)
const START := 1.5             # erste Scheibe so weit vor dem Auge
const DISC_MIN := 10
const DISC_MAX := 60
const DISC_STEP := 3.0         # eine Scheibe je 3 m Weg
const DISC_LIFE := 0.5
const DISC_R0 := 0.12
const DISC_R1 := 0.55
const DISC_PUSH := 0.018       # radialer Bildversatz (Bildschirmanteil) beim Durchgang
const TWIST_R := 0.05          # Drall: Radius der Schraube
const TWIST_PITCH := 9.0       # ... eine Umdrehung je 9 m
const CORE_R := 0.05
const CORE_GAIN := 2.2
const CORE_LIFE := 0.2
const CORE_MAX_PX := 14.0      # Kern höchstens so groß im Bild (1080): nah am Auge wäre 0,05 m sonst ein Ball über dem Ziel
const CORE_MIN_PX := 1.6       # ... und mindestens so groß (fern)
const TAIL := 0.6
const TOTAL_LIFE := 0.8

var _combat: Object = null
var _traces: Array = []        # je Spur: {"t0": float, "pts": PackedVector3Array, "cum": PackedFloat32Array, "len": float, "k": int, "phase": float}
var _shown := 0                # zuletzt belegte Plätze (zum Nullsetzen)
var _hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)


func _init() -> void:
	name = "ScopeTrace"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = false
	mm.mesh = quad
	mm.instance_count = SLOTS
	for i in SLOTS:
		mm.set_instance_transform(i, _hidden)
		mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	# Die Scheiben stehen irgendwo in der Stadt: nie wegcullen (sichtbar ist der Knoten ohnehin nur 0,8 s je Schuss)
	mm.custom_aabb = AABB(Vector3(-100000.0, -2000.0, -100000.0), Vector3(200000.0, 4000.0, 200000.0))
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = HeatHaze.RENDER_PRIORITY   # wie shock_lens/bullet_wake: vor den Partikeln
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16384.0
	top_level = true
	visible = false


## §2.3: einmal nach world_ready. Ohne Signal combat.scope_shot (Trupp KAMERA) bleibt das Modul still.
func setup(main: Node, _rig: Node3D) -> void:
	if main == null:
		return
	_combat = main.get("combat")
	if _combat != null and _combat.has_signal("scope_shot"):
		var cb := Callable(self, "_on_scope_shot")
		if not _combat.is_connected("scope_shot", cb):
			_combat.connect("scope_shot", cb)


## Parameter bewusst ungetypt: combat meldet hit["path"] (PackedVector3Array) oder [muzzle, hit.point] (Array) – beides geht.
func _on_scope_shot(_muzzle, path_in, _stats) -> void:
	var path := PackedVector3Array()
	if path_in is PackedVector3Array:
		path = path_in
	elif path_in is Array:
		for v in path_in:
			if v is Vector3:
				path.append(v)
	if path.size() < 2 or not ScopeState.world:
		return
	var eye := ScopeState.eye
	var start := eye + ScopeState.look.normalized() * START
	# Weg ab 1,5 m vor dem Auge: dann die Knicke und das Ende des Schusses (die Mündung liegt 0,35 m tiefer, beide laufen im Ziel zusammen)
	var pts := PackedVector3Array([start])
	for i in range(1, path.size()):
		if path[i].distance_squared_to(pts[pts.size() - 1]) > 0.0001:
			pts.append(path[i])
	if pts.size() < 2:
		return
	var cum := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
		cum.append(total)
	if total < 3.0:
		return
	var k := clampi(int(total / DISC_STEP), DISC_MIN, DISC_MAX)
	while _traces.size() >= MAX_TRACES:
		_traces.pop_front()
	_traces.append({"t0": _now(), "pts": pts, "cum": cum, "len": total, "k": k, "phase": randf() * TAU})
	visible = true


func _process(_delta: float) -> void:
	if _traces.is_empty():
		if _shown > 0 or visible:
			_clear_from(0)
			multimesh.visible_instance_count = 0
			visible = false
		return
	var now := _now()
	var alive: Array = []
	for tr in _traces:
		if now - float(tr["t0"]) <= TOTAL_LIFE:
			alive.append(tr)
	_traces = alive
	if _traces.is_empty():
		_clear_from(0)
		multimesh.visible_instance_count = 0
		visible = false
		return
	var mm := multimesh
	var slot := 0
	var cam_pos := ScopeState.eye
	var tan_half := tan(deg_to_rad(maxf(ScopeState.fov, 1.0)) * 0.5)
	# neueste Spur zuerst: reichen die Plätze nicht, fehlen der älteren die letzten Scheiben
	for ti in range(_traces.size() - 1, -1, -1):
		var tr: Dictionary = _traces[ti]
		var age := now - float(tr["t0"])
		var pts: PackedVector3Array = tr["pts"]
		var cum: PackedFloat32Array = tr["cum"]
		var total := float(tr["len"])
		var k := int(tr["k"])
		var phase := float(tr["phase"])
		# Kern und Schweif
		if age < CORE_LIFE and slot + 2 <= SLOTS:
			var sb := minf(age * SPEED, total)
			var tip := _at(pts, cum, sb)
			var gain := CORE_GAIN * sqrt(1.0 - age / CORE_LIFE)
			var dist := maxf(cam_pos.distance_to(tip), 0.5)
			var per_px := 2.0 * dist * tan_half / 1080.0     # Meter je 1080er-Bildpunkt in dieser Entfernung
			var r := clampf(CORE_R, per_px * CORE_MIN_PX, per_px * CORE_MAX_PX)
			mm.set_instance_transform(slot, Transform3D(Basis.IDENTITY, tip))
			mm.set_instance_custom_data(slot, Color(1.0, gain, r, 0.0))
			slot += 1
			var tail_from := _at(pts, cum, maxf(sb - TAIL, 0.0))
			var half := (tip - tail_from) * 0.5
			if half.length_squared() > 0.000001:
				var axis_basis := Basis(half, Vector3.ZERO, Vector3.ZERO)
				mm.set_instance_transform(slot, Transform3D(axis_basis, tail_from + half))
				mm.set_instance_custom_data(slot, Color(2.0, gain, r * 0.7, 0.0))
				slot += 1
		# Scheiben
		for j in k:
			if slot >= SLOTS:
				break
			var s := total * float(j) / float(maxi(k - 1, 1))
			var a := age - s / SPEED
			if a < 0.0 or a > DISC_LIFE:
				continue
			var u := a / DISC_LIFE
			var e := 1.0 - (1.0 - u) * (1.0 - u)
			var pos := _at(pts, cum, s)
			var fwd := _dir_at(pts, cum, s)
			var side := fwd.cross(Vector3.UP)
			if side.length_squared() < 0.0001:
				side = fwd.cross(Vector3.RIGHT)
			side = side.normalized()
			var up := side.cross(fwd).normalized()
			var tw := phase + s / TWIST_PITCH * TAU
			pos += (side * cos(tw) + up * sin(tw)) * TWIST_R
			mm.set_instance_transform(slot, Transform3D(Basis.IDENTITY, pos))
			mm.set_instance_custom_data(slot, Color(0.0, u, lerpf(DISC_R0, DISC_R1, e), DISC_PUSH * (1.0 - u) * (1.0 - u)))
			slot += 1
	_clear_from(slot)
	mm.visible_instance_count = slot
	visible = slot > 0


## Plätze ab `from` bis zum zuletzt benutzten unsichtbar machen
func _clear_from(from: int) -> void:
	var mm := multimesh
	if mm == null:
		return
	for i in range(from, mini(_shown, SLOTS)):
		mm.set_instance_transform(i, _hidden)
	_shown = from


## Punkt in Meter s längs des Wegs
func _at(pts: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Vector3:
	for i in range(1, pts.size()):
		if s <= cum[i] or i == pts.size() - 1:
			var seg := maxf(cum[i] - cum[i - 1], 0.0001)
			return pts[i - 1].lerp(pts[i], clampf((s - cum[i - 1]) / seg, 0.0, 1.0))
	return pts[pts.size() - 1]


## Richtung des Abschnitts bei Meter s
func _dir_at(pts: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Vector3:
	for i in range(1, pts.size()):
		if s <= cum[i] or i == pts.size() - 1:
			var d := pts[i] - pts[i - 1]
			return d.normalized() if d.length_squared() > 0.000001 else Vector3.FORWARD
	return Vector3.FORWARD


static func _now() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0
