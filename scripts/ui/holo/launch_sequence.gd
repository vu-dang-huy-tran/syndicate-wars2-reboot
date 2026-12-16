extends Control
## launch_sequence.gd – DER MISSIONSSTART ALS KAMERAFAHRT INS HOLOGRAMM (Nutzerwunsch 2026-10-05: „wenn ich die Mission
## starte, soll mit dem Hintergrund noch was Cooles passieren“). main_menu.gd spielt sie nach ACCEPT MISSION und nach
## FREE ROAM ab, BEVOR es chosen meldet – nie für MISSION EDITOR oder QUIT.
##
## ABLAUF (≈ 3 s, Zeiten unten als T_*):
##   1. EINZIEHEN 0–0,5 s: alle Holo-Rahmen bauen sich rückwärts ab (holo_stage.retract_all) – Kanten fallen zurück, die
##      Strahlen laufen in den Projektor. Ton: cancel + draw_long, schneller abgespielt.
##   2. HOLOGRAMM 0,42–1,65 s: der Projektor flammt auf (office_backdrop.set_flare + Lichtstern über der Linse), eine
##      Lichtsäule steigt auf, darüber wächst die Lagekarte der Mission als 3D-Hologramm (launch_hologram.gd: Straßen,
##      Häuser, Ziele rot pulsierend, Trupp cyan, Fraktionsfarbe – EuroCorp cyan, Kirche gold) und dreht sich langsam.
##      Dazu die Stimme „initiating drone connection“ (siehe STIMME).
##   3. STURZ 1,65–2,62 s: die Kamera fährt vor und hinab ins Hologramm, das dabei auf ein Vielfaches wächst und den
##      Schirm füllt; Abtastzeilen und Rauschen schwellen an, ein violett-weißer Blitz (siehe BLITZ).
##   4. ÜBERGABE 2,62–3,0 s: aus dem Blitz klingt das ERSTE BILD des Ladeschirms heraus (scripts/ui/loading/loading_view.gd:
##      Holo-Weltkugel im violetten Raum, Kasten DRONE LINK, der Titel noch nicht eingetippt) – dann chosen. Der Schirm,
##      den main.gd gleich danach einhängt (intro_screen.gd), baut dasselbe Bild und übernimmt die Uhr der Kugel
##      (LoadingView.CLOCK_META): sein erstes Bild ist genau dieses, auch die Drehung – kein Sprung, kein schwarzes Loch.
## BLITZ (Prüflauf 2026-10-05: „der Blitz am Ende der Fahrt wirkt milchig grau“): Vorher ein blasses Flieder-Rechteck
## mit NORMALER Mischung, 0,32 s lang angeschwollen und 0,36 s gegen den einblendenden Ladeschirm überblendet – ein
## halbdeckender heller Schleier über dunklem Bild IST Grau, und die Überblendung zeigte Fahrt und Kugel halb übereinander.
## Jetzt zwei ADDITIVE Schichten über allem (auch über der Übergabe): ein violetter Schein über das ganze Bild und ein
## weißer Kern in der Mitte. Kurzer Anstieg (FLASH_RISE), Spitze genau bei T_PEAK, dann exponentiell weg – der Kern
## schneller (FLASH_CORE_DECAY) als das Violett (FLASH_GLOW_DECAY): Weiß wird beim Abklingen also violett statt grau und
## läuft in den violetten Raum des Ladeschirms aus. Die Übergabe steht schon VOLL, wenn der Blitz am hellsten ist (der
## Wechsel versteckt sich in ein, zwei Bildern unter Weiß) – es gibt keine Überblendung zweier Bilder mehr. Vorlauf: ein
## leiser violetter Schein ab T_FLASH (FLASH_PRE) zusammen mit der Bildstörung.
##
## Klick, Taste oder Knopf springen sofort ans Ende – erst nach SKIP_GUARD, damit ein Doppelklick auf ACCEPT die Fahrt
## nicht gleich abbricht. Solange die Fahrt läuft, schluckt sie jede Eingabe (_input kommt vor allen Seiten).
##
## WO DAS HOLOGRAMM LEBT: Ist ein 3D-Raum der Hintergrund (Büro oder Kirchentempel), steht es in dessen Welt über dem
## Projektor (im Nebel, mit eigenem Licht, das Tisch/Boden und Dunst in der Fraktionsfarbe färbt), und die Kamera des
## Raums wird gefahren (office.cinematic). Wo und wie groß, fragt die Sequenz den Raum (holo_base, holo_scale,
## holo_approach, holo_tint – Büro: über der Linse, Maßstab 1; Tempel: über der Krone der Pyramide, ×4, die Kamera hebt
## sich vor dem Sturz über die Platte, immer Kirchengold). Alle Raummaße unten (HOLO_LIFT, DIVE_END, Säule, Licht) sind
## Büromaße und werden mit holo_scale gestreckt; das Gestell folgt jedes Bild holo_base (die Pyramide schwebt). Bei
## einem Bild-Hintergrund (3D-Raum lädt nicht) baut die Sequenz einen eigenen kleinen SubViewport mit der Kameralage des
## Büros, legt ihn additiv über die Bühne, verschiebt ihn so, dass die Linse auf dem Projektorpunkt des Bilds liegt, und
## vergrößert beim Sturz das Bild selbst um diesen Punkt.
##
## STIMME: initiating_drone_connection.wav ist dieselbe Datei, die der Verbindungsschirm ruft. Hier passt sie besser (die
## Karte baut sich auf, die Kamera taucht ein). Ist sie hier GANZ durchgelaufen, setzt die Sequenz die Engine-Meta
## VOICE_META (Zeitstempel), und intro_screen.gd lässt seinen Ruf weg – nie zweimal dieselbe Stimme. Übersprungen wird die
## Meta nicht gesetzt (der Ruf brach ab): dann ruft der Verbindungsschirm wie bisher. Ein liegengebliebener Stempel
## (Mission ließ sich danach nicht laden, zurück ins Menü) wird beim Start gelöscht – sonst schwiege der Schirm nach
## einer übersprungenen Fahrt ganz.
##
## TON DER SEITE: Früher gab ACCEPT das Menü sofort frei – Musik und Sprecher des Briefings verstummten mit ihm. Jetzt
## steht die Seite noch 3 s, und ihr Sprecher redete über die Stimme der Fahrt. Darum blendet die Fahrt jeden spielenden
## AudioStreamPlayer unter stage.content in PAGE_AUDIO_FADE aus und hält ihn an (vor T_VOICE). Das Briefing setzt die
## Musiklautstärke in seinem _process jedes Bild neu – die Fahrt läuft danach (process_priority), ihr Wert gilt.
##
## AUFRÄUMEN: Vor finished werden Hologramm, Säule, Licht und der eigene SubViewport freigegeben, die Bürokamera
## zurückgegeben und das Büro-Rendering abgeschaltet. main.gd gibt danach das ganze Menü frei – in die Stadt rendert
## nichts hinein.
##
## ÖFFENTLICH
##   signal finished
##   const VOICE_META
##   func play(stage: HoloStage, info: Dictionary) -> void   info: {map: summary.map, faction: String, generic: bool
##                                                           (FREE ROAM: eine Rasterstadt ohne Mission)}
##   func skip() -> void                                      sofort ans Ende (wie ein Klick)
##   func is_playing() -> bool

