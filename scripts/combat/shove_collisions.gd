extends Node
## shove_collisions.gd – AUFPRALL WEGGESTOSSENER DINGE (Repulsor Rifle; Nutzer 2026-10-07: „objekte die weggeschoben werden und auf
## andere treffen, verletzen denjenigen stark“). Der Stoß selbst verletzt niemanden – aber ein Ding, das mit Wucht weitergleitet,
## tut es beim Aufprall: Eine weggeschleuderte Person, ein weggestoßener Wagen, eine Drohne oder ein Flugwagen schlägt auf alles,
## was ihr im Weg steht, und der Getroffene bekommt den Schaden nach Tempo (speed * Faktor aus DAMAGE).
##
## WER MIT WEM:
##   Person  -> Person (Körper an Körper), Person -> Bodenwagen (leicht)
##   Bodenwagen -> Person (tödlich ab ~14 m/s), Bodenwagen -> Bodenwagen (traffic.shove_hit, dort entscheidet der Weg des Wagens)
##   Drohne / Flugwagen -> Drohne, Flugwagen (in der Luft; Bodenfiguren sind weit darunter)
##   Müll (Kiste, Tonne, Sack – lose Jolt-Körper aus props.gd) -> Person, Bodenwagen: Der Schaden wächst mit der Masse
##   (Sack 5,5 je m/s, Kiste 9, Tonne 10, schwere Stücke bis 24) – eine Kiste mit 12 m/s erschlägt einen Menschen.
## Gebäude und Wände verletzen nichts: Der Stoß endet dort (walker.move_and_slide, traffic._update_shoved, drones/sky_cars).
##
## WAS PASSIERT BEIM AUFPRALL: Das Opfer bekommt den Schaden (Personen: mit Wurf/Umfallen und Trefferart, Autos über combat._damage_car
## – Insassen bekommen ihren Anteil, Drohnen über drones.damage). Das stoßende Ding verliert Tempo (KEEP) – ein Wagen rammt durch eine
## Person fast ungebremst, eine Person bleibt an einem Wagen fast stehen – und nimmt bei harten Zielen (Drohne, Flugwagen) einen Teil
## selbst mit (RECOIL). Wagen, Drohnen und Flugwagen, die den Treffer überstehen, werden selbst weitergestoßen (PASS_ON, höchstens
## MAX_CHAIN Glieder): So räumt ein Wagen eine Parkreihe ab. Der Schütze gilt als Verursacher (Zeugen, Fahndung wie bei jedem Treffer).
##
## EXPLOSIONEN (Wunsch 2026-10-07: „bei einer explosion ist das gleiche, sachen die rumfliegen und treffen können töten“): Was die
## Druckwelle wegschleudert, ist dasselbe Geschoss – loser Müll (props._blast_loose) und ganze zerstörte Objekte, die mit der
## Explosion davonfliegen (props._fling, kind "piece": Laterne, Bank, Tonne ...). Beide melden sich über props.flight_hook bei on_flight
## an; verantwortlich ist, wer die Explosion ausgelöst hat (blame, gesetzt von combat._explode für die nächsten BLAME_MS).
## Splitter (props._burst_pieces) verletzen nicht: zu klein.
##
## ÖFFENTLICH: setup(combat), track(kind, ref, shooter, gen := 0, extra := {}) mit kind "walker" | "car" | "drone" | "flyer" |
## "trash" (ref = props.Prop mit Körper) | "piece" (ref = Knoten, extra = {"piece", "mass"}); blame_next(shooter), on_flight(kind, ref, extra).

const Fx = preload("res://scripts/combat/fx.gd")

const MIN_SPEED := 5.0       # langsamer ist es nur noch Rutschen, kein Aufprall
const BLAME_MS := 1500       # so lange nach einer Explosion gehen weggeschleuderte Teile auf das Konto ihres Auslösers
const MAX_CHAIN := 2         # so viele Glieder gibt der Stoß weiter (Wagen -> Wagen -> Wagen)
## So viele Physikbilder darf ein frisch gestoßenes Ding noch „zu langsam“ aussehen: Müll bekommt seinen Schwung als Impuls,
## den Jolt erst im nächsten Physikschritt umsetzt – im ersten Bild liest man noch Stillstand.
const GRACE_TICKS := 4
const PASS_ON := 0.5         # Anteil des Tempos, den ein getroffener Wagen/eine Drohne mitnimmt
const RECOIL := 0.35         # Anteil des Schadens, den ein Stoßender aus der Luft selbst abbekommt (Drohne, Flugwagen)
const SOUND_HARD := "res://audio/sfx/combat/lampost_blown.wav"   # Blech auf Blech
const SOUND_SOFT := "res://audio/sfx/weapon_drop.wav"             # dumpfer Schlag

