extends RefCounted
## ground_index.gd – FREIE KARTE, FLÄCHENRASTER. Beantwortet in O(1), was an einer Stelle liegt: Fahrbahn, Kreuzung,
## Zebrastreifen, Gehweg, Pflaster, Hausfläche oder offener Boden. Ersetzt auf freien Karten jede "round(x / 66)"-
## Prüfung der Rasterstadt (walker, police_patrol, traffic, props, dropship) und über Terrain.ground_override die
## Bodenhöhe (91 Aufrufer, gleiche Schnittstelle). Die Kartenabfrage closest_point (0,7 ms) wird dafür nie benutzt.
##
## RASTER: 0,5 m, ±495 m = 1980 x 1980 Byte (3,9 MB). Gefüllt je Stück (Zeilen-Scan, Spannen per Image.fill_rect – nativ)
## in Rangfolge PAVED < SIDEWALK < PAD < ROAD < JUNCTION < CROSSWALK (Späteres überschreibt). Zellen, durch die eine
## Klassengrenze läuft (Bordstein, Mündung, Zebrastreifen, Gehweg-Hinterkante, Band/Inneres, Hausflächen), tragen das
## MIXED-Bit: dort entscheidet ein exakter Punkt-in-Stück-Test über ein 8-m-Stückraster. class_at liefert immer die
## exakte Klasse OHNE MIXED-Bit.
## Zebrastreifen gelten nur über der Fahrbahn als CROSSWALK – der 1 m in den Gehweg reichende Teil der Navigation
## bleibt Gehweg (dort also Gehweghöhe, und is_road ist dort falsch).
##
## EDITOR (rebuild_rect nach jedem Straßenstrich): Die Hüllrechtecke der Stücke merkt sich das Raster je Umriss
## (_box_cache – gleiche Punkte, gleiches Rechteck), gefüllt werden nur Stücke im Rechteck (einmal nach Klasse sortiert
## statt sechsmal über alle), und Grenzlinien markieren nur ihre Segmente, die das Rechteck berühren – vorher lief
## jede Übernahme über jede Zelle aller langen Bordsteinschleifen der Karte (gemessen: 23 ms bei 13 Strichen).
##
## HÖHE (ground_at): Dreiecksfläche des angeglichenen Geländes (TerrainConform.height_tri auf Terrain.heights – Netz =
## Kollider = Abfrage), auf Gehweg/Pflaster/Hausfläche + 0,1. Ruft NIE Terrain.ground_at (das würde hierher zurück).

