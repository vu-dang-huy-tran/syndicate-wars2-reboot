extends SceneTree
## geometry_fuzz.gd – PRÜFSTAND DES GEOMETRIE-KERNS (road_geometry, road_faces, ground_index, terrain_conform).
## Läuft ohne Szene und ohne Spiel:
##   Godot --headless --path <Projekt> --script res://tools/freeform_tests/geometry_fuzz.gd -- --count=200
## Zufällige ebene Straßennetze (gültig wie im Editor: Mindestwinkel, -längen, -abstände) plus Handfälle (T, X, Y 20°/35°,
## 5-armig, Sackgasse, S-Kurve, Ring mit einer Kreuzung, fast parallele Straßen, 18-m-Verbindung, Haarnadel R 8).
## Geprüft:
##   - keine NaN; Mündung = Bandpunkte (center[k] + normals[k]·u)
##   - Aufteilung wasserdicht: jede innere Kante gehört genau zwei Stücken (Fahrbahnstreifen, Kreuzungspolygone, Pflaster)
##     mit identischen Punkten; Kanten mit nur einem Stück liegen auf einer Gehweg-Hinterkante
##   - Überlappung ≤ 1 cm² je Paar, keine verdrehten Stücke/Dreiecke
##   - Zebrastreifen-Ecken auf Fahrbahn oder Gehweg
## Netze mit ROTEN Prüfpunkten (absichtlich kaputte Handfälle) prüfen nur NaN und Flächenvorzeichen.
## Am Ende: Zeiten für ein 20-km-Netz (Geometrie, Flächen, Raster, Gelände) und die Rastersicht an Stichpunkten.
## Das Modell ist hier ein einfacher Ersatz (Knoten/Straßen, Mittellinie über RoadGeometry.sample_curve) – der
## Prüfstand hängt damit nicht an city_model.gd.