## Schaden je m/s Aufprallgeschwindigkeit. Schlüssel: Ding>Opfer. Ein Mensch hat rund 100 Leben, ein Wagen 120, eine Drohne 45.
const DAMAGE := {
	"walker>walker": 6.0,   # 11 m/s Aufprall: 66 – schwer verletzt, umgeworfen
	"walker>car": 2.0,      # eine Person gegen Blech: eine Beule
	"car>walker": 11.0,     # 11 m/s Aufprall: 120 – das überlebt niemand
	"car>car": 7.0,         # 14 m/s: 98 von 120 – fast ein Totalschaden
	"drone>drone": 10.0,    # 12 m/s: 120 von 150 – fast abgeschossen (dazu der Rückstoß)
	"drone>flyer": 8.0,
	"flyer>flyer": 9.0,     # 12 m/s: 108 von 120
	"flyer>drone": 10.0,
}
## Wie viel Tempo das stoßende Ding nach dem Aufprall behält
const KEEP := {
	"trash>walker": 0.4,
	"trash>car": 0.3,
	"walker>walker": 0.5,
	"walker>car": 0.15,
	"car>walker": 0.85,
	"drone>drone": 0.25,
	"drone>flyer": 0.25,
	"flyer>flyer": 0.25,
	"flyer>drone": 0.25,
}
## Berührungsradius im Raum (Mitte zu Mitte) für Luftdinge: Drohne 1,8 m, Flugwagen 2,6 m
const AIR_RADIUS := {"drone": 1.8, "flyer": 2.6}
const BODY_RADIUS := 0.45   # Körperhalbmaß einer Person
## Müll und Trümmer: Schaden je m/s = TRASH_BASE + Masse (kg) * TRASH_PER_KG (Menschen), TRASH_CAR_* (Wagen)
const TRASH_BASE := 4.0
const TRASH_PER_KG := 0.5
const TRASH_CAR_BASE := 1.5
const TRASH_CAR_PER_KG := 0.15
const TRASH_MASS_MAX := 40.0
const TRASH_SLACK := 0.35   # Zugabe zum Berührungsradius: eine überschlagende Kiste streift mehr, als ihr Mittelpunkt sagt

## Wer die Explosion ausgelöst hat, die gerade (BLAME_MS lang) Müll und Trümmer wegschleudert – gesetzt von combat._explode
var blame = null
var _blame_until := 0
var _combat
var _persons: Array = []              # alle Ziele dieses Physikbildes (einmal gebaut, von allen Dingen genutzt)
var _things: Array[Dictionary] = []   # {"kind", "ref", "shooter", "gen", "hit" (Array bereits getroffener Opfer)}


func _init() -> void:
	name = "ShoveCollisions"
	set_physics_process(false)   # läuft nur, solange etwas Weggestoßenes unterwegs ist


func setup(combat) -> void:
	_combat = combat
	if combat._traffic != null:
		combat._traffic.shove_hit = _car_rams_car


## combat._explode: Wer diese Explosion ausgelöst hat (null = niemand), für die Teile, die sie gleich wegschleudert.
func blame_next(shooter) -> void:
	blame = shooter
	_blame_until = Time.get_ticks_msec() + BLAME_MS


## props.flight_hook: Müll oder Trümmer fliegt mit einer Explosion davon.
func on_flight(kind: String, ref, extra: Dictionary) -> void:
	if _combat.net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): beim Mitspieler fliegt nur das Bild, Aufprall-Schaden rechnet der Host
	var shooter = null
	if Time.get_ticks_msec() < _blame_until and blame != null and is_instance_valid(blame):
		shooter = blame
	track(kind, ref, shooter, 0, extra)


## Ein weggestoßenes Ding auf Aufprall überwachen. gen = wievieltes Glied der Kette (0 = vom Schuss selbst gestoßen).
func track(kind: String, ref, shooter, gen := 0, extra := {}) -> void:
	for t: Dictionary in _things:
		if t["ref"] == ref:
			t["shooter"] = shooter
			t["gen"] = gen
			t["hit"] = _fresh_hits(ref, shooter)
			t["grace"] = GRACE_TICKS
			t.merge(extra, true)
			return
	var thing := {"kind": kind, "pair": "trash" if kind == "piece" else kind, "ref": ref, "shooter": shooter, "gen": gen,
		"hit": _fresh_hits(ref, shooter), "grace": GRACE_TICKS}
	thing.merge(extra, true)
	_things.append(thing)
	set_physics_process(true)


