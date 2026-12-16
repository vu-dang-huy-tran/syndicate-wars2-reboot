extends Node
## unit_orders.gd – AUFTRÄGE FÜR MISSIONSFIGUREN (Nutzer 2026-10-13: „Map-Editor noch ergänzen, dass zum Beispiel eine Figur per
## Zeit-Trigger irgendwo hingeht, dort eine Bombe ablegt und einen Koffer mitnimmt und woanders hingeht. Einem NPC kann ich Aktionen
## triggern.“). Kind des mission_runner – gebaut NUR, wenn eine Figur der Mission einen Auftrag hat (used_by). Alte Missionen ohne
## "orders" bauen diesen Knoten nie; für sie ändert sich nichts.
##
## FORMAT (units[].orders – Editor und Datenschicht: orders_data.gd):
##   [{"id": "A", "name": "", "start": "script" | "start", "loop": false, "then": "stay" | "resume" | "leave", "steps": [...]}]
##   Schritte: go {to, gait} · wait {seconds} · place_bomb {weapon, fuse} · pick_up {item} · drop {item | "all"} · power_off ·
##   face {yaw} · leave. Ziele (to): {pos, level} | {zone} | {item} | {object} | {unit}.
##   Regeln: Aktion {"do": "orders", unit, orders} startet einen Satz (neu), {"do": "orders_stop", unit} beendet ihn. Bedingungen
##   {"if": "orders_done", unit, orders} und {"if": "orders_step", unit, orders, step} – step 1-basiert, wahr, sobald Schritt n in
##   DIESEM Lauf des Satzes erledigt ist ("WHEN BOMB PLACED → …"). Ein Neustart des Satzes setzt beides zurück.
##
## ENTSCHEIDUNGEN:
##   - EIN Satz je Figur zugleich. Ein neuer ORDERS-Befehl ersetzt den laufenden (ohne THEN), ein MOVE der Regeln ebenso – der
##     neuere Befehl der Regie gewinnt. "start": "start" läuft ohne Regel los, sobald die Figur in der Welt und die Mission
##     gestartet ist (auch eine Figur, die erst per SPAWN erscheint).
##   - VORRANG: Was die Figur sonst führt (Gefecht, Panik, Betäubung, Bekehrung, Alarmjagd, Absuchen, Marsch, Aufzugfahrt, Hocke,
##     Kontrolle), hält den Auftrag an – mission_runner._drive_units fragt drive() erst danach. Ist es vorbei, geht es am selben
##     Schritt weiter, im selben Tempo (ein "run"-Schritt bleibt gerannt). Pausen (breaks.gd) gibt es währenddessen nicht
##     (mission_runner._break_ok fragt active()).
##   - THEN gilt, wenn der Satz endet – fertig, per ORDERS STOP angehalten oder unerledigt abgebrochen: stay = Wache an dieser
##     Stelle, resume = zurück auf Posten bzw. Streife (notfalls mit dem Aufzug: _guard kennt keinen), leave = wie der Schritt leave.
##     orders_done ist schon wahr, wenn THEN noch läuft (der Rückweg gehört nicht mehr zum Auftrag) – und bleibt falsch, wenn
##     ein angehaltener oder abgebrochener Satz per THEN leave die Karte verlässt (_despawn).
##   - ENDE OHNE THEN: Tod (getragene Koffer fallen mit ihrem Etikett), Bekehrung, als Vorbild eines Clone Shield kopiert, REMOVE.
##   - STOCKWERKE: Ein Ziel auf Etage n eines Hauses erreicht er über dieselben Wege wie Wachen und Pausengänger (breaks.gd): Tür,
##     Erdgeschoss, Aufzug (ride), Etagenkarte. Dafür wird er beobachtet (building_interiors.watch_extra) – Missionsfiguren schneiden
##     trotzdem kein Haus auf (Merkmal mission_unit).
##   - KELLER (Etappe 4 des Plans „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-20): Ein Ziel im Keller (Datei -1/-2,
##     intern 28/29 – OrdersData/MissionData rechnen beim Laden um) erreicht er wie jede Etage über Tür, Erdgeschoss und Aufzug;
##     zulässig ist jede Haltestelle (interiors.is_stop – „level < selectable_floors“ schloss die Keller aus). Eine Figur, die im
##     Keller steht, fährt zuerst ins Erdgeschoss (Ebene 28/29 ist „> 0“).
##   - VERSIEGELTE HÄUSER (Nutzer: „Gebäudeeingänge entfernen, sodass manche Gebäude nur durch Tunnel zu erreichen sind“): Hat ein
##     Haus keine offene Straßentür (interiors.all_sealed), führt der Weg hinein bzw. hinaus über EINEN Durchgang (Tunnel, Brücke)
##     zu einem Nachbarhaus mit offener Tür (_hop: Aufzug auf die Ebene des Durchgangs, hinüber, danach wie gewohnt). Kiosks nimmt
##     die KI nicht (final.md E5). Gibt es keinen brauchbaren Durchgang, ist das Ziel sofort unerreichbar – eine Warnung, weiter
##     mit dem nächsten Schritt, kein 40-s-Anrennen gegen die Wand –, und der Notausgang put_outside gilt dort nicht (er setzte die
##     Figur vor eine zugemauerte Tür). LEAVE verschwindet nie durch eine versiegelte Haustür (_exit_point).
##   - KOFFER in der LINKEN Hand wie bei den Agenten, hier geführt (carrier_of) und nicht in weapon_drops: Passanten haben kein
##     cargo-Feld. Fällt er aus der Hand (betäubt, umgeworfen, tot, bekehrt, REMOVE), liegt er wie jeder Missionskoffer am Boden –
##     Agenten heben ihn dort auf. Ging ein in DIESEM Lauf aufgehobener Koffer verloren, kehrt der Auftrag zu dessen pick_up zurück;
##     geht das nicht (ein anderer trägt ihn, er ist länger als NOWHERE_LIMIT nirgends), endet der Satz UNERLEDIGT: orders_done
##     bleibt falsch, THEN gilt. ABGELIEFERT folgt dem Träger (mission_runner._delivered): trägt er ihn in die Zone, zählt es.
##   - LEAVE: zur nächsten Haustür (keine Zentrale, nicht das eigene Haus) oder an den Kartenrand – was näher liegt –, dort
##     verschwindet er. "Weg", nicht tot: DEAD bleibt falsch (has_left). Was er trägt, geht mit.
##   - BOMBE: dieselbe Ladung wie die der Agenten (combat._lay_charge: Hocke, Warnton, Kette, Krater, tödlicher Kern), Täter ist
##     die Figur – die Fahndung rechnet dem Trupp nichts an (notoriety zählt nur Agenten und Gefolge). Kein combat._alarm: Der
##     Leger selbst geriete sonst in Panik und liefe nicht weiter.
##   - REMOTE EXPLOSIVE (Nutzer 2026-10-19: „Ja, bau die Remote Explosive als NPC-Befehl PLACE BOMB ein, mit einer Regel-Aktion zum
##     Zünden.“): _remote_step – Platz aus remote_bombs.npc_spot (stehender Wagen in 2,5 m: tief an Heck/Seite, mitfahrend; sonst
##     die Wand vor ihm; sonst der Boden), hingehen, bücken wie bei HE, nach HAND_DOWN haftet sie (remote_bombs.npc_plant, Besitzer
##     die Figur). Der Schritt ist dann erledigt; hoch geht sie erst mit der Regel-Aktion DETONATE BOMB (mission_runner), mit
##     Beschuss oder in einer Kette. Mehrere Bomben je Figur sind erlaubt (jeder Schritt, jede Schleife eine) – DETONATE BOMB zündet
##     alle; auch nach dem Tod der Figur.
##   - STROM AUS: nächster eingeschalteter Kasten/Verteiler in POWER_RANGE, dieselben 10 s und derselbe Fortschrittsring wie bei den
##     Agenten (power_repair.gd); der Fortschritt bleibt am Kasten, wenn er unterbrochen wird.
##
## KEIN preload von mission_runner.gd (zyklisch): runner und Unit sind untypisiert.

