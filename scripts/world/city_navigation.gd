extends Node3D
## city_navigation.gd – Navigation der Stadt, aufgeteilt in drei Regionen:
##   sidewalks  – Gehwege, Plätze, Höfe, Gassen (gebacken aus Bürgersteigen, Gebäuden, Clutter)
##   crosswalks – Zebrastreifen (Rechtecke direkt als NavMesh-Polygone, kein Backen nötig)
##   streets    – Fahrbahn (gebacken aus dem Boden, Bürgersteige werden ausgestanzt)
## Dazu je begehbares Original-Objekt der Mission (Brücke, Rampe, Deck) eine eigene Region DeckNavigation_n mit
## eigenem Layer-Bit (add_deck), im Rahmen des Objekts gebacken und über NavigationLink3D mit dem Boden verbunden.
## Dazu je beweglichem/erscheinendem Missionsobjekt (Tor, Barrikade) ein DURCHGANG PassageNavigation_n mit eigenem
## Layer-Bit (add_passage): ein Polygon in seiner ausgesparten Grundfläche, auf- und zugeschaltet nur über das Bit.
## Über Navigation-Layer wird gesteuert, wer wo laufen darf:
##   Passanten: nur NAV_LAYER_WALKWAY (Gehwege + Zebrastreifen)
##   Agenten:   Config.NAV_LAYERS_FREE = NAV_LAYER_ROAD | NAV_LAYER_INTERIOR (überall: Die Gehweg-Region trägt WALKWAY UND
##              ROAD, die Zebrastreifen nur WALKWAY – für Agenten und Gefolge gibt es die Zebra-Polygone nicht, siehe unten)
##   Beide zusätzlich die Bits der noch stehenden Objekte (object_layers) – ein zerstörtes verliert sein Bit – und
##   die Bits der gerade OFFENEN Durchgänge.
##
## ZEBRASTREIFEN NUR FÜR FIGUREN OHNE FAHRBAHN (2026-11-15, Nutzer: „untersuche die wegfindung an zebrastreifen. mindetsens
## einer der agents bleibt dran hängen“). Das Zebra-Polygon liegt ÜBER der Fahrbahn-Region (dieselbe Fläche, y 0,25 statt 0,5)
## und hängt nur an seinen beiden kurzen Enden an Gehweg und Fahrbahn. Wer beide Ebenen hatte (Agenten, Gefolge) und auf
## einem Zebrastreifen einen Weg suchte, startete auf dem Zebra-Polygon (es liegt näher an den Füßen als das Fahrbahnnetz)
## und kam von dort nur über ein ENDE des Streifens weiter. Gemessen an allen 116 Zebrastreifen von Free Roam, Mitte des
## Streifens -> 6 m die Fahrbahn entlang: Weg im Median 14,2 m (2,37fach), erster Schritt in 228 von 232 Fällen WEG vom Ziel.
## Die Folgenden der Marschkolonne bekommen alle 0,2 s ein neues Ziel (march_column.TICK) und damit alle 0,2 s diesen Weg von
## vorn: Sie pendelten am Streifenende (Bordstein an der Kreuzungsecke), der Führende wartete, der Trupp stand – auch ganz
## ohne Verkehr (Gegenlauf ohne Wagen: gleich viele Hänger). Jetzt trägt die Gehweg-Region auch das Fahrbahn-Bit, und wer
## überall laufen darf, bekommt NAV_LAYERS_FREE ohne WALKWAY: Gehweg, Fahrbahn und Häuser wie bisher, nur die Zebra-Polygone
## sieht er nicht mehr (die Fahrbahn darunter trägt ihn ohnehin). Dieselbe Probe danach: 6,0 m, 0 von 232 weg vom Ziel.
## Passanten (nur WALKWAY) laufen unverändert. KEIN Netz wurde umgebaut – nur das Ebenen-Bit einer Region und die Ebenen der
## Figuren, die überall laufen dürfen (squad.gd, followers.gd, pedestrian.gd). Kostet keine Rechenzeit.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const TerrainBuilder = preload("res://scripts/world/terrain_builder.gd")

## Regionen verbinden sich über nahe Kanten. Die Gehweg-Kante liegt durch den Agenten-Radius
## ~0.5 m hinter dem Bordstein und etwas höher -> Standardwert 0.25 m reicht nicht.
const READY_TOLERANCE := 0.1        # so genau muss die Karte den Probepunkt wiedergeben
const READY_MAX_ITERATIONS := 120   # Notbremse: danach wird auch ohne saubere Antwort losgelegt
const EDGE_CONNECTION_MARGIN := 1.0
const CROSSWALK_NAV_HEIGHT := 0.25  # auf dem 0.25-m-Raster, zwischen Fahrbahn und Gehweg
const SAMPLE_COUNT := 4000          # Stichproben für random_point_near (etwa 18 je Block bei 15 x 15)
## BACKRASTER von Recast (nur _make_baked_region). Hängt an der Stadtgröße: Bei 990 m Kantenlänge und
## 0,25 m wären es 3960 x 3960 = 15,7 Millionen Spalten, daran ist das Backen abgestürzt.
## NICHT zu verwechseln mit dem Raster der KARTE (MAP_CELL) – diese Verwechslung hat die Navigation
## der ganzen Stadt lahmgelegt.
const NAV_CELL := 0.5
## Raster der Navigationskarte. Godots Vorgabe; sie wird NICHT umgestellt, weil die Regionen beim
## Backen längst eingehängt sind. Die fertigen Polygonregionen richten sich danach.
const MAP_CELL := 0.25

## BEGEHBARE ORIGINAL-OBJEKTE (city_edits.gd, swars_object_decks.gd). Ihre Körper stehen in dieser Gruppe und liegen
## NUR während des Recast-Backens von Gehweg und Fahrbahn auf Layer 0: Das Deck gehört nicht in die Boden-Navigation –
## ein Gehweg-Polygon auf der Brücke wäre nie mehr abschaltbar, denn die Weltkarte wird nach dem Laden nicht mehr
## angefasst. Das Deck bekommt seine eigene Region (_bake_deck). Danach haben die Körper ihre Layer zurück.
const NAV_EXCLUDE_GROUP := "nav_bake_exclude"
## Stanz-Hindernisse, die nur das eine Backen brauchen (Boden unter niedrigen Decks und Pfeilern, Objekte auf der
## Fahrbahn, Inseln auf Objekt-Oberseiten). bake() gibt sie danach frei – im Navigationsserver liefen sie sonst mit.
const BAKE_TEMP_GROUP := "nav_bake_temp"
const DECK_CELL := 0.5          # Raster der Deckhöhen-Tabelle (deck_height_at, in_dead_deck), Weltmeter
const DECK_NEAR_Y := 1.5        # so nah (senkrecht) muss die Deckhöhe an der Frage liegen: Brücke oder Straße darunter?
const DECK_SEAM := 0.6          # Naht: so weit reicht der Backraum eines Decks ins Nachbardeck (siehe _bake_deck)
const DECK_REGION_MIN := 8.0    # Mini-Inseln verwerfen: ZELLEN, quadriert – 8 x 0,25 m = 2 m, also rund 4 m²
const DECK_AABB_UP := 3.0       # Backraum über dem Deck: Geländer, Dach, Deck darüber (Kopfhöhe agent_height 2,0)
const DECK_AABB_DOWN := 1.0     # und darunter (Rampenfuß, leicht durchhängende Teile)
## FAHRBAHNKANTE AM HANG (2026-09-30, nur mit Gelände): Unter den Blöcken taucht die Fahrbahn ab (TerrainBuilder.BLOCK_DIVE;
## damals ab 6 m innerhalb des Bordsteins, seit dem Straßenumbau 2026-10-21 ab TerrainBuilder.DIVE_MARGIN = 0,1 m innerhalb,
## auf eigenen Stützlinien an der Bordsteinkante – TerrainBuilder.support_lines). Das steile Stück bis zur Bordsteinlinie ist für Recast unbegehbar, und die Erosion
## um den Figurenradius nahm der Fahrbahn daneben ihre erste Zellreihe: ihre Kante lag bis 0,5 m VOR dem Bordstein, die
## Gehwegkante 0,5 m dahinter – 1,0 m waagerecht plus Höhe, über EDGE_CONNECTION_MARGIN, der Übergang Gehweg–Fahrbahn
## fehlte. (Die flache Stadt hat einen durchgehenden Boden-Quader, dort stanzt das Hindernis nach der Erosion exakt am
## Bordstein.) Deshalb backt die Fahrbahn je Gehwegplatte einen Streifen dieser Breite in Fahrbahnhöhe innen am
## Bordstein mit: Er hält die Erosion von der Kante fern und liegt ganz unter dem Stanz-Hindernis der Platte – im
## fertigen Netz bleibt von ihm nichts übrig. Gemessen auf der Hügelkarte (10 m, sigma 22 m, kleine Karte), Ausschnitt
## neu gebacken: ohne Streifen lag die Kante an 5 von 17 Stellen je Bordstein am Bordstein (im Mittel 0,27 m davor, auf
## flachen und steilen Stücken gleich), mit Streifen an 17 von 17. Direkte Übergänge Fahrbahn <-> Gehweg (Weg < 6 m)
## vorher 297 von 640 Ringpunkten, nachher 713 von 715.
const CURB_BAKE_STRIP := 1.0
## FASSADENABSTAND DER GEHWEG-KANTE (2026-10-01, Nutzerwunsch „Squads sollen zusammen laufen“ – ein Fraktionsmitglied stand
## über Minuten still, 15–25 m hinter seinem Trupp). URSACHE, gemessen: Das Stanz-Hindernis eines Hauses
## (building_builder._add_nav_carving, carve_navigation_mesh) schneidet das Gehweg-Netz EXAKT an der Grundrisslinie, ohne
## Agentenradius – und die Wände des Erdgeschosses (Quader der Fassade, 0,3 m dick, Außenfläche genau auf der Grundrisslinie)
## kommen erst nach dem Backen hinzu. Dazu vereinfacht Recast die Kontur um bis zu edge_max_error (Vorgabe 1,3 m!). Die
## Netzkante liegt also AUF oder sogar in der Fassade, und der Weg läuft an jeder Hausecke und jedem Türpfosten mit Abstand
## <= 0 daran vorbei: Eine Kapsel mit Radius 0,35 stößt dort senkrecht gegen die Stirnfläche der Wand (Kontaktnormale
## waagerecht, RVO-Geschwindigkeit = Wunsch, tatsächliche Geschwindigkeit 0) und kommt ohne fremde Hilfe nie vorbei – und die
## fremde Hilfe (walker._watch_jam) hungert, weil sich alle Verklemmten ihr gemeinsames Budget (JAM_RATE) teilen.
## Gemessen (SW2_CITY_HALF=2, 60 Fraktionsmitglieder mit zufälligen Gehweg-Zielen 30–90 m, 60 s Spielzeit, ohne Start in
## Häusern): Mitglieder mit > 15 s Stillstand an Hausecken: 13 (Netz wie vorher) -> 7 (Hindernis +0,5 m) -> 1 (+0,5 m und
## edge_max_error 0,6) -> 1 (+0,8 m und 0,6; Rest: eine Kübelinsel, kein Eckenfall). Gehweg-Polygone 1545 / 971 / 2319 / 1296.
## Darum wird das Hindernis fürs Backen um FACADE_CLEARANCE nach außen vergrößert (Agentenradius 0,35 + Rasterfehler) und das
## Gehweg-Netz mit SIDEWALK_EDGE_ERROR vereinfacht: Die Gehwegkante liegt >= 0,5 m VOR der Fassade. Der Türdurchgang endet
## bei building_interiors.NAV_INSET (Fassade + 0,5): Die 0,3 m bis zur Netzkante überbrückt EDGE_CONNECTION_MARGIN (1,0).
## TÜREN (gemessen 2026-10-01, Weg von 2 m vor der Tür bis zur Tür, Ende höchstens 0,6 m daneben): Rasterkarte SW2_CITY_HALF=2:
## 1 von 228 Türen ohne Gehweg-Anschluss (Building_95, ein 1,1 m dicker Mast mitten vor der Tür) – genauso im alten Netz
## (dort endete der Weg 1,46 m neben der Tür und zählte nur bei einer Messlatte von 1,5 m als erreicht). Volle Karte: 4 von
## 1908, alt wie neu. Gehweg-Polygone volle Karte 13.689 -> 13.002, Backzeit 2,6–2,9 s -> 2,5 s. Ein Türvorplatz (Hindernis vor
## den Durchgängen nicht vergrößert, Rest in Rechtecken) wurde gemessen und verworfen: 22.211 Polygone, 3,1–3,3 s, und von der
## Zentrale aus erreichbare Türen 976 statt 1144 (alt) bzw. 1154 (ohne Vorplatz) – ohne Gewinn bei den Türen.
const FACADE_CLEARANCE := 0.8
const SIDEWALK_EDGE_ERROR := 0.6

