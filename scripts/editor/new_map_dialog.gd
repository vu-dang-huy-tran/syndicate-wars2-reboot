extends RefCounted
## new_map_dialog.gd – Der Dialog „NEW MISSION“: Womit fängt die Karte an?
##   EMPTY GROUND   – nur Boden (Beton, Erde oder Asphaltfläche), Himmel und Gelände. Straßen und Häuser zeichnet man
##                    selbst (CITY › ROADS / HOUSES). Das ist die „absolute Freiheit“, die der Nutzer wollte.
##   GENERATED CITY – die gewürfelte Rasterstadt wie bisher, mit dem bisherigen CITY-Werkzeug.
## Erscheint bei NEU (Strg+N) und beim Öffnen des Editors ohne Datei und ohne Sicherung – dann noch VOR dem Stadtbau
## über dem Ladeschirm (sonst würde erst die ganze Rasterstadt gebaut und gleich wieder verworfen).
##
## open(parent, on_pick): parent ist entweder die Editor-Oberfläche (editor_ui.gd: dann als dessen Dialog mit
## Vorhang, ESC schließt) oder ein beliebiges Control (Ladeschirm). on_pick.call(kind, ground_style) mit
## kind "empty" | "generated".

const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")

## Bodenarten der leeren Karte: [Wert, Knopf, Erklärung] – der Wert landet in layout.map.ground
const STYLES := [
	["concrete", "CONCRETE", "Grey slabs – a clean, neutral city floor"],
	["dirt", "DIRT", "Bare wasteland – good for outskirts and slums"],
	["asphalt_lot", "ASPHALT LOT", "One huge dark parking lot – wet and shiny in the rain"],
]


static func open(parent: Object, on_pick: Callable) -> void:
	var box: VBoxContainer = null
	var close := Callable()
	if parent != null and parent.has_method("_open_modal"):
		box = parent.call("_open_modal", "NEW MISSION", 760.0, "new_map")
		close = Callable(parent, "close_dialog")
	elif parent is Control:
		var own := _own_modal(parent as Control)
		box = own[0]
		close = own[1]
	if box == null:
		return
	_fill(box, on_pick, close, parent != null and parent.has_method("_open_modal"))


## Eigener Vorhang + Tafel (Ladeschirm: dort gibt es die Editor-Oberfläche noch nicht)
static func _own_modal(parent: Control) -> Array:
	var layer := Control.new()
	layer.name = "NewMapDialog"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.theme = EditorTheme.build()
	parent.add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	panel.add_theme_stylebox_override("panel", EditorTheme.box(EditorTheme.COL_PANEL, EditorTheme.COL_PANEL_EDGE, 10, 2, 14.0))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	Form.heading(box, "NEW MISSION").add_theme_font_size_override("font_size", 16)
	return [box, func() -> void: layer.queue_free()]


static func _fill(box: VBoxContainer, on_pick: Callable, close: Callable, can_cancel: bool) -> void:
	Form.note(box, "How should the map start?", EditorTheme.COL_TEXT).add_theme_font_size_override("font_size", 14)
	var pick := func(kind: String, style: String) -> void:
		if close.is_valid():
			close.call()
		if on_pick.is_valid():
			on_pick.call(kind, style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	# Links: leeres Gelände – die neue Hauptsache, darum zuerst und hervorgehoben
	var empty := Form.card(row, EditorTheme.COL_CYAN)
	(empty.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Form.heading(empty, "EMPTY GROUND").add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	Form.note(empty, "Start from nothing and build your own city: draw streets anywhere – curves, any angle, " +
		"crossings – and place houses along them. Everything shows at once.", EditorTheme.COL_TEXT)
	Form.note(empty, "Pick the ground:")
	for s: Array in STYLES:
		var style := String(s[0])
		var b := Form.button(empty, String(s[1]), func() -> void: pick.call("empty", style), String(s[2]))
		b.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
		b.custom_minimum_size = Vector2(0.0, 34.0)
	# Rechts: die gewürfelte Stadt wie bisher
	var generated := Form.card(row, EditorTheme.COL_PANEL_EDGE)
	(generated.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Form.heading(generated, "GENERATED CITY")
	Form.note(generated, "The ready-made city of the game: 15 × 15 blocks, landmarks, traffic and crowds. Change " +
		"blocks, districts, streets and hills with the CITY tool.", EditorTheme.COL_TEXT)
	Form.spacer(generated)
	var g := Form.button(generated, "GENERATED CITY", func() -> void: pick.call("generated", ""),
		"Today's city – takes a few seconds to build")
	g.custom_minimum_size = Vector2(0.0, 34.0)
	Form.note(box, "Tip: on an empty map press 9 (CITY) and K (ROADS), then click on the ground to start your first street.")
	if can_cancel:
		var bar := HBoxContainer.new()
		bar.alignment = BoxContainer.ALIGNMENT_END
		box.add_child(bar)
		Form.button(bar, "CANCEL", func() -> void:
			if close.is_valid():
				close.call())
