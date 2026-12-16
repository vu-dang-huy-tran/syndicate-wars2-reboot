extends Node3D
## garbage_truck.gd – Die Müllabfuhr. Dienstfahrzeuge, die im normalen Verkehr mitfahren, Schauplätze
## ansteuern und dort Leichen, liegende Waffen, Trümmer, Wracks und Blutspuren aus mittlerer Entfernung
## wegbeamen.
##
## WARUM ES SIE GIBT: Seit Leichen, Blut und Trümmer dauerhaft liegen bleiben (Config.CORPSE_LIMIT,
## Props.PIECE_LIFETIME, Marks.BLOOD_LIFETIME = INF) räumt die Zeit nichts mehr weg. Das ist so gewollt –
## ein Gefecht soll Spuren hinterlassen – aber irgendwer muss die Stadt wieder sauber bekommen. Das hier ist
## der einzige Weg, auf dem Dreck wieder aus der Welt verschwindet.
##
## SIE FAHREN ECHT. Kein Kulissenwagen: Jeder Müllwagen ist ein Traffic.Car wie jedes andere, hält an
## Kreuzungen, wartet auf Fußgänger und steht im Stau. Die Fahrt zum Einsatzort läuft über dieselbe Route
## wie beim Polizeiwagen (traffic.drive_to). Wer keinen Auftrag hat, fährt einfach mit.
##
## AUS MITTLERER DISTANZ: Der Strahl geht an, sobald der Dreck in BEAM_RANGE liegt. Ohne das käme der Wagen
## nie an eine Leiche heran, die auf dem Gehweg liegt – auf den Gehweg fährt er nicht.
##
## ZWEI ARTEN VON ARBEIT. Unterwegs säubert er alles, was zufällig in Reichweite gerät (das ist der Regelfall
## und kostet keine Fahrt), und für weiter entfernte Schauplätze nimmt er sich einen Auftrag und fährt hin.
##
## NICHT ANGETASTET werden die Waffenlager der Zentralen und Missionsgegenstände (Drop.kept(), siehe weapon_drops.clear_around) und
## alles, was nicht auf Straßenhöhe liegt: Eine Leiche im 5. Stock ist in der Draufsicht direkt neben dem
## Wagen, aber sie ist eben oben. Dafür sorgt das Höhenband BAND, das alle clear_*-Aufrufe mitbekommen.

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const TICK := 0.6              # so oft wird nach Arbeit gesehen (der Strahl selbst läuft in jedem Bild)
const SEARCH := 320.0          # so weit sucht ein Wagen nach einem Auftrag
const BEAM_RANGE := 14.0       # "mittlere Distanz": so weit reicht der Strahl
const BEAM_TIME := 1.6         # so lange steht der Strahl
const BEAM_FIRE := 0.5         # nach diesem Anteil von BEAM_TIME wird eingesammelt (davor baut er sich auf)
const CLEAN_RADIUS := 7.5      # was in diesem Umkreis um den Zielpunkt liegt, kommt mit
const BAND := 3.2              # Höhenband um den Zielpunkt (Etagen bleiben verschont)
const JOB_TIMEOUT := 100.0     # kommt er nicht hin, lässt er den Punkt liegen (Stau, gesperrte Straße)
const REST := 2.5              # Pause nach getaner Arbeit, bevor der nächste Auftrag kommt
const CLAIM := 20.0            # so nah darf kein zweiter Wagen denselben Schauplatz anfahren
const ARRIVE := 9.0            # so nah am Auftrag gilt er als erreicht, auch ohne Strahl
const RESPAWN := 30.0          # so lange dauert es, bis ein zerstörter Müllwagen ersetzt wird
const COLUMNS_MAX := 8         # so viele Lichtsäulen höchstens je Strahl (sonst ein Feuerwerk)
## So nah darf kein Agent an einem Schauplatz stehen, sonst lässt der Wagen ihn liegen. Zwei Gründe, und
## beide zählen: Erstens beamt niemand eine Ladung weg, während Leute daneben stehen. Zweitens würde die
## Müllabfuhr sonst genau die Waffe einsammeln, die der Spieler gerade abgelegt hat, um eine andere
## aufzuheben – und das wäre kein Stadtleben mehr, sondern Diebstahl.
const KEEP_CLEAR := 7.0

