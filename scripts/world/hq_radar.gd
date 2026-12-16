extends StaticBody3D
## hq_radar.gd – DAS RADAR EINER FRAKTIONSZENTRALE (Plan H1, Welle 2). Ein StaticBody3D als Kind des HQ-Körpers: Es
## macht damit Ausschnitt, Gitter und Röntgen der Hülle mit und sinkt mit einem einstürzenden Haus. Gebaut wird es zur
## Laufzeit über build() (faction_squads._found_headquarters, ein Weg für alle HQs); der Standort kommt von außen
## (Metas radar_anchor/radar_yaw am HQ-Körper, LandmarkKit.mark_radar bzw. interiors.enable_roof).
##
## MODELL (Fußpunkt = Ursprung, lokales +Z = Bildschirm und Hack-Standplatz):
##   Sockel 1,5 x 0,35 x 1,5 mit Fraktions-Neonband (2,5, dünne Leiste), Schaltschrank 1,0 x 0,95 x 0,8 mit Bildschirm
##   (1,3, unter der Glow-Schwelle 1,6), Mast, Schüssel als eigenes ArrayMesh (Paraboloid wie barracks Shape.dish) mit
##   shaders/hq_radar_dish.gdshader – sie dreht sich NUR im Vertex-Shader, self_glow 0,15 statt eines Lichts. Rote
##   Blinkdiode (6, klein) plus OmniLight über lights.add_blink (der LightAnimator schaltet es fern der Kamera ab).
##   Kein _process: Funken im Zustand HACKED kommen von einem Timer.
##
## ZUSTÄNDE (dauerhaft, nur vorwärts): ONLINE dreht und blinkt. HACKED parkt, nickt ab, Licht aus, Bildschirm in
## Hack-Farbe, sprüht ab und zu Funken. DESTROYED kippt (props.gd, Sorte "hq_radar"), Trümmer, Feuer, Brandfleck.
## HACKED -> DESTROYED ist möglich. Schaden NUR durch Explosionen (props: explosive_only); kill() sprengt es von Hand
## (HQ selbst zerstört). Jede Änderung meldet state_changed(self).
## Kein class_name: preload("res://scripts/world/hq_radar.gd").

