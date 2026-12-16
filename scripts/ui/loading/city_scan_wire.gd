extends MeshInstance3D
## city_scan_wire.gd – HOLO-SCAN DER STADT nach dem Durchbruch (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass
## aufwendiger, das muss ein Augenschmaus sein“; Drehbuch ORBITAL INSERTION, Beat 8–9, im Kopf von loading_view.gd).
## Jedes Haus im Umkreis RADIUS um den Trupp wächst als Drahtquader in Fraktionsfarbe vom Grundriss auf seine Höhe – in
## einer Welle, die mit LoadingView.SCAN_SPEED vom Trupp ausläuft, genau wie die Landewelle des Holo-Rasters (beide lesen
## sich als EIN Scan). Eine helle Linie klettert jeden Quader hinauf, das Dach blitzt, wenn er steht; später blendet er
## von unten nach oben aus, und das echte Haus „materialisiert“ sich darin (city_scan_wire.gdshader).
##
## EIN ZEICHENAUFRUF: alle Quader in EINEM ArrayMesh aus Linien (je Quader 12 Kanten = 24 Eckpunkte, höchstens
## MAX_BOXES). Je Eckpunkt in CUSTOM0: Verzögerung, Unter- und Oberkante, Dachecke ja/nein – der Shader schiebt die
## Dachecken nach der Zeit hoch, GDScript setzt nur scan_t. Quelle: main.interiors.entries (Körper-Ursprung = Mitte des
## Quaders, gedreht über den Körper); ganz in einem anderen liegende Grundrisse fallen weg.
##
## VORWÄRMEN: intro_screen baut das Netz in finish() VOR dem Warten auf ruhige Bilder, mit fade 0 – die Pipeline wird
## unter dem stehenden Ladebild übersetzt, nicht beim Durchbruch. Gibt es keine Häuser (leere freie Karte), gibt es
## keinen Scan (create liefert null) – der Rest des Zooms läuft wie sonst.
##
## ÖFFENTLICH
##   static func create(entries: Array, squad: Vector3, tint: Color, speed: float) -> MeshInstance3D   (null = keine Häuser)
##   func set_scan(scan_t: float, fade: float, out_k: float) -> void
##   func count(scan_t: float) -> int     Quader, deren Welle schon angekommen ist (Zähler der Telemetrie)
##   func total() -> int

const SHADER_PATH := "res://scripts/ui/loading/city_scan_wire.gdshader"
const MAX_BOXES := 300
const RADIUS := 280.0
const RISE := 0.42                  # so lange wächst ein Quader (s) – wie rise im Shader
## Kanten eines Quaders über die Eckindizes (Bit 0 = +x, Bit 1 = +y/Dach, Bit 2 = +z)
const EDGES := [[0, 1], [1, 5], [5, 4], [4, 0], [2, 3], [3, 7], [7, 6], [6, 2], [0, 2], [1, 3], [4, 6], [5, 7]]

var _mat: ShaderMaterial
var _delays := PackedFloat32Array()   # aufsteigend (die Quader sind nach Abstand sortiert)


static func create(entries: Array, squad: Vector3, tint: Color, speed: float) -> MeshInstance3D:
	var shader := load(SHADER_PATH) as Shader
	if shader == null or entries.is_empty():
		return null
	var cands: Array = []
	for entry: Variant in entries:
		if not (entry is Object):
			continue
		var body: Variant = (entry as Object).get("body")
		var box: Variant = (entry as Object).get("size")
		if not is_instance_valid(body) or not (body is Node3D) or not (box is Vector3):
			continue
		var node := body as Node3D
		if not node.is_inside_tree():
			continue
		var at := node.global_position
		var d := Vector2(at.x - squad.x, at.z - squad.z).length()
		if d <= RADIUS:
			cands.append([d, node, box])
	if cands.is_empty():
		return null
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var verts := PackedVector3Array()
	var custom := PackedFloat32Array()
	var rects: Array[Rect2] = []
	var delays := PackedFloat32Array()
	for cand: Array in cands:
		if rects.size() >= MAX_BOXES:
			break
		var node: Node3D = cand[1]
		var half: Vector3 = (cand[2] as Vector3) * 0.5
		var xf := node.global_transform
		var corners: Array[Vector3] = []
		for i in 8:
			corners.append(xf * Vector3(half.x * (1.0 if i & 1 else -1.0), half.y * (1.0 if i & 2 else -1.0),
				half.z * (1.0 if i & 4 else -1.0)))
		var foot := Rect2(Vector2(corners[0].x, corners[0].z), Vector2.ZERO)
		var base_y := corners[0].y
		var top_y := corners[0].y
		for c: Vector3 in corners:
			foot = foot.expand(Vector2(c.x, c.z))
			base_y = minf(base_y, c.y)
			top_y = maxf(top_y, c.y)
		var nested := false
		for other: Rect2 in rects:
			if other.grow(0.05).encloses(foot):
				nested = true
				break
		if nested:
			continue
		rects.append(foot)
		var delay := float(cand[0]) / maxf(speed, 1.0)
		delays.append(delay)
		for edge: Array in EDGES:
			for idx: int in edge:
				var p: Vector3 = corners[idx]
				var top := 1.0 if idx & 2 else 0.0
				verts.append(Vector3(p.x, base_y if top < 0.5 else top_y, p.z))
				custom.append_array(PackedFloat32Array([delay, base_y, top_y, top]))
	if verts.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var script: GDScript = load("res://scripts/ui/loading/city_scan_wire.gd")
	var wire: MeshInstance3D = script.new()
	wire.name = "CityScanWire"
	wire.mesh = mesh
	wire.top_level = true
	wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("squad", Vector2(squad.x, squad.z))
	mat.set_shader_parameter("radius", RADIUS)
	mat.set_shader_parameter("rise", RISE)
	mat.set_shader_parameter("fade", 0.0)
	mat.set_shader_parameter("scan_t", -10.0)
	wire.material_override = mat
	wire.call("_adopt", mat, delays)
	return wire


func _adopt(mat: ShaderMaterial, delays: PackedFloat32Array) -> void:
	_mat = mat
	_delays = delays


func set_scan(scan_t: float, fade: float, out_k: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("scan_t", scan_t)
	_mat.set_shader_parameter("fade", fade)
	_mat.set_shader_parameter("out_k", out_k)


func count(scan_t: float) -> int:
	return _delays.bsearch(scan_t, true)


func total() -> int:
	return _delays.size()