## Wer nicht getroffen werden kann: das Ding selbst und der Schütze (er steht hinter ihm).
static func _fresh_hits(ref, shooter) -> Array:
	var hits: Array = [ref]
	if shooter != null:
		hits.append(shooter)
	return hits


func _physics_process(_delta: float) -> void:
	_persons = _combat._targets(true)   # einmal je Bild für alle Dinge (eine Explosion schleudert gern dutzende Stücke)
	for i in range(_things.size() - 1, -1, -1):
		if i >= _things.size():
			continue   # ein Treffer hat die Liste verändert
		var t: Dictionary = _things[i]
		var motion := _motion(t)
		if motion.is_empty():
			_things.remove_at(i)
			continue
		if (motion["vel"] as Vector3).length() < MIN_SPEED:
			if int(t["grace"]) > 0:
				t["grace"] = int(t["grace"]) - 1
			else:
				_things.remove_at(i)
			continue
		t["grace"] = 0
		if motion.has("mass"):
			t["mass"] = motion["mass"]
			t["radius"] = motion["radius"]
		_scan(t, motion["pos"], motion["vel"])
	if _things.is_empty():
		set_physics_process(false)


## Mitte und Schub eines überwachten Dings; {} = nicht mehr unterwegs (liegt, ist weg, ist stehen geblieben).
func _motion(t: Dictionary) -> Dictionary:
	var ref = t["ref"]
	var traffic = _combat._traffic
	match String(t["kind"]):
		"walker":
			if not is_instance_valid(ref) or ref.is_dead or ref.is_down or ref.in_vehicle != null or ref.displaced:
				return {}
			return {"pos": ref.global_position + Vector3.UP * 0.9, "vel": ref.shove_velocity()}
		"car":
			var slide: Dictionary = traffic.shove_motion(ref)
			if slide.is_empty() or not is_instance_valid(ref.node):
				return {}
			return {"pos": ref.node.global_position + Vector3.UP * 0.7, "vel": slide["vel"]}
		"drone":
			var drones = _combat.drones
			if drones == null or not drones.alive(ref):
				return {}
			return {"pos": ref.node.global_position, "vel": drones.shove_velocity(ref)}
		"flyer":
			if traffic.sky == null or ref.crashing or not traffic.cars.has(ref) or not is_instance_valid(ref.node):
				return {}
			return {"pos": ref.node.global_position + Vector3.UP * 0.55, "vel": traffic.sky.shove_velocity(ref)}
		"trash":
			var props = _props()
			return props.loose_motion(ref) if props != null else {}
		"piece":
			var piece: Dictionary = t["piece"]
			if not is_instance_valid(ref) or not bool(piece.get("flying", false)):
				return {}
			return {"pos": (ref as Node3D).global_position, "vel": piece["velocity"], "radius": 0.4, "mass": float(t.get("mass", 10.0))}
	return {}


## Die Müll-Verwaltung (props.gd) – über destruction; null, wenn es sie nicht gibt (Testkopie).
func _props():
	var destruction = _combat.destruction
	if destruction == null or destruction.props == null or not destruction.props.has_method("loose_motion"):
		return null
	return destruction.props


