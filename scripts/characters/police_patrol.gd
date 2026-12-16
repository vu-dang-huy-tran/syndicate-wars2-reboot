extends Node
## police_patrol.gd – Die Polizei kontrolliert und schikaniert Bürger:
##   1. Ein Polizist sucht sich einen Passanten auf dem Gehweg in der Nähe, ruft ihn an (Polizei-Sound),
##      der Passant bleibt stehen und dreht sich zum Polizisten.
##   2. Der Polizist geht hin und scannt ihn mit einem hellblauen Laser-Scanner von Kopf bis Fuß (scan_laser.gd),
##      der Passant hält dabei die Hände hoch.
##   3. Danach lässt er ihn gehen – oder stößt ihn zu Boden.
## Polizeiautos scannen im Vorbeifahren: Vom Dach richtet sich der Laser auf einen Passanten
## in der Nähe und folgt ihm ein paar Sekunden, ohne dass das Auto anhält.
##
## AGENTEN (seit 2026-09-26, Wunsch: „die Polizei kann mich scannen … bei den anderen Waffen erkennt sie beim Scannen
## sofort, dass ich ein Agent bin, auch eingesteckt“): Streife und Streifenwagen nehmen ab und zu auch einen Agenten
## (POLICE_AGENT_SCAN_CHANCE, danach POLICE_AGENT_SCAN_COOLDOWN Ruhe). Die FUSSSTREIFE HÄLT IHN AN (Nachwunsch
## 2026-09-26: „die Fußstreife soll mich anhalten und scannen, zufällig“): Beim Anruf bleibt der Agent stehen
## (hold_still), bis der Scan vorbei ist – sein Laufziel bleibt, danach geht er dorthin weiter. Er wird nur angehalten,
## nicht übernommen (kein controlled, keine Hände hoch), und nur solange wir ihn halten, geben wir ihn auch frei.
## Streifenwagen scannen im Vorbeifahren und halten niemanden an. Das Ergebnis entscheidet notoriety.police_scan:
## erkennbare Waffe (gezogen ODER weggesteckt) = enttarnt, GESUCHT, und die Polizei in der Nähe greift an; Molecular
## Dissolver oder leere Hand = sauber. Getarnte Agenten (Clone Shield) und Gesuchte werden nicht kontrolliert.
##
## AUFFÄLLIGKEIT (Nutzerwunsch 2026-10-01: „polizei prüft häufiger wenn menschen vor ihnen rennen. am unauffälligsten ist
## man wenn man einzeln geht unbewaffnet“): conspicuous.gd gibt jedem Menschen einen Faktor (gehend und unbewaffnet 1,
## bewaffnet 1,5, rennend 3, bewaffnete rennende Gruppe 7,2). Der Beamte würfelt POLICE_CHECK_CHANCE x höchster Faktor, den
## er bemerkt (_attention): alle in 14 m, Rennende bis 22 m (Gruppe 26 m; seit dem Sichtkegel höchstens ~16 m, siehe
## unten) – aber nur VOR ihm im Sichtkegel. Wen er dann
## nimmt, entscheidet der Faktor vor der Nähe (_find_agent, _find_target), und zu einem Rennenden geht er schnell
## (POLICE_HURRY_PACE), sonst käme er auf 22 m nie an. Der Agentenwurf (0,2) und der Passantenwurf teilen sich den Faktor
## (Faktor / Aufmerksamkeit), damit er nicht doppelt zählt: die Rate eines Einzelnen gehend Unbewaffneten bleibt wie früher.
## Streifenwagen scannen rundum (kein Sichtkegel): Rennende bis 19 m, der Auffälligste zuerst, kürzere Pause nach seinem
## Scan. Das ERGEBNIS einer Kontrolle bleibt notoriety.police_scan – Rennen allein macht niemanden GESUCHT.
## MIT BESATZUNG (Paket S, Nutzer 2026-10-21: „die flug autos mit den polizisten drin, scannt nicht mehr. sondern der polizist
## darin nach ermessen“ – sinngemäß auch für den Streifenwagen): Sitzen Beamte drin (PoliceCrews.crew_inside > 0), gibt es keinen
## Dachlaser mehr. Ein Beamter am Fenster scannt selbst (_start_officer_scan -> crew_scans.gd): nur wen er in SEINEM Sichtkegel
## sieht (vision.gd), Auffällige bevorzugt, sonst Stichproben (eigener Würfel); Scheibe runter, Handscanner aus dem Fenster,
## Strahl aus der Linse. Der Wagen hält dafür kurz an (traffic.halt – nur auf der Geraden), Blaulicht an. Ergebnis und Banner
## wie bei der Fußstreife („POLICE SCAN: AGENT n …“). Ohne Besatzung (SW2_CREWS=0) der Dachlaser unverändert.
## SICHTKEGEL (vision.gd, Nutzerwunsch 2026-10-11): Die Fußstreife bemerkt seitdem JEDEN nur in ihrem Kegel (Blick aus den
## Augen, _forward = Vision.eye_dir; rundum nur unter Config.VISION_CLOSE, 1 m; höchstens VISION_RANGE weit, auch Rennende –
## genau der Kegel der Taste-I-Ansicht) – wer hinter ihr vorbeigeht, wird nicht angehalten. Die Sichtstrahl-Regeln bleiben;
## der Dachlaser der Streifenwagen sieht weiter rundum.
##
## BRÜCKENWACHE (Nutzer 2026-10-21, „zum Schluss“: „achte zum schluss drauf dass wachen, polizei oft auf brücken stehen um die lage
## zu überblicken“): Ab und zu (BRIDGE_TRIP_CHANCE je freiem Beamten und Takt) belegt ein Fußstreifen-Beamter einen leeren
## Streifenplatz auf einer Brücke in BRIDGE_TRIP_REACH (lookouts.claim_patrol_bridge), geht zur Haustür am näheren Brückenende, durch
## die Tür hinein (walker.follow_script_path – ohne Kollision, wie die Bürger des Stadtlebens) und ist weg; lookouts stellt
## PATROL_CLIMB_TIME später einen Polizeiposten aufs Deck. Den Weg durch die Etagen geht er NICHT: Die Brückenhälften liegen auf
## interiors.floor_map, die Etagen entstehen erst beim Betreten, und NPC fahren keinen Aufzug – darum oben ein stiller Posten wie an
## Sims und Dach (building_interiors bleibt unberührt). Der Beamte unten wird entfernt und bei der Stadt nachbestellt
## (crowd.queue_respawn): Die Streife wird nicht weniger. Abbruch bei Gefecht, Zugriff (storming), Bekehrung, Panik, Pause,
## Zeitüberschreitung oder wenn die Brücke fällt (lookouts.patrol_slot_ok); höchstens BRIDGE_TRIP_MAX Gänge zugleich, dazwischen
## BRIDGE_TRIP_GAP Pause. Eigener Würfel (LifeSeed "police_patrol_bridge"): Die Folge der Kontrollen bleibt, wie sie war.

