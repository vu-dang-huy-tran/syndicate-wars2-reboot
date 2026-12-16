extends RefCounted
## swars_object_decks.gd – Bauhilfen für ORIGINAL-OBJEKTE in der Stadt-Navigation (city_edits.gd, physikalischer
## Bau). Alles statisch und nur beim Stadtbau: kein Würfel (_ctx.rng), keine Physikabfrage, nichts je Bild.
##
##   world_faces / box_faces   Dreiecke aus dem Objektraum in die Welt
##   carve_rects / add_carves  AUSSPARUNGEN: Wo ein Objekt zwischen Boden und Kopfhöhe (WALK_UNDER_CLEARANCE) im
##                             Weg ist, wird die gebackene Gehweg-/Fahrbahn-Navigation ausgeschnitten – Pfeiler,
##                             niedrige Rampen, Objekte auf der Fahrbahn. Unter einer hohen Brücke bleibt sie: Dort
##                             läuft man DRUNTER durch. Die Hindernisse leben nur bis zum Backen
##                             (CityNavigation.BAKE_TEMP_GROUP, bake() gibt sie frei).
##   island_carve              Inselschutz: Recast legt auf jede ebene Oberseite (Mauer, Kiste, Tank) eine kleine
##                             Laufinsel – dort landete ein Klick, und niemand kommt hin. Ein Hindernis über der
##                             Grundfläche ab bottom + lift schneidet sie weg, ohne den Boden daneben anzufassen
##                             (die Gehweg-Navigation liegt bis 0,55 m hoch).
##   feet                      ZUGÄNGE: Randkanten der Lauffläche, die den Boden berühren (Rampenfuß, Treppenfuß).
##                             Je Zugang ein Punktpaar [Boden, Deck] für einen NavigationLink3D (city_navigation).
##   find_supports             wer auf wem steht (Laterne auf der Brücke): Fällt der Träger, fällt der Reiter mit.
##   deck_height               Höhe der Lauffläche an einem Punkt (Trägersuche, Zugänge)
##
## Einträge für find_supports (city_edits._build_physical): Dictionary mit
##   id (Missions-id), spec (resolve-Ergebnis, bekommt "on"), bottom, top (Welt-y), centre (Vector3),
##   rect (Rect2, waagerechte Hülle der gedrehten Grundfläche), deck_world (PackedVector3Array, leer ohne Deck),
##   loose (bool)

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")

const CARVE_CELL := 0.5           # Raster der Aussparungen (Weltmeter, wie das Backraster NAV_CELL)
const CARVE_MAX_RECTS := 96       # mehr Rechtecke je Objekt -> eines um alles (Warnung)
const CARVE_VERTICAL_NY := 0.3    # flacher als das: Dreieck gilt als Wand, zählt über seine ganze Höhe
const CARVE_BELOW := 0.3          # Flächen bis so weit UNTER dem Boden zählen noch (eingesunkene Objekte)
const CARVE_WALL_REACH := 0.35    # eine Wand sperrt die Zellen, deren Mitte so nah an ihr liegt
const CARVE_BAND_SLACK := 3.0     # Boden liegt höchstens so weit über/unter dem Gelände (Hausflächen bis ~1 m)
const ISLAND_MIN_HEIGHT := 0.75   # niedrigere Objekte haben keine Insel (Recast klettert 0,25 und rundet)
const ISLAND_LIFT_BOXES := 0.75   # Inselschutz ab bottom + lift – Quaderkörper
const ISLAND_LIFT_MESH := 2.0     # Dreieckskörper (Tore, Schilder auf Stelzen): darunter bleibt begehbar
const FOOT_TOUCH := 0.35          # Randkante so nah am Boden = Zugang
const FOOT_MERGE := 2.0           # Kanten eines Zugangs liegen höchstens so weit auseinander
const FOOT_SAME_SIDE := 0.7       # und zeigen in dieselbe Richtung (cos ~45°; sonst Rampe links + rechts = eins)
const FOOT_MIN_LEN := 0.8         # kürzere Zugänge (Kantenlänge gesamt) taugen nicht (Agentenradius 0,5)
const FOOT_INSET := 1.0           # Linkpunkte so weit vor bzw. hinter der Kante
const FOOT_LIFT := 0.25           # und so weit über Boden/Deck (der Link rastet auf das nächste Polygon)
const SUPPORT_BELOW := 0.6        # Unterkante des Reiters bis so weit unter der Trägeroberseite ...
const SUPPORT_ABOVE := 0.3        # ... oder so weit darüber
const SUPPORT_OVERLAP := 0.25     # Anteil der Reiter-Grundfläche über dem Träger


