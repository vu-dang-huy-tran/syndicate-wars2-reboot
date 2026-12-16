extends "res://scripts/characters/persuade_orders.gd"
## power_orders.gd – STROMKASTEN UND STROMVERTEILER ABSCHALTEN ODER REPARIEREN (Nutzer 2026-10-13: „Jedes Haus hat außen einen
## Stromkasten. Jeder Block hat zusätzlich einen Stromverteiler. Wenn ich ihn kaputtschieße oder deaktiviere, gibt es dort keinen
## Strom mehr … Jeder kann einen Stromkasten aber wieder reparieren.“ – „Ausschalten dauert 10 Sekunden. Reparieren 1 Minute.“)
## Das Netz selbst (Zustände, Kästen, Dunkelheit) ist power_grid.gd, die Reparaturtrupps der Stadt und der gemeinsame Arbeitsstand
## am Kasten stehen in power_repair.gd. Hier: was ein AGENT am Kasten tut.
##
## AUSLÖSEN: Rechtsklick auf einen Stromkasten oder Stromverteiler (main.gd fragt request_box() VOR combat.set_trigger; das Ziel kommt
## aus der Zielanzeige, target_info.hovered_power – Zeiger, Tafel und Klick sehen dasselbe Objekt). Eine Person unter dem Zeiger
## geht vor (dann gibt es kein Objektziel). Was der Klick tut, sagt action_for:
##   "off"     Kasten läuft (ON): ein Agent geht hin und SCHALTET IHN AB – SWITCH_SECONDS (10 s) am Kasten.
##   "repair"  Kasten aus (OFF) oder zerstört (DESTROYED): ein Agent geht hin und REPARIERT – REPAIR_SECONDS (60 s).
##   "shoot"   ein Ausgewählter hat eine schießende Waffe GEZOGEN und der Kasten steht noch: Der Klick bleibt ein Schuss
##             (combat) – kaputtschießen ist der andere Weg, den Strom abzustellen. Ein zerstörter Kasten ist kein Schussziel mehr,
##             auf ihn heißt der Klick immer „reparieren“.
##   "working" an diesem Kasten arbeitet schon ein Agent: nur die Markierung.
##   ""        nichts zu tun (kein Agent zu Fuß ausgewählt, kein Netz) – der Klick läuft wie immer an combat.
## Zieht ein Ausgewählter eine Leiche, wirft der Rechtsklick sie (combat._request_throw) – dann nimmt dieser Auftrag nichts.
##
## WER GEHT: der nächste ausgewählte Agent zu Fuß (ein als Techniker getarnter geht vor, COVER_FIRST); wer schon an einem anderen
## Kasten ist, nur, wenn alle es sind. Steht er oben in einem Haus, fährt er erst mit dem Aufzug hinunter (wie
## hack_orders._lift_to). Standplatz: vor der Fassade bzw. neben dem Verteiler (power_repair.stand_spot).
## DIE ARBEIT: Waffe weg (eine vorher gezogene kommt danach zurück), Blick zum Kasten, beide Hände vorn, Tippen bzw. Werkzeug-
## geräusche, beim Reparieren Funken. Der Fortschritt steht AM KASTEN (power_repair.work_add) und bleibt bei einer Unterbrechung
## stehen – der nächste Auftrag (oder ein Techniker der Stadt) macht dort weiter; über dem Kasten zeigt ein Ring, wie weit es ist.
## UNTERBROCHEN durch: einen Treffer, weiter als BREAK vom Platz gestoßen, einen neuen Befehl (Linksklick der Auswahl, Waffe
## gezogen, ein anderer Auftrag – Bekehren, Klonen, Zustoßen, Hacken, Leiche), Agent handlungsunfähig, Kasten anders umgeschaltet
## (jemand anderes war schneller) oder weg.
## ZEUGEN (wie die übrigen gesehenen Taten, notoriety.report_witnessed): Alle WITNESS_TICK s der Arbeit fragt die Fahndung, ob
## jemand den Agenten sieht (Sichtkegel, Polizei zählt stärker) – gesehen heißt Punkte und VERDÄCHTIG (suspicious). Ohne Zeugen
## passiert nichts. Abschalten wiegt schwerer als Reparieren.
## ALS TECHNIKER GETARNT (Nutzer 2026-10-13: „Ich kann den Kasten ausschalten, wenn ich als Reparateur geklont getarnt bin – ohne
## Verdacht.“): Trägt der Agent per Clone Shield den Körper eines Technikers (agent.clone_trade == TRADE_TECHNICIAN – das Meta
## "trade" der Leute von power_repair, auch Start als Klon), meldet ihn KEIN Zeuge, auch keine Wache der Zentrale und keine Polizei:
## Ein Techniker in Arbeitsmontur am Kasten ist dort Alltag. Gilt für Abschalten UND Reparieren. Alles andere bleibt (gezogene Waffe gesehen,
## Rennen, Treffer bricht die Tarnung, Klonen gesehen = Alarm, Polizei-Scan). Geprüft wird je Bild (disguised_as_technician):
## Fliegt die Tarnung mitten in der Arbeit auf, fragt sofort wieder die Zeugenregel. Der Getarnte trägt mit dem geklonten Körper
## auch den Isolierhandschuh der Montur, und der wirft wie bei den Technikern der Stadt das kleine Holo-Diagnosebild über seinen
## linken Unterarm (power_repair.holo_keep, nur Bild; weg, sobald er geht oder die Tarnung fällt). Einen Koffer stellt er nicht
## mehr ab (Nutzer 2026-10-13: „Techniker weniger prominent und ohne Koffer gestalten.“) – er arbeitet mit bloßen Händen.
##
## LEISTUNG: Ohne Auftrag nichts außer dem Ring-Takt (power_repair.rings_tick, eine leere Prüfung). wreck_under prüft nur die
## wenigen zerstörten Kästen (power_repair.wrecks) und einen Strahl.

