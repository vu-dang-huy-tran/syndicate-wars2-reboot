extends RefCounted
## surgery_crew.gd – Wissenschaftler bei der ARBEIT im Cyber Lab: das OP-Team am Rohr und die Arbeit am eigenen Platz.
##
## Nutzer 2026-10-12: „Die Wissenschaftler im Gebäude sollen sich um die Röhre versammeln und arbeiten. Bisher stehen sie nur
## rum oder laufen die ganze Zeit gegen Wände.“ (Die Wände waren das Vorgabeziel (0, 0, 0) des NavigationAgent – siehe
## building_interiors.watch_resident. Hier geht es um das „stehen nur rum“.)
##
## OP-TEAM: Liegt ein Agent im Cyber Lab unter dem Messer (agent.in_surgery, CyberLabs.lab_of), kommt JEDER Wissenschaftler
## (CyberLabs.is_scientist), der auf derselben Etage DIESES Labors steht, ans Rohr: Laborpersonal und angeworbene Rekruten
## (floor_life), Missionsfiguren aus dem Editor, Kundschaft im Kittel (floor_crowd) und bekehrte Wissenschaftler im Gefolge des
## Trupps. Jeder bekommt einen Platz auf einem RING um den Agenten (Röhrenradius + RING_OFFSETS, gleichmäßig verteilt, bevorzugt
## im Raum des Agenten, in keiner Möbel-Stellfläche, ohne Wand dazwischen – den Radius der Röhre (surgery_tube.gd, seit
## 2026-10-13 rund 1,02 m) liest _tube_radius am Knoten, und der Ring liegt nie innerhalb von _tube_clear). Das Cyber Lab hält
## dafür in jeder Hallenmitte ein OP-FELD frei (interior_kit._furnish_cyberlab). Er geht hin, dreht sich zum Rohr und ARBEITET: Arme vorn
## auf Pulthöhe, kleine Handbewegungen (die Schulter- und Ellbogenwerte, die walker._animate_walk liest), ab und zu ein Nicken
## (aim_pitch: Kopf und Oberkörper gehen mit, die Schultern werden gegengerechnet) und ab und zu ein winziger Funke an den
## Händen (Fx.sparks). Ist die OP vorbei – oder der Agent tot, oder er liegt nicht mehr im Labor –, gehen alle zurück: das
## Laborpersonal an seinen Arbeitsplatz, das Gefolge folgt wieder, Missionsfiguren und Kundschaft übernehmen ihre Systeme.
## Mehrere Agenten im selben Labor: Jeder Wissenschaftler geht zum nächsten.
## Der Ring liegt um die STATION der Röhre (_center_of). Eine Weile am 2026-10-13 fuhr die Röhre den Agenten in die Raummitte –
## daher das Meiden der Bahn und das Neulegen, wenn die Station wandert. Seit „KEINE FAHRT“ (surgery_tube.gd) ist die Station die
## Stelle des Agenten; beides bleibt als Sicherung und greift dann nie. Wer bei der Arbeit weggeschoben wird, geht zurück auf
## seinen Platz (_drifted).
##
## ANDERE ETAGE (Integration 2026-10-13): Das Laborpersonal arbeitet im Erdgeschoss, das Obergeschoss des Labors ist meist
## Labor (interior_kit TYPE_USES) – lag der Agent oben, kam bisher niemand ans Rohr. Jetzt nehmen Laborpersonal und Rekruten
## (Merkmal FACE_META) den AUFZUG: zur Kabine (building_interiors.lift_spot), einsteigen (ride, derselbe Weg wie das Gefolge in
## followers._stray), oben aussteigen und ans Rohr wie jeder andere (_fetch, _update_lifts). Nach der OP derselbe Weg zurück an
## den Arbeitsplatz (_go_home). Gefolgsleute fahren ohnehin ihrem Agenten nach (followers.gd); Missionsfiguren und Kundschaft
## gehören zu ihrer Etage und bleiben dort.
##
## WER FÜHRT WEN: Solange das Merkmal CREW_META steht, lassen followers.gd (_think) und floor_crowd.gd (_steer) die Figur in
## Ruhe; Missionsfiguren bekommen dazu das Merkmal "inspecting", das mission_runner._busy schon kennt (nur wenn es nicht schon
## stand). Das Laborpersonal ist ohnehin controlled. Wer in Panik gerät, kämpft, umfällt, bekehrt wird oder stirbt, fällt sofort
## aus dem Team (Pose und Blick frei) und kommt nach der Panik wieder dazu.
##
## ARBEIT AM PLATZ: Laborpersonal und Rekruten, die an ihrem Arbeitsplatz vor einem Möbel stehen (Meta "lab_face" aus
## floor_life), wechseln zwischen Stehen (DESK_IDLE) und Arbeiten (DESK_WORK) – dieselbe Pose, etwas ruhiger. Sonst standen sie
## als controlled-Figuren völlig starr da (walker._animate_body: kein Umschauen, kein Handy).
##
## KOSTEN: Ein Takt (TICK) für Entscheidungen, die Posen mit POSE_TICK – je Person ein paar Sinuswerte. Der Ring wird nur neu
## gelegt, wenn sich das Team ändert (Raumrechtecke, Möbelrechtecke, je Kandidat ein Strahl – keine Anfrage an den
## Navigationsserver; der kostet auf der Etagenkarte mit vielen gebauten Etagen 0,2 ms je Punkt).
## Gesteuert aus floor_life._process (step) – kein eigener Knoten, kein Eingriff in agent.gd.
##
## PAUSEN (Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor“):
## Wer in der Pause ist (break_roles.on_break), wird nicht ans Rohr gerufen und arbeitet nicht am Platz – sonst holte ihn der Ring
## zurück, sobald er auf dem Weg nach draußen an der Etage des Agenten vorbeikommt. Wer im OP-Team steht, auf dem Weg dorthin
## oder zurück ist (is_busy), geht nicht in die Pause (floor_life._break_ok). Kommt er zurück, während eine OP läuft, steht er
## wieder im Labor und kommt im nächsten Takt dazu wie jeder andere (_update_crews).

