extends Node3D
## police_drones.gd – Fliegende Polizeidrohnen über den Straßen der Stadt.
##   FLUG:     Sie folgen dem Straßenraster von Kreuzung zu Kreuzung (Spurachsen wie flying_traffic.gd), etwa
##             zwei Stockwerke hoch (Config.POLICE_DRONE_ALTITUDE = 6,2 m). Weil sie nur über Fahrbahnen fliegen,
##             sind sie NIE über einem Blockinneren – damit auch nie in einem Gebäude. Gesperrt sind zusätzlich:
##             die Mittelkreuzungen der 2x2-Superblöcke (Arena, Park, Kraftwerk, Tempel – dort gibt es keine
##             Straße) und die ganze Nord-Süd-Achse x = BLOCK_SPACING/2, weil dort der Skywalk hängt und an
##             JEDER Kreuzung ein Pfeiler steht. Folge: eine West- und eine Ostzone, eine Drohne wechselt die
##             Seite nie. Das ist gewollt – es ist die einzige Regel, die garantiert keinen Pfeiler trifft.
##             Zur Sicherheit wird das Raster beim ersten Frame EINMAL mit Raycasts abgetastet (_probe_grid):
##             Wo in Flughöhe etwas auf LAYER_BUILDINGS steht (Wahrzeichen-Teile, Überbauten), fällt die
##             Kreuzung bzw. der Straßenabschnitt aus dem Netz.
##   SCANNEN:  Wie die Polizei am Boden mit dem ScanLaser (scripts/effects/scan_laser.gd), nur von oben herab.
##             Ein Agent mit gezogener Waffe oder auf der Fahndungsliste wird der Zentrale gemeldet (notoriety),
##             Passanten sind Atmosphäre. Wer in einem Gebäude steht, wird nicht gesehen (_sees).
##             MIT BESATZUNG (Paket S, Nutzer 2026-10-21: „die flug autos mit den polizisten drin, scannt nicht mehr. sondern
##             der polizist darin nach ermessen“): Sitzt jemand drin (d.officers: PoliceCrews da und crew_inside > 0), gibt es
##             keinen Scannerkopf, keinen Suchkegel/Scheinwerfer und keinen Fahrzeug-Scan mehr. Ein Beamter am Fenster scannt
##             selbst (_officer_scans -> crew_scans.gd): nur wen er in SEINEM Sichtkegel hat (vision.gd, Höhenregel), Auffällige
##             bevorzugt, sonst Stichproben (eigener Würfel); Scheibe runter, Handscanner aus dem Fenster (CarOccupants.scan_arm),
##             Strahl aus der Linse; Banner „POLICE SCAN: …“ wie die Fußstreife. Schwebend (langsam, SCAN_SPEED) und gelandet.
##             Ohne Besatzung (SW2_CREWS=0 oder niemand drin) der alte Scanner unverändert.
##   GEFECHT:  Sie greift ein, statt zuzusehen. Gesucht wird auf Config.POLICE_DRONE_SIGHT (nicht mehr nur auf
##             Schussweite), und zwar nach drei Sorten Ziel: Agenten ab Fahndungsstufe POLICE_DRONE_STAGE,
##             jeder, der gerade GESCHOSSEN hat (npc_combat.has_fired), und – ihr eigentlicher Auftrag –
##             HECKENSCHÜTZEN an Fenstern und auf Dächern (lookouts.gd) auf POLICE_DRONE_SNIPER_SIGHT. Seit
##             2026-10-06 (Nutzer: „Polizei schießt nur auf Einheiten, die schießen“) auch die erst, wenn sie
##             feuern; Polizei und Miliz (Bund, Config.ALLIED_FACTIONS) sind nie ihr Ziel (_feind).
##             Ist das Ziel weiter weg als ihre Schussweite, fliegt sie hin; erst nah umkreist sie es.
##             Gegen Heckenschützen schießt sie mit POLICE_DRONE_DAMAGE_SNIPER obendrauf – hart.
##             Immer bekämpft wird außerdem, wer eine Drohne beschossen hat (Funkspruch an alle in 30 m).
##   HÖHE:     KEINE feste Flughöhe. Im Streifenflug hängt sie auf POLICE_DRONE_ALTITUDE, im Gefecht steigt
##             sie ihrem Ziel nach – vor das Fenster im 5. OG, über die Dachkante, bis POLICE_DRONE_ALTITUDE_MAX.
##             GELÄNDE (terrain.gd): Beide Grenzen zählen über der Fahrbahn unter der Drohne (_patrol_alt, ein
##             height_at je Drohne und Bild); altitude/flughoehe bleiben Weltkoordinaten. Flug-, Sicht- und
##             Freiraumstrahlen sehen dann auch den Boden (_solid_mask) – ohne Gelände alles wie früher.
##             Im Gefecht darf sie dafür auch den Straßenkorridor verlassen. Damit sie dabei nie in einer Wand
##             landet, wird JEDE Bewegung vorher mit einer Kugelabfrage geprüft (_platz_frei); schlägt die fehl,
##             bleibt sie stehen. Der Korridor bleibt die Regel für Streifenflug und Scannen – dort ist er
##             erprobt und kostet keinen Raycast.
##   ABSTURZ:  Drohnen sind abschießbar (Config.POLICE_DRONE_HEALTH), gehen aber nicht mehr leicht kaputt.
##             Ist eine hin, erlischt das Blaulicht, der Rotor verstummt und ein heulendes Sturzgeräusch
##             (Config.SFX_DRONE_FALL) fällt MIT ihr nach unten – es hängt am Knoten, nicht an einer festen
##             Stelle. Sie trudelt funkensprühend, schlägt auf, explodiert ein zweites Mal und BRENNT dort
##             weiter (DRONE_WRECK_FIRE). Aufgeschlagen wird auf dem, was unter ihr ist: Seit sie frei fliegt,
##             kann das auch ein Dach sein – ohne diese Prüfung fiele sie hindurch und explodierte im Haus.
##             Der Rumpf bleibt als Wrack liegen (destruction._on_car_wrecked, wie ein abgestürzter Flugwagen).
##             Das kostet den Schützen ordentlich Aufmerksamkeit und hetzt die Polizei auf ihn.
##   BAUFORM:  Der STREIFENWAGEN aus vehicle_builder.gd (TYPES "police"), derselbe Bauplan wie der Wagen
##             auf der Straße – nur fliegt er. Das ist der ganze Trick: Der Spieler kennt das Fahrzeug
##             schon vom Boden, und eine Polizei, die dasselbe Modell fährt und fliegt, erklärt sich ohne
##             ein Wort. Vorher war hier ein EIGENES Modell aus 26 Teilen (gepfeilter Abfangjäger), das
##             jede Formänderung doppelt mitmachen musste und mit der Polizei am Boden nichts zu tun hatte.
##             Der Wagen ist 4,6 x 2,0 x 1,4 m; sein Ursprung liegt an der UNTERKANTE, die Flugsteuerung
##             rechnet dagegen mit der Rumpfmitte – darum hängt er an einem Knoten, der ihn um CAR_LIFT
##             nach unten schiebt (siehe _build_model).
##   BLAULICHT: Der zweiteilige Leuchtbalken des Wagens auf dem Dach – links ROT, rechts BLAU, so wie ihn
##             der Bauplan setzt. Er läuft NUR im Einsatz – also bei State.SCAN und State.ENGAGE, geschaltet in
##             _apply_beam -> _beacon_step – und schlagen im Doppeltakt (BEACON_PERIOD 0,9 s): zwei blaue
##             Blitze, eine halbe Periode später zwei rote. Bewusst NICHT über light_animator.add_blink:
##             dessen BLINK_PERIOD von 2,0 s ist der ruhige Puls von Antennen und Dachkanten, viel zu träge
##             für eine Einsatzleuchte. Dazu EIN OmniLight3D, dessen Farbe mit dem Takt wechselt – erst das
##             wirft den Blitz auf Asphalt und Fassaden und macht aus leuchtenden Klötzchen ein Blaulicht.
##             WICHTIG: Der Rumpf leuchtet türkis, die Einsatzleuchten sind gesättigt blau bzw. rot. Wäre
##             beides gleich blau, verschwände das Blaulicht im Eigenleuchten der Maschine.
##             Der Wagen am BODEN (traffic.gd, _drive) blinkt mit 3 Hz stur blau-rot-blau-rot; die
##             Flugstreife blitzt bewusst anders – kurze Doppelschläge mit dunklen Pausen, wie eine
##             Flugzeugkennleuchte. Dasselbe Modell, zwei Takte: So sieht man am Blinken, ob die Streife
##             über einem hängt oder neben einem fährt.
##   FREIE KARTE (city.base = "freeform", Missionseditor): Dort gibt es kein 66-m-Raster – die Streife flöge seine
##             Kreuzungen ins Leere und quer durch die gezeichneten Häuser. Darum fliegt sie dort das Flugnetz aus
##             freeform_flight_net.gd: die Mittellinien der GEZEICHNETEN Straßen samt Kurven (RoadGeometry), rechts
##             der Flugrichtung um POLICE_DRONE_LANE_OFFSET versetzt, Abbiegen an Kreuzungen, Wendeschleife in der
##             Luft über dem Wendehammer, Anzahl nach Netzlänge (Config.POLICE_DRONE_PER_KM). Zum Tatort über das
##             Netz – oder DIREKT, wenn eine Kugel in Flughöhe frei durchkommt (_luft_frei). Alles, was nur die
##             freie Karte betrifft, hängt an _net bzw. d.route; beide bleiben in der Rasterstadt null, dort läuft
##             jede Zeile wie zuvor. Scannen, Gefecht, Absturz, Minikarte: unverändert, sie fragen nur d.node.
##   BESATZUNG UND LANDEN (Nutzer 2026-10-21: „drohnen so umbauen dass es eigentlich nur flug polizei autos sind mit 1 - 4
##             polizisten drin. das auto kann landen, polizisten können aussteigen und einsteigen“; Bauplan Paket P2):
##             Jede Streife hat eine Besatzung d.crew (1–4, eigener Zufall CREW_SALT – Spawn-Folge und Stadt bleiben gleich).
##             Die Körper verwaltet PoliceCrews (police_crews.gd, Paket P1) – hier wird sie nur angemeldet und dynamisch
##             gefragt (crew_inside/crew_out/crew_total, deploy, kill_inside …); fehlt der Knoten, gilt d.crew und alles
##             läuft wie vorher. Landen: request_landing (Zentrale) oder die Besatzung selbst im Gefecht -> Zustand LAND
##             (Platz suchen, hinfliegen, sinken), LANDED (Spursperre im Verkehr, Blaulicht, Kegel aus, Signal landed ->
##             Aussteigen), LIFT (senkrecht auf Streifenflughöhe, dann Streife). Platzsuche und Maße: police_landing.gd.
##             Wird ein Wagen abgeschossen, stirbt, wer drin sitzt (crews.kill_inside VOR der Explosion); wer draußen ist,
##             überlebt. Eine Streife ohne Besatzung fliegt ab und wird ersetzt (Nachschub der Zentrale).
##   SELBST ENTSCHEIDEN (Nutzer 2026-10-21: „sie können aber auch in den autos bleiben und von da schießen. das müssen sie
##             selbst entscheiden“): Im Gefecht fragt die Streife alle 2–4 s crews.decide(Wagen, Lage) – "stay": drinbleiben
##             und schießen, "dismount": landen und absetzen, "bail": landen bzw. am Boden alle raus. Gelandet schießt, wer drin
##             sitzt, aus dem Fenster. KEIN Rotor- oder Hubschraubergeräusch, auch nicht beim Landen (FLIGHT_SOUND).
##   FENSTERWAFFEN (Nutzer 2026-10-21: „sind 4 polizisten im flugauto, gucken auch 4 waffen aus jedem fenster. sie können nur
##             schießen wenn die sicht frei ist“, „standard waffen von polizei nur noch uzi“, „arme mit waffen aus dem auto
##             gestreckt“): Mit PoliceCrews schießt nicht mehr der Bauch-Laser (der Pod ist dann weg), sondern jeder Beamte drin mit
##             seiner Uzi aus SEINEM Fenster – vehicle_guns.gd (d.rack) führt Arm/Lauf, prüft die Sicht JE MÜNDUNG und sagt, wer
##             feuern darf (_shoot_window). Der Takt bleibt einer je Streife, der Schaden je Treffer ist so gesetzt, dass der Schaden
##             je Sekunde dem alten Pulslaser entspricht (_window_stats). Ziele sucht die Streife mit den Augen ihrer Insassen am
##             Fenster (vision.gd, Kegel je Kopf: _crew_sees); höher fliegend sieht sie weiter (_sight_factor).
##   KEIN FAHRER (Nutzer 2026-10-21: „auto brauchen keinen fahrer, also lenkung weg.“): Alle dürfen aussteigen. Steigen bei einer
##             Gefechtslandung alle aus, hebt die leere Streife nach EMPTY_LIFT_DELAY ab (_lift_empty), kreist über dem Einsatzort
##             und landet zum Abholen, sobald ihre Leute zurück wollen (police_crews.pickup_point, _pickup_step).
##   MASSE (scale_plan §2.4, Nutzer: „gleich überall skallieren“): Der Wagen ist Modell #08 × K (police_landing.K = 1,30) – Lage
##             am Knoten, Trefferzylinder, Flugkorridor, Scanner, Pod, Aufschlag wachsen mit (PoliceLanding.BODY_HALF …). Skywalk:
##             5,8 + Wippen 0,13 + halbe Höhe 0,64 + Kurvenlage 1,445 · sin 0,22 = 0,32 -> 6,88 m < 7,0 m.
## Licht: Je Streife EIN SpotLight3D im Scannerkopf (Suchscheinwerfer, shadow_enabled = false) plus der
## sichtbare Kegel, EIN OmniLight3D als Blaulicht (im Streifenflug unsichtbar, kostet dann nichts) und die
## drei Lichter, die der Wagen selbst mitbringt: Scheinwerfer, Rücklicht, Unterbodenleuchte. Das sind fünf
## statt zwei – vertretbar, weil bei einem Wach-Radius von 66 m auf 980.100 m² Stadt selten mehr als ein
## oder zwei Wagen gleichzeitig sichtbar sind; schlafende sind unsichtbar und kosten nichts.
## Wie alle Lichter an Figuren und Fahrzeugen sind sie vom light_culler ausgenommen; sie gehen mit der
## ruhenden Drohne aus (node.visible) und blenden mit ihr über Config.POLICE_DRONE_VIEW_RANGE aus.
## Die Leuchtteile blühen bei GLOW_THRESHOLD 1.6 von selbst, weiteres echtes Licht bringen Scanlaser und
## Mündungsblitze mit.

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const Levels = preload("res://scripts/world/levels.gd")   # Keller (28/29) sind keine Fensterplätze: is_upper
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const CombatScript = preload("res://scripts/combat/combat.gd")
const Districts = preload("res://scripts/data/districts.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Notoriety = preload("res://scripts/combat/notoriety.gd")
const Bystanders = preload("res://scripts/characters/bystanders.gd")
const Conspicuous = preload("res://scripts/characters/conspicuous.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const EngineFailure = preload("res://scripts/vehicles/engine_failure.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Freie Karte: Register der Freiform-Module (walker.gd bindet dieselbe Brücke). Das Flugnetz selbst kommt per load()
## (FreeformRuntime.script_of) – ein Fehler darin kann die Rasterstadt so nie mitreißen.
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
const FLIGHT_NET_PATH := "res://scripts/characters/freeform_flight_net.gd"
## Landeplatz, Sinkprofil, Besatzungs-Ersatzregel (eigenes Paket, statisch)
const PoliceLanding = preload("res://scripts/characters/police_landing.gd")
## Fensterwaffen je Insasse (Arm aus dem Fenster, Sicht je Mündung)
const VehicleGuns = preload("res://scripts/combat/vehicle_guns.gd")
## Beamte scannen aus dem Fenster statt des Fahrzeugs (Paket S)
const CrewScans = preload("res://scripts/characters/crew_scans.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps, Zusatzsichten (Wachzone, Ersatzorte), Netz-IDs der Streifen
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

const SEED_OFFSET := 7103         # eigener Zufall, damit sich die Stadt nicht verschiebt (7001 = searchlights)
const CAR_TYPE := "police"         # Bauplan in vehicle_builder.TYPES – derselbe wie beim Wagen auf der Straße
const FLIGHT_SOUND := false        # Schwebebrummen der Flugstreife – vom Nutzer abgewählt (2026-10-21, „Helicopter-Geräusch“)
## Der Wagen wird an der Unterkante gebaut (SW-Streifenwagen, gemessen y = -0,07 an den Schwebe-Pads bis
## +0,91 an der Oberkante des Leuchtbalkens; 4,60 x 2,22 m – mal K = 1,30 seit dem gleichmäßigen Maßstab), die Flugsteuerung
## rechnet dagegen mit der Mitte: Trefferzylinder, Zielpunkt der Maus, Blaulicht und Absturz hängen alle am Ursprung von d.node.
## 0,42 × K setzt die geometrische Mitte des Wagens genau dorthin – wer hier dreht, verschiebt den Zielpunkt.
const K_CAR: float = PoliceLanding.K
const CAR_LIFT: float = 0.42 * K_CAR
## Bordwaffe unter dem Bauch – nur noch OHNE PoliceCrews (SW2_CREWS=0). Mit Besatzung schießen die Beamten mit WINDOW_WEAPON.
const WEAPON := "pulse_laser"
const WINDOW_WEAPON := VehicleGuns.WEAPON   # Uzi (Nutzer: „standard waffen von polizei nur noch uzi“)
## Kein Lauf mit freier Sicht so lange (Ziel da, Läufe draußen): Lagebild "los" = false – die Besatzung neigt zum Aussteigen
const BLIND_TIME := 2.0
## LEER ABHEBEN UND ABHOLEN (kein Fahrer): alle ausgestiegen -> nach so vielen Sekunden hebt sie ab; zum Abholen gelandet, aber
## nach PICKUP_WAIT ist noch niemand drin -> wieder hoch, frühestens nach PICKUP_RETRY neu landen; so lange kreist sie (alert)
const EMPTY_LIFT_DELAY := 3.0
const PICKUP_WAIT := 30.0
const PICKUP_RETRY := 8.0
const PICKUP_ALERT := 60.0
const PICKUP_NEAR := 45.0          # so nah (waagerecht) muss sie den Wartenden sein, um zum Abholen zu landen
## Insassen-Füße ≈ Wagenmitte − so viel (Kopf 0,25 über der Mitte, Augen 1,6 über den Füßen) – für die Sichtweite mit der Höhe
const EYE_FEET := 1.35
## Breitseite: erst wechseln, wenn die andere Seite um so viel (rad) näher an der jetzigen Lage liegt
const BROADSIDE_HYST := 0.8
const SPREAD_BONUS := 1.4          # stabilisierte Plattform, deutlich genauer als ein Fußkämpfer (NPC_SPREAD 3.0)
const FIRE_INTERVAL := 0.33        # sichtbare Einzelimpulse, aber schneller als der Pulslaser eines Agenten (0.35)

## UNRUHE. Alle Werte sind gegenüber der früheren Drohne gesenkt, und das aus zwei Gründen:
## 1. Ein zwei Tonnen schwerer Streifenwagen zappelt nicht wie ein Quadrokopter – er liegt satt in der Luft.
## 2. Der Wagen ist 2,22 m breit und mit Leuchtbalken knapp 1,0 m hoch. Bei der alten Schräglage von
##    0,38 rad höbe sich die äußere Kante um 41 cm – zusammen mit Wippen und Flughöhe käme sie dem
##    Skywalk (7,0 m) zu nahe.
const BOB := 0.09                  # Wippen um die Flughöhe (Oberkante bleibt unter dem Skywalk bei 7,0 m)
const GUST_TIME := 0.9             # so lange wirkt eine Bö nach
const GUST_STRENGTH := 0.45        # Seitenversatz einer Bö in Metern
const WOBBLE_ROLL := 0.045         # Schlingern um die Längsachse (rad)
const WOBBLE_PITCH := 0.035        # Nicken (rad)
const WOBBLE_YAW := 0.03           # Gieren (rad)
const BANK_MAX := 0.22             # so schräg legt er sich in der Kurve (Drohne: 0,38)
const BEAM_LENGTH := 9.0           # Länge des sichtbaren Kegels (reicht bis gut unter die Flughöhe)
## Blaulicht: EIGENER Takt statt light_animator. Dessen BLINK_PERIOD (2,0 s, 0,15 s an) ist der ruhige Puls
## von Antennen und Dachkanten – eine Einsatzleuchte schlägt schnell und doppelt, daran erkennt man sie sofort.
const BEACON_PERIOD := 0.90        # ein voller Umlauf: blauer Doppelschlag, dann roter
const BEACON_FLASH := 0.085        # Dauer eines einzelnen Blitzes
const BEACON_GAP := 0.155          # Abstand der beiden Blitze eines Doppelschlags
const BEACON_BLUE_LIGHT := Color(0.16, 0.36, 1.0)   # Farbe des Lichts beim blauen Schlag
const BEACON_RED_LIGHT := Color(1.0, 0.16, 0.14)    # ... und beim roten
const TURN_RATE := 1.15            # rad/s: bei 6 m/s ein Kurvenradius von gut 5 m (weicher Bogen)
const ARRIVE := 5.5                # so nah am Wegpunkt wird die nächste Richtung gewählt: Der Bogen beginnt
								   ## also VOR der Kreuzung – sonst fliegt die Drohne einen Knick statt einer Kurve
const SCAN_SPEED := 2.2            # beim Scannen hängt die Drohne fast über dem Ziel
## Sicherheitsnetz: So weit darf die Streife von einer Spurachse abkommen, bevor sie einen neuen Wegpunkt
## bekommt. 3,0 statt der alten 4,0: Die Fassade steht 6,5 m von der Straßenmitte (Fahrbahn 6 m, Gehweg
## 3,5 m Setback). Das Netz greift nur AUSSERHALB des Gefechts, wo der Rumpf längs der Spur fliegt: Seitlich
## zählt die halbe Breite (skaliert 1,445 m) – 3,0 + 1,445 = 4,45 m lässt rund zwei Meter Luft. Quer (halbe
## Diagonale 3,32 m) dreht sie nur im Gefecht (Breitseite) bzw. in Kreuzungen; dort prüft _platz_frei mit
## POLICE_DRONE_BODY_RADIUS 3,35 (Fixer 2026-10-21; vorher 2,6 für den unskalierten Wagen). Nach unten begrenzen
## ihn LANE_OFFSET 1,55 und GUST_STRENGTH 0,45; _over_segment (Landeplätze) nimmt CORRIDOR + 0,5.
const CORRIDOR := 3.0
## Halbe Breite des abgetasteten Flugkorridors: Spurversatz + halbe Wagenbreite (Original 1,2 + 1,11 = 2,31; skaliert 1,55 + 1,445)
const PROBE_SIDE: float = Config.POLICE_DRONE_LANE_OFFSET + PoliceLanding.HALF_WIDTH
## und seine halbe Höhe: halbe Wagenhöhe (PoliceLanding.BODY_HALF, 0,64), beide BOB-Wellen (0,13) und die Kurvenlage
## (halbe Breite · sin 0,22 = 0,32) – Original 0,86, skaliert 1,08 (Strahlen bei 6,88 m bleiben unter dem Skywalk 7,0 m)
const PROBE_LIFT: float = PoliceLanding.BODY_HALF + 0.13 + PoliceLanding.HALF_WIDTH * 0.218

const THINK_INTERVAL := 0.25
const DRAW_TIME := 0.6             # Waffenpod schwenkt herum, bevor der erste Schuss fällt
const BURST_TIME := Vector2(0.9, 1.6)
const BURST_PAUSE := Vector2(0.5, 0.9)
const AIM_ERROR := 0.03            # Zielfehler je Meter (npc_combat 0.035)
const RIDER_AIM_LIFT := 0.3        # Sichtstrahl auf einen Insassen: so weit über presence_point (Wagendach)
const APPROACH_SLACK := 0.75       # ab diesem Anteil der Schussweite wird umkreist statt angeflogen
const CLIMB_TICK := 0.25           # so oft wird die Sollhöhe neu bestimmt (sie hängt am Ziel, nicht am Frame)
const PROVOKE_TIME := 45.0
const RADIO_RANGE := 30.0          # so weit reicht der Funkspruch „auf mich wird geschossen“
const HELP_RANGE := 20.0           # Polizisten in dieser Nähe gehen auf den Schützen des Abschusses los
const ALERT_TIME := 45.0           # so lange fliegt eine umgelenkte Drohne den Tatort an (police_response.gd)
## Freie Karte: Direktflug zum Tatort. So oft prüft eine umgelenkte Streife, ob die Luft bis dorthin frei ist (eine
## Kugelbahn je Prüfung), und erst ab dieser Entfernung lohnt es – näher ist das Netz ohnehin der kurze Weg.
const DIRECT_CHECK := 1.0
const DIRECT_MIN := 45.0
## Freie Karte: ab so viel Abstand zur eigenen Flugspur prüft auch der Streifenflug jeden Schritt mit der Kugel
## (_platz_frei). Normale Abbiegebögen bleiben darunter (90°-Ecke: 1,7 m, nachgerechnet), abgetastet ist ±1,1 m um die Spur.
const NET_OFF := 2.0

const SCAN_TICK := 0.5
const SCAN_BREAK := 16.0
const SCAN_COOLDOWN := 30.0        # so lange wird dieselbe Person nicht erneut gescannt
const LASER_FADE := 0.3

const REST_TICK := 0.3             # = Config.ACTIVITY_TICK
const GRAVITY := 16.0
const SHOVE_FRICTION := 5.0        # m/s²: Bremsung einer weggestoßenen Drohne (12 m/s ergeben rund 14 m Rutschweg)
## Trefferzylinder um die Wagenmitte. Der Wagen ist 4,6 m lang und 2,22 m breit; ein Zylinder kann nur
## EINEN Radius haben, darum liegt er zwischen halber Breite (1,11) und halber Länge (2,3). Von vorn
## trifft man damit etwas leichter als exakt, von der Seite etwas schwerer – bei einem Ziel in 6 m Höhe
## ist das die richtige Richtung: Wer auf ein fliegendes Auto zielt, soll es auch treffen.
## Höhe 1,03: Der Wagen misst mit Schwebe-Pads und Leuchtbalken 0,98 m, ein Rest Reserve oben und unten.
## Beides × K (Modell #08 × 1,30): 2,28 bzw. 1,34.
const HIT_RADIUS: float = 1.75 * K_CAR
const HIT_HEIGHT: float = 1.03 * K_CAR
const HIT_EFFECT_MS := 90          # Funken höchstens so oft je Drohne (Vorbild props.gd)
const REPORT_MS := 600             # Treffer-Meldung an die Fahndung höchstens so oft
const BANNER_MS := 8000            # HUD-Meldung „eröffnet das Feuer“ höchstens so oft je Agent

const EVENT_DRONE_HIT := 4.0       # eine Drohne beschossen
const EVENT_DRONE_DOWNED := 18.0   # eine Drohne abgeschossen (Auto 10, Polizist getötet 30)

## BESATZUNG: so viele Beamte sitzen in einer Streife (gewürfelt beim Bau). Eigener Zufall, NICHT _rng: Ein zusätzlicher Wurf
## dort verschöbe Lage und Kurs aller folgenden Streifen.
const CREW_RANGE := Vector2i(1, 4)
const CREW_SALT := "police_drones_crew"
const LAND_SALT := "police_drones_landing"
const CREW_KIND := "flyer"         # Art für PoliceCrews.register
const CREW_CHECK := 1.0            # so oft: anmelden, Besatzung leer?
## SW2_CREWS=0: PoliceCrews aus (gleiche Variable wie police_crews.gd) – dann wie vor dem Umbau, d.crew nur als Zahl
static var crews_enabled := OS.get_environment("SW2_CREWS") != "0"

const STEPS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## NETZTEILE (Messung 2026-10-21, „Lander kreist ~100 m vom Tatort“): Die Skywalk-Achse (_rules_ok) sperrt JEDE Kreuzung mit
## i == POLICE_DRONE_SKYWALK_LANE – das Raster zerfällt in eine West- und eine Osthälfte ohne Verbindung (auch in der vollen
## Stadt). request_landing nahm die nächste Streife nach Luftlinie; lag ihr Alarm auf der anderen Seite, pendelte sie auf ihrer
## Spur, bis der Auftrag nach JOB_TIMEOUT verfiel. Jetzt: _comp (Zusammenhang über _segment_ok, am Ende von _probe_grid),
## Alarmkreuzung nur im EIGENEN Teil und höchstens ALERT_REACH vom Ziel (_alert_for), Rangfolge nach Rasterweg (_field_to).
const ALERT_REACH := 70.0          # eine Kreuzung so weit vom Ziel ist noch „am Tatort“ (Blockraster 66 m, Achse daneben gesperrt)
const NO_CELL := Vector2i(-99999, -99999)

## 0–3 NICHT umnummerieren: minimap.gd (1/2 = Einsatz) und combat_mode.gd (DRONE_ENGAGE 2) fragen die Zahlen.
enum State { PATROL, SCAN, ENGAGE, CRASH, LAND, LANDED, LIFT }

## Gelandet (Spursperre steht) – danach steigen die Beamten aus (PoliceCrews.deploy).
signal landed(d)
## Kein Platz gefunden (MAX_FAILS Fehlversuche oder Auftrag zu alt) – die Streife bleibt in der Luft.
signal landing_failed(d)
## Wieder auf Streifenflughöhe nach einer Landung.
signal lifted(d)


## Eine fliegende Drohne. node ist die Wurzel, die Rumpfmitte liegt in deren Ursprung.
class Drone:
	var node: Node3D           # Wurzel; die WAGENMITTE liegt in ihrem Ursprung (siehe CAR_LIFT)
	var scanner: Node3D      # Pivot des Scannerkopfes (zeigt mit -Z nach unten)
	var lens: Node3D         # Linse: Quelle des Scanlasers
	var gun: Node3D          # Pivot des Waffenpods
	var muzzle: Node3D       # Mündung: Quelle der Pulslaser-Schüsse
	var blinkers: Array[Node3D] = []   # alle Einsatzleuchten zusammen (nur zum Ausschalten)
	var blue_lamps: Array[Node3D] = [] # blaue Hälfte des Leuchtbalkens (rechts, +X – so baut ihn der Wagen)
	var red_lamps: Array[Node3D] = []  # rote Hälfte des Leuchtbalkens (links, -X)
	var beacon: OmniLight3D   # EIN Licht für den Blitz auf die Straße, Farbe wechselt mit dem Takt
	var rotor: AudioStreamPlayer3D   # Rotorgeräusch, läuft in Schleife mit (stumm, wenn sie ruht)
	var spot: SpotLight3D     # Suchscheinwerfer im Scannerkopf (leuchtet Gescannte an)
	var cone: Node3D          # sichtbarer Lichtkegel dazu
	var beam := 0.0           # aktuelle Kegelstärke 0..1 (blendet beim Scannen auf)
	var gust := 0.0           # Sekunden bis zur nächsten Bö
	var gust_dir := Vector3.ZERO
	var gust_time := 0.0      # Restlaufzeit der laufenden Bö
	var orbit_dir := 1.0      # Richtung, in der sie gerade am Ziel vorbeizieht (+1/-1)
	var heading := Vector3.FORWARD
	var cell := Vector2i.ZERO   # Kreuzung, auf die sie zufliegt
	var step := Vector2i.ZERO   # Fahrtrichtung im Raster
	var waypoint := Vector3.ZERO
	var speed := 0.0
	var cruise := 6.0
	var phase := 0.0
	var roll := 0.0
	var yaw := 0.0            # geglättete Blickrichtung ohne Unruhe
	var pitch := 0.0         # geglättete Nicklage ohne Unruhe
	var state: int = State.PATROL
	var target = null        # gerade gescannte oder bekämpfte Figur (nur solange sie gesehen wird)
	var hunt = null          # Agent, den sie bekämpft (Erinnerung, auch ohne Sicht)
	var last_seen := Vector3.ZERO
	var laser: ScanLaser
	var scan_time := 0.0
	var scan_pause := 0.0
	var scan_tick := 0.0
	var think := 0.0
	var unseen := 0.0
	var draw := 0.0
	var burst := 0.0
	var pause := 0.0
	var cooldown := 0.0
	var alarm := 0.0
	var provoked := {}       # Angreifer -> verbleibende Sekunden
	var alert := Vector2i.ZERO   # Kreuzung eines Tatorts, zu dem sie beordert ist (police_response.gd)
	var alert_time := 0.0        # Restzeit dieses Auftrags; solange blinkt auch das Blaulicht
	var health := 45.0
	var altitude := Config.POLICE_DRONE_ALTITUDE   # SOLLhöhe; im Gefecht wandert sie zum Ziel
	var flughoehe := Config.POLICE_DRONE_ALTITUDE  # IST-Höhe, steigt und sinkt mit POLICE_DRONE_CLIMB
	var sniper := false      # das aktuelle Ziel ist ein Heckenschütze: härterer Schaden
	## SCHIESSEN MIT LADUNG (combat.choose_charge): Die Drohne entscheidet je Feuerstoß selbst, ob sie Impulse streut oder einen
	## Schuss auflädt. charge_goal > 0 = gerade ein Ladestoß; chargegun trägt Ladung und Leuchtkugel (combat.Gun, nur dafür).
	var charge_goal := 0.0
	var temper := randf()
	var chargegun = null
	var asleep := false
	var rest := 0.0
	var fall := 0.0
	var spark_time := 0.0
	var boden := 0.0         # Höhe, auf der sie aufschlägt (Straße oder Dach), beim Sturz laufend neu bestimmt
	var culprit = null       # Agent, dem der Abschuss zugerechnet wird
	var hit_ms := 0
	var report_ms := 0
	var route = null         # FREIE KARTE: Flugroute im Netz (freeform_flight_net.gd Route); im Raster immer null
	var pull_vel := Vector3.ZERO   # Sog eines Schwarzen Lochs (black_holes._pull_drones), je Physikschritt neu gesetzt
	var pull_time := 0.0
	var shove_vel := Vector3.ZERO  # Stoß der Repulsor Rifle (shove): waagerecht, bremst mit SHOVE_FRICTION ab
	var shove_time := 0.0          # Restzeit des Schubs; 0 = nicht weggestoßen
	# --- Besatzung und Landen (Paket P2) ---
	var crew := 0                  # Besatzung beim Bau (CREW_RANGE); danach zählt PoliceCrews – ohne den Knoten gilt diese Zahl
	var crew_reg := false          # bei PoliceCrews angemeldet
	var crew_check := 0.0
	var land_job: Dictionary = {}  # Landeauftrag unterwegs (request_landing): {"goal", "mode", "own", "target", "kind", "age"}
	var landing = null             # PoliceLanding.Landing, solange LAND/LANDED/LIFT
	var lane_block = null          # Griff von traffic.add_lane_block (gelandet bzw. tief im Sinkflug)
	var leaving := false           # ohne Besatzung: fliegt ab und verschwindet außer Sicht (Ersatz über _respawns)
	var decide_t := 0.0            # bis zur nächsten Entscheidung der Besatzung (DECIDE_TICK)
	var choice := "stay"           # letzte Entscheidung (Hysterese)
	var choice_time := -INF
	var lifted_at := -INF          # _time beim letzten Abheben (gleich danach nicht wieder landen)
	var gunner := 0                # Schütze reihum: 0 = Bordwaffe unter dem Bauch, 1.. = Seitentür
	var gunners := 1               # so viele schießen gerade (_gunners, je Feuerstoß neu)
	var underglow: OmniLight3D     # Unterbodenleuchte (gelandet kürzer, sonst violetter Lichthof)
	var crew_killed := false       # kill_inside schon gerufen (genau einmal je Absturz)
	var culprit_npc = null         # Passant, der sie abgeschossen hat (für kill_inside)
	# --- Fensterwaffen (vehicle_guns.gd) und leer Abheben ---
	var hull: Node3D = null        # der Wagen („Hull“) – Raum der Fensterhalterungen
	var rack: VehicleGuns.Rack = null   # Läufe je Insasse; null = noch nie bewaffnet bzw. ohne PoliceCrews (Bauch-Laser)
	var blind := 0.0               # so lange schon Ziel da, aber kein Lauf mit freier Sicht
	var pickup := false            # leer abgehoben, ihre Leute sind noch draußen: holt sie ab
	var pickup_t := 0.0            # _time, ab der wieder zum Abholen gelandet werden darf
	var broad_side := 0.0          # im Gefecht: Ziel rechts (+1) bzw. links (−1) – Breitseite für die Fensterwaffen (_broadside)
	# --- Beamte scannen (Paket S, crew_scans.gd) ---
	var officers := false          # Besatzung an Bord: kein Fahrzeug-Scanner (Kopf/Kegel/Scheinwerfer weg), Beamte scannen
	var oscan := false             # ein Beamter scannt gerade aus dem Fenster (_crew_scans.job_of(d))
	## Multiplayer Stufe 0 (2026-11-17): Netz-ID (net_ids.gd) – Startstreifen KIND_DRONE + Index der spawn-Schleife, sonst Spiel-ID
	var net_id := 0
	## Multiplayer Stufe 3b (2026-11-18): nur beim Mitspieler benutzt – letzte Pose (ms), Flags der Nutzlast, vom Host gemeldet
	var net_seen_ms := 0
	var net_flags := 0
	var net_spawned := false


var drones: Array[Drone] = []
var lookouts                         # lookouts.gd (wird nach dem Aufbau gesetzt): Heckenschützen-Posten
var faction_squads                   # faction_squads.gd (nachgereicht, darf fehlen): Nachschub-Sperre der Polizeizentrale
## traffic.gd (Integration reicht es nach; fehlt es, wird main.traffic gefragt): Spursperre, Wagen und Wracks am Landeplatz
var traffic = null
## PoliceCrews (police_crews.gd, Paket P1; nachgereicht oder als Knoten „PoliceCrews“ neben diesem gefunden) – darf fehlen
var crews = null
## Zähler für Tests und Konsole (Landungen, Fehlversuche, Gründe, Abstürze mit Besatzung)
var land_stats := {}

var _ctx: BuildContext
var _squad
var _crowd
var _combat
var _notoriety
var _interiors
var _camera_rig
var _sfx
var _npc_combat
var _banner
var _stats := {}
var _rng := RandomNumberGenerator.new()
var _scan_cooldown := {}      # Person -> verbleibende Sekunden
var _banner_ms := {}          # Agent -> Zeitpunkt der letzten HUD-Meldung
var _scans := 0               # laufende Drohnen-Scans in der ganzen Stadt
var _crew_scans: CrewScans = null   # Scans der Beamten am Fenster (Paket S; eigener Würfel)
var _time := 0.0
var _spawned := 0             # fortlaufende Nummer für die Knotennamen
var _respawns: Array[float] = []
var _by_node := {}            # Node3D -> Drone (Treffer-Zuordnung)
var _bad_junction := {}       # Vector2i -> true: dort steht in Flughöhe etwas
var _bad_segment := {}        # Vector3i(i, j, Achse) -> true: dieser Abschnitt ist versperrt
var _comp := {}               # Vector2i -> Nummer des Netzteils (nach _probe_grid; leer = noch nicht abgetastet: alter Weg)
var _fields := {}             # Vector2i Zielkreuzung -> {Vector2i: Schritte dorthin} (Breitensuche, je Ziel einmal)
var _half_ok := {}            # Vector3i Abschnitt -> bool: Gerade zur Skywalk-Achse zum Landen frei (_land_segment_ok)
var _probed := false
var _rotor_sound: AudioStream   # Rotorgeräusch, von allen Drohnen geteilt
var _fall_sound: AudioStream    # Sturzgeräusch, ebenfalls geteilt (erst beim ersten Abschuss geladen)
var _stats_hart := {}           # dieselbe Waffe, härter: gegen Heckenschützen
var _window_stats := {}         # Fensterwaffe (Uzi) der Beamten, Schaden je Sekunde wie der alte Pulslaser
var _window_stats_hart := {}    # ... gegen Heckenschützen
var _seat_buf: Array[int] = []  # Plätze, die gerade feuern dürfen (VehicleGuns.Rack.shooters)
var _body_shape: SphereShape3D  # Freiraumprüfung im Gefecht (eine Kugel, von allen Drohnen geteilt)
var _cars: VehicleBuilder       # baut den Streifenwagen; eigene Instanz mit EIGENEM Zufall (siehe setup)
## FREIE KARTE: Flugnetz über den gezeichneten Straßen (freeform_flight_net.gd) – null in der Rasterstadt
var _net = null
var _free_map := -1             # -1 = noch nicht gefragt, 0 = Rasterstadt, 1 = freie Karte
var _pending_spawn := 0         # freie Karte: so viele Streifen, sobald das Netz abgetastet ist
var _probe_wait := 0            # Bilder, die schon auf den Physikraum gewartet wurden
var _crew_rng := RandomNumberGenerator.new()   # Besatzung je Streife (CREW_SALT)
var _land_rng := RandomNumberGenerator.new()   # Takt der Entscheidungen, Durchsagen beim Landen (LAND_SALT)
var _land_box := BoxShape3D.new()              # Freiprüfung am Landeplatz (eine Form für alle)
var _threats: Array = []        # [Ort, bis _time]: Explosionen und Granaten der letzten Sekunden (Besatzung: alle raus?)
var _crews_seek := 0.0          # PoliceCrews erst wieder in so vielen Sekunden suchen
## Multiplayer Stufe 3b (2026-11-18): Host – net_bus = EventHost (ReplicationHost setzt es), jeder Haken EINE Zeile `if net_bus != null:`
## in einer Ereignis-Funktion. Mitspieler – net_puppet = true schon vor GO (Schaden sperrt combat), ab GO set_puppet_mode(true): das Modul
## ist DISABLED, das Bild kommt über puppet_pose/puppet_step (Abschnitt am Dateiende).
var net_bus = null
var net_puppet := false
var _net_mode := false          # Mitspieler ab GO: Puppen-Modus
var _net_fx: Node3D = null      # Mitspieler: Halter mit eigenem PROCESS_MODE_PAUSABLE für Drohnenknoten, Fx und Wracks


func _init() -> void:
	name = "PoliceDrones"


func setup(ctx: BuildContext, squad, crowd, combat, notoriety, interiors, camera_rig, sound_effects,
		npc_combat = null, banner = null) -> void:
	_ctx = ctx
	_squad = squad
	_crowd = crowd
	_combat = combat
	_notoriety = notoriety
	_interiors = interiors
	_camera_rig = camera_rig
	_sfx = sound_effects
	_npc_combat = npc_combat
	_banner = banner
	# Pulslaser als Bordwaffe. Zwei Sätze: der normale und der harte gegen Heckenschützen – ein einzelner
	# Satz ginge nicht, weil _combat._laser die Werte aus dem Wörterbuch liest und beide Sorten Ziel
	# gleichzeitig vorkommen können.
	_stats = WeaponStats.of(WEAPON).duplicate()
	_stats["damage"] = float(_stats["damage"]) * Config.POLICE_DRONE_DAMAGE
	_stats["spread"] = float(_stats.get("spread", 0.0)) + SPREAD_BONUS
	_stats["range"] = Config.POLICE_DRONE_RANGE
	_stats["interval"] = FIRE_INTERVAL
	_stats_hart = _stats.duplicate()
	_stats_hart["damage"] = float(_stats["damage"]) * Config.POLICE_DRONE_DAMAGE_SNIPER
	# FENSTERWAFFE der Besatzung (Uzi, Nutzer: „nur noch uzi“). Schaden je Sekunde wie der alte Pulslaser (Hauptsitzung §8.6):
	# Schaden je Kugel = Pulslaser-Schaden × Uzi-Takt / alter Takt (12,6 × 0,11 / 0,33 = 4,2), Streuung wie die stabilisierte
	# Bordwaffe, Reichweite POLICE_DRONE_RANGE. Der Takt bleibt EINER je Streife – die Mündung wandert reihum.
	_window_stats = WeaponStats.of(WINDOW_WEAPON).duplicate()
	var uzi_interval := float(_window_stats.get("interval", 0.11))
	_window_stats["damage"] = float(_stats["damage"]) * uzi_interval / FIRE_INTERVAL
	_window_stats["spread"] = float(_stats["spread"])
	_window_stats["range"] = Config.POLICE_DRONE_RANGE
	_window_stats["interval"] = uzi_interval
	_window_stats_hart = _window_stats.duplicate()
	_window_stats_hart["damage"] = float(_window_stats["damage"]) * Config.POLICE_DRONE_DAMAGE_SNIPER
	if crews_enabled:
		VehicleGuns.prewarm(ctx.materials)
	_body_shape = SphereShape3D.new()
	_body_shape.radius = Config.POLICE_DRONE_BODY_RADIUS
	# Eigener Fahrzeugbauer mit dem Zufall der Flugstreife (_rng), NICHT mit ctx.rng: Der Bauplan zieht je
	# Wagen eine Zufallszahl für die Lackfarbe, und 14 Ziehungen aus dem Stadtzufall würden alles
	# verschieben, was danach gebaut wird. Materialien und Licht-Animation teilt er sich mit der Stadt.
	_cars = VehicleBuilder.new(BuildContext.new(_rng, ctx.materials, ctx.lights))
	_crew_rng.seed = LifeSeed.mix([CREW_SALT, SEED_OFFSET])
	_land_rng.seed = LifeSeed.mix([LAND_SALT, SEED_OFFSET])
	# Beamte scannen aus dem Fenster (Paket S): eigener Würfel, Sicht wie die Streife selbst (Innenraum-Regel + Strahl)
	_crew_scans = CrewScans.new()
	_crew_scans.setup(self, "police_drones", _sees)
	# Bedrohung für die Besatzung (alle raus?): Explosionen und Granaten in der Nähe merken
	if _combat != null:
		if _combat.has_signal("explosion_caused"):
			_combat.connect("explosion_caused", _on_explosion)
		if _combat.has_signal("grenade_thrown"):
			_combat.connect("grenade_thrown", _on_grenade)


func _exit_tree() -> void:
	for d in drones:
		if d.laser != null and is_instance_valid(d.laser):
			d.laser.queue_free()
			d.laser = null
		d.rack = null
	if _crew_scans != null:
		_crew_scans.clear()
	VehicleGuns.release()


# ==============================================================================
#  START
# ==============================================================================

## count Drohnen an erlaubten Kreuzungen verteilen, abwechselnd West- und Ostzone, Mindestabstand 60 m.
## FREIE KARTE: stattdessen über dem Flugnetz der gezeichneten Straßen, count ist dann nur die Obergrenze – die Zahl
## richtet sich nach der Netzlänge (_spawn_net). Eingesetzt wird erst, wenn das Netz abgetastet ist (_probe_net).
func spawn(count: int) -> void:
	if _is_free_map():
		if _net == null:
			_build_net()
			_probed = false   # ein neues Netz muss erst abgetastet werden
		if _net == null:
			return            # keine befliegbare Straße: keine Streife (NIE das Raster über einer freien Karte)
		if _probed:
			_spawn_net(count)
		else:
			_pending_spawn = count
		return
	_rng.seed = LifeSeed.mix(["police_drones", SEED_OFFSET])   # Saat des Stadtlebens (life_seed.gd)
	_crew_rng.seed = LifeSeed.mix([CREW_SALT, SEED_OFFSET])
	var west: Array[Vector2i] = []
	var east: Array[Vector2i] = []
	for cell: Vector2i in _rule_cells():
		if cell.x < Config.POLICE_DRONE_SKYWALK_LANE:
			west.append(cell)
		else:
			east.append(cell)
	var used: Array[Vector3] = []
	# Die erste Drohne fliegt über dem Zentrum los: Die Agenten starten dort, und eine Stadtwache, der man nie
	# begegnet, gibt es genauso gut nicht. Die übrigen verteilen sich wie gehabt über die ganze Stadt.
	var center := _nearest_allowed(Vector2i(0, 0))
	_add_drone(center, NetIds.build_id(NetIds.KIND_DRONE, 0))   # Multiplayer Stufe 0 (2026-11-17): Aufbau-ID 0, die Schleife ab 1
	used.append(_junction(center.x, center.y))
	for i in count - 1:
		var pool: Array[Vector2i] = west if (i % 2 == 0 and not west.is_empty()) or east.is_empty() else east
		if pool.is_empty():
			break
		var cell: Vector2i = pool[_rng.randi() % pool.size()]
		for attempt in 40:  # Mindestabstand: die Drohnen sollen nicht im Rudel starten
			var pos := _junction(cell.x, cell.y)
			var far := true
			for other in used:
				if Vector2(pos.x - other.x, pos.z - other.z).length() < 60.0:
					far = false
					break
			if far:
				break
			cell = pool[_rng.randi() % pool.size()]
		used.append(_junction(cell.x, cell.y))
		_add_drone(cell, NetIds.build_id(NetIds.KIND_DRONE, i + 1))


## Tatort-Alarm (police_response.gd): Alle Drohnen im Umkreis reach fliegen ab der nächsten Kreuzung auf
## den Tatort zu, statt zufällig weiterzustreifen, und schalten dabei ihr Blaulicht ein. Ein laufendes
## Gefecht und ein Absturz gehen vor – wer schon schießt, lässt sich nicht umlenken. Gibt die Zahl der
## umgelenkten Drohnen zurück.
## Wer landet, gelandet ist, abhebt, einen Landeauftrag hat oder ohne Besatzung abfliegt, bleibt dabei (_divertable).
func divert_to(pos: Vector3, reach: float) -> int:
	if _net != null:
		return _divert_net(pos, reach)
	var goal := _nearest_allowed(_cell_at(pos))
	var count := 0
	for d in drones:
		if not is_instance_valid(d.node) or not _divertable(d):
			continue
		if Vector2(d.node.global_position.x - pos.x, d.node.global_position.z - pos.z).length() > reach:
			continue
		# Netzteile (ALERT_REACH): nur, wer im eigenen Teil eine Kreuzung am Tatort hat – sonst pendelte sie hinter der Achse
		if not _comp.is_empty():
			goal = _alert_for(d, pos)
			if goal == NO_CELL:
				continue
		d.alert = goal
		d.alert_time = ALERT_TIME
		count += 1
	return count


## Umkehrung von _lane_pos: die Rasterzelle, in der ein Weltpunkt liegt.
static func _cell_at(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / Config.BLOCK_SPACING - 0.5), roundi(pos.z / Config.BLOCK_SPACING - 0.5))


## Erlaubte Kreuzungen nach den festen Regeln (Stadtrand, Superblock, Skywalk-Achse).
func _rule_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var half := Config.half_blocks()
	for i in range(-half, half):
		for j in range(-half, half):
			if _rules_ok(i, j):
				cells.append(Vector2i(i, j))
	return cells


## net_id: Aufbau-ID der spawn-Schleife; 0 = Spiel-ID (Ersatz, Mission) – Multiplayer Stufe 0 (2026-11-17)
func _add_drone(cell: Vector2i, net_id := 0) -> Drone:
	var d := Drone.new()
	d.cell = cell
	d.phase = _rng.randf() * TAU
	d.cruise = _rng.randf_range(Config.POLICE_DRONE_SPEED.x, Config.POLICE_DRONE_SPEED.y)
	d.speed = d.cruise
	d.health = Config.POLICE_DRONE_HEALTH
	d.think = _rng.randf() * THINK_INTERVAL
	d.scan_tick = _rng.randf() * SCAN_TICK
	d.scan_pause = _rng.randf_range(0.0, 3.0)
	d.rest = _rng.randf() * REST_TICK
	_build_model(d)
	var step := Vector2i(1, 0)
	var options: Array[Vector2i] = []
	for candidate: Vector2i in STEPS:
		if _segment_ok(cell, candidate):
			options.append(candidate)
	if not options.is_empty():
		step = options[_rng.randi() % options.size()]
	_set_course(d, step)
	var start := _junction(cell.x, cell.y) + _right(d.heading) * Config.POLICE_DRONE_LANE_OFFSET
	# GELÄNDE: Streifenflughöhe über der Fahrbahn darunter – Soll- und Isthöhe gleich mit, sonst stiege sie los
	start.y = _patrol_alt(start.x, start.z)
	d.node.position = start
	d.altitude = start.y
	d.flughoehe = start.y
	d.node.rotation.y = atan2(-d.heading.x, -d.heading.z)
	d.crew = _roll_crew()
	drones.append(d)
	_by_node[d.node] = d
	NetIds.assign(d, net_id)   # Multiplayer Stufe 0 (2026-11-17): kein Zufallszug
	if net_bus != null and net_id == 0:   # Multiplayer Stufe 3b (2026-11-18): DRONE_SPAWN nur für Spiel-IDs
		net_bus.call("drone_spawn", d, d.node.global_position, d.node.rotation.y, d.crew, 0)
	return d


## Besatzung einer neuen Streife (eigener Zufall, siehe CREW_SALT)
func _roll_crew() -> int:
	return _crew_rng.randi_range(CREW_RANGE.x, CREW_RANGE.y)


# ==============================================================================
#  MODELL (alles aus MeshFactory + MaterialLibrary, gleiche Maße = ein Mesh = ein Draw Call)
# ==============================================================================

func _build_model(d: Drone) -> void:
	var mats = _ctx.materials
	var node := Node3D.new()
	_spawned += 1
	node.name = "PoliceCruiser_%d" % _spawned
	add_child(node)
	d.node = node

	# DER WAGEN. Kein eigenes Modell mehr, sondern derselbe Bauplan wie der Streifenwagen auf der Straße
	# (vehicle_builder.gd, TYPES "police"): flacher Keil mit spitzer Nase, getönte Cockpit-Kuppel,
	# Triebwerksflossen, Leuchtbalken. Jede Formänderung dort wirkt damit von selbst auch in der Luft.
	# Der Bauplan setzt den Ursprung an die UNTERKANTE des Wagens; die ganze Flugsteuerung rechnet dagegen
	# mit der Rumpfmitte. Darum hängt der Wagen an einem Unterknoten, der ihn um CAR_LIFT nach unten
	# schiebt – danach liegt die Mitte im Ursprung von node, und Trefferzylinder, Mauszielhilfe, Blaulicht
	# und Absturz stimmen ohne einen einzigen Zuschlag.
	var visual := _cars.build(CAR_TYPE)
	var car: Node3D = visual["node"]
	car.name = "Hull"
	car.position = Vector3(0.0, -CAR_LIFT, 0.0)
	car.scale = Vector3.ONE * Config.POLICE_DRONE_SCALE
	node.add_child(car)
	_prepare_parts(car)
	d.hull = car

	# BLAULICHT. Der Leuchtbalken des Wagens ist zweiteilig: links rot, rechts blau (so steht es im Bauplan,
	# und so blinkt der Wagen am Boden). Die Flugstreife schaltet dieselben zwei Lampen, nur in ihrem eigenen
	# Doppeltakt (_beacon_step). Im Streifenflug sind beide unsichtbar und kosten nichts.
	var lamps: Array = visual["lightbar"]
	if lamps.size() == 2:
		d.red_lamps = [lamps[0] as Node3D]
		d.blue_lamps = [lamps[1] as Node3D]
	d.blinkers = d.blue_lamps + d.red_lamps
	for lamp: Node3D in d.blinkers:
		lamp.visible = false        # Streifenflug: Einsatzleuchten aus

	# Das ECHTE Blaulicht: EIN Licht für beide Farben, es wechselt sie mit dem Takt. Erst dadurch wird aus
	# zwei leuchtenden Klötzchen ein Blaulicht, das auf Asphalt und Fassaden schlägt.
	# Der Bauplan setzt es AUFS DACH – dort überstrahlte es den eigenen Wagen zu einem weißblauen Fleck.
	# Unter dem Wagen hängend beleuchtet es das, was man sehen soll: die Straße darunter.
	# Meta "blink" hält den light_culler davon fern (wie bei allen Blinkern).
	d.beacon = visual["beacon"]
	if d.beacon != null:
		d.beacon.position = Vector3(0.0, -0.07 * K_CAR - 0.35, 0.1)   # im Wagen-Raum (Kind des Wagens): 0,35 m unter den Pads
		d.beacon.light_color = BEACON_BLUE_LIGHT
		d.beacon.light_energy = Config.POLICE_DRONE_BEACON_ENERGY
		d.beacon.omni_range = Config.POLICE_DRONE_BEACON_RANGE
		d.beacon.light_volumetric_fog_energy = 1.6
		d.beacon.shadow_enabled = false
		d.beacon.visible = false
		d.beacon.set_meta("blink", true)

	# Scheinwerfer: Der Bauplan richtet ihn 14° nach unten aus, das passt für die Straße. Aus 6 m Höhe
	# muss er steiler stehen, sonst leuchtet er über die Kreuzung hinweg an die Fassade gegenüber.
	var headlight: SpotLight3D = visual["headlight"]
	if headlight != null:
		headlight.rotation.x = deg_to_rad(-26.0)
		headlight.shadow_enabled = false
		# Nebelenergie herunter: Der Bauplan stellt sie auf 4,0, weil der Kegel am Boden durch Bodennebel
		# streicht. Aus 6 m Höhe hängt derselbe Wert als 32° breiter Nebelkeil VOR dem Wagen und ist heller
		# als der 12°-Suchkegel darunter – der Scanstrahl ginge darin unter.
		headlight.light_volumetric_fog_energy = 1.5

	# Unterbodenleuchte: Der Bauplan gibt ihr Reichweite 3,2 – am Boden reicht das bis auf den Asphalt,
	# aus 6 m Höhe endet sie 2,8 m über der Straße und färbt nur den eigenen weißen Wagenbauch violett.
	# Mit 8 m liegt unter der Streife ein violetter Lichthof auf dem Asphalt – das ist der Höhenanker,
	# den die alte Drohne als leuchtende Scheibe am Rumpf hatte.
	var underglow: OmniLight3D = car.get_node_or_null("Underglow")
	if underglow != null:
		underglow.omni_range = 8.0
		underglow.light_energy = 2.2
	d.underglow = underglow   # gelandet: Reichweite wie am Boden (_set_landed_look)

	# Schwebefelder und Unterbodenleuchte laufen bei der Flugstreife IMMER (visual["hover"] schaltet der
	# Bodenverkehr nur bei geparkten Wagen ab) – hier ist nichts zu tun, sie sind schon an.

	# Fahrgeräusch: dasselbe Schwebebrummen wie beim Wagen am Boden, nur tiefer gestimmt. Ein Rotorpfeifen
	# wäre die falsche Fibel – man soll hören, dass da ein AUTO über einem hängt.
	# Jeder Wagen läuft mit leicht anderer Tonhöhe und an anderer Stelle der Schleife los, sonst schwingen
	# vierzehn Streifen im Takt.
	# KEIN Fluggeräusch mehr (Nutzer 2026-10-21: „entferne das Helicopter-Geräusch, das höre ich ständig auf der Map, ganz
	# entfernen“). FLIGHT_SOUND schaltet es an EINER Stelle wieder ein; die zwei Würfe (Tonhöhe, Startstelle) bleiben, damit
	# die Würfelfolge der Streifen gleich bleibt. d.rotor bleibt null – alle Leser prüfen darauf.
	var rotor := AudioStreamPlayer3D.new()
	rotor.name = "Rotor"
	var stream: AudioStream = _rotor_stream() if FLIGHT_SOUND else null
	if not FLIGHT_SOUND:
		_rng.randf()
		_rng.randf()
		rotor.free()   # nie eingehängt – sofort weg (kein Rendern, kein Stadtbau-Knoten)
	elif stream != null:
		rotor.stream = AudioLoader.looped(stream)
		rotor.volume_db = Config.SFX_DRONE_FLIGHT_DB
		rotor.max_distance = Config.SFX_DRONE_FLIGHT_RANGE
		# Bezugsabstand 12 m und lineare Dämpfung: Der Wagen fliegt 6 m hoch und meist 15–30 m entfernt;
		# mit quadratischer Dämpfung wäre er dort rechnerisch 20 dB leiser und damit unhörbar.
		rotor.unit_size = 12.0
		rotor.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		rotor.pitch_scale = _rng.randf_range(0.76, 0.90)
		rotor.panning_strength = 0.6
		node.add_child(rotor)
		rotor.play(_rng.randf() * maxf(1.0, stream.get_length()))
		d.rotor = rotor
	else:
		push_warning("Fluggeräusch der Streifen nicht gefunden: %s" % Config.SFX_CAR_HOVER_PATH)

	# Scannerkopf: Pivot zeigt mit -Z nach unten, die Linse ist die Laserquelle. Er sitzt UNTER DER NASE,
	# damit der Strahl vor dem Wagen herläuft und nicht durch den eigenen Rumpf schneidet.
	d.scanner = Node3D.new()
	d.scanner.name = "Scanner"
	d.scanner.position = Vector3(0.0, -CAR_LIFT - 0.10, -1.55 * K_CAR)
	d.scanner.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	node.add_child(d.scanner)
	var housing := _part(d.scanner, MeshFactory.cylinder(0.12, 0.10), mats.metal, Vector3.ZERO)
	housing.rotation_degrees.x = 90.0
	d.lens = _part(d.scanner, MeshFactory.cylinder(0.10, 0.04),
		mats.emissive(Color(0.30, 0.75, 1.00), 3.0), Vector3(0.0, 0.0, -0.07))
	d.lens.rotation_degrees.x = 90.0

	# Suchscheinwerfer im Scannerkopf: Er zeigt immer dorthin, wohin der Scanner schaut – im Streifenflug auf
	# den Boden unter dem Wagen, beim Scannen auf die Person. Dazu ein sichtbarer Kegel (wie bei den
	# Suchscheinwerfern der Stadt), damit man den Strahl auch im Nebel sieht und nicht nur den Lichtfleck.
	d.spot = SpotLight3D.new()
	d.spot.light_color = Color(0.40, 0.72, 1.0)   # satt blau: weißes Licht rastet in der Palette auf Weiß
	d.spot.light_energy = Config.POLICE_DRONE_BEAM_ENERGY
	d.spot.light_volumetric_fog_energy = 2.2
	d.spot.spot_range = 14.0
	d.spot.spot_angle = Config.POLICE_DRONE_BEAM_ANGLE
	d.spot.spot_attenuation = 0.6
	d.spot.shadow_enabled = false
	# Nicht durch die Erde: Der Kegel einer Drohne über einem gezeigten Keller ließe sonst Kellerboden und Figuren unten
	# aufleuchten (Untergrund-Sichtebene, Config.SURFACE_LIGHT_MASK – wie Mond, Stadtlichter und Scheinwerfer)
	d.spot.light_cull_mask = Config.SURFACE_LIGHT_MASK
	d.spot.position = Vector3(0.0, 0.0, -0.12)
	d.scanner.add_child(d.spot)

	var cone := CylinderMesh.new()
	cone.top_radius = tan(deg_to_rad(Config.POLICE_DRONE_BEAM_ANGLE)) * BEAM_LENGTH  # weites Ende unten
	cone.bottom_radius = 0.12
	cone.height = BEAM_LENGTH
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 12
	var cone_material := ShaderMaterial.new()
	cone_material.shader = BEAM_SHADER
	cone_material.set_shader_parameter("beam_color", Color(0.40, 0.72, 1.0))
	cone_material.set_shader_parameter("intensity", 0.30)
	var cone_instance := MeshInstance3D.new()
	cone_instance.mesh = cone
	cone_instance.material_override = cone_material
	cone_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cone_instance.rotation_degrees.x = -90.0   # Zylinderachse Y -> -Z (Blickrichtung des Scanners)
	cone_instance.position = Vector3(0.0, 0.0, -0.12 - BEAM_LENGTH / 2.0)
	cone_instance.visibility_range_end = Config.POLICE_DRONE_VIEW_RANGE
	cone_instance.visibility_range_end_margin = 6.0
	d.scanner.add_child(cone_instance)
	d.cone = cone_instance

	# Waffenpod unter dem Bauch, hinter dem Scannerkopf: Ruhelage leicht nach unten, Mündung in Pulslaser-Rot. Mit Besatzung
	# (PoliceCrews) unsichtbar – dann schießen die Beamten aus den Fenstern (_guns_step); d.muzzle bleibt Augpunkt (_eye).
	d.gun = Node3D.new()
	d.gun.name = "Laser"
	d.gun.position = Vector3(0.0, -CAR_LIFT - 0.06, -0.55 * K_CAR)
	d.gun.rotation = Vector3(-0.35, 0.0, 0.0)
	node.add_child(d.gun)
	var barrel := _part(d.gun, MeshFactory.cylinder(0.075, 0.16), mats.metal, Vector3.ZERO)
	barrel.rotation_degrees.x = 90.0
	d.muzzle = _part(d.gun, MeshFactory.box(Vector3(0.06, 0.06, 0.05)),
		mats.emissive(Color(1.0, 0.12, 0.08), 3.0), Vector3(0.0, 0.0, -0.12))


## Die Teile des Wagens kommen aus vehicle_builder und wissen nichts davon, dass sie fliegen. Zwei Dinge
## müssen nachgetragen werden, genau wie bei _part():
##   1. KEIN Schattenwurf – vierzehn Wagen à 30 Teile kosten jeden Frame, und aus 6 m wirft ein Auto im
##      Neonlicht ohnehin keinen lesbaren Schatten (den Bodenanker macht contact_shadows).
##   2. EIGENE Sichtweite. Ohne sie kürzt level_of_detail.gd jedes kleine Teil auf DETAIL_RANGE_TINY und
##      der Wagen zerfällt bei Zoom max in seine Einzelteile – genau dafür gibt es POLICE_DRONE_VIEW_RANGE.
##   3. Nicht in die globale Beleuchtung (SDFGI): ein fliegendes, leuchtendes Teil ist keine statische
##      Lichtquelle, und jede Bewegung würde sie neu rechnen lassen.
func _prepare_parts(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mesh.visibility_range_end = Config.POLICE_DRONE_VIEW_RANGE
		mesh.visibility_range_end_margin = 6.0
	for child in node.get_children():
		_prepare_parts(child)


## Fahrgeräusch: einmal laden, alle Streifen teilen denselben Stream (die Datei ist ein halbes Megabyte).
## Es ist BEWUSST dasselbe Schwebebrummen wie beim Wagen am Boden (SFX_CAR_HOVER_PATH) und nicht mehr das
## Rotorpfeifen der alten Drohne: Was wie ein Auto aussieht, muss auch wie eines klingen. Tiefer gestimmt
## (pitch 0,76–0,90) unterscheidet es sich trotzdem vom Verkehr unten.
func _rotor_stream() -> AudioStream:
	if _rotor_sound == null:
		var loaded := AudioLoader.load_stream(Config.SFX_CAR_HOVER_PATH)
		if loaded == null:
			return null
		_rotor_sound = AudioLoader.looped(loaded)
	return _rotor_sound


## Sturzgeräusch. Es hängt AN DER DROHNE, damit es mit ihr nach unten fällt – aus 40 m Höhe wäre ein
## Geräusch an fester Stelle sofort als Kulisse zu erkennen. Beim Aufschlag wird der Knoten gelöscht, das
## Heulen bricht also genau im Knall ab. Der Spieler soll es weiter hören als den Rotor: ein abgeschossenes
## Polizeifahrzeug ist ein Ereignis, auch zwei Straßen weiter.
func _play_fall(d: Drone) -> void:
	if _fall_sound == null:
		_fall_sound = AudioLoader.load_stream(Config.SFX_DRONE_FALL)
	if _fall_sound == null or not is_instance_valid(d.node):
		return
	var player := AudioStreamPlayer3D.new()
	player.name = "Sturz"
	player.stream = _fall_sound
	player.volume_db = Config.SFX_DRONE_FALL_DB
	player.max_distance = Config.SFX_DRONE_FALL_RANGE
	player.unit_size = 14.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.6
	d.node.add_child(player)
	# Nicht von vorn anspielen, sondern so weit hinein, dass das ENDE des Geräusches auf den Aufschlag fällt.
	# Die Fallzeit ergibt sich aus der Höhe über dem, was unter ihr liegt, mit dem stotternden Antrieb aus
	# engine_failure.gd: aus 6 m gut 2 s, aus 40 m gut 6 s. Ohne das hörte man aus Straßenhöhe nur den Anfang des
	# Heulens und der Knall käme mitten hinein.
	var hoehe: float = maxf(d.node.position.y - _boden_unter(d.node.position), 0.5)
	var fallzeit := EngineFailure.fall_time(hoehe)
	player.play(clampf(_fall_sound.get_length() - fallzeit, 0.0, maxf(_fall_sound.get_length() - 0.2, 0.0)))


## Höhe, auf der an dieser Stelle etwas liegt: Dach, Vordach oder Straße. Der Strahl startet knapp über der
## Drohne, damit er nicht in ihr selbst beginnt, und geht bis unter die Stadt.
func _boden_unter(pos: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.DOWN * 200.0,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else Terrain.height_at(pos.x, pos.z)


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var part := MeshFactory.instance(mesh, mat, pos, false)
	# Fliegende, leuchtende Teile gehören nicht in die globale Beleuchtung (SDFGI): sonst rechnet Godot sie
	# als statische Lichtquelle mit und jede Bewegung kostet – gleiche Regel wie bei Effekten und Wracks.
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = Config.POLICE_DRONE_VIEW_RANGE
	part.visibility_range_end_margin = 6.0
	parent.add_child(part)
	return part


# ==============================================================================
#  RASTER: SPURACHSEN, KREUZUNGEN, GESPERRTE ABSCHNITTE
# ==============================================================================

## Spurachse wie bei flying_traffic/street_builder.street_lines().
static func _lane_pos(index: int) -> float:
	return (index + 0.5) * Config.BLOCK_SPACING


## Kreuzung in Streifenflughöhe – mit Gelände über der Fahrbahn dort (_probe_grid tastet so die schrägen Abschnitte ab)
func _junction(i: int, j: int) -> Vector3:
	var x := _lane_pos(i)
	var z := _lane_pos(j)
	return Vector3(x, _patrol_alt(x, z), z)


## Streifenflughöhe über der Fahrbahn an (x, z): Config.POLICE_DRONE_ALTITUDE über dem Gelände (ohne Gelände genau sie)
static func _patrol_alt(x: float, z: float) -> float:
	return Terrain.height_at(x, z) + Config.POLICE_DRONE_ALTITUDE


## Seitwärts rechts der Flugrichtung (gleiche Rechenweise wie npc_combat bei den Streifenwagen).
static func _right(dir: Vector3) -> Vector3:
	return dir.cross(Vector3.UP).normalized()


## Feste Regeln: Stadtrand, Mittelkreuzung eines Superblocks, Skywalk-Achse.
func _rules_ok(i: int, j: int) -> bool:
	var half := Config.half_blocks()
	if i < -half or i > half - 1 or j < -half or j > half - 1:
		return false
	if i == Config.POLICE_DRONE_SKYWALK_LANE:
		return false  # Skywalk-Deck bei 7 m und ein Pfeiler auf JEDER Kreuzung dieser Achse
	return not Districts.in_superblock(Vector3(_lane_pos(i), 0.0, _lane_pos(j)))


func _junction_ok(i: int, j: int) -> bool:
	return _rules_ok(i, j) and not _bad_junction.has(Vector2i(i, j))


static func _segment_key(cell: Vector2i, step: Vector2i) -> Vector3i:
	if step.x != 0:
		return Vector3i(mini(cell.x, cell.x + step.x), cell.y, 0)
	return Vector3i(cell.x, mini(cell.y, cell.y + step.y), 1)


## Darf eine Drohne von cell einen Schritt in Richtung step fliegen?
func _segment_ok(cell: Vector2i, step: Vector2i) -> bool:
	var goal := cell + step
	if not _junction_ok(goal.x, goal.y):
		return false
	if _bad_segment.has(_segment_key(cell, step)):
		return false
	# Netz gegen Superblöcke: auch die Mitte des Abschnitts darf nicht auf einem Platz liegen
	var mid := (_junction(cell.x, cell.y) + _junction(goal.x, goal.y)) * 0.5
	return not Districts.in_superblock(Vector3(mid.x, 0.0, mid.z))


## Einmal beim ersten Frame: Flughöhe abtasten. Was in Flughöhe auf LAYER_BUILDINGS steht (Kühltürme,
## Tempelstufen, Überbauten), sperrt die Kreuzung bzw. den Abschnitt – so bleibt das Versprechen
## „niemals in einem Bauwerk“ auch dort, wo das Straßenraster allein nicht reicht.
func _probe_grid() -> void:
	var space := get_world_3d().direct_space_state
	if space == null or not _physics_ready(space):
		return  # der Physikraum antwortet noch nicht: im nächsten Frame nochmal
	_probed = true
	var started := Time.get_ticks_usec()
	var half := Config.half_blocks()
	for i in range(-half, half):
		for j in range(-half, half):
			if not _rules_ok(i, j):
				continue
			var c := _junction(i, j)
			var span := PROBE_SIDE + 0.6
			if _blocked(space, c - Vector3(span, 0.0, 0.0), c + Vector3(span, 0.0, 0.0)) \
					or _blocked(space, c - Vector3(0.0, 0.0, span), c + Vector3(0.0, 0.0, span)):
				_bad_junction[Vector2i(i, j)] = true
	var blocked_segments := 0
	for i in range(-half, half):
		for j in range(-half, half):
			if not _junction_ok(i, j):
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var goal := Vector2i(i, j) + step
				if not _junction_ok(goal.x, goal.y):
					continue
				if _probe_segment(space, Vector2i(i, j), step):
					_bad_segment[_segment_key(Vector2i(i, j), step)] = true
					blocked_segments += 1
	var parts := _build_components()
	print("Drohnen-Flugnetz abgetastet: %d Kreuzungen und %d Abschnitte in Flughöhe versperrt, %d Netzteile, in %d ms" % [
		_bad_junction.size(), blocked_segments, parts, (Time.get_ticks_usec() - started) / 1000])
	# Eine Drohne, die auf einen gesperrten Abschnitt zuhält, sofort umleiten (sie ist erst ein paar
	# Zentimeter geflogen, also wieder an ihrer Startkreuzung)
	for d in drones:
		var origin := d.cell - d.step
		if not _segment_ok(origin, d.step):
			d.cell = origin
			_next_step(d)


## Netzteile bestimmen (Flutfüllung über _segment_ok, siehe ALERT_REACH): _comp[Kreuzung] = Teil. Gibt die Zahl der Teile zurück.
func _build_components() -> int:
	_comp.clear()
	_fields.clear()
	var half := Config.half_blocks()
	var parts := 0
	for i in range(-half, half):
		for j in range(-half, half):
			var start := Vector2i(i, j)
			if _comp.has(start) or not _junction_ok(i, j):
				continue
			_comp[start] = parts
			var queue: Array[Vector2i] = [start]
			var head := 0
			while head < queue.size():
				var cell: Vector2i = queue[head]
				head += 1
				for step: Vector2i in STEPS:
					var other: Vector2i = cell + step
					if not _comp.has(other) and _segment_ok(cell, step):
						_comp[other] = parts
						queue.append(other)
			parts += 1
	return parts


## Schritte im Raster bis zur Kreuzung goal_cell (Breitensuche über _segment_ok, je Ziel einmal gerechnet). {} ohne Netzteile.
func _field_to(goal_cell: Vector2i) -> Dictionary:
	if _comp.is_empty() or not _comp.has(goal_cell):
		return {}
	var known: Variant = _fields.get(goal_cell)
	if known is Dictionary:
		return known
	var field := {goal_cell: 0}
	var queue: Array[Vector2i] = [goal_cell]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var hops: int = int(field[cell]) + 1
		for step: Vector2i in STEPS:
			var other: Vector2i = cell + step
			if not field.has(other) and _segment_ok(cell, step):
				field[other] = hops
				queue.append(other)
	_fields[goal_cell] = field
	return field


## Die Kreuzung, in deren Netzteil die Streife gerade fliegt (Raster): d.cell, sonst die nächste erlaubte unter ihr.
func _home_cell(d: Drone) -> Vector2i:
	if _comp.has(d.cell):
		return d.cell
	return _nearest_allowed(_cell_at(d.node.position))


## Alarmkreuzung für ein Ziel: die metrisch nächste Kreuzung IM NETZTEIL DER STREIFE, höchstens ALERT_REACH vom Ziel – sonst
## NO_CELL (auf der anderen Seite der Skywalk-Achse: sie käme nie hin). Vor dem Abtasten: wie früher.
func _alert_for(d: Drone, goal: Vector3) -> Vector2i:
	if _comp.is_empty():
		return _nearest_allowed(_cell_at(goal))
	var own: int = int(_comp.get(_home_cell(d), -1))
	if own < 0:
		return NO_CELL
	var g := Vector2(goal.x, goal.z)
	var best := NO_CELL
	var best_d := ALERT_REACH
	for cell: Vector2i in _comp:
		if int(_comp[cell]) != own:
			continue
		var dist := Vector2(_lane_pos(cell.x), _lane_pos(cell.y)).distance_to(g)
		if dist < best_d:
			best_d = dist
			best = cell
	return best


## Antwortet der Physikraum schon? Der Skywalk-Pfeiler auf der gesperrten Achse steht garantiert da –
## findet ihn der Strahl nicht, sind die Kollisionskörper noch nicht im Raum und das Abtasten wäre wertlos.
static func _physics_ready(space: PhysicsDirectSpaceState3D) -> bool:
	var x := Config.BLOCK_SPACING / 2.0
	var z := _lane_pos(0)
	var y := Terrain.height_at(x, z) + Config.SKYWALK_HEIGHT / 2.0   # der Pfeiler steht auf dem Gelände
	return _blocked(space, Vector3(x - 2.0, y, z), Vector3(x + 2.0, y, z))


## Nächste erlaubte Kreuzung rund um cell (für das Sicherheitsnetz: der Wegpunkt darf nie auf der
## Skywalk-Achse oder in einem Superblock landen).
func _nearest_allowed(cell: Vector2i) -> Vector2i:
	if _junction_ok(cell.x, cell.y):
		return cell
	var best := cell
	var best_distance := INF
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var candidate := cell + Vector2i(dx, dz)
			if not _junction_ok(candidate.x, candidate.y):
				continue
			var distance := Vector2(dx, dz).length()
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best


func _probe_segment(space: PhysicsDirectSpaceState3D, cell: Vector2i, step: Vector2i) -> bool:
	var a := _junction(cell.x, cell.y)
	var b := _junction(cell.x + step.x, cell.y + step.y)
	var side := _right(Vector3(step.x, 0.0, step.y).normalized())
	for lateral: float in [-PROBE_SIDE, 0.0, PROBE_SIDE]:
		for lift: float in [-PROBE_LIFT, PROBE_LIFT]:
			var offset := side * lateral + Vector3.UP * lift
			if _blocked(space, a + offset, b + offset):
				return true
	return false


static func _blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, _solid_mask())
	query.hit_from_inside = true  # sonst meldet ein Strahl, der IN einem Baukörper beginnt, nichts
	return not space.intersect_ray(query).is_empty()


## Was Flug, Sicht und Freiraum aufhält: Gebäude – und mit Gelände auch der Boden (Hügel zwischen zwei Kreuzungen,
## Kuppe zwischen Drohne und Ziel). Ohne Gelände nur Gebäude wie früher.
static func _solid_mask() -> int:
	return Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if Terrain.active else 0)


# ==============================================================================
#  FLUG
# ==============================================================================

func _set_course(d: Drone, step: Vector2i) -> void:
	d.step = step
	d.cell += step
	d.heading = Vector3(step.x, 0.0, step.y).normalized()
	# Spurversatz rechts der Flugrichtung: Gegenläufer fliegen aneinander vorbei statt durcheinander
	d.waypoint = _junction(d.cell.x, d.cell.y) + _right(d.heading) * Config.POLICE_DRONE_LANE_OFFSET


## An der Kreuzung die nächste Richtung wählen: geradeaus 0.60, links/rechts je 0.20, Kehrtwende nur in der
## Sackgasse (zwischen Skywalk-Achse und einem Superblock).
func _next_step(d: Drone) -> void:
	var back := -d.step
	var options: Array[Vector2i] = []
	var weights: Array[float] = []
	var total := 0.0
	# Tatort-Alarm: Der Schritt, der dem Ziel näher kommt, bekommt das große Gewicht – die Drohne fährt
	# damit auf dem Raster hin, ohne dass sie einen eigenen Streckenplaner bräuchte. Ist sie da, streift
	# sie um den Tatort herum, bis alert_time abgelaufen ist.
	var alerted: bool = d.alert_time > 0.0 and d.cell != d.alert
	# Mit Netzteilen: echte Rasterschritte bis zum Alarm (Breitensuche) statt Luftlinie in Kreuzungen – um Superblöcke und
	# gesperrte Abschnitte herum führt der kürzeste Weg nicht immer „näher“
	var field: Dictionary = _field_to(d.alert) if alerted else {}
	var here: int = int(field.get(d.cell, -1))
	for step: Vector2i in STEPS:
		if step == back or not _segment_ok(d.cell, step):
			continue
		var weight: float = 0.60 if step == d.step else 0.20
		if alerted:
			if here >= 0 and field.has(d.cell + step):
				weight = 8.0 if int(field[d.cell + step]) < here else 0.05
			else:
				var before := (d.alert - d.cell).abs()
				var after := (d.alert - d.cell - step).abs()
				weight = 8.0 if after.x + after.y < before.x + before.y else 0.05
		options.append(step)
		weights.append(weight)
		total += weight
	if options.is_empty():
		_set_course(d, back)
		return
	var roll := _rng.randf() * total
	for k in options.size():
		roll -= weights[k]
		if roll <= 0.0:
			_set_course(d, options[k])
			return
	_set_course(d, options[options.size() - 1])


func _fly(d: Drone, delta: float) -> void:
	var node := d.node
	# FREIE KARTE: Lenkpunkt aus dem Flugnetz – ein Punkt LOOKAHEAD voraus auf der Route über den gezeichneten
	# Straßen statt der nächsten Rasterkreuzung. Im Gefecht lenkt das Umkreisen (_orbit_step), nicht die Route.
	var route = d.route
	if route != null and d.state != State.ENGAGE:
		_steer_net(d, delta)
	var goal_speed: float = d.cruise
	var orbit := Vector3.ZERO
	if d.state == State.ENGAGE:
		# Im Gefecht zieht sie am Ziel vorbei, statt darüber zu stehen: so kommen die Schüsse aus wechselnden
		# Winkeln, und sie ist selbst kein ruhendes Ziel.
		goal_speed = Config.POLICE_DRONE_ORBIT_SPEED
		orbit = _orbit_step(d)
	elif d.state == State.SCAN or d.oscan:
		goal_speed = SCAN_SPEED   # auch, während ein Beamter aus dem Fenster scannt (Paket S)
	else:
		# In der Kurve langsamer: bei voller Fahrt trüge die Drohne sonst über die Straße hinaus
		var to_way := Vector3(d.waypoint.x - node.position.x, 0.0, d.waypoint.z - node.position.z)
		if to_way.length() > 0.01 and absf(d.heading.signed_angle_to(to_way.normalized(), Vector3.UP)) > 0.5:
			goal_speed *= 0.72
	if route != null and d.state != State.ENGAGE:
		goal_speed = minf(goal_speed, float(route.slow))   # freie Karte: Tempobremse vor der Wendeschleife
		# Steht der Lenkpunkt weit seitlich (Einfädeln nach Gefecht oder Direktflug), erst langsamer werden: Der
		# Wendekreis schrumpft mit dem Tempo (v / TURN_RATE), sie schwingt nicht über den Gehweg hinaus.
		var to_lenk := Vector3(d.waypoint.x - node.position.x, 0.0, d.waypoint.z - node.position.z)
		if to_lenk.length() > 0.01 and absf(d.heading.signed_angle_to(to_lenk.normalized(), Vector3.UP)) > 1.0:
			goal_speed *= 0.5
	d.speed = lerpf(d.speed, goal_speed, 2.5 * delta)

	# Sicherheitsnetz: läuft die Drohne (z. B. nach einem Eingriff von außen) aus dem Raster,
	# bekommt sie die nächste Kreuzung als neuen Wegpunkt – ohne Sprung in der Position.
	# Freie Karte: dasselbe macht die Route selbst (freeform_flight_net.steer -> Rückkehr ins Netz).
	var half := Config.half_blocks()
	var ix := clampi(roundi(node.position.x / Config.BLOCK_SPACING - 0.5), -half, half - 1)
	var jz := clampi(roundi(node.position.z / Config.BLOCK_SPACING - 0.5), -half, half - 1)
	if route == null and d.state != State.ENGAGE \
			and minf(absf(node.position.x - _lane_pos(ix)), absf(node.position.z - _lane_pos(jz))) > CORRIDOR:
		var cell := _nearest_allowed(Vector2i(ix, jz))
		if cell != d.cell:
			d.cell = cell
			d.waypoint = _junction(cell.x, cell.y)

	var turn := 0.0
	if orbit != Vector3.ZERO:
		# Der Kurs kommt aus dem Umkreisen; sie fliegt seitwärts, der Rumpf bleibt zum Ziel gedreht
		turn = clampf(d.heading.signed_angle_to(orbit, Vector3.UP), -TURN_RATE * 2.0 * delta, TURN_RATE * 2.0 * delta)
		d.heading = d.heading.rotated(Vector3.UP, turn).normalized()
	else:
		var flat := Vector2(d.waypoint.x - node.position.x, d.waypoint.z - node.position.z)
		if flat.length() < ARRIVE and route == null:   # freie Karte: der Lenkpunkt wandert mit (_steer_net)
			_next_step(d)
			flat = Vector2(d.waypoint.x - node.position.x, d.waypoint.z - node.position.z)
		if flat.length() > 0.01:
			var desired := Vector3(flat.x, 0.0, flat.y).normalized()
			turn = clampf(d.heading.signed_angle_to(desired, Vector3.UP), -TURN_RATE * delta, TURN_RATE * delta)
			d.heading = d.heading.rotated(Vector3.UP, turn).normalized()
	# Neue Stelle erst RECHNEN, dann prüfen, dann setzen. Früher fuhr die Drohne los und wurde hinterher in
	# den Straßenkorridor zurückgeklemmt; seit sie im Gefecht steigen und den Korridor verlassen darf, reicht
	# das nicht mehr – eine falsche Stelle wäre mitten in einer Fassade.
	var next := node.position + d.heading * d.speed * delta
	# GELÄNDE: Streifenflughöhe über der Fahrbahn unter der neuen Stelle (ein height_at je Drohne und Bild)
	var patrol := _patrol_alt(next.x, next.z)
	if d.asleep:
		if route != null and int(route.mode) != 0:
			# Freie Karte: Schläft sie (weit weg, unsichtbar) mitten in einem Direktflug, springt sie an ihren
			# Einstieg ins Netz – ohne Kugelprüfung flöge sie sonst blind geradeaus, womöglich durch ein Haus.
			_net.finish_direct(route)
			var join: Vector2 = route.pts[0] if route.pts.size() > 0 else Vector2(next.x, next.z)
			next = Vector3(join.x, 0.0, join.y)
			patrol = _patrol_alt(next.x, next.z)
		next.y = patrol
		node.position = next
		d.altitude = patrol
		d.flughoehe = patrol
		return

	# Unruhe: Eine Drohne hält sich nicht wie auf Schienen. Zwei ungleiche Sinusse (Wippen und Zittern der
	# Regelung) plus gelegentliche Böen, die sie seitlich versetzen und dabei schräg legen.
	var w: float = Config.POLICE_DRONE_WOBBLE
	d.gust -= delta
	if d.gust <= 0.0:
		d.gust = _rng.randf_range(Config.POLICE_DRONE_GUST.x, Config.POLICE_DRONE_GUST.y)
		d.gust_time = GUST_TIME
		var side := _right(d.heading)
		d.gust_dir = (side * _rng.randf_range(-1.0, 1.0) + Vector3.UP * _rng.randf_range(-0.6, 0.6)).normalized()
	var gust := 0.0
	if d.gust_time > 0.0:
		d.gust_time -= delta
		# halbe Sinuswelle: anschieben, wieder ausregeln
		gust = sin(PI * clampf(1.0 - d.gust_time / GUST_TIME, 0.0, 1.0)) * GUST_STRENGTH * w
		next += d.gust_dir * gust * delta * 3.0

	# HÖHE. Außerhalb des Gefechts immer zurück auf die Streifenflughöhe; im Gefecht steht die Sollhöhe in
	# d.altitude und zeigt auf das Ziel (_engage). Das Wippen kommt obendrauf, es verändert die Sollhöhe nicht.
	# Freie Karte, Direktflug: Mindesthöhe route.hold (nach dem Gefecht über den Dächern bleiben, über ein Haus
	# steigen, das im Weg steht) – gesunken wird erst über dem Einstieg ins Netz.
	if d.state != State.ENGAGE:
		d.altitude = patrol if route == null or int(route.mode) == 0 else maxf(patrol, float(route.hold))
	d.flughoehe = move_toward(d.flughoehe, d.altitude, Config.POLICE_DRONE_CLIMB * delta)
	# SCHWARZES LOCH (gravity_pull): Der Sog trägt sie mit, auch abwärts – die Ist-Höhe folgt, sonst stiege die
	# Höhenregelung im nächsten Bild sofort wieder auf die Sollhöhe. Gegenhalten tut nur die eigene Fahrt.
	if d.pull_time > 0.0:
		d.pull_time -= delta
		next.x += d.pull_vel.x * delta
		next.z += d.pull_vel.z * delta
		d.flughoehe += d.pull_vel.y * delta
		d.speed = lerpf(d.speed, 0.0, minf(1.0, 2.0 * delta))
	if d.shove_time > 0.0:
		next = _shoved_to(d, node.position, next, delta)
	next.y = d.flughoehe \
		+ (sin(_time * 1.6 + d.phase) * BOB + sin(_time * 4.3 + d.phase * 2.1) * BOB * 0.45 * w) \
		+ d.gust_dir.y * gust * 0.5

	# FREIRAUM. Geprüft wird, sobald die Drohne den erprobten Pfad verlässt: im Gefecht (dort fliegt sie frei)
	# und solange sie noch über der Streifenflughöhe hängt – auch der Rückweg nach unten darf nicht durch ein
	# Dach gehen. Ist voraus zu, versucht sie es nur mit der Höhe; geht auch das nicht, bleibt sie stehen und
	# nimmt im nächsten Frame einen anderen Kurs (Umkreisen und Anflug ändern die Richtung ohnehin dauernd).
	# Freie Karte: auch jeder Direktflug und jedes Stück mehr als NET_OFF neben der eigenen Kette (abseits der
	# abgetasteten Spur) wird geprüft. Stößt ein Direktflug an ein Haus, geht die Mindesthöhe einen Meter über die
	# jetzige – sie steigt senkrecht, bis vorn frei ist: ÜBER das Dach, nie hindurch.
	# Freie Karte, AUSWEG: Steckt die Kugel schon JETZT in etwas (sie ist mit 3,35 m viel breiter als der Wagen und
	# streift auf der Spur auch mal einen Laternenmast), sperrt die Prüfung nicht – sonst hinge die Streife dort für
	# immer fest (zweiter Testlauf: 16 s im Direktflug an einer Ecke, 15 m statt ~90 m Weg, nie gestiegen).
	var direkt: bool = route != null and int(route.mode) != 0
	var abseits: bool = direkt or (route != null and float(route.off) > NET_OFF)
	if d.state == State.ENGAGE or d.flughoehe > patrol + 0.5 or abseits:
		if not _platz_frei(next) and (route == null or _platz_frei(node.position)):
			var nur_hoch := Vector3(node.position.x, next.y, node.position.z)
			next = nur_hoch if _platz_frei(nur_hoch) else node.position
			if direkt and d.state != State.ENGAGE:
				route.hold = minf(maxf(float(route.hold), node.position.y + 1.0),
					Terrain.height_at(node.position.x, node.position.z) + Config.POLICE_DRONE_ALTITUDE_MAX)
	node.position = next

	var face := atan2(-d.heading.x, -d.heading.z)
	if d.state == State.ENGAGE:
		var to_target: Vector3 = d.last_seen - node.global_position
		if Vector2(to_target.x, to_target.z).length() > 0.5:
			face = atan2(-to_target.x, -to_target.z)
			if d.rack != null:
				face = _broadside(d, face)   # Fensterwaffen: Seite zum Ziel statt Nase (siehe _broadside)
	# Wichtig: Die Unruhe wird NUR auf den Knoten geschrieben, geglättet wird auf eigenen Feldern.
	# Sonst liest das Glätten seinen eigenen Zitter-Zuschlag wieder ein und die Drohne überschlägt sich.
	d.yaw = lerp_angle(d.yaw, face, minf(1.0, 8.0 * delta))
	d.roll = lerpf(d.roll, clampf(-turn / maxf(delta, 0.0001) * 0.22, -BANK_MAX, BANK_MAX), 6.0 * delta)
	d.pitch = lerpf(d.pitch, -0.06 if d.speed > 1.0 else 0.0, 3.0 * delta)
	# Schlingern und Nicken: langsame Grundschwingung, schnelles Zittern der Regelung, dazu die Bö
	node.rotation.y = d.yaw + sin(_time * 2.7 + d.phase * 1.7) * WOBBLE_YAW * w
	node.rotation.z = d.roll + (sin(_time * 1.9 + d.phase) * WOBBLE_ROLL
		+ sin(_time * 5.7 + d.phase * 3.3) * WOBBLE_ROLL * 0.4) * w - d.gust_dir.x * gust * 0.35
	node.rotation.x = d.pitch + sin(_time * 2.3 + d.phase * 2.6) * WOBBLE_PITCH * w

	# Kegel: im Streifenflug gedämpft, beim Scannen und im Gefecht voll aufgeblendet
	# Im Streifenflug deutlich sichtbar (gemessen: bei 0.45 war der Asphalt unter der Drohne so dunkel wie
	# unbeleuchtet – die Drohne sah aus, als läge sie auf der Straße)
	var want: float = 1.0 if d.state == State.SCAN or d.state == State.ENGAGE else 0.80
	d.beam = lerpf(d.beam, want, 3.0 * delta)
	_apply_beam(d)


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if not _probed:
		# Freie Karte: das Flugnetz der gezeichneten Straßen abtasten (dort gäbe es keinen Skywalk-Pfeiler, auf den
		# _physics_ready wartet – früher lief darum auf jeder freien Karte Bild für Bild ein Strahl ins Leere).
		if _is_free_map():
			_probe_net()
		else:
			_probe_grid()
	_time += delta
	_count_down(_scan_cooldown, delta)
	if _crew_scans != null:
		_crew_scans.tick(delta)
		for job in _crew_scans.prune():   # Streife weg (Knoten frei): Scan beenden, Merker löschen
			var gone := job.vehicle as Drone
			if gone != null:
				gone.oscan = false
	_crews_seek = maxf(_crews_seek - delta, 0.0)
	if not _threats.is_empty() and float(_threats[0][1]) < _time:
		_threats.remove_at(0)   # ältester zuerst (angehängt in Zeitfolge)
	for i in range(_respawns.size() - 1, -1, -1):
		_respawns[i] -= delta
		if _respawns[i] <= 0.0:
			# Drohnen sind Nachschub der Polizeizentrale (Config.POLICE_DRONE_RESPAWN): Radar aus oder Zentrale zerstört –
			# keine neue Drohne. Der Würfel fiel schon beim Abschuss, hier kommt keiner dazu.
			if faction_squads != null and is_instance_valid(faction_squads) and not faction_squads.supplies("police"):
				_respawns.remove_at(i)
			elif _respawn():
				_respawns.remove_at(i)
			else:
				_respawns[i] = 0.5  # gerade schaut jemand hin: später nochmal versuchen
	for d in drones.duplicate():
		_update(d, delta)


func _update(d: Drone, delta: float) -> void:
	if not is_instance_valid(d.node):
		_charge_end(d)
		drones.erase(d)
		if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): DRONE_GONE (Knoten weg)
			net_bus.call("drone_gone", d.net_id, 0)
		return
	# Eine begonnene Ladung gilt nur im Gefecht (auch gelandet aus der Tür): Absturz, Schlaf, Streife oder Scan beenden sie
	if d.charge_goal > 0.0 and ((d.state != State.ENGAGE and d.state != State.LANDED) or d.asleep or d.target == null):
		_charge_end(d)
	if d.state == State.CRASH:
		if d.oscan:
			_end_officer_scan(d, false)
		_crash(d, delta)
		return
	_rest(d, delta)
	if d.asleep:
		if d.oscan:
			_end_officer_scan(d, false)   # außer Sicht eingeschlafen: Arm hinein, Scheibe hoch
		if d.leaving:
			_despawn(d)   # ohne Besatzung abgeflogen und jetzt außer Sicht: weg, die Zentrale schickt Ersatz
			return
		_fly(d, delta)  # nur die Flugintegration, kein Wippen, keine Suche, kein Raycast
		return
	_count_down(d.provoked, delta)
	d.cooldown -= delta
	d.alarm -= delta
	d.alert_time = maxf(d.alert_time - delta, 0.0)
	_crew_tick(d, delta)
	if d.state == State.CRASH or not is_instance_valid(d.node):
		return
	_think(d, delta)
	_guns_step(d, delta)
	_officer_scans(d, delta)   # Paket S: der Beamte am Fenster (schwebend und gelandet)
	match d.state:
		State.SCAN:
			_scan_step(d, delta)
		State.ENGAGE:
			_engage(d, delta)
			_combat_decide(d, delta)
			if d.state == State.LAND:
				return   # Besatzung will raus: ab jetzt fliegt die Landung (kein _fly in diesem Bild)
		State.LAND:
			_land_step(d, delta)
			return
		State.LANDED:
			_landed_step(d, delta)
			return
		State.LIFT:
			_lift_step(d, delta)
			return
		_:
			_idle_scanner(d)
			if d.land_job.is_empty() and not d.leaving:
				_scan_search(d, delta)   # mit Landeauftrag kein Scan unterwegs: sie soll ankommen
			elif _land_arrival(d, delta):
				return
	_fly(d, delta)


## Ruhezone wie activity_manager.camera_radius(): Der Wach-Radius ist bei jedem Zoom größer als die fernste
## Bildecke (Zoom 45: 66 m zu 52 m, Zoom 70: 86 m zu 81 m) – eine ruhende Drohne ist also nie im Bild.
## Wer ACTIVE_RADIUS_CAMERA_BASE/PER_ZOOM senkt, lässt Drohnen mitten im Bild verschwinden.
func _rest(d: Drone, delta: float) -> void:
	d.rest -= delta
	if d.rest > 0.0:
		return
	d.rest = REST_TICK
	# Mit Landeauftrag wach (Integration 2026-10-21): Die Zentrale holt Streifen aus bis zu 160 m. Schlief sie an der
	# Alarmkreuzung (> 45 m vom Agenten, außerhalb des Kamera-Radius), lief _land_arrival nie – sie kreiste dort, bis der
	# Auftrag nach JOB_TIMEOUT verfiel, und der Tatort wartete auf Leute, die nie kamen.
	if not d.land_job.is_empty() and not d.leaving:
		if d.asleep:
			d.asleep = false
			d.node.visible = true
			if d.rotor != null and is_instance_valid(d.rotor):
				d.rotor.stream_paused = false
		return
	# Nie schlafen beim Landen, am Boden, beim Abheben oder solange Beamte draußen sind: Schlaf hieße PATROL, unsichtbar
	# und _fly – der Wagen spränge von der Straße weg, und die Leute fänden ihn nicht wieder.
	if d.state >= State.LAND or (not d.asleep and _crew_count(d, "crew_out") > 0):
		return
	var margin := _wake_margin(d.node.global_position)
	if d.asleep:
		if margin < 0.0:
			d.asleep = false
			d.node.visible = true
			if d.rotor != null and is_instance_valid(d.rotor):
				d.rotor.stream_paused = false   # Rotor wieder hörbar
	elif margin > Config.ACTIVE_HYSTERESIS:
		d.asleep = true
		d.node.visible = false
		if d.rotor != null and is_instance_valid(d.rotor):
			d.rotor.stream_paused = true    # ruhende Drohne ist stumm (sie ist weit weg)
		if d.state == State.SCAN:
			_end_scan(d, false)
		d.target = null
		d.hunt = null
		d.state = State.PATROL


## Abstand zum nächsten Wach-Radius (negativ = wach).
func _wake_margin(pos: Vector3) -> float:
	var margin := INF
	if _camera_rig != null:
		var radius: float = Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * _camera_rig.distance
		margin = Vector2(pos.x - _camera_rig.position.x, pos.z - _camera_rig.position.z).length() - radius
	# Multiplayer Stufe 0 (2026-11-17): Zusatzsichten mit derselben UNGEDECKELTEN Radiusformel; Agenten aller Trupps
	if Views.extra_count() > 0:
		margin = minf(margin, Views.extra_pivot_margin(pos, Config.ACTIVE_RADIUS_CAMERA_BASE, Config.ACTIVE_RADIUS_PER_ZOOM,
			0.0, false))
	for agent in Squads.all_agents():
		if agent.is_alive():
			margin = minf(margin, Vector2(pos.x - agent.global_position.x, pos.z - agent.global_position.z).length()
				- Config.ACTIVE_RADIUS_AGENT)
	return margin


# ==============================================================================
#  SCANNEN
# ==============================================================================

## Im Leerlauf schwenkt der Scannerkopf langsam über den Boden.
## Helligkeit von Scheinwerfer und Kegel nachziehen (beam 0..1). Beim Scannen leuchtet die Drohne die Person
## deutlich an – genau das soll man sehen.
func _apply_beam(d: Drone) -> void:
	# Blaulicht nur im Einsatz: beim Scannen und im Gefecht schlägt der Leuchtbalken, sonst bleibt er dunkel
	# (Leuchtkanten, Schweberinge und Unterglühen brennen weiter – daran erkennt man die Drohne trotzdem).
	# Landen, am Boden, Abheben: ebenso (State.LAND und höher).
	_beacon_step(d, d.state == State.SCAN or d.oscan or d.state == State.ENGAGE or d.state >= State.LAND or d.alert_time > 0.0)
	if d.spot == null or not is_instance_valid(d.spot):
		return
	var scan_boost: float = Config.POLICE_DRONE_BEAM_SCAN if d.state == State.SCAN else 1.0
	d.spot.light_energy = Config.POLICE_DRONE_BEAM_ENERGY * d.beam * scan_boost
	d.spot.visible = d.beam > 0.05
	if d.cone != null and is_instance_valid(d.cone):
		d.cone.visible = d.beam > 0.05
		var material: ShaderMaterial = d.cone.material_override
		material.set_shader_parameter("intensity", 0.30 * d.beam * scan_boost)


## Takt der Einsatzleuchte: erst zwei blaue Blitze, eine halbe Periode später zwei rote. Die Drohne trägt
## nur EIN echtes Licht; es wechselt die Farbe mit der Hälfte, die gerade schlägt. Im Streifenflug ist alles
## davon unsichtbar und kostet nichts.
func _beacon_step(d: Drone, on_duty: bool) -> void:
	var blue_on := false
	var red_on := false
	if on_duty:
		# d.phase versetzt jede Drohne, sonst blitzen sechs Drohnen im Gleichtakt
		var t := fmod(_time + d.phase, BEACON_PERIOD)
		blue_on = _flash(t, 0.0)
		red_on = _flash(t, BEACON_PERIOD * 0.5)
	for lamp: Node3D in d.blue_lamps:
		if is_instance_valid(lamp) and lamp.visible != blue_on:
			lamp.visible = blue_on
	for lamp: Node3D in d.red_lamps:
		if is_instance_valid(lamp) and lamp.visible != red_on:
			lamp.visible = red_on
	if d.beacon == null or not is_instance_valid(d.beacon):
		return
	# Das echte Licht bleibt im Einsatz DURCHGEHEND an und wechselt nur die Farbe – genau wie beim
	# Streifenwagen. Ein 85-ms-Blitz (5 Bilder) ist zu kurz, als dass der Lichtfleck auf dem Asphalt auffiele;
	# die Leuchtklötzchen der Drohne blitzen weiterhin im Doppelschlag.
	if on_duty:
		var t := fmod(_time + d.phase, BEACON_PERIOD)
		d.beacon.light_color = BEACON_BLUE_LIGHT if t < BEACON_PERIOD * 0.5 else BEACON_RED_LIGHT
	if d.beacon.visible != on_duty:
		d.beacon.visible = on_duty


## Liegt t in einem der beiden Blitze des Doppelschlags, der bei start beginnt?
static func _flash(t: float, start: float) -> bool:
	var since := t - start
	return (since >= 0.0 and since < BEACON_FLASH) \
		or (since >= BEACON_GAP and since < BEACON_GAP + BEACON_FLASH)


func _idle_scanner(d: Drone) -> void:
	d.scanner.rotation = Vector3(-PI * 0.5 + 0.22 * sin(_time * 0.9 + d.phase), 0.8 * sin(_time * 0.55 + d.phase), 0.0)


func _scan_search(d: Drone, delta: float) -> void:
	if d.officers:
		return   # Besatzung an Bord: Die Beamten scannen selbst (_officer_scans), das Fahrzeug nicht
	d.scan_pause -= delta
	d.scan_tick -= delta
	if d.scan_tick > 0.0:
		return
	d.scan_tick = SCAN_TICK
	# stadtweite Obergrenze zusammen mit den Scans der Beamten am Fenster (Paket S; Review 2026-10-21: zählte hier nicht mit)
	var crew_jobs: int = _crew_scans.count() if _crew_scans != null else 0
	if d.scan_pause > 0.0 or _scans + crew_jobs >= Config.POLICE_DRONE_SCANS_MAX:
		return
	var from: Vector3 = d.lens.global_position
	var pick = _scan_candidate(from)
	if pick == null or not _sees(from, pick):  # nur EIN Raycast je Takt, für den besten Kandidaten
		return
	_start_scan(d, pick)


## Zeigt dieser Agent eine erkennbare Waffe? (Jedes gezogene Gerät – siehe bystanders.looks_like_weapon.)
static func _shows_weapon(agent) -> bool:
	return agent.weapon_drawn and Bystanders.looks_like_weapon(agent.weapon_name)


## Wen scannt eine Drohne? Vorrang haben auffällige Agenten, sonst der nächste Passant.
## Die eigenen Leute (Polizei, Miliz) scannt sie nicht – gleiche Regel wie police_patrol.
## AUFFÄLLIGKEIT (Nutzerwunsch 2026-10-01, conspicuous.gd): Der Zufallswurf für unauffällige Agenten (0,2) steigt mit dem
## Faktor (bewaffnet 1,5, rennend 3, bewaffnete rennende Gruppe 7,2 = immer), und wer rennt, wird auf 1,6fache Reichweite
## (Gruppe 1,85fach) bemerkt – die Drohne schaut rundum, ohne Sichtkegel. Der Auffälligste kommt zuerst, bei Gleichstand
## der Nächste. Die Faktoren stehen im Abbild von Conspicuous (refresh): hier nur ein Zugriff je Figur.
## Versus 0.9 (E1) Nacharbeit (2026-11-22), A19: bei POLICE CHECKS ON CAUSE Spieler-Agenten nur mit Anlass – keine
## Zufallskontrolle, auch kein „lauter“ Scan ohne Anlass (police_scan verwürfe das Ergebnis ohnehin). Kein neuer Wurf.
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt „versus_calm and not vs_scan_ok“ (RANDOM: immer true).
func _scan_candidate(from: Vector3):
	Conspicuous.refresh(_crowd, _squad)
	var best = null
	var best_factor := 0.0
	var best_distance := INF
	var base_range: float = Config.POLICE_DRONE_SCAN_RANGE
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if agent.is_dead or not agent.is_alive() or agent.is_down or agent.displaced or agent.disguise_time > 0.0 \
				or _scan_cooldown.has(agent):
			continue
		# Insassen werden nicht gescannt: Der Laserfächer fiele auf einen unsichtbaren Körper im Wagen (oder
		# 25 m unter einem Flugwagen auf die leere Straße).
		if agent.in_vehicle != null:
			continue
		if _notoriety != null and not _notoriety.scan_ok(agent): continue
		# Auffällig (gezogene erkennbare Waffe oder schon VERDÄCHTIG): immer ein Kandidat. Unauffällige Agenten scannt
		# die Drohne seit 2026-09-26 AUCH – als Zufallskontrolle, seltener (POLICE_AGENT_SCAN_CHANCE): Der Scan findet
		# jede erkennbare Waffe, auch weggesteckt, nur den Molecular Dissolver nicht (notoriety.police_scan).
		var factor := Conspicuous.noticed(agent, from, Vector3.ZERO, base_range, true)
		if factor <= 0.0:
			continue
		var loud: bool = _shows_weapon(agent) or (_notoriety != null and _notoriety.stage(agent) >= 1)
		if not loud and _rng.randf() > minf(Config.POLICE_AGENT_SCAN_CHANCE * factor, 1.0):
			continue
		var distance := _flat(from, agent.global_position)
		if factor > best_factor or (factor == best_factor and distance < best_distance):
			best_factor = factor
			best_distance = distance
			best = agent
	if best != null:
		return best
	for person in _crowd.awake:
		if person.role == Config.ROLE_POLICE or person.role == Config.ROLE_SOLDIER:
			continue
		if person.is_dead or person.is_down or person.displaced or person.controlled:
			continue
		if person.persuaded_by != null or _scan_cooldown.has(person) or _is_scanned(person):
			continue
		var factor := Conspicuous.noticed(person, from, Vector3.ZERO, base_range, true)
		if factor <= 0.0:
			continue
		var distance := _flat(from, person.global_position)
		if factor > best_factor or (factor == best_factor and distance < best_distance):
			best_factor = factor
			best_distance = distance
			best = person
	return best


func _is_scanned(person) -> bool:
	for d in drones:
		if d.state == State.SCAN and d.target == person:
			return true
	return _crew_scans != null and _crew_scans.is_target(person)


func _start_scan(d: Drone, person) -> void:
	d.state = State.SCAN
	d.target = person
	d.scan_time = 0.0
	d.laser = ScanLaser.new()
	add_child(d.laser)  # top_level: die Eckpunkte stehen in Weltkoordinaten
	_scans += 1
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, person.global_position, 0.05, Config.SFX_TARGET_SCAN_DB - 3.0)
		if _rng.randf() < 0.35:
			_sfx.play_police_at(d.node.global_position)  # Lautsprecherdurchsage


