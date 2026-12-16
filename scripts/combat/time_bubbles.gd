extends Node
## time_bubbles.gd – ZEITBLASEN des Chromotap (Neubau 2026-10-19, Nutzerwunsch: „Chronotab so bauen, dass da wo die Waffe hinzielt
## eine große Zeitblase entsteht, alle Figuren darin bewegen sich in Zeitlupe.“). Vorher saugte der Chromotap Lebensenergie ab
## (kind "drain", combat._drain – entfernt; walker/pedestrian.drained bleibt für den MD-9-Staub stehen).
##
## ABLAUF: Ein Projektor-Puls (Leuchtspur, Zeitverzerrung entlang der Bahn, eine glühende Perle, die mit BEAM_SPEED hinfliegt) läuft
## über combat._shot_hit – Wände, Schutzkuppeln und Schwarze Löcher wirken wie bei jedem Strahl. Am Auftreffpunkt bläht sich die
## Blase auf (Mitte LIFT über dem Boden; Boden dort, an Wand oder Figur der Boden daneben – wie beim Displacertron), steht
## stats "duration" Sekunden und fällt dann in sich zusammen und platzt.
##
## ZEITLUPE FÜR ALLE FIGUREN DARIN – Passanten, Polizei, Feinde, Gefolge UND die eigenen Agenten – und für Wagen: Faktor SLOW, über
## BLEND Meter am Rand weich überblendet (warp_at). Geschrieben wird walker.time_warp bzw. car.time_warp; walker.slow / car.slow sind
## das Produkt mit dem, was Stasisfeld und Rasierdraht schreiben (Setter in walker.gd / traffic.gd: EINE Stelle). Mehrere Blasen
## übereinander: das Minimum, nicht das Produkt. Dazu (Haken in combat.gd / npc_combat.gd): die Feuerrate von Figuren drinnen
## (Abklingzeit × time_warp) und Raketen/Granaten, die durch eine Blase fliegen (combat._update_projectiles über warp_at).
## Wer die Blase verlässt oder wenn sie platzt, bekommt sofort wieder 1,0 (_warped) – auch wer inzwischen in einem Wagen sitzt.
##
## LEISTUNG: Keine Suche über alle Figuren je Bild. Alle SCAN Sekunden eine Kandidatenliste (wache Passanten, Agenten, Wagen in
## Reichweite einer Blase), je Bild nur deren Abstand zur Kugel. Höchstens MAX_BUBBLES Blasen, je Blase eine Haut, zwei kleine
## Partikelsysteme und ein Licht ohne Schatten.
##
## LOOK: Haut = shaders/time_bubble.gdshader (Bernstein-Fresnel mit Farbsaum, Seifenfilm, drei Zifferblatt-Ringe mit Zeigern,
## Kräuselwelle beim Ein-/Austritt). Linse am Rand, Flimmern, warme Tönung innen, Naht an Boden/Wänden und das Zifferblatt am Boden
## (der Zeiger läuft in der Standzeit genau einmal herum) rechnet der Umriss-Post-Process (outline_dither.gdshader, tb_*).
## Ton: tiefes „Wuuum“ beim Entstehen (time_machine, Tonhöhe 0,5), leises verlangsamtes Ticktack, Platzen (time_machine hoch + Glas).

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
## Multiplayer Stufe 0 (2026-11-17): Die Blase bremst die Agenten ALLER Trupps (_collect)
const Squads = preload("res://scripts/net/squads.gd")
const SKIN_SHADER := preload("res://shaders/time_bubble.gdshader")
const ORB_SHADER := preload("res://shaders/fx_sphere.gdshader")

