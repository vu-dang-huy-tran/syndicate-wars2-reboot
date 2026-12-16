extends Node3D
## street_scene_props.gd – REQUISITEN DER STRASSENSZENEN (street_scenes.gd): Feuerfass mit Flammen, Glut, Rauch und flackerndem
## Licht, Kofferradio, Kiste + Schild des Predigers, Nudelstand mit Leuchtschrift. Ohne Kollision (Deko; die Szene steht abseits
## der Laufwege, von Hand gesetzt). Lichter brennen nur, solange der Kamera-Pivot näher als LIGHT_RANGE ist (Lichtbudget nahe der
## Kamera, siehe look-lighting-pipeline), das Feuer flackert in _process. Töne meldet build() bei AmbientSounds an (Feuer, Beat).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")

const LIGHT_RANGE := 70.0
const FIRE_SOUND := "res://audio/ambience/fire_barrel.wav"
const BEAT_SOUND := "res://audio/ambience/club_distant.wav"   # Kofferradio spielt den Clubbeat (Nutzer 28.10.)
const PREACH_SIGNS := ["THE NEW EPOCH\nIS COMING", "REPENT\nOR BE LEFT\nBEHIND", "UTOPIA\nIS A LIE", "THE END\nIS NEAR"]
const STALL_SIGNS := ["NOODLES", "RAMEN", "DUMPLINGS", "NOODLE BAR"]

var _main: Node = null
var _mats = null
var _fires: Array = []              # [light, base_energy, Node3D (Szene)]
var _lights: Array[OmniLight3D] = []
var _clock := 0.0
var _rust: StandardMaterial3D
var _dark: StandardMaterial3D
var _wood: StandardMaterial3D
var _cloth: StandardMaterial3D


func setup(main: Node, materials) -> void:
	_main = main
	_mats = materials
	_rust = _flat_mat(Color(0.22, 0.11, 0.06), 0.9)
	_dark = _flat_mat(Color(0.08, 0.08, 0.09), 0.6)
	_wood = _flat_mat(Color(0.32, 0.22, 0.13), 0.85)
	_cloth = _flat_mat(Color(0.55, 0.07, 0.08), 0.8)


## Bodenpunkt: aufs Gehweg-Netz eingerastet (Gehweg liegt über dem Gelände), sonst Geländehöhe.
func ground(p: Vector3) -> Vector3:
	var g := Terrain.height_at(p.x, p.z) if Terrain.active else 0.0
	var map := get_world_3d().navigation_map if is_inside_tree() else RID()
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0:
		var q := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, g + 0.5, p.z))
		if Vector2(q.x - p.x, q.z - p.z).length() < 1.5 and absf(q.y - g) < 0.8:
			return q
	return Vector3(p.x, g + Config.SIDEWALK_HEIGHT, p.z)


## Wie ground, aber INF, wenn dort kein Gehweg-Netz liegt (Haus, Fahrbahn, Wasser)
func ground_strict(p: Vector3) -> Vector3:
	var g := Terrain.height_at(p.x, p.z) if Terrain.active else 0.0
	var map := get_world_3d().navigation_map if is_inside_tree() else RID()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return Vector3.INF
	var q := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, g + 0.5, p.z))
	if Vector2(q.x - p.x, q.z - p.z).length() < 1.0 and absf(q.y - g) < 0.8:
		return q
	return Vector3.INF


