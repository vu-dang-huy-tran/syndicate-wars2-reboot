extends Node
## scope_world.gd – ZIELFERNROHR (2026-11-25): DIE STADT AUF AUGENHÖHE (Vertrag S/zielfernrohr/VERTRAG.md §5.1, Trupp AUGENHOEHE).
## Das Bild des Spiels ist für die Iso-Draufsicht gestimmt: Tiefen- und Volumennebel schlucken auf 60–240 m Blickweite alles, die
## Tiefenschärfe sitzt auf dem Zoomabstand, die Umrisse enden bei 190 m, Vignette und Farbsaum der Palette doppelten die Linse.
## Im Fernrohr gilt deshalb ein eigenes PRESET:
##   Tiefennebel env.fog_density              × SCOPE_FOG
##   Volumennebel (weather schreibt ihn)      × SCOPE_HAZE über weather.scope_haze_scale
##   env.volumetric_fog_length                130 -> SCOPE_VFOG_LENGTH (der Nebel reicht bis zum Ziel)
##   GroundHaze (nur falls der Knoten lebt)   Dichte × SCOPE_GROUND_HAZE (Config.GROUND_HAZE ist aus)
##   env.tonemap_exposure                     × SCOPE_EXPOSURE
##   Tiefenschärfe (main._post_material)      JEDES BILD: Schärfe auf ScopeState.range_m (gedämpft, ohne Treffer SCOPE_DOF_FAR),
##                                            Spanne SCOPE_DOF_SPAN / Vergrößerung, Radius von SCOPE_DOF_BLUR_LO (1×) bis _HI (10×),
##                                            Stärke mindestens SCOPE_DOF_STRENGTH
##   Umrisse outline_fade_start/end           wandern mit der Schärfeebene F: F + 40 (90..300) / F + 160 (190..420)
##   Palette (pixel_palette)                  Vignette 0, Farbsaum 0 (macht die Linse), Korn × SCOPE_GRAIN, Dither × SCOPE_DITHER
##   Regen (rain_drop/rain_veil, auch Spritzer) near_fade = SCOPE_RAIN_NEAR × Vergrößerung: Tropfen dicht vor der Linse blenden aus
##   Schwebestaub main.dust                   aus (bei 10× zögen die Flocken als Scheiben durchs Bild)
##   Sichtblocker-Gitter                      interiors.scope_view = true
## GRUNDSATZ: gesetzt auf der Flanke ScopeState.world false -> true (sie kommt im Schwarz der Iris), auf der Flanke true -> false
## ABSOLUT auf die gemerkten Werte zurück – nie gegengerechnet. Umgebungswerte, die während des Visiers jemand anderes neu gesetzt hat
## (Helligkeit +/− läuft im Visier durch), bleiben stehen: zurückgestellt wird nur, was noch genau so dasteht, wie es hier gesetzt wurde.
## Die Tiefenschärfe-Werte stehen danach exakt wie vorher (dof_focus = der zuletzt von look_director geschriebene Zoomabstand – im
## Visier ändern sich distance und damit look_director nicht).
## Ohne Fernrohr kehrt _process nach einem Vergleich zurück: bitgleich. Fremde Module nur über get/has_method/call; die scope_fade-
## Uniforms des Post-Shaders gehören Trupp BILD und werden hier nie angefasst.
## Läuft auch in der Pause (PROCESS_MODE_ALWAYS): ein sofortiger Austritt (Pause, Zwischensequenz) stellt alles im selben Bild zurück.
## Messhinweis (Test): stats().

const ScopeState = preload("res://scripts/camera/scope_state.gd")