## EIN REGELWERK (E-R) (2026-11-23): Weltdeckel aus game_rules.gd (CAPS); je Seite der Anteil GameRules.side_cap (C3, _spawn)
const GameRules = preload("res://scripts/data/game_rules.gd")
const MAX_BUBBLES := GameRules.BUBBLES_WORLD   # gleichzeitig (3); die älteste platzt, wenn eine vierte kommt (Post-Process hat 4 Plätze)
const SLOW := 0.25            # Zeitlupe drinnen (Stasisfeld: 0,12 – die Blase bleibt lebendiger)
const BLEND := 1.5            # so breit ist die Überblendung innen an der Haut (m)
const LIFT := 1.6             # Kugelmitte über dem Boden: die Blase schwebt, der Boden schneidet sie knapp unter der Mitte
const BODY_HEIGHT := 1.0      # gemessen wird an der Körpermitte einer Figur (global_position = Füße)
const CAR_HEIGHT := 0.8
const GROW_TIME := 0.55       # Aufblähen (mit Überschwingen)
const POP_TIME := 0.42        # Zusammenfallen bis zum Platzen
const POP_SHRINK := 0.4       # so viel des Radius fällt sie vor dem Platzen zusammen
const WARN_TIME := 1.6        # so lange vor dem Ende flackern Haut und Zifferblatt
const BEAM_SPEED := 95.0      # m/s: die Perle des Projektor-Pulses
const CLOCK_RATE := 0.5       # die Zeitlupen-Uhr der Blase (Ringe, Wellen am Boden) läuft halb so schnell
const SCAN := 0.2             # Kandidatenliste neu (s)
const SCAN_MARGIN := 4.0      # so weit außerhalb der Haut kommt man auf die Liste (rennt in 0,2 s höchstens 1,2 m)
const RIPPLE_GAP_MS := 110    # Kräuselwellen je Blase höchstens so oft (4 Plätze im Shader, je 1,8 s)
const TICK_EVERY := 1.05      # Ticktack, langsam
const TICK_DB := -15.0
const TICK_PITCH := Vector2(0.46, 0.38)   # Tick, Tack
const COLOR := Color(1.0, 0.68, 0.26)     # Bernstein (stats "color" gewinnt)
const LIGHT_ENERGY := 0.8     # warmes Licht in der Blase: Figuren darin bekommen Bernstein-Lichter (unter der Glow-Schwelle)
const MOTES := 90             # schwebender Goldstaub je Blase
const SPARKS := 18            # dazu wenige helle Funken
const SOUND_GROW := "res://audio/sfx/combat/time_machine.wav"
const SOUND_TICK := "res://audio/sfx/go_there.wav"


class Bubble:
	var center := Vector3.ZERO     # Kugelmitte (LIFT über dem Boden)
	var ground := Vector3.ZERO
	var radius := 11.0             # volle Größe
	var r := 0.05                  # gerade jetzt (wächst, schrumpft)
	var life := 12.0
	var age := 0.0
	var clock := 0.0               # Zeitlupen-Uhr (Shader)
	var strength := 0.0            # 0..1, wie stark sie bremst (und leuchtet)
	var popping := false
	var pop_t := 0.0
	var color := COLOR
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var motes: GPUParticles3D
	var sparks: GPUParticles3D
	var light: OmniLight3D
	var next_ripple := 0
	var ripple_ms := -100000
	var tick := 0.0
	var tock := false
	var net_id := 0                # Multiplayer Stufe 3b (2026-11-18): Spiel-ID, nur im Mehrspieler vergeben (BUBBLE, BUBBLE_END)
	var team := 0                  # EIN REGELWERK (E-R) (2026-11-23): Seite des Schützen (Squads.team_of, 0 = keine Spielerseite)


var _combat
var _bubbles: Array[Bubble] = []
## Projektor-Pulse im Flug: {"orb", "path", "travel", "t", "center", "ground", "radius", "life", "color", "team"} – "team" seit E-R
var _pending: Array[Dictionary] = []
var _cand_walkers: Array = []
var _cand_cars: Array = []
var _warped := {}                      # Figur oder Wagen -> letzte Tiefe k (0..1) – wer gerade gebremst wird
var _scan := 0.0
var _post: ShaderMaterial
var _post_checked := false
var _post_on := false
var _sphere: SphereMesh
var _mote_pm: ParticleProcessMaterial
var _spark_pm: ParticleProcessMaterial


func setup(combat) -> void:
	_combat = combat
	name = "TimeBubbles"
	# Töne vorab laden: das erste play_file_at einer Datei kostete sonst 10 ms mitten im Bild (sound_effects.prefetch)
	if _combat._sfx != null and _combat._sfx.has_method("prefetch"):
		_combat._sfx.prefetch([SOUND_GROW, SOUND_TICK, Config.SFX_GLASS_BREAK_PATH])


