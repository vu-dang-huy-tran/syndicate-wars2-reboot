extends RefCounted
## world_environment_builder.gd – Nachtstimmung: dunkler Hintergrund, Mondlicht, Nebel, Glow, SSAO, SSIL,
## Reflexionen,
## Echtzeit-Globalbeleuchtung (SDFGI) und Bodennebel.
## Liefert das Environment zurück, damit die Helligkeit zur Laufzeit angepasst werden kann.

const Config = preload("res://scripts/config.gd")
const ColorLut = preload("res://scripts/render/color_lut.gd")
const REFLECTION_SKY_SHADER := preload("res://shaders/reflection_sky.gdshader")


## TAGESZEIT DER MISSION (world.dusk, Nutzer 2026-10-27: „im Editor kann ich die Beleuchtung einstellen von Sonnenuntergang bis
## tief nachts“): 0 = tiefe Nacht (das bisherige Bild), 1 = Sonnenuntergang. Gemischt werden Himmel, Umgebungslicht, Mond →
## tief stehende Sonne (Farbe, Stärke, Winkel), Dunst, Nebel und Belichtung – Neon, Fenster und Laternen bleiben, wie sie sind.
const NIGHT_BG := Color(0.01, 0.01, 0.025)
const DUSK_BG := Color(0.3, 0.16, 0.2)
const NIGHT_AMBIENT := Color(0.3, 0.36, 0.55)
const DUSK_AMBIENT := Color(0.6, 0.54, 0.52)
const NIGHT_FOG := Color(0.09, 0.075, 0.16)
const DUSK_FOG := Color(0.26, 0.19, 0.18)
const NIGHT_MOON := Color(0.45, 0.5, 0.85)
const DUSK_SUN := Color(1.0, 0.58, 0.32)
const NIGHT_HAZE := Color(0.6, 0.55, 0.8)
const DUSK_HAZE := Color(0.82, 0.66, 0.62)
const DUSK_AMBIENT_GAIN := 1.6      # Umgebungslicht bei 1 = AMBIENT_LIGHT_ENERGY × (1 + das)
const DUSK_SUN_ENERGY := 1.7        # Sonne bei 1 (Mond: Config.MOON_ENERGY)
const DUSK_EXPOSURE_GAIN := 0.2


