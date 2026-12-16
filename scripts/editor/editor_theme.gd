extends RefCounted
## editor_theme.gd – Aussehen der Editor-Oberfläche (und des Missionsmenüs). Dieselbe Bildsprache wie das HUD
## (sw_chrome.gd): Indigo-Platten mit leuchtendem Rand, eingelassene fast schwarze Felder, Cyan für Aktives.
## Alles als EIN Theme, das am Wurzel-Control hängt – jedes Kind erbt es, niemand muss Farben einzeln setzen.

const Chrome = preload("res://scripts/ui/sw_chrome.gd")

# Deckend: Durch eine halb durchsichtige Tafel schimmerten die 3D-Beschriftungen der Stadt (Geisterschrift)
const COL_PANEL := Color(0.055, 0.045, 0.15, 1.0)
const COL_PANEL_EDGE := Color(0.30, 0.34, 0.80, 0.9)
const COL_BUTTON := Color(0.13, 0.11, 0.36)
const COL_BUTTON_HOVER := Color(0.21, 0.19, 0.54)
const COL_BUTTON_PRESSED := Color(0.30, 0.28, 0.82)
const COL_FIELD := Color(0.03, 0.022, 0.075)
const COL_TEXT := Chrome.COL_TEXT
const COL_DIM := Chrome.COL_TEXT_DIM
const COL_CYAN := Chrome.COL_CYAN
const COL_HOSTILE := Color(1.0, 0.28, 0.22)
const COL_NEUTRAL := Color(1.0, 0.82, 0.25)
const COL_CIVILIAN := Color(0.35, 1.0, 0.5)
const COL_AGENT := Color(0.25, 0.88, 1.0)
const COL_ITEM := Color(1.0, 0.6, 0.15)
const COL_ZONE := Color(0.85, 0.35, 1.0)
const COL_SHOT := Color(1.0, 1.0, 1.0)
const COL_CITY := Color(0.55, 0.75, 1.0)

const FONT_SIZE := 14


