extends "res://scripts/characters/persuade_orders.gd"
## clone_orders.gd – CLONE SHIELD im Nahkontakt (Wunsch 2026-09-26: „ein Scanner, mit dem man nah an die Zielperson
## rangeht; der Agent bekommt das Aussehen des Opfers – orientier dich am Persuadertron“).
##
## ABLAUF: Rechtsklick auf eine Person mit einem Clone Shield in der Auswahl (combat.set_trigger -> _request_clone)
## schickt EINEN Agenten hin – derselbe Laufauftrag wie beim Persuadertron (persuade_orders.gd, von dem hier geerbt
## wird: Nachführen, Etagen, Zeitlimit, Abbruch per Linksklick, Gerät erst auf den letzten Metern ziehen). Dicht
## davor bleibt er stehen und TASTET die Person ab: der Scan-Laser der Polizei (scan_laser.gd), hier mintgrün, fährt
## SCAN_TIME Sekunden an ihr auf und ab, während sie stillsteht. Danach übernimmt combat.clone_now: eine Ladung
## verbrauchen, den Körper kopieren (agent.wear_clone), Tarnzeit setzen, Hologramm-Flackern (clone_fx.gd).
##
## WÄHREND DES SCANS: Das Opfer steht still (hold_still wie bei der Polizeikontrolle, police_patrol.gd) – nur wenn
## es nicht schon von etwas anderem festgehalten wurde, und nur das wird am Ende wieder freigegeben. Der Agent hält
## das Gerät erhoben auf sie gerichtet. Abgebrochen wird wie beim Laufauftrag (Linksklick, Gerät weggesteckt oder
## gewechselt, Agent tot/liegt/im Wagen, Ziel tot/weg/im Wagen). Kommt die Person trotzdem weiter als SCAN_BREAK
## weg (weggestoßen, Aufzug), läuft der Agent ihr wieder nach und fängt von vorn an.
##
## Anders als beim Persuadertron darf man JEDEN lebenden Menschen klonen, auch Polizei, Miliz, Gefolgsleute –
## das Gerät kopiert nur die Hülle, es muss niemanden überzeugen.
##
## BEIM KLONEN GESEHEN (Nutzerwunsch 2026-10-11: „wenn jemand mich sieht wie ich jemanden klone gibt es Alarm und meine Tarnung
## ist direkt weg“): Während des Scans schaut _watch alle WATCH_TICK, ob jemand den Agenten SIEHT – Sichtkegel und freie Sicht
## (vision.gd), bis Config.VISION_RANGE; dazu wache Polizeidrohnen (rundum, wie beim Radar-Hack). Das OPFER zählt nicht (es wird
## gerade abgetastet und hält still – sonst ginge Klonen nur noch von hinten), ebenso wenig Trupp, Gefolge und Verbündete der
## Spielerfraktion. Wurde er gesehen, wird der Klon zwar fertig, aber die Tarnung bricht SOFORT (combat.break_disguise) und es
## gibt ALARM (_blown, dasselbe Muster wie hack_orders._witness): bewaffnete Zeugen greifen an (npc_combat.provoke – in einer
## Mission löst eine angreifende feindliche Wache von selbst den Missions-Alarm aus), unbewaffnete fliehen und rufen die Polizei
## (police_response: Streife zum Ort), und der Agent ist mindestens VERDÄCHTIG (notoriety.seen_floor, Grund "clone").
## NUR VON HINTEN ODER BETÄUBT (Nachwunsch 2026-10-11: „Klonen sollte nur noch von hinten und durch KO-Gas möglich sein. Wenn
## ich jemanden von vorn klone, ist direkt Alarm.“): Beim Ansetzen des Scans wird gemessen, wo der Agent vom KÖRPER des
## Opfers aus steht (Vision.front_dot, dieselbe Grenze wie beim Molecular Dissolver: BACK_COS, gut 110° neben der Nase).
## Von vorn oder von der Seite SIEHT das Opfer ihn: Klon ja, Tarnung sofort weg, Alarm – und das Opfer selbst reagiert
## (bewaffnet greift es an, sonst flieht es und ruft die Polizei). Von hinten oder bei einem Betäubten (KO-Gas,
## walker.stunned – combat.clone_check lässt Betäubte zu) sieht es nichts; dann zählen nur fremde Zeugen.
## DAS ORIGINAL SIEHT DEN KLON (Nachwunsch 2026-10-11: „Wenn das Opfer mich sieht, wie ich mit seinem Abbild rumlaufe, ist meine
## Tarnung auch weg“): _watch_originals schaut alle WATCH_TICK für jeden getarnten Agenten, ob sein Vorbild (agent.clone_source)
## ihn sieht – wach (Vision.can_witness: nicht betäubt, nicht liegend), Sichtkegel, freie Sicht, bis VISION_RANGE. Dann:
## Tarnung weg (break_disguise), und das Original reagiert wie ein Zeuge – bewaffnet greift es an, sonst flieht es und ruft
## die Polizei. Banner „AGENT n SPOTTED BY THE ORIGINAL“.

