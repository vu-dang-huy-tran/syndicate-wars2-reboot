extends CharacterBody3D
## walker.gd – Figur, die über das NavMesh läuft: Pfad folgen, anderen ausweichen (RVO),
## zur Laufrichtung drehen und die Geh-Animation des Box-Rigs abspielen.
##
## TREFFER UND STÜRZE: knock_down() ist der einzige Einstieg für jeden Umwurf und Tod. Seit 2026-09-25
## ("generell sollen Figuren nur noch umfallen, wenn sie sterben") gibt es nur noch zwei Wege: LEBENDE werden
## weggestoßen und stolpern auf den Beinen weiter (shove_away, mit Treffer-Reaktion); TOTE werden zur RAGDOLL
## (gore.gd; der Root folgt dem Rumpf, seine Position sind die "virtuellen Füße"), und nur wenn gore ablehnt,
## liegen sie sofort da (_lie_dead, ohne Kipp-Tween). Wurf durch die Luft, Brett-Kippen und Aufstehen sind weg.
## Betäubungsgas wirft nicht mehr um: stun() lässt die Figur in die Hocke sacken.
## STURZ ALS PUPPE (2026-10-20): Wer tief fällt, wird schon IM FALL zur Ragdoll (_fall_plunge) – tödliche Stürze ab
## Config.FALL_LETHAL; niedrigere landen auf den Füßen mit Schaden und Taumeln (_fall_land).
## Dazu stagger(): ein kleiner Rückstoß je Treffer für Lebende, der NIE is_down setzt – Agenten schießen
## dabei weiter. Woher ein Treffer kam und wie stark er war, meldet der Schütze vorher über set_last_hit().

const Config = preload("res://scripts/config.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Freie Karte (Missionseditor, city.base = "freeform"): GroundIndex statt 66-m-Raster (_on_walkway, Psycho-Abprall)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")

signal arrived
## Wurde verletzt (umgeworfen) – z. B. für den Schmerzensschrei.
signal hurt

## Ablegen und Aufheben: Die Figur GEHT IN DIE HOCKE, greift zum Boden und steht wieder auf.
## Sie steckt hier im Walker und nicht in weapon_drops, weil sie zur FIGUR gehört – jeder, der etwas
## hinlegt oder aufnimmt, macht dieselbe Bewegung, ob Agent oder Passant.
## Wunsch 2026-09-25 ("um was abzulegen würde ein Mensch in die Hocke gehen"): Vorher kippte nur der
## Oberkörper 54 Grad vor und sank ab, die Hüften und damit die Beine blieben auf voller Höhe stehen, und der
## rechte Arm hing am geneigten Oberkörper NACH HINTEN. Jetzt (_pose_squat): Hüften runter und leicht zurück,
## Beine per Zwei-Glied-IK so gebeugt, dass die Sohlen auf ihrer Stelle bleiben, Knie leicht nach außen,
## Oberkörper vor, rechte Hand am Boden, linker Unterarm auf dem Knie, Blick zur Hand.
## Ablauf: SQUAT_DOWN runter, halten, SQUAT_UP hoch. Die Hand ist von SQUAT_DOWN bis PLACE_TIME - SQUAT_UP
## unten – weapon_drops.REACH_DOWN und combat.LAY_REACH (Gegenstand wechselt) liegen in diesem Fenster.
const PLACE_TIME := 1.2
const SQUAT_DOWN := 0.45
const SQUAT_UP := 0.45
const SQUAT_HIP := 0.36          # Hüftgelenk über der Sohle in der Hocke (stehend HIP_Y 0,92), je 1,8 m Körper
const SQUAT_BACK := 0.16         # so weit gehen die Hüften nach hinten (Gewicht über den Füßen)
const SQUAT_SPLAY := 0.3         # Knie nach außen (rad), sonst stieße der vorgeneigte Rumpf in die Oberschenkel
const SQUAT_LEAN := -1.0         # Oberkörper vor (NEGATIV ist vorn, siehe _animate_body)
const SQUAT_HEAD := -0.35        # Kopf zusätzlich zur Hand hin
## Greifende Hand: Arm am vorgeneigten Rumpf fast senkrecht zum Boden, gestreckt – die Fingerspitzen berühren
## den Boden rund 0,5 m vor den Füßen (nachgerechnet: Schulter 0,72 m, Arm mit Hand 0,66 m).
const SQUAT_REACH_ARM := 1.3
const SQUAT_REACH_ELBOW := 0.05
## Mit gezogener Waffe greift die LINKE Hand, die rechte hält die Waffe waagerecht über dem Knie – sonst steckte
## der Lauf entlang des Unterarms bis 0,9 m im Boden (Prüfbefund 2026-09-25).
const SQUAT_GUN_ARM := 0.8
const SQUAT_GUN_ELBOW := 1.45
const SQUAT_LEFT_ARM := 0.85     # linker Unterarm liegt auf dem Knie
const SQUAT_LEFT_ELBOW := 1.35
## TREFFER-REAKTION (Wunsch 2026-09-25: "keine Animation wenn Leute verletzt werden – sie stehen nur steif da").
## Vorher zuckte nur der Oberkörper höchstens 0,45 rad zurück und war nach einer Zehntelsekunde wieder gerade
## – ein Uzi-Treffer ergab 5 Grad für zwei Hundertstel, ein NPC-Treffer auf einen Agenten 3 Grad.
## Jetzt zwei Phasen, beide aus abklingenden Zielen (stagger setzt sie, _update_react führt nach):
##   RUCK (_jolt, schnell): Oberkörper und Kopf schlagen in Stoßrichtung, Seitneigung und Drehung zur
##   getroffenen Seite, die Arme fliegen kurz auseinander;
##   ZUSAMMENSACKEN (_slump, träge): nach vorn krümmen, Blick nach unten, im Stand geben die Knie nach.
## Ab REACT_WOUND_DAMAGE greift eine Hand zur Wunde (mit gezogener Waffe die freie linke). Dauerfeuer hält die
## Ziele oben, statt die Bewegung jedes Mal neu anzusetzen – kein Flackern bei der Minigun.
const REACT_BASE := 0.45          # Stärke eines Streifschusses (NPC-Uzi auf einen Agenten: 2,1 Schaden -> 0,5)
const REACT_PER_DAMAGE := 0.02    # dazu je Schadenspunkt (Uzi 7 -> 0,59; ab 28 volle Stärke)
const REACT_JOLT_HOLD := 0.1      # Ruck hält so lange auf dem Höhepunkt ...
const REACT_JOLT_DECAY := 3.0     # ... und klingt dann in ~0,2 s ab
const REACT_SLUMP_HOLD := 0.3     # Zusammensacken hält so lange ...
const REACT_SLUMP_DECAY := 1.4    # ... und klingt in ~0,5 s ab (gemessen ohne Halten: Ruck erreichte nur die Hälfte)
const REACT_JOLT_RATE := 35.0     # Ruck folgt seinem Ziel fast sofort
const REACT_SLUMP_RATE := 4.5     # Zusammensacken folgt träge: erst der Ruck zurück, dann das Krümmen
const REACT_WOUND_DAMAGE := 6.0   # ab so viel Schaden greift eine Hand zur Wunde ...
const REACT_WOUND_DECAY := 0.8    # ... und hält sie gut eine Sekunde
## Beinlängen des Rigs (humanoid_builder: THIGH 0,42; SHIN 0,44 + 0,06 bis zur Sohle), je 1,8 m Körper
const LEG_THIGH := 0.42
const LEG_SHIN := 0.5
## Ausweich-Vorrang einer STEHENDEN Figur (Laufende haben 1,0): siehe _physics_process.
const IDLE_AVOIDANCE_PRIORITY := 0.4
## GELÄNDE: So hoch liegt das NavMesh im Mittel über dem Belag (path_height_offset). Auf ebenem Boden bis 0,5 m, am Hang
## bis 0,8 m (gemessen am 17°-Hang: Wegpunkte 0,65–0,8 m über den Füßen). Der Agent misst den Abstand zum nächsten
## Wegpunkt im Raum (path_desired_distance 0,6) – lag der Punkt senkrecht über ihm, kam er nie "an", der waagerechte
## Rest war 0, und die Figur stand für immer (6 von 40 Passanten am Hang nach 8 s). Nur mit Gelände gesetzt: ohne bleibt
## der Vorgabewert 0 und alles wie vorher.
const TERRAIN_PATH_OFFSET := 0.4
## Anteil der Zielneigung (aim_pitch), den Oberkörper und Kopf beim Zielen mitgehen – den Rest macht die
## Schulter. Ohne das war die Haltung beim Zielen völlig starr: _animate_body zwang Oberkörper UND Kopf auf
## 0 und schaltete Atmen und Gewichtsverlagerung ab, sobald facing_override gesetzt war. Der Kopf nimmt mehr
## als der Oberkörper – so schaut die Figur am Lauf entlang, ohne dass die Wirbelsäule knickt.
const AIM_LEAN_UPPER := 0.18
const AIM_LEAN_HEAD := 0.30
## So stark nimmt der Rückstoß einen stehenden Posten (hold_still) mit.
const STAGGER_HOLD_FACTOR := 0.3
## So schnell klingt der Sog eines Schwarzen Lochs ab, wenn es ihn nicht mehr nachsetzt (m/s je Sekunde).
const DRAG_DECAY := 14.0
## PSYCHO (Psychogas, Wunsch 2026-09-25): Wer die lila Wolke berührt, "dreht durch" – Unbewaffnete rennen
## unkontrolliert hin und her, Bewaffnete ballern wild herum (combat.psycho_fire). Der Walker steuert sich
## dabei SELBST (eigener Zweig in _physics_process, move_to wird ignoriert): Rund 60 Stellen im Code schicken
## Figuren per move_to irgendwohin und hätten den Irrlauf sofort überschrieben; über panic() ginge es nicht,
## weil Bewaffnete in Panik das Feuer einstellen und Agenten/Gefolgsleute gar keine Panik kennen.
const PSYCHO_TURN := Vector2(0.25, 0.6)        # Richtungswechsel alle paar Zehntelsekunden (Unbewaffnete)
const PSYCHO_TURN_ARMED := Vector2(0.7, 1.5)   # Bewaffnete taumeln langsamer
const PSYCHO_RUN := 2.4                        # mal speed: ein Passant (2,2) rennt 5,3 m/s ...
const PSYCHO_MAX := 5.0                        # ... höchstens 5 m/s (Agenten 6,0 -> 5,0)
const PSYCHO_REVERSE := 0.6                    # Anteil Kehrtwenden – das "hin und her"
## BETÄUBT (stun, Betäubungsgas): sackt in die Hocke, Kopf hängt, Arme hängen schlaff.
const STUN_HEAD := -0.9
const STUN_ARM := 0.25
const STUN_ELBOW := 0.35
## Eine Trefferinfo (set_last_hit) gilt nur so lange: Ein überlebter Uzi-Treffer darf zwei Sekunden später
## nicht den Polizei-Schubs oder das Betäubungsgas als "Explosion" ausweisen.
const HIT_INFO_MAX_AGE_MS := 120

var speed := 2.0
## NETZ-ID (Multiplayer Stufe 0, 2026-11-17): stabile Kennung als Befehlsziel (net_ids.gd), 0 = keine. Vergibt die
## Entstehungsstelle (Aufbau-ID oder Spiel-ID); eine Leiche behält sie.
var net_id := 0
var navigation: CityNavigation
var nav_agent: NavigationAgent3D
## Rig vom HumanoidBuilder: {"legs": [l, r], "arms": [l, r], "phase": float}
var rig: Dictionary = {}
## Liegt am Boden (umgefahren). Bewegt sich nicht, blockiert keine Autos.
var is_down := false
var is_dead := false
## STEHEND STERBEN (Molecular Dissolver, scripts/effects/dissolve_fx.gd): Der Tote fällt weder um noch wird er zur
## Ragdoll, er erstarrt in seiner Haltung, schreit nicht und zerfällt danach zu Staub. Gesetzt VOR dem tödlichen Treffer
## (combat.dissolve_now), ausgewertet in knock_down. Alles andere am Tod (Kollision aus, is_down, died) läuft wie immer.
var freeze_on_death := false
## Wird gerade von außen gesteuert (z. B. Polizeikontrolle) und sucht sich keine eigenen Ziele.
var controlled := false
## Hände hoch (bei einer Kontrolle).
var hands_up := false
## Grundhaltung des rechten Arms in Radiant (0 = hängt, ~1.4 = nach vorn im Anschlag)
var right_arm_pose := 0.0
## Wie stark der rechte Arm beim Gehen mitschwingt (1 = normal)
var right_arm_swing := 1.0
## Beugung des rechten Ellbogens (Waffe im Anschlag: Unterarm waagerecht nach vorn)
var right_elbow_pose := 0.2
## Linker Arm stützt eine große Waffe: Schulter, Ellbogen, Drehung zur Körpermitte (0 = normal schwingen)
var left_arm_pose := 0.0
var left_elbow_pose := 0.2
var left_arm_inward := 0.0
## Rechter Arm zur Körpermitte gedreht (Zweihandwaffe mit echten Händen, WeaponModel.RIFLE_*): sonst 0
var right_arm_inward := 0.0
## Ab dieser Entfernung zum Ziel gilt „noch nicht da“ – darunter ist die Figur angekommen und soll stehen
## bleiben (nav_agent.target_desired_distance ist 0,4 m).
const DIRECT_MIN_DISTANCE := 0.8
## Gesetzte Luftlinien-Geschwindigkeit dieses Schritts (Vector3.ZERO = normaler Weg über das Ausweichsystem).
var _direct := Vector3.ZERO
## FLUCHT OHNE NAVIGATION (waagerecht, normiert; Vector3.ZERO = normal über den Pfad). Wer in Panik ist, rennt
## geradeaus vom Geschehen weg (pedestrian._flee über flee_toward) – keine Wegsuche, kein Einrasten aufs Netz (Wunsch des
## Spielers). Läuft er dabei gegen etwas, dreht er ab (siehe RUN_* unten), das Ausweichsystem hält die Rennenden
## auseinander. move_to beendet die Flucht.
var run_dir := Vector3.ZERO
## ABPRALLEN AUF DER FLUCHT (Nutzer 2026-10-21: „sobald npcs fliehen und gegen etwas laufen, ändern sie einfach ihre
## richtung.“ – löst das alte „kein Abknicken an Wänden“ ab). Die Flucht bleibt ohne Navigation; wer gegen etwas rennt, klebt
## aber nicht mehr an der Wand, sondern dreht ab. Vier Arten Hindernis, keine davon fragt das NavMesh:
##   WAND        move_and_slide meldet eine Wand (is_on_wall: Haus, Pfeiler, Zaun, Brüstung, Möbel) und die Flucht zeigt
##               hinein (_run_wall_hit, jeden Physikschritt, kostet nichts – keine KinematicCollision3D-Objekte).
##   WAGEN       Ein Punkt RUN_CAR_AHEAD voraus liegt im Grundriss eines wachen Wagens oder Wracks (EIN Schnappschuss je
##               RUN_CAR_REFRESH_MS für alle Läufer, _run_cars_refresh). Seit 2026-11-11 tragen Wagen einen Kasten nur für
##               Figuren (Config.LAYER_VEHICLE); abgedreht wird trotzdem vorher, statt am Kasten entlangzuschaben.
##   HAUS        wer draußen losrannte, rennt nicht durch eine Tür ins Haus (Grundriss voraus, interiors.footprint_normal –
##               dieselbe Regel wie beim Psycho-Irrlauf).
##   STILLSTAND  die Hang- und Kantenwache hält ihn auf (_guard_stop/_guard_block), der Rand der Rasterstadt naht, oder er
##               kommt im Fenster RUN_STALL_TIME kaum voran (RVO-Patt, Gedränge, Ecke).
## Neue Richtung (_run_bounce): von der Wand weg, RUN_TURN_MIN..MAX Grad aus ihrer Ebene, zu der Seite, die eher vom
## Geschehen (run_from) wegführt – Zufall aus einem EIGENEN Würfel je Person (_run_rand), nie aus dem gemeinsamen. Die Wand bleibt
## RUN_WALL_MEMORY Sekunden gesperrt, auch für einen neuen Schreck (flee_toward). Drei schnelle Abpraller in Folge (Ecke):
## RUN_OPEN_RAYS Strahlen ringsum, die offenste Richtung (_run_open_dir). Dazu GANG (zwei Wände gegenüber: fast parallel weiter)
## und FALLE (Sackgasse: offenste Richtung ohne Fluchtvorliebe), siehe unten. Kosten je Läufer: ein Takt alle RUN_PROBE
## Sekunden (gestreut), Strahlen nur in Ecke und Falle, keine Allokation im Takt.
const RUN_PROBE := 0.15            # s zwischen zwei Prüfungen (Kante, Haus, Wagen, Fortschritt) je Läufer
const RUN_STALL_TIME := 0.3        # s Messfenster für den Fortschritt ...
const RUN_STALL_SHARE := 0.35      # ... weniger als dieser Anteil des gewollten Wegs: aufgehalten
const RUN_STALL_MIN := 0.4         # m gewollter Weg im Fenster, sonst kein Urteil (Halt, Zeitblase, Hocke)
const RUN_HIT_DOT := -0.3          # Wand zählt erst, wenn die Flucht so steil hineinzeigt (streifend: entlanggleiten)
const RUN_WALL_MAX_NY := 0.3       # Normalen mit mehr Höhenanteil sind keine Wand (Bordsteinkante, Rampe, Decke)
const RUN_TURN_MIN := 30.0         # Grad aus der Wandebene heraus ...
const RUN_TURN_MAX := 50.0         # ... gewürfelt je Abpraller
const RUN_WALL_MEMORY := 1.0       # s: in diese Wand nicht wieder hinein
const RUN_QUICK := 1.0             # s: Abpraller so dicht hintereinander zählen als "schnell" ...
const RUN_CORNER_BOUNCES := 3      # ... und so viele davon heißen Ecke -> offenste Richtung suchen
const RUN_KEEP := 1.5              # s nach einem Abpraller lenkt ein neuer Schreck nur um, wenn die Flucht zum Geschehen zeigt
const RUN_OPEN_RAYS := 8
const RUN_OPEN_REACH := 4.0
const RUN_OPEN_HEIGHT := 0.6       # Strahlhöhe über den Füßen: Brüstung, Zaun, Mauer und Möbel zählen, der Bordstein nicht
## FALLE: Sackgasse mit der Gefahr im Rücken (Gasse zwischen zwei Häusern, vorn ein Wagen) – jede Richtung "weg vom Geschehen"
## endet am nächsten Hindernis, er pendelt auf der Stelle. RUN_TRAP_BOUNCES Abpraller innerhalb RUN_TRAP_RADIUS um den ersten
## und binnen RUN_TRAP_TIME: offenste Richtung mit weitem Blick (RUN_TRAP_REACH) und OHNE Fluchtvorliebe – notfalls am Geschehen
## vorbei. Danach lenkt ein neuer Schreck RUN_TRAP_LOCK Sekunden lang nicht zurück in die Falle.
const RUN_TRAP_BOUNCES := 4
const RUN_TRAP_RADIUS := 6.0
const RUN_TRAP_TIME := 5.0
const RUN_TRAP_REACH := 9.0
const RUN_TRAP_LOCK := 3.0
const RUN_OPEN_STEP := 1.5        # m: Abstand der Wagen-/Grundriss-Proben entlang eines Suchstrahls
const RUN_CAR_AHEAD := 0.5         # m vor den Füßen ...
const RUN_CAR_AHEAD_SPEED := 0.18  # ... plus so viele Sekunden Vorlauf je m/s (Panik 5,7 m/s: 1,5 m)
const RUN_CAR_MARGIN := 0.45       # Körperradius plus etwas um den Wagen herum
const RUN_CAR_DY := Vector2(-1.2, 1.8)    # Wagenmitte (unten) in diesem Höhenband um die Füße: Flugwagen in der Luft zählen nicht
const RUN_CAR_REFRESH_MS := 100
## Wracks tragen ihre Maße als Meta RUN_WRECK_META = Vector2(halbe Breite, halbe Länge) – gesetzt beim Wracken (traffic.
## destroy_car bzw. destruction._on_car_wrecked). RUN_WRECK_HALF ist nur der Rückfall ohne Meta: so groß wie das größte
## Wrack seit den gleichmäßig größeren SW-Wagen (Skycab 3,98 × 6,57 m; vorher fest 1,1 × 2,4).
const RUN_WRECK_META := "wreck_half"
const RUN_WRECK_HALF := Vector2(2.0, 3.3)
const RUN_HOUSE_AHEAD := 0.6       # m Hausgrundriss voraus, plus der Weg eines Prüftakts (RUN_PROBE × Tempo): Zwischen zwei
                                   # Prüfungen läuft ein Fliehender 0,9 m – sonst stand er schon in der Türnische
const RUN_CHECK_AHEAD := 1.3       # m: so weit prüft ein Abpraller seine neue Richtung (Grundriss, Wagen)
const RUN_SALT := 8263             # eigener Würfel je Person (_run_rand)
enum { RUN_WALL, RUN_CAR, RUN_HOUSE, RUN_EDGE, RUN_STALL }   # Arten der Abpraller (_run_bounce, Zähler unten)
const RUN_CITY_MARGIN := 1.5      # m vor dem Rand der Rasterstadt (Config.city_size): dahinter endet der Boden
## GANG: Lag der vorige Abpraller kurz zurück (RUN_CORRIDOR_TIME) und gegenüber (Wagenreihe und Hauswand, zwei Mauern), geht
## es fast parallel weiter (RUN_CORRIDOR_MIN..MAX Grad) statt im Zickzack von einer Seite zur anderen.
const RUN_CORRIDOR_TIME := 2.5
const RUN_CORRIDOR_DOT := -0.7
const RUN_CORRIDOR_MIN := 4.0
const RUN_CORRIDOR_MAX := 10.0
## UM WAGEN HERUM (Nutzer 2026-11-11: „warum kann man durch autos laufen?“). Wagen tragen seit dem 11.11. einen Kasten (traffic.
## _sync_bodies, Config.LAYER_VEHICLE), sind aber weder NavMesh-Loch noch RVO-Hindernis: Der Weg führt weiter quer durch die
## Parkreihe, und move_and_slide allein ließe die Figur frontal am Kasten kleben. Darum biegt der Wegschritt VORHER ab (_car_steer,
## nur im Pfad-Zweig von _physics_process, je Entscheidungsschritt): Liegt ein Punkt CAR_STEER_AHEAD (plus CAR_STEER_SPEED Sekunden
## Vorlauf je m/s) vor dem Körperrand im um Körper und CAR_STEER_MARGIN erweiterten Grundriss eines Wagens, geht es entlang der
## getroffenen Seite weiter; frontal (bliebe weniger als CAR_STEER_HEAD_ON der Richtung entlang der Seite) zum näheren Ende des
## Wagens. CAR_STEER_OUT nach außen hält die Figur von der Kante weg.
##   ZIEL IM WAGEN (Klick oder Zufallsziel unter der Karosserie): nicht lenken – der Kasten hält die Figur an (Passanten wählen nach
##   STUCK_TIMEOUT ein neues Ziel), sonst kreiste sie um den Wagen.
##   WEGPUNKT IM WAGEN (Ecke des Wegs an der Gehwegkante, 0,5 m hinter dem Bordstein – genau dort steht die Parkreihe; gemessen
##   11.11.: quer zur Parkreihe lagen beide Regionswechsel im Wagen, der Agent stand 15 s am Kasten): Den erreicht niemand mehr auf
##   path_desired_distance. Liegt der nächste Wegpunkt im Grundriss, wird der Abstand fürs Weiterschalten auf „so weit weg, wie er
##   gerade ist“ gesetzt – der NavigationAgent schaltet beim nächsten Schritt auf den Punkt dahinter –, und um den Wagen herum
##   gelenkt wird trotzdem. Danach gilt wieder der eigene Wert (_car_skip_keep). Nur wenn das Ziel um CAR_STEER_SKIP_FAR weiter weg
##   ist als der Wegpunkt: Ein übersprungener letzter Wegpunkt beendete den Weg.
## Grundlage ist der Wagen-Schnappschuss der Fliehenden (_run_cars_refresh) plus ein Raster (CAR_STEER_CELL, je Wagen in alle Zellen
## seines Umkreises + CAR_STEER_REACH eingetragen): je Schritt EINE Zelle nachschlagen, meist leer.
const CAR_STEER_AHEAD := 0.6
const CAR_STEER_SPEED := 0.25
const CAR_STEER_MARGIN := 0.05   # klein: Zwischen zwei Wagen der Parkreihe sind oft nur 1,3 m (mit 0,15 blieben dem Körper 0,18 m)
const CAR_STEER_HEAD_ON := 0.45
const CAR_STEER_OUT := 0.2
const CAR_STEER_SKIP_FAR := 1.0
const CAR_STEER_PASS_MS := 1500    # so lange nach dem letzten Umlenken: überholte Wegpunkte weiterschalten (ÜBERHOLTER WEGPUNKT)
## AUS DEM WAGEN (_car_free, Befund 11.11.): Wer mit der Körpermitte IM Kasten steht – beim Aufstellen der Stadt auf einen Platz der
## Parkreihe gesetzt (die steht auf dem Gehweg), ein weggestoßener oder einparkender Wagen über ihm –, kommt nicht mehr heraus:
## move_and_slide drückt eine Kapsel, die ganz im Kasten steckt, nicht hinaus, und wer steht, ruft es gar nicht (gemessen: drei
## Figuren 0,3–1,05 m tief drin, die ganze Messung lang). Im JAM_SAMPLE-Takt (laufend und im Ruhemodus) einmal nachsehen und an der
## nächsten Seite hinaussetzen: Körperradius plus CAR_FREE_GAP vor die Karosserie. Insassen und Versteckte (in_vehicle, displaced)
## nie. Zähler car_freed für Tests.
const CAR_FREE_GAP := 0.05
static var car_freed: int = 0
const CAR_STEER_CELL := 8.0
const CAR_STEER_REACH := 1.2
static var _run_cars_grid := {}    # Rasterzelle (CAR_STEER_CELL) -> Array[int]: Indizes im Wagen-Schnappschuss (_car_steer)
var _body_r := 0.35                # Kapselradius (setup)
var _car_skip_keep := -1.0         # > 0: path_desired_distance ist gerade erhöht (WEGPUNKT IM WAGEN), das war der eigene Wert
var _car_steer_ms := 0             # bis dahin (ticks_msec) überholte Wegpunkte weiterschalten (CAR_STEER_PASS_MS), 0 = nie gelenkt
## Woher die Gefahr kam (flee_toward); Vector3.INF = unbekannt, dann zählt die bisherige Laufrichtung.
var run_from := Vector3.INF
var _run_probe := -1.0             # Countdown zur nächsten Prüfung; < 0: frischer Lauf, Buchführung noch nicht angelegt
var _run_mark := Vector3.INF       # Lage am Anfang des Messfensters (INF: Fenster beginnt bei der nächsten Prüfung)
var _run_window := 0.0
var _run_expect := 0.0             # gewollter Weg im Messfenster (m, nach Hang, Verletzung, Zeitlupe)
var _run_since := 99.0             # s seit dem letzten Abpraller
var _run_trap_at := Vector3.INF    # erster Abpraller der laufenden Häufung (FALLE) ...
var _run_trap_age := 0.0           # ... so lange her ...
var _run_trap_n := 0               # ... und so viele seitdem in ihrem Umkreis
var _run_lock_t := 0.0             # > 0: nach der Befreiung aus einer Falle lenkt kein Schreck um (flee_toward)
var _run_bounces := 0              # schnelle Abpraller in Folge (RUN_QUICK)
var _run_wall := Vector3.ZERO      # zuletzt getroffen: Außennormale (waagerecht) ...
var _run_wall_t := 0.0             # ... noch so lange gesperrt
var _run_wall2 := Vector3.ZERO     # die Wand davor (Ecke: nicht von der einen in die andere)
var _run_wall2_t := 0.0
var _run_houses := false           # draußen losgerannt: Hausgrundrisse zählen als Wand (siehe HAUS)
var _run_out := Vector3.INF        # letzte Prüfstelle außerhalb aller Grundrisse (Rückweg aus einer Nische)
var _run_seed := 0                 # Würfel je Person (_run_rand); 0 = noch nicht gesät
## Testhaken: ein Array, dann hängt _run_bounce je Abpraller [ms, Art, Normale, alte Richtung, neue Richtung, Lage, Zusatz] an.
## null (Vorgabe) = nichts.
var run_trace = null
## Zähler für Tests und Messungen (alle Läufer zusammen): Abpraller je Art und Eckensuchen (Strahlen).
static var run_bounce_wall: int = 0
static var run_bounce_car: int = 0
static var run_bounce_house: int = 0
static var run_bounce_edge: int = 0
static var run_bounce_stall: int = 0
static var run_open_picks: int = 0
static var _run_ray: PhysicsRayQueryParameters3D = null   # EIN Strahl-Objekt für die Eckensuche (_run_open_dir)
static var _run_traffic_id: int = 0                        # Verkehr (Knoten "Traffic"), als Instanz-ID gemerkt
static var _run_traffic_retry_ms: int = 0
static var _run_cars_ms: int = -1000000                    # Schnappschuss der Wagen (_run_cars_refresh) ...
static var _run_cars_n: int = 0
static var _run_cars_pos := PackedVector3Array()           # ... Mitte (Unterseite) ...
static var _run_cars_axis := PackedVector3Array()          # ... Querachse (waagerecht, normiert) ...
static var _run_cars_half := PackedVector2Array()          # ... halbe Breite, halbe Länge
var _anim_frame := -1       # Bild, in dem zuletzt animiert wurde (siehe _on_velocity_computed)
var _anim_delta := 0.0      # seitdem vergangene Physikzeit
## Bleibt stehen, auch wenn der Pfad noch nicht zu Ende ist.
var hold_still := false
## POSTEN, der sich im Stehen hin und her dreht (Wunsch des Spielers 2026-10-08: „Posten auch bitte“). Gesetzt von dem,
## der den Posten hält (lookouts, faction_squads, mission_runner); die Blickrichtung bestimmt weiter ER – der Schwenk
## (post_turn) kommt als Versatz dazu. Gilt nur, solange hold_still oder facing_override an ist (siehe _idle_turn_amp).
var post_sway := false
## Rennt beim Laufen leichte Möbel um (props.bump_at). Nur die Squad-Agenten: Passanten und Fahnder gehen
## weiter hindurch – sonst läge nach jeder Razzia jede Wohnung in Trümmern. furniture setzt main.gd (destruction.props).
var bumps_furniture := false
## Tritt ein SCHWERES Möbel kaputt, das sie zu lange festhält (props.push_from, KICK_SECONDS). Schieben
## allein reicht nicht: In einer engen Kammer drückt das Stück gegen die Wand und die Figur kommt nicht
## vorbei. Alle außer der Zivilbevölkerung können das (Config.CIVIL_ROLES, pedestrian.role).
var kicks_furniture := false
static var furniture = null
## gore.gd (von main.gd gesetzt, darf null sein): Ragdolls und abgetrennte Körperteile für Tote.
static var gore = null
## building_interiors.gd (von main.gd gesetzt, darf null sein): Grundrisse für den Psycho-Irrlauf (_psycho_step).
static var interiors = null
var body_height := 1.8
## Letzter gemeldeter Treffer {"strength", "point", "kind", "ms"} – siehe set_last_hit.
var _last_hit := {}
## Rückstoß-Schub (m/s, waagerecht), klingt mit Config.STAGGER_DECAY ab.
var _shove := Vector3.ZERO
## Sog eines Schwarzen Lochs (m/s, waagerecht; combat/black_holes.gd setzt ihn je Physikschritt über drag).
var _drag := Vector3.ZERO
## Treffer-Reaktion (siehe REACT_*): Ziele, nachgeführte Werte, Stoßrichtung im Figurenraum (x rechts, z hinten).
var _jolt_goal := 0.0
var _slump_goal := 0.0
var _wound_goal := 0.0
var _jolt := 0.0
var _slump := 0.0
var _wound := 0.0
var _react_dir := Vector3.BACK
var _wound_left := true
var _jolt_hold := 0.0
var _slump_hold := 0.0
## Psycho: Restzeit; Tempo-Faktor, den combat beim Ballern senkt (taumeln statt rennen); Irrlauf-Richtung.
var psycho_time := 0.0
var psycho_pace := 1.0
var _psycho_dir := Vector3.ZERO
var _psycho_turn := 0.0
var _psycho_probe := 0.0
var _psycho_mark := Vector3.INF
var _psycho_spread := 1.0        # Streufaktor der Restzeit, einmal je Anfall gewürfelt (go_psycho)
var _psycho_outside := true      # stand beim Anfall draußen: dann nicht durch eine Tür ins Haus (_psycho_step)
var _psycho_want := Vector3.ZERO   # Wunschschub des Irrlaufs (Rückfall, wenn RVO nichts liefert)
## Betäubt (stun): Restzeit und Anteil der Betäubungs-Hocke. is_down ist dabei WAHR (handlungsunfähig).
var _stun := 0.0
var _stun_w := 0.0
var place_down := 0.0   # > 0: geht gerade in die Hocke (Restzeit, siehe PLACE_TIME)
## ZUSTOSSEN (Molecular Dissolver, dissolve_orders.gd): kurz ausholen, mit kleinem Ausfallschritt zustoßen, zurück.
## Wie die Hocke eine zeitgesteuerte Pose, die Laufen und Umschauen übersteuert (_animate_body, _animate_walk). Die
## Armhaltung ist eine EIGENE Überblendung nach der Treffer-Reaktion – right_arm_pose bleibt unberührt, denn das
## schreibt WeaponModel.mount bei jedem weapon_changed neu.
const STAB_TIME := 0.42
const STAB_WIND := 0.1      # Ausholen bis hier ...
const STAB_THRUST := 0.17   # ... zugestoßen bis hier (die Klinge trifft: dissolve_orders.HIT_AT) ...
const STAB_HOLD := 0.27     # ... kurz halten, dann zurück bis STAB_TIME
const STAB_LUNGE := 1.6     # m/s Ausfallschritt über den Rückstoß-Kanal (_shove klingt mit STAGGER_DECAY ab: ~0,2 m)
var stab_time := 0.0
var _stab_w := 0.0          # Anteil des Stoßes 0..1 (für die Arme in _animate_walk)
var _stab_wind := 0.0       # Anteil des Ausholens
var _stab_dir := Vector3.FORWARD
var _lunge_pending := false
var _squat := 0.0       # Anteil der Hocke 0..1 (für die Arme in _animate_walk)
## Restmunition je Waffen-ID. Fehlt ein Eintrag, gilt die Waffe als VOLL (combat._spend_ammo füllt
## ihn beim ersten Schuss nach) – so muss keine der vielen Stellen, die Waffen vergeben, davon wissen.
## Wer eine Waffe vom Boden aufhebt, bekommt ihren Reststand mitgeliefert.
var ammo := {}
var female := false  # wählt die Stimme beim Verletzen
## ZEITLUPE: Bewegung, Drehung und Animation laufen mit dem Faktor `slow`. Seit der Zeitblase des Chromotap (2026-10-19,
## time_bubbles.gd) ist er das PRODUKT zweier Quellen, gerechnet an genau EINER Stelle (den Settern hier):
##   slow_base – was Stasisfeld (combat._update_fields) und Rasierdraht (razor_wires.gd) mit `slow = x` schreiben; der Setter
##               legt den Wert hier ab, die alten Schreiber müssen von der Blase nichts wissen
##   time_warp – Zeitblase, weich am Rand überblendet (time_bubbles.gd schreibt es, nach dem Ende wieder 1,0)
## Gelesen wird überall `slow` (schon das Produkt) – ohne Getter, der heiße Pfad bleibt ein einfacher Feldzugriff. Wer prüfen
## will, ob ER selbst gebremst hat (razor_wires.finish), vergleicht slow_base.
var slow_base := 1.0
var time_warp := 1.0:
	set(value):
		time_warp = value
		slow = slow_base   # über den Setter unten: Produkt neu
var slow := 1.0:
	set(value):
		slow_base = value
		slow = value * time_warp