var sidewalks: NavigationRegion3D
var streets: NavigationRegion3D
var crosswalks: NavigationRegion3D
## ERDGESCHOSSE begehbarer Gebäude (nur Agenten): EINE REGION JE BLOCK, nicht eine für die ganze Stadt.
## Gemessen: Das Netz der einen gemeinsamen Region (7.420 Polygone) auszutauschen kostete 4,6 SEKUNDEN
## Neuabgleich – und getauscht wird, sobald sich ein Erdgeschoss ändert: beim Einsturz eines Hauses
## (remove_interior_area) und, seit die Möbel aus der Navigation ausgespart werden, beim ersten Betreten
## (set_building_floor). Eine Blockregion hat ein paar Dutzend Polygone, ihr Tausch kostet fast nichts.
## Je Gebäude merkt sich der Block dessen Polygone, damit eines ersetzt werden kann, ohne die anderen anzufassen.
var _interior_blocks := {}   # Vector2i (Block) -> {"region": NavigationRegion3D, "buildings": {int: {"center", "polygons"}}}
var _interior_polygons := 0  # Summe über alle Blockregionen (Fingerabdruck in bake())
var _baked := false          # erst bake() gibt den Regionen ihre Netze (vorher entsteht die Stadt noch)
## Türdurchgänge ALLER begehbaren Häuser (Haupt- und Zusatztüren). EIGENE Region, absichtlich:
## Innerhalb EINER Region verbindet Godot Polygone nur über identische Kanten, ein Durchgang mitten an der
## langen Innenkante wäre ein T-Stoß und bliebe unverbunden. ZWISCHEN Regionen gilt dagegen der
## Kantenabstand (EDGE_CONNECTION_MARGIN) – genau so hängen auch die Zebrastreifen am Gehweg.
var door_passages: NavigationRegion3D

var _crosswalk_mesh := NavigationMesh.new()
var _door_mesh := NavigationMesh.new()
var _curb_strips := PackedVector3Array()   # Dreiecke der Bordstein-Streifen (CURB_BAKE_STRIP), nur bis zum Backen
var _bake_iteration := -1  # Map-Iteration zum Zeitpunkt des Backens
var _ready := false        # is_ready() einmal wahr -> bleibt wahr (wird von jeder Figur jeden Tick gefragt)
var _probe := Vector3.ZERO # Probepunkt aus der Gehweg-Region, mit dem die KARTE geprüft wird
var _probe_frame := -1     # in diesem Physik-Frame wurde der Probepunkt schon gefragt
var _samples := {}         # Vector2i (Block) -> Array[Vector3]: Stichproben für random_point_near

## BEGEHBARE ORIGINAL-OBJEKTE, Index = Rückgabe von add_deck (city_edits merkt ihn sich in meta "swo".deck).
## Je Eintrag: deck/solid (Welt-Dreiecke), xform (Drehung + Lage, ohne Maßstab), feet ([Boden, Deck] je Zugang),
## routed (eigene Wege; Gleise nur Nachschlagen), alive, aabb (Welt, ganzes Objekt), cells (Vector2i -> Deckhöhe),
## region, links, bit, polygons.
var _decks: Array[Dictionary] = []
var _dead_decks: Array[int] = []   # zerstörte Decks: in_dead_deck/click_fix schauen nur hier nach
## Nav-Bits aller noch stehenden bzw. schon zerstörten begehbaren Objekte – dazu die offenen bzw. geschlossenen
## Durchgänge (add_passage) und die versteckten Decks (set_deck_alive). NUR LESEN: walker.gd und followers.gd holen
## sich ihre Layer über object_layers(); ändern dürfen sie nur kill_deck, set_deck_alive und set_passage_open.
var live_object_bits := 0
var dead_object_bits := 0
var _slot := 0                     # nächstes freie Objekt-Bit (0 .. NAV_OBJECT_SLOTS - 1)
var _shared_warned := false        # Überlauf-Warnung nur einmal je Stadt
var _deck_links := 0               # Zugänge (NavigationLink3D) über alle Decks – fürs Protokoll
## DURCHGÄNGE beweglicher Missionsobjekte, Index = Rückgabe von add_passage (city_edits merkt ihn in meta "swo".passage).
## Je Eintrag: region (Kind der CityNavigation), mesh (erst in bake() zugewiesen), bit, open.
var _passages: Array[Dictionary] = []
var _passage_warned := false       # "kein Bit mehr frei" nur einmal je Stadt


func _init() -> void:
	name = "CityNavigation"
	# Gehweg: WALKWAY (Passanten) UND ROAD (Agenten und Gefolge, Config.NAV_LAYERS_FREE) – siehe Kopf, ZEBRASTREIFEN NUR FÜR
	# FIGUREN OHNE FAHRBAHN. Die Zebrastreifen unten bleiben allein auf WALKWAY.
	sidewalks = _make_baked_region("SidewalkNavigation", Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD)
	streets = _make_baked_region("StreetNavigation", Config.NAV_LAYER_ROAD)
	crosswalks = _make_polygon_region("CrosswalkNavigation", Config.NAV_LAYER_WALKWAY, _crosswalk_mesh)
	door_passages = _make_polygon_region("DoorPassageNavigation", Config.NAV_LAYER_INTERIOR, _door_mesh)
	add_child(sidewalks)
	add_child(streets)
	add_child(crosswalks)
	add_child(door_passages)


## Region für direkt gesetzte Polygone (Zebrastreifen, Innenräume) – das Mesh wird erst in bake() zugewiesen.
func _make_polygon_region(region_name: String, layers: int, mesh: NavigationMesh) -> NavigationRegion3D:
	var region := NavigationRegion3D.new()
	region.name = region_name
	region.navigation_layers = layers
	# Auf dem Raster der KARTE (0,25), nicht auf dem Backraster NAV_CELL: Diese Regionen werden nicht
	# gebacken, ihre Polygone kommen als fertige Rechtecke. Sie müssen zur Karte passen, sonst findet
	# sie die Kanten der Nachbarregionen nicht.
	mesh.cell_size = MAP_CELL
	mesh.cell_height = MAP_CELL
	return region


## Erdgeschoss-Polygone EINES Gebäudes setzen oder ersetzen (Weltkoordinaten, konvex). key = instance_id des
## Gebäudekörpers, center = seine Mitte (bestimmt den Block). Beim Registrieren sind es die drei Streifen
## (building_interiors._build_navigation), beim ersten Betreten das gebackene Netz mit ausgesparten Möbeln.
## Polygone, die sich eine Kante mit exakt gleichen Eckpunkten teilen, sind miteinander verbunden. Die
## Türdurchgänge liegen deshalb NICHT hier, sondern in door_passages: Ihre Innenkante trifft das gebackene
## Netz nicht Ecke auf Ecke, zwischen zwei Regionen verbindet aber der Kantenabstand.
func set_building_floor(key: int, center: Vector3, polygons: Array) -> void:
	var cell := _block_of(center)
	var block: Dictionary = _interior_blocks.get(cell, {})
	if block.is_empty():
		block = {"region": _make_interior_region(cell), "buildings": {}}
		_interior_blocks[cell] = block
	block["buildings"][key] = {"center": center, "polygons": polygons}
	if _baked:
		_rebuild_block(block)


func _block_of(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))


func _make_interior_region(cell: Vector2i) -> NavigationRegion3D:
	var region := NavigationRegion3D.new()
	region.name = "InteriorNavigation_%d_%d" % [cell.x, cell.y]
	region.navigation_layers = Config.NAV_LAYER_INTERIOR
	if "use_async_iterations" in region:
		region.use_async_iterations = false  # sonst kommt ein getauschtes Netz erst eine Iteration später an
	add_child(region)
	return region


## Netz eines Blocks aus den Polygonen aller seiner Gebäude neu zusammensetzen und der Region geben.
## Ein Durchgang über alle Polygone, Ecken und Indizes am Stück: _add_polygon kopierte je Polygon das ganze
## Eckenfeld, bei einem gebackenen 53-m-Erdgeschoss (rund 700 Polygone) eine halbe Million Kopien.
func _rebuild_block(block: Dictionary) -> int:
	var mesh := NavigationMesh.new()
	mesh.cell_size = MAP_CELL
	mesh.cell_height = MAP_CELL
	var vertices := PackedVector3Array()
	var polygons: Array[PackedInt32Array] = []
	for building: Dictionary in block["buildings"].values():
		for points: PackedVector3Array in building["polygons"]:
			var indices := PackedInt32Array()
			for p in _clockwise(points):
				indices.append(vertices.size())
				vertices.append(p)
			polygons.append(indices)
	mesh.vertices = vertices
	for indices in polygons:
		mesh.add_polygon(indices)
	var region: NavigationRegion3D = block["region"]
	region.navigation_mesh = mesh
	_lookup_off("Erdgeschoss-Block neu gesetzt")   # nach dem Backen: Index wäre veraltet
	return polygons.size()


## Punkte im Uhrzeigersinn von oben – dieselbe Regel wie _add_polygon.
static func _clockwise(points: PackedVector3Array) -> PackedVector3Array:
	var area := 0.0
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		area += a.x * b.z - b.x * a.z
	if area < 0.0:
		var copy := points.duplicate()
		copy.reverse()
		return copy
	return points


## Zusätzlicher Türdurchgang eines großen Hauses (siehe door_passages).
func add_door_polygon(points: PackedVector3Array) -> void:
	_add_polygon(_door_mesh, points)


## Kopie eines Polygonnetzes ohne alle Polygone, deren Mittelpunkt in EINER der Grundflächen liegt.
## Mehrere Flächen in EINEM Durchgang: Jeder Aufruf tauscht am Ende das Netz einer Region der WELT-Karte,
## und jeder solche Tausch kostet Sekunden (siehe remove_interior_areas). Einmal filtern für alle
## eingestürzten Häuser ist deshalb nicht nur schneller, sondern der ganze Punkt.
static func _without_areas(mesh: NavigationMesh, areas: Array) -> NavigationMesh:
	var result := NavigationMesh.new()
	result.cell_size = mesh.cell_size
	result.cell_height = mesh.cell_height
	var old_vertices := mesh.vertices
	var vertices := PackedVector3Array()
	for p in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(p)
		var mid := Vector3.ZERO
		for index in polygon:
			mid += old_vertices[index]
		mid /= float(polygon.size())
		var inside := false
		for area: Dictionary in areas:
			var center: Vector3 = area["center"]
			var half_size: Vector2 = area["half"]
			if absf(mid.x - center.x) < half_size.x and absf(mid.z - center.z) < half_size.y:
				inside = true
				break
		if inside:
			continue
		var start := vertices.size()
		var indices := PackedInt32Array()
		for index in polygon:
			vertices.append(old_vertices[index])
			indices.append(start + indices.size())
		result.add_polygon(indices)
	# EINMAL AM ENDE, NICHT JE POLYGON. Hier stand dieselbe Zeile zusätzlich INNERHALB der Schleife. Weil
	# NavigationMesh.vertices ein Setter ist, der das ganze Feld kopiert, wurde das wachsende Eckenfeld bei
	# jedem Polygon neu kopiert – bei rund 2200 Polygonen also quadratischer Aufwand für etwas, das einmal
	# am Ende reicht. Gemessen an einem Gebäudeeinsturz: 5,5 ms vorher, 2,0 ms nachher; über die Kette einer
	# Atombombe (11 Einstürze) 61 ms gegen 22 ms.
	result.vertices = vertices
	return result


## Innenraum-Navigation eines eingestürzten Gebäudes entfernen: alle Polygone, deren Mittelpunkt in der
## Grundfläche (Mitte center, halbe Kantenlängen half_size) liegt, sonst laufen Agenten in den Schutt.
func remove_interior_area(center: Vector3, half_size: Vector2) -> void:
	remove_interior_areas([{"center": center, "half": half_size}])