const PowerRepair = preload("res://scripts/world/power_repair.gd")

const ARRIVE_PAD := 0.85            # so nah über den Radius des Kastens hinaus beginnt die Arbeit ...
const STUCK_PAD := 2.4              # ... oder so nah, wenn die Navigation nicht weiter kommt (Verteiler steht im Weg)
const STUCK_STILL := 1.2            # so lange ohne Bewegung gilt er als „kommt nicht weiter“
const BREAK := 1.4                  # weiter weg gestoßen: Unterbrechung
const ROUTE_TIMEOUT := 90.0
const STUCK_TIME := 8.0             # so lange ohne Bewegung auf dem Weg -> „kein Weg“
const WITNESS_TICK := 1.0
const WITNESS_OFF := 4.0            # Fahndungspunkte je gesehenem Takt beim Abschalten ...
const WITNESS_REPAIR := 2.0         # ... und beim Reparieren
const WITNESS_WHY := "sabotage"     # Grund für die Fahndung (notoriety.reason; Banner: „– SEEN TAMPERING WITH POWER“)
## Beruf der Techniker (Meta "trade" der Figuren von power_repair, agent.clone_trade im Klon) – so getarnt meldet niemand die Arbeit
const TRADE_TECHNICIAN := "technician"
const COVER_FIRST := 40.0           # als Techniker getarnt geht vor, solange er höchstens so viel weiter weg ist (_pick_agent)
const SOUND_TICK := 0.45
const SPARK_EVERY := Vector2(0.7, 1.4)
const SFX_TYPE_PATH := "res://audio/menu/draw_typing.wav"
const SFX_TOOL_PATH := "res://audio/menu/weapon_solid.wav"
const SFX_DONE_PATH := "res://audio/menu/map_lock.wav"
const SFX_ABORT_PATH := "res://audio/menu/cancel.wav"
const SFX_TYPE_DB := -14.0
const SFX_TOOL_DB := -14.0
const PICK_RANGE := 90.0            # Mausstrahl für Wracks: so weit
const PICK_MARGIN := 0.2            # Trefferzylinder eines Wracks: so viel dicker (Zielhilfe)
## Arbeitshaltung wie power_repair._pose (Hände vorn auf Brusthöhe)
const WORK_ARM := 0.9
const WORK_ELBOW := 0.8
const WORK_SWAY := 0.09
const WORK_INWARD := 0.3

enum Leg { WALK, RIDE, WORK }


## Ein Agent auf dem Weg zum Kasten bzw. am Kasten.
class Job:
	var agent
	var prop                  # props.gd Prop des Kastens
	var record                # Eintrag von power_grid.gd
	var mode := ""            # PowerRepair.MODE_OFF / MODE_REPAIR
	var spot := Vector3.INF   # Standplatz vor dem Kasten
	var leg := 0              # Leg
	var time := 0.0
	var repath := 0.0
	var still := 0.0          # so lange schon ohne Bewegung (Weg: „kein Weg“ bzw. am Kasten „kommt nicht weiter“)
	var health := 0.0
	var witness := 0.0
	var sound := 0.0
	var spark := 0.0
	var had_weapon := false
	var mark := 0.0
	var at := Vector3.ZERO    # unterwegs: wo er zuletzt merklich stand (Steckt-fest), bei der Arbeit: sein Platz (BREAK)
	var pose_t := 0.0
	var cover := false        # bei der Arbeit: als Techniker getarnt (disguised_as_technician, je Bild neu) – keine Zeugenmeldung


