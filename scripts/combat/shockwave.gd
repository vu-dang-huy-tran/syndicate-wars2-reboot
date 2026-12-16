extends Node
## shockwave.gd – Die Druckwelle der Atombombe als WANDERNDE FRONT (Wunsch 2026-10-07: „die Druckwelle soll sich
## ausbreiten und alle Objekte wegdrücken/wegschleudern“). Vorher wirkte die Bombe nur im Sprengradius (16 m): alles
## darin starb, loser Müll im Ring bis 29 m flog – und die sichtbaren Druckringe liefen darüber hinaus, ohne etwas zu
## bewegen.
## JETZT läuft die Front mit dem sichtbaren Bodenring (Fx.ring: Quad, ease-out) bis REACH_FACTOR × Sprengradius
## (72 m) und stößt jedes Ding, SOBALD sie es erreicht: Personen (auch Agenten und Gefolge – wer die Bombe wirft,
## steht nicht außer Reichweite), Wagen, Flugwagen in der Luft, Drohnen und losen Müll. Stoßrichtung = vom Einschlag
## weg, Tempo fällt nach außen ab. Alles läuft über dieselben Hebel wie die Repulsor Rifle (combat._shove_walker,
## _shove_car, drones.shove, props.shove_loose) – und damit über shove_collisions.gd: Was weggeschleudert wird und auf
## andere prallt, verletzt sie stark, und der Werfer trägt die Schuld.
## Innerhalb des Sprengradius sind die Menschen schon tot (combat._blast); dort schleudert die Welle nur noch, was
## übrig ist (Wagen, Müll). Jenseits davon schirmt ein Gebäude auf der Geraden die Welle ab (Strahl auf
## LAYER_BUILDINGS), wer hinter einer Hausecke steht, bleibt stehen.
## Eine Momentaufnahme beim Zünden (wer in 72 m steht, mit seiner Ankunftszeit) statt einer Suche je Bild: Die
## Front arbeitet danach nur noch eine sortierte Liste ab, höchstens MAX_PER_TICK Stöße je Physikbild.

const Config = preload("res://scripts/config.gd")

const REACH_FACTOR := 4.5     # Reichweite in Sprengradien (16 m -> 72 m)
const DURATION := 2.2         # Sekunden bis zum Rand; die Front läuft wie Fx.ring (Quad, ease-out)
const NEAR_SPEED := 34.0      # m/s, mit dem eine Person am Rand des Feuerballs weggestoßen wird (rund 40 m Flug)
const FAR_SPEED := 4.0        # m/s am äußersten Rand
const CAR_FACTOR := 0.9       # Wagen gleiten (SHOVE_FRICTION 5 m/s²): 30 m/s sind knapp 90 m Rutschbahn, bis zum Gebäude
const AIR_FACTOR := 0.65      # Flugwagen und Drohnen in der Luft
const TRASH_FACTOR := 0.95
const MAX_LOOSE := 160        # so viele lose Stücke höchstens (die nächsten zuerst) – hunderte Jolt-Körper auf einmal hängen
const MAX_PER_TICK := 40
const PROP_STAGE := 2.4       # Standobjekte (Laternen, Schilder, Bänke) bekommen eine zweite, schwächere Explosion bis 2,4 × Radius
const PROP_AMOUNT := 0.35     # ... mit diesem Anteil des Bombenschadens
const GORE_REACH := 2.6       # Leichen, Gliedmaßen und Waffen am Boden fliegen bis 2,6 × Radius mit (gore.blast)

var _combat
var _waves: Array[Dictionary] = []


func setup(combat) -> void:
	_combat = combat


## Zeit, zu der die Front den Abstand distance erreicht (Umkehrung von r(t) = reach × (1 − (1 − t/T)²)).
static func arrival(distance: float, reach: float) -> float:
	return DURATION * (1.0 - sqrt(maxf(1.0 - distance / maxf(reach, 0.01), 0.0)))


