extends Node
## sweep_scans.gd – SCANS BEIM ABSUCHEN (Nutzerwunsch 2026-10-11: „Jeder Trupp, der nur die Gegend absucht, geht zu jedem in
## seinem Sichtfeld hin und scannt denjenigen. Haben meine Agents Waffen außer Messer, wird das Feuer eröffnet.“)
## Gemeinsamer Baustein für die Absuch-Trupps der Zentralen (faction_squads, Mission.SWEEP nach einem Leichenfund) und die
## absuchenden Missionswachen (mission_runner._sweep). Ablauf wie die Fußstreife (police_patrol.gd): hingehen, anhalten
## (Passant: Hände hoch; Agent: nur stehen bleiben, sein Laufziel bleibt), Laser von Kopf bis Fuß (scan_laser.gd), danach
## meldet on_done(scanner, target, finished, armed) dem Auftraggeber das Ergebnis – der eröffnet das Feuer.
## WEN: find_target sucht, wen der Absuchende in seinem SICHTKEGEL frei sieht (Vision: Kegel, Sichtstrahl), bis SCAN_RANGE,
## auf derselben Etage, im Haus nur nah (visible_inside): Agenten zu Fuß und unbewaffnete Passanten. Jeder wird nur einmal je
## REMEMBER Sekunden gescannt (alle Absuchenden zusammen), nach einem Abbruch ABORT_REMEMBER lang nicht. Gefolgsleute,
## Bewaffnete, Figuren unter fremder Steuerung, Fliehende und einsteigende Agenten nicht.
## WAFFEN AUSSER MESSER (armed_beyond_knife): jede getragene Waffe der Art „waffe“ (weapons.gd) außer den verdeckten
## (weapon_stats "concealed": der Molecular Dissolver) – auch weggesteckt, auch nicht gewählt. Ausrüstung (Persuadertron,
## Clone Shield, Medikit, Razor Wire …) zählt nicht. Getarnte Agenten (Clone Shield) täuschen auch diesen Scanner.
## STEUERUNG: Der Absuchende trägt währenddessen das Meta "sweep_scanning" – faction_squads nimmt ihn aus der Formation,
## mission_runner führt ihn nicht (_busy). controlled stellt der Scan selbst und gibt am Ende den alten Wert zurück.

