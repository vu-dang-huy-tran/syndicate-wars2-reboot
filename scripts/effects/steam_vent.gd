extends RefCounted
## steam_vent.gd – Gullideckel mit aufsteigendem Dampf (weiche, wachsende, verblassende Partikel).
## Seit 2026-09-23 wachsen die Puffs wirklich (soft_particle mit keep_scale) – vorher blieben sie 1,2 m,
## der Dampf war kaum zu sehen. Dazu Hitzeflimmern über dem Deckel (heat_haze.gd).

const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const HeatHaze = preload("res://scripts/effects/heat_haze.gd")


static func build(parent: Node3D, pos: Vector3, materials: MaterialLibrary) -> GPUParticles3D:
	parent.add_child(MeshFactory.instance(MeshFactory.cylinder(0.45, 0.03), materials.metal, pos + Vector3(0.0, 0.015, 0.0)))

	var steam := GPUParticles3D.new()
	steam.name = "Steam"
	steam.position = pos
	steam.amount = 30
	steam.lifetime = 3.5
	steam.preprocess = 3.5
	steam.visibility_aabb = AABB(Vector3(-4.0, 0.0, -4.0), Vector3(8.0, 10.0, 8.0))
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 15.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.3, 0.2, 0.1)
	pm.angle_min = -180.0
	pm.angle_max = 180.0

	# Puffs wachsen mit der Zeit
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(1.0, 2.6))  # 0,5 m -> 3,1 m (mit 1,2-m-Quad)
	var scale_tex := CurveTexture.new()
	scale_tex.curve = curve
	pm.scale_curve = scale_tex

	# ... und blenden ein und wieder aus
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	steam.process_material = pm

	var puff := QuadMesh.new()
	puff.size = Vector2(1.2, 1.2)
	puff.material = materials.soft_particle(Color(0.55, 0.55, 0.65), true)
	steam.draw_pass_1 = puff
	parent.add_child(steam)
	HeatHaze.attach(parent, pos + Vector3(0.0, 0.3, 0.0), 2.2, 4.5)  # Hitzeflimmern über dem Gulli

	# Dichter Nebelballen über dem Gulli: fängt Laternen- und Neonlicht ein
	var haze_material := FogMaterial.new()
	haze_material.density = 0.35
	haze_material.albedo = Color(0.8, 0.8, 0.9)
	haze_material.height_falloff = 0.4
	var haze := FogVolume.new()
	haze.name = "SteamHaze"
	haze.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	haze.size = Vector3(3.5, 6.0, 3.5)
	haze.position = pos + Vector3(0.0, 2.0, 0.0)
	haze.material = haze_material
	parent.add_child(haze)
	return steam
