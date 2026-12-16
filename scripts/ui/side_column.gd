extends Control
## Sichtmodi und Zoom als feste Werkzeugleiste über der Minikarte.
## Die Leiste folgt der Karte, wenn Platz für neue Missionsziele entsteht.

const Chrome = preload("res://scripts/ui/sw_chrome.gd")
const Config = preload("res://scripts/config.gd")
const VisionModes = preload("res://scripts/render/vision_modes.gd")

const HEIGHT := 32.0
const GAP := 4.0
const MODES := [
	{"mode": VisionModes.NORMAL, "text": "NORMAL", "hint": "Normal View", "color": Chrome.COL_CYAN},
	{"mode": VisionModes.XRAY, "text": "X-RAY", "hint": "X-Ray [X]", "color": Color(0.30, 0.95, 1.0)},
	{"mode": VisionModes.CONES, "text": "CONES", "hint": "Vision Cones [I]", "color": Color(1.0, 0.76, 0.35)},
]

var _vision: VisionModes
var _camera_rig
var _mode := VisionModes.NORMAL
var _hover := -1
var _shown_zoom := -1.0


func _init() -> void:
	name = "SideColumn"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func setup(vision: VisionModes, camera_rig) -> void:
	_vision = vision
	_camera_rig = camera_rig
	hide()   # Erst sichtbar, wenn die Karte ihre Position bekommen hat.
	vision.mode_changed.connect(_on_mode_changed)
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())


func attach_to_map(map: Control) -> void:
	map.item_rect_changed.connect(_align.bind(map))
	_align(map)
	show()


func _align(map: Control) -> void:
	position = map.position - Vector2(0, HEIGHT + GAP)
	size = Vector2(map.size.x, HEIGHT)


func _on_mode_changed(mode: int) -> void:
	_mode = mode
	queue_redraw()


## Der Zoom ändert sich weich über viele Frames. Neu gezeichnet wird trotzdem nur in groben Stufen –
## sonst liefe die Säule bei jedem Mausrad-Klick eine halbe Sekunde lang mit 60 Hz mit.
func _process(_delta: float) -> void:
	if _camera_rig == null:
		return
	var stufe := roundf(_zoom_ratio() * 40.0)
	if not is_equal_approx(stufe, _shown_zoom):
		_shown_zoom = stufe
		queue_redraw()


## 0 = ganz weit weg, 1 = ganz nah dran. Die obere Grenze wächst mit der Pivothöhe (camera_rig._zoom_max),
## deshalb wird sie hier genauso gerechnet und nicht gegen Config.ZOOM_MAX gemessen.
func _zoom_ratio() -> float:
	var maximum: float = _camera_rig.zoom_limit()   # wächst mit Pivothöhe und Spinnen-Zoom (camera_rig._zoom_max)
	var spanne: float = maxf(maximum - Config.ZOOM_MIN, 0.01)
	return clampf(1.0 - (_camera_rig.distance - Config.ZOOM_MIN) / spanne, 0.0, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var was := _hover
		_hover = _button_at(event.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
		if _hover != was:
			queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _button_at(event.position)
		if index >= 0:
			_vision.set_mode(int(MODES[index]["mode"]))
			accept_event()


func _button_at(point: Vector2) -> int:
	for i in MODES.size():
		if _button_rect(i).has_point(point):
			return i
	return -1


func _button_rect(index: int) -> Rect2:
	return Rect2(4.0 + index * 52.0, 4.0, 50.0, HEIGHT - 8.0)


func _gauge_rect() -> Rect2:
	return Rect2(170.0, HEIGHT * 0.5 - 2.0, size.x - 180.0, 4.0)


func _draw() -> void:
	if _camera_rig == null or size.x < 190.0:
		return
	Chrome.plate(self, Rect2(Vector2.ZERO, size), 5.0, Chrome.COL_RIM, 1.0)
	var font := get_theme_default_font()
	for i in MODES.size():
		var box := _button_rect(i)
		var selected: bool = _mode == MODES[i].mode
		var ink: Color = MODES[i].color if selected else Chrome.COL_TEXT
		draw_rect(box, Color(ink, 0.20 if selected else (0.12 if i == _hover else 0.04)))
		if selected:
			draw_rect(Rect2(box.position.x, box.end.y - 2.0, box.size.x, 2.0), ink)
		draw_string(font, box.position + Vector2(0,16), MODES[i].text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 10 if i == 0 else 11, ink)
	var gauge := _gauge_rect()
	draw_rect(gauge, Chrome.COL_SLOT)
	var x := roundf(gauge.position.x + _zoom_ratio() * gauge.size.x)
	draw_rect(Rect2(gauge.position, Vector2(x - gauge.position.x, gauge.size.y)), Chrome.COL_CYAN_DIM)
	draw_rect(Rect2(x - 1.0, gauge.position.y - 3.0, 2.0, 10.0), Chrome.COL_CYAN)


func _get_tooltip(at_position: Vector2) -> String:
	var index := _button_at(at_position)
	if index >= 0:
		return str(MODES[index]["hint"])
	return "Zoom (mouse wheel)"