## Mehrere eingestürzte Grundflächen auf EINMAL aus der Navigation nehmen.
##
## DERZEIT RUFT NIEMAND DAS AUF. Nach einem Einsturz bleiben die alten Wege stehen – siehe den Block über
## NAVIGATION in destruction.gd. Kurz: Jede Berührung einer Region DIESER Karte kostet 5,2 bis 5,5 Sekunden
## Standbild, unabhängig davon, wie wenig man ändert (gemessen: eine Zuweisung mit 2197 -> 2197 Polygonen
## kostet dasselbe wie neunzehn abgemeldete Häuser). Die Funktion bleibt stehen, weil sie der einzige
## richtige Weg wäre, sobald die Erdgeschoss-Regionen einmal auf einer eigenen, kleinen Karte liegen –
## dort kostet derselbe Tausch nur noch rund 90 ms.
##
## WARUM GEBÜNDELT (gemessen 2026-09-23). `door_passages` und die Erdgeschoss-Blöcke sind Regionen der
## WELT-Navigationskarte. Godot rechnet bei JEDER Änderung an einer Region die Kantenverbindungen ALLER
## Regionen der Karte paarweise neu – das kostet hier rund fünf Sekunden, unabhängig davon, wie klein die
## geänderte Region ist. Eine Atombombe reißt über die Kettenreaktion bis zu 19 Häuser mit; einzeln
## abgemeldet stand das Spiel dreizehn Bilder lang je 5,2 Sekunden (gemessen: schlechtestes Bild 5397 ms).
## Die Warteschlange in destruction.gd half nicht: Sie verteilt Posten, aber ein EINZELNER Posten läuft
## immer ganz durch.
## Deshalb sammelt destruction.gd die Flächen und ruft diese Funktion EINMAL auf, wenn Einsturz und
## Kettenreaktion durch sind. Alle Regionsänderungen fallen dann in dasselbe Bild und damit in EINEN
## Karten-Neuaufbau statt in neunzehn.
func remove_interior_areas(areas: Array) -> void:
	if areas.is_empty():
		return
	# Die Türdurchgänge der Häuser (eigene Region) verschwinden mit – ein Filterlauf für alle Flächen.
	_door_mesh = _without_areas(_door_mesh, areas)
	door_passages.navigation_mesh = _door_mesh
	_lookup_off("Türdurchgänge neu gesetzt")
	# Erdgeschosse: jeden berührten Block EINMAL einsammeln, dann EINMAL neu bauen.
	var touched := {}
	for area: Dictionary in areas:
		var center: Vector3 = area["center"]
		var half_size: Vector2 = area["half"]
		var low := _block_of(center - Vector3(half_size.x, 0.0, half_size.y))
		var high := _block_of(center + Vector3(half_size.x, 0.0, half_size.y))
		for cx in range(low.x, high.x + 1):
			for cz in range(low.y, high.y + 1):
				var block: Dictionary = _interior_blocks.get(Vector2i(cx, cz), {})
				if block.is_empty():
					continue
				var buildings: Dictionary = block["buildings"]
				for key in buildings.keys():
					var mid: Vector3 = buildings[key]["center"]
					if absf(mid.x - center.x) < half_size.x and absf(mid.z - center.z) < half_size.y:
						buildings.erase(key)
						touched[Vector2i(cx, cz)] = block
	if not _baked:
		return
	for block: Dictionary in touched.values():
		_rebuild_block(block)


## Fügt ein Polygon an ein NavigationMesh an und sorgt für Uhrzeigersinn von oben gesehen.
static func _add_polygon(mesh: NavigationMesh, points: PackedVector3Array) -> void:
	var area := 0.0
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		area += a.x * b.z - b.x * a.z
	if area < 0.0:
		points.reverse()
	var vertices := mesh.vertices
	var start := vertices.size()
	vertices.append_array(points)
	mesh.vertices = vertices
	var indices := PackedInt32Array()
	for i in points.size():
		indices.append(start + i)
	mesh.add_polygon(indices)


func _make_baked_region(region_name: String, layers: int) -> NavigationRegion3D:
	var region := NavigationRegion3D.new()
	region.name = region_name
	region.navigation_layers = layers
	var nav_mesh := NavigationMesh.new()
	# Kollisionsformen statt sichtbarer Meshes parsen (schneller, keine GPU-Rücklesung).
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	# cell_size/cell_height müssen zu den Werten der Navigation-Map passen (bake() setzt sie dort).
	# WARUM 0,5 UND NICHT MEHR 0,25: Recast legt für das Backen ein Höhenfeld über die ganze Stadt.
	# Bei 990 m Kantenlänge und 0,25 m Zellen sind das 3960 x 3960 = 15,7 Millionen Spalten – daran
	# ist der Backvorgang beim Vergrößern des Blockrasters schlicht abgestürzt. Mit 0,5 m sind es
	# noch 3,9 Millionen. Für die Stadt reicht das: Der schmalste Durchgang ist eine 2-m-Tür, und
	# der Agentenradius von 0,5 m ist ohnehin größer als eine Zelle.
	nav_mesh.cell_size = NAV_CELL
	# cell_height bleibt FEIN (0,25): Der Absturz kam allein aus den xz-Spalten (cell_size), die Höhe kostet
	# fast nichts. Mit 0,5 hätte Recast zwei Dinge kaputtgemacht – gemessen, nicht vermutet:
	#  1. Die Lauffläche rastete auf halbe Meter und lag bei y = 0,8 statt 0,55. Der erste Wegpunkt eines
	#     Agenten stand damit SENKRECHT 0,7 m über ihm: horizontal null Richtung, die 3D-Distanz nie unter
	#     path_desired_distance – er stand für immer still, mit gültigem Pfad.
	#  2. agent_max_climb (0,25) wird auf ganze Höhen-Voxel abgerundet: 0,25 / 0,5 = 0 Voxel, also kein
	#     Bordstein mehr überwindbar (Godot warnt davor: "agent_max_climb is floored").
	nav_mesh.cell_height = MAP_CELL
	nav_mesh.agent_radius = 0.5       # >= Kollisionsradius der Figuren
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.25   # Bordsteine ja, Gebäude nein
	# HANG-GRENZE ausdrücklich aus Config (Wunsch 2026-09-28: kein Hochlaufen an zu steilen Hügeln). Vorher stand hier
	# nichts: Godots Vorgabe ist 45°, begrenzt hat nur das Raster (Zelle 0,5 / Stufe 0,25) – gemessen 27° begehbar,
	# 28° nicht. Jetzt 25° ja, 26° nein. JEDES Deck-Backen (_bake_deck) nimmt denselben Wert – dort wäre das Raster
	# 0,25 und ließe ohne ihn rund 40° durch –, ebenso der Hang-Wächter der Figuren und die Editor-Vorschau.
	nav_mesh.agent_max_slope = Config.WALK_MAX_SLOPE_DEG
	# Mini-Inseln (Oberseiten von Kisten, Säcken, Pollern) verwerfen. Der Wert zählt ZELLEN und wird
	# quadriert: Bei 0,25 m waren 8 Zellen 4 m² – bei 0,5 m sind es dafür 4 Zellen.
	nav_mesh.region_min_size = 2.0 / NAV_CELL
	region.navigation_mesh = nav_mesh
	_configure_baked(nav_mesh)
	return region


# ==============================================================================
#  HAKEN FÜR DIE FREIE KARTE (freeform/freeform_navigation.gd überschreibt NUR diese vier)
# ==============================================================================
# Im Rasterspiel tun sie genau das, was vorher an ihrer Stelle stand. Die freie Karte backt dieselben Regionen aus
# anderen Quellen (Pflaster + freier Boden, Asphaltdreiecke) – bake() selbst mit Decks, Aussparungen und
# Protokoll bleibt EINMAL hier, damit die Deck-Navigation auf beiden Kartenarten dieselbe ist.

## Gehweg-Region backen – aus bake(), INNERHALB des Fensters, in dem begehbare Objekte ausgeblendet sind.
func _bake_sidewalk_region() -> void:
	sidewalks.bake_navigation_mesh(false)  # false = nicht im Thread


## Fahrbahn-Region backen – ebenso innerhalb des Ausblend-Fensters. Mit Gelände dieselbe Quelle wie
## bake_navigation_mesh (Kinder von streets samt Stanz-Hindernissen) plus die Bordstein-Streifen (CURB_BAKE_STRIP).
func _bake_street_region() -> void:
	if _curb_strips.is_empty():
		streets.bake_navigation_mesh(false)
		return
	var nav_mesh := streets.navigation_mesh
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source, streets)
	source.add_faces(_curb_strips, Transform3D.IDENTITY)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	streets.navigation_mesh = nav_mesh   # wie NavigationRegion3D._bake_finished
	_curb_strips = PackedVector3Array()


## Region, aus der is_ready() seinen Probepunkt zieht. Ungültige RID = nichts gebacken, worauf man warten müsste.
func _probe_region() -> RID:
	return sidewalks.get_rid()


## Letzter Schliff an einem frisch angelegten Back-Netz (Ende von _make_baked_region). Raster: nichts.
func _configure_baked(_nav_mesh: NavigationMesh) -> void:
	pass


## Bürgersteig-Platte: begehbar in der Gehweg-Region, aus der Fahrbahn-Region ausgestanzt.
func add_sidewalk(slab_name: String, center: Vector3, size: Vector3, material: Material, surface := Callable(),
		cut_x := PackedFloat32Array(), cut_z := PackedFloat32Array()) -> void:
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	# GELÄNDE (terrain.gd): Die Platte folgt dem Hang, 10 cm über der Fahrbahn, mit Bordstein-Seiten. center.y ist dann
	# nur noch die Plattenmitte über der flachen Stadt – die Höhe kommt aus der Karte. Das Stanz-Hindernis unten muss
	# den ganzen Höhenbereich darunter abdecken, sonst bliebe die Fahrbahn unter der Platte begehbar.
	var terrain_span := Vector2.ZERO
	if Terrain.active:
		terrain_span = Terrain.range_under(center, hx, hz)
		terrain_span.x -= TerrainBuilder.BLOCK_DIVE   # die Fahrbahn taucht unter Blöcken ab
		terrain_span.y += 2.0                         # eingeebnete Hausflächen liegen bis gut 1 m über dem Hang
		sidewalks.add_child(TerrainBuilder.slab(slab_name, center, size.x, size.z, size.y, material, Config.LAYER_GROUND,
			surface, cut_x, cut_z, 3.0 if surface.is_valid() else Terrain.CELL))
		_add_curb_strip(center, hx, hz)
	else:
		sidewalks.add_child(MeshFactory.static_box(slab_name, size, center, material, Config.LAYER_GROUND))

	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true  # exakt an der Bordsteinkante, ohne Agenten-Radius
	obstacle.avoidance_enabled = false
	obstacle.height = 3.0 + terrain_span.y - terrain_span.x
	obstacle.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)])
	obstacle.position = Vector3(center.x, terrain_span.x - 1.0, center.z)
	streets.add_child(obstacle)


## Bordstein-Streifen einer Gehwegplatte für das Backen der Fahrbahn (siehe CURB_BAKE_STRIP): je Seite ein Band von der
## Plattenkante CURB_BAKE_STRIP nach innen, auf Fahrbahnhöhe, Stützstellen höchstens 3 m auseinander (folgt dem Hang).
func _add_curb_strip(center: Vector3, hx: float, hz: float) -> void:
	var inner := CURB_BAKE_STRIP
	# je Seite: Anfang und Ende der Kante, Richtung nach innen
	var sides := [
		[Vector2(center.x - hx, center.z - hz), Vector2(center.x + hx, center.z - hz), Vector2(0.0, 1.0)],
		[Vector2(center.x - hx, center.z + hz), Vector2(center.x + hx, center.z + hz), Vector2(0.0, -1.0)],
		[Vector2(center.x - hx, center.z - hz), Vector2(center.x - hx, center.z + hz), Vector2(1.0, 0.0)],
		[Vector2(center.x + hx, center.z - hz), Vector2(center.x + hx, center.z + hz), Vector2(-1.0, 0.0)]]
	for side: Array in sides:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var inward: Vector2 = side[2] * inner
		var pieces := maxi(1, ceili(a.distance_to(b) / 3.0))
		for i in pieces:
			var p0 := a.lerp(b, float(i) / float(pieces))
			var p1 := a.lerp(b, float(i + 1) / float(pieces))
			var o0 := _road_point(p0)
			var o1 := _road_point(p1)
			var i0 := _road_point(p0 + inward)
			var i1 := _road_point(p1 + inward)
			_walkable_tri(_curb_strips, o0, o1, i1)
			_walkable_tri(_curb_strips, o0, i1, i0)


static func _road_point(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.height_at(p.x, p.y), p.y)


