extends RefCounted
## building_types.gd – Die Bautypen einer Cyberpunk-Stadt.
##
## WARUM ES DIESE DATEI GIBT. Bis hierher gab es genau EINEN Haustyp: eine Kiste mit Fassade. Was darin lag,
## würfelte jede Etage für sich neu – deshalb fühlte sich kein Haus wie ein bestimmtes Haus an, und die
## Hochhäuser standen als gleichförmige Stangen herum. Ein Bautyp legt Masse, Lichtsignatur, Zeichen und die
## Nutzung der Etagen GEMEINSAM fest.
##
## WORAN MAN EINEN TYP ERKENNT. Die Kamera steht bei 50° Neigung, rendert in halber Auflösung auf 40 Farben,
## und ein Haus ist bei Zoom 45 rund 60 bis 120 Bildpunkte hoch. Feinheiten der Fassade sieht man nie.
## Ein Typ muss sich deshalb an dreien Dingen aus der Entfernung erkennen lassen:
##   1. MASSE          breit/schmal, hoch/flach, Riegel/Winkel/Kubus, Sockel und Rücksprünge
##   2. LICHTSIGNATUR  Farbe und MUSTER des Eigenleuchtens – Fensterraster, umlaufendes Band, gar kein Licht
##   3. ZEICHEN        Dachreklame, Blade-Sign, Vordach (advertising_builder.gd)
## Erst drinnen zählt die vierte Ebene, die Räume – die kommen allerdings aus interior_kit.TYPE_USES und
## nicht aus dem Feld "uses" hier; warum, steht über BIG.
##
## DIE GROSSEN TYPEN (BIG) bekommen einen ganzen Block (Archetyp „Solitär" in block_builder.gd) – genau das ist
## die Antwort auf zu kleine Grundflächen: 400 m² statt 100. Aber kein EINZELNES Haus mehr über den ganzen Block
## („maximal die hälfte eines blocks“): Jede Form besteht aus zwei oder drei Häusern desselben Typs, keines über
## die Hälfte des Grundstücks (block_builder.MAX_LOT_SHARE).
## DIE KLEINEN TYPEN (SMALL) sind das Gegenteil: Sie stehen zu mehreren in einer Zeile an der Straße und
## machen aus einer Reihe gleicher Kisten eine Gasse mit Stripclub, Nudelbar und Pfandhaus.
##
## DETERMINISMUS. Der Typ wird aus der POSITION gewürfelt, niemals aus ctx.rng – ein einziger zusätzlicher
## Zug daraus verschöbe jedes danach gebaute Haus. Eigener Seed-Offset, siehe rooftop.gd für die belegten.

const Config = preload("res://scripts/config.gd")

const SEED_OFFSET := 8231   # belegt sind sonst 4242, 5519, 7001, 7103, 7211, 7331, 7717, 7823, 7919, 8081, 8117, 8353