func _scan_step(d: Drone, delta: float) -> void:
	var person = d.target
	var from: Vector3 = d.lens.global_position
	# in_vehicle: mitten im Scan eingestiegen – abbrechen (siehe _scan_candidate). Ebenso, wenn die Person
	# mitten im Scan bekehrt wird: Gefolgsleute scannt keine Drohne (_scan_candidate), und der Laserfächer
	# überdeckte sonst die Bekehrung. get(): Das Ziel kann auch ein Agent sein, der das Feld nicht hat.
	if not _alive_person(person) or person.in_vehicle != null or _flat(from, person.global_position) > SCAN_BREAK \
			or person.get("persuaded_by") != null or not _sees(from, person):
		_end_scan(d, false)
		return
	d.scan_time += delta
	_point_at(d.scanner, person.global_position + Vector3.UP * person.body_height * 0.5, d)
	var fade := minf(d.scan_time, Config.POLICE_DRONE_SCAN_TIME - d.scan_time) / LASER_FADE
	d.laser.set_intensity(clampf(fade, 0.0, 1.0))
	# Fächer von oben herab, Abschlussring um die Füße
	d.laser.update_beam(from, person.global_position, person.body_height, delta,
		d.scan_time / Config.POLICE_DRONE_SCAN_TIME)
	if d.scan_time >= Config.POLICE_DRONE_SCAN_TIME:
		_end_scan(d, true)