const Config = preload("res://scripts/config.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const DISH_SHADER := preload("res://shaders/hq_radar_dish.gdshader")

const KIND := "hq_radar"              # Sorte in props.gd
const HEIGHT := 3.4                   # Trefferzylinder/Kollision: bis über den oberen Schüsselrand
const RADIUS := 1.0
const HACK_REACH := 1.9               # Standplatz so weit vor dem Mast (lokal +Z), außerhalb des Kollisionszylinders
const HACK_COLOR := Color(1.0, 0.5, 0.12)   # Hack-Orange wie der ScanLaser der Hack-Order
const BEACON_COLOR := Color(1.0, 0.12, 0.08)
const SPIN_SPEED := 0.7               # rad/s
const PARK_YAW := 0.0                 # geparkt schaut die Schüssel zum Standplatz (+Z)
## Maße (Meter über dem Fuß)
const PLINTH := Vector3(1.5, 0.35, 1.5)
const BAND_HEIGHT := 0.12
const CABINET := Vector3(1.0, 0.95, 0.8)
const CABINET_Z := -0.15
const PIVOT_Y := 2.35                 # Drehpunkt der Schüssel (Mastspitze)
const DISH_TILT := 0.61               # 35° nach oben
const DISH_RADIUS := 0.95
const DISH_DEPTH := 0.32
## Energien (look-lighting-pipeline): dünne Leiste 2,5, Fläche 1,3 (< 1,6), Diode 6
const BAND_ENERGY := 2.5
const BAND_HACKED := 0.6
const SCREEN_ENERGY := 1.3
const SCREEN_HACKING := 1.0
const BEACON_ENERGY := 6.0
const BEACON_LIGHT := 1.5
const BEACON_RANGE := 5.0
## Funken im Zustand HACKED: erst alle 2,4 s, nach 8 Mal alle 6 s; Orte fest (kein Würfel)
const SPUTTER_FAST := 2.4
const SPUTTER_SLOW := 6.0
const SPUTTER_FAST_COUNT := 8
const SPARK_POINTS: Array[Vector3] = [Vector3(0.0, PIVOT_Y, 0.0), Vector3(0.32, 1.12, 0.26),
	Vector3(-0.42, 1.3, -0.3), Vector3(0.0, 0.9, 0.27)]
const DROOP_TIME := 0.7
## Kurzname für Tafel und Banner ("POLICE HQ RADAR")
## "player" = das eigene HQ des Spielers (player_hq_site.gd): nicht hackbar (can_hack), nur sprengbar
const PLAYER_KEY := "player"
const SHORT_NAMES := {"player": "YOUR HQ", "police": "POLICE HQ", "unguided": "HIDEOUT", "militia": "BARRACKS", "church": "TEMPLE",
	"syndicate": "SYNDICATE HQ"}
## Farben je Fraktion: Sockel/Schrank und Schüssel
const STYLES := {
	"police": {"body": Color(0.13, 0.15, 0.2), "dish": Color(0.66, 0.7, 0.78)},
	"unguided": {"body": Color(0.2, 0.15, 0.12), "dish": Color(0.55, 0.46, 0.38)},
	"militia": {"body": Color(0.16, 0.18, 0.14), "dish": Color(0.62, 0.68, 0.6)},
	"church": {"body": Color(0.2, 0.17, 0.13), "dish": Color(0.74, 0.66, 0.5)},
	"syndicate": {"body": Color(0.12, 0.12, 0.15), "dish": Color(0.58, 0.6, 0.68)},
	"player": {"body": Color(0.1, 0.1, 0.12), "dish": Color(0.7, 0.66, 0.56)},
}

enum State { ONLINE, HACKED, DESTROYED }

## Zustand geändert (HACKED oder DESTROYED). faction_squads hört je HQ zu.
signal state_changed(radar: Node3D)

var state: int = State.ONLINE
var faction := ""
var faction_color := Color.WHITE
## Hack-Fortschritt 0..1 – schreibt die Hack-Order; bleibt bei einer Unterbrechung stehen
var hack_progress := 0.0
## Wer es gehackt hat (Agent; kann inzwischen freigegeben sein – is_instance_valid prüfen)
var hacked_by: Node3D = null
## Eintrag in props.gd (Props.Prop) – Lebenspunkte für die Zieltafel, null ohne props
var prop = null

var _host: Node3D
var _props = null
var _local_foot := Vector3.ZERO       # Fußpunkt im HQ-Körper
var _yaw := 0.0
var _hacking := false
var _dish_mat: ShaderMaterial
var _band: MeshInstance3D
var _screen: MeshInstance3D
var _beacon: MeshInstance3D
var _beacon_light: OmniLight3D
var _cabinet_mat: StandardMaterial3D
var _sputter: Timer
var _sputter_count := 0


## Radar bauen, unter host hängen, bei props als Sorte "hq_radar" anmelden und zurückgeben.
## host = HQ-Körper, local_foot = Fußpunkt auf dem begehbaren Deck (lokal zu host), yaw = Drehung um die Hochachse
## (lokales +Z = Bildschirm/Standplatz), color = Fraktionsfarbe, props = props.gd (oder null), lights = LightAnimator
## (oder null: Diode leuchtet dann ruhig, ohne Licht).
static func build(host: Node3D, local_foot: Vector3, yaw: float, faction_key: String, color: Color, props: Node,
		lights: Node) -> Node3D:
	var radar = new()
	radar._setup(host, local_foot, yaw, faction_key, color, lights)
	if props != null:
		if radar.is_inside_tree():
			radar._register(props)
		else:
			radar.tree_entered.connect(radar._register.bind(props), CONNECT_ONE_SHOT)
	return radar


func _setup(host: Node3D, local_foot: Vector3, yaw: float, faction_key: String, color: Color, lights) -> void:
	name = "HQRadar"
	_host = host
	_local_foot = local_foot
	_yaw = yaw
	faction = faction_key
	faction_color = color
	collision_layer = Config.LAYER_BUILDINGS
	collision_mask = 0
	position = local_foot
	rotation = Vector3(0.0, yaw, 0.0)
	set_meta("prop_height", HEIGHT)
	set_meta("prop_foot", Vector3.ZERO)
	var style: Dictionary = STYLES.get(faction_key, STYLES["syndicate"])
	var body_color: Color = style["body"]
	var dish_color: Color = style["dish"]
	var body_mat := _plain(body_color, 0.7, 0.2)
	_cabinet_mat = _plain(body_color.lightened(0.12), 0.55, 0.45)
	var steel := _plain(Color(0.3, 0.32, 0.35), 0.45, 0.6)
	# Kollision: ein Zylinder über die ganze Höhe
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = Vector3(0.0, HEIGHT / 2.0, 0.0)
	add_child(collision)
	# Sockel mit Neonband
	add_child(MeshFactory.instance(MeshFactory.box(PLINTH), body_mat, Vector3(0.0, PLINTH.y / 2.0, 0.0)))
	_band = MeshFactory.instance(MeshFactory.box(Vector3(PLINTH.x + 0.04, BAND_HEIGHT, PLINTH.z + 0.04)),
		_glow(color, BAND_ENERGY), Vector3(0.0, PLINTH.y - 0.15, 0.0), false)
	_band.name = "Band"
	add_child(_band)
	# Schaltschrank mit Bildschirm nach +Z
	var cabinet_y := PLINTH.y + CABINET.y / 2.0
	add_child(MeshFactory.instance(MeshFactory.box(CABINET), _cabinet_mat, Vector3(0.0, cabinet_y, CABINET_Z)))
	_screen = MeshFactory.instance(MeshFactory.box(Vector3(0.62, 0.36, 0.02)), _glow(color, SCREEN_ENERGY),
		Vector3(0.0, PLINTH.y + 0.55, CABINET_Z + CABINET.z / 2.0 + 0.011), false)
	_screen.name = "Screen"
	add_child(_screen)
	# Mast mit Kragen
	var top := PLINTH.y + CABINET.y
	add_child(MeshFactory.instance(MeshFactory.cylinder(0.07, PIVOT_Y - top), steel,
		Vector3(0.0, (top + PIVOT_Y) / 2.0, 0.0)))
	add_child(MeshFactory.instance(MeshFactory.cylinder(0.14, 0.12), steel, Vector3(0.0, top + 0.06, 0.0)))
	# Schüssel: eigenes Mesh, eigenes Material (Zustand je Radar)
	_dish_mat = ShaderMaterial.new()
	_dish_mat.shader = DISH_SHADER
	_dish_mat.set_shader_parameter("albedo", dish_color)
	_dish_mat.set_shader_parameter("spin_speed", SPIN_SPEED)
	_dish_mat.set_shader_parameter("phase", fposmod(float(absi(faction_key.hash()) % 997) * 0.173, TAU))
	_dish_mat.set_shader_parameter("park_yaw", PARK_YAW)
	_dish_mat.set_shader_parameter("self_glow", 0.15)
	var dish := MeshFactory.instance(_dish_mesh(), _dish_mat, Vector3(0.0, PIVOT_Y, 0.0))
	dish.name = "Dish"
	dish.extra_cull_margin = 2.0   # die Drehung verlässt die Hülle des ruhenden Meshes
	add_child(dish)
	# Blinkdiode auf der Schrankecke, unter dem Schwenkbereich der Schüssel
	var beacon_pos := Vector3(0.4, top + 0.07, CABINET_Z - CABINET.z / 2.0 + 0.1)
	_beacon = MeshFactory.instance(MeshFactory.sphere(0.07, 0.14), _glow(BEACON_COLOR, BEACON_ENERGY), beacon_pos, false)
	_beacon.name = "Beacon"
	_beacon.set_meta("blink_enabled", true)
	add_child(_beacon)
	host.add_child(self)
	if lights != null and lights.has_method("add_blink"):
		_beacon_light = MeshFactory.omni_light(BEACON_COLOR, BEACON_LIGHT, BEACON_RANGE, beacon_pos + Vector3(0.0, 0.15, 0.0))
		_beacon_light.name = "BeaconLight"
		_beacon_light.shadow_enabled = false
		add_child(_beacon_light)
		# Startet dunkel: Der LightAnimator schaltet nur nahe der Kamera ein (eine neue, ferne Zelle bliebe sonst an)
		_beacon.visible = false
		_beacon_light.visible = false
		lights.add_blink(_beacon, _beacon_light, fposmod(float(absi(faction_key.hash()) % 1000) * 0.0137, 2.0))


## Bei props.gd anmelden (Sorte "hq_radar", explosive_only) und auf die Zerstörung hören.
func _register(props) -> void:
	if props == null or not is_instance_valid(props) or prop != null:
		return
	_props = props
	prop = props.add_object(self, KIND, Vector3.ZERO)
	if prop != null:
		prop.skin = _cabinet_mat   # Splitter im Schrankmaterial, nicht im Schüssel-Shader (größtes Mesh)
		prop.on_destroyed = _on_prop_gone


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## "online" | "hacked" | "destroyed"
func state_name() -> String:
	match state:
		State.HACKED:
			return "hacked"
		State.DESTROYED:
			return "destroyed"
	return "online"


## "POLICE HQ", "HIDEOUT", "BARRACKS", "TEMPLE", "SYNDICATE HQ"
func short_name() -> String:
	return String(SHORT_NAMES.get(faction, faction.to_upper() + " HQ"))


## Hackbar: online, im Baum, und das Dach ist erreichbar (Meta "radar_hackable" am HQ-Körper, interiors.enable_roof).
func can_hack() -> bool:
	if state != State.ONLINE or not is_inside_tree() or faction == PLAYER_KEY:
		return false   # das eigene Radar hackt man nicht
	if _host != null and is_instance_valid(_host) and _host.has_meta("radar_hackable"):
		return bool(_host.get_meta("radar_hackable"))
	return true


## Hack abgeschlossen: dauerhaft HACKED. Nur aus ONLINE.
func hack(agent: Node3D) -> void:
	if state != State.ONLINE:
		return
	state = State.HACKED
	hack_progress = 1.0
	hacked_by = agent
	_hacking = false
	_show_hacked()
	state_changed.emit(self)


## Läuft gerade ein Hack (Bildschirm in Hack-Farbe)? Nur Optik, ändert keinen Zustand.
func set_hacking(on: bool) -> void:
	if state != State.ONLINE or on == _hacking:
		return
	_hacking = on
	if _screen != null:
		_screen.material_override = _glow(HACK_COLOR if on else faction_color, SCREEN_HACKING if on else SCREEN_ENERGY)


## Standplatz auf dem Dachdeck (Welt). Ein Meta "radar_spot" (lokal zum HQ-Körper) am HQ-Körper sticht die Vorgabe.
func hack_spot() -> Vector3:
	if _host == null or not is_instance_valid(_host) or not _host.is_inside_tree():
		return _local_foot + Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, HACK_REACH)   # ohne Baum: lokal zum HQ
	if _host.has_meta("radar_spot"):
		var spot: Variant = _host.get_meta("radar_spot")
		if spot is Vector3:
			return _host.to_global(spot)
	return _host.to_global(_local_foot + Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, HACK_REACH))


