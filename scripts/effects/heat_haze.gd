extends RefCounted
## heat_haze.gd – Hitzeflimmern (shaders/heat_haze.gdshader): eine zur Kamera gedrehte Fläche über Dampfgullis
## und Feuern, die das Bild dahinter verzerrt. Ein geteiltes Material für alle, ein Quad je Quelle.
## Zum Abschalten im Grafik-Panel: Gruppe "heat_haze" (bestehende) plus `enabled` (künftige Feuer).

const Config = preload("res://scripts/config.gd")
const SHADER := preload("res://shaders/heat_haze.gdshader")

## Vor den Partikeln zeichnen: sonst deckt die Fläche die Dampfballen ab (siehe Shader-Kopf).
const RENDER_PRIORITY := -10

static var enabled: bool = Config.HEAT_HAZE
static var _material: ShaderMaterial


## Fläche width x height Meter, Fuß bei pos (lokal zu parent).
static func attach(parent: Node3D, pos: Vector3, width: float, height: float) -> MeshInstance3D:
	if not enabled:
		return null
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.render_priority = RENDER_PRIORITY
	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)
	quad.center_offset = Vector3(0.0, height / 2.0, 0.0)
	var mesh := MeshInstance3D.new()
	mesh.name = "HeatHaze"
	mesh.mesh = quad
	mesh.material_override = _material
	mesh.position = pos
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh.extra_cull_margin = height  # Billboard dreht sich, die AABB des Quads reicht nicht
	mesh.add_to_group("heat_haze")
	parent.add_child(mesh)
	return mesh