## done = vollständig durchgelaufen. Bei einem AGENTEN entscheidet der Scan (notoriety.police_scan, seit 2026-09-26):
## Erkennbare Waffe dabei – gezogen oder weggesteckt – heißt enttarnt, GESUCHT, und diese Drohne eröffnet das Feuer.
## Molecular Dissolver oder leere Hand: sauber. Passanten-Scans sind Atmosphäre. Die Zielanzeige des Trupps (target_info) bleibt bewusst unberührt:
## ein Drohnenscan ist eine Meldung an die POLIZEI, nicht Aufklärung für den Spieler.
func _end_scan(d: Drone, done: bool) -> void:
	if d.laser != null and is_instance_valid(d.laser):
		d.laser.queue_free()
	d.laser = null
	_scans = maxi(0, _scans - 1)
	var person = d.target
	if _alive_person(person):
		_scan_cooldown[person] = SCAN_COOLDOWN
		if done and person.has_method("set_disguised") and _notoriety != null:
			if _notoriety.police_scan(person, "AIR PATROL"):
				d.provoked[person] = PROVOKE_TIME
				d.think = 0.0
				if _sfx != null:
					_sfx.play_police_at(d.node.global_position)
	d.target = null
	if d.state == State.SCAN:
		d.state = State.PATROL
	d.scan_pause = _rng.randf_range(Config.POLICE_DRONE_SCAN_PAUSE.x, Config.POLICE_DRONE_SCAN_PAUSE.y)
	# Nach einem auffälligen Ziel ist die Pause kürzer (Faktor 3: ein Drittel, mindestens 1,5 s)
	var factor := Conspicuous.check_multiplier(person) if is_instance_valid(person) else 1.0
	if factor > 1.0:
		d.scan_pause = maxf(1.5, d.scan_pause / factor)


