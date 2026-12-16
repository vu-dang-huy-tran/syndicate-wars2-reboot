extends RefCounted
## nav_check.gd – Hängen die Laufwege der FREIEN Karte zusammen? Zwei Prüfungen, beide nur Auskunft, nie Reparatur:
##
##   geometric_islands (EDITOR) – rein geometrisch, ohne Recast (der Editor backt nie). Eine Fläche zwischen Bordsteinen
##       (RoadFaces) ist in sich begehbar: Pflasterbänder, Ecken, Innenflächen und freier Boden grenzen lückenlos
##       aneinander, das Union-Find über die Pflasterstücke fiele je Fläche zu einer Komponente zusammen – deshalb wird
##       gleich über die FLÄCHEN vereinigt (billig genug für jede Änderung). Zwei Flächen verbindet nur ein Zebrastreifen.
##       Ergebnis: Issue-Dicts (Format wie RoadGeometry.issues) für abgeschnittene Flächen und Haustüren.
##
##   post_bake (SPIEL) – nach dem Backen, sobald die Karte bereit ist: je Zebrastreifen ein echter WALKWAY-Weg von 1,5 m
##       vor dem einen bis 1,5 m hinter das andere Ende (hängt ein Ende in der Luft, führt der Weg außen herum oder gar
##       nicht hin), danach jede Haustür gegen die Hauptkomponente des gebackenen Gehweg-Netzes. Protokoll in die Konsole,
##       Ergebnis an navigation.store_report() – der Editor zeigt es nach der Rückkehr an.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)

## Nachbarpakete lazy (siehe freeform_navigation.gd): Rasterspiel lädt sie nie, diese Datei parst ohne sie.
const CITY_MODEL_PATH := "res://scripts/world/freeform/city_model.gd"
const HOUSE_BUILDER_PATH := "res://scripts/world/freeform/house_builder.gd"

const PROBE_BEYOND := 1.5        # Wegtest: so weit hinter jedem Streifenende beginnen/enden (sicher auf dem Gehweg)
const PROBE_UP := 0.3            # Anfragepunkt über dem Boden (die Karte rastet auf das nächste Polygon)
const PATH_END_TOLERANCE := 1.0  # so nah muss der Weg am Ziel enden
const PATH_START_TOLERANCE := 1.0
const DETOUR_FACTOR := 1.6       # länger als das 1,6-fache der Luftlinie (+ Schlupf) = Umweg über einen anderen Streifen
const DETOUR_SLACK := 3.0
const EDITOR_END_PUSH := 0.5     # Editor: Streifenende so weit nach außen, damit es sicher IN der Fläche liegt
const EDITOR_ISLAND_AREA := 400.0  # kleinere abgeschnittene Flächen ohne Haustür (Zwickel zwischen Fahrbahnen) schweigen


# ==============================================================================
#  GEMEINSAM
# ==============================================================================

## Mitten der beiden Enden eines Zebrastreifen-Vierecks (die kurzen Seiten liegen im Gehweg), um push nach außen
## verschoben. Leer bei einem Nicht-Viereck.
static func crosswalk_ends(quad: PackedVector2Array, push := 0.0) -> PackedVector2Array:
	if quad.size() != 4:
		return PackedVector2Array()
	var pair_a := quad[0].distance_to(quad[1]) + quad[2].distance_to(quad[3])
	var pair_b := quad[1].distance_to(quad[2]) + quad[3].distance_to(quad[0])
	var a: Vector2
	var b: Vector2
	if pair_a <= pair_b:
		a = (quad[0] + quad[1]) * 0.5
		b = (quad[2] + quad[3]) * 0.5
	else:
		a = (quad[1] + quad[2]) * 0.5
		b = (quad[3] + quad[0]) * 0.5
	var across := (b - a).normalized()
	return PackedVector2Array([a - across * push, b + across * push])


