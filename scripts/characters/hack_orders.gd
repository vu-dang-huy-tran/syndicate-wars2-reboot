extends "res://scripts/characters/persuade_orders.gd"
## hack_orders.gd – DAS RADAR EINER ZENTRALE HACKEN (Plan H3, Welle 2; Nutzer 2026-10-06: „Ein Agent hackt es auf dem
## Dach“, „hackt man das Radar und ist jemand in der Nähe, fliegt man auf, und es wird auf einen geschossen“).
##
## AUSLÖSEN: Rechtsklick auf das Radar (combat.set_trigger -> _request_hack, nach Bekehren/Zerstäuben/Klonen und vor
## dem Waffenziehen). Eine Person unter dem Zeiger geht vor; ein gezogener Werfer, Sprengsatz, eine Granate oder der
## Satellit lassen den Klick ein SCHUSS bleiben – das ist der andere Weg, das Radar loszuwerden. Zeiger und Klick
## benutzen dieselbe Abfrage radar_under(), sie sagen also nie Verschiedenes.
##
## WER GEHT: der ausgewählte Agent, der schon in DIESER Zentrale steht, sonst der nächste zu Fuß. Kein Gerät nötig.
## DER WEG (_route): steht er in einem anderen Haus oben, fährt er erst hinunter; dann zum Aufzug der Zentrale auf
## seiner Etage, hinauf aufs Dach (interiors.ride – der Auftrag fährt selbst, keine Stockwerkstafel) und zum Standplatz
## vor dem Radar (Meta radar_spot bzw. radar.hack_spot, auf die Dachnavigation eingerastet).
## DER HACK (_update_hack, jedes Bild): HACK_TIME Sekunden. Der Agent steckt die Waffe weg, hebt die Hand wie beim
## Klon-Scan und tastet die Schüssel mit dem ScanLaser in Hack-Orange ab; Töne target_scan, Tippen, vision_switch.
## Der Fortschritt steht im Radar (hack_progress) und bleibt bei einer Unterbrechung stehen – der nächste Auftrag macht
## dort weiter. Abbruch: ein Treffer, weiter als HACK_BREAK vom Standplatz gestoßen, ein neuer Befehl (Linksklick,
## Waffe gezogen, anderes Gerät), Agent handlungsunfähig, Radar nicht mehr online, Zentrale weg.
## ZEUGENREGEL (_witness, alle WITNESS_TICK Sekunden während des Hacks): Jede lebende Person (nicht der eigene Trupp,
## nicht das Gefolge, nicht die Verbündeten der Spielerseite) oder Polizeidrohne in WITNESS_RANGE mit freier Sicht ->
## die Tarnung fällt sofort, auch der Clone Shield (combat.break_disguise, "hack"); bewaffnete Zeugen und bewaffnete
## Leute der Zentrale in RALLY_RANGE gehen auf den Agenten los (npc_combat.provoke), Unbewaffnete fliehen, die
## Fahndung bekommt eine Meldung, die Zentrale eine Jagd (faction_squads.report_hack), oben steht HACK DETECTED.
## SICHTKEGEL (vision.gd, Nutzerwunsch 2026-10-11): Personen zählen nur, wenn der Hacker in ihrem Kegel steht (Vision.in_cone
## vor dem Sichtstrahl) – wer wegschaut, verrät nichts. Polizeidrohnen (_drone_sees) sehen weiter rundum.
## Der Hack läuft trotzdem weiter – bis ein Treffer ihn abbricht.
## Das verbündete HQ der Spielerseite (Kirche, Unguided) lässt sich nicht hacken.
##
## LEISTUNG: Ohne Auftrag nichts (persuade_orders._process steigt sofort aus, _hacks ist leer). radar_under prüft
## höchstens fünf Zylinder und einen Strahl – die Zielanzeige fragt das je Bild.

const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const HqRadar = preload("res://scripts/world/hq_radar.gd")
const Vision = preload("res://scripts/characters/vision.gd")

