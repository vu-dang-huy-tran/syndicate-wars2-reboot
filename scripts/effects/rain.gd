extends RefCounted
## rain.gd – Regen: gestreckte, halbtransparente Tropfen. An die Kamera hängen, damit er ihr folgt.
## Die Stärke (amount_ratio) steuert weather.gd.
##
## AUFPRALL: Über ein GPUParticlesCollisionHeightField3D wissen die Tropfen, wo Boden, Dächer, Vordächer und
## Autos sind – sie hören dort auf und spritzen (Sub-Emitter). Ohne das fiel der Regen durch jedes Dach.
## Das Höhenfeld ist der einzige Teil davon, der etwas kostet: Es zeichnet die Stadt aus der Vogelperspektive
## in eine Höhenkarte, und zwar jedes Mal, wenn es SICH BEWEGT. Deshalb hängt es NICHT an der Kamera, sondern
## rastet auf ein grobes Gitter ein (weather.gd: FIELD_STEP) – so wird es nur alle paar Sekunden neu gezeichnet.
##
## Die Tropfen sind bewusst heller und länger als früher: In der 40-Farben-Palette zerlegt das Bayer-Dithering
## eine dünne Linie mit geringer Deckkraft in Einzelpunkte, aus dem Regen wird Bildrauschen. Gegenmittel ist
## Helligkeit, nicht Dicke (dieselbe Regel wie bei scan_laser.gd und dem Laservisier).
##
## REGEN NIMMT LICHT AN (Regennacht Teil 1, 2026-11-12; Config.RAIN_LIT, Stellwerte RAIN_LIT_*): Tropfen und Spritzer
## tragen statt des ungeschatteten StandardMaterials shaders/rain_drop.gdshader – im Dunkeln dieselbe Grundfarbe wie
## vorher, im Licht von Laternen, Neon, LED-Wänden, Scheinwerfern, Schüssen und Blitzen dessen Farbe. Kein neues Licht.
## LICHTREGEN (Config.RAIN_VEIL): Die 3000 Tropfen sind für einen Schleier unter einer Laterne zu dünn gesät (im Kegel
## im Mittel anderthalb). Darum gibt es eine zweite, dichte Lage dicht über der Straße, die NUR im Licht sichtbar ist
## (additiv, ohne Eigenfarbe: shaders/rain_veil.gdshader). Sie hängt als Kind "RainVeil" am Regen, weather.gd führt
## ihre Stärke mit. Kosten: ein zweiter Partikelknoten auf der GPU, ein Draw Call.
## Schalter aus (oder SW2_RAIN_LIT=0): alte Materialien, kein Lichtregen, die Shader werden nicht einmal geladen.

const Config = preload("res://scripts/config.gd")

const DROP_LENGTH := 1.1      # Länge eines Tropfens in Metern (vorher 0,6 – kürzer wirkt wie Schneegriesel)
const DROP_WIDTH := 0.013
## Tropfenfarbe. Die erste Fassung (1,05/1,25/1,5 bei Alpha 0,34) war dem Nutzer zu WEISS und zu laut –
## Regen soll die Szene füllen, nicht anführen. Jetzt bläulich und halb so deckend. Untergrenze bleibt
## Alpha ~0,2: Darunter zerlegt das Bayer-Dithering der Palette die Linien in Einzelpunkte (gemessen mit 0,15).
const DROP_COLOR := Color(0.62, 0.80, 1.05, 0.22)
const SPLASH_COLOR := Color(0.75, 0.95, 1.3, 0.5)
const SPLASH_AMOUNT := 320    # gleichzeitige Spritzer (Sub-Emitter)
const FIELD_SIZE := Vector3(96.0, 60.0, 96.0)  # erfasster Ausschnitt der Stadt um die Kamera
const FIELD_HEIGHT := 25.0    # Mitte der Höhenkarte über der Straße: deckt -5 m bis 55 m ab
const RAIN_TOP := 45.0        # so hoch über dem Pivot entstehen die Tropfen
## Erst bei Bedarf geladen (load, nicht preload): Mit Schalter aus kommen die Shader gar nicht ins Spiel.
const DROP_SHADER := "res://shaders/rain_drop.gdshader"
const VEIL_SHADER := "res://shaders/rain_veil.gdshader"
const VEIL_NAME := "RainVeil"
## Lichtregen: Feld vor der Kamera. Bei Zoom 36 reicht das Bild am Boden von 14 m vor bis 36 m hinter den Pivot
## (Neigung 40°, FOV 40°), die Mitte liegt also rund 10 m in Blickrichtung (lokal -Z der Kamera-Aufhängung).
const VEIL_EXTENTS := Vector2(42.0, 30.0)   # halbe Breite / halbe Tiefe des Felds
const VEIL_FORWARD := 10.0


