extends Node3D
## surgery_tube.gd – Die OP-RÖHRE im CYBER LAB: Gehäuse unter der Decke, Milchglasröhre, schwebender Agent, Roboterarm.
##
## Nutzer 2026-10-12, der Reihe nach: „Beim Upgrade fährt eine Röhre von der Decke herunter und umschließt den Agenten. Dann
## wird in der Röhre gearbeitet. Coole Effekte.“ – „Man sieht einen Roboterarm, der in der Röhre an meinem Agenten operiert.
## Man sieht nur Schatten.“ – „In der Röhre kniet der Agent nicht mehr, er schwebt in der Röhre, alle Gliedmaßen ausgestreckt.“
## Nutzer 2026-10-13: „Mach die Röhre BREITER – sonst ragen die Arme raus.“ – „In der Röhre sieht man auch VIELE KABEL, die
## zum Agenten gehen.“ – „Das Blau sieht noch etwas BILLIG aus.“ – „Der Agent ist während der OP NACKT – verbessere die
## Silhouetten.“ – „Die Röhre soll sich NICHT MEHR zur Mitte bewegen.“
##
## ABLAUF (Zeiten bei voller Länge). agent.surgery_info() wird JEDES BILD gelesen; kürzere Operationen (etwa eine verkürzte
## Testuhr) stauchen den ganzen Plan mit (_c = Gesamtzeit / BASE_LEN, höchstens 1):
##   0,0 s  das Gehäuse klappt unter der Decke auf (2,88 m über dem Boden), die LEDs blinken          – Ton CYRO_INIT
##   0,8 s  die Röhre fährt herunter (leichte Möbel darunter kippen still um, siehe KEINE FAHRT) …    – Ton CYRO_IN
##   2,5 s  … und dichtet ab: die Dichtung leuchtet, Nebelstoß am Fuß, das Glas beschlägt kurz. Ab jetzt ist er NACKT
##          (siehe NACKT)
##   2,7 s  Flüssigkeit steigt, das Gegenlicht hinter ihm geht an; ab 3,2 s hebt der Agent ab (0,36 m), streckt Arme und
##          Beine aus, wippt und dreht sich langsam. Die KABEL fahren von oben herab und stecken sich an (siehe KABEL)
##   5,0 s  der Roboterarm klappt aus und ARBEITET in Schüben an dem Teil, das eingebaut wird (Kopf, Brust, linker/rechter
##          Arm, Beine): warme Schweißblitze, Funken, Laserlinien – durch das Milchglas als Lichtflecken und wandernde Schatten
##   4,3 s vor Ende: die Kabel lösen sich und ziehen sich nach oben zurück
##   3,6 s vor Ende: der Arm klappt ein, Dampf, die Flüssigkeit läuft ab, der Agent sinkt zurück in die Hocke
##   1,8 s vor Ende: die Röhre fährt hoch (er ist wieder angezogen), Nebel entweicht                  – Ton CYRO_OUT
##   Ende: das Gehäuse löst sich auf; der Agent steht auf, wenn die Betäubung ausläuft (walker.gd, wie bisher) – an
##          derselben Stelle, an der er sich hingelegt hat.
##   TOD: das Glas zerspringt (Risse, Splitterfunken, Glasbruch), alles ist nach DIE_TIME weg.
##
## NUR SCHATTEN: siehe shaders/surgery_tube_glass.gdshader – das Glas deckt ganz und malt alles Undurchsichtige IN der Röhre
## (Agent, Roboterarm, Kabel) aus dem Tiefenpuffer als dunklen Riss. Arm und Kabel sind deshalb echte, undurchsichtige
## Geometrie (schlichte Quader und Kugeln bzw. Röhrchen), aber nur sichtbar, solange die Röhre ganz unten und dicht ist – von
## außen sieht man sie nie direkt. Werkzeugblitz, Laser und Funken rechnet das Glas selbst als Lichtflecken (Uniforms je Bild
## von hier), ebenso das Gegenlicht hinter dem Körper (halo_y, backlight).
##
## DIE SCHWEBE-POSE, OHNE walker.gd anzufassen: walker stellt die Betäubungs-Hocke in _physics_process (_animate_stunned →
## _animate_walk → _animate_body/_pose_squat, höchstens einmal je Bild) und zieht dabei vom Stand des letzten Bildes weiter
## (lerp). Darum gehört die Pose nur dem BILD, nie dem Spiel:
##   _process (process_priority 1000, nach allen anderen): Stellung der Rig-Knoten merken, Schwebe-Pose daraufsetzen (Anteil w).
##   _physics_process (process_physics_priority -1000, VOR der Figur): genau die gemerkten Werte zurück.
## walker sieht so immer nur seine eigene Hocke, und am Ende (w = 0) ist nichts zurückzurechnen. Läuft in einem Bild kein
## Physik-Takt, stellt _process selbst erst zurück. Das Anheben und Drehen trifft nur die direkten Körperteile (Hüften,
## Oberkörper, Schöße), nie den CharacterBody (Blickrichtung und Sehkegel bleiben). Nach dem TOD wird nichts zurückgestellt:
## gore.ragdoll übernimmt die Teile (top_level) – stirbt er schwebend, fällt er aus der Pose.
## Der weiche Mantel (soft_coat.gd) liest die Teile im Physik-Takt und sähe die Hocke statt der Pose. Er wird deshalb, solange
## die Röhre dicht ist, AUSGEBLENDET (sein Knoten unsichtbar: soft_coat._wanted gibt den Stoff frei und zeigt die starren
## Teile; beim Einblenden baut er neu auf). Die starren Teile verschwinden dann mit der übrigen Kleidung (siehe NACKT).
## Beides geschieht hinter dem Glas.
##
## NACKT (Nutzer 2026-10-13: „Der Agent ist während der OP NACKT – verbessere die Silhouetten“): Solange die Röhre dicht ist,
## zeigt der Schattenriss einen schlanken nackten Körper – ohne Mantel (Schöße, Oberteil, Kragen), Schulterkappen, Gürtel,
## Helm/Hut/Kapuze, Weste, Stiefelschäfte, Waffe, Koffer und sonstige Ausrüstung. Was Körper ist, steht schon im Rig: Rumpf,
## Glieder, Hände, Kopf, Schuhe (als Füße), Haarkappe, und alle Gelenkkugeln/Hals/Handgelenk im Material eines Glieds
## (_is_body, über die Schlüssel der geteilten Netze in figure_meshes._cache) – Ersatzkörper sind nicht nötig, unter dem Mantel
## ist die ganze Figur gebaut (humanoid_builder). Die Ärmel der Agenten SIND die Arme (1 cm dicker), das bleibt.
## Wie die Pose gehört auch das Ausziehen nur dem BILD: _process (nach allen anderen) blendet die Teile aus, die gerade
## sichtbar sind, _physics_process (vor allen anderen) und der Anfang des nächsten _process blenden genau diese wieder ein.
## So sieht kein anderes Skript je einen ausgezogenen Agenten – weder soft_coat (blendet beim Freigeben die starren Teile
## wieder ein), noch walker/gore beim Tod (blenden Schöße auf Drehpunkt-Ebene aus), noch die Waffenanzeige des Agenten.
## Die Liste der Teile wird alle DRESS_REFRESH s neu gesammelt (neue Waffe, Klon-Körper).
##
## KABEL (Nutzer 2026-10-13: „In der Röhre sieht man auch VIELE KABEL, die zum Agenten gehen“): CABLES dunkle Röhrchen (1,6 bis
## 2,8 cm, drei davon als Bündel im Nacken) hängen von einem Ring unter dem Gehäuse an den schwebenden Körper: Nacken/oberer
## Rücken, Hinterkopf, Schultern, Ellbogen, Handgelenke, Hüften, Knie – mit leichtem Durchhang, sanft schwankend, jedes mit
## einem Stecker am Ende. Der Ring dreht sich mit dem Körper (dieselbe Drehung wie die Pose), die Ansatzpunkte kommen JEDES
## BILD aus der schon gestellten Pose. Beim Abheben fahren sie nacheinander herab und stecken sich an, L_CABLE_B vor Ende
## (vor dem Absinken) lösen sie sich und ziehen sich nach oben zurück.
## BILLIG: Ein einziges Netz für alle Kabel (je Kabel Ringe mit Parameter t entlang der Länge, gebaut einmal für alle Röhren);
## der Vertex-Shader (shaders/surgery_tube_cable.gdshader) legt jede Kabelachse als quadratische Bézierkurve Aufhängung ->
## Durchhang -> Ansatzpunkt. Je Bild gehen nur drei Felder mit je CABLES Punkten an den Shader – keine Knoten, keine
## Netzerzeugung in GDScript. Undurchsichtig und dunkel: Sie stehen im Tiefenpuffer und werden vom Glas als Schattenlinien
## gemalt wie der Roboterarm.
##
## ARME WAAGERECHT ZUR SEITE (Nutzer 2026-10-13: „Mach die Röhre breiter – sonst ragen die Arme raus“): jetzt die echte
## Haltung des vitruvianischen Menschen – Arme ARM_SPREAD (85°) vom Körper, Beine je LEG_SPREAD gespreizt, Kopf fast gerade.
## Bis dahin hatte die Röhre 0,64 m Radius, und die Arme mussten schräg nach oben (~140°), mit eingeklapptem Ellbogen beim
## Schwenken. Die Spannweite ist AM RIG nachgemessen (humanoid_builder: Schultergelenk 0,182 m neben der Mitte, Oberarm 0,28 +
## Unterarm 0,27 + Hand bis zur Fingerspitze 0,114 – figure_meshes.hand): 0,84 m je Seite bei 1,8 m Körper. RADIUS 1,02 lässt
## den Fingerspitzen 18 cm bis zum Glas (gewünscht ≥ 8 cm = ARM_REACH); größere Körper (Klon eines Hünen) senken die Arme
## gerade so weit, dass es bei ARM_REACH bleibt (_arm_angle). Weiter als in der Endstellung kommt keine Hand beim Schwenken
## aus der Hocke hinaus – der eingeklappte Ellbogen der schmalen Röhre ist nicht mehr nötig. Alles andere wächst mit dem
## Radius mit: Gehäuse (HOUSING_R, Deckelmuster über deck_scale), Dichtungsfunken, Roboterarm (Schiene, Glieder), Nebel,
## Lichtreichweite, Glas-Shader (Schattenweichheit relativ zum Radius).
## Die Höhen sind auf die Spielkamera (40° Neigung) gerechnet: Durch die Glasfront sieht man in der Röhrenmitte bis ~2,3 m
## hoch, darüber verdeckt das Gehäuse – darum hebt er nur LIFT an, und Kopf und Hände (jetzt auf Schulterhöhe) bleiben darunter.
##
## KEINE FAHRT (Nutzer 2026-10-13, nachdem die Röhre den Agenten eine Weile langsam in die Raummitte gefahren hatte: „Die
## Röhre soll sich NICHT MEHR zur Mitte bewegen“): Die Röhre bleibt, wo er betäubt wurde, und er steht dort wieder auf. Die
## Platzsuche (Räume, Möbel, Navigation, Weg) und die Fahrt sind deshalb ganz entfallen. Geblieben ist:
##   - station_of(agent) / station(): der Platz der Röhre = die Stelle des Agenten. surgery_crew.gd stellt seinen Ring darum.
##   - die Sperrfläche (keep_clear bei building_interiors): free_spots/floor_points legen keine Stehpunkte von Bewohnern und
##     Kundschaft unter das Glas.
##   - leichte Möbel unter dem Glas kippen still um, sobald die herabfahrende Röhre sie erreicht (props.bump_at, wie ein
##     rennender Agent; _sweep, einmal). Schwere Möbel bleiben stehen – das Glas fährt durch sie hindurch, wie schon vorher an
##     einem Platz ohne Fahrt.
## ZUR KAMERA DREHEN: get_viewport().get_camera_3d() findet hier NICHTS – die Kamera hängt im SubViewport (pixel_viewport.gd),
## der Agent unter main, und dessen Viewport hat keine Camera3D (dieselbe Falle wie früher in fx._eye). Die Stelle der Kamera
## kommt deshalb aus Fx.eye_position (fire_director meldet sie je Takt). Ohne das blieb die Figur in ihrer alten Blickrichtung
## stehen, schräg zur Kamera – der Stern las sich im Schattenriss wie „ein Arm hoch, Beine zusammen“.
##
## KOSTEN: Eine Röhre je Agent unter dem Messer, ein kleines Licht ohne Schatten, ~20 Knoten, ein Dutzend Shader-Parameter je
## Bild, drei Felder für die Kabel (ein Netz, ein Draw-Call), ~20 Sichtbarkeitswechsel je Bild fürs Ausziehen (Liste alle
## DRESS_REFRESH s neu). Ohne Operation gibt es nichts: agent.begin_surgery legt sie an (attach), sie räumt sich selbst ab.
## _sweep fragt EINMAL 17 bump_at.
## Der Knoten heißt "Weapon_SurgeryTube": clone_fx, conversion_fx und dissolve_fx lassen "Weapon_…"-Teilbäume aus, und alle
## Teile werfen keinen Schatten (vision_modes markiert nur schattenwerfende Netze).

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
## Walker.interiors (Räume, Etagen, Sperrflächen) und Walker.furniture (props.gd: leichte Möbel umwerfen) – beide von main.gd
## gesetzt, beide dürfen null sein (Vorschau, Testszene: dann gibt es keine Sperrfläche und kein Möbelkippen)
const Walker = preload("res://scripts/characters/walker.gd")
## Schlüssel der geteilten Körpernetze (figure_meshes._cache): Was am Rig Körper ist und was Kleidung (siehe Kopf, NACKT)
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const GLASS_SHADER := preload("res://shaders/surgery_tube_glass.gdshader")
const HOUSING_SHADER := preload("res://shaders/surgery_tube_housing.gdshader")
const CABLE_SHADER := preload("res://shaders/surgery_tube_cable.gdshader")
const SCRIPT_PATH := "res://scripts/effects/surgery_tube.gd"

