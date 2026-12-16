extends RefCounted
## editor_form.gd – Bausteine für die Formulare des Missionseditors (Inspektor, Regeln, Missionsdaten). Jede
## Funktion baut EIN Bedienelement, hängt es an parent und meldet Änderungen über einen Callable. So bleiben die
## Formulare selbst kurz: eine Zeile je Feld.
##
## Änderungen an Textfeldern kommen erst beim Bestätigen oder Verlassen des Felds (nicht je Tastendruck): Jede
## Änderung ist ein Rückgängig-Schritt, und „MISSION BRIEFING“ sollten nicht 15 Schritte sein.
##
## Alles ist abwärtskompatibel erweitert (Erklärungen per Tooltip, Gruppen in Auswahllisten, Beschriftung über
## dem Feld): Der Nutzer ist kein Programmierer – jedes Feld soll sagen können, was es tut, ohne dass die
## Formulare länger werden.

const EditorTheme = preload("res://scripts/editor/editor_theme.gd")

const LABEL_WIDTH := 92.0
## Eintrag [SEP, "ÜBERSCHRIFT"] in einer Auswahlliste = Trennzeile mit Gruppenname (Waffen / Ausrüstung …).
## Ein Steuerzeichen vorne, damit kein echter Wert (Waffen-ID, Figuren-ID) je damit verwechselt wird.
const SEP := "\u0001sep"


## Beschriftung links bzw. über einem Feld. Mit hint: Tooltip und Hilfe-Mauszeiger, damit man sieht, dass das
## Überfahren etwas erklärt.
static func _caption(caption: String, hint := "") -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	label.add_theme_font_size_override("font_size", 12)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if hint != "":
		label.tooltip_text = hint
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.mouse_default_cursor_shape = Control.CURSOR_HELP
	return label


static func row(parent: Control, caption: String, hint := "") -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Die Erklärung auch über dem Feld selbst: Felder ohne eigenen Tooltip (Zahlenfelder) zeigen die ihrer Zeile
	box.tooltip_text = hint
	parent.add_child(box)
	if caption != "":
		var label := _caption(caption, hint)
		label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
		box.add_child(label)
	return box


## Beschriftung auf eigener Zeile, darunter das Feld in voller Breite – für lange Auswahltexte in schmalen
## Spalten (linkes Werkzeugfeld), die neben einer 92-px-Beschriftung abgeschnitten würden.
static func stacked(parent: Control, caption: String, hint := "") -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.tooltip_text = hint
	parent.add_child(box)
	if caption != "":
		box.add_child(_caption(caption, hint))
	return box


static func heading(parent: Control, text: String) -> Label:
	var label := EditorTheme.heading(text)
	parent.add_child(label)
	return label


static func note(parent: Control, text: String, color := EditorTheme.COL_DIM) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 12)
	label.custom_minimum_size = Vector2(60.0, 0.0)
	parent.add_child(label)
	return label


