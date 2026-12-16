extends MeshInstance3D
## scope_sky.gd – ZIELFERNROHR (2026-11-25): Himmelskuppel des Zielfernrohrs und die Uniforms der Fern-Überblendung
## (Vertrag S/zielfernrohr/VERTRAG.md §4.8, §8.3).
##
## Der Knoten IST die Kuppel: SphereMesh 48x24, r = fade_end + 10 (390 m), Kind der Kamera (sniper_scope legt ihn dorthin), ohne
## Schatten und GI, extra_cull_margin 16384. Netz und Material entstehen in _ready – so hängt die Kuppel schon im Baum, wenn
## pipeline_warmup.prepare vorwärmt (das prüft keine Sichtbarkeit), und der erste Eintritt übersetzt keine Pipeline mehr.
## Sichtbar nur bei ScopeState.dome > 0. Solange, setzt das Skript jedes Bild dieselben ss_*-Werte auf Kuppel UND Post-Material
## (main._post_material, outline_dither) und dort scope_fade_begin/end = ScopeState.fade_begin/end; beim Ende wieder 0 (= aus,
## bitgleich). KEIN Eingriff in env.sky: dessen Radiance würde neu gerechnet (Ruckler).
## Modul-Schnittstelle §2.3: setup(main, rig) nach world_ready, danach läuft _process mit priority +10 und liest ScopeState.

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const Config = preload("res://scripts/config.gd")
const SHADER := preload("res://shaders/scope_sky.gdshader")

const SEGMENTS := 48
const RINGS := 24
const DOME_PAD := 10.0                               # Kuppel = fade_end + 10 m
## Farben des Verlaufs (Anzeigewerte wie in der Skizze, der Shader linearisiert sie wie Godot die Environment-Farben)
const COL_ZENITH := Vector3(0.016, 0.012, 0.036)
const COL_HORIZON := Vector3(0.20, 0.075, 0.23)
const COL_SODIUM := Vector3(0.30, 0.12, 0.06)
const COL_GROUND := Vector3(0.035, 0.025, 0.06)
const SKY_GAIN := 1.0                                # Schliff: Fläche (ss_gain)
const LIGHT_GAIN := 1.0                              # Schliff: kleine Lichter (ss_light_gain)

var _mat: ShaderMaterial
var _post: ShaderMaterial = null
var _rig: Node3D = null
var _cam: Camera3D = null
var _weather: Node = null
var _env: Environment = null
var _moon: Node3D = null
var _main: Node = null
var _on := false          # Post-Uniforms gerade gesetzt (Rückstellung beim Ende)
var _ready_setup := false
var _dusk := 0.0
var _airless := 0.0


func _init() -> void:
	name = "ScopeSky"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # auch in der Pause: dort ist das Visier aus, die Kuppel muss weg


func _ready() -> void:
	var r := ScopeState.FAR * ScopeState.FADE_END_K + DOME_PAD
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	sphere.radial_segments = SEGMENTS
	sphere.rings = RINGS
	mesh = sphere
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("ss_dome_radius", r)
	_const_uniforms(_mat)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16384.0
	visible = false


## §2.3: einmal nach world_ready (sniper_scope). Fehlt etwas, bleibt das Modul still.
func setup(main: Node, rig: Node3D) -> void:
	_main = main
	_rig = rig
	if rig != null:
		var cam = rig.get("camera")
		_cam = cam as Camera3D
	if main != null:
		_post = main.get("_post_material") as ShaderMaterial
		_weather = main.get("weather") as Node
		_env = main.get("environment") as Environment
		_moon = main.get_node_or_null("Moon") as Node3D
	if _post != null:
		_const_uniforms(_post)
	_ready_setup = true


func _process(_delta: float) -> void:
	var dome := ScopeState.dome if ScopeState.phase != ScopeState.OFF else 0.0
	if dome <= 0.0:
		if _on or visible:
			_switch_off()
		return
	if not _ready_setup:
		return
	if not _on:
		_read_world()
		_on = true
	visible = true
	_apply(dome)


## Werte, die sich je Welt nicht ändern (Verlauf, Kuppelradius), auf ein Material schreiben
func _const_uniforms(m: ShaderMaterial) -> void:
	m.set_shader_parameter("ss_zenith", COL_ZENITH)
	m.set_shader_parameter("ss_horizon", COL_HORIZON)
	m.set_shader_parameter("ss_sodium", COL_SODIUM)
	m.set_shader_parameter("ss_ground", COL_GROUND)
	m.set_shader_parameter("ss_gain", SKY_GAIN)
	m.set_shader_parameter("ss_light_gain", LIGHT_GAIN)