signal finished

const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const OfficeBackdrop = preload("res://scripts/ui/holo/office_backdrop.gd")
const LaunchHologram = preload("res://scripts/ui/holo/launch_hologram.gd")
const LoadingView = preload("res://scripts/ui/loading/loading_view.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")

## Gelesen (und gelöscht) von intro_screen.gd – derselbe Schlüssel steht dort
const VOICE_META := "sw2_launch_voice"

## --- Zeitplan (s ab ACCEPT) -----------------------------------------------------------------------------
const T_CONTENT_FADE := 0.44      # Reste der Seite (Zeichnungen ohne Rahmen) blenden aus
const T_FLARE := 0.42             # Projektor flammt auf
const T_COLUMN := 0.5             # Lichtsäule steigt …
const COLUMN_TIME := 0.45         # … so lange
const T_VOICE := 0.5
const T_HOLO := 0.72              # Hologramm breitet sich aus …
const HOLO_GROW := 0.8            # … so lange (Häuser wachsen etwas später)
const T_DIVE := 1.65              # Sturz beginnt …
const DIVE_TIME := 0.97           # … und dauert bis zum Blitz
const T_BURST := 2.0              # Bildstörung schwillt an
const T_FLASH := 2.3              # Vorschein des Blitzes beginnt …
const T_PEAK := 2.62              # … Blitzspitze (siehe BLITZ)
const T_END := 3.0                # Übergabe steht → chosen
const SKIP_GUARD := 0.3
const PAGE_AUDIO_FADE := 0.4      # Musik/Sprecher der Seite sind bis hier aus (vor T_VOICE)
## --- Raum (m, Weltkoordinaten des Büros) ------------------------------------------------------------------
const HOLO_LIFT := 0.24           # Platte über der Linse
const SPIN_DEG := 14.0            # Drehung des Hologramms (° je s)
const DIVE_SCALE := 3.2           # so groß wird es beim Sturz
const DIVE_FOV := 54.0            # Bildwinkel am Ende des Sturzes (Tempo)
const APPROACH := 0.2             # vor dem Sturz rückt die Kamera so viel näher
const DIVE_END := Vector3(0.0, 0.34, 0.30)   # Kamera am Ende des Sturzes, relativ zur Plattenmitte
const COLUMN_HEIGHT := 0.62
const LIGHT_ENERGY := 0.9         # Licht des Hologramms auf Tisch und Nebel
## --- Bild ---------------------------------------------------------------------------------------------------
## Blitz (siehe BLITZ): violetter Schein Mitte → Rand, weißer Kern Mitte → schwarz (additiv: Schwarz fügt nichts hinzu)
const COL_FLASH_GLOW := Color(0.66, 0.46, 1.0)
const COL_FLASH_GLOW_EDGE := Color(0.26, 0.13, 0.62)
const COL_FLASH_CORE := Color(1.0, 0.97, 1.0)
const COL_FLASH_CORE_MID := Color(0.86, 0.76, 1.0)
const FLASH_RISE := 0.06          # Anstieg bis zur Spitze (s)
const FLASH_CORE_DECAY := 0.07    # Abklingzeit des weißen Kerns (s, e-tel) …
const FLASH_GLOW_DECAY := 0.16    # … und des violetten Scheins – länger, damit Weiß über Violett ausläuft, nicht über Grau
const FLASH_PRE := 0.12           # Vorschein ab T_FLASH
const FLASH_OUT := 0.08           # die letzten Reste gehen bis T_END ganz auf 0 (der Ladeschirm übernimmt ohne Blitz)
const HANDOVER_IN := 0.02         # so kurz vor der Spitze wird die Übergabe eingeblendet (unter dem Blitz versteckt)
const BURST_SHADER := "res://shaders/menu_launch_burst.gdshader"
const BEAM_SHADER := "res://shaders/menu_beam.gdshader"
const BACKDROP_DIVE_ZOOM := 2.4   # Bild-Hintergrund: so weit wächst er beim Sturz
const MAX_PIXELS := Vector2i(3840, 2160)