const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const RoadFaces = preload("res://scripts/world/freeform/road_faces.gd")
const GroundIndex = preload("res://scripts/world/freeform/ground_index.gd")
const TerrainConform = preload("res://scripts/world/freeform/terrain_conform.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const EPS_POINT := 2e-4
const OVERLAP_MAX := 1e-4       # 1 cm²


## Ersatzmodell: dieselben Felder wie CityModel, soweit die Geometrie sie liest
class StubModel:
	extends RefCounted
	var map_size := 990.0
	var revision := 0
	var nodes := {}
	var roads := {}
	var houses := {}
	var faces: Array = []
	var _n := 0

	func node(p: Vector2) -> String:
		_n += 1
		var id := "%04X" % _n
		nodes[id] = {"id": id, "p": p, "flags": 0, "fillet": -1.0}
		return id

	func road(a: String, b: String, pts: Array = [], walk := Vector2(3.5, 3.5)) -> String:
		_n += 1
		var id := "%04X" % _n
		roads[id] = {"id": id, "a": a, "b": b, "pts": PackedVector2Array(pts), "sharp": PackedInt32Array(),
			"preset": "street", "w": 6.0, "lanes": Vector2i(1, 1), "walk": walk, "lamps": 30.0,
			"cross": Vector2i(1, 1), "marks": true, "seed": _n * 7919}
		return id

	func centerline(road_id: String) -> PackedVector2Array:
		var r: Dictionary = roads[road_id]
		var ctrl := PackedVector2Array([nodes[r["a"]]["p"]])
		ctrl.append_array(r["pts"])
		ctrl.append(nodes[r["b"]]["p"])
		return RoadGeometry.sample_curve(ctrl, PackedInt32Array(), 12.0)


var _fails := {}
var _checked := 0
var _red_cases := 0


func _init() -> void:
	var count := 200
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="):
			count = int(arg.substr(8))
	RoadGeometry.full_checks = true
	var t0 := Time.get_ticks_msec()
	for c in _hand_cases():
		_check(c[0], c[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260929
	for i in count:
		_check("random %d" % i, _random_graph(rng))
	print("GEOMETRIE-FUZZ: %d Netze geprüft (%d mit roten Prüfpunkten), %d ms" % [_checked, _red_cases, Time.get_ticks_msec() - t0])
	if _fails.is_empty():
		print("GEOMETRIE-FUZZ: ALLE PRÜFUNGEN BESTANDEN")
	else:
		for k: String in _fails:
			print("GEOMETRIE-FUZZ FEHLER %s: %d  (z. B. %s)" % [k, int(_fails[k][0]), str(_fails[k][1])])
	_timing()
	RoadGeometry.full_checks = false
	quit()


func _fail(kind: String, where: String) -> void:
	if not _fails.has(kind):
		_fails[kind] = [0, where]
	_fails[kind][0] = int(_fails[kind][0]) + 1


# ==============================================================================
#  PRÜFUNG EINES NETZES
# ==============================================================================

func _check(case_name: String, model: StubModel) -> void:
	_checked += 1
	var geo = RoadGeometry.build(model)
	var faces := RoadFaces.build(geo, model)
	var red := false
	for issue: Dictionary in geo.issues:
		if str(issue["severity"]) == "red":
			red = true
	if red:
		_red_cases += 1
	# 1. NaN
	for s: Dictionary in geo.strokes:
		for p in (s["center"] as PackedVector2Array):
			if not p.is_finite():
				_fail("nan", case_name)
		for n in (s["normals"] as PackedVector2Array):
			if not n.is_finite():
				_fail("nan", case_name)
	for j: Dictionary in geo.junctions.values():
		for p in (j["poly"] as PackedVector2Array):
			if not p.is_finite():
				_fail("nan", case_name)
	for piece: Dictionary in faces["paving"]:
		for p in (piece["poly"] as PackedVector2Array):
			if not p.is_finite():
				_fail("nan", case_name)
	# 2. Mündung = Bandpunkte
	for j: Dictionary in geo.junctions.values():
		for m: Dictionary in j["mouths"]:
			var s: Dictionary = geo.strokes[int(m["stroke"])]
			var k: int = s["k_a"] if bool(m["at_start"]) else s["k_b"]
			var hw: float = s["hw"]
			var pts: PackedVector2Array = m["pts"]
			var us := [-hw, -hw + 0.6, 0.0, hw - 0.6, hw]
			for q in 5:
				var want: Vector2 = (s["center"] as PackedVector2Array)[k] + (s["normals"] as PackedVector2Array)[k] * float(us[q])
				if pts[q].distance_to(want) > 1e-4:
					_fail("mouth", case_name)
	# 3. Flächenvorzeichen
	for piece: Dictionary in faces["paving"]:
		if RoadGeometry.signed_area(piece["poly"]) <= 0.0:
			_fail("inverted_piece", case_name)
		var tris := Geometry2D.triangulate_polygon(piece["poly"])
		if tris.is_empty():
			_fail("untriangulable_piece", case_name)
	for j: Dictionary in geo.junctions.values():
		var poly: PackedVector2Array = j["poly"]
		if RoadGeometry.signed_area(poly) <= 0.0:
			_fail("inverted_junction", case_name)
		var inner: PackedVector2Array = j["inner"]
		var tris: PackedInt32Array = j["tris"]
		for t in range(0, tris.size() - 2, 3):
			if (inner[tris[t + 1]] - inner[tris[t]]).cross(inner[tris[t + 2]] - inner[tris[t]]) < -1e-6:
				_fail("inverted_triangle", case_name)
	if red:
		return
	# 4.–6. Aufteilung
	var pieces := _road_pieces(geo)
	var n_road := pieces.size()
	for piece: Dictionary in faces["paving"]:
		if int(piece["kind"]) != RoadFaces.PAD and int(piece["kind"]) != RoadFaces.APRON:
			pieces.append(piece["poly"])
	if int((faces["stats"] as Dictionary).get("clipped", 0)) == 0:
		_watertight(case_name, pieces, faces["back_edges"])
	_overlaps(case_name, pieces, n_road)
	for q: PackedVector2Array in geo.crosswalks:
		for p in q:
			var inside := false
			for poly: PackedVector2Array in pieces:
				if Geometry2D.is_point_in_polygon(p, poly) or _on_boundary(p, poly):
					inside = true
					break
			if not inside:
				_fail("crosswalk_outside", case_name)


## Fahrbahn als Stücke: je Segment 4 Streifen (die 5 Querpunkte), dazu die Kreuzungspolygone
static func _road_pieces(geo) -> Array:
	var out: Array = []
	for s: Dictionary in geo.strokes:
		var c: PackedVector2Array = s["center"]
		var nor: PackedVector2Array = s["normals"]
		var hw: float = s["hw"]
		var us := [-hw, -hw + 0.6, 0.0, hw - 0.6, hw]
		for k in range(int(s["k_a"]), int(s["k_b"])):
			for q in 4:
				out.append(PackedVector2Array([c[k] + nor[k] * float(us[q]), c[k + 1] + nor[k + 1] * float(us[q]),
					c[k + 1] + nor[k + 1] * float(us[q + 1]), c[k] + nor[k] * float(us[q + 1])]))
	for j: Dictionary in geo.junctions.values():
		out.append(j["poly"])
	return out


func _watertight(case_name: String, pieces: Array, back_edges: Array) -> void:
	var ids := {}
	var pts := []
	var edge_count := {}
	for poly: PackedVector2Array in pieces:
		var n := poly.size()
		for i in n:
			var a := _pid(ids, pts, poly[i])
			var b := _pid(ids, pts, poly[(i + 1) % n])
			if a == b:
				continue
			var key := Vector2i(mini(a, b), maxi(a, b))
			edge_count[key] = int(edge_count.get(key, 0)) + 1
	for key: Vector2i in edge_count:
		var c: int = edge_count[key]
		if c > 2:
			_fail("edge_shared_3plus", case_name)
		elif c == 1:
			var a: Vector2 = pts[key.x]
			var b: Vector2 = pts[key.y]
			if not (_on_lines(a, back_edges) and _on_lines(b, back_edges) and _on_lines((a + b) * 0.5, back_edges)):
				_fail("open_edge", "%s @ %s" % [case_name, str((a + b) * 0.5)])


## Punkt-Kennung mit Toleranz (gleiche Punkte aus verschiedenen Rechenwegen sind eine Ecke)
static func _pid(ids: Dictionary, pts: Array, p: Vector2) -> int:
	var cell := Vector2i(floori(p.x / 0.01), floori(p.y / 0.01))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for id: int in ids.get(cell + Vector2i(dx, dz), []):
				if (pts[id] as Vector2).distance_to(p) < EPS_POINT:
					return id
	var id := pts.size()
	pts.append(p)
	if not ids.has(cell):
		ids[cell] = []
	(ids[cell] as Array).append(id)
	return id


static func _on_lines(p: Vector2, lines: Array) -> bool:
	for line: PackedVector2Array in lines:
		for i in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p) < 2e-3:
				return true
	return false


static func _on_boundary(p: Vector2, poly: PackedVector2Array) -> bool:
	var n := poly.size()
	for i in n:
		if Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % n]).distance_to(p) < 1e-3:
			return true
	return false