const HACK_TIME := 8.0              # Sekunden am Radar (Plan: 8 s)
const HACK_COLOR := Color(1.0, 0.5, 0.12)   # Hack-Orange (= hq_radar.HACK_COLOR)
const SPOT_REACH := 0.9             # so nah am Standplatz beginnt der Hack ...
const SPOT_STUCK := 2.2             # ... oder so nah, wenn die Navigation nicht weiter kommt und er steht
## ... oder so nah am RADAR selbst (Mitte), wenn Dachlüfter den Standplatz vom Lift abschneiden: Die Navigation endet
## dann am nächsten erreichbaren Punkt (Testkarte radar_test, Versteck B001: Platz in einer abgeriegelten Dachecke).
const RADAR_STUCK := 3.6
const HACK_BREAK := 1.6             # weiter weg gestoßen: Abbruch
const ROUTE_TIMEOUT := 120.0        # länger sucht niemand den Weg aufs Dach
const STUCK_TIME := 6.0             # so lange ohne Fortschritt auf der Dachfläche -> Abbruch (Weg versperrt)
const WITNESS_TICK := 0.5
const WITNESS_RANGE := 20.0         # Zeugen (Plan H3: HACK_WITNESS_RANGE)
const RALLY_RANGE := 30.0           # bewaffnete Leute der Zentrale, die auf den entdeckten Hacker losgehen
const HACK_NOTORIETY := 30.0        # Meldung an die Fahndung beim Auffliegen (vor Zeugen: Faktoren aus notoriety.gd)
const TYPE_TICK := 0.45             # Tippgeräusch
const SFX_TYPE_PATH := "res://audio/menu/draw_typing.wav"
const SFX_ABORT_PATH := "res://audio/menu/cancel.wav"
const SFX_TYPE_DB := -14.0
const SFX_SCAN_DB := -6.0
const LASER_FADE := 0.2
## Mausstrahl gegen den Trefferzylinder des Radars: so viel weiter als sein Radius (Zielhilfe bei Zoom 45).
const PICK_MARGIN := 0.35
## Mit diesen Waffen in der Hand bleibt ein Rechtsklick auf das Radar ein Schuss bzw. Wurf (Zerstören statt Hacken).
## "remote" (Remote Explosive, 2026-10-19): Der Klick heftet die Bombe ans Radar (remote_bombs.gd) – hochjagen statt hacken.
const BLAST_KINDS := ["rocket", "grenade", "satellite", "explosive", "mine", "graviton", "remote"]
const KEYS := ["police", "unguided", "militia", "church", "syndicate"]

enum Leg { ROUTE, RIDE, HACK }


## Ein Agent auf dem Weg zum Radar bzw. am Radar.
class Hack:
	var agent
	var radar = null            # hq_radar.gd (untypisiert: kann mit einem einstürzenden Haus freigegeben werden)
	var key := ""
	var entry = null            # BuildingInteriors.Entry der Zentrale
	var roof := -1              # Nummer des Dachs (floor_count)
	var spot := Vector3.INF     # Standplatz (Welt), eingerastet sobald das Dach gebaut ist
	var leg := 0                # Leg: 0 = ROUTE, 1 = RIDE, 2 = HACK
	var time := 0.0             # Gesamtzeit des Auftrags
	var repath := 0.0
	var best := INF             # kleinster Abstand zum Standplatz bisher (Steckt-fest-Erkennung auf dem Dach)
	var still := 0.0
	var roof_time := 0.0        # so lange schon auf dem Dach unterwegs (vorher zählt „steckt fest“ nicht)
	var laser: Node3D           # ScanLaser während des Hacks
	var health := 0.0           # Lebenspunkte im letzten Bild (Treffer = Abbruch)
	var witness := 0.0          # Restzeit bis zur nächsten Zeugenprüfung
	var typing := 0.0           # Restzeit bis zum nächsten Tippgeräusch
	var shown := 0.0            # Laufzeit des Hacks (Einblenden des Lasers)
	var detected := false       # schon aufgeflogen (Meldung, Banner und Jagd nur einmal)
	var had_weapon := false     # hatte die Waffe gezogen – nach dem Hack wieder in der Hand
	var mark := 0.0


## Von main.gd nachgereicht (über set()): Innenräume (Aufzug, Dach), Zentralen (Radare, Jagd), Kampf der NPC (Sicht,
## Reizen), Fahndung und Zielanzeige. Alle dürfen fehlen – dann gibt es eben keinen Hack.
var interiors
var faction_squads
var npc_combat
var notoriety
var target_info

var _hacks: Array[Hack] = []


func _init() -> void:
	name = "HackOrders"
	# Nach combat._process: Dort setzt jeder Agent je Bild facing_override neu – der Hacker soll das Radar ansehen.
	process_priority = 1


# ==============================================================================
#  ABFRAGEN (Zeiger, Zieltafel, combat)
# ==============================================================================

