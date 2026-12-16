extends Node3D
## supply_beacon.gd – BAKE EINER NACHSCHUB-KISTE. ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 4 und 7 (Trupp PARTIE).
## REINE ANZEIGE in BEIDEN Rollen: MatchOnslaught legt sie beim Host und beim Mitspieler gleich an (Mitspieler aus o_ev "crate").
## Am Beampunkt steht eine Versorgungskiste (dunkles Metall, goldene Leuchtbänder, Deckellampe), darüber eine goldene Lichtsäule
## mit Verlauf (unten hell, oben aus), am Boden ein langsam atmender Ring und EIN Licht – beim Bau angelegt, danach nur Helligkeit
## und Sichtbarkeit (nie ein Licht je Bild neu). Lebensdauer setup(life_s) (Vorgabe CRATE_LIFE_S 75 s), die letzten BLINK_S 10 s
## blinken Säule, Ring, Lampe und Licht, dann räumt sich die Bake selbst ab. Die Fundstücke legt weapon_drops (gewöhnliche Drops,
## Aufheben/Strg+Klick/Abgleich wie immer) – die Bake hat keine Logik, keine Kollision, kein Netz, keine Zufallszahl.
## beam(): RÜCKFALL OHNE SHUTTLE (Kiste direkt am Punkt) – Säule aus dem Himmel, Aufblühen und Bodenring im Teleport-Look wie
## dropship._materialize (eigener Code über Fx, dropship.gd bleibt unberührt), Teleport-Klang; die Kiste erscheint im Strahl.
## Kosten: ein _process mit wenigen Zuweisungen je Bake; Meshes und Materialien statisch geteilt. stats() für den Prüfstand.