const Config = preload("res://scripts/config.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
const Fx = preload("res://scripts/combat/fx.gd")
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – OP-Teams für die Agenten ALLER Trupps (Squads.all_agents), und
## „Agent des Spielers“ (_is_squad_agent) ist Identität gegen dieses Register. _squad bleibt als „System aktiv“-Wache.
const Squads = preload("res://scripts/net/squads.gd")

## Merkmal: gehört gerade zum OP-Team (followers.gd und floor_crowd.gd fragen es ab)
const CREW_META := "surgery_crew"
## mission_runner._busy kennt dieses Merkmal (Leichenfund) – damit führt die Mission ihre Figur so lange nicht
const MISSION_HOLD_META := "inspecting"
## floor_life hält "inspecting" für Rekruten aus einer Mission dauerhaft (siehe dort) – das ist kein Leichenfund
const LAB_HOLD_META := "lab_mission_hold"
## floor_life: Arbeitsplatz-Blickpunkt und „ist geflohen, kommt gleich zurück“
const FACE_META := "lab_face"
const FLED_META := "lab_fled"

const TICK := 0.25
const POSE_TICK := 1.0 / 15.0
## RING UM DIE RÖHRE (Nutzer 2026-10-13: die Röhre ist BREITER geworden, ~1,0–1,05 m statt 0,64 m – der alte Ring von 1,2 bis
## 1,95 m stand damit zur Hälfte im Glas). Der Radius kommt jetzt zur Laufzeit von der Röhre selbst (_tube_radius: Konstante
## RADIUS am Knoten "Weapon_SurgeryTube", sonst TUBE_RADIUS_FALLBACK) und der Ring liegt um RING_OFFSETS weiter draußen:
## Wunschabstand zuerst, dann enger/weiter; der letzte nur, wenn der Ring voll ist. Bei 1,02 m also 1,57 bis 1,92 m.
const RING_OFFSETS := [0.65, 0.55, 0.8, 0.9]
const RING_STEPS := 20
const TUBE_RADIUS_FALLBACK := 1.05
## Näher steht niemand an der Röhrenachse (Radius + das hier): Die Hände arbeiten ~0,46 m vor der Körpermitte – so bleiben sie
## gut 5 cm vor dem Glas (_tube_clear)
const TUBE_HANDS := 0.51
const SLOT_GAP := 0.8             # zwei Plätze mindestens so weit auseinander (Schulterbreite)
const PROP_CLEAR := 0.38          # so weit vor einer Möbel-Stellfläche (Körperradius 0,35 + Luft)
const WALL_CLEAR := 0.45          # so weit innerhalb eines Raumrechtecks
const OTHER_ROOM := 1.0           # Abzug für einen Platz außerhalb des Raums, in dem der Agent liegt
const ARRIVE := 0.15              # so nah am Ringplatz: da (sonst die letzten Schritte geradeaus, siehe _walk)
const HOP_PACE := 1.0             # m/s für die letzten Schritte
const HOP_TIME := 2.5
const HOP_OVERSHOOT := 0.25       # walker.HOP_REACH ist 0,3 m
const STALL_TIME := 3.0           # so lange kein Fortschritt: festgefahren
const WALK_GIVE_UP := 20.0
const WORK_REACH := 1.55          # festgefahren, aber so nah an der Röhre (Radius + das hier): arbeitet von dort aus
const SKIP_TIME := 20.0           # wer nicht hinkam, wird so lange nicht wieder gerufen
const DRIFT := 0.35               # so weit vom Ringplatz weggeschoben: zurück auf den Platz (_drifted)
## Röhre (surgery_tube.gd): Knotenname und Station (_center_of). Wandert die Station so weit, wird der Ring neu gelegt.
const TUBE_NODE := "Weapon_SurgeryTube"
const RELAYOUT_SHIFT := 0.3
const ON_GLIDE_PATH := 2.0        # Abzug für einen Ringplatz auf der Bahn der fahrenden Röhre
const RESEND_GAP := 2.0
const RESEND_MAX := 4
const LEVEL_BAND := 1.5           # Höhenband: dieselbe Etage wie der Agent
## Aufzug (siehe Kopf, ANDERE ETAGE): erst an der Kabine einsteigen (LIFT_REACH, die Kabinentür ist 1,8 m vor ihrer Mitte); wer
## nach LIFT_PATIENCE nicht so nah herankommt (Gedränge vor der Tür), steigt aus dem Umkreis der Mitfahrer ein
const LIFT_PATIENCE := 12.0
const LIFT_GIVE_UP := 30.0
const RETURN_TIMEOUT := 25.0
const RETURN_REACH := 0.5
## Arbeit am Platz
const DESK_IDLE := Vector2(7.0, 18.0)
const DESK_WORK := Vector2(5.0, 12.0)
const DESK_REACH := 0.7           # so nah am Arbeitsplatz zählt er als „am Platz“
const DESK_AMOUNT := 0.85
## Pose (VORZEICHEN wie walker: Schulter POSITIV ist vorn; aim_pitch NEGATIV schaut nach unten)
const ARM := 0.72                 # Oberarm schräg vor ...
const ELBOW := 0.86               # ... Unterarm etwa waagerecht: Hände auf Pulthöhe vor dem Bauch
const ARM_SWAY := 0.07
const ELBOW_SWAY := 0.17
const INWARD := 0.3               # linke Hand zur Mitte (der rechte Arm hat keine Seitwärtsachse)
const LOOK_DOWN := 0.12           # Blick leicht nach unten auf die Arbeit
const NOD_EVERY := Vector2(3.0, 6.5)
const NOD_TIME := 0.7
const NOD_DEPTH := 0.45
const SPARK_EVERY := Vector2(2.5, 6.0)
const SPARK_COLOR := Color(0.55, 1.0, 0.9)


## Takt der Arbeitsbewegung einer Figur (OP-Team und Arbeitsplatz)
class Work:
	var phase := 0.0
	var nod_at := 0.0
	var nod_left := 0.0
	var spark_at := 0.0


class Member:
	var person
	var agent
	var lab
	var spot := Vector3.INF
	var working := false
	var walk_time := 0.0
	var hopped := false           # die letzten Schritte (hop_to) sind bestellt
	var mark := Vector3.INF
	var stall := 0.0
	var was_controlled := false
	var follower := false         # war beim Eintritt Gefolgsmann (persuaded_by)
	var held_mission := false     # "inspecting" stammt von uns
	var resent := -INF            # zuletzt zurück auf den Platz geschickt (_drifted)
	var resends := 0
	var work := Work.new()


class Desk:
	var working := false
	var until := 0.0
	var work := Work.new()


## Aufzugsfahrt eines Laborarbeiters: zum Agenten unter dem Messer (agent gesetzt) oder zurück zum Arbeitsplatz (agent null)
class Lift:
	var lab
	var agent = null
	var level := 0                # Zieletage
	var time := 0.0
	var ordered := false          # zur Kabine geschickt


var _interiors
var _squad
var _life                          # floor_life.gd: lab_workers()
var _members := {}                 # Figur -> Member
var _desks := {}                   # Figur -> Desk
var _returning := {}               # Figur -> Spielzeit, bis zu der sie zurück an ihren Platz geht
var _skip := {}                    # Figur -> Spielzeit, bis zu der sie nicht wieder gerufen wird
var _lifts := {}                   # Figur -> Lift (unterwegs zum Aufzug, siehe Kopf ANDERE ETAGE)
var _centers := {}                 # Agent -> Mitte, um die der Ring zuletzt gelegt wurde (_center_of)
var _tick := 0.0
var _pose_tick := 0.0
var _time := 0.0


func setup(interiors, squad, life) -> void:
	_interiors = interiors
	_squad = squad
	_life = life


## Gehört diese Figur gerade zum OP-Team?
func is_member(person) -> bool:
	return _members.has(person)


## Im OP-Team, im Aufzug dorthin oder auf dem Rückweg an den Platz? Dann keine Pause (siehe Kopf, PAUSEN).
func is_busy(person) -> bool:
	return _members.has(person) or _lifts.has(person) or _returning.has(person)


## Die Pause beginnt: Arbeit am Platz aus (Haltung und Blick frei), kein Rückweg mehr offen
func let_go(person) -> void:
	_desk_stop(person)
	_returning.erase(person)


## Je Bild aus floor_life._process.
func step(delta: float) -> void:
	if _interiors == null or _squad == null:
		return
	_time += delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_update_crews()
		_update_lifts()
		_update_returns()
		_update_desks()
	_pose_tick -= delta
	if _pose_tick <= 0.0:
		_pose_tick = POSE_TICK
		_animate()


# ==============================================================================
#  OP-TEAM
# ==============================================================================

func _update_crews() -> void:
	var surgeries := {}   # Agent -> Labor
	for agent in Squads.all_agents():
		# is_dead zusätzlich: agent.gd leert _surgery erst im nächsten EIGENEN Physikschritt nach dem Tod (_surgery_tick) – liegt
		# die Leiche bis dahin still (gore/activity_manager legen ruhende Körper auf PROCESS_MODE_DISABLED), arbeitete das Team
		# sonst um einen Toten weiter (Review 2026-10-13)
		if not is_instance_valid(agent) or agent.is_dead or not CyberLabs.in_surgery(agent):
			continue
		var lab: Variant = CyberLabs.lab_of(agent)
		if lab != null:
			surgeries[agent] = lab
	# Wer nicht mehr gebraucht wird oder nicht mehr kann, geht
	var changed := {}   # Agent -> true: Team geändert, Ring neu legen
	for person in _members.keys():
		var m: Member = _members[person]
		if not surgeries.has(m.agent) or surgeries[m.agent] != m.lab:
			_release(m, true)
			_members.erase(person)
			continue
		if not _usable(m):
			_release(m, false)
			_members.erase(person)
			changed[m.agent] = true
	if surgeries.is_empty():
		_skip.clear()
		return
	# Neue Wissenschaftler im Labor: zum nächsten Agenten unter dem Messer
	var labs := {}   # Labor -> Array der Agenten darin
	for agent in surgeries.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		var lab = surgeries[agent]
		if not labs.has(lab):
			labs[lab] = []
		labs[lab].append(agent)
	for lab in labs:
		for walker: Variant in _interiors.walkers_in(lab):
			if _members.has(walker) or not CyberLabs.is_scientist(walker) or not _can_join(walker):
				continue
			var node: Node3D = walker
			var best = null
			var best_distance := INF
			for agent in labs[lab]:
				var a: Node3D = agent
				if absf(node.global_position.y - a.global_position.y) > LEVEL_BAND:
					continue
				var d := _flat(node.global_position, a.global_position)
				if d < best_distance:
					best_distance = d
					best = agent
			if best == null:
				_fetch(walker, lab, labs[lab])   # andere Etage: Laborarbeiter nehmen den Aufzug (siehe Kopf)
				continue
			_join(walker, best, lab)
			changed[best] = true
	# Die Röhre hat ihre Station geändert (Fahrt abgebrochen, endet woanders): Ring neu legen
	for agent in _centers.keys():
		if not surgeries.has(agent):
			_centers.erase(agent)
		elif _flat(_center_of(agent), _centers[agent]) > RELAYOUT_SHIFT:
			changed[agent] = true
	for agent in changed.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if surgeries.has(agent):
			_layout(agent, surgeries[agent])
	# Unterwegs: ankommen, festgefahren? Bei der Arbeit: weggeschoben?
	for person in _members.keys():
		var m: Member = _members[person]
		if not m.working:
			_walk(m)
		elif m.resends < RESEND_MAX and _time - m.resent >= RESEND_GAP and _drifted(m):
			m.resent = _time
			m.resends += 1
			_send(m)


## Steht ein Arbeitender nicht mehr auf seinem Platz – oder zu nah an der Station der Röhre? Wer arbeitet, hat kein Laufziel mehr
## und käme von selbst nie zurück (gemessen im Integrationslauf 2026-10-13: ein Wissenschaftler begann bei 1,39 m zu arbeiten und
## stand zwei Sekunden später bei 0,98 m vor dem Agenten, die Hände am Glas). Dann noch einmal auf den Platz (_send: Weg plus die
## letzten Schritte geradeaus), höchstens RESEND_MAX-mal je OP – ein Platz, der sich nicht halten lässt, wird keine Dauerschleife.
func _drifted(m: Member) -> bool:
	var here: Vector3 = (m.person as Node3D).global_position
	if _flat(here, _center_of(m.agent)) < _tube_clear(m.agent) - 0.05:
		return true
	return m.spot.is_finite() and _flat(here, m.spot) > DRIFT


## MITTE DES RINGS: die Stelle, an der die Röhre steht (surgery_tube.station). Seit „KEINE FAHRT“ (Nutzer 2026-10-13: „Die
## Röhre soll sich NICHT MEHR zur Mitte bewegen“) ist das die Stelle des Agenten; davor fuhr sie ihn eine Weile in die Raummitte
## (gemessen damals: Der Ring lag um den Liegeplatz, der Agent glitt 1,3 m weiter, zwei Wissenschaftler standen im Glas).
## Über den Knoten statt über preload: surgery_tube.gd gehört einem anderen Workflow, hier soll nichts brechen, wenn eine Röhre
## keine Station kennt. Ohne Röhre die Stelle des Agenten.
static func _center_of(agent) -> Vector3:
	var node: Node3D = agent
	var tube := node.get_node_or_null(TUBE_NODE)
	if tube != null and tube.has_method("station"):
		var at: Variant = tube.call("station")
		if at is Vector3 and (at as Vector3).is_finite():
			return at
	return node.global_position


## RADIUS DER RÖHRE dieses Agenten zur Laufzeit (siehe RING_OFFSETS): die Konstante RADIUS des Knotens (Object.get liest auch
## Skriptkonstanten), sonst aus der Konstantentabelle seines Skripts, sonst TUBE_RADIUS_FALLBACK. Über den Knoten statt über
## preload – surgery_tube.gd wird parallel gebaut, hier soll nichts brechen, wenn sich dort etwas ändert.
static func _tube_radius(agent) -> float:
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D):
		return TUBE_RADIUS_FALLBACK
	var tube := (agent as Node3D).get_node_or_null(TUBE_NODE)
	if tube != null:
		var r: Variant = tube.get("RADIUS")
		if not (r is float or r is int):
			var script: Variant = tube.get_script()
			if script is Script:
				r = (script as Script).get_script_constant_map().get("RADIUS")
		if (r is float or r is int) and float(r) > 0.2:
			return float(r)
	return TUBE_RADIUS_FALLBACK