# ==============================================================================
#  DREIECKE
# ==============================================================================

static func world_faces(local: PackedVector3Array, xform: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(local.size())
	for i in local.size():
		out[i] = xform * local[i]
	return out


## Katalog-Quader [cx, cy, cz, sx, sy, sz] als Welt-Dreiecke (12 je Quader)
static func box_faces(boxes: Array, xform: Transform3D) -> PackedVector3Array:
	return world_faces(SwarsObjects.box_triangles(boxes), xform)


## Höhe der Lauffläche (Welt-Dreiecke) bei (x, z): die dem Wert near_y nächste, wenn mehrere Lagen übereinander
## liegen. NAN, wenn der Punkt neben dem Deck liegt.
static func deck_height(deck_world: PackedVector3Array, x: float, z: float, near_y: float) -> float:
	var best := NAN
	var best_d := INF
	for t in deck_world.size() / 3:
		var a := deck_world[3 * t]
		var b := deck_world[3 * t + 1]
		var c := deck_world[3 * t + 2]
		if x < minf(a.x, minf(b.x, c.x)) - 0.01 or x > maxf(a.x, maxf(b.x, c.x)) + 0.01:
			continue
		if z < minf(a.z, minf(b.z, c.z)) - 0.01 or z > maxf(a.z, maxf(b.z, c.z)) + 0.01:
			continue
		var h := SwarsObjects.tri_height(a, b, c, x, z)
		if is_nan(h):
			continue
		var d := absf(h - near_y)
		if d < best_d:
			best_d = d
			best = h
	return best


## Waagerecht projizierte Fläche (m²)
static func area(tris: PackedVector3Array) -> float:
	var total := 0.0
	for t in tris.size() / 3:
		var a := tris[3 * t]
		var b := tris[3 * t + 1]
		var c := tris[3 * t + 2]
		total += absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) / 2.0
	return total


# ==============================================================================
#  AUSSPARUNGEN
# ==============================================================================