const Fx = preload("res://scripts/combat/fx.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Config = preload("res://scripts/config.gd")

const NODE_PREFIX := "SupplyBeacon"
const LIFE_S := 75.0                 # Vorgabe = OnslaughtPlan.CRATE_LIFE_S (MatchOnslaught reicht den Planwert durch)
const BLINK_S := 10.0                # die letzten Sekunden blinkend
const BLINK_HZ := 3.0
const GOLD := Color(1.0, 0.76, 0.28)
const GOLD_DEEP := Color(1.0, 0.62, 0.18)
const BEAM_COLOR := Color(0.62, 0.90, 1.0)                           # Spiegel von dropship.BEAM_COLOR (Teleport-Look)
const BEAM_SOUND := "res://audio/sfx/combat/time_machine.wav"       # Spiegel von dropship.BEAM_SOUND
# Lichtsäule: Faden + Hof, je ein offener Zylinder mit Verlauf (Vertex-Alpha 1 unten → 0 oben), additiv und unbeleuchtet
const COLUMN_H := 26.0
const CORE_R := 0.14
const CORE_ENERGY := 1.25            # · Alpha 0,6 – knapp über der Glow-Schwelle, nur am Fuß (Verlauf)
const CORE_ALPHA := 0.6
const HALO_R := 0.5
const HALO_ENERGY := 0.55
const HALO_ALPHA := 0.2
const COLUMN_SEGMENTS := 12
# Kiste (Maße in m): Körper, zwei Leuchtbänder, Deckellampe
const CRATE_SIZE := Vector3(1.1, 0.62, 0.72)
const BAND_W := 0.07
const BAND_ENERGY := 2.2
const LAMP_SIZE := Vector3(0.34, 0.06, 0.2)
const LAMP_ENERGY := 3.0
# Bodenring
const RING_R := 1.5
const RING_ENERGY := 1.6
const RING_ALPHA := 0.55
const PULSE_HZ := 0.7
# das EINE Licht
const LIGHT_ENERGY := 1.2
const LIGHT_RANGE := 7.0
const LIGHT_Y := 1.4
# Rückfall-Beam (ohne Shuttle)
const BEAM_SKY_H := 34.0
const BEAM_WIDTH := 0.12
const BEAM_LIFE := 0.9
const BEAM_REVEAL_S := 0.35          # so lange nach beam() ist die Kiste noch unsichtbar (sie erscheint im Strahl)

static var _column_mesh: ArrayMesh = null
static var _mats := {}               # Name -> Material (geteilt; die Bake ändert keine Materialien, sie blinkt über visible)
static var _built := 0
static var _beams := 0
static var _alive := 0

var crate_id := 0                    # Kennung der Kiste (MatchOnslaught; 0 = keine)
var _life := LIFE_S
var _age := 0.0
var _pos := Vector3.ZERO
var _sfx = null
var _crate: Node3D = null
var _blinkers: Array[Node3D] = []    # blinken in den letzten BLINK_S
var _ring: MeshInstance3D = null
var _light: OmniLight3D = null
var _reveal_at := 0.0
var _blink_state := true
var _counted := false


func _init() -> void:
	name = NODE_PREFIX
	top_level = true


## Bake an pos (Weltpunkt am Boden) für life_s Sekunden; sfx (sound_effects, darf null sein) nur für den Klang von beam().
## Vor oder nach add_child aufrufbar.
func setup(pos: Vector3, life_s := LIFE_S, sfx = null, id := 0) -> void:
	_pos = pos
	_life = maxf(life_s, 1.0)
	_sfx = sfx
	crate_id = id
	if is_inside_tree():
		global_position = _pos


func _ready() -> void:
	global_position = _pos
	_build()
	_built += 1
	_alive += 1
	_counted = true


func _exit_tree() -> void:
	if _counted:
		_counted = false
		_alive = maxi(0, _alive - 1)


## Restzeit in s (0 = gleich weg)
func left_s() -> float:
	return maxf(0.0, _life - _age)


## Sofort abräumen (MatchOnslaught: crate_gone vom Host, Ende der Partie)
func expire() -> void:
	if is_queued_for_deletion():
		return
	queue_free()


## RÜCKFALL OHNE SHUTTLE: Säule aus dem Himmel, Aufblühen, Bodenring (Teleport-Look wie dropship._materialize), Klang – die
## Kiste wird erst nach BEAM_REVEAL_S sichtbar, sie „erscheint im Strahl“.
func beam() -> void:
	_beams += 1
	var at := _pos
	_reveal_at = _age + BEAM_REVEAL_S
	if _crate != null:
		_crate.visible = false
	Fx.column(self, at, BEAM_SKY_H, BEAM_COLOR, BEAM_WIDTH, BEAM_LIFE)
	Fx.column(self, at, 2.6, BEAM_COLOR, 0.15, 0.45)
	Fx.sphere(self, at + Vector3.UP * 0.55, 0.15, 0.7, BEAM_COLOR, 0.4, 1.2)
	Fx.ring(self, at, 0.2, 2.2, BEAM_COLOR, 0.6, 0.1)
	if _sfx != null and is_instance_valid(_sfx) and (_sfx as Object).has_method("play_file_at"):
		(_sfx as Object).call("play_file_at", BEAM_SOUND, at, 0.06, -4.0)


## Prüfstand: {"age", "left_s", "beamed"} dieser Bake und die Summen aller Baken
func stats() -> Dictionary:
	return {"id": crate_id, "age": snappedf(_age, 0.1), "left_s": snappedf(left_s(), 0.1), "built": _built, "beams": _beams,
		"alive": _alive}


## Summen aller Baken seit Programmstart (Prüfstand)
static func totals() -> Dictionary:
	return {"built": _built, "beams": _beams, "alive": _alive}


func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		set_process(false)
		return
	if _crate != null and not _crate.visible and _age >= _reveal_at:
		_crate.visible = true
		Fx.sphere(self, _pos + Vector3.UP * 0.5, 0.1, 0.55, GOLD, 0.35, 1.0)
	# Bodenring atmet (Größe), Licht folgt leicht
	var pulse := 0.5 + 0.5 * sin(_age * TAU * PULSE_HZ)
	if _ring != null:
		var r := RING_R * (0.92 + 0.12 * pulse)
		_ring.scale = Vector3(r, 1.0, r)
	var blink := true
	if _life - _age <= BLINK_S:
		blink = fmod(_age * BLINK_HZ, 1.0) < 0.55
	if blink != _blink_state:
		_blink_state = blink
		for n in _blinkers:
			if is_instance_valid(n):
				n.visible = blink
	if _light != null and blink:
		_light.light_energy = LIGHT_ENERGY * (0.85 + 0.15 * pulse)


# ==============================================================================
#  BAU (einmal je Bake; Meshes/Materialien geteilt)
# ==============================================================================

func _build() -> void:
	# Lichtsäule: Faden und Hof (Verlauf nach oben)
	var column := Node3D.new()
	column.name = "Column"
	add_child(column)
	var core := _inst(_column(), _mat("core"))
	core.scale = Vector3(CORE_R, COLUMN_H, CORE_R)
	column.add_child(core)
	var halo := _inst(_column(), _mat("halo"))
	halo.scale = Vector3(HALO_R, COLUMN_H * 0.8, HALO_R)
	column.add_child(halo)
	_blinkers.append(column)
	# Kiste: Körper, zwei Leuchtbänder rundum, Deckellampe
	_crate = Node3D.new()
	_crate.name = "Crate"
	add_child(_crate)
	var body := _inst(MeshFactory.box(CRATE_SIZE), _mat("body"))
	body.position = Vector3.UP * (CRATE_SIZE.y * 0.5)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_crate.add_child(body)
	for side: float in [-1.0, 1.0]:
		var band := _inst(MeshFactory.box(Vector3(BAND_W, CRATE_SIZE.y + 0.02, CRATE_SIZE.z + 0.02)), _mat("band"))
		band.position = Vector3(side * CRATE_SIZE.x * 0.3, CRATE_SIZE.y * 0.5, 0.0)
		_crate.add_child(band)
	var lamp := _inst(MeshFactory.box(LAMP_SIZE), _mat("lamp"))
	lamp.position = Vector3(0.0, CRATE_SIZE.y + LAMP_SIZE.y * 0.5, 0.0)
	_crate.add_child(lamp)
	_blinkers.append(lamp)
	_crate.rotation.y = fposmod(_pos.x * 0.37 + _pos.z * 0.61, TAU)   # feste, ortsabhängige Drehung (keine Zufallszahl)
	# Bodenring
	_ring = _inst(MeshFactory.torus(0.9, 1.0, 32, 6), _mat("ring"))
	_ring.position = Vector3.UP * 0.06
	_ring.scale = Vector3(RING_R, 1.0, RING_R)
	add_child(_ring)
	_blinkers.append(_ring)
	# Das EINE Licht (Lichtverwaltung lässt es über die Marke "blink" in Ruhe, wie das Beamlicht des Shuttles)
	_light = OmniLight3D.new()
	_light.name = "BeaconLight"
	_light.light_color = GOLD
	_light.light_energy = LIGHT_ENERGY
	_light.omni_range = LIGHT_RANGE
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 0.8
	_light.position = Vector3.UP * LIGHT_Y
	_light.light_cull_mask = Config.SURFACE_LIGHT_MASK
	_light.set_meta("blink", true)
	add_child(_light)
	_blinkers.append(_light)


static func _inst(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi


## Offener Einheitszylinder (Radius 1, Höhe 1, Fuß bei y 0) mit Vertex-Alpha 1 unten → 0 oben – einmal gebaut, geteilt
static func _column() -> ArrayMesh:
	if _column_mesh != null:
		return _column_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom := Color(1.0, 1.0, 1.0, 1.0)
	var top := Color(1.0, 1.0, 1.0, 0.0)
	for i in COLUMN_SEGMENTS:
		var a0 := TAU * float(i) / float(COLUMN_SEGMENTS)
		var a1 := TAU * float(i + 1) / float(COLUMN_SEGMENTS)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))
		st.set_color(bottom)
		st.add_vertex(p0)
		st.set_color(bottom)
		st.add_vertex(p1)
		st.set_color(top)
		st.add_vertex(p1 + Vector3.UP)
		st.set_color(bottom)
		st.add_vertex(p0)
		st.set_color(top)
		st.add_vertex(p1 + Vector3.UP)
		st.set_color(top)
		st.add_vertex(p0 + Vector3.UP)
	_column_mesh = st.commit()
	return _column_mesh