## Dreieck in der Wicklung, die Recast als begehbar liest (gemessen in Godot 4.7, siehe freeform_navigation: a, b, c ist
## begehbar, wenn cross2(b - a, c - a) > 0 in x/z).
static func _walkable_tri(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var cross := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
	if absf(cross) < 1e-6:
		return
	out.append(a)
	if cross > 0.0:
		out.append(b)
		out.append(c)
	else:
		out.append(c)
		out.append(b)


## Zebrastreifen als rechteckiges NavMesh-Polygon (Mitte, Größe in X und Z).
## Die Enden reichen bis an die Kanten der Gehweg-Navigation, damit sich beide verbinden.
func add_crosswalk(center: Vector3, size_x: float, size_z: float) -> void:
	var hx := size_x / 2.0
	var hz := size_z / 2.0
	var y := CROSSWALK_NAV_HEIGHT
	var vertices := _crosswalk_mesh.vertices
	var start := vertices.size()
	# Im Uhrzeigersinn von oben gesehen (Godot-Konvention für NavMesh-Polygone). Mit Gelände liegt jede Ecke auf
	# ihrer Fahrbahnhöhe (der Streifen ist 7 m lang, am Hang also leicht geneigt).
	var corners := [Vector2(center.x - hx, center.z - hz), Vector2(center.x + hx, center.z - hz),
		Vector2(center.x + hx, center.z + hz), Vector2(center.x - hx, center.z + hz)]
	for c: Vector2 in corners:
		vertices.append(Vector3(c.x, y + Terrain.height_at(c.x, c.y), c.y))
	_crosswalk_mesh.vertices = vertices
	_crosswalk_mesh.add_polygon(PackedInt32Array([start, start + 1, start + 2, start + 3]))


## Die Karte SYNCHRON bauen lassen – und zwar bevor die erste Region an ihr hängt (die Regionen sind
## Kinder aus _init und betreten den Baum direkt nach uns).
## WARUM: Godot baut Navigationskarten seit 4.3 in einem Hintergrund-Thread. Bei der 990-m-Stadt mit rund
## 34.000 Polygonen kam dieser Aufbau NIE zurück: map_get_iteration_id blieb auf 1 stehen, jede Anfrage
## lieferte (0,0,0), kein Agent bewegte sich, kein Passant erschien. Weder map_force_update noch das
## nachträgliche Abschalten des asynchronen Aufbaus halfen – ein hängender Thread lässt sich nicht mehr
## einholen. Die Etagenkarte in building_interiors.gd nimmt aus demselben Grund den synchronen Weg.
## Kosten: ein Ruckler beim Start (gemessen unten), dafür eine Karte, auf die man sich verlassen kann.
func _enter_tree() -> void:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.has_method("map_set_use_async_iterations"):
		NavigationServer3D.map_set_use_async_iterations(map, false)


## Backt Gehwege und Fahrbahn synchron und aktiviert Zebrastreifen und Innenräume.
func bake() -> void:
	var bake_started := Time.get_ticks_msec()
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_edge_connection_margin(map, EDGE_CONNECTION_MARGIN)
	# HIER NICHT die Zellgröße der KARTE anfassen. Das ist etwas anderes als NAV_CELL: NAV_CELL ist das
	# Voxelraster, mit dem Recast BACKT (siehe _make_baked_region) – die Karte dagegen rastet die Kanten
	# schon eingehängter Regionen auf ihr Raster. Wird sie nachträglich umgestellt, hört die Karte auf zu
	# arbeiten: map_get_iteration_id blieb stehen, map_get_closest_point lieferte zu einem Punkt MITTEN auf
	# dem Gehweg eine Antwort 530 m daneben, is_ready() wurde nie wahr – und weil walker.gd jede Bewegung
	# daran hängt, stand die ganze Stadt still. Die Karte bleibt auf ihrem Standardraster.
	# Begehbare Objekte für die Dauer des Backens unsichtbar machen (siehe NAV_EXCLUDE_GROUP): Recasts Parser für
	# statische Kollider liest collision_layer beim Einlesen, also genau jetzt – danach sofort zurück.
	var excluded := _exclude_from_bake()
	sidewalks.navigation_mesh.edge_max_error = _sidewalk_edge_error()
	var inflated := _inflate_facade_carves()
	_bake_sidewalk_region()
	_restore_facade_carves(inflated)
	_bake_street_region()
	_restore_after_bake(excluded)
	# Die Ausstanz-Hindernisse der Bürgersteige sind jetzt eingebacken; als Objekte im Navigationsserver würden sie
	# (bei 15 x 15 Blöcken über 1.500 Stück) jeden Frame mitlaufen – weg damit
	for child in streets.get_children():
		if child is NavigationObstacle3D:
			child.queue_free()
	# Dasselbe für die Aussparungen der Original-Objekte, die auch unter den Gehwegen hängen
	for node in get_tree().get_nodes_in_group(BAKE_TEMP_GROUP):
		if not node.is_queued_for_deletion():
			node.queue_free()
	_silence_carves()
	crosswalks.navigation_mesh = _crosswalk_mesh
	_baked = true
	_interior_polygons = 0
	for block: Dictionary in _interior_blocks.values():
		_interior_polygons += _rebuild_block(block)
	door_passages.navigation_mesh = _door_mesh
	print("NavMesh gebacken: Gehwege %d, Fahrbahn %d, Zebrastreifen %d, Innenräume %d Polygone (%d ms)" % [
		sidewalks.navigation_mesh.get_polygon_count(),
		streets.navigation_mesh.get_polygon_count(),
		_crosswalk_mesh.get_polygon_count(),
		_interior_polygons,
		Time.get_ticks_msec() - bake_started])
	# Decks und ihre Zugänge VOR dem ersten Abgleich der Karte: Alles, was die Weltkarte je kennen soll, muss jetzt
	# hinein – später kostet jede Änderung an ihr Sekunden (siehe kill_deck).
	_bake_decks()
	# Durchgänge aus demselben Grund jetzt: Ihre Regionen hängen seit dem Stadtbau ohne Netz in der Karte
	_bake_passages()
	# Nachschlage-Index für closest_point/is_walkway (eigene Karte, die Weltkarte bleibt unberührt)
	_build_lookup()
	# Die Karte übernimmt das Ergebnis erst beim nächsten Sync -> Iteration merken
	_bake_iteration = NavigationServer3D.map_get_iteration_id(map)


## STANZ-HINDERNISSE NACH DEM BACKEN STILLLEGEN (Leistungsumbau 2026-10-26, Stufe 1). Die Hindernisse der Häuser
## (building_builder._add_nav_carving), Wahrzeichen (LandmarkKit._carve), des Stadions usw. hängen am Körper und bleiben
## stehen (building_collapse und props._free_way sehen sie noch an) – Godot 4.7 lässt aber JEDES NavigationObstacle3D in
## jedem Physikschritt seine Lage an den Navigationsserver melden (NOTIFICATION_INTERNAL_PHYSICS_PROCESS ->
## obstacle_set_position), auch ohne Ausweichen. Gemessen 11x11: 1.085 Stück, im Gefecht ~1,4 ms je Physikschritt
## (Abschaltprobe Phys-Skript 7,8 -> 4,2 ms, Bildzeit -4,9 ms). Ohne Ausweichen (avoidance_enabled = false) liest diese
## Lage niemand: Das Ausstanzen wirkte nur beim Backen eben (Recast liest dabei die Knoten selbst).
## AUSGENOMMEN: Hindernisse MIT Ausweichen (mission_objects schaltet die beim Zeigen/Verstecken um) und solche ohne
## affect_navigation_mesh (bewegliche Missionsobjekte/Möbel, city_edits._dynamic_prop) – die ticken weiter wie bisher.
## Der Tick kommt nur zurück, wenn ein Hindernis den Baum verlässt und wieder betritt (POST_ENTER_TREE).
func _silence_carves() -> void:
	if not is_inside_tree() or not fast_enabled:
		return
	var started := Time.get_ticks_usec()
	var root: Node = get_tree().current_scene
	if root == null:
		root = get_tree().root
	var silenced := 0
	var kept := 0
	for node: Node in root.find_children("*", "NavigationObstacle3D", true, false):
		var obstacle := node as NavigationObstacle3D
		if obstacle.is_queued_for_deletion():
			continue
		if obstacle.avoidance_enabled or not obstacle.affect_navigation_mesh:
			kept += 1
			continue
		obstacle.set_physics_process_internal(false)
		silenced += 1
	print("Stanz-Hindernisse stillgelegt: %d (%d ticken weiter) in %.1f ms" % [silenced, kept,
		float(Time.get_ticks_usec() - started) / 1000.0])


## True, sobald die Navigation-Map die Regionen vollständig übernommen hat.
## Zwei Stufen, weil REGION und KARTE nicht gleichzeitig antworten:
##   1. Ein Probepunkt aus der Gehweg-REGION (vorher liefert sie nur (0,0,0)). Er wird gemerkt, damit die
##      Zahl der Ziehungen aus random_point() genau die gleiche bleibt wie früher.
##   2. Derselbe Punkt, aber über die KARTE gefragt (closest_point). Die Karte kennt eine Region erst nach
##      ihrem Sync; fragt man vorher, rastet sie auf eine der schon vorhandenen Regionen. Genau daran lag
##      es, wenn Türen 0,8 m im Gebäude landeten (y 0.25 statt 0.55 – Innenraum statt Gehweg) und die
##      Wachposten einer Zentrale auf zwei Punkte zusammenfielen, statt sich zu verteilen.
## Diese Frage stellen beim Start über tausend Objekte je Frame – die Karte wird deshalb höchstens einmal
## je Physik-Frame abgefragt und nicht einmal je Aufruf.
func is_ready() -> bool:
	if _ready:
		return true
	if _bake_iteration < 0:
		return false
	var iteration: int = NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)
	if iteration <= _bake_iteration:
		return false
	if _probe == Vector3.ZERO:
		# Dieselbe Ziehung wie früher random_point() (Gehweg-Region, ihre Layer) – nur die Region kommt aus dem Haken:
		# Auf einer freien Karte ohne Gehwege probt die Fahrbahn, ganz ohne Netz gibt es nichts abzuwarten (sonst stünde
		# jede Figur und die Klicksperre in main.gd für immer).
		var region := _probe_region()
		if not region.is_valid():
			_ready = true
			return true
		_probe = NavigationServer3D.region_get_random_point(region, NavigationServer3D.region_get_navigation_layers(region), false)
		if _probe == Vector3.ZERO:
			return false
	var frame: int = Engine.get_physics_frames()
	if frame == _probe_frame:
		return false  # in diesem Physik-Frame schon gefragt
	_probe_frame = frame
	# Gehweg (y ≈ 0.55) und Fahrbahn/Zebrastreifen/Innenraum (y ≈ 0.25) liegen weit genug auseinander,
	# dass dieser Vergleich eindeutig ist. Notbremse: Hängt der Sync, wird nach READY_MAX_ITERATIONS
	# trotzdem losgelegt – ein paar schiefe Punkte sind besser als eine Stadt, die nie anläuft.
	# Ausdrücklich die WELTkarte fragen (nicht closest_point): Geprüft wird ja gerade deren Abgleich.
	if NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, _probe).distance_to(_probe) <= READY_TOLERANCE:
		_ready = true
	elif iteration > _bake_iteration + READY_MAX_ITERATIONS:
		push_warning("Navigation: Karte hat die Regionen nach %d Durchläufen nicht übernommen" % READY_MAX_ITERATIONS)
		_ready = true
	return _ready


## Zufälliger Punkt auf einem Gehweg (Ziele für Passanten).
func random_point() -> Vector3:
	return NavigationServer3D.region_get_random_point(sidewalks.get_rid(), Config.NAV_LAYER_WALKWAY, false)


## Zufälliger Gehweg-Punkt in der Nähe von pos (Ziele der Passanten – so laufen sie nicht quer durch die ganze
## Stadt). Aus einem einmal gezogenen Vorrat an Stichproben je Block, ohne Anfrage an den Navigationsserver.
func random_point_near(pos: Vector3, radius: float) -> Vector3:
	if _samples.is_empty():
		if not is_ready():
			return random_point()
		for i in SAMPLE_COUNT:
			var p := random_point()
			var key := Vector2i(roundi(p.x / Config.BLOCK_SPACING), roundi(p.z / Config.BLOCK_SPACING))
			if not _samples.has(key):
				_samples[key] = []
			_samples[key].append(p)
	var cells := ceili(radius / Config.BLOCK_SPACING)
	var cx := roundi(pos.x / Config.BLOCK_SPACING)
	var cz := roundi(pos.z / Config.BLOCK_SPACING)
	var candidates: Array = []
	for dx in range(-cells, cells + 1):
		for dz in range(-cells, cells + 1):
			if dx * dx + dz * dz <= cells * cells and _samples.has(Vector2i(cx + dx, cz + dz)):
				candidates.append(Vector2i(cx + dx, cz + dz))
	if candidates.is_empty():
		return random_point()
	var bucket: Array = _samples[candidates[randi() % candidates.size()]]
	return bucket[randi() % bucket.size()]


