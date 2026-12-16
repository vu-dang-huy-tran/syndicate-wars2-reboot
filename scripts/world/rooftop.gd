extends RefCounted
## rooftop.gd – Das begehbare DACH eines Hochhauses: Brüstung, Aufzugshaus über dem Schacht und die
## Navigationsfläche auf der Dachplatte. Gegenstück zu interior_floors.gd, nur eben eine Etage über der
## obersten Etage – und im Freien.
##   - WER EIN DACH BEKOMMT entscheidet wants_access(): hoch genug, Grundriss groß genug, und ein eigener,
##     aus der Gebäudeposition geseedeter Würfel. Derselbe Platz hat bei jedem Start dasselbe Dach, und der
##     Stadt-RNG verschiebt sich nicht (er darf hier nicht angefasst werden).
##   - DIE DACHPLATTE baut building_builder._add_roof; ihre Maße stehen hier (PLATE_*), damit Optik und
##     Kollision dieselbe Zahl benutzen. Der Fußboden des Dachs ist die Oberkante dieser Platte: DECK_HEIGHT
##     über der Gebäudeoberkante.
##   - GEBAUT WIRD ERST BEIM ERSTEN BETRETEN (building_interiors._build_rooftop). 1.008 Häuser dauerhaft mit
##     Brüstung wären ein paar tausend Meshes für nichts – man betritt in einem Spiel eine Handvoll Dächer.
##   - DIE NAVIGATION liegt als eigenes kleines NavigationMesh auf dem Deck, von der Brüstung eingerückt und
##     um die vorhandenen Dachaufbauten herum: build_navigation(rects, blockers) kennt Sperrflächen, und
##     deck_blockers() liest sie aus dem fertigen Gebäude (Klimageräte, Antennenmast, Dachtafel). So bleiben
##     die Aufbauten stehen, wo der Stadtbau sie hingesetzt hat – niemand wird zur Laufzeit verschoben.
##   - DAS DECKPROGRAMM (_deck_programme) macht aus der leeren Platte ein Dach, das nach Zukunft aussieht:
##     Landekreis, Krone und Antennen auf dem Aufzugshaus, Klimablock, Solarreihe, Kabeltrasse, Pflanzkübel,
##     Bänke. Regel dafür: Was HÖHER als STEP_OVER ist und auf dem Deck steht, kommt in "walls" (Kollision)
##     UND in "blockers" (Navigation) – die Teile von build() sieht deck_blockers() nämlich nie, es liest nur
##     den Gebäudekörper. Flache Markierungen, Leisten und Kübel im Brüstungsstreifen sperren nichts.
## Alles hier ist zustandslos (static). Koordinaten sind LOKAL zum Gebäudemittelpunkt in x/z und zum
## Dachfußboden in y (wie bei einer Etage). Rechtecke: {"center": Vector2, "half": Vector2}.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const InteriorFloors = preload("res://scripts/world/interior_floors.gd")
## Belag des Decks (shaders/deck_surface.gdshader): Plattenraster, Warnstreifen, Pfützen, Saum – siehe _deck_material
const DECK_SHADER := preload("res://shaders/deck_surface.gdshader")

const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]

## --- Dachplatte (building_builder._add_roof baut sie, hier stehen ihre Maße) ------------------------
const PLATE_THICKNESS := 0.3      # Dicke der Platte, die die Fenstertextur oben abdeckt
const PLATE_OVERHANG := 0.15      # so weit steht sie über die Fassade hinaus (Gesims)
const PLATE_RISE := 0.1           # Mitte der Platte über der Gebäudeoberkante
## Fußboden des Dachs über der Gebäudeoberkante = Oberkante der Platte. Auf dieser Höhe liegen Navigation,
## Brüstung, Aufzugshaus und der Ausstiegspunkt.
const DECK_HEIGHT := PLATE_RISE + PLATE_THICKNESS / 2.0

## --- Wer bekommt Dachzugang -------------------------------------------------------------------------
## Etwa jedes dritte Hochhaus. Mehr wäre kein Vorteil mehr, sondern Normalzustand: Wer ein Dach sucht, soll
## zwischen den Häusern wählen müssen. Der Wert liegt höher als ein Drittel, weil danach noch die Häuser mit
## Dach-Werbetafel ausscheiden (building_builder.gd) – gemessen bleiben 30 % der Hochhäuser übrig.
const ACCESS_CHANCE := Config.ROOF_ACCESS_CHANCE
const MIN_HEIGHT := Config.ROOF_MIN_HEIGHT
## Kleinster Grundriss. Gemessen an der echten Stadt: 859 Häuser haben einen Aufzug, aber nur 46 sind breiter
## als 9 m – bei 9 m gäbe es überhaupt kein Dach. Bei 6 m bleiben 168 Kandidaten (davon bekommt ein Drittel
## ein Dach), und geometrisch passt es: Brüstung (0,3) + Navigationsrand (0,55) je Seite lassen auf 6 m noch
## 4,3 m Deck, der 1,8 m tiefe Schacht steht an einer Kante.
const MIN_DECK := Config.ROOF_MIN_DECK
## Nur für Häuser mit zurückgesetztem Aufbau ("_Tier"): So breit muss der freie Ring um den Aufbau auf JEDER
## Seite sein, sonst gibt es kein Dach. Brüstung + Navigationsrand + Schachttiefe + Wendeplatz.
## Auf der Aufzugsseite müssen nebeneinander Platz haben: Brüstung (0,3), Aufzugshaus (1,8), ein Gehweg
## davor (~1,5) und der Sicherheitsabstand zum Aufbau (NAV_INSET). Darunter steigt man in einen Schlitz aus.
const MIN_RING := 4.2
## Eigener Würfel; build() benutzt zusätzlich SEED_OFFSET + 1 für die Lüfterkästen und DECK_SALT für das
## Deckprogramm. Belegt sind damit: 7001, 7103, 7211, 7331, 7717, 7823, 7919, 4242, 8081 (+1),
## 8117 (+1, +2), 8231, 8353, 8419, 9137, 9311 (advertising_builder), 9473 (hier).
const SEED_OFFSET := 8081
const DECK_SALT := 9473

## --- Brüstung ---------------------------------------------------------------------------------------
## Hüfthoch wie die aufgeschnittenen Innenwände – aber NUR ZU SEHEN. Aufgehalten wird man am Sockel
## (PARAPET_SOLID), darüber stehen Pfosten und Handlauf ohne Kollision (InteriorFloors.window_band). Eine
## massive Hüfthöhe stünde 29 cm unter der Mündung: Der Schuss nach unten schlüge in der eigenen Brüstung ein
## (gemessen: erst ab 25 m Abstand frei), und von der Straße träfe niemand zurück. Warum der Sockel hier
## niedriger ist als eine Fensterbank, steht in config.gd.
const PARAPET_HEIGHT := Config.RAIL_HEIGHT
const PARAPET_SOLID := Config.PARAPET_SOLID
const PARAPET_THICKNESS := 0.3
const EDGE_COLOR := Color(0.55, 0.85, 1.0)   # kühles Führungslicht – nicht das Amber des Aufzugs, kein Neon
const EDGE_ENERGY := 0.9          # so viel, dass die Kante im Dunkeln steht, ohne das Deck auszuleuchten
## Material von Sockel, Pfosten und Handlauf. NICHT materials.roof: Die Dachplatte der Stadt ist fast schwarz,
## und ein schwarzes Geländer vor nächtlichem Himmel ist kein Geländer, sondern ein schwebender Leuchtstrich –
## auf den ersten Bildern sah das Deck aus wie ein Becken mit Lichtkante. Ein heller Beton hebt Sockel und
## Pfosten vom Deck ab, und erst dadurch liest man die Lücke dazwischen als Brüstung.
const PARAPET_COLOR := Color(0.44, 0.46, 0.53)

## --- Bodenbelag und Licht ---------------------------------------------------------------------------
## Die Dachplatte der Stadt ist fast schwarz (materials.roof). Von oben betrachtet wäre das begehbare Deck
## damit ein Loch, in dem die Figuren schweben. Ein eigener, etwas hellerer Belag auf der Platte macht daraus
## sichtbaren Boden – EIN Mesh mit dem Deck-Shader (DECK_SHADER, _deck_material): 1-m-Plattenraster mit hellen
## Fugen, gelb schraffierter Warnstreifen vor der Brüstung, kühler Saum unter dem Handlauf und Pfützen, die mit
## dem Wetter kommen und gehen. Ein glatter Einheitston las sich aus 25 m als Platte, nicht als Boden.
const DECK_COLOR := Color(0.27, 0.29, 0.35)
const DECK_MAT_THICKNESS := 0.04
## Warnstreifen 0,45–0,85 m vor der Brüstung: Gelb, matt (Emission 0.5 – Fläche, kein Neon), als Schraffur und
## nicht als Rahmen: Ein durchgehender gelber Rahmen plus Handlauf-Licht war wieder das "Becken mit Lichtkante".
const DECK_STRIPE_COLOR := Color(0.85, 0.75, 0.2)
const DECK_STRIPE_GLOW := 0.5
## Eigenleuchten des Belags (× Albedo), damit das dunkle Deck nachts nicht als Loch liest.
const DECK_SELF_GLOW := 0.25
## Ein einziges Licht über der Mitte: Das Deck ist im Freien, der Mond allein macht es nicht lesbar, und
## vier Agenten sollen als Figuren erkennbar sein und nicht als Silhouetten. Es entsteht erst mit dem Deck.
const DECK_LIGHT_COLOR := Color(0.72, 0.85, 1.0)
const DECK_LIGHT_ENERGY := 2.6
const DECK_LIGHT_HEIGHT := 2.8