## Alle möglichen Opfer dieses Dings auf Berührung prüfen (nur für Dinge, die schnell genug sind – siehe _physics_process).
func _scan(t: Dictionary, pos: Vector3, vel: Vector3) -> void:
	var speed := vel.length()
	var dir := vel / speed
	var kind := String(t["kind"])
	var hits: Array = t["hit"]
	var traffic = _combat._traffic
	if kind == "trash" or kind == "piece":
		var reach := float(t.get("radius", 0.4)) + BODY_RADIUS + TRASH_SLACK   # taumelnde Stücke weichen seitlich ab
		for person in _persons:
			if person in hits or person.is_down:
				continue
			var feet: Vector3 = person.global_position
			var tall := float(person.body_height) if person.get("body_height") != null else 1.8
			if Vector2(feet.x - pos.x, feet.z - pos.z).length() > reach or pos.y < feet.y - 0.3 or pos.y > feet.y + tall + 0.2:
				continue
			_strike_walker(t, person, dir, speed)
		for car in traffic.awake:
			if car in hits or car.flyer or not is_instance_valid(car.node):
				continue
			if _car_touches(car, pos, float(t.get("radius", 0.4))):
				_strike_car(t, car, pos, dir, speed)
		return
	if kind == "walker" or kind == "car":
		for person in _persons:
			if person in hits or person.is_down:
				continue
			var feet: Vector3 = person.global_position
			if kind == "walker":
				var flat := Vector2(feet.x - pos.x, feet.z - pos.z).length()
				if flat > BODY_RADIUS * 2.0 or absf(feet.y + 0.9 - pos.y) > 1.5:
					continue
			elif not _car_touches(t["ref"], feet, 0.4):
				continue
			_strike_walker(t, person, dir, speed)
		if kind == "walker":
			for car in traffic.awake:
				if car in hits or car.flyer or not is_instance_valid(car.node):
					continue
				if not _car_touches(car, pos - Vector3.UP * 0.9, BODY_RADIUS):
					continue
				_strike_car(t, car, pos, dir, speed)
		return
	# Luft: Drohnen und Flugwagen untereinander
	var own: float = AIR_RADIUS[kind]
	var drones = _combat.drones
	if drones != null:
		for d in drones.drones:
			if d in hits or d.asleep or not drones.alive(d):
				continue
			if d.node.global_position.distance_to(pos) < own + float(AIR_RADIUS["drone"]):
				_strike_drone(t, d, d.node.global_position, dir, speed)
	if traffic.sky != null:
		for car in traffic.sky.flyers:
			if car in hits or car.crashing or not traffic.is_airborne(car) or not is_instance_valid(car.node):
				continue
			var mid: Vector3 = car.node.global_position + Vector3.UP * 0.55
			if mid.distance_to(pos) < own + float(AIR_RADIUS["flyer"]):
				_strike_flyer(t, car, mid, dir, speed)


## Liegt der Punkt (Fußpunkt einer Person) im Grundriss des Wagens plus Rand? Im Wagenraum gerechnet, die Drehung des
## Rutschenden zählt mit.
static func _car_touches(car, point: Vector3, margin: float) -> bool:
	if car == null or not is_instance_valid(car.node):
		return false
	var local: Vector3 = car.node.global_transform.affine_inverse() * point
	return absf(local.x) < float(car.half_width) + margin and absf(local.z) < float(car.half_length) + margin \
		and local.y > -0.6 and local.y < 2.2


# ==============================================================================
#  AUFPRALL
# ==============================================================================

func _shooter(t: Dictionary):
	var shooter = t.get("shooter")
	return shooter if shooter != null and is_instance_valid(shooter) else null


## Person getroffen (von einer Person oder einem Wagen): Schaden mit Wurf, Trefferart „car“ bzw. „blast“.
func _strike_walker(t: Dictionary, victim, dir: Vector3, speed: float) -> void:
	(t["hit"] as Array).append(victim)
	var pair := "%s>walker" % t["pair"]
	var damage := speed * _factor(t, pair)
	var point: Vector3 = victim.global_position + Vector3.UP * 1.0
	if victim.has_method("set_last_hit"):
		victim.set_last_hit(damage, point, "car" if t["kind"] == "car" else "blast")
	# EIN REGELWERK (E-R) (2026-11-23), Integration: Aufprall ist kein Direktfeuer – ctx 5 (CTX_OTHER), sonst halbierte G4 (Eigenbeschuss)
	# den Aufprall auch nach eigenen Explosionen (VERTRAG 2.2 G4 / 6.2: Explosionsfolgen wie bisher); im Paar wirkt ctx nur beim Kern
	_combat._damage_walker(victim, damage, dir, true, _shooter(t), "", 5)
	_impact(point, speed, false)
	_cut(t, float(KEEP[pair]))


## Schaden je m/s für dieses Paar; Müll rechnet nach Masse.
func _factor(t: Dictionary, pair: String) -> float:
	if t["pair"] == "trash":
		var mass := clampf(float(t.get("mass", 10.0)), 1.0, TRASH_MASS_MAX)   # Original-Objekte wiegen bis 180 kg: gedeckelt
		return TRASH_BASE + mass * TRASH_PER_KG if pair.ends_with("walker") else TRASH_CAR_BASE + mass * TRASH_CAR_PER_KG
	return float(DAMAGE[pair])


## Wagen getroffen (von einer Person oder Müll): Beule, kein Weiterschieben.
func _strike_car(t: Dictionary, car, pos: Vector3, dir: Vector3, speed: float) -> void:
	(t["hit"] as Array).append(car)
	var pair := "%s>car" % t["pair"]
	_combat._damage_car(car, speed * _factor(t, pair), _shooter(t), pos)
	_impact(pos + dir * 0.4, speed, true)
	_cut(t, float(KEEP[pair]))


