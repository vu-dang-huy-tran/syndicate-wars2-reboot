extends RefCounted
## pixel_viewport.gd – Pixel-Look: 3D wird in einem SubViewport mit reduzierter Auflösung gerendert
## und ohne Filterung (Nearest) hochskaliert. Die 3D-Welt bleibt dieselbe.
## Auf dem hochskalierten Bild liegt der Paletten-Shader (Farbstimmung, Vignette, Korn, Palette).

const Config = preload("res://scripts/config.gd")
const PALETTE_SHADER := preload("res://shaders/pixel_palette.gdshader")


## Richtet das Rendering ein und liefert den Viewport, in den die Kamera gehört.
static func setup(host: Node) -> Viewport:
	var root := host.get_viewport()
	# SCHARF UND TROTZDEM GESTIMMT: Der SubViewport bleibt auch bei PIXEL_SCALE 1 stehen, solange die
	# Palette an ist - sonst faellt mit ihm der ganze Abschluss-Shader weg (Palette, Farbstimmung des
	# Viertels, Vignette, Korn, Farbsaum). Nur wenn beides aus ist, rendert das Fenster direkt.
	var shrink := maxi(Config.PIXEL_SCALE, 1)
	var sharp := shrink <= 1
	if sharp and not Config.PALETTE:
		root.msaa_3d = Viewport.MSAA_4X
		root.use_debanding = true
		root.positional_shadow_atlas_size = Config.SHADOW_ATLAS_SIZE
		return root

	root.disable_3d = true  # Root rendert kein 3D mehr, nur HUD + Container

	var container := SubViewportContainer.new()
	container.name = "PixelContainer"
	# ECHTE FENSTERPIXEL bei PIXEL_SCALE 1 (siehe _fit_native). Mit stretch rechnet der Container in
	# Oberflächen-Einheiten, und die sind wegen stretch/mode canvas_items die Basisgröße 1152 x 648 – gemessen
	# rendert die Welt in einem 1920x1080-Fenster dann in 1152 x 648 und wird nur hochgezogen.
	container.stretch = not sharp
	container.stretch_shrink = shrink
	# Nearest gehoert zum Pixelraster; in voller Aufloesung waere es nur eine harte Kante mehr.
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if sharp else CanvasItem.TEXTURE_FILTER_NEAREST
	container.set_anchors_preset(Control.PRESET_TOP_LEFT if sharp else Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = PALETTE_SHADER
	look.set_shader_parameter("palette_mix", Config.PALETTE_MIX if Config.PALETTE else 0.0)
	look.set_shader_parameter("vignette", Config.VIGNETTE)
	look.set_shader_parameter("chromatic_aberration", Config.CHROMATIC_ABERRATION)
	look.set_shader_parameter("grain", Config.FILM_GRAIN)
	look.set_shader_parameter("dither_spread", Config.DITHER_SPREAD)
	look.set_shader_parameter("shadow_tint", Config.SHADOW_TINT)
	look.set_shader_parameter("highlight_tint", Config.HIGHLIGHT_TINT)
	look.set_shader_parameter("grade_strength", Config.GRADE_STRENGTH)
	look.set_shader_parameter("highlight_knee", Config.HIGHLIGHT_KNEE)
	look.set_shader_parameter("highlight_dither", Config.HIGHLIGHT_DITHER)
	container.material = look
	host.add_child(container)

	var sub := SubViewport.new()
	sub.name = "PixelViewport"
	# Im Pixelmodus wuerde Kantenglaettung das Raster verwaschen; in voller Aufloesung gehoert sie dazu.
	sub.msaa_3d = Viewport.MSAA_4X if sharp else Viewport.MSAA_DISABLED
	sub.use_debanding = sharp
	sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	# Schattenkarte für die Laternen, die light_culler.gd auf Schatten schaltet. Ein SubViewport hat
	# seine eigene (Standard 2048) – die Projekteinstellung des Hauptfensters greift hier nicht.
	sub.positional_shadow_atlas_size = Config.SHADOW_ATLAS_SIZE
	sub.handle_input_locally = false
	# Ohne das bleibt JEDER 3D-Ton in diesem Viewport stumm: Die 3D-Welt (Stadt, Autos, Drohnen) lebt im
	# SubViewport, und ein SubViewport leitet 3D-Klang standardmäßig NICHT an den Mixer weiter. Flächen-Sounds
	# (sound_effects.gd) fielen nicht auf, weil die als 2D-Player laufen und ihre Entfernung selbst ausrechnen.
	sub.audio_listener_enable_3d = true
	container.add_child(sub)
	if sharp:
		var window := root as Window
		var fit := func() -> void: _fit_native(window, container, sub)
		window.size_changed.connect(fit)
		# SZENENWECHSEL (Menü, Neustart, Missionseditor): Das Fenster überlebt die Szene, der Container nicht. Ohne das
		# Abmelden bliebe die Verbindung stehen und liefe beim nächsten Größenwechsel mit freigegebenem Container los
		# (gemessen beim Wechsel in den Editor: "Lambda capture ... was freed", Zugriff auf 'size' von Nil).
		container.tree_exiting.connect(func() -> void:
			if window.size_changed.is_connected(fit):
				window.size_changed.disconnect(fit))
		fit.call()
	return sub


## Den SubViewport in ECHTEN Fensterpixeln rendern (Wunsch 2026-09-25: "Grafik bei Full HD").
## sub.size = Fensterpixel, size_2d_override = Oberflächen-Einheiten mit stretch: Kamera-Strahlen
## (project_ray_*) und unproject_position rechnen damit weiter in denselben Einheiten wie Maus und HUD –
## main._handle_move_click, combat.set_aim, target_info und minimap bleiben unverändert.
## Der Container zeichnet die Textur in Pixelgröße und wird auf Oberflächen-Einheiten zurückskaliert:
## Oberfläche × Streckung des Fensters = genau ein Texel je Bildschirmpixel.
static func _fit_native(window: Window, container: SubViewportContainer, sub: SubViewport) -> void:
	var canvas := window.get_visible_rect().size
	var pixels := Vector2i(maxi(window.size.x, 1), maxi(window.size.y, 1))
	sub.size = pixels
	sub.size_2d_override = Vector2i(maxi(roundi(canvas.x), 1), maxi(roundi(canvas.y), 1))
	sub.size_2d_override_stretch = true
	container.position = Vector2.ZERO
	container.size = Vector2(pixels)
	container.scale = canvas / Vector2(pixels)