const Config = preload("res://scripts/config.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")   # Pause? (Brückenwache) / abmelden, wer hineingeht
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const Conspicuous = preload("res://scripts/characters/conspicuous.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Freie Karte (city.base = "freeform"): Bürgersteig aus dem GroundIndex statt aus dem 66-m-Raster (_on_sidewalk)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## Beamte scannen aus dem Fenster statt des Dachlasers (Paket S)
const CrewScans = preload("res://scripts/characters/crew_scans.gd")
## Multiplayer Stufe 0 (2026-11-17): Streife und Kontrollen gelten den Agenten ALLER Trupps (Squads.all_agents; mit einem
## Trupp dieselben Agenten in derselben Reihenfolge, also dieselben Würfe). squad bleibt als „System aktiv“-Wache.
const Squads = preload("res://scripts/net/squads.gd")

const CHECK_TICK := 0.5          # Sekunden zwischen den Suchen nach neuen Kontrollen
const APPROACH_TIMEOUT := 12.0   # gibt auf, wenn er nicht hinkommt
const SCAN_DISTANCE := 2.2       # ab diesem Abstand wird gescannt
const SCAN_DURATION := 4.5
const LASER_FADE := 0.3
const TARGET_COOLDOWN := 40.0    # so lange wird dieselbe Person nicht erneut kontrolliert
const SHOVE_PUSH_SPEED := 1.0
const CAR_SCAN_DURATION := 3.0
const CAR_SCAN_BREAK := 20.0     # Scan bricht ab, wenn die Person so weit weg ist
const CAR_EMITTER_HEIGHT := 1.0  # Laserquelle über dem Wagenursprung (Dach)
## Nutzer 2026-10-12: „der Beamte muss noch näher rankommen, 6 Meter ist zu viel. 2 Meter“ – er setzt bei 1,8 m an, über 2,0 m
## reißt der Scan ab (bei einer verweigerten Kontrolle: er schließt wieder auf und scannt weiter). 0,2 m Abstand gegen Flackern.
const AGENT_SCAN_DISTANCE := 1.8   # ab hier scannt der Beamte einen Agenten
const AGENT_SCAN_DURATION := 2.6   # so lange dauert der Scan eines Agenten
const AGENT_SCAN_BREAK := 2.0      # geht der Agent weiter weg, reißt der Scan ab
const AGENT_APPROACH_TIMEOUT := 10.0
const HELP_RANGE := 20.0           # so weit greifen Beamte mit an, wenn einer einen Agenten enttarnt
## KONTROLLE VERWEIGERN (Nutzer 2026-10-12, Vorschläge 1 + 2): Ein neuer Laufbefehl (agent.order_serial) löst den angehaltenen
## Agenten – er geht weiter, ist VERDÄCHTIG (notoriety.fled_check), und der Beamte folgt ihm im Eiltempo (POLICE_HURRY_PACE).
## Bleibt er dran, scannt er im Gehen fertig (kein Abriss bei AGENT_SCAN_BREAK, er setzt nur nach). Verliert er ihn
## (Vision.hidden_from: Hausecke, drinnen, hinter einem Wagen, in einer Menge – LOSE_TIME lang, oder weiter als PURSUE_RANGE),
## sucht er SEARCH_TIME an der letzten Stelle und gibt dann auf.
const LOSE_TIME := 2.0             # so lange aus den Augen = verloren
const PURSUE_RANGE := 12.0         # weiter weg = abgehängt
const SEARCH_TIME := 4.0           # so lange sucht er an der letzten Stelle, wo er ihn sah
const PURSUE_TIMEOUT := 25.0       # so lange folgt er höchstens (dann gibt er auf)
## BRÜCKENWACHE (siehe Kopf)
const BRIDGE_TRIP_CHANCE := 0.012  # je freiem Beamten und Takt (CHECK_TICK) – nur gefragt, wenn kein Gang läuft und die Pause um ist
const BRIDGE_TRIP_REACH := 45.0    # so weit (waagerecht) darf der Streifenplatz vom Beamten entfernt sein
const BRIDGE_TRIP_MAX := 1         # Gänge zugleich
const BRIDGE_TRIP_GAP := 25.0      # Pause der Streife nach einem begonnenen Gang ...
const BRIDGE_TRIP_RETRY := 6.0     # ... bzw. nach einer Anfrage ohne freien Platz
const BRIDGE_TRIP_TIMEOUT := 45.0  # so lange darf er zur Tür brauchen
const BRIDGE_DOOR_REACH := 1.4     # so nah am Punkt vor der Tür geht er hinein
const BRIDGE_ENTER_TIMEOUT := 4.0  # die paar Schritte durch die Tür dauern höchstens so lange
const BRIDGE_FOREIGN_METAS := ["no_respawn", "mission_unit", "garrison", "lookout", "storming", "faction_hq", "sweep_scanning",
	"inspecting", "power_crew"]   # gehört einem anderen System – nicht mitnehmen

enum State { APPROACH, SCAN }


class Check:
	var officer
	var target
	var state := State.APPROACH
	var timer := 0.0
	var repath := 0.0
	var laser: ScanLaser
	var hurry := false     # der Beamte läuft schneller (Ziel rennt), siehe _hurry
	var pace := 1.0        # sein speed_factor davor


## Ein Beamter kontrolliert einen AGENTEN (ohne ihn festzuhalten).
class AgentCheck:
	var officer
	var agent
	var held := false   # WIR halten den Agenten an (hold_still) – nur dann geben wir ihn am Ende frei
	var state := State.APPROACH
	var timer := 0.0
	var repath := 0.0
	var laser: ScanLaser
	var hurry := false
	var pace := 1.0
	var serial := 0          # agent.order_serial beim Anhalten – ein neuer Klickbefehl = Kontrolle verweigert
	var fled := false        # verweigert: Verfolgung statt Halt
	var hidden := 0.0        # Sekunden aus den Augen
	var last_seen := Vector3.ZERO
	var searching := -1.0    # >= 0: sucht an last_seen (Restzeit)
	var chase := 0.0         # Sekunden Verfolgung (PURSUE_TIMEOUT)


class CarScan:
	var car          # Traffic.Car
	var target
	var timer := 0.0
	var laser: ScanLaser
	var factor := 1.0   # Auffälligkeit des Ziels: je höher, desto kürzer die Pause des Wagens danach


## Ein Beamter auf dem Weg auf eine Brücke (BRÜCKENWACHE im Kopf).
class BridgeTrip:
	var officer
	var slot := -1                 # Streifenplatz (lookouts.posts-Index)
	var door := Vector3.INF        # Gehweg vor der Haustür
	var inside := Vector3.INF      # hinter der Türschwelle
	var timer := 0.0
	var repath := 0.0
	var entering := false          # geht gerade durch die Tür (Skriptbahn)
	var enter_until := 0.0


var _crowd
var _sfx
var _traffic
## Von main.gd nachgereicht (entstehen nach der Streife); ohne sie scannt die Streife keine Agenten.
var squad
var notoriety
var npc_combat
## lookouts.gd (Streifenplätze auf Brücken) – entsteht in main.gd NACH der Streife: beim ersten Bedarf beim Elternknoten geholt
var lookouts = null
var _bridge_trips: Array[BridgeTrip] = []
var _bridge_gap := BRIDGE_TRIP_RETRY   # Pause bis zur nächsten Brücken-Anfrage
var _bridge_rng := RandomNumberGenerator.new()
## Zahlen für Messungen (Brückenwache): begonnen, oben angekommen (hineingegangen), abgebrochen
var bridge_stats := {"started": 0, "boarded": 0, "aborted": 0}
var _agent_checks: Array[AgentCheck] = []
var _agent_cooldown := {}     # Agent -> verbleibende Sekunden
var _car_scans: Array[CarScan] = []
var _car_cooldown := {}        # Car -> verbleibende Sekunden
var _checks: Array[Check] = []
var _officer_cooldown := {}   # Polizist -> verbleibende Sekunden
var _target_cooldown := {}    # Passant -> verbleibende Sekunden
var _tick := 0.0
var _rng := RandomNumberGenerator.new()
var _pick_factor := 1.0       # Faktor des Passanten, den _find_target zuletzt geliefert hat
var _crew_scans := CrewScans.new()   # Scans der Beamten am Fenster der Streifenwagen (Paket S; eigener Würfel)
var _crews_ref = null                # PoliceCrews (main.police_crews), darf fehlen (SW2_CREWS=0)


func _init() -> void:
	name = "PolicePatrol"


func _exit_tree() -> void:
	Conspicuous.release()   # das Abbild hält Verweise auf Figuren
	_crew_scans.clear()


func setup(crowd, sound_effects, traffic = null) -> void:
	_crowd = crowd
	_sfx = sound_effects
	_traffic = traffic
	_rng.seed = LifeSeed.mix("police_patrol")   # statt randomize(): je Karte reproduzierbar (life_seed.gd)
	_bridge_rng.seed = LifeSeed.mix("police_patrol_bridge")   # eigener Strom: die Kontrollwürfel oben bleiben unverändert
	_crew_scans.setup(self, "police_patrol", _officer_sees)


func _process(delta: float) -> void:
	_count_down(_officer_cooldown, delta)
	_count_down(_target_cooldown, delta)
	_count_down(_agent_cooldown, delta)
	_crew_scans.tick(delta)
	for job in _crew_scans.jobs():
		_update_officer_scan(job, delta)
	for check in _checks.duplicate():
		_update_check(check, delta)
	for check in _agent_checks.duplicate():
		_update_agent_check(check, delta)
	for scan in _car_scans.duplicate():
		_update_car_scan(scan, delta)
	for trip in _bridge_trips.duplicate():
		_update_bridge_trip(trip, delta)
	_bridge_gap -= delta

	_tick -= delta
	if _tick > 0.0 or _crowd == null:
		return
	_tick = CHECK_TICK
	_count_down(_calm_wait, CHECK_TICK)
	Conspicuous.refresh(_crowd, squad)
	for officer in _crowd.awake:
		if officer.role != Config.ROLE_POLICE:
			continue
		# PAKET BTS (2026-11-24), S2: im Ruhekreis eines Startplatzes (crowd.police_free) hinausgehen statt kontrollieren – ohne Kreise
		# sofort false (kein Würfel, keine Abfrage), alles wie bisher. JAGD+LEBEN (2026-11-24), F2: VOR der Frei- und Abklingprüfung
		# (_calm_hold) – nach einer Kontrolle (10–25 s Abklingzeit) und in der Pause lief ein Beamter sonst ungehindert hinein
		if _calm_hold(officer):
			continue
		if not _is_free(officer) or _officer_cooldown.has(officer):
			continue
		# BRÜCKENWACHE (siehe Kopf): eigener Würfel, VOR dem Kontrollwurf – wer zur Brücke geht, kontrolliert niemanden
		if _try_bridge_trip(officer):
			continue
		# AUFFÄLLIGKEIT: Wer vor dem Beamten rennt oder bewaffnet ist, lässt ihn öfter hinsehen (Faktor 1 = wie früher)
		var attention := _attention(officer)
		if _rng.randf() > minf(Config.POLICE_CHECK_CHANCE * attention, Config.POLICE_CHECK_CHANCE_MAX):
			continue
		var agent = _find_agent(officer.global_position, Config.POLICE_CHECK_RADIUS, officer, null, attention)
		if agent != null:
			_start_agent_check(officer, agent)
			continue
		var target = _find_target(officer)
		# der Passant teilt sich den Faktor mit dem Agentenwurf: bei gleichem Faktor immer, sonst im Verhältnis
		if target != null and _rng.randf() <= minf(_pick_factor / attention, 1.0):
			_start_check(officer, target)
	_start_car_scans()


## Wie genau schaut dieser Beamte gerade hin? Der höchste Faktor unter allen, die er bemerkt (im Sichtkegel) UND
## kontrollieren dürfte (1 = nur Unauffällige in Reichweite, genau die alte Rate). Durchgesehen werden nur die Auffälligen
## (Conspicuous.notables: Rennende, Bewaffnete – wenige), mit denselben Bedingungen wie _find_target/_find_agent.
func _attention(officer) -> float:
	var best := 1.0
	var pos: Vector3 = officer.global_position
	var forward := _forward(officer)
	for w in Conspicuous.notables():
		if not is_instance_valid(w) or w == officer:
			continue
		var factor := Conspicuous.noticed(w, pos, forward, Config.POLICE_CHECK_RADIUS)
		if factor <= best:
			continue
		if _is_agent(w):
			if not _agent_ok(w, pos, true):
				continue
		elif not _target_ok(officer, w):
			continue
		best = factor
	return best


## Wohin schaut der Beamte (waagerecht, normiert)? SICHTKEGEL (vision.gd): die AUGEN – Körper + Oberkörper + Kopf, damit
## der umherschauende Kopf den Kegel über die Straße schwenkt. Im Gefecht (in_combat) rundum: ZERO.
static func _forward(person: Node3D) -> Vector3:
	if Vision.alerted(person):
		return Vector3.ZERO
	return Vision.eye_dir(person)


static func _is_agent(w) -> bool:
	return is_instance_valid(w) and w.has_method("set_disguised")


## Darf der Beamte diesen Passanten kontrollieren (ohne Entfernung und Sicht)?
func _target_ok(officer, person) -> bool:
	if person == officer or person.role in [Config.ROLE_POLICE, Config.ROLE_SOLDIER] or not _is_free(person):
		return false
	# hold_still: hält schon jemand fest (Clone-Scan, Bekehrung) – wie police_response. Wer in Panik flieht, wird nicht
	# kontrolliert (wie sweep_scans): Die Kontrolle hielt Fliehende mitten im Lauf an (Integrationslauf P6, 2026-10-21).
	# JAGD+LEBEN (2026-11-24), F2: kein Ziel im Ruhekreis eines Startplatzes (_calm_target; ohne Kreise false)
	return not (_target_cooldown.has(person) or not _on_sidewalk(person.global_position) or person.persuaded_by != null \
		or person.hold_still or person.panic_time > 0.0 or _calm_target(person))


## Der Passant, den dieser Beamte kontrolliert: der AUFFÄLLIGSTE in Reichweite UND im Sichtkegel (noticed), bei gleichem
## Faktor der nächste (früher nur der nächste). Rennende jenseits der gewohnten Reichweite brauchen freie Sicht.
## _pick_factor = sein Faktor.
func _find_target(officer):
	var best = null
	var best_factor := 0.0
	var best_distance := INF
	var pos: Vector3 = officer.global_position
	var forward := _forward(officer)
	for person in _crowd.awake:
		if not _target_ok(officer, person):
			continue
		var factor := Conspicuous.noticed(person, pos, forward, Config.POLICE_CHECK_RADIUS)
		if factor <= 0.0:
			continue
		var distance: float = pos.distance_to(person.global_position)
		if factor > best_factor or (factor == best_factor and distance < best_distance):
			best_factor = factor
			best_distance = distance
			best = person
	if best != null and best_distance >= Config.POLICE_CHECK_RADIUS and not _sees(officer, pos + Vector3.UP * 1.6, best):
		return null
	_pick_factor = maxf(best_factor, 1.0)
	return best


func _start_check(officer, target) -> void:
	var check := Check.new()
	check.officer = officer
	check.target = target
	officer.controlled = true
	target.controlled = true
	target.hold_still = true  # stehen bleiben
	_hurry(check, officer, target)
	_checks.append(check)
	_sfx.play_police_at(officer.global_position)


func _update_check(check: Check, delta: float) -> void:
	var officer = check.officer
	var target = check.target
	# Das Merkmal "storming" setzt police_response._enlist: Der Beamte gehört jetzt einem Zugriff und rennt
	# zur Tür - eine Kontrolle, die ihn weiter zum Passanten schickt, zöge an derselben Figur.
	# Bekehrt (Persuadertron), Beamter ODER Passant: Die Figur gehört ab jetzt dem Spieler. Ohne diesen Abbruch
	# lief die Kontrolle weiter – der Passant stand mit controlled/hold_still fest, bis der Scan nach 4,5 s von
	# selbst endete, und der Trupp liefe ohne seinen neuen Gefolgsmann weiter. Geprüft wird VOR allem anderen,
	# damit SCAN unten nicht noch einmal hands_up setzt: Die Arme gehören jetzt der Bekehrung (convert_time).
	if _converted(officer) or _converted(target):
		_end_check(check, false)
		return
	if not _still_valid(officer) or not _still_valid(target) or officer.in_combat or target.in_combat \
			or officer.has_meta("storming"):
		_end_check(check, false)  # Schusswechsel und Zugriff gehen vor
		return
	check.timer += delta

	# Der Passant schaut die ganze Zeit zum Polizisten
	_face(target, officer.global_position, delta)

	match check.state:
		State.APPROACH:
			check.repath -= delta
			var offset: Vector3 = officer.global_position - target.global_position
			offset.y = 0.0
			if offset.length() <= SCAN_DISTANCE:
				officer.hold_still = true
				check.state = State.SCAN
				check.timer = 0.0
				check.laser = ScanLaser.new()
				add_child(check.laser)
			elif check.timer > APPROACH_TIMEOUT:
				_end_check(check, false)
			elif check.repath <= 0.0:
				check.repath = 0.5
				officer.move_to(target.global_position + offset.normalized() * (SCAN_DISTANCE - 0.6))
		State.SCAN:
			_face(officer, target.global_position, delta)
			target.hands_up = true
			var fade := minf(check.timer, SCAN_DURATION - check.timer) / LASER_FADE
			check.laser.set_intensity(clampf(fade, 0.0, 1.0))
			var emitter: Vector3 = officer.global_position + Vector3.UP * officer.body_height * 0.88 \
				+ (target.global_position - officer.global_position).normalized() * 0.3
			check.laser.update_beam(emitter, target.global_position, target.body_height, delta, check.timer / SCAN_DURATION)
			if check.timer >= SCAN_DURATION:
				_end_check(check, _rng.randf() < Config.POLICE_SHOVE_CHANCE)


## Zu einem RENNENDEN geht der Beamte schnell (POLICE_HURRY_PACE): Der Gerufene bleibt sofort stehen, und über 20 m hinweg
## käme ein Beamter im Schritttempo nie vor dem Abbruch an – der Agent stünde derweil festgehalten da. check = Check oder
## AgentCheck. Der Beamte selbst rennt nie schnell genug, um als Rennender zu zählen (2,2 x 1,7 = 3,7 m/s).
func _hurry(check, officer, target) -> void:
	if Conspicuous.level(target) < 2 or officer.has_meta("storming"):
		return
	check.hurry = true
	check.pace = officer.speed_factor
	officer.speed_factor = Config.POLICE_HURRY_PACE


## Das Tempo zurückgeben – nur wenn es noch unseres ist (ein Zugriff, police_response, setzt es selbst neu).
func _relax(check, officer) -> void:
	if check.hurry and is_instance_valid(officer) and not officer.has_meta("storming") \
			and is_equal_approx(officer.speed_factor, Config.POLICE_HURRY_PACE):
		officer.speed_factor = check.pace
	check.hurry = false


# ==============================================================================
#  POLIZEIAUTOS
# ==============================================================================

func _start_car_scans() -> void:
	if _traffic == null:
		return
	_count_down(_car_cooldown, CHECK_TICK)
	for car in _traffic.awake:
		# Ein Streifenwagen, in dem Agenten sitzen (gestohlen), ist keine Streife mehr
		if car.type_name != "police" or car.driver != null or not car.occupants.is_empty() or _car_cooldown.has(car) \
				or _is_scanning(car) or not is_instance_valid(car.node):
			continue
		# Besatzung an Bord (Paket S): kein Dachlaser – ein Beamter scannt nach Ermessen aus seinem Fenster
		var crew := _crew_inside(car)
		if crew > 0:
			_start_officer_scan(car, crew)
			continue
		var best = null
		var best_factor := 0.0
		var best_distance := INF
		var car_pos: Vector3 = car.node.global_position
		for person in _crowd.awake:
			if person.role in [Config.ROLE_POLICE, Config.ROLE_SOLDIER] or not _still_valid(person) or _is_car_target(person):
				continue
			# Gefolgsleute des Spielers scannt kein Streifenwagen: Sie laufen dicht hinter dem Trupp, und ein
			# Laserfächer, der durch die Gruppe wandert, sähe aus, als würde der Trupp kontrolliert.
			if person.persuaded_by != null:
				continue
			# Rundum (kein Sichtkegel, der Laser sitzt auf dem Dach): Rennende bis 19 m, der Auffälligste zuerst
			var factor := Conspicuous.noticed(person, car_pos, Vector3.ZERO, Config.POLICE_CAR_SCAN_RANGE)
			if factor <= 0.0:
				continue
			var distance: float = car_pos.distance_to(person.global_position)
			if (factor > best_factor or (factor == best_factor and distance < best_distance)) and _can_see(car.node, person):
				best_factor = factor
				best_distance = distance
				best = person
		# Agenten: ab und zu, als Zufallskontrolle (vor dem Passanten, wenn einer gewürfelt wird) – Wurf 0,2 x Faktor
		var agent_pick = _find_agent(car_pos, Config.POLICE_CAR_SCAN_RANGE, null, car.node)
		if agent_pick != null:
			best = agent_pick
			best_factor = Conspicuous.check_multiplier(agent_pick)
		if best == null:
			continue
		var scan := CarScan.new()
		scan.car = car
		scan.target = best
		scan.factor = maxf(best_factor, 1.0)
		scan.laser = ScanLaser.new()
		add_child(scan.laser)
		_car_scans.append(scan)
		if _rng.randf() < 0.5:
			_sfx.play_police_at(car.node.global_position)


func _update_car_scan(scan: CarScan, delta: float) -> void:
	scan.timer += delta
	if not is_instance_valid(scan.car.node):
		_car_scans.erase(scan)
		scan.laser.queue_free()
		return
	var origin: Vector3 = scan.car.node.global_position + Vector3.UP * CAR_EMITTER_HEIGHT
	# Agenten haben andere Felder als Passanten (kein asleep, kein persuaded_by): eigene Prüfung
	var is_agent: bool = is_instance_valid(scan.target) and scan.target.has_method("set_disguised")
	var valid: bool = _agent_scannable(scan.target, false) if is_agent else _still_valid(scan.target)
	# Mitten im Scan bekehrt: abbrechen (siehe _start_car_scans), sonst fächert der Laser über die Bekehrung.
	var lost: bool = scan.car.asleep or scan.car.driver != null or (not is_agent and _converted(scan.target)) \
		or (valid and (origin.distance_to(scan.target.global_position) > CAR_SCAN_BREAK
		or not _can_see(scan.car.node, scan.target)))
	if not valid or lost or scan.timer >= CAR_SCAN_DURATION:
		_car_scans.erase(scan)
		scan.laser.queue_free()
		# Nach einem auffälligen Ziel ist die Pause kürzer (Faktor 3: ein Drittel, höchstens auf 1 s)
		var pause := _rng.randf_range(Config.POLICE_CAR_COOLDOWN.x, Config.POLICE_CAR_COOLDOWN.y)
		if scan.factor > 1.0:
			pause = maxf(1.0, pause / scan.factor)
		_car_cooldown[scan.car] = pause
		# Durchgelaufen (nicht abgerissen): bei einem Agenten entscheidet der Scan
		if is_agent and valid and not lost:
			_agent_cooldown[scan.target] = Config.POLICE_AGENT_SCAN_COOLDOWN
			if notoriety != null and notoriety.police_scan(scan.target, "PATROL CAR"):
				_call_help(scan.car.node.global_position, scan.target)
				_sfx.play_police_at(scan.car.node.global_position)
		return
	_traffic.set_duty(scan.car, 1.5)  # Blaulicht an, solange der Wagen jemanden kontrolliert
	var fade := minf(scan.timer, CAR_SCAN_DURATION - scan.timer) / LASER_FADE
	scan.laser.set_intensity(clampf(fade, 0.0, 1.0))
	scan.laser.update_beam(origin, scan.target.global_position, scan.target.body_height, delta, scan.timer / CAR_SCAN_DURATION)


## Freie Sicht vom Wagendach auf die Brust der Person (keine Gebäude dazwischen).
static func _can_see(car_node: Node3D, person) -> bool:
	var from := car_node.global_position + Vector3.UP * CAR_EMITTER_HEIGHT
	var to: Vector3 = person.global_position + Vector3.UP * person.body_height * 0.6
	var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_BUILDINGS)
	return car_node.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_scanning(car) -> bool:
	for scan in _car_scans:
		if scan.car == car:
			return true
	return _crew_scans.busy(car)