# ==============================================================================
#  BEAMTE SCANNEN AUS DEM FENSTER (Paket S, crew_scans.gd)
# ==============================================================================

## Besatzung an Bord? (je CREW_CHECK aus _crew_tick) Dann gibt es keinen Fahrzeug-Scanner: Kopf samt Scheinwerfer und Kegel
## versteckt (ein verstecktes Licht kostet nichts), ein laufender Fahrzeug-Scan endet. Ohne PoliceCrews (SW2_CREWS=0) oder ohne
## jemanden drin: der alte Scanner, wie er war.
func _officer_mode(d: Drone, c) -> void:
	var on: bool = c != null and not d.leaving and _crew_count(d, "crew_inside") > 0
	if on == d.officers:
		return
	d.officers = on
	if on and d.state == State.SCAN:
		_end_scan(d, false)
	if not on and d.oscan:
		_end_officer_scan(d, false)
	if d.scanner != null and is_instance_valid(d.scanner):
		d.scanner.visible = not on


## Der Beamte am Fenster scannt NACH ERMESSEN (Nutzer: „… sondern der polizist darin nach ermessen“): je SCAN_TICK fragt
## crew_scans.choose, wen ein Beamter in SEINEM Kegel sieht und scannen will; höchstens ein Scan je Streife, stadtweit
## zusammen mit den alten Fahrzeug-Scans höchstens POLICE_DRONE_SCANS_MAX. Nur in Ruhe: Streifenflug ohne Landeauftrag (sie
## soll ankommen) oder gelandet, kein Gefechtsziel, nicht abfliegend – sonst endet ein laufender Scan sofort.
## Versus 0.9 (E1) Nacharbeit (2026-11-22), A19: bei POLICE CHECKS ON CAUSE kommen Spieler-Agenten nur mit Anlass in die Auswahl
## von crew_scans.choose – wie _scan_candidate. EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok.
func _officer_scans(d: Drone, delta: float) -> void:
	if _crew_scans == null:
		return
	var calm: bool = d.officers and d.target == null and not d.leaving \
		and ((d.state == State.PATROL and d.land_job.is_empty()) or d.state == State.LANDED)
	var job = _crew_scans.job_of(d)
	if job != null:
		if not calm:
			_end_officer_scan(d, false)
			return
		var person = job.target
		var ok: bool = _alive_person(person) and person.in_vehicle == null and person.get("persuaded_by") == null \
			and _crew_count(d, "crew_inside") > job.seat
		var result: int = _crew_scans.step(job, delta, ok)
		if result != 0:
			_end_officer_scan(d, result > 0)
		return
	d.oscan = false
	if not calm:
		return
	d.scan_pause -= delta
	d.scan_tick -= delta
	if d.scan_tick > 0.0:
		return
	d.scan_tick = SCAN_TICK
	if d.scan_pause > 0.0 or _scans + _crew_scans.count() >= Config.POLICE_DRONE_SCANS_MAX:
		return
	Conspicuous.refresh(_crowd, _squad)
	var center := d.node.global_position
	var far := CrewScans.reach_max()
	var agents: Array = []
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if agent.is_dead or not agent.is_alive() or agent.is_down or agent.displaced or agent.disguise_time > 0.0 \
				or agent.in_vehicle != null or _scan_cooldown.has(agent):
			continue
		if _notoriety != null and not _notoriety.scan_ok(agent): continue
		agents.append(agent)
	var people: Array = []
	for person in _crowd.awake:
		if _flat(person.global_position, center) > far:
			continue
		if person.role == Config.ROLE_POLICE or person.role == Config.ROLE_SOLDIER or person.is_dead or person.is_down \
				or person.displaced or person.controlled or person.persuaded_by != null or _scan_cooldown.has(person) \
				or _is_scanned(person):
			continue
		people.append(person)
	var pick: Dictionary = _crew_scans.choose(d, d.node, _crew_count(d, "crew_inside"), agents, people, _loud_agent)
	if pick.is_empty():
		return
	_crew_scans.start(d, d.node, pick, Config.POLICE_DRONE_SCAN_TIME)
	d.oscan = true
	_stat("officer_scan")
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, (pick["target"] as Node3D).global_position, 0.05,
			Config.SFX_TARGET_SCAN_DB - 3.0)


## Lauter Agent für den Beamten: gezogene erkennbare Waffe, VERDÄCHTIG oder GESUCHT – den scannt er immer, wenn er ihn sieht.
func _loud_agent(agent) -> bool:
	return _shows_weapon(agent) or (_notoriety != null and _notoriety.stage(agent) >= 1)


## Scan des Beamten beenden (Arm hinein, Scheibe hoch – crew_scans.finish). done: durchgelaufen -> bei einem Agenten entscheidet
## notoriety.police_scan wie bei der Fußstreife (Banner „POLICE SCAN: …“); erkannt = diese Streife greift an.
func _end_officer_scan(d: Drone, done: bool) -> void:
	d.oscan = false
	if _crew_scans == null:
		return
	var job = _crew_scans.job_of(d)
	if job == null:
		return
	var person = job.target
	_crew_scans.finish(job, done)
	d.scan_pause = _crew_scans.pause_for(job.factor)
	if not _alive_person(person):
		return
	_scan_cooldown[person] = SCAN_COOLDOWN
	if done and person.has_method("set_disguised") and _notoriety != null:
		if _notoriety.police_scan(person, CrewScans.SOURCE):
			d.provoked[person] = PROVOKE_TIME
			d.think = 0.0
			if _sfx != null:
				_sfx.play_police_at(d.node.global_position)


# ==============================================================================
#  GEFECHT
# ==============================================================================

## Denktakt: gesuchten (oder angreifenden) Agenten in Reichweite suchen – gleiche Schwellen wie der
## Streifenwagen, damit sich die Polizei einheitlich verhält. Höchstens ein Raycast je Takt.
## Wen greife ich an? Bewertet wird nach Entfernung, aber Heckenschützen zählen halb so weit – sie sind der
## eigentliche Auftrag, und eine Drohne, die den Punk auf der Straße dem Scharfschützen im 6. OG vorzieht,
## verfehlt ihn. Gesucht wird in drei Gruppen: Agenten auf der Fahndungsliste, Heckenschützen an Fenstern und
## auf Dächern, und jeder, der gerade auf jemanden schießt.
func _think(d: Drone, delta: float) -> void:
	d.think -= delta
	if d.think > 0.0:
		return
	d.think = THINK_INTERVAL
	# Niemand an Bord (alle ausgestiegen, alle tot, abfliegend): keiner, der schießt
	if not _armed(d):
		d.target = null
		if d.state == State.ENGAGE:
			d.hunt = null
			d.state = State.PATROL
			d.altitude = _patrol_alt(d.node.position.x, d.node.position.z)
		return
	var from: Vector3 = _eye(d)
	var best = null
	var best_wert := INF
	var best_sniper := false
	# HÖHER = WEITER (Nutzer: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“): Bezug ist die Streifenflughöhe
	var reach := _sight_factor(d)
	var sight := Config.POLICE_DRONE_SIGHT * reach

	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		if agent.is_dead or not agent.is_alive():
			continue
		var stage: int = _notoriety.stage(agent) if _notoriety != null else 0
		var hostile: bool = d.provoked.has(agent) or stage > Config.POLICE_DRONE_STAGE \
			or (stage >= Config.POLICE_DRONE_STAGE and agent.disguise_time <= 0.0)
		if not hostile:
			continue
		# Im Wagen zählt der Wagen (presence_point): Ein Flugwagen in 25 m Höhe ist von der Streifenflughöhe
		# aus rund 19 m entfernt, nicht die paar Meter bis zum unsichtbaren Körper auf der Straße darunter.
		var abstand := from.distance_to(_presence(agent))
		if abstand < sight and abstand < best_wert and _crew_sees(d, agent) and _sees(from, agent):
			best_wert = abstand
			best = agent
			best_sniper = false

	for person in _crowd.awake:
		if person.is_dead or not _feind(person):
			continue
		# GROLL: Wer eine Drohne getroffen hat (damage, Funkspruch), bleibt ihr Ziel, solange er zu sehen ist – ohne die
		# Schützen- und Missionsregeln unten (er hat auf die Polizei geschossen).
		if not d.provoked.has(person):
			# Nur wer GESCHOSSEN hat – auch ein Posten (Nutzer 2026-10-06): Der Sims allein macht ihn nicht zum Ziel, sein
			# Feuer schon. Als Heckenschütze zählt er dann weiter mit größerer Sichtweite und halbem Abstand.
			if _npc_combat == null or not _npc_combat.has_fired(person):
				continue
			# Wie die Streife zu Fuß und im Wagen (npc_combat._police_pursues): keine Figuren einer Mission, und wer gerade
			# auf einen Gesuchten schießt, wird nicht bekämpft – die Drohne verteidigt keinen gesuchten Agenten
			if person.has_meta("mission_team") or _npc_combat.shoots_wanted(person):
				continue
		var schuetze: bool = lookouts != null and lookouts.is_lookout(person)
		var weite: float = (Config.POLICE_DRONE_SNIPER_SIGHT if schuetze else Config.POLICE_DRONE_SIGHT) * reach
		var abstand2 := from.distance_to(person.global_position)
		if abstand2 >= weite:
			continue
		var wert := abstand2 * (0.5 if schuetze else 1.0)
		if wert >= best_wert:
			continue
		# KEIN Kegel (Fixer 2026-10-21): Hier steht nur, wer geschossen hat (has_fired) oder die Streife getroffen hat (Groll) –
		# Schüsse sind laut und werden rundum gehört (vision.gd), auch von Insassen, die gerade aus dem anderen Fenster schauen.
		# Heckenschützen stehen an Fenstern und auf Dächern, also oft formal "im Gebäude". Für sie zählt nur,
		# ob der Strahl freikommt – sonst wären genau die Ziele unsichtbar, für die die Drohne gedacht ist.
		if schuetze:
			if not _freie_bahn(from, person):
				continue
		elif not _sees(from, person):
			continue
		best_wert = wert
		best = person
		best_sniper = schuetze

	if best != null and d.state >= State.LAND:
		# Landen, am Boden, Abheben: kein Wechsel ins Gefecht – das Ziel merken (gelandet schießt, wer drin sitzt, aus der
		# Tür; die Besatzung entscheidet mit ihm, _landed_step), nach dem Abheben übernimmt das Gefecht von selbst.
		if d.target == null:
			d.draw = DRAW_TIME
			d.pause = 0.0
			d.burst = 0.0
		d.target = best
		d.hunt = best
		d.sniper = best_sniper
		d.unseen = 0.0
		d.last_seen = _presence(best) + Vector3.UP * (0.0 if _riding(best) else 1.0)
		if _notoriety != null and best.has_method("set_disguised"):
			_notoriety.police_saw(best)
		return
	if d.state >= State.LAND:
		d.target = null
		return
	if best != null:
		if d.state == State.SCAN:
			_end_scan(d, false)  # Gefecht geht vor
		if d.state != State.ENGAGE:
			d.state = State.ENGAGE
			d.draw = DRAW_TIME
			d.pause = 0.0
			d.burst = 0.0
			_open_fire(d, best)
		d.target = best
		d.hunt = best
		d.sniper = best_sniper
		d.unseen = 0.0
		d.last_seen = _presence(best) + Vector3.UP * (0.0 if _riding(best) else 1.0)
		if _notoriety != null and best.has_method("set_disguised"):
			_notoriety.police_saw(best)
		return
	if d.state != State.ENGAGE:
		return
	d.target = null  # ohne Sicht kein Ziel: wer tief im Gebäude steht, wird nicht geführt
	d.unseen += THINK_INTERVAL
	if d.unseen >= Config.POLICE_DRONE_LOSE_TIME:
		d.hunt = null
		d.sniper = false
		d.state = State.PATROL
		d.altitude = _patrol_alt(d.node.position.x, d.node.position.z)


## Ist diese Figur ein Fall für die Polizei? Die eigenen Leute nie – sonst schösse die Drohne den Wachposten
## auf dem Dach des Polizeireviers ab – und seit dem Bund (Config.ALLIED_FACTIONS) auch die Miliz nicht.
## Ein BEKEHRTER Polizist oder Soldat ist aber nicht mehr "eigene Leute": Er folgt dem Trupp des Spielers und
## kämpft für ihn. Schießt er (nur dann fragt _think überhaupt), gilt er wie jeder andere Schütze – sonst wäre
## der bekehrte Beamte der einzige Gefolgsmann, der unter den Augen der Flugstreife ungestraft feuern darf.
func _feind(person) -> bool:
	if person.get("persuaded_by") != null:
		return true
	var rolle = person.get("role")
	var fraktion: String = Config.FACTION_OF_ROLE.get(String(rolle) if rolle != null else "", "")
	if fraktion == "police":
		return false
	var bund: Array = Config.ALLIED_FACTIONS.get("police", [])
	return not bund.has(fraktion)


## Freie Schussbahn zu einer Figur, OHNE die Innenraum-Regel aus _sees: hier zählt nur die Geometrie.
## Insassen: der Strahl geht auf den Wagen (presence_point), nicht auf den Körper am Boden darunter.
func _freie_bahn(from: Vector3, target) -> bool:
	var to: Vector3
	if _riding(target):
		to = _presence(target) + Vector3.UP * RIDER_AIM_LIFT
	else:
		to = target.global_position + Vector3.UP * target.body_height * 0.6
	var query := PhysicsRayQueryParameters3D.create(from, to, _solid_mask())
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Ist an dieser Stelle Platz für eine Drohne? Kugelabfrage gegen Gebäude – die einzige Prüfung, die beim
## freien Fliegen im Gefecht davor schützt, in einer Wand oder einem Dachaufbau zu stecken.
func _platz_frei(pos: Vector3) -> bool:
	if _body_shape == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _body_shape
	query.transform = Transform3D(Basis.IDENTITY, pos)
	query.collision_mask = _solid_mask()
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Feuereröffnung. Das Ziel ist seit dem Umbau nicht mehr zwangsläufig ein Agent – es kann auch ein
## Heckenschütze oder ein Schütze auf der Straße sein. Gemeldet wird nur, was den Spieler angeht: sein
## eigener Trupp, und Heckenschützen (dass die Polizei sie jagt, ist die Information, die das Gefecht erklärt).
func _open_fire(d: Drone, ziel) -> void:
	if _sfx != null:
		_sfx.play_police_at(d.node.global_position)
	# Eigene HUD-Meldung: notoriety_banner._on_engaged würde für einen Knoten ohne role „STREIFENWAGEN“ schreiben
	if _banner == null or ziel == null:
		return
	var ist_agent: bool = ziel.has_method("set_disguised")
	var ist_schuetze: bool = lookouts != null and lookouts.is_lookout(ziel)
	if not ist_agent and not ist_schuetze:
		return  # Drohne gegen Punk: Stadtleben, keine Schlagzeile
	var now := Time.get_ticks_msec()
	if now - int(_banner_ms.get(ziel, -BANNER_MS * 2)) < BANNER_MS:
		return
	_banner_ms[ziel] = now
	# Multiplayer Stufe 3 (2026-11-18): Agent → nur sein Besitzer (post_for), Heckenschütze = Weltmeldung an alle
	if ist_agent:
		_banner.post_for(ziel, "AIR PATROL OPENS FIRE ON AGENT %d" % ziel.number, Color(1.0, 0.35, 0.25))
	else:
		_banner.post_for(null, "AIR PATROL OPENS FIRE ON SNIPER", Color(0.45, 0.75, 1.0))


