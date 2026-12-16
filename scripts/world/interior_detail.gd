extends RefCounted
## interior_detail.gd – Detailpass für die EINE Etage, auf der gerade jemand steht.
##
## Warum getrennt vom Baukasten (interior_kit.gd): Beim Betreten eines Hauses bereitet floor_life.gd die
## GANZE Säule vor, damit Röntgen- und Infrarotsicht durch die Decke etwas zeigen. Der volle Kleinkram für
## acht Etagen auf einmal wäre zu teuer. Also zwei Stufen: Grundausbau (Räume, Möbel, Licht) überall,
## dieser Pass nur für die gezeigte Etage. building_interiors.gd hängt den Knoten an den Etagenknoten und
## gibt ihn wieder frei, sobald man die Etage verlässt.
##
## Was hier absichtlich NICHT entsteht:
##   - keine eigene Kollision und keine gemeldeten Trennwände: _rebuild_collision() liefe sonst bei jeder neu
##     geöffneten Etage über zusätzliche Quader, und man bliebe an einem Becher hängen. Was die Gruppen an
##     Standfläche mitbringen, meldet building_interiors als Möbel bei combat/props.gd an (Meta "pieces" am
##     Wurzelknoten): Schweres bekommt dort seinen Quader, Leichtes wird umgerannt und zerschossen
##   - kein einziges echtes Licht: Die Bildrate hängt an der Zahl sichtbarer Lichter. Alles, was hier
##     leuchtet, ist Emissionsmaterial aus der MaterialLibrary (Monitore, Leuchtdioden, Warnleuchten, Holo-
##     Ringe, Leuchtkacheln). Auch die "Hologramme" sind nur Emissionsflächen: Aus 12 bis 70 m liest sich ein
##     leuchtender Ring über einem Tisch genauso als Projektion wie ein animierter Shader – ohne Kosten
##
## Alle Meshes kommen aus MeshFactory und aus dem FESTEN Größensatz weiter unten. Gewürfelte Maße würden je
## Etage neue Meshes in den geteilten Cache legen und damit neue Draw Calls erzeugen – der Kleinkram wäre
## teurer als die Möbel, auf denen er steht. Abwechslung entsteht stattdessen aus drei Quellen: zwölf
## verschiedene Gruppen je Familie (GROUPS_PER_FAMILY), gewürfelte Materialien innerhalb einer Gruppe
## (Kistenfarbe, Schirmfarbe, Flaschenglas) und gewürfelte Anzahlen (zwei bis vier Flaschen, ein oder zwei
## Monitore, drei bis fünf Leuchtleisten). Mit vier bis fünf Gruppen wiederholte sich auf einer 150-m²-Etage
## (≈ 14 Gruppen) jede Gruppe drei Mal, und der Eindruck kippte von "bewohnt" zu "kopiert".
##
## Determinismus: Es wird ausschließlich aus dem übergebenen rng gewürfelt (building_interiors.gd seedet ihn
## aus Gebäudeposition und Etagennummer). Dieselbe Etage sieht bei jedem Betreten gleich aus.
##
## Was der Pass NICHT weiß: wo die Möbel des Baukastens stehen (der meldet nur Räume, Durchgänge und Wände).
## Deshalb bringt jede Gruppe ihre eigene Standfläche mit – Rollcontainer, Ablage, Palette, Stehtisch. Trifft
## sie einmal einen Schreibtisch, steckt der Becher in ihm statt zu schweben; das fällt aus der Spielkamera
## nicht auf, ein schwebender Becher schon.
##
## Höhenregel: Die geöffnete Etage zeigt jede Wand nur interior_kit.CUTAWAY_WALL_HEIGHT = 1,1 m hoch. Alles,
## was AN der Wand hängt (Bilder, Konsolen, Schilder, Neon), bleibt darunter; was darüber hinausragt, steht
## auf einem eigenen Fuß (Infusionsständer, Scheinwerfer, Monitorsäule, Puppe, Gasflaschen).

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
## CYBER LAB: Programmcode auf den Schirmen (_lab_code_screens) und die Laufkatzen der Hängebahn (lab_conveyor.gd) – beide nur auf
## Labor-Etagen. Keine der beiden Dateien lädt diese hier vor (kein Ring).
const CodeScreen = preload("res://scripts/world/code_screen.gd")
const LabConveyor = preload("res://scripts/world/lab_conveyor.gd")

const SIDES := [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]
## Oberkante des Fußbodens (gleicher Wert wie interior_kit.FLOOR_TOP) – darauf steht aller Kleinkram.
const FLOOR_TOP := 0.03
const MIN_ROOM := 1.6            # schmalere Reststücke (Streifen neben dem Aufzugsschacht) bleiben leer
## Die Räume des Baukastens halten ROOM_INSET (0,5 m) Abstand zu jeder Wandfläche. Wandmöbel rücken um
## diesen Betrag nach außen, sonst klaffte zwischen Regal und Wand ein halber Meter.
const WALL_REACH := 0.5
const WALL_GAP := 0.04           # Luft zur Wand, damit nichts in ihr steckt
## Ein Teil je 3 m² begehbarer Fläche, aber nur ZWISCHEN den Grenzen: Unter 72 m² gilt der Boden BUDGET_MIN,
## über 192 m² der Deckel BUDGET_MAX. 150 m² ergeben also 50 Teile, 40 m² ebenso 24 wie 20 m². Richtwert
## waren 40 bis 70 je Etage. Der Boden ist Absicht: In einer kleinen Kammer scheitern die Gruppen ohnehin am
## Platz (MAX_GROUPS bricht ab), und eine leere Wohnung sähe schlimmer aus als eine volle.
const AREA_PER_PIECE := 3.0
const BUDGET_MIN := 24
const BUDGET_MAX := 64           # eine Gruppe darf noch überziehen: 64 + 7 bleibt knapp über 70
## Hallen über BIG_AREA (die 2800-m²-Erdgeschosse der Blockbauten) bekommen mehr: je AREA_PER_PIECE_BIG m²
## ein weiteres Teil bis BUDGET_MAX_BIG, und entsprechend mehr Anläufe. Nur die GEZEIGTE Etage trägt
## diesen Pass, deshalb darf sie mehr kosten als eine Etage im Grundausbau.
const BIG_AREA := 192.0
const AREA_PER_PIECE_BIG := 12.0
const BUDGET_MAX_BIG := 220
const MAX_GROUPS_BIG := 140
const MAX_GROUPS := 40           # Abbruch, falls nichts mehr Platz findet (sonst liefe die Schleife ewig)
const PLACE_TRIES := 4           # Versuche je Gruppe, einen freien Stellplatz zu würfeln
## Gruppen je Familie – so viele Fälle hat das match jeder Familienfunktion. Zwölf, siehe Kopfkommentar.
const GROUPS_PER_FAMILY := 12
## CYBER LAB (Nutzer 2026-10-13: „Im Labor sind viel zu viele Möbel“, siehe interior_kit._furnish_cyberlab): Auf den Etagen
## des großen Labors bekommt der Kleinkram nur LAB_SHARE des Budgets (mindestens LAB_BUDGET_MIN Meshes), und er bleibt aus
## den OP-Feldern, den Gehwegen und von den Stellflächen der Laboreinrichtung weg – sonst stünde die Hälfte des Gewinns
## gleich wieder als Rollcontainer und Kistenstapel herum. Welche Etage ein Labor ist, meldet der Baukasten beim Bau
## (mark_floor) unter dem Seed SEINES Würfels; building_interiors._add_detail seedet diesen Pass mit genau diesem Seed plus
## DETAIL_SEED (9137, dort – hier doppelt geführt: diese Datei darf building_interiors nicht vorladen). Stimmt die Zahl einmal
## nicht mehr, findet der Pass einfach kein Labor und baut wie überall. Andere Häuser: unverändert, Wurf für Wurf.
## Auf Labor-Etagen kommt nach den Gruppen noch zweierlei dazu, beides ohne Wurf: Die Schirme zeigen Programmcode wie die
## Laborgeräte des Baukastens (_lab_code_screens), und ein LabConveyor-Knoten baut und fährt die Laufkatzen der Hängebahn
## (Nutzer 2026-10-13: „It should look like a FACTORY“) – er lebt und stirbt mit diesem Pass, also nur auf der gezeigten Etage.
const LAB_SHARE := 1.0 / 3.0
const LAB_BUDGET_MIN := 8
const BUILDING_DETAIL_SEED := 9137
## Seed des Etagenwürfels -> {"bays": PackedVector2Array, "taken": Array[Rect2]} (lokal zur Etage). Jeder Bau einer
## Nicht-Labor-Etage löscht seinen Seed wieder – bleibt ein Eintrag aus einer früheren Stadt liegen, überschreibt ihn der
## Bau derselben Etage, bevor ihr Detailpass läuft.
static var _lab_floors := {}
## NUDELBAR (interior_kit._furnish_nudelbar; Nutzer 2026-10-13: „Wissenschaftler … essen in der Noodle Bar“, „Jeder macht mal
## zyklisch 'ne Pause“): Seed des Etagenwürfels -> {"taken": Array[Rect2], "share": float}. Auf dem Erdgeschoss der Nudelbar
## stellte der Pass sonst Stehtische, Kisten und Rollcontainer auf Hocker und Stehplätze der Gäste, und ein 3,5-m-Laden bekam
## dasselbe Mindestbudget wie eine Wohnung. Jetzt: nichts auf die belegten und freizuhaltenden Flächen (Tresen, Hocker,
## Stehplätze, Türvorplätze und -spuren), Budget mal share. Gesetzt NUR über mark_keep direkt nach mark_floor – jeder andere
## Etagenbau löscht seinen Seed (mark_floor), alle anderen Häuser bleiben Wurf für Wurf, wie sie waren.
static var _keep_floors := {}


## Vom Baukasten bei JEDEM Etagenbau gerufen (interior_kit.build): lab = CYBER-LAB-Etage, bays = Mitten der OP-Felder,
## taken = alle Sperr- und Stellflächen der Laboreinrichtung (Aufzug, Türvorplätze, OP-Felder, Gehwege, Möbel).
static func mark_floor(floor_seed: int, lab: bool, bays := PackedVector2Array(), taken: Array[Rect2] = []) -> void:
	if lab:
		_lab_floors[floor_seed] = {"bays": bays, "taken": taken}
	elif not _lab_floors.is_empty():
		_lab_floors.erase(floor_seed)
	if not _keep_floors.is_empty():
		_keep_floors.erase(floor_seed)


## NUDELBAR (siehe _keep_floors): Flächen, auf die der Detailpass dieser Etage nichts stellt, und sein Budgetanteil.
static func mark_keep(floor_seed: int, taken: Array[Rect2], share: float) -> void:
	_keep_floors[floor_seed] = {"taken": taken, "share": share}


## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 1, 2026-10-19; interior_kit.build(..., cellar = true)):
## Der Baukasten meldet jede Kellerebene unter dem Seed ihres Würfels – derselbe Weg wie beim Cyber Lab (mark_floor, Seed +
## BUILDING_DETAIL_SEED). Auf einer Kellerebene ist die Wandbande immer die ROHRLEITUNG (welche Nutzung auch immer: Club,
## Klinik, Serverraum liegen dort unter der Erde), und ein Anteil CELLAR_GROUP_SHARE der Gruppen kommt aus der Kellerfamilie
## (_cellar_group: Pfütze unter Tropfeimer, Arbeitsleuchte, Fassreihe, Kabeltrommeln, Säcke, Warnleuchte, Schuttecke,
## Kistenturm). Der eine zusätzliche Wurf je Gruppe fällt NUR auf Kellerebenen – alle anderen Etagen bleiben Wurf für Wurf.
## Die Nutzungen eines Kellers sind bekannte (interior_kit.cellar_use: storage, lab, club, bar, klinik, server) – FAMILY
## braucht keinen eigenen Eintrag.
const CELLAR_GROUP_SHARE := 0.4
## Seed des Etagenwürfels -> true, gesetzt und gelöscht bei JEDEM Etagenbau (mark_cellar).
static var _cellar_floors := {}


static func mark_cellar(floor_seed: int, cellar: bool) -> void:
	if cellar:
		_cellar_floors[floor_seed] = true
	elif not _cellar_floors.is_empty():
		_cellar_floors.erase(floor_seed)

## --- Fester Größensatz (Quader) ---------------------------------------------------------------------
## Jede Zeile ist ein Mesh im geteilten Cache. Mehrfach genutzte Maße stehen deshalb absichtlich nur einmal
## hier: die Ablage trägt Kolben, Tabletts, Flaschen und Monitore gleichermaßen.
const ABLAGE := Vector3(0.8, 0.7, 0.45)    # Sideboard, Werkbank, Tresenstück, Kasse
const ABLAGE_LOW := Vector3(1.0, 0.4, 0.4) # Lowboard unter dem Fernseher
const CADDY := Vector3(0.45, 0.6, 0.5)     # Rollcontainer
const CRATE_S := Vector3(0.4, 0.3, 0.4)
const CRATE_L := Vector3(0.6, 0.45, 0.6)
const PALLET := Vector3(1.0, 0.12, 0.8)
const SCREEN := Vector3(0.5, 0.35, 0.04)   # Monitor, Kurvenschirm – gleiches Maß wie die Schirme des Baukastens
const SCREEN_WIDE := Vector3(0.9, 0.5, 0.04)  # Fernseher
const KEYS := Vector3(0.4, 0.03, 0.15)     # Tastatur, Mischpult-Deck
const PAPER := Vector3(0.22, 0.05, 0.3)    # Papierstapel
const BOOK := Vector3(0.18, 0.06, 0.24)
const TRAY := Vector3(0.4, 0.04, 0.3)      # Tablett
const BASKET := Vector3(0.4, 0.22, 0.3)    # Einkaufskorb, Wäschekorb
const GOODS := Vector3(0.25, 0.2, 0.25)    # Ware, Probenkiste
const SIGN := Vector3(0.25, 0.15, 0.02)    # Preisschild, Warnschild, Namensschild
const PICTURE := Vector3(0.6, 0.45, 0.04)  # Bild an der Wand
const POSTER := Vector3(0.45, 0.6, 0.02)   # Plakat, Leuchtfront eines Automaten
## WANDBANDE (siehe _wall_rigs): Kabelkanal, Klemmkasten, Diode, Warnschild, Rohr.
const DUCT := 0.09                         # Kantenlänge des Kabelkanals
const RIG_BOX := Vector3(0.26, 0.32, 0.12)
const RIG_LED := Vector3(0.05, 0.05, 0.02)
const RIG_SIGN := Vector3(0.22, 0.16, 0.015)
const PIPE_R := 0.055
const SPEAKER := Vector3(0.45, 0.7, 0.4)
## KELLER (siehe CELLAR_GROUP_SHARE): Arbeitsleuchte, Schutt, Pfütze, Eimer.
const WORK_HEAD := Vector3(0.5, 0.2, 0.18)  # Gehäuse der Arbeitsleuchte
const WORK_FACE := Vector3(0.44, 0.16, 0.04) # ihre Leuchtfläche
const RUBBLE := Vector3(0.22, 0.14, 0.18)   # Betonbrocken
const PLANK := Vector3(0.7, 0.03, 0.12)     # abgebrochenes Brett
const CLOTH := Vector3(0.4, 0.35, 0.12)    # Kleidung über der Lehne, auf der Stange
const CHAIR := Vector3(0.45, 0.5, 0.45)    # gleiches Maß wie die Stühle des Baukastens (ein Mesh für beide)
const BACKREST := Vector3(0.42, 0.5, 0.08)
const CUSHION := Vector3(0.4, 0.12, 0.4)   # Kissen, gefaltete Wäsche
const HOUSING := Vector3(0.16, 0.16, 0.1)  # Gehäuse einer Warnleuchte, Trafo, Steuergerät
const BRACKET := Vector3(0.3, 0.06, 0.12)  # Wandkonsole, an der Kabel hängen; Kabelbrücke; Bilderbord
const CONSOLE := Vector3(0.5, 0.3, 0.08)   # Wandkonsole mit Anzeigen, Patchfeld
const HOOD := Vector3(0.5, 0.2, 0.5)       # Lüfterhaube
const TOOL := Vector3(0.3, 0.08, 0.1)
const BAG := Vector3(0.16, 0.24, 0.08)     # Infusionsbeutel
const BAG_S := Vector3(0.22, 0.3, 0.14)    # Handtasche, Rucksack
const SHOE := Vector3(0.12, 0.08, 0.28)
const STRIP := Vector3(0.3, 0.05, 0.02)    # schmale Leuchtleiste
const STRIP_L := Vector3(0.5, 0.05, 0.02)  # Leuchtleiste über die Front eines Serverschranks
const STRIP_V := Vector3(0.05, 0.3, 0.02)  # senkrechte Leiste (Neon-Schriftzug)
const EDGE := Vector3(1.6, 0.04, 0.06)     # Kantenleiste einer Leuchtkachel (Länge = RUG)
const VENDING := Vector3(0.7, 1.05, 0.6)   # Automat (knapp unter der Schnittkante der Wände)
const LOCKER := Vector3(0.4, 1.05, 0.45)   # Spind
const RACK := Vector3(0.6, 1.05, 0.8)      # Serverschrank (hier zählt die Front, nicht die Höhe)
const CHARGER := Vector3(0.5, 0.9, 0.4)    # Ladegerät
const CART := Vector3(0.6, 0.08, 0.4)      # Bodenplatte eines Rollwagens
const TORSO := Vector3(0.32, 0.5, 0.2)     # Schaufensterpuppe
const PEGBOARD := Vector3(0.8, 0.6, 0.03)  # Werkzeugwand
const CURTAIN := Vector3(0.9, 0.9, 0.04)   # Sichtschutz
const CENTRIFUGE := Vector3(0.45, 0.35, 0.45)
const TILL := Vector3(0.3, 0.12, 0.3)      # Kasse, Receiver

