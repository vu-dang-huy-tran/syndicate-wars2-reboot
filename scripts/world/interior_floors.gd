extends RefCounted
## interior_floors.gd – Bauhelfer für die Etagen begehbarer Gebäude (building_interiors.gd):
##   - NAVIGATION einer Etage: ein kleines NavigationMesh aus Rechtecken (Räume, Durchgänge, Aufzugskabine).
##     Godot verbindet Polygone EINES Meshes nur über exakt gleiche Kanten – bloß überlappende Rechtecke wären
##     lauter Inseln. Deshalb rasten alle Kanten auf ein 0,25-m-Raster und die Vereinigung der Rechtecke wird in
##     Rasterzellen zerlegt: Nachbarzellen teilen sich ihre Eckpunkte und sind damit verbunden.
##   - der AUFZUG: Schacht mit Kabinenboden, Leuchtrahmen, Schiebetüren, Rufknopf und Stockwerksanzeige. Auf jeder
##     Etage dasselbe Modell an derselben Stelle; die Teile, die sich während einer Fahrt ändern (Anzeige, Türen,
##     Kabinenlicht), werden dem Aufrufer zurückgegeben.
##   - ein ERSATZ-INNENRAUM (Boden, halbhohe Wände mit Leuchtkante, Kisten, Terminal, ein Licht) im Format der
##     Baukasten-Schnittstelle, falls interior_kit.gd fehlt oder nichts Brauchbares liefert.
## Alles hier ist zustandslos (static) und kennt weder Entry noch Etagenlisten – building_interiors.gd entscheidet,
## wann und wo gebaut wird. Koordinaten sind LOKAL zur Etage: Ursprung in der Mitte auf Fußbodenhöhe, x/z wie das
## Gebäude. Rechtecke haben immer die Form {"center": Vector2, "half": Vector2} (x/z, halbe Kantenlängen).

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const NAV_Y := 0.25              # Höhe der Etagen-Navigation über dem Fußboden (Raster 0,25 m wie draußen)
const NAV_GRID := 0.25           # Rechteckkanten rasten hierauf: gleiche Koordinaten = verbundene Polygone
const NAV_MIN_CELL := 0.2        # schmalere Rechtecke fallen weg (fast deckungsgleiche Kanten)
const WALL_INSET := Config.WALL_THICKNESS + 0.5  # Abstand der Navigation von Wänden (Agenten-Radius)
const CUTAWAY_WALL_HEIGHT := Config.RAIL_HEIGHT  # Höhe der Innenwände (Schnittkante, von oben sieht man darüber)
## Fensterfront einer geöffneten Etage (window_band): Handlauf und Pfosten sind reine Optik – sie halten weder
## Figuren noch Kugeln auf. Aufgehalten wird nur am Sockel (Config.WINDOW_SILL bzw. Config.PARAPET_SOLID).
const RAIL_BAR := 0.12           # Dicke des Handlaufs unter der Leuchtkante
const EDGE_WIDTH := 0.14         # Breite der Leuchtkante quer zur Front (wie interior_kit.EDGE_WIDTH)
const RAIL_POST := 0.12          # Kantenlänge eines Geländerpfostens

## Aufzug (Breite entlang der Wand, Tiefe in den Raum hinein, alles in Metern)
const LIFT_WIDTH := 2.2
const LIFT_DEPTH := 1.8
const LIFT_HEIGHT := 2.6
const LIFT_OPENING := 1.4        # lichte Türbreite zwischen den festen Frontstücken
const LIFT_DOOR_HEIGHT := 2.3
const LIFT_DOOR_SLIDE := 0.45    # so weit gleitet jede Türhälfte zur Seite
const LIFT_COLOR := Color(1.0, 0.78, 0.4)   # warmes Amber – hebt sich vom Neon der Räume ab, brennt nicht aus
## Leuchtteile des Aufzugs. Wie alle Innenraum-Energien unter die Glow-Schwelle 1,6 gezogen; nur die
## Punkte der Stockwerksanzeige (wenige Zentimeter groß) dürfen darüber bleiben.
const LIFT_FRAME_ENERGY := 1.5
const LIFT_STRIP_ENERGY := 1.4
const LIFT_PLATE_ENERGY := 1.2   # Kabinenboden glimmt, wenn die Kabine da ist – so sieht man die Nische von oben leuchten
const LIFT_DOT_ENERGY := 2.2
const LIFT_LIGHT_ENERGY := 2.2
const LIFT_LIGHT_RANGE := 4.0
const BUTTON_COLOR := Color(0.35, 1.0, 0.55)
const DOT_PITCH := 0.26          # Abstand der Punkte der Stockwerksanzeige (8 Punkte = 2,1 m, passt in die Breite)
const DOT_ROW_WIDTH := 2.1       # breiter wird die Anzeige nie – mehr Etagen rücken enger zusammen