## Das Radar unter dem Mausstrahl (Kamera: from, dir) – oder null. Strahl gegen die senkrechten Trefferzylinder der
## Radare (höchstens fünf), der nächste zuerst; verdeckt ihn ein Gebäude (außer dem Haus unter der Maus, das als Gitter
## dasteht), zählt er nicht. Auch zerstörte und gehackte Radare: Die Tafel zeigt ihren Zustand, der Klick lehnt ab.
func radar_under(from: Vector3, dir: Vector3) -> Node3D:
	if faction_squads == null or not is_instance_valid(faction_squads) or not faction_squads.has_method("radar_of"):
		return null
	var best: Node3D = null
	var best_t := INF
	for key: String in KEYS:
		var radar = faction_squads.radar_of(key)
		if radar == null or not is_instance_valid(radar) or not radar.is_inside_tree() or not radar.is_visible_in_tree():
			continue
		var t := _cylinder_hit(from, dir, radar.scan_base(), HqRadar.RADIUS + PICK_MARGIN, radar.scan_height())
		if t < best_t:
			best_t = t
			best = radar
	if best == null or not _unblocked(from, dir, best, best_t):
		return null
	return best


## Was ein Rechtsklick auf dieses Radar gerade täte (Zeiger und Tafel): "ok", "hacking" (läuft schon), "hacked",
## "destroyed", "ally" (eigene Seite), "noroof" (nur sprengbar), "nobody" (kein Agent zu Fuß ausgewählt).
## agents (Multiplayer Stufe 0, 2026-11-17): Agenten eines Befehls (request); null = Auswahl und Fraktion des lokalen Spielers (Zeiger).
func hack_state(radar, agents = null) -> String:
	if radar == null or not is_instance_valid(radar):
		return "destroyed"
	match String(radar.state_name()):
		"hacked":
			return "hacked"
		"destroyed":
			return "destroyed"
	if _ally_hq(radar, _side_of(agents)):
		return "ally"
	if not radar.can_hack():
		return "noroof"
	for h in _hacks:
		if h.radar == radar:
			return "hacking"
	return "ok" if not _candidates(agents).is_empty() else "nobody"


## Fortschritt 0..1 des Radars (bleibt nach einer Unterbrechung stehen).
func progress_of(radar) -> float:
	if radar == null or not is_instance_valid(radar):
		return 0.0
	return clampf(float(radar.hack_progress), 0.0, 1.0)


## Wird dieses Radar gerade gehackt (Agent steht dran)?
func is_hacked_now(radar) -> bool:
	for h in _hacks:
		if h.radar == radar and h.leg == Leg.HACK:
			return true
	return false


## Hackt dieser Agent gerade (steht am Radar)?
func is_hacking(agent) -> bool:
	for h in _hacks:
		if h.agent == agent and h.leg == Leg.HACK:
			return true
	return false


## Hält ein ausgewählter Agent etwas in der Hand, mit dem der Rechtsklick das Radar zerstören soll (BLAST_KINDS)?
## agents (Multiplayer Stufe 0, 2026-11-17): die Abzug-Gruppe eines Befehls; null = Auswahl des lokalen Trupps (Zeiger, Altaufrufer).
func selection_blasts(agents = null) -> bool:
	if _squad == null:
		return false
	for agent in _pool(agents):
		if _picked(agent, agents) and agent.is_alive() and not agent.is_down and agent.weapon_drawn and agent.weapon_name != "" \
				and String(WeaponStats.of(agent.weapon_name).get("kind", "")) in BLAST_KINDS:
			return true
	return false


# ==============================================================================
#  AUFTRAG
# ==============================================================================

## Rechtsklick auf ein Radar (combat._request_hack). true = der Klick ist erledigt (kein Schuss). Lehnt das Radar ab
## (gehackt, zerstört, verbündet, ohne begehbares Dach), sagt das Banner warum – und der Klick bleibt ein Schuss,
## sobald eine echte Waffe in der Auswahl ist (wie persuade_orders._refuse).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls (combat: Abzug-Gruppe); null = Auswahl des lokalen Trupps.
func request(target: Node3D, agents = null) -> bool:
	var radar = target
	if radar == null or not is_instance_valid(radar) or not radar.has_method("can_hack") or _squad == null or _combat == null:
		return false
	var state := hack_state(radar, agents)
	match state:
		"hacking":
			_mark(radar)
			return true
		"nobody":
			return false
		"hacked", "destroyed", "ally", "noroof":
			return _refuse(state, agents)
	var entry = interiors.entry_of_collider(radar) if interiors != null and interiors.has_method("entry_of_collider") else null
	if entry == null or not entry.rooftop:
		return _refuse("noroof", agents)
	var agent = _pick_agent(radar, entry, agents)
	if agent == null:
		return false
	cancel(agent)
	_free_agent(agent)
	# Ein neuer Auftrag löst die anderen Laufaufträge dieses Agenten ab (Bekehren, Klonen, Zerstäuben)
	for other_name: String in ["persuade_orders", "clone_orders", "dissolve_orders"]:
		var other = _combat.get(other_name)
		if other != null and other != self and other.has_method("cancel"):
			other.cancel(agent)
	var h := Hack.new()
	h.agent = agent
	h.radar = radar
	h.key = String(radar.faction)
	h.entry = entry
	h.roof = int(interiors.rooftop_level(entry))
	h.mark = MARK_EVERY
	_hacks.append(h)
	_mark(radar)
	_go_there(agent)   # Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten
	_route(h, 0.0)
	return true