## Nächster begehbarer Punkt in beliebiger Region (Klickziele der Agenten). Über den Nachschlage-Index (siehe
## SCHNELLES EINRASTEN) – dasselbe Ergebnis wie die Weltkarte, solange er steht; sonst die Weltkarte selbst.
func closest_point(world_pos: Vector3) -> Vector3:
	if _lookup(world_pos) >= 0:
		return _lk_point
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, world_pos)


## Liegt der Punkt in einer Region, die Passanten benutzen dürfen (Gehweg oder Zebrastreifen)?
## Nötig, weil closest_point() die Navigations-Layer NICHT beachtet: Der Türdurchgang eines Gebäudes
## (NAV_LAYER_INTERIOR, y 0.25) reicht 0,5 m ins Freie und liegt damit näher an einem Punkt vor der Tür
## als der höhere Gehweg (y ~0.5) – wer dort einrastet, steht auf einem Polygon, das er nicht betreten darf.
## Eine Abfrage an den Navigationsserver, deshalb nur getaktet benutzen (crowd_spawner: Türsuche).
func is_walkway(world_pos: Vector3) -> bool:
	var region: RID
	var bucket := _lookup(world_pos)
	if bucket >= 0:
		region = _lk_owner[bucket]
	else:
		region = NavigationServer3D.map_get_closest_point_owner(get_world_3d().navigation_map, world_pos)
	return region == sidewalks.get_rid() or region == crosswalks.get_rid()


# ==============================================================================
#  SCHNELLES EINRASTEN (closest_point / is_walkway) – Leistungsumbau 2026-10-26, Stufe 3
# ==============================================================================
# Godot 4.7.2 durchsucht bei map_get_closest_point (und beim Einrasten von Start und Ziel JEDER Wegsuche) ALLE Polygone
# aller Regionen der Karte – ohne Vorauswahl über die Kästen der Regionen. GEMESSEN (11x11, headless, 400 Proben, je
# Aufruf): Weltkarte 387 µs, nur die Gehweg-Region 224 µs. Dieselbe Gehweg-Region auf einer Versuchskarte in Kacheln
# zerlegt: 37 / 145 / 574 Kacheln -> 230 / 250 / 254 µs, Wegsuche 368 -> 390 / 393 / 412 µs. KACHELN DER WELTKARTE
# BRINGEN IN 4.7.2 ALSO NICHTS (eher Verlust) – und hätten Ladezeit (mehr freie Kanten im Kantenabgleich), random_point,
# is_walkway und alle fremden Zugriffe auf `sidewalks` umgekrempelt. Deshalb bleibt die Weltkarte, wie sie ist.
# Stattdessen ein NACHSCHLAGE-INDEX: eigene Karten (je Quellregion eine, siehe _build_lookup), auf denen nie ein Weg
# gesucht wird (keine Kantenverbindungen),
# mit KOPIEN derselben Polygone, zerlegt in Eimer je LOOKUP_CELL-Zelle (nach Polygonmitte) UND Quellregion. Eine Anfrage
# fragt nur die Eimer der Zellen um den Punkt (region_get_closest_point, Kosten ~ Polygonzahl des Eimers) und weitet
# ringweise aus, bis kein unbesuchter Eimer mehr näher liegen KANN als der beste Treffer (Eimerkästen in jeder Zelle
# eingetragen, die sie berühren). Ergebnis = das der Weltkarte (die beachtet ebenfalls keine Layer); nur bei exakt
# gleich weit entfernten Polygonen kann die Wahl anders ausfallen. Die Wegsuche der NavigationAgent3D rastet weiter
# selbst auf der Weltkarte ein – an deren Kosten kommt GDScript nicht heran.
# RÜCKFALL auf die Weltkarte: vor dem Abgleich der Index-Karte, mehr als LOOKUP_MAX_RING Ringe vom Netz entfernt, nach
# einer Änderung an einer eigenen Region nach dem Backen (_rebuild_block, remove_interior_areas) und wenn die Weltkarte
# Regionen trägt, die diese Datei nicht kennt (dann ganz abgeschaltet, mit Meldung).
const LOOKUP_CELL := 16.0
const LOOKUP_MAX_RING := 6
## Unter so vielen Polygonen bleibt es bei der Weltkarte: Die kostet ~0,026 µs je Polygon (+ ~1 µs), der Index 7–30 µs
## je Anfrage (gemessen: event_demo mit 230 Polygonen Weltkarte 5 µs, Index 6–31 µs; Free Roam 6.153 Polygone 155 -> 7–25 µs).
const LOOKUP_MIN_POLYGONS := 2000
## Vergleichsläufe: SW2_NAVFAST=0 schaltet Index UND das Stilllegen der Stanz-Hindernisse ab (Stand vor dem Umbau).
static var fast_enabled := OS.get_environment("SW2_NAVFAST") != "0"
## Prüfhilfe (Test-Harness): Anfragen über den Index / an die Weltkarte (closest_point + is_walkway nach dem Backen).
var lookup_hits := 0
var lookup_misses := 0
var _lk_maps: Array[RID] = []          # je Quellregion eine Index-Karte (siehe _build_lookup)
var _lk_rids: Array[RID] = []          # je Eimer: seine Region auf der Index-Karte
var _lk_owner: Array[RID] = []         # je Eimer: die Quellregion auf der Weltkarte (für is_walkway)
var _lk_box := PackedFloat32Array()    # je Eimer: minx, miny, minz, maxx, maxy, maxz (Welt)
var _lk_grid := {}                     # Vector2i (Zelle) -> PackedInt32Array (Eimer, deren Kasten die Zelle berührt)
var _lk_seen := PackedInt32Array()     # Besuchsmarke je Eimer (eine Marke je Anfrage, kein Leeren)
var _lk_stamp := 0
var _lk_state := 0                     # 0 nichts, 1 gebaut (wartet auf Abgleich), 2 bereit, -1 abgeschaltet
var _lk_world_iteration := -1          # Iteration der Weltkarte, gegen die der Index geprüft ist
var _lk_check_frame := -1              # in diesem Physik-Frame schon gegen die Weltkarte geprüft
var _lk_point := Vector3.ZERO          # Treffer der letzten _lookup-Anfrage


## Index aus den Netzen ALLER eigenen Regionen der Weltkarte bauen (Ende von bake(); alle Netze sind dann zugewiesen).
func _build_lookup() -> void:
	_drop_lookup()
	if not is_inside_tree() or not fast_enabled:
		return
	var started := Time.get_ticks_usec()
	var world := get_world_3d().navigation_map
	var keys := {}            # Vector3i(Zelle x, Zelle z, Quelle) -> Eimer
	var bucket_polys: Array = []   # je Eimer: Array der Polygone (PackedVector3Array, Welt)
	var bucket_src: Array[int] = []
	var sources: Array[NavigationRegion3D] = []
	var polygons := 0
	for child in get_children():
		var region := child as NavigationRegion3D
		if region == null or region.navigation_mesh == null or region.get_navigation_map() != world:
			continue
		var mesh := region.navigation_mesh
		var count := mesh.get_polygon_count()
		if count == 0:
			continue
		var src := sources.size()
		sources.append(region)
		var xf := region.global_transform
		var verts := mesh.vertices
		if xf != Transform3D.IDENTITY:
			verts = xf * verts
		for i in count:
			var poly := mesh.get_polygon(i)
			var pts := PackedVector3Array()
			var mid := Vector3.ZERO
			for index in poly:
				pts.append(verts[index])
				mid += verts[index]
			mid /= float(poly.size())
			var key := Vector3i(floori(mid.x / LOOKUP_CELL), floori(mid.z / LOOKUP_CELL), src)
			var b: int = keys.get(key, -1)
			if b < 0:
				b = bucket_polys.size()
				keys[key] = b
				bucket_polys.append([])
				bucket_src.append(src)
			(bucket_polys[b] as Array).append(pts)
			polygons += 1
	if bucket_polys.is_empty() or polygons < LOOKUP_MIN_POLYGONS:
		return
	# JE QUELLREGION EINE KARTE, IM RASTER DER WELTKARTE (09.11.2026). Jede Karte führt beim Abgleich die Kanten ihrer
	# Regionen über ein Raster zusammen, und mehr als zwei Kanten auf einem Rasterplatz meldet die Engine als
	# "edge error(s) ... More than 2 edges tried to occupy the same map rasterization space". Die Weltkarte hat davon keine.
	# Der Index hatte sie aus zwei Gründen:
	# 1. Raster: World3D setzt seiner Karte navigation/3d/merge_rasterizer_cell_scale (Vorgabe 1,0, von der Engine auf 0,1
	#    begrenzt -> 0,025 m). Eine mit map_create neu angelegte Karte behielt ihr Anfangsraster von 0,25 m, denn Godot 4.8
	#    beta2 rechnet das Raster nur neu, wenn ein Setter einen Wert ÄNDERT (nav_map_3d.cpp), und die übernommenen
	#    Zellgrößen sind die Vorgabe. Im zehnmal gröberen Raster lagen beide Längskanten der 0,1 m schmalen Erdgeschoss-
	#    Streifen auf einem Platz: Free Roam 4 Warnungen "region synchronization had 1 edge error(s)".
	# 2. Eine Karte für alle Quellen: Gehweg und Fahrbahn haben an schrägen Bordsteinen deckungsgleiche INNERE Kanten (die
	#    0,5-m-Treppe des Backens, beide auf gleicher Höhe). Auf der Weltkarte bleibt jede in ihrer Region. Teilt eine
	#    Eimergrenze beide, wurden daraus vier freie Kanten auf einem Platz: ec01 "map synchronization had 6 edge error(s)".
	# Der Index fragt nur closest_point und sucht nie Wege: Die Warnungen störten keine Figur, standen aber bei jedem Laden
	# im Log. Mit eigener Karte je Quelle im Raster der Weltkarte trifft jede Kante nur auf ihre Partnerin aus derselben
	# Region, so wie auf der Weltkarte.
	var merge_scale := float(ProjectSettings.get_setting("navigation/3d/merge_rasterizer_cell_scale", 1.0))
	for _source in sources:
		var lk_map := NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(lk_map, NavigationServer3D.map_get_cell_size(world))
		NavigationServer3D.map_set_cell_height(lk_map, NavigationServer3D.map_get_cell_height(world))
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(lk_map, merge_scale)   # derselbe Aufruf wie World3D
		NavigationServer3D.map_set_use_edge_connections(lk_map, false)
		if NavigationServer3D.has_method("map_set_use_async_iterations"):
			NavigationServer3D.map_set_use_async_iterations(lk_map, false)
		_lk_maps.append(lk_map)
	_lk_box.resize(bucket_polys.size() * 6)
	for b in bucket_polys.size():
		var source_mesh := sources[bucket_src[b]].navigation_mesh
		var mesh := NavigationMesh.new()
		mesh.cell_size = source_mesh.cell_size
		mesh.cell_height = source_mesh.cell_height
		var nv := PackedVector3Array()
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		var index_lists: Array[PackedInt32Array] = []
		for pts: PackedVector3Array in bucket_polys[b]:
			var ni := PackedInt32Array()
			for p in pts:
				ni.append(nv.size())
				nv.append(p)
				lo = lo.min(p)
				hi = hi.max(p)
			index_lists.append(ni)
		mesh.vertices = nv
		for ni in index_lists:
			mesh.add_polygon(ni)
		var rid := NavigationServer3D.region_create()
		NavigationServer3D.region_set_use_edge_connections(rid, false)
		NavigationServer3D.region_set_transform(rid, Transform3D.IDENTITY)
		NavigationServer3D.region_set_navigation_mesh(rid, mesh)
		NavigationServer3D.region_set_map(rid, _lk_maps[bucket_src[b]])
		_lk_rids.append(rid)
		_lk_owner.append(sources[bucket_src[b]].get_rid())
		var o := b * 6
		_lk_box[o] = lo.x
		_lk_box[o + 1] = lo.y
		_lk_box[o + 2] = lo.z
		_lk_box[o + 3] = hi.x
		_lk_box[o + 4] = hi.y
		_lk_box[o + 5] = hi.z
		for cx in range(floori(lo.x / LOOKUP_CELL), floori(hi.x / LOOKUP_CELL) + 1):
			for cz in range(floori(lo.z / LOOKUP_CELL), floori(hi.z / LOOKUP_CELL) + 1):
				var cell := Vector2i(cx, cz)
				var list: PackedInt32Array = _lk_grid.get(cell, PackedInt32Array())
				list.append(b)
				_lk_grid[cell] = list
	_lk_seen.resize(_lk_rids.size())
	_lk_seen.fill(0)
	_lk_stamp = 0
	for lk_map in _lk_maps:
		NavigationServer3D.map_set_active(lk_map, true)
	_lk_state = 1
	print("Einrast-Index: %d Polygone aus %d Regionen in %d Eimern, %d Zellen, %d Karten (%d ms)" % [polygons, sources.size(),
		_lk_rids.size(), _lk_grid.size(), _lk_maps.size(), (Time.get_ticks_usec() - started) / 1000])