func _is_car_target(person) -> bool:
	for scan in _car_scans:
		if scan.target == person:
			return true
	return _crew_scans.is_target(person)


# ==============================================================================
#  BEAMTE SCANNEN AUS DEM FENSTER (Paket S, crew_scans.gd)
# ==============================================================================

## PoliceCrews (main.police_crews) oder null – ohne den Knoten (SW2_CREWS=0) bleibt alles beim Dachlaser.
func _crews():
	if _crews_ref != null and is_instance_valid(_crews_ref):
		return _crews_ref
	_crews_ref = null
	var host := get_parent()
	var node: Variant = host.get("police_crews") if host != null else null
	if node is Node and is_instance_valid(node) and (node as Node).has_method("crew_inside"):
		_crews_ref = node
	return _crews_ref


## So viele Beamte sitzen in diesem Streifenwagen (0 ohne PoliceCrews).
func _crew_inside(car) -> int:
	var c = _crews()
	return int(c.call("crew_inside", car)) if c != null else 0


## Wen scannt ein Beamter dieses Wagens? crew_scans.choose: nur in SEINEM Kegel, Agenten zuerst (Laute immer, sonst
## Zufallskontrolle × Auffälligkeit), dann der auffälligste Passant (Stichprobe bei Unauffälligen). Gleiche Vorsiebe wie der
## Dachlaser (keine Polizei/Miliz, kein Gefolge, niemand, der schon gescannt wird).
func _start_officer_scan(car, crew: int) -> void:
	var car_pos: Vector3 = car.node.global_position
	var far := CrewScans.reach_max()
	var agents: Array = []
	if squad != null and notoriety != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: die Agenten aller Trupps
			if _agent_ok(agent, car_pos, false):
				agents.append(agent)
	var people: Array = []
	for person in _crowd.awake:
		if Vector2(person.global_position.x - car_pos.x, person.global_position.z - car_pos.z).length() > far:
			continue
		if person.role in [Config.ROLE_POLICE, Config.ROLE_SOLDIER] or not _still_valid(person) or _is_car_target(person) \
				or person.persuaded_by != null:
			continue
		people.append(person)
	var pick: Dictionary = _crew_scans.choose(car, car.node, crew, agents, people, _loud_agent)
	if pick.is_empty():
		return
	_crew_scans.start(car, car.node, pick, CAR_SCAN_DURATION)
	_traffic.halt(car, 0.6)
	_traffic.set_duty(car, 1.5)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, (pick["target"] as Node3D).global_position, 0.05,
			Config.SFX_TARGET_SCAN_DB - 3.0)


