extends Node
## look_director.gd – Alles am Bild, was der Kamera folgen muss:
##
## 1. SCHÄRFEEBENE. Die Tiefenschärfe im Umriss-Shader braucht die Entfernung, auf die scharf gestellt wird.
##    Das ist der Kamera-Pivot, also genau camera_rig.distance. Der Wert wandert nur beim Zoomen, wird also
##    auch nur dann weitergereicht.
##
## 2. FARBSTIMMUNG JE VIERTEL. Die ganze 495-m-Stadt hatte bisher eine einzige Bildstimmung (Schatten Petrol,
##    Lichter Magenta). Jedes Viertel bekommt jetzt seinen eigenen Ton – abgeleitet aus der Farbe, die es auf
##    der Minikarte ohnehin schon hat, damit es keine zweite Farbtabelle gibt: Die Lichter ziehen zur
##    Viertelfarbe, die Schatten zur Gegenfarbe. Beim Wechsel wird über ein paar Sekunden überblendet.
##    Die GESAMTSTÄRKE der Stimmung bleibt dabei die aus config.gd – sonst wird aus einer feinen Tönung ein
##    Farbfilter über dem ganzen Bild.
##
## Kosten: ein _process mit einem Vergleich; die beiden Shader-Parameter werden nur während einer Überblendung
## geschrieben.

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")

const CHECK_INTERVAL := 0.3   # so oft wird geprüft, in welchem Viertel die Kamera steht
const BLEND_TIME := 2.5       # Sekunden für den Übergang zwischen zwei Vierteln
const TINT_MIX := 0.6         # wie stark die Viertelfarbe die Grundstimmung verdrängt (1 = ganz)

var _camera_rig
var _palette: ShaderMaterial   # pixel_palette.gdshader (Farbstimmung)
var _post: ShaderMaterial      # outline_dither.gdshader (Tiefenschärfe)
var _district := ""
var _check := 0.0
var _blend := 1.0
var _from_shadow := Color.BLACK
var _from_highlight := Color.BLACK
var _to_shadow := Color.BLACK
var _to_highlight := Color.BLACK
var _shown_shadow := Color.BLACK
var _shown_highlight := Color.BLACK
var _focus := -1.0


func _init() -> void:
	name = "LookDirector"


func setup(camera_rig, render_viewport: Viewport, post_material: ShaderMaterial) -> void:
	_camera_rig = camera_rig
	_post = post_material
	if render_viewport is SubViewport:
		var container := render_viewport.get_parent() as CanvasItem
		if container != null:
			_palette = container.material as ShaderMaterial
	if _palette != null and Config.DISTRICT_GRADING:
		_district = Districts.at_position(camera_rig.position)
		var start := _tints(_district)
		_from_shadow = start[0]
		_from_highlight = start[1]
		_to_shadow = start[0]
		_to_highlight = start[1]
		_apply_tints(1.0)


func _process(delta: float) -> void:
	_update_focus()
	if _palette == null or not Config.DISTRICT_GRADING:
		return
	if _blend < 1.0:
		_blend = minf(_blend + delta / BLEND_TIME, 1.0)
		_apply_tints(_blend)
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_INTERVAL
	var district: String = Districts.at_position(_camera_rig.position)
	if district == _district:
		return
	_district = district
	var tints := _tints(district)
	_from_shadow = _shown_shadow
	_from_highlight = _shown_highlight
	_to_shadow = tints[0]
	_to_highlight = tints[1]
	_blend = 0.0


## Schärfeebene = Abstand der Kamera zum Pivot. Nur beim Zoomen weiterreichen, nicht in jedem Bild.
func _update_focus() -> void:
	if _post == null:
		return
	var distance: float = _camera_rig.distance
	if absf(distance - _focus) < 0.05:
		return
	_focus = distance
	_post.set_shader_parameter("dof_focus", distance)


func _apply_tints(t: float) -> void:
	_shown_shadow = _from_shadow.lerp(_to_shadow, t)
	_shown_highlight = _from_highlight.lerp(_to_highlight, t)
	_palette.set_shader_parameter("shadow_tint", _shown_shadow)
	_palette.set_shader_parameter("highlight_tint", _shown_highlight)


## Schatten- und Lichterfarbe eines Viertels: [Schatten, Lichter].
static func _tints(key: String) -> Array:
	var info: Dictionary = Districts.info(key)
	var base: Color = info.get("map_color", Color(0.5, 0.5, 0.5))
	var complement := Color(1.0 - base.r, 1.0 - base.g, 1.0 - base.b)
	return [_recolor(Config.SHADOW_TINT, complement), _recolor(Config.HIGHLIGHT_TINT, base)]


## tint auf die Gesamtstärke von reference bringen und dorthin überblenden. Die Stimmung wird dadurch nur
## UMGEFÄRBT, nicht stärker – die Werte aus config.gd bleiben der Maßstab.
static func _recolor(reference: Color, tint: Color) -> Color:
	var strength := reference.r + reference.g + reference.b
	var sum := maxf(tint.r + tint.g + tint.b, 0.001)
	var scaled := Color(tint.r / sum * strength, tint.g / sum * strength, tint.b / sum * strength)
	return reference.lerp(scaled, TINT_MIX)
