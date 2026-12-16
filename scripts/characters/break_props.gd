extends RefCounted
## break_props.gd – DIE KLEINTEILE DER PAUSEN: Nudelschale, Essstäbchen, Zigarette, Getränkedose und die Dampf-/Rauchfahne.
## Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor.“ –
## „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“ break_poses.gd hält die Teile in der Hand; die Dampffahne braucht
## auch die Nudelküche (interior_kit._furnish_nudelbar), darum liegt die Werkstatt in einer eigenen Datei, die keine der beiden
## vorlädt (kein preload-Ring).
##
## BILLIG UND GETEILT: Jede Sorte ist EIN Netz (aus Grundkörpern zusammengebacken, Farbe je Eckpunkt) und alle Sorten teilen sich
## EIN Material (shaders/break_props.gdshader, wie ein Figurenmaterial); alle Fahnen teilen sich ein zweites
## (shaders/break_wisp.gdshader). Unterschiede je Person (Dosenfarbe, Glut, Fahnenform) kommen über Instanz-Parameter – kein
## duplicate(), kein neues Material je Pause. Gebacken wird beim ersten Abruf; release() gibt alles frei (Szenenende, optional:
## es sind ein paar Kilobyte).
##
## MASSE IN ECHTER GRÖSSE (ein Mensch hält sie): Schale 15,6 cm Durchmesser, Stäbchen 23 cm, Zigarette 8,5 cm, Dose 12 cm. Aus der
## Spielkamera sind das ein paar Bildpunkte – lesbar machen sie Farbe (rote Lackschale, weiße Zigarette, Neon-Dose), die Glut
## über der Glow-Schwelle und die Bewegung zum Mund (break_poses.gd), nicht die Größe.
##
## KNOTENNAMEN "Weapon_…": clone_fx, conversion_fx, dissolve_fx, agent._clean_copy und das Ausziehen in surgery_tube lassen
## Teilbäume mit diesem Namensanfang aus – ein Klon kopiert keine Zigarette, das Bekehrungsleuchten legt sich nicht über die
## Schale.

const Config = preload("res://scripts/config.gd")
const PROPS_SHADER := preload("res://shaders/break_props.gdshader")
const WISP_SHADER := preload("res://shaders/break_wisp.gdshader")

## Sorten (Schlüssel für mesh())
const BOWL := "bowl"
const BOWL_WHITE := "bowl_white"
const STICKS := "sticks"
const CIGARETTE := "cigarette"
const CAN := "can"

## Längen, die break_poses.gd zum Ausrichten braucht (Meter, Körpergröße egal – Dinge wachsen nicht mit der Hand)
const STICK_REACH := 0.18      # Griff -> Spitze der Stäbchen
const CIG_REACH := 0.07        # Griff -> Glut (der Filter steckt hinter dem Griff)
const CAN_HEIGHT := 0.12
const BOWL_TOP := 0.06         # Oberkante der Schale über ihrem Boden

## Markenfarben der Dosen (Instanz-Parameter tint); Wahl je Person über deren Kennung
const CAN_TINTS := [Color(0.95, 0.18, 0.55), Color(0.15, 0.8, 0.95), Color(0.55, 0.95, 0.2), Color(1.0, 0.5, 0.12),
	Color(0.62, 0.32, 1.0)]

## Farben (vor dem Aufhellen des Shaders)
const LACQUER := Color(0.62, 0.07, 0.06)
const CERAMIC := Color(0.86, 0.85, 0.8)
const RIM_DARK := Color(0.12, 0.1, 0.1)
const BROTH := Color(0.78, 0.5, 0.2)
const NOODLE := Color(0.98, 0.86, 0.5)
const EGG_WHITE := Color(0.95, 0.93, 0.86)
const YOLK := Color(1.0, 0.62, 0.1)
const NORI := Color(0.05, 0.12, 0.08)
const ONION := Color(0.32, 0.72, 0.22)
const BAMBOO := Color(0.86, 0.71, 0.45)
const PAPER := Color(0.93, 0.93, 0.9)
const FILTER := Color(0.85, 0.58, 0.28)
const CAN_TOP := Color(0.72, 0.74, 0.78)

static var _meshes := {}
static var _material: ShaderMaterial = null
static var _wisp_material: ShaderMaterial = null
static var _wisp_quad: QuadMesh = null