## --- Fester Größensatz (Zylinder: x = Radius, y = Höhe) ---------------------------------------------
const CUP := Vector2(0.04, 0.1)
const GLASS := Vector2(0.045, 0.12)
const BOTTLE := Vector2(0.05, 0.28)
const TUBE := Vector2(0.03, 0.12)          # Reagenzglas
const PLATE := Vector2(0.11, 0.06)         # Geschirrstapel
const POT := Vector2(0.2, 0.4)             # Blumentopf (wie im Baukasten: ein Mesh für beide Pflanzenarten)
const BIN := Vector2(0.14, 0.35)           # Papierkorb
const POLE := Vector2(0.04, 1.2)           # Monitorsäule, Kleiderstange, liegendes Kabel
const POST := Vector2(0.04, 0.4)           # kurzer Pfosten (Hocker, Puppe, Holo-Säule)
const STOOL_POST := Vector2(0.04, 0.7)     # Barhocker
const STAND := Vector2(0.03, 1.6)          # Infusions- und Scheinwerferstange
const DISC := Vector2(0.18, 0.05)          # Fußteller
const SEAT := Vector2(0.18, 0.1)           # Rollhocker, Barhocker
const TOP := Vector2(0.3, 0.05)            # Stehtischplatte
const STEM := Vector2(0.05, 0.95)          # Stehtischsäule, Wandschlauch, hängendes Kabel (passt unter 1,1 m)
const HEAD := Vector2(0.12, 0.25)          # Scheinwerfergehäuse
const LENS := Vector2(0.1, 0.04)           # Scheinwerferscheibe
const ASHTRAY := Vector2(0.09, 0.05)
const REEL := Vector2(0.25, 0.12)          # Kabelrolle
const WARN := Vector2(0.07, 0.1)           # Warnleuchte, Ventil, Wasserhahn
const BARREL := Vector2(0.3, 0.9)
const KEG := Vector2(0.2, 0.5)             # Bierfass
const GAS := Vector2(0.12, 1.0)            # Gasflasche (Labor: Stickstoff, Klinik: Sauerstoff)
const TANK := Vector2(0.25, 0.8)           # Probentank
const TANK_BASE := Vector2(0.3, 0.15)      # Sockel des Tanks
const TANK_CAP := Vector2(0.3, 0.08)       # Deckel des Tanks
const COOLER := Vector2(0.16, 0.9)         # Wasserspender
const COOLER_TANK := Vector2(0.14, 0.3)    # Wasserballon obenauf
const BASIN := Vector2(0.18, 0.1)          # Waschbecken
const WHEEL := Vector2(0.06, 0.04)         # Rolle unter Wagen und Sichtschutz

## --- Kugeln, Flächen, Ringe (Kugel: x = Radius, y = Höhe; Ring: x = innen, y = außen) -----------------
const LEAVES := Vector2(0.38, 0.7)         # Blattwerk, ebenfalls das Maß des Baukastens
const FLASK := Vector2(0.12, 0.22)
const SACK := Vector2(0.28, 0.36)          # Sack, Müllbeutel (gedrückte Kugel)
const PUDDLE := Vector2(0.6, 0.02)         # Pfütze (flach gedrückte Kugel, nur Kellerebenen)
const BUCKET := Vector2(0.15, 0.3)         # Tropfeimer
const CORE := Vector2(0.1, 0.2)            # Kern einer Holo-Projektion
const HEAD_S := Vector2(0.11, 0.22)        # Kopf der Schaufensterpuppe
const RUG := Vector2(1.6, 1.6)             # Teppich, Leuchtkachel (Maß des Baukastens)
const PAD := Vector2(0.6, 0.6)             # Projektionsfeld auf dem Holo-Tisch
const HOLO_RING := Vector2(0.14, 0.2)      # schwebender Ring
const HOLO_RING_L := Vector2(0.24, 0.3)
## Warnkegel: x = Radius oben, y = Radius unten, z = Höhe (MeshFactory.tapered_cylinder).
const CONE := Vector3(0.03, 0.15, 0.5)

## Fremde Nutzungsschlüssel auf die acht Familien abbilden, die dieser Pass kennt. data/building_types.gd
## und interior_floors.use_key() dürfen so neue Namen vergeben, ohne dass eine Etage leer bleibt.
const FAMILY := {
	"office": "office", "buero": "office", "verwaltung": "office", "kanzlei": "office",
	"flat": "flat", "wohnung": "flat", "apartment": "flat", "loft": "flat",
	"lab": "lab", "labor": "lab", "forschung": "lab",
	"storage": "storage", "lager": "storage", "depot": "storage", "werkstatt": "storage",
	"bar": "bar", "club": "bar", "kneipe": "bar", "disco": "bar",
	"shop": "shop", "verkauf": "shop", "laden": "shop", "markt": "shop", "kiosk": "shop",
	"klinik": "clinic", "clinic": "clinic", "praxis": "clinic", "med": "clinic",
	"server": "server", "serverfarm": "server", "rechenzentrum": "server", "data": "server",
}
## Neonfarbe je Familie (Index in Config.NEON_COLORS) – dieselbe Zuordnung wie im Baukasten, damit der
## Kleinkram nicht in einer anderen Farbe leuchtet als die Leuchtkanten des Raums. Wo der Baukasten würfelt
## (lab, bar, shop), steht hier seine häufigere Farbe. Die Klinik ist die Ausnahme: Sie hat gar kein Neon,
## siehe pick_palette().
const FAMILY_NEON := {
	"office": 0, "flat": 2, "lab": 4, "storage": 2, "bar": 1, "shop": 3, "clinic": 0, "server": 4,
}
## Palettenschlüssel, aus denen die Gruppen würfeln (siehe Kit.pick_mat). Doppelte Einträge gewichten.
const GOODS_KEYS := ["goods_a", "goods_b", "goods_c"]
const SCREEN_KEYS := ["screen", "screen", "screen_b", "screen_c"]
const PANEL_KEYS := ["panel", "panel", "panel_b", "holo"]
const LED_KEYS := ["led_green", "led_green", "led_amber", "led_blue", "led_red"]


## Kleinkram für eine Etage. rooms sind die begehbaren Rechtecke der Etage ({"center": Vector2,
## "half": Vector2}, lokal zum Etagenknoten, Fußboden-Oberkante = y 0) – genau das, was interior_kit.build()
## meldet. Rückgabe ist EIN Node3D mit allem darin, ohne Kollision und ohne Licht; der Aufrufer hängt ihn an
## den Etagenknoten und gibt ihn mit queue_free() wieder frei.
static func build(rooms: Array, use_key: String, rng: RandomNumberGenerator, materials) -> Node3D:
	var k := Kit.new()
	k.root = Node3D.new()
	k.root.name = "Detail"
	k.rng = rng
	k.materials = materials
	for item in rooms:
		var rect := _rect_of(item)
		if rect.size.x < MIN_ROOM or rect.size.y < MIN_ROOM:
			continue
		k.rooms.append(rect)
		k.area += rect.get_area()
	if k.rooms.is_empty():
		return k.root
	var family: String = FAMILY.get(use_key, "office")
	k.pick_palette(family)
	var cap := BUDGET_MAX
	var max_groups := MAX_GROUPS
	if k.area > BIG_AREA:
		cap = mini(BUDGET_MAX + int((k.area - BIG_AREA) / AREA_PER_PIECE_BIG), BUDGET_MAX_BIG)
		max_groups = MAX_GROUPS_BIG
	k.budget = clampi(int(k.area / AREA_PER_PIECE), BUDGET_MIN, cap)
	# CYBER LAB (siehe LAB_SHARE): ein Drittel, und nichts in OP-Feld, Gehweg oder Laboreinrichtung
	var lab: Dictionary = _lab_floors.get(rng.seed - BUILDING_DETAIL_SEED, {})
	if not lab.is_empty():
		k.budget = maxi(LAB_BUDGET_MIN, roundi(float(k.budget) * LAB_SHARE))
		var taken: Array[Rect2] = lab["taken"]
		k.taken.append_array(taken)
	# NUDELBAR (siehe _keep_floors): Hocker, Stehplätze und Türwege frei, weniger Kleinkram
	var keep: Dictionary = _keep_floors.get(rng.seed - BUILDING_DETAIL_SEED, {})
	if not keep.is_empty():
		k.budget = maxi(LAB_BUDGET_MIN, roundi(float(k.budget) * float(keep["share"])))
		var keep_taken: Array[Rect2] = keep["taken"]
		k.taken.append_array(keep_taken)
	# KELLER (siehe CELLAR_GROUP_SHARE): Rohre an der Wand, ein Teil der Gruppen aus der Kellerfamilie
	var cellar := _cellar_floors.has(rng.seed - BUILDING_DETAIL_SEED)
	if cellar:
		k.palette["puddle"] = materials.interior(Color(0.03, 0.035, 0.045), 0.05, 0.5)   # wie interior_kit CELLAR_PUDDLE
		k.palette["sodium"] = materials.emissive(Color(1.0, 0.5, 0.12), 2.6)             # wie interior_kit CELLAR_SODIUM
		k.palette["teal"] = materials.emissive(Color(0.1, 0.95, 0.82), 2.6)              # wie interior_kit CELLAR_TEAL
	# WANDBANDE zuerst (siehe _wall_rigs): Der Pass zahlt in dasselbe Budget, deshalb bleibt die Etage
	# insgesamt so voll wie vorher – die Stillleben rücken nur ein Stück zusammen.
	_wall_rigs(k, "storage" if cellar else family)
	var tries := 0
	while not k.full() and tries < max_groups:
		tries += 1
		if cellar and k.rng.randf() < CELLAR_GROUP_SHARE:
			_cellar_group(k)
		else:
			_group(k, family)
	if not lab.is_empty():
		_lab_code_screens(k)
		k.root.add_child(LabConveyor.new())   # sucht seine Schienen in _ready am Etagenknoten; ohne Schienen geht er wieder
	k.root.set_meta("pieces", k.pieces)  # building_interiors meldet sie an und beim Freigeben wieder ab
	return k.root


## PROGRAMMCODE auch auf dem Kleinkram des CYBER LABS (Nutzer 2026-10-13: „Man sieht Bildschirme im Labor mit Programm Code. Was
## scrollt“): Die Monitorsäulen dieses Passes zeigten noch Balken und Kurven, während die Geräte des Baukastens daneben Code
## scrollten (interior_kit._lab_code_screens). Stellt jedes Mesh mit einem Schirm-Material dieses Passes auf den Code-Schirm um
## (code_screen.gd) – nur Material und Instanz-Parameter, KEIN Wurf: Die Gruppen stehen, wo sie standen.
static func _lab_code_screens(k: Kit) -> void:
	var screens: Array = [k.palette["screen"], k.palette["screen_b"], k.palette["screen_c"]]
	for spot: Dictionary in k.pieces:
		var piece: Variant = spot.get("node")
		if not piece is Node3D:
			continue
		for child in (piece as Node3D).get_children():
			var screen := child as MeshInstance3D
			if screen != null and screens.has(screen.material_override):
				CodeScreen.apply(screen, k.rng.seed, spot["pos"])


## Rechteck aus der Schnittstellenform des Baukastens. Unbrauchbares wird ein leeres Rect2 und fällt oben
## durch die MIN_ROOM-Prüfung heraus.
static func _rect_of(value: Variant) -> Rect2:
	if value is Rect2:
		return value
	if not value is Dictionary:
		return Rect2()
	var dict: Dictionary = value
	var center: Variant = dict.get("center")
	var half: Variant = dict.get("half")
	if not (center is Vector2 and half is Vector2):
		return Rect2()
	return Rect2(center - half, half * 2.0)


## Eine Gruppe der Familie würfeln. Jede Gruppe ist ein kleines Stillleben mit eigener Standfläche und
## kostet drei bis sieben Meshes – die Mischung entsteht dadurch, dass die Schleife oben mehrfach zieht.
static func _group(k: Kit, family: String) -> void:
	match family:
		"office":
			_office(k)
		"flat":
			_flat(k)
		"lab":
			_lab(k)
		"storage":
			_storage(k)
		"bar":
			_bar(k)
		"shop":
			_shop(k)
		"clinic":
			_clinic(k)
		"server":
			_server(k)


# ==============================================================================
#  FAMILIEN: je zwölf Gruppen, die Bausteine dazu stehen weiter unten
# ==============================================================================

