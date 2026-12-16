extends Node
## follow_orders.gd – Verfolgen: Ein Linksklick auf eine Person schickt die Auswahl hinterher, und zwar
## DAUERHAFT. Die Agenten bleiben an ihr dran, bis ein anderer Befehl kommt, das Ziel stirbt, in einem
## Fahrzeug verschwindet oder zu weit weg ist.
##
## Warum ein eigener Auftrag und kein Marschbefehl: Ein Laufziel ist ein Punkt, und der ist veraltet, sobald
## der Verfolgte zwei Schritte geht. Hier wird das Ziel im Takt nachgeführt – aber eben nur im Takt und nur
## für Agenten mit Auftrag, nicht in jedem Bild für den ganzen Trupp.
##
## ABSTAND: Sie laufen nicht in den Verfolgten hinein, sondern bleiben KEEP Meter dahinter stehen. Läuft er
## weiter, gehen sie wieder los. Das ergibt von selbst das Bild, das man will – jemand, der beschattet wird.
##
## ABGEBROCHEN wird jeder Auftrag durch jeden anderen Klickbefehl: main.gd ruft cancel_for_selection(), bevor
## es einen Marsch-, Einsteige-, Aufheb- oder Aufzugbefehl ausführt. Sonst liefe ein Agent gleichzeitig zu
## einem Punkt UND hinter jemandem her, und die beiden Ziele überschrieben sich jeden Takt gegenseitig.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")

const TICK := 0.35           # so oft wird das Ziel nachgeführt
const KEEP := 2.4            # so nah bleiben die Verfolger dran
const RESUME := 3.4          # ab diesem Abstand gehen sie wieder los (Hysterese, sonst zuckeln sie)
const LOST := 80.0           # so weit weg gilt das Ziel als verloren
const FLOOR_TOLERANCE := 2.5 # Ziel auf einer anderen Etage: dorthin führt kein Weg (nur der Aufzug)
const SPREAD := 1.3          # seitlicher Abstand zwischen zwei Verfolgern


## Ein Agent, der jemandem folgt.
class Order:
	var agent
	var target: Node3D
	var moving := false   # läuft gerade (sonst steht er und wartet auf den nächsten Schritt des Ziels)
	var slot := 0         # Platz in der Reihe, damit zwei Verfolger nicht denselben Punkt ansteuern
	var slots := 1


var _squad
var _navigation
var _orders: Array[Order] = []
var _tick := 0.0


func _init() -> void:
	name = "FollowOrders"


func setup(squad, navigation) -> void:
	_squad = squad
	_navigation = navigation


## Klick auf eine Person: Die ganze Auswahl hängt sich an sie. Liefert true, wenn der Klick verbraucht ist.
## Eigene Agenten sind ausgenommen – wer sich selbst verfolgt, dreht sich im Kreis.
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls (verbs_world, Befehl FOLLOW/CLICK); null = Hülle für
## Altaufrufer, dann die Auswahl des lokalen Trupps wie bisher.
func follow(target, agents = null) -> bool:
	if target == null or not (target is Node3D) or not is_instance_valid(target):
		return false
	if target.get("is_dead") == null or target.is_dead:
		return false   # kein Walker, oder tot: Der bleibt liegen, dem folgt niemand
	var group: Array = []
	for agent in (_squad.selected_agents() if agents == null else agents):
		if agent == target or not agent.is_alive() or agent.in_vehicle != null:
			continue
		group.append(agent)
	if group.is_empty():
		return false
	for i in group.size():
		cancel(group[i])   # ein neues Ziel löst das alte ab
		# Verfolgen läuft im Renntempo: Das erste move_to kommt erst mit dem nächsten Takt (TICK) – bis dahin soll der Agent
		# kein Gehtempo vom letzten Klick behalten (Nutzerwunsch 2026-10-01, siehe agent.gd: Gehen oder Rennen)
		group[i].set_walking(false)
		var order := Order.new()
		order.agent = group[i]
		order.target = target
		order.slot = i
		order.slots = group.size()
		_orders.append(order)
	return true


