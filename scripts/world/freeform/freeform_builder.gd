extends RefCounted
## freeform_builder.gd – DER BAU EINER FREIEN KARTE (Missionseditor, city.base == "freeform"): leerer Boden,
## selbst gezeichnete Straßen mit Kurven und Kreuzungen, frei gesetzte begehbare Häuser.
##
## city_builder.gd verzweigt ganz oben in build() hierher (CityBuilder.is_freeform). Die Rasterstadt läuft danach
## unverändert weiter – dieser Weg füllt nur DIESELBEN Felder, die main.gd und der Editor lesen (interiors, streets,
## city_edits, paint_root, paint_chunks, landmarks bleibt leer) und liefert eine FreeformNavigation (Unterklasse von
## city_navigation.gd mit derselben öffentlichen Schnittstelle).
##
## ABLAUF (Plan "freeform", Architektur Schritt 1–13; Verkehr und Luftraum folgen in 1b/1c):
##  1. Navigation und begehbare Häuser anlegen
##  2. Modell aus city.layout (CityModel.active), gemalte Flächen, Kellerwünsche (UndergroundPlan), rohes Gelände. Terrain.set_from_city wird NICHT
##     gerufen: Es ebnete die Plätze der Raster-Wahrzeichen ein, die es hier nicht gibt.
##  3. Viertel aus der Bezirkskarte (Districts.position_override, Districts.freeform)
##  4. Straßengeometrie (rein 2D) und die Flächenaufteilung des Pflasters
##  5. Gelände angleichen (Straßenprofile, ebene Kreuzungen, Hausflächen) – flache Karten überspringen das
##  6. Flächenraster (GroundIndex): ab jetzt beantwortet Terrain.ground_at jede Höhenfrage über die gezeichneten Flächen
##  7. offener Boden, exakt um das Pflaster ausgeschnitten, samt Bodenkollision
##  8. Fahrbahn- und Pflasterkacheln
##  9. Häuser in fester id-Reihenfolge (house_builder.gd, eigener Würfel je Haus)
##  9b. Tunnel und Brücken aus layout.tunnels/bridges (city_underground.gd, nur Gezeichnetes) – vor Laternen, Leitungen und Bake
## 10. Laternen, Gullis, Zebrastreifen-Navigation (freeform_dressing.gd)
## 11. Stücke und Objekte der Mission (city_edits.gd), dann Gras und Wasser (surface_paint.gd)
## 12. (1b/1c) Spurgraph und Flugnetz – in 1a bewusst NICHT: kein Verkehr auf freien Karten
## 13. Navigation zurückgeben; main.gd backt sie wie immer
##
## LEBENSDAUER: city_builder hält den Builder (city.freeform), der Builder hält die Stadt nur SCHWACH – sonst hielten
## sich beide gegenseitig und blieben beim Beenden als "leaked" liegen. Damit er im Spiel (main.gd hält die Stadt nur
## während des Aufbaus) weiterlebt, hängt er als Meta "freeform" an der Navigation. Statische Verweise
## (Terrain.ground_override, Districts.position_override, *.active) räumt Session.release_all ab.
##
## HÄUSER: house_builder.gd (eigener Würfel je Haus, 90°-Stufen, Name "Building_H<id>" unter navigation.sidewalks).
## Editor: rebuild_roads(rect) nach Straßenänderungen, house_changed(id) nach Hausänderungen, sync_houses() gleicht
## alle Häuser per Signatur ab; alles in fester id-Reihenfolge, damit die Editor-Ansicht dem Bau nach F5 entspricht.
##
## GESTAFFELTER TEIL-NEUBAU (Editor, Aufgabe A „Straßen zeichnen ohne Ruckeln“): begin_roads merkt sich nur das
## Rechteck. step_roads (je Bild, mit Zeitbudget) rechnet danach der Reihe nach: Geometrie samt Hausflächen und
## Geländeangleich (ein Bild), Pflaster-Aufteilung (ein Bild), Fahrbahn-/Pflasterkacheln in Häppchen
## (RoadMesher.stage_step), Boden + Kacheltausch (ein Bild), Flächenraster + Laternen (ein Bild). Bis zum Tausch stehen
## die alten Kacheln und das alte Flächenraster (passend zu dem, was man sieht). Wer den neuen Stand VORHER braucht,
## holt ihn sich: ensure_logic (Geometrie, Flächen, Hausflächen – Häuser, Strichprüfung, Blockklick) bzw. ensure_index
## (Flächenraster – Häuser an die Straße rücken). Ein weiterer Abgleich vorher legt sein Rechteck dazu und fängt wieder
## bei der Geometrie an – schon gerechnete Teilstücke liegen im Speicher des Meshers. flush_roads macht alles sofort
## fertig; rebuild_roads ist begin + flush (wie früher alles in einem Aufruf).
## GEMESSEN vorher: eine Straßen-Übernahme 60–400 ms in EINEM Bild (Mesher bis 290 ms, Flächen 26, Raster 23, Boden 25).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const BuildingInteriors = preload("res://scripts/world/building_interiors.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const RoadGeometry = preload("res://scripts/world/freeform/road_geometry.gd")
const RoadFaces = preload("res://scripts/world/freeform/road_faces.gd")
const GroundIndex = preload("res://scripts/world/freeform/ground_index.gd")
const TerrainConform = preload("res://scripts/world/freeform/terrain_conform.gd")
const RoadMesher = preload("res://scripts/world/freeform/road_mesher.gd")
const FreeformGround = preload("res://scripts/world/freeform/freeform_ground.gd")
const FreeformMaterials = preload("res://scripts/world/freeform/freeform_materials.gd")
const FreeformNavigation = preload("res://scripts/world/freeform/freeform_navigation.gd")
const HouseBuilder = preload("res://scripts/world/freeform/house_builder.gd")
const FreeformDressing = preload("res://scripts/world/freeform/freeform_dressing.gd")
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“): Stand der freien Karte vor dem Häuserbau (Schritt 2)
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")
## TUNNEL UND BRÜCKEN (Etappe 2): Schritt 9b, Register Passages (city.passages); schreibt die Bilanzzeile „UNDERGROUND: …“
const CityUnderground = preload("res://scripts/world/underground/city_underground.gd")