## Index abschalten (Grund ins Protokoll) – ab dann fragt alles wieder die Weltkarte. Nur nach dem Bau wirksam.
func _lookup_off(reason: String) -> void:
	if _lk_state <= 0:
		return
	_lk_state = -1
	print("Einrast-Index abgeschaltet: %s – closest_point fragt die Weltkarte" % reason)


func _drop_lookup() -> void:
	for rid in _lk_rids:
		NavigationServer3D.free_rid(rid)
	for lk_map in _lk_maps:
		NavigationServer3D.free_rid(lk_map)
	_lk_maps.clear()
	_lk_rids.clear()
	_lk_owner.clear()
	_lk_box = PackedFloat32Array()
	_lk_grid = {}
	_lk_seen = PackedInt32Array()
	_lk_state = 0


func _exit_tree() -> void:
	_drop_lookup()


## Steht der Index (Karte abgeglichen, Weltkarte unverändert)? Höchstens einmal je Physik-Frame gegen die Weltkarte geprüft.
func _lookup_live() -> bool:
	if _lk_state == 1:
		if not is_ready():
			return false
		for lk_map in _lk_maps:
			if NavigationServer3D.map_get_iteration_id(lk_map) <= 0:
				return false
		_lk_world_iteration = -1
		_lk_state = 2
	if _lk_state != 2:
		return false
	var frame := Engine.get_physics_frames()
	if frame == _lk_check_frame:
		return true
	_lk_check_frame = frame
	var world := get_world_3d().navigation_map
	var iteration := NavigationServer3D.map_get_iteration_id(world)
	if iteration == _lk_world_iteration:
		return true
	# Erster Blick oder die Weltkarte wurde neu abgeglichen: Trägt sie nur Regionen, die der Index kennt?
	var known := {}
	for rid in _lk_owner:
		known[rid] = true
	var foreign := 0
	for rid: RID in NavigationServer3D.map_get_regions(world):
		if not known.has(rid):
			var mesh_known := false
			for child in get_children():
				var region := child as NavigationRegion3D
				if region != null and region.get_rid() == rid:
					mesh_known = region.navigation_mesh == null or region.navigation_mesh.get_polygon_count() == 0
					break
			if not mesh_known:
				foreign += 1
	if foreign > 0:
		_lookup_off("%d fremde Region(en) auf der Weltkarte" % foreign)
		return false
	_lk_world_iteration = iteration
	return true


## Nächster Netzpunkt über den Index: Rückgabe = Eimer des Treffers (Punkt in _lk_point), -1 = Weltkarte fragen.
func _lookup(p: Vector3) -> int:
	if _lk_state <= 0 or not _lookup_live():
		lookup_misses += 1
		return -1
	var cx := floori(p.x / LOOKUP_CELL)
	var cz := floori(p.z / LOOKUP_CELL)
	var fx := p.x - float(cx) * LOOKUP_CELL
	var fz := p.z - float(cz) * LOOKUP_CELL
	var edge := minf(minf(fx, LOOKUP_CELL - fx), minf(fz, LOOKUP_CELL - fz))   # bis zum Rand der eigenen Zelle
	_lk_stamp += 1
	var stamp := _lk_stamp
	var best := -1
	var best_d2 := INF
	for ring in LOOKUP_MAX_RING + 1:
		for dz in range(-ring, ring + 1):
			var full_row := dz == -ring or dz == ring
			var dx := -ring
			while dx <= ring:
				var list: Variant = _lk_grid.get(Vector2i(cx + dx, cz + dz))
				if list != null:
					for b: int in (list as PackedInt32Array):
						if _lk_seen[b] == stamp:
							continue
						_lk_seen[b] = stamp
						var o := b * 6
						var ex := maxf(maxf(_lk_box[o] - p.x, p.x - _lk_box[o + 3]), 0.0)
						var ey := maxf(maxf(_lk_box[o + 1] - p.y, p.y - _lk_box[o + 4]), 0.0)
						var ez := maxf(maxf(_lk_box[o + 2] - p.z, p.z - _lk_box[o + 5]), 0.0)
						if ex * ex + ey * ey + ez * ez >= best_d2:
							continue
						var q := NavigationServer3D.region_get_closest_point(_lk_rids[b], p)
						var d2 := q.distance_squared_to(p)
						if d2 < best_d2:
							best_d2 = d2
							best = b
							_lk_point = q
				if full_row or ring == 0:
					dx += 1
				else:
					dx += 2 * ring
		# Alles innerhalb dieses Abstands (waagerecht) ist besucht – liegt der Treffer näher, kann nichts Besseres kommen
		var reach := edge + float(ring) * LOOKUP_CELL
		if best >= 0 and best_d2 <= reach * reach:
			lookup_hits += 1
			return best
	lookup_misses += 1
	return -1


## Prüfhilfe (Test-Harness): 2 = Index bereit, 1 = wartet auf Abgleich, 0 = keiner, -1 = abgeschaltet.
func lookup_state() -> int:
	return _lk_state


# ==============================================================================
#  BEGEHBARE ORIGINAL-OBJEKTE (Brücken, Rampen, Decks, Gleise)
# ==============================================================================
# REGEL: Die Weltkarte wird nach dem Laden NIE mehr verändert – jede Regionsänderung kostete 5,2 bis 6,5 s Standbild.
# Jedes begehbare Objekt bekommt deshalb schon beim Laden seine eigene Region und seine Zugänge, alle mit EINEM
# eigenen Layer-Bit. Beim Zerstören verschwindet nur dieses Bit aus den Layern der Figuren (kill_deck, object_layers);
# die Region bleibt tot in der Karte liegen, niemand darf sie mehr betreten. Alle Abfragen unten kommen ohne
# Navigationsserver aus, kosten O(Decks) und steigen sofort aus, wenn die Mission keine Decks hat.

## Ein begehbares Original-Objekt anmelden – NUR während des Stadtbaus, vor bake() (city_edits._finish_objects).
## deck = die begehbaren Dreiecke, solid = der Rest des Körpers (Geländer, Unterseite, Pfeiler), beide in WELT-
## Koordinaten als Dreiecksliste (drei Ecken je Dreieck). xform = Drehung + Lage des Objekts OHNE Maßstab: In diesem
## Rahmen wird gebacken, damit Recasts achsparalleles Raster am Objekt entlang liegt und der Backraum eng bleibt.
## feet = Zugänge vom Boden aufs Deck, je [Bodenpunkt, Deckpunkt] in Weltkoordinaten. routed = false (Gleise – im
## Original nicht begehbar): nur für die Höhentabelle, keine Region, kein Bit, keine Wege.
## Rückgabe: Index des Decks (für kill_deck und die Abfragen).
func add_deck(deck: PackedVector3Array, solid: PackedVector3Array, xform: Transform3D, feet: Array, routed: bool) -> int:
	var index := _decks.size()
	if _baked and routed:
		# Eine neue Region nach dem Backen hieße: Weltkarte anfassen (Sekunden Standbild) – und sie bliebe ohne Netz.
		push_warning("Navigation: add_deck nach bake() – Deck %d wird nur nachgeschlagen, bekommt keine Wege" % index)
		routed = false
	deck = _whole_triangles(deck)
	solid = _whole_triangles(solid)
	var aabb := AABB(xform.origin, Vector3.ZERO)
	if not deck.is_empty():
		aabb = _faces_aabb(deck)
		if not solid.is_empty():
			aabb = aabb.merge(_faces_aabb(solid))
	elif not solid.is_empty():
		aabb = _faces_aabb(solid)
	var entry := {
		"deck": deck, "solid": solid, "xform": xform, "feet": feet, "routed": routed, "alive": true,
		"aabb": aabb, "cells": _deck_cells(deck), "region": null, "links": [], "bit": 0, "polygons": 0,
		"killed": false,
	}
	if routed:
		# Eigenes Bit 3..30, solange Plätze frei sind; danach das Überlauf-Bit, das nie abgeschaltet wird (Brücken dort
		# bleiben nach dem Einsturz in den Wegen – der Kanten-Wächter in walker.gd hält die Figuren dann an der Kante).
		var bit := Config.NAV_LAYER_OBJECT_SHARED
		if _slot < Config.NAV_OBJECT_SLOTS:
			bit = 1 << (Config.NAV_LAYER_OBJECT_FIRST_BIT + _slot)
			_slot += 1
		elif not _shared_warned:
			_shared_warned = true
			push_warning("Navigation: mehr als %d begehbare Objekte – ab Deck %d teilen sich alle das Überlauf-Bit (nicht abschaltbar)" % [
				Config.NAV_OBJECT_SLOTS, index])
		live_object_bits |= bit
		# Die Region ist ein Kind der CityNavigation, NIE des Objekts: Das Objekt verschwindet beim Einsturz, die
		# Region muss bleiben (sonst änderte sich die Karte). Ihr Netz bekommt sie erst in bake().
		var region := NavigationRegion3D.new()
		region.name = "DeckNavigation_%d" % index
		region.navigation_layers = bit
		region.transform = xform
		if "use_async_iterations" in region:
			region.use_async_iterations = false  # mit dem ersten Abgleich da, nicht eine Iteration später
		add_child(region)
		entry["region"] = region
		entry["bit"] = bit
	_decks.append(entry)
	return index


## Ein Deck ist zerstört: Es fällt aus allen Wegen, indem sein Bit aus live_object_bits verschwindet (und nach
## dead_object_bits wandert). Die Figuren holen sich ihre Layer beim nächsten move_to über object_layers(); wer gerade
## darüber läuft, bekommt von destruction.gd einen neuen Weg (path_uses_deck).
## KEIN Aufruf an Region, Link oder Karte – gemessen kostete jede Änderung an einer Region der Weltkarte 5,2 bis 6,5 s
## Standbild. Region und Zugänge bleiben tot in der Karte liegen.
## Rückgabe: das abgeschaltete Bit; 0 für Gleise (keine Wege), für das Überlauf-Bit (teilen sich mehrere Objekte),
## für unbekannte und für schon tote Decks.
func kill_deck(index: int) -> int:
	if index < 0 or index >= _decks.size():
		return 0
	var d := _decks[index]
	# "killed" auch für ein schon VERSTECKTES Deck (set_deck_alive): Sein Bit ist bereits aus, aber es darf nie wieder
	# aufleben, wenn das Missionsskript das Objekt später zeigen will.
	d["killed"] = true
	if not d["alive"]:
		return 0
	d["alive"] = false
	_dead_decks.append(index)
	var bit: int = d["bit"]
	if not d["routed"] or bit == 0 or bit == Config.NAV_LAYER_OBJECT_SHARED:
		return 0
	live_object_bits &= ~bit
	dead_object_bits |= bit
	return bit


## Ein Deck AUS- oder wieder EINBLENDEN, ohne es zu zerstören (Missionsskript: begehbares Objekt erscheint erst per
## SPAWN oder verschwindet per REMOVE, mission_objects.gd). Dieselbe Bit-Mechanik wie kill_deck – kein Aufruf an Region,
## Link oder Karte –, aber in beide Richtungen. Ein zerstörtes Deck (kill_deck) lebt nie wieder auf.
## RÜCKFALL: Gleise und Decks auf dem Überlauf-Bit lassen sich nicht abschalten – sie gelten als versteckt (Höhentabelle,
## Klickziel), bleiben aber in den Wegen; dort hält der Kanten-Wächter in walker.gd die Figuren wie bei einem Einsturz.
## Rückgabe: das eben abgeschaltete Bit (für die Neuplanung der Figuren, destruction.queue_repath), sonst 0.
func set_deck_alive(index: int, on: bool) -> int:
	if index < 0 or index >= _decks.size():
		return 0
	var d := _decks[index]
	if bool(d["killed"]) or bool(d["alive"]) == on:
		return 0
	d["alive"] = on
	if on:
		_dead_decks.erase(index)
	elif not _dead_decks.has(index):
		_dead_decks.append(index)
	var bit: int = d["bit"]
	if not d["routed"] or bit == 0 or bit == Config.NAV_LAYER_OBJECT_SHARED:
		return 0
	if on:
		live_object_bits |= bit
		dead_object_bits &= ~bit
		return 0
	live_object_bits &= ~bit
	dead_object_bits |= bit
	return bit


