extends Node
## domes.gd – SCHUTZKUPPELN des Displacertron (Neubau 2026-10-07: „es erzeugt da, wo es auftrifft, eine Halbkugel für
## 10 Sekunden. Man kann nicht reinschießen, alles wird wegreflektiert. Rausschießen geht aber, alle, die drinnen stehen,
## sind geschützt“). Vorher warf die Waffe eine Person für sechs Sekunden aus der Zeit.
## Eine Kuppel ist eine Halbkugel (Mittelpunkt auf dem Boden, Radius stats["radius"]). Die Regel ist EINSEITIG:
##   * Ein Strahl oder Flugkörper, der von AUSSEN in die Kuppel gerät, wird an ihrer Außenhaut gespiegelt (entry/reflect) –
##     Kugeln, Laser, Lanze, Raketen, Granaten; Leuchtspur und Treffer laufen über _shot_trace weiter in die neue Richtung.
##   * Beginnt der Strahl INNEN (Schütze steht in der Kuppel), fliegt er ungehindert hinaus.
##   * Eine Explosion außerhalb schadet niemandem innen (shielded, von _blast und der Druckwelle der Atombombe), und
##     jeder direkte Schaden eines Angreifers außerhalb (Flamme, Blitz, Nahkampf) wird in _damage_walker abgefangen.
## Die Kuppel ist kein Hindernis für Bewegung: Figuren und Wagen laufen hindurch, nur Geschosse und Druck nicht.

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
## EIN REGELWERK (E-R) (2026-11-23): Weltdeckel aus game_rules.gd (CAPS), Seitenzahl aus dem Trupp-Register (Anteil je Seite, C2)
const GameRules = preload("res://scripts/data/game_rules.gd")
const Squads = preload("res://scripts/net/squads.gd")
const DOME_SHADER := preload("res://shaders/reflect_dome.gdshader")

const MAX_DOMES := GameRules.DOMES_WORLD   # gleichzeitig (3); die älteste geht, wenn eine vierte kommt (je Seite: spawn)
const GROW_TIME := 0.35
const FADE_TIME := 1.4        # so lange flackert die Kuppel vor dem Erlöschen
const MAX_BOUNCES := 3        # Abschnitte eines Strahls nach Spiegelungen (Kuppel -> Kuppel -> ...)
const FOOT_SLACK := 0.2       # Eintritte tiefer als so weit unter dem Mittelpunkt zählen nicht (Halbkugel)
const SOUNDS := ["ricochet", "ricochet_3"]

var _combat
var _domes: Array[Dictionary] = []
var _mesh: SphereMesh
var _clock := 0.0


func setup(combat) -> void:
	_combat = combat


func has_domes() -> bool:
	return not _domes.is_empty()