## Das eine Material aller Kleinteile.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = PROPS_SHADER
		_material.set_shader_parameter("lighten", Config.CHARACTER_LIGHTEN)
		_material.set_shader_parameter("self_glow", Config.CHARACTER_GLOW)
	return _material


## Das eine Material aller Dampf- und Rauchfahnen.
static func wisp_material() -> ShaderMaterial:
	if _wisp_material == null:
		_wisp_material = ShaderMaterial.new()
		_wisp_material.shader = WISP_SHADER
	return _wisp_material


## Netz einer Sorte (gecacht; NICHT verändern – es ist geteilt).
static func mesh(kind: String) -> ArrayMesh:
	var cached: ArrayMesh = _meshes.get(kind)
	if cached != null:
		return cached
	var parts: Array = []
	match kind:
		BOWL, BOWL_WHITE:
			parts = _bowl(kind == BOWL_WHITE)
		STICKS:
			parts = _sticks()
		CIGARETTE:
			parts = _cigarette()
		CAN:
			parts = _can()
	var built := _bake(parts)
	_meshes[kind] = built
	return built


## Knoten eines Kleinteils: top_level (break_poses setzt seine Weltlage je Bild aus der Hand), ohne Schatten, Name "Weapon_…".
static func node(kind: String, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh(kind)
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.top_level = true
	return mi


## Dampf- oder Rauchfahne: senkrechtes Quad, Unterkante am Ursprung; Breite/Höhe über scale (siehe break_wisp.gdshader).
static func wisp(node_name: String, seed_value: float) -> MeshInstance3D:
	if _wisp_quad == null:
		_wisp_quad = QuadMesh.new()
		_wisp_quad.size = Vector2(1.0, 1.0)
		_wisp_quad.center_offset = Vector3(0.0, 0.5, 0.0)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = _wisp_quad
	mi.material_override = wisp_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.set_instance_shader_parameter("seed", seed_value)
	# Ein Quad von 1 x 1 m, das der Vertex-Shader zur Kamera dreht: die Grenzbox muss jede Drehung fassen, sonst schneidet
	# die Sichtprüfung eine Fahne ab, deren Ursprung knapp außerhalb des Bildes liegt
	mi.custom_aabb = AABB(Vector3(-0.75, 0.0, -0.75), Vector3(1.5, 1.1, 1.5))
	return mi


## Szenenende: geteilte Netze und Materialien los.
static func release() -> void:
	_meshes.clear()
	_material = null
	_wisp_material = null
	_wisp_quad = null


# ==============================================================================
#  NETZE (Teile: [PrimitiveMesh, Transform3D, Color]; Alpha = Sorte, siehe break_props.gdshader)
# ==============================================================================

## Nudelschale, Ursprung = Boden der Schale. Rote Lackschale mit dunklem Rand oder weißes Porzellan; darin Brühe, ein Nudel-
## knäuel aus vier Strängen, ein halbes Ei, ein Blatt Nori und Frühlingszwiebeln.
static func _bowl(white: bool) -> Array:
	var outer := Color(CERAMIC if white else LACQUER, 1.0)
	var parts: Array = []
	parts.append([_frustum(0.078, 0.042, BOWL_TOP, 16), Transform3D(Basis.IDENTITY, Vector3(0.0, BOWL_TOP / 2.0, 0.0)), outer])
	parts.append([_frustum(0.08, 0.08, 0.006, 16), Transform3D(Basis.IDENTITY, Vector3(0.0, BOWL_TOP - 0.003, 0.0)),
		Color(RIM_DARK if not white else Color(0.2, 0.35, 0.7), 1.0)])
	parts.append([_frustum(0.07, 0.07, 0.004, 14), Transform3D(Basis.IDENTITY, Vector3(0.0, BOWL_TOP - 0.006, 0.0)),
		Color(BROTH, 1.0)])
	for i in 4:
		var yaw := 0.7 * float(i) + 0.3
		var at := Vector3(0.012 * cos(float(i) * 2.1), BOWL_TOP - 0.002, 0.012 * sin(float(i) * 2.1))
		parts.append([_box(Vector3(0.1, 0.007, 0.014)), Transform3D(Basis(Vector3.UP, yaw), at), Color(NOODLE, 1.0)])
	parts.append([_ball(0.019), Transform3D(Basis.from_scale(Vector3(1.0, 0.55, 1.0)), Vector3(0.032, BOWL_TOP, 0.012)),
		Color(EGG_WHITE, 1.0)])
	parts.append([_ball(0.009), Transform3D(Basis.from_scale(Vector3(1.0, 0.6, 1.0)), Vector3(0.032, BOWL_TOP + 0.007, 0.012)),
		Color(YOLK, 1.0)])
	parts.append([_box(Vector3(0.04, 0.045, 0.003)), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(-0.035, BOWL_TOP + 0.012, 0.05)),
		Color(NORI, 1.0)])
	for p: Vector3 in [Vector3(-0.02, 0.0, -0.025), Vector3(-0.005, 0.0, -0.035), Vector3(0.012, 0.0, -0.022)]:
		parts.append([_box(Vector3(0.012, 0.006, 0.012)), Transform3D(Basis.IDENTITY, p + Vector3(0.0, BOWL_TOP + 0.001, 0.0)),
			Color(ONION, 1.0)])
	return parts