## Formen der großen Solitäre (block_builder._build_solitaer wertet sie aus). Jedes Haus darin bedeckt höchstens
## die Hälfte des 53-m-Grundstücks (1.404,5 m²), zwischen den Häusern liegen 3-m-Gassen mit Türen:
##   "block"   zwei gedrungene Hälften nebeneinander, die zweite niedriger (je 53 x 23,5–26,5 m)
##   "kern"    fast quadratischer Turm (32,5–37 m Kante) in einer Ecke, zwei niedrigere Flügel in L-Form darum
##   "riegel"  langer Riegel an einer Seite, dahinter ein niedrigerer, kürzerer Flügel
##   "winkel"  Riegel mit Querbau (L), die klassische Klinik-Figur
##   "kubus"   massiger Würfel in einer Ecke, der flache Sockel liegt als zwei Flügel um ihn herum
##
## FELDER, die die FASSADE steuern (building_builder schreibt sie als Instanzparameter "signature" auf das
## Mesh, siehe shaders/facade.gdshader):
##   lit    Anteil beleuchteter Fenster (0 = dunkles Haus, 1 = jedes Fenster an)
##   warm   Farbtemperatur der Zimmer (0 = kaltweiß, 1 = warmes Amber)
##   band   0 = normales Fensterraster, 1 = umlaufendes Leuchtband je Geschoss (Kaufhaus, Spielhalle)
##   grime  Verwitterung (0 = frisch geputzt, 1 = Schmutzfahnen bis zum Dach)
## Dazu "shopfront": true erzwingt eine Auslage im Erdgeschoss, false eine schlichte Tür. Fehlt das Feld,
## bleibt es beim Würfel des Stadtaufbaus. WICHTIG: Beide Zweige ziehen gleich viele Zahlen aus dem
## Stadt-RNG, das Feld ändert also nur das Ergebnis eines vorhandenen Wurfs.
##
## ACHTUNG, "uses" WIRD DERZEIT VON NIEMANDEM GELESEN. Die Etagenbelegung kommt ausschließlich aus
## interior_kit.TYPE_USES – DIESE TABELLE GEWINNT, in beiden Richtungen: building_interiors ruft nur
## InteriorKit.use_for, und die Listen sind auseinandergelaufen. Beispiele: Kaufhaus steht hier auf "shop",
## dort auf "verkauf"; Datenfestung hier auf "lab/office/storage", dort auf "server/server/lab". Wer die
## Belegung ändern will, ändert interior_kit.gd, nicht diese Zeilen.
## Die Listen bleiben trotzdem stehen: interior_kit.gd nennt als Ziel, TYPE_USES eines Tages ersatzlos zu
## streichen und die Liste wieder hier zu holen. Dafür müssen sie erst die vier neuen Nutzungen
## klinik/verkauf/club/server kennen – bis dahin sind sie ein VORRAT, keine Wahrheit.
const BIG := {
	"turm": {
		"name": "HIGH-RISE",
		## Kern mit Flügeln statt eines Klotzes über das ganze Grundstück: Auf 53 x 53 m war das Hochhaus mit
		## 30–46 m Höhe breiter als hoch (0,85 : 1). Der Kern hat jetzt 32,5–37 m Kante (höchstens ein halber
		## Block) – 0,8 : 1 bis 1,4 : 1, im Finanzviertel (Höhe x 1,45) bis 2 : 1.
		"shape": "kern",
		"floors": Vector2i(8, 8),      # nur für den Würfelzug – die Höhe kommt aus "height"
		## Anders als bei allen übrigen Typen kommt die Höhe hier in METERN statt in Etagen: Ein Hochhaus
		## soll 30 bis 46 m hoch werden. Begehbar ist jede Etage bis aufs Dach (Config.MAX_FLOORS).
		"tower": true,
		"height": Vector2(30.0, 46.0),
		"uses": ["office", "office", "flat", "lab"],
		"public": true,
		"ads": 0.6,
		"lit": 0.7,
		"warm": 0.3,
		"band": 0,
		"grime": 0.35,            # Bürohaus, aber keine Adresse, die ihre Fassade waschen ließe
	},
	"wohnsilo": {
		"name": "HAB BLOCK",
		"shape": "riegel",
		"floors": Vector2i(6, 8),      # 18–24 m
		"uses": ["flat", "flat", "flat", "storage"],
		"public": false,
		## Tausend kleine, ungleich helle Fenster; kaum Werbung, dafür Wäsche, Schüsseln, Graffiti.
		"ads": 0.1,
		"lit": 0.55,                   # Anteil beleuchteter Fenster
		"warm": 0.8,                   # 1 = warmes Wohnlicht, 0 = kaltes Arbeitslicht
		"band": 0,
		"grime": 0.85,                 # der dreckigste Bau der Stadt – daran erkennt man ihn von weitem
		"shopfront": false,            # kein Laden, sondern ein Hauseingang neben dem nächsten
	},
	"kaufhaus": {
		"name": "DEPARTMENT STORE",
		"shape": "block",              # zwei Hälften, siehe oben
		"floors": Vector2i(4, 6),      # 12–18 m, bewusst gedrungen
		"uses": ["shop", "shop", "shop", "storage"],
		"public": true,
		## Umlaufendes Leuchtband je Geschoss statt Fenstern, große Dachreklame.
		"ads": 0.95,
		"lit": 1.0,
		"warm": 0.5,
		"band": 1,                     # der einzige große Typ mit Leuchtband statt Fenstern
		"grime": 0.2,
		"shopfront": true,             # das ganze Erdgeschoss ist Auslage
	},
	"klinik": {
		"name": "CLINIC",
		"shape": "winkel",
		"floors": Vector2i(5, 8),      # 15–24 m
		"uses": ["lab", "lab", "office", "flat"],
		"public": true,
		## Ruhiges kaltweißes Raster – der einzige Bau ohne Neon und deshalb sofort erkennbar.
		"ads": 0.05,
		"lit": 0.9,
		"warm": 0.0,
		"band": 0,
		"grime": 0.1,                  # das einzige Haus, das jemand putzt
		"shopfront": false,            # Notaufnahme mit Vordach, kein Schaufenster
	},
	"datenfestung": {
		"name": "DATA VAULT",
		"shape": "kubus",
		"floors": Vector2i(5, 7),      # 15–21 m
		"uses": ["lab", "office", "storage"],
		"public": false,
		## Kein Fensterlicht, nur Warnlichter – die erste wirklich DUNKLE Masse der Stadt.
		"ads": 0.2,
		"lit": 0.08,
		"warm": 0.15,
		"band": 0,
		"grime": 0.25,
		"shopfront": false,            # eine Schleuse, keine Auslage
	},
	"cyberlab": {
		## CYBER LAB (Nutzer 2026-10-12: „Das Labor ist ein GROSSES Gebäude, nur ZWEI Etagen hoch“): Hier kauft und baut man
		## die Körper-Modifikationen ein (scripts/world/cyber_labs.gd erkennt das Labor an diesem Schlüssel). Vorher war das
		## Labor der kleine Straßenladen "ripperdoc" (4,5 x 7 m) – zu klein für Personal, OP-Röhre und Wissenschaftler, die
		## sich um den Patienten stellen sollen.
		## NIE GEWÜRFELT: Der Typ steht in keiner "big_types"-Liste der Viertel und nicht in BIG_DEFAULT – eine neue Zeile dort
		## änderte pick() für jeden Solitär der Stadt. Labore entstehen nur auf drei Wegen (block_builder._build_solitaer):
		##   1. jeder GEWÜRFELTE Klinik-Solitär wird zum Labor (Tausch NACH allen Würfen des Blocks),
		##   2. jeder gewürfelte Solitär im Viertel der Ripperdocs (small_types enthält "ripperdoc", also die Slums),
		##   3. eine Blockvorgabe {"archetype": "solitaer", "type": "cyberlab"} aus dem Missionseditor bzw. ein freies Haus
		##      mit diesem Typ (house_builder.gd).
		## MASSE: EIN flacher, breiter Baukörper statt Riegel/Winkel – im Raster 78–85 % der Grundstückskante entlang der
		## Tür und 66–74 % in der Tiefe, die Rückseite an der Straße, davor ein Vorplatz von 14–18 m. Genau ZWEI Etagen
		## ("floors" 2..2, gilt auch gegen eine Höhenvorgabe), darüber eine niedrige Attika mit Leuchtkante.
		## LICHTSIGNATUR: kaltes Leuchtband je Geschoss (band 1, warm 0) auf der kalten Klinik-Fassade, dazu Grün-Cyan an
		## Vordach, Attika und der großen Leuchtschrift "CYBER LAB" auf der Traufe über der Haupttür (building_builder).
		"name": "CYBER LAB",
		"shape": "lab",
		"floors": Vector2i(2, 2),
		## Anteil der Grundstückskante (Raster): x = entlang der Türwand, y = Tiefe – jeweils Vector2(min, max), gezogen aus
		## dem eigenen Würfel des Blocks (block_builder._solitaer_lab)
		"lot_front": Vector2(0.78, 0.85),
		"lot_depth": Vector2(0.66, 0.74),
		## Kantenwunsch für freie Häuser (Editor-Vorgabe, house_builder.gallery): ein großes Haus, kein Laden
		"footprint": Vector2(16.0, 30.0),
		"uses": ["klinik", "lab"],
		"public": true,
		"ads": 0.1,
		"lit": 0.85,
		"warm": 0.0,
		"band": 1,
		"grime": 0.15,
		"shopfront": false,            # zentrale Tür unter dem Vordach, keine Auslage
	},
}