## Shader beim Start übersetzen (Probelauf 2026-10-19: der erste Turm und die erste Blase eines Gefechts kosteten zusammen rund
## 3 s Ruckeln): Haut, Perle, Goldstaub und Funken einmal 80 m unter der Stadt, 0,3 s lang. Keine Blase im Register – also keine
## Zeitlupe, kein Post-Process, kein Ton. Wie Fx.prewarm / impacts.prewarm, gerufen aus combat.setup.
func prewarm() -> void:
	if _combat == null:
		return
	var pos := Vector3(0.0, -80.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = SKIN_SHADER
	mat.set_shader_parameter("color", Vector3(COLOR.r, COLOR.g, COLOR.b))
	var skin := MeshInstance3D.new()
	skin.mesh = _sphere_mesh()
	skin.material_override = mat
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.top_level = true
	_combat.add_child(skin)
	skin.global_position = pos
	var warm: Array[Node] = [skin, _orb(pos, COLOR),
		_particles(pos, 2.0, 4, 0.3, _mote_material(COLOR), _mote_process(2.0)),
		_particles(pos, 2.0, 4, 0.3, _spark_material(COLOR), _spark_process(2.0))]
	var tween := skin.create_tween()
	tween.tween_interval(0.3)   # kurz wirklich zeichnen, sonst wird nichts übersetzt
	tween.tween_callback(func() -> void:
		for node: Node in warm:
			if is_instance_valid(node):
				node.queue_free())


func has_bubbles() -> bool:
	return not _bubbles.is_empty()


## Zeitfaktor an pos (1 = normal, SLOW = tief drinnen). Für Raketen und Granaten (combat._update_projectiles) und alles andere,
## das an einem Punkt fragt. Mehrere Blasen: die stärkste zählt.
func warp_at(pos: Vector3) -> float:
	var w := 1.0
	for b: Bubble in _bubbles:
		var k := _depth(b, pos)
		if k > 0.0:
			w = minf(w, lerpf(1.0, SLOW, k * b.strength))
	return w


## Liegt pos in einer Blase (Haut eingeschlossen)?
func inside(pos: Vector3) -> bool:
	for b: Bubble in _bubbles:
		if pos.distance_to(b.center) <= b.r:
			return true
	return false


## 0 außerhalb, 1 tiefer als BLEND innen, dazwischen weich
static func _depth(b: Bubble, pos: Vector3) -> float:
	return 1.0 - smoothstep(b.r - BLEND, b.r, pos.distance_to(b.center))


# ==============================================================================
#  SCHUSS
# ==============================================================================

## combat._update_firing, kind "timebubble": Projektor-Puls zum Zielpunkt, dort entsteht die Blase.
func fire(shooter, stats: Dictionary, muzzle: Vector3, aim: Vector3) -> void:
	var dir := aim - muzzle
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var reach := WeaponStats.range_with_height(stats, muzzle, aim)
	var hit: Dictionary = _combat._shot_hit(muzzle, dir, reach, shooter)
	var point: Vector3 = hit["point"]
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var ground: Vector3
	if hit.get("walker") != null:
		ground = _combat._ground_at(hit["walker"].global_position)
	elif hit["hit"] and normal.y > 0.5:
		ground = point
	elif hit["hit"]:
		var out := Vector3(normal.x, 0.0, normal.z)
		ground = _combat._ground_at(point + (out.normalized() if out.length_squared() > 0.0001 else -dir) * 1.0)
	else:
		ground = _combat._ground_at(point)   # Reichweite zu Ende: dort, wo der Puls niedergeht
	var center := ground + Vector3.UP * LIFT
	# NPC (Beute aus weapon_drops "syndicate"): setzt die Blase auf sein Ziel, die Agenten – aber keine zweite auf eine, die schon dort steht
	if _combat._is_npc_shooter(shooter) and inside(center):
		return
	var color: Color = stats.get("color", COLOR)
	_combat._shot_tracer(muzzle, hit, color, 0.05, 0.3, 3.2, 0.7)   # Leuchtspur + Zeitverzerrung entlang der Bahn
	Fx.muzzle_flash(_combat, muzzle, dir, color, 0.55)
	var path := PackedVector3Array()
	if hit.has("path"):
		path = hit["path"]
	else:
		path.append(muzzle)
		path.append(point)
	var length := 0.0
	for k in path.size() - 1:
		length += path[k].distance_to(path[k + 1])
	# EIN REGELWERK (E-R) (2026-11-23), C3: die Seite des Schützen fliegt mit – _spawn verdrängt danach je Seite
	_pending.append({"orb": _orb(muzzle, color), "path": path, "travel": maxf(length / BEAM_SPEED, 0.05), "t": 0.0,
		"center": center, "ground": ground, "radius": float(stats.get("radius", 11.0)),
		"life": float(stats.get("duration", 12.0)), "color": color, "team": Squads.team_of(shooter)})


## Geteilte Einheitskugel für Haut und Perle (Skalierung = Radius)
func _sphere_mesh() -> SphereMesh:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 64
		_sphere.rings = 32
	return _sphere


## Die glühende Perle des Projektor-Pulses
func _orb(at: Vector3, color: Color) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = ORB_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("intensity", 1.35)
	mat.set_shader_parameter("core", 0.9)
	mat.set_shader_parameter("turbulence", 0.35)
	var orb := MeshInstance3D.new()
	orb.mesh = _sphere_mesh()
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	orb.top_level = true
	_combat.add_child(orb)
	orb.global_position = at
	orb.scale = Vector3.ONE * 0.22
	return orb


static func _along(path: PackedVector3Array, f: float) -> Vector3:
	var total := 0.0
	for k in path.size() - 1:
		total += path[k].distance_to(path[k + 1])
	var want := total * clampf(f, 0.0, 1.0)
	for k in path.size() - 1:
		var seg := path[k].distance_to(path[k + 1])
		if want <= seg or k == path.size() - 2:
			return path[k].lerp(path[k + 1], clampf(want / maxf(seg, 0.0001), 0.0, 1.0))
		want -= seg
	return path[path.size() - 1]


# ==============================================================================
#  ENTSTEHEN UND PLATZEN
# ==============================================================================

## team = Seite des Schützen (fire über _pending; Mitspieler-Puppen über net_spawn: 0 – verdrängt hat schon der Host).
## EIN REGELWERK (E-R) (2026-11-23), C3: erst je Seite – sind schon GameRules.side_cap(MAX_BUBBLES, Squads.side_count()) Blasen
## dieser Seite offen, platzt die älteste DIESER Seite; danach der Weltdeckel wie bisher. Mit EINER Seite ist der Anteil der
## Weltdeckel – dann sind alle offenen Blasen von dieser Seite, und es platzt dieselbe älteste wie früher (wirkungsgleich).
func _spawn(center: Vector3, ground: Vector3, radius: float, life: float, color: Color, team := 0) -> void:
	if team != 0:
		var cap := GameRules.side_cap(MAX_BUBBLES, Squads.side_count())
		var own := 0
		for other: Bubble in _bubbles:
			if not other.popping and other.team == team:
				own += 1
		for other: Bubble in _bubbles:
			if own < cap:
				break
			if not other.popping and other.team == team:
				other.popping = true   # die älteste dieser Seite macht Platz
				own -= 1
	var open := 0
	for other: Bubble in _bubbles:
		if not other.popping:
			open += 1
	if open >= MAX_BUBBLES:
		for other: Bubble in _bubbles:
			if not other.popping:
				other.popping = true   # die älteste macht Platz
				break
	while _bubbles.size() >= MAX_BUBBLES + 1:
		_remove(_bubbles[0])
	var b := Bubble.new()
	b.center = center
	b.ground = ground
	b.radius = radius
	b.life = life
	b.color = color
	b.team = team
	b.tick = TICK_EVERY * 0.5
	b.mat = ShaderMaterial.new()
	b.mat.shader = SKIN_SHADER
	b.mat.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	# Je Blase eigene Lage der drei Ringe: Äquator leicht gekippt, zwei kräftig schräg
	var spin := randf() * TAU
	b.mat.set_shader_parameter("axis0", _tilted(spin, deg_to_rad(randf_range(6.0, 12.0))))
	b.mat.set_shader_parameter("axis1", _tilted(spin + 2.1, deg_to_rad(randf_range(52.0, 64.0))))
	b.mat.set_shader_parameter("axis2", _tilted(spin + 4.2, deg_to_rad(randf_range(66.0, 78.0))))
	b.node = MeshInstance3D.new()
	b.node.mesh = _sphere_mesh()
	b.node.material_override = b.mat
	b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	b.node.extra_cull_margin = radius * 1.2
	b.node.top_level = true
	_combat.add_child(b.node)
	b.node.global_position = center
	b.node.scale = Vector3.ONE * 0.05
	# Warmes Licht in der Blase (kein Schatten): Figuren darin glänzen bernsteinfarben
	b.light = OmniLight3D.new()
	b.light.light_color = color
	b.light.light_energy = 0.0
	b.light.omni_range = radius * 1.25
	b.light.omni_attenuation = 1.4
	b.light.shadow_enabled = false
	b.light.light_volumetric_fog_energy = 0.5
	b.light.top_level = true
	_combat.add_child(b.light)
	b.light.global_position = center
	b.motes = _particles(center, radius, MOTES, 7.0, _mote_material(color), _mote_process(radius))
	b.sparks = _particles(center, radius, SPARKS, 4.0, _spark_material(color), _spark_process(radius))
	_bubbles.append(b)
	_scan = 0.0   # Kandidaten gleich im nächsten Bild, nicht erst nach SCAN
	# Aufblähen: Druck- und Lichtwelle, Bodenring, Funken, tiefes „Wuuum“
	Fx.ring(_combat, ground, 0.6, radius * 1.3, color, 0.65, 0.14)
	Fx.flash(_combat, center, color, 5.0, radius * 2.6, 0.7)
	Fx.shock_lens(_combat, center, radius * 3.2, 0.85, 0.13)
	Fx.sparks(_combat, ground + Vector3.UP * 0.4, color, 26, 6.0)
	_sound(SOUND_GROW, center, 3.0, 0.5)
	_sound(SOUND_GROW, center, -4.0, 0.36)   # zweite, noch tiefere Lage: das Brummen trägt
	if net_bus != null:   # Multiplayer Stufe 3b: BUBBLE (Spiel-ID nur im Mehrspieler)
		net_bus.call("bubble", NetIds.assign(b), center, ground, radius, life, b.age, NET_WEAPON)


## Platzen: helle Schale fliegt auseinander, Ring am Boden, Funken, Druckwelle, Klirren
func _burst(b: Bubble) -> void:
	Fx.sphere(_combat, b.center, b.r, b.radius * 1.15, b.color, 0.5, 0.55, 0.0)
	Fx.ring(_combat, b.ground, b.r * 0.7, b.radius * 1.45, b.color, 0.55, 0.12)
	Fx.flash(_combat, b.center, b.color, 4.0, b.radius * 2.2, 0.45)
	Fx.shock_lens(_combat, b.center, b.radius * 3.0, 0.6, 0.11)
	Fx.sparks(_combat, b.center, b.color, 40, 9.0)
	_sound(SOUND_GROW, b.center, -2.0, 1.45)
	_sound(Config.SFX_GLASS_BREAK_PATH, b.center, -9.0, 1.3)


func _remove(b: Bubble) -> void:
	if net_bus != null:   # Multiplayer Stufe 3b: BUBBLE_END (geplatzt oder verdrängt; nach _burst bzw. statt dessen)
		net_bus.call("bubble_end", b.net_id, b.center)
	_bubbles.erase(b)
	for node in [b.node, b.light, b.motes, b.sparks]:   # untypisiert: ein schon freigegebener Knoten darf hier stehen
		if is_instance_valid(node):
			node.queue_free()


static func _tilted(yaw: float, tilt: float) -> Vector3:
	return Vector3(sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw)).normalized()