## Rechtecke, in denen das Objekt (Welt-Dreiecke) im Laufraum über dem Boden steht:
## [{rect: Rect2 (x, z), low: float, high: float}]. Raster CARVE_CELL; eine Zelle ist gesperrt, wenn eine Fläche
## zwischen g - CARVE_BELOW und g + clearance liegt (g = ground.call(x, z) je Zellmitte, einmal je Zelle).
## ground darf NAN liefern: Die Zelle zählt dann nicht (Fahrbahn-Aussparung auf einem Block – dort gibt es keine
## Fahrbahn-Navigation, und die Bodenabfrage kostet 2-8 µs).
## Flache und schräge Dreiecke zählen mit ihrer Höhe an jeder Zellmitte darin, Wände (|ny| < CARVE_VERTICAL_NY)
## mit ihrer ganzen Höhe auf den Zellen nahe ihrer Grundlinie. Zeilenläufe werden zusammengefasst, gleiche Läufe
## übereinander ebenso.
static func carve_rects(faces: PackedVector3Array, clearance: float, ground: Callable) -> Array:
	var cells := {}    # Vector2i -> Vector2(low, high) der sperrenden Höhen
	var grounds := {}  # Vector2i -> Boden (float, NAN = überspringen)
	var cell := CARVE_CELL
	if faces.size() < 3:
		return []
	# Grobes Höhenband für die ganze Form: Dreiecke, die sicher über Kopfhöhe (Dach eines Turms) oder tief unter
	# jedem Boden liegen, werden gar nicht erst gerastert – das spart bei großen Formen fast alles. ground ist
	# Terrain.ground_at (oder NAN): höchstens CARVE_BAND_SLACK über/unter dem Gelände (Hausflächen, Gehwegplatten).
	var box := AABB(faces[0], Vector3.ZERO)
	for i in faces.size():
		box = box.expand(faces[i])
	var span := Terrain.range_under(Vector3(box.get_center().x, 0.0, box.get_center().z), box.size.x / 2.0,
		box.size.z / 2.0)
	var band_lo := span.x - CARVE_BAND_SLACK - CARVE_BELOW
	var band_hi := span.y + CARVE_BAND_SLACK + clearance
	for t in faces.size() / 3:
		var a := faces[3 * t]
		var b := faces[3 * t + 1]
		var c := faces[3 * t + 2]
		var lo_y := minf(a.y, minf(b.y, c.y))
		var hi_y := maxf(a.y, maxf(b.y, c.y))
		if lo_y >= band_hi or hi_y <= band_lo:
			continue
		var n := (b - a).cross(c - a)
		var nl := n.length()
		if nl < 1e-9:
			continue
		if absf(n.y) / nl >= CARVE_VERTICAL_NY:
			var i0 := floori(minf(a.x, minf(b.x, c.x)) / cell)
			var i1 := floori(maxf(a.x, maxf(b.x, c.x)) / cell)
			var j0 := floori(minf(a.z, minf(b.z, c.z)) / cell)
			var j1 := floori(maxf(a.z, maxf(b.z, c.z)) / cell)
			for i in range(i0, i1 + 1):
				for j in range(j0, j1 + 1):
					var h := SwarsObjects.tri_height(a, b, c, (float(i) + 0.5) * cell, (float(j) + 0.5) * cell)
					if not is_nan(h):
						_block(cells, grounds, Vector2i(i, j), h, h, clearance, ground)
			# kleine Dreiecke, die keine Zellmitte treffen: ihre Mitte zählt
			var m := (a + b + c) / 3.0
			_block(cells, grounds, Vector2i(floori(m.x / cell), floori(m.z / cell)), m.y, m.y, clearance, ground)
		else:
			# Wand: Grundlinie = die zwei waagerecht am weitesten auseinanderliegenden Ecken
			var p := Vector2(a.x, a.z)
			var q := Vector2(b.x, b.z)
			var best := p.distance_squared_to(q)
			var pc := Vector2(c.x, c.z)
			if p.distance_squared_to(pc) > best:
				q = pc
				best = p.distance_squared_to(pc)
			if Vector2(b.x, b.z).distance_squared_to(pc) > best:
				p = Vector2(b.x, b.z)
				q = pc
			var r := CARVE_WALL_REACH
			var i0 := floori((minf(p.x, q.x) - r) / cell)
			var i1 := floori((maxf(p.x, q.x) + r) / cell)
			var j0 := floori((minf(p.y, q.y) - r) / cell)
			var j1 := floori((maxf(p.y, q.y) + r) / cell)
			for i in range(i0, i1 + 1):
				for j in range(j0, j1 + 1):
					var at := Vector2((float(i) + 0.5) * cell, (float(j) + 0.5) * cell)
					if Geometry2D.get_closest_point_to_segment(at, p, q).distance_to(at) <= r:
						_block(cells, grounds, Vector2i(i, j), lo_y, hi_y, clearance, ground)
	if cells.is_empty():
		return []
	# Läufe je Zeile (z-Index), dann gleiche Läufe übereinander zusammenfassen
	var rows := {}   # j -> Array[int] (i)
	for key: Vector2i in cells:
		if not rows.has(key.y):
			rows[key.y] = []
		(rows[key.y] as Array).append(key.x)
	var js := rows.keys()
	js.sort()
	var rects: Array = []   # [i0, i1, j0, j1, low, high]
	var open := {}          # Vector2i(i0, i1) -> Index in rects (Lauf reicht bis zur vorigen Zeile)
	for j: int in js:
		var xs: Array = rows[j]
		xs.sort()
		var runs: Array = []
		var start: int = xs[0]
		var last: int = xs[0]
		var low: float = (cells[Vector2i(start, j)] as Vector2).x
		var high: float = (cells[Vector2i(start, j)] as Vector2).y
		for k in range(1, xs.size() + 1):
			var i: int = xs[k] if k < xs.size() else last + 2
			if i == last + 1:
				var v: Vector2 = cells[Vector2i(i, j)]
				low = minf(low, v.x)
				high = maxf(high, v.y)
				last = i
				continue
			runs.append([start, last, low, high])
			if k < xs.size():
				start = i
				last = i
				var w: Vector2 = cells[Vector2i(i, j)]
				low = w.x
				high = w.y
		var next_open := {}
		for run: Array in runs:
			var run_key := Vector2i(int(run[0]), int(run[1]))
			if open.has(run_key) and int((rects[open[run_key]] as Array)[3]) == j - 1:
				var rect: Array = rects[open[run_key]]
				rect[3] = j
				rect[4] = minf(float(rect[4]), float(run[2]))
				rect[5] = maxf(float(rect[5]), float(run[3]))
				next_open[run_key] = open[run_key]
			else:
				rects.append([int(run[0]), int(run[1]), j, j, float(run[2]), float(run[3])])
				next_open[run_key] = rects.size() - 1
		open = next_open
	var out: Array = []
	if rects.size() > CARVE_MAX_RECTS:
		# zu zerklüftet: ein Rechteck um alles (schneidet mehr weg, hält das Backen aber billig)
		push_warning("Original-Objekt: %d Aussparungen, zu einer zusammengefasst" % rects.size())
		var i0 := 1 << 30
		var i1 := -(1 << 30)
		var j0 := 1 << 30
		var j1 := -(1 << 30)
		var low := INF
		var high := -INF
		for r: Array in rects:
			i0 = mini(i0, int(r[0]))
			i1 = maxi(i1, int(r[1]))
			j0 = mini(j0, int(r[2]))
			j1 = maxi(j1, int(r[3]))
			low = minf(low, float(r[4]))
			high = maxf(high, float(r[5]))
		rects = [[i0, i1, j0, j1, low, high]]
	for r: Array in rects:
		out.append({"rect": Rect2(float(r[0]) * cell, float(r[2]) * cell, float(int(r[1]) - int(r[0]) + 1) * cell,
			float(int(r[3]) - int(r[2]) + 1) * cell), "low": float(r[4]), "high": float(r[5])})
	return out