## Farbe des Cyber Labs (Leuchtschrift, Vordachkante, Attika, Kreuz auf der Minikarte): kaltes Grün-Cyan
const LAB_TINT := Color(0.3, 1.0, 0.7)
## Farbe des PFANDHAUSES (Leuchtschrift "PAWNSHOP", Münze auf der Minikarte, Verkaufsfeld im Inventar): Altgold – Geld,
## nicht Neon-Rosa, und klar getrennt vom Grün-Cyan des Labors (Nutzer 2026-10-13, scripts/world/pawnshops.gd)
const PAWN_TINT := Color(1.0, 0.76, 0.28)
## Farbe der Leuchtschrift "NOODLE BAR": das warme Rot-Orange ihrer Lampions (building_builder._add_lanterns)
const NOODLE_TINT := Color(1.0, 0.42, 0.24)

## Vorgabe, wenn ein Viertel keine eigene Liste hat. Mehrfachnennung = höheres Gewicht (dasselbe Verfahren
## wie bei den Fassadenlisten der Viertel). "cyberlab" steht hier bewusst NICHT (siehe dort).
const BIG_DEFAULT := ["turm", "turm", "wohnsilo", "wohnsilo", "kaufhaus", "klinik", "datenfestung"]


## DIE KLEINEN TYPEN stehen in der Zeile an der Straße, nicht auf einem eigenen Grundstück. Sie sind das
## Gegenstück zu den Solitären: Der Solitär gibt dem Block seine Masse, diese hier geben der STRASSE ihr
## Gesicht. Aus der Entfernung erkennt man sie nicht an der Form – sie sind alle klein –, sondern am
## Erdgeschoss und an der Lichtfarbe. Deshalb stehen "lit" und "warm" hier weiter auseinander als bei BIG.
##
## "footprint" ist der Größenwunsch als Vector2(min, max) der Kantenlänge in Metern: Der block_builder
## schneidet die Parzelle danach zu. Ein Stripclub auf 12 m Front wäre kein Stripclub mehr, sondern ein
## Kaufhaus mit Holofläche.
## "shape" bleibt "block" – Riegel und Winkel wertet nur der Solitärbau aus.
## "sign" (freiwillig): feste LEUCHTSCHRIFT über der Straßenfront, damit man den Laden FINDET (Pfandhaus, Nudelbar – Nutzer
## 2026-10-13); "sign_tint" ihre Farbe. building_builder baut sie ohne Zug aus dem Stadt-RNG (_add_shop_sign).
const SMALL := {
	"stripclub": {
		"name": "CLUB",
		"shape": "block",
		"floors": Vector2i(2, 3),
		"footprint": Vector2(5.0, 8.0),      # schmale Front, tief in den Block hinein
		"uses": ["club", "bar", "club", "storage"],
		"public": true,
		## Geschlossene schwarze Front: fast kein Fensterlicht, dafür die lauteste Werbung der Stadt.
		## Genau dieser Gegensatz macht ihn erkennbar – ein dunkler Klotz unter einer Holofläche.
		"ads": 1.0,
		"lit": 0.08,
		"warm": 0.2,
		"band": 0,
		"grime": 0.6,
		"shopfront": false,                  # zurückgesetzter Eingang mit Lichtschleuse
	},
	"ripperdoc": {
		## Die kleine Hinterhofklinik. Vom Mittag bis zum Abend des 2026-10-12 war SIE das Cyber Lab; seit das Labor ein
		## eigener großer Bautyp ist (BIG "cyberlab", Nutzer: „Das Labor ist ein GROSSES Gebäude“), heißt sie wieder CLINIC
		## und trägt keine CYBER-LAB-Schrift mehr. Schlüssel, Maße und Gewichte bleiben, sonst fielen die Würfe des
		## Stadtbaus anders und die Stadt wäre eine andere.
		"name": "CLINIC",
		"shape": "block",
		"floors": Vector2i(1, 2),
		"footprint": Vector2(4.5, 7.0),
		"uses": ["klinik", "lab"],
		"public": true,
		## Kaltes Grün-Cyan, eine einzige grelle Lampe hinter Gitter – Operationslicht in einer Seitengasse.
		"ads": 0.35,
		"lit": 0.8,
		"warm": 0.0,
		"band": 0,
		"grime": 0.55,
		"shopfront": false,                  # Gitterfenster statt Auslage
	},
	"arkade": {
		"name": "ARCADE",
		"shape": "block",
		"floors": Vector2i(1, 2),
		"footprint": Vector2(8.0, 12.0),     # niedrig und breit: die längste Front der kleinen Typen
		"uses": ["club", "shop"],
		"public": true,
		## Offene Front, in der es ohne Pause blinkt. Das Leuchtband ersetzt das Fensterraster ganz.
		"ads": 0.85,
		"lit": 1.0,
		"warm": 0.35,
		"band": 1,
		"grime": 0.45,
		"shopfront": true,
	},
	"nudelbar": {
		## Seit 2026-10-13 „NOODLE BAR“ statt „RAMEN“ (Nutzer: „führe kleine Gebäude wie ein Nudelrestaurant und ein Pfandhaus
		## ein“) – dazu die Leuchtschrift "sign" über der Front (building_builder._add_shop_sign, ohne Würfelzug).
		"name": "NOODLE BAR",
		"sign": "NOODLE BAR",
		"sign_tint": NOODLE_TINT,
		"shape": "block",
		"floors": Vector2i(1, 1),
		"footprint": Vector2(3.5, 5.5),      # winzig – passt in jede Lücke zwischen zwei Häusern
		"uses": ["bar"],
		"public": true,
		## Ein warmer Punkt in einer kalten Straße: Markise, Lampions, Licht unter dem Tresen.
		"ads": 0.5,
		"lit": 0.95,
		"warm": 1.0,
		"band": 0,
		"shopfront": false,                  # Markise statt Schaufenster
		"grime": 0.5,
	},
	"armoury": {
		"name": "ARMOURY", "sign": "ARMOURY", "sign_tint": Color(0.15, 0.96, 1.0),
		"shape": "block", "floors": Vector2i(1, 2), "footprint": Vector2(4.5, 7.0),
		"uses": ["verkauf", "storage"], "public": true, "ads": 0.15, "lit": 0.4,
		"warm": 0.1, "band": 0, "grime": 0.6, "shopfront": false,
	},
	"pfandhaus": {
		## PFANDHAUS (Nutzer 2026-10-12/13: „führe kleine Gebäude wie ein Nudelrestaurant und ein PFANDHAUS ein – dort kann ich
		## Waffen aus meinem Inventar VERKAUFEN“, zuerst „Schwarzmarkt“, dann „vergiss den Schwarzmarkt, nenn es Pfandhaus“):
		## Wer IN einem Haus dieses Typs steht, verkauft im Inventarfenster Waffen für die Hälfte des Ladenpreises
		## (scripts/world/pawnshops.gd erkennt das Haus an diesem Schlüssel). Leuchtschrift "PAWNSHOP" über der Front
		## (building_builder._add_shop_sign), goldene Münze auf der Minikarte. Schlüssel, Maße und Gewichte bleiben – sonst
		## fielen die Würfe des Stadtbaus anders.
		"name": "PAWNSHOP",
		"sign": "PAWNSHOP",
		"sign_tint": PAWN_TINT,
		"shape": "block",
		"floors": Vector2i(1, 2),
		"footprint": Vector2(4.5, 7.0),
		"uses": ["verkauf", "storage"],
		"public": true,
		## Massiv und fast dunkel. Das vergitterte Schaufenster ist das einzige Licht – und es liegt tief.
		"ads": 0.15,
		"lit": 0.2,
		"warm": 0.5,
		"band": 0,
		"grime": 0.75,
		"shopfront": false,                  # Gitter davor, eigenes Fenster (building_builder)
	},
}