## Jeder Linksklick der Auswahl hebt ihre Aufträge auf (main.gd, persuade_orders.cancel_for_selection).
func cancel(agent) -> void:
	super(agent)
	for h in _hacks.duplicate():
		if h.agent == agent:
			_end(h, false)


func has_order(agent) -> bool:
	if super(agent):
		return true
	for h in _hacks:
		if h.agent == agent:
			return true
	return false


func _process(delta: float) -> void:
	super(delta)
	if _hacks.is_empty():
		return
	for h in _hacks.duplicate():
		if not _hacks.has(h):
			continue
		if h.leg == Leg.HACK:
			_update_hack(h, delta)
		else:
			_route(h, delta)


# ==============================================================================
#  WEG AUFS DACH
# ==============================================================================

func _route(h: Hack, step: float) -> void:
	var agent = h.agent
	if not is_instance_valid(agent) or agent.is_dead:
		_end(h, false)
		return
	if interiors.is_riding(agent):
		h.leg = Leg.RIDE   # in der Kabine: warten (unsichtbar, displaced)
		return
	if _agent_unable(agent):
		_end(h, false)
		return
	if _stop_for_radar(h):
		return
	h.time += step
	if h.time > ROUTE_TIMEOUT:
		_abort(h, "NO WAY TO THE RADAR")
		return
	h.leg = Leg.ROUTE
	h.mark -= step
	if h.mark <= 0.0:
		h.mark = MARK_EVERY
		_mark(h.radar)
	var here = interiors.building_of(agent)
	var level: int = interiors.floor_of(agent)
	if here != null and here != h.entry and level > 0:
		_lift_to(h, here, level, 0, step)   # in einem anderen Haus oben: erst hinunter
		return
	if here == h.entry and level == h.roof:
		_walk_to_spot(h, step)
		return
	_lift_to(h, h.entry, level if here == h.entry else 0, h.roof, step)


## Zum Aufzug dieser Etage gehen und fahren, sobald er dort steht (interiors.ride prüft die Nähe zur Kabine selbst).
func _lift_to(h: Hack, entry, level: int, target: int, step: float) -> void:
	var agent = h.agent
	if interiors.building_of(agent) == entry and interiors.ride(agent, target):
		h.leg = Leg.RIDE
		h.repath = 0.0
		return
	var spot: Vector3 = interiors.lift_spot(entry, maxi(level, 0))
	if not spot.is_finite():
		_abort(h, "NO WAY TO THE RADAR")
		return
	h.repath -= step
	if h.repath <= 0.0:
		h.repath = REPATH
		agent.move_to(spot)


## Auf dem Dach: zum Standplatz, dort beginnt der Hack. Kommt die Dachnavigation nicht näher, reicht SPOT_STUCK.
func _walk_to_spot(h: Hack, step: float) -> void:
	var agent = h.agent
	if not h.spot.is_finite():
		h.spot = _stand_spot(h)
	h.roof_time += step
	var flat := Vector2(agent.global_position.x - h.spot.x, agent.global_position.z - h.spot.z).length()
	var stopped: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished()
	var radar_pos: Vector3 = h.radar.global_position
	var to_radar := Vector2(agent.global_position.x - radar_pos.x, agent.global_position.z - radar_pos.z).length()
	if flat <= SPOT_REACH or (stopped and h.roof_time > 1.0 and (flat <= SPOT_STUCK or to_radar <= RADAR_STUCK)):
		_start_hack(h)
		return
	if flat < h.best - 0.2:
		h.best = flat
		h.still = 0.0
	else:
		h.still += step
		if h.still > STUCK_TIME:
			_abort(h, "NO WAY TO THE RADAR")
			return
	h.repath -= step
	if h.repath <= 0.0:
		h.repath = REPATH
		agent.move_to(h.spot)