func _overlaps(case_name: String, pieces: Array, _n_road: int) -> void:
	var grid := {}
	var boxes: Array[Rect2] = []
	for i in pieces.size():
		var box := RoadGeometry._bbox(pieces[i])
		boxes.append(box)
		for cx in range(floori(box.position.x / 8.0), floori(box.end.x / 8.0) + 1):
			for cz in range(floori(box.position.y / 8.0), floori(box.end.y / 8.0) + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(i)
	var seen := {}
	for key: Vector2i in grid:
		var list: Array = grid[key]
		for x in list.size():
			for y in range(x + 1, list.size()):
				var a: int = list[x]
				var b: int = list[y]
				var pair := Vector2i(mini(a, b), maxi(a, b))
				if seen.has(pair):
					continue
				seen[pair] = true
				var ba: Rect2 = boxes[a]
				var bb: Rect2 = boxes[b]
				if ba.end.x <= bb.position.x + 1e-3 or bb.end.x <= ba.position.x + 1e-3 						or ba.end.y <= bb.position.y + 1e-3 or bb.end.y <= ba.position.y + 1e-3:
					continue
				var area := 0.0
				for part: PackedVector2Array in Geometry2D.intersect_polygons(pieces[a], pieces[b]):
					area += absf(RoadGeometry.signed_area(part))
				if area > OVERLAP_MAX:
					_fail("overlap", "%s (%.4f m²)" % [case_name, area])


# ==============================================================================
#  NETZE
# ==============================================================================

static func _hand_cases() -> Array:
	var out: Array = []
	var m := StubModel.new()
	var j := m.node(Vector2.ZERO)
	m.road(m.node(Vector2(-80, 0)), j)
	m.road(j, m.node(Vector2(80, 0)))
	m.road(j, m.node(Vector2(0, 80)))
	out.append(["T", m])
	m = StubModel.new()
	j = m.node(Vector2.ZERO)
	for d: Vector2 in [Vector2(80, 0), Vector2(0, 80), Vector2(-80, 0), Vector2(0, -80)]:
		m.road(j, m.node(d))
	out.append(["X", m])
	for deg: float in [20.0, 35.0]:
		m = StubModel.new()
		j = m.node(Vector2.ZERO)
		m.road(m.node(Vector2(-90, 0)), j)
		m.road(j, m.node(Vector2.from_angle(deg_to_rad(-deg * 0.5)) * 90.0))
		m.road(j, m.node(Vector2.from_angle(deg_to_rad(deg * 0.5)) * 90.0))
		out.append(["Y %d°" % roundi(deg), m])
	m = StubModel.new()
	j = m.node(Vector2.ZERO)
	for k in 5:
		m.road(j, m.node(Vector2.from_angle(TAU * k / 5.0) * 85.0))
	out.append(["5-way", m])
	m = StubModel.new()
	m.road(m.node(Vector2(-60, 10)), m.node(Vector2(60, 10)))
	out.append(["dead end", m])
	m = StubModel.new()
	m.road(m.node(Vector2(-120, 0)), m.node(Vector2(120, 0)), [Vector2(-50, -35), Vector2(50, 35)])
	out.append(["S-curve", m])
	m = StubModel.new()
	j = m.node(Vector2.ZERO)
	var k := m.node(Vector2(110, 0))
	m.road(m.node(Vector2(-90, 0)), j)
	m.road(j, k, [Vector2(55, -45)])
	m.road(k, j, [Vector2(55, 45)])
	out.append(["ring with one junction", m])
	m = StubModel.new()
	j = m.node(Vector2.ZERO)
	m.road(m.node(Vector2(-90, 0)), j)
	m.road(j, m.node(Vector2(120, 0)))
	m.road(j, m.node(Vector2(120, 14)))
	out.append(["near-parallel (red)", m])
	m = StubModel.new()
	var a := m.node(Vector2(-9, 0))
	var b := m.node(Vector2(9, 0))
	m.road(m.node(Vector2(-90, 0)), a)
	m.road(a, b)
	m.road(b, m.node(Vector2(90, 0)))
	m.road(a, m.node(Vector2(-9, 80)))
	m.road(b, m.node(Vector2(9, -80)))
	out.append(["18 m link (red)", m])
	m = StubModel.new()
	m.road(m.node(Vector2(-60, -8)), m.node(Vector2(-60, 8)), [Vector2(10, -8), Vector2(18, 0), Vector2(10, 8)])
	out.append(["hairpin R 8 (red)", m])
	m = StubModel.new()
	var grid := []
	for gz in 3:
		for gx in 3:
			grid.append(m.node(Vector2((gx - 1) * 90.0, (gz - 1) * 90.0)))
	for gz in 3:
		for gx in 2:
			m.road(grid[gz * 3 + gx], grid[gz * 3 + gx + 1])
	for gz in 2:
		for gx in 3:
			m.road(grid[gz * 3 + gx], grid[(gz + 1) * 3 + gx])
	m.houses["H001"] = {"id": "H001", "p": Vector2(-45, -45), "yaw": 0.0, "size": Vector3(12, 0, 12), "door": {"side": 0}}
	m.faces.append({"at": Vector2(45, 45), "fill": "ground"})
	m.houses["H002"] = {"id": "H002", "p": Vector2(45, 35), "yaw": 0.0, "size": Vector3(10, 0, 10), "door": {"side": 0}}
	m.houses["H003"] = {"id": "H003", "p": Vector2(0, 130), "yaw": 180.0, "size": Vector3(12, 0, 10), "door": {"side": 0}}
	out.append(["3x3 grid, houses, ground block", m])
	return out


## Zufälliges ebenes Netz wie aus dem Editor: kurze Straßen, Winkel und Abstände im erlaubten Bereich, teils gebogen
static func _random_graph(rng: RandomNumberGenerator) -> StubModel:
	var m := StubModel.new()
	var center := Vector2(rng.randf_range(-250, 250), rng.randf_range(-250, 250))
	var pts: Array[Vector2] = []
	var ids: Array[String] = []
	var count := rng.randi_range(5, 14)
	var tries := 0
	while pts.size() < count and tries < 400:
		tries += 1
		var p := center + Vector2(rng.randf_range(-170, 170), rng.randf_range(-170, 170))
		var ok := true
		for q in pts:
			if q.distance_to(p) < 45.0:
				ok = false
				break
		if ok:
			pts.append(p)
			ids.append(m.node(p))
	var cand: Array = []
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			var d := pts[i].distance_to(pts[j])
			if d < 150.0:
				cand.append([d, i, j])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var edges: Array = []
	var dirs := {}
	var used_nodes := {}
	for c: Array in cand:
		var i: int = c[1]
		var j: int = c[2]
		var a := pts[i]
		var b := pts[j]
		var d := (b - a).normalized()
		var ok := true
		for e: Array in edges:
			var ea: int = e[0]
			var eb: int = e[1]
			var shared := ea == i or ea == j or eb == i or eb == j
			if not shared:
				if _seg_dist(a, b, pts[ea], pts[eb]) < 24.0:
					ok = false
					break
		if not ok:
			continue
		for node_i: int in [i, j]:
			var out_dir := d if node_i == i else -d
			for other: Vector2 in dirs.get(node_i, []):
				if rad_to_deg(absf(out_dir.angle_to(other))) < 40.0:
					ok = false
			if (dirs.get(node_i, []) as Array).size() >= 4:
				ok = false
		for k in pts.size():
			if k != i and k != j and Geometry2D.get_closest_point_to_segment(pts[k], a, b).distance_to(pts[k]) < 24.0:
				ok = false
		if not ok:
			continue
		edges.append([i, j])
		if not dirs.has(i):
			dirs[i] = []
		if not dirs.has(j):
			dirs[j] = []
		(dirs[i] as Array).append(d)
		(dirs[j] as Array).append(-d)
		used_nodes[i] = true
		used_nodes[j] = true
		var shape: Array = []
		if rng.randf() < 0.35:
			var mid := (a + b) * 0.5 + Vector2(-d.y, d.x) * rng.randf_range(-0.08, 0.08) * a.distance_to(b)
			shape.append(mid)
		m.road(ids[i], ids[j], shape)
	for i in pts.size():
		if not used_nodes.has(i):
			m.nodes.erase(ids[i])
	return m


static func _seg_dist(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
		return 0.0
	return minf(minf(Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a),
		Geometry2D.get_closest_point_to_segment(b, c, d).distance_to(b)),
		minf(Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c),
		Geometry2D.get_closest_point_to_segment(d, a, b).distance_to(d)))