const BASE := "freeform"
## Häuser in diesem Umkreis baut rebuild_neighbourhood mit neu (Werbung meidet gleiche Motive, Riesenwände räumen
## Nachbarn – beides hängt an dem, was schon steht)
const NEIGHBOURHOOD := 40.0
## Raster für die Nachbarsuche der Häuser (Brandwände, siehe HouseBuilder.fronts_of)
const HOUSE_CELL := 32.0

## --- Ergebnis des Baus (für Editor und Laufzeit) ---
var model            # CityModel
var geo              # RoadGeometry
var faces: Dictionary = {}          # RoadFaces.build: faces, paving, curbs, back_edges, paved_union
var mesher           # RoadMesher
var fmats            # FreeformMaterials
var ground_chunks: Dictionary = {}  # FreeformGround.build: Chunk -> {mesh, body}
var houses           # HouseBuilder
var dressing         # FreeformDressing
var navigation       # FreeformNavigation
var interiors        # BuildingInteriors
var passages         # Passages (Tunnel und Brücken, Schritt 9b) – auch als city.passages
var root: Node3D
## Hausflächen aus dem Modell (TerrainConform.pads_of)
var pads: Array = []
## Rohes Gelände der Mission (city.terrain) und die angeglichene Arbeitskopie (leer auf flachen Karten)
var raw_heights := PackedFloat32Array()
var heights := PackedFloat32Array()
## Stoppuhr des letzten (gestaffelten) Teil-Neubaus: Schritt -> ms (geometry, conform, faces, mesher, ground, index,
## dressing, houses_moved) und sein Rechteck – der Editor reicht sie in last_job_parts / last_commit_parts weiter
var last_job_parts := {}
var last_job_rect := Rect2()

var _ctx
var _city_ref: WeakRef
var _edits: Dictionary = {}
var _physical := false
var _dynamic: Array = []   # bewegliche Missionsobjekte (city_builder.dynamic_objects -> city_edits.dynamic)
var _streets        # StreetBuilder der Stadt
var _blocks         # BlockBuilder der Stadt (city_edits braucht ihn für Pflanzkübel und Werbung)
var _house_grid := {}          # Vector2i -> Array[String] (Haus-ids), gebaut für _grid_revision
var _grid_revision := -1
var _house_sigs := {}          # id -> Signatur des gebauten Hauses (sync_houses)
var _pad_by_id := {}           # Haus-id -> Eintrag aus pads (dasselbe Wörterbuch, conform schreibt top hinein)
var _job := {}                 # laufender gestaffelter Neubau: rect, stage, mesh (RoadMesher-Auftrag), dress, index, parts


## Ist dieser Missionsabschnitt "city" eine freie Karte?
static func wants(edits: Dictionary) -> bool:
	return edits.get("base") is String and String(edits["base"]) == BASE


func _init(ctx, city) -> void:
	_ctx = ctx
	_city_ref = weakref(city)
	_edits = city.edits
	_physical = city.physical_objects
	var dynamic: Variant = city.get("dynamic_objects")
	_dynamic = dynamic if dynamic is Array else []
	_streets = city.streets
	_blocks = city.block_builder()