static func _block(cells: Dictionary, grounds: Dictionary, key: Vector2i, lo: float, hi: float, clearance: float,
		ground: Callable) -> void:
	var g: float
	if grounds.has(key):
		g = grounds[key]
	else:
		g = float(ground.call((float(key.x) + 0.5) * CARVE_CELL, (float(key.y) + 0.5) * CARVE_CELL))
		grounds[key] = g
	if is_nan(g):
		return
	var band_lo := g - CARVE_BELOW
	var band_hi := g + clearance
	if hi <= band_lo or lo >= band_hi:
		return
	var l := maxf(lo, band_lo)
	var h := minf(hi, band_hi)
	if cells.has(key):
		var v: Vector2 = cells[key]
		cells[key] = Vector2(minf(v.x, l), maxf(v.y, h))
	else:
		cells[key] = Vector2(l, h)


## Je Rechteck ein NavigationObstacle3D unter parent (navigation.sidewalks oder .streets – jede Region backt nur
## ihre eigenen Kinder). Senkrecht von low - 1 bis high + Kopfhöhe: schneidet genau die Navigation, die dort im
## Weg liegt. Gruppe BAKE_TEMP_GROUP: bake() gibt sie nach dem Backen frei (als Objekte im Navigationsserver
## liefen sie sonst jedes Bild mit). Liefert die Zahl der Hindernisse.
static func add_carves(parent: Node3D, rects: Array, tag: String) -> int:
	var n := 0
	var base := ("SwoCarve_" + tag).validate_node_name()
	for r: Dictionary in rects:
		var rect: Rect2 = r["rect"]
		var low := float(r["low"])
		var high := float(r["high"])
		var hx := rect.size.x / 2.0
		var hz := rect.size.y / 2.0
		var centre := rect.get_center()
		var ob := NavigationObstacle3D.new()
		ob.name = "%s_%d" % [base, n]
		ob.affect_navigation_mesh = true
		ob.carve_navigation_mesh = true   # exakt am Rand, ohne Agentenradius (wie die Bürgersteig-Stanzen)
		ob.avoidance_enabled = false
		ob.vertices = PackedVector3Array([
			Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)])
		ob.position = Vector3(centre.x, low - 1.0, centre.y)
		ob.height = high + Config.WALK_UNDER_CLEARANCE + 0.3 - ob.position.y
		ob.add_to_group(CityNavigation.BAKE_TEMP_GROUP)
		parent.add_child(ob)
		n += 1
	return n