# ==============================================================================
#  ZEITEN: 20-km-Netz
# ==============================================================================

func _timing() -> void:
	RoadGeometry.full_checks = false
	var m := StubModel.new()
	var n := 11
	var grid := []
	for gz in n:
		for gx in n:
			grid.append(m.node(Vector2((gx - 5) * 90.0, (gz - 5) * 90.0)))
	for gz in n:
		for gx in n - 1:
			var shape: Array = []
			if (gx + gz) % 4 == 0:
				shape.append(Vector2((gx - 4.5) * 90.0, (gz - 5) * 90.0 + 9.0))
			m.road(grid[gz * n + gx], grid[gz * n + gx + 1], shape)
	for gz in n - 1:
		for gx in n:
			m.road(grid[gz * n + gx], grid[(gz + 1) * n + gx])
	var hid := 0
	for gz in n - 1:
		for gx in n - 1:
			for q in 4:
				hid += 1
				var c := Vector2((gx - 4.5) * 90.0, (gz - 4.5) * 90.0)
				var off := [Vector2(-18, -18), Vector2(18, -18), Vector2(-18, 18), Vector2(18, 18)][q] as Vector2
				m.houses["%04X" % hid] = {"id": "%04X" % hid, "p": c + off, "yaw": 0.0, "size": Vector3(14, 0, 14), "door": {"side": 0}}
	var t0 := Time.get_ticks_usec()
	var geo = RoadGeometry.build(m)
	var t1 := Time.get_ticks_usec()
	var faces := RoadFaces.build(geo, m)
	var t2 := Time.get_ticks_usec()
	var index = GroundIndex.build(geo, m)
	var t3 := Time.get_ticks_usec()
	var geo2 = RoadGeometry.build(m, geo)
	var t4 := Time.get_ticks_usec()
	var rect := Rect2(Vector2(-60, -60), Vector2(120, 120))
	index.rebuild_rect(geo2, rect)
	var t5 := Time.get_ticks_usec()
	# Gelände: sanfte Hügel
	var raw := Terrain.blank()
	for iz in Terrain.SIZE:
		for ix in Terrain.SIZE:
			var p := Terrain.point(ix, iz)
			raw[iz * Terrain.SIZE + ix] = 6.0 * sin(p.x / 140.0) * cos(p.z / 170.0)
	var t6 := Time.get_ticks_usec()
	var pads := TerrainConform.pads_of(m, geo, raw)
	var values := TerrainConform.conform(raw, m, geo, pads)
	var t7 := Time.get_ticks_usec()
	TerrainConform.conform_rect(values, raw, m, geo, pads, rect)
	var t8 := Time.get_ticks_usec()
	var classes: PackedByteArray = index.downsample(148, 495.0, 4)
	var t9 := Time.get_ticks_usec()
	var red := 0
	for issue: Dictionary in geo.issues:
		if str(issue["severity"]) == "red":
			red += 1
	print("ZEITEN 20 km: %.1f km Straße, %d Kreuzungen, %d Pflasterstücke, %d Laternen, %d Zebrastreifen, %d rote Prüfpunkte"
		% [float(geo.stats["road_km"]), geo.junctions.size(), (faces["paving"] as Array).size(), geo.lamps.size(),
		geo.crosswalks.size(), red])
	print("  RoadGeometry.build %d ms · mit Zwischenspeicher %d ms · RoadFaces.build %d ms · GroundIndex.build %d ms · rebuild_rect 120 m %d ms"
		% [(t1 - t0) / 1000, (t4 - t3) / 1000, (t2 - t1) / 1000, (t3 - t2) / 1000, (t5 - t4) / 1000])
	print("  TerrainConform pads+conform %d ms · conform_rect %d ms · downsample 148 px %d ms · Pflaster %.0f m²"
		% [(t7 - t6) / 1000, (t8 - t7) / 1000, (t9 - t8) / 1000, float(geo.stats["paved_m2"])])
	# Stichpunkte im Raster
	var s0: Dictionary = geo.strokes[0]
	var mid := RoadGeometry.stroke_point(s0, (float((s0["mouth_v"] as Vector2).x) + float((s0["mouth_v"] as Vector2).y)) * 0.5)
	var nrm := RoadGeometry.stroke_normal(s0, (float((s0["mouth_v"] as Vector2).x) + float((s0["mouth_v"] as Vector2).y)) * 0.5)
	var walk_pt: Vector2 = mid + nrm * (float(s0["hw"]) + 1.7)
	var q: PackedVector2Array = geo.crosswalk_road[0]
	var cw := (q[0] + q[1] + q[2] + q[3]) * 0.25
	print("  Raster: Fahrbahnmitte %d (1) · Gehweg %d (4) · Zebrastreifen %d (3) · Blockinneres %d (5) · Höhe Gehweg %.2f · Bordstein %s · Minikarte %d Byte"
		% [index.class_at(mid.x, mid.y), index.class_at(walk_pt.x, walk_pt.y), index.class_at(cw.x, cw.y),
		index.class_at(-45.0 + 0.5, -45.0 + 30.0), index.ground_at(walk_pt.x, walk_pt.y),
		str(index.nearest_curb(walk_pt.x, walk_pt.y).get("distance", -1.0)), classes.size()])
