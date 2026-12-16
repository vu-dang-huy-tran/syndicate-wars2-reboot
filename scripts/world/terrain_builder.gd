extends RefCounted
## terrain_builder.gd – BAUT DAS GELÄNDE (terrain.gd) als Geometrie: die Fahrbahn als Höhenfeld-Netz in Kacheln und
## die Gehwegplatten als Flächen, die dem Hang folgen (10 cm über der Fahrbahn, mit Bordstein-Seiten). Beides mit
## Kollision aus den eigenen Dreiecken (ConcavePolygonShape3D) – create_trimesh_shape() läse das Netz von der GPU
## zurück (gemessen 1–8 ms je Form, siehe swars-map-mad-format).
##
## Nur im Einsatz, wenn Terrain.active ist: Die flache Stadt behält ihren Boden-Quader und ihre Gehweg-Quader.
##
## Beide Netze nutzen dieselben Stützstellen: das Geländeraster (Terrain.CELL = 6 m) UND die Bordsteinlinien. Deshalb liegt
## die Gehwegplatte überall genau parallel über der Fahrbahn – der Straßen-Shader (world_pos.xz) zeichnet Markierungen,
## Bordsteine und Pflaster wie bisher, er fragt keine Höhe ab.
##
## STÜTZLINIEN (2026-10-21, Fahrbahn 9 m, Raster 73 m): Bis dahin lagen alle Blockkanten auf dem 6-m-Raster (66 = 11 Zellen,
## Bordsteine bei ±30). Bei 73 m nicht mehr – die Fahrbahn bog sich zwischen zwei Rasterpunkten anders als die Plattenkante
## darüber, und wo der nächste Rasterpunkt im Block schon abtaucht (BLOCK_DIVE), sank die Fahrbahn vor dem Bordstein ab. Jetzt
## bekommt das Fahrbahnnetz an JEDER Bordsteinlinie eine Stützlinie (genau an der Kante, Höhe = Gelände wie an der
## Plattenkante) und eine zweite CURB_INNER innen unter der Platte: Bis dorthin bleibt die Fahrbahn auf Straßenhöhe, erst
## dahinter taucht sie ab (_inside_block mit DIVE_MARGIN). Die Höhe zwischen den Stützstellen bleibt eben je Dreieck (mesh_y);
## underground_plan prüft Keller und Tunnel gegen genau dieses Netz.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

## Kacheln der Fahrbahn: 12 x 12 zu je ~14 Zellen – klein genug fürs Frustum-Culling, groß genug für wenige Draw Calls
const GROUND_CHUNK_CELLS := 14


## Unter den Blöcken taucht die Fahrbahn um so viel ab: Die Gehwegplatte ist dort unter Häusern auf deren Fläche
## eingeebnet und kann bergseitig UNTER dem Gelände liegen – die Fahrbahnfläche stäche sonst in die Erdgeschosse.
const BLOCK_DIVE := 8.0
## Zweite Stützlinie so weit innen unter der Plattenkante (siehe Kopf) ...
const CURB_INNER := 0.05
## ... und erst mehr als so weit innerhalb des Bordsteins taucht ein Stützpunkt ab (die innere Linie bleibt sicher oben)
const DIVE_MARGIN := 0.1
## Stützstellen näher als das gelten als eine
const LINE_MERGE := 0.01

## Stützlinien je Achse (Weltmeter, sortiert) – hängen nur an Konstanten, einmal berechnet
static var _lines := PackedFloat32Array()