static func box(bg: Color, edge: Color, radius := 6, border := 1, pad := 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 2.0
	s.content_margin_right = pad + 2.0
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE
	var panel := box(COL_PANEL, COL_PANEL_EDGE, 10, 2, 8.0)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PopupPanel", panel)
	t.set_stylebox("panel", "PopupMenu", box(COL_PANEL, COL_PANEL_EDGE, 6, 1, 4.0))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("hover", "PopupMenu", box(COL_BUTTON_HOVER, COL_CYAN, 4, 1, 2.0))

	for kind: String in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		var edge := Color(0.36, 0.40, 0.92, 0.8)
		t.set_stylebox("normal", kind, box(COL_BUTTON, edge))
		t.set_stylebox("hover", kind, box(COL_BUTTON_HOVER, COL_CYAN.darkened(0.2)))
		t.set_stylebox("pressed", kind, box(COL_BUTTON_PRESSED, COL_CYAN))
		t.set_stylebox("hover_pressed", kind, box(COL_BUTTON_PRESSED, COL_CYAN))
		t.set_stylebox("focus", kind, StyleBoxEmpty.new())
		t.set_stylebox("disabled", kind, box(Color(0.08, 0.07, 0.16), Color(0.2, 0.2, 0.3)))
		t.set_color("font_color", kind, COL_TEXT)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_pressed_color", kind, Color.WHITE)
		t.set_color("font_hover_pressed_color", kind, Color.WHITE)
		t.set_color("font_disabled_color", kind, COL_DIM.darkened(0.3))
	# Ankreuzfelder ohne Kastenhintergrund: nur Häkchen + Text. Beim Überfahren ein leiser Schimmer – mit denselben
	# Innenabständen wie ohne, sonst springt der Text.
	for kind: String in ["CheckBox", "CheckButton"]:
		t.set_stylebox("normal", kind, _check_pad(Color(0, 0, 0, 0)))
		t.set_stylebox("hover", kind, _check_pad(Color(COL_CYAN, 0.10)))
		t.set_stylebox("pressed", kind, _check_pad(Color(0, 0, 0, 0)))
		t.set_stylebox("hover_pressed", kind, _check_pad(Color(COL_CYAN, 0.10)))
		t.set_stylebox("disabled", kind, _check_pad(Color(0, 0, 0, 0)))
	# Eigene Kästchen: Godots Standard (dunkelgrauer Rahmen) war auf dem Indigo-Grund fast unsichtbar – ein leeres
	# NOT oder RUN BETWEEN WAYPOINTS sah aus wie kein Bedienelement
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, 0.4))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true, 0.4))

	var field := box(COL_FIELD, Color(0.16, 0.45, 0.60, 0.9), 5, 1, 5.0)
	var field_focus := box(COL_FIELD, COL_CYAN, 5, 1, 5.0)
	for kind: String in ["LineEdit", "TextEdit", "SpinBox"]:
		t.set_stylebox("normal", kind, field)
		t.set_stylebox("focus", kind, field_focus)
		t.set_stylebox("read_only", kind, field)
		t.set_color("font_color", kind, Color.WHITE)
		t.set_color("caret_color", kind, COL_CYAN)
		t.set_color("selection_color", kind, Color(0.2, 0.5, 0.8, 0.6))
		t.set_color("font_placeholder_color", kind, COL_DIM)
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_stylebox("panel", "Tree", box(COL_FIELD, Color(0.16, 0.45, 0.60, 0.6), 6, 1, 4.0))
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	t.set_color("font_color", "Tree", COL_TEXT)
	t.set_color("font_selected_color", "Tree", Color.WHITE)
	t.set_stylebox("selected", "Tree", box(Color(0.2, 0.3, 0.7), COL_CYAN, 3, 1, 2.0))
	t.set_stylebox("selected_focus", "Tree", box(Color(0.2, 0.3, 0.7), COL_CYAN, 3, 1, 2.0))
	t.set_constant("v_separation", "Tree", 3)
	t.set_stylebox("panel", "ItemList", box(COL_FIELD, Color(0.16, 0.45, 0.60, 0.6), 6, 1, 4.0))
	t.set_color("font_color", "ItemList", COL_TEXT)
	t.set_stylebox("selected", "ItemList", box(Color(0.2, 0.3, 0.7), COL_CYAN, 3, 1, 2.0))
	t.set_stylebox("selected_focus", "ItemList", box(Color(0.2, 0.3, 0.7), COL_CYAN, 3, 1, 2.0))
	t.set_stylebox("tab_selected", "TabContainer", box(COL_BUTTON_PRESSED, COL_CYAN, 5, 1, 6.0))
	t.set_stylebox("tab_unselected", "TabContainer", box(COL_BUTTON, Color(0.36, 0.40, 0.92, 0.6), 5, 1, 6.0))
	t.set_stylebox("tab_hovered", "TabContainer", box(COL_BUTTON_HOVER, COL_CYAN.darkened(0.2), 5, 1, 6.0))
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", COL_TEXT)
	t.set_color("font_hovered_color", "TabContainer", Color.WHITE)
	var sep := StyleBoxLine.new()
	sep.color = Color(0.3, 0.34, 0.8, 0.5)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("scroll", "VScrollBar", box(Color(0.03, 0.02, 0.08, 0.6), Color(0, 0, 0, 0), 4, 0, 0.0))
	t.set_stylebox("grabber", "VScrollBar", box(Color(0.3, 0.3, 0.7), Color(0, 0, 0, 0), 4, 0, 0.0))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(COL_CYAN.darkened(0.3), Color(0, 0, 0, 0), 4, 0, 0.0))
	t.set_stylebox("slider", "HSlider", box(COL_FIELD, Color(0.16, 0.45, 0.60), 3, 1, 2.0))
	t.set_stylebox("grabber_area", "HSlider", box(COL_BUTTON_PRESSED, Color(0, 0, 0, 0), 3, 0, 2.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(COL_CYAN.darkened(0.2), Color(0, 0, 0, 0), 3, 0, 2.0))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.02, 0.02, 0.06, 0.96), COL_CYAN, 4, 1, 6.0))
	t.set_color("font_color", "TooltipLabel", COL_TEXT)
	return t


