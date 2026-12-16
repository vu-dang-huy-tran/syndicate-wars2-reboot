extends RefCounted
## block_builder.gd – Füllt einen Häuserblock mit Gebäuden. Block-Typen:
##   Blockrand  – Eckhäuser + Reihenhäuser rund um einen Innenhof, eine Durchfahrt führt hinein
##   Türme      – ein Hochhaus mit zwei niedrigeren Flügeln oder zwei Hochhausscheiben, alle mit Tür auf dem Boden
##   Zeilen     – 2–3 Häuserzeilen mit schmalen Gassen dazwischen
##   Platz      – Zentrum der Stadt: Kioske, Pflanzkübel mit Bäumen, freie Fläche für die Agenten
##   Hallen     – Industrie: flache Werkhallen mit Schloten, Tanks und Warnlichtern
##   Grünanlage – kleiner Park: Rasen, Bäume, Wege, ein Hologramm in der Mitte
##   Wasserplatz – flaches, begehbares Spiegelbecken mit Lichtstelen, Trittsteinen und Hologramm (effects/water.gd)
## Welche Typen wie oft vorkommen und wie hoch gebaut wird, bestimmt das Viertel (_ctx.district, districts.gd).
## STRASSENTYPEN: In Blockrand und Zeilen steht auf einem Teil der Parzellen kein gewöhnliches Reihenhaus,
## sondern ein kleiner Laden aus BuildingTypes.SMALL – Stripclub, Ripperdoc, Arkade, Nudelbar, Pfandhaus.
## Welche ein Viertel zulässt und wie oft, steht dort unter "small_types" und "small_share".
## HOFPROGRAMM: Ein Blockrand mit leerem Hof war die Hälfte des Grundstücks Luft (gemessen an 53 Blockrändern:
## Grundflächen-Anteil 0,40–0,51, Median 0,46 – „nur Hochhäuser am Rand und in der Mitte nichts"). Der Hof
## bekommt deshalb aus einem eigenen Würfel (HOF_SEED_OFFSET) eines von fünf Programmen: (a) Innenturm auf
## Sockel, (b) überdachter Markt, (c) Dachgarten-Sockel, (d) Werkhof, (e) Innenplatz – siehe _build_courtyard.
## Das Hofprogramm tauscht für seine Dauer den Stadt-RNG gegen den Hof-Würfel (siehe _build_courtyard):
## Die Stadt danach bleibt, wie sie war. Ein Sockeldach haben die Turmblöcke nicht mehr – ihre Türme stehen
## auf dem Boden, damit sie Tür und Aufzug bekommen; _podium_annexes hat seitdem KEINEN Aufrufer (siehe dort).
## GRUNDFLÄCHE („warum haben Hochhäuser nicht einfach mehr Fläche, um die Mitte mehr zu nutzen?“): Gemessen an
## 162 bebauten Blöcken (registrierte Erdgeschosse je Grundstück) lag der Blockrand ohne Hofsockel bei 0,43–0,54
## (22 von 53 unter 0,55), die Zeilen im Median bei 0,75, und die Türme deckten nur 0,41 ihres Sockeldachs. Seit
## 2026-09-21 sind die BAUKÖRPER SELBST tief, nicht nur der Hof gefüllt: Blockrand-Ring 15–23,5 m statt 6,8–8,4
## (PERIMETER_DEPTH, dazu Hinterhäuser hinter den Straßentypen), Zeilen 15,5–24 m statt 11,6 (ROW_DEPTH_MAX),
## Sockeltürme bis an den Sockelrand (TOWER_SINGLE, TOWER_PAIR). Das Hofprogramm bleibt der Rückfall für Höfe ab
## HOF_MIDDLE_MIN Kante. Alle Würfe aus dem Stadt-RNG stehen wie vorher, nur ihre Ergebnisse sind andere Maße.
## Gemessen danach (157 bebaute Blöcke): Blockrand 0,79–0,93 (Median 0,89), Zeilen 0,83–0,91 (0,88), Türme 0,82–0,87
## des Sockeldachs, kein bebauter Block unter 0,55, keine Überschneidung (vorher 4 – die Turmpaare im Finanzviertel);
## 1.855 statt 2.962 begehbare Häuser und 169k statt 220k Knoten, weil weniger, dafür größere Häuser stehen.
## HALBER BLOCK („gebäude die einen gesamten block belegen sind doch zu groß maximal die hälfte eines blocks bitte“):
## Kein Haus bedeckt mehr als MAX_LOT_SHARE des Grundstücks, den Rest füllt ein zweites oder drittes Haus hinter
## einer Gasse von SPLIT_GAP (siehe MAX_LOT_SHARE, _build_solitaer, _build_towers, _build_halls).

