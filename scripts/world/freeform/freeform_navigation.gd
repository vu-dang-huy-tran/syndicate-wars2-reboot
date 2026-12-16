extends "res://scripts/world/city_navigation.gd"
## freeform_navigation.gd – Navigation der FREIEN Karte (city.base == "freeform", Meilenstein 1a).
##
## GRUNDSATZ: dieselben Regionen, Layer, derselbe 1,0-m-Kantenabstand und das EINE Backen beim Laden wie im Rasterspiel.
## Anders sind nur die QUELLEN – deshalb überschreibt diese Klasse ausschließlich die vier Haken der Basisklasse
## (_bake_sidewalk_region, _bake_street_region, _probe_region, _configure_baked). bake() mit Decks, Aussparungen und
## Protokoll bleibt in city_navigation.gd, die Brücken- und Deck-Navigation läuft auf beiden Kartenarten gleich.
##
##   SidewalkNavigation (WALKWAY): Pflasterkacheln, Häuser samt Aussparungen, Clutter, Objekte (geparst wie bisher)
##                                 PLUS jedes Dreieck des freien Bodens (weder Asphalt noch Pflaster).
##   StreetNavigation (ROAD):      nur Asphaltdreiecke aus RoadGeometry (Bänder, Kreuzungen, Wendehämmer), um STREET_SKIRT
##                                 unter das Pflaster verbreitert. Der Boden-Kollider unter streets wird NICHT geparst.
##   CrosswalkNavigation:          gedrehte Vierecke (add_crosswalk_quad), 1,0 m tief in den Gehweg hinein.
##
## WARUM FREIER BODEN = WALKWAY: Es gibt kein freies Layer-Bit mehr (Objekt-Bits 3..31). Missions- und Fraktionsfiguren
## laufen mit W|I – wäre der Boden nur ROAD, erstarrten sie neben dem Pflaster. So stehen, patrouillieren und jagen sie
## überall abseits der Fahrbahn, jede Haustür ist erreichbar, und W-Figuren queren Fahrbahnen trotzdem NUR am Zebrastreifen.
## Passanten bleiben trotzdem auf dem Pflaster: ihre Ziele (random_point/_near) ziehen nur gepflasterte Punkte.

const NavCheck = preload("res://scripts/world/freeform/nav_check.gd")
## Spielfeld (CityModel.field) ohne harte Bindung an city_model.gd
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")

## Andere Pakete der freien Karte – LAZY geladen: Auf der Rasterkarte wird nichts davon angefasst, und diese Datei
## parst auch, solange die Nachbarpakete noch entstehen.
const GROUND_INDEX_PATH := "res://scripts/world/freeform/ground_index.gd"