## Startwerte für die Bildprobe (Vertrag §5.1) – der Schliff-Lauf darf sie ändern.
const SCOPE_FOG := 0.55               # × env.fog_density
const SCOPE_HAZE := 0.6               # × Volumennebel-Dichte (weather.scope_haze_scale)
const SCOPE_VFOG_LENGTH := 300.0      # env.volumetric_fog_length (Iso 130)
const SCOPE_GROUND_HAZE := 0.12       # × GroundHaze-Dichte
const SCOPE_EXPOSURE := 1.08          # × env.tonemap_exposure
const SCOPE_DOF_RATE := 8.0           # 1/s: Schärfeebene folgt dem Entfernungsmesser gedämpft
const SCOPE_DOF_NEAR := 3.0           # m, Schärfeebene mindestens
const SCOPE_DOF_FAR := 300.0          # m, höchstens – und ohne Treffer
const SCOPE_DOF_SPAN := 40.0          # dof_range = SCOPE_DOF_SPAN / Vergrößerung ...
const SCOPE_DOF_SPAN_MIN := 4.0       # ... geklemmt auf 4..40 m
const SCOPE_DOF_SPAN_MAX := 40.0
const SCOPE_DOF_BLUR_LO := 1.2        # dof_max (Renderpixel) bei 1×
const SCOPE_DOF_BLUR_HI := 3.6        # ... bei 10×
const SCOPE_DOF_STRENGTH := 0.9       # dof_strength mindestens (das Spiel stellt 0,55)
const SCOPE_OUTLINE_START_ADD := 40.0     # outline_fade_start = F + 40, geklemmt 90..300
const SCOPE_OUTLINE_START_MIN := 90.0
const SCOPE_OUTLINE_START_MAX := 300.0
const SCOPE_OUTLINE_END_ADD := 160.0      # outline_fade_end = F + 160, geklemmt 190..420
const SCOPE_OUTLINE_END_MIN := 190.0
const SCOPE_OUTLINE_END_MAX := 420.0
const SCOPE_VIGNETTE := 0.0           # Palette: Vignette (die Linse dunkelt selbst ab)
const SCOPE_FRINGE := 0.0             # Palette: Farbsaum (macht die Linse)
const SCOPE_GRAIN := 1.4              # × Korn
const SCOPE_DITHER := 0.75            # × Dither-Versatz
const SCOPE_RAIN_NEAR := 1.8          # m × Vergrößerung: so nah vor der Linse ist Regen ganz weg (40 % davon: ganz aus)

const _ENV_KEYS := ["fog_density", "volumetric_fog_length", "tonemap_exposure"]
const _POST_KEYS := ["dof_focus", "dof_range", "dof_max", "dof_strength", "outline_fade_start", "outline_fade_end"]
const _PALETTE_KEYS := ["vignette", "chromatic_aberration", "grain", "dither_spread"]

var _main: Node
var _rig: Node3D
var _env: Environment
var _weather: Object
var _interiors: Object
var _light_culler: Object
var _post: ShaderMaterial
var _palette: ShaderMaterial
var _dust: Node3D
var _haze: FogMaterial
var _rain_mats: Array[ShaderMaterial] = []
var _on := false
var _saved := {}           # Name -> Wert vor dem Visier (String-Schlüssel; Post/Palette mit Vorsilbe)
var _set := {}             # Umgebungs-Name -> Wert, wie er hier gesetzt wurde (nach der Rundung der Engine)
var _focus := SCOPE_DOF_FAR
var _last_us := 0
var _near := -1.0
var _entries := 0


func _init() -> void:
	name = "ScopeWorld"
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


## Einmal nach world_ready (SniperScope). Fehlt etwas, bleibt dieser Teil still – kein Fehler je Bild.
func setup(main: Node, rig: Node3D) -> void:
	_main = main
	_rig = rig
	if main == null:
		return
	_env = _field(main, "environment") as Environment
	if _env == null and rig != null:
		var cam := _field(rig, "camera") as Camera3D
		if cam != null and cam.get_world_3d() != null:
			_env = cam.get_world_3d().environment
	_weather = _field(main, "weather")
	_interiors = _field(main, "interiors")
	_light_culler = _field(main, "light_culler")
	_post = _field(main, "_post_material") as ShaderMaterial
	# Palette wie look_director: Material des SubViewportContainers über dem Render-Viewport
	var viewport := _field(main, "_render_viewport") as Viewport
	if viewport is SubViewport:
		var container := viewport.get_parent() as CanvasItem
		if container != null:
			_palette = container.material as ShaderMaterial
	_dust = _field(main, "dust") as Node3D
	var haze_node := main.get_node_or_null(^"GroundHaze") as FogVolume
	if haze_node != null:
		_haze = haze_node.material as FogMaterial