## BÜRO: Becher, Papier, Tastaturen, laufende Monitore, Rollcontainer, Pflanzen, Wasserspender, Holo-Tisch,
## Bodenkabel, Wandkonsole, Automat, Plakate, Postwagen.
static func _office(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_caddy_desk(k)
		1:
			_screen_desk(k, "pale")
		2:
			_paper_pile(k)
		3:
			_plant(k)
		4:
			_bin_corner(k)
		5:
			_water_cooler(k)
		6:
			_holo_table(k, "pale")
		7:
			_floor_cables(k)
		8:
			_wall_console(k, "led_green")
		9:
			_vending(k)
		10:
			_poster(k)
		11:
			_trolley(k, "mail")


## WOHNUNG: Geschirr, Flaschen, Bücher, Kleidung, Teppich, Bild, Partyreste, Müll, Pflanze, Wäsche,
## Fernseher, Neon-Schriftzug, Schuhe und Taschen.
static func _flat(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_sideboard_dishes(k)
		1:
			_rug_cushions(k)
		2:
			_book_stack(k)
		3:
			_chair_cloth(k)
		4:
			_picture(k)
		5:
			_party_leftovers(k)
		6:
			_trash(k)
		7:
			_plant(k)
		8:
			_laundry(k)
		9:
			_tv_board(k)
		10:
			_neon_sign(k)
		11:
			_shoes_bags(k)


## LABOR: Glaskolben, Schläuche, Probenkisten, Kurvenschirme, Gasflaschen, Probentank, Holo-Tisch,
## Reagenzgläser, Bodenkabel, Zentrifuge, Wandkonsole, Gefahrgut.
static func _lab(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_bench_glass(k)
		1:
			_wall_hoses(k)
		2:
			_led_crates(k)
		3:
			_screen_pole(k)
		4:
			_gas_bottles(k, ["metal", "goods_b", "white"])
		5:
			_specimen_tank(k)
		6:
			_holo_table(k, "pale")
		7:
			_sample_rack(k, "pale")
		8:
			_floor_cables(k)
		9:
			_centrifuge(k)
		10:
			_wall_console(k, "led_green")
		11:
			_biohazard(k)


## LAGER: Paletten, Werkbank, hängende Kabel, Fass mit Kabelrolle, Werkzeugwand, Kistenturm, Lastenwagen,
## Kabeltrommeln, Fassreihe, Säcke, Spinde, Ladegerät mit Warnkegeln.
static func _storage(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_pallet_crates(k)
		1:
			_workbench_tools(k)
		2:
			_hanging_cables(k)
		3:
			_barrel_reel(k)
		4:
			_tool_wall(k)
		5:
			_crate_tower(k)
		6:
			_trolley(k, "crate")
		7:
			_cable_drums(k)
		8:
			_barrel_row(k)
		9:
			_sacks(k)
		10:
			_lockers(k)
		11:
			_charger(k)


## BAR / CLUB: Flaschenreihe, Stehtisch, Lautsprecher, Bühnenscheinwerfer, Neon-Schriftzug, Barhocker,
## Bierfässer, Mischpult, Partyreste, Jukebox (Automat), Plakate, Leuchtkachel.
static func _bar(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_bottle_row(k)
		1:
			_stand_table(k)
		2:
			_speakers(k)
		3:
			_stage_light(k)
		4:
			_neon_sign(k)
		5:
			_bar_stools(k)
		6:
			_kegs(k)
		7:
			_dj_desk(k)
		8:
			_party_leftovers(k)
		9:
			_vending(k)
		10:
			_poster(k)
		11:
			_dance_tile(k)


## LADEN: Auslage, Korbstapel, Preisschilder, Warenkiste, Schaufensterpuppe, Automat, Körbe am Boden,
## Kleiderstange, Warenstapel, Kasse, Verpackungsmüll, Neon-Schriftzug.
static func _shop(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_display_table(k)
		1:
			_basket_stack(k)
		2:
			_price_signs(k)
		3:
			_crate_goods(k)
		4:
			_mannequin(k)
		5:
			_vending(k)
		6:
			_baskets_floor(k)
		7:
			_clothes_rack(k)
		8:
			_goods_stack(k)
		9:
			_cash_desk(k)
		10:
			_packaging(k)
		11:
			_neon_sign(k)


## KLINIK: Infusionsständer, Kurvenmonitor, Rollhocker, Tabletttisch, Medizinwagen, Abfalltonnen,
## Sichtschutz, Sauerstoffflaschen, Wandkonsole, Waschbecken, Probenständer, Diagnose-Holo.
static func _clinic(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_iv_stand(k)
		1:
			_screen_pole(k)
		2:
			_stool(k)
		3:
			_tray_table(k)
		4:
			_trolley(k, "med")
		5:
			_med_bins(k)
		6:
			_curtain(k)
		7:
			_gas_bottles(k, ["white", "metal", "goods_b"])
		8:
			_wall_console(k, "led_green")
		9:
			_sink(k)
		10:
			_sample_rack(k, "white")
		11:
			_holo_table(k, "white")


## SERVER: Kabelbündel, Warnleuchte, Lüfterhaube, Kabelrollen, Serverschrank mit Leuchtdioden, USV-Blöcke,
## Bodenkabel, Kühlgerät, Leitstand, Holo-Säule, Werkzeugwagen, Patchfeld.
static func _server(k: Kit) -> void:
	match k.rng.randi() % GROUPS_PER_FAMILY:
		0:
			_cable_bracket(k)
		1:
			_warn_light(k)
		2:
			_hood_crate(k)
		3:
			_reels_pole(k)
		4:
			_rack(k)
		5:
			_ups_blocks(k)
		6:
			_floor_cables(k)
		7:
			_cooling_unit(k)
		8:
			_screen_desk(k, "dark")
		9:
			_holo_column(k)
		10:
			_trolley(k, "tools")
		11:
			_wall_console(k, "led_green")


## KELLER (siehe CELLAR_GROUP_SHARE): drei Gruppen, die nur ein Keller hat – Pfütze unter dem Tropfeimer, Arbeitsleuchte,
## Schuttecke –, dazu fünf aus dem Lager, die unter der Erde genauso hingehören.
static func _cellar_group(k: Kit) -> void:
	match k.rng.randi() % 8:
		0:
			_drip_puddle(k)
		1:
			_work_light(k)
		2:
			_barrel_row(k)
		3:
			_cable_drums(k)
		4:
			_sacks(k)
		5:
			_warn_light(k)
		6:
			_rubble(k)
		7:
			_crate_tower(k)


# ==============================================================================
#  WANDBANDE
# ==============================================================================
## WANDBANDE (Config.INTERIOR_WALL_DETAIL). Von jeder Wand sind in der aufgeschnittenen Etage nur
## interior_kit.CUTAWAY_WALL_HEIGHT = 1,1 m zu sehen, davon 6 cm Leuchtleiste – der Rest war eine glatte
## Fläche in EINER Farbe, über die ganze Etage. Dieser Pass legt Installationen darauf:
##   Kabelkanal mit Klemmkästen  – Büro, Wohnung, Klinik
##   Rohrleitung mit Ventilen    – Lager, Labor, Serverhalle
##   Leuchtröhre mit Kästen      – Bar, Club, Laden
## Alles bleibt UNTER 1,04 m (Höhenregel im Dateikopf): Darüber hätte es nichts mehr hinter sich und
## schwebte vor dem Nachbarraum.
##
## WARUM EIN EIGENER PASS und keine dreizehnte Gruppe je Familie: In der Gruppenlotterie hinge es am Wurf,
## ob eine Etage überhaupt eine Wandinstallation bekommt – bei zwölf Gruppen und sechs bis zehn Anläufen
## bliebe rund die Hälfte der Etagen ohne. Der Pass läuft VOR der Lotterie und zahlt in dasselbe Budget:
## Was er verbraucht, fehlt den Stillleben, und die Etage wird nicht voller als vorher.
static func _wall_rigs(k: Kit, family: String) -> void:
	if not Config.INTERIOR_WALL_DETAIL:
		return
	var count := clampi(1 + int(k.area / 110.0), 1, 3)
	for i: int in count:
		var length := k.rng.randf_range(2.2, 3.6)
		var spot := k.at_wall(length, 0.22)
		if spot.is_empty():
			continue
		match family:
			"storage", "server", "lab":
				_rig_pipes(k, spot, length)
			"bar", "shop":
				_rig_neon(k, spot, length)
			_:
				_rig_duct(k, spot, length)


## Kabelkanal auf 0,95 m, darunter zwei bis drei Klemmkästen mit Diode. Die Kästen sitzen auf ZUFÄLLIGEN
## Stellen entlang des Kanals – gleichmäßig verteilt sähen sie aus wie eine Lochreihe.
static func _rig_duct(k: Kit, spot: Dictionary, length: float) -> void:
	k.put(MeshFactory.box(Vector3(length, DUCT, DUCT)), k.palette["metal"], spot, Vector3(0.0, 0.95, 0.05))
	var boxes := k.rng.randi_range(2, 3)
	for i: int in boxes:
		var x := k.rng.randf_range(-length / 2.0 + 0.3, length / 2.0 - 0.3)
		k.put(MeshFactory.box(RIG_BOX), k.pick_mat(["dark", "metal", "pale"]), spot,
			Vector3(x, 0.66, 0.05))
		k.put(MeshFactory.box(RIG_LED), k.pick_mat(LED_KEYS), spot,
			Vector3(x + RIG_BOX.x / 2.0 - 0.05, 0.66 + RIG_BOX.y / 2.0 - 0.05, 0.02))
	# Ein senkrechtes Fallrohr vom Kanal nach unten: erst damit liest sich der Kanal als Installation
	# und nicht als Zierleiste.
	var drop := k.rng.randf_range(-length / 2.0 + 0.2, length / 2.0 - 0.2)
	k.put(MeshFactory.box(Vector3(DUCT, 0.62, DUCT)), k.palette["metal"], spot, Vector3(drop, 0.62, 0.05))


## Zwei Rohre übereinander mit Flanschen und einem Ventilrad. Die Rohre liegen (lying = true): put dreht
## den Zylinder dann um die Z-Achse, er läuft also ENTLANG der Wand.
static func _rig_pipes(k: Kit, spot: Dictionary, length: float) -> void:
	var heights := [0.86, 0.70] if k.rng.randf() < 0.7 else [0.92]
	for h: float in heights:
		k.put(MeshFactory.cylinder(PIPE_R, length), k.palette["pipe"], spot, Vector3(0.0, h, 0.07), true)
		# Flansche an beiden Enden: ohne sie hört das Rohr einfach auf.
		for side: float in [-1.0, 1.0]:
			k.put(MeshFactory.cylinder(PIPE_R + 0.03, 0.05), k.palette["metal"], spot,
				Vector3(side * (length / 2.0 - 0.1), h, 0.07), true)
	var valve := k.rng.randf_range(-length / 2.0 + 0.4, length / 2.0 - 0.4)
	k.put(MeshFactory.torus(0.06, 0.13, 8, 6), k.palette["orange"], spot,
		Vector3(valve, float(heights[0]), 0.16))
	k.put(MeshFactory.box(RIG_LED), k.pick_mat(LED_KEYS), spot, Vector3(valve, 0.52, 0.04))
	# Warnschild unter der Leitung – die einzige Stelle, an der im Lager eine gerade Kante hell ist.
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.box(RIG_SIGN), k.palette["orange"], spot,
			Vector3(valve + 0.45, 0.50, 0.04))


## Leuchtröhre knapp unter der Schnittkante, darunter ein paar Kästen. In Bar, Club und Laden ist die Wand
## selbst die Lichtquelle – hier kommt der Farbakzent des Raums her.
static func _rig_neon(k: Kit, spot: Dictionary, length: float) -> void:
	k.put(MeshFactory.box(Vector3(length * 0.86, 0.055, 0.04)), k.pick_mat(["neon", "neon_b"]), spot,
		Vector3(0.0, 0.98, 0.04))
	k.put(MeshFactory.box(Vector3(length * 0.9, DUCT, DUCT)), k.palette["dark"], spot,
		Vector3(0.0, 1.04, 0.05))
	var boxes := k.rng.randi_range(1, 3)
	for i: int in boxes:
		var x := k.rng.randf_range(-length / 2.0 + 0.3, length / 2.0 - 0.3)
		k.put(MeshFactory.box(RIG_BOX), k.pick_mat(["dark", "goods_a", "goods_b"]), spot,
			Vector3(x, 0.6, 0.05))


# ==============================================================================
#  BAUSTEINE – Büro und Allgemeines
# ==============================================================================

## Rollcontainer mit Becher und ein bis drei Lagen Papier, obenauf mit halber Chance ein Ordner.
static func _caddy_desk(k: Kit) -> void:
	var spot := k.at_wall(CADDY.x, CADDY.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CADDY), k.pick_mat(["dark", "metal", "pale"]), spot, Vector3(0.0, FLOOR_TOP + CADDY.y / 2.0, 0.0))
	var top := FLOOR_TOP + CADDY.y
	k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(-0.12, top + CUP.y / 2.0, 0.0))
	var layers := k.rng.randi_range(1, 3)
	for i: int in layers:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(0.1, top + PAPER.y * (i + 0.5), 0.02 * i))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(BOOK), k.pick_mat(GOODS_KEYS), spot, Vector3(0.1, top + PAPER.y * layers + BOOK.y / 2.0, 0.0))


## Ablage mit einem oder zwei laufenden Monitoren (Schirmfarbe gewürfelt), Tastatur und Becher oder Papier.
## Der Monitor steht an der Rückkante und leuchtet – das Einzige, was man von oben zwischen den Möbeln des
## Baukastens noch sicher erkennt.
static func _screen_desk(k: Kit, board_key: String) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.palette[board_key], spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	if k.rng.randf() < 0.4:
		# Doppelmonitor: Die Schirme überlappen sich 6 cm und stehen 3 cm gestaffelt (kein Z-Fighting) –
		# aus der Spielkamera ein breiter Schirm
		for i: int in 2:
			k.put(MeshFactory.box(SCREEN), k.screen_mat(), spot, Vector3(-0.22 + i * 0.44, top + SCREEN.y / 2.0, 0.12 + i * 0.03))
	else:
		k.put(MeshFactory.box(SCREEN), k.screen_mat(), spot, Vector3(0.0, top + SCREEN.y / 2.0, 0.12))
	k.put(MeshFactory.box(KEYS), k.palette["dark"], spot, Vector3(0.0, top + KEYS.y / 2.0, -0.1))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.28, top + CUP.y / 2.0, -0.05))
	else:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(0.28, top + PAPER.y / 2.0, -0.02))


## Papierstapel auf dem Boden: zwei bis vier Lagen leicht versetzt, damit es nach Arbeit aussieht.
static func _paper_pile(k: Kit) -> void:
	var spot := k.free_spot(0.5, 0.5)
	if spot.is_empty():
		return
	var layers := k.rng.randi_range(2, 4)
	for i: int in layers:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot,
			Vector3(-0.06 + i * 0.05, FLOOR_TOP + PAPER.y * (i + 0.5), 0.02 * (i % 2)))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(BOOK), k.pick_mat(GOODS_KEYS), spot, Vector3(0.05, FLOOR_TOP + PAPER.y * layers + BOOK.y / 2.0, 0.0))


## Ein Topf mit Pflanze, in gut einem Drittel der Fälle zwei nebeneinander. Topffarbe gewürfelt.
static func _plant(k: Kit) -> void:
	var two := k.rng.randf() < 0.35
	var spot := k.at_wall(1.5 if two else 0.9, 0.9)
	if spot.is_empty():
		return
	var pot_mat: Material = k.pick_mat(["dark", "white", "pale"])
	var n := 2 if two else 1
	for i: int in n:
		var x := (-0.35 + i * 0.7) if two else 0.0
		k.put(MeshFactory.cylinder(POT.x, POT.y), pot_mat, spot, Vector3(x, FLOOR_TOP + POT.y / 2.0, 0.0))
		k.put(MeshFactory.sphere(LEAVES.x, LEAVES.y), k.palette["plant"], spot, Vector3(x, FLOOR_TOP + POT.y + LEAVES.y * 0.45, 0.0))


## Papierkorb in der Ecke, daneben liegt, was nicht mehr hineinpasste (Papier, ein umgekippter Becher).
static func _bin_corner(k: Kit) -> void:
	var spot := k.at_wall(0.7, 0.35)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.pick_mat(["metal", "dark", "trash"]), spot, Vector3(-0.15, FLOOR_TOP + BIN.y / 2.0, 0.0))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(0.2 + i * 0.08, FLOOR_TOP + PAPER.y / 2.0, -0.12 + i * 0.1))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.05, FLOOR_TOP + CUP.x, -0.12), true)


## Wasserspender: Säule mit Wasserballon (Glas) und blauer Leuchtleiste, davor ein bis zwei Becher.
static func _water_cooler(k: Kit) -> void:
	var spot := k.at_wall(0.8, 0.5)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(COOLER.x, COOLER.y), k.pick_mat(["white", "pale"]), spot, Vector3(-0.1, FLOOR_TOP + COOLER.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(COOLER_TANK.x, COOLER_TANK.y), k.palette["glass"], spot, Vector3(-0.1, FLOOR_TOP + COOLER.y + COOLER_TANK.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP), k.palette["led_blue"], spot, Vector3(-0.1, FLOOR_TOP + 0.55, -COOLER.x - 0.01))
	var cups := k.rng.randi_range(1, 2)
	for i: int in cups:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.2 + i * 0.1, FLOOR_TOP + CUP.y / 2.0, -0.1 + i * 0.08))


## Holo-Tisch: Ablage mit leuchtendem Projektionsfeld, darüber ein oder zwei schwebende Ringe und ein Kern.
## Feld 0,8 und Ringe 1,8 – kein Shader, kein Licht (siehe Kopfkommentar).
static func _holo_table(k: Kit, board_key: String) -> void:
	var spot := k.free_spot(ABLAGE.x, ABLAGE.z) if k.rng.randf() < 0.5 else k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.palette[board_key], spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.plane(PAD), k.palette["pad"], spot, Vector3(0.0, top + 0.005, 0.0))
	k.put(MeshFactory.torus(HOLO_RING.x, HOLO_RING.y), k.palette["holo"], spot, Vector3(0.0, top + 0.18, 0.0))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.torus(HOLO_RING_L.x, HOLO_RING_L.y), k.palette["holo_b"], spot, Vector3(0.0, top + 0.32, 0.0))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.sphere(CORE.x, CORE.y), k.palette["holo"], spot, Vector3(0.0, top + 0.25, 0.0))