const GrassSprites = preload("res://scripts/world/grass_sprites.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const BuildingBuilder = preload("res://scripts/world/building_builder.gd")
const AdvertisingBuilder = preload("res://scripts/world/advertising_builder.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const Water = preload("res://scripts/effects/water.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
## Rasenfabrik des Zentralparks (Park.lawn_material): Grünanlagen und Dachgärten tragen denselben Rasen-Shader.
## Kein Preload-Zyklus: park.gd lädt nur config, mesh_factory, material_library und landmark_kit.
const Park = preload("res://scripts/world/landmarks/park.gd")

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const ALLEY_WIDTH := 2.6          # breit genug für Figuren (NavMesh-Radius 0.5)
## Parzellenbreiten. Vorher 3,5–7,5 m: Das ergab je Blockseite drei bis fünf schmale Scheiben, und ein
## 20 m hohes Haus auf 6,7 m Breite steht da wie ein Brett. Jetzt weniger, dafür breitere Häuser.
const PARCEL_MIN := 4.5           # schmalstes Reihenhaus
const PARCEL_MAX := 10.0
## Türme auf dem Sockel: Anteil der Grundstücksbreite statt fester Meterzahlen (siehe _build_towers).
## GRUNDFLÄCHE („warum haben Hochhäuser nicht einfach mehr Fläche?“): Mit 0,60–0,88 der Kante, gekappt bei 30 m,
## deckte ein Turm auf dem 53-m-Sockel 32 % der Fläche, zwei Türme 34 % (Median über 29 Turmblöcke: 0,41). Der
## Block las sich als flacher Kasten mit einer Stange darauf. Danach füllte EIN Turm den Sockel bis auf TOWER_EDGE
## (bis 2.600 m², fast das ganze Grundstück – zu groß, siehe MAX_LOT_SHARE). Jetzt wird aus dem Einzelturm ein KERN
## (TOWER_CORE seines alten Grundrisses, höchstens ein halber Block) mit zwei niedrigeren Flügeln in L-Form
## (_core_and_wings); ZWEI Türme werden zwei Scheiben nebeneinander mit einer Fuge von TOWER_PAIR_GAP, die zweite
## bleibt etwas kürzer (freie Ecke), und keine der beiden wird breiter als ein halber Block.
const TOWER_SINGLE := Vector2(0.90, 0.98)   # Wurfspanne des alten Einzelturms (47,7–51,9 m), Grundlage des Kerns
const TOWER_CORE := 0.72                    # Kern = 0,72 x alter Grundriss: 34–37 m, dann auf CORE_SHARE geklemmt
const TOWER_PAIR := Vector2(0.42, 0.58)     # zwei Scheiben: Anteil der ersten an der gemeinsamen Breite
const TOWER_PAIR_GAP := 3.0       # Fuge zwischen den Scheiben – eine Figur passt durch, mehr nicht
const TOWER_PAIR_SHORT := 0.88    # so weit darf die zweite Scheibe kürzer sein als der Sockel (freie Ecke)
const TOWER_EDGE := 0.6           # so viel Sockelrand bleibt neben einem Turm stehen
## Fronten der Türme, die Kamera-Seiten zuerst (dort liegt die Haustür samt Aufzug). Seit die Türme auf dem
## Boden stehen, haben sie an JEDER Seite Straße, Platzstreifen oder Fuge vor sich – und ab 20 m Kante an jeder
## Seite einen Eingang (jede Front mit Tür ist einer, building_builder.MULTI_DOOR_FROM).
const TOWER_FRONTS := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
const PODIUM_STRIP := 3.0         # freier Streifen an EINER Sockelseite: Holo-Projektor (Strahlradius 1,3) plus Luft
## Obergrenze für einen Turm auf einem HOFSOCKEL (_hof_sockelturm). Die Sockeltürme der Turmblöcke füllen ihr
## Grundstück jetzt ganz (TOWER_SINGLE); der Turm im Hof eines Blockrands bleibt eine Nummer kleiner.
const TOWER_MAX := 30.0
## Höhenzuschlag für tiefe Baukörper (siehe _deep): Die Höhenspannen der Archetypen stammen aus der Zeit der
## 7–12 m tiefen Häuser. Ein 48-m-Turm mit 18–30 m Höhe wäre eine flache Kiste, ein 20-m-Eckhaus mit 12 m ein
## Würfel. Nur das ERGEBNIS des Höhenwurfs wird skaliert, kein Wurf kommt dazu.
const TOWER_HEIGHT_BOOST := 1.4
const CORNER_HEIGHT_BOOST := 1.45
const ROW_HEIGHT_BOOST := 1.3
## Zeilenbebauung: So tief darf eine Zeile werden. Mit 12 m standen auf 53 m vier Zeilen à 11,6 m mit drei Gassen
## (gemessen 0,75 des Grundstücks, mit Straßentypen). Jetzt zwei Zeilen à 24 m – die Gasse dazwischen nimmt den
## Rest auf, höchstens ROW_ALLEY_MAX – oder drei à 15,5 m mit 3,25-m-Gassen.
const ROW_DEPTH_MAX := 24.0
const ROW_ALLEY_MAX := 5.0
const ROWS_MAX := 6
## Blockrand: Tiefe des Rings. Mit 6,8–8,4 m auf 53 m stand der Ring auf 30 % des Grundstücks, alles Übrige war
## Hof (gemessen 0,43–0,54 ohne, bis 0,83 mit Hofsockel). Jetzt 15–23,5 m: gegenüberliegende Zeilen kommen sich
## bis auf einen Lichthof von 6–23 m nahe, die Eckhäuser sind mit 15–23,5 m Kante echte Turmblöcke. Der Lichthof
## bleibt mindestens PERIMETER_MIDDLE_MIN breit: ALLEY_WIDTH plus die Balkone beider Seiten (je 0,9 m), damit die
## Durchfahrt als Gasse durch den ganzen Hof reicht und jede Hoftür erreichbar bleibt.
const PERIMETER_DEPTH := Vector2(15.0, 23.5)
const PERIMETER_MIDDLE_MIN := 6.0
## Hinterhaus hinter einem Straßentyp (_rear_house): erst ab dieser Resttiefe – darunter wäre es eine Wand mit Tür.
const REAR_DEPTH_MIN := 3.0
## Namen der Bautypen in der Reihenfolge der Viertel-Gewichte (districts.gd "types"), siehe archetypes.
const ARCHETYPES := ["blockrand", "tuerme", "zeilen", "hallen", "gruen", "wasser", "parkplatz", "solitaer"]

## --- Höchstens ein halber Block je Haus -------------------------------------------------------------
## Gemessen (1.955 Häuser aus Blöcken, 180 bebaute Blöcke) lagen 57 Häuser über der Hälfte des 53-m-Grundstücks
## (1.404,5 m²): alle Solitäre mit einem Haus über das GANZE Grundstück (53 x 53 m = 2.809 m² – Kaufhaus, Hochhaus
## und der Sockel der Datenfestung), die Riegel der Wohnsilos (bis 1.855 m²), die Einzeltürme der Turmblöcke (bis
## 2.600 m²) und die ungeteilten Werkhallen (53 x 32,9 m = 1.741 m²). Jedes dieser Häuser wird jetzt so gekappt,
## dass es höchstens MAX_LOT_SHARE bedeckt, und den Rest des Blocks füllt ein zweites oder drittes Haus hinter einer
## Gasse – der Block bleibt bebaut, nur nicht mehr von EINEM Haus. Blockrand, Zeilen und Hofprogramm lagen schon
## darunter (Eckhaus höchstens 23,5 x 23,5 = 552 m², Zeilenhaus 11 x 24, Hofsockel 17 x 17) und bleiben, wie sie sind.
const MAX_LOT_SHARE := 0.5
const LOT_EDGE := Config.SIDEWALK_SIZE - 2.0 * Config.SIDEWALK_SETBACK   # 53 m, dieselbe Rechnung wie in build()
const MAX_FOOTPRINT := MAX_LOT_SHARE * LOT_EDGE * LOT_EDGE              # 1.404,5 m²
## Gasse zwischen den Teilen eines geteilten Blocks: 3,0 m wie TOWER_PAIR_GAP und HOF_GAP – ALLEY_WIDTH plus Luft
## für die Balkone (0,9 m), die nur an EINER Seite der Gasse hängen (Kameraseiten). Jede Gasse läuft von Straße zu
## Straße oder von der Straße in die nächste Gasse; die Türen dort bleiben erreichbar.
const SPLIT_GAP := 3.0
## Würfel der ZUSÄTZLICHEN Häuser eines geteilten Blocks, gesät aus dem Blockmittelpunkt und für deren Bau in
## _ctx.rng eingehängt (_house_own, wie beim Hinterhaus). Ein Block hat genau einen Archetyp, darum teilen sich
## Solitär, Türme und Hallen diesen Salt, ohne sich je zu treffen. Belegt sind sonst 4242, 5519, 5527, 5531, 7001,
## 7103, 7211, 7331, 7717, 7823, 7919, 8081, 8117, 8231, 8353, 8419, 9137, 9311, 9473, 9587.
const SPLIT_SEED_OFFSET := 9661
## Kern mit Flügeln (_core_and_wings): Kante des Kerns als Anteil des Grundstücks. 0,70 x 53 = 37,1 m ist knapp das
## größte Quadrat unter der Hälfte (37,48 m); für die beiden Flügel bleiben 12–17 m Tiefe.
const CORE_SHARE := Vector2(0.62, 0.70)
## Unter dieser Resttiefe bekommt der Kern keinen Flügel: Aufzugsschacht plus Gang brauchen 6 m (ROOF_MIN_DECK).
const WING_MIN := 6.0
## Wohnsilo (_solitaer_riegel): Tiefe des Riegels und Länge des Flügels als Anteil des Grundstücks. Vorher 0,56–0,66
## Tiefe (bis 1.855 m²) und 0,42–0,6 Flügel; jetzt höchstens die Hälfte, dafür ein längerer Flügel hinter der Gasse.
const RIEGEL_DEPTH := Vector2(0.42, 0.5)
const RIEGEL_WING := Vector2(0.6, 0.86)
## --- CYBER LABS (Nutzer 2026-10-12: „Das Labor ist ein GROSSES Gebäude, nur ZWEI Etagen hoch“) -------------------------
## Bautyp des Labors (= CyberLabs.TYPE_KEY, building_types.gd BIG "cyberlab"; die Regeldatei wird hier nicht vorgeladen, sie
## zieht walker.gd nach). Labore werden NIE gewürfelt – der Typ steht in keiner Viertel-Liste, sonst lieferte
## BuildingTypes.pick für jeden Solitär der Stadt etwas anderes. Ein Solitär wird zum Labor (_lab_swap), wenn
##   1. der Würfel des Blocks eine KLINIK gezogen hat (LAB_FROM) – gemessen 2026-10-12 in der 11x11-Stadt zwei Stück:
##      Block 1,-1 (93 m vom Startplatz) und 1,2 (148 m), beide in der Innenstadt;
##   2. er im Viertel der Ripperdocs steht (dessen "small_types" LAB_QUARTER enthält – die Slums): Block -3,3 (280 m).
## Damit hat die Rasterstadt drei Labore. Getauscht wird NACH allen Würfen des Solitärs (Typ, Etagen, Meter, Richtung) –
## seit jeder Block seinen eigenen Würfel hat (city_builder._block_rng), bleibt jeder andere Block bitgleich. Eine
## ausdrückliche Vorgabe im Editor ("type": "klinik") bleibt eine Klinik, "type": "cyberlab" ist immer ein Labor.
const LAB_TYPE := "cyberlab"
const LAB_FROM := "klinik"
const LAB_QUARTER := "ripperdoc"
## Genau zwei Etagen – auch gegen eine Höhenvorgabe des Editors (Nutzer: „nur ZWEI Etagen hoch“)
const LAB_FLOORS := 2
## Vorplatz: zwei Pflanzkübel mit Leuchtkante im Grün-Cyan des Labors, LAB_PLANTER_OUT vor der Fassade und
## LAB_PLANTER_SIDE links und rechts der mittigen Haupttür (Vordach 6 m, dazwischen bleiben 6,6 m Weg frei)
const LAB_PLANTER_OUT := 4.5
const LAB_PLANTER_SIDE := 4.5
## Klinik (_solitaer_winkel): Breite des Querbaus. Vorher 0,36–0,46; der Querbau stieß ohne Fuge an den Riegel.
## Jetzt steht er hinter SPLIT_GAP und wird dafür breiter, damit die Winkelfigur den Block weiter füllt.
const WINKEL_WING := Vector2(0.5, 0.64)
## Werkhalle ohne Zwilling: Tiefe als Anteil des Grundstücks. Sie wird jetzt LÄNGS in zwei Hallen geteilt
## (2 x 25 m statt 53 m); 0,66 statt 0,62 gleicht die Gasse aus, der Tankhof bleibt 18 m tief.
const HALL_DEPTH_SINGLE := 0.66

## --- Hofprogramm (siehe Kopf der Datei) --------------------------------------------------------------
## Eigener Würfel je Block, gesät aus dem Blockmittelpunkt – aus _ctx.rng fällt für den Hof KEIN Wurf.
## Belegt sind sonst 4242, 5519, 7001, 7103, 7211, 7331, 7717, 7823, 7919, 8081, 8117, 8231, 8353, 9137.
const HOF_SEED_OFFSET := 9311
## Gasse zwischen Ring und Hofbebauung. Die Hofseiten der Reihenhäuser tragen Eingänge und Schaufenster
## (fronts [normal, -normal]); ein Sockel direkt davor deckte sie zu. 3,0 m statt ALLEY_WIDTH, weil Balkone
## und Markisen der Hofseite bis 0,9 m in die Gasse ragen.
const HOF_GAP := 3.0
## Ab dieser Hofkante bekommt der Hof ein Programm: 2 × (HOF_GAP + 6 m halbe Baufläche) – dieselbe Grenze wie
## usable >= 6 in _build_courtyard. Darunter ist der Hof ein Lichthof mit Gasse, kein Bauplatz; seit der Ring
## PERIMETER_DEPTH tief ist, trifft das auf gut zwei Drittel der Blockränder zu (Ringtiefe über 17,5 m).
const HOF_MIDDLE_MIN := 2.0 * (HOF_GAP + 6.0)
## Unter diesem Anteil registrierter Ringfläche am Grundstück bekommt der Hof immer einen Sockel (Programm a
## oder c): Ein Ring aus lauter kleinen Läden (Vergnügungsviertel, small_share 0,32) trägt sonst zu wenig.
## Gemessen lag der Ring bei 0,40–0,51.
const HOF_RING_MIN := 0.42
## Kiosk im Hof. Begehbar registriert braucht er Front >= 3,4, Tiefe >= 2,5, Höhe >= 3,3 (siehe SMALL_*).
## Unter 5,0 m Kante bekommt sein Dach keine Klimageräte (building_builder._add_roof) – so passt ein
## Marktdach darüber, ohne dass etwas hindurchsticht. Raster 7,5 = 4,5 m Stand + 3,0 m Gasse.
const KIOSK := Vector3(4.5, 3.6, 4.5)
const KIOSK_PITCH := 7.5
const CANOPY_Y := 4.3             # Mitte des Marktdachs: 0,37 m über der Dachplatte eines Kiosks (3,85)
const CANOPY_WIDTH := 2.9         # knapp Gassenbreite, siehe _hof_markt
const PIPE_Y := 4.5               # Rohrbrücken des Werkhofs, hoch genug über der Durchfahrt
## Anbauten auf dem Sockeldach der Türme: erst ab diesem freien Anteil des Sockels, höchstens so viele,
## Kanten zwischen 6 m (sonst ein Kasten) und 16 m (sonst ein dritter Turm).
const PODIUM_FREE_MIN := 0.4
const ANNEX_MAX := 2
const ANNEX_MIN_SIDE := 6.0
const ANNEX_MAX_SIDE := 16.0
## Pflanzkübel, Bank, Pavillon: feste Maße, damit der Mesh-Cache greift und MultiMesh sie bündeln kann.
const PLANTER_BOX := Vector3(2.4, 0.7, 2.4)
const PLANTER_RIM := Vector3(2.45, 0.06, 2.45)
## E4a (2026-11-23) KÜBEL OHNE LEUCHTKACHEL (Bildkritik der Karten K11/K9, Nachtrag L1): PLANTER_RIM war eine VOLLE Platte über
## der ganzen Oberseite (emissiv 1,2) – von oben las sich jeder Kübel als leuchtendes Quadrat, „Platzhalter-Kacheln“ (K11: 52,
## K9: 88 Stück). Jetzt bleibt von der Platte nur ein RAHMEN mit denselben Außenmaßen (_planter_frame_mesh, PLANTER_RIM_WIDTH
## breit), darin liegt dunkle Erde (PLANTER_SOIL). Der Rahmen leuchtet mit PLANTER_RIM_ENERGY wie der Leuchtrahmen der Schilder
## (advertising_builder.text_sign: dunkle Platte, Rahmen 2,0) – dünne Leisten brauchen Helligkeit statt Fläche, und die Leuchtfläche
## (auch für das farbige SDFGI-Licht) schrumpft auf gut ein Fünftel. Gleich bleiben Kübel, Kollision, Deckung (props "tree":
## 4,3 m, 60 HP), Gruppe "trees", Stamm und Krone und ALLE WÜRFE: Die Neonfarbe kommt wie bisher als Parameter aus demselben Zug
## (die Karten stimmen ihre Kübelfarben über die PROPS-Reihenfolge ab). Je Kübel ein Knoten mehr (die Erde, ohne Schatten).
const PLANTER_RIM_WIDTH := 0.14
const PLANTER_RIM_ENERGY := 2.0
const PLANTER_SOIL := Color(0.14, 0.1, 0.07)
## Erde über der Rahmenmitte: Der Rahmen reicht ±0,03 um seine Mitte (0,33 über der Kübelmitte), der Kübeldeckel liegt bei +0,02 –
## die Erde also 5 mm über dem Deckel und 5 mm unter der Rahmenoberkante.
const PLANTER_SOIL_LIFT := 0.025
const BENCH := Vector3(1.8, 0.45, 0.5)
const PAVILION_ROOF := Vector3(5.0, 0.2, 5.0)
const PAVILION_HEIGHT := 2.7

## --- Straßentypen (Stripclub, Ripperdoc, Arkade, Nudelbar, Pfandhaus) ------------------------------
## Eigener Würfel, gesät aus der Parzellenposition. Aus _ctx.rng darf hier KEIN Zug kommen: Die ganze
## Stadt hängt an diesem einen RNG, ein zusätzlicher Wurf verschöbe jedes danach gebaute Haus.
## Belegt sind sonst 4242, 5519, 7001, 7103, 7211, 7331, 7717, 7823, 7919, 8081, 8117, 8231.
const SMALL_SEED_OFFSET := 8353
## WÜRFELRASTER der Straßentypen (Straßenumbau 2026-10-21: Raster 66 -> 73 m, Grundstück bleibt 53 m). Gewürfelt wird aus
## der Lage IM BLOCK, umgerechnet auf den alten 66-m-Blockmittelpunkt (_seed_at): Jede Parzelle bekommt denselben Laden wie
## vor dem Umbau. Vorher würfelte die Weltlage – nach dem Umbau baute Free Roam auf Block 1,0 keinen Laden mehr, und die
## Blockvorgabe {"small": "pfandhaus"} verfiel still (Pfandhaus 75,7 statt 40,8 m vom Start).
const SEED_GRID := 66.0
## Würfel des Hinterhauses (_rear_house), gesät aus dessen Position. Belegt sind sonst 4242, 5519, 7001, 7103,
## 7211, 7331, 7717, 7823, 7919, 8081, 8117, 8231, 8353, 8419, 9137, 9311, 9473.
const REAR_SEED_OFFSET := 9587
## Kleinste Maße, mit denen building_builder.build ein Haus noch begehbar registriert: die Front braucht
## DOOR_WIDTH + 1,4 = 3,4 m für Tür und Wandstücke, die Tiefe 2,5 m, die Höhe FLOOR_HEIGHT + 0,3 = 3,3 m.
## Eine einstöckige Nudelbar bekommt deshalb 3,6 m Höhe statt 3,0 – sonst fiele sie aus dem begehbaren
## Bestand und wäre nur noch eine Kiste am Straßenrand.
const SMALL_FRONT_MIN := 3.4
const SMALL_DEPTH_MIN := 2.6
const SMALL_HEIGHT_MIN := Config.FLOOR_HEIGHT + 0.6
const SMALL_STEP := 0.5           # Raster für Front und Tiefe, siehe _snap

var _ctx: BuildContext
var _buildings: BuildingBuilder
var _count := 0                   # für eindeutige Node-Namen
## Welcher Archetyp auf welchem Block steht (Vector2i(gx, gz) -> Name aus ARCHETYPES bzw. "platz"). Dasselbe
## Dictionary hängt als Meta "block_archetypes" an der Gehweg-Navigation, damit Messungen und Werkzeuge es
## nach dem Stadtbau noch finden – den BlockBuilder selbst hält danach niemand mehr.
var archetypes: Dictionary = {}
## Tabelle der Straßentypen aus data/building_types.gd. Nachgeschlagen über die Konstantentabelle des
## Skripts statt direkt als BuildingTypes.SMALL: Diese Datei muss auch dann noch übersetzen, wenn es SMALL
## dort (noch) nicht gibt – dann bleibt die Stadt einfach ohne Straßentypen, statt gar nicht zu starten.
var _small_types: Dictionary = {}
## Rasenmaterialien (Park.lawn_material) je Maß geteilt: Der Rasen-Shader nimmt die Flächenmitte aus dem Mesh-
## Ursprung, deshalb reicht EIN Material für alle 53-m-Grünanlagen und eines je Dachgartengröße statt eines je
## Block (spart Materialien und später je Wetter-Tick ebenso viele Uniform-Aufrufe). Privat angelegt, der
## make()-Cache bleibt unberührt.
var _lawn_materials: Dictionary = {}
## E4a (2026-11-23) Leuchtrahmen der Pflanzkübel (_planter_frame_mesh): EIN Mesh je Stadtbau, von allen Kübeln geteilt
var _planter_frame: ArrayMesh = null
## VORGABEN DES MISSIONSEDITORS je Block: Vector2i(gx, gz) -> {"archetype": Name aus ARCHETYPES oder "platz",
## "type": Bautyp aus BuildingTypes.BIG (nur Solitär; "cyberlab" = CYBER LAB, siehe LAB_TYPE), "height": Meter (Solitär
## und Türme, 0 = gewürfelt; das Labor bleibt zweigeschossig), "small": Straßentyp aus BuildingTypes.SMALL für den ERSTEN
## Laden des Blocks (siehe _small_plan)}.
## Setzt city_builder vor dem Bau (city_edits.gd). Leer = die Stadt würfelt wie immer.
var overrides: Dictionary = {}
## Vorgabe des Blocks, der gerade gebaut wird (sonst leer) – _build_solitaer, _build_towers und _small_plan lesen sie
var _force: Dictionary = {}
## Vorgabe "small" des laufenden Blocks schon vergeben? Sie gilt nur für EINEN Laden (_small_plan).
var _small_forced_done := false
var _armoury_placed := false
## Höchste Höhe, die der Editor einem Haus geben darf (Kamera-Sichtweite, Dachlandung, Posten)
const FORCED_HEIGHT_MAX := 150.0

## --- GELÄNDE (terrain.gd) -----------------------------------------------------------------------------
## Jedes Haus bekommt eine ebene Fläche ("Pad") in Höhe des Geländes unter seiner Grundrissmitte. Der Gehweg des
## Blocks (city_builder -> terrain_builder.slab) ist unter jedem Pad eben und läuft über PAD_APRON Meter weich auf
## den Hang zurück. So stehen Türen immer bündig mit dem Gehweg davor – ohne Treppen-Sonderbauten –, und in
## Gassen zwischen zwei Häusern verschiedener Höhe entsteht von selbst eine Rampe. Alles andere im Block (Kübel,
## Bänke, Dachgärten, Kioskdächer …) hebt _settle_on_terrain danach um die Höhe der Fläche an seiner Stelle – was
## auf einem Haus steht, hebt sich also genau mit dem Haus.
## Brunnenbecken, Rasen und Parkplatz-Asphalt sind ebene Platten und bekommen ebenfalls ein Pad.
const PAD_APRON := Terrain.PAD_APRON
## Pads des Blocks, der gerade gebaut wird: [{"rect": Rect2 (x/z), "base": Oberkante}]
var pads: Array = []
## Pads aller gebauten Blöcke: Vector2i -> Array (für surface_at nach dem Stadtbau: Laternen, Möbel, Gehwegplatte)
var block_pads: Dictionary = {}


func _init(ctx: BuildContext) -> void:
	_ctx = ctx
	_buildings = BuildingBuilder.new(ctx)
	var types_script: Script = BuildingTypes
	_small_types = types_script.get_script_constant_map().get("SMALL", {})


## Werbe-Builder (für Werbung außerhalb der Blöcke, z. B. über Kreuzungen).
func ads() -> AdvertisingBuilder:
	return _buildings.ads


## Gebäude-Builder (für die Wahrzeichen).
func buildings() -> BuildingBuilder:
	return _buildings


## Baut den Block (gx, gz). Gebäude landen unter navigation, damit sie ins NavMesh einfließen.
## Mit Gelände: danach alles, was kein Haus ist, auf die Fläche des Blocks heben (siehe PAD_APRON).
func build(navigation: Node3D, gx: int, gz: int) -> void:
	var first_child := navigation.get_child_count()
	var first_spot := _ctx.parking_spots.size()
	pads = []
	_build_block(navigation, gx, gz)
	if Terrain.active:
		_settle_on_terrain(navigation, Vector2i(gx, gz), first_child, first_spot)


func _build_block(navigation: Node3D, gx: int, gz: int) -> void:
	var center := Vector3(gx * Config.BLOCK_SPACING, Config.SIDEWALK_HEIGHT, gz * Config.BLOCK_SPACING)
	var lot := Config.SIDEWALK_SIZE - 2.0 * Config.SIDEWALK_SETBACK  # bebaubare Fläche

	if not navigation.has_meta("block_archetypes"):
		navigation.set_meta("block_archetypes", archetypes)
	var forced: Dictionary = overrides.get(Vector2i(gx, gz), {})
	var forced_arche := String(forced.get("archetype", ""))
	if (gx == 0 and gz == 0 and forced_arche == "") or forced_arche == "platz":
		archetypes[Vector2i(gx, gz)] = "platz"
		_build_plaza(navigation, center, lot, bool(forced.get("sky_projector", true)))
		return

	# Bautyp nach den Gewichten des Viertels würfeln:
	# [Blockrand, Türme, Zeilen, Hallen, Grünanlage, Wasserplatz, Parkplatz, Solitär]
	var weights: Array = _ctx.district.get("types", [0.45, 0.25, 0.3, 0.0, 0.0])
	var total := 0.0
	for w: float in weights:
		total += w
	var roll := _ctx.rng.randf() * total
	var type := 0
	for i in weights.size():
		roll -= float(weights[i])
		if roll < 0.0:
			type = i
			break
	# Vorgabe aus dem Missionseditor: Der Wurf oben fällt trotzdem (gleiche Zahl von Zügen), nur sein Ergebnis
	# wird überstimmt. Seit jeder Block seinen eigenen Würfel hat (city_builder._block_rng), bleibt die Änderung
	# ohnehin auf diesen Block beschränkt.
	if ARCHETYPES.has(forced_arche):
		type = ARCHETYPES.find(forced_arche)
	archetypes[Vector2i(gx, gz)] = String(ARCHETYPES[mini(type, ARCHETYPES.size() - 1)])
	_force = forced
	_small_forced_done = false
	_armoury_placed = false
	match type:
		0: _build_perimeter(navigation, center, lot)
		1: _build_towers(navigation, center, lot)
		2: _build_rows(navigation, center, lot)
		3: _build_halls(navigation, center, lot)
		4: _build_green(navigation, center, lot)
		5: _build_water_plaza(navigation, center, lot)
		6: _build_parking(navigation, center, lot)
		_: _build_solitaer(navigation, center, lot)
	_force = {}


## Vorgegebene Höhe des Blocks (Missionseditor) auf ganze Etagen gerundet – oder 0, wenn gewürfelt wird.
func _forced_height() -> float:
	var metres := float(_force.get("height", 0.0))
	if metres <= 0.0:
		return 0.0
	return _storeys(clampf(metres, 6.0, FORCED_HEIGHT_MAX))


# ==============================================================================
#  BLOCK-TYPEN
# ==============================================================================

## Blockrandbebauung: vier Eckhäuser, dazwischen Reihenhäuser, innen ein Hof mit Durchfahrt – und der Hof
## bekommt ein Programm (_build_courtyard), wenn er dafür groß genug bleibt (HOF_MIDDLE_MIN).
## TIEFE STATT HOF: Mit 6,8–8,4 m Ringtiefe stand der Ring auf 30 % des Grundstücks; auch mit Hofprogramm blieben
## 22 von 53 Blockrändern unter 0,55 („Hochhäuser am Rand und in der Mitte nichts“). Jetzt ist der Ring
## PERIMETER_DEPTH tief: Die Eckhäuser sind 15–23,5 m im Quadrat, die Reihenhäuser reichen von der Straße fast bis
## zur Blockmitte, übrig bleibt ein Lichthof von 6–23 m Kante, in den die Durchfahrt führt (gemessen 0,79–0,93 des
## Grundstücks, Median 0,89, kein Blockrand mehr unter 0,55). Der Hof ist über die Durchfahrt erreichbar, also
## tragen die Hofseiten weiter Türen (fronts [normal, -normal]); die Schmalseiten stoßen an Nachbarn oder Eckhaus
## und bleiben ohne Front.
## Straßentypen (_small_plan) behalten ihr Maß und stehen vorn an der Straße; die Resttiefe der Parzelle füllt ein
## HINTERHAUS mit Tür zum Hof (_rear_house) – sonst bliebe hinter jeder Nudelbar ein 15 m tiefer Schacht.
## DETERMINISMUS: Genau dieselben Würfe aus dem Stadt-RNG wie vorher (Tiefe, vier Eckhöhen, Durchfahrtseite,
## Parzellen, Durchfahrt, Zeilenhöhen), nur ihre Ergebnisse sind andere Maße. Das Hinterhaus baut mit getauschtem
## Würfel (siehe _rear_house).
func _build_perimeter(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var half := lot / 2.0
	# Ein Wurf wie vorher, nur auf die neue Spanne; halbe Meter (Mesh-Cache) und begrenzt, damit der Lichthof
	# die Durchfahrt noch als Gasse aufnimmt (PERIMETER_MIDDLE_MIN).
	var depth := _half_metres(minf(rng.randf_range(PERIMETER_DEPTH.x, PERIMETER_DEPTH.y), (lot - PERIMETER_MIDDLE_MIN) / 2.0))
	var middle := lot - 2.0 * depth  # Kantenlänge zwischen den Eckhäusern = Kante des Lichthofs
	var ring_area := 0.0             # registrierte Grundfläche des Rings, entscheidet mit über das Hofprogramm

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var pos := center + Vector3(sx * (half - depth / 2.0), 0.0, sz * (half - depth / 2.0))
			# Eckhaus als Turmblock: 12–24 m auf 7 m Kante waren 2–3:1, auf 20 m Kante wäre das ein Würfel –
			# darum der Zuschlag (_deep). Ab 20 m Kante macht building_builder beide Straßenseiten begehbar.
			var height := _h(_deep(rng.randf_range(12.0, 24.0), depth, 7.6, CORNER_HEIGHT_BOOST))
			_house(navigation, pos, Vector3(depth, height, depth), [Vector3(sx, 0.0, 0.0), Vector3(0.0, 0.0, sz)])
			ring_area += depth * depth

	var passage_side := rng.randi() % SIDES.size()
	var passage_at := 0.0            # Lage der Durchfahrt entlang ihrer Blockseite (für das Hofprogramm)
	var passage_width := ALLEY_WIDTH
	for side_index in SIDES.size():
		var normal: Vector3 = SIDES[side_index]
		var tangent := normal.cross(Vector3.UP)
		var parcels := _split(middle, PARCEL_MIN, PARCEL_MAX)
		var passage := rng.randi() % parcels.size() if side_index == passage_side else -1
		var t := -middle / 2.0
		for i in parcels.size():
			var width: float = parcels[i]
			if i != passage:
				var pos := center + normal * (half - depth / 2.0) + tangent * (t + width / 2.0)
				var height := _h(_deep(rng.randf_range(6.0, 18.0), depth, 7.6, ROW_HEIGHT_BOOST))
				var size := MeshFactory.wall_box(width, height, depth, normal)
				# Ein Teil der Parzellen bekommt einen Straßentyp statt eines Reihenhauses. Die Parzelle
				# selbst bleibt, wie sie ist; der kleinere Laden rückt darin nach vorn an die Straße und
				# an einen seiner Nachbarn, damit die Zeile von vorn geschlossen bleibt.
				# EHRLICH ZUM DETERMINISMUS – wichtig für jeden, der hier misst: Aus _ctx.rng fällt kein
				# zusätzlicher Wurf, _small_plan würfelt aus der Position. Die Zufallsfolge INNERHALB dieses
				# Blocks ist deshalb Zug für Zug dieselbe wie vor den Straßentypen. Die STADT als Ganzes ist
				# trotzdem eine andere: building_builder zieht abhängig von der GRÖSSE des Hauses
				# ("if size.y > 14.0 and rng.randf() < 0.45" und weitere solche Zweige), und ein Laden ist
				# niedriger und kleiner als das Reihenhaus, das er ersetzt. Kippt so ein Zweig, fällt ein Wurf
				# weg oder dazu, und alles danach Gebaute verschiebt sich. Reproduzierbar ja – gleich nein.
				var plan := _small_plan(pos, width, depth)
				if plan.is_empty():
					# Hofseite bekommt auch Eingänge/Details, damit der Lichthof belebt wirkt
					_house(navigation, pos, size, [normal, -normal])
					ring_area += size.x * size.z
				else:
					var small_depth := float(plan["depth"])
					size = MeshFactory.wall_box(float(plan["front"]), float(plan["height"]), small_depth, normal)
					# Der Laden steht vorn an der Straße, sein Rücken stößt ans Hinterhaus: nur die Straßenfront
					_house(navigation, pos + normal * ((depth - small_depth) / 2.0) + tangent * float(plan["shift"]),
						size, [normal], true, String(plan["key"]))
					ring_area += size.x * size.z
					# Hinterhaus über die volle Parzellenbreite bis zum Hof, Tür zum Hof
					if depth - small_depth >= REAR_DEPTH_MIN:
						ring_area += _rear_house(navigation, pos - normal * (small_depth / 2.0), width, depth - small_depth, [-normal])
			else:
				passage_at = t + width / 2.0
				passage_width = width
			t += width

	# Der Hof – NACH dem Ring und mit getauschtem Würfel, damit die Zufallsfolge der Stadt bleibt, wie sie war.
	# Nur wenn er groß genug ist: Unter HOF_MIDDLE_MIN Kante ist er ein Lichthof mit Gasse, kein Bauplatz.
	if middle >= HOF_MIDDLE_MIN:
		_build_courtyard(navigation, center, middle, SIDES[passage_side], passage_at, passage_width, ring_area / (lot * lot))


## SOLITÄR: EIN großer Bautyp auf dem Block. Das ist die Antwort auf die zu kleinen
## Grundflächen – ein Kaufhaus oder ein Wohnsilo nimmt 400 m² statt 100, und die Türme daneben
## bekommen endlich eine Masse, gegen die sie sich absetzen.
## WELCHER Typ hier steht, entscheidet die POSITION (building_types.pick) und nicht der Stadt-RNG:
## Dasselbe Grundstück bekommt bei jedem Start denselben Bau.
## HALBER BLOCK: Kaufhaus, Hochhaus und der Sockel der Datenfestung standen als EIN Haus auf 53 x 53 m. Jetzt ist
## jede Form aus zwei oder drei Häusern desselben Typs gebaut, keines über MAX_LOT_SHARE, getrennt durch Gassen von
## SPLIT_GAP: "block" = zwei Hälften (_solitaer_paar), "kern" = Hochhaus mit Flügeln, "kubus" = Würfel mit
## Sockelflügeln (beide _core_and_wings), "riegel" und "winkel" mit Gasse statt Fuge. Aus dem Stadt-RNG fallen
## dieselben Würfe wie vorher, und er baut dieselbe Zahl von Häusern; jedes Haus darüber hinaus und jede neue
## Entscheidung (Ecke, Teilung, Flügelhöhe) kommt aus dem eigenen Würfel des Blocks (_split_rng).
func _build_solitaer(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var key := BuildingTypes.pick(center, _ctx.district.get("big_types", BuildingTypes.BIG_DEFAULT))
	if BuildingTypes.BIG.has(String(_force.get("type", ""))):
		key = String(_force["type"])   # Bautyp aus dem Missionseditor
	var spec := BuildingTypes.spec(key)
	var range_floors: Vector2i = spec.get("floors", Vector2i(4, 6))
	# Über die ETAGENZAHL skalieren, nicht über die Höhe: Der Fahrstuhl zählt Etagen aus der Bauhöhe,
	# eine krumme Höhe verschenkt das oberste Geschoss.
	# BEIDE Würfe immer ziehen, auch wenn nur einer benutzt wird: Sonst hängt die Zufallsfolge am Bautyp,
	# und der kommt aus der Position – die Stadt wäre zwar reproduzierbar, aber unnötig verflochten.
	var count := clampi(roundi(float(rng.randi_range(range_floors.x, range_floors.y)) * _ctx.height_scale()),
		2, Config.BUILD_FLOORS_MAX)
	var metres := rng.randf_range(28.0, 46.0)
	var height := float(count) * Config.FLOOR_HEIGHT
	if bool(spec.get("tower", false)):
		# Hochhaus: Höhe in Metern statt in Etagen. Begehbar ist jede Etage bis aufs Dach (Config.MAX_FLOORS).
		var span: Vector2 = spec.get("height", Vector2(30.0, 46.0))
		height = _storeys(clampf(metres, span.x, span.y) * _ctx.height_scale())
	if _forced_height() > 0.0:
		height = _forced_height()
	var along_x := rng.randf() < 0.5
	var own := _split_rng(center)
	# CYBER LAB (siehe LAB_TYPE): erst HIER, nach allen Würfen des Solitärs, wird getauscht – vorgegeben oder nach _lab_swap
	if key == LAB_TYPE or (not BuildingTypes.BIG.has(String(_force.get("type", ""))) and _lab_swap(key)):
		_solitaer_lab(navigation, center, lot, along_x, own)
		return
	match String(spec.get("shape", "block")):
		"riegel":
			_solitaer_riegel(navigation, center, lot, height, along_x, key)
		"winkel":
			_solitaer_winkel(navigation, center, lot, height, along_x, key)
		"kubus":
			_solitaer_kubus(navigation, center, lot, height, along_x, key, own)
		"kern":
			_solitaer_kern(navigation, center, lot, height, along_x, key, own)
		_:
			# "block" und unbekannte Formen; ein Hochhaus-Typ ohne eigene Form bekommt trotzdem den Kern
			if bool(spec.get("tower", false)):
				_solitaer_kern(navigation, center, lot, height, along_x, key, own)
			else:
				_solitaer_paar(navigation, center, lot, height, along_x, key, own)


## Kaufhaus (Form "block"): ZWEI Häuser desselben Typs, je eine Grundstückshälfte quer zu along_x, dazwischen eine
## Gasse von SPLIT_GAP. Vorher EIN Haus auf 53 x 53 m (2.809 m²), jetzt je 53 x 23,5–26,5 m. Das zweite bleibt
## niedriger (0,6–0,85), damit der Block aus der Luft zwei Baukörper zeigt und nicht einen mit Schlitz. Beide
## tragen denselben Typ: Lichtsignatur, Leuchtband und Zeichen machen den Block als EIN Kaufhaus erkennbar.
func _solitaer_paar(navigation: Node3D, center: Vector3, lot: float, height: float, along_x: bool, key: String,
		own: RandomNumberGenerator) -> void:
	var across := Vector3.BACK if along_x else Vector3.RIGHT
	var total := lot - SPLIT_GAP
	# 0,47–0,53 der gemeinsamen Breite: So bleiben BEIDE Hälften unter _cap_side (26,5 m) und die Gasse genau 3 m.
	var first := minf(_half_metres(total * own.randf_range(0.47, 0.53)), _cap_side(lot))
	var widths: Array[float] = [first, minf(total - first, _cap_side(lot))]
	var second_height := _storeys(height * own.randf_range(0.6, 0.85))
	for i in 2:
		var width: float = widths[i]
		var pos := center + across * ((-1.0 if i == 0 else 1.0) * (lot - width) / 2.0)
		var h := height if i == 0 else second_height
		var size := Vector3(lot, h, width) if along_x else Vector3(width, h, lot)
		var fronts := _street_first(center, pos, size, lot / 2.0)
		if i == 0:
			_house(navigation, pos, size, fronts, true, key)
		else:
			_house_own(own, navigation, pos, size, fronts, key)


## Hochhaus (Form "kern"): ein fast quadratischer Turm in einer Ecke, zwei niedrigere Flügel in L-Form um ihn herum
## (_core_and_wings). Vorher füllte der Turm das ganze Grundstück (53 x 53 m bei 30–46 m Höhe, 0,85 : 1); jetzt hat
## der Kern 32,5–37 m Kante bei derselben Höhe – ein Turm (1,2 : 1) statt eines Klotzes. Die Flügel (0,28–0,45 und
## 0,2–0,36 der Turmhöhe) sind die Stufen, gegen die er sich absetzt. Ecke along_x/eigener Würfel.
func _solitaer_kern(navigation: Node3D, center: Vector3, lot: float, height: float, along_x: bool, key: String,
		own: RandomNumberGenerator) -> void:
	var side := lot * lerpf(CORE_SHARE.x, CORE_SHARE.y, own.randf())
	var corner := Vector2(1.0 if along_x else -1.0, 1.0 if own.randf() < 0.5 else -1.0)
	var wings := Vector2(_storeys(height * own.randf_range(0.28, 0.45)), _storeys(height * own.randf_range(0.2, 0.36)))
	_core_and_wings(navigation, center, lot, Vector2(side, side), height, wings, corner, [], key, own, 1, false)


## Langer Riegel an einer Grundstücksseite, dahinter ein niedrigerer, kürzerer Flügel: die Masse
## des Wohnsilos. Ein reiner Klotz wäre aus der Vogelperspektive nur ein großes Quadrat.
## HALBER BLOCK: Der Riegel war 0,56–0,66 des Grundstücks tief (bis 53 x 35 m = 1.855 m²), und der Flügel stand
## 0,4 m dahinter – eine Fuge, in der die Türen beider Häuser auf die Wand des anderen zeigten. Jetzt RIEGEL_DEPTH
## (höchstens die Hälfte), eine Gasse von SPLIT_GAP und dafür ein längerer Flügel (RIEGEL_WING). Die Würfe bleiben,
## sie werden nur auf die neuen Spannen abgebildet (_remap).
func _solitaer_riegel(navigation: Node3D, center: Vector3, lot: float, height: float,
		along_x: bool, key: String) -> void:
	var rng := _ctx.rng
	var depth := minf(_half_metres(lot * _remap(rng.randf_range(0.56, 0.66), Vector2(0.56, 0.66), RIEGEL_DEPTH)),
		_cap_side(lot))
	var across := Vector3.BACK if along_x else Vector3.RIGHT
	var along := Vector3.RIGHT if along_x else Vector3.BACK
	var bar := Vector3(lot, height, depth) if along_x else Vector3(depth, height, lot)
	var bar_pos := center - across * ((lot - depth) / 2.0)
	_house(navigation, bar_pos, bar, _street_first(center, bar_pos, bar, lot / 2.0), true, key)
	var rest := lot - depth - SPLIT_GAP
	var wing_length := _half_metres(lot * _remap(rng.randf_range(0.42, 0.6), Vector2(0.42, 0.6), RIEGEL_WING))
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	if rest > 4.5:
		var wing_height := _storeys(height * 0.62)
		wing_length = minf(wing_length, _cap_side(rest))
		var wing := Vector3(wing_length, wing_height, rest) if along_x else Vector3(rest, wing_height, wing_length)
		var pos := center + across * (lot / 2.0 - rest / 2.0) + along * side * ((lot - wing_length) / 2.0)
		_house(navigation, pos, wing, _street_first(center, pos, wing, lot / 2.0), true, key)


## Riegel mit angesetztem Querbau (L) – die klassische Klinikfigur, und aus der Vogelperspektive die
## am leichtesten wiedererkennbare Form der ganzen Stadt.
## HALBER BLOCK, AN DER FUGE GETEILT: Der Riegel bleibt höchstens halb so tief wie das Grundstück (_cap_side), der
## Querbau steht hinter einer Gasse von SPLIT_GAP statt direkt am Riegel – vorher lagen dessen Türen zur Hofseite
## zum Teil hinter der Wand des Querbaus. Dafür wird der Querbau breiter (WINKEL_WING), die Figur bleibt ein L.
func _solitaer_winkel(navigation: Node3D, center: Vector3, lot: float, height: float,
		along_x: bool, key: String) -> void:
	var rng := _ctx.rng
	var bar_depth := minf(_half_metres(lot * rng.randf_range(0.42, 0.5)), _cap_side(lot))
	var across := Vector3.BACK if along_x else Vector3.RIGHT
	var along := Vector3.RIGHT if along_x else Vector3.BACK
	var bar := Vector3(lot, height, bar_depth) if along_x else Vector3(bar_depth, height, lot)
	var bar_pos := center - across * ((lot - bar_depth) / 2.0)
	_house(navigation, bar_pos, bar, _street_first(center, bar_pos, bar, lot / 2.0), true, key)
	var wing_width := _half_metres(lot * _remap(rng.randf_range(0.36, 0.46), Vector2(0.36, 0.46), WINKEL_WING))
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var wing_length := lot - bar_depth - SPLIT_GAP
	wing_width = minf(wing_width, _cap_side(wing_length))
	var wing_height := _storeys(height * 0.8)
	var wing := Vector3(wing_width, wing_height, wing_length) if along_x else Vector3(wing_length, wing_height, wing_width)
	var pos := center + across * ((bar_depth + SPLIT_GAP) / 2.0) + along * side * ((lot - wing_width) / 2.0)
	_house(navigation, pos, wing, _street_first(center, pos, wing, lot / 2.0), true, key)


## Massiger Würfel mit flachem Sockel: die Datenfestung. Vorher lag der Sockel (zwei Geschosse, begehbar) über das
## GANZE Grundstück und der Würfel ohne Tür darauf – gemessen die letzten 5 Häuser über 6 m ohne Aufzug. Jetzt steht
## der Würfel wie die Türme auf dem Boden (Kern, Sockelhöhe unten eingerechnet, mit Tür und Aufzug), und der Sockel
## wird zu den beiden Flügeln um ihn herum (_core_and_wings). Der Kantenwurf bleibt, abgebildet auf CORE_SHARE.
## Aus dem Stadt-RNG bauen wie vorher zwei Häuser (Würfel, Flügel A), der zweite Flügel kommt aus own.
func _solitaer_kubus(navigation: Node3D, center: Vector3, lot: float, height: float, along_x: bool, key: String,
		own: RandomNumberGenerator) -> void:
	var rng := _ctx.rng
	var plinth := 2.0 * Config.FLOOR_HEIGHT
	var side := lot * _remap(rng.randf_range(0.72, 0.86), Vector2(0.72, 0.86), CORE_SHARE)
	var corner := Vector2(1.0 if along_x else -1.0, 1.0 if own.randf() < 0.5 else -1.0)
	_core_and_wings(navigation, center, lot, Vector2(side, side), _storeys(plinth + height), Vector2(plinth, plinth),
		corner, [], key, own, 2, false)


## Wird dieser gewürfelte Solitär zum Cyber Lab? Klinik oder Solitär im Viertel der Ripperdocs (siehe LAB_TYPE). Nur
## aus Typ und Viertel – kein Würfelzug.
func _lab_swap(key: String) -> bool:
	if key == LAB_FROM:
		return true
	var small: Variant = _ctx.district.get("small_types", [])
	return small is Array and (small as Array).has(LAB_QUARTER)


## CYBER LAB als Solitär (Nutzer 2026-10-12: „Das Labor ist ein GROSSES Gebäude, nur ZWEI Etagen hoch“): EIN flacher,
## breiter Baukörper mit genau LAB_FLOORS Etagen. Die Türwand (_lab_front) zeigt zur Kamera und möglichst zur Stadtmitte,
## die Rückseite steht an der Straße hinter dem Block, davor liegt ein Vorplatz von 14–18 m mit zwei Pflanzkübeln. Die
## Kanten kommen aus dem eigenen Würfel des Blocks (own, wie die Flügel der Türme): 78–85 % der Grundstückskante entlang der
## Tür, 66–74 % in der Tiefe (BuildingTypes.BIG["cyberlab"] lot_front/lot_depth), auf halbe Meter gerundet.
## BEWUSSTE AUSNAHME von MAX_LOT_SHARE (0,53–0,63 des Grundstücks): Die Regel „höchstens ein halber Block“ galt den hohen
## Massen, die ganze Blöcke zustellten; das Labor ist zweigeschossig und lässt mit dem Vorplatz ein gutes Drittel frei. Eine
## Teilung in zwei Häuser ergäbe zwei Labore mit getrenntem Personal (cyber_labs.gd zählt je Gebäude).
## Alle vier Seiten sind Fronten (jede mit Tür, building_builder.MULTI_DOOR_FROM), die erste trägt die Haupttür mittig unter
## Vordach und Leuchtschrift (building_builder "cyberlab").
func _solitaer_lab(navigation: Node3D, center: Vector3, lot: float, along_x: bool, own: RandomNumberGenerator) -> void:
	var spec := BuildingTypes.spec(LAB_TYPE)
	var share_front: Vector2 = spec.get("lot_front", Vector2(0.8, 0.8))
	var share_depth: Vector2 = spec.get("lot_depth", Vector2(0.7, 0.7))
	var front := _half_metres(lot * own.randf_range(share_front.x, share_front.y))
	var depth := _half_metres(lot * own.randf_range(share_depth.x, share_depth.y))
	var normal := _lab_front(center, along_x)
	var tangent := normal.cross(Vector3.UP)
	# Rückseite an der Grundstückskante gegenüber der Tür, quer mittig – die Haupttür liegt damit auf der Blockachse
	var pos := center - normal * ((lot - depth) / 2.0)
	var size := MeshFactory.wall_box(front, float(LAB_FLOORS) * Config.FLOOR_HEIGHT, depth, normal)
	var fronts: Array = [normal]
	for side: Vector3 in TOWER_FRONTS:
		if side != normal:
			fronts.append(side)
	_house(navigation, pos, size, fronts, true, LAB_TYPE)
	# Vorplatz: zwei Kübel links und rechts des Wegs zur Haupttür (feste Farbe, kein Zug aus dem Stadt-RNG)
	if lot - depth >= LAB_PLANTER_OUT + PLANTER_BOX.x:
		var door := pos + normal * (depth / 2.0 + LAB_PLANTER_OUT)
		for s: float in [-1.0, 1.0]:
			_planter(navigation, door + tangent * (s * LAB_PLANTER_SIDE), BuildingTypes.LAB_TINT)


## Türwand des Labors: eine Kameraseite (+X oder +Z – die Schrift soll man lesen), und zwar die zur Stadtmitte, wenn es eine
## gibt (dort beginnt das Spiel: Startplatz 0,0). Liegt der Block rechts unten von der Mitte, entscheidet der Würfel along_x.
static func _lab_front(center: Vector3, along_x: bool) -> Vector3:
	var gx := roundi(center.x / Config.BLOCK_SPACING)
	var gz := roundi(center.z / Config.BLOCK_SPACING)
	if gx < 0 and gz < 0:
		return Vector3.RIGHT if absi(gx) > absi(gz) else Vector3.BACK
	if gx < 0:
		return Vector3.RIGHT
	if gz < 0:
		return Vector3.BACK
	return Vector3.BACK if along_x else Vector3.RIGHT


## KERN MIT FLÜGELN auf einem Bauplatz der Kante span um center: der Kern (core = Kanten x/z, höchstens
## MAX_FOOTPRINT) in der Ecke corner (Vorzeichen x/z), dazu zwei Flügel in L-Form, jeder hinter einer Gasse von
## SPLIT_GAP:
##   Flügel A – der ganze Streifen neben dem Kern (Tiefe quer zu x), über die volle Länge; bei free_corner endet er
##              PODIUM_STRIP vor der Ecke (-corner.x, -corner.y): Dort findet _projector_spot seinen Platz.
##   Flügel B – der Streifen vor dem Kern (Tiefe quer zu z), so breit wie der Kern.
## Die Gasse zwischen A und Kern/B läuft von Straße zu Straße, die zwischen Kern und B von der Straße in diese
## Gasse – jede Tür dort ist erreichbar. Gemessen auf 53 m: Kern 35 m, Flügel 15 m tief = 0,91 des Grundstücks.
##   heights:     x = Höhe von Flügel A, y = Höhe von Flügel B
##   fronts:      leer = Straßenseiten zuerst (_street_first); die Türme geben TOWER_FRONTS vor
##   city_houses: so viele der Häuser (Kern, A, B) bauen mit dem Stadt-RNG, der Rest mit own (_house_own) – der
##                Stadt-RNG sieht damit so viele Häuser wie vor der Teilung.
## Liefert die Grundrisse (Rect2 in x/z) für den Projektor.
func _core_and_wings(navigation: Node3D, center: Vector3, span: float, core: Vector2, core_height: float,
		heights: Vector2, corner: Vector2, fronts: Array, key: String, own: RandomNumberGenerator,
		city_houses: int, free_corner: bool) -> Array:
	var half := span / 2.0
	var cx := _half_metres(minf(core.x, span - SPLIT_GAP - WING_MIN))
	var cz := minf(_half_metres(minf(core.y, span - SPLIT_GAP - WING_MIN)), _cap_side(cx))
	var rx := span - cx - SPLIT_GAP      # Tiefe von Flügel A
	var rz := span - cz - SPLIT_GAP      # Tiefe von Flügel B
	var length_a := minf(span - (PODIUM_STRIP if free_corner else 0.0), _cap_side(rx))
	var parts: Array = [
		[center + Vector3(corner.x * (half - cx / 2.0), 0.0, corner.y * (half - cz / 2.0)), Vector3(cx, core_height, cz)],
		[center + Vector3(-corner.x * (half - rx / 2.0), 0.0, corner.y * (span - length_a) / 2.0), Vector3(rx, heights.x, length_a)],
		[center + Vector3(corner.x * (half - cx / 2.0), 0.0, -corner.y * (half - rz / 2.0)), Vector3(cx, heights.y, rz)]]
	var rects: Array = []
	for i in parts.size():
		var part: Array = parts[i]
		var pos: Vector3 = part[0]
		var size: Vector3 = part[1]
		if i > 0 and minf(size.x, size.z) < WING_MIN:
			continue
		var sides: Array = fronts if not fronts.is_empty() else _street_first(center, pos, size, half)
		if i < city_houses:
			_house(navigation, pos, size, sides, true, key)
		else:
			_house_own(own, navigation, pos, size, sides, key)
		rects.append(_rect_at(pos, Vector2(size.x / 2.0, size.z / 2.0)))
	return rects


## Höhe auf ganze Etagen runden (mindestens zwei, damit ein Fahrstuhl Sinn ergibt).
static func _storeys(height: float) -> float:
	return maxf(2.0, float(roundi(height / Config.FLOOR_HEIGHT))) * Config.FLOOR_HEIGHT


## Turmblock: ein Hochhaus mit zwei Flügeln oder zwei Hochhausscheiben, alle auf dem Boden, bis TOWER_EDGE an den
## Rand des Grundstücks (TOWER_SINGLE/TOWER_CORE, TOWER_PAIR): Gemessen deckten die Türme früher im Median 0,41 des
## Sockeldachs, danach mit EINEM Turm über fast das ganze Grundstück 0,82–0,87. Seit kein Haus mehr als einen
## halben Block bedeckt (MAX_LOT_SHARE), wird aus dem Einzelturm Kern plus Flügel (_core_and_wings). Der
## Holo-Projektor steht in der freien Ecke neben Flügel A bzw. neben der kürzeren Scheibe (_projector_spot).
func _build_towers(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	# DIE TÜRME STEHEN AUF DEM BODEN. Vorher saßen sie als Aufsatz (street_level = false) auf einem Sockel: ohne
	# Tür, nie registriert, also ohne Aufzug und ohne Etagen – gemessen 56 Häuser von 35 bis 61 m, die höchsten
	# der Stadt, waren nicht begehbar („es fehlen fahrstühle“). Seit die Türme den Sockel bis auf einen Rand
	# füllten, war er ohnehin nur noch eine Stufe. Der Sockel-Wurf bleibt, seine Höhe steckt jetzt unten im Turm.
	var podium_height := maxf(3.6, _h(rng.randf_range(4.0, 6.5)))
	var lifted := podium_height + 0.2
	var tower_base := center
	var tower_rects: Array = []      # Grundrisse der Türme (x/z) für Projektor und Anbauten auf dem Sockeldach
	var span := lot - 2.0 * TOWER_EDGE   # längste Turmkante: von Sockelrand zu Sockelrand minus TOWER_EDGE
	# WICHTIG: Die Reihenfolge und ANZAHL der Würfe bleibt unverändert – die ganze Stadt hängt an einem
	# RNG, ein zusätzlicher oder fehlender Zug verschiebt jedes danach gebaute Haus. Geändert wird nur,
	# WAS aus den Würfen gemacht wird (dieselbe Technik wie _add_roof mit keep_clear).
	if rng.randf() < 0.5:
		# EIN Turm – jetzt als KERN MIT FLÜGELN. Vorher stand hier ein Turm über fast den ganzen Sockel (47,5–51,5 m
		# Kante, bis 2.600 m²). Würfe wie vorher: Grundriss, Versatz (2), Höhe, Tiefe. Grundriss und Tiefe geben
		# die Kanten des Kerns (TOWER_CORE, höchstens ein halber Block), die Vorzeichen des Versatzes die Ecke, in
		# der er steht; gegenüber bleibt die freie Ecke für den Projektor. Die Höhen der Flügel (0,35–0,6 und
		# 0,25–0,45 des Kerns) kommen aus dem eigenen Würfel des Blocks, die Flügel selbst bauen mit ihm.
		var footprint := lot * rng.randf_range(TOWER_SINGLE.x, TOWER_SINGLE.y) * _ctx.width_scale()
		var offset := Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
		var height := rng.randf_range(18.0, 30.0)
		var depth := footprint * rng.randf_range(0.8, 1.2)
		var core := Vector2(clampf(footprint * TOWER_CORE, lot * CORE_SHARE.x, lot * CORE_SHARE.y),
			clampf(depth * TOWER_CORE, lot * CORE_SHARE.x, lot * CORE_SHARE.y))
		var corner := Vector2(1.0 if offset.x >= 0.0 else -1.0, 1.0 if offset.z >= 0.0 else -1.0)
		var core_height := _storeys(lifted + _h(_deep(height, minf(core.x, core.y), 17.6, TOWER_HEIGHT_BOOST)))
		if _forced_height() > 0.0:
			core_height = _forced_height()
		var own := _split_rng(center)
		var wings := Vector2(_storeys(maxf(lifted, core_height * own.randf_range(0.35, 0.6))),
			_storeys(maxf(lifted, core_height * own.randf_range(0.25, 0.45))))
		tower_rects = _core_and_wings(navigation, tower_base, span, core, core_height, wings, corner, TOWER_FRONTS,
			"", own, 1, true)
	else:
		# ZWEI Scheiben nebeneinander mit einer Fuge statt zweier Stangen auf der Diagonale (die standen mit
		# 26 m Grundriss und 11,7 m Versatz im Finanzviertel sogar ineinander – 4 Überschneidungen gemessen).
		# Der Diagonal-Wurf gibt jetzt die Richtung der Scheiben, der Grundriss-Wurf der ersten ihren Anteil an
		# der gemeinsamen Breite, der der zweiten, wie weit sie kürzer bleibt – dort liegt die freie Ecke.
		var along_x := rng.randf() < 0.5
		var across := Vector3.BACK if along_x else Vector3.RIGHT
		var along := Vector3.RIGHT if along_x else Vector3.BACK
		var total := span - TOWER_PAIR_GAP     # beide Scheiben zusammen, quer
		var first := 0.0
		for s: float in [-1.0, 1.0]:
			var roll := rng.randf_range(TOWER_PAIR.x, TOWER_PAIR.y)
			var height := rng.randf_range(14.0, 28.0)
			var width: float
			var length := span
			if s < 0.0:
				# höchstens ein halber Block: auf 51,8 m Länge 27,0 m Breite statt bis 28,3 m (1.466 m²)
				width = minf(_half_metres(clampf(total * roll * _ctx.width_scale(), total * TOWER_PAIR.x, total * TOWER_PAIR.y)),
					_cap_side(length))
				first = width
			else:
				width = total - first
				# 3,0–6,2 m kürzer als der Sockel: mindestens PODIUM_STRIP, damit der Projektor Platz hat
				var shortfall := lerpf(span * (1.0 - TOWER_PAIR_SHORT), PODIUM_STRIP, inverse_lerp(TOWER_PAIR.x, TOWER_PAIR.y, roll))
				length = minf(_half_metres(span - shortfall), _cap_side(width))
			# außen an den Sockelrand, die Fuge liegt dazwischen; die kürzere Scheibe rückt ans -along-Ende
			var at := tower_base + across * (s * (span - width) / 2.0) - along * ((span - length) / 2.0)
			var size := Vector3(length, 0.0, width) if along_x else Vector3(width, 0.0, length)
			size.y = _storeys(lifted + _h(_deep(height, width, 9.2, TOWER_HEIGHT_BOOST)))
			if _forced_height() > 0.0:
				size.y = _forced_height() * (1.0 if s < 0.0 else 0.8)   # zweite Scheibe etwas niedriger
				size.y = _storeys(size.y)
			_house(navigation, at, size, TOWER_FRONTS)
			tower_rects.append(_rect_at(at, Vector2(size.x / 2.0, size.z / 2.0)))

	# Holo-Projektor auf dem freien Sockelstreifen bzw. in der freien Ecke. Die Geometrie oben lässt IMMER eine
	# Stelle frei (PODIUM_STRIP, TOWER_PAIR_SHORT), damit der Projektor wie bisher gebaut wird, wenn sein Wurf
	# fällt – er zieht selbst aus dem Stadt-RNG, ausfallen darf er deshalb nicht.
	var blocked: Array = []          # vom Projektor belegte Fläche (x/z), bleibt frei von Anbauten
	if rng.randf() < 0.6:
		var at := _projector_spot(tower_rects, tower_base, lot)
		_buildings.ads.holo_projector(navigation, at, 2.6, 1.3)
		blocked.append(_rect_at(at, Vector2(2.0, 2.0)))


## Zwei oder drei Häuserzeilen, dazwischen Gassen – die Zeilen füllen das Grundstück.
## TIEFE: Mit ROW_DEPTH_MAX 12 standen auf 53 m vier Zeilen à 11,6 m mit drei Gassen (gemessen 0,75 des
## Grundstücks). Jetzt zwei Zeilen à 24 m mit 5 m Gasse dazwischen oder drei à 15,5 m mit 3,25-m-Gassen
## (gemessen 0,83–0,91, Median 0,88). Die Höhen bekommen den Zuschlag (_deep), sonst ist ein 24 m tiefes
## Reihenhaus mit 7 m Höhe eine liegende Kiste. Der Zeilenwurf bleibt (Zufallsfolge), sein Ergebnis wird wie
## bisher geklemmt. Straßentypen stehen vorn an der Straße bzw. Gasse, dahinter füllt ein Hinterhaus
## (_rear_house) die Parzelle bis zur anderen Längsseite.
func _build_rows(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var rows := rng.randi_range(2, 3)
	# Nach unten: Drei Zeilen ergaben früher nur 4,93 m Bautiefe – unter ROOF_MIN_DECK, also nie ein Dach.
	while rows > 2 and (lot - ALLEY_WIDTH * (rows - 1)) / float(rows) < Config.ROOF_MIN_DECK:
		rows -= 1
	# Nach oben: Erst wenn selbst ROW_DEPTH_MAX-tiefe Zeilen mehr als ROW_ALLEY_MAX Gasse übrig ließen, kommt
	# eine Zeile dazu (auf 53 m nie – zwei Zeilen à 24 m lassen genau 5 m).
	while rows < ROWS_MAX and (lot - ROW_DEPTH_MAX * float(rows)) / float(rows - 1) > ROW_ALLEY_MAX:
		rows += 1
	var rows_along_x := rng.randf() < 0.5          # Zeilen verlaufen entlang X (gestapelt in Z)
	var across := Vector3.BACK if rows_along_x else Vector3.RIGHT   # quer zu den Zeilen
	var along := Vector3.RIGHT if rows_along_x else Vector3.BACK    # entlang der Zeilen
	var row_depth := _half_metres(minf((lot - ALLEY_WIDTH * (rows - 1)) / float(rows), ROW_DEPTH_MAX))
	var alley := (lot - row_depth * float(rows)) / float(rows - 1)  # >= ALLEY_WIDTH, nimmt den Rest auf

	for r in rows:
		var row_offset := -lot / 2.0 + row_depth / 2.0 + r * (row_depth + alley)
		var parcels := _split(lot, PARCEL_MIN + 0.5, PARCEL_MAX + 1.0)
		var t := -lot / 2.0
		for i in parcels.size():
			var width: float = parcels[i]
			var pos := center + across * row_offset + along * (t + width / 2.0)
			var height := _h(_deep(rng.randf_range(7.0, 20.0), row_depth, 12.0, ROW_HEIGHT_BOOST))
			var size := Vector3(width, height, row_depth) if rows_along_x else Vector3(row_depth, height, width)
			# Endhäuser zeigen zusätzlich zur Querstraße
			var ends: Array = []
			if i == 0:
				ends.append(-along)
			if i == parcels.size() - 1:
				ends.append(along)
			var plan := _small_plan(pos, width, row_depth)
			if plan.is_empty():
				# Beide Längsseiten zeigen auf Straße oder Gasse
				var fronts: Array = [across, -across]
				fronts.append_array(ends)
				_house(navigation, pos, size, fronts)
			else:
				# Straßentyp wie beim Blockrand: Die Parzelle bleibt stehen, der kleinere Laden rückt quer
				# zur Zeile nach außen an die Straße und längs an einen Nachbarn; die Resttiefe dahinter
				# füllt das Hinterhaus mit Front zur anderen Längsseite.
				var small_depth := float(plan["depth"])
				var small_front := float(plan["front"])
				var small_height := float(plan["height"])
				size = Vector3(small_front, small_height, small_depth) if rows_along_x \
					else Vector3(small_depth, small_height, small_front)
				# Richtung quer zur Zeile: vom Blockmittelpunkt weg nach außen. Bei UNGERADER Zeilenzahl ist
				# row_offset der mittleren Zeile rechnerisch exakt 0, und signf(0.0) ist 0.0 – der Laden bliebe
				# mittig in der Tiefe stehen und hätte auf BEIDEN Seiten eine Fuge. Dann fest nach +across,
				# damit auch dort nur eine einzige Lücke entsteht. Kostet keinen Wurf.
				var outward: float = signf(row_offset) if absf(row_offset) > 0.01 else 1.0
				var street := across * outward
				# Der Laden vorn; sein Rücken stößt ans Hinterhaus – Fronten nur Straße und Zeilenende
				var shop_fronts: Array = [street]
				shop_fronts.append_array(ends)
				_house(navigation, pos + street * ((row_depth - small_depth) / 2.0) + along * float(plan["shift"]),
					size, shop_fronts, true, String(plan["key"]))
				if row_depth - small_depth >= REAR_DEPTH_MIN:
					var rear_fronts: Array = [-street]
					rear_fronts.append_array(ends)
					_rear_house(navigation, pos - street * (small_depth / 2.0), width, row_depth - small_depth, rear_fronts)
			t += width


## Zentraler Platz: Kioske in den Ecken, Pflanzkübel mit Bäumen, Mitte frei für die Agenten.
## with_sky = false (Blockvorgabe "sky_projector": false, nur JSON – free_roam.json; Nutzer 14.10.: „das Hologramm am
## Startpunkt nervt“): weder Himmelsprojektor noch der niedrige Ersatz-Projektor.
func _build_plaza(navigation: Node3D, center: Vector3, lot: float, with_sky := true) -> void:
	var corner := lot / 2.0 - 2.5
	# Kioske ringsum statt nur in den vier Ecken: Auf dem großen Grundstück lagen zwischen zwei
	# Eckkiosken 48 m nichts. Die Zahl wächst mit der Kantenlänge, der Abstand bleibt.
	var per_side := maxi(1, int(round(lot / 26.0)))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var pos := center + Vector3(sx * corner, 0.0, sz * corner)
			# Kiosk: Schaufenster zeigen zur Platzmitte
			_house(navigation, pos, Vector3(4.0, 3.4, 4.0), [Vector3(-sx, 0.0, 0.0), Vector3(0.0, 0.0, -sz)])
	for normal: Vector3 in SIDES:
		var tangent := normal.cross(Vector3.UP)
		for i in per_side:
			var t := (float(i) + 0.5) / float(per_side) * 2.0 * corner - corner
			if absf(t) < 3.0:
				continue  # Mitte der Seite bleibt als Zugang frei
			_house(navigation, center + normal * corner + tangent * t, Vector3(4.0, 3.4, 4.0), [-normal])

	# Die Kübel gehören in die LÜCKEN zwischen die Kioske – sie stehen auf demselben Ring. Mit dem alten
	# Faktor 0,55 landete je Platzseite ein Kübel mitten in einem Kiosk: Gemessen steckten 11 von 219 Bäumen
	# der Stadt in einem Gebäude, alle auf den Plätzen ("Bäume, die in Gebäuden stehen"). Die Kübel sitzen
	# jetzt auf den Segmentgrenzen (die Kioske auf den Segmentmitten), die äußeren vom Eckkiosk weggerückt.
	# Die ZAHL der Kübel bleibt gleich: Jeder zieht einen Neonton aus dem Stadt-RNG, einer mehr oder weniger
	# verschöbe jedes danach gebaute Haus.
	# Abstand zum Eckkiosk: Seine Schaufensterseiten zeigen zur Platzmitte, dort liegt seine TÜR – ein Kübel
	# 1,5 m davor stellte sie zu (gemessen: 4 der 8 Eckkioske waren von außen nicht mehr zu erreichen).
	# 5,5 m = halber Kiosk (2 m) + Türgriffweite (1,2 m) + halber Kübel (0,6 m) + Luft.
	var gap_limit := maxf(corner - 5.5, 0.0)
	for normal: Vector3 in SIDES:
		var tangent := normal.cross(Vector3.UP)
		for i in per_side + 1:
			var t := clampf(float(i) / float(per_side) * 2.0 * corner - corner, -gap_limit, gap_limit)
			_build_planter(navigation, center + normal * corner + tangent * t)

	# Flaches Spiegelbecken in der Platzmitte: Die Agenten starten mitten im Wasser
	_build_pool(navigation, center, minf(lot * 0.42, 22.0))

	# Startplatz: Statt des niedrigen Hologramms strahlt ein flacher Projektor das Global-Datanet-Auge hoch über den
	# Platz (advertising_builder.sky_projector; Wunsch 26.09.: "nimm das global datanet nicht die frau"). Der alte
	# Projektor zieht seine Würfe trotzdem – auch ohne Projektor (with_sky = false), sonst verschöbe sich das Stadt-RNG.
	var sky := with_sky and _buildings.ads.sky_projector(navigation, center, -1, "global_datanet")
	_buildings.ads.holo_projector(navigation, center, 8.0, 3.2, false, with_sky and not sky)


## Industrie: ein oder zwei flache Werkhallen, daneben ein Hof mit Tanks; auf den Dächern Schlote mit Warnlicht.
## HALBER BLOCK: Die einzelne Halle lief über die volle Länge (53 x 32,9 m = 1.741 m²). Sie wird jetzt längs in ZWEI
## Hallen geteilt, dazwischen eine Gasse von SPLIT_GAP zum Tankhof; die erste baut mit dem Stadt-RNG wie vorher die
## eine (Höhe, Haus, Schlote), die zweite mit dem eigenen Würfel des Blocks. Das Hallenpaar (0,46 je Halle,
## 53 x 24,4 m = 1.292 m²) lag schon darunter und bleibt, wie es war.
func _build_halls(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var split := rng.randf() < 0.55
	var along_x := rng.randf() < 0.5
	var hall_depth := lot * (0.46 if split else HALL_DEPTH_SINGLE)
	var offsets: Array[float] = [-(lot - hall_depth) / 2.0]
	if split:
		offsets.append((lot - hall_depth) / 2.0)
	var across := Vector3.BACK if along_x else Vector3.RIGHT
	var along := Vector3.RIGHT if along_x else Vector3.BACK
	var length := lot
	if lot * hall_depth > MAX_FOOTPRINT:
		length = _half_metres((lot - SPLIT_GAP) / 2.0)
	var own := _split_rng(center)
	for offset in offsets:
		var outward := across * signf(offset)
		var height := rng.randf_range(6.0, 9.5)
		if length >= lot:
			var size := Vector3(lot, height, hall_depth) if along_x else Vector3(hall_depth, height, lot)
			var hall := _house(navigation, center + across * offset, size, [outward, -outward])
			_hall_stacks(hall, rng, lot, hall_depth, height, along, across)
			continue
		# Zwei Hallen hintereinander: Fronten Straße und Hof wie vorher, dazu die Stirnseite an der Straße und
		# die an der Gasse (alle begehbar, building_builder.MULTI_DOOR_FROM).
		for s: float in [-1.0, 1.0]:
			var at := center + across * offset + along * (s * (lot - length) / 2.0)
			var piece_height := height if s < 0.0 else own.randf_range(6.0, 9.5)
			var size := Vector3(length, piece_height, hall_depth) if along_x else Vector3(hall_depth, piece_height, length)
			var fronts: Array = [outward, -outward, along * s, -along * s]
			if s < 0.0:
				_hall_stacks(_house(navigation, at, size, fronts), rng, length, hall_depth, piece_height, along, across)
			else:
				_hall_stacks(_house_own(own, navigation, at, size, fronts), own, length, hall_depth, piece_height, along, across)
	if not split:
		# Hof mit Tanks (massiv, mit Kollision; der Grundriss wird aus dem NavMesh gestanzt)
		var free := lot - hall_depth
		var yard := center + across * (hall_depth / 2.0)  # Mitte des freien Streifens neben der Halle
		var tank_color := mats.make(Color(0.32, 0.3, 0.27), 0.5, 0.6)
		for i in rng.randi_range(2, 3):
			var radius := rng.randf_range(1.6, minf(2.6, free / 2.0 - 1.2))
			var tank_height := rng.randf_range(3.5, 6.5)
			var tank := LandmarkKit.solid_cylinder(navigation, "Tank", yard + along * ((i - 1) * 6.4), radius, tank_height, tank_color)
			# Der Tank steht im offenen Hofstreifen NEBEN der Halle, also am Gehweg – von allen Tanks der Stadt der am
			# leichtesten zu treffende. Höhe je Tank verschieden (3,5–6,5 m), darum wandert sie als prop_height mit.
			LandmarkKit.tag_prop_centered(tank, "tank", tank_height)
			tank.add_child(MeshFactory.instance(MeshFactory.cylinder(radius + 0.05, 0.3), mats.emissive(_ctx.pick_neon(), 2.5),
				Vector3(0.0, tank_height / 2.0 - 0.5, 0.0), false))


## Schlote auf dem Hallendach: dunkler Zylinder, leuchtender Ring, blinkendes Warnlicht. Die Würfe in derselben
## Reihenfolge wie vorher in _build_halls (Zahl, dann je Schlot Höhe, Radius, längs, quer, Blinkphase); nur die
## Längsspanne folgt der Hallenlänge, damit auf einer geteilten Halle kein Schlot über der Gasse schwebt.
func _hall_stacks(hall: Node3D, rng: RandomNumberGenerator, length: float, hall_depth: float, height: float,
		along: Vector3, across: Vector3) -> void:
	var mats := _ctx.materials
	for i in rng.randi_range(1, 3):
		var stack_height := rng.randf_range(5.0, 11.0)
		var radius := rng.randf_range(0.55, 0.95)
		var pos := along * rng.randf_range(-length * 0.38, length * 0.38) + across * rng.randf_range(-hall_depth * 0.25, hall_depth * 0.25) \
			+ Vector3(0.0, height / 2.0 + stack_height / 2.0, 0.0)
		hall.add_child(MeshFactory.instance(MeshFactory.cylinder(radius, stack_height), mats.make(Color(0.13, 0.12, 0.13), 0.85, 0.3), pos))
		hall.add_child(MeshFactory.instance(MeshFactory.cylinder(radius + 0.06, 0.35), mats.emissive(Color(1.0, 0.25, 0.1), 3.0),
			pos + Vector3(0.0, stack_height / 2.0 - 0.6, 0.0), false))
		var beacon := MeshFactory.instance(MeshFactory.sphere(0.22, 0.44), mats.emissive(Color(1.0, 0.1, 0.1), 8.0),
			pos + Vector3(0.0, stack_height / 2.0 + 0.3, 0.0), false)
		hall.add_child(beacon)
		_ctx.lights.add_blink(beacon, null, rng.randf() * 2.0)


## Rasen für Grünanlagen und Dachgärten aus dem Rasen-Shader des Zentralparks (Park.lawn_material), je Maß EIN geteiltes
## Material (siehe _lawn_materials). Die Flächenmitte liest der Shader aus dem Mesh-Ursprung – der Rasen-Quader muss
## also mittig auf der Fläche sitzen. Kein Wurf aus dem Stadt-RNG.
func _lawn_material(mats, glow: float, layout: int, half_extent: float, patch_scale: float, stripe_pitch: float,
		cross_half: float, stripe_contrast: float) -> ShaderMaterial:
	var key := "%.2f|%d|%.2f|%.2f|%.2f|%.2f|%.2f" % [glow, layout, half_extent, patch_scale, stripe_pitch, cross_half, stripe_contrast]
	var cached: ShaderMaterial = _lawn_materials.get(key)
	if cached == null:
		cached = Park.lawn_material(mats, glow, layout, Vector2.ZERO, half_extent, 0.0, 1.0, patch_scale, stripe_pitch,
			cross_half, stripe_contrast, true)
		_lawn_materials[key] = cached
	return cached


## Kleine Grünanlage: Rasenfläche, Bäume in Kübeln am Rand, Hologramm in der Mitte. Bleibt begehbar.
func _build_green(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	# Rasen (ohne Kollision, liegt knapp über dem Gehweg) aus dem Rasen-Shader des Zentralparks: Mähstreifen, Flecken –
	# und das graue Wegekreuz mit Plattenraster samt braunem Trampelsaum zeichnet der Shader gleich mit (Layout 2).
	# Die zwei Wegboxen von früher entfallen dadurch; sie würfelten nicht, die Kübel-Würfe unten bleiben exakt.
	_flat_pad(center, lot, lot)   # Rasenplatte liegt eben (Terrasse am Hang)
	navigation.add_child(MeshFactory.instance(MeshFactory.box(Vector3(lot, 0.04, lot)),
		_lawn_material(mats, 0.55, 2, lot / 2.0, 3.0, 2.4, 1.1, 0.13), center + Vector3(0.0, 0.02, 0.0), false))
	# GRASBÜSCHEL (grass_sprites.gd): nicht auf dem Wegekreuz (halbe Breite 1,1 m + Trampelsaum), eigener Würfel
	GrassSprites.scatter(navigation, Vector2(center.x, center.z), Vector2(lot / 2.0 - 0.4, lot / 2.0 - 0.4), center.y + 0.04,
		func(x: float, z: float) -> bool: return absf(x - center.x) > 2.0 and absf(z - center.z) > 2.0, Vector2(center.x, center.z))
	# Lauftempo (ground_surface.gd): Rasen bremst, das gepflasterte Wegekreuz (halbe Breite 1,1 m) nicht
	GroundSurface.mark_rect(Vector2(center.x, center.z), Vector2(lot / 2.0, lot / 2.0), GroundSurface.GRASS,
		func(x: float, z: float) -> bool: return absf(x - center.x) > 1.2 and absf(z - center.z) > 1.2)
	# Bäume in mehreren Ringen statt nur an den vier Ecken – sonst ist eine 53-m-Grünanlage eine
	# leere Wiese mit vier Kübeln. Die Zahl der Ringe wächst mit dem Grundstück.
	var rings := maxi(1, int(round(lot / 22.0)))
	for r in rings:
		var ring := (lot / 2.0 - 2.2) * (float(rings - r) / float(rings))
		if ring < 3.0:
			continue
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_build_planter(navigation, center + Vector3(sx * ring, 0.0, sz * ring))
				if rng.randf() < 0.7:
					_build_planter(navigation, center + Vector3(sx * ring * 0.45, 0.0, sz * ring))
				if rng.randf() < 0.7:
					_build_planter(navigation, center + Vector3(sx * ring, 0.0, sz * ring * 0.45))
	# Einige Grünanlagen strahlen statt des kleinen Hologramms eine Himmelswerbung nach oben (sky_projector)
	var sky := _buildings.ads.wants_sky_projector(center) and _buildings.ads.sky_projector(navigation, center)
	_buildings.ads.holo_projector(navigation, center, 5.0, 2.2, false, not sky)


## Parkplatz: offener Stellplatz mit aufgemalten Buchten, Mastleuchten, niedriger Mauer und einer Einfahrt
## zur Straße. Die Wagen selbst stellt der Verkehr ab (traffic.spawn_parked_at), sobald er existiert – hier
## werden nur die Plätze eingesammelt. Auf diese Weise sind es ganz normale Autos: man kann einsteigen,
## sie beschießen und wegfahren.
func _build_parking(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var half := lot / 2.0
	# Belag: der echte Straßenasphalt (mats.ground, street_surface.gdshader) mit Korn, Pfützen und der Nässe aus dem
	# Wetter statt einer dunklen Platte. Die Platte liegt in der Blockmitte mindestens 6,5 m von jeder Straßenmitte
	# (halbe Straßenbreite 3,0 m), der Shader zeichnet dort also reinen Asphalt ohne Rinnstein und Markierungen.
	# Geteiltes Material – nichts daran setzen oder duplizieren.
	_flat_pad(center, lot, lot)   # Parkplatz eben – abgestellte Wagen neigen sich sonst an der Buchtkante
	navigation.add_child(MeshFactory.instance(MeshFactory.box(Vector3(lot, 0.04, lot)),
		mats.ground, center + Vector3(0.0, 0.02, 0.0), false))

	# Schrägparken wie im Vorbild: eine Fahrgasse in der Mitte, links und rechts Buchten unter 45°,
	# markiert mit kurzen weißen Strichen (keine durchgezogenen Linien).
	var along_x := rng.randf() < 0.5
	var lane_dir := Vector3.RIGHT if along_x else Vector3.BACK
	var side_dir := Vector3.BACK if along_x else Vector3.RIGHT
	var line_mat := mats.emissive(Color(0.78, 0.80, 0.82), 0.55)   # matt weiß, kein Leuchtschild

	const BAY := 3.0          # Abstand zweier Buchten entlang der Gasse
	const DEPTH := 5.0        # Länge einer Bucht
	const ANGLE := PI / 4.0   # 45 Grad
	var count := int((lot - 3.0) / BAY)
	var start := -((count - 1) * BAY) / 2.0
	# DOPPELBUCHTEN (scale_plan §4.3): Seit die SW-Wagen gleichmäßig größer sind (vehicle_builder.CAR_SCALE, Limousine
	# 2,66 m breit) passte keine Pkw-Art mehr in eine Bucht (3 m entlang der Gasse = 2,12 m quer). Je zwei Buchten (i
	# gerade + i + 1) werden eine: 6 m entlang = 4,24 m quer (traffic.BAY_MAX_WIDTH 3,6), Striche nur an ihren Außenkanten.
	# WÜRFELNEUTRAL: Schleife und Würfe bleiben genau wie vorher – jede alte Bucht würfelt weiter ihre Belegung (und ihre
	# Schieflage) und steht mit ihrer alten Lage "pos" in parking_spots (power_grid, Anteil car_share in main.gd). Der Wagen
	# der ERSTEN Hälfte steht auf der Mitte der Doppelbucht ("car_pos"); die zweite Hälfte und Buchten ohne Partner tragen
	# "skip": traffic.spawn_parked_at zieht für sie nur die Würfe des früheren Wagens. Die Stadt bleibt bitgleich.
	for side: float in [-1.0, 1.0]:
		var yaw_lane := atan2(-lane_dir.x, -lane_dir.z)
		var bay_yaw := yaw_lane + side * ANGLE      # Wagen stehen schräg zur Gasse
		for i in count:
			var along := start + i * BAY
			var reach := 3.4 + cos(ANGLE) * DEPTH / 2.0
			var pos := center + lane_dir * along + side_dir * (side * reach)
			if maxf(absf(pos.x - center.x), absf(pos.z - center.z)) > half - 1.6:
				continue
			var first := i % 2 == 0
			var mate := i + 1 if first else i - 1
			var mate_pos := center + lane_dir * (start + mate * BAY) + side_dir * (side * reach)
			var paired := mate >= 0 and mate < count \
				and maxf(absf(mate_pos.x - center.x), absf(mate_pos.z - center.z)) <= half - 1.6
			# Markierungsstriche an den Kanten, in Buchtrichtung gedreht und in kurze Striche zerlegt – die Kante zwischen
			# den beiden Hälften einer Doppelbucht bleibt frei
			for edge: float in [-1.0, 1.0]:
				if paired and (edge > 0.0) == first:
					continue
				var mark_center := pos + lane_dir * (edge * BAY / 2.0)
				for piece: float in [-1.0, 1.0]:
					var strich := MeshFactory.instance(MeshFactory.box(Vector3(0.14, 0.05, DEPTH * 0.38)), line_mat,
						mark_center + Vector3(0.0, 0.035, 0.0), false)
					strich.rotation.y = bay_yaw
					strich.position += Vector3(sin(bay_yaw), 0.0, cos(bay_yaw)) * (piece * DEPTH * 0.22)
					navigation.add_child(strich)
			# Etwa jede dritte (Doppel-)Bucht bleibt frei, damit der Platz benutzt aussieht – entschieden vom Wurf der ersten
			# Hälfte; die zweite würfelt wie früher und verwirft
			if rng.randf() < 0.68:
				var spot := {"pos": pos, "yaw": bay_yaw + rng.randf_range(-0.04, 0.04)}
				if paired and first:
					spot["car_pos"] = pos + lane_dir * (BAY / 2.0)
				else:
					spot["skip"] = true
				_ctx.parking_spots.append(spot)

	# Bordstein rundum (keine Mauer – im Vorbild ist der Platz offen), mit Einfahrt an der Gassenseite
	var curb_mat := mats.make(Color(0.30, 0.30, 0.34), 0.9, 0.0)
	for axis_x: bool in [true, false]:
		for side: float in [-1.0, 1.0]:
			if axis_x == along_x:
				# Einfahrt: an den Stirnseiten der Fahrgasse bleibt eine Lücke
				for part: float in [-1.0, 1.0]:
					var seg := (lot - 7.0) / 2.0
					var shift := part * (half - seg / 2.0)
					var size := Vector3(seg, 0.22, 0.4) if not axis_x else Vector3(0.4, 0.22, seg)
					var at := center + (Vector3(side * half, 0.11, shift) if axis_x else Vector3(shift, 0.11, side * half))
					navigation.add_child(MeshFactory.instance(MeshFactory.box(size), curb_mat, at, false))
			else:
				var size := Vector3(lot, 0.22, 0.4) if not axis_x else Vector3(0.4, 0.22, lot)
				var at := center + (Vector3(side * half, 0.11, 0.0) if axis_x else Vector3(0.0, 0.11, side * half))
				navigation.add_child(MeshFactory.instance(MeshFactory.box(size), curb_mat, at, false))

	# Zwei Mastleuchten diagonal gegenüber (nicht vier – der Platz soll dunkel und leer wirken).
	# Schaft und Leuchtkopf hängen jetzt an einem Träger-Node3D auf dem Fußpunkt (Muster
	# street_builder.build_street_light): Erst damit ist die Leuchte EIN beschießbares Objekt, dessen Kopf beim
	# Umknicken mitgeht – vorher waren es zwei namenlose Meshes direkt unter der Navigation. Kollision bekommt
	# sie keine: hatte sie nie, und jede neue Kollisionsform unter der Gehweg-Navigation landet im NavMesh.
	var pole_mat := mats.metal
	for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, 1.0)]:
		var foot := center + Vector3(corner.x * (half - 1.2), 0.0, corner.y * (half - 1.2))
		var mast := Node3D.new()
		mast.name = "ParkplatzLeuchte"
		mast.position = foot
		navigation.add_child(mast)
		LandmarkKit.tag_prop_standing(mast, "mast_lamp")
		mast.add_child(MeshFactory.instance(MeshFactory.tapered_cylinder(0.07, 0.09, 4.4), pole_mat,
			Vector3(0.0, 2.2, 0.0)))
		mast.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.7, 0.12, 0.45)),
			mats.emissive(Color(1.0, 0.85, 0.55), 2.0), Vector3(0.0, 4.35, 0.0), false))


## Wasserplatz: großes flaches Becken, das man durchqueren kann. Bäume in den Ecken, Lichtstelen am Rand (spiegeln sich),
## Trittsteine quer durchs Wasser und ein Hologramm in der Mitte.
func _build_water_plaza(navigation: Node3D, center: Vector3, lot: float) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	# Becken nicht über das ganze Grundstück: 49 m Wasser sind kein Platz mehr, sondern ein See.
	var pool := minf(lot - 4.0, 26.0)
	_build_pool(navigation, center, pool)
	var corner := lot / 2.0 - 1.4
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_build_planter(navigation, center + Vector3(sx * corner, 0.0, sz * corner))
	# Lichtstelen im Wasser: schlanke leuchtende Säulen, deren Licht sich im Becken spiegelt. Jede Stele ist ein
	# Träger-Node3D auf ihrem Fußpunkt, Leuchtmesh und (jede zweite) Omni-Licht hängen als Kinder daran: so ist sie
	# EIN Objekt, und ihr Licht geht mit ihr aus. WEITERHIN OHNE KOLLISION – die Stelen stehen mitten im begehbaren
	# Becken, und jede Kollisionsform unter der Gehweg-Navigation wird ins NavMesh gebacken
	# (city_navigation.gd:274-276, PARSED_GEOMETRY_STATIC_COLLIDERS): das würde die Wege durchs Wasser sperren.
	var stele_mesh := MeshFactory.box(Vector3(0.22, 2.6, 0.22))
	var ring := pool / 2.0 - 1.6
	for i in 8:
		var angle := TAU * i / 6.0 + rng.randf() * 0.3
		var color := _ctx.pick_neon()
		var pos := center + Vector3(cos(angle) * ring, 0.0, sin(angle) * ring)
		var stele := Node3D.new()
		stele.name = "Lichtstele"
		stele.position = pos
		navigation.add_child(stele)
		LandmarkKit.tag_prop_standing(stele, "stele")
		stele.add_child(MeshFactory.instance(stele_mesh, mats.emissive(color, 4.0), Vector3(0.0, 1.3, 0.0), false))
		if i % 2 == 0:
			stele.add_child(MeshFactory.omni_light(color, 2.2, 7.0, Vector3(0.0, 1.6, 0.0)))
	# Trittsteine (nur Optik, knapp über dem Wasserspiegel)
	var stone_mesh := MeshFactory.box(Vector3(1.1, 0.06, 1.1))
	var stone_mat := mats.make(Color(0.34, 0.34, 0.38), 0.85, 0.0)
	var diagonal := rng.randf() < 0.5
	for i in range(-5, 6):
		if absi(i) < 2:
			continue  # Mitte frei für das Hologramm
		var along := i * 1.5
		var pos := center + (Vector3(along, 0.0, along * (1.0 if diagonal else -1.0)) * 0.7)
		navigation.add_child(MeshFactory.instance(stone_mesh, stone_mat, pos + Vector3(0.0, Water.WATER_LEVEL + 0.03, 0.0), false))
	# Einige Wasserplätze strahlen statt des kleinen Hologramms eine Himmelswerbung nach oben (sky_projector)
	var sky := _buildings.ads.wants_sky_projector(center) and _buildings.ads.sky_projector(navigation, center)
	_buildings.ads.holo_projector(navigation, center, 6.0, 2.4, false, not sky)


## Flaches Becken (Kantenlänge side) mit dunklem Steinrand und leuchtender Innenkante. Nur Optik – begehbar.
func _build_pool(navigation: Node3D, center: Vector3, side: float) -> void:
	var mats := _ctx.materials
	_flat_pad(center, side + 1.0, side + 1.0)   # Wasser muss eben liegen
	Water.add_surface(navigation, center, Vector2(side, side))
	var rim_mat := mats.make(Color(0.13, 0.13, 0.16), 0.6, 0.2)
	var glow_mat := mats.emissive(_ctx.pick_neon(), 3.0)
	var half := side / 2.0
	for along_x: bool in [true, false]:
		var rim_size := Vector3(side + 0.6, 0.09, 0.3) if along_x else Vector3(0.3, 0.09, side + 0.6)
		var glow_size := Vector3(side, 0.03, 0.06) if along_x else Vector3(0.06, 0.03, side)
		for s: float in [-1.0, 1.0]:
			var offset := Vector3(0.0, 0.0, s * (half + 0.15)) if along_x else Vector3(s * (half + 0.15), 0.0, 0.0)
			var inner := Vector3(0.0, 0.0, s * (half - 0.05)) if along_x else Vector3(s * (half - 0.05), 0.0, 0.0)
			navigation.add_child(MeshFactory.instance(MeshFactory.box(rim_size), rim_mat, center + offset + Vector3(0.0, 0.045, 0.0), false))
			navigation.add_child(MeshFactory.instance(MeshFactory.box(glow_size), glow_mat, center + inner + Vector3(0.0, 0.085, 0.0), false))


# ==============================================================================
#  HOFPROGRAMM (Blockrand) UND SOCKELDACH (Türme)
# ==============================================================================

## Hofprogramm des Blockrands (siehe Kopf der Datei). normal zeigt von der Hofmitte zur Blockseite mit der
## Durchfahrt, passage_at ist deren Lage entlang dieser Seite, passage_width ihre Breite. Die Durchfahrt bleibt
## vom Hofrand bis zur Hofmitte frei (corridor), und rings an den Hofseiten der Häuser bleibt eine Gasse von
## HOF_GAP – über sie sind alle Hofeingänge und die Durchfahrt verbunden.
## ring_share: registrierte Grundfläche des Rings am Grundstück – unter HOF_RING_MIN wird es immer ein Sockel.
## DETERMINISMUS: Aus dem Stadt-RNG fällt hier KEIN Wurf. Die Hofbauten selbst (_house) würden in
## building_builder und in der Werbung Würfe ziehen wie jedes Haus – darum wird _ctx.rng für die Dauer des
## Programms gegen den Hof-Würfel getauscht (beide lesen _ctx.rng bei jedem Aufruf neu, nichts hält eine
## Kopie). Gemessen: mit dem Tausch stehen nach dem Hofprogramm dieselben 53 Blockränder, 29 Turm- und 53
## Zeilenblöcke auf denselben Zellen wie vorher; ohne ihn verschob sich ab dem ersten Blockrand jeder Block.
func _build_courtyard(navigation: Node3D, center: Vector3, middle: float, normal: Vector3,
		passage_at: float, passage_width: float, ring_share: float) -> void:
	var usable := middle / 2.0 - HOF_GAP        # halbe Kante der bebaubaren Hoffläche
	if usable < 6.0:
		return  # kein Hof, der den Namen verdient
	var hof := _yard_rng(center)
	var tangent := normal.cross(Vector3.UP)
	# Freizuhaltende Durchfahrt: vom Hofrand bis zur Hofmitte, mindestens eine Figur breit plus Luft
	var corridor := _rect_along(center + normal * (middle / 4.0) + tangent * passage_at, normal,
		middle / 4.0, maxf(passage_width, ALLEY_WIDTH + 1.0) / 2.0)
	var roll := hof.randf()
	if ring_share < HOF_RING_MIN:
		roll *= 0.55   # nur die beiden Sockelprogramme – sie allein tragen Fläche nach
	var city_rng := _ctx.rng
	_ctx.rng = hof   # siehe DETERMINISMUS oben; der Stadt-Würfel kommt unten unverändert zurück
	if roll < 0.28:
		_hof_sockelturm(navigation, center, usable, hof)
	elif roll < 0.55:
		_hof_dachgarten(navigation, center, usable, hof)
	elif roll < 0.70:
		_hof_markt(navigation, center, usable, normal, corridor, hof)
	elif roll < 0.85:
		_hof_werkhof(navigation, center, usable, normal, passage_at, corridor, hof)
	else:
		_hof_platz(navigation, center, usable, corridor, hof)
	_ctx.rng = city_rng


## (a) Innenturm oder Riegel auf einem niedrigen Sockel, der den Hof bis auf die Gasse füllt. Der Sockel ist
## begehbar (ab 20 m Kante macht building_builder jede seiner vier Fronten begehbar), der Aufbau hängt an ihm
## (link) und verschwindet mit, wenn ein Agent unten steht – dieselbe Mechanik wie beim Turmblock.
func _hof_sockelturm(navigation: Node3D, center: Vector3, usable: float, hof: RandomNumberGenerator) -> void:
	var inner := _half_metres(usable * 2.0)
	# Wie bei den Turmblöcken steht der Aufbau auf dem Hofboden, nicht auf einem Sockel: Nur so bekommt er Tür
	# und Aufzug. Der Sockel-Wurf bleibt (Folge des Hof-Würfels), seine Höhe steckt unten im Aufbau.
	var podium_height := _low_height(hof)
	var lifted := podium_height + 0.2
	var top := center
	if hof.randf() < 0.6:
		# Turm: 45–70 % der Sockelkante, höchstens TOWER_MAX – so groß wie ein Sockelturm der Turmblöcke
		var limit := minf(TOWER_MAX, inner - 2.0 * TOWER_EDGE)
		var foot := _half_metres(clampf(inner * hof.randf_range(0.45, 0.7), 8.0, limit))
		var depth := _half_metres(clampf(foot * hof.randf_range(0.8, 1.2), 8.0, limit))
		var height := _h(hof.randf_range(14.0, 26.0))
		var room := Vector3(maxf((inner - foot) / 2.0 - TOWER_EDGE, 0.0), 0.0,
			maxf((inner - depth) / 2.0 - TOWER_EDGE, 0.0))
		var offset := Vector3(clampf(hof.randf_range(-3.0, 3.0), -room.x, room.x), 0.0,
			clampf(hof.randf_range(-3.0, 3.0), -room.z, room.z))
		_house(navigation, top + offset, Vector3(foot, _storeys(lifted + height), depth), TOWER_FRONTS)
	else:
		# Riegel an eine Sockelkante gerückt; die freie Sockelhälfte wird Terrasse mit einer Kübelreihe
		var along_x := hof.randf() < 0.5
		var length := _half_metres(inner * hof.randf_range(0.6, 0.85))
		var width := _half_metres(clampf(inner * hof.randf_range(0.3, 0.42), ANNEX_MIN_SIDE, ANNEX_MAX_SIDE))
		var height := _storeys(lifted + _h(hof.randf_range(7.0, 13.0)))
		var across := Vector3.BACK if along_x else Vector3.RIGHT
		var along := Vector3.RIGHT if along_x else Vector3.BACK
		var side := 1.0 if hof.randf() < 0.5 else -1.0
		var shift := (inner - width) / 2.0 - TOWER_EDGE
		var size := Vector3(length, height, width) if along_x else Vector3(width, height, length)
		_house(navigation, top + across * side * shift, size, TOWER_FRONTS)
		var terrace := (shift - width / 2.0 - inner / 2.0) / 2.0   # Mitte des freien Streifens (Vorzeichen: -side)
		var spots: Array[Vector3] = []
		var reach := inner / 2.0 - 2.0
		var count := maxi(1, int(reach * 2.0 / 6.0))
		for i in count + 1:
			spots.append(top - across * side * absf(terrace) + along * (-reach + 2.0 * reach * float(i) / float(count)))
		_planter_field(navigation, spots, _yard_neon(hof))


## (c) Dachgarten: ein eingeschossiger Sockel füllt den Hof; oben Rasen, ein Leuchtwegekreuz, Pflanzkübel am
## Rand, zwei erleuchtete Pavillons und Bänke. Aus 50 m liest sich das als grünes Quadrat mit Lichtkreuz
## zwischen den Dächern des Rings. Nichts hier oben hat Kollision: Das Dach ist kein begehbares Deck
## (3,6 m < ROOF_MIN_HEIGHT), und je Kübel ein StaticBody3D wären nur Knoten – darum MultiMesh.
func _hof_dachgarten(navigation: Node3D, center: Vector3, usable: float, hof: RandomNumberGenerator) -> void:
	var mats := _ctx.materials
	var inner := _half_metres(usable * 2.0)
	var plinth_height := SMALL_HEIGHT_MIN   # ein Geschoss, begehbar registriert
	_house(navigation, center, Vector3(inner, plinth_height, inner), SIDES)
	var neon := _yard_neon(hof)
	var garden := Node3D.new()
	garden.name = "HofGarten"
	garden.position = center + Vector3(0.0, plinth_height + Rooftop.DECK_HEIGHT, 0.0)  # Oberkante der Dachplatte
	navigation.add_child(garden)
	# Rasen aus dem Rasen-Shader des Zentralparks (nur Rasen, Layout 0; engere Flecken und Mähbahnen für die kleine
	# Fläche), das Leuchtwegekreuz bleibt Geometrie. 1,2 statt 0,8–2,0 für die Wege: Sie sind
	# schmal (0,3 m) und sollen als Linie stehen, nicht als Lichtfläche.
	var lawn := inner - 1.0
	garden.add_child(MeshFactory.instance(MeshFactory.box(Vector3(lawn, 0.06, lawn)),
		_lawn_material(mats, 0.45, 0, lawn / 2.0, 2.2, 1.2, 0.0, 0.12), Vector3(0.0, 0.03, 0.0), false))
	# GRASBÜSCHEL auf dem Dachgarten, die schmalen Leuchtwege bleiben frei
	GrassSprites.scatter(garden, Vector2.ZERO, Vector2(lawn / 2.0 - 0.3, lawn / 2.0 - 0.3), 0.06,
		func(x: float, z: float) -> bool: return absf(x) > 0.5 and absf(z) > 0.5, Vector2(center.x, center.z))
	var path_mat := mats.emissive(neon, 1.2)
	garden.add_child(MeshFactory.instance(MeshFactory.box(Vector3(lawn, 0.05, 0.3)), path_mat, Vector3(0.0, 0.08, 0.0), false))
	garden.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.3, 0.05, lawn)), path_mat, Vector3(0.0, 0.08, 0.0), false))
	# Pflanzkübel als Ring am Dachrand (die Klimageräte des Sockels stehen innerhalb ±inner/3, der Ring außerhalb)
	var spots: Array[Vector3] = []
	var ring := inner / 2.0 - 1.8
	var per_side := maxi(2, int(ring * 2.0 / 6.0))
	for i in per_side + 1:
		var t := -ring + 2.0 * ring * float(i) / float(per_side)
		if absf(t) < 1.2:
			continue  # das Wegekreuz bleibt frei
		for s: float in [-1.0, 1.0]:
			spots.append(Vector3(s * ring, 0.0, t))
			if i != 0 and i != per_side:
				spots.append(Vector3(t, 0.0, s * ring))   # Ecken nicht doppelt
	_planter_field(garden, spots, neon)
	# Pavillons in zwei gegenüberliegenden Ecken: leuchtendes Dach auf vier Stützen – von oben ein erleuchtetes
	# Zelt. 1,0 ist Flächenbudget: mehr, und der Tonemapper macht das Dach weiß.
	var corner := inner / 2.0 - 5.5
	var diagonal := 1.0 if hof.randf() < 0.5 else -1.0
	var posts: Array[Transform3D] = []
	var roof_mat := mats.emissive(neon.lerp(Color(1.0, 0.9, 0.75), 0.5), 1.0)
	for s: float in [-1.0, 1.0]:
		if corner < PAVILION_ROOF.x / 2.0 + 0.5:
			break  # Sockel unter 17 m Kante: beide Dächer lägen übereinander (Lichthof-Höfe seit PERIMETER_DEPTH)
		var at := Vector3(s * corner, 0.0, s * diagonal * corner)
		garden.add_child(MeshFactory.instance(MeshFactory.box(PAVILION_ROOF), roof_mat,
			at + Vector3(0.0, PAVILION_HEIGHT + PAVILION_ROOF.y / 2.0, 0.0), false))
		for px: float in [-1.0, 1.0]:
			for pz: float in [-1.0, 1.0]:
				posts.append(Transform3D(Basis.IDENTITY, at + Vector3(px * 2.2, PAVILION_HEIGHT / 2.0, pz * 2.2)))
	_multi(garden, "HofPavillonStuetzen", MeshFactory.cylinder(0.1, PAVILION_HEIGHT), mats.metal, posts)
	# Bänke entlang der Wege
	var benches: Array[Transform3D] = []
	for i in range(1, 4):
		var d := ring * float(i) / 4.0
		for s: float in [-1.0, 1.0]:
			benches.append(Transform3D(Basis.IDENTITY, Vector3(s * d, BENCH.y / 2.0, 0.9)))
			benches.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.9, BENCH.y / 2.0, s * d)))
	_multi(garden, "HofBaenke", MeshFactory.box(BENCH), mats.make(Color(0.36, 0.3, 0.24), 0.8, 0.1), benches)


