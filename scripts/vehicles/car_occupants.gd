extends Node
## car_occupants.gd – INSASSEN HINTER DEN SCHEIBEN (Bauplan glass_plan.md §4/§5/§8). Nutzer 2026-10-21, der Reihe nach:
##   „kannst die auto blender modelle der autos so ändern dass die fenster durchsichtiger sind, dass ich sehen kann wieviele leute
##    im auto sitzen ?“ – „auto brauchen keinen fahrer, also lenkung weg.“ – „insassen müssen passen zu den leuten die da
##    eingestiegen sind, agenten, punks usw.“ – „verwende die modelle der außenwelt von den figuren, warum muss das auto eigene
##    figuren haben als insassen?“ – „nicht einbacken, weil die köpfe sich im auto auch drehen und arme mit waffen aus dem auto
##    gestreckt werden. sichtkegel aus dem auto pro insasse der am fenster sitzt.“
##
## WAS: je BELEGTEM Sitz eine ECHTE, BEWEGLICHE FIGUR (Rig aus humanoid_builder, dieselben Meshes und Materialien wie draußen) in
## der Kabine, die vehicle_builder hinter die durchsichtigen Scheiben baut: Knoten „Occ_<Platz>“ (Wurzel des Rigs) am Halter der
## Kabine (car.node bzw. Rumpf „Hull“ der Flugstreife). Sitze und Maßstab stehen als Metas an „Cabin“ (VehicleBuilder.SEATS_META /
## SEAT_SCALE_META; Sitzfläche = Hüftgelenk, Maßstab 1 = volle Größe), Reihenfolge wie die Fensterwaffen: 0 vorn links, 1 vorn
## rechts, 2 hinten rechts, 3 hinten links. Bulli: nur die zwei Kabinenplätze (der Kasten ist blickdicht – die übrigen bis zu
## sechs Beamten sitzen dort unsichtbar). Kein Fahrer, kein Lenkrad: Alle sitzen gleich (humanoid_builder.pose_seated – Hände
## auf den Knien, Unterschenkel unter dem Boden ausgeblendet, Schöße über dem Schoß).
## BEWEGT: Der Kopf schaut sich um (versetzt je Insasse, ohne Zufallswurf), der Oberkörper dreht leicht mit; hat das Fahrzeug ein
## Ziel (aim_arm eines Insassen, alert), schauen alle dorthin. aim_arm streckt den Arm auf der Fensterseite mit der Waffe in der
## Hand aus dem Fenster (Polizei: Uzi) – vehicle_guns liefert Halterung, Ziel, Sicht je Mündung und Feuer, die Optik kommt hier.
##
## WER SITZT (_wanted, in dieser Reihenfolge):
##   1. Agenten (car.occupants, vehicle_control): Agent i auf Platz AGENT_SEATS[i] – dieselbe Seite wie beim Aussteigen
##      (vehicle_control._side_spot: gerade Plätze links). Abbild der echten Figur aus rig["look"] (ein Klon trägt den Look seines
##      Körpers – agent.wear_clone kopiert das Rig samt Look).
##   2. Polizei-Besatzung (Streife, Bulli, Flugstreife; police_crews nur dynamisch angesprochen): Plätze 0 … n−1, n = crew_inside
##      + wer schon an der Tür wartet; der höchste Platz steigt zuerst aus (police_crews.deploy). Wer schon einmal draußen war
##      und wieder einstieg (Vorrat crew.pool), sitzt als er selbst auf den obersten Plätzen (er steigt als Nächster wieder aus);
##      die übrigen tragen die Uniform aus der Saat des Platzes (passenger_seed). KOPPLUNG BEIM AUSSTEIGEN (Fixer 2026-10-21):
##      police_crews._appear fragt leaver_look(Fahrzeug, Platz) für genau den Beamten, den es gerade an der Tür neu baut, und
##      legt ihn unmittelbar vor diesem einen Bau bei HumanoidBuilder.expect_look ab (danach clear_expected) – er trägt den Look
##      des Insassen, der eben noch drin saß (kein zusätzlicher Würfel, keine Verwechslung zwischen zwei Wagen).
##   3. Straßenkriminalität (street_crime.riders_of): Dieb oder Halter mit seinem echten Look, solange er drin ist; eine Ankunft
##      zeigt den, der gleich aussteigt (street_crime merkt ihn sich beim Einparken), sonst den gedachten Mitfahrer des Wagens.
##   4. Leer: abgestellte Wagen (parked, park_on_arrive, at_curb), Flugwagen ohne Agenten, Feuerwehr/Müllwagen (ohne Kabine).
##   5. Fließender Verkehr: gedachte Mitfahrer aus der Saat des Wagens (LifeSeed.rng([SALT, Knotenname])), Verteilung SHARE je
##      Typ (Wagen fahren selbst, also auch LEER), Taxi-Gäste hinten. Look je Platz = HumanoidBuilder.roll_look(Rolle,
##      passenger_seed(Wagen, Platz)) – GENAU die Figur, die build_seeded(…, Rolle, passenger_seed(…)) bauen würde.
##
## KOSTEN: Ein Takt alle TICK s, höchstens PER_TICK Fahrzeuge im Umkreis RANGE um das Kameraauge ODER AGENT_RANGE um einen
## lebenden Agenten (dort gelten alle Spielregeln, wie activity_manager.ACTIVE_RADIUS_AGENT für die Passanten); gerechnet wird nur
## bei Änderung (Signatur aus Look-Schlüsseln). Ein Rig entsteht nur für solche Wagen (höchstens BUILDS_PER_FRAME je Bild), bleibt
## bis RANGE_FREE bzw. AGENT_RANGE_FREE am Wagen und geht dann in den Vorrat (je Look-Schlüssel, höchstens POOL_MAX; gleicher
## Look = dasselbe Rig wieder). Sichtbar nur in der Nähe ohne Skriptkosten: jedes Mesh des Rigs hängt per visibility_parent an
## „Body“ wie BodyGlass/Cabin; außerhalb des Bildes versteckt (_cull_rigs). WENIGE MESHES (Fixer 2026-10-21, gemessen ~0,1 ms
## Hauptthread je sichtbarem Rig mit ~22 Einzelteilen): Beim Bau werden die starren Teile je Gelenk (Wurzel, Oberkörper, Kopf,
## Oberarme, Unterarme) zu EINEM MeshInstance3D zusammengelegt (_merge_rig) – nur Haar und Gesicht (Shader rechnen im
## Objektraum) bleiben einzeln. Kein Schatten, keine GI, keine Physik, keine Navigation, kein Weichstoff.
## BLICK OHNE KAMERA (Fixer 2026-10-21): Wohin ein Insasse schaut, ist eine reine Funktion von Wagen, Platz und Spielzeit
## (idle_gaze: feste Blickabschnitte aus einer Hash-Folge, gaze_clock) bzw. dem Ziel des Fahrzeugs – nicht davon, ob die Kamera
## hinsieht. Im Bild und näher als ANIM_RANGE werden Kopf und Oberkörper je Bild nachgezogen, alle übrigen Rigs im Takt (TICK):
## Ihre Sichtkegel (window_viewers -> vision.gd) drehen sich also auch außerhalb des Bildes. Wagen OHNE Rig (Bau-Budget, weit
## weg, Insassen aus) sehen über virtual_eyes mit denselben Blicken (vehicle_guns.crew_sees). Kein Wurf aus _ctx.rng, kein
## randf – Saaten je Wagenname, Blickwechsel aus einer Hash-Folge (Stadt bleibt bitgleich).
##
## SCHEIBE RUNTER (Nutzer 2026-10-21, wörtlich: „wenn die waffe aus dem auto gehalten wird, geht die seitenscheibe runter“):
## aim_arm(on) fährt zuerst die Seitenscheibe dieses Platzes in WIN_TIME s ganz herunter – der Arm geht erst hinaus, wenn sie zu
## WIN_ARM_AT offen ist (bis dahin drehen sich nur Kopf und Oberkörper zum Ziel). aim_arm(off): erst der Arm hinein (AIM_EXTEND),
## dann die Scheibe wieder hoch. Die Scheibe ist der Instanz-Parameter win_down (vec4) von "BodyGlass" (car_glass_clear.gdshader;
## Lage win_z/win_y/win_x setzt vehicle_builder je Modell, Meta WIN_META) – Kanal = Sitzreihe (WIN_META.rows) × Seite des Arms:
## 0 vorn links, 1 vorn rechts, 2 hinten rechts, 3 hinten links. Steigt der Insasse aus oder geht sein Rig in den Vorrat, ist die
## Scheibe sofort wieder oben (_close_window).
## HANDSCANNER (Nutzer 2026-10-21, wörtlich: „die flug autos mit den polizisten drin, scannt nicht mehr. sondern der polizist darin
## nach ermessen“): scan_arm(root, seat, target, on) wie aim_arm, nur mit einem kleinen Handscanner statt der Waffe in der Hand
## (Linse vorn leuchtet hellblau wie scan_laser); scan_point(root, seat) = Linse (Welt) als Ursprung des Scanstrahls; arm_state
## sagt, ob Scheibe und Arm schon draußen sind. Die Waffe hat Vorrang: Solange aim_arm an ist, wartet ein Scan; aim_arm(off) zieht
## keinen Scanner ein und scan_arm(off) keine Waffe. Wer ihn zielt, schaut hin – die übrigen Insassen schauen beim Scan nicht mit.
##
## ÖFFENTLICH (Vertrag V2 -> V4/V6): static seat_rig(root, seat) -> Node3D ; static aim_arm(root, seat, target, on) ;
## static muzzle_point(root, seat) -> Vector3 ; static window_viewers() -> Array[{head, seat, vehicle, root, role, faction,
## person, armed}] ; dazu setup(main), refresh(vehicle), static strip(root), static alert(root, point, seconds),
## static seat_look(root, seat), static passenger_count(car), static passenger_seed(node, seat), static gunner(root, seat, on)
## (alter Name von aim_arm), static release(), stats ; Fixer: static virtual_eyes(root, crew) -> Array[{eye, dir, seat}],
## static idle_gaze(uid, window, t), static gaze_uid(node, seat), static gaze_clock(), static leaver_look(node, seat).
## Scheibe/Scanner (Paket W): static scan_arm(root, seat, target, on) ; static scan_point(root, seat) -> Vector3 ;
## static arm_state(root, seat) -> {tool, arm, window, ready} ; static window_down(root) -> Vector4.

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – Rig-Nähe, Ein-/Aussteigen und das Merkmal "player" gelten für die
## Agenten ALLER Trupps (Squads.all_agents; mit einem Trupp dieselben Agenten in derselben Reihenfolge). _squad bleibt als Wache.
const Squads = preload("res://scripts/net/squads.gd")

const NODE_NAME := "CarOccupants"
const OCC_PREFIX := "Occ_"
const RIG_META := "occ_rig"                  # an der Rig-Wurzel „Occ_<Platz>“
const SEATS_META := "cabin_seats"            # = VehicleBuilder.SEATS_META (an „Cabin“)
const SEAT_SCALE_META := "cabin_seat_scale"  # = VehicleBuilder.SEAT_SCALE_META
const STRIPPED_META := "occ_stripped"        # Wrack: nie wieder Insassen
const TICK := 0.25
const PER_TICK := 40
const RANGE := Config.CAR_CABIN_RANGE + 5.0  # 85 m: knapp über der Sichtweite der Kabine (Rand 5 m) – hier entstehen Rigs
const RANGE_FREE := RANGE + 25.0             # weiter weg geben Wagen ihre Rigs in den Vorrat (Hysterese gegen Auf/Ab am Rand)
## ... und um jeden lebenden Agenten (Spielregeln wie Zeugen und Zielsuche gelten dort, auch fern der Kamera – Rigs außerhalb des
## Bildes sind versteckt und kosten nur den Takt)
const AGENT_RANGE := Config.ACTIVE_RADIUS_AGENT + 5.0
const AGENT_RANGE_FREE := AGENT_RANGE + 25.0
const ANIM_RANGE := 72.0                     # Kopf und Arm bewegen sich nur bis hier (bei Zoom 36 liegt alles Sichtbare in ~68 m)
const FLYER_SCAN := 1.0                      # so oft werden die Flugwagen aus traffic.cars gesammelt
const PRUNE_TIME := 2.0
const HOT_TIME := 4.0                        # nach crew_deployed so lange je Bild nachsehen (Türtakt 0,35 s × bis zu 8)
const BUILDS_PER_FRAME := 1                  # neue Rigs je Bild (gemessen ~0,6 ms headless, ~0,9 ms im Fenster je Stück)
const POOL_MAX := 24
const MERGED_CACHE_MAX := 256                # zusammengelegte Gelenk-Meshes (voll: alles verwerfen, die Rigs behalten ihre)
const SALT := 8291                           # eigenes Salz (geprüft: frei; police_crews 8161, Missionseditor 9733)
## Agent i (Reihenfolge in car.occupants) sitzt hier: links vorn, rechts vorn, links hinten, rechts hinten
const AGENT_SEATS := [0, 1, 3, 2]
## Gedachte Mitfahrer: Platzfolge (Taxi: Gäste hinten)
const SEAT_ORDER := [0, 1, 3, 2]
const TAXI_ORDER := [3, 2, 1, 0]
## Insassenzahl im fließenden Verkehr in Prozent für 0, 1, 2, 3, 4 (Hauptsitzung §8: kein Fahrer, leer ~30 %, eins ~40 %, zwei ~20 %,
## drei/vier ~10 %; Taxi oft leer unterwegs, Ambulanz mit einem oder zwei Sanitätern). Mehr als der Wagen Plätze hat, wird gekürzt.
const SHARE := {
	"sedan": [30.0, 40.0, 20.0, 7.0, 3.0],
	"coupe": [30.0, 45.0, 25.0],
	"taxi": [45.0, 35.0, 15.0, 5.0],
	"bike": [30.0, 55.0, 15.0],
	"truck": [30.0, 50.0, 20.0],
	"ambulance": [0.0, 60.0, 40.0],
}
const SHARE_DEFAULT := [30.0, 40.0, 20.0, 7.0, 3.0]
const NO_PASSENGER_TYPES := ["fire", "garbage"]