func build(kind: String, center: Vector3, yaw: float, index: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Scene_%d_%s" % [index, kind]
	root.position = center
	root.rotation.y = yaw
	add_child(root)
	match kind:
		"fire_barrel":
			_fire_barrel(root, index)
		"boombox":
			_boombox(root, index)
		"preacher":
			_preacher(root, index)
		"food_stall":
			_food_stall(root, index)
	return root


func _process(delta: float) -> void:
	_clock += delta
	var pivot := _pivot()
	for l: OmniLight3D in _lights:
		var near := pivot.is_finite() and Vector2(l.global_position.x - pivot.x, l.global_position.z - pivot.z).length() < LIGHT_RANGE
		if l.visible != near:
			l.visible = near
	for f: Array in _fires:
		var light: OmniLight3D = f[0]
		if not light.visible:
			continue
		var base := float(f[1])
		var k := float(f[2])
		var flick := 0.75 + 0.15 * sin(_clock * 13.0 + k) + 0.1 * sin(_clock * 31.0 + k * 2.3) + 0.08 * sin(_clock * 7.0 + k * 5.1)
		light.light_energy = base * flick


# ==============================================================================
#  ARTEN
# ==============================================================================

func _fire_barrel(root: Node3D, index: int) -> void:
	root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.3, 0.88), _rust, Vector3(0.0, 0.44, 0.0)))
	for y: float in [0.2, 0.62]:
		root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.315, 0.04), _dark, Vector3(0.0, y, 0.0)))
	root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.26, 0.02), _mats.emissive(Color(1.0, 0.35, 0.05), 3.0),
		Vector3(0.0, 0.86, 0.0), false))
	root.add_child(_flames(Vector3(0.0, 0.88, 0.0)))
	root.add_child(_smoke(Vector3(0.0, 1.6, 0.0)))
	var light := _light(Color(1.0, 0.52, 0.18), 2.4, 7.0, Vector3(0.0, 1.3, 0.0))
	root.add_child(light)
	_fires.append([light, 2.4, float(index) * 1.7])
	_sound("fire:%d" % index, FIRE_SOUND, root.position, -8.0, 3.0, 20.0)


func _boombox(root: Node3D, index: int) -> void:
	var box := Node3D.new()
	box.position = Vector3(0.0, 0.0, 0.0)
	box.rotation.y = 0.4
	root.add_child(box)
	box.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.62, 0.32, 0.2)), _dark, Vector3(0.0, 0.16, 0.0)))
	box.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.5, 0.03, 0.03)), _dark, Vector3(0.0, 0.38, 0.0)))
	for x: float in [-0.18, 0.18]:
		var cone := MeshFactory.instance(MeshFactory.cylinder(0.09, 0.02), _mats.emissive(Color(0.1, 0.9, 1.0), 2.5),
			Vector3(x, 0.16, -0.105), false)
		cone.rotation_degrees.x = 90.0
		box.add_child(cone)
	box.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.14, 0.04, 0.01)), _mats.emissive(Color(1.0, 0.2, 0.7), 3.0),
		Vector3(0.0, 0.26, -0.105), false))
	_sound("beat:%d" % index, BEAT_SOUND, root.position, -6.0, 4.0, 26.0)


func _preacher(root: Node3D, index: int) -> void:
	# Kiste hinter ihm, Schild an der Stange neben ihm (zum Publikum = -Z lokal)
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.7, 0.45, 0.5)), _wood, Vector3(0.0, 0.225, 0.55)))
	root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.025, 2.0), _wood, Vector3(0.9, 1.0, 0.05)))
	var paper := _flat_mat(Color(0.85, 0.82, 0.7), 0.9)
	paper.emission_enabled = true
	paper.emission = Color(0.85, 0.82, 0.7) * 0.35   # nachts sonst unlesbar
	var board := MeshFactory.instance(MeshFactory.box(Vector3(0.95, 0.75, 0.03)), paper, Vector3(0.9, 1.75, 0.03))
	root.add_child(board)
	var label := _label(PREACH_SIGNS[index % PREACH_SIGNS.size()], Color(0.55, 0.03, 0.03), 44, 0.0042)
	label.position = Vector3(0.9, 1.75, -0.005)
	label.rotation.y = PI   # Schrift zum Publikum (-Z lokal)
	root.add_child(label)