## Lauftempo-Faktor (z. B. Panik = rennen)
var speed_factor := 1.0
## GEHEN ODER RENNEN (Nutzerwunsch 2026-10-01: „einmal klick sie gehen, doppelklick sie rennen“): Faktor NUR für den
## Weg zu einem Laufziel (Wegpunkte, Umweg, Luftlinie drinnen, Erwartung der Festsitz-Prüfung) – bewusst getrennt von
## speed_factor: Die Marschkolonne (march_column.gd) rechnet RELATIV zu speed_factor und schreibt beim Entlassen den
## Startwert zurück, das Gefolge setzt speed_factor jeden Takt – ein Gehtempo darin würde von dem einen zurückgeschrieben,
## vom anderen überschrieben. Gesetzt wird gait_goal nur von agent.gd (Geh-Klick, set_walking); gait zieht mit GAIT_RATE
## nach (kein Ruck beim Doppelklick, 3 → 6 m/s in ~0,12 s). Fliehen (run_dir) und Psycho gehören nicht dazu.
## Alle anderen Figuren und Aufträge: 1.
const GAIT_RATE := 4.0
var gait := 1.0
var gait_goal := 1.0
## SCHRITTFOLGE NACH DER ECHTEN GESCHWINDIGKEIT (2026-10-01): Die Gehphase drehte bisher mit speed * 2,4 – dem NENNtempo –,
## gleichgültig wie schnell die Figur wirklich lief: Ein Agent im Gehtempo (3 von 6 m/s) hätte mit Renn-Frequenz
## getrippelt, ein fliehender Passant (speed_factor 2,5) mit Spazier-Frequenz. Jetzt dreht die Phase mit dem
## tatsächlichen Tempo der Figur (_move_speed: das eigene Laufen ohne Rückstoß und Sog, ohne Zeitlupe, geglättet in
## _stride_v) – bei Nenntempo und Faktor 1 genau wie vorher (2,2 m/s Passant = 5,3 rad/s, 6 m/s Agent = 14,4 rad/s), die
## Schrittlänge bleibt also gleich. STRIDE_MIN_SPEED hält die Beine im Gedränge nicht an, wo RVO die Figur fast zum
## Stehen bringt. Die Vorlage fürs GEHEN sind die Passanten (2,2 m/s).
## NEIGUNG: Der Oberkörper lehnt sich mit dem Tempo nach vorn (LEAN_PER_RATIO je Vielfachem von LEAN_REF_SPEED, Deckel
## LEAN_MAX_RATIO): Passant im Spaziergang -0,07 wie bisher, Agent im Gehtempo -0,10, im Rennen (6 m/s) und bei Panik -0,14.
const STRIDE_PER_MS := 2.4        # Phase (rad) je Meter Weg: 0,42 Schritte je Meter
const STRIDE_MIN_SPEED := 1.2
const STRIDE_SMOOTH := 0.15
const LEAN_REF_SPEED := 2.2
const LEAN_PER_RATIO := 0.07
const LEAN_MAX_RATIO := 2.0
var _move_speed := 0.0            # eigenes Tempo (m/s) dieses Bilds, ohne Zeitlupe (gesetzt in _on_velocity_computed)
var _stride_v := 0.0              # geglättet, treibt die Gehphase und die Neigung
var _stride_on := false
## SCHIESSGENAUIGKEIT, AUSDAUER, VERLETZUNG (Nutzer 2026-10-01: „stehen und schießen = sehr genau, gehen und schießen =
## okay, rennen und schießen = mittel – die genauigkeit kann durch verletzung/ausdauer herabgesetzt werden“; „wenn figuren
## stark verletzt sind können die nur noch gehen, rennen geht da nicht mehr“). Alle Zahlen: config.gd (Block gleichen Namens).
##   aim_spread(grad)  Streuung eines Schusses: Waffenstreuung nach Bewegungsstufe (aim_speed, stufenlos), mal Ausdauer- und
##                     Verletzungsfaktor – combat._aimed_dir fragt sie für Kugel und Laser, für jeden Schützen.
##   stamina           0..1, sinkt beim Rennen, steigt beim Gehen und Stehen; gerechnet im 0,5-s-Takt von _watch_jam
##                     (_vitals_refresh), wirkt nur auf die Genauigkeit.
##   _walk_only        stark verletzt (INJURED_FRACTION, mit Hysterese INJURED_RECOVER): _physics_process begrenzt die
##                     Wunschgeschwindigkeit auf _speed_cap (fällt mit INJURED_BRAKE auf INJURED_MAX_SPEED). Navigation,
##                     Ziele und Aufträge bleiben unberührt – wer wieder heil ist, läuft sofort wieder wie befohlen.
##   pace_cap          Gruppentempo: die Marschkolonne (march_column._sync_pace) setzt es für alle ihre Mitglieder auf das
##                     Tempo des langsamsten, sobald einer stark verletzt ist. OHNE das läuft ein Verletzter der Kolonne davon
##                     in die Zange: Die Gesunden drängen von hinten, RVO schiebt den wartenden Führenden (Vorrang 0,4) mit
##                     ihrem Tempo voran (gemessen: Führender mit speed_factor 0 lief 4,9 m/s, Spreizung bis 80 m).
const NO_SPEED_CAP := 99.0
var stamina := 1.0
## HEART-Modifikation der Spieler-Agenten (agent_mods.gd, CYBER LAB): Faktor auf Verbrauch beim Rennen und auf die
## Erholung. Hier im Walker, weil _vitals_refresh hier rechnet; 1.0 für alle anderen Figuren = exakt wie vorher.
var stamina_drain_mult := 1.0
var stamina_regen_mult := 1.0
var _injured := false            # Zustand mit Hysterese (unabhängig davon, ob er gerade zählt)
var _walk_only := false          # stark verletzt UND nicht im Todeslauf (INJURED_BURN_RUNS): Tempo begrenzt
var _speed_cap := NO_SPEED_CAP   # wirksame Höchstgeschwindigkeit (m/s): Verletzung, Schleifen, Gruppentempo; NO_SPEED_CAP = keine
var pace_cap := INF              # Gruppentempo von außen (march_column), INF = keins
var _limp_side := 0.0            # ±1: Schlagseite beim Gehen (nur solange _walk_only), sonst 0
## LEICHE SCHLEIFEN (Nutzerwunsch 2026-10-12: „Ich kann Leichen … ziehen und aus dem Sichtfeld von Zeugen schaffen … Das
## Hinterherziehen der Leiche hat zur Folge, dass der Agent seine Waffe wegsteckt“). Gesteuert von
## scripts/combat/corpse_haul.gd: Der setzt beide Felder beim Zupacken und räumt sie beim Loslassen wieder ab.
##   haul_cap  Schleiftempo (m/s, corpse_haul.HAUL_PACE), INF = keins. EIGENES Feld neben pace_cap, denn pace_cap gehört
##             der Marschkolonne: Sie überschreibt es alle 0,2 s und setzt es beim Entlassen auf INF. Wirkt über _speed_cap
##             genau wie die Verletzung – EINE Stelle für jede Art zu laufen; Hang und Untergrund kommen obendrauf
##             (flaches Wasser 0,5: 0,7 m/s), die Festsitz-Prüfung rechnet mit dem gedrosselten Tempo. Rennen gibt es dabei
##             nicht (can_run), die Kolonne läuft im Tempo des Schleifenden (max_pace, march_column._sync_pace).
##   hauling   nur für die Haltung: EINE Hand (links) greift hinter sich zum Kragen der Leiche – die Agenten sind Cyborgs und
##             sehr stark (Nutzer 2026-10-12: „eine Leiche kann ich mit einer Hand ziehen“); der rechte Arm schwingt normal,
##             der Oberkörper lehnt sich kaum ins Ziehen (_haul_w, überblendet in HAUL_BLEND). Zählt als beschäftigt – kein Handy, kein Umschauen, kein
##             Hin-und-her-Drehen im Stand (das schwenkte die Leiche am Seil mit). right_arm_pose bleibt unberührt (das
##             schreibt WeaponModel.mount bei jedem weapon_changed neu) – die Pose ist eine eigene Überblendung.
const HAUL_BLEND := 0.25    # s, bis die Schleifpose ganz steht bzw. ganz weg ist
const HAUL_ARM := -0.55     # linke Schulter nach hinten unten (POSITIV ist vorn): Hand ~0,25 m hinter, ~1 m über der Sohle
const HAUL_ELBOW := 0.15
const HAUL_OUTWARD := 0.12  # linke Hand etwas vom Körper weg – die Leiche schleift neben der Ferse, nicht durch die Beine
const HAUL_SWING := 0.1     # Anteil des Armschwungs am Zieharm: nur ein kleiner Ruck je Schritt
const HAUL_LEAN := 0.05     # Oberkörper kaum vor – ein Cyborg muss sich nicht ins Seil lehnen (NEGATIV ist vorn, siehe _animate_body)
const HAUL_HEAD := -0.03
var haul_cap := INF
var hauling := false
var _haul_w := 0.0          # Anteil der Schleifpose 0..1 (Arme in _animate_walk, Oberkörper in _animate_body)
## WURF (Nutzer: „Mit Rechtsklick wird die Leiche in die Richtung geworfen“): haul_heave() lässt die Figur HEAVE_TIME
## stillstehen und die Leiche mit beiden Armen von hinten nach vorn oben schwingen – kurz tiefer greifen (bis HEAVE_WIND),
## durchziehen bis HEAVE_RELEASE (da lässt corpse_haul los), nachschwingen, zurück. Exakt gesetzt wie das Zustoßen: Mit
## dem üblichen Nachziehen käme der Schwung in einer Fünftelsekunde nie an. Die Blickrichtung setzt der Aufrufer.
const HEAVE_TIME := 0.35
const HEAVE_WIND := 0.08
const HEAVE_RELEASE := 0.2
const HEAVE_WIND_ARM := -0.95   # ausholen: Arme noch weiter nach hinten unten
const HEAVE_ARM := 1.4          # loslassen: Arme vorn oben
const HEAVE_DIP := 0.18         # Oberkörper beim Ausholen tiefer vor ...
const HEAVE_BACK := 0.35        # ... und beim Durchziehen zurück (aufrichten)
var heave_time := 0.0
## LAUFTEMPO NACH HANG UND UNTERGRUND (Nutzer 2026-09-30: „warum laufen alle gleich schnell einen Hügel hoch/runter –
## beachte die Untergründe“). Vorher lief jede Figur überall mit speed: bergauf wie bergab, auf Rasen wie auf
## Asphalt. Jetzt, alle JAM_SAMPLE Sekunden im gestreuten Takt (_ground_refresh), für Figuren AM BODEN:
##   HANG   Tobler-Wanderfunktion in der LAUFRICHTUNG (Terrain.slope_along): schnellste Stelle leicht bergab (−5 %),
##          bergauf und steil bergab langsamer. Abgeschwächt (PACE_SLOPE_BLEND), damit Rennen am Hang nicht zum
##          Kriechen wird: +10 % → 0,78, +25 % → 0,56, an der Grenze des Begehbaren (~47 %) → 0,41; −5 % → 1,10;
##          −20 % → 0,85, −25 % → 0,80. Bergab schwächer abgeschwächt (PACE_SLOPE_BLEND_DOWN): Im Test lief ein Agent
##          denselben Hang hinab (3,38 m/s) kaum schneller als hinauf (3,43 m/s) – bergab soll spürbar leichter sein.
##   BODEN  ground_surface.gd: Rasen 0,88, Erde 0,85, flaches Wasser 0,5, Belag 1,0.
## Beides multipliziert, sanft übergeblendet (PACE_RATE), und nur auf die Wunschgeschwindigkeit (Weg, Umweg, Flucht):
## Aufträge setzen weiter speed_factor, die Kolonne (march_column.gd) auch – dies hier kommt obendrauf.
## Auf Etagen, Dächern, Skywalks, Decks (mehr als PACE_GROUND_REACH über dem Boden) und im Auto: 1.
const PACE_TOBLER := 3.5
const PACE_TOBLER_FLAT := 0.8395   # exp(−3,5 · 0,05): Tobler auf der Ebene – darauf bezogen ist 1 das Grundtempo
const PACE_SLOPE_BLEND := 0.75       # bergauf
const PACE_SLOPE_BLEND_DOWN := 0.5   # bergab
const PACE_MIN := 0.4
const PACE_MAX := 1.12
const PACE_RATE := 2.5             # Anteil je Sekunde, um den das Tempo nachzieht (~0,3 s für einen Rasenrand)
const PACE_GROUND_REACH := 1.2
var ground_pace := 1.0
var _pace_goal := 1.0
var _pace_dir := Vector3.ZERO      # zuletzt gewollte Laufrichtung (waagerecht)
## Zielen: dreht sich zu face_point statt in Laufrichtung
var facing_override := false
var face_point := Vector3.ZERO
## Neigung des Anschlags (Radiant, negativ = nach unten). Der Körper dreht sich nur um die Hochachse –
## ohne diese Neigung zeigt der Lauf beim Zielen von einem Dach auf die Straße waagerecht ins Leere,
## während der Schuss längst nach unten geht. Gesetzt von combat.gd, solange gezielt wird.
var aim_pitch := 0.0
## Aus dem Spiel genommen (z. B. vom Displacertron in die Zukunft geschickt)
var displaced := false
## Sitzt in einem Auto (Traffic.Car, sonst null): unsichtbar, ohne Kollision, Position = Wagenposition.
## Das Feld steht hier und nicht im Agenten, damit Agenten und Passanten dieselbe Kennzeichnung benutzen
## (vehicle_control.gd fragt sie überall ab: Verkehr, Kampf, Wegstrecke, Bodenflecken).
var in_vehicle = null
## Läuft gerade zur Tür dieses Autos und steigt dann ein (Traffic.Car, sonst null).
var boarding = null

## FESTGESTECKT? ANDEREN WEG VERSUCHEN (Wunsch des Spielers 2026-09-25: „wer feststeckt – auch meine Agenten –
## versucht einen anderen Weg“). Gilt für JEDE Figur, Agenten wie Passanten und Gefolge.
## Erkennen: Die Figur will woanders hin (Ziel weiter als JAM_FAR), kommt aber JAM_TIME lang kaum voran (weniger als
## JAM_PROGRESS der Strecke, die sie in der Zeit schaffen müsste). Gemessen wird nur alle JAM_SAMPLE Sekunden –
## eine Abstandsrechnung, das kostet bei hunderten Figuren nichts.
## Dann, je nach Lage:
##   - WEG NOCH NICHT ZU ENDE, aber kein Vorankommen (Gedränge, zwei, die sich gegenüberstehen und beide
##     ausweichen wollen, ein Wagen, eine Kiste): ein UMWEG quer zur Laufrichtung, abwechselnd rechts und links
##     und mit jedem Versuch weiter (JAM_DETOURS). Der Umweg ist eine kurze WEGSUCHE zur Seite auf den EIGENEN Ebenen
##     der Figur, ohne Innenräume (_start_detour) – kein bloß eingerasteter Punkt: map_get_closest_point kennt keine
##     Ebenen, und die Luftlinie dorthin kennt keine Wände. So trat ein Passant (nur Gehweg) vom Bordstein mitten auf
##     die Fahrbahn, und ein Agent lief durch einen Türdurchgang ins Haus (Einbruch gemeldet, Alarm der Zentrale).
##     Gelenkt wird DIREKT an den Wegpunkten entlang (wie die Flucht, run_dir), das Laufziel
##     bleibt unberührt: building_interiors (Tür-Umweg), combat (Schritt zur Seite) und die Aufträge (Aufheben,
##     Bekehren, Gefolge) lesen und schreiben nav_agent.target_position selbst und dürfen davon nichts merken.
##     Nach JAM_DETOUR_TIME oder am Umweg-Punkt geht es auf dem alten Weg weiter; weicht die Figur dabei weit ab,
##     sucht der NavigationAgent selbst einen neuen Weg (path_max_distance). Ein HALT (Ziel näher als JAM_FAR, z. B.
##     move_to(global_position) beim Bekehren, Einsteigen, Aufzug) und die Etagenkarte beenden den Umweg sofort.
##   - WEG ZU ENDE, Ziel noch weit: Ist sie ABGESCHNITTEN? Das Stadtnetz hat kleine Inseln – die Oberseite eines
##     Pflanzkübels auf 0,8 m, auf der schon beim Erscheinen ein Passant stand (gemessen: Wegsuche von dort zum
##     Gehweg endet am Kübelrand, 22 m vor dem Ziel). EINE Wegsuche vom Ziel aus zu ihr: Endet sie nicht an ihrem
##     eigenen Netzpunkt (JAM_CUT_OFF, in 3D – am Kübelrand liegt der Gehweg waagerecht nur ~1 m daneben, aber
##     0,75 m tiefer), springt sie an den erreichbaren Punkt, höchstens JAM_HOP weit. Sonst ist das Ziel eben nicht
##     erreichbar (Klick in ein geschlossenes Haus) und sie bleibt, wo sie ist – ohne es für dasselbe Ziel wieder
##     und wieder zu versuchen.
## Drinnen (Etagenkarte) nicht: Dort läuft eine Figur ohne Weg schon die Luftlinie und schiebt Möbel beiseite.
## Kosten: Der Umweg ist eine Wegsuche (~0,7 ms), die Inselprüfung eine Wegsuche plus closest_point (~1,4 ms, darum
## JAM_HOP_COST Marken). Dafür gibt es ein gemeinsames Budget (JAM_RATE je Sekunde für alle) und HÖCHSTENS EINE solche
## Abfrage je Physikbild – auch für die Agenten des Spielers, die nur das Budget überspringen. Die Messzeitpunkte
## sind je Figur gestreut (setup): Sonst maß alles, was im selben Bild entstand (der Trupp, eine geweckte Wache),
## auch im selben Bild und steckte im selben Bild fest (Grundregel: nie eine Wegsuche für eine ganze Gruppe je Bild).
const JAM_SAMPLE := 0.5
const JAM_TIME := 1.5
const JAM_PROGRESS := 0.25
const JAM_FAR := 2.0
const JAM_DETOURS := [1.6, 2.6, 4.0, 4.0]   # seitlicher Abstand je Versuch (abwechselnd rechts/links)
const JAM_BACK := 0.6                       # dabei so viel zurück: erst aus dem Kontakt heraus
const JAM_DETOUR_TIME := 1.6
const JAM_DETOUR_REACH := 0.5
const JAM_DETOUR_MIN := 1.0      # kürzer lohnt der Umweg nicht (diese Seite ist zu: Hauswand, Bordstein)
const JAM_DETOUR_BEND := 1.5     # der Umweg-Weg höchstens so viel länger als die Luftlinie (nicht ums Haus herum)
const JAM_DETOUR_ON_NET := 1.0   # so nah muss der Wegstart an der Figur liegen (sie steht auf eigenem Netz)
const JAM_KEEP := 3.0      # ein neues Laufziel so nah am alten beendet den Umweg nicht (Aufträge bestellen dauernd neu)
const JAM_CUT_OFF := 0.5
const JAM_HOP := 4.0
const JAM_HOP_COST := 2.0      # Inselprüfung = zwei Serverabfragen
const JAM_RATE := 6.0
const JAM_BURST := 4.0
var _jam_clock := 0.0
var _jam_from := Vector3.INF
var _jam_for := 0.0
var _jam_try := 0
var _jam_given_up := Vector3.INF   # für dieses Ziel ist nichts mehr zu machen (siehe oben)
var _detour_path := PackedVector3Array()   # Wegpunkte des Umwegs (aus _start_detour)
var _detour_at := 0                         # nächster Wegpunkt darin
var _detour_left := 0.0
## Hat je ein Laufziel bekommen (move_to). Ohne Ziel meldet der NavigationAgent (0,0,0) als Ziel und den Weg als
## fertig: Wachen, die auf ihrem Posten erscheinen (faction_squads, crowd_spawner.spawn_unit), bekommen nie eines –
## der Stadtursprung galt als fernes, unerreichbares Ziel, und 1,5 s nach jedem Wecken prüfte die ganze Wache im
## selben Bild quer durch die Stadt auf Inseln (und schickte, auf einem Kübel stehend, eine Figur zum Ursprung).
var _has_goal := false
var _jam_retarget := false         # nach einem Sprung: Ziel auf die neue Standhöhe setzen, sobald sie unten steht
static var _jam_tokens := JAM_BURST
static var _jam_stamp := 0
static var _jam_frame := -1        # Physikbild der letzten Befreiungs-Abfrage (höchstens eine je Bild)

## KAMPFSCHRITT / PARKEN (Nutzer 2026-10-06: „warum tendieren npcs oft beim kampf stehen zu bleiben und zu schießen –
## die sollen ihre positionen verändern“). Zwei Werkzeuge für npc_tactics.gd, beide OHNE NavigationServer:
##   PARKEN (park): Die Figur bleibt stehen, ohne dass ein neues Laufziel gesetzt wird. Vorher hielt npc_combat seine
##          Kämpfer alle 0,6 s mit move_to(eigene Stelle) an – jedes Mal eine Wegsuche (~0,7 ms). Geparkt fragt
##          _physics_process den NavigationAgent gar nicht mehr (is_navigation_finished rechnet den Weg träge neu, und
##          path_max_distance würde nach jedem Kampfschritt einen neuen Weg zum alten Ziel anfordern). Das alte Ziel bleibt
##          stehen; jeder echte Befehl (move_to) und jedes von außen direkt gesetzte Ziel (building_interiors, combat)
##          beendet das Parken (_physics_process vergleicht mit _park_target).
##   KAMPFSCHRITT (hop_to): ein kurzer Schritt in gerader Linie zu einem Punkt, den npc_tactics vorher selbst geprüft
##          hat (Gehweg, Hausgrundriss, Strahlen) – wie die Flucht (run_dir) direkt gesteuert, mit RVO zwischen den
##          Figuren und der Hang- und Kantenwache (_guard_ground). Tempo ABSOLUT in m/s (hop_pace): Gefolge, Trupps und
##          Polizei schreiben speed_factor dauernd um, das soll den Schritt nicht ändern. Die Verletzten-Bremse
##          (_speed_cap) gilt weiter. Ergebnis in hop_result: 1 angekommen, 2 gescheitert (Zeit um, kein Vorankommen,
##          Gehweg-Rand, umgeworfen, Flucht oder Halt dazwischen). Nach dem Schritt bleibt die Figur geparkt.
## Kosten: geparkt 0 Abfragen; je Schritt und Physikbild eine Abstandsrechnung, für Nur-Gehweg-Figuren zwei Blicke ins
## Blockraster (_on_walkway), alle HOP_PROBE Sekunden eine Fortschrittsmessung.
const HOP_REACH := 0.3       # so nah am Punkt gilt der Schritt als angekommen
const HOP_PROBE := 0.25      # Fortschritt alle so viele Sekunden messen ...
const HOP_PROGRESS := 0.3    # ... mindestens dieser Anteil der Strecke, die in der Zeit möglich wäre, sonst gescheitert
const HOP_BRAKE := 0.7       # auf den letzten Metern abbremsen (höchstens bis auf 35 % des Tempos)
## RICHTUNG DER BEINE (zielend laufen): Mit facing_override dreht sich der Körper zum Ziel, auch wenn die Figur seitlich
## oder rückwärts geht – die Beine schwangen aber nur vor und zurück, die Figur rutschte wie auf Schlittschuhen. Jetzt
## drehen sich die Hüftgelenke in die Laufrichtung (höchstens LEG_YAW_MAX), und läuft sie mehr als LEG_BACK_FROM von
## vorn weg, geht sie RÜCKWÄRTS: Phase läuft umgekehrt, kleinere Schritte. Gilt für jede zielende Figur, Agenten
## eingeschlossen. Wer nicht zielt und nicht gedreht ist (die Passanten), rechnet nichts davon.
const LEG_YAW_MAX := 1.05
const LEG_BACK_FROM := 1.92
const LEG_YAW_RATE := 0.25
const LEG_BACK_SWING := 0.55
var parked := false
var _park_target := Vector3.INF     # Laufziel beim Parken – ändert es jemand von außen, ist das Parken vorbei
var hop_goal := Vector3.INF         # Ziel des laufenden Kampfschritts (INF = keiner)
var hop_pace := 0.0                 # m/s, absolut (siehe oben)
var hop_result := 0                 # 0 nichts, 1 angekommen, 2 gescheitert
var _hop_left := 0.0
var _hop_probe := 0.0
var _hop_mark := Vector3.INF
## Wunschschub des Kampfschritts – Rückfall, wenn RVO nichts liefert (siehe _on_velocity_computed). Gemessen im Testgefecht
## (07.10.): Ein geparkter Kämpfer, dessen alter Weg zu Ende war, bekam vom NavigationAgent IMMER 0 zurück – nach dem
## Wegende reicht der Agent neue Wunschgeschwindigkeiten nicht mehr an den Server weiter (Ziel gilt als erledigt). 174 von
## 183 gescheiterten Schritten standen deshalb still ("kein Vorankommen" in der ersten Messung).
var _hop_want := Vector3.ZERO
var _move_local := Vector3.ZERO     # eigene Laufbewegung im Figurenraum (nur zielend gesetzt, für die Beine)
var _leg_yaw := 0.0
var _leg_back := false             # rückwärts gehend (mit Hysterese um LEG_BACK_FROM, sonst zucken die Beine)
static var hops_started: int = 0    # Zähler für Messungen (Tests setzen sie zurück)
static var hops_failed: int = 0

## TREPPE: GESKRIPTETER WEG (Nutzer 2026-10-20: „treppe benutzen aniamtion, nicht beamen“). passages.gd führt Figuren eine
## Kiosktreppe hinunter bzw. hinauf – eine Bahn, die es auf keiner Navigationskarte gibt (Stufen unter dem Gehweg, durch die
## geschlossene EXIT-Tür in den Keller). follow_script_path(points, speed, flat_speed) schaltet für die Dauer des Wegs Navigation,
## Ausweichen (RVO), Schwerkraft und Kollision ab und setzt die Figur jedes Physikbild auf die Bahn: auf Stufen speed (m/s entlang
## der Bahn, 3D), auf flachen Stücken flat_speed. Die GEH-ANIMATION läuft mit genau diesem Tempo (_move_speed, wie sonst aus
## _on_velocity_computed: Schrittfolge nach dem echten Tempo, also kein Gleiten), der Körper dreht sich weich zu einem Punkt
## SCRIPT_LOOK voraus – die Ecke am Treppenabsatz wird zur Kurve. Zeitlupe (slow) und Verletzten-Bremse (_speed_cap) gelten.
## Ende: script_path_done, wie es ausging steht in script_path_result (SCRIPT_PATH_*). Danach Kollision, Ausweichen und
## path_max_distance wie vorher; Rückstoß und Sog aus der Zeit auf der Treppe sind verworfen (Lebende stolpern dort nicht).
## Umbuchen (building_interiors.enter_level/leave_to) macht der Aufrufer – nach dem Ende, NIE aus dem Signal heraus.
## ABBRUCH: Betäubung (stun) setzt die Figur VORHER an das nähere Wegende (vor SCRIPT_BACK_SHARE der Bahn an den Anfang, sonst
## ans Ende) – beide liegen auf festem Boden mit Navigation (Gehweg vor der Tür bzw. Kellerboden); mitten auf der Treppe läge
## unter der Hocke keine Kollision. Der Tod nicht mehr (seit 2026-10-20, siehe TOD AUF DER TREPPE). Versetzt jemand die Figur von außen (Einsturz-Rettung, Sog, Displacertron,
## Einsteigen), endet der Weg ohne Absetzen (SCRIPT_PATH_LEFT). Kein Weg aktiv: kein einziger Takt anders als vorher.
## TEMPO WIE DRAUSSEN (Nutzer 2026-10-20: „die agenten gehen zu langsam die treppe runter, das soll die gleiche geschwindigkeit
## sein“): Die Bahn läuft mit script_path_speed() – dem Tempo, das die Figur mit ihrer Gangart draußen hätte (Agent gehend 3,0,
## rennend 6,0 m/s; Verletzung, Schleifen, Gruppentempo über _speed_cap) –, Stufen wie flache Stücke, JEDES Bild neu gefragt
## (ein Doppelklick unterwegs lässt sie den Rest rennen). Die Tempo-Argumente von follow_script_path gelten nur noch für Figuren
## ohne eigenes Tempo (speed <= 0). gait, _speed_cap und die Ausdauer laufen auf der Bahn weiter wie draußen (_script_vitals).
## ZIELEN UND SCHIESSEN AUF DER TREPPE (Nutzer 2026-10-20: „ich kann während sie die treppe runter gehen/laufen immer noch waffen
## zielen/feuern“): Mit facing_override (gezogene Waffe, combat._process) dreht sich der Körper zum Ziel wie beim zielenden Laufen,
## die Hüften folgen der Bahn (_move_local -> LEG_YAW_MAX, rückwärts mit LEG_BACK_FROM) – sonst schaut die Figur die Bahn entlang.
## combat schießt normal; nur das Ausweichen zur Seite (combat._has_clear_line) und das Ablegen von Ladungen warten bis zum Ende.
## GETROFFEN WERDEN: Treffer prüft combat._trace geometrisch an der Körperachse (_targets), die abgeschaltete Bewegungskollision
## spielt dafür keine Rolle. Was Schüsse in den Schacht und aus ihm heraus aufhielt, war die Stadt-Kollision, die es dort optisch
## nicht gibt (Ground-Box y -1..0 ohne Loch, Kiosk-Gehäuse als voller Quader): script_shaft_has(p) sagt combat, ob ein solcher
## Treffer IM Schacht dieser Bahn liegt (Röhre um die Stufenläufe, SCRIPT_SHAFT_REACH; das Gehäuse SCRIPT_HOUSING_REACH), dann
## fliegt der Schuss hindurch. Wer gerade eine Bahn geht, steht in script_walkers (combat fragt nur, solange die Liste nicht leer ist).
## TOD AUF DER TREPPE: Die Leiche bleibt, wo sie starb (SCRIPT_PATH_DIED) – zusammengesackt und längs des Laufs auf die Stufen
## gelegt (_lie_on_script_path), OHNE Ragdoll: Unter den Stufen gibt es keine Kollision, und die Ground-Box (y -1..0) steckt im
## Schacht – Ragdoll-Körper darin würden von Jolt auf die Straße hinausgedrückt. Betäubung setzt weiter ans nähere Wegende.
const SCRIPT_PATH_NONE := 0      # kein Weg gelaufen bzw. er läuft noch
const SCRIPT_PATH_DONE := 1      # am Ende angekommen (auch: abgebrochen und ans Ende gesetzt)
const SCRIPT_PATH_BACK := 2      # abgebrochen und an den ANFANG zurückgesetzt
const SCRIPT_PATH_LEFT := 3      # beendet ohne Absetzen (von außen versetzt, cancel_script_path)
const SCRIPT_PATH_DIED := 4      # auf der Bahn gestorben: die Leiche liegt dort auf den Stufen
const SCRIPT_MIN_PACE := 1.0     # m/s: so langsam höchstens (speed_factor 0 einer Kolonne o. Ä. hielte sie sonst auf den Stufen fest)
const SCRIPT_SHAFT_REACH := 1.2  # Schacht = so weit (m, waagerecht) um die Stufenläufe: Bodentreffer darin lassen Schüsse durch
const SCRIPT_HOUSING_REACH := 2.4  # Kiosk-Gehäuse (Quader über dem Schacht): Treffer so nah an den Läufen lassen Schüsse durch
const SCRIPT_HOUSING_UP := 3.6   # ... bis so hoch (m) über dem Treppenkopf (Gehäusehöhe 2,45/3,1 m plus Luft)
## Alle Figuren, die gerade eine Bahn gehen (combat._trace fragt sie nur ab, solange die Liste nicht leer ist). Eintrag in
## follow_script_path, Austrag in _end_script_path; ungültige (freigegebene) Einträge überspringt der Leser.
static var script_walkers: Array = []
const SCRIPT_LOOK := 0.45        # Blickrichtung: Punkt so weit (m) voraus auf der Bahn
const SCRIPT_TURN := 9.0         # Drehrate zur Blickrichtung (Anteil je Sekunde, gekappt auf 1 je Bild)
const SCRIPT_STEEP := 0.15       # Abschnitt steiler als das (Höhe je waagerechtem Meter): Stufen -> speed, sonst flat_speed
const SCRIPT_JUMP := 0.5         # so weit (m) neben der zuletzt gesetzten Stelle: jemand anderes hat die Figur versetzt
const SCRIPT_BACK_SHARE := 0.6   # Abbruch vor diesem Anteil der Bahn: zurück an den Anfang, sonst ans Ende
signal script_path_done
var script_path_result := SCRIPT_PATH_NONE
var _script_on := false
var _script_pts := PackedVector3Array()
var _script_arc := PackedFloat32Array()     # Bahnlänge (3D) bis zu jedem Punkt
var _script_s := 0.0                        # zurückgelegte Bahnlänge
var _script_i := 0                          # Abschnitt, auf dem die Figur gerade ist (wächst nur)
var _script_speed := 1.4
var _script_flat := 1.4
## KEIN ÜBERHOLEN AUF DER BAHN (Integration 2026-10-20): Auf der Treppe ist die Kollision aus – eine Schnellere liefe durch die
## Vordere hindurch. passages.gd setzt darum JEDES Bild das Tempo der Figur vor ihr als Deckel (m/s, INF = frei); das eigene Tempo
## bleibt script_path_speed() (ein Doppelklick auf alle lässt die ganze Kolonne rennen, einer allein hinten bleibt hinter der Vorderen).
## follow_script_path und das Wegende setzen ihn zurück.
var script_pace_cap := INF
var _script_last := Vector3.INF             # zuletzt gesetzte Lage (Versetzen von außen erkennen)
var _script_avoid := true                   # Ausweichen vor dem Weg
var _script_max_dist := 3.0                 # nav_agent.path_max_distance vor dem Weg
var _script_shaft := PackedVector3Array()   # Stufenläufe samt Zwischenpodest (erster bis letzter steiler Abschnitt)
var _script_shaft_low := 0.0                # tiefster und höchster Punkt der Läufe (Höhenband von script_shaft_has)
var _script_shaft_top := 0.0

## HANG, KANTE, STURZ (Wunsch 2026-09-28: "wenn Hügel zu steil sind, darf der Agent nicht einfach hochlaufen – es gibt
## eine maximale Steigung; und er kann auch nicht einfach in einen Abgrund laufen"). Wer dem NavMesh folgt, ist schon
## geschützt: Das Netz endet an Config.WALK_MAX_SLOPE_DEG und an jeder Kante. Aber die Flucht (run_dir, "geradeaus weg"),
## der Psycho-Irrlauf und die Schübe des Ausweichsystems laufen OHNE Netz – und mit floor_max_angle 60° (Bordsteine
## zählen als Boden) liefen sie jeden Hang hinauf und über jede Gelände-, Brücken-, Deck- oder Dachkante.
## Die WACHE (_guard_ground) prüft deshalb vor den Füßen mit EINEM senkrechten Strahl: Fällt der Boden dort mehr als
## Config.WALK_MAX_DROP ab (oder fehlt ganz), ist das eine KANTE – zwei Seitenblicke schätzen ihre Richtung, die Figur
## gleitet an ihr entlang oder bleibt stehen. Steigt er steiler als Config.WALK_MAX_GRADE, geht es die Höhenlinie entlang
## statt hinauf. run_dir ändert die Wache nie (an einer Kante dreht die Flucht selbst ab, _run_steer), und
## Rückstoß, Sog, Explosion und Ragdoll kommen erst NACH der Wache dazu – wer weggeschleudert wird, darf fallen.
## Kosten: nur in der ZONE (Gelände, nahe einem Original-Deck oder selbst erhöht – gemessen im gestreuten 0,5-s-Takt von
## _watch_jam), nur alle GUARD_EVERY_* Physikschritte und sofort nach einer Wende. Flache Stadt ohne Decks: 0 Strahlen.
const GUARD_REACH_FREE := 0.45     # so weit vor den Füßen prüft ein Freiläufer (Flucht, Psycho) ...
const GUARD_REACH_SPEED := 0.12    # ... plus so viele Sekunden Vorlauf je m/s (6 m/s: 1,17 m, hält >= 0,87 m vor der Kante)
const GUARD_REACH_NAV := 0.35      # Netzläufer: weniger als die Erosion des NavMesh (0,5 m), Wegecken lösen nie aus
const GUARD_RAY_UP := 1.5          # Strahlstart über den Füßen: ein 54°-Anstieg beginnt noch darunter, ein 2,2-m-Deck darüber
const GUARD_EVERY_FREE := 3        # Physikschritte zwischen zwei Prüfungen eines Freiläufers ...
const GUARD_EVERY_NAV := 6         # ... und eines Netzläufers (nur erhöht: Brücke, Deck, Kübel, Skywalk)
const GUARD_TURN_COS := 0.94       # Wende über ~20°: sofort neu prüfen
const GUARD_SIDE_DEG := 50.0       # Seitenblicke an einer Kante (schätzen ihre Richtung)
const GUARD_WALL_NY := 0.1         # steiler als das ist eine Wand – die hält die Kollision auf, nicht die Wache
const GUARD_FLOOR_UPHILL := 0.2    # zu steiler Boden unter den Füßen: sperren, wenn die Bahn so viel bergauf zeigt (cos ~78°)
const GUARD_DOWN_MIN_NY := 0.766   # cos 40°: steiler bergab läuft niemand freiwillig (Flanke unter einer Kante)
const GUARD_AIR_GRACE := 0.25      # so lange nach dem Abheben prüft die Wache weiter (Kante am Rand einer Kuppe)
const GUARD_NEAR_DROP := 0.5       # Boden voraus so viel tiefer: jeden Physikschritt prüfen (Kante naht)
const GUARD_UPHILL_SHARE := 0.5    # zu steile Fläche voraus: gesperrt, sobald die Bahn mehr als halb so steil wie die Grenze
                                   # ansteigt (~13°) – fast längs der Höhenlinie bleibt frei, schräg hinauf nicht
const GUARD_ZONE_REACH := 6.0      # so nah an einem Original-Deck (auch Gleis, auch eingestürzt) gilt die Zone
const ELEVATED_ABOVE := 0.6        # so hoch über Terrain.ground_at gilt die Figur als erhöht (Wache auch auf dem Netz)
const FALL_REPATH := 1.0           # nach einem tieferen Sturz den Weg neu suchen (Zielhöhe über _jam_retarget)
const FALL_AIR_SHARE := 0.6        # Sturzschaden nur nach so viel der Freifallzeit in der Luft – Versetzen ist kein Sturz
const FALL_TELEPORT := 1.5         # m Höhensprung in EINEM Physikschritt: versetzt (Etage, Aufzug, Aussteigen), kein Fall – neu messen
const FALL_PASSED := 0.5           # so weit unter dem vorhergesagten Boden (Lücke, Schräge, Schwung zur Seite): noch einmal nachsehen
## Nur für A/B-Tests (aus = altes Verhalten) und Messungen: Zähler der Strahlen und ihrer Zeit (Tests setzen sie zurück).
static var guard_enabled: bool = true
static var guard_rays: int = 0
static var guard_usec: int = 0
static var _guard_query: PhysicsRayQueryParameters3D = null   # EIN Strahl-Objekt für alle, einmal angelegt (_guard_ray)
var _guard_tick := 0               # Countdown bis zur nächsten Prüfung (setup streut ihn nach Instanz-ID)
var _guard_dir := Vector3.ZERO     # Laufrichtung der letzten Prüfung
var _guard_block := Vector3.ZERO   # in diese Richtung geht es nicht weiter (Kantennormale oder bergauf); ZERO = frei
var _guard_stop := false           # Sackgasse an der Kante: stehen bleiben
var _guard_zone: bool = false      # in der Zone (siehe oben, _guard_refresh)
var _guard_indoor := false         # auf einer Etagenkarte: dort halten Wände und Brüstungen, keine Wache
var _elevated: bool = false        # deutlich über dem Boden (Brücke, Deck, Kübel, Skywalk)
var _airborne := false             # in der Luft (Sturzmessung, _fall_track)
var _fall_top := 0.0               # höchster Punkt dieses Flugs
var _air_time := 0.0               # Flugzeit
var _fall_last_y := 0.0            # Höhe im letzten Physikschritt der Messung (Versetzen erkennen, FALL_TELEPORT)
var _fall_floor := NAN             # vorhergesagter Boden dieses Sturzes (_fall_plunge, EIN Strahl); NAN = noch nicht nachgesehen

## Geh-Animation nur jeden n-ten Physik-Tick (activity_manager.gd setzt das nach dem Zoom: von weit oben sieht man
## die einzelnen Schritte nicht, die rund 30 Gelenk-Bewegungen je Figur kosten aber jeden Tick)
static var animation_stride := 1
## EIGENER ANIMATIONSTAKT (Plan „Lebendige Stadt“, AP1, 2026-10-20): activity_manager setzt ihn für wache Figuren AUSSERHALB des
## Bildausschnitts auf OFFSCREEN_STRIDE (nur jedes 4. Bild posiert), im Bild auf 1. Wirksam ist der gröbere von beiden,
## max(animation_stride, anim_stride_self) – in _on_velocity_computed, _script_step und im Ruhemodus gleich. Die ausgelassene
## Zeit nimmt _anim_delta mit (siehe _on_velocity_computed), die Schrittfolge bleibt also im Tempo.
var anim_stride_self := 1