## Von main.gd nachgereicht (über set()), alle dürfen fehlen
var interiors
var notoriety

var _jobs: Array[Job] = []


func _init() -> void:
	name = "PowerOrders"
	# Nach combat._process: Dort setzt jeder Agent je Bild facing_override neu – der Arbeiter soll den Kasten ansehen
	process_priority = 1


# ==============================================================================
#  ABFRAGEN (Zeiger, Zieltafel, main.gd)
# ==============================================================================

static func is_power_prop(prop) -> bool:
	return PowerRepair.is_power_prop(prop)


## Steckt dieser Agent per Clone Shield im Körper eines Technikers (Kopf: ALS TECHNIKER GETARNT)? Lebend, Tarnung läuft
## (disguise_time > 0) und das Vorbild trug das Meta "trade" = TRADE_TECHNICIAN (agent.clone_trade). Untypisiert und über get(),
## damit Tests und fremde Figuren nicht stolpern.
static func disguised_as_technician(agent) -> bool:
	if agent == null or not is_instance_valid(agent) or agent.get("is_dead") == true:
		return false
	var time: Variant = agent.get("disguise_time")
	if not (time is float or time is int) or float(time) <= 0.0:
		return false
	return str(agent.get("clone_trade")) == TRADE_TECHNICIAN


## Arbeitet an diesem Kasten ein als Techniker getarnter Agent – oder ginge auf den Rechtsklick hin einer (derselbe, den
## request_box schickte)? Die Kastentafel sagt es dazu (target_info._power_info), damit der Spieler VOR dem Klick weiß, dass
## niemand es meldet.
func cover_for(prop) -> bool:
	var job := job_on(prop)
	if job != null:
		return disguised_as_technician(job.agent)
	if not is_power_prop(prop) or _squad == null or _combat == null:
		return false
	return disguised_as_technician(_pick_agent(prop))


## Was ein Rechtsklick auf diesen Kasten jetzt täte: "off", "repair", "shoot", "working" oder "" (siehe Kopf).
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten eines Befehls (request_box); null = Auswahl des lokalen Trupps (Zeiger, Tafel).
func action_for(prop, agents = null) -> String:
	if not is_power_prop(prop) or _squad == null or _combat == null:
		return ""
	var record: Variant = PowerRepair.record_of(prop)
	if record == null:
		return ""
	var state := PowerRepair.state_of(record)
	if state != PowerRepair.STATE_DESTROYED and _shooting(agents):
		return "shoot"
	if _candidates(agents).is_empty():
		return ""
	if job_on(prop) != null:
		return "working"
	return "off" if state == PowerRepair.STATE_ON else "repair"


## Arbeitet gerade ein Agent an diesem Kasten (oder ist dorthin unterwegs)? Der Auftrag oder null.
func job_on(prop) -> Job:
	for job in _jobs:
		if job.prop == prop:
			return job
	return null


## Art des laufenden Auftrags an diesem Kasten (PowerRepair.MODE_OFF "switch", MODE_REPAIR "repair") oder "" (Zeiger über einem
## Kasten, an dem gerade gearbeitet wird)
func job_mode(prop) -> String:
	var job := job_on(prop)
	return job.mode if job != null else ""


## Der Agent, der zu diesem Kasten unterwegs ist bzw. dort arbeitet – oder null (Tafel: „By agent 2“)
func worker_of(prop):
	var job := job_on(prop)
	return job.agent if job != null and is_instance_valid(job.agent) else null