## Geteilte Materialien: core/halo (Säule, additiv, Vertex-Alpha), body (Kiste), band/lamp (Leuchtgold), ring (additiv)
static func _mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"core", "halo":
			var e := CORE_ENERGY if kind == "core" else HALO_ENERGY
			var a := CORE_ALPHA if kind == "core" else HALO_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.vertex_color_use_as_albedo = true
			m.albedo_color = Color(GOLD.r * e, GOLD.g * e, GOLD.b * e, a)
		"ring":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.albedo_color = Color(GOLD.r * RING_ENERGY, GOLD.g * RING_ENERGY, GOLD.b * RING_ENERGY, RING_ALPHA)
		"body":
			m.albedo_color = Color(0.15, 0.16, 0.18)
			m.metallic = 0.55
			m.roughness = 0.42
		"band", "lamp":
			var e2 := BAND_ENERGY if kind == "band" else LAMP_ENERGY
			m.albedo_color = Color(GOLD_DEEP.r * 0.4, GOLD_DEEP.g * 0.4, GOLD_DEEP.b * 0.4)
			m.emission_enabled = true
			m.emission = GOLD
			m.emission_energy_multiplier = e2
			m.roughness = 0.35
	_mats[kind] = m
	return m


## Statische Referenzen freigeben (Prüfstand/Herunterfahren; wie MeshFactory.release)
static func release() -> void:
	_column_mesh = null
	_mats.clear()