const NODE_NAME := "Weapon_SurgeryTube"
## Röhre (Nutzer 2026-10-13: „breiter“): Radius aus der gemessenen Spannweite (siehe Kopf, ARME WAAGERECHT ZUR SEITE),
## Oberkante knapp unter der Decke (Etage 3 m). Das OP-Team (surgery_crew.gd) muss seinen Ring danach richten.
const RADIUS := 1.02
const TOP := 2.88
const HOUSING_H := 0.13
const HOUSING_R := RADIUS + 0.1
## Deckelmuster des Gehäuses (Rillen, Bogen, LED-Kranz) wurde am ersten Gehäuse (Radius 0,74 m) abgestimmt – es wächst mit
const HOUSING_R_REF := 0.74
## Schweben
const LIFT := 0.36
const BOB := 0.035
const LEG_SPREAD := 0.42          # je Bein (rad), zusammen gut 48° – das X des vitruvianischen Menschen
const ARM_SPREAD := 1.48          # Arme 85° vom Körper (0 = hängend, π/2 = waagerecht): seitlich, knapp unter der Waagerechten
const ARM_REACH := RADIUS - 0.08  # Fingerspitzen höchstens so weit von der Achse (Nutzer: ≥ 8 cm Luft zum Glas)
const SHOULDER_X := 0.182         # humanoid_builder: Schultergelenk (Mann) – je 1,8 m Körper
const ARM_LEN := 0.664            # Oberarm 0,28 + Unterarm 0,27 + Hand bis zur Fingerspitze 0,114 – je 1,8 m Körper
const ELBOW_STRAIGHT := 0.16      # Ellbogen kaum gebeugt
const HEAD_TILT := 0.1            # Kopf fast gerade (vorher 0,24 im Nacken – zu den hochgereckten Armen)
const YAW_RATE := 0.45            # rad/s: die Drehung zur Kamera ist ein langsames Treiben, kein Ruck
const YAW_SWAY := 0.22
## Roboterarm: Schlitten auf einer Schiene unter dem Gehäuse, Teleskopmast, Ober- und Unterarm, Werkzeugkopf – Schiene und
## Glieder mit der breiteren Röhre gewachsen (vorher 0,5 / 0,36 / 0,34), sonst erreichte er die Körpermitte nicht
const RAIL_R := 0.8
const L_UPPER := 0.5
const L_FORE := 0.46
const TOOL_LEN := 0.16
const MAST_ABOVE := 0.6           # Mastfuß so weit über dem Handgelenk
const ELBOW_MAX_R := RADIUS - 0.1 # Ellbogen nie näher ans Glas
const SPARKS := 8
## Platz (siehe Kopf, KEINE FAHRT)
const SWEEP_Y := 1.1              # leichte Möbel kippen, sobald die Unterkante der herabfahrenden Röhre so tief ist
const CLEAR_MARGIN := 0.4         # Sperrfläche für Stehpunkte: Röhre plus so viel
## Ausziehen (siehe Kopf, NACKT)
const DRESS_REFRESH := 0.5        # s: Liste der Kleidungsteile neu sammeln (neue Waffe, Klon-Körper)
## Schlüssel der geteilten Netze (figure_meshes._cache), die zum nackten Körper gehören – alles andere am Rig ist Kleidung
## oder Ausrüstung (Mantel coat_/tail_/robe_, pauldron, band, vest_, helmet, visor, hood, cowl, field_cap, Haarsträhnen …)
const BODY_KEYS := ["limb_", "torso_", "hand", "head", "face_marks", "shoe_", "hair_cap", "hair_bob", "hair_mane_cap"]
## … und davon die, deren Material auch Gelenkkugeln, Hals und Handgelenk tragen (Haut, Ärmel, Hose): Kugeln und Zylinder
## des Baukastens (humanoid_builder._ball/_limb) in einem dieser Materialien gehören zum Körper
const BODY_MAT_KEYS := ["limb_", "torso_", "hand", "head"]
## Kabel (siehe Kopf, KABEL). Je Kabel: [Ansatz, Seite (Index im Rig), Punkt, Aufhängung am Ring (x seitlich, z nach hinten;
## Körperraum, 1,8-m-Figur), Radius, Verzögerung (s, mal _c), Phase des Schwankens].
##   "upper"/"head": Punkt in Figurenmaßen (humanoid_builder, Füße bei 0, Blick nach -Z) am Oberkörper bzw. Kopf
##   "elbow": Ellbogen-Drehpunkt, Punkt.y entlang des Unterarms, Punkt.x über die Oberfläche nach OBEN (Arme waagerecht)
##   "knee": Knie-Drehpunkt, Punkt.x nach AUSSEN (seitlich)
## Die drei ersten sind ein Bündel im Nacken (dicht nebeneinander, fast gleiche Phase).
const CABLE_SPECS := [
	["upper", -1, Vector3(-0.026, 1.43, 0.1), Vector2(-0.05, 0.3), 0.0085, 0.0, 0.0],
	["upper", -1, Vector3(0.0, 1.47, 0.088), Vector2(0.0, 0.33), 0.0095, 0.08, 0.12],
	["upper", -1, Vector3(0.026, 1.43, 0.1), Vector2(0.05, 0.3), 0.0085, 0.16, 0.24],
	["head", -1, Vector3(0.0, 1.72, 0.095), Vector2(0.0, 0.17), 0.011, 0.3, 1.1],
	["upper", 0, Vector3(-0.165, 0.99, 0.05), Vector2(-0.42, 0.14), 0.014, 0.35, 5.3],
	["upper", 1, Vector3(0.165, 0.99, 0.05), Vector2(0.42, 0.14), 0.014, 0.4, 5.9],
	["upper", 0, Vector3(-0.15, 1.475, 0.02), Vector2(-0.3, 0.1), 0.01, 0.45, 2.0],
	["upper", 1, Vector3(0.15, 1.475, 0.02), Vector2(0.3, 0.1), 0.01, 0.5, 2.6],
	["elbow", 0, Vector3(0.045, 0.0, 0.0), Vector2(-0.47, 0.06), 0.009, 0.6, 3.1],
	["elbow", 1, Vector3(0.045, 0.0, 0.0), Vector2(0.47, 0.06), 0.009, 0.65, 3.7],
	["elbow", 0, Vector3(0.036, -0.24, 0.0), Vector2(-0.72, 0.0), 0.008, 0.75, 4.2],
	["elbow", 1, Vector3(0.036, -0.24, 0.0), Vector2(0.72, 0.0), 0.008, 0.8, 4.9],
	["knee", 0, Vector3(0.06, 0.0, 0.0), Vector2(-0.56, 0.18), 0.009, 0.9, 0.7],
	["knee", 1, Vector3(0.06, 0.0, 0.0), Vector2(0.56, 0.18), 0.009, 0.95, 1.6],
]
const CABLES := 14                # = CABLE_SPECS.size() = Feldgröße im Kabel-Shader
const CABLE_SIDES := 5            # Ecken je Querschnitt
## Ringe entlang des Kabels (t = 0 Aufhängung, 1 Stecker): dichter am Ende, dort sitzt der Stecker (Shader: t >= 0,97)
const CABLE_TS := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.88, 0.94, 0.965, 0.975, 1.0]
const CABLE_TOP := TOP - 0.07     # Höhe des Kabelrings (unter dem Gehäuse, von außen verdeckt)
const CABLE_RUN := 0.9            # s (mal _c): so lange fährt ein Kabel herab
const CABLE_SAG := 0.05           # Durchhang je Meter Länge (Kontrollpunkt; die Kurve hängt halb so tief)
const CABLE_BOW := 0.045          # Ausbauchen nach außen je Meter Länge (weg von der Achse, nicht durch den Körper)
const CABLE_PULL := 0.07          # so weit außerhalb des Ansatzpunkts schwebt der Stecker beim Ein- und Ausstecken
const CABLE_COLOR := Color(0.025, 0.03, 0.035)
## Farben (Nutzer 2026-10-13: „Das Blau sieht noch etwas BILLIG aus“): Akzent ein kühleres, weniger grünes Türkis statt
## Neon-Cyan (0,3/1,0/0,7) – das Glas selbst ist jetzt graphit-türkis (Shader); dagegen WARME Schweißblitze als Kontrast
const TINT := Color(0.36, 0.9, 0.82)
const LIGHT_COLOR := Color(0.5, 0.9, 0.86)
const WELD_LIGHT := Color(1.0, 0.6, 0.32)        # Bodenlicht beim Schweißblitz
const TOOL_PILOT := Color(0.36, 0.9, 0.82)       # Werkzeugspitze in Ruhe (Kontrolllicht)
const TOOL_WELD := Color(1.0, 0.56, 0.24)        # … beim Blitz: warmes Weiß-Orange
## Nebel beim Abdichten/Öffnen: graues Türkis in Mitteltönen – mit 0,62/0,74/0,76 stand er im hell beleuchteten Labor als
## großer blassweißer Fleck um den Agenten (Sichtprüfung 2026-10-13)
const MIST_COLOR := Color(0.42, 0.53, 0.55)
const SPARK_COLOR := Color(0.12, 0.35, 0.3)       # Fx.sparks multipliziert mit 8
const SHARD_COLOR := Color(0.22, 0.3, 0.3)
const SOUND_DB := -4.0
const BASE_LEN := 16.0
const DIE_TIME := 0.75