## --- Lüfterkästen -----------------------------------------------------------------------------------
## Ein leeres Deck sieht aus wie ein Fehler, und im Gefecht braucht man etwas zum Dahinterducken. Zwei
## Kästen in den Ecken GEGENÜBER dem Aufzug: Dort steht das Aufzugshaus nie, egal an welcher Wand der
## Schacht sitzt – so kann nichts ineinander ragen. Klimageräte auf dem freien Dach gibt es dafür keine
## (building_builder._add_roof): Ein 2 m breiter Kasten mitten auf einem 6-m-Deck macht daraus zwei Inseln.
const VENT_SIZE := Vector3(0.9, 0.75, 0.9)
const VENT_CHANCE := 0.75         # je Ecke – manchmal steht nur einer da
## Eigener heller Ton statt materials.metal: Ein unbeleuchteter Metallkasten ist nachts schwarz und steht
## damit als schwarzer Fleck auf einem dunklen Deck. Auf den ersten Bildern war von beiden Kästen nichts zu
## erkennen – das Deck sah leer aus, obwohl die Deckung dastand.
const VENT_COLOR := Color(0.33, 0.35, 0.41)
## Das Lichtband läuft AUSSEN um den Kasten herum. Vorher war es schmaler als der Kasten und lag damit
## vollständig IN ihm: Es hat nichts beleuchtet, weil man es gar nicht sehen konnte.
const VENT_BAND_OUT := 0.04
const VENT_BAND_Y := 0.52         # knapp unter der Oberkante, auf Kniehöhe einer Figur dahinter

## --- Aufzugshaus ------------------------------------------------------------------------------------
const HOUSE_CAP := 0.55           # Deckel über dem Schacht (der Schacht selbst kommt aus build_lift)
## Der Schacht (InteriorFloors.build_lift) ist dunkelgrau – in einer beleuchteten Etage genau richtig, oben
## im Freien verschwindet er. Auf den ersten Bildern blieb vom Aufzugshaus nur der leuchtende Türrahmen übrig:
## ein Amber-Rechteck, das wie ein Fußballtor auf dem Deck stand. Der Deckel bekommt darum denselben hellen
## Beton wie die Brüstung (PARAPET_COLOR – beides ist Dacharchitektur, beides soll man sehen), und ein schmales
## Lichtband dicht darunter zeichnet den Körper des Hauses nach. Das Band zeigt aus JEDER Richtung, wo man
## herauskommt – auch wenn man von hinten auf das Haus schaut und den Türrahmen gar nicht sieht.
const HOUSE_BAND := 0.08          # Höhe des Lichtbands
const HOUSE_BAND_OUT := 0.09      # so weit steht es über die Schachtwände hinaus
const HOUSE_BAND_ENERGY := 1.6
## Bake auf dem Deckel. AMBER, nicht rot: Das rote Blinklicht auf dem Antennenmast steht auf demselben Dach –
## zwei rote Lichter drei Meter nebeneinander sagen nichts mehr. Amber ist im ganzen Spiel die Farbe des
## Aufzugs (Türrahmen, Kabinenboden, Stockwerksanzeige), und genau das ist die Nachricht: hier geht es runter.
const BEACON_COLOR := InteriorFloors.LIFT_COLOR
const BEACON_ENERGY := 4.0        # 6.0 war aus der Nähe ein Feuerball, der den halben Ausstieg überstrahlte
const BEACON_LIGHT := 1.6
const BEACON_RANGE := 6.0
## Oberkante des Deckels über dem Deck – darauf stehen Krone und Antennen des Deckprogramms.
const CAP_TOP := InteriorFloors.LIFT_HEIGHT + HOUSE_CAP

## --- Deckprogramm -----------------------------------------------------------------------------------
## Alle Maße FEST oder auf 0,25/0,5 m gerastert: MeshFactory cacht nach exakter Größe, und jede errechnete
## Größe wäre ein eigenes Mesh. Leuchtstärken nach dem Budget der Palette (large 0,8–2,0, Leisten 2–4;
## Punkte dürfen hell sein). Nichts unter 0,2 m Kantenmaß leuchten lassen – das aliast bei halber Auflösung.
## Krone des Aufzugshauses: vier Pfosten mit Leuchtspitzen auf den Deckelecken, in der Farbe des Aufzugs –
## dieselbe Nachricht wie Band und Bake ("hier geht es runter"), aus der Ferne als Punktquadrat lesbar.
const CROWN_POST := Vector3(0.16, 0.5, 0.16)
const CROWN_TIP := Vector3(0.22, 0.22, 0.22)
const CROWN_ENERGY := 2.5
## Antennenbündel auf dem Deckel, hinten (an der Brüstung): drei Masten verschiedener Höhe mit roten Spitzen,
## dazu eine Schüssel. Sie fangen ÜBER HEAD_ROOM an und sperren deshalb nichts – und stehen auf dem Deckel,
## wo ohnehin niemand geht. Rot wie der Antennenmast des Stadtbaus (dieselbe Warnlicht-Sprache).
const MAST_RADIUS := 0.05
const MAST_HEIGHTS: Array[float] = [3.0, 4.0, 2.0]
const MAST_SPACING := 0.65
const TIP_COLOR := Color(1.0, 0.16, 0.12)
const TIP_ENERGY := 6.0           # ein Punkt von 16 cm darf hell sein, Fläche hat er keine
const ANTENNA_CHANCE := 0.8
## Landekreis (ab HELIPAD_MIN) bzw. Schwebe-Pad mit vier Eckwinkeln (ab PAD_MIN) in der Deckmitte. Beides
## FLACH (≤ 0,13 m): Man steht darauf, es sperrt nichts. Der Kreisradius bleibt unter 0,3·Grundriss – bei
## einem Haus mit zurückgesetztem Aufbau (Ring ≥ 4,2 m, Aufbau ≥ 0,68·Grundriss) liegt er damit unter dem
## Aufbau und ragt nirgends heraus.
const PAD_MIN := 6.5
const PAD_SQUARE := 2.4
const PAD_MARK := Vector3(0.8, 0.04, 0.22)   # ein Schenkel eines Eckwinkels (entlang u), 0,22 gegen Aliasing
const PAD_COLOR := Color(0.85, 1.0, 0.92)
const PAD_ENERGY := 1.6
const PAD_CHANCE := 0.8
const HELIPAD_MIN := 9.0
const HELIPAD_RING := 0.35        # Breite des Leuchtrings
const HELIPAD_ENERGY := 1.4       # große Fläche: über 1,6 bläht der Ring, über 2 wird er weiß
## Klimablock an der Wand GEGENÜBER dem Aufzug, mittig zwischen den Lüfterkästen (ab AC_MIN – auf einem
## 7-m-Deck nähme er mit den Kästen zusammen die ganze hintere Kante weg, und von der schießt man). Er ist
## Deckung: Kollision UND Sperrfläche, wie die Lüfterkästen. Bündig an der Brüstung teilt er nichts in Inseln.
const AC_MIN := 9.0
const AC_SIZE := Vector3(2.4, 1.4, 1.2)     # (entlang der Wand, Höhe, Tiefe zum Deck)
const AC_BAND_Y := 1.1
const AC_CHANCE := 0.7
## Kabeltrasse vom Klimablock zum Aufzugshaus: 1-m-Module (MultiMesh), 0,1 m hoch – man steigt darüber.
## Sie läuft an der Bankseite entlang, damit sie den Landekreis in der Mitte nicht kreuzt.
const TRAY_MODULE := Vector3(0.3, 0.1, 1.0)  # (quer, Höhe, entlang)
const TRAY_COLOR := Color(0.24, 0.25, 0.29)
## Solarreihe an EINER Seitenwand (ab PANEL_MIN; die Seite weg vom Aufzugsversatz). Gekippte Platten auf
## Böcken mit Leuchtkante oben: eine Reihe kurzer Lichtstriche liest man aus 70 m als Reihe – das ist die
## Wiederholung, die ein Dach von oben braucht. Die Reihe ist 0,85 m hoch, also Deckung: Kollision UND
## Sperrfläche als EIN Rechteck (die Platten stehen dicht, Lücken wären Fallen). Sie kostet die Kante
## dieser einen Seite als Schussposition; darum nur ab 10 m Deck und nur eine Seite.
const PANEL_MIN := 10.0
const PANEL := Vector3(1.0, 0.06, 1.6)      # (Tiefe zum Deck, Dicke, Breite entlang der Wand)
const PANEL_PITCH := 1.8
const PANEL_TILT := 0.49          # 28° – flacher liest man die Kippung von oben nicht mehr
const PANEL_RACK := Vector3(0.5, 0.35, 1.4)
const PANEL_STRIP := Vector3(0.22, 0.04, 1.5)
const PANEL_COLOR := Color(0.1, 0.16, 0.3)   # dunkles Glas
const PANEL_STRIP_ENERGY := 2.2
const PANEL_ROW_HEIGHT := 0.9     # Kollisionshöhe der Reihe (Bock 0,35 + gekippte Platte 0,47 + Luft)
const PANEL_CHANCE := 0.65
## Schwebende Bänke an der anderen Seitenwand: ein Betonblock über einer Leuchtleiste. 0,45 m hoch, also
## unter STEP_OVER – wie die kleinen Lüfter sperren sie nichts und bekommen keine Kollision; sie stehen bis
## auf 0,15 m im Brüstungsstreifen, den die Navigation ohnehin meidet (EDGE_INSET).
const BENCH := Vector3(0.5, 0.3, 1.8)       # (Tiefe zum Deck, Höhe, Länge entlang der Wand)
const BENCH_SEAT_Y := 0.3         # Mitte des Blocks: Sitzfläche bei 0,45
const BENCH_STRIP := Vector3(0.22, 0.05, 1.6)
const BENCH_STRIP_Y := 0.1
const BENCH_COLOR := Color(0.5, 0.52, 0.58)
const BENCH_STRIP_ENERGY := 2.0
const BENCH_CHANCE := 0.7
## Pflanzkübel an der Aufzugswand, links und rechts vom Haus, IM Brüstungsstreifen (0,45 m tief ab der
## Brüstung, die Navigation endet 0,4 m davor): Grün ist auf diesen Dächern sonst nirgends, und aus der
## Vogelperspektive ist eine Reihe dunkler Kübel mit hellem Rand das, was ein Deck von einer Platte
## unterscheidet. 1-m-Module in zwei MultiMeshes (Kübel, Bewuchs).
const PLANTER := Vector3(1.0, 0.45, 0.45)   # (entlang der Wand, Höhe, Tiefe)
const PLANTER_PITCH := 1.1
## Bewuchs: ein Quader je Kübel, den der Laub-Shader (materials.foliage; shape 0 lässt die Form stehen) zu
## Büscheln ausfranst. BREITER als Kübel und Takt (1,15 > 1,1): Die Kästen überlappen 5 cm, die Reihe wird eine
## durchgehende Hecke, und die Per-Instanz-Muster des Shaders verstecken die Nähte. Tiefer als der Trog (0,5) und
## um FOLIAGE_SHIFT zum Deck gerückt: Vorn hängen die Fransen über den Trogrand, hinten bleibt alles innerhalb
## der Brüstungs-Innenkante. Die Unterkante steckt FOLIAGE_SINK tief im Trog, die Oberkante liegt 0,75 m über
## dem Deck. Rein optisch: Kübel und Bewuchs stehen weder in walls noch in blockers.
const FOLIAGE := Vector3(1.15, 0.4, 0.5)
const FOLIAGE_SHIFT := 0.04
const FOLIAGE_SINK := 0.1
## Büschelmaß 4,5 je Meter (~25 cm): vier bis fünf Blattmassen je Kasten. 7,0 wie bei den Innenraum-Töpfen gäbe
## 14-cm-Büschel – aus 25–35 m ein bis zwei Bildpunkte, also grünes Flimmern. glow 0,3 wie das Laub im Park.
const FOLIAGE_CLUMP := 4.5
const FOLIAGE_GLOW := 0.3
const PLANTER_COLOR := Color(0.38, 0.4, 0.46)
const FOLIAGE_COLOR := Color(0.16, 0.36, 0.2)
const PLANTER_CHANCE := 0.75