func _strike_drone(t: Dictionary, victim, at: Vector3, dir: Vector3, speed: float) -> void:
	(t["hit"] as Array).append(victim)
	var pair := "%s>drone" % t["pair"]
	var damage := speed * float(DAMAGE[pair])
	var shooter = _shooter(t)
	_combat.drones.damage(victim, damage, at, dir, shooter)
	_impact(at, speed, true)
	_cut(t, float(KEEP[pair]))
	_recoil(t, damage, at, dir)
	# Überlebt sie, nimmt sie den Stoß mit
	if int(t["gen"]) < MAX_CHAIN and _combat.drones.alive(victim) and _combat.drones.shove(victim, dir, speed * PASS_ON, shooter):
		track("drone", victim, shooter, int(t["gen"]) + 1)


func _strike_flyer(t: Dictionary, victim, at: Vector3, dir: Vector3, speed: float) -> void:
	(t["hit"] as Array).append(victim)
	var pair := "%s>flyer" % t["pair"]
	var damage := speed * float(DAMAGE[pair])
	var shooter = _shooter(t)
	_combat._damage_car(victim, damage, shooter, at)
	_impact(at, speed, true)
	_cut(t, float(KEEP[pair]))
	_recoil(t, damage, at, dir)
	var traffic = _combat._traffic
	if int(t["gen"]) < MAX_CHAIN and not victim.crashing and traffic.cars.has(victim) \
			and traffic.sky.shove(victim, dir, speed * PASS_ON):
		track("flyer", victim, shooter, int(t["gen"]) + 1)


## Ein Bodenwagen rammt den nächsten (von traffic._update_shoved gerufen): Der Getroffene bekommt den Schaden, und ist er noch
## heil, rutscht er mit dem halben Tempo weiter (und kann den nächsten treffen).
func _car_rams_car(car, other, speed: float, dir: Vector3) -> void:
	var gen := 0
	var shooter = null
	for t: Dictionary in _things:
		if t["ref"] == car:
			if other in (t["hit"] as Array):
				return
			(t["hit"] as Array).append(other)
			shooter = _shooter(t)
			gen = int(t["gen"])
			break
	var at: Vector3 = other.node.global_position + Vector3.UP * 0.7
	_combat._damage_car(other, speed * float(DAMAGE["car>car"]), shooter, car.node.global_position)
	_impact(at, speed, true)
	var traffic = _combat._traffic
	if gen < MAX_CHAIN and traffic.cars.has(other) and traffic.shove_car(other, dir, speed * PASS_ON):
		track("car", other, shooter, gen + 1)


## Das stoßende Ding behält nur den Anteil keep seines Tempos.
func _cut(t: Dictionary, keep: float) -> void:
	var ref = t["ref"]
	match String(t["kind"]):
		"walker":
			ref.shove_cut(keep)
		"car":
			_combat._traffic.shove_cut(ref, keep)
		"drone":
			_combat.drones.shove_cut(ref, keep)
		"flyer":
			_combat._traffic.sky.shove_cut(ref, keep)
		"trash":
			var props = _props()
			if props != null:
				props.loose_cut(ref, keep)
		"piece":
			var piece: Dictionary = t["piece"]
			piece["velocity"] = (piece["velocity"] as Vector3) * clampf(keep, 0.0, 1.0)


## Harte Gegner geben einen Teil des Schlags zurück – Drohne und Flugwagen aus der Luft (der gerutschte Bodenwagen gehört
## nicht mehr dem Verkehr, seine Leben zählen nicht).
func _recoil(t: Dictionary, damage: float, at: Vector3, dir: Vector3) -> void:
	var ref = t["ref"]
	match String(t["kind"]):
		"drone":
			if _combat.drones.alive(ref):
				_combat.drones.damage(ref, damage * RECOIL, at, -dir, _shooter(t))
		"flyer":
			if _combat._traffic.cars.has(ref) and not ref.crashing:
				_combat._damage_car(ref, damage * RECOIL, _shooter(t), at)


func _impact(point: Vector3, speed: float, hard: bool) -> void:
	var color := Color(1.0, 0.78, 0.45) if hard else Color(1.0, 0.45, 0.3)
	Fx.sparks(_combat, point, color, 10 + int(speed), 5.0)
	Fx.ring(_combat, point, 0.3, 1.6 + speed * 0.1, color * 0.6, 0.3, 0.06)
	Fx.shock_lens(_combat, point, 4.0, 0.4, 0.04)
	var sfx = _combat.get("_sfx")
	if sfx != null and sfx.has_method("play_file_at"):
		sfx.play_file_at(SOUND_HARD if hard else SOUND_SOFT, point, 0.06, 0.0 if hard else -3.0)