## Jeder andere Befehl hebt das Verfolgen auf (verbs_world ruft cancel_for vor jedem Klickbefehl mit dessen Agenten).
## Hülle für Altaufrufer (Multiplayer Stufe 0, 2026-11-17): die Auswahl des lokalen Trupps.
func cancel_for_selection() -> void:
	cancel_for(_squad.selected_agents())


## Verfolgen dieser Agenten aufheben (Multiplayer Stufe 0, 2026-11-17: Agenten aus dem Befehl statt aus der Auswahl)
func cancel_for(agents: Array) -> void:
	for agent in agents:
		cancel(agent)


func cancel(agent) -> void:
	for order in _orders.duplicate():
		if order.agent == agent:
			_orders.erase(order)


## Verfolgt dieser Agent gerade jemanden? (Für die Anzeige.)
func target_of(agent) -> Node3D:
	for order in _orders:
		if order.agent == agent:
			return order.target
	return null


func _process(delta: float) -> void:
	if _orders.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	for order in _orders.duplicate():
		_update(order)


func _update(order: Order) -> void:
	var agent = order.agent
	var target := order.target
	if not is_instance_valid(agent) or not agent.is_alive() or agent.in_vehicle != null or agent.is_psycho():
		_orders.erase(order)   # Psycho (Psychogas): gehorcht nicht
		return
	# Ziel weg: gestorben, eingestiegen, vom Graviton-Strahl aus der Welt genommen oder zu weit fort
	if not is_instance_valid(target) or target.is_dead or bool(target.get("displaced")) \
			or target.global_position.distance_to(agent.global_position) > LOST:
		_orders.erase(order)
		return
	# Auf einer anderen Etage: Dorthin führt kein Laufweg, nur der Aufzug. Der Auftrag endet.
	if _band_gap(target.global_position, agent.global_position) > FLOOR_TOLERANCE:   # Hang zählt nicht
		_orders.erase(order)
		return
	var distance: float = agent.global_position.distance_to(target.global_position)
	if order.moving and distance <= KEEP:
		order.moving = false
		agent.move_to(agent.global_position)   # angekommen: stehen bleiben und warten
		return
	if not order.moving and distance < RESUME:
		return   # nah genug, das Ziel hat sich kaum bewegt
	order.moving = true
	agent.move_to(_navigation.closest_point(_spot_for(order)))


## Wohin dieser eine Verfolger läuft: neben das Ziel, quer zur eigenen Anmarschrichtung. Ohne den Versatz
## steuern vier Agenten denselben Punkt an, schieben sich gegenseitig weg und zappeln um den Verfolgten herum.
func _spot_for(order: Order) -> Vector3:
	var goal: Vector3 = order.target.global_position
	if order.slots <= 1:
		return goal
	var here: Vector3 = order.agent.global_position
	var approach := Vector3(goal.x - here.x, 0.0, goal.z - here.z)
	if approach.length_squared() < 0.01:
		approach = Vector3.FORWARD
	var side: Vector3 = approach.normalized().cross(Vector3.UP)
	return goal + side * ((float(order.slot) - (order.slots - 1) * 0.5) * SPREAD)


## Höhenabstand zweier Punkte für Höhenbänder ("dieselbe Etage?"): mit Gelände jeweils über dem Boden darunter
## gemessen (Terrain.ground_at – ein Hang ist keine andere Etage, eine Etage im Haus zählt ab dessen ebener Fläche),
## ohne Gelände genau der alte Unterschied der y-Werte.
static func _band_gap(a: Vector3, b: Vector3) -> float:
	if not Terrain.active:
		return absf(a.y - b.y)
	return absf((a.y - Terrain.ground_at(a.x, a.z)) - (b.y - Terrain.ground_at(b.x, b.z)))