# --- Kopf und Oberkörper (Umschauen) -------------------------------------------------------------------------------
## Blickabschnitte (idle_gaze): je LOOK_SLOT s ein Blick aus der Hash-Folge des Platzes; mit LOOK_HOLD bleibt der Blick des
## Abschnitts davor (höchstens zweimal) – Blicke dauern also 1,5 / 3 / 4,5 s, versetzt je Insasse
const LOOK_SLOT := 1.5
const LOOK_HOLD := 0.45
const HEAD_YAW_MAX := 1.1                    # rad gegen den Oberkörper
const HEAD_PITCH := Vector2(-0.35, 0.3)
const TWIST_SHARE := 0.3                     # so viel vom Blick dreht der Oberkörper mit ...
const TWIST_MAX := 0.35                      # ... höchstens (er sitzt angeschnallt)
const HEAD_RATE := 3.2                       # Nachziehen (1/s)
const TWIST_RATE := 1.6
const EYE_UP := 0.7                          # Augen über dem Hüftgelenk (Figurmaß): Blickneigung zum Ziel
# --- Arm aus dem Fenster ------------------------------------------------------------------------------------------------
const AIM_EXTEND := 0.3                      # s zum Aus- bzw. Einfahren des Arms
const AIM_TURN := 9.0                        # Nachziehen der Armrichtung (1/s)
const AIM_YAW_MAX := deg_to_rad(80.0)        # Schwenk um die Fensternormale
const AIM_PITCH := Vector2(deg_to_rad(-75.0), deg_to_rad(50.0))
const AIM_LEAN := 0.16                       # Oberkörper zur Fensterseite (rad)
const AIM_TWIST := 0.4
const THREAT_TIME := 4.0                     # so lange schauen alle zum Ziel des Fahrzeugs (aim_arm, alert)
const DEFAULT_GUN := "uzi"                   # Polizei nur noch Uzi (Nutzer 2026-10-21)
const GUN_SHOW_W := 0.2
# --- Seitenscheibe und Handscanner (Paket W, siehe Kopf) -----------------------------------------------------------------
const WIN_TIME := 0.4                        # s: Scheibe ganz herunter bzw. wieder hoch
const WIN_ARM_AT := 0.75                     # so weit offen, dann erst der Arm (er braucht AIM_EXTEND – die Hand erreicht die
                                             # Scheibenebene erst, wenn die Scheibe ganz unten ist)
const WIN_META := "win_glass"                # = VehicleBuilder.WIN_META (an „BodyGlass“: {z, y, x, rows})
const GLASS_NODE := "BodyGlass"
const TOOL_GUN := "gun"
const TOOL_SCAN := "scan"
## Handscanner im Raum der Hand (wie ein Waffenmodell: Griff im Ursprung, vorn −Z, oben +Y; × WeaponModel.MODEL_SCALE × Größe):
## [Maße, Mitte, Fläche 0 Gehäuse / 1 Metallkopf / 2 Leuchten]
const SCANNER_PARTS := [
	[Vector3(0.034, 0.075, 0.036), Vector3(0.0, -0.012, 0.0), 0],     # Griff
	[Vector3(0.056, 0.046, 0.15), Vector3(0.0, 0.04, -0.045), 0],     # Gehäuse
	[Vector3(0.072, 0.062, 0.03), Vector3(0.0, 0.043, -0.128), 1],    # Kopf
	[Vector3(0.05, 0.04, 0.012), Vector3(0.0, 0.043, -0.148), 2],     # Linse
	[Vector3(0.034, 0.006, 0.05), Vector3(0.0, 0.066, -0.025), 2],    # Anzeige oben
]
const SCANNER_TIP := Vector3(0.0, 0.043, -0.156)    # Linse vorn (Raum des Scanners) – Ursprung des Scanstrahls
const SCANNER_CASE := Color(0.10, 0.11, 0.14)
const SCANNER_METAL := Color(0.55, 0.58, 0.64)
const SCANNER_GLOW := Color(0.3, 0.75, 1.0)          # = scan_laser.LIGHT_COLOR
const SCANNER_GLOW_ENERGY := 2.5
const SCANNER_SCALE := 1.25                          # etwas größer als echt, damit er aus der Vogelperspektive lesbar bleibt
## AUSSERHALB DES BILDES AUS (Integration 2026-10-21, gemessen: 52–55 sichtbare Rigs = ~2000 MeshInstances kosteten im
## Fenster +5,4 ms je Bild – jedes Mesh eines fahrenden Wagens wird je Bild im Culling-Baum des RenderingServers umgehängt,
## auch außerhalb des Bildes; versteckt fällt das weg, die Render-Zeit des Viewports selbst blieb gleich). Je Bild Kugeltest
## Wagenmitte gegen das Kamera-Frustum: Radius CULL_RADIUS (größter Wagen halb diagonal ~3,9 m + Rand gegen Aufploppen).
const CULL_RADIUS := 8.0
## HÖCHSTENS SO VIELE SICHTBARE INSASSEN (Fixer 2026-10-21, Sicherheitsnetz für Staus und große Polizeieinsätze): Sind mehr Rigs
## im Bild, bleiben die Wagen nah an der Kamera besetzt, die fernsten zeigen ihre Insassen nicht (die Rigs bestehen weiter –
## Köpfe, Kegel und Zeugen laufen wie sonst). Gemessen nach dem Zusammenlegen: ~0,04 ms Hauptthread je sichtbarem Rig.
const MAX_SHOWN_RIGS := 48
## Weiter als RANGE vom Kameraauge: versteckt (dort zeigt vehicle_builder ohnehin die opake Karosserie).
## USE_VIS_PARENT (Versuch): visibility_parent je Mesh an „Body“ – false = nur Frustum + Abstand.
static var USE_VIS_PARENT := OS.get_environment("SW2_OCC_VISPARENT") != "0"

var stats := {"ticks": 0, "in_range": 0, "updates": 0, "deferred": 0, "rigs": 0, "pooled": 0, "built": 0, "reused": 0,
	"freed": 0, "build_us": 0, "animated": 0, "anim_us": 0.0, "aiming": 0, "expected": 0}
var _main: Node = null
var _traffic = null
var _drones = null
var _squad = null
var _tick := 0.0
var _flyer_t := 0.0
var _prune_t := 0.0
var _flyers: Array = []
var _cursor := 0
var _state := {}         # instance_id des Fahrzeugknotens (car.node / Drone.node) -> VState
var _hot := {}           # Fahrzeug -> Restzeit (je Bild nachsehen)
var _pending := {}       # Fahrzeug -> true (Bau-Budget erschöpft: nächstes Bild weiter)
var _agent_cars := {}    # Agent instance_id -> zuletzt gesehenes in_vehicle
var _person_keys := {}   # Person instance_id -> [rig-Look (Referenz), Eintrag]
var _crime_sig := ""
var _crime_map := {}     # Wagen -> Fall (street_crime._cases)
var _kind_arrival := -99
var _wired_crews: Object = null
var _humanoids = null    # HumanoidBuilder mit EIGENEM Würfel (der Stadtwürfel bleibt unberührt)
var _mats = null
var _occ_of := {}        # instance_id der Rig-Wurzel -> Occ
var _pool := {}          # Look-Schlüssel -> Array[Occ] (nicht im Baum)
var _pool_order: Array = []   # Occ in Reihenfolge des Ablegens (die ältesten fliegen zuerst)
var _animated: Array = []     # Occ, die je Bild bewegt werden (im Takt bestimmt)
var _viewers: Array = []      # window_viewers – nur bei Änderung neu gebaut
var _viewers_dirty := true
var _clock := 0.0
var _anim_samples := 0
var _anim_sum := 0.0
var _rigged: Array = []        # VState mit Rigs (im Takt aus _sweep) – je Bild gegen das Frustum geprüft
var _idle: Array = []          # Occ mit Rig, die NICHT je Bild bewegt werden (außerhalb des Bildes/weit): Blick im Takt
var _agent_pos := PackedVector3Array()   # lebende Agenten (im Takt), für AGENT_RANGE

static var _inst: Node = null
static var _gaze_t := 0.0      # Spielzeit für die Blicke (gaze_clock) – läuft mit _process (Pause, Zeitlupe wie alles)
static var _arrays_cache := {} # Mesh -> Flächendaten (_part_arrays, _merge_rig)
static var _merged_cache := {} # Schlüssel der Teile -> zusammengelegtes Mesh in Figurenmaß (_merge_rig; Materialien je MeshInstance)
static var _merge_stats := {"built": 0, "shared": 0}
static var _seed_looks := {} # Saat-Text|Rolle -> [Look, Schlüssel]
static var _built_frame := -1
static var _built_n := 0
static var _scanner_mesh: ArrayMesh = null   # Handscanner: ein Mesh mit drei Flächen für alle (_make_scanner)
## Bau-Budget je Bild (Vorgabe BUILDS_PER_FRAME; Tests ohne Bildtakt setzen es hoch)
static var builds_per_frame := BUILDS_PER_FRAME


## Was der Takt je Fahrzeug weiß (einmal angelegt, Schlüssel = Fahrzeugknoten)
class VState:
	var node: Node3D = null       # car.node bzw. Drone.node (Name = Saat)
	var vehicle = null            # Car / Drone
	var holder: Node3D = null     # Elternknoten der Kabine (car.node bzw. Hull) – null: Wagen ohne Kabine
	var cabin: Node3D = null
	var seats: Array = []
	var scale := 1.0
	var sig := "-"
	var seeded: Variant = null    # gedachte Mitfahrer: Array von [Platz, Eintrag], einmal je Wagen gewürfelt
	var occ: Array = []           # je Platz Occ oder null
	var threat := Vector3.INF     # Ziel/Gefahr des Fahrzeugs (aim_arm, alert) ...
	var threat_until := 0.0       # ... bis dahin
	var animate := false          # im Bild und nah: Kopf/Arm je Bild
	var shown := true             # Rigs sichtbar (im Bild, _cull_rigs)
	var rig_n := 0                # Zahl der Rigs (im Takt aus _sweep) – für MAX_SHOWN_RIGS
	var cull_d2 := 0.0            # Abstand² zur Kamera (_cull_rigs, Reihenfolge bei MAX_SHOWN_RIGS)
	var agent_seat := {}          # Agent instance_id -> Platz (bleibt, bis er aussteigt: niemand rückt nach)
	var glass: GeometryInstance3D = null   # „BodyGlass“ (Scheiben: win_down) oder null
	var win := Vector4.ZERO       # win_down, wie zuletzt an „BodyGlass“ geschickt


## Ein Insassen-Rig (Wurzel „Occ_<Platz>“)
class Occ:
	var root: Node3D = null
	var rig := {}
	var upper: Node3D = null      # rig["upper"] / rig["head"], einmal gemerkt (je Bild gebraucht)
	var head: Node3D = null
	var key := ""
	var look := {}
	var meshes: Array = []        # alle MeshInstance3D (visibility_parent, Schatten)
	var s := 1.0                  # Größe / 1,8
	var seat := -1
	var st: VState = null         # wo es sitzt (null im Vorrat)
	var person = null             # echte Figur oder null
	var role := ""
	var faction := ""
	var armed := false
	var uid := 0                  # Versatz der Blickfolge (aus dem Schlüssel)
	var head_yaw := 0.0
	var head_pitch := 0.0
	var twist := 0.0
	var goal_yaw := 0.0
	var goal_pitch := 0.0
	var aim_on := false
	var aim_target := Vector3.INF
	var aim_w := 0.0
	var arm_i := -1               # Arm aus dem Fenster: 0 linker, 1 rechter (Fensterseite), -1 noch nicht gewählt
	var root_id := 0              # instance_id der Wurzel (Eintrag in _occ_of, auch wenn der Knoten schon weg ist)
	var aim_dir := Vector3.ZERO   # aktuelle Armrichtung (Raum des Oberkörpers)
	var aim_frame := -1
	var aim_t := 0.0
	var gun: Node3D = null
	var gun_id := ""
	var tool := ""                # was die Hand gerade hält: TOOL_GUN, TOOL_SCAN oder "" (Arm in Ruhe)
	var scanner: Node3D = null
	var win := 0.0                # eigene Seitenscheibe: 0 oben … 1 unten
	var win_slot := -1            # Kanal in win_down (Reihe × Armseite), -1 = keine Scheibe unten


func _init() -> void:
	name = NODE_NAME


func _enter_tree() -> void:
	_inst = self


func _exit_tree() -> void:
	if _inst == self:
		_inst = null
	# Ringverweise Occ.st <-> VState.occ auflösen (RefCounted im Kreis wird nie frei: „ObjectDB instances leaked at exit“)
	for st: VState in _state.values():
		for o in st.occ:
			if o != null:
				(o as Occ).st = null
				(o as Occ).person = null
		st.occ.clear()
		st.vehicle = null
	for o in _occ_of.values():
		(o as Occ).st = null
	for occ: Occ in _pool_order:
		if occ.root != null and is_instance_valid(occ.root) and not occ.root.is_inside_tree():
			occ.root.queue_free()
	_pool.clear()
	_pool_order.clear()
	_occ_of.clear()
	_state.clear()
	_hot.clear()
	_pending.clear()
	_agent_cars.clear()
	_person_keys.clear()
	_crime_map.clear()
	_flyers.clear()
	_animated.clear()
	_idle.clear()
	_rigged.clear()
	_viewers.clear()
	release()
	# vision.gd hält car_occupants.gd statisch (_occ_script) – freigeben, sonst bleibt das Skript beim Beenden hängen
	var vision: Variant = load("res://scripts/characters/vision.gd") if ResourceLoader.exists("res://scripts/characters/vision.gd") else null
	if vision is Script:
		(vision as Script).call("release")


## Gemeinsamen Vorrat freigeben (Looks aus Saaten, erwartete Looks) – aus _exit_tree.
static func release() -> void:
	_seed_looks.clear()
	_arrays_cache.clear()
	_merged_cache.clear()
	_built_frame = -1
	_built_n = 0
	_scanner_mesh = null
	HumanoidBuilder.clear_expected()


## Der laufende Knoten (oder null: SW2_OCCUPANTS=0, Config.CAR_OCCUPANTS aus).
static func instance() -> Node:
	if _inst != null and is_instance_valid(_inst) and not _inst.is_queued_for_deletion():
		return _inst
	return null


## main.gd ruft das nach dem Aufbau von Verkehr, Polizei und Besatzungen (_setup_car_occupants). Alles über Feldnamen von main.
func setup(main: Node) -> void:
	_main = main
	_traffic = main.get("traffic") if main != null else null
	_drones = main.get("police_drones") if main != null else null
	_squad = main.get("squad") if main != null else null
	if _traffic is Object and (_traffic as Object).has_signal("car_destroying"):
		(_traffic as Object).connect("car_destroying", _on_car_destroying)
	_wire_crews()


## Sofort neu besetzen (statt im Takt): Car, Drone oder Fahrzeugknoten. Außerhalb von RANGE/AGENT_RANGE wartet es auf den Takt.
func refresh(vehicle) -> void:
	var v: Variant = _vehicle_of(vehicle)
	if v != null:
		_update(v, true)


## Saat-Kennung eines gedachten Insassen: Fahrzeugknoten (car.node / Drone.node – NICHT der Rumpf „Hull“) und Platz. Für
## humanoid_builder.build_seeded(parent, Rolle, passenger_seed(node, Platz)): genau die Figur auf dem Sitz.
static func passenger_seed(node: Node, seat: int) -> String:
	return "occ|%d|%s|%d" % [LifeSeed.mix(SALT), String(node.name) if node != null else "", seat]