## Bombe bei pos mit Sprengradius radius und Schaden damage; agent ist der Werfer (trägt die Schuld, darf null sein).
func start(pos: Vector3, radius: float, damage: float, agent) -> void:
	var reach := radius * REACH_FACTOR
	var events: Array[Dictionary] = []
	for walker in _combat._targets(true):
		var at: Vector3 = walker.global_position
		var d := at.distance_to(pos)
		if d <= reach:
			events.append({"t": arrival(d, reach), "kind": "walker", "ref": walker})
	var traffic = _combat._traffic
	if traffic != null:
		for car in traffic.cars:
			if not is_instance_valid(car.node):
				continue
			var d: float = car.node.global_position.distance_to(pos)
			if d <= reach:
				events.append({"t": arrival(d, reach), "kind": "car", "ref": car})
	var drones = _combat.drones
	if drones != null:
		for drone in drones.drones:
			if not drones.alive(drone):
				continue
			var d: float = drones.aim_point(drone).distance_to(pos)
			if d <= reach:
				events.append({"t": arrival(d, reach), "kind": "drone", "ref": drone})
	var props = _combat.destruction.props if _combat.destruction != null else null
	if props != null and props.has_method("loose_in_ring"):
		for entry: Dictionary in props.loose_in_ring(pos, reach, MAX_LOOSE):
			events.append({"t": arrival(float(entry["distance"]), reach), "kind": "trash", "ref": entry["prop"]})
	# Einmalige Stufen: die Welle drückt Standobjekte um und weckt Leichen
	events.append({"t": arrival(radius * 1.8, reach), "kind": "gore", "reach": radius * GORE_REACH, "strength": damage * 0.5})
	if props != null:
		events.append({"t": arrival(radius * 1.8, reach), "kind": "props", "reach": radius * PROP_STAGE, "amount": damage * PROP_AMOUNT})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	_waves.append({"pos": pos, "radius": radius, "reach": reach, "damage": damage, "agent": agent,
		"events": events, "time": 0.0, "next": 0})


func _physics_process(delta: float) -> void:
	for wave in _waves.duplicate():
		wave["time"] = float(wave["time"]) + delta
		var events: Array = wave["events"]
		var done := 0
		while int(wave["next"]) < events.size() and done < MAX_PER_TICK:
			var ev: Dictionary = events[int(wave["next"])]
			if float(ev["t"]) > float(wave["time"]):
				break
			wave["next"] = int(wave["next"]) + 1
			done += 1
			_apply(wave, ev)
		if int(wave["next"]) >= events.size():
			_waves.erase(wave)


func _apply(wave: Dictionary, ev: Dictionary) -> void:
	var pos: Vector3 = wave["pos"]
	var kind: String = ev["kind"]
	var agent = wave["agent"] if is_instance_valid(wave["agent"]) else null
	if kind == "gore":
		if _combat.gore != null:
			_combat.gore.blast(pos, float(ev["reach"]), float(ev["strength"]), true)
		return
	if kind == "props":
		_combat.destruction.props.explosion(pos, float(ev["reach"]), float(ev["amount"]), false, true)
		return
	var ref = ev["ref"]
	var at := _where(kind, ref)
	if at == Vector3.INF:
		return
	# Unter einer Schutzkuppel (domes.gd) kommt die Welle nicht an, wenn der Einschlag außerhalb liegt
	if _combat.domes != null and _combat.domes.shielded(at, pos):
		return
	var distance := at.distance_to(pos)
	var radius: float = wave["radius"]
	var reach: float = wave["reach"]
	# Hinter einem Gebäude kommt die Welle nicht an (im Feuerball selbst zählt keine Deckung, dort ist ohnehin alles tot)
	if distance > radius and _covered(pos, at):
		return
	var out := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	out = out.normalized() if out.length_squared() > 0.01 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var speed := FAR_SPEED + (NEAR_SPEED - FAR_SPEED) * pow(clampf(1.0 - distance / reach, 0.0, 1.0), 1.2)
	match kind:
		"walker":
			# Ohne "disarm" (Wunsch 2026-10-19: „Atombombe soll nicht mehr entwaffnen“): Wer fliegt, behält die gezogene Waffe
			_combat._shove_walker(ref, out, {"speed": speed, "up": 4.0 + 0.1 * speed}, agent)
		"car":
			_combat._shove_car(ref, out, {"car": speed * CAR_FACTOR, "air": speed * AIR_FACTOR}, agent)
		"drone":
			if _combat.drones.shove(ref, out, speed * AIR_FACTOR, agent):
				_combat.shoves.track("drone", ref, agent)
		"trash":
			var props = _combat.destruction.props
			if props.shove_loose(ref, out, speed * TRASH_FACTOR, 4.0 + 0.12 * speed):
				_combat.shoves.track("trash", ref, agent)


## Wo steht das Ding jetzt (es kann sich seit der Momentaufnahme bewegt haben oder weg sein)? Vector3.INF = weg.
func _where(kind: String, ref) -> Vector3:
	match kind:
		"walker":
			if is_instance_valid(ref) and not ref.is_dead:
				var p: Vector3 = ref.global_position
				return p
		"car":
			if is_instance_valid(ref) and is_instance_valid(ref.node):
				var p: Vector3 = ref.node.global_position
				return p
		"drone":
			if _combat.drones.alive(ref):
				return _combat.drones.aim_point(ref)
		"trash":
			var body = ref.body
			if body != null and is_instance_valid(body) and not ref.destroyed:
				var p: Vector3 = body.global_position
				return p
	return Vector3.INF


func _covered(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.5, to + Vector3.UP * 0.8, Config.LAYER_BUILDINGS)
	return not _combat.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
