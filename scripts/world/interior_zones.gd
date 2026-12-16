extends RefCounted
## interior_zones.gd – ZONENPLANER für große Räume (Baustelle "lieblos ist das sonst. mehr varianz").
##
## Der Baukasten (interior_kit.gd) füllte jede große Zelle mit EINEM Reihenraster: 2800 m² Büro waren siebzig
## gleiche Viererblöcke in einer Richtung, 2800 m² Labor siebzig gleiche Arbeitstische. Aus 12 bis 70 m Höhe
## bei 50° Kameraneigung liest man aber keine Möbel, sondern FARBFLÄCHEN auf dem Boden, SILHOUETTEN
## verschiedener Höhe, LEUCHTAKZENTE, FREIRAUM (Gassen, Lounges) und ASYMMETRIE – und genau das tötet ein
## Teppich aus einem Objekt. Deshalb schneidet dieser Planer jede große Zelle in einen GRUNDRISS:
##
##   1. HAUPTGASSE (2,5 m) von der Außentür bzw. vom Aufzug durch die Zelle, links und rechts davon
##      rekursiv geteilte Blöcke mit NEBENGASSEN (2,0 m). Teilverhältnis gewürfelt zwischen 0,35 und 0,65 –
##      nie mittig, sonst entstünde wieder ein Raster, nur gröber. Zonen sind 7 bis 17 m breit, in Zellen
##      unter 650 m² 5,5 bis 12 m (sonst bliebe eine 500-m²-Etage bei zwei Zonen stehen).
##   2. Jede Zone bekommt ein THEMA aus den beiden Vignetten-Dateien (THEMES[use_key]): nach Gewicht, mit
##      min_side und max_share, NIE dasselbe Thema in zwei Nachbarzonen und hart gedeckelt auf 30 % der
##      Etagenfläche je Thema. Solange ein passendes Thema auf der Etage noch NICHT vorkommt, wird nur unter
##      den unbenutzten gewürfelt, danach verlieren benutzte Themen Gewicht – Vielfalt geht vor Verteilung.
##      Das ERSTE Thema einer Nutzung ist ihre Handschrift (wie der erste Eintrag in TYPE_USES): Es kommt
##      auf jeder Etage mindestens einmal vor, und zwar in der größten Zone, in die es passt.
##   3. Jede Zone zeichnet sich auf den Boden: ein FARBFELD in der Akzentfarbe des Themas (dunkel,
##      entsättigt, aus einem festen Satz von Tönen) und EINE Kantenbehandlung an zwei Gassenseiten –
##      LED-Bodenleisten, Glasbrüstung mit Leuchtkante, Pflanztröge mit Leuchtbeet, Kabelgraben mit
##      Leuchtgitter oder nichts. Die Hauptgasse bekommt eine Leitlinie.
##   4. HOLO-FEATURES (Säule, Globus, Projektionskreuz) an Gassenkreuzungen – "hologramme auch im
##      innenraum, cyberpunk überall". Höchstens drei Hologramm-Materialien je Etage (jedes ist ein eigenes
##      ShaderMaterial und damit ein eigener Draw Call). Dazu KLEINE Holo-Stücke (holo_small: schlanke Säule,
##      Wandprojektor, Tischprojektor) für alle Räume, die nicht an den Planer gehen – der Baukasten stellt sie
##      VOR seiner Einrichtung, damit auch die 4-x-4-m-Bude noch eins bekommt. Keine Etage ohne Hologramm.
##   5. Erst dann richtet die Vignette die Zone ein – mit der ZONE als Zelle, also nie in einer Gasse, und
##      mit einem ANTEILIGEN MESH-BUDGET (Floor.budget): Ohne den Anteil fräße die erste Zone das ganze
##      Etagenbudget, und die letzten zehn stünden leer.
##   6. THEMENRÄUME (furnish_room): Ein kleiner Raum mit echten Wänden wird als EINE Zone mit einem Thema
##      eingerichtet – ohne Gassen, Kanten und großes Feature. Der größte Raum der Etage trägt dabei die
##      Handschrift der Nutzung (fits_room). So kommen die Vignetten auch in die Hälfte der Stadt, deren Etagen
##      nie 120 m² am Stück haben.
##
## Warum die Floor f UNTYPISIERT hereinkommt: interior_kit.gd lädt diese Datei vor, diese die beiden
## Vignetten-Dateien. Lüde eine davon interior_kit.gd, wäre das ein Ring, und Godot bricht Ringe aus
## preload() mit einem Parse-Fehler ab. Benutzt wird von f nur, was im Dateikopf der Floor steht – plus
## die Felder, die der Baukasten eigens für den Planer führt: zoning (Zustand je Etage), budget,
## door_point, lift_zone und lift_n. Den fertigen Plan hängt der Baukasten als Meta "zones" an den
## Wurzelknoten der Etage ([{"rect", "cell", "theme", "edge"}]).
##
## Gemessen (Autoload-Test, zehn Nutzungen, vier Seeds, Etagen 0 und 1): 53 x 53 m ergeben 12 bis 26 Zonen
## mit mindestens 8 Themen, größtes Thema höchstens 21 % der Etagenfläche; 20 x 26 m im Erdgeschoss mindestens
## 4 Zonen und 4 Themen. Der Planer allein kostet in einer 53-m-Halle 120 bis 160 Meshes und 3 bis 4 ms.
## Zweite Runde (Stichprobe 80 Häuser der Stadt, 146 Etagen): 0 ohne Hologramm (vorher 69), gleiche Themen über
## Eck 0 von 50 Hallen (vorher 23 – CORNER_REACH), Gassenpunkte unter Möbeln 0 von 200 je Halle (vorher bis 4 –
## _clear_cut und interior_kit._guard_lane).
##
## Regeln wie im Baukasten: gewürfelt wird NUR aus f.rng; alle Möbelmaße sind fest (MeshFactory cacht
## nach Maßen); Farbfelder und Leisten sind EIN Einheitsmesh, über node.scale gestreckt (nur Hüllenteile
## über f.add – ein skaliertes Möbel kippte beim Umrennen falsch); kein einziges Light3D, alles leuchtet
## selbst (Flächen bis 2,0, Leisten 2,25 bis 3,0, keine Leiste schmaler als 0,2 m).