# ==============================================================================
#  RECHTECKE
# ==============================================================================

## Rechteck in lokalen x/z-Koordinaten – das Format von rooms/links/walls/lift der Baukasten-Schnittstelle.
static func rect(center: Vector2, half: Vector2) -> Dictionary:
	return {"center": center, "half": half}


## Rechteck in Wandkoordinaten: u läuft entlang der Wand mit Normale normal (Richtung normal × UP),
## v in Richtung der Normalen (positiv = zur Wand hin). Erspart Fallunterscheidungen nach x- und z-Wänden.
static func rect_along(normal: Vector3, u_center: float, u_half: float, v_center: float, v_half: float) -> Dictionary:
	var tangent := normal.cross(Vector3.UP)
	var p := tangent * u_center + normal * v_center
	var extent := MeshFactory.wall_box(u_half, 0.0, v_half, normal)
	return rect(Vector2(p.x, p.z), Vector2(extent.x, extent.z))


## Nur gültige Rechtecke aus einer Liste des Baukastens – alles andere wird stillschweigend übergangen,
## der Baukasten darf den Innenraum nicht zum Absturz bringen.
static func valid_rects(list: Variant) -> Array:
	var result: Array = []
	if not list is Array:
		return result
	for item in list:
		if not item is Dictionary:
			continue
		var center: Variant = item.get("center")
		var half: Variant = item.get("half")
		if center is Vector2 and half is Vector2 and half.x > 0.05 and half.y > 0.05:
			result.append(rect(center, half))
	return result


static func _wall_face(size: Vector3, normal: Vector3) -> float:
	return MeshFactory.facade_half_extent(size, normal) - Config.WALL_THICKNESS


# ==============================================================================
#  AUFZUG: LAGE
# ==============================================================================

## Mitte der Aufzugskabine (lokal, y = 0) für einen Aufzug an der Wand mit Normale normal, offset entlang der Wand.
static func lift_center(size: Vector3, normal: Vector3, offset: float) -> Vector3:
	var tangent := normal.cross(Vector3.UP)
	return normal * (_wall_face(size, normal) - LIFT_DEPTH / 2.0) + tangent * offset


## Punkt vor der Kabinentür (lokal) – dorthin schickt man eine Figur, die den Aufzug nehmen soll.
static func lift_spot(size: Vector3, normal: Vector3, offset: float) -> Vector3:
	var tangent := normal.cross(Vector3.UP)
	return normal * (_wall_face(size, normal) - LIFT_DEPTH - 0.9) + tangent * offset


## Schachtfläche (lokal), die der Baukasten frei halten muss.
static func lift_rect(size: Vector3, normal: Vector3, offset: float) -> Dictionary:
	return rect_along(normal, offset, LIFT_WIDTH / 2.0, _wall_face(size, normal) - LIFT_DEPTH / 2.0, LIFT_DEPTH / 2.0)


## Begehbare Rechtecke des Aufzugs: der Kabinenboden und ein Streifen vor der Tür, der 1,6 m in den Raum
## hineinreicht – so hängt die Kabine auch dann an der Navigation, wenn der Baukasten den Schacht wie eine
## Wand mit Abstand behandelt.
## BEIDE sind seitlich um den AGENTENRADIUS eingerückt, wie jede andere Fläche der Innennavigation
## (building_interiors.NAV_INSET). Vorher lag der Türstreifen genau in der lichten Türbreite: Der geglättete
## Weg lief dann an seiner Kante entlang, die 0,4 m dicke Figur steckte im Türpfosten fest und blieb dort
## stehen – gemessen auf einem Dach, wo die Kabine im Aufzugshaus richtige Seitenwände hat: 0,6 m gelaufen
## statt 4,1 m, und die halbe Dachfläche war damit unerreichbar. In der Tiefe bleibt es beim alten Maß; dort
## steht die Figur höchstens an der Rückwand der Kabine an, und der Streifen muss den Kabinenboden berühren.
static func lift_nav_rects(size: Vector3, normal: Vector3, offset: float) -> Array:
	var face := _wall_face(size, normal)
	return [
		rect_along(normal, offset, LIFT_WIDTH / 2.0 - Config.AGENT_RADIUS, face - LIFT_DEPTH / 2.0, LIFT_DEPTH / 2.0 - 0.1),
		rect_along(normal, offset, LIFT_OPENING / 2.0 - Config.AGENT_RADIUS, face - LIFT_DEPTH - 0.6, 1.0),
	]


# ==============================================================================
#  NAVIGATION
# ==============================================================================