const Config = preload("res://scripts/config.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Bystanders = preload("res://scripts/characters/bystanders.gd")
## Multiplayer Stufe 0 (2026-11-17): Die Razzia sucht unter den Agenten ALLER Trupps (Squads.all_agents; mit einem Trupp
## dieselben Agenten in derselben Reihenfolge). _squad bleibt als „System aktiv“-Wache.
const Squads = preload("res://scripts/net/squads.gd")

const SCAN_RANGE := 12.0         # so weit sucht sich ein Absuchender jemanden zum Scannen (waagerecht)
const BAND := 2.5                # mehr Höhenunterschied = andere Etage
const APPROACH_TIMEOUT := 12.0   # kommt er nicht hin, gibt er auf
const SCAN_DISTANCE := 2.2       # ab hier wird ein Passant gescannt (wie police_patrol)
const AGENT_SCAN_DISTANCE := 1.8 # ... ein Agent (Nutzer 2026-10-12: „2 Meter“ – wie police_patrol)
const SCAN_TIME := 2.4           # so lange läuft der Laser
const BREAK_DISTANCE := 6.0      # entfernt sich ein Passant im Scan so weit (weggestoßen), reißt er ab
const AGENT_BREAK_DISTANCE := 2.0   # ... ein Agent: über 2 m reißt der Scan ab (verweigert: aufschließen, weiterscannen)
## KONTROLLE VERWEIGERN (Nutzer 2026-10-12, Vorschläge 1 + 2): Ein neuer Klickbefehl (agent.order_serial) löst den angehaltenen
## Agenten. Er geht weiter, ist VERDÄCHTIG (notoriety.fled_check, Banner „AGENT n FLED A <source> CHECK“), der Absuchende folgt
## im Eiltempo (HURRY_PACE) und scannt im Gehen fertig, sobald er wieder auf 2 m dran ist. Verliert er ihn (Vision.hidden_from:
## Hausecke, drinnen, hinter einem Wagen, in einer Menge – LOSE_TIME lang – oder weiter als PURSUE_RANGE), sucht er SEARCH_TIME
## an der letzten Stelle und gibt auf (wie jeder Abbruch: ABORT_REMEMBER Ruhe).
const HURRY_PACE := 1.7          # Tempofaktor des Verfolgers (wie Config.POLICE_HURRY_PACE)
const LOSE_TIME := 2.0
const PURSUE_RANGE := 12.0
const SEARCH_TIME := 4.0
const PURSUE_TIMEOUT := 25.0
const LOOK_EVERY := 0.2          # so oft prüft der Verfolger, ob er ihn noch sieht (Menge, Wagen, Sichtstrahl)
const LASER_FADE := 0.3
const REMEMBER := 120.0          # so lange wird dieselbe Person nicht erneut gescannt
## ABGEBROCHEN (nicht hingekommen, entwischt, Absuchender im Gefecht/Aufzug): so lange Ruhe für dieses Ziel. Ohne die Pause
## wählte ihn derselbe Absuchende 0,5 s später wieder – ein unerreichbarer Agent stünde (hold_still) das ganze Absuchen fest.
const ABORT_REMEMBER := 30.0
const MAX_JOBS := 8              # gleichzeitig in der ganzen Stadt

class Job:
	var scanner
	var target
	var on_done: Callable
	var scanning := false
	var timer := 0.0
	var repath := 0.0
	var laser: ScanLaser
	var color := Color()
	var is_agent := false
	var held := false             # WIR halten das Ziel an (hold_still) – nur dann geben wir es frei
	var target_controlled := false   # Passant: controlled vor dem Scan
	var scanner_controlled := false  # Absuchender: controlled vor dem Scan
	var source := "SECURITY"      # wer kontrolliert (Banner „FLED A … CHECK“; "POLICE" = die Polizei)
	var serial := 0               # agent.order_serial beim Anhalten – ein neuer Klickbefehl = verweigert
	var fled := false
	var visible := true           # sah ihn bei der letzten Prüfung (LOOK_EVERY)
	var look := 0.0
	var hidden := 0.0             # Sekunden aus den Augen
	var last_seen := Vector3.ZERO
	var searching := -1.0         # >= 0: sucht an last_seen (Restzeit)
	var chase := 0.0
	var pace := 1.0               # Tempofaktor des Absuchenden vor dem Eiltempo
	var hurried := false

var _squad          # Trupp des Spielers (agents)
var _crowd
var _interiors      # building_interiors.gd: im Haus nur nah (visible_inside), null = keine Innenräume
var _jobs: Array[Job] = []
## Von main.gd nachgereicht: Aufmerksamkeit (Kontrolle verweigert) und Verkehr (hinter einem Wagen abtauchen).
var notoriety
var traffic
var _busy := {}     # Person (Absuchender oder Ziel) -> Job
var _scanned := {}  # Person -> Restzeit (REMEMBER bzw. ABORT_REMEMBER)


func _init() -> void:
	name = "SweepScans"


## interiors: ohne Angabe die Innenräume von main.gd (Elternknoten, dort steht "interiors" vor diesem Aufbau schon fest).
func setup(squad, crowd, interiors = null) -> void:
	_squad = squad
	_crowd = crowd
	_interiors = interiors
	if _interiors == null and get_parent() != null:
		_interiors = get_parent().get("interiors")


func _exit_tree() -> void:
	for job: Job in _jobs.duplicate():
		_end(job, false)


## Ist diese Figur gerade in einem Scan (als Absuchender oder als Gescannter)?
func busy(person) -> bool:
	return _busy.has(person)


## Wen sieht der Absuchende, den er scannen sollte? Der Nächste in seinem Kegel (bis SCAN_RANGE, gleiche Etage) mit freier
## Sicht – Agenten zu Fuß und unbewaffnete Passanten, noch nicht gescannt, nicht schon in einem Scan. null = niemand.
## Wer im Haus steht, ist von draußen nur bis INDOOR_SIGHT zu sehen (visible_inside – dieselbe Regel wie npc_combat).
## Billig zuerst: Abstand und Etage, dann die Personenregeln, Kegel und Innenraum, ein Sichtstrahl nur für den Nächsten.
## Bei den Passanten kommt der Abstand VOR _person_ok: Die Schleife läuft je Absuchendem alle SWEEP_SCAN_TICK über alle
## wachen Figuren der Stadt (crowd.awake), und fast alle sind weiter als SCAN_RANGE weg.
## accept (optional): Zusatzregel des Auftraggebers je Kandidat, true = darf gescannt werden (police_response: nur wen ein
## Beamter zu Fuß erreicht – Gehweg, nicht im Haus). Läuft erst nach Abstand, Etage, Kegel und Innenraum, also selten. Ein
## abgelehnter Nächster versperrt so nicht den Blick auf einen erreichbaren Weiteren.
func find_target(scanner, accept := Callable()):
	if _squad == null or _crowd == null or _jobs.size() >= MAX_JOBS or not _scanner_ok(scanner):
		return null
	var from: Vector3 = (scanner as Node3D).global_position
	var look := Vision.eye_dir(scanner)
	var best = null
	# HÖHE (vision.gd, Nutzer 2026-10-21): wer höher steht, sieht weiter – auch beim Absuchen (Vision.sees unten ebenso)
	var reach := Vision.reach_at(from, SCAN_RANGE)
	var best_d2 := reach * reach
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: die Agenten aller Trupps
		if _agent_ok(agent):
			var at: Vector3 = agent.global_position
			var d2 := _flat_sq(from, at)
			if d2 < best_d2 and absf(at.y - from.y) <= BAND and Vision.in_cone(scanner, at, look) \
					and _inside_ok(agent, scanner, d2) and (not accept.is_valid() or bool(accept.call(agent))):
				best_d2 = d2
				best = agent
	for person in _crowd.awake:
		var at: Vector3 = person.global_position
		var d2 := _flat_sq(from, at)
		if d2 >= best_d2 or absf(at.y - from.y) > BAND or person == scanner or not _person_ok(person):
			continue
		if Vision.in_cone(scanner, at, look) and _inside_ok(person, scanner, d2) \
				and (not accept.is_valid() or bool(accept.call(person))):
			best_d2 = d2
			best = person
	if best == null:
		return null
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	if not Vision.sees(scanner, best.presence_point() if best.has_method("presence_point") else best.global_position,
			SCAN_RANGE + Config.VISION_EYE, space, null, null, false):
		return null
	return best


## Scan beginnen: Der Absuchende geht hin, das Ziel bleibt stehen. on_done(scanner, target, finished: bool, armed: bool) –
## finished = der Laser lief ganz durch, armed = ein Agent mit Waffen außer Messer (dann eröffnet der Auftraggeber das Feuer).
## source: wer kontrolliert ("POLICE", "MILITIA" …, Missionswachen "SECURITY") – fürs Banner einer verweigerten Kontrolle.
func start(scanner, target, on_done: Callable, color := Color(0.45, 0.8, 1.0), source := "SECURITY") -> void:
	var job := Job.new()
	job.scanner = scanner
	job.target = target
	job.on_done = on_done
	job.color = color
	job.source = source
	job.is_agent = target.has_method("set_disguised")
	if job.is_agent:
		job.serial = int(target.order_serial) if target.get("order_serial") != null else 0
		job.last_seen = target.global_position
	job.scanner_controlled = scanner.controlled
	scanner.set_meta("sweep_scanning", true)
	scanner.controlled = true
	scanner.facing_override = false
	scanner.post_sway = false
	if job.is_agent:
		if not target.hold_still:
			target.hold_still = true   # angehalten wie bei der Fußstreife – sein Laufziel bleibt
			job.held = true
	else:
		job.target_controlled = target.controlled
		target.controlled = true
		target.hold_still = true
		job.held = true
	_jobs.append(job)
	_busy[scanner] = job
	_busy[target] = job


func _process(delta: float) -> void:
	for key in _scanned.keys():
		var left: float = float(_scanned[key]) - delta
		if left <= 0.0 or not is_instance_valid(key):
			_scanned.erase(key)
		else:
			_scanned[key] = left
	for job: Job in _jobs.duplicate():
		if _jobs.has(job):   # ein on_done kann einen anderen Scan beendet haben (cancel)
			_update(job, delta)


## Laufenden Scan dieses Absuchenden abbrechen (faction_squads: Aufzug, anderer Einsatz) – wie jeder Abbruch: beide frei,
## das Ziel bekommt ABORT_REMEMBER Ruhe, on_done mit finished = false.
func cancel(scanner) -> void:
	var job: Job = _busy.get(scanner)
	if job != null and job.scanner == scanner:
		_end(job, false)


func _update(job: Job, delta: float) -> void:
	var scanner = job.scanner
	var target = job.target
	if not _scanner_ok(scanner) or not _target_ok(job):
		_end(job, false)
		return
	job.timer += delta
	# KONTROLLE VERWEIGERT: neuer Klickbefehl seit dem Anhalten -> weitergehen lassen, verfolgen
	if job.is_agent and not job.fled and target.get("order_serial") != null and int(target.order_serial) != job.serial:
		_refuse(job)
	if job.fled and _pursue(job, delta):
		return   # verloren/aufgegeben (beendet) oder Suche an der letzten Stelle
	var offset: Vector3 = (scanner as Node3D).global_position - (target as Node3D).global_position
	offset.y = 0.0
	var reach := AGENT_SCAN_DISTANCE if job.is_agent else SCAN_DISTANCE
	if not job.scanning:
		if offset.length() <= reach:
			job.scanning = true
			job.timer = 0.0
			if not job.fled:
				scanner.move_to(scanner.global_position)
			job.laser = ScanLaser.new()
			add_child(job.laser)
			job.laser.set_color(job.color)
		elif job.timer > (PURSUE_TIMEOUT if job.fled else APPROACH_TIMEOUT):
			_end(job, false)
		else:
			job.repath -= delta
			if job.repath <= 0.0:
				job.repath = 0.4
				scanner.move_to(target.global_position + offset.normalized() * (reach - 0.6))
		return
	if offset.length() > (AGENT_BREAK_DISTANCE if job.is_agent else BREAK_DISTANCE):
		if job.fled:
			# entwischt aus den 2 m: Laser aus, aufschließen – eingeholt geht der Scan von vorn los (im Gehen)
			if job.laser != null and is_instance_valid(job.laser):
				job.laser.queue_free()
			job.laser = null
			job.scanning = false
			job.timer = 0.0
			return
		_end(job, false)   # weggegangen: dem Scan entkommen
		return
	if job.fled:
		job.repath -= delta
		if job.repath <= 0.0:
			job.repath = 0.4
			scanner.move_to(target.global_position + offset.normalized() * (reach - 0.6))   # im Gehen nebenher
	scanner.facing_override = true
	scanner.face_point = target.global_position
	if not job.is_agent:
		target.hands_up = true
		target.facing_override = true
		target.face_point = scanner.global_position
	var fade := minf(job.timer, SCAN_TIME - job.timer) / LASER_FADE
	job.laser.set_intensity(clampf(fade, 0.0, 1.0))
	var emitter: Vector3 = scanner.global_position + Vector3.UP * float(scanner.body_height) * 0.88 \
		+ (target.global_position - scanner.global_position).normalized() * 0.3
	job.laser.update_beam(emitter, target.global_position, float(target.body_height), delta, job.timer / SCAN_TIME)
	if job.timer >= SCAN_TIME:
		_end(job, true)


## Der Agent geht trotz Anruf weiter: loslassen, VERDÄCHTIG, Eiltempo des Absuchenden.
func _refuse(job: Job) -> void:
	job.fled = true
	job.chase = 0.0
	var target = job.target
	var scanner = job.scanner
	if job.held and is_instance_valid(target):
		target.hold_still = false
		job.held = false
	if is_instance_valid(scanner) and not job.hurried:
		job.hurried = true
		job.pace = float(scanner.speed_factor)
		scanner.speed_factor = HURRY_PACE
	if notoriety != null and notoriety.has_method("fled_check"):
		notoriety.fled_check(target, job.source, job.source == "POLICE")


## Verfolgung nach verweigerter Kontrolle. true = dieser Takt ist erledigt (verloren/aufgegeben oder Suche an der letzten
## Stelle) – sonst läuft der gewöhnliche Ablauf (aufschließen, im Gehen scannen).
func _pursue(job: Job, delta: float) -> bool:
	var scanner = job.scanner
	var target = job.target
	job.chase += delta
	if job.chase > PURSUE_TIMEOUT:
		_end(job, false)
		return true
	job.look -= delta
	if job.look <= 0.0:
		job.look = LOOK_EVERY
		var far: bool = (scanner as Node3D).global_position.distance_to(target.global_position) > PURSUE_RANGE
		job.visible = not far and not Vision.hidden_from(scanner, target, _space(), _crowd.awake, _car_nodes(), _interiors)
	if job.visible:
		job.hidden = 0.0
		job.searching = -1.0
		job.last_seen = target.global_position
		return false
	job.hidden += delta
	if job.hidden < LOSE_TIME:
		return false   # kurz verdeckt: weiter hinterher
	# Verloren: zur letzten Stelle, dort umsehen, dann aufgeben
	if job.laser != null and is_instance_valid(job.laser):
		job.laser.queue_free()
	job.laser = null
	job.scanning = false
	if job.searching < 0.0:
		job.searching = SEARCH_TIME
		scanner.move_to(job.last_seen)
	job.searching -= delta
	if job.searching <= 0.0:
		_end(job, false)
	return true


func _space() -> PhysicsDirectSpaceState3D:
	return get_viewport().world_3d.direct_space_state if get_viewport() != null else null


func _car_nodes() -> Array:
	var nodes: Array = []
	if traffic != null:
		for car in traffic.awake:
			if car != null and is_instance_valid(car.node):
				nodes.append(car.node)
	return nodes


## Scan beenden: Laser weg, beide freigeben (nur was WIR gesetzt haben), Ergebnis melden. Nur einmal je Job (cancel aus
## einem on_done heraus, _exit_tree).
func _end(job: Job, finished: bool) -> void:
	if not _jobs.has(job):
		return
	_jobs.erase(job)
	if job.laser != null and is_instance_valid(job.laser):
		job.laser.queue_free()
	var scanner = job.scanner
	var target = job.target
	if _busy.get(scanner) == job:
		_busy.erase(scanner)
	if _busy.get(target) == job:
		_busy.erase(target)
	if is_instance_valid(scanner):
		if scanner.has_meta("sweep_scanning"):
			scanner.remove_meta("sweep_scanning")
		scanner.facing_override = false
		if scanner.persuaded_by == null:
			scanner.controlled = job.scanner_controlled
		if job.hurried and is_equal_approx(float(scanner.speed_factor), HURRY_PACE):
			scanner.speed_factor = job.pace   # Eiltempo der Verfolgung zurückgeben (nur wenn es noch unseres ist)
	var alive: bool = is_instance_valid(target) and not target.is_dead
	if alive and job.held:
		target.hold_still = false
		if not job.is_agent:
			target.hands_up = false
			target.facing_override = false
			if target.persuaded_by == null:
				target.controlled = job.target_controlled
	if alive:
		_scanned[target] = REMEMBER if finished else ABORT_REMEMBER   # abgebrochen: nicht sofort wieder (ABORT_REMEMBER)
	var armed: bool = finished and alive and job.is_agent and armed_beyond_knife(target)
	if job.on_done.is_valid():
		job.on_done.call(scanner, target, finished, armed)


## Trägt der Agent eine Waffe außer dem Messer (verdeckt: Molecular Dissolver)? Getarnt nie (Clone Shield täuscht den Scanner).
## Dieselbe Regel wie jeder andere Scan (bystanders.scan_betrays – das ganze Gepäck, Nutzer 2026-10-12).
static func armed_beyond_knife(agent) -> bool:
	return Bystanders.scan_betrays(agent)


func _scanner_ok(p) -> bool:
	return p != null and is_instance_valid(p) and not p.is_dead and not p.is_down and not p.displaced \
		and not p.asleep and p.in_vehicle == null and p.persuaded_by == null and not p.in_combat and p.panic_time <= 0.0


func _target_ok(job: Job) -> bool:
	var t = job.target
	if t == null or not is_instance_valid(t) or t.is_dead or t.is_down or t.displaced or t.in_vehicle != null:
		return false
	if job.is_agent:
		# steigt er ein, geht er (wie police_patrol._agent_scannable) – ebenso, sobald er eine Leiche schleift (corpse_haul.gd):
		# Klick auf die Leiche = Kontrolle verweigert, er packt zu; die Polizei bricht dann ab, das Absuchen jetzt auch
		return t.is_alive() and t.boarding == null and t.get("hauling") != true
	return t.persuaded_by == null and not t.in_combat and t.panic_time <= 0.0


## Wie police_patrol._agent_scannable: nicht unterwegs zu einem Wagen (anhalten ließe das Einsteigen auslaufen – „THE CAR
## IS GONE“) und nicht mitten im Psycho-Anfall.
## Nicht, wer eine Leiche schleift (corpse_haul.gd, walker.hauling): kein Scan mit hold_still neben dem Toten – gesehen zählt
## dort notoriety.seen_hauling (sehr verdächtig, vor der Polizei gesucht).
## Versus 0.9 (E1) Nacharbeit (2026-11-22), A19: bei POLICE CHECKS ON CAUSE nur Spieler-Agenten MIT Anlass – ohne Anlass kein
## Absuch-Scan, kein hold_still und damit auch kein on_done (Feuer, Jagd). Gilt für alle Absuchenden (Beamte am Tatort,
## Absuch-Trupps der Zentralen, Missionswachen).
## EIN REGELWERK (E-R) (2026-11-23), M10: notoriety.scan_ok statt „versus_calm and not vs_scan_ok“ – RANDOM (Vorgabe): immer true, wie bisher.
func _agent_ok(agent) -> bool:
	if notoriety != null and not notoriety.scan_ok(agent): return false
	return agent != null and is_instance_valid(agent) and agent.is_alive() and not agent.is_down and not agent.displaced \
		and agent.in_vehicle == null and agent.boarding == null and not agent.is_psycho() and not agent.hold_still \
		and not _busy.has(agent) and not _scanned.has(agent) and agent.get("hauling") != true


## Im Haus nur nah (Vision.sees mit interiors): Steht die Figur in einem Gebäude, sieht man sie von draußen nur bis
## INDOOR_SIGHT – von drinnen (dasselbe Haus) immer.
func _inside_ok(target, scanner, d2: float) -> bool:
	return _interiors == null or not is_instance_valid(_interiors) or _interiors.visible_inside(target, scanner, sqrt(d2))


func _person_ok(person) -> bool:
	if _busy.has(person) or _scanned.has(person) or not Vision.can_witness(person) or Vision.armed(person):
		return false
	return not person.controlled and not person.hold_still and not person.in_combat and person.panic_time <= 0.0 \
		and not person.has_meta("mission_unit")


static func _flat_sq(a: Vector3, b: Vector3) -> float:
	var dx := a.x - b.x
	var dz := a.z - b.z
	return dx * dx + dz * dz
