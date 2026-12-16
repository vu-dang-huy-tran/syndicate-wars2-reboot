extends RefCounted
## outline_post_process.gd – Hängt ein Vollbild-Quad mit Umriss-/Dither-Shader an die Kamera.

const Config = preload("res://scripts/config.gd")
const SHADER := preload("res://shaders/outline_dither.gdshader")


static func attach(camera: Camera3D) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("outline_width", Config.OUTLINE_WIDTH)
	mat.set_shader_parameter("outline_strength", Config.OUTLINE_STRENGTH)
	# Mit Palette dithert der Paletten-Shader am Ende (pixel_viewport.gd), hier also nicht doppelt
	var palette_active := Config.PALETTE   # der Paletten-Shader laeuft jetzt auch in voller Aufloesung
	mat.set_shader_parameter("dither_levels", 0.0 if palette_active else Config.DITHER_LEVELS)
	mat.set_shader_parameter("colored_outlines", Config.COLORED_OUTLINES)
	# Tiefenschärfe; die Schärfeebene führt look_director.gd der Kamera nach
	mat.set_shader_parameter("dof_strength", Config.DOF_STRENGTH)
	mat.set_shader_parameter("dof_range", Config.DOF_RANGE)
	mat.set_shader_parameter("dof_max", Config.DOF_MAX)
	# Lichtstreifen (anamorpher Glow), siehe Config.STREAK_STRENGTH
	mat.set_shader_parameter("streak_strength", Config.STREAK_STRENGTH)
	mat.set_shader_parameter("streak_length", Config.STREAK_LENGTH)
	mat.set_shader_parameter("streak_threshold", Config.STREAK_THRESHOLD)
	# Untergrund-Fokus: wie stark alles außerhalb einer gezeigten Kellergrube abdunkelt (underground_view setzt sw2_ug_focus)
	mat.set_shader_parameter("ug_dim", Config.UNDERGROUND_DIM)
	mat.set_shader_parameter("ug_dim_far", Config.UNDERGROUND_DIM_FAR)
	mat.set_shader_parameter("ug_desat", Config.UNDERGROUND_DESAT)
	mat.render_priority = -128  # Als Erstes im Transparent-Pass -> Regen/Schilder bleiben darüber

	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(2.0, 2.0)
	quad_mesh.flip_faces = true

	var quad := MeshInstance3D.new()
	quad.name = "OutlinePostProcess"
	quad.mesh = quad_mesh
	quad.material_override = mat
	quad.extra_cull_margin = 16384.0  # Nie wegcullen
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(quad)
	return quad