## Kabel am Boden: eine Kabelrolle, daneben zwei bis drei liegende Stränge, manchmal eine Kabelbrücke.
static func _floor_cables(k: Kit) -> void:
	var spot := k.free_spot(1.5, 0.7)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.pick_mat(["dark", "pipe"]), spot, Vector3(-0.5, FLOOR_TOP + REEL.y / 2.0, 0.0))
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.pick_mat(["dark", "pipe", "trash"]), spot,
			Vector3(0.25, FLOOR_TOP + STEM.x, -0.2 + i * 0.15), true)
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(BRACKET), k.palette["metal"], spot, Vector3(0.4, FLOOR_TOP + BRACKET.y / 2.0, -0.05))


## Wandkonsole mit Leuchtdioden, darunter ein bis zwei hängende Kabel. Konsole und Kabel bleiben unter der
## Schnittkante der Wände (1,1 m), sonst hinge das Bündel über der Wandoberkante in der Luft.
static func _wall_console(k: Kit, led_key: String) -> void:
	var spot := k.at_wall(CONSOLE.x, 0.25)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CONSOLE), k.pick_mat(["metal", "dark"]), spot, Vector3(0.0, 0.9, 0.08))
	k.put(MeshFactory.box(STRIP), k.palette[led_key], spot, Vector3(-0.1, 0.98, 0.03))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(STRIP), k.pick_mat(["led_amber", "led_red"]), spot, Vector3(0.1, 0.84, 0.03))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot,
			Vector3(-0.1 + i * 0.2, FLOOR_TOP + STEM.y / 2.0 + i * 0.02, 0.05))


## Automat (Getränke, Snacks, in der Bar die Jukebox): Korpus in gewürfelter Farbe, Leuchtfront (1,8 – die
## Fläche ist zu groß für 2,5) und Neonleiste, davor ein Becher oder eine Ware.
static func _vending(k: Kit) -> void:
	var spot := k.at_wall(VENDING.x + 0.3, VENDING.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(VENDING), k.pick_mat(["dark", "metal", "goods_b", "goods_a"]), spot, Vector3(-0.1, FLOOR_TOP + VENDING.y / 2.0, 0.0))
	var front := -VENDING.z / 2.0 - 0.01
	k.put(MeshFactory.box(POSTER), k.panel_mat(), spot, Vector3(-0.1, FLOOR_TOP + 0.62, front))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["neon", "neon_b"]), spot, Vector3(-0.1, FLOOR_TOP + VENDING.y - 0.06, front))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.38, FLOOR_TOP + CUP.y / 2.0, -0.15))
	else:
		k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(0.36, FLOOR_TOP + GOODS.y / 2.0, -0.1))


## Ein oder zwei Plakate an der Wand mit warmer Leuchtleiste darüber (1,04 m: das Oberste unter der
## Schnittkante), manchmal ein Bord darunter.
static func _poster(k: Kit) -> void:
	var n := k.rng.randi_range(1, 2)
	var spot := k.at_wall(0.6 if n == 1 else 1.2, 0.15)
	if spot.is_empty():
		return
	for i: int in n:
		var x := 0.0 if n == 1 else (-0.3 + i * 0.6)
		k.put(MeshFactory.box(POSTER), k.pick_mat(["goods_a", "goods_b", "goods_c", "panel", "panel_b"]), spot, Vector3(x, 0.7, 0.06))
	k.put(MeshFactory.box(STRIP), k.palette["warm"], spot, Vector3(0.0, 0.7 + POSTER.y / 2.0 + 0.04, 0.05))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(BRACKET), k.palette["metal"], spot, Vector3(0.0, 0.7 - POSTER.y / 2.0 - 0.05, 0.02))


## Rollwagen: Bodenplatte auf vier Rädern, darauf je nach Ort Post, eine Kiste, Werkzeug oder Medizin.
static func _trolley(k: Kit, load: String) -> void:
	var spot := k.free_spot(CART.x, CART.z + 0.1)
	if spot.is_empty():
		return
	var body_mat: Material = k.pick_mat(["metal", "dark"])
	if load == "med":
		body_mat = k.palette["white"]
	k.put(MeshFactory.box(CART), body_mat, spot, Vector3(0.0, FLOOR_TOP + 0.12 + CART.y / 2.0, 0.0))
	for i: int in 4:
		var sx := -0.22 if i % 2 == 0 else 0.22
		var sz := -0.15 if i < 2 else 0.15
		k.put(MeshFactory.cylinder(WHEEL.x, WHEEL.y), k.palette["dark"], spot, Vector3(sx, FLOOR_TOP + WHEEL.x, sz), true)
	var top := FLOOR_TOP + 0.12 + CART.y
	match load:
		"mail":
			var n := k.rng.randi_range(1, 2)
			for i: int in n:
				k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(-0.12 + i * 0.2, top + PAPER.y / 2.0, 0.0))
			if k.rng.randf() < 0.5:
				k.put(MeshFactory.box(BOOK), k.pick_mat(GOODS_KEYS), spot, Vector3(0.15, top + BOOK.y / 2.0, 0.0))
		"crate":
			k.put(MeshFactory.box(CRATE_S), k.pick_mat(["crate", "goods_b", "dark"]), spot, Vector3(0.0, top + CRATE_S.y / 2.0, 0.0))
			if k.rng.randf() < 0.5:
				k.put(MeshFactory.box(CRATE_S), k.pick_mat(["crate", "goods_c"]), spot, Vector3(0.0, top + CRATE_S.y * 1.5, 0.0))
		"tools":
			var n := k.rng.randi_range(2, 3)
			for i: int in n:
				k.put(MeshFactory.box(TOOL), k.pick_mat(["metal", "dark", "orange"]), spot, Vector3(-0.15 + i * 0.15, top + TOOL.y / 2.0, 0.0))
		"med":
			k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(-0.08, top + TRAY.y / 2.0, 0.0))
			k.put(MeshFactory.box(BAG), k.pick_mat(["glass", "goods_a"]), spot, Vector3(0.2, top + BAG.y / 2.0, 0.05))
			if k.rng.randf() < 0.5:
				k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.palette["white"], spot, Vector3(0.2, top + BOTTLE.y / 2.0, -0.12))


## Müllecke: Papierkorb, ein bis zwei Müllbeutel, Papier, manchmal ein umgekippter Becher.
static func _trash(k: Kit) -> void:
	var spot := k.at_wall(0.9, 0.6) if k.rng.randf() < 0.6 else k.free_spot(0.9, 0.6)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.pick_mat(["metal", "dark", "trash"]), spot, Vector3(-0.3, FLOOR_TOP + BIN.y / 2.0, 0.05))
	var sacks := k.rng.randi_range(1, 2)
	for i: int in sacks:
		k.put(MeshFactory.sphere(SACK.x, SACK.y), k.palette["trash"], spot, Vector3(0.05 + i * 0.28, FLOOR_TOP + SACK.y * 0.45, -0.05 + i * 0.1))
	k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(-0.05, FLOOR_TOP + PAPER.y / 2.0, -0.2))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.35, FLOOR_TOP + CUP.x, -0.22), true)


## Neon-Schriftzug an der Wand: zwei bis vier Leuchtleisten (waagerecht und senkrecht) in ein oder zwei
## Neonfarben, dazu das dunkle Gehäuse des Trafos. Leisten 3,0 (schmal, dürfen hell sein), unter 1,1 m.
static func _neon_sign(k: Kit) -> void:
	var spot := k.at_wall(1.0, 0.15)
	if spot.is_empty():
		return
	var mat_a: Material = k.pick_mat(["neon", "neon_b"])
	var mat_b: Material = mat_a
	if k.rng.randf() < 0.5:
		mat_b = k.pick_mat(["neon", "neon_b", "warm"])
	var n := k.rng.randi_range(2, 4)
	for i: int in n:
		var x := -0.3 + i * 0.2
		if i % 2 == 0:
			k.put(MeshFactory.box(STRIP), mat_a, spot, Vector3(x, 0.9 + (i % 3) * 0.05, 0.06))
		else:
			k.put(MeshFactory.box(STRIP_V), mat_b, spot, Vector3(x, 0.85, 0.06))
	k.put(MeshFactory.box(HOUSING), k.palette["dark"], spot, Vector3(0.42, 0.72, 0.02))


## Zwei bis drei Gasflaschen mit Ventil an der Wand, eine Kette (liegender Strang) hält sie. Flaschenfarben
## je Ort: Labor grau/blau/weiß, Klinik weiß/grau/blau.
static func _gas_bottles(k: Kit, keys: Array) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(0.3 * n + 0.2, 0.35)
	if spot.is_empty():
		return
	for i: int in n:
		var x := (i - (n - 1) / 2.0) * 0.3
		k.put(MeshFactory.cylinder(GAS.x, GAS.y), k.pick_mat(keys), spot, Vector3(x, FLOOR_TOP + GAS.y / 2.0, 0.0))
		k.put(MeshFactory.cylinder(WARN.x, WARN.y), k.pick_mat(["metal", "dark"]), spot, Vector3(x, FLOOR_TOP + GAS.y + WARN.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.0, 0.7, -0.1), true)


## Ablage mit Tablett voller Reagenzgläser (Glas, Neon, Blutrot gemischt), manchmal eine Flasche daneben.
static func _sample_rack(k: Kit, board_key: String) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.palette[board_key], spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(-0.1, top + TRAY.y / 2.0, 0.0))
	var n := k.rng.randi_range(3, 5)
	for i: int in n:
		k.put(MeshFactory.cylinder(TUBE.x, TUBE.y), k.pick_mat(["glass", "tank", "goods_a"]), spot,
			Vector3(-0.25 + i * 0.08, top + TRAY.y + TUBE.y / 2.0, 0.05 - (i % 2) * 0.1))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["tank", "glass"]), spot, Vector3(0.28, top + BOTTLE.y / 2.0, 0.05))


## Monitor auf einer Säule mit Fußteller – Kurvenschirm (Klinik) oder Messschirm (Labor), Farbe gewürfelt.
static func _screen_pole(k: Kit) -> void:
	var spot := k.free_spot(0.5, 0.5) if k.rng.randf() < 0.5 else k.at_wall(0.5, 0.5)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(POLE.x, POLE.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + POLE.y / 2.0, 0.0))
	k.put(MeshFactory.box(SCREEN), k.screen_mat(), spot, Vector3(0.0, FLOOR_TOP + POLE.y + SCREEN.y / 2.0, 0.0))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.box(STRIP), k.pick_mat(["led_green", "led_amber"]), spot, Vector3(0.0, FLOOR_TOP + POLE.y - 0.1, -0.02))


# ==============================================================================
#  BAUSTEINE – Wohnung
# ==============================================================================

## Sideboard mit Geschirrstapel (ein bis drei Teller), Flasche und Glas.
static func _sideboard_dishes(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["wood", "dark", "pale"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	var plates := k.rng.randi_range(1, 3)
	for i: int in plates:
		k.put(MeshFactory.cylinder(PLATE.x, PLATE.y), k.palette["white"], spot, Vector3(-0.2, top + PLATE.y * (i + 0.5), 0.0))
	k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["glass", "goods_a", "dark"]), spot, Vector3(0.12, top + BOTTLE.y / 2.0, 0.05))
	k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.28, top + GLASS.y / 2.0, -0.05))


## Teppich mit ein bis drei Kissen. Teppich knapp über dem Fußboden (wie im Baukasten), damit nichts flimmert.
static func _rug_cushions(k: Kit) -> void:
	var spot := k.free_spot(RUG.x, RUG.y)
	if spot.is_empty():
		return
	k.put(MeshFactory.plane(RUG), k.pick_mat(["rug", "fabric", "dark"]), spot, Vector3(0.0, FLOOR_TOP + 0.005, 0.0))
	var n := k.rng.randi_range(1, 3)
	var offs := [Vector2(-0.35, 0.2), Vector2(0.3, -0.15), Vector2(0.0, 0.45)]
	for i: int in n:
		var o: Vector2 = offs[i]
		k.put(MeshFactory.box(CUSHION), k.pick_mat(["fabric", "rug", "goods_b", "goods_c"]), spot, Vector3(o.x, FLOOR_TOP + CUSHION.y / 2.0, o.y))


## Bücherstapel an der Wand: drei bis fünf Bücher in wechselnden Farben, eines liegt quer daneben.
static func _book_stack(k: Kit) -> void:
	var spot := k.at_wall(0.6, 0.35)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(3, 5)
	for i: int in n:
		k.put(MeshFactory.box(BOOK), k.pick_mat(["goods_a", "goods_b", "goods_c", "dark", "white"]), spot,
			Vector3(-0.1 + (i % 2) * 0.02, FLOOR_TOP + BOOK.y * (i + 0.5), 0.0))
	k.put(MeshFactory.box(BOOK), k.pick_mat(GOODS_KEYS), spot, Vector3(0.16, FLOOR_TOP + BOOK.y / 2.0, 0.04))


## Stuhl mit Lehne, darüber hängt Kleidung (halb davor, halb dahinter).
static func _chair_cloth(k: Kit) -> void:
	var spot := k.free_spot(CHAIR.x, CHAIR.z)
	if spot.is_empty():
		return
	var chair_mat: Material = k.pick_mat(["wood", "dark", "metal"])
	k.put(MeshFactory.box(CHAIR), chair_mat, spot, Vector3(0.0, FLOOR_TOP + CHAIR.y / 2.0, 0.0))
	k.put(MeshFactory.box(BACKREST), chair_mat, spot, Vector3(0.0, FLOOR_TOP + CHAIR.y + BACKREST.y / 2.0, 0.2))
	k.put(MeshFactory.box(CLOTH), k.pick_mat(["fabric", "goods_b", "white", "goods_c"]), spot, Vector3(0.0, FLOOR_TOP + CHAIR.y + BACKREST.y / 2.0, 0.14))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(SHOE), k.pick_mat(["dark", "white"]), spot, Vector3(0.1, FLOOR_TOP + SHOE.y / 2.0, -0.35))


## Bild an der Wand, knapp UNTER deren Schnittkante: Die geöffnete Etage zeigt jede Wand nur
## interior_kit.CUTAWAY_WALL_HEIGHT = 1,1 m hoch, darüber hätte das Bild nichts mehr hinter sich.
static func _picture(k: Kit) -> void:
	var spot := k.at_wall(PICTURE.x, 0.2)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(PICTURE), k.pick_mat(["goods_b", "goods_a", "panel", "dark", "plant"]), spot, Vector3(0.0, 0.8, 0.08))
	k.put(MeshFactory.box(STRIP), k.palette["warm"], spot, Vector3(0.0, 0.8 + PICTURE.y / 2.0 + 0.04, 0.06))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(BRACKET), k.pick_mat(["wood", "metal"]), spot, Vector3(0.0, 0.8 - PICTURE.y / 2.0 - 0.06, 0.04))


## Partyreste am Boden: zwei bis drei Flaschen (eine liegt), Gläser, manchmal ein Aschenbecher.
static func _party_leftovers(k: Kit) -> void:
	var spot := k.free_spot(0.9, 0.6)
	if spot.is_empty():
		return
	var bottles := k.rng.randi_range(2, 3)
	for i: int in bottles:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["glass", "goods_a", "dark"]), spot,
			Vector3(-0.3 + i * 0.22, FLOOR_TOP + BOTTLE.y / 2.0, -0.1 + (i % 2) * 0.15))
	k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["glass", "goods_a"]), spot, Vector3(0.15, FLOOR_TOP + BOTTLE.x, 0.2), true)
	var glasses := k.rng.randi_range(1, 2)
	for i: int in glasses:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.32 - i * 0.12, FLOOR_TOP + GLASS.y / 2.0, -0.18 + i * 0.1))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.cylinder(ASHTRAY.x, ASHTRAY.y), k.palette["metal"], spot, Vector3(-0.35, FLOOR_TOP + ASHTRAY.y / 2.0, 0.2))