## Lauter Agent: gezogene erkennbare Waffe (bystanders.looks_like_weapon: jedes gezogene Gerät), VERDÄCHTIG oder GESUCHT.
func _loud_agent(agent) -> bool:
	return (agent.weapon_drawn and String(agent.weapon_name) != "") or (notoriety != null and notoriety.stage(agent) >= 1)


## Ein Bild des Fenster-Scans: Wagen steht (halt, nur auf der Geraden möglich), Blaulicht; abgebrochen, wenn der Wagen schläft,
## gestohlen wird oder der Beamte auf diesem Platz nicht mehr drin ist.
func _update_officer_scan(job, delta: float) -> void:
	var car = job.vehicle
	var target = job.target
	var is_agent := _is_agent(target)
	var valid: bool = _agent_scannable(target, false) if is_agent else (_still_valid(target) and not _converted(target))
	var stop: bool = not is_instance_valid(car.node) or car.asleep or car.driver != null or not car.occupants.is_empty() \
		or _crew_inside(car) <= int(job.seat)
	var result := -1 if stop else _crew_scans.step(job, delta, valid)
	if result == 0:
		_traffic.halt(car, 0.4)
		_traffic.set_duty(car, 1.5)
		return
	_end_officer_scan(job, result > 0 and valid)


## Scan beenden (Arm hinein, Scheibe hoch), Pause des Wagens (eigener Würfel). Durchgelaufen bei einem Agenten: notoriety.police_scan
## wie bei der Fußstreife (Banner „POLICE SCAN: …“), erkannt = Beamte in der Nähe greifen an.
func _end_officer_scan(job, done: bool) -> void:
	var car = job.vehicle
	var target = job.target
	_crew_scans.finish(job, done)
	_car_cooldown[car] = _crew_scans.pause_for(float(job.factor))
	if not done or not _is_agent(target):
		return
	_agent_cooldown[target] = Config.POLICE_AGENT_SCAN_COOLDOWN
	if notoriety != null and notoriety.police_scan(target, CrewScans.SOURCE):
		var at: Vector3 = car.node.global_position if is_instance_valid(car.node) else (target as Node3D).global_position
		_call_help(at, target)
		_sfx.play_police_at(at)