const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")

const SCAN_TIME := 1.3         # so lange tastet der Laser die Person ab (einmal hinunter und wieder hinauf ~ 1,5 s)
const SCAN_BREAK := 2.2        # weiter weg reißt der Scan ab (waagerecht) – Nutzer 2026-10-12: Scanner arbeiten bei 2 m
const SCAN_FADE := 0.15        # Laser blendet so schnell ein
const SCAN_COLOR := Color(0.3, 1.0, 0.7)
const SCAN_SOUND_DB := -6.0
const Vision = preload("res://scripts/characters/vision.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const WATCH_TICK := 0.25       # so oft wird während des Scans geschaut, ob jemand zusieht
const WATCH_RAYS := 12         # Sichtstrahlen je Blick (der Kegel davor kostet keinen)
const DRONE_SIGHT := 20.0      # so weit sieht eine Polizeidrohne den Klon-Scan (wie hack_orders.WITNESS_RANGE)
const ALARM_COLOR := Color(1.0, 0.3, 0.2)
const BACK_COS := -0.34        # front_dot darunter = von hinten (wie weapon_stats molecular_dissolver "back_cos")


## Ein Agent tastet gerade eine Person ab.
class Scan:
	var agent
	var target: Node3D
	var time := 0.0
	var laser: Node3D           # ScanLaser (MeshInstance3D, top_level)
	var held := false           # WIR haben hold_still am Opfer gesetzt (nur das wird am Ende freigegeben)
	var was_controlled := false # war das Opfer schon beim Start gesteuert (Etagenbewohner)?
	var seen := false           # jemand hat beim Klonen zugesehen (_watch) -> nach dem Klon Tarnung weg und Alarm
	var victim_saw := false     # von vorn/seitlich an ein waches Opfer angesetzt: das Opfer selbst hat ihn gesehen
	var watch := 0.0            # bis zum nächsten Blick (WATCH_TICK)


var _scans: Array[Scan] = []
var _original_watch := 0.0   # bis zum nächsten Blick der Vorbilder (_watch_originals)


func _init() -> void:
	name = "CloneOrders"


# ==============================================================================
#  HAKEN (siehe persuade_orders.gd)
# ==============================================================================

## Trägt dieser Agent einen Clone Shield? (Die leere Hand abfangen: WeaponStats.of("") wäre die Uzi.)
static func is_cloner(agent) -> bool:
	if agent == null or not is_instance_valid(agent):
		return false
	var weapon: String = agent.weapon_name
	return weapon != "" and String(WeaponStats.of(weapon).get("kind", "")) == "disguise"


func _carries(agent) -> bool:
	return is_cloner(agent)


func _check(agent, target) -> String:
	return _combat.clone_check(agent, target)


func _mark_color() -> Color:
	return SCAN_COLOR


## Kein Agent kann diese Person klonen. "empty" (keine Ladung mehr) sagt das Banner – außer eine echte Waffe steht
## in der Auswahl, dann wird der Klick wie beim Persuadertron zum Schuss. Alles andere (tot, im Wagen, kein Mensch)
## lässt den Klick als Schuss durch. agents: Gruppe des Befehls (null = Auswahl des lokalen Trupps; Multiplayer Stufe 0, 2026-11-17).
func _refuse(reason: String, agents = null) -> bool:
	if reason == "empty":
		if _group_has_gun(agents):
			return false
		_explain(reason, [] if agents == null else agents)
		return true
	return false


## who (Multiplayer Stufe 3, 2026-11-18): Besitzer der Auskunft (persuade_orders._explain)
func _explain(reason: String, who = null) -> void:
	if reason == "empty":
		_post("CLONE SHIELD EMPTY", who)


## Das Ziel eines Klon-Auftrags ist nicht weg, nur weil es jemandem folgt – kopiert wird auch ein Gefolgsmann.
func _target_gone(order: Order, agent) -> bool:
	var target = order.target   # untypisiert: kann schon freigegeben sein
	if target == null or not is_instance_valid(target):
		return true
	if target.is_dead or target.displaced or target.in_vehicle != null:
		return true
	if target.is_down and not target.stunned():
		return true   # umgestoßen, Ragdoll: weg; betäubt (KO-Gas) bleibt ein Ziel – der leise Weg
	return target.global_position.distance_to(agent.global_position) > LOST


## Angekommen: stehen bleiben, Gerät ziehen und den Scan beginnen.
func _arrive(agent, target: Node3D) -> void:
	agent.move_to(agent.global_position)
	_combat.draw_weapon(agent)
	var why: String = _check(agent, target)
	if why != "":
		_explain(why, agent)
		return
	# Nur aus der Nähe (2 m): Kam der Agent nicht nah genug heran (versperrt, „stecken geblieben“-Ankunft), scannt er nicht
	# aus der Ferne – sonst riss der Scan sofort ab, und der Auftrag liefe endlos neu an
	var gap: Vector3 = target.global_position - agent.global_position
	if Vector2(gap.x, gap.z).length() > SCAN_BREAK:
		_post("TOO FAR TO SCAN", agent)
		return
	_start_scan(agent, target)


# ==============================================================================
#  AUFTRÄGE UND SCANS
# ==============================================================================

## Wird die Person schon abgetastet, bleibt es dabei (wie ein zweiter Klick auf ein laufendes Ziel).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls; null = Auswahl des lokalen Trupps (persuade_orders.request).
func request(target: Node3D, agents = null) -> bool:
	for scan in _scans:
		if scan.target == target:
			return true
	return super(target, agents)


func cancel(agent) -> void:
	super(agent)
	for scan in _scans.duplicate():
		if scan.agent == agent:
			_end_scan(scan)


func has_order(agent) -> bool:
	if super(agent):
		return true
	for scan in _scans:
		if scan.agent == agent:
			return true
	return false


## Auch während des Scans schaut der Agent die Person an (combat._persuade_focus).
func target_of(agent):
	for scan in _scans:
		if scan.agent == agent:
			return scan.target if is_instance_valid(scan.target) else null
	return super(agent)


## Wird dieser Mensch gerade abgetastet? (Zielanzeige: „being scanned“.)
func is_scanning(target) -> bool:
	for scan in _scans:
		if scan.target == target:
			return true
	return false


func _process(delta: float) -> void:
	super(delta)
	_original_watch -= delta
	if _original_watch <= 0.0:
		_original_watch = WATCH_TICK
		_watch_originals()
	if _scans.is_empty():
		return
	for scan in _scans.duplicate():
		_update_scan(scan, delta)


func _start_scan(agent, target: Node3D) -> void:
	var scan := Scan.new()
	scan.agent = agent
	scan.target = target
	var laser := ScanLaser.new()
	laser.set_color(SCAN_COLOR)
	_combat.add_child(laser)
	scan.laser = laser
	scan.was_controlled = bool(target.get("controlled"))
	# Von vorn oder von der Seite an ein waches Opfer: Es sieht den Agenten (gemessen beim Ansetzen, bevor es sich umdreht)
	var knocked_out: bool = target.has_method("stunned") and target.stunned()
	scan.victim_saw = not knocked_out and Vision.front_dot(target, agent.global_position) > BACK_COS
	scan.seen = scan.victim_saw
	if not target.hold_still:
		target.hold_still = true   # still halten wie bei der Polizeikontrolle
		scan.held = true
	# Gerät erhoben auf die Person richten (sonst hängt es locker am Bein, WeaponModel.mount "tief getragen")
	agent.right_arm_pose = WeaponModel.AIM_ARM_POSE
	agent.right_elbow_pose = WeaponModel.AIM_ELBOW_POSE
	agent.right_arm_swing = 0.15
	_scans.append(scan)
	if sfx != null:
		sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, target.global_position, 0.05, SCAN_SOUND_DB)
	_update_scan(scan, 0.0)