## (b) Überdachter Markt: Kioske im Raster (begehbar, sie zählen als Läden; ein Teil davon wird über
## _small_plan eine Nudelbar o. Ä. – der Würfel dort ist ebenfalls privat), über den Gassen zwischen den
## Kioskreihen Marktdächer auf Stützen mit Lichtleisten OBEN auf den Kanten (von der Kamera sieht man das
## Dach, nicht die Unterseite) und Lichterketten darunter. Die Reihen laufen parallel zur Durchfahrt, die
## Durchfahrt selbst bleibt bis zur Hofmitte frei – dort steht kein Kiosk.
func _hof_markt(navigation: Node3D, center: Vector3, usable: float, normal: Vector3, corridor: Rect2,
		hof: RandomNumberGenerator) -> void:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var neon := _yard_neon(hof)
	var half_kiosk := Vector2(KIOSK.x / 2.0 + 0.5, KIOSK.z / 2.0 + 0.5)
	# Raster: so viele Reihen quer (entlang tangent) und Stände längs (entlang normal), wie in den Hof passen
	var count := maxi(2, int((usable * 2.0 - KIOSK.x) / KIOSK_PITCH) + 1)
	var span := float(count - 1) * KIOSK_PITCH
	for r in count:
		var u := -span / 2.0 + float(r) * KIOSK_PITCH
		var facing := tangent * (-signf(u) if absf(u) > 0.01 else 1.0)   # Front zur Hofmitte
		for c in count:
			var at := center + tangent * u + normal * (-span / 2.0 + float(c) * KIOSK_PITCH)
			if _hits([corridor], at, half_kiosk):
				continue
			var size := KIOSK
			var key := ""
			var plan := _small_plan(at, KIOSK.x, KIOSK.z)
			if not plan.is_empty():
				key = String(plan["key"])
				size = MeshFactory.wall_box(float(plan["front"]), float(plan["height"]), float(plan["depth"]), facing)
			_house(navigation, at, size, [facing], true, key)
	# Marktdächer über den Gassen zwischen den Reihen, längs der Durchfahrt. Genau Gassenbreite (2,9 m bei
	# 3,0 m Gasse): Ein zweigeschossiger Laden aus _small_plan ragt sonst durch ein überstehendes Dach.
	var length := _metres(span + KIOSK.z + 1.0, 1.0)
	var canopy_mat := mats.make(Color(0.2, 0.22, 0.26), 0.85, 0.2)
	# 1,6 statt 2,6: Die Leisten laufen als durchgehende Bänder über den ganzen Hof – so viel Länge in einer
	# Farbe kippt nach AgX und Palette ins reine Weiß (gesehen im Bild: weiße Balken statt Neonlinien).
	var strip_mat := mats.emissive(neon, 1.6)
	var posts: Array[Transform3D] = []
	var lanterns: Array[Transform3D] = []
	for l in count - 1:
		var u := -span / 2.0 + (float(l) + 0.5) * KIOSK_PITCH
		var mid := center + tangent * u + Vector3(0.0, CANOPY_Y, 0.0)
		navigation.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, 0.15, CANOPY_WIDTH, tangent)),
			canopy_mat, mid))
		for s: float in [-1.0, 1.0]:
			navigation.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, 0.12, 0.2, tangent)), strip_mat,
				mid + tangent * s * (CANOPY_WIDTH / 2.0 - 0.15) + Vector3(0.0, 0.13, 0.0), false))
			for k in 3:
				posts.append(Transform3D(Basis.IDENTITY, center + tangent * (u + s * 1.2)
					+ normal * (float(k) - 1.0) * (length / 2.0 - 0.6) + Vector3(0.0, CANOPY_Y / 2.0, 0.0)))
		for k in int(length / 2.5):
			lanterns.append(Transform3D(Basis.IDENTITY, mid + normal * (-length / 2.0 + 1.25 + float(k) * 2.5) - Vector3(0.0, 0.55, 0.0)))
	_multi(navigation, "HofMarktStuetzen", MeshFactory.cylinder(0.12, CANOPY_Y), mats.metal, posts)
	_multi(navigation, "HofLichterkette", MeshFactory.box(Vector3(0.3, 0.3, 0.3)), mats.emissive(Color(1.0, 0.7, 0.35), 2.5), lanterns, false)