## So nah an der Röhrenachse steht niemand (Glas + Hände, siehe TUBE_HANDS)
static func _tube_clear(agent) -> float:
	return _tube_radius(agent) + TUBE_HANDS


## Bis hierher arbeitet ein Festgefahrener von seinem Platz aus mit (siehe WORK_REACH)
static func _work_near(agent) -> float:
	return _tube_radius(agent) + WORK_REACH


## Darf diese Figur ans Rohr? Nicht, wer gerade etwas anderes tut oder festgehalten wird (Posten, Kontrolle, Leichenfund,
## Absuchen), nicht in Panik, nicht nach der Flucht auf dem Rückweg, und Gefolgsleute nur des eigenen Trupps.
func _can_join(w) -> bool:
	if not _able(w):
		return false
	if w.hold_still or w.has_meta("lookout") or w.has_meta("sweep_scanning") \
			or (w.has_meta(MISSION_HOLD_META) and not w.has_meta(LAB_HOLD_META)):
		return false
	if w.has_meta(FLED_META) or float(_skip.get(w, 0.0)) > _time:
		return false
	if w.persuaded_by != null and not _is_squad_agent(w.persuaded_by):
		return false
	return not BreakRoles.on_break(w)   # in der Pause (siehe Kopf): kommt nach dem Essen von selbst dazu