## Inselschutz (siehe Kopf): EIN Hindernis über der gedrehten Grundfläche, von bottom + lift bis top + 1.
## xform = Drehung + Lage OHNE Maßstab, size = skalierte Maße. Die Ecken werden hier gedreht – das Hindernis
## selbst bleibt ungedreht (ob Recast die Drehung eines Hindernisses mitnimmt, hängt von der Godot-Version ab).
static func island_carve(parent: Node3D, xform: Transform3D, size: Vector3, lift: float) -> void:
	var height := size.y - lift + 1.0
	if height <= 0.0 or (size.x <= 0.0 and size.z <= 0.0):
		return
	var hx := maxf(size.x, 0.1) / 2.0
	var hz := maxf(size.z, 0.1) / 2.0
	var verts := PackedVector3Array()
	for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var w := xform.basis * Vector3(corner.x, 0.0, corner.y)
		verts.append(Vector3(w.x, 0.0, w.z))
	var ob := NavigationObstacle3D.new()
	ob.name = "SwoIsland"
	ob.affect_navigation_mesh = true
	ob.carve_navigation_mesh = true
	ob.avoidance_enabled = false
	ob.vertices = verts
	ob.position = xform.origin + Vector3(0.0, lift, 0.0)
	ob.height = height
	ob.add_to_group(CityNavigation.BAKE_TEMP_GROUP)
	parent.add_child(ob)


# ==============================================================================
#  ZUGÄNGE
# ==============================================================================

## Zugänge einer Lauffläche (Welt-Dreiecke): [[Bodenpunkt, Deckpunkt], ...]. Randkanten (nur von einem Dreieck
## benutzt, Ecken auf 1 cm gerundet), deren beide Enden höchstens FOOT_TOUCH über/unter Terrain.ground_at liegen;
## nahe Kanten, die in dieselbe Richtung zeigen, bilden EINEN Zugang (mindestens FOOT_MIN_LEN lang). Richtung
## "hinaus" = von der Mitte des Dreiecks zur Kantenmitte, waagerecht. Der Bodenpunkt liegt FOOT_INSET davor, der
## Deckpunkt FOOT_INSET dahinter auf dem Deck, beide FOOT_LIFT darüber.
static func feet(deck_world: PackedVector3Array) -> Array:
	var edges := {}   # Schlüssel -> [Anzahl, a, b, Dreiecksmitte]
	for t in deck_world.size() / 3:
		var tri := [deck_world[3 * t], deck_world[3 * t + 1], deck_world[3 * t + 2]]
		var mid_t: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
		for e in 3:
			var a: Vector3 = tri[e]
			var b: Vector3 = tri[(e + 1) % 3]
			var ka := _key(a)
			var kb := _key(b)
			var key := ka + "|" + kb if ka < kb else kb + "|" + ka
			if edges.has(key):
				var seen: Array = edges[key]
				seen[0] = int(seen[0]) + 1
			else:
				edges[key] = [1, a, b, mid_t]
	# Kandidaten: Randkanten am Boden
	var cand: Array = []   # [a, b, Mitte, hinaus, Länge]
	for key: String in edges:
		var ed: Array = edges[key]
		if int(ed[0]) != 1:
			continue
		var a: Vector3 = ed[1]
		var b: Vector3 = ed[2]
		if absf(a.y - Terrain.ground_at(a.x, a.z)) > FOOT_TOUCH or absf(b.y - Terrain.ground_at(b.x, b.z)) > FOOT_TOUCH:
			continue
		var mid := (a + b) / 2.0
		var out := mid - (ed[3] as Vector3)
		out.y = 0.0
		var length := Vector2(b.x - a.x, b.z - a.z).length()
		if out.length_squared() < 1e-8 or length < 1e-4:
			continue
		cand.append([a, b, mid, out.normalized(), length])
	if cand.is_empty():
		return []
	# Gruppen: nah beieinander UND dieselbe Richtung (Union-Find, Kandidaten sind wenige)
	var parent: Array = []
	for i in cand.size():
		parent.append(i)
	for i in cand.size():
		for j in range(i + 1, cand.size()):
			var ci: Array = cand[i]
			var cj: Array = cand[j]
			if (ci[3] as Vector3).dot(cj[3] as Vector3) < FOOT_SAME_SIDE:
				continue
			if _edge_gap(ci, cj) > FOOT_MERGE:
				continue
			var ri := _root(parent, i)
			var rj := _root(parent, j)
			if ri != rj:
				parent[maxi(ri, rj)] = mini(ri, rj)
	var groups := {}
	for i in cand.size():
		var r := _root(parent, i)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(cand[i])
	var result: Array = []
	var roots := groups.keys()
	roots.sort()
	for r: int in roots:
		var total := 0.0
		var mid_sum := Vector3.ZERO
		var out_sum := Vector3.ZERO
		for c: Array in groups[r]:
			var w := float(c[4])
			total += w
			mid_sum += (c[2] as Vector3) * w
			out_sum += (c[3] as Vector3) * w
		if total < FOOT_MIN_LEN or out_sum.length_squared() < 1e-8:
			continue
		var mid := mid_sum / total
		var out := out_sum.normalized()
		var g := mid + out * FOOT_INSET
		g.y = Terrain.ground_at(g.x, g.z) + FOOT_LIFT
		var d := mid - out * FOOT_INSET
		var dy := deck_height(deck_world, d.x, d.z, mid.y)
		if is_nan(dy):
			# schmales Deck: halb so tief hinein, sonst an der Kante
			d = mid - out * (FOOT_INSET * 0.5)
			dy = deck_height(deck_world, d.x, d.z, mid.y)
			if is_nan(dy):
				d = mid
				dy = mid.y
		d.y = dy + FOOT_LIFT
		result.append([g, d])
	return result


