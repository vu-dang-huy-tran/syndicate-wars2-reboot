extends RefCounted
## editor_overlay.gd – Zeichenhilfen der Freiform-Werkzeuge (Straßen, Häuser): Bänder, Kästchen, Punkte und Pfeile
## flach über dem Boden, IMMER obenauf (keine Tiefenprüfung) und mit Farbe je Ecke – so braucht ein Werkzeug nur EIN
## MeshInstance3D mit EINEM ImmediateMesh für Vorschau, Griffe und Führungslinien.
##
## Warum Bänder statt Linien: PRIMITIVE_LINES sind immer 1 Pixel breit und gehen aus 250 m Draufsicht im Bodenmuster
## unter. Die Bänder bekommen ihre Breite vom Kameraabstand (px_width) und bleiben so auf jeder Zoomstufe gleich dick.

const Terrain = preload("res://scripts/world/terrain.gd")

## Abstand über der begehbaren Oberfläche: über Gehweg, Bordstein und Vorschauband, unter jedem Dach
const LIFT := 0.35


## Leeres Zeichen-Mesh unter host (unbeleuchtet, durchscheinend, Vertex-Farben, immer oben)
static func make(host: Node, node_name: String, priority := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.no_depth_test = true
	mat.render_priority = priority
	mi.material_override = mat
	mi.mesh = ImmediateMesh.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	return mi


## Zeichnen beginnen: leert das Mesh und öffnet eine Dreiecksfläche. Das unsichtbare Startdreieck ist Absicht –
## surface_end ohne eine einzige Ecke meldet einen Fehler, und nicht jede Vorschau zeichnet etwas.
static func begin(mi: MeshInstance3D) -> ImmediateMesh:
	var m := mi.mesh as ImmediateMesh
	m.clear_surfaces()
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		m.surface_set_color(Color(0.0, 0.0, 0.0, 0.0))
		m.surface_add_vertex(Vector3.ZERO)
	return m


## Bandbreite in Metern, die bei diesem Kameraabstand etwa px Bildpunkte ergibt (grob, aber stabil beim Zoomen)
static func px_width(cam_distance: float, px := 3.0) -> float:
	return clampf(cam_distance * 0.0016 * px, 0.06, 6.0)


static func y_at(p: Vector2, lift := LIFT) -> float:
	return Terrain.ground_at(p.x, p.y) + lift


## Band entlang pts (x/z). Muss zwischen surface_begin(PRIMITIVE_TRIANGLES) und surface_end stehen.
static func band(m: ImmediateMesh, pts: PackedVector2Array, width: float, color: Color, lift := LIFT) -> void:
	if pts.size() < 2:
		return
	var half := width * 0.5
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		if d.length_squared() < 0.0001:
			continue
		var n := Vector2(-d.y, d.x).normalized() * half
		var ya := y_at(a, lift)
		var yb := y_at(b, lift)
		_quad(m, Vector3(a.x + n.x, ya, a.y + n.y), Vector3(b.x + n.x, yb, b.y + n.y),
			Vector3(b.x - n.x, yb, b.y - n.y), Vector3(a.x - n.x, ya, a.y - n.y), color)


## Gestrichelte Führungslinie (15°-Raster, Verlängerung der Straße)
static func dashed(m: ImmediateMesh, a: Vector2, b: Vector2, width: float, dash: float, color: Color) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var dir := (b - a) / length
	var s := 0.0
	while s < length:
		var e := minf(s + dash, length)
		band(m, PackedVector2Array([a + dir * s, a + dir * e]), width, color)
		s += dash * 2.0


## Geschlossener Umriss (Hausgrundriss, Griffkästchen)
static func outline(m: ImmediateMesh, poly: PackedVector2Array, width: float, color: Color, lift := LIFT) -> void:
	if poly.size() < 2:
		return
	var closed := poly.duplicate()
	closed.append(poly[0])
	band(m, closed, width, color, lift)


## Gefüllte Fläche (konvex, als Fächer) – für den Hausgrundriss unter dem Geist
static func fill(m: ImmediateMesh, poly: PackedVector2Array, color: Color, lift := LIFT) -> void:
	if poly.size() < 3:
		return
	var y0 := y_at(poly[0], lift)
	for i in range(1, poly.size() - 1):
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(poly[0].x, y0, poly[0].y))
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(poly[i].x, y0, poly[i].y))
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(poly[i + 1].x, y0, poly[i + 1].y))


static func square(m: ImmediateMesh, c: Vector2, half: float, color: Color, width: float) -> void:
	outline(m, PackedVector2Array([c + Vector2(-half, -half), c + Vector2(half, -half), c + Vector2(half, half),
		c + Vector2(-half, half)]), width, color)


static func disc(m: ImmediateMesh, c: Vector2, r: float, color: Color, segments := 12) -> void:
	var y := y_at(c)
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(c.x, y, c.y))
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r))
		m.surface_set_color(color)
		m.surface_add_vertex(Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r))


static func plus(m: ImmediateMesh, c: Vector2, r: float, width: float, color: Color) -> void:
	band(m, PackedVector2Array([c + Vector2(-r, 0.0), c + Vector2(r, 0.0)]), width, color)
	band(m, PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(0.0, r)]), width, color)


## Pfeil von from in Richtung dir (Türpfeil der Häuser)
static func arrow(m: ImmediateMesh, from: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	if dir.length_squared() < 0.0001:
		return
	var d := dir.normalized()
	var tip := from + d * length
	band(m, PackedVector2Array([from, tip - d * length * 0.3]), width, color)
	var n := Vector2(-d.y, d.x) * length * 0.28
	var base := tip - d * length * 0.4
	var y := y_at(tip)
	m.surface_set_color(color)
	m.surface_add_vertex(Vector3(tip.x, y, tip.y))
	m.surface_set_color(color)
	m.surface_add_vertex(Vector3(base.x + n.x, y, base.y + n.y))
	m.surface_set_color(color)
	m.surface_add_vertex(Vector3(base.x - n.x, y, base.y - n.y))


## Senkrechte Kante als schmales Band (Hausgeist: Höhe sichtbar machen). Zeigt zur Kamera nur ungefähr – reicht.
static func post(m: ImmediateMesh, p: Vector2, y0: float, y1: float, width: float, color: Color) -> void:
	var h := width * 0.5
	_quad(m, Vector3(p.x - h, y0, p.y), Vector3(p.x + h, y0, p.y), Vector3(p.x + h, y1, p.y), Vector3(p.x - h, y1, p.y), color)
	_quad(m, Vector3(p.x, y0, p.y - h), Vector3(p.x, y0, p.y + h), Vector3(p.x, y1, p.y + h), Vector3(p.x, y1, p.y - h), color)


## Waagrechter Umriss in fester Höhe (Dachkante des Hausgeists)
static func ring_at(m: ImmediateMesh, poly: PackedVector2Array, y: float, width: float, color: Color) -> void:
	if poly.size() < 2:
		return
	var h := width * 0.5
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		if d.length_squared() < 0.0001:
			continue
		var n := Vector2(-d.y, d.x).normalized() * h
		_quad(m, Vector3(a.x + n.x, y, a.y + n.y), Vector3(b.x + n.x, y, b.y + n.y),
			Vector3(b.x - n.x, y, b.y - n.y), Vector3(a.x - n.x, y, a.y - n.y), color)


static func _quad(m: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		m.surface_set_color(color)
		m.surface_add_vertex(v)