const BEAM_COLOR := Color(0.4, 1.0, 0.72)
## Der Kegel ist nur die HÜLLE des Strahls – ein blasser Trichter, der zeigt, was erfasst wird. Der helle
## Kern kommt von Fx.beam und steht immer zur Kamera. Ein einzelner satter Kegel sah aus wie eine Glasscheibe:
## harte Kante, gleichmäßig gefüllt, kein Licht. Darum blass (ALPHA) und schmaler als der Aufräumkreis.
const BEAM_FOOT := 2.1         # Radius der Hülle am Boden
const BEAM_TOP := 0.22         # Radius am Dach des Wagens
const BEAM_ALPHA := 0.13
## Breite des hellen Kerns (Fx.beam). Klein halten: Fx.beam setzt an beide Enden einen Leuchtpunkt vom
## SECHSFACHEN dieser Breite, und bei 0,2 war das eine 1,2 m große weiße Scheibe auf der Straße.
const BEAM_CORE := 0.1
const BEAM_ROOF := 1.7         # Höhe der Strahlöffnung über dem Wagenboden (knapp über dem Dach des SW-Nutzwagens, 1,46 m)
const DRUM_IDLE := 0.85        # Drehzahl der Trommel im Leerlauf (rad/s)
const DRUM_WORK := 3.2         # ... und während des Einsammelns
## Licht am Fußpunkt. Mit 3,5 bei 13 m Reichweite war die halbe Kreuzung taghell und vom Strahl selbst
## nichts mehr zu erkennen – er soll die Stelle beleuchten, an der er arbeitet, und nicht den Stadtteil.
const BEAM_LIGHT := 1.8
const BEAM_LIGHT_RANGE := 7.0


## Ein Müllwagen mit seinem aktuellen Auftrag.
class Truck:
	var car                        # Traffic.Car
	var job := Vector3.INF         # Schauplatz, den er anfährt (INF = kein Auftrag)
	var job_time := 0.0            # wie lange er schon unterwegs dorthin ist
	var beam: Node3D               # Halter des Strahls, nur während des Einsammelns
	var beam_cone: MeshInstance3D  # der Kegel selbst (wird in jedem Bild neu gestreckt)
	var beam_light: OmniLight3D    # Licht am Fußpunkt: Der Strahl hellt die Straße auf
	var drum: Node3D               # drehende Trommel auf der Pritsche (vehicle_builder, Knoten "Drum")
	var beam_at := Vector3.ZERO
	var beam_time := 0.0           # Restzeit des Strahls
	var fired := false             # in diesem Strahl schon eingesammelt?
	var rest := 0.0                # Pause nach dem Einsammeln


var trucks: Array[Truck] = []

var _traffic
var _crowd
var _weapon_drops
var _props
var _gore   # gore.gd (darf fehlen): Ragdolls einbacken und Teile-Körper freigeben, bevor die Leiche geht
var _squad
var _sfx
var _dirt: Array[Vector3] = []   # Schauplätze dieses Takts (einmal gebaut, von allen Wagen genutzt)
var _beam_material: StandardMaterial3D
var _beam_mesh: Mesh
var _tick := 0.0
var _respawn := 0.0
var _wanted := 0
## Multiplayer Stufe 3b (2026-11-18): Host – net_bus = EventHost (Haken je EINE Zeile `if net_bus != null:` in _start_beam/_end_beam);
## Mitspieler – net_puppet, ab GO set_puppet_mode(true): Modul DISABLED, Bild über net_beam/puppet_step (Dateiende)
var net_bus = null
var net_puppet := false
var _net_mode := false
var _net_fx: Node3D = null      # Mitspieler: Halter mit eigenem PROCESS_MODE_PAUSABLE für Fx (das Modul ist DISABLED)


func _init() -> void:
	name = "GarbageTrucks"