## Sichtstrahl des Beamten (Kopf am Fenster) auf die Brust des Ziels – Gebäude blockieren.
func _officer_sees(eye: Vector3, target) -> bool:
	if not is_instance_valid(target) or not (target is Node3D) or not (target as Node3D).is_inside_tree():
		return false
	var to: Vector3 = (target as Node3D).global_position + Vector3.UP * float(target.body_height) * 0.6
	var query := PhysicsRayQueryParameters3D.create(eye, to, Config.LAYER_BUILDINGS)
	return (target as Node3D).get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# ==============================================================================
#  BRÜCKENWACHE (siehe Kopf)
# ==============================================================================

## lookouts.gd beim Elternknoten (main.gd) – null ohne Posten.
func _lookouts():
	if lookouts == null or not is_instance_valid(lookouts):
		lookouts = null
		var host := get_parent()
		var found: Variant = host.get("lookouts") if host != null else null
		if is_instance_valid(found) and found is Node and (found as Node).has_method("claim_patrol_bridge"):
			lookouts = found
	return lookouts


## PAKET BTS (2026-11-24), S2 – RUHE AN DEN STARTPLÄTZEN (Modusspalte start_calm_m, heute ELIMINATION 60 m): Steht ein freier Beamter in
## einem Ruhekreis (crowd.police_free: [[Mitte, Radius], …]), geht er Richtung KARTENMITTE hinaus (Prüfbefund 4: „außen hinaus“ zielte
## auf SANCTUM/STAR PLAZA über den Kartenrand). Kartenmitte = Mittel aller Kreismitten (nur ein Kreis: Vector3.ZERO); Richtung =
## Kreismitte → Kartenmitte (waagerecht), kürzer als 1 m → Kreismitte → Beamter, auch das 0 → FORWARD. Ziel = Mitte + Richtung ·
## (Radius + LEAVE_CALM_MARGIN); liegt es selbst in einem Ruhekreis → false (normales Verhalten, keine Endlosbefehle). Sonst move_to
## (die Navigation des Gehers nimmt den nächsten erreichbaren Punkt), LEAVE_CALM_PAUSE Pause des Beamten, true (keine Kontrolle).
## Ohne Kreise: false ohne Abfrage und ohne Würfel.
const LEAVE_CALM_MARGIN := 8.0
const LEAVE_CALM_PAUSE := 5.0

func _leave_calm(officer) -> bool:
	var zones: Variant = _crowd.get("police_free") if _crowd != null else null
	if not (zones is Array) or (zones as Array).is_empty():
		return false
	var list: Array = zones
	var at: Vector3 = officer.global_position
	var hit := -1
	var mid := Vector3.ZERO
	for i in list.size():
		var zone: Variant = list[i]
		if not (zone is Array) or (zone as Array).size() < 2:
			continue
		var c: Vector3 = (zone as Array)[0]
		var r := float((zone as Array)[1])
		mid += Vector3(c.x, 0.0, c.z)
		if hit < 0 and Vector2(at.x - c.x, at.z - c.z).length_squared() <= r * r:
			hit = i
	if hit < 0:
		return false
	if list.size() < 2:
		mid = Vector3.ZERO
	else:
		mid /= float(list.size())
	var center: Vector3 = (list[hit] as Array)[0]
	var radius := float((list[hit] as Array)[1])
	var dir := Vector3(mid.x - center.x, 0.0, mid.z - center.z)
	if dir.length() < 1.0:
		dir = Vector3(at.x - center.x, 0.0, at.z - center.z)
		if dir.length_squared() < 0.000001:
			dir = Vector3.FORWARD
	else:
		# JAGD+LEBEN (2026-11-24), F2: KÜRZESTER Weg hinaus auf der Kartenseite statt quer durch den Kreis zur Kartenmitte (Probe SANCTUM:
		# freie Beamte liefen nach einem Einsatz bis zu ~100 m durch den Kreis). Steht er auf der Kartenseite (Blick Mitte→Beamter zeigt
		# zur Kartenmitte), geht er gerade hinaus; auf der Randseite quer dazu (nie über den Kartenrand, Prüfbefund 4); genau gegenüber
		# wie bisher zur Kartenmitte.
		var to_mid := dir.normalized()
		var radial := Vector3(at.x - center.x, 0.0, at.z - center.z)
		if radial.length() >= 1.0:
			var rn := radial.normalized()
			var along := rn.dot(to_mid)
			if along >= 0.0:
				dir = rn
			else:
				var side := rn - to_mid * along
				if side.length() >= 0.2:
					dir = side
	dir = dir.normalized()
	var goal := Vector3(center.x, at.y, center.z) + dir * (radius + LEAVE_CALM_MARGIN)
	if _crowd.has_method("in_police_free") and bool(_crowd.call("in_police_free", goal)):
		return false
	officer.move_to(goal)
	_officer_cooldown[officer] = LEAVE_CALM_PAUSE
	return true


## JAGD+LEBEN (2026-11-24), F2 – DER RUHEKREIS GILT FÜR JEDEN FUSSBEAMTEN (PRUEFUNG BTS F2: SANCTUM GO + 45 s zwei Beamte ≤ 60 m an der
## Basis von P1, nächster 22 m). Ursachen im Code (Lauf nicht nachgestellt): (1) nach einer Kontrolle stand der Beamte 10–25 s in
## _officer_cooldown – die Schleife übersprang ihn VOR _leave_calm, und sein eigenes Bummelziel (WALK_TARGET_RADIUS 60 m) führte ihn
## tief in den Kreis; (2) Pausengänger (Mittag/Snack, breaks.gd) sind controlled und galten nie als frei – ein Automat oder eine
## Nudelbar im Kreis zog sie hinein; (3) Kontrollen fingen auch Ziele IM Kreis an, der Beamte folgte hinein (jetzt _target_ok /
## _find_agent). Hier: Wer im Kreis steht, bricht eine Pause ab (breaks.interrupt gibt die Merker zurück) und geht – frei – wie bisher
## über _leave_calm hinaus; der Laufbefehl kommt höchstens alle LEAVE_CALM_PAUSE (_calm_wait). Führt ihn ein anderes System (Kontrolle,
## Einsatz, Gefecht, Besatzung, Zugriff: controlled / in_combat), bleibt er dessen – Polizei, die nach einer Tat kommt, kommt weiter.
## true = steht im Kreis (in diesem Takt keine Kontrolle und keine Brückenwache von hier). Ohne Kreise: false ohne jede Abfrage.
## Modusregel (Spalte start_calm_m) – in Einzel- und Mehrspieler gleich.
var _calm_wait := {}   # Beamter -> Restzeit bis zum nächsten Laufbefehl hinaus