## --- Navigation -------------------------------------------------------------------------------------
const NAV_INSET := Config.ROOF_NAV_INSET    # Abstand zu Dachaufbauten (Aufzugshaus, Mast, Lüfter)
## Bis so dicht vor die Brüstung darf man treten. Das ist die Zahl, die über den Schusswinkel nach unten
## entscheidet – jeder halbe Meter mehr kostet aus 12 m Höhe rund 20 m Mindestschussabstand.
const EDGE_INSET := Config.ROOF_EDGE_INSET
const NAV_GRID := InteriorFloors.NAV_GRID
const NAV_MIN_CELL := 0.2
const NAV_Y := InteriorFloors.NAV_Y
## Aufbauten, die erst darüber anfangen, stehen niemandem im Weg (Warnlicht auf dem Mast, Dachtafel auf Stelzen).
const HEAD_ROOM := 2.0
## Flache Kästen (kleine Lüfter) sperren nichts – über die steigt man. Sonst zerschnitten drei Klimageräte
## ein 6-m-Deck in Inseln, und das Dach wäre nur noch eine Sackgasse vor der Aufzugstür.
const STEP_OVER := 0.6

## --- Eigene Dachkante des Hauses (Nutzer 2026-10-13: „Vom Lab kommt man auch auf Dach mit dem Aufzug“) -----------
## Meta an Teilen, die der STADTBAU auf die Dachkante stellt und die dort bleiben sollen wie eine Brüstung: Attika und
## Leuchtschrift des Cyber Labs (building_builder._add_lab_parapet / _add_lab_sign). Ein Knoten mit dieser Meta – samt
## Teilbaum –
##   - wird vom schlanken Dach NICHT weggeschrumpft (building_interiors._clear_lift_house). WARUM: Beim großen Labor steht
##     der Aufzug neben der Haupttür (LIFT_BESIDE_DOOR_FROM), also genau unter der Schrift, und die Attika läuft über die
##     ganze Aufzugswand – beides verschwände sonst, sobald jemand hochfährt oder ein Flugwagen das Dach prüft;
##   - zählt NICHT als Sperrfläche (deck_blockers): Er steht im Brüstungsstreifen, den die Navigation ohnehin meidet
##     (EDGE_INSET). Um NAV_INSET aufgeblasen nähme er dem Deck aber 15 cm Kante, und von der schießt man auf die Straße.
const KEEP_META := "roof_keep"
## Meta am Gebäudekörper: Das Haus bringt seine eigene Brüstung mit (Attika des Cyber Labs). Das Dach baut dann keine
## zweite sichtbare darauf (build parapet = false: Pfosten und Handlauf stünden in der Attika); die Kollision des
## Sockels an der Deckkante bleibt.
const OWN_PARAPET_META := "roof_own_parapet"


# ==============================================================================
#  WER BEKOMMT EIN DACH
# ==============================================================================

## Soll dieses Haus einen Dachzugang bekommen? Deterministisch aus der Gebäudeposition – dasselbe Haus hat
## bei jedem Start dasselbe Dach, und der Stadt-RNG bleibt unberührt.
##   base:      Mitte der Unterkante in Weltkoordinaten
##   size:      Maße des Hauptkörpers
##   deck_ring: freier Ring um einen zurückgesetzten Aufbau auf dem Dach (INF = kein Aufbau)
## Ob es den Aufzug wirklich gibt, weiß erst building_interiors._choose_lift – das Ergebnis hier ist der
## Wunsch, die Mechanik hat das letzte Wort.
## Passt überhaupt ein begehbares Dach auf dieses Haus? Reine Geometrie, kein Würfel: mindestens zwei Etagen
## (sonst gibt es keinen Aufzug), Deck breit genug, freier Ring um einen Aufbau. Seit 2026-09-27 bekommt JEDES
## solche Haus ein Dach (Config: JEDES HAUS MIT AUFZUG) – wants_access() sagt nur noch, ob es frei geplant ist.
static func can_access(size: Vector3, deck_ring: float) -> bool:
	return size.y >= 2.0 * Config.FLOOR_HEIGHT and minf(size.x, size.z) >= MIN_DECK and deck_ring >= MIN_RING


## Plant der Stadtbau dieses Dach FREI (keine Klimageräte, volles Deckprogramm)? Würfel aus der Position.
static func wants_access(base: Vector3, size: Vector3, deck_ring: float) -> bool:
	if size.y < MIN_HEIGHT or minf(size.x, size.z) < MIN_DECK or deck_ring < MIN_RING:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(base.x * 10.0), SEED_OFFSET, roundi(base.z * 10.0)))
	return rng.randf() < ACCESS_CHANCE


# ==============================================================================
#  MODELL
# ==============================================================================

