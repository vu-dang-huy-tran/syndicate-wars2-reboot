extends MeshInstance3D
## scan_laser.gd – Hellblauer Laser-Scanner der Polizei, jeden Frame neu aufgebaut:
##   - leuchtender Punkt am Visier des Polizisten
##   - mehrere dünne Laserstrahlen mit laufenden Lichtimpulsen, die sich beim Start aus einem Punkt aufspreizen
##   - schwacher Lichtfächer zwischen den Strahlen
##   - grelle Scanlinie quer über den Körper, die von Kopf bis Fuß auf und ab fährt,
##     mit zwei nachleuchtenden Linien dahinter
##   - zum Abschluss ein Ring, der sich um die Füße ausbreitet ("Scan abgeschlossen")
## Ein blaues Licht wandert mit der Scanlinie und färbt die Person.

const SHADER := preload("res://shaders/scan_laser.gdshader")

const HALF_WIDTH := 0.45       # halbe Breite der Scanlinie am Körper
const SWEEP_PERIOD := 1.5      # Sekunden für einmal hoch und runter
const BEAM_COUNT := 5
const BEAM_WIDTH := 0.045
const SPREAD_TIME := 0.35      # so lange spreizen sich die Strahlen beim Start auf
const RING_START := 0.82       # ab diesem Scan-Fortschritt erscheint der Abschluss-Ring
const RING_SEGMENTS := 20
const LIGHT_COLOR := Color(0.3, 0.75, 1.0)

var _mesh := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _light := OmniLight3D.new()
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "ScanLaser"
	top_level = true  # Eckpunkte in Weltkoordinaten
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16.0
	_material.shader = SHADER
	material_override = _material
	_light.light_color = LIGHT_COLOR
	_light.omni_range = 2.8
	_light.shadow_enabled = false
	add_child(_light)
	_rng.randomize()
	set_intensity(0.0)


## Andere Farbe als das Polizei-Hellblau (Clone Shield: mintgrün, clone_orders.gd). Der fast weiße Kern wird zur
## Farbe hin getönt, sonst liest sich jeder Scanner als Polizei.
func set_color(color: Color) -> void:
	_material.set_shader_parameter("laser_color", color)
	_material.set_shader_parameter("core_color", color.lerp(Color.WHITE, 0.7))
	_light.light_color = color


## Ein-/Ausblenden (0..1).
func set_intensity(value: float) -> void:
	_material.set_shader_parameter("intensity", value)
	_light.visible = value > 0.01
	_light.light_energy = 3.0 * value


## Pro Frame: origin = Quelle am Visier, target_base = Fußpunkt der Person, progress = Scan-Fortschritt 0..1.
func update_beam(origin: Vector3, target_base: Vector3, target_height: float, delta: float, progress: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else origin + Vector3.UP * 30.0

	var sweep := 0.5 - 0.5 * cos(_time * TAU / SWEEP_PERIOD)
	var direction := signf(sin(_time * TAU / SWEEP_PERIOD))  # +1 = Linie fährt nach oben
	var height := lerpf(0.1, target_height, sweep)
	var center := target_base + Vector3.UP * height
	var to_center := center - origin
	var spread := smoothstep(0.0, SPREAD_TIME, _time)
	var side := to_center.cross(Vector3.UP).normalized() * HALF_WIDTH * spread

	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)

	# Lichtfächer
	_vertex(origin, Vector2(0.5, 0.0), Color(0.7, 1.0, 0.0, 0.0))
	_vertex(center - side, Vector2(0.5, 1.0), Color(0.7, 1.0, 0.0, 0.0))
	_vertex(center + side, Vector2(0.5, 1.0), Color(0.7, 1.0, 0.0, 0.0))

	# Einzelne Laserstrahlen mit leichtem Zittern am Körper
	for i in BEAM_COUNT:
		var t := float(i) / float(BEAM_COUNT - 1) * 2.0 - 1.0
		var jitter := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * 0.015
		_line(origin, center + side * t + jitter, BEAM_WIDTH, 4.0, float(i) / BEAM_COUNT, eye)

	# Scanlinie auf dem Körper: grelle Linie, breiter Schein, zwei Nachleuchtlinien gegen die Fahrtrichtung
	_line(center - side, center + side, 0.07, 10.0, 0.9, eye)
	_line(center - side * 1.05, center + side * 1.05, 0.3, 1.2, 0.3, eye)
	for echo: float in [1.0, 2.0]:
		var trail := center - Vector3.UP * direction * 0.07 * echo
		_line(trail - side * 0.9, trail + side * 0.9, 0.04, 4.0 / echo, 0.5 + echo * 0.1, eye)

	# Leuchtpunkt an der Quelle
	_dot(origin, 0.3, 8.0, eye)

	# Abschluss: Ring breitet sich um die Füße aus
	if progress > RING_START:
		var ring := (progress - RING_START) / (1.0 - RING_START)
		var radius := 0.25 + ring * 1.1
		var ground := target_base + Vector3.UP * 0.05
		for s in RING_SEGMENTS:
			var a0 := TAU * s / RING_SEGMENTS
			var a1 := TAU * (s + 1) / RING_SEGMENTS
			_line(ground + Vector3(cos(a0), 0.0, sin(a0)) * radius, ground + Vector3(cos(a1), 0.0, sin(a1)) * radius,
				0.09, 8.0 * (1.0 - ring), 0.2, eye)

	_mesh.surface_end()
	_light.global_position = center - to_center.normalized() * 0.5


func _vertex(pos: Vector3, uv: Vector2, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_set_uv(uv)
	_mesh.surface_add_vertex(pos)


## Dünnes, zur Kamera gedrehtes Band von a nach b.
func _line(a: Vector3, b: Vector3, width: float, brightness: float, seed_value: float, eye: Vector3) -> void:
	var along := b - a
	var to_eye := eye - (a + b) * 0.5
	var across := along.cross(to_eye).normalized() * width * 0.5
	var color := Color(brightness, 0.0, seed_value, 0.0)
	_vertex(a - across, Vector2(0.0, 0.0), color)
	_vertex(b - across, Vector2(0.0, 1.0), color)
	_vertex(b + across, Vector2(1.0, 1.0), color)
	_vertex(a - across, Vector2(0.0, 0.0), color)
	_vertex(b + across, Vector2(1.0, 1.0), color)
	_vertex(a + across, Vector2(1.0, 0.0), color)


## Runder Leuchtpunkt, zur Kamera gedreht.
func _dot(pos: Vector3, size: float, brightness: float, eye: Vector3) -> void:
	var forward := (eye - pos).normalized()
	var right := forward.cross(Vector3.UP).normalized() * size * 0.5
	var up := right.cross(forward).normalized() * size * 0.5
	var color := Color(brightness, 0.0, 0.0, 1.0)
	_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(pos + right - up, Vector2(1.0, 0.0), color)
	_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(pos - right + up, Vector2(0.0, 1.0), color)