## Nimmt der Regen Licht an? Config.RAIN_LIT, für Vergleichsläufe schlägt SW2_RAIN_LIT=0/1 den Schalter.
static func lit_enabled() -> bool:
	var forced := OS.get_environment("SW2_RAIN_LIT")
	if forced == "0":
		return false
	if forced == "1":
		return true
	return Config.RAIN_LIT


static func build(parent: Node3D) -> GPUParticles3D:
	var rain := GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 3000  # weniger als früher (5000), dafür längere und hellere Streifen
	rain.lifetime = 1.4
	rain.preprocess = 1.4
	rain.position = Vector3(0.0, RAIN_TOP, 0.0)
	rain.visibility_aabb = AABB(Vector3(-45.0, -50.0, -45.0), Vector3(90.0, 55.0, 90.0))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(35.0, 1.0, 35.0)
	pm.direction = Vector3(0.1, -1.0, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 28.0
	pm.initial_velocity_max = 34.0
	pm.gravity = Vector3(0.0, -10.0, 0.0)
	pm.particle_flag_align_y = true  # Tropfen zeigen in Flugrichtung
	rain.process_material = pm

	var lit := lit_enabled()
	var drop := BoxMesh.new()
	drop.size = Vector3(DROP_WIDTH, DROP_LENGTH, DROP_WIDTH)
	drop.material = drop_material(lit)
	rain.draw_pass_1 = drop

	parent.add_child(rain)
	if Config.RAIN_SPLASHES and Config.RAIN_COLLISION:
		_add_splashes(rain, pm, lit)
	if lit and Config.RAIN_VEIL:
		build_veil(rain)
	return rain


## Material der Tropfen. lit = nimmt Licht an (shaders/rain_drop.gdshader), sonst das alte ungeschattete.
## Gehört allein dem Regen (kein Cache-Material), darf also verändert werden (set_visibility).
static func drop_material(lit: bool) -> Material:
	if lit:
		return _lit_material(DROP_COLOR)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Unter der Glow-Schwelle (Config.GLOW_THRESHOLD 1,6): 3000 blühende Streifen wären ein weißer Schleier.
	drop_mat.albedo_color = DROP_COLOR
	return drop_mat


## Material der Spritzer: Farbe und Ausblenden kommen aus dem Farbverlauf der Partikel (COLOR).
static func splash_material(lit: bool) -> Material:
	if lit:
		return _lit_material(Color.WHITE)
	var bead_mat := StandardMaterial3D.new()
	bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bead_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bead_mat.vertex_color_use_as_albedo = true
	return bead_mat


static func _lit_material(base: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(DROP_SHADER)
	mat.set_shader_parameter("base_color", base)
	_set_light_params(mat)
	return mat


static func _set_light_params(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("light_gain", Config.RAIN_LIT_GAIN)
	mat.set_shader_parameter("light_toe", Config.RAIN_LIT_TOE)
	mat.set_shader_parameter("forward_gain", Config.RAIN_LIT_FORWARD)
	mat.set_shader_parameter("light_cap", Config.RAIN_LIT_CAP)
	mat.set_shader_parameter("moon_gain", Config.RAIN_LIT_MOON)


## LICHTREGEN: dichte Lage dicht über der Straße, nur im Licht sichtbar (siehe Kopf). Kind des Regens – wird mit ihm
## unsichtbar; amount_ratio und Sichtbarkeit führt weather.gd mit. Prallt am selben Höhenfeld ab wie der Regen, löst
## aber keine Spritzer aus.
static func build_veil(rain: GPUParticles3D) -> GPUParticles3D:
	var height: float = Config.RAIN_VEIL_HEIGHT
	# GELÄNDE: Der Lichtregen entsteht height über dem Boden UNTER DEM PIVOT (weather._update_veil_field). Laternen hangabwärts
	# stehen tiefer – so weit darunter (RAIN_VEIL_REACH) fällt er noch, sonst endete er über ihren Kegeln. Auf ebener Karte
	# beendet das Höhenfeld (oder der Boden) den Tropfen vorher; damit die Dichte über der Straße gleich bleibt (RAIN_VEIL_AMOUNT
	# Tropfen in den oberen height Metern), wächst die Tropfenzahl mit der längeren Lebenszeit mit.
	var fall: float = height + maxf(Config.RAIN_VEIL_REACH, 0.0)
	var veil := GPUParticles3D.new()
	veil.name = VEIL_NAME
	veil.amount = roundi(Config.RAIN_VEIL_AMOUNT * fall / height)
	# Fallzeit bei 28 m/s (die langsamsten Tropfen; mit der Schwerkraft kommen sie noch gut 1 m weiter)
	veil.lifetime = fall / 28.0
	veil.preprocess = veil.lifetime
	veil.position = Vector3(0.0, height - RAIN_TOP, -VEIL_FORWARD)   # relativ zum Regen, der RAIN_TOP über dem Pivot hängt
	# Sichtkasten für das größte Feld (set_veil_scale), damit er beim Herauszoomen nicht nachgeführt werden muss
	var reach: Vector2 = VEIL_EXTENTS * Config.RAIN_VEIL_ZOOM_MAX
	veil.visibility_aabb = AABB(Vector3(-reach.x - 6.0, -fall - 10.0, -reach.y - 6.0),
		Vector3(reach.x * 2.0 + 12.0, fall + 12.0, reach.y * 2.0 + 12.0))
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(VEIL_EXTENTS.x, 0.5, VEIL_EXTENTS.y)
	pm.direction = Vector3(0.1, -1.0, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 28.0
	pm.initial_velocity_max = 34.0
	pm.gravity = Vector3(0.0, -10.0, 0.0)
	pm.particle_flag_align_y = true
	if Config.RAIN_COLLISION:
		pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	veil.process_material = pm

	var drop := BoxMesh.new()
	drop.size = Vector3(Config.RAIN_VEIL_WIDTH, Config.RAIN_VEIL_LENGTH, Config.RAIN_VEIL_WIDTH)
	var mat := ShaderMaterial.new()
	mat.shader = load(VEIL_SHADER)
	mat.set_shader_parameter("veil_alpha", Config.RAIN_VEIL_ALPHA)
	_set_light_params(mat)
	mat.set_shader_parameter("light_gain", Config.RAIN_LIT_GAIN * Config.RAIN_VEIL_GAIN)
	mat.set_shader_parameter("thin_ref", Config.RAIN_VEIL_THIN_REF)
	drop.material = mat
	veil.draw_pass_1 = drop
	rain.add_child(veil)
	return veil


## Feld des Lichtregens dem Zoom nachführen (weather.gd, nur bei Änderung): Herausgezoomt reicht das Bild am Boden weiter,
## als das Feld bei Zoom 36 lang ist – ferne Laternen hätten sonst keinen Schleier. scale 1 = VEIL_EXTENTS, höchstens
## Config.RAIN_VEIL_ZOOM_MAX. Die Tropfenzahl bleibt, die Dichte sinkt also mit der Fläche (die Kegel sind im Bild auch kleiner).
static func set_veil_scale(veil: GPUParticles3D, scale: float) -> void:
	if veil == null:
		return
	var pm := veil.process_material as ParticleProcessMaterial
	if pm == null:
		return
	pm.emission_box_extents = Vector3(VEIL_EXTENTS.x * scale, 0.5, VEIL_EXTENTS.y * scale)
	veil.position = Vector3(0.0, veil.position.y, -VEIL_FORWARD * scale)


## Sichtbarkeit des Regens (Grafik-Panel, F10, über weather.set_rain_visibility): Faktor auf die Deckkraft der
## Tropfen, 1 = Vorgabe. Gilt für beide Materialarten und für den Lichtregen.
static func set_visibility(rain: GPUParticles3D, factor: float) -> void:
	if rain == null:
		return
	var color := Color(DROP_COLOR.r, DROP_COLOR.g, DROP_COLOR.b, clampf(DROP_COLOR.a * factor, 0.0, 1.0))
	var mat := _mesh_material(rain)
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color = color
	elif mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("base_color", color)
	var veil_mat := _mesh_material(rain.get_node_or_null(VEIL_NAME) as GPUParticles3D) as ShaderMaterial
	if veil_mat != null:
		veil_mat.set_shader_parameter("veil_alpha", clampf(Config.RAIN_VEIL_ALPHA * factor, 0.0, 1.0))


## TROCKENE KÄSTEN (weather.gd, je Bild nur bei Änderung): In aufgeschnittenen Häusern regnet es nicht – siehe
## shaders/rain_light.gdshaderinc. c/h tragen je DRY_MAX Einträge, count sagt, wie viele gelten. Nur die Licht-Materialien
## kennen das; mit Schalter aus bleibt alles beim Alten.
const DRY_MAX := 6

static func set_dry_boxes(rain: GPUParticles3D, count: int, c: PackedVector4Array, h: PackedVector4Array) -> void:
	if rain == null:
		return
	for particles: GPUParticles3D in [rain, rain.get_node_or_null(VEIL_NAME) as GPUParticles3D,
			rain.get_node_or_null("Splash") as GPUParticles3D]:
		var mat := _mesh_material(particles) as ShaderMaterial
		if mat == null:
			continue
		mat.set_shader_parameter("dry_count", count)
		mat.set_shader_parameter("dry_c", c)
		mat.set_shader_parameter("dry_h", h)


## Material des Tropfen-Netzes eines Partikelknotens (BoxMesh.material), null wenn es keins gibt.
static func _mesh_material(particles: GPUParticles3D) -> Material:
	if particles == null:
		return null
	var mesh := particles.draw_pass_1 as PrimitiveMesh
	return mesh.material if mesh != null else null


## Höhenkarte der Umgebung, an der die Tropfen abprallen. Kommt in die WELT (nicht an die Kamera), weil sie
## sich bei jeder Bewegung neu zeichnet; weather.gd rastet sie auf ein Gitter ein.
static func build_collision_field(parent: Node3D) -> GPUParticlesCollisionHeightField3D:
	var field := GPUParticlesCollisionHeightField3D.new()
	field.name = "RainField"
	field.size = FIELD_SIZE
	field.position = Vector3(0.0, FIELD_HEIGHT, 0.0)
	# 256 sind 0,38 m je Texel auf 96 m – genug für Dachkanten und deutlich billiger als 512
	field.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	field.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	parent.add_child(field)
	return field


## Spritzer beim Aufprall: kleine helle Tropfen, die kurz hochspringen. Sie entstehen NUR aus Kollisionen
## (Sub-Emitter), laufen also von selbst mit der Regenstärke mit.
static func _add_splashes(rain: GPUParticles3D, drops: ParticleProcessMaterial, lit := false) -> void:
	var splash := GPUParticles3D.new()
	splash.name = "Splash"
	splash.emitting = false  # wird ausschließlich vom Regen ausgelöst
	splash.amount = SPLASH_AMOUNT
	splash.lifetime = 0.34
	splash.local_coords = false
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash.visibility_aabb = AABB(Vector3(-45.0, -50.0, -45.0), Vector3(90.0, 55.0, 90.0))

	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
	sm.direction = Vector3(0.0, 1.0, 0.0)
	sm.spread = 55.0
	sm.initial_velocity_min = 0.8
	sm.initial_velocity_max = 2.1
	sm.gravity = Vector3(0.0, -14.0, 0.0)
	sm.scale_min = 0.6
	sm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, SPLASH_COLOR)
	fade.set_color(1, Color(SPLASH_COLOR.r, SPLASH_COLOR.g, SPLASH_COLOR.b, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	sm.color_ramp = ramp
	splash.process_material = sm

	var bead := BoxMesh.new()
	bead.size = Vector3(0.05, 0.09, 0.05)
	bead.material = splash_material(lit)
	splash.draw_pass_1 = bead

	rain.add_child(splash)
	# Tropfen verschwinden beim Aufprall und stoßen dabei einen Spritzer an
	drops.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	drops.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	drops.sub_emitter_amount_at_collision = 1
	drops.sub_emitter_keep_velocity = false
	rain.sub_emitter = splash.get_path()