signal step_completed(unit_id: String, set_id: String, step: int)
signal orders_finished(unit_id: String, set_id: String, done: bool)
signal unit_left(unit_id: String)

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const WeaponDropsScript = preload("res://scripts/combat/weapon_drops.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const PowerRepair = preload("res://scripts/world/power_repair.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")

## Arten in den Regeln (mission_data.gd führt dieselben Wörter als COND_/ACT_-Konstanten – hier eigene, damit diese Datei nicht
## an einem bestimmten Stand der Datenschicht hängt)
const ACT_ORDERS := "orders"
const ACT_STOP := "orders_stop"
const COND_DONE := "orders_done"
const COND_STEP := "orders_step"

const STEP_GO := "go"
const STEP_WAIT := "wait"
const STEP_BOMB := "place_bomb"
const STEP_PICK := "pick_up"
const STEP_DROP := "drop"
const STEP_POWER := "power_off"
const STEP_FACE := "face"
const STEP_LEAVE := "leave"

const START_AUTO := "start"
const THEN_STAY := "stay"
const THEN_RESUME := "resume"
const THEN_LEAVE := "leave"
const GAIT_RUN := "run"
const BOMB_WEAPONS := ["high_explosive", "ion_mine", "remote_explosive"]
const REMOTE_BOMB := "remote_explosive"   # Haftbombe ohne Zünder (remote_bombs.gd) – eigener Ablauf _remote_step

const MODE_STEPS := 0      # arbeitet die Schritte ab
const MODE_RETURN := 1     # THEN resume: Rückweg auf den Posten
const MODE_LEAVE := 2      # THEN leave: Weg aus der Karte

const RUNNING := 0
const DONE := 1
const UNFINISHED := 2      # Satz endet unerledigt (Koffer weg)

const T_RUNNING := 0
const T_ARRIVED := 1
const T_FAILED := 2

## RUN eines Auftrags: 2,2 × Schritttempo ≈ 4,8 m/s – über der Rennschwelle (Config.CONSPICUOUS_RUN_SPEED 4,2), unter Panik
## (~5,7) und unter dem Agenten-Rennen (6,0: der Trupp holt ihn ein). Mit 1,5 wie rennende Streifen (3,3 m/s) sah ein
## flüchtender Kurier aus wie ein zügiger Spaziergänger – die Schrittanimation folgt dem echten Tempo.
const RUN_FACTOR := 2.2
const ARRIVE := 1.0                # so nah (waagerecht) gilt ein Ziel als erreicht
const ARRIVE_UNIT := 2.0           # zu einer Figur: nicht in sie hinein
const ARRIVE_OBJECT := 2.0         # zu einem Objekt: es steht selbst dort
const NEAR_ARRIVE := 3.0           # Weg zu Ende und so nah: angekommen (Ziel in Möbeln, am Netzrand, auf der Fahrbahn)
const REPATH := 3.0                # Laufbefehl spätestens so oft erneuern (geht verloren, wenn etwas anderes führt)
const MOVING_REPATH := 2.0         # wanderndes Ziel (Figur, getragener Gegenstand): so oft neu bestimmen
const STALL_GIVE_UP := 40.0        # so lange ohne 0,5 m näher zu kommen: Schritt aufgeben (weiter mit dem nächsten)
const LIFT_PATIENCE := 8.0         # danach fährt er auch aus dem Umkreis der Mitfahrer (Config.COMPANION_REACH)
const LIFT_GIVE_UP := 45.0
const PICK_REACH := 0.9
const PICK_RETRIES := 6            # Anläufe am Wegende, wenn der Koffer weiter als weapon_drops.REACH_STUCK liegt
const HAND_DOWN := 0.5             # so lange nach Beginn der Hocke ist die Hand unten (weapon_drops.REACH_DOWN, combat.LAY_REACH)
const NOWHERE_LIMIT := 10.0
const POWER_RANGE := 25.0
const POWER_REACH := 1.0
const POWER_REACH_STUCK := 2.4     # wie power_repair.STUCK_PAD
const BOMB_TRIES := 3
const MIN_FUSE := 1.0
const REMOTE_REACH := 0.5          # so nah am Standpunkt vor Wagen/Wand gilt er als angekommen
const REMOTE_WALK := 8.0           # so lange darf der Gang dorthin dauern – sonst heftet er sie an den Boden vor sich
const REMOTE_STRETCH := 1.4        # weiter weg als das (waagerecht) erreicht seine Hand den Punkt nicht: Boden statt Wagen/Wand
const FACE_TIME := 0.6
const LEAVE_DOOR_RANGE := 120.0
const LEAVE_REACH := 1.5
const EDGE_MARGIN := 8.0           # so weit innerhalb des Kartenrands verschwindet er
const SPILL_DELAY := 0.25          # wie weapon_drops.SPILL_DELAY: erst liegt die Leiche, dann fällt der Koffer
const MAX_INSTANT := 6             # so viele sofort erledigte Schritte höchstens je Takt (Schleife aus lauter WAIT 0)


## Ein laufender Satz einer Figur.
class Run:
	var unit                       # mission_runner Unit (untypisiert)
	var set_id := ""
	var steps: Array = []
	var index := 0                 # aktueller Schritt (0-basiert; der Editor zählt ab 1)
	var then := "stay"
	var loop := false
	var mode := 0                  # MODE_*
	var leg: Dictionary = {}       # Zustand des aktuellen Schritts (Weg, Aufzug, Hocke ...); leer = beginnt gerade
	var held := {}                 # Koffer-Etikett -> Index seines pick_up-Schritts (in diesem Lauf aufgehoben)
	var watched := false           # von hier aus beobachtet (watch_extra) – am Ende wieder abmelden, wenn er draußen steht
	var hand: Dictionary = {}      # laufendes Bücken {"kind": "take"|"put", "left", ...} – _process führt es aus
	var work = null                # props.gd Prop, an dem er gerade abschaltet (_process)
	var work_record = null
	var work_t := 0.0


var runner                         # mission_runner.gd (untypisiert: kein zyklisches preload)
var main
var _runs := {}                    # Kennung -> Run
var _progress := {}                # "Kennung/Satz" -> {"done": bool, "steps": {n: true}}
var _queued := {}                  # Kennung -> Satz: per Regel gestartet, Figur noch nicht da
var _auto_seen := {}               # Kennung -> true: Startsatz ("start": "start") schon geprüft
var _left := {}                    # Kennung -> true: per leave verschwunden
var _carried: Array[Dictionary] = []   # Koffer in Figurenhand: {"person", "cargo", "tag", "node", "last", "dead", "hip"}
var _start_clones := {}            # Agent -> Vorbild, das er schon beim Start trug (Start als Klon beendet keinen Auftrag)
var _warned := {}


func _init() -> void:
	name = "UnitOrders"


## Hat irgendeine Figur der Mission einen Auftrag? Nur dann baut der Runner dieses Modul.
static func used_by(data: Dictionary) -> bool:
	var units: Variant = data.get("units", [])
	if not (units is Array):
		return false
	for unit: Variant in units:
		if unit is Dictionary:
			var sets: Variant = (unit as Dictionary).get("orders")
			if sets is Array and not (sets as Array).is_empty():
				return true
	return false


func setup(p_runner, p_main) -> void:
	runner = p_runner
	main = p_main
	var combat = main.get("combat") if main != null else null
	if combat != null and combat.has_signal("grenade_thrown"):
		combat.grenade_thrown.connect(_on_grenade_thrown)


## Mission läuft (mission_runner.begin): Wer schon als Klon startet, trägt sein Vorbild ab Anfang – das beendet keinen Auftrag.
func begin() -> void:
	if main == null or main.squad == null:
		return
	for agent in main.squad.agents:
		if agent != null and is_instance_valid(agent) and float(agent.get("disguise_time")) > 0.0:
			_start_clones[agent] = agent.get("clone_source")


# ==============================================================================
#  SCHNITTSTELLE FÜR DEN RUNNER
# ==============================================================================

## Aktion ORDERS: Satz set_id (leer = der erste) starten bzw. neu starten. Ist die Figur noch nicht da, startet er, sobald sie erscheint.
func start(unit_id: String, set_id: String) -> void:
	var u = runner.units.get(unit_id)
	if u == null:
		_warn("unit:" + unit_id, "Auftrag: Figur %s gibt es nicht" % unit_id)
		return
	var def := _set_def(u, set_id)
	if def.is_empty():
		_warn("set:%s/%s" % [unit_id, set_id], "Auftrag: Figur %s hat keinen Satz %s" % [unit_id, set_id])
		return
	_queued.erase(unit_id)
	if _left.has(unit_id):
		return
	if not u.spawned or u.person == null:
		_queued[unit_id] = str(def.get("id", ""))
		return
	if not _alive(u.person):
		return
	_begin(u, def)
	runner._evaluate_soon()


## Aktion ORDERS STOP: Der laufende Satz endet, THEN gilt (ein Rückweg oder Abgang endet sofort – er bleibt stehen).
func stop(unit_id: String) -> void:
	_queued.erase(unit_id)
	var run: Run = _runs.get(unit_id)
	if run == null:
		return
	if run.mode == MODE_STEPS:
		orders_finished.emit(unit_id, run.set_id, false)
		_close(run, true)
	else:
		_close(run, false)
		if _alive(run.unit.person):
			_stay(run)


## MOVE der Regeln: Der neuere Befehl gewinnt – Auftrag weg, ohne THEN (MOVE gibt selbst Ziel und Verhalten vor).
func cancel(unit_id: String) -> void:
	_queued.erase(unit_id)
	var run: Run = _runs.get(unit_id)
	if run != null:
		_close(run, false)


## Bekehrt oder per REMOVE entfernt: Auftrag weg, was er trägt, fällt jetzt zu Boden.
func unit_lost(u) -> void:
	if u == null:
		return
	_queued.erase(str(u.id))
	var run: Run = _runs.get(str(u.id))
	if run != null:
		_close(run, false)
	var p = u.person
	if p != null and is_instance_valid(p):
		for e: Dictionary in _carried.duplicate():
			if e["person"] == p:
				_drop_entry(e, _nudge(), false)


## Läuft (oder wartet) ein Auftrag dieser Figur? Dann keine Pause (mission_runner._break_ok).
func active(u) -> bool:
	if u == null:
		return false
	var id := str(u.id)
	if _runs.has(id) or _queued.has(id):
		return true
	return not _auto_seen.has(id) and not _auto_def(u).is_empty()


func is_done(unit_id: String, set_id: String) -> bool:
	var prog: Dictionary = _progress.get(_key(unit_id, set_id), {})
	return bool(prog.get("done", false))


## Schritt n (1-basiert) im aktuellen Lauf des Satzes erledigt?
func step_done(unit_id: String, set_id: String, n: int) -> bool:
	var prog: Dictionary = _progress.get(_key(unit_id, set_id), {})
	var steps: Dictionary = prog.get("steps", {})
	return steps.has(n)


## Per leave verschwunden – "weg", nicht tot (COND_DEAD)
func has_left(unit_id: String) -> bool:
	return _left.has(unit_id)


## Figur, die den Missionsgegenstand mit diesem Etikett trägt (auch eine gerade Gefallene, bis er herausfällt) – sonst null.
func carrier_of(tag: String):
	for e: Dictionary in _carried:
		if str(e["tag"]) == tag and is_instance_valid(e["person"]):
			return e["person"]
	return null


## REMOVE eines Gegenstands aus Figurenhand (mission_runner._remove_cargo): weg damit. true, wenn er hier getragen wurde.
func remove_cargo(tag: String) -> bool:
	for e: Dictionary in _carried:
		if str(e["tag"]) == tag:
			var node: Variant = e["node"]
			if node != null and is_instance_valid(node):
				(node as Node).queue_free()
			_carried.erase(e)
			return true
	return false


## Stand für Anzeige und Tests: {} = kein Auftrag
func status(unit_id: String) -> Dictionary:
	var run: Run = _runs.get(unit_id)
	if run == null:
		return {}
	var kind := ""
	if run.index < run.steps.size() and run.steps[run.index] is Dictionary:
		kind = str((run.steps[run.index] as Dictionary).get("do", ""))
	return {"set": run.set_id, "step": run.index + 1, "do": kind, "mode": run.mode}


## Takt der Figur (mission_runner._drive_units, alle 0,25 s) – nur, wenn sie lebt, nicht bekehrt und nicht anderweitig geführt
## ist. true = der Auftrag führt sie, das Verhalten (Wache, Streife, Schlendern) ruht.
func drive(u, step: float) -> bool:
	var id := str(u.id)
	var run: Run = _runs.get(id)
	if run == null:
		if _queued.has(id):
			var set_id := str(_queued[id])
			_queued.erase(id)
			run = _begin(u, _set_def(u, set_id))
		elif not _auto_seen.has(id):
			_auto_seen[id] = true
			var auto := _auto_def(u)
			if not auto.is_empty():
				run = _begin(u, auto)
		if run == null:
			return false
	if _cloned(u.person):
		# Ein Agent trägt jetzt seinen Körper (Clone Shield): Der Auftrag ist vorbei, die Figur macht wieder ihres
		orders_finished.emit(id, run.set_id, false)
		_close(run, false)
		return false
	_advance(run, step)
	if _runs.get(id) == run:
		u.interrupted = false
		return true
	# Per leave verschwunden: u.person ist null – das Verhalten darf ihn in diesem Takt nicht mehr anfassen
	return _left.has(id)


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _begin(u, def: Dictionary) -> Run:
	if def.is_empty() or not _can_order(u):
		return null
	var old: Run = _runs.get(str(u.id))
	var watched := false
	if old != null:
		watched = old.watched
		_release_work(old)
		old.hand = {}
		_runs.erase(str(u.id))
	var run := Run.new()
	run.unit = u
	run.set_id = str(def.get("id", ""))
	var steps: Variant = def.get("steps", [])
	if steps is Array:
		for s: Variant in steps:
			if s is Dictionary:
				run.steps.append(s)
	run.loop = bool(def.get("loop", false))
	run.then = str(def.get("then", THEN_STAY))
	run.watched = watched
	_progress[_key(str(u.id), run.set_id)] = {"done": false, "steps": {}}
	_runs[str(u.id)] = run
	_auto_seen[str(u.id)] = true
	_take_over(run)
	return run


## Die Figur gehört ab jetzt dem Auftrag: gesteuert, kein Blick auf den Posten, kein Schwenken; raus aus einer Marschgruppe;
## beobachtet (Etagenkarte, Aufzug) – Bewohner sind es schon (watch_resident).
func _take_over(run: Run) -> void:
	var u = run.unit
	var p = u.person
	p.controlled = true
	p.facing_override = false
	p.post_sway = false
	p.hold_still = false
	u.interrupted = true
	runner._leave_march(u)
	if not u.indoors and not run.watched and main.interiors != null:
		main.interiors.watch_extra(p)
		run.watched = true


func _advance(run: Run, step: float) -> void:
	var u = run.unit
	var p = u.person
	p.wake(3.0)
	match run.mode:
		MODE_RETURN:
			_return_step(run, step)
			return
		MODE_LEAVE:
			var gone := _leave_go(run, step, false)
			if gone != RUNNING:
				_despawn(run, false)
			return
	if not run.held.is_empty():
		_check_held(run)
	var instant := 0
	var dt := step
	while _runs.get(str(u.id)) == run and run.mode == MODE_STEPS:
		if run.index >= run.steps.size():
			_end_of_steps(run)
			if _runs.get(str(u.id)) != run or run.mode != MODE_STEPS or run.steps.is_empty():
				return
		var s: Dictionary = run.steps[run.index]
		var result := _step(run, s, dt)
		if _runs.get(str(u.id)) != run:
			return   # leave: weg
		if result == RUNNING:
			return
		if result == UNFINISHED:
			orders_finished.emit(str(u.id), run.set_id, false)
			_close(run, true)
			return
		_complete_step(run)
		instant += 1
		dt = 0.0
		if instant >= MAX_INSTANT:
			return


func _step(run: Run, s: Dictionary, step: float) -> int:
	match str(s.get("do", "")):
		STEP_GO:
			return _go_step(run, s, step)
		STEP_WAIT:
			return _wait_step(run, s, step)
		STEP_BOMB:
			if str(s.get("weapon", "")) == REMOTE_BOMB:
				return _remote_step(run, step)
			return _bomb_step(run, s)
		STEP_PICK:
			return _pick_step(run, s, step)
		STEP_DROP:
			return _drop_step(run, s)
		STEP_POWER:
			return _power_step(run, s, step)
		STEP_FACE:
			return _face_step(run, s, step)
		STEP_LEAVE:
			var gone := _leave_go(run, step, str(s.get("gait", "")) == GAIT_RUN)
			if gone != RUNNING:
				_despawn(run, true)
			return gone
	_warn("do:" + str(s.get("do", "")), "Auftrag: unbekannter Schritt '%s' übersprungen" % str(s.get("do", "")))
	return DONE


func _complete_step(run: Run) -> void:
	var id := str(run.unit.id)
	var prog: Dictionary = _progress.get(_key(id, run.set_id), {})
	if prog.has("steps"):
		(prog["steps"] as Dictionary)[run.index + 1] = true
	step_completed.emit(id, run.set_id, run.index + 1)
	run.index += 1
	run.leg = {}
	run.hand = {}
	runner._evaluate_soon()


## Alle Schritte durch: Schleife von vorn, sonst erledigt – und THEN.
func _end_of_steps(run: Run) -> void:
	if run.loop and not run.steps.is_empty():
		run.index = 0
		run.leg = {}
		return
	var id := str(run.unit.id)
	var prog: Dictionary = _progress.get(_key(id, run.set_id), {})
	prog["done"] = true
	orders_finished.emit(id, run.set_id, true)
	runner._evaluate_soon()
	_close(run, true)


## Satz beenden. with_then: THEN anwenden (stay sofort, resume/leave als Nachlauf in MODE_RETURN/MODE_LEAVE); sonst nur aufräumen.
func _close(run: Run, with_then: bool) -> void:
	var u = run.unit
	var p = u.person
	_release_work(run)
	run.hand = {}
	if _runs.get(str(u.id)) == run:
		_runs.erase(str(u.id))
	if not _alive(p):
		return
	if not with_then:
		p.speed_factor = 1.0
		_unwatch(run)
		return
	match run.then:
		THEN_RESUME:
			run.mode = MODE_RETURN
			run.leg = {}
			_runs[str(u.id)] = run
		THEN_LEAVE:
			run.mode = MODE_LEAVE
			run.leg = {}
			_runs[str(u.id)] = run
		_:
			_stay(run)


## THEN stay: Wache genau hier (wie mission_runner._move am Ziel), Blick in seine Richtung.
func _stay(run: Run) -> void:
	var u = run.unit
	var p = u.person
	_halt(p)
	p.speed_factor = 1.0
	var forward: Vector3 = -(p.global_transform.basis.z as Vector3)
	forward.y = 0.0
	u.behavior = MissionData.BEHAVIOR_GUARD
	u.post = p.global_position
	if forward.length_squared() > 0.0001:
		u.facing = forward.normalized()
	u.run = false
	u.done = false
	u.interrupted = true
	u.repath = 0.0
	u.indoors = main.interiors != null and int(main.interiors.floor_of(p)) >= 0
	if not u.indoors:
		_unwatch(run)


## THEN resume: zurück auf den Posten (über den Aufzug, falls er auf einer anderen Etage steht), dann übernimmt das Verhalten.
func _return_step(run: Run, step: float) -> void:
	var u = run.unit
	var p = u.person
	if not run.leg.has("target"):
		run.leg["target"] = _place_at(u.post, int(u.def.get("level", 0)), ARRIVE, "", "")
	var result := _travel(run, run.leg["target"], step, bool(u.run))
	if result == T_RUNNING:
		return
	_runs.erase(str(u.id))
	p.speed_factor = 1.0
	u.interrupted = true
	u.repath = 0.0
	if not u.indoors:
		_unwatch(run)


func _unwatch(run: Run) -> void:
	if not run.watched:
		return
	run.watched = false
	var p = run.unit.person
	if main.interiors != null and p != null and is_instance_valid(p) and int(main.interiors.floor_of(p)) < 0:
		main.interiors.unwatch(p)
	elif p != null and is_instance_valid(p):
		run.unit.indoors = true   # steht in einem Haus: bleibt beobachtet (Etagenkarte), wie ein Bewohner


# ==============================================================================
#  SCHRITTE
# ==============================================================================

func _go_step(run: Run, s: Dictionary, step: float) -> int:
	var leg := run.leg
	var target: Dictionary = leg.get("target", {})
	leg["since"] = float(leg.get("since", 0.0)) + step
	if target.is_empty() or (str(target.get("moving", "")) != "" and float(leg["since"]) >= MOVING_REPATH):
		var fresh := _resolve(s.get("to"))
		leg["since"] = 0.0
		if fresh.is_empty():
			if target.is_empty():
				_warn("go:%s:%d" % [run.unit.id, run.index], "Auftrag %s: Ziel von Schritt %d gibt es nicht – übersprungen"
					% [run.unit.id, run.index + 1])
				return DONE
		else:
			target = fresh
			leg["target"] = target
	var result := _travel(run, target, step, str(s.get("gait", "")) == GAIT_RUN)
	if result == T_FAILED:
		_warn("stuck:%s:%d" % [run.unit.id, run.index], "Auftrag %s: Ziel von Schritt %d nicht erreichbar – weiter mit dem nächsten"
			% [run.unit.id, run.index + 1])
		return DONE
	return DONE if result == T_ARRIVED else RUNNING


func _wait_step(run: Run, s: Dictionary, step: float) -> int:
	var p = run.unit.person
	if not run.leg.has("left"):
		run.leg["left"] = maxf(float(s.get("seconds", 0.0)), 0.0)
		_halt(p)
	elif run.unit.interrupted:
		_halt(p)
	run.leg["left"] = float(run.leg["left"]) - step
	return DONE if float(run.leg["left"]) <= 0.0 else RUNNING


func _face_step(run: Run, s: Dictionary, step: float) -> int:
	var p = run.unit.person
	if not run.leg.has("left"):
		run.leg["left"] = FACE_TIME
		_halt(p)
	var yaw := deg_to_rad(float(s.get("yaw", 0.0)))
	var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
	p.facing_override = true   # bleibt, bis ein Weg ihn löst – ein folgendes WAIT schaut weiter dorthin
	p.face_point = (p.global_position as Vector3) + dir * 8.0
	run.unit.facing = dir
	run.leg["left"] = float(run.leg["left"]) - step
	return DONE if float(run.leg["left"]) <= 0.0 else RUNNING


## BOMBE: combat._lay_charge – Halt, Hocke (place_down macht ihn _busy, drive kommt erst danach wieder), nach LAY_REACH liegt
## sie. Gelegt ist sie, wenn combat grenade_thrown mit ihm als Leger meldet (_on_grenade_thrown) – wer in der Hocke umgeworfen
## wird, legt nichts und versucht es noch einmal.
func _bomb_step(run: Run, s: Dictionary) -> int:
	var p = run.unit.person
	var combat = main.get("combat")
	if combat == null or not combat.has_method("_lay_charge"):
		return DONE
	var leg := run.leg
	if bool(leg.get("placed", false)):
		return DONE
	if bool(leg.get("laying", false)):
		if float(p.place_down) > 0.0:
			return RUNNING
		leg["laying"] = false
		if int(leg.get("tries", 0)) >= BOMB_TRIES:
			_warn("bomb:%s:%d" % [run.unit.id, run.index], "Auftrag %s: Ladung nicht gelegt – übersprungen" % run.unit.id)
			return DONE
	var weapon := str(s.get("weapon", "high_explosive"))
	if not BOMB_WEAPONS.has(weapon):
		weapon = "high_explosive"
	var stats: Dictionary = WeaponStats.of(weapon).duplicate()
	stats["fuse"] = maxf(float(s.get("fuse", stats.get("fuse", 10.0))), MIN_FUSE)
	leg["tries"] = int(leg.get("tries", 0)) + 1
	leg["laying"] = true
	p.speed_factor = 1.0
	combat._lay_charge(p, stats, weapon == "ion_mine")
	return RUNNING


func _on_grenade_thrown(_pos: Vector3, _radius: float, _fuse: float, thrower) -> void:
	if thrower == null or not is_instance_valid(thrower) or not thrower.has_meta("mission_unit"):
		return
	var run: Run = _runs.get(str(thrower.get_meta("mission_unit")))
	if run == null or run.unit.person != thrower or run.mode != MODE_STEPS or run.index >= run.steps.size():
		return
	if str((run.steps[run.index] as Dictionary).get("do", "")) == STEP_BOMB and bool(run.leg.get("laying", false)):
		run.leg["placed"] = true


## REMOTE EXPLOSIVE (Kopf): Platz wählen (remote_bombs.npc_spot), zu Wagen oder Wand hingehen – höchstens REMOTE_WALK s, und reicht
## seine Hand dann nicht hin (REMOTE_STRETCH), nimmt er den Boden vor sich –, bücken, nach HAND_DOWN haftet sie (_hand_done "plant").
## Umgeworfen oder der Wagen fuhr ihm unter der Hand weg: neuer Platz, höchstens BOMB_TRIES Anläufe, dann übersprungen.
func _remote_step(run: Run, step: float) -> int:
	var p = run.unit.person
	var bombs = _remote_bombs()
	if bombs == null:
		_warn("remote_none", "Auftrag: keine Remote Explosive im Spiel (combat.remote_bombs fehlt) – Schritt übersprungen")
		return DONE
	var leg := run.leg
	if leg.has("hand"):
		var outcome := str(leg["hand"])
		if outcome == "":
			return RUNNING   # bückt sich gerade (_process)
		p.facing_override = false
		if outcome == "ok":
			return DONE
		for key: String in ["hand", "spot", "target", "goal", "walk_t", "section", "best", "best_t", "floor_goal", "ensured"]:
			leg.erase(key)
		if int(leg.get("tries", 0)) >= BOMB_TRIES:
			_warn("remote:%s:%d" % [run.unit.id, run.index], "Auftrag %s: Remote Explosive nicht angeheftet – übersprungen"
				% run.unit.id)
			return DONE
	var spot: Dictionary = leg.get("spot", {})
	if spot.is_empty():
		spot = bombs.npc_spot(p)
		if spot.is_empty():
			return DONE
		leg["spot"] = spot
		leg["walk_t"] = 0.0
	if bool(spot.get("walk", false)):
		var stand: Vector3 = spot["stand"]
		if not leg.has("target"):
			leg["target"] = _place_at(stand, -1, REMOTE_REACH, "", "")
		var result := _travel(run, leg["target"], step, false)
		leg["walk_t"] = float(leg.get("walk_t", 0.0)) + step
		var near := _flat(p.global_position, stand) <= REMOTE_REACH
		if result == T_RUNNING and not near and float(leg["walk_t"]) < REMOTE_WALK:
			return RUNNING
		spot["walk"] = false
		# Wagen weggefahren, Weg endete am Bordstein, Wand hinter einem Möbel: die Hand reicht nicht – an den Boden vor ihm
		if _flat(p.global_position, bombs.spot_point(spot)) > REMOTE_STRETCH:
			spot = bombs.npc_spot(p, true)
			if spot.is_empty():
				return DONE
			leg["spot"] = spot
	# Da: halt, zur Stelle drehen, bücken wie bei High Explosive – die Hand ist nach HAND_DOWN unten (_process -> _hand_done)
	var at: Vector3 = bombs.spot_point(spot)
	_halt(p)
	p.speed_factor = 1.0
	p.facing_override = true
	p.face_point = at
	p.place_down = p.PLACE_TIME
	leg["tries"] = int(leg.get("tries", 0)) + 1
	leg["hand"] = ""
	run.hand = {"kind": "plant", "left": HAND_DOWN, "spot": spot}
	return RUNNING


func _remote_bombs():
	var combat = main.get("combat") if main != null else null
	if combat == null:
		return null
	var bombs = combat.get("remote_bombs")
	return bombs if bombs != null and is_instance_valid(bombs) and bombs.has_method("npc_plant") else null


## KOFFER AUFHEBEN: hin zum liegenden Stück (wo es gerade liegt – auch abgelegt oder mit einem Agenten gefallen), bücken, nach
## HAND_DOWN in die linke Hand (_process). Trägt ihn ein anderer oder ist er zu lange nirgends: unerledigt (Kopf).
func _pick_step(run: Run, s: Dictionary, step: float) -> int:
	var p = run.unit.person
	var item_id := str(s.get("item", ""))
	var leg := run.leg
	if _holds(p, item_id):
		run.held[item_id] = run.index
		return DONE
	if leg.has("hand"):
		var outcome := str(leg["hand"])
		if outcome == "":
			return RUNNING
		leg.erase("hand")   # misslungen (umgeworfen, ein Agent war schneller): neu hingehen
	var drop = runner._lying_drop(item_id)
	if drop == null:
		var holder = runner._carrier_of(item_id)
		if holder != null and holder != p:
			return UNFINISHED   # ein Agent (oder eine andere Figur) trägt ihn
		leg["nowhere"] = float(leg.get("nowhere", 0.0)) + step
		if float(leg["nowhere"]) > NOWHERE_LIMIT:
			return UNFINISHED
		if run.unit.interrupted:
			_halt(p)
		return RUNNING
	leg["nowhere"] = 0.0
	if not bool(drop.cargo):
		_warn("pick:" + item_id, "Auftrag %s: %s ist kein Missionsgegenstand (Koffer) – übersprungen" % [run.unit.id, item_id])
		return DONE
	if bool(drop.taken):
		return RUNNING   # ein Agent bückt sich gerade danach
	var at: Vector3 = drop.position
	var target: Dictionary = leg.get("target", {})
	if target.is_empty() or _flat(target["raw"], at) > 0.5:
		target = _place_at(at, -1, PICK_REACH, "", "")
		leg["target"] = target
		leg.erase("goal")
	var result := _travel(run, target, step, str(s.get("gait", "")) == GAIT_RUN)
	var d := _flat(p.global_position, at)
	if result == T_RUNNING and not (d <= PICK_REACH and absf(float(p.global_position.y) - at.y) < 1.5):
		return RUNNING
	# Am Ende des Wegs (oder festgefahren): Die Navigation lässt ihn oft nicht ganz heran (Fahrbahn, halb unter einer Leiche) –
	# wie die Agenten greift er dann aus der Nähe zu (weapon_drops.REACH_STUCK); weiter weg kommt er an dieses Stück nicht.
	if d > WeaponDropsScript.REACH_STUCK:
		return UNFINISHED if result == T_FAILED else _retry_pick(leg)
	_halt(p)
	p.place_down = p.PLACE_TIME
	leg["hand"] = ""
	run.hand = {"kind": "take", "left": HAND_DOWN, "drop": drop, "item": item_id}
	return RUNNING


## Am Wegende, aber der Koffer liegt noch zu weit weg (gerade gewandert, vom Sog geschleudert): noch ein paar Anläufe, dann
## ist er für ihn nicht zu holen – unerledigt.
func _retry_pick(leg: Dictionary) -> int:
	leg["near"] = int(leg.get("near", 0)) + 1
	if int(leg["near"]) > PICK_RETRIES:
		return UNFINISHED
	leg.erase("goal")
	leg.erase("best")
	return RUNNING


## KOFFER ABLEGEN: bücken, nach HAND_DOWN liegt er vor ihm (_process). Trägt er nichts davon: erledigt.
func _drop_step(run: Run, s: Dictionary) -> int:
	var p = run.unit.person
	var which := str(s.get("item", "all"))
	var leg := run.leg
	if leg.has("hand"):
		var outcome := str(leg["hand"])
		if outcome == "ok":
			return DONE
		if outcome == "":
			return RUNNING
		leg.erase("hand")
	var tags: Array = []
	for e: Dictionary in _carried:
		if e["person"] == p and (which == "all" or which == "" or str(e["tag"]) == which):
			tags.append(str(e["tag"]))
	if tags.is_empty():
		return DONE
	_halt(p)
	p.place_down = p.PLACE_TIME
	leg["hand"] = ""
	run.hand = {"kind": "put", "left": HAND_DOWN, "tags": tags}
	return RUNNING


## STROM AUS: nächster eingeschalteter Kasten oder Verteiler in POWER_RANGE, hin, dann arbeitet _process (Ring, Pose, 10 s).
## Keiner da (kein Netz, alles aus): erledigt.
func _power_step(run: Run, s: Dictionary, step: float) -> int:
	var p = run.unit.person
	var leg := run.leg
	if bool(leg.get("switched", false)):
		return DONE
	var record = leg.get("record")
	if record == null:
		record = _nearest_power(p.global_position)
		if record == null:
			_warn("power:%s:%d" % [run.unit.id, run.index], "Auftrag %s: kein eingeschalteter Stromkasten in %d m – übersprungen"
				% [run.unit.id, int(POWER_RANGE)])
			return DONE
		leg["record"] = record
		var spot: Vector3 = PowerRepair.stand_spot(record.prop, record, main.navigation, p.global_position)
		leg["target"] = {"pos": spot, "raw": spot, "entry": null, "level": -1, "reach": POWER_REACH, "moving": "", "ref": ""}
	if PowerRepair.state_of(record) != PowerRepair.STATE_ON:
		_release_work(run)
		return DONE   # inzwischen aus oder zerstört: Ziel erreicht
	if run.work != null:
		return RUNNING   # _process arbeitet
	var target: Dictionary = leg["target"]
	var result := _travel(run, target, step, str(s.get("gait", "")) == GAIT_RUN)
	var d := _flat(p.global_position, target["pos"])
	if result == T_FAILED and d > POWER_REACH_STUCK:
		_warn("power_stuck:%s:%d" % [run.unit.id, run.index], "Auftrag %s: Stromkasten nicht erreichbar – übersprungen" % run.unit.id)
		return DONE
	if result == T_RUNNING and not (d <= POWER_REACH_STUCK and p.nav_agent.is_navigation_finished() and float(leg.get("t", 0.0)) > 1.0):
		return RUNNING
	_halt(p)
	run.work = record.prop
	run.work_record = record
	run.work_t = 0.0
	return RUNNING


func _nearest_power(from: Vector3):
	var grid := PowerRepair.grid()
	if grid == null:
		return null
	var list: Variant = grid.call("records")
	if not (list is Array):
		return null
	var best = null
	var best_d := POWER_RANGE
	for record: Variant in list:
		if record == null or PowerRepair.state_of(record) != PowerRepair.STATE_ON:
			continue
		var prop: Variant = (record as Object).get("prop")
		if prop == null or not PowerRepair.is_power_prop(prop):
			continue
		var d := _flat(from, (prop as Object).get("position"))
		if d < best_d:
			best_d = d
			best = record
	return best


## Ein Bild Arbeit am Kasten (aus _process): Fortschritt, Ring, Pose, Blick. Fertig: umschalten. Wird er geführt (Gefecht, Panik …),
## lässt er los – der Fortschritt bleibt am Kasten, drive() schickt ihn danach wieder hin.
func _work(run: Run, delta: float) -> void:
	var p = run.unit.person
	if runner.ended or runner._busy(p) or PowerRepair.state_of(run.work_record) != PowerRepair.STATE_ON:
		_release_work(run)
		return
	run.work_t += delta
	PowerRepair._pose(p, run.work_t)
	p.facing_override = true
	p.face_point = PowerRepair.center_of(run.work)
	var progress := PowerRepair.work_add(run.work, PowerRepair.MODE_OFF,
		delta / PowerRepair.seconds(PowerRepair.MODE_OFF), main.combat, p)
	PowerRepair.rings_tick()
	if progress < 1.0:
		return
	PowerRepair.work_done(run.work)
	PowerRepair.switch_off(run.work_record, p)
	PowerRepair._release_pose(p)
	run.work = null
	run.work_record = null
	run.leg["switched"] = true
	runner._evaluate_soon()


func _release_work(run: Run) -> void:
	if run.work == null:
		return
	var p = run.unit.person
	PowerRepair.work_release(run.work, p)
	if _alive(p):
		PowerRepair._release_pose(p)
	run.work = null
	run.work_record = null


## LEAVE: Ausgang einmal wählen (Tür oder Kartenrand), hingehen. Kein RUNNING mehr = dort (oder nicht hinzukommen): verschwinden.
func _leave_go(run: Run, step: float, running: bool) -> int:
	var p = run.unit.person
	if not run.leg.has("target"):
		var exit := _exit_point(p)
		var at: Vector3 = exit["pos"]
		run.leg["target"] = {"pos": at, "raw": at, "entry": null, "level": -1, "reach": LEAVE_REACH, "moving": "", "ref": ""}
		run.leg["door"] = bool(exit["door"])
	var result := _travel(run, run.leg["target"], step, running)
	return RUNNING if result == T_RUNNING else DONE


## Weg aus der Welt (leave): ohne Leiche, ohne fallende Waffen, getragene Koffer gehen mit. as_step: der Schritt leave (zählt als
## erledigt, der Satz damit auch – er ist fort), sonst THEN leave: Dann bleibt FINISHED, wie es war – erledigt nur, wenn alle
## Schritte durch waren. Nach ORDERS STOP oder einem Abbruch (Koffer schon beim Trupp) „entkäme“ der Kurier sonst doch noch
## (Regel WHEN FINISHED → FAIL), obwohl er nichts erledigt hat.
func _despawn(run: Run, as_step: bool) -> void:
	var u = run.unit
	var p = u.person
	var id := str(u.id)
	var prog: Dictionary = _progress.get(_key(id, run.set_id), {})
	if as_step:
		if prog.has("steps"):
			(prog["steps"] as Dictionary)[run.index + 1] = true
			step_completed.emit(id, run.set_id, run.index + 1)
		var was_done := bool(prog.get("done", false))
		prog["done"] = true
		if not was_done:
			orders_finished.emit(id, run.set_id, true)
	_release_work(run)
	_runs.erase(id)
	_left[id] = true
	for e: Dictionary in _carried.duplicate():
		if e["person"] == p:
			var node: Variant = e["node"]
			if node != null and is_instance_valid(node):
				(node as Node).queue_free()
			_carried.erase(e)
	if _alive(p):
		if bool(run.leg.get("door", false)):
			var sfx = main.get("sfx")
			if sfx != null:
				sfx.play_at(Config.SFX_DOOR, p.global_position)
		runner._leave_march(u)
		if main.interiors != null:
			main.interiors.unwatch(p)
		main.crowd.remove_person(p)
	u.person = null
	u.alarmed = 0.0
	unit_left.emit(id)
	runner.objectives_changed.emit()
	runner._evaluate_soon()


## Nächster Ausgang: Kartenrand (Rasterstadt Config.city_size, freie Karte layout.map.size) oder eine nähere Haustür (keine
## Zentrale, nicht das Haus, in dem er gerade steht). {"pos", "door"}.
func _exit_point(p) -> Dictionary:
	var from: Vector3 = p.global_position
	var half := _map_half() - EDGE_MARGIN
	var best := Vector3(half, from.y, from.z)
	var candidates: Array[Vector3] = [Vector3(-half, from.y, from.z), Vector3(from.x, from.y, half), Vector3(from.x, from.y, -half)]
	for c: Vector3 in candidates:
		if _flat(c, from) < _flat(best, from):
			best = c
	var snapped: Vector3 = main.navigation.closest_point(best)
	if snapped != Vector3.ZERO:
		best = snapped
	var best_d := _flat(best, from)
	var door := false
	var it = main.interiors
	if it != null:
		var current = it.building_of(p)
		for entry in it.entries:
			if entry == null or entry == current or not is_instance_valid(entry.body) or str(entry.faction) != "" \
					or _all_sealed(entry):
				continue
			var at := CyberLabs.door_of(entry)
			var d := _flat(at, from)
			if d >= best_d or d > LEAVE_DOOR_RANGE:
				continue
			var normal: Vector3 = entry.body.global_transform.basis * (entry.door_normal as Vector3)
			normal.y = 0.0
			var out := at + normal.normalized() * 0.9 if normal.length_squared() > 0.0001 else at
			var spot: Vector3 = main.navigation.closest_point(out)
			if spot == Vector3.ZERO or _flat(spot, out) > 2.5:
				continue
			best = spot
			best_d = d
			door = true
	return {"pos": best, "door": door}


func _map_half() -> float:
	if MissionData._is_freeform(runner.data):
		var city: Variant = runner.data.get("city", {})
		var layout: Variant = (city as Dictionary).get("layout", {}) if city is Dictionary else {}
		var map: Variant = (layout as Dictionary).get("map", {}) if layout is Dictionary else {}
		if map is Dictionary:
			return float((map as Dictionary).get("size", 990.0)) * 0.5
		return 495.0
	return Config.city_size() * 0.5


## Ein in diesem Lauf aufgehobener Koffer ist nicht mehr in seiner Hand (betäubt fallen gelassen, abgenommen): zurück zu dessen
## pick_up – der holt ihn wieder oder beendet den Satz unerledigt.
func _check_held(run: Run) -> void:
	var p = run.unit.person
	for tag: Variant in run.held.keys():
		if _holds(p, str(tag)):
			continue
		var at := int(run.held[tag])
		run.held.erase(tag)
		if at <= run.index:
			run.index = at
			run.leg = {}
			run.hand = {}


# ==============================================================================
#  WEGE (Straße, Tür, Erdgeschoss, Aufzug, Etage)
# ==============================================================================

## Ziel eines Schritts: {"pos" (eingerastet), "raw", "entry" (Haus oder null), "level" (-1 draußen), "reach", "moving", "ref"} –
## {} = gibt es nicht (Zone gelöscht, Objekt fehlt, Figur weg).
func _resolve(to: Variant) -> Dictionary:
	if not (to is Dictionary):
		return {}
	var t: Dictionary = to
	if t.has("unit"):
		var node = runner.unit_node(str(t["unit"]))
		if node == null:
			return {}
		return _place_at(node.global_position, -1, ARRIVE_UNIT, "unit", str(t["unit"]))
	if t.has("item"):
		var item_id := str(t["item"])
		var where: Dictionary = runner.item_position(item_id)
		if where.is_empty():
			var def := MissionData.find(runner.data, "items", item_id)
			if def.is_empty():
				return {}
			return _place_at(MissionData.v3(def.get("pos")), int(def.get("level", 0)), ARRIVE, "", "")
		return _place_at(where["pos"], -1, ARRIVE, "item", item_id)
	if t.has("object"):
		var object_id := str(t["object"])
		if runner.objects == null or not runner.objects.has_object(object_id):
			return {}
		return _place_at(runner.objects.foot_of(object_id), -1, ARRIVE_OBJECT, "", "")
	if t.has("zone"):
		var zone: Dictionary = runner.zones.get(str(t["zone"]), {})
		if zone.is_empty():
			return {}
		var place := _place_at(MissionData.v3(zone.get("pos")), int(zone.get("level", 0)), ARRIVE, "", "")
		# Er läuft zur Mitte; endet sein Weg vorher (Mitte auf der Fahrbahn, in einem Beet), reicht es, in der Zone zu stehen
		place["near"] = float(zone.get("radius", 6.0)) * 0.9
		return place
	if t.has("pos"):
		return _place_at(MissionData.v3(t["pos"]), int(t.get("level", 0)), ARRIVE, "", "")
	return {}


## Ort einordnen: in einem Haus (Etage nach der Höhe, wie beim Setzen der Figuren – mission_runner._locate) oder draußen, dort auf
## die Stadt-Navigation eingerastet (_street_spot). Eine Stelle über dem Boden ohne Etage (Sims, Dach ohne Zugang) gilt als draußen.
func _place_at(pos: Vector3, level: int, reach: float, moving: String, ref: String) -> Dictionary:
	var where: Dictionary = runner._locate(pos)
	# Die Etage aus der Datei gilt, wenn die Höhe nicht dazu passt (Punkt mit y 0 und "level": 2 – von Hand geschrieben oder vor
	# einem Umbau des Hauses gesetzt): dann auf deren Fußboden in diesem Haus
	var it = main.interiors
	if level > 0 and it != null:
		var house = where["entry"] if not where.is_empty() else it.building_at(pos)
		# is_stop: Etagen, Dach UND Keller (28/29) – "level < selectable_floors" schloss jeden Keller aus (siehe Kopf)
		if house != null and it.is_stop(house, level) and (where.is_empty() or int(where["level"]) != level):
			where = {"entry": house, "level": level}
			pos.y = float(it._floor_world_y(house, level))
	if where.is_empty():
		return {"pos": runner._street_spot(pos), "raw": pos, "entry": null, "level": -1, "reach": reach, "moving": moving, "ref": ref}
	return {"pos": pos, "raw": pos, "entry": where["entry"], "level": int(where["level"]), "reach": reach, "moving": moving,
		"ref": ref}


## Ein Takt Weg zum Ziel. Erst der Aufzug, wenn das Ziel auf einer anderen Etage liegt (bzw. hinunter, wenn es draußen oder in
## einem anderen Haus liegt), dann zu Fuß – von draußen ins Haus führt die Stadtkarte durch die Tür, im Erdgeschoss steigt die
## beobachtete Figur selbst auf die Etagenkarte um (building_interiors._sync_walker_map).
func _travel(run: Run, target: Dictionary, step: float, running: bool) -> int:
	var u = run.unit
	var p = u.person
	var it = main.interiors
	var leg := run.leg
	leg["t"] = float(leg.get("t", 0.0)) + step
	if it != null and it.is_riding(p):
		return T_RUNNING
	var t_entry = target["entry"]
	var t_level: int = target["level"]
	var cur_entry = it.building_of(p) if it != null else null
	var cur_level: int = int(it.floor_of(p)) if it != null else -1
	# Neuer Abschnitt (Haus betreten/verlassen, andere Etage): Die Uhr fürs Feststecken beginnt neu – Aufzugfahrt und Wartezeit an
	# der Kabine zählen nicht als "kommt nicht näher"
	var section := "%s:%d" % [str(cur_entry), cur_level]
	if str(leg.get("section", "")) != section:
		leg["section"] = section
		leg.erase("best")
		leg["best_t"] = leg["t"]
	# VERSIEGELTE HÄUSER (siehe Kopf, _hop): Solange ein Durchgang nötig ist, ist das Zwischenziel das Haus, in dem er beginnt, auf
	# dessen Ebene; steht er dort, geht es hinüber (Stehpunkt hinter der Öffnung gegenüber), danach von dort wie gewohnt weiter.
	var hop: Dictionary = _hop(leg, p, cur_entry, t_entry) if it != null else {}
	if hop.has("fail"):
		return T_FAILED   # versiegelt, kein Durchgang zu einer offenen Tür: unerreichbar – nicht 40 s gegen die Wand
	var crossing := false
	if not hop.is_empty():
		crossing = cur_entry == hop["through"] and cur_level == int(hop["level"])
		t_entry = hop["through"]
		t_level = int(hop["level"])
	if crossing:
		pass   # im Durchgangshaus auf dessen Ebene: hinüber (unten)
	elif t_entry == null:
		if cur_entry != null and cur_level > 0:
			return _lift(run, cur_entry, cur_level, 0, step)
	elif cur_entry == t_entry:
		if cur_level != t_level:
			return _lift(run, cur_entry, cur_level, t_level, step)
	elif cur_entry != null and cur_level > 0:
		return _lift(run, cur_entry, cur_level, 0, step)
	leg["lift_t"] = 0.0
	var final := hop.is_empty()
	var goal: Vector3 = target["pos"]
	if crossing:
		goal = hop["goal"]
		if leg.get("hop_built") != hop["far"]:
			leg["hop_built"] = hop["far"]
			# Gegenseite bauen: Den Link über die Teilung legt passages.gd erst, wenn BEIDE Ebenen stehen (floor_built), und eine
			# Missionsfigur schneidet kein Haus auf (mission_unit) – von selbst würde dort nichts gebaut
			it._ensure_floor(hop["far"], int(hop["far_level"]))
	elif t_entry != null:
		if leg.get("ensured") != t_entry:
			leg["ensured"] = t_entry
			it._ensure_floor(t_entry, 0)   # Erdgeschoss des Zielhauses (Tür, Aufzug) – baut nur, was fehlt
		if not final:
			# Durchgangshaus (_hop), er steht draußen oder in einem anderen Erdgeschoss: zu dessen Aufzug, durch seine offene Tür
			goal = it.lift_spot(t_entry, 0)
			if not goal.is_finite():
				return T_FAILED
		elif cur_entry == t_entry or t_level <= 0:
			goal = _floor_goal(leg, target, t_level, p)
		else:
			final = false
			goal = it.lift_spot(t_entry, 0)
			if not goal.is_finite():
				return T_FAILED   # Haus ohne Aufzug: oben kommt er nicht hin
	var at: Vector3 = p.global_position
	var d := _flat(at, goal)
	var reach: float = target["reach"]
	var same: bool = (t_entry == null and cur_level < 0) or (t_entry != null and cur_entry == t_entry and cur_level == t_level)
	if final and same and d <= reach:
		return T_ARRIVED
	if d < float(leg.get("best", INF)) - 0.5:
		leg["best"] = d
		leg["best_t"] = leg["t"]
	var finished: bool = p.nav_agent.is_navigation_finished()
	var issued_ago := float(leg["t"]) - float(leg.get("issued_t", -100.0))
	# "Weg zu Ende" zählt erst für einen Weg DIESES Schritts: Zu Beginn steht noch das Ende des vorigen Wegs (oder das Halt
	# von WAIT/Bombe) im NavigationAgent – ein Punkt bis 3 m weiter galt sonst sofort als erreicht, er ging gar nicht los
	# (Prüflauf: LOOP zwischen zwei Punkten 4 m auseinander war nach 3 s schon zweimal durch – gerannt sind es gut 5 s).
	if final and same and finished and leg.has("issued_t") and issued_ago > 0.75 \
			and d <= maxf(NEAR_ARRIVE, float(target.get("near", 0.0))):
		return T_ARRIVED
	if float(leg["t"]) - float(leg.get("best_t", leg["t"])) > STALL_GIVE_UP:
		return T_FAILED
	var old: Vector3 = leg.get("goal", Vector3.INF)
	leg["repath"] = float(leg.get("repath", 0.0)) - step
	if u.interrupted or not old.is_finite() or _flat(old, goal) > 0.4 or float(leg["repath"]) <= 0.0 \
			or (finished and issued_ago > 1.0):
		_walk(run, goal, running)
	return T_RUNNING


## Stehplatz auf der Zieletage. Gemerkt erst, wenn er dort steht – vorher gibt es die Etagenkarte womöglich noch nicht, und
## snap_to_level fiele auf den Wunschpunkt zurück (der kann in einem Möbel liegen).
func _floor_goal(leg: Dictionary, target: Dictionary, level: int, p) -> Vector3:
	var cached: Variant = leg.get("floor_goal")
	if cached is Vector3:
		return cached
	var spot: Vector3 = runner._floor_spot({"entry": target["entry"], "level": level}, target["raw"])
	var it = main.interiors
	if it != null and it.building_of(p) == target["entry"] and int(it.floor_of(p)) == level:
		leg["floor_goal"] = spot
	return spot


## Aufzug: zur Kabine dieser Etage, einsteigen (ride baut die Zieletage), fahren. Wie breaks._lift_leg: erst dicht an der Kabine,
## nach LIFT_PATIENCE auch aus dem Umkreis der Mitfahrer. Kein Aufzug oder zu lange: hinunter geht es über den Notausgang
## (put_outside), hinauf nicht (T_FAILED).
func _lift(run: Run, entry, cur_level: int, to_level: int, step: float) -> int:
	var p = run.unit.person
	var it = main.interiors
	var leg := run.leg
	leg["lift_t"] = float(leg.get("lift_t", 0.0)) + step
	leg["best_t"] = float(leg.get("t", 0.0))   # am Aufzug zählt LIFT_GIVE_UP, nicht STALL_GIVE_UP
	leg.erase("best")
	var waited := float(leg["lift_t"])
	if waited > LIFT_GIVE_UP:
		leg["lift_t"] = 0.0
		if to_level == 0 and not _all_sealed(entry):   # versiegelt (siehe Kopf): kein Notausgang vor die zugemauerte Tür
			it.put_outside(p)
			leg.erase("goal")
			return T_RUNNING
		return T_FAILED
	var reach: float = Config.LIFT_REACH if waited < LIFT_PATIENCE else Config.COMPANION_REACH
	if it.ride(p, to_level, reach):
		leg.erase("goal")
		leg.erase("floor_goal")
		return T_RUNNING
	var spot: Vector3 = it.lift_spot(entry, cur_level)
	if not spot.is_finite():
		if to_level == 0 and not _all_sealed(entry):
			it.put_outside(p)
			leg.erase("goal")
			return T_RUNNING
		return T_FAILED
	if _flat(p.global_position, spot) <= 1.0 and p.nav_agent.is_navigation_finished() and not run.unit.interrupted:
		return T_RUNNING   # steht vor der Kabine: ride() versucht es jeden Takt
	var old: Vector3 = leg.get("goal", Vector3.INF)
	leg["repath"] = float(leg.get("repath", 0.0)) - step
	if run.unit.interrupted or not old.is_finite() or _flat(old, spot) > 0.4 or float(leg["repath"]) <= 0.0:
		_walk(run, spot, false)
	return T_RUNNING


## VERSIEGELTE HÄUSER (siehe Kopf): Durchgang, über den der Weg von cur_entry (null = draußen) nach t_entry (null = draußen) gehen
## muss. {} = keiner nötig (dasselbe Haus, oder beide Seiten haben eine offene Tür), {"fail": true} = nötig, aber keiner brauchbar,
## sonst {"through": Haus, in dem er hinübergeht, "level": dessen Ebene dort, "far": Haus gegenüber, "far_level", "goal":
## Stehpunkt hinter der Öffnung im Haus GEGENÜBER (interiors.opening_world "inside")} – wer dort steht, ist über die Teilung und
## gehört dem anderen Haus (0,1-s-Takt von building_interiors); _travel geht von dort wie gewohnt weiter.
## Je EIN Sprung: (A) er steht in einem versiegelten Haus – hinaus in ein Nachbarhaus mit offener Tür oder gleich ins Zielhaus;
## (B) das Ziel liegt in einem versiegelten Haus – hinein aus einem Nachbarhaus mit offener Tür (am liebsten dem, in dem er steht).
## Nach (A) kann (B) folgen. Gemerkt je Wegstück, solange Start- und Zielhaus dieselben sind (opening_world baut je Aufruf ein
## Wörterbuch, und _travel läuft jeden Takt).
func _hop(leg: Dictionary, p, cur_entry, t_entry) -> Dictionary:
	if cur_entry == t_entry:
		return {}
	if leg.has("hop") and leg.get("hop_from") == cur_entry and leg.get("hop_to") == t_entry:
		return leg["hop"]
	var hop := {}
	if cur_entry != null and _all_sealed(cur_entry):
		hop = _passage_of(cur_entry, t_entry, p, false)
	elif t_entry != null and _all_sealed(t_entry):
		hop = _passage_of(t_entry, cur_entry, p, true)
	leg["hop"] = hop
	leg["hop_from"] = cur_entry
	leg["hop_to"] = t_entry
	return hop


## Bester Durchgang des versiegelten Hauses sealed: inbound = hinein (er kommt aus other bzw. von draußen), sonst hinaus (other =
## Zielhaus oder null). Brauchbar: Gegenseite ist ein stehendes Haus, das other selbst ist oder eine offene Tür hat, und der Aufzug
## des Hauses, in dem er hinübergeht, hält auf der Ebene des Durchgangs. other gewinnt (ein Sprung weniger), sonst der nächste.
func _passage_of(sealed, other, p, inbound: bool) -> Dictionary:
	var it = main.interiors
	var best := {}
	var best_score := INF
	for raw: Variant in sealed.annexes:
		if not raw is Dictionary:
			continue
		var annex: Dictionary = raw
		var peer = annex.get("peer")
		if peer == null or not is_instance_valid(peer.body) or not it.entries.has(peer):
			continue   # Sackgasse (Platzkiosk) oder eingestürzte Gegenseite
		if peer != other and _all_sealed(peer):
			continue
		var through = peer if inbound else sealed
		var far = sealed if inbound else peer
		var level: int = int(annex["peer_level"]) if inbound else int(annex["level"])
		var far_level: int = int(annex["level"]) if inbound else int(annex["peer_level"])
		if (through.lift as Dictionary).is_empty() or not it.is_stop(through, level):
			continue   # dorthin fährt in diesem Haus kein Aufzug
		var mouth: Dictionary = it.opening_world(far, far_level, str(annex.get("passage", "")))
		if mouth.is_empty():
			continue
		var goal: Vector3 = mouth["inside"]
		var score := _flat(p.global_position, goal) - (1.0e6 if peer == other else 0.0)
		if score < best_score:
			best_score = score
			best = {"through": through, "level": level, "far": far, "far_level": far_level, "goal": goal}
	if best.is_empty():
		return {"fail": true}
	return best


## Hat das Haus KEINE offene Straßentür (interiors.all_sealed, siehe Kopf)? Älterer Kern ohne die Abfrage: nein.
func _all_sealed(entry) -> bool:
	var it = main.interiors if main != null else null
	return entry != null and it != null and it.has_method("all_sealed") and bool(it.all_sealed(entry))


func _walk(run: Run, goal: Vector3, running: bool) -> void:
	var p = run.unit.person
	p.controlled = true
	p.facing_override = false
	p.post_sway = false
	p.hold_still = false
	p.speed_factor = RUN_FACTOR if running else 1.0
	p.move_to(goal)
	run.leg["goal"] = goal
	run.leg["issued_t"] = float(run.leg.get("t", 0.0))
	run.leg["repath"] = REPATH


static func _halt(p) -> void:
	p.move_to(p.global_position)


# ==============================================================================
#  TAKT DES MODULS: Hocke (aufheben, ablegen), Arbeit am Kasten, Koffer in Figurenhand
# ==============================================================================

func _process(delta: float) -> void:
	if runner == null or main == null:
		return
	if not _runs.is_empty():
		for id: Variant in _runs.keys():
			var run: Run = _runs.get(id)
			if run == null:
				continue
			if not _alive(run.unit.person):
				if run.mode == MODE_STEPS:
					orders_finished.emit(str(id), run.set_id, false)
				_close(run, false)   # tot (oder weg): Auftrag vorbei, kein THEN
				continue
			if not run.hand.is_empty():
				run.hand["left"] = float(run.hand["left"]) - delta
				if float(run.hand["left"]) <= 0.0:
					_hand_done(run)
			if run.work != null:
				_work(run, delta)
	if not _carried.is_empty():
		_update_carried(delta)


## Die Hand ist unten (HAND_DOWN nach Beginn der Hocke): Koffer nehmen bzw. hinlegen – nur, wenn er noch hockt (umgeworfen,
## betäubt, end_squat: nichts).
func _hand_done(run: Run) -> void:
	var h := run.hand
	run.hand = {}
	var p = run.unit.person
	var ok := false
	if _alive(p) and not p.is_down and float(p.place_down) > 0.0:
		match str(h.get("kind", "")):
			"take":
				ok = _take(p, h.get("drop"), str(h.get("item", "")))
			"put":
				ok = _put(run, h.get("tags", []))
			"plant":
				# REMOTE EXPLOSIVE haftet (Besitzer = diese Figur); {} = Wagen weg, Träger zerstört, schon NPC_MAX_BOMBS scharf
				var bombs = _remote_bombs()
				ok = bombs != null and not (bombs.npc_plant(p, h.get("spot", {})) as Dictionary).is_empty()
	run.leg["hand"] = "ok" if ok else "fail"


func _take(p, drop, item_id: String) -> bool:
	var drops = main.get("weapon_drops")
	if drops == null or drop == null or not drops.drops.has(drop) or bool(drop.taken):
		return false
	var cargo_id := str(drop.weapon_id)
	var tag := str(drop.tag) if str(drop.tag) != "" else item_id
	drops._remove(drop)   # wie take(): aus der Liste, Aufheb-Aufträge der Agenten verworfen, Knoten weg
	# Der Runner merkt sich das gesetzte Fundstück: verschwindet es aus der Liste, hielte _item_taken es für "von einem Agenten
	# genommen" (TAKEN). Eine Figur hat ihn – das ist nicht genommen.
	if runner.items.has(tag):
		runner.items[tag]["drop"] = null
	_attach(p, cargo_id, tag)
	var sfx = main.get("sfx")
	if sfx != null:
		sfx.play_file_at(Config.SFX_WEAPON_TAKE, p.global_position, 0.08)
	runner._evaluate_soon()
	return true


func _put(run: Run, tags: Array) -> bool:
	var p = run.unit.person
	var any := false
	for e: Dictionary in _carried.duplicate():
		if e["person"] == p and tags.has(str(e["tag"])):
			run.held.erase(str(e["tag"]))   # mit Absicht abgelegt: kein "verloren"
			_drop_entry(e, Vector3.ZERO, any)
			any = true
	return any


func _attach(p, cargo_id: String, tag: String) -> void:
	var node := Node3D.new()
	node.name = "Weapon_Cargo"   # wie agent._mount_cargo: Klon- und Zerfallsbilder lassen Weapon_* in Ruhe
	node.add_child(WeaponModel.build(cargo_id, main.materials))
	var e := {"person": p, "cargo": cargo_id, "tag": tag, "node": node, "last": p.global_position, "dead": 0.0, "hip": false}
	_carried.append(e)
	_mount(e, true)


## Koffer in Figurenhand: Tod (nach SPILL_DELAY, mit Schwung aus der Hand), betäubt/umgeworfen oder bekehrt (sofort), weg (an der
## letzten Stelle) – sonst an der linken Hand halten und senkrecht hängen lassen.
func _update_carried(delta: float) -> void:
	for i in range(_carried.size() - 1, -1, -1):
		if i >= _carried.size():
			continue
		var e: Dictionary = _carried[i]
		var p = e["person"]
		if p == null or not is_instance_valid(p):
			_drop_entry(e, Vector3.ZERO, false)
			continue
		if p.is_dead:
			e["dead"] = float(e["dead"]) + delta
			if float(e["dead"]) >= SPILL_DELAY:
				_drop_entry(e, _spill(), false)
			continue
		if p.is_down or p.persuaded_by != null:
			_drop_entry(e, _nudge(), false)
			continue
		e["last"] = p.global_position
		_mount(e, false)


## An die linke Hand (WeaponModel.mount_cargo) – neu nur, wenn etwas den Arm umgestellt hat (Waffe gezogen: mount setzt den linken
## Arm zurück) oder die Hüfte gefragt ist (gezogene Zweihandwaffe). Bei der Arbeit am Kasten gehört der Arm der Arbeitspose.
func _mount(e: Dictionary, force: bool) -> void:
	var p = e["person"]
	var node: Variant = e["node"]
	if node == null or not is_instance_valid(node):
		node = Node3D.new()
		(node as Node3D).name = "Weapon_Cargo"
		(node as Node3D).add_child(WeaponModel.build(str(e["cargo"]), main.materials))
		e["node"] = node
		force = true
	var rig: Dictionary = p.rig
	if rig.is_empty() or not (rig.has("elbows") or rig.has("arms")):
		return
	var weapon := str(p.get("weapon_name")) if p.get("weapon_name") != null else ""
	var at_hip: bool = bool(p.get("weapon_drawn")) and weapon != "" and WeaponModel.is_two_handed(weapon)
	var working := false
	for run: Run in _runs.values():
		if run.unit.person == p and run.work != null:
			working = true
	var s := float(p.body_height) / 1.8
	var holder := node as Node3D
	if force or holder.get_parent() == null or at_hip != bool(e["hip"]) \
			or (not at_hip and not working and not is_equal_approx(float(p.left_arm_pose), WeaponModel.CARGO_ARM_POSE)):
		WeaponModel.mount_cargo(p, holder, at_hip, s)
		e["hip"] = at_hip
	if not at_hip:
		_hang(p, holder, str(e["cargo"]), s)


## Senkrecht hängen lassen wie agent._hang_cargo (sonst schwänge der Koffer mit dem Unterarm) – nie in den Boden.
func _hang(p, node: Node3D, cargo_id: String, s: float) -> void:
	var hand := node.get_parent() as Node3D
	if hand == null or not hand.is_inside_tree():
		return
	var facing: Vector3 = p.global_transform.basis.z
	var upper: Variant = (p.rig as Dictionary).get("upper")
	if upper != null and is_instance_valid(upper) and upper is Node3D:
		facing = (upper as Node3D).global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		facing = Vector3.BACK
	facing = facing.normalized()
	var hang := Basis(Vector3.UP.cross(facing), Vector3.UP, facing).scaled(Vector3.ONE * s)
	var grip: Vector3 = hand.global_transform * (WeaponModel.CARGO_GRIP * s)
	grip.y = maxf(grip.y, float(p.global_position.y) + Cargo.hang_depth(cargo_id) * s + 0.01)
	node.global_transform = Transform3D(hang, grip)


## Koffer aus der Hand auf den Boden (weapon_drops.place_cargo: liegt mit seinem Etikett wie jeder Missionsgegenstand).
## impulse ZERO = hingelegt (auf den Boden eingerastet), sonst fällt/fliegt er aus der Hand.
func _drop_entry(e: Dictionary, impulse: Vector3, silent: bool) -> void:
	_carried.erase(e)
	var p = e["person"]
	var at: Vector3 = (e["last"] as Vector3) + Vector3.UP * 0.6
	if p != null and is_instance_valid(p):
		at = WeaponDropsScript._hand_or_feet(p, 0)
	var node: Variant = e["node"]
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()
	var drops = main.get("weapon_drops")
	if drops != null:
		drops.place_cargo(str(e["cargo"]), at + (Vector3.UP * 0.1 if impulse != Vector3.ZERO else Vector3.ZERO),
			str(e["tag"]), false, impulse, silent)
	runner._evaluate_soon()


func _holds(p, tag: String) -> bool:
	for e: Dictionary in _carried:
		if e["person"] == p and str(e["tag"]) == tag:
			return true
	return false


static func _spill() -> Vector3:
	var scatter := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	return scatter * randf_range(1.5, 3.5) + Vector3.UP * randf_range(1.0, 2.2)


static func _nudge() -> Vector3:
	var scatter := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	return scatter * 0.8 + Vector3.UP * 1.2


# ==============================================================================
#  HILFEN
# ==============================================================================

func _set_def(u, set_id: String) -> Dictionary:
	var sets: Variant = u.def.get("orders", [])
	if not (sets is Array):
		return {}
	for entry: Variant in sets:
		if entry is Dictionary and (set_id == "" or str((entry as Dictionary).get("id", "")) == set_id):
			return entry
	return {}


## Satz mit "start": "start" (der erste) – {} = keiner
func _auto_def(u) -> Dictionary:
	var sets: Variant = u.def.get("orders", [])
	if not (sets is Array):
		return {}
	for entry: Variant in sets:
		if entry is Dictionary and str((entry as Dictionary).get("start", "script")) == START_AUTO:
			return entry
	return {}


## Aufträge nur für Fußgänger, die laufen können: keine Spinne (führt sich selbst), kein Posten ohne Boden (Sims, Dach ohne Zugang)
func _can_order(u) -> bool:
	if str(u.kind) != MissionData.KIND_PERSON or bool(u.stationary):
		_warn("cannot:" + str(u.id), "Auftrag: Figur %s kann keine Aufträge ausführen (Spinne oder Posten ohne Boden)" % u.id)
		return false
	return _alive(u.person) and u.person.persuaded_by == null and not bool(u.persuaded)


## Trägt ein Agent gerade diesen Körper als Klon (Clone Shield) – und nicht schon seit dem Start?
func _cloned(p) -> bool:
	if main == null or main.squad == null:
		return false
	for agent in main.squad.agents:
		if agent == null or not is_instance_valid(agent) or float(agent.get("disguise_time")) <= 0.0:
			continue
		var source: Variant = agent.get("clone_source")
		if source != null and is_instance_valid(source) and source == p and _start_clones.get(agent) != p:
			return true
	return false


func _warn(key: String, text: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(text)


static func _key(unit_id: String, set_id: String) -> String:
	return unit_id + "/" + set_id


static func _alive(person) -> bool:
	return person != null and is_instance_valid(person) and not person.is_dead


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
