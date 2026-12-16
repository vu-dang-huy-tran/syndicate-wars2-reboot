extends RefCounted
## crew_scans.gd – DER BEAMTE AM FENSTER SCANNT (Paket S, Nutzer 2026-10-21, wörtlich: „die flug autos mit den polizisten drin,
## scannt nicht mehr. sondern der polizist darin nach ermessen“).
##
## WAS: Sitzen Beamte in einer Flugstreife (police_drones) oder einem Streifenwagen (police_patrol), scannt nicht mehr das
## Fahrzeug (Scannerkopf unter der Nase bzw. Dachlaser), sondern EIN Beamter an seinem Fenster: Scheibe runter, Arm mit dem
## Handscanner hinaus (CarOccupants.scan_arm, Paket W), der Strahl kommt aus der Linse (scan_point) – erst, wenn der Scanner
## wirklich draußen ist (arm_state.ready). Ergebnis und Banner wie bei der Fußstreife (der Aufrufer ruft notoriety.police_scan
## mit SOURCE "POLICE": „POLICE SCAN: AGENT n …“). Je Fahrzeug höchstens ein Scan zugleich.
## NACH ERMESSEN (Wahl in choose): Nur wer im SICHTKEGEL eines Beamten am Fenster steht (vision.gd: Kopf des Rigs bzw. ohne Rig
## CarOccupants.virtual_eyes – derselbe Blick; Kegel der Bewaffneten, eigener Wagen verdeckt über die Mitte/Dach/Boden
## (window_frame_ok), Reichweite mit der HÖHENREGEL Vision.in_reach). Wer hinter dem Beamten ist, wird nie gescannt.
##   Agenten zuerst (wie bisher): Laute (gezogene erkennbare Waffe, VERDÄCHTIG, GESUCHT – entscheidet der Aufrufer) immer, sonst
##   als Zufallskontrolle POLICE_AGENT_SCAN_CHANCE × Auffälligkeit (conspicuous.gd: bewaffnet 1,5, rennend 3, Gruppe 7,2).
##   Danach Passanten: der Auffälligste im Kegel (Faktor, bei Gleichstand der Nächste); Auffällige mit NOTABLE_CHANCE × Faktor,
##   Unauffällige nur als Stichprobe SPOT_CHANCE je Takt. Nach jedem Scan Pause des Fahrzeugs (pause_for, ÷ Faktor) und Ruhe
##   für die Person (COOLDOWN). Gewürfelt wird mit EIGENEM Würfel (LifeSeed ["crew_scans", Salz]) – nie _ctx.rng, nie die
##   Würfel der Aufrufer (Kurse und Spawns der Streifen bleiben, wie sie waren).
## Reichweite: RANGE (wie der alte Dachlaser 12 m), Rennende × CONSPICUOUS_REACH_RUN/GROUP, aber nie weiter als der gezeichnete
## Kegel (VISION_RANGE); höher sitzend weiter (Flugstreife: Vision.in_reach, die eigene Höhe kostet keinen Weg).
## Ohne Besatzung entscheidet der Aufrufer selbst (alter Fahrzeugscanner) – dieser Baustein kennt nur Beamte.
## KOSTEN: je Fahrzeug und Takt (0,5 s, vom Aufrufer) eine Schleife über Agenten und wache Passanten mit billigen Vorproben
## (waagerechter Abstand), Sitzprüfung nur in Reichweite, EIN Sichtstrahl für den Besten. Laufender Scan: ein Strahl je LOS_TICK.
## car_occupants.gd nur dynamisch (kein preload: Kreis über humanoid_builder/vision) – im Feld _occ, nicht statisch.