## Standplatz in der Welt: Meta "radar_spot" des HQ-Körpers (Wahrzeichen, enable_roof) bzw. radar.hack_spot(),
## eingerastet auf die Navigation des Dachs.
func _stand_spot(h: Hack) -> Vector3:
	var wanted: Vector3 = h.radar.hack_spot()
	return interiors.snap_to_level(h.entry, h.roof, wanted)


# ==============================================================================
#  AM RADAR
# ==============================================================================

func _start_hack(h: Hack) -> void:
	var agent = h.agent
	agent.move_to(agent.global_position)
	# Bezugspunkt für HACK_BREAK ist, wo er wirklich steht (SPOT_STUCK erlaubt bis 2,2 m vom Standplatz)
	h.spot = Vector3(agent.global_position.x, h.spot.y, agent.global_position.z)
	h.leg = Leg.HACK
	h.health = float(agent.health)
	h.witness = 0.0
	h.typing = TYPE_TICK
	h.shown = 0.0
	# Waffe weg: Er arbeitet mit der Hand am Schrank (kein Gerät nötig). Hält er sie danach wieder in der Hand, war
	# das ein neuer Befehl des Spielers (combat._draw_weapons) – siehe _update_hack.
	h.had_weapon = bool(agent.weapon_drawn)
	if h.had_weapon:
		agent.weapon_drawn = false
	# Hand erhoben wie beim Klon-Scan (clone_orders._start_scan); weapon_changed stellt sie am Ende zurück
	agent.right_arm_pose = WeaponModel.AIM_ARM_POSE
	agent.right_elbow_pose = WeaponModel.AIM_ELBOW_POSE
	agent.right_arm_swing = 0.15
	var laser := ScanLaser.new()
	laser.set_color(HACK_COLOR)
	_combat.add_child(laser)
	h.laser = laser
	h.radar.set_hacking(true)
	if sfx != null:
		sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, h.radar.scan_base(), 0.05, SFX_SCAN_DB)
	_update_hack(h, 0.0)


func _update_hack(h: Hack, delta: float) -> void:
	var agent = h.agent
	if not is_instance_valid(agent) or agent.is_dead or _agent_unable(agent) or interiors.is_riding(agent):
		_end(h, false)
		return
	if _stop_for_radar(h):
		return
	if float(agent.health) < h.health - 0.5:
		_abort(h, "HACK INTERRUPTED")   # getroffen
		return
	h.health = float(agent.health)
	if agent.weapon_drawn:
		_end(h, false)   # der Spieler hat die Waffe gezogen: neuer Befehl
		return
	var flat := Vector2(agent.global_position.x - h.spot.x, agent.global_position.z - h.spot.z).length()
	if flat > HACK_BREAK or interiors.floor_of(agent) != h.roof:
		_abort(h, "HACK INTERRUPTED")   # weggestoßen
		return
	var radar = h.radar
	var base: Vector3 = radar.scan_base()
	# Zum Radar drehen – nach combat._process (process_priority), das facing_override je Bild neu setzt
	agent.facing_override = true
	agent.face_point = base + Vector3.UP * 1.4
	radar.hack_progress = minf(1.0, float(radar.hack_progress) + delta / HACK_TIME)
	h.shown += delta
	var to := Vector3(base.x - agent.global_position.x, 0.0, base.z - agent.global_position.z)
	var forward := to.normalized() if to.length_squared() > 0.01 else Vector3.FORWARD
	var origin: Vector3 = agent.global_position + Vector3.UP * (float(agent.body_height) * 0.7) + forward * 0.45
	if is_instance_valid(h.laser):
		h.laser.set_intensity(smoothstep(0.0, LASER_FADE, h.shown))
		h.laser.update_beam(origin, base, radar.scan_height(), delta, float(radar.hack_progress))
	h.typing -= delta
	if h.typing <= 0.0:
		h.typing = TYPE_TICK
		if sfx != null:
			sfx.play_file_at(SFX_TYPE_PATH, base, 0.12, SFX_TYPE_DB)
	h.witness -= delta
	if h.witness <= 0.0:
		h.witness = WITNESS_TICK
		_witness(h)
		if not _hacks.has(h):
			return
	if float(radar.hack_progress) >= 1.0:
		_complete(h)


## Fertig: Das Radar ist dauerhaft aus (hq_radar.hack – faction_squads sperrt den Nachschub und meldet es).
func _complete(h: Hack) -> void:
	var radar = h.radar
	var agent = h.agent
	_end(h, true)
	if radar != null and is_instance_valid(radar):
		radar.hack(agent)
	_feedback_sound(agent, Config.SFX_VISION_SWITCH)   # Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten


