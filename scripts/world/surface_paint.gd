extends RefCounted
## surface_paint.gd – Gemalte GRASFLÄCHEN und WASSERSTELLEN einer Mission (Missionseditor: CITY › PAINT).
##
## Ein Raster aus CELL-Zellen über die ganze Stadt, je Zelle ein Byte: NONE, GRASS oder WATER. Gebaut wird es als
## weich gerundete Flächen – marching squares über die Zellmitten, die Kante läuft auf der Zellgrenze und schneidet
## Ecken schräg ab – in Kacheln zu CHUNK x CHUNK Zellen. Jede Fläche liegt knapp über der Boden-Oberkante
## (Terrain.ground_at: Straße, Gehweg, Hausflächen, Hügel), also auch auf Bordsteinen und Rampen. Unter
## begehbaren Häusern entsteht nichts (skip-Rechtecke), sonst stünde der Rasen im aufgeschnittenen Erdgeschoss.
##
## WASSER ist das begehbare Flachwasser des Spiels (effects/water.gd): dasselbe Material mit Wellen, Regentropfen und
## den Wellenringen der Figuren; Water.is_water fragt hier nach (is_water). Durchlaufen kann man es wie die Becken
## der Grünanlagen. GRAS ist der Rasen des Zentralparks (Park.lawn_material) ohne Wege, reine Optik.
##
## Gespeichert in der Mission unter city.surface: {"cell", "size", "encoding": ENCODING, "data"} – leer, wenn nichts
## gemalt ist. Kein Zug aus dem Stadt-RNG, die übrige Stadt bleibt bitgleich.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Water = preload("res://scripts/effects/water.gd")
const Park = preload("res://scripts/world/landmarks/park.gd")
const GrassSprites = preload("res://scripts/world/grass_sprites.gd")

const CELL := 2.0
const HALF_EXTENT := Config.FLOOR_SIZE / 2.0
const SIZE := int(Config.FLOOR_SIZE / CELL + 0.999)   # aufrunden: 803 m sind kein Vielfaches von CELL (vorher 726)
const CHUNK := 32
const NONE := 0
const GRASS := 1
const WATER := 2
const ENCODING := "u8-deflate-b64"
const GRASS_LIFT := 0.03      # Rasen knapp über dem Belag (der Rasen der Grünanlagen liegt ebenso)
const WATER_LIFT := 0.045     # Wasserspiegel: wie water.gd WATER_LEVEL plus halbe Plattendicke der Becken
const EDGE_REACH := 0.7       # so weit wird um jeden Eckpunkt nach der höchsten Boden-Oberkante gesucht (Bordsteine)

static var cells := PackedByteArray()
static var active := false
static var has_water := false
static var _grass_material: ShaderMaterial


static func reset() -> void:
	GrassSprites.release()
	cells = PackedByteArray()
	active = false
	has_water = false
	_grass_material = null


static func blank() -> void:
	cells = PackedByteArray()
	cells.resize(SIZE * SIZE)
	active = true
	has_water = false


