extends Node3D
## launch_hologram.gd – DIE LAGEKARTE DES EINSATZES ALS 3D-HOLOGRAMM ÜBER DEM PROJEKTOR (Nutzerwunsch 2026-10-05:
## „wenn ich die Mission starte, soll mit dem Hintergrund noch was Cooles passieren“). launch_sequence.gd stellt es
## auf die Linse, lässt es wachsen, kreisen und stürzt dann mit der Kamera hinein.
##
## QUELLE: BriefingData.summary(data).map – dieselbe Karte, die das Briefing zeigt (Straßen, Häuser, Objekte, Zonen,
## Marker). Rasterstadt: die Karte kennt nur das Straßenraster (grid/spacing/extent) – die Blöcke bekommen hier Türme
## nach einem festen Würfel je Block (gleiche Karte = gleiches Hologramm, kein Zufall je Start). Freie Karte: Straßen als
## Bänder, Häuser als Grundrisse mit Höhe aus einem Würfel ihrer Lage. generic = true (FREE ROAM): eine Rasterstadt um
## den Mittelpunkt, der Trupp in der Mitte.
##
## MASSE: Die Geometrie liegt in Plattenmaßen – Platte Radius 1, y = Höhe darüber. Die Karte (frame: Kantenlänge size)
## passt mit ihren Ecken ganz hinein (size · FRAME_FIT), Höhen sind übertrieben (HEIGHT_SCALE), damit die Stadt aus der
## Schräge als Stadt liest, und gedeckelt (MAX_HEIGHT). Der Knoten wird von außen auf RADIUS Meter skaliert.
##
## ZEICHNUNG: drei Netze mit dem Shader menu_hologram – die Stadt in der Fraktionsfarbe (Füllflächen schwach, Kanten
## hell), die Ziele rot und pulsierend, Trupp/Zonen/Autor-Marker in ihren eigenen Farben. Linien sind 1 px breit; das
## Glühen des Büros macht daraus leuchtende Striche.
##
## ÖFFENTLICH
##   func build(map: Dictionary, tint: Color, generic := false) -> void
##   func set_grow(value: float)     0..1 Häuser wachsen (Mitte zuerst)
##   func set_reveal(value: float)   Radius der sichtbaren Scheibe (0 = nichts, ≥ 1,1 = alles)
##   func set_alpha(value: float)    Deckkraft insgesamt
##   const RADIUS                    Plattenradius in Metern bei Maßstab 1

const Config = preload("res://scripts/config.gd")

const SHADER_PATH := "res://shaders/menu_hologram.gdshader"
const RADIUS := 0.40
## Ecken der Karte liegen auf dem Rand: halbe Diagonale = 1
const FRAME_FIT := 0.7072
const HEIGHT_SCALE := 1.6
const MAX_HEIGHT := 0.45
const MIN_HEIGHT := 0.03
## Höhen der Türme (m), bevor sie umgerechnet werden
const TOWER_MIN := 9.0
const TOWER_MAX := 55.0
const GRID_FREE_SIZE := 330.0   # FREE ROAM: so viel Stadt zeigt die Platte (5 Blöcke)
const LOT_INSET := 7.0          # Bürgersteig im Block (wie briefing_map.gd)
const ROAD_MIN_W := 0.012       # schmalste Straße in Plattenmaßen (sonst ein Strich ohne Fläche)
const PULSE_RATE := 1.6

const COL_TARGET := Color(1.0, 0.24, 0.2)
const COL_SQUAD := Color(0.3, 1.0, 1.0)
const COL_ZONE := Color(1.0, 0.85, 0.25)
const COL_ENEMY := Color(1.0, 0.35, 0.3)
const MARKER_COLORS := {"red": Color(1.0, 0.3, 0.25), "yellow": Color(1.0, 0.85, 0.25), "cyan": Color(0.3, 1.0, 1.0),
	"green": Color(0.35, 1.0, 0.5), "white": Color(1.0, 1.0, 1.0), "orange": Color(1.0, 0.6, 0.2),
	"magenta": Color(1.0, 0.35, 1.0), "pink": Color(1.0, 0.5, 0.85), "blue": Color(0.4, 0.6, 1.0),
	"purple": Color(0.7, 0.45, 1.0)}