## Engere Knöpfe für volle Leisten (Leiste oben, Werkzeugraster, Etagenleiste): dieselben Farben wie build(), nur
## kleinere Schrift und weniger Innenrand. Hängt an einem Container und gilt für alle Knöpfe darin – was hier fehlt
## (Schriftfarben, Fokus), kommt weiter aus dem Theme der Wurzel.
static func compact(font_size := 13, pad := 3.0) -> Theme:
	var t := Theme.new()
	var edge := Color(0.36, 0.40, 0.92, 0.8)
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", kind, box(COL_BUTTON, edge, 6, 1, pad))
		t.set_stylebox("hover", kind, box(COL_BUTTON_HOVER, COL_CYAN.darkened(0.2), 6, 1, pad))
		t.set_stylebox("pressed", kind, box(COL_BUTTON_PRESSED, COL_CYAN, 6, 1, pad))
		t.set_stylebox("hover_pressed", kind, box(COL_BUTTON_PRESSED, COL_CYAN, 6, 1, pad))
		t.set_stylebox("disabled", kind, box(Color(0.08, 0.07, 0.16), Color(0.2, 0.2, 0.3), 6, 1, pad))
		t.set_font_size("font_size", kind, font_size)
	for kind: String in ["Label", "LineEdit"]:
		t.set_font_size("font_size", kind, font_size)
	return t


## Innenabstand der Ankreuzfelder (für alle Zustände gleich), optional mit Hintergrund
static func _check_pad(bg: Color) -> StyleBox:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(4)
	s.content_margin_left = 3.0
	s.content_margin_right = 5.0
	s.content_margin_top = 2.0
	s.content_margin_bottom = 2.0
	return s


## Kästchen 18 x 18 aus Code (keine Bilddatei): leer = dunkles Feld mit 2 px Cyan-Rand, an = Cyan gefüllt mit dunklem
## Haken. alpha < 1 für abgeschaltete Felder. Kantenglättung über den Abstand zur abgerundeten Kante.
static func _check_icon(checked: bool, alpha := 1.0) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var center := Vector2(n, n) * 0.5
	var half := center - Vector2(0.5, 0.5)
	var radius := 3.5
	var dark := Color(0.03, 0.02, 0.08)
	var ring := Color(COL_CYAN, 0.8)
	var tick: Array[Vector2] = [Vector2(4.6, 9.2), Vector2(7.6, 12.4), Vector2(13.6, 5.6)]
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var q := (p - center).abs() - (half - Vector2(radius, radius))
			var dist := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			var outer := clampf(0.5 - dist, 0.0, 1.0)
			if outer <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var color: Color
			if checked:
				var d := minf(_segment_distance(p, tick[0], tick[1]), _segment_distance(p, tick[1], tick[2]))
				color = COL_CYAN.lerp(dark, clampf(1.5 - d, 0.0, 1.0))   # Haken 2 px breit
			else:
				var inner := clampf(0.5 - (dist + 2.0), 0.0, 1.0)            # 2 px nach innen versetzt
				color = COL_FIELD.lerp(Color(ring.r, ring.g, ring.b), ring.a * (1.0 - inner))
			color.a = outer * alpha
			img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Überschrift einer Gruppe (Cyan, Großbuchstaben)
static func heading(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_color_override("font_color", COL_CYAN)
	label.add_theme_font_size_override("font_size", 13)
	return label


static func team_color(team: String) -> Color:
	match team:
		"hostile":
			return COL_HOSTILE
		"civilian":
			return COL_CIVILIAN
	return COL_NEUTRAL