func _process(_delta: float) -> void:
	var now_on := ScopeState.world and ScopeState.phase != ScopeState.OFF
	if now_on != _on:
		if now_on:
			_enter()
		else:
			_leave()
	if _on:
		_step()


## Werte fürs Testbild und den Testtreiber.
func stats() -> Dictionary:
	return {"active": _on, "entries": _entries, "focus": _focus, "near_fade": _near, "rain_materials": _rain_mats.size(),
		"env": _env != null, "post": _post != null, "palette": _palette != null, "ground_haze": _haze != null,
		"saved": _saved.duplicate()}


# ------------------------------------------------------------------------------
#  Umschalten
# ------------------------------------------------------------------------------

func _enter() -> void:
	_on = true
	_entries += 1
	_saved.clear()
	_set.clear()
	if _env != null:
		_env_set("fog_density", _env.fog_density * SCOPE_FOG)
		_env_set("volumetric_fog_length", SCOPE_VFOG_LENGTH)
		_env_set("tonemap_exposure", _env.tonemap_exposure * SCOPE_EXPOSURE)
	if _alive(_weather) and "scope_haze_scale" in _weather:
		_weather.set("scope_haze_scale", SCOPE_HAZE)
	if _haze != null:
		_saved["haze"] = _haze.density
		_haze.density = _haze.density * SCOPE_GROUND_HAZE
		_set["haze"] = _haze.density
	if _post != null:
		for key: String in _POST_KEYS:
			_saved["post:" + key] = _post.get_shader_parameter(key)
		_post.set_shader_parameter("dof_strength", maxf(_param(_post, "dof_strength"), SCOPE_DOF_STRENGTH))
	if _palette != null:
		for key: String in _PALETTE_KEYS:
			_saved["palette:" + key] = _palette.get_shader_parameter(key)
		_palette.set_shader_parameter("vignette", SCOPE_VIGNETTE)
		_palette.set_shader_parameter("chromatic_aberration", SCOPE_FRINGE)
		_palette.set_shader_parameter("grain", _param(_palette, "grain") * SCOPE_GRAIN)
		_palette.set_shader_parameter("dither_spread", _param(_palette, "dither_spread") * SCOPE_DITHER)
	if _alive(_dust):
		_saved["dust"] = _dust.visible
		_dust.visible = false
	if _alive(_interiors) and "scope_view" in _interiors:
		_interiors.set("scope_view", true)
	# Regen-Materialien jedes Mal frisch suchen (Grafik-Panel kann den Regen umbauen); Materialien sind Ressourcen, keine Knoten
	_collect_rain(_field(_main, "_rain") as Node)
	_near = -1.0
	# Schärfeebene springt beim Umschalten (im Schwarz) gleich aufs Ziel, danach gedämpft
	_focus = _dof_target()
	_last_us = Time.get_ticks_usec()
	if _alive(_light_culler) and _light_culler.has_method("scope_sync"):
		_light_culler.call("scope_sync")


func _leave() -> void:
	_on = false
	if _env != null:
		for key: String in _ENV_KEYS:
			if _saved.has(key) and _set.has(key) and is_equal_approx(float(_env.get(key)), float(_set[key])):
				_env.set(key, _saved[key])
	if _alive(_weather) and "scope_haze_scale" in _weather:
		_weather.set("scope_haze_scale", 1.0)
	if _haze != null and _saved.has("haze") and is_equal_approx(_haze.density, float(_set.get("haze", -1.0))):
		_haze.density = float(_saved["haze"])
	if _post != null:
		for key: String in _POST_KEYS:
			if _saved.has("post:" + key):
				_post.set_shader_parameter(key, _saved["post:" + key])   # null = nie gesetzt gewesen -> Vorgabe des Shaders
	if _palette != null:
		for key: String in _PALETTE_KEYS:
			if _saved.has("palette:" + key):
				_palette.set_shader_parameter(key, _saved["palette:" + key])
	if _alive(_dust) and _saved.has("dust"):
		_dust.visible = bool(_saved["dust"])
	if _alive(_interiors) and "scope_view" in _interiors:
		_interiors.set("scope_view", false)
	for mat in _rain_mats:
		mat.set_shader_parameter("near_fade", 0.0)
	_near = -1.0
	_saved.clear()
	_set.clear()
	if _alive(_light_culler) and _light_culler.has_method("scope_sync"):
		_light_culler.call("scope_sync")   # in der Pause läuft der Culler nicht: Lichter trotzdem in diesem Bild zurück