## Brüstung und Aufzugshaus einer Dachfläche, lokal zum Dachfußboden (y = 0 ist die Oberkante der Dachplatte).
## Der Schacht selbst kommt von InteriorFloors.build_lift – er ist auf jeder Etage derselbe, auch hier oben;
## dieses Dach setzt nur den Deckel und das Warnlicht darauf.
## Liefert {"node": Node3D, "walls": Array (Kollisionsrechtecke mit "height"), "blockers": Array
## (Sperrflächen für die Navigation), "lights": int}. seed_pos = Gebäudeposition für den eigenen Würfel.
## lean = true: SCHLANKES Dach auf einem Haus, dessen Aufbauten stehen geblieben sind (nicht frei geplant, siehe
## can_access): nur Deck, Brüstung und Aufzugshaus – keine Lüfterkästen, kein Deckprogramm, die stünden sonst
## zwischen Wassertank und Satellitenschüssel.
## WAHRZEICHEN-DÄCHER (ROOF SPEC, building_interiors._build_spec_rooftop): size ist dann die DECKBOX, nicht das Haus.
##   parapet = false: keine sichtbare Brüstung (Zinnen und Ränder hat das Wahrzeichen selbst) – die Kollision des
##     Sockels bleibt (unsichtbares Geländer an der Deckkante).
##   deck_mat = false: kein eigener Belag (das Wahrzeichen hat seinen Terrassenboden).
##   lift_size/lift_shift: Liftrahmen, falls der Schacht nicht an einer Wand der Deckbox steht (Kiosk am Turmschaft);
##     ZERO = die Deckbox selbst. lift_shift ist relativ zur Deckmitte.
static func build(materials: MaterialLibrary, size: Vector3, lift_normal: Vector3, lift_offset: float,
		seed_pos: Vector3, lean := false, parapet := true, deck_mat := true, lift_size := Vector3.ZERO,
		lift_shift := Vector3.ZERO) -> Dictionary:
	var node := Node3D.new()
	node.name = "Rooftop"
	var walls: Array = []
	var blockers: Array = []
	# Die zerstörbaren Dachaufbauten (siehe _unit). Sie entstehen zu spät für props.setup() und müssen vom
	# Aufrufer nachgemeldet und beim Abräumen des Dachs wieder abgemeldet werden.
	var units: Array = []
	var concrete := materials.make(PARAPET_COLOR, 0.9, 0.0)   # Brüstung und Aufzugshaus, siehe PARAPET_COLOR
	var edge := materials.emissive(EDGE_COLOR, EDGE_ENERGY)

	# Bodenbelag innerhalb der Brüstung (Deck-Shader, siehe _deck_material), dazu ein Licht darüber (DECK_LIGHT_*)
	var deck := Vector3(size.x - 2.0 * PARAPET_THICKNESS, DECK_MAT_THICKNESS, size.z - 2.0 * PARAPET_THICKNESS)
	if deck_mat:
		node.add_child(MeshFactory.instance(MeshFactory.box(deck), _deck_material(materials, deck),
			Vector3(0.0, DECK_MAT_THICKNESS / 2.0, 0.0)))
	node.add_child(MeshFactory.omni_light(DECK_LIGHT_COLOR, DECK_LIGHT_ENERGY,
		maxf(size.x, size.z) * 0.8, Vector3(0.0, DECK_LIGHT_HEIGHT, 0.0)))

	# Brüstung: vier Geländer auf der Dachkante – Sockel, Pfosten, Handlauf mit Leuchtkante, genau dieselbe
	# Fensterfront wie an einer geöffneten Etage (InteriorFloors.window_band). Kollision bekommt nur der
	# Sockel: Über den schießt man hinweg und hinter dem duckt man sich weg, durch die Lücke darüber kommt
	# der Schuss von unten zurück. Die Geländer an den x-Seiten laufen über die ganze Länge, die an den
	# z-Seiten enden davor – so ist jede Ecke genau einmal gebaut und nichts flimmert ineinander.
	for normal: Vector3 in SIDES:
		var half_ext := MeshFactory.facade_half_extent(size, normal)
		var length := MeshFactory.side_half_length(size, normal) * 2.0
		if absf(normal.x) < 0.5:
			length -= PARAPET_THICKNESS * 2.0
		var at := normal * (half_ext - PARAPET_THICKNESS / 2.0)
		if parapet:
			InteriorFloors.window_band(node, concrete, edge, normal, at, length, PARAPET_THICKNESS,
				PARAPET_SOLID, PARAPET_HEIGHT)
		walls.append(_wall(InteriorFloors.rect_along(normal, 0.0, length / 2.0,
			half_ext - PARAPET_THICKNESS / 2.0, PARAPET_THICKNESS / 2.0), PARAPET_SOLID, true))

	# Aufzugshaus: Deckel auf dem Schacht, bündig mit dessen Vorderkante – die Stockwerksanzeige sitzt davor
	# und bleibt sichtbar. Darauf ein rotes Warnlicht: So findet man den Ausstieg auch aus der Ferne.
	# Liftrahmen: die Deckbox selbst oder (Wahrzeichen-Kiosk) ein eigener Rahmen, verschoben um lift_shift.
	var frame := size if lift_size == Vector3.ZERO else lift_size
	var tangent := lift_normal.cross(Vector3.UP)
	var face := MeshFactory.facade_half_extent(frame, lift_normal) - Config.WALL_THICKNESS
	var house := lift_normal * (face - InteriorFloors.LIFT_DEPTH / 2.0) + tangent * lift_offset
	if lift_shift != Vector3.ZERO:
		house += lift_shift
	var cap_y := InteriorFloors.LIFT_HEIGHT + HOUSE_CAP / 2.0
	node.add_child(MeshFactory.instance(
		MeshFactory.box(MeshFactory.wall_box(InteriorFloors.LIFT_WIDTH + 0.3, HOUSE_CAP, InteriorFloors.LIFT_DEPTH, lift_normal)),
		concrete, house + Vector3(0.0, cap_y, 0.0)))
	# Lichtband rings um das Haus, dicht unter dem Deckel: zeichnet den Körper des Hauses nach (siehe HOUSE_BAND)
	node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(
		InteriorFloors.LIFT_WIDTH + 2.0 * HOUSE_BAND_OUT, HOUSE_BAND, InteriorFloors.LIFT_DEPTH + 2.0 * HOUSE_BAND_OUT, lift_normal)),
		materials.emissive(InteriorFloors.LIFT_COLOR, HOUSE_BAND_ENERGY),
		house + Vector3(0.0, InteriorFloors.LIFT_HEIGHT - HOUSE_BAND / 2.0 - 0.06, 0.0), false))
	var beacon_at := house + Vector3(0.0, InteriorFloors.LIFT_HEIGHT + HOUSE_CAP + 0.14, 0.0)
	node.add_child(MeshFactory.instance(MeshFactory.sphere(0.14, 0.28), materials.emissive(BEACON_COLOR, BEACON_ENERGY), beacon_at, false))
	node.add_child(MeshFactory.omni_light(BEACON_COLOR, BEACON_LIGHT, BEACON_RANGE, beacon_at))

	# Kollision des Hauses: zwei Seitenwände und die beiden Frontstücke neben der Tür. Die Rückwand steht an
	# der Brüstung, die hat schon eine.
	var post := (InteriorFloors.LIFT_WIDTH - InteriorFloors.LIFT_OPENING) / 2.0
	var front := face - InteriorFloors.LIFT_DEPTH
	var house_height := InteriorFloors.LIFT_HEIGHT + HOUSE_CAP
	var first_house_wall := walls.size()
	for s: float in [-1.0, 1.0]:
		walls.append(_wall(InteriorFloors.rect_along(lift_normal, lift_offset + s * (InteriorFloors.LIFT_WIDTH / 2.0 - 0.06), 0.06,
			face - InteriorFloors.LIFT_DEPTH / 2.0, InteriorFloors.LIFT_DEPTH / 2.0), house_height))
		walls.append(_wall(InteriorFloors.rect_along(lift_normal, lift_offset + s * (InteriorFloors.LIFT_OPENING / 2.0 + post / 2.0), post / 2.0,
			front + 0.05, 0.05), house_height))
	if lift_shift != Vector3.ZERO:
		# Kiosk im eigenen Liftrahmen: die Hauswände mitschieben (die Brüstung bleibt an der Deckkante)
		for i in range(first_house_wall, walls.size()):
			var wall: Dictionary = walls[i]
			wall["center"] = Vector2(wall["center"]) + Vector2(lift_shift.x, lift_shift.z)

	# Lüfterkästen in den beiden Ecken gegenüber dem Aufzug (siehe VENT_SIZE). Sie sind Deckung, also mit
	# Kollision – und Sperrfläche, damit niemand hindurchläuft.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(seed_pos.x * 10.0), SEED_OFFSET + 1, roundi(seed_pos.z * 10.0)))
	if lean:
		return {"node": node, "walls": walls, "blockers": blockers, "lights": 2, "props": units}
	var u_edge := MeshFactory.side_half_length(size, lift_normal) - PARAPET_THICKNESS - VENT_SIZE.x / 2.0 - 0.1
	var v_far := -(face + Config.WALL_THICKNESS - PARAPET_THICKNESS - VENT_SIZE.z / 2.0 - 0.1)
	for s: float in [-1.0, 1.0]:
		if rng.randf() > VENT_CHANCE or u_edge < 0.6:
			continue
		var area := InteriorFloors.rect_along(lift_normal, s * u_edge, VENT_SIZE.x / 2.0, v_far, VENT_SIZE.z / 2.0)
		var at: Vector2 = area["center"]
		var half: Vector2 = area["half"]
		# Kasten, Deckblech und Leuchtband hängen an einem Träger auf dem Fußpunkt (siehe _unit): so ist der
		# Lüfterkasten EIN beschießbares Objekt. Die Teile behalten ihre Maße, nur ihre Höhe ist jetzt lokal.
		var vent := _unit(node, units, "RoofVent", "roof_unit", Vector3(at.x, 0.0, at.y), VENT_SIZE.y)
		vent.add_child(MeshFactory.instance(MeshFactory.box(Vector3(half.x * 2.0, VENT_SIZE.y, half.y * 2.0)),
			materials.make(VENT_COLOR, 0.6, 0.5), Vector3(0.0, VENT_SIZE.y / 2.0, 0.0)))
		vent.add_child(MeshFactory.instance(MeshFactory.box(Vector3(half.x * 2.0 - 0.2, 0.04, half.y * 2.0 - 0.2)), materials.metal,
			Vector3(0.0, VENT_SIZE.y + 0.02, 0.0)))
		# Leuchtband außen um den Kasten – erst so ist die Deckung im Dunkeln zu sehen (siehe VENT_BAND_OUT)
		vent.add_child(MeshFactory.instance(MeshFactory.box(Vector3(half.x * 2.0 + VENT_BAND_OUT, 0.05, half.y * 2.0 + VENT_BAND_OUT)), edge,
			Vector3(0.0, VENT_BAND_Y, 0.0), false))
		walls.append(_wall(area, VENT_SIZE.y))
		blockers.append(InteriorFloors.rect(at, half + Vector2(NAV_INSET, NAV_INSET)))

	# Das Deckprogramm: alles Weitere, was auf dem Deck steht (siehe Kopfkommentar und _deck_programme)
	_deck_programme(node, materials, size, lift_normal, lift_offset, seed_pos, walls, blockers, edge, units)

	return {"node": node, "walls": walls, "blockers": blockers, "lights": 2, "props": units}