## Fußpunkt (Welt) – für ScanLaser und Zielmarker; bleibt auch nach dem Umkippen der Stand des Radars.
func scan_base() -> Vector3:
	if _host == null or not is_instance_valid(_host) or not _host.is_inside_tree():
		return _local_foot
	return _host.to_global(_local_foot)


func scan_height() -> float:
	return HEIGHT


## Sprengen (HQ selbst zerstört): über props.damage mit explosive = true, damit es kippt und brennt wie bei einer
## Explosion. Ohne props-Eintrag nur der Zustand.
func kill() -> void:
	if state == State.DESTROYED:
		return
	if prop != null and _props != null and is_instance_valid(_props):
		var away := global_basis.x if is_inside_tree() else Vector3.RIGHT
		_props.damage(prop, 100000.0, scan_base() + Vector3.UP * HEIGHT * 0.5, away, true)
	if state != State.DESTROYED:
		_mark_destroyed(not is_visible_in_tree())


# ==============================================================================
#  ZUSTÄNDE
# ==============================================================================

## props.gd: Zerstört (buried = false) oder unter einem Einsturz begraben (true).
func _on_prop_gone(buried: bool) -> void:
	_mark_destroyed(buried)


func _mark_destroyed(silent: bool) -> void:
	if state == State.DESTROYED:
		return
	state = State.DESTROYED
	_hacking = false
	_stop_sputter()
	_lamp_off()
	if _dish_mat != null:
		_dish_mat.set_shader_parameter("parked", 1.0)
		_dish_mat.set_shader_parameter("droop", 1.0)
		_dish_mat.set_shader_parameter("scorch", 1.0)
	# Begraben oder unsichtbar: nur der Zustand. Sonst brennt der Fuß aus und ein Brandfleck bleibt.
	if not silent and _host != null and is_instance_valid(_host) and _host.is_inside_tree():
		Fx.fire(_host, _local_foot + Vector3.UP * 0.2, 0.55, 40.0, false, true)
		Fx.scorch(_host, _host.to_global(_local_foot), 1.2)
	state_changed.emit(self)