## Baut die freie Karte unter parent und liefert die (noch ungebackene) FreeformNavigation.
func build(parent: Node3D):
	var t0 := Time.get_ticks_msec()
	root = parent
	var city = _city_ref.get_ref()

	# 1. Navigation und begehbare Häuser
	navigation = FreeformNavigation.new()
	root.add_child(navigation)
	navigation.set_meta("freeform", self)   # hält den Builder am Leben, solange die Stadt steht (siehe Kopf)
	interiors = BuildingInteriors.new(_ctx, navigation)
	root.add_child(interiors)
	_ctx.interiors = interiors
	if "interiors" in navigation:
		navigation.interiors = interiors   # Türen für NavCheck.post_bake (report)
	if city != null:
		city.interiors = interiors

	# 2. Modell, gemalte Flächen, rohes Gelände. Reste der Rasterstadt leeren: gestrichene Straßen und zugemalte
	# Blockviertel gelten hier nicht (walker, Minikarte und Laternen fragen sie sonst weiter).
	Terrain.reset()
	StreetLayout.set_from_city({})
	Districts.block_overrides = {}
	model = CityModel.from_city(_edits)
	SurfacePaint.set_from_city(_edits)
	# KELLER: nur was gezeichnet ist (house.basement), AUTO nur mit city.underground.auto – vor dem ersten Haus (Schritt 9);
	# einzeln neu gebaute Häuser meldet house_builder selbst nach (UndergroundPlan.note_house)
	UndergroundPlan.set_from_city(_edits)
	var terrain_data: Variant = _edits.get("terrain", {})
	raw_heights = Terrain.decode(terrain_data if terrain_data is Dictionary else {})

	# 3. Das Modell wird die laufende Karte: CityModel.active, Viertel aus seiner Bezirkskarte
	# (Districts.position_override = districts.at_position), keine Wahrzeichen der Rasterstadt (Districts.freeform)
	model.activate()

	# 4. Straßengeometrie und Pflaster-Aufteilung (rein 2D)
	geo = RoadGeometry.build(model)
	RoadGeometry.active = geo
	faces = RoadFaces.build(geo, model)
	_mark_ground_surface()
	var t_geo := Time.get_ticks_msec()

	# 5. Gelände angleichen (Hausflächen kommen aus dem MODELL – kein Bauschritt muss sie vorher kennen)
	_refresh_pads()
	if _has_relief(raw_heights):
		heights = TerrainConform.conform(raw_heights, model, geo, pads)
		Terrain.set_working_heights(heights)
	else:
		heights = PackedFloat32Array()

	# 6. Flächenraster: ab hier gilt Terrain.ground_at = Oberkante der gezeichneten Flächen
	GroundIndex.active = GroundIndex.build(geo, model)
	Terrain.ground_override = Callable(GroundIndex.active, "ground_at")
	var t_index := Time.get_ticks_msec()

	# 7. Offener Boden samt Bodenkollision (Box auf flachen Karten, Kacheln am Hang) unter der Straßen-Navigation
	fmats = FreeformMaterials.new(_ctx.materials)
	fmats.set_ground_style(model.ground_style)
	ground_chunks = FreeformGround.build(navigation.streets, fmats.open_ground, faces, heights)

	# 8. Fahrbahn (ohne Kollision) unter streets, Pflaster (Trimesh auf LAYER_GROUND) unter sidewalks
	mesher = RoadMesher.new(fmats)
	mesher.build_all(geo, faces, navigation.streets, navigation.sidewalks)
	var t_mesh := Time.get_ticks_msec()

	# 9. Häuser in fester id-Reihenfolge: Werbung und Riesenwände hängen an dem, was schon steht (BuildContext-Raster)
	houses = HouseBuilder.new(_ctx, _buildings())
	for id: String in _sorted_house_ids():
		build_house(model.houses[id])
	var t_houses := Time.get_ticks_msec()

	# 9b. Tunnel und Brücken: nur Gezeichnetes (layout.tunnels/bridges, final.md E8). Jetzt, wo alle Häuser registriert sind,
	# und vor Laternen (10), Leitungen (city_builder, nach diesem Bau – sie meiden die Brücken) und dem Bake in main.gd.
	passages = CityUnderground.build_freeform(root, navigation, interiors, _ctx.materials, model)
	if city != null:
		city.passages = passages

	# 10. Laternen, Gullis, Zebrastreifen
	dressing = FreeformDressing.new(_ctx, _streets)
	dressing.model = model
	dressing.build(root, navigation, geo)

	# Quellen der Navigation: Fahrbahn- und Pflasterflächen, offener Boden (immer die aktuellen Bodenkacheln)
	navigation.setup_sources(geo, faces, Callable(self, "open_faces"))

	# 11. Stücke und Objekte der Mission, danach Gras und Wasser (nicht unter den Häusern)
	var city_edits := CityEdits.new(_ctx, _streets, _blocks)
	city_edits.ground = Callable(self, "ground_at")
	city_edits.physical = _physical
	city_edits.dynamic = _dynamic
	city_edits.navigation = navigation
	city_edits.apply(root, navigation.sidewalks, _edits)
	var paint_root := Node3D.new()
	paint_root.name = "SurfacePaint"
	root.add_child(paint_root)
	var paint_chunks: Dictionary = SurfacePaint.build(paint_root, _ctx.materials, house_rects())
	if city != null:
		city.city_edits = city_edits
		city.paint_root = paint_root
		city.paint_chunks = paint_chunks
		city.landmarks = {}

	print("Freie Karte gebaut: %d Straßen, %d Kreuzungen, %d Häuser, %d Laternen, %d Zebrastreifen in %d ms (Geometrie %d, Raster %d, Netze %d, Häuser %d)"
		% [model.roads.size(), geo.junctions.size(), houses.bodies.size(), geo.lamps.size(), geo.crosswalks.size(),
		Time.get_ticks_msec() - t0, t_geo - t0, t_index - t_geo, t_mesh - t_index, t_houses - t_mesh])
	return navigation


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Boden-Oberkante (city_edits.ground): immer über das Flächenraster, auch auf flachen Karten (Pflaster +0,1)
## Untergrund für das Lauftempo (ground_surface.gd, walker PACE_*): Flächen mit Füllung "grass" sind Rasen, und bei
## Boden „dirt“ ist offener Boden Erde. Einmal beim vollen Bau (Spiel); im Editor egal, dort läuft niemand.
func _mark_ground_surface() -> void:
	GroundSurface.open_dirt = model.ground_style == "dirt"
	var list: Array = faces.get("faces", [])
	for f: Dictionary in list:
		if str(f.get("fill", "")) != "grass":
			continue
		var holes: Array = []
		for h: int in f["holes"]:
			holes.append((list[h] as Dictionary)["loop"])
		GroundSurface.mark_poly(f["loop"], GroundSurface.GRASS, holes)