## (d) Werkhof: Tanks, Generatoren, gestapelte Container und Rohrbrücken – massiv, mit Kollision, und wie die
## Tanks der Hallen aus dem NavMesh gestanzt (LandmarkKit.solid_*). Die Durchfahrt bleibt frei; die Rohre
## laufen 4,5 m hoch darüber hinweg, ihre Stützen stehen auf der Hofseite ohne Durchfahrt.
func _hof_werkhof(navigation: Node3D, center: Vector3, usable: float, normal: Vector3, passage_at: float,
		corridor: Rect2, hof: RandomNumberGenerator) -> void:
	var mats := _ctx.materials
	var tangent := normal.cross(Vector3.UP)
	var neon := _yard_neon(hof)
	var tank_mat := mats.make(Color(0.32, 0.3, 0.27), 0.5, 0.6)
	var steel := mats.make(Color(0.18, 0.19, 0.22), 0.6, 0.6)
	var container_mats: Array = [mats.make(Color(0.45, 0.2, 0.12), 0.85, 0.1), mats.make(Color(0.12, 0.25, 0.45), 0.85, 0.1),
		mats.make(Color(0.15, 0.35, 0.2), 0.85, 0.1), mats.make(Color(0.4, 0.4, 0.42), 0.85, 0.1)]
	const PITCH := 6.5
	var count := maxi(2, int((usable * 2.0 - 4.0) / PITCH) + 1)
	var span := float(count - 1) * PITCH
	var beacon_done := false
	for r in count:
		for c in count:
			var at := center + tangent * (-span / 2.0 + float(r) * PITCH) + normal * (-span / 2.0 + float(c) * PITCH)
			if _hits([corridor], at, Vector2(3.0, 3.0)):
				continue
			var kind := hof.randf()
			if kind < 0.35:
				var radius := 2.0 if hof.randf() < 0.5 else 2.5
				var height := float(hof.randi_range(4, 6))
				var tank := LandmarkKit.solid_cylinder(navigation, "HofTank", at, radius, height, tank_mat)
				# 4–6 m hoch (Wurf oben), darum die Höhe ausdrücklich mitgeben statt der KINDS-Vorgabe zu vertrauen
				LandmarkKit.tag_prop_centered(tank, "tank", height)
				tank.add_child(MeshFactory.instance(MeshFactory.cylinder(radius + 0.05, 0.3), mats.emissive(neon, 2.5),
					Vector3(0.0, height / 2.0 - 0.5, 0.0), false))
				if not beacon_done:
					# Ein rotes Blinklicht je Werkhof – die Industriesignatur der Hallen, hier auf dem ersten Tank.
					# Ein Mesh, kein Light3D: der LightAnimator schaltet nur die Sichtbarkeit.
					var beacon := MeshFactory.instance(MeshFactory.sphere(0.22, 0.44), mats.emissive(Color(1.0, 0.1, 0.1), 8.0),
						Vector3(0.0, height / 2.0 + 0.3, 0.0), false)
					tank.add_child(beacon)
					_ctx.lights.add_blink(beacon, null, hof.randf() * 2.0)
					beacon_done = true
			elif kind < 0.6:
				# Generator: flacher Kasten, Lüftungsschlitz leuchtet bernsteinfarben, Auspuff obendrauf
				var along_x := hof.randf() < 0.5
				var size := Vector3(6.0, 2.5, 4.0) if along_x else Vector3(4.0, 2.5, 6.0)
				var face := Vector3.BACK if along_x else Vector3.RIGHT
				var generator := LandmarkKit.solid_box(navigation, "HofGenerator", at, size, steel)
				LandmarkKit.tag_prop_centered(generator, "generator", size.y)
				generator.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(4.0, 0.3, 0.1, face)),
					mats.emissive(Color(1.0, 0.55, 0.1), 2.0),
					face * (MeshFactory.facade_half_extent(size, face) + 0.05) + Vector3(0.0, 0.4, 0.0), false))
				generator.add_child(MeshFactory.instance(MeshFactory.cylinder(0.25, 2.0), mats.metal, Vector3(1.2, size.y / 2.0 + 1.0, -1.0)))
			else:
				# Containerstapel: zwei nebeneinander (gestanzt), darüber je nach Wurf einer oder zwei quer versetzt
				# (Kollision, aber kein Stanzen – über dem Boden gibt es nichts zu stanzen)
				var along_x := hof.randf() < 0.5
				var box := Vector3(6.0, 2.6, 2.5) if along_x else Vector3(2.5, 2.6, 6.0)
				var across := Vector3.BACK if along_x else Vector3.RIGHT
				var layers := hof.randi_range(1, 3)
				# Die beiden unteren Container werden gemerkt: der gestapelte obere sitzt quer versetzt AUF ihnen und
				# würde nach dem Zerstören seines Untersatzes in der Luft stehen – genau das Bild, das man als Fehler
				# liest. "stacked_on" nennt den näheren der beiden (Lage 1 liegt bei -0,7 über dem Container bei -1,4,
				# Lage 2 bei +0,7 über dem bei +1,4), damit der Zerstörungszweig ihn mitnehmen kann.
				var lower: Array[StaticBody3D] = []
				for s: float in [-1.0, 1.0]:
					var lower_box := LandmarkKit.solid_box(navigation, "HofContainer", at + across * s * 1.4, box,
						container_mats[hof.randi() % container_mats.size()])
					LandmarkKit.tag_prop_centered(lower_box, "container", box.y)
					lower.append(lower_box)
				for layer in range(1, layers):
					var stacked := LandmarkKit.solid_box(navigation, "HofContainer", at + across * (float(layer) - 1.5) * 1.4
						+ Vector3(0.0, float(layer) * box.y, 0.0), box, container_mats[hof.randi() % container_mats.size()], false)
					LandmarkKit.tag_prop_centered(stacked, "container", box.y)
					stacked.set_meta("stacked_on", lower[(layer - 1) % 2])
	# Rohrbrücken: zwei Rohre quer über den Hof, gestützt an den Enden, mit leuchtenden Manschetten. Das Rohr
	# längs der Durchfahrt liegt auf der Hofseite gegenüber der Durchfahrt, das Querrohr in der Hofhälfte weg
	# vom Hofmund – so steht keine Stütze im Weg.
	var away := -signf(passage_at) if absf(passage_at) > 0.01 else 1.0
	var length := _metres((usable - 1.0) * 2.0, 1.0)
	var pipe_mat := mats.make(Color(0.36, 0.33, 0.3), 0.55, 0.7)
	var posts: Array[Transform3D] = []
	var collars: Array[Transform3D] = []
	for pipe: Array in [[normal, tangent * (away * usable * 0.4)], [tangent, -normal * (usable * 0.45)]]:
		var axis: Vector3 = pipe[0]
		var offset: Vector3 = pipe[1]
		var lying := Basis(Vector3.BACK, PI / 2.0) if absf(axis.x) > 0.0 else Basis(Vector3.RIGHT, PI / 2.0)
		var mid := center + offset + Vector3(0.0, PIPE_Y, 0.0)
		var pipe_node := MeshFactory.instance(MeshFactory.cylinder(0.25, length), pipe_mat, mid)
		pipe_node.basis = lying
		navigation.add_child(pipe_node)
		for s: float in [-1.0, 1.0]:
			posts.append(Transform3D(Basis.IDENTITY, center + offset + axis * s * (length / 2.0 - 0.4) + Vector3(0.0, PIPE_Y / 2.0, 0.0)))
		for k in range(-2, 3):
			collars.append(Transform3D(lying, mid + axis * float(k) * (length / 5.0)))
	_multi(navigation, "HofRohrstuetzen", MeshFactory.cylinder(0.12, PIPE_Y), mats.metal, posts)
	_multi(navigation, "HofRohrmanschetten", MeshFactory.cylinder(0.32, 0.3), mats.emissive(neon, 2.6), collars, false)