## Anleitungstext (Schritte, „was jetzt?“): heller und größer als note(), die für Nebensächliches gedacht ist –
## COL_DIM auf der Platte ist für Anweisungen zu schwach.
static func hint(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
	label.add_theme_font_size_override("font_size", 13)
	label.custom_minimum_size = Vector2(60.0, 0.0)
	parent.add_child(label)
	return label


static func separator(parent: Control) -> void:
	parent.add_child(HSeparator.new())


## Leerer, dehnbarer Platzhalter in einer Zeile – schiebt z. B. das ✕ einer Karte an den rechten Rand
static func spacer(parent: Control) -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


static func button(parent: Control, text: String, on_press: Callable, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## Knopf ohne Kasten, der erst beim Überfahren einen Rahmen zeigt – für anklickbare Listenzeilen (Checkliste,
## Verweise ins Skript), die nicht wie eine Wand aus Knöpfen wirken sollen.
static func flat_style(b: Button) -> void:
	var clear := EditorTheme.box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 4, 0, 4.0)
	var hover := EditorTheme.box(Color(EditorTheme.COL_BUTTON_HOVER, 0.55), EditorTheme.COL_CYAN.darkened(0.3), 4, 1, 4.0)
	var pressed := EditorTheme.box(EditorTheme.COL_BUTTON_PRESSED, EditorTheme.COL_CYAN, 4, 1, 4.0)
	b.add_theme_stylebox_override("normal", clear)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", clear)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


## Flacher, linksbündiger Knopf, der wie ein Verweis aussieht. Der Text bricht um statt abgeschnitten zu werden.
static func link(parent: Control, text: String, on_press: Callable, color := EditorTheme.COL_CYAN, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.35))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	flat_style(b)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## Auswahlliste. items: [[Wert, Anzeige], …], [[Wert, Anzeige, Tooltip], …] oder [Wert, …] (Anzeige = Wert in
## Großbuchstaben). [SEP, "TITEL"] fügt eine Trennzeile mit Gruppenname ein.
## Der Tooltip der Liste ist immer der volle Text der Auswahl – abgeschnittene Texte bleiben so lesbar.
static func option(parent: Control, items: Array, value: Variant, on_change: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.fit_to_longest_item = false
	o.clip_text = true
	var values: Array = []   # je Eintrag der Liste (auch Trennzeilen) ein Wert: Index = Eintragsindex
	var selected := -1
	for item: Variant in items:
		if item is Array and (item as Array).size() >= 2 and str(item[0]) == SEP:
			o.add_separator(String(item[1]))
			values.append(SEP)
			continue
		var v: Variant = item[0] if item is Array else item
		var text := String(item[1]) if item is Array else String(item).to_upper().replace("_", " ")
		o.add_item(text)
		values.append(v)
		if item is Array and (item as Array).size() > 2 and String(item[2]) != "":
			o.set_item_tooltip(o.item_count - 1, String(item[2]))
		if str(v) == str(value):
			selected = o.item_count - 1
	if selected < 0 and not values.is_empty():
		o.add_item("?  " + str(value))
		values.append(value)
		selected = o.item_count - 1
	o.select(selected)
	sync_tooltip(o)
	o.item_selected.connect(func(index: int) -> void:
		sync_tooltip(o)
		on_change.call(values[index]))
	parent.add_child(o)
	return o


## Tooltip einer Auswahlliste = Text der Auswahl (plus deren eigene Erklärung, falls vorhanden)
static func sync_tooltip(o: OptionButton) -> void:
	var i := o.selected
	if i < 0:
		o.tooltip_text = ""
		return
	var tip := o.get_item_tooltip(i)
	o.tooltip_text = o.get_item_text(i) + ("\n" + tip if tip != "" else "")


static func spin(parent: Control, value: float, lo: float, hi: float, step: float, on_change: Callable,
		suffix := "") -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.suffix = suffix
	s.allow_greater = false
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(80.0, 0.0)
	s.select_all_on_focus = true
	s.value_changed.connect(func(v: float) -> void: on_change.call(v))
	parent.add_child(s)
	return s


static func line(parent: Control, text: String, on_submit: Callable, placeholder := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.select_all_on_focus = false
	# Voller Text als Tooltip: lange Titel werden im schmalen Feld abgeschnitten
	e.tooltip_text = text
	var last := [text]
	var commit := func(value: String) -> void:
		if value != last[0]:
			last[0] = value
			e.tooltip_text = value
			on_submit.call(value)
	e.text_submitted.connect(func(value: String) -> void:
		commit.call(value)
		e.release_focus())
	e.focus_exited.connect(func() -> void: commit.call(e.text))
	parent.add_child(e)
	return e


static func text_area(parent: Control, text: String, on_submit: Callable, height := 90.0) -> TextEdit:
	var t := TextEdit.new()
	t.text = text
	t.custom_minimum_size = Vector2(0.0, height)
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var last := [text]
	t.focus_exited.connect(func() -> void:
		if t.text != last[0]:
			last[0] = t.text
			on_submit.call(t.text))
	parent.add_child(t)
	return t


static func check(parent: Control, text: String, value: bool, on_toggle: Callable, tooltip := "") -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.tooltip_text = tooltip
	c.toggled.connect(func(on: bool) -> void: on_toggle.call(on))
	parent.add_child(c)
	return c


## Schieberegler. Übernommen wird erst beim Loslassen (EIN Rückgängig-Schritt je Zug); value_label zeigt den
## Wert aber schon während des Ziehens. scrollable = false: Das Mausrad soll die Liste rollen und nicht still
## einen Wert verstellen, der dann nie gespeichert würde.
static func slider(parent: Control, value: float, lo: float, hi: float, step: float, on_change: Callable,
		value_label: Label = null, fmt := "%d %%") -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.scrollable = false
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(90.0, 18.0)
	s.focus_mode = Control.FOCUS_NONE
	var display := func(v: float) -> void:
		if value_label != null:
			value_label.text = fmt % (roundi(v) if fmt.contains("%d") else v)
	display.call(value)
	s.value_changed.connect(display)
	# Vergleich mit dem zuletzt übernommenen Wert statt des changed-Flags: Ein Klick auf die Leiste springt den
	# Wert, ohne dass das Flag davon weiß
	var last := [value]
	s.drag_ended.connect(func(_changed: bool) -> void:
		if not is_equal_approx(s.value, float(last[0])):
			last[0] = s.value
			on_change.call(s.value))
	parent.add_child(s)
	return s


## Mehrfachauswahl (Figuren für Alarm/Verstärkung): Knopf mit aufklappbarer Häkchenliste.
## items: [[Wert, Anzeige], …]; chosen: Array der gewählten Werte; on_change bekommt das neue Array.
static func multi(parent: Control, items: Array, chosen: Array, on_change: Callable, empty_text := "(NONE)") -> MenuButton:
	var m := MenuButton.new()
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.clip_text = true
	var popup := m.get_popup()
	popup.hide_on_checkable_item_selection = false
	var values: Array = []
	for item: Array in items:
		popup.add_check_item(String(item[1]))
		popup.set_item_checked(popup.item_count - 1, chosen.has(item[0]))
		values.append(item[0])
	var state: Array = chosen.duplicate()
	var caption := func() -> void:
		m.text = empty_text if state.is_empty() else ", ".join(PackedStringArray(state.map(func(v: Variant) -> String: return str(v))))
		m.tooltip_text = m.text
	caption.call()
	popup.id_pressed.connect(func(id: int) -> void:
		var index := popup.get_item_index(id)
		var v: Variant = values[index]
		if state.has(v):
			state.erase(v)
		else:
			state.append(v)
		popup.set_item_checked(index, state.has(v))
		caption.call()
		on_change.call(state.duplicate()))
	parent.add_child(m)
	return m


## Karte mit Rahmen (für Regeln, Ziele): gibt den inneren VBox-Container zurück
static func card(parent: Control, accent := EditorTheme.COL_PANEL_EDGE) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", EditorTheme.box(Color(0.08, 0.07, 0.2, 0.95), accent, 8, 1, 6.0))
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	return box