func _engage(d: Drone, delta: float) -> void:
	if d.target == null:
		_point_at(d.gun, d.last_seen, d)  # über der letzten Stelle schweben, Waffe dorthin gerichtet
		return
	var target = d.target
	var riding := _riding(target)
	var aim := _aim_at(target)
	d.last_seen = aim
	# Höhe dem Ziel nachführen: vor das Fenster im 5. OG, über die Dachkante. Unter die Streifenflughöhe
	# geht sie nie – dort wäre sie zwischen den Autos.
	# KEINE LUFTVERFOLGUNG (v1): Sitzt das Ziel in einem Fahrzeug, bleibt sie auf der Streifenflughöhe und
	# schießt nur, wenn der Wagen in Reichweite ist. Einem Flugwagen auf 25 m stiege sie sonst hinterher, aus
	# ihrem Straßenkorridor heraus und zwischen die Werbetafeln.
	# GELÄNDE: Unter- und Obergrenze zählen über der Fahrbahn unter der Drohne (ohne Gelände wie früher absolut).
	var boden := Terrain.height_at(d.node.position.x, d.node.position.z)
	if riding:
		d.altitude = boden + Config.POLICE_DRONE_ALTITUDE
	else:
		d.altitude = clampf(aim.y + Config.POLICE_DRONE_TARGET_LIFT,
			boden + Config.POLICE_DRONE_ALTITUDE, boden + Config.POLICE_DRONE_ALTITUDE_MAX)
	_shoot(d, aim, delta)


## Wohin auf ein Ziel geschossen wird: Insassen = der Wagen selbst (Blech treffen, vehicle_control reicht den Schaden
## weiter), Liegende tiefer, sonst Brusthöhe.
func _aim_at(target) -> Vector3:
	if _riding(target):
		return _presence(target)
	return target.global_position + Vector3.UP * (0.4 if target.is_down else 1.0)


## Zielen und Feuern – in der Luft (ENGAGE) und gelandet (LANDED, aus der Tür). Wer schießt, wechselt reihum (_gun_origin):
## Schütze 0 ist in der Luft die Bordwaffe unter dem Bauch (der Look von früher), jeder weitere sitzt an einer Seitentür;
## gelandet schießen alle aus den Türen. Mehr Schützen = mehr Mündungen, dieselbe Feuerrate (_fire_interval). Ohne Besatzung
## an Bord schießt niemand.
func _shoot(d: Drone, aim: Vector3, delta: float) -> void:
	if d.rack != null:
		_shoot_window(d, aim, delta)
		return
	var target = d.target
	var riding := _riding(target)
	_point_at(d.gun, aim, d)
	d.draw -= delta
	if d.draw > 0.0:
		return
	d.gunners = _gunners(d)
	if d.gunners <= 0:
		return
	if d.gunner >= d.gunners:
		d.gunner = 0
	var muzzle: Vector3 = _gun_origin(d, aim)
	var waffe: Dictionary = _stats_hart if d.sniper else _stats
	if d.burst <= 0.0:
		d.pause -= delta
		if d.pause > 0.0:
			return
		d.burst = _rng.randf_range(BURST_TIME.x, BURST_TIME.y)
		# Sie entscheidet selbst: Impulse streuen oder einen Schuss aufladen (weit weg, hartes Ziel, Heckenschütze: eher laden).
		# Ein Ladestoß dauert so lange wie das Laden und endet mit dem Loslassen.
		d.charge_goal = _combat.choose_charge(waffe, muzzle.distance_to(aim), float(waffe["range"]), riding or d.sniper, d.temper)
		if d.charge_goal > 0.0:
			d.burst = d.charge_goal * float(waffe["charge"]["time"])
	d.burst -= delta
	var released: bool = d.burst <= 0.0
	if released:
		d.pause = _rng.randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
	if d.charge_goal > 0.0:
		_charge_step(d, waffe, muzzle, aim, delta, released)
		return
	if d.cooldown > 0.0:
		return
	d.cooldown = _fire_interval(d)
	_fire_pulse(d, waffe, muzzle, aim)


## FENSTERWAFFEN (vehicle_guns.gd): Wer drin sitzt, hält seine Uzi aus SEINEM Fenster. Feuern dürfen nur Läufe im Schwenkbereich,
## ausgerichtet und mit freier Sicht von der eigenen Mündung (d.rack.shooters, höchstens _gunners). Hat keiner freie Sicht,
## schweigt die Streife – Feuerstoß und Abklingzeit laufen dann nicht weiter. Der Takt bleibt einer je Streife (Schaden je
## Sekunde wie früher), die Mündung wandert reihum über die freien Läufe. Kein Laden (die Uzi hat keine Ladung).
func _shoot_window(d: Drone, aim: Vector3, delta: float) -> void:
	d.draw -= delta
	if d.draw > 0.0:
		return
	d.gunners = _gunners(d)
	if d.gunners <= 0:
		return
	var n := d.rack.shooters(d.gunners, _seat_buf)
	if n <= 0:
		return
	var waffe: Dictionary = _window_stats_hart if d.sniper else _window_stats
	if d.burst <= 0.0:
		d.pause -= delta
		if d.pause > 0.0:
			return
		d.burst = _rng.randf_range(BURST_TIME.x, BURST_TIME.y)
	d.burst -= delta
	if d.burst <= 0.0:
		d.pause = _rng.randf_range(BURST_PAUSE.x, BURST_PAUSE.y)
	if d.cooldown > 0.0:
		return
	d.cooldown = _fire_interval(d)
	d.gunner = (d.gunner + 1) % n
	var muzzle: Vector3 = d.rack.muzzle(_seat_buf[d.gunner])
	if not muzzle.is_finite():
		return
	_fire_pulse(d, waffe, muzzle, aim, false)
	_stat("window_shots")


## Abstand zweier Impulse: immer der der Bordwaffe – weitere Schützen wechseln sich nur ab (Mündung reihum, _gun_origin).
## Feinschliff 2026-10-21 (Messung: jeder Schuss kostet 0,8 ms, Fensterfeuer vervielfachte die Folge mit der Schützenzahl):
## gleicher Look aus mehreren Türen, aber die Feuerfolge einer Streife bleibt die alte (PoliceLanding.DOOR_RATE wirkt nicht mehr).
func _fire_interval(d: Drone) -> float:
	if d.rack != null:
		return float(_window_stats["interval"])   # Fensterwaffen: Uzi-Takt (Schaden je Kugel entsprechend kleiner)
	return float(_stats["interval"])


## Ein Impuls (normal oder aufgeladen: waffe ist dann die skalierte Kopie, combat.scaled_shot) bzw. eine Kugel (Fensterwaffe,
## waffe kind "bullet": combat._bullet). advance = false: der Fensterweg hat den Schützen schon gewählt.
func _fire_pulse(d: Drone, waffe: Dictionary, muzzle: Vector3, aim: Vector3, advance := true) -> void:
	if advance:
		d.gunner = (d.gunner + 1) % maxi(d.gunners, 1)   # nächster Schütze reihum
	# BUND: kein Impuls durch einen Polizisten oder Soldaten hindurch (npc_combat.bloc_in_line, EIN Strahl je Schuss)
	if _npc_combat != null and _npc_combat.has_method("bloc_in_line") and bool(_npc_combat.bloc_in_line(d.node, muzzle, aim, d.target)):
		return
	var error := muzzle.distance_to(aim) * AIM_ERROR
	var hit_at := aim + Vector3(_rng.randf_range(-error, error), 0.0, _rng.randf_range(-error, error))
	if String(waffe.get("kind", "laser")) == "bullet":
		_combat._bullet(d.node, waffe, muzzle, hit_at)
	else:
		_combat._laser(d.node, waffe, muzzle, hit_at)
	_combat._play(waffe.get("sounds", []), muzzle)
	if d.alarm <= 0.0:
		d.alarm = 0.5
		_combat._alarm(muzzle, CombatScript.PANIC_RADIUS)  # Passanten fliehen


## Ladestoß: laden (Leuchtkugel an der Mündung, Ladeton – der Spieler sieht und hört es kommen), beim Loslassen EIN dicker
## Impuls. Fiel das Ziel oder die Abklingzeit dazwischen, verfällt die Ladung (_charge_end).
func _charge_step(d: Drone, waffe: Dictionary, muzzle: Vector3, aim: Vector3, delta: float, release: bool) -> void:
	if d.chargegun == null:
		d.chargegun = CombatScript.Gun.new()
	var gun = d.chargegun
	if not release:
		if not gun.charging:
			gun.charging = true
			gun.charge = 0.0
			gun.charged_played = false
		gun.charge = minf(gun.charge + delta / maxf(float(waffe["charge"]["time"]), 0.1), 1.0)
		_combat._charge_feedback(gun, waffe, muzzle)
		return
	var level: float = gun.charge if gun.charging else 0.0
	var fire: bool = gun.charging and d.cooldown <= 0.0
	_charge_end(d)
	if not fire:
		return
	d.cooldown = float(_stats["interval"])
	_fire_pulse(d, _combat.scaled_shot(waffe, level), muzzle, aim)


## Ladung und Leuchtkugel der Drohne weg (Ziel verloren, abgestürzt, Stadt abgebaut).
func _charge_end(d: Drone) -> void:
	d.charge_goal = 0.0
	if d.chargegun != null:
		_combat._charge_cancel(d.chargegun)


## Gefechtsbewegung: Kurs, auf dem die Drohne an ihrem Ziel vorbeizieht. Sie bleibt dabei in ihrem
## Straßenkorridor (über den Häusern darf sie nicht fliegen), pendelt zwischen +-ORBIT_RADIUS um die Höhe des
## Ziels und schwenkt dabei leicht seitlich aus – aus der Luft sieht das aus, als umkreise sie es.
func _orbit_step(d: Drone) -> Vector3:
	var axis := Vector3(float(d.step.x), 0.0, float(d.step.y))
	if d.route != null:
		# Freie Karte: Achse = Richtung der gezeichneten Straße, auf der sie zuletzt flog (kein Rasterschritt)
		var along: Vector2 = d.route.axis
		axis = Vector3(along.x, 0.0, along.y)
	if axis.length_squared() < 0.01:
		axis = Vector3(d.heading.x, 0.0, d.heading.z)
	if axis.length_squared() < 0.01:
		return Vector3.ZERO
	axis = axis.normalized()
	var to_target := Vector3(d.node.position.x - d.last_seen.x, 0.0, d.node.position.z - d.last_seen.z)
	# ZU WEIT WEG? Dann wird nicht umkreist, sondern angeflogen. Ohne das wartete die Drohne darauf, dass ihr
	# Ziel zufällig in Schussweite gerät – genau das Zusehen, das sie nicht mehr tun soll.
	if to_target.length() > Config.POLICE_DRONE_RANGE * APPROACH_SLACK:
		return (-to_target).normalized()
	# Am Umkehrpunkt (oder wenn sie noch weit weg ist und sich entfernt) die Richtung wechseln
	if to_target.dot(axis) * d.orbit_dir > Config.POLICE_DRONE_ORBIT_RADIUS:
		d.orbit_dir = -d.orbit_dir
	var sway := sin(_time * 0.6 + d.phase) * Config.POLICE_DRONE_ORBIT_SWAY
	return (axis * d.orbit_dir).rotated(Vector3.UP, sway).normalized()


## Pivot (Scannerkopf, Waffenpod) auf einen Punkt richten. Der Up-Vektor ist die WAAGERECHTE Flugrichtung,
## niemals Vector3.UP – sonst meldet Godot bei einem Ziel direkt unter der Drohne „Up vector and direction
## are aligned“ und die Drehung wird unbrauchbar.
func _point_at(pivot: Node3D, aim: Vector3, d: Drone) -> void:
	var from: Vector3 = pivot.global_position
	var to_target := aim - from
	if Vector2(to_target.x, to_target.z).length() < 0.4 or to_target.length() < 0.05:
		pivot.rotation = Vector3(-PI * 0.5, 0.0, 0.0)  # senkrecht nach unten
		return
	var up: Vector3 = -d.node.global_transform.basis.z
	if absf(to_target.normalized().dot(up.normalized())) > 0.98:
		up = Vector3.UP
	pivot.look_at(aim, up)


# ==============================================================================
#  TREFFER UND ABSTURZ
# ==============================================================================

## Trefferprüfung für combat.gd: aufrechter Zylinder um die Rumpfmitte.
## Schießt eine Drohne selbst, werden ALLE Drohnen übersprungen – die Mündung liegt im eigenen Zylinder.
func trace(from: Vector3, dir: Vector3, max_dist: float, shooter) -> Dictionary:
	if drones.is_empty() or (shooter != null and shooter is Node and _is_drone_node(shooter)):
		return {}
	var best := {}
	var best_entry := max_dist
	for d in drones:
		if d.state == State.CRASH or d.asleep or not d.node.visible:
			continue
		var center: Vector3 = d.node.global_position
		var t := (center - from).dot(dir)
		if t <= 0.0:
			continue
		var closest := from + dir * t
		var side := Vector2(closest.x - center.x, closest.z - center.z).length()
		if side > HIT_RADIUS or absf(closest.y - center.y) > HIT_HEIGHT * 0.5:
			continue
		var entry := maxf(0.0, t - sqrt(HIT_RADIUS * HIT_RADIUS - side * side))
		if entry >= best_entry:
			continue
		best_entry = entry
		best = {"distance": entry, "point": from + dir * entry, "drone": d}
	return best


## SCHWARZES LOCH (black_holes._pull_drones; Nutzer 2026-10-05: „Polizeidrohnen werden im Loch zerstört“): Sog als
## Geschwindigkeit (Summe aller Löcher, mit Höhenanteil zur Mitte hin), je Physikschritt neu gesetzt; _fly mischt ihn
## ein. Zerstört werden sie im Kern über damage() – mit Absturz, Explosion und Wrack wie beim Abschuss.
func gravity_pull(d, velocity: Vector3) -> void:
	var drone := d as Drone
	if drone == null or drone.state == State.CRASH or not is_instance_valid(drone.node):
		return
	drone.pull_vel = velocity
	drone.pull_time = 0.15


## WEGSTOSSEN (Repulsor Rifle, combat._shove; Nutzer 2026-10-07: „auch drohnen und fliegende autos wegschieben“): Die Drohne
## bekommt einen waagerechten Schub von speed m/s, treibt davon ab (_shoved_to), bremst mit SHOVE_FRICTION und fliegt danach
## wieder auf ihre Spur zurück. Wer sie stößt, ist für sie ein Angreifer (Groll wie bei einem Treffer, ohne Schaden und ohne
## Fahndungsmeldung – der Stoß verletzt niemanden; erst der Aufprall auf etwas tut es, shove_collisions.gd). Nicht möglich:
## abgestürzt oder weit weg schlafend. true, wenn sie sich jetzt bewegt.
func shove(d, dir: Vector3, speed: float, shooter = null) -> bool:
	var drone := d as Drone
	if drone == null or drone.state == State.CRASH or drone.asleep or not is_instance_valid(drone.node):
		return false
	if drone.state >= State.LAND:
		return false   # beim Landen, am Boden, beim Abheben: der Stoß bleibt wirkungslos (Bauplan P2)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return false
	drone.shove_vel = flat.normalized() * speed
	drone.shove_time = speed / SHOVE_FRICTION + 0.3
	var agent = _responsible(shooter)
	if agent != null:
		drone.provoked[agent] = PROVOKE_TIME
		drone.think = 0.0
	return true


## Der Stoß in der Luft (Schubvektor in Weltkoordinaten, m/s) – für den Aufprall auf andere (shove_collisions.gd).
func shove_velocity(d) -> Vector3:
	var drone := d as Drone
	return drone.shove_vel if drone != null and drone.shove_time > 0.0 else Vector3.ZERO


## Aufprall: nur der Anteil keep (0..1) des Schubs bleibt.
func shove_cut(d, keep: float) -> void:
	var drone := d as Drone
	if drone != null:
		drone.shove_vel *= clampf(keep, 0.0, 1.0)


## Ein Schritt des Schubs: die neue Stelle um den Schub verschieben, abbremsen. Steht ein Gebäude voraus (Strahl über die
## Rumpfweite), ist der Schub zu Ende – die Drohne bleibt davor stehen, statt durch die Wand zu gleiten.
func _shoved_to(d: Drone, from: Vector3, next: Vector3, delta: float) -> Vector3:
	d.shove_time -= delta
	var speed := d.shove_vel.length()
	if speed < 0.4 or d.shove_time <= 0.0:
		d.shove_vel = Vector3.ZERO
		d.shove_time = 0.0
		return next
	var dir := d.shove_vel / speed
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * (HIT_RADIUS + 0.5 + speed * delta), _solid_mask())
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		d.shove_vel = Vector3.ZERO
		d.shove_time = 0.0
		return next
	d.shove_vel = dir * maxf(speed - SHOVE_FRICTION * delta, 0.0)
	d.speed = lerpf(d.speed, 0.0, minf(1.0, 2.0 * delta))   # die eigene Fahrt kommt gegen den Stoß nicht an
	return next + dir * speed * delta


## Mauszielhilfe: Drohne nahe am Strahl (sonst trifft man sie nie, weil der Rechtsklick den Bodenpunkt nimmt).
func pick(from: Vector3, dir: Vector3, max_offset: float):
	var best = null
	var best_offset := max_offset
	for d in drones:
		if d.state == State.CRASH or d.asleep or not d.node.visible:
			continue
		var center: Vector3 = d.node.global_position
		var t := (center - from).dot(dir)
		if t <= 0.0:
			continue
		var offset := (from + dir * t).distance_to(center)
		if offset < best_offset:
			best_offset = offset
			best = d
	return best


func aim_point(d) -> Vector3:
	return (d as Drone).node.global_position


func alive(d) -> bool:
	return d != null and d is Drone and drones.has(d) and is_instance_valid((d as Drone).node) \
		and (d as Drone).state != State.CRASH


## Treffer auf eine Drohne. Der Angreifer wird auf den verantwortlichen Agenten aufgelöst; alle Drohnen in
## Funkreichweite gehen auf ihn los.
func damage(d, amount: float, point: Vector3, _dir: Vector3, shooter) -> void:
	var drone := d as Drone
	if drone == null or drone.state == State.CRASH or not is_instance_valid(drone.node):
		return
	drone.health -= amount
	var now := Time.get_ticks_msec()
	if now - drone.hit_ms >= HIT_EFFECT_MS:
		drone.hit_ms = now
		Fx.sparks(self, point, Color(0.6, 0.85, 1.0), 5, 4.0)
	var agent = _responsible(shooter)
	if agent != null:
		drone.provoked[agent] = PROVOKE_TIME
		drone.think = 0.0
		for other in drones:
			if other != drone and not other.asleep and other.state != State.CRASH \
					and _flat(drone.node.global_position, other.node.global_position) < RADIO_RANGE:
				other.provoked[agent] = PROVOKE_TIME
				other.think = 0.0
		if _notoriety != null:
			_notoriety.police_saw(agent)
			if now - drone.report_ms > REPORT_MS:
				drone.report_ms = now
				_notoriety.report(agent, EVENT_DRONE_HIT, drone.node.global_position, false, false)   # laut: rundum, kein Sichtkegel
	# PASSANT ALS SCHÜTZE (seit sich NPC gegen Drohnen wehren, npc_combat._machine_attacked): Er wird bekämpft wie ein
	# Agent, der sie beschossen hat – Groll und Funkspruch an die Drohnen in RADIO_RANGE, damit sie an ihm dranbleibt,
	# auch wenn sein letzter Schuss länger als POLICE_SHOOTER_MEMORY_MS her ist oder er zu einer Mission gehört. Keine
	# Fahndung (die gilt nur Agenten). Neu gedacht wird nur bei einem NEUEN Groll – unter Dauerfeuer (Lanze, Flamme:
	# ein Treffer je Bild) liefe _think sonst in jedem Bild über die ganze Menge.
	# Nur GEZIELTE Treffer (Vorbild npc_combat._on_car_damaged): Er muss diese Drohne im Visier haben oder ihr grollen.
	# Querschläger und Splitter von Punks oder Missionswachen, die auf einen Gesuchten unter der Drohne schießen, bleiben
	# wie vorher – dort entscheiden has_fired, mission_team und shoots_wanted in _think.
	var npc = null
	if agent == null and _npc_shooter(shooter) and _npc_combat != null and _npc_combat.hunts(shooter, drone.node):
		npc = shooter
		if not drone.provoked.has(npc):
			drone.think = 0.0
		drone.provoked[npc] = PROVOKE_TIME
		for other in drones:
			if other != drone and not other.asleep and other.state != State.CRASH \
					and _flat(drone.node.global_position, other.node.global_position) < RADIO_RANGE:
				if not other.provoked.has(npc):
					other.think = 0.0
				other.provoked[npc] = PROVOKE_TIME
	if drone.health <= 0.0:
		_start_crash(drone, agent, npc)
		return
	# FENSTERTREFFER (Wunsch 2, wie Bodenwagen über traffic.car_damaged): Wer gerade aus Tür/Bordwaffe schießt, ist treffbar –
	# police_crews.window_hit würfelt (Chance je Schütze, höchstens einer je 4 s) und lässt ihn tot herausfallen.
	if (agent != null or npc != null) and (drone.state == State.ENGAGE or drone.state == State.LANDED) and drone.target != null:
		_crews_call(drone, "window_hit", [drone, agent if agent != null else npc])
	# Getroffen beim Landen oder am Boden: Die Besatzung entscheidet sofort neu (_landed_step, _hit_while_landing)
	if drone.state >= State.LAND:
		drone.decide_t = 0.0
		var attacker = agent if agent != null else npc
		if drone.state == State.LANDED and drone.landing != null and attacker != null:
			drone.landing.hit = true
			if drone.hunt == null:
				drone.hunt = attacker
		elif drone.state == State.LAND and attacker != null:
			_hit_while_landing(drone, attacker)


func _start_crash(d: Drone, agent, npc = null) -> void:
	if d.state == State.SCAN:
		_end_scan(d, false)
	# Fensterläufe weg (der Rumpf wird gleich zum Wrack – sonst hingen die Ersatzläufe daran), Arme der Insassen los
	if d.rack != null:
		d.rack.free_all()
		d.rack = null
	# Am Boden (gelandet oder kurz vor dem Aufsetzen) gibt es keinen Sturz: Er explodiert sofort, wer drin sitzt, stirbt
	# (_crash: kill_inside), wer draußen ist, überlebt. Ein Landeauftrag der Zentrale, der noch nicht unten war, ist verloren.
	var on_ground: bool = d.state == State.LANDED \
		or (d.state >= State.LAND and d.node.position.y - _boden_unter(d.node.position) < 1.2)
	var pending: bool = not d.land_job.is_empty() and not bool(d.land_job.get("own", false))
	var landing_now: bool = d.state == State.LAND and d.landing != null and not bool(d.landing.job.get("own", false))
	if pending or landing_now:
		landing_failed.emit(d)
	_lane_block_off(d)
	_set_landed_look(d, false)
	d.land_job = {}
	d.landing = null
	d.culprit_npc = npc
	d.state = State.CRASH
	d.target = null
	d.hunt = null
	d.culprit = agent
	d.fall = 0.0
	d.asleep = false
	d.node.visible = true
	for lamp in d.blinkers:
		if is_instance_valid(lamp):
			lamp.visible = false
	if d.beacon != null and is_instance_valid(d.beacon):
		d.beacon.visible = false   # abgeschossen: das Blaulicht erlischt mit der Elektronik
	if d.rotor != null and is_instance_valid(d.rotor):
		d.rotor.stop()             # die Turbinen sind hin – ab hier hört man nur noch den Sturz
	# Der Antrieb stirbt langsam, stottert und blitzt (engine_failure.gd, rechnet das Sinken in _crash). Er hängt am
	# Drohnenknoten, dessen Ursprung die Wagenmitte ist, und verschwindet beim Aufschlag mit ihm.
	if not on_ground:
		var failure = EngineFailure.new()
		failure.mid = 0.0
		d.node.add_child(failure)
		_play_fall(d)
	Fx.smoke_plume(d.node, Vector3.ZERO, 0.6)  # an die Drohne, nicht an den Verwalter: sonst qualmt es dort für immer
	if agent != null and _notoriety != null:
		_notoriety.police_saw(agent)
		_notoriety.report(agent, EVENT_DRONE_DOWNED, d.node.global_position, false, false)   # laut: rundum, kein Sichtkegel
	if agent != null and _banner != null:
		_banner.post_for(agent, "PATROL CAR SHOT DOWN – AGENT %d" % agent.number, Notoriety.stage_color(2))   # Stufe 3: Besitzer
	# Polizisten in der Nähe gehen auf den Schützen los (Vorbild npc_combat._on_car_damaged)
	# Hat ein PASSANT sie heruntergeholt (npc), gehen sie ebenso auf ihn los.
	var schuldig = agent if agent != null else (npc if npc != null and is_instance_valid(npc) and not npc.is_dead else null)
	if schuldig != null and _npc_combat != null:
		for person in _crowd.awake:
			if person.role == Config.ROLE_POLICE and not person.is_dead and person.persuaded_by == null \
					and _flat(person.global_position, d.node.global_position) < HELP_RANGE:
				_npc_combat.provoke(person, schuldig)


func _crash(d: Drone, delta: float) -> void:
	if not is_instance_valid(d.node):
		drones.erase(d)
		if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): DRONE_GONE (Knoten weg)
			net_bus.call("drone_gone", d.net_id, 0)
		return
	var node := d.node
	var failure = node.get_node_or_null(EngineFailure.NODE_NAME)
	if failure != null:
		node.position.y -= failure.fall_step(delta)   # sterbender Antrieb: stotternd, höchstens 9 m/s
		d.fall = failure.fall
	else:
		d.fall += GRAVITY * delta
		node.position.y -= d.fall * delta
	node.position += d.heading * d.speed * 0.4 * delta
	node.rotation.y += 2.5 * delta  # langsames Trudeln
	node.rotation.z = lerpf(node.rotation.z, 1.2, 3.0 * delta)
	d.spark_time -= delta
	if d.spark_time <= 0.0:
		d.spark_time = 0.12
		Fx.sparks(self, node.global_position, Color(1.0, 0.6, 0.2), 4, 3.0)
	# Worauf schlägt sie auf? Seit dem freien Flug kann das ein Dach sein. Die Drohne treibt beim Trudeln
	# noch seitlich, also wird die Höhe je Frame neu bestimmt – ein Abschuss dauert gut zwei Sekunden, und
	# es stürzen selten mehrere gleichzeitig, der Strahl kostet also nichts.
	d.boden = _boden_unter(node.position)
	# BODY_HALF (0,49 × K): Der Knotenursprung ist die WAGENMITTE, und die liegt so weit über den Schwebe-Pads (SW-Streifenwagen).
	# Mit zu wenig steckte das Wrack im Asphalt, wenn die zweite Explosion auslöst.
	if node.position.y > d.boden + PoliceLanding.BODY_HALF:
		return
	var ground := Vector3(node.position.x, d.boden + PoliceLanding.BODY_HALF, node.position.z)
	# BESATZUNG: Wer drin sitzt, stirbt – VOR der Explosion, genau einmal (sonst wirft die Druckwelle lebende Körper um, die
	# danach wieder aufstehen; traffic.gd:773-775). PoliceCrews macht die Körper an der Aufschlagstelle sichtbar und tötet
	# sie, und meldet die Toten der Fahndung (CREW_DEATH_EVENT). Wer draußen ist, überlebt.
	if not d.crew_killed:
		d.crew_killed = true
		var schuldig = d.culprit
		if schuldig == null and d.culprit_npc != null and is_instance_valid(d.culprit_npc):
			schuldig = d.culprit_npc
		_stat("kill_inside")
		_crews_call(d, "kill_inside", [d, ground, schuldig])
	# Fx.explosion mit quality 0 (sparsam), Flächenschaden auch auf eigene Agenten: nicht darunter stehen
	_combat._explode(ground, Config.DRONE_WRECK_BLAST, Config.DRONE_WRECK_DAMAGE, d.culprit, true, 0)
	# WRACK. Der Rumpf ("Hull", der Streifenwagen aus vehicle_builder) bleibt als ausgebranntes Wrack liegen –
	# dieselbe Übergabe wie beim Flugwagen (traffic.car_wrecked -> destruction._on_car_wrecked): verkohlt,
	# Lichter aus, brennt, hüpft beim Aufschlag, blockiert den Verkehr, wird vom Müllwagen abgeholt oder
	# versinkt nach WRECK_TIME. Vorher wurde der ganze Knoten hier sofort gelöscht – es gab nie ein Wrack,
	# nur Feuer auf leerem Asphalt. Der Rumpf-Ursprung liegt an der Unterkante wie beim Wagen am Boden.
	# "wreck_floor": Dach oder Straße – der Wrack-Bodenstrahl fragt nur LAYER_GROUND (destruction._wreck_ground).
	var hull := node.get_node_or_null("Hull") as Node3D
	var destruction = _combat.get("destruction") if _combat != null else null
	if hull != null and destruction != null and destruction.has_method("_on_car_wrecked"):
		hull.reparent(self, true)
		var yaw: float = hull.rotation.y
		hull.rotation = Vector3(randf_range(-0.25, 0.25), yaw, randf_range(-0.35, 0.35))  # liegt, steht nicht auf der Kante
		hull.set_meta("wreck_floor", d.boden)
		destruction._on_car_wrecked(hull)
	else:
		# Kein Zerstörungs-Verwalter (Testkopie): wenigstens Feuer und Rauch am Ort, wie früher
		Fx.fire(self, ground, Config.DRONE_WRECK_FIRE, Config.DRONE_WRECK_FIRE_TIME, true)
		Fx.smoke_plume(self, ground, 1.0, Color(0.08, 0.07, 0.07), false)
	drones.erase(d)
	if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): DRONE_GONE abgestürzt (Explosion kam schon als EXPLODE)
		net_bus.call("drone_gone", d.net_id, 1)
	_by_node.erase(node)
	node.queue_free()
	_crews_call(d, "forget", [d])   # Fahrzeug weg: wer draußen ist, wird Waise (P1)
	_respawns.append(_rng.randf_range(Config.POLICE_DRONE_RESPAWN.x, Config.POLICE_DRONE_RESPAWN.y))


## Ersatzdrohne: nur an einer Kreuzung, die niemand im Blick hat (Kamera und Agenten mindestens 70 m weg).
func _respawn() -> bool:
	if _net != null:
		return _respawn_net()
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _rule_cells():
		if _junction_ok(cell.x, cell.y):
			cells.append(cell)
	if cells.is_empty():
		return false
	for attempt in 30:
		var cell: Vector2i = cells[_rng.randi() % cells.size()]
		var pos := _junction(cell.x, cell.y)
		var free := true
		if _camera_rig != null and _flat(pos, Vector3(_camera_rig.position.x, 0.0, _camera_rig.position.z)) < 70.0:
			free = false
		# ZIELFERNROHR (2026-11-25), Vertrag §6: auch nicht im Bild der Spielkamera – das Fernrohr sieht 400 m weit (gilt überall gleich)
		if free and _in_camera_view(pos):
			free = false
		# Multiplayer Stufe 0 (2026-11-17): auch nicht im Blick einer Zusatzsicht; Agenten aller Trupps
		if Views.extra_count() > 0 and Views.extra_pivot_dist(pos) < 70.0:
			free = false
		for agent in Squads.all_agents():
			if agent.is_alive() and _flat(pos, agent.global_position) < 70.0:
				free = false
				break
		if free:
			_add_drone(cell)
			return true
	return false


# ==============================================================================
#  FREIE KARTE: FLUGNETZ ÜBER DEN GEZEICHNETEN STRASSEN (freeform_flight_net.gd)
# ==============================================================================

## Läuft eine freie Karte? Einmal gefragt – die Register setzt FreeformBuilder beim Stadtbau, lange vor der Streife.
func _is_free_map() -> bool:
	if _free_map < 0:
		_free_map = 1 if FreeformRuntime.is_freeform() else 0
	return _free_map == 1


## Flugnetz aus der Geometrie der laufenden Karte. Bleibt null, wenn die Datei fehlt oder keine Straße befliegbar ist.
func _build_net() -> void:
	var script: Script = FreeformRuntime.script_of(FLIGHT_NET_PATH)
	var geo = FreeformRuntime.road_geometry()
	if script == null or geo == null:
		push_warning("Flugstreife: kein Flugnetz für die freie Karte (%s)" % [
			"Datei fehlt" if script == null else "keine Straßengeometrie"])
		return
	_net = script.build(geo, Config.POLICE_DRONE_LANE_OFFSET)