func setup(traffic, crowd, weapon_drops, props, squad, sfx, count: int, gore = null) -> void:
	_gore = gore
	_traffic = traffic
	_crowd = crowd
	_weapon_drops = weapon_drops
	_props = props
	_squad = squad
	_sfx = sfx
	_wanted = count
	for i in count:
		_add_truck()
	if count > 0:
		_prewarm_beam()


## RUCKLER (2026-11-15, Messlauf mit Stoppuhren je Funktion): Der erste Strahl einer Sitzung kostete 4–17 ms in EINEM Bild (im
## zerlegten Lauf 14,6 ms, davon 14,0 ms _build_beam: Kegel-Mesh, das additive Material und das Licht entstanden erst dort).
## Der Aufbau baut deshalb einen vollständigen Strahl 80 m unter der Stadt (wie Fx.prewarm) und gibt ihn gleich wieder frei –
## Mesh und Material bleiben für alle Strahlen. Dazu der Ton des Strahls (sound_effects.prefetch: das erste Abspielen lud die
## Datei sonst mitten im Bild). Am Strahl selbst ändert sich nichts.
func _prewarm_beam() -> void:
	if _sfx != null and _sfx.has_method("prefetch"):
		_sfx.prefetch([Config.SFX_BEAM])
	if not is_inside_tree():
		return
	var probe := Truck.new()
	_build_beam(probe)
	var under := Vector3(0.0, -80.0, 0.0)
	probe.beam_cone.global_transform = Transform3D(Basis.IDENTITY, under)
	probe.beam_light.global_position = under
	var holder := probe.beam
	var warm := holder.create_tween()
	warm.tween_interval(0.3)
	warm.tween_callback(holder.queue_free)


func _add_truck() -> bool:
	var car = _traffic.spawn_service("garbage")
	if car == null:
		return false
	var truck := Truck.new()
	truck.car = car
	truck.drum = car.node.get_node_or_null("Drum")
	trucks.append(truck)
	return true


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if _traffic == null:
		return
	# Der Strahl läuft in jedem Bild weiter, die Auftragssuche nur im Takt: Das Suchen geht über alle Leichen
	# und alle liegenden Waffen der Stadt, und das braucht niemand 60-mal in der Sekunde.
	for truck in trucks:
		# Die Trommel läuft immer – sie ist das Erkennungszeichen des Wagens, und ein stehender Zylinder
		# auf einer Pritsche sieht kaputt aus. Beim Einsammeln dreht sie schneller.
		if is_instance_valid(truck.drum):
			truck.drum.rotate_object_local(Vector3.UP,
				(DRUM_WORK if truck.beam_time > 0.0 else DRUM_IDLE) * delta)
		if truck.beam_time > 0.0:
			var bt := Probe.start()
			_advance_beam(truck, delta)
			Probe.lap("garbage_trucks", "beam", bt)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	var pt := Probe.start()
	_replace_lost()
	_collect_dirt()   # einmal für alle Wagen: die Liste geht über alle Leichen und Waffen der Stadt
	pt = Probe.lap("garbage_trucks", "collect(%d)" % _dirt.size(), pt)
	for truck in trucks.duplicate():
		_work(truck, TICK)
	Probe.lap("garbage_trucks", "work", pt)


## Zerstörte Müllwagen nachbestellen – sonst fährt nach einem Raketentreffer nie wieder einer.
func _replace_lost() -> void:
	for truck in trucks.duplicate():
		if not is_instance_valid(truck.car.node) or not _traffic.cars.has(truck.car):
			_end_beam(truck)
			trucks.erase(truck)
	if trucks.size() >= _wanted:
		_respawn = 0.0
		return
	_respawn += TICK
	if _respawn >= RESPAWN:
		_respawn = 0.0
		_add_truck()