## RUHEMODUS (Plan „Lebendige Stadt“, AP1): Wer mit Zweck steht – im Gesprächskreis, vor dem Schaufenster, auf der Bank –,
## braucht weder Wegsuche noch move_and_slide. Mit resting = true meldet _physics_process dem Ausweichsystem EINMAL Stillstand
## (der RVO-Agent bleibt an: Passanten weichen der stehenden Figur weiter aus) und posiert danach nur noch den Stand, höchstens
## jedes REST_STRIDE-te Bild (oder gröber: animation_stride, anim_stride_self). Keine Abfrage beim NavigationAgent, kein
## Festsitz-Wächter, keine Hang- und Kantenwache; der Rückruf des Ausweichsystems bewegt nichts (_on_velocity_computed).
## Im gestreuten JAM_SAMPLE-Takt EIN Bodenkontakt (move_and_slide einen Fingerbreit nach unten, _rest_floor): Stürzt die Brücke
## unter ihr ein, fällt die Figur wie jede andere.
## Der Modus FÄLLT VON SELBST DURCH (_rest_ok), solange etwas anderes die Figur bewegen oder jedes Bild posieren muss: liegt,
## Flucht (run_dir), Kampfschritt, Rückstoß, Sog, Psycho, in der Luft, Hocke, Zustoßen, Wurf, Zielen bzw. Blickzwang
## (facing_override), Schleifen, im Wagen. Ist das vorbei, steht sie ohne Zutun wieder im Ruhemodus. JEDER Laufbefehl (move_to)
## beendet ihn – wer die Figur wegschickt (Kontrolle, Pause, Stadtleben), muss nicht daran denken.
var resting := false
var _rest_on := false    # dieser Physikschritt lief im Ruhemodus (_on_velocity_computed bewegt dann nichts)
var _rest_target := Vector3.ZERO   # Laufziel beim Eintritt – setzt es jemand direkt um, ist der Ruhemodus vorbei
const REST_STRIDE := 2

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

## WEGSUCHEN DROSSELN (Leistungsumbau Welle B, Config.PATH_DEDUPE): NavigationAgent3D.set_target_position fordert IMMER einen neuen
## Weg an, auch für denselben Punkt (~0,4 ms je Suche auf der Stadtkarte). Viele Aufträge bestellen ihr Ziel alle 0,3–0,6 s neu
## (Kontrolle, Trupp, Gefolge, Polizei am Tatort). Liegt das neue Ziel höchstens DEDUPE_DIST (m, waagerecht; Höhe ±0,5 m) neben
## dem laufenden, kam das laufende vor höchstens DEDUPE_AGE_MS und ist der Weg noch nicht zu Ende (_nav_done), bleibt der alte Weg.
## Immer neu: Halt und Ziele in Reichweite (JAM_FAR), geänderte Ebenen, nach der Ankunft, Ruhemodus/Parken/Flucht/Kampfschritt
## (move_to beendet die – das muss wirken) und die Agenten des Spielers (jeder Klick und Auftrag gilt genau).
const DEDUPE_DIST := 1.0
const DEDUPE_SHARE := 0.15       # ... bei fernem Ziel dieser Anteil der Entfernung (20 m weg: 3 m) ...
const DEDUPE_DIST_MAX := 3.0     # ... höchstens so viel (Kämpfer bestellen ihre Feuerstellung alle 0,6 s neu)
const DEDUPE_AGE_MS := 2000
var _goal_ms := -100000
var _nav_done := false
static var path_dedupe_skips: int = 0

## KI-LOD (Leistungsumbau Welle B, Config.AI_LOD): Wer außerhalb des Bilds geht (anim_stride_self > 1) und nichts Besonderes tut
## (_lod_ok, Passanten überschreiben das), fragt den NavigationAgent nur jeden LOD_STRIDE-ten Physikschritt nach dem nächsten
## Wegpunkt und entscheidet nur dann (pedestrian: Ankunft, Warten, Festsitz – mit der aufgelaufenen Zeit _lod_dt). Dazwischen läuft
## er mit der zuletzt gerechneten Wunschgeschwindigkeit weiter (_lod_desired); move_and_slide, Schwerkraft und Animation laufen wie
## immer jeden Schritt. Ein neues Ziel (move_to) und jeder andere Bewegungszweig (Flucht, Kampfschritt, Umweg, Psycho) brechen
## den Takt sofort ab (_lod_valid). Bei 60 Hz und Stride 4 sind das 15 Entscheidungen je Sekunde – 4 cm Laufweg zwischen zweien.
const LOD_STRIDE := 4
var _lod_n := 0
var _lod_dt := 0.0
var _lod_skip_now := false           # dieser Physikschritt entscheidet nicht (gesetzt in _lod_step)
var _lod_valid := false              # der letzte volle Schritt lief über den Pfad und war nicht am Ende
var _lod_desired := Vector3.ZERO
## RVO-LOD (Config.RVO_LOD): Dieselben Figuren ohne Ausweichen, solange niemand näher als RVO_NEAR (m) ist – dann ruft
## _physics_process den Bewegungsteil (_on_velocity_computed) selbst auf, statt auf den Rückruf des Servers zu warten. Abgeschaltet
## wird nur, was dieser Schalter selbst abgeschaltet hat (_rvo_off): Fahrzeug, Pause, Innenräume schalten ihr Ausweichen weiter selbst.
const RVO_NEAR := 5.0
const RVO_NEAR_EVERY := 0.25         # s zwischen zwei Nachbarprüfungen (gestreut über _jam_clock)
var _rvo_off := false
var _rvo_alone := false
var _rvo_check := 0.0
## true: Diese Figur hat sich in DIESEM Physikschritt schon selbst bewegt (RVO-LOD) – der weiche Stoff (soft_coat) setzt dann keinen
## Vorhalt (der gilt nur, wenn der Navigations-Rückruf NACH seinem Tick bewegt).
var moved_own_tick := false
## Nachbarprüfung: crowd liefert eine Liste aller wachen Figuren (gesetzt von crowd/activity, null = keine Prüfung möglich)
static var lod_population: Array = []


## Kollision und NavigationAgent anlegen. Der Ursprung liegt an den Füßen.
## nav_layers bestimmt, welche Regionen die Figur benutzen darf (siehe Config.NAV_LAYER_*).
func setup(p_speed: float, body_radius: float, p_body_height: float, avoidance_radius: float, p_navigation: CityNavigation, nav_layers: int) -> void:
	speed = p_speed
	navigation = p_navigation
	body_height = p_body_height
	collision_layer = Config.LAYER_AGENTS
	# LAYER_RAILING kennt nur die Figur: Fensterbank und Dachbrüstung halten sie auf, Kugeln und Blicke
	# gehen hindurch (siehe config.gd). Ohne das wäre jedes Geländer wieder eine Wand.
	collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_RAILING
	# Wagen-Kästen (traffic._sync_bodies): Nur Figuren stoßen daran – niemand läuft mehr durch Autos (Nutzer 2026-11-11)
	if Config.VEHICLE_BODIES:
		collision_mask |= Config.LAYER_VEHICLE
	floor_max_angle = deg_to_rad(60.0)  # Bordsteinkanten zählen als Boden, nicht als Wand
	_body_r = body_radius

	var shape := CapsuleShape3D.new()
	shape.radius = body_radius
	shape.height = p_body_height
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position.y = p_body_height / 2.0
	add_child(collision)

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavigationAgent"
	# Dazu die Bits der lebenden begehbaren Original-Objekte (Brücken, Decks, Rampen: CityNavigation.object_layers) –
	# ohne sie endete jeder Weg am Fuß der Rampe.
	nav_agent.navigation_layers = navigation.object_layers(nav_layers) if navigation != null else nav_layers
	nav_agent.path_desired_distance = 0.6
	nav_agent.target_desired_distance = 0.4
	nav_agent.path_max_distance = 3.0
	# Eigene Wege ebenfalls ohne Polygon-Grenze (Vorgabe 4096): derselbe Engine-Fehler wie bei jam_path. Gesehen 10.11.2026
	# in Free Roam über die Wegsuche des Agenten selbst (pedestrian.gd:172, walker.gd:1034/1074), 9 Meldungen in einem Lauf.
	nav_agent.path_search_max_polygons = 0
	if Terrain.active:
		nav_agent.path_height_offset = TERRAIN_PATH_OFFSET
	nav_agent.avoidance_enabled = true
	nav_agent.radius = avoidance_radius
	nav_agent.height = Config.AGENT_HEIGHT
	nav_agent.max_speed = speed * 3.0  # Platz nach oben für Rennen (Panik, Überzeugte)
	nav_agent.neighbor_distance = 6.0
	nav_agent.time_horizon_agents = 1.2
	add_child(nav_agent)
	nav_agent.velocity_computed.connect(_on_velocity_computed)
	nav_agent.navigation_finished.connect(_on_navigation_finished)
	# Erster Messzeitpunkt gestreut (siehe JAM_SAMPLE): Der Trupp, die Startbevölkerung und eine geweckte Wache
	# entstehen je in EINEM Bild und hätten sonst für immer im selben Bild gemessen – und gleichzeitig festgesteckt.
	_jam_clock = randf() * JAM_SAMPLE
	_guard_tick = posmod(get_instance_id(), GUARD_EVERY_NAV)   # die Hang- und Kantenwache ebenso gestreut (GUARD_*)
	# FIGUREN BILLIGER ZEICHNEN (Config.FIGURE_SKIN): Passanten (mit Rolle) zeichnen ihren Körperkern als EIN gehäutetes Mesh
	# (figure_skin.gd); Agenten, Insassen und Vorschau-Figuren bleiben bei den starren Teilen.
	if not rig.is_empty() and get("role") is String and String(get("role")) != "":
		FigureSkin.attach(self, rig)


## Läuft die Figur gerade auf einer ETAGENKARTE (Innenraum) statt auf der Stadtkarte?
## Die Etagen haben eine eigene Navigationskarte (building_interiors.floor_map); wer dort läuft, ist drinnen.
func _on_floor_map() -> bool:
	if navigation == null or nav_agent == null:
		return false
	return nav_agent.get_navigation_map() != navigation.get_world_3d().navigation_map


## Wo die Figur für Sicht, Abstand und Zielen WIRKLICH ist. Ein Insasse steht mit seinem (unsichtbaren) Körper
## auf dem Boden unter dem Wagen (vehicle_control._update_occupants setzt y = 0) – im Flugwagen also 25 m unter
## dem, was man sieht und beschießt. Darum zählt für ihn der Wagen, knapp über dessen Mitte; sonst die Füße.
## in_vehicle ist untypisiert (Traffic.Car): Der Wagenknoten kann schon freigegeben sein (Wrack, abgeschleppt).
func presence_point() -> Vector3:
	if in_vehicle != null:
		var car_node = in_vehicle.node
		if car_node != null and is_instance_valid(car_node):
			var at: Vector3 = car_node.global_position
			return at + Vector3.UP * 0.5
	return global_position


## Das NavMesh liegt je nach Rundung bis zu 0,5 m über dem Boden. Godot misst die Ankunft im 3D-Abstand,
## deshalb bekommt das Ziel die Höhe der Figur -> Ankunft zählt waagerecht. Mit Gelände: siehe _goal_y.
func move_to(target: Vector3) -> void:
	if psycho_time > 0.0:
		return  # Psycho: der Irrlauf steuert, kein Befehl, kein Auftrag, keine KI (go_psycho)
	# Ein echter Befehl beendet Parken und Kampfschritt (siehe HOP_REACH) – und den Ruhemodus (siehe resting; wer ihn gleich danach
	# wieder setzt, ruht mit DIESEM Ziel: _rest_on aus, der Eintritt merkt es sich neu)
	var goal := Vector3(target.x, _goal_y(target), target.z)
	if Config.PATH_DEDUPE and _dedupe(goal):
		path_dedupe_skips += 1
		return   # fast dasselbe Ziel, Weg läuft noch: keine neue Wegsuche (siehe DEDUPE_DIST)
	resting = false
	_rest_on = false
	_lod_valid = false   # KI-LOD: neues Ziel -> im nächsten Schritt gleich neu entscheiden
	if parked:
		unpark()
	run_dir = Vector3.ZERO   # ein Laufziel beendet die Flucht ohne Navigation
	var old := nav_agent.target_position
	_has_goal = true
	# Ein wirklich neues Ziel: laufender Umweg vorbei, Zählung von vorn. Aufträge, die alle 0,5 s dasselbe
	# (wandernde) Ziel neu bestellen, brechen den Umweg dagegen nicht ab. EBENSO ein HALT – ein Ziel an der eigenen
	# Stelle, move_to(global_position): Bekehren, Ankunft der Polizei, "in Reichweite, stehen bleiben", Einsteigen,
	# Aufzug. Dessen altes Ziel lag oft keine 3 m entfernt (der Mensch, dem der Agent nachlief), und die Figur lief
	# nach dem Befehl noch bis zu 1,6 s seitwärts weiter und dann zurück – oder nach der Fahrt auf der neuen Etage.
	if Vector2(goal.x - old.x, goal.z - old.z).length() > JAM_KEEP \
			or Vector2(goal.x - global_position.x, goal.z - global_position.z).length() <= JAM_FAR:
		_detour_left = 0.0
		_jam_try = 0
	# Deck-Bits nachziehen: Seit dem letzten Befehl kann eine Brücke eingestürzt sein (ihr Bit ist dann aus
	# live_object_bits verschwunden), und einige Stellen setzen navigation_layers direkt, ohne die Bits (Polizei,
	# Passanten). Nur bei einer Änderung zuweisen – das fordert einen neuen Weg an, den das neue Ziel ohnehin braucht.
	if navigation != null:
		var want: int = navigation.object_layers(nav_agent.navigation_layers)
		if want != nav_agent.navigation_layers:
			nav_agent.navigation_layers = want
	nav_agent.target_position = goal
	_goal_ms = Time.get_ticks_msec()
	_nav_done = false


## Doppelter Laufbefehl ohne neuen Weg? (siehe DEDUPE_DIST)
func _dedupe(goal: Vector3) -> bool:
	if _nav_done or not _has_goal or parked or resting or _rest_on or run_dir != Vector3.ZERO or hop_goal.is_finite():
		return false
	if Time.get_ticks_msec() - _goal_ms > DEDUPE_AGE_MS or has_method("set_disguised"):
		return false
	var old := nav_agent.target_position
	var tol := clampf(DEDUPE_SHARE * Vector2(old.x - global_position.x, old.z - global_position.z).length(), DEDUPE_DIST,
			DEDUPE_DIST_MAX)
	if absf(goal.y - old.y) > 0.5 or Vector2(goal.x - old.x, goal.z - old.z).length() > tol:
		return false
	if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() <= JAM_FAR:
		return false
	return navigation == null or navigation.object_layers(nav_agent.navigation_layers) == nav_agent.navigation_layers


## Zielhöhe für den NavigationAgent: die eigene Höhe (die Ankunft zählt so waagerecht, siehe move_to). Mit GELÄNDE
## kommt der Höhenunterschied des Bodens zwischen Figur und Ziel dazu. Sonst läge ein Ziel 10 m bergauf 10 m unter
## dem Hang: Der NavigationServer rastet es auf den im RAUM nächsten Punkt des Netzes ein – am Hang oft Meter daneben
## oder auf der Straße darunter –, der Weg endete dort, und "arrived" kam am falschen Ort oder nie. Der Aufrufer
## liefert keine verlässliche Zielhöhe (viele Aufträge schicken y = 0), deshalb misst das Gelände. Auf der
## Etagenkarte ist der Boden eben, dort bleibt es bei der eigenen Höhe; auf einem Skywalk bleibt der Abstand zum
## Boden erhalten. Ohne Gelände genau die alte Rechnung.
## BEGEHBARE ORIGINAL-OBJEKTE (Brücken, Decks, Rampen – CityNavigation.deck_height_at): Ein Ziel AUF einem lebenden Deck
## (Klick auf die Brücke: y liegt nahe der Deckhöhe) behält dessen Höhe, sonst rastete es auf die Straße darunter ein.
## Steht die Figur selbst auf einem Deck oder Gleis und will woanders hin, ist das Ziel der BODEN dort – mit der eigenen
## Höhe (7 m) läge es in der Luft, der Server rastete es irgendwo ein, und die Ankunft im 3D-Abstand käme nie.
## Skywalks sind keine Decks: für sie gilt weiter die alte Rechnung; ein Ziel mit y = 0 heißt weiter "am Boden".
func _goal_y(target: Vector3) -> float:
	var y := global_position.y
	if _on_floor_map():
		return y
	if navigation != null:
		var deck: float = navigation.deck_height_at(target.x, target.z, target.y)
		if not is_nan(deck):
			return deck
		var mine: float = navigation.deck_height_at(global_position.x, global_position.z, global_position.y, false)
		if not is_nan(mine):
			return Terrain.ground_at(target.x, target.z)
	if Terrain.active:
		y += Terrain.ground_at(target.x, target.z) - Terrain.ground_at(global_position.x, global_position.z)
	return y


## Weg zu Ende. "arrived" nur, wenn die Figur wirklich am Ziel ist und nicht bloß an einem Umweg-Punkt vorbei.
func _on_navigation_finished() -> void:
	_nav_done = true   # nach der Ankunft gilt jeder neue Befehl wieder (PATH_DEDUPE)
	_jam_try = 0
	_detour_left = 0.0   # am Ziel (auch über den Umweg hinweg): kein Seitschritt mehr hinterher
	if _car_skip_keep > 0.0:
		nav_agent.path_desired_distance = _car_skip_keep   # WEGPUNKT IM WAGEN vorbei (CAR_STEER_SKIP): eigener Wert für den nächsten Weg
		_car_skip_keep = -1.0
	arrived.emit()


## Schwerkraft + Wunschgeschwindigkeit zum nächsten Pfadpunkt an den Server melden.
## Die Bewegung selbst folgt in _on_velocity_computed (mit Ausweichen).
func _physics_process(delta: float) -> void:
	if nav_agent == null:
		return
	if _script_on:
		_script_step(delta)   # Kiosktreppe (siehe SCRIPT_PATH_*): Bahn statt Navigation, Physik ruht
		return
	if psycho_time > 0.0:
		psycho_time -= delta
		if psycho_time <= 0.0 or is_dead:
			psycho_time = 0.0
			_psycho_over()
	if heave_time > 0.0:
		heave_time = maxf(heave_time - delta, 0.0)   # Wurf (haul_heave): vor dem Liegen-Ausstieg – läuft auch am Boden ab
	if is_down:
		_detour_left = 0.0   # nach dem Aufstehen kein alter Umweg, berechnet von einer ganz anderen Stelle aus
		_airborne = false    # Liegende und Ragdolls messen keinen Sturz (der Treffer hat schon gezählt)
		if hop_goal.is_finite():
			_finish_hop(2)   # betäubt oder tot: der Kampfschritt ist gescheitert (geparkt bleibt sie)
		if stunned():
			_animate_stunned(delta)  # Liegende animieren nicht – Betäubte sacken zusammen und stehen wieder auf
		return
	if resting and _rest_on and nav_agent.target_position != _rest_target:
		resting = false   # Laufziel von außen direkt umgesetzt (Tür-Umweg, combat): ein Befehl wie move_to – Ruhemodus vorbei
	if resting and _rest_ok():
		_rest_step(delta)   # Ruhemodus (siehe resting): stehen mit Zweck, ohne Navigation und move_and_slide
		return
	_rest_on = false
	if not is_on_floor():
		velocity.y -= _gravity * delta
		_fall_track(delta)
		if is_down:
			return   # im Fall gestorben (_fall_plunge): die Ragdoll übernimmt
	else:
		if _airborne:
			_fall_land()
			if is_down:
				return   # am Sturz gestorben: die Ragdoll übernimmt
		if _jam_retarget:
			# Nach dem Sprung vom Kübel: move_to hat das Ziel auf die ALTE Standhöhe gesetzt (Ankunft zählt sonst im
			# 3D-Abstand), 0,7 m höher als jetzt – der Weg wäre nie zu Ende und "arrived" käme nie. Ebenso nach einem
			# Sturz (_fall_land): Das Neusetzen sucht auch den Weg neu, der alte führte über das Deck.
			_jam_retarget = false
			var t := nav_agent.target_position
			nav_agent.target_position = Vector3(t.x, _goal_y(t), t.z)
			if parked:
				_park_target = nav_agent.target_position   # eigene Korrektur, kein fremdes Ziel: geparkt bleiben
	# Geparkt, und jemand hat das Laufziel direkt umgesetzt (Tür-Umweg in building_interiors, combat, Aufträge ohne
	# move_to): Das ist ein Befehl – Parken und Kampfschritt vorbei.
	if parked and nav_agent.target_position != _park_target:
		unpark()

	ground_pace = move_toward(ground_pace, _pace_goal, PACE_RATE * delta)
	gait = move_toward(gait, gait_goal, GAIT_RATE * delta)
	if _walk_only or pace_cap < NO_SPEED_CAP or haul_cap < NO_SPEED_CAP or _speed_cap < NO_SPEED_CAP:
		_update_speed_cap(delta)
	var desired := Vector3.ZERO
	var via_path := false    # KI-LOD: dieser Schritt lief über den Pfad (sonst gilt der Takt nicht mehr, _lod_valid)
	var running := false   # Flucht ohne Navigation in diesem Schritt (Fortschritts-Fenster, _run_steer)
	# IN DER HOCKE WIRD NICHT GELAUFEN: _pose_squat hält die Sohlen per IK auf ihrer Stelle – liefe der Körper
	# weiter, glitten die festgestellten Beine über den Boden (Prüfbefund 2026-09-25: Ablegen im Laufen,
	# Klick während der Hocke, Panik). Ein Laufbefehl wirkt nach dem Aufstehen; wer in Panik gerät, steht
	# sofort auf (Rest der Hocke = nur noch die Aufstehphase).
	var squatting := place_down > 0.0
	if squatting and (run_dir != Vector3.ZERO or psycho_time > 0.0):
		place_down = minf(place_down, SQUAT_UP * _squat)
	# Kampfschritt, aber etwas anderes hat übernommen (Flucht, Psycho, Hocke, Zustoßen, Halt, Wagen, weggebeamt):
	# gescheitert – sonst hinge er unbemerkt weiter und npc_tactics wartete auf ein Ende, das nie kommt.
	if hop_goal.is_finite() and (squatting or stab_time > 0.0 or psycho_time > 0.0 or run_dir != Vector3.ZERO
			or hold_still or in_vehicle != null or displaced):
		_finish_hop(2)
	if squatting or stab_time > 0.0 or heave_time > 0.0:
		pass   # Hocke, Zustoßen oder Wurf: stehen bleiben (der Ausfallschritt kommt über _shove)
	elif psycho_time > 0.0:
		if not hold_still:
			desired = _psycho_step(delta)
		_psycho_want = desired
		_detour_left = 0.0
		_direct = Vector3.ZERO  # alte Luftlinie drinnen würde sonst weiterfahren
	elif run_dir != Vector3.ZERO and not hold_still:
		_run_steer(delta)   # gegen etwas gelaufen: abdrehen (siehe RUN_*) – ändert höchstens run_dir, nie den Pfad
		desired = run_dir * speed * speed_factor * slow * ground_pace   # Flucht: geradeaus weg, der Pfad bleibt unberührt
		running = true
		_detour_left = 0.0   # und danach kein alter Umweg von der Stelle, an der die Panik begann
	elif hop_goal.is_finite():
		desired = _hop_step(delta)   # Kampfschritt (siehe HOP_REACH): geradeaus, ohne Navigation
		_hop_want = desired
		_detour_left = 0.0
	elif _detour_left > 0.0 and not hold_still:
		desired = _detour_step(delta)   # Umweg um eine Verstopfung (siehe JAM_SAMPLE)
	elif _lod_skip_now and _lod_valid and not hold_still and not parked:
		# KI-LOD: kein Entscheidungsschritt – mit dem zuletzt gerechneten Wunsch weiter (Tempo-Faktoren neu, Richtung alt)
		desired = _lod_desired * (speed * speed_factor * gait * slow * ground_pace)
		via_path = true
	elif navigation != null and navigation.is_ready() and not hold_still and not parked:
		_lod_valid = false
		via_path = true
		if not nav_agent.is_navigation_finished():
			var next_point := nav_agent.get_next_path_position()
			var to_next := next_point - global_position
			to_next.y = 0.0
			if to_next.length_squared() > 0.0001:
				_lod_desired = _car_steer(to_next.normalized(), next_point)   # vor einem Wagen abbiegen (CAR_STEER_*)
				desired = _lod_desired * speed * speed_factor * gait * slow * ground_pace
				_lod_valid = true
		else:
			# DRINNEN OHNE WEGPUNKT: Ein paar schwere Möbel können eine Ecke der Etage vom Netz abschneiden
			# (die Navigation stanzt sie aus) – der Server liefert dann gar keinen Pfad, und die Figur stünde
			# für immer still, obwohl das Ziel drei Meter weiter liegt. Auf der ETAGENKARTE läuft sie deshalb
			# die Luftlinie: Wände hält die Kollision auf, Möbel schiebt sie beiseite und tritt sie notfalls
			# weg (props.push_from). Draußen bleibt alles beim Alten – dort hieße kein Pfad, quer durch Häuser.
			var straight := nav_agent.target_position - global_position
			straight.y = 0.0
			if straight.length() > DIRECT_MIN_DISTANCE and _on_floor_map():
				desired = straight.normalized() * speed * speed_factor * gait * slow * ground_pace
				# AM AUSWEICHSYSTEM VORBEI: Vor einem Möbel gibt RVO die Geschwindigkeit 0 zurück (gemessen:
				# Wunsch 6,0 m/s, sicher 0,0 m/s) – genau in der Lage, in der die Figur hindurch MUSS.
				_direct = desired
	if not via_path:
		_lod_valid = false
	# STARK VERLETZT (oder Leiche schleifen, haul_cap): nur noch gehen. EINE Stelle für jede Art zu laufen (Weg, Umweg, Flucht, Psycho, Luftlinie drinnen):
	# der Wunschvektor wird nach ground_pace (Hang, Untergrund) gekappt, die Richtung bleibt. _direct und _psycho_want sind
	# Kopien davon, die RVO umgehen (siehe _on_velocity_computed) – sie müssen mit.
	if _speed_cap < NO_SPEED_CAP:
		var limit := _speed_cap * slow * ground_pace
		desired = desired.limit_length(limit)
		_direct = _direct.limit_length(limit)
		_psycho_want = _psycho_want.limit_length(limit)
		_hop_want = _hop_want.limit_length(limit)
	if running:
		_run_expect += desired.length() * delta   # gewollter Weg fürs Fortschritts-Fenster (nach Hang, Verletzung, Zeitlupe)
	# Wer läuft, hat Vorrang vor dem, der steht: Ein einzeln losgeschickter Agent kroch mit 0,8 statt 6 m/s durch
	# seine drei stehenden Kollegen (Aufstellung 1,5 m, Ausweichradius 0,5 – kein Durchkommen für RVO; gemessen
	# 1,0 m in 78 Physik-Ticks, alle vier zusammen 7,3 m). Mit niedrigerem Vorrang machen die Stehenden Platz.
	if desired.length_squared() > 0.0001:
		_pace_dir = desired.normalized()
	# Geparkt VOR is_navigation_finished prüfen: Die Abfrage rechnet den Weg träge neu (siehe HOP_REACH). Im LOD-Zwischenschritt
	# ist der Weg sicher nicht zu Ende (_lod_valid) – keine Abfrage.
	if desired.length_squared() <= 0.0001 or parked or (_lod_skip_now and _lod_valid) or not nav_agent.is_navigation_finished():
		_direct = Vector3.ZERO
	# Wer hockt, weicht nicht aus (die anderen gehen um ihn herum), sonst schöbe RVO ihn samt Beinen zur Seite
	var priority := 1.0 if desired.length_squared() > 0.0001 or squatting else IDLE_AVOIDANCE_PRIORITY
	if nav_agent.avoidance_priority != priority:
		nav_agent.avoidance_priority = priority
	if _rvo_lod(delta):
		moved_own_tick = true
		nav_agent.velocity = desired
		_on_velocity_computed(desired)   # RVO-LOD: ohne Ausweichen gleich hier bewegen (siehe RVO_NEAR)
	else:
		moved_own_tick = false
		nav_agent.velocity = desired  # löst velocity_computed aus
	_watch_jam(delta)


## KI-LOD-Takt dieses Physikschritts (siehe LOD_STRIDE). true = KEIN Entscheidungsschritt (_lod_skip_now); _lod_dt sammelt die
## Zeit, die der nächste Entscheidungsschritt verbucht (pedestrian). Außerhalb des LOD (Schalter aus, im Bild, _lod_ok nein) ist
## jeder Schritt ein Entscheidungsschritt mit _lod_dt = delta.
func _lod_step(delta: float) -> bool:
	_lod_dt += delta
	if not Config.AI_LOD or anim_stride_self <= 1 or not _lod_ok():
		_lod_n = 0
		_lod_skip_now = false
		return false
	_lod_n += 1
	if _lod_n >= LOD_STRIDE:
		_lod_n = 0
		_lod_skip_now = false
		return false
	_lod_skip_now = true
	return true


## Darf diese Figur gerade gröber entscheiden? Walker: nein (Agenten, Testfiguren). Passanten überschreiben das.
func _lod_ok() -> bool:
	return false


## Zeit für einen Entscheidungsschritt abholen (und den Topf leeren)
func _lod_take() -> float:
	var t := _lod_dt
	_lod_dt = 0.0
	return t


## RVO-LOD dieses Schritts (siehe RVO_NEAR): true = Ausweichen ist (von hier) aus, die Figur bewegt sich selbst.
func _rvo_lod(delta: float) -> bool:
	var want_off := Config.RVO_LOD and anim_stride_self > 1 and _lod_ok() and (_rvo_off or nav_agent.avoidance_enabled)
	if want_off:
		_rvo_check -= delta
		if _rvo_check <= 0.0:
			_rvo_check = RVO_NEAR_EVERY
			_rvo_alone = _nobody_near()
		want_off = _rvo_alone
	if want_off:
		if not _rvo_off:
			_rvo_off = true
			nav_agent.avoidance_enabled = false
		return true
	if _rvo_off:
		_rvo_off = false
		_rvo_check = 0.0
		if not nav_agent.avoidance_enabled:
			nav_agent.avoidance_enabled = true
	return false


## Ist ein anderer wacher Mensch näher als RVO_NEAR? (lod_population: wache Passanten + Agenten, vom Aktivitätsmanager je Takt gesetzt)
func _nobody_near() -> bool:
	var p := global_position
	var r2 := RVO_NEAR * RVO_NEAR
	for w in lod_population:
		if w == self or not is_instance_valid(w):
			continue
		var q: Vector3 = (w as Node3D).global_position
		var dx := q.x - p.x
		var dz := q.z - p.z
		if dx * dx + dz * dz < r2:
			return false
	return true


# ==============================================================================
#  RUHEMODUS (siehe resting)
# ==============================================================================

## Darf der Ruhemodus JETZT gelten? Nein, solange etwas die Figur bewegt oder jedes Bild posiert (siehe resting) – dann läuft dieser
## Physikschritt ganz normal, und danach ruht sie wieder. Nur Feldvergleiche, nichts davon fragt die Navigation.
func _rest_ok() -> bool:
	return run_dir == Vector3.ZERO and not hop_goal.is_finite() and psycho_time <= 0.0 and is_on_floor() \
			and _shove.length_squared() <= 0.0001 and _drag.length_squared() <= 0.0001 and place_down <= 0.0 \
			and stab_time <= 0.0 and heave_time <= 0.0 and not facing_override and not hauling and in_vehicle == null


## Ein Physikschritt im Ruhemodus: beim Eintritt EINMAL Stillstand ans Ausweichsystem melden (Vorrang wie ein Stehender: die
## anderen gehen herum), danach nur Gangart, Tempogrenze, Ausdauer im gestreuten Takt (_script_vitals) samt Bodenkontakt und den
## Stand posieren – höchstens jedes REST_STRIDE-te Bild (siehe anim_stride_self), die ausgelassene Zeit kommt mit.
func _rest_step(delta: float) -> void:
	if not _rest_on:
		_rest_on = true
		_rest_target = nav_agent.target_position
		velocity = Vector3.ZERO
		_direct = Vector3.ZERO
		_detour_left = 0.0
		_move_speed = 0.0
		if nav_agent.avoidance_priority != IDLE_AVOIDANCE_PRIORITY:
			nav_agent.avoidance_priority = IDLE_AVOIDANCE_PRIORITY
		nav_agent.velocity = Vector3.ZERO   # der Rückruf dazu bewegt nichts (_on_velocity_computed)
	_jam_for = 0.0
	_jam_from = global_position
	var tick := _jam_clock - delta <= 0.0   # _script_vitals zieht den Takt gleich nach: dann auch den Boden prüfen
	_script_vitals(delta)
	if tick:
		_car_free()   # im Kasten eines Wagens abgestellt? hinaus (AUS DEM WAGEN)
		_rest_floor()
	_anim_delta += delta * slow
	var frame := Engine.get_process_frames()
	var stride := maxi(maxi(animation_stride, anim_stride_self), REST_STRIDE)
	if frame != _anim_frame and (frame + get_instance_id()) % stride == 0:
		_anim_frame = frame
		_animate_walk(false, _anim_delta)
		_anim_delta = 0.0


## Bodenkontakt im Ruhemodus: einen Physikschritt lang einen Fingerbreit nach unten schieben (move_and_slide, ~40 µs, alle
## JAM_SAMPLE Sekunden). Steht die Figur noch, meldet is_on_floor() es weiter; fehlt der Boden (Einsturz), ist sie im nächsten
## Physikschritt in der Luft – _rest_ok fällt durch, Schwerkraft und Sturzmessung übernehmen.
func _rest_floor() -> void:
	velocity = Vector3(0.0, -1.0, 0.0)
	move_and_slide()
	velocity = Vector3.ZERO


# ==============================================================================
#  FESTGESTECKT (siehe JAM_SAMPLE)
# ==============================================================================

## Ein Schritt auf dem Umweg: direkt zum nächsten Wegpunkt. Vorbei, wenn der letzte erreicht ist, die Zeit um ist –
## oder der Umweg nicht mehr gilt: Er ist nur für ein FERNES Ziel DRAUSSEN da (wie _jam_wants_to_move). Ein Halt oder
## ein Ziel in Reichweite (auch direkt gesetzt, z. B. von building_interiors oder combat) und die Etagenkarte (nach
## Aufzug oder Tür) beenden ihn, statt die Figur weiter zu einem Punkt auf der Stadtkarte zu lenken.
func _detour_step(delta: float) -> Vector3:
	_detour_left -= delta
	var goal := nav_agent.target_position
	if _detour_left <= 0.0 or _detour_at >= _detour_path.size() or _flat_gap(goal, global_position) <= JAM_FAR \
			or _on_floor_map():
		_detour_left = 0.0
		return Vector3.ZERO
	var point: Vector3 = _detour_path[_detour_at]
	while _flat_gap(point, global_position) < JAM_DETOUR_REACH:
		_detour_at += 1
		if _detour_at >= _detour_path.size():
			_detour_left = 0.0
			return Vector3.ZERO
		point = _detour_path[_detour_at]
	var to := point - global_position
	to.y = 0.0
	return to.normalized() * speed * speed_factor * gait * slow * ground_pace


static func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Zieltempo nach Hang und Untergrund (siehe PACE_*): zwei Höhenwerte und ein Rasterfeld, alle JAM_SAMPLE Sekunden
func _ground_refresh() -> void:
	var goal := 1.0
	if in_vehicle == null and not _on_floor_map():
		var p := global_position
		var base := Terrain.ground_at(p.x, p.z) if Terrain.active else 0.0
		if p.y - base <= PACE_GROUND_REACH:
			if Terrain.active and _pace_dir != Vector3.ZERO:
				goal = _slope_pace(Terrain.slope_along(p, _pace_dir, 1.0))
			goal *= GroundSurface.pace_at(p.x, p.z)
	_pace_goal = goal


## Tempo-Anteil am Hang (Anstieg je Meter in Laufrichtung): abgeschwächte Tobler-Funktion, 1 auf der Ebene
static func _slope_pace(rise: float) -> float:
	var tobler := exp(-PACE_TOBLER * absf(rise + 0.05)) / PACE_TOBLER_FLAT
	return clampf(lerpf(1.0, tobler, PACE_SLOPE_BLEND if rise > -0.05 else PACE_SLOPE_BLEND_DOWN), PACE_MIN, PACE_MAX)


## Geglättetes ECHTES Tempo für Treffsicherheit und Ausdauer (m/s): dasselbe, das die Schrittanimation treibt (_stride_v,
## Glättung STRIDE_SMOOTH) – ohne Flackern zwischen Stehen, Gehen und Rennen, wenn RVO das Tempo im Gedränge zerhackt.
## Stand = 0 sofort (die Figur bremst ohne Anlauf). Liegende und Insassen eines Wagens: 0. Ohne Rig (Testfiguren): _move_speed.
func aim_speed() -> float:
	if is_down or in_vehicle != null:
		return 0.0
	if rig.is_empty():
		return _move_speed
	return _stride_v if _stride_on else 0.0


## Anteil der Lebenspunkte 0..1; Agent und Passant überschreiben das (die Felder gehören den Unterklassen).
func health_fraction() -> float:
	return 1.0


## Darf diese Figur rennen? Nein, wenn sie stark verletzt ist oder eine Leiche schleift (haul_cap) – agent.set_walking,
## squad.selection_can_run, Laufweg-Anzeige.
func can_run() -> bool:
	return not _walk_only and haul_cap >= NO_SPEED_CAP


## Höchsttempo aus dem eigenen Zustand (m/s, INF = keins): die strengere Grenze von Verletzung (INJURED_MAX_SPEED) und
## Schleifen (haul_cap). OHNE das Gruppentempo pace_cap – das leitet die Marschkolonne gerade hieraus ab (_sync_pace).
func max_pace() -> float:
	return minf(Config.INJURED_MAX_SPEED if _walk_only else INF, haul_cap)


## Streuungsstufe nach Tempo: x = Faktor auf die Waffenstreuung, y = fester Zuschlag in Grad. Stufenlos: stehen (bis
## AIM_STAND_SPEED) -> gehen (ab AIM_WALK_SPEED_FROM) -> eben bis AIM_WALK_SPEED_TO -> rennen (ab AIM_RUN_SPEED). Die
## Geh-Stufe ist ein Band, kein Punkt: Passanten gehen 2,2, Agenten 3,0 m/s – beide sollen „gehend“ sein.
static func aim_stage(v: float) -> Vector2:
	var stand := Vector2(Config.AIM_SPREAD_STAND, Config.AIM_ADD_STAND)
	var walk := Vector2(Config.AIM_SPREAD_WALK, Config.AIM_ADD_WALK)
	if v <= Config.AIM_STAND_SPEED:
		return stand
	if v < Config.AIM_WALK_SPEED_FROM:
		return stand.lerp(walk, inverse_lerp(Config.AIM_STAND_SPEED, Config.AIM_WALK_SPEED_FROM, v))
	if v <= Config.AIM_WALK_SPEED_TO:
		return walk
	var run := Vector2(Config.AIM_SPREAD_RUN, Config.AIM_ADD_RUN)
	if v < Config.AIM_RUN_SPEED:
		return walk.lerp(run, inverse_lerp(Config.AIM_WALK_SPEED_TO, Config.AIM_RUN_SPEED, v))
	return run


## Streuung (Grad) eines Schusses dieser Figur, wenn ihre Waffe `degrees` streut: Bewegungsstufe, dann Ausdauer, dann
## Verletzung, Deckel AIM_SPREAD_MAX (nie unter die Waffenstreuung selbst). Stehend, ausgeruht und gesund bleibt es
## genau `degrees`. NPC_SPREAD/FOLLOWER_SPREAD stecken schon in der Waffenstreuung der NPC (npc_combat._npc_stats).
func aim_spread(degrees: float) -> float:
	var stage := aim_stage(aim_speed())
	var out := degrees * stage.x + stage.y
	var tired := 1.0 - stamina
	out *= 1.0 + Config.AIM_STAMINA_PENALTY * tired * tired
	var frac := health_fraction()
	if frac < Config.AIM_INJURY_FROM:
		out *= lerpf(1.0, Config.AIM_INJURY_MAX, (Config.AIM_INJURY_FROM - maxf(frac, 0.0)) / Config.AIM_INJURY_FROM)
	return minf(out, maxf(Config.AIM_SPREAD_MAX, degrees))