## Zeitplan ab Beginn (s, mal _c)
const E_HOUSING := 0.6
const E_BLINK := 0.9
const E_DOWN_A := 0.8
const E_DOWN_B := 2.5
const E_FILL_A := 2.7
const E_FILL_B := 4.2
const E_RISE_A := 3.2
const E_RISE_B := 5.0
const E_ARM_A := 5.0
const E_ARM_B := 5.9
const E_CABLE := 3.5              # Kabel fahren ab hier herab (je + Verzögerung, CABLE_RUN lang)
## … und vor dem Ende (Restzeit in s, mal _c): jeweils A = fertig, B = beginnt
const L_CABLE_A := 3.5            # Kabel ganz oben (je + 0,4 × Verzögerung) – vor dem Absinken (L_SINK_B)
const L_CABLE_B := 4.3            # Kabel lösen sich
const L_FOLD_A := 3.0
const L_FOLD_B := 3.6
const L_SINK_A := 1.9
const L_SINK_B := 3.4
const L_DRAIN_A := 1.9
const L_DRAIN_B := 3.2
const L_STEAM_IN_A := 3.6
const L_STEAM_IN_B := 2.6
const L_STEAM_OUT_A := 0.4
const L_STEAM_OUT_B := 1.4
const L_UP_A := 0.3
const L_UP_B := 1.8
const L_GONE := -0.5              # nach dem Ende (eigene Uhr): Gehäuse ganz weg

var _agent: Node3D
var _part := ""
var _total := 1.0
var _elapsed := 0.0
var _left := 0.0
var _c := 1.0
var _ended := false
var _dying := false
var _die_t := 0.0
var _housing_at_death := 1.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _sfx: Object = null

var _housing: MeshInstance3D
var _housing_mat: ShaderMaterial
var _glass: MeshInstance3D
var _glass_mat: ShaderMaterial
var _light: OmniLight3D
var _arm: Node3D
var _carriage: MeshInstance3D
var _sleeve: MeshInstance3D
var _mast: MeshInstance3D
var _j_shoulder: MeshInstance3D
var _upper_seg: MeshInstance3D
var _j_elbow: MeshInstance3D
var _fore_seg: MeshInstance3D
var _j_wrist: MeshInstance3D
var _tool: MeshInstance3D
var _needle: MeshInstance3D
var _prong_a: MeshInstance3D
var _prong_b: MeshInstance3D

## Pose: [Knoten, gemerkte Transformation, Eltern] je überschriebenem Rig-Knoten
var _saved: Array = []
var _applied := false
var _soft_hidden: Array[Node3D] = []
var _soft_off := false
var _yaw := 0.0
var _yaw_goal := 0.0

## Arm
var _phi := 0.0
var _phi_set := false
var _tip := Vector3.ZERO          # Werkzeugspitze (Röhrenraum), geglättet
var _tip_set := false
var _target := Vector3.ZERO       # Stelle am Körper (Röhrenraum)
var _approach := Vector3.RIGHT    # waagerecht vom Körper zum Werkzeug
var _spot_r := 0.1                # Halbdicke des Körperteils an der Stelle
var _arm_shown := false
var _job := 2                     # 0 = anfahren, 1 = arbeiten, 2 = Pause
var _job_t := 0.0
var _job_len := 0.0
var _spot := 0
var _mode := 0                    # 0 = Schweißen (Blitze + Funken), 1 = Laser
var _spot_off := Vector3.ZERO
var _pulse := 0.0
var _pulse_wait := 0.0
var _laser := 0.0
var _sp_pos := PackedVector3Array()
var _sp_vel := PackedVector3Array()
var _sp_life := PackedFloat32Array()
var _sp_next := 0
var _chase := 0.0

var _snd_in := false
var _snd_out := false
var _mist_seal := false
var _mist_open := false

## Platz (siehe Kopf, KEINE FAHRT)
var _swept := false               # leichte Möbel unter dem Glas schon umgeworfen
var _room_entry: Variant = null   # building_interiors.Entry seines Hauses (für die Sperrfläche), null = unbekannt
var _room_level := -1
var _clear_on := false

## Ausziehen (siehe Kopf, NACKT): Kleidungsteile (Liste, alle DRESS_REFRESH s neu) und die in DIESEM Bild ausgeblendeten.
## Untypisiert: Ein Teil kann zwischendurch freigegeben werden (neue Waffe) – is_instance_valid prüft vor jedem Zugriff.
var _dress: Array = []
var _dress_rig: Variant = null    # zu welchem Rig die Liste gehört (Klon-Körper: anderes Rig)
var _dress_t := 0.0
var _stripped: Array = []
## Netz -> Schlüssel in figure_meshes._cache (umgedreht; neu, sobald der Zwischenspeicher gewachsen ist)
static var _mesh_keys := {}
static var _mesh_keys_n := -1

## Kabel (siehe Kopf, KABEL): ein Netz für alle Röhren, je Röhre ein Material mit den Kurven
static var _cable_mesh: ArrayMesh = null
var _cables: MeshInstance3D
var _cable_mat: ShaderMaterial
var _cab_a := PackedVector4Array()   # Aufhängung (Röhrenraum), w = Radius (0 = eingezogen)
var _cab_c := PackedVector4Array()   # Kontrollpunkt (Durchhang, Schwanken)
var _cab_b := PackedVector4Array()   # Ende am Körper, w = Stecker
var _cables_on := false

## STROM (Nutzer 2026-10-13: „kein Strom … keine OP mehr möglich“): Hat das Labor keinen Strom, steht die OP (agent._surgery_tick,
## "paused" in surgery_info). Dann gehen Licht, Leuchtkanten, Gegenlicht und Werkzeugglühen bis auf POWER_DIM herunter (in
## POWER_FADE s), der Arm hält still; der Zeitplan steht von selbst mit der Uhr. Beim Umschalten flackert es FLICKER_TIME s lang –
## beim Ausfall wie beim Wiederkehren.
const POWER_DIM := 0.12
const POWER_FADE := 0.35
const FLICKER_TIME := 0.6
var _paused := false
var _power := 1.0
var _flick := 0.0
var _dim := 1.0                   # Helligkeitsfaktor dieses Bildes (Strom und Flackern) für Gehäuse, Glas und Licht


## Röhre an einen Agenten hängen (agent.begin_surgery). Eine alte, die noch ausblendet, geht vorher weg – sonst bekäme die neue
## einen erfundenen Namen ohne "Weapon_" davor.
static func attach(agent: Node3D) -> Node3D:
	if agent == null or not is_instance_valid(agent):
		return null
	var old := agent.get_node_or_null(NODE_NAME)
	if old != null:
		if old.has_method("dispose"):
			old.call("dispose")
		else:
			agent.remove_child(old)
			old.queue_free()
	var script := load(SCRIPT_PATH) as GDScript
	if script == null:
		return null
	var tube: Node3D = script.new()
	tube.call("_setup", agent)
	return tube


## Wo die Röhre dieses Agenten steht (Welt, Fußpunkt) – für das OP-Team (surgery_crew.gd), das seinen Ring darum stellt. Seit
## die Röhre nicht mehr fährt (siehe Kopf, KEINE FAHRT), ist das die Stelle des Agenten; die Schnittstelle bleibt, damit sich
## daran nichts ändern muss. Ohne Röhre die Stelle des Agenten; INF ohne Agent.
static func station_of(agent: Node3D) -> Vector3:
	if agent == null or not is_instance_valid(agent):
		return Vector3.INF
	var tube := agent.get_node_or_null(NODE_NAME)
	if tube != null and tube.has_method("station"):
		var at: Variant = tube.call("station")
		if at is Vector3 and (at as Vector3).is_finite():
			return at
	return agent.global_position


## Platz der Röhre = die Stelle des Agenten (sie fährt nicht mehr, siehe Kopf, KEINE FAHRT).
func station() -> Vector3:
	if _agent != null and is_instance_valid(_agent):
		return _agent.global_position
	return global_position


func _init() -> void:
	name = NODE_NAME
	process_priority = 1000            # nach allem anderen: die Pose gilt nur bis zum Zeichnen
	process_physics_priority = -1000   # vor der Figur: walker bekommt seine eigene Hocke zurück


func _setup(agent: Node3D) -> void:
	_agent = agent
	_rng.randomize()
	_sp_pos.resize(SPARKS)
	_sp_vel.resize(SPARKS)
	_sp_life.resize(SPARKS)
	var info := _info()
	_total = maxf(float(info.get("total", 1.0)), 0.01)
	_left = float(info.get("left", _total))
	_elapsed = _total - _left
	_part = String(info.get("part", ""))
	_c = clampf(_total / BASE_LEN, 0.05, 1.0)
	_build()
	agent.add_child(self)
	_find_room()
	_keep_clear(agent.global_position)
	_sfx = _find_sfx()
	if _sfx != null and _sfx.has_method("prefetch"):
		_sfx.call("prefetch", [_sound_path(HoloSounds.CYRO_IN), _sound_path(HoloSounds.CYRO_OUT), Config.SFX_GLASS_BREAK_PATH])
	_play_file(_sound_path(HoloSounds.CYRO_INIT), SOUND_DB)
	_update(0.0)


