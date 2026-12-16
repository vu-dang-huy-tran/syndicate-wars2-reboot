extends CanvasLayer
## Nur der markierte Agent im Laden darf einkaufen. Die Stadt läuft im Hintergrund weiter.
const Stores = preload("res://scripts/world/armouries.gd")
const Stage = preload("res://scripts/ui/holo/holo_stage.gd")
const Screen = preload("res://scripts/ui/shop_screen.gd")
const Faction = preload("res://scripts/data/player_faction.gd")
const Style = preload("res://scripts/ui/holo/holo_style.gd")

var _main
var _prompt: Button
var _stage: Control
var _buyer
var _poll := 0.0


func _ready() -> void:
	_main = get_parent()
	layer = 41  # über der Zielanzeige (40), unter den Zwischensequenzen (50)
	_prompt = Button.new()
	_prompt.name = "EnterArmoury"
	_prompt.visible = false
	_prompt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_prompt.add_theme_font_override("font", Style.font("title"))
	_prompt.add_theme_font_size_override("font_size", 15)
	_prompt.add_theme_color_override("font_color", Stores.TINT)
	for state: String in ["normal", "hover", "pressed"]:
		var panel := StyleBoxFlat.new()
		panel.set_border_width_all(2)
		panel.border_color = Stores.TINT
		panel.bg_color = Color("101332") if state == "normal" else Color("105570")
		_prompt.add_theme_stylebox_override(state, panel)
	add_child(_prompt)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt.offset_left = -158
	_prompt.offset_right = 158
	_prompt.offset_top = 82
	_prompt.offset_bottom = 126
	_prompt.pressed.connect(_open)


func _process(delta: float) -> void:
	if _stage != null:
		if not Stores.available(_buyer) or not _main.input_locked or not _main.hud.visible:
			_close()
		return
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = 0.2
	_prompt.visible = false
	if not _main._world_ready or _main.input_locked or not _main.hud.visible:
		return
	for agent in _main.squad.selected_agents():
		if Stores.available(agent):
			_buyer = agent
			_prompt.text = "ARMOURY   /   AGENT %02d   ▶" % int(agent.number)
			_prompt.visible = true
			return


func _open() -> void:
	if _stage != null or _main.input_locked or not Stores.available(_buyer) or not _main.squad.selected_agents().has(_buyer):
		return
	_prompt.visible = false
	_main.set_input_locked(true)
	var stage := Stage.new()
	stage.use_office = false
	stage.preload_rooms = false
	stage.ambient = false
	stage.backdrop_dim = 0.65
	stage.faction = Faction.current
	_stage = stage
	add_child(stage)
	var page := Screen.new()
	page.buyer = _buyer
	page.set_meta("holo_instant", true)
	page.back.connect(_close)
	page.setup(stage)
	stage.show_page(page)


func _close() -> void:
	if _stage == null:
		return
	_stage.hide()
	_stage.queue_free()
	_stage = null
	if _main.input_locked and _main.hud.visible and not Stores.Labs.mission_over():
		_main.set_input_locked(false)