## Kann die Figur überhaupt arbeiten (lebt, steht, nicht in Panik, nicht im Gefecht, nicht aus der Welt)?
static func _able(w) -> bool:
	if w == null or not is_instance_valid(w) or not (w is Node3D) or not (w as Node3D).is_inside_tree():
		return false
	if w.is_dead or w.is_down or w.displaced or w.in_vehicle != null or w.hands_up:
		return false
	return w.panic_time <= 0.0 and not w.in_combat and w.convert_time <= 0.0 and w.psycho_time <= 0.0


## Bleibt ein Mitglied im Team? Wie _can_join, aber die eigene Mission-Sperre zählt nicht, und wer inzwischen bekehrt (oder
## freigegeben) wurde, gehört jetzt jemand anderem.
func _usable(m: Member) -> bool:
	var p = m.person
	if not _able(p):
		return false
	if (p.persuaded_by != null) != m.follower:
		return false
	if p.hold_still or p.has_meta("sweep_scanning"):
		return false
	if p.has_meta(MISSION_HOLD_META) and not m.held_mission and not p.has_meta(LAB_HOLD_META):
		return false   # ein echter Leichenfund (bystanders) hat übernommen
	return true


## Multiplayer Stufe 0 (2026-11-17): Identität gegen Squads.all_agents – per Schleife statt has(): das Sammel-Array ist Array[Agent],
## und has() mit einer Figur anderer Klasse schriebe Fehlerzeilen ins Log (wie bystanders._is_agent).
func _is_squad_agent(node) -> bool:
	for agent in Squads.all_agents():
		if agent == node:
			return true
	return false


