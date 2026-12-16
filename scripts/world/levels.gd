extends RefCounted
## levels.gd – DIE EBENEN EINES HAUSES als Zahlen: draußen, Erdgeschoss, Obergeschosse, Dach – und seit dem Plan „Keller,
## Kellereingänge, Tunnel und Brücken“ (2026-10-19) die KELLER. Konsumenten: const Levels = preload("res://scripts/world/levels.gd")
##
## DAS MODELL (fest, final.md Entscheidung E1):
##   OUTSIDE = -1        draußen. Bleibt -1 wie bisher überall (floor_of hat rund 70 Aufrufer in 27 Dateien); shown_floor -1
##                       heißt weiter „noch nichts gezeigt“.
##   0                   Erdgeschoss
##   1 .. floor_count-1  Obergeschosse
##   floor_count         Dach (nur bei Dachzugang, Entry.rooftop)
##   BASEMENT_BASE = 28  Keller B1, 29 = B2 – NUR IM SPEICHER (Config.MAX_FLOORS + 4).
## WARUM EIN BAND-WERT über allen Etagen und keine negativen Zahlen: Alle Vergleiche der Konsumenten bleiben richtig – „> 0“
## (nicht auf Straßenhöhe → Etagenkarte, Lift), „>= 0“ (drin), „< 0“ (draußen), dazu Kartenwahl, Rettung beim Einsturz
## (Keller-Insassen kommen über die bestehende „> 0“-Regel nach draußen) und die Ausweich-Bits (1 << 28/29, kein negativer
## Shift). Negative Keller hätten rund 130 Stellen in KI-Pfaden gebrochen, deren Fehler still bleiben. Was der Band-Wert
## bricht, ist bekannt und laut: Dach-Abfragen „>= floor_count“ (werden „==“), Fensterprüfungen „>= 1“ (→ is_upper),
## Texte (→ label) und Höhen-Reihenfolge (→ rank).
## GRENZWÄCHTER: Das Band muss über dem höchsten Dach liegen – MAX_FLOORS + 1 < BASEMENT_BASE (24 + 1 < 28). Wer MAX_FLOORS
## anhebt, schiebt das Band mit (BASEMENT_BASE hängt daran); building_interiors._init prüft es zur Laufzeit.
##
## AUF PLATTE (Missions-JSON, Editor-Anzeige) stehen Keller als -1 / -2. Umgerechnet wird NUR in MissionData.normalize /
## save_file und OrdersData.normalize (to_public / from_public) – nirgends sonst, damit es genau eine Stelle gibt, an der
## ein Missionsobjekt „im Keller“ ankommt.
##
## HÖHE: B1-Fußboden = Unterkante des Hauses - (FLOOR_HEIGHT + BASEMENT_EXTRA) = -3,5 m, B2 = -6,5 m. Die flache Ground-Box
## der Stadt reicht von y -1 bis 0 (city_builder): Mit 0,5 m Zuschlag bleiben 2,4 m Kopfhöhe darunter, ohne die
## Weltkollision anzufassen (Passanten sind bis 1,90 m groß, Figuren stehen nach der Fahrt 0,05 m über dem Boden).
## Die Rechnung selbst steht in building_interiors.floor_world_y – hier nur die Zahl.

const Config = preload("res://scripts/config.gd")

const OUTSIDE := -1
const BASEMENT_BASE := Config.MAX_FLOORS + 4   # 28 = B1, 29 = B2 – NUR im Speicher
const MAX_BASEMENTS := 2
const BASEMENT_EXTRA := 0.5                    # B1-Fußboden = Unterkante - 3,5 m (FLOOR_HEIGHT + das hier)


## Ist das eine Kellerebene (B1 .. B<MAX_BASEMENTS>)?
static func is_basement(l: int) -> bool:
	return l >= BASEMENT_BASE and l < BASEMENT_BASE + MAX_BASEMENTS


## Interne Ebene des Kellers in dieser Tiefe: 1 -> 28 (B1), 2 -> 29 (B2). Geklemmt auf 1 .. MAX_BASEMENTS – eine Tiefe 0
## gibt es nicht (das wäre das Erdgeschoss, und das heißt 0, nicht basement(0)).
static func basement(d: int) -> int:
	return BASEMENT_BASE + clampi(d, 1, MAX_BASEMENTS) - 1