## Jedes Bild im Visier: Tiefenschärfe, Umrisse, Regen-Nahausblendung.
func _step() -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.1)   # Echtzeit (delta ist gedeckelt)
	_last_us = now
	var mag := clampf(ScopeState.mag, 1.0, 10.0)
	if _post != null:
		_focus += (_dof_target() - _focus) * (1.0 - exp(-SCOPE_DOF_RATE * dt))
		_post.set_shader_parameter("dof_focus", _focus)
		_post.set_shader_parameter("dof_range", clampf(SCOPE_DOF_SPAN / mag, SCOPE_DOF_SPAN_MIN, SCOPE_DOF_SPAN_MAX))
		_post.set_shader_parameter("dof_max", lerpf(SCOPE_DOF_BLUR_LO, SCOPE_DOF_BLUR_HI, (mag - 1.0) / 9.0))
		_post.set_shader_parameter("outline_fade_start",
			clampf(_focus + SCOPE_OUTLINE_START_ADD, SCOPE_OUTLINE_START_MIN, SCOPE_OUTLINE_START_MAX))
		_post.set_shader_parameter("outline_fade_end",
			clampf(_focus + SCOPE_OUTLINE_END_ADD, SCOPE_OUTLINE_END_MIN, SCOPE_OUTLINE_END_MAX))
	var near := SCOPE_RAIN_NEAR * mag
	if absf(near - _near) > 0.01:
		_near = near
		for mat in _rain_mats:
			mat.set_shader_parameter("near_fade", near)


## Ziel der Schärfeebene: Entfernungsmesser, ohne Treffer ganz hinten.
func _dof_target() -> float:
	var r := ScopeState.range_m
	return clampf(r if r > 0.0 else SCOPE_DOF_FAR, SCOPE_DOF_NEAR, SCOPE_DOF_FAR)


## Umgebungswert merken, setzen und so zurücklesen, wie die Engine ihn speichert (Vergleich beim Zurückstellen).
func _env_set(key: String, value: float) -> void:
	_saved[key] = _env.get(key)
	_env.set(key, value)
	_set[key] = _env.get(key)


## Tropfen, Lichtregen und Spritzer: deren ShaderMaterial, sofern der Shader near_fade kennt (ungeschattetes Altmaterial nicht).
func _collect_rain(rain: Node) -> void:
	_rain_mats.clear()
	if rain == null or not is_instance_valid(rain):
		return
	for node: Node in [rain, rain.get_node_or_null(^"RainVeil"), rain.get_node_or_null(^"Splash")]:
		var particles := node as GPUParticles3D
		if particles == null:
			continue
		var mesh := particles.draw_pass_1 as PrimitiveMesh
		if mesh == null:
			continue
		var mat := mesh.material as ShaderMaterial
		if mat == null or mat.shader == null or _rain_mats.has(mat):
			continue
		for uniform: Dictionary in mat.shader.get_shader_uniform_list():
			if String(uniform.get("name", "")) == "near_fade":
				_rain_mats.append(mat)
				break


## Aktueller Wert eines Shader-Parameters; nie gesetzt -> Vorgabe aus dem Shader.
static func _param(mat: ShaderMaterial, key: String) -> float:
	var value: Variant = mat.get_shader_parameter(key)
	if value == null and mat.shader != null:
		value = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), key)
	return float(value) if value != null else 0.0


## Feld eines fremden Knotens als lebendes Objekt, sonst null (kein Fehler, wenn es fehlt oder freigegeben ist).
static func _field(owner: Object, key: String) -> Object:
	if owner == null or not is_instance_valid(owner):
		return null
	var value: Variant = owner.get(key)
	if typeof(value) != TYPE_OBJECT or not is_instance_valid(value):
		return null
	return value


## Lebt das Objekt noch? (Variant: ein freigegebenes Objekt darf nicht durch einen typisierten Parameter.)
static func _alive(obj: Variant) -> bool:
	return is_instance_valid(obj)