func _calm_hold(officer) -> bool:
	if _crowd == null:
		return false
	var zones: Variant = _crowd.get("police_free")
	if not (zones is Array) or (zones as Array).is_empty() or not _still_valid(officer):
		return false
	if not _crowd.has_method("in_police_free") or not bool(_crowd.call("in_police_free", (officer as Node3D).global_position)):
		return false
	if not officer.in_combat and BreakRoles.on_break(officer):
		var k := BreakRoles.breaks()
		if k != null:
			k.call("interrupt", officer)
	if not _is_free(officer) or _calm_wait.has(officer):
		return true
	if _leave_calm(officer):
		_calm_wait[officer] = LEAVE_CALM_PAUSE
	return true


## JAGD+LEBEN (2026-11-24), F2: Ziel einer Fußkontrolle im Ruhekreis? Dann fängt die Streife dort keine an (sie ginge sonst hinein).
## Ohne Kreise false ohne Abfrage.
func _calm_target(person) -> bool:
	if _crowd == null or not is_instance_valid(person):
		return false
	var zones: Variant = _crowd.get("police_free")
	if not (zones is Array) or (zones as Array).is_empty() or not _crowd.has_method("in_police_free"):
		return false
	return bool(_crowd.call("in_police_free", (person as Node3D).global_position))


## Würfelt, ob dieser freie Beamte jetzt auf eine Brücke geht, und schickt ihn los. true = er geht (keine Kontrolle in diesem Takt).
func _try_bridge_trip(officer) -> bool:
	if _bridge_trips.size() >= BRIDGE_TRIP_MAX or _bridge_gap > 0.0:
		return false
	if _bridge_rng.randf() >= BRIDGE_TRIP_CHANCE:
		return false
	if send_to_bridge(officer):
		return true
	_bridge_gap = BRIDGE_TRIP_RETRY
	return false


## Diesen Beamten JETZT auf den nächsten freien Streifenplatz in reach schicken (ohne Würfel; Prüfungen wie beim Würfeln). Öffentlich
## für Tests und Missionsregeln. false = er darf nicht (gebunden, in Pause …) oder kein Platz/keine Tür in Reichweite.
func send_to_bridge(officer, reach := BRIDGE_TRIP_REACH) -> bool:
	if not is_instance_valid(officer) or not _is_free(officer) or not _bridge_free(officer):
		return false
	var reg = _lookouts()
	if reg == null:
		return false
	var claim: Dictionary = reg.claim_patrol_bridge(officer.global_position, reach)
	if claim.is_empty():
		return false
	var trip := BridgeTrip.new()
	trip.officer = officer
	trip.slot = int(claim["slot"])
	trip.door = claim["door"]
	trip.inside = claim["inside"]
	officer.controlled = true
	officer.move_to(trip.door)
	_bridge_trips.append(trip)
	_bridge_gap = BRIDGE_TRIP_GAP
	bridge_stats["started"] = int(bridge_stats["started"]) + 1
	return true


## Darf dieser Beamte zur Brücke? Frei (_is_free), zu Fuß auf dem Gehweg, nicht in Pause, nicht festgehalten, keine Panik, und
## gehört keinem anderen System (Trupps, Wachen, Zugriff …: BRIDGE_FOREIGN_METAS) – entfernt wird nur ein gewöhnlicher Streifenbeamter.
func _bridge_free(officer) -> bool:
	if officer.hold_still or officer.panic_time > 0.0 or officer.in_vehicle != null or officer.boarding != null:
		return false
	for key: String in BRIDGE_FOREIGN_METAS:
		if officer.has_meta(key):
			return false
	if BreakRoles.on_break(officer):
		return false
	return _on_sidewalk(officer.global_position)


func _update_bridge_trip(trip: BridgeTrip, delta: float) -> void:
	var officer = trip.officer
	if trip.entering:
		# Schon in der Tür: Er geht hinein, was auch passiert (sonst bliebe er halb in der Fassade stehen, sobald die Skriptbahn
		# endet und die Kollision zurückkommt) – nur ein Toter bleibt liegen. Ist der Platz weg, stellt _board_bridge ihn zurück.
		if not is_instance_valid(officer) or officer.is_dead:
			_end_bridge_trip(trip)
			return
		trip.timer += delta
		if not officer.is_on_script_path() or trip.timer > trip.enter_until:
			_board_bridge(trip)
		return
	var reg = _lookouts()
	if not _still_valid(officer) or officer.in_combat or officer.has_meta("storming") or _converted(officer) \
			or officer.panic_time > 0.0 or reg == null or not reg.patrol_slot_ok(trip.slot):
		_end_bridge_trip(trip)
		return
	trip.timer += delta
	var gap := Vector2(officer.global_position.x - trip.door.x, officer.global_position.z - trip.door.z).length()
	if gap <= BRIDGE_DOOR_REACH:
		# Durch die Tür hinein (Skriptbahn ohne Kollision, wie die Bürger des Stadtlebens): erst die Schwelle, dann dahinter
		trip.entering = true
		trip.enter_until = trip.timer + BRIDGE_ENTER_TIMEOUT
		if not officer.follow_script_path(PackedVector3Array([trip.door, trip.inside]), Config.NPC_SPEED):
			_board_bridge(trip)
		return
	if trip.timer > BRIDGE_TRIP_TIMEOUT:
		_end_bridge_trip(trip)
		return
	trip.repath -= delta
	if trip.repath <= 0.0:
		trip.repath = 1.0
		officer.move_to(trip.door)


## Er ist im Haus: Platz oben besetzt (lookouts stellt ihn nach dem Aufstieg hin), der Beamte unten verschwindet und wird bei der Stadt
## nachbestellt (crowd.queue_respawn – die Streife wird nicht weniger).
func _board_bridge(trip: BridgeTrip) -> void:
	_bridge_trips.erase(trip)
	var officer = trip.officer
	if not is_instance_valid(officer):
		_end_bridge_trip(trip)
		return
	var reg = _lookouts()
	# Unterwegs bekehrt (Persuadertron): Er gehört dem Spieler und geht nicht hinein (remove_person nähme ihn ohnehin nicht)
	var boarded: bool = not _converted(officer) and reg != null and reg.patrol_board(trip.slot)
	if not boarded:
		# Platz im selben Augenblick weg (Brücke gefallen): Er steht wieder vor der Tür (höchstens gut einen Meter zurück, selten)
		# und geht seiner Wege
		if officer.is_on_script_path():
			officer.cancel_script_path()
		officer.global_position = trip.door
		_end_bridge_trip(trip)
		return
	bridge_stats["boarded"] = int(bridge_stats["boarded"]) + 1
	if officer.is_on_script_path():
		officer.cancel_script_path()
	BreakRoles.unregister(officer)
	_officer_cooldown.erase(officer)
	_target_cooldown.erase(officer)
	if _crowd.has_method("remove_person"):
		_crowd.remove_person(officer)
	else:
		officer.queue_free()
	if _crowd.has_method("queue_respawn"):
		_crowd.queue_respawn(Config.ROLE_POLICE)


## Gang abgebrochen (oder Platz weg): Platz freigeben, Beamten loslassen – nur, wenn ihn nicht inzwischen ein Zugriff übernommen hat.
func _end_bridge_trip(trip: BridgeTrip) -> void:
	_bridge_trips.erase(trip)
	var reg = _lookouts()
	if reg != null:
		reg.patrol_release(trip.slot)
	bridge_stats["aborted"] = int(bridge_stats["aborted"]) + 1
	var officer = trip.officer
	if not is_instance_valid(officer):
		return
	if not officer.has_meta("storming"):
		officer.controlled = false
	_officer_cooldown[officer] = _bridge_rng.randf_range(Config.POLICE_COOLDOWN.x, Config.POLICE_COOLDOWN.y)


# ==============================================================================
#  AGENTEN KONTROLLIEREN
# ==============================================================================