## Abbruch mit Meldung (und Abbruchton), z. B. getroffen oder das Radar ist weg.
func _abort(h: Hack, text: String) -> void:
	_end(h, false)
	if text != "":
		_say(text, HACK_COLOR, h.agent)
	if sfx != null and h.agent != null and is_instance_valid(h.agent):
		sfx.play_file_at(SFX_ABORT_PATH, h.agent.global_position, 0.0, -8.0)


## Auftrag beenden (fertig oder abgebrochen): Laser weg, Radar-Bildschirm zurück, Hand wieder so, wie die Waffe
## getragen wird, und eine vorher gezogene Waffe wieder in die Hand.
func _end(h: Hack, _done: bool) -> void:
	_hacks.erase(h)
	if is_instance_valid(h.laser):
		h.laser.queue_free()
	h.laser = null
	var hacked_now := false
	for other in _hacks:
		if other.radar == h.radar and other.leg == Leg.HACK:
			hacked_now = true
	if h.radar != null and is_instance_valid(h.radar) and not hacked_now:
		h.radar.set_hacking(false)
	var agent = h.agent
	if agent == null or not is_instance_valid(agent) or agent.is_dead:
		return
	if h.leg == Leg.HACK:
		agent.facing_override = false
		agent.weapon_changed.emit()   # Armhaltung der getragenen Waffe (agent._update_weapon_model)
		if h.had_weapon and not agent.weapon_drawn:
			agent.weapon_drawn = true
	elif h.leg == Leg.ROUTE and not interiors.is_riding(agent):
		agent.move_to(agent.global_position)   # stehen bleiben statt zum letzten Wegpunkt weiterzulaufen


## Ist das Radar noch zu hacken und die Zentrale noch da? Sonst den Auftrag beenden (true): zerstört oder Zentrale weg
## mit Meldung, schon gehackt (ein anderer war schneller) still.
func _stop_for_radar(h: Hack) -> bool:
	var radar = h.radar
	if radar == null or not is_instance_valid(radar) or not radar.is_inside_tree():
		_abort(h, "RADAR DESTROYED")
		return true
	if String(radar.state_name()) == "destroyed":
		_abort(h, "RADAR DESTROYED")
		return true
	if String(radar.state_name()) == "hacked":
		_end(h, false)
		return true
	if h.entry == null or not interiors.entries.has(h.entry) or not is_instance_valid(h.entry.body):
		_abort(h, "HQ DESTROYED")
		return true
	return false


# ==============================================================================
#  ZEUGENREGEL
# ==============================================================================

## Sieht jemand den Hacker? Jede lebende Person in WITNESS_RANGE, die zu ihm schaut (Sichtkegel), mit freier Sicht (ohne
## Trupp, Gefolge und Verbündete der Spielerseite) und jede Polizeidrohne (rundum). Dann: Tarnung weg, Bewaffnete und die
## Leute der Zentrale in RALLY_RANGE greifen an, Unbewaffnete fliehen; beim ersten Mal Fahndung, Jagd der Zentrale und Banner.
func _witness(h: Hack) -> void:
	var agent = h.agent
	var at: Vector3 = agent.global_position
	var side := Squads.faction_of(agent)   # Regel F (Multiplayer Stufe 0, 2026-11-17): Verbündete SEINER Fraktion verraten nichts
	var armed: Array = []
	var seen := false
	var police := false
	var crowd = _host_value("crowd")
	if crowd != null:
		for person in crowd.awake:
			if not _can_witness(person, side):
				continue
			# Höhe: wer erhöht steht, sieht weiter (Vision.in_reach, Nutzer 2026-10-21 „je höher man ist desto weiter“)
			var feet: Vector3 = (person as Node3D).global_position
			if not Vision.in_reach(feet, feet + Vector3.UP * Config.VISION_EYE, at, WITNESS_RANGE):
				continue
			# SICHTKEGEL: nur wer hinschaut (billig, vor dem Sichtstrahl); im Gefecht rundum (Vision.alerted)
			if not Vision.in_cone(person, at):
				continue
			if npc_combat == null or not npc_combat.has_line_of_sight(person, agent):
				continue
			seen = true
			if person.role == Config.ROLE_POLICE:
				police = true
			if _armed(person):
				armed.append(person)
			else:
				person.panic(at, 6.0)
	if not seen:
		seen = _drone_sees(agent)
		police = police or seen
	if not seen:
		return
	_combat.break_disguise(agent, null, "hack")
	if npc_combat != null:
		for person in armed:
			npc_combat.provoke(person, agent)
		# die Bewaffneten der Zentrale in der Nähe kommen dazu, auch ohne eigene Sicht (Alarm über Funk)
		if crowd != null:
			for person in crowd.awake:
				if not _can_witness(person, side) or not _armed(person) or armed.has(person):
					continue
				if String(Config.FACTION_OF_ROLE.get(person.role, "")) != h.key:
					continue
				if person.global_position.distance_to(at) <= RALLY_RANGE:
					npc_combat.provoke(person, agent)
	if h.detected:
		return
	h.detected = true
	if notoriety != null and notoriety.has_method("report"):
		notoriety.report(agent, HACK_NOTORIETY * (1.5 if police else 1.0), at, true)
	if faction_squads != null and is_instance_valid(faction_squads) and faction_squads.has_method("report_hack"):
		faction_squads.report_hack(h.key, agent)
	_say("HACK DETECTED – %s RADAR" % String(h.radar.short_name()), Color(1.0, 0.3, 0.2), agent)