## Höhe eines STEHENDEN Decks an (x, z), wenn sie höchstens DECK_NEAR_Y von near_y entfernt liegt, sonst NAN – so
## unterscheidet walker._goal_y ein Ziel auf der Brücke von einem Ziel auf der Straße darunter. routed_only = false
## zählt auch Gleise mit (steht die Figur auf einem Objekt?). Bei mehreren Decks gewinnt das nächstgelegene.
func deck_height_at(x: float, z: float, near_y: float, routed_only := true) -> float:
	if _decks.is_empty():
		return NAN
	var key := _deck_cell_of(x, z)
	var best := NAN
	var best_gap := DECK_NEAR_Y
	for d: Dictionary in _decks:
		if not d["alive"] or (routed_only and not d["routed"]):
			continue
		var box: AABB = d["aabb"]
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z:
			continue
		var cells: Dictionary = d["cells"]
		if not cells.has(key):
			continue
		var y: float = cells[key]
		var gap := absf(y - near_y)
		if gap <= best_gap:
			best_gap = gap
			best = y
	return best


## Steht p in der Nähe IRGENDEINES Decks (auch Gleis, auch zerstört)? Kasten um reach waagerecht erweitert, senkrecht
## 1 m unter bis 3 m über dem Objekt. Für die Zone des Kanten-Wächters (walker.gd, alle 0,5 s je Figur).
func near_deck(p: Vector3, reach: float) -> bool:
	if _decks.is_empty():
		return false
	for d: Dictionary in _decks:
		var box: AABB = d["aabb"]
		if p.x < box.position.x - reach or p.x > box.end.x + reach:
			continue
		if p.z < box.position.z - reach or p.z > box.end.z + reach:
			continue
		if p.y < box.position.y - 1.0 or p.y > box.end.y + 3.0:
			continue
		return true
	return false


## Liegt p auf (oder knapp über/unter) einem ZERSTÖRTEN Deck? Die Nachbarzellen zählen mit, weil ein Netzpunkt bis an
## den Rand des Decks reichen kann, wo die Zellmitte schon danebenliegt.
func in_dead_deck(p: Vector3) -> bool:
	if _decks.is_empty() or _dead_decks.is_empty():
		return false
	var key := _deck_cell_of(p.x, p.z)
	for i in _dead_decks:
		var d := _decks[i]
		var box: AABB = d["aabb"]
		if p.x < box.position.x - DECK_CELL or p.x > box.end.x + DECK_CELL:
			continue
		if p.z < box.position.z - DECK_CELL or p.z > box.end.z + DECK_CELL:
			continue
		var cells: Dictionary = d["cells"]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var k := key + Vector2i(dx, dz)
				if cells.has(k) and absf(float(cells[k]) - p.y) <= DECK_NEAR_Y:
					return true
	return false


## Klickziel korrigieren (main._handle_move_click, nach closest_point): map_get_closest_point beachtet KEINE Layer
## und rastet deshalb auch auf die tote Region einer eingestürzten Brücke ein – ein Ziel in der Luft, das niemand
## mehr erreicht. Liegt das Ziel auf einem toten Deck und mehr als 0,5 m über dem Boden, gilt der Boden darunter.
func click_fix(target: Vector3) -> Vector3:
	if _decks.is_empty() or _dead_decks.is_empty():
		return target
	var ground := Terrain.ground_at(target.x, target.z)
	if target.y - ground <= 0.5 or not in_dead_deck(target):
		return target
	var fixed := closest_point(Vector3(target.x, ground, target.z))
	# War der Boden unter dem Deck ausgespart (niedriger als WALK_UNDER_CLEARANCE), rastet auch der Bodenpunkt wieder
	# aufs tote Deck – dann eben der blanke Bodenpunkt; der Weg dorthin endet am nächsten erreichbaren Punkt.
	if fixed.y - Terrain.ground_at(fixed.x, fixed.z) > 0.5 and in_dead_deck(fixed):
		return Vector3(target.x, ground, target.z)
	return fixed


## Navigations-Layer einer Figur mit den Bits aller STEHENDEN Objekte: Wer draußen laufen darf (Gehweg oder
## Fahrbahn), darf auch über Brücken und Rampen und durch offene Durchgänge; zerstörte, versteckte und geschlossene
## fallen heraus. Innenraum- und Etagen-Layer ohne
## WALKWAY/ROAD bleiben, wie sie sind. walker.move_to vergleicht das Ergebnis mit den aktuellen Layern und setzt nur
## bei einem Unterschied neu (jede Zuweisung erzwingt einen neuen Weg).
func object_layers(layers: int) -> int:
	if (_decks.is_empty() and _passages.is_empty()) or (layers & (Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD)) == 0:
		return layers
	return (layers & ~Config.NAV_LAYER_OBJECTS) | live_object_bits


## RIDs, an denen ein Weg über dieses Deck zu erkennen ist: seine Region und alle seine Zugänge.
func deck_rids(index: int) -> Array[RID]:
	var rids: Array[RID] = []
	if index < 0 or index >= _decks.size():
		return rids
	var d := _decks[index]
	var region: NavigationRegion3D = d["region"]
	if region != null and is_instance_valid(region):
		rids.append(region.get_rid())
	for link: Variant in d["links"]:
		if is_instance_valid(link):
			rids.append((link as NavigationLink3D).get_rid())
	return rids


## Führt der RESTLICHE Weg dieses Agenten über das Deck? Nur solche Figuren bekommen nach einem Einsturz sofort einen
## neuen Weg (destruction.gd, gedrosselt) – alle anderen verlieren das Bit erst beim nächsten move_to, ohne Kosten.
## Liest path_rids des letzten Ergebnisses (NavigationAgent3D liefert sie in der Vorgabe PATH_METADATA_INCLUDE_ALL mit).
func path_uses_deck(agent: NavigationAgent3D, index: int) -> bool:
	if _decks.is_empty() or agent == null or index < 0 or index >= _decks.size():
		return false
	var rids := deck_rids(index)
	if rids.is_empty():
		return false
	var result := agent.get_current_navigation_result()
	if result == null:
		return false
	var owners := result.path_rids
	for i in range(maxi(agent.get_current_navigation_path_index() - 1, 0), owners.size()):
		if rids.has(owners[i]):
			return true
	return false


## Prüfhilfen (Test-Harness): Zahl der Decks, ihr Bit, ihre Region und die Polygonzahl ihres Netzes.
func deck_count() -> int:
	return _decks.size()


func deck_bit(index: int) -> int:
	if index < 0 or index >= _decks.size():
		return 0
	return int(_decks[index]["bit"])


func deck_region(index: int) -> RID:
	if index < 0 or index >= _decks.size():
		return RID()
	var region: NavigationRegion3D = _decks[index]["region"]
	return region.get_rid() if region != null and is_instance_valid(region) else RID()


func deck_polygons(index: int) -> int:
	if index < 0 or index >= _decks.size():
		return 0
	return int(_decks[index]["polygons"])


# ==============================================================================
#  DURCHGÄNGE BEWEGLICHER MISSIONSOBJEKTE (Tore, Schranken, Barrikaden)
# ==============================================================================
# Ein Objekt, das das Missionsskript bewegt, erscheinen oder verschwinden lässt (MissionData.dynamic_objects), backt
# KEIN festes Loch ins Wegenetz: city_edits blendet seine Körper beim Backen aus, stanzt die Grundfläche aus Gehweg und
# Fahrbahn und legt in das Loch einen Durchgang – EIN Polygon in einer eigenen Region mit eigenem Objekt-Bit, nicht
# gebacken (Recasts Erosion um den Agentenradius ließe von einem 0,3 m dicken Tor nichts übrig), sondern direkt gesetzt
# wie die Zebrastreifen. Mit Gehweg und Fahrbahn verbindet ihn der Kantenabstand der Karte (EDGE_CONNECTION_MARGIN).
# Zu/auf geht er wie ein Deck nur über sein Bit (object_layers) – die Weltkarte wird nach dem Laden nie angefasst.
# Die Bits kommen aus demselben Vorrat wie die der Decks (Config.NAV_OBJECT_SLOTS) und werden VOR ihnen vergeben
# (city_edits ruft add_passage vor add_deck): Ein Deck ohne eigenes Bit bleibt begehbar (Überlauf-Bit), ein Tor ohne
# eigenes Bit hätte gar keinen Durchgang.

## Einen Durchgang anmelden – NUR während des Stadtbaus, vor bake(). footprint = konvexes Polygon in Weltkoordinaten
## (Ecken auf Laufhöhe), open = Anfangszustand (offen, wenn das Objekt erst später erscheint).
## Rückgabe: Index des Durchgangs, oder -1 als RÜCKFALL (kein Objekt-Bit mehr frei, nach bake(), kein Polygon). Der
## Aufrufer stanzt dann auch kein Loch: Die Wege führen durch das Objekt, Figuren laufen physikalisch dagegen.
func add_passage(footprint: PackedVector3Array, open := false) -> int:
	if _baked:
		push_warning("Navigation: add_passage nach bake() – kein Durchgang (die Weltkarte bleibt nach dem Laden unberührt)")
		return -1
	if footprint.size() < 3:
		return -1
	if _slot >= Config.NAV_OBJECT_SLOTS:
		if not _passage_warned:
			_passage_warned = true
			push_warning("Navigation: kein Objekt-Bit mehr frei – Durchgang %d und weitere ohne schaltbaren Weg" % _passages.size())
		return -1
	var bit := 1 << (Config.NAV_LAYER_OBJECT_FIRST_BIT + _slot)
	_slot += 1
	var index := _passages.size()
	var mesh := NavigationMesh.new()
	# Raster der KARTE, nicht das Backraster – wie die Zebrastreifen (_make_polygon_region)
	mesh.cell_size = MAP_CELL
	mesh.cell_height = MAP_CELL
	_add_polygon(mesh, footprint.duplicate())
	# Kind der CityNavigation, NIE des Objekts: Das Objekt kann eingestürzt und freigegeben werden, die Region muss
	# bleiben (sonst änderte sich die Karte). Ihr Netz bekommt sie erst in bake().
	var region := NavigationRegion3D.new()
	region.name = "PassageNavigation_%d" % index
	region.navigation_layers = bit
	if "use_async_iterations" in region:
		region.use_async_iterations = false  # mit dem ersten Abgleich da, nicht eine Iteration später
	add_child(region)
	_passages.append({"region": region, "mesh": mesh, "bit": bit, "open": open})
	if open:
		live_object_bits |= bit
	else:
		dead_object_bits |= bit   # geschlossen: auch Umweg- und Sprungsuche (walker.gd) meiden ihn
	return index


## Durchgang öffnen (Objekt versteckt oder weggefahren) oder schließen (Objekt steht im Weg). Nur Bits – kein Aufruf
## an Region oder Karte. Figuren holen sich das neue Bit beim nächsten move_to (object_layers); wer beim Schließen
## gerade hindurch will, plant über destruction.queue_repath neu (path_uses_passage).
## Rückgabe: das eben abgeschaltete Bit beim Schließen, sonst 0.
func set_passage_open(index: int, open: bool) -> int:
	if index < 0 or index >= _passages.size():
		return 0
	var p := _passages[index]
	if bool(p["open"]) == open:
		return 0
	p["open"] = open
	var bit: int = p["bit"]
	if open:
		live_object_bits |= bit
		dead_object_bits &= ~bit
		return 0
	live_object_bits &= ~bit
	dead_object_bits |= bit
	return bit


func is_passage_open(index: int) -> bool:
	if index < 0 or index >= _passages.size():
		return false
	return bool(_passages[index]["open"])


## Führt der RESTLICHE Weg dieses Agenten durch den Durchgang? (Wie path_uses_deck – nur solche Figuren planen beim
## Schließen sofort neu.)
func path_uses_passage(agent: NavigationAgent3D, index: int) -> bool:
	if agent == null or index < 0 or index >= _passages.size():
		return false
	var region: NavigationRegion3D = _passages[index]["region"]
	if region == null or not is_instance_valid(region):
		return false
	var rid := region.get_rid()
	var result := agent.get_current_navigation_result()
	if result == null:
		return false
	var owners := result.path_rids
	for i in range(maxi(agent.get_current_navigation_path_index() - 1, 0), owners.size()):
		if owners[i] == rid:
			return true
	return false


## Prüfhilfen (Test-Harness): Zahl der Durchgänge und ihr Bit.
func passage_count() -> int:
	return _passages.size()


func passage_bit(index: int) -> int:
	if index < 0 or index >= _passages.size():
		return 0
	return int(_passages[index]["bit"])