func _work(truck: Truck, step: float) -> void:
	var car = truck.car
	# PANIK (traffic.scare): Der Fahrer flieht vor einer Schießerei. Er lässt alles liegen – der laufende Strahl
	# geht aus, der Auftrag fällt weg (_abandon gibt die Route frei, damit die Flucht über den nächsten
	# Abschnitt laufen kann), und solange die Panik läuft, gibt es weder Strahl noch neue Einsatzfahrt. Danach
	# nimmt er im nächsten Takt ganz normal wieder Arbeit an.
	if car.panic_time > 0.0:
		if truck.beam_time > 0.0:
			_end_beam(truck)
		_abandon(truck)
		return
	if truck.beam_time > 0.0:
		return
	# Fährt ein Agent den Wagen, gehört er dem Spieler: kein Auftrag, kein Strahl.
	if car.driver != null or not car.occupants.is_empty():
		_abandon(truck)
		return
	if truck.rest > 0.0:
		truck.rest -= step
		return

	# 1. Was zufällig in Reichweite liegt, wird sofort geholt – ganz gleich, ob es der Auftrag war.
	var here: Vector3 = car.node.global_position
	var near := _nearest_dirt(here, BEAM_RANGE, null)
	if near != Vector3.INF:
		_start_beam(truck, near)
		return

	# 2. Sonst: Auftrag prüfen oder einen neuen annehmen.
	if truck.job != Vector3.INF:
		truck.job_time += step
		var left := _flat(here, truck.job)
		if truck.job_time > JOB_TIMEOUT or (car.arrived and left > ARRIVE):
			_abandon(truck)   # er kommt nicht hin (Stau, Sackgasse) oder ist woanders stehen geblieben
			return
		if not _still_dirty(truck.job):
			_abandon(truck)   # jemand anders war schneller, oder der Dreck ist verschwunden
			return
		# Unterwegs bleibt er wach (ein ruhender Wagen fährt nur grob weiter und hält an keinem Ziel an),
		# und die Rundumleuchte läuft nach – beides zählt herunter, wenn der Auftrag endet.
		_traffic.wake_car(car, TICK + 1.0)
		_traffic.set_duty(car, TICK + 2.0)
		return
	var job := _nearest_dirt(here, SEARCH, truck)
	if job == Vector3.INF:
		return
	if not _send(truck, job):
		return
	truck.job = job
	truck.job_time = 0.0


func _abandon(truck: Truck) -> void:
	truck.job = Vector3.INF
	truck.job_time = 0.0
	if is_instance_valid(truck.car.node) and truck.car.routing and truck.car.driver == null:
		_traffic.clear_route(truck.car)   # zurück in den normalen Verkehr


## Einsatzfahrt: Route durchs Kreuzungsraster, Haltepunkt so nah am Schauplatz wie möglich. Genau der Weg,
## den auch ein gerufener Streifenwagen nimmt (police_response._send_car).
func _send(truck: Truck, goal_pos: Vector3) -> bool:
	var car = truck.car
	if car.parked:
		_traffic.set_parked(car, false)
	# Route ab der Kreuzung hinter der feststehenden Kurve (after_curve) – traffic.drive_to plant sie (Raster:
	# RoadRouter wie bisher, freie Karte: Spurgraph).
	if not _traffic.drive_to(car, goal_pos, true):
		return false
	_traffic.wake_car(car, 6.0)
	_traffic.set_duty(car, TICK + 2.0)   # Rundumleuchte an; _work hält sie nach, solange der Auftrag läuft
	return true


# ==============================================================================
#  DRECK FINDEN
# ==============================================================================

## Nächstgelegener Schauplatz innerhalb von reach. truck != null heißt: als Auftrag gesucht, dann werden
## Punkte übersprungen, die schon ein anderer Wagen anfährt.
func _nearest_dirt(from: Vector3, reach: float, truck) -> Vector3:
	var best := Vector3.INF
	var best_distance := reach
	var from_y := _rel_y(from)
	for at: Vector3 in _dirt:
		if absf(_rel_y(at) - from_y) > BAND * 2.0:
			continue   # Etage: von der Straße aus unerreichbar (am Hang zählt die Höhe über dem Boden)
		var distance := _flat(from, at)
		if distance >= best_distance:
			continue
		if truck != null and _claimed(at, truck):
			continue
		if _agent_near(at):
			continue   # da stehen Leute: Der Wagen fährt weiter und kommt später wieder
		best_distance = distance
		best = at
	return best