## NavigationMesh einer Etage aus Rechtecken (lokal, Polygone auf NAV_Y). Siehe Kopfkommentar: Vereinigung der
## Rechtecke, in Rasterzellen zerlegt, jede Zelle ein Polygon im Uhrzeigersinn von oben (wie city_navigation).
## Zellen bleiben bewusst ungeschmolzen: Ein langes Polygon neben zwei kurzen teilte sich mit ihnen keine Kante
## mehr (T-Stoß) – Godot verbände sie nicht. Bei rund 100 Zellen je Etage ist das ohne Bedeutung.
static func build_navigation(rects: Array) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = NAV_GRID
	mesh.cell_height = NAV_GRID
	var boxes: Array = []      # [x0, x1, z0, z1] je Rechteck, auf das Raster gelegt
	var xs: Array[float] = []
	var zs: Array[float] = []
	for r: Dictionary in rects:
		var c: Vector2 = r["center"]
		var h: Vector2 = r["half"]
		var x0 := snappedf(c.x - h.x, NAV_GRID)
		var x1 := snappedf(c.x + h.x, NAV_GRID)
		var z0 := snappedf(c.y - h.y, NAV_GRID)
		var z1 := snappedf(c.y + h.y, NAV_GRID)
		if x1 - x0 < NAV_MIN_CELL or z1 - z0 < NAV_MIN_CELL:
			continue
		boxes.append([x0, x1, z0, z1])
		xs.append(x0)
		xs.append(x1)
		zs.append(z0)
		zs.append(z1)
	xs = _unique_sorted(xs)
	zs = _unique_sorted(zs)
	var vertices := PackedVector3Array()
	var index := {}   # Vector2i (Rasterpunkt) -> Vertex-Index: Nachbarzellen teilen sich ihre Eckpunkte
	var polygons: Array[PackedInt32Array] = []
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if not _covered(boxes, (xs[i] + xs[i + 1]) / 2.0, (zs[j] + zs[j + 1]) / 2.0):
				continue
			var polygon := PackedInt32Array()
			for corner: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				if not index.has(corner):
					index[corner] = vertices.size()
					vertices.append(Vector3(xs[corner.x], NAV_Y, zs[corner.y]))
				polygon.append(int(index[corner]))
			polygons.append(polygon)
	mesh.vertices = vertices
	for polygon in polygons:
		mesh.add_polygon(polygon)
	return mesh


static func _unique_sorted(values: Array[float]) -> Array[float]:
	values.sort()
	var result: Array[float] = []
	for v in values:
		if result.is_empty() or v - result[result.size() - 1] > 0.001:
			result.append(v)
	return result


static func _covered(boxes: Array, x: float, z: float) -> bool:
	for b: Array in boxes:
		if x > b[0] and x < b[1] and z > b[2] and z < b[3]:
			return true
	return false


# ==============================================================================
#  WÄNDE
# ==============================================================================

## Wandstücke einer Etage (Ursprung = Etagenmitte, base_y = Unterkante der Wände): vier Seiten, die Türseite
## zweigeteilt; door_normal = Vector3.ZERO schließt alle Seiten.
## sill > 0 macht daraus ein FENSTERBAND: Das Stück ist dann nur noch so hoch wie die Fensterbank, darüber ist
## Luft. So kommt der Schuss aus dem Obergeschoss auf die Straße und der von unten wieder herein – mit einer
## Wand über die volle Etagenhöhe schlug beides nach zwei Metern in der eigenen Fassade ein (gemessen).
## Die Optik dazu (Sockel, Pfosten, Handlauf) baut window_band aus derselben Liste – eine Wahrheit für beides.
## Jedes Stück: {"size", "position", "height", "normal", "length"}; position ist die Mitte des Quaders.
static func wall_segments(size: Vector3, door_normal: Vector3, door_offset: float, height: float, base_y: float,
		sill := 0.0) -> Array:
	var doors: Array = []
	if door_normal != Vector3.ZERO:
		doors.append({"normal": door_normal, "offset": door_offset})
	return wall_segments_doors(size, doors, height, base_y, sill)