## Wäsche: Korb an der Wand, darauf ein bis drei gefaltete Stapel in wechselnden Farben, Schuhe daneben.
static func _laundry(k: Kit) -> void:
	var spot := k.at_wall(0.9, 0.5)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(BASKET), k.pick_mat(["pale", "white", "goods_b"]), spot, Vector3(-0.15, FLOOR_TOP + BASKET.y / 2.0, 0.0))
	var n := k.rng.randi_range(1, 3)
	for i: int in n:
		k.put(MeshFactory.box(CUSHION), k.pick_mat(["fabric", "goods_b", "white", "goods_c"]), spot,
			Vector3(-0.15 + (i % 2) * 0.03, FLOOR_TOP + BASKET.y + CUSHION.y * (i + 0.5), 0.02 * i))
	var shoes := k.rng.randi_range(1, 2)
	for i: int in shoes:
		k.put(MeshFactory.box(SHOE), k.pick_mat(["dark", "white", "goods_a"]), spot, Vector3(0.22 + i * 0.14, FLOOR_TOP + SHOE.y / 2.0, 0.02))


## Lowboard mit Fernseher (Leuchtfront 1,8: 0,45 m² Fläche), Receiver, Buch, Becher.
static func _tv_board(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE_LOW.x, ABLAGE_LOW.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE_LOW), k.pick_mat(["wood", "dark", "pale"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE_LOW.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE_LOW.y
	k.put(MeshFactory.box(SCREEN_WIDE), k.panel_mat(), spot, Vector3(0.0, top + SCREEN_WIDE.y / 2.0 + 0.02, 0.12))
	k.put(MeshFactory.box(TILL), k.palette["dark"], spot, Vector3(-0.3, top + TILL.y / 2.0, -0.04))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(BOOK), k.pick_mat(GOODS_KEYS), spot, Vector3(0.35, top + BOOK.y / 2.0, -0.04))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(CUP.x, CUP.y), k.palette["white"], spot, Vector3(0.15, top + CUP.y / 2.0, -0.1))


## Schuhe und Taschen an der Wand neben der Tür: zwei bis vier Paar, eine Tasche.
static func _shoes_bags(k: Kit) -> void:
	var spot := k.at_wall(1.0, 0.4)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(2, 4)
	for i: int in n:
		k.put(MeshFactory.box(SHOE), k.pick_mat(["dark", "white", "goods_a", "trash"]), spot,
			Vector3(-0.38 + i * 0.16 + (i % 2) * 0.02, FLOOR_TOP + SHOE.y / 2.0, 0.05 - (i % 2) * 0.06))
	k.put(MeshFactory.box(BAG_S), k.pick_mat(["fabric", "goods_b", "dark"]), spot, Vector3(0.36, FLOOR_TOP + BAG_S.y / 2.0, 0.02))


# ==============================================================================
#  BAUSTEINE – Labor
# ==============================================================================

## Werkbank mit Glaskolben, ein bis zwei Flaschen und Glas – Kolben und Flaschen leuchten (Glas oder Neon).
static func _bench_glass(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["pale", "white", "metal"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.sphere(FLASK.x, FLASK.y), k.pick_mat(["glass", "tank"]), spot, Vector3(-0.22, top + FLASK.y / 2.0, 0.0))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["tank", "glass", "goods_b"]), spot, Vector3(0.0 + i * 0.12, top + BOTTLE.y / 2.0, 0.05 - i * 0.12))
	k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["glass"], spot, Vector3(0.25, top + GLASS.y / 2.0, -0.05))


## Schläuche an der Wand: zwei bis drei senkrechte Stränge vom Boden, einer liegt quer darüber. Alles
## bleibt unter der Schnittkante der Wände (1,1 m) – darüber hinge es an nichts mehr.
static func _wall_hoses(k: Kit) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(0.25 * n + 0.15, 0.25)
	if spot.is_empty():
		return
	var mat: Material = k.pick_mat(["pipe", "metal", "dark"])
	for i: int in n:
		var x := (i - (n - 1) / 2.0) * 0.24
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), mat, spot, Vector3(x, FLOOR_TOP + STEM.y / 2.0, 0.06))
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), mat, spot, Vector3(0.0, 0.95, 0.06), true)
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(WARN.x, WARN.y), k.pick_mat(["led_green", "led_amber"]), spot, Vector3(0.0, 1.02, 0.06))


## Ein bis drei gestapelte Probenkisten, davor eine Leuchtdiode.
static func _led_crates(k: Kit) -> void:
	var spot := k.free_spot(CRATE_S.x, CRATE_S.z) if k.rng.randf() < 0.6 else k.at_wall(CRATE_S.x, CRATE_S.z)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(1, 3)
	var mat: Material = k.pick_mat(["metal", "white", "pale"])
	for i: int in n:
		k.put(MeshFactory.box(CRATE_S), mat, spot, Vector3(0.0, FLOOR_TOP + CRATE_S.y * (i + 0.5), 0.0))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_green", "led_blue", "led_amber"]), spot,
		Vector3(0.0, FLOOR_TOP + CRATE_S.y * (n - 0.3), -CRATE_S.z / 2.0 - 0.01))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(SIGN), k.pick_mat(["goods_c", "white"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_S.y * 0.5, -CRATE_S.z / 2.0 - 0.01))


## Probentank: Sockel, leuchtender Zylinder (Neon 2,0, kit-"tank"), Deckel, Leuchtdiode; manchmal
## schwebt etwas darin.
static func _specimen_tank(k: Kit) -> void:
	var spot := k.free_spot(0.7, 0.7)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(TANK_BASE.x, TANK_BASE.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + TANK_BASE.y / 2.0, 0.0))
	var y0 := FLOOR_TOP + TANK_BASE.y
	k.put(MeshFactory.cylinder(TANK.x, TANK.y), k.pick_mat(["tank", "glass"]), spot, Vector3(0.0, y0 + TANK.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(TANK_CAP.x, TANK_CAP.y), k.palette["dark"], spot, Vector3(0.0, y0 + TANK.y + TANK_CAP.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_green", "led_amber"]), spot, Vector3(0.0, FLOOR_TOP + 0.08, -TANK_BASE.x - 0.01))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.sphere(CORE.x, CORE.y), k.palette["holo"], spot, Vector3(0.0, y0 + TANK.y / 2.0, 0.0))


## Zentrifuge auf der Werkbank mit Leuchtdiode und Steuergerät, manchmal ein Reagenzglas.
static func _centrifuge(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["pale", "white"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.box(CENTRIFUGE), k.pick_mat(["metal", "white", "pale"]), spot, Vector3(-0.12, top + CENTRIFUGE.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_green", "led_blue", "led_amber"]), spot, Vector3(-0.12, top + 0.1, -CENTRIFUGE.z / 2.0 - 0.01))
	k.put(MeshFactory.box(HOUSING), k.palette["dark"], spot, Vector3(0.28, top + HOUSING.y / 2.0, 0.05))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(TUBE.x, TUBE.y), k.pick_mat(["glass", "tank"]), spot, Vector3(0.28, top + TUBE.y / 2.0, -0.12))


## Gefahrgut: gelbe Tonne, Kiste, rote Warnleiste und Warnschild an der Wand.
static func _biohazard(k: Kit) -> void:
	var spot := k.at_wall(0.9, 0.45)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.palette["goods_c"], spot, Vector3(-0.25, FLOOR_TOP + BIN.y / 2.0, 0.0))
	k.put(MeshFactory.box(CRATE_S), k.pick_mat(["goods_a", "goods_c", "white"]), spot, Vector3(0.2, FLOOR_TOP + CRATE_S.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP), k.palette["led_red"], spot, Vector3(0.0, 0.9, 0.2))
	k.put(MeshFactory.box(SIGN), k.pick_mat(["goods_c", "led_amber"]), spot, Vector3(0.2, 0.72, 0.2))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(STRIP), k.palette["led_red"], spot, Vector3(0.2, FLOOR_TOP + CRATE_S.y * 0.7, -CRATE_S.z / 2.0 - 0.01))


# ==============================================================================
#  BAUSTEINE – Lager
# ==============================================================================

## Palette mit zwei bis drei Kisten in gewürfelten Farben.
static func _pallet_crates(k: Kit) -> void:
	var spot := k.free_spot(PALLET.x, PALLET.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(PALLET), k.pick_mat(["wood", "crate"]), spot, Vector3(0.0, FLOOR_TOP + PALLET.y / 2.0, 0.0))
	var top := FLOOR_TOP + PALLET.y
	k.put(MeshFactory.box(CRATE_L), k.pick_mat(["crate", "dark", "goods_b"]), spot, Vector3(-0.18, top + CRATE_L.y / 2.0, 0.0))
	k.put(MeshFactory.box(CRATE_S), k.pick_mat(["goods_b", "crate", "goods_c"]), spot, Vector3(0.28, top + CRATE_S.y / 2.0, 0.1))
	if k.rng.randf() < 0.7:
		k.put(MeshFactory.box(CRATE_S), k.pick_mat(["crate", "goods_a"]), spot, Vector3(0.28, top + CRATE_S.y * 1.5, 0.1))
	if k.rng.randf() < 0.3:
		k.put(MeshFactory.box(STRIP), k.palette["led_amber"], spot, Vector3(-0.18, top + CRATE_L.y - 0.1, -CRATE_L.z / 2.0 - 0.01))


## Werkbank mit zwei bis vier Werkzeugen, manchmal eine Kabelrolle obenauf.
static func _workbench_tools(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["metal", "dark", "wood"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	var n := k.rng.randi_range(2, 4)
	for i: int in n:
		k.put(MeshFactory.box(TOOL), k.pick_mat(["metal", "dark", "orange"]), spot,
			Vector3(-0.27 + i * 0.18, top + TOOL.y / 2.0, 0.05 - (i % 2) * 0.12))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.palette["dark"], spot, Vector3(0.22, top + REEL.y / 2.0, 0.1))


## Kabel hängen an einer Wandkonsole, nicht an der Decke: Über der Schnitthöhe der Wände (1,1 m) ist
## nichts mehr, woran sie hängen könnten – also sitzt auch die KONSOLE darunter. Die Stränge enden kurz
## über dem Boden, jeder ein Stück höher als der vorige.
static func _hanging_cables(k: Kit) -> void:
	var spot := k.at_wall(BRACKET.x, 0.3)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(BRACKET), k.palette["metal"], spot, Vector3(0.0, 1.0, 0.06))
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.pick_mat(["dark", "pipe"]), spot,
			Vector3(-0.08 * (n - 1) + i * 0.16, FLOOR_TOP + STEM.y / 2.0 + i * 0.02, 0.04))


## Fass mit Kabelrolle und Leuchtleiste.
static func _barrel_reel(k: Kit) -> void:
	var spot := k.free_spot(BARREL.x * 2.0 + 0.3, BARREL.x * 2.0)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(BARREL.x, BARREL.y), k.pick_mat(["metal", "goods_a", "dark", "goods_c"]), spot, Vector3(-0.1, FLOOR_TOP + BARREL.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.palette["dark"], spot, Vector3(0.4, FLOOR_TOP + REEL.y / 2.0, 0.1))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_amber", "led_red"]), spot, Vector3(-0.1, FLOOR_TOP + BARREL.y * 0.8, -BARREL.x - 0.01))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(TOOL), k.palette["metal"], spot, Vector3(-0.1, FLOOR_TOP + BARREL.y + TOOL.y / 2.0, 0.0))


## Werkzeugwand: Lochplatte, daran drei bis fünf Werkzeuge, davor manchmal eine Kabelrolle.
static func _tool_wall(k: Kit) -> void:
	var spot := k.at_wall(PEGBOARD.x, 0.6)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(PEGBOARD), k.pick_mat(["dark", "crate", "metal"]), spot, Vector3(0.0, 0.7, 0.27))
	var n := k.rng.randi_range(3, 5)
	for i: int in n:
		var x := -0.3 + i * (0.6 / (n - 1))
		k.put(MeshFactory.box(TOOL), k.pick_mat(["metal", "dark", "orange"]), spot, Vector3(x, 0.55 + (i % 2) * 0.25, 0.2))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + REEL.y / 2.0, -0.05))


## Kistenturm: ein bis zwei große Kisten, darauf ein bis zwei kleine, manchmal eine Leuchtleiste.
static func _crate_tower(k: Kit) -> void:
	var spot := k.free_spot(CRATE_L.x + 0.1, CRATE_L.z) if k.rng.randf() < 0.5 else k.at_wall(CRATE_L.x + 0.1, CRATE_L.z)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(CRATE_L), k.pick_mat(["crate", "dark", "goods_b", "metal"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_L.y * (i + 0.5), 0.0))
	var top := FLOOR_TOP + CRATE_L.y * n
	var small := 1 if n == 2 else k.rng.randi_range(1, 2)
	for i: int in small:
		var x := 0.0 if small == 1 else (-0.15 + i * 0.3)
		k.put(MeshFactory.box(CRATE_S), k.pick_mat(["crate", "goods_a", "goods_c"]), spot, Vector3(x, top + CRATE_S.y / 2.0, 0.0))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(STRIP), k.palette["led_amber"], spot, Vector3(0.0, top - 0.1, -CRATE_L.z / 2.0 - 0.01))


## Kabeltrommeln stehen auf der Kante (liegende Zylinder), ein Strang liegt davor, manchmal eine flach.
static func _cable_drums(k: Kit) -> void:
	var spot := k.free_spot(1.1, 1.0)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.pick_mat(["dark", "crate", "pipe"]), spot,
			Vector3(-0.35 + i * 0.35, FLOOR_TOP + REEL.x, 0.0), true)
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + STEM.x, -0.4), true)
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + REEL.y / 2.0, 0.4))


## Fassreihe an der Wand: zwei bis drei Fässer in wechselnden Farben, Leuchtleiste am ersten, manchmal eine
## Kiste obenauf.
static func _barrel_row(k: Kit) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(0.65 * n, 0.65)
	if spot.is_empty():
		return
	var first := -(n - 1) / 2.0 * 0.65
	for i: int in n:
		k.put(MeshFactory.cylinder(BARREL.x, BARREL.y), k.pick_mat(["metal", "goods_a", "dark", "goods_c"]), spot,
			Vector3(first + i * 0.65, FLOOR_TOP + BARREL.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_amber", "led_red"]), spot, Vector3(first, FLOOR_TOP + BARREL.y * 0.8, -BARREL.x - 0.01))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(CRATE_S), k.palette["crate"], spot, Vector3(first, FLOOR_TOP + BARREL.y + CRATE_S.y / 2.0, 0.0))


## Säcke: drei am Boden, manchmal ein vierter obenauf.
static func _sacks(k: Kit) -> void:
	var spot := k.free_spot(1.0, 0.9) if k.rng.randf() < 0.5 else k.at_wall(1.0, 0.9)
	if spot.is_empty():
		return
	var mat: Material = k.pick_mat(["crate", "pale", "dark", "goods_c"])
	var offs := [Vector2(-0.28, -0.15), Vector2(0.28, -0.15), Vector2(0.0, 0.25)]
	for i: int in 3:
		var o: Vector2 = offs[i]
		k.put(MeshFactory.sphere(SACK.x, SACK.y), mat, spot, Vector3(o.x, FLOOR_TOP + SACK.y * 0.45, o.y))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.sphere(SACK.x, SACK.y), k.pick_mat(["crate", "pale"]), spot, Vector3(0.0, FLOOR_TOP + SACK.y * 1.25, 0.0))


## Spinde: zwei bis drei nebeneinander mit Namensschild oder Schlossleuchte, manchmal Schuhe davor.
static func _lockers(k: Kit) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(LOCKER.x * n + 0.05, LOCKER.z + 0.3)
	if spot.is_empty():
		return
	var mat: Material = k.pick_mat(["metal", "dark", "goods_b", "mint"])
	var first := -(n - 1) / 2.0 * LOCKER.x
	for i: int in n:
		var x := first + i * LOCKER.x
		k.put(MeshFactory.box(LOCKER), mat, spot, Vector3(x, FLOOR_TOP + LOCKER.y / 2.0, 0.15))
		k.put(MeshFactory.box(SIGN), k.pick_mat(["white", "led_green", "led_red"]), spot, Vector3(x, FLOOR_TOP + 0.85, 0.15 - LOCKER.z / 2.0 - 0.01))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(SHOE), k.palette["dark"], spot, Vector3(first, FLOOR_TOP + SHOE.y / 2.0, -0.25))