## Wie viele gedachte Mitfahrer fährt dieser Verkehrswagen (Saat, ohne Rig)? street_crime: eine Ankunft nimmt nur Wagen mit genau
## einem – sonst verschwände beim Aussteigen ein Mitfahrer sichtbar bzw. stiege jemand aus einem leeren Wagen. -1: ohne Kabine.
static func passenger_count(car) -> int:
	if car == null or not (car is Object) or not is_instance_valid(car):
		return -1
	var node: Variant = (car as Object).get("node")
	if not (node is Node3D) or not is_instance_valid(node):
		return -1
	var holder := _holder_of(node as Node3D)
	if holder == null:
		return -1
	var cabin := holder.get_node_or_null("Cabin")
	if cabin == null or not cabin.has_meta(SEATS_META):
		return -1
	return _seed_count(String((car as Object).get("type_name")), String((node as Node).name), (cabin.get_meta(SEATS_META) as Array).size())


## Wrack (destruction._on_car_wrecked, traffic.car_destroying): Rigs weg (nie in den Vorrat – _char legt gleich ein Material auf
## jedes Mesh des Wagens), Kabine aus. Für immer (Meta). root = car.node, Drone.node (mit „Hull“) oder der Rumpf selbst.
static func strip(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var inst := instance()
	for holder: Variant in [root, root.get_node_or_null("Hull")]:
		if not (holder is Node3D):
			continue
		var h := holder as Node3D
		h.set_meta(STRIPPED_META, true)
		for child in h.get_children():
			if String(child.name).begins_with(OCC_PREFIX):
				if inst != null:
					inst.call("_forget_rig", child)
				h.remove_child(child)
				child.queue_free()
		var cabin := h.get_node_or_null("Cabin") as Node3D
		if cabin != null:
			cabin.visible = false


## Das Rig auf diesem Platz (Wurzel „Occ_<Platz>“) oder null (leer, außer Reichweite, Wrack). root = car.node, Drone.node, Hull.
static func seat_rig(root: Node3D, seat: int) -> Node3D:
	var holder := _holder_of(root)
	if holder == null:
		return null
	var node := holder.get_node_or_null(OCC_PREFIX + str(seat)) as Node3D
	return node if node != null and node.has_meta(RIG_META) else null


## ARM AUS DEM FENSTER (Vertrag V4, Nutzer: „arme mit waffen aus dem auto gestreckt“): on = der Insasse auf seat streckt den Arm
## auf seiner Fensterseite mit der Waffe in der Hand nach target (Welt; auf den Fensterbogen begrenzt), Oberkörper lehnt zum
## Fenster, Kopf schaut hin – und alle anderen im Fahrzeug schauen auch dorthin (THREAT_TIME). off = Arm zurück auf das Knie
## (AIM_EXTEND), Waffe weg. Je Bild aufrufen ist billig (der Arm folgt dem Ziel); einmal reicht auch – nah und im Bild führt der
## eigene Takt die Bewegung zu Ende. Ohne Rig (leer, außer Reichweite): nichts, muzzle_point liefert dann die Fensterhalterung.
static func aim_arm(root: Node3D, seat: int, target: Vector3, on: bool) -> void:
	var inst := instance()
	if inst == null:
		return
	inst.call("_aim", root, seat, target, on, TOOL_GUN)


## HANDSCANNER AUS DEM FENSTER (Paket S, Nutzer: „… scannt nicht mehr. sondern der polizist darin nach ermessen“): wie aim_arm –
## Scheibe runter, Arm mit dem Handscanner nach target, Kopf schaut hin –, nur ohne Fahrzeug-Ziel (die anderen Insassen schauen
## nicht mit). Die Waffe hat Vorrang (siehe Kopf). Den Strahl zeichnet der Aufrufer ab scan_point (arm_state.ready = draußen).
static func scan_arm(root: Node3D, seat: int, target: Vector3, on: bool) -> void:
	var inst := instance()
	if inst == null:
		return
	inst.call("_aim", root, seat, target, on, TOOL_SCAN)


## Linse des Handscanners (Welt), solange er draußen ist; sonst wie muzzle_point die Fensterhalterung des Platzes.
static func scan_point(root: Node3D, seat: int) -> Vector3:
	var holder := _holder_of(root)
	if holder == null:
		return root.global_position + Vector3.UP if root != null and is_instance_valid(root) else Vector3.INF
	var occ: Occ = _occ_at(holder, seat)
	if occ != null and occ.scanner != null and is_instance_valid(occ.scanner) and occ.scanner.visible \
			and occ.scanner.is_inside_tree():
		return occ.scanner.to_global(SCANNER_TIP)
	return holder.to_global(_mount_local(holder, seat))


## Stand des Arms auf seat: {tool ("gun"/"scan"/""), arm (0 innen … 1 ganz draußen), window (eigene Scheibe 0 oben … 1 unten),
## ready (Arm ganz draußen, Gerät sichtbar)} – {} ohne Rig.
static func arm_state(root: Node3D, seat: int) -> Dictionary:
	var holder := _holder_of(root)
	var occ: Occ = _occ_at(holder, seat) if holder != null else null
	if occ == null:
		return {}
	var prop: Node3D = occ.scanner if occ.tool == TOOL_SCAN else occ.gun
	return {"tool": occ.tool, "arm": occ.aim_w, "window": occ.win, "ready": occ.aim_w >= 1.0 and prop != null \
		and is_instance_valid(prop) and prop.visible}


## win_down des Fahrzeugs (je Kanal 0 oben … 1 unten, wie zuletzt an „BodyGlass“ geschickt) – Vector4.ZERO ohne Zustand.
static func window_down(root: Node3D) -> Vector4:
	var inst := instance()
	var holder := _holder_of(root)
	if inst == null or holder == null:
		return Vector4.ZERO
	var st: VState = inst.call("_state_of_holder", holder)
	return st.win if st != null else Vector4.ZERO


static func _occ_at(holder: Node3D, seat: int) -> Occ:
	var inst := instance()
	if inst == null or holder == null:
		return null
	var node := holder.get_node_or_null(OCC_PREFIX + str(seat)) as Node3D
	if node == null:
		return null
	return inst.get("_occ_of").get(node.get_instance_id())


## Mündung der Waffe in der Hand (Welt), solange der Arm draußen ist; sonst die Fensterhalterung des Platzes (Schulterhöhe, eine
## Armlänge vor der Seitenscheibe) und ohne Kabine die Wagenmitte in Kopfhöhe.
static func muzzle_point(root: Node3D, seat: int) -> Vector3:
	var holder := _holder_of(root)
	if holder == null:
		return root.global_position + Vector3.UP if root != null and is_instance_valid(root) else Vector3.INF
	var inst := instance()
	var node := holder.get_node_or_null(OCC_PREFIX + str(seat)) as Node3D
	if inst != null and node != null:
		var occ: Occ = inst.get("_occ_of").get(node.get_instance_id())
		if occ != null and occ.gun != null and is_instance_valid(occ.gun) and occ.gun.visible and occ.gun.is_inside_tree():
			var muzzle := float(WeaponStats.of(occ.gun_id).get("muzzle", 0.31))
			return occ.gun.to_global(Vector3(0.0, 0.06, -muzzle) * WeaponModel.MODEL_SCALE)
	return holder.to_global(_mount_local(holder, seat))


## Augen am Fenster (Vertrag V6/mission_runner: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): je Rig im Wagen
## {head (Kopf-Knoten: Ursprung und Richtung des Kegels), seat, vehicle (Car/Drone), root (Halter: car.node bzw. Hull), role,
## faction, person (echte Figur oder null), armed}. Alle Sitze der Kabine sind Fensterplätze (Bulli: nur die zwei vorn – der
## Kasten hat keine). Nur Wagen in RANGE haben Rigs. Die Liste wird nur bei Änderung neu gebaut (nicht verändern).
static func window_viewers() -> Array:
	var inst := instance()
	if inst == null:
		return []
	return inst.call("_viewer_list")


## Gefahr/Ziel des Fahrzeugs: Alle Insassen schauen seconds lang zu point (Schüsse, Explosion, Fahndungsziel).
static func alert(root: Node3D, point: Vector3, seconds := THREAT_TIME) -> void:
	var inst := instance()
	if inst == null or not point.is_finite():
		return
	inst.call("_alert", root, point, seconds)


## Look des Insassen auf seat (Dictionary wie rig["look"]) oder {} – für Kopplungen beim Aussteigen.
static func seat_look(root: Node3D, seat: int) -> Dictionary:
	var inst := instance()
	var node := seat_rig(root, seat)
	if inst == null or node == null:
		return {}
	var occ: Occ = inst.get("_occ_of").get(node.get_instance_id())
	return occ.look if occ != null else {}


## Alter Name aus dem Glas-Plan (G4): Fensterwaffe ein/aus ohne Ziel – der Arm zeigt dann schräg nach vorn aus dem Fenster.
static func gunner(root: Node3D, seat: int, on: bool) -> void:
	var holder := _holder_of(root)
	if holder == null:
		return
	aim_arm(root, seat, holder.to_global(_mount_local(holder, seat) + Vector3(0.0, -0.3, -6.0)), on)


## AUGEN OHNE RIG (Fixer 2026-10-21, für vehicle_guns.crew_sees): Wo sitzen und wohin schauen die ersten crew Insassen eines
## Fahrzeugs (Plätze 0 … crew−1, höchstens so viele, wie die Kabine Fensterplätze hat – Bulli: zwei), wenn es (noch) kein Rig
## gibt? Dieselbe Regel wie mit Rig: Kopf über dem Sitz, Blick idle_gaze (bzw. zum Ziel des Fahrzeugs, solange es eins hat).
## [{eye: Welt, dir: waagerecht Länge 1, seat, root: Halter der Kabine}] – [] ohne Kabine (dann gilt beim Aufrufer der alte Weg).
static func virtual_eyes(root: Node3D, crew: int) -> Array:
	var out: Array = []
	var holder := _holder_of(root)
	if holder == null or crew <= 0 or not holder.is_inside_tree():
		return out
	var cabin := holder.get_node_or_null("Cabin")
	if cabin == null or not cabin.has_meta(SEATS_META):
		return out
	var seats: Array = cabin.get_meta(SEATS_META)
	var scale := float(cabin.get_meta(SEAT_SCALE_META)) if cabin.has_meta(SEAT_SCALE_META) else 1.0
	var xf := holder.global_transform
	var t := gaze_clock()
	var st: VState = null
	var inst := instance()
	if inst != null:
		st = inst.call("_state_of_holder", holder)
	var threat := Vector3.INF
	if st != null and st.threat.is_finite() and float(inst.get("_clock")) < st.threat_until:
		threat = st.threat
	var uid_node: Node = root   # wie _attach: der Fahrzeugknoten (beim Rumpf „Hull“ der Drone-Knoten darüber)
	if root == holder and String(root.name) == "Hull" and root.get_parent() != null:
		uid_node = root.get_parent()
	for seat in mini(crew, seats.size()):
		var at: Vector3 = seats[seat]
		var eye := xf * (at + Vector3(0.0, (HumanoidBuilder.HEAD_Y - HumanoidBuilder.HIP_Y) * scale, 0.0))
		var yaw := 0.0
		if threat.is_finite():
			var local := xf.affine_inverse() * threat - at
			yaw = clampf(atan2(-local.x, -local.z), -(HEAD_YAW_MAX + TWIST_MAX), HEAD_YAW_MAX + TWIST_MAX)
		else:
			yaw = idle_gaze(gaze_uid(uid_node, seat), _window_of(at.x), t).x
		var d := xf.basis * Vector3(-sin(yaw), 0.0, -cos(yaw))
		d.y = 0.0
		if d.length_squared() < 0.000001:
			continue
		out.append({"eye": eye, "dir": d.normalized(), "seat": seat, "root": holder})
	return out


## Blick eines Insassen ohne Ziel: Vector2(Gierwinkel gegen die Sitzrichtung – POSITIV nach links –, Neigung) zur Zeit t
## (gaze_clock). window = Seite seines Fensters (+1 links, −1 rechts, _window_of). Feste Abschnitte LOOK_SLOT, versetzt je
## Insasse; mit LOOK_HOLD gilt der Blick des Abschnitts davor weiter. Rein aus Ganzzahlen gerechnet (kein Würfel).
static func idle_gaze(uid: int, window: float, t: float) -> Vector2:
	var slot := floori((t + _noise(uid, 11) * LOOK_SLOT * 3.0) / LOOK_SLOT)
	for _k in 2:
		if _noise(uid, slot * 4 + 3) < LOOK_HOLD:
			slot -= 1
		else:
			break
	var r1 := _noise(uid, slot * 4)
	var r2 := _noise(uid, slot * 4 + 1)
	var r3 := _noise(uid, slot * 4 + 2)
	var yaw := 0.0
	if r1 < 0.3:
		yaw = window * lerpf(0.75, 1.25, r2)        # aus dem eigenen Fenster
	elif r1 < 0.5:
		yaw = (r2 - 0.5) * 0.3                      # nach vorn
	else:
		yaw = (r2 * 2.0 - 1.0) * 1.0
	return Vector2(yaw, lerpf(-0.12, 0.1, r3))


## Kennung der Blickfolge: Fahrzeugknoten (car.node / Drone.node, wie passenger_seed) und Platz – nicht der Look: Wer auf dem
## Platz sitzt, schaut, wohin der Platz schaut (so stimmen Rig und virtual_eyes überein).
static func gaze_uid(node: Node, seat: int) -> int:
	return absi(hash("%s|%d" % [String(node.name) if node != null else "", seat])) % 100003


## Spielzeit der Blicke: läuft mit dem Knoten (Pause, Zeitlupe); ohne Knoten (Insassen aus) die Uhr des Programms.
static func gaze_clock() -> float:
	return _gaze_t if instance() != null else Time.get_ticks_msec() / 1000.0


## Fensterseite eines Sitzes (x im Wagenraum): +1 links, −1 rechts (Gierwinkel positiv = nach links).
static func _window_of(seat_x: float) -> float:
	return 1.0 if seat_x < 0.0 else -1.0


## KOPPLUNG BEIM AUSSTEIGEN (Fixer 2026-10-21, statt der globalen Liste aus crew_deployed): Look des gedachten Beamten auf seat
## dieses Fahrzeugs (node = car.node / Drone.node) – police_crews legt ihn unmittelbar vor DEM Bau ab, der ihn tragen soll
## (HumanoidBuilder.expect_look -> spawn_unit -> clear_expected). {} ohne Knoten.
static func leaver_look(node: Node, seat: int) -> Dictionary:
	if node == null or not is_instance_valid(node) or seat < 0:
		return {}
	return _imagined_entry(Config.ROLE_POLICE, passenger_seed(node, seat))[0]


## Für police_crews: den Look von seat für GENAU den nächsten Bau ablegen (expect_leaver) und danach jeden Rest verwerfen
## (clear_leaver) – baut spawn_unit keinen neuen Körper (Vorrat der Menge), trägt ihn so auch kein Fremder.
static func expect_leaver(node: Node, seat: int) -> void:
	HumanoidBuilder.clear_expected()
	var look := leaver_look(node, seat)
	if not look.is_empty():
		HumanoidBuilder.expect_look(look)


static func clear_leaver() -> void:
	HumanoidBuilder.clear_expected()


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	_clock += delta
	_gaze_t += delta
	_watch(delta)
	_animate(delta)
	_cull_rigs()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	_run_tick()


func _run_tick() -> void:
	stats["ticks"] = int(stats["ticks"]) + 1
	var now := Time.get_ticks_msec() / 1000.0
	if now - _flyer_t >= FLYER_SCAN:
		_flyer_t = now
		_collect_flyers()
	if now - _prune_t >= PRUNE_TIME:
		_prune_t = now
		_prune()
	if _wired_crews == null or not is_instance_valid(_wired_crews):
		_wire_crews()
	_collect_agents()
	var eye := _eye()
	var list: Array = []
	var seen := {}
	if _traffic != null and is_instance_valid(_traffic):
		var awake: Variant = _traffic.get("awake")
		if awake is Array:
			for car in awake:
				_consider(car, eye, list, seen)
		for car in _flyers:
			_consider(car, eye, list, seen)
	if _drones != null and is_instance_valid(_drones):
		var drones: Variant = _drones.get("drones")
		if drones is Array:
			for d in drones:
				_consider(d, eye, list, seen)
	stats["in_range"] = list.size()
	if not list.is_empty():
		var n := mini(list.size(), PER_TICK)
		_cursor = _cursor % list.size()
		for k in n:
			_update(list[(_cursor + k) % list.size()], false)
		_cursor += n
	_sweep(eye)
	_tick_idle()


## Lebende Agenten für AGENT_RANGE (im Takt).
func _collect_agents() -> void:
	_agent_pos.clear()
	if _squad == null or not is_instance_valid(_squad):
		return
	var agents: Variant = Squads.all_agents()
	if not (agents is Array):
		return
	for a in agents:
		if is_instance_valid(a) and a is Node3D and not _flag(a, "is_dead"):
			_agent_pos.append((a as Node3D).global_position)


## Nah genug für ein Rig: in r_eye um das Kameraauge oder in r_agent um einen lebenden Agenten.
func _in_reach(pos: Vector3, eye: Vector3, r_eye: float, r_agent: float) -> bool:
	if not eye.is_finite() or pos.distance_squared_to(eye) <= r_eye * r_eye:
		return true
	var r2 := r_agent * r_agent
	for a: Vector3 in _agent_pos:
		if pos.distance_squared_to(a) <= r2:
			return true
	return false


## Fahrzeug in den Takt aufnehmen, wenn sein Knoten sichtbar ist (nicht ruhend) und es nah genug am Kameraauge bzw. an einem
## Agenten steht.
func _consider(v, eye: Vector3, list: Array, seen: Dictionary) -> void:
	if not is_instance_valid(v) or not (v is Object):
		return
	var node: Variant = (v as Object).get("node")
	if not is_instance_valid(node) or not (node is Node3D):
		return
	var n := node as Node3D
	var id := n.get_instance_id()
	if seen.has(id) or not n.is_inside_tree() or not n.is_visible_in_tree():
		return
	seen[id] = true
	if not _in_reach(n.global_position, eye, RANGE, AGENT_RANGE):
		return
	list.append(v)


## Rigs an Wagen, die weit weg, ruhend oder verschwunden sind, in den Vorrat; Liste der je Bild bewegten Insassen neu (die übrigen
## schauen sich im Takt um: _idle, _tick_idle).
func _sweep(eye: Vector3) -> void:
	_animated.clear()
	_idle.clear()
	_rigged.clear()
	# Die Spielkamera sitzt im SubViewport (pixel_viewport.gd) – get_viewport() dieses Knotens ist der Wurzel-Viewport ohne 3D
	var cam := _camera()
	var n_rigs := 0
	var n_aim := 0
	for id in _state.keys():
		var st: VState = _state[id]
		var has_rig := false
		for o in st.occ:
			if o != null:
				has_rig = true
				break
		if not has_rig:
			continue
		var gone := st.node == null or not is_instance_valid(st.node) or st.holder == null or not is_instance_valid(st.holder) \
			or st.holder.has_meta(STRIPPED_META)
		if not gone and (not st.node.is_inside_tree() or not st.node.is_visible_in_tree()):
			gone = true
		var pos := Vector3.ZERO if gone else st.node.global_position
		if not gone and not _in_reach(pos, eye, RANGE_FREE, AGENT_RANGE_FREE):
			gone = true
		if gone:
			_empty_state(st)
			continue
		var d2 := pos.distance_squared_to(eye) if eye.is_finite() else 0.0
		st.animate = d2 <= ANIM_RANGE * ANIM_RANGE and (cam == null or d2 < 225.0 or cam.is_position_in_frustum(pos))
		_rigged.append(st)
		st.rig_n = 0
		for o in st.occ:
			if o == null:
				continue
			n_rigs += 1
			st.rig_n += 1
			var occ: Occ = o
			if occ.aim_on or occ.aim_w > 0.0:
				n_aim += 1
			if st.animate:
				_animated.append(occ)
			else:
				_idle.append(occ)
	stats["rigs"] = n_rigs
	stats["pooled"] = _pool_order.size()
	stats["animated"] = _animated.size()
	stats["aiming"] = n_aim


## Je Bild: Agenten steigen ein/aus, Besatzungen nach dem Aussteigen, Fälle der Straßenkriminalität, zurückgestellte Wagen.
func _watch(delta: float) -> void:
	if _squad != null and is_instance_valid(_squad):
		var agents: Variant = Squads.all_agents()
		if agents is Array:
			for agent in agents:
				if not is_instance_valid(agent):
					continue
				var id: int = (agent as Object).get_instance_id()
				var now: Variant = (agent as Object).get("in_vehicle")
				var was: Variant = _agent_cars.get(id)
				if now != was:
					_agent_cars[id] = now
					if was != null:
						_update(was, true)
					if now != null:
						_update(now, true)
	_watch_crime()
	if not _hot.is_empty():
		for v in _hot.keys():
			var left := float(_hot[v]) - delta
			if left <= 0.0:
				_hot.erase(v)
			else:
				_hot[v] = left
			_update(v, true)
	if not _pending.is_empty():
		for v in _pending.keys():
			_pending.erase(v)
			_update(v, true)


## Fälle der Straßenkriminalität (street_crime, nur gelesen): Ändert sich Wagen, Art, Phase, Figur oder gemerkter Aussteiger eines
## Falls, werden die betroffenen Wagen sofort neu besetzt (Einsteigen, Aussteigen, Ankunft).
func _watch_crime() -> void:
	var crime: Variant = _main.get("street_crime") if _main != null and is_instance_valid(_main) else null
	if not is_instance_valid(crime) or not (crime is Object):
		if not _crime_map.is_empty():
			_crime_map.clear()
			_crime_sig = ""
		return
	if _kind_arrival == -99 and (crime as Object).get_script() != null:
		_kind_arrival = int(((crime as Object).get_script() as Script).get_script_constant_map().get("KIND_ARRIVAL", -98))
	var cases: Variant = (crime as Object).get("_cases")
	if not (cases is Array):
		return
	var parts := PackedStringArray()
	for c in cases:
		if not (c is Dictionary):
			continue
		var car: Variant = (c as Dictionary).get("car")
		var who: Variant = (c as Dictionary).get("who")
		var rider: Variant = (c as Dictionary).get("rider")
		parts.append("%d/%d/%d/%d/%d" % [(car as Object).get_instance_id() if car is Object else 0, int((c as Dictionary).get("kind", -1)),
			int((c as Dictionary).get("phase", -1)), (who as Object).get_instance_id() if is_instance_valid(who) else 0,
			(rider as Object).get_instance_id() if is_instance_valid(rider) else 0])
	var sig := ",".join(parts)
	if sig == _crime_sig:
		return
	_crime_sig = sig
	var old := _crime_map
	_crime_map = {}
	for c in cases:
		if c is Dictionary and (c as Dictionary).get("car") != null:
			_crime_map[(c as Dictionary)["car"]] = c
	for car in old:
		if not _crime_map.has(car):
			_update(car, true)
	for car in _crime_map:
		_update(car, true)


func _wire_crews() -> void:
	var crews := _crews_node()
	if crews == null or crews == _wired_crews:
		return
	_wired_crews = crews
	if crews.has_signal("crew_boarded") and not crews.is_connected("crew_boarded", _on_crew_boarded):
		crews.connect("crew_boarded", _on_crew_boarded)
	if crews.has_signal("crew_deployed") and not crews.is_connected("crew_deployed", _on_crew_deployed):
		crews.connect("crew_deployed", _on_crew_deployed)


func _on_crew_boarded(vehicle) -> void:
	_update(vehicle, true)


## Ausgestiegen: Die Figuren erscheinen nacheinander an der Tür (police_crews: DOOR_TIME) – bis dahin sitzen sie noch. HOT_TIME je
## Bild nachsehen, dann verschwindet jedes Rig in dem Bild, in dem seine Figur draußen steht. Den Look des Neugebauten holt
## police_crews selbst (leaver_look, siehe Kopf).
func _on_crew_deployed(vehicle, _n: int) -> void:
	if vehicle == null:
		return
	_hot[vehicle] = HOT_TIME
	_update(vehicle, true)


func _on_car_destroying(car) -> void:
	if is_instance_valid(car) and car is Object:
		var node: Variant = (car as Object).get("node")
		if is_instance_valid(node) and node is Node:
			strip(node as Node)
	_hot.erase(car)
	_pending.erase(car)


func _collect_flyers() -> void:
	_flyers.clear()
	if _traffic == null or not is_instance_valid(_traffic):
		return
	var cars: Variant = _traffic.get("cars")
	if not (cars is Array):
		return
	for car in cars:
		if car is Object and bool((car as Object).get("flyer")):
			_flyers.append(car)


func _prune() -> void:
	for id in _state.keys():
		var st: VState = _state[id]
		if st.node == null or not is_instance_valid(st.node):
			_empty_state(st)
			_state.erase(id)
	for id in _person_keys.keys():
		if instance_from_id(int(id)) == null:
			_person_keys.erase(id)
	for v in _hot.keys():
		if _node_of(v) == null:
			_hot.erase(v)
	if _seed_looks.size() > 4096:
		_seed_looks.clear()


# ==============================================================================
#  BESETZEN
# ==============================================================================

## Wunschbesetzung ausrechnen und, wenn sie sich geändert hat, die Rigs schalten. check_range: nur im Umkreis RANGE (sonst
## wartet das Fahrzeug auf den Takt – die Kabine ist dort ohnehin aus).
func _update(v, check_range: bool) -> void:
	var node := _node_of(v)
	if node == null:
		return
	if check_range:
		if not node.is_inside_tree() or not node.is_visible_in_tree():
			return
		if not _in_reach(node.global_position, _eye(), RANGE, AGENT_RANGE):
			return
	var st := _state_of(node)
	if st.holder == null or st.holder.has_meta(STRIPPED_META):
		return
	st.vehicle = v if not (v is Node) else st.vehicle
	var want := _wanted(v, st)
	var parts := PackedStringArray()
	for i in want.size():
		parts.append("" if want[i] == null else String((want[i] as Array)[1]))
	var sig := ";".join(parts)
	if sig == st.sig:
		_sync_persons(st, want)
		return
	if not _apply(st, want):
		_pending[v] = true
		stats["deferred"] = int(stats["deferred"]) + 1
		return
	st.sig = sig
	stats["updates"] = int(stats["updates"]) + 1


## Je Platz null (leer) oder [Look, Schlüssel, echte Figur oder null, Rolle] – Regeln siehe Kopf.
func _wanted(v, st: VState) -> Array:
	var n_seats := st.seats.size()
	var out: Array = []
	out.resize(n_seats)
	var obj := v as Object
	# 1. Agenten: Platz beim Einsteigen nach der Reihenfolge (AGENT_SEATS[i] – die Tür, an die vehicle_control ihn schickte),
	#    danach fest: Steigt einer aus, bleiben die anderen sitzen, wo sie sitzen
	var occ: Variant = obj.get("occupants")
	if occ is Array and not (occ as Array).is_empty():
		var list: Array = occ
		var used := {}      # Platz -> true
		var seated := {}    # Agent-ID -> true (hat seinen Platz schon)
		for p in list:
			if not is_instance_valid(p):
				continue
			var id: int = (p as Object).get_instance_id()
			var seat := int(st.agent_seat.get(id, -1))
			if seat >= 0 and seat < n_seats and not used.has(seat):
				used[seat] = true
				seated[id] = true
				if not _flag(p, "is_dead"):
					out[seat] = _person_entry(p)
		for i in list.size():
			var p: Variant = list[i]
			if not is_instance_valid(p) or seated.has((p as Object).get_instance_id()):
				continue
			var seat := -1
			for k in AGENT_SEATS.size():   # erst der Platz seiner Reihenfolge, dann der nächste freie
				var cand: int = AGENT_SEATS[(mini(i, AGENT_SEATS.size() - 1) + k) % AGENT_SEATS.size()]
				if cand < n_seats and not used.has(cand):
					seat = cand
					break
			if seat < 0:
				continue
			st.agent_seat[(p as Object).get_instance_id()] = seat
			used[seat] = true
			if not _flag(p, "is_dead"):
				out[seat] = _person_entry(p)
		var present := {}
		for p in list:
			if is_instance_valid(p):
				present[(p as Object).get_instance_id()] = true
		for id in st.agent_seat.keys():
			if not present.has(id):
				st.agent_seat.erase(id)
		return out
	if not st.agent_seat.is_empty():
		st.agent_seat.clear()
	# 2. Polizei-Besatzung
	var kind := _police_kind(obj)
	if kind != "":
		var n := _crew_count(obj, kind)
		var real := _crew_bodies(obj)   # wieder eingestiegene Beamte: steigen als Nächste aus (oberste Plätze)
		for seat in mini(n, n_seats):
			var k := real.size() - (n - seat)   # Platz n−1 = real.back(), n−2 = davor …
			if k >= 0 and k < real.size() and is_instance_valid(real[k]):
				out[seat] = _person_entry(real[k])
			else:
				out[seat] = _imagined_entry(Config.ROLE_POLICE, passenger_seed(st.node, seat))
		return out
	# 3. Straßenkriminalität
	var c: Variant = _crime_map.get(v)
	var crime: Variant = _main.get("street_crime") if _main != null and is_instance_valid(_main) else null
	if c is Dictionary and is_instance_valid(crime) and crime is Object and (crime as Object).has_method("riders_of"):
		var riders: Variant = (crime as Object).call("riders_of", v)
		if riders is Array and not (riders as Array).is_empty():
			var arrival := int((c as Dictionary).get("kind", -1)) == _kind_arrival
			var seeded := _seeded(obj, st) if arrival else []
			var k := 0
			for r in riders:
				# Ankunft: auf dem Platz des gedachten Mitfahrers (kein Platzwechsel, wenn der Fall beginnt)
				var seat: int = int((seeded[k] as Array)[0]) if k < seeded.size() else int(SEAT_ORDER[mini(k, SEAT_ORDER.size() - 1)])
				if seat < n_seats and out[seat] == null:
					if is_instance_valid(r) and r is Node:
						out[seat] = _person_entry(r)
					elif r is String:
						out[seat] = (seeded[k] as Array)[1] if k < seeded.size() else _imagined_entry(String(r), passenger_seed(st.node, seat))
				k += 1
			return out
	elif c is Dictionary:
		# street_crime ohne riders_of (älterer Stand): Dieb/Halter auf Platz 0
		var who: Variant = (c as Dictionary).get("who")
		if is_instance_valid(who) and (who as Object).get("in_vehicle") == v:
			if n_seats > 0:
				out[0] = _person_entry(who)
			return out
	# 4. Leer: abgestellt, Flugwagen ohne Agenten, Dienste ohne Fahrgäste
	if _flag(obj, "parked") or _flag(obj, "park_on_arrive") or _flag(obj, "at_curb") or _flag(obj, "flyer"):
		return out
	if String(obj.get("type_name")) in NO_PASSENGER_TYPES:
		return out
	# 5. Fließender Verkehr
	for e: Array in _seeded(obj, st):
		out[int(e[0])] = e[1]
	return out


## Gedachte Mitfahrer eines Wagens im fließenden Verkehr (einmal gewürfelt, Saat = Knotenname): [[Platz, Eintrag], …].
func _seeded(car: Object, st: VState) -> Array:
	if st.seeded is Array:
		return st.seeded
	var out: Array = []
	var type_name := String(car.get("type_name"))
	var count := _seed_count(type_name, String(st.node.name), st.seats.size())
	var order: Array = TAXI_ORDER if type_name == "taxi" else SEAT_ORDER
	var role := Config.ROLE_DOCTOR if type_name == "ambulance" else Config.ROLE_CIVILIAN
	for seat: int in order:
		if out.size() >= count:
			break
		if seat < st.seats.size():
			out.append([seat, _imagined_entry(role, passenger_seed(st.node, seat))])
	st.seeded = out
	return out


## Zahl der gedachten Mitfahrer (Saat = Knotenname, SHARE je Typ, gekürzt auf die Sitze). Dieselbe Rechnung für _seeded und
## passenger_count.
static func _seed_count(type_name: String, node_name: String, n_seats: int) -> int:
	if type_name in NO_PASSENGER_TYPES:
		return 0
	var rng := LifeSeed.rng([SALT, node_name])
	var share: Array = SHARE.get(type_name, SHARE_DEFAULT)
	var roll := rng.randf() * 100.0
	var count := 0
	for k in share.size():
		roll -= float(share[k])
		count = k
		if roll < 0.0:
			break
	var order: Array = TAXI_ORDER if type_name == "taxi" else SEAT_ORDER
	var room := 0
	for seat: int in order:
		if seat < n_seats:
			room += 1
	return mini(count, room)


## Echte Figur: der Look ihres Rigs (Klon: der getragene Körper). Je Figur gemerkt, solange der Rig-Look derselbe ist.
func _person_entry(p) -> Array:
	var obj := p as Object
	var rig: Variant = obj.get("rig")
	var base: Variant = (rig as Dictionary).get("look") if rig is Dictionary else null
	var id := obj.get_instance_id()
	var cached: Variant = _person_keys.get(id)
	if cached is Array and is_same((cached as Array)[0], base):
		var e: Array = (cached as Array)[1]
		return e
	var role := _role_of(obj)
	var look: Dictionary
	if base is Dictionary and not (base as Dictionary).is_empty():
		look = base
	else:
		look = HumanoidBuilder.roll_look(role, "occupant|" + role)   # Figur ohne Look-Angaben: Rollenbild
	var entry := [look, _look_key(look), p, role]
	_person_keys[id] = [base, entry]
	return entry


## Gedachter Insasse: Look aus der Saat (= build_seeded mit derselben Kennung), je Saat einmal gewürfelt.
static func _imagined_entry(role: String, seed_text: String) -> Array:
	var key := seed_text + "|" + role
	var cached: Variant = _seed_looks.get(key)
	if cached is Array:
		return cached
	var look := HumanoidBuilder.roll_look(role, seed_text)
	var entry := [look, _look_key(look), null, role]
	_seed_looks[key] = entry
	return entry


## Besatzung im Fahrzeug: police_crews.crew_inside + wer schon an der Tür wartet (Warteschlange, Figur noch nicht da). Ohne
## PoliceCrews (SW2_CREWS=0): Flugstreife Drone.crew, Streife 1 und Bulli 2, solange sie nicht abgestellt sind.
func _crew_count(v: Object, kind: String) -> int:
	if puppet:
		return 0   # Multiplayer Stufe 2: Besatzungen rechnet beim Mitspieler niemand (police_crews aus) – Polizeiwagen bleiben leer
	var crews := _crews_node()
	if crews != null and crews.has_method("crew_inside"):
		var n := int(crews.call("crew_inside", v))
		var queue: Variant = crews.get("_queue")
		if queue is Array:
			for m in queue:
				if m is Object and (m as Object).get("vehicle") == v:
					n += 1
		return n
	if kind == "flyer":
		var c: Variant = v.get("crew")
		return maxi(int(c), 1) if (c is int or c is float) else 1
	if _flag(v, "parked"):
		return 0
	return 2 if kind == "van" else 1


## Versteckte Körper der Besatzung (police_crews: wieder eingestiegene Beamte, Crew.pool) – die nächsten Aussteiger. [] ohne.
func _crew_bodies(v: Object) -> Array:
	var crews := _crews_node()
	if crews == null:
		return []
	var all: Variant = crews.get("_crews")
	if not (all is Dictionary):
		return []
	var crew: Variant = (all as Dictionary).get(v)
	if not (crew is Object):
		return []
	var pool: Variant = (crew as Object).get("pool")
	return pool if pool is Array else []


func _crews_node() -> Node:
	var c: Variant = _main.get("police_crews") if _main != null and is_instance_valid(_main) else null
	if is_instance_valid(c) and c is Node and (c as Node).is_inside_tree() and not (c as Node).is_queued_for_deletion():
		return c as Node
	return null


## Rigs schalten: belegte Plätze mit passendem Rig bleiben, freie gehen in den Vorrat, neue kommen aus dem Vorrat oder werden
## gebaut (Budget BUILDS_PER_FRAME). false = noch nicht alles da (nächstes Bild weiter).
func _apply(st: VState, want: Array) -> bool:
	if st.occ.size() != want.size():
		var old := st.occ
		st.occ = []
		st.occ.resize(want.size())
		for i in mini(old.size(), want.size()):
			st.occ[i] = old[i]
		for i in range(want.size(), old.size()):
			if old[i] != null:
				_to_pool(old[i])
	var complete := true
	for i in want.size():
		var cur: Occ = st.occ[i]
		var e: Variant = want[i]
		if e == null:
			if cur != null:
				_to_pool(cur)
				st.occ[i] = null
			continue
		var entry: Array = e
		if cur != null and cur.key == String(entry[1]):
			_set_person(cur, entry)
			continue
		if cur != null:
			_to_pool(cur)
			st.occ[i] = null
		var occ := _acquire(entry)
		if occ == null:
			complete = false
			continue
		_attach(occ, st, i)
		_set_person(occ, entry)
	return complete


## Gleicher Look, andere Figur (Vorrat einer Besatzung, Agent im selben Körper): nur die Angaben umhängen.
func _sync_persons(st: VState, want: Array) -> void:
	for i in mini(want.size(), st.occ.size()):
		if want[i] != null and st.occ[i] != null:
			_set_person(st.occ[i], want[i])


func _set_person(occ: Occ, entry: Array) -> void:
	var p: Variant = entry[2] if entry.size() > 2 else null
	var role := String(entry[3]) if entry.size() > 3 else String(occ.look.get("role", ""))
	var person: Variant = p if is_instance_valid(p) else null
	if is_same(occ.person, person) and occ.role == role:
		return
	occ.person = person
	occ.role = role
	occ.faction = _faction_of(person, role)
	occ.armed = _armed_of(person, role)
	_viewers_dirty = true


## Rig zum Look: aus dem Vorrat (gleicher Schlüssel) oder neu gebaut – null, wenn das Bau-Budget dieses Bilds erschöpft ist.
func _acquire(entry: Array) -> Occ:
	var key := String(entry[1])
	var list: Variant = _pool.get(key)
	if list is Array and not (list as Array).is_empty():
		var occ: Occ = (list as Array).pop_back()
		if (list as Array).is_empty():
			_pool.erase(key)
		_pool_order.erase(occ)
		if occ.root != null and is_instance_valid(occ.root):
			stats["reused"] = int(stats["reused"]) + 1
			return occ
	var frame := Engine.get_process_frames()
	if frame != _built_frame:
		_built_frame = frame
		_built_n = 0
	if _built_n >= builds_per_frame:
		return null
	_built_n += 1
	var t0 := Time.get_ticks_usec()
	var occ := _build_occ(entry[0], key)
	stats["build_us"] = int(stats["build_us"]) + (Time.get_ticks_usec() - t0)
	stats["built"] = int(stats["built"]) + 1
	return occ


## Neues Rig aus dem Look (humanoid_builder.build_from_look – dieselbe Figur wie draußen), sitzend gestellt, ohne Schatten.
func _build_occ(look: Dictionary, key: String) -> Occ:
	var occ := Occ.new()
	var root := Node3D.new()
	root.set_meta(RIG_META, true)
	var rig: Dictionary = _builder().build_from_look(root, look)
	var s := float(look.get("height", 1.8)) / 1.8
	HumanoidBuilder.pose_seated(rig, s)
	occ.root = root
	occ.rig = rig
	occ.upper = rig.get("upper") as Node3D
	occ.head = rig.get("head") as Node3D
	occ.look = look
	occ.key = key
	occ.s = s
	occ.root_id = root.get_instance_id()
	_merge_rig(root, rig, s)
	_collect_meshes(root, occ.meshes)
	for mi: MeshInstance3D in occ.meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return occ


## WENIGE MESHES JE RIG (Fixer 2026-10-21; Integration gemessen: ~0,1 ms Hauptthread je sichtbarem Rig, ~22 Einzelteile, die mit
## dem fahrenden Wagen jedes Bild umgehängt werden). Nach pose_seated bewegen sich nur noch Oberkörper, Kopf, Oberarme und
## Unterarme – alles Starre darunter wird je Gelenk zu EINEM MeshInstance3D (eine Fläche je Teil, Eckpunkte in den Raum des
## Gelenks gerechnet, Normalen mit der inversen Transponierten). Unsichtbares (Unterschenkel samt Schuhen, Handy) fliegt ganz
## raus. Einzeln bleiben: Shader-Materialien (Haar und Gesicht rechnen im OBJEKTRAUM ihres Meshes), Teile mit Kindern, gespiegelte
## Teile und Meshes, deren Daten nur von der Grafikkarte zu lesen wären (surface_get_arrays: 11–16 ms je Teil, dissolve_fx) –
## gelesen wird nur aus figure_meshes.arrays_of und PrimitiveMesh.get_mesh_arrays (CPU).
func _merge_rig(root: Node3D, rig: Dictionary, s: float) -> void:
	# Unsichtbares weg (sitzend nie zu sehen): Knie mit Unterschenkel und Schuh, Handy
	for k in rig.get("knees", []):
		if is_instance_valid(k) and k is Node3D and not (k as Node3D).visible and (k as Node3D).get_parent() != null:
			(k as Node3D).get_parent().remove_child(k)
			(k as Node3D).free()
	rig["knees"] = []
	rig["feet"] = []
	var phone: Variant = rig.get("phone")
	if is_instance_valid(phone) and phone is Node3D and (phone as Node3D).get_parent() != null:
		(phone as Node3D).get_parent().remove_child(phone)
		(phone as Node3D).free()
	rig["phone"] = null
	var pivots := {root.get_instance_id(): true}
	for key: String in ["upper", "head"]:
		if rig.get(key) is Node3D:
			pivots[(rig[key] as Node3D).get_instance_id()] = true
	for key: String in ["arms", "elbows"]:
		for n in rig.get(key, []):
			if n is Node3D:
				pivots[(n as Node3D).get_instance_id()] = true
	var groups := {}   # Gelenk -> [[MeshInstance3D, Transform im Gelenkraum], …]
	_gather_parts(root, root, Transform3D.IDENTITY, pivots, groups)
	var dropped := 0
	var unscale := Transform3D(Basis.from_scale(Vector3.ONE / maxf(s, 0.01)), Vector3.ZERO)
	for pivot: Node3D in groups.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		var parts: Array = groups[pivot]
		if parts.size() < 2:
			continue
		# Geometrie in Figurenmaß (s = 1): Alle Lagen im Gelenkraum wachsen gleichmäßig mit s (Positionen und Teilgrößen sind
		# × s gebaut) – so teilen sich Figuren gleichen Schnitts dasselbe Mesh (_merged_cache), das MeshInstance trägt s.
		var key_parts: Array = [parts.size()]
		for part: Array in parts:
			var xf: Transform3D = unscale * (part[1] as Transform3D)
			part[1] = xf
			key_parts.append((part[0] as MeshInstance3D).mesh.get_instance_id())
			key_parts.append(xf.origin.snapped(Vector3.ONE * 0.0005))
			key_parts.append(xf.basis.x.snapped(Vector3.ONE * 0.0005))
			key_parts.append(xf.basis.y.snapped(Vector3.ONE * 0.0005))
			key_parts.append(xf.basis.z.snapped(Vector3.ONE * 0.0005))
		var key := hash(key_parts)
		var mesh: ArrayMesh = _merged_cache.get(key)
		if mesh == null or mesh.get_surface_count() != parts.size():
			mesh = ArrayMesh.new()
			for part: Array in parts:
				var mi: MeshInstance3D = part[0]
				var xf: Transform3D = part[1]
				var arrays: Array = _part_arrays(mi.mesh)
				var a := arrays.duplicate()
				a[Mesh.ARRAY_VERTEX] = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				if arrays[Mesh.ARRAY_NORMAL] != null:
					a[Mesh.ARRAY_NORMAL] = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) \
						* (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
				a[Mesh.ARRAY_TANGENT] = null   # nur StandardMaterial3D ohne Normal-Map (_mergeable)
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			if _merged_cache.size() >= MERGED_CACHE_MAX:
				_merged_cache.clear()
			_merged_cache[key] = mesh
			_merge_stats["built"] = int(_merge_stats["built"]) + 1
		else:
			_merge_stats["shared"] = int(_merge_stats["shared"]) + 1
		var merged := MeshInstance3D.new()
		merged.name = "Merged"
		merged.mesh = mesh
		merged.scale = Vector3.ONE * s
		for i in parts.size():
			merged.set_surface_override_material(i, (parts[i][0] as MeshInstance3D).get_active_material(0))
		pivot.add_child(merged)
		for part: Array in parts:
			var mi: MeshInstance3D = part[0]
			mi.get_parent().remove_child(mi)
			mi.free()
			dropped += 1
	if dropped > 0:
		rig["coat"] = []        # Schöße waren starr (pose_seated) und stecken jetzt in „Merged“ der Wurzel


## Starre Teile je Gelenk sammeln (siehe _merge_rig): xf = Lage im Raum des nächsten Gelenks darüber.
static func _gather_parts(node: Node, pivot: Node3D, xf: Transform3D, pivots: Dictionary, groups: Dictionary) -> void:
	for child in node.get_children():
		if not (child is Node3D):
			continue
		var c := child as Node3D
		if pivots.has(c.get_instance_id()):
			_gather_parts(c, c, Transform3D.IDENTITY, pivots, groups)
			continue
		if not c.visible:
			continue
		var cxf := xf * c.transform
		if c is MeshInstance3D and c.get_child_count() == 0 and _mergeable(c as MeshInstance3D, cxf):
			if not groups.has(pivot):
				groups[pivot] = []
			(groups[pivot] as Array).append([c, cxf])
		else:
			_gather_parts(c, pivot, cxf, pivots, groups)


## Darf das Teil in ein gemeinsames Mesh? Eine Dreiecksfläche, StandardMaterial3D ohne Normal-Map/Anisotropie (die Tangenten
## fallen weg), nicht gespiegelt, Daten ohne Rücklesen (_part_arrays).
static func _mergeable(mi: MeshInstance3D, xf: Transform3D) -> bool:
	var mesh := mi.mesh
	if mesh == null or mesh.get_surface_count() != 1:
		return false
	var primitive := mesh is BoxMesh or mesh is CylinderMesh or mesh is SphereMesh or mesh is CapsuleMesh or mesh is PrismMesh \
		or mesh is TorusMesh   # Dreiecks-Grundformen (PrimitiveMesh, CPU-Daten über get_mesh_arrays)
	if not primitive and not (mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES):
		return false
	if xf.basis.determinant() <= 0.0:
		return false
	var mat := mi.get_active_material(0)
	if not (mat is StandardMaterial3D):
		return false
	var sm := mat as StandardMaterial3D
	if sm.normal_enabled or sm.anisotropy_enabled or sm.heightmap_enabled or sm.uv1_triplanar or sm.uv2_triplanar:
		return false
	if primitive:
		return true
	# figure_meshes merkt Eckpunkte, Normalen, Dreiecke – Punktfarben nicht: Meshes mit Farbspur bleiben einzeln
	return FigureMeshes.arrays_of.has(mesh) and ((mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) == 0


## Flächendaten eines Teils (CPU, einmal je Mesh gemerkt): figure_meshes.arrays_of bzw. PrimitiveMesh.get_mesh_arrays.
static func _part_arrays(mesh: Mesh) -> Array:
	var cached: Variant = _arrays_cache.get(mesh)
	if cached is Array:
		return cached
	var arrays: Array = []
	if mesh is PrimitiveMesh:
		arrays = (mesh as PrimitiveMesh).get_mesh_arrays()
	else:
		var src: Array = FigureMeshes.arrays_of[mesh]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = src[0]
		arrays[Mesh.ARRAY_NORMAL] = src[1]
		arrays[Mesh.ARRAY_INDEX] = src[2]
	_arrays_cache[mesh] = arrays
	return arrays


## Rig auf einen Platz setzen: Wurzel = Sitz − Hüfthöhe (Sitzfläche = Hüftgelenk), Maßstab der Kabine, alle Meshes per
## visibility_parent an „Body“ (sichtbar genau dann, wenn die Nahkarosserie mit Glas gezeigt wird).
func _attach(occ: Occ, st: VState, seat: int) -> void:
	var stale := st.holder.get_node_or_null(OCC_PREFIX + str(seat))
	if stale != null:
		_forget_rig(stale)
		st.holder.remove_child(stale)
		stale.queue_free()
	var root := occ.root
	root.name = OCC_PREFIX + str(seat)
	var seat_pos: Vector3 = st.seats[seat]
	root.scale = Vector3.ONE * st.scale
	root.position = seat_pos - Vector3(0.0, HumanoidBuilder.HIP_Y * occ.s * st.scale, 0.0)
	root.rotation = Vector3.ZERO
	root.visible = st.shown
	if not _rigged.has(st):
		_rigged.append(st)   # gleich im nächsten Bild gegen das Frustum (nicht erst im Takt)
	st.holder.add_child(root)
	occ.st = st
	occ.seat = seat
	st.occ[seat] = occ
	_occ_of[occ.root_id] = occ
	occ.uid = gaze_uid(st.node, seat)   # Blickfolge des PLATZES (virtual_eyes rechnet dieselbe)
	var body := st.holder.get_node_or_null("Body")
	if body != null:
		for mi: MeshInstance3D in occ.meshes:
			if USE_VIS_PARENT:
				mi.visibility_parent = mi.get_path_to(body)
	_reset_pose(occ)
	# gleich dorthin schauen, wohin der Platz gerade schaut (kein Einschwenken aus der Mitte: Kegel = virtual_eyes)
	var g := idle_gaze(occ.uid, _window_of((st.seats[seat] as Vector3).x), gaze_clock())
	occ.goal_yaw = g.x
	occ.goal_pitch = g.y
	_apply_look(occ, 1.0, 1.0, 0.0, true)
	if not _idle.has(occ) and not _animated.has(occ):
		_idle.append(occ)   # bis zum nächsten Takt im Takt mitschauen (_sweep ordnet neu)
	_viewers_dirty = true


## Rig vom Platz in den Vorrat (nicht im Baum, je Look-Schlüssel). Voll: die ältesten werden freigegeben.
func _to_pool(occ: Occ) -> void:
	if occ == null:
		return
	_close_window(occ)
	if occ.st != null:
		if occ.seat >= 0 and occ.seat < occ.st.occ.size() and occ.st.occ[occ.seat] == occ:
			occ.st.occ[occ.seat] = null
	occ.st = null
	occ.seat = -1
	occ.person = null
	_viewers_dirty = true
	_occ_of.erase(occ.root_id)
	if occ.root == null or not is_instance_valid(occ.root) or occ.root.is_queued_for_deletion():
		return
	occ.root.visible = true
	var parent := occ.root.get_parent()
	if parent != null:
		parent.remove_child(occ.root)
	occ.aim_on = false
	occ.aim_w = 0.0
	_reset_pose(occ)
	var list: Array = _pool.get(occ.key, [])
	list.append(occ)
	_pool[occ.key] = list
	_pool_order.append(occ)
	while _pool_order.size() > POOL_MAX:
		var old: Occ = _pool_order.pop_front()
		var lst: Array = _pool.get(old.key, [])
		lst.erase(old)
		if lst.is_empty():
			_pool.erase(old.key)
		if old.root != null and is_instance_valid(old.root):
			old.root.queue_free()
		old.root = null
		stats["freed"] = int(stats["freed"]) + 1


## Alle Rigs eines Wagens in den Vorrat (weit weg, schläft, verschwunden). Die Signatur wird zurückgesetzt: Kommt er wieder in
## Reichweite, wird neu besetzt.
func _empty_state(st: VState) -> void:
	for i in st.occ.size():
		var o: Variant = st.occ[i]
		if o != null:
			var occ: Occ = o
			if occ.st == null or occ.st.holder == null or not is_instance_valid(occ.st.holder) \
					or occ.st.holder.has_meta(STRIPPED_META) or occ.root == null or not is_instance_valid(occ.root):
				# Wrack/verschwunden: nicht in den Vorrat (Material des Verkohlens; mit dem Wagen freigegebene Knoten)
				_occ_of.erase(occ.root_id)
				if occ.root != null and is_instance_valid(occ.root):
					if occ.root.get_parent() != null:
						occ.root.get_parent().remove_child(occ.root)
					occ.root.queue_free()
				occ.root = null
				occ.st = null
				_animated.erase(occ)
				stats["freed"] = int(stats["freed"]) + 1
			else:
				_to_pool(occ)
			st.occ[i] = null
	st.sig = "-"
	_viewers_dirty = true


## strip(): Das Rig gehört einem Wrack – aus allen Listen nehmen (der Knoten wird dort freigegeben).
func _forget_rig(node: Node) -> void:
	var occ: Occ = _occ_of.get(node.get_instance_id())
	_occ_of.erase(node.get_instance_id())
	if occ == null:
		return
	_close_window(occ)
	if occ.st != null and occ.seat >= 0 and occ.seat < occ.st.occ.size() and occ.st.occ[occ.seat] == occ:
		occ.st.occ[occ.seat] = null
		occ.st.sig = "-"
	occ.st = null
	occ.root = null
	_animated.erase(occ)
	_viewers_dirty = true


func _reset_pose(occ: Occ) -> void:
	if occ.upper != null:
		occ.upper.rotation = Vector3(HumanoidBuilder.SEAT_RECLINE, 0.0, 0.0)
	if occ.head != null:
		occ.head.rotation = Vector3(HumanoidBuilder.SEAT_HEAD, 0.0, 0.0)
	for i in 2:
		HumanoidBuilder.pose_arm_toward(occ.rig, i, Vector3.ZERO, 0.0)
	occ.head_yaw = 0.0
	occ.head_pitch = 0.0
	occ.twist = 0.0
	occ.goal_yaw = 0.0
	occ.goal_pitch = 0.0
	occ.aim_dir = Vector3.ZERO
	occ.arm_i = -1
	occ.tool = ""
	occ.win = 0.0
	occ.win_slot = -1
	if occ.gun != null and is_instance_valid(occ.gun):
		occ.gun.visible = false
	if occ.scanner != null and is_instance_valid(occ.scanner):
		occ.scanner.visible = false


# ==============================================================================
#  BEWEGEN: Kopf, Oberkörper, Arm
# ==============================================================================

## Je Bild: alle Insassen im Bild und nah (im Takt bestimmt). Zielende zuerst über _pose_aim (auch aus aim_arm heraus).
func _animate(delta: float) -> void:
	if _animated.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var frame := Engine.get_process_frames()
	var k_head := 1.0 - exp(-HEAD_RATE * delta)
	var k_twist := 1.0 - exp(-TWIST_RATE * delta)
	for o in _animated:
		var occ: Occ = o
		if occ.st == null or occ.root == null or not is_instance_valid(occ.root):
			continue
		if occ.aim_on or occ.aim_w > 0.0:
			if occ.aim_frame != frame:
				_pose_aim(occ, delta)
			continue
		if occ.win > 0.0:
			_window_step(occ, delta)   # Arm ist drin: Scheibe wieder hoch
		_look_step(occ, frame, k_head, k_twist)
	var us := float(Time.get_ticks_usec() - t0)
	_anim_samples += 1
	_anim_sum += us
	if _anim_samples >= 30:
		stats["anim_us"] = snappedf(_anim_sum / float(_anim_samples), 0.1)
		_anim_samples = 0
		_anim_sum = 0.0


## Umschauen: Blick des Platzes zur Spielzeit (idle_gaze – aus dem Fenster auf seiner Seite, nach vorn, irgendwo dazwischen; dieselbe
## Folge, ob die Kamera hinsieht oder nicht); hat das Fahrzeug ein Ziel, dorthin. Der Kopf geht voran, der Oberkörper dreht ein
## Stück mit. every: je so vielte Bild wird das Ziel neu gerechnet (Takt: 1).
func _look_step(occ: Occ, frame: int, k_head: float, k_twist: float, every := 4) -> void:
	var st := occ.st
	if (frame + occ.uid) % every == 0:   # Blickziel jedes vierte Bild (versetzt) – nachgezogen wird je Bild
		if st.threat.is_finite() and _clock < st.threat_until:
			_goal_toward(occ, st.threat)
		else:
			var seat_x: float = (st.seats[occ.seat] as Vector3).x if occ.seat >= 0 and occ.seat < st.seats.size() else 0.0
			var g := idle_gaze(occ.uid, _window_of(seat_x), _gaze_t)
			occ.goal_yaw = g.x
			occ.goal_pitch = g.y
	_apply_look(occ, k_head, k_twist, 0.0, false)


## Im Takt (TICK): alle Insassen mit Rig, die nicht je Bild bewegt werden (außerhalb des Bildes, weiter als ANIM_RANGE) –
## Blickziel wie im Bild, nachgezogen um einen Takt. Ein ausgefahrener Arm fährt hier zu Ende ein bzw. aus. So drehen sich Köpfe
## und Sichtkegel unabhängig davon, wohin die Kamera schaut (Fixer 2026-10-21).
func _tick_idle() -> void:
	if _idle.is_empty():
		return
	var k_head := 1.0 - exp(-HEAD_RATE * TICK)
	var k_twist := 1.0 - exp(-TWIST_RATE * TICK)
	var frame := Engine.get_process_frames()
	for o in _idle:
		var occ: Occ = o
		if occ.st == null or occ.root == null or not is_instance_valid(occ.root):
			continue
		if occ.aim_on or occ.aim_w > 0.0:
			if occ.aim_frame != frame:
				_pose_aim(occ, TICK)
			continue
		if occ.win > 0.0:
			_window_step(occ, TICK)
		_look_step(occ, frame, k_head, k_twist, 1)


## Blickziel zu einem Weltpunkt (Gierwinkel gegen die Sitzrichtung, Neigung von den Augen aus).
func _goal_toward(occ: Occ, point: Vector3) -> void:
	var local := occ.root.global_transform.affine_inverse() * point
	var eye_y := (HumanoidBuilder.HIP_Y + EYE_UP) * occ.s
	var flat := Vector2(local.x, local.z).length()
	occ.goal_yaw = clampf(atan2(-local.x, -local.z), -(HEAD_YAW_MAX + TWIST_MAX), HEAD_YAW_MAX + TWIST_MAX)
	occ.goal_pitch = clampf(atan2(local.y - eye_y, maxf(flat, 0.1)), HEAD_PITCH.x, HEAD_PITCH.y)


## Kopf und Oberkörper zum Blickziel nachziehen (k_*: Anteil dieses Bilds); lean = Seitenneigung des Oberkörpers (Arm aus dem
## Fenster). Angekommen (Abweichung < SETTLED) und ohne force: nichts schreiben – die meiste Zeit hält der Kopf seinen Blick.
const SETTLED := 0.002


func _apply_look(occ: Occ, k_head: float, k_twist: float, lean: float, force: bool) -> void:
	var twist_goal := clampf(occ.goal_yaw * TWIST_SHARE, -TWIST_MAX, TWIST_MAX)
	var head_goal := clampf(occ.goal_yaw - twist_goal, -HEAD_YAW_MAX, HEAD_YAW_MAX)
	if not force and absf(twist_goal - occ.twist) < SETTLED and absf(head_goal - occ.head_yaw) < SETTLED \
			and absf(occ.goal_pitch - occ.head_pitch) < SETTLED:
		return
	occ.twist = lerpf(occ.twist, twist_goal, k_twist)
	occ.head_yaw = lerpf(occ.head_yaw, clampf(occ.goal_yaw - occ.twist, -HEAD_YAW_MAX, HEAD_YAW_MAX), k_head)
	occ.head_pitch = lerpf(occ.head_pitch, occ.goal_pitch, k_head)
	if occ.upper != null:
		occ.upper.rotation = Vector3(HumanoidBuilder.SEAT_RECLINE, occ.twist, lean)
	if occ.head != null:
		occ.head.rotation = Vector3(HumanoidBuilder.SEAT_HEAD + occ.head_pitch, occ.head_yaw, 0.0)


func _aim(root: Node3D, seat: int, target: Vector3, on: bool, tool := TOOL_GUN) -> void:
	var holder := _holder_of(root)
	if holder == null or holder.has_meta(STRIPPED_META):
		return
	var node := holder.get_node_or_null(OCC_PREFIX + str(seat))
	var occ: Occ = _occ_of.get(node.get_instance_id()) if node != null else null
	if on and target.is_finite() and tool == TOOL_GUN:
		var st: VState = occ.st if occ != null else _state_of_holder(holder)
		if st != null:
			st.threat = target
			st.threat_until = _clock + THREAT_TIME
	if occ == null or occ.st == null:
		return
	# Das andere Gerät ist in der Hand: Ausschalten gilt nur für das eigene; ein Scan wartet, solange die Waffe draußen sein soll
	# (zieht sie gerade ein, übernimmt der Scanner den Arm); die Waffe verdrängt den Scanner sofort.
	if occ.tool != "" and occ.tool != tool and (occ.aim_on or occ.aim_w > 0.0):
		if not on or (tool == TOOL_SCAN and occ.aim_on):
			return
	if on and target.is_finite():
		occ.aim_target = target
		occ.tool = tool
	occ.aim_on = on and occ.aim_target.is_finite()
	var dt := clampf(_clock - occ.aim_t, 0.0, 0.1) if occ.aim_frame >= 0 else 0.0
	if occ.aim_frame == Engine.get_process_frames():
		return
	_pose_aim(occ, dt)


## Arm aus dem Fenster stellen (Anteil aim_w über AIM_EXTEND): Oberkörper lehnt zur Fensterseite und dreht zum Ziel, der Arm zeigt
## von der Schulter zum Ziel (auf den Fensterbogen begrenzt), die Waffe liegt in der Hand, der Kopf schaut zum Ziel.
func _pose_aim(occ: Occ, dt: float) -> void:
	occ.aim_frame = Engine.get_process_frames()
	occ.aim_t = _clock
	var st := occ.st
	var seat_x: float = (st.seats[occ.seat] as Vector3).x if occ.seat >= 0 and occ.seat < st.seats.size() else 0.0
	var local := occ.root.global_transform.affine_inverse() * occ.aim_target if occ.aim_target.is_finite() \
		else Vector3(signf(seat_x) * 10.0, 0.0, -4.0)
	if occ.arm_i < 0:
		var x := seat_x if absf(seat_x) > 0.05 else local.x   # Mitte (Bike): Seite des Ziels
		occ.arm_i = 0 if x < 0.0 else 1
		_props_to_arm(occ)
	# SCHEIBE ZUERST (Nutzer: „… geht die seitenscheibe runter“): erst runter, dann der Arm hinaus (ab WIN_ARM_AT); beim Einziehen
	# erst der Arm hinein, dann die Scheibe hoch (_window_step schließt sie, sobald aim_w 0 ist)
	_window_step(occ, dt)
	var arm_go := occ.aim_on and occ.win >= WIN_ARM_AT
	occ.aim_w = move_toward(occ.aim_w, 1.0 if arm_go else 0.0, dt / AIM_EXTEND if AIM_EXTEND > 0.0 else 1.0)
	var w := smoothstep(0.0, 1.0, occ.aim_w)
	var side := -1.0 if occ.arm_i == 0 else 1.0
	# Kopf und Oberkörper: zum Ziel, Oberkörper zur Fensterseite gelehnt ("nach rechts neigen" ist NEGATIVES z)
	_goal_toward(occ, occ.aim_target if occ.aim_target.is_finite() else occ.root.to_global(local))
	occ.goal_yaw = clampf(occ.goal_yaw, -(HEAD_YAW_MAX + AIM_TWIST), HEAD_YAW_MAX + AIM_TWIST)
	_apply_look(occ, 1.0 - exp(-HEAD_RATE * maxf(dt, 0.0)), 1.0 - exp(-TWIST_RATE * maxf(dt, 0.0)), -side * AIM_LEAN * w, true)
	# Arm: Schulter -> Ziel im Raum der Figur, begrenzt auf den Bogen um die Fensternormale (side, 0, 0)
	var upper := occ.upper
	var arms: Array = occ.rig.get("arms", [])
	if upper == null or occ.arm_i >= arms.size():
		return
	var shoulder := upper.transform * (arms[occ.arm_i] as Node3D).position
	var dir := _clamp_window(local - shoulder, side)
	var dir_upper := (upper.basis.inverse() * dir).normalized()
	if occ.aim_dir == Vector3.ZERO or dt <= 0.0:
		occ.aim_dir = dir_upper
	else:
		occ.aim_dir = occ.aim_dir.slerp(dir_upper, 1.0 - exp(-AIM_TURN * dt)).normalized()
	HumanoidBuilder.pose_arm_toward(occ.rig, occ.arm_i, occ.aim_dir, w)
	var other := 1 - occ.arm_i
	HumanoidBuilder.pose_arm_toward(occ.rig, other, Vector3.ZERO, 0.0)
	# In der Hand: Waffe oder Handscanner (scan_arm) – das jeweils andere bleibt versteckt
	var show := w > GUN_SHOW_W
	var scan := occ.tool == TOOL_SCAN
	if show and not scan and (occ.gun == null or not is_instance_valid(occ.gun)):
		_make_gun(occ)
	if show and scan and (occ.scanner == null or not is_instance_valid(occ.scanner)):
		_make_scanner(occ)
	if occ.gun != null and is_instance_valid(occ.gun):
		occ.gun.visible = show and not scan
	if occ.scanner != null and is_instance_valid(occ.scanner):
		occ.scanner.visible = show and scan
	if not occ.aim_on and occ.aim_w <= 0.0:
		HumanoidBuilder.pose_arm_toward(occ.rig, occ.arm_i, Vector3.ZERO, 0.0)
		occ.arm_i = -1
		occ.aim_dir = Vector3.ZERO
		occ.tool = ""


## Waffe und Handscanner an den Ellbogen des Arms, der jetzt hinaus soll (Review 2026-10-21): Ein Rig aus dem Vorrat kann auf
## einem Platz der ANDEREN Wagenseite sitzen (Vorrat je Look, nicht je Seite), der Mittelsitz zielt mal links, mal rechts – die
## Geräte hingen sonst noch am Ellbogen des ersten Arms (innen, im Schoß; gemessen: Linse 0,49 m innen statt 1,44 m außen, der
## Scanstrahl kam aus dem Wagen). Einmal je Zielbeginn (arm_i neu), Lage in der Hand bleibt (beide Hände gleich gebaut).
func _props_to_arm(occ: Occ) -> void:
	var elbows: Array = occ.rig.get("elbows", [])
	if occ.arm_i < 0 or occ.arm_i >= elbows.size():
		return
	var elbow := elbows[occ.arm_i] as Node3D
	if elbow == null or not is_instance_valid(elbow):
		return
	for p in [occ.gun, occ.scanner]:
		if p == null or not is_instance_valid(p) or (p as Node3D).get_parent() == elbow:
			continue
		var prop := p as Node3D
		var xf := prop.transform
		if prop.get_parent() != null:
			prop.get_parent().remove_child(prop)
		elbow.add_child(prop)
		prop.transform = xf
		# visibility_parent ist ein Pfad relativ zum Mesh – nach dem Umhängen neu setzen
		var body := occ.st.holder.get_node_or_null("Body") if occ.st != null and occ.st.holder != null else null
		if body != null and USE_VIS_PARENT:
			var meshes: Array = [prop] if prop is MeshInstance3D else []
			_collect_meshes(prop, meshes)
			for mi: MeshInstance3D in meshes:
				mi.visibility_parent = mi.get_path_to(body)


## Seitenscheibe des Insassen nachführen (je Bild bzw. Takt, aus _pose_aim und – Arm schon drin – aus _animate/_tick_idle): unten,
## solange der Arm hinaus soll oder noch draußen ist, sonst wieder hoch – je WIN_TIME s für den ganzen Weg. Ohne Seitenscheibe
## (Modell ohne Glas-Lage) gilt sie sofort als offen: Der Arm wartet dann nicht.
func _window_step(occ: Occ, dt: float) -> void:
	var want := 1.0 if occ.aim_on or occ.aim_w > 0.0 else 0.0
	if want > 0.0:
		var slot := _win_slot(occ)
		if slot < 0:
			if occ.win_slot >= 0:
				_close_window(occ)
			occ.win = 1.0
			return
		if slot != occ.win_slot:
			if occ.win_slot >= 0:
				_push_window(occ.st, occ.win_slot, 0.0)   # andere Seite (Bike-Mitte): die alte Scheibe gleich wieder zu
				occ.win = 0.0   # die neue Scheibe ist noch oben (sonst bliebe sie bei win = 1 zu und der Arm ginge durchs Glas)
			occ.win_slot = slot
	elif occ.win_slot < 0:
		occ.win = 0.0
		return
	if occ.win == want:
		return
	occ.win = move_toward(occ.win, want, dt / WIN_TIME if WIN_TIME > 0.0 else 1.0)
	_push_window(occ.st, occ.win_slot, occ.win)
	if occ.win <= 0.0:
		occ.win_slot = -1


## Kanal in win_down für den Arm dieses Insassen: Reihe des Sitzes (WIN_META.rows) × Seite des Arms (arm_i, sonst Sitzseite):
## 0 vorn links, 1 vorn rechts, 2 hinten rechts, 3 hinten links. -1 ohne Scheibe.
func _win_slot(occ: Occ) -> int:
	var st := occ.st
	if st == null or st.glass == null or not is_instance_valid(st.glass) or not st.glass.has_meta(WIN_META):
		return -1
	var rows: Variant = (st.glass.get_meta(WIN_META) as Dictionary).get("rows")
	var row := 0
	if rows is PackedInt32Array and occ.seat >= 0 and occ.seat < (rows as PackedInt32Array).size():
		row = (rows as PackedInt32Array)[occ.seat]
	var left := occ.arm_i == 0
	if occ.arm_i < 0:
		left = occ.seat >= 0 and occ.seat < st.seats.size() and (st.seats[occ.seat] as Vector3).x < 0.0
	if row == 0:
		return 0 if left else 1
	return 3 if left else 2


## Einen Kanal von win_down setzen und an „BodyGlass“ schicken – die Lage (win_z/win_y/win_x aus WIN_META) gleich mit: Ein
## material_override (Wärmebild, Verkohlen) setzt Instanz-Parameter in Godot auf ihre Vorgabe zurück.
func _push_window(st: VState, slot: int, value: float) -> void:
	if st == null or slot < 0 or slot > 3 or st.glass == null or not is_instance_valid(st.glass):
		return
	st.win[slot] = clampf(value, 0.0, 1.0)
	st.glass.set_instance_shader_parameter("win_down", st.win)
	var meta: Variant = st.glass.get_meta(WIN_META) if st.glass.has_meta(WIN_META) else null
	if meta is Dictionary:
		st.glass.set_instance_shader_parameter("win_z", (meta as Dictionary)["z"])
		st.glass.set_instance_shader_parameter("win_y", (meta as Dictionary)["y"])
		st.glass.set_instance_shader_parameter("win_x", (meta as Dictionary)["x"])


## Scheibe des Insassen sofort hoch (er verlässt den Platz: Vorrat, Wrack, Platzwechsel).
func _close_window(occ: Occ) -> void:
	if occ.win_slot >= 0 and occ.st != null:
		_push_window(occ.st, occ.win_slot, 0.0)
	occ.win = 0.0
	occ.win_slot = -1


## Richtung (Raum der Figur) auf den Fensterbogen begrenzen: Schwenk um die Normale (side, 0, 0) höchstens AIM_YAW_MAX, Neigung
## AIM_PITCH – der Arm geht nie quer durch den Wagen.
static func _clamp_window(v: Vector3, side: float) -> Vector3:
	if v.length_squared() < 0.000001:
		return Vector3(side, 0.0, 0.0)
	var d := v.normalized()
	var rel := clampf(atan2(d.z, d.x * side), -AIM_YAW_MAX, AIM_YAW_MAX)
	var pitch := clampf(asin(clampf(d.y, -1.0, 1.0)), AIM_PITCH.x, AIM_PITCH.y)
	return Vector3(side * cos(rel) * cos(pitch), sin(pitch), sin(rel) * cos(pitch))


## Waffe in die Hand auf der Fensterseite (wie WeaponModel.mount: Lauf entlang des Unterarms), ohne Schatten, Sichtweite wie das
## Rig. Echte Figur: ihre Waffe, wenn sie eine trägt, sonst (und Polizei immer) die Uzi.
func _make_gun(occ: Occ) -> void:
	var elbows: Array = occ.rig.get("elbows", [])
	if occ.arm_i < 0 or occ.arm_i >= elbows.size() or _mats == null:
		return
	var gun_id := DEFAULT_GUN
	if occ.person != null and is_instance_valid(occ.person) and occ.role != Config.ROLE_POLICE:
		var w := String((occ.person as Object).get("weapon_name"))
		if w != "" and WeaponModel.SLOTS.get(w, "back") != "belt":
			gun_id = w
	var gun := WeaponModel.build(gun_id, _mats)
	gun.name = "Weapon_Occ"
	var elbow := elbows[occ.arm_i] as Node3D
	elbow.add_child(gun)
	gun.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), WeaponModel.gun_seat(occ.rig, gun_id) * occ.s
		if occ.arm_i == 1 else WeaponModel.hand_grip(occ.rig, occ.arm_i, true) * occ.s)
	WeaponModel.set_hand(occ.rig, occ.arm_i, true)   # echte Hand: Faust um den Griff
	gun.scale = Vector3.ONE * occ.s
	var meshes: Array = []
	_collect_meshes(gun, meshes)
	var body := occ.st.holder.get_node_or_null("Body") if occ.st != null and occ.st.holder != null else null
	for mi: MeshInstance3D in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if body != null and USE_VIS_PARENT:
			mi.visibility_parent = mi.get_path_to(body)
		occ.meshes.append(mi)
	occ.gun = gun
	occ.gun_id = gun_id