var _city_mat: ShaderMaterial
var _target_mat: ShaderMaterial
var _mark_mat: ShaderMaterial
var _mats: Array[ShaderMaterial] = []
var _scale := 1.0                 # Meter der Karte -> Plattenmaße
var _center := Vector2.ZERO       # Kartenmitte (m)

# Puffer beim Bauen: [Linien-Ecken, Linien-Farben, Dreieck-Ecken, Dreieck-Farben]
var _city: Array = []
var _targets: Array = []
var _marks: Array = []


func _init() -> void:
	name = "LaunchHologram"


func build(map: Dictionary, tint: Color, generic := false) -> void:
	var shader := load(SHADER_PATH) as Shader
	if shader == null:
		push_warning("LaunchHologram: %s fehlt – kein Hologramm" % SHADER_PATH)
		return
	_city_mat = _material(shader, tint, 1.5, 0.0)
	_target_mat = _material(shader, Color.WHITE, 2.2, 1.0)
	_mark_mat = _material(shader, Color.WHITE, 1.9, 0.0)
	_city = _buffers()
	_targets = _buffers()
	_marks = _buffers()
	var size := float(map.get("size", GRID_FREE_SIZE)) if not generic else GRID_FREE_SIZE
	_center = map.get("center", Vector2.ZERO) if map.get("center") is Vector2 and not generic else Vector2.ZERO
	_scale = 1.0 / maxf(size * FRAME_FIT, 1.0)
	_plate()
	if generic or bool(map.get("grid", false)):
		_grid_city(float(map.get("spacing", Config.BLOCK_SPACING)), float(map.get("extent", Config.city_size() * 0.5)))
	else:
		_layout(map)
	_objects(map.get("objects", []) if map.get("objects") is Array else [])
	if generic:
		_squad_marker(Vector2.ZERO)
	else:
		_zones(map.get("zones", []) if map.get("zones") is Array else [])
		_markers(map.get("markers", []) if map.get("markers") is Array else [])
	_mesh("City", _city, _city_mat)
	_mesh("Targets", _targets, _target_mat)
	_mesh("Marks", _marks, _mark_mat)
	set_grow(0.0)
	set_reveal(0.0)


func set_grow(value: float) -> void:
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter("grow", value)


func set_reveal(value: float) -> void:
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter("reveal", value)


func set_alpha(value: float) -> void:
	for mat: ShaderMaterial in _mats:
		mat.set_shader_parameter("alpha", value)