## Belag des Decks: ein PRIVATES ShaderMaterial (DECK_SHADER) – kein make()-Cache, weil das Material die
## Deckmaße kennt: deck_half = halbe Kantenlängen, aus denen der Shader den Abstand zur Brüstung für
## Warnstreifen und Saum aus dem lokalen VERTEX.xz nimmt (das Deck ist eine zentrierte, unverdrehte BoxMesh).
## EIN Material je Deckmaß und Stadtbau (statischer Cache _deck_cache, geteilt von gleich großen Decks;
## register_weather hält es ohnehin bis zum Stadtbau). WARUM: building_interiors baut das Dach bei JEDEM
## Betreten neu – ein frisches Material je Besuch bliebe als tote Referenz in der Wetter-Registry liegen
## (Speicher plus zwei set_shader_parameter je Nässewechsel). Das Plattenmuster bleibt je Haus verschieden,
## weil der Shader seed_xz aus MODEL_MATRIX nimmt, nicht aus dem Material. Der Cache gehört zur
## MaterialLibrary-Instanz (_deck_cache_owner): neuer Stadtbau = neue Bibliothek = neue Registry = leerer Cache.
## NÄSSE: Beim Bau wird der Ist-Stand der Straße übernommen (materials.ground, von weather.gd über
## set_street_wetness gesetzt) – ohne Registry der richtige Rückfall, weil das Deck erst beim Betreten entsteht
## und dann zum Straßenbild passt. Mit Registry (register_weather) setzt diese sofort den letzten Stand und
## zieht das Deck danach mit jedem Wetterwechsel nach.
static var _deck_cache := {}          # Deckmaß (Vector2i, cm) -> ShaderMaterial; gleich große Decks teilen sich das Material, die Variation je Haus kommt im Shader aus MODEL_MATRIX[3].xz (seed_xz), nicht aus dem Material
static var _deck_cache_owner := 0     # instance_id der MaterialLibrary, für die der Cache gilt (neuer Stadtbau = neue Bibliothek = neue Registry)


static func _deck_material(materials: MaterialLibrary, deck: Vector3) -> ShaderMaterial:
	if materials.get_instance_id() != _deck_cache_owner:
		_deck_cache.clear()
		_deck_cache_owner = materials.get_instance_id()
	var key := Vector2i(roundi(deck.x * 100.0), roundi(deck.z * 100.0))
	if _deck_cache.has(key):
		return _deck_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = DECK_SHADER
	mat.set_shader_parameter("base_color", DECK_COLOR)
	mat.set_shader_parameter("deck_half", Vector2(deck.x / 2.0, deck.z / 2.0))
	mat.set_shader_parameter("stripe_color", DECK_STRIPE_COLOR)
	mat.set_shader_parameter("stripe_glow", DECK_STRIPE_GLOW)
	mat.set_shader_parameter("edge_color", EDGE_COLOR)
	mat.set_shader_parameter("self_glow", DECK_SELF_GLOW)
	if materials.ground != null:
		for param: String in ["wetness", "rain_ripples"]:
			var value: Variant = materials.ground.get_shader_parameter(param)
			if value != null:
				mat.set_shader_parameter(param, float(value))
	if materials.has_method("register_weather"):
		materials.call("register_weather", mat)
	_deck_cache[key] = mat
	return mat


## Kollisionsrechteck mit eigener Höhe – building_interiors._add_partition_shapes liest "height" und baut
## daraus einen Quader. Brüstungssockel (0,35 m) und Aufzugshaus (3,15 m) sind eben keine Etagenhöhe.
## railing = true: Der Sockel kommt auf Config.LAYER_RAILING und hält nur Figuren auf, keine Kugeln. Genau
## deshalb schießt man vom Dach auf die Straße und von der Straße zurück. Aufzugshaus und Lüfterkästen
## bekommen das NICHT – die sind Deckung, und als Deckung erkennt man sie auch.
static func _wall(area: Dictionary, height: float, railing := false) -> Dictionary:
	return {"center": area["center"], "half": area["half"], "height": height, "railing": railing}


## ZERSTÖRBARE DACHAUFBAUTEN: Träger-Knoten für EIN Dachobjekt – Ursprung auf dem Fußpunkt, alle Teile als
## Kinder in lokalen Koordinaten. Er trägt Gruppe und Meta nach dem props-Vertrag ("props" + "kind", dazu
## prop_foot/prop_height) UND wandert in die Liste, die build() als deck["props"] zurückgibt.
## WARUM BEIDES: Ein Dach entsteht erst beim ERSTEN BETRETEN (building_interiors._build_rooftop) – props.setup()
## mit seinem Gruppendurchlauf ist da längst durch, die Gruppe allein bewirkt also nichts. Der Aufrufer muss die
## Liste mit props.add_object(knoten, knoten.get_meta("kind")) nachmelden und die zurückgegebenen Props beim
## Abräumen des Dachs mit props.remove_object wieder lösen. OHNE das Abmelden wachsen die Props-Liste und das
## 8-m-Raster bei JEDEM Dachbesuch weiter. Die Gruppe bleibt trotzdem gesetzt: Sie kostet nichts und macht die
## Aufbauten für jeden späteren Sammellauf auffindbar.
static func _unit(node: Node3D, units: Array, unit_name: String, kind: String, at: Vector3, height: float) -> Node3D:
	var carrier := Node3D.new()
	carrier.name = unit_name
	carrier.position = at
	node.add_child(carrier)
	carrier.add_to_group("props")
	carrier.set_meta("kind", kind)
	carrier.set_meta("prop_foot", Vector3.ZERO)   # der Träger steht selbst auf dem Fußpunkt
	carrier.set_meta("prop_height", height)
	units.append(carrier)
	return carrier


# ==============================================================================
#  DECKPROGRAMM
# ==============================================================================