## Vorgabe für die Straßenzeile. Die Nudelbar steht doppelt: Sie ist der Typ, den man in einer
## Cyberpunk-Straße am häufigsten sieht, und der einzige, der auch in eine 3,5-m-Lücke passt.
const SMALL_DEFAULT := ["nudelbar", "nudelbar", "arkade", "pfandhaus", "ripperdoc", "stripclub"]


## Einen Typ für dieses Grundstück bestimmen. Der Würfel hängt am ORT: dasselbe Grundstück bekommt bei jedem
## Start denselben Bau, und die Zufallsfolge des Stadtaufbaus bleibt unberührt.
static func pick(at: Vector3, pool: Array) -> String:
	if pool.is_empty():
		return BIG_DEFAULT[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), SEED_OFFSET, roundi(at.z * 10.0)))
	return String(pool[rng.randi() % pool.size()])


## KEIN pick_small() HIER. Den Straßentyp würfelt block_builder._small_plan selbst, mit eigenem Offset
## (SMALL_SEED_OFFSET 8353) und im selben Zug wie Anteil, Front, Tiefe, Höhe und Versatz der Parzelle.
## Hier stand einmal ein zweiter Würfel mit eigenem Offset, den niemand aufrief – er hätte für dieselbe
## Parzelle einen ANDEREN Typ geliefert als den gebauten. Diese Datei liefert SMALL und SMALL_DEFAULT,
## gewürfelt wird dort.


## Beschreibung eines Typs; unbekannte Schlüssel liefern ein leeres Dictionary (dann gilt überall die Vorgabe).
## Große und kleine Typen liegen im selben Namensraum – ein Schlüssel gehört immer nur zu einer der Tabellen.
static func spec(key: String) -> Dictionary:
	return BIG.get(key, SMALL.get(key, {}))


## KEIN use_for() HIER. Welche Nutzung eine Etage bekommt, entscheidet allein InteriorKit.use_for über
## interior_kit.TYPE_USES – building_interiors ruft nur diese eine Stelle. Hier stand eine zweite
## Umsetzung derselben Regel, die NIEMAND aufrief und die anders würfelte als die benutzte (andere
## Erdgeschossregel, andere Gewichtung). Zwei Regeln für eine Frage sind eine Falle, darum ist sie weg.
## Was mit den "uses"-Listen oben geschieht, steht bei BIG.
