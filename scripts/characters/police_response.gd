extends Node
## police_response.gd – Wo geschossen wird, kommt die Polizei hin.
## Anders als die Fahndung (notoriety.gd) zählt hier nicht, WER etwas tut, sondern WO: Jeder gemeldete
## Schuss und jede Explosion heizt die Stelle auf, an der sie passiert – gleich, ob ein Agent, ein Punk
## oder die Miliz abdrückt. Nahe beieinander liegende Schüsse gehören zur selben Stelle (RESPONSE_MERGE_RANGE),
## so entsteht aus einem Schusswechsel EIN Tatort statt zwanzig Einzelmeldungen.
##
## Stufen (Config.RESPONSE_STAGE_HEAT), sie steigen mit der Hitze und fallen erst, wenn eine Weile Ruhe ist:
##   1 STREIFE         2 Beamte aus der Nähe gehen nachsehen, ein Streifenwagen fährt hin (Blaulicht an)
##   2 POLIZEIEINSATZ  4 Beamte, 2 Wagen, Drohnen in der Nähe werden umgelenkt
##   3 GROSSEINSATZ    7 Beamte aus der halben Stadt, 4 Wagen, Drohnen aus weiter Entfernung
## Eine EXPLOSION springt sofort auf Stufe 2: Sie ist der lauteste Einzelvorfall der Stadt, und die
## Polizei ist danach sofort da und untersucht die Stelle.
##
## Angekommen wird NICHT selbst geschossen: npc_combat.gd führt jedes Gefecht. Der Beitrag dieser Datei ist
## die Anfahrt – Beamte laufen mit gezogener Waffe hin, Streifenwagen bekommen über road_router.gd eine echte
## Route durchs Straßenraster, Drohnen biegen an der nächsten Kreuzung zum Tatort ab. Steht die Polizei erst
## einmal dort, greift sie von allein ein – gegen jeden NPC, der gerade geschossen hat (npc_combat._police_pursues).
## Ist es still geworden, untersuchen die Beamten den Tatort noch RESPONSE_SEARCH_TIME Sekunden: Sie
## verteilen sich um die Stelle, schauen sie an, gehen ein paar Schritte weiter und suchen mit dem
## Spurenlaser (scan_laser.gd, derselbe wie bei den Personenkontrollen) den Boden ab. Danach rücken sie ab
## und sind wieder ganz normale Passanten.
##
## ZUGRIFF (Sturm auf ein Gebäude): Steht ein GESUCHTER Agent in einem Haus, geht die Polizei hinein.
## Bis hierher tat sie das nie - gemessen an einem Agenten im 1. OG bei Fahndungsstufe 3: In 60 s stand kein
## einziger Beamter im Haus, dafür zwei 22-25 m davor und feuerten hinauf. Drei Gründe, alle drei hier:
##   1. Dieser Einsatz kannte nur die Straße. _ground_at() rastet jeden Tatort auf Straßenhöhe ein,
##      _may_dispatch wirft jeden Beamten mit mehr als FLOOR_TOLERANCE Höhenunterschied weg, _ring_point
##      verteilt die Plätze auf dem Gehweg - ein Ziel IM Haus kam in dieser Datei gar nicht vor.
##   2. npc_combat._firing_spot hält zu jedem Ziel ÜBER dem Schützen waagerecht Abstand (MAX_UP_ANGLE) und
##      zog die Beamten alle 0,6 s wieder vors Haus zurück (dagegen das Merkmal "storming", _led_by_raid).
##   3. Eine Razzia mit Aufzug und Etagenplan gibt es zwar (faction_squads.gd) - aber nur aus der EINEN
##      Polizeizentrale. Gemessen lag sie 386 m vom Tatort entfernt; nach 60 s war der Trupp noch 215 m weg.
## Der Zugriff nimmt deshalb die Beamten, die ohnehin schon da sind (RAID_RANGE), führt sie durch eine Tür
## (Haustür oder Zusatzeingang), mit dem Aufzug auf die Etage des Gesuchten und dort auf ihn zu. Geschossen
## wird wie immer von npc_combat.gd. Höchstens RAID_TEAM Beamte je Haus und RAID_MAX Häuser gleichzeitig.
## KELLER (Etappe 4, 2026-10-20): Steht der Gesuchte im Keller (intern 28/29, levels.gd), fährt der Zugriff dorthin – ride() nimmt
## jede Haltestelle (is_stop), und der Rest hier vergleicht nur „gleiche Etage“ bzw. „> 0 = nicht Erdgeschoss“, das stimmt auch
## für Keller. VERSIEGELTE HÄUSER (Nutzer: „manche Gebäude nur durch Tunnel zu erreichen“): Die Polizei nimmt nur Straßentüren
## (keine Kiosks, keine Tunnel, final.md E5). Hat das Haus keine offene (building_interiors.all_sealed), gibt es keinen Eingang
## (_door_points leer) – der Zugriff wird gar nicht erst begonnen und das Haus RAID_BLOCK_TIME gesperrt: kein Anlauf je Takt.
##
## Rechenlast: vier Takte je Sekunde, dazwischen laufen nur die Laser mit (höchstens zwei in der ganzen
## Stadt). Die Suche nach freien Kräften läuft nur, wenn ein Tatort wirklich jemanden braucht, und dann
## höchstens alle RESPONSE_CALL_PAUSE Sekunden je Tatort.
##
## BESATZUNGEN (Plan „Flugstreife, Streifenwagen und Bulli mit Besatzung“, Paket P4, 2026-10-21; Nutzer: „polizei autos können
## stoppen und es können polizisten aussteigen … es gibt polizei bullies, da können bis zu 8 polizisten drin sitzen“): Die Wagen
## bringen ihre Beamten jetzt selbst mit. Wer drinsitzt, wie viele es sind und wer wie aussteigt, führt police_crews.gd (Knoten
## „PoliceCrews“, nur dynamisch angesprochen – fehlt er oder ist er abgeschaltet, läuft dieser Einsatz genau wie vor dem Umbau).
##   Stufe        Streifenwagen              Flugstreifen                       Bulli                         Fußbeamte
##   1 PATROL     1, am Bordstein 1–2 aus    –                                  –                             2 − Besatzung
##   2 RESPONSE   2 (alle steigen aus)       alle umlenken + 1 landet           –                             4 − Besatzung
##   3 MAJOR      3                          umlenken + 2 landen (FLY_LANDERS)  1 (VAN_RANGE, sonst Nachschub) 7 − Besatzung
## BESATZUNG VOR FUSSBEAMTEN: Erst werden Wagen angefordert, dann Fußbeamte nur noch für den Rest (RESPONSE_OFFICERS minus
## Beamte am Tatort minus crews.pending_for). Kein Fahrer bleibt sitzen (Nutzer 2026-10-21: „auto brauchen keinen fahrer“) – „sie können
## aber auch in den autos bleiben und von da schießen. das müssen sie selbst entscheiden“: OB gekämpft wird und von wo, entscheidet
## die Besatzung selbst (police_crews.decide, gefragt von npc_combat und police_drones), hier wird nur bestellt.
## Ausgestiegene meldet police_crews über adopt() am Tatort an (Meta crew_of bleibt). Ist der Einsatz vorbei, gehen sie über
## crews.return_member zum Wagen zurück statt _stand_down, und der Wagen fährt (leave_curb) bzw. hebt ab (release_landing) erst,
## wenn crews.ready_to_leave gilt (_update_departures). ZUGRIFF: Steht ein Bulli am Tatort, stürmt zuerst seine Besatzung
## (RAID_TEAM_VAN), Fußbeamte füllen nur auf. MEISTGESUCHT: höchstens WANTED_VAN_MAX Bullis im Modus „fight“ (_update_wanted).

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const Districts = preload("res://scripts/data/districts.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const PolicePatrol = preload("res://scripts/characters/police_patrol.gd")   # _on_sidewalk: wen ein Beamter zu Fuß erreicht

## Waffenarten, die man auf der Straße hört. combat.shots_fired meldet JEDEN Waffeneinsatz – das Signal
## steht in combat._update_firing VOR der Fallunterscheidung, also auch beim Persuadertron, beim Medikit,
## beim Chromotap und beim Ablegen einer Mine. Wer jemanden überzeugt, ruft damit keine Streife herbei.
## Der Chromotap ist seit 2026-10-19 ein Zeitblasen-Projektor (kind "timebubble", time_bubbles.gd) und zählt wie das Stasisfeld
## als leise: Kein Knall ruft die Streife, gesehen wird der Angriff trotzdem (combat._report_attack, Sichtkegel).
const LOUD_KINDS := ["bullet", "laser", "lance", "graviton", "rocket", "flame", "mace"]

const Vision = preload("res://scripts/characters/vision.gd")
const BODY_CALL_HEAT := 1.0    # jeder weitere Anruf zu einem schon gemeldeten Toten (report_body)
const DEATH_SEEN_RAYS := 12    # _death_seen: Sichtstrahlen je Mord (einmal je Toten)
## Ein Anruf (gemeldeter Toter, gesehener Mord) hebt die Stelle auf mindestens Stufe-1-Schwelle + so viele Sekunden Abkühlung
## (_alert). RESPONSE_KILL_HEAT ist GENAU die Schwelle, und _update_spot kühlt VOR der Stufenwahl ab: 3,0 - 1,1 * 0,25 = 2,725
## -> Stufe 0, der Tatort verlosch nach 2,5 s, und trotz „POLICE ALERTED“ kam niemand. Eine Sekunde übersteht auch ein Ruckler.
const CALL_MARGIN := 1.0
## SCHIESSEREI IN DER NÄHE (fight_near): Wo es eben laut war, geht niemand zu einem Toten und sieht nach (Nutzer 2026-10-11:
## „dieses Verhalten ist aber nur wenn es keine schiesserei grad gibt“ – bystanders._discover_bodies). Gemerkt werden die
## letzten lauten Schüsse (_is_loud, auch die der Polizei) und Explosionen, nahe beieinander als EINE Stelle.
const FIGHT_QUIET_RANGE := 35.0   # so weit reicht eine Schießerei (waagerecht)
const FIGHT_QUIET_MS := 10000     # so lange nach dem letzten Schuss gilt es dort als Schießerei
const NOISE_MERGE := 8.0          # Schüsse näher als das sind dieselbe Stelle
const NOISE_MAX := 24

const TICK := 0.25             # viermal je Sekunde – schneller muss eine Anfahrt nicht nachgeführt werden
const REPATH := 0.9            # so oft bekommt ein anrückender Beamter sein Ziel neu gesetzt
const LOOK_AROUND := Vector2(2.5, 6.0)  # Pause, bis ein Beamter am Tatort ein paar Schritte weitergeht
const SCAN_CHANCE := 0.45      # so oft wird aus dem Weitergehen eine Spurensuche mit dem Laser
const SCAN_GROUND := 0.55      # Höhe, über die der Laser am Boden streicht (Personenscan: Körpergröße)
const LASER_FADE := 0.3        # Ein- und Ausblenden des Lasers in Sekunden (wie police_patrol.gd)
const FLOOR_TOLERANCE := 2.5   # wer mehr als das über oder unter dem Tatort steht, ist auf einer anderen Etage
const SOUND_PAUSE := 2.0       # Mindestabstand zwischen zwei Polizei-Durchsagen
const BANNER_PAUSE := 8.0      # ... und zwischen zwei HUD-Meldungen desselben Tatorts
const TRAVEL_TIMEOUT := 40.0   # kommt ein Beamter so lange nicht an, gibt er auf (versperrter Weg)
const GOLDEN_ANGLE := 2.399963 # ~137,5° – die Plätze rund um den Tatort verteilen sich damit von selbst
## So oft schaut ein Beamter am Tatort, wen er scannen sollte (sweep_scans.find_target läuft über alle wachen Figuren) – wie
## faction_squads.SWEEP_SCAN_TICK. Je Beamter versetzt (_assign): Bei drei Tatorten zu sieben Mann liefen sonst alle 21 Suchen
## im selben Takt-Bild, viermal je Sekunde.
const SWEEP_LOOK := 0.5

## --- ZUGRIFF ---------------------------------------------------------------------------------------
## Zwei Takte je Sekunde statt vier: Tür, Aufzug und Etage sind Zustände der WELT, keine Bilder - zwischen
## zwei Laufbefehlen liegen ohnehin RAID_REPATH Sekunden. Der halbe Takt des Tatorts spart bei zwei Trupps
## zu acht Figuren die Hälfte aller Abfragen von building_interiors.
const RAID_TICK := 0.5
## Vier Beamte je Haus (wie ein Fahndungstrupp, faction_squads.FACTIONS) und zwei Häuser gleichzeitig: Jede
## wache Figur kostet gemessen 0,26 ms, acht Stürmer sind gut 2 ms - mehr passt neben Tatort, Drohnen und
## Verkehr nicht in die 16,6 ms eines Bildes.
const RAID_TEAM := 4
const RAID_MAX := 2
const RAID_RANGE := 80.0       # so weit her kommen die Stürmer (Luftlinie zur nächsten Tür)
const RAID_CALL_PAUSE := 3.0   # Pause zwischen zwei Nachforderungen je Zugriff
const RAID_REPATH := 1.2       # so oft bekommt ein Stürmer sein Ziel neu gesetzt
const RAID_DOOR_TIME := 40.0   # steht so lange niemand im Haus, wird der Zugriff abgeblasen (Tür versperrt)
## Notausgang wie bei den Fahndungstrupps (Config.SQUAD_STRAY_TIME = 25 s): Wer so lange nicht auf die
## gewünschte Etage kommt (Aufzug verpasst, im Gefecht aufgehalten), wird vor die Tür gesetzt - von oben
## führt ohne Aufzug kein Weg herunter, und auf der Etagen-Karte liegt kein Punkt der Stadt.
const RAID_STRAY_TIME := 22.0
## Dasselbe für den Weg ZUR Tür, mit der Zahl des Tatorts (TRAVEL_TIMEOUT): Wer der Tür 40 s lang nicht
## näher kommt (RAID_GAIN), kommt gar nicht hinein. Gemessen ohne diese Grenze (Dach-Szenario, 100 s): Ein angeforderter Beamter stand
## 85 s bewegungslos 51 m vor der Tür - Pfad aus 22 Punkten, Ziel erreichbar, trotzdem 0,00 m/s. Das
## Einfrieren selbst trifft in dieser Stadt auch gewöhnliche Passanten (Kontrollgruppe: bis 114 s am Stück),
## nur befreien die sich selbst (pedestrian._stuck_time -> _pick_new_target) - einem Stürmer ist genau das
## abgeschnitten, weil controlled = true diese Rettung abschaltet und npc_combat._led_by_raid ihm bewusst
## keinen Laufbefehl gibt. Ohne Grenze blieb sein Platz im Trupp für immer besetzt (3 statt 4 Mann), und die
## Figur blieb durch wake(RAID_WAKE) die ganze Zeit wach: 0,26 ms je Bild für einen, der nie ankommt.
const RAID_TRAVEL_TIME := 40.0
## Was als Fortschritt zählt: zwei Meter näher an der Tür als beim besten Stand bisher. Nicht die reine
## Reisezeit, sondern der ausbleibende Fortschritt lässt die Uhr laufen - sonst flog ein Beamter, der sich
## nach 18 s Stillstand gerade befreit hatte und lief, 9 s vor der Tür aus dem Trupp (gemessen, Beamter 160:
## eingefroren 70 m vor dem Haus, nach dem Ausweichpunkt wieder 3,5 m/s).
const RAID_GAIN := 2.0
## Davor der billigere Versuch: ein Ziel ein paar Meter zur Seite - genau die Rettung, die ein Passant sich
## selbst gibt. Löst sie die Blockade, ist der Platz im Trupp gar nicht erst verloren.
const RAID_NUDGE_TIME := 5.0   # so lange ohne Fortschritt, dann ein Ausweichpunkt
const RAID_NUDGE_HOLD := 2.0   # so lange gilt er, bevor es wieder zur Tür geht
const RAID_NUDGE_RANGE := 4.0  # so weit zur Seite (zwei Schrittlängen mehr als der Ausweichradius)
const RAID_PROGRESS := 0.6     # weniger Weg zwischen zwei Takten zählt nicht als Fortschritt
## So lange wird ein Beamter, der es nicht zur Tür geschafft hat, nicht wieder angefordert. Ohne die Pause
## stünde derselbe Steckengebliebene nach RAID_CALL_PAUSE wieder im Trupp - er ist ja der Nächste am Haus.
const RAID_REST_TIME := 90.0
const RAID_TIMEOUT := 210.0    # Notbremse je Haus: danach nur noch hinaus (faction_squads: 180 s je Gebäude)
const RAID_WAKE := 8.0         # so lange bleibt ein Stürmer nach jedem Takt mindestens wach
const RAID_DOOR_DEPTH := 1.6   # so weit hinter der Fassadenebene liegt der Zielpunkt "drinnen"
## Sperrzeit für ein Haus, in das niemand hineinkam. Ohne sie stünde der Gesuchte weiter drin, der nächste
## Takt begnönne denselben Zugriff, und vier Beamte liefen alle RAID_DOOR_TIME Sekunden zur selben
## unerreichbaren Tür und wieder weg. Dieselbe Sperre, nur mit RAID_CALL_PAUSE, bremst die Suche nach
## Beamten: Ist gerade keiner in der Nähe, wird nicht zweimal je Sekunde die ganze Stadtbevölkerung geprüft.
const RAID_BLOCK_TIME := 60.0

## --- BESATZUNGEN (siehe Kopf; Gegenstück police_crews.gd, police_drones.gd, traffic.gd) ------------------------------
const FLY_LANDERS := [0, 0, 1, 2]   # Flugstreifen je Stufe, die landen und ihre Besatzung absetzen (umgelenkt wird wie bisher)
const LAND_TRIES := 4               # so oft fragt ein Tatort höchstens nach einer Landung (scheitert sie, nicht endlos neu)
const VAN_STAGE := 3                # ab dieser Stufe kommt ein Bulli
const VAN_RANGE := 260.0            # so weit her wird ein Bulli aus dem Verkehr geholt, sonst bringt ihn der Nachschub
const VAN_TRIES := 2                # so oft versucht ein Tatort, einen Bulli zu bekommen
## Eigens eingesetzte Bullis (traffic.spawn_service) gleichzeitig in der Stadt. Danach fahren sie als gewöhnlicher Verkehr
## weiter und stehen dem nächsten Einsatz in VAN_RANGE zur Verfügung – ohne Grenze wüchse der Verkehr mit jedem Großeinsatz.
const VAN_SPAWN_MAX := 4
## Zugriff mit Bulli: so viele Stürmer, Besatzung zuerst (Plan §3). Sechs wache Stürmer sind ~1,6 ms – so viel wie heute vier
## Stürmer plus die beiden Fußbeamten, die dafür nicht angefordert werden.
const RAID_TEAM_VAN := 6
const RAID_VAN_WAIT := 20.0         # so lange werden Plätze für noch aussteigende Bulli-Leute frei gehalten
const CREW_REPATH := 2.5            # Laufbefehle der Besatzung am Tatort: seltener und nur mit Marke (walker.path_token)
const CREW_PENDING_MAX := 25.0      # so lange zählt ein bestellter, noch nicht ausgeladener Besatzungs-Auftrag (_crew_pending)
const CREW_QUERY_MS := 400         # Rückfall-Wegsuche der Besatzung, wenn der gemeinsame Eimer leer ist (_path_token)
const DEPART_TIMEOUT := 60.0        # spätestens dann fährt/fliegt ein Wagen ohne die Fehlenden ab (police_crews: 40 s)
const DRONE_CRASH := 3              # police_drones.State.CRASH (Werte 0–3 sind vertraglich fest, minimap/combat_mode)
## MEISTGESUCHT (notoriety Stufe 3): ein Bulli im Modus „fight“ zum ungefähren Aufenthaltsort (wie faction_squads mit TIP_ERROR)
const WANTED_VAN_TICK := 1.0
const WANTED_VAN_MAX := 2           # gleichzeitig unterwegs (auch von anderen geschickte Bullis zählen mit)
const WANTED_VAN_PAUSE := 60.0      # alle 60 s höchstens einer mehr
const WANTED_VAN_RETRY := 10.0      # Nachführen des Ziels, solange der Bulli noch fährt
const WANTED_VAN_REDRIVE := 40.0    # ... wenn der Gesuchte so weit vom alten Ziel weg ist
const WANTED_VAN_CALM := 15.0       # so lange nicht mehr GESUCHT, dann rückt der Bulli ab
const WANTED_VAN_JOB := 150.0       # Notbremse je Bulli-Einsatz
const WANTED_TIP_ERROR := 10.0      # ohne faction_squads.goal_for: so ungenau ist der Hinweis
const WALKER_PATH := "res://scripts/characters/walker.gd"   # path_token (Wegsuch-Eimer) – geladen wie in city_life.gd


## Ein entsandter Beamter.
class Officer:
	var person
	var point := Vector3.ZERO   # zugewiesener Platz am Tatort
	var approach := true        # noch auf dem Weg (rennt); am Tatort geht er nur noch
	var arrived := false        # steht auf seinem Platz
	var travel := 0.0           # Sekunden auf dem Weg zum aktuellen Platz (TRAVEL_TIMEOUT)
	var repath := 0.0
	var look := 0.0             # Zeit bis zum nächsten Weitergehen
	var scan := -1.0            # >= 0: läuft eine Spurensuche (Sekunden seit dem Start)
	var scan_at := Vector3.ZERO # Fleck am Boden, den der Laser absucht
	var laser: ScanLaser
	var sweep := 0.0            # Zeit bis zur nächsten Suche nach jemandem zum Scannen (SWEEP_LOOK)
	var crew := false           # kam mit einem Wagen (adopt): Laufbefehle nur mit Wegsuch-Marke, am Ende zurück zum Wagen


## Eine Stelle, an der geschossen wurde.
class Spot:
	var pos := Vector3.ZERO     # Ort des letzten Schusses (kann auf einem Dach liegen)
	var goal := Vector3.ZERO    # begehbarer Punkt davor – dorthin rückt die Polizei aus
	var heat := 0.0
	var stage := 0
	var quiet := 0.0            # Sekunden seit dem letzten Schuss
	var settled := 0.0          # Sekunden, die der Tatort schon untersucht wird (Stufe wieder 0)
	var blast := false          # es war eine Explosion (andere Meldung)
	var call := 0.0             # Pause bis zur nächsten Nachforderung
	var banner := 0.0           # Pause bis zur nächsten HUD-Meldung
	var slot := 0               # nächster freier Platz im Ring um den Tatort
	var officers: Array = []    # Array[Officer]
	var cars: Array = []        # Traffic.Car (Streifenwagen)
	var vans: Array = []        # Traffic.Car (Bulli, ab VAN_STAGE)
	var landers: Array = []     # police_drones.Drone, die hier landen sollen (FLY_LANDERS)
	var jobs := {}              # Fahrzeug -> bestellte Aussteiger (crews.dispatch), zum Nachbestellen beim Hochstufen
	var land_tries := 0
	var van_tries := 0


## Ein Beamter eines Zugriffstrupps.
class Raider:
	var person
	var stray := 0.0            # Sekunden im Haus, ohne die gewünschte Etage zu erreichen (RAID_STRAY_TIME)
	var travel := 0.0           # Sekunden ohne Fortschritt zur Tür (RAID_TRAVEL_TIME)
	var best := INF             # kleinster Abstand zur nächsten Tür, den er bisher hatte
	var still := 0.0            # Sekunden ohne Fortschritt auf dem Weg dorthin (RAID_NUDGE_TIME)
	var nudge := 0.0            # > 0: läuft gerade um die eigene Blockade herum
	var turns := 0              # wie oft schon ausgewichen (goldener Winkel: jedes Mal eine andere Richtung)
	var last := Vector3.INF     # Standort beim letzten Takt (Fortschrittsmessung)
	var nav_layers := 0         # seine ursprünglichen Navigations-Layer (siehe _enlist)


## Ein laufender Zugriff auf EIN Gebäude.
class Raid:
	var entry                   # BuildingInteriors.Entry
	var agent                   # der Gesuchte, dem der Zugriff gilt
	var level := 0              # Etage, auf der er zuletzt stand (0 = Erdgeschoss, floor_count = Dach)
	var doors: Array = []       # je Eingang {"out": Gehwegpunkt, "in": Punkt hinter der Schwelle}
	var raiders: Array = []     # Array[Raider]
	var time := 0.0
	var no_entry := 0.0         # Sekunden, in denen KEIN Stürmer im Haus stand (RAID_DOOR_TIME)
	var call := 0.0
	var repath := 0.0
	var leaving := false        # Zugriff vorbei: nur noch hinunter und hinaus
	var van = null              # Bulli am Tatort, dessen Besatzung zuerst stürmt (Traffic.Car), null = keiner
	var team := RAID_TEAM       # Truppstärke: RAID_TEAM, mit Bulli RAID_TEAM_VAN
	var van_pending := 0        # aus dem Bulli bestellte Stürmer, die noch aussteigen (halten ihren Platz frei)
	var van_wait := 0.0         # ... seit so vielen Sekunden (RAID_VAN_WAIT)


## Ein Bulli, der auf einen MEISTGESUCHTEN angesetzt ist (_update_wanted).
class WantedVan:
	var car                     # Traffic.Car
	var agent                   # der Gesuchte
	var goal := Vector3.ZERO    # ungefährer Aufenthaltsort, den der Bulli anfährt
	var time := 0.0
	var calm := 0.0             # Sekunden, in denen der Agent nicht mehr gesucht wird
	var retarget := 0.0         # Takt des Nachführens


## Laufende Tatorte (die Minikarte zeichnet sie).
var spots: Array = []
## Laufende Zugriffe (höchstens RAID_MAX).
var raids: Array = []
var drones                      # police_drones.gd (wird nach dem Aufbau gesetzt), optional

var _crowd
var _combat                     # combat.gd: interiors für die Zeugen eines Mordes (_death_seen)
## POLIZEI AM TATORT SCANNT (Nutzer 2026-10-11, „zu 2 ja“: wie die Absuch-Trupps – „geht zu jedem in seinem Sichtfeld hin und
## scannt denjenigen; haben meine Agents Waffen außer Messer, wird das Feuer eröffnet“). Beide von main.gd nachgereicht.
var sweep_scans                 # sweep_scans.gd: Beamte, die den Tatort untersuchen, scannen jeden in ihrem Kegel
var notoriety                   # notoriety.gd: Ergebnis eines solchen Scans (GESUCHT + Banner, police_scan)
var _noise: Array = []          # [Vector3, ms]: letzte laute Stellen (fight_near)
var _traffic
var _navigation
var _npc_combat
var _banner
var _sfx
var _busy := {}                 # Person -> Spot: ein Beamter bedient immer nur einen Tatort
var _storming := {}             # Person -> Raid: ... und er stürmt immer nur ein Gebäude
var _raid_block := {}           # Entry -> Sekunden, in denen dieses Haus nicht gestürmt wird
var _raid_rest := {}            # Person -> Sekunden, in denen dieser Beamte nicht angefordert wird
var _raid_time := 0.0           # Zeit seit dem letzten Zugriffstakt (RAID_TICK)
var _busy_cars := {}            # Car -> Spot
var _scanning: Array = []       # Officer mit laufendem Laser (höchstens RESPONSE_SCANS_MAX)
## BESATZUNGEN (siehe Kopf). Beide dürfen fehlen: crews = police_crews.gd (nachgereicht oder über den Knotennamen „PoliceCrews“
## neben diesem Knoten gefunden), faction_squads (supplies("police"), goal_for – sonst über main.faction_squads gefunden).
var crews = null
var faction_squads = null
var wanted_vans_enabled := true # MEISTGESUCHT-Bulli von hier (die Integration schaltet ab, falls police_crews das selbst tut)
## Höchste Einsatzstufe einer Mission (world.police_max_stage, 1..3; main.gd): Einstiegsmissionen bleiben bei der Streife (1)
## bzw. dem Einsatz (2) – keine Drohnen, keine Bullis, keine MEISTGESUCHT-Bullis unterhalb von 3.
var max_stage := 3
## Zähler für Tests und die Integration (nur hochgezählt, nie gelesen)
var stats := {"cars": 0, "vans": 0, "vans_spawned": 0, "landers": 0, "foot": 0, "adopted": 0, "raid_crew": 0,
	"returned": 0, "orphaned": 0, "departed": 0, "wanted_vans": 0, "redispatch": 0}
var _departures: Array = []     # [{"v", "kind" ("car"|"flyer"), "t", "recalled"}]: warten auf ihre Besatzung (ready_to_leave)
var _landers := {}              # Drone -> Spot
var _lander_state := {}         # Drone -> 0 angefordert, 1 gelandet
var _released := {}             # Drone -> true: abgeblasen, bevor sie aufsetzte (landet sie doch, hebt sie gleich wieder ab)
var _wired_drones = null        # an dessen Signale (landed, landing_failed, lifted) ist dieser Einsatz angeschlossen
var _spawned_vans: Array = []   # eigens eingesetzte Bullis (VAN_SPAWN_MAX)
var _wanted: Array = []         # Array[WantedVan]
var _wanted_time := 0.0
var _wanted_pause := 0.0
var _walker_script: Script = null
var _token_fn := false
var _claim_fn := false          # walker.claim_nav_query: Rückfall, wenn der Eimer leer ist (Besatzung, siehe _path_token)
var _crew_query_ms := -100000
var _tick := 0.0
var _elapsed := 0.0             # tatsächlich vergangene Zeit seit dem letzten Takt
var _sound := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "PoliceResponse"


func setup(crowd, traffic, navigation, combat, npc_combat, banner, sound_effects) -> void:
	_crowd = crowd
	_combat = combat
	_traffic = traffic
	_navigation = navigation
	_npc_combat = npc_combat
	_banner = banner
	_sfx = sound_effects
	_rng.seed = LifeSeed.mix("police_response")   # statt randomize(): je Karte reproduzierbar (life_seed.gd)
	_walker_script = load(WALKER_PATH) as Script
	if _walker_script != null:
		for method: Dictionary in _walker_script.get_script_method_list():
			if str(method.get("name", "")) == "path_token":
				_token_fn = true
			elif str(method.get("name", "")) == "claim_nav_query":
				_claim_fn = true
	combat.shots_fired.connect(_on_shots_fired)
	combat.person_killed.connect(_on_person_killed)
	combat.explosion_caused.connect(_on_explosion)


## Beim Abräumen der Szene darf kein Beamter mit gezogener Waffe und fremder Steuerung zurückbleiben.
func _exit_tree() -> void:
	for spot: Spot in spots.duplicate():
		_release(spot)
	spots.clear()
	for raid: Raid in raids.duplicate():
		for raider: Raider in raid.raiders.duplicate():
			_release_raider(raid, raider)
	raids.clear()


# ==============================================================================
#  MELDUNGEN: WO WURDE GESCHOSSEN?
# ==============================================================================

## Jeder Schuss – der eines Agenten genauso wie der eines Punks. Die Polizei selbst heizt nichts an
## (sonst riefe ihr eigenes Feuer immer weitere Streifen herbei), hält den Einsatz aber am Leben.
func _on_shots_fired(shooter, pos: Vector3) -> void:
	if not _is_loud(shooter):
		return
	_note_noise(pos)
	if _police_force(shooter):
		var known: Spot = _spot_near(pos)
		if known != null:
			known.quiet = 0.0
		return
	_add_heat(pos, Config.RESPONSE_SHOT_HEAT, false)


## Ein GESEHENER Mord heizt die Stelle an (RESPONSE_KILL_HEAT = Stufe 1: es kommt eine Streife). Gesehen heißt: Ein Bürger
## oder Polizist (_reporter_sees: unbewaffnet oder Polizei – Banden, Miliz, Sekte, fremde Agenten rufen keine Polizei) hat
## Opfer oder Täter im Sichtkegel und frei vor Augen. Sah es niemand, liegt die Leiche, bis sie jemand findet: Dann ruft
## JEDER, der sie sieht, an (Nutzer 2026-10-11: „wenn jemand eine leiche sieht wird auch die polizei verständigt“, „jeder
## bürger/polizei der einen toten sieht verständigt die polizei“ – bystanders._discover_bodies -> report_body). Schüsse hört
## man trotzdem sofort (_on_shots_fired, am Schützen). Der ungesehene MD-9-Stich (Meta "unseen_kill") hinterlässt gar
## keine Leiche – nur Staub. Metas an der Leiche: body_reported (die Polizei weiß schon davon: der nächste Anruf heizt nur
## nach), body_by_squad (ein Agent oder sein Gefolge war es: Banner beim Fund), police_kill (die Polizei selbst – niemand
## ruft sie zu ihrem eigenen Toten).
func _on_person_killed(shooter, victim) -> void:
	if not is_instance_valid(victim):
		return
	if victim.has_meta("unseen_kill"):
		return
	# Nur die Polizei im Dienst – ein bekehrter Beamter (Persuadertron, Rolle bleibt police) tötet für den Spieler: Meta
	# body_by_squad/killed_by unten, sonst meldete niemand seine Toten und keine Fraktion holte Verstärkung
	if _police_force(shooter):
		victim.set_meta("police_kill", true)
		return
	if shooter != null and is_instance_valid(shooter) \
			and (shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null):
		victim.set_meta("body_by_squad", true)
		# Wessen Tat (der Agent, beim Gefolgsmann sein Herr): findet ein Kamerad der eigenen Fraktion den Toten, jagt die
		# Zentrale DIESEN Agenten (faction_squads.report_body)
		victim.set_meta("killed_by", shooter if shooter.has_method("set_disguised") else shooter.persuaded_by)
	# Ohne Polizei (Mission, abgeschaltet) keine Zeugensuche: Die Metas oben braucht faction_squads trotzdem
	if process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if not _death_seen(shooter, victim):
		return
	victim.set_meta("body_reported", true)
	_alert(victim.global_position, Config.RESPONSE_KILL_HEAT)


## Laute Stelle merken (Schuss, Explosion) – für fight_near. Nahe beieinander: nur Ort und Zeit auffrischen.
func _note_noise(pos: Vector3) -> void:
	var now := Time.get_ticks_msec()
	for entry: Array in _noise:
		if _flat(entry[0], pos) < NOISE_MERGE:
			entry[0] = pos
			entry[1] = now
			return
	if _noise.size() >= NOISE_MAX:
		_noise.pop_front()
	_noise.append([pos, now])


## Wird in der Nähe von pos gerade geschossen (oder hat es eben geknallt)? Dann sieht niemand nach einem Toten.
func fight_near(pos: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	for entry: Array in _noise:
		if now - int(entry[1]) <= FIGHT_QUIET_MS and _flat(entry[0], pos) <= FIGHT_QUIET_RANGE:
			return true
	return false


## LEICHENFUND (bystanders._discover_bodies): Ein Bürger oder Polizist hat einen Toten gesehen und ruft an. Der erste Anruf
## zu einem Toten, von dem die Polizei noch nichts weiß (first), zählt wie ein gesehener Mord; jeder weitere Anrufer heizt
## mit BODY_CALL_HEAT nach – liegt der Tote mitten auf einem belebten Platz, wird aus der Streife ein Einsatz.
## STEHT DIE POLIZEI SCHON DORT (ein Tatort in der Nähe mit Beamten, auch anrückenden): kein Anruf, keine Hitze – sonst stufte
## jeder Tote am eigenen Tatort (die Beamten dort sehen ihn ja auch) und jeder vorbeikommende Passant den Einsatz hoch und
## setzte quiet/settled zurück: Der Tatort kühlte nie ab. false = nichts gemeldet (kein Banner).
func report_body(at: Vector3, first: bool) -> bool:
	var known: Spot = _spot_near(at)
	if known != null and not known.officers.is_empty():
		return false
	if first:
		_alert(at, Config.RESPONSE_KILL_HEAT)
	else:
		_add_heat(at, BODY_CALL_HEAT, false)
	return true


## Steht dieser Beamte gerade im Einsatz (Tatort oder Zugriff)? Dann steuert ihn diese Datei (controlled), und er IST die
## Polizei – bystanders: ruft nicht bei sich selbst an und gibt controlled nach dem Nachsehen nicht frei.
func on_duty(person) -> bool:
	return _busy.has(person) or _storming.has(person)


## Ein Anruf, der eine Streife schicken soll: Hitze wie bisher, aber mindestens Stufe-1-Schwelle + CALL_MARGIN Sekunden
## Abkühlung (siehe CALL_MARGIN). Mehrere Anrufe/Morde zählen wie gehabt zusammen – die Untergrenze greift nur beim ersten.
func _alert(pos: Vector3, amount: float) -> void:
	var spot: Spot = _add_heat(pos, amount, false)
	if spot == null:
		return
	var least: float = float(Config.RESPONSE_STAGE_HEAT[0]) + Config.RESPONSE_COOL * CALL_MARGIN
	spot.heat = minf(maxf(spot.heat, least), Config.RESPONSE_HEAT_MAX)


## Sah ein Bürger oder Polizist den Tod (das Opfer) oder den Täter? Höchstens DEATH_SEEN_RAYS Sichtstrahlen.
## Billig zuerst: Abstand zu Opfer/Täter, erst dann Rolle, Waffe und can_witness (je Figur einmal) – sonst lief das für jede
## wache Figur der Stadt, bei einer Granate mit zehn Toten zehnmal.
func _death_seen(shooter, victim) -> bool:
	var exclude: Array = [victim]
	var points: Array = [victim.global_position]
	var targets: Array = [victim]
	if shooter != null and is_instance_valid(shooter) and shooter is Node3D:
		exclude.append(shooter)
		points.append(shooter.presence_point() if shooter.has_method("presence_point") else (shooter as Node3D).global_position)
		targets.append(shooter)
	var space := _space()
	var interiors = _combat.get("interiors") if _combat != null else null
	var rays := 0
	for person in _crowd.awake:
		var feet: Vector3 = (person as Node3D).global_position
		var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
		var vetted := false
		for i in points.size():
			var point: Vector3 = points[i]
			# Höhe: wer erhöht steht, sieht weiter (Vision.in_reach – derselbe Faktor wie in Vision.sees)
			if not Vision.in_reach(feet, eye, point, Config.VISION_RANGE):
				continue
			if not vetted:
				vetted = true
				if exclude.has(person) or not _reports_to_police(person) or not Vision.can_witness(person):
					break
			if not Vision.in_cone(person, point):
				continue
			if rays >= DEATH_SEEN_RAYS:
				return false
			rays += 1
			if Vision.sees(person, point, Config.VISION_RANGE, space, interiors, targets[i], false):
				return true
	return false


## Wer ruft die Polizei? Bürger (unbewaffnet) und die Polizei selbst. Banden, Miliz, Sekte und fremde Agenten nicht.
static func _reports_to_police(person) -> bool:
	return person.get("role") == Config.ROLE_POLICE or not Vision.armed(person)


func _space() -> PhysicsDirectSpaceState3D:
	var viewport := get_viewport()
	var world := viewport.find_world_3d() if viewport != null else null
	return world.direct_space_state if world != null else null


## Explosionen sind der lauteste Vorfall der Stadt: Der Tatort steht damit sofort auf Stufe 2, die Polizei
## rückt ohne Umweg über die erste Stufe an und untersucht die Stelle.
func _on_explosion(_shooter, pos: Vector3, _radius: float) -> void:
	_note_noise(pos)
	_add_heat(pos, Config.RESPONSE_BLAST_HEAT, true)


## Hitze auf eine Stelle geben: entweder auf einen bekannten Tatort in der Nähe oder auf einen neuen. Gibt den Tatort zurück
## (null: alle Plätze belegt und heißer – nichts geschehen); _alert braucht ihn für die Untergrenze.
func _add_heat(pos: Vector3, amount: float, blast: bool) -> Spot:
	var spot: Spot = _spot_near(pos)
	if spot == null:
		if spots.size() >= Config.RESPONSE_MAX_SPOTS:
			var coldest: Spot = _coldest()
			# Ein einzelner Schuss verdrängt keinen laufenden Einsatz – drei Tatorte sind genug Stadt.
			if coldest == null or coldest.heat >= amount:
				return null
			_release(coldest)
			spots.erase(coldest)
		spot = Spot.new()
		spot.pos = pos
		spot.goal = _ground_at(pos)
		spots.append(spot)
	else:
		# Der Tatort wandert leicht mit dem Gefecht mit, springt aber nicht von Schuss zu Schuss.
		spot.pos = spot.pos.lerp(pos, 0.25)
	spot.heat = minf(spot.heat + amount, Config.RESPONSE_HEAT_MAX)
	spot.quiet = 0.0
	spot.settled = 0.0
	if blast:
		spot.blast = true
	return spot


func _spot_near(pos: Vector3) -> Spot:
	for spot: Spot in spots:
		if _flat(spot.pos, pos) <= Config.RESPONSE_MERGE_RANGE:
			return spot
	return null


func _coldest() -> Spot:
	var best: Spot = null
	for spot: Spot in spots:
		if best == null or spot.heat < best.heat:
			best = spot
	return best


## Begehbarer Punkt zum Tatort. Ein Schuss vom Dach oder aus dem 5. OG zählt für die Straße darunter –
## dorthin kommt die Streife, und von dort sieht sie hinauf (npc_combat rechnet die Höhe mit).
func _ground_at(pos: Vector3) -> Vector3:
	# GELÄNDE: knapp über der begehbaren Oberkante darunter fragen – am Hang läge y = 0 metertief unter der Straße,
	# und closest_point rastete auf dem nächstbesten Stück Karte ein. Ohne Gelände wie früher y = 0.
	var y := Terrain.ground_at(pos.x, pos.z) + 0.3 if Terrain.active else 0.0
	return _navigation.closest_point(Vector3(pos.x, y, pos.z))


## Höhe über der begehbaren Fläche darunter (Gehweg, Hausplatte, Fahrbahn) – ohne Gelände einfach y.
static func _floor_rel(p: Vector3) -> float:
	return p.y - Terrain.ground_at(p.x, p.z) if Terrain.active else p.y


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	for officer: Officer in _scanning.duplicate():
		_run_scan(officer, delta)
	_elapsed += delta
	_tick -= delta
	if _tick > 0.0:
		return
	var step := _elapsed
	_elapsed = 0.0
	_tick = TICK
	_sound = maxf(_sound - step, 0.0)
	for spot: Spot in spots.duplicate():
		_update_spot(spot, step)
	_update_raids(step)
	_update_departures(step)
	_update_wanted(step)


func _update_spot(spot: Spot, step: float) -> void:
	spot.heat = maxf(spot.heat - Config.RESPONSE_COOL * step, 0.0)
	spot.quiet += step
	spot.call = maxf(spot.call - step, 0.0)
	spot.banner = maxf(spot.banner - step, 0.0)

	# Hochstufen sofort, herunter erst nach RESPONSE_CLEAR_TIME ohne Schuss: Zwischen zwei Feuerstößen
	# liegt gut eine Sekunde Pause, und ein Einsatz, der dabei flackert, sähe aus wie ein Fehler.
	var wanted := mini(_stage_for(spot.heat), max_stage)
	if wanted > spot.stage:
		spot.stage = wanted
		spot.call = 0.0
		_announce(spot)
	elif spot.quiet >= Config.RESPONSE_CLEAR_TIME:
		spot.stage = 0

	_prune(spot)
	if spot.stage == 0:
		# Ruhe: die Beamten sehen sich den Tatort noch an und rücken dann ab
		if spot.officers.is_empty() and spot.cars.is_empty() and spot.vans.is_empty() and spot.landers.is_empty():
			if spot.heat <= 0.0:
				spots.erase(spot)
			return
		spot.settled += step
		if spot.settled >= Config.RESPONSE_SEARCH_TIME:
			_release(spot)
			spots.erase(spot)
			return
	else:
		spot.settled = 0.0
		if spot.call <= 0.0:
			spot.call = Config.RESPONSE_CALL_PAUSE
			# BESATZUNG VOR FUSSBEAMTEN (Plan §3): erst die Fahrzeuge – ihre Besatzung zählt in _call_officers schon mit
			# (crews.pending_for), Fußbeamte kommen nur noch für den Rest. Ohne police_crews ist pending 0: wie bisher.
			# Feinschliff 2026-10-21: Alle Aussteiger zusammen höchstens RESPONSE_OFFICERS der Stufe (_crew_room) – vorher kamen
			# auf Stufe 3 bis zu 16 statt 7, und jeder Körper kostet im Fenster ~0,46 ms. Die Flugstreifen fragen zuerst (sonst
			# hätten die Streifenwagen das Kontingent immer schon belegt und keine Streife landete mehr), dann Bulli, dann Wagen.
			_call_drones(spot)
			_call_van(spot)
			_call_cars(spot)
			_call_officers(spot)
	_update_officers(spot, step)
	_update_cars(spot)


static func _stage_for(heat: float) -> int:
	var stage := 0
	for k in Config.RESPONSE_STAGE_HEAT.size():
		if heat >= float(Config.RESPONSE_STAGE_HEAT[k]):
			stage = k + 1
	return stage


## Gefallene, überzeugte oder abhanden gekommene Kräfte aus dem Einsatz nehmen.
func _prune(spot: Spot) -> void:
	for officer: Officer in spot.officers.duplicate():
		if not _still_valid(officer.person) or officer.person.persuaded_by != null:
			_drop(spot, officer)
	for car in spot.cars.duplicate():
		if not is_instance_valid(car.node) or car.driver != null:
			_free_car(spot, car)
	for van in spot.vans.duplicate():
		if not is_instance_valid(van.node) or van.driver != null:
			_free_car(spot, van)
	for d in spot.landers.duplicate():
		if not _vehicle_alive(d, "flyer"):
			_forget_lander(spot, d)


# ==============================================================================
#  KRÄFTE ANFORDERN
# ==============================================================================

func _call_officers(spot: Spot) -> void:
	var wanted: int = int(Config.RESPONSE_OFFICERS[spot.stage])
	# Besatzungen zählen mit: angemeldete (in officers) und noch anrückende (crews.pending_for, Plan §3)
	var have: int = spot.officers.size() + _crew_pending(spot)
	if have >= wanted or _crowd == null:
		return
	var reach: float = float(Config.RESPONSE_OFFICER_RANGE[spot.stage])
	var pool: Array = []
	# Über ALLE Passanten, nicht nur die wachen: Bei einem Großeinsatz kommen Beamte aus 130 m, und so weit
	# weg ruht die halbe Stadt. Die Schleife läuft nur, wenn ein Tatort wirklich jemanden braucht.
	for person in _crowd.pedestrians:
		if not _may_dispatch(person, spot, reach):
			continue
		pool.append([_flat(person.global_position, spot.goal), person])
	pool.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for entry: Array in pool:
		if have >= wanted:
			break
		_assign(spot, entry[1])
		have += 1
		stats["foot"] += 1


func _may_dispatch(person, spot: Spot, reach: float) -> bool:
	if person.role != Config.ROLE_POLICE or not _still_valid(person):
		return false
	# controlled = Personenkontrolle (police_patrol.gd), hold_still = Posten am Fenster (lookouts.gd),
	# in_combat = schießt schon, persuaded_by = gehört jetzt dem Spieler.
	if person.controlled or person.hold_still or person.in_combat or person.persuaded_by != null:
		return false
	# Posten an Fenstersims oder Dach (lookouts.gd, Meta wie in npc_combat._stationary): Der steht dort und
	# bleibt dort – sein Weg zur Straße ginge über den Fahrstuhl, den er nicht kennt.
	if person.has_meta("lookout"):
		return false
	if _busy.has(person) or _storming.has(person):
		return false
	# Wache vor einer Zentrale: Die führt faction_squads.gd, ihr Posten gehört ihr.
	if person.has_meta("garrison") and bool(person.get_meta("garrison")):
		return false
	# Ein Beamter im 5. OG läuft nicht zur Straße: Seine Navigation ist dort die Etagen-Karte, auf der
	# kein Punkt der Stadt liegt (dasselbe Problem wie bei faction_squads._set_goal). GELÄNDE: gemessen über der
	# begehbaren Fläche unter beiden – 130 m weiter oben am Hang ist keine andere Etage.
	if absf(_floor_rel(person.global_position) - _floor_rel(spot.goal)) > FLOOR_TOLERANCE:
		return false
	return _flat(person.global_position, spot.goal) <= reach


func _assign(spot: Spot, person, crew := false) -> void:
	var officer := Officer.new()
	officer.person = person
	officer.crew = crew
	officer.point = _ring_point(spot)
	officer.sweep = _rng.randf() * SWEEP_LOOK   # versetzt: nicht alle Beamten im selben Takt (SWEEP_LOOK)
	spot.officers.append(officer)
	_busy[person] = spot
	person.wake(Config.RESPONSE_WAKE)
	person.controlled = true          # ab jetzt steuert dieser Einsatz ihn (und police_patrol lässt ihn in Ruhe)
	person.facing_override = false
	person.panic_time = 0.0
	person.speed_factor = Config.RESPONSE_RUN_SPEED
	person.set_weapon_drawn(true)
	if crew:
		# Ausgestiegene kommen zu mehreren kurz nacheinander (ein Bulli: bis zu sieben): Der Laufbefehl kommt im nächsten Takt
		# aus _update_officers, und zwar nur mit Marke aus dem Wegsuch-Eimer (walker.path_token, Plan §5) – nie alle im selben Bild.
		officer.repath = 0.0
	else:
		person.move_to(officer.point)
	if _sound <= 0.0:
		_sound = SOUND_PAUSE
		_sfx.play_police_at(person.global_position)


## Platz am Tatort. Der goldene Winkel verteilt die Beamten rundherum, ohne dass zwei denselben Fleck
## bekommen; liegt der Punkt nicht auf dem Gehweg (Hauswand, Fahrbahn), gilt der Tatort selbst.
func _ring_point(spot: Spot) -> Vector3:
	var angle := GOLDEN_ANGLE * float(spot.slot)
	spot.slot += 1
	var radius: float = Config.RESPONSE_RING * (1.0 + 0.35 * float(spot.slot % 3))
	var wish := spot.goal + Vector3(cos(angle), 0.0, sin(angle)) * radius
	var point: Vector3 = _navigation.closest_point(wish)
	return point if _flat(point, wish) < 2.5 else spot.goal


func _call_cars(spot: Spot) -> void:
	var wanted: int = int(Config.RESPONSE_CARS[spot.stage])
	if spot.cars.size() >= wanted or _traffic == null:
		return
	var reach: float = float(Config.RESPONSE_CAR_RANGE[spot.stage])
	var with_crews: bool = _crews_node() != null
	var pool: Array = []
	for car in _traffic.cars:
		if car.type_name != "police" or not is_instance_valid(car.node) or _busy_cars.has(car):
			continue
		# Ein Spielerwagen bleibt tabu. Abgestellte Streifen (zwei Drittel aller Polizeiwagen stehen am
		# Bordstein) starten erst ab Stufe 2 durch – für ein Nachsehen fährt niemand seinen Wagen an.
		# routing heißt bei einem FAHRENDEN Wagen: verfolgt schon ein Ziel; ein geparkter trägt es immer.
		if car.driver != null:
			continue
		if car.parked:
			if spot.stage < 2:
				continue
		elif car.routing:
			continue
		# BESATZUNG: Ein Wagen ohne Leute (alle gefallen, Plan §1) fährt nicht mehr aus, und einer, dessen Leute gerade draußen sind
		# (Gefecht, anderer Auftrag), ließe sie beim Wegfahren stehen. Fremd beauftragt (crew_stop ohne eigenen Einsatz): tabu.
		if with_crews and (_crew_inside(car) <= 0 or _crew_out(car) > 0 or _foreign_job(car)):
			continue
		var distance := _flat(car.node.global_position, spot.goal)
		if distance <= reach:
			pool.append([distance, car])
	pool.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for entry: Array in pool:
		if spot.cars.size() >= wanted:
			break
		if _send_car(spot, entry[1]):
			spot.cars.append(entry[1])
			_busy_cars[entry[1]] = spot
			stats["cars"] += 1


## Einsatzfahrt: Blaulicht an und eine echte Route durchs Kreuzungsraster (wie der Spielerwagen in
## vehicle_control._drive_to). Der Wagen hält auf der letzten Geraden so nah am Tatort, wie es geht – MIT Besatzung am
## Bordstein (crew_stop, traffic._wants_curb), und police_crews lässt dort die bestellte Zahl aussteigen (dispatch, Modus "scene").
func _send_car(spot: Spot, car, kind := "car") -> bool:
	if not _drive_out(car, spot.goal):
		return false
	# Ist das Kontingent schon bestellt (_crew_room 0), fährt der Wagen trotzdem vor (Blaulicht, Absperrung) – seine Leute
	# bleiben drin; im Gefecht entscheiden sie wie immer selbst (npc_combat -> crews.decide)
	var n := mini(_crew_wish(car, spot.stage, kind, true), _crew_room(spot))
	if _dispatch(car, spot.goal, "scene", n):
		spot.jobs[car] = n
	return true


## Losfahren zu goal: abgestellte Wagen fädeln ein, mit Besatzung an den Bordstein (crew_stop), Blaulicht an.
func _drive_out(car, goal: Vector3) -> bool:
	if car.parked:
		_traffic.set_parked(car, false)  # Schwebefelder an, Licht an, er fädelt in den Verkehr ein
	var stop: bool = _crews_node() != null and "crew_stop" in car
	if stop:
		car.set("crew_stop", true)
	# Route ab der Kreuzung hinter der feststehenden Kurve (after_curve) – traffic.drive_to plant sie (Raster:
	# RoadRouter wie bisher, freie Karte: Spurgraph). Kein Weg: false, der Wagen fährt weiter wie bisher.
	if not _traffic.drive_to(car, goal, true):
		if stop:
			car.set("crew_stop", false)
		return false
	_traffic.wake_car(car, Config.RESPONSE_WAKE)
	_traffic.set_duty(car, Config.RESPONSE_WAKE)
	return true


func _call_drones(spot: Spot) -> void:
	var reach: float = float(Config.RESPONSE_DRONE_RANGE[spot.stage])
	if reach <= 0.0 or drones == null:
		return
	drones.divert_to(spot.pos, reach)
	_call_landers(spot, reach)


## Blaulicht nachhalten, solange der Einsatz läuft – set_duty zählt herunter. Steigt die Stufe, solange ein Wagen noch
## unterwegs ist, bekommt er die größere Aussteigerzahl nachbestellt (_raise_job).
func _update_cars(spot: Spot) -> void:
	for car in spot.cars:
		_traffic.set_duty(car, 4.0)
		_traffic.wake_car(car, 4.0)
		_raise_job(spot, car, "car")
	for van in spot.vans:
		_traffic.set_duty(van, 4.0)
		_traffic.wake_car(van, 4.0)
		_raise_job(spot, van, "van")
	for d in spot.landers:
		_raise_job(spot, d, "flyer")


# ==============================================================================
#  ANFAHRT UND SPURENSUCHE
# ==============================================================================

func _update_officers(spot: Spot, step: float) -> void:
	for officer: Officer in spot.officers.duplicate():
		var person = officer.person
		if person.in_combat:
			# npc_combat.gd führt ihn jetzt: Ziel, Tempo und Blickrichtung gehören dem Gefecht.
			_stop_scan(officer)
			officer.approach = false
			officer.arrived = true
			officer.travel = 0.0
			officer.repath = 0.0
			continue
		if person.has_meta("sweep_scanning"):
			continue   # scannt gerade jemanden – sweep_scans führt ihn (Weg, Blick), danach untersucht er weiter
		officer.repath -= step
		if not officer.arrived:
			officer.travel += step
			# Angekommen ist, wer nah genug steht – oder wer nicht mehr weiterkommt (Weg versperrt).
			if _flat(person.global_position, officer.point) <= Config.RESPONSE_ARRIVE \
					or (officer.travel > 3.0 and person.nav_agent.is_navigation_finished()):
				officer.arrived = true
				officer.approach = false
				officer.travel = 0.0
				officer.look = _rng.randf_range(LOOK_AROUND.x, LOOK_AROUND.y)
				person.speed_factor = 1.0
				person.move_to(person.global_position)
			elif officer.travel > TRAVEL_TIMEOUT and officer.approach:
				_drop(spot, officer)  # kommt nicht hin: er wird nicht ewig gegen eine Wand rennen
			elif officer.repath <= 0.0:
				if officer.crew and not _path_token():
					continue   # Besatzung: dieses Physikbild hat schon eine Wegsuche – im nächsten Takt wieder (Plan §5)
				officer.repath = CREW_REPATH if officer.crew else REPATH
				person.speed_factor = Config.RESPONSE_RUN_SPEED if officer.approach else 1.0
				person.move_to(officer.point)
			continue
		_investigate(spot, officer, step)


## Am Tatort: die Stelle ansehen, ab und zu ein paar Schritte weitergehen, manchmal den Boden absuchen.
func _investigate(spot: Spot, officer: Officer, step: float) -> void:
	var person = officer.person
	person.facing_override = true
	person.face_point = officer.scan_at if officer.scan >= 0.0 else spot.pos
	if officer.scan >= 0.0:
		return  # Spurensuche läuft (der Laser selbst wird jeden Frame nachgezogen)
	# PERSONEN SCANNEN (sweep_scans): wer im Kegel des Beamten steht, wird angesprochen und gescannt – nicht mitten in einer
	# Schießerei (fight_near). Waffen außer Messer: GESUCHT und Feuer (_on_sweep_scan). Nur alle SWEEP_LOOK Sekunden und nur,
	# wen er zu Fuß erreicht (_officer_can_scan).
	officer.sweep -= step
	if sweep_scans != null and officer.sweep <= 0.0:
		officer.sweep = SWEEP_LOOK
		if not fight_near(spot.pos):
			var target = sweep_scans.find_target(person, _officer_can_scan)
			if target != null:
				sweep_scans.start(person, target, _on_sweep_scan, Color(0.45, 0.8, 1.0), "POLICE")
				return
	officer.look -= step
	if officer.look > 0.0:
		return
	officer.look = _rng.randf_range(LOOK_AROUND.x, LOOK_AROUND.y)
	if _scanning.size() < Config.RESPONSE_SCANS_MAX and _rng.randf() < SCAN_CHANCE:
		_start_scan(officer, spot)
		return
	officer.point = _ring_point(spot)
	officer.arrived = false
	officer.travel = 0.0
	officer.repath = 0.0
	person.facing_override = false


func _start_scan(officer: Officer, spot: Spot) -> void:
	var person = officer.person
	# Der Fleck liegt zwischen Beamtem und Tatort – so steht er nicht mit dem Laser in den eigenen Füßen.
	officer.scan_at = _navigation.closest_point(person.global_position.lerp(spot.pos, 0.65))
	officer.scan = 0.0
	officer.laser = ScanLaser.new()
	add_child(officer.laser)
	person.hold_still = true
	_scanning.append(officer)


## Läuft jeden Frame (sonst ruckelt der Strahl), aber nur für die höchstens zwei laufenden Suchen.
func _run_scan(officer: Officer, delta: float) -> void:
	var person = officer.person
	# Bekehrt: sofort aus, nicht erst beim nächsten Takt (_prune) – der Laser liefe sonst bis zu 0,25 s
	# mitten durch die Bekehrung.
	if officer.laser == null or not _still_valid(person) or person.in_combat or person.persuaded_by != null:
		_stop_scan(officer)
		return
	officer.scan += delta
	var fade := minf(officer.scan, Config.RESPONSE_SCAN_TIME - officer.scan) / LASER_FADE
	officer.laser.set_intensity(clampf(fade, 0.0, 1.0))
	var to_spot: Vector3 = officer.scan_at - person.global_position
	to_spot.y = 0.0
	var emitter: Vector3 = person.global_position + Vector3.UP * person.body_height * 0.88 \
		+ to_spot.normalized() * 0.3
	officer.laser.update_beam(emitter, officer.scan_at, SCAN_GROUND, delta,
		officer.scan / Config.RESPONSE_SCAN_TIME)
	if officer.scan >= Config.RESPONSE_SCAN_TIME:
		_stop_scan(officer)


func _stop_scan(officer: Officer) -> void:
	if officer.laser != null:
		officer.laser.queue_free()
		officer.laser = null
	officer.scan = -1.0
	_scanning.erase(officer)
	# Einen Bekehrten fasst der Einsatz nicht mehr an (siehe _stand_down) – auch hold_still nicht.
	if _releasable(officer.person) and not officer.person.in_combat and officer.person.persuaded_by == null:
		officer.person.hold_still = false


# ==============================================================================
#  EINSATZ BEENDEN
# ==============================================================================

## Ein Beamter fällt aus dem Einsatz (tot, überzeugt, verschwunden) – ohne ihn zurückzusetzen, falls er
## gar nicht mehr da ist. hand_back = false: Er wechselt nur den Auftrag (_enlist, Zugriff) – ein Besatzungsmitglied geht dann
## NICHT zum Wagen zurück (sonst holte police_crews den frischen Stürmer mitten aus dem Trupp).
func _drop(spot: Spot, officer: Officer, hand_back := true) -> void:
	# Ein laufender Personen-Scan zuerst: sweep_scans gäbe am Ende sonst controlled = true zurück – NACH _stand_down
	if sweep_scans != null and is_instance_valid(officer.person):
		sweep_scans.cancel(officer.person)
	_stop_scan(officer)
	spot.officers.erase(officer)
	_busy.erase(officer.person)
	# Besatzung: zurück zum Wagen (police_crews.return_member) statt ins Stadtleben – ist der Wagen weg, wird er Waise
	if _releasable(officer.person) and not (hand_back and _crew_hands_back(officer.person)):
		_stand_down(officer.person)


## Darf ein Beamter am Tatort diese Figur scannen (sweep_scans.find_target, accept)? Er ist ein gewöhnlicher Passant und läuft
## nur auf der Gehweg-Karte (NAV_LAYER_WALKWAY): Wer auf der Fahrbahn oder in einem Haus steht, ist für ihn unerreichbar – ein
## Agent stünde dabei angehalten (hold_still), bis sweep_scans nach APPROACH_TIMEOUT (12 s) aufgibt, und nach ABORT_REMEMBER
## (30 s) ginge es von vorn los. Dieselbe Regel wie bei der Fußstreife (police_patrol._agent_ok: nur auf dem Bürgersteig).
## Ein schon GESUCHTER Agent (Stufe 2+) wird nicht gescannt, sondern bekämpft (npc_combat) – ihn vorher anzuhalten hieße, ihn
## für die Schützen stillzustellen (police_patrol._agent_scannable genauso).
func _officer_can_scan(target) -> bool:
	if target.has_method("set_disguised"):
		var interiors = _interiors()
		if interiors != null and interiors.building_of(target) != null:
			return false
		if notoriety != null and is_instance_valid(notoriety) and int(notoriety.stage(target)) >= 2:
			return false
	return PolicePatrol._on_sidewalk(target.global_position)


## Personen-Scan eines Beamten am Tatort fertig (sweep_scans): Ergebnis wie bei der Fußstreife (notoriety.police_scan, Banner
## „POLICE SCAN: AGENT n IDENTIFIED“ / „NO WEAPON FOUND“, GESUCHT). Waffen außer Messer: Der Beamte eröffnet das Feuer – die Stufe
## GESUCHT macht die übrige Polizei von selbst scharf.
## Versus 0.9 (E1) Nacharbeit (2026-11-22), A19: bei POLICE CHECKS ON CAUSE ohne Anlass weder Ergebnis noch Feuer – provoke hing
## bisher nur an armed (Kit-Uzi), unabhängig von police_scan, das dann false OHNE scan_result liefert.
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt „versus_calm and not vs_scan_ok“ (RANDOM: immer true).
func _on_sweep_scan(scanner, target, finished: bool, armed: bool) -> void:
	if not finished or target == null or not is_instance_valid(target) or not target.has_method("set_disguised"):
		return
	if notoriety != null and not notoriety.scan_ok(target): return
	if notoriety != null:
		notoriety.police_scan(target, "POLICE", 1 if armed else 0)
	if armed and _npc_combat != null and is_instance_valid(scanner) and not scanner.is_dead:
		_npc_combat.provoke(scanner, target)


## Freigeben darf man jeden, der LEBT – anders als _still_valid auch Liegende, Betäubte und Psychos (Psychogas):
## Gerade die fallen aus dem Einsatz, und ohne Freigabe behielten sie controlled und hold_still für immer.
func _releasable(person) -> bool:
	return is_instance_valid(person) and not person.is_dead


func _free_car(spot: Spot, car) -> void:
	spot.cars.erase(car)
	spot.vans.erase(car)
	spot.jobs.erase(car)
	_busy_cars.erase(car)
	if not is_instance_valid(car.node) or car.driver != null:
		return
	# Mit Besatzung: erst zurückrufen, abgefahren wird, wenn alle drin sind (_update_departures). Ein Wagen, der noch gar
	# nicht angekommen war, ist sofort bereit – dann ist das dasselbe wie früher clear_route, nur einen Takt später.
	if _crews_node() != null and (_crew_stop(car) or _crew_total(car) > 0):
		_depart_later(car, "car")
		return
	if car.routing:
		_traffic.clear_route(car)


## Der ganze Tatort ist erledigt: alle wieder freigeben.
func _release(spot: Spot) -> void:
	for officer: Officer in spot.officers.duplicate():
		_drop(spot, officer)
	for car in spot.cars.duplicate():
		_free_car(spot, car)
	for van in spot.vans.duplicate():
		_free_car(spot, van)
	for d in spot.landers.duplicate():
		_free_lander(spot, d)


## Aus dem Einsatz zurück ins Stadtleben: Waffe weg, normales Tempo, eigene Wege.
## NICHT für Bekehrte (Persuadertron): Deren Zustand gehört ab dem Augenblick der Bekehrung dem Gefolge.
## _prune bzw. _update_raid merken die Bekehrung erst im nächsten Takt (bis zu 0,25 bzw. 0,5 s später) und
## setzten dann speed_factor = 1.0 und steckten die Waffe weg – der frische Gefolgsmann trottete mit
## Passantentempo hinter dem Trupp her und hielte die Waffe im Holster, obwohl er gerade kämpfen soll.
## Alles, was dieser Einsatz an ihm gesetzt hatte (controlled, hold_still, facing_override), hat
## pedestrian.persuade schon selbst zurückgenommen.
func _stand_down(person) -> void:
	if person.persuaded_by != null:
		return
	person.controlled = false
	person.hold_still = false
	person.facing_override = false
	person.speed_factor = 1.0
	if not person.in_combat:
		person.set_weapon_drawn(false)


# ==============================================================================
#  ZUGRIFF: STURM AUF EIN GEBÄUDE
# ==============================================================================

## Die Innenräume holt sich diese Datei über npc_combat (main.gd setzt sie dort, lange bevor dieser Einsatz
## überhaupt entsteht). So bleiben setup() und main.gd unberührt. null heißt: keine begehbaren Gebäude -
## dann gibt es auch nichts zu stürmen.
func _interiors():
	return null if _npc_combat == null else _npc_combat.interiors


func _update_raids(step: float) -> void:
	_raid_time += step
	if _raid_time < RAID_TICK:
		return
	var span := _raid_time
	_raid_time = 0.0
	_count_down(_raid_block, span)
	_count_down(_raid_rest, span)
	for raid: Raid in raids.duplicate():
		_update_raid(raid, span)
	_start_raid()


## Steckt ein Gesuchter in einem Haus, wird dort zugegriffen. Höchstens EIN neuer Zugriff je Takt: Die Suche
## nach freien Beamten läuft über alle Passanten, und zwei davon im selben Frame wären der einzige teure
## Augenblick dieser Datei.
func _start_raid() -> void:
	var interiors = _interiors()
	if raids.size() >= RAID_MAX or interiors == null or _npc_combat == null or _crowd == null:
		return
	for agent in _npc_combat.police_hostile_agents():
		var entry = interiors.building_of(agent)
		if entry == null or _raid_of(entry) != null or _raid_block.has(entry):
			continue
		var level: int = int(interiors.floor_of(agent))
		# Ohne Aufzug führt in ein Obergeschoss kein Weg: building_interiors kennt keine Treppe.
		if level > 0 and entry.lift.is_empty():
			continue
		var raid := Raid.new()
		raid.entry = entry
		raid.agent = agent
		raid.level = level
		raid.doors = _door_points(entry)
		if raid.doors.is_empty():
			_raid_block[entry] = RAID_BLOCK_TIME  # kein Gehweg vor einer einzigen Tür – oder alle versiegelt (siehe Kopf)
			continue
		if not _call_raiders(raid):
			_raid_block[entry] = RAID_CALL_PAUSE  # gerade niemand in der Nähe: gleich wieder versuchen
			continue
		raids.append(raid)
		_announce_raid(raid)
		return


func _raid_of(entry) -> Raid:
	for raid: Raid in raids:
		if raid.entry == entry:
			return raid
	return null


## Alle Eingänge eines Hauses als Paar: der Punkt auf dem Gehweg davor und einer hinter der Schwelle - die
## Haustür UND die Zusatzeingänge großer Häuser (entry.extra_doors; ein blockgroßes Kaufhaus hat mehrere).
## Der Weg von der Straße bis hinter die Schwelle liegt auf der STADT-Karte: building_interiors baut für jede
## Tür einen Durchgang und behält im Erdgeschoss seine drei Streifen. Drinnen übernimmt die Etagen-Karte
## (building_interiors._sync_walker_map) - deshalb genügt hier ein Punkt, kein Weg.
func _door_points(entry) -> Array:
	var result: Array = []
	if entry == null or not is_instance_valid(entry.body):
		return result
	# VERSIEGELT (siehe Kopf): In door_normal steht dann eine zugemauerte Tür, extra_doors ist leer. Teilweise versiegelt
	# braucht nichts – building_interiors führt in door_normal/extra_doors dann nur die offenen.
	var interiors = _interiors()
	if interiors != null and interiors.has_method("all_sealed") and bool(interiors.all_sealed(entry)):
		return result
	var center: Vector3 = entry.body.global_position
	var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
	doors.append_array(entry.extra_doors)
	for door: Dictionary in doors:
		var normal: Vector3 = door["normal"]
		var along: Vector3 = normal.cross(Vector3.UP) * float(door["offset"])
		var face: float = MeshFactory.facade_half_extent(entry.size, normal)
		var wish: Vector3 = center + along + normal * (face + 1.3)
		wish.y = Terrain.ground_at(wish.x, wish.z) + 0.3 if Terrain.active else 0.3   # Gehweg vor der Tür
		var outside: Vector3 = _navigation.closest_point(wish)
		if _flat(outside, wish) > 1.5:
			continue  # vor dieser Tür liegt kein Gehweg (Gasse, Nachbargebäude)
		var inside: Vector3 = center + along + normal * (face - Config.WALL_THICKNESS - RAID_DOOR_DEPTH)
		result.append({"out": outside, "in": Vector3(inside.x, outside.y, inside.z)})
	return result


## Der Eingang, der von hier aus der nächste ist.
func _door_near(raid: Raid, from: Vector3) -> Dictionary:
	var best: Dictionary = raid.doors[0]
	for door: Dictionary in raid.doors:
		if _flat(from, door["out"]) < _flat(from, best["out"]):
			best = door
	return best


## Beamte für den Zugriff: die nächsten freien Polizisten rund um das Haus. Anders als am Tatort darf hier
## auch mitkommen, wer SCHON auf diesen Agenten schießt - genau die standen gemessen eine Minute lang vor
## dem Haus und feuerten ins Fenster. Die Schleife läuft nur, wenn ein Zugriff Leute braucht, und dann
## höchstens alle RAID_CALL_PAUSE Sekunden.
## MIT BULLI (Plan §3, RAID_TEAM_VAN): Steht ein Bulli an einem Tatort in RAID_RANGE, stellt zuerst seine Besatzung die Stürmer –
## wer schon draußen ist (Ring am Tatort), kommt sofort mit, wer noch drinsitzt, wird ausgeladen (crews.dispatch Modus "raid",
## Meldung über adopt). Ihre Plätze bleiben RAID_VAN_WAIT Sekunden frei; Fußbeamte füllen nur auf.
func _call_raiders(raid: Raid) -> bool:
	var vid := _raid_van(raid)
	if raid.raiders.size() + raid.van_pending >= raid.team:
		return true
	var interiors = _interiors()
	var crew_pool: Array = []
	var pool: Array = []
	for person in _crowd.pedestrians:
		if not _may_storm(person, raid, interiors):
			continue
		var distance := _flat(person.global_position, _door_near(raid, person.global_position)["out"])
		if distance > RAID_RANGE:
			continue
		if vid != 0 and _is_vehicle(_crew_id(person), raid.van):
			crew_pool.append([distance, person])
		else:
			pool.append([distance, person])
	crew_pool.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for candidate: Array in crew_pool:
		if raid.raiders.size() + raid.van_pending >= raid.team:
			break
		_enlist(raid, candidate[1])
		stats["raid_crew"] += 1
	if vid != 0:
		_raid_van_unload(raid)
	pool.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for candidate: Array in pool:
		if raid.raiders.size() + raid.van_pending >= raid.team:
			break
		_enlist(raid, candidate[1])
	return not raid.raiders.is_empty() or raid.van_pending > 0


func _may_storm(person, raid: Raid, interiors) -> bool:
	if person.role != Config.ROLE_POLICE or not _still_valid(person):
		return false
	if person.hold_still or person.persuaded_by != null or _storming.has(person):
		return false
	# Er hat es beim letzten Zugriff nicht bis zur Tür geschafft (RAID_TRAVEL_TIME). Ohne diese Zeile wäre
	# genau er der nächste Kandidat - er steht ja noch da, wo er stehengeblieben ist: am nächsten am Haus.
	if _raid_rest.has(person):
		return false
	# Posten am Fenstersims oder Dach (lookouts.gd) bleiben dort, und einen Trupp der Polizeizentrale
	# führt faction_squads.gd mit seiner eigenen Razzia - dem nimmt der Zugriff keine Leute weg.
	if person.has_meta("lookout") or person.has_meta("faction_hq"):
		return false
	if person.has_meta("garrison") and bool(person.get_meta("garrison")):
		return false
	# Wer gerade jemand anderen stellt (einen Punk, einen Milizionär), bleibt bei seinem Gefecht.
	var engaged_with = _npc_combat.target_of(person)
	if engaged_with != null and engaged_with != raid.agent:
		return false
	# controlled heißt: ein anderes System steuert ihn. Zwei davon geben ihn her – der TATORT (_busy: seine
	# Beamten stehen ohnehin schon vor diesem Haus, ein Ring um Patronenhülsen ist das kleinere Anliegen)
	# und das Gefecht gegen genau diesen Agenten. Eine laufende Personenkontrolle (police_patrol.gd) nicht.
	if person.controlled and not _busy.has(person) and engaged_with != raid.agent:
		return false
	# Nur von der Straße oder aus dem Erdgeschoss dieses Hauses: Wer selbst in einem anderen Haus oder in
	# einem Obergeschoss steht, kennt von dort keinen Weg hierher (seine Karte ist die seiner Etage).
	var where = interiors.building_of(person)
	return where == null or where == raid.entry


## Ein Beamter tritt dem Zugriff bei: angemeldet bei den Innenräumen (sonst öffnet sich das Haus für ihn
## nicht und seine Navigationskarte folgt der Etage nicht), Waffe gezogen, auf den Gesuchten angesetzt.
func _enlist(raid: Raid, person) -> void:
	# Stand er am Tatort im Ring, verlässt er ihn jetzt (sonst zerrten zwei Einsatzleitungen an ihm).
	var spot: Spot = _busy.get(person)
	if spot != null:
		for officer: Officer in spot.officers.duplicate():
			if officer.person == person:
				_drop(spot, officer, false)
				break
	var raider := Raider.new()
	raider.person = person
	raid.raiders.append(raider)
	_storming[person] = raid
	# DER GRUND, WARUM VORHER NIE JEMAND HINEINGING: Ein Streifenpolizist ist ein gewöhnlicher Passant und
	# läuft mit NAV_LAYER_WALKWAY (crowd_spawner._spawn). Die Erdgeschosse und ALLE Türdurchgänge
	# liegen aber auf NAV_LAYER_INTERIOR (city_navigation._make_interior_region, door_passages) – sein
	# Wegfinder kannte hinter der Schwelle kein einziges Polygon. Gemessen: Er lief bis an die Fassade
	# (24 m von der Hausmitte) und blieb dort 20 s stehen. Nur die Trupps der Zentralen bekommen den Layer
	# von Anfang an (crowd_spawner.spawn_unit). Beim Abrücken wird er wieder zurückgesetzt.
	raider.nav_layers = person.nav_agent.navigation_layers
	person.nav_agent.navigation_layers = raider.nav_layers | Config.NAV_LAYER_INTERIOR
	_interiors().watch_extra(person)
	person.set_meta("storming", true)  # npc_combat._led_by_raid: das Gefecht zieht ihn nicht mehr vors Haus
	person.wake(Config.RESPONSE_WAKE)
	person.controlled = true           # ab jetzt steuert dieser Zugriff ihn (police_patrol lässt ihn in Ruhe)
	person.facing_override = false
	person.hold_still = false          # eine angefangene Personenkontrolle hält ihn nicht mehr fest
	person.panic_time = 0.0
	person.speed_factor = Config.RESPONSE_RUN_SPEED
	person.set_weapon_drawn(true)
	_npc_combat.provoke(person, raid.agent)  # aggressiv: er greift an, sobald er ihn sieht
	if _sound <= 0.0:
		_sound = SOUND_PAUSE
		_sfx.play_police_at(person.global_position)


func _update_raid(raid: Raid, step: float) -> void:
	var interiors = _interiors()
	raid.time += step
	raid.call = maxf(raid.call - step, 0.0)
	raid.repath -= step
	# Gefallene, überzeugte und verschwundene Stürmer. NICHT über _still_valid: Wer in der Kabine sitzt, ist
	# displaced - ihn hier wegzuwerfen hieße, ihn mitten im Haus sich selbst zu überlassen.
	for raider: Raider in raid.raiders.duplicate():
		var person = raider.person
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
			_release_raider(raid, raider)
	# Bulli-Leute, die noch aussteigen, halten ihren Platz nur RAID_VAN_WAIT Sekunden – danach füllen Fußbeamte auf
	if raid.van_pending > 0:
		raid.van_wait += step
		if raid.leaving or raid.van_wait > RAID_VAN_WAIT or raid.van == null or not is_instance_valid(raid.van.node):
			raid.van_pending = 0
	if raid.raiders.is_empty() and raid.van_pending <= 0:
		raids.erase(raid)
		return
	if not raid.leaving:
		var level := _agent_level(raid, interiors)
		if level < 0 or not is_instance_valid(raid.entry.body):
			raid.leaving = true          # der Gesuchte ist weg: kein Grund mehr - und kein Grund für eine Sperre
		elif raid.time > RAID_TIMEOUT:
			# Notbremse je Haus - MIT Sperre. Ohne sie fände _start_raid im selben Takt denselben Gesuchten
			# im selben Haus wieder: Gemessen an einer Kopie mit RAID_TIMEOUT = 25 s liefen in 110 s vier
			# vollständige Sturm-Abzug-Sturm-Zyklen mit denselben vier Beamten. Die Bremse bremste nicht,
			# sie taktete nur - mit dem ausgelieferten Wert führe derselbe Trupp alle dreieinhalb Minuten
			# mit dem Aufzug herunter, zur Tür hinaus, kehrt und wieder hinauf.
			raid.leaving = true
			_raid_block[raid.entry] = RAID_BLOCK_TIME
		else:
			raid.level = level
	var inside := false
	for raider: Raider in raid.raiders:
		if interiors.building_of(raider.person) == raid.entry:
			inside = true
			break
	raid.no_entry = 0.0 if inside else raid.no_entry + step
	if raid.no_entry > RAID_DOOR_TIME:
		raid.leaving = true  # niemand kommt hinein: Tür versperrt oder der Weg zu weit
		_raid_block[raid.entry] = RAID_BLOCK_TIME
	if not raid.leaving and raid.call <= 0.0:
		raid.call = RAID_CALL_PAUSE
		_call_raiders(raid)
	var lead: bool = raid.repath <= 0.0
	if lead:
		raid.repath = RAID_REPATH
	for raider: Raider in raid.raiders.duplicate():
		_lead_raider(raid, raider, interiors, step, lead)
	if raid.raiders.is_empty() and raid.van_pending <= 0:
		raids.erase(raid)


## Etage, auf der der Gesuchte im gestürmten Haus steht - -1 beendet den Zugriff: Er ist tot, überzeugt,
## aus dem Haus heraus oder wird nicht mehr gesucht (Fahndungsstufe gefallen, getarnt).
func _agent_level(raid: Raid, interiors) -> int:
	var agent = raid.agent
	if agent == null or not is_instance_valid(agent) or not agent.is_alive():
		return -1
	if interiors.building_of(agent) != raid.entry:
		return -1
	if not agent in _npc_combat.police_hostile_agents():
		return -1
	return int(interiors.floor_of(agent))


## Ein Stürmer wird nicht über einen Zustandsautomaten geführt, sondern über das, was gerade IST: draußen,
## im Haus auf der falschen Etage oder beim Gesuchten. Ein eigener Automat müsste jede Fahrt, jeden Sturz,
## jeden Einsturz und jeden Notausgang nachhalten - building_interiors weiß das alles ohnehin besser.
func _lead_raider(raid: Raid, raider: Raider, interiors, step: float, lead: bool) -> void:
	var person = raider.person
	if interiors.is_riding(person) or person.is_down or person.is_psycho():
		return  # in der Kabine, am Boden oder Psycho (Psychogas): es gibt nichts zu befehlen
	person.wake(RAID_WAKE)
	# controlled und hold_still gehören dem Zugriff, solange er läuft. Eine Personenkontrolle, die im selben
	# Takt endet (police_patrol._end_check), setzte sie sonst zurück - und danach zerrte pedestrian.gd mit
	# einem eigenen Laufziel am selben Beamten, während _lead_raider ihn zur Tür schickt.
	person.controlled = true
	person.hold_still = false
	var here = interiors.building_of(person)

	# Draußen. Beim Abrücken ist genau das das Ziel, sonst geht es hinein.
	if here != raid.entry:
		if raid.leaving:
			_release_raider(raid, raider)
			return
		raider.stray = 0.0  # die Etagen-Notbremse gilt nur im Haus
		var door: Dictionary = _door_near(raid, person.global_position)
		var gap := _flat(person.global_position, door["out"])
		if gap < raider.best - RAID_GAIN:
			raider.best = gap   # er kommt voran: die Uhr darf von vorn anfangen
			raider.travel = 0.0
		else:
			raider.travel += step
			if raider.travel > RAID_TRAVEL_TIME:
				# Er kommt der Tür nicht mehr näher (versperrter Weg, festgefahren): Platz im Trupp
				# freigeben, damit _call_raiders jemand anderen holt - und ihn eine Weile nicht fragen.
				_raid_rest[person] = RAID_REST_TIME
				_release_raider(raid, raider)
				return
		_unstick(raider, step)
		if raider.nudge > 0.0:
			return  # er läuft gerade um die eigene Blockade herum
		if lead:
			person.speed_factor = Config.RESPONSE_RUN_SPEED
			person.move_to(door["in"])
		return

	# Im Haus: Der Weg zur Tür ist geschafft, ab hier zählt nur noch die Etage (RAID_STRAY_TIME).
	raider.travel = 0.0
	raider.best = INF
	raider.still = 0.0
	raider.nudge = 0.0
	raider.last = Vector3.INF
	var level: int = int(interiors.floor_of(person))
	var goal: int = 0 if raid.leaving else raid.level
	if level != goal:
		raider.stray += step
		if raider.stray > RAID_STRAY_TIME:
			raider.stray = 0.0
			interiors.put_outside(person)  # Notausgang wie bei faction_squads._recover_strays
			return
		if interiors.ride(person, goal, Config.COMPANION_REACH):
			return
		if lead:
			var cabin: Vector3 = interiors.lift_spot(raid.entry, level)
			if cabin.is_finite():
				person.speed_factor = Config.RESPONSE_RUN_SPEED
				person.move_to(cabin)
		return

	# Im Erdgeschoss und der Zugriff ist vorbei: hinaus. Den Umweg über die Tür baut building_interiors
	# (_ground_map) selbst, sobald das Ziel außerhalb des Grundrisses liegt.
	if raid.leaving:
		raider.stray += step  # kommt er nicht hinaus, hilft nach RAID_STRAY_TIME der Notausgang
		if raider.stray > RAID_STRAY_TIME:
			raider.stray = 0.0
			interiors.put_outside(person)
			return
		if lead:
			person.speed_factor = 1.0
			person.move_to(_door_near(raid, person.global_position)["out"])
		return
	raider.stray = 0.0

	# Auf der Etage des Gesuchten. Steht er ihm schon gegenüber, führt npc_combat.gd (Stellung, Abstand,
	# Feuer) - ein Laufbefehl von hier machte daraus ein Zittern.
	if person.in_combat and _npc_combat.target_of(person) == raid.agent \
			and interiors.building_of(raid.agent) == raid.entry \
			and int(interiors.floor_of(raid.agent)) == level:
		return
	if lead:
		person.speed_factor = Config.RESPONSE_RUN_SPEED
		person.move_to(_search_point(raid, raider, interiors, level))


## Wohin auf der Etage? Auf den Gesuchten zu, solange die Mechanik ihn dort führt: Sein Standort ist
## nachweislich Fußboden. Ist er gerade in der Kabine oder woanders, verteilt sich der Trupp auf die
## Raummitten aus building_interiors.floor_points() - auf der Stadt-Karte liegt oben kein einziges Polygon,
## ein selbst geratener Punkt läge auf der Straße darunter.
func _search_point(raid: Raid, raider: Raider, interiors, level: int) -> Vector3:
	var agent = raid.agent
	if is_instance_valid(agent) and not interiors.is_riding(agent) \
			and interiors.building_of(agent) == raid.entry and int(interiors.floor_of(agent)) == level:
		return agent.global_position
	var points: Array = interiors.floor_points(raid.entry, level, raid.team)
	if points.is_empty():
		return raider.person.global_position
	return points[maxi(raid.raiders.find(raider), 0) % points.size()]


## Festgefahren auf dem Weg zur Tür. In dieser Stadt friert ab und zu eine Figur ein, obwohl ihr Wegfinder
## einen Pfad hat und das Ziel erreichbar meldet: gemessen an Passanten OHNE jeden Einsatz bis zu 114 s am
## Stück. Ein Passant befreit sich selbst, indem er sich ein ANDERES Ziel sucht (pedestrian._stuck_time);
## einem Stürmer ist genau das abgeschnitten, weil controlled = true diese Rettung abschaltet. Also
## übernimmt der Zugriff sie: nach RAID_NUDGE_TIME ohne Fortschritt ein Punkt ein paar Meter zur Seite, die
## Richtung jedes Mal um den goldenen Winkel weiter - so läuft er nicht zweimal in dieselbe Ecke. Hilft auch
## das nicht, greift nach RAID_TRAVEL_TIME die Notbremse in _lead_raider.
func _unstick(raider: Raider, step: float) -> void:
	var person = raider.person
	if raider.nudge > 0.0:
		raider.nudge -= step
		return
	if _flat(person.global_position, raider.last) > RAID_PROGRESS:
		raider.last = person.global_position
		raider.still = 0.0
		return
	raider.still += step
	if raider.still < RAID_NUDGE_TIME:
		return
	raider.still = 0.0
	raider.turns += 1
	raider.last = person.global_position
	raider.nudge = RAID_NUDGE_HOLD
	var angle := GOLDEN_ANGLE * float(raider.turns)
	var wish: Vector3 = person.global_position + Vector3(cos(angle), 0.0, sin(angle)) * RAID_NUDGE_RANGE
	person.speed_factor = Config.RESPONSE_RUN_SPEED
	person.move_to(_navigation.closest_point(wish))



## Ein Stürmer ist fertig (draußen, gefallen, überzeugt): zurück ins Stadtleben. Abgemeldet wird er dabei
## auch bei den Innenräumen - aber erst hier, wenn er WIRKLICH draußen steht: Mitten im Haus abgemeldet,
## bliebe er auf der Etagen-Karte stehen, und niemand führte ihn je wieder herunter.
func _release_raider(raid: Raid, raider: Raider) -> void:
	raid.raiders.erase(raider)
	var person = raider.person
	_storming.erase(person)
	if not is_instance_valid(person):
		return
	# "storming" fällt IMMER weg, auch beim Bekehrten: npc_combat._led_by_raid gäbe einem Gefolgsmann mit
	# diesem Merkmal im Gefecht keinen Laufbefehl mehr – er bliebe stehen, statt dem Trupp zu folgen.
	if person.has_meta("storming"):
		person.remove_meta("storming")
	if person.persuaded_by != null:
		# Bekehrt: Navigations-Layer und Innenraum-Anmeldung gehören jetzt dem Gefolge. pedestrian.persuade hat
		# die Layer eines Gefolgsmanns gesetzt; die alten hier zurückzuschreiben (bis zu 0,5 s nach der
		# Bekehrung) sperrte ihn wieder aus Fahrbahn und Innenräumen aus. Und ein unwatch löschte die Anmeldung
		# bei building_interiors, die er braucht, um mit dem Trupp in Häuser zu gehen und Aufzug zu fahren.
		# Die Layer VOR dem Sturm gibt er aber an pedestrian weiter: persuade() merkt sich beim ersten Mal die
		# Layer, die er gerade trägt – mitten im Sturm also schon mit INNENRAUM. Nach einer Freigabe (Disrupter)
		# liefe er sonst als gewöhnlicher Beamter weiter durch jedes Haus.
		if raider.nav_layers != 0 and "_home_layers" in person:
			person._home_layers = raider.nav_layers
		return
	if raider.nav_layers != 0 and person.nav_agent != null:
		person.nav_agent.navigation_layers = raider.nav_layers  # wieder ein gewöhnlicher Passant
	var interiors = _interiors()
	if interiors != null:
		interiors.unwatch(person)
	# Bulli-Besatzung: zurück zum Bulli (police_crews.return_member) statt ins Stadtleben
	if _releasable(person) and not _crew_hands_back(person):
		_stand_down(person)


func _announce_raid(raid: Raid) -> void:
	if _banner == null:
		return
	var district: Dictionary = Districts.info(Districts.at_position(raid.doors[0]["out"]))
	var quarter: String = district["name"]
	_banner.post_for(null, "RAID: POLICE STORMING BUILDING – %s" % quarter.to_upper(), Config.RESPONSE_COLORS[3])   # Stufe 3: alle


## Bulli für diesen Zugriff (Plan §3): einer, der an einem Tatort oder auf einen Meistgesuchten angesetzt steht, mit Besatzung
## (drin oder draußen), höchstens RAID_RANGE vor der nächsten Tür. Gibt seine instance_id zurück (Meta crew_of seiner Leute),
## 0 = keiner – dann bleibt der Trupp bei RAID_TEAM wie bisher.
func _raid_van(raid: Raid) -> int:
	if _crews_node() == null:
		return 0
	if raid.van != null and (raid.leaving or not is_instance_valid(raid.van.node) or raid.van.driver != null):
		raid.van = null
		raid.van_pending = 0
	if raid.van == null:
		raid.team = RAID_TEAM
		if raid.leaving:
			return 0
		raid.van = _van_near_raid(raid)
		if raid.van == null:
			return 0
		raid.team = RAID_TEAM_VAN
	return raid.van.get_instance_id()


func _van_near_raid(raid: Raid):
	var candidates: Array = []
	for spot: Spot in spots:
		candidates.append_array(spot.vans)
	for job: WantedVan in _wanted:
		candidates.append(job.car)
	var best = null
	var best_d := RAID_RANGE
	for van in candidates:
		if not is_instance_valid(van.node) or van.driver != null or _crew_total(van) <= 0:
			continue
		var taken := false
		for other: Raid in raids:
			if other != raid and other.van == van:
				taken = true
				break
		if taken:
			continue
		var at: Vector3 = van.node.global_position
		var gap := _flat(at, _door_near(raid, at)["out"])
		if gap <= best_d:
			best = van
			best_d = gap
	return best


## Wer noch im Bulli sitzt, wird für den Zugriff ausgeladen (alle – kein Fahrer, Nutzer 2026-10-21). Bestellt wird einmal je Welle
## (van_pending), sonst bekäme police_crews alle RAID_CALL_PAUSE Sekunden denselben Auftrag. Ziel ist der Gehweg vor der Tür,
## die dem Bulli am nächsten ist; angekommen meldet police_crews die Leute über adopt (Meta crew_mode "raid").
func _raid_van_unload(raid: Raid) -> void:
	if raid.van == null or raid.van_pending > 0 or raid.leaving:
		return
	var room := raid.team - raid.raiders.size()
	var inside := _crew_inside(raid.van)
	var give := mini(room, inside)   # kein Fahrer mehr (Fixer 2026-10-21; vorher inside − 1, police_crews._keep_inside = 0)
	if give <= 0:
		return
	var door: Dictionary = _door_near(raid, raid.van.node.global_position)
	if not _dispatch(raid.van, door["out"], "raid", give):
		return
	raid.van_pending = give
	raid.van_wait = 0.0
	if is_instance_valid(raid.agent):
		raid.van.node.set_meta("crew_target", raid.agent)   # für police_crews: wen dieser Auftrag meint (darf es ignorieren)


## Ein ausgestiegener Bulli-Mann für einen Zugriff: zuerst der Zugriff, für den sein Bulli bestellt wurde, sonst der nächste
## laufende in RAID_RANGE mit freiem Platz. false = keiner (dann kommt er an den Tatort, adopt).
func _adopt_raider(person, pos: Vector3) -> bool:
	var id := _crew_id(person)
	var best: Raid = null
	var best_d := RAID_RANGE
	for raid: Raid in raids:
		if raid.leaving or raid.raiders.size() >= raid.team:
			continue
		if raid.van != null and _is_vehicle(id, raid.van):
			best = raid
			break
		var gap := _flat(pos, _door_near(raid, pos)["out"])
		if gap <= best_d:
			best = raid
			best_d = gap
	if best == null:
		return false
	_enlist(best, person)
	_raid_crew_arrived(best, person)
	stats["raid_crew"] += 1
	return true


func _raid_crew_arrived(raid: Raid, person) -> void:
	if raid.van != null and _is_vehicle(_crew_id(person), raid.van):
		raid.van_pending = maxi(raid.van_pending - 1, 0)


# ==============================================================================
#  BESATZUNGEN: STREIFENWAGEN, FLUGSTREIFE UND BULLI BRINGEN IHRE BEAMTEN MIT
# ==============================================================================

## ANMELDUNG EINES AUSGESTIEGENEN (police_crews.gd ruft das, wenn ein Beamter von der Tür auf dem Gehweg angekommen ist). Modus aus
## der Meta crew_mode: "raid" = in den Zugriff, für den sein Bulli Leute stellt; sonst (auch "scene") in den Ring des Tatorts –
## zuerst der Tatort, dem sein Fahrzeug gehört (Meta crew_of), dann der nächste bei pos, sonst ein neuer OHNE Hitze (Stufe 0: er
## sieht sich die Stelle RESPONSE_SEARCH_TIME Sekunden an, dann geht es zurück). crew_of bleibt stehen: Daran erkennen
## _call_officers (zählt ihn als Besatzung) und _drop (zurück zum Wagen statt _stand_down), wem er gehört.
## true = übernommen; false = kein Einsatz möglich (Polizei abgeschaltet, Tatortliste voll, tot, bekehrt) – police_crews holt
## ihn dann selbst zurück.
func adopt(person, pos: Vector3) -> bool:
	if process_mode == Node.PROCESS_MODE_DISABLED or not _still_valid(person) or person.persuaded_by != null:
		return false
	var raid_mode: bool = person.has_meta("crew_mode") and str(person.get_meta("crew_mode")) == "raid"
	if _storming.has(person):
		if raid_mode:
			_raid_crew_arrived(_storming[person], person)
		return true
	if _busy.has(person):
		return true
	if raid_mode and _adopt_raider(person, pos):
		return true
	var spot: Spot = _crew_spot(person, pos)
	if spot == null:
		return false
	# KONTINGENT (Feinschliff 2026-10-21): Ein Ausgestiegener kommt nur, solange der Tatort unter RESPONSE_OFFICERS seiner Stufe
	# ist – sonst steigt er wieder ein (police_crews), statt den Tatort aufzublähen: Gefechts-Aussteiger ringsum, deren Ziel weg
	# ist, und Besatzungen, die erst nach CREW_PENDING_MAX ankamen, als Fußbeamte die Lücke schon gefüllt hatten.
	if spot.stage > 0 and spot.officers.size() >= int(Config.RESPONSE_OFFICERS[spot.stage]):
		return false
	_assign(spot, person, true)
	stats["adopted"] += 1
	return true


## Tatort für einen Ausgestiegenen: der seines Fahrzeugs, sonst der nächste (Ort oder Ziel), sonst ein neuer ohne Hitze.
## Ein bestehender Tatort wird dabei NICHT angeheizt (_add_heat setzte quiet/settled zurück, der Einsatz kühlte nie ab).
func _crew_spot(person, pos: Vector3) -> Spot:
	var id := _crew_id(person)
	if id != 0:
		for spot: Spot in spots:
			for v in _vehicles_of(spot):
				if _is_vehicle(id, v):
					return spot
	var near: Spot = _spot_near(pos)
	if near != null:
		return near
	for spot: Spot in spots:
		if _flat(spot.goal, pos) <= Config.RESPONSE_MERGE_RANGE:
			return spot
	if spots.size() >= Config.RESPONSE_MAX_SPOTS:
		return null
	var fresh := Spot.new()
	fresh.pos = pos
	fresh.goal = _ground_at(pos)
	spots.append(fresh)
	return fresh


func _vehicles_of(spot: Spot) -> Array:
	var all: Array = spot.cars.duplicate()
	all.append_array(spot.vans)
	all.append_array(spot.landers)
	return all


## Ein Beamter aus einem Fahrzeug (Meta crew_of = instance_id des Fahrzeugs, police_crews), 0 = gewöhnlicher Fußbeamter.
static func _crew_id(person) -> int:
	if person == null or not is_instance_valid(person) or not person.has_meta("crew_of"):
		return 0
	return int(person.get_meta("crew_of"))


## Gehört die instance_id (Meta crew_of) zu diesem Fahrzeug? Vertrag: die des Fahrzeugs selbst (Traffic.Car bzw. Drone) – die
## seines Knotens zählt vorsichtshalber mit.
static func _is_vehicle(id: int, v) -> bool:
	if id == 0 or v == null or not (v is Object):
		return false
	if (v as Object).get_instance_id() == id:
		return true
	var node = v.get("node")
	# erst is_instance_valid, dann is: `is` auf einem freigegebenen Knoten (abgeschossener Wagen) ist ein Laufzeitfehler
	return is_instance_valid(node) and node is Object and (node as Object).get_instance_id() == id


## Beim Abrücken (_drop, _release_raider): Ein Beamter aus einem Fahrzeug geht zum Wagen zurück (police_crews.return_member) –
## true heißt, police_crews führt ihn ab jetzt, _stand_down entfällt. false: Er wird ein gewöhnlicher Fußbeamter (kein Fahrzeug
## mehr = Waise, police_crews räumt ihn außer Sicht ab), oder er war nie Besatzung. Versteckte (displaced: schon wieder
## eingestiegen) gehören police_crews ohnehin. Bekehrte nie: Die gehören dem Gefolge.
func _crew_hands_back(person) -> bool:
	if _crew_id(person) == 0 or person.persuaded_by != null:
		return false
	var c = _crews_node()
	if c == null:
		return false
	if person.displaced:
		return true
	if c.has_method("return_member") and bool(c.return_member(person)):
		stats["returned"] += 1
		return true
	stats["orphaned"] += 1
	return false


## police_crews.gd – nachgereicht (crews) oder über den Knotennamen „PoliceCrews“ neben diesem Knoten gefunden. null: Es gibt
## keine Besatzungen (Paket fehlt, SW2_CREWS=0, abgeschaltet) – dann läuft der Einsatz genau wie vor dem Umbau.
func _crews_node():
	if crews != null and not (crews is Node and is_instance_valid(crews)):
		crews = null
	if crews == null:
		var host := get_parent()
		if host == null:
			return null
		var found = host.get_node_or_null("PoliceCrews")
		if found == null:
			found = host.get("police_crews")
		if not (found is Node and is_instance_valid(found) and found.has_method("dispatch")):
			return null
		crews = found
	return null if crews.process_mode == Node.PROCESS_MODE_DISABLED else crews


func _crew_inside(v) -> int:
	var c = _crews_node()
	return int(c.crew_inside(v)) if c != null and c.has_method("crew_inside") else -1


func _crew_out(v) -> int:
	var c = _crews_node()
	return int(c.crew_out(v)) if c != null and c.has_method("crew_out") else 0


func _crew_total(v) -> int:
	var c = _crews_node()
	return int(c.crew_total(v)) if c != null and c.has_method("crew_total") else 0


## Beamte, die mit einem Fahrzeug zu diesem Tatort unterwegs sind (drinsitzend oder auf dem Weg von der Tür). Hält OUT_MAX einen
## angekommenen Auftrag zu lange fest, lässt police_crews ihn verfallen (OUT_FULL_GIVEUP); ein Auftrag, der nach CREW_PENDING_MAX
## noch nicht ausgeladen ist (Stau, Flugstreife unterwegs im Gefecht), zählt nicht mehr – dann kommen hier Fußbeamte nach.
func _crew_pending(spot: Spot) -> int:
	var c = _crews_node()
	if c == null or not c.has_method("pending_for"):
		return 0
	return maxi(int(c.pending_for(spot.goal, Config.RESPONSE_MERGE_RANGE, CREW_PENDING_MAX)), 0)


## KONTINGENT (Feinschliff 2026-10-21): So viele Besatzungs-Beamte darf dieser Tatort noch bestellen – RESPONSE_OFFICERS der
## Stufe minus alle, die schon da sind (Fuß und Besatzung), minus alle schon bestellten (crews.pending_for).
func _crew_room(spot: Spot) -> int:
	return maxi(int(Config.RESPONSE_OFFICERS[spot.stage]) - spot.officers.size() - _crew_pending(spot), 0)


func _dispatch(v, goal: Vector3, mode: String, n: int) -> bool:
	var c = _crews_node()
	if c == null or n <= 0 or not c.has_method("dispatch"):
		return false
	c.dispatch(v, goal, mode, n)
	return true


func _recall(v) -> void:
	var c = _crews_node()
	if c != null and c.has_method("recall"):
		c.recall(v)


## So viele sollen am Tatort aussteigen (Plan §3): Kein Fahrer bleibt sitzen (Nutzer 2026-10-21: „auto brauchen keinen fahrer“,
## glass_plan §8 – alle dürfen aussteigen, der Wagen steht dann leer). Streife (Stufe 1, Streifenwagen): 1–2. Ab Stufe 2 alle –
## auch beim Bulli und bei der gelandeten Flugstreife (wer im Gefecht drin bleibt und schießt, entscheidet die Besatzung selbst).
func _crew_wish(v, stage: int, kind: String, dice := false) -> int:
	var inside := _crew_inside(v)
	if inside <= 0:
		return 0
	var out := inside
	if kind == "car" and stage <= 1:
		out = mini(out, 2 if dice and _rng.randf() < 0.5 else 1)
	return out


## Stufe gestiegen, während der Wagen noch fährt bzw. die Flugstreife noch nicht aufgesetzt hat: größere Zahl nachbestellen.
func _raise_job(spot: Spot, v, kind: String) -> void:
	if spot.stage < 2 or not spot.jobs.has(v) or _crew_out(v) > 0:
		return   # ist schon jemand draußen, läuft die Ausladung bereits – police_crews bekäme sonst einen zweiten Auftrag
	if kind == "flyer":
		if int(_lander_state.get(v, 0)) != 0:
			return
	elif not _en_route(v):
		return
	# Kontingent (_crew_room): der eigene, noch nicht ausgeladene Auftrag zählt in pending schon mit – ihn wieder dazurechnen
	var n := mini(_crew_wish(v, spot.stage, kind), _crew_room(spot) + int(spot.jobs[v]))
	if n > int(spot.jobs[v]) and _dispatch(v, spot.goal, "scene", n):
		spot.jobs[v] = n
		stats["redispatch"] += 1


## Bodenwagen noch auf dem Weg (nicht angekommen, nicht am Bordstein).
static func _en_route(car) -> bool:
	return car.routing and not car.arrived and not car.at_curb and not car.gliding and not car.parked


## Steht der Wagen schon in einem Auftrag, den nicht dieser Einsatz vergeben hat (crew_stop von police_crews, Mission)?
func _foreign_job(car) -> bool:
	return _crew_stop(car) and not _busy_cars.has(car) and not _departing(car)


## Hält der Wagen mit Besatzung am Bordstein (traffic.Car.crew_stop, P3)? Fehlt das Feld (älterer Verkehr), nie.
static func _crew_stop(car) -> bool:
	return "crew_stop" in car and bool(car.get("crew_stop"))


func _departing(v) -> bool:
	for entry: Dictionary in _departures:
		if entry["v"] == v:
			return true
	return false


func _vehicle_alive(v, kind: String) -> bool:
	if v == null:
		return false
	if kind == "flyer":
		return drones != null and is_instance_valid(drones) and drones.drones.has(v) and is_instance_valid(v.node) \
			and int(v.state) != DRONE_CRASH
	return is_instance_valid(v.node) and v.driver == null


## Wegsuch-Eimer des Stadtlebens (walker.path_token: höchstens eine Abfrage je Physikbild, 5/s) – fehlt er, immer frei.
func _path_token() -> bool:
	if not _token_fn:
		return true
	if bool(_walker_script.call("path_token")):
		return true
	# Eimer leer – im Fenster nehmen ihn die Passanten in jedem Physikbild, bevor dieser Takt fragt (Integrationslauf 2026-10-21:
	# Besatzungen blieben am Bordstein stehen). Höchstens alle CREW_QUERY_MS eine eigene Abfrage, weiter EINE je Physikbild.
	var now := Time.get_ticks_msec()
	if not _claim_fn or now - _crew_query_ms < CREW_QUERY_MS:
		return false
	if bool(_walker_script.call("claim_nav_query")):
		_crew_query_ms = now
		return true
	return false


func _squads_node():
	if faction_squads != null and not (faction_squads is Object and is_instance_valid(faction_squads)):
		faction_squads = null
	if faction_squads == null:
		var host := get_parent()
		var found = host.get("faction_squads") if host != null else null
		if found is Object and is_instance_valid(found):
			faction_squads = found
	return faction_squads


## Liefert die Polizeizentrale Nachschub (Radar, faction_squads.supplies)? Ohne Zentrale/Fraktionen: ja.
func _police_supplied() -> bool:
	var fs = _squads_node()
	return fs == null or not fs.has_method("supplies") or bool(fs.supplies("police"))


# --- Flugstreifen, die landen ----------------------------------------------------------------------------------------

## FLY_LANDERS je Stufe: police_drones sucht die nächste Streife mit Besatzung (request_landing) und einen Landeplatz auf der
## Fahrbahn; police_crews bekommt den Auftrag sofort (dispatch) und setzt die Leute ab, sobald sie aufgesetzt hat (Signal landed).
func _call_landers(spot: Spot, reach: float) -> void:
	var want: int = int(FLY_LANDERS[spot.stage])
	if spot.landers.size() >= want or spot.land_tries >= LAND_TRIES:
		return
	if _crews_node() == null or not drones.has_method("request_landing"):
		return
	_wire_drones()
	while spot.landers.size() < want and spot.land_tries < LAND_TRIES:
		if _crew_room(spot) <= 0:
			return   # Kontingent voll: eine Landung ohne Aussteiger wäre nur Spursperre (Versuch nicht verbraucht)
		spot.land_tries += 1
		var d = drones.request_landing(spot.goal, reach)
		if d == null or _landers.has(d):
			break
		_released.erase(d)
		for entry: Dictionary in _departures.duplicate():
			if entry["v"] == d:
				_departures.erase(entry)   # wartete noch aufs Abheben: gleich weiter zum nächsten Einsatz
		spot.landers.append(d)
		_landers[d] = spot
		_lander_state[d] = 0
		var n := mini(_crew_wish(d, spot.stage, "flyer"), _crew_room(spot))
		if _dispatch(d, spot.goal, "scene", n):
			spot.jobs[d] = n
		stats["landers"] += 1


func _wire_drones() -> void:
	if drones == null or _wired_drones == drones:
		return
	_wired_drones = drones
	if drones.has_signal("landed"):
		drones.connect("landed", _on_drone_landed)
	if drones.has_signal("landing_failed"):
		drones.connect("landing_failed", _on_drone_landing_failed)
	if drones.has_signal("lifted"):
		drones.connect("lifted", _on_drone_lifted)


func _on_drone_landed(d) -> void:
	if _landers.has(d):
		_lander_state[d] = 1
	elif _released.has(d):
		# Abgeblasen, aber das Sinken war nicht mehr umkehrbar: Besatzung zurückrufen, dann gleich wieder abheben. Eine Gefechts-
		# landung, die die Besatzung SELBST beschlossen hat (Wunsch 2: „das müssen sie selbst entscheiden“), ist das nicht – die
		# bleibt unangetastet (Review 2026-10-21: ein liegengebliebenes _released brach jede spätere eigene Landung sofort ab).
		_released.erase(d)
		if not _own_landing(d):
			_depart_later(d, "flyer")


func _on_drone_landing_failed(d) -> void:
	_released.erase(d)
	if _landers.has(d):
		var spot: Spot = _landers[d]
		_forget_lander(spot, d)
		_recall(d)   # Auftrag bei police_crews zurücknehmen – sie bleibt in der Luft


## Hob von selbst ab (Treffer bei voller Besatzung, Schwarzes Loch – police_drones): gehört nicht mehr zum Tatort. Wer draußen
## ist, führt police_crews weiter (zurück oder Waise).
func _on_drone_lifted(d) -> void:
	_released.erase(d)
	if _landers.has(d):
		_forget_lander(_landers[d], d)
	for entry: Dictionary in _departures.duplicate():
		if entry["v"] == d:
			_departures.erase(entry)


## Landet diese Streife gerade aus eigenem Entschluss (Gefecht, police_drones landing_job.own)?
func _own_landing(d) -> bool:
	if drones == null or not is_instance_valid(drones) or not drones.has_method("landing_job"):
		return false
	var job: Variant = drones.landing_job(d)
	return job is Dictionary and bool((job as Dictionary).get("own", false))


func _forget_lander(spot: Spot, d) -> void:
	spot.landers.erase(d)
	spot.jobs.erase(d)
	_landers.erase(d)
	_lander_state.erase(d)


## Tatort vorbei: Gelandete warten auf ihre Leute und heben dann ab (_update_departures); noch im Anflug wird abgebrochen.
func _free_lander(spot: Spot, d) -> void:
	var landed: bool = int(_lander_state.get(d, 0)) == 1
	_forget_lander(spot, d)
	if not _vehicle_alive(d, "flyer"):
		return
	if landed:
		_depart_later(d, "flyer")
		return
	_recall(d)
	_released[d] = true   # VOR release_landing: ein sofortiges lifted (schon in der Luft) räumt es gleich wieder ab
	if drones.has_method("release_landing"):
		drones.release_landing(d)
	# Wirkte das sofort und ohne Signal (Auftrag noch unterwegs gelöscht, Anflug hoch oben abgebrochen -> gleich Streife), landet
	# sie für diesen Auftrag nie mehr: nichts zu merken. Sonst (Abheben läuft, LIFT) räumt lifted den Eintrag ab.
	if drones.has_method("landing_job") and (drones.landing_job(d) as Dictionary).is_empty():
		_released.erase(d)


# --- Bulli -------------------------------------------------------------------------------------------------------

## Ab VAN_STAGE ein Bulli: zuerst einer aus dem Verkehr in VAN_RANGE, sonst einer vom Nachschub (traffic.spawn_service, nur wenn
## die Polizeizentrale liefert – wie beim Müllwagen zieht das aus dem Verkehrs-Zufall, mitten im Spiel hinnehmbar).
func _call_van(spot: Spot) -> void:
	if spot.stage < VAN_STAGE or not spot.vans.is_empty() or spot.van_tries >= VAN_TRIES or _traffic == null:
		return
	if _crews_node() == null:
		return   # ohne Besatzung wäre der Bulli nur ein leerer Wagen mehr vor dem Tatort
	spot.van_tries += 1
	var van = _free_van(spot.goal, VAN_RANGE)
	if van == null:
		van = _spawn_van()
	if van == null:
		return
	if _send_car(spot, van, "van"):
		spot.vans.append(van)
		_busy_cars[van] = spot
		stats["vans"] += 1


## Nächster freier Bulli mit Besatzung an Bord (niemand draußen, kein Fahrer, kein fremder Auftrag).
func _free_van(goal: Vector3, reach: float):
	var best = null
	var best_d := reach
	for car in _traffic.cars:
		if car.type_name != "van" or car.flyer or not is_instance_valid(car.node) or _busy_cars.has(car):
			continue
		if car.driver != null or not car.occupants.is_empty():
			continue
		if car.routing and not car.parked:
			continue   # fährt schon ein Ziel an (Autopilot, Halter, Einsatz)
		var gap := _flat(car.node.global_position, goal)
		if gap > best_d:
			continue
		if _crew_inside(car) <= 0 or _crew_out(car) > 0 or _foreign_job(car):
			continue
		best = car
		best_d = gap
	return best


func _spawn_van():
	if not _traffic.has_method("spawn_service") or not _police_supplied():
		return null
	for van in _spawned_vans.duplicate():
		if not is_instance_valid(van.node):
			_spawned_vans.erase(van)
	if _spawned_vans.size() >= VAN_SPAWN_MAX:
		return null
	var van = _traffic.spawn_service("van")
	if van == null:
		return null
	_spawned_vans.append(van)
	stats["vans_spawned"] += 1
	return van if _crew_inside(van) > 0 else null


# --- Abfahrt erst, wenn alle drin sind -------------------------------------------------------------------------------

func _depart_later(v, kind: String) -> void:
	if not _departing(v):
		_departures.append({"v": v, "kind": kind, "t": 0.0, "recalled": false})


## Ein Fahrzeug fährt bzw. fliegt erst ab, wenn seine Besatzung wieder drin ist (crews.ready_to_leave: alle drin, alle tot oder
## deren RETURN_TIMEOUT) – spätestens nach DEPART_TIMEOUT. Solange ein laufender Zugriff Leute dieses Bullis hat, wird nicht
## einmal zurückgerufen (die Stürmer gehören dem Zugriff, _release_raider schickt sie danach selbst zurück).
func _update_departures(step: float) -> void:
	for d in _released.keys():
		if not _vehicle_alive(d, "flyer"):
			_released.erase(d)   # abgestürzt oder ersetzt: nichts mehr zu merken
	for entry: Dictionary in _departures.duplicate():
		var v = entry["v"]
		var kind: String = entry["kind"]
		if not _vehicle_alive(v, kind) or _busy_cars.has(v) or _landers.has(v):
			_departures.erase(entry)   # weg, gestohlen oder schon wieder im Einsatz
			continue
		if not bool(entry["recalled"]):
			if _van_in_raid(v):
				_keep_on_duty(v, kind)
				continue
			_recall(v)
			entry["recalled"] = true
		entry["t"] = float(entry["t"]) + step
		var c = _crews_node()
		var ready: bool = c == null or not c.has_method("ready_to_leave") or bool(c.ready_to_leave(v)) \
			or float(entry["t"]) >= DEPART_TIMEOUT
		if not ready:
			_keep_on_duty(v, kind)
			continue
		_departures.erase(entry)
		_leave(v, kind)
		stats["departed"] += 1


func _van_in_raid(v) -> bool:
	for raid: Raid in raids:
		if raid.van == v and not raid.leaving:
			return true
	return false


func _keep_on_duty(v, kind: String) -> void:
	if kind == "car":
		_traffic.set_duty(v, 2.0)
		_traffic.wake_car(v, 2.0)


func _leave(v, kind: String) -> void:
	if kind == "flyer":
		if drones != null and is_instance_valid(drones) and drones.has_method("release_landing"):
			drones.release_landing(v)
		return
	if v.node.has_meta("crew_target"):
		v.node.remove_meta("crew_target")
	if "crew_stop" in v:
		v.set("crew_stop", false)
	if _traffic.has_method("leave_curb"):
		_traffic.leave_curb(v)
	elif v.routing or v.at_curb or v.gliding:
		_traffic.clear_route(v)


# --- MEISTGESUCHT: Bulli im Modus „fight" ------------------------------------------------------------------------------

## Jede Sekunde (Plan §3): Ist ein Agent MEISTGESUCHT (notoriety Stufe 3), fährt ein Bulli zu seinem ungefähren Aufenthaltsort
## (faction_squads.goal_for: letzte frische Sichtung, sonst ± TIP_ERROR) und lädt dort im Modus „fight“ aus. Höchstens
## WANTED_VAN_MAX gleichzeitig (auch fremd geschickte zählen), alle WANTED_VAN_PAUSE Sekunden einer mehr, nur mit Nachschub.
func _update_wanted(step: float) -> void:
	_wanted_time += step
	if _wanted_time < WANTED_VAN_TICK:
		return
	var span := _wanted_time
	_wanted_time = 0.0
	_wanted_pause = maxf(_wanted_pause - span, 0.0)
	for job: WantedVan in _wanted.duplicate():
		_update_wanted_van(job, span)
	if not wanted_vans_enabled or _wanted_pause > 0.0 or _traffic == null or _npc_combat == null:
		return
	if notoriety == null or not is_instance_valid(notoriety) or _crews_node() == null:
		return
	if int(notoriety.top_stage()) < 3 or max_stage < 3 or _wanted_vans_out() >= WANTED_VAN_MAX or not _police_supplied():
		return
	var agent = _most_wanted()
	if agent == null:
		return
	_wanted_pause = 5.0   # misslingt es (kein Bulli, kein Weg), nicht jede Sekunde neu suchen
	var goal := _tip_for(agent)
	var van = _free_van(goal, INF)
	if van == null:
		van = _spawn_van()
	if van == null or not _drive_out(van, goal):
		return
	_wanted_pause = WANTED_VAN_PAUSE
	var job := WantedVan.new()
	job.car = van
	job.agent = agent
	job.goal = goal
	job.retarget = WANTED_VAN_RETRY
	_wanted.append(job)
	_busy_cars[van] = job
	van.node.set_meta("crew_target", agent)   # für police_crews: wen dieser Auftrag meint (darf es ignorieren)
	_dispatch(van, goal, "fight", _crew_wish(van, 3, "van"))
	stats["wanted_vans"] += 1
	_announce_van(goal)


func _update_wanted_van(job: WantedVan, span: float) -> void:
	var car = job.car
	if not is_instance_valid(car.node) or car.driver != null:
		_end_wanted(job, false)
		return
	job.time += span
	var agent = job.agent
	var alive: bool = agent != null and is_instance_valid(agent) and agent.is_alive()
	var hot: bool = alive and notoriety != null and is_instance_valid(notoriety) and int(notoriety.stage(agent)) >= 2
	job.calm = 0.0 if hot else job.calm + span
	if not alive or job.calm >= WANTED_VAN_CALM or job.time >= WANTED_VAN_JOB:
		_end_wanted(job, true)
		return
	_traffic.set_duty(car, 4.0)
	_traffic.wake_car(car, 4.0)
	# Nachführen, solange er noch fährt und noch niemand ausgestiegen ist
	job.retarget -= span
	if job.retarget > 0.0 or not _en_route(car) or _crew_out(car) > 0:
		return
	job.retarget = WANTED_VAN_RETRY
	if _flat(agent.global_position, job.goal) < WANTED_VAN_REDRIVE:
		return
	var goal := _tip_for(agent)
	if _traffic.drive_to(car, goal, true):
		job.goal = goal
		_dispatch(car, goal, "fight", _crew_wish(car, 3, "van"))


func _end_wanted(job: WantedVan, depart: bool) -> void:
	_wanted.erase(job)
	_busy_cars.erase(job.car)
	if depart and is_instance_valid(job.car.node) and job.car.driver == null:
		_depart_later(job.car, "car")
	elif is_instance_valid(job.car.node) and job.car.driver != null and "crew_stop" in job.car:
		# Gestohlen: kein Einsatz mehr – crew_stop bliebe sonst ewig stehen, der Bulli zählte für immer als fremder Fahndungs-
		# Bulli (_wanted_vans_out), und der Wagen des Agenten glitte an jedem Ziel an den Bordstein (Review 2026-10-21)
		job.car.set("crew_stop", false)


## Bullis im Fahndungseinsatz: eigene plus fremd beauftragte (crew_stop ohne Tatort dieses Einsatzes – police_crews). NICHT
## mitgezählt (Review 2026-10-21): Bullis einer Mission (Meta "mission_vehicle", abgestellt/wartend tragen sie crew_stop
## dauerhaft – zwei PARKED-Bullis sperrten sonst den MEISTGESUCHT-Bulli für die ganze Mission) und gestohlene (Agent am Steuer).
func _wanted_vans_out() -> int:
	var n := _wanted.size()
	for car in _traffic.cars:
		if car.type_name != "van" or not is_instance_valid(car.node) or car.driver != null:
			continue
		if car.node.has_meta("mission_vehicle"):
			continue
		if _foreign_job(car):
			n += 1
	return n


## Der Meistgesuchte, auf den bisher die wenigsten Bullis angesetzt sind.
func _most_wanted():
	var best = null
	var best_n := 1 << 30
	for agent in _npc_combat.police_hostile_agents():
		if int(notoriety.stage(agent)) < 3:
			continue
		var n := 0
		for job: WantedVan in _wanted:
			if job.agent == agent:
				n += 1
		if n < best_n:
			best = agent
			best_n = n
	return best


## Ungefährer Aufenthaltsort wie bei den Fahndungstrupps (faction_squads.goal_for), sonst ± WANTED_TIP_ERROR um den Agenten.
func _tip_for(agent) -> Vector3:
	var fs = _squads_node()
	if fs != null and fs.has_method("goal_for"):
		return fs.goal_for(agent)
	var angle := _rng.randf() * TAU
	var tip: Vector3 = agent.global_position + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf() * WANTED_TIP_ERROR
	return _ground_at(tip)


func _announce_van(goal: Vector3) -> void:
	if _banner == null:
		return
	var district: Dictionary = Districts.info(Districts.at_position(goal))
	var quarter: String = district["name"]
	_banner.post_for(null, "MOST WANTED: POLICE VAN DISPATCHED – %s" % quarter.to_upper(), Config.RESPONSE_COLORS[3])   # Stufe 3: alle


# ==============================================================================
#  MELDUNG AN DEN SPIELER
# ==============================================================================

func _announce(spot: Spot) -> void:
	if _banner == null or spot.banner > 0.0:
		return
	spot.banner = BANNER_PAUSE
	var district: Dictionary = Districts.info(Districts.at_position(spot.goal))
	var quarter: String = district["name"]
	var label: String = Config.RESPONSE_STAGE_NAMES[spot.stage]
	var what := "EXPLOSION" if spot.blast else "SHOTS FIRED"
	var color: Color = Config.RESPONSE_COLORS[spot.stage]
	_banner.post_for(null, "%s: %s – %s" % [label, what, quarter.to_upper()], color)   # Multiplayer Stufe 3: Weltmeldung an alle


# ==============================================================================
#  HILFEN
# ==============================================================================

## Macht die Waffe in der Hand des Schützen überhaupt Lärm? (Siehe LOUD_KINDS.)
static func _is_loud(shooter) -> bool:
	if shooter == null or not is_instance_valid(shooter):
		return false
	var weapon: String = str(shooter.get("weapon_name"))
	if weapon.is_empty() or weapon == "<null>":
		return false
	return WeaponStats.of(weapon).get("kind", "") in LOUD_KINDS


static func _is_police(node) -> bool:
	return node != null and is_instance_valid(node) and node.get("role") == Config.ROLE_POLICE


## Polizei IM DIENST: ein Beamter, der nicht bekehrt ist. Ein Gefolgsmann behält die Rolle police, schießt und tötet aber
## für den Spieler – seine Schüsse heizen an, seine Toten werden gemeldet wie die der Agenten.
static func _police_force(node) -> bool:
	return _is_police(node) and node.get("persuaded_by") == null


static func _still_valid(person) -> bool:
	return is_instance_valid(person) and not person.is_dead and not person.is_down and not person.displaced \
		and not person.is_psycho()


## Sperrzeiten herunterzählen (_raid_block je Haus, _raid_rest je Beamter). Wessen Schlüssel es nicht mehr
## gibt - ein abgeräumtes Haus, ein gefallener Beamter -, fällt gleich mit heraus: Diese Tabellen sollen
## nichts am Leben halten, was die Stadt längst vergessen hat.
static func _count_down(timers: Dictionary, span: float) -> void:
	for key in timers.keys():
		if key is Object and not is_instance_valid(key):
			timers.erase(key)
			continue
		timers[key] = float(timers[key]) - span
		if float(timers[key]) <= 0.0:
			timers.erase(key)



static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