## Was aus einer leeren Platte ein Dach macht. Koordinaten wie im Rest der Datei in WANDKOORDINATEN der
## Aufzugswand: u läuft entlang der Wand (tangent), v zur Wand hin (lift_normal; das Aufzugshaus steht bei
## +v, die Lüfterkästen bei -v). Eigener Würfel aus der Gebäudeposition (DECK_SALT), der Stadt-RNG bleibt
## unberührt. Was höher als STEP_OVER auf dem Deck steht, geht in walls UND blockers; Flaches nicht.
## Gemessen an der echten Stadt: Die Decks sind meist 7–9 m klein. Darum steht das Programm eines kleinen
## Decks nur auf Deckel und Brüstungsstreifen (Krone, Antennen, Kübel, Bank, Pad-Markierung) – erst ab 9 m
## kommen Klimablock und Landekreis dazu, ab 10 m die Solarreihe.
static func _deck_programme(node: Node3D, materials: MaterialLibrary, size: Vector3, lift_normal: Vector3,
		lift_offset: float, seed_pos: Vector3, walls: Array, blockers: Array, edge: Material, units: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(seed_pos.x * 10.0), DECK_SALT, roundi(seed_pos.z * 10.0)))
	var tangent := lift_normal.cross(Vector3.UP)
	var a := MeshFactory.side_half_length(size, lift_normal) - PARAPET_THICKNESS      # halbe Deckbreite (u)
	var b := MeshFactory.facade_half_extent(size, lift_normal) - PARAPET_THICKNESS    # halbe Decktiefe (v)
	var face := MeshFactory.facade_half_extent(size, lift_normal) - Config.WALL_THICKNESS
	var front := face - InteriorFloors.LIFT_DEPTH                                     # Vorderkante des Hauses
	var m := minf(size.x, size.z)
	# Die Seite der Solarreihe: weg vom Aufzugsversatz, damit der Streifen neben dem Haus frei bleibt.
	# Die Bänke (und die Kabeltrasse) nehmen die andere Seite.
	var s_row := -1.0 if lift_offset >= 0.0 else 1.0
	var s_bench := -s_row

	# --- Krone auf dem Deckel des Aufzugshauses (immer) ---
	var crown_mat := materials.emissive(InteriorFloors.LIFT_COLOR, CROWN_ENERGY)
	var posts: Array[Transform3D] = []
	var tips: Array[Transform3D] = []
	var cu := (InteriorFloors.LIFT_WIDTH + 0.3) / 2.0 - 0.15
	var cv := InteriorFloors.LIFT_DEPTH / 2.0 - 0.15
	for su: float in [-1.0, 1.0]:
		for sv: float in [-1.0, 1.0]:
			var foot := _at(tangent, lift_normal, lift_offset + su * cu, face - InteriorFloors.LIFT_DEPTH / 2.0 + sv * cv, 0.0)
			posts.append(Transform3D(Basis.IDENTITY, foot + Vector3(0.0, CAP_TOP + CROWN_POST.y / 2.0, 0.0)))
			tips.append(Transform3D(Basis.IDENTITY, foot + Vector3(0.0, CAP_TOP + CROWN_POST.y + CROWN_TIP.y / 2.0, 0.0)))
	node.add_child(_multimesh("CrownPosts", MeshFactory.box(CROWN_POST), materials.metal, posts, true))
	node.add_child(_multimesh("CrownTips", MeshFactory.box(CROWN_TIP), crown_mat, tips, false))

	# --- Antennenbündel hinten auf dem Deckel ---
	if rng.randf() < ANTENNA_CHANCE:
		var tip_mat := materials.emissive(TIP_COLOR, TIP_ENERGY)
		var v_mast := face - 0.45
		# Masten, Spitzen und Schüssel sind EIN Objekt auf dem Deckel des Aufzugshauses: Träger auf CAP_TOP,
		# alles andere lokal dazu. Höchster Mast 4,0 m plus Spitze – daraus die Trefferhöhe.
		var mast_unit := _unit(node, units, "RoofAntennas", "roof_dish",
			_at(tangent, lift_normal, lift_offset, v_mast, CAP_TOP), float(MAST_HEIGHTS.max()) + 0.26)
		for i in MAST_HEIGHTS.size():
			var h: float = MAST_HEIGHTS[i]
			var u := float(i - 1) * MAST_SPACING
			mast_unit.add_child(MeshFactory.instance(MeshFactory.cylinder(MAST_RADIUS, h), materials.metal,
				_at(tangent, lift_normal, u, 0.0, h / 2.0)))
			mast_unit.add_child(MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), tip_mat,
				_at(tangent, lift_normal, u, 0.0, h + 0.1), false))
		var dish := MeshFactory.instance(MeshFactory.cylinder(0.5, 0.08), materials.make(Color(0.58, 0.58, 0.61), 0.6, 0.2),
			_at(tangent, lift_normal, -MAST_SPACING, 0.0, 1.2))
		dish.rotation = Vector3(deg_to_rad(-55.0), rng.randf() * TAU, 0.0)
		mast_unit.add_child(dish)

	# --- Landekreis oder Schwebe-Pad in der Deckmitte (flach) ---
	if m >= PAD_MIN and rng.randf() < PAD_CHANCE:
		var pad_mat := materials.emissive(PAD_COLOR, HELIPAD_ENERGY if m >= HELIPAD_MIN else PAD_ENERGY)
		if m >= HELIPAD_MIN:
			var r := clampf(snappedf(m * 0.3, 0.5), 2.5, 4.5)
			node.add_child(MeshFactory.instance(MeshFactory.cylinder(r, 0.06), materials.make(Color(0.1, 0.11, 0.13), 0.9, 0.0),
				Vector3(0.0, DECK_MAT_THICKNESS + 0.03, 0.0)))
			node.add_child(MeshFactory.instance(MeshFactory.torus(r - HELIPAD_RING, r, 24, 6), pad_mat,
				Vector3(0.0, DECK_MAT_THICKNESS + 0.07, 0.0), false))
			# Das "H": zwei Balken entlang v, ein Steg quer – Maße je Radiusklasse fest
			var bar := snappedf(r * 0.8, 0.5)
			var gap := snappedf(r * 0.35, 0.25)
			for s: float in [-1.0, 1.0]:
				node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.3, 0.04, bar, lift_normal)), pad_mat,
					_at(tangent, lift_normal, s * gap, 0.0, DECK_MAT_THICKNESS + 0.07), false))
			node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.0 * gap - 0.3, 0.04, 0.3, lift_normal)), pad_mat,
				Vector3(0.0, DECK_MAT_THICKNESS + 0.07, 0.0), false))
		else:
			# Vier Eckwinkel eines Quadrats, acht Schenkel in einem MultiMesh (die v-Schenkel um 90° gedreht)
			var marks: Array[Transform3D] = []
			var half := PAD_SQUARE / 2.0
			var turned := Basis(Vector3.UP, PI / 2.0)
			for su: float in [-1.0, 1.0]:
				for sv: float in [-1.0, 1.0]:
					marks.append(Transform3D(Basis.IDENTITY, _at(tangent, lift_normal,
						su * (half - PAD_MARK.x / 2.0), sv * (half - PAD_MARK.z / 2.0), DECK_MAT_THICKNESS + 0.03)))
					marks.append(Transform3D(turned, _at(tangent, lift_normal,
						su * (half - PAD_MARK.z / 2.0), sv * (half - PAD_MARK.x / 2.0), DECK_MAT_THICKNESS + 0.03)))
			node.add_child(_multimesh("PadMarks", MeshFactory.box(MeshFactory.wall_box(PAD_MARK.x, PAD_MARK.y, PAD_MARK.z, lift_normal)),
				pad_mat, marks, false))

	# --- Klimablock an der Wand gegenüber dem Aufzug, mittig (Deckung: Kollision + Sperrfläche) ---
	var ac_built := false
	if m >= AC_MIN and rng.randf() < AC_CHANCE:
		var v_ac := -b + AC_SIZE.z / 2.0 + 0.05
		var area := InteriorFloors.rect_along(lift_normal, 0.0, AC_SIZE.x / 2.0, v_ac, AC_SIZE.z / 2.0)
		var center := _at(tangent, lift_normal, 0.0, v_ac, 0.0)
		# Kasten, Lamellenfeld, Hauben und Leuchtband als EIN Objekt am Träger auf dem Fußpunkt (siehe _unit).
		var ac := _unit(node, units, "RoofAC", "roof_unit", center, AC_SIZE.y + 0.5)
		ac.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(AC_SIZE.x, AC_SIZE.y, AC_SIZE.z, lift_normal)),
			materials.make(VENT_COLOR, 0.6, 0.5), Vector3(0.0, AC_SIZE.y / 2.0, 0.0)))
		# Lamellenfeld zum Deck hin, zwei Lüfterhauben oben, Leuchtband außen herum wie an den Lüfterkästen
		ac.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(2.0, 0.6, 0.04, lift_normal)), materials.metal,
			_at(tangent, lift_normal, 0.0, AC_SIZE.z / 2.0 + 0.02, AC_SIZE.y * 0.55)))
		for s: float in [-1.0, 1.0]:
			ac.add_child(MeshFactory.instance(MeshFactory.cylinder(0.26, 0.5), materials.metal,
				_at(tangent, lift_normal, s * 0.6, 0.0, AC_SIZE.y + 0.25)))
		ac.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(
			AC_SIZE.x + VENT_BAND_OUT, 0.05, AC_SIZE.z + VENT_BAND_OUT, lift_normal)), edge,
			Vector3(0.0, AC_BAND_Y, 0.0), false))
		walls.append(_wall(area, AC_SIZE.y))
		blockers.append(InteriorFloors.rect(area["center"], area["half"] + Vector2(NAV_INSET, NAV_INSET)))
		ac_built = true

	# --- Solarreihe an einer Seitenwand (Deckung: Kollision + Sperrfläche als EIN Rechteck) ---
	if m >= PANEL_MIN and rng.randf() < PANEL_CHANCE:
		var v0 := -b + VENT_SIZE.z + 1.3           # hinter dem Lüfterkasten samt Abstand
		var v1 := front - 1.2                      # vor der Linie der Hausfront
		var count := int((v1 - v0) / PANEL_PITCH)
		if count >= 2:
			var v_mid := (v0 + v1) / 2.0
			var u_row := s_row * (a - 0.2 - PANEL.x / 2.0)
			# Die Platte kippt um die v-Achse, Außenkante (zur Brüstung) hoch: Drehung um lift_normal bewegt
			# tangent Richtung -UP, darum das Vorzeichen -s_row.
			var tilt := Basis(lift_normal, -s_row * PANEL_TILT)
			var racks: Array[Transform3D] = []
			var panels: Array[Transform3D] = []
			var strips: Array[Transform3D] = []
			var strip_local := tangent * s_row * (PANEL.x / 2.0 - PANEL_STRIP.x / 2.0) + Vector3(0.0, PANEL.y / 2.0 + PANEL_STRIP.y / 2.0, 0.0)
			# Die ganze Reihe ist EIN Objekt: ihre drei MultiMeshes (Böcke, Platten, Leuchtleisten) hängen an
			# einem Träger in der Reihenmitte, die Instanzen liegen lokal dazu. Ein Prop je Platte ginge nicht –
			# ein Feld hat ein MultiMesh, die Platte steckt aber in dreien.
			var row_unit := _unit(node, units, "SolarRow", "roof_unit", _at(tangent, lift_normal, u_row, v_mid, 0.0),
				PANEL_ROW_HEIGHT)
			for k in count:
				var v := (float(k) - float(count - 1) / 2.0) * PANEL_PITCH
				racks.append(Transform3D(Basis.IDENTITY, _at(tangent, lift_normal, 0.0, v, PANEL_RACK.y / 2.0)))
				var pivot := _at(tangent, lift_normal, 0.0, v, PANEL_RACK.y + PANEL.y)
				panels.append(Transform3D(tilt, pivot))
				strips.append(Transform3D(tilt, pivot + tilt * strip_local))
			row_unit.add_child(_multimesh("PanelRacks", MeshFactory.box(MeshFactory.wall_box(PANEL_RACK.x, PANEL_RACK.y, PANEL_RACK.z, lift_normal)),
				materials.metal, racks, true))
			row_unit.add_child(_multimesh("SolarPanels", MeshFactory.box(MeshFactory.wall_box(PANEL.x, PANEL.y, PANEL.z, lift_normal)),
				materials.make(PANEL_COLOR, 0.25, 0.6), panels, true))
			row_unit.add_child(_multimesh("PanelStrips", MeshFactory.box(MeshFactory.wall_box(PANEL_STRIP.x, PANEL_STRIP.y, PANEL_STRIP.z, lift_normal)),
				materials.emissive(EDGE_COLOR, PANEL_STRIP_ENERGY), strips, false))
			var row := InteriorFloors.rect_along(lift_normal, u_row, PANEL.x / 2.0 + 0.1, v_mid, float(count) * PANEL_PITCH / 2.0)
			walls.append(_wall(row, PANEL_ROW_HEIGHT))
			blockers.append(InteriorFloors.rect(row["center"], row["half"] + Vector2(NAV_INSET, NAV_INSET)))

	# --- Kabeltrasse: vom Klimablock an der Bankseite entlang bis vor das Aufzugshaus (flach) ---
	if ac_built:
		var u_tray := s_bench * (a - 1.0)
		var v_turn := -b + AC_SIZE.z + 0.35
		var modules: Array[Transform3D] = []
		var turned := Basis(Vector3.UP, PI / 2.0)
		# Querstück am Klimablock entlang u
		var u_from := s_bench * (AC_SIZE.x / 2.0 - 0.2)
		var across := int(absf(u_tray - u_from) / TRAY_MODULE.z)
		for k in across:
			modules.append(Transform3D(turned, _at(tangent, lift_normal,
				u_from - u_tray + s_bench * (float(k) + 0.5) * TRAY_MODULE.z, 0.0, TRAY_MODULE.y / 2.0)))
		# Längsstück entlang v bis kurz vor die Hausfront
		var along := int((front - 0.6 - v_turn) / TRAY_MODULE.z)
		for k in along:
			modules.append(Transform3D(Basis.IDENTITY, _at(tangent, lift_normal,
				0.0, (float(k) + 0.5) * TRAY_MODULE.z, TRAY_MODULE.y / 2.0)))
		if not modules.is_empty():
			# Die Trasse ist EIN Objekt am Knick (Träger dort, Module lokal). Sie ist nur 0,1 m hoch – der
			# Trefferzylinder ist entsprechend flach, getroffen wird sie praktisch nur von oben. Sie steht
			# trotzdem im Katalog, weil sie zum Dachbild gehört und nach einem Einschlag nicht unversehrt
			# liegenbleiben soll.
			var tray := _unit(node, units, "CableTrayUnit", "roof_unit",
				_at(tangent, lift_normal, u_tray, v_turn, 0.0), TRAY_MODULE.y)
			tray.add_child(_multimesh("CableTray", MeshFactory.box(MeshFactory.wall_box(TRAY_MODULE.x, TRAY_MODULE.y, TRAY_MODULE.z, lift_normal)),
				materials.make(TRAY_COLOR, 0.7, 0.4), modules, true))

	# --- Schwebende Bänke an der anderen Seitenwand (flach genug: keine Kollision, keine Sperrfläche) ---
	if rng.randf() < BENCH_CHANCE:
		var bench_mat := materials.make(BENCH_COLOR, 0.9, 0.0)
		var strip_mat := materials.emissive(EDGE_COLOR, BENCH_STRIP_ENERGY)
		var u_bench := s_bench * (a - 0.05 - BENCH.x / 2.0)
		var v_first := -b + VENT_SIZE.z + 1.3 + BENCH.z / 2.0
		for v: float in [v_first, v_first + BENCH.z + 0.8]:
			if v + BENCH.z / 2.0 > front - 1.0:
				break  # der Streifen neben dem Haus bleibt frei
			node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(BENCH.x, BENCH.y, BENCH.z, lift_normal)), bench_mat,
				_at(tangent, lift_normal, u_bench, v, BENCH_SEAT_Y)))
			node.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(BENCH_STRIP.x, BENCH_STRIP.y, BENCH_STRIP.z, lift_normal)), strip_mat,
				_at(tangent, lift_normal, u_bench, v, BENCH_STRIP_Y), false))

	# --- Pflanzkübel an der Aufzugswand links und rechts vom Haus (im Brüstungsstreifen); der Bewuchs ist eine
	#     Hecke aus dem Laub-Shader (siehe FOLIAGE) ---
	if rng.randf() < PLANTER_CHANCE:
		var troughs: Array[Transform3D] = []
		var foliage: Array[Transform3D] = []
		var v_planter := face - PLANTER.z / 2.0
		for s: float in [-1.0, 1.0]:
			var u_in := lift_offset + s * ((InteriorFloors.LIFT_WIDTH + 0.3) / 2.0 + 0.4)
			var u_out := s * (a - 0.25)
			var span := (u_out - u_in) * s
			for k in int(span / PLANTER_PITCH):
				var u := u_in + s * (PLANTER.x / 2.0 + float(k) * PLANTER_PITCH)
				troughs.append(Transform3D(Basis.IDENTITY, _at(tangent, lift_normal, u, v_planter, PLANTER.y / 2.0)))
				foliage.append(Transform3D(Basis.IDENTITY, _at(tangent, lift_normal, u, v_planter - FOLIAGE_SHIFT,
					PLANTER.y + FOLIAGE.y / 2.0 - FOLIAGE_SINK)))
		if not troughs.is_empty():
			node.add_child(_multimesh("Planters", MeshFactory.box(MeshFactory.wall_box(PLANTER.x, PLANTER.y, PLANTER.z, lift_normal)),
				materials.make(PLANTER_COLOR, 0.9, 0.0), troughs, true))
			node.add_child(_multimesh("Foliage", MeshFactory.box(MeshFactory.wall_box(FOLIAGE.x, FOLIAGE.y, FOLIAGE.z, lift_normal)),
				materials.foliage(FOLIAGE_COLOR, 0.0, 0.0, FOLIAGE_GLOW, FOLIAGE_CLUMP, 0.0), foliage, true))