## Handscanner in die Hand auf der Fensterseite (wie _make_gun: Griff in der Hand, vorn entlang des Unterarms), EIN MeshInstance3D
## mit drei Flächen (Gehäuse, Metallkopf, Leuchten – Linse und Anzeige hellblau wie der Scanstrahl), ohne Schatten.
func _make_scanner(occ: Occ) -> void:
	var elbows: Array = occ.rig.get("elbows", [])
	if occ.arm_i < 0 or occ.arm_i >= elbows.size() or _mats == null:
		return
	if _scanner_mesh == null:
		var mesh := ArrayMesh.new()
		for surface in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for part: Array in SCANNER_PARTS:
				if int(part[2]) != surface:
					continue
				var box := BoxMesh.new()
				box.size = part[0]
				var arr := box.get_mesh_arrays()   # CPU (surface_get_arrays läse von der Grafikkarte)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i: int in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
					st.set_normal(ns[i])
					st.add_vertex(vs[i] + (part[1] as Vector3))
			st.commit(mesh)
		_scanner_mesh = mesh
	var prop := MeshInstance3D.new()
	prop.name = "Scanner_Occ"
	prop.mesh = _scanner_mesh
	prop.set_surface_override_material(0, _mats.make(SCANNER_CASE, 0.45, 0.3))
	prop.set_surface_override_material(1, _mats.make(SCANNER_METAL, 0.3, 0.8))
	prop.set_surface_override_material(2, _mats.emissive(SCANNER_GLOW, SCANNER_GLOW_ENERGY))
	prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var elbow := elbows[occ.arm_i] as Node3D
	elbow.add_child(prop)
	prop.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3.ONE * occ.s * WeaponModel.MODEL_SCALE * SCANNER_SCALE),
		Vector3(0.0, -0.31, -0.03) * occ.s)
	var body := occ.st.holder.get_node_or_null("Body") if occ.st != null and occ.st.holder != null else null
	if body != null and USE_VIS_PARENT:
		prop.visibility_parent = prop.get_path_to(body)
	occ.meshes.append(prop)
	occ.scanner = prop


