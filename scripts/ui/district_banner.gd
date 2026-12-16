extends Control
## district_banner.gd – Blendet den Namen des Viertels groß ein, sobald die Kamera (und damit der Blick des Spielers)
## in ein anderes Viertel wechselt – wie ein Ortsschild. Steht die Kamera über einem Wahrzeichen, kommt dessen Name
## als zweite Zeile dazu. Nach ein paar Sekunden blendet die Schrift wieder aus.

const Districts = preload("res://scripts/data/districts.gd")
const Config = preload("res://scripts/config.gd")

const SHOW_TIME := 3.2
const FADE_TIME := 0.8
const CHECK_INTERVAL := 0.25

var _camera_rig
var _current := ""
var _landmark := ""
var _time := 0.0
var _check := 0.0
var _title := ""
var _subtitle := ""
var _color := Color.WHITE


func _init() -> void:
	name = "DistrictBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(camera_rig) -> void:
	_camera_rig = camera_rig
	_current = Districts.at_position(camera_rig.position)  # beim Start nichts einblenden


func _process(delta: float) -> void:
	if _camera_rig == null:
		return
	if _time > 0.0:
		_time -= delta
		queue_redraw()
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_INTERVAL
	var pos: Vector3 = _camera_rig.position
	var district := Districts.at_position(pos)
	var landmark: Dictionary = Districts.landmark_at(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))
	var landmark_name: String = landmark.get("name", "")
	var info: Dictionary = Districts.info(district)
	if district != _current:
		_title = info["name"]          # neues Viertel (mit Wahrzeichen als Unterzeile, falls die Kamera darüber steht)
		_subtitle = landmark_name
	elif landmark_name != "" and landmark_name != _landmark:
		_title = landmark_name         # im selben Viertel an einem Wahrzeichen angekommen
		_subtitle = info["name"]
	else:
		_landmark = landmark_name
		return
	_color = (info["map_color"] as Color).lightened(0.3)
	_current = district
	_landmark = landmark_name
	_time = SHOW_TIME


func _draw() -> void:
	if _time <= 0.0 or _title == "":
		return
	var font := get_theme_default_font()
	var alpha := clampf(_time / FADE_TIME, 0.0, 1.0) * clampf((SHOW_TIME - _time) / 0.25, 0.0, 1.0)
	var y := size.y * 0.24
	var title_size := 34
	var width := font.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var x := (size.x - width) / 2.0
	var color := Color(_color.r, _color.g, _color.b, alpha)
	draw_line(Vector2(x - 30.0, y + 10.0), Vector2(x + width + 30.0, y + 10.0), Color(_color.r, _color.g, _color.b, alpha * 0.8), 2.0)
	draw_string_outline(font, Vector2(x, y), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, 8, Color(0, 0, 0, alpha))
	draw_string(font, Vector2(x, y), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, color)
	if _subtitle != "":
		var sub_width := font.get_string_size(_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var sub_pos := Vector2((size.x - sub_width) / 2.0, y + 32.0)
		draw_string_outline(font, sub_pos, _subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0, 0, 0, alpha))
		draw_string(font, sub_pos, _subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, alpha * 0.9))