## Recast-Vorgabe 1,3 m macht aus gebogenen Bordsteinen Sehnen – die Gehwegkante liegt dann bis 1,3 m daneben, und die
## Zebrastreifen-Enden (0,5 m Luft bis zur Gehwegkante) hingen in der Luft. 0,5 m hält die Kante auf Rasterbreite.
const EDGE_MAX_ERROR := 0.5
## Asphaltquelle um den Agentenradius breiter: Recast erodiert die Lauffläche um 0,5 m vom Rand der Quelle – mit der
## Schürze endet die Fahrbahn-Navigation genau am Bordstein, wie im Raster (dort stanzt ein Hindernis ohne Radius).
## Ohne sie lägen Fahrbahn- und Gehwegkante 1,0 m auseinander, genau auf der Grenze des Kantenabstands.
const STREET_SKIRT := 0.5
const RIBBON_STEP := 4.0         # längster Abschnitt eines Asphaltbands (folgt so auch dem Gelände)
const PAVED_RETRIES := 8         # so oft wird ein Passantenziel neu gezogen, das auf freiem Boden landet
const NEAR_CELL := 33.0          # Eimer der Stichproben für random_point_near (Meter)
const LOCATE_CELL := 16.0        # Raster, mit dem Punkte ihren Gehweg-Polygonen zugeordnet werden
const LOCATE_REACH := 1.5        # so weit darf ein Punkt neben dem Netz liegen (Türpunkt vor der Wand, Rasterfehler)
const CROSSWALK_END_PUSH := 0.5  # Zebrastreifen-Enden so weit nach außen schieben: sicher im Gehweg-Polygon
const ISLAND_MIN_AREA := 30.0    # kleinere abgeschnittene Flächen (Kistendeckel, Bänke) sind keine „Inseln“
const ROOF_GAP := 1.5            # liegt eine Komponente so hoch über dem Boden, ist sie ein Dach/Deckel, keine Insel
## GroundIndex-Klassen (ground_index.gd), auf denen Passanten ihre Ziele suchen
const CLASS_SIDEWALK := 4
const CLASS_PAVED := 5
const CLASS_PAD := 6
const CLASS_MASK := 0x7F         # Bit 7 = MIXED (Zelle auf einer Grenze)
## SPIELFELD (Nutzerwunsch 2026-09-30): Backraum von Gehweg und Fahrbahn = Feld + 1 m. Der Boden entsteht ohnehin nur
## im Feld (freeform_ground) – der Kasten ist die zweite Sicherung, dass NICHTS draußen begehbar wird (etwa ein Stück
## Pflaster, das die Hüllrechnung knapp unterschätzt), und er hält Recasts Höhenfeld klein (0,5-m-Spalten über das
## Feld statt über 990 x 990 m). Senkrecht großzügig: Gelände, Hausflächen, Dächer.
const FIELD_BAKE_GROW := 1.0
const FIELD_BAKE_LOW := -200.0
const FIELD_BAKE_HIGH := 400.0

## Optional (Builder/main.gd): BuildingInteriors für die Türen in report(). Sonst kommen die Türen aus CityModel.active.
var interiors = null

var _geo = null                          # RoadGeometry (setup_sources)
var _faces: Dictionary = {}              # RoadFaces.build(...) – nur weitergereicht
var _open_faces := Callable()            # () -> PackedVector3Array, erst beim Backen gerufen
var _quads: Array[PackedVector2Array] = []   # alle Zebrastreifen-Vierecke (für Komponenten und post_bake)
var _report: Dictionary = {}             # Ergebnis von NavCheck.post_bake (store_report)
var _ground_script: Script = null        # ground_index.gd, einmal nachgeladen

# --- gebackenes Gehweg-Netz, einmal zwischengespeichert (ändert sich nach dem Laden nie) -------------------------
var _polys_cached := false
var _verts := PackedVector3Array()
var _polys: Array[PackedInt32Array] = []
var _poly_rect := PackedFloat32Array()   # je Polygon minx, minz, maxx, maxz
var _poly_area := PackedFloat32Array()
var _poly_y := PackedFloat32Array()      # mittlere Höhe
# --- Zusammenhang (Union-Find über gemeinsame Ecken + Zebrastreifen) ---------------------------------------------
var _components_ready := false
var _skip_crosswalks: Dictionary = {}    # Index -> true: Streifen, die post_bake als „hängt in der Luft“ gefunden hat
var _uf := PackedInt32Array()
var _comp_area: Dictionary = {}          # Wurzel -> Fläche (m²)
var _main := -1
# --- Stichproben für Passantenziele ------------------------------------------------------------------------------
var _pool := PackedInt32Array()          # Polygone, aus denen gezogen wird (Hauptkomponente, gepflastert)
var _pool_cum := PackedFloat32Array()    # kumulierte Flächen dazu
var _near: Dictionary = {}               # Vector2i -> Array[Vector3]


# ==============================================================================
#  EINRICHTEN (FreeformBuilder, vor main.gd -> bake())
# ==============================================================================

## Quellen merken. open_faces wird erst in bake() gerufen – dann steht der geschnittene Boden sicher.
func setup_sources(geo, faces: Dictionary, open_faces: Callable) -> void:
	_geo = geo
	_faces = faces
	_open_faces = open_faces