func ground_at(x: float, z: float) -> float:
	return Terrain.ground_at(x, z)


## Dreiecke des offenen Bodens für die Gehweg-Navigation (FreeformNavigation.setup_sources)
func open_faces() -> PackedVector3Array:
	return FreeformGround.open_faces(ground_chunks)


## Unterkante eines Hauses = "top" seiner Hausfläche (TerrainConform.pads_of/conform: Gehweg-Oberkante vor der Tür,
## wie block_builder._house in der Rasterstadt die Eingangsseite nimmt). Kennt die Liste das Haus noch nicht (Editor
## baut es vor dem nächsten Angleichen), gilt die Oberkante des angeglichenen Geländes an der Türwand + Gehweghöhe.
func house_top(house: Dictionary) -> float:
	var pad: Variant = _pad_by_id.get(String(house.get("id", "")))
	if pad is Dictionary and (pad as Dictionary).has("top"):
		return float(pad["top"])
	var at := HouseBuilder.facade_point(house)
	return Terrain.height_at(at.x, at.y) + Config.SIDEWALK_HEIGHT


## Grundflächen der Häuser (wie CityBuilder.house_rects) – dort malt surface_paint nichts
func house_rects() -> Array:
	var rects: Array = []
	if interiors == null:
		return rects
	for entry in interiors.entries:
		if is_instance_valid(entry.body):
			var c: Vector3 = entry.body.global_position
			rects.append(Rect2(c.x - entry.size.x / 2.0, c.z - entry.size.z / 2.0, entry.size.x, entry.size.z).grow(0.1))
	return rects


## Punkte vor allen Haustüren (auch den weiteren Eingängen großer Häuser), aus den gebauten Häusern gelesen – dort
## steht die gewürfelte Türlage. Häuser des Modells, die (noch) nicht gebaut sind, mit der Mitte ihrer Türwand.
func door_points() -> PackedVector2Array:
	var result := PackedVector2Array()
	if model == null:
		return result
	var entry_of := {}
	if interiors != null:
		for entry in interiors.entries:
			entry_of[entry.body] = entry
	for id: String in _sorted_house_ids():
		var body: Variant = houses.bodies.get(id) if houses != null else null
		if body != null and is_instance_valid(body) and entry_of.has(body):
			var entry = entry_of[body]
			var c: Vector3 = (body as Node3D).global_position
			var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
			doors.append_array(entry.extra_doors)
			for door: Dictionary in doors:
				var n: Vector3 = door["normal"]
				var half := absf(n.dot(Vector3(entry.size.x, 0.0, entry.size.z))) / 2.0
				var spot := c + n * (half + 0.6) + n.cross(Vector3.UP) * float(door["offset"])
				result.append(Vector2(spot.x, spot.z))
		else:
			result.append(HouseBuilder.door_point(model.houses[id]))
	return result