## Neue Kuppel bei center (Boden). duration in Sekunden. team = Seite des Werfers (combat: Squads.team_of, 0 = keine Spielerseite;
## Mitspieler-Puppen über net_spawn: 0 – verdrängt hat schon der Host, DOME_END kommt von dort).
## EIN REGELWERK (E-R) (2026-11-23), C2: erst je Seite – stehen schon GameRules.side_cap(MAX_DOMES, Squads.side_count()) Kuppeln
## dieser Seite, geht die älteste DIESER Seite; danach der Weltdeckel wie bisher (die älteste überhaupt). Mit EINER Seite ist der
## Anteil der Weltdeckel – dann stehen alle Kuppeln auf dieser Seite, und es geht dieselbe älteste wie früher (wirkungsgleich).
func spawn(center: Vector3, radius: float, duration: float, color: Color, team := 0) -> void:
	if team != 0:
		var cap := GameRules.side_cap(MAX_DOMES, Squads.side_count())
		var own: Array[Dictionary] = []
		for dome: Dictionary in _domes:
			if int(dome.get("team", 0)) == team:
				own.append(dome)
		while own.size() >= cap:
			_remove(own[0])
			own.remove_at(0)
	while _domes.size() >= MAX_DOMES:
		_remove(_domes[0])
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 1.0
		_mesh.height = 1.0
		_mesh.is_hemisphere = true
		_mesh.radial_segments = 48
		_mesh.rings = 20
	var mat := ShaderMaterial.new()
	mat.shader = DOME_SHADER
	mat.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("cells", maxf(radius * 0.9, 2.0))
	var node := MeshInstance3D.new()
	node.mesh = _mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.extra_cull_margin = radius
	node.top_level = true
	_combat.add_child(node)
	node.global_position = center
	node.scale = Vector3.ONE * radius * 0.25
	node.create_tween().tween_property(node, "scale", Vector3.ONE * radius, GROW_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_domes.append({"pos": center, "radius": radius, "time": duration, "node": node, "mat": mat, "next_ripple": 0, "team": team})
	if net_bus != null:   # Multiplayer Stufe 3b: DOME (Spiel-ID nur im Mehrspieler)
		net_bus.call("dome", NetIds.assign_dict(_domes.back()), center, radius, duration, NET_WEAPON)
	# Aufbau: Bodenring, kurzer Blitz, Funken am Fuß
	Fx.ring(_combat, center, radius * 0.3, radius * 1.15, color, 0.5, 0.06)
	Fx.flash(_combat, center + Vector3.UP * 1.5, color, 6.0, radius * 3.0, 0.4)
	Fx.sparks(_combat, center + Vector3.UP * 0.3, color, 24, 7.0)


func _process(delta: float) -> void:
	if _domes.is_empty():
		return
	_clock += delta
	for dome in _domes.duplicate():
		dome["time"] = float(dome["time"]) - delta
		var left: float = dome["time"]
		var mat: ShaderMaterial = dome["mat"]
		mat.set_shader_parameter("clock", _clock)
		mat.set_shader_parameter("fade", clampf(left / FADE_TIME, 0.0, 1.0))
		if left <= 0.0:
			_remove(dome)


func _remove(dome: Dictionary) -> void:
	if net_bus != null:   # Multiplayer Stufe 3b: DOME_END
		net_bus.call("dome_end", int(dome.get("net_id", 0)), dome["pos"])
	_domes.erase(dome)
	var node: Node3D = dome["node"]
	if is_instance_valid(node):
		node.queue_free()


## Liegt p unter einer Kuppel (Halbkugel)?
static func _inside(dome: Dictionary, p: Vector3) -> bool:
	var c: Vector3 = dome["pos"]
	return p.distance_to(c) <= float(dome["radius"]) and p.y >= c.y - 0.5


func inside(p: Vector3) -> bool:
	for dome in _domes:
		if _inside(dome, p):
			return true
	return false


## Schützt eine Kuppel victim vor einem Angriff, der bei source ausgeht? Ja, wenn das Opfer in einer Kuppel steht und
## die Quelle nicht in DERSELBEN (wer drinnen schießt, trifft drinnen).
func shielded(victim: Vector3, source: Vector3) -> bool:
	for dome in _domes:
		if _inside(dome, victim) and not _inside(dome, source):
			return true
	return false


## Erster Eintritt der Geraden from -> from + dir * reach in eine Kuppel VON AUSSEN: {"at", "normal", "distance", "dome"} oder
## {}. Kuppeln, in denen from schon liegt, zählen nicht (Rausschießen), ebensowenig Eintritte unter dem Boden (Halbkugel).
func entry(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var best := {}
	var best_t := INF
	for dome in _domes:
		var c: Vector3 = dome["pos"]
		var r: float = dome["radius"]
		var oc := from - c
		if oc.length_squared() <= r * r and from.y >= c.y - 0.5:
			continue   # der Schütze steht in der Kuppel
		var b := oc.dot(dir)
		var disc := b * b - (oc.length_squared() - r * r)
		if disc < 0.0:
			continue
		var t := -b - sqrt(disc)
		if t < 0.0 or t > reach or t >= best_t:
			continue
		var at := from + dir * t
		if at.y < c.y - FOOT_SLACK:
			continue   # unter dem Boden
		best_t = t
		best = {"at": at, "normal": (at - c).normalized(), "distance": t, "dome": dome}
	return best


static func reflect(dir: Vector3, normal: Vector3) -> Vector3:
	return (dir - 2.0 * dir.dot(normal) * normal).normalized()


## Welle und Funken an der Stelle at der Kuppel; spielt den Querschläger.
func ripple(dome: Dictionary, at: Vector3, sound := true) -> void:
	if net_bus != null:   # Multiplayer Stufe 3b: DOME_RIPPLE
		net_bus.call("dome_ripple", int(dome.get("net_id", 0)), at)
	var c: Vector3 = dome["pos"]
	var mat: ShaderMaterial = dome["mat"]
	var slot := int(dome["next_ripple"])
	dome["next_ripple"] = (slot + 1) % 4
	var local := (at - c).normalized()
	mat.set_shader_parameter("ripple%d" % slot, Vector4(local.x, local.y, local.z, _clock))
	Fx.sparks(_combat, at, Color(0.55, 0.85, 1.0), 6, 4.0)
	if sound:
		_combat._play(SOUNDS, at, -4.0)


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): SCHUTZKUPPELN ÜBER NETZ
# ==============================================================================
## Host (net_bus = EventHost): DOME in spawn (Spiel-ID nur im Mehrspieler), DOME_RIPPLE in ripple, DOME_END in _remove. Gespiegelt
## und abgeschirmt wird weiter nur beim Host (combat._shot_trace, shielded).
## Mitspieler: _process läuft normal (Altern und Erlöschen sind reines Bild); Kuppeln entstehen nur über net_spawn (-> spawn),
## kräuseln über net_ripple und gehen über net_end bzw. von selbst. Die Kräuselpunkte merkt sich der Mitspieler kurz (_net_ripples):
## Ein gleich danach gemeldeter Schuss, dessen Weg an einem davon nach dem Spiegelgesetz aufs gemeldete Ende zeigt, wird gespiegelt
## gezeichnet (net_reflect, combat.net_show_shot). Eine Spiegelung je Schuss (die häufige); mehrfach gespiegelte bleiben gerade.

const NetIds = preload("res://scripts/net/net_ids.gd")               # Multiplayer Stufe 3b: Spiel-IDs der Kuppeln (nur mit net_bus)
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")  # Mitspieler: Farbe aus der Waffe
const NET_WEAPON := "displacertron"   # die einzige Quelle der Kuppeln
const NET_RIPPLE_MS := 400            # Mitspieler: so lange gilt ein Kräuselpunkt für den Schussweg
const NET_RIPPLE_KEEP := 16           # ... höchstens so viele merken
const NET_REFLECT_COS := 0.97         # ... und so genau (cos ~14°) muss der gespiegelte Weg aufs Ende zeigen

var net_bus = null
var net_puppet := false
var _net_ripples: Array = []          # Mitspieler: [Punkt, Kuppelmitte, ms] der letzten Kräuselungen


## Host, Startpaket (FORMAT ruft es einmal bei GO): DOME aller stehenden Kuppeln, Restzeit als Dauer.
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for dome: Dictionary in _domes:
		net_bus.call("dome", NetIds.assign_dict(dome), dome["pos"], float(dome["radius"]), maxf(float(dome["time"]), 0.1), NET_WEAPON)


func _net_dome(id: int) -> Dictionary:
	if id == 0:
		return {}
	for dome: Dictionary in _domes:
		if int(dome.get("net_id", 0)) == id:
			return dome
	return {}


## MITSPIELER: Kuppel entsteht (DOME). d: id, pos, radius, duration, weapon.
func net_spawn(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0 or _combat == null or not _net_dome(id).is_empty():
		return
	var color: Color = WeaponStats.of(String(d.get("weapon", NET_WEAPON))).get("color", Color(0.55, 0.85, 1.0))
	var center: Vector3 = d.get("pos", Vector3.ZERO)
	spawn(center, float(d.get("radius", 6.0)), float(d.get("duration", 10.0)), color)
	_domes.back()["net_id"] = id
	if not bool(d.get("quiet", false)):
		_combat._play(["time_machine"], center)   # wie combat._displace


## MITSPIELER: ein Schuss prallte beim Host an der Kuppel ab (DOME_RIPPLE): Welle, Funken, Querschläger – und den Punkt merken.
func net_ripple(id, at) -> void:
	var dome := _net_dome(int(id))
	if dome.is_empty() or not (at is Vector3):
		return
	ripple(dome, at, true)
	_net_ripples.append([at, dome["pos"], Time.get_ticks_msec()])
	if _net_ripples.size() > NET_RIPPLE_KEEP:
		_net_ripples.remove_at(0)


## MITSPIELER: Kuppel geht (DOME_END) – meist ist sie hier schon von selbst erloschen.
func net_end(id) -> void:
	var dome := _net_dome(int(id))
	if not dome.is_empty():
		_remove(dome)


## MITSPIELER: gespiegelter Weg eines gemeldeten Schusses [Mündung, Kräuselpunkt, Ende] oder leer (keine passende Kräuselung).
func net_reflect(muzzle: Vector3, end: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _net_ripples.is_empty():
		return out
	var now := Time.get_ticks_msec()
	for i in _net_ripples.size():
		var r: Array = _net_ripples[i]
		if now - int(r[2]) > NET_RIPPLE_MS:
			continue
		var at: Vector3 = r[0]
		var d0 := at - muzzle
		var d1 := end - at
		if d0.length_squared() < 0.04 or d1.length_squared() < 0.04:
			continue
		var normal := (at - (r[1] as Vector3)).normalized()
		if reflect(d0.normalized(), normal).dot(d1.normalized()) < NET_REFLECT_COS:
			continue
		_net_ripples.remove_at(i)   # ein Kräuselpunkt gehört zu EINEM Schuss
		out.append(muzzle)
		out.append(at)
		out.append(end)
		return out
	return out