func _update_scan(scan: Scan, delta: float) -> void:
	if not _scans.has(scan):
		return
	var agent = scan.agent
	if _agent_unable(agent) or not _carries(agent) or not agent.weapon_drawn:
		_end_scan(scan)
		if is_instance_valid(agent) and not agent.is_dead:
			agent.move_to(agent.global_position)
		return
	var target = scan.target   # untypisiert: kann schon freigegeben sein
	if target == null or not is_instance_valid(target) or target.is_dead or target.displaced or target.in_vehicle != null \
			or (target.is_down and not target.stunned()):
		_end_scan(scan)
		return
	var to: Vector3 = target.global_position - agent.global_position
	if Vector2(to.x, to.z).length() > SCAN_BREAK or absf(to.y) > REACH_HEIGHT:
		# Weggestoßen, weggefahren: hinterher und neu ansetzen (ein frischer Laufauftrag, Gerät schon gezogen)
		_end_scan(scan)
		var order := Order.new()
		order.agent = agent
		order.target = target
		order.drawn = true
		order.mark = MARK_EVERY
		_orders.append(order)
		agent.move_to(target.global_position)
		order.repath = REPATH
		return
	scan.time += delta
	scan.watch -= delta
	if not scan.seen and scan.watch <= 0.0:
		scan.watch = WATCH_TICK
		scan.seen = not _witnesses(agent, target, 1, Squads.faction_of(agent)).is_empty()
	var stats: Dictionary = WeaponStats.of(agent.weapon_name)
	var origin: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.1)))
	var height: float = float(target.body_height)
	scan.laser.set_intensity(smoothstep(0.0, SCAN_FADE, scan.time))
	scan.laser.update_beam(origin, target.global_position, height, delta, clampf(scan.time / SCAN_TIME, 0.0, 1.0))
	if scan.time >= SCAN_TIME:
		var seen: bool = scan.seen or not _witnesses(agent, target, 1, Squads.faction_of(agent)).is_empty()
		var victim_saw: bool = scan.victim_saw
		_end_scan(scan)
		if _combat.clone_now(agent, target) and seen:
			_blown(agent, target, victim_saw)


