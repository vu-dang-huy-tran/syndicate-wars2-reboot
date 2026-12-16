extends RefCounted
## interior_kit.gd – Baukasten für eingerichtete Etagen (Baustelle A der Hochhaus-Innenräume).
## Der alte Innenraum war ein leerer Kasten mit drei Kisten. Hier bekommt jede Etage eine NUTZUNG
## (office, flat, lab, storage, bar, shop, klinik, verkauf, club, server), einen mit ein bis zwei Trennwänden
## geteilten Grundriss und eine Einrichtung, an der man von oben sofort erkennt, was für ein Ort das ist.
##
## Der Baukasten kennt weder Entry noch building_interiors: build() liefert ein Node3D (lokal, Ursprung in der
## Mitte der Etage auf Fußboden-Oberkante) und BESCHREIBT es – begehbare Rechtecke ("rooms"), Durchgänge
## ("links") und Trennwände, die eine Kollision brauchen ("walls"). Der Aufrufer hängt den Knoten ein und
## baut daraus Navigation und Kollision.
##
## Determinismus: Es wird ausschließlich aus dem übergebenen rng gewürfelt. Der Aufrufer seedet ihn aus
## Gebäudeposition und Etage, dieselbe Etage sieht also bei jedem Betreten gleich aus.
##
## Kosten je Etage (MeshInstance3D einschließlich Hülle, gemessen im Autoload-Test über 103 Etagen von 3,5 bis
## 53 m Grundriss, Etagen 0 und 1, nach dem Umbau auf dichte Einrichtung – Mittel je Nutzung / Meshes je m² /
## größte gemessene Etage). Davor lagen alle Nutzungen zwischen 0,01 und 0,7 Meshes je m²; eine 53-m-Serverhalle
## hatte 35 Meshes, eine 575-m²-Klinik 45 – "fast leer":
##   office  Viererblöcke im Raster, Lobby, Besprechung, Teeküche, Archiv:      865 / 0,60 / 1655 (2809 m²)
##   flat    Wohnküche, Schlafzimmer, Bad, Wohnzellen, Loft, Schlafsaal:        488 / 0,69 / 1652
##   lab     Tankreihe, Abzüge, Arbeitstische im Raster, Kühlschränke:          695 / 0,71 / 1650
##   storage Regalgassen, Paletten, Gitterboxen, Stapler, Förderband:            50 / 0,86 /  112 (nur kleine Lager)
##   bar     Tresen mit Rückbuffet, Nischenreihe, Bühne, Billard, Automaten:     37 / 1,15 /   78
##   shop    Theke, Gondelraster, Wandregale, Vitrinen, Pylonen:                 49 / 0,82 /   95
##   klinik  Wartehalle, Stationen mit Bettenreihen, OP, Apotheke:              352 / 0,82 / 1190
##   verkauf Gondelmodule im Raster, Kassenreihe, Umkleiden, Rolltreppe:       1510 / 0,54 / 1654 (alle 2809 m²)
##   club    Bühne, Podeste, Tanzfläche mit Traverse, VIP, Nischen, Garderobe:   28 / 0,82 /   44
##   server  Rackreihen im Raster, Klimaschränke, Leitstand, USV, Patchfeld:   1650 / 0,59 / 1651 (alle 2809 m²)
## Bauzeit (nur build(), ohne Aufzug, Navigation und Kollision des Aufrufers): 1,3 bis 12 ms im Mittel je
## Nutzung, Maximum 23,9 ms (Verkaufshalle 53 x 53 m, Etage 1) – unter den 25 ms, die eine beim Betreten
## gebaute Säule aus acht Etagen ohne sichtbaren Hakler verträgt. Wohnungen unter 100 m² haben mindestens
## 50 Meshes. Zielmarke war 1 Mesh je 1,5 m² ab 100 m²: Alles bis 1800 m² erreicht sie, die 53-m-Hallen
## (2809 m²) bleiben durch MESH_BUDGET bei 0,5 bis 0,6 – die volle Dichte wären dort 1900 Meshes und 28 ms.
## ZONENPLANER (interior_zones.gd, nach "so viele tische? überleg dir mal was! mehr varianz" und "hologramme auch
## im innenraum, cyberpunk überall"): Die Tabelle oben gilt nur noch für KLEINE Räume. Jede Zelle ab ZONED_AREA
## (120 m², mindestens 6 m breit) schneidet der Planer in Zonen mit Themen aus interior_vignettes_work.gd und
## interior_vignettes_life.gd; hier bleiben Lobby, Kassenreihe, Ladentheke, Garderobe und Leitstand. Gemessen im
## selben Autoload-Test (zehn Nutzungen, je vier Seeds, Etagen 0 und 1, dazu 20 echte Etagen):
##   53 x 53 m  12 bis 26 Zonen, mindestens 8 verschiedene Themen, größtes Thema höchstens 21 % der Etagenfläche
##   20 x 26 m  im Erdgeschoss mindestens 4 Zonen und 4 Themen, größtes Thema höchstens 29 %
##    9 x 12 m  keine Gassen: die Räume bleiben klassisch ODER werden THEMENRÄUME (_themed_room, je Raum gewürfelt:
##              EINE Zone mit einem Thema, klassisch aufgefüllt) – dazu in jedem Fall kleine Holo-Stücke (_holo_rooms)
## Der Planer selbst (Plan, Farbfelder, Kanten, drei Holo-Features) kostet in einer 53-m-Halle rund 120 bis 160
## Meshes und 3 bis 4 ms. build() insgesamt: 18 bis 30 ms in den 53-m-Hallen (1100 bis 1650 Meshes) – vorher 17 bis 23 ms, mit dem
## Ausreißer Laden 53 x 53 m bei 50 ms (120 Gondeln plus Inselsuchen), den es so nicht mehr gibt.
## ZWEITE RUNDE ("cyberpunk überall" war nicht erfüllt: 53 % der Häuser der Stadt haben unter 120 m² Etage und hatten
## kein einziges Hologramm; kleine Etagen von Büro, Labor, Serverraum ergaben bei zwei von drei Seeds dasselbe
## Inventar): JEDE Etage bekommt Hologramme (_holo_rooms: kleine Holo-Stücke in bis zu vier Räume, große Features
## weiter über den Planer), kleine Räume werden zu 60 % Themenräume, die Restfüllungen steigen gewürfelt in ihre
## Reihenfolge ein, Besprechung und Teeküche tauschen die Plätze. Gemessen (Stichprobe 80 Häuser, 146 Etagen):
## 0 Etagen ohne Hologramm (vorher 69), 88 mit Zonen (vorher 47); 9 x 12 m über 10 Seeds: 10 verschiedene Inventare
## je Nutzung (vorher Büro 6, Klinik 8). Dazu: Hauptgasse vorab gesperrt, solange Kassenreihe, Theke, Garderobe oder
## Leitstand gestellt werden (_guard_lane), Nebengassen weichen stehenden Stücken aus, Eck-Nachbarn gleicher Themen
## sind eine weiche Regel des Planers (0 Fälle in 50 gemessenen Hallen, vorher 23).
## MITTELFLUR: Die 9 bis 21 der Hülle gelten für einen Schnitt, ein T oder ein Kreuz. Das Layout "flur"
## (Klinik, ein Viertel der Wohnetagen) liegt DARÜBER und ist der mit Abstand teuerste Grundriss: zwei
## Flurwände mit je bis zu WARD_ROOMS_MAX Türlücken (= 4 Stücke) plus 2 * (WARD_ROOMS_MAX - 1) = 4 Querwände
## mit je 2 Stücken sind 16 Wandstücke, und weil jedes Stück seine Leuchtkante mitbringt, 32 Meshes allein
## für die Trennwände (dazu Boden und Außenwände). Deshalb hängt WARD_ROOMS_MAX an dieser Zeile: Jedes
## Zimmer mehr je Flurseite kostet zwei Querwände und zwei Flurstücke, also rund 12 Meshes.
## AREA_PER_ITEM, MAX_EXTRA und die BIG-Werte speisen nur noch Floor.extra_for(), das für Aufrufer erhalten
## bleibt; die Einrichtung selbst skaliert seit dem Umbau über Floor.raster/wall_run (so viele Blöcke, wie in
## die Zelle passen) und MESH_BUDGET (siehe EINRICHTUNG). Alle Meshes kommen aus MeshFactory (geteilt), alle
## Materialien aus der MaterialLibrary (geteilt), Möbel werfen keine Schatten, höchstens zwei echte Lichter je
## Etage – der Rest ist Selbstleuchten.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const InteriorFloors = preload("res://scripts/world/interior_floors.gd")  # nur window_band (Fensterfront)
## Zonenplaner für große Zellen (siehe ZONENPLANER weiter unten). Er lädt die beiden Vignetten-Dateien vor;
## KEINE davon darf diese Datei vorladen – ein Ring aus preload() ist ein Parse-Fehler. Die Floor geht deshalb
## untypisiert hinüber.
const InteriorZones = preload("res://scripts/world/interior_zones.gd")
## KELLER: Heizraum und Generatorhalle des Kellerlagers kommen als Szene aus dem Themenkatalog (_furnish_cellar). Die Datei lädt
## diese hier nicht vor – kein Ring (dieselbe Datei, die InteriorZones ohnehin vorlädt).
const VignettesWork = preload("res://scripts/world/interior_vignettes_work.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
## Detailpass (nur für die Übergabe der CYBER-LAB-Etagen, siehe _furnish_cyberlab / InteriorDetail.mark_floor). Er lädt
## diese Datei nicht vor – kein Ring.
const InteriorDetail = preload("res://scripts/world/interior_detail.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
## Präparattanks des CYBER LABS (siehe LAB_TANKS_*). Die Datei lädt diese hier nicht vor – kein Ring.
const SpecimenTanks = preload("res://scripts/world/specimen_tanks.gd")
## HÄNGEBAHN über den Tankreihen (siehe _lab_tank_rows): plant und baut die Träger; die Datei lädt diese hier nicht vor – kein Ring.
const LabConveyor = preload("res://scripts/world/lab_conveyor.gd")
## FERTIGUNGSSTRASSE des CYBER LABS (siehe LAB_LINE_*): baut und fährt das Fließband; die Datei lädt diese hier nicht vor – kein Ring.
const CyborgLine = preload("res://scripts/world/cyborg_line.gd")
## PROGRAMMCODE auf den Laborschirmen (siehe _lab_code_screens). Die Datei lädt diese hier nicht vor – kein Ring.
const CodeScreen = preload("res://scripts/world/code_screen.gd")
## DAMPF über den Töpfen der NUDELBAR (siehe _noodle_steam): das geteilte Fahnen-Material der Pausen. Die Datei lädt diese hier nicht
## vor – kein Ring.
const BreakProps = preload("res://scripts/characters/break_props.gd")
## BODENSHADER der Etagen (shaders/interior_floor.gdshader): Fliesen, Dielen, Estrich oder Teppichfliesen je
## Nutzung, dazu Randstaub und Laufspur je Etage. Material je Nutzung in Floor._floor_material, Plattenmaße
## und Türpunkt als Instanz-Parameter in _build_shell.
const FLOOR_SHADER := preload("res://shaders/interior_floor.gdshader")

## Die ersten sechs sind die allgemeinen Nutzungen (use_for würfelt sie ohne Bautyp), die letzten vier gehören
## zu einem bestimmten Bautyp und kommen nur über use_for(..., type_key) herein.
const USES := ["office", "flat", "lab", "storage", "bar", "shop", "klinik", "verkauf", "club", "server"]
## Welche Nutzungen in welchem Bautyp stecken (use_for). Der ERSTE Eintrag ist das Erdgeschoss und zugleich
## das, was den Bau ausmacht; Mehrfachnennung = höheres Gewicht in den Obergeschossen (dasselbe Verfahren wie
## bei den Fassadenlisten der Viertel). Unbekannte Schlüssel fallen auf die alte Verteilung zurück.
## ACHTUNG, DOPPELTE WAHRHEIT: building_types.gd führt je Typ eine eigene "uses"-Liste, und diese hier
## ÜBERSTIMMT sie (building_interiors ruft nur InteriorKit.use_for). Das ist Absicht und kein Versehen:
## Die Datendatei kennt die vier neuen Nutzungen klinik/verkauf/club/server noch nicht – sie schickt die
## Klinik in "lab" und die Datenfestung in "lab/office/storage". Würde man hier auf
## BuildingTypes.spec(key)["uses"] umstellen, verschwänden alle vier Innenräume wieder aus dem Spiel.
## Richtig aufgelöst wird das erst, wenn die Listen in building_types.gd nachgezogen sind; dann ist diese
## Tabelle ersatzlos zu streichen und use_for holt sich die Liste dort (spec() findet BIG und SMALL).
const TYPE_USES := {
	"kaufhaus": ["verkauf", "verkauf", "verkauf", "storage"],
	"klinik": ["klinik", "klinik", "lab", "office"],
	"datenfestung": ["server", "server", "lab"],
	"wohnsilo": ["flat", "flat", "flat", "storage"],
	"turm": ["office", "office", "flat", "lab"],
	"stripclub": ["club", "club", "bar"],
	"ripperdoc": ["klinik", "klinik", "lab"],
	## CYBER LAB (Nutzer 2026-10-12: großes Labor mit genau zwei Etagen): unten die Klinik (Personal, OP-Röhre, Behandlungs-
	## stühle – die Szene "klinik_ripper" mit Werkzeugarmen und Kunstgliedern gehört dorthin), oben meist das Labor.
	"cyberlab": ["klinik", "lab", "lab"],
	"arkade": ["shop", "shop", "bar"],
	"nudelbar": ["bar"],
	"armoury": ["shop", "storage"],
	"pfandhaus": ["shop", "shop", "storage"],
}

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const SIDES_2D := [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]

const CUTAWAY_WALL_HEIGHT := Config.RAIL_HEIGHT  # Schnittkante der Wände (eine Zahl für Wand, Fenster und Brüstung)
## Leuchtkante der AUSSENwände und Fensterfronten. Sie lag bei 2,5 über der Glow-Schwelle 1,6 – zusammen
## mit den Zonenleisten, Monitoren und LEDs war das Hellste jeder Etage ein Netz aus Linien, der Grundriss
## las sich als cyanfarbener Schaltplan. 1,4 bleibt eine klar lesbare helle Kante, blüht aber nicht mehr.
## TRENNWÄNDE bekommen seitdem gar keine Leuchtkante mehr, sondern eine helle Deckkante (palette["cap"]).
const EDGE_ENERGY := 1.0
## Breite der Leuchtkante QUER zur Wand. Sie lag bisher auf der vollen Wanddicke (0,3 m) und war damit aus
## der Spielkamera ein 20 Punkte breites Leuchtband um die ganze Etage – in einem kleinen Labor mit grünem
## Neon das dominierende Element des Bildes. Als schmale Leiste auf der Wandkrone bleibt sie die Linie, die
## den Grundriss von oben lesbar macht, ohne die Fläche zu sein.
const EDGE_WIDTH := 0.14
const FLOOR_THICKNESS := 0.06
## UNTERBAU einer Obergeschoss-Etage (siehe _build_shell): Ohne ihn schwebt die gezeigte Etage wie ein
## Servierbrett – neben der Bodenkante sah man direkt auf die Straße 6 bis 12 m tiefer.
const SKIRT_HEIGHT := 1.0
const SKIRT_COLOR := Color(0.10, 0.10, 0.13)
## Oberkante des Fußbodens über der Etagenhöhe. Bei 0 lag der Boden des Erdgeschosses genau in der Gehwegplatte
## (Z-Fighting: bei Zoom 20 schimmerten Pflaster und Pfützen fleckig durch die Einrichtung). Teppiche, Gitter und
## Tanzfläche liegen knapp darüber.
const FLOOR_TOP := 0.03
## GESIMS an der Wandkrone (Config.INTERIOR_SOFFIT). Die aufgeschnittene Etage zeigt 1,1 m Wand, davon 6 cm
## Leuchtleiste – der Rest war eine glatte Fläche in einer Farbe. Die Lippe gibt ihr eine waagerechte Kante,
## fängt das Licht der Strahler und liest sich als Deckenansatz. 22 cm sind aus 50 Grad Kameraneigung ein
## knapper Meter Versatz zur Kamera hin: eine Linie am Wandfuß, kein Dach über dem Raum.
const SOFFIT_HEIGHT := 0.09
## BODENZONEN (Config.INTERIOR_FLOOR_ZONES): Teppichinsel, Laufweg, Warnstreifen, Schmutzfahne.
## Höhen gestaffelt, damit nichts mit dem Fußboden oder untereinander flimmert.
const ZONE_GRIME_Y := FLOOR_TOP + 0.004
const ZONE_PAINT_Y := FLOOR_TOP + 0.008
const ZONE_RUG_Y := FLOOR_TOP + 0.014
const ZONE_MAX := 4                  # höchstens so viele Zonen je Etage (Mesh-Budget)
## TÜRPFOSTEN (Paket C): Die Türlücke war ein Loch in der Wand – innen wie außen kein Rahmen, kein Sturz,
## keine Kante. Zwei Pfosten mit Leuchtstreifen machen daraus einen Eingang.
const DOOR_POST := 0.18
const DOOR_POST_GLOW := 0.05
## Längste waagerechte Kante, die EIN Festeinbau haben darf (siehe wrap_fixture): zwei Geländerfelder.
## combat/props.gd baut seinen Trefferzylinder aus der halben Diagonale der Stellfläche, hier also
## höchstens 1,8 m Radius – dieselbe Größenordnung wie ein großes Möbelstück. Längeres bleibt
## unangemeldet: Eine 53-m-Fensterbank oder eine 50-m-Deckenschiene als EIN Objekt hätte einen Zylinder
## über die halbe Etage, und jeder Schuss darin schlüge sofort vor den Füßen ein.
const FIXTURE_SPAN_MAX := 2.0 * Config.RAIL_POST_SPACING
const ROOM_INSET := Config.WALL_THICKNESS + 0.2   # Abstand der begehbaren Rechtecke von jeder Wandfläche
const LINK_OVERLAP := 0.25           # so weit ragt ein Durchgang in die beiden Räume hinein
const INNER_DOOR_WIDTH := 2.4        # Türlücke in Trennwänden (breiter als die Außentür: Navigation bleibt bequem)
const MIN_ROOM_SPAN := 3.2           # kleinste Raumbreite zwischen zwei Wandflächen
const SPLIT_MIN_FOOTPRINT := 8.0     # kleinere Grundrisse bekommen keine Trennwand (eine Kammer sähe albern aus)
const CORRIDOR_WIDTH := 2.6          # Flur einer Wohnung zwischen zwei Trennwänden (breiter als der Türvorplatz)
## Mittelflur ("flur"): angestrebte Zimmertiefe entlang des Flurs. 5 m gibt ein Krankenzimmer mit zwei Betten
## nebeneinander; bei 4 m blieb neben dem Bett kein Gang, bei 7 m standen zwei Zimmer je Etage herum.
const WARD_ROOM_RUN := 5.0
## Zimmer je Flurseite. Bei 4 wuchs der Grundriss auf 22 Wandstücke = 44 Meshes und sprengte damit die
## Kostenzeile im Dateikopf (Hülle 9 bis 21) um mehr als das Doppelte – und mehr als sechs Türen machen aus
## der Etage ohnehin ein Labyrinth. 3 nimmt je Etage zwei Querwände und zwei Flurstücke heraus; die FORM
## (Mittelflur, Zimmerreihen links und rechts) bleibt dieselbe, die Zimmer werden nur eine Spur größer.
const WARD_ROOMS_MAX := 3
const LIFT_CLEARANCE := 0.6          # so viel Luft bleibt um den Aufzugsschacht
const DOOR_APPROACH := 1.8           # so tief bleibt es vor einer Tür frei
const MIN_PIECE := 0.6               # schmalere Reststücke der Navigation um den Aufzug werden verworfen
const LIGHT_HEIGHT := 2.6
const MAX_LIGHTS := 2
## Rundumlicht je Zelle. Es war mit 2,6 und 15 m Reichweite das eigentliche HAUPTLICHT der Etage – eine
## breite, schattenlose Scheibe gleichmäßiger Helligkeit, in der die Deckenstrahler von building_interiors
## untergingen (genau das Flutlicht, das die Strahler ersetzen sollten). Jetzt ist es ein Fülllicht:
## halb so hell, halbe Reichweite. Das Licht der Etage kommt aus den Strahlern.
const LIGHT_ENERGY := 1.3
const LIGHT_RANGE_PAD := 3.0         # Reichweite = Zellendiagonale + das hier
## OBERGRENZE der Reichweite. Vorher war sie Zellendiagonale + 3 m: In einer 53-m-Halle leuchtete EINE
## Lampe 78 m weit und damit durch die ganze Etage - daher der gleichmaessig helle Boden, ueber den sich
## der Spieler beschwert hat. Mit 15 m bleibt ein Lichtkreis, der Rest gehoert den Deckenstrahlern.
const LIGHT_RANGE_MAX := 8.0
## Wie die Deckenstrahler folgen auch die Raumlampen dem VIERTEL: Farbe und Helligkeit ziehen dorthin,
## damit eine Etage im Rotlicht nicht in Buero-Cyan schwimmt (siehe building_interiors.FLOOR_LIGHT_DISTRICT).
const DISTRICT_ROOM_LIGHT := {
	"vergnuegen": {"tint": Color(1.0, 0.22, 0.6), "mix": 0.85, "energy": 0.5},
	"slums":      {"tint": Color(0.8, 1.0, 0.62), "mix": 0.5, "energy": 0.7},
	"industrie":  {"tint": Color(1.0, 0.7, 0.32), "mix": 0.6, "energy": 0.8},
	"finanz":     {"tint": Color(0.78, 0.9, 1.0), "mix": 0.5, "energy": 0.95},
	"regierung":  {"tint": Color(0.82, 0.9, 1.0), "mix": 0.45, "energy": 0.95},
	"tempel":     {"tint": Color(1.0, 0.82, 0.45), "mix": 0.6, "energy": 0.7},
	"wohnen":     {"tint": Color(1.0, 0.8, 0.55), "mix": 0.45, "energy": 0.85},
	"sport":      {"tint": Color(0.9, 1.0, 0.85), "mix": 0.3, "energy": 1.0},
	"zentrum":    {"tint": Color(1.0, 0.88, 0.75), "mix": 0.25, "energy": 0.95},
}
const PLACE_TRIES := 6               # Versuche, einen freien Stellplatz zu würfeln
## Möbelmenge wächst mit der Fläche: je AREA_PER_ITEM m² ein weiteres Stück (Schreibtischreihe, Regal, Palette,
## Nische ...), bis MAX_EXTRA. Seit dem 53-x-53-m-Blockraster sind die Grundstücke gut doppelt so groß wie
## früher: eine Etage hat 200 bis 400 m² statt 60 bis 240. Mit 22 m² je Stück und Deckel 5 stand in einem
## 300-m²-Saal viermal dieselbe Grundausstattung und sonst nichts – 16 m² und Deckel 7 füllen ihn (300 / 16 = 18,
## gedeckelt auf 7 zusätzliche Stücke je ZELLE, und große Etagen haben mehrere Zellen).
const AREA_PER_ITEM := 16.0
const MAX_EXTRA := 7
## HALLEN. Der Deckel MAX_EXTRA war für Zimmer gedacht; mit dem 66-m-Blockraster gibt es Erdgeschosse von
## 2800 m², und sieben Zusatzstücke darin sind eine leere Lagerhalle (gemessen: 53 bis 110 Meshes auf
## 53 x 53 m). Ab BIG_ROOM_AREA wächst die Menge weiter, aber flacher (AREA_PER_ITEM_BIG), bis MAX_EXTRA_BIG.
## Die Suche nach freien Stellplätzen (at_wall/island) läuft je Stück über den ganzen Raum – das ist die
## Grenze nach oben, nicht die Draw Calls.
const BIG_ROOM_AREA := 150.0
const AREA_PER_ITEM_BIG := 50.0
const MAX_EXTRA_BIG := 30

## ==============================================================================
##  CYBER LAB (Nutzer 2026-10-13: „Im Labor sind viel zu viele Möbel“)
## ==============================================================================
## Die Etagen des großen Labors (building_types BIG "cyberlab", Nutzungen klinik/lab aus TYPE_USES) bekommen eine EIGENE,
## lockere Einrichtung (_furnish_cyberlab) statt Klinik-Saal bzw. Laborraster samt Zonenplaner. Gemessen vorher (Testkarte
## cyber_lab_test.json, 20 x 16 m): 28 bis 46 Möbelstücke und 200 bis 250 Möbel-Meshes je Etage, dazu 13 bis 15 Gruppen
## Kleinkram; im 43,5 x 35 m großen Labor der Stadt 186 Stücke unten, 139 oben. Und genau in der Hallenmitte – wohin die
## OP-Röhre den Agenten damals gleiten ließ (surgery_tube.gd) – standen Betten, Tische und Tanks.
## Ziel und Aufbau: etwa EIN DRITTEL der Dichte (LAB_PIECE_DENSITY), und was steht, liest sich:
##   - OP-FELD je Halle: die freie Mitte (_lab_bays, nach der früheren Platzsuche der Röhre), LAB_BAY_RADIUS rundherum bleibt
##     leer, am Boden ein Leuchtring. SEIT „KEINE FAHRT“ (surgery_tube.gd, Nutzer 2026-10-13: „Die Röhre soll sich NICHT MEHR
##     zur Mitte bewegen“) fährt die Röhre nicht mehr hin – sie kommt dort herab, wo der Agent betäubt wird. Das Feld ist der
##     freie Behandlungsplatz, an den man ihn dafür stellt: Platz für die breite Röhre und das OP-Team (surgery_crew.gd).
##     Flure und schmale Raumstreifen bekommen keins (LAB_BAY_MIN_HALF – Integration 2026-10-13).
##   - Gehwege von jeder Tür, vom Aufzug und von jeder Türlücke der Trennwände zum OP-Feld (LAB_LANE breit) bleiben frei.
##   - 2 bis 4 BEHANDLUNGSPLÄTZE je Etage an den Wänden: OP-Stuhl mit Werkzeugarm und Konsole daneben, Bodenfeld darunter.
##   - Regale, Schränke, Tanks und Konsolen an den Wänden, gleichmäßig verteilt (_lab_walls) – die Mitte bleibt offen.
##   - Erdgeschoss: Empfang und Wartebank an der Tür. Große Hallen: wenige Inseln im weiten Raster (Liegekapseln,
##     Diagnosetische, Tanks, Laborbänke) mit mehreren Metern Gang dazwischen.
##   - BILDSCHIRME (Behandlungsplatz, Wandkonsole, Empfang, Laborbank) zeigen scrollenden PROGRAMMCODE (_lab_code_screens,
##     code_screen.gd; Nutzer 2026-10-13: „Man sieht Bildschirme im Labor mit Programm Code. Was scrollt“) – nur Material.
## ANDERE HÄUSER BLEIBEN BITGLEICH: Der Zweig hängt nur am Bautyp, und die Laboreinrichtung würfelt aus einem EIGENEN Würfel
## (rng.seed + LAB_SEED_SALT). Grundriss, Trennwände und Palette entstehen wie bisher aus dem Würfel der Etage.
## Woher build() den Bautyp kennt: building_interiors ruft für jede Etage erst use_for(..., type_key) und gleich danach
## build() mit DEMSELBEN rng – use_for merkt sich Typ und Seed (_hint_*), build() übernimmt ihn nur bei gleichem Seed.
## Zentralen einer Fraktion fragen use_for nicht; ihr Seed ist ein anderer, der Merker greift dort also nie. Wer build()
## direkt aufruft, kann den Typ auch als letzten Parameter übergeben.
const LAB_TYPE := "cyberlab"          # = CyberLabs.TYPE_KEY (die Regeldatei wird hier bewusst nicht vorgeladen, wie block_builder)
const LAB_SEED_SALT := 7741           # eigener Würfel der Laboreinrichtung
## Möbelstücke je m² Etagenfläche (vorher 0,12 bis 0,18 im Labor) – Behandlungsplätze zählen mit zwei Stücken
const LAB_PIECE_DENSITY := 0.045
const LAB_PIECES_MIN := 9
## OP-FELD: so weit bleibt es um die Stelle der Röhre frei (Röhre ~1,05 m, OP-Team bis ~1,95 m plus Körper)
const LAB_BAY_RADIUS := 2.6
## Zwei Rechtecke decken den Kreis (Kreuzarm-Halbmaß ≥ Radius / √2 = 1,84 – siehe _lab_bay_rects)
const LAB_BAY_ARM := 2.0
## Platzsuche der Röhre nachgerechnet (surgery_tube._plan_station): Gehäuserand im Raum = HOUSING_R (RADIUS + 0,1) +
## STATION_WALL 0,12 - ROOM_WALL_GAP 0,5 bei RADIUS 1,05; Raumstücke, die sich auf ROOM_JOIN nähern, sind eine Halle;
## Suchraster STATION_STEP. Weicht die Röhre um ein paar Dezimeter ab, liegt sie trotzdem weit im freien Feld.
const LAB_TUBE_RIM := 0.77
## Mindestens so viel Halle rundherum, sonst kein OP-Feld (Integration 2026-10-13): Gemessen lagen 7,6 % der Felder in Fluren
## bzw. 1,6 bis 2,4 m schmalen Raumstreifen (Klinik-Obergeschoss mit Mittelflur) – dort räumte die Sperrfläche (2 x LAB_BAY_RADIUS)
## auch Möbel der Nachbarräume durch die Wand ab. Seit die Röhre nicht mehr fährt, muss die Suche ihre nicht mehr nachrechnen.
const LAB_BAY_MIN_HALF := 1.5
const LAB_HALL_JOIN := 0.15
const LAB_BAY_STEP := 0.5
const LAB_BAY_RIM_PROBES := 16
const LAB_LANE := 2.4                 # Gehweg Tür/Aufzug/Türlücke -> OP-Feld
## Behandlungsplätze je Etage nach Fläche (unter 450 m² zwei, unter 1000 m² drei, sonst vier)
const LAB_STATION_AREAS := [450.0, 1000.0]
const LAB_STATION_SPOT := Vector2(2.6, 2.2)   # Stellplatz an der Wand: Stuhl, Werkzeugarm, Konsole
## Inseln erst in Hallen über LAB_ISLAND_HALL m² (kleinere bleiben bis auf die Wände frei), Stellplatz und Mindestgang
const LAB_ISLAND_HALL := 450.0
const LAB_ISLAND_SPOT := Vector2(1.2, 2.3)
const LAB_ISLAND_AISLE := 3.0
## Anteil der Stücke an den Wänden in großen Etagen (der Rest geht an die Inseln); kleine Etagen stellen alles an die Wand
const LAB_WALL_SHARE := 0.55
const LAB_WALL_PITCH_MIN := 3.0
const LAB_WALL_PITCH_MAX := 12.0
## Behandlungsstuhl (Maße wie die Szene klinik_ripper in interior_vignettes_life.gd)
const LAB_CHAIR_BASE := Vector3(0.5, 0.4, 1.1)
const LAB_CHAIR_SEAT := Vector3(0.62, 0.14, 1.05)
const LAB_CHAIR_BACK := Vector3(0.62, 0.85, 0.14)
const LAB_CHAIR_ARMREST := Vector3(0.1, 0.08, 0.7)
const LAB_CHAIR_STRIP := Vector3(0.04, 0.03, 0.6)
const LAB_TOOL_BEAM := Vector3(0.62, 0.06, 0.06)
const LAB_TOOL_HEAD := Vector3(0.22, 0.3, 0.22)
const LAB_CONSOLE := Vector3(0.7, 1.05, 0.5)
const LAB_CONSOLE_SCREEN := Vector3(0.6, 0.38, 0.04)
const LAB_PARTS_BOARD := Vector3(1.9, 1.9, 0.08)
const LAB_PARTS_LIGHT := Vector3(1.9, 0.12, 0.06)
const LAB_PARTS_BASE := Vector3(1.9, 0.5, 0.4)
const LAB_POD := Vector3(0.9, 0.45, 2.1)
const LAB_POD_LID := Vector3(0.8, 0.12, 1.9)
const LAB_SLAB := Vector3(0.75, 0.9, 2.0)      # Laborbank längs im Inselplatz
const LAB_RACK_STRIP := Vector3(0.56, 0.05, 0.02)
## PRÄPARATTANKS (Nutzer 2026-10-13: „Rebuild the cyber lab so that ROBOT BODY PARTS are visible in OTHER EXPERIMENT TUBES“):
## klare Schautanks mit je einem schwebenden Roboterteil (scripts/world/specimen_tanks.gd), LAB_TANKS_MIN bis LAB_TANKS_MAX je
## Etage in Reihen zu zwei oder drei an den Wänden (_lab_tank_rows). Sie ERSETZEN Wandstücke – die Stückzahl der Etage bleibt,
## wie sie war („Im Labor sind viel zu viele Möbel“) –, und die alten Leuchtsäulen „tank“ stehen in keiner Reihenfolge mehr:
## Neben einem klaren Tank mit Arm darin sähe eine grüne Säule mit dunkler Kugel nach Platzhalter aus.
## HÄNGEBAHN (Nutzer 2026-10-13: „Tubes are also sometimes driven up into the ceiling and lowered somewhere else. It should look
## like a FACTORY“): Jede Reihe hat ein DOCK mehr, als sie Kapseln trägt (bei vier Docks manchmal zwei leere), und darüber läuft
## ein Deckenträger mit Laufkatze, die Kapseln von Dock zu Dock umsetzt (lab_conveyor.gd). LAB_TANKS_* zählt die Kapseln.
const LAB_TANKS_MIN := 3
const LAB_TANKS_MAX := 5
const LAB_TANK_GAP := 0.2     # Luft zwischen zwei Tanks einer Reihe (is_free hält 10 cm Abstand zu jeder Sperrfläche)
const LAB_TANK_STEP := 0.5    # Suchraster der Reihe entlang der Wand (von der Wandmitte nach außen)
const LAB_TANK_CLINIC_TINT := Color(0.25, 0.95, 0.8)   # die Klinik hat kein Neon (pick_palette) – ihre Lösung ist türkis
## TÜREN DES LABORS (siehe _lab_door_keep): Türspur der Etagennavigation wie building_interiors._door_lanes (DOOR_LANE_DEPTH,
## NAV_INSET, DOOR_CORRIDOR – hier abgeschrieben, diese Datei lädt building_interiors nicht vor) und ein Zuschlag um die Spur
const LAB_DOOR_LANE_DEPTH := 3.0
const LAB_DOOR_NAV_INSET := 0.5
const LAB_DOOR_CORRIDOR := (Config.DOOR_WIDTH + 0.8) / 2.0 - LAB_DOOR_NAV_INSET
const LAB_DOOR_LANE_PAD := 0.2
## FERTIGUNGSSTRASSE (scripts/world/cyborg_line.gd, Nutzer 2026-10-21: „cyber lab, muss vielmehr wie ein fabrik und labor sein. da
## müssen fließband und maschiene müssen arbeiten, wie bei einem auto werk nur für cyborgs“): Jede Etage des Labors, in der sie Platz
## hat, bekommt VOR allem anderen (gleich nach OP-Feldern und Gehwegen) eine Montagelinie an eine Wand – 6 Stationen (16 m), sonst 5
## (13,3 m), sonst 4 (10,8 m), zuerst an Wänden, die die Kamera von vorn sieht (wie die Tankreihen). Der Streifen (CyborgLine.DEPTH
## tief) und ein Gehweg davor (LAB_LINE_AISLE) werden gesperrt; dahinter muss die Halle noch LAB_LINE_HALL tief sein, an den Enden
## bleiben LAB_LINE_END frei. Je Station zwei Möbelstücke (Wandseite, Bandseite) – sie zählen als EIN Stück gegen die Stückzahl der
## Etage („Im Labor stehen viel zu viele Möbel“): Behandlungsplätze und Tanks kommen wie bisher, Wandstücke und Inseln nehmen den Rest.
## KEIN Wurf: Die Suche läuft fest (Stationszahl, Wandseite, Zelle, Lage von der Wandmitte nach außen) – der Laborwürfel bleibt für
## alles Folgende, wie er war, nur eben mit einer belegten Wand.
const LAB_LINE_AISLE := 1.2
const LAB_LINE_HALL := 2.0
const LAB_LINE_END := 0.6
## ==============================================================================
##  NOODLE BAR (Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins
##  Labor.“ – „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“)
## ==============================================================================
## Das Erdgeschoss der Nudelbar (building_types SMALL "nudelbar", 3,5 bis 5,5 m Grundriss, Nutzung "bar") bekam bis hierher die
## Einrichtung einer großen Bar (_furnish_bar): Ein 3-m-Tresen passte fast nie, übrig blieben Nische, Automat oder Pflanze – KEIN
## Platz zum Essen. Wer Pause macht (scripts/world/breaks.gd), sitzt aber genau hier. Darum eine eigene, kleine Einrichtung
## (_furnish_nudelbar), nur für das Erdgeschoss dieses Typs:
##   - NUDELTRESEN an der Wand mit der längsten freien Strecke (die der Tür gegenüber bevorzugt): Kochzeile an der Wand (Herd,
##     Töpfe und Wok auf glimmenden Platten, darüber Dampf – break_wisp.gdshader), davor der Tresen mit überstehender Platte,
##     rotem Frontpaneel und warmem Licht unter der Kante. Darüber als Hologramm die Speisekarte und zwei Lampions (ghost: Sie
##     heben die Oberkante nicht und schweben im Schnitt wie jede Holo-Anzeige). Schwer: Kollision und Aussparung im Netz.
##   - HOCKER davor im Abstand NOODLE_STOOL_PITCH (leicht: umrennbar, das Netz bleibt durchgehend) – je Hocker ein Sitzplatz.
##   - 0 bis 2 STEHTISCHE (leicht) mit je zwei Stehplätzen, wenn noch Platz ist.
##   - Passt kein Tresen (kleiner Laden mit Türen an drei, vier Seiten – die Testkarte hat so einen), eine WANDLEISTE zum Stehen.
## Die Plätze stehen als Meta EAT_SPOTS_META am Wurzelknoten der Etage (lokal, wie "surgery_bays" des Labors):
##   [{"p": Vector2 (Stand-/Sitzpunkt), "face": Vector2 (Blick zum Tresen/Tisch), "seat": bool, "seat_h": float,
##     "rest": Vector3 (Stelle der Schale auf Tresen/Tisch/Leiste, y über dem Boden), "kind": "stool"|"table"|"ledge", "key"}]
## scripts/world/noodle_bars.gd liest sie (NoodleBars.reserve_spot). Türvorplätze und Türspuren der Etagennavigation (wie beim
## Labor: _lab_door_keep) bleiben frei; der Kleinkram des Detailpasses bleibt von Tresen, Hockern und Stehplätzen weg und ist
## halbiert (InteriorDetail.mark_keep). ANDERE HÄUSER BLEIBEN BITGLEICH: Der Zweig hängt am Bautyp (Etage 0) und würfelt aus einem
## EIGENEN Würfel (rng.seed + NOODLE_SEED_SALT); Grundriss, Hülle und Palette entstehen wie bisher.
const NOODLE_TYPE := "nudelbar"          # = NoodleBars.TYPE_KEY (die Regeldatei wird hier bewusst nicht vorgeladen)
const NOODLE_SEED_SALT := 7759
const EAT_SPOTS_META := "eat_spots"
## Tresen (Maße in m; z im Stellplatz: +Z zur Wand)
const NOODLE_HEAVY_DEPTH := 0.88         # Stellfläche: Kochzeile 0,48 + Fuge + Tresenkörper 0,38
const NOODLE_STOVE := Vector2(0.48, 0.9) # Tiefe, Höhe der Kochzeile
const NOODLE_BODY_DEPTH := 0.38
const NOODLE_TOP := Vector2(0.55, 0.05)  # Tiefe (17 cm Überstand für die Knie), Stärke der Platte
const NOODLE_TOP_H := 1.02               # Oberkante der Platte
const NOODLE_COUNTER_MIN := 1.25         # kürzer wäre die Stellfläche unter 1 m² – leicht: umrennbar und nicht aus dem Netz gestanzt
const NOODLE_COUNTER_MAX := 4.25
const NOODLE_COUNTER_SNAP := 0.25        # Längen gerastet: gleiche Maße teilen sich ein Mesh
const NOODLE_POT_PITCH := 0.8
const NOODLE_RUN_STEP := 0.1             # Suchraster der freien Wandstrecke
## Hocker (Sitzhöhe = Oberkante des Polsters)
const NOODLE_STOOL_OUT := 0.47           # Hockermitte vor der Vorderkante des Tresenkörpers (0,22 vor der Netz-Aussparung)
const NOODLE_STOOL_PITCH := 0.64
const NOODLE_STOOL_H := 0.72
const NOODLE_STOOLS_MAX := 6
const NOODLE_REST_REACH := 0.42          # Schale: so weit vor der Hockermitte auf der Platte
## Stehtische (leicht: Stellfläche unter 1 m²)
const NOODLE_TABLE := 0.8
const NOODLE_TABLE_H := 1.05
const NOODLE_TABLE_STAND := 0.62         # Stehplatz vor der Tischmitte
const NOODLE_TABLES_MAX := 2
## Wandleiste (Notlösung ohne Tresen)
const NOODLE_LEDGE := Vector2(0.32, 1.06)
const NOODLE_LEDGE_STAND := 0.58
const NOODLE_LEDGE_MAX := 3.0
## Anteil des Detailpasses (InteriorDetail.mark_keep)
const NOODLE_DETAIL_SHARE := 0.5
## ==============================================================================
##  KELLER UND DURCHGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 1, 2026-10-19)
## ==============================================================================
## KELLEREBENE (build(..., cellar = true), intern Levels.BASEMENT_BASE und +1, Fußboden 3,5 bzw. 6,5 m unter der Hausunterkante):
## Sie wird aufgeschnitten gezeigt wie ein Obergeschoss, hat aber KEINE eigene Hülle – Sockelschürze, Fensterband, Außenwände
## und Haustür entfallen, die Wände bis hinauf zur Straße zeichnet der Liner (underground_kit.basement_liner, RENDER). Trennwände
## (Schnittkante CUTAWAY_WALL_HEIGHT wie oben) und die Einrichtung der Nutzung bleiben. Damit er nach dem Keller einer
## Cyberpunk-Stadt aussieht und nicht nach einem weiteren Büro unter der Erde (der Nutzer findet Subtiles zu schwach):
##   - KNOCHEN vor der Einrichtung (_cellar_bones): Rohrböcke mit dicken Leitungen, Flanschen und Ventilrädern an bis zu zwei
##     Außenwänden, davor eine Natrium-Leuchtleiste am Boden; eine Kabeltrasse mit türkisem Leuchtkanal am Boden; ein
##     Sicherungsschrank; ein Warnstreifen-Rahmen um den Aufzug. Sie stehen ZUERST, sonst fänden sie an den Wänden keinen Platz.
##   - KELLERLAGER (Nutzung "storage", _furnish_cellar): ein Technikraum (Heizraum oder Generatorhalle, Szenen aus
##     interior_vignettes_work.gd) im Hinterraum oder als Streifen gegenüber dem Aufzug, im Rest Regalreihen mit Leuchtbalken
##     obenauf, Paletten und Gitterboxen. Große Hallen gehen mit dem Themenschlüssel "cellar" an den Zonenplaner (_zone_key):
##     Heizraum, Generatoren, Tanklager, dazu Paletten, Gitterboxen, Hochregal und Gefahrgut.
##   - Rauer, dunkler Estrich (eigenes Bodenmaterial "cellar") und Betontrennwände im Kellerlager und -labor. Club, Bar, Klinik
##     und Serverraum behalten ihren Boden – der Club im Keller IST der Club, nur mit Rohren an der Wand.
##   - ABSCHLUSS (_cellar_finish): glänzende Pfützen (sie spiegeln die Leuchtleisten), Ölflecken, Arbeitsleuchten auf Stativen
##     mit Lichtlache.
##   - Kein festes Teil über CELLAR_CEILING (Floor.put drückt Überstände herunter, siehe dort). Echte Lichter einer Kellerebene
##     treffen nur die Sichtebene des Untergrunds und die Figuren (CELLAR_LIGHT_MASK) und reichen höchstens CELLAR_LIGHT_RANGE –
##     sonst leuchteten sie durch die Erde ins Erdgeschoss darüber.
## Gewürfelt wird wie immer nur aus dem rng der Etage; die Ausprägung (Generator oder Heizraum, nur Technik in kleinen Kellern)
## kommt ohne Wurf aus dem Seed (CELLAR_FLAVOUR_SALT). HÄUSER OHNE KELLER BLEIBEN BITGLEICH: Jeder neue Zweig hängt an cellar
## oder an openings, und beide sind bei allen bisherigen Aufrufen leer.
const CELLAR_CEILING := 2.9            # Oberkante fester Teile (B1: bis zur Bodenplatte der Straße bleiben 2,4 bis 3,3 m)
const CELLAR_FLAVOUR_SALT := 9941      # Ausprägung je Keller (per grep frei; die Stadt nutzt 9907 bis 9937)
const CELLAR_STORAGE_SHARE := 0.8      # cellar_use ohne passenden Bautyp: so viele Lager, der Rest Labor
const CELLAR_GENERATOR_SHARE := 0.4    # Technikraum: Generatorhalle statt Heizraum
const CELLAR_PLANT_ONLY := 0.45        # kleiner Keller ohne Platz für Lager UND Technik: so oft ganz Technik
const CELLAR_PLANT_DEPTH := 4.8        # Technikstreifen einer ungeteilten Halle (Kesselreihe, Gang, Pumpen)
const CELLAR_PLANT_MIN_AREA := 12.0    # kleinerer Hinterraum bleibt Lager
const CELLAR_PIPE_RUN := Vector2(3.0, 0.5)    # Rohrbock: Länge an der Wand, Tiefe in den Raum
const CELLAR_PIPE_MAX := 10
const CELLAR_TRAY_RUN := Vector2(4.0, 0.42)   # Kabeltrasse am Boden
const CELLAR_TRAY_MAX := 3
const CELLAR_LAMPS_MAX := 3
const CELLAR_PUDDLES_MAX := 5
const CELLAR_PUDDLE_TRIES := 8         # feste Probelagen je Zelle (nach der Einrichtung ist der freie Boden knapp)
const CELLAR_RACK := 4.0               # Regallänge im Kellerlager (ein Maß: ein Mesh je Teil im Cache)
const CELLAR_SODIUM := Color(1.0, 0.5, 0.12)  # Natriumdampf: Leuchtbalken, Bodenleisten, Arbeitsleuchten
const CELLAR_TEAL := Color(0.1, 0.95, 0.82)   # Türkis: Leuchtkanal der Kabeltrasse, Technikraum
## Leisten ab 0,2 m Breite (schmaler flimmern sie bei halber Renderauflösung), Energie wie die Leisten der Zonen (2,25 bis 3,0)
const CELLAR_GLOW := 2.6
## LESBARKEIT (Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu erkennen“): Der Estrich war mit 0,2 dunkler als die
## Straße, Club und Serverraum behielten ihren fast schwarzen Boden – in der Grube las sich nichts als Raum. Jetzt bekommt
## JEDER Keller (außer der ohnehin hellen Klinik) den hellen Estrich mit Markierungen (Warnstreifen an den Wänden, gelbe
## Sicherheitslinie, interior_floor.gdshader markings), Betontrennwände und helle Wandkronen wie oben die Obergeschosse.
const CELLAR_FLOOR := Color(0.46, 0.45, 0.42)
const CELLAR_WALL := Color(0.38, 0.37, 0.35)
const CELLAR_CAP := Color(0.80, 0.78, 0.72)   # Krone der Trennwände: hell, leicht eigenleuchtend (CELLAR_CAP_GLOW)
const CELLAR_CAP_GLOW := 0.45
const CELLAR_PUDDLE := Color(0.03, 0.035, 0.045)
const CELLAR_LIGHT_SODIUM := Color(1.0, 0.6, 0.28)
const CELLAR_LIGHT_TEAL := Color(0.35, 0.95, 0.88)
const CELLAR_LIGHT_RANGE := 7.0
const CELLAR_LIGHT_Y := 2.4
const CELLAR_LIGHT_MASK := (1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)) | 1
## Floor.put: Ein Teil, dessen Unterkante mehr als so viel unter der Decke liegt, wird gestaucht, sonst nur heruntergesetzt.
const CELLAR_SQUASH_MIN := 0.15
## DURCHGÄNGE (openings, auf JEDER Ebene; ab Etappe 2 trägt building_interiors sie ein): Brückentür, Tunnelmund, Kiosk-Ausgang,
## je {"normal": Vector3, "offset", "width", "passage", "passable"} wie Entry.openings. Jeder bekommt einen freien Vorplatz
## (OPENING_APPROACH tief, für Trennwände und Möbel gesperrt), eine Lücke im Fensterband bzw. in der Erdgeschosswand (nur
## passable – ein Kiosk-Ausgang bleibt eine Tür in der Wand) und einen LEUCHTENDEN PORTALRAHMEN (_portal_frame): zwei Pfosten
## und ein Sturz bis PORTAL_HEIGHT – höher als die 1,1-m-Schnittkante, damit man den Durchgang aus jeder Kameralage als Tor
## liest –, Leuchtstreifen innen, Leuchtschwelle, Warnstreifen davor, Lichtlache. Cyan = Durchgang, Grün = Ausgang (EXIT).
const OPENING_APPROACH := 2.4
const PORTAL_HEIGHT := 2.4
const PORTAL_POST := 0.22
const PORTAL_LINTEL := 0.24
const PORTAL_PASS := Color(0.1, 0.85, 1.0)
const PORTAL_EXIT := Color(0.2, 1.0, 0.45)
## Leuchtstreifen, Sturzkante und Schwelle des Portalrahmens: so hell wie die übrigen Leuchtlinien des Untergrunds (vorher 2,6 –
## über der Glow-Schwelle, der Rahmen stand mit breitem Hof im Bild; Nutzer 2026-10-20: „die outlines sind viel zu stark am leuchten“).
const PORTAL_GLOW := Config.UNDERGROUND_LINE_GLOW
## Merker der Übergabe use_for -> build (siehe oben)
static var _hint_set := false
static var _hint_seed := 0
static var _hint_type := ""


## Baut eine eingerichtete Etage. Alle Kinder liegen LOKAL zum Rückgabeknoten, dessen Ursprung genau in der
## MITTE DER ETAGE AUF FUSSBODENHÖHE liegt (Fußboden-Oberkante = y 0). Der Aufrufer hängt den Knoten ein und
## setzt seine position.
##   materials   MaterialLibrary (gecachte, geteilte Materialien)
##   size        Grundriss und Gesamthöhe des GEBÄUDES (für die Etage zählen nur x und z)
##   use_key     Nutzung, einer von USES
##   level       0 = Erdgeschoss (mit Außentür), 1.. = Obergeschosse (Außenwände geschlossen)
##   door_normal Normale der Außentür (nur bei level 0 eine Lücke)
##   door_offset Lage der Tür entlang der Fassade (nur level 0)
##   lift        Aufzugsschacht, der frei bleibt: {"center": Vector2, "half": Vector2} lokal in x/z; leer = keiner
##   rng         vom Aufrufer geseedet – NUR daraus wird gewürfelt
##   partitions  false = keine Trennwände, nur Einrichtung (offene Lobby, Laden, Bar). building_interiors.gd nutzt
##               das im Erdgeschoss, dessen vorgebackene Navigation keine Wände kennt.
## Rückgabe: {"node": Node3D, "rooms": Array, "links": Array, "walls": Array, "lights": int, "pieces": Array}
##   pieces: die Möbelstücke (Floor.pieces) – building_interiors meldet sie als umrennbare, zerstörbare Objekte an
##   rooms/links/walls sind Rechtecke {"center": Vector2, "half": Vector2} lokal in x/z: rooms die begehbaren
##   Flächen (Abstand ROOM_INSET zu jeder Wandfläche, ohne Überlappung), links die Durchgänge (überlappen beide
##   Räume), walls die Trennwandstücke (Höhe = Etagenhöhe, Außenwände macht der Aufrufer).
##   type_key: Bautyp, falls der Aufrufer ihn mitgibt; leer = der von use_for gemerkte (siehe CYBER LAB oben).
## CYBER LAB: Der Wurzelknoten trägt zusätzlich die Metas "surgery_bays" (PackedVector2Array, lokal: Mitten der OP-Felder)
## und "surgery_bay_radius" – floor_life stellt das Laborpersonal nicht hinein.
##   openings: Durchgänge dieser Ebene (Tunnelmund, Brückentür, Kiosk-Ausgang), je {"normal", "offset", "width",
##             "passage", "passable"} wie building_interiors.Entry.openings: freier Vorplatz (OPENING_APPROACH), Lücke im
##             Fensterband bzw. in der Erdgeschosswand (nur passable), leuchtender Portalrahmen (siehe KELLER UND
##             DURCHGÄNGE). Leer = wie bisher.
##   cellar:   KELLEREBENE – keine Sockelschürze, kein Fensterband, keine Außenwände (die Hülle baut der Liner,
##             underground_kit.basement_liner), keine Haustür. Trennwände und Einrichtung bleiben, dazu die Kellerknochen
##             (Rohre, Kabeltrasse, Pfützen, Arbeitsleuchten) – siehe KELLER UND DURCHGÄNGE. Der Bautyp kommt hier über
##             type_key (cellar_use setzt keinen use_for-Merker).
##   keep_clear: TRAGPFEILER (nur mit cellar, B1; building_interiors über underground/pillar_kit.keep_rects): Rect2 lokal x/z,
##             schon um den Sperrsaum gewachsen. Keine Trennwand läuft hindurch, kein Möbel, kein Durchgang und kein Kleinkram
##             des Detailpasses steht darauf (forbidden, wall_zones, InteriorDetail.mark_keep). Ohne Keller wird er nicht gelesen –
##             Häuser ohne Keller bleiben bitgleich; Keller mit Pfeilern verschieben sich nur aus ihrem eigenen Etagen-Seed.
##             Jede Fläche reicht hier bis an die NÄCHSTE Innenwand (_keep_to_wall): Dort liegt die Fallmarkierung des Pfeilers
##             (pillar_kit, seit 2026-10-20), und kein Regal an der Wand darf sie zudecken.
static func build(materials, size: Vector3, use_key: String, level: int, door_normal: Vector3,
		door_offset: float, lift: Dictionary, rng: RandomNumberGenerator, partitions := true, extra_doors: Array = [],
		district := "", type_key := "", openings: Array = [], cellar := false, keep_clear: Array = []) -> Dictionary:
	# Der Merker gilt genau einmal (_take_type) – darum EIN Aufruf für beide Sonderzweige (Labor, Nudelbar)
	var built_type := _take_type(rng, type_key)
	# Keller bekommen nie die Laboreinrichtung des CYBER LABS (Plan E3: Cyber Labs haben keine Keller – surgery_crew rechnet
	# Ebenen als Höhe/3; kommt doch einer an, ist er ein gewöhnlicher Keller)
	var lab := built_type == LAB_TYPE and not cellar
	if not USES.has(use_key):
		use_key = "office"
	var door_n := Geo.axis_normal(door_normal)
	# = door_normal.cross(UP) in x/z, dieselbe Tangente wie die Türlücke (_build_shell) und building_interiors (Türspuren,
	# door_spots). Integration 2026-10-13: Vorher stand hier Vector2(n.y, -n.x), das SPIEGELBILD – bei jeder versetzten Tür
	# lagen freier Vorplatz und Türpfosten (_door_frame) auf der anderen Wandhälfte, Möbel konnten die echte Tür zustellen.
	var tangent := Vector2(-door_n.y, door_n.x)
	var thickness := Config.WALL_THICKNESS
	# Fläche zwischen den Innenflächen der Außenwände
	var inner := Rect2(-size.x / 2.0 + thickness, -size.z / 2.0 + thickness, size.x - 2.0 * thickness, size.z - 2.0 * thickness)
	# Ein Keller hat keine Haustür (er liegt 3,5 m unter dem Gehweg) – auch dann nicht, wenn ein Aufrufer level 0 meint
	var has_door := level == 0 and not cellar
	# Türpunkt auf der Innenfläche der Außenwand und der Vorplatz, der frei bleibt
	var door_point := door_n * Geo.half_extent(inner, door_n) + tangent * door_offset
	var door_zone := Geo.footprint(door_point - door_n * DOOR_APPROACH / 2.0, Config.DOOR_WIDTH + 0.4, DOOR_APPROACH, door_n)

	# Sperrflächen für Trennwände UND Möbel: Aufzug mit Luft, Türvorplatz
	var lift_rect := Rect2()
	var lift_zone := Rect2()
	var has_lift := lift.has("center") and lift.has("half")
	if has_lift:
		var lift_center: Vector2 = lift["center"]
		var lift_half: Vector2 = lift["half"]
		lift_rect = Geo.rect_of(lift_center, lift_half)
		lift_zone = lift_rect.grow(LIFT_CLEARANCE)
	var forbidden: Array[Rect2] = []
	if has_lift:
		forbidden.append(lift_zone)
	if has_door:
		forbidden.append(door_zone)
	# Trennwände halten zur Aufzugszone zusätzlich MIN_PIECE + ROOM_INSET Abstand: Der Navigationsstreifen
	# zwischen Schacht und Wand ist dann nie schmaler als MIN_PIECE und wird nicht verworfen (sonst könnte
	# genau dort der Durchgang liegen und der Raum hinter dem Aufzug wäre abgeschnitten).
	var wall_zones: Array[Rect2] = []
	if has_lift:
		wall_zones.append(lift_zone.grow(MIN_PIECE + ROOM_INSET))
	if has_door:
		wall_zones.append(door_zone)
	# WEITERE EINGÄNGE großer Häuser (extra_doors, {"normal": Vector3, "offset": float}): derselbe freie Vorplatz
	# wie vor der Hausstür und eine Lücke in der Hülle (_build_shell). Vorher stand dort die geschlossene Wand
	# samt Möbeln – der Weg der Navigation führte hinein, eine Tür gab es nicht.
	var doors: Array = []   # [{"n": Vector2, "offset": float}], die Hausstür zuerst
	if has_door:
		doors.append({"n": door_n, "offset": door_offset})
		for extra: Dictionary in extra_doors:
			var extra_n := Geo.axis_normal(extra["normal"])
			var extra_offset := float(extra["offset"])
			var extra_point := extra_n * Geo.half_extent(inner, extra_n) + Vector2(-extra_n.y, extra_n.x) * extra_offset
			var extra_zone := Geo.footprint(extra_point - extra_n * DOOR_APPROACH / 2.0, Config.DOOR_WIDTH + 0.4, DOOR_APPROACH, extra_n)
			forbidden.append(extra_zone)
			wall_zones.append(extra_zone)
			doors.append({"n": extra_n, "offset": extra_offset})
	# DURCHGÄNGE (siehe KELLER UND DURCHGÄNGE): auf JEDER Ebene ein freier Vorplatz, den keine Trennwand und kein Möbel
	# zustellt – wie vor einer Haustür, nur tiefer (Tunnel und Brücken sind Hauptwege, keine Nebentüren).
	var portals := _portals(openings, inner)
	for portal: Dictionary in portals:
		var portal_zone: Rect2 = portal["zone"]
		forbidden.append(portal_zone)
		wall_zones.append(portal_zone)
	# TRAGPFEILER (siehe keep_clear): Platz um jeden Pfeiler frei – für Trennwände, Möbel, Türlücken und den Detailpass.
	var pillar_keep: Array[Rect2] = []
	if cellar:
		for item: Variant in keep_clear:
			if item is Rect2:
				var keep := _keep_to_wall(item as Rect2, inner)
				pillar_keep.append(keep)
				forbidden.append(keep)
				wall_zones.append(keep)

	# 1. Grundriss: Trennwände, daraus Zellen (zwischen den Wandflächen), Räume (Zellen mit Abstand) und Durchgänge
	var walls: Array[Dictionary] = []
	if partitions:
		walls = _plan_walls(inner, use_key, has_door, door_point, door_n, wall_zones, forbidden, rng)
	var cells: Array[Rect2] = [inner]
	for wall: Dictionary in walls:
		cells = _split_cells(cells, wall)
	var rooms: Array[Rect2] = []
	var links: Array[Rect2] = []
	for cell in cells:
		var room := cell.grow(-ROOM_INSET)
		if room.size.x < MIN_PIECE or room.size.y < MIN_PIECE:
			continue
		if has_lift and room.intersects(lift_zone):
			var pieces := _subtract(room, lift_zone)
			for piece: Rect2 in pieces["rooms"]:
				rooms.append(piece)
			for piece: Rect2 in pieces["links"]:
				links.append(piece)
		else:
			rooms.append(room)
	var wall_rects: Array[Rect2] = []
	for wall: Dictionary in walls:
		for segment in _wall_segments(wall):
			wall_rects.append(segment)
		for gap: float in wall["gaps"]:
			links.append(_link_rect(wall, gap))

	# 2. Modell: Hülle und Einrichtung
	var story := Floor.new()
	story.root = Node3D.new()
	story.root.name = "Interior_" + use_key
	story.materials = materials
	story.rng = rng
	story.cells = cells
	story.door_cell = Geo.cell_at(cells, door_point - door_n * 0.6) if has_door else Rect2()
	story.door_n = door_n
	story.door_point = door_point if has_door else Vector2.ZERO
	story.lift_zone = lift_zone
	story.lift_n = _nearest_side(inner, lift_rect.get_center()) if has_lift else Vector2.ZERO
	story.use_key = use_key
	story.district = district
	story.cellar = cellar
	story.inner_rect = inner
	story.portals.assign(portals)
	if cellar:
		story.ceiling = CELLAR_CEILING
		story.flavour = _cellar_flavour(rng)
	story.blocked.assign(forbidden)
	for wall: Dictionary in walls:
		for gap: float in wall["gaps"]:
			story.blocked.append(_link_rect(wall, gap).grow(0.6))  # vor Türlücken bleibt es frei
	story.pick_palette(use_key)
	if cellar:
		story.cellar_palette()   # kein Wurf: Estrich, Beton, Leuchtfarben des Kellers
	story.seal_blocked()
	_build_shell(story, size, has_door, door_n, door_offset, walls, doors)
	_add_floor_zones(story, rooms, use_key)
	story.meshes = _count_meshes(story.root)   # Hülle samt Fensterfronten zählt ins MESH_BUDGET
	# Kellermerker des Detailpasses (Pfützen, Rohre, Arbeitsleuchten im Kleinkram) – bei JEDEM Bau gesetzt bzw. gelöscht
	InteriorDetail.mark_cellar(rng.seed, cellar)
	if lab:
		# CYBER LAB (siehe oben): eigene, lockere Einrichtung mit freiem OP-Feld – statt Holo-Räumen und Einrichtung der Nutzung
		# TÜREN (Nutzer 2026-10-13, Docks standen halb in Hinter- und Seitentür): Die Gehwege beginnen an den ECHTEN Türen,
		# Vorplatz UND Türspur der Etagennavigation bleiben frei (_lab_door_point, _lab_door_keep). Seit der Integration
		# 2026-10-13 rechnen auch door_point, door_zone und extra_zone oben mit der Hüllen-Tangente – die Türspur hält nur
		# das Labor zusätzlich frei (Docks sind lang, ein Tank in der Spur ließe die Figuren hindurchlaufen).
		var entrances: Array[Dictionary] = []
		for door: Dictionary in doors:
			var dn: Vector2 = door["n"]
			entrances.append({"p": _lab_door_point(inner, dn, float(door["offset"])), "n": dn})
		if has_lift:
			entrances.append({"p": lift_rect.get_center(), "n": Vector2.ZERO})
		for wall: Dictionary in walls:   # Türlücken der Trennwände (nicht die Verbindungsstücke rund um den Aufzug)
			for gap: float in wall["gaps"]:
				entrances.append({"p": _link_rect(wall, gap).get_center(), "n": Vector2.ZERO})
		var bays := _furnish_cyberlab(story, rooms, entrances, rng, _lab_door_keep(size, inner, doors))
		_back_panels(story)
		story.root.set_meta("zones", [])
		story.root.set_meta("surgery_bays", bays)
		story.root.set_meta("surgery_bay_radius", LAB_BAY_RADIUS)
		InteriorDetail.mark_floor(rng.seed, true, bays, story.blocked)
		return _result(story, rooms, links, wall_rects, use_key, size, level, has_lift, lift_rect)
	if built_type == NOODLE_TYPE and has_door:
		# NUDELBAR (siehe oben): eigene kleine Einrichtung mit Ess-Plätzen statt der großen Bar – nur im Erdgeschoss
		var furnished := _furnish_nudelbar(story, _lab_door_keep(size, inner, doors), rng)
		_back_panels(story)
		story.root.set_meta("zones", [])
		story.root.set_meta(EAT_SPOTS_META, furnished["spots"])
		InteriorDetail.mark_floor(rng.seed, false)
		var keep_detail: Array[Rect2] = furnished["taken"]
		InteriorDetail.mark_keep(rng.seed, keep_detail, NOODLE_DETAIL_SHARE)
		return _result(story, rooms, links, wall_rects, use_key, size, level, has_lift, lift_rect)
	InteriorDetail.mark_floor(rng.seed, false)
	if not pillar_keep.is_empty():
		InteriorDetail.mark_keep(rng.seed, pillar_keep, 1.0)   # Pfeilerplätze: kein Kleinkram, Budget unverändert
	if cellar:
		_cellar_bones(story)   # VOR der Einrichtung, sonst fänden Rohre und Trasse an den Wänden keinen Platz mehr
	_holo_rooms(story, true)
	match use_key:
		"office":
			_furnish_office(story)
		"flat":
			_furnish_flat(story)
		"lab":
			_furnish_lab(story)
		"storage":
			if cellar:
				_furnish_cellar(story)
			else:
				_furnish_storage(story)
		"bar":
			_furnish_bar(story)
		"shop":
			_furnish_shop(story)
		"klinik":
			_furnish_klinik(story)
		"verkauf":
			_furnish_verkauf(story)
		"club":
			_furnish_club(story)
		"server":
			_furnish_server(story)
	_holo_rooms(story, false)
	if cellar:
		_cellar_finish(story)
	_back_panels(story)
	# Zonenplan (interior_zones.gd) als Meta am Wurzelknoten: [{"rect", "cell", "theme", "edge"}]. Messskripte
	# und spätere Systeme lesen ihn dort – die Rückgabe von build() bleibt, wie sie war.
	story.root.set_meta("zones", story.zoning.get("zones", []))
	return _result(story, rooms, links, wall_rects, use_key, size, level, has_lift, lift_rect)


## Schluss von build(): Selbstprüfung und Rückgabe (für die gewöhnliche Einrichtung und das Cyber Lab dieselbe).
static func _result(story: Floor, rooms: Array[Rect2], links: Array[Rect2], wall_rects: Array[Rect2], use_key: String,
		size: Vector3, level: int, has_lift: bool, lift_rect: Rect2) -> Dictionary:
	# 3. Selbstprüfung (billig: höchstens ein Dutzend Rechtecke) – ein Fehler hier hieße, ein Agent käme
	#    oben an und stünde in einem Schrank
	if not connected(rooms, links):
		push_warning("interior_kit: Räume nicht verbunden (%s, %s, level %d)" % [use_key, size, level])
	if has_lift and not lift_reachable(rooms, lift_rect):
		push_warning("interior_kit: Aufzug von keinem Raum erreichbar (%s, %s, level %d)" % [use_key, size, level])

	var room_list: Array = []
	for room in rooms:
		room_list.append(Geo.desc(room))
	var link_list: Array = []
	for link in links:
		link_list.append(Geo.desc(link))
	var wall_list: Array = []
	for rect in wall_rects:
		wall_list.append(Geo.desc(rect))
	return {"node": story.root, "rooms": room_list, "links": link_list, "walls": wall_list, "lights": story.lights,
		"pieces": story.pieces, "fixtures": story.fixtures}


## Nutzung einer Etage. Öffentliche Erdgeschosse sind Läden oder Bars (dort darf man hinein, also gehört
## dort auch etwas Sehenswertes hin), private Erdgeschosse flacher Häuser eher Lager, hoher Häuser Büros.
## Nach oben werden aus Hochhäusern Büro- und Wohnetagen (kleine Grundrisse wohnen, große arbeiten), Labore
## bleiben überall selten. Für dasselbe Gebäude und dieselbe Etage kommt immer dasselbe heraus, weil nur
## aus dem (vom Aufrufer aus Position und Etage geseedeten) rng gewürfelt wird – genau ein Wurf.
##
## type_key = Bautyp aus data/building_types.gd. Ist er gesetzt und bekannt, entscheidet er statt Höhe und
## Grundriss: ein Kaufhaus hat Verkaufsebenen, eine Klinik Krankenzimmer. Leerer oder unbekannter Typ =
## das alte Verhalten, Wurf für Wurf unverändert. Der eine Wurf fällt in JEDEM Zweig und immer zuerst,
## sonst stünde der rng für build() an einer anderen Stelle und die Etage sähe anders aus.
static func use_for(size: Vector3, level: int, public: bool, rng: RandomNumberGenerator, type_key := "") -> String:
	# Merker für build() (CYBER LAB, siehe oben) – kein Wurf, der rng steht danach an derselben Stelle wie bisher
	_hint_set = true
	_hint_seed = rng.seed
	_hint_type = type_key
	var roll := rng.randf()
	if TYPE_USES.has(type_key):
		var uses: Array = TYPE_USES[type_key]
		# Erdgeschoss: das, was den Bau ausmacht (erster Eintrag) – dort geht man hinein, dort muss man ihn
		# erkennen. Darüber nach Gewicht, das Mehrfachnennungen in der Liste ergeben.
		if level <= 0:
			return String(uses[0])
		return String(uses[mini(int(roll * uses.size()), uses.size() - 1)])
	var tall := size.y >= 15.0
	var small_footprint := size.x * size.z < 70.0
	if level == 0:
		if public:
			return "shop" if roll < 0.6 else "bar"
		if size.y <= 9.0:
			return "storage" if roll < 0.55 else ("shop" if roll < 0.8 else "lab")
		return "office" if roll < 0.55 else ("flat" if roll < 0.9 else "lab")
	if tall:
		if small_footprint:
			return "flat" if roll < 0.6 else ("office" if roll < 0.92 else "lab")
		return "office" if roll < 0.55 else ("flat" if roll < 0.9 else "lab")
	return "flat" if roll < 0.5 else ("office" if roll < 0.8 else ("storage" if roll < 0.95 else "lab"))


## NUTZUNG EINES KELLERS – das Gegenstück zu use_for für die Kellerebenen (building_interiors._use_for ruft es statt
## use_for, sobald die Ebene ein Keller ist). Nach Bautyp: stripclub -> club, datenfestung -> server, klinik/ripperdoc ->
## klinik, arkade/nudelbar -> bar, sonst storage (CELLAR_STORAGE_SHARE) oder lab. GENAU EIN Wurf, immer zuerst – wie bei
## use_for, damit build() den rng an derselben Stelle vorfindet, egal welcher Zweig greift. Setzt KEINEN use_for-Merker
## (_hint_*): Wer einen Keller baut, reicht type_key an build() direkt weiter – openings und cellar stehen ohnehin dahinter.
## Der TECHNIKRAUM ist keine eigene Nutzung: Ein neuer Schlüssel fiele in building_interiors.FLOOR_LIGHT_PROFILE, floor_crowd
## und dem Detailpass auf Vorgaben zurück. Er ist ein Teil jedes Kellerlagers (_furnish_cellar), in kleinen Kellern das Ganze.
## Alle Rückgaben sind bekannte Nutzungen (USES) – Detailpass, Zonenplaner und Vignetten brauchen keinen eigenen Zweig.
static func cellar_use(_size: Vector3, rng: RandomNumberGenerator, type_key := "") -> String:
	var roll := rng.randf()
	match type_key:
		"stripclub":
			return "club"
		"datenfestung":
			return "server"
		"klinik", "ripperdoc":
			return "klinik"
		"arkade", "nudelbar":
			return "bar"
	return "storage" if roll < CELLAR_STORAGE_SHARE else "lab"


## Bautyp dieser build()-Etage: der mitgegebene, sonst der von use_for gemerkte – aber nur, wenn use_for denselben Würfel
## (also dieselbe Etage desselben Hauses) gesehen hat. Der Merker gilt genau einmal.
static func _take_type(rng: RandomNumberGenerator, type_key: String) -> String:
	var found := type_key
	if found == "" and _hint_set and rng != null and _hint_seed == rng.seed:
		found = _hint_type
	_hint_set = false
	return found


## Ausprägung eines Kellers, 0 bis 1 – fest aus dem Seed der Etage, OHNE Wurf (siehe KELLER UND DURCHGÄNGE).
static func _cellar_flavour(rng: RandomNumberGenerator) -> float:
	return float(posmod(hash(Vector2i(int(rng.seed % 1000003), CELLAR_FLAVOUR_SALT)), 1000)) / 1000.0


## Sperrfläche eines Tragpfeilers (keep_clear) bis an die nächste Innenwand verlängert: Zwischen Pfeiler und Wand seiner Seite liegt
## die Fallmarkierung (underground/pillar_kit.gd, Pfeilwinkel zur Wand). Die nächste Wand IST die Wand seiner Seite – pillar_kit.spots
## stellt jeden Pfeiler WALL_DEPTH (1,75 m; ist dort kein Platz, eine oder zwei Reihen weiter innen – DEPTH_ROWS, nie über die
## halbe Seite hinaus) vor sie und hält zu jeder anderen Wand mehr Abstand (CORNER_MARGIN, MIN_OFFSET). So
## braucht der Baukasten weder die Seite noch pillar_kit (kein Ladekreis: pillar_kit lädt diese Datei).
static func _keep_to_wall(area: Rect2, inner: Rect2) -> Rect2:
	var c := area.get_center()
	var gaps := [inner.end.x - c.x, c.x - inner.position.x, inner.end.y - c.y, c.y - inner.position.y]
	var wall := 0
	for i in range(1, 4):
		if float(gaps[i]) < float(gaps[wall]):
			wall = i
	match wall:
		0:
			return area.expand(Vector2(inner.end.x, c.y))
		1:
			return area.expand(Vector2(inner.position.x, c.y))
		2:
			return area.expand(Vector2(c.x, inner.end.y))
	return area.expand(Vector2(c.x, inner.position.y))


## Durchgänge aus der Schnittstellenform (building_interiors.Entry.openings) in die Form des Baukastens:
## [{"n": Vector2 (Achsnormale nach außen), "offset", "width", "passable", "passage", "point" (Mitte auf der Innenfläche der
## Außenwand), "zone" (freier Vorplatz)}]. Unbrauchbare Einträge fallen weg; die Breite bleibt so schmal, dass beide Pfosten
## des Portalrahmens noch an die Wand passen.
static func _portals(openings: Array, inner: Rect2) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for item: Variant in openings:
		if not item is Dictionary:
			continue
		var op: Dictionary = item
		var raw: Variant = op.get("normal", Vector3.ZERO)
		var normal := Vector3.ZERO
		if raw is Vector3:
			normal = raw
		elif raw is Vector2:
			var flat: Vector2 = raw
			normal = Vector3(flat.x, 0.0, flat.y)
		if normal.length_squared() < 0.01:
			continue
		var n := Geo.axis_normal(normal)
		var side := inner.size.y if n.x != 0.0 else inner.size.x
		var width := clampf(float(op.get("width", Config.DOOR_WIDTH)), 0.8, maxf(side - 2.0 * (PORTAL_POST + 0.1), 0.8))
		var offset := float(op.get("offset", 0.0))
		var point := n * Geo.half_extent(inner, n) + Vector2(-n.y, n.x) * offset
		var zone := Geo.footprint(point - n * OPENING_APPROACH / 2.0, width + 0.4, OPENING_APPROACH, n)
		list.append({"n": n, "offset": offset, "width": width, "passable": bool(op.get("passable", true)),
			"passage": String(op.get("passage", "")), "point": point, "zone": zone})
	return list


## Wie InteriorFloors.gap_ranges, aber jede Lücke mit eigener Breite (x = Lage entlang der Wand, y = Breite) – Tür und
## Durchgang an derselben Fassade sind verschieden breit.
static func _gap_ranges(half_side: float, gaps: Array[Vector2]) -> Array:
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


## Sind alle Räume über die Durchgänge miteinander verbunden? (Breitensuche über überlappende Rechtecke;
## nimmt Rect2 oder die Schnittstellen-Dictionaries)
static func connected(rooms: Array, links: Array) -> bool:
	if rooms.size() <= 1:
		return true
	var seen := {0: true}
	var queue := [0]
	while not queue.is_empty():
		var i: int = queue.pop_back()
		var room := Geo.as_rect(rooms[i])
		for link in links:
			var link_rect := Geo.as_rect(link)
			if not link_rect.intersects(room):
				continue
			for j in rooms.size():
				if not seen.has(j) and link_rect.intersects(Geo.as_rect(rooms[j])):
					seen[j] = true
					queue.append(j)
	return seen.size() == rooms.size()


## Grenzt mindestens ein Raum-Rechteck an den Aufzugsschacht (innerhalb der Luft um den Schacht)?
static func lift_reachable(rooms: Array, lift_rect: Rect2) -> bool:
	var reach := lift_rect.grow(LIFT_CLEARANCE + 0.1)
	for room in rooms:
		if Geo.as_rect(room).intersects(reach):
			return true
	return false


# ==============================================================================
#  GRUNDRISS
# ==============================================================================

## Trennwände als {"axis": 0|1, "coord": float, "from": float, "to": float, "gaps": Array}:
## axis 0 = die Wand läuft entlang x bei z = coord, axis 1 = entlang z bei x = coord; from/to sind ihre
## Enden entlang der Laufrichtung, gaps die Mitten der Türlücken. Je nach Nutzung gibt es einen Schnitt,
## einen Hinterraum, ein T, ein Kreuz oder einen Flur mit Zimmern zu beiden Seiten.
## wall_zones = Sperrflächen für Wände, link_zones = Sperrflächen für Durchgänge (Aufzug, Türvorplatz).
static func _plan_walls(inner: Rect2, use_key: String, has_door: bool, door_point: Vector2, door_n: Vector2,
		wall_zones: Array[Rect2], link_zones: Array[Rect2], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var walls: Array[Dictionary] = []
	if minf(inner.size.x, inner.size.y) + 2.0 * Config.WALL_THICKNESS < SPLIT_MIN_FOOTPRINT:
		return walls
	var roll := rng.randf()
	var layout := "split"
	match use_key:
		"office":
			layout = "cross" if roll < 0.35 else ("t" if roll < 0.7 else "split")
		"flat":
			# Ein Viertel der Wohnetagen bekommt den Mittelflur: so sieht ein Wohnsilo von oben nach
			# Mietskaserne aus und nicht nach großzügiger Wohnung.
			layout = "flur" if roll < 0.25 else ("corridor" if roll < 0.55 else ("t" if roll < 0.8 else "split"))
		"lab":
			layout = "t" if roll < 0.4 else "split"
		"bar":
			layout = "t" if roll < 0.3 else "back"
		"storage", "shop":
			layout = "back"
		"klinik":
			layout = "flur" if roll < 0.75 else "t"
		"verkauf":
			layout = "back"                                # Verkaufsfläche offen, dahinter das Lager
		"club":
			layout = "back" if roll < 0.7 else "t"         # hinter der Bühne der Nebenraum
		"server":
			layout = "t" if roll < 0.5 else "split"        # Rackräume brauchen Wände, keine Halle
	var long_axis := 0 if inner.size.x >= inner.size.y else 1
	var short_axis := 1 - long_axis
	var door_axis := 0 if door_n.x != 0.0 else 1   # Achse der Türnormalen
	var thickness := Config.WALL_THICKNESS

	if layout == "flur":
		# Mittelflur mit Zimmern links und rechts (Krankenhausgeschoss, Wohnsilo, Hotel). Zwei parallele
		# Flurwände wie bei "corridor", dazu Querwände, die jede Seite in Zimmer teilen. Jedes Zimmer braucht
		# eine EIGENE Tür zum Flur, sonst hinge das hintere Zimmer an keinem Durchgang – deshalb werden die
		# Querwände ZUERST geplant und die Flurwände danach mit den entstandenen Zimmern als Türbereichen
		# gebaut (dasselbe Verfahren wie beim Kreuz weiter unten).
		var axis := 1 - door_axis if has_door else short_axis
		var run := 1 - axis
		var need := 2.0 * (MIN_ROOM_SPAN + thickness) + CORRIDOR_WIDTH
		# Zwei Zimmer nebeneinander müssen an den Flur passen, sonst ist es nur ein Gang mit zwei Kammern.
		if inner.size[axis] >= need and inner.size[run] >= 2.0 * (INNER_DOOR_WIDTH + 1.5) + thickness:
			var lo := inner.position[axis] + MIN_ROOM_SPAN + thickness + CORRIDOR_WIDTH / 2.0
			var hi := inner.end[axis] - MIN_ROOM_SPAN - thickness - CORRIDOR_WIDTH / 2.0
			# Der Flur liegt MITTIG (nicht gewürfelt): gleich tiefe Zimmerreihen links und rechts sind das,
			# woran man den Typ von oben erkennt. Im Erdgeschoss rückt er auf die Außentür.
			var middle := clampf(door_point[axis], lo, hi) if has_door else (lo + hi) / 2.0
			var offset := CORRIDOR_WIDTH / 2.0 + thickness / 2.0
			# Steht der Aufzug in der Mitte, träfe ihn die Flurwand und der ganze Grundriss fiele auf "split"
			# zurück. Deshalb vier Ausweichlagen seitlich der Mitte (Anteile der freien Spanne): ein etwas
			# verschobener Mittelflur ist immer noch ein Mittelflur. Ohne die Ausweichlagen scheiterten in der
			# Modellrechnung 32 % aller Etagen ab 24 m Grundriss, mit ihnen 2 %.
			var span := hi - lo
			for shift: float in [0.0, -0.18, 0.18, -0.36, 0.36]:
				var center := clampf(middle + shift * span, lo, hi)
				var flanks: Array[Dictionary] = []
				var cross: Array[Dictionary] = []
				for dir: float in [-1.0, 1.0]:
					var side := inner
					if dir < 0.0:
						side.size = Geo.with(side.size, axis, center - offset - thickness / 2.0 - inner.position[axis])
					else:
						var edge := center + offset + thickness / 2.0
						side.position = Geo.with(side.position, axis, edge)
						side.size = Geo.with(side.size, axis, inner.end[axis] - edge)
					var count := clampi(int(side.size[run] / WARD_ROOM_RUN), 1, WARD_ROOMS_MAX)
					while count > 1 and side.size[run] / float(count) < INNER_DOOR_WIDTH + 1.5:
						count -= 1   # lieber weniger, größere Zimmer als eines ohne Türplatz
					var pieces := _cells_of(side)
					for i in count - 1:
						var coord := side.position[run] + side.size[run] * float(i + 1) / float(count)
						var cut := _make_wall(axis, coord, side, wall_zones, link_zones, rng)
						if cut.is_empty():
							continue   # Aufzug oder Türvorplatz im Weg: hier bleiben zwei Zimmer eins
						cross.append(cut)
						pieces = _split_cells(pieces, cut)
					var flank := _make_wall(run, center + dir * offset, inner, wall_zones, link_zones, rng, pieces)
					if flank.is_empty():
						flanks.clear()
						break
					flanks.append(flank)
				if flanks.size() == 2:
					# Reihenfolge zählt: _split_cells im Aufrufer teilt eine Zelle nur, wenn die Wand sie ganz
					# durchläuft. Erst die Flurwände (sie teilen die ganze Etage), dann die Querwände (sie
					# treffen nur noch ihre eigene Seite).
					walls.append_array(flanks)
					walls.append_array(cross)
					return walls
		layout = "corridor"

	if layout == "corridor":
		# Flur: zwei parallele Wände, dazwischen CORRIDOR_WIDTH. Im Erdgeschoss führt der Flur von der Tür weg,
		# oben liegt er quer zur kurzen Seite.
		var axis := 1 - door_axis if has_door else short_axis
		var need := 2.0 * (MIN_ROOM_SPAN + thickness) + CORRIDOR_WIDTH
		if inner.size[axis] >= need:
			var lo := inner.position[axis] + MIN_ROOM_SPAN + thickness + CORRIDOR_WIDTH / 2.0
			var hi := inner.end[axis] - MIN_ROOM_SPAN - thickness - CORRIDOR_WIDTH / 2.0
			var center := clampf(door_point[axis], lo, hi) if has_door else rng.randf_range(lo, hi)
			var offset := CORRIDOR_WIDTH / 2.0 + thickness / 2.0
			var wall_a := _make_wall(1 - axis, center - offset, inner, wall_zones, link_zones, rng)
			var wall_b := _make_wall(1 - axis, center + offset, inner, wall_zones, link_zones, rng)
			if not wall_a.is_empty() and not wall_b.is_empty():
				walls.append(wall_a)
				walls.append(wall_b)
				return walls
		layout = "split"

	if layout == "back":
		# Hinterraum (Lager eines Ladens, Nebenraum einer Bar, Büroecke eines Lagers): eine Wand parallel zur
		# Fassade nahe der Rückseite, die große Halle bleibt vorne. Ohne Außentür an einer zufälligen Seite.
		var axis := door_axis if has_door else long_axis
		var dir := -signf(door_n[axis]) if has_door else (1.0 if rng.randf() < 0.5 else -1.0)  # zur Rückwand hin
		var back := inner.end[axis] if dir > 0.0 else inner.position[axis]
		for i in PLACE_TRIES:
			var depth := MIN_ROOM_SPAN + rng.randf_range(0.0, 1.5)
			if inner.size[axis] - depth - thickness < MIN_ROOM_SPAN + 1.0:
				continue
			var wall := _make_wall(1 - axis, back - dir * (depth + thickness / 2.0), inner, wall_zones, link_zones, rng)
			if not wall.is_empty():
				walls.append(wall)
				return walls
		layout = "split"

	# Erster Schnitt, bevorzugt quer zur langen Seite (Kreuz und T brauchen auf beiden Achsen Platz); steht dort
	# der Türvorplatz oder der Aufzug im Weg, quer zur kurzen Seite.
	var first := {}
	var split_axis := long_axis
	for axis: int in [long_axis, short_axis]:
		var lo := inner.position[axis] + MIN_ROOM_SPAN + thickness / 2.0
		var hi := inner.end[axis] - MIN_ROOM_SPAN - thickness / 2.0
		if hi <= lo:
			continue
		for i in PLACE_TRIES:
			first = _make_wall(1 - axis, rng.randf_range(lo, hi), inner, wall_zones, link_zones, rng)
			if not first.is_empty():
				break
		if not first.is_empty():
			split_axis = axis
			break
	if first.is_empty():
		return walls
	walls.append(first)
	var run_axis := 1 - split_axis  # Laufrichtung der ersten Wand; die zweite steht quer dazu
	var halves := _split_cells(_cells_of(inner), first)
	if halves.size() != 2:
		return walls

	if layout == "cross" and inner.size[run_axis] >= 2.0 * (MIN_ROOM_SPAN + 0.5) + thickness:
		# Kreuz: zweite Wand über die ganze Länge mit einer Tür in JEDER Hälfte, die erste Wand hat ihre Tür
		# nur in einer Hälfte – so hängen alle vier Räume zusammen, ohne dass eine Tür im Kreuzungspunkt liegt.
		for i in PLACE_TRIES:
			var lo := inner.position[run_axis] + MIN_ROOM_SPAN + 0.5 + thickness / 2.0
			var hi := inner.end[run_axis] - MIN_ROOM_SPAN - 0.5 - thickness / 2.0
			var second := _make_wall(split_axis, rng.randf_range(lo, hi), inner, wall_zones, link_zones, rng, halves)
			if second.is_empty():
				continue
			var second_gaps: Array = second["gaps"]
			if second_gaps.size() < 2:
				continue
			# Tür der ersten Wand in eine der vier Zellen legen (also in eine Hälfte der zweiten Wand)
			var quarters := _split_cells(halves, second)
			var quarter: Rect2 = quarters[rng.randi() % quarters.size()]
			var gap := _choose_gap(first, quarter.position[run_axis], quarter.end[run_axis], link_zones, rng)
			if gap == INF:
				continue
			first["gaps"] = [gap]
			walls.append(second)
			return walls
		layout = "t"

	if layout == "t":
		# T: die zweite Wand teilt nur die größere Hälfte – und mündet nicht in die Türlücke der ersten
		var cell: Rect2 = halves[0] if halves[0].get_area() >= halves[1].get_area() else halves[1]
		var first_gaps: Array = first["gaps"]
		var first_gap: float = first_gaps[0]
		var keep := INNER_DOOR_WIDTH / 2.0 + 0.5 + thickness / 2.0
		if cell.size[run_axis] >= 2.0 * MIN_ROOM_SPAN + thickness:
			for i in PLACE_TRIES:
				var lo := cell.position[run_axis] + MIN_ROOM_SPAN + thickness / 2.0
				var hi := cell.end[run_axis] - MIN_ROOM_SPAN - thickness / 2.0
				var coord := rng.randf_range(lo, hi)
				if absf(coord - first_gap) < keep:
					continue
				var second := _make_wall(split_axis, coord, cell, wall_zones, link_zones, rng)
				if not second.is_empty():
					walls.append(second)
					break
	return walls


## Typisierte Einzelliste (Startzelle für _split_cells).
static func _cells_of(rect: Rect2) -> Array[Rect2]:
	var list: Array[Rect2] = [rect]
	return list


## Wand entlang axis bei coord, so lang wie das Rechteck span auf dieser Achse; leer, wenn sie eine Sperrfläche
## (wall_zones: Aufzug mit Abstand, Türvorplatz) schneidet oder keine Türlücke Platz findet (link_zones).
## cells (optional) = Zellen, die die Wand durchläuft: dann bekommt sie in jeder Zelle eine eigene Türlücke (Kreuz).
static func _make_wall(axis: int, coord: float, span: Rect2, wall_zones: Array[Rect2], link_zones: Array[Rect2],
		rng: RandomNumberGenerator, cells: Array[Rect2] = []) -> Dictionary:
	var from := span.position[axis]
	var to := span.end[axis]
	var wall := {"axis": axis, "coord": coord, "from": from, "to": to, "gaps": []}
	var rect := _wall_rect(wall, from, to)
	for zone in wall_zones:
		if rect.intersects(zone):
			return {}
	var ranges: Array[Vector2] = []
	if cells.is_empty():
		ranges.append(Vector2(from, to))
	else:
		for cell in cells:
			ranges.append(Vector2(cell.position[axis], cell.end[axis]))
	var gaps: Array = []
	for r in ranges:
		var gap := _choose_gap(wall, r.x, r.y, link_zones, rng)
		if gap == INF:
			return {}
		gaps.append(gap)
	wall["gaps"] = gaps
	return wall


## Türlücke zwischen lo und hi entlang der Wand, mit Wandstummel an beiden Seiten, wo es der Platz erlaubt.
## Der Durchgang (mit Reserve für die Navigation) darf keine Sperrfläche berühren. INF = kein Platz.
static func _choose_gap(wall: Dictionary, lo: float, hi: float, forbidden: Array[Rect2], rng: RandomNumberGenerator) -> float:
	if hi - lo < INNER_DOOR_WIDTH + 0.2:
		return INF
	var a := lo + INNER_DOOR_WIDTH / 2.0 + 0.5
	var b := hi - INNER_DOOR_WIDTH / 2.0 - 0.5
	for i in PLACE_TRIES:
		var gap := rng.randf_range(a, b) if b > a else (lo + hi) / 2.0
		var link := _link_rect(wall, gap).grow(MIN_PIECE)
		var free := true
		for zone in forbidden:
			if link.intersects(zone):
				free = false
				break
		if free:
			return gap
		if b <= a:
			break
	return INF


## Rechteck der Wand zwischen from und to (Laufrichtung) in x/z.
static func _wall_rect(wall: Dictionary, from: float, to: float) -> Rect2:
	var axis: int = wall["axis"]
	var coord: float = wall["coord"]
	var half := Config.WALL_THICKNESS / 2.0
	if axis == 0:
		return Rect2(from, coord - half, to - from, Config.WALL_THICKNESS)
	return Rect2(coord - half, from, Config.WALL_THICKNESS, to - from)


## Wandstücke zwischen den Türlücken.
static func _wall_segments(wall: Dictionary) -> Array[Rect2]:
	var segments: Array[Rect2] = []
	var gaps: Array = wall["gaps"]
	gaps = gaps.duplicate()
	gaps.sort()
	var cursor: float = wall["from"]
	for gap: float in gaps:
		var stop := gap - INNER_DOOR_WIDTH / 2.0
		if stop - cursor > 0.05:
			segments.append(_wall_rect(wall, cursor, stop))
		cursor = gap + INNER_DOOR_WIDTH / 2.0
	var to: float = wall["to"]
	if to - cursor > 0.05:
		segments.append(_wall_rect(wall, cursor, to))
	return segments


## Durchgang durch eine Türlücke: so breit wie die Lücke minus Wandabstand, quer so tief, dass er in beide
## Räume um LINK_OVERLAP hineinragt.
static func _link_rect(wall: Dictionary, gap: float) -> Rect2:
	var axis: int = wall["axis"]
	var coord: float = wall["coord"]
	var along := INNER_DOOR_WIDTH / 2.0 - ROOM_INSET
	var across := Config.WALL_THICKNESS / 2.0 + ROOM_INSET + LINK_OVERLAP
	if axis == 0:
		return Rect2(gap - along, coord - across, along * 2.0, across * 2.0)
	return Rect2(coord - across, gap - along, across * 2.0, along * 2.0)


## Zellen, die die Wand über ihre ganze Breite durchläuft, an der Wand teilen.
static func _split_cells(cells: Array[Rect2], wall: Dictionary) -> Array[Rect2]:
	var axis: int = wall["axis"]
	var coord: float = wall["coord"]
	var from: float = wall["from"]
	var to: float = wall["to"]
	var run := 1 - axis  # Achse, auf der geteilt wird
	var half := Config.WALL_THICKNESS / 2.0
	var result: Array[Rect2] = []
	for cell in cells:
		var lo := cell.position[run]
		var hi := cell.end[run]
		var spans := from <= cell.position[axis] + 0.01 and to >= cell.end[axis] - 0.01
		if spans and coord - half > lo + 0.01 and coord + half < hi - 0.01:
			var a := cell
			var b := cell
			a.size = Geo.with(a.size, run, coord - half - lo)
			b.position = Geo.with(b.position, run, coord + half)
			b.size = Geo.with(b.size, run, hi - coord - half)
			result.append(a)
			result.append(b)
		else:
			result.append(cell)
	return result


## Rechteck minus Loch (Aufzug): bis zu vier Reststücke plus Durchgänge zwischen benachbarten Stücken.
## Es gibt zwei Zerlegungen (Streifen links/rechts oder oben/unten); genommen wird die, deren Stücke
## zusammenhängen und die am wenigsten Fläche verwirft (zu schmale Reststücke fallen weg).
static func _subtract(rect: Rect2, hole: Rect2) -> Dictionary:
	var best := {}
	var best_ok := false
	var best_area := -1.0
	for axis in 2:
		var pieces := _subtract_along(rect, hole, axis)
		var piece_rooms: Array = pieces["rooms"]
		var ok := connected(piece_rooms, pieces["links"])
		var area := 0.0
		for piece: Rect2 in piece_rooms:
			area += piece.get_area()
		if best.is_empty() or (ok and not best_ok) or (ok == best_ok and area > best_area + 0.01):
			best = pieces
			best_ok = ok
			best_area = area
	return best


## Zerlegung: zwei volle Streifen neben dem Loch auf axis, dazwischen die Stücke vor und hinter dem Loch.
static func _subtract_along(rect: Rect2, hole: Rect2, axis: int) -> Dictionary:
	var other := 1 - axis
	var rooms: Array[Rect2] = []
	var links: Array[Rect2] = []
	var cut := rect.intersection(hole)
	var lo_strip := rect
	lo_strip.size = Geo.with(lo_strip.size, axis, cut.position[axis] - rect.position[axis])
	var hi_strip := rect
	hi_strip.position = Geo.with(hi_strip.position, axis, cut.end[axis])
	hi_strip.size = Geo.with(hi_strip.size, axis, rect.end[axis] - cut.end[axis])
	var middle_lo := rect
	middle_lo.position = Geo.with(middle_lo.position, axis, cut.position[axis])
	middle_lo.size = Geo.with(middle_lo.size, axis, cut.size[axis])
	middle_lo.size = Geo.with(middle_lo.size, other, cut.position[other] - rect.position[other])
	var middle_hi := middle_lo
	middle_hi.position = Geo.with(middle_hi.position, other, cut.end[other])
	middle_hi.size = Geo.with(middle_hi.size, other, rect.end[other] - cut.end[other])
	var strips: Array[Rect2] = []
	for strip: Rect2 in [lo_strip, hi_strip]:
		if strip.size[axis] >= MIN_PIECE:
			strips.append(strip)
			rooms.append(strip)
	for middle: Rect2 in [middle_lo, middle_hi]:
		if middle.size[other] < MIN_PIECE:
			continue
		rooms.append(middle)
		# Durchgang zu jedem Streifen: überlappt beide um LINK_OVERLAP, so breit wie das Mittelstück
		for strip in strips:
			var edge := strip.end[axis] if strip.position[axis] < middle.position[axis] else strip.position[axis]
			var link := middle
			link.position = Geo.with(link.position, axis, edge - LINK_OVERLAP)
			link.size = Geo.with(link.size, axis, LINK_OVERLAP * 2.0)
			links.append(link)
	return {"rooms": rooms, "links": links}


# ==============================================================================
#  HÜLLE
# ==============================================================================

## Boden, halbhohe Außenwände (Türlücke nur im Erdgeschoss, door_n = Türnormale in x/z) und Trennwände, alle
## mit Leuchtkante.
static func _build_shell(story: Floor, size: Vector3, has_door: bool, door_n: Vector2, door_offset: float,
		walls: Array[Dictionary], doors: Array = []) -> void:
	var thickness := Config.WALL_THICKNESS
	var floor_mesh := story.add(MeshFactory.box(Vector3(size.x - 0.1, FLOOR_THICKNESS, size.z - 0.1)), story.palette["floor"],
		Vector3(0.0, FLOOR_TOP - FLOOR_THICKNESS / 2.0, 0.0))
	floor_mesh.name = "Floor"
	# BODENSHADER (shaders/interior_floor.gdshader): Randstreifen und Laufspur brauchen die Plattenmaße und den
	# Türpunkt DIESER Etage, das Material bleibt je Nutzung geteilt – deshalb ein Instanz-Parameter (ein vec4:
	# xy halbe Plattenmaße, zw Türpunkt lokal). story.door_point liegt seit build() fest und ist derselbe Punkt,
	# vor dem _add_floor_zones die Schmutzfahne legt. Obergeschosse haben keine Tür: dort führt die Spur vom
	# Aufzug in die Etage; ohne Aufzug bleibt (0,0), und der Shader lässt die Spur weg. Der Parameter hängt am
	# MeshInstance3D, nicht am Material – Fade und Röntgen (building_interiors) lassen ihn unberührt.
	# Im alten Texturpfad (Config.INTERIOR_TEXTURES/INTERIOR_MATERIALS aus) ist der Boden ein StandardMaterial3D
	# und braucht nichts davon.
	if story.palette["floor"] is ShaderMaterial:
		var lane_from := story.door_point
		if lane_from == Vector2.ZERO and story.lift_zone.has_area():
			lane_from = story.lift_zone.get_center()
		floor_mesh.set_instance_shader_parameter("plate",
			Vector4((size.x - 0.1) / 2.0, (size.z - 0.1) / 2.0, lane_from.x, lane_from.y))
	# UNTERBAU der Obergeschosse: Ohne ihn schwebt die gezeigte Etage wie ein Servierbrett – neben der
	# Bodenkante sah man direkt auf die Straße 6 bis 12 m tiefer, und die dunkle, nasse Straße mit ihren
	# Neonspiegelungen zog den Blick von der Einrichtung weg. Das Band steckt innerhalb der Hülle und
	# ändert die Silhouette nicht; das Erdgeschoss braucht es nicht, es steht auf dem Gehweg.
	# KELLER: weder Schürze noch Außenwand noch Tür – die Hülle bis hinauf zur Straße ist der Liner (RENDER); eine Schürze
	# hinge dort als Kasten in den Keller darunter. Nur die Portalrahmen der Durchgänge stehen (siehe _portal_frame).
	if story.cellar:
		_shell_partitions(story, walls)
		for portal: Dictionary in story.portals:
			_portal_frame(story, size, portal)
		return
	if not has_door:
		var skirt := story.add(MeshFactory.box(Vector3(size.x - 0.12, SKIRT_HEIGHT, size.z - 0.12)),
			story.materials.interior(SKIRT_COLOR, 0.9, 0.0),
			Vector3(0.0, FLOOR_TOP - FLOOR_THICKNESS - SKIRT_HEIGHT / 2.0, 0.0))
		skirt.name = "Skirt"

	# Außenwände wie building_interiors.wall_segments, nur lokal ab Fußboden.
	# ERDGESCHOSS: geschlossene Wand mit Türlücke – hier steht man auf der Straße, Höhe bringt nichts, und die
	# Kollision des Rohbaus soll massiv bleiben (sie steht bei allen 1.008 Häusern dauerhaft).
	# OBERGESCHOSSE: eine FENSTERFRONT (interior_floors.window_band) aus Sockel, Pfosten und Handlauf. Sie sieht
	# von oben aus wie die bisherige Wand (gleiche Leuchtkante auf gleicher Höhe), lässt aber die Kugel hinaus
	# und herein – mit der vollen Wand schlug jeder Schuss aus dem Fenster nach 2,3 m in der eigenen Fassade ein.
	for normal: Vector3 in SIDES:
		var tangent := normal.cross(Vector3.UP)
		var half_side := MeshFactory.side_half_length(size, normal)
		var center := normal * (MeshFactory.facade_half_extent(size, normal) - thickness / 2.0)
		var ranges := [[-half_side, half_side]]
		var gaps: Array[float] = []
		if has_door:
			if doors.is_empty() and Vector2(normal.x, normal.z) == door_n:
				gaps.append(door_offset)
			for door: Dictionary in doors:
				if door["n"] == Vector2(normal.x, normal.z):
					gaps.append(float(door["offset"]))
			ranges = InteriorFloors.gap_ranges(half_side, gaps)
		# DURCHGÄNGE an dieser Seite: eigene Lückenbreite, nur passable (ein Kiosk-Ausgang ist eine Tür IN der Wand). Ohne
		# Durchgang bleibt es bei der Zeile darüber – bisherige Etagen bitgleich.
		var wide: Array[Vector2] = []
		for portal: Dictionary in story.portals:
			if bool(portal["passable"]) and portal["n"] == Vector2(normal.x, normal.z):
				wide.append(Vector2(float(portal["offset"]), float(portal["width"])))
		if not wide.is_empty():
			for offset in gaps:
				wide.append(Vector2(offset, Config.DOOR_WIDTH))
			ranges = _gap_ranges(half_side, wide)
		for r: Array in ranges:
			var length: float = r[1] - r[0]
			if length < 0.05:
				continue
			var at: Vector3 = center + tangent * ((r[0] + r[1]) / 2.0)
			if has_door:
				story.wall_piece(MeshFactory.wall_box(length, CUTAWAY_WALL_HEIGHT, thickness, normal), at, true, -normal)
			else:
				# Die Brüstung ist die einzige Hülle einer Obergeschoss-Etage, die man von innen sieht und
				# beschießen kann. window_band hängt Sockel, Handlauf, Leuchtkante und Pfosten einzeln an
				# den Etagenknoten; _shell_fixtures macht daraus zerstörbare Objekte (siehe wrap_fixture).
				var first := story.root.get_child_count()
				InteriorFloors.window_band(story.root, story.palette["wall"], story.palette["edge"], normal, at,
					length, thickness, Config.WINDOW_SILL, CUTAWAY_WALL_HEIGHT)
				_shell_fixtures(story, first, "Bruestung")

	# TÜRPFOSTEN und Türlicht (siehe _door_frame). doors trägt die Hausstür an erster Stelle; ist die Liste
	# leer, steht sie noch in door_n/door_offset (ältere Aufrufer).
	if has_door:
		var frames: Array = doors if not doors.is_empty() else [{"n": door_n, "offset": door_offset}]
		for frame: Dictionary in frames:
			_door_frame(story, size, frame["n"], float(frame["offset"]))
	for portal: Dictionary in story.portals:
		_portal_frame(story, size, portal)
	_shell_partitions(story, walls)


## Trennwände bekommen KEINE Leuchtkante (siehe EDGE_ENERGY): Mit einer Neonleiste auf jeder Wandkrone las sich der Grundriss
## als Schaltplan. Die helle Deckkante hält ihn von oben trotzdem lesbar. (Aus _build_shell gelöst: Der Keller baut nur sie.)
static func _shell_partitions(story: Floor, walls: Array[Dictionary]) -> void:
	for wall: Dictionary in walls:
		for segment in _wall_segments(wall):
			var c := segment.get_center()
			story.wall_piece(Vector3(segment.size.x, CUTAWAY_WALL_HEIGHT, segment.size.y), Vector3(c.x, 0.0, c.y), false)


## PORTALRAHMEN eines Durchgangs (siehe KELLER UND DURCHGÄNGE): zwei Pfosten und ein Sturz bis PORTAL_HEIGHT mitten in der
## Außenwand, innen je ein Leuchtstreifen, unter dem Sturz eine Leuchtkante, am Boden eine Leuchtschwelle quer durch die Öffnung
## und davor ein Warnstreifen-Feld, dazu eine Lichtlache in den Raum. Cyan = Durchgang (Brücke, Tunnel), Grün = Ausgang; ein
## nicht begehbarer Durchgang (Kiosk-Ausgang, passable = false) bekommt ein geschlossenes Türblatt mit EXIT-Schild.
## Pfosten samt Streifen sind Festeinbauten wie die Türpfosten (zerschießbar, wrap_fixture); der Sturz ist länger als
## FIXTURE_SPAN_MAX und bleibt unangemeldet. Kein festes Teil über PORTAL_HEIGHT (< CELLAR_CEILING).
static func _portal_frame(story: Floor, size: Vector3, portal: Dictionary) -> void:
	var n: Vector2 = portal["n"]
	var width := float(portal["width"])
	var passable := bool(portal["passable"])
	var normal := Vector3(n.x, 0.0, n.y)      # zeigt nach AUSSEN
	var tangent := normal.cross(Vector3.UP)   # wie die Türlücke in _build_shell
	var thickness := Config.WALL_THICKNESS
	var center := normal * (MeshFactory.facade_half_extent(size, normal) - thickness / 2.0) + tangent * float(portal["offset"])
	var color := PORTAL_PASS if passable else PORTAL_EXIT
	var glow: Material = story.materials.emissive(color, PORTAL_GLOW)
	var dark: Material = story.palette["dark"]
	var depth := thickness + 0.1
	for side: float in [-1.0, 1.0]:
		var at := center + tangent * (side * (width / 2.0 + PORTAL_POST / 2.0))
		var post := story.add(MeshFactory.box(MeshFactory.wall_box(PORTAL_POST, PORTAL_HEIGHT, depth, normal)), dark,
			at + Vector3(0.0, PORTAL_HEIGHT / 2.0, 0.0), true)
		post.name = "PortalPost"
		# Leuchtstreifen auf der Innenseite des Pfostens (zur Öffnung hin), über die ganze Wandtiefe: von oben eine Kante,
		# aus der Schräge eine 2 m hohe Leuchtfläche
		var strip := story.add(MeshFactory.box(MeshFactory.wall_box(0.06, PORTAL_HEIGHT - PORTAL_LINTEL - 0.1, depth + 0.04, normal)),
			glow, at - tangent * (side * (PORTAL_POST / 2.0 + 0.03)) + Vector3(0.0, (PORTAL_HEIGHT - PORTAL_LINTEL) / 2.0, 0.0))
		strip.name = "PortalGlow"
		var wrapped := wrap_fixture([post, strip], "Portalpfosten")
		if not wrapped.is_empty():
			story.fixtures.append(wrapped)
	var lintel := story.add(MeshFactory.box(MeshFactory.wall_box(width + 2.0 * PORTAL_POST, PORTAL_LINTEL, depth, normal)), dark,
		center + Vector3(0.0, PORTAL_HEIGHT - PORTAL_LINTEL / 2.0, 0.0), true)
	lintel.name = "PortalLintel"
	var edge := story.add(MeshFactory.box(MeshFactory.wall_box(width, 0.06, depth + 0.04, normal)), glow,
		center + Vector3(0.0, PORTAL_HEIGHT - PORTAL_LINTEL - 0.03, 0.0))
	edge.name = "PortalGlow"
	# Leuchtschwelle (0,24 m breit – schmaler flimmert sie) innen vor der Öffnung, davor das Warnfeld
	var threshold := story.add(MeshFactory.box(MeshFactory.wall_box(width, 0.02, 0.24, normal)), glow,
		center - normal * (thickness / 2.0 + 0.14) + Vector3(0.0, FLOOR_TOP + 0.01, 0.0))
	threshold.name = "PortalSill"
	var apron_depth := 1.2
	var apron_size := Vector2(apron_depth, width + 0.4) if absf(n.x) > 0.5 else Vector2(width + 0.4, apron_depth)
	var apron := story.add(MeshFactory.plane(apron_size), story.palette["tread"],
		center - normal * (thickness / 2.0 + 0.28 + apron_depth / 2.0) + Vector3(0.0, ZONE_PAINT_Y + 0.004, 0.0))
	apron.name = "PortalApron"
	if not passable:
		# Geschlossenes Türblatt mit EXIT-Schild (Kiosk-Ausgang: Den Durchgang öffnet erst der Transit, Etappe 3)
		var leaf := story.add(MeshFactory.box(MeshFactory.wall_box(width, PORTAL_HEIGHT - PORTAL_LINTEL, 0.12, normal)),
			story.palette["metal"], center + Vector3(0.0, (PORTAL_HEIGHT - PORTAL_LINTEL) / 2.0, 0.0), true)
		leaf.name = "PortalDoor"
		var plate := story.add(MeshFactory.box(MeshFactory.wall_box(0.9, 0.3, 0.16, normal)), glow,
			center - normal * 0.02 + Vector3(0.0, PORTAL_HEIGHT - PORTAL_LINTEL - 0.32, 0.0))
		plate.name = "PortalExit"
		var label := Label3D.new()
		label.name = "PortalExitText"
		label.text = "EXIT"
		label.font_size = 48
		label.pixel_size = 0.006
		label.modulate = Color(0.04, 0.12, 0.06)
		label.outline_size = 0
		label.double_sided = false
		var inward := -normal
		label.rotation.y = atan2(inward.x, inward.z)
		label.position = center - normal * 0.11 + Vector3(0.0, PORTAL_HEIGHT - PORTAL_LINTEL - 0.32, 0.0)
		story.root.add_child(label)
	if Config.INTERIOR_DOOR_SPILL:
		var pool := MeshFactory.light_pool(story.materials.light_pool(color, Config.INTERIOR_DOOR_SPILL_ALPHA * 1.5),
			center, -normal, FLOOR_TOP + 0.03, width * 0.7, width + 1.2)
		pool.name = "PortalSpill"
		if story.cellar:
			_keep_pool(pool)
		story.root.add_child(pool)


## RÜCKWÄNDE hinter hohen Wandmöbeln (Paket C). Die aufgeschnittene Etage zeigt jede Wand nur
## CUTAWAY_WALL_HEIGHT = 1,1 m hoch. Ein Regal, ein Kühlschrank oder eine Rackreihe von 2 m stand mit dem
## oberen Meter FREI vor dem Nachbarraum – aus der Spielkamera sah es aus, als klebte das Möbel in der Luft.
## Die Möbel zu KAPPEN war die naheliegende Lösung und die falsche: Lager, Serverhalle und Hochregal leben
## von ihrer hohen Silhouette. Stattdessen wächst die Wand hinter dem Stück mit – ein Streifen, genau so
## breit wie das Möbel und genau so hoch. Der Raum wirkt dadurch nicht geschlossener: Zwischen zwei Möbeln
## bleibt die Wand auf 1,1 m, und man sieht weiter überall hinein.
static func _back_panels(story: Floor) -> void:
	for spot: Dictionary in story.pieces:
		if not bool(spot.get("wall", false)):
			continue
		var top := float(spot.get("top", 0.0))
		if top <= CUTAWAY_WALL_HEIGHT + 0.3:
			continue
		var rect: Rect2 = spot["rect"]
		var n: Vector2 = spot["n"]
		var pos: Vector2 = spot["pos"]
		# KELLER: An den Außenwänden steht die volle Wand des Liners (bis zur Straße) – ein Streifen davor wäre doppelt.
		# Hinter Möbeln an Trennwänden wächst die Wand wie oben.
		if story.cellar and _on_outer_wall(story, rect, n):
			continue
		# rect ist die Standfläche in Weltachsen: Bei einer Wand entlang Z ist x die Tiefe, y die Breite.
		var sideways := absf(n.x) > 0.5
		var width := rect.size.y if sideways else rect.size.x
		var depth := rect.size.x if sideways else rect.size.y
		var panel := Vector3(0.12, top - CUTAWAY_WALL_HEIGHT + 0.06, width + 0.14) if sideways \
			else Vector3(width + 0.14, top - CUTAWAY_WALL_HEIGHT + 0.06, 0.12)
		var at := pos + n * (depth / 2.0 + 0.02)
		var node := story.add(MeshFactory.box(panel), story.palette["wall"],
			Vector3(at.x, (CUTAWAY_WALL_HEIGHT + top) / 2.0 + 0.02, at.y), true)
		node.name = "BackPanel"


## BODENZONEN (Config.INTERIOR_FLOOR_ZONES). Der Fußboden war je Raum EIN Ton – bei einem 53-m-Erdgeschoss
## eine einzige glatte Fläche über 2800 m². Draußen hat die Straße Pfützen, Abrieb und Markierungen; innen
## gab es nichts dergleichen. Jede Nutzung bekommt darum ihre eigene Bodensprache:
##   Laufweg  – hellere Bahn über die lange Raumachse (Büro, Labor, Klinik, Laden)
##   Warnband – diagonale Streifen am Gassenrand (Lager, Serverhalle)
##   Teppich  – Insel in der Raummitte (Wohnung, Bar, Club)
##   Schmutz  – Fahne vor der Tür, in jeder Nutzung: dort läuft jeder durch
## KEIN rng HIER (siehe Floor._spot_hash): Ein zusätzlicher Wurf würde jede folgende Entscheidung dieser
## Etage verschieben und damit die gesamte Einrichtung umstellen.
## KOSTEN: höchstens ZONE_MAX flache Quads je Etage, und sie zählen ins MESH_BUDGET – sie entstehen vor
## _count_meshes, nehmen der Einrichtung also ehrlich ihren Platz weg.
static func _add_floor_zones(story: Floor, rooms: Array[Rect2], use_key: String) -> void:
	if not Config.INTERIOR_FLOOR_ZONES or rooms.is_empty():
		return
	var order := rooms.duplicate()
	order.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.size.x * a.size.y > b.size.x * b.size.y)
	var kind := "lane"
	match use_key:
		"storage", "server":
			kind = "hazard"
		"flat", "bar", "club":
			kind = "rug"
	var placed := 0
	for i in order.size():
		if placed >= ZONE_MAX - 1:
			break
		var room: Rect2 = order[i]
		if minf(room.size.x, room.size.y) < 2.4:
			continue
		var center := room.get_center()
		var along_x := room.size.x >= room.size.y
		var at := center
		var span := Vector2.ZERO
		var mat: Material = story.palette["lane"]
		var height := ZONE_PAINT_Y
		match kind:
			"rug":
				span = room.size * 0.58
				mat = story.palette["rug"]
				height = ZONE_RUG_Y
			"hazard":
				# Streifen am RAND der Gasse, nicht in der Mitte: Dort stehen Regale und Racks.
				var width := clampf(minf(room.size.x, room.size.y) * 0.16, 0.5, 1.0)
				span = Vector2(room.size.x * 0.9, width) if along_x else Vector2(width, room.size.y * 0.9)
				var side := 1.0 if Floor._spot_hash(room.position, 3.1) > 0.5 else -1.0
				if along_x:
					at.y += side * (room.size.y / 2.0 - width)
				else:
					at.x += side * (room.size.x / 2.0 - width)
				mat = story.palette["hazard"]
			_:
				var width := clampf(minf(room.size.x, room.size.y) * 0.28, 0.9, 1.8)
				span = Vector2(room.size.x * 0.92, width) if along_x else Vector2(width, room.size.y * 0.92)
		var quad := story.add(MeshFactory.plane(span), mat, Vector3(at.x, height, at.y))
		quad.name = "FloorZone"
		placed += 1
	# SCHMUTZFAHNE vor der Tür – die Stelle, an der Innen und Außen aufeinandertreffen. Ohne sie beginnt
	# der Fußboden an der Schwelle wie frisch verlegt.
	if story.door_point != Vector2.ZERO:
		var toward := -story.door_n * 1.5
		var span := Vector2(Config.DOOR_WIDTH + 1.4, 2.6)
		if absf(story.door_n.x) > 0.5:
			span = Vector2(2.6, Config.DOOR_WIDTH + 1.4)
		var smear := story.add(MeshFactory.plane(span), story.palette["grime"],
			Vector3(story.door_point.x + toward.x, ZONE_GRIME_Y, story.door_point.y + toward.y))
		smear.name = "FloorGrime"


## TÜRPFOSTEN (Paket C) und TÜRLICHT (Config.INTERIOR_DOOR_SPILL). Die Türlücke war ein Loch in der Wand:
## kein Rahmen, keine Kante, kein Übergang nach draußen. Zwei Pfosten mit Leuchtstreifen an der Raumseite
## machen daraus einen Eingang; der Lichtfleck davor zeigt von der Straße aus, dass drinnen Licht brennt.
## Der Fleck hängt AM ETAGENKNOTEN, ist also nur zu sehen, solange das Haus offen steht – genau dann, wenn
## man auch hineinsieht.
static func _door_frame(story: Floor, size: Vector3, n: Vector2, offset: float) -> void:
	var normal := Vector3(n.x, 0.0, n.y)      # zeigt nach AUSSEN (siehe _build_shell)
	var thickness := Config.WALL_THICKNESS
	var tangent := normal.cross(Vector3.UP)   # wie die Türlücke in _build_shell (vorher gespiegelt, siehe build)
	var center := normal * (MeshFactory.facade_half_extent(size, normal) - thickness / 2.0) \
		+ tangent * offset
	var height := CUTAWAY_WALL_HEIGHT + 0.14   # einen Hauch über der Schnittkante: der Rahmen steht vor
	var post := Vector3(DOOR_POST, height, thickness + 0.05)
	var strip := Vector3(DOOR_POST_GLOW, height - 0.24, 0.05)
	if absf(n.x) > 0.5:
		post = Vector3(thickness + 0.05, height, DOOR_POST)
		strip = Vector3(0.05, height - 0.24, DOOR_POST_GLOW)
	for side: float in [-1.0, 1.0]:
		var at := center + tangent * (side * (Config.DOOR_WIDTH / 2.0 + DOOR_POST / 2.0))
		var body := story.add(MeshFactory.box(post), story.palette["dark"],
			at + Vector3(0.0, height / 2.0, 0.0), true)
		body.name = "DoorPost"
		var lit := story.add(MeshFactory.box(strip), story.palette["neon"],
			at - normal * (thickness / 2.0 + 0.02) + Vector3(0.0, height / 2.0 - 0.06, 0.0))
		lit.name = "DoorGlow"
		# Pfosten UND Leuchtstreifen sind EIN Festeinbau: Sie stecken ineinander, und wer den Pfosten
		# zerschießt, soll nicht dessen Glimmstreifen frei in der Luft stehen lassen. _smash_furniture
		# nimmt leuchtenden Kindern dabei das Material – der Streifen geht also mit dem Pfosten aus.
		var wrapped := wrap_fixture([body, lit], "Tuerpfosten")
		if not wrapped.is_empty():
			story.fixtures.append(wrapped)
	if Config.INTERIOR_DOOR_SPILL:
		var pool := MeshFactory.light_pool(
			story.materials.light_pool(story.palette["neon_color"], Config.INTERIOR_DOOR_SPILL_ALPHA),
			center, normal, FLOOR_TOP + 0.03, Config.DOOR_WIDTH * 0.85, Config.DOOR_WIDTH + 1.2)
		pool.name = "DoorSpill"
		story.root.add_child(pool)


## Die frisch von window_band angehängten Teile einer Fensterfront zu Festeinbauten machen: Jedes Mesh
## wird ein eigenes Objekt. EINS je Mesh und nicht eines je Front, weil der Trefferzylinder aus der
## Stellfläche kommt – eine ganze Front wäre ein Zylinder über die halbe Etage (siehe FIXTURE_SPAN_MAX).
## Die Pfosten (12 cm) kommen damit durch, Sockel, Handlauf und Leuchtkante nur an kurzen Seiten; an einer
## 53-m-Halle bleiben diese drei Bänder unangemeldet und damit unzerstörbar.
static func _shell_fixtures(story: Floor, first: int, fixture_name: String) -> void:
	var fresh: Array[Node3D] = []
	for i in range(first, story.root.get_child_count()):
		var child := story.root.get_child(i)
		if child is Node3D:
			fresh.append(child as Node3D)
	for part: Node3D in fresh:
		var wrapped := wrap_fixture([part], fixture_name)
		if not wrapped.is_empty():
			story.fixtures.append(wrapped)


## Aus vorhandenen Meshes EINEN zerstörbaren Festeinbau machen (Fensterfront, Türpfosten, Aufzugstür,
## Deckenrig, Ventilator): Die Teile ziehen unter einen neuen Node3D, dessen Ursprung mittig auf der
## UNTERKANTE der Teile sitzt. Genau diesen Punkt liest combat/props.gd als Fußpunkt (node.global_position),
## und von dort baut es den Trefferzylinder nach oben. Ein Wrapper am ETAGENBODEN wäre für alles falsch,
## was nicht auf dem Boden steht: Ein Geländerpfosten beginnt auf 0,45 m, ein Deckenventilator auf 2,64 m –
## mit Fußpunkt 0 bekämen beide einen Zylinder vom Fußboden bis zu sich hinauf, und jeder Schuss quer durch
## den leeren Raum darunter schlüge in ihnen ein.
## Die Teile müssen KINDER DESSELBEN KNOTENS sein; der Wrapper hängt sich an ihre Stelle, die Weltlage
## ändert sich nicht (er dreht und skaliert nicht, es zieht nur die Position um).
## Liefert {"node", "rect", "top"} – dasselbe Format wie ein Stellplatz (siehe Floor.pieces), damit der
## Aufrufer Festeinbauten und Möbel über denselben Weg anmelden kann. Leeres Wörterbuch, wenn nichts zu
## bündeln ist oder das Teil länger als FIXTURE_SPAN_MAX ist.
static func wrap_fixture(parts: Array, fixture_name: String) -> Dictionary:
	var solid: Array[Node3D] = []
	var parent: Node = null
	var box := AABB()
	for part in parts:
		if not (part is Node3D) or not is_instance_valid(part):
			continue
		var node: Node3D = part
		if parent == null:
			parent = node.get_parent()
		if parent == null or node.get_parent() != parent:
			continue
		var reach: AABB = _part_box(node)
		box = reach if solid.is_empty() else box.merge(reach)
		solid.append(node)
	if solid.is_empty() or parent == null:
		return {}
	if maxf(box.size.x, box.size.z) > FIXTURE_SPAN_MAX:
		return {}
	var wrapper := Node3D.new()
	wrapper.name = fixture_name
	var middle := box.get_center()
	wrapper.position = Vector3(middle.x, box.position.y, middle.z)
	parent.add_child(wrapper)
	for node: Node3D in solid:
		var keep := node.transform
		parent.remove_child(node)
		wrapper.add_child(node)
		node.transform = keep
		node.position -= wrapper.position
	# Mindestmaß 6 cm: Eine Leuchtkante ist 5 cm dick, und ein Prop mit Stellfläche 0 bekäme Radius 0 –
	# es wäre angemeldet und trotzdem nie zu treffen.
	var span := Vector2(maxf(box.size.x, 0.06), maxf(box.size.z, 0.06))
	return {"node": wrapper, "rect": Rect2(-span / 2.0, span), "top": maxf(box.size.y, 0.06)}


## Maße eines Teils im Raum seines ELTERNKNOTENS – aus dem Mesh, nicht aus dem Namen. Ein Knoten OHNE
## eigenes Mesh wird über seine Kinder gemessen: Der Deckenventilator ist ein Spinner mit Nabe und vier
## Blättern, ohne diesen Zweig wäre er ein Punkt und bekäme einen 6-cm-Trefferzylinder.
static func _part_box(node: Node3D) -> AABB:
	var box := AABB(node.position, Vector3.ZERO)
	var found := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = node.transform * (node as MeshInstance3D).mesh.get_aabb()
		found = true
	for child in node.get_children():
		if not (child is MeshInstance3D) or (child as MeshInstance3D).mesh == null:
			continue
		var mesh_node: MeshInstance3D = child
		var sub: AABB = node.transform * (mesh_node.transform * mesh_node.mesh.get_aabb())
		box = sub if not found else box.merge(sub)
		found = true
	return box


# ==============================================================================
#  EINRICHTUNG
# ==============================================================================
## Jede Nutzung hat eine HANDSCHRIFT, die man bei 50° Kameraneigung aus 12 bis 70 m erkennt – nicht an
## Kleinteilen, sondern an SILHOUETTE, LICHTSIGNATUR und WIEDERHOLUNG: Büro = Reihen gleich ausgerichteter
## Viererblöcke mit leuchtenden Monitoren, Lager = Regalgassen mit Kistenstapeln, Klinik = weiße Betten an
## heller Wand, Serverhalle = dunkle Rackreihen mit cyanen Schlitzen, Club = Leuchtkacheln und Neonsaum.
## Deshalb kommt der Hauptbestand jeder Etage aus einem REIHENRASTER (Floor.raster: so viele Blöcke, wie in
## die Zelle passen, alle gleich ausgerichtet), die Wandmöbel aus WANDREIHEN (Floor.wall_run), und erst zum
## Schluss füllt eine _fill-Funktion den Rest mit Kleinmöbeln, bis nichts mehr Platz findet. Ein Möbel =
## EIN Stellplatz: put() gruppiert alle Meshes unter einem Knoten, das ganze Stück kippt beim Umrennen.
##
## ZONEN: Eine Etage ohne Trennwände (Erdgeschoss, GROUND_FLOOR_PARTITIONS = false, bis 53 x 53 m) wird mit
## Floor.slice() in Zonen ohne Wand geschnitten – Lobby vor der Tür, Großraum dahinter; Verkaufsfläche vorn,
## Lager hinten; Wartezone, Stationen, OP. Sonst stünde in einer 2800-m²-Halle eine Grundausstattung und
## der Rest wäre Streuung.
##
## Alle Maße sind FEST (Konstanten unten): MeshFactory cacht nach exakten Maßen, jede gewürfelte Größe wäre
## ein neues Mesh im Cache und ein Draw Call mehr. Längen, die vom Raum abhängen (Tresen, Regal- und
## Rackreihen), sind auf 0,5 m gerastet. Maße, die auch interior_detail.gd benutzt (Monitor, Tastatur,
## Stuhl, Blumentopf, Blattwerk, Teppich), sind absichtlich identisch – ein Mesh für beide.
##
## MESH_BUDGET: Deckel je Etage EINSCHLIESSLICH Hülle (Boden, Wände, Fensterfronten – build() zählt sie nach
## _build_shell ein). Die Rastermengen (Floor.fit) hören auf, wenn er erreicht ist, at_wall und island liefern
## dann nichts mehr. Gemessen (Autoload-Test, 103 Etagen): 13 bis 16 µs je Mesh (Knoten anlegen, einhängen,
## Stellplatz prüfen) – 1650 Meshes sind 22 bis 26 ms Bauzeit, und eine beim Betreten gebaute Säule aus acht
## Etagen soll nicht sichtbar haken. Die 53-x-53-m-Hallen (2800 m²) bleiben damit bei 0,5 bis 0,6 Meshes je m²
## statt der 0,67 kleinerer Etagen; alles unter 1800 m² erreicht die volle Dichte.
##
## ZONENPLANER (interior_zones.gd): Das Reihenraster über die GANZE Halle war der Fehler – 2800 m² Büro waren
## siebzig gleiche Viererblöcke in einer Richtung ("so viele tische? lieblos ist das"). Jede Zelle ab ZONED_AREA
## geht deshalb an InteriorZones.furnish(): Hauptgasse von Tür oder Aufzug, Nebengassen, Zonen von 7 bis 17 m
## mit je einem THEMA aus den Vignetten-Dateien (interior_vignettes_work.gd / _life.gd), Farbfeld, Kanten-
## behandlung, Holo-Features an den Gassenkreuzungen. Was VOR dem Planer gestellt wird, bleibt stehen und ist
## für ihn gesperrt: die Lobby vor der Außentür (Empfang, Wartezone, Kassenreihe, Ladentheke), die Garderobe
## des Clubs, der Leitstand der Serverhalle. Die Bausteine und Raster hier unten richten nur noch KLEINE
## Räume ein (unter ZONED_AREA) – und auch die nur noch zum Teil: Ein kleiner Raum wird gewürfelt zum
## THEMENRAUM (_themed_room: eine Zone, ein Thema aus den Vignetten-Dateien, danach die _fill-Funktion der
## Nutzung als Auffüllung). Die _fill-Funktionen füllen nur noch kleine Räume auf, klassische wie Themenräume.
const MESH_BUDGET := 1650
const ZONED_AREA := 120.0          # ab dieser Zellenfläche richtet der Zonenplaner ein, nicht mehr das Raster
const ZONED_MIN_SIDE := 6.0        # ... aber nur, wenn die Zelle mindestens so breit ist (siehe _wants_zones)
const ROOM_THEME_AREA := 16.0      # THEMENRAUM (siehe _themed_room): kleinster Raum, der ein Thema bekommen kann ...
const ROOM_THEME_SIDE := 4.0       # ... so breit muss er sein (kleinste min_side der Vignetten-Themen) ...
const ROOM_THEME_LONG := 17.0      # ... und höchstens so lang (wie die größte Zone des Planers)
const ROOM_THEME_CHANCE := 0.6     # Anteil der passenden Räume, die ein Thema statt der klassischen Bausteine bekommen
const HOLO_ROOM_MIN := 40.0        # kleinster Raum, der ein GROSSES Holo-Feature bekommt (siehe _holo_rooms)
const HOLO_SMALL_ROOM := 12.0      # kleinster Raum, der vorab ein kleines Holo-Stück bekommt
const HOLO_ROOMS_MAX := 4          # so viele Räume je Etage bekommen vorab ein Hologramm (je 3 bis 6 Meshes)
const LOBBY_DEPTH := 5.5           # Zone vor der Außentür (Empfang, Wartezone, Kassen)
const BACK_DEPTH := 6.0            # Lagerzone an der Rückwand einer Halle

## --- Sitzen und Arbeiten ------------------------------------------------------------------------------
const SEAT := Vector3(0.45, 0.5, 0.45)          # Stuhl (Maß des Detailpasses)
const SEAT_BACK := Vector3(0.42, 0.5, 0.08)     # Lehne quer zu z
const SEAT_BACK_X := Vector3(0.08, 0.5, 0.42)   # Lehne quer zu x (Stühle an den Tischenden)
const MONITOR := Vector3(0.5, 0.35, 0.04)
const KEYBOARD := Vector3(0.4, 0.03, 0.15)
const PAPER := Vector3(0.22, 0.05, 0.3)
const DESK_2 := Vector3(3.2, 0.75, 0.8)         # zwei Plätze nebeneinander; der Viererblock hat zwei davon Rücken an Rücken
const DESK_1 := Vector3(1.6, 0.75, 0.8)
const DESK_SCREEN := Vector3(3.2, 0.4, 0.04)    # niedrige Trennwand zwischen den Reihen eines Viererblocks
const MEETING_TABLE := Vector3(3.0, 0.75, 1.2)
const WALL_SCREEN := Vector3(1.8, 1.0, 0.06)
const WHITEBOARD := Vector3(1.6, 1.0, 0.04)
const SIDEBOARD := Vector3(1.6, 0.8, 0.5)
const SHELF_BACK := Vector3(1.9, 2.0, 0.08)     # Regal: Rückwand, zwei Seiten, drei Böden mit Reihen darauf (von oben lesbar)
const SHELF_SIDE := Vector3(0.06, 2.0, 0.45)
const SHELF_BOARD := Vector3(1.84, 0.04, 0.4)
const SHELF_ROW := Vector3(1.7, 0.28, 0.3)
const FILING := Vector3(0.5, 1.3, 0.6)
const LOCKER := Vector3(0.45, 1.9, 0.5)
const PRINTER_BASE := Vector3(1.2, 0.7, 0.6)
const PRINTER := Vector3(0.6, 0.4, 0.5)
const CARTON := Vector3(0.35, 0.25, 0.25)
const COOLER := Vector3(0.35, 1.0, 0.35)        # Wasserspender-Sockel
const VENDING := Vector3(0.9, 1.9, 0.7)
const VENDING_FACE := Vector3(0.7, 1.2, 0.04)
const RACK := Vector3(0.7, 2.0, 0.8)            # Serverschrank im Büro
const LED := Vector3(0.06, 0.06, 0.02)
## --- Empfang und Lobby --------------------------------------------------------------------------------
const LOGO_WALL := Vector3(3.6, 2.2, 0.15)
const LOGO := Vector3(1.8, 0.35, 0.04)
const RECEPTION := Vector3(2.6, 1.05, 0.7)
const RECEPTION_TOP := Vector3(2.6, 0.03, 0.72)
const SOFA_2 := Vector3(1.6, 0.45, 0.7)         # Zweisitzer (Wartezone, VIP)
const SOFA_2_BACK := Vector3(1.6, 0.4, 0.2)
const SIDE_TABLE := Vector3(0.5, 0.45, 0.5)
## --- Küche und Wohnen ---------------------------------------------------------------------------------
const COUNTER := Vector3(2.4, 0.9, 0.6)         # Küchenzeile, Rückbuffet-Arbeitsfläche
const COUNTER_S := Vector3(1.8, 0.9, 0.6)
const CABINETS := Vector3(2.4, 0.6, 0.35)       # Hängeschränke
const CABINETS_S := Vector3(1.8, 0.6, 0.35)
const FRIDGE := Vector3(0.6, 1.8, 0.6)
const STOVE := Vector3(0.6, 0.04, 0.5)
const SINK := Vector3(0.5, 0.06, 0.4)
const HOOD := Vector3(0.6, 0.3, 0.45)
const MICROWAVE := Vector3(0.5, 0.3, 0.4)
const TABLE := Vector3(1.6, 0.75, 0.9)          # Esstisch
const TABLE_S := Vector3(0.9, 0.75, 0.9)
const SOFA_3 := Vector3(2.2, 0.45, 0.9)
const SOFA_3_BACK := Vector3(2.2, 0.4, 0.25)
const SOFA_ARM := Vector3(0.25, 0.55, 0.9)
const CUSHION := Vector3(0.4, 0.12, 0.4)
const COFFEE_TABLE := Vector3(0.9, 0.4, 0.5)
const LOWBOARD := Vector3(1.6, 0.45, 0.4)
const TV := Vector3(1.4, 0.8, 0.06)
const TV_S := Vector3(1.2, 0.7, 0.06)
const TV_SHELF := Vector3(0.4, 1.2, 0.3)
const ARMCHAIR := Vector3(0.9, 0.45, 0.9)
const ARMCHAIR_BACK := Vector3(0.9, 0.4, 0.25)
const BOOKCASE_BACK := Vector3(1.3, 2.0, 0.06)  # Bücherwand wie das Regal: Rückwand, Seiten, Böden, Bücherreihen
const BOOKCASE_SIDE := Vector3(0.06, 2.0, 0.4)
const BOOKCASE_BOARD := Vector3(1.18, 0.04, 0.36)
const BOOKS := Vector3(1.1, 0.25, 0.3)
const BIKE_FRAME := Vector3(0.9, 0.5, 0.06)
const CRATE_STACK := Vector3(0.5, 0.4, 0.5)     # Umzugskarton
## --- Schlafen und Bad ---------------------------------------------------------------------------------
const BED_D := Vector3(1.6, 0.4, 2.0)           # Doppelbett: Gestell
const BED_D_MATTRESS := Vector3(1.5, 0.12, 1.9)
const BED_D_BLANKET := Vector3(1.5, 0.1, 1.2)
const BED_S := Vector3(1.0, 0.4, 2.0)           # Einzelbett
const BED_S_MATTRESS := Vector3(0.9, 0.12, 1.9)
const BED_S_BLANKET := Vector3(0.9, 0.1, 1.2)
const PILLOW := Vector3(0.6, 0.12, 0.4)
const NIGHTSTAND := Vector3(0.45, 0.55, 0.45)
const WARDROBE := Vector3(1.7, 2.0, 0.6)
const WARDROBE_S := Vector3(1.1, 2.0, 0.6)
const MIRROR := Vector3(0.5, 1.6, 0.03)
const DRESSER := Vector3(1.0, 0.8, 0.5)
const SHOWER_TRAY := Vector3(0.9, 0.1, 0.9)
const SHOWER_GLASS := Vector3(0.9, 1.1, 0.04)
const TOILET := Vector3(0.4, 0.4, 0.6)
const TOILET_TANK := Vector3(0.4, 0.4, 0.15)
const VANITY := Vector3(0.7, 0.8, 0.5)
const WASHER := Vector3(0.6, 0.85, 0.6)
const WASHER_DOOR := Vector3(0.45, 0.45, 0.03)
const TUB := Vector3(1.7, 0.55, 0.75)
const TUB_WATER := Vector3(1.5, 0.04, 0.55)
const CABIN_WALL := Vector3(2.0, 1.1, 0.08)     # Nasszelle im Loft: vier halbhohe Wände wie die Trennwände
const CABIN_WALL_SIDE := Vector3(0.08, 1.1, 1.84)
const CABIN_WALL_DOOR := Vector3(0.08, 1.1, 1.0)
const CABIN_EDGE := Vector3(2.04, 0.05, 0.1)
const CABIN_EDGE_SIDE := Vector3(0.1, 0.05, 1.88)
const CABIN_EDGE_DOOR := Vector3(0.1, 0.05, 1.04)
const TOWEL := Vector3(0.3, 0.4, 0.05)
const COAT_RAIL := Vector3(0.9, 0.2, 0.05)
const COAT := Vector3(0.3, 0.6, 0.15)
const SHOE_RACK := Vector3(0.8, 0.3, 0.3)
## --- Labor --------------------------------------------------------------------------------------------
const BENCH := Vector3(3.0, 0.9, 1.0)
const SAMPLE_RACK := Vector3(0.4, 0.25, 0.3)
const HOOD_BODY := Vector3(1.5, 2.2, 0.8)       # Abzug
const HOOD_SASH := Vector3(1.3, 0.9, 0.04)
const HOOD_LIGHT := Vector3(1.3, 0.06, 0.1)
const LAB_FRIDGE := Vector3(0.8, 2.0, 0.7)
const LAB_FRIDGE_DOOR := Vector3(0.6, 1.4, 0.04)
const GAS_FRAME := Vector3(1.1, 0.1, 0.4)
const CONSOLE := Vector3(1.6, 1.2, 0.6)
const CONSOLE_SCREEN := Vector3(1.3, 0.5, 0.05)
const LAB_CABINET := Vector3(1.4, 0.9, 0.5)
## --- Lager --------------------------------------------------------------------------------------------
const UPRIGHT := Vector3(0.1, 2.4, 1.1)         # Regalständer
const SHELF_4 := Vector3(4.0, 0.06, 1.0)        # Regalböden der 4-m- und 6-m-Reihen
const SHELF_6 := Vector3(6.0, 0.06, 1.0)
const CRATE_L := Vector3(1.0, 0.8, 0.8)
const CRATE_M := Vector3(1.0, 0.7, 0.8)
const CRATE_S := Vector3(0.6, 0.45, 0.6)
const PALLET := Vector3(1.2, 0.15, 0.8)
const CAGE_SIDE := Vector3(0.04, 0.9, 0.8)
const CAGE_BACK := Vector3(1.0, 0.9, 0.04)
const CAGE_GOODS := Vector3(0.8, 0.6, 0.6)
const FORK_BODY := Vector3(1.0, 1.0, 1.6)
const FORK_ROOF := Vector3(1.0, 0.06, 1.2)
const FORK_POST := Vector3(0.08, 1.1, 0.08)
const FORK_MAST := Vector3(0.1, 2.2, 0.1)
const FORK_TINE := Vector3(0.12, 0.05, 1.1)
const FORK_SEAT := Vector3(0.5, 0.4, 0.5)
const FORK_WEIGHT := Vector3(0.9, 0.6, 0.4)
const BELT := Vector3(4.0, 0.08, 0.6)           # Förderband
const BELT_FRAME := Vector3(4.0, 0.6, 0.5)
const BELT_DRUM := Vector3(0.15, 0.25, 0.62)    # Umlenktrommel an jedem Ende (Kasten: put() legt Zylinder nur entlang x)
const PARCEL := Vector3(0.4, 0.3, 0.4)
const JACK := Vector3(0.5, 0.3, 1.1)
const JACK_HANDLE := Vector3(0.08, 0.9, 0.08)
const EXIT := Vector3(0.3, 0.12, 0.08)
const DRUM_LID := 0.26
## --- Bar und Club -------------------------------------------------------------------------------------
const BEER_TOWER := Vector3(0.3, 0.35, 0.15)
const BOTTLES := Vector3(0.6, 0.3, 0.15)        # ein Block Flaschen im Rückbuffet
const BOOTH_BENCH := Vector3(2.0, 0.5, 0.5)
const BOOTH_BACK := Vector3(2.0, 0.6, 0.12)
const BOOTH_SIDE := Vector3(0.5, 0.5, 1.0)
const BOOTH_TABLE := Vector3(1.0, 0.7, 0.6)
const STAGE_S := Vector3(2.8, 0.4, 1.6)         # Barbühne
const STAGE_S_RIM := Vector3(2.84, 0.05, 0.15)
const CURTAIN := Vector3(2.8, 1.8, 0.1)
const SPEAKER := Vector3(0.5, 0.8, 0.5)
const DJ_DESK := Vector3(1.6, 0.9, 0.7)
const MIXER := Vector3(0.4, 0.08, 0.3)
const DJ_STRIP := Vector3(1.4, 0.05, 0.05)
const POOL := Vector3(2.4, 0.8, 1.3)
const LAMP_SHADE := Vector3(0.6, 0.15, 0.3)
const SLOT := Vector3(0.6, 1.8, 0.6)            # Spielautomat
const SLOT_SCREEN := Vector3(0.45, 0.6, 0.04)
const JUKEBOX := Vector3(0.8, 1.5, 0.6)
const JUKEBOX_FACE := Vector3(0.6, 0.5, 0.04)
const SIGN := Vector3(1.6, 0.4, 0.06)
const STAGE := Vector3(3.4, 0.5, 2.2)           # Clubbühne
const STAGE_RIM := Vector3(3.44, 0.06, 0.2)
const BACKDROP := Vector3(3.4, 2.4, 0.1)
const LED_BAR := Vector3(0.2, 2.0, 0.04)
const STEP := Vector3(1.0, 0.25, 0.4)
const TOWER := Vector3(0.6, 1.2, 0.6)           # Lautsprecher auf der Bühne
const TOWER_TALL := Vector3(0.7, 2.2, 0.7)      # Lautsprecherturm
const MEMBRANE := Vector3(0.5, 0.5, 0.05)
const VIP_DECK := Vector3(3.4, 0.3, 2.6)
const VIP_SIDE := Vector3(0.7, 0.45, 1.4)
const ROPE := Vector3(2.8, 0.05, 0.05)
const TRUSS_BEAM := Vector3(3.6, 0.1, 0.1)
const SPOT := Vector3(0.25, 0.25, 0.3)
const LENS := Vector3(0.2, 0.2, 0.04)
const COAT_COUNTER := Vector3(1.8, 1.05, 0.5)
const COAT_BAR := Vector3(1.6, 0.05, 0.05)
const COAT_POST := Vector3(0.06, 1.9, 0.06)
## --- Laden und Kaufhaus -------------------------------------------------------------------------------
const SHOP_COUNTER := Vector3(2.2, 1.0, 0.7)
const GONDOLA := Vector3(2.3, 1.6, 0.1)
const GONDOLA_GOODS := Vector3(2.1, 0.35, 0.4)
const WALL_RACK := Vector3(1.8, 1.6, 0.1)
const WALL_GOODS := Vector3(1.6, 0.35, 0.4)
const DISPLAY := Vector3(1.3, 0.8, 0.9)
const DISPLAY_GOODS := Vector3(1.1, 0.3, 0.7)
const SHOP_FRIDGE := Vector3(1.4, 2.0, 0.7)
const SHOP_FRIDGE_DOOR := Vector3(1.2, 1.4, 0.05)
const PYLON_FACE := Vector3(0.5, 0.9, 0.04)
const BASKET := Vector3(0.4, 0.22, 0.3)
const TROLLEY := Vector3(0.5, 0.9, 0.8)
const TROLLEY_BAR := Vector3(0.5, 0.05, 0.05)
const TILL := Vector3(2.4, 1.05, 0.7)
const TILL_TOP := Vector3(2.4, 0.04, 0.72)
const TILL_BELT := Vector3(1.2, 0.04, 0.4)
const BOOTHS := Vector3(2.2, 2.2, 1.0)          # Umkleiden (zwei Kabinen)
const BOOTH_CURTAIN := Vector3(0.9, 2.0, 0.06)
const BOOTHS_STRIP := Vector3(2.2, 0.05, 0.08)
const ESCALATOR_BAND := Vector3(2.6, 0.1, 1.0)
const ESCALATOR_GLASS := Vector3(2.6, 0.9, 0.04) # Balustrade unter dem Handlauf (sonst schwebte der Handlauf)
const PODIUM := Vector3(1.4, 0.2, 1.4)
const RAIL_CLOTHES := Vector3(1.5, 0.9, 0.45)
const BENCH_SEAT := Vector3(1.7, 0.45, 0.5)     # Sitzbank (Kaufhaus, Klinik-Wartezone)
const BENCH_BACK := Vector3(1.7, 0.4, 0.1)
const PLANTER := Vector3(0.6, 0.5, 0.6)
const PRICE_SIGN := Vector3(0.4, 0.3, 0.02)     # Leuchtschild am Gondelende
## --- Klinik -------------------------------------------------------------------------------------------
const WARD_BED := Vector3(1.0, 0.5, 2.0)
const WARD_BLANKET := Vector3(0.95, 0.12, 1.3)
const WARD_PILLOW := Vector3(0.7, 0.14, 0.35)
const WARD_TABLE := Vector3(0.45, 0.6, 0.45)
const WARD_MONITOR := Vector3(0.35, 0.28, 0.04)
const CURTAIN_WARD := Vector3(0.06, 1.8, 1.9)
const CURTAIN_RAIL := Vector3(0.1, 0.06, 1.9)
const OR_TABLE := Vector3(0.7, 0.85, 2.0)
const OR_ARM := Vector3(1.2, 0.06, 0.06)
const ANESTHESIA := Vector3(0.6, 1.3, 0.6)
const TRAY_TABLE := Vector3(0.6, 0.9, 0.4)
const TRAY := Vector3(0.5, 0.04, 0.3)
const STATION := Vector3(2.2, 1.05, 0.6)
const STATION_RETURN := Vector3(0.6, 1.05, 1.0)
const STATION_TOP := Vector3(2.2, 0.03, 0.62)
const MED_CABINET := Vector3(0.8, 2.0, 0.5)
const MED_DOOR := Vector3(0.6, 1.4, 0.04)
const WHEELCHAIR_SEAT := Vector3(0.5, 0.45, 0.5)
const WHEELCHAIR_BACK := Vector3(0.5, 0.5, 0.06)
const XRAY := Vector3(1.0, 0.7, 0.05)
const CART := Vector3(0.6, 0.9, 0.5)
const CART_SCREEN := Vector3(0.45, 0.3, 0.04)
const BASIN := Vector3(0.6, 0.12, 0.4)
const BASIN_BASE := Vector3(0.8, 0.85, 0.5)
const COUCH := Vector3(0.8, 0.8, 1.9)
const COUCH_LIGHT := Vector3(0.7, 0.06, 1.2)
## --- Serverhalle --------------------------------------------------------------------------------------
const RACK_CAP := Vector3(0.1, 2.0, 0.92)
const CRAC := Vector3(1.2, 2.2, 0.9)
const CRAC_GRILLE := Vector3(1.0, 1.6, 0.04)
const OPS_DESK := Vector3(3.0, 0.75, 0.8)
const OPS_WALL := Vector3(3.0, 1.6, 0.1)
const OPS_TILE := Vector3(0.85, 0.5, 0.04)
const UPS := Vector3(1.5, 1.4, 0.9)
const UPS_VENT := Vector3(1.3, 0.05, 0.7)
const TAPE := Vector3(0.8, 2.0, 0.9)
const TAPE_DOOR := Vector3(0.6, 1.4, 0.04)
const PATCH := Vector3(2.0, 1.0, 0.1)
const PATCH_STRIP := Vector3(1.8, 0.06, 0.02)


# ------------------------------------------------------------------------------
#  Bausteine (jeder setzt in EINEN bestehenden Stellplatz)
# ------------------------------------------------------------------------------

## Themenschlüssel des Zonenplaners für diese Etage: die Nutzung – nur ein KELLERLAGER fragt nach "cellar" (Heizraum,
## Generatoren, Tanklager, dazu Lagerthemen; interior_vignettes_work.THEMES). Alle anderen Etagen wie bisher.
static func _zone_key(f: Floor) -> String:
	return "cellar" if f.cellar and f.use_key == "storage" else f.use_key


## Geht diese Zelle an den Zonenplaner? Groß genug, nicht schlauchförmig (ein 4 x 50 m langer Hinterraum ergäbe
## eine Kette zu schmaler Zonen, in die kein Thema passt – er bleibt klassisch: Paletten und Regale an der Wand),
## und die Vignetten kennen die Nutzung.
static func _wants_zones(f: Floor, cell: Rect2) -> bool:
	if cell.get_area() < ZONED_AREA or minf(cell.size.x, cell.size.y) < ZONED_MIN_SIDE:
		return false
	return InteriorZones.has_themes(_zone_key(f))


## Zelle vom Zonenplaner einrichten lassen: große als Grundriss aus Zonen und Gassen, kleine – gewürfelt, siehe
## _themed_room – als EINE Zone mit einem Thema. false = der Aufrufer richtet sie klassisch ein.
static func _zoned(f: Floor, cell: Rect2) -> bool:
	if _wants_zones(f, cell):
		InteriorZones.furnish(f, cell, _zone_key(f))
		return true
	return _themed_room(f, cell)


## THEMENRAUM: Ein kleiner Raum (unter ZONED_AREA) wird mit ROOM_THEME_CHANCE nicht klassisch eingerichtet,
## sondern als EINE Zone mit einem Thema der Vignetten-Dateien (Farbfeld über den ganzen Raum, keine Gassen).
## Warum: 53 % der Häuser der Stadt haben unter 120 m² Etagenfläche, und auch eine 500-m²-Klinik mit Mittelflur
## hat keinen Raum über 120 m² – dort liefen NUR die klassischen Bausteine. Gemessen: Büro, Labor und Serverraum
## 9 x 12 m hatten bei zwei von drei Seeds dasselbe Inventar, nur anders gestellt. Die klassischen Bausteine
## bleiben für die übrigen Räume (und für alles, in das kein Thema passt); so mischt jede Etage beides.
## Nicht: Flure, Kammern unter ROOM_THEME_AREA / ROOM_THEME_SIDE und Schläuche über ROOM_THEME_LONG (ein Thema
## über 5 x 40 m wäre wieder ein Teppich). Im größten Raum der Etage nur, wenn die HANDSCHRIFT der Nutzung
## hineinpasst (InteriorZones.fits_room) – sonst behält er den klassischen Tresen, die Bühne, die Bettenreihe.
static func _themed_room(f: Floor, cell: Rect2) -> bool:
	var short := minf(cell.size.x, cell.size.y)
	if cell.get_area() < ROOM_THEME_AREA or short < ROOM_THEME_SIDE or maxf(cell.size.x, cell.size.y) > ROOM_THEME_LONG:
		return false
	if f.is_corridor(cell):
		return false
	var main := f.cells_by_area()[0].grow(0.02).encloses(cell)
	if not InteriorZones.fits_room(_zone_key(f), cell, main):
		return false
	if f.rng.randf() >= ROOM_THEME_CHANCE:
		return false
	if not InteriorZones.furnish_room(f, cell, _zone_key(f), main):
		return false
	# Auffüllen: Die Vignetten sind für offene Zonen von 5,5 bis 17 m gebaut; in einem 4,5-m-Zimmer mit Türlücke
	# und Aufzug stellen sie oft nur drei, vier Stücke (gemessen 0,15 bis 0,4 Meshes je m², klassisch 0,6 bis 1,0).
	# Die klassische Restfüllung der Nutzung macht den Raum voll – das ist alles, wofür sie noch da ist.
	_room_fill(f, cell)
	return true


## Klassische Restfüllung eines Raums nach Nutzung (Kleinmöbel an den Wänden, bis nichts mehr passt).
static func _room_fill(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	match f.use_key:
		"office":
			_office_fill(f, cell)
		"flat":
			_flat_fill(f, cell)
		"lab":
			_lab_fill(f, cell)
		"storage":
			_storage_fill(f, cell)
		"bar":
			_bar_fill(f, cell, m["fabric"])
		"club":
			_bar_fill(f, cell, m["velvet"])
		"shop", "verkauf":
			_shop_fill(f, cell)
		"klinik":
			_klinik_fill(f, cell, [m["white"], m["mint"], m["white"]])
		"server":
			_server_fill(f, cell)


## HAUPTGASSE FREIHALTEN: Was der Baukasten VOR dem Zonenplan an eine Wand der Zelle stellt (Kassenreihe,
## Ladentheke, Garderobe, Leitstand), darf nicht am Wandende der künftigen Hauptgasse landen – der Planer kennt
## die Stücke zwar und weicht mit den Nebengassen aus, die Hauptgasse aber soll auf Tür oder Aufzug zeigen und hat
## in schmalen Zellen keinen Spielraum. Deshalb fragt der Baukasten die Gasse vorab ab (InteriorZones.main_lane),
## sperrt den Streifen, stellt seine Stücke und gibt ihn mit Floor.unguard() wieder frei.
static func _guard_lane(f: Floor, cell: Rect2) -> void:
	if not _wants_zones(f, cell):
		return
	var lane: Rect2 = InteriorZones.main_lane(f, cell)
	if lane.has_area():
		f.guard(lane)


## Alle Zellen, die der Zonenplaner übernimmt, einrichten lassen und zurückgeben – der Aufrufer überspringt sie.
static func _zone_cells(f: Floor, cells: Array[Rect2]) -> Array[Rect2]:
	var zoned: Array[Rect2] = []
	for cell in cells:
		if _zoned(f, cell):
			zoned.append(cell)
	return zoned


## "hologramme auch im innenraum, cyberpunk überall": JEDE Etage bekommt Hologramme, nicht nur die Hallen des
## Zonenplaners. Gemessen vor dieser Fassung: 986 von 1855 Häusern der Stadt haben unter 120 m² Etagenfläche, und
## von 146 Stichproben-Etagen standen 69 ohne ein einziges Hologramm da – die kleinen fast alle.
## before = VOR der Einrichtung (dann ist der Platz sicher): Jeder Raum, der NICHT an den Planer geht, bekommt ein
## kleines Holo-Stück an eine Wand (InteriorZones.holo_small: schlanke Säule, Wandprojektor, Tischprojektor) –
## die größten zuerst, höchstens HOLO_ROOMS_MAX je Etage, keine Flure, keine Kammern. Geht KEIN Raum an den Planer
## und ist die Etage groß genug (120 m², größter Raum ab HOLO_ROOM_MIN), bekommt der größte Raum stattdessen ein
## GROSSES Feature in ein ECKVIERTEL – nicht in die Mitte, sonst fände die Tanzfläche eines kleinen Clubs oder der
## Esstisch keinen Platz mehr. Wo der Planer einrichtet, stellt er die großen Features an die Gassenkreuzungen.
## Danach (before = false) das Netz für alles, was durchfiel (Halle hinter der Lobby doch zu klein für Zonen, alle
## Räume Kammern): ein kleines Stück in irgendeinen Raum, zuletzt der flache Wandprojektor in den Flur.
static func _holo_rooms(f: Floor, before: bool) -> void:
	var cells := f.cells_by_area()
	if not before:
		if InteriorZones.holo_count(f) > 0:
			return
		for cell in cells:
			if not f.is_corridor(cell) and InteriorZones.holo_small(f, cell):
				return
		for cell in cells:
			if f.is_corridor(cell) and InteriorZones.holo_small(f, cell, true):
				return
		return
	var area := 0.0
	var planner := false
	for cell in cells:
		area += cell.get_area()
		if _wants_zones(f, _behind_lobby(f, cell)):
			planner = true
	var placed := 0
	for i in cells.size():
		var room: Rect2 = cells[i]
		if placed >= HOLO_ROOMS_MAX:
			break
		if room.get_area() < HOLO_SMALL_ROOM or f.is_corridor(room) or _wants_zones(f, _behind_lobby(f, room)):
			continue
		if i == 0 and not planner and area >= ZONED_AREA and room.get_area() >= HOLO_ROOM_MIN and _holo_corner(f, room):
			placed += 1
		elif InteriorZones.holo_small(f, room):
			placed += 1
	# Kiosk (4 x 4 m: ein Raum von 11,6 m², nach Theke und Regalen ist er voll): der flache Wandprojektor, jetzt,
	# solange die Wände noch frei sind. Gemessen blieben sonst genau diese Buden die letzten ohne Hologramm.
	if placed == 0 and not planner:
		for room in cells:
			if not f.is_corridor(room) and InteriorZones.holo_small(f, room, true):
				break


## Großes Holo-Feature in ein Eckviertel des Raums: die vier Ecken reihum ab einer gewürfelten – in einer steht
## meist der Aufzug oder der Türvorplatz.
static func _holo_corner(f: Floor, room: Rect2) -> bool:
	var reach := clampf(minf(room.size.x, room.size.y) * 0.4, 2.4, 3.4)
	var start := f.rng.randi() % 4
	for k in 4:
		var index := (start + k) % 4
		var corner := Rect2(room.position, Vector2(reach, reach))
		if index % 2 == 1:
			corner.position.x = room.end.x - reach
		if index >= 2:
			corner.position.y = room.end.y - reach
		if InteriorZones.holo_feature(f, corner, room.get_area() < 100.0):
			return true
	return false


## Was von einer Eingangszelle hinter der Lobby bleibt (Büro, Klinik, Laden, Kaufhaus schneiden vor der Tür
## LOBBY_DEPTH ab, siehe dort) – NUR das geht an den Zonenplaner. Eine 130-m²-Halle ist mit Lobby zu klein für
## Zonen; ohne diese Probe hielte _holo_rooms sie für eine Sache des Planers, und sie bliebe ohne Hologramm.
static func _behind_lobby(f: Floor, cell: Rect2) -> Rect2:
	if not ["office", "klinik", "shop", "verkauf"].has(f.use_key):
		return cell
	var has_door := f.door_cell.has_area()
	if has_door and cell != f.door_cell:
		return cell
	if not has_door and (f.use_key == "shop" or f.use_key == "verkauf" or f.cells.size() != 1):
		return cell
	var n := f.door_n if has_door else f.lift_n
	if n == Vector2.ZERO:
		return cell
	var parts := f.slice(cell, n, LOBBY_DEPTH)
	return parts[1] if parts[1].has_area() else cell


## Seite des Rechtecks, der der Punkt am nächsten liegt (Normale nach außen) – die Wand, an der der Aufzug steht.
static func _nearest_side(rect: Rect2, point: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_distance := INF
	for n: Vector2 in SIDES_2D:
		var axis := 0 if n.x != 0.0 else 1
		var edge := rect.end[axis] if n[axis] > 0.0 else rect.position[axis]
		var distance := absf(edge - point[axis])
		if distance < best_distance:
			best_distance = distance
			best = n
	return best


## MeshInstance3D unter einem Knoten zählen (Hülle ins Budget, siehe MESH_BUDGET).
static func _count_meshes(node: Node) -> int:
	var count := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		count += _count_meshes(child)
	return count


static func _box(f: Floor, size: Vector3, mat: Material, spot: Dictionary, at: Vector3) -> MeshInstance3D:
	return f.put(MeshFactory.box(size), mat, spot, at)


static func _cyl(f: Floor, radius: float, height: float, mat: Material, spot: Dictionary, at: Vector3,
		lying := false) -> MeshInstance3D:
	return f.put(MeshFactory.cylinder(radius, height), mat, spot, at, lying)


## Stuhl: Sitzblock und Lehne. back = Seite der Lehne (+1 = zu +z, also zur Rückseite des Stellplatzes).
static func _chair(f: Floor, spot: Dictionary, at: Vector3, back: float, mat: Material) -> void:
	_box(f, SEAT, mat, spot, at + Vector3(0.0, 0.25, 0.0))
	_box(f, SEAT_BACK, mat, spot, at + Vector3(0.0, 0.7, back * 0.19))


## Stuhl mit Lehne quer zu x (an den Tischenden). back = Seite der Lehne entlang x.
static func _chair_x(f: Floor, spot: Dictionary, at: Vector3, back: float, mat: Material) -> void:
	_box(f, SEAT, mat, spot, at + Vector3(0.0, 0.25, 0.0))
	_box(f, SEAT_BACK_X, mat, spot, at + Vector3(back * 0.19, 0.7, 0.0))


## Arbeitsplatz auf einer Platte mit Oberkante 0,75 m: Monitor, Tastatur, Stuhl (4 Meshes). at = Plattenmitte
## an diesem Platz, dir = Blickrichtung der sitzenden Person (+1 = sie schaut zu +z, sitzt also bei -z).
static func _workplace(f: Floor, spot: Dictionary, at: Vector3, dir: float) -> void:
	var m := f.palette
	_box(f, MONITOR, m["screen"], spot, at + Vector3(0.0, 0.95, dir * 0.25))
	_box(f, KEYBOARD, m["dark"], spot, at + Vector3(0.0, 0.77, -dir * 0.1))
	_chair(f, spot, at + Vector3(0.0, 0.0, -dir * 0.8), -dir, m["dark"])


## Viererblock (Großraumbüro): zwei Tischreihen Rücken an Rücken, niedrige Trennwand dazwischen, vier
## Arbeitsplätze, Papierstapel und Schreibtischpflanze – 22 Meshes auf 3,2 x 3,4 m.
static func _desk_cluster(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, DESK_2, m["pale"], spot, Vector3(0.0, 0.375, 0.4))
	_box(f, DESK_2, m["pale"], spot, Vector3(0.0, 0.375, -0.4))
	_box(f, DESK_SCREEN, m["dark"], spot, Vector3(0.0, 0.95, 0.0))
	for x: float in [-0.8, 0.8]:
		_workplace(f, spot, Vector3(x, 0.0, 0.4), -1.0)
		_workplace(f, spot, Vector3(x, 0.0, -0.4), 1.0)
	_box(f, PAPER, m["white"], spot, Vector3(0.0, 0.775, 0.6))
	_cyl(f, 0.08, 0.14, m["dark"], spot, Vector3(0.0, 0.82, -0.6))
	f.put(MeshFactory.sphere(0.15, 0.28), m["plant"], spot, Vector3(0.0, 1.0, -0.6))


## Einseitige Tischreihe (schmale Räume): eine Platte, zwei Plätze mit Blick zu +z – 9 Meshes auf 3,2 x 1,8 m.
static func _desk_row(f: Floor, spot: Dictionary) -> void:
	_box(f, DESK_2, f.palette["pale"], spot, Vector3(0.0, 0.375, 0.5))
	for x: float in [-0.8, 0.8]:
		_workplace(f, spot, Vector3(x, 0.0, 0.5), 1.0)


## Einzelschreibtisch an der Wand mit einem Platz – 5 Meshes auf 1,8 x 1,8 m.
static func _desk_single(f: Floor, spot: Dictionary) -> void:
	_box(f, DESK_1, f.palette["wood"], spot, Vector3(0.0, 0.375, 0.5))
	_workplace(f, spot, Vector3(0.0, 0.0, 0.5), 1.0)


## Topfpflanze an einer Wand der Zelle (Kugel r 0,38 bleibt in der Stellfläche).
static func _plant(f: Floor, cell: Rect2) -> void:
	var plant := f.at_wall(cell, 0.9, 0.9)
	if plant.is_empty():
		return
	_plant_at(f, plant, Vector3.ZERO)


## Topfpflanze in einen bestehenden Stellplatz: Topf und Blattwerk, 2 Meshes.
static func _plant_at(f: Floor, spot: Dictionary, at: Vector3) -> void:
	_cyl(f, 0.2, 0.4, f.palette["dark"], spot, at + Vector3(0.0, 0.2, 0.0))
	f.put(MeshFactory.sphere(0.38, 0.7), f.palette["plant"], spot, at + Vector3(0.0, 0.75, 0.0))


## Regal mit drei Reihen (Ordner, Bücher, Schachteln, Medikamente): Rückwand, zwei Seiten, drei Böden, darauf
## die Reihen – 9 Meshes auf 2,0 x 0,5 m. Offen statt als voller Korpus, sonst sähe man von oben nur einen
## Kasten; die Reihen stehen auf Böden, nichts schwebt.
static func _shelf_unit(f: Floor, spot: Dictionary, at: Vector3, rows: Array) -> void:
	var m := f.palette
	_box(f, SHELF_BACK, m["pale"], spot, at + Vector3(0.0, 1.0, 0.2))
	for x: float in [-0.92, 0.92]:
		_box(f, SHELF_SIDE, m["pale"], spot, at + Vector3(x, 1.0, 0.0))
	for i in 3:
		_box(f, SHELF_BOARD, m["pale"], spot, at + Vector3(0.0, 0.34 + i * 0.5, 0.02))
		_box(f, SHELF_ROW, rows[i % rows.size()], spot, at + Vector3(0.0, 0.5 + i * 0.5, 0.0))


## Küchenzeile an der Wand (Teeküche, Wohnküche): Unterschränke, Hängeschränke, Kühlschrank, Herdplatte, Haube,
## Spüle, Mikrowelle – 7 Meshes auf 3,4 x 0,9 m; short = 6 Meshes auf 2,6 x 0,9 m.
static func _kitchen(f: Floor, spot: Dictionary, short: bool) -> void:
	var m := f.palette
	var counter := COUNTER_S if short else COUNTER
	var cabinets := CABINETS_S if short else CABINETS
	var half := counter.x / 2.0
	_box(f, counter, m["pale"], spot, Vector3(-0.3, 0.45, 0.15))
	_box(f, cabinets, m["wood"], spot, Vector3(-0.3, 1.7, 0.27))
	_box(f, FRIDGE, m["metal"], spot, Vector3(half, 0.9, 0.15))
	_box(f, STOVE, m["dark"], spot, Vector3(0.2 - half, 0.92, 0.15))
	_box(f, HOOD, m["metal"], spot, Vector3(0.2 - half, 1.25, 0.22))
	_box(f, SINK, m["white"], spot, Vector3(half - 0.8, 0.93, 0.15))
	if not short:
		_box(f, MICROWAVE, m["metal"], spot, Vector3(-0.3, 1.05, 0.2))


## Esstisch mit vier Stühlen und Schale – 10 Meshes auf 2,6 x 2,4 m (Insel).
static func _dining(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, TABLE, m["wood"], spot, Vector3(0.0, 0.375, 0.0))
	for x: float in [-0.45, 0.45]:
		_chair(f, spot, Vector3(x, 0.0, 0.8), 1.0, m["dark"])
		_chair(f, spot, Vector3(x, 0.0, -0.8), -1.0, m["dark"])
	_cyl(f, 0.15, 0.08, m["goods_c"], spot, Vector3(0.0, 0.79, 0.0))


## Kleiner Tisch für zwei an der Wand – 5 Meshes auf 2,4 x 1,2 m.
static func _dining_small(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, TABLE_S, m["wood"], spot, Vector3(0.0, 0.375, 0.0))
	_chair_x(f, spot, Vector3(-0.75, 0.0, 0.0), -1.0, m["dark"])
	_chair_x(f, spot, Vector3(0.75, 0.0, 0.0), 1.0, m["dark"])


## Sofa mit Lehne, Armlehnen und zwei Kissen – 6 Meshes, 2,7 m breit, Mitte bei at; back = Seite der Lehne
## (+1 = zu +z, an der Wand; -1 = das Sofa schaut zu +z, etwa auf den Fernseher).
static func _sofa(f: Floor, spot: Dictionary, at: Vector3, back: float, mat: Material) -> void:
	_box(f, SOFA_3, mat, spot, at + Vector3(0.0, 0.225, 0.0))
	_box(f, SOFA_3_BACK, mat, spot, at + Vector3(0.0, 0.65, back * 0.32))
	for x: float in [-1.225, 1.225]:
		_box(f, SOFA_ARM, mat, spot, at + Vector3(x, 0.275, 0.0))
	for x: float in [-0.6, 0.6]:
		_box(f, CUSHION, f.palette["goods_c"], spot, at + Vector3(x, 0.51, -back * 0.1))


## Wohnzimmergruppe an der Wand: Lowboard mit Fernseher und zwei Regalen an der Wand, davor Teppich,
## Couchtisch und Sofa mit Blick zur Wand, Stehlampe neben dem Sofa, Pflanze neben dem Lowboard –
## 16 Meshes auf 3,6 x 3,0 m.
static func _living_group(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, LOWBOARD, m["dark"], spot, Vector3(0.0, 0.225, 1.28))
	_box(f, TV, m["screen"], spot, Vector3(0.0, 1.0, 1.44))
	for x: float in [-1.3, 1.3]:
		_box(f, TV_SHELF, m["wood"], spot, Vector3(x, 0.6, 1.33))
	_sofa(f, spot, Vector3(0.0, 0.0, -0.9), -1.0, m["linen"])
	_box(f, COFFEE_TABLE, m["wood"], spot, Vector3(0.0, 0.2, 0.1))
	f.put(MeshFactory.plane(Vector2(2.0, 1.4)), m["rug"], spot, Vector3(0.0, FLOOR_TOP + 0.005, 0.0))
	_floor_lamp(f, spot, Vector3(1.55, 0.0, -1.2))
	_plant_at(f, spot, Vector3(-1.4, 0.0, 0.75))


## Bett mit Kopfende an der Wand: Gestell, Matratze, Decke, Kissen, Nachttisch(e) mit Lampe.
## double = 9 Meshes auf 2,6 x 2,3 m, sonst Einzelbett mit einem Nachttisch, 6 Meshes auf 1,8 x 2,3 m.
static func _bed(f: Floor, spot: Dictionary, double: bool) -> void:
	var m := f.palette
	var bx := 0.0 if double else -0.3
	_box(f, BED_D if double else BED_S, m["pale"], spot, Vector3(bx, 0.2, 0.1))
	_box(f, BED_D_MATTRESS if double else BED_S_MATTRESS, m["linen"], spot, Vector3(bx, 0.46, 0.1))
	_box(f, BED_D_BLANKET if double else BED_S_BLANKET, m["fabric"], spot, Vector3(bx, 0.57, -0.3))
	if double:
		for x: float in [-0.4, 0.4]:
			_box(f, PILLOW, m["white"], spot, Vector3(x, 0.58, 0.75))
		for x: float in [-1.05, 1.05]:
			_box(f, NIGHTSTAND, m["wood"], spot, Vector3(x, 0.275, 0.85))
			_cyl(f, 0.14, 0.2, m["warm"], spot, Vector3(x, 0.65, 0.85))
	else:
		_box(f, PILLOW, m["white"], spot, Vector3(bx, 0.58, 0.75))
		_box(f, NIGHTSTAND, m["wood"], spot, Vector3(0.55, 0.275, 0.85))
		_cyl(f, 0.14, 0.2, m["warm"], spot, Vector3(0.55, 0.65, 0.85))


## Stehlampe – 2 Meshes.
static func _floor_lamp(f: Floor, spot: Dictionary, at: Vector3) -> void:
	_cyl(f, 0.03, 1.5, f.palette["metal"], spot, at + Vector3(0.0, 0.75, 0.0))
	_cyl(f, 0.22, 0.3, f.palette["warm"], spot, at + Vector3(0.0, 1.55, 0.0))


## Sessel mit Teppich – 3 Meshes auf 1,8 x 1,8 m.
static func _armchair(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	f.put(MeshFactory.plane(Vector2(1.6, 1.6)), m["rug"], spot, Vector3(0.0, FLOOR_TOP + 0.005, 0.0))
	_box(f, ARMCHAIR, m["fabric"], spot, Vector3(0.0, 0.225, 0.2))
	_box(f, ARMCHAIR_BACK, m["fabric"], spot, Vector3(0.0, 0.65, 0.52))


## Bücherwand: Rückwand, zwei Seiten, drei Böden mit Bücherreihen – 9 Meshes auf 1,4 x 0,5 m.
static func _bookcase(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	var rows: Array = [m["goods_a"], m["goods_b"], m["goods_c"]]
	_box(f, BOOKCASE_BACK, m["wood"], spot, Vector3(0.0, 1.0, 0.22))
	for x: float in [-0.62, 0.62]:
		_box(f, BOOKCASE_SIDE, m["wood"], spot, Vector3(x, 1.0, 0.05))
	for i in 3:
		_box(f, BOOKCASE_BOARD, m["wood"], spot, Vector3(0.0, 0.39 + i * 0.5, 0.05))
		_box(f, BOOKS, rows[i], spot, Vector3(0.0, 0.535 + i * 0.5, 0.02))


## Serverschrank mit drei blinkenden Leuchtdioden (Gruppe "interior_blink") – 4 Meshes auf 0,8 x 0,9 m.
static func _server_rack(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, RACK, m["metal"], spot, Vector3(0.0, 1.0, 0.05))
	for i in 3:
		var led := _box(f, LED, m["led_green"] if i % 2 == 0 else m["led_amber"], spot,
			Vector3(-0.2 + i * 0.2, 0.5 + i * 0.25, -0.36))
		led.add_to_group("interior_blink")  # der Aufrufer kann diese über den LightAnimator blinken lassen


## Sitzbank mit Lehne (Kaufhaus, Klinik-Wartezone) – 2 Meshes, 1,8 m breit, Rückseite zu +z.
static func _bench(f: Floor, spot: Dictionary, at: Vector3, mat: Material) -> void:
	_box(f, BENCH_SEAT, mat, spot, at + Vector3(0.0, 0.225, 0.0))
	_box(f, BENCH_BACK, mat, spot, at + Vector3(0.0, 0.65, 0.2))


## Tresen mit Rückbuffet (Bar, Club): Flaschenwand mit zwei Neonleisten und Flaschenblöcken, Arbeitsfläche
## dahinter, Tresen mit leuchtender Kante, Zapfsäule, Hocker davor. Länge L gerastet (0,5 m). Stellplatz
## L x 2,6 an der Wand. Meshes: 6 + 3 je Meter (zwei Flaschenblöcke, ein Hocker) – L = 5: 21.
static func _bar_counter(f: Floor, spot: Dictionary, length: float, stool_mat: Material) -> void:
	var m := f.palette
	var goods: Array = [m["goods_a"], m["goods_c"], m["goods_b"]]
	_box(f, Vector3(length, 2.0, 0.35), m["dark"], spot, Vector3(0.0, 1.0, 1.12))
	for y: float in [0.9, 1.6]:
		_box(f, Vector3(length - 0.2, 0.05, 0.05), m["neon"], spot, Vector3(0.0, y, 0.93))
	var blocks := int(length)
	for i in blocks:
		var x := -length / 2.0 + 0.5 + i * (length - 1.0) / maxf(float(blocks - 1), 1.0)
		_box(f, BOTTLES, goods[i % goods.size()], spot, Vector3(x, 1.08, 0.87))
		_box(f, BOTTLES, goods[(i + 1) % goods.size()], spot, Vector3(x, 1.78, 0.87))
	_box(f, Vector3(length, 0.9, 0.5), m["pale"], spot, Vector3(0.0, 0.45, 0.55))
	_box(f, Vector3(length, 1.05, 0.6), m["wood"], spot, Vector3(0.0, 0.525, -0.4))
	_box(f, Vector3(length, 0.03, 0.62), m["neon"], spot, Vector3(0.0, 1.07, -0.4))
	_box(f, BEER_TOWER, m["metal"], spot, Vector3(0.0, 1.25, -0.4))
	var stools := clampi(int(length / 0.9), 2, 8)
	var step := (length - 1.0) / maxf(float(stools - 1), 1.0)
	for i in stools:
		_cyl(f, 0.18, 0.7, stool_mat, spot, Vector3(-length / 2.0 + 0.5 + i * step, 0.35, -1.05))


## Sitznische an der Wand: Rückbank mit hoher Lehne, zwei Seitenbänke, Tisch, Wandlampe – 6 Meshes auf 2,2 x 1,6 m.
static func _booth(f: Floor, spot: Dictionary, mat: Material) -> void:
	var m := f.palette
	_box(f, BOOTH_BENCH, mat, spot, Vector3(0.0, 0.25, 0.55))
	_box(f, BOOTH_BACK, mat, spot, Vector3(0.0, 0.8, 0.74))
	for x: float in [-0.75, 0.75]:
		_box(f, BOOTH_SIDE, mat, spot, Vector3(x, 0.25, -0.05))
	_box(f, BOOTH_TABLE, m["wood"], spot, Vector3(0.0, 0.35, -0.15))
	_cyl(f, 0.1, 0.25, m["warm"], spot, Vector3(0.0, 1.25, 0.74))
	# PRIVATE DANCE (Pleasure District, Clubs): höchstens eine Nische je Etage, kniend auf dem Tisch, Blick zur Kamera.
	# Die Wahl kommt aus dem Ort, der Merker liegt im Etagen-Zustand – kein Wurf.
	if _pleasure(f) and not f.zoning.has("booth_dancer") and Floor._spot_hash(spot["pos"], 23.0) < 0.5:
		if _club_dancer(f, spot, Vector3(0.0, 0.7, -0.15), 4.0, HoloDancer.FLOOR):
			f.zoning["booth_dancer"] = true


## DJ-Pult (Insel 1,8 x 1,0): Pult, zwei Plattenteller, Mischpult, Laptop, Neonleiste – 6 Meshes.
static func _dj_desk(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, DJ_DESK, m["dark"], spot, Vector3(0.0, 0.45, 0.0))
	for x: float in [-0.5, 0.5]:
		_cyl(f, 0.2, 0.05, m["metal"], spot, Vector3(x, 0.93, 0.0))
	_box(f, MIXER, m["dark"], spot, Vector3(0.0, 0.94, 0.0))
	_box(f, MONITOR, m["screen"], spot, Vector3(0.0, 1.1, 0.25))
	_box(f, DJ_STRIP, m["neon"], spot, Vector3(0.0, 0.6, -0.36))


## Lautsprecherturm an der Wand – 2 Meshes auf 0,8 x 0,8 m.
static func _speaker_tower(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, TOWER_TALL, m["dark"], spot, Vector3(0.0, 1.1, 0.0))
	_box(f, MEMBRANE, m["metal"], spot, Vector3(0.0, 1.6, -0.38))


## Tanzfläche: n x n Leuchtkacheln im Schachbrett aus zwei Neonfarben, jede zweite gedimmt (dance_c, 1,0) –
## sonst wären 3 x 3 Kacheln 12 m² bei 1,8 und die Mitte des Clubs ein weißer Fleck. Dazu bei big ein
## Lichttraversen-Rahmen: vier Stützen, zwei Träger, drei Scheinwerfer (12 Meshes). Kacheln: n².
static func _dance_floor(f: Floor, spot: Dictionary, n: int, big: bool) -> void:
	var m := f.palette
	var pitch := 1.2
	for iz in n:
		for ix in n:
			var tile := Vector2((ix - (n - 1) / 2.0) * pitch, (iz - (n - 1) / 2.0) * pitch)
			var checker := (ix + iz) % 2 == 0
			var mat: Material = m["dance_c"] if (ix + 2 * iz) % 3 == 0 else (m["dance_a"] if checker else m["dance_b"])
			f.put(MeshFactory.plane(Vector2(1.15, 1.15)), mat, spot, Vector3(tile.x, FLOOR_TOP + 0.01, tile.y))
	if big:
		var reach := n * pitch / 2.0 + 0.1
		for x: float in [-reach, reach]:
			for z: float in [-reach, reach]:
				_cyl(f, 0.06, 3.0, m["metal"], spot, Vector3(x, 1.5, z))
			_box(f, TRUSS_BEAM, m["metal"], spot, Vector3(0.0, 3.0, x))
		for x: float in [-1.0, 0.0, 1.0]:
			_box(f, SPOT, m["dark"], spot, Vector3(x, 2.85, -reach))
			_box(f, LENS, m["neon"], spot, Vector3(x, 2.72, -reach))


## Gondelregal (doppelseitig, freistehend): Mittelwand und zwei Warenreihen je Seite – 5 Meshes auf 2,4 x 1,0 m.
static func _gondola(f: Floor, spot: Dictionary, goods: Array, i: int) -> void:
	_box(f, GONDOLA, f.palette["dark"], spot, Vector3(0.0, 0.8, 0.0))
	for side: float in [-1.0, 1.0]:
		_box(f, GONDOLA_GOODS, goods[(i + int(side) + 1) % goods.size()], spot, Vector3(0.0, 0.5, side * 0.27))
		_box(f, GONDOLA_GOODS, goods[(i + int(side) + 2) % goods.size()], spot, Vector3(0.0, 1.1, side * 0.27))


## Wandregal mit zwei Warenreihen – 3 Meshes auf 1,9 x 0,6 m.
static func _wall_rack(f: Floor, spot: Dictionary, goods: Array, i: int) -> void:
	_box(f, WALL_RACK, f.palette["dark"], spot, Vector3(0.0, 0.8, 0.2))
	_box(f, WALL_GOODS, goods[i % goods.size()], spot, Vector3(0.0, 0.5, -0.05))
	_box(f, WALL_GOODS, goods[(i + 1) % goods.size()], spot, Vector3(0.0, 1.1, -0.05))


## Kühlvitrine mit Leuchtfront – 2 Meshes auf 1,5 x 0,8 m.
static func _shop_fridge(f: Floor, spot: Dictionary) -> void:
	_box(f, SHOP_FRIDGE, f.palette["metal"], spot, Vector3(0.0, 1.0, 0.05))
	_box(f, SHOP_FRIDGE_DOOR, f.palette["fridge"], spot, Vector3(0.0, 1.05, -0.32))


## Werbepylon (Insel 0,8 x 0,8): Säule mit zwei Leuchtflächen – 3 Meshes.
static func _pylon(f: Floor, spot: Dictionary) -> void:
	_cyl(f, 0.22, 1.8, f.palette["dark"], spot, Vector3(0.0, 0.9, 0.0))
	for z: float in [-0.24, 0.24]:
		_box(f, PYLON_FACE, f.palette["screen"], spot, Vector3(0.0, 1.3, z))


## Kasse: Tresen mit Leuchtkante, Warenband, Bildschirm, Stuhl dahinter (+z) – 5 Meshes auf 2,6 x 1,2 m.
static func _till(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, TILL, m["pale"], spot, Vector3(0.0, 0.525, -0.1))
	_box(f, TILL_TOP, m["glass"], spot, Vector3(0.0, 1.07, -0.1))
	_box(f, TILL_BELT, m["dark"], spot, Vector3(-0.5, 1.11, -0.1))
	_box(f, MONITOR, m["screen"], spot, Vector3(0.7, 1.27, -0.1))
	_chair(f, spot, Vector3(0.7, 0.0, 0.45), 1.0, m["dark"])


## Palette mit Kisten (stack) oder zwei Fässern – 3 Meshes auf 1,3 x 1,0 m.
static func _pallet(f: Floor, spot: Dictionary, stack: bool) -> void:
	var m := f.palette
	_box(f, PALLET, m["wood"], spot, Vector3(0.0, 0.075, 0.0))
	if stack:
		_box(f, CRATE_L, m["crate"], spot, Vector3(0.0, 0.55, 0.0))
		_box(f, CRATE_S, m["goods_b"], spot, Vector3(0.1, 1.175, 0.0))
	else:
		for x: float in [-0.3, 0.3]:
			_cyl(f, DRUM_LID, 0.85, m["goods_a"] if x < 0.0 else m["goods_c"], spot, Vector3(x, 0.575, 0.0))


## Krankenbett mit Kopfende an der Wand: Gestell, Decke, Kissen, Nachttisch mit Monitor, Besucherstuhl am
## Fußende; bei infusion Infusionsständer mit Beutel – 7 bzw. 9 Meshes auf 1,9 x 2,4 m.
static func _ward_bed(f: Floor, spot: Dictionary, infusion: bool) -> void:
	var m := f.palette
	_box(f, WARD_BED, m["pale"], spot, Vector3(-0.3, 0.25, 0.1))
	_box(f, WARD_BLANKET, m["mint"], spot, Vector3(-0.3, 0.56, -0.25))
	_box(f, WARD_PILLOW, m["white"], spot, Vector3(-0.3, 0.57, 0.8))
	_box(f, WARD_TABLE, m["pale"], spot, Vector3(0.45, 0.3, 0.85))
	_box(f, WARD_MONITOR, m["screen_wave"], spot, Vector3(0.45, 0.78, 0.85))   # Gerät: Kurve
	_chair(f, spot, Vector3(0.55, 0.0, -0.6), -1.0, m["mint"])
	if infusion:
		_cyl(f, 0.03, 1.7, m["metal"], spot, Vector3(0.75, 0.85, 0.4))
		_cyl(f, 0.1, 0.3, m["cold"], spot, Vector3(0.75, 1.6, 0.4))


## Rackreihe der Serverhalle: Schrankzeile mit Deckelstreifen, zwei Frontschlitzen und einem Rückschlitz,
## zwei Endkappen, Kabeltrasse mit zwei Kabelsträngen obenauf – 10 Meshes auf L x 1,0 m.
static func _rack_row(f: Floor, spot: Dictionary, length: float) -> void:
	var m := f.palette
	_box(f, Vector3(length, 2.0, 0.9), m["dark"], spot, Vector3(0.0, 1.0, 0.0))
	# Oberkante als schmaler Streifen: bei 50° Kameraneigung sieht man von einem 2-m-Schrank vor allem
	# den Deckel, ein leuchtender Deckel in voller Tiefe (4,5 m²) wäre aber weit über dem Lichtbudget.
	_box(f, Vector3(length - 0.2, 0.06, 0.2), m["slit"], spot, Vector3(0.0, 2.02, -0.35))
	# Zwei Schlitze in der Front, über die ganze Reihe, 0,2 m hoch: unter 0,2 m löst die halbe
	# Renderauflösung eine Leiste auf, und das in der EINZIGEN hellen Fläche eines dunklen Raums.
	for k in 2:
		_box(f, Vector3(length - 0.2, 0.2, 0.02), m["slit"], spot, Vector3(0.0, 0.7 + k * 0.7, -0.46))
	_box(f, Vector3(length - 0.2, 0.2, 0.02), m["slit"], spot, Vector3(0.0, 1.05, 0.46))   # Rückseite (Kaltgang)
	for x: float in [-length / 2.0 + 0.05, length / 2.0 - 0.05]:
		_box(f, RACK_CAP, m["metal"], spot, Vector3(x, 1.0, 0.0))
	_box(f, Vector3(length, 0.12, 0.3), m["metal"], spot, Vector3(0.0, 2.06, 0.15))
	_cyl(f, 0.05, length, m["pipe"], spot, Vector3(0.0, 2.17, 0.08), true)
	_cyl(f, 0.04, length, m["dark"], spot, Vector3(0.0, 2.16, 0.22), true)


## Gondelmodul der Verkaufsebene (Raster L x 1,4): langes doppelseitiges Gondelregal mit vier Warenreihen und
## Leuchtschildern an beiden Köpfen; an den Enden im Wechsel Kleiderständer, Werbepylon, Mannequin-Podest,
## Auslagetisch oder Bank mit Pflanzkübel – 12 bis 16 Meshes. Alles in EINEM Modul, damit die Gassen
## zwischen den Reihen frei bleiben (freistehende Kleiderständer in der Gasse wären Riegel für die Navigation)
## und keine einzige Inselsuche nötig ist (siehe island: das war die teuerste Stelle der Verkaufshalle).
static func _sales_module(f: Floor, spot: Dictionary, length: float, goods: Array, i: int) -> void:
	var m := f.palette
	var inner := length - 2.8
	var half := inner / 2.0
	_box(f, Vector3(inner, 1.5, 0.12), m["dark"], spot, Vector3(0.0, 0.75, 0.0))
	for side: float in [-1.0, 1.0]:
		_box(f, Vector3(inner - 0.2, 0.35, 0.4), goods[(i + int(side) + 1) % goods.size()], spot, Vector3(0.0, 0.5, side * 0.27))
		_box(f, Vector3(inner - 0.2, 0.35, 0.4), goods[(i + int(side) + 2) % goods.size()], spot, Vector3(0.0, 1.1, side * 0.27))
		_box(f, PRICE_SIGN, m["screen_text"], spot, Vector3(side * (half + 0.02), 1.3, 0.0))   # Schild: Zeilen
	var end_a := -half - 0.75
	match i % 3:
		0:
			_cyl(f, 0.04, 1.4, m["metal"], spot, Vector3(end_a, 0.7, 0.0))
			_cyl(f, 0.03, 1.2, m["metal"], spot, Vector3(end_a, 1.4, 0.0), true)          # Stange
			_box(f, Vector3(1.1, 0.9, 0.45), m["fabric"], spot, Vector3(end_a, 0.95, 0.0))  # Kleiderreihe
		1:
			_cyl(f, 0.22, 1.8, m["dark"], spot, Vector3(end_a, 0.9, 0.0))
			for z: float in [-0.24, 0.24]:
				_box(f, PYLON_FACE, m["screen"], spot, Vector3(end_a, 1.3, z))
		2:
			_box(f, PODIUM, m["pale"], spot, Vector3(end_a, 0.1, 0.0))
			for k in 3:
				var z := -0.45 + k * 0.45
				_cyl(f, 0.16, 1.0, goods[k % goods.size()] if k != 1 else m["fabric"], spot, Vector3(end_a, 0.7, z))
				f.put(MeshFactory.sphere(0.12, 0.24), m["pale"], spot, Vector3(end_a, 1.32, z))
	var end_b := half + 0.75
	if i % 2 == 0:
		_box(f, Vector3(1.1, 0.8, 0.9), m["wood"], spot, Vector3(end_b, 0.4, 0.0))
		_box(f, Vector3(0.9, 0.3, 0.7), goods[(i + 2) % goods.size()], spot, Vector3(end_b, 0.95, 0.0))
	else:
		_box(f, Vector3(0.5, 0.45, 1.3), m["fabric"], spot, Vector3(end_b + 0.2, 0.225, 0.0))    # Bank quer
		_box(f, PLANTER, m["dark"], spot, Vector3(end_b - 0.35, 0.25, 0.0))
		f.put(MeshFactory.sphere(0.38, 0.7), m["plant"], spot, Vector3(end_b - 0.35, 0.8, 0.0))


# ------------------------------------------------------------------------------
#  Büro
# ------------------------------------------------------------------------------

## Büro. Zonen statt Streuung: der größte Raum ist der GROSSRAUM mit Viererblöcken im Reihenraster, der
## zweite das BESPRECHUNGSZIMMER (langer Tisch, sechs Stühle, Wandschirm, Whiteboard, Sideboard), der
## dritte die TEEKÜCHE (Küchenzeile, Stehtische, Spinde, Drucker, Wasserspender, Automat); weitere Räume
## wechseln zwischen ARCHIV (Regalreihen mit Ordnern) und Großraum. Eine Etage ohne Trennwände (Erdgeschoss)
## wird in Zonen geschnitten: LOBBY mit Empfangstresen, Logowand und Wartesofas vor der Tür, dahinter der
## Großraum, Teeküche und Spinde an dessen Wänden. Zum Schluss füllt _office_fill jede Zelle mit Regalen,
## Pflanzen, Aktenschränken, Papierkörben und Serverschränken, bis nichts mehr passt.
static func _furnish_office(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]   # alle Tischreihen gleich ausgerichtet
	if cells.size() == 1:
		var hall: Rect2 = cells[0]
		var lobby_n := f.entry_side()
		var zones := f.slice(hall, lobby_n, LOBBY_DEPTH)
		var open: Rect2 = hall
		if zones[1].has_area():
			_office_lobby(f, zones[0], lobby_n)
			open = zones[1]
		# Große Halle: Zonenplan statt eines Rasters aus siebzig Viererblöcken (siehe ZONENPLANER)
		if not _zoned(f, open):
			_office_break(f, open, 2)
			_office_open(f, open, facing)
			_office_fill(f, open)
		if zones[1].has_area():
			_office_fill(f, zones[0])
	else:
		# Besprechung und Teeküche tauschen gewürfelt die Plätze (Zelle 1 und 2): Bei zwei, drei Räumen entscheidet
		# das, WELCHER Baustein überhaupt vorkommt – sonst hätte jedes kleine Büro der Stadt dasselbe Inventar.
		var swap := f.rng.randf() < 0.5
		for i in cells.size():
			var cell: Rect2 = cells[i]
			if _zoned(f, cell):
				continue
			if i == (2 if swap else 1):
				_office_meeting(f, cell)
			elif i == (1 if swap else 2):
				_office_break(f, cell, 1)
			elif i >= 3 and i % 2 == 1:
				_office_archive(f, cell, facing)
			else:
				_office_open(f, cell, facing)
			_office_fill(f, cell)
	var neon: Color = m["neon_color"]
	f.room_lights(neon.lerp(Color(1.0, 0.95, 0.9), 0.7), cells)


## Lobby vor der Außentür: Empfangstresen mit Logowand im Rücken (Front zur Tür), zwei Wartegruppen aus je
## zwei Sofas mit Beistelltisch, Pflanzen.
static func _office_lobby(f: Floor, zone: Rect2, n: Vector2) -> void:
	var m := f.palette
	var desk := f.island(zone, 4.0, 2.6, -n)
	if not desk.is_empty():
		_box(f, LOGO_WALL, m["dark"], desk, Vector3(0.0, 1.1, 1.22))
		_box(f, LOGO, m["neon"], desk, Vector3(0.0, 1.7, 1.13))
		_box(f, RECEPTION, m["pale"], desk, Vector3(0.0, 0.525, -0.6))
		_box(f, RECEPTION_TOP, m["glass"], desk, Vector3(0.0, 1.07, -0.6))
		_box(f, MONITOR, m["screen"], desk, Vector3(0.5, 1.25, -0.5))
		_box(f, PAPER, m["white"], desk, Vector3(-0.8, 1.11, -0.6))
		_chair(f, desk, Vector3(0.5, 0.0, 0.2), 1.0, m["dark"])
	var sides := f.outer_sides(zone)
	for i in 2:
		var wait := f.at_wall(zone, 3.6, 1.4, sides)
		if wait.is_empty():
			break
		for x: float in [-0.95, 0.95]:
			_box(f, SOFA_2, m["fabric"], wait, Vector3(x, 0.225, 0.25))
			_box(f, SOFA_2_BACK, m["fabric"], wait, Vector3(x, 0.65, 0.5))
		_box(f, SIDE_TABLE, m["wood"], wait, Vector3(0.0, 0.225, 0.3))
	for i in 2:
		_plant(f, zone)


## Großraum: Viererblöcke im Reihenraster (Gasse 0,8 m in der Reihe, 1,0 m zwischen den Reihen), danach
## einseitige Reihen in die Reststreifen.
static func _office_open(f: Floor, cell: Rect2, facing: Vector2) -> void:
	for spot in f.raster(cell, 3.2, 3.4, facing, Vector2(0.8, 1.0), f.fit(22, 90)):
		_desk_cluster(f, spot)
	for i in 4:
		var row := f.island(cell, 3.2, 1.8, facing)
		if row.is_empty():
			break
		_desk_row(f, row)


## Besprechungszimmer: Tisch mit sechs Stühlen, Holoprojektor und Unterlagen, Wandschirm, Whiteboard,
## Sideboard mit Karaffe – 21 Meshes.
static func _office_meeting(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var table := f.island(cell, 3.6, 3.4)
	if not table.is_empty():
		_box(f, MEETING_TABLE, m["wood"], table, Vector3(0.0, 0.375, 0.0))
		for x: float in [-1.0, 0.0, 1.0]:
			_chair(f, table, Vector3(x, 0.0, 1.05), 1.0, m["dark"])
			_chair(f, table, Vector3(x, 0.0, -1.05), -1.0, m["dark"])
		_cyl(f, 0.12, 0.08, m["screen"], table, Vector3(0.0, 0.79, 0.0))
		_box(f, PAPER, m["white"], table, Vector3(-0.9, 0.775, 0.3))
		_box(f, PAPER, m["white"], table, Vector3(0.7, 0.775, -0.25))
	var board := f.at_wall(cell, 2.0, 0.3)
	if not board.is_empty():
		_box(f, WALL_SCREEN, m["screen_wall"], board, Vector3(0.0, 1.55, 0.1))   # Wandtafel: Vollbild
	var white := f.at_wall(cell, 2.0, 0.3)
	if not white.is_empty():
		_box(f, WHITEBOARD, m["white"], white, Vector3(0.0, 1.5, 0.12))
	var side := f.at_wall(cell, 1.8, 0.6)
	if not side.is_empty():
		_box(f, SIDEBOARD, m["wood"], side, Vector3(0.0, 0.4, 0.0))
		_cyl(f, 0.09, 0.3, m["glass"], side, Vector3(-0.5, 0.95, 0.0))
		_cyl(f, 0.11, 0.12, m["white"], side, Vector3(0.3, 0.86, 0.0))


## Teeküche: Küchenzeile, Stehtische mit Hockern, Spindreihe, Drucker mit Papier und Papierkorb, Wasserspender,
## Automat mit Leuchtfront.
static func _office_break(f: Floor, cell: Rect2, tables: int) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var kitchen := f.at_wall(cell, 3.4, 0.9, sides)
	if not kitchen.is_empty():
		_kitchen(f, kitchen, false)
	for i in tables:
		var high := f.island(cell, 1.4, 1.4)
		if high.is_empty():
			break
		_cyl(f, 0.06, 1.05, m["metal"], high, Vector3(0.0, 0.525, 0.0))
		_cyl(f, 0.35, 0.04, m["wood"], high, Vector3(0.0, 1.07, 0.0))
		for x: float in [-0.5, 0.5]:
			_cyl(f, 0.16, 0.7, m["dark"], high, Vector3(x, 0.35, 0.0))
	var lockers := f.wall_run(cell, 0.5, 0.55, sides[f.rng.randi() % sides.size()], 0.0, 6)
	for i in lockers.size():
		_box(f, LOCKER, m["metal"] if i % 2 == 0 else m["dark"], lockers[i], Vector3(0.0, 0.95, 0.0))
	var printer := f.at_wall(cell, 1.8, 0.8, sides)
	if not printer.is_empty():
		_box(f, PRINTER_BASE, m["pale"], printer, Vector3(-0.2, 0.35, 0.05))
		_box(f, PRINTER, m["dark"], printer, Vector3(-0.4, 0.9, 0.05))
		_box(f, CARTON, m["white"], printer, Vector3(0.15, 0.825, 0.05))
		_cyl(f, 0.18, 0.5, m["dark"], printer, Vector3(0.65, 0.25, 0.05))
	var cooler := f.at_wall(cell, 0.6, 0.6, sides)
	if not cooler.is_empty():
		_box(f, COOLER, m["pale"], cooler, Vector3(0.0, 0.5, 0.0))
		_cyl(f, 0.14, 0.4, m["glass"], cooler, Vector3(0.0, 1.2, 0.0))
	var vending := f.at_wall(cell, 1.0, 0.8, sides)
	if not vending.is_empty():
		_box(f, VENDING, m["dark"], vending, Vector3(0.0, 0.95, 0.05))
		_box(f, VENDING_FACE, m["fridge"], vending, Vector3(0.0, 1.2, -0.32))


## Archiv: Regalreihen mit Ordnern im Raster, ein Lesetisch.
static func _office_archive(f: Floor, cell: Rect2, facing: Vector2) -> void:
	var m := f.palette
	var rows: Array = [m["goods_a"], m["goods_b"], m["goods_c"]]
	for spot in f.raster(cell, 2.0, 0.5, facing, Vector2(0.2, 1.2), f.fit(9, 60)):
		_shelf_unit(f, spot, Vector3.ZERO, rows)
	var desk := f.at_wall(cell, 1.8, 1.8)
	if not desk.is_empty():
		_desk_single(f, desk)


## Restfüllung einer Bürozelle: Regale, Pflanzen, Aktenschränke, Papierkörbe, Serverschrank – je 25 m² eines,
## bis nichts mehr passt (at_wall bricht bei voller Zelle billig ab, siehe Floor.free_area).
static func _office_fill(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var rows: Array = [m["goods_b"], m["goods_c"], m["goods_a"]]
	var count := mini(2 + int(cell.get_area() / 25.0), 14)
	# Gewürfelter Einstieg in die Reihenfolge: Kleine Zellen bekommen nur zwei, drei Füllstücke, und die wären
	# sonst in jedem Büro der Stadt dieselben (Regal, Pflanze, Aktenschrank).
	var start := f.rng.randi() % 5
	for i in count:
		match (i + start) % 5:
			0:
				var shelf := f.at_wall(cell, 2.0, 0.5)
				if not shelf.is_empty():
					_shelf_unit(f, shelf, Vector3.ZERO, rows)
			1:
				_plant(f, cell)
			2:
				var filing := f.at_wall(cell, 0.6, 0.6)
				if not filing.is_empty():
					_box(f, FILING, m["metal"], filing, Vector3(0.0, 0.65, 0.0))
					_box(f, CARTON, m["white"], filing, Vector3(0.0, 1.425, 0.0))
			3:
				var bin := f.at_wall(cell, 0.5, 0.5)
				if not bin.is_empty():
					_cyl(f, 0.18, 0.5, m["dark"], bin, Vector3(0.0, 0.25, 0.0))
			4:
				var rack := f.at_wall(cell, 0.8, 0.9)
				if not rack.is_empty():
					_server_rack(f, rack)


# ------------------------------------------------------------------------------
#  Wohnung
# ------------------------------------------------------------------------------

## Wohnung. Zimmer nach Größe: WOHNKÜCHE (Küchenzeile, Wohngruppe mit Sofa und Fernsehwand, Esstisch mit
## Stühlen, Bücherwand) in der größten Zelle, SCHLAFZIMMER (Bett, Kleiderschrank mit Spiegel, Kommode,
## Schreibtisch) in der zweiten, BAD (Dusche, WC, Waschtisch, Waschmaschine, Wanne) in der kleinsten ab drei
## Zellen – in einer offenen Etage steht die Nasszelle als Kabine im Wohnraum. Weitere Zimmer der Mietskaserne
## ("flur") bekommen je ein Bett. Der Flur nur Garderobe und Schuhregal, er muss begehbar bleiben. Eine
## Etage ohne Trennwände (Erdgeschoss) wird zum LOFT: Schlafzone an einer Wand, Bad-Kabine, der Rest Wohnen;
## ab 150 m² Schlafmodule im Raster (so sieht ein Wohnsilo aus). Danach füllt _flat_fill jedes Zimmer mit
## Sesseln, Regalen, Lampen, Kartons, Fahrrad, Wäschekorb.
static func _furnish_flat(f: Floor) -> void:
	var cells := f.cells_by_area()
	var rooms: Array[Rect2] = []
	var corridor := Rect2()
	for cell in cells:
		if f.is_corridor(cell) and not corridor.has_area():
			corridor = cell
		else:
			rooms.append(cell)
	if rooms.is_empty():
		rooms.assign(cells)
		corridor = Rect2()
	if rooms.size() == 1 and rooms[0].get_area() >= 60.0:
		# Wohnhalle (Wohnsilo-Erdgeschoss): Zonenplan; das kleine Loft bleibt klassisch
		if not _zoned(f, rooms[0]):
			_flat_loft(f, rooms[0])
	else:
		# Themenräume nur in Wohnungen mit mehreren Zimmern: Die Einraumwohnung braucht Bett, Küche und Bad in
		# EINEM Raum – ein Thema allein ("Sofagrube") wäre dort keine Wohnung mehr.
		var zoned: Array[Rect2] = []
		if rooms.size() > 1:
			zoned = _zone_cells(f, rooms)
		var living: Rect2 = rooms[0]
		var bedroom: Rect2 = rooms[1] if rooms.size() > 1 else living
		if not zoned.has(living):
			_flat_living(f, living, rooms.size() == 1)
		if not zoned.has(bedroom):
			_flat_bedroom(f, bedroom, true)
		if rooms.size() > 2:
			if not zoned.has(rooms[rooms.size() - 1]):
				_flat_bath(f, rooms[rooms.size() - 1])
			# Mietskaserne: jedes weitere Zimmer eine eigene Wohnzelle (Bett, Kochnische, Tisch, Schrank, Fernseher)
			for i in range(2, rooms.size() - 1):
				if not zoned.has(rooms[i]):
					_flat_micro(f, rooms[i], i % 2 == 0)
		elif living.get_area() >= 40.0 and not zoned.has(living):
			_flat_bath_cabin(f, living)
		for room in rooms:
			if not zoned.has(room):
				_flat_fill(f, room)
	if corridor.has_area():
		_flat_corridor(f, corridor)
	f.room_lights(Color(1.0, 0.8, 0.55), cells)


## Loft (eine offene Zelle): Schlafzone (Tiefe 5 m) an einer Wand mit Betten im Raster, Bad-Kabine, dann
## der Wohnteil mit Küche, Wohngruppe, Esstisch – und bei viel Fläche weitere Wohngruppen und Esstische im
## Raster, bis die Halle voll ist.
static func _flat_loft(f: Floor, hall: Rect2) -> void:
	var n: Vector2 = f.door_n if f.door_cell.has_area() else SIDES_2D[f.rng.randi() % SIDES_2D.size()]
	var zones := f.slice(hall, -n, 5.0)     # Schlafen hinten, weg von der Tür
	var living: Rect2 = hall
	if zones[1].has_area():
		var sleeping: Rect2 = zones[0]
		living = zones[1]
		var sides := f.outer_sides(sleeping)
		var beds := f.wall_run(sleeping, 2.6, 2.3, -n, 0.6, f.fit(9, 40))
		for spot in beds:
			_bed(f, spot, true)
		for i in beds.size() / 2 + 1:
			var wardrobe := f.at_wall(sleeping, 1.8, 0.7, sides)
			if wardrobe.is_empty():
				break
			_box(f, WARDROBE, f.palette["dark"], wardrobe, Vector3(0.0, 1.0, 0.05))
			_box(f, MIRROR, f.palette["glass"], wardrobe, Vector3(0.4, 1.0, -0.27))
		_flat_fill(f, sleeping)
	_flat_bath_cabin(f, living)
	_flat_living(f, living, true)
	_flat_fill(f, living)


## Wohngruppen und Esstische im Raster (jede dritte ein Esstisch): so sieht ein Loft als WG aus, eine
## Wohnsilo-Halle als Schlafsaal-Wohnzimmer. Für Zellen ab 80 m² (Loft, Blockbau-Obergeschoss).
static func _flat_groups(f: Floor, cell: Rect2) -> void:
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]
	var groups := f.raster(cell, 3.6, 3.0, facing, Vector2(1.0, 1.2), f.fit(16, 120))
	for i in groups.size():
		if i % 3 == 2:
			_dining(f, groups[i])
		else:
			_living_group(f, groups[i])


## Wohnzelle der Mietskaserne (ein Zimmer = eine Wohnung): Bett, Kleiderschrank, Kochnische, Tisch für zwei,
## Lowboard mit Fernseher, Regal – rund 30 Meshes in einem 5-x-8-m-Zimmer.
static func _flat_micro(f: Floor, cell: Rect2, double: bool) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var bed := f.at_wall(cell, 2.6, 2.3, sides) if double else Dictionary()
	if not bed.is_empty():
		_bed(f, bed, true)
	else:
		bed = f.at_wall(cell, 1.8, 2.3, sides)
		if not bed.is_empty():
			_bed(f, bed, false)
	var kitchen := f.at_wall(cell, 2.6, 0.9, sides)
	if not kitchen.is_empty():
		_kitchen(f, kitchen, true)
	var wardrobe := f.at_wall(cell, 1.2, 0.7, sides)
	if not wardrobe.is_empty():
		_box(f, WARDROBE_S, m["dark"], wardrobe, Vector3(0.0, 1.0, 0.05))
	var dining := f.at_wall(cell, 2.4, 1.2, sides)
	if not dining.is_empty():
		_dining_small(f, dining)
	var tv := f.at_wall(cell, 1.6, 0.5, sides)
	if not tv.is_empty():
		_box(f, LOWBOARD, m["dark"], tv, Vector3(0.0, 0.225, 0.05))
		_box(f, TV_S, m["screen"], tv, Vector3(0.0, 0.95, 0.2))
	var books := f.at_wall(cell, 1.4, 0.5, sides)
	if not books.is_empty():
		_bookcase(f, books)
	if cell.get_area() >= 80.0:
		_flat_dorm(f, cell)


## Schlafsaal: Betten im Reihenraster, alle gleich ausgerichtet (Wohnsilo-Obergeschoss mit Räumen ab 80 m²,
## Schlafzone eines großen Lofts) – so liest man aus 40 m Höhe "hier schlafen viele".
static func _flat_dorm(f: Floor, cell: Rect2) -> void:
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]
	var beds := f.raster(cell, 2.6, 2.4, facing, Vector2(0.6, 1.2), f.fit(9, 80))
	for i in beds.size():
		_bed(f, beds[i], i % 3 != 2)


## Wohnküche: Küchenzeile (ersatzweise die kurze), Wohngruppe an der Wand (ersatzweise Sofa und Fernseher
## getrennt), Esstisch (ersatzweise Tisch für zwei), Bücherwand, Stehlampe.
static func _flat_living(f: Floor, cell: Rect2, single: bool) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var kitchen := f.at_wall(cell, 3.4, 0.9, sides)
	if not kitchen.is_empty():
		_kitchen(f, kitchen, false)
	else:
		kitchen = f.at_wall(cell, 2.6, 0.9, sides)
		if not kitchen.is_empty():
			_kitchen(f, kitchen, true)
	var group := f.at_wall(cell, 3.6, 3.0, sides)
	if not group.is_empty():
		_living_group(f, group)
	else:
		var sofa := f.at_wall(cell, 2.8, 1.1, sides)
		if not sofa.is_empty():
			_sofa(f, sofa, Vector3(0.0, 0.0, 0.05), 1.0, m["linen"])
		var tv := f.at_wall(cell, 1.6, 0.5, sides)
		if not tv.is_empty():
			_box(f, LOWBOARD, m["dark"], tv, Vector3(0.0, 0.225, 0.05))
			_box(f, TV_S, m["screen"], tv, Vector3(0.0, 0.95, 0.2))
	var dining := f.island(cell, 2.6, 2.4)
	if not dining.is_empty():
		_dining(f, dining)
	else:
		dining = f.at_wall(cell, 2.4, 1.2, sides)
		if not dining.is_empty():
			_dining_small(f, dining)
	var books := f.at_wall(cell, 1.4, 0.5, sides)
	if not books.is_empty():
		_bookcase(f, books)
	var lamp := f.at_wall(cell, 0.6, 0.6, sides)
	if not lamp.is_empty():
		_floor_lamp(f, lamp, Vector3.ZERO)
	if single:
		_plant(f, cell)
	if cell.get_area() >= 80.0:
		_flat_groups(f, cell)


## Schlafzimmer: Doppelbett (ersatzweise Einzelbett), Kleiderschrank mit Spiegel (ersatzweise schmal),
## Kommode, Schreibtisch mit Monitor, Wäschekorb.
static func _flat_bedroom(f: Floor, cell: Rect2, double: bool) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var bed := f.at_wall(cell, 2.6, 2.3, sides) if double else Dictionary()
	if not bed.is_empty():
		_bed(f, bed, true)
	else:
		bed = f.at_wall(cell, 1.8, 2.3, sides)
		if not bed.is_empty():
			_bed(f, bed, false)
	var wardrobe := f.at_wall(cell, 1.8, 0.7, sides)
	if not wardrobe.is_empty():
		_box(f, WARDROBE, m["dark"], wardrobe, Vector3(0.0, 1.0, 0.05))
		_box(f, MIRROR, m["glass"], wardrobe, Vector3(0.4, 1.0, -0.27))
	else:
		wardrobe = f.at_wall(cell, 1.2, 0.7, sides)
		if not wardrobe.is_empty():
			_box(f, WARDROBE_S, m["dark"], wardrobe, Vector3(0.0, 1.0, 0.05))
	var dresser := f.at_wall(cell, 1.2, 0.6, sides)
	if not dresser.is_empty():
		_box(f, DRESSER, m["wood"], dresser, Vector3(0.0, 0.4, 0.05))
		_box(f, CARTON, m["goods_c"], dresser, Vector3(-0.25, 0.925, 0.05))
		_cyl(f, 0.11, 0.3, m["warm"], dresser, Vector3(0.3, 0.95, 0.05))
	if cell.get_area() >= 12.0:
		var desk := f.at_wall(cell, 1.8, 1.8, sides)
		if not desk.is_empty():
			_desk_single(f, desk)
	var basket := f.at_wall(cell, 0.6, 0.6, sides)
	if not basket.is_empty():
		_cyl(f, 0.22, 0.5, m["pale"], basket, Vector3(0.0, 0.25, 0.0))
	if cell.get_area() >= 80.0:
		_flat_dorm(f, cell)


## Bad als eigener Raum: Dusche mit Glaswand, WC, Waschtisch mit Spiegel, Waschmaschine, Wanne, Badematte.
static func _flat_bath(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var shower := f.at_wall(cell, 1.0, 1.0, sides)
	if not shower.is_empty():
		_box(f, SHOWER_TRAY, m["white"], shower, Vector3(0.0, 0.05, 0.0))
		_box(f, SHOWER_GLASS, m["glass"], shower, Vector3(0.0, 0.65, -0.43))
	var toilet := f.at_wall(cell, 0.7, 0.8, sides)
	if not toilet.is_empty():
		_box(f, TOILET, m["white"], toilet, Vector3(0.0, 0.2, -0.05))
		_box(f, TOILET_TANK, m["white"], toilet, Vector3(0.0, 0.6, 0.3))
	var sink := f.at_wall(cell, 0.8, 0.6, sides)
	if not sink.is_empty():
		_box(f, VANITY, m["wood"], sink, Vector3(0.0, 0.4, 0.05))
		_box(f, SINK, m["white"], sink, Vector3(0.0, 0.83, 0.0))
		_box(f, TOWEL, m["fabric"], sink, Vector3(0.0, 0.75, 0.27))
	var washer := f.at_wall(cell, 0.7, 0.7, sides)
	if not washer.is_empty():
		_box(f, WASHER, m["white"], washer, Vector3(0.0, 0.425, 0.05))
		_box(f, WASHER_DOOR, m["dark"], washer, Vector3(0.0, 0.5, -0.27))
	var tub := f.at_wall(cell, 1.8, 0.8, sides)
	if not tub.is_empty():
		_box(f, TUB, m["white"], tub, Vector3(0.0, 0.275, 0.0))
		_box(f, TUB_WATER, m["glass"], tub, Vector3(0.0, 0.56, 0.0))   # knapp über dem Rand, sonst steckt es im Kasten
	var mat := f.island(cell, 1.0, 0.7)
	if not mat.is_empty():
		f.put(MeshFactory.plane(Vector2(0.8, 0.5)), m["rug"], mat, Vector3(0.0, FLOOR_TOP + 0.005, 0.0))


## Nasszelle als Kabine im offenen Wohnraum (Loft, Zweizeller): vier halbhohe Wände mit Leuchtkante wie die
## Trennwände (eine mit Türlücke), darin WC, Dusche, Waschtisch, Handtuch – 15 Meshes auf 2,0 x 2,0 m.
static func _flat_bath_cabin(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var cabin := f.island(cell, 2.0, 2.0)
	if cabin.is_empty():
		return
	var top := CUTAWAY_WALL_HEIGHT + 0.025
	for z: float in [-0.96, 0.96]:
		_box(f, CABIN_WALL, m["wall"], cabin, Vector3(0.0, 0.55, z))
		_box(f, CABIN_EDGE, m["edge"], cabin, Vector3(0.0, top, z))
	_box(f, CABIN_WALL_SIDE, m["wall"], cabin, Vector3(0.96, 0.55, 0.0))
	_box(f, CABIN_EDGE_SIDE, m["edge"], cabin, Vector3(0.96, top, 0.0))
	_box(f, CABIN_WALL_DOOR, m["wall"], cabin, Vector3(-0.96, 0.55, 0.42))
	_box(f, CABIN_EDGE_DOOR, m["edge"], cabin, Vector3(-0.96, top, 0.42))
	_box(f, TOILET, m["white"], cabin, Vector3(0.5, 0.2, 0.5))
	_box(f, TOILET_TANK, m["white"], cabin, Vector3(0.5, 0.6, 0.8))
	_box(f, SHOWER_TRAY, m["white"], cabin, Vector3(-0.45, 0.05, -0.45))
	_box(f, VANITY, m["wood"], cabin, Vector3(0.45, 0.4, -0.6))
	_box(f, SINK, m["white"], cabin, Vector3(0.45, 0.83, -0.6))
	_box(f, TOWEL, m["fabric"], cabin, Vector3(0.0, 0.75, 0.9))


## Flur einer Wohnung: Garderobe mit Mänteln und Schuhregal an den Wänden, sonst frei (Navigation).
static func _flat_corridor(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var coats := f.at_wall(cell, 1.0, 0.4)
	if not coats.is_empty():
		_box(f, COAT_RAIL, m["wood"], coats, Vector3(0.0, 1.5, 0.15))
		for x: float in [-0.25, 0.2]:
			_box(f, COAT, m["fabric"] if x < 0.0 else m["dark"], coats, Vector3(x, 1.15, 0.1))
	var shoes := f.at_wall(cell, 0.9, 0.4)
	if not shoes.is_empty():
		_box(f, SHOE_RACK, m["wood"], shoes, Vector3(0.0, 0.15, 0.05))


## Restfüllung eines Zimmers: Pflanze, Bücherwand, Sessel mit Teppich, Sideboard mit Lampe, Stehlampe,
## Kartonstapel, Fahrrad an der Wand, Wäschekorb – je 12 m² eines.
static func _flat_fill(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var count := mini(1 + int(cell.get_area() / 12.0), 16)
	var start := f.rng.randi() % 8   # gewürfelter Einstieg, siehe _office_fill
	for i in count:
		match (i + start) % 8:
			0:
				_plant(f, cell)
			1:
				var books := f.at_wall(cell, 1.4, 0.5)
				if not books.is_empty():
					_bookcase(f, books)
			2:
				var chair := f.island(cell, 1.8, 1.8)
				if not chair.is_empty():
					_armchair(f, chair)
			3:
				var board := f.at_wall(cell, 1.8, 0.6)
				if not board.is_empty():
					_box(f, SIDEBOARD, m["wood"], board, Vector3(0.0, 0.4, 0.0))
					_cyl(f, 0.18, 0.35, m["warm"], board, Vector3(0.5, 0.98, 0.0))
			4:
				var lamp := f.at_wall(cell, 0.6, 0.6)
				if not lamp.is_empty():
					_floor_lamp(f, lamp, Vector3.ZERO)
			5:
				var crates := f.at_wall(cell, 0.7, 0.7)
				if not crates.is_empty():
					_box(f, CRATE_STACK, m["crate"], crates, Vector3(0.0, 0.2, 0.0))
					_box(f, CARTON, m["crate"], crates, Vector3(0.05, 0.525, 0.0))
			6:
				var bike := f.at_wall(cell, 1.8, 0.6)
				if not bike.is_empty():
					for x: float in [-0.55, 0.55]:
						_cyl(f, 0.33, 0.05, m["dark"], bike, Vector3(x, 0.33, 0.0), true)
					_box(f, BIKE_FRAME, m["metal"], bike, Vector3(0.0, 0.55, 0.0))
			7:
				var basket := f.at_wall(cell, 0.6, 0.6)
				if not basket.is_empty():
					_cyl(f, 0.22, 0.5, m["pale"], basket, Vector3(0.0, 0.25, 0.0))


# ------------------------------------------------------------------------------
#  Labor
# ------------------------------------------------------------------------------

## Labor. An den Wänden zuerst die Handschrift: eine REIHE TANKS mit leuchtendem Inhalt und Präparat darin,
## Abzüge mit Glasschieber, Probenkühlschränke mit Leuchttür, Gasflaschen-Rack, Wandkonsolen, Rohre. In der
## Mitte ARBEITSTISCHE im Raster mit Monitoren, Zentrifuge, Kolben, Probenständer und Hockern. Dann Gitterboden-
## Streifen mit Unterlicht und die Füllung (Schränke, Biohazard-Tonnen, Waschbecken, Pflanzen). Kaltes Licht.
static func _furnish_lab(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var main: Rect2 = cells[0]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]
	var zoned := _zone_cells(f, cells)   # große Zellen: Zonenplan statt Tischraster
	var tank_anchor := main.get_center()
	var tanks_placed := 0
	for cell in cells:
		if zoned.has(cell):
			continue
		var sides := f.outer_sides(cell)
		var wanted := clampi(1 + int(cell.get_area() / 30.0), 1, 6)
		var tanks := f.wall_run(cell, 1.3, 1.3, sides[f.rng.randi() % sides.size()], 0.4, f.fit(4, wanted))
		for tank in tanks:
			_cyl(f, 0.55, 0.3, m["metal"], tank, Vector3(0.0, 0.15, 0.0))
			_cyl(f, 0.45, 1.6, m["tank"], tank, Vector3(0.0, 1.1, 0.0))
			f.put(MeshFactory.sphere(0.22, 0.5), m["dark"], tank, Vector3(0.0, 1.0, 0.0))     # Präparat
			_cyl(f, 0.38, 0.2, m["metal"], tank, Vector3(0.0, 2.0, 0.0))  # kleiner als die Säule: Leuchtring von oben sichtbar
			if tanks_placed == 0:
				tank_anchor = tank["pos"]
			tanks_placed += 1
		for i in 1 + int(cell.get_area() / 60.0):
			var hood := f.at_wall(cell, 1.6, 0.9, sides)
			if hood.is_empty():
				break
			_box(f, HOOD_BODY, m["pale"], hood, Vector3(0.0, 1.1, 0.05))
			_box(f, HOOD_SASH, m["glass"], hood, Vector3(0.0, 1.2, -0.37))
			_box(f, HOOD_LIGHT, m["cold"], hood, Vector3(0.0, 2.15, -0.42))
		var fridge := f.at_wall(cell, 0.9, 0.8, sides)
		if not fridge.is_empty():
			_box(f, LAB_FRIDGE, m["metal"], fridge, Vector3(0.0, 1.0, 0.05))
			_box(f, LAB_FRIDGE_DOOR, m["fridge"], fridge, Vector3(0.0, 1.05, -0.32))
			_box(f, LED, m["led_green"], fridge, Vector3(0.3, 1.9, -0.31))
		var console := f.at_wall(cell, 1.8, 0.7, sides)
		if not console.is_empty():
			_box(f, CONSOLE, m["metal"], console, Vector3(0.0, 0.6, 0.05))
			_box(f, CONSOLE_SCREEN, m["screen"], console, Vector3(0.0, 1.5, 0.2))
			_box(f, LED, m["led_green"], console, Vector3(0.6, 1.0, -0.26))
	var gas := f.at_wall(main, 1.2, 0.5) if not zoned.has(main) else Dictionary()
	if not gas.is_empty():
		var colors: Array = [m["goods_a"], m["goods_b"], m["goods_c"]]
		for i in 3:
			_cyl(f, 0.12, 1.4, colors[i], gas, Vector3(-0.35 + i * 0.35, 0.7, 0.0))
		_box(f, GAS_FRAME, m["metal"], gas, Vector3(0.0, 1.0, 0.05))

	# Rohre: zwei liegende Zylinder an einer Wand, unter der Schnittkante, damit man sie von oben sieht
	var pipe_cell: Rect2 = cells[f.rng.randi() % cells.size()]
	var pipe_len := snappedf(clampf(minf(pipe_cell.size.x, pipe_cell.size.y) - 1.2, 2.0, 8.0), 0.5)
	var pipes := f.at_wall(pipe_cell, pipe_len, 0.3) if not zoned.has(pipe_cell) else Dictionary()
	if not pipes.is_empty():
		_cyl(f, 0.09, pipe_len, m["metal"], pipes, Vector3(0.0, 0.55, 0.05), true)
		_cyl(f, 0.06, pipe_len, m["pipe"], pipes, Vector3(0.0, 0.82, 0.08), true)

	# Arbeitstische im Raster (Tisch 1,0 + Hocker 0,8 tief), darauf Instrumente
	for cell in cells:
		if zoned.has(cell):
			continue
		for bench in f.raster(cell, 3.0, 1.8, facing, Vector2(0.8, 1.2), f.fit(11, 120)):
			_box(f, BENCH, m["pale"], bench, Vector3(0.0, 0.45, 0.4))
			for x: float in [-1.0, 0.6]:
				_box(f, MONITOR, m["screen"], bench, Vector3(x, 1.08, 0.6))
			_cyl(f, 0.22, 0.3, m["metal"], bench, Vector3(0.0, 1.05, 0.4))           # Zentrifuge
			_cyl(f, 0.2, 0.04, m["slit"], bench, Vector3(0.0, 1.22, 0.4))            # ihr Leuchtdeckel
			for x: float in [-0.4, 1.1]:
				_cyl(f, 0.08, 0.3, m["tank"], bench, Vector3(x, 1.05, 0.25))          # Kolben
			_box(f, SAMPLE_RACK, m["goods_b"], bench, Vector3(-1.2, 1.025, 0.2))
			for x: float in [-0.7, 0.7]:
				_cyl(f, 0.16, 0.7, m["dark"], bench, Vector3(x, 0.35, -0.5))          # Hocker

	# Gitterboden-Streifen mit schwachem Unterlicht (unter der Glow-Schwelle: kalter Schimmer, kein Blühen)
	var strip_len := snappedf(maxf(minf(main.size.x, main.size.y) - 1.5, 2.0), 0.5)
	for i in 0 if zoned.has(main) else 2:
		var strip := f.island(main, strip_len, 0.9, facing)
		if not strip.is_empty():
			f.put(MeshFactory.plane(Vector2(strip_len, 0.8)), m["grid"], strip, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))

	for cell in cells:
		if not zoned.has(cell):
			_lab_fill(f, cell)
	f.light(Color(0.7, 0.95, 1.0), LIGHT_ENERGY, main.size.length() + LIGHT_RANGE_PAD, main.get_center())
	f.light(m["neon_color"], 1.6, 7.0, tank_anchor)


## Restfüllung eines Laborraums: Unterschrank mit Kolben, Biohazard-Tonne, Waschbecken, Pflanze – je 25 m² eines.
static func _lab_fill(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var count := mini(2 + int(cell.get_area() / 25.0), 12)
	var start := f.rng.randi() % 4   # gewürfelter Einstieg, siehe _office_fill
	for i in count:
		match (i + start) % 4:
			0:
				var cabinet := f.at_wall(cell, 1.5, 0.6)
				if not cabinet.is_empty():
					_box(f, LAB_CABINET, m["metal"], cabinet, Vector3(0.0, 0.45, 0.0))
					_cyl(f, 0.08, 0.3, m["tank"], cabinet, Vector3(-0.4, 1.05, 0.0))
					_box(f, SAMPLE_RACK, m["goods_c"], cabinet, Vector3(0.3, 1.025, 0.0))
			1:
				var bin := f.at_wall(cell, 0.7, 0.7)
				if not bin.is_empty():
					_cyl(f, 0.25, 0.7, m["goods_c"], bin, Vector3(0.0, 0.35, 0.0))
					_cyl(f, 0.27, 0.06, m["dark"], bin, Vector3(0.0, 0.73, 0.0))
			2:
				var sink := f.at_wall(cell, 0.9, 0.6)
				if not sink.is_empty():
					_box(f, BASIN_BASE, m["metal"], sink, Vector3(0.0, 0.425, 0.05))
					_box(f, BASIN, m["white"], sink, Vector3(0.0, 0.91, 0.0))
			3:
				_plant(f, cell)


# ------------------------------------------------------------------------------
#  Lager
# ------------------------------------------------------------------------------

## Lager. REGALREIHEN im Raster (Ständer, drei Böden, zwei Lagen Kisten – 4 m oder 6 m lang, 2 m Gasse für den
## Stapler), dazwischen Paletten mit Kistenstapeln und Fässern, Gitterboxen, ein Gabelstapler mit Warnlicht, ein
## Förderband mit Paketen, Hubwagen, Notleuchte; im Nebenraum die Büroecke (Schreibtisch, Spinde, Regal).
static func _furnish_storage(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var hall: Rect2 = cells[0]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]   # Gassen parallel
	var long_side := maxf(hall.size.x, hall.size.y)
	var rack_len := 6.0 if long_side >= 12.0 else 4.0
	var shelf := SHELF_6 if rack_len == 6.0 else SHELF_4
	var crates: Array = [m["crate"], m["goods_b"], m["crate"], m["goods_a"], m["crate"], m["goods_c"]]
	var per_level := int(rack_len / 2.0)
	var zoned := _zone_cells(f, cells)   # große Hallen: Zonenplan statt Regalraster
	for cell in cells:
		if zoned.has(cell) or (cell.get_area() < 40.0 and cell != hall):
			continue
		for rack in f.raster(cell, rack_len, 1.2, facing, Vector2(0.5, 2.0), f.fit(5 + 2 * per_level, 60)):
			for x: float in [-rack_len / 2.0 + 0.05, rack_len / 2.0 - 0.05]:
				_box(f, UPRIGHT, m["metal"], rack, Vector3(x, 1.2, 0.0))
			for y: float in [0.1, 1.2, 2.3]:
				_box(f, shelf, m["dark"], rack, Vector3(0.0, y, 0.0))
			for i in per_level:
				var x := -rack_len / 2.0 + 1.0 + i * 2.0
				_box(f, CRATE_L, crates[i % crates.size()], rack, Vector3(x, 0.53, 0.0))
				_box(f, CRATE_M, crates[(i + 3) % crates.size()], rack, Vector3(x, 1.58, 0.0))

	var hall_zoned := zoned.has(hall)
	for i in 3 + int(hall.get_area() / 40.0):
		var cell: Rect2 = cells[i % cells.size()]
		if zoned.has(cell):
			continue
		var pallet := f.at_wall(cell, 1.3, 1.0) if i % 3 != 1 else f.island(cell, 1.3, 1.0, facing)
		if pallet.is_empty():
			continue
		_pallet(f, pallet, i % 4 != 3)
	for i in 0 if hall_zoned else 1 + int(hall.get_area() / 80.0):
		var cage := f.at_wall(hall, 1.2, 1.0)
		if cage.is_empty():
			break
		_box(f, PALLET, m["wood"], cage, Vector3(0.0, 0.075, 0.0))
		for x: float in [-0.5, 0.5]:
			_box(f, CAGE_SIDE, m["metal"], cage, Vector3(x, 0.6, 0.0))
		_box(f, CAGE_BACK, m["metal"], cage, Vector3(0.0, 0.6, 0.4))
		_box(f, CAGE_GOODS, m["goods_c"], cage, Vector3(0.0, 0.45, 0.0))

	var fork := f.island(hall, 1.4, 3.4, facing) if not hall_zoned else Dictionary()
	if not fork.is_empty():
		_box(f, FORK_BODY, m["goods_c"], fork, Vector3(0.0, 0.5, -0.3))
		_box(f, FORK_WEIGHT, m["dark"], fork, Vector3(0.0, 0.3, -1.1))
		_box(f, FORK_SEAT, m["dark"], fork, Vector3(0.0, 1.2, -0.4))
		for x: float in [-0.45, 0.45]:
			_box(f, FORK_POST, m["metal"], fork, Vector3(x, 1.55, -0.9))
			_box(f, FORK_MAST, m["metal"], fork, Vector3(x * 0.8, 1.1, 0.6))
			_box(f, FORK_TINE, m["metal"], fork, Vector3(x * 0.6, 0.1, 1.2))
		_box(f, FORK_ROOF, m["metal"], fork, Vector3(0.0, 2.13, -0.4))
		_cyl(f, 0.08, 0.12, m["led_amber"], fork, Vector3(0.0, 2.22, -0.4))
	if hall.get_area() >= 60.0 and not hall_zoned:
		var belt := f.at_wall(hall, 4.2, 1.0)
		if belt.is_empty():
			belt = f.island(hall, 4.2, 1.0, facing)
		if not belt.is_empty():
			_box(f, BELT_FRAME, m["metal"], belt, Vector3(0.0, 0.3, 0.0))
			_box(f, BELT, m["dark"], belt, Vector3(0.0, 0.64, 0.0))
			for x: float in [-1.95, 1.95]:
				_box(f, BELT_DRUM, m["metal"], belt, Vector3(x, 0.6, 0.0))
			for x: float in [-1.2, 0.2, 1.3]:
				_box(f, PARCEL, m["crate"], belt, Vector3(x, 0.83, 0.0))
	var jack := f.island(hall, 0.7, 1.9) if not hall_zoned else Dictionary()
	if not jack.is_empty():
		_box(f, JACK, m["metal"], jack, Vector3(0.0, 0.15, -0.2))
		_box(f, JACK_HANDLE, m["metal"], jack, Vector3(0.0, 0.6, 0.3))
	var exit_light := f.at_wall(cells[cells.size() - 1], 0.5, 0.2)
	if not exit_light.is_empty():
		_box(f, EXIT, m["led_amber"], exit_light, Vector3(0.0, 0.95, 0.05))

	if cells.size() > 1 and not zoned.has(cells[cells.size() - 1]):
		var office: Rect2 = cells[cells.size() - 1]
		var desk := f.at_wall(office, 1.8, 1.8)
		if not desk.is_empty():
			_desk_single(f, desk)
		var sides := f.outer_sides(office)
		var lockers := f.wall_run(office, 0.5, 0.55, sides[f.rng.randi() % sides.size()], 0.0, 4)
		for i in lockers.size():
			_box(f, LOCKER, m["metal"] if i % 2 == 0 else m["dark"], lockers[i], Vector3(0.0, 0.95, 0.0))
		var shelf_spot := f.at_wall(office, 2.0, 0.5)
		if not shelf_spot.is_empty():
			_shelf_unit(f, shelf_spot, Vector3.ZERO, [m["goods_b"], m["crate"], m["goods_a"]])
	for cell in cells:
		if not zoned.has(cell):
			_storage_drums(f, cell)
	f.room_lights(Color(1.0, 0.72, 0.42), cells)


## Fässer an den Wänden eines Lagerraums – je 40 m² eines.
static func _storage_drums(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	for i in 1 + int(cell.get_area() / 40.0):
		var drums := f.at_wall(cell, 0.7, 0.7)
		if drums.is_empty():
			break
		_cyl(f, DRUM_LID, 0.85, m["goods_a"] if i % 2 == 0 else m["metal"], drums, Vector3(0.0, 0.425, 0.0))


## Restfüllung eines Lager-Themenraums (siehe _room_fill): Paletten an den Wänden – je 12 m² eine, jede vierte
## mit Fässern – und die Fässer der klassischen Halle.
static func _storage_fill(f: Floor, cell: Rect2) -> void:
	var start := f.rng.randi() % 4
	for i in mini(2 + int(cell.get_area() / 12.0), 10):
		var pallet := f.at_wall(cell, 1.3, 1.0)
		if pallet.is_empty():
			break
		_pallet(f, pallet, (i + start) % 4 != 3)
	_storage_drums(f, cell)


# ------------------------------------------------------------------------------
#  Keller (siehe KELLER UND DURCHGÄNGE)
# ------------------------------------------------------------------------------

## KELLERLAGER: Technikraum (Szene "cel_plant" oder "cel_generator" aus interior_vignettes_work.gd) im Hinterraum oder als
## Streifen der Halle gegenüber dem Aufzug, in kleinen Kellern gewürfelt das Ganze; im Rest Regalreihen mit Natrium-
## Leuchtbalken obenauf, Paletten und Gitterboxen an den Wänden, Fässer. Große Hallen richtet der Zonenplaner mit den
## Kellerthemen ein (_zone_key). Licht: Natriumdampf über dem Lager, Türkis im Technikraum.
static func _furnish_cellar(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var hall: Rect2 = cells[0]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]   # Regalgassen parallel
	var zoned := _zone_cells(f, cells)   # große Hallen: Zonenplan mit Heizraum, Generatoren, Tanklager ...
	# 1. TECHNIKRAUM
	var plant := Rect2()
	var store := hall
	var back: Rect2 = cells[cells.size() - 1]
	if cells.size() > 1 and not zoned.has(back) and back.get_area() >= CELLAR_PLANT_MIN_AREA:
		plant = back
	elif not zoned.has(hall):
		var away := -f.lift_n if f.lift_n != Vector2.ZERO else facing
		var parts := f.slice(hall, away, CELLAR_PLANT_DEPTH)
		if parts[1].has_area() and parts[1].get_area() >= 20.0:
			plant = parts[0]
			store = parts[1]
		elif f.flavour < CELLAR_PLANT_ONLY:
			plant = hall
			store = Rect2()
	if plant.has_area():
		var generator := fposmod(f.flavour * 7.0, 1.0) < CELLAR_GENERATOR_SHARE
		VignettesWork.furnish(f, plant, "cel_generator" if generator else "cel_plant")
	# 2. LAGER
	var crates: Array = [m["crate"], m["goods_b"], m["crate"], m["goods_a"], m["crate"], m["goods_c"]]
	var stores: Array[Rect2] = []
	for cell in cells:
		if zoned.has(cell) or cell == plant:
			continue
		var area := store if cell == hall else cell
		if area.has_area():
			stores.append(area)
	for area in stores:
		if area.get_area() < 24.0:
			continue
		for rack in f.raster(area, CELLAR_RACK, 1.2, facing, Vector2(0.6, 2.2), f.fit(13, 30)):
			_cellar_rack(f, rack, crates)
	for area in stores:
		for i in mini(1 + int(area.get_area() / 25.0), 8):
			if i % 3 == 2:
				var cage := f.at_wall(area, 1.2, 1.0)
				if cage.is_empty():
					break
				_box(f, PALLET, m["wood"], cage, Vector3(0.0, 0.075, 0.0))
				for x: float in [-0.5, 0.5]:
					_box(f, CAGE_SIDE, m["metal"], cage, Vector3(x, 0.6, 0.0))
				_box(f, CAGE_BACK, m["metal"], cage, Vector3(0.0, 0.6, 0.4))
				_box(f, CAGE_GOODS, m["goods_c"] if i % 2 == 0 else m["goods_b"], cage, Vector3(0.0, 0.45, 0.0))
				continue
			var pallet := f.at_wall(area, 1.3, 1.0)
			if pallet.is_empty():
				break
			_pallet(f, pallet, i % 4 != 3)
		_storage_drums(f, area)
	# 3. LICHT
	var lit := store if store.has_area() else hall
	f.light(CELLAR_LIGHT_SODIUM, LIGHT_ENERGY * 1.1, minf(lit.size.length() + LIGHT_RANGE_PAD, CELLAR_LIGHT_RANGE), lit.get_center())
	var second := plant if plant.has_area() and plant != lit else (cells[1] if cells.size() > 1 else Rect2())
	if second.has_area():
		f.light(CELLAR_LIGHT_TEAL, LIGHT_ENERGY, minf(second.size.length() + LIGHT_RANGE_PAD, CELLAR_LIGHT_RANGE),
			second.get_center())


## Kellerregal: zwei Ständer, drei Böden, Kisten auf den unteren beiden, eine kleine obenauf, und ein NATRIUM-LEUCHTBALKEN auf
## dem obersten Boden – von oben ist jede Regalreihe eine glühende Linie (13 Meshes auf 4,0 x 1,2 m, Oberkante 2,78).
static func _cellar_rack(f: Floor, rack: Dictionary, crates: Array) -> void:
	var m := f.palette
	for x: float in [-CELLAR_RACK / 2.0 + 0.05, CELLAR_RACK / 2.0 - 0.05]:
		_box(f, UPRIGHT, m["metal"], rack, Vector3(x, 1.2, 0.0))
	for y: float in [0.1, 1.2, 2.3]:
		_box(f, SHELF_4, m["dark"], rack, Vector3(0.0, y, 0.0))
	for i in 2:
		var x := -1.0 + i * 2.0
		_box(f, CRATE_L, crates[i % crates.size()], rack, Vector3(x, 0.53, 0.0))
		_box(f, CRATE_M, crates[(i + 3) % crates.size()], rack, Vector3(x, 1.58, 0.0))
	_box(f, CRATE_S, crates[2], rack, Vector3(-1.2, 2.555, 0.1))
	_box(f, Vector3(CELLAR_RACK - 0.3, 0.04, 0.22), m["sodium"], rack, Vector3(0.0, 2.35, -0.3))


## KNOCHEN eines Kellers (vor der Einrichtung, jede Kellernutzung): Warnstreifen um den Aufzug, Rohrböcke an bis zu zwei
## Außenwänden je großer Zelle (höchstens CELLAR_PIPE_MAX Abschnitte), eine Kabeltrasse an der nächsten freien Außenwand,
## ein Sicherungsschrank. Rohrböcke und Trasse stehen nur an AUSSENwänden – an einer Trennwand stünden sie im Raum daneben.
static func _cellar_bones(f: Floor) -> void:
	_lift_apron(f)
	var cells := f.cells_by_area()
	var segments := 0
	var tray_done := false
	for cell in cells:
		if segments >= CELLAR_PIPE_MAX:
			break
		if f.is_corridor(cell) or cell.get_area() < 16.0:
			continue
		var walls := _outer_walls(f, cell)
		if walls.is_empty():
			continue
		var runs := mini(2 if cell.get_area() >= 80.0 else 1, walls.size())
		for k in runs:
			var limit := f.fit(8, CELLAR_PIPE_MAX - segments)
			var spots := f.wall_run(cell, CELLAR_PIPE_RUN.x, CELLAR_PIPE_RUN.y, walls[k], 0.25, limit)
			for i in spots.size():
				_pipe_rack(f, spots[i], segments + i)
			segments += spots.size()
		if not tray_done and walls.size() > runs:
			var trays := f.wall_run(cell, CELLAR_TRAY_RUN.x, CELLAR_TRAY_RUN.y, walls[runs], 0.6, f.fit(5, CELLAR_TRAY_MAX))
			for tray in trays:
				_cable_tray(f, tray)
			tray_done = not trays.is_empty()
	var fuse := f.at_wall(cells[0], 1.6, 0.5)
	if not fuse.is_empty():
		_fuse_cabinet(f, fuse)


## Seiten der Zelle, die auf einer AUSSENwand liegen – ab einer Seite aus dem Seed, die Wand des Aufzugs zuletzt (vor ihr ist
## das meiste ohnehin gesperrt).
static func _outer_walls(f: Floor, cell: Rect2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var start := int(f.flavour * 997.0) % 4
	for k in 4:
		var n: Vector2 = SIDES_2D[(start + k) % 4]
		var axis := 0 if n.x != 0.0 else 1
		var edge := cell.end[axis] if n[axis] > 0.0 else cell.position[axis]
		var wall := f.inner_rect.end[axis] if n[axis] > 0.0 else f.inner_rect.position[axis]
		if absf(edge - wall) < 0.05:
			result.append(n)
	if result.has(f.lift_n):
		result.erase(f.lift_n)
		result.append(f.lift_n)
	return result


## Liegt die Stellfläche (rect, Rückseite n) an einer AUSSENwand der Etage? (_back_panels im Keller)
static func _on_outer_wall(f: Floor, rect: Rect2, n: Vector2) -> bool:
	var axis := 0 if n.x != 0.0 else 1
	var edge := rect.end[axis] if n[axis] > 0.0 else rect.position[axis]
	var wall := f.inner_rect.end[axis] if n[axis] > 0.0 else f.inner_rect.position[axis]
	return absf(edge - wall) < 0.15


## Stücke, die zu einer Reihe zusammenwachsen (Rohrbock, Kabeltrasse), OHNE den Jitter von piece_node: Zwei Grad Drehung auf
## drei Meter sind fünf Zentimeter Versatz am Stoß – die Leitung sähe gebrochen aus.
static func _unjitter(f: Floor, spot: Dictionary) -> void:
	var node := f.piece_node(spot)
	var n: Vector2 = spot["n"]
	var pos: Vector2 = spot["pos"]
	node.position = Vector3(pos.x, 0.0, pos.y)
	node.rotation.y = atan2(n.x, n.y)


## Rohrbock (3,0 x 0,5 an der Wand): zwei Böcke, eine dicke lackierte und eine dünne Kupferleitung, die über den Stellplatz
## hinaus bis an den Nachbarbock reichen, Flansch am Stoß, an jedem zweiten ein rotes Ventilrad, an jedem dritten ein
## glimmendes Manometer – und davor auf dem Boden eine Natrium-Leuchtleiste (0,22 m): Von oben sind die Kellerwände damit
## glühende Linien. 6 bis 8 Meshes, Oberkante 0,76 m.
static func _pipe_rack(f: Floor, spot: Dictionary, index: int) -> void:
	var m := f.palette
	_unjitter(f, spot)
	var length := CELLAR_PIPE_RUN.x + 0.26
	for x: float in [-1.3, 1.3]:
		_box(f, Vector3(0.1, 0.78, 0.36), m["metal"], spot, Vector3(x, 0.39, 0.05))
	_cyl(f, 0.14, length, m["petrol"] if index % 3 != 2 else m["pale"], spot, Vector3(0.0, 0.62, 0.1), true)
	_cyl(f, 0.08, length, m["pipe"], spot, Vector3(0.0, 0.3, 0.06), true)
	_cyl(f, 0.19, 0.1, m["metal"], spot, Vector3(length / 2.0 - 0.05, 0.62, 0.1), true)
	if index % 2 == 0:
		var wheel := f.put(MeshFactory.torus(0.1, 0.2, 12, 6), m["red"], spot, Vector3(0.45, 0.62, -0.12))
		wheel.rotation.x = PI / 2.0   # Rad steht senkrecht, zeigt in den Raum
	if index % 3 == 1:
		var gauge := _cyl(f, 0.11, 0.05, m["warm"], spot, Vector3(-0.6, 0.62, -0.06))
		gauge.rotation.x = PI / 2.0
	_box(f, Vector3(CELLAR_PIPE_RUN.x, 0.03, 0.22), m["sodium"], spot, Vector3(0.0, FLOOR_TOP + 0.015, -0.13))


## Kabeltrasse am Boden (4,0 x 0,42): Blechrinne, darin ein TÜRKISER Leuchtkanal und zwei dicke Kabel – 4 Meshes, 0,2 m hoch.
static func _cable_tray(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_unjitter(f, spot)
	_box(f, Vector3(CELLAR_TRAY_RUN.x, 0.1, 0.4), m["metal"], spot, Vector3(0.0, 0.05, 0.0))
	_box(f, Vector3(CELLAR_TRAY_RUN.x - 0.1, 0.02, 0.2), m["teal"], spot, Vector3(0.0, 0.11, 0.0))
	for z: float in [-0.14, 0.14]:
		_cyl(f, 0.05, CELLAR_TRAY_RUN.x, m["dark"] if z < 0.0 else m["goods_b"], spot, Vector3(0.0, 0.15, z), true)


## Sicherungsschrank (1,6 x 0,5 an der Wand): zwei Schaltschränke, gelbes Warnschild, Dioden, Rundumleuchte, Kabelrohr zur
## Decke (Oberkante 2,8) und ein Warnstreifen davor auf dem Boden.
static func _fuse_cabinet(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	for x: float in [-0.4, 0.4]:
		_box(f, Vector3(0.75, 1.9, 0.42), m["cabinet"], spot, Vector3(x, 0.95, 0.02))
	_box(f, Vector3(0.3, 0.26, 0.04), m["yellow"], spot, Vector3(-0.4, 1.45, -0.21))
	for i in 3:
		var led := _box(f, LED, m["led_green"] if i != 1 else m["led_amber"], spot, Vector3(0.22 + i * 0.18, 1.6, -0.2))
		led.add_to_group("interior_blink")
	_cyl(f, 0.08, 0.12, m["led_amber"], spot, Vector3(-0.4, 1.96, 0.0))
	_cyl(f, 0.07, 0.9, m["metal"], spot, Vector3(0.4, 2.35, 0.1))
	var n: Vector2 = spot["n"]
	var pos: Vector2 = spot["pos"]
	var front := pos - n * 0.55
	var paint := f.add(MeshFactory.plane(Vector2(0.6, 1.6) if absf(n.x) > 0.5 else Vector2(1.6, 0.6)), m["tread"],
		Vector3(front.x, ZONE_PAINT_Y + 0.004, front.y))
	paint.name = "CellarHazard"


## WARNSTREIFEN-MATERIAL (palette["hazard"]) für Bauteile außerhalb einer Etage – die Tragpfeiler (underground/pillar_kit.gd).
## Dieselben Werte wie in Floor.pick_palette, also derselbe Cache-Schlüssel der MaterialLibrary und DASSELBE Objekt.
static func hazard_material(materials) -> Material:
	return materials.surface(Color(0.62, 0.46, 0.10), 0.8, 0.0, ProceduralTextures.SURFACE_STRIPE, 0.55)


## Warnstreifen-Rahmen um den Aufzug: vier Bänder (0,34 m) mitten im freien Ring LIFT_CLEARANCE um den Schacht.
static func _lift_apron(f: Floor) -> void:
	if not f.lift_zone.has_area():
		return
	var band := 0.34
	var ring := f.lift_zone.grow(-(LIFT_CLEARANCE - band) / 2.0)
	var mat: Material = f.palette["tread"]   # Keller: Riffelblech statt Warnstreifen (2026-10-25)
	var y := ZONE_PAINT_Y + 0.002
	for side: float in [0.0, 1.0]:
		var z := ring.position.y + band / 2.0 if side == 0.0 else ring.end.y - band / 2.0
		var along := f.add(MeshFactory.plane(Vector2(ring.size.x, band)), mat, Vector3(ring.get_center().x, y, z))
		along.name = "LiftHazard"
		var x := ring.position.x + band / 2.0 if side == 0.0 else ring.end.x - band / 2.0
		var across := f.add(MeshFactory.plane(Vector2(band, maxf(ring.size.y - 2.0 * band, 0.1))), mat,
			Vector3(x, y, ring.get_center().y))
		across.name = "LiftHazard"


## ABSCHLUSS eines Kellers (nach der Einrichtung): Pfützen und Ölflecken auf dem freien Boden, Arbeitsleuchten an den Wänden.
static func _cellar_finish(f: Floor) -> void:
	var m := f.palette
	_puddles(f)
	var lamps := 0
	for cell in f.cells_by_area():
		if lamps >= CELLAR_LAMPS_MAX:
			break
		if f.is_corridor(cell) or cell.get_area() < 10.0:
			continue
		var spot := f.at_wall(cell, 0.6, 0.5)
		if spot.is_empty():
			continue
		var teal := lamps % 2 == 1
		_work_lamp(f, spot, m["teal"] if teal else m["sodium"], CELLAR_TEAL if teal else CELLAR_SODIUM)
		lamps += 1


## Arbeitsleuchte auf Stativ: Fuß, Stange, Gehäuse mit Leuchtfläche zum Raum (Oberkante 2,0) und eine Lichtlache davor.
static func _work_lamp(f: Floor, spot: Dictionary, glow: Material, color: Color) -> void:
	var m := f.palette
	_cyl(f, 0.2, 0.05, m["dark"], spot, Vector3(0.0, 0.025, 0.0))
	_cyl(f, 0.03, 1.85, m["metal"], spot, Vector3(0.0, 0.95, 0.05))
	_box(f, Vector3(0.52, 0.22, 0.2), m["dark"], spot, Vector3(0.0, 1.9, 0.0))
	_box(f, Vector3(0.46, 0.18, 0.04), glow, spot, Vector3(0.0, 1.9, -0.11))
	var n: Vector2 = spot["n"]
	var pos: Vector2 = spot["pos"]
	var pool := MeshFactory.light_pool(f.materials.light_pool(color, Config.INTERIOR_DOOR_SPILL_ALPHA * 1.5),
		Vector3(pos.x, 0.0, pos.y), Vector3(-n.x, 0.0, -n.y), FLOOR_TOP + 0.03, 1.4)
	pool.name = "WorkLampPool"
	_keep_pool(pool)
	f.root.add_child(pool)
	f.meshes += 1


## Lichtlache einer KELLERebene aus der Gruppe "light_pools" nehmen: Die Untergrundansicht blendet diese Gruppe in der Grube aus
## (Lachen der Straßenlaternen schwebten dort über dem Nichts) – eine Lache AUF dem Kellerboden muss bleiben. Der Grafik-Schalter
## für alle Lichtlachen erreicht sie damit nicht mehr; sie hängen am Etagenknoten und sind nur zu sehen, solange der Keller offen ist.
static func _keep_pool(pool: Node) -> void:
	if pool.is_in_group("light_pools"):
		pool.remove_from_group("light_pools")


## Pfützen (flach gedrückte Kugel, glänzend schwarz: Sie spiegeln die Leuchtleisten) und Ölflecken – nur auf freiem Boden,
## ohne zu belegen (man läuft hindurch). Lage und Form fest aus der Zelle, KEIN Wurf.
static func _puddles(f: Floor) -> void:
	var m := f.palette
	var placed := 0
	var cells := f.cells_by_area()
	for c in cells.size():
		var cell: Rect2 = cells[c]
		if placed >= CELLAR_PUDDLES_MAX or f.meshes >= f.budget:
			break
		var quota := mini(1 + int(cell.get_area() / 40.0), 3)
		var here := 0
		for k in CELLAR_PUDDLE_TRIES:
			if here >= quota or placed >= CELLAR_PUDDLES_MAX:
				break
			var probe := cell.position + Vector2(k * 1.7, c * 2.3)
			var at := cell.position + cell.size * Vector2(Floor._spot_hash(probe, 41.0), Floor._spot_hash(probe, 57.0))
			var radius := 0.45 + 0.55 * Floor._spot_hash(probe, 63.0)
			var span := Vector2(radius * 2.0 * (1.0 + Floor._spot_hash(probe, 71.0)), radius * 2.0)
			if k % 2 == 1:
				span = Vector2(span.y, span.x)
			var rect := Rect2(at - span / 2.0, span)
			if not f.is_free(cell, rect):
				continue
			var puddle := f.add(MeshFactory.sphere(1.0, 0.02), m["puddle"], Vector3(at.x, FLOOR_TOP + 0.006, at.y))
			puddle.scale = Vector3(span.x / 2.0, 1.0, span.y / 2.0)
			puddle.name = "Puddle"
			placed += 1
			here += 1
			if here == 1:
				var stain := f.add(MeshFactory.plane(Vector2(2.2, 1.4)), m["grime"],
					Vector3(at.x + span.x * 0.6, ZONE_GRIME_Y, at.y - span.y * 0.4))
				stain.name = "OilStain"


# ------------------------------------------------------------------------------
#  Bar
# ------------------------------------------------------------------------------

## Bar. Der TRESEN mit Rückbuffet (Flaschenwand, zwei Neonleisten, Hocker) ist die Handschrift, dann eine
## REIHE SITZNISCHEN an einer Wand, kleine Bühne mit Vorhang und Boxen, DJ-Pult, Billardtisch mit Lampe,
## Spielautomaten-Reihe mit Leuchtfronten, Jukebox, Stehtische, Tanzfläche mit Farblicht, Neonschild.
static func _furnish_bar(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var main: Rect2 = cells[0]
	var sides := f.outer_sides(main)
	var zoned := _zone_cells(f, cells)   # großer Gastraum: Zonenplan (Tresen, Nischen, Bühne ... als Themen)
	var main_zoned := zoned.has(main)
	var counter_len := snappedf(clampf(maxf(main.size.x, main.size.y) - 3.0, 3.0, 8.0), 0.5)
	var counter := f.at_wall(main, counter_len, 2.6, sides) if not main_zoned else Dictionary()
	if counter.is_empty() and not main_zoned:
		counter_len = 3.0
		counter = f.at_wall(main, counter_len, 2.6, sides)
	if not counter.is_empty():
		_bar_counter(f, counter, counter_len, m["fabric"])
		# TABLE DANCE (Pleasure District): kniend auf der Tresenplatte (Oberkante 1,085), seitlich der Zapfsäule (x 0).
		# Seite aus dem Ort, kein Wurf, kein put (Budget und Kollisionshöhe bleiben).
		if f.district == "vergnuegen":
			var side := 1.0 if int(hash(counter["pos"])) % 2 == 0 else -1.0
			_club_dancer(f, counter, Vector3(side * (counter_len / 2.0 - 0.75), 1.085, -0.4), 2.5, HoloDancer.FLOOR)

	for cell in cells:
		if zoned.has(cell):
			continue
		var cell_sides := f.outer_sides(cell)
		var booths := f.wall_run(cell, 2.2, 1.6, cell_sides[f.rng.randi() % cell_sides.size()], 0.3, f.fit(6, 8))
		for booth in booths:
			_booth(f, booth, m["fabric"])
		if booths.is_empty():
			var single := f.at_wall(cell, 2.2, 1.6)
			if not single.is_empty():
				_booth(f, single, m["fabric"])

	var stage := f.at_wall(main, 3.0, 1.8, sides) if not main_zoned else Dictionary()
	if not stage.is_empty():
		_box(f, STAGE_S, m["dark"], stage, Vector3(0.0, 0.2, 0.0))
		_box(f, STAGE_S_RIM, m["neon"], stage, Vector3(0.0, 0.42, -0.72))
		_box(f, CURTAIN, m["fabric"], stage, Vector3(0.0, 1.3, 0.85))
		for x: float in [-1.1, 1.1]:
			_box(f, SPEAKER, m["dark"], stage, Vector3(x, 0.8, -0.4))
		_cyl(f, 0.03, 1.4, m["metal"], stage, Vector3(0.0, 1.1, -0.3))          # Mikrofonständer
		# PLEASURE DISTRICT: Auf der Kleinkunstbühne tanzt eine Tänzerin zwischen linker Box und Mikrofon, vor dem Vorhang
		if f.district == "vergnuegen":
			_club_dancer(f, stage, Vector3(-0.45, 0.4, 0.2), 1.5, HoloDancer.STAND)
	var dj := f.island(main, 1.8, 1.0) if not main_zoned else Dictionary()
	if not dj.is_empty():
		_dj_desk(f, dj)
	if main.get_area() >= 40.0 and not main_zoned:
		var pool := f.island(main, 2.8, 1.8)
		if not pool.is_empty():
			_box(f, POOL, m["wood"], pool, Vector3(0.0, 0.4, 0.0))
			f.put(MeshFactory.plane(Vector2(2.2, 1.1)), m["plant"], pool, Vector3(0.0, 0.81, 0.0))
			_cyl(f, 0.04, 1.9, m["metal"], pool, Vector3(-1.35, 0.95, 0.0))
			_box(f, LAMP_SHADE, m["warm"], pool, Vector3(-1.05, 1.9, 0.0))
	var slot_sides := f.outer_sides(main)
	var slots := f.wall_run(main, 0.7, 0.7, slot_sides[f.rng.randi() % slot_sides.size()], 0.1, 0 if main_zoned else f.fit(2, 6))
	for slot in slots:
		_box(f, SLOT, m["dark"], slot, Vector3(0.0, 0.9, 0.05))
		_box(f, SLOT_SCREEN, m["screen"], slot, Vector3(0.0, 1.25, -0.28))
	var juke := f.at_wall(main, 1.0, 0.7) if not main_zoned else Dictionary()
	if not juke.is_empty():
		_box(f, JUKEBOX, m["dark"], juke, Vector3(0.0, 0.75, 0.05))
		_box(f, JUKEBOX_FACE, m["neon"], juke, Vector3(0.0, 1.1, -0.27))
	for i in 0 if main_zoned else 1 + int(main.get_area() / 25.0):
		var table := f.island(main, 1.4, 1.4)
		if table.is_empty():
			break
		_cyl(f, 0.08, 1.05, m["metal"], table, Vector3(0.0, 0.525, 0.0))
		_cyl(f, 0.38, 0.05, m["glass"], table, Vector3(0.0, 1.07, 0.0))
		for sx: float in [-0.5, 0.5]:
			_cyl(f, 0.16, 0.7, m["fabric"], table, Vector3(sx, 0.35, 0.0))

	var dance_cell: Rect2 = cells[1] if cells.size() > 1 and f.rng.randf() < 0.5 else main
	var dance := f.island(dance_cell, 2.6, 2.6) if not zoned.has(dance_cell) else Dictionary()
	if not dance.is_empty():
		_dance_floor(f, dance, 2, false)
		f.light(m["neon_color"], 2.0, 7.0, dance["pos"], 2.2)
		if f.district == "vergnuegen":
			_club_dancer(f, dance, Vector3(0.0, FLOOR_TOP + 0.02, 0.0), 3.0, HoloDancer.STAND)   # Go-go, kein put
	var sign := f.at_wall(cells[cells.size() - 1], 1.7, 0.2)
	if not sign.is_empty():
		_box(f, SIGN, m["neon"], sign, Vector3(0.0, 0.8, 0.05))
	for cell in cells:
		if not zoned.has(cell):
			_bar_corners(f, cell)
	f.light(Color(1.0, 0.55, 0.35), LIGHT_ENERGY, main.size.length() + LIGHT_RANGE_PAD, main.get_center())


## Pflanzen und Getränkekisten an den Wänden eines Gastraums – je 30 m² eines.
static func _bar_corners(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	for i in 1 + int(cell.get_area() / 30.0):
		if i % 2 == 0:
			_plant(f, cell)
		else:
			var crates := f.at_wall(cell, 0.7, 0.7)
			if crates.is_empty():
				break
			_box(f, CRATE_STACK, m["crate"], crates, Vector3(0.0, 0.2, 0.0))
			_box(f, CARTON, m["goods_b"], crates, Vector3(0.0, 0.525, 0.0))


## Restfüllung eines Bar- oder Club-Themenraums (siehe _room_fill): eine Sitznische an der Wand, Stehtische mit
## Hockern (je 20 m² einer), Pflanzen und Kisten. polster = Polstermaterial (Bar weinrot, Club violett).
static func _bar_fill(f: Floor, cell: Rect2, polster: Material) -> void:
	var m := f.palette
	var booth := f.at_wall(cell, 2.2, 1.6)
	if not booth.is_empty():
		_booth(f, booth, polster)
	for i in mini(1 + int(cell.get_area() / 20.0), 4):
		var table := f.island(cell, 1.4, 1.4)
		if table.is_empty():
			break
		_cyl(f, 0.08, 1.05, m["metal"], table, Vector3(0.0, 0.525, 0.0))
		_cyl(f, 0.38, 0.05, m["glass"], table, Vector3(0.0, 1.07, 0.0))
		for sx: float in [-0.5, 0.5]:
			_cyl(f, 0.16, 0.7, polster, table, Vector3(sx, 0.35, 0.0))
	_bar_corners(f, cell)


# ------------------------------------------------------------------------------
#  Nudelbar (siehe NOODLE BAR oben)
# ------------------------------------------------------------------------------

## Einrichtung des Nudelbar-Erdgeschosses aus dem eigenen Würfel (rng.seed + NOODLE_SEED_SALT). keep = Türvorplätze und Türspuren
## (_lab_door_keep). Rückgabe {"spots": Array (Form siehe EAT_SPOTS_META), "taken": Array[Rect2] (alles Belegte und Freizuhaltende –
## dort stellt der Detailpass nichts hin)}.
## Reihenfolge: Tresen (Türspuren gesperrt, er ist schwer), Hocker, Stehtische. Bleibt so kein einziger Platz (Türen an drei, vier
## Seiten), ein zweiter Anlauf mit nur den Türvorplätzen gesperrt: Wandleiste und Stehtische sind leicht – ein Möbel in der Türspur
## bricht das Netz dort nicht (building_interiors._floor_blockers stanzt nur Schweres aus).
static func _furnish_nudelbar(f: Floor, keep: Array[Rect2], floor_rng: RandomNumberGenerator) -> Dictionary:
	var own := RandomNumberGenerator.new()
	own.seed = floor_rng.seed + NOODLE_SEED_SALT
	f.rng = own
	var m := f.palette
	var cells := f.cells_by_area()
	var main: Rect2 = cells[0]
	_lab_trust(f, main)   # free_area zählt die überlappenden Türflächen doppelt (siehe _lab_trust)
	# Stand- und Sitzpunkte nur, wo die Etagennavigation liegt: Die Räume halten ROOM_INSET Abstand zu jeder Wand, dazu Reserve für
	# den Versatz der Stellplätze (Floor.piece_node, bis 6 cm entlang der Wand)
	var walk := main.grow(-ROOM_INSET - 0.08)
	var spots: Array = []
	for rect in keep:
		f.guard(rect)
	var counter := _noodle_counter(f, main, m)
	if not counter.is_empty():
		spots.append_array(_noodle_stools(f, main, walk, counter, m))
	var tables := 0 if main.get_area() < 9.0 else (1 if main.get_area() < 16.0 else NOODLE_TABLES_MAX)
	for i in tables:
		var stands := _noodle_table(f, main, walk, m, i)
		if stands.is_empty():
			break
		spots.append_array(stands)
	f.unguard()
	if spots.is_empty():
		spots.append_array(_noodle_ledge(f, main, walk, m))
		if spots.is_empty():
			spots.append_array(_noodle_table(f, main, walk, m, NOODLE_TABLES_MAX))
	# LICHT: warmes Raumlicht, dazu die Glut der Kochzeile
	f.light(Color(1.0, 0.62, 0.32), LIGHT_ENERGY, minf(main.size.length() + LIGHT_RANGE_PAD, LIGHT_RANGE_MAX), main.get_center())
	if not counter.is_empty():
		var at: Vector2 = (counter["spot"] as Dictionary)["pos"]
		f.light(Color(1.0, 0.45, 0.18), 1.0, 4.0, at, 1.7)
	var taken: Array[Rect2] = []
	taken.assign(f.blocked)
	taken.append_array(keep)
	return {"spots": spots, "taken": taken}


## Freie Strecken entlang der Wand n für einen Streifen der Tiefe depth an dieser Wand: [Vector2(von, bis)] in der Achse entlang
## der Wand (Raster NOODLE_RUN_STEP, geprüft mit is_free – derselben Prüfung wie der spätere Stellplatz, darum passt er dann).
static func _noodle_runs(f: Floor, cell: Rect2, n: Vector2, depth: float) -> Array[Vector2]:
	var runs: Array[Vector2] = []
	var along := 1 if n.x != 0.0 else 0
	var lo := cell.position[along]
	var hi := cell.end[along]
	var open := false
	var run_from := 0.0
	var a := lo
	while a < hi - 0.001:
		var b := minf(a + NOODLE_RUN_STEP, hi)
		var rect := Geo.footprint(f._wall_center(cell, n, (a + b) / 2.0, depth), b - a, depth, n)
		var free := f.is_free(cell, rect)
		if free and not open:
			open = true
			run_from = a
		elif not free and open:
			open = false
			runs.append(Vector2(run_from, a))
		a = b
	if open:
		runs.append(Vector2(run_from, hi))
	return runs


## Der NUDELTRESEN an der längsten freien Wandstrecke (die der Haustür gegenüber zählt NOODLE-Bonus 0,6 m): Stellplatz samt
## Modell, {"spot", "n", "length"} oder {}.
static func _noodle_counter(f: Floor, cell: Rect2, m: Dictionary) -> Dictionary:
	var best := {}
	var best_score := -INF
	var opposite := -f.door_n
	for n: Vector2 in SIDES_2D:
		for run: Vector2 in _noodle_runs(f, cell, n, NOODLE_HEAVY_DEPTH):
			var span := run.y - run.x
			if span < NOODLE_COUNTER_MIN:
				continue
			var score := minf(span, NOODLE_COUNTER_MAX) + (0.6 if n == opposite else 0.0)
			if score > best_score:
				best_score = score
				best = {"n": n, "run": run}
	if best.is_empty():
		return {}
	var wall: Vector2 = best["n"]
	var free: Vector2 = best["run"]
	var length := floorf(minf(free.y - free.x, NOODLE_COUNTER_MAX) / NOODLE_COUNTER_SNAP) * NOODLE_COUNTER_SNAP
	if length < NOODLE_COUNTER_MIN:
		return {}
	var spot := f._claim(cell, f._wall_center(cell, wall, (free.x + free.y) / 2.0, NOODLE_HEAVY_DEPTH), length,
		NOODLE_HEAVY_DEPTH, wall, true)
	if spot.is_empty():
		return {}
	_noodle_counter_model(f, spot, length, m)
	return {"spot": spot, "n": wall, "length": length}


## Tresen und Kochzeile (Stellplatz lokal: +X entlang der Wand, +Z zur Wand). Meshes: 7 + 3 je Topf + 3 Kleinkram + 3 Karte
## + 2 Lampions – bei 2,5 m Länge 24.
static func _noodle_counter_model(f: Floor, spot: Dictionary, length: float, m: Dictionary) -> void:
	var half := NOODLE_HEAVY_DEPTH / 2.0
	# Kochzeile an der Wand: Herd, darauf Töpfe und (ab zwei Töpfen) ein Wok auf glimmenden Platten, darüber Dampf
	var stove_z := half - NOODLE_STOVE.x / 2.0
	_box(f, Vector3(length, NOODLE_STOVE.y, NOODLE_STOVE.x), m["metal"], spot, Vector3(0.0, NOODLE_STOVE.y / 2.0, stove_z))
	var pots := clampi(int(length / NOODLE_POT_PITCH), 1, 4)
	var pitch := length / float(pots)
	for i in pots:
		var x := -length / 2.0 + pitch * (float(i) + 0.5)
		var wok := pots > 1 and i == pots - 1
		_cyl(f, 0.14, 0.012, m["warm"], spot, Vector3(x, NOODLE_STOVE.y + 0.006, stove_z))
		if wok:
			_cyl(f, 0.2, 0.07, m["dark"], spot, Vector3(x, NOODLE_STOVE.y + 0.045, stove_z))
		else:
			_cyl(f, 0.15, 0.24, m["metal"], spot, Vector3(x, NOODLE_STOVE.y + 0.13, stove_z))
		_noodle_steam(f, spot, Vector3(x, NOODLE_STOVE.y + (0.08 if wok else 0.25), stove_z), 0.4 if wok else 0.5)
	# Tresen: Körper, rotes Frontpaneel, Platte mit Überstand (Platz für die Knie), warmes Licht unter der Kante
	var body_h := NOODLE_TOP_H - NOODLE_TOP.y
	_box(f, Vector3(length, body_h, NOODLE_BODY_DEPTH), m["dark"], spot, Vector3(0.0, body_h / 2.0, -half + NOODLE_BODY_DEPTH / 2.0))
	_box(f, Vector3(length - 0.1, 0.52, 0.02), m["fabric"], spot, Vector3(0.0, 0.5, -half - 0.005))
	var top_z := -half - (NOODLE_TOP.x - NOODLE_BODY_DEPTH) + NOODLE_TOP.x / 2.0
	_box(f, Vector3(length + 0.06, NOODLE_TOP.y, NOODLE_TOP.x), m["wood"], spot, Vector3(0.0, NOODLE_TOP_H - NOODLE_TOP.y / 2.0, top_z))
	_box(f, Vector3(length, 0.03, 0.03), m["warm"], spot, Vector3(0.0, NOODLE_TOP_H - 0.075, -half - 0.15))
	# Kleinkram an den Enden der Platte – die Mitte gehört den Schalen der Gäste
	var end_x := length / 2.0 - 0.14
	_cyl(f, 0.025, 0.13, m["dark"], spot, Vector3(-end_x, NOODLE_TOP_H + 0.065, top_z + 0.1))
	_cyl(f, 0.032, 0.11, m["wood"], spot, Vector3(-end_x + 0.08, NOODLE_TOP_H + 0.055, top_z + 0.12))
	_cyl(f, 0.075, 0.1, m["white"], spot, Vector3(end_x, NOODLE_TOP_H + 0.05, top_z + 0.1))
	# Speisekarte als Hologramm über der Kochzeile, zwei Lampions über der Platte (ghost: heben die Oberkante nicht, siehe oben)
	var menu := minf(length - 0.2, 1.8)
	f.put(MeshFactory.box(Vector3(menu, 0.42, 0.02)), m["screen_text"], spot, Vector3(0.0, 1.62, half - 0.08), false, true)
	for y: float in [1.38, 1.86]:
		f.put(MeshFactory.box(Vector3(menu + 0.08, 0.03, 0.03)), m["neon"], spot, Vector3(0.0, y, half - 0.08), false, true)
	if length >= 1.6:
		var lantern: Material = f.materials.emissive(Color(1.0, 0.3, 0.12), 1.4)
		for side: float in [-1.0, 1.0]:
			f.put(MeshFactory.sphere(0.15, 0.36), lantern, spot, Vector3(side * (length / 2.0 - 0.35), 2.15, top_z), false, true)


## Dampffahne über einem Topf (break_wisp.gdshader über break_props.gd: EIN geteiltes Material für alle Fahnen, Form je Fahne
## aus dem Instanz-Parameter seed – kein Wurf, kein Licht). Hängt am Stück: kippt es, kippt der Dampf mit.
static func _noodle_steam(f: Floor, spot: Dictionary, at: Vector3, height: float) -> void:
	var piece := f.piece_node(spot)
	var origin: Vector2 = spot["pos"]
	var steam := BreakProps.wisp("Steam", Floor._spot_hash(origin + Vector2(at.x, at.z), 3.7) * 40.0)
	steam.position = at
	steam.scale = Vector3(0.36, height, 0.36)
	steam.set_instance_shader_parameter("strength", 1.6)   # dichter als eine Schale: der Topf dampft kräftig
	piece.add_child(steam)
	f.meshes += 1


## HOCKER vor dem Tresen, je einer ein Sitzplatz. Leicht (umrennbar) – Hocker, die in eine Türspur fielen, entfallen (die Spuren
## sind zu diesem Zeitpunkt gesperrt).
static func _noodle_stools(f: Floor, cell: Rect2, walk: Rect2, counter: Dictionary, m: Dictionary) -> Array:
	var out: Array = []
	var spot: Dictionary = counter["spot"]
	var n: Vector2 = counter["n"]
	var length := float(counter["length"])
	var tangent := Vector2(n.y, -n.x)
	var origin: Vector2 = spot["pos"]
	var front := origin - n * (NOODLE_HEAVY_DEPTH / 2.0 + NOODLE_STOOL_OUT)
	var count := clampi(int((length - 0.1) / NOODLE_STOOL_PITCH), 1, NOODLE_STOOLS_MAX)
	for i in count:
		var x := (float(i) - float(count - 1) / 2.0) * NOODLE_STOOL_PITCH
		if not walk.has_point(front + tangent * x):
			continue   # zu nah an der Seitenwand: dort endet das Netz
		var stool := f._claim(cell, front + tangent * x, 0.4, 0.4, n)
		if stool.is_empty():
			continue
		_cyl(f, 0.17, 0.03, m["dark"], stool, Vector3(0.0, 0.015, 0.0))
		_cyl(f, 0.035, NOODLE_STOOL_H - 0.05, m["metal"], stool, Vector3(0.0, (NOODLE_STOOL_H - 0.05) / 2.0, 0.0))
		f.put(MeshFactory.torus(0.12, 0.15, 16, 6), m["metal"], stool, Vector3(0.0, 0.27, 0.0))
		_cyl(f, 0.19, 0.06, m["fabric"], stool, Vector3(0.0, NOODLE_STOOL_H - 0.03, 0.0))
		var node: Node3D = stool["node"]
		var at := Vector2(node.position.x, node.position.z)   # mit dem Versatz des Stellplatzes (Floor.piece_node)
		var rest := at + n * NOODLE_REST_REACH
		out.append({"p": at, "face": n, "seat": true, "seat_h": NOODLE_STOOL_H, "rest": Vector3(rest.x, NOODLE_TOP_H, rest.y),
			"kind": "stool", "key": "s%d" % i})
	return out


## STEHTISCH (leicht) mit zwei Stehplätzen an gegenüberliegenden Seiten – die Achse, auf der beide frei sind (sonst die mit einem
## freien). Die Stehplätze werden als Fläche belegt, damit nichts danach hineingestellt wird. [] = kein Tisch passt mehr.
static func _noodle_table(f: Floor, cell: Rect2, walk: Rect2, m: Dictionary, serial: int) -> Array:
	var out: Array = []
	var table := f.island(cell, NOODLE_TABLE, NOODLE_TABLE)
	if table.is_empty():
		return out
	_cyl(f, 0.22, 0.03, m["dark"], table, Vector3(0.0, 0.015, 0.0))
	_cyl(f, 0.04, NOODLE_TABLE_H - 0.04, m["metal"], table, Vector3(0.0, (NOODLE_TABLE_H - 0.04) / 2.0, 0.0))
	_cyl(f, 0.36, 0.04, m["wood"], table, Vector3(0.0, NOODLE_TABLE_H - 0.02, 0.0))
	_cyl(f, 0.028, 0.08, m["goods_a"], table, Vector3(0.12, NOODLE_TABLE_H + 0.04, -0.1))
	var node: Node3D = table["node"]
	var c := Vector2(node.position.x, node.position.z)
	var axes: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, 1.0)]
	if cell.size.y > cell.size.x:
		axes.reverse()
	var best: Array[Vector2] = []
	for axis in axes:
		var free: Array[Vector2] = []
		for side: float in [-1.0, 1.0]:
			var p := c + axis * side * NOODLE_TABLE_STAND
			if walk.has_point(p) and f.is_free(cell, Rect2(p - Vector2(0.15, 0.15), Vector2(0.3, 0.3))):
				free.append(p)
		if free.size() > best.size():
			best = free
		if best.size() == 2:
			break
	for i in best.size():
		var p: Vector2 = best[i]
		f._claim(cell, p, 0.3, 0.3, Vector2(0.0, 1.0))
		var face := (c - p).normalized()
		var rest := p + face * (NOODLE_TABLE_STAND - 0.18)
		out.append({"p": p, "face": face, "seat": false, "seat_h": 0.0, "rest": Vector3(rest.x, NOODLE_TABLE_H, rest.y),
			"kind": "table", "key": "t%d_%d" % [serial, i]})
	return out


## WANDLEISTE zum Stehen (Notlösung, wenn kein Tresen passt): leicht, auf der längsten freien Strecke, darüber eine kleine
## Holo-Karte. 1 bis 4 Stehplätze.
static func _noodle_ledge(f: Floor, cell: Rect2, walk: Rect2, m: Dictionary) -> Array:
	var out: Array = []
	var depth := NOODLE_LEDGE.x + 0.42   # Leiste + Stehplatz bis zur Körpermitte
	var best := {}
	var best_span := 0.0
	for n: Vector2 in SIDES_2D:
		for run: Vector2 in _noodle_runs(f, cell, n, depth):
			if run.y - run.x > best_span:
				best_span = run.y - run.x
				best = {"n": n, "run": run}
	var length := floorf(minf(best_span, NOODLE_LEDGE_MAX) / NOODLE_COUNTER_SNAP) * NOODLE_COUNTER_SNAP
	if best.is_empty() or length < 0.5:
		return out
	var wall: Vector2 = best["n"]
	var free: Vector2 = best["run"]
	var ledge := f._claim(cell, f._wall_center(cell, wall, (free.x + free.y) / 2.0, NOODLE_LEDGE.x), length, NOODLE_LEDGE.x, wall, true)
	if ledge.is_empty():
		return out
	_box(f, Vector3(length, 0.04, NOODLE_LEDGE.x - 0.02), m["wood"], ledge, Vector3(0.0, NOODLE_LEDGE.y - 0.02, 0.0))
	_box(f, Vector3(length - 0.1, 0.025, 0.025), m["warm"], ledge, Vector3(0.0, NOODLE_LEDGE.y - 0.06, -NOODLE_LEDGE.x / 2.0 + 0.03))
	for side: float in [-1.0, 1.0]:
		_box(f, Vector3(0.04, 0.3, NOODLE_LEDGE.x - 0.06), m["dark"], ledge, Vector3(side * (length / 2.0 - 0.15), NOODLE_LEDGE.y - 0.19, 0.02))
	f.put(MeshFactory.box(Vector3(minf(length - 0.2, 1.2), 0.32, 0.02)), m["screen_text"], ledge, Vector3(0.0, 1.5, NOODLE_LEDGE.x / 2.0 - 0.04),
		false, true)
	# Ab einem Meter steht am einen Ende ein dampfender Brühtopf – auch der Stehimbiss soll nach Nudelküche aussehen
	var free_from := -length / 2.0
	if length >= 1.0:
		_cyl(f, 0.12, 0.2, m["metal"], ledge, Vector3(free_from + 0.2, NOODLE_LEDGE.y + 0.1, 0.0))
		_noodle_steam(f, ledge, Vector3(free_from + 0.2, NOODLE_LEDGE.y + 0.21, 0.0), 0.42)
		free_from += 0.42
	var node: Node3D = ledge["node"]
	var center := Vector2(node.position.x, node.position.z)
	var tangent := Vector2(wall.y, -wall.x)
	var usable := length / 2.0 - free_from
	var count := clampi(int(usable / 0.7), 1, 4)
	for i in count:
		var x := free_from + (float(i) + 0.5) * usable / float(count)
		var p := center - wall * (NOODLE_LEDGE.x / 2.0 + 0.42) + tangent * x
		if not walk.has_point(p):
			# in der Ecke: auf das Netz rücken (die Leiste reicht bis zur Wand, der Gast steht etwas weiter innen)
			p = Vector2(clampf(p.x, walk.position.x + 0.02, walk.end.x - 0.02), clampf(p.y, walk.position.y + 0.02, walk.end.y - 0.02))
			if (p - (center + tangent * x)).length() > NOODLE_LEDGE.x / 2.0 + 0.75:
				continue
		f._claim(cell, p, 0.3, 0.3, wall)   # Stehplatz frei halten (Tische, Detailpass)
		var rest := p + wall * 0.4
		out.append({"p": p, "face": wall, "seat": false, "seat_h": 0.0, "rest": Vector3(rest.x, NOODLE_LEDGE.y, rest.y),
			"kind": "ledge", "key": "l%d" % i})
	return out


# ------------------------------------------------------------------------------
#  Laden
# ------------------------------------------------------------------------------

## Laden. Verkaufstheke mit Kasse zur Straße (Front zur Außentür), GONDELREGALE im Raster (die Mitte muss
## voll sein), WANDREGALE in Reihe, Auslagetische, Kühlvitrinen, Werbepylonen, Einkaufskörbe, Einkaufswagen,
## Automat, Neonschild; im Hinterraum Paletten und Regale Nachschub.
static func _furnish_shop(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var has_front := f.door_cell.has_area()
	var sales: Rect2 = f.door_cell if has_front else cells[0]
	var goods: Array = [m["goods_a"], m["goods_b"], m["goods_c"]]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]   # freistehende Regale parallel
	var sides := f.outer_sides(sales)
	# Große Verkaufsfläche: Theke, Körbe und Wagen in einem Streifen vor der Tür (die "Lobby" des Ladens), der
	# Rest geht an den Zonenplaner. Ohne Außentür (Obergeschoss) die ganze Fläche.
	var front: Rect2 = sales
	var open := Rect2()
	if has_front:
		var parts := f.slice(sales, f.door_n, LOBBY_DEPTH)
		if parts[1].has_area() and _wants_zones(f, parts[1]):
			front = parts[0]
			open = parts[1]
			sides = f.outer_sides(front)
	var sales_zoned := open.has_area()
	var counter := f.island(front, 2.4, 1.6, -f.door_n) if has_front else Dictionary()
	if not has_front:
		# Obergeschoss: Eine frei gewürfelte Theke stünde in einer großen Fläche leicht mitten in einer Gasse des
		# Zonenplans – dort kommt sie an die Wand.
		_guard_lane(f, sales)
		counter = f.at_wall(sales, 2.4, 1.6) if _wants_zones(f, sales) else f.island(sales, 2.4, 1.6)
		f.unguard()
	if not counter.is_empty():
		_box(f, SHOP_COUNTER, m["pale"], counter, Vector3(0.0, 0.5, -0.1))
		_box(f, MONITOR, m["screen"], counter, Vector3(0.6, 1.2, -0.15))
		_box(f, BASKET, m["goods_b"], counter, Vector3(-0.6, 1.11, -0.1))
		_chair(f, counter, Vector3(0.6, 0.0, 0.5), 1.0, m["dark"])
	if sales_zoned:
		var baskets_front := f.at_wall(front, 0.6, 0.6, sides)
		if not baskets_front.is_empty():
			_cyl(f, 0.22, 0.6, m["metal"], baskets_front, Vector3(0.0, 0.3, 0.0))
			_box(f, BASKET, m["goods_a"], baskets_front, Vector3(0.0, 0.71, 0.0))
		var trolleys_front := f.at_wall(front, 0.7, 1.6, sides)
		if not trolleys_front.is_empty():
			for z: float in [-0.45, 0.35]:
				_box(f, TROLLEY, m["metal"], trolleys_front, Vector3(0.0, 0.5, z))
				_box(f, TROLLEY_BAR, m["dark"], trolleys_front, Vector3(0.0, 1.0, z - 0.4))
		_zoned(f, open)
	elif not has_front:
		sales_zoned = _zoned(f, sales)
	else:
		sales_zoned = _themed_room(f, sales)   # kleiner Laden an der Straße: die Theke oben steht schon
	if not sales_zoned:
		_shop_sales(f, sales, sides, goods, facing)
	var sign := f.at_wall(cells[cells.size() - 1], 1.7, 0.2)
	if not sign.is_empty():
		_box(f, SIGN, m["neon"], sign, Vector3(0.0, 0.8, 0.05))
	for cell in cells:
		if cell == sales or _zoned(f, cell):
			continue
		for i in 1 + int(cell.get_area() / 15.0):
			if i % 2 == 0:
				var stock := f.at_wall(cell, 1.3, 1.0)
				if stock.is_empty():
					break
				_pallet(f, stock, true)
			else:
				var shelf := f.at_wall(cell, 2.0, 0.5)
				if not shelf.is_empty():
					_shelf_unit(f, shelf, Vector3.ZERO, goods)
	# heller Boden, weißes Licht: etwas schwächer als anderswo, sonst brennt die Mitte aus
	f.light(Color(0.95, 0.95, 1.0), LIGHT_ENERGY * 0.8, sales.size.length() + LIGHT_RANGE_PAD, sales.get_center())
	if cells.size() > 1:
		f.light(Color(0.95, 0.95, 1.0), LIGHT_ENERGY * 0.6, cells[1].size.length() + LIGHT_RANGE_PAD, cells[1].get_center())


## Klassische Verkaufsfläche eines KLEINEN Ladens (unter ZONED_AREA): Wandregale, Kühlvitrinen, Gondelraster,
## Auslagetische, Pylonen, Körbe, Wagen, Automat und die Restfüllung.
static func _shop_sales(f: Floor, sales: Rect2, sides: Array, goods: Array, facing: Vector2) -> void:
	var m := f.palette
	var racks := f.wall_run(sales, 1.9, 0.6, sides[f.rng.randi() % sides.size()], 0.1, f.fit(3, 12))
	for i in racks.size():
		_wall_rack(f, racks[i], goods, i)
	for i in 1 + int(sales.get_area() / 40.0):
		var fridge := f.at_wall(sales, 1.5, 0.8, sides)
		if fridge.is_empty():
			break
		_shop_fridge(f, fridge)
	var gondolas := f.raster(sales, 2.4, 1.0, facing, Vector2(0.4, 1.2), f.fit(5, 120))
	for i in gondolas.size():
		_gondola(f, gondolas[i], goods, i)
	for i in 1 + int(sales.get_area() / 25.0):
		var table := f.island(sales, 1.4, 1.0, facing)
		if table.is_empty():
			break
		_box(f, DISPLAY, m["wood"], table, Vector3(0.0, 0.4, 0.0))
		_box(f, DISPLAY_GOODS, goods[i % goods.size()], table, Vector3(0.0, 0.95, 0.0))
	for i in 1 + int(sales.get_area() / 80.0):
		var pylon := f.island(sales, 0.8, 0.8)
		if pylon.is_empty():
			break
		_pylon(f, pylon)
	var baskets := f.at_wall(sales, 0.6, 0.6)
	if not baskets.is_empty():
		_cyl(f, 0.22, 0.6, m["metal"], baskets, Vector3(0.0, 0.3, 0.0))
		_box(f, BASKET, m["goods_a"], baskets, Vector3(0.0, 0.71, 0.0))
	if sales.get_area() >= 50.0:
		var trolleys := f.at_wall(sales, 0.7, 1.6, sides)
		if not trolleys.is_empty():
			for z: float in [-0.45, 0.35]:
				_box(f, TROLLEY, m["metal"], trolleys, Vector3(0.0, 0.5, z))
				_box(f, TROLLEY_BAR, m["dark"], trolleys, Vector3(0.0, 1.0, z - 0.4))
	var vending := f.at_wall(sales, 1.0, 0.8, sides)
	if not vending.is_empty():
		_box(f, VENDING, m["dark"], vending, Vector3(0.0, 0.95, 0.05))
		_box(f, VENDING_FACE, m["fridge"], vending, Vector3(0.0, 1.2, -0.32))
	_shop_fill(f, sales)


## Restfüllung einer Verkaufsfläche: Kartonstapel, Körbe, Pflanzen – je 20 m² eines. Auch die Auffüllung der
## Themenräume von Laden und Kaufhaus (siehe _room_fill).
static func _shop_fill(f: Floor, sales: Rect2) -> void:
	var m := f.palette
	var start := f.rng.randi() % 3   # gewürfelter Einstieg, siehe _office_fill
	for i in 1 + int(sales.get_area() / 20.0):
		match (i + start) % 3:
			0:
				var crates := f.at_wall(sales, 0.7, 0.7)
				if not crates.is_empty():
					_box(f, CRATE_STACK, m["crate"], crates, Vector3(0.0, 0.2, 0.0))
					_box(f, CARTON, m["goods_a"], crates, Vector3(0.0, 0.525, 0.0))
			1:
				var stack := f.at_wall(sales, 0.6, 0.6)
				if not stack.is_empty():
					_box(f, BASKET, m["goods_c"], stack, Vector3(0.0, 0.11, 0.0))
					_box(f, BASKET, m["goods_b"], stack, Vector3(0.0, 0.33, 0.0))
			2:
				_plant(f, sales)


# ------------------------------------------------------------------------------
#  Klinik
# ------------------------------------------------------------------------------

## Klinik. Beim Mittelflur ("flur") ist jedes Zimmer eine STATION mit Betten in Reihe an der Außenwand
## (Gestell, Decke, Kissen, Nachttisch mit Monitor, Infusionsständer, Vorhang), die kleinste Zelle der OP
## (OP-Tisch, Leuchte am Stativarm, Narkosegerät, Instrumententisch), im Flur nur Rollstühle, Wandmonitore und
## Röntgenkästen. Ohne Flur: Wartezone mit Bankreihen an der Tür, Schwesternstation als Insel, Betten an den
## Wänden, OP hinten. Dazu Apothekenregale, Medikamentenschränke, Waschbecken, Gerätewagen. Der einzige Ort
## der Stadt OHNE Neon: heller Boden, kaltweißes Licht, kein einziges buntes Leuchtteil (siehe pick_palette).
static func _furnish_klinik(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var wards: Array[Rect2] = []
	var corridor := Rect2()
	for cell in cells:
		if f.is_corridor(cell) and not corridor.has_area():
			corridor = cell
		else:
			wards.append(cell)
	if wards.is_empty():
		wards.assign(cells)
		corridor = Rect2()
	var med_rows: Array = [m["white"], m["mint"], m["white"]]
	var beds_placed := 0

	if wards.size() == 1:
		# Offene Etage: Wartezone vor der Tür, Schwesternstation, Betten an den Wänden, OP hinten
		var hall: Rect2 = wards[0]
		var n := f.entry_side()
		var zones := f.slice(hall, n, LOBBY_DEPTH)
		var rest: Rect2 = hall
		if zones[1].has_area():
			rest = zones[1]
			var waiting: Rect2 = zones[0]
			var wsides := f.outer_sides(waiting)
			var station := f.island(waiting, 2.6, 2.0, -n)
			if not station.is_empty():
				_klinik_station(f, station)
			# Wartehalle: Bankreihen im Raster, alle zur Tür gedreht (Rücken zum Innern)
			for bench in f.raster(waiting, 1.8, 0.8, -n, Vector2(0.3, 1.0), f.fit(2, 60)):
				_bench(f, bench, Vector3.ZERO, m["mint"])
			var counter := f.at_wall(waiting, 2.0, 0.5, wsides)
			if not counter.is_empty():
				_shelf_unit(f, counter, Vector3.ZERO, med_rows)
			_plant(f, waiting)
			_plant(f, waiting)
		# Große Halle hinter der Wartezone: Zonenplan statt Feldlazarett-Raster. rest_zoned überspringt unten
		# alles Klassische (back bleibt dann ungeteilt, die Schleifen laufen leer).
		var rest_zoned := _zoned(f, rest)
		var back: Array[Rect2] = [rest, Rect2()]
		if not rest_zoned:
			back = f.slice(rest, -n, BACK_DEPTH)
		var ward: Rect2 = rest
		if back[1].has_area():
			_klinik_or(f, back[0])
			# Behandlungsplätze in Reihe neben dem OP: Liege, Leuchtfeld am Stativ, Gerätewagen (6 Meshes je 1,4 x 2,6)
			for bay in f.raster(back[0], 1.4, 2.6, -n, Vector2(0.8, 1.0), f.fit(6, 40)):
				_box(f, COUCH, m["white"], bay, Vector3(0.0, 0.4, 0.2))
				_cyl(f, 0.12, 0.7, m["mint"], bay, Vector3(0.0, 0.86, 0.9), true)
				_cyl(f, 0.04, 2.3, m["metal"], bay, Vector3(0.55, 1.15, 0.2))
				_box(f, COUCH_LIGHT, m["cold"], bay, Vector3(0.2, 2.3, 0.2))
				_box(f, CART, m["metal"], bay, Vector3(0.0, 0.45, -1.0))
				_box(f, CART_SCREEN, m["screen"], bay, Vector3(0.0, 1.15, -1.0))
			ward = back[1]
		if not rest_zoned:
			beds_placed += _klinik_ward(f, ward, m, beds_placed)
			if not back[1].has_area():
				_klinik_or(f, ward)     # kleine Praxis (Ripperdoc): Behandlungsplatz statt eigenem OP
			var mid := f.island(ward, 2.6, 2.0)
			if not mid.is_empty():
				_klinik_station(f, mid)
			_klinik_fill(f, ward, med_rows)
	else:
		# Mittelflur oder T: jedes Zimmer eine Station, das kleinste der OP, das größte bekommt die Schwesternstation
		var op: Rect2 = wards[wards.size() - 1]
		for i in wards.size():
			var ward: Rect2 = wards[i]
			if _zoned(f, ward):
				continue
			if ward == op and wards.size() > 2:
				_klinik_or(f, ward)
				continue
			beds_placed += _klinik_ward(f, ward, m, beds_placed)
			if i == 0:
				var station := f.island(ward, 2.6, 2.0)
				if not station.is_empty():
					_klinik_station(f, station)
			_klinik_fill(f, ward, med_rows)
	if corridor.has_area():
		for i in 1 + int(corridor.get_area() / 20.0):
			match i % 3:
				0:
					var chair := f.at_wall(corridor, 0.8, 0.45)
					if not chair.is_empty():
						_box(f, WHEELCHAIR_SEAT, m["dark"], chair, Vector3(0.0, 0.5, 0.0))
						_box(f, WHEELCHAIR_BACK, m["dark"], chair, Vector3(0.0, 1.0, 0.18))
				1:
					var xray := f.at_wall(corridor, 1.2, 0.2)
					if not xray.is_empty():
						_box(f, XRAY, m["cold"], xray, Vector3(0.0, 1.5, 0.05))
				2:
					var screen := f.at_wall(corridor, 0.8, 0.2)
					if not screen.is_empty():
						_box(f, MONITOR, m["screen"], screen, Vector3(0.0, 1.5, 0.05))
	f.room_lights(Color(0.85, 0.93, 1.0), cells)


## Station: Betten in Reihe an einer Außenwand (Kopfende zur Wand), jedes zweite mit Infusion, zwischen zwei
## Betten ein Vorhang an der Schiene – der Strich, an dem man ein Krankenzimmer von oben erkennt. Liefert die
## Zahl der Betten.
static func _klinik_ward(f: Floor, cell: Rect2, m: Dictionary, offset: int) -> int:
	var sides := f.outer_sides(cell)
	var wanted := clampi(1 + int(cell.get_area() / 14.0), 1, 16)
	var n: Vector2 = sides[f.rng.randi() % sides.size()]
	var beds := f.wall_run(cell, 1.9, 2.4, n, 0.3, f.fit(7, wanted))
	# Tiefe Zimmer: zweite Bettreihe an der gegenüberliegenden Wand (Gang von mindestens 1,6 m bleibt)
	var across := cell.size.x if n.x != 0.0 else cell.size.y
	if across >= 2.0 * 2.4 + 1.6 and beds.size() < wanted:
		beds.append_array(f.wall_run(cell, 1.9, 2.4, -n, 0.3, f.fit(7, wanted - beds.size())))
	if beds.is_empty():
		var single := f.at_wall(cell, 1.9, 2.4, sides)
		if not single.is_empty():
			beds.append(single)
	if cell.get_area() >= 80.0:
		# Saal: dazu Betten in Reihen durch die Mitte, alle gleich ausgerichtet – Feldlazarett
		beds.append_array(f.raster(cell, 1.9, 2.4, n, Vector2(0.4, 1.4), f.fit(11, 120)))
	for i in beds.size():
		_ward_bed(f, beds[i], (i + offset) % 2 == 0)
		if i % 2 == 1:
			_box(f, CURTAIN_WARD, m["mint"], beds[i], Vector3(-0.92, 1.0, 0.0))
			_box(f, CURTAIN_RAIL, m["metal"], beds[i], Vector3(-0.92, 1.95, 0.0))
	return beds.size()


## Schwesternstation (Insel 2,6 x 2,0): L-Tresen mit Glaskante, zwei Monitore, Stuhl, Akten – 8 Meshes.
static func _klinik_station(f: Floor, spot: Dictionary) -> void:
	var m := f.palette
	_box(f, STATION, m["pale"], spot, Vector3(0.0, 0.525, -0.5))
	_box(f, STATION_TOP, m["glass"], spot, Vector3(0.0, 1.07, -0.5))
	_box(f, STATION_RETURN, m["pale"], spot, Vector3(-0.8, 0.525, 0.3))
	for x: float in [-0.6, 0.4]:
		_box(f, MONITOR, m["screen"], spot, Vector3(x, 1.28, -0.45))
	_chair(f, spot, Vector3(0.4, 0.0, 0.2), 1.0, m["dark"])
	_box(f, PAPER, m["white"], spot, Vector3(-0.8, 1.08, 0.3))
	_box(f, CARTON, m["mint"], spot, Vector3(-0.8, 1.175, 0.6))


## OP: Tisch, OP-Leuchte am Stativarm (Standfuß, Arm, Leuchtscheibe über dem Tisch), Narkosegerät mit
## Monitor und Diode, Instrumententisch mit Tablett, Waschbecken, Glasschrank, Biohazard-Tonne.
static func _klinik_or(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var table := f.island(cell, 2.6, 3.0)
	if not table.is_empty():
		_box(f, OR_TABLE, m["white"], table, Vector3(0.0, 0.425, 0.0))
		_cyl(f, 0.12, 0.7, m["mint"], table, Vector3(0.0, 0.91, 0.7), true)              # Kopfrolle
		_cyl(f, 0.05, 2.2, m["metal"], table, Vector3(1.1, 1.1, -0.6))                   # Stativ
		_box(f, OR_ARM, m["metal"], table, Vector3(0.5, 2.2, -0.6))
		_cyl(f, 0.35, 0.1, m["cold"], table, Vector3(-0.05, 2.12, -0.6))                 # Leuchte
		_box(f, ANESTHESIA, m["metal"], table, Vector3(-0.9, 0.65, 0.8))
		_box(f, CART_SCREEN, m["screen"], table, Vector3(-0.9, 1.45, 0.8))
		var led := _box(f, LED, m["led_green"], table, Vector3(-0.7, 1.0, 0.5))
		led.add_to_group("interior_blink")   # der Aufrufer kann diese über den LightAnimator blinken lassen
		_box(f, TRAY_TABLE, m["metal"], table, Vector3(0.85, 0.45, 0.9))
		_box(f, TRAY, m["white"], table, Vector3(0.85, 0.92, 0.9))
	else:
		# Kleine Praxis: Behandlungsliege; in einer 4,5-m-Kammer mit Türvorplatz passt nur noch die schmale Lage
		var couch := f.at_wall(cell, 1.4, 2.2, sides)
		if couch.is_empty():
			couch = f.at_wall(cell, 1.0, 2.0, sides)
		if not couch.is_empty():
			_box(f, COUCH, m["white"], couch, Vector3(0.0, 0.4, 0.0))
			_cyl(f, 0.12, 0.7, m["mint"], couch, Vector3(0.0, 0.86, 0.7), true)
			# Leuchtfeld über der Liege am Stativ: große Fläche, deshalb "cold" (1,4) und keine Neonleiste (3,0)
			_cyl(f, 0.04, 2.3, m["metal"], couch, Vector3(0.45, 1.15, 0.0))
			_box(f, COUCH_LIGHT, m["cold"], couch, Vector3(0.1, 2.3, 0.0))
	var sink := f.at_wall(cell, 0.9, 0.6, sides)
	if not sink.is_empty():
		_box(f, BASIN_BASE, m["pale"], sink, Vector3(0.0, 0.425, 0.05))
		_box(f, BASIN, m["white"], sink, Vector3(0.0, 0.91, 0.0))
	var cabinet := f.at_wall(cell, 0.9, 0.6, sides)
	if not cabinet.is_empty():
		_box(f, MED_CABINET, m["pale"], cabinet, Vector3(0.0, 1.0, 0.05))
		_box(f, MED_DOOR, m["glass"], cabinet, Vector3(0.0, 1.1, -0.22))
	var bin := f.at_wall(cell, 0.7, 0.7, sides)
	if not bin.is_empty():
		_cyl(f, 0.25, 0.7, m["goods_c"], bin, Vector3(0.0, 0.35, 0.0))
		_cyl(f, 0.27, 0.06, m["dark"], bin, Vector3(0.0, 0.73, 0.0))


## Restfüllung eines Krankenzimmers: Apothekenregal, Gerätewagen mit Diode, Waschbecken, Infusionsständer,
## Rollstuhl – je 15 m² eines.
static func _klinik_fill(f: Floor, cell: Rect2, med_rows: Array) -> void:
	var m := f.palette
	var count := mini(1 + int(cell.get_area() / 15.0), 30)
	var start := f.rng.randi() % 5   # gewürfelter Einstieg, siehe _office_fill
	for i in count:
		match (i + start) % 5:
			0:
				var shelf := f.at_wall(cell, 2.0, 0.5)
				if not shelf.is_empty():
					_shelf_unit(f, shelf, Vector3.ZERO, med_rows)
			1:
				var cart := f.island(cell, 0.7, 0.6)
				if not cart.is_empty():
					_box(f, CART, m["metal"], cart, Vector3(0.0, 0.45, 0.0))
					_box(f, CART_SCREEN, m["screen"], cart, Vector3(0.0, 1.15, 0.0))
					var led := _box(f, LED, m["led_green"], cart, Vector3(0.2, 0.75, -0.26))
					led.add_to_group("interior_blink")
			2:
				var sink := f.at_wall(cell, 0.9, 0.6)
				if not sink.is_empty():
					_box(f, BASIN_BASE, m["pale"], sink, Vector3(0.0, 0.425, 0.05))
					_box(f, BASIN, m["white"], sink, Vector3(0.0, 0.91, 0.0))
			3:
				var stand := f.island(cell, 0.5, 0.5)
				if not stand.is_empty():
					_cyl(f, 0.03, 1.7, m["metal"], stand, Vector3(0.0, 0.85, 0.0))
					_cyl(f, 0.1, 0.3, m["cold"], stand, Vector3(0.0, 1.6, 0.0))
			4:
				var chair := f.at_wall(cell, 0.8, 0.7)
				if not chair.is_empty():
					_box(f, WHEELCHAIR_SEAT, m["dark"], chair, Vector3(0.0, 0.5, 0.0))
					_box(f, WHEELCHAIR_BACK, m["dark"], chair, Vector3(0.0, 1.0, 0.18))
					for x: float in [-0.28, 0.28]:
						_cyl(f, 0.3, 0.04, m["metal"], chair, Vector3(x, 0.3, 0.05), true)


# ------------------------------------------------------------------------------
#  Cyber Lab (siehe CYBER LAB bei den Konstanten)
# ------------------------------------------------------------------------------

## Wandstücke des Labors: Breite entlang der Wand, Tiefe in den Raum. Die Reihenfolge je Nutzung mischt die Sorten.
const LAB_WALL_SIZES := {
	"cabinet": Vector2(0.9, 0.55),   # Medikamenten- bzw. Probenschrank mit Leuchttür
	"console": Vector2(1.6, 0.6),    # Wandkonsole mit Kurvenschirm
	"parts": Vector2(2.0, 0.5),      # Tafel mit Kunstgliedern unter einer Lichtleiste
	"tank": Vector2(1.1, 1.1),       # Nähr- bzw. Kryotank
	"rack": Vector2(0.8, 0.9),       # Datenschrank mit Leuchtschlitzen
}
## Seit den PRÄPARATTANKS (siehe LAB_TANKS_*) ohne "tank": Die Tanks stellt _lab_tank_rows in eigenen Reihen auf.
const LAB_WALL_ORDER_CLINIC := ["cabinet", "parts", "console", "parts", "cabinet", "console"]
const LAB_WALL_ORDER_LAB := ["cabinet", "rack", "parts", "console", "cabinet", "rack"]
const LAB_ISLAND_ORDER_CLINIC := ["pod", "pod", "diag"]
const LAB_ISLAND_ORDER_LAB := ["diag", "bench", "pod", "bench"]


## Einrichtung einer CYBER-LAB-Etage (siehe Kopf der Konstanten). rooms = die begehbaren Rechtecke, wie build() sie meldet;
## entrances = [{"p": Vector2, "n": Vector2}] – Türen (n = Außennormale), Aufzugsmitte und Türlücken der Trennwände (n = 0).
## Würfelt NUR aus einem eigenen Würfel (Seed der Etage + LAB_SEED_SALT). Liefert die Mitten der OP-Felder (lokal).
## Reihenfolge = Vorrang: OP-Felder und Gehwege sperren, Behandlungsplätze, Empfang, Hologramm, Wände, Inseln, Licht.
static func _furnish_cyberlab(f: Floor, rooms: Array[Rect2], entrances: Array[Dictionary],
		floor_rng: RandomNumberGenerator, door_keep: Array[Rect2] = []) -> PackedVector2Array:
	var own := RandomNumberGenerator.new()
	own.seed = floor_rng.seed + LAB_SEED_SALT
	f.rng = own
	# 0. TÜREN frei (_lab_door_keep): vor allem anderen – kein Stück des Labors stellt eine echte Tür zu (is_free nimmt
	#    blocked neu auf, sobald die Liste wächst)
	f.blocked.append_array(door_keep)
	var m := f.palette
	var clinic := f.use_key == "klinik"
	# 1. OP-FELDER (die freie Mitte jeder Halle, Behandlungsplatz für Röhre und OP-Team) samt Gehwegen dorthin sperren und markieren
	var bays := PackedVector2Array()
	for bay: Dictionary in _lab_bays(rooms):
		var at: Vector2 = bay["at"]
		var box: Rect2 = bay["box"]
		bays.append(at)
		f.blocked.append_array(_lab_bay_rects(at))
		for gate: Dictionary in entrances:
			var p: Vector2 = gate["p"]
			if box.grow(1.5).has_point(p):
				f.blocked.append_array(_lab_lane(p, at, gate["n"]))
		_lab_bay_mark(f, at, clinic)
	f.seal_blocked()
	# 2. Wie viel: Stückzahl aus der Fläche, Flure bleiben leer
	var cells := f.cells_by_area()
	var usable: Array[Rect2] = []
	var area := 0.0
	for cell in cells:
		area += cell.get_area()
		_lab_trust(f, cell)
		if not f.is_corridor(cell) and minf(cell.size.x, cell.size.y) >= MIN_ROOM_SPAN:
			usable.append(cell)
	if usable.is_empty():
		usable.assign(cells)
	var total := maxi(LAB_PIECES_MIN, roundi(area * LAB_PIECE_DENSITY))
	var placed := 0
	# 2b. FERTIGUNGSSTRASSE (siehe LAB_LINE_*): zuerst an die passende Wand – alles Weitere nimmt, was bleibt. Ihr Streifen (der erste
	#     Eintrag, den _lab_line in blocked legt) sperrt zugleich den Luftraum für die Querschlitze der Hängebahn (_lab_tank_rows):
	#     Presse und Roboter sind höher als die hoch fahrende Kapsel.
	var line_from := f.blocked.size()
	var line_stations := _lab_line(f, usable, clinic)
	placed += line_stations
	var line_keep: Array[Rect2] = []
	if line_stations > 0 and f.blocked.size() > line_from:
		line_keep.append(f.blocked[line_from])
	# 3. BEHANDLUNGSPLÄTZE: 2 bis 4 je Etage, reihum auf die Räume (größte zuerst), an die Wand
	var wanted := 2
	for limit: float in LAB_STATION_AREAS:
		if area >= limit:
			wanted += 1
	var anchor := Vector2.INF
	var stations := 0
	var turn := 0
	var misses := 0
	while stations < wanted and misses < usable.size():
		var cell: Rect2 = usable[turn % usable.size()]
		turn += 1
		var spot := f.at_wall(cell, LAB_STATION_SPOT.x, LAB_STATION_SPOT.y)
		if spot.is_empty():
			misses += 1
			continue
		misses = 0
		placed += _lab_station(f, spot, clinic)
		stations += 1
		if not anchor.is_finite():
			anchor = spot["pos"]
	# 4. EMPFANG an der Haustür (nur Erdgeschoss): Tresen und Wartebank
	if f.door_cell.has_area() and f.door_cell.get_area() >= 60.0:
		var lobby: Rect2 = f.slice(f.door_cell, f.door_n, LOBBY_DEPTH)[0]
		_lab_trust(f, lobby)
		var desk := f.island(lobby, 2.6, 2.0, -f.door_n)
		if not desk.is_empty():
			_klinik_station(f, desk)
			_lab_code_screens(f, desk, true)   # die Kraft sitzt auf +Z des Tresens: Bild zu ihr gedreht
			placed += 1
		for bench in f.raster(lobby, 1.8, 0.8, -f.door_n, Vector2(0.6, 1.2), 1 if area < 900.0 else 2):
			_bench(f, bench, Vector3.ZERO, m["mint"] if clinic else m["dark"])
			placed += 1
	# 5. HOLOGRAMM (Körperscan am Wandprojektor oder Säule) – eins, in großen Etagen zwei
	for i in 1 if area < 900.0 else 2:
		if InteriorZones.holo_small(f, usable[i % usable.size()]):
			placed += 1
	# 6. PRÄPARATTANKS in Reihen an den Wänden (siehe LAB_TANKS_*), dann die übrigen WÄNDE, dann INSELN in großen Hallen – der
	#    Rest der Stückzahl. Die Tanks gehen vom Wandanteil ab: Sie ersetzen Wandstücke, die Etage wird nicht voller.
	var rest := maxi(total - placed, 0)
	var island_area := 0.0
	for cell in usable:
		if cell.get_area() >= LAB_ISLAND_HALL:
			island_area += cell.get_area()
	var wall_wanted := rest if island_area <= 0.0 else roundi(rest * LAB_WALL_SHARE)
	var tanks := _lab_tank_rows(f, usable, area, clinic, bays, door_keep, line_keep)
	wall_wanted = maxi(wall_wanted - tanks, 0)
	rest = maxi(rest - tanks, 0)
	rest -= _lab_walls(f, usable, wall_wanted, clinic)
	if island_area > 0.0 and rest > 0:
		_lab_islands(f, usable, rest, island_area, clinic)
	# 7. LICHT wie in Klinik und Labor: kaltes Raumlicht, im Labor dazu ein Neonlicht am ersten Behandlungsplatz
	if clinic:
		f.room_lights(Color(0.85, 0.93, 1.0), cells)
	else:
		var main: Rect2 = cells[0]
		f.light(Color(0.7, 0.95, 1.0), LIGHT_ENERGY, minf(main.size.length() + LIGHT_RANGE_PAD, LIGHT_RANGE_MAX), main.get_center())
		if anchor.is_finite():
			f.light(m["neon_color"], 1.6, 7.0, anchor)
	return bays


## FERTIGUNGSSTRASSE (siehe LAB_LINE_*): Wand suchen, Streifen und Gehweg sperren, je Station zwei Möbelstücke anlegen (genau auf ihrer
## Stellfläche, ohne Möbel-Jitter – das Band muss fluchten) und cyborg_line.gd bauen lassen. Liefert die Zahl der Stationen (0: kein
## Platz). Die Stücke stehen in f.pieces wie jedes Möbel: building_interiors meldet sie bei props.gd an (schwer, zerschießbar).
## Wandseitige Stücke an einer Wand, die die Kamera von vorn sieht, tragen "wall" – dahinter wächst die Wandblende (_back_panels) bis
## zur Oberkante des Roboters; an einer nahen Wand stünde sie zwischen Kamera und Straße.
static func _lab_line(f: Floor, cells: Array[Rect2], clinic: bool) -> int:
	var found := _lab_line_spot(f, cells)
	if found.is_empty():
		return 0
	var n: Vector2 = found["n"]
	var stations := int(found["stations"])
	var front := bool(found["front"])
	var center: Vector2 = found["center"]
	var length := CyborgLine.length_for(stations)
	f.blocked.append(Geo.footprint(center, length, CyborgLine.DEPTH, n))
	f.blocked.append(Geo.footprint(center - n * (CyborgLine.DEPTH + LAB_LINE_AISLE) / 2.0, length, LAB_LINE_AISLE, n))
	f.seal_blocked()
	var axis := center + n * (CyborgLine.DEPTH / 2.0 - CyborgLine.WALL_DEPTH)
	var along := Vector2(n.y, -n.x)   # +X der Linie (Drehung atan2(n.x, n.y) wie piece_node)
	var yaw := atan2(n.x, n.y)
	var nodes: Array = []
	var spots: Array[Dictionary] = []
	for spec: Dictionary in CyborgLine.piece_specs(stations):
		var pos: Vector2 = axis + along * float(spec["x"]) + n * float(spec["z"])
		var spot := {"pos": pos, "n": n, "rect": Geo.footprint(pos, float(spec["w"]), float(spec["d"]), n),
			"wall": front and bool(spec["wall"])}
		var piece := f.piece_node(spot)
		piece.position = Vector3(pos.x, 0.0, pos.y)
		piece.rotation = Vector3(0.0, yaw, 0.0)
		piece.name = "LinePiece"
		nodes.append(piece)
		spots.append(spot)
	var tint: Color = LAB_TANK_CLINIC_TINT if clinic else f.palette["neon_color"]
	var line := CyborgLine.new()
	var made: Dictionary = line.setup(f.root, axis, n, stations, nodes, tint)
	f.meshes += int(made["meshes"])
	var tops: PackedFloat32Array = made["tops"]
	for i in spots.size():
		spots[i]["top"] = tops[i] if i < tops.size() else 0.5
	return stations


## Wand für die Straße: erst 6, dann 5 Stationen an einer Wand, die die Kamera von vorn sieht (Normale -X/-Z, wie die Tankreihen),
## dann dieselben an den übrigen Wänden, zuletzt 4. Je Wand von der Mitte nach außen (LAB_TANK_STEP) die erste Lage, an der der
## ganze Streifen frei ist (OP-Feld, Gehwege, Türen, Aufzug liegen in f.blocked). Die Halle muss vor dem Streifen noch Gehweg und
## Raum haben. {"n", "stations", "front", "center" (Mitte des Streifens)} oder leer.
static func _lab_line_spot(f: Floor, cells: Array[Rect2]) -> Dictionary:
	var order: Array = [[CyborgLine.STATIONS_MAX, true], [CyborgLine.STATIONS_MAX - 1, true], [CyborgLine.STATIONS_MAX, false],
		[CyborgLine.STATIONS_MAX - 1, false], [CyborgLine.STATIONS_MIN, true], [CyborgLine.STATIONS_MIN, false]]
	for want: Array in order:
		var stations: int = want[0]
		var front: bool = want[1]
		var length := CyborgLine.length_for(stations)
		for cell in cells:
			for n: Vector2 in SIDES_2D:
				if (n.x < 0.0 or n.y < 0.0) != front:
					continue
				var along := 1 if n.x != 0.0 else 0
				if cell.size[1 - along] < CyborgLine.DEPTH + LAB_LINE_AISLE + LAB_LINE_HALL:
					continue
				var lo: float = cell.position[along] + length / 2.0 + LAB_LINE_END
				var hi: float = cell.end[along] - length / 2.0 - LAB_LINE_END
				if hi < lo:
					continue
				var mid := (lo + hi) / 2.0
				var steps := int((hi - lo) / 2.0 / LAB_TANK_STEP)
				for k in 2 * steps + 1:
					var a := mid + floorf(float(k + 1) * 0.5) * LAB_TANK_STEP * (1.0 if k % 2 == 1 else -1.0)
					var center := f._wall_center(cell, n, a, CyborgLine.DEPTH)
					if f.is_free(cell, Geo.footprint(center, length, CyborgLine.DEPTH, n)):
						return {"n": n, "stations": stations, "front": front, "center": center}
	return {}


## Türpunkt auf der Innenfläche der Außenwand – mit der Tangente der Hülle (normal.cross(UP) in x/z = Vector2(-n.y, n.x)),
## derselbe Punkt wie door_point in build() (seit der Integration 2026-10-13 nicht mehr gespiegelt).
static func _lab_door_point(inner: Rect2, n: Vector2, offset: float) -> Vector2:
	return n * Geo.half_extent(inner, n) + Vector2(-n.y, n.x) * offset


## Was vor den echten Türen des Labors frei bleibt (Nutzer 2026-10-13: leere Docks standen 0,6 m in der Spur der Hintertür bzw.
## an der Spur der Seitentür): der Vorplatz (DOOR_WIDTH + 0,4 breit, DOOR_APPROACH tief) und die Türspur der Etagennavigation
## (building_interiors._door_lanes: bis LAB_DOOR_LANE_DEPTH ab der Fassade; dort wird KEIN Möbel aus dem Netz ausgestanzt – ein
## Dock darin ließe die Figuren durch den Tank laufen). Die Spur wächst um LAB_DOOR_LANE_PAD: is_free hält 0,1 Abstand, zusammen
## mehr als FURNITURE_NAV_MARGIN 0,25, um den building_interiors ein Möbel für den Vergleich mit der Spur wachsen lässt.
static func _lab_door_keep(size: Vector3, inner: Rect2, doors: Array) -> Array[Rect2]:
	var keep: Array[Rect2] = []
	for door: Dictionary in doors:
		var n: Vector2 = door["n"]
		var offset := float(door["offset"])
		var p := _lab_door_point(inner, n, offset)
		keep.append(Geo.footprint(p - n * DOOR_APPROACH / 2.0, Config.DOOR_WIDTH + 0.4, DOOR_APPROACH, n))
		var normal := Vector3(n.x, 0.0, n.y)
		var a := MeshFactory.side_half_length(size, normal) - Config.WALL_THICKNESS - LAB_DOOR_NAV_INSET
		if a <= LAB_DOOR_CORRIDOR:
			continue
		var face := MeshFactory.facade_half_extent(size, normal)
		var t := clampf(offset, -a + LAB_DOOR_CORRIDOR, a - LAB_DOOR_CORRIDOR)
		var center := Vector2(-n.y, n.x) * t + n * (face - LAB_DOOR_LANE_DEPTH / 2.0)
		var half := Vector2(LAB_DOOR_LANE_DEPTH / 2.0, LAB_DOOR_CORRIDOR) if n.x != 0.0 \
			else Vector2(LAB_DOOR_CORRIDOR, LAB_DOOR_LANE_DEPTH / 2.0)
		keep.append(Rect2(center - half, half * 2.0).grow(LAB_DOOR_LANE_PAD))
	return keep


## Schätzung der freien Fläche (Floor.free_area) für diese Fläche abschalten: Sie zählt sich überlappende Sperrflächen
## mehrfach, und OP-Feld (zwei gekreuzte Rechtecke) und Gehwege überlappen sich immer – gemessen blieben in einer 300-m²-Halle
## so 8,5 m² „frei“, at_wall und island brachen nach dem ersten Behandlungsplatz ab. Die Laboreinrichtung ruft sie nur ein
## paar Dutzend Mal; die Suche selbst (is_free) ist exakt.
static func _lab_trust(f: Floor, rect: Rect2) -> void:
	f._used[rect] = 0.0


## OP-FELDER: je Halle die Stelle, an die surgery_tube._plan_station die Röhre fahren ließ (bis KEINE FAHRT) – Raumstücke, die sich auf
## LAB_HALL_JOIN nähern, sind eine Halle (die Stücke rund um den Aufzug), von der Mitte ihres Umrisses aus Ring für Ring der
## erste Punkt, an dem der Gehäuserand ganz in der Halle liegt. Möbel gibt es zu diesem Zeitpunkt noch keine, und das Feld
## bleibt danach frei – die Röhre findet also dieselbe Stelle. [{"at": Vector2, "box": Rect2}], Hallen ohne Platz fehlen.
static func _lab_bays(rooms: Array[Rect2]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var used := {}
	for i in rooms.size():
		if used.has(i):
			continue
		used[i] = true
		var hall: Array[Rect2] = [rooms[i]]
		var grew := true
		while grew:
			grew = false
			for j in rooms.size():
				if used.has(j):
					continue
				for r in hall:
					if r.grow(LAB_HALL_JOIN).intersects(rooms[j]):
						used[j] = true
						hall.append(rooms[j])
						grew = true
						break
		var box := hall[0]
		for r in hall:
			box = box.merge(r)
		var at := _lab_station_point(hall, box)
		if at.is_finite():
			out.append({"at": at, "box": box})
	return out


## Erster Ringpunkt um die Mitte des Umrisses, an dem der Gehäuserand in die Halle passt (surgery_tube: _ring, _station_free).
static func _lab_station_point(hall: Array[Rect2], box: Rect2) -> Vector2:
	var inner := box.grow(0.01 - maxf(LAB_TUBE_RIM, LAB_BAY_MIN_HALF))
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return Vector2.INF
	var center := box.get_center()
	var rings := ceili(maxf(box.size.x, box.size.y) * 0.5 / LAB_BAY_STEP)
	for k in rings + 1:
		for point in _lab_ring(center, k):
			if inner.has_point(point) and _lab_fits(hall, point):
				return point
	return Vector2.INF


## Rasterpunkte im Abstand k um center, in derselben Reihenfolge wie surgery_tube._ring (Seitenmitten zuerst, Ecken zuletzt).
static func _lab_ring(center: Vector2, k: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if k == 0:
		out.append(center)
		return out
	var kf := float(k)
	for o in k + 1:
		var signs: Array[float] = [1.0]
		if o > 0:
			signs.append(-1.0)
		for sgn: float in signs:
			var s := sgn * float(o)
			out.append(center + Vector2(s, -kf) * LAB_BAY_STEP)
			out.append(center + Vector2(s, kf) * LAB_BAY_STEP)
			if o < k:
				out.append(center + Vector2(-kf, s) * LAB_BAY_STEP)
				out.append(center + Vector2(kf, s) * LAB_BAY_STEP)
	return out


## Liegen der Punkt und ringsum LAB_BAY_MIN_HALF (mindestens der Gehäuserand LAB_TUBE_RIM) in der Halle?
static func _lab_fits(hall: Array[Rect2], point: Vector2) -> bool:
	if not _lab_in_hall(hall, point, 0.0):
		return false
	for k in LAB_BAY_RIM_PROBES:
		var a := TAU * float(k) / float(LAB_BAY_RIM_PROBES)
		if not _lab_in_hall(hall, point + Vector2(cos(a), sin(a)) * maxf(LAB_TUBE_RIM, LAB_BAY_MIN_HALF), 0.01):
			return false
	return true


static func _lab_in_hall(hall: Array[Rect2], p: Vector2, tolerance: float) -> bool:
	for r in hall:
		var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
		if sqrt(dx * dx + dz * dz) <= tolerance:
			return true
	return false


## Sperrfläche des OP-Felds: zwei gekreuzte Rechtecke decken den Kreis LAB_BAY_RADIUS ganz (für |z| > LAB_BAY_ARM liegt
## jeder Kreispunkt bei |x| < √(r² - arm²) = 1,66 < arm), ohne die Ecken eines Quadrats mitzunehmen.
static func _lab_bay_rects(at: Vector2) -> Array[Rect2]:
	var r := LAB_BAY_RADIUS
	var arm := LAB_BAY_ARM
	var result: Array[Rect2] = [Rect2(at - Vector2(r, arm), Vector2(2.0 * r, 2.0 * arm)),
		Rect2(at - Vector2(arm, r), Vector2(2.0 * arm, 2.0 * r))]
	return result


## Gehweg von einem Eingang zum OP-Feld: zwei Schenkel (L), LAB_LANE breit. Von einer Tür aus zuerst senkrecht von der Wand
## weg, sonst zuerst entlang des längeren Abstands.
static func _lab_lane(from: Vector2, to: Vector2, n: Vector2) -> Array[Rect2]:
	var x_first := absf(to.x - from.x) >= absf(to.y - from.y)
	if n != Vector2.ZERO:
		x_first = absf(n.x) > 0.5
	var corner := Vector2(to.x, from.y) if x_first else Vector2(from.x, to.y)
	var half := LAB_LANE / 2.0
	var result: Array[Rect2] = [Rect2(from, Vector2.ZERO).expand(corner).grow(half),
		Rect2(corner, Vector2.ZERO).expand(to).grow(half)]
	return result


## Bodenmarke des OP-Felds: helle Scheibe und ein schmaler Leuchtring knapp außerhalb des Röhrengehäuses. Kein Möbelstück –
## nichts davon steht im Weg, nichts davon geht kaputt.
static func _lab_bay_mark(f: Floor, at: Vector2, clinic: bool) -> void:
	var disc := f.add(MeshFactory.cylinder(1.6, 0.012), f.palette["lane"], Vector3(at.x, ZONE_RUG_Y, at.y))
	disc.name = "SurgeryBay"
	var ring := f.add(MeshFactory.torus(1.22, 1.3, 32, 4), f.palette["cold"] if clinic else f.palette["tank"],
		Vector3(at.x, FLOOR_TOP + 0.004, at.y))
	ring.name = "SurgeryBayRing"


## Teil-Stellplatz in einem belegten Stellplatz (lokal: x entlang der Wand, y = z zur Wand) – ein eigenes Möbelstück mit
## eigener, kleinerer Stellfläche. So bekommt der Behandlungsplatz zwei Stücke (Stuhl, Konsole) statt eines 2,6-m-Klotzes,
## und die Navigation lässt den Platz zwischen ihnen frei (sie stanzt nur die Stellflächen der Stücke aus).
static func _sub_spot(spot: Dictionary, local: Vector2, size: Vector2) -> Dictionary:
	var n: Vector2 = spot["n"]
	var origin: Vector2 = spot["pos"]
	var center := origin + Vector2(n.y, -n.x) * local.x + n * local.y
	return {"pos": center, "n": n, "rect": Geo.footprint(center, size.x, size.y, n), "wall": bool(spot.get("wall", false))}


## BEHANDLUNGSPLATZ (Stellplatz LAB_STATION_SPOT an der Wand, +z zur Wand): OP-Stuhl mit dem Kopfende zur Wand, Armlehnen
## samt Leuchtleiste, Werkzeugarm auf hoher Säule mit Laserkopf über dem Kopfende; daneben die Konsole mit Kurvenschirm;
## darunter ein Bodenfeld. Vor dem Stuhl bleibt ein halber Meter für den Arzt. Liefert die Zahl der Stücke (2).
static func _lab_station(f: Floor, spot: Dictionary, clinic: bool) -> int:
	var m := f.palette
	var chair := _sub_spot(spot, Vector2(-0.55, 0.2), Vector2(1.3, 1.7))
	var console := _sub_spot(spot, Vector2(0.8, 0.75), Vector2(0.8, 0.6))
	var pad: Material = m["dark"]
	var cx := 0.15   # Stuhlachse im Stück
	_box(f, LAB_CHAIR_BASE, m["metal"], chair, Vector3(cx, 0.2, 0.0))
	_box(f, LAB_CHAIR_SEAT, pad, chair, Vector3(cx, 0.47, -0.1))
	_box(f, LAB_CHAIR_BACK, pad, chair, Vector3(cx, 0.9, 0.5))
	for x: float in [-0.38, 0.38]:
		_box(f, LAB_CHAIR_ARMREST, m["metal"], chair, Vector3(cx + x, 0.66, -0.05))
	_box(f, LAB_CHAIR_STRIP, m["slit"], chair, Vector3(cx + 0.38, 0.715, -0.05))
	_cyl(f, 0.05, 2.1, m["metal"], chair, Vector3(cx - 0.6, 1.05, 0.62))
	_box(f, LAB_TOOL_BEAM, m["metal"], chair, Vector3(cx - 0.3, 2.07, 0.62))
	_box(f, LAB_TOOL_HEAD, m["pale"], chair, Vector3(cx, 1.9, 0.62))
	_box(f, LED, m["slit"], chair, Vector3(cx, 1.73, 0.62))
	_box(f, LAB_CONSOLE, m["pale"] if clinic else m["metal"], console, Vector3(0.0, LAB_CONSOLE.y / 2.0, 0.0))
	_box(f, LAB_CONSOLE_SCREEN, m["screen_wave"], console, Vector3(0.0, LAB_CONSOLE.y + 0.2, 0.05))
	_lab_code_screens(f, console)
	var led := _box(f, LED, m["led_green"], console, Vector3(0.25, 0.85, -0.26))
	led.add_to_group("interior_blink")
	var n: Vector2 = spot["n"]
	var pos: Vector2 = spot["pos"]
	var plate := Vector2(2.4, 2.0) if absf(n.y) > 0.5 else Vector2(2.0, 2.4)
	# Klinik: mattes Mint; Labor: der Laufweg-Ton (das leuchtende "grid" las sich im Bild als grüne Platte)
	var field := f.add(MeshFactory.plane(plate), m["mint"] if clinic else m["lane"], Vector3(pos.x, ZONE_RUG_Y, pos.y))
	field.name = "TreatmentField"
	return 2


## WÄNDE: wanted Stücke gleichmäßig über alle Wände der Räume – Plätze im festen Abstand (aus Wandlänge und Stückzahl), dann
## gemischt, damit der Deckel nicht immer dieselben Wände leer lässt. Passt die Sorte nicht, der Schrank (schmalste Sorte).
static func _lab_walls(f: Floor, cells: Array[Rect2], wanted: int, clinic: bool) -> int:
	if wanted <= 0:
		return 0
	var perimeter := 0.0
	for cell in cells:
		perimeter += 2.0 * (cell.size.x + cell.size.y)
	# Gut doppelt so viele Plätze wie Stücke: Türvorplätze, Aufzug, Gehwege und OP-Felder nehmen einen Teil davon weg
	var pitch := clampf(perimeter / (float(wanted) * 2.5), LAB_WALL_PITCH_MIN, LAB_WALL_PITCH_MAX)
	var slots: Array = []   # [Zelle, Wandnormale, Lage entlang der Wand]
	for cell in cells:
		for n: Vector2 in SIDES_2D:
			var along := 1 if n.x != 0.0 else 0
			var length: float = cell.size[along]
			var count := int(length / pitch)
			var first: float = cell.position[along] + (length - float(count - 1) * pitch) / 2.0
			for i in count:
				slots.append([cell, n, first + float(i) * pitch])
	for i in range(slots.size() - 1, 0, -1):
		var j := f.rng.randi_range(0, i)
		var swap: Variant = slots[i]
		slots[i] = slots[j]
		slots[j] = swap
	var order: Array = LAB_WALL_ORDER_CLINIC if clinic else LAB_WALL_ORDER_LAB
	var start := f.rng.randi() % order.size()
	var placed := 0
	for slot: Array in slots:
		if placed >= wanted:
			break
		var cell: Rect2 = slot[0]
		var n: Vector2 = slot[1]
		var kinds: Array = [order[(start + placed) % order.size()], "cabinet"]
		for kind: String in kinds:
			var size: Vector2 = LAB_WALL_SIZES[kind]
			var along := 1 if n.x != 0.0 else 0
			var lo: float = cell.position[along] + size.x / 2.0
			var hi: float = cell.end[along] - size.x / 2.0
			if hi < lo:
				continue
			var spot := f._claim(cell, f._wall_center(cell, n, clampf(float(slot[2]), lo, hi), size.y), size.x, size.y, n, true)
			if spot.is_empty():
				continue
			_lab_wall_piece(f, spot, kind, clinic)
			placed += 1
			break
	# Reicht das Raster nicht (schmale Räume, deren Wandmitten im OP-Feld liegen), freie Suche an den Wänden – höchstens
	# einmal je Raum ohne Treffer
	var misses := 0
	var turn := 0
	while placed < wanted and misses < cells.size():
		var cell: Rect2 = cells[turn % cells.size()]
		turn += 1
		var kind: String = order[(start + placed) % order.size()]
		var size: Vector2 = LAB_WALL_SIZES[kind]
		var spot := f.at_wall(cell, size.x, size.y)
		if spot.is_empty():
			misses += 1
			continue
		misses = 0
		_lab_wall_piece(f, spot, kind, clinic)
		placed += 1
	return placed


## Ein Wandstück (lokal: x entlang der Wand, +z zur Wand).
static func _lab_wall_piece(f: Floor, spot: Dictionary, kind: String, clinic: bool) -> void:
	var m := f.palette
	match kind:
		"cabinet":
			_box(f, MED_CABINET, m["pale"] if clinic else m["metal"], spot, Vector3(0.0, 1.0, 0.05))
			_box(f, MED_DOOR, m["glass"] if clinic else m["fridge"], spot, Vector3(0.0, 1.1, -0.22))
			_box(f, LED, m["led_green"], spot, Vector3(0.3, 1.9, -0.23))
		"console":
			_box(f, CONSOLE, m["metal"], spot, Vector3(0.0, 0.6, 0.05))
			_box(f, CONSOLE_SCREEN, m["screen"], spot, Vector3(0.0, 1.5, 0.2))
			_lab_code_screens(f, spot)
			_box(f, LED, m["led_green"], spot, Vector3(0.6, 1.0, -0.26))
		"parts":
			_box(f, LAB_PARTS_BASE, m["metal"], spot, Vector3(0.0, LAB_PARTS_BASE.y / 2.0, 0.0))
			_box(f, LAB_PARTS_BOARD, m["dark"], spot, Vector3(0.0, 0.95, 0.2))
			_box(f, LAB_PARTS_LIGHT, m["slit"], spot, Vector3(0.0, 1.86, 0.12))
			for i in 3:
				var limb := 0.8 if i % 2 == 0 else 0.6
				_cyl(f, 0.06 if i % 2 == 0 else 0.05, limb, m["pale"] if i == 1 else m["metal"], spot,
					Vector3(-0.6 + 0.6 * i, 1.75 - limb / 2.0, 0.1))
		"tank":
			# steht in keiner Reihenfolge mehr (siehe LAB_TANKS_*) – falls doch: der Präparattank, Sorte fest aus der Lage
			_lab_specimen(f, spot, clinic, SpecimenTanks.part_for(spot["pos"]))
		"rack":
			_box(f, RACK, m["dark"], spot, Vector3(0.0, 1.0, 0.0))
			for y: float in [1.2, 1.6]:
				_box(f, LAB_RACK_STRIP, m["slit"], spot, Vector3(0.0, y, -0.41))


## PRÄPARATTANK-REIHEN (siehe LAB_TANKS_*): 3 bis 5 Tanks in Reihen zu drei bzw. zwei an die Wände. Seit der HÄNGEBAHN
## (lab_conveyor.gd, Nutzer 2026-10-13: „It should look like a FACTORY“) bekommt jede Reihe ein DOCK mehr, als sie Kapseln
## trägt – bei vier Docks jedes zweite Mal zwei leere (Laborwürfel), welches leer bleibt, würfelt er auch –: Ohne freies Dock
## stünde die Laufkatze still. Eine Reihe, die nur ein Dock hergibt, bleibt besetzt (ohne Schiene). Zuerst an die Wände, die
## die Spielkamera in der Grundstellung von vorn sieht – Wandnormale nach -X oder -Z (Config.CAMERA_YAW_DEG 45: die Kamera steht
## bei +X/+Z) –, dann an die übrigen; an einer nahen Wand stünde die Wandblende (_back_panels) zwischen Kamera und Tank.
## SEIT DEM NETZ (Nutzer 2026-10-21: „die röhren im cyber lab sollen hin und her im raum transportiert werden nicht nur am rand“)
## sucht die zweite Reihe zuerst die Wände im RAUM DER ERSTEN (wenn der mindestens LabConveyor.NET_HALL_MIN breit ist): Nur Reihen
## desselben Raums verbindet ein Querschlitz durch die Halle.
## Je Wand sucht die Reihe von der Wandmitte nach außen (LAB_TANK_STEP) die erste Lage, an der ALLE Stellplätze frei sind:
## nichts im OP-Feld, im Gehweg, vor Türen (Vorplatz UND Türspur, _lab_door_keep) oder dem Aufzug (alles in f.blocked).
## Höchstens eine Reihe je Wand. Passt eine Reihe nirgends, wird sie um einen Tank kürzer. Die Teilsorten mischt der Laborwürfel,
## damit eine Etage verschiedene Teile zeigt.
## Danach das NETZ der Hängebahn (lab_conveyor.gd, siehe dort): Reihenschlitze über den Reihen (an benachbarten Wänden nahe einer
## Ecke über Eck verbunden), die ÜBERGABEINSEL mitten in der Halle (_lab_island_docks) und Querschlitze von den Reihen dorthin – nie
## über OP-Feld, Aufzug oder Fertigungsstraße (line_keep = deren Streifen aus _furnish_cyberlab). Gebaut wird es in die Etage, das Netz
## steht als Meta LabConveyor.META am Etagenknoten – die Laufkatzen baut und fährt erst der Detailpass der GEZEIGTEN Etage. Die Gänge
## unter den Querschlitzen und um die Insel kommen danach in f.blocked: Wandstücke und Inseln der Einrichtung bleiben dort weg.
## Kein zusätzlicher Wurf: Insel und Querschlitze folgen fest aus dem Grundriss.
## Liefert die Zahl der Möbelstücke (Docks samt Versorgungsblock der Insel).
static func _lab_tank_rows(f: Floor, cells: Array[Rect2], area: float, clinic: bool, bays: PackedVector2Array,
		door_keep: Array[Rect2] = [], line_keep: Array[Rect2] = []) -> int:
	var want := mini(LAB_TANKS_MIN + (1 if area >= float(LAB_STATION_AREAS[0]) else 0) + f.rng.randi_range(0, 1), LAB_TANKS_MAX)
	var rows: Array[int] = []
	var left := want
	while left > 0:
		var n := 3 if left == 3 or left >= 5 else mini(left, 2)
		rows.append(n)
		left -= n
	var kinds: Array = SpecimenTanks.PARTS.duplicate()
	for i in range(kinds.size() - 1, 0, -1):
		var j := f.rng.randi_range(0, i)
		var swap: Variant = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = swap
	var front: Array = []   # [Zelle, Wandnormale]
	var back: Array = []
	for cell in cells:
		for n: Vector2 in SIDES_2D:
			if n.x < 0.0 or n.y < 0.0:
				front.append([cell, n])
			else:
				back.append([cell, n])
	for list: Array in [front, back]:
		for i in range(list.size() - 1, 0, -1):
			var j := f.rng.randi_range(0, i)
			var swap: Variant = list[i]
			list[i] = list[j]
			list[j] = swap
	var walls: Array = front + back
	var used := {}
	var made := 0         # Kapseln
	var docks := 0        # Docks (Möbelstücke)
	var size: Vector2 = SpecimenTanks.SPOT
	var pitch := size.x + LAB_TANK_GAP
	var lines: Array = []   # für LabConveyor.plan
	var prefer := Rect2()   # Raum der ersten Reihe mit Schiene (siehe oben: SEIT DEM NETZ)
	for row: int in rows:
		var count := row + 1   # ein Dock mehr als Kapseln (Hängebahn)
		while count > 0:
			var cell_out: Array = []
			var spots := _lab_tank_row(f, walls, used, count, size, pitch, cell_out, prefer)
			if spots.is_empty():
				count -= 1
				continue
			var empty := 0
			if spots.size() >= 2:
				empty = 2 if spots.size() >= 4 and f.rng.randf() < 0.5 else 1
			var free_at := f.rng.randi_range(0, spots.size() - 1)
			var tanks: Array = []
			var at: Array = []
			for i in spots.size():
				var spot: Dictionary = spots[i]
				var hollow := empty > 0 and (i == free_at or (empty == 2 and i == (free_at + 2) % spots.size()))
				tanks.append(_lab_specimen(f, spot, clinic, String(kinds[made % kinds.size()]), not hollow))
				at.append(spot["pos"])
				if not hollow:
					made += 1
			docks += spots.size()
			if spots.size() >= 2 and not cell_out.is_empty():
				var room: Rect2 = cell_out[0]
				lines.append({"cell": room, "n": spots[0]["n"], "at": at, "docks": tanks})
				if not prefer.has_area() and minf(room.size.x, room.size.y) >= LabConveyor.NET_HALL_MIN:
					prefer = room
			break
	# HÄNGEBAHN-NETZ (siehe oben): Reihenschlitze nie über Aufzug, OP-Feld oder vor einer Tür (eine Kapsel hinge dort tief im Türweg);
	# Querschlitze fahren hoch und dürfen über Gänge und Türspuren, nie über Aufzug und Fertigungsstraße (HARD_GROW: Kapselradius + Luft)
	var planned := Time.get_ticks_usec()
	var keep: Array[Rect2] = [f.lift_zone]
	keep.append_array(door_keep)
	var rails := LabConveyor.plan(lines, bays, LAB_BAY_RADIUS, keep)
	if rails.is_empty():
		return docks
	var tint: Color = LAB_TANK_CLINIC_TINT if clinic else f.palette["neon_color"]
	var hard: Array[Rect2] = []
	if f.lift_zone.has_area():
		hard.append(f.lift_zone.grow(LabConveyor.HARD_GROW))
	for rect in line_keep:
		hard.append(rect.grow(LabConveyor.HARD_GROW))
	var fits := func(room: Rect2, rect: Rect2) -> bool: return f.is_free(room, rect)
	var plan := LabConveyor.plan_network(rails, bays, LAB_BAY_RADIUS, hard, fits)
	var isle: Dictionary = plan["island"]
	if not isle.is_empty():
		docks += _lab_island_docks(f, isle, clinic, tint, kinds, made)
	var net := LabConveyor.finish_network(rails, plan["cross"], isle)
	(net["stats"] as Dictionary)["plan_us"] = Time.get_ticks_usec() - planned   # Planung samt Inseldocks (Messskripte)
	f.meshes += LabConveyor.build_net(f.root, net, tint)
	f.root.set_meta(LabConveyor.META, {"net": net, "tint": tint})
	for rect in LabConveyor.corridors(net):
		f.blocked.append(rect)
	if not isle.is_empty():
		f.blocked.append(isle["walk"])
	return docks


## Eine Reihe aus count Tanks an der ersten passenden, noch unbenutzten Wand (siehe _lab_tank_rows); leer, wenn keine passt.
## cell_out bekommt die Zelle der Reihe (Raumgrenze der Schiene). prefer: die Wände dieser Zelle zuerst (Reihenfolge sonst wie walls).
static func _lab_tank_row(f: Floor, walls: Array, used: Dictionary, count: int, size: Vector2, pitch: float,
		cell_out: Array = [], prefer := Rect2()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var length := size.x + float(count - 1) * pitch
	var order: Array[int] = []
	if prefer.has_area():
		for i in walls.size():
			if (walls[i][0] as Rect2) == prefer:
				order.append(i)
	for i in walls.size():
		if not order.has(i):
			order.append(i)
	for wall_index: int in order:
		if used.has(wall_index):
			continue
		var entry: Array = walls[wall_index]
		var cell: Rect2 = entry[0]
		var n: Vector2 = entry[1]
		var along := 1 if n.x != 0.0 else 0
		var lo: float = cell.position[along] + length / 2.0
		var hi: float = cell.end[along] - length / 2.0
		if hi < lo:
			continue
		var mid := (lo + hi) / 2.0
		var steps := int((hi - lo) / 2.0 / LAB_TANK_STEP)
		for k in 2 * steps + 1:
			# 0, +1, -1, +2, -2 ... Schritte von der Wandmitte
			var offset := floorf(float(k + 1) * 0.5) * LAB_TANK_STEP * (1.0 if k % 2 == 1 else -1.0)
			var a := mid + offset
			var free := true
			for i in count:
				var at := a + (float(i) - float(count - 1) / 2.0) * pitch
				if not f.is_free(cell, Geo.footprint(f._wall_center(cell, n, at, size.y), size.x, size.y, n)):
					free = false
					break
			if not free:
				continue
			for i in count:
				var at := a + (float(i) - float(count - 1) / 2.0) * pitch
				var spot := f._claim(cell, f._wall_center(cell, n, at, size.y), size.x, size.y, n, true)
				if not spot.is_empty():
					out.append(spot)
			used[wall_index] = true
			cell_out.append(cell)
			return out
	return out


## Ein PRÄPARATTANK in den Stellplatz (scripts/world/specimen_tanks.gd). Ein Möbelstück wie jedes andere: piece_node trägt ihn
## in pieces ein, building_interiors meldet ihn bei props.gd an (schwer: Kollisionsquader, Loch im Etagennetz; zerschießbar,
## Deckungskasten, Hover-Gitter), und seine Stellfläche liegt in f.blocked – der Detailpass hält Abstand (mark_floor "taken").
## Die Höhe bis zur Nabe (SpecimenTanks.TOP) gibt ihm die Wandblende dahinter (_back_panels).
## HÄNGEBAHN: Das Stück ist das DOCK; capsule = false lässt es leer (die Laufkatze bringt später eine). Docks stehen GENAU auf
## ihrem Stellplatz, ohne den Möbel-Jitter von piece_node: Die Schiene läuft über ihre Mitten, und jede Kapsel einer Reihe muss in
## jedes Dock passen. Liefert das Dock (specimen_tanks.Tank).
static func _lab_specimen(f: Floor, spot: Dictionary, clinic: bool, part: String, capsule := true) -> Node3D:
	var m := f.palette
	var tint: Color = LAB_TANK_CLINIC_TINT if clinic else m["neon_color"]
	var piece := f.piece_node(spot)
	var n: Vector2 = spot["n"]
	var origin: Vector2 = spot["pos"]
	piece.position = Vector3(origin.x, 0.0, origin.y)
	piece.rotation = Vector3(0.0, atan2(n.x, n.y), 0.0)
	f.meshes += SpecimenTanks.build(piece, part, tint, m["glass"] if clinic else m["tank"], [m["led_green"], m["led_amber"]],
		m["led_amber"], m["dark"], capsule)
	spot["top"] = maxf(float(spot.get("top", 0.0)), SpecimenTanks.TOP)
	return piece.get_node_or_null("SpecimenTank") as Node3D


## ÜBERGABEINSEL (lab_conveyor.plan_network, Nutzer 2026-10-21: Röhren auch mitten durch den Raum): zwei bis drei Docks in einer
## Reihe unter dem Querschlitz mitten in der Halle, genau auf ihren Plätzen wie die Wandreihen (jede Kapsel passt in jedes Dock), mit
## EINER Kapsel (bei drei Docks in der Mitte) – der Rest bleibt frei, damit die Bahn hier immer abladen kann. Dahinter (auf der Seite,
## die die Kamera nicht sieht) der VERSORGUNGSBLOCK (LabConveyor.spine_mesh) als eigenes, schweres Möbelstück: Die Rohre der Sockel
## laufen hinein, wie sie an der Wand in die Wand laufen. Gang und Lage hat plan_network schon geprüft (Floor.is_free). Kein Wurf:
## die Teilsorte geht reihum weiter wie in den Wandreihen. Trägt die Docks in isle["docks"] ein; liefert die Zahl der Stücke.
static func _lab_island_docks(f: Floor, isle: Dictionary, clinic: bool, tint: Color, kinds: Array, made: int) -> int:
	var n: Vector2 = isle["n"]
	var at: PackedVector2Array = isle["at"]
	var full := (at.size() - 1) >> 1
	var tanks: Array = []
	for i in at.size():
		var rect := Geo.footprint(at[i], SpecimenTanks.SPOT.x, SpecimenTanks.SPOT.y, n)
		var spot := {"pos": at[i], "n": n, "rect": rect, "wall": false}
		f.blocked.append(rect)
		tanks.append(_lab_specimen(f, spot, clinic, String(kinds[made % kinds.size()]), i == full))
	isle["docks"] = tanks
	var spine: Rect2 = isle["spine"]
	var center := spine.get_center()
	var block := {"pos": center, "n": n, "rect": spine, "wall": false}
	f.blocked.append(spine)
	var piece := f.piece_node(block)
	piece.position = Vector3(center.x, 0.0, center.y)
	piece.rotation = Vector3(0.0, atan2(n.x, n.y), 0.0)
	piece.name = "IslandSpine"
	f.put(LabConveyor.spine_mesh(at.size()), SpecimenTanks.metal_material(tint), block, Vector3.ZERO)
	return at.size() + 1


## INSELN in großen Hallen: wanted Stücke über alle Hallen ab LAB_ISLAND_HALL nach Fläche, je Halle ein weites Raster
## (Rasterweite aus Fläche und Stückzahl, mindestens Stellplatz + LAB_ISLAND_AISLE) – breite Gänge, nichts in OP-Feld,
## Gehweg oder vor den Wänden.
static func _lab_islands(f: Floor, cells: Array[Rect2], wanted: int, island_area: float, clinic: bool) -> int:
	var order: Array = LAB_ISLAND_ORDER_CLINIC if clinic else LAB_ISLAND_ORDER_LAB
	var start := f.rng.randi() % order.size()
	var made := 0
	for cell in cells:
		if made >= wanted:
			break
		if cell.get_area() < LAB_ISLAND_HALL:
			continue
		var share := maxi(1, roundi(float(wanted) * cell.get_area() / island_area))
		var step := maxf(sqrt(cell.get_area() / float(share)), LAB_ISLAND_SPOT.y + LAB_ISLAND_AISLE)
		var facing := Vector2(0.0, 1.0) if cell.size.x >= cell.size.y else Vector2(1.0, 0.0)
		var gap := Vector2(step - LAB_ISLAND_SPOT.x, step - LAB_ISLAND_SPOT.y)
		for spot in f.raster(cell, LAB_ISLAND_SPOT.x, LAB_ISLAND_SPOT.y, facing, gap, mini(share, wanted - made)):
			_lab_island_piece(f, spot, String(order[(start + made) % order.size()]), clinic)
			made += 1
	return made


## Eine Insel (Stellplatz LAB_ISLAND_SPOT, lokal: x quer, z längs).
static func _lab_island_piece(f: Floor, spot: Dictionary, kind: String, clinic: bool) -> void:
	var m := f.palette
	match kind:
		"pod":
			# Liegekapsel: Wanne, leuchtender Deckel, Monitor am Stativ am Kopfende
			_box(f, LAB_POD, m["pale"], spot, Vector3(0.0, LAB_POD.y / 2.0, 0.0))
			_box(f, LAB_POD_LID, m["glass"], spot, Vector3(0.0, LAB_POD.y + 0.06, 0.0))
			_cyl(f, 0.03, 1.3, m["metal"], spot, Vector3(0.5, 0.65, 0.95))
			_box(f, WARD_MONITOR, m["screen_wave"], spot, Vector3(0.5, 1.35, 0.95))
		"diag":
			# Diagnosetisch mit Leuchtfeld am Stativ
			_box(f, OR_TABLE, m["white"], spot, Vector3(0.0, OR_TABLE.y / 2.0, 0.0))
			_cyl(f, 0.04, 2.3, m["metal"], spot, Vector3(0.5, 1.15, 0.0))
			_box(f, COUCH_LIGHT, m["cold"], spot, Vector3(0.15, 2.3, 0.0))
		_:
			# Laborbank längs, Monitor zur Seite, Zentrifuge mit Leuchtdeckel, Kolben, ein Hocker
			var bench := _sub_spot(spot, Vector2.ZERO, Vector2(1.2, 2.1))
			_box(f, LAB_SLAB, m["pale"], bench, Vector3(0.0, LAB_SLAB.y / 2.0, 0.0))
			_box(f, Vector3(0.04, MONITOR.y, MONITOR.x), m["screen"], bench, Vector3(0.15, LAB_SLAB.y + 0.2, -0.4))
			_lab_code_screens(f, bench)
			_cyl(f, 0.22, 0.3, m["metal"], bench, Vector3(0.0, LAB_SLAB.y + 0.15, 0.5))
			_cyl(f, 0.2, 0.04, m["slit"], bench, Vector3(0.0, LAB_SLAB.y + 0.32, 0.5))
			_cyl(f, 0.08, 0.3, m["tank"], bench, Vector3(-0.15, LAB_SLAB.y + 0.15, 0.0))
			_cyl(f, 0.16, 0.7, m["dark"], bench, Vector3(-0.55, 0.35, -0.4))


## PROGRAMMCODE (Nutzer 2026-10-13: „Man sieht Bildschirme im Labor mit Programm Code. Was scrollt“): stellt die Bildschirme eines
## Labor-Stücks – alle Meshes mit einem Schirm-Material der Palette – auf den Code-Schirm um (code_screen.gd,
## shaders/lab_code_screen.gdshader). Gerufen für Behandlungsplatz-Konsole, Wandkonsole, Empfang und Laborbank; die Liegekapsel
## behält ihre Pulskurve (Patientenmonitor). Nur Material, Instanz-Parameter und beim Empfang eine halbe Drehung – kein Wurf,
## dieselben Meshes an denselben Stellen. flip: Die Vorderseite soll zur +Z-Seite des Stücks zeigen (siehe code_screen.apply).
static func _lab_code_screens(f: Floor, spot: Dictionary, flip := false) -> void:
	var piece: Variant = spot.get("node")
	if not piece is Node3D:
		return
	var m := f.palette
	var screens: Array = [m["screen"], m["screen_wave"], m["screen_text"], m["screen_wall"]]
	for child in (piece as Node3D).get_children():
		var screen := child as MeshInstance3D
		if screen != null and screens.has(screen.material_override):
			CodeScreen.apply(screen, f.rng.seed, spot["pos"], flip)


# ------------------------------------------------------------------------------
#  Verkaufsebene (Kaufhaus)
# ------------------------------------------------------------------------------

## Verkaufsebene eines Kaufhauses. GONDELREIHEN im Raster (4 bis 6 m lang, alle parallel – das macht die Halle),
## dazwischen Kleiderständer, Auslagetische und Mannequin-Podeste, an der Tür die KASSENREIHE, an den Wänden
## Umkleiden, Wandregale und Kühlvitrinen, Säulen mit Bildschirmen, Rolltreppenschacht mit Geländer, Werbe-
## pylonen an den Reihenenden, Bänke mit Pflanzkübeln, Infotresen; im Hinterraum Paletten und Regale.
static func _furnish_verkauf(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var has_front := f.door_cell.has_area()
	var sales: Rect2 = f.door_cell if has_front else cells[0]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]
	var goods: Array = [m["goods_a"], m["goods_b"], m["goods_c"]]
	var sides := f.outer_sides(sales)
	var floor_zone: Rect2 = sales
	if has_front:
		var zones := f.slice(sales, f.door_n, LOBBY_DEPTH)
		if zones[1].has_area():
			floor_zone = zones[1]
			var tills := f.wall_run(zones[0], 2.6, 1.2, -f.door_n, 1.0, f.fit(5, 6))
			for till in tills:
				_till(f, till)
			var trolleys := f.at_wall(zones[0], 0.7, 2.4, sides)
			if not trolleys.is_empty():
				for z: float in [-0.85, -0.05, 0.75]:
					_box(f, TROLLEY, m["metal"], trolleys, Vector3(0.0, 0.5, z))
					_box(f, TROLLEY_BAR, m["dark"], trolleys, Vector3(0.0, 1.0, z - 0.4))
			var info := f.island(zones[0], 2.0, 2.0)
			if not info.is_empty():
				_cyl(f, 0.9, 1.05, m["pale"], info, Vector3(0.0, 0.525, 0.0))
				_cyl(f, 0.92, 0.04, m["glass"], info, Vector3(0.0, 1.07, 0.0))
				_box(f, MONITOR, m["screen"], info, Vector3(0.0, 1.28, 0.0))
	else:
		_guard_lane(f, sales)
		var tills := f.wall_run(sales, 2.6, 1.2, sides[f.rng.randi() % sides.size()], 0.6, f.fit(5, 3))
		f.unguard()
		for till in tills:
			_till(f, till)

	# Große Verkaufsfläche: Zonenplan (Abteilungen) statt 160 gleicher Gondelmodule; die Kassenreihe oben bleibt.
	if not _zoned(f, floor_zone):
		_verkauf_floor(f, sales, floor_zone, sides, goods, facing)
	for cell in cells:
		if cell == sales or _zoned(f, cell):
			continue
		for i in 1 + int(cell.get_area() / 15.0):
			if i % 2 == 0:
				var stock := f.at_wall(cell, 1.3, 1.0)
				if stock.is_empty():
					break
				_pallet(f, stock, true)
			else:
				var shelf := f.at_wall(cell, 2.0, 0.5)
				if not shelf.is_empty():
					_shelf_unit(f, shelf, Vector3.ZERO, goods)
	f.room_lights(Color(1.0, 0.95, 0.85), cells)


## Klassische Verkaufsfläche (unter ZONED_AREA): Gondelmodule im Raster, Säulen, Wandregale, Kühlvitrinen,
## Umkleiden, Rolltreppe.
static func _verkauf_floor(f: Floor, sales: Rect2, floor_zone: Rect2, sides: Array, goods: Array, facing: Vector2) -> void:
	var m := f.palette
	# Gondelmodule im Raster (_sales_module: Gondel, Kleiderständer, Auslagetisch in EINEM Block, 1,6 m Gasse).
	# Reihenlänge aus der Etage, aber auf 0,5 m gerastet: zufällige Maße sprengen den Mesh-Cache
	var row_len := snappedf(clampf(maxf(floor_zone.size.x, floor_zone.size.y) * 0.3, 5.0, 7.0), 0.5)
	var modules := f.raster(floor_zone, row_len, 1.4, facing, Vector2(1.0, 1.6), f.fit(14, 160))
	for i in modules.size():
		_sales_module(f, modules[i], row_len, goods, i)
	if modules.is_empty():
		# Kleine Verkaufsfläche: einzelne Gondeln, Kleiderständer und Tische statt Module
		var gondolas := f.raster(floor_zone, 2.4, 1.0, facing, Vector2(0.4, 1.2), f.fit(5, 20))
		for i in gondolas.size():
			_gondola(f, gondolas[i], goods, i)
		for i in 1 + int(floor_zone.get_area() / 30.0):
			var rail := f.island(floor_zone, 1.8, 0.9, facing)
			if rail.is_empty():
				break
			_cyl(f, 0.04, 1.4, m["metal"], rail, Vector3(0.0, 0.7, 0.0))
			_cyl(f, 0.03, 1.6, m["metal"], rail, Vector3(0.0, 1.4, 0.0), true)           # Stange
			_box(f, RAIL_CLOTHES, m["fabric"], rail, Vector3(0.0, 0.95, 0.0))             # Kleiderreihe
		for i in 1 + int(floor_zone.get_area() / 40.0):
			var table := f.island(floor_zone, 1.4, 1.0, facing)
			if table.is_empty():
				break
			_box(f, DISPLAY, m["wood"], table, Vector3(0.0, 0.4, 0.0))
			_box(f, DISPLAY_GOODS, goods[(i + 2) % goods.size()], table, Vector3(0.0, 0.95, 0.0))
	# Freistehend nur noch die Säulen mit Bildschirmen – jede Insel stünde in einer Gasse
	for i in 1 + int(floor_zone.get_area() / 500.0):
		var pillar := f.island(floor_zone, 0.8, 0.8)
		if pillar.is_empty():
			break
		_cyl(f, 0.3, 2.6, m["dark"], pillar, Vector3(0.0, 1.3, 0.0))
		for z: float in [-0.32, 0.32]:
			_box(f, PYLON_FACE, m["screen_wall"], pillar, Vector3(0.0, 1.6, z))

	var racks := f.wall_run(sales, 1.9, 0.6, sides[f.rng.randi() % sides.size()], 0.1, f.fit(3, 10))
	for i in racks.size():
		_wall_rack(f, racks[i], goods, i)
	for i in 1 + int(sales.get_area() / 150.0):
		var fridge := f.at_wall(sales, 1.5, 0.8, sides)
		if fridge.is_empty():
			break
		_shop_fridge(f, fridge)
	for i in 1 + int(sales.get_area() / 200.0):
		var booths := f.at_wall(sales, 2.4, 1.2, sides)
		if booths.is_empty():
			break
		_box(f, BOOTHS, m["dark"], booths, Vector3(0.0, 1.1, 0.1))
		for x: float in [-0.55, 0.55]:
			_box(f, BOOTH_CURTAIN, m["fabric"], booths, Vector3(x, 1.0, -0.4))   # Vorhang
		_box(f, BOOTHS_STRIP, m["neon"], booths, Vector3(0.0, 2.25, -0.42))

	# Rolltreppe: eine dunkle Öffnung im Boden mit schrägem Band und zwei Geländern. Kein Loch im Mesh -
	# bei 50° Kameraneigung reicht die dunkle Fläche, und eine echte Aussparung bräuchte ein eigenes Mesh.
	var shaft := f.island(sales, 3.0, 2.6)
	if not shaft.is_empty():
		f.put(MeshFactory.plane(Vector2(2.8, 2.4)), m["dark"], shaft, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))
		for z: float in [-0.6, 0.6]:
			_box(f, ESCALATOR_BAND, m["metal"], shaft, Vector3(0.0, 0.35, z))
		for z: float in [-1.15, 0.0, 1.15]:
			_box(f, ESCALATOR_GLASS, m["glass"], shaft, Vector3(0.0, 0.5, z))       # Balustrade trägt den Handlauf
			_cyl(f, 0.05, 2.8, m["metal"], shaft, Vector3(0.0, 1.0, z), true)
		_box(f, Vector3(2.8, 0.05, 0.08), m["neon"], shaft, Vector3(0.0, 1.05, -1.2))


# ------------------------------------------------------------------------------
#  Club
# ------------------------------------------------------------------------------

## Club. BÜHNE mit Podest, Neonsaum, drei Stangen, Leuchtwand mit LED-Balken, Stufe und Boxen; kleine
## Tanzpodeste mit Stange; TANZFLÄCHE aus Leuchtkacheln unter einer Lichttraverse; Tresen mit Rückbuffet,
## Sitznischen in Reihe, VIP-Podest mit Sofas, Tisch und Absperrung, DJ-Pult, Lautsprechertürme, Garderobe an
## der Tür. Bewusst abstrakt - Silhouette und Licht, sonst nichts; die Figuren stellt ein anderes System.
## 3D-Holo-Tänzerin (effects/holo_dancer.gd) im Stellplatz spot, Füße bei local (entlang, Höhe, zur Wand), Blick in den
## Raum. Farbsatz und Takt aus dem Standort – KEIN Wurf aus f.rng, die Einrichtung der Etage bleibt dieselbe.
## false = kein Modell (dann baut der Aufrufer, was vorher dort stand).
## style: HoloDancer.STAND / FLOOR / SIT, -1 = aus dem Standort gewürfelt (ohne f.rng).
static func _club_dancer(f: Floor, spot: Dictionary, local: Vector3, salt: float, style := -1) -> bool:
	if not HoloDancer.available():
		return false
	var key: int = hash(Vector3(spot["pos"].x, spot["pos"].y, salt))
	if style < 0:
		style = [HoloDancer.STAND, HoloDancer.FLOOR, HoloDancer.SIT][(key >> 11) % 3]
	var dancer := HoloDancer.create(f.piece_node(spot), 1.78, key % HoloDancer.PALETTES.size(),
		float((key >> 5) % 997) / 997.0 * HoloDancer.LOOP, 1.0, style)
	dancer.position = local
	# Zur Spielkamera: Mit der Stellplatz-Normale zeigte sie auf Inseln und an der kameraseitigen Wand den Rücken.
	HoloDancer.face_camera(dancer, (float(key % 41) - 20.0) * 0.015)
	return true


## Pleasure District oder Club – dort tanzen Holo-Tänzerinnen auch auf Tresen, Bühne, Tanzfläche und in einer Nische.
static func _pleasure(f: Floor) -> bool:
	return f.district == "vergnuegen" or f.use_key == "club"


static func _furnish_club(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var main: Rect2 = cells[0]
	var neon: Color = m["neon_color"]
	var sides := f.outer_sides(main)
	var big := main.get_area() >= 60.0

	# Garderobe an der Tür ZUERST (sie ist die "Lobby" des Clubs und für den Zonenplaner gesperrt)
	if f.door_cell.has_area():
		_guard_lane(f, f.door_cell)
		var coats := f.at_wall(f.door_cell, 2.0, 1.0)
		f.unguard()
		if not coats.is_empty():
			_box(f, COAT_COUNTER, m["dark"], coats, Vector3(0.0, 0.525, -0.2))
			for x: float in [-0.8, 0.8]:
				_box(f, COAT_POST, m["metal"], coats, Vector3(x, 0.95, 0.3))
			_box(f, COAT_BAR, m["metal"], coats, Vector3(0.0, 1.87, 0.3))
			for x: float in [-0.5, -0.15, 0.2, 0.55]:
				_box(f, COAT, m["velvet"] if int(x * 10.0) % 2 == 0 else m["dark"], coats, Vector3(x, 1.55, 0.3))
	var zoned := _zone_cells(f, cells)   # großer Saal: Zonenplan (Bühne, Tanzfläche, VIP ... als Themen)
	var main_zoned := zoned.has(main)

	var stage := f.at_wall(main, 3.6, 2.8, sides) if not main_zoned else Dictionary()
	if stage.is_empty() and not main_zoned:
		stage = f.island(main, 3.6, 2.8)
	if not stage.is_empty():
		_box(f, STAGE, m["dark"], stage, Vector3(0.0, 0.25, 0.1))
		# Saum = zwei KANTEN, keine Platte: Eine leuchtende Deckfläche über dem ganzen Podest wären 7,5 m²
		# in Neon (3,0) - nach AgX und Palette ein weißer Fleck. Zwei 0,2-m-Leisten auf Vorder- und
		# Hinterkante dürfen als Leiste hell bleiben, und die Bühnenfläche dazwischen bleibt dunkel - genau
		# das macht die Silhouette des Podests von oben aus.
		for z: float in [-0.9, 1.1]:
			_box(f, STAGE_RIM, m["neon"], stage, Vector3(0.0, 0.53, z))
		for x: float in [-1.0, 0.0, 1.0]:
			_cyl(f, 0.05, 2.4, m["metal"], stage, Vector3(x, 1.7, 0.1))                 # Stange
		# Leuchtwand hinter der Bühne: 3,4 x 2,4 m sind viel Fläche, deshalb dance_a (1,8) statt Neon (3,0);
		# die drei LED-Balken davor sind zusammen 1,2 m² und dürfen Neon sein.
		_box(f, BACKDROP, m["dance_a"], stage, Vector3(0.0, 1.2, 1.3))
		for x: float in [-1.2, 0.0, 1.2]:
			_box(f, LED_BAR, m["neon"], stage, Vector3(x, 1.5, 1.23))
		_box(f, STEP, m["dark"], stage, Vector3(0.0, 0.125, -1.2))
		for x: float in [-1.4, 1.4]:
			_box(f, TOWER, m["dark"], stage, Vector3(x, 1.1, 0.9))
		f.light(neon.lerp(Color(1.0, 0.5, 0.6), 0.4), 2.2, 8.0, stage["pos"], 2.8)
		# 3D-HOLO-TÄNZERIN vor den Stangen (Nutzer 2026-10-14: „im Club die 3D-Hologramme verwenden“): an der Stange im
		# Stehen; im großen Saal daneben eine zweite, die am Boden tanzt (kniend oder auf der Hüfte sitzend – Nutzer:
		# „Holotänzerinnen, die auf dem Boden tanzen“)
		_club_dancer(f, stage, Vector3(0.5, 0.53, -0.35), 0.5, HoloDancer.STAND)
		if big:
			_club_dancer(f, stage, Vector3(-0.6, 0.53, -0.45), -0.6,
				HoloDancer.FLOOR if int(hash(stage["pos"])) % 2 == 0 else HoloDancer.SIT)
	for i in 0 if main_zoned else 1 + int(main.get_area() / 60.0):
		var podium := f.island(main, 1.4, 1.4)
		if podium.is_empty():
			break
		_cyl(f, 0.5, 0.4, m["dark"], podium, Vector3(0.0, 0.2, 0.0))
		_cyl(f, 0.55, 0.04, m["dance_a"], podium, Vector3(0.0, 0.42, 0.0))
		# Auf dem Podest tanzt ein Hologramm; nur ohne Modell steht dort wie früher die Stange
		if not _club_dancer(f, podium, Vector3(0.0, 0.44, 0.0), 0.0):
			_cyl(f, 0.05, 2.4, m["metal"], podium, Vector3(0.0, 1.64, 0.0))
		else:
			# Die Stange entfällt – das Etagen-Budget zählt sie, sonst verschiebt sich die Einrichtung. Der Kollider des
			# Podests bleibt bewusst niedrig (0,44 m): Ohne Stange steht dort nichts Festes, die Tänzerin ist Licht.
			f.meshes += 1

	var bar_len := snappedf(clampf(maxf(main.size.x, main.size.y) - 4.0, 3.0, 7.0), 0.5)
	var counter := f.at_wall(main, bar_len, 2.6, sides) if not main_zoned else Dictionary()
	if counter.is_empty() and not main_zoned:
		bar_len = 3.0
		counter = f.at_wall(main, bar_len, 2.6, sides)
	if not counter.is_empty():
		_bar_counter(f, counter, bar_len, m["velvet"])
		var side := 1.0 if int(hash(counter["pos"])) % 2 == 0 else -1.0
		_club_dancer(f, counter, Vector3(side * (bar_len / 2.0 - 0.75), 1.085, -0.4), 2.5, HoloDancer.FLOOR)   # Table Dance

	for cell in cells:
		if zoned.has(cell):
			continue
		var cell_sides := f.outer_sides(cell)
		var booths := f.wall_run(cell, 2.2, 1.6, cell_sides[f.rng.randi() % cell_sides.size()], 0.3, f.fit(6, 8))
		for booth in booths:
			_booth(f, booth, m["velvet"])
	if big and not main_zoned:
		var vip := f.island(main, 3.6, 2.8)
		if not vip.is_empty():
			_box(f, VIP_DECK, m["dark"], vip, Vector3(0.0, 0.15, 0.0))
			for x: float in [-0.85, 0.85]:
				_box(f, SOFA_2, m["velvet"], vip, Vector3(x, 0.525, 0.85))
				_box(f, SOFA_2_BACK, m["velvet"], vip, Vector3(x, 0.95, 1.1))
			_box(f, VIP_SIDE, m["velvet"], vip, Vector3(-1.3, 0.525, -0.4))
			_box(f, COFFEE_TABLE, m["wood"], vip, Vector3(0.0, 0.5, 0.0))
			for x: float in [-1.5, 1.5]:
				_cyl(f, 0.04, 1.0, m["metal"], vip, Vector3(x, 0.8, -1.2))
			_box(f, ROPE, m["warm"], vip, Vector3(0.0, 1.25, -1.2))

	var dance_cell: Rect2 = cells[1] if cells.size() > 1 and cells[1].get_area() >= 30.0 else main
	var tiles := 3 if dance_cell.get_area() >= 40.0 else 2
	var dance := f.island(dance_cell, tiles * 1.2 + 0.6, tiles * 1.2 + 0.6) if not zoned.has(dance_cell) else Dictionary()
	if not dance.is_empty():
		_dance_floor(f, dance, tiles, tiles >= 3 and not f.cellar)   # Keller: keine Traverse (3,05 m, über CELLAR_CEILING)
		f.light(neon, 2.0, 8.0, dance["pos"], 2.4)
		_club_dancer(f, dance, Vector3(0.0, FLOOR_TOP + 0.02, 0.0), 3.0, HoloDancer.STAND)   # Go-go, kein put
	var dj := f.island(main, 1.8, 1.0) if not main_zoned else Dictionary()
	if not dj.is_empty():
		_dj_desk(f, dj)
	for i in 0 if main_zoned else 2:
		var tower := f.at_wall(main, 0.8, 0.8)
		if tower.is_empty():
			break
		_speaker_tower(f, tower)
	for cell in cells:
		if zoned.has(cell):
			continue
		for i in 1 + int(cell.get_area() / 30.0):
			var table := f.island(cell, 1.4, 1.4)
			if table.is_empty():
				break
			_cyl(f, 0.08, 1.05, m["metal"], table, Vector3(0.0, 0.525, 0.0))
			_cyl(f, 0.38, 0.05, m["glass"], table, Vector3(0.0, 1.07, 0.0))
			for sx: float in [-0.5, 0.5]:
				_cyl(f, 0.16, 0.7, m["velvet"], table, Vector3(sx, 0.35, 0.0))

	# Auffanglicht: Der Club ist die einzige Nutzung, deren beide Lichter in if-Zweigen hängen (Bühne,
	# Tanzfläche). Passt in einer schmalen Etage keins von beiden hinein, stünde der Raum sonst als einziger
	# im Baukasten völlig ohne Licht da.
	if f.lights == 0:
		f.light(neon.lerp(Color(1.0, 0.6, 0.45), 0.35), LIGHT_ENERGY, main.size.length() + LIGHT_RANGE_PAD, main.get_center())


# ------------------------------------------------------------------------------
#  Serverhalle
# ------------------------------------------------------------------------------

## Serverhalle. RACKREIHEN im Raster (Schrankzeile, Deckelstreifen, zwei Frontschlitze, Endkappen, Kabeltrasse
## obenauf), Kühlgänge mit Gitterboden dazwischen, Klimaschränke an den Wänden, Leitstand mit Monitorwand und
## drei Plätzen, USV-Block, Bandroboter, Patchfeld mit Leuchtstreifen, Löschgasflaschen, Feuerlöscher. Fast
## dunkel - nur die Schlitze leuchten, und es gibt bewusst nur EIN schwaches Licht.
static func _furnish_server(f: Floor) -> void:
	var m := f.palette
	var cells := f.cells_by_area()
	var hall: Rect2 = cells[0]
	var facing: Vector2 = SIDES_2D[f.rng.randi() % SIDES_2D.size()]   # Reihen parallel, wie im Rechenzentrum
	var rack_len := snappedf(clampf(maxf(hall.size.x, hall.size.y) * 0.4, 3.0, 6.0), 0.5)
	var aisle := hall.get_center()
	var placed := 0
	var ops_cell: Rect2 = cells[cells.size() - 1]
	_guard_lane(f, ops_cell)
	var ops := f.at_wall(ops_cell, 3.2, 2.0)
	f.unguard()
	if not ops.is_empty():
		_box(f, OPS_WALL, m["dark"], ops, Vector3(0.0, 1.4, 0.95))
		for x: float in [-1.0, 0.0, 1.0]:
			for y: float in [1.15, 1.75]:
				_box(f, OPS_TILE, m["cold"], ops, Vector3(x, y, 0.88))
		_box(f, OPS_DESK, m["metal"], ops, Vector3(0.0, 0.375, 0.1))
		for x: float in [-1.0, 0.0, 1.0]:
			_workplace(f, ops, Vector3(x, 0.0, 0.1), 1.0)
		for x: float in [-1.3, 1.3]:
			var led := _box(f, LED, m["led_green"] if x < 0.0 else m["led_amber"], ops, Vector3(x, 0.6, -0.31))
			led.add_to_group("interior_blink")
	# Große Rackräume: Zonenplan statt 220 gleicher Rackreihen. Der Leitstand oben steht schon (gesperrt).
	var zoned := _zone_cells(f, cells)
	var hall_zoned := zoned.has(hall)
	for cell in cells:
		if zoned.has(cell):
			continue
		var sides := f.outer_sides(cell)
		var cracs := f.wall_run(cell, 1.3, 1.0, sides[f.rng.randi() % sides.size()], 0.4, f.fit(3, clampi(int(cell.get_area() / 40.0), 1, 6)))
		for crac in cracs:
			_box(f, CRAC, m["metal"], crac, Vector3(0.0, 1.1, 0.05))
			_box(f, CRAC_GRILLE, m["dark"], crac, Vector3(0.0, 1.0, -0.42))
			_box(f, LED, m["led_green"], crac, Vector3(0.4, 2.0, -0.41))
		for row in f.raster(cell, rack_len, 1.0, facing, Vector2(0.5, 1.2), f.fit(10, 220)):
			_rack_row(f, row, rack_len)
			if placed == 0:
				aisle = row["pos"]
			placed += 1
		# Kühlgang: Gitterboden zwischen den Rackreihen, schwaches Unterlicht (0,8 - unter der Glow-Schwelle 1,6)
		for i in 2:
			var grate := f.island(cell, rack_len, 1.0, facing)
			if grate.is_empty():
				break
			f.put(MeshFactory.plane(Vector2(rack_len, 0.9)), m["grid"], grate, Vector3(0.0, FLOOR_TOP + 0.01, 0.0))

	var tray_len := snappedf(clampf(minf(hall.size.x, hall.size.y) - 1.5, 2.0, 8.0), 0.5)
	var tray := f.at_wall(hall, tray_len, 0.4) if not hall_zoned else Dictionary()
	if not tray.is_empty():
		_box(f, Vector3(tray_len, 0.12, 0.3), m["metal"], tray, Vector3(0.0, 2.3, 0.1))
		_cyl(f, 0.05, tray_len, m["pipe"], tray, Vector3(0.0, 2.48, 0.1), true)      # Kabelstrang
	var ups := f.at_wall(hall, 1.6, 1.0) if not hall_zoned else Dictionary()
	if not ups.is_empty():
		_box(f, UPS, m["dark"], ups, Vector3(0.0, 0.7, 0.05))
		_box(f, UPS_VENT, m["metal"], ups, Vector3(0.0, 1.425, 0.05))
		for i in 3:
			_box(f, LED, m["led_green"], ups, Vector3(-0.4 + i * 0.4, 1.1, -0.41))
	var tape := f.at_wall(hall, 0.9, 1.0) if not hall_zoned else Dictionary()
	if not tape.is_empty():
		_box(f, TAPE, m["dark"], tape, Vector3(0.0, 1.0, 0.05))
		_box(f, TAPE_DOOR, m["cold"], tape, Vector3(0.0, 1.1, -0.42))
	var patch := f.at_wall(hall, 2.2, 0.3) if not hall_zoned else Dictionary()
	if not patch.is_empty():
		_box(f, PATCH, m["dark"], patch, Vector3(0.0, 1.6, 0.1))
		for y: float in [1.3, 1.6, 1.9]:
			_box(f, PATCH_STRIP, m["slit"], patch, Vector3(0.0, y, 0.04))
	for cell in cells:
		if not zoned.has(cell):
			_server_corners(f, cell)
	f.light(Color(0.45, 0.75, 1.0), LIGHT_ENERGY * 0.4, hall.size.length() * 0.6 + LIGHT_RANGE_PAD, aisle)


## Löschgasflaschen und Ersatzteilkisten an den Wänden eines Rackraums – je 60 m² eines.
static func _server_corners(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var start := f.rng.randi() % 2   # gewürfelter Einstieg, siehe _office_fill
	for i in 1 + int(cell.get_area() / 60.0):
		match (i + start) % 2:
			0:
				var gas := f.at_wall(cell, 1.2, 0.5)
				if not gas.is_empty():
					for k in 3:
						_cyl(f, 0.12, 1.4, m["goods_a"], gas, Vector3(-0.35 + k * 0.35, 0.7, 0.0))
					_box(f, GAS_FRAME, m["metal"], gas, Vector3(0.0, 1.0, 0.05))
			1:
				var crates := f.at_wall(cell, 0.7, 0.7)
				if not crates.is_empty():
					_box(f, CRATE_STACK, m["dark"], crates, Vector3(0.0, 0.2, 0.0))
					_box(f, CARTON, m["metal"], crates, Vector3(0.0, 0.525, 0.0))


## Restfüllung eines Server-Themenraums (siehe _room_fill): Klimaschränke an einer Wand (je 20 m² einer),
## einzelne Serverschränke mit blinkenden Dioden, dazu Flaschen und Kisten.
static func _server_fill(f: Floor, cell: Rect2) -> void:
	var m := f.palette
	var sides := f.outer_sides(cell)
	var cracs := f.wall_run(cell, 1.3, 1.0, sides[f.rng.randi() % sides.size()], 0.4, f.fit(3, clampi(int(cell.get_area() / 20.0), 1, 4)))
	for crac in cracs:
		_box(f, CRAC, m["metal"], crac, Vector3(0.0, 1.1, 0.05))
		_box(f, CRAC_GRILLE, m["dark"], crac, Vector3(0.0, 1.0, -0.42))
		_box(f, LED, m["led_green"], crac, Vector3(0.4, 2.0, -0.41))
	for i in mini(1 + int(cell.get_area() / 25.0), 4):
		var rack := f.at_wall(cell, 0.8, 0.9)
		if rack.is_empty():
			break
		_server_rack(f, rack)
	_server_corners(f, cell)


# ==============================================================================
#  ETAGE IM BAU (Zustand während build)
# ==============================================================================

## Sammelt, was die Einrichtungsfunktionen brauchen: Wurzelknoten, Materialien, Zellen, Sperrflächen, Zähler.
## Stellplätze liefern at_wall (einer an einer Wand), wall_run (eine Reihe entlang einer Wand), island (einer
## frei im Raum) und raster (Reihen freistehender Blöcke, so viele wie passen); slice teilt eine Halle in Zonen.
## Stellplätze kommen als {"pos": Vector2, "n": Vector2, "rect": Rect2}: pos = Mitte der Stellfläche in x/z,
## n = Richtung, in die die Rückseite zeigt (bei Wandmöbeln zur Wand). put() setzt Teile in diesem Rahmen:
## lokal x läuft an der Wand entlang, lokal z zur Wand hin, y ab Fußboden – dasselbe Mesh für alle vier
## Ausrichtungen, nur gedreht.
class Floor:
	const BUCKET := 4.0   # Rasterweite der Sperrflächen-Suche (is_free)
	var root: Node3D
	var materials
	var rng: RandomNumberGenerator
	var cells: Array[Rect2] = []
	var door_cell := Rect2()       # Zelle mit der Außentür (leer in Obergeschossen)
	var door_n := Vector2.ZERO
	## Für den Zonenplaner (interior_zones.gd): Türpunkt auf der Innenfläche der Außenwand, Aufzugszone mit Luft,
	## Wand des Aufzugs (Normale nach außen) – von dort führt die Hauptgasse in die Etage – und die Nutzung.
	var door_point := Vector2.ZERO
	var lift_zone := Rect2()
	var lift_n := Vector2.ZERO
	var use_key := ""
	## Viertel des Hauses (districts.gd). Es faerbt die Raumlampen ein und daempft sie: Eine Etage im
	## Rotlicht leuchtet magenta und dunkel, eine im Finanzviertel kalt und hell (siehe DISTRICT_ROOM_LIGHT).
	var district := ""
	## Zustand des Zonenplaners je Etage (er selbst ist statisch): "zones" Protokoll aller Zonen, "holos" Orte
	## der Holo-Features, "margins" belegte Gassenränder, "mats" die Hologramm-Materialien, "done_area".
	var zoning := {}
	## Geltender Mesh-Deckel für fit/at_wall/island. Der Zonenplaner senkt ihn je Zone auf deren Anteil am
	## Etagenbudget und stellt ihn danach zurück – sonst fräße die erste Zone einer Halle das ganze Budget.
	var budget := MESH_BUDGET
	var blocked: Array[Rect2] = [] # Aufzug, Türvorplätze, schon belegte Stellflächen
	var palette := {}
	## BRENNBARE MATERIALIEN dieser Etage (Schlüssel: das Material-Objekt selbst). Woran sonst sollte ein
	## Stellplatz erkennen, dass er brennt? combat/props.gd kennt für alles Eingerichtete nur EINE Sorte
	## ("furniture"), und ein Stellplatz kennt weder Namen noch Sorte – nur seine Meshes und deren Material.
	## Die MaterialLibrary cacht nach Farbe/Rauheit/Metall, gleiche Werte liefern also DASSELBE Objekt:
	## Der Identitätsvergleich in put() trägt. Gefüllt wird das Wörterbuch in pick_palette.
	var burnable := {}
	var lights := 0
	## Möbelstücke der Etage, je Stellplatz eines: dasselbe Dictionary wie der Stellplatz ({"pos", "n", "rect"}),
	## ergänzt um "node" (Knoten, unter dem alle Meshes des Stücks hängen) und "top" (Oberkante über dem Boden).
	## building_interiors meldet sie als zerstörbare, umrennbare Objekte an (combat/props.gd).
	var pieces: Array[Dictionary] = []
	## FESTEINBAUTEN der Etage (Fensterfront, Türpfosten): je Einbau ein {"node", "rect", "top"} wie ein
	## Stellplatz, aber in einer EIGENEN Liste. building_interiors meldet sie getrennt von den Möbeln an –
	## die Navigation stanzt nur die Möbelliste aus dem Etagennetz, und ein Geländerpfosten oder eine
	## Aufzugstür darf dort kein Loch reißen (_floor_blockers dort liest storey.furniture_props).
	var fixtures: Array[Dictionary] = []
	## Bisher gesetzte Meshes (add/put) – gegen MESH_BUDGET, siehe fit().
	var meshes := 0
	var _buckets := {}   # Vector2i (4-m-Feld) -> Array[Rect2] der Sperrflächen darin (is_free)
	var _indexed := 0    # so viele Einträge von blocked stecken im Raster
	var _used := {}      # Rect2 (Zelle oder Zone) -> belegte Fläche in m² (free_area)
	var _guards: Array[Rect2] = []   # vorübergehend gesperrte Flächen (guard/unguard)
	## KELLER (siehe KELLER UND DURCHGÄNGE): cellar = Kellerebene; inner_rect = Fläche zwischen den Innenflächen der
	## Außenwände (welche Wand ist Außenwand?); ceiling = Oberkante fester Teile (put drückt Überstände herunter, INF = frei);
	## flavour = Ausprägung 0..1 aus dem Seed (_cellar_flavour). Auch der Zonenplaner liest cellar (Kantenwahl).
	var cellar := false
	var inner_rect := Rect2()
	var ceiling := INF
	var flavour := 0.0
	## Durchgänge dieser Ebene in der Form von InteriorKit._portals (n, offset, width, passable, passage, point, zone).
	var portals: Array[Dictionary] = []


	## Zellen, größte zuerst.
	func cells_by_area() -> Array[Rect2]:
		var sorted: Array[Rect2] = []
		sorted.assign(cells)
		sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.get_area() > b.get_area())
		return sorted


	## Geteilte Materialien der Nutzung; die Neonfarbe der Leuchtkanten passt zum Ort (Bar magenta/violett,
	## Labor grün/cyan, Wohnung amber ...). Alles aus dem Cache der MaterialLibrary – nichts davon verändern.
	##
	## UMBAU 2026-09-23: Boden, Wände und Möbel trugen bis dahin das FIGUREN-Material (materials.character)
	## mit Eigenleuchten 0,5 und Randlicht. Die Etage leuchtete damit richtungslos aus sich selbst, war
	## heller als die Straße und ließ weder Kegel noch Schatten zu. Jetzt:
	##   - materials.interior(): kein Eigenleuchten, kein Randlicht. Nur die WÄNDE bekommen 0,12, weil
	##     senkrechte Flächen unter senkrechten Deckenstrahlern sonst fast kein Licht abbekommen.
	##   - materials.surface(): Boden und Wand tragen eine Oberfläche (Fliesen, Estrich, Gewebe, Dielen,
	##     Paneele) in Weltkoordinaten – vorher war eine 53-m-Etage eine einzige glatte Fläche.
	##   - JEDE NUTZUNG hat eigene Boden- UND Wandfarbe mit deutlichem Helligkeitsabstand. Vorher war die
	##     Wand überall (0.28,0.28,0.34) und lag mit Boden, Schreibtisch und Regal in EINEM blaugrauen Band,
	##     das die 40-Farben-Palette zu Dither-Rauschen zerlegte. Laden und Kaufhaus drehen es um:
	##     heller Boden, dunkle Wand.
	##   - "dark" setzt sich immer vom Boden ab (contrast_tone), statt absolut dunkel zu sein: auf dem
	##     fast schwarzen Club- und Serverboden verschwand ein absolut dunkles Möbel.
	## Die Zahl und Reihenfolge der Würfe (rng.randf/randi) ist unverändert – sonst verschöbe sich die Stadt.
	func pick_palette(use_key: String) -> void:
		var neon_index := 0
		var floor_color := Color(0.30, 0.30, 0.36)
		var wall_color := Color(0.44, 0.44, 0.50)
		var floor_tex := ProceduralTextures.SURFACE_TILE
		## BODENGLANZ JE NUTZUNG (Config.INTERIOR_GLOSSY_FLOOR). Bis hierher hatte JEDER Boden Rauheit 0,45 –
		## der Teppich im Club glänzte wie der Fliesenboden der Klinik. Draußen war die Spiegelung bei 50 Grad
		## Kameraneigung nutzlos, weil nichts zum Spiegeln dastand; INNEN steht das Spiegelbild (Möbel,
		## Leuchtleisten, Lampen) direkt daneben, und ein polierter Ladenboden verdoppelt das Neon.
		var floor_rough := 0.55
		var floor_metal := 0.05
		match use_key:
			"office":
				neon_index = 0
				floor_color = Color(0.30, 0.31, 0.36)
				wall_color = Color(0.47, 0.47, 0.53)
				floor_rough = 0.50
			"flat":
				neon_index = 2
				floor_color = Color(0.40, 0.28, 0.18)
				wall_color = Color(0.54, 0.48, 0.39)
				floor_tex = ProceduralTextures.SURFACE_WOOD
				floor_rough = 0.62          # geöltes Holz: matter Schimmer, kein Spiegel
			"lab":
				neon_index = 4 if rng.randf() < 0.6 else 0
				floor_color = Color(0.29, 0.35, 0.37)
				wall_color = Color(0.56, 0.59, 0.61)
				floor_rough = 0.46
			"storage":
				neon_index = 2
				floor_color = Color(0.26, 0.24, 0.22)
				wall_color = Color(0.41, 0.36, 0.29)
				floor_tex = ProceduralTextures.SURFACE_CONCRETE
				floor_rough = 0.82          # roher Estrich
				floor_metal = 0.0
			"bar":
				neon_index = 1 if rng.randf() < 0.65 else 3
				floor_color = Color(0.24, 0.13, 0.18)
				wall_color = Color(0.36, 0.21, 0.27)
				floor_tex = ProceduralTextures.SURFACE_CARPET
				floor_rough = 0.92          # Gewebe glänzt nicht
				floor_metal = 0.0
			"shop":
				neon_index = rng.randi() % Config.NEON_COLORS.size()
				floor_color = Color(0.45, 0.44, 0.46)   # Laden: heller Boden, dunkle Wand
				wall_color = Color(0.29, 0.29, 0.33)
				floor_rough = Config.INTERIOR_FLOOR_ROUGHNESS   # poliert: die Ladenfront spiegelt sich
				floor_metal = 0.12
			"klinik":
				floor_color = Color(0.62, 0.66, 0.68)   # der hellste, sauberste Boden der Stadt
				wall_color = Color(0.80, 0.83, 0.85)
				floor_rough = Config.INTERIOR_FLOOR_ROUGHNESS
				floor_metal = 0.10
			"verkauf":
				neon_index = rng.randi() % Config.NEON_COLORS.size()
				floor_color = Color(0.47, 0.45, 0.43)
				wall_color = Color(0.30, 0.29, 0.31)
				floor_rough = Config.INTERIOR_FLOOR_ROUGHNESS
				floor_metal = 0.12
			"club":
				neon_index = 1 if rng.randf() < 0.6 else 3
				floor_color = Color(0.14, 0.10, 0.16)   # dunkler als die Bar: nur Bühne und Kacheln leuchten
				wall_color = Color(0.28, 0.15, 0.32)
				floor_tex = ProceduralTextures.SURFACE_CARPET
				floor_rough = 0.88
				floor_metal = 0.0
			"server":
				neon_index = 0
				floor_color = Color(0.13, 0.14, 0.16)   # fast schwarz, damit die Schlitze die einzige Helligkeit sind
				wall_color = Color(0.23, 0.24, 0.27)
				floor_tex = ProceduralTextures.SURFACE_CONCRETE
				floor_rough = 0.72
				floor_metal = 0.0
		var neon: Color = Config.NEON_COLORS[neon_index]
		# Die Klinik ist der einzige Ort der Stadt OHNE Neon. Leuchtkanten, Bildschirme und Anzeigen kommen
		# alle aus dieser einen Farbe – es reicht, sie hier durch ein kaltes Weiß zu ersetzen.
		if use_key == "klinik":
			neon = Color(0.82, 0.92, 1.0)
		var dark_tone := contrast_tone(floor_color, 0.5)
		var glow := Config.INTERIOR_WALL_GLOW
		## Hervorhebungsfarbe der Bildschirme: die GEGENFARBE des Neons dieser Etage. Auf einem cyanen Schirm
		## sind die Balkenspitzen bernsteinfarben, auf einem magentafarbenen türkis – die einzige Stelle im
		## Innenraum, an der zwei Farben aufeinandertreffen, ohne dass ein zweites Material nötig wäre.
		var screen_accent := Color(1.0, 0.76, 0.32) if neon.b >= neon.r else Color(0.45, 0.92, 1.0)
		## BODEN (shaders/interior_floor.gdshader, siehe _floor_material): Der Stil folgt der bisherigen Texturart,
		## damit die Lane-Quads (weiter materials.surface mit floor_tex, 0,5-m-Fliesen ab Weltursprung) dasselbe
		## Fugengitter zeigen wie der Shader darunter. Die WIRKSAMEN Rauheits- und Metallwerte (nach
		## INTERIOR_GLOSSY_FLOOR) gehen in beide Pfade und in den Cache-Schlüssel. Ist eine der beiden
		## Innenraum-Schalter aus, bleibt der alte Texturpfad (materials.surface) vollständig erhalten.
		var floor_rough_used := floor_rough if Config.INTERIOR_GLOSSY_FLOOR else 0.45
		var floor_metal_used := floor_metal if Config.INTERIOR_GLOSSY_FLOOR else 0.05
		var floor_style := 0
		if floor_tex == ProceduralTextures.SURFACE_WOOD:
			floor_style = 1
		elif floor_tex == ProceduralTextures.SURFACE_CONCRETE:
			floor_style = 2
		elif floor_tex == ProceduralTextures.SURFACE_CARPET:
			floor_style = 3
		var floor_mat: Material
		if Config.INTERIOR_TEXTURES and Config.INTERIOR_MATERIALS:
			floor_mat = _floor_material(use_key, floor_color, floor_rough_used, floor_metal_used, floor_style,
				use_key == "klinik", use_key == "server")
		else:
			floor_mat = materials.surface(floor_color, floor_rough_used, floor_metal_used, floor_tex)
		palette = {
			"neon_color": neon,
			"wall": materials.surface(wall_color, 0.85, 0.0, ProceduralTextures.SURFACE_PANEL,
				Config.INTERIOR_TEXTURE_SCALE, glow),
			"edge": materials.emissive(neon, EDGE_ENERGY),
			## Deckkante der TRENNWÄNDE: hell, aber nicht leuchtend. Sie hält den Grundriss von oben lesbar,
			## ohne dass jede Wandkrone eine Neonleiste ist (siehe EDGE_ENERGY).
			"cap": materials.interior(wall_color.lightened(0.34), 0.7, 0.0, glow),
			"floor": floor_mat,
			## Bodenfarbe als Wert daneben: der Zonenplaner (interior_zones._patch_material) braucht die Helligkeit
			## des Bodens, und ein ShaderMaterial hat keine albedo_color.
			"floor_color": floor_color,
			## BODENZONEN (siehe _add_floor_zones): Laufweg als hellere/dunklere Bahn im Bodenton,
			## Warnstreifen diagonal in Ocker/Schwarz, Schmutzfahne vor der Tür.
			"lane": materials.surface(contrast_tone(floor_color, 0.20), 0.7, 0.0, floor_tex,
				Config.INTERIOR_TEXTURE_SCALE),
			## Riffelblech statt Gelb-Schwarz für Keller und Durchgänge (Nutzer 2026-10-25: „warum Keller so auch nen gelb-schwarzen Rand?“)
			"tread": materials.surface(Color(0.15, 0.15, 0.17), 0.8, 0.0, ProceduralTextures.SURFACE_STRIPE, 0.55),
			"hazard": materials.surface(Color(0.62, 0.46, 0.10), 0.8, 0.0,
				ProceduralTextures.SURFACE_STRIPE, 0.55),
			"grime": materials.surface(floor_color.darkened(0.42), 0.95, 0.0,
				ProceduralTextures.SURFACE_SCUFF, 0.22),
			"wood": materials.interior(Color(0.44, 0.33, 0.22), 0.7, 0.1),
			"dark": materials.interior(dark_tone, 0.6, 0.2),
			"pale": materials.interior(Color(0.62, 0.62, 0.68), 0.6, 0.1),
			"white": materials.interior(Color(0.74, 0.74, 0.78), 0.7, 0.0),
			"metal": materials.interior(Color(0.40, 0.42, 0.48), 0.4, 0.6),
			"fabric": materials.interior(Color(0.48, 0.14, 0.22), 0.9, 0.0),
			"rug": materials.surface(Color(0.36, 0.18, 0.16), 0.95, 0.0, ProceduralTextures.SURFACE_CARPET, 1.0),
			## Zimmerpflanzen: Laub-Shader statt glatter Kugel (drinnen ohne Wind, feineres Büschelmaß).
			"plant": materials.foliage(Color(0.17, 0.42, 0.22), 0.0, 0.0, 0.0, 7.0),
			"crate": materials.interior(Color(0.44, 0.34, 0.20), 0.8, 0.0),
			## LEUCHTENDES. Alle Energien lagen über der Glow-Schwelle 1,6 und blühten – Monitore und Automaten
			## waren reinweiße Rechtecke mit Hof. Jetzt bleiben Flächen darunter; nur echte Leuchtschriften,
			## Serverschlitze und Tanzkacheln dürfen darüber.
			## BILDSCHIRME (shaders/interior_screen.gdshader, Config.INTERIOR_SCREENS): Jeder Monitor war eine
			## glatte Leuchtfläche – ein totes Rechteck. Vier Inhalte, damit nicht jeder Schirm derselbe ist:
			## Balken am Arbeitsplatz, Kurve an Geräten, Textzeilen an Tafeln, Vollbild auf Monitorwänden.
			## Das Eigenleuchten 1,1 hält die Grundfläche unter der Glow-Schwelle 1,6; nur die hellsten
			## Blöcke gehen kurz darüber und blühen als Glanzlicht auf.
			"screen": materials.screen(neon.lerp(Color.WHITE, 0.25), screen_accent, 0, 1.1, 0.0),
			"screen_wave": materials.screen(neon.lerp(Color.WHITE, 0.2), screen_accent, 1, 1.1, 0.13),
			"screen_text": materials.screen(neon.lerp(Color.WHITE, 0.3), screen_accent, 2, 1.0, 0.38),
			"screen_wall": materials.screen(neon.lerp(Color.WHITE, 0.15), screen_accent, 3, 0.95, 0.63),
			"neon": materials.emissive(neon, 2.2),
			"warm": materials.emissive(Color(1.0, 0.75, 0.45), 1.5),
			## DIODEN (shaders/status_led.gdshader): Dauerlicht, Pulsen oder Blitzen je Diode – siehe dort,
			## warum das ohne ein zweites Material geht. 5 cm groß, also 1 bis 3 Bildpunkte: Die Energie darf
			## über der Bloom-Schwelle 1,6 liegen, der Glow macht daraus erst den sichtbaren Funken.
			"led_green": materials.led(Color(0.2, 1.0, 0.45), 1.8),
			"led_amber": materials.led(Color(1.0, 0.55, 0.1), 1.8),
			"tank": materials.emissive(neon, 1.3),
			"pipe": materials.interior(Color(0.50, 0.33, 0.18), 0.4, 0.7),
			"grid": materials.emissive(Color(0.2, 0.9, 0.7), 0.8),
			"glass": materials.emissive(Color(0.6, 0.9, 1.0), 1.1),
			"dance_a": materials.emissive(neon, 1.5),
			"dance_b": materials.emissive(Config.NEON_COLORS[0], 1.5),
			"fridge": materials.emissive(Color(0.55, 0.85, 1.0), 1.5),
			## Waren: vorher reine Primärfarben (Rot/Blau/Gelb bei Sättigung 0,7) – aus 20 m eine Lego-Kiste.
			## Jetzt Weinrot, Navy und Ocker: dieselbe Unterscheidbarkeit, aber Nachbarn der Palette.
			"goods_a": materials.interior(Color(0.42, 0.12, 0.16), 0.7, 0.0),
			"goods_b": materials.interior(Color(0.14, 0.20, 0.46), 0.7, 0.0),
			"goods_c": materials.interior(Color(0.46, 0.34, 0.14), 0.7, 0.0),
			## Klinik und Serverhalle. "cold" ist eine große Leuchtfläche (Deckenfeld, Monitorwand) und bleibt
			## deshalb unter der Glow-Schwelle 1,6; "slit" ist eine 20-cm-Leiste und darf hell sein.
			"cold": materials.emissive(Color(0.85, 0.93, 1.0), 1.3),
			"mint": materials.interior(Color(0.38, 0.56, 0.54), 0.9, 0.0),
			"slit": materials.emissive(Color(0.35, 0.85, 1.0), 2.0),
			## Ergänzungen der dichten Einrichtung: "linen" für Matratzen und Wohnsofas (weicher als "white"),
			## "velvet" für Club-Polster (violett statt des Bar-Weinrots), "dance_c" die gedimmte Kachel.
			"linen": materials.interior(Color(0.70, 0.66, 0.56), 0.9, 0.0),
			"velvet": materials.interior(Color(0.34, 0.10, 0.30), 0.9, 0.0),
			"dance_c": materials.emissive(neon, 1.0),
		}
		## WAS BRENNT, steht im Material (siehe burnable): Holz und Kisten (Regale, Paletten, Kartons),
		## Leinen, Stoff und Samt (Matratzen, Sofas, Polster), Teppich und Pflanzen. Metall, Glas, Beton,
		## Bildschirme und alles Leuchtende fehlen mit Absicht – ein Serverschrank fängt kein Feuer, und
		## eine Etage, in der ALLES brennt, reißt den Feuer-Deckel von combat/props.gd beim ersten Wurf.
		## "pale" und "white" fehlen ebenso: Sie tragen Bettgestelle wie Blechschränke.
		## KEIN rng-Wurf hier – ein einziger würde jede Etage der Stadt neu einrichten.
		burnable = {
			palette["wood"]: true,
			palette["crate"]: true,
			palette["linen"]: true,
			palette["fabric"]: true,
			palette["velvet"]: true,
			palette["rug"]: true,
			palette["plant"]: true,
		}


	## KELLER (nach pick_palette, KEIN Wurf): Leuchtfarben, Anstriche und Pfützen für Knochen, Technik und Abschluss – für
	## jede Kellernutzung. Jeder Keller außer der Klinik bekommt dazu den hellen Estrich mit Markierungen (eigenes Bodenmaterial
	## "cellar", ein ShaderMaterial je Bodenart für alle Keller der Stadt, siehe _floor_material; der Serverraum behält seinen
	## Doppelboden, nur hell), Betontrennwände und helle Wandkronen (siehe CELLAR_FLOOR). Alles aus den Caches.
	func cellar_palette() -> void:
		palette["sodium"] = materials.emissive(CELLAR_SODIUM, CELLAR_GLOW)
		palette["teal"] = materials.emissive(CELLAR_TEAL, CELLAR_GLOW)
		palette["puddle"] = materials.interior(CELLAR_PUDDLE, 0.05, 0.5)
		palette["yellow"] = materials.interior(Color(0.8, 0.62, 0.1), 0.7, 0.1)    # Warnanstrich, Schilder
		palette["red"] = materials.interior(Color(0.58, 0.1, 0.08), 0.6, 0.2)      # Ventilräder, Feuerlöscher
		palette["petrol"] = materials.interior(Color(0.16, 0.33, 0.33), 0.55, 0.35) # lackierte Leitung
		palette["cabinet"] = materials.interior(Color(0.33, 0.36, 0.34), 0.55, 0.45) # Schaltschrank
		if use_key == "klinik":
			return
		var glow := Config.INTERIOR_WALL_GLOW
		palette["floor_color"] = CELLAR_FLOOR
		if Config.INTERIOR_TEXTURES and Config.INTERIOR_MATERIALS:
			palette["floor"] = _floor_material("cellar", CELLAR_FLOOR, 0.85, 0.0, 2, false, use_key == "server", true)
		else:
			palette["floor"] = materials.surface(CELLAR_FLOOR, 0.85, 0.0, ProceduralTextures.SURFACE_CONCRETE)
		palette["wall"] = materials.surface(CELLAR_WALL, 0.9, 0.0, ProceduralTextures.SURFACE_CONCRETE,
			Config.INTERIOR_TEXTURE_SCALE, glow)
		palette["cap"] = materials.interior(CELLAR_CAP, 0.6, 0.0, CELLAR_CAP_GLOW)
		palette["lane"] = materials.surface(contrast_tone(CELLAR_FLOOR, 0.2), 0.85, 0.0, ProceduralTextures.SURFACE_CONCRETE,
			Config.INTERIOR_TEXTURE_SCALE)
		palette["grime"] = materials.surface(CELLAR_FLOOR.darkened(0.5), 0.95, 0.0, ProceduralTextures.SURFACE_SCUFF, 0.22)


	## Fester Wurf aus einer Stelle im Grundriss, 0 bis 1. Er ersetzt rng überall dort, wo ein Wurf NACH der
	## Einrichtung dazukommt (Möbel-Jitter, Bodenzonen): Ein zusätzlicher rng-Aufruf würde alle folgenden
	## Würfe dieser Etage verschieben und damit jede Etage der Stadt neu einrichten.
	static func _spot_hash(at: Vector2, salt: float) -> float:
		var v := sin(at.x * 12.9898 + at.y * 78.233 + salt) * 43758.5453
		return v - floorf(v)   # GDScript kennt kein fract()


	## Ton, der sich garantiert vom Boden abhebt: auf hellem Boden dunkler, auf dunklem heller. Ein absolut
	## dunkles Möbel verschwand auf dem fast schwarzen Boden von Club und Serverhalle.
	static func contrast_tone(base: Color, amount: float) -> Color:
		return base.darkened(amount) if base.get_luminance() > 0.33 else base.lightened(amount)


	## BODENMATERIALIEN (shaders/interior_floor.gdshader): ein ShaderMaterial je Nutzung, stadtweit geteilt – wie
	## die Caches der MaterialLibrary, nur hier, weil die Bibliothek diesen Shader nicht kennt. Der Schlüssel
	## führt ALLE Werte (Nutzung, Farbe, Rauheit, Metall, Stil, Leitlinie, Doppelboden): Nach dem Einlagern wird
	## nie wieder ein Uniform gesetzt, zwei Nutzungen dürfen sich also nur bei völlig gleichen Werten ein
	## Material teilen. Die Variation je Etage (Plattenmaß, Türpunkt) kommt über Instanz-Parameter
	## (_build_shell), das Fleckenbild je Haus aus MODEL_MATRIX im Shader – kein duplicate(), kein rng-Wurf.
	## static: überlebt einen Neubau der Stadt – harmlos, es sind Ressourcen ohne Bezug zur MaterialLibrary.
	static var _floor_cache := {}

	## Leitlinie der Klinik: das "mint" ihrer Palette, aufgehellt – die Klinik ist absichtlich der einzige Ort
	## ohne Neon, aber das Palettenmint (0.38, 0.56, 0.54) ging mit Emission 0,5 in der Palette unter
	## (Sichtprüfung Runde 1). Mit Emission 0,8 im Shader leuchtet die Linie mit höchstens 0,66, weit unter
	## der Glow-Schwelle 1,6.
	const FLOOR_GUIDE_COLOR := Color(0.50, 0.82, 0.78)

	## markings = KELLER: Warnstreifen am Wandfuß und gelbe Sicherheitslinie entlang der Plattenränder (siehe CELLAR_FLOOR).
	static func _floor_material(use_key: String, color: Color, rough: float, metal: float, style: int,
			guide: bool, raised: bool, markings := false) -> ShaderMaterial:
		var key := "%s|%s|%.2f|%.2f|%d|%d|%d|%d" % [use_key, color, rough, metal, style, int(guide), int(raised), int(markings)]
		if _floor_cache.has(key):
			return _floor_cache[key]
		var mat := ShaderMaterial.new()
		mat.shader = FLOOR_SHADER
		mat.set_shader_parameter("base_color", color)
		mat.set_shader_parameter("roughness_base", rough)
		mat.set_shader_parameter("metallic_base", metal)
		mat.set_shader_parameter("style", style)
		mat.set_shader_parameter("guide", guide)
		mat.set_shader_parameter("guide_color", FLOOR_GUIDE_COLOR)
		mat.set_shader_parameter("grime_amount", Config.INTERIOR_GRIME)   # Verfall (2026-11-30)
		mat.set_shader_parameter("raised", raised)
		mat.set_shader_parameter("markings", markings)
		_floor_cache[key] = mat
		return mat


	## Mesh ohne Drehung in lokalen Koordinaten der Etage (Boden, Wände).
	func add(mesh: Mesh, mat: Material, pos: Vector3, casts_shadow := false) -> MeshInstance3D:
		var node := MeshFactory.instance(mesh, mat, pos, casts_shadow)
		root.add_child(node)
		meshes += 1
		return node


	## Halbhohes Wandstück mit heller Oberkante (Schnittkante, damit man von oben hineinsieht).
	## glowing = Leuchtkante (Außenwand, Fensterfront); sonst die matte helle Deckkante der Trennwände.
	## Die Wand WIRFT SCHATTEN: Vorher warf im Innenraum kein einziges Teil einen, und die Schatten-Strahler
	## der Etage fanden nichts zum Werfen.
	## inward = Richtung in den Raum hinein (Außenwände: -Normale). Die Leiste sitzt an der RAUMSEITE der
	## Wandkrone, nicht in ihrer Mitte: Mittig eingesetzt kreuzten sich zwei Leisten über Eck nur, und an der
	## Außenseite der Kurve blieb eine Kerbe stehen; eine Trennwand endete 8 cm vor der Leiste der Außenwand,
	## auf die sie stößt. An der Raumseite laufen alle Leisten auf derselben Linie zusammen: Die Ecke wird ein
	## sauberer rechter Winkel, und jede Trennwand stößt an.
	func wall_piece(seg_size: Vector3, pos: Vector3, glowing := true, inward := Vector3.ZERO) -> void:
		var wall := add(MeshFactory.box(seg_size), palette["wall"],
			pos + Vector3(0.0, CUTAWAY_WALL_HEIGHT / 2.0, 0.0), true)
		wall.name = "Wall"
		var edge := add(MeshFactory.box(edge_box(seg_size, glowing)), palette["edge"] if glowing else palette["cap"],
			pos + inward * edge_inset() + Vector3(0.0, CUTAWAY_WALL_HEIGHT + 0.025, 0.0))
		edge.name = "Edge"
		# GESIMS: eine Lippe unter der Leuchtleiste, die in den Raum ragt (siehe SOFFIT_HEIGHT). Nur an den
		# AUSSENWÄNDEN – nur die wissen über inward, wo der Raum ist; eine Trennwand hat auf beiden Seiten
		# einen, und zwei Lippen auf einer 30 cm dicken Wand wären ein Kasten.
		if Config.INTERIOR_SOFFIT and inward != Vector3.ZERO:
			var depth := Config.INTERIOR_SOFFIT_DEPTH
			# Wie die Leiste an der Ecke gekürzt (siehe edge_box): zwei Gesimse einer Gebäudeecke stoßen an
			# der INNENkante aneinander, mit voller Länge schössen sie übereinander hinaus.
			var cut := 2.0 * (Config.WALL_THICKNESS + depth)
			var lip := Vector3(seg_size.x, SOFFIT_HEIGHT, seg_size.z)
			if seg_size.x < seg_size.z:
				lip.x = depth
				lip.z = maxf(lip.z - cut, 0.1)
			else:
				lip.z = depth
				lip.x = maxf(lip.x - cut, 0.1)
			var ledge := add(MeshFactory.box(lip), palette["cap"],
				pos + inward * (Config.WALL_THICKNESS + depth) / 2.0
				+ Vector3(0.0, CUTAWAY_WALL_HEIGHT - SOFFIT_HEIGHT / 2.0 - 0.06, 0.0), true)
			ledge.name = "Soffit"


	## Um so viel ist die Leiste schmaler als die Wand – und um so viel muss sie an einer Ecke KÜRZER sein.
	static func edge_mitre() -> float:
		return Config.WALL_THICKNESS - EDGE_WIDTH


	## Versatz der Leiste von der Wandmitte zur Raumseite (siehe wall_piece).
	static func edge_inset() -> float:
		return edge_mitre() / 2.0


	## Maß der Kantenleiste auf einem Wandstück: entlang der Wand die volle Länge, QUER dazu nur EDGE_WIDTH
	## (siehe dort). Welche der beiden Achsen die Wanddicke ist, hängt an der Ausrichtung des Stücks.
	## GEHRUNG an den Gebäudeecken: Zwei Außenwände überlappen sich dort über die volle Wanddicke. Eine Leiste
	## über die ganze Wandlänge schoss deshalb über die Leiste der Nachbarwand HINAUS – die Ecke war ein Kreuz
	## mit zwei Stummeln statt eines sauberen Winkels. Jede Außenwand-Leiste endet jetzt an beiden Enden
	## edge_mitre() früher, also genau an der Innenkante der Nachbarleiste.
	## TRENNWÄNDE (glowing = false) bleiben auf voller Länge: Sie enden an der Innenfläche der Außenwand und
	## stoßen damit genau an deren Leiste.
	static func edge_box(seg_size: Vector3, glowing := true) -> Vector3:
		var cut := 2.0 * edge_mitre() if glowing else 0.0
		var slim := Vector3(seg_size.x + 0.02, 0.05, seg_size.z + 0.02)
		if seg_size.x < seg_size.z:
			slim.x = minf(seg_size.x, EDGE_WIDTH)
			slim.z = maxf(slim.z - cut, 0.06)
		else:
			slim.z = minf(seg_size.z, EDGE_WIDTH)
			slim.x = maxf(slim.x - cut, 0.06)
		return slim


	## Mesh in einen Stellplatz setzen: local = (entlang, Höhe, zur Wand). lying = Zylinder liegt entlang
	## der Wand (Rohre). Möbel werfen keine Schatten.
	## Alle Meshes EINES Stellplatzes hängen unter einem gemeinsamen Knoten (piece_node) am Ort des Stellplatzes,
	## gedreht wie der Stellplatz: lokal +X entlang der Wand, +Z zur Wand – dieselbe Zuordnung, die vorher jedes
	## Mesh einzeln bekam. So kippt beim Umrennen oder Zerschießen das ganze Stück mit allem, was darauf steht.
	## ghost = Hologramm, Lichtkegel, Projektion: gehört zum Stück (fällt mit ihm), hebt aber seine Oberkante
	## nicht – combat/props.gd baut den Kollisionsquader bis "top", und ein Lichtkegel soll keine Kugel aufhalten.
	func put(mesh: Mesh, mat: Material, spot: Dictionary, local: Vector3, lying := false, ghost := false) -> MeshInstance3D:
		var piece := piece_node(spot)
		var aabb := mesh.get_aabb()
		var reach := aabb.size.x / 2.0 if lying else aabb.end.y
		# SCHATTEN: Bis 2026-09-23 warf kein einziges Möbel einen – Schreibtische, Regale und Betten standen
		# wie aufgeklebt auf dem Boden, und die ein bis zwei Schatten-Strahler je Etage fanden nur Figuren.
		# Jetzt werfen die großen Stücke Schatten (Config.INTERIOR_SHADOW_MIN), der Kleinkram darauf nicht:
		# Man sähe seinen Schatten aus 12–35 m nicht, die Schattenkarte zahlte ihn trotzdem.
		var node := MeshFactory.instance(mesh, mat, local, not ghost and reach >= Config.INTERIOR_SHADOW_MIN)
		if lying:
			node.rotation.z = PI / 2.0
		piece.add_child(node)
		meshes += 1
		if not ghost:
			var top := local.y + reach
			if top > ceiling:
				top = _under_ceiling(node, aabb, local, lying)
			spot["top"] = maxf(float(spot.get("top", 0.0)), top)
		# BRENNBAR, sobald EIN Mesh des Stücks ein brennbares Material trägt (siehe burnable): Das Bett
		# brennt wegen Matratze und Decke, der Serverschrank daneben bleibt kalt. Das kostet einen
		# Wörterbuch-Zugriff je Mesh (bis 1650 je Etage) und keinen einzigen Wurf – die Einrichtung der
		# Stadt bleibt damit Zeile für Zeile dieselbe. Ein Hologramm (ghost) kann nicht brennen: Es trägt
		# immer ein Emissionsmaterial, und keines davon steht in burnable.
		if burnable.has(mat):
			spot["burn"] = true
		return node


	## KELLERDECKE (ceiling, nur Kellerebenen): Ein festes Teil, das über die Decke ragte, stünde im Keller darüber bzw. stäche
	## durch die Straße – und sein Kollisionsquader (combat/props.gd baut bis "top") mit ihm. Die Vignetten halten sich schon an
	## 2,9 m, der Baukasten nicht überall (Traverse der großen Tanzfläche 3,05 m). Deshalb hier, für alles: Liegt die Unterkante
	## tief genug, wird das Teil gestaucht (nur die Instanz – das geteilte Mesh bleibt unberührt), sonst nur heruntergesetzt.
	## Liefert die neue Oberkante.
	func _under_ceiling(node: MeshInstance3D, aabb: AABB, local: Vector3, lying: bool) -> float:
		if lying:
			node.position.y = ceiling - aabb.size.x / 2.0
			return ceiling
		var bottom := local.y + aabb.position.y
		if bottom < ceiling - CELLAR_SQUASH_MIN:
			var squash := (ceiling - bottom) / maxf(aabb.size.y, 0.01)
			node.scale.y = squash
			node.position.y = bottom - aabb.position.y * squash
		else:
			node.position.y = ceiling - aabb.end.y
		return ceiling


	## Gemeinsamer Knoten eines Stellplatzes (siehe put), beim ersten Aufruf angelegt und in pieces eingetragen.
	func piece_node(spot: Dictionary) -> Node3D:
		var existing: Variant = spot.get("node")
		if existing is Node3D and is_instance_valid(existing):
			return existing
		var n: Vector2 = spot["n"]
		var origin: Vector2 = spot["pos"]
		var node := Node3D.new()
		node.name = "Piece"
		node.position = Vector3(origin.x, 0.0, origin.y)
		node.rotation.y = atan2(n.x, n.y)
		# JITTER (Config.INTERIOR_FURNITURE_JITTER): Bis hierher stand jedes Möbel exakt achsparallel auf dem
		# Raster – eine Etage las sich als Tabelle. Zwei Grad Drehung und sechs Zentimeter Versatz nehmen das,
		# ohne dass etwas in einer Wand steckt.
		# KEIN rng HIER: Die Würfe kommen aus dem Standort. Jeder rng-Aufruf mehr würde die Reihenfolge aller
		# folgenden Würfe dieser Etage verschieben und damit die ganze Einrichtung umstellen.
		if Config.INTERIOR_FURNITURE_JITTER:
			node.rotation.y += (_spot_hash(origin, 0.0) - 0.5) * 2.0 * Config.INTERIOR_FURNITURE_YAW
			# Versatz NUR ENTLANG der Wand, plus zwei Zentimeter von ihr weg: Ein Versatz zur Wand hin
			# schöbe das Regal hinein (WALL_GAP ist nur 4 cm), und die Drehung frisst davon schon etwas.
			var tangent := Vector2(n.y, -n.x)
			var shift := tangent * (_spot_hash(origin, 17.3) - 0.5) * 2.0 * Config.INTERIOR_FURNITURE_SHIFT \
				+ n * 0.02
			node.position += Vector3(shift.x, 0.0, shift.y)
		root.add_child(node)
		spot["node"] = node
		pieces.append(spot)
		return node


	## Echtes Licht (höchstens MAX_LIGHTS je Etage), ohne Schatten.
	## KELLER: nur Untergrund-Sichtebene und Figuren (CELLAR_LIGHT_MASK), höchstens CELLAR_LIGHT_RANGE weit und unter der
	## Decke – sonst schiene das Kellerlicht durch die Erde ins Erdgeschoss und auf den Gehweg.
	func light(color: Color, energy: float, light_range: float, at := Vector2.ZERO, height := LIGHT_HEIGHT) -> void:
		if lights >= MAX_LIGHTS:
			return
		lights += 1
		if cellar:
			var lamp := MeshFactory.omni_light(color, energy, minf(light_range, CELLAR_LIGHT_RANGE),
				Vector3(at.x, minf(height, CELLAR_LIGHT_Y), at.y))
			lamp.light_cull_mask = CELLAR_LIGHT_MASK
			root.add_child(lamp)
			return
		root.add_child(MeshFactory.omni_light(color, energy, light_range, Vector3(at.x, height, at.y)))


	## Deckenlicht über der Mitte der Zelle, Reichweite nach ihrer Größe – eine Lampe je Zelle, die zwei größten
	## Zellen zuerst (siehe MAX_LIGHTS). Der Aufrufer kann eine Zelle (dance = eigenes Farblicht) auslassen.
	func room_lights(color: Color, cells_sorted: Array[Rect2]) -> void:
		# Farbe und Helligkeit folgen dem Viertel, die Reichweite ist gedeckelt (siehe LIGHT_RANGE_MAX).
		var mood: Dictionary = DISTRICT_ROOM_LIGHT.get(district, {})
		var shown := color
		if not mood.is_empty():
			shown = color.lerp(mood["tint"], float(mood["mix"]))
		var energy := LIGHT_ENERGY * float(mood.get("energy", 1.0))
		for cell in cells_sorted:
			light(shown, energy, minf(cell.size.length() + LIGHT_RANGE_PAD, LIGHT_RANGE_MAX), cell.get_center())


	## Wie viele Möbel zusätzlich zur Grundausstattung in diese Zelle passen (siehe AREA_PER_ITEM).
	## Seit dem Umbau der Einrichtung nur noch für Aufrufer erhalten – die Einrichtung nutzt raster/wall_run/fit.
	func extra_for(cell: Rect2) -> int:
		var area := cell.get_area()
		if area <= BIG_ROOM_AREA:
			return clampi(int(area / AREA_PER_ITEM), 0, MAX_EXTRA)
		return clampi(MAX_EXTRA + int((area - BIG_ROOM_AREA) / AREA_PER_ITEM_BIG), MAX_EXTRA, MAX_EXTRA_BIG)


	## Stellfläche innerhalb der Zelle und frei von allem Gesperrten? Die Sperrflächen liegen zusätzlich in
	## einem 4-m-Raster (_buckets): geprüft werden nur die Rechtecke der Rasterfelder, die die Probe berührt.
	## Ohne das Raster wuchs jede Prüfung mit der Zahl schon gestellter Möbel – in einer 53-m-Halle mit 300
	## Stücken waren das 300 Schnitte je Rasterpunkt, und ein einziger fehlgeschlagener island()-Aufruf
	## kostete zweistellige Millisekunden.
	func is_free(cell: Rect2, rect: Rect2) -> bool:
		if not cell.grow(0.02).encloses(rect):
			return false
		if _indexed != blocked.size():
			seal_blocked()
		var probe := rect.grow(0.1)
		var x0 := floori(probe.position.x / BUCKET)
		var x1 := floori(probe.end.x / BUCKET)
		var z0 := floori(probe.position.y / BUCKET)
		var z1 := floori(probe.end.y / BUCKET)
		for bx in range(x0, x1 + 1):
			for bz in range(z0, z1 + 1):
				var bucket: Array = _buckets.get(Vector2i(bx, bz), [])
				for zone: Rect2 in bucket:
					if probe.intersects(zone):
						return false
		return true


	## Alle bisherigen Sperrflächen ins Raster eintragen (nach dem Füllen von blocked in build(); is_free ruft
	## es selbst nach, falls jemand direkt an blocked anhängt).
	func seal_blocked() -> void:
		_buckets.clear()
		for zone: Rect2 in blocked:
			_index(zone)
		_indexed = blocked.size()


	## Fläche VORÜBERGEHEND sperren (siehe _guard_lane) und alle so gesperrten wieder freigeben. Nach der Freigabe
	## wird das Raster neu aufgebaut und die Schätzung der freien Fläche verworfen (free_area rechnet sie beim
	## nächsten Aufruf aus blocked neu) – billig, weil zu diesem Zeitpunkt erst eine Handvoll Stücke steht.
	func guard(rect: Rect2) -> void:
		blocked.append(rect)
		_guards.append(rect)


	func unguard() -> void:
		if _guards.is_empty():
			return
		for rect in _guards:
			blocked.erase(rect)
		_guards.clear()
		_used.clear()
		seal_blocked()


	func _index(rect: Rect2) -> void:
		var x0 := floori(rect.position.x / BUCKET)
		var x1 := floori(rect.end.x / BUCKET)
		var z0 := floori(rect.position.y / BUCKET)
		var z1 := floori(rect.end.y / BUCKET)
		for bx in range(x0, x1 + 1):
			for bz in range(z0, z1 + 1):
				var key := Vector2i(bx, bz)
				if not _buckets.has(key):
					_buckets[key] = []
				_buckets[key].append(rect)


	## Noch freie Fläche der Zelle (oder Zone) in m², aus der belegten Fläche geschätzt: beim ersten Aufruf die
	## Schnitte aller Sperrflächen mit der Zelle, danach jede Belegung dazu. Damit brechen at_wall/island ab,
	## BEVOR sie eine volle Zelle absuchen – das war die teuerste Stelle des ganzen Baukastens.
	func free_area(cell: Rect2) -> float:
		if not _used.has(cell):
			var used := 0.0
			for zone: Rect2 in blocked:
				if zone.intersects(cell):
					used += zone.intersection(cell).get_area()
			_used[cell] = used
		return cell.get_area() - float(_used[cell])


	## Stellfläche prüfen und belegen; leeres Dictionary, wenn sie nicht frei ist.
	## at_wall = true markiert einen Stellplatz AN EINER WAND (siehe _back_panels). Die Richtung n zeigt
	## dort zur Wandfläche hin, nicht in den Raum.
	func _claim(cell: Rect2, center: Vector2, width: float, depth: float, n: Vector2,
			at_wall_spot := false) -> Dictionary:
		var rect := Geo.footprint(center, width, depth, n)
		if not is_free(cell, rect):
			return {}
		blocked.append(rect)
		_index(rect)
		_indexed += 1
		_used[cell] = float(_used.get(cell, 0.0)) + rect.get_area()
		return {"pos": center, "n": n, "rect": rect, "wall": at_wall_spot}


	## Wie viele Blöcke zu per_item Meshes noch ins Etagenbudget passen, höchstens wanted (siehe MESH_BUDGET).
	func fit(per_item: int, wanted: int) -> int:
		return clampi((budget - meshes) / maxi(per_item, 1), 0, wanted)


	## Seite, von der man die Etage betritt: Außentür, sonst die Wand des Aufzugs, sonst gewürfelt. Dort liegt
	## die Lobby einer offenen Halle, und von dort führt die Hauptgasse des Zonenplaners hinein.
	func entry_side() -> Vector2:
		if door_cell.has_area():
			return door_n
		if lift_n != Vector2.ZERO:
			return lift_n
		return SIDES_2D[rng.randi() % SIDES_2D.size()]


	## Flur? Eine Zelle, die genau CORRIDOR_WIDTH schmal und mindestens doppelt so lang ist. Dort dürfen nur
	## flache Wandmöbel stehen: Der Navigationsstreifen des Flurs ist 1,6 m breit, ein Bett darin ein Riegel.
	func is_corridor(cell: Rect2) -> bool:
		var short := minf(cell.size.x, cell.size.y)
		return short <= CORRIDOR_WIDTH + 0.05 and maxf(cell.size.x, cell.size.y) >= 2.0 * short


	## Zelle OHNE Wand in einen Streifen der Tiefe depth an der Seite n und den Rest teilen (Zonen einer Halle:
	## Lobby vor der Tür, Lager an der Rückwand). [Streifen, Rest]; der Rest ist leer, wenn danach keine
	## MIN_ROOM_SPAN mehr bliebe – dann bleibt die Zelle ungeteilt (Streifen = Zelle).
	func slice(cell: Rect2, n: Vector2, depth: float) -> Array[Rect2]:
		var result: Array[Rect2] = [cell, Rect2()]
		var axis := 0 if n.x != 0.0 else 1
		if cell.size[axis] < depth + MIN_ROOM_SPAN:
			return result
		var front := cell
		var rest := cell
		if n[axis] > 0.0:
			front.position = Geo.with(front.position, axis, cell.end[axis] - depth)
			front.size = Geo.with(front.size, axis, depth)
			rest.size = Geo.with(rest.size, axis, cell.size[axis] - depth)
		else:
			front.size = Geo.with(front.size, axis, depth)
			rest.position = Geo.with(rest.position, axis, cell.position[axis] + depth)
			rest.size = Geo.with(rest.size, axis, cell.size[axis] - depth)
		result[0] = front
		result[1] = rest
		return result


	## Seiten einer Zone, die auf einer ECHTEN Wand liegen (Kante der umschließenden Zelle). Wandmöbel einer
	## Zone gehören nur dorthin – ein Regal mit dem Rücken zur Lobby stünde sonst frei im Raum.
	func outer_sides(zone: Rect2) -> Array:
		var host := zone
		for cell in cells:
			if cell.grow(0.02).encloses(zone):
				host = cell
				break
		var result: Array = []
		for n: Vector2 in SIDES_2D:
			var axis := 0 if n.x != 0.0 else 1
			var edge := zone.end[axis] if n[axis] > 0.0 else zone.position[axis]
			var host_edge := host.end[axis] if n[axis] > 0.0 else host.position[axis]
			if absf(edge - host_edge) < 0.02:
				result.append(n)
		if result.is_empty():
			result.assign(SIDES_2D)
		return result


	## Stellplatz an einer Wand der Zelle: width entlang der Wand, depth in den Raum hinein. Erst PLACE_TRIES
	## zufällige Lagen (Varianz), dann ein 0,5-m-Raster über die Seiten – ein großes Möbel scheitert so nicht
	## an Würfelpech, wenn Platz da ist. sides = erlaubte Wandseiten (leer = alle vier). Leeres Dictionary,
	## wenn nirgends Platz ist – und sofort, wenn die freie Fläche der Zelle nicht mehr reicht.
	func at_wall(cell: Rect2, width: float, depth: float, sides: Array = []) -> Dictionary:
		if meshes >= budget or free_area(cell) < width * depth:
			return {}
		var dirs: Array = sides if not sides.is_empty() else SIDES_2D
		for i in PLACE_TRIES:
			var n: Vector2 = dirs[rng.randi() % dirs.size()]
			var along := 1 if n.x != 0.0 else 0
			var lo := cell.position[along] + width / 2.0
			var hi := cell.end[along] - width / 2.0
			if hi < lo:
				continue
			var spot := _claim(cell, _wall_center(cell, n, rng.randf_range(lo, hi), depth), width, depth, n, true)
			if not spot.is_empty():
				return spot
		var start := rng.randi() % dirs.size()
		for k in dirs.size():
			var n: Vector2 = dirs[(start + k) % dirs.size()]
			var along := 1 if n.x != 0.0 else 0
			var lo := cell.position[along] + width / 2.0
			var hi := cell.end[along] - width / 2.0
			# Höchstens rund 24 Rasterpunkte je Wand: An einer 52-m-Wand wären es sonst 104, und eine
			# vergebliche Suche über vier Wände kostete 1,2 ms – bei zehn Fehlversuchen je Halle 12 ms.
			var step := maxf(0.5, snappedf((hi - lo) / 24.0, 0.5))
			var a := lo
			while a <= hi:
				var spot := _claim(cell, _wall_center(cell, n, a, depth), width, depth, n, true)
				if not spot.is_empty():
					return spot
				if a >= hi:
					break
				a = minf(a + step, hi)
		return {}


	## Stellplätze dicht an dicht entlang EINER Wand der Zelle (Spinde, Regale, Betten, Nischen): Rückseite
	## zur Wand n, width entlang, depth in den Raum, gap Luft dazwischen, höchstens limit. Kein Suchlauf –
	## geprüft werden nur die Rasterpunkte der Reihe, mittig auf die Wand gesetzt.
	func wall_run(cell: Rect2, width: float, depth: float, n: Vector2, gap: float, limit: int) -> Array[Dictionary]:
		var spots: Array[Dictionary] = []
		if limit <= 0:
			return spots
		var along := 1 if n.x != 0.0 else 0
		var lo := cell.position[along] + width / 2.0 + 0.2
		var hi := cell.end[along] - width / 2.0 - 0.2
		if hi < lo:
			return spots
		var pitch := width + gap
		var count := int((hi - lo) / pitch) + 1
		var start := lo + ((hi - lo) - (count - 1) * pitch) / 2.0
		for i in count:
			if spots.size() >= limit:
				break
			var spot := _claim(cell, _wall_center(cell, n, start + i * pitch, depth), width, depth, n)
			if not spot.is_empty():
				spots.append(spot)
		return spots


	## REIHENRASTER: so viele freistehende Stellplätze width x depth (Rückseite in Richtung facing), wie in die
	## Zelle passen – in Reihen quer zu facing, gap.x Luft in der Reihe, gap.y zwischen den Reihen, mittig in
	## der Zelle, höchstens limit. Jeder Platz wird wie bei island() nur belegt, wenn er frei ist (Aufzug,
	## Türvorplätze und Wandmöbel bleiben ausgespart). Kein Suchlauf über die Zelle: geprüft werden genau die
	## Rasterpunkte, deshalb bleibt das auch in einer 2800-m²-Halle bei ein paar hundert Prüfungen.
	func raster(cell: Rect2, width: float, depth: float, facing: Vector2, gap: Vector2, limit: int) -> Array[Dictionary]:
		var spots: Array[Dictionary] = []
		if limit <= 0:
			return spots
		var span := Vector2(depth, width) if facing.x != 0.0 else Vector2(width, depth)
		var step := span + (Vector2(gap.y, gap.x) if facing.x != 0.0 else gap)
		var lo := cell.position + span / 2.0 + Vector2(0.4, 0.4)
		var hi := cell.end - span / 2.0 - Vector2(0.4, 0.4)
		if hi.x < lo.x or hi.y < lo.y:
			return spots
		var nx := int((hi.x - lo.x) / step.x) + 1
		var nz := int((hi.y - lo.y) / step.y) + 1
		var origin := lo + ((hi - lo) - Vector2(nx - 1, nz - 1) * step) / 2.0
		for iz in nz:
			for ix in nx:
				if spots.size() >= limit:
					return spots
				var spot := _claim(cell, origin + Vector2(ix, iz) * step, width, depth, facing)
				if not spot.is_empty():
					spots.append(spot)
		return spots


	## Mitte einer Stellfläche, die an der Wand in Richtung n anliegt (a = Lage entlang der Wand).
	func _wall_center(cell: Rect2, n: Vector2, a: float, depth: float) -> Vector2:
		var along := 1 if n.x != 0.0 else 0
		var across := 1 - along
		var face := cell.end[across] if n[across] > 0.0 else cell.position[across]
		var center := Geo.with(Vector2.ZERO, along, a)
		return Geo.with(center, across, face - n[across] * depth / 2.0)


	## Freistehender Stellplatz irgendwo in der Zelle; facing = feste Rückseitenrichtung, sonst gewürfelt.
	## Wie at_wall: erst zufällig, dann im Raster – aber mit HÖCHSTENS rund 8 x 8 Rasterpunkten und nur in
	## EINER Richtung (Schrittweite wächst mit der Zelle). Ein 0,5-m-Raster über eine 50-m-Halle wären 10.000
	## Punkte je Richtung; gemessen kosteten 60 vergebliche Suchen in einer vollen 53-m-Verkaufshalle 10 ms.
	## Wenn im groben Raster nichts mehr passt, passt auch sonst kaum etwas – und wenn doch, reicht es.
	func island(cell: Rect2, width: float, depth: float, facing := Vector2.ZERO) -> Dictionary:
		if meshes >= budget or free_area(cell) < width * depth:
			return {}
		var dirs: Array = [facing] if facing != Vector2.ZERO else SIDES_2D
		for i in PLACE_TRIES:
			var n: Vector2 = dirs[rng.randi() % dirs.size()]
			var lo := _island_low(cell, width, depth, n)
			var hi := _island_high(cell, width, depth, n)
			if hi.x < lo.x or hi.y < lo.y:
				continue
			var spot := _claim(cell, Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y)), width, depth, n)
			if not spot.is_empty():
				return spot
		var start := rng.randi() % dirs.size()
		for k in 1:
			var n: Vector2 = dirs[(start + k) % dirs.size()]
			var lo := _island_low(cell, width, depth, n)
			var hi := _island_high(cell, width, depth, n)
			if hi.x < lo.x or hi.y < lo.y:
				continue
			var step := maxf(0.5, snappedf(maxf(hi.x - lo.x, hi.y - lo.y) / 8.0, 0.5))
			var x := lo.x
			while x <= hi.x:
				var z := lo.y
				while z <= hi.y:
					var spot := _claim(cell, Vector2(x, z), width, depth, n)
					if not spot.is_empty():
						return spot
					if z >= hi.y:
						break
					z = minf(z + step, hi.y)
				if x >= hi.x:
					break
				x = minf(x + step, hi.x)
		return {}


	## Kleinste / größte Mitte eines freistehenden Möbels in der Zelle (0,4 m Rand zu den Wänden).
	func _island_low(cell: Rect2, width: float, depth: float, n: Vector2) -> Vector2:
		var span := Vector2(depth, width) if n.x != 0.0 else Vector2(width, depth)
		return cell.position + span / 2.0 + Vector2(0.4, 0.4)


	func _island_high(cell: Rect2, width: float, depth: float, n: Vector2) -> Vector2:
		var span := Vector2(depth, width) if n.x != 0.0 else Vector2(width, depth)
		return cell.end - span / 2.0 - Vector2(0.4, 0.4)


# ==============================================================================
#  RECHTECK-HELFER (x/z: Rect2.position = kleinste Ecke, .y steht für z)
# ==============================================================================

## Eigene Klasse, weil innere Klassen (Floor) die statischen Funktionen des Skripts selbst nicht sehen,
## wohl aber Geschwisterklassen.
class Geo:
	static func rect_of(center: Vector2, half: Vector2) -> Rect2:
		return Rect2(center - half, half * 2.0)


	static func desc(rect: Rect2) -> Dictionary:
		return {"center": rect.get_center(), "half": rect.size / 2.0}


	## Rechteck aus einem Schnittstellen-Dictionary oder Rect2 (connected/lift_reachable nehmen beides).
	static func as_rect(value: Variant) -> Rect2:
		if value is Rect2:
			return value
		var dict: Dictionary = value
		return rect_of(dict["center"], dict["half"])


	## Vector2 mit einer ersetzten Komponente (0 = x, 1 = z).
	static func with(v: Vector2, axis: int, value: float) -> Vector2:
		return Vector2(value, v.y) if axis == 0 else Vector2(v.x, value)


	## Stellfläche eines Möbels: width entlang der Wand, depth quer, n = Richtung zur Wand.
	static func footprint(center: Vector2, width: float, depth: float, n: Vector2) -> Rect2:
		var span := Vector2(depth, width) if n.x != 0.0 else Vector2(width, depth)
		return Rect2(center - span / 2.0, span)


	## Türnormale auf die dominante Achse in x/z gerundet (BACK, falls unbrauchbar).
	static func axis_normal(normal: Vector3) -> Vector2:
		if absf(normal.x) >= absf(normal.z) and normal.x != 0.0:
			return Vector2(signf(normal.x), 0.0)
		if normal.z != 0.0:
			return Vector2(0.0, signf(normal.z))
		return Vector2(0.0, 1.0)


	## Abstand der Mitte zur Innenfläche der Außenwand in Richtung n.
	static func half_extent(inner: Rect2, n: Vector2) -> float:
		return inner.size.x / 2.0 if n.x != 0.0 else inner.size.y / 2.0


	## Zelle, die den Punkt enthält (sonst die größte).
	static func cell_at(cells: Array[Rect2], point: Vector2) -> Rect2:
		for cell in cells:
			if cell.has_point(point):
				return cell
		var best := cells[0]
		for cell in cells:
			if cell.get_area() > best.get_area():
				best = cell
		return best