const Terrain = preload("res://scripts/world/terrain.gd")
const Config = preload("res://scripts/config.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const RoadFaces = preload("res://scripts/world/freeform/road_faces.gd")
const TerrainConform = preload("res://scripts/world/freeform/terrain_conform.gd")

const OPEN := 0
const ROAD := 1
const JUNCTION := 2
const CROSSWALK := 3
const SIDEWALK := 4
const PAVED := 5
const PAD := 6
const MIXED := 128
const RES := 0.5
const HALF := 495.0
const SIDE := 1980                  # 2 · 495 / 0,5
const PIECE_CELL := 8.0             # Stückraster für die exakte Prüfung
const CURB_CELL := 16.0
const JUNCTION_CELL := 16.0
## Füllreihenfolge (Späteres überschreibt) und – umgekehrt – Prüfreihenfolge im MIXED-Fall
const FILL_ORDER := [PAVED, SIDEWALK, PAD, ROAD, JUNCTION, CROSSWALK]

static var active = null

var cells := PackedByteArray()
var geo = null
var model = null
var _polys: Array[PackedVector2Array] = []
var _cls := PackedByteArray()
var _boxes: Array[Rect2] = []
var _pieces: Dictionary = {}        # Vector2i (8 m) -> Array[int], höchster Vorrang zuerst
var _curb_a := PackedVector2Array()
var _curb_b := PackedVector2Array()
var _curbs: Dictionary = {}         # Vector2i (16 m) -> Array[int]
var _jpolys: Array[PackedVector2Array] = []
var _jcomplex := PackedInt32Array()
var _jhash: Dictionary = {}         # Vector2i (16 m) -> Array[int]
var _edges: Array = []              # [PackedVector2Array, geschlossen: bool] – Grenzen für MIXED
var _box_cache: Dictionary = {}     # Umriss (PackedVector2Array) -> Rect2 (letzter _setup)


static func build(geometry, city_model):
	var g = new()
	g._setup(geometry, city_model)
	g.cells.resize(SIDE * SIDE)
	g.cells.fill(OPEN)
	g._rasterize(Rect2i(0, 0, SIDE, SIDE))
	return g


## Nur ein Rechteck (Weltmeter) neu rastern – nach RoadGeometry.build + RoadFaces.build (die Flächen liest es aus
## geometry.faces). Stück- und Suchraster werden ganz neu aufgebaut (billig), die Zellen nur im Rechteck.
func rebuild_rect(geometry, rect: Rect2) -> void:
	_setup(geometry, model)
	if cells.size() != SIDE * SIDE:
		cells.resize(SIDE * SIDE)
		cells.fill(OPEN)
		_rasterize(Rect2i(0, 0, SIDE, SIDE))
		return
	var r := rect.grow(RES * 2.0)
	var c0 := Vector2i(clampi(floori((r.position.x + HALF) / RES), 0, SIDE), clampi(floori((r.position.y + HALF) / RES), 0, SIDE))
	var c1 := Vector2i(clampi(ceili((r.end.x + HALF) / RES), 0, SIDE), clampi(ceili((r.end.y + HALF) / RES), 0, SIDE))
	if c1.x <= c0.x or c1.y <= c0.y:
		return
	_rasterize(Rect2i(c0, c1 - c0))


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Exakte Flächenklasse (ohne MIXED-Bit)
func class_at(x: float, z: float) -> int:
	var cx := floori((x + HALF) / RES)
	var cz := floori((z + HALF) / RES)
	if cx < 0 or cz < 0 or cx >= SIDE or cz >= SIDE:
		return OPEN
	var c := cells[cz * SIDE + cx]
	if (c & MIXED) == 0:
		return c
	return _exact(x, z)


## Boden-Oberkante: Dreiecksfläche des Geländes, auf Pflaster + 0,1
func ground_at(x: float, z: float) -> float:
	var base := 0.0
	if Terrain.active and Terrain.heights.size() == Terrain.SIZE * Terrain.SIZE:
		base = TerrainConform.height_tri(Terrain.heights, x, z)
	var c := class_at(x, z)
	if c == SIDEWALK or c == PAVED or c == PAD:
		return base + Config.SIDEWALK_HEIGHT
	return base


## Begehbar ohne Straße: Gehweg, Pflaster, Hausfläche, offener Boden (dazu Zebrastreifen, wenn gewünscht)
func is_walkway(x: float, z: float, include_crosswalk := true) -> bool:
	var c := class_at(x, z)
	if c == CROSSWALK:
		return include_crosswalk
	return c == OPEN or c == SIDEWALK or c == PAVED or c == PAD


## Fahrbahn, Kreuzung oder Zebrastreifen (über der Fahrbahn)
func is_road(x: float, z: float) -> bool:
	var c := class_at(x, z)
	return c == ROAD or c == JUNCTION or c == CROSSWALK


## Auf dem Pflasternetz (+0,1): Gehweg, Pflaster, Hausfläche
func paved_at(x: float, z: float) -> bool:
	var c := class_at(x, z)
	return c == SIDEWALK or c == PAVED or c == PAD


## Kreuzungskomplex (Sperrschlüssel) unter dem Punkt, −1 = keiner. Zählt Kreuzung, Wendehammer und Übergang.
func junction_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for idx: int in _jhash.get(Vector2i(floori(x / JUNCTION_CELL), floori(z / JUNCTION_CELL)), []):
		if Geometry2D.is_point_in_polygon(p, _jpolys[idx]):
			return _jcomplex[idx]
	return -1


## Nächster Bordstein: {point, tangent, to_road (Richtung vom Bordstein zur Fahrbahn), distance} oder {}
func nearest_curb(x: float, z: float, max_dist := 12.0) -> Dictionary:
	var p := Vector2(x, z)
	var best := INF
	var best_i := -1
	var best_q := Vector2.ZERO
	var r := Rect2(p, Vector2.ZERO).grow(max_dist)
	for cx in range(floori(r.position.x / CURB_CELL), floori(r.end.x / CURB_CELL) + 1):
		for cz in range(floori(r.position.y / CURB_CELL), floori(r.end.y / CURB_CELL) + 1):
			for i: int in _curbs.get(Vector2i(cx, cz), []):
				var q := Geometry2D.get_closest_point_to_segment(p, _curb_a[i], _curb_b[i])
				var d := q.distance_squared_to(p)
				if d < best:
					best = d
					best_i = i
					best_q = q
	if best_i < 0 or sqrt(best) > max_dist:
		return {}
	var t := (_curb_b[best_i] - _curb_a[best_i]).normalized()
	# Schleifen laufen mit dem Gehweg rechts (rn) – die Fahrbahn liegt links
	return {"point": best_q, "tangent": t, "to_road": Vector2(t.y, -t.x), "distance": sqrt(best)}


## Nächste Mittellinie: {stroke, v, point, tangent, distance} (dazu side, road, s wie RoadGeometry.stroke_at) oder {}
func nearest_road(x: float, z: float, max_dist := 40.0) -> Dictionary:
	if geo == null or not (geo is Object) or not (geo as Object).has_method("stroke_at"):
		return {}
	return geo.stroke_at(Vector2(x, z), max_dist)


## Klassen für die Minikarte: side_px x side_px Byte (Zeile = z, Spalte = x, je von −half_extent bis +half_extent um
## center – die Minikarte zeigt seit 2026-09-30 nur das Spielfeld, dessen Mitte nicht der Ursprung sein muss), je Pixel
## supersample² Stichproben, die häufigste Klasse gewinnt (bei Gleichstand die mit höherem Vorrang).
func downsample(side_px: int, half_extent: float, supersample := 4, center := Vector2.ZERO) -> PackedByteArray:
	var out := PackedByteArray()
	if side_px <= 0:
		return out
	out.resize(side_px * side_px)
	var ss := maxi(1, supersample)
	var n := side_px * ss
	var step := 2.0 * half_extent / float(n)
	var col := PackedInt32Array()
	col.resize(n)
	for i in n:
		var c := floori((center.x - half_extent + (float(i) + 0.5) * step + HALF) / RES)
		col[i] = c if c >= 0 and c < SIDE else -1
	var rank := PackedInt32Array([0, 5, 6, 7, 3, 2, 4, 0])   # Gleichstand: Zebrastreifen > Kreuzung > Straße > ...
	var counts := PackedInt32Array()
	counts.resize(8)
	for py in side_px:
		var rows := PackedInt32Array()
		rows.resize(ss)
		for sy in ss:
			var r := floori((center.y - half_extent + (float(py * ss + sy) + 0.5) * step + HALF) / RES)
			rows[sy] = r * SIDE if r >= 0 and r < SIDE else -1
		for px in side_px:
			counts.fill(0)
			for sy in ss:
				var base := rows[sy]
				for sx in ss:
					var c := col[px * ss + sx]
					if base < 0 or c < 0:
						counts[OPEN] += 1
					else:
						counts[cells[base + c] & 7] += 1
			var best := 0
			for k in range(1, 7):
				if counts[k] > counts[best] or (counts[k] == counts[best] and counts[k] > 0 and rank[k] > rank[best]):
					best = k
			out[py * side_px + px] = best
	return out


# ==============================================================================
#  AUFBAU
# ==============================================================================

## Stücke, Grenzen und Suchraster aus Geometrie und Flächen
func _setup(geometry, city_model) -> void:
	geo = geometry
	model = city_model
	_polys.clear()
	_cls = PackedByteArray()
	_boxes.clear()
	_pieces.clear()
	_curb_a = PackedVector2Array()
	_curb_b = PackedVector2Array()
	_curbs.clear()
	_jpolys.clear()
	_jcomplex = PackedInt32Array()
	_jhash.clear()
	_edges.clear()
	if geo == null:
		return
	var faces: Dictionary = geo.faces if geo is Object and "faces" in geo and geo.faces is Dictionary else {}
	if faces.is_empty() or not faces.has("paving"):
		faces = RoadFaces.build(geo, model)
	# Stücke je Klasse (in Prüfreihenfolge: höchster Vorrang zuerst ins Stückraster)
	var by_class := {}
	for c in FILL_ORDER:
		by_class[c] = []
	for q: PackedVector2Array in geo.crosswalk_road:
		(by_class[CROSSWALK] as Array).append(q)
		_edges.append([q, true])
	for nid: String in RoadGeometry._sorted_keys(geo.junctions):
		var j: Dictionary = geo.junctions[nid]
		var poly: PackedVector2Array = j["poly"]
		if poly.size() >= 3:
			(by_class[JUNCTION] as Array).append(poly)
			var idx := _jpolys.size()
			_jpolys.append(poly)
			_jcomplex.append(int(j["complex"]))
			for cell in _cells(RoadGeometry._bbox(poly), JUNCTION_CELL):
				if not _jhash.has(cell):
					_jhash[cell] = []
				(_jhash[cell] as Array).append(idx)
		for m: Dictionary in j["mouths"]:
			_edges.append([m["pts"], false])
	for s: Dictionary in geo.strokes:
		var c: PackedVector2Array = s["center"]
		var nor: PackedVector2Array = s["normals"]
		var hw: float = s["hw"]
		var ka: int = s["k_a"]
		var kb: int = s["k_b"]
		for k in range(ka, kb):
			(by_class[ROAD] as Array).append(PackedVector2Array([c[k] - nor[k] * hw, c[k + 1] - nor[k + 1] * hw,
				c[k + 1] + nor[k + 1] * hw, c[k] + nor[k] * hw]))
	for piece: Dictionary in faces.get("paving", []):
		var cls := SIDEWALK
		match int(piece["kind"]):
			RoadFaces.INTERIOR:
				cls = PAVED
			RoadFaces.APRON, RoadFaces.PAD:
				cls = PAD
				_edges.append([piece["poly"], true])
		(by_class[cls] as Array).append(piece["poly"])
	for loop: PackedVector2Array in faces.get("curbs", []):
		_edges.append([loop, false])
		for i in loop.size() - 1:
			var idx := _curb_a.size()
			_curb_a.append(loop[i])
			_curb_b.append(loop[i + 1])
			for cell in _cells(Rect2(loop[i], Vector2.ZERO).expand(loop[i + 1]), CURB_CELL):
				if not _curbs.has(cell):
					_curbs[cell] = []
				(_curbs[cell] as Array).append(idx)
	for line: PackedVector2Array in faces.get("back_edges", []):
		_edges.append([line, false])
	for loop: PackedVector2Array in faces.get("inner_edges", []):
		_edges.append([loop, true])
	# Stückraster in Prüfreihenfolge (umgekehrte Füllreihenfolge). Hüllrechtecke aus dem letzten Aufbau, wo der Umriss
	# gleich geblieben ist (die meisten – ein Strich ändert nur seine Umgebung)
	var boxes := {}
	for oi in range(FILL_ORDER.size() - 1, -1, -1):
		var cls: int = FILL_ORDER[oi]
		for poly: PackedVector2Array in by_class[cls]:
			var idx := _polys.size()
			var known: Variant = _box_cache.get(poly)
			var box: Rect2 = known if known != null else RoadGeometry._bbox(poly)
			boxes[poly] = box
			_polys.append(poly)
			_cls.append(cls)
			_boxes.append(box.grow(1e-3))
			for cx in range(floori(box.position.x / PIECE_CELL), floori(box.end.x / PIECE_CELL) + 1):
				for cz in range(floori(box.position.y / PIECE_CELL), floori(box.end.y / PIECE_CELL) + 1):
					var cell := Vector2i(cx, cz)
					if not _pieces.has(cell):
						_pieces[cell] = []
					(_pieces[cell] as Array).append(idx)
	_box_cache = boxes


## Zellen im Zellrechteck (Rasterindizes) neu: leeren, Stücke füllen, Grenzzellen markieren
func _rasterize(irect: Rect2i) -> void:
	var img := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, cells)
	img.fill_rect(irect, _color(OPEN))
	var world := Rect2(-HALF + irect.position.x * RES, -HALF + irect.position.y * RES, irect.size.x * RES, irect.size.y * RES)
	# Stücke im Rechteck, nach Klasse (je Klasse in Stückfolge – dieselbe Füllreihenfolge wie sechs Durchläufe)
	var by_class := {}
	for cls: int in FILL_ORDER:
		by_class[cls] = []
	for i in _polys.size():
		if _boxes[i].intersects(world):
			(by_class[int(_cls[i])] as Array).append(i)
	for cls: int in FILL_ORDER:
		var color := _color(cls)
		for i: int in by_class[cls]:
			_fill_poly(img, _polys[i], color, irect)
	cells = img.get_data()
	# Grenzzellen: nur Segmente, deren Hüllrechteck das Rechteck berührt (_mark_segment schreibt ohnehin nur darin)
	var near := world.grow(RES)
	for e: Array in _edges:
		var line: PackedVector2Array = e[0]
		if line.size() < 2 or not RoadGeometry._bbox(line).grow(RES).intersects(world):
			continue
		for i in line.size() - 1:
			if Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).intersects(near, true):
				_mark_segment(line[i], line[i + 1], irect)
		if bool(e[1]) and Rect2(line[line.size() - 1], Vector2.ZERO).expand(line[0]).intersects(near, true):
			_mark_segment(line[line.size() - 1], line[0], irect)