## Zebrastreifen als gedrehtes Viereck (vier Ecken, Welt-x/z). Höhe je Ecke: Fahrbahn + CROSSWALK_NAV_HEIGHT, wie im Raster.
## Die Enden sollen 1,0 m im Gehweg liegen (RoadGeometry legt sie so): Die Gehwegkante liegt erodiert 0,5 m hinter dem
## Bordstein, parallel zum Streifenende – 0,5 m Luft, die der Kantenabstand (1,0) sicher verbindet.
func add_crosswalk_quad(corners: PackedVector2Array) -> void:
	if corners.size() < 3:
		return
	var points := PackedVector3Array()
	for c in corners:
		points.append(Vector3(c.x, Terrain.height_at(c.x, c.y) + CROSSWALK_NAV_HEIGHT, c.y))
	_add_polygon(_crosswalk_mesh, points)
	_quads.append(PackedVector2Array(corners))


## Alle Zebrastreifen-Vierecke (NavCheck.post_bake).
func crosswalk_quads() -> Array[PackedVector2Array]:
	return _quads


# ==============================================================================
#  HAKEN DER BASISKLASSE
# ==============================================================================

func _configure_baked(nav_mesh: NavigationMesh) -> void:
	nav_mesh.edge_max_error = EDGE_MAX_ERROR


## Die freie Karte behält ihre Werte: kein Fassadenabstand (city_navigation.FACADE_CLEARANCE ist nur auf der Rasterkarte
## gemessen, 2026-10-01) und ihren eigenen Kantenfehler.
func _facade_clearance() -> float:
	return 0.0


func _sidewalk_edge_error() -> float:
	return EDGE_MAX_ERROR


## Backraum auf das Spielfeld begrenzen (siehe FIELD_BAKE_GROW); ohne Feld (Editor, Tests) bleibt er offen
static func _limit_to_field(nav_mesh: NavigationMesh) -> void:
	var field := FreeformRuntime.play_field()
	if not field.has_area():
		return
	var box := field.grow(FIELD_BAKE_GROW)
	nav_mesh.filter_baking_aabb = AABB(Vector3(box.position.x, FIELD_BAKE_LOW, box.position.y),
		Vector3(box.size.x, FIELD_BAKE_HIGH - FIELD_BAKE_LOW, box.size.y))


## Gehweg: geparste Kinder von sidewalks (Pflaster, Häuser + Aussparungen, Clutter, Objekte – Decks sind in diesem Moment
## ausgeblendet, siehe bake()) plus der freie Boden als Dreiecke.
func _bake_sidewalk_region() -> void:
	var started := Time.get_ticks_msec()
	var nav_mesh: NavigationMesh = sidewalks.navigation_mesh
	_limit_to_field(nav_mesh)
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source, sidewalks)
	var open := PackedVector3Array()
	if _open_faces.is_valid():
		var got: Variant = _open_faces.call()
		if got is PackedVector3Array:
			open = _whole_triangles(got)
	_add_walkable_faces(source, open)
	_bake_into(sidewalks, nav_mesh, source)
	print("Freie Navigation: Gehweg aus %d Bodendreiecken + Pflaster/Häusern gebacken, %d Polygone (%d ms)" % [
		open.size() / 3, nav_mesh.get_polygon_count(), Time.get_ticks_msec() - started])


## Fahrbahn: NUR Asphaltdreiecke. Geparst werden allein die Aussparungen (NavigationObstacle3D) unter streets – etwa
## Original-Objekte auf der Fahrbahn –, keine Kollider: Unter streets liegt der Boden-Kollider der ganzen Karte.
## Häuser stehen nie auf Asphalt (Editor: ROT), also braucht es keine Haus-Aussparungen.
func _bake_street_region() -> void:
	var started := Time.get_ticks_msec()
	var nav_mesh: NavigationMesh = streets.navigation_mesh
	_limit_to_field(nav_mesh)
	var source := NavigationMeshSourceGeometryData3D.new()
	var parse := NavigationMesh.new()
	parse.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	parse.geometry_collision_mask = 0
	parse.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	NavigationServer3D.parse_source_geometry_data(parse, source, streets)
	var asphalt := asphalt_faces(_geo)
	if not asphalt.is_empty():
		source.add_faces(asphalt, Transform3D.IDENTITY)
	_bake_into(streets, nav_mesh, source)
	print("Freie Navigation: Fahrbahn aus %d Asphaltdreiecken gebacken, %d Polygone (%d ms)" % [
		asphalt.size() / 3, nav_mesh.get_polygon_count(), Time.get_ticks_msec() - started])