## Tiefe einer Kellerebene: 28 -> 1, 29 -> 2; jede andere Ebene 0.
static func depth(l: int) -> int:
	return l - BASEMENT_BASE + 1 if is_basement(l) else 0


## Liegt die Ebene ÜBER dem Erdgeschoss (Obergeschoss oder Dach)? Das ist die alte Bedeutung von „level >= 1“ – vor den
## Kellern gleichwertig, seither falsch, weil die Kellerebenen 28/29 auch „>= 1“ sind. Fensterprüfungen (Schuss aus dem
## Fenster, Sicht von oben) fragen das hier.
static func is_upper(l: int) -> bool:
	return l >= 1 and l < BASEMENT_BASE


## HÖHEN-REIHENFOLGE: B2 -2, B1 -1, Erdgeschoss 0, Etage n -> n (das Dach floor_count ist damit die höchste). Für alles, was
## nach oben/unten sortiert oder Abstände in Etagen rechnet (Fahrzeit des Aufzugs, Animation, Suchreihenfolge).
## OUTSIDE (und jede andere negative Zahl) gilt als Straßenhöhe 0 – draußen steht man auf Höhe des Erdgeschosses, und ein
## versehentlich durchgereichter öffentlicher Wert (-1 / -2 aus einer Datei) fällt so nicht still auf einen Keller.
static func rank(l: int) -> int:
	if is_basement(l):
		return -depth(l)
	return maxi(l, 0)


## Interne Ebene -> Wert auf Platte: 28 -> -1, 29 -> -2, sonst unverändert.
## ACHTUNG: OUTSIDE (-1) darf nie als Ebene gespeichert werden – from_public läse es als B1 zurück.
static func to_public(l: int) -> int:
	if is_basement(l):
		return -depth(l)
	return l


## Wert von Platte -> interne Ebene: -1 -> 28 (B1), -2 und tiefer -> 29 (B2, mehr Keller gibt es nicht), n >= 0 bleibt n.
## Idempotent: Ein schon interner Kellerwert (28/29) bleibt, wie er ist – zweimal normalisieren schadet nicht.
static func from_public(n: int) -> int:
	if n >= 0:
		return n
	return basement(mini(-n, MAX_BASEMENTS))


## Name einer Ebene für Tafel, Banner, Briefing und Editor (englisch, siehe english-only-ui):
## "BASEMENT 1" | "GROUND FLOOR" | "FLOOR n" | "ROOF"; draußen "STREET". is_roof sagt der Aufrufer (die Dachnummer hängt am
## Haus: rooftop_level(entry)), Keller haben Vorrang.
static func label(l: int, is_roof := false) -> String:
	if is_basement(l):
		return "BASEMENT %d" % depth(l)
	if is_roof:
		return "ROOF"
	if l < 0:
		return "STREET"
	if l == 0:
		return "GROUND FLOOR"
	return "FLOOR %d" % l


## Kurzname für enge Stellen (Kacheln der Etagenleiste, Marken): "B1" | "G" | "n" | "R"; draußen "-".
static func short_label(l: int, is_roof := false) -> String:
	if is_basement(l):
		return "B%d" % depth(l)
	if is_roof:
		return "R"
	if l < 0:
		return "-"
	if l == 0:
		return "G"
	return str(l)


## SICHTEBENE (GeometryInstance3D.layers) für die Geometrie einer Ebene: Keller -> Config.UNDERGROUND_VISUAL_LAYER, sonst die
## Innenraum-Ebene Config.INTERIOR_VISUAL_LAYER – dieselbe Zuordnung wie building_interiors._set_interior_layer und
## props._set_interior_layer, nur mit Keller. Der Mond lässt beide Ebenen aus; die statischen Stadtlichter und Scheinwerfer
## lassen nur den Untergrund aus (Config.SURFACE_LIGHT_MASK) – eine Laterne leuchtet nicht durch die Erde in den Keller.
## Der Untergrund ist IMMER eigene Ebene; die Innenraum-Ebene nur mit Config.INTERIOR_NO_MOON (aus = Ebene 1 wie früher,
## dort setzt _set_interior_layer gar nichts).
static func visual_layer(l: int) -> int:
	if is_basement(l):
		return 1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)
	if not Config.INTERIOR_NO_MOON:
		return 1
	return 1 << (Config.INTERIOR_VISUAL_LAYER - 1)