## Ausdauer und Verletzung im 0,5-s-Takt (_watch_jam, gestreut über die Figuren – kein System je Bild): Rennen (echtes
## Tempo ab AIM_RUN_SPEED) zehrt, Gehen und Stehen erholen; JAM_SAMPLE ist hier die Zeit zwischen zwei Aufrufen.
func _vitals_refresh() -> void:
	var v := aim_speed()
	if v >= Config.AIM_RUN_SPEED:
		stamina = maxf(stamina - Config.STAMINA_RUN_DRAIN * JAM_SAMPLE * stamina_drain_mult, 0.0)
	elif stamina < 1.0:
		var rate := Config.STAMINA_REGEN_STAND if v < Config.AIM_STAND_SPEED else Config.STAMINA_REGEN_WALK
		stamina = minf(stamina + rate * JAM_SAMPLE * stamina_regen_mult, 1.0)
	_refresh_injury()


## Stark verletzt? Schwelle INJURED_FRACTION, zurück erst ab INJURED_RECOVER (z. B. nach einem Medikit; kein Flackern).
## Agent.health und Pedestrian.apply_damage rufen es sofort, sonst kommt es mit dem Takt. Die Begrenzung (_walk_only) setzt
## mit dem aktuellen Tempo an und bremst dann mit INJURED_BRAKE; brennende Figuren im Todeslauf (INJURED_BURN_RUNS) rennen.
func _refresh_injury() -> void:
	var frac := health_fraction()
	if _injured:
		_injured = frac < Config.INJURED_RECOVER
	else:
		_injured = frac <= Config.INJURED_FRACTION
	var limited := _injured and not (Config.INJURED_BURN_RUNS and has_meta("burning"))
	if limited == _walk_only:
		return
	_walk_only = limited
	_limp_side = (1.0 if randf() < 0.5 else -1.0) if limited else 0.0


## Wirksame Höchstgeschwindigkeit nachführen (nur aufgerufen, solange etwas begrenzt): Das Ziel ist die strengste von
## Verletzung und Schleifen (max_pace) und Gruppentempo (pace_cap). Beginnt eine Begrenzung, bremst die Figur vom aktuellen
## Tempo mit INJURED_BRAKE herunter (kein Ruck; wer zupackt, hockt und steht – da gilt sie sofort); eine Lockerung oder
## Aufhebung gilt sofort.
func _update_speed_cap(delta: float) -> void:
	var goal := minf(minf(max_pace(), pace_cap), NO_SPEED_CAP)
	if _speed_cap >= NO_SPEED_CAP:
		_speed_cap = NO_SPEED_CAP if goal >= NO_SPEED_CAP else maxf(_move_speed, goal)
	elif _speed_cap > goal:
		_speed_cap = maxf(_speed_cap - Config.INJURED_BRAKE * delta, goal)
	else:
		_speed_cap = goal


## Fortschritt messen (alle JAM_SAMPLE Sekunden) und bei Bedarf einen anderen Weg versuchen.
func _watch_jam(delta: float) -> void:
	_jam_clock -= delta
	if _jam_clock > 0.0:
		return
	# WEITERZÄHLEN statt neu setzen: Das hält den gestreuten Takt (setup) – mit "= JAM_SAMPLE" liefen Figuren, die im
	# selben Bild einmal gemessen hatten, von da an für immer gleich.
	_jam_clock += JAM_SAMPLE
	if _jam_clock <= 0.0:
		_jam_clock = JAM_SAMPLE
	_car_free()        # im Kasten eines Wagens? hinaus (AUS DEM WAGEN), im selben gestreuten Takt
	_guard_refresh()   # Zone der Hang- und Kantenwache im selben gestreuten Takt (siehe GUARD_*)
	_ground_refresh()  # Tempo nach Hang und Untergrund (siehe PACE_*)
	_vitals_refresh()  # Ausdauer und Verletzung (siehe stamina, _walk_only)
	var here := global_position
	if not _jam_wants_to_move():
		_jam_for = 0.0
		_jam_from = here
		return
	var wish := speed * speed_factor * gait * slow * ground_pace
	if _speed_cap < NO_SPEED_CAP:
		wish = minf(wish, _speed_cap * slow * ground_pace)   # Verletzte schaffen weniger: kein falscher Festsitz-Alarm
	var expected := wish * JAM_SAMPLE
	var moved := INF if not _jam_from.is_finite() else Vector2(here.x - _jam_from.x, here.z - _jam_from.z).length()
	_jam_from = here
	if expected < 0.4 or moved > expected * JAM_PROGRESS or _detour_left > 0.0:
		_jam_for = 0.0
		return
	_jam_for += JAM_SAMPLE
	if _jam_for < JAM_TIME:
		return
	var finished := nav_agent.is_navigation_finished()
	if not _jam_token(JAM_HOP_COST if finished else 1.0):
		return   # Budget leer oder dieses Bild schon vergeben: im nächsten Takt noch einmal (die Zeit zählt weiter)
	_jam_for = 0.0
	if finished:
		_try_hop()
	else:
		_start_detour()


## Will die Figur gerade irgendwohin, wo sie noch nicht ist? Alles, was sie absichtlich festhält, zählt nicht.
func _jam_wants_to_move() -> bool:
	if hold_still or is_down or displaced or in_vehicle != null or place_down > 0.0 or run_dir != Vector3.ZERO \
			or psycho_time > 0.0 or heave_time > 0.0:
		return false
	if parked:
		return false   # geparkt oder im Kampfschritt: Das alte Ziel gilt nicht (siehe HOP_REACH)
	if navigation == null or not navigation.is_ready() or _on_floor_map():
		return false
	var goal := nav_agent.target_position
	if not _has_goal and goal == Vector3.ZERO:
		return false   # noch nie ein Ziel (siehe _has_goal); wer target_position direkt setzt, zählt trotzdem
	if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() <= JAM_FAR:
		return false
	return not (_jam_given_up.is_finite() and goal.distance_to(_jam_given_up) < 0.5)


## Gemeinsames Budget für die Wegsuchen der Befreiung (cost Marken). Agenten des Spielers (set_disguised gibt es nur
## dort) überspringen das Budget, aber nicht die Grenze von EINER Abfrage je Physikbild: Das Budget begrenzte nur die
## Rate – bis zu JAM_BURST Inselprüfungen (~1,4 ms je Stück) plus alle vier Agenten konnten im selben Bild landen.
## Wer hier leer ausgeht, behält seine Zeit (_jam_for) und fragt im nächsten Messtakt wieder.
func _jam_token(cost: float) -> bool:
	if _nav_query_frame() == _jam_frame:
		return false
	var now := Time.get_ticks_msec()
	_jam_tokens = minf(JAM_BURST, _jam_tokens + float(now - _jam_stamp) * 0.001 * JAM_RATE)
	_jam_stamp = now
	if not has_method("set_disguised"):
		# EINE Marke genügt, auch für die teure Inselprüfung (cost 2): Sie zahlt den Rest als Schuld, die das Budget
		# später abträgt. Mit "_jam_tokens < cost" erreichte der Topf die 2,0 nie – jede billige Anfrage (Umweg, 1,0)
		# nahm ihn vorher wieder leer. Gemessen 2026-10-01 (60 Fraktionsmitglieder gleichzeitig verklemmt): Marken
		# 0,25..0,95, Befreiungsversuche 0, drei Figuren standen die ganzen 60 s auf einer Kübelinsel (Weg zu Ende).
		if _jam_tokens < minf(cost, 1.0):
			return false
		_jam_tokens -= cost
	return claim_nav_query()


## EINE NAVIGATIONSABFRAGE JE PHYSIKBILD – für alle, die sich daran halten: die Befreiung (_jam_token) und die
## Laufbefehle von npc_tactics (die zählen ihre Rate selbst und fragen hier nur das Bild an). true: Dieses Bild gehört
## dem Aufrufer, und es ist für alle anderen vergeben. Aus _process gerufen (npc_tactics) zählt das NÄCHSTE Physikbild:
## Ein move_to rechnet seinen Weg erst dort (der NavigationAgent sucht träge, beim nächsten is_navigation_finished).
static func claim_nav_query() -> bool:
	var frame := _nav_query_frame()
	if frame == _jam_frame:
		return false
	_jam_frame = frame
	return true


## WEGSUCH-EIMER (Plan „Lebendige Stadt“, AP1, 2026-10-20): gemeinsames Budget für die Wegsuchen des UMHERLAUFENS – das neue Ziel
## eines Passanten (pedestrian._pick_new_target, auch der Hostessen-Zweig mit closest_point) und das Stadtleben (city_life). Vorher
## ohne jedes Budget: Ein Kameraschwenk weckte mehrere Figuren in einem Takt, und jede, deren Weg zu Ende war, fragte im selben Bild
## einen Weg an (~0,7 ms je Stück). Muster wie _jam_token, aber ein EIGENER Topf (PATH_RATE Marken je Sekunde, höchstens PATH_BURST
## auf Vorrat); die Grenze von EINER Abfrage je Physikbild teilt er mit der Befreiung (claim_nav_query). true: Marke und Bild gehören
## dem Aufrufer – er setzt jetzt sein Ziel (move_to). false: jetzt nicht; der Passant schaut sich kurz um und fragt dann wieder.
## path_tokens_used zählt die vergebenen Marken (Messung: activity_manager.stats["path_tokens"]).
const PATH_RATE := 5.0
const PATH_BURST := 3.0
static var _path_tokens := PATH_BURST
static var _path_stamp := 0
static var path_tokens_used: int = 0


static func path_token() -> bool:
	if _nav_query_frame() == _jam_frame:
		return false   # dieses Physikbild hat schon eine Abfrage (Befreiung, Kampfschritt, anderer Passant)
	var now := Time.get_ticks_msec()
	_path_tokens = minf(PATH_BURST, _path_tokens + float(now - _path_stamp) * 0.001 * PATH_RATE)
	_path_stamp = now
	if _path_tokens < 1.0 or not claim_nav_query():
		return false
	_path_tokens -= 1.0
	path_tokens_used += 1
	return true


## Das Physikbild, in dem eine jetzt ausgelöste Wegsuche läuft (siehe claim_nav_query)
static func _nav_query_frame() -> int:
	var frame := Engine.get_physics_frames()
	return frame if Engine.is_in_physics_frame() else frame + 1


## Umweg quer zur Laufrichtung: rechts, links, weiter rechts, weiter links (JAM_DETOURS), jeweils etwas zurück.
## EINE Wegsuche dorthin auf den EIGENEN Ebenen der Figur, ohne Innenräume. Der alte Weg – den Punkt mit
## map_get_closest_point einrasten, sonst den rohen Punkt nehmen, und dann die Luftlinie – kannte weder Ebenen noch
## Wände: Der Gehweg ist zwischen Bordstein und Fassade nur ~2,5 m breit, jeder zweite Umweg zeigte auf die Fahrbahn
## (das Straßennetz beginnt genau am Bordstein, ein Passant rastete dort ein und stand im Verkehr) oder auf die
## Fassade (Erdgeschoss-Streifen und Türdurchgänge liegen auf der Stadtkarte: Die Figur rieb 1,6 s an der Wand, oder
## ein Agent ging durch die Tür – Einbruch gemeldet, in einer Zentrale Alarm). Ohne NAV_LAYER_INTERIOR endet der Weg
## zur Fassade auf dem Gehweg davor, zur Fahrbahn für Passanten an der Gehwegkante (Agenten dürfen auf die Straße).
## Verworfen wird: Wegstart weit weg (die Figur steht nicht auf eigenem Netz, z. B. im Türdurchgang), ein zu kurzer
## Umweg (die Seite ist zu) und ein krummer (er führte ums Haus herum). Dann gleich die andere Seite (_skip_detour).
func _start_detour() -> void:
	var ahead := nav_agent.get_next_path_position() - global_position
	ahead.y = 0.0
	if ahead.length_squared() < 0.01:
		ahead = nav_agent.target_position - global_position
		ahead.y = 0.0
	if ahead.length_squared() < 0.01:
		return
	ahead = ahead.normalized()
	var side := ahead.cross(Vector3.UP)
	var index := _jam_try % JAM_DETOURS.size()
	var side_sign := 1.0 if index % 2 == 0 else -1.0
	_jam_try += 1
	# Ohne Innenräume und ohne eingestürzte Decks (move_to streicht deren Bits erst beim nächsten Befehl)
	var layers: int = nav_agent.navigation_layers & ~Config.NAV_LAYER_INTERIOR & ~navigation.dead_object_bits
	if layers == 0:
		return
	var spot := global_position + side * float(JAM_DETOURS[index]) * side_sign - ahead * JAM_BACK
	var path := jam_path(nav_agent.get_navigation_map(), global_position, spot, layers)
	if path.size() < 2:
		_skip_detour(side_sign > 0.0)
		return
	var start: Vector3 = path[0]
	var end: Vector3 = path[path.size() - 1]
	var straight := _flat_gap(end, global_position)
	var length := 0.0
	for i in range(1, path.size()):
		length += _flat_gap(path[i], path[i - 1])
	if _flat_gap(start, global_position) > JAM_DETOUR_ON_NET or straight < JAM_DETOUR_MIN \
			or length > straight * JAM_DETOUR_BEND:
		_skip_detour(side_sign > 0.0)
		return
	_detour_path = path
	_detour_at = 0
	_detour_left = JAM_DETOUR_TIME


## WEGSUCHE DER BEFREIUNG (Umweg, Inselsprung): wie map_get_path(map, from, to, true, layers), aber ohne dessen feste
## Grenze von 4096 Polygonen. UMGEHUNG EINES ENGINE-FEHLERS (Godot 4.8 beta2, im master ebenso): Ist das Ziel unerreichbar,
## sucht nav_mesh_queries_3d.cpp (_query_task_build_path_corridor) ein zweites Mal, zum erreichbaren Polygon am nächsten
## am Ziel, zählt dabei aber die Schritte der ersten Suche weiter. Erschöpft die erste Suche ihre Insel knapp unter der
## Grenze, leert die Grenze die zweite: "Invalid navigation index or connection pointers", und statt des Wegs kam ein
## Stummel im Startpolygon (Inselsprung gab auf, Umweg ging nur geradeaus). Free Roam traf es, weil seine Gehweg-Insel
## (Layer 1) 4087 bis 4095 Schritte braucht. Ohne Grenze endet die Suche an der Größe der Insel; gemessen gleich teuer
## (Stresstest tools/nav, 09.11.2026). Ein Parameter-Paar für alle (wie _run_ray), die Wege laufen im Hauptthread.
## Auch die Einzelproben anderer Systeme fragen hierüber (street_crime, faction_squads, remote_bombs, power_repair,
## building_interiors, nav_check): Ihre Masken 1 und 5 trafen denselben Fehler (10.11.2026).
static var _jam_query: NavigationPathQueryParameters3D = null
static var _jam_result: NavigationPathQueryResult3D = null


static func jam_path(map: RID, from: Vector3, to: Vector3, layers: int) -> PackedVector3Array:
	if _jam_query == null:
		_jam_query = NavigationPathQueryParameters3D.new()
		_jam_query.pathfinding_algorithm = NavigationPathQueryParameters3D.PATHFINDING_ALGORITHM_ASTAR
		_jam_query.path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_CORRIDORFUNNEL
		_jam_query.metadata_flags = NavigationPathQueryParameters3D.PATH_METADATA_INCLUDE_NONE
		_jam_query.path_search_max_polygons = 0   # 0 = unbegrenzt (siehe oben)
		_jam_result = NavigationPathQueryResult3D.new()
	_jam_query.map = map
	_jam_query.start_position = from
	_jam_query.target_position = to
	_jam_query.navigation_layers = layers
	# Ergebnis leeren: Bei ungültiger Karte bricht query_path vor dem Schreiben ab – ohne reset() käme sonst der Weg der
	# vorigen Abfrage zurück (map_get_path lieferte dann einen leeren Weg).
	_jam_result.reset()
	NavigationServer3D.query_path(_jam_query, _jam_result)
	return _jam_result.path


## Auf dieser Seite kein brauchbarer Umweg. War es die erste Seite eines Paars, im nächsten Messtakt gleich die andere
## statt erst nach JAM_TIME – aber nur die eine: Wer nirgends Platz hat, zehrt nicht jeden Takt vom Budget.
func _skip_detour(first_side: bool) -> void:
	if first_side:
		_jam_for = JAM_TIME - JAM_SAMPLE


## Weg zu Ende, Ziel noch weit: abgeschnitten (Insel)? Dann an den erreichbaren Punkt springen. Sonst ist das Ziel
## nicht erreichbar – für dieses Ziel nicht noch einmal prüfen.
func _try_hop() -> void:
	var map := nav_agent.get_navigation_map()
	var goal := nav_agent.target_position
	# Vom Ziel aus – die Wegsuche rastet ihren Start selbst ein, und anders als closest_point auf den Ebenen der
	# Figur. Das closest_point(goal) davor war eine doppelte Abfrage (~0,7 ms) ohne Nutzen.
	# GESCHLOSSENE DURCHGÄNGE (Tor, Barrikade – mission_objects) gehören dagegen HINEIN: Ihr Loch im Netz ist nur so
	# breit wie das Tor. Ohne sie endete die Suche vom Ziel aus an der anderen Lochkante, keine 4 m entfernt – die Figur
	# spränge durch das geschlossene Tor. Mit ihnen reicht der Weg bis zu ihr: kein Sprung, sie gibt für dieses Ziel auf
	# und läuft weiter, sobald es aufgeht (mission_objects._queue_reopen -> reopen_path).
	var closed := _closed_passage_bits()
	var layers: int = (nav_agent.navigation_layers | closed) & ~(navigation.dead_object_bits & ~closed)   # nicht über eingestürzte Decks
	var path := jam_path(map, goal, global_position, layers)
	if not path.is_empty():
		var landing: Vector3 = path[path.size() - 1]
		var mine := NavigationServer3D.map_get_closest_point(map, global_position)
		var hop := Vector2(landing.x - global_position.x, landing.z - global_position.z).length()
		# Nie mehr als Config.WALK_MAX_DROP hinauf oder hinunter versetzen: Vom Kübel (0,75 m) auf den Gehweg ja – aber
		# kein Sprung von der Straße auf eine Brücke oder ein Deck, und keiner von dort hinunter (wer oben abgeschnitten
		# ist, bleibt oben, statt 7 m tiefer zu erscheinen).
		# NIE DURCH EINE HAUSWAND (Etappe 4, versiegelte Häuser): Das Erdgeschoss eines Hauses ohne offene Straßentür liegt als
		# Insel ohne Türpolygon auf der Stadtkarte (building_interiors._build_navigation, with_door false). Ein Klick hinein
		# endete vor der zugemauerten Tür, und diese Inselprüfung setzte den Agenten 2,3 m weit DURCH die Wand auf die Insel
		# (gemessen im Abnahmelauf Etappe 4). Ein Landepunkt im Grundriss eines anderen Hauses als des eigenen ist nie ein
		# Kübelrand – dann ist das Ziel eben nicht erreichbar.
		if interiors != null and is_instance_valid(interiors) and landing.distance_to(mine) > JAM_CUT_OFF:
			var into: Variant = interiors.building_at(landing)
			if into != null and into != interiors.building_of(self):
				_jam_given_up = goal
				return
		if landing.distance_to(mine) > JAM_CUT_OFF and hop <= JAM_HOP \
				and absf(landing.y - global_position.y) <= Config.WALK_MAX_DROP:
			global_position = landing   # das Netz liegt knapp über dem Belag, die Schwerkraft setzt sie ab
			velocity = Vector3.ZERO
			nav_agent.target_position = goal   # Weg von der neuen Stelle aus neu berechnen
			_jam_retarget = true               # Zielhöhe nachziehen, sobald sie steht
			return
	_jam_given_up = goal


## Bits aller geschlossenen Durchgänge (city_navigation.add_passage) – nur für Figuren, die draußen laufen (wie
## object_layers). Ein paar Dutzend höchstens, und nur bei der seltenen Sprungsuche gefragt.
func _closed_passage_bits() -> int:
	if navigation == null or (nav_agent.navigation_layers & (Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD)) == 0:
		return 0
	var bits := 0
	for i in navigation.passage_count():
		if not navigation.is_passage_open(i):
			bits |= navigation.passage_bit(i)
	return bits


## Ein Durchgang ist aufgegangen oder ein Deck wieder da (mission_objects._queue_reopen). Wer mit fertigem Weg noch weit
## vor seinem Ziel steht – der Weg endete am geschlossenen Tor –, holt sich die Objekt-Bits: Die Zuweisung fordert einen
## neuen Weg zum ALTEN Ziel an (target_position bleibt, eine Marschkolonne erkennt ihre Glieder weiter daran), und das
## Aufgeben für dieses Ziel (_jam_given_up) gilt nicht mehr. Rückgabe: ob neu geplant wird (für die Drosselung).
func reopen_path() -> bool:
	if parked:
		return false   # geparkt: kein is_navigation_finished, das den alten Weg neu rechnete (siehe HOP_REACH)
	if navigation == null or not nav_agent.is_navigation_finished():
		return false
	var given_up := _jam_given_up
	_jam_given_up = Vector3.INF
	if not _jam_wants_to_move():
		_jam_given_up = given_up
		return false
	var want: int = navigation.object_layers(nav_agent.navigation_layers)
	if want == nav_agent.navigation_layers:
		_jam_given_up = given_up   # nichts Neues für sie – das Ziel bleibt so unerreichbar wie vorher
		return false
	nav_agent.navigation_layers = want
	_jam_for = 0.0
	return true


# ==============================================================================
#  KAMPFSCHRITT / PARKEN (siehe HOP_REACH)
# ==============================================================================

## Stehen bleiben, ohne ein neues Laufziel zu setzen – keine Abfrage beim NavigationServer. Ein laufender Kampfschritt
## endet dabei (hop_result bleibt, wie er war).
func park() -> void:
	hop_goal = Vector3.INF
	parked = true
	_park_target = nav_agent.target_position
	_detour_left = 0.0
	_direct = Vector3.ZERO


## Parken beenden: Die Figur läuft wieder ihrem Laufziel nach (das alte, falls niemand ein neues gesetzt hat).
func unpark() -> void:
	parked = false
	hop_goal = Vector3.INF
	_park_target = Vector3.INF
	_jam_for = 0.0
	_jam_from = global_position


## Kampfschritt zu point mit pace_ms m/s, höchstens max_time Sekunden. Den Punkt hat der Aufrufer geprüft; hier wird
## nur abgelehnt, was gerade nicht laufen kann. Danach geparkt (auch wenn er scheitert). false: nicht möglich.
func hop_to(point: Vector3, pace_ms: float, max_time: float) -> bool:
	if is_dead or is_down or psycho_time > 0.0 or in_vehicle != null or displaced or hold_still:
		return false
	if place_down > 0.0 or stab_time > 0.0 or run_dir != Vector3.ZERO or pace_ms <= 0.0:
		return false
	var y := global_position.y
	if Terrain.active and not _on_floor_map():
		y += Terrain.ground_at(point.x, point.z) - Terrain.ground_at(global_position.x, global_position.z)
	hop_goal = Vector3(point.x, y, point.z)
	hop_pace = pace_ms
	hop_result = 0
	_hop_left = maxf(max_time, HOP_PROBE)
	_hop_probe = HOP_PROBE
	_hop_mark = global_position
	parked = true
	_park_target = nav_agent.target_position
	_detour_left = 0.0
	_direct = Vector3.ZERO
	hops_started += 1
	return true


## Kampfschritt abbrechen; die Figur bleibt geparkt stehen.
func end_hop() -> void:
	hop_goal = Vector3.INF


func is_hopping() -> bool:
	return hop_goal.is_finite()


## Kampfschritt beenden mit Ergebnis (1 angekommen, 2 gescheitert)
func _finish_hop(result: int) -> void:
	hop_goal = Vector3.INF
	hop_result = result
	if result == 2:
		hops_failed += 1


## Ein Physikschritt des Kampfschritts: Wunschgeschwindigkeit geradeaus zum Punkt. Angekommen in HOP_REACH; gescheitert,
## wenn die Zeit um ist, wenn je HOP_PROBE kaum etwas vorangeht (Wand, Gedränge, Möbel) oder wenn eine Figur, die nur
## den Gehweg kennt, über den Bordstein träte (npc_tactics prüft Start und Ziel – das hier fängt Abdrängen durch RVO ab).
func _hop_step(delta: float) -> Vector3:
	_hop_left -= delta * maxf(slow, 0.05)   # Zeitlimit im Takt der Bewegung (Stasisfeld: langsam statt abgebrochen)
	var to := hop_goal - global_position
	to.y = 0.0
	var dist := to.length()
	if dist <= HOP_REACH:
		_finish_hop(1)
		return Vector3.ZERO
	if _hop_left <= 0.0:
		_finish_hop(2)
		return Vector3.ZERO
	var brake := clampf(dist / HOP_BRAKE, 0.35, 1.0)
	_hop_probe -= delta
	if _hop_probe <= 0.0:
		_hop_probe += HOP_PROBE
		var moved := _flat_gap(global_position, _hop_mark)
		_hop_mark = global_position
		var expected := minf(hop_pace, _speed_cap) * slow * ground_pace * brake * HOP_PROBE
		if moved < expected * HOP_PROGRESS:
			_finish_hop(2)
			return Vector3.ZERO
	var dir := to / dist
	if (nav_agent.navigation_layers & Config.NAV_LAYER_ROAD) == 0 and not _on_floor_map():
		if _on_walkway(global_position) and not _on_walkway(global_position + dir * 0.5):
			_finish_hop(2)
			return Vector3.ZERO
	return dir * hop_pace * slow * ground_pace * brake


# ==============================================================================
#  TREPPE: GESKRIPTETER WEG (siehe SCRIPT_PATH_*)
# ==============================================================================

## Die Bahn points (Welt, Füße) entlanggehen – im Tempo script_path_speed() (seit 2026-10-20, siehe TEMPO WIE DRAUSSEN); speed_ms
## (Stufen) und flat_speed (<= 0: wie speed_ms, flache Stücke) gelten nur noch für Figuren ohne eigenes Tempo (speed <= 0) und
## müssen > 0 sein. Der erste Punkt sollte die eigene Lage sein, sonst geht die Figur zuerst geradeaus dorthin. false = jetzt nicht
## (tot, liegt, im Wagen, weggebeamt, Bahn zu kurz). Ein laufender Weg wird ersetzt, ohne script_path_done.
func follow_script_path(points: PackedVector3Array, speed_ms: float, flat_speed := 0.0) -> bool:
	if nav_agent == null or is_dead or is_down or in_vehicle != null or displaced or not is_inside_tree() or speed_ms <= 0.0:
		return false
	var pts := PackedVector3Array([global_position])
	for p: Vector3 in points:
		if p.is_finite() and p.distance_to(pts[pts.size() - 1]) > 0.02:
			pts.append(p)
	if pts.size() < 2:
		return false
	var arc := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		arc.append(arc[i - 1] + pts[i - 1].distance_to(pts[i]))
	if not _script_on:
		_script_avoid = nav_agent.avoidance_enabled
		_script_max_dist = nav_agent.path_max_distance
	# Halt wie beim Einsteigen in den Aufzug (Pfad zu Ende – agent_paths zeichnet keine Linie, die Marschkolonne gibt die Figur
	# frei: ihr Ziel ist nicht mehr das von der Kolonne gegebene). Danach rechnet die Navigation nichts mehr: Der Weg führt
	# unter den Gehweg, weit weg vom Pfad – path_max_distance verhindert eine neue Wegsuche bei jeder Abfrage.
	# Die GANGART bleibt: Dieser Halt ist kein neuer Auftrag (agent.move_to stellte ohne click_scope auf Rennen) – wer gehend an
	# die Tür kam, geht auch die Treppe (script_path_speed).
	var keep_gait := gait_goal
	move_to(global_position)
	gait_goal = keep_gait
	if hop_goal.is_finite():
		_finish_hop(2)
	_end_stab()
	end_squat()
	_detour_left = 0.0
	_direct = Vector3.ZERO
	_shove = Vector3.ZERO
	_drag = Vector3.ZERO
	_airborne = false
	velocity = Vector3.ZERO
	nav_agent.velocity = Vector3.ZERO
	nav_agent.avoidance_enabled = false
	nav_agent.path_max_distance = 1.0e6
	var shape := get_node_or_null("Collision")
	if shape != null:
		shape.set_deferred("disabled", true)
	_script_pts = pts
	_script_arc = arc
	_script_s = 0.0
	_script_i = 0
	_script_speed = speed_ms
	_script_flat = flat_speed if flat_speed > 0.0 else speed_ms
	script_pace_cap = INF
	_script_last = global_position
	_script_measure_shaft()
	script_path_result = SCRIPT_PATH_NONE
	_script_on = true
	if not script_walkers.has(self):
		script_walkers.append(self)
	return true


## Tempo (m/s), mit dem diese Figur mit ihrer AKTUELLEN Gangart draußen liefe: speed × speed_factor × gait (Agent: gehend 3,0,
## rennend 6,0), gedeckelt von _speed_cap (Verletzung, Schleifen, Gruppentempo) – ohne Zeitlupe (die rechnet _script_step dazu)
## und ohne Hang/Untergrund (ground_pace gilt für Gelände, nicht für Stufen). Nie unter SCRIPT_MIN_PACE. Die geskriptete Bahn
## (Kiosktreppe) läuft mit genau diesem Tempo; passages.gd darf es für Kolonnenabstände fragen.
func script_path_speed() -> float:
	var pace := speed * speed_factor * gait
	if _speed_cap < NO_SPEED_CAP:
		pace = minf(pace, _speed_cap)
	return maxf(pace, SCRIPT_MIN_PACE)


## Stufenläufe der Bahn merken (für script_shaft_has): vom ersten bis zum letzten steilen Abschnitt (SCRIPT_STEEP), der unter die
## Straße führt – das Zwischenpodest liegt dazwischen. Flache Wege davor (Gehweg, um die Kioskecke), der kleine Absatz an der
## Kiosktür (KIOSK_SHAFT_Y, sonst reichte der Schacht auf den Gehweg hinaus) und danach (unteres Podest, Tür) zählen nicht.
func _script_measure_shaft() -> void:
	_script_shaft = PackedVector3Array()
	var top := -INF
	for p: Vector3 in _script_pts:
		top = maxf(top, p.y)
	var first := -1
	var last := -1
	for i in range(_script_pts.size() - 1):
		var a := _script_pts[i]
		var b := _script_pts[i + 1]
		if absf(b.y - a.y) > SCRIPT_STEEP * Vector2(b.x - a.x, b.z - a.z).length() and minf(a.y, b.y) < top - 0.25:
			if first < 0:
				first = i
			last = i + 1
	if first < 0:
		return
	_script_shaft_low = INF
	_script_shaft_top = -INF
	for i in range(first, last + 1):
		var p := _script_pts[i]
		_script_shaft.append(p)
		_script_shaft_low = minf(_script_shaft_low, p.y)
		_script_shaft_top = maxf(_script_shaft_top, p.y)