## Wer sieht den Agenten gerade beim Klonen? Höchstens limit Zeugen (Personen; eine Drohne zählt als "drone").
## Personen: mögliche Zeugen (Vision.can_witness) in VISION_RANGE, Agent im Kegel, freie Sicht; nicht das Opfer, nicht der
## Trupp, nicht Gefolge, nicht Verbündete der Spielerfraktion (außer feindlich gesetzte Missionsfiguren).
## side_faction (Multiplayer Stufe 0, 2026-11-17, Regel F): Fraktion des Trupps dieses Agenten (Squads.faction_of); "" = PlayerFaction.current.
func _witnesses(agent, target, limit: int, side_faction := "") -> Array:
	var found: Array = []
	var crowd = _main_value("crowd")
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	var at: Vector3 = agent.presence_point()
	var interiors = _combat.get("interiors") if _combat != null else null
	var ally := PlayerFaction.ally(side_faction if side_faction != "" else PlayerFaction.current)
	var rays := 0
	if crowd != null:
		for person in crowd.awake:
			if person == target or not Vision.can_witness(person):
				continue
			if ally != "" and String(Config.FACTION_OF_ROLE.get(person.role, "")) == ally and not person.has_meta("mission_hostile"):
				continue
			var feet: Vector3 = (person as Node3D).global_position
			var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
			# Höhe: wer erhöht steht, sieht weiter (Vision.in_reach – derselbe Faktor wie in Vision.sees)
			if not Vision.in_reach(feet, eye, at, Config.VISION_RANGE) or not Vision.in_cone(person, at):
				continue
			if rays >= WATCH_RAYS:
				break
			rays += 1
			if Vision.sees(person, at, Config.VISION_RANGE, space, interiors, agent, false):
				found.append(person)
				if found.size() >= limit:
					return found
	if found.is_empty() and _drone_sees(agent, space):
		found.append("drone")
	return found