## Probe für is_ready(): Gehweg, sonst Fahrbahn, sonst nichts (leere Karte ohne Netz -> sofort bereit).
func _probe_region() -> RID:
	for region: NavigationRegion3D in [sidewalks, streets]:
		var mesh := region.navigation_mesh
		if mesh != null and mesh.get_polygon_count() > 0:
			return region.get_rid()
	return RID()


static func _bake_into(region: NavigationRegion3D, nav_mesh: NavigationMesh, source: NavigationMeshSourceGeometryData3D) -> void:
	if source.has_data():
		NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	else:
		nav_mesh.clear()  # leere Karte: ein Netz ohne Polygone statt einer Recast-Fehlermeldung
	region.navigation_mesh = nav_mesh  # wie NavigationRegion3D._bake_finished: Region übernimmt das neue Netz


## Fremde Dreiecke (freier Boden) mit der Wicklung, die Recast als begehbar liest. Gemessen (Godot 4.7): Dreieck a,b,c
## ist begehbar, wenn cross2(b - a, c - a) > 0 in (x, z) – Godots Vorderseite von oben gesehen. Stichprobe genügt;
## nur wenn sie Abweichler findet, kommt die Liste beidseitig hinein (wie beim Deck: beim Verschmelzen gewinnt begehbar).
static func _add_walkable_faces(source: NavigationMeshSourceGeometryData3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var wrong := 0
	for t in range(0, mini(faces.size(), 64 * 3), 3):
		if _cross2(faces[t], faces[t + 1], faces[t + 2]) < 0.0:
			wrong += 1
	source.add_faces(faces, Transform3D.IDENTITY)
	if wrong > 0:
		source.add_faces(_flipped(faces), Transform3D.IDENTITY)


static func _cross2(a: Vector3, b: Vector3, c: Vector3) -> float:
	return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)


# ==============================================================================
#  ASPHALT-QUELLE (rein aus RoadGeometry, kein Knoten wird gelesen)
# ==============================================================================

## Dreiecke aller Asphaltflächen: je Strich ein Band (halbe Breite hw + STREET_SKIRT) über die ganze Mittellinie, dazu
## jedes Kreuzungs-/Wendehammer-/Übergangspolygon um STREET_SKIRT gewachsen. Überlappungen sind für Recast gleichgültig
## (dieselbe Höhe, das Voxelraster verschmilzt sie) – deshalb kein Zuschnitt an den Mündungen.
static func asphalt_faces(geo) -> PackedVector3Array:
	var out := PackedVector3Array()
	if geo == null:
		return out
	for s: Dictionary in geo.strokes:
		var center: PackedVector2Array = s.get("center", PackedVector2Array())
		_ribbon(out, _densified(center, RIBBON_STEP), float(s.get("hw", 3.0)) + STREET_SKIRT)
	for j: Dictionary in geo.junctions.values():
		var poly: PackedVector2Array = j.get("poly", PackedVector2Array())
		var at: Vector2 = j.get("pos", Vector2.ZERO)
		_fill_polygon(out, poly, STREET_SKIRT, Terrain.height_at(at.x, at.y))
	return out


## Mittellinie mit höchstens step Metern je Abschnitt (doppelte Punkte fallen weg).
static func _densified(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size():
		var p := points[i]
		if out.is_empty():
			out.append(p)
			continue
		var last := out[out.size() - 1]
		var length := last.distance_to(p)
		if length < 0.01:
			continue
		var pieces := ceili(length / step)
		for k in range(1, pieces + 1):
			out.append(last.lerp(p, float(k) / float(pieces)))
	return out


## Band um die Mittellinie; quer eben auf Mittelhöhe (die Fahrbahn ist quer eingeebnet, die Schürze liegt unter dem Pflaster).
static func _ribbon(out: PackedVector3Array, pts: PackedVector2Array, half: float) -> void:
	var n := pts.size()
	if n < 2:
		return
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-t.y, t.x) * half
		var y := Terrain.height_at(pts[i].x, pts[i].y)
		left.append(Vector3(pts[i].x + side.x, y, pts[i].y + side.y))
		right.append(Vector3(pts[i].x - side.x, y, pts[i].y - side.y))
	for i in n - 1:
		_tri(out, left[i], right[i], right[i + 1])
		_tri(out, left[i], right[i + 1], left[i + 1])