## Einmal, sobald der Physikraum antwortet: das Netz in Flughöhe abtasten, dann die angeforderten Streifen einsetzen.
func _probe_net() -> void:
	if _net == null:
		_probed = true   # freie Karte ohne Streife (Polizei aus, keine Straße): nichts abzutasten
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	if not _net.physics_ready(space) and _probe_wait < 90:
		_probe_wait += 1
		return   # die Bodenkörper stehen noch nicht im Raum: im nächsten Bild nochmal
	_probed = true
	var result: Dictionary = _net.probe(space, _solid_mask(), PROBE_SIDE, PROBE_LIFT)
	print("Drohnen-Flugnetz (freie Karte) abgetastet: %d Striche, %d in Flughöhe versperrt, %d Wendeschleifen, %.2f km befliegbar, %d Strahlen in %.1f ms" % [
		int(result["edges"]), int(result["blocked"]), int(result["loops"]), float(result["km"]), int(result["rays"]),
		float(result["ms"])])
	if _pending_spawn > 0:
		var count := _pending_spawn
		_pending_spawn = 0
		_spawn_net(count)


## Streifen einsetzen: so viele, wie die Netzlänge trägt (höchstens count). Die erste nahe beim Trupp.
func _spawn_net(count: int) -> void:
	_rng.seed = LifeSeed.mix(["police_drones", SEED_OFFSET])   # Saat des Stadtlebens (life_seed.gd)
	_crew_rng.seed = LifeSeed.mix([CREW_SALT, SEED_OFFSET])
	var wanted: int = _net.drone_count(count)
	var near := Vector2.ZERO
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps (der erste Lebende wie bisher)
		if agent.is_alive():
			near = Vector2(agent.global_position.x, agent.global_position.z)
			break
	var spots: Array = _net.spawn_spots(wanted, near, _rng)
	var k := 0   # Multiplayer Stufe 0 (2026-11-17): Index dieser Schleife = Aufbau-ID KIND_DRONE (freie Karte; Raster: spawn)
	for spot: Dictionary in spots:
		_add_drone_net(spot, NetIds.build_id(NetIds.KIND_DRONE, k))
		k += 1
	print("Flugstreife (freie Karte): %d Streifen auf %.2f km Flugnetz" % [spots.size(), float(_net.length_km())])


## Eine Streife auf dem Netz: dieselben Würfe wie _add_drone, nur Lage und Kurs kommen aus dem Einsetzpunkt.
## net_id: Aufbau-ID der _spawn_net-Schleife; 0 = Spiel-ID (Ersatz, Mission) – Multiplayer Stufe 0 (2026-11-17)
func _add_drone_net(spot: Dictionary, net_id := 0) -> Drone:
	var d := Drone.new()
	d.phase = _rng.randf() * TAU
	d.cruise = _rng.randf_range(Config.POLICE_DRONE_SPEED.x, Config.POLICE_DRONE_SPEED.y)
	d.speed = d.cruise
	d.health = Config.POLICE_DRONE_HEALTH
	d.think = _rng.randf() * THINK_INTERVAL
	d.scan_tick = _rng.randf() * SCAN_TICK
	d.scan_pause = _rng.randf_range(0.0, 3.0)
	d.rest = _rng.randf() * REST_TICK
	_build_model(d)
	d.route = _net.start(int(spot["lane"]), float(spot["s"]))
	var p: Vector2 = spot["point"]
	var dir: Vector2 = spot["dir"]
	d.heading = Vector3(dir.x, 0.0, dir.y).normalized()
	var start := Vector3(p.x, _patrol_alt(p.x, p.y), p.y)
	d.node.position = start
	d.altitude = start.y
	d.flughoehe = start.y
	d.yaw = atan2(-d.heading.x, -d.heading.z)
	d.node.rotation.y = d.yaw
	d.waypoint = start + d.heading * 6.0
	d.crew = _roll_crew()
	drones.append(d)
	_by_node[d.node] = d
	NetIds.assign(d, net_id)   # Multiplayer Stufe 0 (2026-11-17): kein Zufallszug
	if net_bus != null and net_id == 0:   # Multiplayer Stufe 3b (2026-11-18): DRONE_SPAWN nur für Spiel-IDs (Flags 1 = freie Karte)
		net_bus.call("drone_spawn", d, d.node.global_position, d.node.rotation.y, d.crew, 1)
	return d


## Tatort-Alarm auf der freien Karte: Ziel aufs Netz legen (Dijkstra), die Streifen im Umkreis bekommen es an ihre
## Route. Direkt fliegen sie, sobald _steer_net freie Luft findet. Filter wie divert_to im Raster.
func _divert_net(pos: Vector3, reach: float) -> int:
	var plan: Dictionary = _net.plan_goal(Vector2(pos.x, pos.z))
	if plan.is_empty():
		return 0
	var count := 0
	for d in drones:
		if not is_instance_valid(d.node) or not _divertable(d) or d.route == null:
			continue
		if Vector2(d.node.global_position.x - pos.x, d.node.global_position.z - pos.z).length() > reach:
			continue
		_net.set_goal(d.route, plan)
		d.alert_time = ALERT_TIME
		count += 1
	return count


## Je Bild vor dem Lenken: Einsatzstand an die Route, Luftprüfung für den Direktflug, Lenkpunkt holen.
func _steer_net(d: Drone, delta: float) -> void:
	var r = d.route
	r.alert = d.alert_time > 0.0
	if r.alert and int(r.mode) == 0 and int(r.goal_edge) >= 0 and not bool(r.reached) and not d.asleep:
		r.check = float(r.check) - delta
		if float(r.check) <= 0.0:
			r.check = DIRECT_CHECK
			var goal: Vector2 = r.goal
			if Vector2(d.node.position.x - goal.x, d.node.position.z - goal.y).length() > DIRECT_MIN:
				var to := Vector3(goal.x, _patrol_alt(goal.x, goal.y), goal.y)
				if _luft_frei(d.node.position, to):
					_net.go_direct(r, goal, int(r.goal_lane), float(r.goal_s), 0.0, true)
	_net.steer(r, d.node.position, d.heading, _rng)
	var t: Vector2 = r.target
	d.waypoint = Vector3(t.x, d.node.position.y, t.y)


## Kommt eine Streife auf gerader Linie von from nach to, ohne ein Haus (oder Gelände) zu streifen? Eine Kugelbahn mit
## dem Freiraum-Radius (POLICE_DRONE_BODY_RADIUS) – dieselbe Kugel, die _platz_frei im Flug Bild für Bild prüft.
func _luft_frei(from: Vector3, to: Vector3) -> bool:
	if _body_shape == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _body_shape
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = to - from
	query.collision_mask = _solid_mask()
	var frac := get_world_3d().direct_space_state.cast_motion(query)
	return frac.size() >= 1 and frac[0] >= 1.0


## Ersatzstreife auf der freien Karte: an einem Netzpunkt, den niemand im Blick hat (wie _respawn: 70 m).
func _respawn_net() -> bool:
	var avoid: Array = []
	if _camera_rig != null:
		avoid.append(Vector2(_camera_rig.position.x, _camera_rig.position.z))
	# Multiplayer Stufe 0 (2026-11-17): die Pivots der Zusatzsichten und die Agenten aller Trupps meiden
	if Views.extra_count() > 0:
		for v in Views.extras():
			avoid.append(Vector2(v.pivot.x, v.pivot.z))
	for agent in Squads.all_agents():
		if agent.is_alive():
			avoid.append(Vector2(agent.global_position.x, agent.global_position.z))
	var spot: Dictionary = _net.respawn_spot(avoid, 70.0, _rng)
	if spot.is_empty():
		return false
	# ZIELFERNROHR (2026-11-25), Vertrag §6: Platz im Bild der Spielkamera (Fernrohr) – nicht hier, der nächste Takt sucht neu
	var p: Vector2 = spot["point"]
	if _in_camera_view(Vector3(p.x, _patrol_alt(p.x, p.y), p.y)):
		return false
	_add_drone_net(spot)
	return true


## ZIELFERNROHR (2026-11-25), Vertrag §6: Läge eine Ersatzstreife an pos (+6 m) im Bild der Spielkamera? Mit dem Fernrohr reicht das Bild
## 400 m weit – die 70-m-Regel um den Pivot allein ließe sie dort sichtbar auftauchen. Ohne Kamera (Testkopie): nein.
func _in_camera_view(pos: Vector3) -> bool:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return false
	var cam: Variant = _camera_rig.get("camera")
	if cam == null or not is_instance_valid(cam) or not (cam is Camera3D) or not (cam as Camera3D).is_inside_tree():
		return false
	return (cam as Camera3D).is_position_in_frustum(pos + Vector3.UP * 6.0)


# ==============================================================================
#  BESATZUNG UND LANDEN – ÖFFENTLICH (Paket P2; Vertrag: pol_design §2)
# ==============================================================================

## Landeauftrag der Zentrale (police_response / PoliceCrews): Die nächste Streife im Umkreis reach, die Leute an Bord hat und
## gerade frei ist (Streife oder Scan – kein Gefecht, kein Absturz, nicht schon am Landen, niemand draußen), fliegt zum Ziel
## und landet dort auf der Fahrbahn. Gibt die Streife zurück (Drone – sie ist der „Wagen“ für alle weiteren Aufrufe) oder
## null. Danach: Signal landed(d) beim Aufsetzen (dann steigen die Beamten aus), landing_failed(d), wenn es keinen Platz gab.
## Raster mit Netzteilen: nur Streifen, deren eigener Teil eine Kreuzung höchstens ALERT_REACH vom Ziel hat; Rangfolge nach
## Rasterweg (Schritte × Blockraster + Weg zur nächsten Kreuzung) statt Luftlinie – reach bleibt die Luftlinien-Grenze.
func request_landing(goal: Vector3, reach: float) -> Object:
	var best: Drone = null
	var best_cost := INF
	for d in drones:
		if not is_instance_valid(d.node) or d.leaving or not d.land_job.is_empty():
			continue
		if d.state != State.PATROL and d.state != State.SCAN:
			continue
		var dist := _flat(d.node.global_position, goal)
		if dist > reach:
			continue
		var cost := dist
		if _net == null and not _comp.is_empty():
			var alert := _alert_for(d, goal)
			if alert == NO_CELL:
				continue   # Alarm läge hinter der Skywalk-Achse: sie käme nie hin
			var home := _home_cell(d)
			var hops: Variant = _field_to(alert).get(home)
			if hops == null:
				continue
			cost = float(hops) * Config.BLOCK_SPACING + _flat(d.node.global_position, _junction(home.x, home.y))
		if cost >= best_cost:
			continue
		if _crew_count(d, "crew_inside") <= 0 or _crew_count(d, "crew_out") > 0:
			continue
		best = d
		best_cost = cost
	if best == null or not _send_to_land(best, goal):
		return null
	_stat("requested")
	return best


## Abheben (P1/P4, sobald ready_to_leave): Gelandet -> hebt ab, sobald niemand mehr draußen ist; im Landeanflug -> bricht ab;
## Auftrag noch unterwegs -> vergessen.
func release_landing(d) -> void:
	var drone := d as Drone
	if drone == null or not drones.has(drone):
		return
	if not drone.land_job.is_empty():
		drone.land_job = {}
		return
	if drone.state == State.LAND:
		_abort_landing(drone)
	elif drone.state == State.LANDED and drone.landing != null:
		drone.landing.release = true
		drone.landing.check = 0.0   # gleich im nächsten Bild prüfen
		# Ist schon niemand mehr draußen (police_response ruft erst bei ready_to_leave), hebt sie SOFORT ab – nicht erst im nächsten
		# eigenen Bild: Wer im selben Bild nachsieht (Integrationstest), fand sie sonst noch am Boden.
		var c = _crews()
		if c == null or (_crew_count(drone, "crew_out") <= 0 				and (not c.has_method("ready_to_leave") or bool(c.call("ready_to_leave", drone)))):
			_start_lift(drone)


## Tür-Rahmen für PoliceCrews.deploy (ohne Sitzzahlen): pos = Bodenpunkt unter der Wagenmitte, basis = nur die Drehung um
## die Hochachse (Nase −Z, rechts +X), hl/hw = halbe Länge/Breite, curb = Seite des Gehwegs (+1 = rechts: gelandet wird in
## der rechten Spur, Nase in Fahrtrichtung), rear = false (keine Hecktür).
func door_frame(d) -> Dictionary:
	var drone := d as Drone
	if drone == null or not is_instance_valid(drone.node):
		return {}
	var pos := drone.node.global_position
	var yaw := drone.node.rotation.y
	var ground := Terrain.height_at(pos.x, pos.z)
	if drone.landing != null and not drone.landing.spot.is_empty():
		ground = drone.landing.ground
		yaw = drone.landing.face
	return {"pos": Vector3(pos.x, ground, pos.z), "basis": Basis(Vector3.UP, yaw),
		"hl": PoliceLanding.HALF_LENGTH, "hw": PoliceLanding.HALF_WIDTH, "curb": 1, "rear": false}


## Missionen (Paket P5): eine Streife an pos einsetzen (Raster: nächste erlaubte Kreuzung, freie Karte: nächster Netzpunkt)
## mit crew Mann (<= 0: würfeln). Angemeldet wird sie bei PoliceCrews mit dieser Zahl. null, wenn es keinen Platz gibt.
func spawn_at(pos: Vector3, crew: int) -> Object:
	var d: Drone = null
	if _is_free_map():
		if _net == null:
			_build_net()
		if _net == null:
			return null
		var near: Dictionary = _net.nearest(Vector2(pos.x, pos.z), Vector2.ZERO, INF)
		if near.is_empty():
			return null
		var lane := int(near["lane"])
		var s := float(near["s"])
		d = _add_drone_net({"lane": lane, "s": s, "point": near["point"], "dir": _net.lane_dir(lane, s)})
	else:
		d = _add_drone(_nearest_allowed(_cell_at(pos)))
	if crew > 0:
		d.crew = clampi(crew, 1, 8)
	return d


## Der Landeauftrag dieser Streife (unterwegs oder gerade beim Landen/am Boden), {} ohne. own = true: Die Besatzung landet
## SELBST für ein Gefecht (mode "fight") – dann ruft police_drones deploy selbst; die Zentrale (P1/P4) deployt nur ihre
## eigenen Aufträge (own = false, mode "scene").
func landing_job(d) -> Dictionary:
	var drone := d as Drone
	if drone == null:
		return {}
	if drone.landing != null:
		return drone.landing.job
	return drone.land_job


## Steht diese Streife gerade auf der Straße?
func is_landed(d) -> bool:
	var drone := d as Drone
	return drone != null and drone.state == State.LANDED


# ==============================================================================
#  BESATZUNG (PoliceCrews nur dynamisch – fehlt der Knoten, läuft alles wie vor dem Umbau)
# ==============================================================================

## PoliceCrews: das Feld crews (Integration) oder der Knoten „PoliceCrews“ neben diesem (main.gd). Gesucht wird höchstens
## einmal je Sekunde. SW2_CREWS=0: nie.
func _crews():
	if not crews_enabled:
		return null
	if crews != null:
		if is_instance_valid(crews):
			return crews
		crews = null
	if _crews_seek > 0.0:
		return null
	_crews_seek = 1.0
	var parent := get_parent()
	if parent == null:
		return null
	var node: Node = parent.get_node_or_null("PoliceCrews")
	if node == null:
		var field = parent.get("police_crews")
		if field is Node:
			node = field
	if node != null and is_instance_valid(node):
		crews = node
	return crews


## Eine Zahl von PoliceCrews (crew_inside / crew_out / crew_total) – die Streife wird vorher angemeldet. Ohne den Knoten gilt
## d.crew: alle drin, niemand draußen.
func _crew_count(d: Drone, method: String) -> int:
	var c = _crews()
	if c == null or not c.has_method(method):
		return 0 if method == "crew_out" else d.crew
	_register(d, c)
	return int(c.call(method, d))


## Aufruf an PoliceCrews, wenn er die Methode kennt (sonst null). forget nur für angemeldete Streifen.
func _crews_call(d: Drone, method: String, args: Array):
	var c = _crews()
	if c == null or not c.has_method(method):
		return null
	if method == "forget" and not d.crew_reg:
		return null
	_register(d, c)
	return c.callv(method, args)


func _register(d: Drone, c) -> void:
	if d.crew_reg or c == null or not c.has_method("register"):
		return
	d.crew_reg = true
	c.call("register", d, CREW_KIND, d.crew)


## Je CREW_CHECK: anmelden; ist niemand mehr da (alle tot), fliegt die Streife ab.
func _crew_tick(d: Drone, delta: float) -> void:
	d.crew_check -= delta
	if d.crew_check > 0.0:
		return
	d.crew_check = CREW_CHECK
	var c = _crews()
	_officer_mode(d, c)   # Paket S: Besatzung an Bord -> Beamte scannen, kein Fahrzeug-Scanner
	if c == null:
		return
	_register(d, c)
	if d.leaving or not c.has_method("crew_total"):
		return
	if int(c.call("crew_total", d)) <= 0:
		_leave(d)
		return
	if d.pickup:
		_pickup_step(d, c)


## LEER ABGEHOBEN (kein Fahrer, _lift_empty): kreisen über dem Einsatzort (alert), und wollen ihre Leute zurück (pickup_point
## von PoliceCrews: Rückweg, am Gehweg wartend), dort zum Abholen landen – Gefechtslandung ohne Aussteigen (kind "pickup").
## Niemand mehr draußen (eingestiegen, tot, Waisen, unsichtbar zurück): erledigt.
func _pickup_step(d: Drone, c) -> void:
	if int(c.call("crew_out", d)) <= 0:
		d.pickup = false
		return
	d.alert_time = maxf(d.alert_time, 2.0)   # bleibt über dem Einsatzort
	if d.state != State.PATROL and d.state != State.SCAN:
		return
	if d.landing != null or not d.land_job.is_empty() or _time < d.pickup_t or not c.has_method("pickup_point"):
		return
	var at: Variant = c.call("pickup_point", d)
	if not (at is Vector3) or not (at as Vector3).is_finite():
		return
	var spot := at as Vector3
	if _flat(d.node.global_position, spot) > PICKUP_NEAR or not _may_land_at(spot):
		return
	d.pickup_t = _time + PICKUP_RETRY
	_begin_landing(d, {"goal": spot, "mode": "pickup", "own": true, "target": null, "kind": "pickup", "age": 0.0}, true)
	_stat("pickup_landing")


## Leer abheben (alle ausgestiegen bzw. beim Abholen kam niemand): Abholen merken, über dem Platz kreisen, hoch.
func _lift_empty(d: Drone, L) -> void:
	d.pickup = true
	d.pickup_t = _time + (PICKUP_RETRY if String(L.job.get("kind", "")) == "pickup" else 0.0)
	if _net == null:
		var at: Vector3 = L.spot["pos"] if not L.spot.is_empty() else L.goal
		d.alert = _nearest_allowed(_cell_at(at))
	d.alert_time = PICKUP_ALERT
	_stat("lift_empty")
	_start_lift(d)


## Hat die Streife jemanden an Bord, der schießen kann? (Abfliegende nie)
func _armed(d: Drone) -> bool:
	return not d.leaving and _crew_count(d, "crew_inside") > 0


## Wie viele schießen gerade: ohne PoliceCrews die Bordwaffe (1, wie früher); sonst shooters_inside (mindestens 1, solange
## jemand drin sitzt – auch ein einzelner Beamter schießt aus seinem Fenster), höchstens alle, die drin sind.
func _gunners(d: Drone) -> int:
	var c = _crews()
	if c == null:
		return 1
	var inside := _crew_count(d, "crew_inside")
	if inside <= 0:
		return 0
	var n := inside
	if c.has_method("shooters_inside"):
		n = int(c.call("shooters_inside", d))
	return clampi(n, 1, inside)


## FENSTERWAFFEN je Bild (wach, nicht im Absturz): Rack anlegen beim ersten Beamten drin (Bauch-Laser dann weg), Plätze nach der
## Besatzung (crew_inside), Läufe nur im Gefecht (ENGAGE oder gelandet mit Ziel) und HOLD danach, Sicht je Mündung. blind zählt,
## wie lange ein Ziel da ist, aber kein Lauf freie Sicht hat (Lagebild "los"). Ohne PoliceCrews: nichts (Bauch-Laser wie früher).
func _guns_step(d: Drone, delta: float) -> void:
	if _crews() == null:
		return
	var inside := 0 if d.leaving else _crew_count(d, "crew_inside")
	if d.rack == null:
		if inside <= 0:
			return
		d.rack = VehicleGuns.make(d.node, d.hull if d.hull != null and is_instance_valid(d.hull) else d.node, "flyer",
			_ctx.materials)
		if d.gun != null and is_instance_valid(d.gun):
			d.gun.visible = false   # Hauptsitzung §8.3: 4 Beamte = 4 Läufe, kein Bauch-Laser mehr
	d.rack.set_crew(inside)
	var has_target: bool = inside > 0 and d.target != null and is_instance_valid(d.target) \
		and (d.state == State.ENGAGE or d.state == State.LANDED)
	var aim := _aim_at(d.target) if has_target else Vector3.ZERO
	var key: int = (d.target as Object).get_instance_id() if has_target else 0
	d.rack.update(aim, has_target, key, _time, delta, get_world_3d().direct_space_state, _solid_mask())
	if has_target and not d.rack.any_los():
		d.blind += delta
	else:
		d.blind = 0.0


## BREITSEITE (Fensterwaffen): Die Seitenfenster schwenken nur ±75° um die Fensternormale – mit der Nase zum Ziel (so stand der
## Rumpf für den Bauch-Laser) hätte KEIN Lauf das Ziel im Bogen. Im Gefecht dreht die Streife darum die Seite mit den meisten
## besetzten Fensterplätzen zum Ziel (links 0/3, rechts 1/2: 1 Mann links, 3 Mann rechts); bei Gleichstand die Seite, die näher an
## der jetzigen Lage liegt, mit Hysterese (kein Hin- und Herdrehen). target_yaw = Gierwinkel mit der Nase zum Ziel.
func _broadside(d: Drone, target_yaw: float) -> float:
	var n := d.rack.crew if d.rack != null else 0
	var left := (1 if n > 0 else 0) + (1 if n > 3 else 0)
	var right := (1 if n > 1 else 0) + (1 if n > 2 else 0)
	var yaw_right := target_yaw + PI * 0.5   # Ziel rechts (+X)
	var yaw_left := target_yaw - PI * 0.5    # Ziel links (−X)
	if left != right:
		d.broad_side = 1.0 if right > left else -1.0
	else:
		var to_right := absf(angle_difference(d.yaw, yaw_right))
		var to_left := absf(angle_difference(d.yaw, yaw_left))
		if d.broad_side == 0.0:
			d.broad_side = 1.0 if to_right <= to_left else -1.0
		elif d.broad_side > 0.0 and to_left + BROADSIDE_HYST < to_right:
			d.broad_side = -1.0
		elif d.broad_side < 0.0 and to_right + BROADSIDE_HYST < to_left:
			d.broad_side = 1.0
	return yaw_right if d.broad_side > 0.0 else yaw_left


## SICHTKEGEL DER INSASSEN (Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Neu entdeckt wird ein Ziel nur
## im Kegel eines Insassen am Fenster (vehicle_guns.crew_sees -> vision.gd; Plätze ohne Rig über virtual_eyes – unabhängig von der
## Kamera; leer abgehoben sieht niemand). Wer schon kämpft (ENGAGE), das Ziel jagt oder von ihm beschossen wurde, schaut sich
## rundum um (wie Fußkämpfer). Ohne PoliceCrews bzw. ohne Insassendaten (keine Kabine): rundum wie früher.
func _crew_sees(d: Drone, person) -> bool:
	if _crews() == null or d.state == State.ENGAGE or d.hunt == person or d.target == person or d.provoked.has(person):
		return true
	return VehicleGuns.crew_sees(d, d.node, _presence(person), _crew_count(d, "crew_inside")) != 0


## HÖHER = WEITER (vision.height_factor): Faktor auf die Sichtweiten gegenüber der Streifenflughöhe – steigt sie im Gefecht vor
## ein hohes Fenster, sieht sie weiter. Nie unter 1.
func _sight_factor(d: Drone) -> float:
	var feet := d.node.global_position - Vector3.UP * EYE_FEET
	return VehicleGuns.reach_with_height(1.0, feet, Config.POLICE_DRONE_ALTITUDE - EYE_FEET)


## Wo der Schuss herauskommt: in der Luft Schütze 0 = Bordwaffe unter dem Bauch (der Look von früher), alle weiteren und am
## Boden alle aus der Seitentür, die dem Ziel zugewandt ist.
func _gun_origin(d: Drone, aim: Vector3) -> Vector3:
	if d.state != State.LANDED and d.gunner == 0:
		return d.muzzle.global_position
	return PoliceLanding.door_point(d.node.global_transform, aim, d.gunner)


## Von wo die Streife Ziele sucht: in der Luft die Mündung, am Boden (und beim Landen/Abheben) Fensterhöhe.
func _eye(d: Drone) -> Vector3:
	if d.state >= State.LAND:
		return d.node.global_position + Vector3.UP * 0.35
	return d.muzzle.global_position


## Darf diese Streife umgelenkt werden (divert_to)? Nicht im Gefecht, Absturz, Landen, am Boden, Abheben, mit Landeauftrag
## oder ohne Besatzung auf dem Heimweg.
func _divertable(d: Drone) -> bool:
	return d.state != State.ENGAGE and d.state != State.CRASH and d.state < State.LAND and d.land_job.is_empty() \
		and not d.leaving and not d.pickup   # leer abgehoben: holt erst ihre Leute ab


## Niemand mehr da: abfliegen (am Boden erst abheben), außer Sicht verschwinden (_despawn), Ersatz kommt über _respawns.
func _leave(d: Drone) -> void:
	if d.leaving:
		return
	d.leaving = true
	_stat("leaving")
	var pending: bool = not d.land_job.is_empty() and not bool(d.land_job.get("own", false))
	d.land_job = {}
	if d.state == State.SCAN:
		_end_scan(d, false)
	if d.state == State.LANDED:
		_start_lift(d)
	elif d.state == State.LAND:
		_abort_landing(d)
	elif d.state == State.ENGAGE:
		d.state = State.PATROL
	d.target = null
	d.hunt = null
	d.alert_time = 0.0
	if pending:
		landing_failed.emit(d)


## Abgeflogen und außer Sicht: Streife entfernen, Ersatz bestellen (wie nach einem Abschuss).
## Öffentlich (Missions-Runner, REMOVE): Streife sofort und ohne Tote entfernen; Ersatz kommt über die Nachschub-Schlange.
func despawn(d) -> void:
	var drone := d as Drone
	if drone != null and drones.has(drone):
		_despawn(drone)


func _despawn(d: Drone) -> void:
	_charge_end(d)
	_lane_block_off(d)
	if d.rack != null:
		d.rack.free_all()
		d.rack = null
	drones.erase(d)
	if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): DRONE_GONE (abgeflogen/entfernt)
		net_bus.call("drone_gone", d.net_id, 0)
	_by_node.erase(d.node)
	if is_instance_valid(d.node):
		d.node.queue_free()
	_crews_call(d, "forget", [d])
	_respawns.append(_rng.randf_range(Config.POLICE_DRONE_RESPAWN.x, Config.POLICE_DRONE_RESPAWN.y))
	_stat("despawned")


func _stat(key: String) -> void:
	land_stats[key] = int(land_stats.get(key, 0)) + 1


## traffic.gd: das Feld traffic (Integration) oder main.traffic
func _traffic():
	if traffic != null and is_instance_valid(traffic):
		return traffic
	traffic = null
	var parent := get_parent()
	if parent != null:
		var t = parent.get("traffic")
		if t is Node and is_instance_valid(t):
			traffic = t
	return traffic


## Ein Feld von main.gd (activity …), null wenn es fehlt
func _main_field(field: String):
	var parent := get_parent()
	return parent.get(field) if parent != null else null


# ==============================================================================
#  BESATZUNG ENTSCHEIDET (Nutzerwunsch 2: drinbleiben und schießen – oder raus)
# ==============================================================================

func _on_explosion(_shooter, pos: Vector3, radius: float) -> void:
	_threats.append([pos, _time + PoliceLanding.THREAT_TIME, radius])
	if _threats.size() > 16:
		_threats.remove_at(0)


func _on_grenade(pos: Vector3, radius: float, fuse: float, _thrower) -> void:
	_threats.append([pos, _time + PoliceLanding.THREAT_TIME + maxf(fuse, 0.0), radius])
	if _threats.size() > 16:
		_threats.remove_at(0)


const THREAT_BAIL_PAD := 2.0   # Explosion so nah (Wirkungsradius + das): Bedrohung 1 = „alle raus“


## Bedrohung 0..1 für die Besatzung (Lagebild "threat", police_crews: ab 0,75 „alle raus“): 1 = Explosion/Granate wirklich
## nah (im Wirkungsradius + THREAT_BAIL_PAD), 0,5 = in der weiteren Nähe (THREAT_RANGE + halber Radius), 0,4 = das Ziel hat
## eine schwere Waffe gezogen (Raketenwerfer, Graviton, Plasmalanze). Feinschliff 2026-10-21: früher hieß jede dieser Lagen
## sofort „bail“ – jede Explosion im Umkreis von 14 m und jeder gezogene Raketenwerfer holte die ganze Besatzung heraus.
func _threatened(d: Drone, target) -> float:
	var p := d.node.global_position
	var level := 0.0
	for t: Array in _threats:
		var at: Vector3 = t[0]
		if float(t[1]) < _time:
			continue
		var dist := at.distance_to(p)
		if dist < float(t[2]) + THREAT_BAIL_PAD:
			return 1.0
		if dist < PoliceLanding.THREAT_RANGE + float(t[2]) * 0.5:
			level = maxf(level, 0.5)
	if level <= 0.0 and target != null and is_instance_valid(target) and bool(target.get("weapon_drawn")):
		var weapon = target.get("weapon_name")
		if weapon != null and String(weapon) != "":
			var kind := String(WeaponStats.of(String(weapon)).get("kind", ""))
			if PoliceLanding.HEAVY_KINDS.has(kind):
				level = 0.4
	return level


## Volle Panzerung dieser Streife: Meta "max_health" am Knoten (Mission: Editor-Panzerung, mission_runner), sonst Config.
static func _full_health(d: Drone) -> float:
	if d.node != null and is_instance_valid(d.node) and d.node.has_meta("max_health"):
		return maxf(float(d.node.get_meta("max_health")), 1.0)
	return Config.POLICE_DRONE_HEALTH


## Die Lage für crews.decide (Vertrag): kind "flyer", airborne/landed, target (gesehen oder zuletzt gejagt), target_pos,
## distance (m, Wagen -> Ziel), los (gerade zu sehen), target_inside (im Haus oder außer Sicht), target_on_foot, threat
## (Explosion/Granate/schwere Waffe), health (0..1), fire (Flugstreife: false), cover (Flugstreife: false), can_move (true),
## crew_inside, crew_out.
func _crew_ctx(d: Drone) -> Dictionary:
	var t = d.target if d.target != null and is_instance_valid(d.target) else d.hunt
	if t != null and not is_instance_valid(t):
		t = null
	var tp: Vector3 = d.last_seen
	var on_foot := false
	var in_house := false
	if t != null:
		tp = _presence(t)
		on_foot = not _riding(t)
		if _interiors != null and on_foot and not _hoch_im_freien(t):
			in_house = not _interiors.visible_inside(t, null, 9999.0)
	return {
		"kind": CREW_KIND,
		"airborne": d.state != State.LANDED,
		"landed": d.state == State.LANDED,
		"target": t,
		"target_pos": tp,
		"distance": d.node.global_position.distance_to(tp),
		"los": d.target != null and d.blind < BLIND_TIME,   # Ziel gesehen UND ein Lauf mit freier Sicht (vehicle_guns)
		"target_inside": in_house or d.target == null,
		"target_on_foot": on_foot,
		"threat": _threatened(d, t),
		"health": clampf(d.health / _full_health(d), 0.0, 1.0),   # eigene Panzerung (Editor ARMOUR), nicht die Vorgabe
		"target_is_agent": t != null and is_instance_valid(t) and t.has_method("set_disguised"),
		"fire": false,
		"cover": false,
		"can_move": true,
		"crew_inside": _crew_count(d, "crew_inside"),
		"crew_out": _crew_count(d, "crew_out"),
		"weapon_range": Config.POLICE_DRONE_RANGE,   # Entfernung relativ zur Schussweite (police_crews: nah/Mitte/Rand)
		"caller_deploys": true,   # deploy ruft die Streife selbst (_deploy_fight) – police_crews soll nicht noch einmal ausladen
	}