## Sieht eine wache Polizeidrohne den Agenten (rundum, bis DRONE_SIGHT, freie Sicht)?
func _drone_sees(agent, space: PhysicsDirectSpaceState3D) -> bool:
	var drones = _combat.get("drones") if _combat != null else null
	if drones == null or not ("drones" in drones):
		return false
	var chest: Vector3 = agent.global_position + Vector3.UP * 1.2
	for d in drones.drones:
		if not drones.alive(d) or bool(d.asleep):
			continue
		var eye: Vector3 = drones.aim_point(d)
		if eye.distance_to(chest) > DRONE_SIGHT:
			continue
		if space == null:
			return true
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest, Config.LAYER_BUILDINGS)).is_empty():
			return true
	return false


## BEIM KLONEN GESEHEN: Tarnung sofort weg und Alarm (siehe Kopf). Alle, die jetzt zusehen: Bewaffnete greifen an,
## Unbewaffnete fliehen; hat ein Bürger oder Polizist zugesehen, geht ein Anruf an die Polizei (Streife zum Ort).
func _blown(agent, target, victim_saw := false) -> void:
	if not is_instance_valid(agent):
		return
	_combat.break_disguise(agent, null, "clone")
	var at: Vector3 = agent.global_position
	var npc_combat = _combat.get("npc_combat") if _combat != null else null
	var call_police := false
	var seen_by: Array = _witnesses(agent, target, 12, Squads.faction_of(agent))
	# Von vorn geklont: Das Opfer hat es selbst gesehen und reagiert wie jeder Zeuge
	if victim_saw and is_instance_valid(target) and not target.is_dead and not target.is_down:
		seen_by.append(target)
	for person in seen_by:
		if not (person is Node3D):
			call_police = true   # eine Polizeidrohne hat es gesehen
			continue
		if person.role == Config.ROLE_POLICE:
			call_police = true
		if person.role in Config.HARD_ROLES or String(person.weapon_name) != "":
			if npc_combat != null:
				npc_combat.provoke(person, agent)
		else:
			call_police = true
			person.panic(at, 6.0)
	var police_response = _main_value("police_response")
	if call_police and police_response != null and is_instance_valid(police_response) \
			and police_response.process_mode != Node.PROCESS_MODE_DISABLED and police_response.has_method("report_body"):
		police_response.report_body(at, true)   # ein Anruf: Streife zum Ort (wie ein gemeldeter Toter)
	var notoriety = _main_value("notoriety")
	if notoriety != null and notoriety.has_method("seen_floor"):
		notoriety.seen_floor(agent, agent, "clone", target)
	if _banner != null:
		_banner.post_for(agent, "AGENT %d SEEN CLONING – ALARM" % int(agent.number), ALARM_COLOR)   # Stufe 3: an den Besitzer