## Ein Agent, den die Polizei hier kontrollieren darf – oder null. Nur ab und zu (POLICE_AGENT_SCAN_CHANCE), nur
## wer frei und in Sicht auf der Straße steht, und nicht zwei Kontrollen auf denselben Agenten.
## sight_from: Wagenknoten für den Sichttest der Streifenwagen (null = Beamter, Sicht aus Augenhöhe).
## AUFFÄLLIGKEIT: Der Wurf ist POLICE_AGENT_SCAN_CHANCE x Faktor des auffälligsten Kandidaten / attention (attention = der
## Faktor, mit dem der Beamte schon seinen eigenen Wurf gesteigert hat, 1 beim Streifenwagen) – gesamt also genau Faktor x
## alte Rate, nicht Faktor zum Quadrat. Der Auffälligste kommt zuerst dran, bei Gleichstand der Nächste; Rennende sieht der
## Beamte weiter, und jeden nur vor sich im Sichtkegel (Conspicuous.noticed; der Streifenwagen rundum).
func _find_agent(from: Vector3, radius: float, officer, sight_from: Node3D = null, attention := 1.0):
	if squad == null or notoriety == null:
		return null
	var forward := _forward(officer) if officer != null else Vector3.ZERO
	var cands: Array = []   # [Agent, Faktor, Abstand]
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: die Agenten aller Trupps
		# Zu Fuß nur, wer auf dem Gehweg steht: Die Fußstreife läuft nur dort (NAV_LAYER_WALKWAY). Auf der Fahrbahn
		# hielte sie den Agenten fest, ohne je an ihn heranzukommen.
		if not _agent_ok(agent, from, sight_from == null):
			continue
		# JAGD+LEBEN (2026-11-24), F2: die Fußstreife (officer) kontrolliert keinen Agenten im Ruhekreis eines Startplatzes
		if officer != null and _calm_target(agent):
			continue
		var factor := Conspicuous.noticed(agent, from, forward, radius)
		if factor <= 0.0:
			continue
		cands.append([agent, factor, from.distance_to(agent.global_position)])
	if cands.is_empty():
		return null
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and a[2] < b[2]))
	var top: float = cands[0][1]
	if _rng.randf() > minf(Config.POLICE_AGENT_SCAN_CHANCE * top / maxf(attention, 1.0), 1.0):
		return null
	var eye := from + Vector3.UP * 1.6
	for entry in cands:
		var agent = entry[0]
		if sight_from != null:
			if not _can_see(sight_from, agent):
				continue
		elif not _sees(officer, eye, agent):
			continue
		return agent
	return null


## Darf die Polizei diesen Agenten hier überhaupt in Betracht ziehen (ohne Entfernung, Sicht und Wurf)?
func _agent_ok(agent, from: Vector3, on_foot: bool) -> bool:
	if not _agent_scannable(agent, true) or _agent_cooldown.has(agent) or _agent_taken(agent):
		return false
	if _band_gap(agent.global_position, from) > 2.0:
		return false   # auf einer Etage oder einem Dach: dort kommt die Streife nicht hin
	return not (on_foot and not _on_sidewalk(agent.global_position))


## Darf die Polizei diesen Agenten (weiter) scannen? Lebend, auf den Beinen, nicht im Wagen, nicht getarnt – und
## nicht schon gesucht (dann schießt sie ohnehin). fresh: für den Beginn, dazu nicht mitten im Psycho-Anfall.
## Versus 0.9 (E1) (2026-11-22), A19: fresh bei POLICE CHECKS ON CAUSE nur bei Anlass – damit beginnen Fußstreife, Streifenwagen
## und Crew-Scan keine Zufallskontrolle eines unauffälligen Spieler-Agenten (RANDOM, die Vorgabe: immer true).
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt vs_scan_ok.
func _agent_scannable(agent, fresh: bool) -> bool:
	if agent == null or not is_instance_valid(agent) or agent.is_dead or not agent.is_alive() or agent.is_down:
		return false
	# boarding: unterwegs zu einem Wagen – anhalten ließe das Einsteigen auslaufen ("THE CAR IS GONE")
	if agent.in_vehicle != null or agent.boarding != null or agent.displaced or agent.disguise_time > 0.0:
		return false
	if notoriety != null and notoriety.stage(agent) >= 2:
		return false
	if fresh and notoriety != null and not notoriety.scan_ok(agent): return false
	# SCHLEIFT EINE LEICHE (corpse_haul.gd, Nutzerwunsch 2026-10-12): Keine höfliche Kontrolle mit hold_still neben dem Toten –
	# wer das sieht, macht ihn sehr verdächtig bzw. gesucht (notoriety.seen_hauling), nicht kontrollbedürftig. get(): ein
	# Walker ohne das Feld zählt als nicht schleifend.
	if agent.get("hauling") == true:
		return false
	return not (fresh and agent.is_psycho())


func _agent_taken(agent) -> bool:
	for check in _agent_checks:
		if check.agent == agent:
			return true
	return _is_car_target(agent)


## Freie Sicht vom Beamten auf den Agenten (Gebäude blockieren).
func _sees(officer, eye: Vector3, agent) -> bool:
	var to: Vector3 = agent.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(eye, to, Config.LAYER_BUILDINGS)
	return (officer as Node3D).get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _start_agent_check(officer, agent) -> void:
	var check := AgentCheck.new()
	check.officer = officer
	check.agent = agent
	officer.controlled = true   # nur der Beamte; der Agent bleibt Spielfigur, er wird bloß angehalten
	check.serial = int(agent.get("order_serial")) if agent.get("order_serial") != null else 0
	check.last_seen = agent.global_position
	if not agent.hold_still:
		agent.hold_still = true
		check.held = true
	_hurry(check, officer, agent)
	_agent_checks.append(check)
	_sfx.play_police_at(officer.global_position)


func _update_agent_check(check: AgentCheck, delta: float) -> void:
	var officer = check.officer
	var agent = check.agent
	if not _still_valid(officer) or officer.in_combat or officer.has_meta("storming") or _converted(officer) \
			or not _agent_scannable(agent, false):
		_end_agent_check(check)
		return
	check.timer += delta
	# KONTROLLE VERWEIGERT: neuer Klickbefehl seit dem Anhalten -> weitergehen lassen, verfolgen
	if not check.fled and agent.get("order_serial") != null and int(agent.order_serial) != check.serial:
		_refused(check)
	if check.fled and _pursue(check, delta):
		return   # verloren oder aufgegeben (beendet), oder er sucht gerade an der letzten Stelle
	var offset: Vector3 = officer.global_position - agent.global_position
	offset.y = 0.0
	match check.state:
		State.APPROACH:
			check.repath -= delta
			if offset.length() <= AGENT_SCAN_DISTANCE:
				officer.hold_still = true
				check.state = State.SCAN
				check.timer = 0.0
				check.laser = ScanLaser.new()
				add_child(check.laser)
			elif check.timer > AGENT_APPROACH_TIMEOUT and not check.fled:
				_end_agent_check(check)
			elif check.repath <= 0.0:
				check.repath = 0.4
				officer.move_to(agent.global_position + offset.normalized() * (AGENT_SCAN_DISTANCE - 0.8))
		State.SCAN:
			if offset.length() > AGENT_SCAN_BREAK:
				if check.fled:
					# Verfolgung: Laser aus, nachsetzen – eingeholt geht der Scan weiter (im Gehen)
					if check.laser != null and is_instance_valid(check.laser):
						check.laser.queue_free()
					check.laser = null
					check.state = State.APPROACH
					check.timer = 0.0
					officer.hold_still = false
					return
				_end_agent_check(check)   # weggegangen: dem Scan entkommen
				return
			if check.fled:
				# im Gehen scannen: der Beamte bleibt nicht stehen, er geht neben dem Agenten her
				officer.hold_still = false
				check.repath -= delta
				if check.repath <= 0.0:
					check.repath = 0.4
					officer.move_to(agent.global_position + offset.normalized() * (AGENT_SCAN_DISTANCE - 0.8))
			_face(officer, agent.global_position, delta)
			var fade := minf(check.timer, AGENT_SCAN_DURATION - check.timer) / LASER_FADE
			check.laser.set_intensity(clampf(fade, 0.0, 1.0))
			var emitter: Vector3 = officer.global_position + Vector3.UP * officer.body_height * 0.88 \
				+ (agent.global_position - officer.global_position).normalized() * 0.3
			check.laser.update_beam(emitter, agent.global_position, agent.body_height, delta,
				check.timer / AGENT_SCAN_DURATION)
			if check.timer >= AGENT_SCAN_DURATION:
				_agent_cooldown[agent] = Config.POLICE_AGENT_SCAN_COOLDOWN
				var identified: bool = notoriety != null and notoriety.police_scan(agent, "POLICE")
				_end_agent_check(check)
				if identified:
					_call_help(officer.global_position, agent)
					if npc_combat != null and _still_valid(officer):
						npc_combat.provoke(officer, agent)