func _join(w, agent, lab) -> void:
	var m := Member.new()
	m.person = w
	m.agent = agent
	m.lab = lab
	m.was_controlled = w.controlled
	m.follower = w.persuaded_by != null
	m.work.phase = randf() * TAU
	m.work.nod_at = _time + randf_range(NOD_EVERY.x, NOD_EVERY.y)
	m.work.spark_at = _time + randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
	w.set_meta(CREW_META, true)
	if w.has_meta("mission_unit") and not w.has_meta(MISSION_HOLD_META) and not w.has_meta(LAB_HOLD_META):
		w.set_meta(MISSION_HOLD_META, true)
		m.held_mission = true
	w.controlled = true
	if w.has_method("set_weapon_drawn") and w.weapon_drawn:
		w.set_weapon_drawn(false)   # am Rohr arbeitet man mit beiden Händen
	_desk_stop(w)
	_returning.erase(w)
	_members[w] = m


## Ring legen und die Plätze verteilen (siehe Kopf). Wer schon arbeitet und seinen Platz (fast) behält, bleibt stehen.
func _layout(agent, lab) -> void:
	var crew: Array = []
	var sum := Vector3.ZERO
	for m: Member in _members.values():
		if m.agent == agent:
			crew.append(m)
			sum += (m.person as Node3D).global_position
	if crew.is_empty():
		return
	var center := _center_of(agent)
	_centers[agent] = center
	var toward := sum / float(crew.size()) - center
	var prefer := atan2(toward.z, toward.x) if Vector2(toward.x, toward.z).length_squared() > 0.01 else 0.0
	var points := _ring_points(agent, lab, crew.size(), prefer)
	# Verteilen: reihum der Nächste zu einem freien Platz (wer schon nah an einem steht, behält ihn)
	var free: Array = points.duplicate()
	var order: Array = crew.duplicate()
	order.sort_custom(func(a: Member, b: Member) -> bool:
		var pa: Vector3 = a.spot if a.spot.is_finite() else (a.person as Node3D).global_position
		var pb: Vector3 = b.spot if b.spot.is_finite() else (b.person as Node3D).global_position
		return _nearest_gap(pa, free) < _nearest_gap(pb, free))
	for m: Member in order:
		var from: Vector3 = m.spot if m.spot.is_finite() else (m.person as Node3D).global_position
		var best := -1
		var best_distance := INF
		for i in free.size():
			var d := _flat(from, free[i])
			if d < best_distance:
				best_distance = d
				best = i
		if best < 0:
			# Ring voll: von dort aus arbeiten, wo er steht – wenn das nah genug ist, sonst nicht dabei
			var here: Vector3 = (m.person as Node3D).global_position
			var gap := _flat(here, center)
			if gap <= _work_near(agent) and gap >= _tube_clear(agent):
				m.spot = here
				continue
			_skip[m.person] = _time + SKIP_TIME
			_release(m, true)
			_members.erase(m.person)
			continue
		var spot: Vector3 = free[best]
		free.remove_at(best)
		if m.working and m.spot.is_finite() and _flat(m.spot, spot) <= 0.3:
			continue
		m.spot = spot
		_send(m)


static func _nearest_gap(p: Vector3, points: Array) -> float:
	var best := INF
	for q: Vector3 in points:
		best = minf(best, _flat(p, q))
	return best


func _send(m: Member) -> void:
	var p = m.person
	m.working = false
	p.facing_override = false
	_rest(p)
	p.speed_factor = 1.0   # Gefolgsleute haben FOLLOW_SPEED – ans Rohr wird gegangen
	if p.is_hopping():
		p.end_hop()
	p.move_to(m.spot)
	m.walk_time = 0.0
	m.hopped = false
	m.mark = (p as Node3D).global_position
	m.stall = 0.0


## Unterwegs zum Platz: angekommen -> arbeiten; festgefahren -> von dort aus (wenn nah genug), sonst aus dem Team.
## DIE LETZTEN SCHRITTE GERADEAUS (walker.hop_to): Die Navigation hält 0,4 m vor dem Ziel an – gemessen blieb ein Wissenschaftler,
## der schon nah am Agenten stand, so 1,02 m vor dessen Mitte stehen, also mit den Armen im Rohr. Der kurze Schritt ohne
## Navigation bringt ihn auf HOP_REACH (0,3 m) an seinen Ringplatz; gelingt er nicht, arbeitet er von dort, wo er ankam.
func _walk(m: Member) -> void:
	var p = m.person
	var here: Vector3 = (p as Node3D).global_position
	var gap := _flat(here, m.spot)
	m.walk_time += TICK
	if p.is_hopping():
		return
	if gap <= ARRIVE or (m.hopped and p.hop_result != 0):
		_start_work(m)
		return
	if p.nav_agent.is_navigation_finished() and gap <= 1.2 and not m.hopped:
		m.hopped = true
		# Ziel des Schritts etwas HINTER den Platz: Der Schritt endet HOP_REACH vor seinem Ziel, so steht er fast genau darauf
		# (gemessen ohne: 1,09 m statt 1,2–1,35 m vor der Mitte des Agenten)
		var step := m.spot - here
		step.y = 0.0
		var aim: Vector3 = m.spot + step.normalized() * HOP_OVERSHOOT if step.length_squared() > 0.0001 else m.spot
		if not p.hop_to(aim, HOP_PACE, HOP_TIME):
			_start_work(m)
		return
	if _flat(here, m.mark) > 0.3:
		m.mark = here
		m.stall = 0.0
	else:
		m.stall += TICK
	if m.stall >= STALL_TIME or m.walk_time >= WALK_GIVE_UP:
		var to_agent := _flat(here, _center_of(m.agent))
		if to_agent <= _work_near(m.agent) and to_agent >= _tube_clear(m.agent):
			_start_work(m)
			return
		_skip[p] = _time + SKIP_TIME
		_release(m, true)
		_members.erase(p)
		return
	if p.nav_agent.is_navigation_finished():
		p.move_to(m.spot)   # weggeschoben oder Weg verloren: neu bestellen (höchstens je TICK)