static func _issue(severity: String, kind: String, id: String, pos: Vector2, text: String) -> Dictionary:
	return {"severity": severity, "kind": kind, "id": id, "pos": pos, "text": text}


static func _script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Script


## Türpunkte aller Häuser des Modells (HouseBuilder.door_point) mit ihrer Haus-ID.
static func _model_doors(model) -> Dictionary:
	var points := PackedVector2Array()
	var ids := PackedStringArray()
	var houses: Variant = model.get("houses") if model != null else null
	if houses is Dictionary and not (houses as Dictionary).is_empty():
		var builder := _script(HOUSE_BUILDER_PATH)
		if builder == null:
			return {"points": points, "ids": ids}
		for id: Variant in houses:
			var house: Dictionary = houses[id]
			var at: Variant = builder.call("door_point", house)
			if at is Vector2:
				points.append(at)
				ids.append(str(id))
	return {"points": points, "ids": ids}


# ==============================================================================
#  EDITOR: GEOMETRISCHE INSELN
# ==============================================================================

## Abgeschnittene Flächen und Haustüren als Issue-Dicts {severity, kind, id, pos, text}. geo = RoadGeometry (crosswalks),
## faces = RoadFaces.build(...) (faces[i].loop, .outer, .key), model = CityModel (houses). Leer, solange es keine Flächen gibt.
static func geometric_islands(geo, faces: Dictionary, model) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var list: Array = faces.get("faces", [])
	if list.is_empty():
		return issues
	# Flächen vorbereiten: Umriss, Kasten, Fläche. Äußere (unbegrenzte) Flächen bilden zusammen EIN Draußen.
	var loops: Array[PackedVector2Array] = []
	var rects: Array[Rect2] = []
	var areas := PackedFloat32Array()
	var parent: Array[int] = []
	var outside := -1
	for i in list.size():
		var entry: Dictionary = list[i]
		var loop: PackedVector2Array = entry.get("loop", PackedVector2Array())
		loops.append(loop)
		rects.append(_bounds(loop))
		areas.append(absf(_signed_area(loop)))
		parent.append(i)
		if bool(entry.get("outer", false)):
			if outside < 0:
				outside = i
			else:
				_join(parent, outside, i)
	# Zebrastreifen vereinigen die Flächen beiderseits der Fahrbahn
	var quads: Array = geo.crosswalks if geo != null and "crosswalks" in geo else []
	for quad: PackedVector2Array in quads:
		var ends := crosswalk_ends(quad, EDITOR_END_PUSH)
		if ends.size() < 2:
			continue
		var fa := _face_of(ends[0], list, loops, rects, areas, outside)
		var fb := _face_of(ends[1], list, loops, rects, areas, outside)
		if fa >= 0 and fb >= 0:
			_join(parent, fa, fb)
	# Hauptkomponente = größte Gesamtfläche
	var comp_area := {}
	for i in list.size():
		var root := _root(parent, i)
		comp_area[root] = float(comp_area.get(root, 0.0)) + areas[i]
	var main := -1
	var best := -1.0
	for root: int in comp_area:
		if float(comp_area[root]) > best:
			best = float(comp_area[root])
			main = root
	# Haustüren
	var doors := _model_doors(model)
	var door_points: PackedVector2Array = doors["points"]
	var door_ids: PackedStringArray = doors["ids"]
	var comp_has_door := {}
	for k in door_points.size():
		var face := _face_of(door_points[k], list, loops, rects, areas, outside)
		if face < 0:
			continue
		var root := _root(parent, face)
		comp_has_door[root] = true
		if root != main:
			issues.append(_issue("amber", "nav_door", door_ids[k], door_points[k],
				"House door is cut off from the walkway network – pedestrians and mission units can't reach it"))
	# Inseln: eine Meldung je abgeschnittener Komponente (mit Haustür immer, sonst ab EDITOR_ISLAND_AREA)
	var reported := {}
	for i in list.size():
		var root := _root(parent, i)
		if root == main or reported.has(root):
			continue
		if not comp_has_door.has(root) and float(comp_area[root]) < EDITOR_ISLAND_AREA:
			continue
		reported[root] = true
		var entry: Dictionary = list[i]
		var at: Variant = entry.get("key")
		var pos: Vector2 = at if at is Vector2 else rects[i].get_center()
		issues.append(_issue("amber", "nav_island", "face_%d" % i, pos,
			"Walkway island: no crosswalk leads here, pedestrians can't reach this area"))
	return issues