## Entscheidung der Besatzung: crews.decide (P1) oder die Ersatzregel PoliceLanding.decide_local. Hysterese: höchstens ein
## Wechsel je SWITCH_MIN – „alle raus“ (bail) geht immer.
func _decide(d: Drone) -> String:
	var ctx := _crew_ctx(d)
	var c = _crews()
	var choice := ""
	if c != null and c.has_method("decide"):
		choice = String(c.call("decide", d, ctx))
	if choice != "stay" and choice != "dismount" and choice != "bail":
		choice = PoliceLanding.decide_local(ctx)
	if choice != d.choice and choice != "bail" and _time - d.choice_time < PoliceLanding.SWITCH_MIN:
		return d.choice
	if choice != d.choice:
		d.choice = choice
		d.choice_time = _time
		_stat("choice_" + choice)
	return choice


## Im Gefecht in der Luft, alle 2–4 s: bleiben (weiter wie bisher) oder landen und raus. Gleich nach dem Abheben nicht.
func _combat_decide(d: Drone, delta: float) -> void:
	if _crews() == null or d.hunt == null or not is_instance_valid(d.hunt):
		return
	d.decide_t -= delta
	if d.decide_t > 0.0:
		return
	d.decide_t = _land_rng.randf_range(PoliceLanding.DECIDE_TICK.x, PoliceLanding.DECIDE_TICK.y)
	if _time - d.lifted_at < PoliceLanding.SWITCH_MIN:
		return
	var inside := _crew_count(d, "crew_inside")
	if inside <= 0:
		return
	var choice := _decide(d)
	if choice == "bail" or choice == "dismount":
		# aussteigen (auch EIN Beamter – kein Fahrer): nah am Ziel landen (nie näher als COMBAT_MIN_GAP); alle raus: dort, wo sie
		# gerade ist
		var goal: Vector3 = d.node.global_position if choice == "bail" else d.last_seen
		if not _may_land_at(goal):
			return
		# Hatte sie noch einen Landeauftrag der Zentrale (unterwegs zum Tatort), ist der jetzt erledigt: landing_failed, damit
		# police_response eine andere Streife holt und police_crews den Tatort-Auftrag löscht (Landetest 2026-10-21: sonst lud
		# die Gefechtslandung zusätzlich den alten Tatort-Auftrag aus, und der Tatort zählte sie als gelandet)
		var pending: bool = not d.land_job.is_empty() and not bool(d.land_job.get("own", false))
		_begin_landing(d, {"goal": goal, "mode": "fight", "own": true, "target": d.hunt, "kind": choice, "age": 0.0}, true)
		if pending:
			_stat("fail_fight")
			landing_failed.emit(d)


## Gelandet mit einem Ziel: bleiben und aus der Tür schießen, aussteigen (alle, kein Fahrer) oder alle raus. Beschossen und
## niemand draußen: lieber hoch und aus der Luft kämpfen (Bauplan: „Treffer bei voller Besatzung: sofort LIFT, dann ENGAGE“).
func _landed_decide(d: Drone, L, delta: float) -> void:
	if _crews() == null:
		return
	d.decide_t -= delta
	if d.decide_t > 0.0:
		return
	d.decide_t = _land_rng.randf_range(PoliceLanding.DECIDE_TICK.x, PoliceLanding.DECIDE_TICK.y)
	var inside := _crew_count(d, "crew_inside")
	if inside <= 0:
		return
	var out := _crew_count(d, "crew_out")
	var choice := _decide(d)
	if choice == "stay":
		if L.hit and out == 0:
			L.lift_engage = true
			_start_lift(d)
	elif choice == "dismount":
		if _time - L.last_fight > PoliceLanding.SWITCH_MIN:
			_deploy_fight(d, L, "dismount", d.hunt)
	elif choice == "bail":
		if _time - L.last_fight > 3.0:
			_deploy_fight(d, L, "bail", d.hunt)


## Beschossen im Landeanflug: Die Besatzung entscheidet – bleiben heißt abbrechen und aus der Luft kämpfen, sonst wird aus der
## Landung eine Gefechtslandung gegen den Angreifer.
func _hit_while_landing(d: Drone, attacker) -> void:
	var L = d.landing
	if L == null or attacker == null or not is_instance_valid(attacker):
		return
	if d.hunt == null:
		d.hunt = attacker
	var own := bool(L.job.get("own", false))
	if bool(L.job.get("own", false)) and String(L.job.get("mode", "")) == "fight":
		return   # landet ohnehin zum Gefecht
	var choice := "stay" if _crews() == null else _decide(d)
	if choice == "stay" or _crew_count(d, "crew_out") > 0:
		_abort_landing(d)
		if d.landing != null:
			d.landing.lift_engage = true
		if not own:
			landing_failed.emit(d)
		return
	L.job = {"goal": attacker.global_position, "mode": "fight", "own": true, "target": attacker, "kind": choice, "age": 0.0}
	if not own:
		landing_failed.emit(d)   # der Auftrag der Zentrale ist damit erledigt: jetzt wird gekämpft


## Landen nur, wo es jemand sieht: im Bild (activity.in_view_i, Rand VIEW_MARGIN) oder nah an einem Agenten. Sonst kreist
## die Streife wie bisher (Bauplan: Sichtbarkeit/LOD). Ohne Aktivitätsverwaltung immer.
func _may_land_at(pos: Vector3) -> bool:
	for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps; in_view_i = irgendeine Sicht
		if agent.is_alive() and _flat(agent.global_position, pos) < PoliceLanding.AGENT_NEAR:
			return true
	var act = _main_field("activity")
	if act == null or not (act is Object) or not act.has_method("in_view_i"):
		return true
	return bool(act.call("in_view_i", pos, PoliceLanding.VIEW_MARGIN))


# ==============================================================================
#  LANDEN (LAND -> LANDED -> LIFT), Platzsuche in police_landing.gd
# ==============================================================================

## Auftrag an die Streife hängen: Raster über alert (Kreuzung am Ziel), freie Karte über die Route (plan_goal/set_goal).
func _send_to_land(d: Drone, goal: Vector3) -> bool:
	if _net != null:
		if d.route == null:
			return false
		var plan: Dictionary = _net.plan_goal(Vector2(goal.x, goal.z))
		if plan.is_empty():
			return false
		_net.set_goal(d.route, plan)
	else:
		var alert := _alert_for(d, goal)   # im eigenen Netzteil (ALERT_REACH) – sonst kein Auftrag
		if alert == NO_CELL:
			return false
		d.alert = alert
	if d.state == State.SCAN:
		_end_scan(d, false)
	d.land_job = {"goal": goal, "mode": "scene", "own": false, "target": null, "kind": "scene", "age": 0.0}
	d.alert_time = ALERT_TIME
	return true


## Streife mit Landeauftrag (PATROL/SCAN): angekommen? Raster: auf einer Geraden an der Alarmkreuzung (d.cell == d.alert oder
## eben von dort gekommen) – der Anflug zum Platz läuft dann im Straßenkorridor; freie Karte: route.reached oder näher als
## ARRIVE_NEAR. Dann – im Bild – Zustand LAND. true = gelandet wird ab jetzt (kein _fly mehr in diesem Bild).
## Raster-Notbremse: Liegen Streife und Alarm in verschiedenen Netzteilen (Skywalk-Achse), sofort landing_failed
## ("fail_unreachable") statt JOB_TIMEOUT lang zu kreisen – die Zentrale fordert dann eine andere an.
func _land_arrival(d: Drone, delta: float) -> bool:
	var job := d.land_job
	if job.is_empty() or d.leaving:
		return false
	job["age"] = float(job.get("age", 0.0)) + delta
	if float(job["age"]) > PoliceLanding.JOB_TIMEOUT:
		d.land_job = {}
		_stat("fail_timeout")
		landing_failed.emit(d)
		return false
	if d.route == null and not _comp.is_empty() and int(_comp.get(_home_cell(d), -1)) != int(_comp.get(d.alert, -2)):
		d.land_job = {}
		_stat("fail_unreachable")
		landing_failed.emit(d)
		return false
	d.alert_time = maxf(d.alert_time, 2.0)   # bis zur Landung kreist sie um den Tatort (Blaulicht an)
	var goal: Vector3 = job["goal"]
	var arrived := false
	if d.route != null:
		arrived = bool(d.route.reached) or _flat(d.node.global_position, goal) < PoliceLanding.ARRIVE_NEAR
	elif _comp.is_empty():
		arrived = d.cell == d.alert or _flat(d.node.global_position, goal) < PoliceLanding.ARRIVE_NEAR
	else:
		# Nicht mehr „näher als 40 m“: Von einer Nachbarstraße aus flöge der Anflug quer über den Block zur Alarmkreuzung
		arrived = d.cell == d.alert or d.cell - d.step == d.alert
	if not arrived:
		return false
	if not _may_land_at(goal):
		if not job.has("view_wait"):
			job["view_wait"] = true
			_stat("wait_view")   # angekommen, aber niemand sieht hin: sie kreist (Zähler je Auftrag einmal)
		return false
	_begin_landing(d, job, false)
	return true


func _begin_landing(d: Drone, job: Dictionary, combat: bool) -> void:
	if d.state == State.SCAN:
		_end_scan(d, false)
	_charge_end(d)
	var L = PoliceLanding.Landing.new()
	L.job = job
	L.goal = job["goal"]
	L.min_gap = PoliceLanding.COMBAT_MIN_GAP if String(job.get("kind", "")) == "dismount" else 0.0
	L.yaw_goal = d.yaw
	if _net == null:
		L.junction = _nearest_allowed(_cell_at(L.goal)) if combat else d.alert
	d.landing = L
	d.land_job = {}
	d.state = State.LAND
	_stat("started")
	_stat("started_fight" if combat else "started_scene")


func _land_step(d: Drone, delta: float) -> void:
	var L = d.landing
	if L == null:
		d.state = State.PATROL
		return
	L.time += delta
	if d.pull_time > 0.0:
		_abort_landing(d)   # Schwarzes Loch: Landung abbrechen, _fly nimmt den Sog
		return
	if L.time > PoliceLanding.LAND_MAX:
		# Notbremse: Was auch immer die Landung aufhält, sie hängt nie fest (Streife fliegt weiter, Zentrale erfährt es)
		var own := bool(L.job.get("own", false))
		_stat("fail_slow")
		_abort_landing(d)
		if not own:
			landing_failed.emit(d)
		return
	var phase: int = L.phase
	if phase == PoliceLanding.SEARCH:
		_land_search(d, L, delta)
	elif phase == PoliceLanding.TRANSIT:
		_land_transit(d, L, delta)
	elif phase == PoliceLanding.DESCEND:
		_land_descend(d, L, delta)
	if d.state == State.LAND and d.landing == L:
		_land_pose(d, delta)


## SUCHE: auf der Stelle ausbremsen, bis zu PER_FRAME Kandidaten je Bild prüfen, den ersten freien nehmen.
func _land_search(d: Drone, L, delta: float) -> void:
	_hover_brake(d, L, delta)
	if L.wait > 0.0:
		L.wait -= delta
		return
	if L.cands.is_empty():
		L.cands = _land_candidates(L)
		L.next = 0
		if L.cands.is_empty():
			_land_fail(d, L, "none")
			return
	var space := get_world_3d().direct_space_state
	var checked := 0
	while L.next < L.cands.size() and checked < PoliceLanding.PER_FRAME:
		var c: Dictionary = L.cands[L.next]
		L.next += 1
		if _was_rejected(L, c):
			continue
		checked += 1
		var why := _check_spot(d, c, space)
		if why == "":
			_land_choose(d, L, c)
			return
		_stat("why_" + why)
	if L.next >= L.cands.size():
		_land_fail(d, L, "taken")


func _land_candidates(L) -> Array:
	var wide: bool = int(L.fails) > 0   # nach einem Fehlversuch: zweiter Ring weiter draußen (PoliceLanding.OFFSETS_WIDE)
	if _net != null:
		return PoliceLanding.net_candidates(_net, L.goal, L.min_gap, wide)
	return PoliceLanding.grid_candidates(L.goal, L.junction, _land_segment_ok, L.min_gap, wide)


## LANDEN AUCH VOR DER SKYWALK-ACHSE (Feinschliff 2026-10-21): Die Achse sperrt nur ihre KREUZUNGEN (Pfeiler), die Ost-West-
## Geraden bis dorthin sind frei. Der Streifenflug meidet sie (_segment_ok), sonst gäbe es für einen Tatort neben der Achse –
## der Startplatz liegt genau dort – nur Plätze 50–65 m weg. Kandidaten liegen ohnehin ≥ JUNCTION_GAP + Rand vor jeder Kreuzung
## (grid_candidates: t ∈ [20,5; 45,5] m), angeflogen wird über die eigene Kreuzung, abgeflogen zurück dorthin (_resume_patrol).
## Die erste drei Viertel der Geraden werden einmal abgetastet wie _probe_segment und gemerkt (_half_ok).
func _land_segment_ok(cell: Vector2i, step: Vector2i) -> bool:
	if _segment_ok(cell, step):
		return true
	var goal := cell + step
	if step.x == 0 or goal.x != Config.POLICE_DRONE_SKYWALK_LANE or not _junction_ok(cell.x, cell.y):
		return false
	var half := Config.half_blocks()
	if goal.y < -half or goal.y > half - 1 or _bad_segment.has(_segment_key(cell, step)):
		return false
	var a := _junction(cell.x, cell.y)
	var b := _junction(goal.x, goal.y)
	if Districts.in_superblock(Vector3((a.x + b.x) * 0.5, 0.0, (a.z + b.z) * 0.5)):
		return false
	var key := _segment_key(cell, step)
	if _half_ok.has(key):
		return bool(_half_ok[key])
	var space := get_world_3d().direct_space_state
	var end := a + (b - a) * 0.75
	var side := _right(Vector3(step.x, 0.0, step.y).normalized())
	var ok := true
	for lateral: float in [-PROBE_SIDE, 0.0, PROBE_SIDE]:
		for lift: float in [-PROBE_LIFT, PROBE_LIFT]:
			var offset := side * lateral + Vector3.UP * lift
			if _blocked(space, a + offset, end + offset):
				ok = false
				break
		if not ok:
			break
	_half_ok[key] = ok
	return ok


func _was_rejected(L, c: Dictionary) -> bool:
	var p: Vector3 = c["pos"]
	for r: Vector3 in L.rejected:
		if Vector2(r.x - p.x, r.z - p.z).length() < 3.0:
			return true
	return false


## Ein Kandidat: Bodenhöhe holen, dann police_landing.check (Säule, Figuren, Wagen, Wracks, andere Streifen); freie Karte
## zusätzlich: kommt sie in gerader Linie hin (Kugelbahn)?
func _check_spot(d: Drone, c: Dictionary, space: PhysicsDirectSpaceState3D) -> String:
	var pos: Vector3 = c["pos"]
	var patrol := _patrol_alt(pos.x, pos.z)
	pos.y = PoliceLanding.ground_at(space, pos.x, pos.z, patrol + 1.0)
	c["pos"] = pos
	var top := maxf(maxf(patrol, pos.y + Config.POLICE_DRONE_ALTITUDE), d.flughoehe) + 1.0 + BOB
	var cars: Array = []
	var wrecks: Array = []
	var t = _traffic()
	if t != null:
		cars = t.cars
		wrecks = t.wrecks
	var why := PoliceLanding.check(space, c, top, _land_box, cars, wrecks, _landing_points(d))
	if why != "":
		if c.has("hit"):
			land_stats["last_column_hit"] = c["hit"]   # was die Säule versperrt (Konsole/Tests)
		return why
	if _net == null:
		return ""
	# Freie Karte: gerade hin – oder über den Knoten am Anfang/Ende der Spur (nach einer Biegung oder von der Nachbarstraße)
	var here := d.node.position
	var air := Vector3(pos.x, here.y, pos.z)
	if _lane_free(space, here, air):
		return ""
	for key: String in ["from", "to"]:
		var id := String(c.get(key, ""))
		if id == "" or not _net.node_pos.has(id):
			continue
		var np: Vector2 = _net.node_pos[id]
		var via := Vector3(np.x, here.y, np.y)
		if _lane_free(space, here, via) and _lane_free(space, via, air):
			c["via"] = via
			return ""
	return "air"


## Freie Karte: kommt der Wagen auf gerader Linie in seiner Höhe hin? Drei Strahlen über die Wagenbreite (Mitte, ±1,0 m),
## dazu einer 0,4 m tiefer – so schmal wie das Abtasten des Flugnetzes selbst. Die 2,6-m-Kugel (_luft_frei) wäre hier zu
## breit: Auf gezeichneten Straßen streift sie Laternen und Vordächer, die der Wagen nie berührt (erster Testlauf: 16 von
## 25 Plätzen so verworfen). Ein Strahl, der IN etwas beginnt, zählt nicht (hit_from_inside aus).
func _lane_free(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if flat.length() < 0.5:
		return true
	var side := _right(flat.normalized())
	for offset: Vector3 in [Vector3.ZERO, side * 1.0, -side * 1.0, Vector3.DOWN * 0.4]:
		var query := PhysicsRayQueryParameters3D.create(from + offset, to + offset, _solid_mask())
		if not space.intersect_ray(query).is_empty():
			return false
	return true


## Mitten anderer Streifen, die schon einen Platz haben (Anflug, Sinken, am Boden, Abheben)
func _landing_points(d: Drone) -> Array:
	var out: Array = []
	for o in drones:
		if o != d and o.landing != null and not o.landing.spot.is_empty():
			out.append(o.landing.spot["pos"])
	return out


## Platz gewählt: Anflugweg in Flughöhe. Raster: über die Kreuzung, außer sie fliegt schon über dieser Geraden (dann direkt
## – beides bleibt im Straßenkorridor). Freie Karte: direkt oder über den Knoten der Spur (c["via"], _check_spot).
func _land_choose(d: Drone, L, c: Dictionary) -> void:
	L.spot = c
	var pos: Vector3 = c["pos"]
	L.ground = pos.y
	L.face = float(c["yaw"])
	L.path.clear()
	if c.has("via"):
		var via: Vector3 = c["via"]
		L.path.append(Vector3(via.x, _patrol_alt(via.x, via.z), via.z))
	elif not bool(c.get("net", false)):
		var cell: Vector2i = c["cell"]
		var step: Vector2i = c["step"]
		var corner := _junction(cell.x, cell.y)
		if not _over_segment(d.node.position, cell, step) and _flat(d.node.position, corner) > PoliceLanding.ARRIVE_LEG:
			L.path.append(corner)
	L.path.append(Vector3(pos.x, _patrol_alt(pos.x, pos.z), pos.z))
	L.leg = 0
	L.blocked = 0.0
	L.phase = PoliceLanding.TRANSIT
	_stat("chosen")


## Liegt p im Straßenkorridor der Geraden ab cell in Richtung step?
func _over_segment(p: Vector3, cell: Vector2i, step: Vector2i) -> bool:
	var a := Vector2(_lane_pos(cell.x), _lane_pos(cell.y))
	var dir := Vector2(step.x, step.y)
	var rel := Vector2(p.x, p.z) - a
	var along := rel.dot(dir)
	return along > -2.0 and along < Config.BLOCK_SPACING + 2.0 and absf(rel.dot(Vector2(-dir.y, dir.x))) < CORRIDOR + 0.5


## Fehlversuch: Nach MAX_FAILS aufgeben, sonst nach einer Sekunde neu suchen (verworfene Plätze bleiben verworfen).
func _land_fail(d: Drone, L, why: String) -> void:
	L.fails += 1
	_stat("fail_" + why)
	if L.fails >= PoliceLanding.MAX_FAILS:
		var own := bool(L.job.get("own", false))
		_stat("failed")
		_abort_landing(d)
		if not own:
			landing_failed.emit(d)
		return
	L.phase = PoliceLanding.SEARCH
	L.cands = []
	L.next = 0
	L.wait = 1.0
	L.spot = {}
	L.path.clear()


## Landung abbrechen: tief unten erst senkrecht hoch (LIFT), sonst gleich weiter auf Streife.
func _abort_landing(d: Drone) -> void:
	_lane_block_off(d)
	var L = d.landing
	var ground := Terrain.height_at(d.node.position.x, d.node.position.z)
	if L != null and not L.spot.is_empty():
		ground = L.ground
	_stat("aborted")
	if d.flughoehe - ground < Config.POLICE_DRONE_ALTITUDE - 1.0:
		if L != null:
			L.spot = {}   # kein Platz mehr belegt
			L.ground = ground
		_start_lift(d)
		return
	d.landing = null
	d.state = State.PATROL
	d.lifted_at = _time
	_resume_patrol(d, null)   # mitten im Anflug: zur nächsten erlaubten Kreuzung, nicht zur Kreuzung des Platzes


## Auf der Stelle ausbremsen (Suche, Wartezeit). Abseits des erprobten Korridors (Gefecht, freie Karte) mit Kugelprüfung.
func _hover_brake(d: Drone, L, delta: float) -> void:
	d.speed = move_toward(d.speed, 0.0, PoliceLanding.TRANSIT_BRAKE * 2.0 * delta)
	L.yaw_goal = d.yaw
	if d.speed < 0.05:
		return
	var pos := d.node.position
	var next := pos + d.heading * d.speed * delta
	next.y = pos.y
	if (_net != null or bool(L.job.get("own", false))) and not _platz_frei(next) and _platz_frei(pos):
		d.speed = 0.0
		return
	d.node.position.x = next.x
	d.node.position.z = next.z


## ANFLUG: waagerecht von Punkt zu Punkt (Kreuzung, dann über den Platz), über dem Platz auf null abbremsen. Hängt sie nach
## einem Halt tief unten, steigt sie erst senkrecht zurück. Über der Streifenflughöhe (Gefecht) sinkt sie erst kurz vor
## einem Punkt. Kugelprüfung wie im Gefecht; steckt sie BLOCKED_GIVE_UP lang fest, gilt der Platz als verfehlt.
func _land_transit(d: Drone, L, delta: float) -> void:
	var node := d.node
	var pos := node.position
	var patrol := _patrol_alt(pos.x, pos.z)
	if d.flughoehe < patrol - 0.3:
		d.speed = move_toward(d.speed, 0.0, PoliceLanding.TRANSIT_BRAKE * 2.0 * delta)
		d.flughoehe = minf(d.flughoehe + PoliceLanding.LIFT_RATE * delta, patrol)
		return
	var target: Vector3 = L.path[L.leg]
	var last: bool = L.leg >= L.path.size() - 1
	var flat := Vector2(target.x - pos.x, target.z - pos.z)
	var dist := flat.length()
	if not last and dist < PoliceLanding.ARRIVE_LEG:
		L.leg += 1
		return
	if last and dist < PoliceLanding.ARRIVE_SPOT and d.speed < 0.8:
		L.phase = PoliceLanding.DESCEND
		L.sink = 0.0
		L.probe = 0.0
		L.hold_time = 0.0
		L.yaw_goal = L.face
		return
	var want: float = d.cruise
	if last:
		want = minf(d.cruise, sqrt(2.0 * PoliceLanding.TRANSIT_BRAKE * maxf(dist - 0.15, 0.0)))
	else:
		want = minf(d.cruise, sqrt(2.0 * PoliceLanding.TRANSIT_BRAKE * dist) + 2.0)   # vor der Ecke etwas langsamer
	if want > d.speed:
		d.speed = minf(want, d.speed + PoliceLanding.TRANSIT_ACCEL * delta)
	else:
		d.speed = maxf(want, d.speed - PoliceLanding.TRANSIT_BRAKE * 1.6 * delta)
	var dir := flat / maxf(dist, 0.001)
	var step_len := minf(d.speed * delta, dist)
	var next := pos + Vector3(dir.x, 0.0, dir.y) * step_len
	if d.flughoehe > patrol + 0.05 and dist < 6.0:
		d.flughoehe = move_toward(d.flughoehe, patrol, Config.POLICE_DRONE_CLIMB * 0.5 * delta)
	next.y = d.flughoehe
	# Kugelprüfung nur abseits des Erprobten: über der Streifenflughöhe (aus dem Gefecht) oder bei einer Gefechtslandung.
	# Auf Streifenflughöhe ist der Weg schon geprüft (Raster: Korridor; freie Karte: _lane_free bei der Wahl).
	var check: bool = bool(L.job.get("own", false)) or d.flughoehe > patrol + 0.5
	if check and not _platz_frei(next) and _platz_frei(pos):
		var up := Vector3(pos.x, d.flughoehe + Config.POLICE_DRONE_CLIMB * 0.5 * delta, pos.z)
		if up.y < Terrain.height_at(pos.x, pos.z) + Config.POLICE_DRONE_ALTITUDE_MAX and _platz_frei(up):
			d.flughoehe = up.y
		d.speed = 0.0
		L.blocked += delta
		if L.blocked > PoliceLanding.BLOCKED_GIVE_UP:
			L.rejected.append(L.spot["pos"])
			_land_fail(d, L, "blocked")
		return
	L.blocked = maxf(L.blocked - delta, 0.0)
	node.position.x = next.x
	node.position.z = next.z
	if dist > 4.0 and step_len > 0.0005:
		d.heading = Vector3(dir.x, 0.0, dir.y)
		L.yaw_goal = atan2(-dir.x, -dir.y)
	elif last:
		L.yaw_goal = L.face


## SINKEN: Profil aus PoliceLanding.sink_step; alle PROBE_TICK fragen, ob jemand darunter steht (dann Halt mit der
## Unterkante auf HOLD_UNDERSIDE, nach HOLD_REPICK der nächste Platz). Unter LANE_BLOCK_BELOW steht die Spursperre.
func _land_descend(d: Drone, L, delta: float) -> void:
	L.probe -= delta
	if L.probe <= 0.0:
		L.probe = PoliceLanding.PROBE_TICK
		var near_cars: Array = []
		var t = _traffic()
		if t != null:
			near_cars = t.awake   # fahrende UND stehende (Stau rückt nach), echte Überdeckung (PoliceLanding.busy)
		L.busy = PoliceLanding.busy(get_world_3d().direct_space_state, _land_box, L.spot, near_cars)
	var rest: float = L.ground + PoliceLanding.REST_MID
	var hold: float = L.ground + PoliceLanding.HOLD_UNDERSIDE + PoliceLanding.BODY_HALF
	L.sink = PoliceLanding.sink_step(L.sink, d.flughoehe - (hold if L.busy else rest), delta)
	d.flughoehe -= L.sink * delta
	var spot: Vector3 = L.spot["pos"]
	var k := minf(1.0, PoliceLanding.SETTLE_RATE * delta)
	d.node.position.x = lerpf(d.node.position.x, spot.x, k)
	d.node.position.z = lerpf(d.node.position.z, spot.z, k)
	d.speed = 0.0
	L.yaw_goal = L.face
	var under: float = d.flughoehe - PoliceLanding.BODY_HALF - L.ground
	if L.busy:
		L.hold_time += delta
		if L.hold_time > 1.5:
			# gemessen für den Test „Halt auf 3 m“: Unterkante während eines Halts
			land_stats["hold_under_min"] = minf(float(land_stats.get("hold_under_min", INF)), under)
			land_stats["hold_under_max"] = maxf(float(land_stats.get("hold_under_max", -INF)), under)
		if under > PoliceLanding.LANE_BLOCK_BELOW + 0.3:
			_lane_block_off(d)
		if L.hold_time >= PoliceLanding.HOLD_REPICK:
			L.rejected.append(spot)
			_stat("repick")
			_lane_block_off(d)
			_land_fail(d, L, "hold")
		return
	# Nicht auf 0 zurück: Läuft jemand rein und raus, kippt busy ständig – mit Rücksetzen schwebte er ewig (Testlauf freie
	# Karte: 60 s neben einem Gefecht). So zählt die belegte Zeit zusammen, und nach HOLD_REPICK kommt der nächste Platz.
	L.hold_time = maxf(L.hold_time - delta * PoliceLanding.HOLD_DECAY, 0.0)
	if under < PoliceLanding.LANE_BLOCK_BELOW:
		_lane_block_on(d)
	if d.flughoehe <= rest + 0.02:
		_touch_down(d, L)


## Aufgesetzt: Lage einrasten, Spursperre, Blaulicht (Zustand LANDED), Kegel aus, Signal landed. Gefechtslandung der
## Besatzung: deploy gleich hier (Modus fight).
func _touch_down(d: Drone, L) -> void:
	var spot: Vector3 = L.spot["pos"]
	d.flughoehe = L.ground + PoliceLanding.REST_MID
	d.altitude = d.flughoehe
	d.node.position = Vector3(spot.x, d.flughoehe, spot.z)
	d.yaw = L.face
	d.roll = 0.0
	d.pitch = 0.0
	d.node.rotation = Vector3(0.0, L.face, 0.0)
	d.heading = Vector3(-sin(L.face), 0.0, -cos(L.face))
	d.speed = 0.0
	d.state = State.LANDED
	L.phase = PoliceLanding.DOWN
	L.landed_time = 0.0
	L.check = 0.5
	_lane_block_on(d)
	_set_landed_look(d, true)
	_scanner_down(d)
	_stat("landed")
	land_stats["last_land_time"] = L.time
	if _sfx != null and _land_rng.randf() < 0.5:
		_sfx.play_police_at(d.node.global_position)   # Lautsprecherdurchsage, kein Fluggeräusch
	landed.emit(d)
	# Gefechtslandung: aussteigen. Zum ABHOLEN gelandet (kind "pickup"): niemand steigt aus – die Wartenden steigen ein, und sobald
	# alle drin sind, hebt sie ab (had_out: auch wenn der Letzte schon vor der ersten Prüfung eingestiegen ist)
	if String(L.job.get("kind", "")) == "pickup":
		L.had_out = true
	elif bool(L.job.get("own", false)) and d.state == State.LANDED:
		_deploy_fight(d, L, String(L.job.get("kind", "dismount")), L.job.get("target"))


## Gefecht zu Fuß: dismount und bail = alle (kein Fahrer mehr; Modus "fight", P1 übergibt sie an npc_combat.provoke). Ist
## danach niemand mehr drin, hebt die Streife leer ab (_landed_step -> _lift_empty) und holt sie später ab.
func _deploy_fight(d: Drone, L, kind: String, target) -> void:
	var inside := _crew_count(d, "crew_inside")
	var n := inside
	if n <= 0:
		return
	if target != null and not is_instance_valid(target):
		target = null
	var goal: Vector3 = (target as Node3D).global_position if target != null else L.goal
	_crews_call(d, "deploy", [d, door_frame(d), goal, n, "fight", target])
	L.deployed = true
	L.deploy_at = L.landed_time
	L.last_fight = _time
	_stat("deploy_" + kind)


## Auftrag der Zentrale, aber nach DEPLOY_FALLBACK hat niemand deploy gerufen (P1/P4 hören nicht auf landed): selbst rufen,
## alle aussteigen lassen (Leiter: „1 landet und setzt alle ab“).
func _deploy_scene(d: Drone, L) -> void:
	L.deployed = true
	L.deploy_at = L.landed_time
	var inside := _crew_count(d, "crew_inside")
	if inside <= 0:
		return
	# Hat PoliceCrews den Auftrag schon (wartet auf OUT_MAX bzw. die Wachzone), lädt es selbst aus – mit der bestellten Zahl
	# (Kontingent des Tatorts, police_response._crew_room). Ein zweites deploy mit ALLEN machte daraus wieder die volle Besatzung.
	var info: Variant = _crews_call(d, "crew_info", [d])
	if info is Dictionary and (bool((info as Dictionary).get("job", false)) or bool((info as Dictionary).get("held", false))):
		return
	_crews_call(d, "deploy", [d, door_frame(d), L.goal, inside, "scene", null])
	_stat("deploy_scene")


## AM BODEN: steht still, Blaulicht, Kegel aus. Wer drin sitzt, schießt aus der Tür (Ziel aus _think) und entscheidet mit.
## Alle 0,5 s: draußen jemand? Alle wieder drin und bereit (ready_to_leave) -> abheben; nie jemand ausgestiegen ->
## nach DEPLOY_GRACE abheben; zu lange am Boden -> zurückrufen. Ohne PoliceCrews: nach DEPLOY_GRACE wieder hoch.
func _landed_step(d: Drone, delta: float) -> void:
	var L = d.landing
	if L == null:
		d.state = State.PATROL
		return
	L.landed_time += delta
	d.speed = 0.0
	d.beam = lerpf(d.beam, 0.0, minf(1.0, 4.0 * delta))
	_apply_beam(d)
	if d.pull_time > 0.0:
		_start_lift(d)   # Schwarzes Loch: hoch, _fly nimmt danach den Sog
		return
	if d.target != null and is_instance_valid(d.target):
		_shoot(d, _aim_at(d.target), delta)
		_landed_decide(d, L, delta)
		if d.state != State.LANDED:
			return
	L.check -= delta
	if L.check > 0.0:
		return
	L.check = 0.5
	var c = _crews()
	if c == null:
		if L.release or L.landed_time > PoliceLanding.DEPLOY_GRACE:
			_start_lift(d)
		return
	var out := _crew_count(d, "crew_out")
	if out > 0:
		L.had_out = true
		if not L.deployed:
			L.deployed = true
			L.deploy_at = L.landed_time
	if _crew_count(d, "crew_total") <= 0:
		_leave(d)
		return
	if not L.deployed and not bool(L.job.get("own", false)) and L.landed_time >= PoliceLanding.DEPLOY_FALLBACK:
		_deploy_scene(d, L)
		return
	# KEIN FAHRER: Nach einer eigenen Gefechtslandung sind alle draußen -> die leere Streife hebt nach EMPTY_LIFT_DELAY ab (niemand
	# muss sie bewachen) und holt ihre Leute später ab. Zum Abholen gelandet, aber nach PICKUP_WAIT ist noch keiner drin: wieder
	# hoch, später neu versuchen. Aufträge der Zentrale (police_response, own = false) warten wie bisher gelandet auf ihre Leute.
	if out > 0 and bool(L.job.get("own", false)) and _crew_count(d, "crew_inside") <= 0:
		if String(L.job.get("kind", "")) == "pickup":
			if L.landed_time > PICKUP_WAIT:
				_lift_empty(d, L)
				return
		else:
			var info: Variant = _crews_call(d, "crew_info", [d])
			var queued := int((info as Dictionary).get("queued", 0)) if info is Dictionary else 0
			L.empty_time = L.empty_time + 0.5 if queued == 0 else 0.0
			if L.empty_time >= EMPTY_LIFT_DELAY:
				_lift_empty(d, L)
				return
	else:
		L.empty_time = 0.0
	if out == 0:
		var ready := true
		if c.has_method("ready_to_leave"):
			ready = bool(c.call("ready_to_leave", d))
		if not ready:
			return
		var waited: bool = L.deployed and not L.had_out and L.landed_time - L.deploy_at > PoliceLanding.DEPLOY_GRACE
		var idle: bool = not L.deployed and L.landed_time > PoliceLanding.DEPLOY_GRACE
		if L.release or L.had_out or waited or idle:
			_start_lift(d)
	elif L.landed_time > PoliceLanding.LANDED_MAX and not L.recalled:
		L.recalled = true
		_stat("recall")
		_crews_call(d, "recall", [d])


## ABHEBEN beginnen: Spursperre weg, Unterbodenleuchte wieder weit.
func _start_lift(d: Drone) -> void:
	if d.landing == null:
		d.landing = PoliceLanding.Landing.new()
		d.landing.ground = Terrain.height_at(d.node.position.x, d.node.position.z)
		d.landing.yaw_goal = d.yaw
		d.landing.face = d.yaw
	var L = d.landing
	_lane_block_off(d)
	_set_landed_look(d, false)
	if d.hunt != null and is_instance_valid(d.hunt):
		L.lift_engage = true
	L.sink = 0.0
	L.yaw_goal = d.yaw
	d.state = State.LIFT
	_stat("lift")


## Senkrecht auf die Streifenflughöhe, oben ausgefedert – dann Streife (bzw. Gefecht über _think).
func _lift_step(d: Drone, delta: float) -> void:
	var L = d.landing
	var pos := d.node.position
	var patrol := _patrol_alt(pos.x, pos.z)
	if d.pull_time > 0.0 or L == null:
		_finish_lift(d)
		return
	L.sink = PoliceLanding.lift_step(L.sink, patrol - d.flughoehe, delta)
	d.flughoehe = minf(d.flughoehe + L.sink * delta, patrol)
	d.speed = 0.0
	if d.flughoehe >= patrol - 0.03:
		_finish_lift(d)
		return
	_land_pose(d, delta)


func _finish_lift(d: Drone) -> void:
	var L = d.landing
	d.landing = null
	d.altitude = _patrol_alt(d.node.position.x, d.node.position.z)
	d.state = State.PATROL
	d.lifted_at = _time
	_resume_patrol(d, L)
	_stat("lifted")
	lifted.emit(d)
	if L != null and L.lift_engage:
		d.think = 0.0   # gleich nach einem Ziel sehen: _think schaltet ins Gefecht


## Weiter auf Streife: Raster -> die Kreuzung vor der Nase in Fahrtrichtung der Landespur (sonst die nächste erlaubte);
## freie Karte -> zurück ins Netz (steer fädelt über _rejoin ein).
func _resume_patrol(d: Drone, L) -> void:
	if d.route != null:
		d.route.clear()
		d.route.mode = 0
		return
	var spot: Dictionary = L.spot if L != null else {}
	if not spot.is_empty() and spot.has("ahead"):
		var ahead: Vector2i = spot["ahead"]
		var travel: Vector2i = spot["travel"]
		if _junction_ok(ahead.x, ahead.y):
			d.cell = ahead - travel
			_set_course(d, travel)
			return
		# Gelandet auf einer Geraden zur Skywalk-Achse (_land_segment_ok): vor der Nase der Pfeiler – zurück zur Kreuzung, von
		# der der Anflug kam (gleiche Gerade, im Korridor). Die nächste erlaubte könnte jenseits der Achse liegen (quer am Pfeiler).
		var from: Vector2i = spot.get("cell", NO_CELL)
		if from != NO_CELL and _junction_ok(from.x, from.y):
			d.cell = from
			d.step = -travel   # Wendung macht _fly (TURN_RATE) – aus dem Stand, ≥ 20 m vor dem Pfeiler
			d.waypoint = _junction(from.x, from.y) + _right(Vector3(d.step.x, 0.0, d.step.y)) * Config.POLICE_DRONE_LANE_OFFSET
			return
	var cell := _nearest_allowed(_cell_at(d.node.position))
	d.cell = cell
	d.waypoint = _junction(cell.x, cell.y) + _right(d.heading) * Config.POLICE_DRONE_LANE_OFFSET


## Lage und Licht beim Landen und Abheben: Wippen und Schlingern nehmen zum Boden hin ab (unten steht er still), Nase dreht
## auf L.yaw_goal, beim Bremsen hebt sie sich (Nutzerregel Schwebewagen: BREMSEN = Nase HOCH). Kegel: beim Sinken voll auf
## den Platz gerichtet (Suchscheinwerfer leuchtet die Landestelle aus).
func _land_pose(d: Drone, delta: float) -> void:
	var L = d.landing
	var node := d.node
	var ground: float = L.ground if not L.spot.is_empty() or d.state == State.LIFT \
		else Terrain.height_at(node.position.x, node.position.z)
	var w := clampf((d.flughoehe - ground - PoliceLanding.REST_MID) / 4.0, 0.0, 1.0) * Config.POLICE_DRONE_WOBBLE
	node.position.y = d.flughoehe + (sin(_time * 1.6 + d.phase) * BOB + sin(_time * 4.3 + d.phase * 2.1) * BOB * 0.45) * w
	d.yaw = lerp_angle(d.yaw, L.yaw_goal, minf(1.0, 3.0 * delta))
	var accel: float = (d.speed - float(L.last_speed)) / maxf(delta, 0.0001)
	L.last_speed = d.speed
	d.pitch = lerpf(d.pitch, clampf(-accel * 0.035, -0.07, 0.07), minf(1.0, 4.0 * delta))
	d.roll = lerpf(d.roll, 0.0, minf(1.0, 4.0 * delta))
	node.rotation.y = d.yaw + sin(_time * 2.7 + d.phase * 1.7) * WOBBLE_YAW * w
	node.rotation.z = d.roll + (sin(_time * 1.9 + d.phase) * WOBBLE_ROLL + sin(_time * 5.7 + d.phase * 3.3) * WOBBLE_ROLL * 0.4) * w
	node.rotation.x = d.pitch + sin(_time * 2.3 + d.phase * 2.6) * WOBBLE_PITCH * w
	var descending: bool = d.state == State.LAND and L.phase == PoliceLanding.DESCEND
	var want := 1.0 if descending else (0.5 if d.state == State.LIFT else 0.8)
	d.beam = lerpf(d.beam, want, minf(1.0, 3.0 * delta))
	if descending:
		_scanner_down(d)
	else:
		_idle_scanner(d)
	_apply_beam(d)


func _scanner_down(d: Drone) -> void:
	if d.scanner != null and is_instance_valid(d.scanner):
		d.scanner.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


## Gelandet: Unterbodenleuchte auf Bodenreichweite (aus 8 m würde ein violetter Lichthof um den stehenden Wagen)
func _set_landed_look(d: Drone, on: bool) -> void:
	if d.underglow != null and is_instance_valid(d.underglow):
		d.underglow.omni_range = 3.2 if on else 8.0


## Spursperre im Verkehr (traffic.add_lane_block, Paket P3): Der Verkehr hält davor, wendet oder umfährt ihn wie ein Wrack.
## Fehlt die Methode, steht der Wagen ohne Sperre (vor P3). Ein null-Griff wird als true gemerkt (nicht je Bild neu anlegen).
func _lane_block_on(d: Drone) -> void:
	if d.lane_block != null:
		return
	var t = _traffic()
	if t == null or not t.has_method("add_lane_block"):
		return
	var handle = t.add_lane_block(d.node, PoliceLanding.HALF_LENGTH, PoliceLanding.HALF_WIDTH)
	if handle == null:
		d.lane_block = true
	else:
		d.lane_block = handle
	_stat("lane_block")


func _lane_block_off(d: Drone) -> void:
	if d.lane_block == null:
		return
	var handle = d.lane_block
	d.lane_block = null
	if handle is bool:
		return
	var t = _traffic()
	if t != null and t.has_method("remove_lane_block"):
		t.remove_lane_block(handle)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Sieht die Drohne diese Figur? Wer in einem Gebäude steht, ist vor Drohnen sicher.
## WICHTIG: visible_inside braucht hier eine GROSSE distance. Mit dem echten Abstand (6,2 m) läge sie unter
## Config.INDOOR_SIGHT (7 m) und die Funktion würde true liefern – die Drohne „sähe“ durch die Decke.
## Der Raycast gegen LAYER_BUILDINGS deckt denselben Fall physikalisch ab.
## Sieht die Drohne dieses Ziel? Zwei Hürden: die Innenraum-Regel (wer im Haus steht, wird von draußen nur
## aus der Nähe erkannt) und ein Strahl gegen die Gebäude.
## AUSNAHME OBEN: Wer in einem Obergeschoss oder auf einem Dach steht, fällt nicht unter die Innenraum-Regel.
## Die Außenwand einer offenen Etage reicht nur bis zur Fensterbank (building_interiors._rebuild_collision),
## also kommt der Strahl dort HINAUS und ebenso wieder hinein – dieselbe Regel hat die Fußpolizei längst
## (npc_combat._exposed_high). Ohne sie war ein Agent im 5. Stock für jede Drohne unsichtbar: Man konnte sie
## abschießen, und sie schoss nie zurück.
## Insassen eines Wagens sind draußen: für sie gilt die Innenraum-Regel nicht, nur der Strahl auf den Wagen.
func _sees(from: Vector3, target) -> bool:
	if _interiors != null and not _riding(target) and not _hoch_im_freien(target) \
			and not _interiors.visible_inside(target, null, 9999.0):
		return false
	return _freie_bahn(from, target)


## Steht das Ziel oben im Gebäude – Obergeschoss oder Dach? Dann steht es am Fenster bzw. an der Brüstung
## und ist von draußen zu sehen. Defensiv über has_method gefragt wie in npc_combat: Die Innenräume sind
## optional (_interiors kann fehlen).
func _hoch_im_freien(target) -> bool:
	if _interiors == null:
		return false
	if _interiors.has_method("is_rooftop") and _interiors.is_rooftop(target):
		return true
	# Levels.is_upper statt „>= 1“: Keller (intern 28/29) liegen unter der Erde, nicht am Fenster
	return _interiors.has_method("floor_of") and Levels.is_upper(int(_interiors.floor_of(target)))


## Wem wird ein Treffer zugerechnet? Dem Agenten selbst oder dem Agenten, dem ein Gefolgsmann folgt.
func _responsible(shooter):
	if shooter == null or not is_instance_valid(shooter):
		return null
	if shooter.has_method("set_disguised"):
		return shooter
	var owner_agent = shooter.get("persuaded_by")
	return owner_agent if owner_agent != null and is_instance_valid(owner_agent) else null


## Ein Passant (kein Agent, kein Gefolgsmann, keine Maschine – die haben kein weapon_name), den die Polizei bekämpfen darf
## (_feind: nie Polizei oder Miliz)? Für damage: Wer so einer ist und eine Drohne trifft, bekommt ihren Groll.
func _npc_shooter(shooter) -> bool:
	if shooter == null or not is_instance_valid(shooter) or not (shooter is Node3D):
		return false
	if shooter.has_method("set_disguised") or shooter.get("weapon_name") == null or shooter.get("persuaded_by") != null:
		return false
	return _feind(shooter)


## Gehört dieser Knoten (oder einer seiner Eltern) zu einer Drohne?
func _is_drone_node(node: Node) -> bool:
	var current: Node = node
	while current != null:
		if current == self or _by_node.has(current):
			return true
		current = current.get_parent()
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _alive_person(person) -> bool:
	return person != null and is_instance_valid(person) and not person.is_dead and not person.is_down \
		and not person.displaced


## Wo ein Ziel für Sicht, Abstand und Zielen steht: walker.presence_point() – für Insassen der Wagen, sonst die
## Füße. Dieselbe Regel wie npc_combat._presence.
static func _presence(target) -> Vector3:
	if target.has_method("presence_point"):
		var at: Vector3 = target.presence_point()
		return at
	var pos: Vector3 = target.global_position
	return pos


## Sitzt das Ziel in einem Wagen (Auto, Flugwagen)?
static func _riding(target) -> bool:
	return target.get("in_vehicle") != null


static func _count_down(timers: Dictionary, delta: float) -> void:
	for key in timers.keys():
		if not is_instance_valid(key):
			timers.erase(key)
			continue
		timers[key] -= delta
		if timers[key] <= 0.0:
			timers.erase(key)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): FLUGSTREIFEN ÜBER NETZ