## Ein Polygon (Kreuzung, Wendehammer) um grow gewachsen, trianguliert, auf der Höhe y (Kreuzungsplateaus sind eben).
static func _fill_polygon(out: PackedVector3Array, poly: PackedVector2Array, grow: float, y: float) -> void:
	if poly.size() < 3:
		return
	var shapes: Array = []
	if grow > 0.0:
		for shape: PackedVector2Array in Geometry2D.offset_polygon(poly, grow, Geometry2D.JOIN_ROUND):
			shapes.append(shape)
	if shapes.is_empty():
		shapes.append(poly)
	for shape: PackedVector2Array in shapes:
		if shape.size() < 3:
			continue
		var indices := Geometry2D.triangulate_polygon(shape)
		if indices.is_empty():
			# Zerlegung gescheitert (Selbstberührung) – Fächer um den Schwerpunkt, das Polygon ist sternförmig um den Knoten
			var mid := Vector2.ZERO
			for p in shape:
				mid += p
			mid /= float(shape.size())
			var m3 := Vector3(mid.x, y, mid.y)
			for k in shape.size():
				var a := shape[k]
				var b := shape[(k + 1) % shape.size()]
				_tri(out, m3, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y))
			continue
		for k in range(0, indices.size() - 2, 3):
			var a := shape[indices[k]]
			var b := shape[indices[k + 1]]
			var c := shape[indices[k + 2]]
			_tri(out, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


## Dreieck in der begehbaren Wicklung anhängen (siehe _add_walkable_faces); entartete fallen weg.
static func _tri(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var cross := _cross2(a, b, c)
	if absf(cross) < 1e-6:
		return
	out.append(a)
	if cross > 0.0:
		out.append(b)
		out.append(c)
	else:
		out.append(c)
		out.append(b)


# ==============================================================================
#  PASSANTENZIELE
# ==============================================================================

## Zufälliger Gehweg-Punkt, flächentreu, nur aus der Hauptkomponente und bevorzugt auf Pflaster (Gehweg, Platz, Hausfläche):
## Ein Ziel auf freiem Boden wird bis zu PAVED_RETRIES Mal neu gezogen. Vor dem Backen und auf leerem Netz ZERO wie bisher.
## Gezogen wird aus dem zwischengespeicherten Netz, nicht über den Navigationsserver – das ist auch vor dem ersten
## Abgleich der Karte richtig und kostet keine Serveranfrage.
func random_point() -> Vector3:
	if not _ensure_components():
		return Vector3.ZERO
	var index: Object = _ground_index()
	var p := _sample_pool()
	for _attempt in PAVED_RETRIES:
		if index == null or _paved(int(index.call("class_at", p.x, p.z))):
			return p
		p = _sample_pool()
	return p


## Wie in der Basisklasse ein Vorrat an Stichproben je Eimer – hier aus random_point() der freien Karte.
func random_point_near(pos: Vector3, radius: float) -> Vector3:
	if _near.is_empty():
		if not _ensure_components():
			return Vector3.ZERO
		for _i in SAMPLE_COUNT:
			var p := random_point()
			var key := _near_key(p)
			if not _near.has(key):
				_near[key] = []
			_near[key].append(p)
	var cells := ceili(radius / NEAR_CELL)
	var center := _near_key(pos)
	var candidates: Array[Vector2i] = []
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			var key := center + Vector2i(dx, dz)
			if dx * dx + dz * dz <= cells * cells and _near.has(key):
				candidates.append(key)
	if candidates.is_empty():
		return random_point()
	var bucket: Array = _near[candidates[randi() % candidates.size()]]
	return bucket[randi() % bucket.size()]


static func _near_key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / NEAR_CELL), floori(p.z / NEAR_CELL))


