extends RefCounted
## city_builder.gd – Baut die Stadt: Boden, Häuserblöcke, Hochbrücke, Clutter, Dampf.
## Alles mit Kollision landet unter der CityNavigation, damit es ins NavMesh eingebacken wird.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const BlockBuilder = preload("res://scripts/world/block_builder.gd")
const StreetBuilder = preload("res://scripts/world/street_builder.gd")
const SteamVent = preload("res://scripts/effects/steam_vent.gd")
const BuildingInteriors = preload("res://scripts/world/building_interiors.gd")
const Districts = preload("res://scripts/data/districts.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const StreetWires = preload("res://scripts/world/street_wires.gd")
const DistrictLighting = preload("res://scripts/world/district_lighting.gd")
const LandmarkBuilder = preload("res://scripts/world/landmark_builder.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const TerrainBuilder = preload("res://scripts/world/terrain_builder.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“): Stand aus city.underground vor dem Blockbau – building_builder
## fragt ihn bei jedem register() (UndergroundPlan.basement_levels).
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")
## TUNNEL UND BRÜCKEN (Etappe 2): Zusatzdurchgang nach allen Häusern und _cover_streets, VOR Zebrastreifen, Möbeln, Werbung,
## Leitungen, Stromnetz und Bake – legt den Knoten Passages an (city_underground.gd) und schreibt die Bilanzzeile
## „UNDERGROUND: …“. Zieht nichts aus _ctx.rng: jedes Element würfelt mit eigenem Seed (Salze 9923/9929/9931).
const CityUnderground = preload("res://scripts/world/underground/city_underground.gd")
## STROMNETZ (Nutzer 2026-10-13): Hauskasten an jedem begehbaren Haus, ein Verteiler je Blockzelle – zuletzt im Stadtbau, VOR dem
## Backen der Navigation (der Verteiler wird ins Gehweg-Netz gestanzt), und nur im Spiel (physical_objects). Zieht keinen Würfel.
const PowerGrid = preload("res://scripts/world/power_grid.gd")
const Breaks = preload("res://scripts/world/breaks.gd")
## FREIE KARTE (Missionseditor, city.base == "freeform"): gezeichnete Straßen, frei gesetzte Häuser. Bewusst KEIN
## preload: Das Skript wird erst geladen, wenn eine solche Karte gebaut wird – ein Fehler in den neuen Modulen kann
## die Rasterstadt und alle Missionen darauf so nicht mitreißen.
const FREEFORM_BUILDER := "res://scripts/world/freeform/freeform_builder.gd"
const FREEFORM_BASE := "freeform"

## EIGENER WÜRFEL JE BLOCK (seit dem Missionseditor, 2026-09-27). Vorher zogen alle Blöcke nacheinander aus dem
## EINEN Stadt-Würfel – wer einen Block anders bebaute (anderer Typ, andere Höhe, andere Zahl von Zügen), verschob
## jedes danach gebaute Haus der ganzen Stadt. Jetzt würfelt jeder Block mit eigenem, aus seiner Lage gesätem
## Würfel: Eine Vorgabe im Editor ändert genau diesen Block. Dieselbe Technik wie Hof und Hinterhaus
## (block_builder: _ctx.rng tauschen und zurücksetzen – building_builder und advertising_builder lesen _ctx.rng
## bei jedem Aufruf neu). Belegte Salts siehe block_builder.SPLIT_SEED_OFFSET.
const BLOCK_SEED_SALT := 9733
## Litfaßsäule (r 0,68) und Automat (halbe Diagonale 0,63) weichen einem Kiosk, wenn ihr Fuß so nah (m) an seiner Grundfläche
## steht
const KIOSK_FURNITURE_CLEAR := 0.8

## Begehbare Gebäude (nach build() verfügbar): Agenten beobachten mit interiors.watch(...)
var interiors: BuildingInteriors

var streets: StreetBuilder
## Gebaute Wahrzeichen (nach build()): key -> {"info": Eintrag aus districts.gd, "center": Vector3, "hq_body": Körper oder null}
var landmarks := {}

## Eingriffe der Mission (mission_data.gd, Abschnitt "city") – vor build() setzen, leer = gewürfelte Stadt
var edits: Dictionary = {}
## Nach build(): Werkzeug, mit dem der Editor gesetzte Stücke sofort zeigt
var city_edits: CityEdits
## Original-Objekte der Mission PHYSIKALISCH bauen (vor build() setzen): Klassen aus swars_object_physics.gd, lose
## Kisten, Props, Laufflächen mit eigener Navigation (city_edits.gd). Nur das Spiel (main.gd) schaltet es ein – der
## Editor baut Objekte weiter als einfache Quaderkörper, die er verschieben und löschen kann.
var physical_objects := false
## Missions-ids der Objekte und Props, die sich im Spiel ändern (MissionData.dynamic_objects – vor build() setzen, nur
## main.gd): Sie backen kein festes Loch in die Navigation, sondern bekommen einen schaltbaren Durchgang (city_edits.gd).
## Leer (freies Spiel, Editor, Mission ohne solche Objekte) = Stadtbau genau wie bisher.
var dynamic_objects: Array[String] = []
## Gemalte Gras- und Wasserflächen (surface_paint.gd): Elternknoten und Kachel -> Knoten (der Editor baut einzelne neu)
var paint_root: Node3D
var paint_chunks := {}
## Nach build() einer FREIEN KARTE der FreeformBuilder (Straßenmodell, Geometrie, Häuser, Einstiege des Editors),
## auf der Rasterstadt null. Untypisiert, weil das Skript erst beim Bau geladen wird (siehe FREEFORM_BUILDER).
var freeform = null
## Nach build(): Register der Tunnel und Brücken (passages.gd, Knoten „Passages“ unter root) – in beiden Stadtarten gesetzt
## (die freie Karte setzt es in freeform_builder Schritt 9b). Untypisiert wie freeform.
var passages = null
## KELLEREINGÄNGE (Etappe 3): Orte (x/z) von allem, was die Mission hinstellt – Trupp, Figuren samt Streifenpunkten,
## Gegenstände, Zonen (MissionData.keep_clear_spots; vor build() setzen, nur main.gd). Automatische Kiosks halten davon
## UndergroundPlan.KIOSK_KEEP_CLEAR Abstand; Objekte und Props aus edits kommen ohnehin dazu (UndergroundPlan.city_spots).
var keep_clear := PackedVector2Array()

var _ctx: BuildContext
var _blocks: BlockBuilder


func _init(ctx: BuildContext) -> void:
	_ctx = ctx
	_blocks = BlockBuilder.new(ctx)
	streets = StreetBuilder.new(ctx)


## Baut die Stadt unter root und liefert die (noch ungebackene) Navigation zurück.
func build(root: Node3D) -> CityNavigation:
	# FREIE KARTE: eigener Bauweg. Er füllt dieselben Felder (interiors, streets, city_edits, paint_root,
	# paint_chunks) und liefert eine FreeformNavigation (Unterklasse von CityNavigation) zurück.
	if is_freeform(edits):
		var builder_script: GDScript = load(FREEFORM_BUILDER)
		freeform = builder_script.new(_ctx, self)
		_ctx.materials.grime_props = true   # Kleinteile der Stadt tragen Schmutztextur (siehe MaterialLibrary.grime_props)
		var free_navigation = freeform.build(root)
		_ctx.materials.grime_props = false
		DistrictDecay.publish(Config.half_blocks())   # Stadtteil-Karte der Verfalls-Shader (Viertel der freien Karte stehen jetzt fest)
		if Config.STREET_WIRES:
			StreetWires.build(root, interiors, _ctx.materials, _bridge_boxes())   # Stränge meiden die Brücken
		if physical_objects and free_navigation != null:
			PowerGrid.create(root, interiors, free_navigation.sidewalks, _ctx, Callable(self, "ground_at"), true)
			# PAUSEN (breaks.gd): der Planer steht, bevor sich die ersten Wachen, Passanten und Missionsfiguren anmelden
			Breaks.create(root)
		return free_navigation
	freeform = null
	passages = null
	# Rasterstadt: Reste einer freien Karte dürfen hier nichts mehr steuern. Session.release_all räumt sie ab, und
	# Terrain.set_from_city leert den Boden-Umweg ohnehin – laut melden, damit ein Leck trotzdem auffällt.
	if Terrain.ground_override.is_valid():
		push_error("CityBuilder: Rest einer freien Karte (Terrain.ground_override) vor dem Bau der Rasterstadt")
	var navigation := CityNavigation.new()
	root.add_child(navigation)
	_ctx.materials.grime_props = true   # Kleinteile der Stadt tragen Schmutztextur (siehe MaterialLibrary.grime_props)
	interiors = BuildingInteriors.new(_ctx, navigation)
	root.add_child(interiors)
	_ctx.interiors = interiors

	# GELÄNDE der Mission (terrain.gd) – vor allem anderen, jeder Bauer fragt Terrain.height_at
	Terrain.set_from_city(edits)
	SurfacePaint.set_from_city(edits)   # gemalte Gras-/Wasserflächen: Water.is_water fragt schon beim Bau danach
	if Terrain.active:
		# Boden als Höhenfeld-Netz in Kacheln (Fahrbahn folgt dem Hang)
		TerrainBuilder.build_ground(navigation.streets, _ctx.materials.ground, Config.LAYER_GROUND)
	else:
		# Boden (= Fahrbahn): Oberkante liegt exakt bei y = 0.
		navigation.streets.add_child(MeshFactory.static_box(
			"Ground",
			Vector3(Config.city_size(), 1.0, Config.city_size()),   # Testkarte (SW2_CITY_HALF): nur so groß wie die Blöcke
			Vector3(0.0, -0.5, 0.0),
			_ctx.materials.ground,
			Config.LAYER_GROUND
		))

	var half_blocks := Config.half_blocks()
	var landmark_builder := LandmarkBuilder.new(_ctx, _blocks.buildings())
	_blocks.overrides = CityEdits.block_overrides(edits)
	Districts.block_overrides = CityEdits.district_overrides(edits)
	StreetLayout.set_from_city(edits)
	UndergroundPlan.set_from_city(edits)   # Keller: Vorgaben der Mission + AUTO (vor dem ersten Haus)
	var city_rng := _ctx.rng
	for gx in range(-half_blocks, half_blocks + 1):
		for gz in range(-half_blocks, half_blocks + 1):
			_ctx.district = Districts.info(Districts.of_block(gx, gz))
			_ctx.rng = _block_rng(gx, gz)
			var landmark := Districts.landmark_at(gx, gz)
			if landmark.is_empty():
				_build_block(root, navigation, gx, gz)
			elif Vector2i(gx, gz) == landmark["block"]:
				if landmark.has("from"):
					# Kleinere Stadt (Districts.layout_for): Das umgezogene Wahrzeichen würfelt wie auf seinem alten Platz –
					# dieselbe Kaserne wie in der großen Stadt, nur weiter innen
					var from: Vector2i = landmark["from"]
					_ctx.rng = _block_rng(from.x, from.y)
				_build_landmark(root, navigation, landmark, landmark_builder)
			# übrige Blöcke eines Superblocks: nichts – die große Platte des Wahrzeichens deckt sie ab
	_ctx.rng = city_rng
	_ctx.district = {}
	# STADTTEIL-KARTE für die Verfalls-Shader (grime.gdshaderinc): jetzt, wo die Viertel der Mission (block_overrides) feststehen
	DistrictDecay.publish(half_blocks)
	_cover_streets(navigation)
	# TUNNEL UND BRÜCKEN: jetzt – alle Häuser stehen (samt Fassadendeko, gegen die Brücken geprüft werden), gestrichene Straßen
	# sind zu; Werbung, Leitungen und Stromnetz kommen danach und weichen den Brücken aus. Lange vor navigation.bake(): nichts
	# davon liegt unter einer Navigationswurzel (passages.gd), die Weltkarte bleibt, wie sie war.
	passages = CityUnderground.build(root, navigation, interiors, _ctx.materials, edits, _underground_context(navigation))

	streets.ground = Callable(self, "ground_at") if Terrain.active else Callable()
	streets.build_crosswalks(root, navigation)
	streets.build_skywalk(root, navigation.streets)
	streets.build_clutter(root, navigation.sidewalks)
	_build_steam_vents(root)
	_build_street_ads(root, navigation)
	# Kabelstränge zwischen den Häusern und Wäscheleinen über Straßen und Gassen (eigener Würfel, zieht nichts aus dem Stadt-RNG)
	if Config.STREET_WIRES:
		StreetWires.build(root, interiors, _ctx.materials, _bridge_boxes())   # Stränge meiden die Brücken
	# Straßenmöbel und Objekte der Mission: nach allem Gewürfelten (entfernt wird, was die Mission nicht will),
	# vor dem Backen der Navigation und vor dem Anmelden der Props
	city_edits = CityEdits.new(_ctx, streets, _blocks)
	city_edits.ground = Callable(self, "ground_at") if Terrain.active else Callable()
	city_edits.physical = physical_objects
	city_edits.dynamic = dynamic_objects
	city_edits.navigation = navigation
	if not edits.is_empty():
		city_edits.apply(root, navigation.sidewalks, edits)
	# GRAS UND WASSER der Mission: zuletzt, auf der fertigen Boden-Oberkante, nicht unter den begehbaren Häusern
	paint_root = Node3D.new()
	paint_root.name = "SurfacePaint"
	root.add_child(paint_root)
	paint_chunks = SurfacePaint.build(paint_root, _ctx.materials, house_rects())
	_ctx.materials.grime_props = false
	# STROMNETZ: nach allem, was auf Gehweg und Fassaden steht (Möbel, Automaten, Objekte der Mission) – die Kästen weichen ihnen aus
	if physical_objects:
		PowerGrid.create(root, interiors, navigation.sidewalks, _ctx, Callable(self, "ground_at"), false)
		# PAUSEN (breaks.gd, Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): der Planer steht,
		# bevor sich die ersten Wachen (faction_squads), Passanten und Missionsfiguren anmelden – nur im Spiel, wie das Stromnetz
		Breaks.create(root)
	return navigation


## Umgebung der Kiosk-Planung (UndergroundPlan.plan_grid): Navigation (feste Körper des Gehwegs, Blocktypen) und die Orte
## der Missionsdinge (keep_clear + Objekte/Props des Abschnitts city).
func _underground_context(navigation: CityNavigation) -> Dictionary:
	var spots := PackedVector2Array(keep_clear)
	spots.append_array(UndergroundPlan.city_spots(edits))
	return {"navigation": navigation, "keep_clear": spots}


## Kästen der Brücken (Passages.bridge_boxes) für die Leitungen – leer ohne Register. Die Bilanzzeile „UNDERGROUND: …“
## schreibt seit Etappe 2 city_underground.gd (genau eine je Stadtbau, auch auf der freien Karte).
func _bridge_boxes() -> Array:
	if passages == null or not is_instance_valid(passages):
		return []
	return passages.bridge_boxes()


## Ist dieser Missionsabschnitt "city" eine freie Karte? (Dieselbe Regel wie FreeformBuilder.wants.)
static func is_freeform(city: Dictionary) -> bool:
	return city.get("base") is String and String(city["base"]) == FREEFORM_BASE


## Grundflächen der begehbaren Häuser (x, z) – dort malt surface_paint.gd nichts
func house_rects() -> Array:
	var rects: Array = []
	if interiors == null:
		return rects
	for entry in interiors.entries:
		if is_instance_valid(entry.body):
			var c: Vector3 = entry.body.global_position
			rects.append(Rect2(c.x - entry.size.x / 2.0, c.z - entry.size.z / 2.0, entry.size.x, entry.size.z).grow(0.1))
	return rects


## GESTRICHENE STRASSEN (street_layout.gd): Gehwegplatte über die Fahrbahn zwischen den beiden Kreuzungen, dazu
## über jede Kreuzung, von der kein Abschnitt mehr abgeht. Dieselbe Technik wie die Platte eines Wahrzeichen-
## Superblocks – Recast backt die Oberseite als Gehweg, die Fahrbahn darunter ist zu, der Straßen-Shader
## darunter unsichtbar. Kein Würfelzug: die übrige Stadt bleibt, wie sie ist.
func _cover_streets(navigation: CityNavigation) -> void:
	if StreetLayout.removed.is_empty():
		return
	var y := Config.SIDEWALK_HEIGHT / 2.0
	# PLATZ-MATERIAL mit riesiger halber Kantenlänge: Der Gehweg-Shader zöge sonst im Blockraster Bordsteine –
	# auf einem Streifen zwischen zwei Blöcken wäre die ganze Fläche Bordstein. Mit plaza_half 5000 liegt die
	# Plattenkante außerhalb der Stadt: glattes Pflaster, ein Material je Pflasterton.
	var plaza := Vector2.ZERO
	var plaza_half := 5000.0
	for segment: String in StreetLayout.removed:
		var rect := StreetLayout.strip(segment)
		var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
		var pavement: Color = Districts.info(Districts.at_position(center)).get("pavement", Color(0.47, 0.46, 0.43))
		navigation.add_sidewalk("Sidewalk_street_%s" % segment.replace(":", "_"), center + Vector3(0.0, y, 0.0),
			Vector3(rect.size.x, Config.SIDEWALK_HEIGHT, rect.size.y), _ctx.materials.sidewalk_variant(pavement, plaza, plaza_half))
	var street := Config.BLOCK_SPACING - Config.SIDEWALK_SIZE
	for i in StreetLayout.line_count():
		for j in StreetLayout.line_count():
			var cell := Vector2i(i, j)
			if not StreetLayout.junction_closed(cell):
				continue
			var at := StreetLayout.junction(cell)
			if Districts.in_superblock(at):
				continue   # liegt schon unter der Platte eines Wahrzeichens
			var pavement: Color = Districts.info(Districts.at_position(at)).get("pavement", Color(0.47, 0.46, 0.43))
			navigation.add_sidewalk("Sidewalk_junction_%d_%d" % [i, j], at + Vector3(0.0, y, 0.0),
				Vector3(street, Config.SIDEWALK_HEIGHT, street), _ctx.materials.sidewalk_variant(pavement, plaza, plaza_half))


## Würfel des Blocks (gx, gz), gesät aus seiner Lage und dem Stadt-Seed (siehe BLOCK_SEED_SALT)
static func _block_rng(gx: int, gz: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(gx, BLOCK_SEED_SALT, gz)) ^ Config.CITY_SEED
	return rng


## Block-Werkzeug für den Editor (Vorschau eines Blocks, Bautypen)
func block_builder() -> BlockBuilder:
	return _blocks


## Werbung im Straßenraum: Himmels-Projektionen über Kreuzungen, Litfaßsäulen und Automaten auf Gehwegen.
func _build_street_ads(root: Node3D, navigation: CityNavigation) -> void:
	var rng := _ctx.rng
	var ads := _blocks.ads()
	for sx in StreetBuilder.street_lines():
		for sz in StreetBuilder.street_lines():
			if rng.randf() < 0.55 and not Districts.in_superblock(Vector3(sx, 0.0, sz)) 					and not StreetLayout.covered(Vector3(sx, 0.0, sz)):
				_ctx.district = Districts.info(Districts.at_position(Vector3(sx, 0.0, sz)))
				# Untergrenze 11,5 statt 10,0: Die Tafel ist bis zu 7,33 m hoch (advertising_builder.sky_ad,
				# Videoformat), ihre Unterkante lag damit bei 6,33 m – mitten auf der Flughöhe der Streife
				# (6,0 m Mitte, Oberkante bis 6,7 m), und sie hat keine Kollision, kann also weder vom
				# Flugnetz abgetastet noch ausgewichen werden. Jetzt hängt die tiefste Kante auf 7,84 m.
				# randf_range zieht immer genau EINE Zufallszahl – das Stadtbild bleibt bitgleich.
				var sky_at := Vector3(sx, rng.randf_range(11.5, 14.0) + Terrain.height_at(sx, sz), sz)
				var sky_first := root.get_child_count()
				ads.sky_ad(root, sky_at)
				DistrictLighting.dim_new(root, sky_first, sky_at, 0, _ctx.materials, _ctx.lights)   # arme Viertel: weniger Himmelswerbung

	var curb := Config.SIDEWALK_SIZE / 2.0
	var along_limit := curb - Config.CROSSWALK_OFFSET - Config.CROSSWALK_WIDTH - 1.5
	var half_blocks := Config.half_blocks()
	var door_spots := interiors.door_spots_by_block()
	# KELLEREINGÄNGE (Etappe 3): Litfaßsäule oder Automat in einem Kiosk wird NACH seinen Würfen weggelassen – gebaut (die
	# Würfe in ad_column/vending_machine fallen wie immer), dann gleich wieder abgehängt. Ein neu gewürfelter Platz verschöbe
	# jedes danach gebaute Stück der Stadt.
	var omitted := [0, 0]
	for gx in range(-half_blocks, half_blocks + 1):
		for gz in range(-half_blocks, half_blocks + 1):
			var center := Vector3(gx * Config.BLOCK_SPACING, Config.SIDEWALK_HEIGHT, gz * Config.BLOCK_SPACING)
			if not Districts.landmark_at(gx, gz).is_empty():
				continue  # Wahrzeichen gestalten ihren Platz selbst
			_ctx.district = Districts.info(Districts.of_block(gx, gz))
			var doors: PackedVector2Array = door_spots.get(Vector2i(gx, gz), PackedVector2Array())
			if rng.randf() < 0.7:
				var side: Vector3 = _ctx.pick(BlockBuilder.SIDES)
				var tangent := side.cross(Vector3.UP)
				var column_at := _on_ground(_beside_doors(center + side * (curb - 1.9), tangent, rng.randf_range(-along_limit, along_limit), along_limit, doors))
				var column_first := navigation.sidewalks.get_child_count()
				ads.ad_column(navigation.sidewalks, column_at)
				if UndergroundPlan.in_kiosk(Vector2(column_at.x, column_at.z), KIOSK_FURNITURE_CLEAR):
					_drop_new(navigation.sidewalks, column_first)
					omitted[0] += 1
				else:
					DistrictLighting.dim_new(navigation.sidewalks, column_first, column_at, 1, _ctx.materials, _ctx.lights)
			for i in rng.randi_range(1, 2):
				# Getränkeautomat direkt an der Hauswand, Front zur Straße
				var side: Vector3 = _ctx.pick(BlockBuilder.SIDES)
				var tangent := side.cross(Vector3.UP)
				var wall := curb - Config.SIDEWALK_SETBACK + 0.45
				var vending_at := _on_ground(_beside_doors(center + side * wall, tangent, rng.randf_range(-along_limit, along_limit), along_limit, doors))
				var vending_first := navigation.sidewalks.get_child_count()
				ads.vending_machine(navigation.sidewalks, vending_at, side)
				if UndergroundPlan.in_kiosk(Vector2(vending_at.x, vending_at.z), KIOSK_FURNITURE_CLEAR):
					_drop_new(navigation.sidewalks, vending_first)
					omitted[1] += 1
				else:
					DistrictLighting.dim_new(navigation.sidewalks, vending_first, vending_at, 2 + i, _ctx.materials, _ctx.lights)
	if not UndergroundPlan.kiosks.is_empty():
		print("UNDERGROUND KIOSK ROOM: omitted ad columns %d, vending machines %d" % [omitted[0], omitted[1]])


## Kinder von parent ab Index first abhängen (ein gerade gebautes Möbel, das einem Kiosk weicht). NIE free(): synchroner
## Render-Sync je Aufruf mitten im Stadtbau – remove_child + queue_free wie DistrictLighting.dim_new.
static func _drop_new(parent: Node, first: int) -> void:
	for node: Node in parent.get_children().slice(first):
		parent.remove_child(node)
		node.queue_free()


## Punkt auf die Boden-Oberkante setzen (nur mit Gelände; sonst bleibt er, wie er ist)
func _on_ground(p: Vector3) -> Vector3:
	if Terrain.active:
		p.y = ground_at(p.x, p.z)
	return p


## Straßenmöbel neben die Haustüren rücken. Der Platz entlang der Blockseite ist gewürfelt (t); läge das Möbel
## vor einer Tür, wandert es in Stufen zur Seite, bis DOOR_CLEAR frei ist. Der Wurf selbst bleibt stehen – nur
## sein Ergebnis ändert sich, sonst verschöbe sich die ganze Stadt. Gemessen vorher: 31 von 2197 Türen standen
## hinter einem Automaten oder einer Litfaßsäule.
func _beside_doors(base: Vector3, tangent: Vector3, t: float, limit: float, doors: PackedVector2Array) -> Vector3:
	const DOOR_CLEAR := 2.2
	const STEP := 1.6
	if doors.is_empty():
		return base + tangent * t
	for i in 9:
		var shift := STEP * float((i + 1) / 2) * (-1.0 if i % 2 == 0 else 1.0)
		var at := clampf(t + shift, -limit, limit)
		var spot := base + tangent * at
		var free := true
		for door in doors:
			if Vector2(spot.x - door.x, spot.z - door.y).length() < DOOR_CLEAR:
				free = false
				break
		if free:
			return spot
	return base + tangent * t


## Wahrzeichen: eine Gehweg-Platte über den ganzen Platz (bei Superblöcken samt der entfallenen Straßen), Laternen
## an den Ecken, das Bauwerk selbst und sein Name als große Leuchtschrift darüber.
func _build_landmark(root: Node3D, navigation: CityNavigation, landmark: Dictionary, builder: LandmarkBuilder) -> void:
	var center := Districts.landmark_center(landmark)
	center.y = Terrain.height_at(center.x, center.z)   # unter Wahrzeichen ist das Gelände eben (terrain.flatten_landmarks)
	var slab := Districts.landmark_slab(landmark)
	var pavement: Color = _ctx.district.get("pavement", Color(0.47, 0.46, 0.43))
	navigation.add_sidewalk("Sidewalk_%s" % landmark["key"], center + Vector3(0.0, Config.SIDEWALK_HEIGHT / 2.0, 0.0),
		Vector3(slab, Config.SIDEWALK_HEIGHT, slab), _ctx.materials.sidewalk_variant(pavement, Vector2(center.x, center.z), slab / 2.0))
	var corner := slab / 2.0 - 0.4
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			streets.build_street_light(root, center + Vector3(sx * corner, Config.SIDEWALK_HEIGHT, sz * corner))
	var lot := slab - 2.0 * Config.SIDEWALK_SETBACK
	var first_new := navigation.sidewalks.get_child_count()
	var result: Dictionary = builder.build(landmark, navigation.sidewalks, center + Vector3(0.0, Config.SIDEWALK_HEIGHT, 0.0), lot)
	# alles, was das Wahrzeichen angelegt hat, wird in der Röntgen-Ansicht wie ein Gebäude durchsichtig
	for i in range(first_new, navigation.sidewalks.get_child_count()):
		navigation.sidewalks.get_child(i).add_to_group("xray_buildings")
	landmarks[landmark["key"]] = {"info": landmark, "center": center, "hq_body": result.get("hq_body")}

	# Name als Leuchtschrift hoch über dem Bauwerk – Orientierung aus der Ferne
	var color: Color = _ctx.district.get("map_color", Color.WHITE)
	var label := Label3D.new()
	label.name = "LandmarkName_%s" % landmark["key"]
	label.text = landmark["name"]
	label.font_size = 96
	label.pixel_size = 0.016 if String(landmark["name"]).length() > 14 else 0.022
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color.lightened(0.35)
	label.outline_size = 24
	label.outline_modulate = Color(color.r * 0.15, color.g * 0.15, color.b * 0.15, 0.9)
	label.position = center + Vector3(0.0, float(result.get("label_height", 16.0)) + 3.0, 0.0)
	label.set_meta("keep_visible", true)  # Sichtweiten (level_of_detail.gd) gelten hier nicht
	root.add_child(label)


## Ein Häuserblock: Bürgersteig, Laternen an zwei Ecken, Bebauung durch den BlockBuilder.
func _build_block(root: Node3D, navigation: CityNavigation, gx: int, gz: int) -> void:
	var center := Vector3(gx * Config.BLOCK_SPACING, 0.0, gz * Config.BLOCK_SPACING)
	var pavement: Material = _ctx.materials.sidewalk_variant(_ctx.district.get("pavement", Color(0.47, 0.46, 0.43)))

	# GELÄNDE: Die Gehwegplatte entsteht erst NACH der Bebauung – sie wird unter jedem Haus auf dessen Fläche eingeebnet
	# (block_builder.surface_at). Ohne Gelände wie immer vorher (die Reihenfolge der Kinder ist ohne Bedeutung, gewürfelt
	# wird in beiden Fällen in derselben Reihenfolge: Laternen, dann Bebauung).
	if not Terrain.active:
		navigation.add_sidewalk(
			"Sidewalk_%d_%d" % [gx, gz],
			center + Vector3(0.0, Config.SIDEWALK_HEIGHT / 2.0, 0.0),
			Vector3(Config.SIDEWALK_SIZE, Config.SIDEWALK_HEIGHT, Config.SIDEWALK_SIZE),
			pavement
		)
	var first_light := root.get_child_count()

	# Laternen ringsum im festen Abstand (Config.STREET_LIGHT_SPACING) statt zwei an den Ecken:
	# Bei 60-m-Blöcken lägen zwei Laternen 60 m auseinander und die halbe Straße im Dunkeln.
	var corner := Config.SIDEWALK_SIZE / 2.0 - 0.4
	var steps := maxi(1, int(round(Config.SIDEWALK_SIZE / Config.STREET_LIGHT_SPACING)))
	for i in steps:
		var t := -corner + 2.0 * corner * (float(i) + 0.5) / float(steps)
		for s: float in [-1.0, 1.0]:
			streets.build_street_light(root, center + Vector3(s * corner, Config.SIDEWALK_HEIGHT, t))
			streets.build_street_light(root, center + Vector3(t, Config.SIDEWALK_HEIGHT, s * corner))

	_blocks.build(navigation.sidewalks, gx, gz)
	if Terrain.active:
		var cuts := _pad_cuts(Vector2i(gx, gz))
		navigation.add_sidewalk("Sidewalk_%d_%d" % [gx, gz],
			center + Vector3(0.0, Config.SIDEWALK_HEIGHT / 2.0, 0.0),
			Vector3(Config.SIDEWALK_SIZE, Config.SIDEWALK_HEIGHT, Config.SIDEWALK_SIZE),
			pavement, Callable(_blocks, "surface_at"), cuts[0], cuts[1])
		for i in range(first_light, root.get_child_count()):
			var lamp := root.get_child(i) as Node3D
			if lamp != null and lamp.is_in_group("street_lights"):
				lamp.position.y = _blocks.surface_at(lamp.position.x, lamp.position.z)


## Stützstellen der Gehwegplatte eines Blocks: Kanten jeder Hausfläche, Rampen-Mitte und Rampen-Ende. Nur so liegt
## die Platte unter den Häusern exakt eben und die Rampe hat ihre S-Form statt einer Knickkante im 3-m-Raster.
func _pad_cuts(cell: Vector2i) -> Array:
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	var apron := BlockBuilder.PAD_APRON
	for pad: Dictionary in _blocks.pads_of(cell):
		var r: Rect2 = pad["rect"]
		for off: float in [0.0, apron * 0.5, apron]:
			xs.append_array(PackedFloat32Array([r.position.x - off, r.end.x + off]))
			zs.append_array(PackedFloat32Array([r.position.y - off, r.end.y + off]))
	# Bordstein-Streifen (Terrain.curb_keep, 2026-09-30): Grenze des Streifens, Mitte und Ende der Rampe zur Hausflucht.
	# Ohne eigene Stützstellen spannte bei zurückgesetzten Häusern ein Dreieck vom Streifen bis zur Hausfläche, und der
	# Streifen wäre wieder so steil wie die Rampe.
	var middle := Vector2(cell) * Config.BLOCK_SPACING
	for inset: float in [Terrain.CURB_STRIP, Terrain.CURB_STRIP + Terrain.CURB_FADE * 0.5, Terrain.CURB_STRIP + Terrain.CURB_FADE]:
		var e := Config.SIDEWALK_SIZE / 2.0 - inset
		xs.append_array(PackedFloat32Array([middle.x - e, middle.x + e]))
		zs.append_array(PackedFloat32Array([middle.y - e, middle.y + e]))
	return [xs, zs]


## Boden-Oberkante an (x, z) für alles, was nach den Blöcken entsteht: auf einem Block die Gehwegplatte (samt
## eingeebneter Hausflächen), sonst die Fahrbahn. Ohne Gelände 0 bzw. Gehweghöhe wie bisher.
func ground_at(x: float, z: float) -> float:
	if freeform != null:
		return Terrain.ground_at(x, z)   # freie Karte: Flächenraster der gezeichneten Straßen (Terrain.ground_override)
	if not Terrain.active:
		var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
		var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
		var half := Config.SIDEWALK_SIZE / 2.0
		return Config.SIDEWALK_HEIGHT if absf(x - bx) <= half and absf(z - bz) <= half else 0.0
	return Terrain.ground_at(x, z)


## Dampfende Gullis an zufälligen Stellen auf den Straßen.
func _build_steam_vents(root: Node3D) -> void:
	var rng := _ctx.rng
	var half_blocks := Config.half_blocks()
	for i in Config.scaled(Config.STEAM_VENT_COUNT):   # dampfen IMMER – kleinere Stadt einer Mission, weniger Gullis
		var line := (rng.randi_range(-half_blocks, half_blocks - 1) + 0.5) * Config.BLOCK_SPACING
		var along := rng.randf_range(-Config.city_size() / 2.0 + 3.0, Config.city_size() / 2.0 - 3.0)
		var pos := Vector3(line, 0.0, along) if rng.randf() < 0.5 else Vector3(along, 0.0, line)
		if Districts.in_superblock(pos) or StreetLayout.covered(pos):
			continue  # dort liegt keine Straße mehr
		pos.y = Terrain.height_at(pos.x, pos.z)
		SteamVent.build(root, pos, _ctx.materials)