## Rigs außerhalb des Bildes verstecken (siehe CULL_RADIUS): je Bild, nur Wagen mit Rigs, sechs Ebenen je Wagen; mehr als
## MAX_SHOWN_RIGS im Bild: die fernsten Wagen ohne sichtbare Insassen (sortiert nur dann).
func _cull_rigs() -> void:
	if _rigged.is_empty():
		return
	var cam := _camera()
	if cam == null or not cam.is_inside_tree():
		return
	var planes: Array[Plane] = cam.get_frustum()
	var eye := cam.global_position
	var seen: Array = []     # VState im Bild
	var n_seen := 0
	for st: VState in _rigged:
		if st.node == null or not is_instance_valid(st.node) or not st.node.is_inside_tree():
			continue
		var pos := st.node.global_position
		st.cull_d2 = pos.distance_squared_to(eye)
		var inside := USE_VIS_PARENT or st.cull_d2 <= RANGE * RANGE
		for pl: Plane in planes:
			if not inside:
				break
			if pl.distance_to(pos) > CULL_RADIUS:
				inside = false
				break
		if inside:
			seen.append(st)
			n_seen += st.rig_n
		else:
			_show_rigs(st, false)
	if n_seen <= MAX_SHOWN_RIGS:
		for st: VState in seen:
			_show_rigs(st, true)
		return
	seen.sort_custom(func(a: VState, b: VState) -> bool: return a.cull_d2 < b.cull_d2)
	var left := MAX_SHOWN_RIGS
	for st: VState in seen:
		_show_rigs(st, st.rig_n <= left)
		left -= st.rig_n