func _material(shader: Shader, tint: Color, energy: float, pulse: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("pulse", pulse)
	mat.set_shader_parameter("pulse_rate", PULSE_RATE)
	_mats.append(mat)
	return mat


static func _buffers() -> Array:
	return [PackedVector3Array(), PackedColorArray(), PackedVector3Array(), PackedColorArray()]


func _mesh(mesh_name: String, buf: Array, mat: ShaderMaterial) -> void:
	var lines: PackedVector3Array = buf[0]
	var tris: PackedVector3Array = buf[2]
	if lines.is_empty() and tris.is_empty():
		return
	var mesh := ArrayMesh.new()
	if not tris.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = tris
		arrays[Mesh.ARRAY_COLOR] = buf[3]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if not lines.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = lines
		arrays[Mesh.ARRAY_COLOR] = buf[1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var node := MeshInstance3D.new()
	node.name = mesh_name
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Die Platte wächst im Vertex-Shader in die Höhe – die Grenzbox darf nicht flach bleiben, sonst verschwindet das
	# Netz beim Sturz der Kamera am Bildrand
	node.custom_aabb = AABB(Vector3(-1.2, -0.1, -1.2), Vector3(2.4, MAX_HEIGHT + 0.5, 2.4))
	add_child(node)


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

func _p(world: Vector2) -> Vector2:
	return (world - _center) * _scale


## In eine typisierte Variable holen und DORT anhängen: „(buf[0] as PackedVector3Array).append()“ hängt an eine Kopie an
## – gemessen gingen so alle Linien verloren (nur die Dreiecke kamen an)
static func _line(buf: Array, a: Vector3, b: Vector3, color: Color) -> void:
	var v: PackedVector3Array = buf[0]
	var col: PackedColorArray = buf[1]
	v.append(a)
	v.append(b)
	col.append(color)
	col.append(color)


static func _tri(buf: Array, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var v: PackedVector3Array = buf[2]
	var col: PackedColorArray = buf[3]
	v.append(a)
	v.append(b)
	v.append(c)
	col.append(ca)
	col.append(cb)
	col.append(cc)


static func _quad(buf: Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, low: Color, high: Color) -> void:
	_tri(buf, a, b, c, low, low, high)
	_tri(buf, a, c, d, low, high, high)


static func _ring(buf: Array, center: Vector3, radius: float, color: Color, segments := 48) -> void:
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		_line(buf, center + Vector3(cos(a0), 0.0, sin(a0)) * radius, center + Vector3(cos(a1), 0.0, sin(a1)) * radius, color)


## Strecke auf die Platte (Radius 1) beschneiden; leer = ganz außerhalb
static func _clip(a: Vector2, b: Vector2, radius := 1.0) -> PackedVector2Array:
	var d := b - a
	var qa := d.dot(d)
	if qa < 0.0000001:
		return PackedVector2Array([a, b]) if a.length() <= radius else PackedVector2Array()
	var qb := 2.0 * a.dot(d)
	var qc := a.dot(a) - radius * radius
	var disc := qb * qb - 4.0 * qa * qc
	if disc <= 0.0:
		return PackedVector2Array()
	var root := sqrt(disc)
	var t0 := clampf((-qb - root) / (2.0 * qa), 0.0, 1.0)
	var t1 := clampf((-qb + root) / (2.0 * qa), 0.0, 1.0)
	if t1 - t0 < 0.0001:
		return PackedVector2Array()
	return PackedVector2Array([a + d * t0, a + d * t1])


## Fester Würfel 0..1 aus einer Lage (gleiche Karte = gleiche Höhen)
static func _hash(p: Vector2, salt := 0.0) -> float:
	return fposmod(sin(p.x * 12.9898 + p.y * 78.233 + salt * 37.719) * 43758.5453, 1.0)


func _height(meters: float) -> float:
	return clampf(meters * _scale * HEIGHT_SCALE, MIN_HEIGHT, MAX_HEIGHT)


# ==============================================================================
#  PLATTE, STADT, MARKER
# ==============================================================================

## Die runde Platte: schwache Füllung (zum Rand heller), zwei Ringe, Teilstriche alle 10°, ein Gitter
func _plate() -> void:
	var inner := Color(0.5, 0.5, 0.5, 0.05)
	var outer := Color(0.7, 0.7, 0.7, 0.16)
	var segments := 64
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		_tri(_city, Vector3.ZERO, Vector3(cos(a1), 0.0, sin(a1)), Vector3(cos(a0), 0.0, sin(a0)), inner, outer, outer)
	_ring(_city, Vector3.ZERO, 1.0, Color(1.0, 1.0, 1.0, 0.9), 96)
	_ring(_city, Vector3.ZERO, 1.04, Color(1.0, 1.0, 1.0, 0.35), 96)
	# Entfernungsringe wie auf einem Radarschirm – eine dünn bebaute freie Karte (eine Straße, ein paar Objekte) liest
	# so trotzdem als Lagebild und nicht als leere Scheibe
	for r: float in [0.25, 0.5, 0.75]:
		_ring(_city, Vector3(0.0, 0.001, 0.0), r, Color(1.0, 1.0, 1.0, 0.14), 72)
	for i in 36:
		var a := TAU * float(i) / 36.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var long := 0.07 if i % 9 == 0 else 0.03
		_line(_city, dir * 1.0, dir * (1.0 + long), Color(1.0, 1.0, 1.0, 0.7))
	# Gitter alle ~50 m der Karte (mindestens 8, höchstens 24 Linien je Richtung)
	var step_m := 50.0
	var lines := clampi(int(2.0 / maxf(step_m * _scale, 0.0001)), 8, 24)
	var step := 2.0 / float(lines)
	for i in range(1, lines):
		var c := -1.0 + step * float(i)
		var h := sqrt(maxf(1.0 - c * c, 0.0))
		_line(_city, Vector3(c, 0.001, -h), Vector3(c, 0.001, h), Color(1.0, 1.0, 1.0, 0.12))
		_line(_city, Vector3(-h, 0.001, c), Vector3(h, 0.001, c), Color(1.0, 1.0, 1.0, 0.12))


## Ein Haus: Grundriss (4 Punkte, Plattenmaße) als Kasten der Höhe h – Seiten unten schwach, oben heller, Kanten hell
func _house(corners: PackedVector2Array, h: float) -> void:
	var low := Color(0.6, 0.6, 0.6, 0.05)
	var high := Color(0.8, 0.8, 0.8, 0.2)
	var edge := Color(1.0, 1.0, 1.0, 0.75)
	var n := corners.size()
	for i in n:
		var a := corners[i]
		var b := corners[(i + 1) % n]
		var a0 := Vector3(a.x, 0.0, a.y)
		var b0 := Vector3(b.x, 0.0, b.y)
		var a1 := Vector3(a.x, h, a.y)
		var b1 := Vector3(b.x, h, b.y)
		_quad(_city, a0, b0, b1, a1, low, high)
		_line(_city, a1, b1, edge)
		_line(_city, a0, a1, Color(edge, 0.45))
		_line(_city, a0, b0, Color(edge, 0.3))
	var top := Color(0.9, 0.9, 0.9, 0.18)
	for i in range(1, n - 1):
		_tri(_city, Vector3(corners[0].x, h, corners[0].y), Vector3(corners[i].x, h, corners[i].y),
			Vector3(corners[i + 1].x, h, corners[i + 1].y), top, top, top)


## Rasterstadt: Straßen in den Lücken zwischen den Blöcken (alle spacing Meter), je Block bis zu vier Türme
func _grid_city(spacing: float, extent: float) -> void:
	spacing = maxf(spacing, 1.0)
	var reach := 1.0 / _scale   # Plattenradius in Metern
	var limit := maxi(roundi((extent - spacing * 0.5) / spacing), 0)
	var lo_x := maxi(floori((_center.x - reach) / spacing) - 1, -limit)
	var hi_x := mini(ceili((_center.x + reach) / spacing) + 1, limit)
	var lo_z := maxi(floori((_center.y - reach) / spacing) - 1, -limit)
	var hi_z := mini(ceili((_center.y + reach) / spacing) + 1, limit)
	var road_color := Color(1.0, 1.0, 1.0, 0.55)
	# Straßenmitten liegen zwischen den Blöcken: (k + 0,5) · spacing
	for k in range(lo_x - 1, hi_x + 1):
		var x := (float(k) + 0.5) * spacing
		_road_line(Vector2(x, _center.y - reach), Vector2(x, _center.y + reach), spacing - Config.SIDEWALK_SIZE, road_color)
	for k in range(lo_z - 1, hi_z + 1):
		var z := (float(k) + 0.5) * spacing
		_road_line(Vector2(_center.x - reach, z), Vector2(_center.x + reach, z), spacing - Config.SIDEWALK_SIZE, road_color)
	var lot := Config.SIDEWALK_SIZE * 0.5 - LOT_INSET
	for gx in range(lo_x, hi_x + 1):
		for gz in range(lo_z, hi_z + 1):
			var mid := Vector2(gx, gz) * spacing
			if _p(mid).length() > 0.98:
				continue
			for cell in 4:
				var cx := -0.5 if cell % 2 == 0 else 0.5
				var cz := -0.5 if cell < 2 else 0.5
				var seed_at := mid + Vector2(cx, cz) * 13.0
				if _hash(seed_at, 1.0) < 0.22:
					continue
				var half := lot * 0.5 * (0.62 + 0.3 * _hash(seed_at, 2.0))
				var c := mid + Vector2(cx, cz) * lot
				var meters := lerpf(TOWER_MIN, TOWER_MAX, pow(_hash(seed_at, 3.0), 1.6))
				_house_rect(c - Vector2(half, half), c + Vector2(half, half), meters)


func _house_rect(lo: Vector2, hi: Vector2, meters: float) -> void:
	var corners := PackedVector2Array([_p(lo), _p(Vector2(hi.x, lo.y)), _p(hi), _p(Vector2(lo.x, hi.y))])
	for p: Vector2 in corners:
		if p.length() > 1.0:
			return
	_house(corners, _height(meters))


## Straße als Band (Füllung schwach) mit heller Mittellinie, auf die Platte beschnitten
func _road_line(a_world: Vector2, b_world: Vector2, width_m: float, color: Color) -> void:
	var piece := _clip(_p(a_world), _p(b_world))
	if piece.size() < 2:
		return
	var a := piece[0]
	var b := piece[1]
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x) * maxf(width_m * _scale, ROAD_MIN_W) * 0.5
	var fill := Color(1.0, 1.0, 1.0, 0.16)
	var y := 0.002
	_quad(_city, Vector3(a.x + side.x, y, a.y + side.y), Vector3(b.x + side.x, y, b.y + side.y),
		Vector3(b.x - side.x, y, b.y - side.y), Vector3(a.x - side.x, y, a.y - side.y), fill, fill)
	_line(_city, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), color)
	_line(_city, Vector3(a.x + side.x, y, a.y + side.y), Vector3(b.x + side.x, y, b.y + side.y), Color(color, color.a * 0.4))
	_line(_city, Vector3(a.x - side.x, y, a.y - side.y), Vector3(b.x - side.x, y, b.y - side.y), Color(color, color.a * 0.4))


## Freie Karte: Straßen (Mittellinien mit Breite), Häuser (Grundrisse)
func _layout(map: Dictionary) -> void:
	var roads: Array = map.get("roads", []) if map.get("roads") is Array else []
	var widths: Array = map.get("road_widths", []) if map.get("road_widths") is Array else []
	for i in roads.size():
		if not (roads[i] is PackedVector2Array):
			continue
		var line: PackedVector2Array = roads[i]
		var w := float(widths[i]) if i < widths.size() else 6.0
		for j in range(line.size() - 1):
			_road_line(line[j], line[j + 1], w + 7.0, Color(1.0, 1.0, 1.0, 0.55))
	var houses: Array = map.get("houses", []) if map.get("houses") is Array else []
	for value: Variant in houses:
		if not (value is PackedVector2Array) or (value as PackedVector2Array).size() < 3:
			continue
		var poly: PackedVector2Array = value
		var mid := Vector2.ZERO
		for p: Vector2 in poly:
			mid += p
		mid /= float(poly.size())
		var corners := PackedVector2Array()
		var inside := true
		for p: Vector2 in poly:
			var q := _p(p)
			inside = inside and q.length() <= 1.0
			corners.append(q)
		if inside:
			_house(corners, _height(lerpf(TOWER_MIN, TOWER_MAX * 0.8, _hash(mid, 4.0))))


## Original-Objekte: flache Kästchen, nur Kanten
func _objects(objects: Array) -> void:
	for value: Variant in objects:
		if not (value is Dictionary):
			continue
		var obj: Dictionary = value
		var pos: Vector2 = obj.get("pos", Vector2.ZERO) if obj.get("pos") is Vector2 else Vector2.ZERO
		var foot: Vector2 = obj.get("size", Vector2(3, 3)) if obj.get("size") is Vector2 else Vector2(3.0, 3.0)
		var c := _p(pos)
		if c.length() > 0.98:
			continue
		var half := (foot * _scale * 0.5).max(Vector2(0.006, 0.006))
		var yaw := deg_to_rad(float(obj.get("yaw", 0.0)))
		var corners := PackedVector2Array()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(c + (k * half).rotated(-yaw))
		_house(corners, _height(4.0))


func _zones(zones: Array) -> void:
	for value: Variant in zones:
		if not (value is Dictionary):
			continue
		var zone: Dictionary = value
		var pos: Vector2 = zone.get("pos", Vector2.ZERO) if zone.get("pos") is Vector2 else Vector2.ZERO
		var c := _p(pos)
		if c.length() > 1.0:
			continue
		var r := maxf(float(zone.get("radius", 6.0)) * _scale, 0.03)
		var at := Vector3(c.x, 0.004, c.y)
		_ring(_marks, at, r, Color(COL_ZONE, 0.9), 40)
		_ring(_marks, at, r * 0.92, Color(COL_ZONE, 0.35), 40)
		var fill := Color(COL_ZONE, 0.1)
		for i in 24:
			var a0 := TAU * float(i) / 24.0
			var a1 := TAU * float(i + 1) / 24.0
			_tri(_marks, at, at + Vector3(cos(a1), 0.0, sin(a1)) * r, at + Vector3(cos(a0), 0.0, sin(a0)) * r, fill, fill, fill)


func _markers(markers: Array) -> void:
	for value: Variant in markers:
		if not (value is Dictionary):
			continue
		var marker: Dictionary = value
		var pos: Vector2 = marker.get("pos", Vector2.ZERO) if marker.get("pos") is Vector2 else Vector2.ZERO
		var c := _p(pos)
		if c.length() > 1.0:
			continue
		match str(marker.get("kind", "")):
			"squad":
				_squad_marker(c)
			"target":
				_target_marker(c, COL_TARGET)
			"zone":
				pass   # die Zone selbst zeichnet _zones
			"enemy":
				var e := Color(COL_ENEMY, 0.7)
				_line(_marks, Vector3(c.x - 0.012, 0.004, c.y), Vector3(c.x + 0.012, 0.004, c.y), e)
				_line(_marks, Vector3(c.x, 0.004, c.y - 0.012), Vector3(c.x, 0.004, c.y + 0.012), e)
			_:
				var color: Color = MARKER_COLORS.get(str(marker.get("color", "")), Color.WHITE)
				_target_marker(c, color, false)


## Ziel: Ring auf der Platte, senkrechter Strahl, schwebende Raute (gefüllt + Kanten); pulsiert (eigenes Material)
func _target_marker(c: Vector2, color: Color, pulsing := true) -> void:
	var buf := _targets if pulsing else _marks
	var base := Vector3(c.x, 0.004, c.y)
	_ring(buf, base, 0.045, Color(color, 0.95), 28)
	_ring(buf, base, 0.07, Color(color, 0.4), 28)
	var top := base + Vector3(0.0, 0.32, 0.0)
	_line(buf, base, top - Vector3(0.0, 0.03, 0.0), Color(color, 0.8))
	_diamond(buf, top, 0.028, color)


func _squad_marker(c: Vector2) -> void:
	var base := Vector3(c.x, 0.004, c.y)
	_ring(_marks, base, 0.04, Color(COL_SQUAD, 0.95), 28)
	var top := base + Vector3(0.0, 0.14, 0.0)
	_line(_marks, base, top - Vector3(0.0, 0.02, 0.0), Color(COL_SQUAD, 0.7))
	_diamond(_marks, top, 0.018, COL_SQUAD)


static func _diamond(buf: Array, at: Vector3, r: float, color: Color) -> void:
	var up := at + Vector3(0.0, r * 1.4, 0.0)
	var down := at - Vector3(0.0, r * 1.4, 0.0)
	var ring := [at + Vector3(r, 0, 0), at + Vector3(0, 0, r), at + Vector3(-r, 0, 0), at + Vector3(0, 0, -r)]
	var fill := Color(color, 0.35)
	var edge := Color(color, 1.0)
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		_tri(buf, up, a, b, fill, fill, fill)
		_tri(buf, down, b, a, fill, fill, fill)
		_line(buf, a, b, edge)
		_line(buf, up, a, edge)
		_line(buf, down, a, edge)