## Sofort weg (attach: eine neue Operation beginnt, die alte Röhre blendet noch aus): Pose zurück, Mantel wieder an, SOFORT
## aus dem Baum – die neue Röhre braucht den Namen.
func dispose() -> void:
	_restore_pose()
	_restore_dress()
	_show_soft(true)
	_release_clear()
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	queue_free()


## Regulär fertig (Gehäuse weg bzw. Glas zersprungen): aufräumen und am Bildende freigeben.
func _finish() -> void:
	_restore_pose()
	_restore_dress()
	_show_soft(true)
	_release_clear()
	set_process(false)
	set_physics_process(false)
	queue_free()


func _exit_tree() -> void:
	_restore_pose()
	_restore_dress()
	_show_soft(true)
	_release_clear()


func _physics_process(_delta: float) -> void:
	_restore_pose()
	_restore_dress()


func _process(delta: float) -> void:
	_restore_pose()
	_restore_dress()
	_update(delta)


# ==============================================================================
#  ZEITPLAN
# ==============================================================================

func _info() -> Dictionary:
	if _agent == null or not is_instance_valid(_agent) or not _agent.has_method("surgery_info"):
		return {}
	var v: Variant = _agent.call("surgery_info")
	return v if v is Dictionary else {}


## 0..1 weich zwischen a und b (b < a geht auch: dann fällt der Wert mit x)
static func _ease(x: float, a: float, b: float) -> float:
	if absf(b - a) < 0.00001:
		return 1.0 if x >= b else 0.0
	var s := clampf((x - a) / (b - a), 0.0, 1.0)
	return s * s * (3.0 - 2.0 * s)


func _update(delta: float) -> void:
	if _agent == null or not is_instance_valid(_agent):
		_finish()
		return
	_t += delta
	if bool(_agent.get("is_dead")) and not _dying:
		_start_dying()
	if _dying:
		_die_step(delta)
		return
	var info := _info()
	if not _ended and not info.is_empty():
		_total = maxf(float(info.get("total", _total)), 0.01)
		_left = float(info.get("left", _left))
		_elapsed = _total - _left
		_part = String(info.get("part", _part))
		_c = clampf(_total / BASE_LEN, 0.05, 1.0)
	else:
		# Operation vorbei (eingebaut): eigene Uhr für den Rest – Röhre hoch, Gehäuse weg
		if not _ended:
			_ended = true
			_left = minf(_left, 0.0)
			_elapsed = _total - _left
		_left -= delta
		_elapsed += delta
		if _left <= L_GONE:
			_finish()
			return
	var e := _elapsed
	var l := _left
	var c := _c
	var housing := _ease(e, 0.0, E_HOUSING * c) * _ease(l, L_GONE, L_UP_A * c)
	var down := _ease(e, E_DOWN_A * c, E_DOWN_B * c) * _ease(l, L_UP_A * c, L_UP_B * c)
	var sealed := down >= 0.999
	var fill := _ease(e, E_FILL_A * c, E_FILL_B * c) * _ease(l, L_DRAIN_A * c, L_DRAIN_B * c)
	var w := _ease(e, E_RISE_A * c, E_RISE_B * c) * _ease(l, L_SINK_A * c, L_SINK_B * c)
	var arm_k := _ease(e, E_ARM_A * c, E_ARM_B * c) * _ease(l, L_FOLD_A * c, L_FOLD_B * c)
	var working := sealed and e > E_ARM_B * c and l > L_FOLD_B * c
	# Kein Strom (siehe STROM): dimmen, flackern beim Umschalten, Arm still – die Uhr steht ohnehin (agent)
	var paused := bool(info.get("paused", false)) and not _ended
	if paused != _paused:
		_paused = paused
		_flick = FLICKER_TIME
	_power = move_toward(_power, POWER_DIM if paused else 1.0, delta / POWER_FADE)
	_dim = _power
	if _flick > 0.0:
		_flick = maxf(0.0, _flick - delta)
		if _rng.randf() < 0.45:
			_dim *= 0.25
	working = working and not paused
	# Leichte Möbel unter dem Glas: einmal, sobald die Unterkante der herabfahrenden Röhre sie erreicht (siehe Kopf, KEINE FAHRT)
	if not _swept and down > 0.001 and TOP * (1.0 - down) <= SWEEP_Y:
		_swept = true
		_sweep(global_position, _agent.global_transform.basis.z)
	var steam := 0.9 * _ease(l, L_STEAM_IN_A * c, L_STEAM_IN_B * c) * _ease(l, L_STEAM_OUT_A * c, L_STEAM_OUT_B * c)
	var since_seal := e - E_DOWN_B * c
	var seal := 0.3 if sealed else 0.0
	if since_seal >= 0.0 and sealed:
		steam = maxf(steam, 0.55 * exp(-since_seal * 2.5))   # Beschlag beim Abdichten
		seal += 1.2 * exp(-since_seal * 5.0)
	var since_open := L_UP_B * c - l
	if since_open >= 0.0:
		seal += 0.9 * exp(-since_open * 6.0) * down
	var strip := _ease(e, (E_DOWN_B + 0.1) * c, (E_DOWN_B + 0.5) * c) * _ease(l, L_UP_B * c, (L_UP_B + 0.4) * c)
	var progress := clampf(e / _total, 0.0, 1.0)

	# Töne und Nebel, je einmal
	if not _snd_in and e >= E_DOWN_A * c:
		_snd_in = true
		_play_file(_sound_path(HoloSounds.CYRO_IN), SOUND_DB)
	if not _mist_seal and sealed and since_seal >= 0.0:
		_mist_seal = true
		_mist(1.5, 2.4)
		_ring_sparks(SPARK_COLOR, 0.05, 6, 1.6)
	if not _snd_out and l <= L_UP_B * c:
		_snd_out = true
		_play_file(_sound_path(HoloSounds.CYRO_OUT), SOUND_DB)
		if not _mist_open:
			_mist_open = true
			_mist(2.1, 3.2)

	# Pose und Ausziehen (beides nur fürs Bild, siehe Kopf), dann Arm und Kabel an der gestellten Figur, dann Glas und Licht.
	# Nackt ist er, solange die Röhre dicht ist – vorher und nachher sieht man ihn durchs offene Glas bzw. ohne Glas.
	_show_soft(not sealed)
	if w > 0.001:
		_turn(delta)
		_apply_pose(w)
	if sealed:
		_strip(delta)
	_update_arm(delta, arm_k if sealed else 0.0, working)
	_update_cables(e, l, c, w, sealed)
	_update_housing(delta, e, housing, strip, progress, fill)
	_update_glass(down, fill, steam, seal, strip, progress, w)
	_update_light(sealed, fill)


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build() -> void:
	# Gehäuse unter der Decke
	var cap := CylinderMesh.new()
	cap.top_radius = HOUSING_R
	cap.bottom_radius = HOUSING_R - 0.04
	cap.height = HOUSING_H
	cap.radial_segments = 56
	cap.rings = 1
	_housing_mat = ShaderMaterial.new()
	_housing_mat.shader = HOUSING_SHADER
	_housing_mat.set_shader_parameter("tint", Vector3(TINT.r, TINT.g, TINT.b))
	_housing_mat.set_shader_parameter("side_radius", HOUSING_R - 0.02)
	_housing_mat.set_shader_parameter("deck_scale", HOUSING_R / HOUSING_R_REF)
	_housing_mat.set_shader_parameter("height", HOUSING_H)
	_housing = _mesh(cap, _housing_mat, self)
	_housing.name = "Housing"
	_housing.position = Vector3(0.0, TOP + HOUSING_H * 0.5, 0.0)

	# Glas: Einheitszylinder ohne Deckel, in y auf die aktuelle Länge gestreckt
	var tube := CylinderMesh.new()
	tube.top_radius = RADIUS
	tube.bottom_radius = RADIUS
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 64
	tube.rings = 1
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = GLASS_SHADER
	_glass_mat.set_shader_parameter("tint", Vector3(TINT.r, TINT.g, TINT.b))
	_glass_mat.set_shader_parameter("radius", RADIUS)
	_glass_mat.set_shader_parameter("top_y", TOP)
	_glass_mat.set_shader_parameter("seed", _rng.randf() * 10.0)
	_glass = _mesh(tube, _glass_mat, self)
	_glass.name = "Glass"
	_glass.visible = false

	# Ein kleines Licht ohne Schatten: wandert mit dem Werkzeug, hellt den Boden rund um die Röhre bei jedem Blitz auf
	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.light_color = LIGHT_COLOR
	_light.omni_range = RADIUS + 1.8   # wie vorher 1,8 m über das Glas hinaus auf den Boden
	_light.omni_attenuation = 1.2
	_light.light_specular = 0.15
	_light.shadow_enabled = false
	_light.light_bake_mode = Light3D.BAKE_DISABLED
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 40.0
	_light.distance_fade_length = 10.0
	_light.visible = false
	add_child(_light)

	# Roboterarm: dunkle, unbeleuchtete Quader – zu sehen ist er nur als Schatten im Glas
	_arm = Node3D.new()
	_arm.name = "Arm"
	_arm.visible = false
	add_child(_arm)
	var box := BoxMesh.new()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 10
	ball.rings = 5
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.03, 0.04, 0.05)
	_carriage = _mesh(box, dark, _arm)
	_sleeve = _mesh(box, dark, _arm)
	_mast = _mesh(box, dark, _arm)
	_j_shoulder = _mesh(ball, dark, _arm)
	_upper_seg = _mesh(box, dark, _arm)
	_j_elbow = _mesh(ball, dark, _arm)
	_fore_seg = _mesh(box, dark, _arm)
	_j_wrist = _mesh(ball, dark, _arm)
	_tool = _mesh(box, dark, _arm)
	_needle = _mesh(box, dark, _arm)
	_prong_a = _mesh(box, dark, _arm)
	_prong_b = _mesh(box, dark, _arm)

	# Kabel: ein Netz, die Kurven legt der Shader (siehe Kopf, KABEL) – ebenfalls nur als Schatten im Glas zu sehen
	_cab_a.resize(CABLES)
	_cab_b.resize(CABLES)
	_cab_c.resize(CABLES)
	_cable_mat = ShaderMaterial.new()
	_cable_mat.shader = CABLE_SHADER
	_cable_mat.set_shader_parameter("color", Vector3(CABLE_COLOR.r, CABLE_COLOR.g, CABLE_COLOR.b))
	_cables = _mesh(_cable_mesh_get(), _cable_mat, self)
	_cables.name = "Cables"
	_cables.visible = false