## Gemalte Flächen aus der Mission übernehmen (city.surface); leer = nichts gemalt
static func set_from_city(city: Dictionary) -> void:
	cells = PackedByteArray()
	active = false
	has_water = false
	var raw: Variant = city.get("surface", {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return
	var bytes := decode(raw as Dictionary)
	if bytes.size() != SIZE * SIZE:
		return
	cells = bytes
	_refresh_flags()


static func _refresh_flags() -> void:
	active = not cells.is_empty() and cells.count(NONE) < cells.size()
	has_water = active and cells.has(WATER)


## Ältere Rastergröße (gespeichert vor der 9-m-Fahrbahn: FLOOR_SIZE 726, size 363) geht nicht verloren: Die Zellen kommen an
## ihrer Weltlage ins neue Raster (beide um 0 zentriert, auf ganze Zellen gerundet – höchstens 1 m Versatz).
static func decode(d: Dictionary) -> PackedByteArray:
	var size := int(d.get("size", 0))
	if String(d.get("encoding", "")) != ENCODING or size <= 0 or not is_equal_approx(float(d.get("cell", CELL)), CELL):
		return PackedByteArray()
	var packed := Marshalls.base64_to_raw(String(d.get("data", "")))
	if packed.is_empty():
		return PackedByteArray()
	var raw := packed.decompress(size * size, FileAccess.COMPRESSION_DEFLATE)
	if size == SIZE or raw.size() != size * size:
		return raw
	var out := PackedByteArray()
	out.resize(SIZE * SIZE)
	var shift := roundi((HALF_EXTENT - float(size) * CELL * 0.5) / CELL)
	for j in size:
		for i in size:
			var v := raw[j * size + i]
			var ni := i + shift
			var nj := j + shift
			if v != NONE and ni >= 0 and nj >= 0 and ni < SIZE and nj < SIZE:
				out[nj * SIZE + ni] = v
	return out


## Für die Mission: {} wenn nichts gemalt ist
static func encode() -> Dictionary:
	_refresh_flags()
	if not active:
		return {}
	return {"cell": CELL, "size": SIZE, "encoding": ENCODING,
		"data": Marshalls.raw_to_base64(cells.compress(FileAccess.COMPRESSION_DEFLATE))}


static func index_of(x: float, z: float) -> int:
	var i := int(floor((x + HALF_EXTENT) / CELL))
	var j := int(floor((z + HALF_EXTENT) / CELL))
	if i < 0 or j < 0 or i >= SIZE or j >= SIZE:
		return -1
	return j * SIZE + i


static func kind_at(x: float, z: float) -> int:
	if not active or cells.is_empty():
		return NONE
	var index := index_of(x, z)
	return cells[index] if index >= 0 else NONE


static func is_water(x: float, z: float) -> bool:
	return has_water and kind_at(x, z) == WATER


## Mittelpunkt der Zelle (i, j) in der Ebene
static func cell_center(i: int, j: int) -> Vector2:
	return Vector2(-HALF_EXTENT + (float(i) + 0.5) * CELL, -HALF_EXTENT + (float(j) + 0.5) * CELL)


## PINSEL: Kreis um p mit radius auf kind setzen (NONE = radieren). Liefert die berührten Kacheln (Vector2i).
static func paint(p: Vector3, radius: float, kind: int) -> Array:
	if cells.size() != SIZE * SIZE:
		blank()
	active = true
	var touched := {}
	var r := maxf(radius, CELL * 0.5)
	var i0 := maxi(int(floor((p.x - r + HALF_EXTENT) / CELL)), 0)
	var i1 := mini(int(floor((p.x + r + HALF_EXTENT) / CELL)), SIZE - 1)
	var j0 := maxi(int(floor((p.z - r + HALF_EXTENT) / CELL)), 0)
	var j1 := mini(int(floor((p.z + r + HALF_EXTENT) / CELL)), SIZE - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var c := cell_center(i, j)
			if c.distance_to(Vector2(p.x, p.z)) > r:
				continue
			var index := j * SIZE + i
			if cells[index] == kind:
				continue
			cells[index] = kind
			# die Nachbarkachel mit: die Fläche reicht über die Kachelgrenze bis zur nächsten Zellmitte
			for di in [-1, 0]:
				for dj in [-1, 0]:
					touched[Vector2i(clampi((i + di) / CHUNK, 0, SIZE / CHUNK), clampi((j + dj) / CHUNK, 0, SIZE / CHUNK))] = true
	if kind == WATER:
		has_water = true
	return touched.keys()


## Fläche je Sorte in Quadratmetern (für die Anzeige im Editor)
static func area_of(kind: int) -> float:
	return float(cells.count(kind)) * CELL * CELL


# ==============================================================================
#  BAU
# ==============================================================================

## Alle Kacheln bauen, in denen etwas gemalt ist. skip = Rechtecke (x, z), unter denen nichts entsteht (Häuser).
## Liefert Kachel (Vector2i) -> Node3D, damit der Editor einzelne Kacheln neu bauen kann.
static func build(parent: Node3D, materials, skip: Array) -> Dictionary:
	var built := {}
	if not active:
		return built
	var chunks := SIZE / CHUNK + 1
	for cz in chunks:
		for cx in chunks:
			var node := build_chunk(parent, materials, Vector2i(cx, cz), skip)
			if node != null:
				built[Vector2i(cx, cz)] = node
	return built


## Eine Kachel bauen (null, wenn darin nichts gemalt ist). Die Quadrate laufen zwischen den Zellmitten (i, j) bis
## (i + 1, j + 1) für i, j in der Kachel – die letzte Reihe greift damit in die Nachbarkachel.
static func build_chunk(parent: Node3D, materials, chunk: Vector2i, skip: Array) -> Node3D:
	if cells.size() != SIZE * SIZE:
		return null
	var i_from := chunk.x * CHUNK
	var j_from := chunk.y * CHUNK
	var i_to := mini(i_from + CHUNK, SIZE - 1)
	var j_to := mini(j_from + CHUNK, SIZE - 1)
	if i_from >= SIZE - 1 or j_from >= SIZE - 1:
		return null
	# Zellen der Kachel samt Rand einlesen, Häuser ausblenden
	var any := false
	var local := {}   # Vector2i -> Sorte (nur gemalte, nicht unter Häusern)
	for j in range(j_from, j_to + 1):
		for i in range(i_from, i_to + 1):
			var v := cells[j * SIZE + i]
			if v == NONE:
				continue
			var c := cell_center(i, j)
			var hidden := false
			for r: Rect2 in skip:
				if r.has_point(c):
					hidden = true
					break
			if hidden:
				continue
			local[Vector2i(i, j)] = v
			any = true
	if not any:
		return null
	var origin := cell_center(i_from, j_from)
	var holder := Node3D.new()
	holder.name = "Paint_%d_%d" % [chunk.x, chunk.y]
	holder.position = Vector3(origin.x, 0.0, origin.y)
	holder.set_meta("keep_visible", true)
	var heights := {}   # Gitterpunkt in halben Zellen -> Boden-Oberkante
	for kind: int in [GRASS, WATER]:
		var mesh := _surface(local, kind, i_from, j_from, i_to, j_to, origin, heights)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Grass" if kind == GRASS else "Water"
		mi.mesh = mesh
		mi.material_override = _grass(materials) if kind == GRASS else Water.material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("keep_visible", true)
		holder.add_child(mi)
	if holder.get_child_count() == 0:
		holder.free()   # nie im Baum gewesen
		return null
	parent.add_child(holder)
	# GRASBÜSCHEL (grass_sprites.gd) auf den Gras-Zellen dieser Kachel (nächste Zelle entscheidet), auf dem Boden
	if holder.has_node("Grass"):
		var span := Vector2(float(i_to - i_from), float(j_to - j_from)) * CELL
		var keep := func(x: float, z: float) -> bool:
			var ci := int(floor((x + origin.x + HALF_EXTENT) / CELL))
			var cj := int(floor((z + origin.y + HALF_EXTENT) / CELL))
			return int(local.get(Vector2i(ci, cj), NONE)) == GRASS
		var ground := func(x: float, z: float) -> float: return Terrain.ground_at(x + origin.x, z + origin.y) + GRASS_LIFT
		GrassSprites.scatter(holder, span / 2.0, span / 2.0, 0.0, keep, origin, ground)
	return holder


## Dreiecke einer Sorte über marching squares. Eckreihenfolge je Quadrat: 0 (i, j), 1 (i+1, j), 2 (i+1, j+1),
## 3 (i, j+1); der Umlauf Ecke, Kantenmitte, Ecke … nimmt jede Ecke auf, die drin liegt, und jede Kantenmitte
## zwischen drin und draußen. Das ergibt in allen 16 Fällen ein konvexes Vieleck (der Sattel als Sechseck über
## die Diagonale) – ein Fächer vom ersten Punkt reicht.
static func _surface(local: Dictionary, kind: int, i_from: int, j_from: int, i_to: int, j_to: int, origin: Vector2,
		heights: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := GRASS_LIFT if kind == GRASS else WATER_LIFT
	var count := 0
	var corner_offsets := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	for j in range(j_from, j_to):
		for i in range(i_from, i_to):
			var inside: Array[bool] = []
			var n := 0
			for o: Vector2i in corner_offsets:
				var hit := int(local.get(Vector2i(i + o.x, j + o.y), NONE)) == kind
				inside.append(hit)
				if hit:
					n += 1
			if n == 0:
				continue
			# Umlauf in halben Zellen (Gitter: 2 * Zellindex, Kantenmitten dazwischen)
			var poly: Array[Vector2i] = []
			for k in 4:
				var a: Vector2i = corner_offsets[k]
				var b: Vector2i = corner_offsets[(k + 1) % 4]
				if inside[k]:
					poly.append(Vector2i(2 * (i + a.x), 2 * (j + a.y)))
				if inside[k] != inside[(k + 1) % 4]:
					poly.append(Vector2i(2 * i + a.x + b.x, 2 * j + a.y + b.y))
			if poly.size() < 3:
				continue
			var pts: Array[Vector3] = []
			for g: Vector2i in poly:
				pts.append(_vertex(g, origin, lift, heights))
			# Umlaufsinn: Normale nach oben (Godot: im Uhrzeigersinn von oben gesehen ist vorne)
			for t in range(1, pts.size() - 1):
				for v: Vector3 in [pts[0], pts[t], pts[t + 1]]:
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(v.x + origin.x, v.z + origin.y))
					st.add_vertex(v)
				count += 1
	if count == 0:
		return null
	return st.commit()


## Eckpunkt (Gitter in halben Zellen) lokal zur Kachel, auf der höchsten Boden-Oberkante im Umkreis EDGE_REACH –
## so liegt die Fläche an einem Bordstein oder einer Rampe nie im Belag.
static func _vertex(g: Vector2i, origin: Vector2, lift: float, heights: Dictionary) -> Vector3:
	var x := -HALF_EXTENT + (float(g.x) * 0.5 + 0.5) * CELL
	var z := -HALF_EXTENT + (float(g.y) * 0.5 + 0.5) * CELL
	var y: float
	if heights.has(g):
		y = heights[g]
	else:
		y = Terrain.ground_at(x, z)
		for o: Vector2 in [Vector2(EDGE_REACH, 0.0), Vector2(-EDGE_REACH, 0.0), Vector2(0.0, EDGE_REACH), Vector2(0.0, -EDGE_REACH)]:
			y = maxf(y, Terrain.ground_at(x + o.x, z + o.y))
		heights[g] = y
	return Vector3(x - origin.x, y + lift, z - origin.y)


## Rasen ohne Wege (Layout 0), EIN Material für alle Flächen, Wetter über die Material-Registry wie im Park
static func _grass(materials) -> ShaderMaterial:
	if _grass_material == null:
		_grass_material = Park.lawn_material(materials, 0.45, 0, Vector2.ZERO, 5000.0, 0.0, 1.0, 2.6, 1.6, 0.0, 0.1)
	return _grass_material