static func _paved(ground_class: int) -> bool:
	var c := ground_class & CLASS_MASK
	return c == CLASS_SIDEWALK or c == CLASS_PAVED or c == CLASS_PAD


func _ground_index() -> Object:
	if _ground_script == null:
		if not ResourceLoader.exists(GROUND_INDEX_PATH):
			return null
		_ground_script = load(GROUND_INDEX_PATH)
	var active: Variant = _ground_script.get("active")
	return active if active is Object else null


func _sample_pool() -> Vector3:
	var total := _pool_cum[_pool_cum.size() - 1]
	var k := mini(_pool_cum.bsearch(randf() * total, true), _pool.size() - 1)
	return _point_in(_pool[k])


## Gleichverteilter Punkt in einem (konvexen) Recast-Polygon: Fächerdreieck nach Fläche, darin baryzentrisch.
func _point_in(poly_index: int) -> Vector3:
	var poly := _polys[poly_index]
	var a := _verts[poly[0]]
	var sums := PackedFloat32Array()
	var sum := 0.0
	for k in range(1, poly.size() - 1):
		sum += absf(_cross2(a, _verts[poly[k]], _verts[poly[k + 1]])) * 0.5
		sums.append(sum)
	if sums.is_empty():
		return a
	var r := randf() * sum
	var t := 0
	while t < sums.size() - 1 and sums[t] < r:
		t += 1
	var b := _verts[poly[t + 1]]
	var c := _verts[poly[t + 2]]
	var u := randf()
	var v := randf()
	if u + v > 1.0:
		u = 1.0 - u
		v = 1.0 - v
	return a + (b - a) * u + (c - a) * v


# ==============================================================================
#  ZUSAMMENHANG DES GEHWEG-NETZES (Passanten-Pool, NavCheck.post_bake)
# ==============================================================================

func _ensure_components() -> bool:
	if not _baked:
		return false
	if not _components_ready:
		_components_ready = true
		_build_components()
	return not _pool_cum.is_empty() and _pool_cum[_pool_cum.size() - 1] > 0.0


## Nach dem Backen: nur die Streifen verbinden, die den Wegtest bestanden haben (NavCheck.post_bake). Pool und
## Stichproben entstehen danach neu – die Hauptkomponente kann sich verschoben haben.
func rebuild_components(skip_crosswalks: Dictionary) -> void:
	_skip_crosswalks = skip_crosswalks
	_components_ready = false
	_near.clear()
	_ensure_components()