static func _key(v: Vector3) -> String:
	return "%d,%d,%d" % [roundi(v.x * 100.0), roundi(v.y * 100.0), roundi(v.z * 100.0)]


static func _root(parent: Array, i: int) -> int:
	while int(parent[i]) != i:
		parent[i] = parent[int(parent[i])]
		i = int(parent[i])
	return i


## kleinster waagerechter Abstand zwischen den Enden zweier Kanten (grob, reicht für "nah beieinander")
static func _edge_gap(ci: Array, cj: Array) -> float:
	var best := INF
	for p: Vector3 in [ci[0], ci[1], ci[2]]:
		for q: Vector3 in [cj[0], cj[1], cj[2]]:
			best = minf(best, Vector2(p.x - q.x, p.z - q.z).length())
	return best


# ==============================================================================
#  TRÄGER
# ==============================================================================

## Setzt spec["on"] jedes nicht losen Eintrags (Aufbau siehe Kopf) auf die id des Trägers oder "". A steht auf B,
## wenn A.bottom im Band [top_B - SUPPORT_BELOW, top_B + SUPPORT_ABOVE] liegt und mindestens SUPPORT_OVERLAP von
## A's Grundfläche über B liegt; top_B = Deckhöhe von B unter A's Mitte (wenn B ein Deck hat und es dort eines
## gibt), sonst B.top. Der höchste Träger gewinnt. O(n²) über die Objekte der Mission, nur beim Bau.
static func find_supports(placed: Array) -> void:
	for a: Dictionary in placed:
		var spec_a: Dictionary = a["spec"]
		spec_a["on"] = ""
		if bool(a.get("loose", false)):
			continue
		var ra: Rect2 = a["rect"]
		var area_a := ra.get_area()
		var centre: Vector3 = a["centre"]
		var bottom_a := float(a["bottom"])
		var best := -INF
		var best_id := ""
		for b: Dictionary in placed:
			if is_same(b, a) or bool(b.get("loose", false)):
				continue
			var rb: Rect2 = b["rect"]
			if area_a < 0.01:
				# Grundfläche ohne Ausdehnung (Zaun ohne Dicke, gerade gestellt): die Mitte muss darüber liegen
				if not rb.grow(0.05).has_point(Vector2(centre.x, centre.z)):
					continue
			elif ra.intersection(rb).get_area() < SUPPORT_OVERLAP * area_a:
				continue
			var top_b := float(b["top"])
			var deck: PackedVector3Array = b.get("deck_world", PackedVector3Array())
			if not deck.is_empty():
				var d := deck_height(deck, centre.x, centre.z, bottom_a)
				if not is_nan(d):
					top_b = d
			if bottom_a < top_b - SUPPORT_BELOW or bottom_a > top_b + SUPPORT_ABOVE:
				continue
			if top_b > best:
				best = top_b
				best_id = String(b["id"])
		spec_a["on"] = best_id
	# Ringe auflösen (zwei flache Stücke, die sich gegenseitig tragen): das tiefere steht auf dem Boden
	var by_id := {}
	for a: Dictionary in placed:
		by_id[String(a["id"])] = a
	for a: Dictionary in placed:
		var on := String((a["spec"] as Dictionary).get("on", ""))
		if on == "" or not by_id.has(on):
			continue
		var b: Dictionary = by_id[on]
		if String((b["spec"] as Dictionary).get("on", "")) == String(a["id"]):
			var lower: Dictionary = a if float(a["bottom"]) <= float(b["bottom"]) else b
			var lower_spec: Dictionary = lower["spec"]
			lower_spec["on"] = ""
