extends Node
## street_crime.gd – Punks machen dumme Dinge. Alle Config.CRIME_INTERVAL Sekunden passiert in der Stadt
## GENAU EIN Verbrechen: Ein wacher Unguided knallt jemanden ab oder klaut sich einen abgestellten Wagen
## und dreht damit eine Runde. Das soll Stadtleben erzeugen, keine Rechenlast – darum:
##   - immer nur ein laufender Fall (zwei beschäftigte Punks sieht ohnehin niemand),
##   - nur Täter in Kamera-Nähe (was der Spieler nicht sieht, muss auch nicht stattfinden),
##   - nur vier Takte je Sekunde, dazwischen zählt bloß ein Timer herunter,
##   - Raycasts nur für die drei nächsten Opfer, nicht für die halbe Straße.
## Geschossen wird hier NICHT selbst: npc_combat.provoke() übernimmt den Punk als Kämpfer, damit Waffe
## ziehen, Zielen, Feuerstöße, Treffer, Panik ringsum und das Einschreiten der Polizei genau so ablaufen
## wie bei jedem anderen Gefecht auch.
## Der eigene Würfel ist Pflicht: Die ganze Stadt hängt an einem einzigen RNG, ein zusätzlicher Zug daraus würde jedes Haus
## verschieben. SAAT (Nutzer 2026-10-20: „wenn ich die map restarte dann bewegen sie sich gleich. arbeite mit seeds“): Alle drei
## Würfel hier (Verbrechen, Halter, Ankünfte) kommen aus der Saat des Stadtlebens (life_seed.gd, je Karte, im Editor änderbar)
## mit eigenem Salz – gleiche Karte + gleiche Saat = dieselbe Folge, andere Saat = andere. Vorher CITY_SEED + 7331/7349.
##
## HALTER KEHREN ZURÜCK (Nutzer 2026-10-19: „so könnte ich eine trigger explossive hinter einem auto verstecken, sobald ein npc
## einsteigt könnte ich den dann in die luft jagen“): Ab und zu (OWNER_INTERVAL, nur nahe der Kamera) geht ein gewöhnlicher
## Passant (Zivilist, Wissenschaftler – keine Agenten, kein Gefolge, keine Missionsfiguren, Posten, Trupps, Hostessen, Polizei,
## niemand in einer Pause) zu einem abgestellten Wagen, schließt auf (Warnblinker zweimal, traffic.blink_unlock), steigt ein und
## fährt als ganz normaler Verkehr los. DERSELBE KÖRPER sitzt unsichtbar im Wagen wie beim Autodieb – darum trifft ihn die
## Autobombe (remote_bombs.blow -> eject_now -> tödlich hinausgeschleudert). Am Ziel (OWNER_RIDE) hält er und steigt aus; fährt
## er vorher aus dem Bild (Wagen ruht oder liegt weiter als OWNER_GONE vom Pivot), steigt er dort sofort aus und der Wagen
## parkt am nächsten freien Bordstein – recycelt, ohne dass jemand verschwindet. Kein Alarm, keine Straftat, kein Banner.
## Eine Bombe am Wagen bemerkt er nur nach der Sichtregel von remote_bombs (_bomb_seen: am Wagen 3 m, nur die zugewandte Seite,
## Dach 6 m) – dann steigt er NICHT ein, sondern rennt davon. Haftet eine Remote an einem Wagen nahe der Kamera, kommt dessen
## Halter mit OWNER_TRAP_BIAS bevorzugt – sonst wartete der Spieler mit seiner Falle minutenlang.
## DER WEG ZUM WAGEN (Dieb und Halter gleich, _begin_walk/_walk; Probelauf 2026-10-19: „Punk 9 m vom Wagen, nach ≤ 16 s Fall
## leer, nie eingestiegen“ – nicht nachgemessen, aus dem Code gelesen, drei Schwachstellen): (1) Passanten laufen nur auf Gehweg
## und Zebrastreifen (NAV_LAYER_WALKWAY), die Fahrertür eines Bordstein-Parkers liegt aber auf der FAHRBAHN – ihr Weg endete unter
## der Karosserie, 1–1,5 m vor der Tür. (2) Der Wagen wurde nach LUFTLINIE gewählt: Stand er auf der anderen Straßenseite, führte
## der Weg über den nächsten Zebrastreifen (freie Karte: am Straßenende, bis 70 m) – nach 12 s WALK_TIMEOUT war Schluss, wenige
## Meter Luftlinie vom Wagen. (3) Jedes Gefecht beendet den Fall (richtig so): Unguided greifen Miliz in FACTION_SIGHT 15 m an,
## und auf der WEAPON TEST RANGE steht Miliz 5–10 m neben dem Gehweg. Welche es war, sagt jetzt last_abort.
## Jetzt: EINE Wegprobe vorab (_approach), ein zu langer Umweg heißt quer über die Fahrbahn (Ebene ROAD auf Zeit, nur bis
## CROSS_MAX); die letzten Meter immer mit ROAD um die Stoßstange herum an die Tür (STEP_RANGE, _route_round – Wagen haben keinen
## Körper, der Gehweg liegt unter ihnen); Ankunft DOOR_ARRIVE; statt fester Frist eine Fortschrittswache (STALL_*) und eine
## Frist nach Weglänge.
##
## LEBENDIGE STADT (Bauplan life_final.md, AP3 Autos – Nutzer 2026-10-20: „… benutzen autos … das muss lebendig sein die stadt“):
##   - HALTER ÖFTER: OWNER_INTERVAL 12–30 s, bis OWNER_MAX 3 zugleich, aus OWNER_REACH 35 m. „Nahe der Kamera“ heißt jetzt IM BILD
##     (view_ok: Bildausschnitt von activity_manager, sonst der alte 55-m-Kreis um den Pivot). Die Wegproben eines Versuchs laufen
##     gestaffelt, eine je Takt (_owner_queue) – vorher bis zu vier Wegsuchen (~0,7 ms je Stück) im selben Bild.
##   - request_owner(person, car): das Stadtleben (city_life.gd, Besorgung „car“) schickt GENAU diesen Passanten zu einem Wagen –
##     derselbe Gang, dasselbe Aufschließen, dieselbe Fahrt. Hält er im Bild an und steigt aus, bekommt er die Besorgung „arrival“
##     (vom Wagen weg in die Stadt); jedes Ende meldet case_closed.
##   - ANKUNFT (KIND_ARRIVAL): Alle ARRIVAL_INTERVAL s parkt ein wacher, leerer Zivilwagen, der durchs Bild fährt, am Bordstein
##     (traffic.abandon, das erprobte Einparken), und ein Fahrer steigt aus – aus dem „Drinnen“-Vorrat des Stadtlebens
##     (CityLife.unstash_at(…, "car")), sonst ein ferner ruhender Passant, der dorthin versetzt wird. Er schließt ab (Warnblinker
##     zweimal) und geht seiner Besorgung „arrival“ nach. Parkt der Wagen außerhalb des Bilds, steigt niemand aus (sieht keiner).
##   - BUCHFÜHRUNG: Ankünfte ziehen Wagen aus dem fließenden Verkehr. Darum höchstens Abfahrten + ARRIVAL_LEDGER Ankünfte, und ein
##     Halter, der aus dem Bild fährt, lässt seinen Wagen als ganz normalen Verkehr weiterfahren, solange Ankünfte mehr Wagen
##     abgestellt als Halter zurückgegeben haben (_return_to_traffic) – sonst wie bisher abstellen. Der Verkehr läuft nicht leer.
##   - Messlauf A („heute“, SW2_LIFE=0): alte Werte (…_CALM), keine Ankünfte, kein Bildausschnitt.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Breaks = preload("res://scripts/world/breaks.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
## INSASSEN HINTER DEN SCHEIBEN (car_occupants.gd; Nutzer 2026-10-21: „insassen müssen passen zu den leuten die da eingestiegen
## sind“): riders_of(car) sagt, wer im Wagen eines Falls sitzt; Ein- und Aussteigen setzt die Insassen sofort neu (refresh).
const CarOccupants = preload("res://scripts/vehicles/car_occupants.gd")
const Walker = preload("res://scripts/characters/walker.gd")   # ohne feste Polygon-Grenze (Engine-Fehler, siehe walker.jam_path)
## MEHRERE SICHTEN UND TRUPPS (Multiplayer Stufe 0, 2026-11-17): „nah an der Kamera“ (_near: Täterwahl, Halter-Wagen, OWNER_GONE)
## heißt nah an IRGENDEINEM Pivot, „im Bild“ (view_ok über activity.in_view_i) in IRGENDEINER Sicht, „aus dem Bild“ außerhalb
## aller; Agenten-Wachen über die Agenten aller Trupps (Squads.all_agents). Ohne Zusatzsicht und mit einem Trupp wie bisher.
## Das Banner (_post) bleibt Anzeige des lokalen Spielers: nur nahe der LOKALEN Kamera (_near_local).
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