## Wie wall_segments, aber mit beliebig vielen Türen ({"normal": Vector3, "offset": float}): große Häuser haben
## an jeder Front einen Eingang (jedes Haus, building_builder.MULTI_DOOR_FROM), und jede braucht ihre Lücke in der Wand.
## gap_width: lichte Breite der Türlücke. Die KOLLISION nimmt mehr als die sichtbare Tür (building_interiors:
## DOOR_WIDTH + COLLISION_DOOR_EXTRA): Gemessen blieben Figuren in der Laibung hängen, sobald sie ein paar
## Zentimeter neben der Mitte durchgingen – 0,4 m Figurenradius in einer 2,0-m-Lücke verzeiht keinen Versatz,
## und die Pfosten sind unsichtbar (die Tür selbst baut der Baukasten).
static func wall_segments_doors(size: Vector3, doors: Array, height: float, base_y: float, sill := 0.0,
		gap_width := Config.DOOR_WIDTH) -> Array:
	var wall_height: float = sill if sill > 0.0 else height
	var segments := []
	for normal: Vector3 in SIDES:
		var tangent := normal.cross(Vector3.UP)
		var half_side := MeshFactory.side_half_length(size, normal)
		var center := normal * (MeshFactory.facade_half_extent(size, normal) - Config.WALL_THICKNESS / 2.0) \
			+ Vector3(0.0, base_y + wall_height / 2.0, 0.0)
		var gaps: Array[float] = []
		for door: Dictionary in doors:
			if door["normal"] == normal:
				gaps.append(float(door["offset"]))
		for r: Array in gap_ranges(half_side, gaps, gap_width):
			var length: float = r[1] - r[0]
			if length < 0.05:
				continue
			segments.append({
				"size": MeshFactory.wall_box(length, wall_height, Config.WALL_THICKNESS, normal),
				"position": center + tangent * ((r[0] + r[1]) / 2.0),
				"height": wall_height,
				"normal": normal,
				"length": length,
			})
	return segments


## Wandabschnitte [von, bis] einer Seite (halbe Länge half_side) mit einer Türlücke (Config.DOOR_WIDTH) je offset.
static func gap_ranges(half_side: float, offsets: Array[float], gap_width := Config.DOOR_WIDTH) -> Array:
	var sorted := offsets.duplicate()
	sorted.sort()
	var ranges := []
	var from := -half_side
	for offset: float in sorted:
		var lo := offset - gap_width / 2.0
		if lo > from:
			ranges.append([from, lo])
		from = maxf(from, offset + gap_width / 2.0)
	if from < half_side:
		ranges.append([from, half_side])
	return ranges


## Eine FENSTERFRONT statt einer geschlossenen Außenwand: unten der massive Sockel (sill – Fensterbank einer
## Etage oder Brüstung eines Dachs), darüber Pfosten und ein Handlauf mit derselben Leuchtkante auf Sichthöhe
## (top), die eine volle Wand oben hätte. Von oben bleibt der Grundriss also dieselbe leuchtende Linie, man
## sieht jetzt aber darunter hindurch – und schießt hindurch.
## NUR DER SOCKEL BEKOMMT KOLLISION, und die baut der Aufrufer aus wall_segments(..., sill). Pfosten und
## Handlauf sind reine Optik: Stünden sie im Weg, wäre die Fensterfront wieder eine Wand.
##   parent: Etagenknoten (lokale Koordinaten, y = 0 ist der Fußboden)
##   center: Mitte des Wandstücks auf Fußbodenhöhe (Position aus wall_segments, ohne die halbe Sockelhöhe)
static func window_band(parent: Node3D, wall_mat: Material, edge_mat: Material, normal: Vector3, center: Vector3,
		length: float, thickness: float, sill: float, top: float) -> void:
	var tangent := normal.cross(Vector3.UP)
	parent.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, sill, thickness, normal)),
		wall_mat, center + Vector3(0.0, sill / 2.0, 0.0)))
	var rail_bottom := top - RAIL_BAR
	var bar_size := MeshFactory.wall_box(length, RAIL_BAR, thickness, normal)
	parent.add_child(MeshFactory.instance(MeshFactory.box(bar_size), wall_mat,
		center + Vector3(0.0, rail_bottom + RAIL_BAR / 2.0, 0.0), false))
	# Kantenleiste QUER zur Front nur EDGE_WIDTH breit (siehe interior_kit.EDGE_WIDTH): Auf der vollen
	# Wanddicke war sie aus der Spielkamera ein breites Leuchtband um die ganze Etage. Sie sitzt an der
	# RAUMSEITE, damit sich zwei Leisten über Eck zu einem sauberen rechten Winkel treffen statt sich nur
	# zu kreuzen und außen eine Kerbe zu lassen (dieselbe Regel wie in interior_kit.wall_piece).
	# An beiden Enden um (Dicke - EDGE_WIDTH) gekürzt: An einer Gebäudeecke überlappen sich zwei Fronten
	# über die volle Dicke, und mit voller Länge schoss jede Leiste über die andere hinaus (Gehrung).
	var mitre := maxf(thickness - EDGE_WIDTH, 0.0)
	var edge_size := Vector3(bar_size.x + 0.02, 0.05, bar_size.z + 0.02)
	if bar_size.x < bar_size.z:
		edge_size.x = minf(bar_size.x, EDGE_WIDTH)
		edge_size.z = maxf(edge_size.z - 2.0 * mitre, 0.06)
	else:
		edge_size.z = minf(bar_size.z, EDGE_WIDTH)
		edge_size.x = maxf(edge_size.x - 2.0 * mitre, 0.06)
	parent.add_child(MeshFactory.instance(MeshFactory.box(edge_size), edge_mat,
		center - normal * mitre / 2.0 + Vector3(0.0, top + 0.025, 0.0), false))
	# Pfosten zwischen Sockel und Handlauf: Sie tragen ihn und machen aus der Lücke ein Fenster statt eines Lochs.
	var fields := maxi(1, int(round(length / Config.RAIL_POST_SPACING)))
	var post_size := MeshFactory.wall_box(RAIL_POST, rail_bottom - sill, thickness, normal)
	for i in range(1, fields):
		var along := -length / 2.0 + length * float(i) / float(fields)
		parent.add_child(MeshFactory.instance(MeshFactory.box(post_size), wall_mat,
			center + tangent * along + Vector3(0.0, (sill + rail_bottom) / 2.0, 0.0), false))