static func _color(cls: int) -> Color:
	# + 0.25: Image rundet seit Godot 4.8 (GH-112541) und schnitt vorher ab; so landet die Klasse in beiden Fällen richtig.
	return Color((float(cls) + 0.25) / 255.0, 0.0, 0.0)


## Zeilen-Scan: jede Zeile (Zellmitte) schneidet die Kanten, Spannen zwischen Paaren werden gefüllt (Zellmitte innen)
static func _fill_poly(img: Image, poly: PackedVector2Array, color: Color, irect: Rect2i) -> void:
	var n := poly.size()
	if n < 3:
		return
	var box := RoadGeometry._bbox(poly)
	var r0 := maxi(ceili((box.position.y + HALF) / RES - 0.5), irect.position.y)
	var r1 := mini(floori((box.end.y + HALF) / RES - 0.5), irect.end.y - 1)
	if r1 < r0:
		return
	var keys := PackedFloat64Array()
	for e in n:
		var a := poly[e]
		var b := poly[(e + 1) % n]
		if a.y == b.y:
			continue
		var ylo := minf(a.y, b.y)
		var yhi := maxf(a.y, b.y)
		var ra := maxi(ceili((ylo + HALF) / RES - 0.5), r0)
		var rb := mini(ceili((yhi + HALF) / RES - 0.5) - 1, r1)
		var slope := (b.x - a.x) / (b.y - a.y)
		for row in range(ra, rb + 1):
			var yc := -HALF + (float(row) + 0.5) * RES
			var x := a.x + (yc - a.y) * slope
			keys.append(float(row - r0) * 4096.0 + (x + 2048.0))
	keys.sort()
	var k := 0
	while k + 1 < keys.size():
		var row_a := floori(keys[k] / 4096.0)
		var row_b := floori(keys[k + 1] / 4096.0)
		if row_a != row_b:
			k += 1
			continue
		var x0 := keys[k] - float(row_a) * 4096.0 - 2048.0
		var x1 := keys[k + 1] - float(row_a) * 4096.0 - 2048.0
		var c0 := maxi(ceili((x0 + HALF) / RES - 0.5), irect.position.x)
		var c1 := mini(floori((x1 + HALF) / RES - 0.5), irect.end.x - 1)
		if c1 >= c0:
			img.fill_rect(Rect2i(c0, r0 + row_a, c1 - c0 + 1, 1), color)
		k += 2