# ==============================================================================
## Host: net_rows (FORMAT, einmal je Takt), net_alive_ids (MANIFEST obj.drone), net_snapshot_start (Startpaket: DRONE_SPAWN aller
## Spiel-ID-Streifen), net_resend (NEED einer Spiel-ID). Mitspieler: set_puppet_mode(true) bei GO, puppet_pose je Bild aus der Glättung,
## puppet_step je Bild nach allen Posen, net_spawn/net_gone aus DRONE_SPAWN/DRONE_GONE. Der Mitspieler rechnet KEINE Logik: kein Scan,
## kein Schuss (Schüsse kommen als SHOT aus 3a), keine Landeentscheidung, keine Explosion (EXPLODE aus 3a), kein Ersatz, keine Besatzung.
## Nutzlast O_DRONE (7 B, VERTRAG 3.3): u8 state · u8 Flags · u8 Waffen-Gier · s8 Waffen-Neigung ×80 · u8 Scanner-Gier · s8 Scanner-Neigung
## ×80 · u8 Leben×255. Gier/Neigung = Weltrichtung der −Z-Achse des Pivots (Gier wie rotation.y: atan2(−x, −z)).
## Das Modul selbst ist beim Mitspieler PROCESS_MODE_DISABLED (main.NET_CLIENT_OFF) – Tweens, Partikel und EngineFailure stünden darunter
## still. Darum hängen Drohnenknoten, Funken und Wracks beim Mitspieler unter _net_fx (eigener PROCESS_MODE_PAUSABLE).

const NET_O_DRONE := 1            # = NetSnapshot.O_DRONE (FORMAT, VERTRAG 3.3)
const NET_PAYLOAD := 7
const NET_F_DUTY := 1             # Einsatzleuchte im Takt (genau der on_duty-Ausdruck aus _apply_beam)
const NET_F_CONE := 2             # Scan-Kegel sichtbar
const NET_F_OFFICERS := 4         # Besatzung an Bord: kein Fahrzeug-Scanner
const NET_F_LANDED := 8           # Gelandet-Look (Unterbodenleuchte auf Bodenreichweite)
const NET_F_LEAVING := 16         # fliegt ohne Besatzung ab
const NET_F_CRASH := 32           # Absturz: Funken
const NET_F_CHARGE := 64          # lädt einen Schuss auf (Leuchtkugel an der Mündung)
const NET_GONE_CRASH := 1         # DRONE_GONE Grund 1 = abgestürzt (Wrack)
const NET_HIDE_MS := 2500         # Mitspieler: so lange ohne Pose → ausgeblendet (Spur veraltet = außerhalb des Interesses)


# --- Host ---------------------------------------------------------------------

## Eine Zeile je wacher (oder abstürzender) Streife mit ID: [Art, ID, Lage, Nutzlast]. FORMAT leert out und ruft einmal je Takt.
func net_rows(out: Array) -> void:
	for d in drones:
		if d.net_id == 0 or not is_instance_valid(d.node):
			continue
		if d.asleep and d.state < State.CRASH:
			continue
		out.append([NET_O_DRONE, d.net_id, d.node.global_transform, _net_payload(d)])


## IDs aller Streifen, die es beim Host gibt (MANIFEST obj.drone): fehlt eine Aufbau-ID, nimmt der Mitspieler sie weg.
func net_alive_ids() -> Array:
	var ids: Array = []
	for d in drones:
		if d.net_id != 0 and is_instance_valid(d.node):
			ids.append(d.net_id)
	return ids


## Startpaket (GO): DRONE_SPAWN für jede Streife mit Spiel-ID (Ersatz, Mission) – Aufbau-Streifen hat der Mitspieler selbst.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for d in drones:
		if is_instance_valid(d.node) and NetIds.is_runtime(d.net_id):
			net_bus.call("drone_spawn", d, d.node.global_position, d.node.rotation.y, d.crew, 1 if d.route != null else 0)


## NEED einer Spiel-ID (FORMAT, falls gewünscht): DRONE_SPAWN dieser einen Streife erneut. false = unbekannt.
func net_resend(id: int) -> bool:
	if net_bus == null or id == 0:
		return false
	for d in drones:
		if d.net_id == id and is_instance_valid(d.node):
			net_bus.call("drone_spawn", d, d.node.global_position, d.node.rotation.y, d.crew, 1 if d.route != null else 0)
			return true
	return false


func _net_payload(d: Drone) -> PackedByteArray:
	var p := PackedByteArray()
	p.resize(NET_PAYLOAD)
	p.encode_u8(0, clampi(d.state, 0, 255))
	var fl := 0
	if d.state == State.SCAN or d.oscan or d.state == State.ENGAGE or d.state >= State.LAND or d.alert_time > 0.0:
		fl |= NET_F_DUTY
	if d.cone != null and is_instance_valid(d.cone) and d.cone.visible and (d.scanner == null or d.scanner.visible):
		fl |= NET_F_CONE
	if d.officers:
		fl |= NET_F_OFFICERS
	if d.underglow != null and is_instance_valid(d.underglow) and d.underglow.omni_range < 5.0:
		fl |= NET_F_LANDED
	if d.leaving:
		fl |= NET_F_LEAVING
	if d.state == State.CRASH:
		fl |= NET_F_CRASH
	if d.chargegun != null and bool(d.chargegun.charging):
		fl |= NET_F_CHARGE
	p.encode_u8(1, fl)
	var g := _net_dir_code(d.gun)
	p.encode_u8(2, g.x)
	p.encode_s8(3, g.y)
	var s := _net_dir_code(d.scanner)
	p.encode_u8(4, s.x)
	p.encode_s8(5, s.y)
	p.encode_u8(6, clampi(roundi(d.health / _full_health(d) * 255.0), 0, 255))
	return p


## Weltrichtung der −Z-Achse eines Pivots als (u8 Gier, s8 Neigung ×80)
static func _net_dir_code(pivot: Node3D) -> Vector2i:
	if pivot == null or not is_instance_valid(pivot) or not pivot.is_inside_tree():
		return Vector2i(0, -126)
	var dir := -pivot.global_transform.basis.z
	var length := dir.length()
	if length < 0.0001:
		return Vector2i(0, -126)
	dir /= length
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := asin(clampf(dir.y, -1.0, 1.0))
	return Vector2i(roundi(fposmod(yaw, TAU) / TAU * 256.0) & 255, clampi(roundi(pitch * 80.0), -127, 127))


# --- Mitspieler -------------------------------------------------------------------

## GO beim Mitspieler (FORMAT, main._net_client_world): ab hier nur noch Bild. Was vor GO lokal lief (Scan, Ladung, Landung, Spursperre,
## Fensterläufe), wird aufgeräumt; lokal entstandene Ersatzstreifen (Spiel-ID ohne DRONE_SPAWN) gehören nicht zur Host-Welt und gehen.
## Alle Streifen sind bis zur ersten Pose verborgen (eine Aufbau-Streife steht sonst an ihrem Startplatz, während die echte woanders fliegt).
func set_puppet_mode(on: bool) -> void:
	_net_mode = on
	if not on:
		return
	var holder := _net_fx_node()
	for d in drones.duplicate():
		if not is_instance_valid(d.node):
			drones.erase(d)
			continue
		if NetIds.is_runtime(d.net_id) and not d.net_spawned:
			_net_drop(d)
			continue
		_net_reset(d)
		if d.node.get_parent() != holder:
			d.node.reparent(holder, true)
		_net_hide(d)
	_respawns.clear()
	_threats.clear()


## DRONE_SPAWN: eine Streife mit Spiel-ID des Hosts nachbauen (ohne Kurswahl und ohne Würfe aus _rng-Folgen des Hosts – hier zählt nur das
## Bild). Bis zur ersten Pose verborgen.
func net_spawn(id: int, pos: Vector3, yaw: float, crew: int, _flags := 0) -> void:
	if id == 0:
		return
	var have := _net_drone(id)
	if have != null:
		if have.net_spawned:
			return   # doppelt (Startpaket + NEED)
		_net_drop(have)   # lokal entstanden und zufällig gleiche ID: weg
	var d := Drone.new()
	d.phase = _rng.randf() * TAU
	d.health = Config.POLICE_DRONE_HEALTH
	d.cruise = Config.POLICE_DRONE_SPEED.x
	_build_model(d)
	d.node.reparent(_net_fx_node(), false)
	d.node.global_position = pos
	d.node.rotation.y = yaw
	d.yaw = yaw
	d.heading = Vector3(-sin(yaw), 0.0, -cos(yaw))
	d.altitude = pos.y
	d.flughoehe = pos.y
	d.crew = crew
	d.net_spawned = true
	drones.append(d)
	_by_node[d.node] = d
	NetIds.assign(d, id)
	_net_hide(d)


## DRONE_GONE: Streife weg. why 1 = abgestürzt: liegen bleibt ein Wrack wie beim Host (destruction._on_car_wrecked, Feuer, Rauch) – die
## Explosion kam schon als EXPLODE. quiet (weit weg): ohne Wrack und ohne Fx.
func net_gone(id: int, why := 0, quiet := false) -> void:
	var d := _net_drone(id)
	if d == null:
		return
	if why == NET_GONE_CRASH and not quiet and is_instance_valid(d.node) and d.node.visible:
		drones.erase(d)
		_by_node.erase(d.node)
		NetIds.release(id)
		_net_reset(d)
		if _net_wreck(d):
			return
		if is_instance_valid(d.node):
			d.node.queue_free()
		return
	_net_drop(d)


## Streife zur ID (registriert über NetIds; Rückfall: Liste)
func net_find(id: int) -> Object:
	return _net_drone(id)


## Je Bild aus der Glättung (FORMAT): Lage, Drehung und Nutzlast der neueren Probe.
func puppet_pose(obj, pos: Vector3, rot: Quaternion, payload: PackedByteArray) -> void:
	var d := obj as Drone
	if d == null or not is_instance_valid(d.node):
		return
	d.net_seen_ms = Time.get_ticks_msec()
	if _net_fx != null and d.node.get_parent() != _net_fx:
		d.node.reparent(_net_fx, false)
	var basis := Basis(rot.normalized())
	d.node.global_transform = Transform3D(basis, pos)
	if d.asleep:
		d.asleep = false
		d.node.visible = true
	var fwd := -basis.z
	if Vector2(fwd.x, fwd.z).length() > 0.05:
		d.heading = Vector3(fwd.x, 0.0, fwd.z).normalized()
		d.yaw = atan2(-fwd.x, -fwd.z)
	if payload.size() < NET_PAYLOAD:
		return
	var state := clampi(payload.decode_u8(0), 0, State.LIFT)
	var fl := payload.decode_u8(1)
	if state == State.CRASH and d.state != State.CRASH:
		_net_crash_begin(d)
	d.state = state
	d.net_flags = fl
	d.health = float(payload.decode_u8(6)) / 255.0 * _full_health(d)
	if state == State.CRASH:
		return
	d.leaving = (fl & NET_F_LEAVING) != 0
	d.alert_time = 1.0 if (fl & NET_F_DUTY) != 0 else 0.0   # _apply_beam liest daraus das Blaulicht (zusammen mit dem Zustand)
	var officers := (fl & NET_F_OFFICERS) != 0
	if officers != d.officers:
		d.officers = officers
		if d.scanner != null and is_instance_valid(d.scanner):
			d.scanner.visible = not officers
	var landed := (fl & NET_F_LANDED) != 0
	if d.underglow != null and is_instance_valid(d.underglow) and (d.underglow.omni_range < 5.0) != landed:
		_set_landed_look(d, landed)
	_net_aim(d, d.gun, payload.decode_u8(2), payload.decode_s8(3))
	if not officers:
		_net_aim(d, d.scanner, payload.decode_u8(4), payload.decode_s8(5))


## Je Bild nach allen Posen (FORMAT): Blaulicht-Takt, Kegel, Ladekugel, Absturz-Funken; Streifen ohne Pose blenden aus.
func puppet_step(delta: float) -> void:
	_time += delta
	var now := Time.get_ticks_msec()
	for d in drones:
		if not is_instance_valid(d.node):
			continue
		if not d.asleep and now - d.net_seen_ms > NET_HIDE_MS:
			_net_hide(d)
		if d.asleep:
			continue
		if d.state == State.CRASH:
			_net_crash_step(d, delta)
			continue
		var want := 0.0
		if (d.net_flags & NET_F_CONE) != 0:
			want = 1.0 if d.state == State.SCAN or d.state == State.ENGAGE else 0.8
		d.beam = lerpf(d.beam, want, minf(1.0, 3.0 * delta))
		_apply_beam(d)
		_net_charge_step(d, delta)


func _net_fx_node() -> Node3D:
	if _net_fx == null or not is_instance_valid(_net_fx):
		_net_fx = Node3D.new()
		_net_fx.name = "NetPuppets"
		_net_fx.process_mode = Node.PROCESS_MODE_PAUSABLE   # das Modul ist DISABLED; Tweens/Partikel/EngineFailure laufen hier
		add_child(_net_fx)
	return _net_fx


func _net_drone(id: int) -> Drone:
	if id == 0:
		return null
	var found := NetIds.find(id) as Drone
	if found != null and drones.has(found):
		return found
	for d in drones:
		if d.net_id == id:
			return d
	return null


func _net_hide(d: Drone) -> void:
	d.asleep = true
	d.net_seen_ms = 0
	if is_instance_valid(d.node):
		d.node.visible = false
	if d.rotor != null and is_instance_valid(d.rotor):
		d.rotor.stream_paused = true


## Was die lokale Logik an der Streife hängen hatte, weg (ohne Meldungen, ohne Zufall aus Host-Folgen)
func _net_reset(d: Drone) -> void:
	if d.laser != null and is_instance_valid(d.laser):
		d.laser.queue_free()
	d.laser = null
	if d.oscan:
		_end_officer_scan(d, false)
	d.oscan = false
	_charge_end(d)
	_lane_block_off(d)
	if d.rack != null:
		d.rack.free_all()
		d.rack = null
	d.target = null
	d.hunt = null
	d.land_job = {}
	d.landing = null
	d.provoked.clear()


func _net_drop(d: Drone) -> void:
	drones.erase(d)
	if is_instance_valid(d.node):
		_by_node.erase(d.node)
	NetIds.release(d.net_id)
	_net_reset(d)
	if is_instance_valid(d.node):
		d.node.queue_free()


## Pivot auf die gemeldete Weltrichtung drehen (über _point_at: nie Up parallel zur Blickrichtung)
func _net_aim(d: Drone, pivot: Node3D, yaw_code: int, pitch_code: int) -> void:
	if pivot == null or not is_instance_valid(pivot) or not pivot.is_inside_tree():
		return
	var yaw := float(yaw_code) / 256.0 * TAU
	var pitch := float(pitch_code) / 80.0
	var dir := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	_point_at(pivot, pivot.global_position + dir * 10.0, d)


## Ladestoß der Bordwaffe als Bild (Leuchtkugel, Ladeton) – der Schuss selbst kommt als SHOT
func _net_charge_step(d: Drone, delta: float) -> void:
	if (d.net_flags & NET_F_CHARGE) == 0:
		if d.chargegun != null and bool(d.chargegun.charging):
			_charge_end(d)
		return
	var cfg: Variant = _stats.get("charge")
	if not (cfg is Dictionary) or _combat == null or not _combat.has_method("_charge_feedback") \
			or d.muzzle == null or not is_instance_valid(d.muzzle):
		return
	if d.chargegun == null:
		d.chargegun = CombatScript.Gun.new()
	var gun = d.chargegun
	if not gun.charging:
		gun.charging = true
		gun.charge = 0.0
		gun.charged_played = false
	gun.charge = minf(gun.charge + delta / maxf(float((cfg as Dictionary).get("time", 1.0)), 0.1), 1.0)
	_combat._charge_feedback(gun, _stats, d.muzzle.global_position)


## Absturz beginnt (Zustand CRASH in der Nutzlast): Lichter aus, sterbender Antrieb (nur Blitze – die Lage kommt vom Host), Fallton, Rauch.
## KEIN _explode, keine Tötung, kein Ersatz.
func _net_crash_begin(d: Drone) -> void:
	_net_reset(d)
	_set_landed_look(d, false)
	for lamp in d.blinkers:
		if is_instance_valid(lamp):
			lamp.visible = false
	if d.beacon != null and is_instance_valid(d.beacon):
		d.beacon.visible = false
	if d.spot != null and is_instance_valid(d.spot):
		d.spot.visible = false
	if d.cone != null and is_instance_valid(d.cone):
		d.cone.visible = false
	if d.rotor != null and is_instance_valid(d.rotor):
		d.rotor.stop()
	var pos := d.node.global_position
	if pos.y - _boden_unter(pos) >= 1.2 and d.node.get_node_or_null(EngineFailure.NODE_NAME) == null:
		var failure = EngineFailure.new()
		failure.mid = 0.0
		d.node.add_child(failure)
		_play_fall(d)
	Fx.smoke_plume(d.node, Vector3.ZERO, 0.6)
	d.spark_time = 0.0


func _net_crash_step(d: Drone, delta: float) -> void:
	var failure = d.node.get_node_or_null(EngineFailure.NODE_NAME)
	if failure != null:
		failure.fall_step(delta)   # nur für Stottern und Kurzschluss-Blitze; die Strecke rechnet der Host
	d.spark_time -= delta
	if d.spark_time <= 0.0:
		d.spark_time = 0.12
		Fx.sparks(_net_fx_node(), d.node.global_position, Color(1.0, 0.6, 0.2), 4, 3.0)


## Wrack wie beim Host (_crash): Rumpf auf den Boden darunter, verkohlt, brennt, hüpft. Lokal beim Mitspieler (traffic.wrecks des
## Mitspielers), der Müllwagen räumt es über garbage_trucks.net_beam weg.
func _net_wreck(d: Drone) -> bool:
	var hull := d.node.get_node_or_null("Hull") as Node3D
	var destruction = _combat.get("destruction") if _combat != null else null
	if hull == null or destruction == null or not destruction.has_method("_on_car_wrecked"):
		return false
	var pos := d.node.global_position
	var boden := _boden_unter(pos)
	d.node.global_position = Vector3(pos.x, minf(pos.y, boden + PoliceLanding.BODY_HALF), pos.z)
	hull.reparent(_net_fx_node(), true)
	var yaw: float = hull.rotation.y
	hull.rotation = Vector3(randf_range(-0.25, 0.25), yaw, randf_range(-0.35, 0.35))
	hull.set_meta("wreck_floor", boden)
	destruction._on_car_wrecked(hull)
	d.node.queue_free()
	return true