static func _mesh(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


# ==============================================================================
#  SCHWEBE-POSE (nur fürs Bild, siehe Kopf)
# ==============================================================================

## Gemerkte Rig-Werte zurück. Nach dem Tod (oder wenn gore die Teile übernommen hat) nichts anfassen.
func _restore_pose() -> void:
	if not _applied:
		return
	_applied = false
	var ok := _agent != null and is_instance_valid(_agent) and not bool(_agent.get("is_dead")) and not _agent.has_meta("ragdoll")
	if ok:
		for entry: Array in _saved:
			var node: Variant = entry[0]
			if not is_instance_valid(node):
				continue
			var n3 := node as Node3D
			if n3 == null or n3.top_level or n3.get_parent() != entry[2]:
				continue
			n3.transform = entry[1]
	_saved.clear()


## Langsam zur Kamera drehen – Gesicht oder Rücken, was näher liegt (höchstens 90°): Die gespreizten Glieder stehen dann quer
## zum Blick, und der Schattenriss zeigt den Stern statt eines Strichs.
func _turn(delta: float) -> void:
	var eye := _eye()
	if eye.is_finite():
		var tc := _agent.to_local(eye)
		if tc.x * tc.x + tc.z * tc.z > 0.01:
			var goal := atan2(-tc.x, -tc.z)
			if goal > PI * 0.5:
				goal -= PI
			elif goal < -PI * 0.5:
				goal += PI
			_yaw_goal = goal
	_yaw = rotate_toward(_yaw, _yaw_goal + YAW_SWAY * sin(_t * 0.21), YAW_RATE * delta)


## Schwebe-Pose mit Anteil w über die Stellung legen, die walker gerade gesetzt hat (Hocke). Ziel je Knoten absolut, dazwischen
## Transform3D.interpolate_with; die direkten Körperteile bekommen dazu Anheben, Wippen und Drehung.
func _apply_pose(w: float) -> void:
	var rig_v: Variant = _agent.get("rig")
	if not (rig_v is Dictionary):
		return
	var rig: Dictionary = rig_v
	var base_v: Variant = rig.get("squat_base")
	var idle_v: Variant = rig.get("idle")
	if not (base_v is Dictionary) or not (idle_v is Dictionary):
		return   # walker hat die Hocke noch nicht begonnen (allererstes Bild): nichts zu überblenden
	var base: Dictionary = base_v
	var idle: Dictionary = idle_v
	var s := _body_scale()
	var breathe := sin(_t * 0.9)
	var lift := (LIFT + BOB * sin(_t * 1.25)) * w
	var root := Transform3D(Basis(Vector3.UP, _yaw * w), Vector3(0.0, lift, 0.0))
	_saved.clear()
	# Beine gespreizt, Knie locker, Zehen gestreckt
	var legs := _list(rig, "legs")
	var hips := _list(base, "hips")
	for i in legs.size():
		var leg := _node(legs[i])
		if leg == null:
			continue
		var hip: Vector3 = hips[i] if i < hips.size() and hips[i] is Vector3 else leg.position
		var side := _side(hip.x, i)
		_put(leg, Vector3(0.05, 0.0, side * (LEG_SPREAD + 0.025 * breathe)), hip, leg.scale, w, root)
	for item in _list(rig, "knees"):
		var knee := _node(item)
		if knee != null:
			_put(knee, Vector3(-0.1 - 0.04 * breathe, 0.0, 0.0), knee.position, knee.scale, w, root)
	for item in _list(rig, "feet"):
		var foot := _node(item)
		if foot != null:
			_put(foot, Vector3(-0.32, 0.0, 0.0), foot.position, foot.scale, w, root)
	# Mantel-/Rockschöße folgen den Beinen, volle Länge (die Hocke kürzt sie in y)
	var tails := _list(rig, "coat")
	var tail_base := _list(base, "tails")
	for i in tails.size():
		var tail := _node(tails[i])
		if tail == null:
			continue
		var tp: Vector3 = tail_base[i] if i < tail_base.size() and tail_base[i] is Vector3 else tail.position
		var side := _side(tp.x, i)
		_put(tail, Vector3(0.04, 0.0, side * LEG_SPREAD * 0.8), tp, Vector3(tail.scale.x, 1.0, tail.scale.z), w, root)
	# Oberkörper aufrecht, leicht hohl; Kopf fast gerade
	var upper := _node(rig.get("upper"))
	if upper != null:
		var base_y := float(idle.get("base_y", upper.position.y))
		_put(upper, Vector3(0.07 + 0.015 * breathe, 0.0, 0.0), Vector3(upper.position.x, base_y, 0.0), upper.scale, w, root)
	var head := _node(rig.get("head"))
	if head != null:
		_put(head, Vector3(HEAD_TILT, 0.0, 0.0), head.position, head.scale, w, root)
	# Arme waagerecht zur Seite, Ellbogen kaum gebeugt (siehe Kopf, ARME WAAGERECHT ZUR SEITE). Das Atmen hebt sie nur
	# unter die Waagerechte hinauf – weiter hinaus als in der Endstellung kommt keine Fingerspitze.
	var spread := _arm_angle(s)
	var arm_w := _arm_w(w)
	var arms := _list(rig, "arms")
	for i in arms.size():
		var arm := _node(arms[i])
		if arm == null:
			continue
		var side := _side(arm.position.x, i)
		var lift_arm := minf(spread + 0.03 * breathe, PI * 0.5)
		_put(arm, Vector3(0.03 * breathe, 0.0, side * lift_arm), arm.position, arm.scale, arm_w, root)
	var elbow_w := clampf(w / 0.15, 0.0, 1.0)
	for item in _list(rig, "elbows"):
		var elbow := _node(item)
		if elbow != null:
			_put(elbow, Vector3(ELBOW_STRAIGHT, 0.0, 0.0), elbow.position, elbow.scale, elbow_w, root)
	_applied = not _saved.is_empty()


func _put(node: Node3D, rot: Vector3, pos: Vector3, scl: Vector3, w: float, root: Transform3D) -> void:
	var cur := node.transform
	_saved.append([node, cur, node.get_parent()])
	var goal := Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos)
	var out := cur.interpolate_with(goal, w)
	if node.get_parent() == _agent:
		out = root * out   # direktes Körperteil: anheben, wippen, drehen (um die Achse der Figur)
	node.transform = out


## Anteil des Arm-Schwenks (Schulter) am Schwebe-Anteil w: seitlich angekommen schon bei w = 0,7. Beim Absinken (w fällt)
## dieselbe Kurve rückwärts.
static func _arm_w(w: float) -> float:
	return _ease(w, 0.0, 0.7)


## Abspreizung der Arme (0 = hängend): ARM_SPREAD, solange die Fingerspitzen dabei innerhalb ARM_REACH bleiben – bei 1,8 m
## Körper 0,84 m von der Achse, das reicht bis 2,0 m Körpergröße. Ein noch größerer Körper senkt die Arme gerade so weit
## (asin, also UNTER der Waagerechten), dass die Spitzen bei ARM_REACH liegen.
static func _arm_angle(s: float) -> float:
	var reach := (ARM_REACH - SHOULDER_X * s) / maxf(ARM_LEN * s, 0.1)
	if reach >= sin(ARM_SPREAD):
		return ARM_SPREAD
	return asin(clampf(reach, 0.5, 1.0))


static func _side(x: float, index: int) -> float:
	if absf(x) > 0.001:
		return signf(x)
	return -1.0 if index == 0 else 1.0


static func _node(v: Variant) -> Node3D:
	if not is_instance_valid(v):
		return null
	if v is Node3D:
		return v as Node3D
	return null


static func _list(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key)
	if v is Array:
		return v as Array
	return []


func _body_scale() -> float:
	var h: Variant = _agent.get("body_height")
	if (h is float or h is int) and float(h) > 0.5:
		return float(h) / 1.8
	return 1.0


## Weicher Mantel/Haar des Agenten aus (Röhre dicht) bzw. wieder an – nur was wir selbst ausgeblendet haben.
func _show_soft(on: bool) -> void:
	if on:
		if not _soft_off:
			return
		_soft_off = false
		for node in _soft_hidden:
			if is_instance_valid(node):
				node.visible = true
		_soft_hidden.clear()
		return
	if _soft_off or _agent == null or not is_instance_valid(_agent):
		return
	_soft_off = true
	for child in _agent.get_children():
		if child is Node3D and child.has_method("is_on") and child.has_method("body") and (child as Node3D).visible:
			(child as Node3D).visible = false
			_soft_hidden.append(child as Node3D)


# ==============================================================================
#  NACKT (nur fürs Bild, siehe Kopf)
# ==============================================================================

## Kleidung und Ausrüstung für dieses Bild ausblenden – nur, was gerade sichtbar ist; _restore_dress blendet genau das wieder
## ein. Die Liste wird alle DRESS_REFRESH s (und bei einem anderen Rig sofort) neu gesammelt.
func _strip(delta: float) -> void:
	_dress_t -= delta
	if _dress_t <= 0.0 or not is_same(_agent.get("rig"), _dress_rig):
		_collect_dress()
	for item: Variant in _dress:
		if not is_instance_valid(item):
			continue
		var node := item as Node3D
		if node != null and node.visible:
			node.visible = false
			_stripped.append(node)


## Was _strip in diesem Bild ausgeblendet hat, wieder zeigen. Hat es inzwischen jemand anderes selbst eingeblendet, bleibt es so.
func _restore_dress() -> void:
	if _stripped.is_empty():
		return
	for item: Variant in _stripped:
		if not is_instance_valid(item):
			continue
		var node := item as Node3D
		if node != null and not node.visible:
			node.visible = true
	_stripped.clear()