## Alles, wofür sich eine Fahrt lohnt: Gefallene, herrenlose Waffen und ausgebrannte Wracks. Blut, Trümmer
## und Einschusslöcher stehen bewusst NICHT in der Liste – die liegen ohnehin dort, wo auch der Rest liegt,
## und werden beim Einsammeln mitgenommen. Für eine einzelne Blutspur fährt niemand quer durch die Stadt.
func _collect_dirt() -> void:
	_dirt.clear()
	if _crowd != null:
		for person in _crowd.corpses:
			if is_instance_valid(person):
				_dirt.append(person.global_position)
	if _weapon_drops != null:
		for drop in _weapon_drops.drops:
			# kept(): Lager der Zentralen und Missionsgegenstände (Koffer, Waffen mit Tag) holt er nicht ab (clear_around) –
			# also auch nicht dafür hinfahren
			if not drop.kept() and is_instance_valid(drop.node):
				_dirt.append(drop.position)
	for wreck: Node3D in _traffic.wrecks:
		# Ohne "wreck_tween" hält ein Schwarzes Loch das Wrack gerade oder wirft es (destruction.seize_wreck)
		if is_instance_valid(wreck) and wreck.has_meta("wreck_tween"):
			_dirt.append(wreck.global_position)


## Steht einer meiner Agenten an dieser Stelle?
func _agent_near(at: Vector3) -> bool:
	if _squad == null:
		return false
	for agent in _squad.agents:
		if not agent.is_alive() or agent.in_vehicle != null:
			continue
		if absf(_rel_y(agent.global_position) - _rel_y(at)) > BAND:
			continue
		if _flat(agent.global_position, at) < KEEP_CLEAR:
			return true
	return false


## Liegt an diesem Punkt überhaupt noch etwas? (Der Auftrag kann veralten, während der Wagen anfährt.)
func _still_dirty(at: Vector3) -> bool:
	for other: Vector3 in _dirt:
		if absf(other.y - at.y) <= BAND and _flat(other, at) <= CLEAN_RADIUS:
			return true
	return false


func _claimed(at: Vector3, except_truck) -> bool:
	for other in trucks:
		if other == except_truck or other.job == Vector3.INF:
			continue
		if _flat(other.job, at) < CLAIM:
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Höhe über dem Gelände (terrain.gd): Das Höhenband BAND trennt Etagen, nicht Hügel – eine Leiche 300 m weiter
## oben am Hang liegt trotzdem auf der Straße. Ohne Gelände einfach y (wie früher).
static func _rel_y(p: Vector3) -> float:
	return Terrain.above_ground(p) if Terrain.active else p.y


# ==============================================================================
#  DER STRAHL
# ==============================================================================

func _start_beam(truck: Truck, at: Vector3) -> void:
	truck.beam_at = at
	truck.beam_time = BEAM_TIME
	truck.fired = false
	truck.job = Vector3.INF
	truck.job_time = 0.0
	var car = truck.car
	_traffic.wake_car(car, BEAM_TIME + 1.0)
	_traffic.set_duty(car, BEAM_TIME + 2.0)
	_traffic.halt(car, BEAM_TIME)   # nur auf der Geraden möglich; klappt es nicht, beamt er im Rollen
	_build_beam(truck)
	_place_beam(truck)
	# Heller Kern und ein Ring am Boden. Beide laufen über ihre eigene Zeit aus und brauchen keine Pflege.
	Fx.beam(self, car.node.global_position + Vector3.UP * BEAM_ROOF, at, BEAM_COLOR, BEAM_CORE, BEAM_TIME)
	Fx.ring(self, at, 0.5, CLEAN_RADIUS * 0.5, BEAM_COLOR, BEAM_TIME, 0.22)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_BEAM, at, 0.0)
	if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): TRUCK_BEAM (Wagen-ID, Fußpunkt, Dauer)
		net_bus.call("truck_beam", int(car.net_id), at, BEAM_TIME)