func _sound(path: String, pos: Vector3, db: float, pitch: float) -> void:
	if _combat._sfx != null:
		_combat._sfx.play_file_at(path, pos, 0.03, db, pitch)


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(delta: float) -> void:
	if _pending.is_empty() and _bubbles.is_empty() and _warped.is_empty():
		if _post_on:
			_clear_post()
		return
	_fly(delta)
	for b: Bubble in _bubbles.duplicate():
		_age(b, delta)
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN
		_collect()
	_apply()
	_update_post()


## Projektor-Pulse im Flug: die Perle folgt dem Schussweg, am Ende entsteht die Blase
func _fly(delta: float) -> void:
	for p: Dictionary in _pending.duplicate():
		p["t"] = float(p["t"]) + delta
		var f := float(p["t"]) / float(p["travel"])
		var orb: MeshInstance3D = p["orb"]
		if is_instance_valid(orb):
			orb.global_position = _along(p["path"], f)
		if f < 1.0:
			continue
		_pending.erase(p)
		if is_instance_valid(orb):
			orb.queue_free()
		_spawn(p["center"], p["ground"], float(p["radius"]), float(p["life"]), p["color"], int(p.get("team", 0)))   # EIN REGELWERK (E-R) (2026-11-23), C3


func _age(b: Bubble, delta: float) -> void:
	b.age += delta
	b.clock += delta * CLOCK_RATE
	var surge := 0.0
	var flicker := 0.0
	if b.popping:
		b.pop_t += delta
		var f := clampf(b.pop_t / POP_TIME, 0.0, 1.0)
		var e := f * f * f
		b.r = b.radius * (1.0 - POP_SHRINK * e)
		b.strength = 1.0 - 0.5 * e
		surge = f
		if f >= 1.0:
			_burst(b)
			_remove(b)
			return
	elif b.age < GROW_TIME:
		var g := b.age / GROW_TIME
		b.r = maxf(b.radius * _back_out(g), 0.05)
		b.strength = smoothstep(0.0, 0.5, g)
		surge = 1.0 - g
	else:
		b.r = b.radius * (1.0 + 0.008 * sin(b.age * 1.3))   # atmet kaum merklich
		b.strength = 1.0
		var left := b.life - b.age
		flicker = 1.0 - clampf(left / WARN_TIME, 0.0, 1.0)
		if left <= 0.0:
			b.popping = true
	if is_instance_valid(b.node):
		b.node.scale = Vector3.ONE * b.r
		b.mat.set_shader_parameter("clock", b.clock)
		b.mat.set_shader_parameter("age", b.age)
		b.mat.set_shader_parameter("strength", b.strength)
		b.mat.set_shader_parameter("surge", surge)
		b.mat.set_shader_parameter("flicker", flicker)
	if is_instance_valid(b.light):
		var flick := 1.0 - flicker * 0.5 * (0.5 + 0.5 * sin(b.age * 40.0))
		b.light.light_energy = LIGHT_ENERGY * b.strength * flick + surge * 1.2
		b.light.omni_range = maxf(b.r * 1.25, 0.5)
	if b.popping and is_instance_valid(b.motes):
		b.motes.emitting = false
		b.sparks.emitting = false
	# Ticktack, langsam – nur solange sie steht
	if not b.popping and b.age >= GROW_TIME:
		b.tick -= delta
		if b.tick <= 0.0:
			b.tick = TICK_EVERY
			b.tock = not b.tock
			_sound(SOUND_TICK, b.center, TICK_DB, TICK_PITCH.y if b.tock else TICK_PITCH.x)