# ==============================================================================
#  AUFZUG: MODELL
# ==============================================================================

## Aufzug an der Wand mit Normale normal (offset entlang der Wand), lokal zur Etage. Kein Deckel auf dem Schacht –
## die Kamera schaut von oben, und sie soll in die Kabine hineinsehen. Nichts hier wirft Schatten.
## Liefert die Teile, die sich während einer Fahrt ändern: {"node", "display": [Punkte der Anzeige], "dot_on",
## "dot_off", "doors": [links, rechts], "doors_open", "doors_closed", "light", "strip", "strip_on", "strip_off"}.
## floor_count = Zahl der Punkte der Anzeige, level = der leuchtende Punkt.
static func build_lift(materials: MaterialLibrary, size: Vector3, normal: Vector3, offset: float, floor_count: int, level: int) -> Dictionary:
	var node := Node3D.new()
	node.name = "Lift"
	var tangent := normal.cross(Vector3.UP)
	var face := _wall_face(size, normal)
	var front := face - LIFT_DEPTH
	var along := tangent * offset
	# Der Schacht war der einzige Körper der Etage ohne Innenraum-Material und mit Metallic 0,6-0,8: ein
	# 2,6 m hoher schwarzer Block neben 1,1-m-Wänden, bei nahem Zoom sieben Prozent des Bildes. Jetzt
	# dasselbe Material wie die dunklen Möbel, weniger metallisch – er liest sich als Teil des Raums.
	var shell := materials.interior(Color(0.27, 0.28, 0.33), 0.6, 0.2)
	var steel := materials.interior(Color(0.50, 0.52, 0.58), 0.35, 0.45)
	var door_mat := materials.interior(Color(0.33, 0.35, 0.40), 0.45, 0.3)
	var glow := materials.emissive(LIFT_COLOR, LIFT_FRAME_ENERGY)
	var post := (LIFT_WIDTH - LIFT_OPENING) / 2.0
	var mid := Vector3(0.0, LIFT_HEIGHT / 2.0, 0.0)

	# Schacht: Rückwand, zwei Seitenwände, feste Frontstücke neben der Tür, Sturz darüber, Kopfplatte für die Anzeige
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_WIDTH, LIFT_HEIGHT, 0.1, normal)), shell,
		normal * (face - 0.05) + along + mid, false))
	for s: float in [-1.0, 1.0]:
		node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.12, LIFT_HEIGHT, LIFT_DEPTH, normal)), shell,
			normal * (face - LIFT_DEPTH / 2.0) + tangent * (offset + s * (LIFT_WIDTH / 2.0 - 0.06)) + mid, false))
		node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(post, LIFT_HEIGHT, 0.1, normal)), shell,
			normal * (front + 0.05) + tangent * (offset + s * (LIFT_OPENING / 2.0 + post / 2.0)) + mid, false))
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_OPENING, LIFT_HEIGHT - LIFT_DOOR_HEIGHT, 0.1, normal)), shell,
		normal * (front + 0.05) + along + Vector3(0.0, (LIFT_HEIGHT + LIFT_DOOR_HEIGHT) / 2.0, 0.0), false))
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_WIDTH, 0.3, 0.08, normal)), shell,
		normal * (front + 0.04) + along + Vector3(0.0, LIFT_HEIGHT + 0.15, 0.0), false))

	# Kabine: Bodenplatte, Lichtleiste an der Rückwand und ein kleines Licht – leuchtet nur, wenn die Kabine hier steht
	var plate_on := materials.emissive(LIFT_COLOR, LIFT_PLATE_ENERGY)
	var plate := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_WIDTH - 0.24, 0.05, LIFT_DEPTH - 0.1, normal)), plate_on,
		normal * (face - LIFT_DEPTH / 2.0) + along + Vector3(0.0, 0.025, 0.0), false)
	node.add_child(plate)
	var strip_on := materials.emissive(LIFT_COLOR, LIFT_STRIP_ENERGY)
	var strip_off := materials.make(Color(0.12, 0.1, 0.08), 0.7, 0.1)
	var strip := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_WIDTH - 0.5, 0.08, 0.06, normal)), strip_on,
		normal * (face - 0.13) + along + Vector3(0.0, LIFT_DOOR_HEIGHT + 0.05, 0.0), false)
	node.add_child(strip)
	var light := MeshFactory.omni_light(LIFT_COLOR, LIFT_LIGHT_ENERGY, LIFT_LIGHT_RANGE,
		normal * (face - LIFT_DEPTH / 2.0) + along + Vector3(0.0, 2.0, 0.0))
	node.add_child(light)

	# Leuchtrahmen um die Tür
	for s: float in [-1.0, 1.0]:
		node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.08, LIFT_DOOR_HEIGHT, 0.08, normal)), glow,
			normal * (front - 0.02) + tangent * (offset + s * (LIFT_OPENING / 2.0 + 0.04)) + Vector3(0.0, LIFT_DOOR_HEIGHT / 2.0, 0.0), false))
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_OPENING + 0.16, 0.08, 0.08, normal)), glow,
		normal * (front - 0.02) + along + Vector3(0.0, LIFT_DOOR_HEIGHT + 0.04, 0.0), false))

	# Schiebetüren: geschlossen treffen sie sich in der Mitte, offen sind sie hinter die Frontstücke geschoben
	var doors: Array[MeshInstance3D] = []
	var doors_open: Array[Vector3] = []
	var doors_closed: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		var closed := normal * (front + 0.12) + tangent * (offset + s * LIFT_OPENING / 4.0) + Vector3(0.0, LIFT_DOOR_HEIGHT / 2.0, 0.0)
		var door := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(LIFT_OPENING / 2.0, LIFT_DOOR_HEIGHT, 0.05, normal)),
			door_mat, closed, false)
		node.add_child(door)
		doors.append(door)
		doors_closed.append(closed)
		doors_open.append(closed + tangent * (s * LIFT_DOOR_SLIDE))

	# Rufknopf an der Außenwand neben dem Schacht, auf der Seite mit mehr Platz (zur Raummitte hin)
	var button_side := -1.0 if offset > 0.0 else 1.0
	var button_at := normal * (face - 0.03) + tangent * (offset + button_side * (LIFT_WIDTH / 2.0 + 0.3)) + Vector3(0.0, 1.0, 0.0)
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.22, 0.32, 0.04, normal)), shell, button_at, false))
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.1, 0.1, 0.04, normal)),
		materials.emissive(BUTTON_COLOR, LIFT_FRAME_ENERGY), button_at - normal * 0.03, false))

	# Stockwerksanzeige auf der Kopfplatte: ein Punkt je wählbarer Etage, der aktuelle leuchtet
	var dot_on := materials.emissive(LIFT_COLOR, LIFT_DOT_ENERGY)
	var dot_off := materials.make(Color(0.18, 0.15, 0.1), 0.6, 0.3)
	var display: Array[MeshInstance3D] = []
	# Große Türme (bis 23 Punkte): Abstand und Punkt schrumpfen, bis die Reihe in DOT_ROW_WIDTH passt – eine
	# Leuchtleiste, auf der der eine helle Punkt wandert
	var pitch := minf(DOT_PITCH, DOT_ROW_WIDTH / float(maxi(floor_count, 1)))
	var dot_size := minf(0.18, pitch - 0.03)
	for i in floor_count:
		var u := offset + (float(i) - float(floor_count - 1) / 2.0) * pitch
		var dot := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(dot_size, 0.18, 0.06, normal)), dot_on if i == level else dot_off,
			normal * (front - 0.01) + tangent * u + Vector3(0.0, LIFT_HEIGHT + 0.15, 0.0), false)
		node.add_child(dot)
		display.append(dot)
	return {"node": node, "display": display, "dot_on": dot_on, "dot_off": dot_off, "doors": doors,
		"doors_open": doors_open, "doors_closed": doors_closed, "light": light, "strip": strip,
		"strip_on": strip_on, "strip_off": strip_off, "plate": plate, "plate_on": plate_on, "plate_off": steel}