## Ladegerät an der Wand mit Leuchtleiste, Ladekabel am Boden und ein bis zwei Warnkegeln.
static func _charger(k: Kit) -> void:
	var spot := k.at_wall(1.0, 0.8)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CHARGER), k.pick_mat(["dark", "metal", "goods_c"]), spot, Vector3(-0.2, FLOOR_TOP + CHARGER.y / 2.0, 0.2))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_amber", "led_green"]), spot, Vector3(-0.2, FLOOR_TOP + CHARGER.y - 0.1, 0.2 - CHARGER.z / 2.0 - 0.01))
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + STEM.x, -0.1), true)
	var cones := k.rng.randi_range(1, 2)
	for i: int in cones:
		k.put(MeshFactory.tapered_cylinder(CONE.x, CONE.y, CONE.z), k.palette["orange"], spot,
			Vector3(0.3, FLOOR_TOP + CONE.z / 2.0, 0.2 - i * 0.45))


# ==============================================================================
#  BAUSTEINE – Bar und Club
# ==============================================================================

## Tresenstück mit drei bis fünf Flaschen (die Farbe wechselt, das Mesh bleibt) und ein bis zwei Gläsern.
static func _bottle_row(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["dark", "wood"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	var n := k.rng.randi_range(3, 5)
	for i: int in n:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["glass", "goods_a", "tank", "dark"]), spot,
			Vector3(-0.3 + i * (0.6 / (n - 1)), top + BOTTLE.y / 2.0, 0.08))
	var glasses := k.rng.randi_range(1, 2)
	for i: int in glasses:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.3 - i * 0.14, top + GLASS.y / 2.0, -0.1))


## Stehtisch mit Aschenbecher und ein bis drei Gläsern, manchmal eine Flasche.
static func _stand_table(k: Kit) -> void:
	var spot := k.free_spot(TOP.x * 2.0, TOP.x * 2.0)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + STEM.y / 2.0, 0.0))
	var top := FLOOR_TOP + STEM.y
	k.put(MeshFactory.cylinder(TOP.x, TOP.y), k.pick_mat(["dark", "wood", "metal"]), spot, Vector3(0.0, top + TOP.y / 2.0, 0.0))
	var y := top + TOP.y
	k.put(MeshFactory.cylinder(ASHTRAY.x, ASHTRAY.y), k.palette["metal"], spot, Vector3(0.0, y + ASHTRAY.y / 2.0, -0.05))
	var n := k.rng.randi_range(1, 3)
	for i: int in n:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(-0.16 + i * 0.16, y + GLASS.y / 2.0, 0.12))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["glass", "goods_a"]), spot, Vector3(0.14, y + BOTTLE.y / 2.0, -0.08))


## Ein bis zwei Lautsprecher an der Wand, jeder mit Neonleiste (Farbe gewürfelt), manchmal ein Kabel.
static func _speakers(k: Kit) -> void:
	var n := k.rng.randi_range(1, 2)
	var spot := k.at_wall(SPEAKER.x * n + 0.1, SPEAKER.z)
	if spot.is_empty():
		return
	var strip_mat: Material = k.pick_mat(["neon", "neon_b"])
	for i: int in n:
		var x := (i - (n - 1) / 2.0) * (SPEAKER.x + 0.05)
		k.put(MeshFactory.box(SPEAKER), k.pick_mat(["dark", "trash"]), spot, Vector3(x, FLOOR_TOP + SPEAKER.y / 2.0, 0.0))
		k.put(MeshFactory.box(STRIP), strip_mat, spot, Vector3(x, FLOOR_TOP + SPEAKER.y - 0.1, -SPEAKER.z / 2.0 - 0.01))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + STEM.x, -SPEAKER.z / 2.0 + 0.08), true)


## Bühnenscheinwerfer auf einer Stange: Was leuchtet, ist die Scheibe, nicht ein echtes Licht.
static func _stage_light(k: Kit) -> void:
	var spot := k.free_spot(0.5, 0.5)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(STAND.x, STAND.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + STAND.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(HEAD.x, HEAD.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + STAND.y, 0.0), true)
	k.put(MeshFactory.cylinder(LENS.x, LENS.y), k.pick_mat(["neon", "neon_b", "warm"]), spot, Vector3(0.0, FLOOR_TOP + STAND.y, HEAD.y / 2.0), true)
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + STEM.x, 0.15), true)


## Zwei Barhocker nebeneinander (Fußteller, Säule, Sitz), manchmal ein Glas am Boden.
static func _bar_stools(k: Kit) -> void:
	var spot := k.free_spot(1.0, 0.5)
	if spot.is_empty():
		return
	var seat_mat: Material = k.pick_mat(["fabric", "dark", "goods_a"])
	for i: int in 2:
		var x := -0.25 + i * 0.5
		k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["dark"], spot, Vector3(x, FLOOR_TOP + DISC.y / 2.0, 0.0))
		k.put(MeshFactory.cylinder(STOOL_POST.x, STOOL_POST.y), k.palette["metal"], spot, Vector3(x, FLOOR_TOP + STOOL_POST.y / 2.0, 0.0))
		k.put(MeshFactory.cylinder(SEAT.x, SEAT.y), seat_mat, spot, Vector3(x, FLOOR_TOP + STOOL_POST.y + SEAT.y / 2.0, 0.0))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.0, FLOOR_TOP + GLASS.y / 2.0, -0.2))


## Bierfässer an der Wand: zwei bis drei, Schlauch quer darüber, manchmal eines obenauf gestapelt.
static func _kegs(k: Kit) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(0.45 * n + 0.1, 0.5)
	if spot.is_empty():
		return
	var first := -(n - 1) / 2.0 * 0.45
	for i: int in n:
		k.put(MeshFactory.cylinder(KEG.x, KEG.y), k.pick_mat(["metal", "dark", "pale"]), spot, Vector3(first + i * 0.45, FLOOR_TOP + KEG.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["pipe"], spot, Vector3(0.0, FLOOR_TOP + KEG.y + STEM.x, 0.05), true)
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(KEG.x, KEG.y), k.palette["metal"], spot, Vector3(first, FLOOR_TOP + KEG.y * 1.5, 0.0))


## Mischpult: dunkle Ablage mit zwei Decks, Schirm und Neonleiste an der Front, manchmal ein Glas.
static func _dj_desk(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z) if k.rng.randf() < 0.5 else k.free_spot(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	for i: int in 2:
		k.put(MeshFactory.box(KEYS), k.pick_mat(["dark", "metal"]), spot, Vector3(-0.2 + i * 0.4, top + KEYS.y / 2.0, -0.05))
	k.put(MeshFactory.box(SCREEN), k.screen_mat(), spot, Vector3(0.0, top + SCREEN.y / 2.0, 0.15))
	k.put(MeshFactory.box(STRIP), k.pick_mat(["neon", "neon_b"]), spot, Vector3(0.0, FLOOR_TOP + 0.35, -ABLAGE.z / 2.0 - 0.01))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.32, top + GLASS.y / 2.0, 0.1))


## Leuchtkachel im Boden: eine Fläche in Neon (1,8 wie die Tanzfläche des Baukastens) mit zwei Kantenleisten,
## manchmal ein stehen gelassenes Glas.
static func _dance_tile(k: Kit) -> void:
	var spot := k.free_spot(RUG.x, RUG.y)
	if spot.is_empty():
		return
	k.put(MeshFactory.plane(RUG), k.pick_mat(["holo", "holo_b"]), spot, Vector3(0.0, FLOOR_TOP + 0.005, 0.0))
	var edge_mat: Material = k.pick_mat(["neon", "neon_b"])
	for i: int in 2:
		k.put(MeshFactory.box(EDGE), edge_mat, spot, Vector3(0.0, FLOOR_TOP + EDGE.y / 2.0, -0.77 + i * 1.54))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["white"], spot, Vector3(0.5, FLOOR_TOP + GLASS.y / 2.0, 0.3))


# ==============================================================================
#  BAUSTEINE – Laden
# ==============================================================================

## Auslage: Tisch mit zwei bis drei Waren und leuchtendem Preisschild an der Front.
static func _display_table(k: Kit) -> void:
	var spot := k.free_spot(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["pale", "white", "wood"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		var x := (i - (n - 1) / 2.0) * 0.26
		k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(x, top + GOODS.y / 2.0, 0.0))
	k.put(MeshFactory.box(SIGN), k.screen_mat(), spot, Vector3(0.0, top + 0.3, -ABLAGE.z / 2.0 - 0.01))


## Zwei bis vier gestapelte Einkaufskörbe an der Wand.
static func _basket_stack(k: Kit) -> void:
	var spot := k.at_wall(BASKET.x, BASKET.z)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(2, 4)
	var mat_a: Material = k.pick_mat(GOODS_KEYS)
	var mat_b: Material = k.pick_mat(["goods_b", "goods_c", "dark"])
	for i: int in n:
		k.put(MeshFactory.box(BASKET), mat_a if i % 2 == 0 else mat_b, spot,
			Vector3(0.0, FLOOR_TOP + BASKET.y * (i + 0.5) - i * 0.06, 0.0))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(0.0, FLOOR_TOP + BASKET.y * n - (n - 1) * 0.06 + GOODS.y / 2.0, 0.0))


## Preisschilder an der Wand, knapp unter deren Schnittkante (1,1 m) – leuchtend, sonst verschwinden sie
## im Gegenlicht. Zwei bis drei, Farben gewürfelt.
static func _price_signs(k: Kit) -> void:
	var n := k.rng.randi_range(2, 3)
	var spot := k.at_wall(0.32 * n + 0.1, 0.25)
	if spot.is_empty():
		return
	for i: int in n:
		var x := (i - (n - 1) / 2.0) * 0.32
		k.put(MeshFactory.box(SIGN), k.pick_mat(["screen", "screen_b", "panel"]), spot, Vector3(x, 0.9 + (i % 2) * 0.08, 0.1))
	k.put(MeshFactory.box(STRIP), k.palette["warm"], spot, Vector3(0.0, 1.04, 0.1))


## Warenkiste an der Wand mit zwei Waren und Preisschild.
static func _crate_goods(k: Kit) -> void:
	var spot := k.at_wall(CRATE_L.x, CRATE_L.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CRATE_L), k.pick_mat(["crate", "dark", "pale"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_L.y / 2.0, 0.0))
	var top := FLOOR_TOP + CRATE_L.y
	for i: int in 2:
		k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(-0.14 + i * 0.28, top + GOODS.y / 2.0, 0.0))
	k.put(MeshFactory.box(SIGN), k.screen_mat(), spot, Vector3(0.0, top + 0.3, -0.1))


## Schaufensterpuppe: Fußteller, Pfosten, Torso in Kleidfarbe, Kopf – manchmal ein Preisschild am Fuß.
static func _mannequin(k: Kit) -> void:
	var spot := k.free_spot(0.6, 0.6) if k.rng.randf() < 0.5 else k.at_wall(0.6, 0.6)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.pick_mat(["dark", "metal"]), spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(POST.x, POST.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + DISC.y + POST.y / 2.0, 0.0))
	var y0 := FLOOR_TOP + DISC.y + POST.y
	k.put(MeshFactory.box(TORSO), k.pick_mat(["fabric", "goods_b", "goods_c", "white", "dark"]), spot, Vector3(0.0, y0 + TORSO.y / 2.0, 0.0))
	k.put(MeshFactory.sphere(HEAD_S.x, HEAD_S.y), k.palette["pale"], spot, Vector3(0.0, y0 + TORSO.y + HEAD_S.y / 2.0, 0.0))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(SIGN), k.screen_mat(), spot, Vector3(0.0, FLOOR_TOP + 0.3, -0.2))


## Körbe am Boden, wie sie Kunden stehen lassen: zwei bis drei, eine Ware, manchmal Papier.
static func _baskets_floor(k: Kit) -> void:
	var spot := k.free_spot(1.0, 0.8)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		k.put(MeshFactory.box(BASKET), k.pick_mat(["goods_b", "goods_c", "goods_a", "dark"]), spot,
			Vector3(-0.3 + i * 0.3, FLOOR_TOP + BASKET.y / 2.0, -0.15 + (i % 2) * 0.3))
	k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(0.35, FLOOR_TOP + GOODS.y / 2.0, 0.2))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(-0.35, FLOOR_TOP + PAPER.y / 2.0, 0.25))


## Kleiderstange: zwei Pfosten, Stange quer (1,03 m – knapp unter der Schnittkante), zwei bis vier
## Kleidungsstücke in wechselnden Farben.
static func _clothes_rack(k: Kit) -> void:
	var spot := k.free_spot(1.2, 0.5)
	if spot.is_empty():
		return
	for i: int in 2:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["metal"], spot, Vector3(-0.5 + i * 1.0, FLOOR_TOP + STEM.y / 2.0, 0.0))
	var rail_y := FLOOR_TOP + STEM.y + POLE.x
	k.put(MeshFactory.cylinder(POLE.x, POLE.y), k.palette["metal"], spot, Vector3(0.0, rail_y, 0.0), true)
	var n := k.rng.randi_range(2, 4)
	for i: int in n:
		k.put(MeshFactory.box(CLOTH), k.pick_mat(["fabric", "goods_b", "goods_c", "white", "dark"]), spot,
			Vector3(-0.35 + i * (0.7 / maxi(n - 1, 1)), rail_y - 0.05 - CLOTH.y / 2.0, 0.0))


## Warenstapel am Boden: drei bis vier Kisten Ware, manchmal eine fünfte obenauf, Preisschild davor.
static func _goods_stack(k: Kit) -> void:
	var spot := k.free_spot(0.7, 0.7) if k.rng.randf() < 0.5 else k.at_wall(0.7, 0.7)
	if spot.is_empty():
		return
	var mat: Material = k.pick_mat(GOODS_KEYS)
	var offs := [Vector2(-0.14, -0.14), Vector2(0.14, -0.14), Vector2(-0.14, 0.14), Vector2(0.14, 0.14)]
	var n := k.rng.randi_range(3, 4)
	for i: int in n:
		var o: Vector2 = offs[i]
		var m: Material = mat if i % 2 == 0 else k.pick_mat(GOODS_KEYS)
		k.put(MeshFactory.box(GOODS), m, spot, Vector3(o.x, FLOOR_TOP + GOODS.y / 2.0, o.y))
	if n == 4 and k.rng.randf() < 0.6:
		k.put(MeshFactory.box(GOODS), mat, spot, Vector3(0.0, FLOOR_TOP + GOODS.y * 1.5, 0.0))
	k.put(MeshFactory.box(SIGN), k.screen_mat(), spot, Vector3(0.0, FLOOR_TOP + 0.3, -0.3))


## Kasse: Ablage mit Kassengerät, Schirm, Tastatur und Holo-Ring (Preisprojektion), manchmal Papier.
static func _cash_desk(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z) if k.rng.randf() < 0.5 else k.free_spot(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["pale", "dark", "wood"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.box(TILL), k.palette["dark"], spot, Vector3(-0.22, top + TILL.y / 2.0, 0.0))
	k.put(MeshFactory.box(SCREEN), k.screen_mat(), spot, Vector3(-0.22, top + TILL.y + SCREEN.y / 2.0, 0.05))
	k.put(MeshFactory.box(KEYS), k.palette["dark"], spot, Vector3(0.2, top + KEYS.y / 2.0, -0.1))
	k.put(MeshFactory.torus(HOLO_RING.x, HOLO_RING.y), k.palette["holo"], spot, Vector3(0.22, top + 0.15, 0.08))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(0.25, top + PAPER.y / 2.0, 0.12))


## Verpackungsmüll an der Wand: offene Kiste, Papier, Mülleimer, manchmal eine Ware obenauf.
static func _packaging(k: Kit) -> void:
	var spot := k.at_wall(1.0, 0.6)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CRATE_S), k.palette["crate"], spot, Vector3(-0.25, FLOOR_TOP + CRATE_S.y / 2.0, 0.05))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(PAPER), k.palette["white"], spot, Vector3(0.05 + i * 0.15, FLOOR_TOP + PAPER.y / 2.0, -0.15 + i * 0.12))
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.pick_mat(["metal", "trash"]), spot, Vector3(0.35, FLOOR_TOP + BIN.y / 2.0, 0.1))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(GOODS), k.pick_mat(GOODS_KEYS), spot, Vector3(-0.25, FLOOR_TOP + CRATE_S.y + GOODS.y / 2.0, 0.05))