func _advance_beam(truck: Truck, delta: float) -> void:
	truck.beam_time -= delta
	if not is_instance_valid(truck.car.node):
		_end_beam(truck)
		return
	_place_beam(truck)
	if not truck.fired and truck.beam_time <= BEAM_TIME * (1.0 - BEAM_FIRE):
		truck.fired = true
		_collect(truck.beam_at)
	if truck.beam_time <= 0.0:
		_end_beam(truck)
		truck.rest = REST
		if truck.car.routing and truck.car.driver == null:
			_traffic.clear_route(truck.car)


## Der Strahl hängt am Wagen und steht auf dem Boden: Beides wird in jedem Bild neu gesetzt, weil der Wagen
## noch ausrollt. Er pulsiert leicht in der Breite – ein völlig starrer Kegel sieht aus wie ein Fehler.
func _place_beam(truck: Truck) -> void:
	var top: Vector3 = truck.car.node.global_position + Vector3.UP * BEAM_ROOF
	var foot: Vector3 = truck.beam_at
	var along := top - foot
	var length := along.length()
	if length < 0.2 or not is_instance_valid(truck.beam):
		return
	var up := along / length
	var helper := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(up).normalized()
	var z := x.cross(up).normalized()
	var pulse := 1.0 + 0.07 * sin(truck.beam_time * 14.0)
	var fade: float = clampf(truck.beam_time / (BEAM_TIME * 0.35), 0.0, 1.0)  # am Ende zieht er sich zusammen
	truck.beam_cone.global_transform = Transform3D(
		Basis(x * pulse * fade, up * length, z * pulse * fade), (top + foot) * 0.5)
	truck.beam_light.global_position = foot + Vector3.UP * 0.8
	truck.beam_light.light_energy = BEAM_LIGHT * fade


func _end_beam(truck: Truck) -> void:
	if net_bus != null and truck.beam_time > 0.0:   # Multiplayer Stufe 3b (2026-11-18): TRUCK_BEAM_END nur vorzeitig (Panik, Wagen weg)
		net_bus.call("truck_beam_end", int(truck.car.net_id), truck.beam_at)
	truck.beam_time = 0.0
	if is_instance_valid(truck.beam):
		truck.beam.queue_free()
	truck.beam = null
	truck.beam_cone = null
	truck.beam_light = null


## Der eigentliche Zweck des Wagens: Alles im Umkreis verschwindet. Für jedes größere Stück (Leiche, Waffe,
## Wrack) steigt eine Lichtsäule auf – sonst wären die Sachen einfach von einem Bild aufs nächste weg.
func _collect(at: Vector3) -> int:
	var lifted: Array[Vector3] = []
	if _crowd != null:
		lifted.append_array(_crowd.corpses_around(at, CLEAN_RADIUS, BAND))
	if _weapon_drops != null:
		lifted.append_array(_weapon_drops.loose_around(at, CLEAN_RADIUS, BAND))

	var total := 0
	if _gore != null:
		_gore.clear_around(at, CLEAN_RADIUS, BAND)  # VOR den Leichen: deren Teile hängen an ihnen
	if _crowd != null:
		total += _crowd.clear_corpses_around(at, CLEAN_RADIUS, BAND)
	if _weapon_drops != null:
		total += _weapon_drops.clear_around(at, CLEAN_RADIUS, BAND)
	if _props != null:
		total += _props.clear_pieces_around(at, CLEAN_RADIUS, BAND)
	total += Marks.clear_around(at, CLEAN_RADIUS, BAND)
	total += _clear_wrecks(at)

	for i in mini(lifted.size(), COLUMNS_MAX):
		Fx.column(self, lifted[i], 9.0, BEAM_COLOR, 0.16, 0.45)
	Fx.flash(self, at + Vector3.UP * 0.8, BEAM_COLOR, 2.5, 8.0, 0.35)
	return total