## Komponente (Wurzel) je Punkt (Welt-x/z) oder -1, wenn in LOCATE_REACH kein Gehweg-Polygon liegt.
func components_at(points: PackedVector2Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(points.size())
	result.fill(-1)
	if not _ensure_components():
		return result
	var query := PackedVector3Array()
	for p in points:
		query.append(_ground_point(p))
	var hits := _locate(query, LOCATE_REACH)
	for i in hits.size():
		if hits[i] >= 0:
			result[i] = _find(hits[i])
	return result


func main_component() -> int:
	_ensure_components()
	return _main


## Abgeschnittene Flächen am Boden (keine Dächer, keine Kistendeckel): [{pos: Vector2, area: float}].
func walk_islands() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _ensure_components():
		return result
	var biggest := {}  # Wurzel -> größtes Polygon (sein Schwerpunkt vertritt die Insel)
	for i in _polys.size():
		var root := _find(i)
		if root == _main or float(_comp_area.get(root, 0.0)) < ISLAND_MIN_AREA:
			continue
		if not biggest.has(root) or _poly_area[i] > _poly_area[int(biggest[root])]:
			biggest[root] = i
	for root: int in biggest:
		var i: int = biggest[root]
		var at := Vector2((_poly_rect[i * 4] + _poly_rect[i * 4 + 2]) * 0.5, (_poly_rect[i * 4 + 1] + _poly_rect[i * 4 + 3]) * 0.5)
		if _poly_y[i] - Terrain.ground_at(at.x, at.y) > ROOF_GAP:
			continue
		result.append({"pos": at, "area": float(_comp_area[root])})
	return result


func store_report(result: Dictionary) -> void:
	_report = result


## {dangling_crosswalks, unreachable_doors, islands} – das Ergebnis von NavCheck.post_bake. Noch keins und die Karte
## bereit: jetzt prüfen (einmal). Vorher ein leerer Bericht mit pending = true.
func report() -> Dictionary:
	if not _report.is_empty():
		return _report
	if not is_ready():
		return {"dangling_crosswalks": [], "unreachable_doors": [], "islands": 0, "pending": true}
	return NavCheck.post_bake(self, _geo, interiors)


func _ground_point(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.ground_at(p.x, p.y) + 0.3, p.y)


func _cache_polygons() -> void:
	_polys_cached = true
	var mesh := sidewalks.navigation_mesh
	if mesh == null:
		return
	_verts = mesh.vertices
	var count := mesh.get_polygon_count()
	_poly_rect.resize(count * 4)
	_poly_area.resize(count)
	_poly_y.resize(count)
	for i in count:
		var poly := mesh.get_polygon(i)
		_polys.append(poly)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var y := 0.0
		var area := 0.0
		var a := _verts[poly[0]] if poly.size() > 0 else Vector3.ZERO
		for k in poly.size():
			var v := _verts[poly[k]]
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
			y += v.y
			if k >= 1 and k < poly.size() - 1:
				area += absf(_cross2(a, v, _verts[poly[k + 1]])) * 0.5
		_poly_rect[i * 4] = lo.x
		_poly_rect[i * 4 + 1] = lo.y
		_poly_rect[i * 4 + 2] = hi.x
		_poly_rect[i * 4 + 3] = hi.y
		_poly_area[i] = area
		_poly_y[i] = y / float(maxi(poly.size(), 1))


## Union-Find: Recast-Polygone EINER Region teilen sich Eckindizes – gemeinsame Ecke = verbunden. Zebrastreifen
## verbinden die Gehweg-Polygone an ihren beiden Enden (eigene Region, Kantenabstand). Dann Flächen je Komponente,
## die größte ist die Hauptkomponente, und aus ihr der flächentreue Pool für Passantenziele.
func _build_components() -> void:
	var started := Time.get_ticks_msec()
	if not _polys_cached:
		_cache_polygons()
	var count := _polys.size()
	_uf.resize(count)
	for i in count:
		_uf[i] = i
	var first_at := PackedInt32Array()
	first_at.resize(_verts.size())
	first_at.fill(-1)
	for i in count:
		for vi in _polys[i]:
			var f := first_at[vi]
			if f < 0:
				first_at[vi] = i
			else:
				_union(f, i)
	var ends := PackedVector3Array()
	for q in _quads.size():
		if _skip_crosswalks.has(q):
			continue
		var pair := NavCheck.crosswalk_ends(_quads[q], CROSSWALK_END_PUSH)
		if pair.size() < 2:
			continue
		ends.append(_ground_point(pair[0]))
		ends.append(_ground_point(pair[1]))
	var hits := _locate(ends, LOCATE_REACH)
	for k in range(0, hits.size() - 1, 2):
		if hits[k] >= 0 and hits[k + 1] >= 0:
			_union(hits[k], hits[k + 1])
	_comp_area.clear()
	for i in count:
		var root := _find(i)
		_comp_area[root] = float(_comp_area.get(root, 0.0)) + _poly_area[i]
	_main = -1
	var best := -1.0
	for root: int in _comp_area:
		if float(_comp_area[root]) > best:
			best = float(_comp_area[root])
			_main = root
	_build_pool()
	print("Freie Navigation: %d Gehweg-Polygone, %d Komponenten, Hauptkomponente %.0f m², Zielpool %.0f m² (%d ms)" % [
		count, _comp_area.size(), maxf(best, 0.0), _pool_cum[_pool_cum.size() - 1] if not _pool_cum.is_empty() else 0.0,
		Time.get_ticks_msec() - started])


## Pool: Polygone der Hauptkomponente, deren Mitte auf Pflaster liegt. Ohne Pflaster (Karte ohne Straßen) oder ohne
## GroundIndex die ganze Hauptkomponente.
func _build_pool() -> void:
	_pool.clear()
	_pool_cum.clear()
	if _main < 0:
		return
	var index: Object = _ground_index()
	var total := 0.0
	for pass_index in 2:
		for i in _polys.size():
			if _find(i) != _main or _poly_area[i] <= 0.0:
				continue
			if pass_index == 0:
				if index == null:
					break
				var cx := (_poly_rect[i * 4] + _poly_rect[i * 4 + 2]) * 0.5
				var cz := (_poly_rect[i * 4 + 1] + _poly_rect[i * 4 + 3]) * 0.5
				if not _paved(int(index.call("class_at", cx, cz))):
					continue
			total += _poly_area[i]
			_pool.append(i)
			_pool_cum.append(total)
		if total > 0.0:
			break


func _find(i: int) -> int:
	var root := i
	while _uf[root] != root:
		root = _uf[root]
	while _uf[i] != root:
		var next := _uf[i]
		_uf[i] = root
		i = next
	return root


func _union(a: int, b: int) -> void:
	var ra := _find(a)
	var rb := _find(b)
	if ra != rb:
		_uf[maxi(ra, rb)] = mini(ra, rb)


## Gehweg-Polygon je Punkt (Index oder -1): liegt der Punkt in x/z darin, zählt Abstand 0, sonst der Kantenabstand bis
## reach. Bei Gleichstand gewinnt die passendere Höhe. EIN Durchgang über alle Polygone, die Punkte liegen in einem
## Raster – so bleibt es auch bei ein paar tausend Punkten ein Durchgang.
func _locate(points: PackedVector3Array, reach: float) -> PackedInt32Array:
	var best := PackedInt32Array()
	best.resize(points.size())
	best.fill(-1)
	if points.is_empty():
		return best
	if not _polys_cached:
		_cache_polygons()
	var best_score := PackedFloat32Array()
	best_score.resize(points.size())
	best_score.fill(INF)
	var grid := {}
	for i in points.size():
		var key := Vector2i(floori(points[i].x / LOCATE_CELL), floori(points[i].z / LOCATE_CELL))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	for pi in _polys.size():
		var x0 := _poly_rect[pi * 4] - reach
		var z0 := _poly_rect[pi * 4 + 1] - reach
		var x1 := _poly_rect[pi * 4 + 2] + reach
		var z1 := _poly_rect[pi * 4 + 3] + reach
		for cx in range(floori(x0 / LOCATE_CELL), floori(x1 / LOCATE_CELL) + 1):
			for cz in range(floori(z0 / LOCATE_CELL), floori(z1 / LOCATE_CELL) + 1):
				var bucket: Variant = grid.get(Vector2i(cx, cz))
				if bucket == null:
					continue
				for qi: int in bucket:
					var q := points[qi]
					if q.x < x0 or q.x > x1 or q.z < z0 or q.z > z1:
						continue
					var d := _xz_distance(pi, q)
					if d > reach:
						continue
					var score := d + absf(_poly_y[pi] - q.y) * 0.01
					if score < best_score[qi]:
						best_score[qi] = score
						best[qi] = pi
	return best


## x/z-Abstand eines Punkts zu einem konvexen Polygon (0 = innen).
func _xz_distance(poly_index: int, q: Vector3) -> float:
	var poly := _polys[poly_index]
	var n := poly.size()
	var p := Vector2(q.x, q.z)
	var side_sign := 0.0
	var inside := true
	var nearest := INF
	for k in n:
		var a3 := _verts[poly[k]]
		var b3 := _verts[poly[(k + 1) % n]]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var cross := (b - a).cross(p - a)
		if absf(cross) > 1e-6:
			if side_sign == 0.0:
				side_sign = signf(cross)
			elif signf(cross) != side_sign:
				inside = false
		nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return 0.0 if inside else nearest