## (e) Innenplatz: Holo-Säule in der Mitte, Lichtlinien zu den Ecken, Bänke und Pflanzkübel im Ring, Mastleuchten
## und Kioske in den Ecken (begehbar). Säule und Bänke sind massiv und gestanzt (LandmarkKit), die Kübel wie
## überall (_planter), die Kioske stanzen sich selbst. Die Säule ist der Holo-Projektor der Werbung ohne
## Stadt-RNG und ohne Licht: dieselben Hologramm-Materialien, dafür drei Leuchtringe am Schaft.
func _hof_platz(navigation: Node3D, center: Vector3, usable: float, corridor: Rect2, hof: RandomNumberGenerator) -> void:
	var mats := _ctx.materials
	var neon := _yard_neon(hof)
	var phase := hof.randf() * 10.0
	var column := LandmarkKit.solid_cylinder(navigation, "HofSaeule", center, 0.6, 5.0, mats.metal)
	LandmarkKit.tag_prop_centered(column, "holo_column", 5.0)
	var ring_mat := mats.emissive(neon, 3.0)
	for i in 3:
		column.add_child(MeshFactory.instance(MeshFactory.cylinder(0.7, 0.25), ring_mat, Vector3(0.0, -1.5 + float(i) * 1.5, 0.0), false))
	column.add_child(MeshFactory.instance(MeshFactory.torus(1.2, 1.5, 24, 8), mats.hologram(neon, 1.3, 0.7, PI / 2.0, phase),
		Vector3(0.0, 3.6, 0.0), false))
	column.add_child(MeshFactory.instance(MeshFactory.sphere(0.7, 1.4), mats.hologram(neon.lerp(Color.WHITE, 0.3), 1.6, -1.1, 0.0, phase),
		Vector3(0.0, 3.6, 0.0), false))
	# Leuchtscheibe am Fuß und vier Lichtlinien zu den Hofecken – das Sternmuster liest man von oben.
	# Die Scheibe hängt als KIND an der Säule (lokal -2,47 m = 0,03 m über dem Boden, Körpermitte liegt auf 2,5 m):
	# Wird die Säule zerstört, geht ihr Fußlicht mit aus statt als leuchtender Ring ohne Säule liegenzubleiben.
	# Das ist nur ein anderer Elternknoten, kein Würfelzug und keine Kollision – die Scheibe hatte nie eine.
	column.add_child(MeshFactory.instance(MeshFactory.cylinder(1.4, 0.04), mats.emissive(neon, 2.0),
		Vector3(0.0, -2.47, 0.0), false))
	var line_length := _metres(usable * 1.35 - 2.0, 1.0)
	var line_mesh := MeshFactory.box(Vector3(0.3, 0.04, line_length))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var direction := Vector3(sx, 0.0, sz).normalized()
			var line := MeshFactory.instance(line_mesh, mats.emissive(neon, 1.2),
				center + direction * (1.5 + line_length / 2.0) + Vector3(0.0, 0.03, 0.0), false)
			line.rotation.y = atan2(direction.x, direction.z)
			navigation.add_child(line)
	# Bänke im Ring (achsparallel, damit die Stanzfläche zur Bank passt) und Kübel auf den Diagonalen
	var bench_mat := mats.make(Color(0.36, 0.3, 0.24), 0.8, 0.1)
	for side: float in [-1.0, 1.0]:
		for shift: float in [-1.5, 1.5]:
			var at_x := center + Vector3(side * 4.5, 0.0, shift)
			if not _hits([corridor], at_x, Vector2(0.4, 1.0)):
				LandmarkKit.tag_prop_centered(
					LandmarkKit.solid_box(navigation, "HofBank", at_x, Vector3(BENCH.z, BENCH.y, BENCH.x), bench_mat),
					"bench", BENCH.y)
			var at_z := center + Vector3(shift, 0.0, side * 4.5)
			if not _hits([corridor], at_z, Vector2(1.0, 0.4)):
				LandmarkKit.tag_prop_centered(LandmarkKit.solid_box(navigation, "HofBank", at_z, BENCH, bench_mat),
					"bench", BENCH.y)
	var masts: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	# Ring der Kübel und Masten: 7,5 m, aber nie über die Baufläche hinaus – in einem Lichthof (usable 6–8,5 m seit
	# PERIMETER_DEPTH) stünde ein 2,4-m-Kübel sonst in der 3-m-Gasse vor den Hoftüren (gemessen: 0,3 m Rest).
	var ring := minf(7.5, usable - 1.3)
	# UND nie auf dem Kioskring: Die Ecken- und Seitenkioske unten stehen bei usable - KIOSK.x/2 - 0.5 auf
	# denselben Achsen und Diagonalen wie Kübel und Masten. Gemessen steckten sonst drei Kübel je Innenhof
	# in einem Kiosk – die letzten Bäume der Stadt, die in einem Gebäude standen.
	var kiosk_ring := usable - KIOSK.x / 2.0 - 0.5
	if kiosk_ring >= KIOSK.x + 1.0:
		ring = minf(ring, kiosk_ring - KIOSK.x / 2.0 - 1.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := center + Vector3(sx * ring, 0.0, sz * ring)
			if not _hits([corridor], at, Vector2(1.3, 1.3)):
				_planter(navigation, at, neon)
			var mast := center + Vector3(sx * ring, 0.0, 0.0) if sz < 0.0 else center + Vector3(0.0, 0.0, sx * ring)
			if not _hits([corridor], mast, Vector2(0.5, 0.5)):
				masts.append(Transform3D(Basis.IDENTITY, mast + Vector3(0.0, 2.2, 0.0)))
				heads.append(Transform3D(Basis.IDENTITY, mast + Vector3(0.0, 4.35, 0.0)))
	# Mastleuchten wie auf dem Parkplatz (gleiche Meshes und Materialien, also gleiche Draw Calls)
	_multi(navigation, "HofMasten", MeshFactory.tapered_cylinder(0.07, 0.09, 4.4), mats.metal, masts)
	_multi(navigation, "HofMastleuchten", MeshFactory.box(Vector3(0.7, 0.12, 0.45)), mats.emissive(Color(1.0, 0.85, 0.55), 2.0), heads, false)
	# Kioske in den Ecken und in den Seitenmitten, Schaufenster zur Platzmitte; etwa jeder vierte Platz bleibt leer
	var half_kiosk := Vector2(KIOSK.x / 2.0 + 0.5, KIOSK.z / 2.0 + 0.5)
	var corner := usable - KIOSK.x / 2.0 - 0.5
	# Eck- und Seitenkiosk liegen genau corner auseinander: unter Kioskkante plus 1 m Luft stünden sie ineinander
	# (gemessen an einem 18-m-Hof: 4 Überschneidungen aus 5 Kiosken). Dann bleibt der Platz ohne Kioske.
	if corner < KIOSK.x + 1.0:
		return
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := center + Vector3(sx * corner, 0.0, sz * corner)
			if hof.randf() < 0.25 or _hits([corridor], at, half_kiosk):
				continue
			_house(navigation, at, KIOSK, [Vector3(-sx, 0.0, 0.0), Vector3(0.0, 0.0, -sz)])
	for side_normal: Vector3 in SIDES:
		var at := center + side_normal * corner
		if hof.randf() < 0.25 or _hits([corridor], at, half_kiosk):
			continue
		_house(navigation, at, KIOSK, [-side_normal])


## Anbauten und Kübelreihen auf dem Sockeldach der Turmblöcke. Gemessen: Ein 30-m-Turm deckt 32 % eines
## 53-m-Sockels, zwei Türme zusammen 34 % – zwei Drittel des Sockeldachs waren leer. Ab PODIUM_FREE_MIN freiem
## Anteil kommen bis zu ANNEX_MAX niedrige Anbauten in die freien Streifen neben einem Turm bzw. in die freien
## Ecken zwischen zweien, dazu Pflanzkübel am Dachrand. Alles aus dem Hof-Würfel des Blocks, der für die
## Dauer auch den Stadt-RNG vertritt (kein Zug aus _ctx.rng, siehe _build_courtyard); die Anbauten hängen am
## Sockel (link) wie die Türme.
## OHNE AUFRUFER, absichtlich stehen gelassen: Seit die Türme auf dem BODEN stehen (Tür und Aufzug, siehe
## _build_towers), gibt es kein Sockeldach mehr, auf das hier etwas gestellt werden könnte – und selbst mit
## Sockel bliebe zu wenig frei: Kern und Flügel decken 0,84–0,87 des Grundstücks (gemessen über 37 Turmblöcke),
## also weniger als PODIUM_FREE_MIN. Bleibt als fertiger Baustein, falls je wieder Baukörper auf einem Dach
## stehen; er zieht dann wie gehabt nur aus dem Hof-Würfel. Wer aufräumt, nimmt _cut_away, PODIUM_FREE_MIN
## und ANNEX_MAX gleich mit.
##   towers:  Grundrisse der Türme (Rect2 in x/z), blocked: sonst belegte Flächen (Holo-Projektor)
func _podium_annexes(navigation: Node3D, podium: StaticBody3D, top: Vector3, lot: float, towers: Array,
		blocked: Array) -> void:
	var covered := 0.0
	for rect: Rect2 in towers:
		covered += rect.get_area()
	if 1.0 - covered / (lot * lot) < PODIUM_FREE_MIN:
		return
	var hof := _yard_rng(top)
	var city_rng := _ctx.rng
	_ctx.rng = hof
	var edge := lot / 2.0 - TOWER_EDGE
	var gap := 1.0
	var candidates: Array = []
	if towers.size() == 1:
		# Vier Streifen um den Turm: links und rechts über die volle Tiefe, davor und dahinter in Turmbreite
		var t: Rect2 = towers[0]
		var low := Vector2(top.x - edge, top.z - edge)
		var high := Vector2(top.x + edge, top.z + edge)
		candidates.append(Rect2(low.x, low.y, t.position.x - gap - low.x, 2.0 * edge))
		candidates.append(Rect2(t.end.x + gap, low.y, high.x - t.end.x - gap, 2.0 * edge))
		candidates.append(Rect2(t.position.x, low.y, t.size.x, t.position.y - gap - low.y))
		candidates.append(Rect2(t.position.x, t.end.y + gap, t.size.x, high.y - t.end.y - gap))
	else:
		# Zwei Türme auf der Diagonale: frei sind die beiden anderen Ecken, jeweils bis an den nächsten Turm
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner := Vector2(top.x + sx * edge, top.z + sz * edge)
				var x_in := top.x
				var z_in := top.z
				var in_corner := false
				for t: Rect2 in towers:
					var mid := t.get_center()
					var same_x := signf(mid.x - top.x) == sx
					var same_z := signf(mid.y - top.z) == sz
					if same_x and same_z:
						in_corner = true
					elif same_z:
						x_in = (t.end.x if sx > 0.0 else t.position.x) + sx * gap
					elif same_x:
						z_in = (t.end.y if sz > 0.0 else t.position.y) + sz * gap
				if not in_corner:
					candidates.append(Rect2(Vector2(minf(corner.x, x_in), minf(corner.y, z_in)),
						Vector2(absf(corner.x - x_in), absf(corner.y - z_in))))
	candidates.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.get_area() > b.get_area())
	var used: Array = []
	for candidate: Rect2 in candidates:
		if used.size() >= ANNEX_MAX:
			break
		if candidate.size.x < ANNEX_MIN_SIDE or candidate.size.y < ANNEX_MIN_SIDE:
			continue  # auch negative Breiten: ein Turm bis an den Sockelrand lässt dort keinen Streifen
		var rect := candidate
		for hole: Rect2 in blocked:
			rect = _cut_away(rect, hole)
		if rect.size.x < ANNEX_MIN_SIDE or rect.size.y < ANNEX_MIN_SIDE:
			continue
		var width := minf(_half_metres(clampf(rect.size.x * hof.randf_range(0.55, 0.9), ANNEX_MIN_SIDE, ANNEX_MAX_SIDE)), _half_metres(rect.size.x))
		var depth := minf(_half_metres(clampf(rect.size.y * hof.randf_range(0.55, 0.9), ANNEX_MIN_SIDE, ANNEX_MAX_SIDE)), _half_metres(rect.size.y))
		var at := Vector3(hof.randf_range(rect.position.x + width / 2.0, rect.end.x - width / 2.0), top.y,
			hof.randf_range(rect.position.y + depth / 2.0, rect.end.y - depth / 2.0))
		var height := _storeys(_h(hof.randf_range(4.0, 8.0)))
		var annex := _house(navigation, at, Vector3(width, height, depth), [Vector3.RIGHT, Vector3.BACK], false)
		_ctx.interiors.link(podium, annex)
		used.append(_rect_at(at, Vector2(width / 2.0, depth / 2.0)))
	# Pflanzkübel am Dachrand, wo weder Turm noch Anbau noch Projektor stehen (die Klimageräte des Sockels
	# liegen innerhalb ±lot/3, der Rand außerhalb)
	var keep_out: Array = []
	keep_out.append_array(towers)
	keep_out.append_array(blocked)
	keep_out.append_array(used)
	var spots: Array[Vector3] = []
	var rim := edge - 1.6
	var per_side := maxi(2, int(rim * 2.0 / 8.0))
	for i in per_side + 1:
		var t := -rim + 2.0 * rim * float(i) / float(per_side)
		for s: float in [-1.0, 1.0]:
			var along_x := top + Vector3(t, 0.0, s * rim)
			var along_z := top + Vector3(s * rim, 0.0, t)
			if not _hits(keep_out, along_x, Vector2(1.7, 1.7)):
				spots.append(along_x)
			if i != 0 and i != per_side and not _hits(keep_out, along_z, Vector2(1.7, 1.7)):
				spots.append(along_z)
	_planter_field(navigation, spots, _yard_neon(hof))
	_ctx.rng = city_rng