const Config = preload("res://scripts/config.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VignettesWork = preload("res://scripts/world/interior_vignettes_work.gd")
const VignettesLife = preload("res://scripts/world/interior_vignettes_life.gd")

const SIDES_2D := [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]
const FLOOR_TOP := 0.03            # wie interior_kit.FLOOR_TOP (Oberkante Fußboden)

## --- Grundriss ------------------------------------------------------------------------------------------
const SPLIT_AREA := 120.0          # kleinere Zellen bleiben EINE Zone
const MIN_SIDE := 7.0              # schmaler wird keine Zone geschnitten (ein Thema braucht Platz für eine Gruppe)
## Ab dieser Kantenlänge MUSS geteilt werden; zwischen 2 * MIN_SIDE + Gasse und MAX_SIDE entscheidet ein Wurf.
## 17 statt 16: mit 16 zerfiel eine 53-m-Halle in über zwanzig fast gleich kleine Felder um 9 x 9 m – wieder
## ein Raster. Der Spielraum bis 17 lässt einzelne große Zonen stehen, und die Größen streuen sichtbar.
const MAX_SIDE := 17.0
## Kleine Zellen (unter SMALL_CELL) schneiden feiner: Eine 500-m²-Etage soll mindestens vier Zonen und drei
## Themen zeigen, mit 7 bis 17 m wären es zwei. 5,5 m reichen den Vignetten – fast alle Themen beider Dateien
## verlangen eine min_side zwischen 4 und 6 m.
const SMALL_CELL := 650.0
const MIN_SIDE_SMALL := 5.5
const MAX_SIDE_SMALL := 12.0
const MAIN_AISLE := 2.5
const SIDE_AISLE := 2.0
const RATIO_MIN := 0.35
const RATIO_MAX := 0.65
const MAX_DEPTH := 8               # Notbremse der Rekursion (53 m brauchen vier Ebenen)
const LIFT_TRIM_MIN := 1.5         # m² Überlappung mit der Aufzugszone, ab der eine Zone zurückweicht
const LIFT_TRIM_KEEP := 0.6        # ... aber nur, wenn ihr danach noch so viel ihrer Fläche bleibt

## --- Themen ---------------------------------------------------------------------------------------------
const THEME_CAP := 0.30            # kein Thema über 30 % der Etagenfläche
const REPEAT_PENALTY := 2.0        # Gewicht / (1 + Strafe * bisherige Zonen dieses Themas)
const NEIGHBOUR_REACH := 1.5       # halbe Suchweite über die Gasse (breiteste Gasse 2,5 m)
## ÜBER ECK: Zwei Zonen, die sich an einer Gassenkreuzung diagonal gegenüberliegen (Abstand der Rechtecke unter
## 3 m – zwei Nebengassen ergeben 2,83 m), sollen möglichst auch verschiedene Themen haben. Das ist eine WEICHE
## Regel (eigene Stufe in _assign, fällt vor dem Flächendeckel): Als harter Ausschluss wäre sie bei acht Themen
## und bis zu acht Nachbarn je Zone oft unerfüllbar.
const CORNER_REACH := 3.0
const ROOM_SLACK := 0.5            # so viel schmaler als min_side darf der größte Raum für die Handschrift sein
const MIN_ZONE_MESHES := 30        # so viel bekommt jede Zone mindestens, solange die Etage noch Budget hat
## Gassen weichen Stücken aus, die der Baukasten VOR dem Plan an eine Wand gestellt hat (Kassenreihe, Ladentheke,
## Leitstand): Die Schnittlage wandert in 0,5-m-Schritten, bis die Gasse frei ist – Nebengassen beliebig weit
## (innerhalb der erlaubten Zonenbreiten), die Hauptgasse höchstens 3 m, sie soll weiter auf Tür oder Aufzug zeigen.
const CUT_STEP := 0.5
const UNSPLIT_STRETCH := 1.25      # bis zu diesem Vielfachen der größten Zonenkante bleibt ein Block notfalls ungeteilt
const CUT_TRIES := 16
const MAIN_SHIFT_MAX := 3.0

## --- Boden und Kanten -----------------------------------------------------------------------------------
const PATCH_INSET := 0.12
const PATCH_LIFT := 0.003          # über dem Boden, UNTER Teppichen (+0,005) und Gittern (+0,01)
const STRIP_WIDTH := 0.22          # schmaler als 0,2 m flimmert bei halber Renderauflösung
## Leiste der Zonenkanten und der Hauptgasse. Sie lag bei 2,25 über der Glow-Schwelle 1,6 und gehörte
## damit zu dem Netz aus Leuchtlinien, das den Grundriss als Schaltplan lesen ließ (siehe
## interior_kit.EDGE_ENERGY). 1,5 bleibt eine helle Leiste, blüht aber nicht.
const STRIP_ENERGY := 0.8
const MARGIN := 0.4                # Streifen AUSSEN an der Zonenkante (in der Gasse) für Brüstung und Tröge
## Brüstungsfeld und Trog sind LANG (3 m / 2,6 m): Jedes Feld ist ein eigenes Möbelstück, das building_interiors
## bei combat/props.gd anmeldet (Kollisionsquader, Ausweichhindernis). Mit 2-m-Feldern kamen in einer 53-m-Halle
## gut siebzig Stücke allein von den Kanten – ein Drittel davon reicht für dasselbe Bild.
const GLASS := Vector3(2.9, 0.9, 0.06)
const GLASS_CAP := Vector3(2.9, 0.06, 0.2)
const TROUGH := Vector3(2.6, 0.45, 0.35)
const TROUGH_BED := Vector3(2.5, 0.03, 0.27)
const TROUGH_PLANT_RADIUS := 0.28
const TROUGH_PLANT_HEIGHT := 0.5
const TRENCH_WIDTH := 0.6
const TRENCH_GRID := 0.4

## --- Holo-Features --------------------------------------------------------------------------------------
## GROSSE Features (2,0 bis 2,4 m hoch, an Gassenkreuzungen): eines je Etage, ab HOLO_AREA_2 zwei, ab HOLO_AREA_3
## drei (mehr nie: je Feature bis zu zwei eigene Shader-Draw-Calls). KLEINE Holo-Stücke (holo_small: schlanke
## Säule, Wandprojektor, Tischprojektor) stellt der Baukasten in die Räume, die NICHT an den Planer gehen – seit
## "cyberpunk überall" gibt es keine Mindestfläche mehr: 53 % der Häuser der Stadt haben unter 120 m² Etage, und
## genau die blieben vorher ohne ein einziges Hologramm.
const HOLO_AREA_2 := 700.0
const HOLO_AREA_3 := 1500.0
const HOLO_SPACING := 12.0         # Mindestabstand zweier Features
const HOLO_CORNER := 3.4           # Kantenlänge der Zonenecke an einer Gassenkreuzung, in der ein Feature steht
const HOLO_SMALL_CELL := 100.0     # darunter nur die schlanke Säule (1,4 m Stellfläche)
const PANEL := Vector2(1.8, 1.2)
const PANEL_SMALL := Vector2(1.2, 0.8)   # Wandprojektor: gleiches Seitenverhältnis wie PANEL, also dasselbe Material
const PANEL_TILT := 0.3                  # so weit lehnt die Wandprojektion nach hinten (zur Kamera, die von oben schaut)


# ==============================================================================
#  SCHNITTSTELLE
# ==============================================================================

## Gibt es für diese Nutzung überhaupt Themen? Der Baukasten fragt das, BEVOR er eine große Zelle hierher
## schickt – sonst bliebe sie leer, wenn eine Vignetten-Datei eine Nutzung (noch) nicht kennt.
static func has_themes(use_key: String) -> bool:
	return not themes_for(use_key).is_empty()


## Themen beider Vignetten-Dateien für eine Nutzung, bereinigt und mit "provider" (0 = work, 1 = life).
## Die Reihenfolge bleibt erhalten: Das erste Thema ist die Handschrift der Nutzung (siehe _assign).
static func themes_for(use_key: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var tables: Array = [VignettesWork.THEMES, VignettesLife.THEMES]
	for provider in tables.size():
		var table: Dictionary = tables[provider]
		if not table.has(use_key):
			continue
		var entries: Array = table[use_key]
		for item: Variant in entries:
			if not item is Dictionary:
				continue
			var entry: Dictionary = item
			var key := String(entry.get("key", ""))
			if key == "":
				continue
			list.append({
				"key": key,
				"weight": maxf(float(entry.get("weight", 1.0)), 0.01),
				"min_side": float(entry.get("min_side", 0.0)),
				"max_share": clampf(float(entry.get("max_share", 1.0)), 0.01, 1.0),
				"accent": String(entry.get("accent", "neon")),
				"provider": provider,
			})
	return list


## Eine Zelle (oder den Rest einer Halle hinter der Lobby) in Zonen schneiden, zeichnen und einrichten.
## cell muss innerhalb einer Zelle der Etage liegen; was dort schon steht (Lobby, Leitstand, Garderobe),
## ist über f.blocked ausgespart.
static func furnish(f, cell: Rect2, use_key: String) -> void:
	_furnish(f, cell, use_key, false)


## Passt in diesen (kleinen) Raum überhaupt ein Thema der Nutzung? main = der größte Raum der Etage: Dort zählt
## NUR die HANDSCHRIFT der Nutzung (erstes Thema) – eine Bar, deren Gastraum "Pachinko" ist und die keinen
## Tresen hat, wäre keine Bar mehr. Sie darf einen halben Meter zu breit sein (ROOM_SLACK: die Vignette stellt dann ein
## Stück weniger) – in einem 9-x-12-m-Haus ist der größte Raum oft nur 4,2 m
## breit. Passt sie auch so nicht, bleibt der Raum klassisch (der Baukasten stellt den Tresen).
static func fits_room(use_key: String, cell: Rect2, main: bool) -> bool:
	var side := minf(cell.size.x, cell.size.y) + 0.05
	var themes := themes_for(use_key)
	if themes.is_empty():
		return false
	if main:
		return float(themes[0]["min_side"]) <= side + ROOM_SLACK
	for theme in themes:
		if float(theme["min_side"]) <= side:
			return true
	return false


## Einen KLEINEN Raum (unter SPLIT_AREA, mit echten Wänden) als EINE Zone mit einem Thema einrichten: Farbfeld
## über den ganzen Raum, keine Gassen, keine Kanten, kein großes Feature (das kleine Holo-Stück hat der Baukasten
## schon gestellt). So kommen die Vignetten auch in die Hälfte der Stadt, deren Etagen nie 120 m² am Stück haben –
## vorher liefen dort nur die klassischen Bausteine, und zwei von drei Seeds ergaben dasselbe Inventar.
## main wie bei fits_room; nur dann gilt die Handschrift-Regel. false = kein Thema passt.
static func furnish_room(f, cell: Rect2, use_key: String, main: bool) -> bool:
	if not cell.has_area() or not fits_room(use_key, cell, main):
		return false
	_furnish(f, cell, use_key, true, main)
	return true


static func _furnish(f, cell: Rect2, use_key: String, room: bool, main := true) -> void:
	if not cell.has_area():
		return
	var themes := themes_for(use_key)
	if themes.is_empty():
		return
	var state: Dictionary = f.zoning
	var plan := _room_plan(f, cell) if room else _plan(f, cell)
	var rects: Array[Rect2] = plan["zones"]
	if rects.is_empty():
		return
	var zones: Array[Dictionary] = []
	for rect in rects:
		zones.append({"rect": rect, "cell": cell, "theme": "", "provider": 0, "accent": "neon", "edge": "none",
			"inner": _inner_sides(rect, cell)})
	if room and main:
		# Der größte Raum der Etage trägt die Handschrift der Nutzung (fits_room hat geprüft, dass sie passt).
		zones[0]["theme"] = themes[0]["key"]
		zones[0]["provider"] = themes[0]["provider"]
		zones[0]["accent"] = themes[0]["accent"]
	else:
		_assign(f, zones, themes, not room)
	_draw_main_aisle(f, plan)
	for zone in zones:
		_draw_patch(f, zone)
	if not room:
		# Features VOR den Vignetten: Sie belegen eine Zonenecke, und die Vignette richtet um sie herum ein.
		_place_features(f, cell, zones)
		for zone in zones:
			_edge(f, zone, use_key)

	# Anteiliges Budget: erst der Anteil der ZELLE an dem, was die Etage noch übrig hat, dann je Zone ihr
	# Flächenanteil daran. Was eine sparsame Zone (Lounge) übrig lässt, rollt zur nächsten weiter.
	var total: int = f.budget
	var floor_area := _floor_area(f)
	var done_area := float(state.get("done_area", 0.0))
	var cell_share := clampf(cell.get_area() / maxf(floor_area - done_area, cell.get_area()), 0.0, 1.0)
	var have: int = f.meshes
	var cell_cap := mini(total, have + int(ceil(float(maxi(total - have, 0)) * cell_share)))
	var area_left := 0.0
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		area_left += rect.get_area()
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		have = f.meshes
		var share := int(ceil(float(maxi(cell_cap - have, 0)) * rect.get_area() / maxf(area_left, 1.0)))
		f.budget = mini(total, have + maxi(share, MIN_ZONE_MESHES))
		var key: String = zone["theme"]
		if int(zone["provider"]) == 0:
			VignettesWork.furnish(f, rect, key)
		else:
			VignettesLife.furnish(f, rect, key)
		f.budget = total
		area_left -= rect.get_area()
	state["done_area"] = done_area + cell.get_area()

	var log: Array = state.get("zones", [])
	for zone in zones:
		log.append({"rect": zone["rect"], "cell": cell, "theme": zone["theme"], "edge": zone["edge"]})
	state["zones"] = log


## EIN Holo-Feature frei in area stellen (Etagen, deren Zellen alle zu klein für Zonen sind: Der Baukasten
## ruft das VOR seiner klassischen Einrichtung, damit das Feature seinen Platz sicher hat). false = kein Platz.
static func holo_feature(f, area: Rect2, slim := false) -> bool:
	var state: Dictionary = f.zoning
	var holos: Array = state.get("holos", [])
	var kind := 0 if slim else _next_kind(f)
	var spot: Dictionary = f.island(area, 1.4, 1.4) if kind == 0 else f.island(area, 2.2, 2.2)
	if spot.is_empty() and kind != 0:
		kind = 0
		spot = f.island(area, 1.4, 1.4)
	if spot.is_empty():
		return false
	_build_feature(f, spot, kind)
	holos.append(spot["pos"])
	state["holos"] = holos
	return true


## Wo wird die HAUPTGASSE dieser Zelle liegen (Rechteck über die ganze Zelle; leer = keine)? Der Baukasten fragt
## das, BEVOR er Kassenreihe, Ladentheke, Garderobe oder Leitstand an eine Wand der Zelle stellt, und sperrt den
## Streifen so lange – sonst stünde der Leitstand am Wandende der Gasse (gemessen: 53 x 53 m Serverhalle, 4 von 200
## Gassenpunkten unter einem 3,2-m-Leitstand; in einer 16,7 m breiten Zelle kann die Gasse nicht ausweichen).
static func main_lane(f, cell: Rect2) -> Rect2:
	var long := 0 if cell.size.x >= cell.size.y else 1
	var small := cell.get_area() < SMALL_CELL
	var limits := Vector2(MIN_SIDE_SMALL, MAX_SIDE_SMALL) if small else Vector2(MIN_SIDE, MAX_SIDE)
	if cell.get_area() < SPLIT_AREA or cell.size[long] < 2.0 * limits.x + SIDE_AISLE:
		return Rect2()
	var lane := _main_lane(f, cell, limits)
	if lane.is_empty():
		return Rect2()
	var across := 1 - int(lane["run"])
	var rect := cell
	rect.position = _with(rect.position, across, float(lane["at"]) - MAIN_AISLE / 2.0)
	rect.size = _with(rect.size, across, MAIN_AISLE)
	return rect


## Ein KLEINES Holo-Stück an eine Wand von area stellen – für Räume, die nicht an den Planer gehen (der Baukasten
## ruft das VOR der klassischen Einrichtung: 0,4 bis 1,4 m² Wandplatz findet sich in einem leeren Raum immer).
## Drei Formen, gewürfelt, mit Rückfall auf die jeweils anderen: schlanke Säule, Wandprojektor, Tischprojektor.
## flat_only = nur der 0,45 m tiefe Wandprojektor (Flure: Der Navigationsstreifen muss frei bleiben).
## Alle teilen sich die höchstens drei Hologramm-Materialien der Etage (_holo_material). false = kein Platz.
static func holo_small(f, area: Rect2, flat_only := false) -> bool:
	var state: Dictionary = f.zoning
	var rng: RandomNumberGenerator = f.rng
	var first := 1 if flat_only else rng.randi() % 3
	for k in (1 if flat_only else 3):
		var kind := (first + k) % 3
		var spot: Dictionary
		match kind:
			0:
				spot = f.at_wall(area, 0.9, 0.9)
			1:
				spot = f.at_wall(area, 1.5, 0.45)
			_:
				spot = f.at_wall(area, 1.2, 1.2)
		if spot.is_empty():
			continue
		_build_small(f, spot, kind)
		state["holo_small"] = int(state.get("holo_small", 0)) + 1
		return true
	return false


## Hologramme der Etage bisher: große Features plus kleine Stücke des Planers und des Baukastens (die Hologramme,
## die die Vignetten selbst mitbringen, zählen hier nicht).
static func holo_count(f) -> int:
	var state: Dictionary = f.zoning
	var holos: Array = state.get("holos", [])
	return holos.size() + int(state.get("holo_small", 0))


## Wie viele GROSSE Holo-Features eine Etage dieser Fläche bekommt. Mindestens eines – Etagen ohne Platz dafür
## bekommen ein kleines Stück (holo_small), siehe _place_features und interior_kit._holo_rooms.
static func holo_quota(floor_area: float) -> int:
	if floor_area < HOLO_AREA_2:
		return 1
	return 2 if floor_area < HOLO_AREA_3 else 3


# ==============================================================================
#  GRUNDRISS
# ==============================================================================

## {"zones": Array[Rect2], "aisles": Array[Rect2], "main": Rect2, "run": int}. run = Achse, entlang der die
## Hauptgasse läuft (0 = x, 1 = z).
static func _plan(f, cell: Rect2) -> Dictionary:
	var zones: Array[Rect2] = []
	var aisles: Array[Rect2] = []
	var plan := {"zones": zones, "aisles": aisles, "main": Rect2(), "run": 0}
	var long := 0 if cell.size.x >= cell.size.y else 1
	var small := cell.get_area() < SMALL_CELL
	var limits := Vector2(MIN_SIDE_SMALL, MAX_SIDE_SMALL) if small else Vector2(MIN_SIDE, MAX_SIDE)   # x = kleinste, y = größte Zonenkante
	if cell.get_area() < SPLIT_AREA or cell.size[long] < 2.0 * limits.x + SIDE_AISLE:
		zones.append(cell)
		return plan
	var rng: RandomNumberGenerator = f.rng
	var obstacles := _obstacles(f, cell)
	var lane := _main_lane(f, cell, limits)
	if not lane.is_empty():
		var run := int(lane["run"])
		var across := 1 - run
		var at := float(lane["at"])
		var lo := cell.position[across] + limits.x + MAIN_AISLE / 2.0
		var hi := cell.end[across] - limits.x - MAIN_AISLE / 2.0
		# Steht am anderen Ende doch etwas an der Wand, rückt die Gasse daran vorbei. Der Normalfall ist das nicht:
		# Der Baukasten hält die Hauptgasse frei, solange er Kassenreihe, Theke oder Leitstand stellt (main_lane).
		var offset := at - MAIN_AISLE / 2.0 - cell.position[across]
		var reach := Vector2(maxf(lo - MAIN_AISLE / 2.0 - cell.position[across], offset - MAIN_SHIFT_MAX),
			minf(hi - MAIN_AISLE / 2.0 - cell.position[across], offset + MAIN_SHIFT_MAX))
		var cleared := _clear_cut(cell, across, offset, MAIN_AISLE, reach, obstacles)
		if not is_nan(cleared):
			at = cell.position[across] + MAIN_AISLE / 2.0 + cleared
		var aisle := cell
		aisle.position = _with(aisle.position, across, at - MAIN_AISLE / 2.0)
		aisle.size = _with(aisle.size, across, MAIN_AISLE)
		var low := cell
		low.size = _with(low.size, across, aisle.position[across] - cell.position[across])
		var high := cell
		high.position = _with(high.position, across, aisle.end[across])
		high.size = _with(high.size, across, cell.end[across] - aisle.end[across])
		plan["main"] = aisle
		plan["run"] = run
		aisles.append(aisle)
		_split(rng, low, limits, zones, aisles, 0, obstacles)
		_split(rng, high, limits, zones, aisles, 0, obstacles)
	else:
		_split(rng, cell, limits, zones, aisles, 0, obstacles)

	# Der Aufzug steht an einer Außenwand in einer Zone: Die Zone weicht zurück, statt ihr Farbfeld unter den
	# Schacht zu schieben (eingerichtet würde dort ohnehin nichts, die Aufzugszone ist gesperrt).
	var lift: Rect2 = f.lift_zone
	if lift.has_area():
		for i in zones.size():
			zones[i] = _trim(zones[i], lift)
	return plan


## Plan eines kleinen Raums (furnish_room): der ganze Raum als EINE Zone, nur aus der Aufzugszone zurückgezogen.
static func _room_plan(f, cell: Rect2) -> Dictionary:
	var zones: Array[Rect2] = [cell]
	var aisles: Array[Rect2] = []
	var lift: Rect2 = f.lift_zone
	if lift.has_area():
		zones[0] = _trim(cell, lift)
	return {"zones": zones, "aisles": aisles, "main": Rect2(), "run": 0}


## Lage der Hauptgasse einer Zelle: {"run": Achse, entlang der sie läuft, "at": Lage quer dazu}; leer = keine
## (Zelle zu schmal für zwei Zonen plus Gasse). Dort, wo man hereinkommt (_entry), sonst gewürfelt – und so weit von
## den Seitenwänden weggeschoben, dass beiderseits noch eine Zone Platz hat (eine Tür in der Hausecke bekäme sonst
## einen 2-m-Reststreifen). Das Ergebnis wird je Zelle gemerkt: main_lane fragt es VOR dem Plan ab, und _plan muss
## dann dieselbe Gasse bauen (und darf nicht noch einmal würfeln).
static func _main_lane(f, cell: Rect2, limits: Vector2) -> Dictionary:
	var state: Dictionary = f.zoning
	var lanes: Dictionary = state.get("lanes", {})
	if lanes.has(cell):
		return lanes[cell]
	var run := 0 if cell.size.x >= cell.size.y else 1
	var at := INF
	var entry := _entry(f, cell)
	if not entry.is_empty():
		run = int(entry["run"])
		at = float(entry["at"])
	var across := 1 - run
	var lane := {}
	if cell.size[across] >= 2.0 * limits.x + MAIN_AISLE:
		if at == INF:
			var rng: RandomNumberGenerator = f.rng
			at = lerpf(cell.position[across], cell.end[across], rng.randf_range(RATIO_MIN, RATIO_MAX))
		var lo := cell.position[across] + limits.x + MAIN_AISLE / 2.0
		var hi := cell.end[across] - limits.x - MAIN_AISLE / 2.0
		lane = {"run": run, "at": clampf(snappedf(at, 0.25), lo, hi)}
	lanes[cell] = lane
	state["lanes"] = lanes
	return lane


## Stellflächen der Stücke, die in dieser Zelle schon stehen (der Baukasten stellt Kassenreihe, Ladentheke und
## Leitstand VOR dem Plan an eine Wand) – die Gassen weichen ihnen aus, siehe _clear_cut.
static func _obstacles(f, cell: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var pieces: Array = f.pieces
	for piece: Dictionary in pieces:
		var rect: Rect2 = piece["rect"]
		if rect.intersects(cell):
			result.append(rect)
	return result


## Lage einer Gasse (offset ab rect.position[axis], Breite width) so verschieben, dass sie auf kein Hindernis
## trifft: abwechselnd nach beiden Seiten in CUT_STEP-Schritten, innerhalb von reach (x = kleinste, y = größte
## erlaubte Lage). NAN = keine freie Lage (der Aufrufer entscheidet). Ohne Hindernisse kostet das nichts, und
## gewürfelt wird hier nie.
static func _clear_cut(rect: Rect2, axis: int, offset: float, width: float, reach: Vector2, obstacles: Array[Rect2]) -> float:
	if obstacles.is_empty():
		return offset
	for k in CUT_TRIES:
		for dir: float in [1.0, -1.0]:
			var candidate := offset + dir * CUT_STEP * float(k)
			if candidate < reach.x - 0.001 or candidate > reach.y + 0.001:
				continue
			var aisle := rect
			aisle.position = _with(aisle.position, axis, rect.position[axis] + candidate - 0.05)
			aisle.size = _with(aisle.size, axis, width + 0.1)
			var free := true
			for other in obstacles:
				if aisle.intersects(other):
					free = false
					break
			if free:
				return candidate
			if k == 0:
				break
	return NAN


## Wo kommt man in diese Zelle herein? Außentür (Erdgeschoss) vor Aufzug. {"run": Achse der Gasse, "at": Lage
## quer dazu}; leer = weder Tür noch Aufzug in der Zelle (Hinterzimmer): Dann läuft die Gasse die lange Achse.
static func _entry(f, cell: Rect2) -> Dictionary:
	var door_cell: Rect2 = f.door_cell
	if door_cell.has_area() and door_cell.grow(0.05).encloses(cell):
		var door_n: Vector2 = f.door_n
		var point: Vector2 = f.door_point
		var run := 0 if door_n.x != 0.0 else 1
		return {"run": run, "at": point[1 - run]}
	# Aufzug: Es zählt die ECHTE Zelle, in der cell liegt – hinter einer 5,5-m-Lobby berührt der Rest der Halle
	# die Aufzugszone nicht mehr, die Gasse soll trotzdem auf den Aufzug zulaufen.
	var lift: Rect2 = f.lift_zone
	var lift_n: Vector2 = f.lift_n
	if lift.has_area() and lift_n != Vector2.ZERO:
		var host := cell
		var cells: Array = f.cells
		for item: Rect2 in cells:
			if item.grow(0.05).encloses(cell):
				host = item
				break
		if lift.grow(0.2).intersects(host):
			var run := 0 if lift_n.x != 0.0 else 1
			return {"run": run, "at": lift.get_center()[1 - run]}
	return {}


## Rekursiv entlang der langen Seite teilen, Nebengasse dazwischen.
## limits: x = kleinste, y = größte Zonenkante dieser Zelle.
static func _split(rng: RandomNumberGenerator, rect: Rect2, limits: Vector2, zones: Array[Rect2], aisles: Array[Rect2],
		depth: int, obstacles: Array[Rect2]) -> void:
	if not rect.has_area():
		return
	var long := 0 if rect.size.x >= rect.size.y else 1
	var side := rect.size[long]
	var splittable := side >= 2.0 * limits.x + SIDE_AISLE and depth < MAX_DEPTH
	if splittable and side <= limits.y:
		splittable = rect.get_area() >= SPLIT_AREA and rng.randf() < 0.5
	if not splittable:
		zones.append(rect)
		return
	var avail := side - SIDE_AISLE
	var first := clampf(snappedf(avail * rng.randf_range(RATIO_MIN, RATIO_MAX), 0.5), limits.x, avail - limits.x)
	var cleared := _clear_cut(rect, long, first, SIDE_AISLE, Vector2(limits.x, avail - limits.x), obstacles)
	if not is_nan(cleared):
		first = cleared
	elif side <= limits.y * UNSPLIT_STRETCH:
		# Keine Lage frei (ein breites Wandmöbel in einem Block, der kaum Spielraum hat): lieber EINE etwas zu
		# große Zone als eine Gasse, die vor einem Möbel endet. Breitere Blöcke MÜSSEN geteilt werden – dort bleibt
		# die gewürfelte Lage, und das Gassenende ist eine Sackgasse an der Wand, kein versperrter Weg.
		zones.append(rect)
		return
	var low := rect
	low.size = _with(low.size, long, first)
	var aisle := rect
	aisle.position = _with(aisle.position, long, rect.position[long] + first)
	aisle.size = _with(aisle.size, long, SIDE_AISLE)
	var high := rect
	high.position = _with(high.position, long, aisle.end[long])
	high.size = _with(high.size, long, rect.end[long] - aisle.end[long])
	aisles.append(aisle)
	_split(rng, low, limits, zones, aisles, depth + 1, obstacles)
	_split(rng, high, limits, zones, aisles, depth + 1, obstacles)


## Zone aus der Aufzugszone zurückziehen: das größte der vier Reststücke – wenn es den Schnitt lohnt.
static func _trim(zone: Rect2, hole: Rect2) -> Rect2:
	if not zone.intersects(hole) or zone.intersection(hole).get_area() < LIFT_TRIM_MIN:
		return zone
	var best := zone
	var best_area := 0.0
	for axis in 2:
		var low := zone
		low.size = _with(low.size, axis, maxf(hole.position[axis] - zone.position[axis], 0.0))
		var high := zone
		high.position = _with(high.position, axis, minf(hole.end[axis], zone.end[axis]))
		high.size = _with(high.size, axis, maxf(zone.end[axis] - high.position[axis], 0.0))
		for piece: Rect2 in [low, high]:
			if piece.get_area() > best_area:
				best = piece
				best_area = piece.get_area()
	return best if best_area >= zone.get_area() * LIFT_TRIM_KEEP else zone


## Seiten der Zone, die an einer GASSE liegen (nicht auf dem Rand der eingerichteten Zelle).
static func _inner_sides(rect: Rect2, cell: Rect2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for n: Vector2 in SIDES_2D:
		var axis := 0 if n.x != 0.0 else 1
		var edge := rect.end[axis] if n[axis] > 0.0 else rect.position[axis]
		var cell_edge := cell.end[axis] if n[axis] > 0.0 else cell.position[axis]
		if absf(edge - cell_edge) > 0.05:
			result.append(n)
	return result


static func _with(v: Vector2, axis: int, value: float) -> Vector2:
	return Vector2(value, v.y) if axis == 0 else Vector2(v.x, value)


static func _floor_area(f) -> float:
	var area := 0.0
	var cells: Array = f.cells
	for cell: Rect2 in cells:
		area += cell.get_area()
	return maxf(area, 1.0)


# ==============================================================================
#  THEMEN
# ==============================================================================

## Themen verteilen: große Zonen zuerst (sie haben die wenigsten passenden Themen), je Zone ein gewichteter
## Wurf unter allem, was passt. Passt nichts, fallen die Bedingungen in dieser Reihenfolge: zuerst die weiche
## Eck-Regel (CORNER_REACH), dann der Flächendeckel (eine Etage aus einer einzigen Zone KANN kein Thema unter
## 30 % halten), dann min_side um einen Meter gelockert (die Vignette stellt dann eben ein Stück weniger), dann
## die Nachbarschaft Kante an Kante, zuletzt alles.
## signature_first = die Handschrift-Regel gilt. Beim Planer immer; bei furnish_room nie – dort bekommt der
## größte Raum die Handschrift direkt (siehe _furnish), und ein Nebenzimmer soll sie nicht erben, nur weil es
## zufällig als erstes gewürfelt wurde.
static func _assign(f, zones: Array[Dictionary], themes: Array[Dictionary], signature_first := true) -> void:
	var rng: RandomNumberGenerator = f.rng
	var state: Dictionary = f.zoning
	var floor_area := _floor_area(f)
	var placed: Array = state.get("zones", []).duplicate()   # Zonen früherer Zellen derselben Etage zählen mit
	var used := {}
	var counts := {}
	for item: Dictionary in placed:
		var item_rect: Rect2 = item["rect"]
		var item_key: String = item["theme"]
		used[item_key] = float(used.get(item_key, 0.0)) + item_rect.get_area()
		counts[item_key] = int(counts.get(item_key, 0)) + 1

	var order: Array[int] = []
	for i in zones.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var rect_a: Rect2 = zones[a]["rect"]
		var rect_b: Rect2 = zones[b]["rect"]
		return rect_a.get_area() > rect_b.get_area())

	var signature: String = themes[0]["key"]
	for index in order:
		var zone := zones[index]
		var rect: Rect2 = zone["rect"]
		var side := minf(rect.size.x, rect.size.y)
		var near := {}    # Themen der Nachbarn Kante an Kante (harte Regel)
		var close := {}   # dazu die Nachbarn über Eck (weiche Regel, nur Stufe 0)
		for item: Dictionary in placed:
			var other: Rect2 = item["rect"]
			if _neighbours(rect, other):
				near[item["theme"]] = true
				close[item["theme"]] = true
			elif _gap(rect, other) < CORNER_REACH:
				close[item["theme"]] = true
		var pick := {}
		# Stufen: 0 alles | 1 ohne Eck-Regel | 2 ohne Flächendeckel | 3 min_side + 1 m | 4 ohne Nachbarschaft | 5 alles erlaubt
		for level in 6:
			var pool: Array[Dictionary] = []
			var total := 0.0
			var slack := 1.0 if level == 3 else 0.05
			for theme in themes:
				var key: String = theme["key"]
				if level < 5 and float(theme["min_side"]) > side + slack:
					continue
				if level < 4 and near.has(key):
					continue
				if level < 1 and close.has(key):
					continue
				if level < 2:
					var cap := minf(float(theme["max_share"]), THEME_CAP) * floor_area
					if float(used.get(key, 0.0)) + rect.get_area() > cap:
						continue
				pool.append(theme)
				total += float(theme["weight"]) / (1.0 + REPEAT_PENALTY * float(counts.get(key, 0)))
			if pool.is_empty():
				continue
			if signature_first and not counts.has(signature) and pool[0]["key"] == signature:
				pick = pool[0]
				break
			# Unbenutzte zuerst: In einer Halle mit sechzehn Zonen kommt so JEDES passende Thema vor, bevor sich
			# eines wiederholt; das Gewicht entscheidet die Reihenfolge und danach die Wiederholungen.
			var fresh: Array[Dictionary] = []
			var fresh_total := 0.0
			for theme in pool:
				if not counts.has(theme["key"]):
					fresh.append(theme)
					fresh_total += float(theme["weight"])
			if not fresh.is_empty():
				pool = fresh
				total = fresh_total
			pick = pool[pool.size() - 1]
			var roll := rng.randf() * total
			for theme in pool:
				roll -= float(theme["weight"]) / (1.0 + REPEAT_PENALTY * float(counts.get(theme["key"], 0)))
				if roll <= 0.0:
					pick = theme
					break
			break
		var chosen: String = pick["key"]
		zone["theme"] = chosen
		zone["provider"] = pick["provider"]
		zone["accent"] = pick["accent"]
		used[chosen] = float(used.get(chosen, 0.0)) + rect.get_area()
		counts[chosen] = int(counts.get(chosen, 0)) + 1
		placed.append({"rect": rect, "theme": chosen})


## Liegen zwei Zonen KANTE AN KANTE über eine Gasse (oder Wand)? Das ist die HARTE Regel. Über Eck (siehe
## CORNER_REACH und _gap) gilt nur die weiche: Als Ausschluss bliebe sie bei sechs bis acht Themen in einer
## 53-m-Halle oft unerfüllbar, als erste Stufe in _assign kostet sie nichts.
static func _neighbours(a: Rect2, b: Rect2) -> bool:
	var overlap := a.grow(NEIGHBOUR_REACH).intersection(b.grow(NEIGHBOUR_REACH))
	return overlap.has_area() and maxf(overlap.size.x, overlap.size.y) > 2.0 * NEIGHBOUR_REACH + 1.0


## Abstand zweier Rechtecke (0 bei Berührung oder Überlappung; über Eck die Diagonale der Lücke).
static func _gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dz := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dz).length()


# ==============================================================================
#  BODEN UND KANTEN
# ==============================================================================

## Farbfeld der Zone: EIN Einheits-PlaneMesh, über scale gestreckt – eine gewürfelte Größe je Zone wäre ein
## neues Mesh im Cache der MeshFactory und ein Draw Call mehr.
static func _draw_patch(f, zone: Dictionary) -> void:
	var rect: Rect2 = zone["rect"]
	var field := rect.grow(-PATCH_INSET)
	if field.size.x < 1.0 or field.size.y < 1.0:
		return
	var center := field.get_center()
	var node: MeshInstance3D = f.add(MeshFactory.plane(Vector2.ONE), _patch_material(f, String(zone["accent"])),
		Vector3(center.x, FLOOR_TOP + PATCH_LIFT, center.y))
	node.scale = Vector3(field.size.x, 1.0, field.size.y)
	node.name = "ZonePatch"


## Material des Farbfelds aus der Akzentfarbe des Themas: Farbton auf Achtel gerastet, entsättigt, dunkel –
## höchstens neun Töne je Helligkeitsklasse, also bleibt der Material-Cache klein (character() cacht nach
## Farbe). Auf dem hellen Klinikboden wären dunkle Felder Löcher, dort sind die Töne hell.
static func _patch_material(f, accent: String) -> Material:
	var palette: Dictionary = f.palette
	var source: Color = palette["neon_color"]
	if accent != "neon" and palette.has(accent) and palette[accent] is StandardMaterial3D:
		var mat: StandardMaterial3D = palette[accent]
		source = mat.emission if mat.albedo_color == Color.BLACK else mat.albedo_color
	# Bodenhelligkeit aus der Palettenfarbe: Seit dem Bodenshader (interior_kit.gd, Floor._floor_material) ist
	# palette["floor"] ein ShaderMaterial ohne albedo_color; pick_palette legt die Farbe als "floor_color"
	# daneben (in beiden Pfaden). Der Cast bleibt nur als Rückfall, falls eine Palette von anderswo kommt.
	var floor_light: float = (palette["floor_color"] as Color).get_luminance() if palette.has("floor_color") else (palette["floor"] as StandardMaterial3D).albedo_color.get_luminance()
	var hue := fposmod(snappedf(source.h, 0.125), 1.0)
	# HELLIGKEIT RELATIV ZUM BODEN, nicht absolut: Ein festes 0,40 war auf dem dunklen Laborboden ein
	# leuchtend limegrünes Feld über die halbe Etage (die Deckenstrahler treffen es voll), auf dem hellen
	# Klinikboden dagegen ein Loch. Jetzt ist das Feld immer eine Stufe vom Boden entfernt – auf dunklem
	# Boden heller, auf hellem dunkler – und bleibt dadurch ein FELD statt eines Teppichs aus Farbe.
	var target := clampf(floor_light * (1.55 if floor_light < 0.30 else 0.70), 0.09, 0.70)
	var sat := 0.38
	# KELLER (2026-10-19, „sehr schwer zu erkennen“): Auf dem hellen Kellerestrich deckten zwei dunkelviolette Felder zwei
	# Drittel des Bodens zu – die Grube las sich wieder dunkel. Unten bleibt ein Feld nur eine leise Stufe unter dem Boden.
	if bool(f.get("cellar")):
		target = floor_light * 0.86
		sat = 0.16
	var tint: Color
	if source.s < 0.2:
		tint = Color(target * 0.96, target, target * 1.06)
	else:
		tint = Color.from_hsv(hue, sat, target)
	return f.materials.interior(tint, 0.7, 0.0)


## Leitlinie in der Hauptgasse: eine Leiste von der Tür durch die Halle (ein Mesh).
static func _draw_main_aisle(f, plan: Dictionary) -> void:
	var main: Rect2 = plan["main"]
	if not main.has_area():
		return
	var run: int = plan["run"]
	var length := main.size[run] - 1.0
	if length < 4.0:
		return
	var palette: Dictionary = f.palette
	var center := main.get_center()
	var node: MeshInstance3D = f.add(MeshFactory.box(Vector3.ONE), f.materials.emissive(palette["neon_color"], STRIP_ENERGY),
		Vector3(center.x, FLOOR_TOP + 0.015, center.y))
	node.scale = Vector3(length, 0.03, STRIP_WIDTH) if run == 0 else Vector3(STRIP_WIDTH, 0.03, length)
	node.name = "AisleLine"


## Kantenbehandlung einer Zone an bis zu zwei Gassenseiten. Flaches (Leisten, Kabelgraben) liegt als
## Hüllenteil in der Gasse; Brüstung und Tröge sind MÖBEL (zerschießbar, umrennbar) und stehen in einem
## 0,4-m-Streifen außen an der Zonenkante – in der Zone selbst nähmen sie der Vignette die Wandplätze.
static func _edge(f, zone: Dictionary, use_key: String) -> void:
	var inner: Array[Vector2] = zone["inner"]
	if inner.is_empty():
		return
	var rng: RandomNumberGenerator = f.rng
	var roll := rng.randf()
	var kind := "led" if roll < 0.3 else ("glass" if roll < 0.5 else ("planter" if roll < 0.7 else ("trench" if roll < 0.85 else "none")))
	# KELLER (interior_kit, Floor.cellar): Glasbrüstung und Pflanztrog gehören in kein Kellergeschoss – dort wird daraus ein
	# Warnstreifen-Band bzw. ein Kabelgraben. Derselbe Wurf, dieselbe Seitenwahl: Etagen über der Erde bleiben bitgleich.
	if f.get("cellar") == true and (kind == "glass" or kind == "planter"):
		kind = "hazard" if kind == "glass" else "trench"
	zone["edge"] = kind
	if kind == "none":
		return
	var first := rng.randi() % inner.size()
	var sides: Array[Vector2] = [inner[first]]
	if inner.size() > 1:
		sides.append(inner[(first + 1 + rng.randi() % (inner.size() - 1)) % inner.size()])
	var rect: Rect2 = zone["rect"]
	for n in sides:
		match kind:
			"led":
				_led_strip(f, rect, n)
			"trench":
				_trench(f, rect, n, use_key)
			"hazard":
				_hazard_band(f, rect, n)
			_:
				if not _margin_pieces(f, rect, n, kind, use_key):
					_led_strip(f, rect, n)   # gegenüber steht schon etwas: die Gasse bleibt breit, die Kante leuchtet


## Mitte einer Linie parallel zur Zonenkante n, um offset nach außen versetzt.
static func _edge_center(rect: Rect2, n: Vector2, offset: float) -> Vector2:
	var across := 0 if n.x != 0.0 else 1
	var face := rect.end[across] if n[across] > 0.0 else rect.position[across]
	return _with(rect.get_center(), across, face + n[across] * offset)


static func _led_strip(f, rect: Rect2, n: Vector2) -> void:
	var along := 1 if n.x != 0.0 else 0
	var length := rect.size[along] - 0.4
	if length < 2.0:
		return
	var palette: Dictionary = f.palette
	var center := _edge_center(rect, n, 0.2)
	var node: MeshInstance3D = f.add(MeshFactory.box(Vector3.ONE), f.materials.emissive(palette["neon_color"], STRIP_ENERGY),
		Vector3(center.x, FLOOR_TOP + 0.015, center.y))
	node.scale = Vector3(length, 0.03, STRIP_WIDTH) if along == 0 else Vector3(STRIP_WIDTH, 0.03, length)
	node.name = "ZoneLed"


## WARNSTREIFEN-BAND (nur Keller, siehe _edge): gelb-schwarze Schrägstreifen (palette "hazard") 0,5 m breit in der Gasse an
## der Zonenkante – flach, begehbar, ein Hüllenteil wie die Leiste.
static func _hazard_band(f, rect: Rect2, n: Vector2) -> void:
	var along := 1 if n.x != 0.0 else 0
	var length := rect.size[along] - 0.4
	if length < 2.0:
		return
	var palette: Dictionary = f.palette
	var center := _edge_center(rect, n, 0.3)
	var node: MeshInstance3D = f.add(MeshFactory.plane(Vector2.ONE), palette["hazard"], Vector3(center.x, FLOOR_TOP + 0.012, center.y))
	node.scale = Vector3(length, 1.0, 0.5) if along == 0 else Vector3(0.5, 1.0, length)
	node.name = "ZoneHazard"


## Kabelgraben: dunkler Rahmen, darin ein Leuchtgitter (0,8 – Schimmer unter der Glow-Schwelle). Flach und
## begehbar. Die Klinik bleibt ohne Farblicht: dort kaltweiß statt cyan-grün.
static func _trench(f, rect: Rect2, n: Vector2, use_key: String) -> void:
	var along := 1 if n.x != 0.0 else 0
	var length := rect.size[along] - 0.4
	if length < 2.0:
		return
	var palette: Dictionary = f.palette
	var center := _edge_center(rect, n, 0.1 + TRENCH_WIDTH / 2.0)
	var frame: MeshInstance3D = f.add(MeshFactory.box(Vector3.ONE), palette["dark"], Vector3(center.x, FLOOR_TOP + 0.01, center.y))
	frame.scale = Vector3(length, 0.02, TRENCH_WIDTH) if along == 0 else Vector3(TRENCH_WIDTH, 0.02, length)
	frame.name = "ZoneTrench"
	var glow: Material = palette["cold"] if use_key == "klinik" else palette["grid"]
	var grid: MeshInstance3D = f.add(MeshFactory.plane(Vector2.ONE), glow, Vector3(center.x, FLOOR_TOP + 0.025, center.y))
	grid.scale = Vector3(length - 0.3, 1.0, TRENCH_GRID) if along == 0 else Vector3(TRENCH_GRID, 1.0, length - 0.3)
	grid.name = "ZoneTrenchGrid"


## Glasbrüstung oder Pflanztröge als Reihe im Randstreifen. false, wenn auf der anderen Gassenseite schon
## ein Randstreifen belegt ist: Zwei Reihen machten aus einer 2-m-Gasse einen 1,2-m-Schlauch.
static func _margin_pieces(f, rect: Rect2, n: Vector2, kind: String, use_key: String) -> bool:
	var across := 0 if n.x != 0.0 else 1
	var state: Dictionary = f.zoning
	var margins: Array = state.get("margins", [])
	var face := rect.end[across] if n[across] > 0.0 else rect.position[across]
	var strip := rect
	strip.position = _with(strip.position, across, face if n[across] > 0.0 else face - MARGIN)
	strip.size = _with(strip.size, across, MARGIN)
	var probe := strip
	probe.position = _with(probe.position, across, face if n[across] > 0.0 else face - MAIN_AISLE - 0.1)
	probe.size = _with(probe.size, across, MAIN_AISLE + 0.1)
	for other: Rect2 in margins:
		if probe.intersects(other):
			return false
	# Vor dem Aufzug bleibt es frei: Gesperrt sind dort nur 0,6 m, und eine Brüstung quer vor der Aufzugstür
	# stünde genau auf dem Navigationsstreifen, über den man die Etage betritt.
	var lift: Rect2 = f.lift_zone
	if lift.has_area() and strip.intersects(lift.grow(1.5)):
		return false
	var palette: Dictionary = f.palette
	var placed := 0
	if kind == "glass":
		# Rückseite zur Zone (-n zeigt in die Zone): so steht die Reihe bündig an der Zonenkante. Das mittlere
		# Feld bleibt als Eingang frei.
		var spots: Array = f.wall_run(strip, 3.0, 0.3, -n, 0.0, f.fit(2, 6))
		var skip := spots.size() / 2 if spots.size() >= 3 else -1
		for i in spots.size():
			if i == skip:
				continue
			var spot: Dictionary = spots[i]
			f.put(MeshFactory.box(GLASS), palette["glass"], spot, Vector3(0.0, GLASS.y / 2.0, 0.0))
			f.put(MeshFactory.box(GLASS_CAP), palette["edge"], spot, Vector3(0.0, GLASS.y + GLASS_CAP.y / 2.0, 0.0))
			placed += 1
	else:
		var bed: Material = palette["cold"] if use_key == "klinik" else palette["grid"]
		var spots: Array = f.wall_run(strip, 2.6, 0.35, -n, 1.2, f.fit(5, 5))
		for item: Variant in spots:
			var spot: Dictionary = item
			f.put(MeshFactory.box(TROUGH), palette["dark"], spot, Vector3(0.0, TROUGH.y / 2.0, 0.0))
			f.put(MeshFactory.box(TROUGH_BED), bed, spot, Vector3(0.0, TROUGH.y + TROUGH_BED.y / 2.0, 0.0))
			for x: float in [-0.85, 0.0, 0.85]:
				f.put(MeshFactory.sphere(TROUGH_PLANT_RADIUS, TROUGH_PLANT_HEIGHT), palette["plant"], spot,
					Vector3(x, TROUGH.y + TROUGH_PLANT_HEIGHT / 2.0 - 0.05, 0.0))
			placed += 1
	if placed == 0:
		return false
	margins.append(strip)
	state["margins"] = margins
	return true


# ==============================================================================
#  HOLO-FEATURES
# ==============================================================================

## Features dieser Zelle: in Zonenecken an Gassenkreuzungen (beide Seiten der Ecke liegen an einer Gasse) –
## dort sieht man sie aus jeder Gasse, und sie stehen niemandem im Weg. Das erste nahe der Zellenmitte, jedes
## weitere möglichst weit von den anderen. Eine Zelle ohne Kreuzung (eine einzige Zone) bekommt es in die Mitte.
static func _place_features(f, cell: Rect2, zones: Array[Dictionary]) -> void:
	var state: Dictionary = f.zoning
	var floor_area := _floor_area(f)
	var quota := holo_quota(floor_area)
	var holos: Array = state.get("holos", [])
	var wanted := mini(quota - holos.size(), maxi(int(ceil(float(quota) * cell.get_area() / floor_area)), 1))
	if wanted <= 0:
		return
	var corners: Array[Rect2] = []
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		var inner: Array[Vector2] = zone["inner"]
		if rect.size.x < 2.0 * HOLO_CORNER or rect.size.y < 2.0 * HOLO_CORNER:
			continue
		for sx: float in [-1.0, 1.0]:
			if not inner.has(Vector2(sx, 0.0)):
				continue
			for sz: float in [-1.0, 1.0]:
				if not inner.has(Vector2(0.0, sz)):
					continue
				var corner := Rect2(rect.position, Vector2(HOLO_CORNER, HOLO_CORNER))
				if sx > 0.0:
					corner.position.x = rect.end.x - HOLO_CORNER
				if sz > 0.0:
					corner.position.y = rect.end.y - HOLO_CORNER
				corners.append(corner)
	var placed := 0
	for k in wanted:
		holos = state.get("holos", [])
		var best := -1
		var best_score := -INF
		for i in corners.size():
			var point := corners[i].get_center()
			var score := -point.distance_to(cell.get_center())
			if not holos.is_empty():
				score = INF
				for other: Vector2 in holos:
					score = minf(score, point.distance_to(other))
				if score < HOLO_SPACING:
					continue
			if score > best_score:
				best_score = score
				best = i
		if best < 0:
			break
		var area := corners[best]
		corners.remove_at(best)
		if holo_feature(f, area):
			placed += 1
	if placed > 0 or not holos.is_empty():
		return
	# Keine Kreuzung (eine einzige Zone, ein 6 m schmales Haus mit zwei Zonen hintereinander) oder die Ecke war
	# verstellt: Dann steht das Feature mitten in der größten Zone, in der es Platz findet – und wenn selbst das
	# scheitert, ein kleines Stück an ihrer Kante. OHNE Hologramm bleibt keine Zelle des Planers ("cyberpunk überall").
	var order: Array[int] = []
	for i in zones.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var rect_a: Rect2 = zones[a]["rect"]
		var rect_b: Rect2 = zones[b]["rect"]
		return rect_a.get_area() > rect_b.get_area())
	var slim := cell.get_area() < HOLO_SMALL_CELL
	for index in order:
		var rect: Rect2 = zones[index]["rect"]
		if holo_feature(f, rect.grow(-minf(rect.size.x, rect.size.y) * 0.25), slim):
			return
	for index in order:
		var rect: Rect2 = zones[index]["rect"]
		if holo_small(f, rect):
			return


## Welche der drei Formen als Nächstes: eine je Etage gewürfelte Reihenfolge, damit drei Features einer Halle
## drei verschiedene sind.
static func _next_kind(f) -> int:
	var state: Dictionary = f.zoning
	if not state.has("holo_first"):
		var rng: RandomNumberGenerator = f.rng
		state["holo_first"] = rng.randi() % 3
	var holos: Array = state.get("holos", [])
	return (int(state["holo_first"]) + holos.size()) % 3


## Hologramm-Material der Etage: "beam" (Lichtkegel, steht still), "solid" (Ring, Würfel, Globus: senkrecht
## gekippt und drehend – der Vertex-Shader dreht, keine Zeile GDScript je Bild) und "panel" (Projektion).
## hologram()/projection() liefern bei jedem Aufruf ein NEUES ShaderMaterial, deshalb je Etage höchstens
## diese drei, geteilt von allen Features.
static func _holo_material(f, which: String) -> Material:
	var state: Dictionary = f.zoning
	var mats: Dictionary = state.get("mats", {})
	if mats.has(which):
		return mats[which]
	var rng: RandomNumberGenerator = f.rng
	var palette: Dictionary = f.palette
	var neon: Color = palette["neon_color"]
	var offset := rng.randf() * 10.0
	var mat: ShaderMaterial
	match which:
		"beam":
			# 0,5 auf einem additiv gemischten Volumen (der Shader zeichnet beide Seiten) war in einem
			# 9-m-Laden eine leuchtende Säule über ein Drittel des Raums.
			mat = f.materials.hologram(neon, 0.3, 0.0, 0.0, offset)
		"solid":
			# 1,5 mit 30 % Weiß machte aus der Säule das hellste Volumen der Etage – sie ragte über die
			# 1,1-m-Wände und zog den Blick von der Einrichtung weg. 1,0 in reiner Neonfarbe reicht.
			mat = f.materials.hologram(neon.lerp(Color.WHITE, 0.1), 1.0, 0.7, PI / 2.0, offset)
		_:
			# Inhalte wie advertising_builder.PROJECTION_CONTENTS: Porträt, Produkt, Logo, Auge (keine Laufschrift)
			var contents: Array[int] = [0, 1, 2, 4]
			var second: Color = Config.NEON_COLORS[rng.randi() % Config.NEON_COLORS.size()]
			if neon.s < 0.25:
				second = Color(0.6, 0.9, 1.0)   # Klinik: kein Farblicht, auch nicht im Hologramm
			mat = f.materials.projection(neon, second, contents[rng.randi() % contents.size()], 1.8, offset, false, 0.0)
			mat.set_shader_parameter("content_aspect", PANEL.x / PANEL.y)
	mats[which] = mat
	state["mats"] = mats
	return mat


## Ein Feature in seinen Stellplatz bauen. Alles hängt über put() an EINEM Möbelstück: Schießt man den
## Projektor um, fällt das Hologramm mit. Die Hologramm-Teile sind "ghost" – sie heben die Oberkante des
## Stücks nicht, sonst hielte ein Lichtkegel Kugeln auf (combat/props.gd baut den Kollisionsquader bis "top").
##   0 SÄULE   Sockel, Leuchtring, Lichtkegel, darüber senkrechter Ring mit Datenwürfel (2,3 m)
##   1 GLOBUS  runder Tisch mit Leuchtrand, kurzer Kegel, Kugel mit Umlaufring (2,4 m)
##   2 KREUZ   flacher Sockel, Kegel, zwei gekreuzte Projektionsflächen – aus jeder Kamerarichtung lesbar (2,0 m)
static func _build_feature(f, spot: Dictionary, kind: int) -> void:
	var palette: Dictionary = f.palette
	var beam := _holo_material(f, "beam")
	if _dancers_here(f):
		# TÄNZERINNEN-REGEL (Pleasure District, Clubs): Sockel bzw. Tisch bleiben, darauf tanzt eine 3D-Tänzerin statt
		# Kegel, Ring, Globus oder Projektionsflächen. Die Materialien werden trotzdem geholt (ihre Würfe) und das
		# Budget zählt die entfallenen Teile – die Einrichtung danach bleibt dieselbe.
		match kind:
			0:
				_holo_material(f, "solid")
				f.put(MeshFactory.cylinder(0.5, 0.3), palette["metal"], spot, Vector3(0.0, 0.15, 0.0))
				f.put(MeshFactory.cylinder(0.4, 0.04), palette["neon"], spot, Vector3(0.0, 0.32, 0.0))
				_zone_dancer(f, spot, Vector3(0.0, 0.34, 0.0), 1.7, 0.0, HoloDancer.STAND)
			1:
				_holo_material(f, "solid")
				f.put(MeshFactory.cylinder(0.9, 0.7), palette["dark"], spot, Vector3(0.0, 0.35, 0.0))
				f.put(MeshFactory.cylinder(0.95, 0.04), palette["glass"], spot, Vector3(0.0, 0.72, 0.0))
				f.put(MeshFactory.cylinder(0.3, 0.04), palette["neon"], spot, Vector3(0.0, 0.76, 0.0))
				_zone_dancer(f, spot, Vector3(0.0, 0.74, 0.0), 1.35, 1.0, -1)
			_:
				_holo_material(f, "panel")
				f.put(MeshFactory.cylinder(0.7, 0.35), palette["dark"], spot, Vector3(0.0, 0.175, 0.0))
				f.put(MeshFactory.cylinder(0.55, 0.04), palette["neon"], spot, Vector3(0.0, 0.37, 0.0))
				_zone_dancer(f, spot, Vector3(0.0, 0.39, 0.0), 1.75, 2.0, -1)
		f.meshes += 3
		return
	match kind:
		0:
			var solid := _holo_material(f, "solid")
			f.put(MeshFactory.cylinder(0.5, 0.3), palette["metal"], spot, Vector3(0.0, 0.15, 0.0))
			f.put(MeshFactory.cylinder(0.4, 0.04), palette["neon"], spot, Vector3(0.0, 0.32, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.6, 0.08, 1.2), beam, spot, Vector3(0.0, 0.94, 0.0), false, true)
			f.put(MeshFactory.torus(0.4, 0.58, 24, 8), solid, spot, Vector3(0.0, 1.72, 0.0), false, true)
			f.put(MeshFactory.box(Vector3(0.42, 0.42, 0.42)), solid, spot, Vector3(0.0, 1.72, 0.0), false, true)
		1:
			var solid := _holo_material(f, "solid")
			f.put(MeshFactory.cylinder(0.9, 0.7), palette["dark"], spot, Vector3(0.0, 0.35, 0.0))
			f.put(MeshFactory.cylinder(0.95, 0.04), palette["glass"], spot, Vector3(0.0, 0.72, 0.0))
			f.put(MeshFactory.cylinder(0.3, 0.04), palette["neon"], spot, Vector3(0.0, 0.76, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.5, 0.1, 0.4), beam, spot, Vector3(0.0, 0.98, 0.0), false, true)
			f.put(MeshFactory.sphere(0.5, 1.0), solid, spot, Vector3(0.0, 1.62, 0.0), false, true)
			f.put(MeshFactory.torus(0.62, 0.78, 24, 8), solid, spot, Vector3(0.0, 1.62, 0.0), false, true)
		_:
			var panel := _holo_material(f, "panel")
			f.put(MeshFactory.cylinder(0.7, 0.35), palette["dark"], spot, Vector3(0.0, 0.175, 0.0))
			f.put(MeshFactory.cylinder(0.55, 0.04), palette["neon"], spot, Vector3(0.0, 0.37, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.8, 0.12, 0.45), beam, spot, Vector3(0.0, 0.62, 0.0), false, true)
			# PlaneMesh liegt in x/z: um x aufgestellt (v = 0 kommt nach oben, das Motiv steht richtig), die
			# zweite Fläche zusätzlich um 90° um die Senkrechte gedreht.
			for yaw: float in [0.0, PI / 2.0]:
				var face: MeshInstance3D = f.put(MeshFactory.plane(PANEL), panel, spot, Vector3(0.0, 0.85 + PANEL.y / 2.0, 0.0), false, true)
				face.rotation = Vector3(PI / 2.0, yaw, 0.0)


## Ein KLEINES Holo-Stück (holo_small) in seinen Wandplatz bauen – dieselben Regeln wie beim großen Feature: alles
## an EINEM Möbelstück, die Hologramm-Teile "ghost". Maße fest (Mesh-Cache), Ringe mindestens 0,2 m stark.
##   0 SCHLANKE SÄULE  Sockel, Leuchtring, Lichtkegel, darüber senkrechter Ring mit Datenwürfel (1,8 m, 0,9 x 0,9)
##   1 WANDPROJEKTOR   flache Konsole an der Wand mit Leuchtleiste, darüber eine schräg nach hinten gelehnte
##                     Projektion, die über die 1,1-m-Schnittkante der Wand ragt (1,6 m, 1,5 x 0,45)
##   2 TISCHPROJEKTOR  runder Beistelltisch mit Glasplatte, kurzer Kegel, Kugel mit Umlaufring (1,85 m, 1,2 x 1,2)
static func _build_small(f, spot: Dictionary, kind: int) -> void:
	var palette: Dictionary = f.palette
	if _dancers_here(f):
		# TÄNZERINNEN-REGEL wie bei _build_feature: Sockel, Konsole bzw. Tisch bleiben, darauf tanzt eine kleine Tänzerin
		match kind:
			0:
				_holo_material(f, "beam")
				_holo_material(f, "solid")
				f.put(MeshFactory.cylinder(0.28, 0.2), palette["metal"], spot, Vector3(0.0, 0.1, 0.0))
				f.put(MeshFactory.cylinder(0.22, 0.04), palette["neon"], spot, Vector3(0.0, 0.22, 0.0))
				_zone_dancer(f, spot, Vector3(0.0, 0.24, 0.0), 1.5, 3.0, HoloDancer.STAND)
				f.meshes += 3
			1:
				_holo_material(f, "panel")
				f.put(MeshFactory.box(Vector3(1.3, 0.35, 0.3)), palette["dark"], spot, Vector3(0.0, 0.175, 0.05))
				f.put(MeshFactory.box(Vector3(1.2, 0.04, 0.2)), palette["neon"], spot, Vector3(0.0, 0.37, 0.05))
				_zone_dancer(f, spot, Vector3(0.0, 0.39, -0.02), 1.35, 4.0, HoloDancer.STAND)
				f.meshes += 1
			_:
				_holo_material(f, "beam")
				_holo_material(f, "solid")
				f.put(MeshFactory.cylinder(0.5, 0.5), palette["dark"], spot, Vector3(0.0, 0.25, 0.0))
				f.put(MeshFactory.cylinder(0.55, 0.04), palette["glass"], spot, Vector3(0.0, 0.52, 0.0))
				f.put(MeshFactory.cylinder(0.2, 0.04), palette["neon"], spot, Vector3(0.0, 0.56, 0.0))
				_zone_dancer(f, spot, Vector3(0.0, 0.58, 0.0), 1.35, 5.0, -1)
				f.meshes += 3
		return
	match kind:
		0:
			var beam := _holo_material(f, "beam")
			var solid := _holo_material(f, "solid")
			f.put(MeshFactory.cylinder(0.28, 0.2), palette["metal"], spot, Vector3(0.0, 0.1, 0.0))
			f.put(MeshFactory.cylinder(0.22, 0.04), palette["neon"], spot, Vector3(0.0, 0.22, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.34, 0.06, 0.9), beam, spot, Vector3(0.0, 0.69, 0.0), false, true)
			f.put(MeshFactory.torus(0.16, 0.36, 24, 8), solid, spot, Vector3(0.0, 1.42, 0.0), false, true)
			f.put(MeshFactory.box(Vector3(0.24, 0.24, 0.24)), solid, spot, Vector3(0.0, 1.42, 0.0), false, true)
		1:
			var panel := _holo_material(f, "panel")
			f.put(MeshFactory.box(Vector3(1.3, 0.35, 0.3)), palette["dark"], spot, Vector3(0.0, 0.175, 0.05))
			f.put(MeshFactory.box(Vector3(1.2, 0.04, 0.2)), palette["neon"], spot, Vector3(0.0, 0.37, 0.05))
			# PlaneMesh liegt in x/z mit der Normalen nach oben. Um x fast aufgestellt (v = 0 kommt nach oben),
			# dann um 180° gedreht: Die Normale zeigt in den RAUM (lokal -z) und um PANEL_TILT nach oben – zur
			# Kamera, die mit 50° von oben schaut. Das Motiv steht aufrecht und nicht gespiegelt.
			var face: MeshInstance3D = f.put(MeshFactory.plane(PANEL_SMALL), panel, spot, Vector3(0.0, 1.2, 0.0), false, true)
			face.rotation = Vector3(PI / 2.0 - PANEL_TILT, PI, 0.0)
		_:
			var beam := _holo_material(f, "beam")
			var solid := _holo_material(f, "solid")
			f.put(MeshFactory.cylinder(0.5, 0.5), palette["dark"], spot, Vector3(0.0, 0.25, 0.0))
			f.put(MeshFactory.cylinder(0.55, 0.04), palette["glass"], spot, Vector3(0.0, 0.52, 0.0))
			f.put(MeshFactory.cylinder(0.2, 0.04), palette["neon"], spot, Vector3(0.0, 0.56, 0.0))
			f.put(MeshFactory.tapered_cylinder(0.3, 0.06, 0.35), beam, spot, Vector3(0.0, 0.755, 0.0), false, true)
			f.put(MeshFactory.sphere(0.3, 0.6), solid, spot, Vector3(0.0, 1.3, 0.0), false, true)
			f.put(MeshFactory.torus(0.34, 0.54, 24, 8), solid, spot, Vector3(0.0, 1.3, 0.0), false, true)


## Tänzerinnen-Regel (wie interior_vignettes_life._dancers_here): Pleasure District außer Klinik/Labor/Serverraum und jeder
## Club – nur mit Modell. Nutzer 2026-10-14: „die Holo-Sachen sehen aus wie nix, da müssen Tänzerinnen hin“.
static func _dancers_here(f) -> bool:
	var use := String(f.use_key)
	if use in ["klinik", "lab", "server"]:
		return false
	if use != "club" and String(f.district) != "vergnuegen":
		return false
	return HoloDancer.available()


## 3D-Holo-Tänzerin in den Stellplatz (Füße bei at, Blick in den Raum); style −1 = Stand/Boden/Sitz aus dem Standort.
static func _zone_dancer(f, spot: Dictionary, at: Vector3, height: float, salt: float, style: int) -> void:
	var pos: Vector2 = spot["pos"]
	var key: int = hash(Vector3(pos.x, pos.y, 50.0 + salt))
	if style < 0:
		style = [HoloDancer.STAND, HoloDancer.FLOOR, HoloDancer.SIT][(key >> 11) % 3]
	var dancer := HoloDancer.create(f.piece_node(spot), height, key % HoloDancer.PALETTES.size(),
		float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP, 1.0, style)
	if dancer != null:
		dancer.position = at
		HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)