## Ease-out mit Überschwingen (Tween.TRANS_BACK): die Blase bläht sich etwas zu weit auf und federt zurück
static func _back_out(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	var u := t - 1.0
	return 1.0 + c3 * u * u * u + c1 * u * u


## Kandidaten: wache Passanten (samt Insassen), Agenten und Wagen in Reichweite irgendeiner Blase
func _collect() -> void:
	_cand_walkers.clear()
	_cand_cars.clear()
	if _bubbles.is_empty():
		return
	if _combat._crowd != null:
		for person in _combat._crowd.awake:
			if is_instance_valid(person) and _near(person.global_position):
				_cand_walkers.append(person)
	if _combat._squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
			if is_instance_valid(agent) and _near(agent.global_position):
				_cand_walkers.append(agent)
	if _combat._traffic != null:
		for car in _combat._traffic.cars:
			if car != null and is_instance_valid(car.node) and _near(car.node.global_position):
				_cand_cars.append(car)


func _near(pos: Vector3) -> bool:
	for b: Bubble in _bubbles:
		if pos.distance_to(b.center) <= b.radius + SCAN_MARGIN:
			return true
	return false


## Je Bild: Faktor der Kandidaten setzen, Kräuselwellen beim Ein-/Austritt, und wer nicht mehr in Reichweite ist, wieder auf 1,0
func _apply() -> void:
	var seen := {}
	for walker in _cand_walkers:
		if not is_instance_valid(walker):
			continue
		seen[walker] = true
		_warp(walker, walker.global_position + Vector3.UP * BODY_HEIGHT)
	for car in _cand_cars:
		if car == null or not is_instance_valid(car.node):
			continue
		seen[car] = true
		_warp(car, car.node.global_position + Vector3.UP * CAR_HEIGHT)
	for thing in _warped.keys():
		if seen.has(thing):
			continue
		_warped.erase(thing)
		_release(thing)


func _warp(thing, at: Vector3) -> void:
	var w := 1.0
	var k_best := 0.0
	var nearest: Bubble = null      # die Blase, deren Haut am nächsten liegt (für die Kräuselwelle, auch beim Austritt)
	var gap_best := INF
	for b: Bubble in _bubbles:
		var k := _depth(b, at)
		k_best = maxf(k_best, k)
		if k > 0.0:
			w = minf(w, lerpf(1.0, SLOW, k * b.strength))
		var gap := absf(at.distance_to(b.center) - b.r)
		if gap < gap_best:
			gap_best = gap
			nearest = b
	var before: float = _warped.get(thing, 0.0)
	if nearest != null and (before < 0.5) != (k_best < 0.5):
		_ripple(nearest, at)   # über die Haut getreten: die Blase kräuselt sich dort
	if w >= 0.999:
		if _warped.has(thing):
			_warped.erase(thing)
			_release(thing)
		return
	_warped[thing] = k_best
	if absf(float(thing.time_warp) - w) > 0.002:
		thing.time_warp = w


## Wieder normale Zeit. Figuren sind Knoten (können inzwischen frei sein), Wagen sind traffic.Car (RefCounted, gültig, solange
## _warped sie hält) – is_instance_valid deckt beides ab, ohne `is` auf einem freigegebenen Objekt.
func _release(thing) -> void:
	if is_instance_valid(thing):
		thing.time_warp = 1.0


func _ripple(b: Bubble, at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - b.ripple_ms < RIPPLE_GAP_MS or not is_instance_valid(b.node):
		return
	b.ripple_ms = now
	var slot := b.next_ripple
	b.next_ripple = (slot + 1) % 4
	var local := at - b.center
	local = local.normalized() if local.length_squared() > 0.0001 else Vector3.UP
	b.mat.set_shader_parameter("ripple%d" % slot, Vector4(local.x, local.y, local.z, b.age))


# ==============================================================================
#  POST-PROCESS (outline_dither.gdshader, tb_*)
# ==============================================================================

func _post_material() -> ShaderMaterial:
	if _post_checked:
		return _post
	var cam: Camera3D = _combat._camera
	if cam == null or not is_instance_valid(cam):
		return null
	_post_checked = true
	var quad := cam.get_node_or_null("OutlinePostProcess") as MeshInstance3D
	if quad != null and quad.material_override is ShaderMaterial:
		_post = quad.material_override
	return _post


func _update_post() -> void:
	var mat := _post_material()
	if mat == null:
		return
	if _bubbles.is_empty():
		_clear_post()
		return
	var spheres := PackedVector4Array()
	var states := PackedVector4Array()
	for b: Bubble in _bubbles:
		if spheres.size() >= 4:
			break
		var left := b.life - b.age
		var flicker := 0.0 if b.popping or b.age < GROW_TIME else 1.0 - clampf(left / WARN_TIME, 0.0, 1.0)
		spheres.append(Vector4(b.center.x, b.center.y, b.center.z, b.r))
		states.append(Vector4(b.strength, b.clock, clampf(b.age / maxf(b.life, 0.1), 0.0, 1.0), flicker))
	var count := spheres.size()
	while spheres.size() < 4:
		spheres.append(Vector4.ZERO)
		states.append(Vector4.ZERO)
	_post_on = true
	mat.set_shader_parameter("tb_count", count)
	mat.set_shader_parameter("tb_sphere", spheres)
	mat.set_shader_parameter("tb_state", states)
	var c: Color = _bubbles[0].color
	mat.set_shader_parameter("tb_color", Vector3(c.r, c.g, c.b))


func _clear_post() -> void:
	if _post != null and _post_on:
		_post.set_shader_parameter("tb_count", 0)
	_post_on = false


# ==============================================================================
#  PARTIKEL (Goldstaub und Funken, schweben in Zeitlupe)
# ==============================================================================

func _particles(center: Vector3, radius: float, amount: int, lifetime: float, mat: Material,
		pm: ParticleProcessMaterial) -> GPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 0.0
	p.randomness = 0.5
	p.process_material = pm
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	p.visibility_aabb = AABB(Vector3.ONE * -radius * 1.3, Vector3.ONE * radius * 2.6)
	p.top_level = true
	_combat.add_child(p)
	p.global_position = center
	return p


func _mote_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true   # sonst ist jedes Teilchen 1 m groß (dust_motes.gd, Falle 1)
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(color.r * 1.25, color.g * 1.25, color.b * 1.1, 0.9)
	mat.albedo_texture = ProceduralTextures.soft_circle()
	mat.disable_receive_shadows = true
	return mat


func _spark_material(color: Color) -> StandardMaterial3D:
	var mat := _mote_material(color)
	# Kleine helle Funken dürfen über die Glow-Schwelle (look-lighting-pipeline: Dioden von 5 cm ja, Flächen nie)
	mat.albedo_color = Color(minf(color.r * 2.6, 3.0), color.g * 2.4, color.b * 2.0, 1.0)
	return mat


func _mote_process(radius: float) -> ParticleProcessMaterial:
	if _mote_pm != null and is_equal_approx(float(_mote_pm.get_meta("radius", 0.0)), radius):
		return _mote_pm
	var pm := ParticleProcessMaterial.new()
	pm.set_meta("radius", radius)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.85
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.18
	pm.gravity = Vector3(0.0, 0.025, 0.0)   # schweben, ein Hauch Auftrieb
	pm.damping_min = 0.0
	pm.damping_max = 0.05
	pm.scale_min = 0.05
	pm.scale_max = 0.1
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_noise_speed_random = 0.1
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.08
	pm.color_ramp = _fade_ramp(0.25, 0.75)
	_mote_pm = pm
	return pm


func _spark_process(radius: float) -> ParticleProcessMaterial:
	if _spark_pm != null and is_equal_approx(float(_spark_pm.get_meta("radius", 0.0)), radius):
		return _spark_pm
	var pm := ParticleProcessMaterial.new()
	pm.set_meta("radius", radius)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.7
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0.0, 0.05, 0.0)
	pm.damping_min = 0.02
	pm.damping_max = 0.08
	pm.scale_min = 0.035
	pm.scale_max = 0.06
	pm.color_ramp = _fade_ramp(0.15, 0.6)
	_spark_pm = pm
	return pm


static func _fade_ramp(rise: float, hold: float) -> GradientTexture1D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, rise, hold, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture1D.new()
	tex.gradient = fade
	return tex


# ==============================================================================
#  AUFRÄUMEN
# ==============================================================================

## Missionsende / Szenenwechsel: jeder wieder in normaler Zeit, Post-Process aus. Die Knoten hängen an combat und gehen mit.
func _exit_tree() -> void:
	release()


func release() -> void:
	for thing in _warped.keys():
		_release(thing)
	_warped.clear()
	_cand_walkers.clear()
	_cand_cars.clear()
	for p: Dictionary in _pending:
		var orb = p.get("orb")
		if is_instance_valid(orb):
			orb.queue_free()
	_pending.clear()
	for b: Bubble in _bubbles.duplicate():
		_remove(b)
	_clear_post()


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): ZEITBLASEN ÜBER NETZ
# ==============================================================================
## Host (net_bus = EventHost): BUBBLE in _spawn (Spiel-ID net_id nur im Mehrspieler), BUBBLE_END in _remove (nach dem Platzen bzw.
## verdrängt – deckt _burst und das Entfernen vor Ablauf ab).
## Mitspieler: _process läuft normal – Altern, Haut, Linse, Ticktack, und _collect/_apply setzen time_warp an den PUPPEN und Wagen-Puppen.
## Deren Lage kommt schon verlangsamt vom Host; die Zeitlupe bremst dort nur noch die Animation (walker.puppet_step: _anim_delta mal
## slow), Projektilbilder (combat._net_step_projectiles mit warp_at) und Wachtürme (sentries.puppet_step) – nie doppelt.
## Blasen entstehen beim Mitspieler NUR über net_spawn (der Projektorpuls im Flug bleibt offen für Stufe 4).