## Fläche eines Punkts: die KLEINSTE nicht-äußere Fläche, deren Umriss ihn enthält (verschachtelte Umrisse – der innere
## Block liegt im Umriss des umgebenden – lösen sich so richtig auf); keine -> das Draußen (oder -1).
static func _face_of(p: Vector2, list: Array, loops: Array[PackedVector2Array], rects: Array[Rect2], areas: PackedFloat32Array,
		outside: int) -> int:
	var found := -1
	var found_area := INF
	for i in loops.size():
		if i == outside or areas[i] >= found_area or not rects[i].has_point(p):
			continue
		if bool((list[i] as Dictionary).get("outer", false)):
			continue
		if Geometry2D.is_point_in_polygon(p, loops[i]):
			found = i
			found_area = areas[i]
	return found if found >= 0 else outside


static func _bounds(loop: PackedVector2Array) -> Rect2:
	if loop.is_empty():
		return Rect2()
	var rect := Rect2(loop[0], Vector2.ZERO)
	for p in loop:
		rect = rect.expand(p)
	return rect


static func _signed_area(loop: PackedVector2Array) -> float:
	var sum := 0.0
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		sum += a.x * b.y - b.x * a.y
	return sum * 0.5


static func _root(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _join(parent: Array[int], a: int, b: int) -> void:
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)


# ==============================================================================
#  SPIEL: NACH DEM BACKEN
# ==============================================================================

