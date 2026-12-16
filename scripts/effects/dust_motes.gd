extends RefCounted
## dust_motes.gd – Schwebestaub: langsam treibende, winzige Teilchen um den Kamera-Pivot. Sie machen die Luft
## sichtbar – Lichtkegel, Volumennebel und Neon bekommen etwas, worin sie sich zeigen. An camera_rig hängen,
## damit der Staub der Kamera folgt (wie der Regen).
##
## Größe gegen die Renderauflösung gerechnet: bei Zoom 45 und FOV 40 ist ein Bildpunkt ~3,6 cm, ein Teilchen
## von 5–9 cm also 1–3 Bildpunkte. Kleiner, und das Bayer-Dithering der Palette frisst es.
## Helligkeit ~0,9 bleibt unter der Glow-Schwelle (1,6): 350 blühende Punkte wären Schneegestöber.
##
## FALLE 1 (gesehen 2026-09-23): Ohne `billboard_keep_scale` verwirft Godots Partikel-Billboard JEDE
## Skalierung (scale_min/max, scale_curve) – die Teilchen waren 1 m groß, egal was eingestellt war.
## FALLE 2 (gesehen 2026-09-23): Das Emissionsvolumen darf NICHT bis zur Kamera reichen. Die Kamera steht bei
## Zoom 45 rund 34 m hoch; ein 14-cm-Teilchen fünf Meter vor der Linse ist 35 Bildpunkte groß, liegt außerhalb
## der Schärfeebene und wird von der Tiefenschärfe zu einer orangen Unschärfekugel verwaschen – bei 350
## Stück ein Bokeh-Gewitter. Deshalb bleibt der Staub in Bodennähe (0–8 m), mindestens 25 m unter der Kamera.

const Config = preload("res://scripts/config.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")

const COLOR := Color(0.85, 0.9, 1.0, 0.45)  # neutral-kühl, nimmt die Neonfarbe der Umgebung an


static func build(parent: Node3D) -> GPUParticles3D:
	var motes := GPUParticles3D.new()
	motes.name = "DustMotes"
	motes.amount = Config.DUST_MOTE_COUNT
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.position = Vector3(0.0, 4.0, 0.0)
	motes.visibility_aabb = AABB(Vector3(-45.0, -12.0, -45.0), Vector3(90.0, 40.0, 90.0))
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26.0, 4.0, 26.0)  # Bodennähe, siehe Falle oben
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0.06, -0.03, 0.04)  # kaum Schwerkraft, ein Hauch Wind
	pm.damping_min = 0.0
	pm.damping_max = 0.1
	pm.scale_min = 0.05
	pm.scale_max = 0.09
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.12
	# Ein- und ausblenden, damit Teilchen nicht aufpoppen
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	motes.process_material = pm

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true  # sonst ist jedes Teilchen 1 m groß (Falle 1)
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = COLOR
	mat.albedo_texture = ProceduralTextures.soft_circle()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	motes.draw_pass_1 = quad
	parent.add_child(motes)
	return motes