## Ein ZERSTÖRTER Kasten unter dem Mausstrahl (props.trace sieht ihn nicht mehr, er bleibt aber Ziel: reparieren) – oder null.
## target_info fragt das nur, wenn props.trace nichts gefunden hat.
## Nur die wenigen Wracks (power_repair.wrecks), Trefferzylinder wie props.gd; verdeckt ein Gebäude (außer dem Haus unter der Maus,
## see_box/hover_rids) oder der Boden, zählt er nicht.
func wreck_under(from: Vector3, dir: Vector3, see_box := AABB()) -> Variant:
	# Das Netz sucht selbst (power_grid.pick: Zylinder mit Zugabe, Sichtlinie, auch Wracks) – dann gilt sein Treffer, auch ein
	# heiler Kasten, den props.trace knapp verfehlt hat (Pixel-Look: aus der Ferne ein paar Bildpunkte)
	var picked := PowerRepair.pick_prop(from, dir)
	if bool(picked[1]):
		var found: Variant = picked[0]
		return found if is_power_prop(found) and not bool(found.hidden) else null
	var wrecks := PowerRepair.wrecks()
	if wrecks.is_empty():
		return null
	var best = null
	var best_t := INF
	for prop in wrecks:
		if prop == null or bool(prop.hidden) or (prop.node != null and not is_instance_valid(prop.node)):
			continue
		var foot: Vector3 = prop.position
		if see_box.size != Vector3.ZERO and see_box.has_point(foot + Vector3.UP * float(prop.height) * 0.5):
			continue
		var t := _cylinder_hit(from, dir, foot, float(prop.radius) + PICK_MARGIN, float(prop.height))
		if t < best_t and t <= PICK_RANGE:
			best_t = t
			best = prop
	if best == null or not _unblocked(from, dir, best_t):
		return null
	return best


# ==============================================================================
#  AUFTRAG
# ==============================================================================

## Rechtsklick auf einen Kasten (main.gd, vor combat.set_trigger). true = der Klick ist erledigt (kein Schuss, kein Waffenziehen).
## Eigener Name statt request(): persuade_orders.request erwartet eine Figur (Node3D), ein Kasten ist ein props.gd-Prop.
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls POWER_BOX (verbs_agent.gd); null = Auswahl des lokalen Trupps.
func request_box(target, agents = null) -> bool:
	if not is_power_prop(target) or _squad == null or _combat == null:
		return false
	if _hauling_selected(agents):
		return false   # Leiche in der Hand: der Rechtsklick wirft sie (combat._request_throw)
	var prop = target
	var record: Variant = PowerRepair.record_of(prop)
	if record == null:
		return false
	match action_for(prop, agents):
		"working":
			_mark_box(prop)
			return true
		"off", "repair":
			pass
		_:
			return false
	var agent = _pick_agent(prop, agents)
	if agent == null:
		return false
	cancel(agent)
	_free_agent(agent)
	# Ein neuer Auftrag löst die anderen Laufaufträge dieses Agenten ab (Bekehren, Klonen, Zerstäuben, Hacken)
	for other_name: String in ["persuade_orders", "clone_orders", "dissolve_orders", "hack_orders"]:
		var other = _combat.get(other_name)
		if other != null and other != self and is_instance_valid(other) and other.has_method("cancel"):
			other.cancel(agent)
	var job := Job.new()
	job.agent = agent
	job.prop = prop
	job.record = record
	job.mode = PowerRepair.MODE_OFF if PowerRepair.state_of(record) == PowerRepair.STATE_ON else PowerRepair.MODE_REPAIR
	job.spot = PowerRepair.stand_spot(prop, record, _navigation, agent.global_position)
	job.mark = MARK_EVERY
	job.at = agent.global_position
	_jobs.append(job)
	_mark_box(prop)
	_go_there(agent)   # Multiplayer Stufe 3 (2026-11-18): an den Besitzer des Agenten
	_route(job, 0.0)
	return true


## Jeder Linksklick der Auswahl hebt ihre Aufträge auf (main.gd, persuade_orders.cancel_for_selection) – still, der Fortschritt
## bleibt am Kasten.
func cancel(agent) -> void:
	super(agent)
	for job in _jobs.duplicate():
		if job.agent == agent:
			_end(job)


func has_order(agent) -> bool:
	if super(agent):
		return true
	for job in _jobs:
		if job.agent == agent:
			return true
	return false


## Arbeitet dieser Agent gerade an einem Kasten (steht dort)?
func is_working(agent) -> bool:
	for job in _jobs:
		if job.agent == agent and job.leg == Leg.WORK:
			return true
	return false


func _process(delta: float) -> void:
	super(delta)
	PowerRepair.rings_tick()
	if _jobs.is_empty():
		return
	for job in _jobs.duplicate():
		if not _jobs.has(job):
			continue
		if job.leg == Leg.WORK:
			_work(job, delta)
		else:
			_route(job, delta)


