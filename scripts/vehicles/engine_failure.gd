extends Node3D
## engine_failure.gd – Ein abgeschossener Flugwagen (sky_cars.gd) oder Streifenwagen (police_drones.gd) fällt nicht
## wie ein Stein: Der Antrieb stirbt LANGSAM. Er verliert über ENGINE_DIE Sekunden seinen Schub, stottert und fängt
## sich noch ein paar Mal kurz – und bei jedem Aussetzer BLITZT es am Wagen (Kurzschluss mit Funkenregen).
## Der Knoten hängt am fallenden Wagen. Sein Besitzer fragt je Schritt fall_step(delta) nach der Strecke nach unten
## und bewegt den Wagen selbst; beim Aufschlag entfernt traffic.destroy_car den Knoten (Flugwagen), oder er
## verschwindet mit dem Wagen (Flugstreife).

const Fx = preload("res://scripts/combat/fx.gd")

const NODE_NAME := "EngineFailure"
const GRAVITY := 16.0
const ENGINE_DIE := 3.5          # so lange trägt der sterbende Antrieb noch (Schub fällt von 95 % auf 0)
const MAX_SINK := 9.0            # m/s: schneller fällt er nicht (Restauftrieb der Schwebefelder) – 25 m in gut 4 s
const CATCH_EVERY := Vector2(0.35, 0.9)   # Abstand, in dem sich der Motor stotternd noch einmal fängt
const CATCH_BRAKE := 0.55        # ... und dabei so viel seiner Sinkgeschwindigkeit behält
const FLASH_COLOR := Color(0.72, 0.84, 1.0)   # kaltes Kurzschlussweiß
const FLASH_ENERGY := 9.0
const FLASH_RANGE := 12.0
const FLASH_TIME := Vector2(0.12, 0.3)        # so lange flackert ein Blitz
const STROBE := 0.035            # Takt des Flackerns innerhalb eines Blitzes

## Sinkgeschwindigkeit in m/s. Vor dem Einhängen setzen, falls der Wagen schon sank.
var fall := 0.0
## Höhe der Wagenmitte über dem Ursprung des Wagens: Dort sitzen Blitz und Funken.
var mid := 0.5
var _age := 0.0
var _next_catch := 0.25
var _flash_left := 0.0
var _strobe := 0.0
var _light: OmniLight3D
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_rng.randomize()
	_light = OmniLight3D.new()
	_light.light_color = FLASH_COLOR
	_light.light_energy = FLASH_ENERGY
	_light.omni_range = FLASH_RANGE
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 1.5
	_light.position = Vector3(0.0, mid + 0.3, 0.0)
	_light.visible = false
	_light.set_meta("blink", true)   # wie alle Blinker: light_culler lässt es in Ruhe
	add_child(_light)
	_burst()   # der erste Kurzschluss, sobald er getroffen ist


## Einen Schritt weiterrechnen: Der Schub schwindet, die Schwerkraft gewinnt, gedeckelt auf MAX_SINK; ab und zu fängt
## sich der Motor noch einmal (Sinken gebremst, dabei ein Blitz). Liefert die Strecke nach unten für diesen Schritt.
func fall_step(delta: float) -> float:
	_age += delta
	var thrust := clampf(1.0 - _age / ENGINE_DIE, 0.0, 1.0) * 0.95
	fall = minf(fall + GRAVITY * (1.0 - thrust) * delta, MAX_SINK)
	_next_catch -= delta
	if _next_catch <= 0.0:
		_next_catch = _rng.randf_range(CATCH_EVERY.x, CATCH_EVERY.y)
		fall *= CATCH_BRAKE
		_burst()
	return fall * delta


## Ungefähre Fallzeit aus height Metern (ohne Fänger gerechnet, die kosten im Mittel etwa ein Zehntel mehr) – für
## die Sturzgeräusche, deren Ende auf den Aufschlag fallen soll.
static func fall_time(height: float) -> float:
	var step := 1.0 / 60.0
	var t := 0.0
	var v := 0.0
	var h := 0.0
	while h < height and t < 30.0:
		var thrust := clampf(1.0 - t / ENGINE_DIE, 0.0, 1.0) * 0.95
		v = minf(v + GRAVITY * (1.0 - thrust) * step, MAX_SINK)
		h += v * step
		t += step
	return t * 1.1


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		if _light.visible:
			_light.visible = false
		return
	_flash_left -= delta
	_strobe -= delta
	if _strobe <= 0.0:
		_strobe = STROBE
		_light.visible = _rng.randf() < 0.7
		_light.light_energy = FLASH_ENERGY * _rng.randf_range(0.5, 1.2)


## Ein Kurzschluss: flackerndes Licht für eine Weile und ein Funkenregen an der Wagenmitte.
func _burst() -> void:
	_flash_left = _rng.randf_range(FLASH_TIME.x, FLASH_TIME.y)
	_strobe = 0.0
	var host := get_parent() as Node3D
	var world: Node3D = host.get_parent() as Node3D if host != null else null
	if world != null:
		Fx.sparks(world, host.global_position + Vector3.UP * mid, FLASH_COLOR, 10, 4.5)