## Kleidungsteile des aktuellen Rigs sammeln: alle Netze unter Beinen, Oberkörper und Schößen, die nicht Körper sind
## (_is_body), dazu jede Waffe bzw. jeder Koffer ("Weapon_…") im Rig oder direkt am Agenten (Holster) – außer dieser Röhre.
func _collect_dress() -> void:
	_dress.clear()
	_dress_t = DRESS_REFRESH
	var rig_v: Variant = _agent.get("rig")
	_dress_rig = rig_v
	if not (rig_v is Dictionary):
		return
	var rig: Dictionary = rig_v
	var cache: Dictionary = FigureMeshes._cache
	if cache.size() != _mesh_keys_n:
		_mesh_keys.clear()
		for key: Variant in cache:
			_mesh_keys[cache[key]] = String(key)
		_mesh_keys_n = cache.size()
	var meshes: Array[MeshInstance3D] = []
	var roots: Array = []
	roots.append_array(_list(rig, "legs"))
	roots.append_array(_list(rig, "coat"))
	roots.append(rig.get("upper"))
	for item: Variant in roots:
		var root := _node(item)
		if root != null:
			_gather(root, meshes)
	# Materialien der eindeutigen Körperteile: Gelenkkugeln, Hals und Handgelenk tragen dieselben
	var body_mats := {}
	for mi in meshes:
		if mi.material_override != null and _key_in(String(_mesh_keys.get(mi.mesh, "")), BODY_MAT_KEYS):
			body_mats[mi.material_override] = true
	for mi in meshes:
		if not _is_body(mi, body_mats):
			_dress.append(mi)
	for child in _agent.get_children():
		if child != self and child is Node3D and String(child.name).begins_with("Weapon_"):
			_dress.append(child)


## Netze unter node einsammeln (in die Tiefe); Waffen/Koffer ("Weapon_…") kommen als Ganzes in die Kleidungsliste.
## top_level-Teile gehören schon gore (abgetrennt) – nicht anfassen.
func _gather(node: Node, meshes: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if not (child is Node3D) or (child as Node3D).top_level:
			continue
		if String(child.name).begins_with("Weapon_"):
			_dress.append(child)
			continue
		if child is MeshInstance3D:
			meshes.append(child as MeshInstance3D)
		_gather(child, meshes)


## Gehört das Netz zum nackten Körper? Geteilte Körpernetze nach ihrem Schlüssel (BODY_KEYS); Kugeln und Zylinder des
## Baukastens (Gelenke, Hals, Handgelenk) nur im Material eines Glieds, des Rumpfs, der Hand oder des Kopfs – Gürtelschnalle,
## Stiefelschaft, Hut, Nietenband, Leuchtstreifen, Handy tragen eigene Materialien.
static func _is_body(mi: MeshInstance3D, body_mats: Dictionary) -> bool:
	var key := String(_mesh_keys.get(mi.mesh, ""))
	if key != "":
		return _key_in(key, BODY_KEYS)
	var form := MeshLod.source(mi.mesh)   # LOD-Kopie einer Grundform (mesh_lod.gd) zählt als die Grundform
	return (form is SphereMesh or form is CylinderMesh) and body_mats.has(mi.material_override)


static func _key_in(key: String, prefixes: Array) -> bool:
	if key == "":
		return false
	for prefix: String in prefixes:
		if key.begins_with(prefix):
			return true
	return false


# ==============================================================================
#  ROBOTERARM
# ==============================================================================

## Stellt den Arm an die Stelle am Körper (nach der Pose: die Knoten stehen schon schwebend). arm_k: 0 = eingeklappt unter dem
## Gehäuse (unsichtbar), 1 = ausgefahren. Arbeitet in Schüben (_jobs).
func _update_arm(delta: float, arm_k: float, working: bool) -> void:
	_step_sparks(delta)
	var show := arm_k > 0.001
	if show != _arm_shown:
		_arm_shown = show
		_arm.visible = show
	if not show:
		_pulse = move_toward(_pulse, 0.0, delta * 8.0)
		_laser = move_toward(_laser, 0.0, delta * 6.0)
		_job = 2
		_job_t = 0.0
		_job_len = 0.0
		return
	_jobs(delta, working)
	var goal := _body_spot()
	_target = goal
	# Schlitten: Teile nahe der Achse (Kopf, Brust, Bein) seitlich zum Blick – dort steht der Armschatten NEBEN dem Körper.
	# Teile weit außen (Arme): um 49° hinter die Stelle versetzt, sonst stünde der Mast direkt auf ihr.
	var g2 := Vector2(goal.x, goal.z)
	var view := _cam_view()
	var right := Vector2(-view.y, view.x)
	var phi_goal := 0.0
	if g2.length() > 0.2:
		var ga := g2.angle()
		var behind := 1.0 if Vector2.from_angle(ga + 0.85).dot(view) > Vector2.from_angle(ga - 0.85).dot(view) else -1.0
		phi_goal = ga + 0.85 * behind
	else:
		var side := g2.dot(right)
		var sgn := signf(side) if absf(side) > 0.06 else (1.0 if (_spot & 1) == 0 else -1.0)
		phi_goal = (right * sgn).angle() + 0.25 * sin(_t * 0.37)
	if not _phi_set:
		_phi = phi_goal
		_phi_set = true
	_phi = rotate_toward(_phi, phi_goal, 1.3 * delta)
	var out2 := Vector2.from_angle(_phi)
	var mount := Vector3(out2.x * RAIL_R, TOP - 0.05, out2.y * RAIL_R)
	var a2 := Vector2(mount.x - goal.x, mount.z - goal.z)
	a2 = a2.normalized() if a2.length() > 0.01 else out2
	_approach = Vector3(a2.x, 0.0, a2.y)
	var tip_goal := goal + _approach * (_spot_r + 0.02)
	if working and _job == 1:
		tip_goal += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * 0.004
	if not _tip_set:
		_tip = tip_goal
		_tip_set = true
	_tip = _tip.lerp(tip_goal, 1.0 - exp(-4.5 * delta))
	var wrist := _tip + _approach * TOOL_LEN + Vector3.UP * 0.03
	var foot := Vector3(mount.x, clampf(wrist.y + MAST_ABOVE, 0.7, TOP - 0.2), mount.z)
	var elbow := _two_bone(foot, wrist, L_UPPER, L_FORE, _approach + Vector3.UP * 0.3)
	elbow = _clamp_radial(elbow, ELBOW_MAX_R)
	elbow.y = minf(elbow.y, TOP - 0.1)
	var tip := _tip
	# Ein- und Ausklappen: alle Gelenke zum Schlitten unter dem Gehäuse
	if arm_k < 0.999:
		var inward := Vector3(-out2.x, 0.0, -out2.y)
		var folded_wrist := mount + Vector3.DOWN * 0.08 + inward * 0.24
		foot = (mount + Vector3.DOWN * 0.08).lerp(foot, arm_k)
		elbow = (mount + Vector3.DOWN * 0.14 + inward * 0.12).lerp(elbow, arm_k)
		wrist = folded_wrist.lerp(wrist, arm_k)
		tip = (folded_wrist + inward * 0.12).lerp(tip, arm_k)
	_place_arm(mount, foot, elbow, wrist, tip)


## Arbeitsschübe: anfahren → arbeiten (Blitze mit Funken oder Laser) → kurz absetzen → nächste Stelle.
func _jobs(delta: float, working: bool) -> void:
	_job_t += delta
	if _job_t >= _job_len:
		_job_t = 0.0
		if not working:
			_job = 2
			_job_len = 0.3
		elif _job == 0:
			_job = 1
			_job_len = _rng.randf_range(1.3, 2.6)
			_mode = 1 if _rng.randf() < 0.4 else 0
			_pulse_wait = 0.0
		elif _job == 1:
			_job = 2
			_job_len = _rng.randf_range(0.35, 0.8)
		else:
			_job = 0
			_job_len = _rng.randf_range(0.9, 1.5)
			_spot += 1
			_spot_off = Vector3(_rng.randf_range(-0.04, 0.04), _rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.04, 0.04))
	var active := working and _job == 1
	if active and _mode == 0:
		_pulse_wait -= delta
		if _pulse_wait <= 0.0:
			_pulse = _rng.randf_range(0.6, 1.0)
			_pulse_wait = _rng.randf_range(0.05, 0.2)
			_spawn_sparks(_rng.randi_range(1, 3))
	_pulse = move_toward(_pulse, 0.0, delta * 8.0)
	var laser_goal := 0.0
	if active and _mode == 1:
		laser_goal = 0.75 + 0.25 * sin(_t * 37.0)
		if _rng.randf() < delta * 4.0:
			_spawn_sparks(1)
	_laser = move_toward(_laser, laser_goal, delta * 6.0)


## Arbeitsstelle am (schon schwebend gestellten) Körper im Röhrenraum; setzt _spot_r (Halbdicke dort).
## arms/legs: abwechselnd links und rechts (Beine dazu Oberschenkel und Knie).
func _body_spot() -> Vector3:
	var rig_v: Variant = _agent.get("rig")
	var rig: Dictionary = rig_v if rig_v is Dictionary else {}
	var s := _body_scale()
	var p := Vector3.INF
	match _part:
		"head":
			var head := _node(rig.get("head"))
			if head != null:
				p = head.global_transform * Vector3(0.0, 0.14 * s, 0.0)
				_spot_r = 0.11
		"chest":
			var arms := _list(rig, "arms")
			var upper := _node(rig.get("upper"))
			if arms.size() == 2 and upper != null:
				var a0 := _node(arms[0])
				var a1 := _node(arms[1])
				if a0 != null and a1 != null:
					p = (a0.global_position + a1.global_position) * 0.5 - upper.global_transform.basis.y.normalized() * 0.17 * s
					_spot_r = 0.16
		"arms":
			var elbows := _list(rig, "elbows")
			if not elbows.is_empty():
				var el := _node(elbows[_spot % elbows.size()])
				if el != null:
					p = el.global_transform * Vector3(0.0, -0.12 * s, 0.0)
					_spot_r = 0.05
		_:
			var legs := _list(rig, "legs")
			var knees := _list(rig, "knees")
			var i := _spot % 2
			if ((_spot >> 1) & 1) == 0 and i < legs.size():
				var leg := _node(legs[i])
				if leg != null:
					p = leg.global_transform * Vector3(0.0, -0.24 * s, 0.0)
					_spot_r = 0.085
			elif i < knees.size():
				var knee := _node(knees[i])
				if knee != null:
					p = knee.global_transform * Vector3(0.0, -0.04 * s, 0.0)
					_spot_r = 0.07
	if not p.is_finite():
		_spot_r = 0.12
		return Vector3(0.0, 1.35 + LIFT, 0.0)
	return to_local(p) + _spot_off