# ==============================================================================
#  WEG ZUM KASTEN
# ==============================================================================

func _route(job: Job, step: float) -> void:
	var agent = job.agent
	if not is_instance_valid(agent) or agent.is_dead:
		_end(job)
		return
	if interiors != null and interiors.is_riding(agent):
		job.leg = Leg.RIDE   # in der Kabine: warten (unsichtbar, displaced)
		return
	if _agent_unable(agent) or _taken_elsewhere(agent):
		_end(job)
		return
	if _stop_for_box(job):
		return
	job.time += step
	if job.time > ROUTE_TIMEOUT:
		_abort(job, "NO WAY TO THE %s" % PowerRepair.kind_name(job.prop).to_upper())
		return
	job.leg = Leg.WALK
	job.mark -= step
	if job.mark <= 0.0:
		job.mark = MARK_EVERY
		_mark_box(job.prop)
	# Oben in einem Haus: erst hinunter (Kästen und Verteiler stehen draußen am Boden)
	if interiors != null:
		var here = interiors.building_of(agent)
		var level: int = interiors.floor_of(agent)
		if here != null and level > 0:
			_lift_down(job, here, level, step)
			return
	var prop = job.prop
	var flat := _flat(agent.global_position, prop.position)
	# Steckt er fest? Gemessen an der BEWEGUNG, nicht am Abstand: Der Weg um einen Block herum führt erst einmal weg vom Kasten.
	if _flat(agent.global_position, job.at) > 0.25:
		job.at = agent.global_position
		job.still = 0.0
	else:
		job.still += step
		if job.still > STUCK_TIME:
			_abort(job, "NO WAY TO THE %s" % PowerRepair.kind_name(prop).to_upper())
			return
	var stopped: bool = agent.nav_agent != null and agent.nav_agent.is_navigation_finished()
	var radius := float(prop.radius)
	if flat <= radius + ARRIVE_PAD or ((stopped or job.still > STUCK_STILL) and flat <= radius + STUCK_PAD and job.time > 0.4):
		_start_work(job)
		return
	job.repath -= step
	if job.repath <= 0.0:
		job.repath = REPATH
		agent.move_to(job.spot if job.spot.is_finite() else prop.position)


## Zum Aufzug dieser Etage gehen und hinunterfahren (interiors.ride prüft die Nähe zur Kabine selbst) – wie hack_orders._lift_to.
func _lift_down(job: Job, entry, level: int, step: float) -> void:
	var agent = job.agent
	if interiors.ride(agent, 0):
		job.leg = Leg.RIDE
		job.repath = 0.0
		return
	var spot: Vector3 = interiors.lift_spot(entry, level)
	if not spot.is_finite():
		_abort(job, "NO WAY TO THE %s" % PowerRepair.kind_name(job.prop).to_upper())
		return
	job.repath -= step
	if job.repath <= 0.0:
		job.repath = REPATH
		agent.move_to(spot)


# ==============================================================================
#  AM KASTEN
# ==============================================================================

func _start_work(job: Job) -> void:
	var agent = job.agent
	agent.move_to(agent.global_position)
	job.leg = Leg.WORK
	job.at = agent.global_position
	job.health = float(agent.health)
	job.witness = 0.0
	job.sound = SOUND_TICK
	job.spark = randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
	job.pose_t = randf() * 10.0
	# Waffe weg: Er arbeitet mit beiden Händen. Hält er sie danach wieder in der Hand, war das ein neuer Befehl (siehe _work).
	job.had_weapon = bool(agent.weapon_drawn)
	if job.had_weapon:
		agent.weapon_drawn = false
	# Als Techniker getarnt: keine Zeugenmeldung, Holo vom Handschuh wie bei den Technikern der Stadt (der Blick zum Kasten kommt
	# erst in _work)
	job.cover = disguised_as_technician(agent)
	_work(job, 0.0)