## Rechteck so beschneiden, dass es hole nicht mehr berührt – von den vier Möglichkeiten (links, rechts,
## davor, dahinter abschneiden) die mit der größten Restfläche. Leeres Rect2, wenn nichts bleibt.
static func _cut_away(rect: Rect2, hole: Rect2) -> Rect2:
	if not rect.intersects(hole):
		return rect
	var options: Array = [
		Rect2(hole.end.x, rect.position.y, rect.end.x - hole.end.x, rect.size.y),
		Rect2(rect.position.x, rect.position.y, hole.position.x - rect.position.x, rect.size.y),
		Rect2(rect.position.x, hole.end.y, rect.size.x, rect.end.y - hole.end.y),
		Rect2(rect.position.x, rect.position.y, rect.size.x, hole.position.y - rect.position.y)]
	var best := Rect2()
	for option: Rect2 in options:
		if option.size.x > 0.0 and option.size.y > 0.0 and option.get_area() > best.get_area():
			best = option
	return best


# ==============================================================================
#  HELFER
# ==============================================================================

## Bauhöhe mit dem Faktor des Viertels (mindestens ein begehbares Erdgeschoss).
func _h(height: float) -> float:
	return maxf(3.6, height * _ctx.height_scale())


## Höhenzuschlag für tiefe Baukörper – ändert nur das ERGEBNIS eines Höhenwurfs (Regel 1): Die Höhenspannen der
## Archetypen wurden für Tiefen um old_depth gewählt; auf der doppelten Tiefe ergäben sie Kisten. Der Zuschlag
## wächst linear mit der Tiefe und erreicht bei doppelter Tiefe den vollen Faktor boost (Türme: immer voll).
static func _deep(height: float, depth: float, old_depth: float, boost: float) -> float:
	return height * lerpf(1.0, boost, clampf(depth / old_depth - 1.0, 0.0, 1.0))