## Die Netze aller Durchgänge zuweisen (aus bake(), vor dem ersten Abgleich der Karte – wie die Zebrastreifen).
func _bake_passages() -> void:
	if _passages.is_empty():
		return
	var open := 0
	for p: Dictionary in _passages:
		var region: NavigationRegion3D = p["region"]
		if region != null and is_instance_valid(region):
			region.navigation_mesh = p["mesh"]
		if bool(p["open"]):
			open += 1
	print("Durchgänge: %d schaltbar (%d offen)" % [_passages.size(), open])


## Haken (Freiform überschreibt sie): Wie weit die Gehwegkante vor den Fassaden bleibt (0 = Hindernis unverändert) und mit
## welchem Kantenfehler das Gehweg-Netz vereinfacht wird. Die freie Karte hat ihre eigenen Werte (EDGE_MAX_ERROR 0,5) und
## wurde mit dem Fassadenabstand nicht geprüft.
func _facade_clearance() -> float:
	return FACADE_CLEARANCE


func _sidewalk_edge_error() -> float:
	return SIDEWALK_EDGE_ERROR


## Stanz-Hindernisse der Häuser (Rechtecke "Building_*" unter den Gehwegen) für das Backen um FACADE_CLEARANCE nach
## außen schieben (Ecken von der Mitte weg). Rückgabe: [Hindernis, alte Ecken] je Hindernis für _restore_facade_carves.
## Nur 4-Eck-Hindernisse mit Mittelpunkt im Ursprung des Gebäudekörpers (_add_nav_carving) – Wahrzeichen und freie
## Formen bleiben, wie sie sind.
func _inflate_facade_carves() -> Array:
	var saved: Array = []
	var clearance := _facade_clearance()
	if clearance <= 0.0:
		return saved
	for body in sidewalks.get_children():
		if not String(body.name).begins_with("Building_"):
			continue
		for child in body.get_children():
			var obstacle := child as NavigationObstacle3D
			if obstacle == null or not obstacle.carve_navigation_mesh or not obstacle.affect_navigation_mesh:
				continue
			var old: PackedVector3Array = obstacle.vertices
			if old.size() != 4:
				continue
			var bigger := PackedVector3Array()
			for v in old:
				bigger.append(Vector3(v.x + signf(v.x) * clearance, v.y, v.z + signf(v.z) * clearance))
			saved.append([obstacle, old])
			obstacle.vertices = bigger
	return saved


func _restore_facade_carves(saved: Array) -> void:
	for pair: Array in saved:
		if is_instance_valid(pair[0]):
			(pair[0] as NavigationObstacle3D).vertices = pair[1]


## Körper der begehbaren Objekte für das Backen von Gehweg und Fahrbahn auf Layer 0 (siehe NAV_EXCLUDE_GROUP).
## Rückgabe: [Körper, alte Layer] je Körper für _restore_after_bake.
func _exclude_from_bake() -> Array:
	var saved: Array = []
	if not is_inside_tree():
		return saved
	for node in get_tree().get_nodes_in_group(NAV_EXCLUDE_GROUP):
		var body := node as CollisionObject3D
		if body == null:
			continue
		saved.append([body, body.collision_layer])
		body.collision_layer = 0
	return saved


func _restore_after_bake(saved: Array) -> void:
	for pair: Array in saved:
		if is_instance_valid(pair[0]):
			(pair[0] as CollisionObject3D).collision_layer = int(pair[1])


## Alle Decks backen und an den Boden anschließen (aus bake(), vor dem ersten Abgleich der Karte).
func _bake_decks() -> void:
	if _decks.is_empty():
		return
	var started := Time.get_ticks_msec()
	var routed := 0
	var own := 0
	var tracks := 0
	var polygons := 0
	for i in _decks.size():
		var d := _decks[i]
		if not d["routed"]:
			tracks += 1
			continue
		routed += 1
		if int(d["bit"]) != Config.NAV_LAYER_OBJECT_SHARED:
			own += 1
		polygons += _bake_deck(i)
		_link_deck(i)
	print("Decks: %d begehbar (%d eigene Bits), %d Gleise, %d Zugänge, %d Polygone in %d ms" % [
		routed, own, tracks, _deck_links, polygons, Time.get_ticks_msec() - started])


## EIN Deck im eigenen Rahmen (xform) backen, synchron (5–20 ms).
## QUELLE: das eigene Deck BEIDSEITIG – Recast erkennt „begehbar“ an der Wicklung, so ist sie egal; beide Seiten
## ergeben dieselbe Spanne, und beim Verschmelzen gewinnt begehbar –, dazu der eigene Körper und von jedem Nachbardeck,
## dessen Kasten den eigenen samt Naht berührt, Deck (beidseitig) und Körper: Geländer und ein Deck darüber begrenzen
## die Kopfhöhe, das Nachbardeck bildet die Naht.
## NAHT OHNE ZUSCHNITT: Der Backraum (filter_baking_aabb) ist der Kasten der EIGENEN Deckflächen plus DECK_SEAM
## waagerecht. Recast erodiert die Lauffläche um den Agentenradius (0,5) vom Rand des Backraums, das Netz endet also
## 0,1 m jenseits der Naht – das des Nachbarn ebenso von der anderen Seite. Zwei parallele freie Kanten 0,2 m
## auseinander verbindet die Karte (EDGE_CONNECTION_MARGIN 1,0). Fällt ein Abschnitt, geht nur SEIN Bit.
## Hang: Config.DECK_MAX_SLOPE_DEG (35°) – die Original-Rampen haben 26–28°, mit der Hanggrenze 25° fielen sie aus dem
## Netz. Ausdrücklich gesetzt: Bei Zelle und Stufe 0,25 ließe Recast sonst rund 40° durch.
func _bake_deck(index: int) -> int:
	var d := _decks[index]
	var region: NavigationRegion3D = d["region"]
	var deck: PackedVector3Array = d["deck"]
	if region == null or deck.is_empty():
		return 0
	var xform: Transform3D = d["xform"]
	var inv := xform.affine_inverse()
	var src := NavigationMeshSourceGeometryData3D.new()
	_add_deck_source(src, d, inv)
	# Nachbarn: auch senkrecht um den Backraum erweitert, sonst schnitte ein flaches Deck (Kasten ohne Höhe) nie
	var box: AABB = d["aabb"]
	var near := AABB(box.position - Vector3(DECK_SEAM, DECK_AABB_DOWN, DECK_SEAM),
		box.size + Vector3(2.0 * DECK_SEAM, DECK_AABB_DOWN + DECK_AABB_UP, 2.0 * DECK_SEAM))
	for j in _decks.size():
		if j != index and near.intersects(_decks[j]["aabb"]):
			_add_deck_source(src, _decks[j], inv)
	var crop := _faces_aabb(deck, inv)
	crop.position -= Vector3(DECK_SEAM, DECK_AABB_DOWN, DECK_SEAM)
	crop.size += Vector3(2.0 * DECK_SEAM, DECK_AABB_DOWN + DECK_AABB_UP, 2.0 * DECK_SEAM)
	var mesh := NavigationMesh.new()
	# Raster der KARTE (0,25): Das Deck ist klein, das Stadt-Backraster 0,5 wäre hier zu grob für Stufen und Rampen
	mesh.cell_size = MAP_CELL
	mesh.cell_height = MAP_CELL
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = Config.DECK_MAX_SLOPE_DEG
	mesh.region_min_size = DECK_REGION_MIN
	mesh.filter_baking_aabb = crop
	NavigationServer3D.bake_from_source_geometry_data(mesh, src)
	region.navigation_mesh = mesh
	if is_inside_tree():
		region.global_transform = xform  # die Netzecken sind lokal, die Region trägt den Rahmen
	d["polygons"] = mesh.get_polygon_count()
	return int(d["polygons"])


## Deck und Körper eines Decks im Rahmen inv in die Backquelle legen (Deck beidseitig, siehe _bake_deck).
static func _add_deck_source(src: NavigationMeshSourceGeometryData3D, d: Dictionary, inv: Transform3D) -> void:
	var deck: PackedVector3Array = d["deck"]
	if not deck.is_empty():
		src.add_faces(deck, inv)
		src.add_faces(_flipped(deck), inv)
	var solid: PackedVector3Array = d["solid"]
	if not solid.is_empty():
		src.add_faces(solid, inv)


## Zugänge eines Decks: je Fuß ein NavigationLink3D in beide Richtungen, Kind der CityNavigation (nie des Objekts –
## siehe add_deck). Layer = Bit des Decks, also mit ihm zusammen abgeschaltet. Anschluss per Link statt über eine
## überlappende Schürze: Der Link rastet an beiden Enden auf das nächste Polygon (Boden bzw. Deck, 1 m hinter der Kante).
func _link_deck(index: int) -> void:
	var d := _decks[index]
	var links: Array = d["links"]
	for foot in d["feet"]:
		if not (foot is Array) or (foot as Array).size() < 2:
			continue
		if not (foot[0] is Vector3) or not (foot[1] is Vector3):
			continue
		var link := NavigationLink3D.new()
		link.name = "DeckLink_%d_%d" % [index, links.size()]
		link.bidirectional = true
		link.navigation_layers = int(d["bit"])
		link.start_position = to_local(foot[0])
		link.end_position = to_local(foot[1])
		add_child(link)
		links.append(link)
		_deck_links += 1


## Höhentabelle eines Decks: je DECK_CELL-Zelle (Welt) die höchste Deckfläche über der Zellmitte (Punkt im Dreieck,
## Höhe baryzentrisch). Ein Dreieck, das keine Zellmitte trifft (schmaler als eine Zelle), trägt wenigstens seinen
## Schwerpunkt ein. Senkrechte Dreiecke zählen nicht. Einmal beim Laden, danach nur Nachschlagen.
static func _deck_cells(deck: PackedVector3Array) -> Dictionary:
	var cells := {}
	for t in range(0, deck.size() - 2, 3):
		var a := deck[t]
		var b := deck[t + 1]
		var c := deck[t + 2]
		var den := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(den) < 1e-8:
			continue
		var hit := false
		var x0 := floori(minf(a.x, minf(b.x, c.x)) / DECK_CELL)
		var x1 := floori(maxf(a.x, maxf(b.x, c.x)) / DECK_CELL)
		var z0 := floori(minf(a.z, minf(b.z, c.z)) / DECK_CELL)
		var z1 := floori(maxf(a.z, maxf(b.z, c.z)) / DECK_CELL)
		for cx in range(x0, x1 + 1):
			var px := (float(cx) + 0.5) * DECK_CELL
			for cz in range(z0, z1 + 1):
				var pz := (float(cz) + 0.5) * DECK_CELL
				var w1 := ((b.z - c.z) * (px - c.x) + (c.x - b.x) * (pz - c.z)) / den
				var w2 := ((c.z - a.z) * (px - c.x) + (a.x - c.x) * (pz - c.z)) / den
				var w3 := 1.0 - w1 - w2
				if w1 < -1e-4 or w2 < -1e-4 or w3 < -1e-4:
					continue
				var y := w1 * a.y + w2 * b.y + w3 * c.y
				var key := Vector2i(cx, cz)
				if not cells.has(key) or y > float(cells[key]):
					cells[key] = y
				hit = true
		if not hit:
			var m := (a + b + c) / 3.0
			var mkey := _deck_cell_of(m.x, m.z)
			if not cells.has(mkey) or m.y > float(cells[mkey]):
				cells[mkey] = m.y
	return cells


static func _deck_cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / DECK_CELL), floori(z / DECK_CELL))


## Kasten um alle Ecken einer Dreiecksliste, wahlweise erst in den Rahmen xf gelegt.
static func _faces_aabb(faces: PackedVector3Array, xf := Transform3D.IDENTITY) -> AABB:
	if faces.is_empty():
		return AABB()
	var box := AABB(xf * faces[0], Vector3.ZERO)
	for v in faces:
		box = box.expand(xf * v)
	return box


## Dieselben Dreiecke mit umgekehrter Wicklung (für das beidseitige Deck).
static func _flipped(faces: PackedVector3Array) -> PackedVector3Array:
	var out := faces.duplicate()
	for t in range(0, out.size() - 2, 3):
		out[t + 1] = faces[t + 2]
		out[t + 2] = faces[t + 1]
	return out


## add_faces verlangt ganze Dreiecke – ein angebrochener Rest (Fehler beim Aufrufer) wird abgeschnitten, statt das
## ganze Backen scheitern zu lassen.
static func _whole_triangles(faces: PackedVector3Array) -> PackedVector3Array:
	var extra := faces.size() % 3
	if extra == 0:
		return faces
	push_warning("Navigation: Dreiecksliste mit %d überzähligen Ecken – abgeschnitten" % extra)
	return faces.slice(0, faces.size() - extra)
