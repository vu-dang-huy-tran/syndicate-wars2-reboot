extends RefCounted
## bot_aim.gd – DIE MAUS EINES COMPUTERPLATZES (VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 5.3, L1).
## Füllt den Schnappschuss (PlayerAim) der Hand so, wie der lokale Füller ihn für einen Menschen aus Maus und Kamera füllt:
## Gruppe am Abzug, Kamerastrahl, Zielpunkt, höchstens EIN Ziel. Treffsicherheit macht danach das Spiel (Streuung nach Tempo,
## Kappung game_rules.PRECISION_TOP) – hier wird nichts nachgeholfen und nie absichtlich danebengezielt.
## Rein statisch: keine Knoten gehalten, keine Zufallszahl außer dem übergebenen Würfel des Platzes (rng, vom Director).
## Virtuelle Kamera (Spielkamera-Geometrie, *Startwert*): CAM_UP über dem Blickpunkt, CAM_BACK hinter ihm (weg vom Ziel).

const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")

const CAM_UP := 26.0
const CAM_BACK := 16.0
const BODY_AIM := 1.2           # Zielpunkt auf der Figur (Brust) – wie der Füller ohne Präzisionswaffe
const HEAD_MIN := 0.9           # Kopfhöhe geklemmt (m auf der Körperachse)
const HEAD_MAX := 1.55
const HEAD_LINE := 1.44         # ab hier zählt ein Präzisionstreffer als Kopf (Kopfquote Z. 21)
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"

static var _cap := -2.0         # HEAD_CAP_RATE aus mp_tuning (-2 = noch nicht gelesen, < 0 = kein Deckel)


## Ziel auf eine Figur: target ist der EBEN aus sense.foe_node geholte Knoten (nie ein gespeicherter). Der Strahl schneidet die
## Körperachse bei head_h (combat._body_point liest daraus die Höhe der Präzisionswaffen), der Punkt liegt auf der Brust.
static func at_walker(aim: Object, group: Array, view: Vector3, target: Node3D, head_h: float) -> void:
	if aim == null or target == null or not is_instance_valid(target):
		return
	var tp := target.global_position
	var cam := _cam_at(view, tp)
	_fill(aim, group, cam, tp + Vector3.UP * head_h, tp + Vector3.UP * BODY_AIM)
	aim.set("walker", target)


## Ziel auf einen Punkt (wie ein Klick des Menschen auf die Ecke, hinter der der Feind verschwand): kein Ziel-Objekt
static func at_point(aim: Object, group: Array, view: Vector3, point: Vector3) -> void:
	if aim == null or not point.is_finite():
		return
	var cam := _cam_at(view, point)
	_fill(aim, group, cam, point, point)


## Ziel auf einen Wagen (für E7 vorbereitet, in E3 ungenutzt)
static func at_car(aim: Object, group: Array, view: Vector3, car: Node3D) -> void:
	if aim == null or car == null or not is_instance_valid(car):
		return
	var cp := car.global_position
	var cam := _cam_at(view, cp)
	_fill(aim, group, cam, cp + Vector3.UP * 0.8, cp + Vector3.UP * 0.8)
	aim.set("car", car)


## Kopfhöhe einer Salve (Z. 21): nur Präzisionswaffen, sonst BODY_AIM. N(head_mu, head_sigma) (Box-Muller aus dem Würfel des
## Platzes), geklemmt [HEAD_MIN, HEAD_MAX]. Ist HEAD_CAP_RATE ≥ 0 (geeicht), wird μ so gesenkt, dass P(h ≥ HEAD_LINE) ≤ Deckel.
static func head_height(rng, row: Dictionary, weapon_id: String) -> float:
	if not bool(WeaponStats.of(weapon_id).get("precision", false)):
		return BODY_AIM
	var mu := float(row.get("head_mu", 1.30))
	var sigma := maxf(float(row.get("head_sigma", 0.14)), 0.001)
	var cap := _head_cap()
	if cap >= 0.0:
		mu = minf(mu, HEAD_LINE - _z_upper(cap) * sigma)
	var z := 0.0
	if rng != null:
		var u1 := maxf(float(rng.randf()), 1e-9)
		var u2 := float(rng.randf())
		z = sqrt(-2.0 * log(u1)) * cos(TAU * u2)
	return clampf(mu + sigma * z, HEAD_MIN, HEAD_MAX)