# ==============================================================================
#  EINSTIEGE DES EDITORS (alles live, kein REBUILD auf freien Karten)
# ==============================================================================

## Anderes Modell übernehmen (Editor nach UNDO/REDO/ÖFFNEN: frisches CityModel aus data.city.layout). Alle Teile,
## die das Modell halten, müssen umgehängt werden – sonst läse die Ausstattung die Straßen-Seeds und das Nachbarraster
## der Häuser weiter aus dem alten Stand. activate() macht es zur laufenden Karte (CityModel.active, Viertel).
func set_model(new_model) -> void:
	model = new_model
	if dressing != null:
		dressing.model = new_model
	if GroundIndex.active != null:
		GroundIndex.active.model = new_model
	_grid_revision = -1   # Nachbarraster neu (das neue Modell kann dieselbe Revisionsnummer tragen)
	if new_model != null:
		new_model.activate()


## Neues rohes Gelände nach einem Pinselstrich (editor_terrain.values). Danach rebuild_roads(berührtes Rechteck).
func set_raw_terrain(values: PackedFloat32Array) -> void:
	raw_heights = values
	if not _has_relief(raw_heights):
		heights = PackedFloat32Array()
		Terrain.set_working_heights(Terrain.blank())
	elif heights.size() != raw_heights.size():
		heights = raw_heights.duplicate()


## Straßen im Rechteck dirty neu bauen: Geometrie (mit Zwischenspeicher je Element), Pflaster-Aufteilung,
## Geländeangleich, Flächenraster, Fahrbahn- und Pflasterkacheln, Boden, Ausstattung. Häuser, deren Unterkante sich
## mit dem Gelände verschoben hat, werden in id-Reihenfolge neu gebaut. Liefert die neuen Ausstattungs-Behälter
## (Laternen) – der Editor meldet sie mit light_culler.add_lights(node) an.
func rebuild_roads(dirty: Rect2) -> Array[Node]:
	if model == null:
		var none: Array[Node] = []
		return none
	begin_roads(dirty)
	return flush_roads()


## Läuft ein gestaffelter Neubau (siehe Kopf)?
func busy() -> bool:
	return not _job.is_empty()


## Schritt des laufenden Neubaus: "geometry", "faces" (das Logische), "mesh" (Kacheln in Häppchen), "ground" (Boden in
## Häppchen), "swap" (Boden- und Kacheltausch), "index" (Flächenraster), "finish" (Laternen) – "" ohne Auftrag
func job_stage() -> String:
	return String(_job.get("stage", ""))


## Straßen im Rechteck neu – als Auftrag (step_roads / flush_roads) samt Laternen. Läuft schon einer, wächst er um
## dirty und beginnt wieder bei der Geometrie (das Modell hat sich ja geändert).
func begin_roads(dirty: Rect2) -> void:
	if model == null:
		return
	if _job.is_empty():
		_job = {"rect": dirty, "dress": true, "parts": {}}
	else:
		_job["rect"] = (_job["rect"] as Rect2).merge(dirty)
		_job["dress"] = true
	_job["logic"] = true
	_job["index"] = true
	_job["stage"] = "geometry"
	_job.erase("mesh")


## Sichtbares im Rechteck neu (Kacheln, Boden, Flächenraster; dress: auch Laternen/Gullis) – nach dem aktuellen geo und
## faces (Häuser: RoadFaces.update_houses hat faces schon ersetzt). Ein laufender Auftrag wächst um rect.
func stage_visuals(rect: Rect2, dress := false) -> void:
	ensure_logic()
	var t := Time.get_ticks_usec()
	# Laternen meiden Häuser (road_geometry.place_walk_lamps, 2026-09-30): weicht die Ausstattung ab, kommt sie mit
	dress = dress or (dressing != null and dressing.pending(geo))
	if _job.is_empty():
		_job = {"rect": rect, "dress": dress, "parts": {}}
	else:
		_job["rect"] = (_job["rect"] as Rect2).merge(rect)
		_job["dress"] = bool(_job["dress"]) or dress
	_job["logic"] = false
	_job["index"] = true
	_job["mesh"] = mesher.stage_rect(geo, faces, _job["rect"])
	_job["stage"] = "mesh"
	_lap_job("mesher", t)


## Geometrie, Flächen und Hausflächen jetzt schon auf den neuen Stand (steht ein Auftrag noch davor)
func ensure_logic() -> void:
	while not _job.is_empty() and bool(_job.get("logic", false)):
		_step_logic()


