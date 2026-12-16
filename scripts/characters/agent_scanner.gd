extends Node
## agent_scanner.gd – Die Implantate der Agenten scannen von selbst: Wer nah genug an eine Figur oder ein Auto
## herangeht (Config.SCAN_AUTO_RANGE, mit HEAD-Modifikation weiter: agent.scan_range), erfasst das Ziel automatisch – sichtbar als blauer Laserfächer wie bei den
## Polizei-Kontrollen. Über größere Entfernungen scannt man weiter mit der Maus (target_info.gd), das bleibt
## unverändert und ist schneller. Je Agent läuft höchstens ein Scan gleichzeitig, damit weder das Bild noch die
## Rechenzeit vollläuft; gesucht wird nur unter den wachen Figuren und Autos.

const Config = preload("res://scripts/config.gd")
const ScanLaser = preload("res://scripts/effects/scan_laser.gd")

const TICK := 0.25          # so oft wird nach neuen Zielen gesucht
const FADE := 0.3           # Ein- und Ausblendzeit des Lasers
const CAR_HEIGHT := 1.3     # Höhe, über die die Scanlinie an einem Auto wandert
const DROP_FACTOR := 1.4    # so weit darf sich das Ziel entfernen, bevor der Scan abbricht


## Ein laufender Scan: Agent, Ziel (Figur oder Traffic.Car), Laser und Fortschritt.
class Scan:
	var agent: Node3D
	var target
	var node: Node3D
	var laser: Node3D
	var progress := 0.0
	var height := 1.8


var _squad
var _crowd
var _traffic
var _target_info
var _sfx
var _timer := 0.0
var _active: Array[Scan] = []


func setup(squad, crowd, traffic, target_info, sfx) -> void:
	name = "AgentScanner"
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_target_info = target_info
	_sfx = sfx


func _exit_tree() -> void:
	for scan in _active:
		if is_instance_valid(scan.laser):
			scan.laser.queue_free()
	_active.clear()


func _process(delta: float) -> void:
	if _target_info == null:
		return
	for i in range(_active.size() - 1, -1, -1):
		if not _advance(_active[i], delta):
			_finish(_active[i])
			_active.remove_at(i)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = TICK
	for agent in _squad.agents:
		if agent.is_alive() and not agent.is_down and not _busy(agent) and not _in_flight(agent):
			_start(agent)


## Sitzt der Agent in einem FLIEGENDEN Flugwagen? Dann scannt er nicht: Sein Körper steht unsichtbar auf der
## Straße 25 m unter dem Wagen, und der Laser käme von dort aus dem Boden. Im Bodenwagen bleibt es beim Alten.
func _in_flight(agent) -> bool:
	var car = agent.in_vehicle
	return car != null and _traffic != null and _traffic.is_airborne(car)


## Einen laufenden Scan weiterführen. false = beendet (fertig oder abgebrochen).
func _advance(scan: Scan, delta: float) -> bool:
	if not is_instance_valid(scan.node) or not is_instance_valid(scan.agent) or not scan.agent.is_alive():
		return false
	if scan.node.get("is_dead") == true:
		return false
	if _in_flight(scan.agent):
		return false   # abgehoben: Scan abbrechen (siehe _in_flight)
	var from: Vector3 = scan.agent.global_position
	var to: Vector3 = scan.node.global_position
	# HEAD (agent_mods.gd, bis 2026-10-12 EYES): Radius und Dauer je Agent – ohne Modifikation genau SCAN_AUTO_RANGE und SCAN_AUTO_TIME
	var scan_range: float = scan.agent.scan_range
	var scan_time: float = scan.agent.scan_time()
	if Vector2(from.x - to.x, from.z - to.z).length() > scan_range * DROP_FACTOR:
		return false
	scan.progress = minf(1.0, scan.progress + delta / scan_time)
	# Laser vom Visier des Agenten zum Ziel; am Anfang und Ende weich ein-/ausblenden
	var fade: float = minf(scan.progress, 1.0 - scan.progress) * scan_time / FADE
	scan.laser.set_intensity(clampf(fade, 0.0, 1.0))
	var direction := (to - from)
	direction.y = 0.0
	var emitter := from + Vector3.UP * Config.AGENT_HEIGHT * 0.88 + direction.normalized() * 0.3
	scan.laser.update_beam(emitter, to, scan.height, delta, scan.progress)
	# Dieselbe Zielanzeige wie beim Überfahren mit der Maus, solange die Maus auf nichts zeigt
	_target_info.set_auto_scan(scan.target, scan.progress)
	if scan.progress >= 1.0:
		_target_info.mark_scanned(scan.target)
		return false
	return true


func _finish(scan: Scan) -> void:
	if is_instance_valid(scan.laser):
		scan.laser.queue_free()
	_target_info.release_auto_scan(scan.target)


func _busy(agent: Node3D) -> bool:
	for scan in _active:
		if scan.agent == agent:
			return true
	return false


## Nächstes noch unbekanntes Ziel in Reichweite dieses Agenten suchen und den Scan beginnen.
func _start(agent: Node3D) -> void:
	var at: Vector3 = agent.global_position
	var best = null
	var best_node: Node3D = null
	var best_height := 1.8
	var best_distance: float = agent.scan_range   # HEAD (agent_mods.gd): bessere Augen erfassen von weiter her
	for person: Node3D in _crowd.awake:
		# displaced: unsichtbar (Graviton-Strahl, Punk im geklauten Wagen) – ein Laser auf leere Luft
		if not is_instance_valid(person) or person.is_dead or person.displaced or _claimed(person):
			continue
		var distance := Vector2(at.x - person.global_position.x, at.z - person.global_position.z).length()
		if distance < best_distance and not _target_info.is_scanned(person):
			best_distance = distance
			best = person
			best_node = person
			best_height = person.body_height
	for car in _traffic.awake:
		if not is_instance_valid(car.node) or _claimed(car.node):
			continue
		# Fliegende Flugwagen nicht: Gemessen wird waagerecht, der Fächer ginge 25 m senkrecht nach oben.
		# car.flyer zuerst – die Abfrage an traffic kostet dann nur bei den paar Flugwagen etwas.
		if car.flyer and _traffic.is_airborne(car):
			continue
		var distance := Vector2(at.x - car.node.global_position.x, at.z - car.node.global_position.z).length()
		if distance < best_distance and not _target_info.is_scanned(car):
			best_distance = distance
			best = car
			best_node = car.node
			best_height = CAR_HEIGHT
	if best == null:
		return
	var scan := Scan.new()
	scan.agent = agent
	scan.target = best
	scan.node = best_node
	scan.height = best_height
	scan.laser = ScanLaser.new()
	add_child(scan.laser)
	_active.append(scan)
	# leiser als der Maus-Scan: das Implantat arbeitet nebenbei
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_TARGET_SCAN_PATH, best_node.global_position, 0.05, Config.SFX_TARGET_SCAN_DB - 5.0)


## Wird dieses Ziel schon von einem anderen Agenten gescannt?
func _claimed(node: Node3D) -> bool:
	for scan in _active:
		if scan.node == node:
			return true
	return false