var _stage: HoloStage
var _office: OfficeBackdrop
var _t := 0.0
var _playing := false
var _done := false
var _tint := Color(0.3, 0.95, 1.0)
var _fired := {}                  # einmalige Ereignisse (Töne) -> true

# 3D
var _camera: Camera3D
var _cam_from := Transform3D.IDENTITY
var _fov_from := OfficeBackdrop.CAMERA_FOV
var _rig: Node3D                  # steht über der Linse, trägt Hologramm, Säule, Licht
var _scale := 1.0                 # holo_scale des 3D-Raums (eigener SubViewport: 1)
var _holo: LaunchHologram
var _column_mat: ShaderMaterial
var _light: OmniLight3D
var _own_view: SubViewport        # nur bei Bild-Hintergrund
var _own_rect: TextureRect

# 2D
var _flare_layer: Control
var _flare := 0.0
var _burst: ColorRect
var _burst_mat: ShaderMaterial
var _flash: TextureRect           # violetter Schein (additiv, siehe BLITZ)
var _flash_core: TextureRect      # weißer Kern (additiv)
var _handover: Control
var _faction := PlayerFaction.DEFAULT   # Fraktion der Fahrt – auch die des Ladeschirms (LoadingView)

var _voice: AudioStreamPlayer
var _voice_end_ms := -1
var _page_audio: Array[AudioStreamPlayer] = []   # spielende Spieler der Seite (siehe TON DER SEITE)
var _page_audio_db := PackedFloat32Array()       # ihre Lautstärke beim Start


func _init() -> void:
	name = "LaunchSequence"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Nach den Seiten verarbeiten: das Briefing schreibt seine Musiklautstärke jedes Bild neu (siehe TON DER SEITE)
	process_priority = 10
	set_process(false)


func is_playing() -> bool:
	return _playing