## Liegt p im TREPPENSCHACHT dieser Bahn (nur solange sie läuft)? Waagerecht höchstens SCRIPT_SHAFT_REACH von einem Stufenlauf, in
## der Höhe vom Fuß der Treppe bis knapp über ihren Kopf – housing: der Treffer liegt auf dem Kiosk-Gehäuse (Quader über dem Schacht),
## dann gilt SCRIPT_HOUSING_REACH und die Höhe bis SCRIPT_HOUSING_UP über dem Kopf. Für combat._trace (siehe GETROFFEN WERDEN):
## Boden und Gehäuse stehen dort nur als Kollision, man sieht hindurch, also fliegen Kugeln hindurch.
func script_shaft_has(p: Vector3, housing := false) -> bool:
	if not _script_on or _script_shaft.size() < 2:
		return false
	if p.y < _script_shaft_low - 0.5 or p.y > _script_shaft_top + (SCRIPT_HOUSING_UP if housing else 0.5):
		return false
	var reach := SCRIPT_HOUSING_REACH if housing else SCRIPT_SHAFT_REACH
	var flat := Vector2(p.x, p.z)
	for i in range(_script_shaft.size() - 1):
		var a := Vector2(_script_shaft[i].x, _script_shaft[i].z)
		var b := Vector2(_script_shaft[i + 1].x, _script_shaft[i + 1].z)
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 0.0001 else clampf((flat - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if flat.distance_to(a + ab * t) <= reach:
			return true
	return false


## Läuft gerade ein geskripteter Weg (Kiosktreppe)?
func is_on_script_path() -> bool:
	return _script_on


## Weg sofort beenden, die Figur bleibt, wo sie ist (SCRIPT_PATH_LEFT) – z. B. wenn das Register abgebaut wird.
func cancel_script_path() -> void:
	_end_script_path(SCRIPT_PATH_LEFT)


## Ein Physikbild auf der Bahn: weiterrücken, zur Bahn drehen, mit dem echten Tempo animieren.
func _script_step(delta: float) -> void:
	if displaced or in_vehicle != null or global_position.distance_to(_script_last) > SCRIPT_JUMP:
		_end_script_path(SCRIPT_PATH_LEFT)   # von außen versetzt oder aus dem Spiel genommen: nicht zurückholen
		return
	if is_down:
		_abort_script_path()   # Sicherung – knock_down/stun haben das normalerweise schon erledigt
		return
	_script_vitals(delta)
	var total := _script_arc[_script_arc.size() - 1]
	while _script_i < _script_pts.size() - 2 and _script_arc[_script_i + 1] <= _script_s:
		_script_i += 1
	var a := _script_pts[_script_i]
	var b := _script_pts[_script_i + 1]
	# Tempo wie draußen (script_path_speed, siehe TEMPO WIE DRAUSSEN); nur Figuren ohne eigenes Tempo nehmen die Vorgabe des Aufrufers
	var pace := minf(script_path_speed(), script_pace_cap)   # Deckel: die Figur vor ihr (siehe KEIN ÜBERHOLEN)
	if speed <= 0.0:
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		pace = minf(_script_speed if absf(b.y - a.y) > SCRIPT_STEEP * run else _script_flat, _speed_cap)
	var from := global_position
	_script_s = minf(_script_s + pace * slow * delta, total)
	var at := _script_point(_script_s)
	global_position = at
	_script_last = at
	velocity = (at - from) / maxf(delta, 0.0001)   # für alle, die das Tempo der Figur lesen (Auffälligkeit, Stoff)
	var ahead := _script_point(minf(_script_s + SCRIPT_LOOK, total)) - at
	ahead.y = 0.0
	if ahead.length_squared() < 0.0004:
		ahead = Vector3(b.x - a.x, 0.0, b.z - a.z)
	var to_target := face_point - at
	if facing_override and Vector2(to_target.x, to_target.z).length_squared() > 0.01:
		# ZIELEN AUF DER TREPPE: Körper zum Ziel wie beim zielenden Laufen (_on_velocity_computed), die Hüften folgen der Bahn
		rotation.y = lerp_angle(rotation.y, atan2(-to_target.x, -to_target.z),
			minf(1.0, Config.AGENT_TURN_SPEED * 1.5 * slow * delta))
	elif ahead.length_squared() > 0.0004:
		rotation.y = lerp_angle(rotation.y, atan2(-ahead.x, -ahead.z), minf(1.0, SCRIPT_TURN * slow * delta))
	# Animation wie in _on_velocity_computed: höchstens einmal je gezeichnetem Bild, Schrittfolge nach dem echten Tempo. Laufrichtung
	# im Figurenraum für die Beine (_animate_walk dreht die Hüften damit nur, wenn die Figur zielt; sonst zeigt sie nach vorn)
	_move_speed = pace
	if facing_override and ahead.length_squared() > 0.0004:
		_move_local = ahead.normalized().rotated(Vector3.UP, -rotation.y) * pace
	else:
		_move_local = Vector3(0.0, 0.0, -pace)
	_anim_delta += delta * slow
	var frame := Engine.get_process_frames()
	var stride := maxi(animation_stride, anim_stride_self)   # außerhalb des Bilds gröber (siehe anim_stride_self)
	if frame != _anim_frame and (stride <= 1 or (frame + get_instance_id()) % stride == 0):
		_anim_frame = frame
		_animate_walk(true, _anim_delta)
		_anim_delta = 0.0
	if _script_s >= total - 0.0001:
		_end_script_path(SCRIPT_PATH_DONE)


## Was _physics_process draußen nebenher rechnet und auf der Bahn sonst stillstünde: die Gangart (gait zieht zu gait_goal), die
## Tempogrenze (_speed_cap: Verletzung, Schleifen, Gruppentempo) und im gestreuten JAM_SAMPLE-Takt Ausdauer und Verletzung (wer die
## Treppe hinunterrennt, ermüdet wie draußen). Keine Festsitz-Prüfung, keine Hang- und Kantenwache – die Bahn ist gebaut.
func _script_vitals(delta: float) -> void:
	gait = move_toward(gait, gait_goal, GAIT_RATE * delta)
	if _walk_only or pace_cap < NO_SPEED_CAP or haul_cap < NO_SPEED_CAP or _speed_cap < NO_SPEED_CAP:
		_update_speed_cap(delta)
	_jam_clock -= delta
	if _jam_clock <= 0.0:
		_jam_clock += JAM_SAMPLE
		if _jam_clock <= 0.0:
			_jam_clock = JAM_SAMPLE
		_vitals_refresh()


## Punkt der Bahn bei Bahnlänge s (ab dem aktuellen Abschnitt gesucht: s wächst nur).
func _script_point(s: float) -> Vector3:
	var i := _script_i
	while i < _script_pts.size() - 2 and _script_arc[i + 1] < s:
		i += 1
	var length := _script_arc[i + 1] - _script_arc[i]
	if length <= 0.0001:
		return _script_pts[i + 1]
	return _script_pts[i].lerp(_script_pts[i + 1], clampf((s - _script_arc[i]) / length, 0.0, 1.0))


## Betäubung auf der Bahn (oder liegend ohne knock_down): an das nähere Wegende (siehe SCRIPT_BACK_SHARE), dann beenden.
func _abort_script_path() -> void:
	if not _script_on:
		return
	var total := _script_arc[_script_arc.size() - 1]
	var back := _script_s < total * SCRIPT_BACK_SHARE
	var spot := _script_pts[0] if back else _script_pts[_script_pts.size() - 1]
	global_position = spot
	_script_last = spot
	_end_script_path(SCRIPT_PATH_BACK if back else SCRIPT_PATH_DONE)


## Weg beenden: Navigation, Ausweichen und Kollision wie vor dem Weg (Liegende, Weggebeamte und Insassen ohne), dann das Signal.
func _end_script_path(result: int) -> void:
	if not _script_on:
		return
	_script_on = false
	script_pace_cap = INF
	script_walkers.erase(self)
	_script_shaft = PackedVector3Array()
	script_path_result = result
	velocity = Vector3.ZERO
	_shove = Vector3.ZERO
	_drag = Vector3.ZERO
	_airborne = false
	_jam_for = 0.0
	_jam_from = global_position
	var out := is_down or displaced or in_vehicle != null
	if nav_agent != null:
		nav_agent.path_max_distance = _script_max_dist
		nav_agent.avoidance_enabled = _script_avoid and not out
		nav_agent.velocity = Vector3.ZERO
	var shape := get_node_or_null("Collision")
	if shape != null:
		shape.set_deferred("disabled", out)
	# Stehen bleiben, bis jemand ein Ziel setzt (enter_level/leave_to tun es sofort): Das Laufziel ist noch der Halt vom ANFANG der
	# Bahn – ohne Parken liefe die Figur in einem zweiten Physikschritt desselben Bilds dorthin zurück (und fragte einen Weg an).
	if nav_agent != null:
		park()
	script_path_done.emit()


# ==============================================================================
#  HANG, KANTE, STURZ (siehe GUARD_*)
# ==============================================================================

## Zone der Wache neu messen – im gestreuten 0,5-s-Takt von _watch_jam, nie je Bild: ein ground_at (2–8 µs) und
## ein Blick über die Decks (O(Decks)). Drinnen (Etagenkarte) keine Wache: Wände und Brüstungen halten dort auf.
func _guard_refresh() -> void:
	_guard_indoor = _on_floor_map()
	if _guard_indoor:
		_elevated = false
		_guard_zone = false
		return
	var p := global_position
	_elevated = p.y - Terrain.ground_at(p.x, p.z) > ELEVATED_ABOVE
	_guard_zone = Terrain.active or _elevated or (navigation != null and navigation.near_deck(p, GUARD_ZONE_REACH))


## Die Wache (siehe GUARD_*): eigene Laufgeschwindigkeit h (waagerecht) -> was davon erlaubt ist. Nur für Freiläufer in
## der Zone und für erhöhte Figuren; geprüft wird im Takt (GUARD_EVERY_*) und sofort nach einer Wende, dazwischen gilt
## das letzte Ergebnis (_guard_apply). Ändert nie run_dir und fragt nie das NavMesh – die Flucht liest nur ihr Ergebnis
## und dreht an der Kante selbst ab (_run_steer).
func _guard_ground(h: Vector3) -> Vector3:
	if not guard_enabled or _guard_indoor or in_vehicle != null or displaced:
		return h
	# In der Luft wacht sie noch GUARD_AIR_GRACE Sekunden weiter: Über eine abgerundete Kante (Hangrand, Rampe eines
	# Kiosk-Sockels) hebt ein Läufer mit 6 m/s kurz ab – ohne Wache flog er dann mit vollem Tempo über die Klippe
	# (Integrationstest: 3 von 20). Nur die EIGENE Laufbewegung wird gebremst; wer geworfen wird (_shove), fliegt weiter.
	if not is_on_floor() and (not _airborne or _air_time > GUARD_AIR_GRACE):
		return h
	var v := h.length()
	if v < 0.2:
		return h
	# Der Kampfschritt läuft wie die Flucht ohne Netz: dieselbe Wache (siehe HOP_REACH)
	var free := run_dir != Vector3.ZERO or psycho_time > 0.0 or hop_goal.is_finite()
	if not ((free and _guard_zone) or _elevated):
		return h
	var dir := h / v
	var turned := dir.dot(_guard_dir) < GUARD_TURN_COS
	_guard_tick -= 1
	if _guard_tick > 0 and not turned:
		return _guard_apply(h)
	var every := GUARD_EVERY_FREE if free else GUARD_EVERY_NAV
	# Nach einer Wende (auch der ersten Prüfung) im eigenen, nach Instanz-ID gestreuten Takt weiter: Eine Explosion
	# scheucht hunderte Passanten im selben Bild auf – sonst prüften sie danach für immer alle im selben Bild.
	_guard_tick = 1 + posmod(get_instance_id(), every) if turned else every
	_guard_dir = dir
	_guard_block = Vector3.ZERO
	_guard_stop = false
	var reach := GUARD_REACH_FREE + v * GUARD_REACH_SPEED if free else GUARD_REACH_NAV
	var feet := global_position.y
	var hit := _guard_ray(global_position + dir * reach, feet)
	if hit.is_empty() or float(hit["position"].y) < feet - Config.WALK_MAX_DROP:
		# KANTE: zwei Seitenblicke. Ist nur eine Seite fest, liegt die Kante schräg – ihre Normale (nach außen) liegt
		# zwischen der Laufrichtung und der offenen Seite, entlang gleiten. Beide fest: ein Loch genau voraus, nicht
		# hinein. Beide offen: Sackgasse (Spitze eines Decks, Dachecke), stehen bleiben.
		var a := dir.rotated(Vector3.UP, deg_to_rad(GUARD_SIDE_DEG))
		var b := dir.rotated(Vector3.UP, -deg_to_rad(GUARD_SIDE_DEG))
		var a_ok := _guard_ok(global_position + a * reach, feet)
		var b_ok := _guard_ok(global_position + b * reach, feet)
		if a_ok != b_ok:
			_guard_block = (dir + (b if a_ok else a)).normalized()   # geschätzte Kantennormale -> entlang gleiten
		elif a_ok:
			_guard_block = dir
		else:
			_guard_stop = true
	else:
		# ZU STEIL BERGAUF: Anstieg über die Prüfstrecke steiler als WALK_MAX_GRADE auf einer Fläche, die weder begehbar
		# (Normale flacher als WALK_MIN_NORMAL_Y) noch eine Wand ist -> die Höhenlinie entlang. Bordsteine und Stufen
		# haben eine waagerechte Oberseite (Normale 1) und gehen durch; bergab entscheidet allein die Kantenhöhe.
		var rise := float(hit["position"].y) - feet
		var n: Vector3 = hit["normal"]
		# Auf einem Original-Objekt (Deck mit LAYER_WALKABLE oder sein Körper "Collision" – die sichtbare Rampe liegt oft
		# darin, die Original-Lauffläche knapp darunter) gilt die Rampen-Grenze: Die Original-Rampen haben 26–28°, mit der
		# Hanggrenze bliebe eine Figur auf der Stegrampe hängen (Integrationstest; siehe Config.DECK_MAX_SLOPE_DEG).
		var min_ny := Config.WALK_MIN_NORMAL_Y
		var grade := Config.WALK_MAX_GRADE
		var body := hit.get("collider") as CollisionObject3D
		if body != null and ((body.collision_layer & Config.LAYER_WALKABLE) != 0 or body.has_meta("swars_object")):
			min_ny = Config.DECK_MIN_NORMAL_Y
			grade = Config.DECK_MAX_GRADE
		# Die Fläche entscheidet (wie beim NavMesh), der Anstieg nur, OB es bergauf geht: schon ab GUARD_UPHILL_SHARE der
		# Grenzsteigung. Mit dem vollen Wert kam ein Läufer schräg (45°) eine 35°-Fläche hinauf – längs seiner Bahn sind
		# das nur 26°, und die Kapsel steht am Hang 8 cm über dem Boden (Integrationstest: 8,4 m Anstieg).
		if rise > 0.05 and n.y >= GUARD_WALL_NY and n.y < min_ny and rise > reach * grade * GUARD_UPHILL_SHARE:
			_guard_block = -Vector3(n.x, 0.0, n.z).normalized()   # waagerecht bergauf
		elif rise < -0.05 and n.y >= GUARD_WALL_NY and n.y < GUARD_DOWN_MIN_NY:
			# ZU STEIL BERGAB: Eine durchgehend steile Flanke ist keine Kante (je Prüfstrecke weniger als WALK_MAX_DROP) –
			# langsam ginge es so jede 60°-Böschung hinunter, und unten wartet die Klippe. Die Höhenlinie entlang.
			_guard_block = Vector3(n.x, 0.0, n.z).normalized()   # waagerecht bergab
		else:
			# Der Boden UNTER den Füßen ist selbst schon zu steil (Rand einer Hausfläche am Hang, Übergang zur Rampe): Der
			# Strahl voraus kann auf einer flacheren Facette landen – dann trotzdem nicht weiter bergauf (Integrationstest:
			# ein Läufer kroch am Kiosk-Sockel 0,8 m eine 35°-Facette hinauf).
			var fn := get_floor_normal()
			if fn.y >= GUARD_WALL_NY and fn.y < min_ny:
				var up := -Vector3(fn.x, 0.0, fn.z).normalized()
				if dir.dot(up) > GUARD_FLOOR_UPHILL:
					_guard_block = up
				elif fn.y < GUARD_DOWN_MIN_NY and dir.dot(-up) > GUARD_FLOOR_UPHILL:
					_guard_block = -up   # steht schon auf einer zu steilen Flanke: nicht weiter hinunter
		# Kurz vor einer Kante (Boden voraus schon deutlich tiefer): jeden Schritt prüfen statt im Takt – sonst läge
		# zwischen zwei Prüfungen bis zu 0,3 m Weg, genug, um über eine abgerundete Kante zu kippen.
		if rise < -GUARD_NEAR_DROP:
			_guard_tick = 1
	return _guard_apply(h)


## Letztes Ergebnis der Wache anwenden: Sackgasse -> stehen; gesperrte Richtung -> nur deren Anteil wegnehmen (an der
## Kante bzw. der Höhenlinie entlang gleiten). Wer sich von ihr abwendet, läuft ungebremst.
func _guard_apply(h: Vector3) -> Vector3:
	if _guard_stop:
		return Vector3.ZERO
	if _guard_block != Vector3.ZERO:
		var into := h.dot(_guard_block)
		if into > 0.0:
			return h - _guard_block * into
	return h


## Ein senkrechter Strahl an p: von GUARD_RAY_UP über den Füßen bis knapp unter die erlaubte Kantenhöhe. Nur Boden und
## Gebäude (dazu gehören Decks und Brücken) – durch Brüstungen (LAYER_RAILING) sieht er hindurch, die hält die Kollision
## ohnehin auf, und losen Müll übersieht er (kein Boden, auf den man sich verlassen kann). hit_from_inside aus: Beginnt
## der Strahl in einer Hauswand, zählt sie nicht – Wände bleiben der Kollision überlassen.
func _guard_ray(p: Vector3, feet: float) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	if _guard_query == null:
		_guard_query = PhysicsRayQueryParameters3D.new()
		_guard_query.collision_mask = Config.LAYER_GROUND | Config.LAYER_BUILDINGS
		_guard_query.hit_from_inside = false
	_guard_query.from = Vector3(p.x, feet + GUARD_RAY_UP, p.z)
	_guard_query.to = Vector3(p.x, feet - Config.WALK_MAX_DROP - 0.3, p.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(_guard_query)
	guard_rays += 1
	guard_usec += Time.get_ticks_usec() - t0
	return hit


## Fester Boden an p – höchstens Config.WALK_MAX_DROP unter den Füßen?
func _guard_ok(p: Vector3, feet: float) -> bool:
	var hit := _guard_ray(p, feet)
	return not hit.is_empty() and float(hit["position"].y) >= feet - Config.WALK_MAX_DROP


## STURZ messen: höchster Punkt und Flugzeit. Im Wagen oder weggebeamt zählt nichts – Wagen, Aufzug und Displacertron
## versetzen die Figur, das ist kein Fall. Ebenso ein Höhensprung über FALL_TELEPORT in einem Schritt (Etagenwechsel, Umsiedlung
## mitten im Flug): Die Messung beginnt an der neuen Stelle von vorn. Ab Config.FALL_RAGDOLL_AFTER Fall: _fall_plunge.
func _fall_track(delta: float) -> void:
	if in_vehicle != null or displaced:
		_airborne = false
		return
	var y := global_position.y
	if not _airborne or absf(_fall_last_y - y) > FALL_TELEPORT:
		_airborne = true
		_fall_top = y
		_air_time = 0.0
		_fall_floor = NAN
	_fall_top = maxf(_fall_top, y)
	_fall_last_y = y
	_air_time += delta
	if not is_dead and _fall_top - y >= Config.FALL_RAGDOLL_AFTER:
		_fall_plunge()


## STURZ ALS PUPPE (Nutzer 2026-10-20: „ab einer gewissen Fallhöhe ganz in den Puppet-Modus schalten, sonst fallen sie statisch aus dem
## Stand auf den Boden“; siehe Config.FALL_*): Nach FALL_RAGDOLL_AFTER freiem Fall schaut die Figur EINMAL nach unten (_floor_ahead) –
## noch einmal nur, wenn sie FALL_PASSED unter dem vorhergesagten Boden ist (Lücke, Schräge, seitlicher Schwung). Wird der ganze Sturz
## (höchster Punkt bis dorthin) FALL_LETHAL oder tiefer, stirbt sie jetzt und fällt den Rest als Ragdoll (_die_falling). Niedrigere
## Stürze laufen weiter bis zur Landung (_fall_land: Schaden, Taumeln, auf den Füßen). Kosten: nur fallende Figuren rechnen, Strahlen
## nur an diesen Schwellen – wer auf dem Boden steht, tut nichts. Die Kiosktreppe (Skriptpfad) kommt hier nie an (_physics_process).
## Dieselbe Flugzeit-Probe wie beim Sturzschaden (FALL_AIR_SHARE): Versetzen nach unten ist kein Sturz.
func _fall_plunge() -> void:
	if has_meta(&"vs_fall_cap") and Time.get_ticks_msec() < int((get_meta(&"vs_fall_cap") as Array)[0]): return   # Versus 0.9 (E1) (2026-11-22): R5 – frische Marke: kein tödlicher Fall im Flug
	if _script_on or is_down or freeze_on_death or Config.FALL_DAMAGE_PER_M <= 0.0:
		return
	var y := global_position.y
	if is_nan(_fall_floor) or y < _fall_floor - FALL_PASSED:
		_fall_floor = _floor_ahead()
	if _fall_top - _fall_floor < Config.FALL_LETHAL:
		return
	if _air_time < FALL_AIR_SHARE * sqrt(2.0 * (_fall_top - y) / maxf(_gravity, 0.1)):
		return
	_die_falling()


## Boden unter der fallenden Figur: EIN senkrechter Strahl (Boden, Häuser, Decks, Dächer); ohne Treffer 1 m unter dem Gelände.
func _floor_ahead() -> float:
	var at := global_position
	var low := minf(Terrain.ground_at(at.x, at.z), at.y) - 1.0
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, low, at.z),
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else low


## Tödlicher Sturz (_fall_plunge): jetzt sterben, den Rest als Ragdoll fallen. gore.fall_victim VOR dem Treffer (die Lache legt der
## Aufschlag unten), danach knock_down -> TOD IM FLUG (Fluggeschwindigkeit, Überschlag, gore.fall_to_death sucht den Aufschlag). Der
## Schaden kommt ohne Schützen wie jeder Sturzschaden (apply_damage direkt, keine Meldung an combat: ein Sturz gehört niemandem, siehe
## combat._shove_walker); Trefferart "fall" reißt beim Anlegen nichts ab, das tut erst der Aufschlag. +1000 wie Unfall und Einsturz:
## Agenten rechnen ab max_health nicht mehr mit dem CHEST-Faktor.
func _die_falling() -> void:
	var g = gore if gore != null and is_instance_valid(gore) else null
	if g != null:
		g.fall_victim(self)
	var push := Vector3(velocity.x, 0.0, velocity.z)
	push = push.normalized() if push.length_squared() > 0.01 else -global_transform.basis.z
	var amount := Config.FALL_DAMAGE_PER_M * maxf(_fall_top - _fall_floor - Config.FALL_DAMAGE_FROM, 0.0)
	set_last_hit(amount, global_position + Vector3.UP * 0.9, "fall")
	_last_hit["velocity"] = velocity
	var hp: Variant = get("health")
	apply_damage((float(hp) if hp is float or hp is int else 0.0) + 1000.0, push, false)
	if not is_dead and g != null:
		g.fall_cancel(self)   # überlebt (nichts tötet ihn): Merker weg, er landet wie bei jedem Sturz


## GELANDET. Tiefer als FALL_REPATH: Der alte Weg führte über das Deck, von dem sie fiel – _jam_retarget setzt die
## Zielhöhe neu, und das Neusetzen sucht den Weg neu (path_max_distance 3 m merkte das unter einem niedrigen Deck nie).
## Nur wer je ein Ziel hatte: Eine Wache ohne Ziel liefe sonst zum Stadtursprung (siehe _has_goal).
## Tiefer als Config.FALL_DAMAGE_FROM tut es weh (FALL_DAMAGE_PER_M je Meter darüber; 0 schaltet es ab), samt Taumeln über
## apply_damage -> stagger – aber nur, wenn die Figur wirklich annähernd so lange flog, wie der freie Fall aus dieser Höhe dauert
## (FALL_AIR_SHARE): Ein Versetzen nach unten mitten in einem kurzen Hüpfer (Sprung von der Insel, Aussteigen, Aufzug) ist kein Sturz.
## Explosion, Sog oder Einsturz, die jemanden von der Brücke werfen, zählen dagegen voll. Ab Config.FALL_LETHAL tödlich – das hat
## normalerweise schon _fall_plunge im Flug erledigt; hier nur, wenn die Vorhersage danebenlag.
func _fall_land() -> void:
	_airborne = false
	if in_vehicle != null or displaced:
		return
	var drop := _fall_top - global_position.y
	if drop > FALL_REPATH and _has_goal:
		_jam_retarget = true
	if drop <= Config.FALL_DAMAGE_FROM or Config.FALL_DAMAGE_PER_M <= 0.0:
		return
	if _air_time < FALL_AIR_SHARE * sqrt(2.0 * drop / maxf(_gravity, 0.1)):
		return
	var amount: float = Config.FALL_DAMAGE_PER_M * (drop - Config.FALL_DAMAGE_FROM)
	if drop >= Config.FALL_LETHAL:
		var hp: Variant = get("health")
		amount = maxf(amount, (float(hp) if hp is float or hp is int else 0.0) + 1000.0)
	var dir := Vector3(velocity.x, 0.0, velocity.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else -global_transform.basis.z   # senkrecht: nach vorn taumeln
	set_last_hit(amount, global_position + Vector3.UP * 0.2, "fall")
	apply_damage(amount, dir, false)


## Vom NavigationServer berechnete, kollisionsfreie Geschwindigkeit anwenden.
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if is_down or _rest_on:
		return   # Ruhemodus (siehe resting): der Server ruft weiter zurück, bewegt wird nichts
	var delta := get_physics_process_delta_time()
	var horizontal := Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if _direct.length_squared() > 0.0001:
		horizontal = _direct   # Luftlinie drinnen (siehe _physics_process)
	if place_down > 0.0 or stab_time > 0.0 or heave_time > 0.0:
		horizontal = Vector3.ZERO  # Hocke/Zustoßen/Wurf: RVO darf ihn nicht verschieben (siehe _physics_process)
	elif psycho_time > 0.0 and horizontal.length_squared() < 0.04 and _psycho_want.length_squared() > 0.04:
		# Irrlauf: RVO liefert in manchen Lagen in JEDER Richtung 0 (an Hindernissen, gemessen an einem Passanten:
		# 5 m/s gewünscht, 0 geliefert) – normale Figuren befreit dann _watch_jam, das beim Psycho ruht. Also
		# trotzdem rennen; Wände halten ihn auf, und daran prallt er ab (_psycho_bounce).
		horizontal = _psycho_want
	elif hop_goal.is_finite() and horizontal.length_squared() < 0.04 and _hop_want.length_squared() > 0.04:
		# Kampfschritt, RVO liefert nichts (siehe _hop_want): trotzdem gehen – Wände und Figuren hält move_and_slide auf,
		# und bleibt er hängen, bricht _hop_step den Schritt nach HOP_PROBE ab.
		horizontal = _hop_want
	# HANG UND KANTE (siehe GUARD_*): nur das eigene Laufen samt Ausweichen – Rückstoß und Sog kommen erst unten dazu,
	# wer weggestoßen oder hineingezogen wird, darf über die Kante gehen
	horizontal = _guard_ground(horizontal)
	if facing_override:
		# Laufrichtung im Figurenraum, für die Beine (siehe LEG_YAW_MAX) – nur wer zielt, rechnet das
		_move_local = horizontal.rotated(Vector3.UP, -rotation.y)
	var moving := horizontal.length_squared() > 0.01 * slow * slow
	_move_speed = horizontal.length() / maxf(slow, 0.05)   # Zeitlupe läuft schon über _anim_delta, nicht doppelt zählen
	if facing_override and (psycho_time <= 0.0 or psycho_pace < 1.0):
		# Zielen: zum Ziel drehen, auch beim Laufen
		var to_target := face_point - global_position
		if Vector2(to_target.x, to_target.z).length_squared() > 0.01:
			var aim_yaw := atan2(-to_target.x, -to_target.z)
			if post_sway:
				aim_yaw += post_turn()   # Posten schwenkt um seine Blickrichtung (siehe post_sway)
			rotation.y = lerp_angle(rotation.y, aim_yaw, Config.AGENT_TURN_SPEED * 1.5 * slow * delta)   # Zeitlupe dreht mit
	elif moving:
		# In Laufrichtung drehen (Vorwärts = -Z)
		var target_yaw := atan2(-horizontal.x, -horizontal.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, Config.AGENT_TURN_SPEED * slow * delta)
	# Rückstoß (stagger): kommt erst NACH dem Drehen dazu, damit sich niemand in die Stoßrichtung dreht, und
	# geht durch move_and_slide – Wände, Brüstungen und schwere Möbel halten den Geschobenen auf.
	if _shove.length_squared() > 0.0001:
		horizontal += _shove
		_shove = _shove.move_toward(Vector3.ZERO, Config.STAGGER_DECAY * delta)
	# Sog eines Schwarzen Lochs: kommt zum eigenen Laufen dazu. Wer am Rand wegrennt, kommt noch davon, weiter
	# innen läuft er auf der Stelle und wird rückwärts hineingezogen. Wände halten ihn auf (move_and_slide).
	if _drag.length_squared() > 0.0001:
		horizontal += _drag
		_drag = _drag.move_toward(Vector3.ZERO, DRAG_DECAY * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()
	if psycho_time > 0.0:
		_psycho_bounce()
	elif run_dir != Vector3.ZERO and is_on_wall():
		_run_wall_hit()   # Flucht gegen eine Wand: abdrehen (siehe RUN_*)
	if bumps_furniture and moving and furniture != null:
		furniture.bump_at(global_position, horizontal)
	# Jede Figur schiebt schwere Möbel, gegen die sie läuft, zur Seite (props.push_from), statt daran hängen zu
	# bleiben. Die Navigation spart Möbel aus; das hier fängt ab, was trotzdem im Weg steht (Ecken, Gedränge).
	if moving and furniture != null and get_slide_collision_count() > 0:
		furniture.push_from(self, horizontal, delta)
	# HÖCHSTENS EINMAL JE GEZEICHNETEM BILD animieren. Fällt die Bildrate unter 60, laufen je Bild zwei bis fünf
	# Physik-Schritte – vorher wurde die Figur in jedem posiert, und sichtbar war nur die letzte Pose (gemessen im
	# Gefecht: 135 Aufrufe je Bild, 2,7 ms). Die Zeit der ausgelassenen Schritte wird mitgenommen; die Lerp-Faktoren
	# in _animate_walk/_animate_body rechnen über _k mit der echten Zeit, der Takt ändert also nicht das Tempo.
	_anim_delta += delta * slow
	var frame := Engine.get_process_frames()
	var stride := maxi(animation_stride, anim_stride_self)   # außerhalb des Bilds gröber (siehe anim_stride_self)
	# Wer zustößt, wird JEDES Bild posiert: Der Stoß dauert keine Zehntelsekunde, mit Taktung sähe man ihn nicht.
	if frame != _anim_frame and (stride <= 1 or stab_time > 0.0 or heave_time > 0.0 \
			or (frame + get_instance_id()) % stride == 0):
		_anim_frame = frame
		_animate_walk(moving, _anim_delta)
		_anim_delta = 0.0


## Treffer einer Waffe. Standard: wie take_hit ab einem Schwellwert. Agent/Passant überschreiben das.
func apply_damage(amount: float, push_direction: Vector3, knock := false) -> void:
	if knock or amount >= 40.0:
		take_hit(push_direction, amount)


## Von einem Auto erfasst. Standard: umfallen und wieder aufstehen. Agent/Passant überschreiben das.
func take_hit(push_direction: Vector3, _damage: float) -> void:
	knock_down(push_direction, 2.5)


# ==============================================================================
#  TREFFERINFO
# ==============================================================================

## Der Schütze meldet VOR apply_damage, womit er trifft: strength = Schaden bzw. Wucht (bei Explosionen der
## Wert VOR dem Agenten-Faktor – der Stoß ist physisch, nur der Schaden ist halbiert), point = Trefferpunkt,
## kind = "bullet" | "blast" | "nuke" | "car" | "collapse" | "fire". knock_down() liest es einmal aus und
## entscheidet damit über Wurf, Ragdoll-Impuls und abgetrennte Teile. So bleiben apply_damage/take_hit für
## ihre vielen Aufrufer unverändert; wer nichts meldet, bekommt einen harmlosen Standardtreffer.
func set_last_hit(strength: float, point: Vector3, kind: String) -> void:
	_last_hit = {"strength": strength, "point": point, "kind": kind, "ms": Time.get_ticks_msec()}


func has_pending_hit() -> bool:
	return not _last_hit.is_empty() and Time.get_ticks_msec() - int(_last_hit["ms"]) < HIT_INFO_MAX_AGE_MS


func _take_last_hit(push: Vector3) -> Dictionary:
	var hit: Dictionary
	if has_pending_hit():
		hit = _last_hit.duplicate()
	else:
		hit = {"strength": 20.0, "point": global_position + Vector3.UP * 1.0, "kind": "bullet", "ms": 0}
	_last_hit = {}
	hit["dir"] = push
	return hit


# ==============================================================================
#  RÜCKSTOSS, WURF, STURZ
# ==============================================================================

## Rückstoß eines nicht tödlichen Treffers: ein Schub in Stoßrichtung, der über wenige Zehntel abklingt, plus
## ein Zucken. Setzt NIE is_down – wer getroffen wird, kämpft weiter (combat prüft is_down vor jedem Schuss).
## Uzi (7) ergibt 0,77 m/s = ~5 cm je Treffer; unter Dauerfeuer sättigt es bei Config.STAGGER_MAX, die Figur
## wird sichtbar zurückgedrängt, bis eine Wand sie hält.
## WEGGESTOSSEN, OHNE ZU FALLEN (Agent von einem Auto erfasst, agent.take_hit): volle Treffer-Reaktion und ein
## Schub mit speed m/s in dir – eigener Deckel statt Config.STAGGER_MAX (3 m/s wären für einen Wagen zu wenig).
## Der Schub klingt wie jeder Rückstoß mit STAGGER_DECAY ab; solange er läuft, macht die Figur Schritte.
func shove_away(dir: Vector3, speed: float, amount: float) -> void:
	if is_down or in_vehicle != null or displaced:
		return
	end_squat()
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	stagger(flat, amount)  # Ruck, Zusammensacken, Griff zur Wunde
	_shove = flat.normalized() * speed


## Zusätzlicher Stoß eines GESCHOSSES (combat._bullet_push): Tempo in m/s, waagerecht in dir. Dieselben
## Ausnahmen wie stagger – liegend, fliegend, im Wagen, weggebeamt oder in der Hocke wird nicht geschoben.
func push(dir: Vector3, speed: float) -> void:
	if is_down or in_vehicle != null or displaced or place_down > 0.0:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	_shove += flat.normalized() * speed * (STAGGER_HOLD_FACTOR if hold_still else 1.0)
	_shove = _shove.limit_length(Config.STAGGER_MAX)


## WEGGESCHLEUDERT (Repulsor Rifle, combat._shove_walker): speed m/s waagerecht in dir – ohne Deckel (shove_away/push begrenzen auf
## Config.STAGGER_MAX) – und ein Hüpfer mit up m/s nach oben. Der Schub klingt wie jeder Rückstoß mit STAGGER_DECAY ab (15 m/s: rund
## 19 m); der Hüpfer lässt die Figur den niedrigen Brüstungssockel (Config.PARAPET_SOLID) überfliegen, und wer dahinter ins Leere tritt, fällt (_fall_land: normaler
## Sturzschaden ab Config.FALL_DAMAGE_FROM, ab FALL_LETHAL als Ragdoll in den Tod: _fall_plunge). Kein Schaden durch den Stoß selbst.
## false: nicht möglich (liegend, im Wagen, weggebeamt).
func launch(dir: Vector3, speed: float, up: float) -> bool:
	if is_dead or is_down or in_vehicle != null or displaced:
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return false
	end_squat()
	flat = flat.normalized()
	stagger(flat, 40.0)   # Zucken und Zusammensacken (stagger deckelt den Schub auf STAGGER_MAX – darum erst danach setzen)
	_shove = flat * speed
	velocity.y = maxf(velocity.y, up)
	hurt.emit()
	return true


## Der waagerechte Schub (m/s), den die Figur gerade mitträgt – combat/shove_collisions.gd misst daran, wie hart ein
## Weggeschleuderter auf andere aufprallt.
func shove_velocity() -> Vector3:
	return _shove


## Aufprall (shove_collisions.gd): nur der Anteil keep (0..1) des Schubs bleibt, der Rest steckt im Getroffenen.
func shove_cut(keep: float) -> void:
	_shove *= clampf(keep, 0.0, 1.0)


## SOG eines Schwarzen Lochs (combat/black_holes.gd, Graviton Gun): waagerechte Geschwindigkeit in m/s, die das
## Loch JEDEN Physikschritt neu setzt – ohne Nachschub klingt sie mit DRAG_DECAY ab. Liegende, Insassen und
## Weggebeamte zieht es nicht; Tote kreisen als Ragdoll (gore.pull_groups).
func drag(v: Vector3) -> void:
	if is_down or in_vehicle != null or displaced:
		_drag = Vector3.ZERO
		return
	_drag = Vector3(v.x, 0.0, v.z)


func stagger(dir: Vector3, amount: float) -> void:
	if is_down or in_vehicle != null or displaced:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	var strength := clampf(0.35 + 0.06 * amount, 0.35, 2.5)
	if hold_still:
		strength *= STAGGER_HOLD_FACTOR
	if place_down <= 0.0:  # in der Hocke nicht schieben: Die Beine stehen dort per IK fest
		_shove += flat.normalized() * strength
		_shove = _shove.limit_length(Config.STAGGER_MAX)
	# Treffer-Reaktion: Stoßrichtung in den Figurenraum (der Wurzelknoten dreht nur um die Hochachse)
	var local: Vector3 = global_transform.basis.inverse() * flat.normalized()
	_react_dir = Vector3(local.x, 0.0, local.z).normalized()
	var power := clampf(REACT_BASE + REACT_PER_DAMAGE * amount, REACT_BASE, 1.0)
	_jolt_goal = maxf(_jolt_goal, power)
	_slump_goal = maxf(_slump_goal, power)
	_jolt_hold = REACT_JOLT_HOLD
	_slump_hold = REACT_SLUMP_HOLD
	if amount >= REACT_WOUND_DAMAGE:
		if _wound_goal <= 0.05:
			_wound_left = randf() < 0.5
		_wound_goal = 1.0


## Umwurf oder Tod. LEBENDE fallen nicht (Wunsch 2026-09-25): Sie werden in push_direction weggestoßen und
## stolpern auf den Beinen weiter – so stark, wie die Trefferart es verlangt (_shove_speed). TOTE: Ragdoll; lehnt
## gore ab (F10 aus, jenseits RAGDOLL_RANGE, Budget voll mit frischen Ragdolls, kein Rig), liegen sie sofort da.
## stay_down_for ist ohne Wirkung geblieben (Aufstehen gibt es nicht mehr); die Aufrufer behalten ihre Werte.
func knock_down(push_direction: Vector3, _stay_down_for: float) -> void:
	if is_down and not stunned():
		return
	# TOD AUF DER KIOSKTREPPE (siehe SCRIPT_PATH_*): Bahn beenden, die Figur bleibt auf den Stufen liegen – ohne Ragdoll
	var on_stairs := _script_on and is_dead
	if on_stairs:
		_end_script_path(SCRIPT_PATH_DIED)
	_end_stab()
	if not is_dead:
		if stunned():
			return  # Betäubte stecken den Stoß weg, sie sacken ja schon zusammen
		var shove_hit := _take_last_hit(push_direction)
		hurt.emit()
		shove_away(push_direction, _shove_speed(shove_hit), float(shove_hit["strength"]))
		return
	psycho_time = 0.0
	_stun = 0.0      # betäubt gestorben: aus der Betäubungs-Hocke heraus zur Ragdoll (wie aus der Ablege-Hocke)
	_stun_w = 0.0
	var squat_w := _squat
	var hit := _take_last_hit(push_direction)
	# TOD IM FLUG (Sturz als Puppe, Schuss oder Aufprall in der Luft): Die Ragdoll übernimmt die Fluggeschwindigkeit, und wer noch
	# tief fällt (FALL_RAGDOLL_AFTER), fällt als Sturz – gore.fall_to_death sucht den Aufschlag unten; ohne Platz für eine Ragdoll
	# fällt der Liegende beschleunigt (sonst hinge er in der Luft: is_down hält die eigene Schwerkraft an). Unsichtbare (verschüttet,
	# versteckte Etage) nicht – kein Aufschlag-Blut aus dem Schutt.
	var fall_left := 0.0
	if _airborne and not on_stairs and in_vehicle == null and not displaced and visible and not is_on_floor():
		if not hit.has("velocity"):
			hit["velocity"] = velocity
		fall_left = global_position.y - _floor_ahead()
		if fall_left >= Config.FALL_RAGDOLL_AFTER:
			hit["plunge"] = true   # gore: Ragdoll auch jenseits von RAGDOLL_RANGE – nur das Budget begrenzt
	if _net_death_ref != null: _net_death(hit, on_stairs)   # Multiplayer Stufe 3 (2026-11-18): Tod an den Ereignisbus (nur mit Mitspieler)
	is_down = true
	FigureSkin.release(self)   # Ragdoll, Gore, Zerfall, Verkohlen und Leiche arbeiten mit den starren Teilen
	if not freeze_on_death:
		hurt.emit()   # beim Zerfallen ersetzt das Zischen des Dissolvers den Schmerzlaut
	velocity = Vector3.ZERO
	nav_agent.velocity = Vector3.ZERO
	nav_agent.avoidance_enabled = false
	$Collision.set_deferred("disabled", true)
	if freeze_on_death:
		return   # erstarrt stehen bleiben: _physics_process animiert einen Liegenden nicht mehr (is_down)
	if on_stairs:
		end_squat()
		_crumple_pose()
		_lie_on_script_path(push_direction)
		return
	if gore != null:
		if squat_w > 0.0 and rig.has("idle"):
			# AUS DER HOCKE in die Ragdoll, nicht erst in den Stand springen (sonst Kopf +0,8 m in einem Bild).
			# Die Gelenkgrenzen in gore.SEGMENTS decken die volle Hocke ab (Oberschenkel 2,8, Knie −2,4).
			place_down = 0.0
			_pose_squat(squat_w, body_height / 1.8, float(rig["idle"]["base_y"]))
		if gore.ragdoll(self, hit):
			_squat = 0.0
			if fall_left >= Config.FALL_RAGDOLL_AFTER:
				gore.fall_to_death(self)
			return
	end_squat()
	_crumple_pose()
	_lie_dead(push_direction)
	if fall_left > 0.05 and gore != null:
		gore.fall_to_death(self)   # Budget voll: liegend hinunter (gore._tween_fall), Aufschlag unten


## Wie schnell ein Lebender weggestoßen wird (m/s), je Trefferart. Explosion wie früher der Wurf (Rakete mittig
## 110 -> 6,95 m/s), Auto nach Tempo (traffic meldet 5 Schaden je m/s: 8 m/s -> 6,8 m/s), sonst ein kräftiger
## Schubs (Polizei, Treffer mit Umwerf-Wirkung). Der Schub klingt mit STAGGER_DECAY ab (7 m/s: rund 4 m).
static func _shove_speed(hit: Dictionary) -> float:
	var strength := float(hit.get("strength", 20.0))
	match String(hit.get("kind", "")):
		"blast", "nuke":
			return clampf(2.0 + 0.045 * strength, 2.5, 7.0)
		"car":
			return clampf(2.0 + 0.12 * strength, 2.5, 7.0)
		"collapse":
			return 3.0
	return clampf(1.5 + 0.04 * strength, 1.5, 5.0)


## Tot, aber keine Ragdoll: sofort liegend, OHNE Kipp-Tween (Wunsch 2026-09-25). Zu 35 % rückwärts (Gesicht nach
## oben, dann zeigt das Gesicht zum Stoß), der Kopf liegt so in beiden Fällen vom Schützen weg.
## Am HANG (Gelände) liegt der Körper in der Neigung längs seiner Achse: Die Füße bleiben am Ursprung, der Kopf hebt
## oder senkt sich mit dem Boden – flach hinter der Figur stäke er bergauf im Hang oder schwebte bergab.
func _lie_dead(push_direction: Vector3) -> void:
	var backwards := randf() < 0.35
	var yaw := atan2(-push_direction.x, -push_direction.z) + (PI if backwards else 0.0)
	var pitch := PI / 2.0 if backwards else -PI / 2.0
	if Terrain.active:
		# Rx(-90°) legt den Kopf (lokal +Y) nach lokal -Z, Rx(+90°) nach +Z; danach dreht yaw
		var head := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 1.0 if backwards else -1.0)
		var rise := atan(Terrain.slope_along(global_position, head))
		pitch += -rise if backwards else rise
	rotation = Vector3(pitch, yaw, 0.0)


## TOT AUF DER KIOSKTREPPE (knock_down, SCRIPT_PATH_DIED): liegend wie _lie_dead, aber LÄNGS des Laufs, auf dem sie starb – quer
## läge sie in Wange und Mittelwange. Der Kopf zeigt treppauf oder treppab, je nachdem, wohin der Stoß ging, und der Körper ist
## so geneigt wie die Stufen (dieselbe Rechnung wie am Hang in _lie_dead). Die Füße bleiben auf der Bahn. Flaches Stück: _lie_dead.
func _lie_on_script_path(push_direction: Vector3) -> void:
	if _script_pts.size() < 2:
		_lie_dead(push_direction)
		return
	var i := clampi(_script_i, 0, _script_pts.size() - 2)
	var a := _script_pts[i]
	var b := _script_pts[i + 1]
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var run := along.length()
	if run < 0.05 or absf(b.y - a.y) <= SCRIPT_STEEP * run:
		_lie_dead(push_direction)
		return
	along /= run
	# Merker für gore._may_simulate: Auch eine SPÄTERE Explosion macht diese Leiche nicht mehr zur Ragdoll (Schacht ohne Kollision
	# unter den Stufen, Ground-Box darin – Jolt drückte die Körper auf die Straße hinaus)
	set_meta("stair_corpse", true)
	var head := along if Vector3(push_direction.x, 0.0, push_direction.z).dot(along) >= 0.0 else -along
	var rise := atan((b.y - a.y) / run * head.dot(along))   # Neigung in Kopfrichtung (treppab negativ)
	var backwards := randf() < 0.35
	# wie _lie_dead: Blick (-Z) zum Kopf, Rx(-90°) legt den Kopf nach vorn; rückwärts Blick weg vom Kopf, Rx(+90°)
	var yaw := atan2(-head.x, -head.z) + (PI if backwards else 0.0)
	var pitch := (PI / 2.0 - rise) if backwards else (-PI / 2.0 + rise)
	rotation = Vector3(pitch, yaw, 0.0)


## Mantel- und Robenschöße einer Leiche ausblenden: Sie hängen starr am Root (schwingen sonst nur mit den
## Beinen) und stehen bei einem liegenden Körper als steifes Brett ab – vom Spieler als "seltsam" gemeldet.
## Röcke ("mini", "skirt") bleiben, sonst läge die Figur ohne Rock da. Meta "tail" setzt humanoid_builder.
func hide_coat_tails() -> void:
	if rig.is_empty():
		return
	for tail in rig.get("coat", []):
		if is_instance_valid(tail) and tail.has_meta("tail") and not String(tail.get_meta("tail")) in ["mini", "skirt"]:
			(tail as Node3D).visible = false


## Tote ohne Ragdoll liegen nicht als Brett: Knie und Ellbogen angewinkelt, Arme gespreizt, Kopf gedreht – eine
## zufällige Pose je Leiche, sofort gesetzt (kein Tween mehr). Zufall aus randf(), nie aus dem Stadt-RNG.
func _crumple_pose() -> void:
	if rig.is_empty():
		return
	hide_coat_tails()
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	_leg_yaw = 0.0
	_leg_back = false
	for i in mini(legs.size(), 2):
		(legs[i] as Node3D).rotation.x = randf_range(-0.5, 0.5)
		(legs[i] as Node3D).rotation.y = 0.0   # Hüftdrehung des zielenden Laufens (LEG_YAW_MAX)
	for tail in rig.get("coat", []):
		if is_instance_valid(tail):
			(tail as Node3D).rotation.y = 0.0
	for i in mini(knees.size(), 2):
		(knees[i] as Node3D).rotation.x = randf_range(-1.2, -0.3)
	for i in mini(arms.size(), 2):
		var side := -1.0 if i == 0 else 1.0
		(arms[i] as Node3D).rotation.x = randf_range(0.3, 1.6)
		(arms[i] as Node3D).rotation.z = side * randf_range(0.2, 0.8)
	for i in mini(elbows.size(), 2):
		(elbows[i] as Node3D).rotation.x = randf_range(0.2, 1.0)
	var upper: Node3D = rig.get("upper")
	var head: Node3D = rig.get("head")
	if upper != null:
		upper.rotation.x = randf_range(-0.2, 0.3)
	if head != null:
		head.rotation.y = randf_range(-0.8, 0.8)


## BETÄUBT (Betäubungsgas, combat._grenade_payload): Die Figur fällt nicht um, sie sackt für seconds in die Hocke –
## Kopf hängt, Arme schlaff – und steht danach wieder auf. is_down ist solange WAHR: Sie läuft nicht, schießt
## nicht und zählt für alle Systeme als handlungsunfähig; stirbt sie, wird sie aus der Hocke zur Ragdoll.
func stun(seconds: float) -> void:
	if is_dead or in_vehicle != null or displaced:
		return
	if _script_on:
		_abort_script_path()   # betäubt auf der Kiosktreppe: an ein Wegende auf festem Boden, dort sackt sie zusammen
	_end_stab()   # betäubt mitten im Zustoßen: Die Hocke übernimmt, der Stoß ist vorbei
	# NICHT end_squat(): Das stellt die Figur sofort gerade hin – und die Gaswolke frischt die Betäubung alle
	# 0,2 s auf (combat._gas_contact). Die Betäubten flackerten so zwischen Knien und Stehen (Nutzer 2026-09-25).
	# Eine laufende Ablege-Hocke wird nur beendet; die Betäubungs-Hocke übernimmt aus der aktuellen Tiefe.
	if place_down > 0.0:
		place_down = 0.0
	# Einmal stöhnen, wenn die Betäubung EINSETZT – nicht bei jedem Auffrischen durch die Wolke (Wunsch 2026-09-25).
	# hurt treibt nur den Schmerzlaut (main._add_hurt_sound), sonst nichts.
	if not stunned():
		hurt.emit()
	_stun_w = maxf(_stun_w, _squat)
	is_down = true
	velocity = Vector3.ZERO
	nav_agent.velocity = Vector3.ZERO
	nav_agent.avoidance_enabled = false
	_stun = maxf(_stun, seconds)
	# Schlafende Passanten (pedestrian.wake/asleep) rechnen nicht – ohne Wecken sackte er nie zusammen und stand
	# nie wieder auf (gemessen: nach 5 s noch is_down, Hocke 0).
	if has_method("wake"):
		call("wake", seconds + 1.0)


## PSYCHO für seconds (combat._gas_contact frischt alle 0,2 s auf – deshalb idempotent: nur beim EINSETZEN
## anhalten, Hände runter, Hocke abbrechen). Die Restzeit streut je Figur, sonst enden alle im selben Bild.
func go_psycho(seconds: float) -> void:
	if is_dead or in_vehicle != null or displaced:
		return
	var fresh := psycho_time <= 0.0
	if fresh:
		# Die Streuung gilt für den GANZEN Anfall: Jede Auffrischung in der Wolke rechnet mit demselben Faktor,
		# sonst setzte die erste Auffrischung (Faktor 1) die Restzeit aller wieder gleich.
		_psycho_spread = randf_range(0.85, 1.25)
		_psycho_outside = interiors == null or _on_floor_map() \
			or interiors.footprint_normal(global_position) == Vector3.ZERO
		move_to(global_position)  # HALT, solange move_to noch wirkt: alter Befehl und Pfad weg
		_detour_left = 0.0
		hands_up = false
		if not has_meta("lookout"):
			hold_still = false    # Posten (lookouts) bleiben auf ihrem Platz und ballern von dort
		_psycho_dir = Vector3.ZERO
		_psycho_turn = 0.0
		_psycho_mark = Vector3.INF
		psycho_pace = 1.0
		if place_down > 0.0:
			place_down = minf(place_down, SQUAT_UP * _squat)
	psycho_time = maxf(psycho_time, seconds * _psycho_spread)
	if has_method("wake"):
		call("wake", psycho_time + 2.0)


func is_psycho() -> bool:
	return psycho_time > 0.0


## Ende des Psycho-Zustands: stehen bleiben (kein Weiterlaufen zu einem alten Ziel). hold_still bleibt AUS:
## Wer ihn vorher gesetzt hatte (Polizeikontrolle, Einsatz, Überfall), hat den Psycho beim Beginn losgelassen –
## ein zurückgeschriebener Halt gehörte niemandem mehr und fröre die Figur für immer ein.
## pedestrian überschreibt das und sucht sich ein neues Ziel.
func _psycho_over() -> void:
	psycho_pace = 1.0
	facing_override = false
	move_to(global_position)


## Ein Schritt des Irrlaufs: Richtung nach Zufall wechseln (oft kehrt), festgefahren -> sofort neue Richtung.
func _psycho_step(delta: float) -> Vector3:
	_psycho_turn -= delta
	_psycho_probe -= delta
	var armed := psycho_pace < 1.0
	if _psycho_probe <= 0.0:
		# Alle 0,3 s den Fortschritt messen: kaum vorangekommen (Ecke, Gedränge, Möbel) -> neue Richtung
		if _psycho_mark.is_finite() and _psycho_dir != Vector3.ZERO:
			var moved := Vector2(global_position.x - _psycho_mark.x, global_position.z - _psycho_mark.z).length()
			if moved < 0.25 * minf(speed * PSYCHO_RUN, PSYCHO_MAX) * psycho_pace * 0.3:
				_psycho_turn = 0.0
		_psycho_mark = global_position
		_psycho_probe = 0.3
	if _psycho_turn <= 0.0 or _psycho_dir == Vector3.ZERO:
		var turn := PSYCHO_TURN_ARMED if armed else PSYCHO_TURN
		_psycho_turn = randf_range(turn.x, turn.y)
		if _psycho_dir != Vector3.ZERO and randf() < PSYCHO_REVERSE:
			_psycho_dir = (-_psycho_dir).rotated(Vector3.UP, randf_range(-0.8, 0.8))
		else:
			var a := randf() * TAU
			_psycho_dir = Vector3(cos(a), 0.0, sin(a))
	# Passanten und Fraktionen dürfen nicht auf die Fahrbahn: am Bordstein abprallen
	if nav_agent.navigation_layers & Config.NAV_LAYER_ROAD == 0 and not _on_floor_map():
		var ground = FreeformRuntime.ground_index()
		if ground != null:
			_psycho_curb(ground)   # freie Karte: gekrümmte Bordsteine statt Blockquadrate
		elif not _on_walkway(global_position):
			# Auf dem Zebrastreifen erwischt (oder hinausgestoßen): zurück in den nächsten Block, statt die
			# Fahrbahn entlangzurennen – der Bordstein-Abprall unten greift erst auf dem Gehweg
			var back := Vector3(roundf(global_position.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING, 0.0,
				roundf(global_position.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING) - global_position
			back.y = 0.0
			if back.length_squared() > 0.01 and _psycho_dir.dot(back.normalized()) < 0.7:
				_psycho_dir = back.normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4))
				_psycho_turn = randf_range(0.5, 1.0)
		elif not _on_walkway(global_position + _psycho_dir * 0.8):
			var ahead := global_position + _psycho_dir * 0.8
			var local_x := ahead.x - roundf(ahead.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
			var local_z := ahead.z - roundf(ahead.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
			var half := Config.SIDEWALK_SIZE / 2.0 - 0.5
			if absf(local_x) >= half:
				_psycho_dir.x = -_psycho_dir.x
			if absf(local_z) >= half:
				_psycho_dir.z = -_psycho_dir.z
		# Türdurchgänge: Wer draußen durchdrehte, rennt nicht ins Haus (ein Passant im Erdgeschoss öffnet es
		# nicht – er verschwänd im dunklen Grundriss). Vor der Hauswand abprallen; ist er schon im Durchgang,
		# auf kürzestem Weg wieder hinaus. Zwei Blicke in das Blockraster, keine Navigationsabfrage.
		if _psycho_outside and interiors != null and interiors.building_of(self) == null:
			var inside: Vector3 = interiors.footprint_normal(global_position)
			if inside != Vector3.ZERO:
				_psycho_dir = inside
				_psycho_turn = randf_range(0.5, 1.0)
			else:
				var wall: Vector3 = interiors.footprint_normal(global_position + _psycho_dir * 0.8)
				if wall != Vector3.ZERO and _psycho_dir.dot(wall) < 0.0:
					_psycho_dir = _psycho_dir.bounce(wall)
	return _psycho_dir * minf(speed * PSYCHO_RUN, PSYCHO_MAX) * psycho_pace * slow


## Wand, Brüstung, Möbel getroffen: abprallen (Boden und Bordstein zählen nicht).
func _psycho_bounce() -> void:
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if absf(n.y) < 0.5 and _psycho_dir.dot(n) < 0.0:
			n.y = 0.0
			_psycho_dir = _psycho_dir.bounce(n.normalized()).rotated(Vector3.UP, randf_range(-0.4, 0.4)).normalized()
			_psycho_turn = randf_range(PSYCHO_TURN.x, PSYCHO_TURN.y)
			return


## PSYCHO-ABPRALL AUF DER FREIEN KARTE: Dort gibt es keine Blockquadrate, die Bordsteine laufen in jedem Winkel
## und in Kurven. Das Klassenraster (GroundIndex) sagt, ob der Fuß auf Gehweg, Pflaster oder freiem Boden steht, und
## nearest_curb liefert den nächsten Bordstein samt Richtung zur Fahrbahn (to_road).
##   - Schon auf Fahrbahn oder Zebrastreifen: vom Bordstein weg zurück auf den Gehweg (wie oben "zurück in den
##     nächsten Block"), statt die Straße entlangzurennen.
##   - Der Punkt 0,8 m voraus läge auf der Fahrbahn: an der Bordsteinnormale spiegeln – ein gebogener Bordstein
##     spiegelt so richtig, das Achsenspiegeln des Rasters täte es nur an geraden, achsparallelen Kanten.
func _psycho_curb(ground) -> void:
	var pos := global_position
	if not ground.is_walkway(pos.x, pos.z, false):
		var curb: Dictionary = ground.nearest_curb(pos.x, pos.z)
		if curb.is_empty():
			return
		var away: Vector2 = -(curb["to_road"] as Vector2)
		var back := Vector3(away.x, 0.0, away.y)
		if back.length_squared() > 0.01 and _psycho_dir.dot(back.normalized()) < 0.7:
			_psycho_dir = back.normalized().rotated(Vector3.UP, randf_range(-0.4, 0.4))
			_psycho_turn = randf_range(0.5, 1.0)
		return
	var ahead := pos + _psycho_dir * 0.8
	if ground.is_walkway(ahead.x, ahead.z, false):
		return
	var edge: Dictionary = ground.nearest_curb(ahead.x, ahead.z)
	if edge.is_empty():
		_psycho_dir = -_psycho_dir   # kein Bordstein in Reichweite (Rand des Rasters): einfach kehrt
		return
	var into: Vector2 = edge["to_road"]
	var normal := Vector3(into.x, 0.0, into.y)
	if normal.length_squared() > 0.0001 and _psycho_dir.dot(normal) > 0.0:
		_psycho_dir = _psycho_dir.bounce(normal.normalized()).normalized()


## Auf dem Gehweg eines Blocks (wie police_patrol._on_sidewalk)?
## Freie Karte: GroundIndex.is_walkway ohne Zebrastreifen – dieselbe Bedeutung wie das Blockquadrat (der Zebrastreifen
## liegt dort außerhalb), dazu Pflaster, Hausflächen und freier Boden, die es im Raster nicht gibt.
static func _on_walkway(pos: Vector3) -> bool:
	var ground = FreeformRuntime.ground_index()
	if ground != null:
		return ground.is_walkway(pos.x, pos.z, false)
	var half := Config.SIDEWALK_SIZE / 2.0 - 0.5
	var local_x := pos.x - roundf(pos.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var local_z := pos.z - roundf(pos.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	# im Straßen-Editor geschlossene Straße: dort liegt Gehweg (street_layout.gd)
	return (absf(local_x) < half and absf(local_z) < half) or StreetLayout.covered(pos)


# ==============================================================================
#  FLUCHT: ABPRALLEN (siehe RUN_*)
# ==============================================================================

## Fluchtrichtung setzen – der EINE Eingang für eine Flucht (pedestrian._flee). dir: weg vom Geschehen, from: wo es geschah.
## Ein frischer Lauf legt seine Buchführung neu an. Wer schon rennt, behält seine Richtung, solange sie grob passt (wie
## bisher: Skalarprodukt > 0,3) – und kurz nach einem Abpraller (RUN_KEEP) sogar, solange sie nicht zum Geschehen zeigt: Sonst
## schickte ihn der nächste Schuss (ein Schreck alle 0,5 s) wieder gegen dieselbe Wand. forced (Feuer, Gas, Disrupter) gibt
## immer die neue Richtung, aber auch die nicht in eine eben getroffene Wand (_run_clear).
func flee_toward(dir: Vector3, from: Vector3, forced := false) -> void:
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	run_from = from
	if run_dir == Vector3.ZERO or _run_probe < 0.0:
		_run_begin()
	elif _run_lock_t > 0.0:
		return   # eben aus einer Falle befreit (siehe RUN_TRAP_*): nicht zurück hinein, auch nicht bei Feuer
	elif not forced:
		if run_dir.dot(dir) > 0.3:
			return
		if _run_since < RUN_KEEP and run_dir.dot(dir) > -0.3:
			return
	run_dir = _run_clear(dir)
	_run_mark = Vector3.INF   # neues Messfenster: der Richtungswechsel kostet Tempo, das ist kein Stillstand


## Frischer Lauf: Buchführung von vorn. Der Prüftakt streut nach Instanz-ID – eine Explosion scheucht Dutzende im selben
## Bild auf, sonst prüften sie danach für immer alle im selben Bild.
func _run_begin() -> void:
	_run_bounces = 0
	_run_since = 99.0
	_run_trap_at = Vector3.INF
	_run_trap_n = 0
	_run_lock_t = 0.0
	_run_wall_t = 0.0
	_run_wall2_t = 0.0
	_run_mark = Vector3.INF
	_run_window = 0.0
	_run_expect = 0.0
	_run_probe = RUN_PROBE * float(posmod(get_instance_id(), 7) + 1) / 7.0
	_run_houses = interiors != null and not _on_floor_map() \
			and interiors.footprint_normal(global_position) == Vector3.ZERO
	_run_out = global_position if _run_houses else Vector3.INF


## dir, aber nicht in eine eben getroffene Wand (RUN_WALL_MEMORY): deren Anteil weg und ein wenig von ihr fort.
func _run_clear(dir: Vector3) -> Vector3:
	if _run_wall_t > 0.0:
		dir = _run_off_wall(dir, _run_wall)
	if _run_wall2_t > 0.0:
		dir = _run_off_wall(dir, _run_wall2)
		if _run_wall_t > 0.0 and dir.dot(_run_wall) < 0.0:
			# Ecke: Die zweite Wand drückte die Richtung zurück in die erste – dann auf der Winkelhalbierenden hinaus
			var mid := _run_wall + _run_wall2
			dir = mid.normalized() if mid.length_squared() > 0.01 else run_dir
	return dir


static func _run_off_wall(dir: Vector3, n: Vector3) -> Vector3:
	var into := dir.dot(n)
	if into >= 0.0:
		return dir
	var slid := dir - n * into + n * 0.25
	return slid.normalized() if slid.length_squared() > 0.0001 else n


## Ein Physikschritt der Flucht (aus _physics_process, nur solange run_dir gilt): Uhren weiterzählen und im Takt RUN_PROBE
## nachsehen, ob er vorankommt und ob voraus etwas im Weg ist (Kante, Hausgrundriss, Wagen). Ändert höchstens run_dir – keine
## Wegsuche, kein NavMesh, keine Strahlen (die gibt es nur in der Ecke, _run_open_dir).
func _run_steer(delta: float) -> void:
	if _run_probe < 0.0:
		_run_begin()   # run_dir von außen gesetzt, nicht über flee_toward: trotzdem sauber anfangen
	_run_since += delta
	_run_trap_age += delta
	_run_lock_t -= delta
	_run_wall_t -= delta
	_run_wall2_t -= delta
	_run_probe -= delta
	if _run_probe > 0.0:
		return
	_run_probe += RUN_PROBE
	var here := global_position
	# STILLSTAND: Fortschritt im Fenster gegen den gewollten Weg (_run_expect sammelt _physics_process)
	if not _run_mark.is_finite():
		_run_mark = here
		_run_window = 0.0
		_run_expect = 0.0
	else:
		_run_window += RUN_PROBE
		if _run_window >= RUN_STALL_TIME - 0.001:
			var moved := Vector2(here.x - _run_mark.x, here.z - _run_mark.z).length()
			var stalled := _run_expect >= RUN_STALL_MIN and moved < RUN_STALL_SHARE * _run_expect
			var ratio := moved / maxf(_run_expect, 0.001)   # nur für die Testspur (run_trace)
			_run_mark = here
			_run_window = 0.0
			_run_expect = 0.0
			if stalled:
				var n := -run_dir
				if is_on_wall():
					var w := get_wall_normal()
					w.y = 0.0
					if w.length_squared() > 0.01:
						n = w   # streifend an einer Wand festgerieben: von ihr weg
				_run_bounce(n, RUN_STALL, ratio)
				return
	# KANTE: Die Hang- und Kantenwache (_guard_ground) hält ihn auf. Ihr Ergebnis gilt nur in ihrer Zone (sonst veraltet).
	if _guard_zone or _elevated:
		if _guard_stop or (_guard_block != Vector3.ZERO and run_dir.dot(_guard_block) > 0.3):
			_run_bounce(-_guard_block if _guard_block != Vector3.ZERO else -run_dir, RUN_EDGE)
			return
	# STADTRAND (Rasterstadt): Dahinter endet der Boden – ohne Gelände wacht dort keine Kantenwache
	if FreeformRuntime.ground_index() == null:
		var edge := Config.city_size() * 0.5 - RUN_CITY_MARGIN
		var ahead := here + run_dir * RUN_HOUSE_AHEAD
		if absf(ahead.x) > edge and run_dir.x * ahead.x > 0.0:
			_run_bounce(Vector3(-signf(ahead.x), 0.0, 0.0), RUN_EDGE)
			return
		if absf(ahead.z) > edge and run_dir.z * ahead.z > 0.0:
			_run_bounce(Vector3(0.0, 0.0, -signf(ahead.z)), RUN_EDGE)
			return
	var v := speed * speed_factor * slow * ground_pace
	# HAUS: draußen Losgerannte nicht durch eine Tür (oder Lücke) in einen Grundriss. Steht er doch schon darin (Türnische,
	# Durchgang, hineingestoßen), zeigt der Grundriss nicht den Ausgang, sondern nur die nächste Außenkante – die liegt oft
	# hinter einer echten Wand, und er pendelte zwischen beiden. Dann zurück zur letzten Prüfstelle draußen: So kam er herein.
	if _run_houses and interiors != null and not _on_floor_map() and interiors.building_of(self) == null:
		if interiors.footprint_normal(here) == Vector3.ZERO:
			_run_out = here
			var wall: Vector3 = interiors.footprint_normal(here + run_dir * (RUN_HOUSE_AHEAD + v * RUN_PROBE))
			if wall != Vector3.ZERO and run_dir.dot(wall) < 0.0:
				_run_bounce(wall, RUN_HOUSE)
				return
		elif _run_out.is_finite():
			var back := Vector3(_run_out.x - here.x, 0.0, _run_out.z - here.z)
			if back.length_squared() > 0.04 and run_dir.dot(back.normalized()) < 0.8:
				_run_bounce(back, RUN_HOUSE, 0.0, true)
				return
	# WAGEN: Vorlauf mit dem Tempo
	var car := _run_car_normal(here + run_dir * (RUN_CAR_AHEAD + v * RUN_CAR_AHEAD_SPEED), run_dir)
	if car != Vector3.ZERO:
		_run_bounce(car, RUN_CAR)


## move_and_slide meldet eine Wand, und die Flucht zeigt hinein: abprallen. Liest nur Wandflag und -normale des letzten
## Schritts. Streifend (flacher als RUN_HIT_DOT) gleitet er weiter an ihr entlang.
func _run_wall_hit() -> void:
	var n := get_wall_normal()
	if absf(n.y) > RUN_WALL_MAX_NY:
		return
	n.y = 0.0
	if n.length_squared() < 0.01:
		return
	n = n.normalized()
	if run_dir.dot(n) > RUN_HIT_DOT:
		return
	_run_bounce(n, RUN_WALL)


## Abprallen an einem Hindernis mit der (waagerechten) Außennormale n: neue Richtung von ihm weg, RUN_TURN_MIN..MAX Grad aus
## seiner Ebene, zu der Seite, die eher vom Geschehen wegführt (bei Gleichstand die bisherige Seitenbewegung, sonst der Würfel).
## Die Wand davor zählt mit: In einer Ecke geht es auf der Winkelhalbierenden hinaus, nicht von der einen in die andere. Der
## dritte schnelle Abpraller in Folge sucht die offenste Richtung (_run_open_dir).
## back: n ist schon die neue Richtung (Rückweg aus einem Grundriss) – keine Wandrechnung, nur die Buchführung.
func _run_bounce(n: Vector3, kind: int, info := 0.0, back := false) -> void:
	match kind:
		RUN_WALL: run_bounce_wall += 1
		RUN_CAR: run_bounce_car += 1
		RUN_HOUSE: run_bounce_house += 1
		RUN_EDGE: run_bounce_edge += 1
		_: run_bounce_stall += 1
	var before := run_dir
	n.y = 0.0
	n = n.normalized() if n.length_squared() > 0.0001 else -run_dir
	# Gang: Die Wand davor lag gegenüber und ist noch nicht lange her
	var corridor := _run_since < RUN_CORRIDOR_TIME and _run_wall.dot(n) < RUN_CORRIDOR_DOT
	_run_bounces = _run_bounces + 1 if _run_since < RUN_QUICK else 1
	_run_since = 0.0
	if _run_wall_t > 0.0 and _run_wall.dot(n) < 0.95:
		_run_wall2 = _run_wall   # eine andere Wand: die alte bleibt als zweite gesperrt
		_run_wall2_t = _run_wall_t
	_run_wall = n
	_run_wall_t = RUN_WALL_MEMORY
	_run_mark = Vector3.INF
	# FALLE: Häufung von Abprallern auf engem Raum
	var here := global_position
	if _run_trap_at.is_finite() and _run_trap_age < RUN_TRAP_TIME \
			and Vector2(here.x - _run_trap_at.x, here.z - _run_trap_at.z).length() < RUN_TRAP_RADIUS:
		_run_trap_n += 1
	else:
		_run_trap_at = here
		_run_trap_age = 0.0
		_run_trap_n = 1
	var dir := Vector3.ZERO
	if back:
		dir = n
	elif _run_trap_n >= RUN_TRAP_BOUNCES:
		_run_trap_n = 0
		_run_trap_at = Vector3.INF
		_run_bounces = 0
		dir = _run_open_dir(n, true)
		if dir != Vector3.ZERO:
			_run_lock_t = RUN_TRAP_LOCK
	elif _run_bounces >= RUN_CORNER_BOUNCES:
		_run_bounces = 0
		dir = _run_open_dir(n)
	if dir == Vector3.ZERO:
		var side := Vector3(-n.z, 0.0, n.x)   # an der Wand entlang
		var pick := side.dot(_run_away()) + 0.5 * side.dot(run_dir) + (_run_rand() - 0.5) * 0.1
		if corridor:
			pick = side.dot(run_dir) + 0.3 * side.dot(_run_away()) + (_run_rand() - 0.5) * 0.1   # im Gang weiter wie bisher
		if _run_wall2_t > 0.0:
			pick += 1.5 * side.dot(_run_wall2)
		if pick < 0.0:
			side = -side
		var a := deg_to_rad(lerpf(RUN_TURN_MIN, RUN_TURN_MAX, _run_rand()))
		if corridor:
			a = deg_to_rad(lerpf(RUN_CORRIDOR_MIN, RUN_CORRIDOR_MAX, _run_rand()))
		dir = side * cos(a) + n * sin(a)
		if _run_blocked(dir):
			var other := -side * cos(a) + n * sin(a)   # dort wartet gleich das nächste Hindernis: die andere Seite, wenn frei
			if not _run_blocked(other):
				dir = other
				side = -side
		if _run_wall2_t > 0.0:
			dir = _run_off_wall(dir, _run_wall2)
			if dir.dot(n) < 0.1:
				var mid := n + _run_wall2
				dir = mid if mid.length_squared() > 0.01 else side   # Ecke: Winkelhalbierende; Gang: an ihm entlang
	run_dir = dir.normalized()
	if run_trace is Array:
		(run_trace as Array).append([Time.get_ticks_msec(), kind, n, before, run_dir, global_position, info])


## Läge in Richtung d gleich das nächste Hindernis, das ohne Strahl bekannt ist (Hausgrundriss draußen, Wagen)?
func _run_blocked(d: Vector3) -> bool:
	var ahead := global_position + d * RUN_CHECK_AHEAD
	if _run_houses and interiors != null and not _on_floor_map() and interiors.footprint_normal(ahead) != Vector3.ZERO \
			and interiors.footprint_normal(global_position) == Vector3.ZERO:
		return true
	return _run_car_normal(ahead, d) != Vector3.ZERO


## Weg vom Geschehen (waagerecht, normiert); ohne bekannten Ort oder direkt darauf die bisherige Laufrichtung.
func _run_away() -> Vector3:
	if run_from.is_finite():
		var away := global_position - run_from
		away.y = 0.0
		if away.length_squared() > 0.25:
			return away.normalized()
	return run_dir


## ECKE (drei schnelle Abpraller in Folge): RUN_OPEN_RAYS waagerechte Strahlen ringsum (Gebäude und Brüstungen in der Höhe
## RUN_OPEN_HEIGHT), dazu Wagen und Hausgrundrisse ohne Strahl. Gewählt wird die freieste Richtung, leicht bevorzugt weg vom
## Geschehen und von der zuletzt getroffenen Wand fort. ZERO = keine Physik greifbar (dann normal abprallen).
func _run_open_dir(n: Vector3, trapped := false) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return Vector3.ZERO
	var space := world.direct_space_state
	if space == null:
		return Vector3.ZERO
	if _run_ray == null:
		_run_ray = PhysicsRayQueryParameters3D.new()
		_run_ray.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_RAILING
		_run_ray.hit_from_inside = false
	run_open_picks += 1
	var away := _run_away()
	var houses := _run_houses and interiors != null and not _on_floor_map()
	var from := global_position + Vector3.UP * RUN_OPEN_HEIGHT
	var reach := RUN_TRAP_REACH if trapped else RUN_OPEN_REACH
	var flee_w := 0.0 if trapped else 1.0   # in der Falle zählt nur der Raum (notfalls am Geschehen vorbei)
	var start := _run_rand() * TAU / float(RUN_OPEN_RAYS)
	var best := Vector3.ZERO
	var best_score := -INF
	for i in RUN_OPEN_RAYS:
		var a := start + TAU * float(i) / float(RUN_OPEN_RAYS)
		var d := Vector3(cos(a), 0.0, sin(a))
		_run_ray.from = from
		_run_ray.to = from + d * reach
		var hit := space.intersect_ray(_run_ray)
		var room := reach
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			room = from.distance_to(at)
		# Wagen und Grundrisse haben keinen Strahl-Körper: Proben im Abstand RUN_OPEN_STEP bis zum Strahlende
		var probe := RUN_OPEN_STEP * 0.8
		while probe < room:
			var p := global_position + d * probe
			if _run_car_normal(p, d) != Vector3.ZERO or (houses and interiors.footprint_normal(p) != Vector3.ZERO):
				room = maxf(probe - 0.5, 0.3)
				break
			probe += RUN_OPEN_STEP
		var score := room + flee_w * d.dot(away) + 0.8 * d.dot(n)
		if d.dot(n) < RUN_HIT_DOT or (_run_wall2_t > 0.0 and d.dot(_run_wall2) < RUN_HIT_DOT):
			score -= 3.0   # zurück in eine eben getroffene Wand (steiler als streifend): nur, wenn sonst gar nichts geht
		if score > best_score:
			best_score = score
			best = d
	return best


## Liegt p im (um RUN_CAR_MARGIN vergrößerten) Grundriss eines wachen Wagens oder Wracks: die Außennormale der Seite, auf der
## die Figur selbst steht – aber nur, wenn dir hineinzeigt (dir ZERO: immer). Sonst ZERO. Nur Zahlen aus dem Schnappschuss.
func _run_car_normal(p: Vector3, dir: Vector3) -> Vector3:
	_run_cars_refresh()
	var me := global_position
	for i in _run_cars_n:
		var c := _run_cars_pos[i]
		var dy := c.y - me.y
		if dy < RUN_CAR_DY.x or dy > RUN_CAR_DY.y:
			continue
		var half := _run_cars_half[i]
		var hw := half.x + RUN_CAR_MARGIN
		var hl := half.y + RUN_CAR_MARGIN
		var dx := p.x - c.x
		var dz := p.z - c.z
		if dx * dx + dz * dz > hw * hw + hl * hl:
			continue
		var ax := _run_cars_axis[i]
		if absf(dx * ax.x + dz * ax.z) >= hw or absf(dz * ax.x - dx * ax.z) >= hl:
			continue
		# Die Seite, auf der die Figur selbst steht (weiter außerhalb): deren Normale – von p aus gerechnet kippte sie,
		# sobald der Vorlaufpunkt hinter der Wagenmitte liegt.
		var mx := me.x - c.x
		var mz := me.z - c.z
		var sx := mx * ax.x + mz * ax.z
		var sz := mz * ax.x - mx * ax.z
		var n := Vector3(-ax.z, 0.0, ax.x) * (1.0 if sz >= 0.0 else -1.0)
		if absf(sx) - half.x >= absf(sz) - half.y:
			n = Vector3(ax.x, 0.0, ax.z) * (1.0 if sx >= 0.0 else -1.0)
		if dir == Vector3.ZERO or dir.dot(n) < 0.0:
			return n
	return Vector3.ZERO


## Schnappschuss der wachen Bodenwagen und Wracks (Mitte, Querachse, halbe Maße) für ALLE Läufer, höchstens alle
## RUN_CAR_REFRESH_MS neu: einmal über traffic.awake statt je Läufer und Prüfung. Die Felder wachsen nur (kein Neuanlegen).
func _run_cars_refresh() -> void:
	var now := Time.get_ticks_msec()
	if now - _run_cars_ms < RUN_CAR_REFRESH_MS:
		return
	_run_cars_ms = now
	_run_cars_n = 0
	_run_cars_grid.clear()
	var traffic := _run_traffic()
	if traffic == null:
		return
	var list: Variant = traffic.get("awake")
	var wrecks: Variant = traffic.get("wrecks")
	# Spursperren: gelandete Flugwagen und die Stellvertreter von traffic.add_lane_block (gelandete Polizei-Flugstreife) –
	# ohne Flugwagen-Filter, die Höhe entscheidet der Aufrufer (RUN_CAR_DY). Fehlt das Feld, bleibt es bei Wagen und Wracks.
	var blocks: Variant = traffic.get("_lane_blocks")
	var total := (list as Array).size() if list is Array else 0
	total += (wrecks as Array).size() if wrecks is Array else 0
	total += (blocks as Array).size() if blocks is Array else 0
	if _run_cars_pos.size() < total:
		_run_cars_pos.resize(total)
		_run_cars_axis.resize(total)
		_run_cars_half.resize(total)
	if list is Array:
		for car: Variant in list:
			if car == null or (bool(car.flyer) and not bool(car.parked)):
				continue   # Flugwagen in der Luft (traffic.is_airborne)
			_run_car_add(car.node, Vector2(float(car.half_width), float(car.half_length)))
	if wrecks is Array:
		for node: Variant in wrecks:
			_run_car_add(node, _run_wreck_half(node))
	if blocks is Array:
		for block: Variant in blocks:
			if block != null:
				_run_car_add(block.node, Vector2(float(block.half_width), float(block.half_length)))
	# Raster für _car_steer: jeder Wagen in alle Zellen, die sein Umkreis plus Körper, Rand und Vorlauf berührt
	for i in _run_cars_n:
		var c := _run_cars_pos[i]
		var half := _run_cars_half[i]
		var reach := half.length() + CAR_STEER_REACH
		for gx in range(floori((c.x - reach) / CAR_STEER_CELL), floori((c.x + reach) / CAR_STEER_CELL) + 1):
			for gz in range(floori((c.z - reach) / CAR_STEER_CELL), floori((c.z + reach) / CAR_STEER_CELL) + 1):
				var key := Vector2i(gx, gz)
				var bucket: Variant = _run_cars_grid.get(key)
				if bucket == null:
					_run_cars_grid[key] = [i]
				else:
					(bucket as Array).append(i)


## Halbe Breite/Länge eines Wracks: seine Meta RUN_WRECK_META, sonst RUN_WRECK_HALF.
static func _run_wreck_half(node: Variant) -> Vector2:
	if is_instance_valid(node) and node is Node3D and (node as Node3D).has_meta(RUN_WRECK_META):
		var half: Variant = (node as Node3D).get_meta(RUN_WRECK_META)
		if half is Vector2:
			return half
	return RUN_WRECK_HALF


static func _run_car_add(node: Variant, half: Vector2) -> void:
	if not (node is Node3D) or not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
		return
	if _run_cars_n >= _run_cars_pos.size():
		return
	var t := (node as Node3D).global_transform
	var ax := Vector3(t.basis.x.x, 0.0, t.basis.x.z)
	if ax.length_squared() < 0.0001:
		return   # hochkant (Salto, Trümmer): kein Grundriss am Boden
	_run_cars_pos[_run_cars_n] = t.origin
	_run_cars_axis[_run_cars_n] = ax.normalized()
	_run_cars_half[_run_cars_n] = half
	_run_cars_n += 1


## Wegrichtung dir (waagerecht, normiert) vor einem Wagen umlenken (siehe CAR_STEER_*). next_point = nächster Wegpunkt des
## NavigationAgent. Liefert dir unverändert, wenn voraus kein Wagen steht – der Regelfall: eine Rasterzelle, leer.
func _car_steer(dir: Vector3, next_point: Vector3) -> Vector3:
	if not Config.VEHICLE_BODIES:
		return dir
	_run_cars_refresh()
	var skip_d := -1.0
	var out := dir
	var here := global_position
	var goal := nav_agent.target_position
	var goal_d := Vector2(goal.x - here.x, goal.z - here.z).length()
	if not _run_cars_grid.is_empty():
		var r := _body_r + CAR_STEER_MARGIN
		var v := speed * speed_factor * gait * slow * ground_pace
		# Vorausblick höchstens bis zum nächsten Wegpunkt: Mit 6 m/s reichte er (2,5 m) über einen Wegpunkt NEBEN dem Wagen
		# hinaus in den Grundriss, und die Figur pendelte vor dem Punkt hin und her (gemessen 11.11., quer0)
		var look := minf(_body_r + CAR_STEER_AHEAD + v * CAR_STEER_SPEED, Vector2(next_point.x - here.x, next_point.z - here.z).length())
		var probe := here + dir * look
		var bucket: Variant = _run_cars_grid.get(Vector2i(floori(probe.x / CAR_STEER_CELL), floori(probe.z / CAR_STEER_CELL)))
		if bucket != null:
			for i: int in bucket:
				if i >= _run_cars_n:
					continue
				var c := _run_cars_pos[i]
				var dy := c.y - here.y
				if dy < RUN_CAR_DY.x or dy > RUN_CAR_DY.y:
					continue   # Flugwagen oben, Figur auf einer Etage oder Brücke
				var ax := _run_cars_axis[i]   # Querachse (waagerecht, normiert); längs ist (-ax.z, 0, ax.x)
				var half := _run_cars_half[i]
				var ex := half.x + r
				var ez := half.y + r
				var px := probe.x - c.x
				var pz := probe.z - c.z
				if absf(px * ax.x + pz * ax.z) >= ex or absf(pz * ax.x - px * ax.z) >= ez:
					continue
				var tx := next_point.x - c.x
				var tz := next_point.z - c.z
				if absf(tx * ax.x + tz * ax.z) < ex and absf(tz * ax.x - tx * ax.z) < ez:
					# Wegpunkt im Wagen. Ist es das Ziel: nicht lenken (ZIEL IM WAGEN). Sonst sofort weiterschalten und herumlenken.
					if Vector2(goal.x - next_point.x, goal.z - next_point.z).length() <= 0.5:
						break
					var to_wp := Vector2(next_point.x - here.x, next_point.z - here.z).length()
					if goal_d > to_wp + CAR_STEER_SKIP_FAR:
						skip_d = to_wp + 0.15
				if _on_floor_map():
					break   # drinnen: Der Wagen steht draußen hinter der Wand
				# Welche Seite trifft die Figur auf ihrer Richtung ZUERST? Die mit der späteren Eintrittszeit (Strahl gegen Kasten,
				# je Achse ein Streifen). Schräg vor einer Ecke ist das die Stirnseite, nicht die längere Flanke – mit „weiter
				# außerhalb“ (wie _run_car_normal) lief sie dort die Flanke entlang VON der Ecke weg (gemessen 11.11., quer0).
				# Steht sie schon im erweiterten Grundriss: die Seite, aus der sie am wenigsten weit hineinragt.
				var mx := here.x - c.x
				var mz := here.z - c.z
				var sx := mx * ax.x + mz * ax.z
				var sz := mz * ax.x - mx * ax.z
				var right := Vector3(ax.x, 0.0, ax.z)
				var along := Vector3(-ax.z, 0.0, ax.x)
				var enter_x := -INF
				var enter_z := -INF
				if absf(sx) > ex:
					var ap := -dir.dot(right) * signf(sx)
					enter_x = (absf(sx) - ex) / ap if ap > 0.001 else INF
				if absf(sz) > ez:
					var ap := -dir.dot(along) * signf(sz)
					enter_z = (absf(sz) - ez) / ap if ap > 0.001 else INF
				var flank := enter_x >= enter_z
				if enter_x == -INF and enter_z == -INF:
					flank = absf(sx) - ex >= absf(sz) - ez
				var n := along * (1.0 if sz >= 0.0 else -1.0)
				var t := right
				var off := sx
				if flank:
					n = right * (1.0 if sx >= 0.0 else -1.0)
					t = along
					off = sz
				var into := dir.dot(n)
				if into >= 0.0:
					continue   # läuft schon von dieser Seite weg
				var slide := dir - n * into
				var s := slide.length()
				if s >= CAR_STEER_HEAD_ON:
					# schräg: an der Seite entlang, kaum nach außen (mit dem vollen Druck trieb sie längs 2 m von der Flanke weg)
					out = (slide / s + n * CAR_STEER_OUT * 0.25).normalized()
				else:
					# frontal: zum näheren Ende des Wagens (steht sie mittig, entscheidet der Rest der Wegrichtung)
					var side := 1.0
					if absf(off) > 0.05:
						side = signf(off)
					elif s > 0.001 and slide.dot(t) < 0.0:
						side = -1.0
					out = (t * side + n * CAR_STEER_OUT).normalized()
				_car_steer_ms = Time.get_ticks_msec() + CAR_STEER_PASS_MS
				break
	# ÜBERHOLTER WEGPUNKT: Kurz nach dem Umlenken liegt der nächste Wegpunkt oft schon hinter der Figur (sie ging am Wagen außen
	# herum, nicht über den Punkt). Ohne Weiterschalten ginge sie zu ihm zurück (gemessen 11.11., laengs0: 2 m zurück). Vorbei ist
	# er, wenn sie entlang des folgenden Wegstücks schon hinter ihm steht. Nur in diesem Fenster: die Wegkopie kostet eine Zuweisung.
	if skip_d < 0.0 and _car_steer_ms > 0 and Time.get_ticks_msec() < _car_steer_ms:
		var path := nav_agent.get_current_navigation_path()
		var idx := nav_agent.get_current_navigation_path_index()
		if idx >= 0 and idx + 1 < path.size():
			var w := path[idx]
			var w2 := path[idx + 1]
			var past := Vector2(here.x - w.x, here.z - w.z)
			var d := past.length()
			if past.dot(Vector2(w2.x - w.x, w2.z - w.z)) > 0.0 and d > nav_agent.path_desired_distance and goal_d > d + CAR_STEER_SKIP_FAR:
				skip_d = d + 0.15
	# WEGPUNKT IM WAGEN / ÜBERHOLT: Abstand fürs Weiterschalten nur so lange erhöhen, wie er der nächste ist
	if skip_d > 0.0:
		if _car_skip_keep < 0.0:
			_car_skip_keep = nav_agent.path_desired_distance
		nav_agent.path_desired_distance = maxf(skip_d, _car_skip_keep)
	elif _car_skip_keep > 0.0:
		nav_agent.path_desired_distance = _car_skip_keep
		_car_skip_keep = -1.0
	return out


## Steckt die Körpermitte im Kasten eines Wagens? Dann an der nächsten Seite hinaussetzen (siehe AUS DEM WAGEN). Eine Rasterzelle.
func _car_free() -> void:
	if not Config.VEHICLE_BODIES or in_vehicle != null or displaced or is_down or is_dead:
		return
	_run_cars_refresh()
	if _run_cars_grid.is_empty():
		return
	var here := global_position
	var bucket: Variant = _run_cars_grid.get(Vector2i(floori(here.x / CAR_STEER_CELL), floori(here.z / CAR_STEER_CELL)))
	if bucket == null:
		return
	for i: int in bucket:
		if i >= _run_cars_n:
			continue
		var c := _run_cars_pos[i]
		var dy := c.y - here.y
		if dy < RUN_CAR_DY.x or dy > RUN_CAR_DY.y:
			continue
		var ax := _run_cars_axis[i]
		var half := _run_cars_half[i]
		var mx := here.x - c.x
		var mz := here.z - c.z
		var sx := mx * ax.x + mz * ax.z
		var sz := mz * ax.x - mx * ax.z
		var in_x := half.x - absf(sx)   # > 0: so tief steckt die Mitte quer im Kasten
		var in_z := half.y - absf(sz)
		if in_x <= 0.0 or in_z <= 0.0:
			continue   # Mitte draußen: Berührt nur der Körper den Kasten, löst das move_and_slide
		if _on_floor_map():
			return     # drinnen: der Wagen steht draußen hinter der Wand
		var push := Vector3(ax.x, 0.0, ax.z) * (1.0 if sx >= 0.0 else -1.0) * (in_x + _body_r + CAR_FREE_GAP)
		if in_z < in_x:
			push = Vector3(-ax.z, 0.0, ax.x) * (1.0 if sz >= 0.0 else -1.0) * (in_z + _body_r + CAR_FREE_GAP)
		global_position = here + push
		velocity = Vector3.ZERO
		car_freed += 1
		return


## Der Verkehr: Knoten "Traffic" unter main.gd, über die Vorfahren gesucht und als Instanz-ID gemerkt (walker kennt main nicht).
## Nicht gefunden (Editor, Testszenen ohne Verkehr): höchstens alle 2 s neu suchen.
func _run_traffic() -> Object:
	if _run_traffic_id != 0:
		var known := instance_from_id(_run_traffic_id)
		if known != null and is_instance_valid(known) and known is Node and (known as Node).is_inside_tree():
			return known
		_run_traffic_id = 0
	var now := Time.get_ticks_msec()
	if now < _run_traffic_retry_ms:
		return null
	_run_traffic_retry_ms = now + 2000
	var node := get_parent()
	while node != null:
		var found := node.get_node_or_null(^"Traffic")
		if found != null:
			_run_traffic_id = found.get_instance_id()
			return found
		node = node.get_parent()
	return null


## Eigener Würfel je Person (xorshift, 32 Bit), gesät aus Instanz-ID und RUN_SALT – nie der gemeinsame Zufall. 0..1.
func _run_rand() -> float:
	if _run_seed == 0:
		_run_seed = (get_instance_id() ^ (RUN_SALT * 2654435761)) & 0xffffffff
		if _run_seed == 0:
			_run_seed = RUN_SALT
	var x := _run_seed
	x ^= (x << 13) & 0xffffffff
	x ^= x >> 17
	x ^= (x << 5) & 0xffffffff
	_run_seed = x
	return float(x & 0xffffff) / 16777216.0


func stunned() -> bool:
	return _stun > 0.0 or _stun_w > 0.0


## Animation der Betäubten: _physics_process animiert Liegende nicht, deshalb hier – höchstens einmal je Bild.
func _animate_stunned(delta: float) -> void:
	_anim_delta += delta * slow
	var frame := Engine.get_process_frames()
	if frame != _anim_frame:
		_anim_frame = frame
		_animate_walk(false, _anim_delta)
		_anim_delta = 0.0


## Glättungsfaktor f (gedacht für EINEN Schritt von 1/60 s) auf die echte Zeit delta umgerechnet. Bei 60 Hz bleibt
## er f; wird seltener animiert (niedrige Bildrate, animation_stride), wächst er so, dass die Pose in derselben
## Zeit gleich weit nachzieht wie vorher mit einem Aufruf je Physik-Schritt.
static func _k(f: float, delta: float) -> float:
	return 1.0 - pow(1.0 - f, delta * 60.0)


## Beine und Arme gegenläufig schwingen lassen; im Stand zurück in die Ruhelage und Idle-Bewegung.
func _animate_walk(moving: bool, delta: float) -> void:
	if rig.is_empty():
		return
	if hauling or _haul_w > 0.0:
		_haul_w = move_toward(_haul_w, 1.0 if hauling else 0.0, delta / HAUL_BLEND)   # Schleifpose (siehe hauling)
	var phase: float = rig["phase"]
	var swing := 0.0
	# ZIELEND LAUFEN (siehe LEG_YAW_MAX): Laufrichtung relativ zur Blickrichtung. Vorwärts = 0, seitlich ±PI/2.
	var steer := moving and facing_override
	var backward := false
	var leg_goal := 0.0
	if steer:
		var a := atan2(-_move_local.x, -_move_local.z)
		# Hysterese: Nahe LEG_BACK_FROM (Seitschritt mit Bandkorrektur, RVO schiebt) sprang die Hüfte sonst je Bild um 2 rad
		if _leg_back:
			_leg_back = absf(a) > LEG_BACK_FROM - 0.25
		else:
			_leg_back = absf(a) > LEG_BACK_FROM + 0.1
		if _leg_back:
			backward = true
			a = wrapf(a - signf(a) * PI, -PI, PI)   # rückwärts: Hüften zur Gegenrichtung drehen
		leg_goal = clampf(a, -LEG_YAW_MAX, LEG_YAW_MAX)
	if moving:
		# Schrittfolge nach dem echten Tempo (siehe STRIDE_PER_MS); beim Anlaufen gleich auf das Tempo, nicht von 0 hoch
		_stride_v = lerpf(_stride_v, _move_speed, _k(STRIDE_SMOOTH, delta)) if _stride_on else _move_speed
		_stride_on = true
		var step := delta * maxf(_stride_v, STRIDE_MIN_SPEED) * STRIDE_PER_MS
		phase += -step if backward else step
		swing = sin(phase) * (LEG_BACK_SWING if backward else 0.7)
	else:
		_stride_on = false
	rig["phase"] = phase
	var legs: Array = rig["legs"]
	var arms: Array = rig["arms"]
	# Treffer im Stand: Die Knie geben nach (Oberschenkel vor, Unterschenkel zurück – die Füße bleiben fast an
	# ihrer Stelle). Im Lauf nicht: Da macht der Rückstoß die Schritte.
	var buckle := 0.0 if moving else _slump
	legs[0].rotation.x = lerpf(legs[0].rotation.x, swing + 0.25 * buckle, _k(0.35, delta))
	legs[1].rotation.x = lerpf(legs[1].rotation.x, -swing + 0.25 * buckle, _k(0.35, delta))
	# Hüften in die Laufrichtung drehen; danach zurück auf 0 – nur solange noch etwas gedreht ist (Passanten: nichts)
	var yaw_set := steer
	if not steer:
		_leg_back = false
	if steer:
		_leg_yaw = lerp_angle(_leg_yaw, leg_goal, _k(LEG_YAW_RATE, delta))
	elif _leg_yaw != 0.0:
		_leg_yaw = lerpf(_leg_yaw, 0.0, _k(LEG_YAW_RATE, delta))
		if absf(_leg_yaw) <= 0.001:
			_leg_yaw = 0.0
		yaw_set = true
	if yaw_set:
		legs[0].rotation.y = _leg_yaw
		legs[1].rotation.y = _leg_yaw
	# Knie beugen sich, während das Bein nach vorn schwingt; Mantel- und Rockschöße schwingen mit den Beinen
	var knees: Array = rig.get("knees", [])
	if knees.size() == 2:
		var bend := cos(phase) * 0.9 if moving else 0.0
		knees[0].rotation.x = lerpf(knees[0].rotation.x, -maxf(0.0, bend) - 0.5 * buckle, _k(0.3, delta))
		knees[1].rotation.x = lerpf(knees[1].rotation.x, -maxf(0.0, -bend) - 0.5 * buckle, _k(0.3, delta))
	var tails: Array = rig.get("coat", [])
	for i in tails.size():
		tails[i].rotation.x = legs[i].rotation.x * 0.55
		if yaw_set:
			tails[i].rotation.y = 0.5 * _leg_yaw
	var arm_swing := swing * 0.6
	var on_phone := _animate_body(moving, delta)
	var elbows: Array = rig.get("elbows", [])
	if not rig.has("arm_z"):
		rig["arm_z"] = [arms[0].rotation.z, arms[1].rotation.z]
	var idle: Dictionary = rig.get("idle", {})
	var sway := 0.0 if moving else sin(float(idle.get("t", 0.0)) * 1.6 + 1.0) * 0.03

	# Linker Arm: schwingt gegengleich (Ellbogen beugt sich beim Vorschwingen) – oder Handy, Waffe stützen, Hände hoch
	var left_shoulder := -arm_swing + sway
	var left_elbow := 0.2 + maxf(0.0, -arm_swing) * 0.6
	var left_z: float = rig["arm_z"][0]
	if hands_up:
		left_shoulder = 2.7
		left_elbow = 0.25
	elif on_phone:
		left_shoulder = 0.3
		left_elbow = 1.35
		left_z = 0.35
	elif left_arm_pose > 0.0:
		# Der Stützarm muss dieselbe Neigung mitmachen, sonst reißt der zweihändige Anschlag auseinander
		left_shoulder = left_arm_pose + arm_swing * 0.1 + aim_pitch
		left_elbow = left_elbow_pose
		left_z = left_arm_inward
	# Rechter Arm: schwingt – oder hält die Waffe im Anschlag, dann mit der Zielneigung
	var right_shoulder := right_arm_pose + arm_swing * right_arm_swing - sway + aim_pitch
	var right_elbow := right_elbow_pose + maxf(0.0, arm_swing) * 0.6 * right_arm_swing
	if hands_up:
		right_shoulder = 2.7
		right_elbow = 0.25
	# HOCKE: rechte Hand zum Boden, linker Unterarm aufs Knie – überblendet mit dem Anteil der Hocke, damit auch
	# ein Agent mit gezogener Waffe (Zielneigung, Stützarm) sauber hinein- und wieder herausgeht.
	if _squat > 0.0 and stunned():
		right_shoulder = lerpf(right_shoulder, STUN_ARM, _squat)
		right_elbow = lerpf(right_elbow, STUN_ELBOW, _squat)
		left_shoulder = lerpf(left_shoulder, STUN_ARM, _squat)
		left_elbow = lerpf(left_elbow, STUN_ELBOW, _squat)
		left_z = lerpf(left_z, float(rig["arm_z"][0]), _squat)
	elif _squat > 0.0:
		var armed := right_arm_pose > 0.5   # Waffe im Anschlag (AIM 1,05), nicht locker getragene Ausrüstung (0,2)
		if armed:
			right_shoulder = lerpf(right_shoulder, SQUAT_GUN_ARM, _squat)
			right_elbow = lerpf(right_elbow, SQUAT_GUN_ELBOW, _squat)
			left_shoulder = lerpf(left_shoulder, SQUAT_REACH_ARM, _squat)
			left_elbow = lerpf(left_elbow, SQUAT_REACH_ELBOW, _squat)
		else:
			right_shoulder = lerpf(right_shoulder, SQUAT_REACH_ARM, _squat)
			right_elbow = lerpf(right_elbow, SQUAT_REACH_ELBOW, _squat)
			left_shoulder = lerpf(left_shoulder, SQUAT_LEFT_ARM, _squat)
			left_elbow = lerpf(left_elbow, SQUAT_LEFT_ELBOW, _squat)
		# Stützarm einer Zweihandwaffe (SUPPORT_INWARD) zurück an die Seite, sonst hinge er vor dem Bauch
		left_z = lerpf(left_z, float(rig["arm_z"][0]), _squat)
	# TREFFER-REAKTION: Beim Ruck fliegen die Arme kurz auseinander (eine Waffe im Anschlag weniger), danach
	# greift eine Hand zur Wunde – mit gezogener Waffe die freie linke. Die rechte Seite bekommt dafür eine
	# eigene Seitwärtsdrehung (sonst setzt nur der linke Arm rotation.z).
	var right_z: float = float(rig["arm_z"][1]) + right_arm_inward
	var fast := _reacting() or _wound > 0.0
	if fast:
		var aimed := right_arm_pose > 0.5
		left_shoulder += 0.35 * _jolt
		right_shoulder += 0.35 * _jolt * (0.3 if aimed else 1.0)
		left_elbow += 0.5 * _jolt
		right_elbow += 0.5 * _jolt * (0.3 if aimed else 1.0)
		left_z -= 0.4 * _jolt
		right_z += 0.4 * _jolt * (0.3 if aimed else 1.0)
		if _wound > 0.0:
			if _wound_left or aimed:
				left_shoulder = lerpf(left_shoulder, 0.75, _wound)
				left_elbow = lerpf(left_elbow, 1.9, _wound)
				left_z = lerpf(left_z, 0.45, _wound)
			else:
				right_shoulder = lerpf(right_shoulder, 0.75, _wound)
				right_elbow = lerpf(right_elbow, 1.9, _wound)
				right_z = lerpf(right_z, -0.45, _wound)
	# LEICHE SCHLEIFEN (hauling): die LINKE Hand hinter sich am Kragen, nur ein kleiner Ruck je Schritt; der rechte Arm schwingt
	# normal weiter (Cyborgs, eine Hand genügt). NACH der Treffer-Reaktion, denn die Leiche hängt an genau diesem Punkt
	# (corpse_haul.gd) – ein Griff zur Wunde ließe sie sichtbar los; der Ruck eines Treffers kommt kleiner obendrauf. Beim
	# Zupacken gilt erst die Hocke (1 - _squat).
	var haul := _haul_w * (1.0 - _squat)
	if haul > 0.0:
		var tug := arm_swing * HAUL_SWING + 0.15 * _jolt
		left_shoulder = lerpf(left_shoulder, HAUL_ARM + tug, haul)
		left_elbow = lerpf(left_elbow, HAUL_ELBOW, haul)
		# Seitwärts: links NEGATIV ist vom Körper weg (POSITIV wäre zur Mitte, vgl. Griff zur Wunde)
		left_z = lerpf(left_z, float(rig["arm_z"][0]) - HAUL_OUTWARD, haul)
	# WURF (haul_heave): ausholen nach hinten unten, durchziehen nach vorn oben, zurück – exakt gesetzt (siehe HEAVE_TIME)
	var heaving := heave_time > 0.0
	if heaving:
		var hv := _heave_weights()
		left_shoulder = lerpf(lerpf(left_shoulder, HEAVE_WIND_ARM, hv.x), HEAVE_ARM, hv.y)
		right_shoulder = lerpf(lerpf(right_shoulder, HEAVE_WIND_ARM, hv.x), HEAVE_ARM, hv.y)
		left_elbow = lerpf(lerpf(left_elbow, 0.35, hv.x), 0.1, hv.y)
		right_elbow = lerpf(lerpf(right_elbow, 0.35, hv.x), 0.1, hv.y)
		fast = true
	# ZUSTOSSEN (_animate_stab): rechter Arm holt nach hinten aus und schnellt gestreckt nach vorn zur Körpermitte,
	# der linke schwingt gegen. Exakt gesetzt (arm_k = 1) – mit dem üblichen Nachziehen käme der Stoß nie an.
	var stabbing := _stab_w > 0.0 or _stab_wind > 0.0
	if stabbing:
		var rest_z: float = rig["arm_z"][1]
		right_shoulder = lerpf(right_shoulder, -0.35, _stab_wind)
		right_elbow = lerpf(right_elbow, 1.5, _stab_wind)
		right_z = lerpf(right_z, rest_z + 0.15, _stab_wind)
		right_shoulder = lerpf(right_shoulder, 1.45 + clampf(aim_pitch, -0.5, 0.3), _stab_w)
		right_elbow = lerpf(right_elbow, 0.05, _stab_w)
		right_z = lerpf(right_z, rest_z - 0.12, _stab_w)
		left_shoulder = lerpf(left_shoulder, -0.5, maxf(_stab_w, _stab_wind * 0.5))
		left_elbow = lerpf(left_elbow, 0.4, _stab_w)
		fast = true
	var arm_k := _k(0.5 if fast else 0.2, delta)
	if stabbing or heaving:
		arm_k = 1.0
	arms[0].rotation.x = lerpf(arms[0].rotation.x, left_shoulder, arm_k)
	arms[1].rotation.x = lerpf(arms[1].rotation.x, right_shoulder, arm_k)
	arms[0].rotation.z = lerpf(arms[0].rotation.z, left_z, _k(0.5 if fast else 0.15, delta))
	arms[1].rotation.z = lerpf(arms[1].rotation.z, right_z, _k(0.5 if fast else 0.15, delta))
	if elbows.size() == 2:
		elbows[0].rotation.x = lerpf(elbows[0].rotation.x, left_elbow, arm_k)
		elbows[1].rotation.x = lerpf(elbows[1].rotation.x, right_elbow, arm_k)

## NEUTRALER STAND (Plan „Lebendige Stadt“, AP1): Beine, Arme, Oberkörper und Kopf EINMAL ganz in die Ruhelage – für Figuren, die
## gleich einfrieren (pedestrian.set_asleep). Vorher blieb eine ruhende Figur mitten im Schritt stehen, beim weiten Zoom gut zu sehen.
## Ein Aufruf von _animate_walk(false, 1.0): Mit einer Sekunde schließt jedes Nachziehen (_k) praktisch ganz. Handy weg, Blick
## geradeaus. Liegende, Bahnläufer und Figuren ohne Rig bleiben, wie sie sind. Den Körperschwenk im Stand (_idle_turn) sperrt der
## Aufrufer selbst (pedestrian: asleep ist vorher gesetzt, _idle_turn_amp liefert dann 0) – sonst drehte dieser eine lange Schritt
## die ganze Figur.
func settle_pose() -> void:
	if rig.is_empty() or is_down or _script_on:
		return
	if not rig.has("idle"):
		_animate_walk(false, 0.0)   # legt nur die Idle-Werte an (_animate_body; mit 0 s zieht nichts nach)
	var idle: Dictionary = rig.get("idle", {})
	if not idle.is_empty():
		idle["phone"] = 0.0
		idle["yaw"] = 0.0
		idle["pitch"] = 0.0
		idle["look_timer"] = maxf(float(idle["look_timer"]), 2.0)   # kein neuer Zufallsblick in diesem langen Schritt
	_stride_on = false
	_animate_walk(false, 1.0)
	_anim_delta = 0.0


## Zustoßen in Richtung dir (Molecular Dissolver). Der Aufrufer hält die Figur an (move_to auf die eigene Stelle).
func stab(dir: Vector3) -> void:
	if is_down or is_dead or rig.is_empty():
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	_stab_dir = flat.normalized() if flat.length_squared() > 0.0001 else -global_transform.basis.z
	stab_time = STAB_TIME
	_lunge_pending = true


## Oberkörper beim Zustoßen: ausholen (rechte Schulter zurück), dann Drehung nach vorn und Vorlehnen, Kopf bleibt
## auf dem Ziel. VORZEICHEN: upper.rotation.y POSITIV bringt die rechte Schulter nach vorn, rotation.x NEGATIV lehnt
## vor. Alles exakt gesetzt; am Ende steht der Oberkörper wieder gerade und auf seiner Höhe.
func _animate_stab(delta: float, s: float, base_y: float, upper: Node3D, head: Node3D) -> void:
	stab_time = maxf(stab_time - delta, 0.0)
	var e := STAB_TIME - stab_time
	_stab_wind = smoothstep(0.0, STAB_WIND, e) * (1.0 - smoothstep(STAB_WIND, STAB_THRUST, e))
	_stab_w = smoothstep(STAB_WIND, STAB_THRUST, e) * (1.0 - smoothstep(STAB_HOLD, STAB_TIME, e))
	if _lunge_pending and e >= STAB_WIND:
		_lunge_pending = false
		_shove = _stab_dir * STAB_LUNGE
	var twist := -0.3 * _stab_wind + 0.35 * _stab_w
	upper.rotation.y = twist
	upper.rotation.x = 0.06 * _stab_wind - 0.3 * _stab_w
	upper.rotation.z = lerpf(upper.rotation.z, 0.0, _k(0.3, delta))
	upper.position.y = base_y - 0.05 * s * _stab_w
	head.rotation.y = -0.8 * twist
	head.rotation.x = -0.12 * _stab_w
	if stab_time <= 0.0:
		_end_stab()
		upper.rotation.y = 0.0
		upper.position.y = base_y


## Zustoßen sofort beenden (Tod, Umwurf, Ende der Bewegung).
func _end_stab() -> void:
	stab_time = 0.0
	_stab_w = 0.0
	_stab_wind = 0.0
	_lunge_pending = false


## Wurf einleiten (corpse_haul.throw, siehe HEAVE_TIME): HEAVE_TIME stillstehen und die Leiche nach vorn oben schwingen.
## Losgelassen wird beim Aufrufer (HEAVE_RELEASE); die Blickrichtung zum Ziel setzt er auch.
func haul_heave() -> void:
	if is_down or is_dead or rig.is_empty():
		return
	heave_time = HEAVE_TIME


## Anteile des Wurfs jetzt: x = Ausholen (steigt bis HEAVE_WIND, fällt bis HEAVE_RELEASE), y = Durchziehen (steigt bis
## HEAVE_RELEASE, kurz halten, fällt bis HEAVE_TIME). An jeder Grenze stetig – am Ende gilt wieder die normale Pose.
func _heave_weights() -> Vector2:
	if heave_time <= 0.0:
		return Vector2.ZERO
	var e := HEAVE_TIME - heave_time
	var wind := smoothstep(0.0, HEAVE_WIND, e) * (1.0 - smoothstep(HEAVE_WIND, HEAVE_RELEASE, e))
	var fling := smoothstep(HEAVE_WIND, HEAVE_RELEASE, e) * (1.0 - smoothstep(HEAVE_RELEASE + 0.04, HEAVE_TIME, e))
	return Vector2(wind, fling)


## HOCKE mit Anteil w (0 = Stand, 1 = ganz unten). Setzt Hüften (Position und Winkel), Knie, Oberkörper und
## Mantelschöße EXAKT (ohne Nachziehen), damit die Sohlen während der ganzen Bewegung auf ihrer Stelle bleiben.
## Die Grundstellungen von Hüften und Schößen werden beim ersten Mal gemerkt: Nur die Hocke verschiebt sie.
func _pose_squat(w: float, s: float, base_y: float) -> void:
	_squat = w
	_leg_yaw = 0.0
	_leg_back = false
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	var tails: Array = rig.get("coat", [])
	var upper: Node3D = rig.get("upper")
	if not rig.has("squat_base"):
		var hips: Array = []
		for leg: Node3D in legs:
			hips.append(leg.position)
		var tail_pos: Array = []
		var tail_len: Array = []
		for tail: Node3D in tails:
			tail_pos.append(tail.position)
			tail_len.append(maxf(-_lowest_y(tail, Transform3D.IDENTITY), 0.05))
		rig["squat_base"] = {"hips": hips, "tails": tail_pos, "tail_len": tail_len}
	var base: Dictionary = rig["squat_base"]
	var hip_y := lerpf(LEG_THIGH + LEG_SHIN, SQUAT_HIP, w)
	var back := SQUAT_BACK * w
	var drop := (LEG_THIGH + LEG_SHIN - hip_y) * s
	var angles := _leg_ik(hip_y, back, LEG_THIGH, LEG_SHIN)
	for i in legs.size():
		var leg: Node3D = legs[i]
		var hip_base: Vector3 = base["hips"][i]
		leg.position = hip_base + Vector3(0.0, -drop, back * s)
		leg.rotation.x = angles.x
		leg.rotation.z = signf(hip_base.x) * SQUAT_SPLAY * w  # Knie nach außen
		leg.rotation.y = 0.0   # Hüftdrehung des zielenden Laufens (LEG_YAW_MAX) gilt in der Hocke nicht
		if i < knees.size():
			var knee: Node3D = knees[i]
			knee.rotation.x = angles.y
			# SCHUH FLACH: Der Schuh hängt starr am Unterschenkel und kippte mit ihm – die Spitze steckte ~9 cm
			# im Boden. Gegendrehung um seinen Ursprung (= Sohlpunkt), die Lage bleibt dieselbe.
			var feet: Array = rig.get("feet", [])
			if i < feet.size() and feet[i] != null:
				(feet[i] as Node3D).quaternion = (leg.basis * knee.basis).inverse().get_rotation_quaternion()
	for i in tails.size():
		var tail: Node3D = tails[i]
		if i >= (base["tails"] as Array).size():
			continue
		var tail_base: Vector3 = base["tails"][i]
		tail.position = tail_base + Vector3(0.0, -drop, back * s)
		var lean := lerpf(tail.rotation.x, angles.x * 0.45, w)  # Schöße legen sich über die Oberschenkel
		tail.rotation.x = lean
		tail.rotation.y = 0.0
		# KÜRZEN statt in den Boden schieben: Der Saum lag sonst bis 0,5 m unter dem Belag (Robe, Langmantel).
		var length: float = base["tail_len"][i]
		var room := tail.position.y - 0.12  # Saum mit Rand: der tiefste Punkt liegt hinten, nicht in der Mitte
		tail.scale.y = clampf(room / maxf(length * cos(lean), 0.05), 0.3, 1.0) if w > 0.0 else 1.0
	if upper != null:
		upper.position = Vector3(upper.position.x, base_y - drop, back * s)
		upper.rotation.x = SQUAT_LEAN * w


## Tiefster Punkt aller Meshes unter node in dessen Raum (für die Schoßlänge).
static func _lowest_y(node: Node, xform: Transform3D) -> float:
	var lowest := 0.0
	for child in node.get_children():
		if not child is Node3D:
			continue
		var t: Transform3D = xform * (child as Node3D).transform
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var box: AABB = (child as MeshInstance3D).mesh.get_aabb()
			for k in 8:
				lowest = minf(lowest, (t * box.get_endpoint(k)).y)
		lowest = minf(lowest, _lowest_y(child, t))
	return lowest


## Treffer-Reaktion nachführen: Die Ziele klingen ab, Ruck und Zusammensacken folgen ihnen verschieden schnell.
func _update_react(delta: float) -> void:
	_jolt_hold -= delta
	_slump_hold -= delta
	if _jolt_hold <= 0.0:
		_jolt_goal = maxf(_jolt_goal - REACT_JOLT_DECAY * delta, 0.0)
	if _slump_hold <= 0.0:
		_slump_goal = maxf(_slump_goal - REACT_SLUMP_DECAY * delta, 0.0)
	_wound_goal = maxf(_wound_goal - REACT_WOUND_DECAY * delta, 0.0)
	_jolt = lerpf(_jolt, _jolt_goal, 1.0 - exp(-REACT_JOLT_RATE * delta))
	_slump = lerpf(_slump, _slump_goal, 1.0 - exp(-REACT_SLUMP_RATE * delta))
	_wound = lerpf(_wound, _wound_goal, 1.0 - exp(-8.0 * delta))
	if _jolt_goal <= 0.0 and _jolt < 0.003:
		_jolt = 0.0
	if _slump_goal <= 0.0 and _slump < 0.003:
		_slump = 0.0
	if _wound_goal <= 0.0 and _wound < 0.003:
		_wound = 0.0


func _reacting() -> bool:
	return _jolt > 0.0 or _slump > 0.0


## Zusatzneigung des Oberkörpers (x vor/zurück, y Drehung, z seitlich). VORZEICHEN: positives x kippt nach
## HINTEN; ein Stoß nach hinten (+z im Figurenraum) wirft ihn zurück, danach krümmt er sich nach vorn.
## Ein Stoß nach rechts (+x) neigt ihn nach rechts – das heißt NEGATIVES z.
func _react_upper() -> Vector3:
	return Vector3(0.8 * _jolt * _react_dir.z - 0.6 * _slump, 0.35 * _jolt * _react_dir.x, -0.5 * _jolt * _react_dir.x)


func _react_head() -> float:
	return 0.8 * _jolt * _react_dir.z - 0.5 * _slump


## Zwei-Glied-IK in der Seitenebene: Hüftgelenk hip_y über der Sohle und back nach hinten versetzt – welche
## Winkel bringen die Sohle genau unter die alte Fußstelle? Liefert (Oberschenkel, Knie) in rotation.x:
## Oberschenkel POSITIV = nach vorn, Knie NEGATIV = Unterschenkel nach hinten (wie beim Gehen).
static func _leg_ik(hip_y: float, back: float, thigh: float, shin: float) -> Vector2:
	var d := clampf(sqrt(back * back + hip_y * hip_y), absf(thigh - shin) + 0.001, thigh + shin - 0.0001)
	var knee_inner := acos(clampf((thigh * thigh + shin * shin - d * d) / (2.0 * thigh * shin), -1.0, 1.0))
	var alpha := atan2(back, hip_y)
	var beta := acos(clampf((thigh * thigh + d * d - shin * shin) / (2.0 * thigh * d), -1.0, 1.0))
	return Vector2(alpha + beta, -(PI - knee_inner))


## Hocke sofort beenden (Sturz, Tod, Einsteigen, Etagenwechsel, Displacertron): Hüften und Oberkörper zurück,
## sonst läge die Figur mit versetzten Beinen da oder tauchte später gehockt wieder auf.
func end_squat() -> void:
	if _squat <= 0.0 and place_down <= 0.0:
		return
	place_down = 0.0
	if not rig.is_empty() and rig.has("idle"):
		_pose_squat(0.0, body_height / 1.8, float(rig["idle"]["base_y"]))
	_squat = 0.0


## UMDREHEN IM STAND (Wunsch des Spielers 2026-10-08: „leute die idlen sollen sich hin und her drehen“). Vorher drehte sich
## nur der Kopf (idle["yaw"]), der Körper blieb starr in seiner Richtung. Jetzt schwenkt die Figur alle IDLE_TURN_EVERY
## Sekunden abwechselnd nach links und rechts (IDLE_TURN_MIN..MAX Radiant um die Richtung, in der sie zuletzt gestanden
## hat): der Kopf geht voran, der Oberkörper (IDLE_TURN_TORSO) folgt, die Beine – also die ganze Figur, rotation.y –
## zuletzt (IDLE_TURN_FEET). Wer läuft, zielt, steht als Posten oder kämpft, wird nicht angefasst (_idle_turn_amp).
const IDLE_TURN_MIN := 0.4
const IDLE_TURN_MAX := 0.95
const IDLE_TURN_EVERY := Vector2(3.0, 7.0)
const IDLE_TURN_TORSO := 0.045       # Lerp-Anteil je 1/60 s (_k)
const IDLE_TURN_FEET := 0.035
const POST_TURN_AMP := 0.55         # Posten schwenken enger als Passanten: 0,22..0,52 rad um ihre Blickrichtung
const IDLE_TURN_TWIST_MAX := 0.55    # so weit darf sich der Oberkörper gegen die Beine verdrehen
## Faktor auf den Schwenk im Stand (Plan „Lebendige Stadt“, AP1): 1 = wie immer, 0 = gar kein Körperschwenk – im Gesprächskreis hält
## die Figur ihre Richtung zur Mitte, nur der Kopf geht mit (look_point).
var idle_turn_scale := 1.0
## BLICKPUNKT (Plan „Lebendige Stadt“, AP1): Statt sich zufällig umzuschauen, hält die stehende Figur den Kopf zu diesem Weltpunkt –
## Zuhörer im Gesprächskreis zum Sprecher. Nur der Kopf dreht sich (idle yaw, ±LOOK_YAW_MAX gegen den Oberkörper), aufs Handy schaut
## sie dabei nicht. Liegt der Punkt etwa auf Fußhöhe der Figur (Füße eines anderen auf derselben Ebene, LOOK_SAME_LEVEL), schaut sie
## waagerecht; sonst neigt sie den Kopf leicht hinauf oder hinab. Vector3.INF = Zufallsblick wie immer.
var look_point := Vector3.INF
const LOOK_YAW_MAX := 0.9
const LOOK_SAME_LEVEL := 0.6


## Wie weit sich die stehende Figur umdreht (Anteil von IDLE_TURN_MIN/MAX; 0 = gar nicht). Wer angehalten wird
## (Kontrolle, Hände hoch), Geparkte, Gefallene und wer im Fahrzeug sitzt, bleiben, wie sie sind. Posten (post_sway) schwenken
## mit POST_TURN_AMP. Pedestrian sperrt zusätzlich Gefecht, Panik und Bekehrung. Wer eine Leiche schleift oder wirft
## (hauling, heave_time), dreht sich nicht: Die Leiche am Seil schwänge jede Drehung mit.
func _idle_turn_amp() -> float:
	if parked or is_down or is_dead or displaced or in_vehicle != null or boarding != null or hands_up \
			or psycho_time > 0.0 or run_dir != Vector3.ZERO or hauling or heave_time > 0.0:
		return 0.0
	if post_sway and (hold_still or facing_override):
		return POST_TURN_AMP
	return 0.0 if hold_still else 1.0


## Ein Posten (post_sway) wird nicht von _idle_turn gedreht, sondern von dem, der seine Blickrichtung hält (Gehen/Zielen
## in _on_velocity_computed, bei lookouts deren _hold): Der holt sich hier den Versatz der Beine ab (Radiant).
func post_turn() -> float:
	if not post_sway or not rig.has("idle") or _idle_turn_amp() <= 0.0:
		return 0.0
	return float(rig["idle"]["turn_feet"])


## Schwenk der stehenden Figur (siehe IDLE_TURN_*): dreht die Figur selbst (rotation.y = Beine) und liefert die
## Verdrehung des Oberkörpers gegen sie (Radiant, kommt auf upper.rotation.y). Die Grundrichtung ist die, in der die
## Figur zuletzt gestanden hat: Hat jemand anderes sie inzwischen gedreht (Laufen, Zielen, Tween, Hostess zur Straße)
## oder lief die Figur zwischendurch etwas anderes (Hocke, Betäubung), fängt der Schwenk dort neu an.
func _idle_turn(idle: Dictionary, t: float, delta: float) -> float:
	var amp := _idle_turn_amp() * idle_turn_scale
	if amp <= 0.0:
		idle["turn_t"] = -1.0e9
		idle["turn_torso"] = 0.0
		idle["turn_feet"] = 0.0
		idle["lead"] = 0.0
		return 0.0
	var driven := post_sway and (hold_still or facing_override)   # Posten: die Blickrichtung hält ein anderer
	if t - float(idle["turn_t"]) > delta * 1.5 + 0.001 \
			or (not driven and absf(angle_difference(rotation.y, float(idle["turn_seen"]))) > 0.005):
		idle["turn_base"] = rotation.y
		idle["turn_goal"] = 0.0
		idle["turn_torso"] = 0.0
		idle["turn_feet"] = 0.0
		idle["turn_timer"] = randf_range(IDLE_TURN_EVERY.x * 0.4, IDLE_TURN_EVERY.y * 0.7)   # erst kurz stehen
	idle["turn_t"] = t
	if float(idle["phone"]) <= 0.0:   # aufs Handy geschaut wird mit ruhigem Körper
		idle["turn_timer"] = float(idle["turn_timer"]) - delta
		if float(idle["turn_timer"]) <= 0.0:
			idle["turn_timer"] = randf_range(IDLE_TURN_EVERY.x, IDLE_TURN_EVERY.y)
			var side := -float(idle["turn_side"])
			idle["turn_side"] = side
			var goal := side * randf_range(IDLE_TURN_MIN, IDLE_TURN_MAX) * amp
			idle["turn_goal"] = goal
			# der Kopf geht voran und hält die Blickrichtung, bis der Körper nachgekommen ist
			idle["yaw"] = clampf((goal - float(idle["turn_torso"])) * 0.55, -0.9, 0.9)
			idle["pitch"] = randf_range(-0.05, 0.1)
			idle["look_timer"] = maxf(float(idle["look_timer"]), 1.8)
	var torso := lerpf(float(idle["turn_torso"]), float(idle["turn_goal"]), _k(IDLE_TURN_TORSO, delta))
	var feet := lerpf(float(idle["turn_feet"]), torso, _k(IDLE_TURN_FEET, delta))
	idle["turn_torso"] = torso
	idle["turn_feet"] = feet
	idle["lead"] = clampf((float(idle["turn_goal"]) - torso) * 0.6, -0.9, 0.9)
	if not driven:
		rotation.y = float(idle["turn_base"]) + feet
		idle["turn_seen"] = rotation.y
	return clampf(torso - feet, -IDLE_TURN_TWIST_MAX, IDLE_TURN_TWIST_MAX)


## Oberkörper und Kopf: beim Gehen federn und leicht nach vorn neigen; im Stand atmen, Gewicht verlagern, sich
## umschauen (Kopf, dazu abwechselnd der ganze Körper: _idle_turn) und ab und zu aufs Handy schauen. Liefert, ob die
## Figur gerade aufs Handy schaut.
func _animate_body(moving: bool, delta: float) -> bool:
	var upper: Node3D = rig.get("upper")
	var head: Node3D = rig.get("head")
	if upper == null or head == null:
		return false
	if not rig.has("idle"):
		rig["idle"] = {"t": randf() * 10.0, "base_y": upper.position.y, "look_timer": randf_range(1.0, 3.0),
			"yaw": 0.0, "pitch": 0.0, "phone": 0.0,
			"turn_timer": randf_range(0.5, IDLE_TURN_EVERY.y), "turn_side": 1.0 if randf() < 0.5 else -1.0,
			"turn_goal": 0.0, "turn_torso": 0.0, "turn_feet": 0.0, "turn_base": 0.0, "turn_seen": 0.0, "turn_t": -1.0e9}
	var idle: Dictionary = rig["idle"]
	var s := body_height / 1.8
	var t: float = idle["t"] + delta
	idle["t"] = t
	var base_y: float = idle["base_y"]
	_update_react(delta)  # Treffer-Reaktion nachführen (Ruck, Zusammensacken, Griff zur Wunde)
	# BETÄUBT: in die Hocke sacken, halten, am Ende wieder aufstehen (stun)
	if stunned():
		_stun = maxf(_stun - delta, 0.0)
		var goal := 1.0 if _stun > 0.0 else 0.0
		_stun_w = move_toward(_stun_w, goal, delta / (SQUAT_DOWN if goal > 0.0 else SQUAT_UP))
		var sw := smoothstep(0.0, 1.0, _stun_w)
		_pose_squat(sw, s, base_y)
		head.rotation.x = STUN_HEAD * sw
		head.rotation.y = lerp_angle(head.rotation.y, 0.0, _k(0.3, delta))
		if not stunned():
			_pose_squat(0.0, s, base_y)
			is_down = false
			nav_agent.avoidance_enabled = true
		return false
	# BÜCKEN. Übersteuert Atmen, Umschauen und den Gehrhythmus – wer sich bückt, tut nichts anderes.
	# Der rechte Arm wird über right_arm_pose gesteuert, nicht direkt: Genau diese beiden Werte liest
	# _animate_walk gleich hinter diesem Aufruf aus und setzt damit Schulter und Ellbogen.
	if place_down > 0.0:
		if stab_time > 0.0:
			_end_stab()   # kein Stoß überlebt die Hocke (er liefe sonst danach ins Leere)
		place_down = maxf(place_down - delta, 0.0)
		var elapsed := PLACE_TIME - place_down
		var w := 1.0
		if elapsed < SQUAT_DOWN:
			# Nie höher als gerade eben: Startet eine neue Hocke, während die alte noch läuft (Aufheben direkt
			# nach dem Ablegen), bleibt er unten, statt ein Bild lang in den Stand zu springen.
			w = maxf(smoothstep(0.0, SQUAT_DOWN, elapsed), _squat)
		elif place_down < SQUAT_UP:
			w = smoothstep(0.0, SQUAT_UP, place_down)
		# VORZEICHEN: Bei diesem Rig ist NEGATIV vorn bzw. unten – Gehen neigt den Oberkörper mit -0.07,
		# der Blick aufs Handy steht bei -0.5, und die Hände hoch sind +2.7 am Arm.
		_pose_squat(w, s, base_y)
		upper.rotation.z = lerpf(upper.rotation.z, 0.0, _k(0.3, delta))
		head.rotation.x = SQUAT_HEAD * w
		head.rotation.y = lerp_angle(head.rotation.y, 0.0, _k(0.3, delta))
		if place_down <= 0.0:
			_pose_squat(0.0, s, base_y)  # exakt zurück in den Stand, nichts bleibt versetzt
		return false
	if stab_time > 0.0:
		_animate_stab(delta, s, base_y, upper, head)
		return false
	var phone: Node3D = rig.get("phone")
	# Schleifen und Werfen zählen als beschäftigt: kein Handy, kein Umschauen, kein Drehen (siehe hauling)
	var heave := _heave_weights()
	var busy := moving or facing_override or hands_up or controlled or hauling or _haul_w > 0.0 or heave_time > 0.0
	if busy:
		idle["phone"] = 0.0
		var step := absf(sin(float(rig["phase"])))
		# ZIELEN IST KEINE STARRE. Oberkörper und Kopf gehen mit der Zielneigung mit (NEGATIV ist in diesem
		# Rig vorn bzw. unten, genau wie bei Schulter und Handy-Blick), und im Stand atmet die Figur weiter
		# und verlagert leicht das Gewicht. Vorher stand ein zielender Agent regungslos: Oberkörper 0, Kopf 0,
		# keine Atmung – nur die Hochachse drehte sich.
		var aim_lean: float = aim_pitch if facing_override else 0.0
		var breath := sin(t * 1.6)
		var ziel_y: float = base_y + (step * 0.022 * s if moving else breath * 0.005 * s)
		var ziel_x: float = -LEAN_PER_RATIO * clampf(maxf(_stride_v, STRIDE_MIN_SPEED) / LEAN_REF_SPEED, 0.0, LEAN_MAX_RATIO) if moving else breath * 0.010
		var ziel_z: float = sin(float(rig["phase"])) * 0.025 if moving else sin(t * 0.42) * 0.022
		if _limp_side != 0.0 and moving:
			ziel_x -= Config.INJURED_LIMP_FORWARD   # stark verletzt: vorgebeugt und zur Seite geneigt (NEGATIV ist vorn)
			ziel_z += Config.INJURED_LIMP_LEAN * _limp_side
		# Leiche schleifen: ins Seil lehnen, auch im Stand; Wurf: tiefer ausholen, dann beim Durchziehen aufrichten
		ziel_x += -HAUL_LEAN * _haul_w - HEAVE_DIP * heave.x + HEAVE_BACK * heave.y
		var react := _react_upper()
		var reacting := _reacting() or heave_time > 0.0   # der Wurf braucht das schnelle Nachziehen wie ein Treffer
		# Posten schwenken auch im Zielen (facing_override): Oberkörper und Kopf hier, die Beine holt sich der Halter über post_turn
		var post_twist := 0.0
		var post_lead := 0.0
		if post_sway and not moving:
			post_twist = _idle_turn(idle, t, delta)
			post_lead = float(idle["lead"])
		upper.position.y = lerpf(upper.position.y, ziel_y, _k(0.4, delta))
		upper.rotation.x = lerpf(upper.rotation.x, ziel_x + aim_lean * AIM_LEAN_UPPER + react.x, _k(0.6 if reacting else 0.1, delta))
		upper.rotation.y = lerpf(upper.rotation.y, react.y + post_twist, _k(0.6 if reacting else 0.2, delta))
		upper.rotation.z = lerpf(upper.rotation.z, ziel_z + react.z, _k(0.6 if reacting else 0.2, delta))
		head.rotation.y = lerp_angle(head.rotation.y, post_lead, minf(1.0, 6.0 * delta))
		head.rotation.x = lerpf(head.rotation.x, (0.05 if moving else 0.0) + aim_lean * AIM_LEAN_HEAD + _react_head()
			+ HAUL_HEAD * _haul_w, 0.5 if reacting else minf(1.0, 6.0 * delta))
	else:
		# Atmen und Gewicht verlagern
		var breath := sin(t * 1.6)
		var react := _react_upper()
		var reacting := _reacting()
		upper.position.y = lerpf(upper.position.y, base_y + breath * 0.006 * s, _k(0.2, delta))
		upper.rotation.x = lerpf(upper.rotation.x, breath * 0.012 + react.x, _k(0.6 if reacting else 0.2, delta))
		upper.rotation.y = lerpf(upper.rotation.y, react.y + _idle_turn(idle, t, delta), _k(0.6 if reacting else 0.2, delta))
		upper.rotation.z = lerpf(upper.rotation.z, sin(t * 0.42) * 0.035 + react.z, _k(0.6 if reacting else 0.1, delta))
		# Umschauen – oder aufs Handy schauen. Mit Blickpunkt (look_point): Kopf dorthin, kein Handy.
		idle["look_timer"] = float(idle["look_timer"]) - delta
		if look_point.is_finite():
			idle["phone"] = 0.0
			_look_toward(idle, upper)
		elif idle["look_timer"] <= 0.0:
			idle["look_timer"] = randf_range(1.8, 4.5)
			idle["yaw"] = randf_range(-0.9, 0.9) * (0.35 if randf() < 0.4 else 1.0)
			idle["pitch"] = randf_range(-0.12, 0.15)
			if phone != null and float(idle["phone"]) <= 0.0 and randf() < 0.3:
				idle["phone"] = randf_range(3.0, 6.0)
		idle["phone"] = maxf(0.0, float(idle["phone"]) - delta)
		var on_phone: bool = idle["phone"] > 0.0
		head.rotation.y = lerp_angle(head.rotation.y, 0.0 if on_phone else float(idle["yaw"]), minf(1.0, 2.5 * delta))
		head.rotation.x = lerpf(head.rotation.x, (-0.5 if on_phone else float(idle["pitch"])) + _react_head(),
			0.5 if reacting else minf(1.0, 2.5 * delta))
	var phone_active: bool = idle["phone"] > 0.0
	if phone != null:
		phone.visible = phone_active
	return phone_active


## Kopf zum Blickpunkt (siehe look_point): Gierwinkel gegen Körper UND Oberkörper (der Kopf hängt am Oberkörper, der im Stand
## schwenkt), gekappt auf ±LOOK_YAW_MAX; Neigung waagerecht auf gleicher Ebene, sonst leicht hinauf oder hinab. Schreibt nur die
## Idle-Werte – das weiche Nachziehen des Kopfs macht _animate_body wie beim Zufallsblick.
func _look_toward(idle: Dictionary, upper: Node3D) -> void:
	var to := look_point - global_position
	var flat := Vector2(to.x, to.z).length()
	if flat < 0.05:
		return
	var body_yaw := rotation.y + upper.rotation.y
	idle["yaw"] = clampf(wrapf(atan2(-to.x, -to.z) - body_yaw, -PI, PI), -LOOK_YAW_MAX, LOOK_YAW_MAX)
	var pitch := 0.0
	if absf(to.y) > LOOK_SAME_LEVEL:
		pitch = atan2(to.y - body_height * 0.9, flat)   # Augenhöhe gegen den Punkt (POSITIV ist hier hinauf)
	idle["pitch"] = clampf(pitch, -0.35, 0.3)
	idle["look_timer"] = maxf(float(idle["look_timer"]), 0.5)   # endet der Blickpunkt, schaut sie erst kurz weiter dorthin


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): NETZ-LESER (Host) UND PUPPEN-MODUS (Mitspieler)
# ==============================================================================
## Host-autoritativ (VERTRAG mp2 3.1): Der Host liest je Schnappschuss-Takt Tempo, Zustandsbits und Zielrichtung jeder Figur
## (net_flags/net_speed/net_aim, Lage und Gier liest der Replikator selbst). Beim Mitspieler ist jede Figur eine PUPPE
## (set_puppet): keine eigene Physik, keine Wegsuche, kein Ausweichen, keine KI – der Replikator setzt je Bild die geglättete
## Lage (puppet_pose) und lässt nur die Animation laufen (puppet_step), aus genau den Werten, mit denen der Host animiert.
## NUR im Mehrspieler gerufen: Kein Rumpf oben ist verändert, im Einzelspieler läuft keine dieser Zeilen (keine Prüfung je
## Bild, keine Zufallszahl). Zustände wechseln nur an FLANKEN der Bits (_puppet_flags) – sonst überschriebe jeder
## Schnappschuss, was lokal daran hängt (Etagenschnitt, Waffenmodell, Hocke im Ablauf).
## Bitwerte: REPLIKATION reicht die Zahl nur durch (undurchsichtig), ihre Bedeutung steht allein hier.
const NET_F_DEAD := 1           # tot – beim Mitspieler zusammengesackt liegend, ohne Ragdoll, ohne Blut, OHNE Signal died
const NET_F_DOWN := 2           # liegt/betäubt, lebt (is_down ohne is_dead: die Betäubungs-Hocke, stun)
const NET_F_DRAWN := 4          # Waffe gezogen (Passant; der Agent bekommt sie über AGENT-STATE, siehe agent.puppet_agent_state)
const NET_F_AIM := 8            # zielt (facing_override): Blick und Anschlag aus aim_yaw/aim_pitch
const NET_F_HANDS_UP := 16
const NET_F_HIDDEN := 32        # im Wagen, versteckt (Meta life_away) oder aus dem Spiel genommen (displaced) – NIE der Etagenschnitt
const NET_F_SQUAT := 64         # Hocke (place_down)
const NET_F_HAUL := 128         # schleift eine Leiche (Pose; die Leiche selbst ist Stufe 3)
const NET_F_PSYCHO := 256       # nur Kennzeichen (Stufe 3)
const NET_F_PANIC := 512        # nur Kennzeichen (Flucht; Passant: auch panic_time)
const NET_F_STAB := 1024        # stößt zu (Molecular Dissolver)
## Betäubungs-Hocke einer Puppe: hält, bis das Bit fällt (dann _stun = 0, die Animation stellt sie wieder hin)
const PUPPET_STUN_HOLD := 1.0e6
## So lange (s) steht eine Puppe still, dann ist ihr Anzeige-Ziel (puppet_goal) weg – agent_paths zeichnet keinen Laufweg mehr
const PUPPET_GOAL_CLEAR := 1.5

var puppet := false             # Multiplayer Stufe 2: Figur ist Puppe der Host-Schnappschüsse (set_puppet)
var _puppet_flags := -1         # Multiplayer Stufe 2: zuletzt angewandte Bits; -1 = die erste Pose setzt alle Zustände
var _puppet_still := 0.0        # Multiplayer Stufe 2: Sekunden ohne Bewegung (Anzeige-Ziel löschen, PUPPET_GOAL_CLEAR)


## HOST: Zustandsbits dieser Figur für den Schnappschuss (siehe NET_F_*). Passant und Agent ergänzen Waffe und Panik.
func net_flags() -> int:
	var f := 0
	if is_dead:
		f |= NET_F_DEAD
	elif is_down:
		f |= NET_F_DOWN
	if facing_override:
		f |= NET_F_AIM
	if hands_up:
		f |= NET_F_HANDS_UP
	# "life_away" = pedestrian.LIFE_AWAY_META (city_life versteckt); displaced: Fahrstuhl, Displacertron, Besatzung im Wagen
	if in_vehicle != null or displaced or has_meta("life_away"):
		f |= NET_F_HIDDEN
	if place_down > 0.0:
		f |= NET_F_SQUAT
	if hauling:
		f |= NET_F_HAUL
	if psycho_time > 0.0:
		f |= NET_F_PSYCHO
	if run_dir != Vector3.ZERO:
		f |= NET_F_PANIC
	if stab_time > 0.0:
		f |= NET_F_STAB
	return f


## HOST: eigenes Lauftempo (m/s, ohne Zeitlupe) – genau der Wert, der beim Host die Schrittfolge treibt (_animate_walk).
## Liegende und Tote: 0.
func net_speed() -> float:
	if is_down or is_dead:
		return 0.0
	return _move_speed


## HOST: x = Gier zum face_point (Vorwärts = -Z, wie _on_velocity_computed), y = aim_pitch; (0, 0) ohne facing_override
func net_aim() -> Vector2:
	if not facing_override:
		return Vector2.ZERO
	var to := face_point - global_position
	var yaw := rotation.y
	if Vector2(to.x, to.z).length_squared() > 0.0001:
		yaw = atan2(-to.x, -to.z)
	return Vector2(yaw, aim_pitch)


## MITSPIELER: Figur zur Puppe machen (on) – eigene Physik aus (damit ruht auch _on_velocity_computed: ohne Ausweichen ruft der
## NavigationAgent nicht mehr zurück), laufende Abläufe beendet (Kiosktreppe, Ruhemodus, Parken, Kampfschritt, Flucht, Psycho,
## Rückstoß, Sog), Laufziel = eigene Lage. Ruhende Passanten werden wach OHNE neues Ziel (pedestrian.set_puppet). Der Schwenk
## im Stand (_idle_turn) ist aus: Die Richtung kommt vom Host, dessen Schwenk schon in der Gier steckt – lokal drehte ein
## zweiter dagegen. off: der Rückweg (Stufe 2 ruft ihn nicht).
func set_puppet(on: bool) -> void:
	puppet = on
	_puppet_flags = -1
	_puppet_still = 0.0
	if not on:
		idle_turn_scale = 1.0
		set_physics_process(true)
		if nav_agent != null and not is_down and not displaced and in_vehicle == null:
			nav_agent.avoidance_enabled = true
		return
	if _script_on:
		cancel_script_path()   # Kiosktreppe: zuerst – das Ende der Bahn parkt und schaltet das Ausweichen wieder ein
	set_physics_process(false)
	velocity = Vector3.ZERO
	_shove = Vector3.ZERO
	_drag = Vector3.ZERO
	_direct = Vector3.ZERO
	_detour_left = 0.0
	run_dir = Vector3.ZERO
	psycho_time = 0.0
	psycho_pace = 1.0
	resting = false
	_rest_on = false
	if parked:
		unpark()
	hop_goal = Vector3.INF
	_airborne = false
	idle_turn_scale = 0.0
	if nav_agent != null:
		nav_agent.velocity = Vector3.ZERO
		nav_agent.avoidance_enabled = false
		nav_agent.target_position = global_position
	process_mode = Node.PROCESS_MODE_INHERIT   # Kinder (weicher Stoff, Waffe) laufen weiter; bewegt wird nur von außen


## MITSPIELER: geglättete Lage aus dem Schnappschuss (Replikator, je Bild). pos/yaw wie beim Host, vel = Bewegung
## zwischen den Proben (m/s), speed = net_speed des Hosts, aim = net_aim. Zustände nur, wenn sich Bits geändert haben.
## Tote behalten ihre Liegedrehung (_lie_dead); nur die Lage folgt (eine Leiche, die der Host verschiebt).
func puppet_pose(pos: Vector3, yaw: float, vel: Vector3, speed: float, flags: int, aim: Vector2) -> void:
	if (is_dead or (flags & NET_F_DEAD) != 0) and _net_dead_pose(pos, yaw, flags):
		return   # Multiplayer Stufe 3 (2026-11-18): Sterben und Leiche (Ragdoll, Nachziehen) – siehe _net_dead_pose am Ende
	global_position = pos
	if not is_dead:
		rotation.y = yaw
	if flags != _puppet_flags:
		_puppet_apply_flags(flags)
	if is_dead:
		return
	_move_speed = speed
	velocity = Vector3(vel.x, 0.0, vel.z)   # nur zum Lesen (Geräusche, Auffälligkeit) – ohne Physik bewegt es nichts
	if (flags & NET_F_AIM) != 0:
		face_point = Vector3(pos.x - sin(aim.x) * 10.0, pos.y, pos.z - cos(aim.x) * 10.0)
		aim_pitch = aim.y
		_move_local = Vector3(vel.x, 0.0, vel.z).rotated(Vector3.UP, -rotation.y)   # Beine beim zielenden Laufen


## Bits anwenden, die sich gegen _puppet_flags geändert haben (erste Pose: alle). Nur Flanken – siehe oben.
func _puppet_apply_flags(flags: int) -> void:
	var changed := flags ^ _puppet_flags
	_puppet_flags = flags
	if (changed & NET_F_HIDDEN) != 0:
		visible = (flags & NET_F_HIDDEN) == 0
	if (changed & NET_F_DEAD) != 0 and (flags & NET_F_DEAD) != 0:
		_puppet_die()
	if is_dead:
		return   # tot bleibt tot (kein Aufstehen aus einem fehlenden Bit)
	if (changed & NET_F_DOWN) != 0:
		if (flags & NET_F_DOWN) != 0:
			if not is_down:
				_end_stab()
				place_down = 0.0
				_stun_w = maxf(_stun_w, _squat)
				_stun = PUPPET_STUN_HOLD
				is_down = true
		elif is_down:
			_stun = 0.0   # die Betäubungs-Hocke klingt aus, am Ende setzt _animate_body is_down zurück
			if not stunned():
				is_down = false
				settle_pose()
	if (changed & NET_F_AIM) != 0:
		facing_override = (flags & NET_F_AIM) != 0
		if not facing_override:
			aim_pitch = 0.0
	if (changed & NET_F_HANDS_UP) != 0:
		hands_up = (flags & NET_F_HANDS_UP) != 0
	if (changed & NET_F_HAUL) != 0:
		hauling = (flags & NET_F_HAUL) != 0
	if (changed & NET_F_SQUAT) != 0:
		if (flags & NET_F_SQUAT) != 0:
			if not is_down:
				place_down = PLACE_TIME   # der ganze Ablauf wie beim Host: hinunter, halten, aufstehen (_animate_body)
		elif place_down > 0.0:
			place_down = minf(place_down, SQUAT_UP * _squat)   # beim Host früher aufgestanden: jetzt hoch (wie die Flucht)
	if (changed & NET_F_STAB) != 0 and (flags & NET_F_STAB) != 0:
		var dir := -global_transform.basis.z
		if facing_override:
			dir = face_point - global_position
		stab(dir)
	if (changed & NET_F_DRAWN) != 0:
		_puppet_drawn((flags & NET_F_DRAWN) != 0)


## Waffe gezogen/weggesteckt (Bit NET_F_DRAWN). Walker: nichts; der Passant überschreibt, der Agent nimmt AGENT-STATE.
func _puppet_drawn(_drawn: bool) -> void:
	pass


## Tod einer Puppe: zusammengesackt und liegend wie knock_down ohne Ragdoll (_crumple_pose + _lie_dead), Kollision aus.
## KEIN Signal (died, hurt): Wer am Tod hängt (Nachschub, Missionsziele, Zähler), lebt beim Host.
func _puppet_die() -> void:
	if is_dead:
		return
	is_dead = true
	is_down = true
	psycho_time = 0.0
	_stun = 0.0
	_stun_w = 0.0
	hands_up = false
	hauling = false
	_haul_w = 0.0
	facing_override = false
	_move_speed = 0.0
	velocity = Vector3.ZERO
	_end_stab()
	end_squat()
	FigureSkin.release(self)   # Leiche mit den starren Teilen (wie knock_down)
	if nav_agent != null:
		nav_agent.avoidance_enabled = false
	var shape := get_node_or_null("Collision")
	if shape != null:
		shape.set_deferred("disabled", true)
	_crumple_pose()
	_lie_dead(-global_transform.basis.z)   # nach vorn (35 % rückwärts, wie _lie_dead würfelt)


## MITSPIELER: nur die Animation, je Bild nach puppet_pose. Takt wie am Ende von _on_velocity_computed (höchstens einmal je
## Bild, außerhalb des Bilds gröber über anim_stride_self). Tote: nichts. Betäubte: Hocke halten bzw. aufstehen.
func puppet_step(delta: float) -> void:
	if is_dead or rig.is_empty():
		return
	if nav_agent != null and nav_agent.avoidance_enabled:
		nav_agent.avoidance_enabled = false   # das Ende der Betäubungs-Hocke (_animate_body) schaltet es wieder ein
	if is_down:
		if stunned():
			_animate_stunned(delta)
		return
	var moving := _move_speed > 0.1
	if moving:
		_puppet_still = 0.0
	elif _puppet_still < PUPPET_GOAL_CLEAR:
		_puppet_still += delta
		if _puppet_still >= PUPPET_GOAL_CLEAR and nav_agent != null:
			nav_agent.target_position = global_position   # Anzeige-Ziel weg (agent_paths: kein Laufweg mehr)
	_anim_delta += delta * slow   # Multiplayer Stufe 3b (2026-11-18): Zeitblase – die Lage kommt schon verlangsamt vom Host, hier nur die Animation
	var frame := Engine.get_process_frames()
	var stride := maxi(animation_stride, anim_stride_self)
	if frame != _anim_frame and (stride <= 1 or stab_time > 0.0 or heave_time > 0.0 \
			or (frame + get_instance_id()) % stride == 0):
		_anim_frame = frame
		_animate_walk(moving, _anim_delta)
		_anim_delta = 0.0


## MITSPIELER: Laufziel NUR zum Anzeigen (agent_paths liest den Weg des NavigationAgent; main._click_feedback ruft es nach
## dem eigenen Klick). Bewegt nichts – die Bewegung kommt vom Host. Zielhöhe wie move_to (_goal_y).
func puppet_goal(point: Vector3) -> void:
	if nav_agent == null or is_dead:
		return
	nav_agent.target_position = Vector3(point.x, _goal_y(point), point.z)
	_puppet_still = 0.0


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18): TOD ÜBER DAS NETZ (Host-Abgriff) UND LEICHE DER PUPPE (Mitspieler)
# ==============================================================================
## VERTRAG mp3 1.2/3: Jeder Tod mit Bild läuft beim Host durch knock_down (tot-Zweig). Dort meldet EINE Zeile das Trefferbild an den
## Ereignisbus (set_net_death_tap – nur mit Mitspieler gesetzt; im Einzelspieler bleibt es eine null-Prüfung je Tod, keine Zufallszahl).
## Die Zeile steht NACH dem Flug-/Sturz-Block (velocity, plunge gehören ins Bild) und VOR Erstarren, Treppe und Ragdoll.
## Der Mitspieler spielt mit demselben Trefferbild dieselbe Darstellung auf seiner Puppe (puppet_die: gore.ragdoll bzw. _crumple_pose
## + _lie_dead) – ohne Signal died, ohne Schadenslogik. Danach gehört die Leiche gore, solange ihre LOKALE Ragdoll simuliert (Meta
## "ragdoll") oder gore sie fallen lässt (Meta fall_victim); die eingebackene Leiche zieht nur noch ihre LAGE zum Host nach
## (≤ NET_CORPSE_SPEED, Sprung ab NET_CORPSE_JUMP, keine Drehung) – verbindlich ist die Lage (Leichen ziehen/finden), nicht die Pose.
## Trefferbild-Schlüssel wie _take_last_hit: strength, point, kind, dir, optional velocity, plunge; der Abgriff ergänzt kind
## "dissolve" (freeze_on_death, Molecular Dissolver: erstarrt stehen) und stairs (Tod auf der Kiosktreppe: liegen, nie Ragdoll).
const NET_CORPSE_META := "net_corpse"   # Puppe starb über puppet_die (DEATH): Leiche zieht nur die Lage nach
const NET_CORPSE_SPEED := 4.0           # m/s: so schnell rutscht die Leiche zur Host-Lage
const NET_CORPSE_JUMP := 3.0            # m: weiter weg = Sprung
const NET_LATE_RAGDOLL_MS := 500        # schon über das DEAD-Bit zusammengesackt: so lange danach macht DEATH noch eine Ragdoll
const NET_HURT_GAP_MS := 700            # Schmerzlaut einer Puppe höchstens so oft (wie HURT_COOLDOWN_MS bei Passant und Agent)
const NET_FALL_META := "fall_victim"    # Spiegel von gore.FALL_META: gore lässt die Leiche gerade fallen (Sturz, Tween)

static var _net_death_ref: WeakRef = null   # Host: Ereignisbus (event_host) – nur im Mehrspieler, WeakRef statt Knoten
var _net_dead_ms := 0         # Mitspieler: Todeszeit der Puppe (DEAD-Bit-Flanke oder puppet_die)
var _net_hurt_ms := 0         # Mitspieler: letzter Schmerzlaut aus puppet_hit


## HOST (BUS, ReplicationHost.setup über (Script).call): Tod-Abgriff setzen – node hat death(victim, hit: Dictionary); null = aus.
static func set_net_death_tap(node: Object) -> void:
	_net_death_ref = weakref(node) if node != null else null


## HOST: der Abgriff aus knock_down. Eine KOPIE geht an den Bus – gore.ragdoll schreibt danach noch hinein (full_gib). Ist der Bus
## weg (Sitzung zu Ende, ohne Abmelden), räumt sich der Abgriff selbst ab.
func _net_death(hit: Dictionary, on_stairs: bool) -> void:
	var bus: Variant = _net_death_ref.get_ref() if _net_death_ref != null else null
	if bus == null or not is_instance_valid(bus):
		_net_death_ref = null
		return
	var h := hit.duplicate()
	if freeze_on_death:
		h["kind"] = "dissolve"
	if on_stairs:
		h["stairs"] = true
	bus.call("death", self, h)


## MITSPIELER (KAMPF: combat.net_show_death): Tod einer Puppe mit dem Trefferbild des Hosts – wie knock_down (tot-Zweig), aber ohne
## Signal died und ohne Logik: Zustände wie _puppet_die, Schmerzlaut (hurt, nicht beim Zerfallen), dann gore.ragdoll mit dem gemeldeten
## Stoß (Explosion: Wurf, Kugel: Drall am Trefferpunkt, Gibs nach Stärke); lehnt gore ab (Budget, Entfernung, versteckt, F10 aus),
## sackt sie zusammen (_crumple_pose + _lie_dead). Hocke, Sturz (plunge/velocity → gore.fall_to_death), Kiosktreppe (liegen, Merker
## stair_corpse) und Zerfallen (erstarrt stehen, den Staub zeigt FX DISSOLVE) wie beim Host. Schon über das DEAD-Bit zusammengesackt
## (DEATH kam später): innerhalb NET_LATE_RAGDOLL_MS doch noch Ragdoll aus der Liege-Pose, sonst nichts. Zufall nur lokal.
func puppet_die(hit: Dictionary) -> void:
	var kind := str(hit.get("kind", "bullet"))
	var freeze := kind == "dissolve"
	var stairs := bool(hit.get("stairs", false))
	var push := Vector3.ZERO
	var dir: Variant = hit.get("dir")
	if dir is Vector3:
		push = dir
	if is_dead:
		if has_meta(NET_CORPSE_META) or has_meta("ragdoll") or Time.get_ticks_msec() - _net_dead_ms > NET_LATE_RAGDOLL_MS:
			return
		set_meta(NET_CORPSE_META, true)
		if freeze or stairs or has_meta("stair_corpse") or gore == null:
			return
		if gore.ragdoll(self, hit):
			hurt.emit()
		return
	set_meta(NET_CORPSE_META, true)
	_net_dead_ms = Time.get_ticks_msec()
	var squat_w := _squat
	is_dead = true
	is_down = true
	psycho_time = 0.0
	_stun = 0.0
	_stun_w = 0.0
	hands_up = false
	hauling = false
	_haul_w = 0.0
	facing_override = false
	_move_speed = 0.0
	velocity = Vector3.ZERO
	_end_stab()
	FigureSkin.release(self)   # Ragdoll, Gibs, Verkohlen und Leiche arbeiten mit den starren Teilen (wie knock_down)
	if nav_agent != null:
		nav_agent.velocity = Vector3.ZERO
		nav_agent.avoidance_enabled = false
	var shape := get_node_or_null("Collision")
	if shape != null:
		shape.set_deferred("disabled", true)
	if freeze:
		return   # erstarrt stehen bleiben (knock_down: freeze_on_death)
	hurt.emit()
	if stairs:
		end_squat()
		_crumple_pose()
		_lie_dead(push)
		set_meta("stair_corpse", true)   # wie _lie_on_script_path: auch eine spätere Explosion macht keine Ragdoll daraus
		return
	if gore != null:
		if squat_w > 0.0 and rig.has("idle"):
			place_down = 0.0   # AUS DER HOCKE in die Ragdoll (wie knock_down)
			_pose_squat(squat_w, body_height / 1.8, float(rig["idle"]["base_y"]))
		if gore.ragdoll(self, hit):
			_squat = 0.0
			if bool(hit.get("plunge", false)):
				gore.fall_to_death(self)
			return
	end_squat()
	_crumple_pose()
	_lie_dead(push)
	if hit.has("velocity") and gore != null:
		gore.fall_to_death(self)   # im Flug gestorben, ohne Ragdoll: liegend hinunter (gore._tween_fall), wie beim Host


## MITSPIELER (KAMPF: combat.net_show_hit): Treffer-Bild einer Puppe – Ruck, Zusammensacken, Griff zur Wunde (stagger) OHNE
## Lageänderung (der Rückstoß-Schub bleibt, wie er war: die Lage kommt vom Host), dazu der Schmerzlaut gedrosselt wie beim Host
## (Agent ab 1, Passant ab 3 Schaden, höchstens alle NET_HURT_GAP_MS). Tote: nichts.
func puppet_hit(dir: Vector3, damage: float) -> void:
	if is_dead:
		return
	var keep := _shove
	stagger(dir, damage)
	_shove = keep
	var now := Time.get_ticks_msec()
	var least := 1.0 if has_method("set_disguised") else 3.0
	if damage >= least and now - _net_hurt_ms > NET_HURT_GAP_MS:
		_net_hurt_ms = now
		hurt.emit()


## MITSPIELER: puppet_pose für Sterbende und Tote (Weiche oben in puppet_pose: nur wenn tot oder das DEAD-Bit gesetzt). true = erledigt.
## DEAD-Bit-Flanke ohne DEATH davor: wie bisher (Lage, Gier, Bits → _puppet_die), dazu die Todeszeit für puppet_die.
## Tot: Bits anwenden (wirksam bleibt nur HIDDEN); lokale Ragdoll oder gore-Sturz → Lage NICHT setzen (gore._sync backte eine Ragdoll
## bei einem Sprung > 1,5 m sofort ein); Leiche aus puppet_die → Lage nachziehen ohne Drehung; sonst wie bisher genau die Host-Lage.
func _net_dead_pose(pos: Vector3, yaw: float, flags: int) -> bool:
	if not is_dead:
		global_position = pos
		rotation.y = yaw
		if flags != _puppet_flags:
			_puppet_apply_flags(flags)
		if not is_dead:
			return false
		_net_dead_ms = Time.get_ticks_msec()
		return true
	if flags != _puppet_flags:
		_puppet_apply_flags(flags)
	if has_meta("ragdoll") or has_meta(NET_FALL_META):
		return true
	if not has_meta(NET_CORPSE_META):
		global_position = pos
		return true
	var gap := pos - global_position
	var dist := gap.length()
	if dist >= NET_CORPSE_JUMP:
		global_position = pos
	elif dist > 0.002:
		global_position += gap * minf(1.0, NET_CORPSE_SPEED * get_process_delta_time() / dist)
	return true


# ==============================================================================
#  VERSUS-NEBEL (Multiplayer Stufe 4, 2026-11-18)
# ==============================================================================

## Multiplayer Stufe 4 (2026-11-18), VERTRAG mp4 4.3: VERSUS-Nebel. on = dieser Agent ist für den lokalen Spieler gerade nicht zu
## sehen (match_versus): Meta net_fog (Minikarte, Zielanzeige und ReplicationClient lesen nur has_meta), alle sichtbaren direkten
## Node3D-Kinder aus – Körper-Wurzeln, Mantel, Ringe, Schilder, Klon-Kopie (Kollisionsform nicht). Gemerkt wird in der Meta selbst
## (kein neues Feld je Figur). Ein wiederholter Aufruf mit on blendet auch Kinder aus, die inzwischen (wieder) sichtbar wurden
## (match_versus wiederholt ihn im Nebel-Takt). off: die gemerkten wieder an – Körper-Wurzeln nur, wenn sie zum JETZIGEN Rig
## gehören (rig je Aufruf neu gelesen: agent.wear_clone tauscht ihn, ein im Nebel abgelegter Körper bleibt aus). Das visible des
## Agenten selbst bleibt unberührt (Logik liest is_visible_in_tree, z. B. combat). Im Einzelspieler ruft das niemand.
func set_fog_hidden(on: bool) -> void:
	var st: Dictionary = {}
	if has_meta(&"net_fog"):
		var held: Variant = get_meta(&"net_fog")
		if held is Dictionary:
			st = held
	if on:
		if st.is_empty():
			st = {"hid": [], "body": {}}
			set_meta(&"net_fog", st)
		var roots := _fog_roots()
		var hid: Array = st["hid"]
		var body: Dictionary = st["body"]
		for c in get_children():
			if not (c is Node3D) or c is CollisionShape3D:
				continue
			var n := c as Node3D
			if not n.visible:
				continue
			n.visible = false
			hid.append(n)
			if roots.has(n):
				body[n.get_instance_id()] = true
		return
	if not has_meta(&"net_fog"):
		return
	remove_meta(&"net_fog")
	if st.is_empty():
		return
	var now_roots := _fog_roots()
	var was_body: Dictionary = st["body"]
	for n in st["hid"]:
		if not is_instance_valid(n) or (n as Node).get_parent() != self:
			continue
		if was_body.has((n as Node).get_instance_id()) and not now_roots.has(n):
			continue   # Körper eines abgelegten Klons bzw. der eigene unter dem Klon: bleibt aus
		(n as Node3D).visible = true


## Körper-Wurzeln des JETZIGEN Rigs (wie agent.body_roots: Beine, Oberkörper, Mantel) – für set_fog_hidden
func _fog_roots() -> Array:
	var out: Array = []
	for key in ["legs", "coat"]:
		var list: Variant = rig.get(key)
		if list is Array:
			for n in list:
				if is_instance_valid(n) and n is Node3D:
					out.append(n)
	var upper: Variant = rig.get("upper")
	if is_instance_valid(upper) and upper is Node3D:
		out.append(upper)
	return out