func _food_stall(root: Node3D, index: int) -> void:
	# Tresen vorn, Koch dahinter (+Z lokal), Kunden davor (-Z lokal); Dach mit Leuchtschild
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(2.2, 1.0, 0.7)), _flat_mat(Color(0.75, 0.73, 0.68), 0.5),
		Vector3(0.0, 0.5, -0.3)))
	root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(2.3, 0.05, 0.85)), _flat_mat(Color(0.5, 0.5, 0.52), 0.3),
		Vector3(0.0, 1.02, -0.3)))
	for x: float in [-1.05, 1.05]:
		for z: float in [-0.6, 0.85]:
			root.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.06, 2.4, 0.06)), _dark, Vector3(x, 1.2, z)))
	var roof := MeshFactory.instance(MeshFactory.box(Vector3(2.6, 0.08, 1.9)), _cloth, Vector3(0.0, 2.42, 0.1))
	roof.rotation.x = 0.12
	root.add_child(roof)
	# Topf mit Glut darunter, Schalenstapel
	root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.22, 0.28), _dark, Vector3(-0.6, 1.18, -0.3)))
	root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.2, 0.02), _mats.emissive(Color(1.0, 0.45, 0.1), 1.5),
		Vector3(-0.6, 1.33, -0.3), false))
	root.add_child(_smoke(Vector3(-0.6, 1.4, -0.3), true))
	for i in 3:
		root.add_child(MeshFactory.instance(MeshFactory.cylinder(0.09, 0.05), _flat_mat(Color(0.9, 0.9, 0.85), 0.4),
			Vector3(0.55, 1.07 + 0.05 * float(i), -0.35)))
	var sign_box := MeshFactory.instance(MeshFactory.box(Vector3(1.9, 0.42, 0.06)), _dark, Vector3(0.0, 2.75, -0.75))
	root.add_child(sign_box)
	var colors := [Color(1.0, 0.25, 0.55), Color(0.2, 1.0, 0.8), Color(1.0, 0.75, 0.2), Color(0.5, 0.6, 1.0)]
	var label := _label(STALL_SIGNS[index % STALL_SIGNS.size()], colors[index % colors.size()], 64, 0.0055)
	label.position = Vector3(0.0, 2.75, -0.79)
	label.rotation.y = PI
	label.modulate = (colors[index % colors.size()] as Color) * 2.2   # über der Glow-Schwelle
	root.add_child(label)
	root.add_child(_light(Color(1.0, 0.75, 0.5), 1.6, 5.0, Vector3(0.0, 2.1, -0.6)))


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

func _flames(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Flames"
	p.position = at
	p.amount = 34
	p.lifetime = 0.7
	p.preprocess = 0.7
	p.visibility_aabb = AABB(Vector3(-1.0, -0.2, -1.0), Vector3(2.0, 2.5, 2.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.0, 0.8, 0.0)
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.6))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(1.9, 1.3, 0.45, 0.9))
	grad.set_color(1, Color(0.9, 0.12, 0.01, 0.0))
	grad.add_point(0.45, Color(1.6, 0.55, 0.08, 0.75))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	gt.use_hdr = true
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.2, 0.34)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _smoke(at: Vector3, thin := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Smoke"
	p.position = at
	p.amount = 8 if thin else 12
	p.lifetime = 3.0
	p.preprocess = 3.0
	p.visibility_aabb = AABB(Vector3(-3.0, -0.5, -3.0), Vector3(6.0, 7.0, 6.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0.25, 0.15, 0.1)
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.3))
	curve.add_point(Vector2(1.0, 1.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(0.35, 0.33, 0.32, 0.0))
	grad.set_color(1, Color(0.25, 0.25, 0.26, 0.0))
	grad.add_point(0.2, Color(0.4, 0.38, 0.36, 0.22 if thin else 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9) if not thin else Vector2(0.5, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat
	p.draw_pass_1 = quad
	return p


var _dot: GradientTexture2D = null

func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


func _light(color: Color, energy: float, light_range: float, at: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.light_cull_mask = Config.SURFACE_LIGHT_MASK
	l.position = at
	l.visible = false
	_lights.append(l)
	return l


func _label(text: String, color: Color, size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l


func _flat_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _sound(key: String, path: String, pos: Vector3, db: float, near: float, far: float) -> void:
	var amb: Variant = _main.get("ambient_sounds") if _main != null else null
	if amb is Object and is_instance_valid(amb):
		(amb as Object).call("add_emitter", key, path, pos, db, near, far)


func _pivot() -> Vector3:
	var rig: Variant = _main.get("camera_rig") if _main != null else null
	if rig is Node3D and is_instance_valid(rig):
		return (rig as Node3D).global_position
	return Vector3.INF