## Flächenraster jetzt schon auf den neuen Stand (Häuser an die Straße rücken fragt Gehweg-Hinterkanten ab)
func ensure_index() -> void:
	ensure_logic()
	if _job.is_empty() or not bool(_job.get("index", false)):
		return
	var t := Time.get_ticks_usec()
	if GroundIndex.active != null:
		GroundIndex.active.rebuild_rect(geo, _job["rect"])
	_job["index"] = false
	_lap_job("index", t)


## Flächenraster schon jetzt, aber nur um near (Häuser an die Straße rücken: Gehweg-Hinterkanten in ihrer Nähe). Das
## ganze Rechteck des Auftrags folgt wie geplant im letzten Schritt – bis dahin ist das Raster außerhalb von near alt.
func ensure_index_near(near: Rect2) -> void:
	ensure_logic()
	if _job.is_empty() or not bool(_job.get("index", false)) or GroundIndex.active == null:
		return
	var t := Time.get_ticks_usec()
	GroundIndex.active.rebuild_rect(geo, near.intersection(_job["rect"]) if (_job["rect"] as Rect2).intersects(near) else near)
	_lap_job("index", t)


## Ein logischer Schritt des Auftrags: "geometry" (Geometrie, Hausflächen, Geländeangleich) oder "faces" (Pflaster-
## Aufteilung, Navigationsquellen, Kachel-Auftrag anlegen)
func _step_logic() -> void:
	var t := Time.get_ticks_usec()
	if String(_job["stage"]) == "geometry":
		geo = RoadGeometry.build(model, geo, true)   # Prüfliste erst am Ende (run_checks – liest nur die Problemliste)
		RoadGeometry.active = geo
		t = _lap_job("geometry", t)
		_refresh_pads()   # house_top: Tops aus dem Modell (auf Hügeln rechnet conform_rect sie gleich neu)
		if not heights.is_empty():
			var touched: Rect2 = TerrainConform.conform_rect(heights, raw_heights, model, geo, pads, _job["rect"])
			if touched.has_area():
				_job["rect"] = (_job["rect"] as Rect2).merge(touched)
			Terrain.set_working_heights(heights)
		_lap_job("conform", t)
		_job["stage"] = "faces"
		return
	faces = RoadFaces.build(geo, model, true)   # Laternen überall, wo Wege sind: erst im Ausstattungs-Bild (finish)
	_job["lamps"] = true
	t = _lap_job("faces", t)
	navigation.setup_sources(geo, faces, Callable(self, "open_faces"))
	_job["mesh"] = mesher.stage_rect(geo, faces, _job["rect"])
	_lap_job("mesher", t)
	_job["logic"] = false
	_job["stage"] = "mesh"


## Laufenden Neubau weiterrechnen (budget_usec je Aufruf, 0 = bis zum Ende). Liefert beim Abschluss die neuen
## Ausstattungs-Behälter (Array, evtl. leer), sonst null. Geometrie und Flächen sind je ein eigenes Bild.
func step_roads(budget_usec: int) -> Variant:
	var start := Time.get_ticks_usec()
	while not _job.is_empty():
		var t := Time.get_ticks_usec()
		var stage := String(_job["stage"])
		if stage == "geometry" or stage == "faces":
			_step_logic()
			if budget_usec > 0:
				return null
		elif stage == "mesh":
			var done: bool = mesher.stage_step(_job["mesh"], budget_usec)
			_lap_job("mesher", t)
			if not done:
				return null
			_job["stage"] = "ground"
			_job["ground"] = FreeformGround.stage_rect(ground_chunks, faces, _job["rect"])
			if budget_usec > 0 and Time.get_ticks_usec() - start >= budget_usec:
				return null
		elif stage == "ground":
			# Boden in Häppchen (die Knoten kommen erst beim Tausch)
			var done: bool = FreeformGround.stage_step(_job["ground"], ground_chunks, budget_usec)
			_lap_job("ground", t)
			if not done:
				return null
			_job["stage"] = "swap"
			# Tausch kostet selbst ein paar ms – nur weiter, wenn das Häppchen klein war
			if budget_usec > 0 and Time.get_ticks_usec() - start > budget_usec / 2:
				return null
		elif stage == "swap":
			FreeformGround.stage_commit(_job["ground"], ground_chunks, navigation.streets, fmats.open_ground)
			t = _lap_job("ground", t)
			mesher.stage_commit(_job["mesh"])
			_lap_job("mesher", t)
			_job["stage"] = "index"
			if budget_usec > 0:
				return null
		elif stage == "index":
			ensure_index()   # eigenes Bild: Raster (~20 ms auf 14 Strichen) und Laternen zusammen wären über dem Budget
			_job["stage"] = "finish"
			if budget_usec > 0:
				return null
		else:
			var rect: Rect2 = _job["rect"]
			var fresh: Array[Node] = []
			var lit_rect := rect   # samt Ausstattungskacheln außerhalb (Lichtverwaltung des Editors: invalidate)
			if bool(_job.get("lamps", false)):
				geo.place_walk_lamps(faces, model)   # ~5 ms (dead_end.json) – hier statt im ohnehin vollen Flächen-Bild
				t = _lap_job("lamps", t)
			if bool(_job["dress"]):
				fresh.append_array(dressing.rebuild_rect(root, navigation, geo, rect))
				if dressing.last_rect.has_area():
					lit_rect = rect.merge(dressing.last_rect)
			t = _lap_job("dressing", t)
			_rebuild_moved_houses(rect)
			_lap_job("houses_moved", t)
			last_job_rect = lit_rect
			last_job_parts = _job["parts"]
			_job = {}
			return fresh
	return null