## Zwei-Glied-IK: Ellbogen zwischen a und b (Längen l1, l2), zur Seite von pole hin gebeugt. Zu weit: gestreckt.
static func _two_bone(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := b - a
	var dist := d.length()
	if dist < 0.0001:
		return a + pole.normalized() * l1
	var dir := d / dist
	dist = clampf(dist, absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var x := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var side := pole - dir * pole.dot(dir)
	if side.length_squared() < 0.000001:
		side = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.FORWARD)
	return a + dir * x + side.normalized() * h


static func _clamp_radial(p: Vector3, max_r: float) -> Vector3:
	var r := Vector2(p.x, p.z).length()
	if r <= max_r or r < 0.0001:
		return p
	var k := max_r / r
	return Vector3(p.x * k, p.y, p.z * k)


func _place_arm(mount: Vector3, foot: Vector3, elbow: Vector3, wrist: Vector3, tip: Vector3) -> void:
	_carriage.transform = Transform3D(Basis(Vector3.UP, -_phi) * Basis.from_scale(Vector3(0.12, 0.08, 0.18)), mount + Vector3.UP * 0.02)
	_seg(_sleeve, mount, mount + Vector3.DOWN * minf(0.3, mount.y - foot.y), 0.085)
	_seg(_mast, mount, foot, 0.05)
	_ball(_j_shoulder, foot, 0.1)
	_seg(_upper_seg, foot, elbow, 0.065)
	_ball(_j_elbow, elbow, 0.085)
	_seg(_fore_seg, elbow, wrist, 0.055)
	_ball(_j_wrist, wrist, 0.075)
	var front := wrist.lerp(tip, 0.55)
	_seg(_tool, wrist, front, 0.075)
	_seg(_needle, front, tip, 0.016)
	var tdir := tip - wrist
	var side := tdir.cross(Vector3.UP)
	side = side.normalized() * 0.035 if side.length_squared() > 0.000001 else Vector3.ZERO
	var fwd := tdir.normalized() * 0.06 if tdir.length_squared() > 0.000001 else Vector3.ZERO
	_seg(_prong_a, front + side * 0.6, front + fwd + side, 0.014)
	_seg(_prong_b, front - side * 0.6, front + fwd - side, 0.014)


## Quader zwischen a und b, Querschnitt thick (Einheitswürfel gestreckt)
static func _seg(mi: MeshInstance3D, a: Vector3, b: Vector3, thick: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.002:
		mi.visible = false
		return
	mi.visible = true
	var z := d / length
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(z, up) * Basis.from_scale(Vector3(thick, thick, length)), (a + b) * 0.5)


static func _ball(mi: MeshInstance3D, p: Vector3, size: float) -> void:
	mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), p)


## Funken an der Werkzeugspitze: fliegen vom Körper weg und nach oben, fallen, prallen am Glas ab (nur im Glas zu sehen)
func _spawn_sparks(count: int) -> void:
	for _n in count:
		var i := _sp_next
		_sp_next = (_sp_next + 1) % SPARKS
		_sp_pos[i] = _tip
		_sp_vel[i] = _approach * _rng.randf_range(0.5, 1.5) + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.4, 1.8),
			_rng.randf_range(-1.0, 1.0))
		_sp_life[i] = _rng.randf_range(0.6, 1.0)


func _step_sparks(delta: float) -> void:
	for i in SPARKS:
		if _sp_life[i] <= 0.0:
			continue
		var v := _sp_vel[i]
		v.y -= 5.0 * delta
		var p := _sp_pos[i] + v * delta
		var r := Vector2(p.x, p.z).length()
		var wall := RADIUS - 0.04
		if r > wall:
			var nrm := Vector3(p.x, 0.0, p.z) / r
			p -= nrm * (r - wall)
			v -= nrm * (v.dot(nrm) * 1.6)
		_sp_pos[i] = p
		_sp_vel[i] = v
		var life := _sp_life[i] - delta * 2.0
		if p.y < 0.13:
			life = 0.0
		_sp_life[i] = life


# ==============================================================================
#  KABEL (siehe Kopf)
# ==============================================================================

## Je Bild: Aufhängung, Durchhang und Ende jedes Kabels an den Shader. Herabfahren und Einstecken ab E_CABLE (gestaffelt),
## Lösen und Hochziehen ab L_CABLE_B vor Ende; dazwischen hängen sie an der gestellten Pose. Nur bei dichter Röhre.
func _update_cables(e: float, l: float, c: float, w: float, sealed: bool) -> void:
	var rig_v: Variant = _agent.get("rig")
	var rig: Dictionary = rig_v if rig_v is Dictionary else {}
	var any := false
	if sealed and not rig.is_empty():
		var s := _body_scale()
		# der Kabelring dreht sich mit dem Körper (dieselbe Drehung wie die Pose, _apply_pose)
		var spin := Basis(Vector3.UP, _yaw * w)
		var back := spin.z
		var reach := RADIUS - 0.15
		for i in CABLES:
			var spec: Array = CABLE_SPECS[i]
			var delay := float(spec[5])
			var k_in := _ease(e, (E_CABLE + delay) * c, (E_CABLE + delay + CABLE_RUN) * c)
			var k := k_in * _ease(l, (L_CABLE_A + delay * 0.4) * c, (L_CABLE_B + delay * 0.4) * c)
			var at := Vector3.INF
			if k > 0.001:
				at = _cable_attach(spec, rig, s, spin)
			if not at.is_finite():
				_cab_a[i] = Vector4.ZERO
				_cab_c[i] = Vector4.ZERO
				_cab_b[i] = Vector4.ZERO
				continue
			any = true
			var ring: Vector2 = spec[3]
			ring *= minf(s, 1.1)
			if ring.length() > reach:
				ring = ring.normalized() * reach
			var a := spin * Vector3(ring.x, CABLE_TOP, ring.y)
			# Ende: kommt beim Einstecken von leicht außerhalb (Stecker sucht die Buchse), geht beim Lösen erst ab, dann hoch
			var away := Vector3(at.x, 0.0, at.z)
			away = away / away.length() if away.length_squared() > 0.0004 else back
			var tip := a.lerp(at + away * CABLE_PULL * (1.0 - k), k)
			# Durchhang: nach außen (nicht durch den Körper) und nach unten, dazu langsames Schwanken quer dazu
			var mid := (a + tip) * 0.5
			var span := a.distance_to(tip)
			var out := Vector3(mid.x, 0.0, mid.z)
			out = out / out.length() if out.length_squared() > 0.0025 else back
			var across := Vector3(-out.z, 0.0, out.x)
			var phase := float(spec[6])
			var sway := (sin(_t * 0.62 + phase) * 0.022 + sin(_t * 1.37 + phase * 2.3) * 0.008) * span
			var ctrl := mid + (out * CABLE_BOW + Vector3.DOWN * CABLE_SAG) * span * k + out * 0.025 * k + across * sway
			_cab_a[i] = Vector4(a.x, a.y, a.z, float(spec[4]) * clampf(s, 0.9, 1.15))
			_cab_c[i] = Vector4(ctrl.x, ctrl.y, ctrl.z, 0.0)
			_cab_b[i] = Vector4(tip.x, tip.y, tip.z, 1.0)
	if any != _cables_on:
		_cables_on = any
		_cables.visible = any
	if not any:
		return
	_cable_mat.set_shader_parameter("cab_a", _cab_a)
	_cable_mat.set_shader_parameter("cab_c", _cab_c)
	_cable_mat.set_shader_parameter("cab_b", _cab_b)


## Ansatzpunkt eines Kabels an der (schon gestellten) Figur, im Röhrenraum; INF, wenn das Glied fehlt.
func _cable_attach(spec: Array, rig: Dictionary, s: float, spin: Basis) -> Vector3:
	var kind := String(spec[0])
	var index := int(spec[1])
	var p: Vector3 = spec[2]
	match kind:
		"upper", "head":
			# Figurenmaße -> Drehpunkt-Raum: humanoid_builder setzt Kinder auf (Punkt - figure_origin) × s
			var pivot := _node(rig.get(kind))
			if pivot == null:
				return Vector3.INF
			var origin: Vector3 = pivot.get_meta("figure_origin", Vector3.ZERO)
			return to_local(pivot.global_transform * ((p - origin) * s))
		"elbow":
			var elbow := _node(_pick(_list(rig, "elbows"), index))
			if elbow == null:
				return Vector3.INF
			return to_local(elbow.global_transform * Vector3(0.0, p.y * s, 0.0)) + Vector3.UP * p.x * s
		_:
			var knee := _node(_pick(_list(rig, "knees"), index))
			if knee == null:
				return Vector3.INF
			var side := -1.0 if index == 0 else 1.0
			return to_local(knee.global_transform * Vector3(0.0, p.y * s, 0.0)) + spin.x * side * p.x * s


static func _pick(list: Array, index: int) -> Variant:
	return list[index] if index >= 0 and index < list.size() else null


## Das Kabelnetz (einmal für alle Röhren): je Kabel CABLE_TS-Ringe mit CABLE_SIDES Ecken. Eckpunkt = (cos, sin, 0) des
## Querschnitts, UV = (t entlang des Kabels, Kabelnummer) – Lage und Dicke rechnet der Shader. Die Hülle (custom_aabb)
## umfasst die ganze Röhre, sonst schnitte die Sichtprüfung die gebogenen Kabel weg.
static func _cable_mesh_get() -> ArrayMesh:
	if _cable_mesh != null:
		return _cable_mesh
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rings := CABLE_TS.size()
	for cable in CABLES:
		var base := verts.size()
		for t: float in CABLE_TS:
			for k in CABLE_SIDES:
				var a := TAU * float(k) / float(CABLE_SIDES)
				verts.append(Vector3(cos(a), sin(a), 0.0))
				normals.append(Vector3(cos(a), sin(a), 0.0))
				uvs.append(Vector2(t, float(cable)))
		for r in rings - 1:
			for k in CABLE_SIDES:
				var a0 := base + r * CABLE_SIDES + k
				var a1 := base + r * CABLE_SIDES + (k + 1) % CABLE_SIDES
				indices.append_array(PackedInt32Array([a0, a0 + CABLE_SIDES, a1, a1, a0 + CABLE_SIDES, a1 + CABLE_SIDES]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-RADIUS, 0.0, -RADIUS), Vector3(RADIUS * 2.0, TOP, RADIUS * 2.0))
	_cable_mesh = mesh
	return mesh


# ==============================================================================
#  GLAS, GEHÄUSE, LICHT
# ==============================================================================

func _update_housing(delta: float, e: float, housing: float, strip: float, progress: float, fill: float) -> void:
	var show := housing > 0.002
	_housing.visible = show
	if not show:
		return
	var hs := lerpf(0.4, 1.0, housing)
	_housing.scale = Vector3(hs, 1.0, hs)
	_housing.position = Vector3(0.0, TOP + HOUSING_H * 0.5 + 0.1 * (1.0 - housing), 0.0)
	_chase += delta * 2.5
	var led := housing
	if e < E_BLINK * _c:
		led *= 1.0 if sin(e * 19.0) > 0.0 else 0.15   # Erscheinen: dreimal Blinken
	_housing_mat.set_shader_parameter("fade", housing)
	_housing_mat.set_shader_parameter("led", led * _dim)
	_housing_mat.set_shader_parameter("chase", _chase)
	_housing_mat.set_shader_parameter("progress", progress)
	_housing_mat.set_shader_parameter("ring_on", strip * _dim)
	# Lichtkante unten am Gehäuse: von hier fällt das Licht ins Glas (siehe Glas-Shader, LICHT VON OBEN); ohne Strom gedimmt (_dim)
	_housing_mat.set_shader_parameter("lip", housing * (0.3 + 0.7 * fill) * _dim)