## Sieht ein Vorbild seinen Klon? Je getarntem Agenten höchstens ein Sichtstrahl (Kegel und Abstand davor kosten keinen).
## Multiplayer Stufe 0 (2026-11-17): die getarnten Agenten ALLER Trupps (Squads.all_agents – mit einem Trupp genau squad.agents).
func _watch_originals() -> void:
	if _squad == null:
		return
	var space: PhysicsDirectSpaceState3D = null
	for agent in Squads.all_agents():
		if not is_instance_valid(agent) or not agent.is_alive() or float(agent.disguise_time) <= 0.0:
			continue
		var original = agent.get("clone_source")
		if original == null or not is_instance_valid(original) or original == agent or not (original is Node3D):
			continue
		if not (original as Node3D).is_inside_tree() or not Vision.can_witness(original):
			continue
		var at: Vector3 = agent.presence_point()
		var feet: Vector3 = (original as Node3D).global_position
		var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
		if not Vision.in_reach(feet, eye, at, Config.VISION_RANGE) or not Vision.in_cone(original, at):
			continue
		if space == null:
			space = get_viewport().world_3d.direct_space_state if get_viewport() != null else null
		var interiors = _combat.get("interiors") if _combat != null else null
		if Vision.sees(original, at, Config.VISION_RANGE, space, interiors, agent, false):
			_unmasked_by_original(agent, original)


## Das Original hat den Klon gesehen: Tarnung weg, das Original reagiert (bewaffnet: Angriff, sonst Flucht und Anruf).
func _unmasked_by_original(agent, original) -> void:
	_combat.break_disguise(agent, original, "original")
	var at: Vector3 = agent.global_position
	if original.role in Config.HARD_ROLES or String(original.weapon_name) != "":
		var npc_combat = _combat.get("npc_combat") if _combat != null else null
		if npc_combat != null:
			npc_combat.provoke(original, agent)
	else:
		original.panic(at, 6.0)
		var police_response = _main_value("police_response")
		if police_response != null and is_instance_valid(police_response) \
				and police_response.process_mode != Node.PROCESS_MODE_DISABLED and police_response.has_method("report_body"):
			police_response.report_body(at, true)   # ein Anruf: Streife zum Ort
	if _banner != null:
		_banner.post_for(agent, "AGENT %d SPOTTED BY THE ORIGINAL" % int(agent.number), ALARM_COLOR)   # Stufe 3: an den Besitzer


## Feld von main.gd (clone_orders hängt direkt an main): crowd, notoriety, police_response.
func _main_value(field: String):
	var host := get_parent()
	return host.get(field) if host != null else null


## Scan beenden (fertig oder abgebrochen): Laser weg, Opfer freigeben, Arm wieder locker.
func _end_scan(scan: Scan) -> void:
	_scans.erase(scan)
	if is_instance_valid(scan.laser):
		scan.laser.queue_free()
	var target = scan.target
	# Nur freigeben, was WIR festgehalten haben – und nicht, wenn inzwischen die Bekehrung (convert_time) oder eine
	# Polizeikontrolle die Figur hält; die geben es selbst wieder frei.
	# Hat mitten im Scan eine Polizeikontrolle übernommen (controlled neu gesetzt), gibt SIE ihn frei (_end_check)
	if scan.held and is_instance_valid(target) and target.hold_still and float(target.get("convert_time")) <= 0.0 \
			and not (bool(target.get("controlled")) and not scan.was_controlled):
		target.hold_still = false
	# Arm wieder so, wie das Gerät getragen wird: weapon_changed hängt es neu an (agent._update_weapon_model setzt
	# dabei die Armhaltung, WeaponModel.mount)
	var agent = scan.agent
	if is_instance_valid(agent) and not agent.is_dead:
		agent.weapon_changed.emit()