func _show_hacked() -> void:
	_lamp_off()
	if _band != null:
		_band.material_override = _glow(faction_color, BAND_HACKED)
	if _screen != null:
		_screen.material_override = _glow(HACK_COLOR, SCREEN_ENERGY)
	if _dish_mat != null:
		var tween := create_tween()
		tween.tween_method(_set_dish_blend, 0.0, 1.0, DROOP_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Einmaliger Entladungsblitz – deckt das Einrasten der Schüssel auf den Parkwinkel
	if is_visible_in_tree():
		var head := to_global(Vector3(0.0, PIVOT_Y, 0.0))
		Fx.flash(self, head, HACK_COLOR, 4.0, 6.0, 0.35)
		Fx.sparks(self, head, HACK_COLOR, 18, 5.0)
		Fx.sparks(self, to_global(SPARK_POINTS[1]), HACK_COLOR, 10, 3.5)
		Fx.lightning(self, head, to_global(SPARK_POINTS[3]), HACK_COLOR, 0.25, 2, 0.06)
	_sputter = Timer.new()
	_sputter.name = "Sputter"
	_sputter.wait_time = SPUTTER_FAST
	_sputter.timeout.connect(_on_sputter)
	add_child(_sputter)
	_sputter.start()


func _set_dish_blend(t: float) -> void:
	if _dish_mat == null or state == State.DESTROYED:
		return
	_dish_mat.set_shader_parameter("parked", t)
	_dish_mat.set_shader_parameter("droop", t)


## Gehackt: ab und zu Funken an festen Stellen (Timer, kein _process).
func _on_sputter() -> void:
	if state != State.HACKED:
		_stop_sputter()
		return
	_sputter_count += 1
	if _sputter_count == SPUTTER_FAST_COUNT and _sputter != null:
		_sputter.wait_time = SPUTTER_SLOW
	if is_visible_in_tree():
		Fx.sparks(self, to_global(SPARK_POINTS[_sputter_count % SPARK_POINTS.size()]), HACK_COLOR, 8, 3.0)


func _stop_sputter() -> void:
	if _sputter != null and is_instance_valid(_sputter):
		_sputter.stop()
		_sputter.queue_free()
	_sputter = null


## Blinklicht dauerhaft aus: Meta für den LightAnimator und sofort dunkel.
func _lamp_off() -> void:
	if _beacon != null and is_instance_valid(_beacon):
		_beacon.set_meta("blink_enabled", false)
		_beacon.visible = false
	if _beacon_light != null and is_instance_valid(_beacon_light):
		_beacon_light.visible = false


# ==============================================================================
#  BAU
# ==============================================================================

## Materialien je Radar (keine statischen Caches – Absturz beim Beenden). Wie material_library.make/emissive.
static func _plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return mat


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := _plain(Color.BLACK, 0.5, 0.0)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Schüssel samt Joch, Speisearm und Horn als EIN ArrayMesh. Ursprung = Drehpunkt (Mastspitze), die Schüssel
## schaut nach lokal +Z und DISH_TILT nach oben. Je Aufruf neu gebaut (kein statischer Cache).
static func _dish_mesh() -> ArrayMesh:
	var shape := DishShape.new()
	var axis := Vector3(0.0, sin(DISH_TILT), cos(DISH_TILT))
	shape.dish(axis * 0.12, axis, DISH_RADIUS, DISH_DEPTH, 14)
	var side_axis := axis.cross(Vector3.UP).normalized()
	var along := Basis(side_axis, axis, side_axis.cross(axis))   # lokales +Y = Schüsselachse
	shape.box(Vector3.ZERO, Vector3(0.24, 0.2, 0.24))                       # Joch
	shape.box(axis * 0.5, Vector3(0.05, 0.8, 0.05), along)                  # Speisearm
	shape.box(axis * 0.92, Vector3(0.16, 0.14, 0.16), along)                # Horn
	shape.box(-axis * 0.12 + Vector3(0.0, -0.05, 0.0), Vector3(0.34, 0.1, 0.12), along)   # Gegengewicht
	return shape.commit()


## Dreiecks-Sammler für die Schüssel – tri/quad/box/dish aus barracks.gd (Shape), flach schattiert.
class DishShape:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		if n.dot(outward) < 0.0:
			var swap := b
			b = c
			c = swap
			n = -n
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		normals.append(n)
		normals.append(n)
		normals.append(n)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		tri(a, b, c, outward)
		tri(a, c, d, outward)

	## Quader um center; rot dreht ihn um seine Mitte.
	func box(center: Vector3, size: Vector3, rot := Basis.IDENTITY) -> void:
		var h := size / 2.0
		for axis in 3:
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			for side: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = side
				var du := Vector3.ZERO
				du[a1] = h[a1]
				var dv := Vector3.ZERO
				dv[a2] = h[a2]
				var c := n * h[axis]
				quad(center + rot * (c - du - dv), center + rot * (c + du - dv), center + rot * (c + du + dv),
					center + rot * (c - du + dv), rot * n)

	## Flache Parabolschüssel: pivot = Scheitel, axis = Blickrichtung der Schüssel (nicht senkrecht).
	func dish(pivot: Vector3, axis: Vector3, radius: float, depth: float, sides: int) -> void:
		var y := axis.normalized()
		var x := y.cross(Vector3.UP).normalized()
		var rot := Basis(x, y, x.cross(y))
		var fractions: Array[float] = [0.0, 0.4, 0.72, 1.0]
		for ring in fractions.size() - 1:
			var r0 := radius * fractions[ring]
			var r1 := radius * fractions[ring + 1]
			var h0 := depth * fractions[ring] * fractions[ring]
			var h1 := depth * fractions[ring + 1] * fractions[ring + 1]
			for i in sides:
				var a0 := TAU * float(i) / float(sides)
				var a1 := TAU * float(i + 1) / float(sides)
				var p00 := pivot + rot * Vector3(cos(a0) * r0, h0, sin(a0) * r0)
				var p01 := pivot + rot * Vector3(cos(a1) * r0, h0, sin(a1) * r0)
				var p10 := pivot + rot * Vector3(cos(a0) * r1, h1, sin(a0) * r1)
				var p11 := pivot + rot * Vector3(cos(a1) * r1, h1, sin(a1) * r1)
				quad(p00, p10, p11, p01, y)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