func _show_rigs(st: VState, on: bool) -> void:
	if on == st.shown:
		return
	st.shown = on
	for o in st.occ:
		if o != null and (o as Occ).root != null and is_instance_valid((o as Occ).root):
			(o as Occ).root.visible = on


## Die Spielkamera (camera_rig.camera im SubViewport); ohne sie die des eigenen Viewports.
func _camera() -> Camera3D:
	var rig: Variant = _main.get("camera_rig") if _main != null and is_instance_valid(_main) else null
	if rig is Node and is_instance_valid(rig):
		var c: Variant = (rig as Node).get("camera")
		if c is Camera3D and is_instance_valid(c):
			return c
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _alert(root: Node3D, point: Vector3, seconds: float) -> void:
	var holder := _holder_of(root)
	var st := _state_of_holder(holder) if holder != null else null
	if st == null:
		return
	st.threat = point
	st.threat_until = _clock + seconds


# ==============================================================================
#  AUGEN AM FENSTER
# ==============================================================================

func _viewer_list() -> Array:
	if not _viewers_dirty:
		# Integration 2026-10-21: Ein entfernter Wagen (police_drones.despawn, Wrack freigegeben) fällt erst im nächsten Takt
		# (_sweep/_prune) aus _state – bis dahin hielte die Liste freigegebene Köpfe. Billige Gegenprobe je Abruf (≤ ~40 Einträge).
		for e: Dictionary in _viewers:
			var h: Variant = e.get("head")
			if not is_instance_valid(h) or not (h as Node).is_inside_tree():
				_viewers_dirty = true
				break
	if not _viewers_dirty:
		return _viewers
	_viewers_dirty = false
	_viewers = []
	for id in _state:
		var st: VState = _state[id]
		for o in st.occ:
			if o == null:
				continue
			var occ: Occ = o
			var head: Variant = occ.rig.get("head")
			if occ.root == null or not is_instance_valid(occ.root) or not is_instance_valid(head) or not (head is Node3D) \
					or not (head as Node3D).is_inside_tree():
				continue
			_viewers.append({"head": head, "seat": occ.seat, "vehicle": st.vehicle, "root": st.holder, "role": occ.role,
				"faction": occ.faction, "person": occ.person if is_instance_valid(occ.person) else null, "armed": occ.armed})
	return _viewers