const NetIds = preload("res://scripts/net/net_ids.gd")               # Multiplayer Stufe 3b: Spiel-IDs der Blasen (nur mit net_bus)
const NET_WEAPON := "chromotap"       # die Quelle der Blasen (Farbe beim Mitspieler)

var net_bus = null
var net_puppet := false


func _net_bubble(id: int) -> Bubble:
	if id == 0:
		return null
	for b: Bubble in _bubbles:
		if b.net_id == id:
			return b
	return null


## Host, Startpaket (FORMAT ruft es einmal bei GO): BUBBLE aller stehenden Blasen mit ihrem Alter.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for b: Bubble in _bubbles:
		if not b.popping:
			net_bus.call("bubble", NetIds.assign(b), b.center, b.ground, b.radius, b.life, b.age, NET_WEAPON)


## MITSPIELER: Blase entsteht (BUBBLE) – _spawn wie beim Host, Alter übernommen. d: id, center, ground, radius, life, age, weapon.
func net_spawn(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0 or _combat == null or _net_bubble(id) != null:
		return
	var color: Color = WeaponStats.of(String(d.get("weapon", NET_WEAPON))).get("color", COLOR)
	var center: Vector3 = d.get("center", Vector3.ZERO)
	var ground: Vector3 = d.get("ground", center - Vector3.UP * LIFT)
	_spawn(center, ground, float(d.get("radius", 11.0)), float(d.get("life", 12.0)), color)
	var b: Bubble = _bubbles.back()
	b.net_id = id
	b.age = maxf(float(d.get("age", 0.0)), 0.0)


## MITSPIELER: Blase geht (BUBBLE_END) – steht sie hier noch, platzt sie jetzt (Bild wie _burst); sonst war sie schon von selbst weg.
func net_end(id) -> void:
	var b := _net_bubble(int(id))
	if b == null:
		return
	_burst(b)
	_remove(b)