func _start_work(m: Member) -> void:
	var p = m.person
	p.move_to((p as Node3D).global_position)   # Halt an der Stelle
	p.facing_override = true
	p.face_point = (m.agent as Node3D).global_position
	m.working = true


## Team verlassen. finished = die OP ist vorbei (oder der Platz fehlt): Laborpersonal geht an seinen Arbeitsplatz zurück.
## Sonst (Panik, Gefecht, Tod, Bekehrung) nur Pose und Blick frei – das System, das jetzt führt, übernimmt.
func _release(m: Member, finished: bool) -> void:
	var p = m.person
	if p == null or not is_instance_valid(p):
		return
	if p.has_meta(CREW_META):
		p.remove_meta(CREW_META)
	if m.held_mission and p.has_meta(MISSION_HOLD_META):
		p.remove_meta(MISSION_HOLD_META)
	if p.is_dead:
		return
	_rest(p)
	if p.is_hopping():
		p.end_hop()   # geparkt bleibt er, bis ihn der nächste Laufbefehl (Heimweg, Gefolge, Runde, Mission) weiterschickt
	if (p.persuaded_by != null) != m.follower:
		return   # bekehrt bzw. freigegeben: persuade() hat controlled, Blick und Halt schon gesetzt
	p.facing_override = false
	p.controlled = m.was_controlled
	if finished and m.was_controlled and not m.follower and p.home is Vector3 and (p.home as Vector3).is_finite() \
			and _able(p):
		_go_home(p, m.lab)


# ==============================================================================
#  AUFZUG (siehe Kopf, ANDERE ETAGE)
# ==============================================================================

## Laborarbeiter (Personal, Rekrut) auf einer anderen Etage als der Agent unter dem Messer: mit dem Aufzug hinauf bzw. hinunter.
## Nur, wer zum Labor gehört (FACE_META) – Gefolge, Missionsfiguren und Kundschaft nicht (siehe Kopf).
func _fetch(w, lab, agents: Array) -> void:
	if _lifts.has(w) or not w.has_meta(FACE_META) or w.persuaded_by != null or agents.is_empty():
		return
	if lab.lift.is_empty() or _interiors.is_riding(w):
		return
	var agent = agents[0]
	var level: int = int(_interiors.floor_of(agent))
	var here: int = int(_interiors.floor_of(w))
	if level < 0 or here < 0 or level == here:
		return
	var l := Lift.new()
	l.lab = lab
	l.agent = agent
	l.level = level
	_lifts[w] = l
	_desk_stop(w)
	_returning.erase(w)


## Zurück an den Arbeitsplatz. Liegt er auf einer anderen Etage (der Platz ist im Erdgeschoss, die OP war oben), erst mit dem
## Aufzug; die Zieletage folgt aus der Höhe des Platzes.
func _go_home(p, lab) -> void:
	var home: Vector3 = p.home
	var dy := home.y - (p as Node3D).global_position.y
	if absf(dy) > LEVEL_BAND and lab != null and not lab.lift.is_empty():
		var level: int = int(_interiors.floor_of(p))
		var target := clampi(level + roundi(dy / Config.FLOOR_HEIGHT), 0, maxi(int(lab.floor_count) - 1, 0))
		if level >= 0 and target != level:
			var l := Lift.new()
			l.lab = lab
			l.level = target
			_lifts[p] = l
			return
	_walk_home(p)


func _walk_home(p) -> void:
	p.move_to(p.home)
	_returning[p] = _time + RETURN_TIMEOUT


## Unterwegs zum Aufzug: einsteigen, sobald er nah genug an der Kabine steht; ausgestiegen auf der Zieletage holt ihn
## _update_crews ins Team (bzw. er geht zu seinem Platz). Während der Fahrt ist er unsichtbar und displaced – darum zuerst.
func _update_lifts() -> void:
	for p in _lifts.keys():
		var l: Lift = _lifts[p]
		if not is_instance_valid(p):
			_lifts.erase(p)
			continue
		if _interiors.is_riding(p):
			continue
		if _members.has(p) or not _able(p) or p.persuaded_by != null:
			_lifts.erase(p)
			continue
		if l.agent != null and not _operating(l.agent, l.lab):
			_lifts.erase(p)   # OP vorbei, bevor er oben war: zurück an den Platz
			_go_home(p, l.lab)
			continue
		var level: int = int(_interiors.floor_of(p))
		if level < 0 or _interiors.building_of(p) != l.lab:
			_lifts.erase(p)   # draußen oder in einem anderen Haus (geflohen, hinausgestoßen): dorthin fährt kein Aufzug
			continue
		if level == l.level:
			_lifts.erase(p)
			if l.agent == null:
				_walk_home(p)
			continue
		l.time += TICK
		if l.time > LIFT_GIVE_UP:
			_lifts.erase(p)
			if l.agent != null:
				_skip[p] = _time + SKIP_TIME
			continue
		var reach: float = Config.LIFT_REACH if l.time < LIFT_PATIENCE else Config.COMPANION_REACH
		if _interiors.ride(p, l.level, reach):
			continue
		if not l.ordered or p.nav_agent.is_navigation_finished():
			var cabin: Vector3 = _interiors.lift_spot(l.lab, level)
			if not cabin.is_finite():
				_lifts.erase(p)
				continue
			l.ordered = true
			p.speed_factor = 1.0
			p.move_to(cabin)