## Zwei Essstäbchen, Ursprung = Griff, Spitzen nach -Z (STICK_REACH); am Ende hängt ein Nudelfaden.
static func _sticks() -> Array:
	var parts: Array = []
	var stick := _box(Vector3(0.007, 0.007, 0.23))
	for side: float in [-1.0, 1.0]:
		var basis := Basis(Vector3.UP, side * 0.025)
		parts.append([stick, Transform3D(basis, basis * Vector3(side * 0.007, 0.0, -0.065)), Color(BAMBOO, 1.0)])
	parts.append([_box(Vector3(0.005, 0.085, 0.005)), Transform3D(Basis(Vector3.FORWARD, 0.2), Vector3(0.0, -0.04, -STICK_REACH)),
		Color(NOODLE, 1.0)])
	parts.append([_box(Vector3(0.005, 0.06, 0.005)), Transform3D(Basis(Vector3.FORWARD, -0.25), Vector3(0.006, -0.028, -STICK_REACH + 0.01)),
		Color(NOODLE, 1.0)])
	return parts


## Zigarette, Ursprung = Griff zwischen den Fingern, Glut nach -Z (CIG_REACH), Filter hinter dem Griff.
static func _cigarette() -> Array:
	var lying := Basis(Vector3.RIGHT, PI / 2.0)   # Zylinderachse Y -> Z
	return [
		[_frustum(0.0045, 0.0045, 0.06, 8), Transform3D(lying, Vector3(0.0, 0.0, -0.035)), Color(PAPER, 1.0)],
		[_frustum(0.0047, 0.0047, 0.024, 8), Transform3D(lying, Vector3(0.0, 0.0, 0.007)), Color(FILTER, 1.0)],
		[_frustum(0.005, 0.005, 0.009, 8), Transform3D(lying, Vector3(0.0, 0.0, -CIG_REACH)), Color(0.0, 0.0, 0.0, 0.0)],
	]


## Getränkedose, Ursprung = Mitte (Griff), aufrecht. Der Körper trägt die Markenfarbe (tint), ein heller Streifen, Deckel.
static func _can() -> Array:
	return [
		[_frustum(0.033, 0.033, CAN_HEIGHT, 12), Transform3D.IDENTITY, Color(1.0, 1.0, 1.0, 0.5)],
		[_frustum(0.0335, 0.0335, 0.022, 12), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.018, 0.0)), Color(0.92, 0.92, 0.95, 1.0)],
		[_frustum(0.029, 0.031, 0.008, 12), Transform3D(Basis.IDENTITY, Vector3(0.0, CAN_HEIGHT / 2.0 + 0.003, 0.0)), Color(CAN_TOP, 1.0)],
	]


static func _frustum(top: float, bottom: float, height: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _ball(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 5
	return m


## Grundkörper zu EINEM Netz backen, Farbe je Eckpunkt. get_mesh_arrays() rechnet auf der CPU (auch headless).
static func _bake(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var prim: PrimitiveMesh = part[0]
		var xform: Transform3D = part[1]
		var color: Color = part[2]
		var arrays := prim.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices := PackedInt32Array()
		var raw_indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if raw_indices is PackedInt32Array:
			indices = raw_indices
		var normal_basis := xform.basis.inverse().transposed()
		if indices.is_empty():
			for i in verts.size():
				st.set_color(color)
				st.set_normal((normal_basis * normals[i]).normalized())
				st.add_vertex(xform * verts[i])
		else:
			for i in indices:
				st.set_color(color)
				st.set_normal((normal_basis * normals[i]).normalized())
				st.add_vertex(xform * verts[i])
	return st.commit()