# ==============================================================================
#  BAUSTEINE – Klinik
# ==============================================================================

## Infusionsständer mit ein bis zwei Beuteln (klar oder Blut).
static func _iv_stand(k: Kit) -> void:
	var spot := k.free_spot(0.5, 0.5)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(STAND.x, STAND.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + STAND.y / 2.0, 0.0))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(BAG), k.pick_mat(["glass", "glass", "goods_a"]), spot, Vector3(0.1 - i * 0.2, FLOOR_TOP + STAND.y - BAG.y - i * 0.04, 0.0))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.cylinder(WHEEL.x, WHEEL.y), k.palette["dark"], spot, Vector3(0.14, FLOOR_TOP + WHEEL.x, 0.0), true)


## Rollhocker: Fußteller, kurzer Pfosten, Sitz (Farbe gewürfelt), manchmal ein Tablett am Boden daneben.
static func _stool(k: Kit) -> void:
	var spot := k.free_spot(SEAT.x * 2.0 + 0.2, SEAT.x * 2.0)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(POST.x, POST.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + POST.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(SEAT.x, SEAT.y), k.pick_mat(["fabric", "mint", "dark"]), spot, Vector3(0.0, FLOOR_TOP + POST.y + SEAT.y / 2.0, 0.0))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + TRAY.y / 2.0, -0.22))


## Weiße Ablage mit Tabletts und Glas, manchmal ein Beutel.
static func _tray_table(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.pick_mat(["white", "pale", "mint"]), spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(-0.15, top + TRAY.y * (i + 0.5), 0.0))
	k.put(MeshFactory.cylinder(GLASS.x, GLASS.y), k.palette["glass"], spot, Vector3(0.25, top + GLASS.y / 2.0, 0.0))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(BAG), k.pick_mat(["glass", "goods_a"]), spot, Vector3(0.25, top + BAG.y / 2.0, -0.14))


## Abfalltonnen der Klinik: gelbe Tonne, weiße Tonne, Warnschild an der Wand, manchmal ein Tablett.
static func _med_bins(k: Kit) -> void:
	var spot := k.at_wall(0.9, 0.45)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.palette["goods_c"], spot, Vector3(-0.25, FLOOR_TOP + BIN.y / 2.0, 0.05))
	k.put(MeshFactory.cylinder(BIN.x, BIN.y), k.pick_mat(["white", "metal"]), spot, Vector3(0.1, FLOOR_TOP + BIN.y / 2.0, 0.05))
	k.put(MeshFactory.box(SIGN), k.pick_mat(["goods_c", "goods_a"]), spot, Vector3(-0.25, 0.7, 0.2))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(0.3, FLOOR_TOP + TRAY.y / 2.0, -0.1))


## Sichtschutz: ein Vorhang auf zwei Stangen mit Rollen, 0,9 m hoch – knapp unter der Schnittkante.
static func _curtain(k: Kit) -> void:
	var spot := k.free_spot(CURTAIN.x + 0.2, 0.4)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CURTAIN), k.pick_mat(["pale", "mint", "white"]), spot, Vector3(0.0, FLOOR_TOP + 0.1 + CURTAIN.y / 2.0, 0.0))
	for i: int in 2:
		var x := -0.48 + i * 0.96
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["metal"], spot, Vector3(x, FLOOR_TOP + STEM.y / 2.0, 0.0))
		k.put(MeshFactory.cylinder(WHEEL.x, WHEEL.y), k.palette["dark"], spot, Vector3(x, FLOOR_TOP + WHEEL.x, 0.0), true)


## Waschbecken: weiße Ablage mit Becken, Hahn, ein bis zwei Spenderflaschen, manchmal ein Tablett.
static func _sink(k: Kit) -> void:
	var spot := k.at_wall(ABLAGE.x, ABLAGE.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(ABLAGE), k.palette["white"], spot, Vector3(0.0, FLOOR_TOP + ABLAGE.y / 2.0, 0.0))
	var top := FLOOR_TOP + ABLAGE.y
	k.put(MeshFactory.cylinder(BASIN.x, BASIN.y), k.palette["metal"], spot, Vector3(-0.1, top + BASIN.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(WARN.x, WARN.y), k.palette["metal"], spot, Vector3(-0.1, top + WARN.y / 2.0 + 0.1, 0.16))
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.cylinder(BOTTLE.x, BOTTLE.y), k.pick_mat(["white", "glass", "goods_b"]), spot, Vector3(0.22 + i * 0.1, top + BOTTLE.y / 2.0, 0.08 - i * 0.12))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(TRAY), k.palette["metal"], spot, Vector3(0.2, top + TRAY.y / 2.0, -0.1))


# ==============================================================================
#  BAUSTEINE – Server
# ==============================================================================

## Kabelbündel an einer Wandkonsole: zwei bis vier Stränge, alles unter der Schnittkante der Wände.
static func _cable_bracket(k: Kit) -> void:
	var spot := k.at_wall(BRACKET.x, 0.3)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(BRACKET), k.palette["metal"], spot, Vector3(0.0, 1.0, 0.06))
	var n := k.rng.randi_range(2, 4)
	for i: int in n:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.pick_mat(["dark", "trash", "pipe"]), spot,
			Vector3(-0.05 * (n - 1) + i * 0.1, FLOOR_TOP + STEM.y / 2.0 + i * 0.02, 0.04))


## Warnleuchte: Gehäuse plus leuchtende Haube (amber oder rot). Ein echtes Licht wäre hier das Teuerste,
## was die Etage bekommen könnte – die Bildrate hängt an der Zahl sichtbarer Lichter. Höhe wie das
## Notausgangslicht des Baukastens (0,95 m): das Oberste, was eine nur 1,1 m hohe Schnittwand noch trägt.
static func _warn_light(k: Kit) -> void:
	var spot := k.at_wall(HOUSING.x + 0.3, 0.2)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(HOUSING), k.palette["metal"], spot, Vector3(0.0, 0.95, 0.05))
	k.put(MeshFactory.cylinder(WARN.x, WARN.y), k.pick_mat(["led_amber", "led_red"]), spot, Vector3(0.0, 0.95 + HOUSING.y / 2.0, 0.05))
	k.put(MeshFactory.box(SIGN), k.pick_mat(["goods_c", "white"]), spot, Vector3(0.0, 0.72, 0.08))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(STEM.x, STEM.y), k.palette["dark"], spot, Vector3(0.1, FLOOR_TOP + STEM.y / 2.0, 0.04))


## Kiste mit Lüfterhaube und zwei bis drei Leuchtdiodenleisten an der Front.
static func _hood_crate(k: Kit) -> void:
	var spot := k.free_spot(CRATE_L.x, CRATE_L.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CRATE_L), k.pick_mat(["dark", "metal"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_L.y / 2.0, 0.0))
	var top := FLOOR_TOP + CRATE_L.y
	k.put(MeshFactory.box(HOOD), k.palette["metal"], spot, Vector3(0.0, top + HOOD.y / 2.0, 0.0))
	var n := k.rng.randi_range(2, 3)
	for i: int in n:
		k.put(MeshFactory.box(STRIP), k.pick_mat(LED_KEYS), spot, Vector3(0.0, top - 0.1 - i * 0.1, -CRATE_L.z / 2.0 - 0.01))


## Kabelrollen und ein liegendes Kabelrohr.
static func _reels_pole(k: Kit) -> void:
	var spot := k.free_spot(REEL.x * 2.0 + 0.3, REEL.x * 2.0)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.pick_mat(["dark", "pipe"]), spot, Vector3(0.0, FLOOR_TOP + REEL.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(REEL.x, REEL.y), k.palette["dark"], spot, Vector3(0.1, FLOOR_TOP + REEL.y * 1.5, 0.05))
	k.put(MeshFactory.cylinder(POLE.x, POLE.y), k.pick_mat(["dark", "metal"]), spot, Vector3(0.0, FLOOR_TOP + POLE.x, -0.3), true)
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(STRIP), k.palette["led_green"], spot, Vector3(0.0, FLOOR_TOP + REEL.y * 2.0 + 0.03, 0.05))


## Serverschrank: ein Quader bis zur Schnittkante (hier zählt die Front, nicht die Höhe), davor drei bis
## fünf Leuchtdiodenleisten in gewürfelten Farben – die Lichtsignatur eines Rechenzentrums.
static func _rack(k: Kit) -> void:
	var spot := k.at_wall(RACK.x, RACK.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(RACK), k.pick_mat(["dark", "metal", "trash"]), spot, Vector3(0.0, FLOOR_TOP + RACK.y / 2.0, 0.0))
	var n := k.rng.randi_range(3, 5)
	var front := -RACK.z / 2.0 - 0.01
	for i: int in n:
		k.put(MeshFactory.box(STRIP_L), k.pick_mat(LED_KEYS), spot, Vector3(0.0, FLOOR_TOP + 0.2 + i * 0.2, front))
	if k.rng.randf() < 0.4:
		k.put(MeshFactory.box(HOUSING), k.palette["dark"], spot, Vector3(0.15, FLOOR_TOP + RACK.y + HOUSING.y / 2.0, 0.1))


## USV-Blöcke: ein bis zwei gestapelte dunkle Blöcke mit zwei Leuchtdioden.
static func _ups_blocks(k: Kit) -> void:
	var spot := k.free_spot(CRATE_L.x, CRATE_L.z) if k.rng.randf() < 0.5 else k.at_wall(CRATE_L.x, CRATE_L.z)
	if spot.is_empty():
		return
	var n := k.rng.randi_range(1, 2)
	for i: int in n:
		k.put(MeshFactory.box(CRATE_L), k.pick_mat(["dark", "metal"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_L.y * (i + 0.5), 0.0))
	var top := FLOOR_TOP + CRATE_L.y * n
	k.put(MeshFactory.box(STRIP), k.pick_mat(["led_amber", "led_green"]), spot, Vector3(-0.1, top - 0.12, -CRATE_L.z / 2.0 - 0.01))
	k.put(MeshFactory.box(STRIP), k.palette["led_red"], spot, Vector3(0.12, top - 0.22, -CRATE_L.z / 2.0 - 0.01))


## Kühlgerät: Block mit Lüfterhaube, kalter Leuchtfront und manchmal einer blauen oder grünen Leuchte.
static func _cooling_unit(k: Kit) -> void:
	var spot := k.at_wall(CRATE_L.x + 0.2, CRATE_L.z)
	if spot.is_empty():
		return
	k.put(MeshFactory.box(CRATE_L), k.pick_mat(["metal", "pale", "dark"]), spot, Vector3(0.0, FLOOR_TOP + CRATE_L.y / 2.0, 0.0))
	var top := FLOOR_TOP + CRATE_L.y
	k.put(MeshFactory.box(HOOD), k.pick_mat(["dark", "metal"]), spot, Vector3(0.0, top + HOOD.y / 2.0, 0.0))
	k.put(MeshFactory.box(STRIP_L), k.palette["fridge"], spot, Vector3(0.0, top - 0.1, -CRATE_L.z / 2.0 - 0.01))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.cylinder(WARN.x, WARN.y), k.pick_mat(["led_blue", "led_green"]), spot, Vector3(0.0, top + HOOD.y + WARN.y / 2.0, 0.0))


## Holo-Säule: Fußteller, Pfosten, zwei schwebende Ringe, manchmal ein Kern – Statusanzeige der Halle.
static func _holo_column(k: Kit) -> void:
	var spot := k.free_spot(0.7, 0.7)
	if spot.is_empty():
		return
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(POST.x, POST.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + DISC.y + POST.y / 2.0, 0.0))
	var y0 := FLOOR_TOP + DISC.y + POST.y
	k.put(MeshFactory.torus(HOLO_RING_L.x, HOLO_RING_L.y), k.palette["holo"], spot, Vector3(0.0, y0 + 0.1, 0.0))
	k.put(MeshFactory.torus(HOLO_RING.x, HOLO_RING.y), k.pick_mat(["holo", "holo_b"]), spot, Vector3(0.0, y0 + 0.35, 0.0))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.sphere(CORE.x, CORE.y), k.palette["holo_b"], spot, Vector3(0.0, y0 + 0.25, 0.0))


# ==============================================================================
#  BAUSTEINE – Keller (nur auf Kellerebenen, siehe CELLAR_GROUP_SHARE)
# ==============================================================================

## Pfütze (flach gedrückte Kugel, glänzend schwarz – spiegelt die Leuchtleisten) unter einem Tropfeimer, oft mit Warnkegel.
static func _drip_puddle(k: Kit) -> void:
	var spot := k.free_spot(1.4, 1.1) if k.rng.randf() < 0.5 else k.at_wall(1.4, 1.1)
	if spot.is_empty():
		return
	k.put(MeshFactory.sphere(PUDDLE.x, PUDDLE.y), k.palette["puddle"], spot, Vector3(0.0, FLOOR_TOP + 0.004, 0.0))
	k.put(MeshFactory.cylinder(BUCKET.x, BUCKET.y), k.pick_mat(["orange", "metal", "goods_b"]), spot,
		Vector3(0.22, FLOOR_TOP + BUCKET.y / 2.0, 0.1))
	if k.rng.randf() < 0.6:
		k.put(MeshFactory.tapered_cylinder(CONE.x, CONE.y, CONE.z), k.palette["orange"], spot,
			Vector3(-0.42, FLOOR_TOP + CONE.z / 2.0, -0.2))


## Arbeitsleuchte auf Stativ: Fußteller, Stange, Gehäuse mit Leuchtfläche (Natrium, seltener Türkis) und eine Lichtlache
## davor auf dem Boden – das Einzige im Kleinkram, das den Kellerboden selbst aufhellt (kein echtes Licht).
static func _work_light(k: Kit) -> void:
	var spot := k.at_wall(0.6, 0.5) if k.rng.randf() < 0.6 else k.free_spot(0.6, 0.6)
	if spot.is_empty():
		return
	var teal := k.rng.randf() < 0.3
	k.put(MeshFactory.cylinder(DISC.x, DISC.y), k.palette["dark"], spot, Vector3(0.0, FLOOR_TOP + DISC.y / 2.0, 0.0))
	k.put(MeshFactory.cylinder(STAND.x, STAND.y), k.palette["metal"], spot, Vector3(0.0, FLOOR_TOP + STAND.y / 2.0, 0.0))
	var head_y := FLOOR_TOP + STAND.y + WORK_HEAD.y / 2.0
	k.put(MeshFactory.box(WORK_HEAD), k.palette["dark"], spot, Vector3(0.0, head_y, 0.0))
	k.put(MeshFactory.box(WORK_FACE), k.palette["teal"] if teal else k.palette["sodium"], spot,
		Vector3(0.0, head_y, -WORK_HEAD.z / 2.0 - 0.01))
	var n: Vector2 = spot["n"]
	var pos: Vector2 = spot["pos"]
	var color := Color(0.1, 0.95, 0.82) if teal else Color(1.0, 0.5, 0.12)
	var pool := MeshFactory.light_pool(k.materials.light_pool(color, Config.INTERIOR_DOOR_SPILL_ALPHA * 1.4),
		Vector3(pos.x, 0.0, pos.y), Vector3(-n.x, 0.0, -n.y), FLOOR_TOP, 1.2)
	pool.name = "WorkLightPool"
	# Nicht in der Gruppe "light_pools": Die Untergrundansicht blendet sie in der Grube aus (Lachen der Straßenlaternen) – diese
	# liegt AUF dem Kellerboden (wie interior_kit._keep_pool).
	pool.remove_from_group("light_pools")
	k.root.add_child(pool)
	k.count += 1