## Stockwerksanzeige: Punkt index leuchtet, alle anderen sind dunkel.
static func set_display(parts: Dictionary, index: int) -> void:
	var dots: Array = parts["display"]
	for i in dots.size():
		var dot: MeshInstance3D = dots[i]
		if is_instance_valid(dot):
			dot.material_override = parts["dot_on"] if i == index else parts["dot_off"]


## Kabine da (Türen offen, Nische leuchtet) oder unterwegs (Türen zu, Nische dunkel). animate: Türen gleiten.
static func set_cabin(parts: Dictionary, present: bool, animate: bool) -> void:
	var light: OmniLight3D = parts["light"]
	var strip: MeshInstance3D = parts["strip"]
	var node: Node3D = parts["node"]
	if not is_instance_valid(light) or not is_instance_valid(strip) or not is_instance_valid(node):
		return
	light.visible = present
	strip.material_override = parts["strip_on"] if present else parts["strip_off"]
	var plate: MeshInstance3D = parts["plate"]
	if is_instance_valid(plate):
		plate.material_override = parts["plate_on"] if present else parts["plate_off"]
	var doors: Array = parts["doors"]
	var targets: Array = parts["doors_open"] if present else parts["doors_closed"]
	var old: Tween = parts.get("door_tween")
	if old != null and old.is_valid():
		old.kill()
	if not animate:
		for i in doors.size():
			doors[i].position = targets[i]
		return
	var tween := node.create_tween().set_parallel()  # am Knoten gebunden: stirbt mit ihm (Einsturz)
	for i in doors.size():
		tween.tween_property(doors[i], "position", targets[i], 0.35).set_trans(Tween.TRANS_SINE)
	parts["door_tween"] = tween