static func _inside_block(p: Vector3) -> bool:
	var half := Config.SIDEWALK_SIZE / 2.0 - DIVE_MARGIN
	var bx := roundf(p.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(p.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	return absf(p.x - bx) < half and absf(p.z - bz) < half


## Stützlinien des Fahrbahnnetzes auf einer Achse (für x und z dieselben): jeder Rasterpunkt des Geländes, jede
## Bordsteinkante (Block i: i · BLOCK_SPACING ± SIDEWALK_SIZE/2) und CURB_INNER innen daneben, über die ganze Karte.
static func support_lines() -> PackedFloat32Array:
	if not _lines.is_empty():
		return _lines
	var raw: Array[float] = []
	for k in Terrain.SIZE:
		raw.append(-Terrain.HALF_EXTENT + float(k) * Terrain.CELL)
	var half := Config.SIDEWALK_SIZE / 2.0
	var reach := int(ceil(Terrain.HALF_EXTENT / Config.BLOCK_SPACING)) + 1
	for i in range(-reach, reach + 1):
		var c := float(i) * Config.BLOCK_SPACING
		for v: float in [c - half, c - half + CURB_INNER, c + half - CURB_INNER, c + half]:
			if v > -Terrain.HALF_EXTENT + LINE_MERGE and v < Terrain.HALF_EXTENT - LINE_MERGE:
				raw.append(v)
	raw.sort()
	var out := PackedFloat32Array()
	for v in raw:
		if out.is_empty() or v - out[out.size() - 1] > LINE_MERGE:
			out.append(v)
	_lines = out
	return _lines


## Stützlinien im Bereich der Rasterindizes i0..i1 (Kachel): beide Enden sind Rasterpunkte und gehören dazu
static func _lines_between(i0: int, i1: int) -> PackedFloat32Array:
	var lines := support_lines()
	var lo := -Terrain.HALF_EXTENT + float(i0) * Terrain.CELL
	var hi := -Terrain.HALF_EXTENT + float(i1) * Terrain.CELL
	var a := lines.bsearch(lo - LINE_MERGE, true)
	var out := PackedFloat32Array()
	for k in range(a, lines.size()):
		if lines[k] > hi + LINE_MERGE:
			break
		out.append(lines[k])
	return out


## Höhe eines Stützpunkts des Fahrbahnnetzes: Gelände (bilinear), im Block um BLOCK_DIVE abgesenkt
static func vertex_y(x: float, z: float) -> float:
	var h := Terrain.height_at(x, z)
	if _inside_block(Vector3(x, 0.0, z)):
		h -= BLOCK_DIVE
	return h


## Höhe des Fahrbahnnetzes an (x, z): die Dreiecke von _grid_body – [a, b, c] und [b, d, c] je Zelle zwischen vier
## Stützlinien, Diagonale von (x1, z0) nach (x0, z1).
static func mesh_y(x: float, z: float) -> float:
	var lines := support_lines()
	var n := lines.size()
	var ix := clampi(lines.bsearch(x, true) - 1, 0, n - 2)
	var iz := clampi(lines.bsearch(z, true) - 1, 0, n - 2)
	var x0 := lines[ix]
	var x1 := lines[ix + 1]
	var z0 := lines[iz]
	var z1 := lines[iz + 1]
	var tx := clampf((x - x0) / (x1 - x0), 0.0, 1.0)
	var tz := clampf((z - z0) / (z1 - z0), 0.0, 1.0)
	var b := vertex_y(x1, z0)
	var c := vertex_y(x0, z1)
	if tx + tz <= 1.0:
		var a := vertex_y(x0, z0)
		return a + (b - a) * tx + (c - a) * tz
	var d := vertex_y(x1, z1)
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)


## Höchster Punkt des Fahrbahnnetzes über dem Rechteck x0..x1, z0..z1. Das Netz ist stückweise eben, sein Maximum liegt also
## an einer Ecke, an einem Schnitt des Randes mit einer Dreieckskante (Stützlinie oder Diagonale) oder an einem Stützpunkt
## im Inneren – genau diese Stellen werden ausgewertet, kein Abtasten.
static func mesh_top(x0: float, x1: float, z0: float, z1: float) -> float:
	var top := maxf(maxf(_edge_top(z0, x0, x1, true), _edge_top(z1, x0, x1, true)),
		maxf(_edge_top(x0, z0, z1, false), _edge_top(x1, z0, z1, false)))
	var lines := support_lines()
	var kx0 := lines.bsearch(x0, true)
	var kz0 := lines.bsearch(z0, true)
	for kz in range(kz0, lines.size()):
		if lines[kz] > z1:
			break
		for kx in range(kx0, lines.size()):
			if lines[kx] > x1:
				break
			top = maxf(top, vertex_y(lines[kx], lines[kz]))
	return top


## Höchster Punkt des Netzes auf einer achsparallelen Kante: along_x = Kante entlang x bei z = fixed (von a bis b),
## sonst entlang z bei x = fixed.
static func _edge_top(fixed: float, a: float, b: float, along_x: bool) -> float:
	var lines := support_lines()
	var n := lines.size()
	var top := maxf(_at(a, fixed, along_x), _at(b, fixed, along_x))
	# Lage der Kante in ihrer Querzelle: die Diagonale schneidet jede Längszelle bei t_along = 1 - t_fixed
	var jf := clampi(lines.bsearch(fixed, true) - 1, 0, n - 2)
	var tf := clampf((fixed - lines[jf]) / (lines[jf + 1] - lines[jf]), 0.0, 1.0)
	var k0 := clampi(lines.bsearch(a, true) - 1, 0, n - 2)
	for k in range(k0, n - 1):
		var l0 := lines[k]
		if l0 > b:
			break
		if l0 > a:
			top = maxf(top, _at(l0, fixed, along_x))          # Stützlinie quer zur Kante
		var dg := l0 + (1.0 - tf) * (lines[k + 1] - l0)       # Diagonale
		if dg > a and dg < b:
			top = maxf(top, _at(dg, fixed, along_x))
	return top


static func _at(along: float, fixed: float, along_x: bool) -> float:
	return mesh_y(along, fixed) if along_x else mesh_y(fixed, along)


## Fahrbahn als Kachelnetz unter parent (Ursprung 0). Liefert den Wurzelknoten "Ground".
static func build_ground(parent: Node3D, material: Material, layer: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	parent.add_child(root)
	var cells := Terrain.SIZE - 1
	support_lines()
	var chunks := int(ceil(float(cells) / GROUND_CHUNK_CELLS))
	for cz in chunks:
		for cx in chunks:
			var x0 := cx * GROUND_CHUNK_CELLS
			var z0 := cz * GROUND_CHUNK_CELLS
			var x1 := mini(x0 + GROUND_CHUNK_CELLS, cells)
			var z1 := mini(z0 + GROUND_CHUNK_CELLS, cells)
			var body := _grid_body("GroundChunk_%d_%d" % [cx, cz], x0, z0, x1, z1, 0.0, material, layer)
			root.add_child(body)
	return root


## Ein Rechteck des Rasters (Indizes x0..x1, z0..z1) als Fläche mit Kollision, lift Meter über dem Gelände. Stützstellen:
## die Rasterpunkte und die Bordsteinlinien dazwischen (support_lines), Höhe bilinear aus dem Gelände.
static func _grid_body(body_name: String, x0: int, z0: int, x1: int, z1: int, lift: float, material: Material,
		layer: int) -> StaticBody3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var xs := _lines_between(x0, x1)
	var zs := _lines_between(z0, z1)
	var w := xs.size()
	for z in zs:
		for x in xs:
			# unter der Gehwegplatte taucht sie ab: nie sichtbar, darf der Platte nicht im Weg sein
			verts.append(Vector3(x, vertex_y(x, z) + lift, z))
			normals.append(Terrain.normal_at(x, z))
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	for iz in range(zs.size() - 1):
		for ix in range(w - 1):
			var a := iz * w + ix
			var tri := [a, a + 1, a + w, a + 1, a + w + 1, a + w]
			for k: int in tri:
				indices.append(k)
				faces.append(verts[k])
	return _body(body_name, verts, normals, indices, faces, material, layer)


static func _grid_normal(ix: int, iz: int) -> Vector3:
	var s := Terrain.SIZE
	var l := Terrain.heights[iz * s + maxi(ix - 1, 0)]
	var r := Terrain.heights[iz * s + mini(ix + 1, s - 1)]
	var d := Terrain.heights[maxi(iz - 1, 0) * s + ix]
	var u := Terrain.heights[mini(iz + 1, s - 1) * s + ix]
	return Vector3(l - r, 2.0 * Terrain.CELL, d - u).normalized()


static func _body(body_name: String, verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array,
		faces: PackedVector3Array, material: Material, layer: int) -> StaticBody3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	var visual := MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = mesh
	visual.material_override = material
	visual.set_meta("keep_visible", true)   # Sichtweiten (level_of_detail.gd) gelten für den Boden nicht
	body.add_child(visual)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = false
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	return body


## GEHWEGPLATTE auf dem Gelände: Oberfläche = Gelände + height über dem Rechteck (Mitte center.xz, Kanten size_x,
## size_z), dazu vier Bordstein-Seiten bis auf die Fahrbahn. Die Kanten müssen auf dem Raster liegen (Blockkanten,
## Straßenstreifen, Wahrzeichen-Platten tun das); dazwischen folgen die Stützpunkte dem Raster.
##
## surface: Oberkante an (x, z) statt Gelände + height (Blöcke: eingeebnete Hausflächen, block_builder.surface_at);
## cut_x / cut_z: zusätzliche Stützstellen (Kanten der Hausflächen und ihrer Rampen), step: Rasterweite dazwischen.
static func slab(body_name: String, center: Vector3, size_x: float, size_z: float, height: float, material: Material,
		layer: int, surface := Callable(), cut_x := PackedFloat32Array(), cut_z := PackedFloat32Array(),
		step := Terrain.CELL) -> StaticBody3D:
	var xs := _cuts(center.x - size_x / 2.0, center.x + size_x / 2.0, step, cut_x)
	var zs := _cuts(center.z - size_z / 2.0, center.z + size_z / 2.0, step, cut_z)
	var top := func(x: float, z: float) -> float:
		return float(surface.call(x, z)) if surface.is_valid() else Terrain.height_at(x, z) + height
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	var w := xs.size()
	for z in zs:
		for x in xs:
			verts.append(Vector3(x, float(top.call(x, z)), z))
			normals.append(Vector3.UP)
	for iz in range(zs.size() - 1):
		for ix in range(w - 1):
			var a := iz * w + ix
			for k: int in [a, a + 1, a + w, a + 1, a + w + 1, a + w]:
				indices.append(k)
				faces.append(verts[k])
	# Normalen der Oberseite aus den Nachbarpunkten (die Platte ist unter Häusern eben, dazwischen geneigt)
	var cols := w
	for iz in zs.size():
		for ix in cols:
			var l := verts[iz * cols + maxi(ix - 1, 0)]
			var r := verts[iz * cols + mini(ix + 1, cols - 1)]
			var d := verts[maxi(iz - 1, 0) * cols + ix]
			var u := verts[mini(iz + 1, zs.size() - 1) * cols + ix]
			var n := (u - d).cross(r - l).normalized()
			normals[iz * cols + ix] = n if n.y > 0.0 else -n
	# Bordstein-Seiten: je Kante ein Streifen vom Gelände bis zur Plattenoberkante, Normale nach außen
	var edges := [
		[_line(xs, zs[0], true), Vector3(0, 0, -1)], [_line(xs, zs[zs.size() - 1], true), Vector3(0, 0, 1)],
		[_line(zs, xs[0], false), Vector3(-1, 0, 0)], [_line(zs, xs[w - 1], false), Vector3(1, 0, 0)]]
	for edge: Array in edges:
		var points: Array = edge[0]
		var outward: Vector3 = edge[1]
		for i in points.size() - 1:
			var a2: Vector3 = points[i]
			var b2: Vector3 = points[i + 1]
			var base := verts.size()
			verts.append(Vector3(a2.x, Terrain.height_at(a2.x, a2.z) - 0.05, a2.z))
			verts.append(Vector3(b2.x, Terrain.height_at(b2.x, b2.z) - 0.05, b2.z))
			verts.append(Vector3(a2.x, float(top.call(a2.x, a2.z)), a2.z))
			verts.append(Vector3(b2.x, float(top.call(b2.x, b2.z)), b2.z))
			for n in 4:
				normals.append(outward)
			# Wicklung so, dass die Seite nach außen zeigt (Godot: gegen den Uhrzeigersinn = vorn)
			var quad := [base, base + 2, base + 1, base + 1, base + 2, base + 3]
			var probe := (verts[base + 2] - verts[base]).cross(verts[base + 1] - verts[base])
			if probe.dot(outward) < 0.0:
				quad = [base, base + 1, base + 2, base + 1, base + 3, base + 2]
			for k: int in quad:
				indices.append(k)
				faces.append(verts[k])
	return _body(body_name, verts, normals, indices, faces, material, layer)


## Stützstellen von a bis b: beide Enden, jeder Rasterpunkt (Weite step, am Geländeraster ausgerichtet) und die
## Zusatzstellen extra – sortiert, Doppelte (näher als 0,2 m) zusammengelegt
static func _cuts(a: float, b: float, step: float, extra: PackedFloat32Array) -> PackedFloat32Array:
	var raw: Array[float] = [a, b]
	var first := int(ceil((a + Terrain.HALF_EXTENT) / step + 0.001))
	var last := int(floor((b + Terrain.HALF_EXTENT) / step - 0.001))
	for i in range(first, last + 1):
		raw.append(-Terrain.HALF_EXTENT + i * step)
	for v in extra:
		if v > a + 0.2 and v < b - 0.2:
			raw.append(v)
	raw.sort()
	var out := PackedFloat32Array()
	for v in raw:
		if out.is_empty() or v - out[out.size() - 1] > 0.2:
			out.append(v)
		elif v == b:
			out[out.size() - 1] = b   # das Ende gewinnt, die Kante liegt exakt
	return out


static func _line(along: PackedFloat32Array, fixed: float, along_x: bool) -> Array:
	var out: Array = []
	for v in along:
		out.append(Vector3(v, 0.0, fixed) if along_x else Vector3(fixed, 0.0, v))
	return out