## Ausgebrannte Autos gehören der traffic (sie blockieren wie stehende Wagen) – abgemeldet werden müssen sie
## dort, sonst bremsen alle weiter vor einer Stelle, an der nichts mehr steht.
func _clear_wrecks(at: Vector3) -> int:
	var count := 0
	for wreck: Node3D in _traffic.wrecks.duplicate():
		if not is_instance_valid(wreck):
			_traffic.remove_wreck(wreck)
			continue
		if absf(wreck.global_position.y - at.y) > BAND or _flat(wreck.global_position, at) > CLEAN_RADIUS:
			continue
		if not wreck.has_meta("wreck_tween"):
			continue   # kreist gerade um ein Schwarzes Loch oder fliegt noch: nicht mitten in der Luft abholen
		Fx.column(self, wreck.global_position, 9.0, BEAM_COLOR, 0.22, 0.45)
		_traffic.remove_wreck(wreck)
		wreck.queue_free()
		count += 1
	return count


## Kegel von der Dachöffnung zum Boden, dazu ein Licht am Fußpunkt. Der Kegel bekommt ein eigenes Material,
## weil es das einzige im Spiel ist, das durchscheinend UND additiv ist: Der Strahl soll die Straße darunter
## aufhellen, nicht verdecken. Beide Teile stehen auf top_level und werden in Weltkoordinaten gesetzt –
## der Kegel ist in Y auf die Strahllänge gestreckt, ein Kind darin läge sonst meterweit daneben.
func _build_beam(truck: Truck) -> void:
	if _beam_mesh == null:
		_beam_mesh = MeshFactory.tapered_cylinder(BEAM_TOP, BEAM_FOOT, 1.0)
		_beam_material = StandardMaterial3D.new()
		_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam_material.disable_receive_shadows = true
		_beam_material.albedo_color = Color(BEAM_COLOR.r, BEAM_COLOR.g, BEAM_COLOR.b, BEAM_ALPHA)
	var holder := Node3D.new()
	holder.name = "GarbageBeam"
	add_child(holder)
	var cone := MeshInstance3D.new()
	cone.mesh = _beam_mesh
	cone.material_override = _beam_material
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.top_level = true
	holder.add_child(cone)
	var light := MeshFactory.omni_light(BEAM_COLOR, BEAM_LIGHT, BEAM_LIGHT_RANGE, Vector3.ZERO)
	light.top_level = true
	light.light_cull_mask = Config.SURFACE_LIGHT_MASK   # KELLER: nie durch die Erde in den Untergrund
	holder.add_child(light)
	truck.beam = holder
	truck.beam_cone = cone
	truck.beam_light = light


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): MÜLLSTRAHL ÜBER NETZ
# ==============================================================================
## Der Wagen selbst ist ein Car (Stufe 2, CAR-Eintrag). Über das Netz geht nur der Strahl: TRUCK_BEAM (Host _start_beam) und
## TRUCK_BEAM_END (Host _end_beam, nur vorzeitig). Mitspieler: set_puppet_mode(true) bei GO, net_beam/net_beam_end aus den Ereignissen,
## puppet_step je Bild: Trommel, Strahl, beim Feuerpunkt ÖRTLICHES Aufräumen nur lokaler Dinge (Ragdoll-Reste, Trümmer, Blut/Decals,
## Wrack-Knoten des Mitspielers). NIE crowd.clear_corpses_around (Leichen gehen per DESPAWN) und nie weapon_drops (Stufe 4).


## GO beim Mitspieler: Strahlen und Aufträge der lokalen Vor-GO-Logik weg
func set_puppet_mode(on: bool) -> void:
	_net_mode = on
	if not on:
		return
	_net_fx_node()
	for truck in trucks:
		_end_beam(truck)
		truck.job = Vector3.INF
		truck.job_time = 0.0
		truck.rest = 0.0


## TRUCK_BEAM: car = Car-Puppe (NetIds.find), at = Fußpunkt, time = Dauer (S8, auf 0,25 s gerundet)
func net_beam(car, at: Vector3, time: float) -> void:
	if car == null or not (car is Object) or not is_instance_valid(car.get("node")):
		return
	var truck := _net_truck(car, true)
	if truck.beam_time > 0.0 or truck.beam != null:
		_end_beam(truck)
	truck.beam_at = at
	truck.beam_time = BEAM_TIME if time <= 0.0 or absf(time - BEAM_TIME) <= 0.26 else time
	truck.fired = false
	_build_beam(truck)
	_place_beam(truck)
	var fx := _net_fx_node()
	var node: Node3D = car.node
	Fx.beam(fx, node.global_position + Vector3.UP * BEAM_ROOF, at, BEAM_COLOR, BEAM_CORE, truck.beam_time)
	Fx.ring(fx, at, 0.5, CLEAN_RADIUS * 0.5, BEAM_COLOR, truck.beam_time, 0.22)
	if _sfx != null:
		_sfx.play_file_at(Config.SFX_BEAM, at, 0.0)