func _work(job: Job, delta: float) -> void:
	var agent = job.agent
	if not is_instance_valid(agent) or agent.is_dead or _agent_unable(agent) or (interiors != null and interiors.is_riding(agent)):
		_end(job)
		return
	if _taken_elsewhere(agent):
		_end(job)
		return
	if _stop_for_box(job):
		return
	if float(agent.health) < job.health - 0.5:
		_abort(job, _interrupted_text(job))   # getroffen
		return
	job.health = float(agent.health)
	if agent.weapon_drawn:
		_end(job)   # der Spieler hat die Waffe gezogen: neuer Befehl
		return
	if _flat(agent.global_position, job.at) > BREAK:
		_abort(job, _interrupted_text(job))   # weggestoßen
		return
	# TARNUNG ALS TECHNIKER je Bild neu: Läuft sie ab oder fliegt sie auf (Vorbild sieht ihn, Zeitende), gilt AB SOFORT die
	# Zeugenregel – Frage gleich in diesem Bild statt erst nach dem Rest des WITNESS_TICK – und das Holo erlischt.
	var cover := disguised_as_technician(agent)
	if cover != job.cover:
		job.cover = cover
		if not cover:
			job.witness = 0.0
	var prop = job.prop
	# Zum Kasten drehen – nach combat._process (process_priority), das facing_override je Bild neu setzt
	agent.facing_override = true
	agent.face_point = PowerRepair.center_of(prop)
	job.pose_t += delta
	_pose(agent, job.pose_t)
	job.sound -= delta
	if job.sound <= 0.0:
		job.sound = SOUND_TICK
		if sfx != null:
			if job.mode == PowerRepair.MODE_OFF:
				sfx.play_file_at(SFX_TYPE_PATH, prop.position, 0.12, SFX_TYPE_DB)
			elif randf() < 0.45:
				sfx.play_file_at(SFX_TOOL_PATH, prop.position, 0.15, SFX_TOOL_DB)
	if job.mode == PowerRepair.MODE_REPAIR:
		job.spark -= delta
		if job.spark <= 0.0:
			job.spark = randf_range(SPARK_EVERY.x, SPARK_EVERY.y)
			Fx.sparks(_combat, PowerRepair.center_of(prop), PowerRepair.SPARK_COLOR, 6, 2.2)
	job.witness -= delta
	if job.witness <= 0.0:
		job.witness = WITNESS_TICK
		_witness(job)
	var color := PowerRepair.OFF_COLOR if job.mode == PowerRepair.MODE_OFF else PowerRepair.REPAIR_COLOR
	var progress := PowerRepair.work_add(prop, job.mode, delta / PowerRepair.seconds(job.mode), _combat, agent)
	if job.cover and _combat is Node3D:
		PowerRepair.holo_keep(_combat as Node3D, prop, job.record, agent, progress, color)   # Handschuh des Getarnten: Holo-Diagnose
	if progress >= 1.0:
		_complete(job, color)


## Fertig: Kasten umschalten (power_grid), Banner, Ton, Funken; der Agent steht wieder wie vorher.
func _complete(job: Job, color: Color) -> void:
	var prop = job.prop
	var record = job.record
	var agent = job.agent
	var label := PowerRepair.label_of(prop, record)
	var what := PowerRepair.kind_name(prop).to_upper()
	_end(job)
	PowerRepair.work_done(prop)
	if job.mode == PowerRepair.MODE_OFF:
		PowerRepair.switch_off(record, agent)
		_say("%s OFF – %s" % [what, label], color, agent)
	else:
		PowerRepair.repair(record, agent)
		_say("POWER RESTORED – %s" % label, color, agent)
	PowerRepair.poke(prop)   # die Reparaturtrupps sehen es im nächsten Takt
	Fx.sparks(_combat, PowerRepair.center_of(prop), color, 12, 3.0)
	if sfx != null:
		sfx.play_file_at(SFX_DONE_PATH, prop.position, 0.05, -6.0)


func _interrupted_text(job: Job) -> String:
	return "SWITCH-OFF INTERRUPTED" if job.mode == PowerRepair.MODE_OFF else "REPAIR INTERRUPTED"


## Abbruch mit Meldung und Abbruchton (getroffen, weggestoßen, kein Weg, Kasten weg). Der Fortschritt bleibt am Kasten.
func _abort(job: Job, text: String) -> void:
	_end(job)
	if text != "":
		_say(text, REFUSE_COLOR, job.agent)
	if sfx != null and job.agent != null and is_instance_valid(job.agent):
		sfx.play_file_at(SFX_ABORT_PATH, job.agent.global_position, 0.0, -8.0)