const SEED_OFFSET := 7331     # Salz des Verbrechens-Würfels (Saat des Stadtlebens, life_seed.gd)
const OWNER_SEED_OFFSET := 7349   # Salz der Halter: Die Folge der Verbrechen bleibt davon unberührt
const ARRIVAL_SEED_OFFSET := 7351 # Salz der Ankünfte: ebenso eigener Würfel
const TICK := 0.25            # viermal je Sekunde – für eine Tat alle 20–45 s reicht das dreimal
const RETRY := 6.0            # kein Täter oder kein Ziel gefunden: bald noch einmal versuchen
const WALK_TIMEOUT := 12.0    # Grundfrist für den Weg zur Fahrertür – dazu die Weglänge (WALK_PACE), dann ist der Fall erledigt
const WALK_PACE := 1.5        # m/s für die Frist (Passanten gehen 2,2 m/s; Ausweichen, Bordstein und Ecken kosten Zeit)
const DOOR_REACH := 2.5       # „praktisch da“: so nah, aber festgefahren (STALL_REPATH), steigt er trotzdem ein
const DOOR_ARRIVE := 1.3      # ab hier steht er an der Tür (vehicle_control: VEHICLE_DOOR_REACH 1,4)
const DOOR_SIDE := 0.85       # seitlicher Abstand der Tür von der Karosserie (wie vehicle_control.gd)
const SNAP_TOLERANCE := 1.5   # so weit darf der NavMesh-Punkt vom Wunschpunkt abweichen (sonst Hauswand)
const EXIT_LIFT := 0.05       # eine Fingerbreit über dem Boden aussteigen, sonst hakt die Kollision
const SIGHT_CHECKS := 3       # nur die nächsten drei Opfer kosten einen Raycast
const STOP_TIMEOUT := 18.0    # findet der Wagen partout keinen Halt, steigt der Punk trotzdem aus
const PANIC_GRACE := 12.0     # ... außer der Wagen rast gerade in Panik davon: dann höchstens so viel später
const PARK_SPEED := 0.3       # so langsam gilt der Wagen als stehend
const AGENT_GUARD := 7.0      # an einem Wagen, neben dem ein Agent steht, vergreift sich niemand
const RIDE_WAKE := 12.0       # so lange bleiben Täter und Wagen mindestens wach
const COL_CRIME := Color(1.0, 0.38, 0.28)
## Weg zur Tür (_begin_walk, _walk – siehe Kopf)
const STEP_MAX := 2.8         # so weit darf das Ende des Gehweg-Wegs von der Tür liegen (den Rest geht er über die Fahrbahn)
const STEP_RANGE := 4.5       # ab hier die letzten Meter mit der Fahrbahn-Ebene, um die Stoßstange herum an die Tür
const CORNER_OUT := 0.6       # Umweg-Punkt so weit vor bzw. hinter der Stoßstange (nicht quer durch die Karosserie)
const VIA_REACH := 0.8        # so nah am Umweg-Punkt: weiter zur Tür
const DETOUR_FACTOR := 1.6    # Gehweg-Weg höchstens so viel länger als die Luftlinie (+ DETOUR_SLACK) ...
const DETOUR_SLACK := 6.0
## ... sonst quer über die Fahrbahn – aber nur bis zu dieser Luftlinie (Fassade zu Fassade über die Straße + 5: 25 m,
## vorher 18 bei 13 m)
const CROSS_MAX := (2.0 * ((Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + Config.SIDEWALK_SETBACK)) + 5.0
const STALL_MOVE := 0.4       # weniger bewegt als das ...
const STALL_REPATH := 2.0     # ... so lange: Weg neu (mit Fahrbahn-Ebene) bzw. „praktisch da“ (DOOR_REACH)
const STALL_ABORT := 6.0      # ... so lange: aufgeben
const RETARGET_EVERY := 1.0   # Ziel höchstens so oft neu setzen (jede Wegsuche kostet ~0,7 ms)
const BOMB_LOOK := 7.0        # ab diesem Abstand zur Wagenmitte schaut er, ob etwas am Wagen klebt (Dach: SEE_CAR_TOP 6 m)
## Halter (siehe Kopf)
const OWNER_INTERVAL := Vector2(12.0, 30.0)   # Abstand zwischen zwei Haltern (die erste Rückkehr halb so früh) – Stadtleben
const OWNER_RETRY := 8.0      # kein Wagen oder kein Halter gefunden: bald noch einmal
const OWNER_MAX := 3          # so viele Halter gleichzeitig unterwegs bzw. am Fahren
const OWNER_NEAR_CAMERA := 55.0   # alter Kreis um den Pivot (ohne Bildausschnitt bzw. SW2_LIFE=0): nur Wagen so nah
const OWNER_REACH := 35.0     # Halter kommen aus diesem Umkreis um den Wagen ...
## ... ohne Stadtleben (SW2_LIFE=0, Messlauf A „heute“) die Werte von vorher
const OWNER_INTERVAL_CALM := Vector2(30.0, 90.0)
const OWNER_MAX_CALM := 2
const OWNER_REACH_CALM := 28.0
const OWNER_VIEW_MARGIN := -3.0   # Wagen eines Halters mindestens so tief im Bild (view_ok: < 0 = innen) – man soll es sehen
const OWNER_GONE_VIEW := 15.0     # fährt er so weit aus dem Bild, steigt er dort aus (Stadtleben; dazu weiter OWNER_GONE)
const REQUEST_PROBES := 2         # request_owner ohne Wagen: höchstens so viele Wagen (Wegproben) versuchen
const OWNER_MIN_DIST := 3.0   # ... aber nicht direkt daneben – man soll ihn kommen sehen
const OWNER_CANDIDATES := 3   # so viele Passanten je Wagen in Frage ...
const OWNER_PROBES := 4       # ... und höchstens so viele Wegproben je Versuch (je ~0,7 ms, alle 30–90 s einmal)
const OWNER_AGENT_GUARD := 2.5    # ein Agent direkt am Wagen (oder auf dem Weg zu seiner Tür): kein Halter
const OWNER_RIDE := Vector2(30.0, 70.0)   # so lange fährt er, dann hält er und steigt aus
const OWNER_MIN_RIDE := 6.0   # aus dem Bild gefahren: frühestens nach so vielen Sekunden recyceln
const OWNER_GONE := 95.0      # ... bzw. so weit vom Pivot
const OWNER_TRAP_BIAS := 0.6  # Remote am Wagen nahe der Kamera: so oft kommt DIESER Halter zuerst
const OWNER_SHY := 45.0       # Bombe bemerkt: so lange kommt kein Halter mehr zu diesem Wagen
const OWNER_FLEE := 7.0       # Bombe bemerkt: so lange rennt er (Panik)
const UNLOCK_TIME := 0.9      # Aufschließen: so lange steht er an der Tür (traffic.blink_unlock blinkt zweimal)
const OWNER_ROLES := [Config.ROLE_CIVILIAN, Config.ROLE_DOCTOR]
const OWNER_NO_TYPES := ["police", "van", "ambulance", "fire", "garbage"]   # Einsatz- und Dienstwagen haben keinen Halter
## Metas, die heißen: gehört einem anderen System (Mission, Zentrale, Posten, Leichenfund, Scan, Labor, Reparatur, Leiche ...)
const OWNER_BUSY_METAS := ["mission_unit", "no_respawn", "faction_hq", "lookout", "garrison", "inspecting", "sweep_scanning",
	"burning", "power_crew", "lab_staff", "peek", "hauled_by", "ragdoll", "dissolving", "storming", "surgery_crew", "lab_fled",
	"lab_parked", "bomb_loot", "squad_status", "life_busy", "life_away"]
const BASE_LAYERS := Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_ROAD | Config.NAV_LAYER_INTERIOR
## Stadtleben (city_life.gd, anderes Paket – nur über Knotenname und call)
const LIFE_BUSY_META := "life_busy"   # Besorgung mit Bindung (CityLife.claim): request_owner lässt sie durchgehen
const LIFE_NODE := "CityLife"         # main/CityLife
## ANKUNFT (siehe Kopf)
const ARRIVAL_INTERVAL := Vector2(20.0, 40.0)   # Abstand zwischen zwei Ankünften (die erste halb so früh)
const ARRIVAL_MAX := 1            # so viele Ankünfte gleichzeitig (Einparken bis Aussteigen)
const ARRIVAL_PARK_TIMEOUT := 25.0    # so lange darf das Einparken dauern, dann fährt er als normaler Verkehr weiter
const ARRIVAL_RETRY := 3.0        # kein passender Wagen, kein Fahrer oder Buchführung voll: bald noch einmal (Suche ~50 µs)
## Diese Wagen kommen nie an (Einsatz, Müllabfuhr: eigene Systeme). "van" ist der POLIZEI-Bulli (SW-Modell #09, seit 2026-10-21
## mit Besatzung, police_crews.gd) – aus ihm steigt kein Zivilist.
const ARRIVAL_NO_TYPES := ["police", "van", "ambulance", "fire", "garbage"]
const ARRIVAL_LEDGER := 2         # Ankünfte höchstens Abfahrten (Halter) + so viele
const ARRIVAL_MIN_SPEED := 3.0    # nur Wagen in Fahrt (m/s) – nicht der an der Ampel
const ARRIVAL_AHEAD := 18.0       # so weit voraus muss seine Spur im Bild liegen (er parkt im Bild) ...
const ARRIVAL_AHEAD_MARGIN := -4.0    # ... so tief drin
const ARRIVAL_FROM := 25.0        # der Wagen selbst höchstens so weit außerhalb des Bilds (fährt darauf zu)
const ARRIVAL_VIEW_MARGIN := 2.0  # abgestellt höchstens so weit außerhalb des Bilds, sonst steigt niemand aus
const ARRIVAL_EXIT_DELAY := 0.8   # nach dem Abstellen (Absinken) so lange, dann geht die Tür auf
const ARRIVAL_SHY := 40.0         # so lange holt kein Halter den eben angekommenen Wagen wieder ab
const RELOCATE_CLEAR := 30.0      # Ersatzfahrer (Vorrat leer): ruhender Passant mindestens so weit außerhalb des Bilds ...
const RELOCATE_AGENT := 50.0      # ... und so weit von jedem Agenten (dort sieht ihn niemand verschwinden)
const RELOCATE_SCAN := 400        # höchstens so viele Passanten ansehen

## Ablauf eines Gangs zum Wagen: hinlaufen, (Halter: aufschließen,) herumfahren, anhalten. Ankunft: einparken, aussteigen.
enum { PHASE_WALK, PHASE_RIDE, PHASE_STOP, PHASE_UNLOCK, PHASE_PARK, PHASE_EXIT }
## Wer da geht: der Autodieb (Unguided, Straftat), ein Halter (Passant, sein eigener Wagen) oder ein Ankömmling (parkt, steigt aus)
enum { KIND_THEFT, KIND_OWNER, KIND_ARRIVAL }

## Ein Fall ist zu Ende (Probelauf, Stadtleben): person = Figur (null: Ankunft ohne Fahrer), kind "theft"/"owner"/"arrival",
## how = wie es endete ("parked", "recycled", "aborted: …", "stash", "relocated" …)
signal case_closed(person, kind: String, how: String)

## Stadtleben an? (SW2_LIFE=0 = Messlauf A „heute“: alte Halter-Werte, keine Ankünfte, kein Bildausschnitt). Wie CityLife.enabled.
static var life_on := OS.get_environment("SW2_LIFE") != "0"

## Zeugen (bystanders.gd). main.gd hängt sie nach dem Aufbau ein, genau wie bei vehicle_control.
## Optional: Fehlen sie, findet der Diebstahl trotzdem statt – nur ohne aufgebrachten Besitzer.
var bystanders
## remote_bombs.gd (Autobombe: sieht Dieb oder Halter eine Bombe am Wagen?). Darf gesetzt werden; sonst holt _remote_bombs ihn
## selbst unter main.combat. Fehlt er, sieht eben niemand eine Bombe.
var remote_bombs = null
## Probelauf/Konsole: warum der letzte Gang zum Wagen abbrach („owner: stalled 3.1 m after 8.0 s“), und Zähler
var last_abort := ""
## owners = Abfahrten (eingestiegen), requests = davon vom Stadtleben bestellt, returned = Halter-Wagen, die aus dem Bild als Verkehr
## weiterfuhren; arrivals = Ankünfte mit Aussteiger, arrival_parks = von Ankünften abgestellte Wagen (auch ohne Aussteiger),
## arrival_aborts = abgebrochene Ankünfte (Grund in last_abort)
var stats := {"thefts": 0, "owners": 0, "aborted": 0, "noticed": 0, "recycled": 0, "requests": 0, "returned": 0,
	"arrivals": 0, "arrival_parks": 0, "arrival_aborts": 0}
## Nur Probelauf: Start, Einstieg und Abbruch jedes Gangs auf der Konsole
var verbose := false
## Sekunden bis zum nächsten Halter – ein Test setzt 0 (dann im nächsten Takt)
var owner_cooldown := 0.0
## Sekunden bis zur nächsten Ankunft – ein Test setzt 0 (dann im nächsten Takt)
var arrival_cooldown := 0.0

var _squad
var _crowd
var _traffic
var _npc_combat
var _navigation
var _camera_rig
var _banner
var _sfx
var _rng := RandomNumberGenerator.new()
var _owner_rng := RandomNumberGenerator.new()
var _arrival_rng := RandomNumberGenerator.new()
var _owner_queue: Array = []   # [Wagen, Passant] – Wegproben des laufenden Halter-Versuchs, eine je Takt (_probe_owner)
var _activity: Node = null      # main.activity (Bildausschnitt: in_view_i), einmal geholt
var _life: Node = null          # main/CityLife, solange es ihn gibt
var _closing := false           # Szene wird abgeräumt: kein Stadtleben mehr ansprechen
var _frame_ok := false          # _frame_ready: Bildausschnitt vorhanden? ...
var _frame_at := -1             # ... gemerkt für dieses Bild (Engine.get_process_frames)
var _tick := 0.0
var _elapsed := 0.0     # tatsächlich vergangene Zeit seit dem letzten Takt (Timer laufen genau)
var _cooldown := 0.0    # Sekunden bis zum nächsten Verbrechen
## Laufende Gänge und Fahrten (höchstens EIN Diebstahl + OWNER_MAX Halter + ARRIVAL_MAX Ankünfte; eine Ankunft hat bis zum
## Aussteigen who = null und door = Wagenmitte beim Start). Je Fall: kind, who, car, phase, time, ride, door,
## layers (Navigationsebenen vorher), road (Fahrbahn-Ebene gerade dazu), step, vias, limit, mark, still, retarget, faced.
var _cases: Array[Dictionary] = []
var _shy := {}          # Wagen -> Zeitpunkt (ms): bis dahin kommt kein Halter (dort hat gerade jemand eine Bombe bemerkt)
## Der laufende Autodiebstahl ({} = keiner) – nur noch zum Nachsehen (Tests); geführt wird alles in _cases.
var _case: Dictionary:
	get:
		for c in _cases:
			if int(c["kind"]) == KIND_THEFT:
				return c
		return {}


func _init() -> void:
	name = "StreetCrime"


func setup(squad, crowd, traffic, npc_combat, navigation, camera_rig, banner, sound_effects) -> void:
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_npc_combat = npc_combat
	_navigation = navigation
	_camera_rig = camera_rig
	_banner = banner
	_sfx = sound_effects
	reseed()
	# Wagen zerstört (Beschuss, Explosion, Absturz): Wer drin sitzt, steigt SOFORT sichtbar aus – wie vehicle_control seine
	# Agenten –, bevor im selben Bild die Explosion folgt (traffic.destroy_car: erst car_wrecked, dann car_destroyed). Vorher
	# merkte es erst der nächste Takt, und der Dieb spazierte lebend aus dem Wrack.
	if _traffic != null and _traffic.has_signal("car_wrecked") and not _traffic.car_wrecked.is_connected(_on_car_wrecked):
		_traffic.car_wrecked.connect(_on_car_wrecked)


## Alle drei Würfel aus der Saat des Stadtlebens (life_seed.gd, je Quelle eigenes Salz) und die ersten Uhren daraus. setup ruft es;
## wer die Saat nachträglich ändert (Test), ruft es noch einmal. main.gd setzt die Saat vor dem Stadtbau, also vor setup.
func reseed() -> void:
	_rng.seed = LifeSeed.mix(["street_crime", SEED_OFFSET])
	_owner_rng.seed = LifeSeed.mix(["street_owner", OWNER_SEED_OFFSET])
	_arrival_rng.seed = LifeSeed.mix(["street_arrival", ARRIVAL_SEED_OFFSET])
	_cooldown = _rng.randf_range(Config.CRIME_INTERVAL.x, Config.CRIME_INTERVAL.y)
	var interval := _owner_interval()
	owner_cooldown = _owner_rng.randf_range(interval.x, interval.y) * 0.5   # der erste Halter bald (Spieler soll es sehen)
	arrival_cooldown = _arrival_rng.randf_range(ARRIVAL_INTERVAL.x, ARRIVAL_INTERVAL.y) * 0.5   # ebenso die erste Ankunft


## Beim Abräumen der Szene darf kein unsichtbarer Punk (oder Halter) zurückbleiben.
func _exit_tree() -> void:
	_closing = true
	_close_all()


func _process(delta: float) -> void:
	_elapsed += delta
	_tick -= delta
	if _tick > 0.0:
		return
	var step := _elapsed
	_elapsed = 0.0
	_tick = TICK
	for c in _cases.duplicate():
		if _cases.has(c):
			_run_case(c, step)
	# Verbrechen wie bisher: Solange ein Diebstahl läuft, zählt die Uhr nicht (ein Fall zur Zeit)
	if not _theft_running():
		_cooldown -= step
		if _cooldown <= 0.0:
			_start_crime()
	if not _owner_queue.is_empty():
		_probe_owner(false)   # nächste Wegprobe des laufenden Versuchs (eine je Takt)
	elif _owner_count() < _owner_max():
		owner_cooldown -= step
		if owner_cooldown <= 0.0:
			_start_owner()
	if life_on and _arrival_count() < ARRIVAL_MAX:
		arrival_cooldown -= step
		if arrival_cooldown <= 0.0:
			_start_arrival()


# ==============================================================================
#  EIN VERBRECHEN AUSSUCHEN
# ==============================================================================

## Täter suchen und würfeln, was er anstellt. Geht die gewürfelte Tat nicht (kein Opfer, kein Wagen),
## wird die andere versucht – sonst stünde der Punk dumm herum und es passierte minutenlang nichts.
func _start_crime() -> void:
	_cooldown = _rng.randf_range(Config.CRIME_INTERVAL.x, Config.CRIME_INTERVAL.y)
	var punk = _pick_punk()
	if punk == null:
		_cooldown = minf(_cooldown, RETRY)
		return
	var car_first: bool = _rng.randf() < Config.CRIME_CHANCE_CAR
	var done: bool = _steal_car(punk) if car_first else _shoot_someone(punk)
	if not done:
		done = _shoot_someone(punk) if car_first else _steal_car(punk)
	if not done:
		_cooldown = minf(_cooldown, RETRY)


## Ein wacher Punk in Kamera-Nähe, der gerade nichts Wichtigeres tut.
func _pick_punk():
	if _crowd == null:
		return null
	var candidates: Array = []
	for person: Node3D in _crowd.awake:
		if person.role != Config.ROLE_PUNK or not _idle(person):
			continue
		if person.has_meta("faction_hq"):
			continue  # gehört zum Trupp einer Zentrale, den faction_squads.gd steuert
		if _in_case(person):
			continue  # schon auf dem Weg zu einem Wagen (Testhaken)
		if not _near_camera(person.global_position):
			continue
		candidates.append(person)
	if candidates.is_empty():
		return null
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


## Frei für eine Dummheit: lebt, steht, ist niemandes Gefolgsmann, hat keine Panik und kämpft nicht.
func _idle(person) -> bool:
	if not is_instance_valid(person) or person.is_dead or person.is_down or person.displaced:
		return false
	if person.persuaded_by != null or person.controlled or person.in_combat or person.panic_time > 0.0 \
			or person.is_psycho():
		return false
	return _npc_combat == null or not _npc_combat.is_attacking(person)


# ==============================================================================
#  A) JEMANDEN ABKNALLEN
# ==============================================================================

## Nächstes unbewaffnetes Opfer in Sichtweite – das Gefecht selbst führt npc_combat.gd.
func _shoot_someone(punk) -> bool:
	if _npc_combat == null:
		return false
	var victim = _pick_victim(punk)
	if victim == null:
		return false
	punk.wake(30.0)
	victim.wake(30.0)
	_npc_combat.provoke(punk, victim)
	_post("UNGUIDED OPEN FIRE", punk.global_position)
	return true


## Opfer nach Abstand sortieren und nur für die nächsten drei die Sicht prüfen: Ein Raycast je wachem
## Passanten wäre die teuerste Zeile des ganzen Moduls, und weiter hinten steht sowieso selten einer frei.
func _pick_victim(punk):
	var ranked: Array = []
	for person: Node3D in _crowd.awake:
		if person == punk or not _can_be_victim(person):
			continue
		var distance := _flat_distance(person.global_position, punk.global_position)
		if distance > Config.CRIME_SHOOT_RANGE:
			continue
		ranked.append([distance, person])
	if ranked.is_empty():
		return null
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(SIGHT_CHECKS, ranked.size()):
		var victim: Node3D = ranked[i][1]
		if _clear_sight(punk, victim):
			return victim
	return null


## Opfer sind Unbewaffnete: Wer selbst eine Waffe trägt, ist kein leichtes Ziel, sondern eine Schlägerei
## zwischen Fraktionen – darum kümmert sich npc_combat.gd von allein.
func _can_be_victim(person) -> bool:
	if not is_instance_valid(person) or person.is_dead or person.is_down or person.displaced:
		return false
	return person.weapon_name == "" and person.persuaded_by == null


# ==============================================================================
#  B) AUTO KLAUEN
# ==============================================================================

## Nächsten abgestellten Wagen suchen und den Punk zur Fahrertür schicken. Taugt der Weg zum nächsten nicht (Wegprobe in
## _begin_walk: Insel, Hof), versucht er den zweitnächsten.
func _steal_car(punk) -> bool:
	for car in _pick_cars(punk):
		if _begin_walk(KIND_THEFT, punk, car):
			return true
	return false


## Abgestellt, leer, fahrerlos und in Reichweite – die zwei nächsten. Wagen, neben denen gerade ein Agent steht, bleiben tabu:
## Dem Spieler den angesteuerten Wagen unter der Nase wegzufahren ist keine Stadtatmosphäre, sondern Ärger.
## FLUGWAGEN nie: Sie fahren nicht als Verkehr (set_parked(false) plant für sie keine Strecke), der Punk säße
## unsichtbar in einem Wagen, der auf seiner Bucht stehen bleibt – und die Buchten sind die Landeziele des Spielers.
func _pick_cars(punk) -> Array:
	var ranked: Array = []
	if _traffic == null:
		return ranked
	var at: Vector3 = punk.global_position
	for car in _traffic.cars:
		if not car.parked or car.flyer or car.driver != null or not car.occupants.is_empty():
			continue
		if not is_instance_valid(car.node) or _case_of_car(car) != null:
			continue
		if _crew_aboard(car):
			continue   # Streifenwagen/Bulli mit Beamten an Bord (police_crews.gd): den klaut niemand
		if int(_shy.get(car, 0)) > Time.get_ticks_msec():
			continue   # dort hat eben jemand eine Bombe entdeckt (_noticed)
		var distance := _flat_distance(car.node.global_position, at)
		if distance >= Config.CRIME_CAR_RANGE:
			continue
		if _agent_near(car.node.global_position):
			continue
		ranked.append([distance, car])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for i in mini(2, ranked.size()):
		out.append(ranked[i][1])
	return out


## Punkt an der Fahrerseite (links vorn, Rechtsverkehr). Liegt die Seite in einer Hauswand (NavMesh-Punkt
## weit weg), wird die Gegenseite genommen. exit = true: nicht vor die Stoßstange – wer dort steht, ist für
## traffic.gd eine Figur im Weg und der Wagen bliebe stehen. (Vorbild: vehicle_control._side_spot.)
## Der Punkt zählt nur IM FREIEN und neben der Karosserie: Breite Wagen am Bordstein stehen bis 6,4 m von der
## Straßenmitte, ihre Bordsteintür läge hinter der Fassade – closest_point rastete dort im Nachbarhaus ein.
## AUSSTEIGEN (2026-10-19, Halter): zuerst die BORDSTEINSEITE (rechts) wie vehicle_control – stop_soon hält in der Fahrspur, und
## links lag der Ausstieg mitten auf der Gegenspur. Liegt rechts eine Fassade, bleibt es bei links.
func _door_spot(car, exit: bool) -> Vector3:
	var xform: Transform3D = car.node.global_transform
	var along: float = 0.0 if exit else -car.half_length * 0.25
	var first := 1.0 if exit else -1.0   # aussteigen zum Bordstein (rechts), einsteigen an der Fahrertür (links)
	for attempt in 3:
		var local := Vector3(first * (car.half_width + DOOR_SIDE), 0.0, along)
		if attempt == 1:
			local.x = -local.x          # andere Seite
		elif attempt == 2:
			local.x = -(car.half_width + DOOR_SIDE + 1.0)  # Notfall: Fahrerseite, weiter draußen
		var wish: Vector3 = xform * local
		# auf den Boden neben dem Wagen (mit Gelände: Gehweg bzw. Fahrbahn dort, sonst wie früher y = 0)
		wish.y = Terrain.ground_at(wish.x, wish.z) if Terrain.active else 0.0
		var spot: Vector3 = _snap(wish)
		if not _outdoors(spot) or _under_car(car, xform, spot):
			continue
		if Vector2(spot.x - wish.x, spot.z - wish.z).length() < SNAP_TOLERANCE:
			return spot
	return _snap(car.node.global_position)


## Liegt der Punkt der Stadtkarte im Freien (Gehweg, Zebrastreifen, Fahrbahn) statt im Erdgeschoss eines Hauses?
func _outdoors(p: Vector3) -> bool:
	if _navigation == null or not is_inside_tree():
		return true
	var region: RID = NavigationServer3D.map_get_closest_point_owner(get_viewport().world_3d.navigation_map, p)
	for outdoor: NavigationRegion3D in [_navigation.sidewalks, _navigation.crosswalks, _navigation.streets]:
		if outdoor != null and region == outdoor.get_rid():
			return true
	return false


## Liegt p in der Grundfläche des Wagens (samt 0,3 m ringsum)?
static func _under_car(car, xform: Transform3D, p: Vector3) -> bool:
	var local: Vector3 = xform.affine_inverse() * p
	return absf(local.x) < float(car.half_width) + 0.3 and absf(local.z) < float(car.half_length) + 0.3


# ==============================================================================
#  DER GANG ZUM WAGEN (Dieb und Halter, siehe Kopf)
# ==============================================================================

## who zur Fahrertür von car schicken – nach EINER Wegprobe (_approach). false: Wagen nicht frei, schon in einem Fall, Tür
## unerreichbar. force (Testhaken): quer über die Fahrbahn auch über CROSS_MAX hinaus.
func _begin_walk(kind: int, who, car, force := false) -> bool:
	if who == null or not is_instance_valid(who) or not who.is_inside_tree() or _in_case(who):
		return false
	if car == null or not _car_free(car) or _case_of_car(car) != null:
		return false
	var door := _door_spot(car, false)
	var plan := _approach(who, door, force)
	if plan.is_empty():
		return false
	var c := {"kind": kind, "who": who, "car": car, "phase": PHASE_WALK, "time": 0.0, "ride": 0.0, "door": door,
		"layers": int(who.nav_agent.navigation_layers), "road": false, "step": false, "vias": [],
		"limit": WALK_TIMEOUT + float(plan["length"]) / WALK_PACE, "mark": who.global_position, "still": 0.0,
		"retarget": 0.0, "faced": false, "repath": false, "car_at": car.node.global_position}
	if kind == KIND_THEFT:
		# Einmal für den ganzen Fall wach halten: Ein wake() während der Fahrt wäre gefährlich, denn es würde
		# einen (angeblich) ruhenden Punk wieder anschalten – und der liefe dann unsichtbar mit dem Wagen mit.
		who.wake(float(c["limit"]) + Config.CRIME_CAR_JOYRIDE.y + STOP_TIMEOUT + PANIC_GRACE + RIDE_WAKE)
		# in_combat hält den Passanten davon ab, sich unterwegs selbst ein neues Spazierziel zu suchen
		# (pedestrian._physics_process) – dieselbe Bremse benutzt npc_combat.gd für seine Kämpfer.
		who.in_combat = true
	else:
		# Der Halter kämpft nicht: controlled ist die Bremse für „ein anderes System führt ihn“ (Kontrolle, Etagenleben) –
		# Streife, Absuch-Scan, Pausen und Leichenfund lassen ihn so lange in Ruhe, und er sieht mit dem normalen Kegel
		# (in_combat hieße rundum, Vision.alerted). Im Wagen hält ihn displaced wach, unterwegs controlled.
		who.wake(float(c["limit"]) + RIDE_WAKE)
		who.controlled = true
	_cases.append(c)
	if bool(plan["cross"]):
		_use_road(c)   # der Gehweg-Weg wäre ein Umweg über den Zebrastreifen: quer über die Fahrbahn
	who.move_to(door)
	_log("%s %s -> %s (%.0f m, %s)" % [_kind_name(c), who.name, car.node.name, float(plan["length"]),
		"quer" if bool(plan["cross"]) else "Gehweg"])
	return true


## WEGPROBE (eine Wegsuche, ~0,7 ms) auf den EIGENEN Ebenen der Figur: Endet der Weg höchstens STEP_MAX vor der Tür (den Rest
## geht sie über die Fahrbahn) und ist er nicht viel länger als die Luftlinie? Sonst quer über die Fahrbahn ("cross") – nur bis
## CROSS_MAX Luftlinie (force: jede). {} = unerreichbar (die Figur steht neben dem Netz, im Hof, auf einer Insel).
## Rückgabe {"length": geschätzte Weglänge, "cross": bool}.
func _approach(who, door: Vector3, force: bool) -> Dictionary:
	if _navigation == null or not is_inside_tree():
		return {}
	var from: Vector3 = who.global_position
	var straight := _flat_distance(from, door)
	var map: RID = get_viewport().world_3d.navigation_map
	var path := Walker.jam_path(map, from, door, int(who.nav_agent.navigation_layers))
	if path.is_empty():
		return {}
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	var start_gap := _flat_distance(path[0], from)
	var end_gap := _flat_distance(path[path.size() - 1], door)
	if start_gap > STEP_MAX:
		return {}   # steht nicht auf seinem Netz (Türdurchgang, Dach, Deck): kein Gang zum Wagen
	if end_gap <= STEP_MAX and length <= straight * DETOUR_FACTOR + DETOUR_SLACK:
		return {"length": length + end_gap, "cross": false}
	if straight <= CROSS_MAX or force:
		return {"length": straight * 1.3, "cross": true}
	return {}


## Fahrbahn-Ebene auf Zeit dazu (quer über die Straße, die letzten Meter an die Fahrertür). _restore_layers nimmt sie zurück.
func _use_road(c: Dictionary) -> void:
	if bool(c["road"]):
		return
	c["road"] = true
	c["who"].nav_agent.navigation_layers = int(c["layers"]) | Config.NAV_LAYER_ROAD


## Ebenen von vorher zurück (Einsteigen, Abbruch, Aussteigen). Mitten im Gang bekehrt: persuade() hat die Ebenen von eben als
## „vor der Bekehrung“ gemerkt (_home_layers) – ohne Korrektur liefe er nach der Freigabe für immer über die Fahrbahn. Die
## Gefolgs-Ebenen selbst setzt persuade, die bleiben.
func _restore_layers(c: Dictionary) -> void:
	if not bool(c.get("road", false)):
		return
	c["road"] = false
	var who = c["who"]
	if not is_instance_valid(who):
		return
	var home = who.get("_home_layers")
	if home != null and int(home) >= 0 and (int(home) & BASE_LAYERS) == ((int(c["layers"]) | Config.NAV_LAYER_ROAD) & BASE_LAYERS):
		who.set("_home_layers", int(c["layers"]))
	if who.persuaded_by != null:
		return
	who.nav_agent.navigation_layers = int(c["layers"])


## Ein Fall, einmal je Takt.
func _run_case(c: Dictionary, step: float) -> void:
	if int(c["kind"]) == KIND_ARRIVAL:
		c["time"] = float(c["time"]) + step
		_arrival_step(c)   # Ankunft: noch ohne Figur (die kommt erst beim Aussteigen)
		return
	var who = c.get("who")
	if not is_instance_valid(who) or not who.is_inside_tree():
		# Figur ist weg (aufgeräumt, nicht versteckt) – da bleibt nichts wiederherzustellen. Fuhr sie gerade, parkt der Wagen
		# am nächsten Bordstein, statt als Geisterauto weiterzufahren.
		var car = c.get("car")
		if _riding(c) and car != null and _traffic != null and _traffic.cars.has(car):
			_traffic.abandon(car)
		_cases.erase(c)
		case_closed.emit(null, _kind_name(c), "person gone")
		return
	c["time"] = float(c["time"]) + step
	match int(c["phase"]):
		PHASE_WALK:
			_walk(c, step)
		PHASE_UNLOCK:
			_unlock(c)
		_:
			_ride(c, int(c["phase"]))


## Hinlaufen: Gehweg bis in die Nähe, die letzten Meter über die Fahrbahn um die Stoßstange an die Tür. Fortschrittswache statt
## fester Frist: steht er STALL_ABORT lang (Position fest), ist es vorbei; steht er „praktisch da“ (DOOR_REACH), steigt er ein.
func _walk(c: Dictionary, step: float) -> void:
	var who = c["who"]
	var car = c["car"]
	if not _car_free(car):
		_abort(c, "car taken")
		return
	if _flat_distance(car.node.global_position, c["car_at"]) > 1.5:
		_abort(c, "car moved")   # weggestoßen (Repulsor, Explosion): die Tür von vorhin ist nicht mehr da
		return
	var why := _not_up(c)
	if why != "":
		_abort(c, why)
		return
	var door: Vector3 = c["door"]
	var at: Vector3 = who.global_position
	var distance := _flat_distance(at, door)
	# Klebt da was? Erst in der Nähe hinsehen (eine Sichtprobe je Takt – und nur, wenn an DIESEM Wagen überhaupt eine Bombe haftet)
	if _flat_distance(at, car.node.global_position) <= BOMB_LOOK and _noticed(c):
		return
	if distance <= DOOR_ARRIVE:
		_arrive(c)
		return
	if _flat_distance(at, c["mark"]) > STALL_MOVE:
		c["mark"] = at
		c["still"] = 0.0
	else:
		c["still"] = float(c["still"]) + step
	var still: float = c["still"]
	if still >= STALL_REPATH and distance <= DOOR_REACH:
		_arrive(c)   # praktisch da, nur festgefahren (Ecke, Gedränge, Müll): einsteigen
		return
	if still >= STALL_ABORT:
		_abort(c, "stalled %.1f m" % distance)
		return
	if float(c["time"]) > float(c["limit"]):
		_abort(c, "timeout %.1f m" % distance)
		return
	c["retarget"] = float(c["retarget"]) - step
	# Die letzten Meter: Fahrbahn-Ebene dazu, und wo der direkte Weg durch die Karosserie ginge, um die Stoßstange herum
	if distance <= STEP_RANGE and not bool(c["step"]):
		c["step"] = true
		_use_road(c)
		c["vias"] = _route_round(car, at, door)
		_retarget(c)
		return
	var vias: Array = c["vias"]
	if not vias.is_empty() and (_flat_distance(at, vias[0]) <= VIA_REACH or who.nav_agent.is_navigation_finished()):
		vias.pop_front()
		_retarget(c)
		return
	if still >= STALL_REPATH and not bool(c["repath"]):
		# Steht, obwohl er hin will: Der Gehweg-Weg endet ins Leere (Insel, Hindernis) – mit der Fahrbahn noch einmal
		c["repath"] = true
		_use_road(c)
		_retarget(c)
	elif who.nav_agent.is_navigation_finished() and float(c["retarget"]) <= 0.0:
		_retarget(c)   # vom Ausweichen abgedrängt oder Wegende vor der Tür: Ziel noch einmal setzen


## Nächstes Ziel des Gangs: der erste Umweg-Punkt, sonst die Tür. Höchstens alle RETARGET_EVERY s (Wegsuche).
func _retarget(c: Dictionary) -> void:
	c["retarget"] = RETARGET_EVERY
	var vias: Array = c["vias"]
	c["who"].move_to(vias[0] if not vias.is_empty() else c["door"])


## UM DIE STOSSSTANGE HERUM: Wagen haben keinen Körper, und am Bordstein stehen sie AUF dem Gehweg – der direkte Weg zur Fahrertür
## (Fahrbahnseite) liefe quer durch die Karosserie. Kreuzt die Strecke Figur -> Tür die Grundfläche, geht es über die Ecke vor bzw.
## hinter dem Wagen auf der Türseite (die nähere Stirnseite); steht die Figur neben dem Wagen auf der Gegenseite, zuerst an die Ecke
## der eigenen Seite. Umweg-Punkte im Freien und nah an ihrem Wunschort (sonst entfallen sie). Leer = direkt.
func _route_round(car, at: Vector3, door: Vector3) -> Array:
	var out: Array = []
	if car == null or not is_instance_valid(car.node):
		return out
	var xform: Transform3D = car.node.global_transform
	var inv := xform.affine_inverse()
	var me: Vector3 = inv * at
	var d: Vector3 = inv * door
	if not _crosses_car(car, me, d):
		return out
	var side := signf(d.x) if absf(d.x) > 0.01 else -1.0
	var ends := 1.0 if me.z >= 0.0 else -1.0   # + = Heck (vorwärts ist -Z)
	var wide: float = float(car.half_width) + DOOR_SIDE
	var long: float = float(car.half_length) + CORNER_OUT
	var locals: Array[Vector3] = []
	if signf(me.x) != side and absf(me.z) < long:
		locals.append(Vector3(-side * wide, 0.0, ends * long))   # erst an die Ecke der eigenen Seite
	locals.append(Vector3(side * wide, 0.0, ends * long))
	for local in locals:
		var wish: Vector3 = xform * local
		wish.y = Terrain.ground_at(wish.x, wish.z) if Terrain.active else 0.0
		var spot := _snap(wish)
		if _outdoors(spot) and Vector2(spot.x - wish.x, spot.z - wish.z).length() < SNAP_TOLERANCE:
			out.append(spot)
	return out


## Kreuzt die Strecke a -> b (beide im Rahmen des Wagens) seine Grundfläche? Acht Stichproben genügen bei ~5 m Länge.
static func _crosses_car(car, a: Vector3, b: Vector3) -> bool:
	var hw: float = float(car.half_width) + 0.1
	var hl: float = float(car.half_length) + 0.1
	for i in range(1, 8):
		var p := a.lerp(b, float(i) / 8.0)
		if absf(p.x) < hw and absf(p.z) < hl:
			return true
	return false


## An der Tür: Der Dieb steigt sofort ein, der Halter schließt erst auf.
func _arrive(c: Dictionary) -> void:
	if int(c["kind"]) == KIND_OWNER:
		_begin_unlock(c)
	else:
		_enter_car(c)


## AUFSCHLIESSEN: stehen bleiben, zum Wagen drehen, Warnblinker zweimal (traffic.blink_unlock) – UNLOCK_TIME später steigt er ein.
func _begin_unlock(c: Dictionary) -> void:
	var who = c["who"]
	var car = c["car"]
	who.move_to(who.global_position)   # stehen bleiben (Weg beenden)
	who.facing_override = true
	who.face_point = car.node.global_position
	c["faced"] = true
	c["phase"] = PHASE_UNLOCK
	c["time"] = 0.0
	if _traffic.has_method("blink_unlock"):
		_traffic.blink_unlock(car)


func _unlock(c: Dictionary) -> void:
	if not _car_free(c["car"]):
		_abort(c, "car taken")
		return
	var why := _not_up(c)
	if why != "":
		_abort(c, why)
		return
	if _noticed(c):
		return   # an der Tür sieht er die Seite, an der er steht (SEE_CAR) – und das Dach
	if float(c["time"]) >= UNLOCK_TIME:
		_enter_car(c)


## Sieht er eine Bombe an SEINEM Wagen (_bomb_seen: Sichtregel von remote_bombs)? Dann steigt er NICHT ein: Der Halter rennt
## davon (Panik weg von der Bombe – sein Schrei hängt am Signal panicked), der Dieb lässt den Wagen einfach stehen. Der Wagen ist
## danach OWNER_SHY lang für Halter tabu – sonst käme gleich der Nächste und erschräke an derselben Stelle.
func _noticed(c: Dictionary) -> bool:
	var at := _bomb_seen(c["who"], c["car"])
	if not at.is_finite():
		return false
	var who = c["who"]
	stats["noticed"] = int(stats["noticed"]) + 1
	_shy[c["car"]] = Time.get_ticks_msec() + int(OWNER_SHY * 1000.0)
	var owner := int(c["kind"]) == KIND_OWNER
	_abort(c, "bomb noticed")
	if owner and is_instance_valid(who) and not who.is_dead:
		who.panic(at, OWNER_FLEE)
	return true


## An der Tür: Türgeräusch, die Figur verschwindet im Wagen, der Wagen fährt als ganz normaler Verkehr los.
## Die fünf Zeilen zum Verstecken sind dieselben wie in vehicle_control._embark und combat._displace.
## Zusätzlich: displaced (Kampf, Zielerfassung, Panik und activity_manager sehen ihn nicht mehr als Figur
## auf der Straße) und in_vehicle (sonst hält der Verkehr für einen unsichtbaren Körper am Bordstein an).
## Der Halter fährt still los (kein Banner, kein Besitzer, der sich aufregt – es ist sein Wagen).
func _enter_car(c: Dictionary) -> void:
	var who = c["who"]
	var car = c["car"]
	var door: Vector3 = c["door"]
	if _sfx != null and is_instance_valid(_sfx):
		_sfx.play_at(Config.SFX_DOOR, door)
	_restore_layers(c)
	who.move_to(who.global_position)  # Pfad beenden, sonst bleibt eine Wegmarke quer durch die Stadt
	if bool(c["faced"]):
		c["faced"] = false
		who.facing_override = false
	who.displaced = true
	who.in_vehicle = car
	who.visible = false
	who.process_mode = Node.PROCESS_MODE_DISABLED
	var collision: Node = who.get_node_or_null("Collision")
	if collision != null:
		collision.set_deferred("disabled", true)
	who.nav_agent.avoidance_enabled = false
	_traffic.set_parked(car, false)
	_traffic.wake_car(car, RIDE_WAKE)
	c["phase"] = PHASE_RIDE
	c["time"] = 0.0
	_occupants_refresh(car)
	_log("%s %s steigt ein (%s)" % [_kind_name(c), who.name, car.node.name])
	if int(c["kind"]) == KIND_OWNER:
		stats["owners"] = int(stats["owners"]) + 1
		c["ride"] = _owner_rng.randf_range(OWNER_RIDE.x, OWNER_RIDE.y)
		return
	stats["thefts"] = int(stats["thefts"]) + 1
	c["ride"] = _rng.randf_range(Config.CRIME_CAR_JOYRIDE.x, Config.CRIME_CAR_JOYRIDE.y)
	_post("UNGUIDED PUNK STEALS A CAR", door)
	# Der Besitzer reagiert genauso wie beim Diebstahl durch den Spieler: Bewaffnete eröffnen das Feuer
	# (und warten notfalls, bis der Dieb wieder aussteigt), Bürger rufen die Polizei. Den Täter selbst
	# schließt bystanders._nearest_witness aus, und gesucht wird weiterhin nur der Spieler.
	if bystanders != null:
		bystanders.car_stolen(who, car)


## Spazierfahrt und Anhalten. Der Wagen fährt dabei wie jedes andere Auto – gesteuert wird nichts,
## die Figur sitzt nur unsichtbar drin und wird mitgeführt.
func _ride(c: Dictionary, phase: int) -> void:
	var who = c["who"]
	var car = c["car"]
	if not _traffic.cars.has(car) or not is_instance_valid(car.node):
		_eject(c, null, "car gone")  # Wagen zerstört oder verschwunden: trotzdem sauber aussteigen
		return
	if car.driver != null or not car.occupants.is_empty():
		_eject(c, car, "car taken")   # ein Agent hat den Wagen übernommen
		return
	var at: Vector3 = car.node.global_position
	var floor_y := Terrain.ground_at(at.x, at.z) if Terrain.active else 0.0
	who.global_position = Vector3(at.x, floor_y, at.z)  # mitfahren (wie vehicle_control._update_occupants)
	var time: float = c["time"]
	if int(c["kind"]) == KIND_OWNER and time >= OWNER_MIN_RIDE and _owner_gone(car, at):
		# AUS DEM BILD (siehe Kopf): dort aussteigen, der Wagen parkt am nächsten freien Bordstein – niemand verschwindet, und
		# der Halter ist danach einfach ein Passant dort (activity_manager legt ihn schlafen). BUCHFÜHRUNG (Stadtleben): Haben
		# Ankünfte mehr Wagen abgestellt, als Halter zurückgegeben haben, fährt dieser als ganz normaler Verkehr weiter.
		stats["recycled"] = int(stats["recycled"]) + 1
		_eject(c, car, "recycled")
		if _return_to_traffic(car):
			stats["returned"] = int(stats["returned"]) + 1
		else:
			_traffic.abandon(car)
		return
	if phase == PHASE_RIDE:
		if time < float(c["ride"]):
			return
		_traffic.stop_soon(car)  # so bald wie möglich halten – nie mitten auf einer Kreuzung
		c["phase"] = PHASE_STOP
		c["time"] = 0.0
		return
	# PANIK (traffic.scare, Schießerei in der Nähe): Der Fahrer rast davon, und der Haltepunkt aus stop_soon
	# kann dabei verloren gehen. Ist die Panik vorbei und kein Halt mehr geplant, wird er neu gesetzt – sonst
	# führe der Wagen bis zum Notausgang weiter. Das kostet nichts: Sobald der Halt steht, greift die Abfrage
	# nicht mehr.
	var panicking: bool = car.panic_time > 0.0
	if not panicking and not car.arrived and car.stop_at == Vector3.INF:
		_traffic.stop_soon(car)
	var standing: bool = car.speed < PARK_SPEED
	# Aussteigen, sobald der Wagen wirklich an seinem Haltepunkt steht (car.arrived): Nur „langsam“ reicht
	# nicht, sonst springt er an der ersten roten Ampel heraus. Der Notausgang nach STOP_TIMEOUT ist die
	# Versicherung dagegen, dass ein unsichtbarer Punk in einem festgefahrenen Wagen zurückbleibt. Aus einem
	# RASENDEN Panik-Wagen springt er dabei nicht – aber höchstens PANIC_GRACE länger, dann in jedem Fall:
	# Eine Schießerei, die die Panik immer wieder auffrischt, darf den Fall nicht ewig offen halten.
	var timeout: bool = time > STOP_TIMEOUT and (standing or not panicking)
	if (car.arrived and standing) or timeout or time > STOP_TIMEOUT + PANIC_GRACE:
		_eject(c, car, "parked")
		# Kein set_parked mitten auf der Fahrbahn (dort führen alle anderen hindurch) und auch kein
		# clear_route mehr (der leere Wagen führe als Geisterauto weiter): traffic.abandon rollt ihn an den
		# nächsten freien Bordsteinplatz und stellt ihn dort ab – dasselbe wie beim aussteigenden Agenten.
		_traffic.abandon(car)


# ==============================================================================
#  AUFRÄUMEN – hier darf NIE ein unsichtbarer Punk (oder Halter) zurückbleiben
# ==============================================================================

## Die Figur steht wieder neben dem Wagen (Umkehrung von _enter_car). car darf null sein (Wagen verschwunden):
## dann steigt sie dort aus, wo der Wagen zuletzt war. Ein zerstörter Wagen (car_wrecked) kommt MIT car: Der Knoten
## steht dann noch, die Figur steigt an seiner Tür aus. how: wie die Fahrt endete (case_closed, Stadtleben – siehe _owner_done).
func _eject(c: Dictionary, car, how := "") -> void:
	var who = c["who"]
	var spot: Vector3 = who.global_position
	if car != null and is_instance_valid(car.node):
		spot = _door_spot(car, true)
	else:
		spot = _snap(who.global_position)
	who.global_position = spot + Vector3(0.0, EXIT_LIFT, 0.0)
	who.in_vehicle = null
	who.displaced = false
	who.visible = true
	who.process_mode = Node.PROCESS_MODE_INHERIT
	var collision: Node = who.get_node_or_null("Collision")
	if collision != null:
		collision.set_deferred("disabled", who.is_down)
	who.nav_agent.avoidance_enabled = not who.is_down
	_restore_layers(c)
	who.move_to(who.global_position)  # stehen bleiben statt loszurennen
	who.wake(6.0)
	if _sfx != null and is_instance_valid(_sfx):
		_sfx.play_at(Config.SFX_DOOR, spot)
	_log("%s %s steigt aus" % [_kind_name(c), who.name])
	_release(c)
	_cases.erase(c)
	_closed(c, how)
	if car != null:
		_occupants_refresh(car)


## Abbruch auf dem Weg zum Wagen (oder beim Aufschließen): Die Figur war noch sichtbar, es ist also nichts zurückzubauen –
## nur Ebenen, Blick und Bremse zurück. why landet in last_abort (Probelauf).
func _abort(c: Dictionary, why: String) -> void:
	var who = c.get("who")
	stats["aborted"] = int(stats["aborted"]) + 1
	var door: Vector3 = c["door"]
	var gap := _flat_distance(who.global_position, door) if is_instance_valid(who) else -1.0
	last_abort = "%s: %s after %.1f s (door %.1f m)" % [_kind_name(c), why, float(c["time"]), gap]
	_log("Abbruch " + last_abort)
	if is_instance_valid(who):
		_restore_layers(c)
		_release(c)
	_cases.erase(c)
	_closed(c, "aborted: " + why)


## Fall zu Ende (_eject, _abort): melden (case_closed) und – Halter, der im Bild anhielt und ausstieg („parked“) – dem Stadtleben
## die Besorgung „arrival“ geben (vom Wagen weg in die Stadt; assign_errand entscheidet selbst, ob es ihn führt). Alles andere
## (recycelt, abgebrochen) nimmt das Stadtleben von selbst wieder auf, sobald er frei auf dem Gehweg steht (city_life S_HANDED).
## Beim Abräumen der Szene nichts davon.
func _closed(c: Dictionary, how: String) -> void:
	var who = c.get("who")
	var person = who if is_instance_valid(who) else null
	if int(c["kind"]) == KIND_OWNER and person != null and how == "parked" and not person.is_dead and not _closing:
		var life := _city_life()
		if life != null and life.has_method("assign_errand"):
			life.call("assign_errand", person, "arrival", {})
	case_closed.emit(person, _kind_name(c), how)


## Wieder ein ganz normaler Passant. Dieb: in_combat zurück – außer npc_combat.gd hat ihn inzwischen in ein Gefecht gezogen,
## dann gehört in_combat dorthin und wir fassen es nicht an. Halter: controlled zurück (persuade hat es schon selbst getan).
func _release(c: Dictionary) -> void:
	var who = c["who"]
	if not is_instance_valid(who):
		return
	var fighting: bool = _npc_combat != null and _npc_combat.is_attacking(who)
	if bool(c.get("faced", false)):
		c["faced"] = false
		if not fighting:
			who.facing_override = false
	if int(c["kind"]) == KIND_OWNER:
		if who.persuaded_by == null:
			who.controlled = false
		return
	if fighting:
		return
	who.in_combat = false


## Alle Fälle beenden, egal in welcher Phase (Szene wird abgeräumt).
func _close_all() -> void:
	_owner_queue.clear()
	for c in _cases.duplicate():
		var who = c.get("who")
		if int(c["kind"]) == KIND_ARRIVAL or not is_instance_valid(who):
			_cases.erase(c)   # Ankunft: noch niemand ausgestiegen – der Wagen parkt einfach fertig
			continue
		if not _riding(c):
			_abort(c, "scene closed")
			continue
		var car = c.get("car")
		_eject(c, car if car != null and _traffic != null and _traffic.cars.has(car) else null, "scene closed")
	_cases.clear()


## AUTOBOMBE (remote_bombs.gd, Nutzer 2026-10-19: „so könnte ich eine trigger explossive hinter einem auto verstecken, sobald ein npc
## einsteigt könnte ich den dann in die luft jagen“): Der Wagen dieses Falls fliegt GLEICH in die Luft. Wer drin sitzt (Autodieb
## ODER Halter) steigt SOFORT aus (sichtbar, neben der Tür) – unsichtbar im Wagen (displaced, in_vehicle) stünde er in keiner
## Trefferliste, und der nächste Takt (_ride: Wagen weg) ließe ihn lebend aus dem Wrack spazieren. Die Bombe tötet ihn danach
## selbst. Gibt die Figur zurück, sonst null (anderer Wagen, noch auf dem Weg zur Tür oder beim Aufschließen, kein Fall).
func eject_now(car):
	var c = _case_of_car(car)
	if c == null or not _riding(c):
		return null
	var who = c.get("who")
	if not is_instance_valid(who):
		_cases.erase(c)
		return null
	_eject(c, car if _traffic.cars.has(car) and is_instance_valid(car.node) else null, "car bomb")
	return who


## traffic.car_wrecked: Wagen zerstört (Beschuss, fremde Explosion, Absturz). Wer drin sitzt, steigt jetzt aus – die Explosion
## folgt im selben Bild und trifft ihn auf dem normalen Weg (wie vehicle_control._on_car_wrecked). Wer noch hinging oder
## aufschloss, lässt es (die Explosion trifft ihn, wo er steht). Die Autobombe kommt über eject_now vorher.
func _on_car_wrecked(node: Node3D) -> void:
	for c in _cases.duplicate():
		var car = c.get("car")
		if car == null or not is_instance_valid(car.node) or car.node != node:
			continue
		if int(c["kind"]) == KIND_ARRIVAL:
			_arrival_abort(c, "car destroyed")
		elif not is_instance_valid(c.get("who")):
			_cases.erase(c)
		elif _riding(c):
			_eject(c, car, "car wrecked")
		else:
			_abort(c, "car destroyed")


# ==============================================================================
#  HALTER KEHREN ZURÜCK (siehe Kopf)
# ==============================================================================

## Einen Halter losschicken: Wagen im Bild (Falle zuerst, OWNER_TRAP_BIAS), dazu die nächsten passenden Passanten –
## höchstens OWNER_PROBES Wegproben je Versuch. Mit Stadtleben eine Probe je Takt (_owner_queue, _probe_owner), sonst alle im
## selben Takt wie früher. Klappt nichts, bald noch einmal (OWNER_RETRY).
func _start_owner() -> void:
	var interval := _owner_interval()
	owner_cooldown = _owner_rng.randf_range(interval.x, interval.y)
	_owner_queue.clear()
	if _traffic == null or _crowd == null or _navigation == null or not is_inside_tree():
		return
	_prune_shy()
	var cars := _owner_cars()
	for i in mini(cars.size(), OWNER_PROBES):
		var car = cars[i]
		for person in _owner_people(car):
			if _owner_queue.size() >= OWNER_PROBES:
				break
			_owner_queue.append([car, person])
	if _owner_queue.is_empty():
		owner_cooldown = minf(owner_cooldown, OWNER_RETRY)
		return
	_probe_owner(not life_on)


## Wegproben aus _owner_queue: eine (every = false) oder alle bis zum ersten Treffer. Jedes Paar wird vorher noch einmal geprüft –
## seit dem Versuch können Wagen und Passant vergeben sein. Leer ohne Treffer: bald noch einmal (OWNER_RETRY).
func _probe_owner(every: bool) -> void:
	while not _owner_queue.is_empty():
		if _owner_count() >= _owner_max():
			_owner_queue.clear()
			return
		var pair: Array = _owner_queue.pop_front()
		var car = pair[0]
		var person = pair[1]
		if _owner_car_ok(car) and _owner_view(car.node.global_position) and _owner_person_ok(person) \
				and _begin_walk(KIND_OWNER, person, car):
			_owner_queue.clear()
			return
		if not every:
			break
	if _owner_queue.is_empty():
		owner_cooldown = minf(owner_cooldown, OWNER_RETRY)


## Abgestellte Bodenwagen im Bild (_owner_view), die einen Halter haben dürfen – in zufälliger Folge. Haftet an einem davon eine
## Remote Explosive, kommt er mit OWNER_TRAP_BIAS zuerst (siehe Kopf).
func _owner_cars() -> Array:
	var traps := _trap_cars()
	var pool: Array = []
	var trapped: Array = []
	for car in _traffic.cars:
		if not _owner_car_ok(car) or not _owner_view(car.node.global_position):
			continue
		if traps.has(car):
			trapped.append(car)
		else:
			pool.append(car)
	_shuffle(trapped)
	if not trapped.is_empty() and _owner_rng.randf() < OWNER_TRAP_BIAS:
		_shuffle(pool)
		trapped.append_array(pool)
		return trapped
	pool.append_array(trapped)
	_shuffle(pool)
	return pool


## Darf dieser Wagen einen Halter bekommen? Abgestellt, leer, kein Flugwagen, kein Einsatz-/Dienstwagen, wach (sichtbar), in
## keinem Fall, nicht gerade „verschreckt“ (_shy), kein Agent direkt daran oder auf dem Weg zu seiner Tür.
func _owner_car_ok(car) -> bool:
	if car == null or not car.parked or car.flyer or car.asleep or car.driver != null or not car.occupants.is_empty():
		return false
	if String(car.type_name) in OWNER_NO_TYPES or not is_instance_valid(car.node) or not car.node.visible:
		return false
	if _case_of_car(car) != null or int(_shy.get(car, 0)) > Time.get_ticks_msec():
		return false
	return not _agent_claims(car, OWNER_AGENT_GUARD)


## Steht ein lebender Agent näher als guard am Wagen oder ist er auf dem Weg zu seiner Tür (boarding)?
func _agent_claims(car, guard: float) -> bool:
	if _squad == null or car == null or not is_instance_valid(car.node):
		return false
	var at: Vector3 = car.node.global_position
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if not is_instance_valid(agent) or agent.is_dead:
			continue
		if agent.get("boarding") == car or _flat_distance(agent.global_position, at) < guard:
			return true
	return false


## Die nächsten passenden Passanten um den Wagen (etwas gewürfelt, nicht immer der allernächste).
func _owner_people(car) -> Array:
	var at: Vector3 = car.node.global_position
	var reach := _owner_reach()
	var ranked: Array = []
	for person in _crowd.awake:
		if not _owner_person_ok(person):
			continue
		var distance := _flat_distance((person as Node3D).global_position, at)
		if distance > reach or distance < OWNER_MIN_DIST:
			continue
		ranked.append([distance * _owner_rng.randf_range(0.8, 1.25), person])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for i in mini(OWNER_CANDIDATES, ranked.size()):
		out.append(ranked[i][1])
	return out


## Ein gewöhnlicher Straßenpassant, frei und ruhig: Zivilist oder Wissenschaftler, unbewaffnet, nur Gehweg-Ebene (Bewohner und
## Trupps laufen mit Innenräumen), kein Stammplatz (Hostess), niemandes Gefolgsmann, von keinem System geführt, nicht in einer
## Pause, keine Missionsfigur – und nicht drinnen auf einer Etagenkarte. Auch nichts, was das Stadtleben gerade bindet oder
## versteckt hält (life_busy, life_away). Ausnahmen: allow_life_busy (request_owner: das Stadtleben hat ihn selbst für diesen Gang
## gebunden) und allow_asleep (Ersatzfahrer einer Ankunft: ein ferner Ruhender).
func _owner_person_ok(p, allow_life_busy := false, allow_asleep := false) -> bool:
	if not is_instance_valid(p) or p.is_dead or p.is_down or p.displaced or (p.asleep and not allow_asleep):
		return false
	if not (String(p.role) in OWNER_ROLES) or p.has_method("set_disguised") or String(p.weapon_name) != "":
		return false
	if p.persuaded_by != null or p.controlled or p.in_combat or p.hold_still or p.hands_up or p.in_vehicle != null:
		return false
	if p.panic_time > 0.0 or p.convert_time > 0.0 or p.is_psycho() or p.get("boarding") != null:
		return false
	if p.home != Vector3.INF or p.parked or p.is_hopping() or p._on_floor_map():
		return false
	if (int(p.nav_agent.navigation_layers) & BASE_LAYERS) != Config.NAV_LAYER_WALKWAY:
		return false
	for meta: String in OWNER_BUSY_METAS:
		if p.has_meta(meta) and not (allow_life_busy and meta == LIFE_BUSY_META):
			return false
	if Breaks.on_break(p) or _in_case(p):
		return false
	return true


# ==============================================================================
#  STADTLEBEN: BESTELLTE HALTER, BILDAUSSCHNITT (siehe Kopf)
# ==============================================================================

## Das Stadtleben (Besorgung „car“) oder ein Test schickt GENAU diesen Passanten zu einem abgestellten Wagen – derselbe Gang wie
## beim Zufalls-Halter (Wegprobe, Aufschließen, Bombenprobe, Fahrt, aus dem Bild recyceln). car = null: der nächste passende Wagen
## im Bild im Umkreis OWNER_REACH (höchstens REQUEST_PROBES Wegproben). Ohne force gelten dieselben Regeln wie beim Zufall
## (Rolle, frei, OWNER_MAX, Wagen frei und sichtbar, kein Agent daran) – nur die Bindung des Stadtlebens (life_busy) stört nicht.
## force (Test): nur das Nötigste (kein Agent, nicht schon in einem Fall, Wagen abgestellt und frei), quer über die Fahrbahn
## auch über CROSS_MAX hinaus. true = er geht los; der Fall endet mit case_closed (Halter im Bild ausgestiegen: „arrival“, _closed).
func request_owner(person, car, force := false) -> bool:
	if person == null or not is_instance_valid(person) or person.has_method("set_disguised") or _in_case(person) \
			or not person.is_inside_tree():
		last_abort = "request: person not usable"
		return false
	if not force:
		if _owner_count() >= _owner_max():
			last_abort = "request: owner limit"
			return false
		if not _owner_person_ok(person, true):
			last_abort = "request: person busy"
			return false
	var cars: Array = []
	if car != null:
		cars.append(car)
	else:
		cars = _owner_cars_near((person as Node3D).global_position, _owner_reach(), REQUEST_PROBES, OWNER_VIEW_MARGIN)
	for one in cars:
		if one == null or one.flyer or not _car_free(one) or _case_of_car(one) != null:
			continue
		if not force and not _owner_car_ok(one):
			continue
		if _begin_walk(KIND_OWNER, person, one, force):
			stats["requests"] = int(stats["requests"]) + 1
			var interval := _owner_interval()
			owner_cooldown = maxf(owner_cooldown, interval.x * 0.5)   # der Zufall drängelt nicht gleich hinterher
			return true
	last_abort = "request: no free car or door" if not cars.is_empty() else "request: no car in reach"
	return false


## Nächster abgestellter Wagen bei pos, der einen Halter haben darf und im Bild liegt (view_ok mit margin), null = keiner im Umkreis
## radius (< 0: OWNER_REACH). Für das Stadtleben (Besorgung „car“: gibt es überhaupt einen Wagen?) – ohne Wegprobe.
func owner_car_near(pos: Vector3, radius := -1.0, margin := OWNER_VIEW_MARGIN):
	var found := _owner_cars_near(pos, radius if radius > 0.0 else _owner_reach(), 1, margin)
	return found[0] if not found.is_empty() else null


## Die bis zu max_n nächsten Halter-Wagen um pos (abgestellt, frei, sichtbar, im Bild), nach Abstand.
func _owner_cars_near(pos: Vector3, radius: float, max_n: int, margin: float) -> Array:
	var ranked: Array = []
	if _traffic == null:
		return ranked
	for car in _traffic.cars:
		if not _owner_car_ok(car):
			continue
		var at: Vector3 = car.node.global_position
		var distance := _flat_distance(at, pos)
		if distance > radius or not _owner_view(at, margin):
			continue
		ranked.append([distance, car])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = []
	for i in mini(max_n, ranked.size()):
		out.append(ranked[i][1])
	return out


## IM BILD? Der Bildausschnitt des activity_manager (in_view_i: Boden-Viereck der Kamera, margin < 0 = so tief drinnen, > 0 = so
## weit draußen noch erlaubt). Gibt es ihn nicht (älterer Stand, Tests ohne Kamera, Ausschnitt noch leer), gilt der alte Kreis um
## den Pivot: OWNER_NEAR_CAMERA + margin.
func view_ok(pos: Vector3, margin := 0.0) -> bool:
	var act := _activity_node()
	if act != null and _frame_ready(act):
		return bool(act.call("in_view_i", pos, margin))
	return _near(pos, OWNER_NEAR_CAMERA + margin)


## Halter-Wagen „im Bild“: mit Stadtleben view_ok, sonst (SW2_LIFE=0) genau der alte 55-m-Kreis.
func _owner_view(at: Vector3, margin := OWNER_VIEW_MARGIN) -> bool:
	return view_ok(at, margin) if life_on else _near(at, OWNER_NEAR_CAMERA)


## Halter-Fahrt aus dem Bild? Wagen ruht oder liegt weiter als OWNER_GONE vom Pivot – mit Stadtleben auch, sobald er
## OWNER_GONE_VIEW außerhalb des Bildausschnitts fährt (dann sieht niemand den Fahrer aussteigen).
func _owner_gone(car, at: Vector3) -> bool:
	if car.asleep or not _near(at, OWNER_GONE):
		return true
	if not life_on:
		return false
	var act := _activity_node()
	return act != null and _frame_ready(act) and not bool(act.call("in_view_i", at, OWNER_GONE_VIEW))


## main.activity (activity_manager.gd), einmal geholt. null ohne Elternknoten oder ohne activity.
func _activity_node() -> Node:
	if _activity != null and is_instance_valid(_activity):
		return _activity
	_activity = null
	var host := get_parent()
	if host == null:
		return null
	var found = host.get("activity")
	if found is Node and is_instance_valid(found):
		_activity = found
	return _activity


## Hat der activity_manager einen Bildausschnitt (in_view_i und ein Viereck aus mindestens drei Ecken)? Das statische view_poly
## liest das Skript selbst (activity_manager.gd ist ein anderes Paket – kein preload). Einmal je Bild gemerkt: Die Wagensuche fragt
## view_ok für Dutzende Wagen hintereinander.
func _frame_ready(act: Node) -> bool:
	var frame := Engine.get_process_frames()
	if frame == _frame_at:
		return _frame_ok
	_frame_at = frame
	_frame_ok = false
	if not act.has_method("in_view_i"):
		return false
	var script: Script = act.get_script()
	if script == null:
		return false
	var poly: Variant = script.get("view_poly")
	_frame_ok = poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3
	return _frame_ok


## main/CityLife (city_life.gd, anderes Paket), solange es ihn gibt. null = Stadtleben aus oder (noch) nicht da.
func _city_life() -> Node:
	if _life != null and is_instance_valid(_life) and _life.is_inside_tree():
		return _life
	_life = null
	var host := get_parent()
	if host != null:
		_life = host.get_node_or_null(LIFE_NODE)
	return _life


func _owner_interval() -> Vector2:
	return OWNER_INTERVAL if life_on else OWNER_INTERVAL_CALM


func _owner_max() -> int:
	return OWNER_MAX if life_on else OWNER_MAX_CALM


func _owner_reach() -> float:
	return OWNER_REACH if life_on else OWNER_REACH_CALM


## BUCHFÜHRUNG (siehe Kopf): Der Wagen eines recycelten Halters fährt als ganz normaler Verkehr weiter (statt abzustellen),
## solange Ankünfte mehr Wagen abgestellt haben, als Halter so zurückgegeben haben. Er ist leer und außerhalb des Bilds – wie
## jedes andere NPC-Auto ohne sichtbaren Fahrer. false = abstellen wie bisher (traffic.abandon).
func _return_to_traffic(car) -> bool:
	if not life_on or int(stats["arrival_parks"]) <= int(stats["returned"]):
		return false
	if car == null or car.flyer or car.parked or not _traffic.cars.has(car) or not _traffic.has_method("clear_route"):
		return false
	_traffic.clear_route(car)   # Haltepunkt (stop_soon) weg: fährt zufällig durch die Stadt wie jeder andere Wagen
	return true


## Abgestellte Wagen, an denen eine (noch nicht gezündete) Remote Explosive haftet – aus combat._charges, wie remote_bombs sie führt.
func _trap_cars() -> Array:
	var out: Array = []
	for c in _car_bombs():
		var car = c.get("car")
		if car != null and not out.has(car):
			out.append(car)
	return out


## Alle haftenden Remote Explosives an Wagen (Einträge in combat._charges mit "remote" und mount "car", nicht schon gezündet).
func _car_bombs() -> Array:
	var out: Array = []
	var rb = _remote_bombs()
	if rb == null:
		return out
	var combat = rb.get("_combat")
	if combat == null or not is_instance_valid(combat):
		return out
	var charges = combat.get("_charges")
	if not (charges is Array):
		return out
	for c in charges:
		if c is Dictionary and c.has("remote") and String(c.get("mount", "")) == "car" and not bool(c.get("fired", false)):
			out.append(c)
	return out


## SIEHT who eine Bombe an car? Die Sichtregel von remote_bombs selbst (remote_bombs.gd wird hier nur gelesen, nie geändert):
## gibt es dort car_has_visible_bomb(car, person), gilt sie; sonst je Bombe an diesem Wagen remote_bombs._sees (vision.gd-Kegel,
## Sichtweite des Anbringungsorts – am Wagen SEE_CAR 3 m nur von der Seite, in die das Paket zeigt, Dach SEE_CAR_TOP 6 m – und
## ein Sichtstrahl gegen Gebäude). Wer das Anheften gesehen hat ("known"), weiß es ohnehin. Rückgabe: Bombenmitte, INF = nichts.
func _bomb_seen(who, car) -> Vector3:
	if who == null or car == null or not is_instance_valid(who):
		return Vector3.INF
	var rb = _remote_bombs()
	if rb == null:
		return Vector3.INF
	if rb.has_method("car_has_visible_bomb"):
		var seen = rb.call("car_has_visible_bomb", car, who)
		if seen is Vector3:
			return seen
		if seen is bool and seen and is_instance_valid(car.node):
			return (car.node as Node3D).global_position + Vector3.UP * 0.5
		return Vector3.INF
	if not rb.has_method("_sees") or not rb.has_method("_center"):
		return Vector3.INF
	var space := get_viewport().world_3d.direct_space_state
	var pid: int = who.get_instance_id()
	for c in _car_bombs():
		if c.get("car") != car:
			continue
		var at: Vector3 = rb._center(c)
		var known = c.get("known")
		if known is Dictionary and (known as Dictionary).has(pid):
			return at
		if rb._sees(who, c, at, space):
			return at
	return Vector3.INF


## remote_bombs.gd: gesetzt (remote_bombs) oder einmal unter main.combat geholt. null = keine Autobomben im Spiel.
func _remote_bombs():
	if remote_bombs != null and is_instance_valid(remote_bombs):
		return remote_bombs
	var host := get_parent()
	if host == null:
		return null
	var combat = host.get("combat")
	if combat == null or not is_instance_valid(combat):
		return null
	var found = combat.get("remote_bombs")
	if found != null and is_instance_valid(found):
		remote_bombs = found
	return remote_bombs if remote_bombs != null and is_instance_valid(remote_bombs) else null


## Abgelaufene „verschreckt“-Merker (und solche abgeräumter Wagen) wegwerfen.
func _prune_shy() -> void:
	var now := Time.get_ticks_msec()
	for car in _shy.keys():
		if int(_shy[car]) <= now or not _traffic.cars.has(car):
			_shy.erase(car)


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _owner_rng.randi_range(0, i)
		var keep = list[i]
		list[i] = list[j]
		list[j] = keep


# ==============================================================================
#  ANKUNFT: EIN WAGEN PARKT IM BILD, DER FAHRER STEIGT AUS (siehe Kopf)
# ==============================================================================

## Eine Ankunft beginnen: einen passenden Wagen (_arrival_cars) am nächsten freien Bordstein abstellen lassen (traffic.abandon –
## dasselbe Einparken wie nach dem Aussteigen eines Agenten). Den Fahrer gibt es erst beim Aussteigen (_arrival_exit). Nur, wenn
## die Buchführung es erlaubt (Ankünfte ≤ Abfahrten + ARRIVAL_LEDGER) und überhaupt jemand aussteigen könnte.
func _start_arrival() -> void:
	arrival_cooldown = _arrival_rng.randf_range(ARRIVAL_INTERVAL.x, ARRIVAL_INTERVAL.y)
	if _traffic == null or _crowd == null or _navigation == null or not is_inside_tree() or not _traffic.has_method("abandon"):
		return
	if int(stats["arrival_parks"]) + _arrival_count() >= int(stats["owners"]) + ARRIVAL_LEDGER:
		arrival_cooldown = minf(arrival_cooldown, ARRIVAL_RETRY)   # erst wieder, wenn ein Halter abgefahren ist
		return
	var cars := _arrival_cars()
	if cars.is_empty():
		arrival_cooldown = minf(arrival_cooldown, ARRIVAL_RETRY)
		return
	if not _driver_available():
		arrival_cooldown = minf(arrival_cooldown, ARRIVAL_RETRY)   # niemand da zum Aussteigen: kein Wagen parkt umsonst
		return
	if not _begin_arrival(cars[_arrival_rng.randi_range(0, cars.size() - 1)]):
		arrival_cooldown = minf(arrival_cooldown, ARRIVAL_RETRY)   # abandon hat abgelehnt


## Den Wagen am nächsten freien Bordstein abstellen lassen (traffic.abandon) und den Fall anlegen. false = abandon lehnte ab.
func _begin_arrival(car) -> bool:
	_traffic.abandon(car)
	if not car.park_on_arrive and not car.parked:
		return false
	var at: Vector3 = car.node.global_position
	_cases.append({"kind": KIND_ARRIVAL, "who": null, "car": car, "phase": PHASE_PARK, "time": 0.0, "ride": 0.0,
		"door": at, "layers": 0, "road": false, "step": false, "vias": [], "limit": ARRIVAL_PARK_TIMEOUT, "mark": at,
		"still": 0.0, "retarget": 0.0, "faced": false, "repath": false, "car_at": at})
	_log("arrival %s parkt (%.1f m/s)" % [car.node.name, float(car.speed)])
	return true


## Wache, fahrende, leere Zivilwagen, die gerade durchs Bild fahren: der Wagen höchstens ARRIVAL_FROM außerhalb, seine Spur
## ARRIVAL_AHEAD voraus tief im Bild (er parkt also dort, wo man hinsieht). Nie Flugwagen, Einsatzwagen (ARRIVAL_NO_TYPES), Blaulicht,
## Panik, Manöver (Looping, Wenden, Einparken, Gleiten), angehaltene, lahmgelegte, festgefahrene, schon gelenkte (routing) oder
## an der Ampel wartende Wagen (langsamer als ARRIVAL_MIN_SPEED) – und keinen, an dem ein Agent steht oder den er besteigen will.
func _arrival_cars() -> Array:
	var out: Array = []
	var pool = _traffic.get("awake")
	if not (pool is Array):
		pool = _traffic.cars
	for car in pool:
		if not _arrival_car_ok(car):
			continue
		var at: Vector3 = car.node.global_position
		var ahead: Vector3 = at + Vector3(car.heading.x, 0.0, car.heading.z).normalized() * ARRIVAL_AHEAD
		if not view_ok(at, ARRIVAL_FROM) or not view_ok(ahead, ARRIVAL_AHEAD_MARGIN):
			continue
		out.append(car)
	return out


func _arrival_car_ok(car) -> bool:
	if car == null or car.parked or car.flyer or car.asleep or car.driver != null or not car.occupants.is_empty():
		return false
	if not is_instance_valid(car.node) or not car.node.visible or String(car.type_name) in ARRIVAL_NO_TYPES:
		return false
	if car.duty > 0.0 or car.panic_time > 0.0 or car.rush_time > 0.0 or car.halt_time > 0.0 or car.disabled_time > 0.0:
		return false
	if car.looping or car.turning_back or car.gliding or car.at_curb or car.park_on_arrive or car.routing or car.crashing \
			or car.stuck or car.lane_block or car.speed <= ARRIVAL_MIN_SPEED:
		return false
	if _traffic.is_airborne(car) or _case_of_car(car) != null:
		return false
	# INSASSEN (car_occupants.gd): Wagen fahren selbst und oft leer. Parken darf nur einer mit GENAU EINEM gedachten Mitfahrer –
	# aus einem leeren stiege sonst jemand aus dem Nichts, aus einem vollen verschwänden die übrigen sichtbar.
	# -1 = keine Insassen-Anzeige (CarOccupants aus, Wagen ohne Kabine): wie vorher.
	if CarOccupants.instance() != null:
		var riders := CarOccupants.passenger_count(car)
		if riders >= 0 and riders != 1:
			return false
	return not _agent_claims(car, AGENT_GUARD)


## Ein Ankunftsfall, einmal je Takt: einparken lassen (höchstens ARRIVAL_PARK_TIMEOUT), abgestellt im Bild -> kurz warten, aussteigen.
func _arrival_step(c: Dictionary) -> void:
	var car = c["car"]
	if car == null or _traffic == null or not _traffic.cars.has(car) or not is_instance_valid(car.node):
		_arrival_abort(c, "car gone")
		return
	if car.driver != null or not car.occupants.is_empty():
		_arrival_abort(c, "car taken")   # ein Agent ist eingestiegen – der Wagen gehört jetzt ihm
		return
	if int(c["phase"]) == PHASE_PARK:
		if car.parked:
			stats["arrival_parks"] = int(stats["arrival_parks"]) + 1   # ab hier fehlt er dem Verkehr (Buchführung)
			if not view_ok(car.node.global_position, ARRIVAL_VIEW_MARGIN):
				_arrival_abort(c, "parked out of view")   # sieht keiner – der Fahrer bleibt „drinnen“
				return
			c["phase"] = PHASE_EXIT
			c["time"] = 0.0
			c["car_at"] = car.node.global_position
			c["rider"] = _arrival_peek()   # wer gleich aussteigt, sitzt schon jetzt sichtbar im Wagen (riders_of)
			_occupants_refresh(car)
			return
		if not car.park_on_arrive:
			_arrival_abort(c, "taken over")   # ein anderes System lenkt ihn (Fahrbefehl, Einsatz)
			return
		if float(c["time"]) > ARRIVAL_PARK_TIMEOUT:
			if car.park_on_arrive and _traffic.has_method("clear_route"):
				_traffic.clear_route(car)   # kein Platz gefunden: wieder ganz normaler Verkehr
			_arrival_abort(c, "no curb")
			return
		return
	# PHASE_EXIT: abgestellt – nach ARRIVAL_EXIT_DELAY geht die Tür auf
	if not car.parked or _flat_distance(car.node.global_position, c["car_at"]) > 1.5:
		_arrival_abort(c, "car moved")
		return
	if float(c["time"]) >= ARRIVAL_EXIT_DELAY:
		_arrival_exit(c)


## AUSSTEIGEN: Bordsteintür (_door_spot exit), Blick vom Wagen weg. Der Fahrer kommt aus dem „Drinnen“-Vorrat des Stadtlebens
## (CityLife.unstash_at(…, "car")), sonst ist es ein ferner Ruhender, der hierher versetzt wird (_relocate_sleeper). Türgeräusch,
## abschließen (zweimal Warnblinker, traffic.blink_unlock), Besorgung „arrival“ (CityLife.assign_errand). Der Wagen bleibt
## ARRIVAL_SHY lang für Halter tabu.
func _arrival_exit(c: Dictionary) -> void:
	var car = c["car"]
	var center: Vector3 = car.node.global_position
	var spot := _door_spot(car, true)
	var facing := Vector3(spot.x - center.x, 0.0, spot.z - center.z)
	if facing.length_squared() < 0.0001:
		facing = (car.node as Node3D).global_transform.basis.x
		facing.y = 0.0
	facing = facing.normalized()
	var how := "stash"
	var who: Node3D = _life_unstash(spot, facing)
	if who == null:
		how = "relocated"
		who = _relocate_sleeper(spot)
	if who == null:
		_arrival_abort(c, "nobody to get out")
		return
	_cases.erase(c)
	_occupants_refresh(car)
	stats["arrivals"] = int(stats["arrivals"]) + 1
	if is_instance_valid(c.get("rider")) and c.get("rider") != who:
		stats["arrival_rider_miss"] = int(stats.get("arrival_rider_miss", 0)) + 1   # Vorrat hat sich seit dem Einparken geändert
	_shy[car] = Time.get_ticks_msec() + int(ARRIVAL_SHY * 1000.0)
	if _sfx != null and is_instance_valid(_sfx):
		_sfx.play_at(Config.SFX_DOOR, spot)
	if _traffic.has_method("blink_unlock"):
		_traffic.blink_unlock(car)   # abschließen
	var life := _city_life()
	if life != null and life.has_method("assign_errand"):
		life.call("assign_errand", who, "arrival", {})
	_log("arrival %s steigt aus %s (%s)" % [who.name, car.node.name, how])
	case_closed.emit(who, "arrival", how)


## Ankunft abbrechen (der Wagen parkt dann einfach fertig bzw. fährt weiter). why landet in last_abort.
func _arrival_abort(c: Dictionary, why: String) -> void:
	stats["arrival_aborts"] = int(stats["arrival_aborts"]) + 1
	last_abort = "arrival: %s after %.1f s" % [why, float(c["time"])]
	_log("Abbruch " + last_abort)
	_cases.erase(c)
	case_closed.emit(null, "arrival", "aborted: " + why)


## Fahrer aus dem Vorrat des Stadtlebens: CityLife.unstash_at(pos, facing, "car") stellt eine versteckte Person dorthin und zeigt
## sie. null = kein Stadtleben oder Vorrat leer.
func _life_unstash(spot: Vector3, facing: Vector3) -> Node3D:
	var life := _city_life()
	if life == null or not life.has_method("unstash_at"):
		return null
	var got: Variant = life.call("unstash_at", spot, facing, "car")
	if got is Object and is_instance_valid(got) and got is Node3D:
		return got as Node3D
	return null


## ERSATZFAHRER: ein gewöhnlicher ruhender Passant (Zivilist/Wissenschaftler, frei wie ein Halter), weit außerhalb des Bilds
## (RELOCATE_CLEAR) und weit weg von jedem Agenten (RELOCATE_AGENT) – dort sieht ihn niemand verschwinden. Er wird an die Tür
## versetzt, bleibt stehen (move_to auf der Stelle) und wacht auf. Gewürfelt (Saat), gleichmäßig unter allen passenden.
func _relocate_sleeper(spot: Vector3) -> Node3D:
	var pick := _sleeper_pick(true)
	if pick == null:
		return null
	pick.global_position = spot + Vector3(0.0, EXIT_LIFT, 0.0)
	pick.set("velocity", Vector3.ZERO)
	pick.call("move_to", pick.global_position)   # altes Ziel (weit weg) vergessen
	pick.call("wake", 8.0)
	return pick


## Gibt es einen Fahrer? Vorrat des Stadtlebens (away_count) oder ein versetzbarer Ruhender.
func _driver_available() -> bool:
	var life := _city_life()
	if life != null and life.has_method("away_count") and int(life.call("away_count")) > 0:
		return true
	return _sleeper_pick(false) != null


## Ruhende Passanten, die versetzt werden dürfen: roll = gleichmäßig würfeln (Saat der Ankünfte), sonst der erste.
func _sleeper_pick(roll: bool) -> Node3D:
	if _crowd == null:
		return null
	var pick: Node3D = null
	var n := 0
	var seen := 0
	for person in _crowd.pedestrians:
		seen += 1
		if seen > RELOCATE_SCAN:
			break
		if not is_instance_valid(person) or not person.asleep:
			continue
		var at: Vector3 = person.global_position
		if view_ok(at, RELOCATE_CLEAR) or _agent_within(at, RELOCATE_AGENT):
			continue
		if not _owner_person_ok(person, false, true):
			continue
		if not roll:
			return person
		n += 1
		if _arrival_rng.randi_range(1, n) == 1:
			pick = person
	return pick


## Laufende Ankünfte (Einparken bis Aussteigen)
func _arrival_count() -> int:
	var n := 0
	for c in _cases:
		if int(c["kind"]) == KIND_ARRIVAL:
			n += 1
	return n


# ==============================================================================
#  TESTHAKEN (Probelauf)
# ==============================================================================

## Diesen Passanten SOFORT zu diesem abgestellten Wagen schicken – ohne Würfel, Kamera-, Rollen- und Abstandsregeln, aber mit
## derselben Wegprobe (quer über die Fahrbahn auch weiter als CROSS_MAX), demselben Aufschließen, derselben Bombenprobe und
## derselben Fahrt (OWNER_RIDE, aus dem Bild: recyceln). true = er geht los. false: Figur (Agent, schon in einem Fall), Wagen
## (nicht abgestellt, Flugwagen, belegt, schon in einem Fall) oder Tür unerreichbar – der Grund steht in last_abort.
func test_owner_return(person, car) -> bool:
	return _test_walk(KIND_OWNER, person, car)


## Dasselbe für den Autodieb (Banner, Besitzer reagiert, CRIME_CAR_JOYRIDE) – der Täter muss kein Punk sein.
func test_steal(punk, car) -> bool:
	return _test_walk(KIND_THEFT, punk, car)


## Probelauf: SOFORT eine Ankunft beginnen – ohne Uhr und Buchführung, sonst mit denselben Regeln (passender Wagen im Bild,
## Einparken, Aussteigen). car = null: einer aus _arrival_cars. true = ein Wagen sucht jetzt seinen Bordstein; der Grund eines
## Fehlschlags steht in last_abort.
func test_arrival(car = null) -> bool:
	if _traffic == null or _arrival_count() >= ARRIVAL_MAX:
		last_abort = "test arrival: busy or no traffic"
		return false
	if car == null:
		var cars := _arrival_cars()
		if cars.is_empty():
			last_abort = "test arrival: no car in view"
			return false
		car = cars[0]
	elif not _arrival_car_ok(car):
		last_abort = "test arrival: car not usable"
		return false
	if not _begin_arrival(car):
		last_abort = "test arrival: abandon refused"
		return false
	return true


func _test_walk(kind: int, person, car) -> bool:
	if person == null or not is_instance_valid(person) or person.has_method("set_disguised") or _in_case(person):
		last_abort = "test: person not usable"
		return false
	if car == null or car.flyer or not _car_free(car) or _case_of_car(car) != null:
		last_abort = "test: car not free"
		return false
	if _begin_walk(kind, person, car, true):
		return true
	last_abort = "test: door not reachable"
	return false


## Probelauf auf Karten ohne Passanten (WEAPON TEST RANGE: civilians 0): einen gewöhnlichen Passanten bei at erzeugen – über den
## Spawner der Stadt (crowd._spawn, zieht aus dem Stadtwürfel wie jeder Nachschub-Passant; Punks bekommen ihre Waffe). Er läuft
## sofort los wie jeder Passant. Rückgabe: die neue Figur, null ohne Spawner.
func test_spawn_person(at: Vector3, role := Config.ROLE_CIVILIAN):
	if _crowd == null or not _crowd.has_method("_spawn"):
		return null
	_crowd._spawn(_snap(at), role)
	return _crowd.pedestrians.back() if not _crowd.pedestrians.is_empty() else null


## Nächster abgestellter Bodenwagen bei at (Probelauf), null = keiner im Umkreis.
func nearest_parked_car(at: Vector3, max_distance := 60.0):
	if _traffic == null:
		return null
	var best = null
	var best_distance := max_distance
	for car in _traffic.cars:
		if not car.parked or car.flyer or not is_instance_valid(car.node):
			continue
		var distance := _flat_distance(car.node.global_position, at)
		if distance < best_distance:
			best_distance = distance
			best = car
	return best


## Laufende Fälle zum Nachsehen (Probelauf/Konsole).
func debug_cases() -> Array:
	var out: Array = []
	for c in _cases:
		var who = c.get("who")
		var car = c.get("car")
		var valid: bool = is_instance_valid(who)
		out.append({"kind": _kind_name(c), "who": String(who.name) if valid else "?",
			"car": String(car.node.name) if car != null and is_instance_valid(car.node) else "?",
			"phase": ["walk", "ride", "stop", "unlock", "park", "exit"][int(c["phase"])], "time": snappedf(float(c["time"]), 0.1),
			"door_m": snappedf(_flat_distance(who.global_position, c["door"]), 0.1) if valid else -1.0,
			"road": bool(c["road"]), "vias": (c["vias"] as Array).size(), "still": snappedf(float(c["still"]), 0.1)})
	return out


# ==============================================================================
#  HILFEN
# ==============================================================================

## Ist der Wagen noch da und noch niemandes Eigentum auf Zeit?
func _car_free(car) -> bool:
	if car == null or _traffic == null or not _traffic.cars.has(car) or not is_instance_valid(car.node):
		return false
	return car.parked and car.driver == null and car.occupants.is_empty()


## Taugt die Figur noch? (Erschossen, umgeworfen, überzeugt, in Panik, eingeschlafen oder selbst im Gefecht: Fall zu.) Ein
## Halter, den inzwischen ein anderes System führt (Gefecht, Hände hoch, Posten), auch. "" = alles gut, sonst der Grund.
func _not_up(c: Dictionary) -> String:
	var who = c["who"]
	if who.is_dead:
		return "dead"
	if who.is_down:
		return "down"
	if who.displaced:
		return "displaced"
	if who.persuaded_by != null:
		return "persuaded"
	if who.is_psycho():
		return "psycho"
	if who.panic_time > 0.0:
		return "panic"
	if who.asleep:
		return "asleep"
	if _npc_combat != null and _npc_combat.is_attacking(who):
		return "fighting"
	if int(c["kind"]) == KIND_OWNER and (who.in_combat or who.hands_up or who.hold_still):
		return "taken over"
	return ""


func _riding(c: Dictionary) -> bool:
	var phase := int(c["phase"])
	return phase == PHASE_RIDE or phase == PHASE_STOP


## WER SITZT IM WAGEN DIESES FALLS (car_occupants.gd, Insassen hinter den Scheiben): Dieb bzw. Halter, solange er fährt (sein
## echter Körper steckt unsichtbar im Wagen); bei einer Ankunft der gemerkte Aussteiger (_arrival_peek) bzw. – noch unbekannt oder
## inzwischen anders vergeben – Config.ROLE_CIVILIAN: dann zeigt car_occupants den gedachten Mitfahrer des Wagens. [] = niemand
## (unterwegs zum Wagen, beim Aufschließen, kein Fall).
func riders_of(car) -> Array:
	var c = _case_of_car(car)
	if c == null:
		return []
	if int(c["kind"]) == KIND_ARRIVAL:
		var rider = c.get("rider")
		if is_instance_valid(rider) and not bool(rider.is_dead) and rider.has_meta(LIFE_AWAY_META):
			return [rider]
		return [Config.ROLE_CIVILIAN]
	var who = c.get("who")
	if _riding(c) and is_instance_valid(who) and who.in_vehicle == car:
		return [who]
	return []


## Wer bei der Ankunft aussteigen wird – nur aus dem „Drinnen“-Vorrat des Stadtlebens, ohne Würfel (dieselbe Wahl wie
## CityLife.unstash_at(…, "car") im Augenblick des Aussteigens; ändert sich der Vorrat bis dahin, steigt ein anderer aus –
## stats arrival_rider_miss). Ferne Schläfer werden erst beim Aussteigen gewürfelt (_relocate_sleeper, Würfelfolge bleibt).
const LIFE_AWAY_META := "life_away"   # = CityLife.AWAY_META (versteckt im Vorrat)


func _arrival_peek():
	var life := _city_life()
	if life == null or not life.has_method("_pick_away"):
		return null
	var rec = life.call("_pick_away", [], true, "car")
	if rec == null or not (rec is Object):
		return null
	var person = (rec as Object).get("person")
	return person if is_instance_valid(person) else null


## Insassen-Rigs eines Wagens sofort neu setzen (ohne CarOccupants-Knoten nichts).
func _occupants_refresh(car) -> void:
	var occ := CarOccupants.instance()
	if occ != null and car != null:
		occ.call("refresh", car)


## Der Fall, in dem dieser Wagen steckt (null = keiner)
func _case_of_car(car):
	if car == null:
		return null
	for c in _cases:
		if c.get("car") == car:
			return c
	return null


func _in_case(person) -> bool:
	for c in _cases:
		if c.get("who") == person:
			return true
	return false


func _theft_running() -> bool:
	for c in _cases:
		if int(c["kind"]) == KIND_THEFT:
			return true
	return false


func _owner_count() -> int:
	var n := 0
	for c in _cases:
		if int(c["kind"]) == KIND_OWNER:
			n += 1
	return n


static func _kind_name(c: Dictionary) -> String:
	match int(c["kind"]):
		KIND_OWNER:
			return "owner"
		KIND_ARRIVAL:
			return "arrival"
	return "theft"


## Probelauf (verbose): eine Zeile auf die Konsole
func _log(text: String) -> void:
	if verbose:
		print("[Straße] ", text)


## Steht ein lebender Agent direkt daneben?
func _agent_near(at: Vector3) -> bool:
	return _agent_within(at, AGENT_GUARD)


## Sitzen Beamte in diesem Streifenwagen oder Bulli (traffic.crew_inside → police_crews.gd)? Ohne das Paket immer false.
func _crew_aboard(car) -> bool:
	return _traffic != null and _traffic.has_method("crew_inside") and int(_traffic.crew_inside(car)) > 0


## Ist ein lebender Agent näher als radius?
func _agent_within(at: Vector3, radius: float) -> bool:
	if _squad == null:
		return false
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if not is_instance_valid(agent) or agent.is_dead:
			continue
		if _flat_distance(agent.global_position, at) < radius:
			return true
	return false


## Nah genug an dem, was der Spieler ansieht? Gemessen wird zum Pivot, nicht zur Kamera: Der Pivot ist der
## Punkt in der Straßenmitte, den man ansieht – die Kamera hängt je nach Zoom 12–70 m schräg dahinter und
## würde jede Entfernung mit dem Zoom verfälschen.
func _near_camera(at: Vector3) -> bool:
	return _near(at, Config.CRIME_NEAR_CAMERA)


## Dasselbe mit eigenem Radius (Halter: OWNER_NEAR_CAMERA, OWNER_GONE). Ohne Kamera (Tests) gilt alles als nah.
## Multiplayer Stufe 0 (2026-11-17): nah an IRGENDEINEM Pivot – der lokale wie bisher, dahinter die Zusatzsichten.
func _near(at: Vector3, radius: float) -> bool:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return true
	if _flat_distance(_camera_rig.global_position, at) <= radius:
		return true
	return Views.extra_count() > 0 and Views.near_extra_pivot(at, radius)


## Nur der LOKALE Pivot (Schmuck: Banner) – der Inhalt von _near vor Multiplayer Stufe 0.
func _near_local(at: Vector3, radius: float) -> bool:
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		return true
	return _flat_distance(_camera_rig.global_position, at) <= radius


## Nächster Punkt auf dem NavMesh. Beim Abräumen der Szene (kein Baum, keine Navigation mehr) bleibt es
## beim Wunschpunkt – der Punk muss dann nur noch sauber sichtbar werden, nicht mehr sinnvoll stehen.
func _snap(at: Vector3) -> Vector3:
	if _navigation == null or not is_inside_tree():
		return at
	return _navigation.closest_point(at)


## Freie Sicht von den Augen des Täters auf die Brust des Opfers (Gebäude blockieren).
func _clear_sight(person: Node3D, target: Node3D) -> bool:
	var viewport := get_viewport()
	if viewport == null:
		return true
	var space := viewport.world_3d.direct_space_state
	if space == null:
		return true
	var eye: Vector3 = person.global_position + Vector3.UP * 1.5
	var to: Vector3 = target.global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(eye, to, Config.LAYER_BUILDINGS)
	return space.intersect_ray(query).is_empty()


## Meldung im Banner – aber nur, wenn die Tat auch im Bild ist.
## Multiplayer Stufe 3 (2026-11-18): Beim Host bekommt jeder Mitspieler, dessen Kamera-Pivot ebenso nah ist (Zusatzsicht), sie als
## TOAST (notoriety_banner.post_for an seine Spieler-Nummer). Ohne Zusatzsicht genau wie bisher.
func _post(text: String, at: Vector3) -> void:
	if _banner != null and _near_local(at, Config.CRIME_NEAR_CAMERA):   # = _near_camera der lokalen Kamera (Multiplayer Stufe 0)
		_banner.post(text, COL_CRIME)
	if _banner != null and Views.extra_count() > 0 and _banner.get("net_bus") != null:
		for v in Views.extras():
			var p: Vector3 = v.pivot
			if int(v.player) != Squads.LOCAL_PLAYER and _flat_distance(p, at) <= Config.CRIME_NEAR_CAMERA:
				_banner.post_for(int(v.player), text, COL_CRIME)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