## Zählt diese Figur als Zeuge? Lebend, auf den Beinen, in der Welt, kein Gefolgsmann – und nicht von der Seite des
## Spielers (Kirche/Unguided als Spielerfraktion: deren Leute verraten niemanden).
## side_faction (Multiplayer Stufe 0, 2026-11-17, Regel F): Fraktion des Trupps des Hackers; "" = PlayerFaction.current.
func _can_witness(person, side_faction := "") -> bool:
	if person == null or not is_instance_valid(person) or person.is_dead or person.is_down or person.displaced:
		return false
	if person.get("persuaded_by") != null:
		return false
	var ally := PlayerFaction.ally(side_faction if side_faction != "" else PlayerFaction.current)
	if ally != "" and String(Config.FACTION_OF_ROLE.get(person.role, "")) == ally and not person.has_meta("mission_hostile"):
		return false
	return true


## Trägt die Figur eine Waffe (dieselbe Regel wie bystanders._armed)?
static func _armed(person) -> bool:
	return person.role in Config.HARD_ROLES or String(person.weapon_name) != ""


## Sieht eine Polizeidrohne den Hacker (in Reichweite, freie Sicht gegen Gebäude)?
func _drone_sees(agent) -> bool:
	var drones = _host_value("police_drones")
	if drones == null or not ("drones" in drones):
		return false
	var chest: Vector3 = agent.global_position + Vector3.UP * 1.2
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	for d in drones.drones:
		if not drones.alive(d) or bool(d.asleep):
			continue
		var eye: Vector3 = d.node.global_position
		if eye.distance_to(chest) > WITNESS_RANGE:
			continue
		if space == null:
			return true
		var query := PhysicsRayQueryParameters3D.create(eye, chest, Config.LAYER_BUILDINGS)
		if space.intersect_ray(query).is_empty():
			return true
	return false


# ==============================================================================
#  HILFEN
# ==============================================================================

## Der Agent für diesen Auftrag: ein ausgewählter zu Fuß, der schon in dieser Zentrale steht, sonst der nächste am
## Radar. Ein Agent, der schon zu einem anderen Radar unterwegs ist, nur, wenn alle anderen es auch sind.
## agents: die Agenten des Befehls (null = Auswahl des lokalen Trupps; Multiplayer Stufe 0, 2026-11-17).
func _pick_agent(radar, entry, agents = null):
	var base: Vector3 = radar.scan_base()
	var best = null
	var best_d := INF
	for agent in _candidates(agents):
		var d: float = agent.global_position.distance_to(base)
		if interiors.building_of(agent) == entry:
			d -= 1000.0   # schon im Haus: der geht
		if _has_hack(agent):
			d += 500.0
		if d < best_d:
			best_d = d
			best = agent
	return best


func _has_hack(agent) -> bool:
	for h in _hacks:
		if h.agent == agent:
			return true
	return false


## Ausgewählte, lebende Agenten zu Fuß – ohne Gerät: Hacken kann jeder (persuade_orders._candidates verlangt eins).
## agents: die Agenten des Befehls; null = die ausgewählten des lokalen Trupps (persuade_orders._pool/_picked).
func _candidates(agents = null) -> Array:
	var result: Array = []
	if _squad == null:
		return result
	for agent in _pool(agents):
		if not _picked(agent, agents) or not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.displaced:
			continue
		if agent.is_psycho():
			continue
		result.append(agent)
	return result