## Schuttecke an der Wand: Betonbrocken, ein abgebrochenes Brett, ein Müllsack, manchmal ein Karton.
static func _rubble(k: Kit) -> void:
	var spot := k.at_wall(1.2, 0.9)
	if spot.is_empty():
		return
	for i: int in k.rng.randi_range(3, 5):
		var at := Vector3(k.rng.randf_range(-0.45, 0.45), FLOOR_TOP + RUBBLE.y / 2.0, k.rng.randf_range(-0.3, 0.3))
		k.put(MeshFactory.box(RUBBLE), k.pick_mat(["pale", "dark", "trash", "pale"]), spot, at)
	k.put(MeshFactory.box(PLANK), k.palette["wood"], spot, Vector3(0.1, FLOOR_TOP + PLANK.y / 2.0, -0.25))
	k.put(MeshFactory.sphere(SACK.x, SACK.y), k.palette["trash"], spot, Vector3(-0.35, FLOOR_TOP + SACK.y * 0.45, 0.2))
	if k.rng.randf() < 0.5:
		k.put(MeshFactory.box(CRATE_S), k.palette["crate"], spot, Vector3(0.35, FLOOR_TOP + CRATE_S.y / 2.0, 0.15))


# ==============================================================================
#  STELLPLÄTZE UND MATERIALIEN
# ==============================================================================

## Arbeitsbrett einer Etage: Räume, belegte Flächen, Zähler und die geteilten Materialien. Eigene Klasse,
## weil innere Klassen die statischen Funktionen des Skripts nicht sehen – umgekehrt geht es (die Gruppen
## oben rufen hier herein), genau wie im Baukasten.
class Kit:
	var root: Node3D
	var rng: RandomNumberGenerator
	var materials
	var rooms: Array[Rect2] = []
	var taken: Array[Rect2] = []   # nur die eigenen Stellflächen; die Möbel des Baukastens kennt der Pass nicht
	var area := 0.0
	var count := 0
	var budget := 0
	var palette := {}
	## BRENNBARE MATERIALIEN dieses Passes (Schlüssel: das Material-Objekt selbst), gefüllt in pick_palette.
	## Genauso wie im Baukasten (interior_kit.Floor.burnable): Ein Stellplatz kennt seine Sorte nicht, nur
	## das Material seiner Meshes – und die MaterialLibrary cacht, gleiche Werte sind DASSELBE Objekt.
	var burnable := {}
	## Möbelstücke der Etage, je Stellplatz eines: dasselbe Dictionary wie der Stellplatz ({"pos", "n", "rect"}),
	## ergänzt um "node" (Knoten, unter dem alle Meshes des Stücks hängen) und "top" (Oberkante über dem Boden).
	## building_interiors meldet sie (aus dem Meta "pieces" des Wurzelknotens) als zerstörbare, umrennbare Objekte an (combat/props.gd).
	var pieces: Array[Dictionary] = []


	func full() -> bool:
		return count >= budget


	## Geteilte Materialien. Farben und Stärken absichtlich dieselben wie im Baukasten: Gleiche Werte liefern
	## aus der MaterialLibrary DASSELBE Material, der Kleinkram kostet damit keine zusätzlichen Draw Calls.
	## Leuchtstärken bleiben im Budget: schmale Leisten und Dioden 3,0, Schirme (0,17 m²) 2,5, Leuchtfronten
	## und Holo-Ringe (bis 0,45 m²) 1,8, das Projektionsfeld 0,8 – nichts Großes über 2,0, sonst kippt es
	## ins Weiß.
	## Neben der Neonfarbe des Orts (neon) gibt es zwei Nachbarfarben (neon_b, neon_c) aus derselben Liste:
	## Damit stehen in einem Büro nicht acht identische cyanfarbene Monitore, und die Materialien sind
	## trotzdem dieselben, die andere Etagen der Stadt als "screen" und "neon" benutzen.
	func pick_palette(family: String) -> void:
		var size := Config.NEON_COLORS.size()
		var index := int(FAMILY_NEON.get(family, 0)) % size
		var neon: Color = Config.NEON_COLORS[index]
		var neon_b: Color = Config.NEON_COLORS[(index + 2) % size]
		var neon_c: Color = Config.NEON_COLORS[(index + 3) % size]
		var pad_color := Color(0.2, 0.9, 0.7)   # Projektionsfeld: Türkis wie das Raster des Baukastens ("grid")
		# Die Klinik ist der einzige Ort der Stadt OHNE Neon: Der Baukasten ersetzt dort genau diese eine
		# Farbe durch ein kaltes Weiß (interior_kit, use_key "klinik"). Ohne die Ausnahme leuchtete der
		# Kleinkram bunt vor weißen Leuchtkanten. Dieselben Werte wie dort – also auch dieselben Materialien
		# ("cold" und "fridge" des Baukastens als Ersatz für die Nachbarfarben).
		if family == "clinic":
			neon = Color(0.82, 0.92, 1.0)
			neon_b = Color(0.75, 0.95, 1.0)
			neon_c = Color(0.85, 0.93, 1.0)
			pad_color = Color(0.85, 0.93, 1.0)
		# Dieselben Farben und Energien wie im Baukasten (interior_kit.pick_palette) – der Kleinkram steht
		# zwischen dessen Möbeln und darf sich nicht davon absetzen. materials.interior() statt character():
		# kein Eigenleuchten, kein Randlicht (siehe Kopf von interior_kit.pick_palette).
		# Hervorhebung der Bildschirme: die Gegenfarbe des Etagen-Neons (siehe interior_kit.pick_palette).
		var screen_accent := Color(1.0, 0.76, 0.32) if neon.b >= neon.r else Color(0.45, 0.92, 1.0)
		palette = {
			"wood": materials.interior(Color(0.44, 0.33, 0.22), 0.7, 0.1),
			"dark": materials.interior(Color(0.24, 0.24, 0.29), 0.6, 0.2),
			"pale": materials.interior(Color(0.62, 0.62, 0.68), 0.6, 0.1),
			"white": materials.interior(Color(0.74, 0.74, 0.78), 0.7, 0.0),
			"metal": materials.interior(Color(0.40, 0.42, 0.48), 0.4, 0.6),
			"fabric": materials.interior(Color(0.48, 0.14, 0.22), 0.9, 0.0),
			"rug": materials.interior(Color(0.36, 0.18, 0.16), 0.95, 0.0),
			"plant": materials.foliage(Color(0.17, 0.42, 0.22), 0.0, 0.0, 0.0, 7.0),
			"crate": materials.interior(Color(0.44, 0.34, 0.20), 0.8, 0.0),
			"pipe": materials.interior(Color(0.50, 0.33, 0.18), 0.4, 0.7),
			"mint": materials.interior(Color(0.38, 0.56, 0.54), 0.9, 0.0),
			"goods_a": materials.interior(Color(0.42, 0.12, 0.16), 0.7, 0.0),
			"goods_b": materials.interior(Color(0.14, 0.20, 0.46), 0.7, 0.0),
			"goods_c": materials.interior(Color(0.46, 0.34, 0.14), 0.7, 0.0),
			# nur hier: Müllbeutel und Kabel fast schwarz, Warnkegel und Werkzeuggriffe orange
			"trash": materials.interior(Color(0.12, 0.12, 0.14), 0.9, 0.0),
			"orange": materials.interior(Color(0.78, 0.40, 0.14), 0.7, 0.0),
			## Bildschirme (shaders/interior_screen.gdshader): Balken, Kurve und Textzeilen statt dreier
			## glatter Leuchtflächen. Dieselben Farben und Energien wie im Baukasten – der Kleinkram steht
			## zwischen dessen Möbeln und darf sich nicht davon absetzen.
			"screen": materials.screen(neon.lerp(Color.WHITE, 0.25), screen_accent, 0, 1.1, 0.21),
			"screen_b": materials.screen(neon_b.lerp(Color.WHITE, 0.25), screen_accent, 1, 1.1, 0.46),
			"screen_c": materials.screen(neon_c.lerp(Color.WHITE, 0.25), screen_accent, 2, 1.0, 0.71),
			"panel": materials.emissive(neon.lerp(Color.WHITE, 0.25), 1.3),
			"panel_b": materials.emissive(neon_b.lerp(Color.WHITE, 0.25), 1.3),
			"neon": materials.emissive(neon, 2.0),
			"neon_b": materials.emissive(neon_b, 2.0),
			"holo": materials.emissive(neon, 1.3),      # = "dance_a" des Baukastens
			"holo_b": materials.emissive(neon_b, 1.3),
			"pad": materials.emissive(pad_color, 0.8),  # = "grid" des Baukastens (Klinik: "cold"-Farbe)
			"warm": materials.emissive(Color(1.0, 0.75, 0.45), 1.5),
			## Dioden blinken (shaders/status_led.gdshader) – dieselben Farben und Energien wie im Baukasten.
			"led_green": materials.led(Color(0.2, 1.0, 0.45), 1.8),
			"led_amber": materials.led(Color(1.0, 0.55, 0.1), 1.8),
			"led_red": materials.led(Color(1.0, 0.2, 0.2), 1.8),
			"led_blue": materials.led(Color(0.3, 0.6, 1.0), 1.8),
			"glass": materials.emissive(Color(0.6, 0.9, 1.0), 1.1),
			"tank": materials.emissive(neon, 1.3),
			"fridge": materials.emissive(Color(0.55, 0.85, 1.0), 1.5),
		}
		## WAS BRENNT (siehe burnable): Holz, Kisten und Kartons, Stoff und Teppich, Pflanzen und der
		## Müllbeutel samt Kabelbündel ("trash"). Nicht dabei sind "white" und "pale" – der Papierstapel
		## teilt sich sein Weiß mit Blechdeckeln und Monitorfüßen, und ein Stellplatz gilt schon als
		## brennbar, sobald EIN Mesh darauf brennbar ist. Ebenso wenig "goods_a/b/c": Dieselben drei
		## Warenfarben tragen Bücher und Kissen wie lackierte Gehäuse.
		## KEIN rng-Wurf hier – der Pass würfelt Gruppe für Gruppe, ein Wurf mehr verschöbe alles danach.
		burnable = {
			palette["wood"]: true,
			palette["crate"]: true,
			palette["fabric"]: true,
			palette["rug"]: true,
			palette["plant"]: true,
			palette["trash"]: true,
		}


	## Zufallswahl aus Palettenschlüsseln – die Varianten IN einer Gruppe (Kistenfarbe, Schirmfarbe,
	## Flaschenglas). Doppelte Schlüssel in der Liste gewichten.
	func pick_mat(keys: Array) -> Material:
		return palette[keys[rng.randi() % keys.size()]]


	## Schirmfarbe: meist die Neonfarbe des Orts, manchmal eine der beiden Nachbarfarben.
	func screen_mat() -> Material:
		return pick_mat(SCREEN_KEYS)


	## Größere Leuchtfront (Fernseher, Automat): dieselben Farben, aber 1,8 statt 2,5 – Flächen dieser Größe
	## (0,27 bis 0,45 m²) kippen bei 2,5 ins Weiß.
	func panel_mat() -> Material:
		return pick_mat(PANEL_KEYS)


	## Mesh in einen Stellplatz setzen, Koordinaten wie im Baukasten: local = (entlang, Höhe über dem
	## Etagenfußboden, zur Wand hin). lying dreht einen Zylinder auf die Seite (Schläuche, Scheinwerfer).
	## Schatten nur bei den großen Stücken (Automat, Spind, Regal – Config.INTERIOR_SHADOW_MIN); Becher,
	## Tastatur und Papier werfen keinen: Man sähe ihn aus 12–35 m nicht, die Schattenkarte zahlte ihn trotzdem.
	## Alle Meshes EINES Stellplatzes hängen unter einem gemeinsamen Knoten (piece_node) am Ort des Stellplatzes,
	## gedreht wie der Stellplatz: lokal +X entlang der Wand, +Z zur Wand – dieselbe Zuordnung, die vorher jedes
	## Mesh einzeln bekam. So kippt beim Umrennen oder Zerschießen das ganze Stück mit allem, was darauf steht.
	func put(mesh: Mesh, mat: Material, spot: Dictionary, local: Vector3, lying := false) -> MeshInstance3D:
		var piece := piece_node(spot)
		var aabb := mesh.get_aabb()
		var reach := aabb.size.x / 2.0 if lying else aabb.end.y
		var node := MeshFactory.instance(mesh, mat, local, reach >= Config.INTERIOR_SHADOW_MIN)
		if lying:
			node.rotation.z = PI / 2.0
		piece.add_child(node)
		spot["top"] = maxf(float(spot.get("top", 0.0)), local.y + reach)
		# BRENNBAR, sobald EIN Mesh der Gruppe ein brennbares Material trägt (siehe burnable): Der Stapel
		# Kartons und der Wäschekorb brennen, die Werkzeugkiste aus Blech nicht. Ein Wörterbuch-Zugriff je
		# Mesh (höchstens 220 je Etage) und kein einziger Wurf – die Gruppen bleiben, wie sie waren.
		if burnable.has(mat):
			spot["burn"] = true
		count += 1
		return node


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
		root.add_child(node)
		spot["node"] = node
		pieces.append(spot)
		return node


	## Raum nach Fläche gewichtet: Der große Saal bekommt mehr Kleinkram als die Kammer daneben.
	func pick_room() -> Rect2:
		var roll := rng.randf() * area
		for room in rooms:
			roll -= room.get_area()
			if roll <= 0.0:
				return room
		return rooms[rooms.size() - 1]


	## Stellplatz an einer Wand: width entlang, depth in den Raum hinein. Die Rückseite des Möbels landet
	## WALL_REACH - WALL_GAP = 0,46 m jenseits der Raumkante, also 4 cm vor der Wandfläche – die Räume des
	## Baukastens halten genau WALL_REACH Abstand zu jeder Wandfläche. Hinter JEDER Raumkante steht auch eine
	## Wand: Der Baukasten teilt seine Zellen nur an Wandflächen (interior_kit._split_cells), die äußerste
	## Kante ist die Außenwand. Lücken sind nur die Türdurchgänge und die Ränder am Aufzugsschacht; dort steht
	## das Möbel frei, aber immer noch auf dem Boden. Leeres Dictionary = kein Platz.
	func at_wall(width: float, depth: float) -> Dictionary:
		for i in PLACE_TRIES:
			var cell := pick_room()
			var n: Vector2 = SIDES[rng.randi() % SIDES.size()]
			var along := 1 if n.x != 0.0 else 0
			var across := 1 - along
			var lo := cell.position[along] + width / 2.0
			var hi := cell.end[along] - width / 2.0
			if hi < lo:
				continue
			var face := cell.end[across] if n[across] > 0.0 else cell.position[across]
			var center := _with(Vector2.ZERO, along, rng.randf_range(lo, hi))
			center = _with(center, across, face + n[across] * (WALL_REACH - depth / 2.0 - WALL_GAP))
			var spot := _claim(cell.grow(WALL_REACH), center, width, depth, n)
			if not spot.is_empty():
				return spot
		return {}


	## Freistehender Stellplatz mitten im Raum, 0,4 m Abstand zu den Raumkanten (wie im Baukasten).
	func free_spot(width: float, depth: float) -> Dictionary:
		for i in PLACE_TRIES:
			var cell := pick_room()
			var n: Vector2 = SIDES[rng.randi() % SIDES.size()]
			var span := Vector2(depth, width) if n.x != 0.0 else Vector2(width, depth)
			var lo := cell.position + span / 2.0 + Vector2(0.4, 0.4)
			var hi := cell.end - span / 2.0 - Vector2(0.4, 0.4)
			if hi.x < lo.x or hi.y < lo.y:
				continue
			var spot := _claim(cell, Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y)), width, depth, n)
			if not spot.is_empty():
				return spot
		return {}


	## Stellfläche prüfen und belegen. Geprüft wird nur gegen die eigenen Gruppen – zwei Paletten ineinander
	## fielen auf, eine Palette neben einem Schreibtisch nicht.
	func _claim(cell: Rect2, center: Vector2, width: float, depth: float, n: Vector2) -> Dictionary:
		var span := Vector2(depth, width) if n.x != 0.0 else Vector2(width, depth)
		var rect := Rect2(center - span / 2.0, span)
		if not cell.grow(0.02).encloses(rect):
			return {}
		var probe := rect.grow(0.15)
		for zone in taken:
			if probe.intersects(zone):
				return {}
		taken.append(rect)
		return {"pos": center, "n": n, "rect": rect}


	## Vector2 mit einer ersetzten Komponente (0 = x, 1 = z).
	func _with(v: Vector2, axis: int, value: float) -> Vector2:
		return Vector2(value, v.y) if axis == 0 else Vector2(v.x, value)