## Liegt dieser Agent noch in diesem Labor unter dem Messer?
static func _operating(agent, lab) -> bool:
	return is_instance_valid(agent) and not agent.is_dead and CyberLabs.in_surgery(agent) and CyberLabs.lab_of(agent) == lab


# ==============================================================================
#  ZURÜCK AN DEN PLATZ
# ==============================================================================

func _update_returns() -> void:
	for p in _returning.keys():
		if not _able(p) or p.persuaded_by != null or _members.has(p) or BreakRoles.on_break(p):
			_returning.erase(p)
			continue
		var home: Vector3 = p.home
		if not home.is_finite():
			_returning.erase(p)
			continue
		var gap := _flat((p as Node3D).global_position, home)
		if gap <= RETURN_REACH or float(_returning[p]) <= _time:
			_returning.erase(p)
			_face_desk(p)
		elif p.nav_agent.is_navigation_finished() and gap > 1.0:
			p.move_to(home)


## Weich zum Arbeitsplatz drehen (wie floor_crowd._face)
static func _face_desk(p) -> void:
	if not p.has_meta(FACE_META):
		return
	var point: Vector3 = p.get_meta(FACE_META)
	if not point.is_finite():
		return
	var node: Node3D = p
	var to := point - node.global_position
	if Vector2(to.x, to.z).length_squared() < 0.04:
		return
	var yaw := atan2(-to.x, -to.z)
	var tween := node.create_tween()
	tween.tween_property(node, "rotation:y", node.rotation.y + wrapf(yaw - node.rotation.y, -PI, PI), 0.5) \
		.set_trans(Tween.TRANS_SINE)


# ==============================================================================
#  ARBEIT AM PLATZ (siehe Kopf)
# ==============================================================================

func _update_desks() -> void:
	var workers: Array = _life.lab_workers() if _life != null and _life.has_method("lab_workers") else []
	var seen := {}
	for p in workers:
		seen[p] = true
		if _members.has(p) or _returning.has(p) or _lifts.has(p) or not _able(p) or p.persuaded_by != null or p.hold_still \
				or p.has_meta(FLED_META) or not p.has_meta(FACE_META) or BreakRoles.on_break(p):
			_desk_stop(p)
			continue
		var face: Vector3 = p.get_meta(FACE_META)
		var home: Vector3 = p.home
		var here: Vector3 = (p as Node3D).global_position
		# auch die Höhe: Wer oben genau über seinem Platz steht (nach der OP im Obergeschoss), arbeitet dort nicht
		if not face.is_finite() or not home.is_finite() or _flat(here, home) > DESK_REACH or absf(here.y - home.y) > LEVEL_BAND:
			_desk_stop(p)
			continue
		var d: Desk = _desks.get(p)
		if d == null:
			d = Desk.new()
			d.until = _time + randf_range(DESK_IDLE.x, DESK_IDLE.y) * 0.5
			d.work.phase = randf() * TAU
			_desks[p] = d
		if _time < d.until:
			continue
		d.working = not d.working
		d.until = _time + (randf_range(DESK_WORK.x, DESK_WORK.y) if d.working else randf_range(DESK_IDLE.x, DESK_IDLE.y))
		if d.working:
			d.work.nod_at = _time + randf_range(NOD_EVERY.x, NOD_EVERY.y)
			p.facing_override = true
			p.face_point = face
		else:
			_rest(p)
			p.facing_override = false
	for p in _desks.keys():
		if not seen.has(p):
			_desk_stop(p)


## Arbeit am Platz beenden (Pose und Blick frei, nur wenn sie von hier stammen)
func _desk_stop(p) -> void:
	var d: Desk = _desks.get(p)
	if d == null:
		return
	_desks.erase(p)
	if d.working and is_instance_valid(p) and not p.is_dead and not _members.has(p):
		_rest(p)
		if p.persuaded_by == null:
			p.facing_override = false


# ==============================================================================
#  POSE
# ==============================================================================

func _animate() -> void:
	for m: Member in _members.values():
		if not m.working:
			continue
		var p = m.person
		if not _able(p):
			continue   # der nächste Takt nimmt ihn aus dem Team
		p.face_point = (m.agent as Node3D).global_position
		_pose(p, m.work, 1.0)
		if _time >= m.work.spark_at:
			m.work.spark_at = _time + randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
			_spark(p)
	for p in _desks.keys():
		var d: Desk = _desks[p]
		if not d.working:
			continue
		if not _able(p) or p.persuaded_by != null:
			continue
		_pose(p, d.work, DESK_AMOUNT)


## Arbeitshaltung mit kleinen Handbewegungen und gelegentlichem Nicken. aim_pitch lehnt Kopf und Oberkörper (walker:
## AIM_LEAN_HEAD/UPPER, nur mit facing_override) und hebt/senkt beide Schultern mit – das wird hier gegengerechnet.
func _pose(p, w: Work, amount: float) -> void:
	var t := _time + w.phase
	var a := sin(t * 2.2)
	var b := sin(t * 3.3 + 1.3)
	var nod := 0.0
	if w.nod_left > 0.0:
		w.nod_left = maxf(w.nod_left - POSE_TICK, 0.0)
		nod = sin(PI * (1.0 - w.nod_left / NOD_TIME)) * NOD_DEPTH
	elif _time >= w.nod_at:
		w.nod_left = NOD_TIME
		w.nod_at = _time + randf_range(NOD_EVERY.x, NOD_EVERY.y)
	var pitch := -(LOOK_DOWN + nod) * amount
	p.aim_pitch = pitch
	p.right_arm_pose = (ARM + ARM_SWAY * a) * amount - pitch
	p.right_elbow_pose = 0.2 + (ELBOW - 0.2 + ELBOW_SWAY * b) * amount
	p.right_arm_swing = 0.0
	p.left_arm_pose = (ARM + ARM_SWAY * b) * amount - pitch
	p.left_elbow_pose = 0.2 + (ELBOW - 0.2 + ELBOW_SWAY * a) * amount
	p.left_arm_inward = INWARD * amount