static func build(parent: Node, dusk := 0.0) -> Environment:
	# VERFALL: Gesamtstaerke des Schmutzes auf Fassaden, Strassen und Daechern (Shader-Global, siehe Config.DECAY)
	var env := Environment.new()
	var decay := Config.DECAY
	RenderingServer.global_shader_parameter_set("sw2_decay", decay)
	env.set_meta("sw2_decay", decay)
	# LICHTSPUREN auf nasser Straße (shaders/street_gloss.gdshaderinc): Stärke und Form, siehe Config.WET_LIGHT_STREAKS
	var gloss := Config.WET_LIGHT_STREAK_STRENGTH if Config.WET_LIGHT_STREAKS else 0.0
	RenderingServer.global_shader_parameter_set("sw2_gloss", gloss)
	env.set_meta("sw2_gloss", gloss)
	RenderingServer.global_shader_parameter_set("sw2_gloss_tune", Vector4(Config.WET_LIGHT_STREAK_POOL,
		Config.WET_LIGHT_STREAK_FILM, Config.WET_LIGHT_STREAK_WIDTH, Config.WET_LIGHT_STREAK_WAVE))
	# NASSE WAGEN (shaders/car_wet.gdshaderinc): Formwerte hier, Nässe und Stärke führt material_library.set_street_wetness
	# nach. Anfangsstand wie die Straße: das Wetter startet nass (weather._wetness 1.0), siehe Config.WET_CARS.
	RenderingServer.global_shader_parameter_set("sw2_wet_tune", Vector4(Config.WET_CAR_BEADS, Config.WET_CAR_RIVULETS,
		Config.WET_CAR_REFLECTION, Config.WET_CAR_DROP_LIGHT))
	RenderingServer.global_shader_parameter_set("sw2_wet_far", Config.WET_CAR_FAR)   # Fernbild: Wasserlachen ab rund Zoom 16
	RenderingServer.global_shader_parameter_set("sw2_wet", Vector4(1.0, 1.0, Config.WET_CAR_PAINT if Config.WET_CARS else 0.0,
		Config.WET_CAR_GLASS if Config.WET_CARS else 0.0))
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.36, 0.55)
	env.ambient_light_energy = Config.AMBIENT_LIGHT_ENERGY
	# Spiegelquelle: Neon-Skyline statt Hintergrundfarbe (siehe Config.REFLECTION_SKY). Der Hintergrund bleibt
	# die Farbe – der Himmel ist nur die Radiance-Map für nasse Straßen und Glas.
	if Config.REFLECTION_SKY:
		var sky := Sky.new()
		var sky_material := ShaderMaterial.new()
		sky_material.shader = REFLECTION_SKY_SHADER
		sky_material.set_shader_parameter("brightness", Config.REFLECTION_SKY_BRIGHTNESS)
		sky.sky_material = sky_material
		sky.radiance_size = Sky.RADIANCE_SIZE_128
		sky.process_mode = Sky.PROCESS_MODE_QUALITY  # einmalig gerendert, danach umsonst
		env.sky = sky
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	else:
		env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = Config.BRIGHTNESS

	# Screen-Space-Reflexionen -> nasse Straßen spiegeln die Neonlichter
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2

	# Globalbeleuchtung -> leuchtende Materialien (Neon, Fenster, Holos) färben ihre Umgebung
	if Config.GLOBAL_ILLUMINATION:
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = false  # aus: unter Vulkan dunkler Keil mit Kante auf dem Gehweg; D3D12 liest die Occlusion-Kanäle vertauscht (Engine), Bild dort kaum anders
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.25
		env.sdfgi_energy = 1.6
		env.sdfgi_bounce_feedback = 0.6
		env.sdfgi_read_sky_light = false

	# Ambient Occlusion -> Kontaktschatten an Hauskanten
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.6  # im dunklen Bild tragen Kontaktschatten mehr als Grundhelligkeit

	# Feines indirektes Licht im Bildraum: Neon färbt die Wand daneben, die Laterne den Bordstein.
	# SDFGI ist dafür zu grob (0,25 m Zellen). Ersetzt die Füll-Rundumlichter der Laternen.
	env.ssil_enabled = Config.SSIL
	env.ssil_intensity = Config.SSIL_INTENSITY
	env.ssil_radius = Config.SSIL_RADIUS
	env.ssil_normal_rejection = 0.4  # keine Abstrahlung von Flächen, die fast gleich ausgerichtet sind

	# Glow -> Leuchtreklamen und Fenster "strahlen". Entscheidend ist die Schwelle: darunter blüht nichts.
	# Additiv statt Screen, weil Screen gegen Weiß sättigt und die Neonfarbe im Schein verschluckt.
	env.glow_enabled = true
	env.glow_hdr_threshold = Config.GLOW_THRESHOLD
	env.glow_hdr_scale = Config.GLOW_SCALE
	env.glow_intensity = Config.GLOW_INTENSITY
	env.glow_strength = Config.GLOW_STRENGTH
	env.glow_bloom = 0.0  # hebt sonst auch alles unter der Schwelle mit an
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in Config.GLOW_LEVELS.size():
		env.set_glow_level(i, Config.GLOW_LEVELS[i])  # Index 0 = "glow_levels/1" im Editor

	# Leichter violetter Dunst
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.075, 0.16)
	env.fog_density = 0.008  # die Ferne soll verschlucken, nicht aufhellen
	env.fog_sky_affect = 0.0

	# Volumetrischer Nebel -> Lichtkegel um Neonlichter (nur Forward+)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.007
	env.volumetric_fog_albedo = Color(0.7, 0.7, 0.9)
	env.volumetric_fog_emission = Color(0.03, 0.02, 0.06)
	env.volumetric_fog_ambient_inject = 0.3
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_gi_inject = 1.0  # Nebel nimmt das farbige GI-Licht auf
	# Feineres Nebel-Raster, gleichmäßig über die Tiefe verteilt: die Kamera schaut aus 40–110 m
	# auf die Stadt, die Standard-Verteilung verschwendet ihre Auflösung direkt vor der Linse.
	env.volumetric_fog_length = 130.0
	env.volumetric_fog_detail_spread = 1.0
	RenderingServer.environment_set_volumetric_fog_volume_size(Config.FOG_VOLUME_RESOLUTION, Config.FOG_VOLUME_DEPTH)
	if Config.GROUND_HAZE:
		_add_ground_haze(parent)

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.18
	env.adjustment_saturation = 1.12  # die Sättigung kommt aus der Palette, nicht aus dem Regler
	if Config.COLOR_LUT:
		env.adjustment_color_correction = ColorLut.build(Config.LUT_STRENGTH)

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)

	# Kühles, schwaches Mondlicht
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-60.0, -40.0, 0.0)
	moon.light_color = Color(0.45, 0.5, 0.85)
	moon.light_energy = Config.MOON_ENERGY
	# Keller und Tunnel (Config.UNDERGROUND_VISUAL_LAYER) bekommen NIE Mondlicht – unter der Erde, unabhängig vom Schalter
	# darunter. SURFACE_LIGHT_MASK = alle 20 Sichtebenen ohne den Untergrund.
	moon.light_cull_mask = Config.SURFACE_LIGHT_MASK
	if Config.INTERIOR_NO_MOON:
		# Innenräume liegen auf einer eigenen Sichtebene (building_interiors._set_interior_layer), die der
		# Mond auslässt. Sonst flutet sein kühles Licht jede aufgeschnittene Etage: Die Hülle wirft beim
		# Aufschneiden keine Schatten mehr, und eine Decke hat die Etage nicht. Figuren bleiben beleuchtet.
		moon.light_cull_mask = Config.SURFACE_LIGHT_MASK & ~(1 << (Config.INTERIOR_VISUAL_LAYER - 1))
	moon.shadow_enabled = true
	moon.shadow_blur = 1.5
	moon.directional_shadow_max_distance = 120.0
	parent.add_child(moon)
	apply_dusk(parent, env, dusk)
	return env