func play(stage: HoloStage, info: Dictionary) -> void:
	if _playing or _done:
		return
	_stage = stage
	# Nur ein Stempel aus DIESER Fahrt zählt (siehe STIMME)
	if Engine.has_meta(VOICE_META):
		Engine.remove_meta(VOICE_META)
	_collect_page_audio(stage.content)
	_faction = str(info.get("faction", PlayerFaction.DEFAULT))
	_tint = PlayerFaction.color(_faction)
	_office = stage.office_backdrop() as OfficeBackdrop
	if _office != null:
		_tint = _office.holo_tint(_tint)
		_scale = maxf(_office.holo_scale(), 0.01)
		_camera = _office.camera
		_office.cinematic = true
		_cam_from = _office.base_camera_transform()
		_fov_from = _camera.fov
	else:
		_build_own_view()
	_build_overlays()
	var map: Dictionary = info.get("map", {}) if info.get("map") is Dictionary else {}
	_build_rig(map, bool(info.get("generic", false)))
	# Der Raum kommt zurück (die Seite geht ja), und alle Rahmen ziehen sich in den Projektor
	stage.backdrop_focus = false
	stage.retract_all()
	HoloSounds.play(HoloSounds.CANCEL)
	HoloSounds.play(HoloSounds.DRAW_LONG, -3.0, 1.35)
	_build_voice()
	_playing = true
	_t = 0.0
	set_process(true)
	_apply(0.0)


func skip() -> void:
	if not _playing or _done:
		return
	_t = T_END   # _process schließt im selben Bild ab


func _exit_tree() -> void:
	_cleanup()


# ==============================================================================
#  AUFBAU
# ==============================================================================