# ==============================================================================
#  HILFEN
# ==============================================================================

func _builder():
	if _humanoids == null:
		var mats: Variant = _main.get("materials") if _main != null and is_instance_valid(_main) else null
		if mats == null:
			mats = MaterialLibrary.new(RandomNumberGenerator.new())   # nur Tests ohne Spielszene
		_mats = mats
		_humanoids = HumanoidBuilder.new(BuildContext.new(RandomNumberGenerator.new(), mats, null))
	return _humanoids


static func _collect_meshes(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)


func _state_of(node: Node3D) -> VState:
	var id := node.get_instance_id()
	var st: VState = _state.get(id)
	if st != null and st.node == node:
		return st
	st = VState.new()
	st.node = node
	st.holder = _holder_of(node)
	if st.holder != null:
		st.cabin = st.holder.get_node_or_null("Cabin") as Node3D
		if st.cabin == null or not st.cabin.has_meta(SEATS_META):
			st.holder = null
		else:
			st.seats = st.cabin.get_meta(SEATS_META)
			st.scale = float(st.cabin.get_meta(SEAT_SCALE_META)) if st.cabin.has_meta(SEAT_SCALE_META) else 1.0
			st.glass = st.holder.get_node_or_null(GLASS_NODE) as GeometryInstance3D
	_state[id] = st
	return st


