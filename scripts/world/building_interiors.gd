extends Node
## building_interiors.gd – Begehbare Gebäude: Erdgeschosse, Etagen und Fahrstühle.
##   - registriert Gebäude mit Tür und legt ihre Erdgeschoss-Navigation an (Boden + Türdurchgang im gemeinsamen
##     Innenraum-Mesh von city_navigation.gd – das bleibt so, daran hängen der Weg durch die Tür und die
##     Fahndungstrupps, die Gebäude durchsuchen)
##   - blendet ein Gebäude aus, sobald ein Agent darin steht, und zeigt stattdessen die ETAGE, auf der er steht
##     (die anderen Etagen bleiben verborgen, sonst schaut man in einen Stapel Räume). Jede Etage wird erst beim
##     ersten Betreten gebaut: das Modell vom Baukasten interior_kit.gd (Räume, Trennwände, Einrichtung, Licht)
##     oder ein Ersatz-Innenraum (interior_floors.gd), dazu je Obergeschoss eine eigene kleine Navigationsregion
##     und die Kollision. Der Zufall jeder Etage hängt nur an Gebäudeposition und Etagennummer.
##   - Die Obergeschoss-Regionen liegen in einer EIGENEN Navigationskarte (floor_map), nicht in der Stadt-Karte:
##     Die Stadt-Karte hat rund 21.000 Polygone, und jede neue Region dort stößt einen asynchronen Neuaufbau an,
##     der gemessen 2,3–2,6 s braucht (und die Region erst in der übernächsten Iteration enthält). Die kleine
##     Etagen-Karte baut synchron in wenigen Frames. Eine Figur wird beim Aussteigen aus dem Aufzug auf die Karte
##     ihrer Etage umgeschaltet (nav_agent.set_navigation_map) und im 0,1-s-Check dort gehalten. Klickziele auf
##     Etagen liefert click_target(); squad.move_selected rastet zwar auf der Stadt-Karte ein, verliert dabei aber
##     nur die Höhe, die walker.move_to ohnehin durch die eigene ersetzt.
##   - HOCHHÄUSER: reicht die Höhe für mindestens ein Obergeschoss, bekommt das Haus einen Fahrstuhl an einer
##     Innenwand abseits der Tür (Kabinennische, Leuchtrahmen, Rufknopf, Stockwerksanzeige – auf jeder Etage an
##     derselben Stelle, von außen beim Blick ins Erdgeschoss zu sehen). Wählbar ist jede Etage (höchstens
##     Config.MAX_FLOORS = 24, der höchste Turm hat 22). Die Fahrt: Die Figur verschwindet in der Kabine (genau wie beim Einsteigen ins Auto,
##     vehicle_control._embark), Türzeit plus Fahrzeit je Etage, dann steht sie in der Kabine der Zieletage.
##     Bedienung von außen über lift_at() / ride() und das Signal floor_changed.
##   - DAS DACH: Ein Teil der Hochhäuser hat einen Aufzug bis aufs Dach (rooftop.gd entscheidet deterministisch
##     aus der Gebäudeposition, wer). Das Dach ist die Etage NUMMER floor_count – eine über der obersten
##     Etage, und als einzige nicht im Etagenraster: Sein Fußboden ist die Oberkante der Dachplatte
##     (Rooftop.DECK_HEIGHT über der Gebäudeoberkante, siehe _floor_world_y). Brüstung, Aufzugshaus und die
##     Navigation entstehen erst beim ersten Betreten. Wer oben steht, steht IM FREIEN: Das Gebäude wird
##     nicht aufgeschnitten (man sieht ja von oben darauf), und visible_inside verbirgt ihn nicht.
##     Flugwagen landen auf genau diesen Dächern (sky_cars.gd): roofs_near sucht sie, roof_landing_info baut das
##     Dach VOR der Prüfung, und arrive_on_level meldet ausgestiegene Agenten dort an wie nach einer Aufzugsfahrt.
##   - DÄCHER DER ZENTRALEN (Plan H2, 2026-10-06): Wahrzeichen bringen eine ROOF SPEC mit (landmark_kit.make_enterable):
##     feste Deckbox auf ihrer Terrasse bzw. ihrem Aufbau, Liftrahmen (bei Kaserne und Tempeltor ein KIOSK in der
##     eingeschossigen Halle, beim Syndikatsturm am Schaft), Sperrflächen, Posten, Landeplatz. Alles dazu läuft in
##     eigenen Zweigen (roof_spec nicht leer) – jedes gewöhnliche Haus rechnet genau wie vorher. Häuser, die erst zur
##     Laufzeit Zentrale werden, öffnet enable_roof (auch eingeschossige) und legt dort den Radarplatz fest.
##   - DRAHTGITTER: Wer ein Haus betritt, sah bisher nur noch die eine Etage – die Hülle war ganz
##     ausgeblendet, und die Etage schwebte ohne jeden Bezug im Bild. Stattdessen bleibt das GANZE Haus
##     als Strichzeichnung stehen: dieselben feinen Kantenlinien wie in der Röntgen-Ansicht
##     (_set_wireframe, shaders/xray_edges.gdshader). Man sieht damit, wie viel Turm über und unter einem
##     liegt, und die eingerichtete Etage ist das einzige Volle darin.
##   - KOLLISION je Gebäude wird aus der Liste der geöffneten Etagen komplett neu aufgebaut (_rebuild_collision):
##     massive Klötze zwischen den offenen Etagen, auf jeder offenen Etage Bodenplatte, vier geschlossene
##     Außenwände und die Trennwände des Baukastens. Das Erdgeschoss behält seine Türlücke.
##   - KELLER, TUNNEL UND BRÜCKEN (Plan 2026-10-19, final.md E1/E4): Keller sind die Ebenen 28/29 (levels.gd), erreichbar per
##     Aufzug. Ein Tunnel oder eine Brücke ist an einem Teilungspunkt halbiert, jede Hälfte ist ein ANNEX ihres Endhauses
##     (add_annex): Wer darauf steht, gilt als im Haus auf dieser Ebene – building_of/floor_of bleiben überall gültig. Die
##     Hälften werden in die Etagenregion des Besitzers gebacken, die Öffnung in der Außenwand (add_opening) bekommt
##     Navigation, Kollisionslücke und eine möbelfreie Spur. An der Teilung wechselt der Besitzer mit einem door_passed-Paar
##     wie an einer Tür (Schott), mit Hysterese; das Gegenhaus öffnet mit und wird vorab gebaut (prefetch_floor). Optik,
##     dauerhafte Kollision, der Link zwischen den Hälften und der Einsturz gehören passages.gd.
##   - TRAGPFEILER (Nutzer 2026-10-20): Jedes Haus mit Keller trägt in B1 bis zu vier Betonpfeiler, einen je Seite (Entry.pillars,
##     Platz und Bild in underground/pillar_kit.gd). Eine Explosion, die einen zerstört, lässt das Haus zu dessen Seite kippen –
##     Schaden und Einsturz rechnet destruction.gd über pillars_near/damage_pillar. Ein Einsturz rettet niemanden mehr nach draußen
##     (remove_building(body, false)): Wer drin ist, wird verschüttet (destruction._entomb, inside_info/reach_of).
##   - merkt sich, WEM ein Gebäude gehört: Läden und Wahrzeichen sind öffentlich, Wohnhäuser privat,
##     Zentralen gehören einer Fraktion. Wer privat eindringt, begeht ein Verbrechen (bystanders.gd).
##     Damit man das von außen sieht, hängt über jeder Tür eine kleine Leuchtplakette (rot/grün).

const Config = preload("res://scripts/config.gd")
## EBENEN (Keller intern 28/29, Höhen-Reihenfolge, Texte): scripts/world/levels.gd
const Levels = preload("res://scripts/world/levels.gd")
## KELLERHÜLLE (Liner) – statischer Baukasten des Untergrunds (RENDER)
const UndergroundKit = preload("res://scripts/world/underground/underground_kit.gd")
## TRAGPFEILER in B1 – Platz, Sperrflächen und Bild (siehe PFEILER weiter unten)
const PillarKit = preload("res://scripts/world/underground/pillar_kit.gd")
const Names = preload("res://scripts/data/names.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const InteriorFloors = preload("res://scripts/world/interior_floors.gd")
const InteriorKit = preload("res://scripts/world/interior_kit.gd")
const Districts = preload("res://scripts/data/districts.gd")
const InteriorDetail = preload("res://scripts/world/interior_detail.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")   # Mesh-Stufen der Etagen verteilt nachreichen (_lod_later)
## STROMNETZ (Nutzer 2026-10-13): Ein Haus ohne Strom zeigt auch drinnen kein Licht – siehe _power_floor und set_ownership.
const PowerGrid = preload("res://scripts/world/power_grid.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const NAV_Y := 0.25              # auf dem 0.25-m-Raster über dem Bürgersteig bzw. dem Fußboden einer Etage
const NAV_INSET := 0.5           # Abstand der Navigation von Wänden (Agenten-Radius)
## So weit bleibt die Navigation einer Etage von jedem SCHWEREN Möbel weg. Vorher kannte sie die Möbel gar nicht:
## Gemessen führten 76 % aller Wege durch eine Etage mitten durch ein Stück mit Kollision, und die Figur blieb daran
## hängen. Bewusst KNAPPER als der Figurenradius (0,4): Mit 0,5 schlossen Bankreihen und Regalgassen ganze Zonen
## ein (Klinik: Wartebank-Reihen direkt hinter der Tür, der Agent stand 18 s in der Tür). Wer eine Kante streift,
## schiebt das Stück beiseite (combat/props.gd, push_from) – genau so soll es aussehen.
const FURNITURE_NAV_MARGIN := 0.25
## So tief ins Haus hinein bleibt die Spur hinter einer Tür von Aussparungen frei (siehe _door_lanes).
const DOOR_LANE_DEPTH := 3.0
## Weg vom Durchgang zum Aufzug (_passage_way_lanes): halbe Breite der Winkelgänge, Startpunkt so weit hinter der Wand, und
## so viel Spiel, mit dem eine Verbindung einen Raum „berührt“ (die Raumrechtecke halten Wandabstand, die Verbindungen
## überbrücken ihn).
const WAY_LANE_HALF := 0.6
const WAY_LANE_INTO := 1.0
const WAY_TOUCH := 0.1
## So viel breiter als die sichtbare Tür ist die Lücke in der KOLLISIONSwand (je Seite die Hälfte). Gemessen: Von
## 32 Wegen durch Türen blieben 8 in der Laibung hängen – die Figur (Radius 0,4) rieb am Pfosten, sobald sie nicht
## mittig ankam. Die Pfosten sind unsichtbar, die Tür im Bild bleibt 2,0 m breit.
const COLLISION_DOOR_EXTRA := 0.8
## Halbe Breite des Türdurchgangs in der NAVIGATION. Sie folgt der Kollisionslücke, nicht der sichtbaren Tür: Mit
## 0,5 (lichte Türbreite minus Wandabstand) war der Durchgang 1,0 m breit, der geglättete Weg lief an seiner Kante,
## und die 0,8 m dicke Figur rieb am Pfosten – gemessen blieben so 4 von 16 Wegen in der Tür stecken.
const DOOR_CORRIDOR := (Config.DOOR_WIDTH + COLLISION_DOOR_EXTRA) / 2.0 - NAV_INSET
## Abstand der Erdgeschoss-Streifen auf der STADTKARTE von den Außenwänden, zusätzlich zu Wand und Agentenradius.
## WARUM: Godot verbindet zwei Regionen an freien Kanten, die höchstens EDGE_CONNECTION_MARGIN (1,0 m)
## auseinanderliegen. Recast backt den Gehweg auf einem 0,5-m-Raster; an manchen Häusern lag seine Kante direkt
## an der Fassade statt 0,5 m davor – dann waren es zur Streifenkante nur 0,8 m, und die Karte führte MITTEN DURCH
## DIE WAND. Die Figur lief dort gegen die Hauswand und blieb stehen (gemessen an zwei von 32 Läufen; der Weg
## hatte drei Punkte und schnitt die Fassade). Mit dem größeren Abstand bleibt selbst im schlechtesten Fall mehr
## als die Kanten-Toleranz übrig, und herein geht es nur noch durch die Türdurchgänge.
const STRIP_WALL_CLEAR := 0.7
## Restdeckung der Hülle eines betretenen Hauses. 0,8 ließ Glasfassaden, Fensterreihen und Dach-Holoschirme mit
## 20 % über dem Innenraum stehen – bei 20-m-Häusern war die Etage darunter kaum zu erkennen. Mit 0,92 bleibt
## nur noch ein Hauch der Fassade, der Umriss kommt von den Leuchtkanten der aufgeschnittenen Wände.
const GHOST_TRANSPARENCY := 0.92  # 0 = undurchsichtig, 1 = unsichtbar
const FADE_DURATION := 0.6       # Sekunden für das Ein-/Ausblenden
const XRAY_TRANSPARENCY := 0.85  # Transparenz aller Gebäude in der Röntgen-Ansicht
const CHECK_INTERVAL := 0.1
## Ab dieser Einblendung wird die Hülle eines betretenen Gebäudes zur Strichzeichnung (_set_wireframe).
## Genau der Wert, ab dem sie vorher ganz verschwand – der Wechsel fällt also auf denselben Augenblick.
const WIREFRAME_FROM := 0.999
const XRAY_EDGES := preload("res://shaders/xray_edges.gdshader")
const LightFlicker = preload("res://scripts/effects/light_flicker.gd")
const Spinner = preload("res://scripts/effects/spinner.gd")
const XRAY_RADIUS := 150.0        # Röntgen-Zustand nur für Blöcke so nah an der Kamera (weiter sieht man nie)
const XRAY_CELLS_PER_FRAME := 3   # so viele Blöcke werden je Frame umgeschaltet
## Türplakette: ein einziger Quader für die ganze Stadt, nur gedreht statt in vier Seitenvarianten gebaut –
## sonst lägen zwei Mesh-Größen im Cache und der Renderer bräuchte doppelt so viele Draw Calls.
const SIGN_SIZE := Vector3(0.5, 0.12, 0.06)
## Höhe über der Unterkante: über dem Türsturz (2,6 m) UND über der Markise eines Eingangs (2,85 m),
## sonst verdeckt das Vordach die Plakette genau aus der Spielkamera.
const SIGN_HEIGHT := 3.12
## TÜRRAHMEN (Nutzer 2026-10-08: „warum werden keine Türen eingezeichnet?“): Bei Schaufensterfronten läuft das Glas über die
## ganze Breite, und die einzige Marke der begehbaren Tür war das 0,5 m kleine Lämpchen darüber – aus der Spielkamera war
## nirgends eine Tür zu sehen. Jede begehbare Tür bekommt jetzt einen Leuchtrahmen in der Farbe der Plakette (grün: öffentlich,
## rot: Privatbesitz). Rahmen und Lampe sind EIN Mesh je Gebäude-Instanz (_door_mesh): keine zusätzliche Instanz je Tür.
const DOOR_FRAME_POST := 0.16     # Stärke der Pfosten und des Sturzes (bei Zoom 45 gut 1,5 Pixel)
const DOOR_FRAME_HEIGHT := 2.6    # Lichte Höhe – wie der Sturz der Eingänge (building_builder._add_entrance)
const DOOR_FRAME_DEPTH := 0.14    # so weit steht der Rahmen vor der Fassade (vor Schaufensterglas und Türplatte des Eingangs)
const DOOR_STRIP_WIDTH := 0.035   # Leuchtstreifen in der Zugangsfarbe innen am Rahmen (der Rest der Tür ist dunkles Metall und Glas)
const DOOR_PLATE_SHADER := preload("res://shaders/door_plate.gdshader")
const DOOR_LEAF_DEPTH := 0.03     # Dicke der Türfläche; ihre Vorderkante liegt bei 0,115 m, 5 mm vor der Türplatte (0,11 m)

## --- Etagen und Fahrstuhl ---------------------------------------------------------------------------
## Etagenhöhe, wählbare Etagen, Reichweite des Aufzugs, Fahr- und Türzeit sind Stellschrauben in config.gd
## (FLOOR_HEIGHT, MAX_FLOORS, LIFT_REACH, LIFT_TIME_PER_FLOOR, LIFT_DOOR_TIME) – hier steht nur, was niemand nachjustiert.
const FLOOR_SLAB := 0.2           # Bodenplatte einer offenen Etage (Kollision); ihre Oberkante ist der Fußboden
const RIDE_EXIT_LIFT := 0.05      # Figur beim Aussteigen minimal über den Boden setzen (wie vehicle_control.EXIT_LIFT)
## Aufzugswand: zuerst die Wände, deren Innenseite zur Kamera zeigt (die Kamera steht bei +X/+Z und sieht damit in
## Nischen an der -X- und -Z-Wand hinein), dann die übrigen. Die Türwand scheidet aus.
const LIFT_SIDE_ORDER := [Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK]
## Ab dieser Kantenlänge steht der Aufzug NEBEN der Tür statt an einer anderen Wand. Gemessen an allen 62
## blockgroßen Häusern: Der Schacht stand ausnahmslos auf der Wand GEGENÜBER dem Eingang, 52 bis 65 m weit
## weg am anderen Ende einer leeren Halle – für den Spieler nicht auffindbar („große Häuser haben keine
## Aufzüge mehr“). In einem 7-m-Haus ist die Gegenwand drei Schritte entfernt, da bleibt die alte Regel.
const LIFT_BESIDE_DOOR_FROM := 20.0
const LIFT_DOOR_GAP := 1.2        # Luft zwischen Türrahmen und Schacht
## Trennwände im ERDGESCHOSS: Die Erdgeschoss-Navigation (drei Streifen über den ganzen Grundriss, für alle
## 1.000 Häuser vor dem Start gebacken) kennt keine Trennwände – mit Kollision liefe ein Agent gegen die Wand und
## käme nie an, ohne Kollision liefe er sichtbar durch die Wand. Deshalb baut der Baukasten das Erdgeschoss als
## offenen Raum (Lobby, Laden, Bar) nur mit Einrichtung. Die Obergeschosse haben eine eigene Navigation, die die
## Trennwände kennt; dort gibt es Trennwände samt Kollision immer. true = auch unten Trennwände (ohne Kollision).
const GROUND_FLOOR_PARTITIONS := false
## So hoch über der Gebäudeoberkante gilt man noch als "auf dem Dach" (_level_at) – Kopfhöhe, damit auch ein
## Sprung oder ein Treffer, der die Figur kurz anhebt, sie nicht aus dem Gebäude fallen lässt.
const ROOF_CLEARANCE := 2.5
## HQ-RADAR AUF DEM DACH (hq_radar.gd): halbe Kantenlänge seiner Grundfläche für die Dachnavigation (= RADIUS des
## Radars), der Abstand des Hack-Standplatzes vor dem Mast (= HACK_REACH) und der Mindestrand um beide.
const RADAR_FOOT := 1.0
const RADAR_REACH := 1.9
## Zentralen auf der freien Karte (enable_roof): so breit muss jede Seite mindestens sein, damit ein Dach entsteht.
const HQ_ROOF_MIN_SIDE := Config.ROOF_MIN_DECK
## --- Detailpass (interior_detail.gd) ----------------------------------------------------------------
## Der Kleinkram entsteht nur für die GEZEIGTE Etage: floor_life.gd baut beim Betreten die ganze Säule vor
## (acht Etagen), voller Kleinkram überall wäre zu teuer. Schonfrist in 0,1-s-Prüfungen, bis der Kleinkram
## einer verlassenen Etage freigegeben wird. 30 = 3 s: Wer eine Etage hoch und gleich wieder herunterfährt,
## bekommt denselben Knoten zurück, statt ihn zweimal zu bauen.
const DETAIL_GRACE := 30
## Eigener Seed-Versatz: Der Detailpass würfelt aus einem PRIVATEN Generator (Gebäudeposition, Etage, dieser
## Versatz) und nicht aus dem Stadt-Zufall – ein zusätzlicher Zug dort verschöbe jedes danach gebaute Haus.
const DETAIL_SEED := 9137
## --- Freie Stehpunkte (free_spots) -----------------------------------------------------------------
## Raster für die Möbelsuche: Eine 53x53-m-Etage meldet einige hundert Möbel an, und jeder Kandidat gegen
## jedes Möbel wären über hundert Punkte x einige hundert Rechtecke in GDScript. Im 4-m-Raster prüft ein Punkt
## nur die Handvoll Stücke seiner Zelle.
const SPOT_GRID := 4.0
const SPOT_WALL_INSET := 0.8      # so weit bleibt ein Stehpunkt vom Rand seines Raumrechtecks (Wand, Türlaibung)
const SPOT_FACE_REACH := 2.0      # bis hierhin gilt ein Möbel als "das, wovor man steht" (Blickziel)
const SPOT_LIFT_CLEARANCE := 2.4  # vor der Kabine bleibt frei: Dort steigt der Trupp aus
const SPOT_DOOR_CLEARANCE := 3.0  # und hinter der Haustür ebenso
## So weit vor der Fassade steht eine Figur, wenn sie die Tür erreicht hat – der Punkt, der draußen frei
## bleiben muss (siehe door_spots_by_block).
const DOOR_SPOT_OUT := 1.2
## Würfe je Rasterzelle, bis einer frei steht. In einem Großraumbüro (72 Schreibtischinseln zu 3,2 x 3,4 m auf
## 2.600 m²) liegen mit Abstand gut vier von fünf Würfen in einer Stellfläche – gemessen 217 von 265.
const SPOT_TRIES := 6
## --- Tragpfeiler (PFEILER, underground/pillar_kit.gd) -----------------------------------------------------------------------
## Nur B1 trägt Pfeiler (intern 28, Levels.basement(1)).
const PILLAR_LEVEL := Levels.BASEMENT_BASE
## So weit bleiben Stehpunkte (free_spots, floor_points) von der Pfeilerkante – wer dort stünde, stünde halb im Beton.
const PILLAR_SPOT_CLEAR := 0.6
## So weit rückt ein Deckenstrahler des Kellers von der Pfeilerkante ab (er hängt auf 2,6 m, das Kapitell reicht bis 2,9 m).
const PILLAR_LAMP_CLEAR := 0.5

## Ein Agent ist durch eine Tür gegangen (hinein oder hinaus), z. B. für den Tür-Sound.
signal door_passed(agent: Node3D, entered: bool)
## Eine Figur ist mit dem Fahrstuhl auf einer Etage angekommen (floor_index 0 = Erdgeschoss) – oder steht nach einer
## abgebrochenen Fahrt (gestorben, umgeworfen) wieder auf ihrer Einstiegsetage. So gibt elevator_control die Bedienung
## sofort frei statt erst nach seiner Notbremse, und main.gd setzt den Kamera-Pivot. Beim Einsturz mit Rettung (Editor,
## remove_building(body, true)) kommt stattdessen door_passed(walker, false): Die Figur steht dann draußen. Ein echter Hauseinsturz
## rettet niemanden mehr (remove_building(body, false), Pfeilervertrag 2026-10-20) – dann kommt gar kein Signal.
signal floor_changed(walker: Node3D, entry: Entry, floor_index: int)
## Ein Gebäude wurde abgemeldet (Einsturz, remove_building). sky_cars.gd lässt damit Flugwagen fallen, die auf
## seinem Dach stehen, und bricht einen Anflug dorthin ab.
signal building_removed(body: Node3D)
## Eine Ebene ist fertig gebaut – Modell, Navigation und Kollision stehen (Obergeschoss, Keller, Dach). passages.gd setzt
## daran den Verbindungs-Link eines Tunnels oder einer Brücke (erst wenn BEIDE Enden stehen), underground_view schaltet
## ein Schnittvolumen erst frei, wenn seine Geometrie steht. Gefeuert am Ende von _ensure_floor, _build_rooftop und
## _build_spec_rooftop.
signal floor_built(entry: Entry, level: int)
## Die Menge der gezeigten Untergrund-Räume (underground_spaces) hat sich geändert – im 0,1-s-Takt geprüft.
## underground_view baut daraufhin die Schnittvolumen neu; je Bild setzt sie sonst nur das Auge.
signal underground_changed()
## KEIN AUSGANG (Etappe 4, Nutzerwunsch „manche Gebäude nur durch Tunnel“): Eine beobachtete Figur im Erdgeschoss eines Hauses
## OHNE benutzbare Straßentür (all_sealed) will hinaus – sie bleibt drinnen auf der Etagenkarte (läuft bis an die Wand, die dem
## Ziel am nächsten liegt) statt durch die versiegelte Wand auf die Stadtkarte zu wechseln. Höchstens einmal je NO_EXIT_EVERY
## Sekunden je Figur (und nur, solange sie noch läuft oder ein neues Ziel bekam). main/HUD zeigt darauf „NO EXIT – USE THE LIFT“
## und filtert selbst auf die eigenen Agenten (auch Bewohner und Trupps sind beobachtet).
signal no_exit(walker: Node3D, entry: Entry)


class Entry:
	var body: Node3D
	var size: Vector3
	var door_normal: Vector3
	var door_offset: float
	var interior: Node3D          # Behälter aller Etagenmodelle (Kind der Gehweg-Navigation, nicht des Gebäudes)
	var linked: Array[Node3D] = []  # werden mit durchsichtig (z. B. Türme auf einem Sockelbau)
	var geometry: Array[GeometryInstance3D] = []  # alle sichtbaren Teile, beim ersten Betreten gesammelt
	var interior_geometry: Array[GeometryInstance3D] = []  # sichtbare Teile der gerade gezeigten Etage
	var public := false           # öffentliches Gebäude (Laden, Wahrzeichen) – hier darf jeder hinein
	var faction := ""             # Zentrale dieser Fraktion (leer = ziviler Besitz)
	## Bautyp aus building_types.gd (leer = gewöhnliches Haus). register() bekommt ihn vom Stadtbau; _use_for()
	## reicht ihn an den Baukasten weiter, damit ein Kaufhaus innen auch nach Kaufhaus aussieht.
	var type_key := ""
	## Viertel des Hauses (districts.gd). Steht beim Registrieren fest und bestimmt die STIMMUNG der
	## Etagen: Farbe und Zahl der Deckenstrahler und der Raumlampen (siehe FLOOR_LIGHT_DISTRICT).
	var district := ""
	var door_sign: MeshInstance3D # Leuchtplakette über der Tür (rot = privat, grün = öffentlich)
	var extra_signs: Array[MeshInstance3D] = []  # Plaketten der weiteren Eingänge (nur große Häuser)
	var extra_doors: Array = []   # weitere Eingänge {"normal", "offset"}: Wand, Hülle und Möbel lassen sie frei
	var occupied := false
	var fade := 0.0      # 0 = Gebäude normal, 1 = durchsichtig mit sichtbarem Innenraum
	var tween: Tween
	# Etagen und Fahrstuhl
	var floor_count := 1          # wählbare Etagen inklusive Erdgeschoss (1 = kein Fahrstuhl)
	var floors := {}              # int (Etage) -> Floor, erst beim ersten Betreten gebaut
	var shown_floor := -1         # Etage, deren Modell gerade eingeblendet ist (-1 = noch keins gebaut)
	var lift := {}                # Schachtfläche lokal {"center": Vector2, "half": Vector2}, leer = kein Aufzug
	var lift_normal := Vector3.ZERO  # Wand, an der der Aufzug steht
	var lift_offset := 0.0        # Lage entlang dieser Wand
	var cabin_floor := 0          # Etage, auf der die Kabine steht (Türen offen, Nische leuchtet)
	## Fährt der Aufzug bis aufs Dach? Dann gibt es die Etage floor_count: das begehbare Dach (rooftop.gd).
	var rooftop := false
	## Das Dach war im Stadtbau nicht frei geplant: Die Aufbauten stehen noch, es entsteht nur ein schlankes Dach
	## (Rooftop.build lean) und was im Aufzugshaus stünde, verschwindet (_clear_lift_house).
	var roof_lean := false
	## WAHRZEICHEN-DACH (ROOF SPEC, landmark_kit.make_enterable): feste Deckbox, Dachhöhe, Liftrahmen, Sperrflächen,
	## Posten und Landeplatz – leer bei jedem gewöhnlichen Haus (dann rechnet alles genau wie vorher).
	var roof_spec := {}
	var roof_y := 0.0                # Fußboden des Spec-Dachs über der Unterkante des Körpers
	var lift_size := Vector3.ZERO    # Liftrahmen (Spec): Maße des Rechtecks, an dessen Wand der Schacht steht
	var lift_shift := Vector3.ZERO   # ... und seine Mitte, lokal zum Körper (entry.lift ist schon verschoben)
	## Freizuhaltende Dachflächen (lokal zum Körper, {"center", "half"}): Radar einer Zentrale (enable_roof) und
	## Dachposten – Navigation des Dachs und lookouts.gd weichen ihnen aus.
	var roof_reserved: Array = []
	var wireframe := false        # Hülle steht gerade als Strichzeichnung da (siehe _set_wireframe)
	var shapes: Array[CollisionShape3D] = []  # unsere Kollision – wird bei jeder neu geöffneten Etage komplett ersetzt
	## Fensterbänke und Dachbrüstung liegen in einem EIGENEN Körper auf Config.LAYER_RAILING: Sie halten
	## Figuren auf, aber weder Kugeln noch Blicke (ein Geländer ist Absturzsicherung, keine Deckung).
	## Ein Kollisionskörper hat genau ein Layer – darum ein zweiter Körper am selben Gebäude.
	var railing: StaticBody3D
	## Obere Hälfte der Trennwände (Config.LAYER_WALL_UPPER): hält Schüsse von DRAUSSEN auf, Figuren und Blicke nicht.
	var wall_top: StaticBody3D
	## zuletzt gezählt von Grundrisssuche Nummer ... (footprints_near, entdoppelt)
	var near_stamp := 0
	## KELLER unter dem Erdgeschoss, 0 .. Levels.MAX_BASEMENTS (register klemmt). Ebenen intern Levels.basement(1..n).
	## Wahrzeichen, Cyber Labs und Häuser ohne Liftwand -> 0; mit Keller bekommt auch ein eingeschossiges Haus den Lift.
	var basement_count := 0
	## ANNEXE: Tunnel- und Brückenhälften, die zu diesem Haus gehören (Schema und Klassifizierung bei add_annex). Wer darauf
	## steht, gilt als IN diesem Haus auf der Ebene des Annexes – building_of/floor_of bleiben damit überall gültig.
	var annexes: Array = []
	## ÖFFNUNGEN je Ebene: int (intern) -> Array von {"normal", "offset", "width", "passage", "passable"} (add_opening).
	var openings := {}
	## VERSIEGELTE FRONTEN (Etappe 4, register(... sealed)): Welt-Achsnormalen wie door_normal; „alle“ steht als alle vier SIDES
	## da. Eine Tür an einer solchen Front ist zugemauert: keine Lücke in der Wandkollision, kein Türpolygon auf der Stadtkarte,
	## keine Plakette, kein Türstreifen im Etagennetz. door_normal/extra_doors halten danach NUR NOCH OFFENE Türen (die erste
	## offene rückt als Haustür nach vorn) – jeder Leser von „Haustür + extra_doors“ in der Stadt sieht damit von selbst nur
	## benutzbare Eingänge. Einzige Ausnahme: no_street_door (alle zu) – dann bleibt die versiegelte Haustür in door_normal
	## stehen (irgendeine Front braucht der Baukasten), und Leser fragen all_sealed().
	var sealed_fronts: Array = []
	## Die zugemauerten Türen {"normal", "offset"} (Hausstür zuerst, wie sie register bekam) – für Fassade (GEN) und Editor.
	var sealed_doors: Array = []
	## Keine einzige benutzbare Straßentür: hinein nur über Tunnel, Kiosk oder Brücke (has_way_in), hinunter/hinauf per Aufzug.
	var no_street_door := false
	## TRAGPFEILER in B1 (siehe PFEILER): je Eintrag {"side": Vector3 (Hausseite = Fallrichtung), "center": Vector2 (lokal x/z),
	## "health": float, "state": int (PillarKit.INTACT/DAMAGED/DESTROYED), "look": Node3D | null, "body": StaticBody3D | null}
	## (dazu "seed"/"height", sobald gebaut). Geplant erst bei Bedarf (_plan_pillars: Bau von B1 oder eine Explosion in der Nähe),
	## gebaut mit B1. Häuser ohne Keller oder ohne Aufzug: leer.
	var pillars: Array = []
	var pillars_planned := false


## Eine gebaute Etage: Modell, Navigation, Trennwände (für die Kollision) und die Aufzugsteile.
class Floor:
	var level := 0
	var node: Node3D
	var region: NavigationRegion3D     # nur Obergeschosse (das Erdgeschoss läuft über city_navigation)
	var geometry: Array[GeometryInstance3D] = []
	var walls: Array = []              # Trennwände {"center", "half"} lokal, Höhe = Etagenhöhe
	var rooms: Array = []              # begehbare Rechtecke (lokal) – daraus die Suchpunkte einer Razzia
	var lights := 0
	var use := ""                      # Nutzung der Etage (office, flat, lab ...); leer beim Dach
	## Detailpass (interior_detail.gd): Kleinkram NUR der gerade gezeigten Etage. Hängt am Etagenknoten und
	## wird in geometry NACHGETRAGEN: Über diese Liste setzt _apply_fade die Deckkraft – ohne den Eintrag
	## stünde der Kleinkram beim Aufschneiden sofort voll da, während die Möbel daneben noch einblenden.
	var detail: Node3D
	var lighting: Node3D               # Lampen der gezeigten Etage (siehe FLOOR_LIGHT_*), sonst null
	var detail_idle := -1              # -1 = wird gezeigt; sonst Zahl der 0,1-s-Prüfungen seit dem Verlassen
	var lift := {}                     # Aufzugsteile (interior_floors.build_lift), leer ohne Aufzug
	var display_tween: Tween
	## Möbel als zerstörbare Objekte (combat/props.gd, siehe _register_furniture): Körper der schweren Stücke
	## (Kollisionsquader auf LAYER_RAILING) und die angemeldeten Props – der Grundausbau bleibt, der Kleinkram
	## geht mit dem Detailpass wieder weg.
	var furniture: StaticBody3D
	var furniture_props: Array = []
	var detail_props: Array = []
	## FESTEINBAUTEN (Fensterfront, Türpfosten, Aufzugstüren) als zerstörbare Objekte. BEWUSST eine eigene
	## Liste neben furniture_props: _floor_blockers liest nur die Möbel und stanzt jedes schwere Stück aus
	## dem Etagennetz – stünde die Fensterfront darin, wäre der Raum am Fenster von der Navigation
	## abgeschnitten, und die Aufzugstür schnitte die Kabine ab. Sie leben so lange wie der Etagenknoten,
	## abgemeldet wird erst beim Abriss (_forget_all).
	var fixture_props: Array = []
	## Festeinbauten am LICHTKNOTEN (Deckenrig, Ventilator). Der gehört der GEZEIGTEN Etage und wird bei
	## jedem Etagenwechsel freigegeben – diese Liste muss deshalb in _show_floor mit abgemeldet werden,
	## sonst bliebe je Wechsel ein Dutzend Props mit totem Knoten im Raster von props.gd stehen
	## (_alive markiert sie dort nur als zerstört, nur remove_furniture räumt Raster und Liste).
	var light_props: Array = []
	## Begehbare Rechtecke der Etage OHNE Durchgänge (Räume, Verbindungen, Aufzug, Türdurchgänge) – gemerkt, damit ein
	## später eingetragener Annex oder eine Öffnung (add_annex/add_opening nach dem Bau, Editor) das Netz neu backen kann
	## (_refresh_passages). Leer beim Dach: Dort gibt es keine Durchgänge.
	var nav_rects: Array = []
	## Verbindungen zwischen den Räumen (InteriorKit "links", lokal) – auf Ebenen mit Durchgang bleiben sie möbelfrei
	## (_passage_way_lanes); gemerkt für ein späteres Neubacken (_refresh_passages).
	var link_rects: Array = []


## Eine animierte Strichzeichnung (siehe _wire): Körper, Teile mit ihrem Ausgangszustand, die Überblendung (0 = massiv, 1 = Gitter).
class WireState:
	var body: Node
	var strong := false           # Haus unter der Maus (kräftige Linien, kein Schatten) – sonst Sichtblocker
	var amount := 0.0
	var target := 1.0
	var edges: ShaderMaterial     # eigene Instanz je Körper: amount ist für jeden anders
	# parts: {"geometry", "solid", "base" (Transparenz davor), "twin" (Linien-Quader), "shadow" (Schatten aus)}, dazu "source" nur
	# bei Linienvorlagen (_wire_source_part)
	var parts: Array = []
	var applied := -1.0           # zuletzt übertragener Stand (steht der Stand still, kostet die Strichzeichnung nichts)
	var handoff := false          # das Haus wird gerade betreten: _apply_fade übernimmt die Fassade, nur die Linien blenden noch aus
	var handoff_since := 0


## Eine laufende Fahrt. walker bleibt untypisiert wie in vehicle_control (Agenten und Passanten).
class Ride:
	var walker
	var entry: Entry
	var from_floor := 0
	var to_floor := 0
	var time := 0.0
	var duration := 0.0
	var origin := Vector3.ZERO         # Weltposition beim Einsteigen – dorthin zurück, wenn die Fahrt abbricht


var entries: Array[Entry] = []
var _by_cell := {}      # Vector2i (Block) -> Array[Entry]: Gebäude je Block, damit je Figur nur wenige geprüft werden
var _near_serial := 0   # laufende Nummer der Grundrisssuche (footprints_near, Entry.near_stamp)
## So weit (waagerecht, m) sucht footprints_near Hausgrundrisse um einen Punkt.
const FOOTPRINT_REACH := 16.0
var _occupied := {}     # Entry -> Dictionary(Etage -> true): gerade betretene Gebäude und ihre besetzten Etagen
## Soundeffekte (scripts/audio/sound_effects.gd) für die Aufzugstüren – main.gd reicht sie nach, darf null sein.
var sfx = null
## Zerstörbare Objekte (scripts/combat/props.gd) – main.gd reicht sie nach, darf null sein. Die Möbel jeder gebauten
## Etage melden sich dort an (_register_furniture): umrennbar, zerschießbar, Schweres mit Kollision.
var props = null
## Navigationskarte der Obergeschosse (siehe Kopfkommentar). Nur lesen; Figuren wechseln über den 0,1-s-Check.
var floor_map: RID

var _ctx: BuildContext
var _navigation: CityNavigation
var _agents: Array = []
var _extra: Array[Node3D] = []  # weitere Figuren, die Gebäude öffnen (Fahndungstrupps)
var _agent_buildings := {}  # Agent -> Entry, in dem er gerade steht (fehlt = draußen)
var _agent_floors := {}     # Agent -> Etage, auf der er steht (fehlt = draußen)
var _rides := {}            # Figur -> Ride: laufende Aufzugsfahrten
var _kept_clear := {}       # Anmelder-ID -> {"entry", "level", "area": Rect2}: Sperrflächen für Stehpunkte (keep_clear)
## ETAGENLICHT: Solange jemand auf einer Etage steht, bekommt sie DECKENSTRAHLER – der Baukasten setzt nur
## MAX_LIGHTS = 2 je Etage, auf 2.800 m² ist das eine Taschenlampe in einer Halle. Es hängt an der GEZEIGTEN Etage
## und verschwindet mit ihr: Die Bildrate hängt an der Zahl sichtbarer Lichter, und sichtbar ist immer nur eine
## Etage eines Hauses.
## SPOTS STATT RUNDUMLICHT, und WENIGE: Die erste Fassung streute zehn Omni-Lampen mit Energie 2,2 über die Etage –
## das war flaches Flutlicht ohne einen einzigen Schatten („die beleuchtung ist viel zu hell, wo sind die schatten,
## jetzt sieht das aus wie sims“). Ein Strahler von der Decke wirft harte Kegel auf Boden und Möbel, lässt die Ecken
## dunkel und zeigt die Silhouetten – genau das, was die Etage aus 50° lesbar macht. Die ersten FLOOR_LIGHT_SHADOWS
## werfen echte Schatten (mehr kostet im Schattenatlas spürbar), der Rest leuchtet schattenlos mit.
## UMBAU 2026-09-23: Es stand im Schnitt EIN Strahler je Etage. "area" war so groß, dass int(144/200) = 0
## herauskam (der clamp machte daraus 1), und die beiden schattenlosen 15-m-Rundumlichter des Baukastens
## (interior_kit.LIGHT_ENERGY) waren das eigentliche Hauptlicht – eine breite gleichmäßige Scheibe, in der
## die Strahler untergingen. Jetzt: halbierte Flächen je Strahler, mindestens einer JE RAUM, kräftigere
## Energie und eine HARTE Kegelkante (FLOOR_LIGHT_CONE) statt des weichen Verlaufs von früher.
const FLOOR_LIGHT_MAX := 10
const FLOOR_LIGHT_HEIGHT := 2.85   # knapp unter der Decke (Etagenhöhe 3,0)
const FLOOR_LIGHT_RANGE := 9.5
## Kegelkante: Godot rechnet 1 - pow(Rand, cone_attenuation). Große Werte halten den Kegel bis kurz vor
## dem Rand voll hell und lassen ihn dort schnell abfallen – erst damit ist der Lichtfleck als Fleck zu
## lesen. Die alten 0,6 dimmten schon ab der Mitte: ein Verlauf, kein Kegel.
const FLOOR_LIGHT_CONE := 4.0
const FLOOR_LIGHT_DECAY := 1.0     # Abnahme mit der Entfernung (1,2 nahm in 2,85 m schon ein Viertel weg)
## JEDE NUTZUNG HAT IHRE STIMMUNG. Ein Büro ist gleichmäßig und kühl, ein Club dunkel mit engen Farbkegeln, eine
## Klinik hell und kalt, eine Serverhalle fast schwarz. Ein Einheitslicht über alle Etagen machte aus jeder
## Nutzung dieselbe helle Halle. Je Eintrag: Farbe, Energie, Fläche je Strahler (weniger = mehr Lampen),
## halber Öffnungswinkel (eng = harter Kegel) und wie viele davon Schatten werfen.
const FLOOR_LIGHT_PROFILE := {
	"office":  {"tint": Color(0.92, 0.96, 1.0), "energy": 3.1, "area": 62.0, "angle": 55.0, "shadows": 2},
	"flat":    {"tint": Color(1.0, 0.82, 0.58), "energy": 2.4, "area": 80.0, "angle": 50.0, "shadows": 2},
	"lab":     {"tint": Color(0.72, 0.95, 1.0), "energy": 2.8, "area": 72.0, "angle": 48.0, "shadows": 2},
	"storage": {"tint": Color(1.0, 0.88, 0.62), "energy": 2.2, "area": 95.0, "angle": 45.0, "shadows": 2},
	"bar":     {"tint": Color(1.0, 0.45, 0.75), "energy": 2.6, "area": 100.0, "angle": 40.0, "shadows": 1},
	"club":    {"tint": Color(0.85, 0.35, 1.0), "energy": 3.0, "area": 120.0, "angle": 30.0, "shadows": 1},
	"shop":    {"tint": Color(1.0, 0.94, 0.86), "energy": 2.8, "area": 65.0, "angle": 55.0, "shadows": 2},
	"verkauf": {"tint": Color(1.0, 0.95, 0.9),  "energy": 2.8, "area": 62.0, "angle": 55.0, "shadows": 2},
	"klinik":  {"tint": Color(0.86, 0.94, 1.0), "energy": 2.8, "area": 58.0, "angle": 58.0, "shadows": 2},
	"server":  {"tint": Color(0.45, 0.8, 1.0),  "energy": 2.0, "area": 130.0, "angle": 34.0, "shadows": 1},
}
const FLOOR_LIGHT_DEFAULT := {"tint": Color(1.0, 0.93, 0.85), "energy": 2.6, "area": 80.0, "angle": 50.0, "shadows": 2}
## GEGENFARBE der Fülllampen (Config.INTERIOR_WARM_FILL). Ist der Grundton der Nutzung schon warm (Wohnung,
## Lager, Tempel), zieht die Gegenlampe ins Kalte – sonst ins Warme. Gemessen lagen vorher 95,5 % aller
## farbigen Innenraum-Bildpunkte im Fenster Cyan bis Blau; erst der Gegensatz macht daraus ein Bild.
const COUNTER_COOL := Color(0.42, 0.70, 1.0)
## Deckenlampen (Config.INTERIOR_CEILING). Unter 42 Grad Öffnung hängt ein Pendel (Bar, Club, Serverhalle),
## darüber sitzt ein flaches Deckenfeld. Beides steht über der Schnittkante der Wände (1,1 m) und deckt aus
## 50 Grad nichts zu – es ragt nur so weit in den Raum wie ein halber Meter.
const LAMP_PANEL := Vector3(0.44, 0.09, 0.44)
const LAMP_LENS := Vector3(0.34, 0.035, 0.34)
const LAMP_STEM := 0.03           # Radius der Pendelstange
const LAMP_SHADE_TOP := 0.06
const LAMP_SHADE_BOTTOM := 0.19
const LAMP_SHADE_HEIGHT := 0.22
const CEILING_Y := 2.94           # Unterkante der Decke (Etagenhöhe 3,0)
## Schienen und Rohre unter der Decke: 8 cm dick, damit sie aus 50 Grad eine Linie sind und keine Fläche.
const RAIL_THICK := 0.08
const PIPE_RADIUS := 0.055
## STIMMUNG JE VIERTEL. Die Nutzung sagt, WAS auf der Etage passiert; das Viertel sagt, WIE es dort
## aussieht - ein Kaufhaus im Rotlicht leuchtet anders als eines im Regierungsviertel.
##   tint/mix: Farbe, in die der Grundton der Nutzung gezogen wird (mix 0 = unveraendert)
##   energy:   Faktor auf die Helligkeit der Strahler
##   area:     Faktor auf die Flaeche JE Strahler - groesser heisst WENIGER Lampen, also mehr Dunkel
##   angle:    Faktor auf den Kegelwinkel - kleiner heisst enge Lichtinseln statt Flutlicht
##   room:     Faktor auf die Raumlampen des Baukastens (interior_kit.room_lights)
## Die Zahlen sind am Bild gewaehlt: Im Vergnuegungsviertel bleiben von sechs Strahlern noch vier,
## sie leuchten magentafarben, halb so hell und in 0,6-fach engen Kegeln - dazwischen ist es dunkel.
const FLOOR_LIGHT_DISTRICT := {
	"vergnuegen": {"tint": Color(1.0, 0.22, 0.6), "mix": 0.8, "energy": 0.7, "area": 1.5, "angle": 0.6, "room": 0.45},
	"slums":      {"tint": Color(0.8, 1.0, 0.62), "mix": 0.45, "energy": 0.7, "area": 1.35, "angle": 0.8, "room": 0.6},
	"industrie":  {"tint": Color(1.0, 0.7, 0.32), "mix": 0.55, "energy": 0.85, "area": 1.2, "angle": 0.85, "room": 0.7},
	"finanz":     {"tint": Color(0.78, 0.9, 1.0), "mix": 0.5, "energy": 1.0, "area": 0.95, "angle": 1.0, "room": 0.85},
	"regierung":  {"tint": Color(0.82, 0.9, 1.0), "mix": 0.4, "energy": 1.0, "area": 1.0, "angle": 1.0, "room": 0.85},
	"tempel":     {"tint": Color(1.0, 0.82, 0.45), "mix": 0.6, "energy": 0.8, "area": 1.25, "angle": 0.75, "room": 0.6},
	"wohnen":     {"tint": Color(1.0, 0.8, 0.55), "mix": 0.4, "energy": 0.9, "area": 1.1, "angle": 0.95, "room": 0.8},
	"sport":      {"tint": Color(0.9, 1.0, 0.85), "mix": 0.3, "energy": 1.05, "area": 0.95, "angle": 1.0, "room": 0.9},
	"zentrum":    {"tint": Color(1.0, 0.88, 0.75), "mix": 0.25, "energy": 1.0, "area": 1.0, "angle": 1.0, "room": 0.9},
}
## KELLERLICHT (Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu erkennen“): Ein Keller übernahm Profil UND Viertel –
## der Club-Keller im Vergnügungsviertel bekam magentafarbene 18°-Kegel bei 0,7facher Energie, und die Grube blieb schwarz.
## Unten gilt: Das Viertel färbt nicht, die Strahler sind ARBEITSLICHT (warmweiß, die Farbe der Nutzung nur beigemischt),
## breiter und heller als oben, und es hängen mehr (eine Lampe je CELLAR_LIGHT_AREA m²). Die Fülllampen leuchten türkis
## statt in der Gegenfarbe. Weiterhin nur, solange die Etage gezeigt wird, und nur auf Untergrund-Ebene und Figuren.
const CELLAR_LIGHT_TINT := Color(1.0, 0.88, 0.70)
const CELLAR_LIGHT_TINT_MIX := 0.8          # so weit wird die Profilfarbe zum Arbeitslicht gezogen
const CELLAR_LIGHT_GAIN := 1.35             # × Profilenergie
const CELLAR_LIGHT_MIN_ENERGY := 3.4
const CELLAR_LIGHT_MIN_ANGLE := 55.0
const CELLAR_LIGHT_AREA := 36.0             # m² je Strahler (oben 58 bis 130)
const CELLAR_LIGHT_FILL := Color(0.35, 0.95, 0.88)   # Türkis wie interior_kit.CELLAR_LIGHT_TEAL
const CELLAR_LIGHT_HEIGHT := 2.6            # unter der B1-Platte (B2-Decke 2,8 m)
## SICHTBLOCKER: Jedes Haus zwischen Kamera und einem Agenten steht als Strichzeichnung da (derselbe Kanten-Shader
## wie beim aufgeschnittenen Haus). Vorher verschwand der Trupp hinter jedem Turm, sobald die Kamera schräg stand.
## Je Agent höchstens OCCLUDER_RAYS Häuser hintereinander (mehr liegen bei 50° Kameraneigung nie in der Linie),
## geprüft im 0,1-s-Takt – das sind bei vier Agenten zwölf Strahlen, nichts gegen einen Frame.
## NICHT umgeschaltet werden Kleinteile (nur Körper mit einem mindestens OCCLUDER_MIN_HEIGHT hohen Quader) und
## betretene Häuser (die regelt _apply_fade mit derselben Strichzeichnung, sonst überschreiben sich beide).
const OCCLUDER_RAYS := 3
const OCCLUDER_MIN_HEIGHT := 3.0
## Auch FLACHE, aber großflächige Quader sind Baukörper: Dachplatten, Vordächer, Sockeldecken. Bei 50 Grad
## Kameraneigung ist genau das Dach die Fläche, die den Blick nimmt („Hochhäuser werden als Drahtgitter,
## aber deren Dächer blockieren noch die Sicht“) – ein 20 x 20 x 0,4-m-Deckel fiel durch die Höhenregel.
const OCCLUDER_MIN_SPAN := 2.5
## Alles Übrige am Sichtblocker (Dachaufbauten, Masten, Rohre, Schilder, Mehrfachgitter) wird statt dessen
## durchsichtig gestellt – dafür braucht es kein Quader-UV wie für das Kantenbild.
## 0,9 ließ Leuchtschriften und Werbetafeln eines Sichtblockers zu 10 % stehen – der Schriftzug des
## Nachbarturms lag als orangefarbenes Band über dem aufgeschnittenen Laden. Ganz weg.
const OCCLUDER_FADE := 1.0
const OCCLUDER_EYE := 0.9          # Zielpunkt am Agenten: Brusthöhe, nicht die Füße
## Zielpunkte am Wagen, in dem ein ausgewählter Agent sitzt (siehe _update_occluders): Mitte knapp über dem
## Knoten, beim fliegenden Flugwagen zusätzlich Bug und Heck bei diesem Anteil der halben Wagenlänge.
const OCCLUDER_CAR_LIFT := 0.5
const OCCLUDER_CAR_ENDS := 0.8
## Zusätzliche Zielpunkte auf den ECKEN der gezeigten Etage (siehe _update_occluders): Ein Nachbarturm,
## der die halbe aufgeschnittene Etage verdeckt, den Agenten selbst aber nicht, blieb sonst massiv stehen.
const OCCLUDER_FLOOR_EYE := 1.2
## BRÜCKEN SIND KEINE HÄUSER (Brücken-Sichtprüfung 2026-10-20, Nutzer: Brücken „kaum zu sehen“): Eine Brückenhälfte
## (skybridge_kit/passages: StaticBody3D auf LAYER_BUILDINGS, meta "bridge" bzw. Name BridgeHalf…) lief durch dieselben
## Sichtstrahlen wie ein Turm – JEDER Strahl eines Agenten (auch eines nicht ausgewählten unten auf der Straße) und jeder
## der vier Eckstrahlen auf eine aufgeschnittene Etage stellte sie ganz durchsichtig mit Kantenlinien. Gemessen (shots_br,
## headless): Hälfte S002/S003 occ=true, Deck und Rahmen transparency 1,0 – aus der 40°-Kamera stand von der 15-m-Brücke
## nur ein türkiser Drahtumriss da. Jetzt gehen die Eckstrahlen durch Brücken hindurch (zählen nicht, das Haus dahinter
## wird trotzdem gefunden), und nur ein AUSGEWÄHLTER Agent (bzw. sein Wagen), den das Deck wirklich verdeckt, blendet die
## Hälfte SANFT aus: Deck halb durchsichtig, Rahmen nur ein Hauch (die Leuchtkanten bleiben lesbar), Glas und Schild
## bleiben, keine Strichzeichnung.
const BRIDGE_COVER_DECK := 0.65    # Transparenz des Decks, solange es einen Ausgewählten verdeckt
const BRIDGE_COVER_FRAME := 0.3    # Rahmen (Rippen, Fachwerk, Leuchtkanten)
const BRIDGE_COVER_FADE := 0.35    # Sekunden je Überblendung (hin und zurück)
const BRIDGE_RAY_EXTRA := 3        # so viele Brücken darf ein Sichtstrahl zusätzlich durchqueren (zählen nicht als Haus)
## DAS HAUS UNTER DER MAUS: kräftigere Linien als die der Sichtblocker (sie sind ein Zielhilfsmittel, keine Kulisse). Dasselbe Shader-
## Programm, nur andere Parameter – kein zweiter Compile.
const HOVER_EDGE_INTENSITY := 0.34
const HOVER_EDGE_FILL := 0.035
const HOVER_EDGE_WIDTH := 1.7
## Überblendung zum Gitter und zurück (Sekunden). Dasselbe sanfte S-Profil wie die Einblendung eines betretenen Hauses (FADE_DURATION):
## Beim Überfahren dauert es etwas länger, beim Wegfahren geht es zügiger – ein Haus, das man gerade verlassen hat, soll nicht nachglimmen.
const WIRE_FADE_IN := 0.5
const WIRE_FADE_OUT := 0.38
## Ab dieser Überblendung wirft das Haus unter der Maus keinen Schatten mehr (Fassade ist dann halb weg).
const WIRE_SHADOW_OFF_AT := 0.5
## Kleinteile (Schilder, Aufsätze) verschwinden schneller als die Fassade – sie blenden mit diesem Faktor aus.
const WIRE_SMALL_SPEED := 1.6
## So lange bleiben die Linien eines Hauses, das gerade betreten wird, höchstens stehen, bis dessen eigene Strichzeichnung
## (_set_wireframe) sie ablöst (die Einblendung dauert FADE_DURATION).
const WIRE_HANDOFF_MAX_MS := 1800
## Etagenplatten im Gitter des Hauses unter der Maus: eine dünne Platte je Obergeschoss, nur ihr Umriss und ein Hauch Fläche – sonst
## schweben die Leute im leeren Kasten, und man sieht nicht, auf welcher Etage wer steht.
const GUIDE_INTENSITY := 0.2
const GUIDE_FILL := 0.06
const GUIDE_WIDTH := 1.2
const GUIDE_THICKNESS := 0.05
## DECKUNG im Gitter (Wunsch 2026-10-04: „möbel und wände sollen sie schützen“): Auf jeder gebauten Etage des Hauses unter der Maus stehen die
## Trennwände und die höheren Möbel als bernsteinfarbene Kästen da – genau die Stücke, die einen Schuss von draußen aufhalten. Sonst bliebe
## eine Kugel scheinbar mitten in der Luft stecken. Möbel unter COVER_MIN_HEIGHT halten kaum eine Kugel auf und bleiben weg (Übersicht).
const COVER_MIN_HEIGHT := 0.5
const COVER_INTENSITY := 0.3
const COVER_FILL := 0.05
const COVER_WIDTH := 1.3
const COVER_COLOR := Color(1.0, 0.64, 0.26)
## So viele Etagen meldet set_hover höchstens (die Etagen, die der Mausstrahl durchquert, nächste zuerst): Jede wird gebaut und
## bevölkert, und gebaute Etagen werden nie wieder freigegeben.
const HOVER_MAX_LEVELS := 5
## Höhe, bis zu der eine Figur auf ihrer Etage reicht (für die Frage, welche Etagen der Mausstrahl trifft)
const HOVER_BODY_HEIGHT := 2.0
## ANIMIERTE STRICHZEICHNUNGEN (Sichtblocker und das Haus unter der Maus): Körper -> WireState. Eine einzige Buchführung für beide Gründe
## (siehe _reconcile_wire) – zwei getrennte Listen schalteten einander die Hülle wieder ab. Die Fassade wird NICHT ausgetauscht,
## sondern über ihre Transparenz ausgeblendet, während Zwillinge der Quader (nur die Kantenlinien) gleichzeitig einblenden – ein
## Überblenden statt eines Umschaltens in einem Bild (Nutzer 2026-10-04: „gitter modus besser animieren, das ist zu ruckartig“).
var _wire := {}
var _occluder_wire := {}           # StaticBody3D -> true: wegen der Sichtlinie fällig (letzte Auswertung von _update_occluders)
var _hover_bodies := {}            # StaticBody3D -> true: das Haus unter der Maus und seine Aufsätze (siehe set_hover)
var _bridge_cover := {}            # Brückenhälfte -> true: verdeckt gerade einen Ausgewählten (letzte Auswertung, BRIDGE_COVER_*)
var _bridge_fade := {}             # Brückenhälfte -> Stand ihrer sanften Ausblendung 0..1 (nur solange nicht 0)
var _linked_owner := {}            # verbundener Körper (Entry.linked) -> Entry, für entry_of_collider
## DAS HAUS UNTER DER MAUS (Wunsch 2026-10-04, mit jeder gezogenen Waffe): combat.gd löst den Mausstrahl auf und meldet es hier.
## floor_life.peek bevölkert die Etagen, die der Strahl durchquert; combat lässt den Schuss durch hover_rids (und die Möbel in
## hover_box) hindurch. null = keins.
var hover_entry: Entry
var hover_levels: Array[int] = []  # Etagen, die der Mausstrahl im Haus durchquert, die nächste zuerst (höchstens HOVER_MAX_LEVELS)
var hover_rids: Array[RID] = []    # Kollisionskörper des Hauses: Körper, Aufsätze (_Tier), verbundene Teile
var hover_box := AABB()            # das Haus als Kasten (Möbel darin lassen den Schuss durch, siehe combat._trace)
var hover_cover := true            # Deckungskästen zeigen; aus in Zwischensequenzen (cutscene_player: nur das Gitter, die Zielperson frei)
var _by_body := {}                 # Körper -> Entry (nur registrierte Häuser)

## Figuren einer anderen Etage werden ausgeblendet (siehe _update_floor_visibility).
var _floor_hidden := {}   # Figur -> true: von UNS unsichtbar gemacht (nur solche stellen wir wieder her)
## So weit unter den Kellerfußboden reicht das Schnittvolumen eines gezeigten Kellers (underground_spaces): die Bodenplatte
## (FLOOR_SLAB) muss mit drin liegen, sonst schnitte der Boden genau auf dem Fußboden ab.
const UNDERGROUND_CUT_BELOW := 0.2
## Zuletzt gemeldete Menge der gezeigten Untergrund-Räume ("key/focus;" je Raum, siehe _check_underground).
var _underground_signature := ""
## --- Durchgänge: Tunnel- und Brückenhälften (Annexe, final.md E4) -----------------------------------------------------
## HYSTERESE AM TEILUNGSPUNKT: Die Hälfte eines Hauses zählt noch so weit über die Teilung hinaus zu ihm. Zusammen mit dem
## „aktuelles Haus zuerst“ im 0,1-s-Takt wechselt der Besitzer erst 0,3 m hinter der Mitte – in beide Richtungen, also mit
## 0,6 m Spielraum. Ohne das (Entwurf A, Kritik 2.6) wechselte eine Figur, die auf der Mitte steht, jeden Takt den Besitzer
## und feuerte jedes Mal ein door_passed-Paar samt Türgeräusch und Einbruchsmeldung.
const ANNEX_SPLIT_HYSTERESIS := 0.3
## Am Fassadenende ragt die Hälfte so weit ins Haus zurück: Liegt der Annex des Durchgangs ein paar Zentimeter vor der Fassade,
## stünde die Figur sonst für einen Takt „draußen“ (door_passed false/true mitten im Tunnel). Der Grundriss wird zuerst geprüft.
const ANNEX_FACADE_GROW := 0.3
const ANNEX_SIDE_GROW := 0.05
## Höhenband eines Annexes um seinen Fußboden – dasselbe wie in Entwurf B (unter dem Deck 1 m, darüber Kopfhöhe 2,5 m).
const ANNEX_BAND_BELOW := 1.0
const ANNEX_BAND_ABOVE := 2.5
## Beide Enden eines Durchgangs liegen gleich hoch (walker._goal_y nimmt auf der Etagenkarte die eigene Höhe) – so viel
## Abweichung zwischen Annex-Fußboden und Ebene des Besitzers wird noch hingenommen, mehr meldet add_annex als Warnung.
const ANNEX_LEVEL_TOLERANCE := 0.3
## RÜCKFALL, FALLS DER LINK FEHLT (final.md §5.1): Das Netz jeder Hälfte reicht so weit über die Teilung in die andere hinein.
## Bewusst MEHR als ANNEX_SPLIT_HYSTERESIS: Endet der Weg am Rand der eigenen Hälfte, muss die Figur dort schon hinter der
## Umbuchungsgrenze stehen – dann wechselt der Besitzer, der Weg wird neu gerechnet (_repath) und läuft auf der anderen Hälfte
## weiter. Mit weniger als 0,3 bliebe sie im Rückfall vor der Grenze stehen, und nichts löste die Neuberechnung aus. Der Rückfall
## ist in der Probe (ohne Link) über Brücke und Tunnel in beiden Achsen ohne Halt durchgelaufen; der Normalfall ist der Link.
const ANNEX_NAV_OVERLAP := 0.5
## Neuberechnung beim Besitzerwechsel nur, wenn das Ziel noch so weit weg ist – wer schon angekommen ist, bekäme sonst ein
## zweites "arrived" (Aufträge werten das aus).
const PASSAGE_REPATH_MIN := 1.0
## Der Navigationsstreifen durch Öffnung und Hälfte ist um so viel SCHMALER als lichte Breite minus NAV_INSET. Gemessen (Probe
## 2026-10-19): Der Weg zieht an der Kante des Streifens entlang, sobald das Ziel seitlich liegt, und die Figur schneidet jede
## Wegecke um bis zu path_desired_distance (0,6 m, walker.gd) – mit dem vollen Streifen lief sie mit der Schulter gegen das
## Geländerende an der Fassade und stand 11 bis 15 s in der Brückentür. Schmaler bleibt zwischen Weg und Geländer genug Luft.
const PASSAGE_STEER_MARGIN := 0.4
## Link-Endpunkte (link_point) liegen so weit VOR der Überlappung der Hälften: Ein Link verbindet sich mit dem nächsten Polygon
## im Umkreis – mitten in der Überlappung lägen beide Hälften gleich nah, und er hinge womöglich zweimal an derselben.
const LINK_CLEAR := 0.5
## Sichtbares Stück einer Tunnelhälfte (underground_spaces): ganz, solange sie höchstens so lang ist (jeder Tunnel der Raster-
## stadt, Entwurf C: 30-m-Fenster), sonst ein Fenster dieser Länge um den Fokuspunkt, das mit der Figur mitwandert.
const TUNNEL_WINDOW := 400.0   # GANZE Röhre zeigen (Nutzer 2026-10-25: „während ich langen Tunneln entlang gehe verschwinden hinten Tunnel und vorne baut sich das auf … hässlich“; vorher 30-m-Fenster)
## portal_spot: so nah muss eine Öffnung der eigenen Ebene liegen, damit sie als „Eingang“ gilt (Kiosk-Ausgang, Etappe 3).
const PORTAL_SPOT_REACH := 6.0
## Figur -> Annex, auf dem sie gerade steht (fehlt = keiner). Der 0,1-s-Takt führt das neben _agent_buildings/_agent_floors.
var _agent_annex := {}
## VORAB-BAU (prefetch_floor): [Entry, Ebene] – höchstens EIN Bau je 0,1-s-Takt, damit das Gegenende eines Durchgangs schon
## steht, bevor jemand hinübergeht (dann gibt es den Link, final.md §5.1), ohne zwei Etagenbauten in einem Bild.
var _prefetch: Array = []
## LEISTUNG (Stufe 1, 2026-10-26): ETAGENBAU-PROTOKOLL. Mit SW2_FLOOR_PROF=1 druckt jeder Etagenbau, der länger als FLOOR_PROF_MS
## dauert, seine Phasen und den Auslöser ("FLOORPROF ..." – Figur, die das Haus geöffnet hat, sonst der Aufrufer). Sonst stumm.
static var _prof_on: bool = OS.get_environment("SW2_FLOOR_PROF") == "1"
const FLOOR_PROF_MS := 8.0
const DETAIL_DEFER_MS := 12.0
## MESH-STUFEN VERTEILT (Stufe 1): LevelOfDetail.apply_to rechnete beim Etagenbau für jedes neue Mesh die Detailstufen
## (mesh_lod.gd, meshoptimizer samt Auslesen der Flächen) – gemessen 13–18 ms je Etage im Gefecht, mehr als der Baukasten selbst.
## Sichtweiten und Lichtblenden setzt _lod_later weiter sofort; die Mesh-Stufen kommen danach in _physics_process, höchstens
## LOD_BUDGET_US je Bild. Sie wirken nur aus der Ferne – eine Etage, die gerade aufgeht, sieht man von nahem.
const LOD_BUDGET_US := 2000   # so teuer muss der Etagenbau im selben Aufruf gewesen sein, damit der Kleinkram einen Takt wartet
var _build_cause := ""
var _lod_queue: Array = []        # [GeometryInstance3D, ...] warten auf ihre Mesh-Stufen (_lod_later)
var _lod_frame := -1
## --- Kiosk-Transit (Etappe 3, final.md E5) ------------------------------------------------------------------------------
## Figur -> Sekunden seit hide_walker: gerade im TRANSIT durch einen Kiosk (unsichtbar hinter der Tür, wie in der Aufzugskabine).
## Der 0,1-s-Takt klassifiziert sie in der Zeit NICHT nach ihrer Lage – sie behält Haus, Ebene und Annex von davor (wer aus dem
## Keller hinaufgeht, hält ihn offen, bis er oben steht); erst enter_level/leave_to setzen sie neu. Bleibt ein Transit hängen
## (Kiosk-Register weg, Fehler), stellt der Takt die Figur nach TRANSIT_TIMEOUT dort wieder hin, wo sie verschwand – nie bleibt
## eine unsichtbare Figur zurück (dieselbe Regel wie bei den Fahrten, _update_rides).
var _transits := {}
const TRANSIT_TIMEOUT := 8.0
## --- Sichtbarer Treppengang (Etappe 3b, Nutzer: „treppe benutzen animation, nicht beamen“) -----------------------------------
## Figur -> {"age": float, "at": Vector3, "entry": Entry|null, "level": int}: läuft gerade SICHTBAR die Kiosktreppe hinunter oder
## hinauf (passages.gd/walker.follow_script_path führen sie). Wie beim versteckten Transit ordnet der 0,1-s-Takt sie NICHT nach der
## Lage ein (sie behält Haus, Ebene und Annex von davor) – aber sie bleibt sichtbar, und es gibt kein Zurücksetzen an die Tür:
## Sie steht ja wirklich dort, wo man sie sieht. "entry"/"level" = Ziel unten (optional): Es wird schon beim Losgehen gebaut und
## aufgeschnitten, damit der Keller offen daliegt, wenn sie unten durch die Tür tritt. "age" zählt nur, solange sie STILLSTEHT
## (at = letzte Lage); nach WALK_TRANSIT_STALL ohne Fortschritt endet der Gang ohne Versetzen (hängengebliebener Aufrufer).
var _walk_transits := {}
const WALK_TRANSIT_STALL := 8.0
const WALK_TRANSIT_MOVE := 0.05   # so weit (m) muss sie sich je Takt bewegen, damit der Gang als fortschreitend gilt
## Figur -> {"ms": int, "target": Vector3}: letzte no_exit-Meldung (Taktbremse, siehe NO_EXIT_EVERY).
var _no_exit_seen := {}
const NO_EXIT_EVERY := 3.0
## KIOSK-AUSGANG UNTEN (Öffnung mit passable = false): Die Wand bleibt zu, davor liegt ein Anlaufrechteck dieser Tiefe (ab der
## Innenkante der Raumnavigation) im Netz der Ebene – ein Klick auf die leuchtende EXIT-Tür führt dorthin (passages.gd), und dort
## steht die Figur auch nach dem Transit (opening_world "inside", so tief hinter der Innenfläche der Wand).
const EXIT_APPROACH_DEPTH := 1.8
const OPENING_SPOT_IN := 1.2

## Ausgang über eine Tür (_ground_map): so nah am Innenpunkt der Tür wechselt die Figur auf die Stadtkarte, und
## so tief hinter der Fassadenebene liegt dieser Punkt (mitten in der Laibung, auf beiden Karten begehbar).
const EXIT_REACH := 1.2
const EXIT_DEPTH := 0.3
## Zweite Stufe des Ausgangs: Punkt DRAUSSEN vor der Tür, den die Figur nach dem Umstieg zuerst anläuft.
## WARUM: Umgestiegen wird schon EXIT_REACH vor der Tür, also mit dem halben Körper noch im Türrahmen. Die
## Stadtkarte legte von dort ihren Weg sofort um das Haus herum – die Figur lief mit der Schulter gegen die
## eigene Fassade und blieb dort stehen (gemessen: ein Lauf von 32 stand 16 s lang 0,6 m neben der Tür an der
## Wand). Mit dem Zwischenziel geht sie erst gerade hinaus, dann erst zum Ziel.
const GATE_OUT := 1.6            # so weit vor der Fassade liegt das Zwischenziel
const GATE_REACH := 1.0          # ab hier gilt es als erreicht
var _exits := {}   # Figur -> {"target": Vector3 (Ziel draußen), "door": Vector3 (Innenpunkt der gewählten Tür)}
var _detail_cooldown: Array[Floor] = []  # Etagen, deren Kleinkram noch die Schonfrist absitzt (DETAIL_GRACE)
var _timer := 0.0
var _door_frame_mesh: ArrayMesh   # Tür samt Rahmen, Leuchtstreifen und Lampe, einmal gebaut (siehe _door_mesh)
var _door_material: ShaderMaterial   # EIN Material für alle Türen (door_plate.gdshader, Zugangsfarbe als Instanzparameter)
var _sealed_bar: Material
var _xray := false
var _xray_roots := {}       # Vector2i (Block) -> Array[Node]: Gebäude-Wurzeln (einmal gesammelt)
var _xray_geometry := {}    # Vector2i -> Array[GeometryInstance3D]: sichtbare Teile je Block (bei Bedarf gesammelt)
var _xray_applied := {}     # Vector2i -> true: Blöcke, die gerade im Röntgen-Zustand sind
## Kamera, um die herum die Röntgen-Ansicht gilt (vision_modes.gd setzt sie)
var xray_camera: Camera3D
## ZIELFERNROHR (2026-11-25), Vertrag §5.1/§8.4: Im Fernrohr gibt es keine Sichtblocker-Gitter (scope_world.gd setzt das beim
## Umschalten im Schwarz der Iris und stellt es beim Austritt zurück). Aus Augenhöhe verdeckt jedes Haus irgendeinen Agenten –
## die Stadt stünde halb als Strichzeichnung da. Wirkt in _update_occluders wie eine fehlende Röntgen-Kamera.
var scope_view := false
var _xray_edges := ShaderMaterial.new()
var _guides := {}   # Entry -> Node3D mit den Etagenplatten des Hauses unter der Maus (erst beim ersten Überfahren gebaut)
var _cover_dirty := false     # ein Möbelstück im Haus unter der Maus ging kaputt: Die Deckung wird neu gezeichnet
var _prop_signal := false


func _init(ctx: BuildContext, navigation: CityNavigation) -> void:
	name = "BuildingInteriors"
	_ctx = ctx
	_navigation = navigation
	# GRENZWÄCHTER DES KELLERBANDS (levels.gd): Die Kellerebenen 28/29 müssen über dem höchsten Dach (MAX_FLOORS) liegen,
	# sonst hielte _level_at ein Dach für einen Keller. BASEMENT_BASE hängt an MAX_FLOORS – das hier fängt nur ab, wer
	# eines der beiden von Hand umstellt.
	if Config.MAX_FLOORS + 1 >= Levels.BASEMENT_BASE:
		push_error("building_interiors: Kellerband %d liegt nicht über MAX_FLOORS %d" % [Levels.BASEMENT_BASE, Config.MAX_FLOORS])
	_xray_edges.shader = XRAY_EDGES
	# Erst nach dem Post-Process zeichnen – der würde durchsichtige Objekte sonst übermalen
	_xray_edges.render_priority = Material.RENDER_PRIORITY_MAX
	set_process(false)  # läuft nur, während die Röntgen-Ansicht umgeschaltet wird bzw. aktiv ist
	# Etagen-Karte: synchron gebaut (kein Worker-Thread, kein Warten), ohne Kantenverbindungen zwischen Regionen –
	# Etagen verschiedener Häuser haben nichts miteinander zu tun
	floor_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(floor_map, InteriorFloors.NAV_GRID)
	NavigationServer3D.map_set_cell_height(floor_map, InteriorFloors.NAV_GRID)
	NavigationServer3D.map_set_use_edge_connections(floor_map, false)
	if NavigationServer3D.has_method("map_set_use_async_iterations"):
		NavigationServer3D.map_set_use_async_iterations(floor_map, false)
	NavigationServer3D.map_set_active(floor_map, true)


## Die Etagen-Karte gehört dem Server – ohne Freigabe meldet Godot beim Beenden ein Leck.
func _exit_tree() -> void:
	if floor_map.is_valid():
		NavigationServer3D.free_rid(floor_map)
		floor_map = RID()
	# Annexe zeigen über "peer" gegenseitig auf ihr Gegenhaus – ein Kreis aus RefCounted, der ohne Auflösung beim Beenden als
	# Leck gemeldet würde. Die Listen selbst bleiben (passages.gd darf beim Abbau noch lesen).
	for entry: Entry in entries:
		for annex: Dictionary in entry.annexes:
			annex["peer"] = null
	_agent_annex.clear()
	_prefetch.clear()
	_transits.clear()
	_walk_transits.clear()
	_no_exit_seen.clear()


## Karte, auf der eine Figur dieser Etage läuft: Erdgeschoss und draußen die Stadt-Karte, darüber die Etagen-Karte.
## Ohne Gebäudebezug; kennt man das Haus, gilt _map_for (gebautes Erdgeschoss liegt auf der Etagenkarte).
func _map_for_level(level: int) -> RID:
	return floor_map if level > 0 else _navigation.get_world_3d().navigation_map


## Karte einer Etage DIESES Hauses: Obergeschosse und ein schon gebautes Erdgeschoss liegen auf der Etagenkarte
## (dort sind die Möbel ausgespart), ein noch nicht gebautes Erdgeschoss und draußen auf der Stadtkarte.
func _map_for(entry: Entry, level: int) -> RID:
	if level > 0 or (level == 0 and entry != null and _has_ground_region(entry)):
		return floor_map
	return _navigation.get_world_3d().navigation_map


func _has_ground_region(entry: Entry) -> bool:
	var storey: Floor = entry.floors.get(0)
	return storey != null and is_instance_valid(storey.region)


## AUSGANG. Liegt das Ziel einer Figur im Erdgeschoss AUSSERHALB des Hauses, führt keine der beiden Karten
## allein dorthin: drinnen die Etagenkarte (Möbel ausgespart, aber keine Straße), draußen die Stadtkarte (Straße,
## aber drinnen nur drei Streifen quer durch alle Möbel). Also erst auf der Etagenkarte zur günstigsten Tür – die
## mit dem kleinsten Umweg zum Ziel – und EXIT_REACH davor auf die Stadtkarte mit dem alten Ziel. Ein neuer
## Befehl unterwegs (anderes Ziel als die Tür) beendet den Umweg.
## Figur ohne laufenden Weg (steht nach Ankunft oder hat nie ein Ziel bekommen): bleibt auf der Etagenkarte.
## NACH DEM UMSTIEG BLEIBT ES DABEI ("out"): Die erste Fassung entschied alle 0,1 s neu – führte der Weg der
## Stadtkarte zu einer anderen Tür, entfernte sich die Figur von der gewählten, bekam einen neuen Umweg dorthin
## und pendelte an der Schwelle hin und her (gemessen: 10 von 14 Ausgängen blieben 1,1–1,4 m vor der Tür stehen).
## Die Tür kommt deshalb auch aus dem Stadtkarten-Weg selbst (_exit_door), nicht aus der Luftlinie.
func _ground_map(walker, nav_agent: NavigationAgent3D, entry: Entry) -> RID:
	var world := _navigation.get_world_3d().navigation_map
	var target := nav_agent.target_position
	var leg: Dictionary = _exits.get(walker, {})
	if not leg.is_empty():
		if target.distance_to(leg["aim"]) > 0.3:
			_exits.erase(walker)   # neuer Befehl seit dem Umweg: der gilt
			leg = {}
		else:
			target = leg["target"]
	var center := entry.body.global_position
	if absf(target.x - center.x) < entry.size.x / 2.0 and absf(target.z - center.z) < entry.size.z / 2.0:
		return floor_map
	# KEINE BENUTZBARE STRASSENTÜR (alle Fronten versiegelt, Etappe 4): NIE auf die Stadtkarte – die führte auf den Streifen
	# geradewegs durch die zugemauerte Wand („stranded“ unten). Die Figur bleibt auf der Etagenkarte; deren Weg endet am Punkt des
	# Erdgeschosses, der dem Ziel draußen am nächsten liegt (an der Wand). Dazu no_exit für das Banner „NO EXIT – USE THE LIFT“.
	if entry.no_street_door:
		_exits.erase(walker)
		_report_no_exit(walker, entry, target, nav_agent.is_navigation_finished())
		return floor_map
	if not leg.is_empty() and bool(leg["out"]):
		# Zweite Stufe: erst durch den Rahmen ins Freie (leg["gate"]), dann erst das eigentliche Ziel
		var gate: Vector3 = leg["gate"]
		var at: Vector3 = walker.global_position
		if leg["aim"] != leg["target"] and (Vector2(at.x - gate.x, at.z - gate.z).length() <= GATE_REACH
				or nav_agent.is_navigation_finished()):
			leg["aim"] = leg["target"]
			nav_agent.target_position = leg["target"]
		return world
	if leg.is_empty() and nav_agent.is_navigation_finished():
		return floor_map
	var p: Vector3 = walker.global_position
	var door: Vector3 = leg["door"] if not leg.is_empty() else _exit_door(entry, p, target, nav_agent.navigation_layers)
	# Kommt die Figur auf der Etagenkarte nicht bis an die Tür (Umweg beendet, Tür zugestellt), steigt sie trotzdem
	# um: Die Stadtkarte führt auf den drei Streifen hinaus, und was dabei im Weg steht, schiebt sie beiseite.
	var stranded := not leg.is_empty() and nav_agent.is_navigation_finished()
	if stranded or Vector2(p.x - door.x, p.z - door.z).length() <= EXIT_REACH:
		var gate := _door_gate(entry, door)
		_exits[walker] = {"target": target, "door": door, "gate": gate, "aim": gate, "out": true}
		nav_agent.target_position = gate
		return world
	if leg.is_empty():
		_exits[walker] = {"target": target, "door": door, "gate": door, "aim": door, "out": false}
		nav_agent.target_position = door
	return floor_map


## no_exit melden (aus _ground_map): höchstens einmal je NO_EXIT_EVERY Sekunden je Figur – und nur, solange sie noch unterwegs
## ist oder seit der letzten Meldung ein anderes Ziel bekam. Wer längst an der Wand steht und sein altes Ziel behält, meldet
## nichts mehr (der Takt fragt alle 0,1 s).
func _report_no_exit(walker, entry: Entry, target: Vector3, finished: bool) -> void:
	var now := Time.get_ticks_msec()
	var last: Dictionary = _no_exit_seen.get(walker, {})
	if not last.is_empty():
		if now - int(last["ms"]) < int(NO_EXIT_EVERY * 1000.0):
			return
		if finished and (last["target"] as Vector3).distance_to(target) <= 0.3:
			return
	elif finished and walker.get("_has_goal") == false:
		return   # nie ein Ziel bekommen: das Vorgabeziel (0, 0, 0) ist kein Wunsch hinaus
	_no_exit_seen[walker] = {"ms": now, "target": target}
	no_exit.emit(walker, entry)


## Zwischenziel draußen vor der Tür, deren Innenpunkt door ist (siehe GATE_OUT). Die Wand wird über die Tür
## gesucht, die am nächsten liegt – aus dem Punkt allein ließe sie sich bei länglichen Häusern nicht ablesen.
func _door_gate(entry: Entry, door: Vector3) -> Vector3:
	var center := entry.body.global_position
	var best := door
	var best_distance := INF
	for one: Dictionary in _doors_of(entry):
		var normal: Vector3 = one["normal"]
		var at := center + normal * (MeshFactory.facade_half_extent(entry.size, normal) - EXIT_DEPTH) 			+ normal.cross(Vector3.UP) * float(one["offset"])
		var distance := Vector2(at.x - door.x, at.z - door.z).length()
		if distance < best_distance:
			best_distance = distance
			best = Vector3(at.x, door.y, at.z) + normal * (GATE_OUT + EXIT_DEPTH)
	return best


## Innenpunkt der Tür, durch die der Weg der STADTKARTE von p nach target das Haus verlässt (Weltkoordinaten, Höhe
## von p) – an dieser Tür steigt die Figur um, und die Stadtkarte führt sie von dort ohne Umkehr hinaus. Findet
## sich kein solcher Weg, die Tür mit dem kleinsten Umweg in Luftlinie.
func _exit_door(entry: Entry, p: Vector3, target: Vector3, layers: int) -> Vector3:
	var center := entry.body.global_position
	var cross := Vector3.INF
	var route := Walker.jam_path(_navigation.get_world_3d().navigation_map, p, target, layers)
	for q in route:
		if absf(q.x - center.x) >= entry.size.x / 2.0 or absf(q.z - center.z) >= entry.size.z / 2.0:
			cross = q
			break
	var best := Vector3.INF
	var best_cost := INF
	for door: Dictionary in _doors_of(entry):
		var normal: Vector3 = door["normal"]
		var at := center + normal * (MeshFactory.facade_half_extent(entry.size, normal) - EXIT_DEPTH) \
			+ normal.cross(Vector3.UP) * float(door["offset"])
		at.y = p.y
		var cost := Vector2(at.x - p.x, at.z - p.z).length() + Vector2(target.x - at.x, target.z - at.z).length()
		if cross != Vector3.INF:
			cost = Vector2(at.x - cross.x, at.z - cross.z).length()
		if cost < best_cost:
			best_cost = cost
			best = at
	return best


## Türdurchgänge des Erdgeschosses als begehbare Rechtecke (lokal): von der Innenkante der Navigation bis vor die
## Fassade, so breit wie die Durchgänge der Stadtkarte (_build_door_passage). Mit ihnen beginnt die Etagenkarte
## an jeder Tür, und wer dort umsteigt, steht auf beiden Karten.
func _door_nav_rects(entry: Entry) -> Array:
	var result: Array = []
	for door: Dictionary in _doors_of(entry):
		var normal: Vector3 = door["normal"]
		var a := MeshFactory.side_half_length(entry.size, normal) - Config.WALL_THICKNESS - NAV_INSET
		var corridor := DOOR_CORRIDOR
		if a <= corridor:
			continue
		var face := MeshFactory.facade_half_extent(entry.size, normal)
		var inner := face - Config.WALL_THICKNESS - NAV_INSET
		var outer := face + NAV_INSET
		var t := clampf(float(door["offset"]), -a + corridor, a - corridor)
		result.append(InteriorFloors.rect_along(normal, t, corridor, (inner + outer) / 2.0, (outer - inner) / 2.0))
	return result


## Figur auf die Karte ihrer Etage setzen, falls sie noch auf der falschen läuft (Aufzug, Einsturz, Displacertron).
## entry = das Haus, in dem sie steht (null = unbekannt oder draußen): Im gebauten Erdgeschoss entscheidet
## _ground_map zwischen Etagenkarte und Ausgang.
func _sync_walker_map(walker, level: int, entry: Entry = null) -> void:
	var nav_agent: NavigationAgent3D = walker.get("nav_agent")
	if nav_agent == null:
		return
	var wanted := _map_for_level(level)
	if level == 0 and entry != null and _has_ground_region(entry):
		wanted = _ground_map(walker, nav_agent, entry)
	elif _exits.has(walker):
		# nicht mehr im Erdgeschoss (draußen, im Aufzug): Der Umweg ist erledigt, das alte Ziel gilt wieder
		var leg: Dictionary = _exits[walker]
		if nav_agent.target_position.distance_to(leg["aim"]) < 0.3 and leg["aim"] != leg["target"]:
			nav_agent.target_position = leg["target"]
		_exits.erase(walker)
	if nav_agent.get_navigation_map() != wanted:
		nav_agent.set_navigation_map(wanted)
	# Ausweich-Layer der Etage (siehe _register_furniture): Erdgeschoss und Straße = 1, die Vorgabe aller Figuren.
	var layer := 1 << mini(maxi(level, 0), 31)
	if nav_agent.avoidance_layers != layer:
		nav_agent.avoidance_layers = layer
		nav_agent.avoidance_mask = layer


## Diese Figuren (die Agenten) lösen das Aufschneiden der Gebäude aus.
func watch(agents: Array) -> void:
	_agents = agents


## Wird diese Figur beobachtet (Agent, Fahnder, Bewohner)? Ohne Typprüfung – siehe _finish_ride.
func _is_watched(walker) -> bool:
	for agent in _agents:
		if agent == walker:
			return true
	return _extra.has(walker)


## Gebäude (Entry), in dem eine beobachtete Figur (Agent, Fahnder) gerade steht – sonst null.
func building_of(walker: Node3D) -> Entry:
	return _agent_buildings.get(walker)


## Alle beobachteten Figuren, die gerade in DIESEM Haus stehen (jede Etage, auch Dach, auch Tote): Agenten, Bewohner,
## Gewimmel, Gefolge, Missionsfiguren, Fahnder. Für cyber_labs.gd (Nutzer 2026-10-12: „Wissenschaftler im Gebäude“) –
## das offene Inventar fragt viermal je Sekunde. Ein Durchlauf über die angemeldeten Figuren (einige Dutzend), nicht über
## alle Passanten; Haus und Etage führt der 0,1-s-Takt ohnehin (_level_at, Grundriss plus Höhenband).
func walkers_in(entry: Entry) -> Array:
	var result: Array = []
	if entry == null:
		return result
	for walker: Variant in _agent_buildings.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if _agent_buildings[walker] == entry and is_instance_valid(walker):
			result.append(walker)
	return result


## Liegt der Punkt (waagerecht) im Grundriss eines Hauses? Dann die Außenrichtung der nächsten Wand (±X oder
## ±Z), sonst Vector3.ZERO. Für Figuren ohne Navigation – den Psycho-Irrlauf (walker._psycho_step), der Passanten
## nicht durch eine Tür ins Haus rennen lassen darf. Nur die Häuser des eigenen Blocks, also billig.
func footprint_normal(p: Vector3) -> Vector3:
	var bucket: Variant = _by_cell.get(_cell_of(p))   # ohne Vorgabe []: die baute je Aufruf ein neues Array (npc_tactics fragt oft)
	if bucket == null:
		return Vector3.ZERO
	for entry: Entry in bucket:
		if not is_instance_valid(entry.body):
			continue
		var rel := p - entry.body.global_position
		var gap_x := entry.size.x / 2.0 - absf(rel.x)
		var gap_z := entry.size.z / 2.0 - absf(rel.z)
		if gap_x > 0.0 and gap_z > 0.0:
			if gap_x < gap_z:
				return Vector3(1.0 if rel.x >= 0.0 else -1.0, 0.0, 0.0)
			return Vector3(0.0, 0.0, 1.0 if rel.z >= 0.0 else -1.0)
	return Vector3.ZERO


## Grundrisse der Häuser um p für die Deckungssuche der NPCs (npc_tactics.gd: Hausecken). Hängt je Haus
## [Mitte: Vector3 (Welt, y = Unterkante), halbe Maße x/z: Vector2, Gierwinkel: float] an out an – out wird NICHT geleert.
## Gesucht über den Blockindex _by_cell (nur die Blöcke, die der Umkreis FOOTPRINT_REACH berührt), jedes Haus höchstens
## einmal (große Häuser stehen in mehreren Blöcken; entdoppelt über Entry.near_stamp statt eines Wörterbuchs) und nur,
## wenn sein Grundriss höchstens reach (waagerecht, Vorgabe FOOTPRINT_REACH) von p entfernt liegt.
func footprints_near(p: Vector3, out: Array, reach: float = FOOTPRINT_REACH) -> void:
	_near_serial += 1
	var low := _cell_of(p - Vector3(reach, 0.0, reach))
	var high := _cell_of(p + Vector3(reach, 0.0, reach))
	for cx in range(low.x, high.x + 1):
		for cz in range(low.y, high.y + 1):
			var bucket: Variant = _by_cell.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for entry: Entry in bucket:
				if entry.near_stamp == _near_serial:
					continue
				entry.near_stamp = _near_serial
				if not is_instance_valid(entry.body):
					continue
				var center := entry.body.global_position
				var yaw := entry.body.global_rotation.y
				var rel := p - center
				if absf(yaw) > 0.0001:
					rel = rel.rotated(Vector3.UP, -yaw)  # in die Achsen des Hauses
				var half := Vector2(entry.size.x / 2.0, entry.size.z / 2.0)
				var gap_x := maxf(absf(rel.x) - half.x, 0.0)
				var gap_z := maxf(absf(rel.z) - half.y, 0.0)
				if gap_x * gap_x + gap_z * gap_z > reach * reach:
					continue
				out.append([center, half, yaw])


## Etage, auf der eine beobachtete Figur steht (0 = Erdgeschoss); -1 = draußen. Während einer Aufzugsfahrt
## zählt sie schon als auf der Zieletage.
func floor_of(walker) -> int:
	return _agent_floors.get(walker, -1)


## Etage einer Figur für Kampf und Sicht (combat.gd, npc_combat.gd): -1 = draußen, 0 = Erdgeschoss,
## 1 .. floor_count-1 = Obergeschoss, floor_count = DACH. Derselbe Wert wie floor_of() – nur unter dem Namen,
## unter dem die Kampfseite ihn erwartet.
func level_of(walker) -> int:
	return _agent_floors.get(walker, -1)


## Wählbare Etagen eines Hauses inklusive Erdgeschoss – beim Dachzugang eine mehr, denn das Dach ist die
## oberste wählbare "Etage" (Nummer floor_count).
func selectable_floors(entry: Entry) -> int:
	return entry.floor_count + (1 if entry.rooftop else 0)


## Nummer des Dachs in diesem Haus, -1 ohne Dachzugang. Immer gleich floor_count.
func rooftop_level(entry: Entry) -> int:
	return entry.floor_count if entry.rooftop else -1


## Steht die Figur auf einem Dach? Dann ist sie im Freien: weithin sichtbar, mit freiem Schussfeld auf die
## Straße – und von unten zu treffen, sobald sie an die Brüstung tritt.
func is_rooftop(walker) -> bool:
	var entry: Entry = _agent_buildings.get(walker)
	if entry == null or not entry.rooftop:
		return false
	return int(_agent_floors.get(walker, -1)) == entry.floor_count   # "==": Keller (28/29) sind kein Dach


## Höhe des Fußbodens, auf dem eine Figur steht, über dem Gehweg – 0 draußen und im Erdgeschoss. main.gd
## setzt damit den Kamera-Pivot: Für das Dach reicht die Etagennummer nicht, es liegt nicht im Etagenraster.
func level_height(walker) -> float:
	var entry: Entry = _agent_buildings.get(walker)
	if entry == null or not is_instance_valid(entry.body):
		return 0.0
	var level: int = _agent_floors.get(walker, 0)
	if level <= 0:
		return 0.0
	return _floor_world_y(entry, level) - (entry.body.global_position.y - entry.size.y / 2.0)


## Fährt diese Figur gerade Aufzug?
func is_riding(walker) -> bool:
	return _rides.has(walker)


## Sieht observer (null = draußen, z. B. Streifenwagen) die Figur target? Von draußen erkennt man jemanden im
## dunklen Innenraum nur aus der Nähe (durch Tür oder Fenster), im selben Gebäude normal.
## Auf dem DACH gilt das nicht: Dort steht niemand im dunklen Innenraum, sondern im Freien gegen den Himmel –
## und genau darum geht es: Wer hochsteigt, gewinnt Sicht und wird selbst gesehen.
## UNTER DER ERDE gilt die 7-m-Regel nicht (durch Boden und Kellerdecke sieht niemand, auch nicht aus der Nähe): Steht das
## Ziel ODER der Beobachter im Keller, sehen sie sich nur im selben Raum (shares_space: gleiches Haus, gleiche Ebene) –
## ein Beobachter null (Streifenwagen, Drohne, Kampf ohne Beobachter) sieht niemanden im Keller.
func visible_inside(target: Node3D, observer: Node3D, distance: float) -> bool:
	var target_level := int(_agent_floors.get(target, Levels.OUTSIDE))
	var observer_level := int(_agent_floors.get(observer, Levels.OUTSIDE)) if observer != null else Levels.OUTSIDE
	if Levels.is_basement(target_level) or Levels.is_basement(observer_level):
		return observer != null and shares_space(target, observer)
	var inside: Entry = _agent_buildings.get(target)
	if inside == null or distance <= Config.INDOOR_SIGHT:
		return true
	# AUF EINER BRÜCKE steht man im Freien wie auf dem Dach (die Hälfte gehört nur buchhalterisch zum Haus, siehe add_annex).
	# Ohne Vorgabe-{} gefragt: visible_inside läuft für jeden Sichttest, ein Literal baute je Aufruf ein neues Wörterbuch.
	var annex: Variant = _agent_annex.get(target)
	if annex is Dictionary and String((annex as Dictionary).get("kind", "")) == "bridge":
		return true
	if inside.rooftop and target_level == inside.floor_count:   # "==": Keller (28/29) sind kein Dach
		return true
	return observer != null and _agent_buildings.get(observer) == inside


## Zusätzliche Figur (z. B. Polizist eines Fahndungstrupps), die Gebäude beim Betreten öffnet.
func watch_extra(walker: Node3D) -> void:
	if not _extra.has(walker):
		_extra.append(walker)


func unwatch(walker: Node3D) -> void:
	_extra.erase(walker)
	_exits.erase(walker)
	_no_exit_seen.erase(walker)
	_agent_buildings.erase(walker)
	_agent_floors.erase(walker)
	_agent_annex.erase(walker)
	# eine laufende Fahrt läuft zu Ende: sie stellt die Figur sichtbar auf die Zieletage


## BEWOHNER einer Etage anmelden (floor_life.gd, floor_crowd.gd): wie watch_extra, aber die Figur ENTSTEHT
## im Haus und geht nicht durch die Tür. Zwei Unterschiede, beide aus demselben Grund:
##   - kein door_passed. Mit watch_extra fand der 0,1-s-Takt jeden frisch eingezogenen Bewohner "neu im
##     Haus" und meldete ihn als Türdurchgang – main.gd spielt darauf das Türgeräusch. Bei 14 Leuten, die auf
##     einer Etage erscheinen, wären das 14 Türen in einer halben Sekunde.
##   - Karte und Ausweich-Layer der Etage SOFORT statt im nächsten Takt: Das erste Laufziel wird gleich nach
##     dem Anlegen gesetzt, und bis zum Takt rechnete der Agent seinen Weg auf der Stadt-Karte, auf der im
##     Obergeschoss kein Polygon liegt.
## Abgemeldet wird wie bei watch_extra von selbst, sobald die Figur freigegeben ist (_physics_process).
## HALT FÜR FIGUREN OHNE ZIEL (Nutzer 2026-10-12: „Die Wissenschaftler laufen die ganze Zeit gegen Wände“): Wer hier frisch
## angelegt wird und noch NIE ein Laufziel bekam (walker._has_goal – crowd_spawner.spawn_unit und floor_crowd.build_staff
## setzen keins), hat im NavigationAgent das Vorgabeziel (0, 0, 0). Bisher war das harmlos, bis _sync_walker_map die Karte
## umstellte: Der Kartenwechsel fordert einen neuen Weg an, der Weg zum Weltursprung führt auf der Etagenkarte nirgends hin,
## und walker lief DRINNEN die Luftlinie (_direct) – gemessen im Testlabor: beide Wissenschaftler liefen sofort Richtung
## (0, 0, 0), einer stand danach dauerhaft mit dem Gesicht an der Wand (Tempo 0, _direct an), der andere ging durch die Tür
## hinaus und war für das Labor verloren. Dasselbe traf Bewohner und Missionswachen in Häusern. Ein Halt an der eigenen
## Stelle, NACH dem Kartenwechsel (die Zielhöhe zählt dann auf der Etagenkarte) – wer schon ein Ziel hat, bleibt unberührt.
func watch_resident(walker: Node3D, entry: Entry, level: int) -> void:
	watch_extra(walker)
	_agent_buildings[walker] = entry
	_agent_floors[walker] = level
	_sync_walker_map(walker, level, entry)
	if walker.get("_has_goal") == false and walker.has_method("move_to"):
		walker.move_to(walker.global_position)


## Macht das Erdgeschoss eines Gebäudes begehbar: Kollision auf Wände + Obergeschosse umbauen,
## Navigation für Innenraum und Tür anlegen, bei Hochhäusern den Fahrstuhl festlegen.
## door_offset = Position der Tür entlang der Fassade.
## public = jeder darf hinein (Laden, Wahrzeichen); sonst ist es Privatbesitz und das Betreten ein Verbrechen.
## roof_access = der Stadtbau wünscht sich für dieses Haus einen Aufzug bis aufs Dach (building_builder.gd).
## Nur ein Wunsch: Ohne Aufzug gibt es kein Dach. Wahrzeichen (landmark_kit.gd) fragen ihn nie – auf ihren
## Dächern stehen angehängte Aufbauten (link()), die wir hier gar nicht sehen könnten.
##   type_key: Bautyp aus building_types.gd (leer = gewöhnliches Haus). Er gewichtet, welche Nutzung
##             eine Etage bekommt – damit ist ein Kaufhaus innen ein Kaufhaus und nicht ein Gemisch.
##   extra_doors: weitere begehbare Fronten großer Häuser, je {"normal": Vector3, "offset": float}. Ein
##             blockgroßes Kaufhaus mit EINER Tür an 53 m Front war der Grund („warum nur ein Eingang?“).
##   roof_planned: das Dach wurde im Stadtbau frei gehalten (volles Deckprogramm); false = schlankes Dach
##             über den stehenden Aufbauten.
##   roof_spec: ROOF SPEC eines Wahrzeichens (landmark_kit.make_enterable, Schlüssel dort beschrieben). Leer = gewöhnliches
##             Haus. Mit Spec gibt es IMMER ein begehbares Dach: Lift im Liftrahmen der Spec (auch als Kiosk in einer
##             eingeschossigen Halle), Dach auf spec.y statt auf der Dachplatte, eigene Navigation ohne deck_blockers.
##   basements: Kellergeschosse (0 .. Levels.MAX_BASEMENTS, wird geklemmt) – der Stadtbau würfelt sie
##             (underground_plan.basement_levels). Erreichbar nur per Aufzug (final.md E3): Ein Haus mit Keller bekommt
##             auch eingeschossig einen Lift (_choose_lift); passt keine Liftwand, bleibt es ohne Keller.
##             KEINE KELLER für Wahrzeichen (ROOF SPEC – ihre Sockel haben eigene Shader und würden nicht aufgeschnitten)
##             und für Cyber Labs (surgery_crew._go_home rechnet die Ebene aus der Höhe: level + dy / 3).
##   sealed:   VERSIEGELTE FRONTEN (Etappe 4, Nutzer: „Gebäudeeingänge entfernen, sodass manche Gebäude nur durch Tunnel zu
##             erreichen sind“) – Welt-Achsnormalen wie door_normal; jede Tür an einer davon ist zugemauert. EINE Form für „alle“:
##             [Vector3.ZERO] (UndergroundPlan.sealed_for liefert genau das). Leer = wie bisher, das Haus bleibt bitgleich.
##             Entschieden wird HIER, vor dem Bake: Eine versiegelte Tür bekommt kein Türpolygon auf der Stadtkarte (die Karte
##             wird nach bake() nie mehr geändert), keine Lücke in der Wandkollision, keine Plakette. Die erste OFFENE Tür rückt
##             als Haustür nach vorn (door_normal/door_offset), extra_doors behält nur offene – siehe Entry.sealed_fronts.
func register(body: StaticBody3D, size: Vector3, door_normal: Vector3, door_offset: float, public := false,
		roof_access := false, type_key := "", extra_doors: Array = [], roof_planned := true, roof_spec: Dictionary = {},
		basements := 0, sealed: Array = []) -> void:
	var entry := Entry.new()
	entry.body = body
	entry.size = size
	entry.door_normal = door_normal
	entry.door_offset = door_offset
	entry.sealed_fronts = _sealed_fronts(sealed)
	entry.public = public
	entry.type_key = type_key
	# VOR _choose_lift: Ein Haus mit Keller braucht einen Aufzug. Kein Würfel hier – die Zahl kommt fertig vom Stadtbau.
	entry.basement_count = clampi(basements, 0, Levels.MAX_BASEMENTS)
	if not roof_spec.is_empty() or type_key == InteriorKit.LAB_TYPE:
		entry.basement_count = 0
	if not roof_spec.is_empty():
		entry.roof_spec = roof_spec
		entry.roof_y = float(roof_spec.get("y", size.y + Rooftop.DECK_HEIGHT))
	entry.district = Districts.at_position(body.global_position)
	entries.append(entry)
	_by_body[body] = entry
	# in allen Blöcken eintragen, die der Grundriss berührt (Wahrzeichen auf Superblöcken liegen auf Blockgrenzen)
	var half := Vector3(size.x / 2.0, 0.0, size.z / 2.0)
	var low := _cell_of(body.position - half)
	var high := _cell_of(body.position + half)
	for cx in range(low.x, high.x + 1):
		for cz in range(low.y, high.y + 1):
			var key := Vector2i(cx, cz)
			if not _by_cell.has(key):
				_by_cell[key] = []
			_by_cell[key].append(entry)
	# Weitere Eingänge VOR der Kollision eintragen: Die Außenwand bekommt an jedem eine Lücke. Vorher kannte sie
	# nur die Haupttür – gemessen führten 279 von 289 Zusatzdurchgängen der Navigation gegen eine massive Wand.
	# Eingepasst wie die Hausstür (building_builder: walkable_door), sonst läge die Lücke halb in der Ecke.
	# (Steht seit Etappe 4 VOR _choose_lift: Die Versiegelung unten kann die Haustür tauschen, und der Aufzug sucht seine Wand
	# neben der Haustür. Die Liste hängt nur an size – ohne Versiegelung ändert die neue Reihenfolge nichts.)
	for door in extra_doors:
		var normal: Vector3 = door["normal"]
		var half_side := MeshFactory.side_half_length(size, normal)
		if half_side * 2.0 < Config.DOOR_WIDTH + 1.4 or MeshFactory.facade_half_extent(size, normal) * 2.0 < 2.5:
			continue
		var limit := half_side - Config.DOOR_WIDTH / 2.0 - Config.WALL_THICKNESS
		entry.extra_doors.append({"normal": normal, "offset": clampf(float(door["offset"]), -limit, limit)})
	if not entry.sealed_fronts.is_empty():
		_seal_doors(entry)
	_choose_lift(entry)
	if entry.roof_spec.is_empty():
		entry.rooftop = roof_access and entry.floor_count > 1 and not entry.lift.is_empty()
		entry.roof_lean = entry.rooftop and not roof_planned
	else:
		entry.rooftop = not entry.lift.is_empty()   # Wahrzeichen: Dach immer, auch über einer eingeschossigen Halle
	_build_collision(entry)
	# entry.door_* statt der Parameter: nach einer Versiegelung ist die Haustür womöglich eine andere (_seal_doors) – ohne
	# Versiegelung sind beide gleich. Alle Türen zu: Innenstreifen ja (Ankunft per Aufzug rastet darauf ein), Türpolygon nein.
	_build_navigation(body.get_instance_id(), body.position, size, entry.door_normal, entry.door_offset,
		not entry.no_street_door)
	if not entry.no_street_door:
		_add_door_sign(entry)
	for door: Dictionary in entry.extra_doors:
		var normal: Vector3 = door["normal"]
		var offset: float = door["offset"]
		_build_door_passage(body.position, size, normal, offset)
		entry.extra_signs.append(_door_sign_at(entry, normal, offset))


## ==============================================================================
##  VERSIEGELTE EINGÄNGE (Etappe 4)
## ==============================================================================
## Ein Haus kann Straßentüren verlieren (Editor: einzelne Fronten oder alle; Rasterstadt: wenige Tresore, die schon an einem
## Tunnel hängen – UndergroundPlan.sealed_for). Dann gilt:
##   - keine Lücke in der Erdgeschosswand (Kollision), kein Türpolygon/Türdurchgang auf der Stadtkarte – entschieden in register,
##     also VOR dem Bake (nach bake() wird die Weltkarte nie mehr geändert), keine Türplakette, kein Türstreifen im Etagennetz,
##     keine Türspur, kein Freihaltepunkt für Werbesäulen (door_spots_by_block),
##   - _exit_door/_ground_map wählen nur offene Türen; ohne jede offene Tür bleibt die Figur auf der Etagenkarte (no_exit),
##   - Rettung bei Einsturz/put_outside darf weiter die (versiegelte) Haustür als Absetzpunkt draußen nehmen – das ist ein
##     Versetzen, kein Weg durch die Wand.

## sealed aus register in die gespeicherte Form: Welt-Achsnormalen (auf die Hausachse gerundet, ohne Doppel); Vector3.ZERO (oder,
## nachsichtig, der Text "all") darin = alle vier Fronten.
static func _sealed_fronts(sealed: Array) -> Array:
	var fronts: Array = []
	for raw: Variant in sealed:
		if (raw is String and String(raw) == "all") or (raw is Vector3 and (raw as Vector3).length_squared() < 0.0001):
			return SIDES.duplicate()
		if not raw is Vector3:
			continue
		var v: Vector3 = raw
		var axis := Vector3(signf(v.x), 0.0, 0.0) if absf(v.x) >= absf(v.z) else Vector3(0.0, 0.0, signf(v.z))
		if not fronts.has(axis):
			fronts.append(axis)
	return fronts


## Türen an versiegelten Fronten aus door_normal/extra_doors nehmen (in register, VOR _choose_lift und allem Bauen): die erste
## offene Tür (Haustür vor den Zusatztüren) wird Haustür, die übrigen offenen bleiben Zusatztüren. Keine offene übrig: Haustür
## bleibt stehen, no_street_door = true (der Baukasten braucht eine Türseite; _doors_of liefert dann keine).
func _seal_doors(entry: Entry) -> void:
	var open: Array = []
	var shut: Array = []
	var all: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
	all.append_array(entry.extra_doors)
	for door: Dictionary in all:
		if is_sealed(entry, door["normal"]):
			shut.append(door)
		else:
			open.append(door)
	entry.sealed_doors = shut
	if shut.is_empty():
		return
	if open.is_empty():
		entry.no_street_door = true
		entry.extra_doors = []
		return
	entry.door_normal = open[0]["normal"]
	entry.door_offset = float(open[0]["offset"])
	entry.extra_doors = open.slice(1)


## Ist die Front normal (Welt-Achsnormale wie door_normal) dieses Hauses versiegelt?
func is_sealed(entry: Entry, normal: Vector3) -> bool:
	if entry == null:
		return false
	for front: Vector3 in entry.sealed_fronts:
		if front.dot(normal) > 0.9:
			return true
	return false


## Hat das Haus KEINE benutzbare Straßentür mehr (jede Tür liegt an einer versiegelten Front)? Leser von door_normal (Razzien,
## Bewohner, Zentralen, Passanten vor der Tür) fragen das: Dann ist die Haustür in door_normal zugemauert.
func all_sealed(entry: Entry) -> bool:
	return entry != null and entry.no_street_door


## Kommt man überhaupt hinein? Eine offene Straßentür ODER ein Durchgang dieses Hauses: Tunnel-/Brückenhälfte (annexes) oder eine
## Öffnung auf irgendeiner Ebene (Tunnelmund, Brückentür, Kiosk-Ausgang unten). Gültig, sobald passages.gd seine Durchgänge
## eingetragen hat (nach dem Häuserbau). Editor: Warnung „UNREACHABLE“, wenn ein Haus versiegelt ist und das hier false liefert.
func has_way_in(entry: Entry) -> bool:
	if entry == null:
		return false
	if not entry.no_street_door or not entry.annexes.is_empty():
		return true
	for list: Array in entry.openings.values():
		if not list.is_empty():
			return true
	return false


## Die BENUTZBAREN Straßentüren ({"normal", "offset"}, Haustür zuerst) – für Konsumenten statt „door_normal + extra_doors“
## (seit _seal_doors sind beide schon gefiltert, nur bei all_sealed steht in door_normal eine zugemauerte Tür). Kopie.
func street_doors(entry: Entry) -> Array:
	return [] if entry == null else _doors_of(entry).duplicate(true)


## ALLE Türen eines Hauses für Editor und Fassade: {"normal", "offset", "sealed": bool, "point": Vector3 (Weltpunkt auf der
## Fassade, y = Unterkante des Hauses)} – erst die offenen (Haustür zuerst), dann die zugemauerten.
func door_list(entry: Entry) -> Array:
	var result: Array = []
	if entry == null or not is_instance_valid(entry.body):
		return result
	var center := entry.body.global_position
	var base_y := center.y - entry.size.y / 2.0
	for pair: Array in [[_doors_of(entry), false], [entry.sealed_doors, true]]:
		for door: Dictionary in pair[0]:
			var n: Vector3 = door["normal"]
			var p := center + n * MeshFactory.facade_half_extent(entry.size, n) + n.cross(Vector3.UP) * float(door["offset"])
			result.append({"normal": n, "offset": float(door["offset"]), "sealed": bool(pair[1]),
				"point": Vector3(p.x, base_y, p.z)})
	return result


## Besitz nachträglich ändern – die Zentralen der Fraktionen (faction_squads.gd) suchen sich ihr Gebäude erst,
## wenn die Stadt schon steht. Die Türplakette färbt sich dabei mit um, sonst lüde ein grünes Licht in die
## Polizeizentrale ein.
func set_ownership(entry: Entry, is_public: bool, faction := "") -> void:
	entry.public = is_public
	entry.faction = faction
	if entry.door_sign != null and is_instance_valid(entry.door_sign):
		_apply_door_materials(entry.door_sign, is_public)
	# Die Rahmen der weiteren Eingänge gehören zum selben Haus – sonst leuchtete die Polizeizentrale an der Nebentür grün
	for extra: MeshInstance3D in entry.extra_signs:
		if is_instance_valid(extra):
			_apply_door_materials(extra, is_public)
	# STROMNETZ: Im Haus ohne Strom bleibt auch die neu gefärbte Plakette dunkel – power_grid.gd merkt sich die neue Farbe für
	# die Rückkehr des Stroms (sonst leuchtete die frisch gegründete Zentrale an der Tür, während alles andere schwarz ist).
	if not PowerGrid.has_power(entry):
		var plates: Array = [entry.door_sign]
		plates.append_array(entry.extra_signs)
		PowerGrid.darken_now(plates)


## Leuchtplakette über der Tür. Sie hängt am Gebäudekörper, damit sie beim Aufschneiden mit durchsichtig wird.
## Kein Licht, kein Schatten, ein geteiltes Mesh und zwei geteilte Materialien: Bei mehreren hundert begehbaren
## Gebäuden kostet das genau zwei Draw Calls.
func _add_door_sign(entry: Entry) -> void:
	entry.door_sign = _door_sign_at(entry, entry.door_normal, entry.door_offset)


## Plakette über einer Tür an Wand normal, Lage offset (Zusatztüren großer Häuser nutzen dasselbe).
func _door_sign_at(entry: Entry, normal: Vector3, offset: float) -> MeshInstance3D:
	var tangent := normal.cross(Vector3.UP)
	# Ursprung des Meshes: Türmitte auf der Fassade in Höhe der Unterkante; Rahmen und Lampe stehen darin an ihrem Platz
	var pos := normal * MeshFactory.facade_half_extent(entry.size, normal) + tangent * offset \
		+ Vector3(0.0, -entry.size.y / 2.0, 0.0)
	var plate := MeshFactory.instance(_door_mesh(), null, pos, false)
	_apply_door_materials(plate, entry.public)
	plate.rotation.y = atan2(normal.x, normal.z)  # lokales +Z zeigt nach draußen – dasselbe Mesh für alle vier Seiten
	entry.body.add_child(plate)
	return plate


## EIN Shader für alle Türen (door_plate.gdshader); die Zugangsfarbe ist ein Instanzparameter – keine Materialien je Farbe.
func _apply_door_materials(plate: MeshInstance3D, is_public: bool) -> void:
	if _door_material == null:
		_door_material = ShaderMaterial.new()
		_door_material.shader = DOOR_PLATE_SHADER
	plate.material_override = _door_material
	plate.set_instance_shader_parameter("access_color", Config.PUBLIC_DOOR_COLOR if is_public else Config.PRIVATE_DOOR_COLOR)


## TÜR (Nutzer 2026-10-28: „die Türen sind echt hässlich“ – vorher leuchteten Rahmen und Türfläche flächig in der Zugangsfarbe):
## dunkler Metallrahmen (Pfosten, Sturz, Schwelle), innen am Rahmen ein schmaler Leuchtstreifen in der Zugangsfarbe, zweiflügeliges
## Türblatt (Glas, Trittblech, Drückerstange – door_plate.gdshader über UV) und die Lampe darüber. Ein Mesh, eine Fläche; der Teil
## steht in COLOR.r (0 Rahmen, .25 Streifen, .5 Türblatt, .75 Lampe). Lokal: x entlang der Fassade, y von der Unterkante des Hauses
## nach oben, +z nach draußen.
func _door_mesh() -> ArrayMesh:
	if _door_frame_mesh != null:
		return _door_frame_mesh
	var post := DOOR_FRAME_POST
	var open := Config.DOOR_WIDTH
	var h := DOOR_FRAME_HEIGHT
	var d := DOOR_FRAME_DEPTH
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rahmen: Pfosten, Sturz (etwas kräftiger, mit Tropfkante), Schwelle
	_door_box(st, Vector3(post, h, d), Vector3(-(open + post) / 2.0, h / 2.0, d / 2.0), 0.0)
	_door_box(st, Vector3(post, h, d), Vector3((open + post) / 2.0, h / 2.0, d / 2.0), 0.0)
	_door_box(st, Vector3(open + post * 2.0, post * 1.4, d + 0.04), Vector3(0.0, h + post * 0.7, (d + 0.04) / 2.0), 0.0)
	_door_box(st, Vector3(open + post * 2.0, 0.05, d + 0.08), Vector3(0.0, 0.025, (d + 0.08) / 2.0), 0.0)
	# Leuchtstreifen innen am Rahmen (links, rechts, oben), knapp vor der Rahmenfront
	var sw := DOOR_STRIP_WIDTH
	var sx := open / 2.0 - sw / 2.0 + 0.005
	_door_box(st, Vector3(sw, h - 0.06, 0.02), Vector3(-sx, h / 2.0 + 0.03, d + 0.002), 0.25)
	_door_box(st, Vector3(sw, h - 0.06, 0.02), Vector3(sx, h / 2.0 + 0.03, d + 0.002), 0.25)
	_door_box(st, Vector3(open, sw, 0.02), Vector3(0.0, h - sw / 2.0, d + 0.002), 0.25)
	# Türblatt: Vorderseite bei 0,115 m (5 mm vor der Türplatte des Eingangs), UV 0..1 quer und hoch
	var z := 0.115
	var corners := [Vector3(-open / 2.0, 0.05, z), Vector3(open / 2.0, 0.05, z), Vector3(open / 2.0, h, z), Vector3(-open / 2.0, h, z)]
	var uvs := [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(0.5, 0.0, 0.0))
		st.set_normal(Vector3.BACK)
		st.set_uv(uvs[k])
		st.add_vertex(corners[k])
	# Lampe über der Markise (siehe SIGN_HEIGHT)
	_door_box(st, SIGN_SIZE, Vector3(0.0, SIGN_HEIGHT, SIGN_SIZE.z), 0.75)
	_door_frame_mesh = st.commit()
	return _door_frame_mesh


## Querbalken einer zugemauerten Tür: gedämpftes Rot (wie früher die private Türfläche)
func _sealed_bar_material() -> Material:
	if _sealed_bar == null:
		_sealed_bar = _ctx.materials.emissive(Config.PRIVATE_DOOR_COLOR, 0.8)
	return _sealed_bar


## Quader mit Normalen und Teil-Kennung (COLOR.r) in den Tür-Mesh
static func _door_box(st: SurfaceTool, size: Vector3, center: Vector3, part: float) -> void:
	var hs := size / 2.0
	var faces := [[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK]]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = (f[1] as Vector3) * hs
		var v: Vector3 = (f[2] as Vector3) * hs
		var o := center + n * hs
		var quad := [o - u - v, o + u - v, o + u + v, o - u + v]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(part, 0.0, 0.0))
			st.set_normal(n)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(quad[k])


## Weiteres Gebäude, das zusammen mit body ausgeblendet wird (z. B. Turm auf dem Sockel).
func link(body: Node3D, other: Node3D) -> void:
	for entry in entries:
		if entry.body == body:
			entry.linked.append(other)
			_linked_owner[other] = entry
			return


## Eingestürztes Gebäude vergessen. rescue = true (Vorgabe; Editor, freie Karte, Strukturen): laufende Aufzugsfahrten abbrechen
## und die Figuren aus den Obergeschossen holen – beide kommen vor der Tür auf dem Gehweg heraus (_outside_spot). Wer oben bliebe, stünde auf einer Bodenplatte,
## die mit dem Haus versinkt, und läge nach dem Verschütten (destruction._crush) in 6 oder 9 m Höhe in der Luft:
## Liegende kennen keine Schwerkraft (walker._physics_process). Gemessen vor dieser Regel: beide Agenten tot bei
## y = 6,10 über dem Schutt. Danach Etagenmodelle samt Navigationsregionen entfernen, Einblendung beenden, nicht
## mehr aufschneiden oder in der Röntgen-Ansicht umschalten. Die Kollisionsformen bleiben am Körper und versinken
## mit ihm. Das Erdgeschoss bleibt unberührt: Wer dort steht, steht auf der Straße und wird ganz normal verschüttet.
## UMBAU 2026-09-23: Diese Funktion lief über ALLE Einträge der Stadt – 1770 Stück, inklusive einer
## Vollkopie der Liste –, um EINEN abzumelden. Für die 1769 fremden tat sie im else-Zweig nur zwei Dinge:
## den zerstörten Körper aus deren linked-Liste und aus deren gesammelter Geometrie werfen. Gemessen 2,4 ms
## je Einsturz; bei einer Atombombe mit elf Einstürzen also gut 26 ms, die niemand braucht.
##
## Beides betrifft nur NACHBARN: linked sind Türme auf demselben Sockel, und fremde Geometrie sammelt ein
## Eintrag nur von Gebäuden, die an ihm hängen. Der Blockindex _by_cell steht ohnehin schon da – der
## else-Zweig läuft jetzt über die neun Blöcke um das zerstörte Haus statt über die ganze Stadt.
## RESCUE = FALSE (Hauseinsturz, Pfeilervertrag 2026-10-20: „Einstürzende Gebäude können Objekte innen und außen töten“): Niemand
## wird gerettet. destruction._entomb hat die Insassen VORHER getötet und verschüttet (unsichtbar); hier nur noch abmelden:
##   - kein _restore_walker, kein door_passed für die Insassen (sie liegen tot unter dem Schutt, kein Türgeräusch, keine Ankunft),
##   - Aufzugsfahrten dieses Hauses still streichen (die Figur bleibt versteckt – _finish_ride setzte sie sonst vor die Tür),
##     versteckte Kiosk-Transits ebenso,
##   - Geländer- und Oberwand-Körper aus allen Layern: Sie hängen am Körper und stünden während des Sturzes als unsichtbare
##     Fensterbänke im Weg,
##   - Ausnahme: Wer gerade SICHTBAR die Kiosktreppe geht, steht schon im Schacht und lebt (_entomb lässt ihn aus) – er bekommt
##     wie bisher sein door_passed(false), sonst hielte main die Kamera auf einer Ebene, die es nicht mehr gibt.
## Die Möbel ALLER Etagen gehen in beiden Fällen in EINEM props.remove_furniture-Aufruf (_forget_all_floors).
func remove_building(body: Node3D, rescue := true) -> void:
	for entry: Entry in _neighbourhood(body):
		if entry.body == body:
			entries.erase(entry)  # zuerst – ab jetzt endet jede Fahrt in diesem Haus draußen (_finish_ride, alive = false)
			if hover_entry == entry:
				set_hover(null)   # das Haus unter der Maus stürzt ein: Strichzeichnung, Schusspassage und Bevölkerung lösen
			var guide: Node3D = _guides.get(entry)
			if guide != null:
				if guide.has_meta("tween"):
					var running: Tween = guide.get_meta("tween")
					if running != null and running.is_valid():
						running.kill()
				guide.queue_free()
				_guides.erase(entry)
			for walker in _rides.keys():
				var ride: Ride = _rides[walker]
				if ride.entry == entry:
					if rescue:
						_finish_ride(ride, false)
					else:
						_rides.erase(walker)   # verschüttet: bleibt versteckt, keine Rückkehr an den Einstieg
			for agent in _agent_buildings.keys():
				if _agent_buildings[agent] != entry:
					continue
				# "> 0" schließt Keller (28/29) und die Annexe (Brücke ab Etage 2, Tunnel auf Kellerebene) mit ein: Wer auf der
				# toten Hälfte eines Durchgangs steht, kommt wie alle Oberen vor die Tür (final.md E7).
				var upstairs: bool = int(_agent_floors.get(agent, 0)) > 0 and is_instance_valid(agent)
				_agent_buildings.erase(agent)  # vor dem Signal, sonst sähe main._update_camera_floor ihn noch oben
				_agent_floors.erase(agent)
				_agent_annex.erase(agent)
				if not rescue:
					# VERSCHÜTTET: destruction._entomb hat sie schon unsichtbar gemacht. Aus _floor_hidden austragen, sonst zeigte
					# _update_floor_visibility sie wieder („Haus verlassen: wieder sichtbar“) – eine Leiche mitten im Schutt.
					_floor_hidden.erase(agent)
				# Mitten im Kiosk-Transit (unsichtbar an der EXIT-Tür unten): _restore_walker macht ihn sichtbar, der Transit ist
				# damit vorbei – ein späteres leave_to des Kiosks setzt ihn nur noch an die Straßentür.
				_transits.erase(agent)
				if _walk_transits.has(agent) and is_instance_valid(agent):
					# AUF DER KIOSKTREPPE (sichtbarer Gang hinauf): Er steht schon im Schacht, nicht mehr im Haus – nicht vor die
					# Haustür versetzen (der geskriptete Gang setzte ihn ohnehin zurück auf die Stufen), nur abmelden. Das leave_to
					# oben findet dann kein Haus mehr und meldet nichts doppelt.
					door_passed.emit(agent, false)
				elif upstairs and rescue:
					_restore_walker(agent, _outside_spot(entry, agent.global_position), -1)
					door_passed.emit(agent, false)  # Türgeräusch, und main.gd holt den Kamera-Pivot von der Etage herunter
			# Wer gerade die Kiosktreppe HINUNTER in dieses Haus geht, hält es nicht mehr offen; enter_level unten meldet false
			# (passages.gd führt ihn wieder hinauf, ENTRANCE BLOCKED).
			for walking in _walk_transits.keys():
				var going: Dictionary = _walk_transits[walking]
				if going.get("entry") == entry:
					going["entry"] = null
			if not rescue:
				if is_instance_valid(entry.railing):
					entry.railing.collision_layer = 0
				if is_instance_valid(entry.wall_top):
					entry.wall_top.collision_layer = 0
			if entry.tween != null and entry.tween.is_valid():
				entry.tween.kill()
			_forget_all_floors(entry)   # Möbel, Kleinkram, Festeinbauten und Deckenrig ALLER Etagen in EINEM Aufruf
			entry.pillars.clear()       # die Pfeiler-Knoten gehen mit dem Innenraum; ein späteres damage_pillar findet nichts mehr
			if entry.interior != null:
				entry.interior.queue_free()  # nimmt Etagenmodelle, Aufzüge und Navigationsregionen mit
				entry.interior = null
			entry.floors.clear()
			# zeigte auf die Teile der Etage, die gerade freigegeben wird. clear() statt "= []": entry ist hier untypisiert,
			# und ein leeres Literal käme als Array ohne Elementtyp an – zur Laufzeit ein Fehler, der die Funktion abbräche
			entry.interior_geometry.clear()
			entry.shown_floor = -1
			# Strichzeichnung aus (das Haus war aufgeschnitten, weil jemand drin stand): Der Fade-Tween ist eben gestoppt worden und
			# setzt die Fassade nie mehr zurück – der Block fiele sonst als Kantenlinien-Gerüst. Pakete (building_collapse) haben ihre
			# Fassade schon selbst aus der Meta geholt.
			_set_wireframe(entry, false)
			_set_shell_visible(entry, true)  # der Körper versinkt sichtbar, auch wenn gerade jemand drin stand
			if not _xray:
				for geometry in entry.geometry:
					if is_instance_valid(geometry):
						geometry.transparency = 0.0
			_occupied.erase(entry)
			_forget_passages(entry)
			for bucket in _by_cell.values():
				bucket.erase(entry)
		else:
			entry.linked.erase(body)
			_linked_owner.erase(body)
			_forget_geometry(entry.geometry, body)
	var cell := _cell_of(body.global_position)
	if _xray_geometry.has(cell):
		_forget_geometry(_xray_geometry[cell], body)
	if _xray_roots.has(cell):
		_xray_roots[cell].erase(body)
	building_removed.emit(body)  # zuletzt: roofs_near findet das Haus jetzt nicht mehr


## Die Einträge der neun Blöcke um body herum, jeder höchstens einmal. Ein Gebäude steht in JEDEM Block,
## den sein Grundriss berührt (siehe register), es selbst ist also immer dabei.
func _neighbourhood(body: Node3D) -> Array:
	var middle := _cell_of(body.global_position)
	var found: Array = []
	var seen := {}
	for cx in range(middle.x - 1, middle.x + 2):
		for cz in range(middle.y - 1, middle.y + 2):
			for entry: Entry in _by_cell.get(Vector2i(cx, cz), []):
				if seen.has(entry):
					continue
				seen[entry] = true
				found.append(entry)
	return found


static func _forget_geometry(list: Array[GeometryInstance3D], root: Node) -> void:
	for i in range(list.size() - 1, -1, -1):
		if not is_instance_valid(list[i]) or list[i] == root or root.is_ancestor_of(list[i]):
			list.remove_at(i)


func _physics_process(delta: float) -> void:
	if not _lod_queue.is_empty():
		_step_lods()
	_update_rides(delta)
	_timer += delta
	if _timer < CHECK_INTERVAL or _agents.is_empty():
		return
	var tick_time := _timer   # echte Spielzeit seit dem letzten Takt (Uhr der Kiosk-Transits)
	_timer = 0.0
	_expire_details()
	_run_prefetch()   # höchstens EINE vorab gebaute Ebene je Takt (Gegenende eines Durchgangs, siehe prefetch_floor)
	for i in range(_extra.size() - 1, -1, -1):
		if not is_instance_valid(_extra[i]):
			# auch seine Einträge: Ein ohne unwatch() gelöschter Fahnder ließe sonst für immer einen Schlüssel stehen
			_agent_buildings.erase(_extra[i])
			_agent_floors.erase(_extra[i])
			_agent_annex.erase(_extra[i])
			_exits.erase(_extra[i])
			_extra.remove_at(i)
	for gone in _no_exit_seen.keys():
		if not is_instance_valid(gone):
			_no_exit_seen.erase(gone)
	var watched: Array = _agents + _extra
	if not _transits.is_empty():
		_age_transits(tick_time)   # hängengebliebene Kiosk-Transits auflösen (TRANSIT_TIMEOUT)
	if not _walk_transits.is_empty():
		_age_walk_transits(tick_time)   # Treppengänge ohne Fortschritt beenden (WALK_TRANSIT_STALL), nie versetzen
	# Je Figur nur die Gebäude ihres Blocks prüfen (ein Gebäude liegt immer in genau einem Block)
	var occupied_now := {}
	var opened_by := {}   # Entry -> erste Figur, die es diesen Takt offen hält (nur fürs Protokoll, _prof_on)
	for agent in watched:
		# INSASSEN SIND DRAUSSEN (Auto, Flugwagen): kein Etagen-, Tür- oder Einbruchsereignis. Ihr Körper steht
		# unsichtbar auf dem Boden unter dem Wagen (vehicle_control._update_occupants) – über einem Platz, einer
		# Bucht oder einer Wahrzeichenplatte läge er sonst womöglich in einem Grundriss. Wer (Sonderfall) beim
		# Einsteigen noch als drinnen geführt war, wird STILL abgemeldet: kein door_passed, also weder
		# Türgeräusch noch Einbruchsmeldung (bystanders) noch Etagenwechsel der Kamera.
		if agent.get("in_vehicle") != null:
			_agent_buildings.erase(agent)
			_agent_floors.erase(agent)
			_agent_annex.erase(agent)
			continue
		# TOTE bleiben, wo sie sind: kein Türereignis (Ton, Kamera-Etage, Einbruchsmeldung), wenn eine Ragdoll
		# oder ein Stoß die Leiche über einen Grundriss schiebt. Ihre Etage bleibt gemerkt (_agent_floors), damit
		# sie auf einer nicht gezeigten Etage versteckt bleibt; ein nur von Leichen belegtes Haus schließt sich.
		if bool(agent.get("is_dead")):
			continue
		var found: Entry = null
		var level := -1
		var annex: Dictionary = {}
		var ride: Ride = _rides.get(agent)
		var current: Entry = _agent_buildings.get(agent)
		var was_annex := _agent_annex.has(agent)
		if ride != null:
			found = ride.entry  # unterwegs in der Kabine: zählt schon zur Zieletage, damit man sie beim Ankommen sieht
			level = ride.to_floor
		elif _transits.has(agent) or _walk_transits.has(agent):
			# IM KIOSK-TRANSIT (unsichtbar hinter der Kiosktür): nicht nach der Lage einordnen – die Figur steht noch an der Tür,
			# durch die sie verschwand. Sie behält Haus, Ebene und Annex; erst enter_level/leave_to buchen sie um.
			# AUF DER KIOSKTREPPE (sichtbarer Gang, Etappe 3b) genauso: Sie läuft unter dem Gehweg außerhalb jedes Grundrisses –
			# nach der Lage wäre sie „draußen“ und bekäme die Stadtkarte, mitten im geskripteten Gang (walker.follow_script_path).
			# Ihr ZIEL unten hält sie schon jetzt offen (unten, nach den Buchungen), damit der Keller dasteht, wenn sie ankommt.
			var going: Dictionary = _walk_transits.get(agent, {})
			var goal: Variant = going.get("entry")
			if agent.has_meta(&"net_fog") and goal is Entry and is_instance_valid((goal as Entry).body):
				_ensure_floor(goal, int(going["level"]))   # Versus 0.9 (E1) (2026-11-22), A15: im Nebel nicht aufschneiden, nur bauen
			elif goal is Entry and is_instance_valid((goal as Entry).body) \
					and not agent.has_meta("mission_unit") and not agent.has_meta("peek"):
				if not occupied_now.has(goal):
					occupied_now[goal] = {}
				occupied_now[goal][int(going["level"])] = true
			found = current
			level = int(_agent_floors.get(agent, Levels.OUTSIDE)) if current != null else Levels.OUTSIDE
			if found != null and level < 0:
				found = null
			var kept: Variant = _agent_annex.get(agent)
			if found != null and kept is Dictionary:
				annex = kept
		else:
			var p: Vector3 = agent.global_position
			# AKTUELLES HAUS ZUERST (final.md E4): Am Teilungspunkt eines Durchgangs überlappen die beiden Hälften um
			# 2 x ANNEX_SPLIT_HYSTERESIS – wer schon zu einem Haus gehört, bleibt dort, bis er die Überlappung verlassen hat.
			# Nur für Häuser MIT Annexen: Für alle anderen bleibt die Reihenfolge der Blockliste maßgeblich (Türme auf einem
			# Sockel stehen ineinander – ein „Kleben“ dort änderte, welches Haus eine Figur bekommt, die heutige Stadt bliebe
			# nicht gleich).
			if current != null and not current.annexes.is_empty() and is_instance_valid(current.body):
				level = _level_at(current, p)
				if level >= 0:
					found = current
			if found == null:
				for entry: Entry in _by_cell.get(_cell_of(p), []):
					level = _level_at(entry, p)
					if level >= 0:
						found = entry
						break
			if found != null and not found.annexes.is_empty():
				# LANGE DURCHGÄNGE haben je Wegabschnitt einen Annex; an einem Knick überlappen zwei Abschnitte DESSELBEN Hauses.
				# Der bisherige Abschnitt gilt, solange die Figur noch auf ihm steht – kein Hin und Her des Fokus (Tunnelfenster,
				# underground_changed) an der Fuge. Der Besitzer ist ohnehin derselbe, Tür- oder Etagenereignisse gibt es dort nie.
				annex = _annex_at(found, p, _agent_annex.get(agent) if found == current else null)
			_sync_walker_map(agent, level, found)
		if annex.is_empty():
			_agent_annex.erase(agent)
		else:
			_agent_annex[agent] = annex
		if found != null:
			# FIGUREN EINER MISSION (mission_runner.gd, Merkmal "mission_unit") stehen oft schon beim Start in einer
			# Etage oder auf einem Dach. Sie laufen auf der Etagenkarte und werden auf verborgenen Etagen versteckt
			# wie jeder Bewohner – aber sie schneiden kein Haus auf: Sonst stünde jedes Haus mit einer gesetzten
			# Wache von Anfang an offen da, und man sähe von draußen, wo die Mission ihre Leute versteckt hat.
			# Ebenso Bewohner einer VORSCHAU (Meta "peek", floor_life.peek): Das Haus unter der Maus ist Strichzeichnung, kein
			# aufgeschnittenes Haus mit einer gezeigten Etage – sonst verschwänden alle Leute außer denen einer einzigen Etage.
			if agent.has_meta(&"net_fog"):   # Versus 0.9 (E1) (2026-11-22), A15: im Nebel weder Haus noch Gegenende aufschneiden,
				_ensure_floor(found, level)   # ... nur unsichtbar bauen (Etagenkarte, Kollision, Möbel wie prepare_level/ride)
				var fog_peer: Variant = annex.get("peer") if not annex.is_empty() else null
				if fog_peer is Entry and is_instance_valid((fog_peer as Entry).body):
					_ensure_floor(fog_peer, int(annex.get("peer_level", level)))
			elif not agent.has_meta("mission_unit") and not agent.has_meta("peek"):
				if not occupied_now.has(found):
					occupied_now[found] = {}
					if _prof_on:
						opened_by[found] = "%s(%s)" % [String(agent.name), str(agent.get("role"))]
				occupied_now[found][level] = true
				# DAS GEGENENDE ÖFFNET MIT (Kritik 3.4): Wer auf einer Durchgangshälfte steht, hält auch das Haus am anderen Ende
				# auf der Partnerebene offen – beide Häuser stehen aufgeschnitten da, solange jemand hinübergeht (sonst ginge
				# das Gegenhaus erst an der Mitte auf, und man liefe auf eine geschlossene Fassade zu).
				var peer: Variant = annex.get("peer") if not annex.is_empty() else null
				if peer is Entry and is_instance_valid((peer as Entry).body):
					var far: Entry = peer
					if not occupied_now.has(far):
						occupied_now[far] = {}
					occupied_now[far][int(annex.get("peer_level", level))] = true
			_agent_floors[agent] = level
		else:
			_agent_floors.erase(agent)
		if current != found:
			if current != null:
				_update_agent_building(agent, current, false)
			if found != null:
				_update_agent_building(agent, found, true)
			# BESITZERWECHSEL AM TEILUNGSPUNKT: Das door_passed-Paar oben ist genau das einer Haustür (Schott in der Mitte,
			# Türgeräusch, Einbruchsmeldung am Gegenhaus). Dazu den Weg neu rechnen: Fehlt der Link (Rückfall), endet der alte
			# Weg am Rand der eigenen Hälfte – neu gerechnet läuft er auf der anderen weiter (ANNEX_NAV_OVERLAP).
			if current != null and found != null and (was_annex or not annex.is_empty()):
				_repath(agent)
	if sides_fog and not occupied_now.is_empty():   # Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: nur eigene/sichtbare Agenten öffnen
		_vs_keep_open(occupied_now)
	for entry: Entry in _occupied.keys():
		if not occupied_now.has(entry):
			entry.occupied = false
			_set_cutaway(entry, false)
			# Niemand mehr im Haus: auch der Kleinkram der gezeigten Etage geht auf Schonfrist. Wer gleich
			# wieder durch die Tür kommt, bekommt ihn zurück; sonst fällt er nach DETAIL_GRACE weg.
			if entry.floors.has(entry.shown_floor):
				_park_detail(entry.floors[entry.shown_floor])
	for entry: Entry in occupied_now.keys():
		if _prof_on:
			_build_cause = String(opened_by.get(entry, "tick"))
		_show_floor(entry, _level_to_show(entry, occupied_now[entry]))
		_build_cause = ""
		if not _occupied.has(entry):
			entry.occupied = true
			_set_cutaway(entry, true)
	_occupied = occupied_now
	_update_floor_visibility()
	_check_underground()   # gezeigte Keller geändert? -> underground_changed (Schnittvolumen neu)
	_update_occluders()


## Etage, die ein besetztes Gebäude zeigt (levels = besetzte Etagen): die des ersten AUSGEWÄHLTEN Agenten darin – ihm
## folgt auch der Kamera-Pivot (main._update_camera_floor). Stünde er unter der Etage eines anderen Agenten, läge deren
## Fußboden über ihm, und man sähe den, den man gerade steuert, nicht. Sonst bleibt die gezeigte Etage, solange dort
## jemand steht, sonst die höchste besetzte (von oben sieht man sie). „Höchste“ nach Levels.rank: Die Keller (intern 28/29)
## liegen UNTER dem Erdgeschoss – nach der bloßen Zahl schlüge B1 jedes Obergeschoss.
func _level_to_show(entry: Entry, levels: Dictionary) -> int:
	for agent in _agents:
		if bool(agent.get("selected")) and _agent_buildings.get(agent) == entry and _agent_floors.has(agent):
			return int(_agent_floors[agent])
	if levels.has(entry.shown_floor):
		return entry.shown_floor
	var level := -1
	for l: int in levels.keys():
		if level < 0 or Levels.rank(l) > Levels.rank(level):
			level = l
	return level


static func _cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))


## Etage des Gebäudes, auf der der Punkt liegt (0 = Erdgeschoss), -1 = außerhalb des Grundrisses oder über den
## wählbaren Etagen. Der Fußboden einer Etage liegt genau auf Etage x Config.FLOOR_HEIGHT über der Unterkante.
## Das DACH (Etage floor_count) zählt getrennt: Es liegt nicht im Etagenraster, sondern auf der Dachplatte –
## bei einem 40-m-Haus 16 m über der obersten wählbaren Etage. Alles ab kurz unter der Platte bis Kopfhöhe
## darüber ist Dach; dazwischen liegt massives Gebäude, dort steht ohnehin niemand.
## KELLERBAND (rel < -1): Tiefe d = floori((-rel - 1,5) / 3) + 1 – B1 für rel -4,5 .. -1 (Fußboden -3,5), B2 für -7,5 .. -4,5
## (Fußboden -6,5); tiefer oder ohne diesen Keller -1 (draußen, wie früher alles unter -1). Die Grenze -1 bleibt: Wer im
## Erdgeschoss steht, steht bei rel ~0.
## ANNEXE (Tunnel- und Brückenhälften, add_annex): AUSSERHALB des Grundrisses gehört ein Punkt noch zum Haus, wenn er auf einer
## seiner Hälften liegt (gedrehtes Rechteck, an der Teilung um ANNEX_SPLIT_HYSTERESIS verlängert, Höhenband um den Annex-
## Fußboden) – dann die Ebene des Annexes. Häuser ohne Annexe rechnen genau wie vorher.
static func _level_at(entry: Entry, p: Vector3) -> int:
	var center := entry.body.global_position
	if absf(p.x - center.x) >= entry.size.x / 2.0 or absf(p.z - center.z) >= entry.size.z / 2.0:
		if entry.annexes.is_empty():
			return -1
		var annex := _annex_at(entry, p)
		return int(annex["level"]) if not annex.is_empty() else -1
	var rel := p.y - (center.y - entry.size.y / 2.0)
	if rel < -1.0:
		if entry.basement_count <= 0:
			return -1
		var d := clampi(floori((-rel - 1.5) / Config.FLOOR_HEIGHT) + 1, 1, Levels.MAX_BASEMENTS + 1)
		return Levels.basement(d) if d <= entry.basement_count else -1
	if entry.rooftop and not entry.roof_spec.is_empty():
		# Wahrzeichen-Dach (ROOF SPEC): dasselbe Band, nur um den Spec-Fußboden statt um die Gebäudeoberkante
		var deck := entry.roof_y - Rooftop.DECK_HEIGHT
		if rel > deck - 0.75:
			return entry.floor_count if rel < deck + ROOF_CLEARANCE else -1
	elif entry.rooftop and rel > entry.size.y - 0.75:
		return entry.floor_count if rel < entry.size.y + ROOF_CLEARANCE else -1
	if rel >= entry.floor_count * Config.FLOOR_HEIGHT:
		return -1
	return clampi(int((rel + 0.5) / Config.FLOOR_HEIGHT), 0, entry.floor_count - 1)


## Annex des Hauses, auf dem p liegt ({} = keiner): nur AUSSERHALB des Grundrisses (drinnen gilt das Haus selbst, auch dort,
## wo eine Hälfte um ANNEX_FACADE_GROW in die Fassade zurückragt), im Höhenband [floor_y - 1, floor_y + 2,5) und im
## Rechteck, das an der Teilung um ANNEX_SPLIT_HYSTERESIS länger ist.
## prefer: der Annex, auf dem die Figur bisher stand (0,1-s-Takt) – liegt p auch auf ihm, gewinnt er vor einem früheren der Liste
## (Knick eines langen Durchgangs: zwei Abschnitte desselben Hauses überlappen). null = die Reihenfolge der Liste entscheidet.
static func _annex_at(entry: Entry, p: Vector3, prefer: Variant = null) -> Dictionary:
	var center := entry.body.global_position
	if absf(p.x - center.x) < entry.size.x / 2.0 and absf(p.z - center.z) < entry.size.z / 2.0:
		return {}
	var first: Dictionary = {}
	for annex: Dictionary in entry.annexes:
		if not _annex_holds(annex, p):
			continue
		if not prefer is Dictionary or is_same(annex, prefer):
			return annex
		if first.is_empty():
			first = annex
	return first


## Liegt p auf diesem Annex (Höhenband, dann das gewachsene Rechteck wie in _annex_at)? Zuerst der achsparallele Kasten
## "_box" (add_annex): Ein Haus mit langen Durchgängen steht in vielen Blöcken (_by_cell), und der Takt fragt dort jede Figur
## gegen alle seine Abschnitte – der Kasten verwirft die fernen ohne Drehung.
static func _annex_holds(annex: Dictionary, p: Vector3) -> bool:
	var floor_y := float(annex["floor_y"])
	if p.y < floor_y - ANNEX_BAND_BELOW or p.y >= floor_y + ANNEX_BAND_ABOVE:
		return false
	var box: Variant = annex.get("_box")
	if box is Rect2 and not (box as Rect2).has_point(Vector2(p.x, p.z)):
		return false
	return _annex_contains(annex, p, ANNEX_FACADE_GROW, ANNEX_SPLIT_HYSTERESIS, ANNEX_SIDE_GROW)


## Lage eines Weltpunkts in den Achsen eines Annexes: x = entlang der Hälfte (-len am Fassadenende, +len an der Teilung),
## y = quer dazu (vorzeichenbehaftet). Die Achsen hat add_annex festgelegt ("_axis", "_toward").
static func _annex_local(annex: Dictionary, p: Vector3) -> Vector2:
	var c: Vector2 = annex["center"]
	var local := Vector3(p.x - c.x, 0.0, p.z - c.y).rotated(Vector3.UP, -float(annex["yaw"]))
	var toward := float(annex["_toward"])
	if int(annex["_axis"]) == 0:
		return Vector2(local.x * toward, local.z)
	return Vector2(local.z * toward, local.x)


## Liegt p (nur x/z) im Rechteck des Annexes, am Fassadenende um back, an der Teilung um ahead, seitlich um side gewachsen?
static func _annex_contains(annex: Dictionary, p: Vector3, back: float, ahead: float, side: float) -> bool:
	var at := _annex_local(annex, p)
	var length := float(annex["_len"])
	return at.x >= -length - back and at.x <= length + ahead and absf(at.y) <= float(annex["_wid"]) + side


## Weltpunkt (x/z) zu Annex-Koordinaten (Umkehrung von _annex_local), y = Fußboden des Annexes.
static func _annex_point(annex: Dictionary, along: float, across: float) -> Vector3:
	var toward := float(annex["_toward"])
	var local := Vector3(along * toward, 0.0, across) if int(annex["_axis"]) == 0 else Vector3(across, 0.0, along * toward)
	var c: Vector2 = annex["center"]
	var world := local.rotated(Vector3.UP, float(annex["yaw"]))
	return Vector3(c.x + world.x, float(annex["floor_y"]), c.y + world.z)


## Merkt sich pro Agent sein Gebäude und meldet jedes Betreten/Verlassen einzeln
## (auch wenn schon ein anderer Agent im selben Gebäude steht).
func _update_agent_building(agent: Node3D, entry: Entry, inside: bool) -> void:
	var current: Entry = _agent_buildings.get(agent)
	if inside and current != entry:
		_agent_buildings[agent] = entry
		door_passed.emit(agent, true)
	elif not inside and current == entry:
		_agent_buildings.erase(agent)
		door_passed.emit(agent, false)


## Gebäude animiert durchsichtig machen und den Innenraum einblenden – oder umgekehrt.
## Die Transparenz wird pro Objekt gesetzt, die Materialien bleiben unverändert.
func _set_cutaway(entry: Entry, cut_open: bool) -> void:
	if cut_open and entry.shown_floor < 0:
		_show_floor(entry, 0)
	if entry.geometry.is_empty():
		_collect_geometry(entry.body, entry.geometry)
		for other in entry.linked:
			_collect_geometry(other, entry.geometry)

	if entry.tween != null and entry.tween.is_valid():
		entry.tween.kill()  # läuft noch eine Animation, geht es vom aktuellen Wert aus weiter

	# Auf dem Dach steht man im Freien: Da wird nichts aufgeschnitten – man schaut von oben auf das Deck, und
	# ein durchsichtiges Haus unter den eigenen Füßen sähe aus wie ein Fehler. Der Innenraum-Behälter bleibt
	# trotzdem sichtbar, denn Brüstung und Aufzugshaus hängen darin.
	var target := 1.0 if cut_open and not _shows_rooftop(entry) else 0.0
	if cut_open:
		# Stand das Haus gerade als Gitter unter der Maus da, beginnt die Einblendung dort, wo die Überblendung steht – sonst
		# spränge die Fassade erst auf massiv und blendete danach wieder aus (siehe _wire_level)
		entry.fade = maxf(entry.fade, _wire_level(entry))
		entry.interior.visible = true
		# Durchsichtige Wände sollen den Innenraum nicht verschatten
		for geometry in entry.geometry:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	entry.tween = create_tween()
	entry.tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var duration := maxf(0.05, FADE_DURATION * absf(target - entry.fade))
	entry.tween.tween_method(_apply_fade.bind(entry), entry.fade, target, duration)
	if not cut_open:
		entry.tween.tween_callback(_finish_fade_out.bind(entry))


## fade: 0 = Gebäude normal / Innenraum unsichtbar, 1 = Gebäude durchsichtig / Innenraum sichtbar.
## In der Röntgen-Ansicht bleibt das Gebäude mindestens XRAY_TRANSPARENCY durchsichtig.
## Ganz aufgeschnitten (fade 1) wird die Hülle komplett ausgeblendet: Der Palette-Shader macht aus einem
## 8-%-Rest der Fassade über dem Fußboden einen eigenen Farbton samt Dithering – Glasfassaden und Dachaufbauten
## lagen als blauer Schleier bzw. graue Kacheln auf der Einrichtung. Nur die Hülle (Körper und verbundene Türme),
## nicht der Innenraum-Behälter; Kollision und Navigation kennen kein visible. In der Röntgen-Ansicht bleibt sie
## sichtbar, dort macht sie der Kanten-Shader zur Linienzeichnung.
## Wird das DACH gezeigt, bleibt die Hülle stehen (siehe _set_cutaway) und das Deck ist voll sichtbar.
func _apply_fade(fade: float, entry: Entry) -> void:
	entry.fade = fade
	var outdoor := _shows_rooftop(entry)
	# Ganz aufgeschnitten wird die Hülle nicht mehr weggeblendet, sondern zur Strichzeichnung (_set_wireframe).
	# In der Röntgen-Ansicht nicht: Dort liegen die Kantenlinien ohnehin schon auf der ganzen Stadt.
	var wire: bool = not outdoor and not _xray and fade >= WIREFRAME_FROM
	_set_wireframe(entry, wire)
	for geometry in entry.geometry:
		if wire and geometry.has_meta("cut_material"):
			continue  # die Kantenlinien regeln ihre Deckkraft selbst
		var minimum := XRAY_TRANSPARENCY if _xray and geometry.material_override != _xray_edges else 0.0
		# Im Strich-Modus GANZ ausblenden statt 8 % stehen zu lassen: Schaufensterbänder, Leuchtschriften,
		# Holo-Tafeln und Fensterraster lagen sonst als blasser Farbschleier auf Boden und Möbeln, und die
		# Palette rastete die Mischfarben zu pixeligen Flecken ein (der Kommentar oben beschrieb genau das,
		# der Umbau auf die Strichzeichnung hatte es zurückgebracht).
		geometry.transparency = maxf(fade * (1.0 if wire else GHOST_TRANSPARENCY), minimum)
	for geometry in entry.interior_geometry:
		geometry.transparency = 0.0 if outdoor else 1.0 - fade
	_set_shell_visible(entry, _xray or outdoor or wire or fade < 0.999)


## Aufgeschnittenes Gebäude als STRICHZEICHNUNG: Statt die Hülle ganz auszublenden, bekommen ihre Quader
## denselben Kanten-Shader wie in der Röntgen-Ansicht (shaders/xray_edges.gdshader). Damit steht der ganze
## Turm als feines Liniengerüst da – man sieht, wie viel Haus über und unter der eigenen Etage liegt – und
## die eingerichtete Etage ist das einzige Volle darin. Ohne das schwebte die Etage vorher ohne jeden Bezug.
## Umgeschaltet werden nur die Quader mit Schatten (die Gebäudekörper), nicht Leuchtschilder und Werbung;
## das alte Material merkt sich jedes Teil selbst – dieselbe Buchführung wie in _apply_xray_cell, aber unter
## einem eigenen Schlüssel, damit sich die beiden Umschaltungen nicht gegenseitig überschreiben.
func _set_wireframe(entry: Entry, on: bool) -> void:
	if entry.wireframe == on:
		return
	entry.wireframe = on
	for geometry in entry.geometry:
		if not is_instance_valid(geometry) or not (geometry is MeshInstance3D):
			continue
		if not (geometry.mesh is BoxMesh) \
				or geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON) \
					== GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		if on:
			geometry.set_meta("cut_material", geometry.material_override)
			geometry.material_override = _xray_edges
			geometry.transparency = 0.0
		elif geometry.has_meta("cut_material"):
			geometry.material_override = geometry.get_meta("cut_material")
			geometry.remove_meta("cut_material")


## Fußbodenhöhe der Etage, die dieses Haus gerade zeigt (Weltkoordinate). INF, wenn der Körper zu keinem
## aufgeschnittenen Haus gehört. Das Zielen braucht die Grenze: Über ihr ist das Haus optisch weg, der
## Zielstrahl muss hindurch; auf ihr liegt der Fußboden, und der hält ihn auf (combat._aim_trace).
func shown_floor_y(body: Node) -> float:
	var entry: Entry = _by_body.get(body)
	if entry == null:
		for other: Entry in entries:
			if other.linked.has(body):
				entry = other
				break
	if entry == null or entry.shown_floor < 0:
		return INF
	return _floor_world_y(entry, entry.shown_floor)


## Zeigt dieses Gebäude gerade sein Dach?
static func _shows_rooftop(entry: Entry) -> bool:
	return entry.rooftop and entry.shown_floor == entry.floor_count   # "==": ein gezeigter Keller ist kein Dach


## Hülle eines Gebäudes zeigen oder ausblenden (siehe _apply_fade).
static func _set_shell_visible(entry: Entry, shown: bool) -> void:
	if is_instance_valid(entry.body) and entry.body.visible != shown:
		entry.body.visible = shown
	for other in entry.linked:
		if is_instance_valid(other) and other.visible != shown:
			other.visible = shown


## Nach dem Ausblenden: Innenraum verstecken, Schatten des Gebäudes wiederherstellen.
func _finish_fade_out(entry: Entry) -> void:
	if entry.interior != null:
		entry.interior.visible = false
	if _xray:
		return  # in der Röntgen-Ansicht bleiben alle Gebäude schattenlos
	for geometry in entry.geometry:
		geometry.cast_shadow = geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


## Röntgen-Ansicht: alle Gebäude durchscheinend und schattenlos – oder zurück zum Normalzustand.
## Gebäude, in denen gerade ein Agent ist, behalten ihre Einblendung.
func set_xray(enabled: bool) -> void:
	_release_wire()   # Sichtblocker- und Hover-Gitter erst ganz zurück: _apply_xray_cell merkte sich sonst das Gitter als "Original"
	_xray = enabled
	if _xray_roots.is_empty():
		_index_xray_roots()
	set_process(true)  # die Zellen werden in _process nach und nach umgeschaltet (kein Hänger in der großen Stadt)
	for entry in entries:
		if entry.fade > 0.0:
			_apply_fade(entry.fade, entry)
			for geometry in entry.geometry:
				geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Röntgen-Zustand zellenweise herstellen: nur Blöcke im Umkreis der Kamera, die nächsten zuerst, wenige je Frame.
## Beim Abschalten werden alle umgeschalteten Blöcke ebenso zurückgestellt.
func _process(delta: float) -> void:
	if not _wire.is_empty():
		_step_wires(delta)
	if not _bridge_fade.is_empty():
		_step_bridges(delta)
	var cam := xray_camera.global_position if xray_camera != null else Vector3.ZERO
	var center := _cell_of(cam)
	var pending: Array = []
	if _xray:
		var reach := ceili(XRAY_RADIUS / Config.BLOCK_SPACING)
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var key := Vector2i(center.x + dx, center.y + dz)
				if dx * dx + dz * dz <= reach * reach and _xray_roots.has(key) and not _xray_applied.has(key):
					pending.append(key)
		# weit entfernte Blöcke wieder normal (Kamera ist weitergezogen)
		for key: Vector2i in _xray_applied.keys():
			var d := key - center
			if d.x * d.x + d.y * d.y > (reach + 2) * (reach + 2):
				pending.append(key)
	else:
		pending = _xray_applied.keys()
	if pending.is_empty():
		if not _xray and _wire.is_empty() and _bridge_fade.is_empty():
			set_process(false)
		return
	pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - center).length_squared() < (b - center).length_squared())
	for i in mini(XRAY_CELLS_PER_FRAME, pending.size()):
		var key: Vector2i = pending[i]
		_apply_xray_cell(key, not _xray_applied.has(key))


## Gebäude-Wurzeln je Block einsammeln (einmal): alles unter der Gehweg-Navigation, das „Building…“ heißt oder zur
## Gruppe xray_buildings gehört (Wahrzeichen). Die Innenraum-Behälter („…_Interior“) bleiben außen vor.
func _index_xray_roots() -> void:
	for child in _navigation.sidewalks.get_children():
		var child_name := String(child.name)
		var is_building := child_name.begins_with("Building") and not child_name.ends_with("_Interior")
		if not (child is Node3D) or not (is_building or child.is_in_group("xray_buildings")):
			continue
		var key := _cell_of((child as Node3D).global_position)
		if not _xray_roots.has(key):
			_xray_roots[key] = []
		_xray_roots[key].append(child)


func _apply_xray_cell(key: Vector2i, enabled: bool) -> void:
	if not _xray_geometry.has(key):
		var list: Array[GeometryInstance3D] = []
		for root in _xray_roots.get(key, []):
			if is_instance_valid(root):
				_collect_geometry(root, list)
		_xray_geometry[key] = list
	if enabled:
		_xray_applied[key] = true
	else:
		_xray_applied.erase(key)
	for geometry: GeometryInstance3D in _xray_geometry[key]:
		if not is_instance_valid(geometry):
			continue
		geometry.transparency = XRAY_TRANSPARENCY if enabled else 0.0
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled \
			else geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		# Gebäudekörper (Quader mit Schatten, also keine Leuchtschilder) werden zu feinen Umrisslinien
		if geometry is MeshInstance3D and geometry.mesh is BoxMesh \
				and geometry.get_meta("cast_shadow") != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			if enabled:
				geometry.set_meta("material", geometry.material_override)
				geometry.material_override = _xray_edges
				geometry.transparency = 0.0  # die Linien sind schon dezent genug
			elif geometry.has_meta("material"):
				geometry.material_override = geometry.get_meta("material")
	# betretene Gebäude in diesem Block behalten ihre Einblendung
	for entry: Entry in _by_cell.get(key, []):
		if entry.fade > 0.0:
			_apply_fade(entry.fade, entry)


## Sammelt alle sichtbaren Teile (Meshes, Schriftzüge) und merkt sich ihre ursprüngliche Schatten-Einstellung.
static func _collect_geometry(node: Node, result: Array[GeometryInstance3D]) -> void:
	if node.has_meta("wire_twin"):
		return   # Linien-Zwilling einer Strichzeichnung (siehe _wire_start): kein Teil der Hülle
	if node is GeometryInstance3D:
		if not node.has_meta("cast_shadow"):
			node.set_meta("cast_shadow", node.cast_shadow)
		result.append(node)
	for child in node.get_children():
		_collect_geometry(child, result)


# ==============================================================================
#  AUFBAU: KOLLISION UND ERDGESCHOSS-NAVIGATION
# ==============================================================================

## Ersetzt die massive Box-Kollision des Rohbaus durch unsere Formen (siehe _rebuild_collision).
func _build_collision(entry: Entry) -> void:
	var body := entry.body
	var old := body.get_node("Collision")
	body.remove_child(old)
	old.free()  # sofort, damit das NavMesh-Backen die alte Kollision nicht mehr sieht
	_rebuild_collision(entry)


## Die ganze Kollision eines Gebäudes aus der Liste seiner geöffneten Etagen, von unten nach oben:
##   Erdgeschoss: vier Wände mit Türlücke (die Decke ist der Klotz bzw. die Bodenplatte darüber)
##   je geöffnetem Obergeschoss: Klotz bis unter die Etage, Bodenplatte (Oberkante = Fußboden, darauf steht der
##     Agent – ein Loch im Boden gibt es damit nie), vier geschlossene Außenwände, Trennwände des Baukastens
##   zum Schluss der Klotz bis zum Dach.
##   darunter der KELLERSTAPEL, sobald ein Keller gebaut ist (_add_basement_shapes).
## Alte Formen werden erst nach dem Anlegen der neuen freigegeben (einen Frame lang liegen beide übereinander),
## so steht niemand je ohne Boden da. Nicht inkrementell geflickt: Neu aufbauen ist billig und nachvollziehbar.
func _rebuild_collision(entry: Entry) -> void:
	var size := entry.size
	var bottom := -size.y / 2.0
	var old := entry.shapes
	var old_railing := entry.railing
	var old_wall_top := entry.wall_top
	entry.shapes = []
	entry.railing = StaticBody3D.new()
	entry.railing.name = "Gelaender"
	entry.railing.collision_layer = Config.LAYER_RAILING
	entry.railing.collision_mask = 0
	entry.body.add_child(entry.railing)
	entry.wall_top = StaticBody3D.new()
	entry.wall_top.name = "WandOben"
	entry.wall_top.collision_layer = Config.LAYER_WALL_UPPER
	entry.wall_top.collision_mask = 0
	entry.body.add_child(entry.wall_top)
	for segment: Dictionary in InteriorFloors.wall_segments_doors(size, _doors_of(entry), Config.FLOOR_HEIGHT,
			-size.y / 2.0, 0.0, Config.DOOR_WIDTH + COLLISION_DOOR_EXTRA):
		_add_box_shape(entry, segment["size"], segment["position"])
	if entry.floors.has(0):
		_add_partition_shapes(entry, entry.floors[0], 0.0)  # leer, solange GROUND_FLOOR_PARTITIONS aus ist
	var levels: Array[int] = []
	for level: int in entry.floors.keys():
		if level > 0 and level < entry.floor_count:
			levels.append(level)  # das Dach (floor_count) liegt über dem Etagenraster und kommt zum Schluss
	levels.sort()
	var top := Config.FLOOR_HEIGHT  # Oberkante des bisher behandelten Volumens (über der Unterkante)
	for level in levels:
		var floor_y: float = level * Config.FLOOR_HEIGHT
		if floor_y - top > 0.01:
			_add_box_shape(entry, Vector3(size.x, floor_y - top, size.z), Vector3(0.0, bottom + (top + floor_y) / 2.0, 0.0))
		_add_box_shape(entry, Vector3(size.x, FLOOR_SLAB, size.z), Vector3(0.0, bottom + floor_y - FLOOR_SLAB / 2.0, 0.0))
		# Außenwand nur bis zur FENSTERBANK: Darüber ist die Fensterfront offen (interior_floors.window_band
		# baut Pfosten und Handlauf dazu, beides ohne Kollision). Mit einer Wand über die volle Etagenhöhe
		# schlug jeder Schuss aus dem Fenster nach 2,3 m in der eigenen Fassade ein, und von der Straße traf
		# niemand zurück – gemessen. Der Sockel hält die Figur trotzdem auf (fünfmal so hoch wie ein Bordstein).
		# BRÜCKENTÜR (Etappe 2): Lücke im Sockel an jeder begehbaren Öffnung (_level_walls).
		for segment: Dictionary in _level_walls(entry, level, Config.FLOOR_HEIGHT, bottom + floor_y, Config.WINDOW_SILL):
			_add_box_shape(entry, segment["size"], segment["position"], true)
		_add_partition_shapes(entry, entry.floors[level], floor_y, true)
		top = floor_y + Config.FLOOR_HEIGHT
	if size.y - top > 0.01:
		_add_box_shape(entry, Vector3(size.x, size.y - top, size.z), Vector3(0.0, bottom + (top + size.y) / 2.0, 0.0))
	# Geöffnetes Dach: die Dachplatte bekommt Kollision (bisher war sie reine Optik – der Agent stünde sonst
	# 25 cm tief in ihr), dazu Brüstung und Aufzugshaus aus rooftop.gd.
	if entry.floors.has(entry.floor_count) and not entry.roof_spec.is_empty():
		# Wahrzeichen-Dach: eine Platte genau unter dem Spec-Fußboden, so groß wie die Deckbox (die Aufbauten des
		# Wahrzeichens haben keine Kollision – ohne Platte stünde man auf der Kaserne in der Luft)
		var deck: Dictionary = entry.roof_spec["deck"]
		var dc: Vector2 = deck["center"]
		var dh: Vector2 = deck["half"]
		_add_box_shape(entry, Vector3(dh.x * 2.0, Rooftop.PLATE_THICKNESS, dh.y * 2.0),
			Vector3(dc.x, bottom + entry.roof_y - Rooftop.PLATE_THICKNESS / 2.0, dc.y))
		_add_partition_shapes(entry, entry.floors[entry.floor_count], entry.roof_y)
	elif entry.floors.has(entry.floor_count):
		_add_box_shape(entry, Vector3(size.x + 2.0 * Rooftop.PLATE_OVERHANG, Rooftop.PLATE_THICKNESS, size.z + 2.0 * Rooftop.PLATE_OVERHANG),
			Vector3(0.0, bottom + size.y + Rooftop.PLATE_RISE, 0.0))
		_add_partition_shapes(entry, entry.floors[entry.floor_count], size.y + Rooftop.DECK_HEIGHT)
	_add_basement_shapes(entry)
	for shape in old:
		if is_instance_valid(shape):
			shape.queue_free()
	if is_instance_valid(old_railing):
		old_railing.queue_free()
	if is_instance_valid(old_wall_top):
		old_wall_top.queue_free()


## KELLERSTAPEL (Teil von _rebuild_collision) – nur, wenn mindestens ein Keller GEBAUT ist; vorher steht unter dem Haus
## nichts (die Stadt kennt nur die flache Ground-Box bzw. das Gelände, und gebacken wird davon nie etwas). Dann:
##   - DECKE über B1: Platte Unterkante - FLOOR_SLAB .. Unterkante (LAYER_BUILDINGS). Erdgeschoss-Figuren stehen weiter auf
##     Gehweg bzw. Platte (Oberkante gleich hoch); Blicke und Kugeln aus dem Erdgeschoss sehen nicht in den Keller.
##   - je Kellerebene eine BODENPLATTE (Oberkante = Fußboden) – auch für einen noch nicht gebauten B1 über einem gebauten
##     B2: Sie ist dessen Decke.
##   - je GEBAUTER Ebene vier geschlossene Außenwände vom Fußboden bis zur Ebene darüber (B1 bis zur Unterkante, B2 bis zum
##     B1-Fußboden) auf LAYER_BUILDINGS – unter der Erde gibt es kein Fenster, durch das man schösse – und die Trennwände
##     des Baukastens (ohne Oberteil: Schüsse von draußen kommen hier nie an).
## Begehbare Öffnungen (Tunnelmund) bekommen ihre Lücke in der Außenwand (_level_walls); ein Kiosk-Ausgang bleibt zu.
func _add_basement_shapes(entry: Entry) -> void:
	var built := false
	for d: int in range(1, entry.basement_count + 1):
		if entry.floors.has(Levels.basement(d)):
			built = true
	if not built:
		return
	var size := entry.size
	var bottom := -size.y / 2.0
	_add_box_shape(entry, Vector3(size.x, FLOOR_SLAB, size.z), Vector3(0.0, bottom - FLOOR_SLAB / 2.0, 0.0))
	for d: int in range(1, entry.basement_count + 1):
		var level := Levels.basement(d)
		var floor_y := -(d * Config.FLOOR_HEIGHT + Levels.BASEMENT_EXTRA)   # über der Unterkante (negativ)
		_add_box_shape(entry, Vector3(size.x, FLOOR_SLAB, size.z), Vector3(0.0, bottom + floor_y - FLOOR_SLAB / 2.0, 0.0))
		if not entry.floors.has(level):
			continue
		var ceiling := 0.0 if d == 1 else -((d - 1) * Config.FLOOR_HEIGHT + Levels.BASEMENT_EXTRA) - FLOOR_SLAB
		for segment: Dictionary in _level_walls(entry, level, ceiling - floor_y, bottom + floor_y, 0.0):
			_add_box_shape(entry, segment["size"], segment["position"])
		_add_partition_shapes(entry, entry.floors[level], floor_y)


## Außenwände einer Ebene für die Kollision (lokal zum Körper): ohne begehbare Öffnung GENAU der bisherige Aufruf
## (InteriorFloors.wall_segments_doors ohne Türen – Obergeschoss mit sill = Fensterbank, Keller in voller Höhe), mit Öffnungen
## je eine Lücke in deren Breite PLUS COLLISION_DOOR_EXTRA, genau wie an Türen. Gemessen (Probe 2026-10-19, ohne Link): Liegt das
## Ziel seitlich, zieht der Weg an der Kante des Navigationsstreifens entlang (halbe Öffnung minus NAV_INSET), die Figur rieb mit
## 0,1 m Luft an der Laibung und stand 11 s in der Brückentür. Mit der Zugabe bleiben 0,5 m wie an jeder Tür. Der Spalt neben
## Deck bzw. Tunnelwand ist dann 0,4 m breit und nur so tief wie die Wand – schmaler als eine Figur, dort fällt niemand hinaus.
func _level_walls(entry: Entry, level: int, height: float, base_y: float, sill: float) -> Array:
	var passable: Array = []
	for opening: Dictionary in entry.openings.get(level, []):
		if bool(opening["passable"]):
			passable.append(opening)
	if passable.is_empty():
		return InteriorFloors.wall_segments_doors(entry.size, [], height, base_y, sill)
	var size := entry.size
	var wall_height: float = sill if sill > 0.0 else height
	var segments := []
	for normal: Vector3 in SIDES:
		var tangent := normal.cross(Vector3.UP)
		var half_side := MeshFactory.side_half_length(size, normal)
		var center := normal * (MeshFactory.facade_half_extent(size, normal) - Config.WALL_THICKNESS / 2.0) \
			+ Vector3(0.0, base_y + wall_height / 2.0, 0.0)
		var wide: Array[Vector2] = []   # (Lage, Breite) der Lücken dieser Seite
		for opening: Dictionary in passable:
			if opening["normal"] == normal:
				var gap := minf(float(opening["width"]) + COLLISION_DOOR_EXTRA, half_side * 2.0 - 0.2)
				wide.append(Vector2(float(opening["offset"]), gap))
		for r: Array in _wide_gap_ranges(half_side, wide):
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


## Wandabschnitte [von, bis] einer Seite mit Lücken eigener Breite (x = Lage entlang der Wand, y = Breite) – wie
## InteriorFloors.gap_ranges, nur mit einer Breite je Lücke (dieselbe Rechnung wie interior_kit für die sichtbare Lücke).
static func _wide_gap_ranges(half_side: float, gaps: Array[Vector2]) -> Array:
	var sorted: Array[Vector2] = []
	sorted.assign(gaps)
	sorted.sort()
	var ranges := []
	var from := -half_side
	for gap: Vector2 in sorted:
		var lo := gap.x - gap.y / 2.0
		if lo > from:
			ranges.append([from, lo])
		from = maxf(from, gap.x + gap.y / 2.0)
	if from < half_side:
		ranges.append([from, half_side])
	return ranges


## Trennwände einer Etage (vom Baukasten gemeldet) als Kollisionsquader. Sie sind nur so hoch, wie man sie
## SIEHT (Config.RAIL_HEIGHT, die Schnittkante) – vorher standen sie unsichtbar bis zur Decke, und ein Schuss
## quer durch die Etage schlug in einer Wand ein, über die man von oben hinwegschaut. Aufhalten tun sie eine
## Figur genauso. Das Dach meldet stattdessen Brüstung und Aufzugshaus und gibt je Rechteck ein "height" mit.
## upper = true (Obergeschoss, nicht Dach): Über der sichtbaren Höhe steht die Wand bis zur Decke weiter, aber nur für Schüsse von draußen
## (Config.LAYER_WALL_UPPER, Körper wall_top).
func _add_partition_shapes(entry: Entry, storey: Floor, floor_y: float, upper := false) -> void:
	var bottom := -entry.size.y / 2.0
	for wall: Dictionary in storey.walls:
		var c: Vector2 = wall["center"]
		var h: Vector2 = wall["half"]
		var height := float(wall.get("height", Config.RAIL_HEIGHT))
		var low := bool(wall.get("railing", false))
		_add_box_shape(entry, Vector3(h.x * 2.0, height, h.y * 2.0), Vector3(c.x, bottom + floor_y + height / 2.0, c.y), low)
		var rest := Config.FLOOR_HEIGHT - FLOOR_SLAB - height   # bis unter die Decke
		if upper and not low and not wall.has("height") and rest > 0.05 and is_instance_valid(entry.wall_top):
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(h.x * 2.0, rest, h.y * 2.0)
			collision.shape = shape
			collision.position = Vector3(c.x, bottom + floor_y + height + rest / 2.0, c.y)
			entry.wall_top.add_child(collision)


## Wandstücke des Erdgeschosses (lokal zum Gebäudemittelpunkt), die Türseite zweigeteilt.
static func wall_segments(size: Vector3, door_normal: Vector3, door_offset: float, height := Config.FLOOR_HEIGHT) -> Array:
	return InteriorFloors.wall_segments(size, door_normal, door_offset, height, -size.y / 2.0)


## Ein Kollisionsquader am Gebäude. railing = true hängt ihn stattdessen in den Geländerkörper: Fensterbank
## und Dachbrüstung halten Figuren auf, lassen aber Kugeln und Blicke durch (siehe Entry.railing).
func _add_box_shape(entry: Entry, size: Vector3, pos: Vector3, railing := false) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = pos
	if railing and is_instance_valid(entry.railing):
		entry.railing.add_child(collision)
		return  # gehört dem Geländerkörper, nicht der Formenliste des Gebäudes
	entry.body.add_child(collision)
	entry.shapes.append(collision)


## Innenraum als drei Streifen (links der Tür, vor der Tür, rechts der Tür) + Türdurchgang nach draußen.
## Die Streifen teilen sich exakt gleiche Kanten und sind dadurch verbunden. Sie gelten nur, bis das
## Erdgeschoss zum ersten Mal gebaut wird – dann ersetzt sie das gebackene Netz mit ausgesparten Möbeln
## (_ensure_floor). Der Durchgang liegt deshalb in der Türregion (city_navigation.door_passages) und hängt
## über die Kanten-Toleranz an beidem: am Innenraum und an der Gehweg-Navigation vor der Fassade.
## with_door = false (alle Türen versiegelt, Etappe 4): nur die Streifen, KEIN Türpolygon – das Erdgeschoss liegt dann als Insel
## ohne Verbindung zum Gehweg auf der Stadtkarte (Layer INTERIOR, also kein Zufallspunkt der Passanten); wer per Aufzug ankommt,
## rastet trotzdem darauf ein, solange das Erdgeschoss noch nicht gebaut ist.
func _build_navigation(key: int, center: Vector3, size: Vector3, door_normal: Vector3, door_offset: float,
		with_door := true) -> void:
	var tangent := door_normal.cross(Vector3.UP)
	var inset := Config.WALL_THICKNESS + NAV_INSET
	var corridor := DOOR_CORRIDOR
	# Der Zusatzabstand zur Wand (STRIP_WALL_CLEAR) gilt nur, solange der Türdurchgang breit genug bleibt:
	# Ein 4-m-Kiosk hat nur 1,3 m halbe Breite, mit vollem Abstand verlöre er Streifen UND Durchgang und
	# wäre nicht mehr zu betreten („warum können meine Agenten nicht in die kleinen Shops?“).
	var clear := minf(STRIP_WALL_CLEAR, maxf(0.0, minf(
		MeshFactory.side_half_length(size, door_normal) - inset - corridor - 0.15,
		MeshFactory.facade_half_extent(size, door_normal) - inset - 0.35)))
	var a := MeshFactory.side_half_length(size, door_normal) - inset - clear   # halbe Breite entlang der Türseite
	var b := MeshFactory.facade_half_extent(size, door_normal) - inset - clear # halbe Tiefe
	var outside := MeshFactory.facade_half_extent(size, door_normal) + NAV_INSET
	if a <= corridor or b <= 0.2:
		return

	var t := clampf(door_offset, -a + corridor, a - corridor)
	# Sehr schmale Randstreifen vermeiden (Eckpunkte zu dicht beieinander stören die Navigation)
	if t - corridor + a < 0.3:
		t = -a + corridor
	if a - (t + corridor) < 0.3:
		t = a - corridor
	var u0 := t - corridor
	var u1 := t + corridor

	# NAV_Y ist die Höhe über der flachen Stadt (Gehweg 0,1 + 0,15). Mit Gelände steht das Haus auf seiner eigenen
	# Fläche – die Streifen liegen deshalb 0,15 m über SEINER Unterkante (ohne Gelände genau wie vorher: 0,25).
	var base := Vector3(center.x, center.y - size.y / 2.0 + NAV_Y - Config.SIDEWALK_HEIGHT, center.z)
	var point := func(u: float, v: float) -> Vector3:
		return base + tangent * u + door_normal * v
	var strips: Array = []
	if u0 > -a + 0.01:
		strips.append(PackedVector3Array([point.call(-a, -b), point.call(u0, -b), point.call(u0, b), point.call(-a, b)]))
	if u1 < a - 0.01:
		strips.append(PackedVector3Array([point.call(u1, -b), point.call(a, -b), point.call(a, b), point.call(u1, b)]))
	strips.append(PackedVector3Array([point.call(u0, -b), point.call(u1, -b), point.call(u1, b), point.call(u0, b)]))
	_navigation.set_building_floor(key, center, strips)
	if with_door:
		_navigation.add_door_polygon(PackedVector3Array([point.call(u0, b), point.call(u1, b), point.call(u1, outside), point.call(u0, outside)]))


# ==============================================================================
#  ETAGEN
# ==============================================================================

## Nur der TÜRSTREIFEN eines weiteren Eingangs (Gegenstück zum vierten Polygon in _build_navigation): von der
## Innenkante der Erdgeschoss-Navigation bis vor die Fassade. Er kommt in die eigene Region door_passages
## der Stadtnavigation, weil er die lange Innenkante mitten trifft (T-Stoß) – dort verbindet nur der
## Kantenabstand zwischen Regionen, nicht die Kantengleichheit innerhalb einer.
func _build_door_passage(center: Vector3, size: Vector3, door_normal: Vector3, door_offset: float) -> void:
	var tangent := door_normal.cross(Vector3.UP)
	var inset := Config.WALL_THICKNESS + NAV_INSET
	var a := MeshFactory.side_half_length(size, door_normal) - inset
	var b := MeshFactory.facade_half_extent(size, door_normal) - inset
	var corridor := DOOR_CORRIDOR
	var outside := MeshFactory.facade_half_extent(size, door_normal) + NAV_INSET
	if a <= corridor or b <= 0.2:
		return
	var t := clampf(door_offset, -a + corridor, a - corridor)
	# NAV_Y ist die Höhe über der flachen Stadt (Gehweg 0,1 + 0,15). Mit Gelände steht das Haus auf seiner eigenen
	# Fläche – die Streifen liegen deshalb 0,15 m über SEINER Unterkante (ohne Gelände genau wie vorher: 0,25).
	var base := Vector3(center.x, center.y - size.y / 2.0 + NAV_Y - Config.SIDEWALK_HEIGHT, center.z)
	var point := func(u: float, v: float) -> Vector3:
		return base + tangent * u + door_normal * v
	_navigation.add_door_polygon(PackedVector3Array([
		point.call(t - corridor, b), point.call(t + corridor, b), point.call(t + corridor, outside), point.call(t - corridor, outside)]))


## Alle BENUTZBAREN Türen des Erdgeschosses ({"normal", "offset"}), die Hausstür zuerst. Versiegelte stehen schon nicht mehr in
## door_normal/extra_doors (_seal_doors); sind alle zu (no_street_door), gibt es keine – Wand, Stadtkarte, Türstreifen, Ausgang,
## Werbesäulen-Abstand: alles, was hier liest, sieht dann ein Haus ohne Tür.
static func _doors_of(entry: Entry) -> Array:
	if entry.no_street_door:
		return []
	var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
	doors.append_array(entry.extra_doors)
	return doors


## Die Punkte VOR allen Haustüren der Stadt, nach Blockkoordinate sortiert. Der Stadtbau fragt das ab, bevor er
## Automaten und Litfaßsäulen auf den Gehweg stellt: Gemessen standen 31 von 2197 Türen hinter einem solchen
## Möbel – der Weg führte hin, die Tür war zu (city_builder._build_street_ads).
func door_spots_by_block() -> Dictionary:
	var result := {}
	for entry in entries:
		var gp: Vector3 = entry.body.global_position
		for door in _doors_of(entry):
			var normal: Vector3 = door["normal"]
			var tangent := normal.cross(Vector3.UP)
			var half := absf(normal.dot(Vector3(entry.size.x, 0.0, entry.size.z))) / 2.0
			var spot := gp + normal * (half + DOOR_SPOT_OUT) + tangent * float(door["offset"])
			var key := Vector2i(roundi(spot.x / Config.BLOCK_SPACING), roundi(spot.z / Config.BLOCK_SPACING))
			if not result.has(key):
				result[key] = PackedVector2Array()
			result[key].append(Vector2(spot.x, spot.z))
	return result


## Stellflächen der SCHWEREN Möbel einer Etage (nur die haben Kollision), lokal zur Hausmitte und um
## FURNITURE_NAV_MARGIN gewachsen. Leichtes wird umgerannt und bleibt begehbar.
func _floor_blockers(entry: Entry, storey: Floor, lanes: Array[Rect2] = []) -> Array[Rect2]:
	var origin := Vector2(entry.body.position.x, entry.body.position.z)
	var result: Array[Rect2] = []
	for prop in storey.furniture_props:
		if prop == null or not prop.heavy or prop.removed or prop.toppled:
			continue
		var rect: Rect2 = prop.rect
		var grown := Rect2(rect.position - origin, rect.size).grow(FURNITURE_NAV_MARGIN)
		var in_lane := false
		for lane in lanes:
			if lane.intersects(grown):
				in_lane = true
				break
		if in_lane:
			continue   # steht in der Türspur: Das Netz bleibt durchgehend, die Figur schiebt das Möbel beiseite
		result.append(grown)
	return result


## Türspuren des Erdgeschosses (lokal): hinter jeder Tür ein Streifen bis DOOR_LANE_DEPTH tief ins Haus, in dem
## KEIN Möbel aus der Navigation ausgestanzt wird. WARUM: Stand dort etwas Schweres, trennte die Aussparung den
## Türdurchgang vom Rest der Etage ab – wer hereinkam, stand in einer Insel und rührte sich nie wieder
## (gemessen: eine von sechs Türen zweier Häuser; der Weg von dort zum Ziel hatte zwei gleiche Punkte).
func _door_lanes(entry: Entry) -> Array[Rect2]:
	var lanes: Array[Rect2] = []
	for door: Dictionary in _doors_of(entry):
		var normal: Vector3 = door["normal"]
		var a := MeshFactory.side_half_length(entry.size, normal) - Config.WALL_THICKNESS - NAV_INSET
		var corridor := DOOR_CORRIDOR
		if a <= corridor:
			continue
		var face := MeshFactory.facade_half_extent(entry.size, normal)
		var inner := face - DOOR_LANE_DEPTH
		var t := clampf(float(door["offset"]), -a + corridor, a - corridor)
		var rect: Dictionary = InteriorFloors.rect_along(normal, t, corridor, (inner + face) / 2.0, (face - inner) / 2.0)
		var c: Vector2 = rect["center"]
		var h: Vector2 = rect["half"]
		lanes.append(Rect2(c - h, h * 2.0))
	return lanes


## NAVIGATION DER DURCHGÄNGE einer Ebene (lokal zum Körper): die Öffnungen (_opening_nav_rects) und die Annex-Hälften dieser
## Ebene als gedrehte Vierecke ("corners", siehe _bake_floor_navigation). Leer ohne Durchgang.
## Beide sind gleich breit: halbe lichte Breite minus NAV_INSET minus PASSAGE_STEER_MARGIN (_passage_corridor), mindestens 0,2 –
## Brücke 2,4 m: 0,3, Tunnel 3,0 m: 0,6 halbe Breite.
func _passage_nav(entry: Entry, level: int) -> Array:
	var result := _opening_nav_rects(entry, level)
	result.append_array(_annex_nav_polys(entry, level))
	return result


## Halbe Breite des Navigationsstreifens eines Durchgangs mit dieser halben lichten Breite (siehe PASSAGE_STEER_MARGIN).
static func _passage_corridor(half_clear: float) -> float:
	return maxf(half_clear - NAV_INSET - PASSAGE_STEER_MARGIN, 0.2)


## ÖFFNUNGEN wie Türdurchgänge (_door_nav_rects): von der Innenkante der Raumnavigation durch die Wand bis NAV_INSET vor die
## Fassade, so breit wie der Streifen der Hälfte (_passage_corridor) – dort überlappt das Rechteck den Anfang der Hälfte, beide liegen
## in derselben Region und verschmelzen beim Backen. Ein KIOSK-AUSGANG (passable = false) bleibt eine Tür in geschlossener Wand –
## kein Rechteck durch die Wand, die Figur verschwindet dort im Transit und läuft nicht hinaus. Er bekommt stattdessen ein
## ANLAUFRECHTECK im Raum davor (EXIT_APPROACH_DEPTH tief ab der Innenkante der Raumnavigation, so breit wie die Tür minus
## NAV_INSET): Der Klick auf die EXIT-Tür führt dorthin, und dort setzt der Transit die Figur ab (opening_world "inside").
## Meist liegt es ohnehin in einem Raumrechteck (der Baukasten hält OPENING_APPROACH frei) – es garantiert nur, dass die Tür
## vom Netz aus erreichbar ist. Nur Ebenen mit Kiosk-Ausgang bekommen es, alle anderen backen wie bisher.
func _opening_nav_rects(entry: Entry, level: int) -> Array:
	var result: Array = []
	for opening: Dictionary in entry.openings.get(level, []):
		if not bool(opening["passable"]):
			var n: Vector3 = opening["normal"]
			var half_w := maxf(float(opening["width"]) / 2.0 - NAV_INSET, 0.3)
			var reach := MeshFactory.side_half_length(entry.size, n) - Config.WALL_THICKNESS - NAV_INSET
			if reach <= half_w:
				continue
			var near := MeshFactory.facade_half_extent(entry.size, n) - Config.WALL_THICKNESS - NAV_INSET
			var deep := near - EXIT_APPROACH_DEPTH
			var along := clampf(float(opening["offset"]), -reach + half_w, reach - half_w)
			result.append(InteriorFloors.rect_along(n, along, half_w, (deep + near) / 2.0, (near - deep) / 2.0))
			continue
		var normal: Vector3 = opening["normal"]
		var corridor := _passage_corridor(float(opening["width"]) / 2.0)
		var a := MeshFactory.side_half_length(entry.size, normal) - Config.WALL_THICKNESS - NAV_INSET
		if a <= corridor:
			continue
		var face := MeshFactory.facade_half_extent(entry.size, normal)
		var inner := face - Config.WALL_THICKNESS - NAV_INSET
		var outer := face + NAV_INSET
		var t := clampf(float(opening["offset"]), -a + corridor, a - corridor)
		result.append(InteriorFloors.rect_along(normal, t, corridor, (inner + outer) / 2.0, (outer - inner) / 2.0))
	return result


## ANNEX-HÄLFTEN dieser Ebene als Vierecke (lokal zum Körper): quer eingerückt (_passage_corridor: Tunnelwand, Brückengeländer),
## an der Fassade bündig mit dem Rechteck der Öffnung, an der Teilung ANNEX_NAV_OVERLAP in die andere Hälfte hinein (Rückfall
## ohne Link, siehe dort). Flach auf NAV_Y der Ebene – beide Enden liegen gleich hoch (ANNEX_LEVEL_TOLERANCE).
## LANGE DURCHGÄNGE (Etappe 3, Nutzer: „es dürfen auch lange tunnel entstehen und brücken“) haben je Wegabschnitt einen Annex.
## Die Enden unterscheiden sich:
##   - Fassadenende ("_facade_end"): bündig, wie bisher (dort schließt das Rechteck der Öffnung an),
##   - Knick (Abschnittsende ohne Fassade bzw. Teilung): um denselben Abstand eingerückt wie quer – passages.gd verlängert die
##     Abschnitte dort um die halbe Breite bis an die Außenwand der Ecke, das Netz bleibt davon so weit weg wie von den Seitenwänden,
##     und die beiden Abschnitte überlappen im Eckfeld (eine Region, sie verschmelzen beim Backen),
##   - Teilung ("_split_end") mit Gegenhaus: ANNEX_NAV_OVERLAP hinüber wie bisher,
##   - SACKGASSE (peer null: Tunnel zu einem Platzkiosk, oder das Gegenhaus ist eingestürzt): eingerückt wie die Seiten – dort steht
##     die Stirnwand mit der EXIT-Tür bzw. die Schuttwand.
##   - EINSTURZ (_cave_in): Die Reststücke sind Sackgassen (eingerückt wie oben). Wo zwei Stücke DESSELBEN neuen Besitzers an der
##     alten Teilung aneinanderstoßen ("_join_back"/"_join_front"), reichen beide ANNEX_JOIN übereinander – eine Region, ein Netz.
func _annex_nav_polys(entry: Entry, level: int) -> Array:
	var result: Array = []
	var origin := entry.body.global_position
	for annex: Dictionary in entry.annexes:
		if int(annex["level"]) != level:
			continue
		var wid := _passage_corridor(float(annex["_wid"]))
		var length := float(annex["_len"])
		if length <= 0.0:
			continue
		var margin := maxf(float(annex["_wid"]) - wid, 0.0)
		var back := -length if bool(annex.get("_facade_end", true)) else -length + margin
		if bool(annex.get("_join_back", false)):
			back = -length - ANNEX_JOIN   # Reststücke nach einem Einsturz: an der alten Teilung geht es durchgehend weiter
		var reach := length - margin
		if bool(annex.get("_split_end", true)) and annex.get("peer") is Entry:
			reach = length + ANNEX_NAV_OVERLAP
		elif bool(annex.get("_join_front", false)):
			reach = length + ANNEX_JOIN
		if reach - back < 0.3:
			continue
		var corners := PackedVector2Array()
		# Ecken in den Achsen des Annexes (entlang, quer); der Umlaufsinn richtet _corner_faces
		for at: Vector2 in [Vector2(back, -wid), Vector2(reach, -wid), Vector2(reach, wid), Vector2(back, wid)]:
			var p := _annex_point(annex, at.x, at.y)
			corners.append(Vector2(p.x - origin.x, p.z - origin.z))
		result.append({"corners": corners})
	return result


## MÖBELFREIE SPUREN hinter jeder Öffnung der Ebene (wie _door_lanes im Erdgeschoss, Kritik 3.2): DOOR_LANE_DEPTH tief, so breit
## wie die Öffnung. Ohne sie stanzte ein schweres Möbel vor dem Brücken- oder Tunnelmund die Öffnung vom Rest der Etage ab – der
## gemessene Insel-Stillstand an Türen. Auch für Kiosk-Ausgänge (dort steht die Figur nach dem Transit).
func _opening_lanes(entry: Entry, level: int) -> Array[Rect2]:
	var lanes: Array[Rect2] = []
	for opening: Dictionary in entry.openings.get(level, []):
		var normal: Vector3 = opening["normal"]
		var corridor := maxf(float(opening["width"]) / 2.0, DOOR_CORRIDOR)
		var a := MeshFactory.side_half_length(entry.size, normal) - Config.WALL_THICKNESS
		if a <= 0.2:
			continue
		corridor = minf(corridor, a)
		var face := MeshFactory.facade_half_extent(entry.size, normal)
		var inner := face - DOOR_LANE_DEPTH
		var t := clampf(float(opening["offset"]), -a + corridor, a - corridor)
		var rect: Dictionary = InteriorFloors.rect_along(normal, t, corridor, (inner + face) / 2.0, (face - inner) / 2.0)
		var c: Vector2 = rect["center"]
		var h: Vector2 = rect["half"]
		lanes.append(Rect2(c - h, h * 2.0))
	return lanes


## DER WEG VOM DURCHGANG ZUM AUFZUG bleibt möbelfrei – nur auf Ebenen mit Öffnung (Durchgang oder Kiosk-Ausgang; sonst leer:
## jede andere Etage backt wie bisher). Möbelfreie Spuren sind dann
##   - die Verbindungen zwischen den Räumen (InteriorKit "links", die Türlücken der Trennwände) und Kabine samt Türstreifen des
##     Aufzugs (_lift_nav),
##   - je begehbarer Öffnung eine KETTE durch die Räume bis zum Aufzug (Breitensuche über Räume und Verbindungen): in jedem
##     Raum ein Winkelgang (erst entlang x, dann z, WAY_LANE_HALF breit) vom Eintrittspunkt – Vorplatz der Öffnung bzw.
##     Mitte der Verbindung – zur nächsten Verbindung bzw. zum Türstreifen des Aufzugs.
## Ein schweres Möbel darin wird nicht aus dem Netz gestanzt; die Figur schiebt es beiseite wie in den Türspuren des
## Erdgeschosses (_door_lanes, props.push_from).
## WARUM (Integrator Etappe 2, Rasterstadt SW2_CITY_HALF=2, Probe island_probe): Auf 6 von 36 Durchgangsebenen waren Mund und
## Aufzug getrennt – Möbel schnitten sie voneinander ab, die Figur kam über Brücke oder Tunnel und stand fest (6598 auf B1 und
## Etage 5: eine Möbelreihe teilte den Raum hinter der Brückentür; 5545 Etage 4, 1847 B1, 3BA0 B1, CD13 Etage 3). Mit diesen
## Spuren: 0 von 36. Die Rechtecke selbst hängen auf JEDER Etage mit Insel zusammen (69 von 69), getrennt haben nur die
## Aussparungen der Möbel. Dieselben Inseln gibt es auf Etagen OHNE Durchgang (Etage 1: 55 von 195 mit mindestens einem
## abgeschnittenen Raum) – die bleiben hier bewusst unangetastet (heutiger Stand, eigener Auftrag).
func _passage_way_lanes(entry: Entry, level: int, storey: Floor) -> Array[Rect2]:
	var lanes: Array[Rect2] = []
	var starts: Array[Vector2] = []
	# Auch KIOSK-AUSGÄNGE (passable = false, Etappe 3): Dort steht die Figur nach dem Transit, und von dort muss sie zum Aufzug
	# kommen – sonst säße sie nach dem Abstieg in einer Möbelinsel fest. Nur Ebenen mit Kiosk-Ausgang sind neu betroffen.
	for opening: Dictionary in entry.openings.get(level, []):
		var n: Vector3 = opening["normal"]
		var face := MeshFactory.facade_half_extent(entry.size, n)
		var p := n * (face - Config.WALL_THICKNESS - WAY_LANE_INTO) + n.cross(Vector3.UP) * float(opening["offset"])
		starts.append(Vector2(p.x, p.z))
	if starts.is_empty():
		return lanes
	var ways: Array = storey.link_rects.duplicate()
	var lift_rects: Array = _lift_nav(entry) if not entry.lift.is_empty() else []
	ways.append_array(lift_rects)
	for r: Variant in ways:
		if r is Dictionary and (r as Dictionary).has("center"):
			lanes.append(_rect_of(r))
	# Räume und Verbindungen als Graph: Eine Verbindung verknüpft die Räume, die sie berührt
	var rooms: Array[Rect2] = []
	for r: Variant in storey.rooms:
		if r is Dictionary and (r as Dictionary).has("center"):
			rooms.append(_rect_of(r))
	if rooms.is_empty() or lift_rects.size() < 2:
		return lanes
	var lift_door := _rect_of(lift_rects[1])   # Türstreifen vor der Kabine (InteriorFloors.lift_nav_rects)
	var links: Array[Rect2] = []
	for r: Variant in storey.link_rects:
		if r is Dictionary and (r as Dictionary).has("center"):
			links.append(_rect_of(r))
	var goal := -1
	for i in rooms.size():
		if rooms[i].grow(WAY_TOUCH).intersects(lift_door):
			goal = i
			break
	if goal < 0:
		return lanes
	for start: Vector2 in starts:
		var first := _room_at(rooms, start)
		# Breitensuche: je Raum der Vorgänger und die Verbindung dorthin
		var came := {first: [-1, -1]}
		var queue: Array[int] = [first]
		while not queue.is_empty() and not came.has(goal):
			var at: int = queue.pop_front()
			for k in links.size():
				if not links[k].intersects(rooms[at].grow(WAY_TOUCH)):
					continue
				for j in rooms.size():
					if not came.has(j) and links[k].intersects(rooms[j].grow(WAY_TOUCH)):
						came[j] = [at, k]
						queue.append(j)
		if not came.has(goal):
			continue
		# Kette rückwärts einsammeln, dann vorwärts Winkelgänge legen
		var chain: Array = []   # [Raum, Verbindung hinein]
		var step := goal
		while step >= 0:
			chain.push_front([step, int(came[step][1])])
			step = int(came[step][0])
		var from := start
		for c in chain.size():
			var room: int = chain[c][0]
			var to := lift_door.get_center() if c == chain.size() - 1 else links[int(chain[c + 1][1])].get_center()
			# beide Enden IN den Raum: Die Mitte einer Verbindung liegt in der Wandlücke zwischen zwei Raumrechtecken – ein Gang
			# auf ihrer Höhe liefe neben dem Raum her und schützte darin nichts (gemessen 6598 Etage 5)
			to = Vector2(clampf(to.x, rooms[room].position.x, rooms[room].end.x), clampf(to.y, rooms[room].position.y, rooms[room].end.y))
			from = Vector2(clampf(from.x, rooms[room].position.x, rooms[room].end.x), clampf(from.y, rooms[room].position.y, rooms[room].end.y))
			var bend := Vector2(to.x, from.y)
			lanes.append(Rect2(Vector2(minf(from.x, bend.x), from.y), Vector2(absf(bend.x - from.x), 0.0)).grow(WAY_LANE_HALF))
			lanes.append(Rect2(Vector2(bend.x, minf(bend.y, to.y)), Vector2(0.0, absf(to.y - bend.y))).grow(WAY_LANE_HALF))
			if c < chain.size() - 1:
				from = links[int(chain[c + 1][1])].get_center()
	return lanes


static func _rect_of(r: Dictionary) -> Rect2:
	var c: Vector2 = r["center"]
	var h: Vector2 = r["half"]
	return Rect2(c - h, h * 2.0)


## Raum, in dem p liegt – sonst der nächste (Vorplatz einer Öffnung liegt knapp vor dem eingerückten Raumrechteck).
static func _room_at(rooms: Array[Rect2], p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in rooms.size():
		var q := Vector2(clampf(p.x, rooms[i].position.x, rooms[i].end.x), clampf(p.y, rooms[i].position.y, rooms[i].end.y))
		var d := q.distance_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


## NavigationMesh einer Etage (lokal, Polygone auf NAV_Y): die begehbaren Rechtecke als Boden, jedes schwere Möbel
## als ausgestanzte Fläche, gebacken mit Recast. Vorher entstand das Netz nur aus den Raumrechtecken
## (InteriorFloors.build_navigation) – 76 % der Wege liefen durch ein Möbel mit Kollision.
## Gemessen: 53 x 53-m-Etage mit 165 Aussparungen in 11,7 ms, 740 Polygone. Agentenradius 0 beim Backen: Die
## Rechtecke halten schon Wandabstand (ROOM_INSET), die Aussparungen tragen ihren eigenen (FURNITURE_NAV_MARGIN);
## jeder weitere Abzug schlösse die Türlücken der Trennwände. Raster 0,25 = Raster der Karten.
## Leeres Netz (keine Rechtecke) = der Aufrufer fällt auf die Rechtecke zurück.
## GEDREHTE RECHTECKE (Annex-Hälften schräger Durchgänge): Ein Eintrag mit "corners" (vier Punkte lokal x/z, Vector2) statt
## center/half wird als Viereck gebacken. Umlaufsinn wie bei den Rechtecken unten (Schnürsenkelfläche positiv) – Recast
## nimmt nur Dreiecke, deren Normale nach oben zeigt, als begehbar; verkehrt herum gelieferte Ecken werden umgedreht.
static func _bake_floor_navigation(rects: Array, blockers: Array[Rect2]) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = InteriorFloors.NAV_GRID
	mesh.cell_height = InteriorFloors.NAV_GRID
	var faces := PackedVector3Array()
	for r: Dictionary in rects:
		if r.has("corners"):
			faces.append_array(_corner_faces(r["corners"]))
			continue
		var c: Vector2 = r["center"]
		var h: Vector2 = r["half"]
		if h.x <= 0.05 or h.y <= 0.05:
			continue
		var a := Vector3(c.x - h.x, 0.0, c.y - h.y)
		var b := Vector3(c.x + h.x, 0.0, c.y - h.y)
		var d := Vector3(c.x + h.x, 0.0, c.y + h.y)
		var e := Vector3(c.x - h.x, 0.0, c.y + h.y)
		faces.append_array(PackedVector3Array([a, b, d, a, d, e]))
	if faces.is_empty():
		return mesh
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(faces, Transform3D.IDENTITY)
	for r in blockers:
		source.add_projected_obstruction(PackedVector3Array([
			Vector3(r.position.x, 0.0, r.position.y), Vector3(r.end.x, 0.0, r.position.y),
			Vector3(r.end.x, 0.0, r.end.y), Vector3(r.position.x, 0.0, r.end.y)]), -0.5, 3.0, true)
	mesh.agent_radius = 0.0
	mesh.agent_height = 1.5
	mesh.agent_max_climb = InteriorFloors.NAV_GRID
	mesh.region_min_size = 1.0
	mesh.edge_max_error = 1.0
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var vertices := mesh.vertices
	for i in vertices.size():
		vertices[i].y = NAV_Y
	mesh.vertices = vertices
	return mesh


## Dreiecke (y = 0) eines Vierecks aus lokalen Eckpunkten, im Umlaufsinn der Rechtecke von _bake_floor_navigation
## (a, b, d / a, d, e). Entartete Vierecke (Fläche ~0) liefern nichts.
static func _corner_faces(raw: Variant) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var points := PackedVector2Array()
	if raw is PackedVector2Array:
		points = raw
	elif raw is Array:
		for item: Variant in raw:
			if item is Vector2:
				points.append(item)
	if points.size() < 3:
		return faces
	var area := 0.0
	for i in points.size():
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % points.size()]
		area += p.x * q.y - q.x * p.y
	if absf(area) < 0.02:
		return faces
	if area < 0.0:
		points.reverse()
	for i in range(1, points.size() - 1):
		faces.append(Vector3(points[0].x, 0.0, points[0].y))
		faces.append(Vector3(points[i].x, 0.0, points[i].y))
		faces.append(Vector3(points[i + 1].x, 0.0, points[i + 1].y))
	return faces


## Nur die achsparallelen Rechtecke einer Navigationsliste – der Rückfall InteriorFloors.build_navigation kennt keine
## gedrehten Vierecke ("corners"); die Annex-Hälften fehlen dann im Netz (der Rückfall greift nur, wenn Recast gar nichts liefert).
static func _plain_rects(rects: Array) -> Array:
	var plain: Array = []
	for r: Dictionary in rects:
		if r.has("center") and r.has("half"):
			plain.append(r)
	return plain


## Polygone eines lokalen Etagennetzes in Weltkoordinaten (Erdgeschoss: Blockregion der Stadtkarte, Höhe NAV_Y
## wie die Streifen, die sie ersetzen).
static func _world_polygons(mesh: NavigationMesh, center: Vector3) -> Array:
	var vertices := mesh.vertices
	var result: Array = []
	for p in mesh.get_polygon_count():
		var points := PackedVector3Array()
		for index in mesh.get_polygon(p):
			points.append(Vector3(center.x + vertices[index].x, NAV_Y, center.z + vertices[index].z))
		result.append(points)
	return result


## Legt bei der Registrierung fest, wie viele Etagen wählbar sind und wo der Fahrstuhl steht. Ein Hochhaus ist,
## was mindestens ein volles Obergeschoss hat. Die Aufzugswand: die erste aus LIFT_SIDE_ORDER, die nicht die
## Türwand ist und Platz für den Schacht samt Raum davor lässt; die Lage entlang der Wand würfelt ein eigener,
## aus der Gebäudeposition geseedeter Zufall – NICHT der Stadt-RNG, der darf sich hier nicht verschieben.
## Steht die Aufzugswand quer zur Türwand, rückt der Schacht auf die türferne Hälfte, damit er nicht im
## Türdurchgang steht. Findet sich keine Wand, bleibt das Haus ein Erdgeschoss-Haus.
## KELLER (final.md E3): Ein Haus mit basement_count > 0 bekommt den Lift auch EINGESCHOSSIG (er fährt dann nur G <-> B1/B2) –
## derselbe private, aus der Position gesäte Würfel, kein Zug aus dem Stadt-Zufall. Findet sich keine Liftwand, verliert das
## Haus seine Keller: Ohne Lift käme niemand hinunter. Das Dach-Kriterium floor_count > 1 (register) bleibt, wie es ist.
func _choose_lift(entry: Entry) -> void:
	var size := entry.size
	entry.floor_count = clampi(int(size.y / Config.FLOOR_HEIGHT + 0.001), 1, Config.MAX_FLOORS)
	if not entry.roof_spec.is_empty():
		_choose_spec_lift(entry)
		return
	if entry.floor_count < 2 and entry.basement_count == 0:
		return
	_pick_lift_wall(entry)
	if entry.lift.is_empty():
		entry.basement_count = 0


## WAHRZEICHEN (ROOF SPEC): Lift an der Wand des Liftrahmens der Spec ("lift_box", sonst die Deckbox) – fest, ohne
## Würfel. Steht der Rahmen mitten im Bau (Kaserne, Tempeltor, Turmschaft), wird der Schacht zum KIOSK in der Halle;
## der Baukasten spart die Zone aus wie bei jedem Lift (interior_kit: lift_zone). entry.lift ist lokal zum Körper.
func _choose_spec_lift(entry: Entry) -> void:
	var spec := entry.roof_spec
	var lift: Array = spec.get("lift", [])
	var box: Dictionary = spec.get("lift_box", spec.get("deck", {}))
	if lift.size() < 2 or not box.has("center") or not box.has("half"):
		return
	var c: Vector2 = box["center"]
	var h: Vector2 = box["half"]
	entry.lift_size = Vector3(h.x * 2.0, entry.size.y, h.y * 2.0)
	entry.lift_shift = Vector3(c.x, 0.0, c.y)
	entry.lift_normal = lift[0]
	entry.lift_offset = float(lift[1])
	entry.lift = _shifted(InteriorFloors.lift_rect(entry.lift_size, entry.lift_normal, entry.lift_offset), entry.lift_shift)


## Rechteck {"center", "half"} um shift (x/z) verschoben.
static func _shifted(rect: Dictionary, shift: Vector3) -> Dictionary:
	var c: Vector2 = rect["center"]
	return InteriorFloors.rect(c + Vector2(shift.x, shift.z), rect["half"])


## Liftrahmen: das Haus selbst – oder beim Wahrzeichen der Rahmen der Spec (lift_size, verschoben um lift_shift).
static func _lift_frame(entry: Entry) -> Vector3:
	return entry.size if entry.roof_spec.is_empty() else entry.lift_size


## Begehbare Aufzugsflächen (Kabine, Türstreifen), lokal zum Körper.
static func _lift_nav(entry: Entry) -> Array:
	var rects: Array = InteriorFloors.lift_nav_rects(_lift_frame(entry), entry.lift_normal, entry.lift_offset)
	if entry.roof_spec.is_empty():
		return rects
	var moved: Array = []
	for r: Dictionary in rects:
		moved.append(_shifted(r, entry.lift_shift))
	return moved


## Punkt vor der Kabinentür bzw. Kabinenmitte, lokal zum Körper (y = 0).
static func _lift_local_spot(entry: Entry) -> Vector3:
	var p := InteriorFloors.lift_spot(_lift_frame(entry), entry.lift_normal, entry.lift_offset)
	return p if entry.roof_spec.is_empty() else p + entry.lift_shift


static func _lift_local_center(entry: Entry) -> Vector3:
	var p := InteriorFloors.lift_center(_lift_frame(entry), entry.lift_normal, entry.lift_offset)
	return p if entry.roof_spec.is_empty() else p + entry.lift_shift


## Aufzugswand eines gewöhnlichen Hauses (aus _choose_lift herausgezogen, unverändert; enable_roof nutzt es auch für
## eingeschossige Zentralen). Findet sich keine Wand, bleibt das Haus ein Erdgeschoss-Haus (floor_count 1, kein Lift).
func _pick_lift_wall(entry: Entry) -> void:
	var size := entry.size
	if minf(size.x, size.z) >= LIFT_BESIDE_DOOR_FROM:
		# Großes Haus: Schacht auf der TÜRWAND, direkt neben dem Eingang. Zur Seite mit mehr Platz, sonst
		# auf die andere; die Tür selbst (DOOR_WIDTH) bleibt frei, der Baukasten hält beide Zonen ohnehin
		# getrennt (DOOR_APPROACH, LIFT_CLEARANCE). Kein Zufall nötig, also auch kein Seed.
		var door_wall := entry.door_normal
		var max_off := MeshFactory.side_half_length(size, door_wall) - Config.WALL_THICKNESS - InteriorFloors.LIFT_WIDTH / 2.0 - 0.6
		var gap := Config.DOOR_WIDTH / 2.0 + InteriorFloors.LIFT_WIDTH / 2.0 + LIFT_DOOR_GAP
		var toward := -signf(entry.door_offset) if absf(entry.door_offset) > 0.01 else 1.0
		var offset := entry.door_offset + toward * gap
		if absf(offset) > max_off:
			offset = entry.door_offset - toward * gap
		entry.lift_normal = door_wall
		entry.lift_offset = clampf(offset, -max_off, max_off)
		entry.lift = InteriorFloors.lift_rect(size, door_wall, entry.lift_offset)
		return
	var min_side := InteriorFloors.LIFT_WIDTH + 2.0 * (Config.WALL_THICKNESS + 0.6)
	var min_depth := InteriorFloors.LIFT_DEPTH + Config.WALL_THICKNESS + 2.4
	var normal := Vector3.ZERO
	for candidate: Vector3 in LIFT_SIDE_ORDER:
		if candidate == entry.door_normal:
			continue
		if MeshFactory.side_half_length(size, candidate) * 2.0 < min_side or MeshFactory.facade_half_extent(size, candidate) * 2.0 < min_depth:
			continue
		normal = candidate
		break
	if normal == Vector3.ZERO:
		entry.floor_count = 1
		return
	var rng := RandomNumberGenerator.new()
	var pos := entry.body.position
	rng.seed = hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	var max_offset := MeshFactory.side_half_length(size, normal) - Config.WALL_THICKNESS - InteriorFloors.LIFT_WIDTH / 2.0 - 0.6
	var toward_door := normal.cross(Vector3.UP).dot(entry.door_normal)
	var side := -signf(toward_door) if absf(toward_door) > 0.5 else (1.0 if rng.randf() < 0.5 else -1.0)
	entry.lift_normal = normal
	entry.lift_offset = side * rng.randf_range(0.0, maxf(0.0, max_offset))
	entry.lift = InteriorFloors.lift_rect(size, normal, entry.lift_offset)


## Fußbodenhöhe einer Etage in Weltkoordinaten. Das DACH (Etage floor_count) liegt nicht im Etagenraster,
## sondern auf der Oberkante der Dachplatte – bei krummer Bauhöhe bis knapp drei Meter über der obersten Etage. Diese eine Stelle regelt Ausstieg, Einrasten, Klickziel und Türgeräusch mit.
func _floor_world_y(entry: Entry, level: int) -> float:
	# Dach GENAU auf floor_count (früher ">=": die Kellerebenen 28/29 liegen intern darüber und wären sonst Dach)
	if entry.rooftop and level == entry.floor_count:
		if not entry.roof_spec.is_empty():
			return entry.body.global_position.y - entry.size.y / 2.0 + entry.roof_y   # Wahrzeichen: Spec-Fußboden
		return entry.body.global_position.y + entry.size.y / 2.0 + Rooftop.DECK_HEIGHT
	# KELLER Bd: Unterkante - d x Etagenhöhe - BASEMENT_EXTRA (B1 -3,5 m, B2 -6,5 m). Die 0,5 m Zuschlag geben 2,4 m Kopfhöhe
	# unter der flachen Ground-Box (y -1 .. 0) – ohne die Weltkollision anzufassen (levels.gd, final.md E2).
	if Levels.is_basement(level):
		return entry.body.global_position.y - entry.size.y / 2.0 \
			- Levels.depth(level) * Config.FLOOR_HEIGHT - Levels.BASEMENT_EXTRA
	return entry.body.global_position.y - entry.size.y / 2.0 + level * Config.FLOOR_HEIGHT


## Etage bauen, falls sie noch fehlt – alles auf einmal: Modell (Baukasten oder Ersatz), Aufzug, Navigation
## des Obergeschosses, Kollision des ganzen Gebäudes neu. Der Zufall hängt an Gebäudeposition UND Etagennummer,
## dieselbe Etage sieht also bei jedem Start und jedem Betreten gleich aus.
func _ensure_floor(entry: Entry, level: int) -> Floor:
	if entry.floors.has(level):
		return entry.floors[level]
	if entry.interior == null:
		entry.interior = Node3D.new()
		entry.interior.name = entry.body.name + "_Interior"
		entry.interior.position = entry.body.position
		entry.interior.visible = false
		entry.body.get_parent().add_child(entry.interior)
	if entry.rooftop and level == entry.floor_count:   # "==": Kellerebenen (28/29) liegen intern über dem Dach
		return _build_rooftop(entry)
	var cellar := Levels.is_basement(level)
	if level == PILLAR_LEVEL:
		_plan_pillars(entry)   # VOR dem Modell: der Baukasten hält die Pfeilerplätze frei (keep_clear)
	var pos := entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(pos.x * 10.0), level, roundi(pos.z * 10.0)))
	var prof_t0 := Time.get_ticks_usec()
	var model := _build_floor_model(entry, level, rng)
	var prof_model := Time.get_ticks_usec()

	var storey := Floor.new()
	storey.level = level
	storey.node = model["node"]
	storey.node.name = "Floor_%d_%s" % [level, model["use"]]  # z. B. Floor_3_office – im Szenenbaum lesbar
	storey.node.position = Vector3(0.0, _floor_world_y(entry, level) - entry.body.global_position.y, 0.0)
	storey.node.visible = false
	storey.walls = model["walls"]
	storey.rooms = model["rooms"]      # der Baukasten meldet sie ohnehin; ein Suchtrupp braucht je Raum einen Punkt
	storey.lights = model["lights"]
	storey.use = model["use"]          # merken für den Detailpass: der richtet den Kleinkram nach der Nutzung
	entry.interior.add_child(storey.node)
	# KELLER: Die Hülle (Wände in voller Höhe bis zum Boden, Schnittband, Boden- und Kappenflächen) baut der LINER
	# (underground_kit.basement_liner) – interior_kit lässt mit cellar = true Außenwände, Fensterband und Haustür weg. Er
	# hängt am Etagenknoten (blendet und verschwindet mit ihm) und steht VOR _collect_geometry, damit er mit einblendet.
	if cellar:
		storey.node.add_child(UndergroundKit.basement_liner(_ctx.materials, entry.size, _ground_world_y(entry)
			- _floor_world_y(entry, level), _portals_of(entry, level), UndergroundKit.theme_of(entry.type_key),
			_accent_of(entry)))
	# not lift.is_empty() statt floor_count > 1: bei gewöhnlichen Häusern dasselbe (Lift genau ab zwei Etagen), aber
	# eingeschossige Wahrzeichen und Zentralen mit Dachzugang haben jetzt auch einen (Kiosk in der Halle).
	# Anzeige des Aufzugs: ein Punkt je HALTESTELLE (lift_stops – mit Kellern mehr als selectable_floors), leuchtend der
	# Index dieser Ebene; ohne Keller dieselben Zahlen wie vorher (Anzahl = selectable_floors, Index = Etage).
	if not entry.lift.is_empty():
		storey.lift = InteriorFloors.build_lift(_ctx.materials, _lift_frame(entry), entry.lift_normal, entry.lift_offset,
			lift_stops(entry).size(), stop_index(entry, level))
		if not entry.roof_spec.is_empty():
			(storey.lift["node"] as Node3D).position = entry.lift_shift
		storey.node.add_child(storey.lift["node"])
		InteriorFloors.set_cabin(storey.lift, entry.cabin_floor == level, false)
		storey.lights += 1
	# FESTEINBAUTEN: Brüstung und Türpfosten bringt der Baukasten fertig gebündelt mit (interior_kit.
	# wrap_fixture), die Aufzugstüren bündeln wir hier. Beides muss VOR _collect_geometry stehen: Die Liste
	# storey.geometry ist es, über die _apply_fade beim Aufschneiden die Deckkraft setzt – was danach
	# umgehängt würde, fehlte darin und stünde beim Einblenden sofort voll da.
	var fixtures: Array = []
	fixtures.append_array(model.get("fixtures", []))
	_wrap_lift_doors(storey, fixtures)
	# TRAGPFEILER (nur B1): ebenfalls VOR _collect_geometry, LevelOfDetail und Sichtebene – sie blenden mit der Etage ein
	if level == PILLAR_LEVEL:
		_build_pillars(entry, storey)
	_collect_geometry(storey.node, storey.geometry)
	_register_furniture(storey, model.get("pieces", []), storey.furniture_props)
	# allow_heavy = false: Ein Festeinbau bekommt KEINEN Kollisionsquader. Der Aufzugsschacht und die
	# Fensterfront haben ihre eigene Kollision (entry.railing), und ein zweiter Quader stünde zusätzlich
	# im Weg – getroffen wird ohnehin über den Zylinder, nicht über die Kollision.
	_register_furniture(storey, fixtures, storey.fixture_props, false, true)
	var prof_fix := Time.get_ticks_usec()

	# NAVIGATION DER ETAGE aus Räumen, Durchgängen und Aufzugskabine – MINUS der schweren Möbel (siehe
	# _bake_floor_navigation) – als eigene Region auf der ETAGENKARTE, auch für das Erdgeschoss.
	# Das Erdgeschoss auf der Stadtkarte zu ersetzen war der erste Versuch und ist verboten: Jede Änderung der
	# Stadtkarte löst bei Godot einen Abgleich ALLER freien Kanten paarweise aus – gemessen 6,0 bis 6,5 s
	# Standbild je betretenem Haus. Die Stadtkarte behält deshalb ihre drei Streifen (der Weg von der Straße
	# herein), drinnen läuft die Figur auf dieser Region (_sync_walker_map), hinaus über _ground_map.
	# Das Erdgeschoss bekommt dazu die Türdurchgänge bis vor die Fassade, damit es an jeder Tür beginnt.
	var rects: Array = model["rooms"] + model["links"]
	if not entry.lift.is_empty():
		rects.append_array(_lift_nav(entry))
	if level == 0:
		rects.append_array(_door_nav_rects(entry))
	storey.nav_rects = rects.duplicate()   # ohne Durchgänge – für ein späteres Neubacken (_refresh_passages)
	var lanes: Array[Rect2] = []
	if level == 0:
		lanes = _door_lanes(entry)   # hinter den Türen bleibt die Spur frei (siehe _door_lanes)
	# DURCHGÄNGE (Etappe 2): Öffnungen wie Türen durch die Wand bis vor die Fassade, davor möbelfreie Spuren, und die
	# Annex-Hälften dieser Ebene als gedrehte Rechtecke – alles in DIESE Region gebacken (flach auf NAV_Y). Ohne Durchgang
	# kommen nur leere Listen dazu: jede bisherige Etage backt bitgleich.
	rects.append_array(_passage_nav(entry, level))
	lanes.append_array(_opening_lanes(entry, level))
	storey.link_rects = model["links"]
	lanes.append_array(_passage_way_lanes(entry, level, storey))
	var blockers := _floor_blockers(entry, storey, lanes)
	blockers.append_array(_pillar_blockers(entry, level))   # Pfeiler: nie in einer Spur übergangen (man schiebt sie nicht weg)
	var nav_mesh := _bake_floor_navigation(rects, blockers)
	if nav_mesh.get_polygon_count() == 0:
		nav_mesh = InteriorFloors.build_navigation(_plain_rects(rects))   # Rückfall: ohne Aussparungen, aber begehbar
	var prof_nav := Time.get_ticks_usec()
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_layers = Config.NAV_LAYER_INTERIOR
	region.use_edge_connections = false  # hängt an keiner anderen Region – erspart dem Server die Kantensuche
	if "use_async_iterations" in region:
		region.use_async_iterations = false  # sonst kommt die Region erst eine Karten-Iteration später an
	region.set_navigation_map(floor_map)
	region.navigation_mesh = nav_mesh
	storey.node.add_child(region)
	storey.region = region
	entry.floors[level] = storey
	# Sichtweiten nachtragen. LevelOfDetail.apply() läuft EINMAL beim Start über die fertige Stadt
	# (main.gd) – eine Etage entsteht aber erst beim Betreten und war deshalb bis hier von Sichtweiten
	# und Licht-Ausblendung ausgenommen. Bei 30 Möbeln je Etage fällt das nicht auf, bei mehr schon.
	# Dieselbe Nachreichung macht lookouts.gd für seine Posten.
	_lod_later(storey.node)
	_set_interior_layer(storey.node, level)   # Keller: Untergrund-Sichtebene (Mond und Stadtlichter lassen sie aus)
	if cellar:
		_sync_portal_caps(entry, level)   # Portal-Kappen auf, wo dahinter ein Tunnel liegt
	var prof_lod := Time.get_ticks_usec()
	if level > 0 or GROUND_FLOOR_PARTITIONS:
		_rebuild_collision(entry)   # Keller (28/29) zählen hier mit: Platte, Wände und Decke entstehen erst jetzt
	var prof_col := Time.get_ticks_usec()
	floor_built.emit(entry, level)
	if _prof_on:
		var total := (Time.get_ticks_usec() - prof_t0) / 1000.0
		if total >= FLOOR_PROF_MS:
			print("FLOORPROF build %s L%d use=%s size=%.0fx%.0f total=%.1f model=%.1f fix=%.1f nav=%.1f lod=%.1f col=%.1f emit=%.1f cause=%s" % [
				entry.body.name, level, storey.use, entry.size.x, entry.size.z, total, (prof_model - prof_t0) / 1000.0,
				(prof_fix - prof_model) / 1000.0, (prof_nav - prof_fix) / 1000.0, (prof_lod - prof_nav) / 1000.0,
				(prof_col - prof_lod) / 1000.0, (Time.get_ticks_usec() - prof_col) / 1000.0, _prof_cause()])
	return storey


## Sichtweiten jetzt, Mesh-Stufen verteilt (siehe LOD_BUDGET_US). Ohne Mesh-LOD (Schalter, headless) wie bisher in einem Zug.
func _lod_later(node: Node) -> void:
	if not MeshLod.enabled():
		LevelOfDetail.apply_to(node)
		return
	LevelOfDetail.apply_to(node, false)
	_gather_lod(node)


func _gather_lod(node: Node) -> void:
	if node is CharacterBody3D:
		return
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		_lod_queue.append(node)
	for child in node.get_children():
		_gather_lod(child)


## Einmal je Bild (auch wenn die Physik in einem Bild mehrmals läuft) Mesh-Stufen nachreichen, bis LOD_BUDGET_US verbraucht ist
func _step_lods() -> void:
	var frame := Engine.get_process_frames()
	if frame == _lod_frame:
		return
	_lod_frame = frame
	var t0 := Time.get_ticks_usec()
	while not _lod_queue.is_empty() and Time.get_ticks_usec() - t0 < LOD_BUDGET_US:
		var node: Variant = _lod_queue.pop_back()
		if is_instance_valid(node) and (node as Node).is_inside_tree():
			MeshLod.apply_node(node as GeometryInstance3D)


## Auslöser fürs Protokoll: die Figur aus dem 0,1-s-Takt, sonst die Aufrufkette (nur in Debug-Läufen gefüllt)
func _prof_cause() -> String:
	if _build_cause != "":
		return _build_cause
	var parts := PackedStringArray()
	for frame: Dictionary in get_stack().slice(2, 6):
		parts.append("%s:%s" % [String(frame.get("source", "")).get_file(), String(frame.get("function", ""))])
	return "<" + ",".join(parts) + ">"


## Grundhöhe über dem Haus (Welt): die Unterkante des Körpers – dort liegen Erdgeschossboden, Gehweg bzw. Geländeplatte.
## Bis hierher reicht der Schnitt eines gezeigten Kellers (underground_spaces) und die Hülle des Liners.
func _ground_world_y(entry: Entry) -> float:
	return entry.body.global_position.y - entry.size.y / 2.0


## Lücken in der Kellerhülle (Liner): die Öffnungen der Ebene ({"normal", "offset", "width"}), leer ohne Durchgang – auch die
## nicht begehbaren (Kiosk-Ausgang: Lücke mit Portal-Kappe, siehe _sync_portal_caps). Eingetragen von add_opening.
static func _portals_of(entry: Entry, level: int) -> Array:
	var portals: Array = []
	for opening: Dictionary in entry.openings.get(level, []):
		portals.append({"normal": opening["normal"], "offset": float(opening["offset"]), "width": float(opening["width"])})
	return portals


## Leuchtfarbe der Kellerkanten: die erste Neonfarbe des Viertels (districts.gd) – fest je Viertel, kein Würfel.
static func _accent_of(entry: Entry) -> Color:
	var neon: Array = Districts.info(entry.district).get("neon", [])
	return neon[0] if not neon.is_empty() and neon[0] is Color else Districts.CYAN


## Das DACH begehbar machen – wie eine Etage, nur mit anderem Modell und anderer Höhe (siehe rooftop.gd):
## Brüstung und Aufzugshaus statt Räumen, der Aufzug an derselben Stelle wie in allen Etagen darunter, und
## eine eigene Navigationsregion auf der Dachplatte, die um die vorhandenen Dachaufbauten herumführt.
## Nichts davon entsteht im Voraus: Ein Dach wird gebaut, wenn zum ersten Mal jemand hochfährt.
func _build_rooftop(entry: Entry) -> Floor:
	if not entry.roof_spec.is_empty():
		return _build_spec_rooftop(entry)
	var level := entry.floor_count
	if entry.roof_lean:
		_clear_lift_house(entry)
	# Bringt das Haus seine eigene Brüstung mit (Attika des Cyber Labs, Rooftop.OWN_PARAPET_META), steht keine zweite
	# sichtbare darauf – Pfosten und Handlauf stünden mitten in der Attika. Die Kollision an der Deckkante bleibt.
	var parapet := not entry.body.has_meta(Rooftop.OWN_PARAPET_META)
	var deck := Rooftop.build(_ctx.materials, entry.size, entry.lift_normal, entry.lift_offset, entry.body.global_position,
		entry.roof_lean, parapet)
	var storey := Floor.new()
	storey.level = level
	storey.node = deck["node"]
	storey.node.name = "Floor_%d_rooftop" % level
	storey.node.position = Vector3(0.0, _floor_world_y(entry, level) - entry.body.global_position.y, 0.0)
	storey.node.visible = false
	storey.walls = deck["walls"]
	storey.lights = int(deck["lights"])
	entry.interior.add_child(storey.node)
	storey.lift = InteriorFloors.build_lift(_ctx.materials, entry.size, entry.lift_normal, entry.lift_offset,
		lift_stops(entry).size(), stop_index(entry, level))   # Punkte je Haltestelle (mit Kellern), siehe _ensure_floor
	storey.node.add_child(storey.lift["node"])
	InteriorFloors.set_cabin(storey.lift, entry.cabin_floor == level, false)
	storey.lights += 1
	_collect_geometry(storey.node, storey.geometry)

	# Das Deck hat keine Räume – seine Teilflächen sind die Suchpunkte einer Razzia. duplicate(), weil
	# rects gleich noch die Aufzugsflächen dazubekommt und die kein Suchziel sind.
	var deck_rects: Array = Rooftop.nav_rects(entry.size, entry.lift_normal, entry.lift_offset)
	storey.rooms = deck_rects
	var rects: Array = deck_rects.duplicate()
	var lift_rects: Array = InteriorFloors.lift_nav_rects(entry.size, entry.lift_normal, entry.lift_offset)
	rects.append_array(lift_rects)
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_layers = Config.NAV_LAYER_INTERIOR
	region.use_edge_connections = false
	if "use_async_iterations" in region:
		region.use_async_iterations = false
	region.set_navigation_map(floor_map)
	# Sperrflächen: die vorhandenen Dachaufbauten des Gebäudes UND die eigenen Lüfterkästen
	var blockers: Array = Rooftop.deck_blockers(entry.body, entry.size)
	blockers.append_array(deck["blockers"])
	# Radar einer Zentrale und Dachposten (enable_roof, reserve_roof) – nur dort gibt es welche
	for area: Dictionary in entry.roof_reserved:
		blockers.append(InteriorFloors.rect(area["center"], Vector2(area["half"]) + Vector2(Rooftop.NAV_INSET, Rooftop.NAV_INSET)))
	region.navigation_mesh = Rooftop.build_navigation(rects, blockers, lift_rects)
	storey.node.add_child(region)
	storey.region = region

	entry.floors[level] = storey
	LevelOfDetail.apply_to(storey.node)  # wie bei den Etagen: der Start-Durchgang kennt das Dach nicht
	_rebuild_collision(entry)
	floor_built.emit(entry, level)
	return storey


## WAHRZEICHEN-DACH (ROOF SPEC): wie _build_rooftop, aber alles in der Deckbox der Spec. Die Wahrzeichen tragen ihre
## Aufbauten als zusammengefasste Meshes (ein Sammel-Mesh je Material über den ganzen Kern) – Rooftop.deck_blockers sähe
## darin EIN Hindernis über das ganze Dach, und _clear_lift_house schrumpfte ganze Sammel-Meshes auf ein Tausendstel.
## Beides läuft hier NIE: Die Sperrflächen stehen in der Spec (von Hand aus den Bauskripten), dazu Aufzugshaus, Radar
## (Meta radar_anchor), reservierte Flächen und die Dachposten der Spec. Keine sichtbare Brüstung und kein Belag
## (das Wahrzeichen hat Zinnen, Ränder und Terrassenboden) – nur das unsichtbare Geländer an der Deckkante.
func _build_spec_rooftop(entry: Entry) -> Floor:
	var level := entry.floor_count
	var spec := entry.roof_spec
	var box: Dictionary = spec["deck"]
	var c: Vector2 = box["center"]
	var h: Vector2 = box["half"]
	var shift := Vector3(c.x, 0.0, c.y)                     # Deckmitte, lokal zum Körper
	var lift_rel := entry.lift_shift - shift               # Liftrahmen relativ zur Deckmitte
	var deck := Rooftop.build(_ctx.materials, Vector3(h.x * 2.0, entry.size.y, h.y * 2.0), entry.lift_normal,
		entry.lift_offset, entry.body.global_position, true, false, false, entry.lift_size, lift_rel)
	var storey := Floor.new()
	storey.level = level
	storey.node = deck["node"]
	storey.node.name = "Floor_%d_rooftop" % level
	storey.node.position = Vector3(c.x, _floor_world_y(entry, level) - entry.body.global_position.y, c.y)
	storey.node.visible = false
	# Decklicht (Rooftop.build setzt es über die Deckmitte – beim Polizei-HQ stünde es im Kommandodeck, beim Turm im
	# Schaft): an die Stelle der Spec ("light", lokal zum Körper). Es ist das erste Licht des Decks.
	if spec.has("light"):
		var light_at: Vector2 = spec["light"]
		for child in storey.node.get_children():
			if child is OmniLight3D:
				(child as OmniLight3D).position = Vector3(light_at.x - c.x, Rooftop.DECK_LIGHT_HEIGHT, light_at.y - c.y)
				break
	# Geländer und Aufzugshaus liegen lokal zur Deckmitte, die Kollision rechnet lokal zum Körper
	for wall: Dictionary in deck["walls"]:
		var moved := wall.duplicate()
		moved["center"] = Vector2(wall["center"]) + c
		storey.walls.append(moved)
	storey.lights = int(deck["lights"])
	entry.interior.add_child(storey.node)
	storey.lift = InteriorFloors.build_lift(_ctx.materials, entry.lift_size, entry.lift_normal, entry.lift_offset,
		lift_stops(entry).size(), stop_index(entry, level))
	(storey.lift["node"] as Node3D).position = lift_rel
	storey.node.add_child(storey.lift["node"])
	InteriorFloors.set_cabin(storey.lift, entry.cabin_floor == level, false)
	storey.lights += 1
	_collect_geometry(storey.node, storey.geometry)

	# Navigation lokal zur Deckmitte: EIN Rechteck über das Deck, alles darauf als Sperrfläche (um NAV_INSET gewachsen)
	var nav: Array = Rooftop.deck_nav_rects(h)
	var lift_rects: Array = []
	for r: Dictionary in InteriorFloors.lift_nav_rects(entry.lift_size, entry.lift_normal, entry.lift_offset):
		lift_rects.append(_shifted(r, lift_rel))
	var rooms: Array = []
	for r: Dictionary in nav:
		rooms.append(_shifted(r, shift))   # Suchpunkte einer Razzia (floor_points): lokal zum Körper
	# Die Deckmitte liegt auf den Wahrzeichen oft unter einem Aufbau (Kommandodeck, Turmschaft) – darum zusätzlich
	# der Platz vor der Lifttür und der Hack-Standplatz am Radar als Suchpunkte
	var exit_at := _lift_local_spot(entry)
	rooms.append(InteriorFloors.rect(Vector2(exit_at.x, exit_at.z), Vector2(0.5, 0.5)))
	if entry.body.has_meta("radar_spot") and entry.body.get_meta("radar_spot") is Vector3:
		var spot: Vector3 = entry.body.get_meta("radar_spot")
		rooms.append(InteriorFloors.rect(Vector2(spot.x, spot.z), Vector2(0.5, 0.5)))
	storey.rooms = rooms
	var rects: Array = nav.duplicate()
	rects.append_array(lift_rects)
	var grow := Vector2(Rooftop.NAV_INSET, Rooftop.NAV_INSET)
	var blockers: Array = []
	for area: Dictionary in spec.get("blockers", []):
		blockers.append(InteriorFloors.rect(Vector2(area["center"]) - c, Vector2(area["half"]) + grow))
	# Aufzugshaus über dem Schacht – Kabine und Türstreifen bleiben als geschützte Flächen (lift_rects) begehbar
	var house := _shifted(InteriorFloors.lift_rect(entry.lift_size, entry.lift_normal, entry.lift_offset), lift_rel)
	blockers.append(InteriorFloors.rect(house["center"], Vector2(house["half"]) + grow))
	for area: Dictionary in _roof_keepouts(entry):
		blockers.append(InteriorFloors.rect(Vector2(area["center"]) - c, Vector2(area["half"]) + grow))
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	region.navigation_layers = Config.NAV_LAYER_INTERIOR
	region.use_edge_connections = false
	if "use_async_iterations" in region:
		region.use_async_iterations = false
	region.set_navigation_map(floor_map)
	region.navigation_mesh = Rooftop.build_navigation(rects, blockers, lift_rects)
	storey.node.add_child(region)
	storey.region = region
	entry.floors[level] = storey
	LevelOfDetail.apply_to(storey.node)
	_rebuild_collision(entry)
	floor_built.emit(entry, level)
	return storey


## Was auf einem Dach frei bleiben muss, lokal zum Körper ({"center", "half"}, noch nicht gewachsen): das Radar der
## Zentrale (Meta radar_anchor, RADAR_FOOT), die reservierten Flächen (enable_roof, reserve_roof) und die Dachposten
## einer ROOF SPEC, die auf diesem Deck stehen.
func _roof_keepouts(entry: Entry) -> Array:
	var result: Array = entry.roof_reserved.duplicate()
	var body := entry.body
	if is_instance_valid(body) and body.has_meta("radar_anchor") and body.get_meta("radar_anchor") is Vector3:
		var foot: Vector3 = body.get_meta("radar_anchor")
		var reserved := false
		for area: Dictionary in entry.roof_reserved:
			if Vector2(area["center"]).distance_to(Vector2(foot.x, foot.z)) < 0.05:
				reserved = true
		if not reserved:
			result.append(InteriorFloors.rect(Vector2(foot.x, foot.z), Vector2(RADAR_FOOT, RADAR_FOOT)))
	if not entry.roof_spec.is_empty():
		var bottom := -entry.size.y / 2.0
		for post: Array in entry.roof_spec.get("posts", []):
			var at: Vector3 = post[0]
			if absf(at.y - entry.roof_y) < 0.5:
				result.append(post_area(Vector3(at.x, bottom + at.y, at.z), post[1]))
	return result


## Fläche eines Dachpostens (Figur samt Stellung davor), lokal zum Körper: at = Stand (lokal), outward = Blickrichtung.
## Öffentlich für lookouts.gd (dieselbe Fläche, die die Navigation meidet).
static func post_area(at: Vector3, outward: Vector3) -> Dictionary:
	var tangent := outward.cross(Vector3.UP)
	var c := at + outward * 0.15
	var ext := (tangent * 1.45).abs() + (outward * 0.6).abs()
	return InteriorFloors.rect(Vector2(c.x, c.z), Vector2(ext.x, ext.z))


## SCHLANKES DACH: Dachaufbauten des Stadtbaus (Klimageräte, Wassertank, Antenne, Turmkrone …), die dort stehen,
## wo Aufzugshaus und Ausstieg hinkommen, werden auf ein Tausendstel geschrumpft – nicht versteckt, denn
## Blinklichter und LOD schalten visible selbst. Nur Knoten direkt am Gebäudekörper und ihre Gruppen, nie ein
## anderer StaticBody3D (Aufbau "_Tier", Geländer).
## AUSGENOMMEN ist die eigene Dachkante des Hauses (Meta Rooftop.KEEP_META samt Teilbaum): Attika und Leuchtschrift des
## Cyber Labs (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“). Beim großen Labor steht der Aufzug
## neben der Haupttür, genau unter der Schrift, und die Attika läuft über die ganze Aufzugswand – beides schrumpfte sonst
## weg, sobald jemand hochfährt oder ein Flugwagen das Dach prüft (roof_landing_info baut es dafür).
func _clear_lift_house(entry: Entry) -> void:
	var deck := entry.size.y / 2.0 + Rooftop.DECK_HEIGHT
	var areas: Array = [InteriorFloors.lift_rect(entry.size, entry.lift_normal, entry.lift_offset)]
	areas.append_array(InteriorFloors.lift_nav_rects(entry.size, entry.lift_normal, entry.lift_offset))
	_shrink_in(entry.body, Transform3D.IDENTITY, deck, areas)


func _shrink_in(node: Node, xform: Transform3D, deck: float, areas: Array) -> void:
	for child in node.get_children():
		if not child is Node3D or child is StaticBody3D or child is CollisionShape3D:
			continue
		if child.has_meta(Rooftop.KEEP_META):
			continue   # eigene Dachkante des Hauses (Attika, Leuchtschrift des Cyber Labs) bleibt samt Teilbaum stehen
		var local := xform * (child as Node3D).transform
		var visual := child as VisualInstance3D
		if visual != null and not (child is Light3D):
			var box := local * visual.get_aabb()
			if box.end.y > deck + 0.05 and box.position.y < deck + 4.0:
				for area: Dictionary in areas:
					var c: Vector2 = area["center"]
					var h: Vector2 = area["half"] + Vector2(0.3, 0.3)
					if Rect2(c - h, h * 2.0).intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
						(child as Node3D).scale = Vector3.ONE * 0.001
						break
		_shrink_in(child, local, deck, areas)


## Modell einer Etage vom Baukasten (interior_kit.gd): Räume, Trennwände, Einrichtung, Licht. Die Rechtecklisten
## werden gefiltert, und liefert der Baukasten einmal keinen Knoten, springt der Ersatz-Innenraum aus
## interior_floors.gd ein – ein Fehler dort darf nie eine Fahrt abbrechen. Im Erdgeschoss ohne Trennwände
## (GROUND_FLOOR_PARTITIONS), in den Obergeschossen mit.
## KELLER: cellar = true (keine Außenwände, kein Fensterband, keine Haustür – die Hülle baut der Liner), Trennwände ja,
## dazu der Bautyp direkt (cellar_use setzt keinen use_for-Merker) und die Öffnungen der Ebene. Alle anderen Ebenen rufen
## build() genau wie vorher – ein zusätzlicher type_key änderte dort bei Zentralen den Bautyp (use_for fällt dort aus).
func _build_floor_model(entry: Entry, level: int, rng: RandomNumberGenerator) -> Dictionary:
	var use := _use_for(entry, level, rng)
	var result: Dictionary
	if Levels.is_basement(level):
		# TRAGPFEILER (B1): ihre Plätze samt Saum als keep_clear – keine Wand, kein Möbel, kein Kleinkram darauf
		var keep: Array = []
		if level == PILLAR_LEVEL:
			keep = PillarKit.keep_rects(entry.pillars)
		result = InteriorKit.build(_ctx.materials, entry.size, use, level, entry.door_normal, entry.door_offset,
			entry.lift.duplicate(), rng, true, [], entry.district, entry.type_key, entry.openings.get(level, []), true, keep)
	else:
		# Öffnungen der Ebene (Brückentür, Etappe 2) an den Baukasten: Vorplatz, Lücke im Fensterband, Portalrahmen. type_key
		# bleibt bewusst leer wie bisher (siehe oben); ohne Öffnung ist openings [] = die Vorgabe, die Etage also bitgleich.
		result = InteriorKit.build(_ctx.materials, entry.size, use, level, entry.door_normal, entry.door_offset,
			entry.lift.duplicate(), rng, level > 0 or GROUND_FLOOR_PARTITIONS, entry.extra_doors if level == 0 else [],
			entry.district, "", entry.openings.get(level, []))
	if not result.get("node") is Node3D:
		push_warning("building_interiors: interior_kit.build() liefert keinen Knoten (%s, Etage %d) – Ersatz-Innenraum" % [use, level])
		result = InteriorFloors.build_fallback(_ctx.materials, entry.size, level, entry.door_normal, entry.door_offset,
			entry.lift, entry.lift_normal, entry.lift_offset, rng)
	if level == 0 and entry.no_street_door:
		_plug_sealed_door(entry, result["node"])
	return {
		"node": result["node"],
		"rooms": InteriorFloors.valid_rects(result.get("rooms")),
		"links": InteriorFloors.valid_rects(result.get("links")),
		"walls": InteriorFloors.valid_rects(result.get("walls")),
		"lights": int(result.get("lights", 0)),
		"pieces": result.get("pieces", []),
		# Festeinbauten der Hülle (Brüstung, Türpfosten – interior_kit bündelt sie beim Bau). Der
		# Ersatz-Innenraum kennt sie nicht und liefert hier nichts: Seine Fensterbänder bleiben
		# unzerstörbar, er springt aber nur ein, wenn der Baukasten gar keinen Knoten liefert.
		"fixtures": result.get("fixtures", []),
		"use": use,
	}


## ZUGEMAUERTE HAUSTÜR im aufgeschnittenen Erdgeschoss (nur no_street_door): Der Baukasten baut im Erdgeschoss IMMER eine
## Türlücke an door_normal (interior_kit.build: has_door = level 0) – bei einem Haus ohne offene Tür stünde dort eine Lücke in
## der Wand, durch die man von oben hinaussieht, während die Kollision zu ist. Hier kommt ein Pfropfen in die Lücke: Wandstück in
## der Wandfarbe des Baukastens (Material der ersten „Wall“ geliehen, nie verändert) und quer darüber ein Riegel in der
## Privatfarbe (rot gedämpft wie eine Türfläche) – liest sich als „verriegelt“. Die Türpfosten bleiben als Rahmen stehen; die
## Lichtlache vor der Tür (DoorSpill) geht weg, durch eine Mauer fällt kein Licht. Teilversiegelte Häuser brauchen das nicht:
## Dort bekommt der Baukasten nur offene Türen (_seal_doors), die versiegelten Fronten sind gewöhnliche Wand.
func _plug_sealed_door(entry: Entry, node: Variant) -> void:
	if not node is Node3D:
		return
	var root: Node3D = node
	var wall_mat: Material = null
	for child: Node in root.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("Wall") and wall_mat == null:
			wall_mat = (child as MeshInstance3D).material_override
		elif String(child.name).begins_with("DoorSpill"):
			root.remove_child(child)
			child.queue_free()
	if wall_mat == null:
		wall_mat = _ctx.materials.make(Color(0.22, 0.22, 0.27), 0.8, 0.0)
	var n := entry.door_normal
	var tangent := n.cross(Vector3.UP)
	var thickness := Config.WALL_THICKNESS
	var height := InteriorKit.CUTAWAY_WALL_HEIGHT
	var at := n * (MeshFactory.facade_half_extent(entry.size, n) - thickness / 2.0) + tangent * entry.door_offset
	var plug := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(Config.DOOR_WIDTH + 0.02, height, thickness, n)),
		wall_mat, at + Vector3(0.0, height / 2.0, 0.0), true)
	plug.name = "SealedDoor"
	root.add_child(plug)
	var bar := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(Config.DOOR_WIDTH - 0.1, 0.16, 0.04, n)),
		_sealed_bar_material(), at - n * (thickness / 2.0 + 0.02) + Vector3(0.0, height * 0.55, 0.0), false)
	bar.name = "SealedDoorBar"
	root.add_child(bar)


## Nutzung einer Etage: Zentralen einer Fraktion bekommen Büros und Labore (interior_floors.use_key), alle anderen
## Häuser die Verteilung des Baukastens (Läden und Bars unten, oben Büros und Wohnungen je nach Grundriss). Beide
## würfeln genau EINMAL, damit der rng für build() an derselben Stelle steht – sonst sähe die Etage anders aus.
## KELLER würfeln ihre Nutzung über InteriorKit.cellar_use (Lager, Server, Club, Klinik ... nach Bautyp) – auch unter einer
## Zentrale. Ebenfalls genau EIN Wurf, zuerst.
func _use_for(entry: Entry, level: int, rng: RandomNumberGenerator) -> String:
	if Levels.is_basement(level):
		return InteriorKit.cellar_use(entry.size, rng, entry.type_key)
	if entry.faction != "":
		return InteriorFloors.use_key(entry.public, entry.faction, level, rng)
	return InteriorKit.use_for(entry.size, level, entry.public, rng, entry.type_key)


# ==============================================================================
#  DAS HAUS UNTER DER MAUS (Wunsch 2026-10-04)
# ==============================================================================

## „Jedes Gebäude in meiner Reichweite als Wire, sobald ich mit der Maus darüber fahre – ich will mit der Sniper Leute aus anderen
## Etagen rausschießen können.“ combat.gd löst für Agenten mit gezogener Waffe den Mausstrahl auf, prüft die Reichweite und
## meldet das Haus hier (entry = null: keins). Daraus folgt dreierlei:
##   - das Haus steht als kräftiges Gitter da (_reconcile_wire), ohne Schatten – sonst stünden die Leute darin im Schatten ihres
##     eigenen, unsichtbaren Hauses,
##   - floor_life.peek bevölkert die Etagen, die der Mausstrahl im Haus durchquert (hover_levels), solange die Maus darauf ruht,
##   - hover_rids/hover_box lassen target_info die Leute im Gitter wählbar machen. Der Schuss bleibt physisch: Fenster offen, Wände und Möbel
##     als Deckung.
## Ein Haus zugleich. ray_from/ray_dir: der Mausstrahl, aus dem hover_levels entsteht (bei jedem Aufruf neu).
func set_hover(entry: Entry, ray_from := Vector3.ZERO, ray_dir := Vector3.ZERO) -> void:
	if entry != null and (not entries.has(entry) or not is_instance_valid(entry.body)):
		entry = null
	if entry != hover_entry:
		_show_guides(hover_entry, false)
		hover_entry = entry
		_show_guides(entry, true)
		hover_levels.clear()
		hover_rids.clear()
		_hover_bodies = {}
		hover_box = AABB()
		if entry != null:
			for body in shell_bodies(entry):
				_hover_bodies[body] = true
				if body is CollisionObject3D:
					hover_rids.append((body as CollisionObject3D).get_rid())
			hover_box = AABB(entry.body.global_position - entry.size * 0.5, entry.size)
		_reconcile_wire()
	if entry != null:
		hover_levels = _chord_levels(entry, ray_from, ray_dir)
		_ensure_prop_signal()
		_update_cover(entry)


## Übersetzt den Kanten-Shader beim Start, sonst ruckelt das erste Gitter eines Spiels (Haus unter der Maus, Sichtblocker, betretenes
## Haus): Die Sonde ist ein Quader weit unter der Stadt und verschwindet nach ein paar Bildern wieder – dieselbe Idee wie
## ConversionFx.prewarm. Das Material ist ein eigener Treffer-Quader mit denselben Render-Einstellungen wie jedes Gitter.
func prewarm_wire() -> void:
	prewarm_floors()   # Etagen-Baukasten gleich mit (main.gd ruft prewarm_wire im Ladeschirm)
	var material := ShaderMaterial.new()
	material.shader = XRAY_EDGES
	material.render_priority = Material.RENDER_PRIORITY_MAX
	var probe := MeshInstance3D.new()
	probe.name = "WireProbe"
	probe.mesh = BoxMesh.new()
	probe.material_override = material
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	probe.top_level = true   # Position gilt in Weltkoordinaten, auch wenn dieser Knoten kein Node3D ist
	probe.position = Vector3(0.0, -80.0, 0.0)
	add_child(probe)
	var tween := probe.create_tween()
	tween.tween_interval(0.5)
	tween.tween_callback(probe.queue_free)


## LEISTUNG (Stufe 1, 2026-10-26): ETAGEN-BAUKASTEN IM LADESCHIRM VORWÄRMEN. Gemessen (Sonde floor_probe, 11x11, kalt/warm):
## Die ERSTE Etage einer Sitzung kostete 265–360 ms (davon ~95 % im Baukasten, interior_kit.build), die erste Etage jeder weiteren
## Nutzung 60–80 ms, warm dagegen 3–35 ms. Im Gefecht öffnete z. B. ein Polizeitrupp seine Zentrale (Trupp_Police -> PoliceHQCore)
## und das Spiel stand 360 ms. Hier wird je Nutzung (interior_kit.USES) ein Wegwerf-Erdgeschoss und ein Obergeschoss samt
## Detailpass gebaut und sofort freigegeben – nie im Baum, ohne Navigation, Kollision, Möbelanmeldung oder Signal. Gewürfelt wird
## nur aus eigenen RNGs (fester PREWARM_SEED); der Stadt-RNG und jede echte Etage bleiben unberührt (deren Würfel hängt an Haus
## und Etage, nicht an der Reihenfolge).
const PREWARM_SEED := 77031
const PREWARM_SIZE := Vector3(22.0, 9.0, 16.0)


func prewarm_floors() -> void:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	var count := 0
	for use: String in InteriorKit.USES:
		for level: int in [0, 1]:
			rng.seed = hash([PREWARM_SEED, use, level])
			var district := "vergnuegen" if use == "club" or use == "bar" else ""
			var result: Dictionary = InteriorKit.build(_ctx.materials, PREWARM_SIZE, use, level, Vector3.BACK, 0.0, {}, rng,
				level > 0, [], district, "", [])
			var rooms := InteriorFloors.valid_rects(result.get("rooms"))
			if level == 1 and not rooms.is_empty():
				var detail := InteriorDetail.build(rooms, use, rng, _ctx.materials)
				if detail != null:
					detail.free()
			var node: Variant = result.get("node")
			if node is Node:
				(node as Node).free()
			count += 1
	print("Etagen-Baukasten vorgewaermt: %d Etagen in %.0f ms" % [count, (Time.get_ticks_usec() - t0) / 1000.0])


## Die Etagenplatten des Hauses unter der Maus ein- oder ausblenden (siehe GUIDE_*), im Takt der Strichzeichnung. Gebaut wird beim
## ersten Mal, danach nur über die Deckkraft ihres eigenen Materials geschaltet; mit dem Haus gehen sie in remove_building.
func _show_guides(entry: Entry, on: bool) -> void:
	if entry == null:
		return
	var node: Node3D = _guides.get(entry)
	if node == null:
		if not on or not is_instance_valid(entry.body):
			return
		node = Node3D.new()
		node.name = "HoverGuides"
		node.visible = false
		add_child(node)
		var material := ShaderMaterial.new()
		material.shader = XRAY_EDGES
		material.render_priority = Material.RENDER_PRIORITY_MAX
		material.set_shader_parameter("intensity", GUIDE_INTENSITY)
		material.set_shader_parameter("fill", GUIDE_FILL)
		material.set_shader_parameter("line_width", GUIDE_WIDTH)
		material.set_shader_parameter("amount", 0.0)
		node.set_meta("material", material)
		var cover := ShaderMaterial.new()
		cover.shader = XRAY_EDGES
		cover.render_priority = Material.RENDER_PRIORITY_MAX
		cover.set_shader_parameter("edge_color", COVER_COLOR)
		cover.set_shader_parameter("intensity", COVER_INTENSITY)
		cover.set_shader_parameter("fill", COVER_FILL)
		cover.set_shader_parameter("line_width", COVER_WIDTH)
		cover.set_shader_parameter("amount", 0.0)
		node.set_meta("cover_material", cover)
		node.set_meta("covered", {})
		var box := BoxMesh.new()
		box.size = Vector3(entry.size.x, GUIDE_THICKNESS, entry.size.z)
		var at := entry.body.global_position
		var bottom := at.y - entry.size.y * 0.5
		for level in range(1, entry.floor_count):
			var plate := MeshInstance3D.new()
			plate.mesh = box
			plate.material_override = material
			plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plate.position = Vector3(at.x, bottom + level * Config.FLOOR_HEIGHT, at.z)
			node.add_child(plate)
		_guides[entry] = node
	var shader_material: ShaderMaterial = node.get_meta("material")
	var from := float(shader_material.get_shader_parameter("amount"))
	if node.has_meta("tween"):
		var running: Tween = node.get_meta("tween")
		if running != null and running.is_valid():
			running.kill()
	var cover_material: ShaderMaterial = node.get_meta("cover_material")
	if on:
		node.visible = true
		_clear_cover(node)   # neu aufbauen: Seit dem letzten Mal kann Möbel kaputtgegangen sein
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var to := 1.0 if on else 0.0
	tween.tween_method(_set_guide_amount.bind(shader_material, cover_material), from, to,
		maxf(0.05, (WIRE_FADE_IN if on else WIRE_FADE_OUT) * absf(to - from)))
	if not on:
		tween.tween_callback(_finish_guides.bind(node))
	node.set_meta("tween", tween)


func _set_guide_amount(value: float, plates: ShaderMaterial, cover: ShaderMaterial) -> void:
	plates.set_shader_parameter("amount", value)
	cover.set_shader_parameter("amount", value)


func _finish_guides(node: Node3D) -> void:
	if is_instance_valid(node):
		node.visible = false
		_clear_cover(node)


## Die Deckung des Hauses unter der Maus (siehe COVER_*): für jede gebaute Etage, die noch keine hat, ein MultiMesh aus Kästen –
## Trennwände (volle Höhe bis unter die Decke) und höhere Möbel (ihre Stellfläche). Läuft mit jedem set_hover, damit Etagen, die die
## Vorschau eben erst gebaut hat, nachziehen; je Etage nur einmal.
func _update_cover(entry: Entry) -> void:
	var node: Node3D = _guides.get(entry)
	if node == null or not node.has_meta("covered") or not hover_cover:
		return
	if _cover_dirty:
		_cover_dirty = false
		_clear_cover(node)   # Möbel ist kaputtgegangen: Kästen neu aufbauen, damit keine Deckung gezeigt wird, die keine ist
	var covered: Dictionary = node.get_meta("covered")
	var material: ShaderMaterial = node.get_meta("cover_material")
	var at := entry.body.global_position
	var bottom := at.y - entry.size.y * 0.5
	for level: int in entry.floors.keys():
		if level < 0 or level >= entry.floor_count or covered.has(level):
			continue
		var storey: Floor = entry.floors[level]
		var floor_y := bottom + level * Config.FLOOR_HEIGHT
		var boxes: Array[Transform3D] = []
		for wall: Dictionary in storey.walls:
			var c: Vector2 = wall["center"]
			var h: Vector2 = wall["half"]
			var height := float(wall.get("height", Config.FLOOR_HEIGHT - FLOOR_SLAB))
			boxes.append(Transform3D(Basis.from_scale(Vector3(h.x * 2.0, height, h.y * 2.0)),
				Vector3(at.x + c.x, floor_y + height * 0.5, at.z + c.y)))
		for prop in storey.furniture_props:
			if prop.destroyed or prop.removed or prop.toppled or prop.no_trace or prop.height < COVER_MIN_HEIGHT:
				continue
			var center := Vector3(prop.position.x, prop.position.y + prop.height * 0.5, prop.position.z)
			var size := Vector3(prop.radius * 2.0, prop.height, prop.radius * 2.0)
			if prop.rect.size.x > 0.05 and prop.rect.size.y > 0.05:
				size = Vector3(prop.rect.size.x, prop.height, prop.rect.size.y)
				center = Vector3(prop.rect.get_center().x, prop.position.y + prop.height * 0.5, prop.rect.get_center().y)
			boxes.append(Transform3D(Basis.from_scale(size), center))
		var instance_node: MultiMeshInstance3D = null
		if not boxes.is_empty():
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			var unit := BoxMesh.new()
			unit.size = Vector3.ONE
			multimesh.mesh = unit
			multimesh.instance_count = boxes.size()
			for i in boxes.size():
				multimesh.set_instance_transform(i, boxes[i])
			instance_node = MultiMeshInstance3D.new()
			instance_node.multimesh = multimesh
			instance_node.material_override = material
			instance_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(instance_node)
		covered[level] = instance_node


## Meldet props.gd ein zerstörtes Möbelstück im Haus unter der Maus? Dann zeichnet _update_cover die Deckung neu.
func _ensure_prop_signal() -> void:
	if _prop_signal or props == null or not props.has_signal("prop_destroyed"):
		return
	props.prop_destroyed.connect(_on_prop_destroyed)
	_prop_signal = true


func _on_prop_destroyed(position: Vector3, kind: String) -> void:
	if kind == "furniture" and hover_entry != null and hover_box.grow(1.0).has_point(position):
		_cover_dirty = true


## Die Deckungskästen eines Hauses wieder abbauen (Platten bleiben).
func _clear_cover(node: Node3D) -> void:
	var covered: Dictionary = node.get_meta("covered") if node.has_meta("covered") else {}
	for level in covered.keys():
		var instance_node = covered[level]
		if instance_node != null and is_instance_valid(instance_node):
			instance_node.queue_free()
	covered.clear()


## Das Haus, zu dem ein Kollisionskörper gehört: der Körper selbst, sein Aufsatz (_Tier, ein Kind des Körpers) oder ein verbundener
## Teil (Entry.linked). null bei allem anderen (Laterne, Werbesäule, Wahrzeichenteil ohne Eintrag) und bei einem eingestürzten Haus.
func entry_of_collider(collider: Object) -> Entry:
	var node := collider as Node
	while node != null:
		var entry: Entry = _by_body.get(node)
		if entry == null:
			entry = _linked_owner.get(node)
		if entry != null:
			return entry if entries.has(entry) else null
		node = node.get_parent()
	return null


## Alle festen Körper eines Hauses: sein Körper, die Aufsätze darauf (der abgesetzte Turm ist ein eigener Körper) und die
## verbundenen Teile samt deren Aufsätzen. Nur Körper auf LAYER_BUILDINGS – das Geländer (LAYER_RAILING) hält keine Kugel auf.
func shell_bodies(entry: Entry) -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	var roots: Array[Node3D] = [entry.body]
	for other in entry.linked:
		if is_instance_valid(other):
			roots.append(other)
	for root in roots:
		bodies.append(root)
		for child in root.get_children():
			if child is CollisionObject3D and ((child as CollisionObject3D).collision_layer & Config.LAYER_BUILDINGS) != 0:
				bodies.append(child as Node3D)
	return bodies


## Steht dieses Haus gerade nur deshalb als Gitter da, weil es die Sicht auf einen Agenten verdeckt (und nicht, weil die Maus darauf
## zeigt)? Dann darf der Mausstrahl hindurch zum Haus dahinter (combat._hover_pick).
func is_sight_blocker(entry: Entry) -> bool:
	if entry == hover_entry:
		return false
	for body in shell_bodies(entry):
		if _occluder_wire.has(body):
			return true
	return false


## Die Etagen, die der Mausstrahl im Haus durchquert, in der Reihenfolge, in der er sie erreicht (die vorderste zuerst), höchstens
## HOVER_MAX_LEVELS. Eine Figur auf Etage L steht auf lo.y + L x Etagenhöhe und reicht HOVER_BODY_HEIGHT hoch – das Stück des
## Strahls im Haus (Schnitt mit dem Kasten) wird gegen dieses Band jeder Etage gehalten. Das Erdgeschoss ist immer dabei.
func _chord_levels(entry: Entry, from: Vector3, dir: Vector3) -> Array[int]:
	var levels: Array[int] = []
	if dir.length_squared() < 0.5:
		return levels
	var center := entry.body.global_position
	var lo := center - entry.size * 0.5
	var hi := center + entry.size * 0.5
	var t_in := 0.0
	var t_out := 1000.0
	for axis in 3:
		if absf(dir[axis]) < 0.00001:
			if from[axis] < lo[axis] or from[axis] > hi[axis]:
				return levels
			continue
		var t_a := (lo[axis] - from[axis]) / dir[axis]
		var t_b := (hi[axis] - from[axis]) / dir[axis]
		t_in = maxf(t_in, minf(t_a, t_b))
		t_out = minf(t_out, maxf(t_a, t_b))
	if t_in > t_out:
		return levels
	var found: Array = []   # [t, Etage]
	for level in range(0, entry.floor_count):
		var base_y := lo.y + level * Config.FLOOR_HEIGHT
		var t0: float
		var t1: float
		if absf(dir.y) < 0.0001:
			if from.y < base_y - 0.3 or from.y > base_y + HOVER_BODY_HEIGHT + 0.3:
				continue
			t0 = t_in
			t1 = t_out
		else:
			var ta := (base_y - from.y) / dir.y
			var tb := (base_y + HOVER_BODY_HEIGHT - from.y) / dir.y
			t0 = minf(ta, tb)
			t1 = maxf(ta, tb)
		if t1 < t_in or t0 > t_out:
			continue
		found.append([maxf(t0, t_in), level])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(found.size(), HOVER_MAX_LEVELS):
		levels.append(int(found[i][1]))
	# Das ERDGESCHOSS ist immer dabei (Nutzerfrage: „warum hat das Erdgeschoss keine Möbel im Wireframe?“): Es kostet am wenigsten (keine
	# Kollision, keine Bewohner – floor_life baut es nur) und seine Möbel sind genauso Deckung wie die der Obergeschosse.
	if not levels.has(0):
		levels.append(0)
	return levels


## Häuser, die gerade die Sicht auf einen Agenten verdecken, als Strichzeichnung zeigen (siehe OCCLUDER_*).
func _update_occluders() -> void:
	_bridge_cover = {}   # _collect_blockers füllt es neu (nur Strahlen auf Ausgewählte)
	# ZIELFERNROHR (2026-11-25): im Visier keine Sichtblocker (scope_view), sonst wie bisher
	_occluder_wire = {} if (scope_view or xray_camera == null or not is_instance_valid(xray_camera) or _xray) else _collect_blockers()
	_reconcile_wire()
	_reconcile_bridges()


## Die Häuser, die gerade die Sicht auf einen Agenten verdecken: Körper -> true (siehe _update_occluders).
func _collect_blockers() -> Dictionary:
	var space := xray_camera.get_world_3d().direct_space_state
	var from := xray_camera.global_position
	var blocking := {}
	var cars := {}   # jeder Wagen nur einmal, auch wenn der ganze Trupp darin sitzt
	for agent in _agents:
		if not is_instance_valid(agent):
			continue
		if agent.has_meta(&"net_fog"): continue   # Versus 0.9 (E1) (2026-11-22), A15: Verborgene machen kein Haus durchsichtig
		var car = agent.get("in_vehicle")
		if car != null:
			# INSASSEN sind unsichtbar – der Strahl geht auf ihren Wagen, sofern ein AUSGEWÄHLTER darin sitzt.
			# Ein fliegender Flugwagen (duck-typed: flyer und nicht parked) bekommt drei Strahlen – Mitte, Bug
			# und Heck –, sonst verschwindet er in 25 m Höhe hinter jedem Turm, obwohl man ihn gerade steuert.
			# Ein Bodenwagen bekommt einen, so viel wie der Agent zu Fuß (vorher bekam ein Insasse gar keinen).
			if not bool(agent.get("selected")) or cars.has(car) or not is_instance_valid(car.node):
				continue
			cars[car] = true
			var node: Node3D = car.node
			var mid: Vector3 = node.global_position + Vector3.UP * OCCLUDER_CAR_LIFT
			_block_ray(space, from, mid, blocking, _bridge_cover)
			if bool(car.flyer) and not bool(car.parked):
				var reach: Vector3 = car.heading * (car.half_length * OCCLUDER_CAR_ENDS)
				_block_ray(space, from, mid + reach, blocking, _bridge_cover)
				_block_ray(space, from, mid - reach, blocking, _bridge_cover)
			continue
		if not agent.visible or bool(agent.get("displaced")):
			continue
		# Brücken blendet nur ein AUSGEWÄHLTER aus (BRIDGE_COVER_*); Häuser wie bisher jeder Agent
		_block_ray(space, from, agent.global_position + Vector3(0.0, OCCLUDER_EYE, 0.0), blocking,
			_bridge_cover if bool(agent.get("selected")) else null)
	# DEN BLICK AUF DIE ETAGE FREIRÄUMEN: Die Strahlen oben zielen nur auf den AGENTEN. Verdeckte ein
	# Nachbarhaus samt Reklame die halbe aufgeschnittene Etage, ohne den Agenten zu treffen, blieb es
	# massiv stehen – der Blick in den Laden hatte keinen freien Rahmen. Vier Strahlen auf die Ecken der
	# gezeigten Etage schalten auch diese Häuser auf Strichzeichnung.
	for entry: Entry in _occupied.keys():
		if not entry.occupied or entry.shown_floor < 0 or _shows_rooftop(entry) or not is_instance_valid(entry.body):
			continue
		var at := entry.body.global_position
		var eye := _floor_world_y(entry, entry.shown_floor) + OCCLUDER_FLOOR_EYE
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_block_ray(space, from,
					Vector3(at.x + sx * entry.size.x * 0.35, eye, at.z + sz * entry.size.z * 0.35), blocking)
	return blocking


## Der Wurzelkörper eines Hauses unter den festen Körpern: Der Aufsatz (_Tier) ist ein KIND des Hauskörpers, und der Hauskörper sammelt
## dessen Teile mit ein (_collect_geometry) – zwei Strichzeichnungen über denselben Quadern schrieben einander die Transparenz
## wieder zurück und ließen den Turm nach dem Wegfahren für immer durchsichtig stehen. Darum gibt es je Haus genau EINE.
static func _wire_root(body: Node) -> Node:
	var root := body
	var parent := body.get_parent()
	while parent is CollisionObject3D and ((parent as CollisionObject3D).collision_layer & Config.LAYER_BUILDINGS) != 0:
		root = parent
		parent = parent.get_parent()
	return root


## ABGLEICH DER STRICHZEICHNUNGEN: Was Sichtblocker und Maus zusammen verlangen, blendet zum Gitter über, alles andere wieder zurück.
## Das Haus unter der Maus gewinnt (kräftigere Linien). Ein Haus, das aufgeschnitten wird, übergibt seine Fassade an _apply_fade
## (siehe _wire_handoff): Dessen Einblendung beginnt beim Stand der Überblendung, die Linien blenden danach aus.
func _reconcile_wire() -> void:
	var want := {}   # Wurzelkörper -> true = Haus unter der Maus, false = Sichtblocker
	if not _xray:
		for body in _occluder_wire.keys():
			if is_instance_valid(body):
				var root := _wire_root(body)
				if not want.has(root):
					want[root] = false
		for body in _hover_bodies.keys():
			if is_instance_valid(body) and not _open_body(body):
				want[_wire_root(body)] = true
	for body in _wire.keys():
		var state: WireState = _wire[body]
		if not is_instance_valid(body):
			_wire.erase(body)
			continue
		if _open_body(body):
			if state.amount <= 0.0:
				_wire_release(state, false)
				_wire.erase(body)
			elif not state.handoff:
				state.handoff = true
				state.handoff_since = Time.get_ticks_msec()
				state.target = 1.0
			continue
		if state.handoff:
			continue   # das Haus schließt sich schon wieder: _step_wires räumt die Linien ab
		if want.has(body):
			state.target = 1.0
			if state.strong != bool(want[body]):
				state.strong = bool(want[body])
				_wire_style(state.edges, state.strong)
		else:
			state.target = 0.0
	# Während die Röntgen-Ansicht noch zurückgestellt wird (_xray_applied), beginnt keine neue Strichzeichnung: Sie hielte den
	# Zwischenstand der Zellen für das Original.
	if _xray_applied.is_empty():
		for body in want.keys():
			if _wire.has(body) or _open_body(body):
				continue
			var started := _wire_start(body, bool(want[body]))
			if started != null:
				_wire[body] = started
	if not _wire.is_empty():
		set_process(true)   # die Überblendung läuft in _process


## Stand der Überblendung eines Hauses (0..1, mit weichem Verlauf) – 0, wenn es nicht als Gitter dasteht. _set_cutaway beginnt damit.
func _wire_level(entry: Entry) -> float:
	var level := 0.0
	for body in shell_bodies(entry):
		var state: WireState = _wire.get(_wire_root(body))
		if state != null:
			level = maxf(level, state.amount * state.amount * (3.0 - 2.0 * state.amount))
	return level


## Linien-Material einer Strichzeichnung: kräftig für das Haus unter der Maus, sonst dieselben Werte wie das gemeinsame _xray_edges.
func _wire_style(material: ShaderMaterial, strong: bool) -> void:
	material.set_shader_parameter("intensity", HOVER_EDGE_INTENSITY if strong else 0.1)
	material.set_shader_parameter("fill", HOVER_EDGE_FILL if strong else 0.02)
	material.set_shader_parameter("line_width", HOVER_EDGE_WIDTH if strong else 1.0)


## Eine Strichzeichnung beginnen: Teile des Körpers einsammeln, für jeden massiven Quader (hoher ODER großflächiger Quader mit Schatten,
## siehe OCCLUDER_MIN_*) einen Zwilling nur mit den Kantenlinien anlegen – zunächst unsichtbar. Alles andere (Dachaufbauten, Masten,
## Schilder, Kleinteile) wird später einfach durchsichtig. Die Fassade selbst behält Material und Schatten bis zur Überblendung.
## LINIENVORLAGEN (meta "wire_source"): unsichtbare BoxMesh-Quader für einen Körper ohne eigene Quader – der Straßenkiosk ist ein
## gemischtes Mesh und blendete als Sichtblocker sonst spurlos aus (Nutzer 2026-10-20, UndergroundKit._kiosk_wire_source). Eine
## Vorlage gilt immer als massiv, wird selbst nie umgeschaltet; ihr Zwilling hängt NEBEN ihr (ein verborgener Knoten verbirgt auch
## seine Kinder), bleibt nach der Überblendung versteckt stehen und wird beim nächsten Mal wiederverwendet.
## STRASSENEINGÄNGE (Kioskkörper, meta "entrance"): jeder Quader zählt, egal wie klein (OCCLUDER_MIN_* sind für Dachaufbauten der
## Häuser gedacht – ein ganzer Kiosk ist kleiner).
func _wire_start(body: Node, strong: bool) -> WireState:
	var entrance := body.has_meta("entrance")
	if entrance:
		_ensure_wire_source(body)
	var meshes: Array[GeometryInstance3D] = []
	_collect_geometry(body, meshes)
	var state := WireState.new()
	state.body = body
	state.strong = strong
	state.amount = 0.0
	state.edges = ShaderMaterial.new()
	state.edges.shader = XRAY_EDGES
	state.edges.render_priority = Material.RENDER_PRIORITY_MAX
	state.edges.set_shader_parameter("amount", 0.0)
	_wire_style(state.edges, strong)
	for geometry in meshes:
		if geometry.has_meta("cut_material"):
			continue   # das Haus ist aufgeschnitten, seine Hülle gehört _set_wireframe
		if _in_hq_radar(geometry, body):
			continue   # das HQ-Radar auf dem Dach bleibt sichtbar – oft ist es gerade das Ziel unter der Maus
		var box: BoxMesh = null
		if geometry is MeshInstance3D:
			box = (geometry as MeshInstance3D).mesh as BoxMesh
		if geometry.has_meta("wire_source"):
			if box != null:
				state.parts.append(_wire_source_part(geometry, box, state.edges))
			continue
		var shadowless: bool = geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON) \
				== GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var solid := box != null and (entrance or (not shadowless \
				and (box.size.y >= OCCLUDER_MIN_HEIGHT or (box.size.x >= OCCLUDER_MIN_SPAN and box.size.z >= OCCLUDER_MIN_SPAN))))
		var part := {"geometry": geometry, "solid": solid, "base": geometry.transparency, "twin": null, "shadow": false}
		if solid:
			var twin := MeshInstance3D.new()
			twin.set_meta("wire_twin", true)
			twin.mesh = box
			twin.material_override = state.edges
			twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			twin.visible = false
			geometry.add_child(twin)   # dieselbe Lage wie der Quader selbst
			part["twin"] = twin
		state.parts.append(part)
	return state


## Teil einer Strichzeichnung aus einer Linienvorlage (siehe _wire_start): Zwilling neben der Vorlage in ihrer Lage, beim ersten
## Mal angelegt (meta "wire_twin_node" an der Vorlage), danach nur noch mit dem Linien-Material dieser Strichzeichnung versehen.
## "source" = true: _wire_apply schaltet die (unsichtbare) Vorlage selbst nicht um, _wire_release versteckt den Zwilling nur.
static func _wire_source_part(geometry: GeometryInstance3D, box: BoxMesh, edges: ShaderMaterial) -> Dictionary:
	var kept: Variant = geometry.get_meta("wire_twin_node") if geometry.has_meta("wire_twin_node") else null
	var twin: MeshInstance3D = kept as MeshInstance3D if is_instance_valid(kept) else null
	if twin == null:
		twin = MeshInstance3D.new()
		twin.set_meta("wire_twin", true)
		twin.mesh = box
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		twin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		geometry.get_parent().add_child(twin)
		twin.transform = geometry.transform
		geometry.set_meta("wire_twin_node", twin)
	twin.material_override = edges
	twin.visible = false
	return {"geometry": geometry, "solid": true, "source": true, "base": 0.0, "twin": twin, "shadow": false}


## LETZTER AUSWEG für einen Straßeneingang ohne Linienvorlagen und ohne eigene Quader (anderer Baukasten): je Kastenform seiner
## Kollision eine unsichtbare Vorlage am Körper – einmal nachgesehen (meta "wire_checked"), danach wie jede Vorlage benutzt.
static func _ensure_wire_source(body: Node) -> void:
	if body.has_meta("wire_checked"):
		return
	body.set_meta("wire_checked", true)
	var meshes: Array[GeometryInstance3D] = []
	_collect_geometry(body, meshes)
	for geometry in meshes:
		if geometry is MeshInstance3D and (geometry as MeshInstance3D).mesh is BoxMesh:
			return   # Vorlagen oder Quader sind da
	for child in body.get_children():
		if not (child is CollisionShape3D) or not ((child as CollisionShape3D).shape is BoxShape3D):
			continue
		var shape := child as CollisionShape3D
		var box := BoxMesh.new()
		box.size = (shape.shape as BoxShape3D).size
		var source := MeshInstance3D.new()
		source.name = "WireBoxFallback"
		source.mesh = box
		source.visible = false
		source.set_meta("wire_source", true)
		body.add_child(source)
		source.transform = shape.transform


## Gehört das Teil zum HQ-Radar (hq_radar.gd, StaticBody3D mit can_hack) unter diesem Körper?
static func _in_hq_radar(node: Node, body: Node) -> bool:
	var at := node.get_parent()
	while at != null and at != body:
		if at is StaticBody3D and at.has_method("can_hack"):
			return true
		at = at.get_parent()
	return false


## Jeden Frame: alle Strichzeichnungen ein Stück weiter überblenden; wer ganz zurück ist, wird abgebaut. Steht ein Stand still
## (angekommen), kostet er nichts: Nur eine Änderung wird auf die Teile übertragen.
func _step_wires(delta: float) -> void:
	for body in _wire.keys():
		var state: WireState = _wire[body]
		if not is_instance_valid(body):
			_wire.erase(body)
			continue
		if state.handoff:
			# Das Haus wird betreten: Die Fassade gehört jetzt _apply_fade. Die Linien bleiben, bis dessen eigene Strichzeichnung
			# (_set_wireframe) steht, und blenden dann aus.
			var entry := entry_of_collider(body)
			var done := entry == null or entry.wireframe or (not entry.occupied and entry.fade <= 0.0) \
					or Time.get_ticks_msec() - state.handoff_since > WIRE_HANDOFF_MAX_MS
			if done:
				state.target = 0.0
			state.amount = move_toward(state.amount, state.target, delta / (WIRE_FADE_OUT if done else WIRE_FADE_IN))
			state.edges.set_shader_parameter("amount", state.amount * state.amount * (3.0 - 2.0 * state.amount))
			for part: Dictionary in state.parts:
				var twin: Node = part["twin"]
				if twin != null and is_instance_valid(twin):
					(twin as MeshInstance3D).visible = state.amount > 0.004
			if state.target <= 0.0 and state.amount <= 0.0:
				_wire_release(state, false)
				_wire.erase(body)
			continue
		var seconds := WIRE_FADE_IN if state.target > state.amount else WIRE_FADE_OUT
		state.amount = move_toward(state.amount, state.target, delta / seconds)
		if state.amount != state.applied:
			state.applied = state.amount
			_wire_apply(state)
		if state.target <= 0.0 and state.amount <= 0.0:
			_wire_release(state, true)
			_wire.erase(body)


## Den Stand der Überblendung auf die Teile übertragen. Weicher Verlauf (smoothstep): Anfang und Ende laufen sanft an, statt
## mit der vollen Geschwindigkeit zu beginnen und anzustoßen.
func _wire_apply(state: WireState) -> void:
	var eased := state.amount * state.amount * (3.0 - 2.0 * state.amount)
	state.edges.set_shader_parameter("amount", eased)
	var small := minf(1.0, eased * WIRE_SMALL_SPEED)
	for part: Dictionary in state.parts:
		var geometry: GeometryInstance3D = part["geometry"]
		if not is_instance_valid(geometry):
			continue
		var base: float = part["base"]
		if bool(part["solid"]):
			if not part.has("source"):
				geometry.transparency = lerpf(base, 1.0, eased)
			var twin: Node = part["twin"]
			if twin != null and is_instance_valid(twin):
				(twin as MeshInstance3D).visible = eased > 0.004
			# Das Haus unter der Maus wirft keinen Schatten, sobald die Fassade halb weg ist: Sein Kasten läge sonst als unsichtbarer
			# Schatten über allen Leuten darin (derselbe Grund, aus dem _set_cutaway die Hülle schattenlos macht).
			if state.strong:
				var off := eased >= WIRE_SHADOW_OFF_AT
				if off != bool(part["shadow"]):
					part["shadow"] = off
					geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if off \
						else geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		else:
			geometry.transparency = lerpf(base, 1.0, small)


## Eine Strichzeichnung abbauen: Zwillinge weg und – bei restore – Transparenz und Schatten wie vorher. restore = false für ein Haus,
## das inzwischen aufgeschnitten wird: Dort schreibt _apply_fade die Transparenz selbst (zwei Schreiber ergäben Flackern).
func _wire_release(state: WireState, restore: bool) -> void:
	for part: Dictionary in state.parts:
		var twin: Node = part["twin"]
		if part.has("source"):
			if twin != null and is_instance_valid(twin):
				(twin as MeshInstance3D).visible = false   # Zwilling einer Linienvorlage bleibt für das nächste Mal
			continue
		if twin != null and is_instance_valid(twin):
			twin.queue_free()
		var geometry: GeometryInstance3D = part["geometry"]
		if restore and is_instance_valid(geometry):
			geometry.transparency = float(part["base"])
			if bool(part["shadow"]):
				geometry.cast_shadow = geometry.get_meta("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


## Alles Gitter dieses Abgleichs sofort zurück (Röntgen-Ansicht, siehe set_xray): _apply_xray_cell würde sonst den Zwischenstand der
## Überblendung als „Original“ übernehmen. Ein Haus in der Übergabe behält die Transparenz, die _apply_fade ihm gegeben hat.
func _release_wire() -> void:
	for body in _wire.keys():
		var state: WireState = _wire[body]
		_wire_release(state, is_instance_valid(body) and not state.handoff)
	_wire = {}


## Steht das Haus dieses Körpers aufgeschnitten da – oder blendet es gerade ein oder aus?
func _open_body(body: Node) -> bool:
	var entry := entry_of_collider(body)
	return entry != null and (entry.occupied or entry.wireframe or entry.fade > 0.0)


## Ein Sichtstrahl von der Kamera auf einen Punkt: Jedes Haus auf dem Weg kommt in blocking, höchstens
## OCCLUDER_RAYS hintereinander. Ein aufgeschnittenes Haus wird übersprungen, nicht abgebrochen – hinter
## ihm kann noch ein Nachbar stehen, der den Blick nimmt.
## BRÜCKEN (BRIDGE_COVER_*) kommen nie in blocking: Der Strahl geht durch sie hindurch (sie zählen nicht gegen
## OCCLUDER_RAYS); nur wenn bridges übergeben ist (Strahl auf einen Ausgewählten), wird die Hälfte dort vermerkt.
func _block_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, blocking: Dictionary,
		bridges: Variant = null) -> void:
	var skip: Array[RID] = []
	var houses := 0
	for i in OCCLUDER_RAYS + BRIDGE_RAY_EXTRA:
		if houses >= OCCLUDER_RAYS:
			return
		var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_BUILDINGS)
		query.exclude = skip
		# Steckt die KAMERA selbst in einem Haus (bei 50° Neigung und Zoom 38 liegt sie oft mitten in einem 60-m-Turm),
		# meldet ein Strahl dieses Haus nur mit hit_from_inside – gemessen: ohne die Zeile 0 statt 1 Gitter.
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return
		var body = hit["collider"]
		if not (body is Node3D):
			return
		skip.append(body.get_rid())
		if _is_bridge(body):
			if bridges is Dictionary:
				(bridges as Dictionary)[body] = true
			continue
		houses += 1
		var entry: Entry = _by_body.get(body)
		if entry != null and entry.occupied:
			continue   # steht ohnehin aufgeschnitten da
		blocking[body] = true


## Eine Brückenhälfte (skybridge_kit: meta "bridge"; Ersatzbau von passages: Name BridgeHalf… mit meta "passage")?
static func _is_bridge(body: Node) -> bool:
	return body.has_meta("bridge") or (body.has_meta("passage") and String(body.name).begins_with("BridgeHalf"))


## Hälften, die gerade einen Ausgewählten verdecken, beginnen ihre sanfte Ausblendung (_step_bridges blendet sie aus und,
## sobald sie nicht mehr verdecken, wieder ein).
func _reconcile_bridges() -> void:
	for body in _bridge_cover.keys():
		if is_instance_valid(body) and not _bridge_fade.has(body) and not (body as Node).has_meta("falling"):
			_bridge_fade[body] = 0.0
	if not _bridge_fade.is_empty():
		set_process(true)


## Jeden Frame: sanfte Ausblendung der Brückenhälften weiterführen; wer ganz zurück ist, fällt aus der Liste. Eine
## abstürzende Hälfte (SkybridgeKit.drop_half, meta "falling") blendet ihr Wrack selbst aus – hier nicht dazwischenschreiben.
func _step_bridges(delta: float) -> void:
	for body in _bridge_fade.keys():
		if not is_instance_valid(body) or (body as Node).has_meta("falling"):
			_bridge_fade.erase(body)
			continue
		var target := 1.0 if _bridge_cover.has(body) else 0.0
		var now: float = _bridge_fade[body]
		var next := move_toward(now, target, delta / BRIDGE_COVER_FADE)
		if next != now:
			_bridge_fade[body] = next
			_apply_bridge_fade(body as Node, next)
		if next <= 0.0 and target <= 0.0:
			_bridge_fade.erase(body)


## Stand der Ausblendung auf die Teile einer Hälfte: das Deck (BoxMesh) bis BRIDGE_COVER_DECK, Rahmen und Endgeländer bis
## BRIDGE_COVER_FRAME; Glas (additiv, verdeckt nie) und Schild bleiben, wie sie sind.
static func _apply_bridge_fade(body: Node, amount: float) -> void:
	var eased := amount * amount * (3.0 - 2.0 * amount)
	for child in body.get_children():
		if not (child is GeometryInstance3D) or child is Label3D or String(child.name) == "Glass":
			continue
		var deck := String(child.name) == "Deck" or (child is MeshInstance3D and (child as MeshInstance3D).mesh is BoxMesh)
		(child as GeometryInstance3D).transparency = (BRIDGE_COVER_DECK if deck else BRIDGE_COVER_FRAME) * eased


## NUR DIE GEZEIGTE ETAGE ZEIGT LEUTE. In einem aufgeschnittenen Haus sieht man von oben in genau eine Etage;
## Bewohner und Passanten der anderen standen bisher sichtbar in der Luft darüber oder darunter – verwirrend,
## und bei einem Turm mit acht bewohnten Etagen ein Gewimmel ohne Boden. Wir fassen nur Figuren an, die wir
## selbst versteckt haben (_floor_hidden): Aufzugsfahrten und der Displacertron blenden auch aus, und deren
## Zustand dürfen wir nicht überschreiben.
## KELLER: Wer unter der Erde steht, ist versteckt, solange sein Keller nicht gezeigt wird – auch in einem Haus, das gerade
## niemand aufgeschnitten hat (Missionswache, Bewohner). Sonst stünde er sichtbar im Schnitt eines Nachbarkellers oder
## unter einer Stelle, an der der Boden gerade offen ist.
func _update_floor_visibility() -> void:
	for walker in _agent_buildings.keys():
		if not is_instance_valid(walker):
			_floor_hidden.erase(walker)
			continue
		if _walk_transits.has(walker):
			# AUF DER KIOSKTREPPE immer sichtbar (Nutzer: „nicht beamen“) – auch wenn ihr gebuchtes Haus gerade eine andere Etage
			# zeigt (der Ausgewählte steht schon oben): Man sieht sie die Stufen hinaufgehen, nicht aus dem Nichts auftauchen.
			if _floor_hidden.has(walker):
				_floor_hidden.erase(walker)
				walker.visible = true
			continue
		if _transits.has(walker):
			continue   # im Kiosk-Transit: hide_walker hat sie versteckt, enter_level/leave_to zeigen sie wieder
		var entry: Entry = _agent_buildings[walker]
		var level: int = _agent_floors.get(walker, -1)
		var hide := entry.occupied and entry.shown_floor >= 0 and level >= 0 and level != entry.shown_floor
		if Levels.is_basement(level) and not (entry.occupied and entry.shown_floor == level):
			hide = true
		# AUF DER BRÜCKE NIE: Sie ist bleibende Kulisse unter freiem Himmel – gehört die Hälfte auch buchhalterisch zum Haus,
		# das gerade eine andere Etage zeigt, stünde dort sonst eine leere Brücke mit einem Loch, wo eben noch jemand ging.
		var annex: Variant = _agent_annex.get(walker)
		if annex is Dictionary and String((annex as Dictionary).get("kind", "")) == "bridge":
			hide = false
		if hide:
			if not walker.visible:
				continue   # schon von jemand anderem versteckt (Fahrt, Displacertron)
			walker.visible = false
			_floor_hidden[walker] = true
		elif _floor_hidden.has(walker):
			_floor_hidden.erase(walker)
			walker.visible = true
	for walker in _floor_hidden.keys():
		# Haus verlassen (oder Eintrag weg): wieder sichtbar
		if not _agent_buildings.has(walker):
			_floor_hidden.erase(walker)
			if is_instance_valid(walker) and not _transits.has(walker):
				walker.visible = true


## Genau dieses Etagenmodell zeigen (bauen, falls nötig), alle anderen Etagen des Gebäudes verbergen.
## Den Kleinkram (Detailpass) bekommt nur die gezeigte Etage – das steht vor dem Abbruch weiter unten, weil
## er auch dann fehlen kann, wenn sich die Etage nicht geändert hat (nach dem Verlassen des Hauses).
func _show_floor(entry: Entry, level: int) -> void:
	var build_t0 := Time.get_ticks_usec()
	var storey := _ensure_floor(entry, level)
	var detail_before = storey.detail   # untypisiert: kann ein freigegebener Knoten sein
	var prof_t0 := Time.get_ticks_usec()
	# LEISTUNG (Stufe 1): Hat der Bau der Etage eben schon DETAIL_DEFER_MS gekostet, kommt der Kleinkram erst im nächsten 0,1-s-Takt
	# (derselbe Weg wie nach der Schonfrist, siehe unten) – Etagenbau und Detailpass fallen so nicht ins selbe Bild. Er erscheint
	# während das Haus noch aufblendet; billige Bauten bleiben unverändert in einem Takt.
	if (prof_t0 - build_t0) / 1000.0 < DETAIL_DEFER_MS:
		_add_detail(entry, storey)
	if _prof_on and (Time.get_ticks_usec() - prof_t0) / 1000.0 >= FLOOR_PROF_MS:
		print("FLOORPROF detail %s L%d %.1f ms cause=%s" % [entry.body.name, level, (Time.get_ticks_usec() - prof_t0) / 1000.0,
			_prof_cause()])
	if entry.shown_floor == level:
		if storey.detail != detail_before:
			_power_floor(entry, storey, storey.detail)   # Kleinkram nach der Schonfrist neu gebaut: im Dunkeln bleibt er dunkel
		return
	if entry.shown_floor >= 0 and entry.floors.has(entry.shown_floor):
		var previous: Floor = entry.floors[entry.shown_floor]
		previous.node.visible = false
		_park_detail(previous)
		# Deckenrig und Ventilator hängen am Lichtknoten und sterben gleich mit ihm. ERST abmelden: Ein
		# freigegebener Knoten hinterlässt sonst ein Prop, das in jeder Rasterzelle um seine Stelle stehen
		# bleibt (props._alive markiert es nur als zerstört) – ein Dutzend Leichen je Etagenwechsel.
		if props != null and not previous.light_props.is_empty():
			props.remove_furniture(previous.light_props)
		previous.light_props.clear()
		if is_instance_valid(previous.lighting):
			# Die Lichtlachen hängen am Lichtknoten und stehen in previous.geometry – ohne das Austragen
			# blieben freigegebene Meshes in der Liste stehen, über die _apply_fade läuft.
			_forget_geometry(previous.geometry, previous.lighting)
			previous.lighting.queue_free()   # Lampen gehören der GEZEIGTEN Etage, nicht dem Haus
		previous.lighting = null
	entry.shown_floor = level
	storey.node.visible = true
	var prof_l0 := Time.get_ticks_usec()
	_add_floor_lighting(entry, storey)
	_power_floor(entry, storey)
	if _prof_on and (Time.get_ticks_usec() - prof_l0) / 1000.0 >= FLOOR_PROF_MS:
		print("FLOORPROF light %s L%d %.1f ms" % [entry.body.name, level, (Time.get_ticks_usec() - prof_l0) / 1000.0])
	entry.interior_geometry = storey.geometry
	# GEGENENDEN VORAB BAUEN (final.md §5.1): Zeigt die Ebene eine Durchgangshälfte, kommt die Partnerebene in die Warteschlange
	# (1 Bau je Takt) – steht sie, setzt passages.gd den Link, und wer hinübergeht, findet einen durchgehenden Weg.
	for annex: Dictionary in entry.annexes:
		var peer: Variant = annex.get("peer")
		if int(annex["level"]) == level and peer is Entry:
			prefetch_floor(peer as Entry, int(annex.get("peer_level", level)))
	if entry.occupied:
		# Beim Wechsel zwischen Dach und Etage geht die Hülle zu bzw. wieder auf – das ist eine neue
		# Ziel-Transparenz, keine bloße Neuanwendung der alten.
		_set_cutaway(entry, true)
	else:
		_apply_fade(entry.fade, entry)


## STROMNETZ (power_grid.gd, Nutzer 2026-10-13: „alles DUNKEL dort“): Ohne Strom bleibt die gezeigte Etage dunkel – Deckenstrahler,
## Lampenkörper, Bildschirme, Laborschirme und Tanks (Shader mit "powered"). Etagen und ihr Kleinkram entstehen erst beim Zeigen;
## was das Netz beim Abschalten noch nicht kannte, dunkelt es hier sofort ab (ohne Flackern). Kommt der Strom zurück, stellt das
## Netz alles wieder her, was es so gemerkt hat (es läuft dann über entry.interior, alle Etagen). Ohne Netz oder mit Strom: nichts.
func _power_floor(entry: Entry, storey: Floor, part: Node = null) -> void:
	if storey == null or PowerGrid.has_power(entry):
		return
	var root: Node = part if part != null else storey.node
	if root != null and is_instance_valid(root):
		PowerGrid.darken_now([root])


## Lampen der gezeigten Etage: ein Raster über die begehbaren Rechtecke, höchstens FLOOR_LIGHT_MAX Stück, ohne
## Schatten. Gründe und Maße stehen bei den FLOOR_LIGHT_*-Konstanten. Das Dach bekommt keine (dort ist Himmel).
func _add_floor_lighting(entry: Entry, storey: Floor) -> void:
	if is_instance_valid(storey.lighting) or storey.rooms.is_empty() or storey.use == "":
		return
	var area := 0.0
	for room: Dictionary in storey.rooms:
		var half: Vector2 = room["half"]
		area += 4.0 * half.x * half.y
	var profile: Dictionary = FLOOR_LIGHT_PROFILE.get(storey.use, FLOOR_LIGHT_DEFAULT)
	# Die Stimmung des VIERTELS legt sich ueber das Profil der Nutzung (siehe FLOOR_LIGHT_DISTRICT) – nicht im Keller
	# (Arbeitslicht, siehe CELLAR_LIGHT_*).
	var cellar := Levels.is_basement(storey.level)
	var mood: Dictionary = {} if cellar else FLOOR_LIGHT_DISTRICT.get(entry.district, {})
	var per_light := CELLAR_LIGHT_AREA if cellar else float(profile["area"]) * float(mood.get("area", 1.0))
	# MINDESTENS EINE LAMPE JE RAUM. Vorher schnitt int() ab: Eine 144-m²-Büroetage bekam int(0,72) = 0,
	# der clamp machte daraus genau EINEN Strahler für die ganze Etage, und die Nebenräume blieben schwarz.
	# HALLEN BEKOMMEN MEHR. Der Deckel galt für die 200-m²-Etage wie für das 2800-m²-Erdgeschoss: eine Lampe
	# je 280 m², und gemessen lag die Hälfte der Hallenfläche unter Leuchtdichte 0,15, ein Fünftel unter 0,08.
	# Der Deckel allein reichte nicht (siehe Config.FLOOR_LIGHT_HALL_DENSITY): Eine 400-m²-Etage fordert von
	# sich aus nur sieben Strahler an, der Deckel band dort also gar nicht.
	var cap := FLOOR_LIGHT_MAX
	if area >= Config.FLOOR_LIGHT_HALL_AREA:
		cap = Config.FLOOR_LIGHT_MAX_HALL
		per_light *= Config.FLOOR_LIGHT_HALL_DENSITY
	var wanted := clampi(maxi(storey.rooms.size(), ceili(area / per_light)), 1, cap)
	var tint: Color = profile["tint"]
	if not mood.is_empty():
		tint = tint.lerp(mood["tint"], float(mood["mix"]))
	var energy := float(profile["energy"]) * float(mood.get("energy", 1.0))
	var angle := float(profile["angle"]) * float(mood.get("angle", 1.0))
	var lamp_y := FLOOR_LIGHT_HEIGHT
	var pillar_keep := _pillar_rects(entry, storey.level, PILLAR_LAMP_CLEAR)   # leer außer in B1 mit Pfeilern
	if cellar:
		tint = tint.lerp(CELLAR_LIGHT_TINT, CELLAR_LIGHT_TINT_MIX)
		energy = maxf(energy * CELLAR_LIGHT_GAIN, CELLAR_LIGHT_MIN_ENERGY)
		angle = maxf(angle, CELLAR_LIGHT_MIN_ANGLE)
		lamp_y = CELLAR_LIGHT_HEIGHT
	var root := Node3D.new()
	root.name = "Etagenlicht"
	storey.node.add_child(root)
	storey.lighting = root
	# Größte Räume zuerst, je Raum höchstens so viele Lampen, wie seine Fläche verdient – sonst hängen alle zehn
	# in der Halle und die Zimmer daneben bleiben schwarz.
	var rooms: Array = storey.rooms.duplicate()
	rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["half"].x * a["half"].y > b["half"].x * b["half"].y)
	var placed := 0
	for i in rooms.size():
		if placed >= wanted:
			break
		var room: Dictionary = rooms[i]
		var center: Vector2 = room["center"]
		var half: Vector2 = room["half"]
		var room_area := 4.0 * half.x * half.y
		# Für jeden noch folgenden Raum eine Lampe zurücklegen – sonst hängen alle in der größten Halle.
		var reserve := mini(rooms.size() - i - 1, maxi(0, wanted - placed - 1))
		var count := clampi(ceili(room_area / per_light), 1, maxi(1, wanted - placed - reserve))
		var columns := maxi(1, int(ceil(sqrt(float(count) * half.x / maxf(half.y, 0.1)))))
		var rows := maxi(1, int(ceil(float(count) / float(columns))))
		for ix in columns:
			for iz in rows:
				if placed >= wanted:
					break
				var at := Vector2(
					center.x - half.x + 2.0 * half.x * (float(ix) + 0.5) / float(columns),
					center.y - half.y + 2.0 * half.y * (float(iz) + 0.5) / float(rows))
				if not pillar_keep.is_empty():
					at = _push_out(pillar_keep, at)   # nie IN einem Pfeiler (Kapitell bis 2,9 m, Strahler auf 2,6 m)
				# GEGENLICHT: jede zweite Lampe füllt in der Gegenfarbe und mit weniger Energie (siehe
				# COUNTER_COOL). Die erste Lampe eines Raumes bleibt immer die führende in Profilfarbe.
				var fill := Config.INTERIOR_WARM_FILL and placed % 2 == 1
				var lamp_tint := (CELLAR_LIGHT_FILL if cellar else _counter_tint(tint)) if fill else tint
				var lamp_energy := energy * (Config.INTERIOR_WARM_ENERGY if fill else 1.0)
				var light := SpotLight3D.new()
				light.light_color = lamp_tint
				light.light_energy = lamp_energy
				light.spot_range = FLOOR_LIGHT_RANGE
				light.spot_angle = angle
				light.spot_attenuation = FLOOR_LIGHT_DECAY
				light.spot_angle_attenuation = FLOOR_LIGHT_CONE
				light.position = Vector3(at.x, lamp_y, at.y)
				light.rotation = Vector3(-PI / 2.0, 0.0, 0.0)   # SpotLight3D leuchtet entlang -Z: nach unten drehen
				light.shadow_enabled = placed < int(profile["shadows"])
				light.shadow_bias = 0.03
				light.shadow_normal_bias = 1.0
				if cellar:
					# KELLER: nur Untergrund-Sichtebene und Figuren, wie die Lampen des Baukastens (interior_kit
					# CELLAR_LIGHT_MASK). Meta "underground": light_culler.add_lights (Editor) nähme ihnen sonst gerade
					# diese Ebene weg – und mit der vollen Vorgabemaske beleuchteten sie auch das Erdgeschoss darüber.
					light.light_cull_mask = InteriorKit.CELLAR_LIGHT_MASK
					light.set_meta("underground", true)
				root.add_child(light)
				# LAMPENKÖRPER (Config.INTERIOR_LAMP_BODIES, Vorgabe aus): Gehäuse und Leuchtfläche an jedem
				# Strahler. Sie machten das Oben sichtbar, hingen aber als helle Felder über der Etage.
				var lens_mat: Material = null
				if Config.INTERIOR_LAMP_BODIES:
					lens_mat = _add_lamp_body(root, storey, Vector3(at.x, 0.0, at.y), angle, lamp_tint)
				# SICHTBARER KEGEL zwischen Lampe und Boden (Config.INTERIOR_LIGHT_CONES). Der Schacht ist
				# SCHMALER als der Lichtkegel (INTERIOR_CONE_ANGLE): Ein Schacht in voller Kegelbreite deckte
				# den gesamten Lichtfleck ab und wurde additiv zu einer weißen Scheibe.
				var cone_radius := FLOOR_LIGHT_HEIGHT * tan(deg_to_rad(minf(angle, 70.0)))
				if Config.INTERIOR_LIGHT_CONES:
					var shaft := FLOOR_LIGHT_HEIGHT * tan(deg_to_rad(minf(angle, Config.INTERIOR_CONE_ANGLE)))
					# OBEN schmal (an der Lampe), UNTEN weit (am Fußboden) – keine Drehung nötig: Der Shader
					# nimmt die Objekthöhe, nicht UV.y (siehe shaders/interior_cone.gdshader).
					var cone := MeshFactory.instance(
						MeshFactory.beam_cone(0.16, shaft, FLOOR_LIGHT_HEIGHT),
						_ctx.materials.light_cone(lamp_tint),
						Vector3(at.x, FLOOR_LIGHT_HEIGHT / 2.0, at.y), false)
					cone.name = "Lichtkegel"
					cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					root.add_child(cone)
					storey.geometry.append(cone)
				# FLACKERN (Config.INTERIOR_MOTION): ein Kontaktfehler je Etage bringt Bewegung in einen
				# Raum, in dem sonst nichts blinkt. Mehr als jede siebte Lampe wirkt wie ein Defekt im Haus.
				if Config.INTERIOR_MOTION and not fill \
						and fmod(absf(at.x * 7.13 + at.y * 3.77), 1.0) < Config.INTERIOR_FLICKER_CHANCE:
					var flicker := LightFlicker.new()
					flicker.setup(light, lens_mat, at.x + at.y)
					root.add_child(flicker)
				# LICHTLACHE auf dem Fußboden: ein additives Quad in Strahlerfarbe, genau so groß wie der
				# Kegel. Es malt den Lichtfleck dorthin, wo die physikalische Abnahme ihn nur andeutet –
				# derselbe Trick wie draußen unter den Leuchtreklamen (Config.LIGHT_POOLS).
				if Config.FLOOR_LIGHT_POOLS:
					var radius := cone_radius + 0.3
					var pool := MeshFactory.light_pool(
						_ctx.materials.light_pool(lamp_tint, Config.FLOOR_LIGHT_POOL_ALPHA),
						Vector3(at.x, 0.0, at.y), Vector3.ZERO, 0.0, radius)
					root.add_child(pool)
					storey.geometry.append(pool)
				placed += 1
	# DECKENSCHIENEN, ROHRE UND VENTILATOREN je Raum – das, was zwischen den Lampen für ein Oben sorgt.
	if Config.INTERIOR_CEILING:
		for i in rooms.size():
			_add_ceiling_rig(root, storey, rooms[i], tint, i)
	_set_interior_layer(root, storey.level)
	_lod_later(root)


## Gegenfarbe einer Fülllampe: warm gegen kalt, kalt gegen warm (siehe COUNTER_COOL).
## DIE SCHWELLE IST NICHT NULL. Erst hieß es schlicht "ist mehr Blau drin als Rot?", und genau daran ist die
## Idee gescheitert: Im Viertel "zentrum" zieht die Stimmung den kühlen Büroton (0,92/0,96/1,00) mit mix 0,25
## ins Warme, heraus kommt 0,940 Rot gegen 0,938 Blau. Ein Tausendstel – und die Gegenlampe entschied sich
## für KALT. Gemessen blieben danach 96,9 % aller farbigen Bildpunkte im kalten Fenster, praktisch unverändert.
## Ein Ton gilt deshalb erst ab WARM_MARGIN als warm; alles darunter ist neutral und bekommt die warme
## Gegenlampe. Das ist die richtige Vorgabe: Der ganze Innenraum ist blaulastig.
const WARM_MARGIN := 0.06
static func _counter_tint(tint: Color) -> Color:
	var target: Color = COUNTER_COOL if tint.r - tint.b >= WARM_MARGIN else Config.INTERIOR_WARM_TINT
	return tint.lerp(target, Config.INTERIOR_WARM_MIX)


## Lampenkörper über einer Stelle (x/z aus at). Gibt das Material der Leuchtfläche zurück – das Flackern
## dimmt es mit, sonst blinkte das Licht und die Lampe bliebe gleich hell.
## Enge Kegel bekommen ein Pendel mit Schirm (Bar, Club, Serverhalle), weite ein flaches Deckenfeld.
func _add_lamp_body(root: Node3D, storey: Floor, at: Vector3, angle: float, tint: Color) -> Material:
	var housing := _ctx.materials.interior(Color(0.14, 0.15, 0.18), 0.55, 0.35)
	# Eigenleuchten 1,3 bleibt unter der Bloom-Schwelle 1,6: die Lampe leuchtet, blüht aber nicht aus.
	var lens: StandardMaterial3D = _ctx.materials.emissive(tint, 1.3).duplicate()
	var parts: Array[MeshInstance3D] = []
	if angle < 42.0:
		parts.append(MeshFactory.instance(MeshFactory.cylinder(LAMP_STEM, 0.28),
			housing, at + Vector3(0.0, CEILING_Y - 0.14, 0.0), false))
		parts.append(MeshFactory.instance(
			MeshFactory.tapered_cylinder(LAMP_SHADE_TOP, LAMP_SHADE_BOTTOM, LAMP_SHADE_HEIGHT),
			housing, at + Vector3(0.0, CEILING_Y - 0.39, 0.0), false))
		parts.append(MeshFactory.instance(MeshFactory.cylinder(LAMP_SHADE_BOTTOM - 0.02, 0.03),
			lens, at + Vector3(0.0, CEILING_Y - 0.50, 0.0), false))
	else:
		parts.append(MeshFactory.instance(MeshFactory.box(LAMP_PANEL),
			housing, at + Vector3(0.0, CEILING_Y - LAMP_PANEL.y / 2.0, 0.0), false))
		parts.append(MeshFactory.instance(MeshFactory.box(LAMP_LENS),
			lens, at + Vector3(0.0, CEILING_Y - LAMP_PANEL.y - LAMP_LENS.y / 2.0 + 0.005, 0.0), false))
	for part in parts:
		part.name = "Deckenlampe"
		root.add_child(part)
		storey.geometry.append(part)
	return lens


## Schienen, Rohre und ein Ventilator unter der Decke eines Raumes. Alles bleibt dünn (RAIL_THICK 8 cm):
## Aus 50 Grad Kameraneigung verschiebt sich ein Teil auf 2,9 m um gut zweieinhalb Meter zur Kamera hin –
## eine Linie stört dort nicht, eine Fläche würde den halben Raum zudecken.
func _add_ceiling_rig(root: Node3D, storey: Floor, room: Dictionary, tint: Color, index: int) -> void:
	var half: Vector2 = room["half"]
	var center: Vector2 = room["center"]
	if minf(half.x, half.y) < 1.8:
		return
	var metal := _ctx.materials.interior(Color(0.17, 0.18, 0.21), 0.5, 0.45)
	var pipe_mat := _ctx.materials.interior(Color(0.22, 0.20, 0.17), 0.65, 0.3)
	var along_x := half.x >= half.y            # Schienen laufen über die LANGE Seite
	var span := 2.0 * (half.x if along_x else half.y) - 0.6
	var lanes := clampi(int((2.0 * (half.y if along_x else half.x)) / 4.5), 1, 3)
	var parts: Array[MeshInstance3D] = []
	for lane in lanes:
		var offset := (float(lane) + 0.5) / float(lanes) * 2.0 - 1.0
		offset *= (half.y if along_x else half.x) * 0.66
		var size := Vector3(span, RAIL_THICK, RAIL_THICK) if along_x \
			else Vector3(RAIL_THICK, RAIL_THICK, span)
		var pos := Vector3(center.x, CEILING_Y - RAIL_THICK / 2.0, center.y)
		if along_x:
			pos.z += offset
		else:
			pos.x += offset
		parts.append(MeshFactory.instance(MeshFactory.box(size), metal, pos, false))
	# ROHR quer zu den Schienen, etwas tiefer – zwei Höhen lesen sich als Installation, eine als Raster.
	var pipe_span := 2.0 * (half.y if along_x else half.x) - 0.4
	if pipe_span > 2.0:
		var pipe := MeshFactory.instance(MeshFactory.cylinder(PIPE_RADIUS, pipe_span), pipe_mat,
			Vector3(center.x, CEILING_Y - 0.26, center.y), false)
		pipe.rotation = Vector3(PI / 2.0, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, PI / 2.0)
		parts.append(pipe)
	for part in parts:
		part.name = "Deckenrig"
		root.add_child(part)
		storey.geometry.append(part)
		# Schiene und Rohr sind Festeinbauten: beschießbar, aber ohne Kollisionsquader und ohne Kippen.
		# In einer Halle sind sie bis 50 m lang und bleiben dann unangemeldet – ein einziges Objekt mit 25 m
		# Trefferradius ließe jeden Schuss der Etage schon vor den Füßen enden (InteriorKit.FIXTURE_SPAN_MAX).
		_register_fixture(storey, [part], "Deckenrig", storey.light_props)
	# VENTILATOR in jedem dritten Raum: das einzige Teil im Innenraum, das sich ständig dreht.
	if Config.INTERIOR_MOTION and index % 3 == 1 and minf(half.x, half.y) > 3.0:
		var fan := Spinner.new()
		fan.position = Vector3(center.x, CEILING_Y - 0.24, center.y)
		fan.speed = 2.4 + float(index % 4) * 0.35
		root.add_child(fan)
		fan.add_child(MeshFactory.instance(MeshFactory.cylinder(0.07, 0.12), metal, Vector3.ZERO, false))
		for blade in 4:
			var wing := MeshFactory.instance(MeshFactory.box(Vector3(0.62, 0.016, 0.15)), metal,
				Vector3.ZERO, false)
			wing.position = Vector3(cos(blade * PI / 2.0) * 0.36, -0.02, sin(blade * PI / 2.0) * 0.36)
			wing.rotation.y = -blade * PI / 2.0
			fan.add_child(wing)
		storey.geometry.append(fan.get_child(0))
		# Der Ventilator ist das Einzige in der Etage, das sich von selbst dreht – und damit das Erste,
		# worauf jemand schießt. Er kommt als GANZES (Nabe und vier Blätter) in einen Wrapper an seiner
		# Unterkante, gut 2,6 m über dem Fußboden. Als Festeinbau kippt er NICHT: Ein Deckenteil, das um
		# seine Fußkante kippt, schwenkt um die eigene Nabe in den Raum und dreht sich dabei weiter.
		_register_fixture(storey, [fan], "Deckenventilator", storey.light_props)


## Kleinkram für die gezeigte Etage bauen (interior_detail.gd). Steht er noch aus der Schonfrist da, wird er
## einfach wieder übernommen. Der Knoten hängt AM ETAGENKNOTEN: Er erbt dessen visible, und seine Meshes
## kommen in storey.geometry – nur was in dieser Liste steht, blendet mit ein und aus.
## Das Dach bekommt keinen: Es hat keine Räume, und man steht dort im Freien.
func _add_detail(entry: Entry, storey: Floor) -> void:
	if is_instance_valid(storey.detail):
		storey.detail_idle = -1
		_detail_cooldown.erase(storey)
		return
	if storey.use == "" or storey.rooms.is_empty():
		return
	var pos := entry.body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(pos.x * 10.0), storey.level, roundi(pos.z * 10.0))) + DETAIL_SEED
	var detail := InteriorDetail.build(storey.rooms, storey.use, rng, _ctx.materials)
	if detail == null:
		return
	storey.detail = detail
	storey.detail_idle = -1
	storey.node.add_child(detail)
	# Kleinkram ist nie fest (allow_heavy = false): Er entsteht NACH der Navigation der Etage und kennt die Möbel
	# des Grundausbaus nicht – mit Kollision stellte er Schränke in Gassen, die die Navigation für frei hält.
	_register_furniture(storey, detail.get_meta("pieces", []), storey.detail_props, false)
	# Sichtweiten nachtragen – wie bei der Etage selbst (_ensure_floor): Der Start-Durchgang von
	# LevelOfDetail kennt diese Meshes nicht, und gerade der Kleinkram soll aus der Ferne verschwinden.
	_lod_later(detail)
	_set_interior_layer(detail, storey.level)
	# Deckkraft nachtragen: _apply_fade läuft über entry.interior_geometry, und das IST die Liste der
	# gezeigten Etage. Ohne diesen Eintrag bliebe der Kleinkram auf transparency 0 und stünde beim
	# Aufschneiden sofort voll da. _expire_details trägt ihn vor queue_free() wieder aus.
	_collect_geometry(detail, storey.geometry)
	# Wechselt die Etage, zeigt entry.interior_geometry hier noch auf die ALTE Etage – _show_floor setzt die
	# Liste gleich danach um und blendet selbst. Nur wenn die Etage dieselbe bleibt (Kleinkram nach
	# abgelaufener Schonfrist neu gebaut), muss die Deckkraft hier gesetzt werden.
	if entry.shown_floor == storey.level:
		_apply_fade(entry.fade, entry)


## MOND AUS DEM INNENRAUM HALTEN (Config.INTERIOR_NO_MOON). Beim Aufschneiden verliert die Hülle ihre
## Schatten (_set_cutaway) und eine Decke hat die Etage nicht – das kühle Mondlicht (0,45 bei 60 Grad) lag
## danach schattenlos und gleichmäßig auf jeder Etage, in Bar, Klinik und Serverhalle derselbe Blauschleier.
## Statt einer Deckenplatte, deren Schatten auf die Straße gefallen wäre, laufen alle Etagenteile auf einer
## eigenen SICHTEBENE, die der Mond auslässt (world_environment_builder setzt seine light_cull_mask).
## FIGUREN bleiben auf der normalen Ebene: Sie bekommen weiter Mondlicht und heben sich dadurch ab.
## Lichter fasst die Funktion nicht an – bei ihnen bedeutet "layers" etwas anderes als bei einem Mesh.
## KELLER (level 28/29) kommen IMMER auf die Untergrund-Ebene (Config.UNDERGROUND_VISUAL_LAYER, Levels.visual_layer) – auch
## ohne INTERIOR_NO_MOON: Dort lassen auch die statischen Stadtlichter und Scheinwerfer aus (SURFACE_LIGHT_MASK), keine
## Laterne leuchtet durch die Erde. level = Ebene des Knotens; ohne Angabe wie bisher (Innenraum-Ebene).
static func _set_interior_layer(node: Node, level := 0) -> void:
	if not Levels.is_basement(level) and not Config.INTERIOR_NO_MOON:
		return
	_set_visual_layers(node, Levels.visual_layer(level))


static func _set_visual_layers(node: Node, layers: int) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).layers = layers
	for child in node.get_children():
		_set_visual_layers(child, layers)


## Möbelstücke einer Etage als zerstörbare Objekte anmelden (combat/props.gd): pieces wie interior_kit.Floor.pieces
## ({"node", "rect", "top"}). Schwere Stücke bekommen dort einen Kollisionsquader im Körper storey.furniture und
## ein Ausweichhindernis auf der Karte der Etage – mit dem Ausweich-Layer der Etage (1 << level), denn die
## Etagen-Karte ist für alle Obergeschosse aller Häuser dieselbe, und das Ausweichen rechnet in 2D: Ohne den
## Layer schöbe ein Schreibtisch im 5. Stock Figuren im 2. beiseite (_sync_walker_map setzt den Layer der Figur).
## BRENNBAR wird ein Stück über sein Material, nicht über seine Sorte: Der Baukasten setzt "burn" am
## Stellplatz, sobald eines seiner Meshes Holz, Stoff, Kiste, Teppich oder Pflanze trägt (interior_kit.
## Floor.burnable). combat/props.gd kennt für alles Eingerichtete nur die Sorte "furniture" und könnte den
## Unterschied zwischen Bett und Serverschrank sonst nirgends hernehmen.
## fixture = true meldet einen FESTEINBAU an (Fensterfront, Türpfosten, Aufzugstür, Deckenrig): dasselbe
## Format, aber er kippt nicht um – ein Deckenventilator, der um seine Fußkante kippt, schwenkt in den Raum.
func _register_furniture(storey: Floor, pieces: Array, into: Array, allow_heavy := true, fixture := false) -> void:
	if props == null or pieces.is_empty():
		return
	if not is_instance_valid(storey.furniture):
		storey.furniture = StaticBody3D.new()
		storey.furniture.name = "Moebel"
		storey.furniture.collision_layer = Config.LAYER_RAILING
		storey.furniture.collision_mask = 0
		storey.node.add_child(storey.furniture)
	var map := _map_for_level(storey.level)
	var layer := 1 << mini(storey.level, 31)
	for piece in pieces:
		var node: Variant = piece.get("node")
		if not (node is Node3D and is_instance_valid(node)):
			continue
		var rect: Rect2 = piece.get("rect", Rect2())
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		into.append(props.add_furniture(node, rect.size, float(piece.get("top", 0.5)), storey.furniture, map, layer,
			allow_heavy, bool(piece.get("burn", false)), fixture))


## Möbel des Detailpasses abmelden, bevor sein Knoten freigegeben wird.
func _forget_furniture(storey: Floor) -> void:
	if props != null and not storey.detail_props.is_empty():
		props.remove_furniture(storey.detail_props)
	storey.detail_props.clear()


## ALLES abmelden, was diese Etage bei props.gd angemeldet hat (Abriss): Möbel, Kleinkram, Festeinbauten
## und das Deckenrig. EIN Aufruf für alle vier Listen, weil props.remove_furniture seine Objektliste bei
## jedem Aufruf komplett neu aufbaut – vier Aufrufe je Etage wären bei acht Etagen 32 Neuaufbauten eines
## fünfstelligen Arrays, mitten in der Einsturz-Animation.
func _forget_all(storey: Floor) -> void:
	if props != null:
		var all: Array = []
		all.append_array(storey.furniture_props)
		all.append_array(storey.detail_props)
		all.append_array(storey.fixture_props)
		all.append_array(storey.light_props)
		if not all.is_empty():
			props.remove_furniture(all)
	# .clear() statt "= []": Die Felder sind typisierte Arrays, ein leeres Literal käme als Array ohne
	# Elementtyp an und bräche die Funktion zur Laufzeit ab (derselbe Grund wie bei entry.interior_geometry).
	storey.furniture_props.clear()
	storey.detail_props.clear()
	storey.fixture_props.clear()
	storey.light_props.clear()


## Wie _forget_all, aber für ALLE Etagen eines Hauses in EINEM props.remove_furniture-Aufruf (remove_building): Jeder Aufruf baut
## dort die Objektliste neu auf – bei acht gebauten Etagen wären es sonst acht Neuaufbauten mitten im Einsturz.
func _forget_all_floors(entry: Entry) -> void:
	var all: Array = []
	for storey: Floor in entry.floors.values():
		all.append_array(storey.furniture_props)
		all.append_array(storey.detail_props)
		all.append_array(storey.fixture_props)
		all.append_array(storey.light_props)
		storey.furniture_props.clear()
		storey.detail_props.clear()
		storey.fixture_props.clear()
		storey.light_props.clear()
	if props != null and not all.is_empty():
		props.remove_furniture(all)


## Einen Festeinbau bündeln UND sofort anmelden. Der Wrapper entsteht an der Unterkante der Teile
## (InteriorKit.wrap_fixture) und hängt dabei schon im Baum – add_furniture liest den Fußpunkt aus
## node.global_position, ein Knoten außerhalb des Baums bekäme den Trefferzylinder an den Ursprung der Welt.
## Zu lange Teile (Deckenschiene einer Halle) liefert wrap_fixture als leeres Wörterbuch zurück und bleiben
## damit unangemeldet – der Grund steht bei InteriorKit.FIXTURE_SPAN_MAX.
func _register_fixture(storey: Floor, parts: Array, fixture_name: String, into: Array) -> void:
	if props == null:
		return
	var wrapped := InteriorKit.wrap_fixture(parts, fixture_name)
	if wrapped.is_empty():
		return
	_register_furniture(storey, [wrapped], into, false, true)


## Die beiden SCHIEBETÜREN des Aufzugs zu Festeinbauten machen (je Blatt eines). Sie sind das einzige
## bewegte Teil der Etagenhülle und stehen dem Spieler direkt gegenüber, wenn er aussteigt.
## WARUM die beiden Positionslisten mitgezogen werden: InteriorFloors.set_cabin schiebt die Blätter über
## ABSOLUTE Positionen im Lift-Knoten auf und zu (doors_open/doors_closed). Sobald ein Blatt unter einem
## Wrapper hängt, zählen diese Positionen relativ zum Wrapper – ohne den Abzug spränge die Tür beim ersten
## Öffnen um den Wrapper-Versatz zur Seite, also um ihre halbe Breite in den Schacht hinein.
func _wrap_lift_doors(storey: Floor, into: Array) -> void:
	var doors: Array = storey.lift.get("doors", [])
	var opened: Array = storey.lift.get("doors_open", [])
	var closed: Array = storey.lift.get("doors_closed", [])
	for i in doors.size():
		var leaf: Variant = doors[i]
		if not (leaf is Node3D) or not is_instance_valid(leaf):
			continue
		var wrapped := InteriorKit.wrap_fixture([leaf], "Aufzugstuer")
		if wrapped.is_empty():
			continue
		var wrapper: Node3D = wrapped["node"]
		if i < opened.size():
			var open_at: Vector3 = opened[i]
			opened[i] = open_at - wrapper.position
		if i < closed.size():
			var shut_at: Vector3 = closed[i]
			closed[i] = shut_at - wrapper.position
		into.append(wrapped)


## Kleinkram einer nicht mehr gezeigten Etage auf Schonfrist setzen, statt ihn sofort freizugeben.
func _park_detail(storey: Floor) -> void:
	if not is_instance_valid(storey.detail) or storey.detail_idle >= 0:
		return
	storey.detail_idle = 0
	_detail_cooldown.append(storey)


## Schonfrist herunterzählen und Abgelaufenes freigeben (im 0,1-s-Takt, also DETAIL_GRACE Prüfungen lang).
## Die Liste ist kurz: Es gibt nur so viele Einträge, wie gerade Etagen verlassen wurden.
func _expire_details() -> void:
	for i in range(_detail_cooldown.size() - 1, -1, -1):
		var storey: Floor = _detail_cooldown[i]
		if storey.detail_idle < 0 or not is_instance_valid(storey.detail):
			# wieder gezeigt – oder mit dem Gebäude verschwunden (remove_building gibt den Innenraum frei)
			if not is_instance_valid(storey.detail):
				storey.detail = null
				storey.detail_idle = -1
			_detail_cooldown.remove_at(i)
			continue
		storey.detail_idle += 1
		if storey.detail_idle < DETAIL_GRACE:
			continue
		# Erst austragen, dann freigeben: Sonst zeigte storey.geometry (und damit entry.interior_geometry)
		# auf gelöschte Knoten, und das nächste Einblenden liefe auf eine tote Referenz.
		_forget_furniture(storey)
		_forget_geometry(storey.geometry, storey.detail)
		storey.detail.queue_free()
		storey.detail = null
		storey.detail_idle = -1
		_detail_cooldown.remove_at(i)


# ==============================================================================
#  FAHRSTUHL
# ==============================================================================

## Steht die Figur an einem Aufzug? {} wenn nicht (draußen, kein Hochhaus, zu weit von der Kabine, schon unterwegs);
## sonst {"entry": Entry, "floors": wählbare Etagen inkl. Erdgeschoss UND Dach, "current": ihre Etage,
## "reach": geprüfter Umkreis, "rooftop": true, wenn die oberste wählbare Etage (floors - 1) das DACH ist und
## nicht das nächste Obergeschoss – der Stockwerkswähler beschriftet sie dann mit "DACH".
func lift_at(walker) -> Dictionary:
	return _lift_info(walker, Config.LIFT_REACH)


## Wie lift_at, aber mit frei wählbarem Umkreis: Mitfahrer eines Trupps dürfen weiter von der Kabine weg
## stehen als der, der die Tafel aufmacht (elevator_control.COMPANION_REACH) – sie werden ohnehin in die
## Kabine versetzt, und die Formation zieht eine Vierergruppe weit auseinander.
func _lift_info(walker, reach: float) -> Dictionary:
	if walker == null or _rides.has(walker):
		return {}
	var entry: Entry = _agent_buildings.get(walker)
	if entry == null or entry.lift.is_empty():
		return {}
	# HALTESTELLEN statt floor_count: Eingeschossige Wahrzeichen und Zentralen mit Dach haben zwei (Erdgeschoss und Dach),
	# eingeschossige Häuser mit Keller ebenso (Erdgeschoss und B1). Ohne Keller kommt dasselbe heraus wie mit
	# selectable_floors < 2.
	var stops := lift_stops(entry)
	if stops.size() < 2:
		return {}
	var level: int = _agent_floors.get(walker, 0)
	var cabin := _lift_world_center(entry, level)
	var p: Vector3 = walker.global_position
	if Vector2(p.x - cabin.x, p.z - cabin.z).length() > reach:
		return {}
	# "floors" bleibt selectable_floors (Erdgeschoss bis Dach) – "stops" sind ALLE Haltestellen von unten nach oben (Keller
	# zuerst, intern 29/28), "basements" ihre Zahl; die Tafel (floor_picker) baut ihre Kacheln daraus.
	return {"entry": entry, "floors": selectable_floors(entry), "current": level, "reach": reach,
		"rooftop": entry.rooftop, "stops": stops, "basements": entry.basement_count}


## Weltpunkt der KABINENMITTE auf dieser Etage. Öffentlich, weil zwei Stellen draußen wissen müssen, wo
## der Aufzug wirklich steht und nicht nur, dass einer da ist: die Bedienung (elevator_control: Liegt der
## Klick auf dem Aufzug?) und der Mauszeiger (target_info: Fahrstuhl-Sinnbild statt Marschbefehl).
func lift_center(entry: Entry, level: int) -> Vector3:
	if entry == null or entry.lift.is_empty() or not is_instance_valid(entry.body):
		return Vector3.INF
	return _lift_world_center(entry, level)


## Weltpunkt vor der Kabinentür auf dieser Etage – dorthin schickt man eine Figur, die den Aufzug nehmen soll
## (auf der Navigation eingerastet, sofern die Etage schon gebaut ist).
func lift_spot(entry: Entry, level: int) -> Vector3:
	if entry.lift.is_empty() or not is_instance_valid(entry.body):
		return Vector3.INF
	var local := _lift_local_spot(entry)
	return _snap_to_floor(entry, level, entry.body.global_position + Vector3(local.x, 0.0, local.z))


## Suchpunkte einer Etage: je begehbarem Rechteck ein Punkt in seiner Mitte, die größten zuerst, eingerastet
## auf die Navigation DIESER Etage. Nötig, weil ein Aufrufer von draußen nur die Stadt-Karte kennt
## (city_navigation.closest_point) – auf der liegt kein einziges Polygon eines Obergeschosses, jeder Punkt
## landete auf der Straße davor. Geraten werden dürfen die Punkte auch nicht: Oben gibt es IMMER Trennwände
## (GROUND_FLOOR_PARTITIONS gilt nur unten), eine geratene Grundrissecke liegt regelmäßig in einer davon.
## Hier wird NICHTS gebaut: Eine noch nicht betretene Etage liefert eine leere Liste. Gefragt wird erst nach
## dem Aussteigen, und bis dahin hat ride() die Etage längst gebaut – acht Etagen im Voraus zu bauen wären
## acht interior_kit.build() PLUS acht _rebuild_collision() in EINEM Frame, also ein sichtbarer Hakler.
## Anders als _snap_to_floor gibt es hier keinen Rückfall auf den Wunschpunkt: Was nicht einrastet, ist kein
## Fußboden (Lüfterkasten auf dem Dach, Raumrest hinter einer Trennwand) und taugt nicht als Ziel.
func floor_points(entry: Entry, level: int, limit := 3) -> Array:
	var storey: Floor = entry.floors.get(level)
	if storey == null or storey.rooms.is_empty() or not is_instance_valid(entry.body):
		return []
	var rects: Array = storey.rooms.duplicate()
	rects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["half"].x * a["half"].y > b["half"].x * b["half"].y)
	var center: Vector3 = entry.body.global_position
	var y := _floor_world_y(entry, level)
	var map := _map_for(entry, level)
	var pillar_keep := _pillar_rects(entry, level, PILLAR_SPOT_CLEAR)   # leer außer in B1 mit Pfeilern
	var result: Array = []
	for rect: Dictionary in rects:
		if result.size() >= limit:
			break
		# Die Rechtecke sind LOKAL und zweidimensional: center.x ist x, center.y ist z (interior_floors.rect).
		var c: Vector2 = rect["center"]
		if not pillar_keep.is_empty():
			c = _push_out(pillar_keep, c)   # Raummitte in einem Pfeiler: knapp daneben fragen
		var probe := Vector3(center.x + c.x, y + NAV_Y, center.z + c.y)
		var point := NavigationServer3D.map_get_closest_point(map, probe)
		# floor_map hält die Etagen ALLER Häuser der Stadt. Zwei Nachbarhäuser mit Fußboden auf gleicher
		# Höhe liegen dort wenige Meter auseinander – deshalb Höhe UND waagerechter Abstand prüfen und
		# lieber gar nichts liefern als einen Punkt im Nachbarhaus.
		if point == Vector3.ZERO or absf(point.y - probe.y) > 0.6:
			continue
		if Vector2(point.x - probe.x, point.z - probe.z).length() > 1.2:
			continue
		if _in_kept_clear(entry, level, Vector2(point.x, point.z)):
			continue   # dort steht ein gelandeter Flugwagen (keep_clear)
		if not pillar_keep.is_empty() and _in_rects(pillar_keep, Vector2(point.x - center.x, point.z - center.z)):
			continue   # am Pfeiler eingerastet
		result.append(Vector3(point.x, y, point.z))
	return result


## FREIE STEHPUNKTE einer gebauten Etage, über die ganze Fläche verteilt – Laufziele für Leute, die dort
## herumlaufen (floor_crowd.gd). floor_points() taugt dafür nicht: Es liefert je Raum die MITTE, und in einem
## eingerichteten Raum steht genau dort der Tisch. Die Navigation der Etage KENNT DIE MÖBEL NICHT (sie ist aus
## den Raumrechtecken gebaut), schwere Stücke haben aber Kollision – ein Ziel in einer Stellfläche ist ein
## Ziel, das nie erreicht wird, und die Figur läuft bis zum Abbruch gegen den Schreibtisch.
## Deshalb wird gewürfelt und verworfen: Kandidaten aus einem verwackelten Raster über jedem Raumrechteck
## (die große Halle bekommt viele, die Abstellkammer einen – so verteilen sie sich über die ganze Etage statt
## in der größten Lücke zu klumpen), nicht vor Aufzug oder Haustür, außerhalb JEDER Möbel-Stellfläche plus
## Abstand. Bevorzugt wird, was den Komfortabstand
## comfort einhält; was nur den Mindestabstand margin schafft, füllt auf, wenn die Etage vollgestellt ist.
## Das ERDGESCHOSS fragt den Navigationsserver nicht: Seine Navigation sind drei Streifen über den ganzen
## Grundriss (_build_navigation), die Prüfung ist also ein Rechteckvergleich – und map_get_closest_point
## auf der Stadt-Karte liefe je Punkt über deren rund 21.000 Polygone.
## rng gehört dem Aufrufer (privater Würfel, nie der Stadt-Zufall). Gebaut wird hier NICHTS: Ohne gebaute
## Etage, oder solange deren Navigation noch nicht beim Server ist, kommt eine leere Liste.
## Rückgabe: Array von {"at": Vector3 (Welt, y = Fußboden), "face": Vector3 (Fußpunkt des nächsten Möbels in
## SPOT_FACE_REACH, sonst Vector3.INF), "clear": bool (Komfortabstand eingehalten)}.
func free_spots(entry: Entry, level: int, count: int, rng: RandomNumberGenerator, margin := 0.6, comfort := 1.0) -> Array:
	var storey: Floor = entry.floors.get(level)
	if storey == null or count <= 0 or not is_instance_valid(entry.body):
		return []
	var center: Vector3 = entry.body.global_position
	var rects: Array = storey.rooms
	if rects.is_empty() and level == 0:
		# Ersatz-Innenraum ohne Raumliste: der Grundriss selbst
		rects = [InteriorFloors.rect(Vector2.ZERO, Vector2(entry.size.x, entry.size.z) / 2.0)]
	if rects.is_empty():
		return []
	var y := _floor_world_y(entry, level)
	var map := _map_for(entry, level)

	# Möbel ins Raster, jedes Stück in allen Zellen, die seine um die Suchweite gewachsene Fläche berührt.
	# Grundausbau UND Kleinkram des Detailpasses: In einer Zimmerpflanze steht man so schlecht wie in einem Tisch.
	var reach := maxf(maxf(margin, comfort), SPOT_FACE_REACH)
	var grid := {}
	for list: Array in [storey.furniture_props, storey.detail_props]:
		for prop in list:
			if prop == null or prop.removed:
				continue
			var grown: Rect2 = (prop.rect as Rect2).grow(reach)
			for cx in range(floori(grown.position.x / SPOT_GRID), floori(grown.end.x / SPOT_GRID) + 1):
				for cz in range(floori(grown.position.y / SPOT_GRID), floori(grown.end.y / SPOT_GRID) + 1):
					var cell := Vector2i(cx, cz)
					if not grid.has(cell):
						grid[cell] = []
					grid[cell].append(prop)

	var total := 0.0
	for rect: Dictionary in rects:
		total += 4.0 * rect["half"].x * rect["half"].y
	if total <= 0.0:
		return []
	# Sperrzonen: Kabine samt Platz davor, im Erdgeschoss die Haustür
	var lift_at := Vector2.INF
	if not entry.lift.is_empty():
		var cabin := _lift_world_center(entry, level)
		lift_at = Vector2(cabin.x, cabin.z)
	# Sperrzone vor Kabine und Haustür: in einem 4-m-Laden läge sonst der GANZE Innenraum darin und
	# free_spots gäbe null Stehpunkte zurück – der Trupp bekam kein Ziel und blieb draußen stehen.
	var small := minf(entry.size.x, entry.size.z)
	var door_clear := minf(SPOT_DOOR_CLEARANCE, small * 0.35)
	var lift_clear := minf(SPOT_LIFT_CLEARANCE, small * 0.35)
	var door_at := Vector2.INF
	if level == 0:
		var door := center + entry.door_normal.cross(Vector3.UP) * entry.door_offset \
			+ entry.door_normal * MeshFactory.facade_half_extent(entry.size, entry.door_normal)
		door_at = Vector2(door.x, door.z)
	var inner := Vector2(entry.size.x, entry.size.z) / 2.0 - Vector2.ONE * (Config.WALL_THICKNESS + NAV_INSET + 0.1)
	var pillar_keep := _pillar_rects(entry, level, PILLAR_SPOT_CLEAR)   # leer außer in B1 mit Pfeilern

	# KANDIDATEN aus einem Raster je Raum statt aus freien Würfen mit Abstandsprüfung: Die erste Fassung
	# würfelte bis zu 14-mal je Punkt und verglich jeden Wurf mit allen schon gewählten Punkten – gemessen
	# 3 bis 6 ms für 48 Punkte auf 2.800 m², ein sichtbarer Ruck beim Betreten. Das Raster hält den Abstand von
	# selbst, und auch die Kammer, die kleiner ist als eine Rasterweite, bekommt ihre eine Zelle.
	# Je Zelle SPOT_TRIES Würfe: Mit einem einzigen Wurf nahe der Zellenmitte fielen in einer Wohnetage (viele
	# kleine Zimmer, in der Mitte steht der Tisch) fast alle Zellen durch – gemessen blieben 11 Punkte für 12
	# Leute, jeder Punkt war belegt, und niemand ging mehr irgendwohin.
	var pitch := clampf(sqrt(total / float(count)) * 0.6, 1.5, 8.0)
	var cells: Array[Rect2] = []
	for rect: Dictionary in rects:
		var c: Vector2 = rect["center"]
		var h: Vector2 = rect["half"] - Vector2.ONE * SPOT_WALL_INSET
		if h.x < 0.0 or h.y < 0.0:
			continue  # schmaler als eine Figur mit Wandabstand: Flur oder Nische, kein Ort zum Stehenbleiben
		var nx := maxi(int(2.0 * h.x / pitch), 1)
		var nz := maxi(int(2.0 * h.y / pitch), 1)
		var step := Vector2(2.0 * h.x / float(nx), 2.0 * h.y / float(nz))
		for ix in nx:
			for iz in nz:
				cells.append(Rect2(c - h + step * Vector2(ix, iz), step))
	for i in range(cells.size() - 1, 0, -1):  # mischen, damit "die ersten count" über die Etage streuen
		var j := rng.randi_range(0, i)
		var swap := cells[i]
		cells[i] = cells[j]
		cells[j] = swap

	var probed := false
	var roomy: Array = []   # halten den Komfortabstand ein
	var tight: Array = []   # nur den Mindestabstand – Lückenfüller, falls die Etage vollgestellt ist
	for cell in cells:
		if roomy.size() >= count:
			break
		var fallback := {}
		for attempt in SPOT_TRIES:
			# 10–90 % der Zelle: Zwei Nachbarzellen können ihre Punkte so nie aufeinander würfeln
			var local := cell.position + cell.size * Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.1, 0.9))
			var world := Vector2(center.x + local.x, center.z + local.y)
			if lift_at.is_finite() and world.distance_to(lift_at) < lift_clear:
				continue
			if door_at.is_finite() and world.distance_to(door_at) < door_clear:
				continue
			if _in_kept_clear(entry, level, world):
				continue   # dort steht ein gelandeter Flugwagen (keep_clear)
			if not pillar_keep.is_empty() and _in_rects(pillar_keep, local):
				continue   # Tragpfeiler (B1)
			var face := Vector3.INF
			var nearest := INF
			for prop in grid.get(Vector2i(floori(world.x / SPOT_GRID), floori(world.y / SPOT_GRID)), []):
				var r: Rect2 = prop.rect
				var gap := Vector2(maxf(maxf(r.position.x - world.x, world.x - r.end.x), 0.0),
					maxf(maxf(r.position.y - world.y, world.y - r.end.y), 0.0)).length()
				if gap < nearest:
					nearest = gap
					face = prop.position
					if gap < margin:
						break
			if nearest < margin:
				continue
			if nearest > SPOT_FACE_REACH:
				face = Vector3.INF
			var at := Vector3(world.x, y, world.y)
			if level == 0:
				if absf(local.x) > inner.x or absf(local.y) > inner.y:
					continue
			elif not probed:
				# EINE Frage an den Navigationsserver, nicht eine je Kandidat: Die Räume SIND die Polygone der
				# Etagen-Navigation (_ensure_floor baut sie aus rooms + links), ein Punkt 0,8 m innerhalb eines
				# Raumrechtecks liegt also darauf. Offen ist nur, ob die Region schon beim Server angekommen ist –
				# und das beantwortet der erste Punkt für alle. map_get_closest_point läuft über ALLE Etagen aller
				# je betretenen Häuser: gemessen 8–11 ms für 48 Punkte, sobald drei Dutzend Etagen gebaut waren.
				# Wie floor_points Höhe UND waagerechten Abstand prüfen, sonst gilt das Nachbarhaus als Treffer.
				var probe := Vector3(world.x, y + NAV_Y, world.y)
				var on_nav := NavigationServer3D.map_get_closest_point(map, probe)
				var off := Vector2(on_nav.x - probe.x, on_nav.z - probe.z).length()
				if on_nav == Vector3.ZERO or absf(on_nav.y - probe.y) > 0.6 or off > 0.4:
					return []
				probed = true
			var spot := {"at": at, "face": face, "clear": nearest >= comfort}
			if nearest >= comfort:
				roomy.append(spot)
				fallback = {}
				break
			if fallback.is_empty():
				fallback = spot
		if not fallback.is_empty():
			tight.append(fallback)
	if roomy.size() < count:
		roomy.append_array(tight.slice(0, count - roomy.size()))
	return roomy


## Gebäude und Etage zu einem beliebigen WELTPUNKT (z. B. einer gemeldeten Sichtung): {"entry", "level"},
## leer im Freien. building_of()/floor_of() brauchen eine BEOBACHTETE FIGUR – eine Meldung hat nur einen Ort.
## Gerechnet wird mit derselben Formel wie im 0,1-s-Takt (_level_at misst ab der UNTERKANTE des Gebäudes,
## Häuser stehen nicht alle auf Straßenniveau, und das Dach zählt getrennt).
## Begehbares Haus, dessen GRUNDFLÄCHE diesen Punkt enthält (Höhe egal) – null, wenn keins. Für Zutrittslisten der
## Mission: Sie merken sich die Mitte der Grundfläche (mission_data: unit "access").
func building_at(pos: Vector3) -> Entry:
	var best: Entry = null
	for entry: Entry in _by_cell.get(_cell_of(pos), []):
		if not is_instance_valid(entry.body):
			continue
		var c := entry.body.global_position
		if absf(pos.x - c.x) <= entry.size.x / 2.0 and absf(pos.z - c.z) <= entry.size.z / 2.0:
			# ineinander stehende Häuser (Turm auf Sockel): das höhere gewinnt – wie editor_world.building_at
			if best == null or entry.size.y > best.size.y:
				best = entry
	return best


# ==============================================================================
#  ZUTRITT (Nutzerwunsch 2026-09-27)
# ==============================================================================
## Wer ein Haus betreten DARF, löst an der Tür keinen Einbruch und keinen Zentralenalarm aus (bystanders.gd).
## Zutritt haben: Figuren einer Mission, denen der Editor Häuser zugeteilt hat (unit "access"), die Bewohner einer
## Etage für ihr Haus (floor_life) und die Leute einer Zentrale für ihre Zentrale (faction_squads). Gespeichert
## als Meta "building_access" (Array[Entry]) an der Figur. Ein AGENT hat Zutritt, solange er die Kopie eines
## Berechtigten trägt (Clone Shield, agent.clone_access) – das ist der Weg hinein, ohne dass jemand die Polizei ruft.

## Diesem Menschen Zutritt zu diesem Haus geben.
static func grant_access(walker: Node, entry: Entry) -> void:
	if walker == null or entry == null:
		return
	var list: Array = walker.get_meta("building_access") if walker.has_meta("building_access") else []
	if not list.has(entry):
		list.append(entry)
	walker.set_meta("building_access", list)


## Häuser, die diese Figur betreten darf (noch stehende). Ein Agent: die seines Klons, solange er ihn trägt.
static func access_of(walker) -> Array:
	if walker == null or not is_instance_valid(walker):
		return []
	var list: Array = []
	if walker.get("clone_access") != null:
		if String(walker.get("clone_role")) != "":
			list = walker.get("clone_access")
	elif walker.has_meta("building_access"):
		list = walker.get_meta("building_access")
	return list.filter(func(e: Variant) -> bool: return e is Entry and is_instance_valid((e as Entry).body))


static func has_access(walker, entry: Entry) -> bool:
	return entry != null and access_of(walker).has(entry)


## Anzeige-Kennung des Hauses ("7A21"), siehe names.gd building_id
static func building_code(entry: Entry) -> String:
	return Names.building_id(entry.body.global_position) if entry != null and is_instance_valid(entry.body) else "----"


func locate(pos: Vector3) -> Dictionary:
	for entry: Entry in _by_cell.get(_cell_of(pos), []):
		var level := _level_at(entry, pos)
		if level >= 0:
			return {"entry": entry, "level": level}
	return {}


# ==============================================================================
#  DACHLANDUNG (sky_cars.gd, vehicle_control.gd)
# ==============================================================================

## Begehbare Dächer um pos: Häuser mit Aufzug bis aufs Dach (entry.rooftop), deren Grundriss höchstens radius
## (waagerecht) von pos entfernt liegt. NUR solche Dächer taugen als Landeplatz eines Flugwagens – auf jedem anderen
## kämen ausgestiegene Agenten weder weg noch hinunter. Gesucht wird über den Blockindex _by_cell statt über alle
## Einträge der Stadt; jedes Haus höchstens einmal (große Häuser stehen in mehreren Blöcken).
func roofs_near(pos: Vector3, radius: float) -> Array:
	var found: Array = []
	var seen := {}
	var middle := _cell_of(pos)
	var reach := ceili(radius / Config.BLOCK_SPACING)
	for cx in range(middle.x - reach, middle.x + reach + 1):
		for cz in range(middle.y - reach, middle.y + reach + 1):
			for entry: Entry in _by_cell.get(Vector2i(cx, cz), []):
				if seen.has(entry) or not entry.rooftop or not is_instance_valid(entry.body):
					continue
				seen[entry] = true
				var center := entry.body.global_position
				var gap := Vector2(maxf(absf(pos.x - center.x) - entry.size.x / 2.0, 0.0),
					maxf(absf(pos.z - center.z) - entry.size.z / 2.0, 0.0))
				if gap.length() <= radius:
					found.append(entry)
	return found


## Alles, was ein Flugwagen für eine Landung auf diesem Dach braucht. Das Dach wird dafür JETZT gebaut
## (_ensure_floor, unsichtbar – genau wie ride() die Zieletage vor der Fahrt baut): Erst dann stehen Brüstung,
## Aufzugshaus und das Deckprogramm (Bänke, Solarreihe, Klimablock, Kübel ...) im Szenenbaum und lassen sich prüfen.
## Entstünden sie erst beim Aussteigen, stünden sie womöglich unter dem gelandeten Wagen.
## Rückgabe (leer ohne begehbares Dach): {"entry": Entry, "level": Nummer des Dachs, "deck_y": Fußboden (Welt),
## "center": Deckmitte (Welt, y = deck_y), "half": Vector2 halbe Innenmaße x/z ohne Brüstung, "roots": Array[Node3D]
## – Knoten, deren Teilbaum unter dem Wagen frei sein muss (Gebäudekörper samt Dachaufbauten, verbundene Aufbauten,
## das Deck), "lift": Weltpunkt vor der Aufzugstür auf dem Dach (dort steigt man aus, dort parkt niemand)}.
func roof_landing_info(entry: Entry) -> Dictionary:
	if entry == null or not entry.rooftop or not entries.has(entry) or not is_instance_valid(entry.body):
		return {}
	if not entry.roof_spec.is_empty():
		return _spec_landing_info(entry)
	var level := entry.floor_count
	var storey := _ensure_floor(entry, level)
	var deck_y := _floor_world_y(entry, level)
	var center := entry.body.global_position
	var roots: Array[Node3D] = [entry.body]
	for other in entry.linked:
		if is_instance_valid(other):
			roots.append(other)
	if storey != null and is_instance_valid(storey.node):
		roots.append(storey.node)
	var lift := Vector3.INF
	if not entry.lift.is_empty():
		var local := InteriorFloors.lift_spot(entry.size, entry.lift_normal, entry.lift_offset)
		lift = Vector3(center.x + local.x, deck_y, center.z + local.z)
	# Freihalten (Zentrale): Radarfuß und Dachposten (roof_reserved) sowie der Hack-Standplatz – als Kreise
	# Vector3(x, z, Radius) in der Welt; sky_cars._check_roof parkt dort nicht.
	var keep: Array[Vector3] = []
	for area: Dictionary in entry.roof_reserved:
		var c: Vector2 = area["center"]
		var at := entry.body.to_global(Vector3(c.x, 0.0, c.y))
		keep.append(Vector3(at.x, at.z, Vector2(area["half"]).length()))
	if entry.body.has_meta("radar_spot") and entry.body.get_meta("radar_spot") is Vector3:
		var at := entry.body.to_global(entry.body.get_meta("radar_spot"))
		keep.append(Vector3(at.x, at.z, 1.0))
	return {"entry": entry, "level": level, "deck_y": deck_y, "center": Vector3(center.x, deck_y, center.z),
		"half": Vector2(entry.size.x / 2.0 - Rooftop.PARAPET_THICKNESS, entry.size.z / 2.0 - Rooftop.PARAPET_THICKNESS),
		"roots": roots, "lift": lift, "keep": keep}


## LANDEPLATZ EINES WAHRZEICHEN-DACHS (Nutzer 2026-10-06: Flugwagen landen auf ALLEN Zentralen, auch auf den
## Wahrzeichen). Die Spec nennt die Fläche ("landing": {"center", "half"} lokal zum Körper, "rest" = Höhe der
## Landefläche über dem Deck, z. B. der Hubschrauberplatz des Syndikatsturms) – frei von Radar, Aufzug und Posten,
## von Hand aus dem Bauskript gerechnet. Ohne "landing" (Kaserne, Versteck, Polizei: zu eng) kein Landeplatz.
## roots = nur das Deck und das Radar: Die Sammel-Meshes des Wahrzeichens umfassen den ganzen Kern und sperrten in
## sky_cars._roof_flat jede Stelle. Sie stehen stattdessen in "skip" (die Deko-Abfrage zählt sie nicht noch einmal).
func _spec_landing_info(entry: Entry) -> Dictionary:
	var landing: Dictionary = entry.roof_spec.get("landing", {})
	if not landing.has("center") or not landing.has("half"):
		return {}
	var level := entry.floor_count
	var storey := _ensure_floor(entry, level)
	var deck_y := _floor_world_y(entry, level)
	var center := entry.body.global_position
	var roots: Array[Node3D] = []
	if storey != null and is_instance_valid(storey.node):
		roots.append(storey.node)
	for child in entry.body.get_children():
		if child is StaticBody3D and child.has_method("can_hack"):
			roots.append(child)   # das Radar der Zentrale (hq_radar.gd)
	var skip: Array[Node3D] = [entry.body]
	for other in entry.linked:
		if is_instance_valid(other):
			skip.append(other)
	skip.append_array(roots)
	var local := _lift_local_spot(entry)
	var c: Vector2 = landing["center"]
	return {"entry": entry, "level": level, "deck_y": deck_y, "center": Vector3(center.x + c.x, deck_y, center.z + c.y),
		"half": Vector2(landing["half"]), "roots": roots, "skip": skip,
		"lift": Vector3(center.x + local.x, deck_y, center.z + local.z), "rest": float(landing.get("rest", 0.0))}


# ==============================================================================
#  ZENTRALEN: BEGEHBARES DACH UND RADARPLATZ (Plan H2)
# ==============================================================================

## Dach einer ZENTRALE begehbar machen – faction_squads._found_headquarters ruft das für jede Zentrale ohne Meta
## "radar_anchor" (Häuser der freien Karte, Ersatzhäuser der Rasterstadt; Wahrzeichen bringen ihre ROOF SPEC mit).
## Danach steht am Körper der Radarplatz: Metas "radar_anchor" (Fußpunkt lokal zum Körper, auf dem Deck),
## "radar_yaw", "radar_spot" (Hack-Standplatz lokal, nur begehbar) und "radar_hackable".
##   - Schon begehbar oder schon mit Lift: Dach an (rooftop) und nur den Radarplatz suchen. Ist das Dach noch nicht
##     gebaut, wird es SCHLANK (lean: kein Deckprogramm aus Bänken, Solarreihe, Klimablock neben dem Radar).
##   - Ohne Lift: Aufzugswand wählen wie bei jedem Haus (_pick_lift_wall, eigener aus der Position gesäter Würfel, nie
##     der Stadt-Zufall), auch für EINGESCHOSSIGE Häuser ab HQ_ROOF_MIN_SIDE. Nicht, wenn schon eine Etage gebaut ist
##     (der Schacht stünde mitten in den Möbeln) oder ein zurückgesetzter Aufbau ("_Tier") keinen Ring frei lässt.
##   - Geht nichts davon: Radar nur zum Sprengen auf dem Dach (Meta radar_hackable = false).
## Liefert true, wenn das Dach begehbar ist.
func enable_roof(entry: Entry) -> bool:
	if entry == null or not is_instance_valid(entry.body):
		return false
	if not entry.roof_spec.is_empty():
		return entry.rooftop   # Wahrzeichen: Dach und Radaranker kommen aus dem Bauskript
	var walkable := entry.rooftop
	# Editor-Haus mit ROOF = NO ROOF ACCESS: kein Lift aufs Dach – das Radar ist dann nur sprengbar
	var no_access: bool = entry.body.has_meta("house_roof") and String(entry.body.get_meta("house_roof")) == "none"
	if not walkable and not no_access and minf(entry.size.x, entry.size.z) >= HQ_ROOF_MIN_SIDE and _tier_ring(entry) >= Rooftop.MIN_RING:
		if entry.lift.is_empty() and entry.floors.is_empty():
			_pick_lift_wall(entry)
		walkable = not entry.lift.is_empty()
		entry.rooftop = walkable
	if walkable and not entry.floors.has(entry.floor_count):
		entry.roof_lean = true
	var site := _radar_site(entry, walkable)
	var body := entry.body
	body.set_meta("radar_anchor", site["foot"])
	body.set_meta("radar_yaw", site["yaw"])
	# Auch ein von Haus aus begehbares Dach bleibt bei NO ROOF ACCESS für den Hack gesperrt (Editor-Hinweis)
	body.set_meta("radar_hackable", walkable and not no_access)
	if walkable:
		body.set_meta("radar_spot", site["spot"])
	elif body.has_meta("radar_spot"):
		body.remove_meta("radar_spot")
	var foot: Vector3 = site["foot"]
	reserve_roof(entry, InteriorFloors.rect(Vector2(foot.x, foot.z), Vector2(RADAR_FOOT, RADAR_FOOT)))
	return walkable


## Fläche auf dem Dach freihalten (lokal zum Körper, {"center", "half"}): Navigation (beim Bau des Dachs) und
## lookouts.gd weichen ihr aus. Ein schon gebautes Dach bekommt sie erst beim nächsten Bau mit.
func reserve_roof(entry: Entry, area: Dictionary) -> void:
	if entry != null and area.has("center") and area.has("half"):
		entry.roof_reserved.append(InteriorFloors.rect(area["center"], area["half"]))


## Liegt die Fläche (lokal zum Körper) auf einer reservierten Dachfläche? margin wächst beide.
static func roof_reserved_hit(entry: Entry, area: Dictionary, margin := 0.0) -> bool:
	if entry == null:
		return false
	var c: Vector2 = area["center"]
	var h: Vector2 = Vector2(area["half"]) + Vector2(margin, margin)
	var mine := Rect2(c - h, h * 2.0)
	for other: Dictionary in entry.roof_reserved:
		var oc: Vector2 = other["center"]
		var oh: Vector2 = other["half"]
		if mine.intersects(Rect2(oc - oh, oh * 2.0)):
			return true
	return false


## Fußboden des begehbaren Dachs (Welt), INF ohne Dachzugang. Für lookouts.gd und die Hack-Order.
func roof_floor_y(entry: Entry) -> float:
	if entry == null or not entry.rooftop or not is_instance_valid(entry.body):
		return INF
	return _floor_world_y(entry, entry.floor_count)


## Freier Ring um einen zurückgesetzten Aufbau ("_Tier", building_builder) – INF ohne Aufbau. Dieselbe Bauweise, die
## lookouts._tier_of liest: StaticBody3D-Kind mit Namen "*_Tier" und Kollisionsquader "Collision".
static func _tier_ring(entry: Entry) -> float:
	for child in entry.body.get_children():
		if not (child is StaticBody3D) or not str(child.name).ends_with("_Tier"):
			continue
		var shape := child.get_node_or_null("Collision")
		if shape is CollisionShape3D and (shape as CollisionShape3D).shape is BoxShape3D:
			var s: Vector3 = ((shape as CollisionShape3D).shape as BoxShape3D).size
			var p: Vector3 = (child as Node3D).position
			return minf(entry.size.x / 2.0 - absf(p.x) - s.x / 2.0, entry.size.z / 2.0 - absf(p.z) - s.z / 2.0)
	return INF


## RADARPLATZ auf einem gewöhnlichen Dach – deterministisch, ohne Würfel: feste Kandidaten in Wandkoordinaten der
## Aufzugswand (u entlang, v zur Wand), zuerst die dem Aufzug gegenüberliegende Seite. Ein Kandidat taugt, wenn die
## Grundfläche (RADAR_FOOT) aufs Deck passt und keine Sperrfläche berührt (Rooftop.deck_blockers sind schon um
## NAV_INSET gewachsen: Dachaufbauten, Aufbau "_Tier", Posten), Abstand zu Aufzugshaus und Türstreifen hält und – beim
## begehbaren Dach – der Standplatz RADAR_REACH davor frei auf dem Deck liegt. Die Schüssel schaut zum Standplatz.
## Ohne Aufzug (nur zum Sprengen) gilt dasselbe ohne Standplatz; findet sich nichts, steht es in der Dachmitte.
## Rückgabe {"foot": Vector3, "yaw": float, "spot": Vector3}, alles lokal zum Körper, y = Decköberkante.
func _radar_site(entry: Entry, walkable: bool) -> Dictionary:
	var size := entry.size
	var deck_y := size.y / 2.0 + Rooftop.DECK_HEIGHT
	var normal := entry.lift_normal if not entry.lift.is_empty() else Vector3.RIGHT
	var tangent := normal.cross(Vector3.UP)
	var a := MeshFactory.side_half_length(size, normal) - Rooftop.PARAPET_THICKNESS
	var b := MeshFactory.facade_half_extent(size, normal) - Rooftop.PARAPET_THICKNESS
	var blocked: Array[Rect2] = []
	for area: Dictionary in Rooftop.deck_blockers(entry.body, size):
		blocked.append(_rect2(area, 0.0))
	# Sockel und Schrank stehen auch nicht auf Flachem (Lüfterhaube, niedriger Klimakasten): nur für die Grundfläche
	var low := _radar_clutter(entry.body, deck_y)
	if not entry.lift.is_empty():
		blocked.append(_rect2(entry.lift, Rooftop.NAV_INSET + 0.3))
		for area: Dictionary in _lift_nav(entry):
			blocked.append(_rect2(area, 0.3))
	for area: Dictionary in entry.roof_reserved:
		blocked.append(_rect2(area, Rooftop.NAV_INSET))
	var foot_room := RADAR_FOOT + 0.05
	var spot_room := Rooftop.EDGE_INSET + 0.1
	# begehbar: zuerst die dem Aufzug gegenüberliegende Seite; nur zum Sprengen: zuerst die Dachmitte
	var vs: Array[float] = [-b + foot_room + 0.25, -b * 0.4, 0.0, b * 0.4]
	if not walkable:
		vs = [0.0, -b * 0.4, b * 0.4, -b + foot_room + 0.25]
	var us: Array[float] = [0.0, -a * 0.45, a * 0.45, -(a - foot_room - 0.25), a - foot_room - 0.25]
	for v: float in vs:
		for u: float in us:
			if absf(u) > a - foot_room or absf(v) > b - foot_room:
				continue
			var at := tangent * u + normal * v
			var foot_rect := Rect2(Vector2(at.x, at.z) - Vector2(RADAR_FOOT, RADAR_FOOT), Vector2(RADAR_FOOT, RADAR_FOOT) * 2.0)
			if _hits_any(blocked, foot_rect) or _hits_any(low, foot_rect):
				continue
			if not walkable:
				return {"foot": Vector3(at.x, deck_y, at.z), "yaw": 0.0, "spot": Vector3(at.x, deck_y, at.z)}
			# Standplatz: zuerst zum Aufzug hin, dann seitlich, zuletzt vom Aufzug weg
			for dir: Vector3 in [normal, tangent, -tangent, -normal]:
				var spot := at + dir * RADAR_REACH
				var su := spot.dot(tangent)
				var sv := spot.dot(normal)
				if absf(su) > a - spot_room or absf(sv) > b - spot_room:
					continue
				if _hits_any(blocked, Rect2(Vector2(spot.x, spot.z) - Vector2(0.3, 0.3), Vector2(0.6, 0.6))):
					continue
				return {"foot": Vector3(at.x, deck_y, at.z), "yaw": atan2(dir.x, dir.z), "spot": Vector3(spot.x, deck_y, spot.z)}
	# Nur zum Sprengen und der Ring um den Aufbau ist zu schmal: oben auf den Aufbau statt in ihn hinein
	if not walkable:
		var tier_foot := _tier_site(entry)
		if tier_foot.is_finite():
			return {"foot": tier_foot, "yaw": 0.0, "spot": tier_foot}
	return {"foot": Vector3(0.0, deck_y, 0.0), "yaw": 0.0, "spot": Vector3(0.0, deck_y, RADAR_REACH)}


## Radarplatz OBEN auf dem zurückgesetzten Aufbau ("_Tier") – lokal zum Körper, INF ohne Aufbau. Erster freier
## Kandidat gegen dessen Dachaufbauten (Antenne), sonst seine Mitte. Kein Würfel.
func _tier_site(entry: Entry) -> Vector3:
	for child in entry.body.get_children():
		if not (child is StaticBody3D) or not str(child.name).ends_with("_Tier"):
			continue
		var shape := child.get_node_or_null("Collision")
		if not (shape is CollisionShape3D) or not ((shape as CollisionShape3D).shape is BoxShape3D):
			continue
		var s: Vector3 = ((shape as CollisionShape3D).shape as BoxShape3D).size
		var p: Vector3 = (child as Node3D).position
		var top := p.y + s.y / 2.0 + Rooftop.DECK_HEIGHT
		var blocked := _radar_clutter(child as Node3D, top - p.y)
		for area: Dictionary in Rooftop.deck_blockers(child as Node3D, s):
			blocked.append(_rect2(area, 0.0))
		var room := Vector2(maxf(0.0, s.x / 2.0 - RADAR_FOOT - 0.3), maxf(0.0, s.z / 2.0 - RADAR_FOOT - 0.3))
		var foot_half := Vector2(RADAR_FOOT, RADAR_FOOT)
		for k: Vector2 in [Vector2.ZERO, Vector2(0.5, 0.0), Vector2(-0.5, 0.0), Vector2(0.0, 0.5), Vector2(0.0, -0.5),
				Vector2(0.5, 0.5), Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5)]:
			var at := Vector2(k.x * room.x, k.y * room.y)
			if not _hits_any(blocked, Rect2(at - foot_half, foot_half * 2.0)):
				return Vector3(p.x + at.x, top, p.z + at.y)
		return Vector3(p.x, top, p.z)
	return Vector3.INF


## Alles unter dem Knoten, was auf dem Deck (deck_y, lokal zum Knoten) steht und schon knapp darüber ragt – anders als
## Rooftop.deck_blockers (erst ab STEP_OVER, die Regel fürs Gehen): Lüfterhauben (0,5 m) und niedrige Klimakästen
## sperren den Radarsockel. Rechtecke lokal zum Knoten, 5 cm gewachsen. Nur beim Radarplatz, kein Würfel.
static func _radar_clutter(node: Node3D, deck_y: float) -> Array[Rect2]:
	var result: Array[Rect2] = []
	_radar_clutter_scan(node, Transform3D.IDENTITY, deck_y, result)
	return result


static func _radar_clutter_scan(node: Node, xform: Transform3D, deck_y: float, result: Array[Rect2]) -> void:
	for child in node.get_children():
		if not child is Node3D or not (child as Node3D).visible:
			continue
		var local := xform * (child as Node3D).transform
		var boxes: Array[AABB] = []
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			boxes.append(local * mesh_instance.get_aabb())
		var multi := child as MultiMeshInstance3D
		if multi != null and multi.multimesh != null and multi.multimesh.mesh != null:
			var part: AABB = multi.multimesh.mesh.get_aabb()
			for i in multi.multimesh.instance_count:
				boxes.append((local * multi.multimesh.get_instance_transform(i)) * part)
		for box: AABB in boxes:
			if box.end.y > deck_y + 0.05 and box.position.y < deck_y + Rooftop.HEAD_ROOM:
				result.append(Rect2(Vector2(box.position.x, box.position.z) - Vector2(0.05, 0.05),
					Vector2(box.size.x, box.size.z) + Vector2(0.1, 0.1)))
		_radar_clutter_scan(child, local, deck_y, result)


static func _rect2(area: Dictionary, grow: float) -> Rect2:
	var c: Vector2 = area["center"]
	var h: Vector2 = Vector2(area["half"]) + Vector2(grow, grow)
	return Rect2(c - h, h * 2.0)


static func _hits_any(rects: Array[Rect2], r: Rect2) -> bool:
	for other: Rect2 in rects:
		if other.intersects(r):
			return true
	return false


## Punkt auf die Navigation einer Etage bzw. des Dachs einrasten, y = deren Fußboden (Wrapper um _snap_to_floor) –
## für Stellen, die von draußen kommen: Aus- und Einstieg an einem Flugwagen auf dem Dach (vehicle_control).
## strict = true: Vector3.INF, wenn dort kein Fußboden der Navigation liegt (Lüfterkasten, Brüstungsstreifen, Karte
## noch nicht synchron), statt still den Wunschpunkt auf Fußbodenhöhe zu liefern. Den waagerechten Abstand zum
## Wunsch prüft der Aufrufer.
## Der Punkt muss auch in DIESEM Haus liegen (_level_at): floor_map hält die Etagen und Dächer ALLER Häuser (siehe
## floor_points). Zwei aneinanderstoßende begehbare Häuser mit gleich hohem Deck – liegt der Wunschpunkt knapp
## jenseits der eigenen Brüstung, war der nächste Navigationspunkt der des Nachbardachs: Der Agent stand auf Dach B,
## angemeldet auf A, und der nächste 0,1-s-Takt meldete Türgeräusch und Einbruch.
func snap_to_level(entry: Entry, level: int, wanted: Vector3, strict := false) -> Vector3:
	if entry == null or not is_instance_valid(entry.body):
		return Vector3.INF if strict else wanted
	if not strict:
		return _snap_to_floor(entry, level, wanted)
	var y := _floor_world_y(entry, level)
	var probe := Vector3(wanted.x, y + NAV_Y, wanted.z)
	var p := NavigationServer3D.map_get_closest_point(_map_for(entry, level), probe)
	if p == Vector3.ZERO or absf(p.y - probe.y) > 0.6:
		return Vector3.INF
	if _level_at(entry, Vector3(p.x, y + 0.1, p.z)) != level:
		return Vector3.INF
	return Vector3(p.x, y, p.z)


## Eine gerade abgesetzte Figur auf dieser Etage anmelden, wie _finish_ride es nach einer Aufzugsfahrt tut: Karte
## der Etage, Gebäude und Etage der Figur, besetzte Etage, Etagenmodell zeigen, Aufschneiden (auf dem Dach: nichts
## aufschneiden, siehe _set_cutaway), Signal floor_changed (main.gd setzt damit den Kamera-Pivot aufs Dach).
## OHNE door_passed: Wer aus einem Flugwagen aufs Dach steigt, kommt durch keine Tür – kein Türgeräusch, keine
## Einbruchsmeldung (bystanders). Erst diese Anmeldung verhindert, dass der 0,1-s-Takt die Figur als "neu im Haus"
## findet und genau das meldet.
func arrive_on_level(walker, entry: Entry, level: int) -> void:
	if walker == null or not is_instance_valid(walker) or entry == null or not entries.has(entry) \
			or not is_instance_valid(entry.body):
		return
	_ensure_floor(entry, level)
	_sync_walker_map(walker, level, entry)
	if _is_watched(walker):
		_agent_buildings[walker] = entry
		_agent_floors[walker] = level
	if sides_fog and _vs_fog(walker):   # Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: im Nebel gebaut und gebucht, nicht aufgeschnitten
		floor_changed.emit(walker, entry, level)
		return
	if not _occupied.has(entry):
		_occupied[entry] = {}
	_occupied[entry][level] = true
	_show_floor(entry, level)
	if not entry.occupied:
		entry.occupied = true
		_set_cutaway(entry, true)
	floor_changed.emit(walker, entry, level)


## Fläche auf einer Etage (meist dem Dach), auf der gerade etwas steht, das die Etage selbst nicht kennt: ein
## gelandeter Flugwagen (sky_cars.gd meldet ihn beim Aufsetzen an und beim Start wieder ab). free_spots und
## floor_points legen dort keine Stehpunkte hin – sonst stellte floor_life beim Ankommen der Agenten (floor_changed)
## einen Dachbewohner mitten in den Wagen. owner_id: beliebige eindeutige Zahl des Anmelders; area: Welt x/z.
func keep_clear(owner_id: int, entry: Entry, level: int, area: Rect2) -> void:
	_kept_clear[owner_id] = {"entry": entry, "level": level, "area": area}


func release_clear(owner_id: int) -> void:
	_kept_clear.erase(owner_id)


## Liegt p (Welt x/z) auf dieser Etage in einer angemeldeten Sperrfläche (keep_clear)?
func _in_kept_clear(entry: Entry, level: int, p: Vector2) -> bool:
	for item: Dictionary in _kept_clear.values():
		var area: Rect2 = item["area"]
		if item["entry"] == entry and int(item["level"]) == level and area.has_point(p):
			return true
	return false


## Punkt vor der Haustür auf dem Gehweg (_outside_spot) – für Figuren, die von außen kommen: die Insassen eines
## Flugwagens, dessen Dach gerade einstürzt (vehicle_control, sky_cars.roof_lost). Sie kommen dort heraus, wo
## remove_building die Deckstehenden hinsetzt. Gilt auch für ein schon abgemeldetes Haus, solange der Körper steht.
func outside_spot(entry: Entry, fallback: Vector3) -> Vector3:
	if entry == null:
		return Vector3(fallback.x, _walk_y(fallback, Config.SIDEWALK_HEIGHT), fallback.z)
	return _outside_spot(entry, fallback)


## Höhe, auf die eine Figur draußen gesetzt wird: ohne Gelände der Gehweg, mit Gelände knapp ÜBER der höheren von
## Türschwelle und Hang – eine Figur, die ein paar Zentimeter zu hoch steht, landet mit der Schwerkraft auf der
## Platte; eine zu tief gesetzte stäke darin fest.
static func _walk_y(p: Vector3, door_floor: float) -> float:
	if not Terrain.active:
		return Config.SIDEWALK_HEIGHT
	return maxf(door_floor, Terrain.height_at(p.x, p.z) + Config.SIDEWALK_HEIGHT) + 0.05


## Figur aus einem Obergeschoss vor die Tür setzen – derselbe Weg, den ein EINSTURZ für alle nimmt.
## NOTAUSGANG, nicht der Normalweg: Wer hinunter will, nimmt den Aufzug, dafür ist er da. Gedacht für ein
## Trupp-Mitglied, das die Kabine verpasst hat – ohne Treppe käme es von oben nie wieder herunter.
func put_outside(walker) -> void:
	if not is_instance_valid(walker):
		return
	var entry: Entry = _agent_buildings.get(walker)
	if entry == null or not is_instance_valid(entry.body):
		return
	_agent_buildings.erase(walker)
	_agent_floors.erase(walker)
	_agent_annex.erase(walker)
	_restore_walker(walker, _outside_spot(entry, walker.global_position), -1)
	door_passed.emit(walker, false)


## Fährt die Figur auf diese Etage; false, wenn es nicht geht (kein Aufzug in Reichweite, Etage gibt es nicht oder
## sie steht schon dort, Figur fährt schon, liegt, ist tot, sitzt im Auto oder ist gerade aus dem Spiel genommen).
## Zulässig ist jede Haltestelle (is_stop): 0 bis selectable_floors(entry) - 1 und die Keller (intern 28/29); die oberste
## Nummer ist bei Häusern mit Dachzugang das DACH (floor_count). Die Zieletage wird jetzt gebaut – ihre Navigation ist bis
## zur Ankunft längst synchron.
## FAHRZEIT nach Levels.rank (B2 -2, B1 -1, G 0 ...), nie nach der rohen Differenz: 28 - 0 wären 28 Etagen Fahrt.
## reach: Umkreis um die Kabine, in dem die Figur stehen muss (siehe _lift_info).
func ride(walker, target_floor: int, reach := Config.LIFT_REACH) -> bool:
	if net_puppet:
		return false   # Multiplayer Stufe 3b (2026-11-18): beim Mitspieler fährt nur der Host (LIFT_RIDE)
	var info := _lift_info(walker, reach)
	if info.is_empty():
		return false
	var entry: Entry = info["entry"]
	var from_floor: int = info["current"]
	if not is_stop(entry, target_floor) or target_floor == from_floor:
		return false
	if walker.is_dead or walker.is_down or walker.displaced or walker.in_vehicle != null or walker.boarding != null:
		return false
	_ensure_floor(entry, target_floor)

	var trip := Ride.new()
	trip.walker = walker
	trip.entry = entry
	trip.from_floor = from_floor
	trip.to_floor = target_floor
	trip.origin = walker.global_position
	# Fährt aus diesem Haus schon jemand von derselben Etage zur selben Etage (der Trupp steigt gemeinsam ein,
	# elevator_control schickt alle Mitfahrer im selben Frame), steigt die Figur ZU: gleiche Restdauer, keine zweite
	# Türzeit, keine zweite Anzeige-Animation. Sonst stünde die Kabine für den Zweiten schon auf der Zieletage, er käme
	# eine halbe Sekunde später an, und die Anzeige zählte erst wieder herunter.
	var shared := _shared_ride(entry, from_floor, target_floor)
	if shared != null:
		trip.duration = shared.duration
		trip.time = shared.time
	else:
		# Steht die Kabine woanders, kommt sie erst (die Figur wartet unsichtbar hinter der Tür – so einfach wie möglich)
		var approach := absi(Levels.rank(entry.cabin_floor) - Levels.rank(from_floor))
		var travel := absi(Levels.rank(target_floor) - Levels.rank(from_floor))
		trip.duration = Config.LIFT_DOOR_TIME + lift_floor_time(approach + travel) * (approach + travel)
		if not sides_fog or not _vs_fog(walker):   # Versus 0.9 (E1) Nacharbeit (2026-11-22): Fahrt im Nebel ohne Türton und Anzeige
			_play_door(entry, from_floor)
			_animate_lift(entry, from_floor, target_floor)
		entry.cabin_floor = target_floor
	_hide_walker(walker)
	_rides[walker] = trip
	_agent_buildings[walker] = entry
	_agent_floors[walker] = target_floor
	if net_bus != null:
		net_bus.call("lift_ride", walker, entries.find(entry), from_floor, target_floor, trip.duration - trip.time, shared != null)   # Multiplayer Stufe 3b (2026-11-18): LIFT_RIDE
	return true


## Laufende Fahrt in diesem Haus mit denselben Etagen (Einstieg und Ziel), der sich ein Mitfahrer anschließt; null = keine.
func _shared_ride(entry: Entry, from_floor: int, to_floor: int) -> Ride:
	for trip: Ride in _rides.values():
		if trip.entry == entry and trip.from_floor == from_floor and trip.to_floor == to_floor:
			return trip
	return null


## Laufende Fahrten: Zeit zählen, bei Ankunft aussteigen – und jeden Abbruchweg abfangen, damit NIE eine
## unsichtbare Figur zurückbleibt: gestorben oder umgeworfen (zurück an den Einstieg), Gebäude weg (remove_building
## ruft _finish_ride selbst, hier nur die Notbremse), Figur gelöscht (Fahrt vergessen).
func _update_rides(delta: float) -> void:
	if _rides.is_empty():
		return
	for walker in _rides.keys():
		var trip: Ride = _rides[walker]
		if not is_instance_valid(walker):
			_rides.erase(walker)
			continue
		if not entries.has(trip.entry) or walker.is_dead or walker.is_down:
			_finish_ride(trip, false)
			continue
		trip.time += delta
		if trip.time >= trip.duration:
			_finish_ride(trip, true)


## Ende einer Fahrt. arrived = true: in der Kabine der Zieletage aussteigen, Etage zeigen, Türgeräusch, Signal.
## Sonst zurück an den Einstieg (bzw. vor die Tür, wenn das Gebäude nicht mehr steht) – sichtbar, mit Kollision.
func _finish_ride(trip: Ride, arrived: bool) -> void:
	_rides.erase(trip.walker)
	if net_bus != null:
		net_bus.call("lift_end", trip.walker if is_instance_valid(trip.walker) else null, arrived)   # Multiplayer Stufe 3b (2026-11-18): LIFT_END
	var walker = trip.walker
	if not is_instance_valid(walker):
		return
	var entry := trip.entry
	var alive := entries.has(entry) and is_instance_valid(entry.body)
	var spot := trip.origin
	var level := trip.to_floor if arrived else trip.from_floor
	if arrived and alive:
		spot = _lift_exit(entry, trip.to_floor)
	elif not alive:
		spot = _outside_spot(entry, trip.origin)
		level = -1
	_restore_walker(walker, spot, level)
	if not alive:
		var was_inside: bool = _agent_buildings.erase(walker)
		_agent_floors.erase(walker)
		if was_inside:
			door_passed.emit(walker, false)  # er steht jetzt draußen: Kamera-Pivot herunter (main.gd)
		return
	# _is_watched statt _agents.has(walker): _agents IST squad.agents, ein typisiertes Array[Agent] – hat() mit einer
	# fremden Figur (Bewohner, Polizist im Aufzug) wirft dort zwei Fehlerzeilen je Fahrt („Attempted to use 'has' an
	# object into a TypedArray“). Wer während der Fahrt aus der Beobachtung fiel (unwatch), bekommt keinen Eintrag mehr.
	if _is_watched(walker):
		_agent_buildings[walker] = entry
		_agent_floors[walker] = level
	entry.cabin_floor = trip.to_floor
	var dest: Floor = entry.floors.get(trip.to_floor)
	if dest != null and not dest.lift.is_empty():
		InteriorFloors.set_cabin(dest.lift, true, arrived)
	if sides_fog and _vs_fog(walker):   # Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: Ankunft im Nebel ohne Aufschneiden und Türton
		floor_changed.emit(walker, entry, level)
		return
	if not _occupied.has(entry):
		_occupied[entry] = {}
	_occupied[entry][level] = true
	_show_floor(entry, level)
	if not entry.occupied:
		entry.occupied = true
		_set_cutaway(entry, true)
	if arrived:
		_play_door(entry, level)
	floor_changed.emit(walker, entry, level)  # auch nach einem Abbruch: er steht wieder auf der Einstiegsetage (siehe Signal)


## Die Figur verschwindet in der Kabine – dieselben Schritte wie vehicle_control._embark und street_crime._enter_car,
## dazu displaced, damit Kampf, Zielerfassung, Zeugen und Ruhezonen sie nicht mehr als Figur im Raum sehen.
func _hide_walker(walker) -> void:
	walker.move_to(walker.global_position)  # Pfad beenden, sonst zeichnet agent_paths eine Linie quer durch die Stadt
	walker.velocity = Vector3.ZERO
	walker.displaced = true
	walker.visible = false
	if walker.has_method("end_squat"):
		walker.end_squat()  # sonst erschiene er gehockt auf der Zieletage
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	var collision: Node = walker.get_node_or_null("Collision")
	if collision != null:
		collision.set_deferred("disabled", true)
	if walker.nav_agent != null:
		walker.nav_agent.avoidance_enabled = false


## Umkehrung von _hide_walker an einem Punkt (wie vehicle_control._disembark): Liegende behalten ihre abgeschaltete
## Kollision, damit die Umfall-Animation weiterläuft, wie sie ist. level = Etage des Punkts (-1 = draußen) für die
## Wahl der Navigationskarte – vor dem Setzen des Ziels, sonst rechnet der Agent seinen Weg auf der falschen Karte.
func _restore_walker(walker, spot: Vector3, level: int) -> void:
	_sync_walker_map(walker, level)
	walker.global_position = spot + Vector3(0.0, RIDE_EXIT_LIFT, 0.0)
	walker.velocity = Vector3.ZERO
	walker.displaced = false
	walker.visible = true
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	var collision: Node = walker.get_node_or_null("Collision")
	if collision != null:
		collision.set_deferred("disabled", walker.is_down)
	if walker.nav_agent != null:
		walker.nav_agent.avoidance_enabled = not walker.is_down
	walker.move_to(spot)  # stehen bleiben statt loszulaufen


## Kabinenmitte auf einer Etage in Weltkoordinaten.
func _lift_world_center(entry: Entry, level: int) -> Vector3:
	var local := _lift_local_center(entry)
	var center := entry.body.global_position
	return Vector3(center.x + local.x, _floor_world_y(entry, level), center.z + local.z)


## Ausstiegspunkt: die Kabinenmitte der Zieletage, auf die Navigation dieser Etage eingerastet. Die Kabine liegt
## nachweislich auf ihr – im Obergeschoss über lift_nav_rects, im Erdgeschoss innerhalb der drei Streifen
## (der Schacht steht mindestens 1,2 m von der Außenwand und 2 m von den Ecken entfernt).
func _lift_exit(entry: Entry, level: int) -> Vector3:
	return _snap_to_floor(entry, level, _lift_world_center(entry, level))


## Punkt auf die Navigation der Etage einrasten: Weicht das Ergebnis der Karte zu weit ab (Karte noch nicht
## synchron, fremdes Polygon einer anderen Höhe), bleibt es beim Wunschpunkt.
func _snap_to_floor(entry: Entry, level: int, wanted: Vector3) -> Vector3:
	var y := _floor_world_y(entry, level)
	var probe := Vector3(wanted.x, y + NAV_Y, wanted.z)
	var p := NavigationServer3D.map_get_closest_point(_map_for(entry, level), probe)
	if p != Vector3.ZERO and absf(p.y - probe.y) < 0.6 and Vector2(p.x - probe.x, p.z - probe.z).length() < 1.0:
		return Vector3(p.x, y, p.z)
	return Vector3(wanted.x, y, wanted.z)


## Punkt vor der Tür auf dem Gehweg – für Figuren, deren Gebäude eingestürzt ist (während der Fahrt oder oben stehend).
## closest_point kennt keine Navigations-Layer: In einer Gasse kann der nächste Punkt der Stadt-Karte im
## Erdgeschoss-Polygon des Nachbarhauses liegen (gemessen: 6 m vor einer Tür lag er in Building_621). Dann bleibt es
## beim Wunschpunkt selbst, 1,5 m vor der Fassade – dort ist Gehweg, das Haus stand ja an der Straße.
func _outside_spot(entry: Entry, fallback: Vector3) -> Vector3:
	if not is_instance_valid(entry.body):
		return Vector3(fallback.x, _walk_y(fallback, Config.SIDEWALK_HEIGHT), fallback.z)
	var n := entry.door_normal
	var door_floor := entry.body.global_position.y - entry.size.y / 2.0
	var wanted := entry.body.global_position + n.cross(Vector3.UP) * entry.door_offset \
		+ n * (MeshFactory.facade_half_extent(entry.size, n) + 1.5)
	wanted.y = door_floor + NAV_Y
	var p := _navigation.closest_point(wanted)
	if p == Vector3.ZERO or Vector2(p.x - wanted.x, p.z - wanted.z).length() > 4.0 or not _navigation.is_walkway(p):
		return Vector3(wanted.x, _walk_y(wanted, door_floor), wanted.z)
	return Vector3(p.x, _walk_y(p, door_floor), p.z)


## Fahrzeit JE ETAGE einer Fahrt über floors Etagen (Anfahrt der Kabine mitgezählt): die ersten
## LIFT_EXPRESS_FROM zum vollen Satz, jede weitere im Express (Config.LIFT_EXPRESS_TIME). Als Durchschnitt,
## damit Anzeige und Ankunft im Gleichschritt bleiben.
static func lift_floor_time(floors: int) -> float:
	if floors <= Config.LIFT_EXPRESS_FROM:
		return Config.LIFT_TIME_PER_FLOOR
	var total := Config.LIFT_TIME_PER_FLOOR * Config.LIFT_EXPRESS_FROM \
		+ Config.LIFT_EXPRESS_TIME * (floors - Config.LIFT_EXPRESS_FROM)
	return total / float(floors)


func _play_door(entry: Entry, level: int) -> void:
	if sfx != null and is_instance_valid(entry.body):
		sfx.play_at(Config.SFX_DOOR, _lift_world_center(entry, level))


## Sichtbare Fahrt auf allen gebauten Etagen: Die Türen der Einstiegsetage schließen sich, die Anzeige zählt
## die Etagen durch (erst die Anfahrt der Kabine, dann die Fahrt), die Türen der Zieletage öffnen sich beim
## Aussteigen (_finish_ride). Rein kosmetisch – die Tweens hängen an den Etagenknoten und sterben mit ihnen.
## Gezählt wird im RAUM DER HALTESTELLEN (stop_index: B2 0, B1 1, G 2 ...) – dieselben Indizes wie die Punkte der Anzeige
## (build_lift bekommt lift_stops().size()). Ohne Keller ist der Index die Etage, also alles wie vorher.
func _animate_lift(entry: Entry, from_floor: int, to_floor: int) -> void:
	var steps: Array = []  # [Wartezeit vor dem Schritt, Index der Anzeige]
	var cursor := _stop_slot(entry, entry.cabin_floor)
	var from_index := _stop_slot(entry, from_floor)
	var to_index := _stop_slot(entry, to_floor)
	var per_floor := lift_floor_time(absi(cursor - from_index) + absi(to_index - from_index))
	while cursor != from_index:
		cursor += signi(from_index - cursor)
		steps.append([per_floor, cursor])
	var first := true
	while cursor != to_index:
		cursor += signi(to_index - cursor)
		steps.append([per_floor + (Config.LIFT_DOOR_TIME if first else 0.0), cursor])
		first = false
	for level: int in entry.floors.keys():
		var storey: Floor = entry.floors[level]
		if storey.lift.is_empty() or not is_instance_valid(storey.node):
			continue
		if level == from_floor:
			InteriorFloors.set_cabin(storey.lift, false, true)
		if storey.display_tween != null and storey.display_tween.is_valid():
			storey.display_tween.kill()
		var parts := storey.lift
		var tween := storey.node.create_tween()
		for step: Array in steps:
			var index: int = step[1]
			tween.tween_interval(step[0])
			tween.tween_callback(func() -> void: InteriorFloors.set_display(parts, index))
		storey.display_tween = tween


## Index einer Ebene in der Anzeige (stop_index); hält der Aufzug dort nicht (sollte nie vorkommen), der Rang-Index –
## geklemmt, damit die Animation nie ins Leere zählt.
func _stop_slot(entry: Entry, level: int) -> int:
	var index := stop_index(entry, level)
	if index >= 0:
		return index
	return clampi(Levels.rank(level) + entry.basement_count, 0, maxi(lift_stops(entry).size() - 1, 0))


## Klickziel für main.gd: Zeigt die Maus auf ein aufgeschnittenes Obergeschoss oder einen gezeigten KELLER, liegt das
## Laufziel auf dessen Navigation statt auf dem Boden darunter bzw. darüber (der Klick-Raycast trifft nur den Boden).
## from/to = Strahl der Kamera, fallback = das bisherige Ziel; zurück kommt ein Punkt auf der Etage oder unverändert fallback.
## Sind mehrere Häuser offen (zwei Trupps, später Brücken), gewinnt der Treffer mit dem KLEINSTEN Strahlparameter – die
## Ebene, die der Strahl zuerst erreicht, also die, die man sieht. Vorher gewann das erste Haus in _occupied.
## Keller (intern 28/29) sind "> 0" und laufen hier ohne Sonderfall mit.
## DURCHGÄNGE (Etappe 2): Die Annex-Hälften der gezeigten Ebene zählen mit – Brückendeck und Tunnelboden, je auf ihrer eigenen
## Fußbodenhöhe; auch dort gewinnt der kleinste Strahlparameter.
func click_target(from: Vector3, to: Vector3, fallback: Vector3) -> Vector3:
	var dir := to - from
	if absf(dir.y) < 0.001:
		return fallback
	var best := fallback
	var best_s := INF
	for entry: Entry in _occupied.keys():
		if entry.shown_floor <= 0 or not is_instance_valid(entry.body):
			continue
		var y := _floor_world_y(entry, entry.shown_floor)
		var s := (y - from.y) / dir.y
		if s >= 0.0 and s <= 1.0 and s < best_s:
			var hit := from + dir * s
			var center := entry.body.global_position
			if absf(hit.x - center.x) <= entry.size.x / 2.0 + 0.5 and absf(hit.z - center.z) <= entry.size.z / 2.0 + 0.5:
				var p := NavigationServer3D.map_get_closest_point(floor_map, Vector3(hit.x, y + NAV_Y, hit.z))
				if p != Vector3.ZERO and absf(p.y - (y + NAV_Y)) < 0.6:
					best = p
					best_s = s
		for annex: Dictionary in entry.annexes:
			if int(annex["level"]) != entry.shown_floor:
				continue
			var ay := float(annex["floor_y"])
			var t := (ay - from.y) / dir.y
			if t < 0.0 or t > 1.0 or t >= best_s:
				continue
			var at := from + dir * t
			if not _annex_contains(annex, at, 0.0, ANNEX_SPLIT_HYSTERESIS, 0.5):
				continue
			var q := NavigationServer3D.map_get_closest_point(floor_map, Vector3(at.x, ay + NAV_Y, at.z))
			if q != Vector3.ZERO and absf(q.y - (ay + NAV_Y)) < 0.6:
				best = q
				best_s = t
	return best


# ==============================================================================
#  KELLER, ANNEXE, TRANSIT (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19)
# ==============================================================================
## Öffentliche Schnittstelle laut Vertrag (final.md §2). Alle Ebenen hier sind INTERN (Keller 28/29, levels.gd); auf Platte
## stehen sie als -1/-2 und werden nur in mission_data/orders_data umgerechnet.

## Fußbodenhöhe einer Ebene in Weltkoordinaten – öffentlich für Durchgänge, Kiosks, Untergrund-Ansicht und Editor.
## Keller: Unterkante - FLOOR_HEIGHT * d - BASEMENT_EXTRA (siehe _floor_world_y).
## level intern ODER öffentlich: -1/-2 (Platte, Editor-Etagenleiste) gelten als B1/B2 (Levels.from_public) – „draußen“ hat keinen
## Fußboden eines Hauses, eine negative Zahl kann hier also nur einen Keller meinen.
func floor_world_y(entry: Entry, level: int) -> float:
	if level < 0:
		level = Levels.from_public(level)
	return _floor_world_y(entry, level)


## Gibt es diese Ebene im Haus (Etagen, begehbares Dach, vorhandene Keller)? level intern oder öffentlich (-1/-2).
func has_level(entry: Entry, level: int) -> bool:
	if entry == null:
		return false
	if level < 0:
		level = Levels.from_public(level)
	return _has_level(entry, level)


## EDITOR (Etappe 4): Ebene eines Hauses ohne Figuren zeigen – was editor_world.show_level bisher selbst tat (_show_floor +
## Aufschneiden), dazu die Buchung in _occupied: Erst damit liefert underground_spaces() einen gezeigten Keller als Schnittraum
## (die Editor-UndergroundView liest dieselbe Liste wie das Spiel). underground_changed kommt sofort – im Editor läuft der Takt
## nicht (keine Agenten, _physics_process steigt vorher aus). level intern oder öffentlich; eine Ebene, die es nicht gibt, wird
## das Erdgeschoss. Rückgabe: die gezeigte Ebene (intern), -1 = kein gültiges Haus.
## NUR IM EDITOR: Im Spiel baut der Takt _occupied jedes Mal aus den Figuren neu und klappte das Haus gleich wieder zu.
func editor_show(entry: Entry, level: int) -> int:
	if entry == null or not is_instance_valid(entry.body) or not entry.body.is_inside_tree():
		return -1
	if level < 0:
		level = Levels.from_public(level)
	if not _has_level(entry, level):
		level = 0
	_occupied[entry] = {level: true}
	_show_floor(entry, level)
	if not entry.occupied:
		entry.occupied = true
		_set_cutaway(entry, true)
	_check_underground()
	return level


## EDITOR: Gegenstück zu editor_show – Haus zuklappen, Kleinkram der gezeigten Etage auf Schonfrist, Schnittraum weg.
## Ein schon abgerissenes Haus (freie Karte baut bei jedem Abgleich neu) wird nur ausgetragen, nicht mehr angefasst.
func editor_close(entry: Entry) -> void:
	if entry == null:
		return
	_occupied.erase(entry)
	if is_instance_valid(entry.body) and entry.body.is_inside_tree():
		entry.occupied = false
		_set_cutaway(entry, false)
		if entry.shown_floor >= 0 and entry.floors.has(entry.shown_floor):
			_park_detail(entry.floors[entry.shown_floor])
	_check_underground()


## Zahl der Kellergeschosse eines Hauses (0 .. Levels.MAX_BASEMENTS); null = 0.
func basements_of(entry: Entry) -> int:
	return entry.basement_count if entry != null else 0


## HALTESTELLEN des Aufzugs von unten nach oben: Keller zuerst (B2, B1 = intern 29, 28), dann 0 .. selectable_floors-1 –
## das Dach bleibt die oberste wählbare Nummer. Ohne Keller genau die alte Kachelfolge [0 .. selectable_floors-1]. Ob es
## überhaupt einen Aufzug gibt, sagt diese Liste nicht (lift_at / entry.lift).
func lift_stops(entry: Entry) -> Array[int]:
	var stops: Array[int] = []
	if entry == null:
		return stops
	for d: int in range(entry.basement_count, 0, -1):
		stops.append(Levels.basement(d))
	for level: int in range(selectable_floors(entry)):
		stops.append(level)
	return stops


## Lage einer Ebene in lift_stops – Kachel der Tafel, Stockwerksanzeige, Index für interior_floors.build_lift. Für jede
## Haltestelle gleich Levels.rank(level) + basement_count; -1, wenn der Aufzug dort nicht hält.
func stop_index(entry: Entry, level: int) -> int:
	return lift_stops(entry).find(level)


## Hält der Aufzug dieses Hauses auf dieser Ebene?
func is_stop(entry: Entry, level: int) -> bool:
	return lift_stops(entry).has(level)


## Öffnung in der Außenwand einer Ebene für einen Durchgang (Tunnelmund, Brückentür, Kiosk-Ausgang): normal = Wand,
## offset = Lage entlang der Wand (Tangente normal × UP, wie Türen und interior_kit), width = lichte Breite. passable = false:
## nur Rahmen und freie Spur, Wand und Fensterbank bleiben zu (Kiosk-Ausgang im B1-Portal). Wird in entry.openings eingetragen,
## VOR dem Bau der Ebene – dann bekommt sie alles: Vorplatz und Portalrahmen (interior_kit), Lücke im Liner (Keller),
## Lücke in der Kollision (_level_walls), Navigation durch die Wand (_opening_nav_rects) und die möbelfreie Spur
## (_opening_lanes). Kommt sie NACH dem Bau (Editor), werden Navigation und Kollision neu gemacht, das Modell nicht.
## Die Normale rastet auf die nächste Hausachse ein; Breite und Lage werden geklemmt wie im Baukasten (beide Pfosten des
## Portalrahmens passen an die Wand). Dieselbe Öffnung (Durchgang, Wand) ein zweites Mal ersetzt die erste.
func add_opening(entry: Entry, level: int, normal: Vector3, offset: float, width: float, passage_id: String,
		passable := true) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	if level < 0:
		level = Levels.from_public(level)   # öffentliche Kellernummer (-1/-2) aus Versehen: intern 28/29
	var n := _axis_normal(normal)
	if n == Vector3.ZERO:
		push_warning("building_interiors.add_opening: Normale %s taugt nicht (%s)" % [str(normal), passage_id])
		return
	var side := MeshFactory.side_half_length(entry.size, n) - Config.WALL_THICKNESS
	var w := clampf(width, 0.8, maxf(side * 2.0 - 2.0 * (InteriorKit.PORTAL_POST + 0.1), 0.8))
	var o := clampf(offset, -side + w / 2.0, side - w / 2.0) if side > w / 2.0 else 0.0
	var list: Array = entry.openings.get(level, [])
	for i in range(list.size() - 1, -1, -1):
		var old: Dictionary = list[i]
		if String(old["passage"]) == passage_id and old["normal"] == n and passage_id != "":
			list.remove_at(i)
	list.append({"normal": n, "offset": o, "width": w, "passage": passage_id, "passable": passable})
	entry.openings[level] = list
	if level == PILLAR_LEVEL and not entry.floors.has(level):
		# Pfeilerplätze meiden Öffnungen: Solange B1 nicht steht, wird neu geplant (gebaut ist dann noch nichts)
		entry.pillars_planned = false
		entry.pillars.clear()
	if entry.floors.has(level):
		push_warning("building_interiors.add_opening: Ebene %d von %s steht schon – nur Navigation und Kollision neu (%s)"
			% [level, building_code(entry), passage_id])
		_refresh_passages(entry, level)


## Nächste Hausachse (±X/±Z) zu einer Richtung, ZERO bei einer senkrechten oder leeren Richtung.
static func _axis_normal(v: Vector3) -> Vector3:
	var flat := Vector2(v.x, v.z)
	if flat.length_squared() < 0.01:
		return Vector3.ZERO
	if absf(flat.x) >= absf(flat.y):
		return Vector3.RIGHT if flat.x > 0.0 else Vector3.LEFT
	return Vector3.BACK if flat.y > 0.0 else Vector3.FORWARD


## Annex-Hälfte (Tunnel oder Brücke) an ein Haus hängen – VOR dem Bau der Ebene; trägt in _by_cell ein, damit _level_at
## Figuren darauf diesem Haus zuordnet. Schema:
##   {"center": Vector2 (Welt x/z), "half": Vector2, "yaw": float, "level": int (intern), "floor_y": float (Welt),
##    "kind": "tunnel" | "bridge", "passage": String, "split": Vector3, "peer": Entry | null, "peer_level": int}
##   center/half/yaw: das Rechteck DIESER Hälfte (Fassade bis Teilung), half = LICHTE halbe Maße (innen zwischen Tunnelwänden
##     bzw. Geländern; die Navigation rückt davon noch NAV_INSET ein). yaw wie Node3D.rotation.y: Welt = Mitte + Basis(UP, yaw)
##     * lokal, half.x entlang des lokalen x, half.y entlang des lokalen z – dieselbe Drehung wie die Schnittvolumen
##     (underground_cut.gdshaderinc). Welche Achse die Länge ist, folgt aus split: Die Seite des Rechtecks, an der der
##     Teilungspunkt liegt, ist das Teilungsende, die gegenüberliegende das Fassadenende.
##   level intern (Keller 28/29; eine öffentliche -1/-2 wird umgerechnet), floor_y = Fußboden der Hälfte (Welt) – gleich hoch
##     wie die Ebene des Hauses (±ANNEX_LEVEL_TOLERANCE, sonst Warnung: walker._goal_y nimmt auf der Etagenkarte die eigene Höhe).
##   peer/peer_level: Haus und Ebene am anderen Ende (null = Sackgasse, z. B. Tunnel zu einem Kiosk).
## Klassifizierung: gedrehtes Rechteck, über den Teilungspunkt hinaus um 0,3 m verlängert; y-Band [floor_y - 1, floor_y + 2,5).
## Das Wörterbuch wird NICHT kopiert: add_annex ergänzt es um interne Schlüssel ("_axis", "_toward", "_len", "_wid") und
## annex_of liefert genau dieses Objekt zurück – passages.gd kann es also wiedererkennen.
## Steht die Ebene schon (Editor, späte Anmeldung), wird ihre Navigation neu gebacken (_refresh_passages).
func add_annex(entry: Entry, annex: Dictionary) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	if not _prepare_annex(annex):
		push_warning("building_interiors.add_annex: unbrauchbarer Annex %s" % str(annex.get("passage", "?")))
		return
	var level := int(annex["level"])
	var expected := _floor_world_y(entry, level)
	if absf(float(annex["floor_y"]) - expected) > ANNEX_LEVEL_TOLERANCE:
		push_warning("building_interiors.add_annex: %s liegt %.2f m neben Ebene %d von %s (erlaubt ±%.1f)" % [
			str(annex["passage"]), float(annex["floor_y"]) - expected, level, building_code(entry), ANNEX_LEVEL_TOLERANCE])
	if String(annex["kind"]) == "bridge" and Levels.is_upper(level) and level < Config.BRIDGE_MIN_LEVEL:
		push_warning("building_interiors.add_annex: Brücke %s auf Etage %d (erst ab %d)" % [
			str(annex["passage"]), level, Config.BRIDGE_MIN_LEVEL])
	if entry.rooftop and level == entry.floor_count:
		# Das Dach backt seine Navigation über Rooftop.build_navigation – dort kommt keine Hälfte hinein
		push_warning("building_interiors.add_annex: %s endet auf dem Dach von %s – dort ohne Navigation" % [
			str(annex["passage"]), building_code(entry)])
	_index_annex(entry, annex)
	if entry.floors.has(level):
		_refresh_passages(entry, level)


## Einen vorbereiteten Annex (_prepare_annex) eintragen – Teil von add_annex, ebenso für die Reststücke eines Einsturzes
## (_cave_in): in entry.annexes (einmal), Schnellkasten "_box", "_facade_end" und je berührtem Block in _by_cell. Ohne Neubacken.
func _index_annex(entry: Entry, annex: Dictionary) -> void:
	if not entry.annexes.has(annex):
		entry.annexes.append(annex)
	# in jedem Block eintragen, den das (verlängerte) Rechteck berührt – einmal je Block. Lange Durchgänge (bis ~120 m) stehen
	# so in zwei, drei Blöcken; jeder Abschnitt ist ein eigener Annex, sein Kasten (_box) deckt nur ihn.
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var length := float(annex["_len"])
	var wid := float(annex["_wid"])
	for at: Vector2 in [Vector2(-length - ANNEX_FACADE_GROW, -wid), Vector2(length + ANNEX_SPLIT_HYSTERESIS, -wid),
			Vector2(length + ANNEX_SPLIT_HYSTERESIS, wid), Vector2(-length - ANNEX_FACADE_GROW, wid)]:
		var p := _annex_point(annex, at.x, at.y)
		low = Vector2(minf(low.x, p.x), minf(low.y, p.z))
		high = Vector2(maxf(high.x, p.x), maxf(high.y, p.z))
	# Schnelltest des Takts (_annex_holds): achsparalleler Kasten um das gewachsene Rechteck, mit Luft für ANNEX_SIDE_GROW
	annex["_box"] = Rect2(low, high - low).grow(ANNEX_SIDE_GROW + 0.1)
	# FASSADENENDE: Liegt das hintere Ende (-len) im Grundriss (mit Luft für INTO_HOUSE und eine knapp verfehlte Fassade), ist
	# dieser Abschnitt der erste der Hälfte – dort schließt die Öffnung an (_annex_nav_polys bündig). Sonst ist es ein Knick.
	var back := _annex_point(annex, -length, 0.0)
	var body_at := entry.body.global_position
	# Ein Reststück, dessen hinteres Ende an einer Einsturzstelle liegt ("_caved_back"), ist nie ein Fassadenende – auch nicht,
	# wenn der Einsturz knapp vor der Fassade war (dort steht Schutt, kein Mund).
	annex["_facade_end"] = absf(back.x - body_at.x) <= entry.size.x / 2.0 + 0.6 \
		and absf(back.z - body_at.z) <= entry.size.z / 2.0 + 0.6 and not bool(annex.get("_caved_back", false))
	var cell_low := _cell_of(Vector3(low.x, 0.0, low.y))
	var cell_high := _cell_of(Vector3(high.x, 0.0, high.y))
	for cx in range(cell_low.x, cell_high.x + 1):
		for cz in range(cell_low.y, cell_high.y + 1):
			var key := Vector2i(cx, cz)
			if not _by_cell.has(key):
				_by_cell[key] = []
			if not (_by_cell[key] as Array).has(entry):
				_by_cell[key].append(entry)


## Schlüssel eines Annexes prüfen, Typen angleichen (Vector3 -> x/z, öffentliche Kellerebene -> intern) und die Achsen
## ablegen: "_axis" (0 = lokales x ist die Länge, 1 = lokales z), "_toward" (+1/-1: Richtung zur Teilung entlang dieser
## Achse), "_len" (halbe Länge), "_wid" (halbe lichte Breite). false = unbrauchbar (keine Maße, keine Ebene).
static func _prepare_annex(annex: Dictionary) -> bool:
	var raw_center: Variant = annex.get("center")
	if raw_center is Vector3:
		annex["center"] = Vector2((raw_center as Vector3).x, (raw_center as Vector3).z)
	elif not raw_center is Vector2:
		return false
	var raw_half: Variant = annex.get("half")
	if raw_half is Vector3:
		annex["half"] = Vector2((raw_half as Vector3).x, (raw_half as Vector3).z)
	elif not raw_half is Vector2:
		return false
	var half: Vector2 = annex["half"]
	if half.x <= 0.05 or half.y <= 0.05 or not annex.has("level") or not annex.has("floor_y"):
		return false
	annex["yaw"] = float(annex.get("yaw", 0.0))
	var level := int(annex["level"])
	if level < 0:
		annex["level"] = Levels.from_public(level)
	annex["floor_y"] = float(annex["floor_y"])
	annex["kind"] = String(annex.get("kind", "tunnel"))
	annex["passage"] = String(annex.get("passage", ""))
	if not annex.has("peer"):
		annex["peer"] = null
	var peer_level := int(annex.get("peer_level", annex["level"]))
	annex["peer_level"] = Levels.from_public(peer_level) if peer_level < 0 else peer_level
	# Teilungsende: die Rechteckseite, an der split liegt (relativ zur halben Seitenlänge gemessen)
	var center: Vector2 = annex["center"]
	var split: Variant = annex.get("split")
	var local := Vector3.ZERO
	if split is Vector3:
		local = Vector3((split as Vector3).x - center.x, 0.0, (split as Vector3).z - center.y).rotated(Vector3.UP, -float(annex["yaw"]))
	elif split is Vector2:
		local = Vector3((split as Vector2).x - center.x, 0.0, (split as Vector2).y - center.y).rotated(Vector3.UP, -float(annex["yaw"]))
	var axis := 0
	if absf(local.x) / half.x < absf(local.z) / half.y:
		axis = 1
	elif is_zero_approx(local.x) and is_zero_approx(local.z) and half.y > half.x:
		axis = 1   # ohne Teilungspunkt: die längere Seite ist die Länge (Richtung dann beliebig)
	var along := local.x if axis == 0 else local.z
	var toward := -1.0 if along < 0.0 else 1.0
	# LANGE DURCHGÄNGE MIT KNICKEN (Etappe 3): Je Wegabschnitt ein Annex, alle mit DEMSELBEN Teilungspunkt. Für einen Abschnitt,
	# der nicht an der Teilung endet, liegt split seitlich daneben – die Regel oben nähme dann die Querachse als Länge (L-Tunnel:
	# erster Schenkel nach Osten, Teilung 5 m nördlich des Knicks -> Länge = halbe Breite). Die Wegrichtung des Abschnitts
	# (Fassade -> Teilung) entscheidet deshalb, wenn sie bekannt ist: "dir" (Vector2/Vector3, Welt x/z) oder die Ecken von
	# passages.gd ("corners": a - Seite, b - Seite, … mit a am Fassaden-, b am Teilungsende, also corners[1] - corners[0] = Weg).
	# Bei einem geraden Durchgang ergibt das genau dieselben Achsen wie split.
	var way := _annex_way(annex)
	if way != Vector2.ZERO:
		var turned := Vector3(way.x, 0.0, way.y).rotated(Vector3.UP, -float(annex["yaw"]))
		axis = 0 if absf(turned.x) >= absf(turned.z) else 1
		toward = (-1.0 if turned.x < 0.0 else 1.0) if axis == 0 else (-1.0 if turned.z < 0.0 else 1.0)
	annex["_axis"] = axis
	annex["_toward"] = toward
	annex["_len"] = half.x if axis == 0 else half.y
	annex["_wid"] = half.y if axis == 0 else half.x
	# TEILUNGSENDE: Endet dieser Abschnitt an der Teilung (split liegt an seinem vorderen Ende)? Ohne split: ja (ein Abschnitt).
	# Nur dort reicht das Netz ANNEX_NAV_OVERLAP in die Gegenhälfte; Knicke werden eingerückt (_annex_nav_polys).
	var split_end := true
	if split is Vector3 or split is Vector2:
		var at_split := Vector2(local.x * toward, local.z) if axis == 0 else Vector2(local.z * toward, local.x)
		split_end = absf(at_split.x - float(annex["_len"])) <= 0.25 and absf(at_split.y) <= float(annex["_wid"]) + 0.25
	annex["_split_end"] = split_end
	return true


## Wegrichtung eines Annex-Abschnitts (Welt x/z, Fassade -> Teilung), ZERO = unbekannt: "dir" oder die Ecken von passages.gd.
static func _annex_way(annex: Dictionary) -> Vector2:
	var raw: Variant = annex.get("dir")
	if raw is Vector2:
		return (raw as Vector2).normalized() if (raw as Vector2).length_squared() > 0.0001 else Vector2.ZERO
	if raw is Vector3:
		var flat := Vector2((raw as Vector3).x, (raw as Vector3).z)
		return flat.normalized() if flat.length_squared() > 0.0001 else Vector2.ZERO
	var corners: Variant = annex.get("corners")
	if corners is PackedVector2Array and (corners as PackedVector2Array).size() == 4:
		var c: PackedVector2Array = corners
		var d := c[1] - c[0]
		return d.normalized() if d.length_squared() > 0.0001 else Vector2.ZERO
	return Vector2.ZERO


## Annex, auf dem die Figur gerade steht ({} = keiner: im Haus selbst oder draußen) – das Wörterbuch aus add_annex. Geführt im
## 0,1-s-Takt (wie building_of/floor_of): für beobachtete Figuren, nicht während einer Aufzugsfahrt.
func annex_of(walker) -> Dictionary:
	if walker == null:
		return {}
	var annex: Variant = _agent_annex.get(walker)
	return annex if annex is Dictionary else {}


## Steht die Figur UNTER der Straße – auf einer Kellerebene oder in einem Tunnel-Annex? (Kamera taucht ab, Sichtregel.)
## Ein Tunnel-Annex trägt eine Kellerebene (28/29), der erste Test fängt ihn also schon; der zweite ist die Absicherung für
## einen Tunnel, dessen Ebene (falsch angemeldet) keine Kellerebene wäre.
func is_underground(walker) -> bool:
	if Levels.is_basement(int(_agent_floors.get(walker, Levels.OUTSIDE))):
		return true
	return String(annex_of(walker).get("kind", "")) == "tunnel"


## Teilen zwei Figuren denselben Raum: gleiches Haus und gleiche Ebene – oder TUNNEL-PARTNER: Die Ebenen beider sind durch einen
## Tunnel verbunden (A.B1 <-> C.B1 über T001, auch Hälfte zu Hälfte, Hälfte zu Gegenkeller). Wer in einer Tunnelhälfte steht,
## gehört zu Haus und Ebene ihres Besitzers, deshalb deckt das jeden Fall ab. Ob man sich wirklich SIEHT, entscheidet danach der
## Sichtstrahl (Wände, Biegungen) – hier geht es nur darum, dass Erde und Kellerdecke nicht pauschal alles verbergen.
## Zwei Figuren draußen teilen hier KEINEN Raum (die Frage ist nur drinnen sinnvoll).
func shares_space(a, b) -> bool:
	if a == null or b == null:
		return false
	var entry_a: Entry = _agent_buildings.get(a)
	var entry_b: Entry = _agent_buildings.get(b)
	if entry_a == null or entry_b == null:
		return false
	var level_a := int(_agent_floors.get(a, Levels.OUTSIDE))
	var level_b := int(_agent_floors.get(b, Levels.OUTSIDE))
	if entry_a == entry_b and level_a == level_b:
		return true
	return _tunnel_linked(entry_a, level_a, entry_b, level_b)


## Verbindet ein Tunnel die Ebene level_a von a mit der Ebene level_b von b?
static func _tunnel_linked(a: Entry, level_a: int, b: Entry, level_b: int) -> bool:
	for annex: Dictionary in a.annexes:
		if String(annex["kind"]) == "tunnel" and int(annex["level"]) == level_a and annex.get("peer") == b \
				and int(annex["peer_level"]) == level_b:
			return true
	return false


## Gezeigte Untergrund-Räume für die Schnittvolumen (underground_view), je Raum:
##   {"key", "kind": "basement" | "tunnel", "entry", "level", "center": Vector3, "half": Vector3, "yaw", "floor_y", "top_y",
##    "focus": 0 (Raum des ersten Ausgewählten) | 1 (damit verbunden) | 2, "focus_point": Vector3, "accent": Color}
## GEZEIGT heißt: Das Haus ist aufgeschnitten (occupied) und zeigt gerade eine Kellerebene – die Ebene ist dann gebaut
## (_show_floor baut synchron), ihre Geometrie steht also schon, wenn der Raum hier zum ersten Mal auftaucht.
## Das VOLUMEN eines Kellers: der Grundriss (halbe Maße x/z des Hauses, gedreht um den Gierwinkel des Körpers) mal
## [Fußboden - UNDERGROUND_CUT_BELOW, Grundhöhe über dem Haus] – Weltkoordinaten; Ränder und Polster legt underground_view
## selbst drauf. focus_point: der erste Ausgewählte, sonst der erste Agent darin, sonst die Mitte auf Fußbodenhöhe.
## Sortiert nach focus (der Raum des Ausgewählten zuerst), dann nach key – underground_view nimmt die ersten vier.
## TUNNEL (Etappe 2): je gezeigter Tunnelhälfte ein Raum kind "tunnel" (Schlüssel "tunnel:<Durchgang>:<Haus>:<Index>", dazu
## "passage" und "annex"): Mitte, halbe Maße und Gierwinkel des SICHTBAREN Stücks (ganz bis TUNNEL_WINDOW, sonst ein mitwanderndes
## Fenster um den Fokuspunkt), Fußboden des Annexes, top_y = Bodenhöhe darüber (die höhere der beiden Hausunterkanten, mit
## Gelände auch das Gelände über der Mitte). Gezeigt ist eine Hälfte, wenn ihr Haus die Tunnelebene zeigt – wer im Tunnel
## steht, hält beide Häuser offen (Gegenende im Takt), also stehen dann beide Hälften und beide Keller da.
## FOKUS: 0 = der Raum, in dem der erste Ausgewählte steht (Keller ODER Tunnelhälfte), 1 = damit verbunden (der Keller zur
## Hälfte, die Hälften seiner Ebene, über einen Tunnel verbundene Keller und deren Hälften), 2 = alles andere.
func underground_spaces() -> Array[Dictionary]:
	var spaces: Array[Dictionary] = []
	var lead: Node3D = _lead_selected()
	var lead_entry: Entry = _agent_buildings.get(lead) if lead != null else null
	var lead_level := int(_agent_floors.get(lead, Levels.OUTSIDE)) if lead != null else Levels.OUTSIDE
	var lead_annex := annex_of(lead)
	for entry: Entry in _occupied.keys():
		if not entry.occupied or not Levels.is_basement(entry.shown_floor) or not entry.floors.has(entry.shown_floor) \
				or not is_instance_valid(entry.body):
			continue
		var level := entry.shown_floor
		var floor_y := _floor_world_y(entry, level)
		var top_y := _ground_world_y(entry)
		var low := floor_y - UNDERGROUND_CUT_BELOW
		var at := entry.body.global_position
		var focus := 2
		var focus_point := Vector3(at.x, floor_y, at.z)
		if lead_entry == entry and lead_level == level:
			focus = 0 if lead_annex.is_empty() else 1   # in einer Hälfte dieses Kellers: die Hälfte ist sein Raum
			focus_point = lead.global_position
		else:
			if lead_entry != null and _tunnel_linked(lead_entry, lead_level, entry, level):
				focus = 1
			for agent in _agents:
				if is_instance_valid(agent) and _agent_buildings.get(agent) == entry \
						and int(_agent_floors.get(agent, Levels.OUTSIDE)) == level:
					focus_point = (agent as Node3D).global_position
					break
		for i in entry.annexes.size():
			var annex: Dictionary = entry.annexes[i]
			if String(annex["kind"]) == "tunnel" and int(annex["level"]) == level:
				var space := _tunnel_space(entry, annex, i, lead, lead_entry, lead_level, lead_annex)
				if not space.is_empty():   # Abschnitt eines langen Tunnels ganz außerhalb des Fensters
					spaces.append(space)
		spaces.append({
			"key": "basement:%d:%d" % [entry.body.get_instance_id(), level],
			"kind": "basement",
			"entry": entry,
			"level": level,
			"center": Vector3(at.x, (low + top_y) / 2.0, at.z),
			"half": Vector3(entry.size.x / 2.0, (top_y - low) / 2.0, entry.size.z / 2.0),
			"yaw": entry.body.global_rotation.y,
			"floor_y": floor_y,
			"top_y": top_y,
			"focus": focus,
			"focus_point": focus_point,
			"accent": _accent_of(entry),   # Glaskante in derselben Farbe wie die Kanten des Liners
		})
	spaces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["focus"]) != int(b["focus"]):
			return int(a["focus"]) < int(b["focus"])
		return String(a["key"]) < String(b["key"]))
	return spaces


## Raum einer gezeigten Tunnelhälfte (siehe underground_spaces). index = Lage in entry.annexes (Teil des Schlüssels: ein Tunnel
## mit Knick hat je Schenkel eine Hälfte). {} = dieser Abschnitt liegt ganz außerhalb des Fensters (siehe unten).
## LANGE TUNNEL (Etappe 3, bis ~120 m, je Wegabschnitt ein Annex): Der FOKUSPUNKT gilt für den ganzen Durchgang – der Ausgewählte,
## wenn er irgendwo darauf steht (auch auf der Gegenhälfte), sonst die erste Figur darauf, sonst der Tunnelmund dieses Hauses
## (_passage_mouth). Das FENSTER folgt ihm: Im Abschnitt, auf dem er steht, ein Stück der Länge TUNNEL_WINDOW (wie bisher); ein
## anderer Abschnitt, dessen nächste Stelle (Knick, Teilung) näher als TUNNEL_WINDOW / 2 liegt, zeigt, was bis TUNNEL_WINDOW vom
## Fokus reicht – Abstand in Luftlinie zur Mittellinie, an einem Knick ist das der Weg. Fernere Abschnitte fehlen ganz: Höchstens
## UNDERGROUND_MAX_CUTS Volumen, und ein 120-m-Graben quer durch die Stadt soll ohnehin nicht offen stehen.
func _tunnel_space(entry: Entry, annex: Dictionary, index: int, lead: Node3D, lead_entry: Entry, lead_level: int,
		lead_annex: Dictionary) -> Dictionary:
	var level := int(annex["level"])
	var floor_y := float(annex["floor_y"])
	var peer: Variant = annex.get("peer")
	var passage := String(annex["passage"])
	var focus := 2
	var focus_point := Vector3.INF
	if not lead_annex.is_empty() and is_same(lead_annex, annex):
		focus = 0
	elif lead_entry != null and ((lead_entry == entry and lead_level == level)
			or _tunnel_linked(lead_entry, lead_level, entry, level)):
		focus = 1
	if not lead_annex.is_empty() and String(lead_annex.get("passage", "")) == passage:
		focus_point = lead.global_position   # der Ausgewählte geht auf diesem Durchgang (auch Gegenhälfte): Fenster zu ihm hin
	if not focus_point.is_finite():
		for agent in _agents:
			var on: Variant = _agent_annex.get(agent) if is_instance_valid(agent) else null
			if on is Dictionary and String((on as Dictionary).get("passage", "")) == passage:
				focus_point = (agent as Node3D).global_position
				break
	if not focus_point.is_finite():
		focus_point = _passage_mouth(entry, annex)   # sonst der Tunnelmund an der Fassade
	# Sichtbares Stück dieses Abschnitts (Achsen des Annexes, -len Fassaden-/Knickende, +len Teilungs-/Knickende)
	var length := float(annex["_len"])
	var local := _annex_local(annex, focus_point)
	var along := clampf(local.x, -length, length)
	var off := Vector2(local.x - along, local.y).length()   # Abstand des Fokus von diesem Abschnitt (0 = darauf)
	var lo := -length
	var hi := length
	if off > float(annex["_wid"]) + 0.5:
		# Fokus auf einem anderen Abschnitt: ab TUNNEL_WINDOW / 2 Abstand fehlt dieser ganz, sonst zeigt er, was innerhalb
		# TUNNEL_WINDOW vom Fokus liegt. Kurze Durchgänge (jeder der Etappe 2, unter 30 m) stehen damit weiter ganz offen.
		if off >= TUNNEL_WINDOW / 2.0:
			return {}
		var remain := TUNNEL_WINDOW - off
		lo = maxf(along - remain, -length)
		hi = minf(along + remain, length)
	elif length * 2.0 > TUNNEL_WINDOW:
		lo = clampf(along - TUNNEL_WINDOW / 2.0, -length, length - TUNNEL_WINDOW)
		hi = lo + TUNNEL_WINDOW
	var mid := _annex_point(annex, (lo + hi) / 2.0, 0.0)
	# Bodenhöhe darüber: die höhere Hausunterkante der beiden Enden, mit Gelände auch das Gelände über der Mitte
	var top_y := _ground_world_y(entry)
	if peer is Entry and is_instance_valid((peer as Entry).body):
		top_y = maxf(top_y, _ground_world_y(peer as Entry))
	if Terrain.active:
		top_y = maxf(top_y, Terrain.height_at(mid.x, mid.z))
	var low := floor_y - UNDERGROUND_CUT_BELOW
	var half_long := (hi - lo) / 2.0
	var wid := float(annex["_wid"])
	var half := Vector3(half_long, (top_y - low) / 2.0, wid) if int(annex["_axis"]) == 0 \
		else Vector3(wid, (top_y - low) / 2.0, half_long)
	return {
		"key": "tunnel:%s:%d:%d" % [String(annex["passage"]), entry.body.get_instance_id(), index],
		"kind": "tunnel",
		"entry": entry,
		"level": level,
		"passage": String(annex["passage"]),
		"annex": annex,
		"center": Vector3(mid.x, (low + top_y) / 2.0, mid.z),
		"half": half,
		"yaw": float(annex["yaw"]),
		"floor_y": floor_y,
		"top_y": top_y,
		"focus": focus,
		"focus_point": focus_point,
		"accent": _accent_of(entry),
	}


## Der erste AUSGEWÄHLTE Agent (Reihenfolge des Trupps) – ihm folgen Kamera, gezeigte Etage und der Fokus des Schnitts.
func _lead_selected() -> Node3D:
	for agent in _agents:
		if is_instance_valid(agent) and bool(agent.get("selected")):
			return agent as Node3D
	return null


## Tunnelmund dieses Hauses für den Durchgang des Annexes: das Fassadenende des ERSTEN Abschnitts (_facade_end) auf derselben
## Ebene (Weltpunkt, y = Fußboden) – bei einem langen Tunnel mit Knicken nicht das hintere Ende irgendeines Abschnitts. Ohne
## solchen Abschnitt das hintere Ende des Annexes selbst.
static func _passage_mouth(entry: Entry, annex: Dictionary) -> Vector3:
	var passage := String(annex["passage"])
	var level := int(annex["level"])
	for other: Dictionary in entry.annexes:
		if String(other["passage"]) == passage and int(other["level"]) == level and bool(other.get("_facade_end", true)):
			return _annex_point(other, -float(other["_len"]), 0.0)
	return _annex_point(annex, -float(annex["_len"]), 0.0)


## underground_changed feuern, wenn sich die Menge der gezeigten Untergrund-Räume (Schlüssel und Fokus) seit dem letzten
## 0,1-s-Takt geändert hat. Ohne gezeigten Keller kostet das eine Schleife über die offenen Häuser (meist eins).
## Die Mitte (auf 1 m gerundet) zählt mit: Das Fenster einer langen Tunnelhälfte wandert mit der Figur (TUNNEL_WINDOW) – bei
## Kellern und kurzen Hälften steht sie still, dort ändert das nichts.
func _check_underground() -> void:
	var signature := ""
	for space: Dictionary in underground_spaces():
		var at: Vector3 = space["center"]
		signature += "%s/%d/%d/%d;" % [space["key"], int(space["focus"]), roundi(at.x), roundi(at.z)]
	if signature != _underground_signature:
		_underground_signature = signature
		underground_changed.emit()


## Ebene vorab bauen lassen (Gegenende eines Durchgangs): Warteschlange, höchstens 1 Bau je 0,1-s-Takt (_run_prefetch). Gebaut
## wird unsichtbar wie bei ride() – Modell, Navigation, Kollision, floor_built (dort setzt passages.gd den Link). Nichts zu tun,
## wenn die Ebene schon steht oder schon wartet; eine Ebene, die es im Haus nicht gibt, wird nicht angenommen.
func prefetch_floor(entry: Entry, level: int) -> void:
	if entry == null or not is_instance_valid(entry.body) or entry.floors.has(level) or not _has_level(entry, level):
		return
	for item: Array in _prefetch:
		if item[0] == entry and int(item[1]) == level:
			return
	_prefetch.append([entry, level])


## Gibt es diese Ebene im Haus? Etagen 0 .. floor_count-1, das Dach (nur mit Dachzugang) und die vorhandenen Keller.
static func _has_level(entry: Entry, level: int) -> bool:
	if Levels.is_basement(level):
		return Levels.depth(level) <= entry.basement_count
	if entry.rooftop and level == entry.floor_count:
		return true
	return level >= 0 and level < entry.floor_count


## Eine wartende Ebene bauen (aus dem 0,1-s-Takt) – höchstens eine je Aufruf; schon gebaute oder abgerissene überspringt sie.
func _run_prefetch() -> void:
	while not _prefetch.is_empty():
		var item: Array = _prefetch.pop_front()
		var entry: Entry = item[0]
		var level: int = item[1]
		if is_instance_valid(entry.body) and not entry.floors.has(level):
			_ensure_floor(entry, level)
			return


## Weg einer Figur von ihrer jetzigen Stelle neu rechnen lassen (Besitzerwechsel am Teilungspunkt): dasselbe Ziel neu setzen –
## NavigationAgent3D sucht dann einen neuen Weg, auch bei gleichem Wert. NUR, WENN DER WEG ABGESCHNITTEN IST: Sein Endpunkt liegt
## weiter als PASSAGE_REPATH_MIN vor dem Ziel (kein Link – der Rückfall, ANNEX_NAV_OVERLAP). Führt er schon über den Link
## weiter, bleibt er: In der Überlappung der Hälften ist nicht bestimmt, auf welcher Hälfte der neue Weg anfinge, und begänne er
## auf der alten, kehrte die Figur zum Link-Anfang hinter sich um. Ebenso nichts für Figuren am Ziel, ohne Ziel oder geparkt
## (walker vergleicht mit _park_target, das sich nicht ändert).
func _repath(walker) -> void:
	var nav_agent: NavigationAgent3D = walker.get("nav_agent")
	if nav_agent == null or walker.get("_has_goal") == false:
		return
	var goal := nav_agent.target_position
	var at: Vector3 = walker.global_position
	if Vector2(goal.x - at.x, goal.z - at.z).length() <= PASSAGE_REPATH_MIN:
		return
	var end := nav_agent.get_final_position()
	if Vector2(goal.x - end.x, goal.z - end.z).length() <= PASSAGE_REPATH_MIN:
		return
	# Endet der Weg schon IM NEUEN HAUS (über den Link hinüber), ist er nicht abgeschnitten – nur das Ziel liegt neben dem Netz
	# (Klick auf Möbel, Wand, Aufzugskabine). Gemessen in der Rasterstadt (Integrator Etappe 2): Ohne diese Prüfung rechnete
	# jeder Besitzerwechsel neu, der neue Weg begann in der Überlappung auf der ALTEN Hälfte, die Figur kehrte zum Link-Anfang
	# um, wechselte zurück, rechnete wieder … – 3 bis 5 door_passed-Paare und Sekunden Stillstand an der Teilung.
	var holder: Entry = _agent_buildings.get(walker)
	if holder != null and is_instance_valid(holder.body) and _beyond_split(holder, end):
		return
	nav_agent.target_position = goal


## Liegt p klar AUF DER SEITE dieses Hauses – im Grundriss (Ebene erkannt, kein Annex) oder auf einer seiner Hälften mehr als
## PASSAGE_REPATH_MIN vor der Teilung? Der Rand der Gegenhälfte, an dem ein abgeschnittener Rückfall-Weg endet, reicht nur
## ANNEX_NAV_OVERLAP über die Teilung und zählt damit NICHT.
static func _beyond_split(entry: Entry, p: Vector3) -> bool:
	var annex := _annex_at(entry, p)
	if annex.is_empty():
		return _level_at(entry, p) >= 0
	if not bool(annex.get("_split_end", true)):
		return true   # ein Abschnitt vor einem Knick eines langen Durchgangs: ganz auf der Seite dieses Hauses
	return _annex_local(annex, p).x < float(annex["_len"]) - PASSAGE_REPATH_MIN


## LINK-PUNKT einer Hälfte für passages.gd (Link zwischen den Hälften auf floor_map, beidseitig, NAV_LAYER_INTERIOR): auf der
## Mittellinie, LINK_CLEAR vor der Überlappung der Hälften (ANNEX_NAV_OVERLAP) – so hängt jeder Endpunkt eindeutig an seiner
## eigenen Hälfte. Ist die Hälfte dafür zu kurz (Gasse unter 3 m), wandert der Punkt durch die Öffnung bis höchstens 0,6 m ins
## Haus (dort liegt noch der Navigationsstreifen der Öffnung). Weltpunkt, y = Fußboden der Hälfte + NAV_Y.
## Ein Link GENAU auf der Mittellinie hat einen zweiten Nutzen: Der Weg führt auf ihn zu, die Figur geht mittig durch die Tür.
func link_point(annex: Dictionary) -> Vector3:
	if not annex.has("_len"):
		return Vector3.INF   # nie über add_annex angemeldet
	var length := float(annex["_len"])
	var along := maxf(length - ANNEX_NAV_OVERLAP - LINK_CLEAR, -length - 0.6)
	var p := _annex_point(annex, along, 0.0)
	return Vector3(p.x, p.y + NAV_Y, p.z)


## Ein Haus stürzt ein (remove_building): Die Gegenhälften seiner Durchgänge verlieren ihren Partner (peer = null – kein
## Mitöffnen, kein Vorab-Bau, keine Tunnel-Verbindung mehr), seine eigenen Annexe ebenso (kein RefCounted-Kreis bleibt stehen).
## Die überlebende Tunnelhälfte bleibt Teil ihres Hauses (bis zur Schuttwand, passages.gd); eine Brücke stürzt seit 2026-10-20
## ganz mit (passages._destroy_bridge – kein Stummel mehr, die Brückentür des stehenden Hauses geht zu). Wartende Vorab-Bauten
## dieses Hauses fallen weg.
func _forget_passages(entry: Entry) -> void:
	for annex: Dictionary in entry.annexes:
		var peer: Variant = annex.get("peer")
		if peer is Entry:
			for other: Dictionary in (peer as Entry).annexes:
				if other.get("peer") == entry:
					other["peer"] = null
		annex["peer"] = null
	for i in range(_prefetch.size() - 1, -1, -1):
		if _prefetch[i][0] == entry:
			_prefetch.remove_at(i)


## Durchgänge einer SCHON GEBAUTEN Ebene nachtragen (add_annex/add_opening nach dem Bau): Navigation aus den gemerkten Rechtecken
## (Floor.nav_rects) samt Durchgängen neu backen, Kollision neu (Lücken), Portal-Kappen des Kellers. Das Modell bleibt, wie es
## ist – Vorplatz, Portalrahmen und Liner-Lücke gibt es nur, wenn der Durchgang VOR dem Bau eingetragen war.
func _refresh_passages(entry: Entry, level: int) -> void:
	var storey: Floor = entry.floors.get(level)
	if storey == null:
		return
	if is_instance_valid(storey.region) and not storey.nav_rects.is_empty():
		var rects: Array = storey.nav_rects.duplicate()
		rects.append_array(_passage_nav(entry, level))
		var lanes: Array[Rect2] = []
		if level == 0:
			lanes = _door_lanes(entry)
		lanes.append_array(_opening_lanes(entry, level))
		lanes.append_array(_passage_way_lanes(entry, level, storey))
		var blockers := _floor_blockers(entry, storey, lanes)
		blockers.append_array(_pillar_blockers(entry, level))
		var nav_mesh := _bake_floor_navigation(rects, blockers)
		if nav_mesh.get_polygon_count() > 0:
			storey.region.navigation_mesh = nav_mesh
	if level > 0:
		_rebuild_collision(entry)
	if Levels.is_basement(level):
		_sync_portal_caps(entry, level)


## PORTAL-KAPPEN des Kellerliners (underground_kit: "PortalCap_<i>", Meta "portal" {normal, offset, width}): Eine Kappe
## verschließt die Lücke in der Grube, solange dahinter nichts ist (ein Kiosk-Ausgang bleibt immer zu). Liegt hinter einer
## begehbaren Öffnung eine Tunnelhälfte dieser Ebene, geht sie auf – die Hälfte wird mit dem Keller gezeigt und aufgeschnitten
## (underground_spaces), man sieht also in den Tunnel statt auf eine Wand.
func _sync_portal_caps(entry: Entry, level: int) -> void:
	var storey: Floor = entry.floors.get(level)
	if storey == null or not is_instance_valid(storey.node):
		return
	var liner := storey.node.get_node_or_null("BasementLiner")
	if liner == null:
		return
	var openings: Array = entry.openings.get(level, [])
	for child in liner.get_children():
		if not String(child.name).begins_with("PortalCap_") or not child.has_meta("portal") or not child is Node3D:
			continue
		var portal: Variant = child.get_meta("portal")
		if not portal is Dictionary:
			continue
		var n: Vector3 = (portal as Dictionary).get("normal", Vector3.ZERO)
		var at := float((portal as Dictionary).get("offset", 0.0))
		# die Öffnung zu dieser Kappe: gleiche Wand, nächstgelegene Lage (der Liner klemmt die Lage ein wenig)
		var behind: Dictionary = {}
		var best := INF
		for opening: Dictionary in openings:
			if opening["normal"] != n:
				continue
			var gap := absf(float(opening["offset"]) - at)
			if gap < best and gap <= float(opening["width"]) / 2.0 + 0.5:
				best = gap
				behind = opening
		var open := false
		if not behind.is_empty() and bool(behind["passable"]):
			for annex: Dictionary in entry.annexes:
				if String(annex["kind"]) == "tunnel" and int(annex["level"]) == level \
						and String(annex["passage"]) == String(behind["passage"]):
					open = true
					break
		(child as Node3D).visible = not open


## ==============================================================================
##  KIOSK-TRANSIT (Etappe 3, final.md E5): Straße <-> Keller bzw. Tunnelende
## ==============================================================================
## Ein Straßeneingang ist ein überdachter Treppenkiosk. Der Ablauf gehört passages.gd (Klick, hinlaufen, Begleiter, Zeitlimit,
## Banner); hier liegen nur die drei Bausteine, nach dem Vorbild der Aufzugsfahrt (ride / _finish_ride):
##   hide_walker(w)                          – an der Kiosktür verschwinden (wie beim Einsteigen in die Kabine), Transit beginnt,
##   enter_level(w, entry, level, spot)      – nach Config.ENTRANCE_TIME unten an der Tür wieder einsetzen,
##   leave_to(w, spot)                       – bzw. oben an der Straßentür.
## WARUM KEIN ECHTER TREPPENSCHACHT: Löcher in Ground, Platten und Gelände bräuchte die stadtweite Kollision, und eine Rampe
## zwischen Stadt- und Etagenkarte stand in Entwurf A nachweislich still (Zielradius 0,4 m vor dem Klassifizierungsrand). Das
## Verschwinden hinter einer Tür liest sich wie beim Lift und nicht wie ein Fehler. Die WELT-Navigationskarte bleibt unberührt:
## Die Straßenseite des Kiosks ist gewöhnlicher Gehweg, unten läuft alles auf floor_map.
## SEIT ETAPPE 3b (Nutzer: „treppe benutzen animation, nicht beamen“) geht die Figur stattdessen SICHTBAR die Stufen – ohne
## Navigation, als geskripteter Gang (begin_walk_transit, unten). Das Grundproblem oben bleibt damit umgangen: kein Netz auf der
## Treppe, kein Loch in der Weltkollision. hide_walker bleibt als Rückfall (z. B. ohne Treppenweg) und für Tests.

## Figur unsichtbar und still stellen wie beim Einsteigen in den Aufzug – öffentlich für den Transit durch einen Kiosk. Ab jetzt
## gilt sie als IM TRANSIT (in_transit): Der 0,1-s-Takt ordnet sie nicht nach ihrer Lage ein, sie behält Haus, Ebene und Annex von
## davor. enter_level/leave_to beenden den Transit; bleibt er hängen, setzt der Takt sie nach TRANSIT_TIMEOUT dort wieder ein, wo
## sie verschwand (_age_transits).
func hide_walker(walker) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	_hide_walker(walker)
	_walk_transits.erase(walker)   # aus einem Treppengang heraus versteckt (Rückfall): ab jetzt gilt der versteckte Transit
	_transits[walker] = 0.0


## Ist die Figur gerade im Kiosk-Transit – versteckt hinter einer Kiosktür (hide_walker) ODER sichtbar auf der Kiosktreppe
## (begin_walk_transit)? In beiden Fällen ordnet der Takt sie nicht nach ihrer Lage ein. Nur den sichtbaren: in_walk_transit.
func in_transit(walker) -> bool:
	return walker != null and (_transits.has(walker) or _walk_transits.has(walker))


## ==============================================================================
##  SICHTBARER TREPPENGANG (Etappe 3b, Nutzer: „treppe benutzen animation, nicht beamen“)
## ==============================================================================
## Statt hinter der Kiosktür zu verschwinden, geht die Figur die echten Stufen hinunter bzw. hinauf (passages.gd führt sie über
## walker.follow_script_path, Kiosk-Treppe aus UndergroundKit.kiosk "stair"). Der Kern liefert dafür nur den TRANSIT OHNE
## VERSTECKEN – dieselbe Buchungsregel wie hide_walker, aber die Figur bleibt sichtbar, steht wirklich dort und wird nie an eine
## Tür zurückgesetzt. Ablauf (passages.gd):
##   prepare_level(entry, level)                  – Ziel unten bauen, BEVOR der Weg berechnet wird: opening_world()/passage_end()
##                                                  liefern "inside" dann schon auf das Netz gerastet = Endpunkt der Treppe,
##   begin_walk_transit(w, entry, level)          – beim Losgehen (je Figur, auch Begleiter); entry/level unten hält den Keller
##                                                  schon offen (aufgeschnitten, gezeigt), hinauf ohne Ziel,
##   ... walker.follow_script_path(...) ... script_path_done ...
##   enter_level(w, entry, level, spot) / leave_to(w, spot) – beendet den Gang und bucht um (Tür-/Etagensignale wie bisher);
##                                                  spot = letzter Punkt der Treppe, dann gibt es keinen Sprung,
##   end_walk_transit(w)                          – nur bei ABBRUCH (Tod, Umwerfen): Ab dann ordnet der Takt sie wieder nach ihrer
##                                                  Lage ein (die Figur steht, wo walker sie losgelassen hat).

## Ebene vorab SYNCHRON bauen (Modell, Netz, Kollision; unsichtbar wie bei ride) – false, wenn es sie nicht gibt oder das Haus
## weg ist. Öffentliche Ebenen (-1/-2) werden umgerechnet. Kostet einen Etagenbau im Bild des Klicks (wie der Lift beim Einsteigen).
func prepare_level(entry: Entry, level: int) -> bool:
	if level < 0:
		level = Levels.from_public(level)
	if entry == null or not is_instance_valid(entry.body) or not _has_level(entry, level):
		return false
	_ensure_floor(entry, level)
	return true


## Sichtbaren Treppengang beginnen: Ab jetzt ordnet der 0,1-s-Takt die Figur nicht nach ihrer Lage ein (sie behält Haus, Ebene
## und Annex – wer aus dem Keller hinaufgeht, hält ihn offen, bis er oben steht), die Etagen-Sichtbarkeit lässt sie sichtbar,
## und es gibt kein Zurücksetzen nach Zeit, solange sie sich bewegt (WALK_TRANSIT_STALL). Ihre Karte wird nicht umgestellt
## (_sync_walker_map läuft für sie nicht) – walker.follow_script_path hält Navigation und Physik ohnehin an.
## target/level: das Ziel UNTEN (hinunter; level intern oder öffentlich) – wird jetzt gebaut und vom Takt offen gehalten. Hinauf
## bzw. ohne Ziel: null. Ein laufender versteckter Transit derselben Figur ist damit vorbei.
func begin_walk_transit(walker, target: Entry = null, level := -1) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	if level < -1:
		level = Levels.from_public(level)
	elif level == -1 and target != null:
		level = Levels.basement(1)   # -1 ist hier die öffentliche B1 (draußen hat kein Ziel)
	var goal: Entry = null
	if target != null and prepare_level(target, level):
		goal = target
	_transits.erase(walker)
	_exits.erase(walker)
	_walk_transits[walker] = {"age": 0.0, "at": (walker as Node3D).global_position, "entry": goal, "level": level}
	if _floor_hidden.has(walker):
		_floor_hidden.erase(walker)
		walker.visible = true


## Sichtbaren Treppengang ohne Umbuchung beenden (Abbruch: Tod, Umwerfen, Ziel weg). Der Takt ordnet die Figur ab dem nächsten
## Mal wieder nach ihrer Lage ein. Nach einem enter_level/leave_to nicht nötig (beide beenden den Gang selbst).
func end_walk_transit(walker) -> void:
	if walker == null:
		return
	_walk_transits.erase(walker)


## TOT AUF DER KIOSKTREPPE HINAUF (passages.gd, walker SCRIPT_PATH_DIED, Integration 2026-10-20): Die Leiche liegt unter dem Gehweg
## auf den Stufen, außerhalb jedes Grundrisses – gebucht war sie noch im Keller, aus dem sie kam. Tote bucht der Takt nie um (TOTE
## bleiben, wo sie sind), also bliebe sie dem Keller zugeordnet und mit ihm versteckt, auch wenn der Schacht für die Nächste offen
## steht. Darum still abmelden: kein Versetzen, kein door_passed, sichtbar wie jede Leiche draußen.
func release_corpse(walker) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	_transits.erase(walker)
	_walk_transits.erase(walker)
	_agent_buildings.erase(walker)
	_agent_floors.erase(walker)
	_agent_annex.erase(walker)
	_exits.erase(walker)
	if _floor_hidden.has(walker):
		_floor_hidden.erase(walker)
		(walker as Node3D).visible = true


## Geht die Figur gerade sichtbar eine Kiosktreppe (begin_walk_transit .. enter_level/leave_to/end_walk_transit)?
func in_walk_transit(walker) -> bool:
	return walker != null and _walk_transits.has(walker)


## Treppengänge altern lassen (aus dem 0,1-s-Takt): Wer sich bewegt, setzt die Uhr zurück; wer WALK_TRANSIT_STALL lang auf der
## Stelle steht (Aufrufer hängt, Figur freigegeben), verliert den Gang – OHNE Versetzen, er steht ja sichtbar da.
func _age_walk_transits(elapsed: float) -> void:
	for walker in _walk_transits.keys():
		if not is_instance_valid(walker):
			_walk_transits.erase(walker)
			continue
		var going: Dictionary = _walk_transits[walker]
		var at: Vector3 = (walker as Node3D).global_position
		if at.distance_to(going["at"]) > WALK_TRANSIT_MOVE:
			going["at"] = at
			going["age"] = 0.0
			continue
		going["age"] = float(going["age"]) + elapsed
		if float(going["age"]) >= WALK_TRANSIT_STALL:
			push_warning("building_interiors: Treppengang von %s stand %.1f s still – beendet" % [str(walker.name),
				float(going["age"])])
			_walk_transits.erase(walker)


## TRANSIT HINEIN: die (mit hide_walker versteckte) Figur auf der Ebene level des Hauses entry an spot absetzen – wie die Ankunft
## einer Aufzugsfahrt (_finish_ride): Ebene samt Navigation und Kollision bauen (synchron, falls noch nicht da), Figur sichtbar
## auf die Etagenkarte setzen (Ausweich-Layer der Ebene), Haus/Ebene/Annex buchen, Ebene zeigen und aufschneiden, dann
##   door_passed(walker, true)  – nur mit door_event und wenn sie vorher nicht schon in DIESEM Haus stand: Türgeräusch (main),
##                                Einbruchsmeldung (bystanders, gesehen am Kiosk-Ausgang über portal_spot), Kamera,
##   floor_changed(walker, entry, level) – immer: Kamera-Pivot taucht ab (main), floor_life bevölkert die Ebene.
## level INTERN (B1 = 28; eine öffentliche -1/-2 wird umgerechnet). spot: Weltpunkt unten – opening_world(...)["inside"] eines
## Kiosk-Ausgangs bzw. eines Tunnelendes; er wird auf das Netz der Ebene gerastet (nur wenn das Netz dort wirklich zu DIESEM Haus
## und dieser Ebene gehört), y = Fußboden (auf einem Tunnel-Annex dessen Fußboden).
## false = Ziel nicht (mehr) da (Haus eingestürzt, Ebene gibt es nicht): Die Figur kommt dann dort wieder heraus, wo sie
## verschwand (Kiosktür oben, Transit beendet) – nie bleibt eine unsichtbare Figur zurück; passages.gd meldet ENTRANCE BLOCKED.
## Nicht beobachtete Figuren (kein Agent, kein Gefolge) werden nur abgesetzt, ohne Buchung und Aufschneiden – wie im Aufzug.
## SICHTBARER TREPPENGANG (begin_walk_transit): beendet ihn. spot = letzter Punkt der Treppe; nach prepare_level ist das schon der
## gerastete Punkt, die Figur springt also nicht. Bei false (Ziel weg) bleibt sie stehen, wo sie ist, sichtbar und IM GANG –
## passages.gd führt sie wieder hinauf (leave_to) oder bricht ab (end_walk_transit). Aufrufen erst nach walker.script_path_done:
## _restore_walker setzt Kollision, Ausweichen und ein Halteziel wie nach jeder Ankunft.
func enter_level(walker, entry: Entry, level: int, spot: Vector3, door_event := true) -> bool:
	if walker == null or not is_instance_valid(walker):
		_transits.erase(walker)
		_walk_transits.erase(walker)
		return false
	if level < 0:
		level = Levels.from_public(level)
	if entry == null or not entries.has(entry) or not is_instance_valid(entry.body) or not _has_level(entry, level):
		if not _walk_transits.has(walker):
			_release_transit(walker)
		return false
	_transits.erase(walker)
	_walk_transits.erase(walker)
	_ensure_floor(entry, level)   # Modell, Navigation (Region auf floor_map) und Kollision der Ebene – vor dem Absetzen
	var at := _transit_spot(entry, level, spot)
	var watched := _is_watched(walker)
	var before: Entry = _agent_buildings.get(walker)
	_exits.erase(walker)
	if watched and before != null and before != entry:
		# stand noch in einem anderen Haus (Sonderfall): erst dort hinaus, wie an jeder Tür
		_agent_buildings.erase(walker)
		_agent_floors.erase(walker)
		_agent_annex.erase(walker)
		if door_event:
			door_passed.emit(walker, false)
	if watched:
		_agent_buildings[walker] = entry
		_agent_floors[walker] = level
		var annex := _annex_at(entry, at + Vector3(0.0, 0.1, 0.0))
		if not annex.is_empty() and int(annex["level"]) == level:
			_agent_annex[walker] = annex
		else:
			_agent_annex.erase(walker)
	_restore_walker(walker, at, level)
	_sync_walker_map(walker, level, entry)   # Erdgeschoss mit eigener Region: _ground_map entscheidet (Kiosk-Ziel sonst nie G)
	if watched and not walker.has_meta("mission_unit") and not walker.has_meta("peek") \
			and not (sides_fog and _vs_fog(walker)):   # Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: im Nebel nicht aufschneiden
		if not _occupied.has(entry):
			_occupied[entry] = {}
		_occupied[entry][level] = true
		_show_floor(entry, _level_to_show(entry, _occupied[entry]))
		if not entry.occupied:
			entry.occupied = true
			_set_cutaway(entry, true)
	if watched and door_event and before != entry:
		door_passed.emit(walker, true)
	floor_changed.emit(walker, entry, level)
	return true


## TRANSIT HINAUS: die (mit hide_walker versteckte) Figur draußen an spot absetzen (Straßentür des Kiosks, Weltpunkt auf der
## begehbaren Fläche) und im Haus abmelden – wie put_outside, nur an einem frei gewählten Punkt: Stadtkarte, Ausweich-Layer 1,
## sichtbar, mit Kollision. door_event = door_passed(walker, false), wenn sie vorher in einem Haus stand: Türgeräusch und Kamera
## (main holt den Pivot herauf), bystanders/floor_life wie an der Haustür. OHNE door_event kommt kein Signal – dann muss der Aufrufer
## die Kamera selbst nachziehen (Begleiter still, der Ausgewählte zuletzt mit door_event, so hat main den Endstand).
## Auf Gelände wird spot höchstens bis auf die Geländehöhe angehoben (eine zu tief gesetzte Figur stäke in der Platte fest).
## false = keine gültige Figur.
## Beendet ebenso einen sichtbaren Treppengang (spot = oberster Punkt der Treppe vor der Kiosktür).
func leave_to(walker, spot: Vector3, door_event := true) -> bool:
	if walker == null or not is_instance_valid(walker):
		_transits.erase(walker)
		_walk_transits.erase(walker)
		return false
	_transits.erase(walker)
	_walk_transits.erase(walker)
	var entry: Entry = _agent_buildings.get(walker)
	_agent_buildings.erase(walker)
	_agent_floors.erase(walker)
	_agent_annex.erase(walker)
	_exits.erase(walker)
	var at := spot
	if not at.is_finite():
		at = _outside_spot(entry, (walker as Node3D).global_position) if entry != null \
			else (walker as Node3D).global_position
	elif Terrain.active:
		at.y = maxf(at.y, Terrain.height_at(at.x, at.z))
	_restore_walker(walker, at, Levels.OUTSIDE)
	if entry != null and door_event:
		door_passed.emit(walker, false)
	return true


## Hängengebliebene Transits (aus dem 0,1-s-Takt, elapsed = Spielzeit seit dem letzten Takt): Nach TRANSIT_TIMEOUT kommt die
## Figur dort wieder heraus, wo sie verschwand.
func _age_transits(elapsed: float) -> void:
	for walker in _transits.keys():
		if not is_instance_valid(walker):
			_transits.erase(walker)
			continue
		if bool(walker.get("is_dead")):
			# VERSTECKT GESTORBEN (Kiosk zerstört, während sie hinter der Tür im Transit war – passages.gd tötet sie dort): Sie
			# liegt unter dem Schutt. Kein Wiedereinsetzen an der Tür – sonst stünde nach TRANSIT_TIMEOUT eine Leiche sichtbar davor.
			_transits.erase(walker)
			continue
		var age := float(_transits[walker]) + elapsed
		_transits[walker] = age
		if age >= TRANSIT_TIMEOUT:
			push_warning("building_interiors: Kiosk-Transit von %s hing %.1f s – an der Tür wieder eingesetzt" % [
				str(walker.name), age])
			_release_transit(walker)


## Transit abbrechen: die Figur an ihrer jetzigen Stelle (der Tür, an der sie verschwand) wieder sichtbar machen, auf der Karte
## ihrer gebuchten Ebene (draußen: Stadtkarte). Nur wenn sie noch von hide_walker versteckt ist (abgeschaltet und unsichtbar).
func _release_transit(walker) -> void:
	_transits.erase(walker)
	if not is_instance_valid(walker):
		return
	if walker.visible or walker.process_mode != Node.PROCESS_MODE_DISABLED:
		return
	var level := int(_agent_floors.get(walker, Levels.OUTSIDE))
	_restore_walker(walker, (walker as Node3D).global_position - Vector3(0.0, RIDE_EXIT_LIFT, 0.0), level)
	var entry: Entry = _agent_buildings.get(walker)
	if entry != null and level >= 0:
		_sync_walker_map(walker, level, entry)


## Absetzpunkt unten: spot auf Fußbodenhöhe der Ebene (auf einem Tunnel-Annex dessen Fußboden), auf das Netz von floor_map
## gerastet – aber nur, wenn der Netzpunkt nah ist und zu DIESEM Haus und DIESER Ebene gehört (floor_map hält die Ebenen aller
## Häuser; eine eben erst gebaute Region ist dort womöglich noch nicht synchron). Sonst bleibt es bei spot.
func _transit_spot(entry: Entry, level: int, spot: Vector3) -> Vector3:
	var y := _floor_world_y(entry, level)
	var annex := _annex_at(entry, Vector3(spot.x, y + 0.1, spot.z))
	if not annex.is_empty() and int(annex["level"]) == level:
		y = float(annex["floor_y"])
	var probe := Vector3(spot.x, y + NAV_Y, spot.z)
	var p := NavigationServer3D.map_get_closest_point(floor_map, probe)
	if p != Vector3.ZERO and absf(p.y - probe.y) < 0.6 and Vector2(p.x - probe.x, p.z - probe.z).length() < 1.2 \
			and _level_at(entry, Vector3(p.x, y + 0.1, p.z)) == level:
		return Vector3(p.x, y, p.z)
	return Vector3(spot.x, y, spot.z)


## LAGE EINER ÖFFNUNG für passages.gd (Kiosk-Ausgang unten, Tunnelmund, Brückentür): {} = keine Öffnung dieses Durchgangs auf der
## Ebene. Sonst (Weltkoordinaten, y = Fußboden):
##   "point"    Mitte der Öffnung auf der Außenfläche der Fassade (dort steht die leuchtende EXIT-Tür),
##   "normal"   Außenrichtung der Wand (Achse des Hauses, Welt),
##   "inside"   Stehpunkt davor IM Raum: OPENING_SPOT_IN hinter der Innenfläche der Wand, im Anlaufrechteck (Kiosk-Ausgang) bzw.
##              im Durchgangsstreifen – Ziel des Klicks auf die EXIT-Tür und Absetzpunkt von enter_level; auf das Netz gerastet,
##              wenn die Ebene schon steht,
##   "outside"  Punkt vor der Fassade (nur begehbare Öffnungen sinnvoll: Anfang der Annex-Hälfte),
##   "width", "offset" (entlang der Wand, Tangente normal × UP), "passable", "level", "kind": "opening".
## Das Tunnelende eines Platzkiosks ist keine Wandöffnung – dafür passage_end.
func opening_world(entry: Entry, level: int, passage_id: String) -> Dictionary:
	if entry == null or not is_instance_valid(entry.body):
		return {}
	if level < 0:
		level = Levels.from_public(level)
	for opening: Dictionary in entry.openings.get(level, []):
		if String(opening["passage"]) != passage_id:
			continue
		var n: Vector3 = opening["normal"]
		var mouth := _opening_mouth(entry, level, opening)
		var inside := mouth - n * (Config.WALL_THICKNESS + OPENING_SPOT_IN)
		if entry.floors.has(level):
			inside = _transit_spot(entry, level, inside)
		return {
			"kind": "opening",
			"point": mouth,
			"normal": n,
			"inside": inside,
			"outside": mouth + n * (NAV_INSET + 0.3),
			"width": float(opening["width"]),
			"offset": float(opening["offset"]),
			"passable": bool(opening["passable"]),
			"level": level,
		}
	return {}


## TUNNELENDE OHNE HAUS (Platzkiosk, final.md E5): Der ganze Tunnel ist Annex des EINEN Kellers (peer null, keine Teilung mit
## Besitzwechsel); sein Ende unter dem Platz ist eine SACKGASSE mit dem unteren Kioskausgang in der Stirnwand. Dasselbe Schema wie
## opening_world, "kind": "tunnel_end" – point = Mitte der Stirnwand auf Fußbodenhöhe (Ende des Abschnitts mit "_split_end"),
## normal = Wegrichtung hinaus (in die Stirnwand), inside = so weit davor, wie das Netz von der Stirnwand wegbleibt
## (_annex_nav_polys) plus 0,3 m, auf das Netz gerastet, wenn die Ebene steht; width = lichte Breite, passable = false.
## {} = das Haus hat keinen Tunnel dieser Kennung, der in einer Sackgasse endet (auch: ein Tunnel zwischen zwei Häusern).
## level = -1: jede Ebene (ein Durchgang liegt immer auf genau einer).
func passage_end(entry: Entry, passage_id: String, level := -1) -> Dictionary:
	if entry == null or not is_instance_valid(entry.body):
		return {}
	if level < -1:
		level = Levels.from_public(level)
	for annex: Dictionary in entry.annexes:
		# Eine EINSTURZSTELLE ("_caved_front", _cave_in) ist auch eine Sackgasse, aber ohne Kiosk-Ausgang – nicht melden
		if String(annex["passage"]) != passage_id or (level >= 0 and int(annex["level"]) != level) \
				or annex.get("peer") is Entry or not bool(annex.get("_split_end", true)) \
				or bool(annex.get("_caved_front", false)):
			continue
		var on_level := int(annex["level"])
		var length := float(annex["_len"])
		var wid := float(annex["_wid"])
		var margin := maxf(wid - _passage_corridor(wid), 0.0)
		var end := _annex_point(annex, length, 0.0)
		var before_end := _annex_point(annex, length - 1.0, 0.0)
		var way := Vector3(end.x - before_end.x, 0.0, end.z - before_end.z).normalized()
		var inside := _annex_point(annex, maxf(length - margin - 0.3, -length), 0.0)
		if entry.floors.has(on_level):
			inside = _transit_spot(entry, on_level, inside)
		return {
			"kind": "tunnel_end",
			"point": end,
			"normal": way,
			"inside": inside,
			"outside": end,
			"width": wid * 2.0,
			"offset": 0.0,
			"passable": false,
			"level": on_level,
		}
	return {}


## EINGANG EINES DURCHGANGS, durch den die Figur gerade gekommen ist – für bystanders (Einbruch, Zentralenalarm) statt des Punkts
## vor der Haustür: Wer über Brücke oder Tunnel in ein fremdes Haus geht, bekommt door_passed(true) am Teilungspunkt, und
## gesehen werden kann er nur am Mund dieser Öffnung, nicht an der Haustür auf der Straße.
##   - auf einer Annex-Hälfte: der Mund dieser Hälfte an der Fassade ihres Hauses (Weltpunkt, y = Fußboden) – bei einem langen
##     Durchgang mit Knicken der Mund des ersten Abschnitts (_passage_mouth),
##   - auf einem Tunnel, der in einer SACKGASSE endet (Platzkiosk, peer null): dessen Stirnwand – dorthin hat enter_level die Figur
##     gesetzt, und nur dort fällt für sie ein door_passed(true),
##   - sonst im Haus nahe einer Öffnung ihrer Ebene (höchstens PORTAL_SPOT_REACH, z. B. nach dem Transit durch einen Kiosk,
##     Etappe 3): die Mitte dieser Öffnung auf der Fassade,
##   - sonst Vector3.INF = die normale Haustür (bystanders._door_spot bleibt dann, wie es ist).
func portal_spot(walker) -> Vector3:
	if walker == null or not is_instance_valid(walker):
		return Vector3.INF
	var entry: Entry = _agent_buildings.get(walker)
	if entry == null or not is_instance_valid(entry.body):
		return Vector3.INF
	var annex := annex_of(walker)
	if not annex.is_empty():
		if not annex.get("peer") is Entry:
			var dead_end := passage_end(entry, String(annex["passage"]), int(annex["level"]))
			if not dead_end.is_empty():
				return dead_end["point"]
		return _passage_mouth(entry, annex)
	var level := int(_agent_floors.get(walker, Levels.OUTSIDE))
	var at: Vector3 = (walker as Node3D).global_position
	var best := Vector3.INF
	var best_distance := PORTAL_SPOT_REACH
	for opening: Dictionary in entry.openings.get(level, []):
		var mouth := _opening_mouth(entry, level, opening)
		var distance := Vector2(mouth.x - at.x, mouth.z - at.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = mouth
	return best


## Mitte einer Öffnung auf der Fassade (Weltpunkt, y = Fußboden der Ebene).
func _opening_mouth(entry: Entry, level: int, opening: Dictionary) -> Vector3:
	var normal: Vector3 = opening["normal"]
	var p := entry.body.global_position + normal * MeshFactory.facade_half_extent(entry.size, normal) \
		+ normal.cross(Vector3.UP) * float(opening["offset"])
	return Vector3(p.x, _floor_world_y(entry, level), p.z)


# ==============================================================================
#  PFEILER (Tragpfeiler in B1, Nutzer 2026-10-20; Vertrag „Bauvertrag: Tragpfeiler im Keller und gerichteter Einsturz“)
# ==============================================================================
## Jedes Haus mit Keller (und damit Aufzug) trägt in B1 bis zu vier Pfeiler, einen je Seite (PillarKit.spots). Die DATEN liegen
## immer am Entry (Entry.pillars) und entstehen erst bei Bedarf (_plan_pillars: Bau von B1, oder pillars_near nach einer
## Explosion in der Nähe) – Bild und Körper erst mit B1 (_build_pillars). Die Navigation von B1 spart sie aus (_pillar_blockers),
## Stehpunkte und Strahler weichen ihnen aus, der Baukasten hält ihren Platz frei (keep_clear).
## SCHADEN kommt nur über destruction.explosion (_pillar_blast): pillars_near → damage_pillar. Der Zustand wird nie besser. Einen
## zerstörten Pfeiler meldet destruction (pillar_destroyed) und lässt das Haus zu seiner Seite kippen (topple_building) – hier gibt
## es dafür nichts zu tun. Neu gebacken wird nicht: Der Stumpf steht, wo das Loch im Netz ohnehin ist, und das Haus fällt gleich.
## TÖTEN beim Einsturz (destruction._entomb): inside_info sagt, ob ein Punkt in diesem Haus liegt (Etage, Keller, Tunnel- oder
## Brückenhälfte), reach_of, wie weit man dafür um die Hausmitte suchen muss.


## Pfeiler eines Hauses planen (einmal; add_opening auf einem noch ungebauten B1 setzt zurück). Ohne Keller, ohne Aufzug oder als
## Wahrzeichen: keine.
func _plan_pillars(entry: Entry) -> void:
	if entry.pillars_planned:
		return
	entry.pillars_planned = true
	entry.pillars.clear()
	if entry.basement_count <= 0 or entry.lift.is_empty() or not entry.roof_spec.is_empty():
		return
	for spot: Dictionary in PillarKit.spots(entry.size, entry.lift, entry.openings.get(PILLAR_LEVEL, [])):
		entry.pillars.append({"side": spot["side"], "center": spot["center"], "depth": spot.get("depth", PillarKit.WALL_DEPTH),
			"health": PillarKit.HEALTH,
			"state": PillarKit.INTACT, "look": null, "body": null})


## Pfeiler bauen (aus _ensure_floor für B1, vor _collect_geometry): je Pfeiler ein Knoten unter dem Etagenknoten, Bild im
## aktuellen Zustand, Körper auf LAYER_BUILDINGS bis unter die Deckenplatte.
func _build_pillars(entry: Entry, storey: Floor) -> void:
	if entry.pillars.is_empty():
		return
	var floor_y := _floor_world_y(entry, storey.level)
	var room := (_ground_world_y(entry) - FLOOR_SLAB) - floor_y
	var center := entry.body.global_position
	for pillar: Dictionary in entry.pillars:
		var c: Vector2 = pillar["center"]
		var built := PillarKit.build(_ctx.materials, pillar, room, Vector3(center.x + c.x, floor_y, center.z + c.y))
		var look: Node3D = built["look"]
		storey.node.add_child(look)
		pillar["look"] = look
		pillar["body"] = built["body"]
		# Der Innenraum hängt NEBEN dem Hauskörper (nicht darunter): Wer vom Pfeiler auf sein Haus schließen muss (remote_bombs:
		# eine angeheftete Bombe geht mit hoch, wenn das Haus fällt), findet es über diese Meta.
		(built["body"] as Node).set_meta("house_body", entry.body)


## Pfeilerflächen (lokal x/z, um grow gewachsen) einer Ebene – leer außer auf B1 eines Hauses mit Pfeilern.
func _pillar_rects(entry: Entry, level: int, grow: float) -> Array[Rect2]:
	if level != PILLAR_LEVEL or entry.pillars.is_empty():
		var none: Array[Rect2] = []
		return none
	return PillarKit.keep_rects(entry.pillars, grow)


## Aussparungen der Pfeiler im Etagennetz (wie die schweren Möbel um FURNITURE_NAV_MARGIN gewachsen, aber nie in einer Spur
## übergangen: einen Pfeiler schiebt niemand beiseite). Alle Zustände – auch der Stumpf steht im Weg.
func _pillar_blockers(entry: Entry, level: int) -> Array[Rect2]:
	return _pillar_rects(entry, level, FURNITURE_NAV_MARGIN)


static func _in_rects(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false


## Liegt p in einem der Rechtecke, der nächste Punkt knapp (5 cm) außerhalb über die nächste Kante – sonst p selbst.
static func _push_out(rects: Array[Rect2], p: Vector2) -> Vector2:
	for r in rects:
		if not r.has_point(p):
			continue
		var left := p.x - r.position.x
		var right := r.end.x - p.x
		var top := p.y - r.position.y
		var bottom := r.end.y - p.y
		var least := minf(minf(left, right), minf(top, bottom))
		if least == left:
			return Vector2(r.position.x - 0.05, p.y)
		if least == right:
			return Vector2(r.end.x + 0.05, p.y)
		if least == top:
			return Vector2(p.x, r.position.y - 0.05)
		return Vector2(p.x, r.end.y + 0.05)
	return p


## Abstand eines Punkts zu einem Kasten (0 drinnen).
static func _box_distance(box: AABB, p: Vector3) -> float:
	return p.clamp(box.position, box.end).distance_to(p)


## PFEILER IN DER NÄHE eines Explosionspunkts, für destruction._pillar_blast: Häuser der 3×3 Blöcke um pos, nur Pfeiler, die
## noch stehen (state < DESTROYED). reach > 0 filtert vorab: Häuser, deren Grundriss samt Kellerband weiter als reach weg liegt,
## werden gar nicht erst geplant, und je Pfeiler zählt der 3D-Abstand zu seinem Kasten (≤ reach). reach <= 0: alle.
## Je Treffer {"entry", "index", "body" (StaticBody3D oder null, solange B1 nicht gebaut ist), "side": Vector3 (Weltachse –
## der Innenraum ist ungedreht), "box": AABB (Welt, Fußboden bis Unterkante der Deckenplatte), "floor_y", "ceiling_y", "state",
## "health"}. Ob pos im selben Haus und im Kellerband liegt, prüft der Aufrufer.
func pillars_near(pos: Vector3, reach: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var middle := _cell_of(pos)
	var seen := {}
	var half := PillarKit.SIZE / 2.0
	for cx in range(middle.x - 1, middle.x + 2):
		for cz in range(middle.y - 1, middle.y + 2):
			var bucket: Variant = _by_cell.get(Vector2i(cx, cz))
			if bucket == null:
				continue
			for entry: Entry in bucket:
				if seen.has(entry):
					continue
				seen[entry] = true
				if entry.basement_count <= 0 or entry.lift.is_empty() or not is_instance_valid(entry.body):
					continue
				var center := entry.body.global_position
				var floor_y := _floor_world_y(entry, PILLAR_LEVEL)
				var ceiling_y := _ground_world_y(entry) - FLOOR_SLAB
				if reach > 0.0:
					var gx := maxf(absf(pos.x - center.x) - entry.size.x / 2.0, 0.0)
					var gz := maxf(absf(pos.z - center.z) - entry.size.z / 2.0, 0.0)
					var gy := maxf(maxf(floor_y - pos.y, pos.y - ceiling_y), 0.0)
					if gx * gx + gy * gy + gz * gz > reach * reach:
						continue
				_plan_pillars(entry)
				for i in entry.pillars.size():
					var pillar: Dictionary = entry.pillars[i]
					var state := int(pillar["state"])
					if state >= PillarKit.DESTROYED:
						continue
					var c: Vector2 = pillar["center"]
					var box := AABB(Vector3(center.x + c.x - half, floor_y, center.z + c.y - half),
						Vector3(PillarKit.SIZE, ceiling_y - floor_y, PillarKit.SIZE))
					if reach > 0.0 and _box_distance(box, pos) > reach:
						continue
					var body: Variant = pillar.get("body")
					if not is_instance_valid(body):
						body = null
					result.append({"entry": entry, "index": i, "body": body, "side": pillar["side"], "box": box,
						"floor_y": floor_y, "ceiling_y": ceiling_y, "state": state, "health": float(pillar["health"])})
	return result


## Schaden an einem Pfeiler (amount ≥ 0). Rückgabe: Zustand DANACH (PillarKit.INTACT/DAMAGED/DESTROYED); -1 = kein solcher
## Pfeiler (Haus weg, Index falsch). Der Zustand wird nie besser; wechselt er, steht das neue Bild sofort da, falls B1 gebaut
## ist (sonst entsteht es beim Bau). Ein schon zerstörter Pfeiler nimmt nichts mehr an.
func damage_pillar(entry, index: int, amount: float) -> int:
	var e := entry as Entry
	if e == null or index < 0 or index >= e.pillars.size():
		return -1
	var pillar: Dictionary = e.pillars[index]
	var before := int(pillar["state"])
	if before >= PillarKit.DESTROYED:
		return before
	var health := maxf(float(pillar["health"]) - maxf(amount, 0.0), 0.0)
	pillar["health"] = health
	var state := maxi(PillarKit.state_for(health), before)
	pillar["state"] = state
	if state != before:
		_refresh_pillar(e, pillar)
	return state


## Zustand eines Pfeilers, -1 = keiner.
func pillar_state(entry, index: int) -> int:
	var e := entry as Entry
	if e == null or index < 0 or index >= e.pillars.size():
		return -1
	return int((e.pillars[index] as Dictionary)["state"])


## Neues Bild eines gebauten Pfeilers: alte Teile aus storey.geometry austragen (VOR dem Freigeben), PillarKit.apply_state, die
## neuen Teile eintragen – Sichtebene des Kellers, Sichtweite, Deckkraft der gezeigten Etage, Stromausfall des Hauses.
func _refresh_pillar(entry: Entry, pillar: Dictionary) -> void:
	var look: Variant = pillar.get("look")
	if not is_instance_valid(look) or not look is Node3D:
		return
	var storey: Floor = entry.floors.get(PILLAR_LEVEL)
	var old: Node = (look as Node3D).get_node_or_null(PillarKit.PARTS)
	if storey != null and old != null:
		_forget_geometry(storey.geometry, old)
	var fresh := PillarKit.apply_state(pillar, _ctx.materials)
	if storey == null:
		return
	var parts: Node = (look as Node3D).get_node_or_null(PillarKit.PARTS)
	if parts == null:
		return
	_set_interior_layer(parts, storey.level)
	LevelOfDetail.apply_to(parts)
	var shown := entry.shown_floor == storey.level
	for geometry in fresh:
		if not geometry.has_meta("cast_shadow"):
			geometry.set_meta("cast_shadow", geometry.cast_shadow)
		if shown:
			geometry.transparency = 0.0 if _shows_rooftop(entry) else 1.0 - entry.fade
		storey.geometry.append(geometry)
	_power_floor(entry, storey, parts)


## WO IN DIESEM HAUS liegt p? {} = nicht drin; sonst {"level": int (intern), "kind": "floor" | "tunnel" | "bridge"} – im
## Grundriss eine Etage, ein Keller oder das Dach ("floor"), außerhalb eine Tunnel- oder Brückenhälfte dieses Hauses. Dieselbe
## Rechnung wie der 0,1-s-Takt (_level_at, _annex_at), aber für JEDEN Punkt, nicht nur beobachtete Figuren.
## Auf einer Hälfte zusätzlich "passage": ihre Kennung (zerstörbare Durchgänge: wer steht auf DIESEM Tunnel, dieser Brücke).
func inside_info(entry, p: Vector3) -> Dictionary:
	var e := entry as Entry
	if e == null or not is_instance_valid(e.body):
		return {}
	var level := _level_at(e, p)
	if level < 0:
		return {}
	var center := e.body.global_position
	if absf(p.x - center.x) < e.size.x / 2.0 and absf(p.z - center.z) < e.size.z / 2.0:
		return {"level": level, "kind": "floor"}
	var annex := _annex_at(e, p)
	if annex.is_empty():
		return {}
	return {"level": level, "kind": String(annex.get("kind", "tunnel")), "passage": String(annex.get("passage", ""))}


## Waagerechter Radius um die Hausmitte, in dem inside_info etwas finden kann: halbe Grundrissdiagonale, mit Annexen bis zur
## fernsten Ecke ihrer Kästen. 0 ohne gültiges Haus.
func reach_of(entry) -> float:
	var e := entry as Entry
	if e == null or not is_instance_valid(e.body):
		return 0.0
	var radius := Vector2(e.size.x, e.size.z).length() / 2.0
	var c := e.body.global_position
	var at := Vector2(c.x, c.z)
	for annex: Dictionary in e.annexes:
		var raw: Variant = annex.get("_box")
		if not raw is Rect2:
			continue
		var box: Rect2 = raw
		for corner: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
			radius = maxf(radius, corner.distance_to(at))
	return radius


## PFEILER UNTER DER MAUS (Vertrag S4, target_info, Nutzer 2026-10-20: „pfeiler haben auch ein mouseover“): Daten zu einem
## Pfeilerkörper (StaticBody3D mit Meta "pillar", PillarKit.build) – oder zu einem Knoten nahe daran (die Wurzel "Pillar_…", ein Teil
## ihres Bilds: ein paar Eltern hinauf, je Stufe auch ihr Kind "Body"). {} = kein Pfeiler, oder sein Haus ist weg. Sonst
##   {"entry", "index", "state" (PillarKit.INTACT/DAMAGED/DESTROYED), "health", "max_health", "side": Vector3 (Weltachse = die Seite,
##    zu der das Haus fällt, wenn dieser Pfeiler bricht – der Innenraum ist ungedreht), "center": Vector3 (Welt, y = Fußboden),
##    "floor_y", "ceiling_y" (Unterkante der Deckenplatte), "level" (intern, B1), "house": Node3D (Hauskörper), "code": String
##    (Hauskennung wie building_code)}.
## Billig: kein Suchen in der Stadt – der Körper kennt sein Haus (Meta "house_body", _build_pillars), das Haus seine ≤ 4 Pfeiler.
func pillar_info(body: Node) -> Dictionary:
	var node: Node = body
	var found: Node = null
	for _hop in 4:
		if node == null:
			break
		if node.has_meta("pillar"):
			found = node
			break
		var inner := node.get_node_or_null("Body")
		if inner != null and inner.has_meta("pillar"):
			found = inner
			break
		node = node.get_parent()
	if found == null or not found.has_meta("house_body"):
		return {}
	var house: Variant = found.get_meta("house_body")
	if not is_instance_valid(house):
		return {}
	var entry: Entry = _by_body.get(house)
	if entry == null or not entries.has(entry) or not is_instance_valid(entry.body):
		return {}
	for i in entry.pillars.size():
		var pillar: Dictionary = entry.pillars[i]
		var own: Variant = pillar.get("body")
		if not is_instance_valid(own) or own != found:
			continue
		var c: Vector2 = pillar["center"]
		var at := entry.body.global_position
		var floor_y := _floor_world_y(entry, PILLAR_LEVEL)
		return {
			"entry": entry,
			"index": i,
			"state": int(pillar["state"]),
			"health": float(pillar["health"]),
			"max_health": PillarKit.HEALTH,
			"side": pillar["side"],
			"center": Vector3(at.x + c.x, floor_y, at.z + c.y),
			"floor_y": floor_y,
			"ceiling_y": _ground_world_y(entry) - FLOOR_SLAB,
			"level": PILLAR_LEVEL,
			"house": entry.body,
			"code": building_code(entry),
		}
	return {}


# ==============================================================================
#  ZERSTÖRBARE DURCHGÄNGE (Nutzer 2026-10-20: „eingänge, tunneleingänge, tunnel und brücken kann man zerstören“)
# ==============================================================================
## passages.gd entscheidet, WAS eine Explosion zerstört (Vertrag S2: blast – Kiosk, Tunnelmund, Tunnelstück, ganze Brücke); hier liegt
## nur die Buchhaltung des Kerns, alles auf floor_map und an den Hauskörpern. Die WELT-Navigation bleibt unberührt, und zerstört ist
## nur zur Laufzeit (nichts davon geht in die Mission):
##   walkers_in_passage(id, at, reach) – wer im zerstörten Stück steht. VOR dem Zerstören fragen (oder die Rückgabe der drei unten
##                                      nehmen): Danach sind diese Figuren ausgebucht und keiner Hälfte mehr zugeordnet,
##   cut_passage(id, at)              – Tunnel stürzt bei at ein: Scheibe CAVE_REACH um den nächsten Punkt der Mittellinie,
##   block_opening(entry, level, id)  – Mund an DIESEM Haus verschüttet (Einsturz genau am Fassadenende) bzw. Kiosk-Ausgang unten zu,
##   remove_passage(id)               – Brücke (oder ganzer Tunnel) weg: alle Hälften und Öffnungen an allen Häusern.
## Die drei liefern die ausgebuchten Figuren zurück (Vertrag: void – die Rückgabe darf man liegen lassen).
##
## EINSTURZ = NEUVERTEILUNG DER HÄLFTEN. Ein Durchgang zwischen A und B ist eine KETTE von Annexen (Fassade A -> Teilung -> Fassade B,
## _chain_of). Die Scheibe schneidet ein Stück heraus; was davor liegt, gehört weiter A (Sackgasse an der Einsturzstelle), was dahinter
## liegt, gehört ab jetzt GANZ B – auch der Rest von A's Hälfte zwischen Einsturz und alter Teilung, denn erreichbar ist er nur noch
## von B aus (zwei Etagenregionen verbindet nur ein Link, und den gibt es danach nicht mehr). Nur so werden aus einem Durchgang zwei
## Sackgassen, ohne dass mitten im Tunnel ein Besitzerwechsel (Türgeräusch, Einbruchsmeldung, aufgeschnittenes Haus) in ein Haus führt,
## das man von dort gar nicht mehr erreicht. Stoßen dabei zwei Stücke desselben neuen Besitzers an der alten Teilung aneinander,
## bekommen sie "_join_back"/"_join_front" (Netz durchgehend, _annex_nav_polys). Die Einsturzenden tragen "_caved_back"/"_caved_front":
## eingerückt wie jede Sackgasse, bei einem späteren Einsturz wieder Schnittstellen der Kette, und passage_end meldet sie nicht als
## Kiosk-Ausgang. Ein Tunnel mit nur EINEM Haus (Platzkiosk: hausloses Ende; Gegenhaus eingestürzt) behält alles: Das Stück hinter dem
## Einsturz bleibt Annex desselben Hauses – vom Kiosk aus erreichbar bzw. eine abgeschnittene Insel; Stücke zwischen zwei Einstürzen
## ebenso. Endet die Scheibe näher als MOUTH_BURY am Fassadenende einer Hälfte, ist der MUND mit verschüttet: Die Öffnung dieses Hauses
## geht zu (Kellerwand bzw. Fensterbank wieder geschlossen, Portal-Kappe des Liners sichtbar, Leuchtrahmen aus, Schutt davor).
## Die Röhre, Schuttwände als Kollision und der Link gehören passages.gd. Als Absicherung schaltet _disable_links Links auf floor_map ab,
## deren Ende in der Scheibe bzw. auf einer weggefallenen Hälfte liegt (link_set_enabled – freigegeben wird nur vom Besitzer).
## WER IM ZERSTÖRTEN STÜCK STAND (_rebook_passage): ausgebucht – Haus, Ebene, Annex, Ausgang, Etagen-Versteck. Tote bleiben, wie der
## Aufrufer sie hinterließ (begraben unsichtbar, von der Brücke gefallen sichtbar); der Takt zeigt oder versteckt sie nie wieder. Wer
## auf einem Reststück steht, gehört still dessen (neuem) Besitzer – kein door_passed, niemand ging durch eine Tür.
const CAVE_REACH := 2.5          # Halbmesser (m) der Einsturzscheibe (cut_passage, block_opening)
const CAVE_KILL_PAD := 0.5       # walkers_in_passage ohne reach: so viel (m) über die Scheibe hinaus
const CAVE_BAND := 3.0           # ... und höchstens so weit (m) über bzw. unter dem Punkt
const CAVE_SNAP := 6.0           # liegt at weiter (m) neben jeder Mittellinie des Durchgangs: kein Einsturz (Warnung)
const MOUTH_BURY := 1.5          # endet die Scheibe so nah (m) am Fassadenende einer Hälfte, ist der Mund mit verschüttet
const PIECE_MIN := 0.6           # kürzere Reststücke (m) fallen weg
const ANNEX_JOIN := 0.1          # Überlappung (m) zweier Stücke desselben Besitzers an der alten Teilung (_annex_nav_polys)
const LINK_CUT_PAD := 1.0        # Link-Enden so nah (m) an der Scheibe: Link aus
const NAV_SETTLE := 0.15         # so lange (s) nach dem Neubacken bekommen Laufende ihr Ziel neu (dann ist die Karte synchron)
const SEAL_SALT := 9979          # Würfel des Schuttkegels im verschütteten Mund (per grep frei)
const SEAL_RUBBLE := 7           # Brocken je Schuttkegel
const SEAL_GLOW_PARTS := ["PortalGlow", "PortalSill", "PortalSpill", "PortalExit"]   # Leuchtteile des Rahmens (interior_kit): aus


## Beobachtete Figuren (Agenten, Gefolge, Bewohner, Fahnder – auch Tote) auf den Hälften dieses Durchgangs. at endlich: nur die,
## die waagerecht höchstens reach (<= 0: CAVE_REACH + CAVE_KILL_PAD) und senkrecht höchstens CAVE_BAND von at stehen. Für einen
## verschütteten Mund at = opening_world(...)["point"]. Wer im Kiosk-Transit oder im Aufzug steckt, steht auf keiner Hälfte.
## Ein Durchlauf über die Annex-Buchungen des Takts (einige Dutzend Figuren).
func walkers_in_passage(passage_id: String, at := Vector3.INF, reach := 0.0) -> Array:
	var result: Array = []
	if passage_id.is_empty():
		return result
	var radius := reach if reach > 0.0 else CAVE_REACH + CAVE_KILL_PAD
	for walker: Variant in _agent_annex.keys():
		if not is_instance_valid(walker) or not walker is Node3D:
			continue
		var annex: Variant = _agent_annex[walker]
		if not annex is Dictionary or String((annex as Dictionary).get("passage", "")) != passage_id:
			continue
		if at.is_finite():
			var p: Vector3 = (walker as Node3D).global_position
			if Vector2(p.x - at.x, p.z - at.z).length() > radius or absf(p.y - at.y) > CAVE_BAND:
				continue
		result.append(walker)
	return result


## TUNNEL STÜRZT EIN (Vertrag S3, siehe EINSTURZ oben): bei at (Welt; wird auf die nächste Mittellinie gelegt) eine Scheibe von
## CAVE_REACH – aus dem Durchgang werden zwei Sackgassen, die Netze beider Besitzer auf floor_map neu, Links über die Stelle aus.
## Rückgabe: die ausgebuchten Figuren (standen in der Scheibe).
func cut_passage(passage_id: String, at: Vector3) -> Array:
	return _cave_in(passage_id, at, CAVE_REACH)


## MUND VERSCHÜTTET (Vertrag S3): Die Öffnung dieses Durchgangs an DIESEM Haus und dieser Ebene (intern oder öffentlich -1/-2) ist
## nicht mehr begehbar. Hat das Haus dort eine Hälfte des Durchgangs (Tunnelmund, Brückentür), ist das ein Einsturz genau an ihrem
## Fassadenende (_cave_in: der Rest geht an das Gegenhaus bzw. bleibt als Insel). Sonst – KIOSK-AUSGANG unten (passable = false,
## Kennung = Kiosk-id) – geht nur die Öffnung weg: kein Anlauf mehr, Wand zu, EXIT dunkel, Schutt davor.
## Für einen PLATZKIOSK nicht aufrufen: Sein unteres Ende ist das hauslose Tunnelende, kein Mund an einem Haus – dort genügt es, den
## Kiosk tot zu schalten (passages.gd). Mit der Tunnel-id hier aufgerufen, verschüttete es den Mund am Haus.
func block_opening(entry, level: int, passage_id: String) -> Array:
	var e := entry as Entry
	if e == null or not is_instance_valid(e.body) or not entries.has(e) or passage_id.is_empty():
		return []
	if level < 0:
		level = Levels.from_public(level)
	for annex: Dictionary in e.annexes:
		if String(annex["passage"]) == passage_id and int(annex["level"]) == level and bool(annex.get("_facade_end", true)):
			return _cave_in(passage_id, _annex_point(annex, -float(annex["_len"]), 0.0), CAVE_REACH)
	var gone := _drop_openings(e, level, passage_id)
	if gone.is_empty():
		return []
	_refresh_passages(e, level)
	for opening: Dictionary in gone:
		_seal_opening_look(e, level, opening)
	_repath_later(_walkers_on([[e, level]]))
	return []


## BRÜCKE (oder ganzer Tunnel) WEG (Vertrag S3): alle Hälften und Öffnungen dieses Durchgangs an allen Häusern. Lücken in Fensterbank
## bzw. Kellerwand gehen zu (_refresh_passages: Kollision neu), Netze der gebauten Ebenen neu, Leuchtrahmen aus, Sperre bzw. Schutt in
## der Öffnung, Link aus. Wer darauf stand, ist ausgebucht (Rückgabe) – auf einer Brücke ist er ab dem nächsten Takt eine Figur draußen
## und fällt. Einmal über alle Häuser (nur bei einer Zerstörung, nie im Takt).
func remove_passage(passage_id: String) -> Array:
	var victims: Array = []
	if passage_id.is_empty():
		return victims
	var removed: Array = []
	var touched: Array = []   # [Entry, Ebene] – je Paar einmal neu backen
	var sealed: Array = []    # [Entry, Ebene, Öffnung] – je zugemachter Öffnung ein totes Portal
	for entry: Entry in entries:
		if not is_instance_valid(entry.body):
			continue
		if not entry.annexes.is_empty():
			var keep: Array = []
			for annex: Dictionary in entry.annexes:
				if String(annex["passage"]) == passage_id:
					removed.append(annex)
					_touch(touched, entry, int(annex["level"]))
				else:
					keep.append(annex)
			if keep.size() != entry.annexes.size():
				entry.annexes = keep
		if entry.openings.is_empty():
			continue
		for level: int in entry.openings.keys():
			for opening: Dictionary in _drop_openings(entry, level, passage_id):
				sealed.append([entry, level, opening])
				_touch(touched, entry, level)
	if touched.is_empty():
		return victims
	victims = _rebook_passage(passage_id, [])
	for pair: Array in touched:
		_refresh_passages(pair[0], int(pair[1]))
	for item: Array in sealed:
		_seal_opening_look(item[0], int(item[1]), item[2])
	_disable_links(removed, Vector3.INF, 0.0)
	_repath_later(_walkers_on(touched))
	_check_underground()
	return victims


## Kern von cut_passage/block_opening (siehe EINSTURZ oben). at: Explosionspunkt (Welt), reach: Halbmesser der Scheibe.
## Rückgabe: die ausgebuchten Figuren.
func _cave_in(passage_id: String, at: Vector3, reach: float) -> Array:
	var victims: Array = []
	if passage_id.is_empty() or not at.is_finite():
		return victims
	var owners := _passage_owners(passage_id)
	if owners.is_empty():
		push_warning("building_interiors.cut_passage: kein Haus hat Hälften von %s" % passage_id)
		return victims
	var chain := _chain_of(owners, passage_id)
	# 1. Mitte der Scheibe auf die nächste Stelle einer Mittellinie (die Explosion sitzt an der Wand, in der Decke, im Mund)
	var best := INF
	var center := at
	for el: Dictionary in chain:
		var annex: Dictionary = el["annex"]
		var local := _annex_local(annex, at)
		var length := float(annex["_len"])
		var along := clampf(local.x, -length, length)
		var gap := Vector2(local.x - along, local.y).length()
		if gap < best:
			best = gap
			center = _annex_point(annex, along, 0.0)
	if best > CAVE_SNAP:
		push_warning("building_interiors.cut_passage: %s liegt %.1f m neben %s – kein Einsturz" % [str(at), best, passage_id])
		return victims
	# 2. Schnitt je Element, in LAUFRICHTUNG DER KETTE: t von -len bis +len (lokal entlang = t, bei rev = -t). Ein Schnitt nah am
	#    Fassadenende des Kettenanfangs (Mund von Ende 0) bzw. -endes (Mund von Ende 1) reicht bis über die Fassade (MOUTH_BURY).
	var cuts: Array[Vector2] = []
	var any := false
	var last := chain.size() - 1
	for i in chain.size():
		var annex: Dictionary = chain[i]["annex"]
		var dir_sign := -1.0 if bool(chain[i]["rev"]) else 1.0
		var local := _annex_local(annex, center)
		var length := float(annex["_len"])
		var cut := Vector2(INF, -INF)   # leer
		if absf(local.y) < reach and absf(center.y - float(annex["floor_y"])) <= CAVE_BAND:
			var half := sqrt(reach * reach - local.y * local.y)
			var lo := maxf(local.x * dir_sign - half, -length)
			var hi := minf(local.x * dir_sign + half, length)
			if hi > lo:
				if i == 0 and _mouth_intact(annex) and lo <= -length + MOUTH_BURY:
					lo = -length - 1.0
				if i == last and owners.size() > 1 and chain[i]["entry"] == owners[1] and _mouth_intact(annex) \
						and hi >= length - MOUTH_BURY:
					hi = length + 1.0
				cut = Vector2(lo, hi)
				any = true
		cuts.append(cut)
	if not any:
		push_warning("building_interiors.cut_passage: Scheibe bei %s trifft %s nicht" % [str(center), passage_id])
		return victims
	# 3. Kette in Stücke und Schnittstellen zerlegen (null = Schnittstelle; alte Einsturzenden zählen mit). Merkmale je Stückende in
	#    Laufrichtung: s_* am Anfang, e_* am Ende.
	var tokens: Array = []
	for i in chain.size():
		var annex: Dictionary = chain[i]["annex"]
		var rev := bool(chain[i]["rev"])
		var length := float(annex["_len"])
		var s_caved := bool(annex.get("_caved_front" if rev else "_caved_back", false))
		var e_caved := bool(annex.get("_caved_back" if rev else "_caved_front", false))
		var s_join := bool(annex.get("_join_front" if rev else "_join_back", false))
		var e_join := bool(annex.get("_join_back" if rev else "_join_front", false))
		if s_caved:
			tokens.append(null)
		var cut := cuts[i]
		if cut.x > cut.y:
			tokens.append({"el": i, "t0": -length, "t1": length, "s_caved": s_caved, "s_join": s_join, "e_caved": e_caved,
				"e_join": e_join})
		else:
			if cut.x + length >= PIECE_MIN:
				tokens.append({"el": i, "t0": -length, "t1": cut.x, "s_caved": s_caved, "s_join": s_join, "e_caved": true,
					"e_join": false})
			tokens.append(null)
			if length - cut.y >= PIECE_MIN:
				tokens.append({"el": i, "t0": cut.y, "t1": length, "s_caved": true, "s_join": false, "e_caved": e_caved,
					"e_join": e_join})
		if e_caved:
			tokens.append(null)
	var groups: Array = [[]]
	for token: Variant in tokens:
		if token == null:
			groups.append([])
		else:
			(groups[groups.size() - 1] as Array).append(token)
	# 4. Besitzer je Gruppe: die erste gehört Ende 0, die letzte Ende 1 (mit Gegenhaus); Inseln dazwischen und ohne Gegenhaus auch
	#    die letzte dem Haus von Ende 0. Neue Stücke in der Wegrichtung ihres Besitzers.
	var first: Entry = owners[0]
	var second: Entry = owners[1] if owners.size() > 1 else null
	var levels := {}
	for owner: Entry in owners:
		for annex: Dictionary in owner.annexes:
			if String(annex["passage"]) == passage_id:
				levels[owner] = int(annex["level"])
				break
	var lists := {}       # Entry -> Array der neuen Stücke in SEINER Wegrichtung (Fassade -> Sackgasse)
	var pieces: Array = []   # [Entry, Annex] – alle neuen Stücke (zum Umbuchen)
	for owner: Entry in owners:
		lists[owner] = []
	for g in groups.size():
		var group: Array = groups[g]
		if group.is_empty():
			continue
		var owner: Entry = first
		if g == groups.size() - 1 and g > 0 and second != null:
			owner = second
		var ahead := owner == first   # geht der Besitzer in Laufrichtung der Kette?
		# Stoß an der alten Teilung: aufeinanderfolgende Stücke verschiedener bisheriger Besitzer gehören jetzt EINEM
		for k in group.size() - 1:
			if chain[int(group[k]["el"])]["entry"] != chain[int(group[k + 1]["el"])]["entry"]:
				group[k]["e_join"] = true
				group[k + 1]["s_join"] = true
		var made: Array = []
		for token: Dictionary in group:
			var el: Dictionary = chain[int(token["el"])]
			made.append(_piece_annex(el, token, ahead, passage_id, int(levels.get(owner, PILLAR_LEVEL)), el["entry"] == owner))
		if not ahead:
			made.reverse()
		var tip: Vector3 = (made[made.size() - 1] as Dictionary)["_tip"]   # vorderes Ende der Gruppe: Sackgasse bzw. Kiosk-/Schuttende
		for piece: Dictionary in made:
			piece.erase("_tip")
			piece["split"] = tip
			piece["end"] = 0 if owner == first else 1
			if _prepare_annex(piece):
				(lists[owner] as Array).append(piece)
				pieces.append([owner, piece])
	# 5. Listen der Besitzer ersetzen (andere Durchgänge bleiben, wie sie sind); verschüttete Münder: Öffnung austragen
	var touched: Array = []
	var sealed: Array = []
	for owner: Entry in owners:
		var keep: Array = []
		for annex: Dictionary in owner.annexes:
			if String(annex["passage"]) != passage_id:
				keep.append(annex)
		owner.annexes = keep
		for piece: Dictionary in lists[owner]:
			_index_annex(owner, piece)
		var level := int(levels.get(owner, PILLAR_LEVEL))
		_touch(touched, owner, level)
		var buried: bool = (groups[0] as Array).is_empty() if owner == first \
			else (groups[groups.size() - 1] as Array).is_empty()
		if buried:
			for opening: Dictionary in _drop_openings(owner, level, passage_id):
				sealed.append([owner, level, opening])
	# 6. Figuren umbuchen, Netze und Kollision neu, tote Portale, Links aus, Laufende neu rechnen lassen
	victims = _rebook_passage(passage_id, pieces)
	for pair: Array in touched:
		_refresh_passages(pair[0], int(pair[1]))
	for item: Array in sealed:
		_seal_opening_look(item[0], int(item[1]), item[2])
	_disable_links([], center, reach)
	_repath_later(_walkers_on(touched))
	_check_underground()
	return victims


## Ist das hintere Ende dieses Annexes ein offener Mund an der Fassade (nicht schon verschüttet)?
static func _mouth_intact(annex: Dictionary) -> bool:
	return bool(annex.get("_facade_end", true)) and not bool(annex.get("_caved_back", false))


## Häuser mit Hälften dieses Durchgangs, Ende 0 zuerst ("end" aus passages.gd bzw. _cave_in, sonst die Reihenfolge der Stadt),
## höchstens zwei (ein drittes bliebe unangetastet: Warnung). Einmal über alle Häuser – nur bei einer Zerstörung.
func _passage_owners(passage_id: String) -> Array[Entry]:
	var owners: Array[Entry] = []
	var zero := -1
	for entry: Entry in entries:
		if entry.annexes.is_empty() or not is_instance_valid(entry.body):
			continue
		for annex: Dictionary in entry.annexes:
			if String(annex["passage"]) == passage_id:
				if zero < 0 and int(annex.get("end", -1)) == 0:
					zero = owners.size()
				owners.append(entry)
				break
	if zero > 0:
		var head: Entry = owners[zero]
		owners.remove_at(zero)
		owners.insert(0, head)
	if owners.size() > 2:
		push_warning("building_interiors: Durchgang %s hat %d Häuser – nur die ersten zwei zählen" % [passage_id, owners.size()])
		owners.resize(2)
	return owners


## KETTE eines Durchgangs: seine Hälften in Laufrichtung Fassade von Ende 0 -> Fassade von Ende 1 (bzw. bis zum Ende einer Sackgasse).
## Je Element {"entry", "annex", "rev": bool} – rev: Die Kette läuft entgegen der Wegrichtung des Annexes (die Hälften von Ende 1 gehen
## von SEINER Fassade zur Teilung, also rückwärts). Die Listen der Häuser stehen schon in Wegrichtung (so trägt passages.gd sie ein,
## _cave_in ebenso).
static func _chain_of(owners: Array[Entry], passage_id: String) -> Array[Dictionary]:
	var chain: Array[Dictionary] = []
	for k in mini(owners.size(), 2):
		var own: Array = []
		for annex: Dictionary in owners[k].annexes:
			if String(annex["passage"]) == passage_id:
				own.append(annex)
		if k == 1:
			own.reverse()
		for annex: Dictionary in own:
			chain.append({"entry": owners[k], "annex": annex, "rev": k == 1})
	return chain


## Neues Annex-Wörterbuch für ein Reststück (Token aus _cave_in) im Rahmen seines bisherigen Annexes: gleiche Drehung, lichte Breite und
## Fußboden, Länge t0..t1 (Laufrichtung der Kette). ahead: Der neue Besitzer geht in Laufrichtung (Ende 0), sonst rückwärts – danach
## richten sich "dir", hinteres und vorderes Ende samt ihren Merkmalen. "_tip" = vorderes Ende (Welt), für den Teilungspunkt der Gruppe
## (der Aufrufer setzt "split", dann _prepare_annex). own: dasselbe Haus wie bisher (nur dann bleibt "facade").
static func _piece_annex(el: Dictionary, token: Dictionary, ahead: bool, passage_id: String, level: int, own: bool) -> Dictionary:
	var annex: Dictionary = el["annex"]
	var dir_sign := -1.0 if bool(el["rev"]) else 1.0
	var t0 := float(token["t0"])
	var t1 := float(token["t1"])
	var p0 := _annex_point(annex, t0 * dir_sign, 0.0)   # Anfang in Laufrichtung
	var p1 := _annex_point(annex, t1 * dir_sign, 0.0)
	var back := p0 if ahead else p1
	var front := p1 if ahead else p0
	var length := (t1 - t0) / 2.0
	var wid := float(annex["_wid"])
	var mid := (back + front) / 2.0
	var piece := {
		"center": Vector2(mid.x, mid.z),
		"half": Vector2(length, wid) if int(annex["_axis"]) == 0 else Vector2(wid, length),
		"yaw": float(annex["yaw"]),
		"level": level,
		"floor_y": float(annex["floor_y"]),
		"kind": String(annex["kind"]),
		"passage": passage_id,
		"peer": null,
		"peer_level": level,
		"dir": Vector2(front.x - back.x, front.z - back.z).normalized(),
		"width": annex.get("width", wid * 2.0),
		"_caved_back": bool(token["s_caved"] if ahead else token["e_caved"]),
		"_caved_front": bool(token["e_caved"] if ahead else token["s_caved"]),
		"_join_back": bool(token["s_join"] if ahead else token["e_join"]),
		"_join_front": bool(token["e_join"] if ahead else token["s_join"]),
		"_tip": front,
	}
	if own and annex.has("facade"):
		piece["facade"] = annex["facade"]
	return piece


## Figuren auf den Hälften eines umgebauten Durchgangs neu buchen (siehe WER IM ZERSTÖRTEN STÜCK STAND oben). pieces: [Entry, Annex]
## – die neuen Stücke; hält eines die Stelle, gehört die Figur still dessen Besitzer. Sonst ausgebucht: Lebende, die WIR versteckt
## hatten (Etage nicht gezeigt), werden wieder sichtbar – sonst blieben sie unsichtbar draußen stehen –, Tote bleiben, wie sie sind.
## Wer im Kiosk-Transit steckt, bleibt unberührt. Rückgabe: die Ausgebuchten.
func _rebook_passage(passage_id: String, pieces: Array) -> Array:
	var victims: Array = []
	for walker: Variant in _agent_annex.keys():
		var annex: Variant = _agent_annex[walker]
		if not annex is Dictionary or String((annex as Dictionary).get("passage", "")) != passage_id:
			continue
		if not is_instance_valid(walker):
			_agent_annex.erase(walker)
			continue
		if _transits.has(walker) or _walk_transits.has(walker):
			continue
		var p: Vector3 = (walker as Node3D).global_position
		var home: Entry = null
		var piece: Dictionary = {}
		for item: Array in pieces:
			var candidate: Dictionary = item[1]
			if _annex_holds(candidate, p):
				home = item[0]
				piece = candidate
				break
		var dead := bool(walker.get("is_dead"))
		if home != null:
			var before: Entry = _agent_buildings.get(walker)
			_agent_buildings[walker] = home
			_agent_floors[walker] = int(piece["level"])
			_agent_annex[walker] = piece
			if before != home and not dead:
				_sync_walker_map(walker, int(piece["level"]), home)
			continue
		_agent_buildings.erase(walker)
		_agent_floors.erase(walker)
		_agent_annex.erase(walker)
		_exits.erase(walker)
		if _floor_hidden.has(walker):
			_floor_hidden.erase(walker)
			if not dead:
				(walker as Node3D).visible = true
		victims.append(walker)
	return victims


## Paar [Entry, Ebene] höchstens einmal in die Liste.
static func _touch(touched: Array, entry: Entry, level: int) -> void:
	for pair: Array in touched:
		if pair[0] == entry and int(pair[1]) == level:
			return
	touched.append([entry, level])


## Öffnungen dieses Durchgangs auf einer Ebene austragen. Rückgabe: die ausgetragenen (leer = keine).
static func _drop_openings(entry: Entry, level: int, passage_id: String) -> Array:
	var gone: Array = []
	var raw: Variant = entry.openings.get(level)
	if not raw is Array:
		return gone
	var list: Array = raw
	var keep: Array = []
	for opening: Dictionary in list:
		if String(opening["passage"]) == passage_id:
			gone.append(opening)
		else:
			keep.append(opening)
	if not gone.is_empty():
		entry.openings[level] = keep
	return gone


## Lebende beobachtete Figuren auf einer der Ebenen [Entry, Ebene] (nicht auf der Kiosktreppe).
func _walkers_on(touched: Array) -> Array:
	var found: Array = []
	for walker: Variant in _agent_buildings.keys():
		if not is_instance_valid(walker) or bool(walker.get("is_dead")) or _walk_transits.has(walker):
			continue
		var home: Variant = _agent_buildings[walker]
		var level := int(_agent_floors.get(walker, Levels.OUTSIDE))
		for pair: Array in touched:
			if pair[0] == home and int(pair[1]) == level:
				found.append(walker)
				break
	return found


## Laufende Figuren auf neu gebackenen Ebenen bekommen ihr Ziel kurz danach NEU (dasselbe Ziel – NavigationAgent3D sucht dann einen
## neuen Weg): Ihr alter Weg führte womöglich durch das zerstörte Stück. Erst nach NAV_SETTLE, sonst rechnete der Agent noch auf der
## alten Karte (die neue Region kommt erst mit der nächsten Kartensynchronisierung an).
func _repath_later(walkers: Array) -> void:
	if walkers.is_empty() or not is_inside_tree():
		return
	get_tree().create_timer(NAV_SETTLE, false, true).timeout.connect(_repath_now.bind(walkers))


func _repath_now(walkers: Array) -> void:
	for walker: Variant in walkers:
		if not is_instance_valid(walker) or bool(walker.get("is_dead")) or walker.get("_has_goal") == false \
				or _walk_transits.has(walker) or _transits.has(walker):
			continue
		var nav_agent := walker.get("nav_agent") as NavigationAgent3D
		if nav_agent != null:
			nav_agent.target_position = nav_agent.target_position


## Absicherung (der Link gehört passages.gd): Links auf floor_map abschalten, deren Ende in der Einsturzscheibe (at, reach +
## LINK_CUT_PAD; at unendlich = keine) oder auf einer der weggefallenen Hälften (gone) liegt. Ein Link über die Einsturzstelle hinweg
## verbände sonst die beiden Sackgassen wieder. Nur abschalten, nie freigeben – das bleibt Sache des Besitzers (passages._free_link).
func _disable_links(gone: Array, at: Vector3, reach: float) -> void:
	if not floor_map.is_valid():
		return
	for link: RID in NavigationServer3D.map_get_links(floor_map):
		if not NavigationServer3D.link_get_enabled(link):
			continue
		var hit := false
		for q: Vector3 in [NavigationServer3D.link_get_start_position(link), NavigationServer3D.link_get_end_position(link)]:
			if at.is_finite() and Vector2(q.x - at.x, q.z - at.z).length() <= reach + LINK_CUT_PAD \
					and absf(q.y - at.y) <= CAVE_BAND:
				hit = true
			for annex: Variant in gone:
				if annex is Dictionary and _annex_holds(annex as Dictionary, q):
					hit = true
		if hit:
			NavigationServer3D.link_set_enabled(link, false)


## TOTES PORTAL (Öffnung ausgetragen, Ebene schon gebaut): Das Modell entstand MIT der Öffnung (Portalrahmen, Lücke im Fensterband bzw.
## in der Kellerhülle) und wird nicht neu gebaut. Die Leuchtteile des Rahmens gehen aus (SEAL_GLOW_PARTS), und in die Öffnung kommt,
## was sie sichtbar verschließt: im Keller ein Schuttkegel vor der wieder geschlossenen Portal-Kappe (verschütteter Mund, eingestürzter
## Kiosk), oben eine Brüstung mit Warnbalken in der Brückentür (die Brücke ist abgestürzt; die Kollision der Fensterbank steht schon
## wieder). Würfel nur aus dem Ortssamen (SEAL_SALT), Materialien aus der Bibliothek (nie verändert), Maße auf 0,1 m gerundet (wenige
## Einträge im Mesh-Cache). Die neuen Teile kommen in storey.geometry (Deckkraft beim Aufschneiden), Sichtebene und Sichtweiten wie bei
## _refresh_pillar. Ungebaute Ebenen brauchen nichts: Sie entstehen ohne die Öffnung.
func _seal_opening_look(entry: Entry, level: int, opening: Dictionary) -> void:
	var storey: Floor = entry.floors.get(level)
	if storey == null or not is_instance_valid(storey.node) or not storey.node.is_inside_tree():
		return
	var n: Vector3 = opening["normal"]
	var tangent := n.cross(Vector3.UP)
	var width := float(opening["width"])
	var center := n * (MeshFactory.facade_half_extent(entry.size, n) - Config.WALL_THICKNESS / 2.0) \
		+ tangent * float(opening["offset"])
	var root_name := "SealedPortal_%s" % String(opening["passage"]).validate_node_name()
	if storey.node.get_node_or_null(root_name) != null:
		return
	# 1. Leuchtteile des Rahmens aus – nur die dieser Öffnung: entlang der Wand in ihrer Breite, quer bis in den Vorplatz
	for node: Node in storey.node.find_children("Portal*", "", true, false):
		if not node is Node3D:
			continue
		var part := String(node.name)
		var glow := false
		for prefix: String in SEAL_GLOW_PARTS:
			if part.begins_with(prefix):
				glow = true
				break
		if not glow:
			continue
		var rel := storey.node.to_local((node as Node3D).global_position) - center
		if absf(rel.dot(tangent)) <= width / 2.0 + 0.3 and rel.dot(n) <= 0.6 and rel.dot(n) >= -2.6:
			(node as Node3D).visible = false
	# 2. Verschluss
	var root := Node3D.new()
	root.name = root_name
	root.position = center
	var at := entry.body.global_position + center
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), SEAL_SALT + level, roundi(at.z * 10.0)))
	if Levels.is_basement(level):
		var pale: Material = _ctx.materials.make(Color(0.36, 0.34, 0.31), 0.95, 0.0)
		var dark: Material = _ctx.materials.make(Color(0.21, 0.2, 0.19), 0.95, 0.0)
		for i in SEAL_RUBBLE:
			var inward := rng.randf_range(-0.05, 1.3)   # 0 = Wandmitte, positiv = in den Raum
			var across := rng.randf_range(-0.5, 0.5) * width
			var tall := lerpf(2.2, 0.45, clampf(inward / 1.3, 0.0, 1.0)) * rng.randf_range(0.65, 1.0)
			var size := Vector3(snappedf(rng.randf_range(0.5, 1.1), 0.1), maxf(snappedf(tall, 0.1), 0.3),
				snappedf(rng.randf_range(0.5, 1.0), 0.1))
			var chunk := MeshFactory.instance(MeshFactory.box(size), pale if i % 2 == 0 else dark,
				-n * inward + tangent * across + Vector3(0.0, size.y / 2.0 - 0.05, 0.0))
			chunk.rotation.y = rng.randf_range(-0.7, 0.7)
			chunk.name = "Rubble"
			root.add_child(chunk)
	else:
		var wall: Material = _ctx.materials.make(Color(0.24, 0.24, 0.28), 0.85, 0.0)
		var sill := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width + 0.1, Config.WINDOW_SILL,
			Config.WALL_THICKNESS, n)), wall, Vector3(0.0, Config.WINDOW_SILL / 2.0, 0.0))
		sill.name = "SealedSill"
		root.add_child(sill)
		var bar := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(width + 0.2, 0.14, 0.08, n)),
			InteriorKit.hazard_material(_ctx.materials), -n * (Config.WALL_THICKNESS / 2.0 + 0.06)
			+ Vector3(0.0, Config.RAIL_HEIGHT, 0.0), false)
		bar.name = "SealedBar"
		root.add_child(bar)
	storey.node.add_child(root)
	var fresh: Array[GeometryInstance3D] = []
	_collect_geometry(root, fresh)
	_set_interior_layer(root, level)
	LevelOfDetail.apply_to(root)
	var shown := entry.shown_floor == level
	for geometry in fresh:
		if shown:
			geometry.transparency = 0.0 if _shows_rooftop(entry) else 1.0 - entry.fade
		storey.geometry.append(geometry)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18) – Aufzugfahrten über Netz (VERTRAG mp3b 2/3.6/5)
# ==============================================================================
## HOST: ride meldet je Fahrgast LIFT_RIDE (Haus = Index in entries, Restdauer in s – bei Zusteigern die der laufenden Fahrt),
## _finish_ride LIFT_END. net_bus setzt FORMAT, sonst null.
## MITSPIELER: Fahrten entscheidet nur der Host (ride gesperrt). net_ride zeigt Tür und Anzeige wie ride (außer bei Zusteigern) und
## führt die Fahrt in _net_rides (Netz-ID -> Zustand), NIE in _rides – _update_rides/_finish_ride versteckten bzw. zeigten sonst die
## Puppe (_hide_walker/_restore_walker); Sichtbarkeit kommt aus NET_F_HIDDEN, die Lage aus dem Schnappschuss.
## VORBUCHUNG beobachteter Figuren (eigene Agenten, INSIDE-Flanke): Haus und Zieletage sofort wie ride beim Host – damit der 0,1-s-Takt
## (_physics_process) die versteckt am Einstieg stehende Puppe nicht nach ihrer Lage zurückbucht, steht sie während der Fahrt in
## _transits (dort ordnet der Takt nicht nach Lage ein und _update_floor_visibility lässt die Sichtbarkeit in Ruhe). Startalter
## negativ, damit _age_transits sie nie vor uns freigibt. Nach der Ankunft hält die Buchung, bis die Lage des Hosts auf der Zieletage
## ankommt (höchstens NET_RIDE_HOLD s). net_step(delta) ruft der ReplicationClient je Bild.
const NET_RIDE_HOLD := 1.0
var net_bus = null
var net_puppet := false
var _net_rides := {}            # Netz-ID der Figur -> {walker, entry, from, to, left, arrived, held, quiet}
var _net_lift_ctl = null        # elevator_control (Etagentafel), beim ersten net_ride gesucht


func net_ride(walker, entry_index, from_floor, to_floor, duration_ms, shared := false, quiet := false) -> void:
	var i := int(entry_index)
	if i < 0 or i >= entries.size():
		return
	var entry: Entry = entries[i]
	if not is_instance_valid(entry.body):
		return
	var from := int(from_floor)
	var to := int(to_floor)
	var alive: bool = walker != null and is_instance_valid(walker)
	var watched := alive and _is_watched(walker)
	if watched or entry.occupied:
		_ensure_floor(entry, to)   # nur was hier gezeigt werden kann – fremde Fahrten in geschlossenen Häusern bauen nichts
	if not bool(shared):
		if not bool(quiet):
			_play_door(entry, from)
			_animate_lift(entry, from, to)
		entry.cabin_floor = to
	if not alive:
		return
	var id := _net_walker_id(walker)
	if id == 0:
		return
	var old: Variant = _net_rides.get(id)
	if old is Dictionary:
		_net_drop_ride(id, old)
	var left := maxf(float(duration_ms) / 1000.0, 0.0)
	var trip := {"walker": walker, "entry": entry, "from": from, "to": to, "left": left, "arrived": false, "held": false,
		"quiet": bool(quiet)}
	_net_rides[id] = trip
	if watched:
		_agent_buildings[walker] = entry
		_agent_floors[walker] = to
		if not _transits.has(walker):
			_transits[walker] = TRANSIT_TIMEOUT - (left + NET_RIDE_HOLD + 4.0)
			trip["held"] = true
	var owner: Variant = walker.get("owner_player")
	if owner != null:
		var ctl = _net_lift_control()
		if ctl != null and ctl.has_method("net_ride_started"):
			ctl.call("net_ride_started", int(owner), walker)


## LIFT_END: angekommen -> Ankunft jetzt (falls net_step sie nicht schon hatte); abgebrochen -> zurück auf die Einstiegsetage
## buchen wie _finish_ride beim Host (nichts versetzen, die Lage kommt vom Host).
func net_ride_end(walker, arrived, quiet := false) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	var id := _net_walker_id(walker)
	var trip: Variant = _net_rides.get(id)
	if not (trip is Dictionary):
		return
	var t: Dictionary = trip
	if bool(quiet):
		t["quiet"] = true
	if bool(arrived):
		if not bool(t["arrived"]):
			_net_arrive(id, t)
		return
	if bool(t["arrived"]):
		return
	_net_drop_ride(id, t)
	var entry: Entry = t["entry"]
	var from := int(t["from"])
	if not entries.has(entry) or not is_instance_valid(entry.body):
		_net_release_lift(walker)
		return
	if _is_watched(walker):
		_agent_buildings[walker] = entry
		_agent_floors[walker] = from
	floor_changed.emit(walker, entry, from)


## Je Bild (ReplicationClient): Restzeit zählen, Ankunft, Haltefrist danach. Leer: ein Vergleich.
func net_step(delta: float) -> void:
	if _net_rides.is_empty():
		return
	for id: int in _net_rides.keys():
		var t: Dictionary = _net_rides[id]
		var walker: Variant = t["walker"]
		if not is_instance_valid(walker):
			_net_rides.erase(id)   # Puppe weg (DESPAWN): _age_transits trägt den freigegebenen Schlüssel selbst aus
			continue
		var entry: Entry = t["entry"]
		if not is_instance_valid(entry.body):
			_net_drop_ride(id, t)
			_net_release_lift(walker)
			continue
		t["left"] = float(t["left"]) - delta
		if bool(t["arrived"]):
			if float(t["left"]) <= 0.0 or _level_at(entry, (walker as Node3D).global_position) == int(t["to"]):
				_net_drop_ride(id, t)
		elif float(t["left"]) <= 0.0:
			_net_arrive(id, t)


## Ankunft wie _finish_ride (arrived) – ohne _restore_walker: Kabine auf, Etage zeigen (nur eigene Agenten), Tür, floor_changed.
func _net_arrive(id: int, t: Dictionary) -> void:
	var walker: Variant = t["walker"]
	var entry: Entry = t["entry"]
	var to := int(t["to"])
	t["arrived"] = true
	t["left"] = NET_RIDE_HOLD
	if not entries.has(entry) or not is_instance_valid(entry.body):
		_net_drop_ride(id, t)
		_net_release_lift(walker)
		return
	entry.cabin_floor = to
	var dest: Floor = entry.floors.get(to)
	if dest != null and not dest.lift.is_empty():
		InteriorFloors.set_cabin(dest.lift, true, true)
	if _is_watched(walker):
		_agent_buildings[walker] = entry
		_agent_floors[walker] = to
		if _net_own(walker) and not (sides_fog and _vs_fog(walker)):   # Versus 0.9 (E1) Nacharbeit (2026-11-22), B1: nicht im Nebel
			if not _occupied.has(entry):
				_occupied[entry] = {}
			_occupied[entry][to] = true
			_show_floor(entry, to)
			if not entry.occupied:
				entry.occupied = true
				_set_cutaway(entry, true)
	if not bool(t["quiet"]) and not (sides_fog and _vs_fog(walker)):   # Versus 0.9 (E1) Nacharbeit (2026-11-22): kein Türton im Nebel
		_play_door(entry, to)
	if not bool(t["held"]):
		_net_rides.erase(id)
	floor_changed.emit(walker, entry, to)


## Fahrt vergessen und die Haltebuchung (_transits) lösen.
func _net_drop_ride(id: int, t: Dictionary) -> void:
	_net_rides.erase(id)
	var walker: Variant = t["walker"]
	if bool(t["held"]) and is_instance_valid(walker) and _transits.has(walker):
		_transits.erase(walker)


## Eigener Agent dieses Rechners? (_agents ist typisiert – has() mit einer fremden Figur wirft, siehe _finish_ride)
func _net_own(walker) -> bool:
	for agent in _agents:
		if agent == walker:
			return true
	return false


static func _net_walker_id(walker) -> int:
	var have: Variant = (walker as Object).get("net_id")
	return int(have) if have != null else 0


## Etagentafel des Besitzers freigeben, wenn kein floor_changed mehr kommt (Haus weg).
func _net_release_lift(walker) -> void:
	if not is_instance_valid(walker):
		return
	var owner: Variant = (walker as Object).get("owner_player")
	if owner == null:
		return
	var ctl = _net_lift_control()
	if ctl != null and ctl.has_method("net_ride_finished"):
		ctl.call("net_ride_finished", int(owner))


## elevator_control hängt unter main (Name „ElevatorControl“), interiors unter der Stadt – einmal suchen, dann merken.
func _net_lift_control():
	if _net_lift_ctl != null and is_instance_valid(_net_lift_ctl):
		return _net_lift_ctl
	_net_lift_ctl = null
	var tree := get_tree()
	if tree == null:
		return null
	var scene := tree.current_scene
	if scene != null:
		_net_lift_ctl = scene.get_node_or_null("ElevatorControl")
	if _net_lift_ctl == null:
		_net_lift_ctl = tree.root.find_child("ElevatorControl", true, false)
	return _net_lift_ctl


# ==============================================================================
#  Versus 0.9 (E1) Nacharbeit (2026-11-22) – Häuser nur für eigene oder sichtbare Agenten (B1, Trupp NEBEL2)
# ==============================================================================
## main setzt es im Versus in beiden Rollen (_build_world). Aus (Einzelspieler, Koop): jeder neue Zweig ist ein Feld-Test, alles wie vorher.
## EIN REGELWERK (E-R) (2026-11-23), M15: Seiten-Nebel als SEITENREGEL – Feld heißt sides_fog (vorher versus_fog); main._apply_sides_fog setzt es
## in beiden Rollen = Modes.allows(game_mode, "fog") und mindestens zwei Seiten (Squads.side_count), bei jeder Seitenänderung neu.
var sides_fog := false


## B1 (e1/PRUEFUNG.md): Im Versus hält nur ein lebender AGENT ohne Meta net_fog (eigener oder für den lokalen Spieler sichtbarer Gegner)
## ein Haus offen – genau die Häuser, die der Takt für ihn bucht: sein Haus (auch im Aufzug), das Gegenende seiner Durchgangshälfte
## und das Ziel seines Kiosk-Gangs. Alle anderen Buchungen (Bewohner, Personal und Rekruten aus floor_life, Gewimmel aus floor_crowd,
## Pausengänger, Fahnder; beim Mitspieler die Puppen mit INSIDE-Flanke) zählen nur noch in so einem Haus.
## URSACHE: floor_life (door_passed/floor_changed) und floor_crowd (_scan über building_of) beziehen ein Haus, sobald IRGENDEIN Agent
## darin steht – auch der verborgene, ob durch die Tür gegangen oder versetzt. Ihre Leute sind beobachtete Figuren (watch_resident ohne
## Meta peek) und buchten das Haus im nächsten Takt: Der A15-Zweig nahm nur den Agenten selbst heraus. Etagenbau, Etagenkarte und
## Kollision des Verborgenen bleiben (A15: _ensure_floor), ebenso seine Bewohner und das Gewimmel (Spielwirkung bei seinem Spieler).
func _vs_keep_open(occupied_now: Dictionary) -> void:
	var held := {}
	for agent in _agents:
		if not is_instance_valid(agent) or bool(agent.get("is_dead")) or agent.get("in_vehicle") != null \
				or agent.has_meta(&"net_fog"):
			continue
		var home: Variant = _agent_buildings.get(agent)
		if home is Entry:
			held[home] = true
		var annex: Variant = _agent_annex.get(agent)
		if annex is Dictionary and (annex as Dictionary).get("peer") is Entry:
			held[(annex as Dictionary)["peer"]] = true
		var going: Variant = _walk_transits.get(agent)
		if going is Dictionary and (going as Dictionary).get("entry") is Entry:
			held[(going as Dictionary)["entry"]] = true
	for entry: Entry in occupied_now.keys():
		if not held.has(entry):
			occupied_now.erase(entry)


## Steht die Figur für den lokalen Spieler gerade im Versus-Nebel (Meta net_fog, match_versus/replication_client)? Nur hinter sides_fog.
static func _vs_fog(walker) -> bool:
	return walker != null and is_instance_valid(walker) and (walker as Object).has_meta(&"net_fog")