## Hinterhaus: füllt die Parzelle hinter einem Straßentyp (Breite width, Resttiefe depth) bis zum Hof bzw. zur
## Gasse; fronts[0] ist diese Rückseite, an den Zeilenenden kommt die Querstraße dazu. Ohne es bliebe hinter jeder
## Nudelbar in einem 20 m tiefen Ring ein 15 m tiefer Schacht, und die Fläche wäre wieder Luft.
## DETERMINISMUS: Ein zusätzliches Haus zöge in building_builder und in der Werbung aus dem Stadt-RNG und
## verschöbe jedes danach gebaute Haus. Darum baut es wie das Hofprogramm mit getauschtem Würfel: eigener RNG
## aus der Position (REAR_SEED_OFFSET), für die Dauer des Baus in _ctx.rng eingehängt; der Stadt-Würfel kommt
## danach unverändert zurück (beide Builder lesen _ctx.rng bei jedem Aufruf neu, siehe _build_courtyard).
## Liefert die Grundfläche (für ring_share des Blockrands).
func _rear_house(navigation: Node3D, pos: Vector3, width: float, depth: float, fronts: Array) -> float:
	var own := RandomNumberGenerator.new()
	own.seed = hash(Vector3i(roundi(pos.x * 10.0), REAR_SEED_OFFSET, roundi(pos.z * 10.0)))
	var normal: Vector3 = fronts[0]
	var size := MeshFactory.wall_box(width, _h(_deep(own.randf_range(6.0, 18.0), depth, 7.6, ROW_HEIGHT_BOOST)), depth, normal)
	var city_rng := _ctx.rng
	_ctx.rng = own
	_house(navigation, pos, size, fronts)
	_ctx.rng = city_rng
	return size.x * size.z


## Freie Stelle für den Holo-Projektor auf dem Sockeldach: erst die vier Ecken, dann die Seitenmitten, jeweils
## mit dem Strahlradius (1,3 m) Abstand zu jedem Turm. Die Turmgeometrie (PODIUM_STRIP, TOWER_PAIR_SHORT) lässt
## immer eine Ecke frei; findet sich trotzdem keine, kommt die erste Ecke – der Projektor darf nicht ausfallen,
## sein Wurf zieht aus dem Stadt-RNG.
static func _projector_spot(towers: Array, top: Vector3, lot: float) -> Vector3:
	var corner := lot / 2.0 - 1.6
	var spots: Array[Vector3] = []
	for sx: float in [1.0, -1.0]:
		for sz: float in [1.0, -1.0]:
			spots.append(top + Vector3(sx * corner, 0.05, sz * corner))
	for normal: Vector3 in SIDES:
		spots.append(top + normal * corner + Vector3(0.0, 0.05, 0.0))
	for at in spots:
		if not _hits(towers, at, Vector2(1.3, 1.3)):
			return at
	return spots[0]


## Steht auf dieser Parzelle ein Straßentyp? Liefert {"key", "front", "depth", "height", "shift"} oder ein
## leeres Dictionary. Gewürfelt wird aus der POSITION mit einem eigenen RNG – dieselbe Parzelle bekommt bei
## jedem Start denselben Laden, und die Zufallsfolge des Stadtaufbaus bleibt unberührt.
## front_max ist die Parzellenbreite, depth_max die Bautiefe der Zeile: Über beides tritt der Laden nie
## hinaus, die Parzelle selbst bleibt unangetastet.
func _small_plan(at: Vector3, front_max: float, depth_max: float) -> Dictionary:
	var pool: Array = _ctx.district.get("small_types", [])
	var share := float(_ctx.district.get("small_share", 0.0))
	if pool.is_empty() or share <= 0.0 or front_max < SMALL_FRONT_MIN or depth_max < SMALL_DEPTH_MIN:
		return {}
	var rng := RandomNumberGenerator.new()
	var seed_at := _seed_at(at)
	rng.seed = hash(Vector3i(roundi(seed_at.x * 10.0), SMALL_SEED_OFFSET, roundi(seed_at.z * 10.0)))
	if rng.randf() >= share:
		return {}
	# ENTSCHEIDUNG gegen BuildingTypes.pick_small(): OB hier ein Laden steht und WELCHER, fällt aus
	# EINEM Würfel. pick_small() machte einen zweiten, anders gesäten auf – zwei Folgen für dieselbe
	# Parzelle, und die Maße darunter (Front, Tiefe, Höhe, Versatz) kämen aus einer um einen Zug
	# versetzten Folge. Dazu hängt diese Datei bewusst nicht an der API von building_types: SMALL wird
	# über get_script_constant_map nachgeschlagen, damit die Stadt auch ohne die Tabelle noch baut.
	# pick_small() bleibt deshalb ungenutzt und darf dort ersatzlos entfallen.
	var key := String(pool[rng.randi() % pool.size()])
	var spec: Dictionary = _small_types.get(key, {})
	if spec.is_empty():
		return {}  # SMALL kennt den Typ nicht – dann bleibt es beim gewöhnlichen Haus
	# "footprint" ist die Spanne der Kantenlänge in Metern. Front und Tiefe werden getrennt daraus
	# gezogen: Die Nudelbar (3,5–5,5) soll schmal bleiben, die Spielhalle (8–12) breit.
	var span: Vector2 = spec.get("footprint", Vector2(5.0, 7.0))
	# Lieber gar kein Laden als ein gequetschter: Die Spielhalle will 8–12 m Front – "die längste
	# Front der kleinen Typen" –, auf einer 5-m-Parzelle wäre sie nur noch eine Kiste mit Leuchtband.
	# Passt schon die kleinste Wunschbreite nicht (eine halbe Rasterstufe Nachsicht), steht dort wieder
	# ein gewöhnliches Reihenhaus. Kostet keinen Wurf: Der Würfel ist privat, sein Rest verfällt.
	if span.x > front_max + 0.5:
		return {}
	var front := clampf(_snap(rng, span), SMALL_FRONT_MIN, front_max)
	var depth := clampf(_snap(rng, span), SMALL_DEPTH_MIN, depth_max)
	var floors: Vector2i = spec.get("floors", Vector2i(1, 2))
	# Höhe über die ETAGENZAHL statt in Metern, sonst verschenkt der Fahrstuhl das oberste Geschoss.
	# Kein height_scale des Viertels: Eine Nudelbar ist überall eine Nudelbar, sonst stünde im
	# Finanzviertel (Faktor 1,45) eine 5,2 m hohe Suppenküche.
	var height := maxf(SMALL_HEIGHT_MIN, float(rng.randi_range(floors.x, floors.y)) * Config.FLOOR_HEIGHT)
	# Der schmalere Laden wird an EINE Seite seiner Parzelle geschoben, nicht mittig gesetzt: So steht er
	# an einem Nachbarn an und die Lücke wird zu einer Gasse statt zu zwei Fugen.
	var shift := (front_max - front) / 2.0 * (1.0 if rng.randf() < 0.5 else -1.0)
	# VORGABE "small" des Blocks (Nutzer 2026-10-12: „bau das cyber lab auch in free roam ein“ – damals legte free_roam.json
	# so den kleinen Ripperdoc auf Block -1,-1 als Labor neben den Startplatz; seit das Labor ein großer Solitär ist, steht
	# in free_roam.json stattdessen {"archetype": "solitaer", "type": "cyberlab"} auf Block 1,-1): Der ERSTE Laden, den dieser
	# Block ohnehin baut, bekommt den vorgegebenen Typ.
	# Getauscht wird erst HIER, nach allen Würfen, und nur der Schlüssel – Front, Tiefe, Höhe und Versatz bleiben die des
	# gewürfelten Ladens, auch wenn sie außerhalb der "footprint"-Spanne des neuen Typs liegen. Grund: building_builder
	# zieht je nach GRÖSSE des Hauses mehr oder weniger Zahlen aus dem Stadt-RNG (siehe _build_perimeter); mit neuen
	# Maßen verschöbe sich alles, was danach in diesem Block würfelt. So bleibt der Block bis auf das Ladenschild derselbe,
	# und alle anderen Blöcke ohnehin (eigener Würfel je Block). Baut der Block keinen Laden, verfällt die Vorgabe still.
	var forced_small := String(_force.get("small", ""))
	if forced_small != "" and not _small_forced_done and _small_types.has(forced_small):
		key = forced_small
		_small_forced_done = true
	elif not _armoury_placed and key in ["arkade", "nudelbar"]:
		# Bestehende Parzelle nutzen. Keine zusätzlichen Stadtwürfe, keine Änderung an Pfandhaus oder Labor.
		var block := Vector2i(roundi(at.x / Config.BLOCK_SPACING), roundi(at.z / Config.BLOCK_SPACING))
		if maxi(absi(block.x), absi(block.y)) <= 1 or hash(block) % 4 == 0:
			key = "armoury"
	if key == "armoury":
		_armoury_placed = true
	return {"key": key, "front": front, "depth": depth, "height": height, "shift": shift}


## Würfelort einer Parzelle (siehe SEED_GRID): dieselbe Lage relativ zur Blockmitte, aber um den Blockmittelpunkt im alten
## 66-m-Raster. Bei 66 m Raster (Rückweg) ist das die Weltlage selbst.
static func _seed_at(at: Vector3) -> Vector3:
	var shift := SEED_GRID - Config.BLOCK_SPACING
	return Vector3(at.x + roundf(at.x / Config.BLOCK_SPACING) * shift, at.y,
		at.z + roundf(at.z / Config.BLOCK_SPACING) * shift)