## Auftrag beenden (fertig oder abgebrochen): Blick und Arme zurück, eine vorher gezogene Waffe wieder in die Hand; auf dem Weg
## stehen bleiben statt zum letzten Wegpunkt weiterzulaufen.
func _end(job: Job) -> void:
	_jobs.erase(job)
	var agent = job.agent
	PowerRepair.work_release(job.prop, agent)   # Record.worker frei – der Fortschritt bleibt am Kasten
	if agent == null or not is_instance_valid(agent) or agent.is_dead:
		return
	if job.leg == Leg.WORK:
		agent.facing_override = false
		agent.weapon_changed.emit()   # Armhaltung der getragenen Waffe (agent._update_weapon_model)
		if job.had_weapon and not agent.weapon_drawn:
			agent.weapon_drawn = true
	elif job.leg == Leg.WALK and not (interiors != null and interiors.is_riding(agent)):
		agent.move_to(agent.global_position)


## Ist am Kasten noch etwas zu tun? Kasten weg (Haus eingestürzt) -> Meldung; schon umgeschaltet (ein anderer war schneller:
## abgeschaltet, zerschossen, repariert) -> still. true = Auftrag beendet.
func _stop_for_box(job: Job) -> bool:
	var prop = job.prop
	if prop == null or bool(prop.removed) or (prop.node != null and not is_instance_valid(prop.node)):
		_abort(job, "%s GONE" % PowerRepair.kind_name(prop).to_upper() if prop != null else "")
		return true
	var state := PowerRepair.state_of(job.record)
	if job.mode == PowerRepair.MODE_OFF and state != PowerRepair.STATE_ON:
		_end(job)
		return true
	if job.mode == PowerRepair.MODE_REPAIR and state == PowerRepair.STATE_ON:
		_end(job)
		return true
	return false


## Hat der Agent inzwischen einen anderen Auftrag (Bekehren, Klonen, Zustoßen, Hacken – deren _free_agent kennt diesen Auftrag
## nicht) oder zieht er eine Leiche? Dann gilt der neue.
func _taken_elsewhere(agent) -> bool:
	if _combat == null:
		return false
	for other_name: String in ["persuade_orders", "clone_orders", "dissolve_orders", "hack_orders"]:
		var other = _combat.get(other_name)
		if other != null and other != self and is_instance_valid(other) and other.has_method("has_order") and other.has_order(agent):
			return true
	var haul = _combat.get("corpse_haul")
	return haul != null and is_instance_valid(haul) and haul.has_method("is_hauling") and haul.is_hauling(agent)


# ==============================================================================
#  ZEUGEN
# ==============================================================================

## Sieht jemand den Agenten am Kasten? notoriety.report_witnessed fragt die Zeugen selbst (Sichtkegel, freie Sicht, Polizei
## stärker) und tut ohne Zeugen nichts – gesehen heißt Punkte und VERDÄCHTIG.
## Als Techniker getarnt fragt niemand (Kopf: ALS TECHNIKER GETARNT) – auch hier noch einmal geprüft, nicht nur über job.cover:
## Die Meldung darf nie an einem veralteten Stand hängen.
func _witness(job: Job) -> void:
	if notoriety == null or not is_instance_valid(notoriety) or not notoriety.has_method("report_witnessed"):
		return
	var agent = job.agent
	if disguised_as_technician(agent):
		return
	var amount := WITNESS_OFF if job.mode == PowerRepair.MODE_OFF else WITNESS_REPAIR
	notoriety.report_witnessed(agent, amount, agent.global_position, WITNESS_WHY, true)


# ==============================================================================
#  HILFEN
# ==============================================================================

## Der Agent für diesen Auftrag: der nächste ausgewählte zu Fuß, ein als Techniker getarnter zuerst (bis COVER_FIRST m weiter weg);
## wer schon an einem anderen Kasten ist, nur, wenn alle es sind.
## agents: die Agenten des Befehls (null = Auswahl des lokalen Trupps; Multiplayer Stufe 0, 2026-11-17).
func _pick_agent(prop, agents = null):
	var best = null
	var best_d := INF
	for agent in _candidates(agents):
		var d := _flat(agent.global_position, prop.position)
		if interiors != null and int(interiors.floor_of(agent)) > 0:
			d += 40.0   # oben im Haus: erst hinunter
		if _has_job(agent):
			d += 500.0
		# Als Techniker getarnt geht vor (Kopf: ALS TECHNIKER GETARNT): Ist der ganze Trupp ausgewählt (Marschkolonne), schickte
		# „der nächste“ oft einen ungetarnten Agenten an den Kasten – den melden die Zeugen, obwohl ein Getarnter dabei ist
		if not disguised_as_technician(agent):
			d += COVER_FIRST
		if d < best_d:
			best_d = d
			best = agent
	return best


func _has_job(agent) -> bool:
	for job in _jobs:
		if job.agent == agent:
			return true
	return false


