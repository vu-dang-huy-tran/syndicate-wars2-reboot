extends Node3D
## wreck_sparks.gd – Ein Wrack am Boden (Auto, Flugwagen, Flugstreife) ist nicht still: Solange es brennt,
## schlägt die Elektrik immer wieder durch – STROMBLITZE, also echte Lichtbögen (Fx.lightning, dieselben
## Zacken wie bei der Elektro-Keule), die zwischen zwei Stellen des Rumpfs oder vom Rumpf zum Boden springen,
## dazu ein Funkenregen. Anfangs alle halbe bis anderthalb Sekunden, gegen Ende seltener. Kein Flackerlicht:
## Der Spieler wollte Blitze, keine Lampe – ein kurzer, ruhiger Schein begleitet nur den Bogen.
## Der Knoten hängt am Wrack und geht mit ihm.

const Fx = preload("res://scripts/combat/fx.gd")

const NODE_NAME := "WreckSparks"
const ARC_COLOR := Color(0.45, 0.7, 1.0)      # wie die Elektro-Keule (weapon_stats "electron_mace")
const ARC_LIFE := Vector2(0.15, 0.3)          # so lange steht ein Bogen
const ARC_WIDTH := 0.09                       # wie die Keule (0,07) – aus Zoom 26 sonst ein Haar
const ARCS := Vector2i(2, 4)                  # Bögen je Durchschlag
const GROUND_ARC_CHANCE := 0.35               # ... einer davon springt zum Boden
const GLOW_ENERGY := 3.5
const GLOW_RANGE := 6.0
const GAP_EARLY := Vector2(0.5, 1.4)          # Abstand der Durchschläge am Anfang ...
const GAP_LATE := Vector2(2.5, 5.0)           # ... und gegen Ende (linear dazwischen)
const HULL_BOX := Vector3(1.8, 0.35, 0.8)     # wo am Rumpf es springt (halbe Ausdehnung, lokal)
const ARC_MIN_LENGTH := 1.0                   # kürzere Bögen liest das Auge nicht als Blitz

## So lange funkt es (Sekunden), danach räumt sich der Knoten selbst ab.
var life := 20.0
## Höhe der Rumpfmitte über dem Wrack-Ursprung.
var mid := 0.6
var _age := 0.0
var _next := 0.4
var _glow_left := 0.0
var _light: OmniLight3D
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_rng.randomize()
	_light = OmniLight3D.new()
	_light.light_color = ARC_COLOR
	_light.light_energy = GLOW_ENERGY
	_light.omni_range = GLOW_RANGE
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 1.0
	_light.position = Vector3(0.0, mid + 0.3, 0.0)
	_light.visible = false
	_light.set_meta("blink", true)   # wie alle Blinker: light_culler lässt es in Ruhe
	add_child(_light)


func _process(delta: float) -> void:
	_age += delta
	if _age >= life and _glow_left <= 0.0:
		queue_free()
		return
	_next -= delta
	if _next <= 0.0 and _age < life:
		var t := clampf(_age / maxf(life, 0.1), 0.0, 1.0)
		_next = _rng.randf_range(lerpf(GAP_EARLY.x, GAP_LATE.x, t), lerpf(GAP_EARLY.y, GAP_LATE.y, t))
		_discharge()
	if _glow_left > 0.0:
		_glow_left -= delta
		if _glow_left <= 0.0 and _light.visible:
			_light.visible = false


## Ein Durchschlag: zwei bis vier Lichtbögen zwischen zufälligen Stellen des Rumpfs (einer davon manchmal
## zum Boden), ein Funkenregen und ein kurzer ruhiger Schein an der Stelle.
func _discharge() -> void:
	if not is_inside_tree():
		return
	var life_arc := _rng.randf_range(ARC_LIFE.x, ARC_LIFE.y)
	var count := _rng.randi_range(ARCS.x, ARCS.y)
	var first := Vector3.ZERO
	for i in count:
		var a := _hull_point()
		var b := _hull_point()
		if i == 0:
			first = a
		if _rng.randf() < GROUND_ARC_CHANCE:
			b = Vector3(a.x + _rng.randf_range(-0.8, 0.8), -0.25, a.z + _rng.randf_range(-0.8, 0.8))  # zum Asphalt
		elif a.distance_to(b) < ARC_MIN_LENGTH:
			b = a + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 0.3), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(ARC_MIN_LENGTH, ARC_MIN_LENGTH * 1.8)
		Fx.lightning(self, to_global(a), to_global(b), ARC_COLOR, life_arc, 3, ARC_WIDTH)
	Fx.sparks(self, to_global(first), ARC_COLOR, 8, 4.0)
	_light.position = first + Vector3.UP * 0.3
	_light.visible = true
	_glow_left = life_arc


func _hull_point() -> Vector3:
	return Vector3(_rng.randf_range(-HULL_BOX.x, HULL_BOX.x), mid + _rng.randf_range(-HULL_BOX.y, HULL_BOX.y),
		_rng.randf_range(-HULL_BOX.z, HULL_BOX.z))