## Wurfpunkt (Z. 22): Lage + Vorhalt (vel × Flugzeit × throw_lead) + Schätzfehler bis throw_dev_m (Richtung und Länge aus dem
## Würfel). Kit STANDARD wirft nicht – für spätere Kits fertig.
static func throw_point(rng, row: Dictionary, pos: Vector3, vel: Vector3, flight_s: float) -> Vector3:
	var p := pos + Vector3(vel.x, 0.0, vel.z) * maxf(flight_s, 0.0) * float(row.get("throw_lead", 0.0))
	var dev := float(row.get("throw_dev_m", 2.5))
	if rng == null or dev <= 0.0:
		return p
	var ang := TAU * float(rng.randf())
	var r := dev * sqrt(float(rng.randf()))
	return p + Vector3(cos(ang) * r, 0.0, sin(ang) * r)


# ------------------------------------------------------------------------------

## Kamera über dem Blickpunkt, nach hinten weg vom Ziel (waagerechte Richtung Blickpunkt → Ziel)
static func _cam_at(view: Vector3, target: Vector3) -> Vector3:
	var d := Vector3(target.x - view.x, 0.0, target.z - view.z)
	if d.length_squared() < 0.01:
		d = Vector3.FORWARD
	return view + Vector3(0.0, CAM_UP, 0.0) - d.normalized() * CAM_BACK


## Eingabe-Block des Schnappschusses füllen (kein copy_input_from – die Hand besitzt ihren Schnappschuss selbst)
static func _fill(aim: Object, group: Array, cam: Vector3, ray_to: Vector3, point: Vector3) -> void:
	var g: Variant = aim.get("group")
	if g is Array:
		(g as Array).clear()
		(g as Array).append_array(group)
	var dir := ray_to - cam
	aim.set("ray_from", cam)
	aim.set("ray_dir", dir.normalized() if dir.length_squared() > 0.0001 else Vector3.DOWN)
	aim.set("point", point)
	aim.set("normal", Vector3.UP)
	aim.set("bomb", Vector3.INF)
	aim.set("walker", null)
	aim.set("car", null)
	aim.set("drone", null)
	aim.set("spider", null)
	aim.set("pillar", {})
	aim.set("radar", null)


static func _head_cap() -> float:
	if _cap > -1.5:
		return _cap
	_cap = -1.0
	var mt: Variant = load(MP_TUNING_PATH)
	if mt is Script:
		var c: Variant = (mt as Script).get_script_constant_map().get("HEAD_CAP_RATE")
		if c != null:
			_cap = float(c)
	return _cap


## z mit P(Z ≥ z) = q (Standardnormal), Halbierung über die Näherung der Verteilungsfunktion
static func _z_upper(q: float) -> float:
	var qq := clampf(q, 0.0001, 0.9999)
	var lo := -5.0
	var hi := 5.0
	for _i in 40:
		var mid := (lo + hi) * 0.5
		if 1.0 - _phi(mid) > qq:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## Verteilungsfunktion der Standardnormalverteilung (Abramowitz-Stegun 7.1.26, Fehler < 1,5e-7)
static func _phi(x: float) -> float:
	var s := 1.0 if x >= 0.0 else -1.0
	var ax := absf(x) / sqrt(2.0)
	var t := 1.0 / (1.0 + 0.3275911 * ax)
	var y := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-ax * ax)
	return 0.5 * (1.0 + s * y)