## Alle Zellen, die die Strecke a-b berührt, bekommen das MIXED-Bit (Amanatides-Woo)
func _mark_segment(a: Vector2, b: Vector2, irect: Rect2i) -> void:
	var ax := (a.x + HALF) / RES
	var ay := (a.y + HALF) / RES
	var bx := (b.x + HALF) / RES
	var by := (b.y + HALF) / RES
	var cx := floori(ax)
	var cy := floori(ay)
	var ex := floori(bx)
	var ey := floori(by)
	var dx := bx - ax
	var dy := by - ay
	var step_x := 1 if dx > 0.0 else -1
	var step_y := 1 if dy > 0.0 else -1
	var t_max_x := INF
	var t_max_y := INF
	var t_dx := INF
	var t_dy := INF
	if absf(dx) > 1e-12:
		t_max_x = (float(cx + (1 if dx > 0.0 else 0)) - ax) / dx
		t_dx = absf(1.0 / dx)
	if absf(dy) > 1e-12:
		t_max_y = (float(cy + (1 if dy > 0.0 else 0)) - ay) / dy
		t_dy = absf(1.0 / dy)
	var steps := absi(ex - cx) + absi(ey - cy) + 1
	for s in steps + 1:
		if cx >= irect.position.x and cy >= irect.position.y and cx < irect.end.x and cy < irect.end.y:
			var i := cy * SIDE + cx
			cells[i] = cells[i] | MIXED
		if cx == ex and cy == ey:
			break
		if t_max_x < t_max_y:
			cx += step_x
			t_max_x += t_dx
		else:
			cy += step_y
			t_max_y += t_dy


## Exakte Klasse in einer Grenzzelle: Stücke des 8-m-Rasters in Vorrangfolge
func _exact(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for idx: int in _pieces.get(Vector2i(floori(x / PIECE_CELL), floori(z / PIECE_CELL)), []):
		if _boxes[idx].has_point(p) and Geometry2D.is_point_in_polygon(p, _polys[idx]):
			return _cls[idx]
	return OPEN


static func _cells(r: Rect2, size: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cx in range(floori(r.position.x / size), floori(r.end.x / size) + 1):
		for cz in range(floori(r.position.y / size), floori(r.end.y / size) + 1):
			out.append(Vector2i(cx, cz))
	return out