## w: Schwebe-Anteil – das Gegenlicht sitzt hinter der Körpermitte, schwebend höher als in der Hocke.
func _update_glass(down: float, fill: float, steam: float, seal: float, strip: float, progress: float, w: float) -> void:
	var length := TOP * down
	var show := length > 0.01
	_glass.visible = show
	if not show:
		return
	_glass.position = Vector3(0.0, TOP - length * 0.5, 0.0)
	_glass.scale = Vector3(1.0, length, 1.0)
	var m := _glass_mat
	m.set_shader_parameter("base_world", global_position)
	m.set_shader_parameter("bottom_y", TOP - length)
	m.set_shader_parameter("progress", progress)
	m.set_shader_parameter("strip", strip * _dim)
	m.set_shader_parameter("fluid", fill * (TOP - 0.12))
	m.set_shader_parameter("steam", steam)
	m.set_shader_parameter("seal", seal)
	m.set_shader_parameter("flicker", _pulse * 0.8 + _laser * 0.15)
	# Gegenlicht hinter dem Körper (Silhouette mit Kontrast): geht mit der Flüssigkeit an
	m.set_shader_parameter("halo_y", lerpf(0.75, LIFT + 1.2, w))
	m.set_shader_parameter("backlight", down * (0.3 + 0.7 * fill) * _dim)
	var tip_w := to_global(_tip)
	var glow := (0.18 + _pulse * 1.0 + _laser * 0.35) * _dim if _arm_shown else 0.0
	m.set_shader_parameter("tool_glow", Vector4(tip_w.x, tip_w.y, tip_w.z, glow))
	# Kontrolllicht türkis, der Schweißblitz warm (Kontrast zum kühlen Glas)
	var tool := TOOL_PILOT.lerp(TOOL_WELD, clampf(_pulse * 1.4, 0.0, 1.0))
	m.set_shader_parameter("tool_color", Vector3(tool.r, tool.g, tool.b))
	m.set_shader_parameter("laser_a", tip_w)
	m.set_shader_parameter("laser_b", to_global(_target))
	m.set_shader_parameter("laser", _laser if _arm_shown else 0.0)
	var sparks := PackedVector4Array()
	sparks.resize(SPARKS)
	for i in SPARKS:
		var life := maxf(_sp_life[i], 0.0)
		var p := to_global(_sp_pos[i]) if life > 0.0 else Vector3.ZERO
		sparks[i] = Vector4(p.x, p.y, p.z, life)
	m.set_shader_parameter("sparks", sparks)


func _update_light(sealed: bool, fill: float) -> void:
	var energy := 0.0
	if sealed:
		energy = (0.25 + 0.3 * fill + _pulse * 1.8 + _laser * 0.4) * _dim   # ohne Strom fast aus (siehe STROM)
	var show := energy > 0.01
	_light.visible = show
	if not show:
		return
	_light.light_energy = energy
	_light.light_color = LIGHT_COLOR.lerp(WELD_LIGHT, clampf(_pulse, 0.0, 1.0))
	_light.position = _tip if _arm_shown else Vector3(0.0, 1.5, 0.0)


# ==============================================================================
#  PLATZ (siehe Kopf, KEINE FAHRT)
# ==============================================================================

## Haus und Etage des Agenten merken (für die Sperrfläche). Draußen und auf dem Dach: keine.
func _find_room() -> void:
	_room_entry = null
	_room_level = -1
	var inside: Variant = Walker.interiors
	if inside == null or not is_instance_valid(inside) or not (inside as Object).has_method("building_of"):
		return
	var entry: Variant = inside.building_of(_agent)
	if entry == null or not is_instance_valid(entry):
		return
	if (inside as Object).has_method("is_rooftop") and bool(inside.is_rooftop(_agent)):
		return   # das Dach ist draußen – dort operiert ohnehin niemand (cyber_labs.lab_of)
	var level := int(inside.floor_of(_agent))
	if level < 0:
		return
	_room_entry = entry
	_room_level = level


## Leichte Möbel unter dem Glas still umwerfen (props.bump_at, wie ein rennender Agent; einmal, wenn die Röhre herabkommt):
## Punkte in der Mitte, auf halbem und auf vollem Radius, jeder greift 0,35 m um sich (props.BUMP_REACH) – zusammen deckt das
## die Glasfläche ab. Gekippt wird vom Röhrenmittelpunkt weg, in der Mitte nach heading.
func _sweep(center: Vector3, heading: Vector3) -> void:
	var furniture: Variant = Walker.furniture
	if furniture == null or not is_instance_valid(furniture) or not (furniture as Object).has_method("bump_at"):
		return
	furniture.bump_at(center, heading)
	for k in 6:
		var a := TAU * float(k) / 6.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		furniture.bump_at(center + dir * (RADIUS * 0.45), dir)
	for k in 10:
		var a := TAU * (float(k) + 0.5) / 10.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		furniture.bump_at(center + dir * (RADIUS - 0.17), dir)


## Röhrenfläche bei building_interiors als Sperrfläche für Stehpunkte anmelden (siehe Kopf, KEINE FAHRT).
func _keep_clear(at: Vector3) -> void:
	var inside: Variant = Walker.interiors
	if _room_entry == null or not is_instance_valid(_room_entry) or inside == null or not is_instance_valid(inside) \
			or not (inside as Object).has_method("keep_clear"):
		return
	var half := RADIUS + CLEAR_MARGIN
	inside.keep_clear(get_instance_id(), _room_entry, _room_level, Rect2(at.x - half, at.z - half, half * 2.0, half * 2.0))
	_clear_on = true


func _release_clear() -> void:
	if not _clear_on:
		return
	_clear_on = false
	var inside: Variant = Walker.interiors
	if inside != null and is_instance_valid(inside) and (inside as Object).has_method("release_clear"):
		inside.release_clear(get_instance_id())


# ==============================================================================
#  TOD: das Glas zerspringt
# ==============================================================================

func _start_dying() -> void:
	_dying = true
	_die_t = 0.0
	_saved.clear()      # nichts zurückstellen: gore.ragdoll bzw. die Leichen-Pose übernehmen die Teile
	_applied = false
	_restore_dress()    # die Leiche ist wieder angezogen (Kleidung blendet nur _strip aus, je Bild)
	_show_soft(true)
	_arm.visible = false
	_arm_shown = false
	_cables.visible = false
	_cables_on = false
	_light.visible = false
	_housing_at_death = clampf(float(_housing_mat.get_shader_parameter("fade")), 0.0, 1.0) if _housing.visible else 0.0
	_glass_mat.set_shader_parameter("laser", 0.0)
	_glass_mat.set_shader_parameter("tool_glow", Vector4.ZERO)
	var none := PackedVector4Array()
	none.resize(SPARKS)
	_glass_mat.set_shader_parameter("sparks", none)
	if _glass.visible:
		_play_file(Config.SFX_GLASS_BREAK_PATH, -2.0)
		_ring_sparks(SHARD_COLOR, 0.9, 6, 4.0)


func _die_step(delta: float) -> void:
	_die_t += delta
	_glass_mat.set_shader_parameter("shatter", clampf(_die_t / 0.45, 0.0, 1.0))
	var fade := _housing_at_death * (1.0 - clampf(_die_t / DIE_TIME, 0.0, 1.0))
	_housing.visible = fade > 0.002
	_housing_mat.set_shader_parameter("fade", fade)
	_housing_mat.set_shader_parameter("led", 0.0)
	if _die_t >= DIE_TIME:
		_finish()


# ==============================================================================
#  TÖNE, NEBEL, FUNKEN DRAUSSEN
# ==============================================================================

## Nebel am Fuß der Röhre (Fx.smoke hängt am Agenten: lebt über das Ende der Röhre hinaus)
func _mist(radius: float, life: float) -> void:
	if _agent == null or not is_instance_valid(_agent) or not is_inside_tree():
		return
	Fx.smoke(_agent, global_position + Vector3.UP * 0.15, null, radius, MIST_COLOR, life)


## Funken rund um die Röhre (Dichtung schnappt zu, Glas zerspringt)
func _ring_sparks(color: Color, height: float, count: int, velocity: float) -> void:
	if _agent == null or not is_instance_valid(_agent) or not is_inside_tree():
		return
	for k in count:
		var a := TAU * (float(k) + _rng.randf() * 0.5) / float(count)
		var p := global_position + global_transform.basis * Vector3(cos(a) * (RADIUS + 0.02), height, sin(a) * (RADIUS + 0.02))
		Fx.sparks(_agent, p, color, 5, velocity)


func _find_sfx() -> Object:
	var node: Node = _agent
	while node != null:
		var v: Variant = node.get("sfx")
		if is_instance_valid(v) and v is Object and (v as Object).has_method("play_file_at"):
			return v as Object
		node = node.get_parent()
	return null


static func _sound_path(sound: String) -> String:
	return HoloSounds.DIR + sound + ".wav"


## Ton an der Röhre (sound_effects.play_file_at: leiser mit Abstand zur Kamera). Ohne HUD/Hauptszene (Vorschau) still.
func _play_file(path: String, db: float) -> void:
	if _sfx == null or not is_instance_valid(_sfx):
		_sfx = _find_sfx()
	if _sfx == null or not is_inside_tree():
		return
	_sfx.call("play_file_at", path, global_position + Vector3.UP * 1.5, 0.03, db)


func _camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var vp := get_viewport()
	return vp.get_camera_3d() if vp != null else null


## Wo die Kamera steht (Welt) – Vector3.INF, wenn es keine gibt. Im Spiel aus Fx.eye_position (fire_director meldet sie je
## Takt): get_viewport().get_camera_3d() ginge ins Leere, die Kamera hängt im SubViewport (siehe Kopf, ZUR KAMERA DREHEN).
## Die eigene Viewport-Kamera nur als Ausweichen (Vorschau-Szene ohne fire_director).
func _eye() -> Vector3:
	if Fx.eye_position.is_finite():
		return Fx.eye_position
	var cam := _camera()
	return cam.global_position if cam != null else Vector3.INF


## Blickrichtung der Kamera waagerecht im Röhrenraum (von der Kamera zur Röhre), Einheitsvektor (x, z)
func _cam_view() -> Vector2:
	var eye := _eye()
	if not eye.is_finite():
		return Vector2(0.0, -1.0)
	var tc := to_local(eye)
	var v := Vector2(-tc.x, -tc.z)
	if v.length() < 0.01:
		return Vector2(0.0, -1.0)
	return v.normalized()
