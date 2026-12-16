extends Node3D
## searchlights.gd – Suchscheinwerfer an Straßenecken, die langsam über den Nachthimmel schwenken.
## Die Lichtkegel werden erst im volumetrischen Nebel sichtbar und streifen dabei über die Fassaden.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")

const SEED_OFFSET := 7001     # eigener Zufall, damit sich die Stadt nicht verschiebt
const BEAM_RANGE := 140.0
const BEAM_ANGLE := 4.0
const BEAM_ENERGY := 40.0
const BEAM_FOG_ENERGY := 6.0
const BEAM_LENGTH := 90.0      # sichtbarer Kegel (Mesh)
const COLORS := [Color(0.85, 0.9, 1.0), Color(0.6, 0.85, 1.0), Color(1.0, 0.55, 0.9)]


class Beam:
	var pivot: Node3D
	var yaw_base: float
	var yaw_amplitude: float
	var pitch_base: float
	var speed: float
	var phase: float


var _beams: Array[Beam] = []
var _time := 0.0


func _init() -> void:
	name = "Searchlights"


func spawn(ctx: BuildContext, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.CITY_SEED + SEED_OFFSET
	var half_blocks := Config.half_blocks()
	var corner := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + 1.2  # auf der Gehwegecke
	for i in count:
		var cross := Vector3(rng.randi_range(-half_blocks, half_blocks - 1) + 0.5, 0.0,
			rng.randi_range(-half_blocks, half_blocks - 1) + 0.5) * Config.BLOCK_SPACING
		var pos := cross + Vector3(corner * signf(rng.randf() - 0.5), 0.0, corner * signf(rng.randf() - 0.5))
		# GELÄNDE: auf die Gehwegecke dort – der Sockel steckt wie früher 0,1 m im Gehweg (ohne Gelände y = 0)
		if Terrain.active:
			pos.y = Terrain.ground_at(pos.x, pos.z) - Config.SIDEWALK_HEIGHT
		_add(i, pos, rng, ctx.materials)
	_process(0.0)


## FREIE KARTE (Nutzer 2026-10-28: „Stadt nicht lebendig genug“): Scheinwerfer an vorgegebenen Gehwegpunkten (main wählt sie
## neben Straßenlaternen), eigener Würfel aus seed – das Raster-spawn würfelte Kreuzungen des Rasters.
func spawn_at(materials, points: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var i := 0
	for pos: Vector3 in points:
		_add(i, pos, rng, materials)
		i += 1
	_process(0.0)


func _add(i: int, pos: Vector3, rng: RandomNumberGenerator, materials) -> void:
	# Sockel mit leuchtendem Scheinwerferkopf
	var base := Node3D.new()
	base.name = "Searchlight_%d" % i
	base.position = pos
	add_child(base)
	base.add_child(MeshFactory.instance(MeshFactory.cylinder(0.45, 0.6), materials.metal, Vector3(0.0, 0.3, 0.0)))

	var beam := Beam.new()
	beam.pivot = Node3D.new()
	beam.pivot.position = Vector3(0.0, 0.9, 0.0)
	base.add_child(beam.pivot)
	beam.pivot.add_child(MeshFactory.instance(MeshFactory.cylinder(0.35, 0.5), materials.metal, Vector3.ZERO))
	var color: Color = COLORS[rng.randi() % COLORS.size()]
	var lens := MeshFactory.instance(MeshFactory.cylinder(0.3, 0.05), materials.emissive(color, 12.0), Vector3(0.0, 0.0, -0.27), false)
	lens.rotation_degrees.x = 90.0
	beam.pivot.add_child(lens)

	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = BEAM_ENERGY
	light.light_volumetric_fog_energy = BEAM_FOG_ENERGY
	light.spot_range = BEAM_RANGE
	light.spot_angle = BEAM_ANGLE
	light.spot_attenuation = 0.3
	light.light_cull_mask = Config.SURFACE_LIGHT_MASK   # KELLER: Strahl reicht BEAM_RANGE – nie in den Untergrund
	light.position = Vector3(0.0, 0.0, -0.3)
	beam.pivot.add_child(light)

	# Sichtbarer Kegel: CylinderMesh entlang -Z, Spitze am Scheinwerfer
	var cone := CylinderMesh.new()
	cone.top_radius = tan(deg_to_rad(BEAM_ANGLE)) * BEAM_LENGTH  # oben = weites Ende (nach Drehung bei -Z)
	cone.bottom_radius = 0.3
	cone.height = BEAM_LENGTH
	cone.cap_top = false
	cone.cap_bottom = false
	var cone_material := ShaderMaterial.new()
	cone_material.shader = BEAM_SHADER
	cone_material.set_shader_parameter("beam_color", color)
	var cone_instance := MeshInstance3D.new()
	cone_instance.mesh = cone
	cone_instance.material_override = cone_material
	cone_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cone_instance.rotation_degrees.x = -90.0  # Zylinder-Achse Y -> -Z
	cone_instance.position = Vector3(0.0, 0.0, -0.3 - BEAM_LENGTH / 2.0)
	beam.pivot.add_child(cone_instance)

	beam.yaw_base = rng.randf_range(0.0, TAU)
	beam.yaw_amplitude = rng.randf_range(0.6, 1.4)
	beam.pitch_base = deg_to_rad(rng.randf_range(55.0, 70.0))
	beam.speed = rng.randf_range(0.12, 0.25)
	beam.phase = rng.randf_range(0.0, TAU)
	_beams.append(beam)


func _process(delta: float) -> void:
	_time += delta
	for beam in _beams:
		var t := _time * beam.speed + beam.phase
		beam.pivot.rotation = Vector3(
			beam.pitch_base + sin(t * 1.7) * 0.15,  # nach oben geneigt, leicht nickend
			beam.yaw_base + sin(t) * beam.yaw_amplitude,
			0.0)