# ==============================================================================
#  ERSATZ-INNENRAUM
# ==============================================================================

## Nutzung einer Etage für den Baukasten: Läden unten Laden oder Bar, darüber Büros und Wohnungen; Wohnhäuser
## Wohnungen mit gelegentlich Büro, Lager oder Labor; Zentralen einer Fraktion Büros und Labore.
static func use_key(public: bool, faction: String, level: int, rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	if faction != "":
		return "lab" if roll < 0.35 else "office"
	if level == 0:
		if public:
			return "bar" if roll < 0.3 else "shop"
		return "flat" if roll < 0.55 else ("office" if roll < 0.8 else "storage")
	if public:
		return "office" if roll < 0.5 else ("flat" if roll < 0.85 else "lab")
	return "flat" if roll < 0.6 else ("office" if roll < 0.8 else ("storage" if roll < 0.92 else "lab"))


## Ersatz-Innenraum im Format der Baukasten-Schnittstelle: Boden, halbhohe Wände mit Leuchtkante (Erdgeschoss mit
## Türlücke, Obergeschosse geschlossen), Kisten an den Wänden, Terminal, ein Licht. Der Aufzugsschacht bleibt frei.
static func build_fallback(materials: MaterialLibrary, size: Vector3, level: int, door_normal: Vector3, door_offset: float,
		lift: Dictionary, lift_normal: Vector3, lift_offset: float, rng: RandomNumberGenerator) -> Dictionary:
	var neon: Color = Config.NEON_COLORS[rng.randi() % Config.NEON_COLORS.size()]
	var node := Node3D.new()
	node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(size.x - 0.1, 0.04, size.z - 0.1)),
		materials.make(Color(0.14, 0.13, 0.17), 0.3, 0.2), Vector3(0.0, 0.02, 0.0)))

	var wall_mat := materials.make(Color(0.22, 0.22, 0.27), 0.8, 0.0)
	var edge_mat := materials.emissive(neon, 2.5)
	# Erdgeschoss: geschlossene Wände mit Türlücke, wie am Rohbau. Obergeschosse: FENSTERBAND (window_band) –
	# Sockel, Pfosten, Handlauf. Erst dadurch geht der Schuss von hier oben auf die Straße hinaus und der von
	# unten wieder herein; building_interiors baut die passende Kollision aus derselben Wandliste.
	var door_side := door_normal if level == 0 else Vector3.ZERO
	if level == 0:
		for segment: Dictionary in wall_segments(size, door_side, door_offset, CUTAWAY_WALL_HEIGHT, 0.0):
			var seg_size: Vector3 = segment["size"]
			var seg_pos: Vector3 = segment["position"]
			node.add_child(MeshFactory.instance(MeshFactory.box(seg_size), wall_mat, seg_pos))
			node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(seg_size.x + 0.02, 0.05, seg_size.z + 0.02)), edge_mat,
				seg_pos + Vector3(0.0, CUTAWAY_WALL_HEIGHT / 2.0 + 0.02, 0.0), false))
	else:
		for segment: Dictionary in wall_segments(size, Vector3.ZERO, 0.0, CUTAWAY_WALL_HEIGHT, 0.0, Config.WINDOW_SILL):
			window_band(node, wall_mat, edge_mat, segment["normal"],
				segment["position"] - Vector3(0.0, Config.WINDOW_SILL / 2.0, 0.0),
				segment["length"], Config.WALL_THICKNESS, Config.WINDOW_SILL, CUTAWAY_WALL_HEIGHT)

	# Kisten und Regale an den Wänden – die Türseite und der Aufzugsschacht bleiben frei
	var furniture_mat := materials.make(Color(0.3, 0.26, 0.22), 0.7, 0.1)
	for normal: Vector3 in SIDES:
		if normal == door_side:
			continue
		var tangent := normal.cross(Vector3.UP)
		var half_side := MeshFactory.side_half_length(size, normal) - Config.WALL_THICKNESS - 0.6
		var wall_dist := MeshFactory.facade_half_extent(size, normal) - Config.WALL_THICKNESS - 0.4
		for i in rng.randi_range(0, 2):
			var along := rng.randf_range(-half_side, half_side) if half_side > 0.0 else 0.0
			var height := rng.randf_range(0.6, 1.4)
			var width := rng.randf_range(0.8, 1.8)
			var at := normal * wall_dist + tangent * along
			if not lift.is_empty() and _near_rect(lift, Vector2(at.x, at.z), width / 2.0 + 0.4):
				continue  # hier steht der Aufzug
			node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width, height, 0.6, normal)),
				furniture_mat if rng.randf() < 0.5 else materials.metal, at + Vector3(0.0, height / 2.0 + 0.04, 0.0), false))

	# Terminal mit leuchtendem Bildschirm in der Raummitte
	node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.9, 0.9, 0.5)), materials.metal, Vector3(0.0, 0.45, 0.0), false))
	node.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.7, 0.4, 0.05)), materials.emissive(neon.lerp(Color.WHITE, 0.4), 3.0),
		Vector3(0.0, 1.05, 0.0), false))
	node.add_child(MeshFactory.omni_light(neon.lerp(Color(1.0, 0.9, 0.8), 0.5), 2.0, maxf(size.x, size.z), Vector3(0.0, 2.5, 0.0)))
	return {"node": node, "rooms": fallback_rooms(size, lift, lift_normal, lift_offset), "links": [], "walls": [], "lights": 1}