## Das verbündete HQ der Spielerseite (Kirche, Unguided): Ihr Nachschub ist kein Gegner.
## side_faction (Multiplayer Stufe 0, 2026-11-17, Regel F): Fraktion des Trupps des Befehls; "" = PlayerFaction.current.
static func _ally_hq(radar, side_faction := "") -> bool:
	var ally := PlayerFaction.ally(side_faction if side_faction != "" else PlayerFaction.current)
	return ally != "" and String(radar.faction) == ally


## agents: Gruppe des Befehls (null = Auswahl des lokalen Trupps; Multiplayer Stufe 0, 2026-11-17).
func _refuse(reason: String, agents = null) -> bool:
	if _group_has_gun(agents):
		return false   # der Klick wird zum Schuss (Gewehre richten nichts aus, aber der Spieler will schießen)
	var who: Variant = [] if agents == null else agents   # Multiplayer Stufe 3: Besitzer der Auskunft (leer = lokal)
	match reason:
		"hacked":
			_say("RADAR ALREADY HACKED", HACK_COLOR, who)
		"destroyed":
			_say("RADAR DESTROYED", HACK_COLOR, who)
		"ally":
			_say("ALLIED HQ – NO HACK", HACK_COLOR, who)
		"noroof":
			_say("RADAR OUT OF REACH – EXPLOSIVES ONLY", HACK_COLOR, who)
	return true


## Orangefarbener Ring am Fuß des Radars, der sich zusammenzieht: „dorthin“.
func _mark(target: Node3D) -> void:
	if _combat == null or target == null or not is_instance_valid(target) or not target.has_method("scan_base"):
		return
	Fx.ring(_combat, target.scan_base(), 1.9, 0.8, HACK_COLOR, 0.5, 0.14)


## Banner in Hack-Orange (oder eigener Farbe). who (Multiplayer Stufe 3, 2026-11-18): Agent bzw. Befehlsgruppe, deren Besitzer die
## Meldung bekommt (notoriety_banner.post_for); null = lokal wie bisher.
func _say(text: String, color := HACK_COLOR, who = null) -> void:
	if _banner != null and text.strip_edges() != "":
		if who != null and _banner.has_method("post_for"):
			_banner.post_for(who, text, color)
		else:
			_banner.post(text, color)


## Wert eines Feldes im Elternknoten (main.gd: crowd, police_drones) – dort hängt dieser Knoten. null, wenn es fehlt.
func _host_value(field: String):
	var node := get_parent()
	while node != null:
		var value = node.get(field)
		if value != null:
			return value
		node = node.get_parent()
	return null


## Strahl gegen einen senkrechten Zylinder (Fuß base, Radius r, Höhe height): Eintrittsparameter t oder INF.
static func _cylinder_hit(from: Vector3, dir: Vector3, base: Vector3, r: float, height: float) -> float:
	var ox := from.x - base.x
	var oz := from.z - base.z
	var a := dir.x * dir.x + dir.z * dir.z
	var t0 := -INF
	var t1 := INF
	if a < 0.000001:
		if ox * ox + oz * oz > r * r:
			return INF
	else:
		var b := 2.0 * (ox * dir.x + oz * dir.z)
		var c := ox * ox + oz * oz - r * r
		var disc := b * b - 4.0 * a * c
		if disc < 0.0:
			return INF
		var root := sqrt(disc)
		t0 = (-b - root) / (2.0 * a)
		t1 = (-b + root) / (2.0 * a)
	# Höhenband [base.y, base.y + height]
	var y0 := base.y - 0.1
	var y1 := base.y + height
	if absf(dir.y) < 0.000001:
		if from.y < y0 or from.y > y1:
			return INF
	else:
		var ta := (y0 - from.y) / dir.y
		var tb := (y1 - from.y) / dir.y
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	if t1 < t0 or t1 < 0.0:
		return INF
	return maxf(t0, 0.0)


## Verdeckt etwas das Radar? Strahl bis kurz vor den Zylinder gegen Gebäude – ohne das Radar selbst und ohne das Haus
## unter der Maus (Gitter, siehe combat.hover_rids).
func _unblocked(from: Vector3, dir: Vector3, radar: Node3D, t: float) -> bool:
	var world := get_viewport().world_3d if get_viewport() != null else null
	if world == null or t <= 0.4:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * (t - 0.3), Config.LAYER_BUILDINGS)
	var skip: Array[RID] = []
	if _combat != null and _combat.has_method("hover_rids"):
		skip.append_array(_combat.hover_rids())
	if radar is CollisionObject3D:
		skip.append((radar as CollisionObject3D).get_rid())
	query.exclude = skip
	return world.direct_space_state.intersect_ray(query).is_empty()