## Tageszeit setzen (auch später: Editor-Regler). dusk 0..1, siehe Kopf.
static func apply_dusk(parent: Node, env: Environment, dusk: float) -> void:
	var t := clampf(dusk, 0.0, 1.0)
	if env != null:
		env.background_color = NIGHT_BG.lerp(DUSK_BG, t)
		env.ambient_light_color = NIGHT_AMBIENT.lerp(DUSK_AMBIENT, t)
		env.ambient_light_energy = Config.AMBIENT_LIGHT_ENERGY * (1.0 + DUSK_AMBIENT_GAIN * t)
		env.fog_light_color = NIGHT_FOG.lerp(DUSK_FOG, t)
		env.volumetric_fog_albedo = Color(0.7, 0.7, 0.9).lerp(Color(0.9, 0.8, 0.75), t)
		env.volumetric_fog_emission = Color(0.03, 0.02, 0.06).lerp(Color(0.05, 0.035, 0.035), t)
		env.tonemap_exposure = Config.BRIGHTNESS * (1.0 + DUSK_EXPOSURE_GAIN * t)
		# Menü-Prüfung 2026-11-16: Die Regler Exposure/Base brightness (graphics_settings) rechnen als FAKTOR auf diese Werte,
		# statt die Dämmerung absolut zu überschreiben – deshalb hier merken, was die Welt gebaut hat
		env.set_meta("sw2_world_exposure", env.tonemap_exposure)
		env.set_meta("sw2_world_ambient", env.ambient_light_energy)
	if parent == null:
		return
	var moon := parent.get_node_or_null("Moon") as DirectionalLight3D
	if moon != null:
		moon.light_color = NIGHT_MOON.lerp(DUSK_SUN, t)
		moon.light_energy = lerpf(Config.MOON_ENERGY, DUSK_SUN_ENERGY, t)
		moon.rotation_degrees = Vector3(lerpf(-60.0, -16.0, t), lerpf(-40.0, -70.0, t), 0.0)   # die Sonne steht tief
	var haze := parent.get_node_or_null("GroundHaze") as FogVolume
	if haze != null and haze.material is FogMaterial:
		(haze.material as FogMaterial).albedo = NIGHT_HAZE.lerp(DUSK_HAZE, t)


## Dichter Dunst in Bodennähe über der ganzen Stadt, nach oben hin auslaufend.
static func _add_ground_haze(parent: Node) -> void:
	var haze_material := FogMaterial.new()
	haze_material.density = 0.05
	haze_material.albedo = Color(0.6, 0.55, 0.8)
	haze_material.emission = Color(0.01, 0.005, 0.02)
	haze_material.height_falloff = 0.5
	var haze := FogVolume.new()
	haze.name = "GroundHaze"
	haze.size = Vector3(Config.city_size(), 8.0, Config.city_size())   # kleinere Stadt einer Mission (city_size.gd)
	haze.position = Vector3(0.0, 3.0, 0.0)
	haze.material = haze_material
	parent.add_child(haze)