## Bild-Hintergrund: eigene kleine Welt nur fürs Hologramm, schwarz – additiv gezeichnet fügt Schwarz nichts hinzu
func _build_own_view() -> void:
	_own_view = SubViewport.new()
	_own_view.name = "LaunchView"
	_own_view.own_world_3d = true
	_own_view.transparent_bg = false
	_own_view.msaa_3d = Viewport.MSAA_4X
	_own_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_own_view.size = _pixel_size()
	add_child(_own_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_camera = Camera3D.new()
	_camera.name = "LaunchCamera"
	_camera.environment = env
	_camera.near = 0.02
	_camera.far = 20.0
	_camera.fov = OfficeBackdrop.CAMERA_FOV
	_camera.current = true
	_cam_from = Transform3D(Basis.from_euler(Vector3(deg_to_rad(OfficeBackdrop.CAMERA_PITCH_DEG), 0.0, 0.0)),
		OfficeBackdrop.CAMERA_POS)
	_fov_from = OfficeBackdrop.CAMERA_FOV
	_camera.transform = _cam_from
	_own_view.add_child(_camera)
	_own_rect = TextureRect.new()
	_own_rect.name = "LaunchImage"
	_own_rect.texture = _own_view.get_texture()
	_own_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_own_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_own_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_own_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_own_rect.material = add
	add_child(_own_rect)


## Wie office_backdrop._fit: in Fensterpixeln rendern, nicht in Oberflächen-Einheiten
func _pixel_size() -> Vector2i:
	var scale := Vector2.ONE
	if is_inside_tree():
		scale = get_viewport().get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()
	var area := size if size.x >= 1.0 else Vector2(1152.0, 648.0)
	var px := Vector2i((area * scale).round())
	return Vector2i(clampi(px.x, 64, MAX_PIXELS.x), clampi(px.y, 64, MAX_PIXELS.y))


## Hologramm, Lichtsäule und Licht an einem Gestell über dem Projektor – EIN Knoten zum Freigeben. Das Gestell selbst
## bleibt unskaliert (Lichtreichweite folgt keiner Knotenskala): Maße einzeln × _scale.
func _build_rig(map: Dictionary, generic: bool) -> void:
	_rig = Node3D.new()
	_rig.name = "LaunchRig"
	_rig.position = _rig_anchor()
	_holo = LaunchHologram.new()
	_holo.build(map, _tint, generic)
	_holo.scale = Vector3.ONE * LaunchHologram.RADIUS * _scale
	_rig.add_child(_holo)
	var shader := load(BEAM_SHADER) as Shader
	if shader != null:
		var column := MeshInstance3D.new()
		column.name = "LightColumn"
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.11 * _scale
		mesh.bottom_radius = 0.028 * _scale
		mesh.height = COLUMN_HEIGHT * _scale
		mesh.radial_segments = 32
		mesh.rings = 4
		mesh.cap_top = false
		mesh.cap_bottom = false
		column.mesh = mesh
		# Fuß auf holo_base (Büro: Linse, Tempel: Krone), die Säule ragt über die Platte hinaus
		column.position = Vector3(0.0, (COLUMN_HEIGHT * 0.5 - HOLO_LIFT) * _scale, 0.0)
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_column_mat = ShaderMaterial.new()
		_column_mat.shader = shader
		_column_mat.set_shader_parameter("color", _tint.lerp(Color.WHITE, 0.45))
		_column_mat.set_shader_parameter("energy", 1.8)
		_column_mat.set_shader_parameter("alpha", 0.0)
		_column_mat.set_shader_parameter("height", COLUMN_HEIGHT * _scale)
		_column_mat.set_shader_parameter("top_fade", 0.5)
		_column_mat.set_shader_parameter("rise", 0.0)
		_column_mat.set_shader_parameter("soft", 1.2)
		column.material_override = _column_mat
		_rig.add_child(column)
	_light = OmniLight3D.new()
	_light.name = "HoloLight"
	_light.light_color = _tint
	_light.light_energy = 0.0
	_light.omni_range = 1.6 * _scale
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 1.2
	_rig.add_child(_light)
	var world: Node = _office.viewport if _office != null else _own_view
	world.add_child(_rig)


## Plattenmitte: über holo_base des 3D-Raums (folgt der schwebenden Pyramide), sonst über der Büro-Linse
func _rig_anchor() -> Vector3:
	var base := OfficeBackdrop.LENS
	if _office != null and is_instance_valid(_office):
		base = _office.holo_base()
	return base + Vector3(0.0, HOLO_LIFT * _scale, 0.0)


func _build_overlays() -> void:
	_flare_layer = Control.new()
	_flare_layer.name = "Flare"
	_flare_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flare_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flare_layer.material = add
	_flare_layer.draw.connect(_draw_flare)
	add_child(_flare_layer)
	_burst = ColorRect.new()
	_burst.name = "Burst"
	_burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burst.visible = false
	var burst_shader := load(BURST_SHADER) as Shader
	if burst_shader != null:
		_burst_mat = ShaderMaterial.new()
		_burst_mat.shader = burst_shader
		_burst_mat.set_shader_parameter("tint", _tint.lerp(Color(0.75, 0.6, 1.0), 0.5))
		_burst.material = _burst_mat
	add_child(_burst)
	# Übergabe VOR dem Blitz einhängen: der Blitz liegt additiv darüber und klingt über dem Ladeschirm ab (siehe BLITZ)
	_build_handover()
	_flash = _flash_layer("Flash", PackedFloat32Array([0.0, 1.0]),
		PackedColorArray([COL_FLASH_GLOW, COL_FLASH_GLOW_EDGE]))
	_flash_core = _flash_layer("FlashCore", PackedFloat32Array([0.0, 0.3, 1.0]),
		PackedColorArray([COL_FLASH_CORE, COL_FLASH_CORE_MID, Color.BLACK]))


## Eine Blitzschicht: radialer Verlauf über das ganze Bild, additiv; die Stärke steht in modulate.a (Mischung „add“
## rechnet Farbe · Alpha dazu – 0 = unsichtbar, 1 = voller Verlauf)
func _flash_layer(node_name: String, offsets: PackedFloat32Array, colors: PackedColorArray) -> TextureRect:
	var ramp := Gradient.new()
	ramp.offsets = offsets
	ramp.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 512
	tex.height = 512
	var rect := TextureRect.new()
	rect.name = node_name
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	rect.material = add
	rect.modulate.a = 0.0
	rect.visible = false
	add_child(rect)
	return rect


## Das erste Bild des Ladeschirms: dasselbe LoadingView, das intro_screen.gd gleich danach baut (Fraktion der Fahrt,
## Titel noch leer). Die Uhr der Kugel startet hier und wird hinterlegt (start_clock) – der Ladeschirm übernimmt sie, so
## steht die Kugel im ersten Bild genau wie im letzten der Fahrt. Dorthin blendet der Blitz aus.
func _build_handover() -> void:
	var view := LoadingView.new(_faction)
	view.name = "Handover"
	view.modulate.a = 0.0
	add_child(view)
	view.start_clock()
	_handover = view


func _build_voice() -> void:
	var source := HoloSounds.stream(HoloSounds.DRONE)
	if source == null:
		return
	_voice = AudioStreamPlayer.new()
	_voice.name = "Voice"
	_voice.stream = AudioLoader.once(source)
	add_child(_voice)


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _process(delta: float) -> void:
	if not _playing:
		return
	# gedeckelt: ein langsames Bild soll die Fahrt nicht überspringen lassen
	_t = minf(_t + minf(delta, 0.05), T_END)
	_events()
	_apply(_t)
	_fade_page_audio()
	if _t >= T_END:
		_finish()


## Einmalige Ereignisse: Töne, Stimme, Seitenreste ausblenden. Am Ende (auch übersprungen) nichts mehr nachholen –
## sonst kämen beim Überspringen alle Töne auf einmal.
func _events() -> void:
	if _t >= T_END:
		return
	if _t >= T_CONTENT_FADE and _once("content"):
		if _stage != null and is_instance_valid(_stage) and _stage.content != null:
			create_tween().tween_property(_stage.content, "modulate:a", 0.0, 0.12)
	if _t >= T_FLARE and _once("flare"):
		HoloSounds.play(HoloSounds.MAP_LOCK)
	if _t >= T_VOICE and _once("voice") and _voice != null:
		_voice.play()
		_voice_end_ms = Time.get_ticks_msec() + int(_voice.stream.get_length() * 1000.0)
	if _t >= T_HOLO and _once("holo"):
		HoloSounds.play(HoloSounds.DRAW_LONG, 0.0, 0.72)


## Spielende Spieler der Seite merken (Briefing: Musik, Sprecher, Auswahlton) – die Fahrt blendet sie aus
func _collect_page_audio(root: Node) -> void:
	if root == null:
		return
	for node: Node in root.find_children("*", "AudioStreamPlayer", true, false):
		var player := node as AudioStreamPlayer
		if player != null and player.playing:
			_page_audio.append(player)
			_page_audio_db.append(player.volume_db)


## Linear ausblenden (in dB umgerechnet, sonst klänge es bis zuletzt fast voll), am Ende anhalten. Jedes Bild vom
## gemerkten Startwert aus: der Sprecher wird sonst von niemandem gesetzt, die Musik jedes Bild vom Briefing.
func _fade_page_audio() -> void:
	if _page_audio.is_empty():
		return
	var k := clampf(_t / PAGE_AUDIO_FADE, 0.0, 1.0)
	for i in range(_page_audio.size() - 1, -1, -1):
		# erst prüfen, dann in eine typisierte Variable holen (ein freigegebener Knoten löste dort einen Fehler aus)
		if not is_instance_valid(_page_audio[i]):
			_page_audio.remove_at(i)
			_page_audio_db.remove_at(i)
			continue
		var player := _page_audio[i]
		if k >= 1.0 or not player.playing:
			player.stop()
			_page_audio.remove_at(i)
			_page_audio_db.remove_at(i)
		else:
			player.volume_db = _page_audio_db[i] + linear_to_db(maxf(1.0 - k, 0.0001))


func _once(key: String) -> bool:
	if _fired.has(key):
		return false
	_fired[key] = true
	return true


## Alles als reine Funktion der Zeit – Überspringen ist damit nur _apply(T_END)
func _apply(t: float) -> void:
	var dive := clampf((t - T_DIVE) / DIVE_TIME, 0.0, 1.0)
	var dive_e := dive * dive * dive   # beschleunigt wie ein Sturz
	# Projektor: Aufflammen, dann glimmen, beim Sturz nochmal hoch
	var flare := 0.0
	if t >= T_FLARE:
		flare = smoothstep(T_FLARE, T_FLARE + 0.16, t) * lerpf(1.0, 0.45, smoothstep(T_FLARE + 0.2, T_HOLO + 0.4, t))
		flare += dive_e * 0.7
	if _office != null and is_instance_valid(_office):
		_office.set_flare(flare)
		if _rig != null:
			_rig.position = _rig_anchor()
	# 2D-Lichtstern über der Linse: nur solange die Linse noch im Bild ist
	_flare = flare * (1.0 - smoothstep(T_DIVE, T_DIVE + 0.35, t))
	if _flare_layer != null:
		_flare_layer.queue_redraw()
	# Lichtsäule steigt, tritt zurück, sobald die Karte steht
	var column := smoothstep(T_COLUMN, T_COLUMN + COLUMN_TIME, t)
	var holo := clampf((t - T_HOLO) / HOLO_GROW, 0.0, 1.0)
	if _column_mat != null:
		_column_mat.set_shader_parameter("rise", column * 1.1)
		_column_mat.set_shader_parameter("alpha", 0.24 * column * (1.0 - 0.55 * holo) * (1.0 - dive))
	if _holo != null:
		_holo.set_reveal(smoothstep(0.0, 1.0, holo) * 1.15)
		_holo.set_grow(smoothstep(0.0, 1.0, clampf((t - T_HOLO - 0.15) / HOLO_GROW, 0.0, 1.0)))
		_holo.rotation.y = deg_to_rad(SPIN_DEG) * maxf(t - T_HOLO, 0.0)
		_holo.scale = Vector3.ONE * LaunchHologram.RADIUS * _scale * lerpf(1.0, DIVE_SCALE, dive_e)
	if _light != null:
		# × _scale: das Licht steht im Tempel viermal so weit von Boden und Kristall (Abfall 1/d)
		_light.light_energy = (LIGHT_ENERGY * smoothstep(0.0, 1.0, holo) + flare * 0.4) * _scale
	_move_camera(t, dive, dive_e)
	# Bildstörung, Blitz, Übergabe
	var burst := smoothstep(T_BURST, T_PEAK, t) * (1.0 - smoothstep(T_PEAK, T_PEAK + 0.15, t))
	if _burst_mat != null:
		_burst_mat.set_shader_parameter("amount", burst)
		_burst.visible = burst > 0.001
	# Blitz (siehe BLITZ): Vorschein, kurzer Anstieg zur Spitze, danach Kern schnell und Violett langsamer weg
	var glow := FLASH_PRE * pow(smoothstep(T_FLASH, T_PEAK, t), 2.0)
	var core := 0.0
	if t < T_PEAK:
		var spike := pow(smoothstep(T_PEAK - FLASH_RISE, T_PEAK, t), 2.0)
		glow = maxf(glow, spike)
		core = spike
	else:
		glow = exp(-(t - T_PEAK) / FLASH_GLOW_DECAY)
		core = exp(-(t - T_PEAK) / FLASH_CORE_DECAY)
	var fade_out := 1.0 - smoothstep(T_END - FLASH_OUT, T_END, t)
	_set_flash(_flash, glow * fade_out)
	_set_flash(_flash_core, core * fade_out)
	# Übergabe: in den letzten Bildern vor der Spitze, unter dem (dann fast weißen) Blitz – kein Überblenden zweier Bilder
	var handover := smoothstep(T_PEAK - HANDOVER_IN, T_PEAK, t)
	if t >= T_END:
		handover = 1.0
	if _handover != null:
		_handover.modulate.a = handover


## Blitzschicht setzen; bei 0 ganz aus (nichts Unsichtbares zeichnen)
static func _set_flash(layer: TextureRect, amount: float) -> void:
	if layer == null:
		return
	layer.modulate.a = clampf(amount, 0.0, 1.0)
	layer.visible = amount > 0.002


## Kamera: vor dem Sturz rückt sie näher und nimmt die Plattenmitte ins Bild (wohin, sagt der 3D-Raum – im Tempel hebt
## sie sich über die Platte), dann stürzt sie vor und hinab
func _move_camera(t: float, dive: float, dive_e: float) -> void:
	if _camera == null or not is_instance_valid(_camera) or _rig == null:
		return
	var center := _rig.position
	var p0 := _cam_from.origin
	var look0 := p0 - _cam_from.basis.z * p0.distance_to(center)
	var approach := smoothstep(T_FLARE, T_DIVE, t)
	var near := center + (p0 - center) * (1.0 - APPROACH)
	if _office != null and is_instance_valid(_office):
		near = _office.holo_approach(center, p0, APPROACH)
	var pos := p0.lerp(near, approach)
	var look := look0.lerp(center + Vector3(0.0, 0.04 * _scale, 0.0), approach)
	if dive > 0.0:
		pos = pos.lerp(center + DIVE_END * _scale, dive_e)
		look = look.lerp(center + Vector3(0.0, 0.0, -0.12 * _scale), smoothstep(0.0, 1.0, dive))
	if pos.distance_squared_to(look) > 0.000001:
		_camera.transform = Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	_camera.fov = lerpf(_fov_from, DIVE_FOV, dive_e)
	# Bild-Hintergrund: Linse auf den Projektorpunkt des Bilds schieben, beim Sturz zur Bildmitte lösen; das Bild
	# selbst wächst um diesen Punkt
	if _own_rect != null and _stage != null and is_instance_valid(_stage):
		var origin := _origin_local()
		var vp := Vector2(_own_view.size)
		var lens := _camera.unproject_position(OfficeBackdrop.LENS) * (size / vp) if vp.x >= 1.0 else origin
		_own_rect.position = (origin - lens) * (1.0 - smoothstep(0.0, 1.0, dive))
		_stage.set_backdrop_zoom(lerpf(1.0, BACKDROP_DIVE_ZOOM, dive_e), _stage.projector_origin())


func _origin_local() -> Vector2:
	if _stage == null or not is_instance_valid(_stage):
		return size * 0.5
	return get_global_transform_with_canvas().affine_inverse() * \
		(_stage.get_global_transform_with_canvas() * _stage.projector_origin())


## Lichtstern über der Linse: weicher Hof, waagrechter Streif (anamorph) und ein kurzer senkrechter Strahl nach oben
func _draw_flare() -> void:
	if _flare <= 0.001:
		return
	var p := _origin_local()
	var k := clampf(_flare, 0.0, 1.5)
	var col := _tint.lerp(Color.WHITE, 0.55)
	for i in 6:
		var radius := (6.0 + float(i * i) * 5.0) * (0.6 + 0.4 * k)
		_flare_layer.draw_circle(p, radius, Color(col, 0.10 * k / (1.0 + float(i) * 0.6)))
	_streak(p, 300.0 * k, 2.0 + 2.0 * k, Color(col, 0.6 * minf(k, 1.0)))
	_streak(p + Vector2(0.0, -40.0 * k), 2.0 + k, 60.0 * k, Color(col, 0.35 * minf(k, 1.0)))
	_flare_layer.draw_circle(p, 3.0 + 3.0 * k, Color(1.0, 1.0, 1.0, 0.9 * minf(k, 1.0)))


## Raute mit hellen Mittelecken und durchsichtigen Spitzen – ein Lichtstreif, der zu den Enden ausläuft
func _streak(p: Vector2, half_w: float, half_h: float, color: Color) -> void:
	if half_w < 0.5 or half_h < 0.1:
		return
	var clear := Color(color, 0.0)
	_flare_layer.draw_polygon(
		PackedVector2Array([p + Vector2(-half_w, 0.0), p + Vector2(0.0, -half_h), p + Vector2(half_w, 0.0),
			p + Vector2(0.0, half_h)]),
		PackedColorArray([clear, color, clear, color]))


# ==============================================================================
#  ENDE
# ==============================================================================

## Übergabe: Stimme gemeldet (nur ganz gehört), alles Eigene frei, dann finished (main_menu meldet chosen)
func _finish() -> void:
	if _done:
		return
	_done = true
	_playing = false
	set_process(false)
	if _voice_end_ms >= 0 and Time.get_ticks_msec() >= _voice_end_ms:
		Engine.set_meta(VOICE_META, Time.get_ticks_msec())
	_cleanup()
	finished.emit()


## Alles, was in fremde Welten gehängt wurde oder dort weiterliefe, sofort loslassen (mehrfach aufrufbar)
func _cleanup() -> void:
	if _rig != null and is_instance_valid(_rig):
		_rig.queue_free()
	_rig = null
	_holo = null
	_light = null
	_column_mat = null
	if _own_view != null and is_instance_valid(_own_view):
		_own_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_own_view.queue_free()
	_own_view = null
	_camera = null
	if _office != null and is_instance_valid(_office):
		_office.cinematic = false
		_office.set_flare(0.0)
		_office.set_active(false)
	_office = null
	if _voice != null and is_instance_valid(_voice):
		_voice.stop()
		_voice.stream = null
	for i in _page_audio.size():
		if is_instance_valid(_page_audio[i]):
			_page_audio[i].stop()
	_page_audio.clear()
	_page_audio_db.clear()
	set_process(false)


# ==============================================================================
#  EINGABE
# ==============================================================================

## Vor allen Seiten: jede Eingabe gehört der Fahrt; ein Druck (nach SKIP_GUARD) springt ans Ende
func _input(event: InputEvent) -> void:
	if not _playing or event is InputEventMouseMotion:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventKey:
		var key := event as InputEventKey
		pressed = key.pressed and not key.echo
	elif event is InputEventJoypadButton:
		pressed = (event as InputEventJoypadButton).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	get_viewport().set_input_as_handled()
	if pressed and _t >= SKIP_GUARD:
		skip()