## Wegtest je Zebrastreifen und Türen gegen die Hauptkomponente. navigation = FreeformNavigation (bereit, is_ready()),
## geo = RoadGeometry (Ersatzquelle der Streifen), interiors = BuildingInteriors ODER PackedVector2Array der Türpunkte
## ODER null (dann die Türen aus CityModel.active). Rückgabe:
##   {dangling_crosswalks: [{index, pos}], unreachable_doors: [{pos, id}], islands: int, crosswalks: int, doors: int,
##    issues: Array[Dictionary], ms: int}
static func post_bake(navigation, geo, interiors) -> Dictionary:
	var started := Time.get_ticks_msec()
	var issues: Array[Dictionary] = []
	var dangling: Array = []
	var unreachable: Array = []
	var result := {"dangling_crosswalks": dangling, "unreachable_doors": unreachable, "islands": 0, "crosswalks": 0,
		"doors": 0, "issues": issues, "ms": 0}
	if navigation == null or not is_instance_valid(navigation) or not (navigation as Node).is_inside_tree():
		return result
	var map: RID = (navigation as Node3D).get_world_3d().navigation_map
	var quads: Array = []
	if navigation.has_method("crosswalk_quads"):
		quads = navigation.crosswalk_quads()
	if quads.is_empty() and geo != null and "crosswalks" in geo:
		quads = geo.crosswalks
	result["crosswalks"] = quads.size()
	# 1. Zebrastreifen
	var skip := {}
	for i in quads.size():
		var ends := crosswalk_ends(quads[i], PROBE_BEYOND)
		if ends.size() < 2:
			continue
		var from := _walk_point(ends[0])
		var to := _walk_point(ends[1])
		var path := Walker.jam_path(map, from, to, Config.NAV_LAYER_WALKWAY)
		if _path_ok(path, from, to):
			continue
		skip[i] = true
		var mid := (ends[0] + ends[1]) * 0.5
		dangling.append({"index": i, "pos": mid})
		issues.append(_issue("amber", "nav_crosswalk", str(i), mid,
			"Crosswalk isn't connected to the sidewalk – pedestrians can't cross here"))
	# 2. Zusammenhang nur über die bestandenen Streifen, dann die Türen
	if navigation.has_method("rebuild_components"):
		navigation.rebuild_components(skip)
		var doors := _door_source(interiors)
		var points: PackedVector2Array = doors["points"]
		var ids: PackedStringArray = doors["ids"]
		result["doors"] = points.size()
		var comps: PackedInt32Array = navigation.components_at(points)
		var main: int = navigation.main_component()
		for k in points.size():
			if comps[k] == main and main >= 0:
				continue
			unreachable.append({"pos": points[k], "id": ids[k]})
			issues.append(_issue("amber", "nav_door", ids[k], points[k],
				"House door can't be reached on foot from the rest of the city"))
		var islands: Array[Dictionary] = navigation.walk_islands()
		result["islands"] = islands.size()
		for k in islands.size():
			issues.append(_issue("amber", "nav_island", "island_%d" % k, islands[k]["pos"],
				"Walkway island (%.0f m²): cut off from the rest of the city" % float(islands[k]["area"])))
	result["ms"] = Time.get_ticks_msec() - started
	print("NavCheck: %d Zebrastreifen, %d ohne Anschluss; %d Türen, %d nicht erreichbar; %d Inseln (%d ms)" % [
		quads.size(), dangling.size(), int(result["doors"]), unreachable.size(), int(result["islands"]), int(result["ms"])])
	for entry: Dictionary in dangling.slice(0, 5):
		var p: Vector2 = entry["pos"]
		print("  Zebrastreifen %d ohne Anschluss bei (%.1f, %.1f)" % [int(entry["index"]), p.x, p.y])
	for entry: Dictionary in unreachable.slice(0, 5):
		var p: Vector2 = entry["pos"]
		print("  Tür %s nicht erreichbar bei (%.1f, %.1f)" % [str(entry["id"]), p.x, p.y])
	if navigation.has_method("store_report"):
		navigation.store_report(result)
	return result


## Türpunkte (+ IDs) aus BuildingInteriors (door_spots_by_block), aus einer fertigen Liste oder aus dem Stadtmodell.
static func _door_source(source) -> Dictionary:
	var points := PackedVector2Array()
	var ids := PackedStringArray()
	if source is PackedVector2Array:
		points = source
	elif source is Object and is_instance_valid(source) and (source as Object).has_method("door_spots_by_block"):
		var by_block: Dictionary = source.door_spots_by_block()
		for spots: PackedVector2Array in by_block.values():
			points.append_array(spots)
	else:
		var model_script := _script(CITY_MODEL_PATH)
		return _model_doors(model_script.get("active") if model_script != null else null)
	for k in points.size():
		ids.append("door_%d" % k)
	return {"points": points, "ids": ids}


static func _walk_point(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.ground_at(p.x, p.y) + PROBE_UP, p.y)


## Weg in Ordnung: endet am Ziel und ist kein Umweg. Beginnt er gar nicht am Start (dort steht etwas – Laterne, Haus),
## ist der Test nicht aussagekräftig und gilt als bestanden: lieber eine Meldung zu wenig als ein falscher Alarm.
static func _path_ok(path: PackedVector3Array, from: Vector3, to: Vector3) -> bool:
	if path.size() < 2:
		return false
	var start := path[0]
	if Vector2(start.x - from.x, start.z - from.z).length() > PATH_START_TOLERANCE:
		return true
	var end := path[path.size() - 1]
	if Vector2(end.x - to.x, end.z - to.z).length() > PATH_END_TOLERANCE:
		return false
	var length := 0.0
	for k in range(1, path.size()):
		length += path[k].distance_to(path[k - 1])
	var straight := Vector2(to.x - from.x, to.z - from.z).length()
	return length <= straight * DETOUR_FACTOR + DETOUR_SLACK