## Punkt in Wandkoordinaten der Aufzugswand (u entlang, v zur Wand, y über dem Deck) -> lokal zum Dach.
static func _at(tangent: Vector3, normal: Vector3, u: float, v: float, y: float) -> Vector3:
	return tangent * u + normal * v + Vector3(0.0, y, 0.0)


## MultiMeshInstance3D für wiederholte Teile (Kübel, Platten, Module): EIN Knoten und ein Draw Call statt
## eines Meshes je Stück. building_interiors._collect_geometry nimmt ihn als GeometryInstance3D mit – er
## blendet also mit der Etage.
static func _multimesh(node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], casts_shadow: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = xforms.size()
	for i in xforms.size():
		multimesh.set_instance_transform(i, xforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = mat
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# ==============================================================================
#  NAVIGATION
# ==============================================================================

## Begehbare Rechtecke des Decks, so geschnitten, dass kein Weg durch eine Wand des Aufzugshauses führt:
##   - die große Fläche VOR dem Haus, über die ganze Breite des Decks
##   - die beiden Streifen NEBEN dem Haus, von seiner Front bis an die Brüstung
## Beide teilen sich die Kante auf Höhe der Hausfront und sind darüber verbunden: Man geht um das Haus herum.
## Entscheidend ist der ABSTAND NAV_INSET rings um das Haus. Ohne ihn lag die Navigation bündig an seinen
## Wänden, und der geglättete Weg schnitt die Hausecke ab – gemessen: Der Agent lief in die Seitenwand und
## stand dort 8 Sekunden lang, während die Wegfindung ihn weiter durch die Wand schickte. Mit dem Abstand
## bleibt nur ein Weg vom Deck in die Kabine: durch die Tür. Kabine und Türstreifen kommen wie in jeder Etage
## aus InteriorFloors.lift_nav_rects und reichen durch diesen Abstandsring hindurch bis vor die Tür.
static func nav_rects(size: Vector3, lift_normal: Vector3, lift_offset: float) -> Array:
	var rects: Array = []
	var a := MeshFactory.side_half_length(size, lift_normal) - PARAPET_THICKNESS - EDGE_INSET
	var b := MeshFactory.facade_half_extent(size, lift_normal) - PARAPET_THICKNESS - EDGE_INSET
	var front := MeshFactory.facade_half_extent(size, lift_normal) - Config.WALL_THICKNESS - InteriorFloors.LIFT_DEPTH - NAV_INSET
	if a < 0.5 or b < 0.5 or front <= -b + 0.3:
		return rects
	rects.append(InteriorFloors.rect_along(lift_normal, 0.0, a, (front - b) / 2.0, (front + b) / 2.0))
	if b - front < 0.3:
		return rects  # das Haus reicht bis an die Brüstung, neben ihm ist kein Platz
	var shaft := InteriorFloors.LIFT_WIDTH / 2.0 + NAV_INSET
	var u0 := clampf(lift_offset - shaft, -a, a)
	var u1 := clampf(lift_offset + shaft, -a, a)
	for slot: Array in [[-a, u0], [u1, a]]:
		var from: float = slot[0]
		var to: float = slot[1]
		if to - from < 0.3:
			continue
		rects.append(InteriorFloors.rect_along(lift_normal, (from + to) / 2.0, (to - from) / 2.0, (b + front) / 2.0, (b - front) / 2.0))
	return rects


## Begehbare Fläche eines WAHRZEICHEN-Decks (ROOF SPEC): EIN Rechteck, von der Deckkante um Brüstung und
## Randabstand eingerückt, lokal zur Deckmitte. Aufbauten, Aufzugshaus und Radar stanzt building_interiors als
## Sperrflächen heraus (Rooftop.build_navigation) – die Wahrzeichen-Dächer sind zu verwinkelt für feste Streifen.
static func deck_nav_rects(half: Vector2) -> Array:
	var inset := PARAPET_THICKNESS + EDGE_INSET
	var h := half - Vector2(inset, inset)
	if h.x < 0.3 or h.y < 0.3:
		return []
	return [InteriorFloors.rect(Vector2.ZERO, h)]


## Sperrflächen des Decks: die Dachaufbauten des fertigen Gebäudes (Klimageräte, Antennenmast, Dachtafel),
## als Rechtecke um den Agentenradius aufgeblasen. Gelesen wird der Szenenbaum unter dem Gebäudekörper –
## so muss der Stadtbau nichts markieren und niemand wird zur Laufzeit verschoben.
## Die Dachplatte selbst endet genau auf dem Fußboden und zählt deshalb nicht; alles, was erst über
## Kopfhöhe beginnt (Warnlicht am Mast, Tafel auf Stelzen), ebenso wenig.
## Was build() selbst auf das Deck stellt, steht hier NICHT drin – das Dach hängt unter entry.interior, nicht
## unter dem Körper. build() meldet seine Massen darum selbst in "blockers" (Lüfterkästen, Klimablock, Solarreihe).
## Ebenso wenig die eigene Dachkante des Hauses (Meta KEEP_META: Attika und Leuchtschrift des Cyber Labs).
static func deck_blockers(body: Node3D, size: Vector3) -> Array:
	var result: Array = []
	var deck := size.y / 2.0 + DECK_HEIGHT
	_scan(body, Transform3D.IDENTITY, deck, result)
	return result


## Rekursiv durch den Körper: jedes MeshInstance3D nach seiner AABB, jedes MultiMeshInstance3D nach der AABB
## JEDER EINZELNEN Instanz (die Gesamt-AABB eines MultiMesh mit einer Reihe kleiner Teile wäre ein Riegel über
## das ganze Deck). Gezählt wird, was über STEP_OVER hinausragt und unter HEAD_ROOM anfängt.
static func _scan(node: Node, xform: Transform3D, deck: float, result: Array) -> void:
	for child in node.get_children():
		if not child is Node3D or not (child as Node3D).visible:
			continue
		if child.has_meta(KEEP_META):
			continue   # eigene Dachkante des Hauses (Attika, Leuchtschrift) – steht im Brüstungsstreifen, siehe KEEP_META
		var local := xform * (child as Node3D).transform
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			_register_box(local * mesh_instance.get_aabb(), deck, result)
		var multi := child as MultiMeshInstance3D
		if multi != null and multi.multimesh != null and multi.multimesh.mesh != null:
			var part: AABB = multi.multimesh.mesh.get_aabb()
			for i in multi.multimesh.instance_count:
				_register_box((local * multi.multimesh.get_instance_transform(i)) * part, deck, result)
		_scan(child, local, deck, result)


static func _register_box(box: AABB, deck: float, result: Array) -> void:
	if box.end.y > deck + STEP_OVER and box.position.y < deck + HEAD_ROOM:
		var middle := box.get_center()
		result.append(InteriorFloors.rect(Vector2(middle.x, middle.z),
			Vector2(box.size.x / 2.0 + NAV_INSET, box.size.z / 2.0 + NAV_INSET)))


## NavigationMesh des Decks: wie InteriorFloors.build_navigation (Vereinigung der Rechtecke, in Rasterzellen
## zerlegt, Nachbarzellen teilen ihre Eckpunkte und sind dadurch verbunden) – nur dass hier zusätzlich
## SPERRFLÄCHEN abgezogen werden. Deren Kanten kommen mit ins Raster, sonst risse eine Sperrfläche mitten in
## einer Zelle die ganze Zelle weg.
## protected sind Flächen, die KEINE Sperrfläche wegnehmen darf: Kabine und Türstreifen des Aufzugs. Ohne
## diese Ausnahme konnte ein Antennenmast vor der Tür das ganze Deck vom Ausstieg abschneiden – gemessen an
## einem 7-m-Haus: nur 10 von 38 Zellen waren noch erreichbar.
static func build_navigation(rects: Array, blockers: Array, protected: Array) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = NAV_GRID
	mesh.cell_height = NAV_GRID
	var boxes: Array = []
	var blocked: Array = []
	var safe: Array = []
	var xs: Array[float] = []
	var zs: Array[float] = []
	for r: Dictionary in rects:
		var box := _snap(r)
		if box.is_empty():
			continue
		boxes.append(box)
		xs.append(box[0])
		xs.append(box[1])
		zs.append(box[2])
		zs.append(box[3])
	for r: Dictionary in blockers:
		var box := _snap(r)
		if box.is_empty() or not _overlaps_any(boxes, box):
			continue  # Sperrflächen ganz außerhalb des Decks (Landefeuer vor der Fassade) legen sonst nur Rasterlinien
		blocked.append(box)
		xs.append(box[0])
		xs.append(box[1])
		zs.append(box[2])
		zs.append(box[3])
	for r: Dictionary in protected:
		var box := _snap(r)
		if not box.is_empty():
			safe.append(box)
	xs = _unique_sorted(xs)
	zs = _unique_sorted(zs)
	var vertices := PackedVector3Array()
	var index := {}
	var polygons: Array[PackedInt32Array] = []
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var cx := (xs[i] + xs[i + 1]) / 2.0
			var cz := (zs[j] + zs[j + 1]) / 2.0
			if not _covered(boxes, cx, cz):
				continue
			if _covered(blocked, cx, cz) and not _covered(safe, cx, cz):
				continue
			var polygon := PackedInt32Array()
			for corner: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				if not index.has(corner):
					index[corner] = vertices.size()
					vertices.append(Vector3(xs[corner.x], NAV_Y, zs[corner.y]))
				polygon.append(int(index[corner]))
			polygons.append(polygon)
	mesh.vertices = vertices
	for polygon in polygons:
		mesh.add_polygon(polygon)
	return mesh


## Rechteck auf das Raster gelegt: [x0, x1, z0, z1]; leer, wenn es zu schmal ist.
static func _snap(r: Dictionary) -> Array:
	var c: Vector2 = r["center"]
	var h: Vector2 = r["half"]
	var x0 := snappedf(c.x - h.x, NAV_GRID)
	var x1 := snappedf(c.x + h.x, NAV_GRID)
	var z0 := snappedf(c.y - h.y, NAV_GRID)
	var z1 := snappedf(c.y + h.y, NAV_GRID)
	if x1 - x0 < NAV_MIN_CELL or z1 - z0 < NAV_MIN_CELL:
		return []
	return [x0, x1, z0, z1]


static func _unique_sorted(values: Array[float]) -> Array[float]:
	values.sort()
	var result: Array[float] = []
	for v in values:
		if result.is_empty() or v - result[result.size() - 1] > 0.001:
			result.append(v)
	return result


static func _covered(boxes: Array, x: float, z: float) -> bool:
	for b: Array in boxes:
		if x > b[0] and x < b[1] and z > b[2] and z < b[3]:
			return true
	return false


## Schneidet das Rechteck [x0, x1, z0, z1] eines der anderen? Gemessen an einem 9-m-Deck: Sechs Sperrflächen
## der Fassadenwerbung (Masten, Projektorkegel) außerhalb des Grundrisses machten aus 72 Polygonen 120 -
## bei gleicher Fläche. Ohne Schnitt mit dem Deck braucht eine Sperrfläche keine Rasterlinie.
static func _overlaps_any(boxes: Array, box: Array) -> bool:
	for b: Array in boxes:
		if box[0] < b[1] and box[1] > b[0] and box[2] < b[3] and box[3] > b[2]:
			return true
	return false