## Maß aus der Spanne ziehen, auf halbe Meter gerastert. Die Fassadenbox eines Hauses ist ohnehin ein
## Einzelstück, aber gerasterte Maße geben dem Mesh-Cache wenigstens eine Chance auf Treffer.
static func _snap(rng: RandomNumberGenerator, span: Vector2) -> float:
	var steps := maxi(1, int((span.y - span.x) / SMALL_STEP) + 1)
	return span.x + float(rng.randi() % steps) * SMALL_STEP


func _house(navigation: Node3D, base: Vector3, size: Vector3, fronts: Array, street_level := true,
		type_key := "") -> StaticBody3D:
	_count += 1
	if not Terrain.active:
		return _buildings.build(navigation, "Building_%d" % _count, base, size, fronts, street_level, type_key)
	# GELÄNDE: Ein Haus am Boden legt eine ebene Fläche an – auf der Geländehöhe seiner EINGANGSSEITE (Mitte der
	# ersten Straßenfront), wie in einer echten Hangstadt: Die Tür liegt auf Straßenhöhe, die Rückseite gräbt sich
	# in den Hang oder steht auf. Vorher galt die Grundrissmitte – am 17°-Hang lag die Front dann bis 2,4 m über der
	# Straße, die 3-m-Rampe davor hatte bis 48° und die Navigation riss dort ab (gemessen 2026-09-27: 7,5 % der
	# freien Gehwegfläche steiler als 25°, das Gelände selbst nur 1,3 %).
	# Ein Aufsatz (Unterkante über dem Gehweg) hebt sich mit der Fläche, auf der er steht. Alles, was building_builder
	# für dieses Haus anlegt, ist damit schon richtig platziert – _settle_on_terrain fasst es nicht mehr an.
	var lifted := base
	if base.y <= Config.SIDEWALK_HEIGHT + 0.3:
		var anchor := base
		if street_level and not fronts.is_empty():
			var front: Vector3 = fronts[0]
			anchor += front * MeshFactory.facade_half_extent(size, front)
		lifted.y = Terrain.height_at(anchor.x, anchor.z) + base.y
		pads.append({"rect": Rect2(base.x - size.x / 2.0, base.z - size.z / 2.0, size.x, size.z), "base": lifted.y})
	else:
		lifted.y = base.y + _pad_surface(pads, base.x, base.z) - Config.SIDEWALK_HEIGHT
	var before := navigation.get_child_count()
	var body := _buildings.build(navigation, "Building_%d" % _count, lifted, size, fronts, street_level, type_key)
	for i in range(before, navigation.get_child_count()):
		navigation.get_child(i).set_meta("terrain_placed", true)
	return body


## Ebene Fläche ohne Haus (Becken, Rasen, Parkplatz) – nur mit Gelände
func _flat_pad(center: Vector3, size_x: float, size_z: float) -> void:
	if Terrain.active:
		pads.append({"rect": Rect2(center.x - size_x / 2.0, center.z - size_z / 2.0, size_x, size_z),
			"base": Terrain.height_at(center.x, center.z) + Config.SIDEWALK_HEIGHT})


## Oberkante des Gehwegs an (x, z) über den Pads list (Rechnung in terrain.gd, eine Stelle für Bau und Laufzeit)
static func _pad_surface(list: Array, x: float, z: float) -> float:
	return Terrain.pad_surface(list, x, z)


## Gehweg-Oberkante an (x, z) nach dem Stadtbau (Laternen, Straßenmöbel, Gehwegplatte, Mission)
func surface_at(x: float, z: float) -> float:
	var cell := Vector2i(roundi(x / Config.BLOCK_SPACING), roundi(z / Config.BLOCK_SPACING))
	return _pad_surface(block_pads.get(cell, []), x, z)


## Pads eines gebauten Blocks (die Gehwegplatte braucht ihre Kanten als Stützstellen)
func pads_of(cell: Vector2i) -> Array:
	return block_pads.get(cell, [])


## Nach dem Bau eines Blocks: alles, was kein Haus ist, um die Flächenhöhe an seiner Stelle heben
func _settle_on_terrain(navigation: Node3D, cell: Vector2i, first_child: int, first_spot: int) -> void:
	block_pads[cell] = pads.duplicate()
	Terrain.block_pads[cell] = block_pads[cell]   # für Terrain.ground_at zur Laufzeit
	for i in range(first_child, navigation.get_child_count()):
		var node := navigation.get_child(i)
		if node is Node3D and not node.has_meta("terrain_placed"):
			_lift(node as Node3D)
	for s in range(first_spot, _ctx.parking_spots.size()):
		var spot: Dictionary = _ctx.parking_spots[s]
		var p: Vector3 = spot["pos"]
		p.y += _pad_surface(pads, p.x, p.z) - Config.SIDEWALK_HEIGHT
		spot["pos"] = p
		if spot.has("car_pos"):   # Mitte einer Doppelbucht (_build_parking)
			var q: Vector3 = spot["car_pos"]
			q.y += _pad_surface(pads, q.x, q.z) - Config.SIDEWALK_HEIGHT
			spot["car_pos"] = q


## Einen Knoten heben. Gruppen (einfacher Node3D mit weit verteilten Kindern) werden Kind für Kind gehoben,
## MultiMesh-Felder Instanz für Instanz (samt ihren Kollisionsquadern).
func _lift(node: Node3D) -> void:
	if node is MultiMeshInstance3D:
		var field := node as MultiMeshInstance3D
		if field.multimesh == null:
			return
		var collisions: Array = field.get_meta("collisions", []) if field.has_meta("collisions") else []
		for i in field.multimesh.instance_count:
			var xform := field.multimesh.get_instance_transform(i)
			var world := field.global_transform * xform.origin
			var dy := _pad_surface(pads, world.x, world.z) - Config.SIDEWALK_HEIGHT
			xform.origin.y += dy
			field.multimesh.set_instance_transform(i, xform)
			if i < collisions.size() and collisions[i] is Node3D and is_instance_valid(collisions[i]):
				(collisions[i] as Node3D).position.y += dy
		return
	if node.get_class() == "Node3D" and _spread(node) > 3.0:
		for child in node.get_children():
			if child is Node3D:
				_lift(child as Node3D)
		return
	var p := node.global_position
	node.position.y += _pad_surface(pads, p.x, p.z) - Config.SIDEWALK_HEIGHT


## Wie weit liegen die Kinder eines Knotens waagerecht auseinander? (Gruppe oder ein zusammenhängendes Ding)
static func _spread(node: Node3D) -> float:
	var reach := 0.0
	for child in node.get_children():
		if child is Node3D:
			var p := (child as Node3D).position
			reach = maxf(reach, Vector2(p.x, p.z).length())
	return reach


## Haus mit getauschtem Würfel (wie _rear_house): building_builder und die Werbung ziehen für dieses Haus aus own
## statt aus dem Stadt-RNG. Geteilte Blöcke bauen ihre ZUSÄTZLICHEN Häuser so – der Stadt-RNG sieht dieselbe Zahl
## von Häusern wie vor der Teilung (beide Builder lesen _ctx.rng bei jedem Aufruf neu, siehe _build_courtyard).
func _house_own(own: RandomNumberGenerator, navigation: Node3D, base: Vector3, size: Vector3, fronts: Array,
		type_key := "") -> StaticBody3D:
	var city_rng := _ctx.rng
	_ctx.rng = own
	var body := _house(navigation, base, size, fronts, true, type_key)
	_ctx.rng = city_rng
	return body


## Eigener Würfel eines geteilten Blocks, gesät aus dem Blockmittelpunkt (SPLIT_SEED_OFFSET) – wie _yard_rng.
static func _split_rng(center: Vector3) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(center.x * 10.0), SPLIT_SEED_OFFSET, roundi(center.z * 10.0)))
	return rng


## Längste zweite Kante eines Hauses mit der Kante length, bei der es MAX_FOOTPRINT nicht überschreitet – auf halbe
## Meter ABgerundet, also nie darüber (53 m -> 26,5 m, 51,8 m -> 27,0 m, 37 m -> 37,5 m).
static func _cap_side(length: float) -> float:
	return _half_metres(MAX_FOOTPRINT / maxf(length, 1.0))


## Wurf aus der alten Spanne from linear auf die neue Spanne to abbilden: Der Zug bleibt, nur sein Ergebnis ändert sich.
static func _remap(value: float, from: Vector2, to: Vector2) -> float:
	return lerpf(to.x, to.y, inverse_lerp(from.x, from.y, value))


## Fronten eines Hauses auf einem Bauplatz der halben Kante half um center: erst die Seiten an der Straße, dann die
## an Gasse oder Hof, jeweils in der Reihenfolge von TOWER_FRONTS (Kameraseiten vorn). Die erste Front trägt die
## Haustür und ab 20 m Kante den Aufzug daneben – sie soll auf den Gehweg zeigen, nicht in die 3-m-Gasse.
static func _street_first(center: Vector3, pos: Vector3, size: Vector3, half: float) -> Array:
	var street: Array = []
	var inner: Array = []
	for normal: Vector3 in TOWER_FRONTS:
		if (pos - center).dot(normal) + MeshFactory.facade_half_extent(size, normal) >= half - 0.05:
			street.append(normal)
		else:
			inner.append(normal)
	street.append_array(inner)
	return street


## Pflanzkübel mit leuchtender Kante und stilisiertem Baum (mit Kollision).
func _build_planter(navigation: Node3D, base: Vector3) -> void:
	_planter(navigation, base, _ctx.pick_neon())


## Wie _build_planter, aber mit vorgegebener Neonfarbe: Das Hofprogramm darf nicht aus dem Stadt-RNG ziehen.
func _planter(navigation: Node3D, base: Vector3, neon: Color) -> void:
	var mats := _ctx.materials
	var planter := MeshFactory.static_box("Planter", PLANTER_BOX, base + Vector3(0.0, 0.35, 0.0), mats.roof, Config.LAYER_BUILDINGS)
	navigation.add_child(planter)
	planter.add_to_group("trees")
	# E4a (2026-11-23): Leuchtrahmen statt voller Leuchtplatte, darin dunkle Erde (siehe PLANTER_RIM_WIDTH)
	planter.add_child(MeshFactory.instance(_planter_frame_mesh(), mats.emissive(neon, PLANTER_RIM_ENERGY), Vector3(0.0, 0.33, 0.0), false))
	planter.add_child(MeshFactory.instance(_planter_soil_mesh(), _planter_soil(), Vector3(0.0, 0.33 + PLANTER_SOIL_LIFT, 0.0), false))
	planter.add_child(MeshFactory.instance(MeshFactory.cylinder(0.15, 2.2), mats.make(Color(0.22, 0.16, 0.12), 0.9, 0.0), Vector3(0.0, 1.4, 0.0)))
	# Die Krone schwingt im Wind (shaders/wind_sway.gdshader). Pivot -1,0 ist ihre Unterkante: unten am
	# Stamm bewegt sie sich nicht, oben am stärksten.
	planter.add_child(MeshFactory.instance(MeshFactory.sphere(1.3, 2.0),
		mats.foliage(Color(0.11, 0.36, 0.26), 0.09, -1.0), Vector3(0.0, 2.9, 0.0)))


## E4a (2026-11-23) LEUCHTRAHMEN DES KÜBELS: vier Leisten mit den Außenmaßen von PLANTER_RIM, Mitte im Ursprung, PLANTER_RIM_WIDTH
## breit. Oben, außen und innen je vier Flächen (24 Dreiecke – unter MeshLod.MIN_TRIS, bekommt keine Detailstufen), unten keine:
## Der Rahmen liegt auf dem Kübel. Längste Kante 2,45 m wie die alte Platte – level_of_detail gibt ihm dieselbe Sichtweite.
## Einmal je Stadtbau gebaut und geteilt (wie die Meshes aus MeshFactory: NICHT nachträglich verändern). Kein Würfel.
func _planter_frame_mesh() -> ArrayMesh:
	if _planter_frame != null:
		return _planter_frame
	var o := PLANTER_RIM.x / 2.0
	var i := o - PLANTER_RIM_WIDTH
	var h := PLANTER_RIM.y / 2.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Oberseite: Nord- und Südleiste über die volle Breite, West- und Ostleiste dazwischen – nichts liegt doppelt
	_frame_quad(st, Vector3(-o, h, -o), Vector3(o, h, -o), Vector3(o, h, -i), Vector3(-o, h, -i), Vector3.UP)
	_frame_quad(st, Vector3(-o, h, i), Vector3(o, h, i), Vector3(o, h, o), Vector3(-o, h, o), Vector3.UP)
	_frame_quad(st, Vector3(-o, h, -i), Vector3(-i, h, -i), Vector3(-i, h, i), Vector3(-o, h, i), Vector3.UP)
	_frame_quad(st, Vector3(i, h, -i), Vector3(o, h, -i), Vector3(o, h, i), Vector3(i, h, i), Vector3.UP)
	# Seiten: außen über die volle Kante (das 6-cm-Leuchtband, das man von der Seite sieht), innen zum Erdfeld hin
	for s: float in [-1.0, 1.0]:
		_frame_quad(st, Vector3(s * o, -h, -o), Vector3(s * o, -h, o), Vector3(s * o, h, o), Vector3(s * o, h, -o), Vector3(s, 0.0, 0.0))
		_frame_quad(st, Vector3(-o, -h, s * o), Vector3(o, -h, s * o), Vector3(o, h, s * o), Vector3(-o, h, s * o), Vector3(0.0, 0.0, s))
		_frame_quad(st, Vector3(s * i, -h, -i), Vector3(s * i, -h, i), Vector3(s * i, h, i), Vector3(s * i, h, -i), Vector3(-s, 0.0, 0.0))
		_frame_quad(st, Vector3(-i, -h, s * i), Vector3(i, -h, s * i), Vector3(i, h, s * i), Vector3(-i, h, s * i), Vector3(0.0, 0.0, -s))
	st.generate_tangents()   # Normale, Tangente, UV wie bei BoxMesh; neue Netzformen im Baum wärmt pipeline_warmup ohnehin vor
	_planter_frame = st.commit()
	return _planter_frame


## Viereck a-b-c-d (im Umlauf) als zwei Dreiecke mit der Außennormale normal.
static func _frame_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_frame_tri(st, a, b, c, normal)
	_frame_tri(st, a, c, d, normal)


## Ein Dreieck mit der Vorderseite nach normal. Godot zeichnet die Vorderseite im Uhrzeigersinn, die Rechte-Hand-Normale des
## abgelegten Dreiecks zeigt also nach INNEN (wie sentry_model._tri) – über das Kreuzprodukt geprüft, nicht von Hand sortiert.
## UV eben projiziert, nur für die Tangenten (das Leuchtmaterial hat keine Textur).
static func _frame_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var swap := b
		b = c
		c = swap
	for p: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.set_uv(Vector2(p.x, p.z) if absf(normal.y) > 0.5 else Vector2(p.x + p.z, p.y))
		st.add_vertex(p)


## E4a (2026-11-23) Erde im Kübel: liegende Fläche über dem Inneren des Rahmens, je Seite 1 cm unter die Leiste geschoben (keine
## Fuge). Aus dem Mesh-Cache (MeshFactory.plane), längste Kante 2,19 m – dieselbe Sichtweite wie der Rahmen.
static func _planter_soil_mesh() -> PlaneMesh:
	return MeshFactory.plane(Vector2.ONE * (PLANTER_RIM.x - 2.0 * PLANTER_RIM_WIDTH + 0.02))


## Dunkle, matte Erde (make(): geteilt, beim Stadtbau mit der Schmutztextur wie Stamm und Bänke).
func _planter_soil() -> StandardMaterial3D:
	return _ctx.materials.make(PLANTER_SOIL, 0.95, 0.0)


## Teilt eine Länge in zufällige Abschnitte zwischen min_width und max_width.
func _split(length: float, min_width: float, max_width: float) -> Array[float]:
	var parts: Array[float] = []
	var remaining := length
	while remaining > 0.01:
		if remaining <= max_width or remaining < 2.0 * min_width:
			parts.append(remaining)
			break
		var width := _ctx.rng.randf_range(min_width, minf(max_width, remaining - min_width))
		parts.append(width)
		remaining -= width
	return parts


## Eigener Würfel des Hofprogramms, gesät aus dem Blockmittelpunkt (HOF_SEED_OFFSET) – wie _small_plan.
static func _yard_rng(center: Vector3) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(center.x * 10.0), HOF_SEED_OFFSET, roundi(center.z * 10.0)))
	return rng


## Rechteck in der Grundrissebene (x/z): Mitte at, halbe Ausdehnung längs normal und quer dazu.
static func _rect_along(at: Vector3, normal: Vector3, half_n: float, half_t: float) -> Rect2:
	var half := Vector2(half_n, half_t) if absf(normal.x) > 0.0 else Vector2(half_t, half_n)
	return Rect2(Vector2(at.x, at.z) - half, half * 2.0)


## Rechteck um eine Grundfläche: Mitte at, halbe Kanten in x/z.
static func _rect_at(at: Vector3, half: Vector2) -> Rect2:
	return Rect2(Vector2(at.x, at.z) - half, half * 2.0)


## Stößt eine Grundfläche (Mitte at, halbe Kanten half) an eines der Rechtecke?
static func _hits(rects: Array, at: Vector3, half: Vector2) -> bool:
	var probe := _rect_at(at, half)
	for rect: Rect2 in rects:
		if rect.intersects(probe):
			return true
	return false


## Maß auf halbe Meter abrunden – gerasterte Maße geben dem Mesh-Cache eine Chance (siehe _snap).
static func _half_metres(value: float) -> float:
	return floorf(value * 2.0) / 2.0


## Maß auf ein Vielfaches von step abrunden (Dächer, Rohre, Linien: wenige Längen statt einer je Hof).
static func _metres(value: float, step: float) -> float:
	return maxf(step, floorf(value / step) * step)


## Neonfarbe des Viertels aus dem eigenen Würfel – _ctx.pick_neon() zöge aus dem Stadt-RNG.
func _yard_neon(rng: RandomNumberGenerator) -> Color:
	var palette: Array = _ctx.district.get("neon", Config.NEON_COLORS)
	return palette[rng.randi() % palette.size()]


## Niedriger Baukörper (Hofsockel): ein oder zwei Geschosse, mit dem Höhenfaktor des Viertels auf ganze Etagen
## gerundet. Mindestens SMALL_HEIGHT_MIN, damit building_builder das Erdgeschoss begehbar registriert.
func _low_height(rng: RandomNumberGenerator) -> float:
	var storeys := maxi(1, roundi(float(rng.randi_range(1, 2)) * _ctx.height_scale()))
	return maxf(SMALL_HEIGHT_MIN, float(storeys) * Config.FLOOR_HEIGHT)


## Mehrere gleiche Teile als EIN MultiMesh (ein Draw Call): Pflanzkübel, Stützen, Bänke, Manschetten.
static func _multi(parent: Node3D, node_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D], casts_shadow := true) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.material_override = material
	if not casts_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


## Pflanzkübel OHNE Kollision, gebündelt: Kübel, Leuchtrahmen, Erde, Stamm und Krone je EIN MultiMesh, egal wie viele.
## Für Flächen, die niemand betritt (Sockeldächer, Terrassen). Maße und Höhen genau wie in _planter, damit
## beide dieselben Meshes aus dem Cache teilen. Die Kronen schwingen auch so im Wind: wind_sway rechnet die
## Phase aus MODEL_MATRIX, und die enthält je Instanz deren Transform.
func _planter_field(parent: Node3D, spots: Array[Vector3], neon: Color) -> void:
	if spots.is_empty():
		return
	var mats := _ctx.materials
	var boxes: Array[Transform3D] = []
	var rims: Array[Transform3D] = []
	var soils: Array[Transform3D] = []
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for at in spots:
		boxes.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.35, 0.0)))
		rims.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.68, 0.0)))
		soils.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.68 + PLANTER_SOIL_LIFT, 0.0)))
		trunks.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 1.75, 0.0)))
		crowns.append(Transform3D(Basis.IDENTITY, at + Vector3(0.0, 3.25, 0.0)))
	_multi(parent, "HofKuebel", MeshFactory.box(PLANTER_BOX), mats.roof, boxes)
	# E4a (2026-11-23): Leuchtrahmen und Erde wie _planter; die Erde als eigenes MultiMesh (ein Material je MultiMesh)
	_multi(parent, "HofKuebelKante", _planter_frame_mesh(), mats.emissive(neon, PLANTER_RIM_ENERGY), rims, false)
	_multi(parent, "HofKuebelErde", _planter_soil_mesh(), _planter_soil(), soils, false)
	_multi(parent, "HofStamm", MeshFactory.cylinder(0.15, 2.2), mats.make(Color(0.22, 0.16, 0.12), 0.9, 0.0), trunks)
	_multi(parent, "HofKrone", MeshFactory.sphere(1.3, 2.0), mats.foliage(Color(0.11, 0.36, 0.26), 0.09, -1.0), crowns)