## Zustand zu einem Halter (car.node oder Hull) – Hull gehört dem Drone-Knoten darüber.
func _state_of_holder(holder: Node3D) -> VState:
	var st: VState = _state.get(holder.get_instance_id())
	if st != null:
		return st
	var parent := holder.get_parent()
	if parent != null:
		st = _state.get(parent.get_instance_id())
	return st


## Elternknoten der Kabine: der Fahrzeugknoten selbst (Verkehr) oder sein Rumpf „Hull“ (Flugstreife); null ohne Kabine.
static func _holder_of(root: Node) -> Node3D:
	if root == null or not is_instance_valid(root):
		return null
	if root.get_node_or_null("Cabin") != null and root is Node3D:
		return root as Node3D
	var hull := root.get_node_or_null("Hull") as Node3D
	if hull != null and hull.get_node_or_null("Cabin") != null:
		return hull
	return null


## Fensterhalterung eines Platzes im Raum des Halters: Schulterhöhe, eine Armlänge vor der Seitenscheibe (ohne Rig: Mündung).
static func _mount_local(holder: Node3D, seat: int) -> Vector3:
	var cabin := holder.get_node_or_null("Cabin")
	var seats: Array = cabin.get_meta(SEATS_META) if cabin != null and cabin.has_meta(SEATS_META) else []
	if seat < 0 or seat >= seats.size():
		return Vector3(0.0, 1.0, 0.0)
	var at: Vector3 = seats[seat]
	var scale := float(cabin.get_meta(SEAT_SCALE_META)) if cabin.has_meta(SEAT_SCALE_META) else 1.0
	var side := -1.0 if at.x < 0.0 else 1.0
	return at + Vector3(side * (0.2 + 0.75) * scale, (HumanoidBuilder.SHOULDER_Y - HumanoidBuilder.HIP_Y) * scale, -0.05 * scale)


static func _node_of(v) -> Node3D:
	if not is_instance_valid(v):
		return null
	if v is Node3D:
		return v
	if not (v is Object):
		return null
	var node: Variant = (v as Object).get("node")
	return node as Node3D if is_instance_valid(node) and node is Node3D else null


## Car/Drone zu einem Fahrzeugknoten suchen (refresh mit Knoten); Objekte gehen durch.
func _vehicle_of(x) -> Variant:
	if not is_instance_valid(x):
		return null
	if not (x is Node):
		return x
	for list: Variant in [_traffic.get("cars") if _traffic != null else null, _drones.get("drones") if _drones != null else null]:
		if list is Array:
			for v in list:
				if v is Object and (v as Object).get("node") == x:
					return v
	return null


func _eye() -> Vector3:
	if Fx.eye_position.is_finite():
		return Fx.eye_position
	var vp := get_viewport() if is_inside_tree() else null
	var cam := vp.get_camera_3d() if vp != null else null
	return cam.global_position if cam != null else Vector3.INF


static func _flag(obj, field: String) -> bool:
	var x: Variant = (obj as Object).get(field)
	return x is bool and x


## "car" (Streifenwagen), "van" (Polizei-Bulli), "flyer" (Flugstreife, police_drones.Drone) oder "".
static func _police_kind(v: Object) -> String:
	var t: Variant = v.get("type_name")
	if t is String:
		return "car" if t == "police" else ("van" if t == "van" else "")
	if v.get("flughoehe") != null and v.get("altitude") != null:
		return "flyer"
	return ""


func _role_of(p: Object) -> String:
	var clone: Variant = p.get("clone_role")
	if clone is String and String(clone) != "":
		return String(clone)
	var role: Variant = p.get("role")
	if role is String and String(role) != "":
		return String(role)
	return Config.ROLE_AGENT if p.get("mods") != null else Config.ROLE_CIVILIAN


## Fraktion fürs Sehen: Agenten (auch im fremden Körper) "player", sonst nach Rolle (Config.FACTION_OF_ROLE), Rest "civilian".
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps sind "player" (Identität gegen Squads.all_agents, weiter per Schleife).
## Das Merkmal ist nur ein Kennzeichen der Spielerseite (vision._window_ok lässt Agenten ohnehin nicht bezeugen) und liest keine
## Spielerfraktion – darum kein side_faction-Parameter.
func _faction_of(person, role: String) -> String:
	if person != null and is_instance_valid(person) and _squad != null and is_instance_valid(_squad):
		var agents: Variant = Squads.all_agents()
		if agents is Array:
			for a in agents:   # typisiertes Array[Agent]: has() mit einer fremden Figur wäre ein Fehler
				if is_same(a, person):
					return "player"
	return String(Config.FACTION_OF_ROLE.get(role, "civilian"))


## Bewaffnet (wie vision.armed): Rolle der Harten oder eine getragene Waffe; Polizei-Besatzung immer.
static func _armed_of(person, role: String) -> bool:
	if role in Config.HARD_ROLES:
		return true
	if person != null and is_instance_valid(person):
		return String((person as Object).get("weapon_name")) != ""
	return false


## 0..1 aus Ganzzahlen – Blickfolge ohne Zufallswürfel (gleich bei jedem Lauf)
static func _noise(a: int, b: int) -> float:
	return float(absi(hash(Vector2i(a, b))) % 10007) / 10007.0


## Schlüssel eines Looks: alles, was das Rig formt oder färbt – gleicher Schlüssel = dasselbe Rig (Vorrat). Farben auf 1/16
## gerundet würden zwei fast gleiche Zivilisten zusammenlegen; das Rig zeigte dann die Farbe des ersten – darum genauer (1/64).
static func _look_key(look: Dictionary) -> String:
	var p := PackedStringArray()
	p.append(String(look.get("role", "")))
	p.append("f" if bool(look.get("female", false)) else "m")
	p.append("t" if bool(look.get("tech", false)) else "-")
	p.append(String(look.get("hair_style", "")))
	p.append(String(look.get("top_style", "")))
	p.append(String(look.get("bottom_style", "")))
	for flag: String in ["has_coat", "has_hat", "has_visor", "has_accent", "has_hood", "helmet", "armored", "has_sleeve_color",
			"has_tail_color", "pad_layered", "has_boots", "punk_jacket"]:
		p.append("1" if bool(look.get(flag, false)) else "0")
	for key: String in ["skin", "skin_fixed", "cloth", "pants", "coat_color", "hair", "visor_color", "accent", "hood_color",
			"armor_color", "sleeve_color", "tail_color", "pad_color", "belt_color", "helmet_color"]:
		var c: Variant = look.get(key)
		p.append(("%02x%02x%02x" % [clampi(roundi((c as Color).r * 63.0), 0, 63), clampi(roundi((c as Color).g * 63.0), 0, 63),
			clampi(roundi((c as Color).b * 63.0), 0, 63)]) if c is Color else "-")
	p.append("%.2f" % float(look.get("height", 1.8)))
	# ZIVILKLEIDUNG 2026-11-13 (humanoid_builder._civilian_future): was an der Büste sichtbar ist – Farbblock, Kragen, Linie,
	# Muster, Glanz. Sonst teilten zwei farbgleiche Looks ein Rig. Fehlt ein Feld (alle anderen Rollen), steht „-“.
	for key: String in ["block", "block_col", "collar_col", "neckline", "seam", "seam_col", "pat_top", "pat_top_col",
			"top_rough", "coat_rough"]:
		p.append(str(look[key]) if look.has(key) else "-")
	return ",".join(p)


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): PUPPEN BEIM MITSPIELER (VERTRAG mp2 §3.2)
# ==============================================================================
## Beim Mitspieler rechnet der Host: Agenten-Büsten kommen wie immer aus car.occupants (traffic.puppet_occupants setzt sie aus dem
## AGENT-STATE), gedachte Mitfahrer aus der Saat des Knotennamens (der Puppenwagen trägt den Namen des Hosts). Die Polizei-
## Besatzung rechnet dort niemand (police_crews aus, eingefroren) – ihre Wagen bleiben leer (_crew_count; offen bis 2b/3).
## traffic.set_puppet_mode schaltet das mit.
var puppet := false


func set_puppet_mode(on: bool) -> void:
	puppet = on