## Laufenden Neubau sofort fertig rechnen; liefert die neuen Ausstattungs-Behälter
func flush_roads() -> Array[Node]:
	var fresh: Array[Node] = []
	while not _job.is_empty():
		var got: Variant = step_roads(0)
		if got is Array:
			fresh.append_array(got)
	return fresh


## Häuser, deren Unterkante sich mit dem Gelände verschoben hat, in id-Reihenfolge neu (nur Karten mit Hügeln)
func _rebuild_moved_houses(rect: Rect2) -> void:
	if heights.is_empty():
		return
	var moved := PackedStringArray()
	for id: String in _house_ids_in(rect.grow(4.0)):
		var body: Variant = houses.bodies.get(id)
		if body == null or not is_instance_valid(body):
			continue
		var base_y: float = (body as Node3D).global_position.y - _body_height(body) / 2.0
		if absf(base_y - house_top(model.houses[id])) > 0.01:
			moved.append(id)
	for id: String in moved:
		build_house(model.houses[id])


## Stoppuhr des Auftrags (wie _lap)
func _lap_job(key: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	if not _job.is_empty():
		var parts: Dictionary = _job["parts"]
		parts[key] = float(parts.get(key, 0.0)) + float(now - t) / 1000.0
	return now


## Ein Haus wurde im Modell angelegt, geändert oder gelöscht: Pflaster und Gelände unter altem und neuem Grundriss
## neu, dann das Haus und seine Nachbarschaft in id-Reihenfolge. Liefert wie rebuild_roads die neuen Behälter.
func house_changed(id: String) -> Array[Node]:
	var rect := Rect2()
	var body: Variant = houses.bodies.get(id) if houses != null else null
	if body != null and is_instance_valid(body):
		var c: Vector3 = (body as Node3D).global_position
		var entry_size := _body_size(body)
		rect = Rect2(c.x - entry_size.x / 2.0, c.z - entry_size.y / 2.0, entry_size.x, entry_size.y)
	if model != null and model.houses.has(id):
		var r := HouseBuilder.rect_of(model.houses[id])
		rect = r if not rect.has_area() else rect.merge(r)
	var fresh: Array[Node] = []
	if rect.has_area():
		rect = rect.grow(Terrain.PAD_APRON + Terrain.CELL)
		var surfaces := _rebuild_surfaces(rect)
		fresh.append_array(dressing.rebuild_rect(root, navigation, geo, surfaces))
	rebuild_neighbourhood(id)
	return fresh


## Haus bauen (oder ersetzen) – Unterkante aus house_top, Brandwände aus den Nachbarn im Modell
func build_house(h: Dictionary):
	var id := String(h.get("id", ""))
	var body = houses.build(navigation.sidewalks, h, house_top(h), _neighbour_rects(h))
	if body != null and model != null:
		_house_sigs[id] = model.signature("house", id)
	return body


func remove_house(id: String) -> void:
	if houses != null:
		houses.remove(id)
	_house_sigs.erase(id)


## Das Haus id und alle Häuser im Umkreis radius neu bauen – erst alle abreißen, dann in id-Reihenfolge bauen, damit
## die Editor-Ansicht dem Bau nach F5 entspricht (Werbemotive und Riesenwände hängen an den Nachbarn). Gibt es id im
## Modell nicht mehr, bleibt es abgerissen.
func rebuild_neighbourhood(id: String, radius := NEIGHBOURHOOD) -> void:
	if model == null or houses == null:
		return
	var center := Vector2.INF
	if model.houses.has(id):
		center = HouseBuilder.rect_of(model.houses[id]).get_center()
	else:
		var body: Variant = houses.bodies.get(id)
		if body != null and is_instance_valid(body):
			var p: Vector3 = (body as Node3D).global_position
			center = Vector2(p.x, p.z)
	remove_house(id)
	if center == Vector2.INF:
		return
	var ids: Array[String] = []
	for other: String in model.houses:
		var r := HouseBuilder.rect_of(model.houses[other])
		if r.grow(radius).has_point(center):
			ids.append(other)
	ids.sort()
	for other in ids:
		remove_house(other)
	for other in ids:
		build_house(model.houses[other])


## Häuser mit dem Modell abgleichen: gelöschte abreißen, neue und geänderte (Signatur) samt Nachbarschaft neu bauen.
## Liefert die ids, die neu gebaut wurden.
func sync_houses() -> PackedStringArray:
	var changed := PackedStringArray()
	if model == null or houses == null:
		return changed
	for id: String in houses.bodies.keys():
		if not model.houses.has(id):
			changed.append(id)
	for id: String in _sorted_house_ids():
		if not houses.bodies.has(id) or int(_house_sigs.get(id, 0)) != model.signature("house", id):
			changed.append(id)
	for id: String in changed:
		house_changed(id)
	return changed


# ==============================================================================
#  INTERN
# ==============================================================================

func _buildings():
	return _blocks.buildings()


## Geometrie, Flächen, Gelände, Raster, Netze und Boden im Rechteck neu – sofort (ohne Laternen); liefert das
## tatsächlich berührte Rechteck (das Angleichen des Geländes kann über dirty hinausreichen).
func _rebuild_surfaces(dirty: Rect2) -> Rect2:
	begin_roads(dirty)
	flush_roads()
	return last_job_rect




## Hausflächen aus dem Modell neu (die Tops rechnen conform/conform_rect danach in dieselben Wörterbücher). Auf
## flachen Karten ohne Höhen: alle Tops = Gehweghöhe, ohne die Straßenprofile zu rechnen.
func _refresh_pads() -> void:
	pads = TerrainConform.pads_of(model, geo, raw_heights if _has_relief(raw_heights) else PackedFloat32Array())
	_pad_by_id.clear()
	for pad: Dictionary in pads:
		_pad_by_id[String(pad.get("id", ""))] = pad


static func _has_relief(values: PackedFloat32Array) -> bool:
	for v in values:
		if absf(v) > 0.005:
			return true
	return false


func _sorted_house_ids() -> Array[String]:
	var ids: Array[String] = []
	if model == null:
		return ids
	for id: String in model.houses:
		ids.append(id)
	ids.sort()
	return ids


func _house_ids_in(rect: Rect2) -> Array[String]:
	var ids: Array[String] = []
	for id: String in _sorted_house_ids():
		if HouseBuilder.rect_of(model.houses[id]).intersects(rect):
			ids.append(id)
	return ids


## Rechtecke der Nachbarhäuser von h (für die Brandwände), über ein grobes Raster aus dem Modell
func _neighbour_rects(h: Dictionary) -> Array:
	if model == null:
		return []
	if _grid_revision != int(model.revision) or _house_grid.is_empty():
		_house_grid.clear()
		for id: String in model.houses:
			var r := HouseBuilder.rect_of(model.houses[id])
			for cell in _cells_of(r):
				if not _house_grid.has(cell):
					_house_grid[cell] = []
				_house_grid[cell].append(id)
		_grid_revision = int(model.revision)
	var own := String(h.get("id", ""))
	var area := HouseBuilder.rect_of(h).grow(HouseBuilder.PARTY_WALL + 0.1)
	var seen := {}
	var rects: Array = []
	for cell in _cells_of(area):
		for id: String in _house_grid.get(cell, []):
			if id == own or seen.has(id) or not model.houses.has(id):
				continue
			seen[id] = true
			var r := HouseBuilder.rect_of(model.houses[id])
			if r.intersects(area):
				rects.append(r)
	return rects


static func _cells_of(r: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cx in range(floori(r.position.x / HOUSE_CELL), floori(r.end.x / HOUSE_CELL) + 1):
		for cz in range(floori(r.position.y / HOUSE_CELL), floori(r.end.y / HOUSE_CELL) + 1):
			cells.append(Vector2i(cx, cz))
	return cells


## Maße eines gebauten Hauses aus seinem Eintrag in interiors (x, z) – ohne Eintrag 8 x 8
func _body_size(body: Node3D) -> Vector2:
	if interiors != null:
		for entry in interiors.entries:
			if entry.body == body:
				return Vector2(entry.size.x, entry.size.z)
	return Vector2(8.0, 8.0)


## Höhe des Hauptkörpers (Fassadenbox, Kind 0 von MeshFactory.static_box)
static func _body_height(body: Node3D) -> float:
	if body.get_child_count() > 0:
		var mesh := body.get_child(0) as MeshInstance3D
		if mesh != null and mesh.mesh is BoxMesh:
			return (mesh.mesh as BoxMesh).size.y
	return 0.0