## Ruhehaltung (dieselben Werte wie WeaponModel.mount beim Wegstecken)
static func _rest(p) -> void:
	p.aim_pitch = 0.0
	p.right_arm_pose = 0.0
	p.right_elbow_pose = 0.2
	p.right_arm_swing = 1.0
	p.left_arm_pose = 0.0
	p.left_elbow_pose = 0.2
	p.left_arm_inward = 0.0


## Winziger Funke vor den Händen (Fx.sparks: ein Einmal-Partikelknoten, räumt sich selbst ab)
static func _spark(p) -> void:
	var node: Node3D = p
	var s: float = float(p.body_height) / 1.8
	var forward := -node.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	Fx.sparks(node, node.global_position + forward * 0.42 * s + Vector3.UP * 1.12 * s, SPARK_COLOR, 3, 1.6)


# ==============================================================================
#  RING UM DEN AGENTEN (siehe Kopf)
# ==============================================================================

## Bis zu count Plätze auf dem Ring um den Agenten, möglichst gleichmäßig verteilt. prefer: Winkel (x/z), aus dem das Team
## kommt – dort liegt der erste Platz. Weniger Plätze als count, wenn der Raum zu voll ist.
func _ring_points(agent, lab, count: int, prefer: float) -> Array:
	var center := _center_of(agent)
	# Fährt die Röhre noch zur Station, nicht auf ihre Bahn stellen (sie hat keine Kollision und glitte durch ihn hindurch)
	var start: Vector3 = (agent as Node3D).global_position
	var gliding := _flat(start, center) > RELAYOUT_SHIFT
	var level: int = int(_interiors.floor_of(agent))
	var storey = lab.floors.get(maxi(level, 0))
	var middle: Vector3 = lab.body.global_position
	var rooms: Array = []
	var props: Array = []
	if storey != null:
		rooms = storey.rooms
		for list: Array in [storey.furniture_props, storey.detail_props]:
			for prop in list:
				if prop != null and not prop.removed and not prop.destroyed:
					props.append((prop.rect as Rect2).grow(PROP_CLEAR))
	if rooms.is_empty():
		var inner := Vector2(float(lab.size.x), float(lab.size.z)) / 2.0 - Vector2.ONE * Config.WALL_THICKNESS
		rooms = [{"center": Vector2.ZERO, "half": inner}]
	var own_room := _room_of(rooms, middle, center)
	var space: PhysicsDirectSpaceState3D = (agent as Node3D).get_world_3d().direct_space_state
	var tube := _tube_radius(agent)
	var clear := _tube_clear(agent)
	var candidates: Array = []   # [Punkt, Winkel, Abzug]
	for ri in RING_OFFSETS.size():
		var radius: float = tube + float(RING_OFFSETS[ri])
		for k in RING_STEPS:
			var angle := TAU * (float(k) + 0.5 * float(ri % 2)) / float(RING_STEPS)
			var point := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
			var room := _room_of(rooms, middle, point)
			if room < 0 or _in_props(props, point) or not _line_clear(space, center, point):
				continue
			var penalty := 0.3 * float(ri) + (OTHER_ROOM if room != own_room else 0.0)
			if gliding and _segment_gap(point, start, center) < clear:
				penalty += ON_GLIDE_PATH
			candidates.append([point, angle, penalty])
	var chosen: Array = []
	var angles: Array = []
	while chosen.size() < count:
		var best: Array = []
		var best_score := -INF
		for c: Array in candidates:
			var point: Vector3 = c[0]
			var crowded := false
			for q: Vector3 in chosen:
				if _flat(point, q) < SLOT_GAP:
					crowded = true
					break
			if crowded:
				continue
			var score: float
			if angles.is_empty():
				score = -absf(angle_difference(float(c[1]), prefer)) - float(c[2])
			else:
				var spread := PI
				for used: float in angles:
					spread = minf(spread, absf(angle_difference(float(c[1]), used)))
				score = spread - float(c[2])
			if score > best_score:
				best_score = score
				best = c
		if best.is_empty():
			break
		chosen.append(best[0])
		angles.append(float(best[1]))
	return chosen


## Index des Raumrechtecks (lokal zur Hausmitte, interior_floors.rect: center.y ist z), das den Punkt mit Wandabstand
## enthält; -1 = keins
static func _room_of(rooms: Array, middle: Vector3, point: Vector3) -> int:
	var local := Vector2(point.x - middle.x, point.z - middle.z)
	for i in rooms.size():
		var rect: Dictionary = rooms[i]
		var c: Vector2 = rect["center"]
		var half: Vector2 = rect["half"]
		if absf(local.x - c.x) <= half.x - WALL_CLEAR and absf(local.y - c.y) <= half.y - WALL_CLEAR:
			return i
	return -1


## Waagerechter Abstand eines Punkts zur Strecke a–b
static func _segment_gap(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (ap - ab * t).length()


static func _in_props(props: Array, point: Vector3) -> bool:
	var p := Vector2(point.x, point.z)
	for rect: Rect2 in props:
		if rect.has_point(p):
			return true
	return false


## Keine Wand zwischen Rohr und Platz (Strahl auf Hüfthöhe, beginnt außerhalb des Rohrs)
static func _line_clear(space: PhysicsDirectSpaceState3D, center: Vector3, point: Vector3) -> bool:
	var dir := point - center
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return false
	var from := center + dir.normalized() * 0.75 + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, point + Vector3.UP * 1.0, Config.LAYER_BUILDINGS)
	return space.intersect_ray(query).is_empty()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