const Config = preload("res://scripts/config.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Conspicuous = preload("res://scripts/characters/conspicuous.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")
const OCCUPANTS_PATH := "res://scripts/vehicles/car_occupants.gd"

const SOURCE := "POLICE"            # Banner wie bei der Fußstreife: „POLICE SCAN: AGENT n IDENTIFIED / – NO WEAPON FOUND“
const RANGE := 12.0                 # gewohnte Reichweite am Fenster (Straße) – wie der alte Dachlaser POLICE_CAR_SCAN_RANGE
const BREAK := 18.0                 # weiter weg (mit Höhenregel): Scan abgebrochen
const SPOT_CHANCE := 0.12           # je Takt: Stichprobe bei einem unauffälligen Passanten im Kegel
const NOTABLE_CHANCE := 0.3         # je Takt × Faktor: auffälliger Passant (bewaffnet 0,45, rennend 0,9, Gruppe immer)
const PAUSE := Vector2(5.0, 11.0)   # Pause des Fahrzeugs nach einem Scan (= POLICE_DRONE_SCAN_PAUSE)
const PAUSE_MIN := 1.5              # ... nach einem Auffälligen ÷ Faktor, aber mindestens so lange
const COOLDOWN := 30.0              # dieselbe Person so lange nicht wieder (Agenten: zusätzlich die Ruhe des Aufrufers)
const READY_FALLBACK := 0.75        # ohne Rig: so lange brauchen Scheibe + Arm (gemessen 0,7 s, Paket W)
const READY_WAIT := 2.5             # Scanner nach so langer Zeit noch nicht draußen (Waffe hat Vorrang): aufgeben
const LOSE_TIME := 0.6              # so lange darf das Ziel aus Fenster/Sicht sein, dann reißt der Scan ab
const LOS_TICK := 0.25              # Sichtstrahl im laufenden Scan
const LASER_FADE := 0.3

## Ein laufender Scan eines Beamten.
class Job:
	var vehicle                     # Drone bzw. traffic-Car
	var root: Node3D                # car.node / Drone.node (CarOccupants findet die Kabine selbst)
	var seat := -1
	var target                      # Agent oder Passant
	var factor := 1.0               # Auffälligkeit beim Start (Pause danach)
	var duration := 2.6
	var t := 0.0                    # seit dem Start (Scheibe/Arm)
	var beam := 0.0                 # Scan-Fortschritt (läuft erst, wenn der Scanner draußen ist)
	var ready := false
	var lost := 0.0
	var los_t := 0.0
	var los_ok := true
	var laser: ScanLaser = null
	var why := ""                   # Abbruchgrund (Tests, stats "why_…"): invalid, gone, lost_frame, lost_view, not_ready

var stats := {"started": 0, "done": 0, "aborted": 0, "agents": 0, "people": 0}
var last := {}                       # zuletzt gestarteter Scan (Tests): {target, seat, align, distance}

var _host: Node = null
var _sight := Callable()             # func(eye: Vector3, target) -> bool: Sichtstrahl wie der Aufrufer ihn rechnet
var _rng := RandomNumberGenerator.new()
var _jobs := {}                      # Fahrzeug -> Job
var _cool := {}                      # Person -> Restsekunden
var _occ: Script = null
var _occ_tried := false
var _cos_armed := cos(deg_to_rad(Config.VISION_CONE_DEG_ARMED))


## host: Elternknoten der Scanlaser; salt: eigener Würfel je Aufrufer; sight: Sichtstrahl vom Auge auf das Ziel.
func setup(host: Node, salt: String, sight: Callable) -> void:
	_host = host
	_sight = sight
	_rng.seed = LifeSeed.mix(["crew_scans", salt])


## Je Bild: Ruhezeiten der Personen herunterzählen.
func tick(delta: float) -> void:
	for key in _cool.keys():
		if not is_instance_valid(key):
			_cool.erase(key)
			continue
		_cool[key] -= delta
		if float(_cool[key]) <= 0.0:
			_cool.erase(key)


func job_of(vehicle) -> Job:
	return _jobs.get(vehicle)


func busy(vehicle) -> bool:
	return _jobs.has(vehicle)


func count() -> int:
	return _jobs.size()


func jobs() -> Array:
	return _jobs.values()


## Je Person und Takt mehrfach gefragt (Vorsiebe der Aufrufer, choose): über die Schlüssel, ohne values()-Kopie.
func is_target(person) -> bool:
	for vehicle in _jobs:
		if (_jobs[vehicle] as Job).target == person:
			return true
	return false


func cooling(person) -> bool:
	return _cool.has(person)


## Pause des Fahrzeugs nach einem Scan (eigener Würfel): nach einem Auffälligen kürzer.
func pause_for(factor: float) -> float:
	var pause := _rng.randf_range(PAUSE.x, PAUSE.y)
	return maxf(PAUSE_MIN, pause / factor) if factor > 1.0 else pause


# ==============================================================================
#  AUGEN AM FENSTER
# ==============================================================================

## Die Beamten am Fenster: [{seat, eye, dir, entry}] – Plätze 0 … crew−1 (so belegt car_occupants sie). Mit Rig der Kopf aus
## vision.window_viewers_of (dreht er sich, schwenkt der Kegel mit), sonst CarOccupants.virtual_eyes (derselbe Blick).
func eyes(vehicle, root: Node3D, crew: int) -> Array:
	var out: Array = []
	if crew <= 0 or root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return out
	var covered := {}
	var list := Vision.window_viewers_of(vehicle)
	if list.is_empty():
		list = Vision.window_viewers_of(root)
	for entry: Dictionary in list:
		var seat := int(entry.get("seat", -1))
		if seat < 0 or seat >= crew or covered.has(seat) or String(entry.get("role", "")) == "agent":
			continue
		var eye := Vision.window_eye(entry)
		if not eye.is_finite():
			continue
		covered[seat] = true
		out.append({"seat": seat, "eye": eye, "dir": Vision.window_dir(entry), "entry": entry})
	if covered.size() < crew:
		var occ := _occupants()
		if occ != null:
			var virt: Variant = occ.call("virtual_eyes", root, crew)
			if virt is Array:
				for e: Dictionary in virt:
					var seat := int(e.get("seat", -1))
					if seat < 0 or covered.has(seat):
						continue
					out.append({"seat": seat, "eye": e["eye"], "dir": e["dir"],
						"entry": {"root": e.get("root", root), "seat": seat}})
	return out


## Sieht dieser Beamte (Eintrag aus eyes) die Füße bei point? Rückgabe: Ausrichtung (cos zur Blickrichtung, 1 = mittig) oder
## −2 = sieht es nicht. reach: Reichweite auf der Straße (Höhenregel über Vision.in_reach). Ohne Sichtstrahl.
func seat_align(e: Dictionary, point: Vector3, reach: float) -> float:
	var eye: Vector3 = e["eye"]
	var entry: Dictionary = e["entry"]
	var aim := point + Vector3.UP * Config.VISION_AIM
	if not Vision.window_frame_ok(entry, eye, aim.x - eye.x, aim.z - eye.z, aim.y - eye.y):
		return -2.0   # eigener Wagen: Dach, Boden, über die Wagenmitte
	if not Vision.in_reach(eye - Vector3.UP * Config.VISION_EYE, eye, point, reach):
		return -2.0
	var dx := point.x - eye.x
	var dz := point.z - eye.z
	var h := sqrt(dx * dx + dz * dz)
	if h <= Config.VISION_CLOSE:
		return 1.0
	var f: Vector3 = e["dir"]
	var c := (f.x * dx + f.z * dz) / h if f != Vector3.ZERO else 1.0
	if entry.has("head"):
		# Rig: DIE Regel aus vision.gd (Kegel der Bewaffneten, im Gefecht rundum)
		return c if Vision.window_in_cone(entry, point, eye) else -2.0
	return c if c >= _cos_armed else -2.0


## Bester Beamter für point: [Eintrag, Ausrichtung] oder [].
func _best_eye(list: Array, point: Vector3, reach: float) -> Array:
	var best: Array = []
	var best_c := -1.5
	for e: Dictionary in list:
		var c := seat_align(e, point, reach)
		if c > best_c:
			best_c = c
			best = [e, c]
	return best


## Reichweite für w: RANGE, Rennende weiter (conspicuous-Stufe), nie über den gezeichneten Kegel (VISION_RANGE).
static func reach_for(w) -> float:
	var lv := Conspicuous.level(w)
	var r := RANGE
	if lv >= 3:
		r *= Config.CONSPICUOUS_REACH_GROUP
	elif lv >= 2:
		r *= Config.CONSPICUOUS_REACH_RUN
	return minf(r, Config.VISION_RANGE)


## Waagerechte Vorprobe für Aufrufer: weiter als das vom Fahrzeug sieht kein Beamter (Kegel × größter Höhenfaktor + Wagen).
static func reach_max() -> float:
	return Config.VISION_RANGE * Vision.max_height_factor() + 3.0


# ==============================================================================
#  NACH ERMESSEN: WEN SCANNT ER?
# ==============================================================================

## Wahl je Takt (Aufrufer: Fahrzeug frei, Pause um). agents/people vom Aufrufer vorgesiebt (lebend, frei, nicht in seiner Ruhe);
## loud(agent) -> bool: gezogene erkennbare Waffe, VERDÄCHTIG oder GESUCHT. Liefert {target, seat, factor, agent} oder {}.
## Höchstens ein Sichtstrahl.
func choose(vehicle, root: Node3D, crew: int, agents: Array, people: Array, loud: Callable) -> Dictionary:
	if guns_out(root, crew):
		return {}   # Die Besatzung schießt gerade (Fensterwaffe draußen): keine Kontrollen nebenbei
	var list := eyes(vehicle, root, crew)
	if list.is_empty():
		return {}
	var center := root.global_position
	var far := reach_max()
	var far2 := far * far
	# Agenten: Laute zuerst, dann der Auffälligste, bei Gleichstand der Nächste
	var pick = null
	var pick_e: Array = []
	var pick_score := -1.0
	var pick_d := INF
	var pick_loud := false
	for agent in agents:
		if not is_instance_valid(agent) or _cool.has(agent) or is_target(agent):
			continue
		var p: Vector3 = agent.global_position
		var d2 := (p.x - center.x) * (p.x - center.x) + (p.z - center.z) * (p.z - center.z)
		if d2 > far2:
			continue
		var seen := _best_eye(list, p, reach_for(agent))
		if seen.is_empty():
			continue
		var is_loud := bool(loud.call(agent)) if loud.is_valid() else false
		var score := Conspicuous.check_multiplier(agent) + (100.0 if is_loud else 0.0)
		if score > pick_score or (score == pick_score and d2 < pick_d):
			pick = agent
			pick_e = seen
			pick_score = score
			pick_d = d2
			pick_loud = is_loud
	if pick != null:
		var factor := Conspicuous.check_multiplier(pick)
		var chance := 1.0 if pick_loud else minf(Config.POLICE_AGENT_SCAN_CHANCE * factor, 1.0)
		if _rng.randf() <= chance and _clear(pick_e[0], pick):
			return _result(pick, pick_e, factor, true, pick_d)
	# Passanten: der Auffälligste im Kegel
	pick = null
	pick_score = -1.0
	pick_d = INF
	for person in people:
		if not is_instance_valid(person) or _cool.has(person) or is_target(person):
			continue
		var p: Vector3 = person.global_position
		var d2 := (p.x - center.x) * (p.x - center.x) + (p.z - center.z) * (p.z - center.z)
		if d2 > far2:
			continue
		var factor := Conspicuous.check_multiplier(person)
		if factor < pick_score or (factor == pick_score and d2 >= pick_d):
			continue   # billig: kann den Besten nicht schlagen – keine Sitzprüfung
		var seen := _best_eye(list, p, reach_for(person))
		if seen.is_empty():
			continue
		pick = person
		pick_e = seen
		pick_score = factor
		pick_d = d2
	if pick == null:
		return {}
	var chance := minf(NOTABLE_CHANCE * pick_score, 1.0) if pick_score > 1.0 else SPOT_CHANCE
	if _rng.randf() > chance or not _clear(pick_e[0], pick):
		return {}
	return _result(pick, pick_e, pick_score, false, pick_d)


## Hält ein Beamter dieses Fahrzeugs gerade seine Waffe aus dem Fenster (vehicle_guns -> CarOccupants.aim_arm)? Dann ist es im
## Gefecht – die Waffe hätte ohnehin Vorrang, ein Scan wartete nur bis READY_WAIT und verfiele.
func guns_out(root: Node3D, crew: int) -> bool:
	var occ := _occupants()
	if occ == null or root == null or not is_instance_valid(root):
		return false
	for seat in mini(crew, 8):
		var st: Variant = occ.call("arm_state", root, seat)
		if st is Dictionary and String((st as Dictionary).get("tool", "")) == "gun":
			return true   # ausfahrend, draußen oder einfahrend (tool wird erst leer, wenn der Arm ganz drin ist)
	return false


func _result(target, seen: Array, factor: float, is_agent: bool, d2: float) -> Dictionary:
	var e: Dictionary = seen[0]
	last = {"target": target, "seat": int(e["seat"]), "align": float(seen[1]), "distance": sqrt(d2),
		"rig": (e["entry"] as Dictionary).has("head")}
	return {"target": target, "seat": int(e["seat"]), "factor": maxf(factor, 1.0), "agent": is_agent}


func _clear(e: Dictionary, target) -> bool:
	return _sight.call(e["eye"], target) if _sight.is_valid() else true


# ==============================================================================
#  ABLAUF EINES SCANS
# ==============================================================================

## Scan beginnen: Scheibe runter, Arm mit Handscanner zum Ziel (CarOccupants.scan_arm). Der Strahl folgt in step.
func start(vehicle, root: Node3D, pick: Dictionary, duration: float) -> Job:
	var job := Job.new()
	job.vehicle = vehicle
	job.root = root
	job.seat = int(pick["seat"])
	job.target = pick["target"]
	job.factor = float(pick.get("factor", 1.0))
	job.duration = duration
	_jobs[vehicle] = job
	stats["started"] += 1
	stats["agents" if bool(pick.get("agent", false)) else "people"] += 1
	_arm(job, true)
	return job


## Ein Bild des Scans: 0 läuft, 1 durchgelaufen, −1 abgebrochen (Ziel weg/ungültig, aus dem Fenster oder der Sicht länger als
## LOSE_TIME, zu weit, Scanner kam nicht hinaus). valid: Der Aufrufer hält das Ziel noch für scanbar.
func step(job: Job, delta: float, valid: bool) -> int:
	job.t += delta
	var target = job.target
	if not valid or target == null or not is_instance_valid(target):
		job.why = "invalid"
		return -1
	if not is_instance_valid(job.root) or not job.root.is_inside_tree():
		job.why = "gone"
		return -1
	var feet: Vector3 = target.global_position
	var height_v: Variant = target.get("body_height")
	var height := float(height_v) if height_v != null else 1.8
	_arm(job, true)
	# Sieht der Beamte ihn noch? Eigener Wagen (Fensterrahmen), Reichweite mit Höhe, Sichtstrahl (alle LOS_TICK).
	# Der Kegel selbst nicht: Er schaut ja hin (scan_arm dreht den Kopf zum Ziel).
	var e := _seat_eye(job)
	var seen := false
	if not e.is_empty():
		var eye: Vector3 = e["eye"]
		var aim := feet + Vector3.UP * Config.VISION_AIM
		seen = Vision.window_frame_ok(e["entry"], eye, aim.x - eye.x, aim.z - eye.z, aim.y - eye.y) \
			and Vision.in_reach(eye - Vector3.UP * Config.VISION_EYE, eye, feet, BREAK)
		if seen:
			job.los_t -= delta
			if job.los_t <= 0.0:
				job.los_t = LOS_TICK
				job.los_ok = _sight.call(eye, target) if _sight.is_valid() else true
			seen = job.los_ok
	job.lost = 0.0 if seen else job.lost + delta
	if job.lost > LOSE_TIME:
		job.why = "lost_view" if e.is_empty() or not job.los_ok else "lost_frame"
		return -1
	# Strahl erst, wenn Scheibe unten und Scanner draußen (Paket W: arm_state.ready); ohne Rig nach READY_FALLBACK
	var occ := _occupants()
	var st: Variant = occ.call("arm_state", job.root, job.seat) if occ != null else {}
	if st is Dictionary and String((st as Dictionary).get("tool", "")) == "gun":
		job.why = "gun"   # die Waffe hat den Arm übernommen (Gefecht): kein Scan nebenbei
		return -1
	if not job.ready:
		if not (st is Dictionary) or (st as Dictionary).is_empty():
			job.ready = job.t >= READY_FALLBACK
		else:
			job.ready = bool((st as Dictionary).get("ready", false)) and String((st as Dictionary).get("tool", "")) == "scan"
		if not job.ready:
			if job.t > READY_WAIT:
				job.why = "not_ready"
				return -1
			return 0
		job.laser = ScanLaser.new()
		_host.add_child(job.laser)   # top_level: Eckpunkte in Weltkoordinaten
	job.beam += delta
	var fade := minf(job.beam, job.duration - job.beam) / LASER_FADE
	job.laser.set_intensity(clampf(fade, 0.0, 1.0))
	job.laser.update_beam(origin_of(job), feet, height, delta, clampf(job.beam / job.duration, 0.0, 1.0))
	return 1 if job.beam >= job.duration else 0


## Ursprung des Strahls: die Linse des Handscanners (CarOccupants.scan_point; ohne Scanner die Fensterhalterung).
func origin_of(job: Job) -> Vector3:
	var occ := _occupants()
	if occ != null and is_instance_valid(job.root):
		var at: Variant = occ.call("scan_point", job.root, job.seat)
		if at is Vector3 and (at as Vector3).is_finite():
			return at
	var e := _seat_eye(job)
	return e["eye"] if not e.is_empty() else job.root.global_position + Vector3.UP


## Scan beenden: Arm hinein, Scheibe hoch (scan_arm off), Laser weg, Ruhe für die Person. done = durchgelaufen.
func finish(job: Job, done: bool) -> void:
	if _jobs.get(job.vehicle) == job:
		_jobs.erase(job.vehicle)
	_arm(job, false)
	if job.laser != null and is_instance_valid(job.laser):
		job.laser.queue_free()
	job.laser = null
	stats["done" if done else "aborted"] += 1
	if not done:
		var key := "why_" + (job.why if job.why != "" else "caller")
		stats[key] = int(stats.get(key, 0)) + 1
	if job.target != null and is_instance_valid(job.target):
		_cool[job.target] = COOLDOWN if done else COOLDOWN * 0.3


## Alles beenden (Szenenwechsel, Aufrufer verlässt den Baum).
func clear() -> void:
	for job: Job in _jobs.values():
		finish(job, false)
	_jobs.clear()
	_cool.clear()


## Läufe, deren Fahrzeug weg ist (Knoten freigegeben): beenden. Liefert die beendeten Jobs (der Aufrufer räumt seine Felder).
func prune() -> Array:
	var gone: Array = []
	for job: Job in _jobs.values():
		if job.root == null or not is_instance_valid(job.root) or not job.root.is_inside_tree():
			gone.append(job)
	for job: Job in gone:
		finish(job, false)
	return gone


func _arm(job: Job, on: bool) -> void:
	var occ := _occupants()
	if occ == null or job.root == null or not is_instance_valid(job.root):
		return
	var aim := Vector3.ZERO
	if on and job.target != null and is_instance_valid(job.target):
		var height_v: Variant = job.target.get("body_height")
		aim = (job.target as Node3D).global_position + Vector3.UP * (float(height_v) if height_v != null else 1.8) * 0.6
	occ.call("scan_arm", job.root, job.seat, aim, on)


## Auge des scannenden Beamten: Rig-Kopf, sonst virtual_eyes. {} ohne Kabine.
func _seat_eye(job: Job) -> Dictionary:
	var list := Vision.window_viewers_of(job.vehicle)
	if list.is_empty():
		list = Vision.window_viewers_of(job.root)
	for entry: Dictionary in list:
		if int(entry.get("seat", -1)) == job.seat:
			var eye := Vision.window_eye(entry)
			if eye.is_finite():
				return {"seat": job.seat, "eye": eye, "dir": Vision.window_dir(entry), "entry": entry}
	var occ := _occupants()
	if occ == null or not is_instance_valid(job.root):
		return {}
	var virt: Variant = occ.call("virtual_eyes", job.root, job.seat + 1)
	if virt is Array:
		for e: Dictionary in virt:
			if int(e.get("seat", -1)) == job.seat:
				return {"seat": job.seat, "eye": e["eye"], "dir": e["dir"], "entry": {"root": e.get("root", job.root),
					"seat": job.seat}}
	return {}


func _occupants() -> Script:
	if not _occ_tried:
		_occ_tried = true
		if ResourceLoader.exists(OCCUPANTS_PATH):
			var script: Variant = load(OCCUPANTS_PATH)
			if script is Script:
				_occ = script
	return _occ