## Ausgewählte, lebende Agenten zu Fuß – ohne Gerät: Abschalten und Reparieren kann jeder.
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


## Hat ein Ausgewählter eine schießende Waffe gezogen? Dann ist der Rechtsklick auf einen stehenden Kasten ein Schuss.
## Dieselbe Regel wie combat._shooters_drawn (Persuadertron, Clone Shield, Klinge zählen nicht; wer eine Leiche zieht, auch nicht).
## Multiplayer Stufe 0 (2026-11-17): hier selbst gerechnet – über die Agenten des Befehls (agents) bzw. bei null über die Auswahl des
## lokalen Trupps. combat._shooters_drawn fragt künftig die Abzug-Gruppe des gerade bearbeiteten Spielers und ist dafür nicht der Ort.
func _shooting(agents = null) -> bool:
	if _squad == null:
		return false
	var haul = _combat.get("corpse_haul") if _combat != null else null
	var hauls: bool = haul != null and is_instance_valid(haul)
	for agent in _pool(agents):
		if not _picked(agent, agents) or not agent.is_alive() or agent.is_down or not agent.weapon_drawn:
			continue
		if WeaponStats.is_touch(agent.weapon_name):
			continue
		if hauls and haul.is_hauling(agent):
			continue
		return true
	return false


## Zieht ein Agent der Gruppe (null: ein ausgewählter) eine Leiche (corpse_haul)?
func _hauling_selected(agents = null) -> bool:
	var haul = _combat.get("corpse_haul") if _combat != null else null
	if haul == null or not is_instance_valid(haul):
		return false
	if agents == null:
		return haul.has_method("any_selected_hauling") and haul.any_selected_hauling()
	return haul.has_method("any_hauling") and haul.any_hauling(agents)


## Arbeitshaltung: beide Hände vorn auf Brusthöhe, kleine Bewegungen (Vorzeichen wie walker: Schulter POSITIV ist vorn).
static func _pose(agent, t: float) -> void:
	var a := sin(t * 2.4)
	var b := sin(t * 3.1 + 1.3)
	agent.right_arm_pose = WORK_ARM + WORK_SWAY * a
	agent.right_elbow_pose = WORK_ELBOW + 0.15 * b
	agent.right_arm_swing = 0.0
	agent.left_arm_pose = WORK_ARM + WORK_SWAY * b
	agent.left_elbow_pose = WORK_ELBOW + 0.15 * a
	agent.left_arm_inward = WORK_INWARD


## Ring am Fuß des Kastens, der sich zusammenzieht: „dorthin“ – Bernstein zum Abschalten, Grün zum Reparieren.
func _mark_box(target) -> void:
	if _combat == null or target == null or not is_power_prop(target):
		return
	var record: Variant = PowerRepair.record_of(target)
	var color := PowerRepair.OFF_COLOR if PowerRepair.state_of(record) == PowerRepair.STATE_ON else PowerRepair.REPAIR_COLOR
	# Am Boden: Der Hauskasten hängt 0,9 m hoch an der Wand (Record.ground_y = Boden davor)
	var at: Vector3 = target.position
	var ground: Variant = PowerRepair.field(record, ["ground_y"])
	if ground is float:
		at.y = float(ground)
	Fx.ring(_combat, at + Vector3.UP * 0.05, 1.5, 0.6, color, 0.5, 0.12)


## who (Multiplayer Stufe 3, 2026-11-18): Agent, dessen Besitzer die Meldung bekommt (notoriety_banner.post_for); null = lokal.
func _say(text: String, color: Color, who = null) -> void:
	if _banner != null and text.strip_edges() != "":
		if who != null and _banner.has_method("post_for"):
			_banner.post_for(who, text, color)
		else:
			_banner.post(text, color)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Strahl gegen einen senkrechten Zylinder (Fuß base, Radius r, Höhe height): Eintrittsparameter t oder INF (wie hack_orders).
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


## Verdeckt etwas das Wrack? Strahl bis kurz davor gegen Gebäude und Boden – ohne das Haus unter der Maus (Gitter).
func _unblocked(from: Vector3, dir: Vector3, t: float) -> bool:
	var world := get_viewport().world_3d if get_viewport() != null else null
	if world == null or t <= 0.4:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * (t - 0.3), Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
	if _combat != null and _combat.has_method("hover_rids"):
		query.exclude = _combat.hover_rids()
	return world.direct_space_state.intersect_ray(query).is_empty()