## Einmal je Eintritt: Tageszeit und luftlose Karte aus der Mission (ändern sich im Spiel nicht)
func _read_world() -> void:
	_dusk = 0.0
	_airless = 0.0
	if _main != null:
		var mission = _main.get("mission")
		if mission is Dictionary and not (mission as Dictionary).is_empty():
			var world_d = (mission as Dictionary).get("world", {})
			if world_d is Dictionary:
				_dusk = clampf(float((world_d as Dictionary).get("dusk", 0.0)), 0.0, 1.0)
				_airless = 1.0 if bool((world_d as Dictionary).get("airless", false)) else 0.0
	if _weather != null and is_instance_valid(_weather):
		var air = _weather.get("airless")
		if air is bool and air:
			_airless = 1.0


func _apply(dome: float) -> void:
	var rain := 0.0
	var flash := 0.0
	if _weather != null and is_instance_valid(_weather):
		var ri = _weather.get("rain_intensity")
		if ri != null:
			rain = clampf(float(ri), 0.0, 1.0)
		var fl = _weather.get("_flash")
		if fl != null and float(fl) > 0.0:
			# dieselbe Pulskurve wie weather._update_lightning (Mondlicht)
			var t := 1.0 - float(fl) / Config.LIGHTNING_TIME
			var power = _weather.get("_flash_power")
			flash = clampf(exp(-t * 7.0) * absf(cos(t * PI * 7.0)) * (float(power) if power != null else 1.0), 0.0, 1.0)
	var moon_dir := Vector3(0.35, 0.82, 0.45)
	if _moon != null and is_instance_valid(_moon):
		moon_dir = _moon.global_transform.basis.z.normalized()
	var center := Vector2.ZERO
	var ground := 0.0
	if _rig != null and is_instance_valid(_rig):
		var field = _rig.get("field")
		if field is Rect2 and (field as Rect2).has_area():
			center = (field as Rect2).get_center()
		var gy = _rig.get("ground_y")
		if gy != null:
			ground = float(gy)
	var fov := ScopeState.fov
	if _cam != null and is_instance_valid(_cam):
		fov = _cam.fov   # im Flug ändert die Kamera ihr FOV selbst
	var vp := get_viewport()
	var h_px := 1080.0
	if vp is SubViewport:
		h_px = float((vp as SubViewport).size.y)
	elif vp != null:
		h_px = float(vp.get_window().size.y) if vp.get_window() != null else vp.get_visible_rect().size.y
	var px_angle := deg_to_rad(fov) / maxf(h_px, 1.0)
	var bg := Vector3(0.01, 0.01, 0.025)
	var fog := Vector3(0.09, 0.075, 0.16)
	if _env != null:
		bg = Vector3(_env.background_color.r, _env.background_color.g, _env.background_color.b)
		fog = Vector3(_env.fog_light_color.r, _env.fog_light_color.g, _env.fog_light_color.b)
	_mat.set_shader_parameter("ss_bg", bg)
	for m: ShaderMaterial in [_mat, _post]:
		if m == null:
			continue
		m.set_shader_parameter("ss_intro", dome)
		m.set_shader_parameter("ss_rain", rain * (1.0 - _airless))
		m.set_shader_parameter("ss_flash", flash * (1.0 - _airless))
		m.set_shader_parameter("ss_dusk", _dusk)
		m.set_shader_parameter("ss_airless", _airless)
		m.set_shader_parameter("ss_moon_dir", moon_dir)
		m.set_shader_parameter("ss_map_center", center)
		m.set_shader_parameter("ss_ground_y", ground)
		m.set_shader_parameter("ss_carpet_from", ScopeState.fade_end)
		m.set_shader_parameter("ss_px_angle", px_angle)
		m.set_shader_parameter("ss_fog_floor", fog)
	if _post != null:
		_post.set_shader_parameter("scope_fade_begin", ScopeState.fade_begin)
		_post.set_shader_parameter("scope_fade_end", ScopeState.fade_end)


## Ende (dome 0): Kuppel weg, Fern-Überblendung aus – absolut auf die Vorgabe 0 (outline_dither ist damit bitgleich)
func _switch_off() -> void:
	visible = false
	_on = false
	if _mat != null:
		_mat.set_shader_parameter("ss_intro", 0.0)
	if _post != null:
		_post.set_shader_parameter("scope_fade_begin", 0.0)
		_post.set_shader_parameter("scope_fade_end", 0.0)
		_post.set_shader_parameter("ss_intro", 0.0)


func _exit_tree() -> void:
	# Szenenabbau mitten im Visier: das Post-Material lebt mit der Kamera, trotzdem sauber auf aus
	if _on:
		_switch_off()