## TRUCK_BEAM_END: vorzeitig aus (Panik, Wagen weg)
func net_beam_end(car) -> void:
	var truck := _net_truck(car, false)
	if truck != null:
		_end_beam(truck)


## Je Bild (FORMAT): Trommel und Strahl wie _process, ohne Auftragssuche und ohne Einsammel-Logik.
func puppet_step(delta: float) -> void:
	for truck in trucks.duplicate():
		if truck.car == null or not is_instance_valid(truck.car.node):
			_end_beam(truck)
			trucks.erase(truck)   # Car-Puppe weg (DESPAWN): Hülle vergessen
			continue
		if is_instance_valid(truck.drum):
			truck.drum.rotate_object_local(Vector3.UP, (DRUM_WORK if truck.beam_time > 0.0 else DRUM_IDLE) * delta)
		if truck.beam_time > 0.0:
			truck.beam_time -= delta
			_place_beam(truck)
			if not truck.fired and truck.beam_time <= BEAM_TIME * (1.0 - BEAM_FIRE):
				truck.fired = true
				_net_collect(truck.beam_at)
			if truck.beam_time <= 0.0:
				_end_beam(truck)


## Truck-Hülle zur Car-Puppe (Ersatzwagen des Hosts kommen als Car-SPAWN ohne Hülle)
func _net_truck(car, create: bool) -> Truck:
	if car == null:
		return null
	for truck in trucks:
		if truck.car == car:
			return truck
	if not create:
		return null
	var truck := Truck.new()
	truck.car = car
	var node: Node3D = car.node
	truck.drum = node.get_node_or_null("Drum")
	trucks.append(truck)
	return truck


## Örtliches Aufräumen beim Mitspieler: nur, was es NUR lokal gibt. Lichtsäulen über den Leichen des Ausschnitts (nur gelesen).
func _net_collect(at: Vector3) -> void:
	var lifted: Array[Vector3] = []
	if _crowd != null and _crowd.has_method("corpses_around"):
		lifted.append_array(_crowd.corpses_around(at, CLEAN_RADIUS, BAND))
	if _gore != null and _gore.has_method("clear_around"):
		_gore.clear_around(at, CLEAN_RADIUS, BAND)
	if _props != null and _props.has_method("clear_pieces_around"):
		_props.clear_pieces_around(at, CLEAN_RADIUS, BAND)
	Marks.clear_around(at, CLEAN_RADIUS, BAND)
	var fx := _net_fx_node()
	if _traffic != null:
		for wreck: Node3D in _traffic.wrecks.duplicate():
			if not is_instance_valid(wreck):
				continue
			if absf(wreck.global_position.y - at.y) > BAND or _flat(wreck.global_position, at) > CLEAN_RADIUS:
				continue
			if not wreck.has_meta("wreck_tween"):
				continue
			lifted.append(wreck.global_position)
			_traffic.remove_wreck(wreck)
			wreck.queue_free()
	for i in mini(lifted.size(), COLUMNS_MAX):
		Fx.column(fx, lifted[i], 9.0, BEAM_COLOR, 0.16, 0.45)
	Fx.flash(fx, at + Vector3.UP * 0.8, BEAM_COLOR, 2.5, 8.0, 0.35)


func _net_fx_node() -> Node3D:
	if _net_fx == null or not is_instance_valid(_net_fx):
		_net_fx = Node3D.new()
		_net_fx.name = "NetFx"
		_net_fx.process_mode = Node.PROCESS_MODE_PAUSABLE   # das Modul ist DISABLED; Tweens der Fx laufen hier
		add_child(_net_fx)
	return _net_fx