## Liegt der Punkt bis auf margin im Rechteck?
static func _near_rect(r: Dictionary, p: Vector2, margin: float) -> bool:
	var c: Vector2 = r["center"]
	var h: Vector2 = r["half"]
	return absf(p.x - c.x) < h.x + margin and absf(p.y - c.y) < h.y + margin


## Begehbare Rechtecke des Ersatz-Innenraums: die ganze Etage mit Wandabstand – ohne den Streifen des
## Aufzugsschachts an seiner Wand (links und rechts davon bleibt es begehbar, die Kabine hängt sich mit
## lift_nav_rects an).
static func fallback_rooms(size: Vector3, lift: Dictionary, lift_normal: Vector3, lift_offset: float) -> Array:
	var hx := size.x / 2.0 - WALL_INSET
	var hz := size.z / 2.0 - WALL_INSET
	if hx <= 0.3 or hz <= 0.3:
		return []
	if lift.is_empty():
		return [rect(Vector2.ZERO, Vector2(hx, hz))]
	var a := MeshFactory.side_half_length(size, lift_normal) - WALL_INSET    # halbe Länge entlang der Aufzugswand
	var b := MeshFactory.facade_half_extent(size, lift_normal) - WALL_INSET  # halbe Tiefe (positiv = zur Aufzugswand)
	var v_s := b + 0.1 - LIFT_DEPTH                                          # ab hier beginnt der Schachtstreifen
	var rooms: Array = []
	if v_s + b > 0.5:
		rooms.append(rect_along(lift_normal, 0.0, a, (v_s - b) / 2.0, (v_s + b) / 2.0))
	var u_l := lift_offset - LIFT_WIDTH / 2.0 - 0.4
	var u_r := lift_offset + LIFT_WIDTH / 2.0 + 0.4
	if u_l + a > 0.5 and b - v_s > 0.3:
		rooms.append(rect_along(lift_normal, (u_l - a) / 2.0, (u_l + a) / 2.0, (v_s + b) / 2.0, (b - v_s) / 2.0))
	if a - u_r > 0.5 and b - v_s > 0.3:
		rooms.append(rect_along(lift_normal, (u_r + a) / 2.0, (a - u_r) / 2.0, (v_s + b) / 2.0, (b - v_s) / 2.0))
	return rooms