## Der Agent geht trotz Anruf weiter: loslassen (nur was WIR halten), VERDÄCHTIG, Ruf und Eiltempo des Beamten.
func _refused(check: AgentCheck) -> void:
	check.fled = true
	check.chase = 0.0
	var agent = check.agent
	var officer = check.officer
	if check.held and is_instance_valid(agent):
		agent.hold_still = false
		check.held = false
	if is_instance_valid(officer):
		officer.hold_still = false
		if not check.hurry:
			check.hurry = true
			check.pace = officer.speed_factor
			officer.speed_factor = Config.POLICE_HURRY_PACE
		_sfx.play_police_at(officer.global_position)
	if notoriety != null and notoriety.has_method("fled_check"):
		notoriety.fled_check(agent, "POLICE", true)


## Verfolgung nach verweigerter Kontrolle. true = dieser Takt ist erledigt (verloren/aufgegeben oder Suche an der letzten
## Stelle) – sonst läuft der gewöhnliche Ablauf (nachsetzen, im Gehen scannen).
func _pursue(check: AgentCheck, delta: float) -> bool:
	var officer = check.officer
	var agent = check.agent
	check.chase += delta
	if check.chase > PURSUE_TIMEOUT:
		_escaped(check)
		return true
	var space := (officer as Node3D).get_world_3d().direct_space_state
	var car_nodes: Array = []
	if _traffic != null:
		for car in _traffic.awake:
			if car != null and is_instance_valid(car.node):
				car_nodes.append(car.node)
	var far: bool = (officer as Node3D).global_position.distance_to(agent.global_position) > PURSUE_RANGE
	if not far and not Vision.hidden_from(officer, agent, space, _crowd.awake, car_nodes):
		check.hidden = 0.0
		check.searching = -1.0
		check.last_seen = agent.global_position
		return false
	check.hidden += delta
	if check.hidden < LOSE_TIME and not far:
		return false   # kurz verdeckt: weiter hinterher (er weiß noch, wohin)
	# Verloren: zur letzten Stelle, dort umsehen, dann aufgeben
	if check.laser != null and is_instance_valid(check.laser):
		check.laser.queue_free()
	check.laser = null
	check.state = State.APPROACH
	if check.searching < 0.0:
		check.searching = SEARCH_TIME
		officer.hold_still = false
		officer.move_to(check.last_seen)
	check.searching -= delta
	if check.searching <= 0.0:
		_escaped(check)
	return true


## Entkommen: Kontrolle beendet, eine Weile Ruhe vor DIESER Kontrolle (der Verdacht bleibt).
func _escaped(check: AgentCheck) -> void:
	var agent = check.agent
	_end_agent_check(check)
	if is_instance_valid(agent):
		_agent_cooldown[agent] = Config.POLICE_AGENT_SCAN_COOLDOWN


func _end_agent_check(check: AgentCheck) -> void:
	_agent_checks.erase(check)
	if check.laser != null and is_instance_valid(check.laser):
		check.laser.queue_free()
	var officer = check.officer
	_relax(check, officer)
	if is_instance_valid(officer):
		if not officer.has_meta("storming"):
			officer.hold_still = false
			officer.controlled = false
		_officer_cooldown[officer] = _rng.randf_range(Config.POLICE_COOLDOWN.x, Config.POLICE_COOLDOWN.y)
	if check.held and is_instance_valid(check.agent):
		check.agent.hold_still = false   # weiter zum alten Laufziel
	if is_instance_valid(check.agent) and not _agent_cooldown.has(check.agent):
		_agent_cooldown[check.agent] = Config.POLICE_AGENT_SCAN_COOLDOWN * 0.3   # abgebrochen: bald wieder


## Enttarnt: Beamte in der Nähe greifen den Agenten an (die Stufe GESUCHT macht den Rest der Stadt scharf).
func _call_help(at: Vector3, agent) -> void:
	if npc_combat == null:
		return
	for person in _crowd.awake:
		if person.role != Config.ROLE_POLICE or not _still_valid(person) or _converted(person):
			continue
		if person.global_position.distance_to(at) <= HELP_RANGE:
			npc_combat.provoke(person, agent)


## shove: zum Abschluss zu Boden stoßen (Schikane).
func _end_check(check: Check, shove: bool) -> void:
	_checks.erase(check)
	if check.laser != null:
		check.laser.queue_free()
	var officer = check.officer
	var target = check.target
	_relax(check, officer)
	# Freigeben, solange er LEBT – auch wenn er gerade liegt, betäubt ist oder als Psycho losrennt (_still_valid
	# ist dann falsch). Sonst blieben hold_still und controlled für immer stehen.
	var alive: bool = is_instance_valid(target) and not target.is_dead
	if alive and _converted(target):
		# Bekehrt: festhalten und steuern darf die Kontrolle ihn nicht mehr. pedestrian.persuade setzt beides
		# selbst schon zurück – hier nur, damit diese Kontrolle garantiert nichts von sich zurücklässt.
		# hands_up bleibt UNBERÜHRT: Während convert_time hält er die Arme hoch, und das beendet pedestrian.gd
		# selbst. Kein Stoß, keine Sperrzeit – er ist kein Passant mehr.
		target.hold_still = false
		target.controlled = false
	elif alive:
		target.hands_up = false
		target.hold_still = false
		target.controlled = false
		_target_cooldown[target] = TARGET_COOLDOWN
		if shove and _still_valid(target) and _still_valid(officer):
			var push: Vector3 = target.global_position - officer.global_position
			push.y = 0.0
			target.knock_down(push.normalized() * SHOVE_PUSH_SPEED, 1.8)
			_sfx.play_police_at(officer.global_position)
	if is_instance_valid(officer):
		# ... aber die Steuerung nur zurückgeben, wenn sie noch dieser Kontrolle gehört: Hat ein Zugriff den
		# Beamten mitten in der Kontrolle übernommen (police_response._enlist, Merkmal "storming"), löschte
		# controlled = false hier dessen Steuerung - und pedestrian.gd zerrte mit einem eigenen Laufziel am
		# selben Mann, während der Zugriff ihn zur Tür schickt.
		if not officer.has_meta("storming"):
			officer.hold_still = false
			officer.controlled = false
		_officer_cooldown[officer] = _rng.randf_range(Config.POLICE_COOLDOWN.x, Config.POLICE_COOLDOWN.y)


## Frei für eine Kontrolle – als Beamter wie als Kontrollierter. Gefolgsleute nie: Ein bekehrter Polizist, der
## hinter dem Trupp herläuft, fing sonst Personenkontrollen an und bliebe dafür stehen (controlled/hold_still).
func _is_free(person) -> bool:
	return _still_valid(person) and not person.controlled and not person.in_combat and person.persuaded_by == null


## Vom Persuadertron bekehrt? (Die Figur gehört dann dem Spieler, siehe pedestrian.persuaded_by.)
static func _converted(person) -> bool:
	return is_instance_valid(person) and person.persuaded_by != null


static func _still_valid(person) -> bool:
	return is_instance_valid(person) and not person.is_down and not person.is_dead and not person.displaced \
		and not person.asleep and not person.is_psycho()


## Nur auf dem Bürgersteig kontrollieren – auf dem Zebrastreifen würde die Kontrolle den Verkehr aufhalten.
## Freie Karte: GroundIndex.is_walkway ohne Zebrastreifen (Gehweg, Pflaster, Hausflächen, freier Boden).
static func _on_sidewalk(pos: Vector3) -> bool:
	var ground = FreeformRuntime.ground_index()
	if ground != null:
		return ground.is_walkway(pos.x, pos.z, false)
	var half := Config.SIDEWALK_SIZE / 2.0 - 0.5
	var local_x := pos.x - roundf(pos.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var local_z := pos.z - roundf(pos.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	return (absf(local_x) < half and absf(local_z) < half) or StreetLayout.covered(pos)   # geschlossene Straße = Gehweg


static func _face(person: Node3D, point: Vector3, delta: float) -> void:
	var to_point := point - person.global_position
	if to_point.length_squared() < 0.01:
		return
	person.rotation.y = lerp_angle(person.rotation.y, atan2(-to_point.x, -to_point.z), 6.0 * delta)


static func _count_down(timers: Dictionary, delta: float) -> void:
	for key in timers.keys():
		if not is_instance_valid(key):
			timers.erase(key)
			continue
		timers[key] -= delta
		if timers[key] <= 0.0:
			timers.erase(key)


## Höhenabstand zweier Punkte für Höhenbänder ("dieselbe Etage?"): mit Gelände jeweils über dem Boden darunter
## gemessen (Terrain.ground_at – ein Hang ist keine andere Etage, eine Etage im Haus zählt ab dessen ebener Fläche),
## ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))
