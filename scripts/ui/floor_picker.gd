extends Control
## floor_picker.gd – Stockwerkswähler für den Fahrstuhl eines Hochhauses. Öffnet sich mitten im Bild,
## sobald ein Agent an einem Aufzug steht (Taste F oder Klick auf den Aufzug, elevator_control.gd):
## alle Etagen des Hauses als Knöpfe von OBEN nach UNTEN wie auf einer echten Aufzugstafel, die Etage,
## auf der der Agent gerade steht, hervorgehoben und nicht anklickbar. Bei sehr hohen Häusern bekommt die
## Tafel eine zweite Spalte daneben (links die oberen Etagen, rechts die unteren), sonst ragt sie aus dem Bild.
## Ein Klick meldet floor_chosen(etage) und schließt das Fenster; während der Fahrt (set_busy) geht kein
## Klick durch. Schließen: Klick daneben, Esc oder nach der Wahl. Ein zweites Öffnen baut die Liste nur neu
## auf – es gibt immer nur dieses eine Fenster.
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Die Kacheln sind die HALTESTELLEN des
## Aufzugs (building_interiors.lift_stops, unten -> oben: B2, B1, Erdgeschoss .. Dach), nicht mehr „Etage 0 .. n-1“.
## Keller sind intern die Ebenen 28/29 (levels.gd) – die Lage einer Kachel ist deshalb ihr Index in dieser Liste
## (stop_index), gemeldet wird aber die INTERNE Ebene, genau die Zahl, die building_interiors.ride erwartet.
## Aufbau und Farben wie weapon_picker.gd, damit das HUD aus einem Guss bleibt. Die Kacheln sind bewusst
## groß und die Flächen kräftig: Das Bild wird in halber Auflösung gerendert, dünne Linien gehen dabei unter.

## Der Spieler hat eine Etage angeklickt: die INTERNE Ebene (0 = Erdgeschoss, 1.. = Obergeschosse, floor_count = Dach,
## 28/29 = Keller B1/B2, levels.gd) – unverändert an building_interiors.ride weiterzureichen.
signal floor_chosen(floor_index: int)
## Das Fenster ist gerade aufgegangen (hud.gd schließt dann das Waffenfenster, damit nichts übereinander liegt).
signal opened

const Levels = preload("res://scripts/world/levels.gd")

const ITEM_SIZE := Vector2(190.0, 46.0)   # mindestens so groß wie im weapon_picker (150x54), sonst Pixelbrei
const ROWS_PER_COLUMN := 8                # mehr Etagen -> weitere Spalte (ein 40-m-Haus hat 13 Etagen)
const FONT_ITEM := 15
const FONT_TITLE := 15
const FONT_INFO := 12
const COL_BG := Color(0.05, 0.03, 0.11, 0.97)
const COL_BORDER := Color(0.45, 0.3, 0.8)
const COL_ITEM := Color(0.1, 0.06, 0.2)
const COL_ITEM_HOVER := Color(0.18, 0.11, 0.33)
const COL_CURRENT := Color(0.3, 0.95, 1.0)
const COL_TEXT := Color(0.6, 0.85, 1.0)
const COL_TITLE := Color(0.3, 0.95, 1.0)
const COL_BUSY := Color(1.0, 0.75, 0.25)
const COL_DISABLED := Color(0.35, 0.4, 0.55)
## Das DACH ist die einzige Kachel, die keine Etage ist. Bei zwei Spalten steht sie oben LINKS und daneben
## eine Zahl aus der Mitte des Hauses ("DACH | 3. OG") – ohne eigene Farbe liest man die Tafel dann als Liste
## von Gleichem und übersieht, dass die oberste Wahl ins Freie führt. Amber ist im ganzen Spiel die Farbe des
## Aufzugs (Türrahmen, Bake auf dem Dach), deshalb hebt sie genau diese eine Kachel ab.
const COL_ROOF := Color(1.0, 0.78, 0.4)
## KELLER-Kacheln in Grün: Wie das Dach führt die Wahl in eine andere Welt (unter die Straße, der Boden öffnet sich),
## und zuunterst in der letzten Spalte sähen B1/B2 sonst aus wie zwei weitere Etagen. Grün ist im HUD noch frei
## (Cyan = hier, Amber = Dach und Aufzug, Violett = Rahmen).
const COL_BASEMENT := Color(0.45, 1.0, 0.6)
const NO_ACCENT := Color(0.0, 0.0, 0.0, 0.0)

## Ist die oberste Etage über der Erde (Ebene _floors - 1) das DACH und nicht bloß das nächste Obergeschoss?
## elevator_control setzt das aus interiors.lift_at()["rooftop"], bevor es open() ruft.
var rooftop := false
## Zahl der Kellergeschosse (0 .. Levels.MAX_BASEMENTS). elevator_control setzt das aus lift_at()["basements"] bzw.
## interiors.basements_of, bevor es open() ruft. Ohne ausdrückliche Haltestellen baut open() daraus dieselbe Liste wie
## building_interiors.lift_stops.
var basements := 0

var _agent
var _floors := 0                 # wählbare Etagen ÜBER der Erde (Erdgeschoss .. Dach), wie lift_at()["floors"]
var _current := 0                # INTERNE Ebene, auf der der Agent steht
var _busy := false
var _panel: PanelContainer
var _title: Label
var _info: Label
var _columns: HBoxContainer
var _stops: Array[int] = []      # Haltestellen unten -> oben (interne Ebenen); Index = Lage der Kachel (stop_index)
var _items: Array[Button] = []   # Index = Lage in _stops


func _init() -> void:
	name = "FloorPicker"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # Klicks daneben schließen, nicht in die Welt durchreichen
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(COL_BG, COL_BORDER, 2, 12))
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", FONT_TITLE)
	_title.add_theme_color_override("font_color", COL_TITLE)
	column.add_child(_title)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 8)
	column.add_child(_columns)

	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(ITEM_SIZE.x, 0.0)
	_info.add_theme_font_size_override("font_size", FONT_INFO)
	_info.add_theme_color_override("font_color", COL_TEXT)
	column.add_child(_info)


## Name einer Etage, wie er auf der Tafel und in Meldungen steht. Das DACH liegt nicht im Etagenraster –
## es ist die oberste wählbare Nummer eines Hauses mit Dachzugang und heißt deshalb nicht "8. OG".
## Die Namen selbst stehen in Levels.label (eine Stelle für Tafel, Banner, Briefing und Editor): Ein Keller heißt dort
## immer BASEMENT n, nie GROUND FLOOR oder ROOF. Negative Werte (draußen) heißen hier wie früher Erdgeschoss.
static func floor_name(floor_index: int, is_rooftop := false) -> String:
	return Levels.label(maxi(floor_index, 0), is_rooftop and not Levels.is_basement(floor_index))


## Ist diese Ebene das Dach? Nur die oberste über der Erde, und nur in einem Haus mit Dachzugang.
func _is_roof(level: int) -> bool:
	return rooftop and level == _floors - 1 and not Levels.is_basement(level)


## Öffnet die Tafel für agent: floors = wählbare Etagen über der Erde (Erdgeschoss mitgezählt, Dach als oberste),
## current = INTERNE Ebene, auf der er steht, companions = wie viele ausgewählte Agenten mitfahren.
## stops = Haltestellen unten -> oben (building_interiors.lift_stops); leer = aus basements und floors gebaut, dieselbe
## Folge wie lift_stops. Steht der Agent auf keiner Haltestelle, ist keine Kachel hervorgehoben (es wird nichts still
## auf die nächste Etage umgebogen – früher klemmte clampi das auf 0 .. floors-1, ein Keller wäre so zum Dach geworden).
func open(agent, floors: int, current: int, companions := 0, stops: Array = []) -> void:
	_agent = agent
	_floors = maxi(1, floors)
	_stops.clear()
	if stops.is_empty():
		for d: int in range(clampi(basements, 0, Levels.MAX_BASEMENTS), 0, -1):
			_stops.append(Levels.basement(d))
		for level: int in range(_floors):
			_stops.append(level)
	else:
		for level: Variant in stops:
			_stops.append(int(level))
	_current = current
	var number := int(agent.get("number")) if agent != null else 0
	_title.text = "ELEVATOR · AGENT %d" % number
	if companions > 0:
		_title.text += "  (+%d PASSENGERS)" % companions
	_rebuild_items()
	_set_busy_look()
	visible = true
	opened.emit()
	# Tafel mitten ins Bild – sie gehört zu keiner Kachel, sondern zum Haus unter der Kamera
	_panel.reset_size()
	var panel_size := _panel.get_combined_minimum_size()
	_panel.position = ((size - panel_size) / 2.0).floor()
	_panel.position.x = clampf(_panel.position.x, 8.0, maxf(8.0, size.x - panel_size.x - 8.0))
	_panel.position.y = clampf(_panel.position.y, 8.0, maxf(8.0, size.y - panel_size.y - 8.0))


func close() -> void:
	visible = false
	_agent = null


## Während der Fahrt: Knöpfe gesperrt, Kopfzeile zeigt es an. Das Fenster ist dann meist schon zu –
## der Zustand greift, falls es in der Zeit trotzdem geöffnet wird.
func set_busy(busy: bool) -> void:
	_busy = busy
	if visible:
		_set_busy_look()


func is_busy() -> bool:
	return _busy


func _gui_input(event: InputEvent) -> void:
	# Klick neben das Fenster
	if event is InputEventMouseButton and event.pressed:
		close()
		accept_event()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


## level ist die INTERNE Ebene der Kachel (siehe floor_chosen).
func _choose(level: int) -> void:
	if _busy or level == _current:
		return
	var agent = _agent
	close()
	if agent != null:
		floor_chosen.emit(level)


## Liste neu aufbauen: von oben nach unten (Dach zuoberst, Keller zuunterst in der letzten Spalte), bei vielen
## Haltestellen auf mehrere gleich hohe Spalten verteilt.
func _rebuild_items() -> void:
	for child in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	_items.clear()
	_items.resize(_stops.size())
	var count := maxi(_stops.size(), 1)
	var column_count := ceili(float(count) / float(ROWS_PER_COLUMN))
	var rows := ceili(float(count) / float(column_count))
	var index := _stops.size() - 1
	for _column in column_count:
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 6)
		_columns.add_child(list)
		for _row in rows:
			if index < 0:
				break
			var item := _make_item(_stops[index])
			list.add_child(item)
			_items[index] = item
			index -= 1
	_info.custom_minimum_size = Vector2(column_count * (ITEM_SIZE.x + 8.0), 0.0)


func _make_item(floor_index: int) -> Button:
	var item := Button.new()
	item.custom_minimum_size = ITEM_SIZE
	item.focus_mode = Control.FOCUS_NONE
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override("font_size", FONT_ITEM)
	item.add_theme_color_override("font_color", COL_TEXT)
	item.add_theme_color_override("font_hover_color", COL_CURRENT)
	item.add_theme_color_override("font_pressed_color", COL_CURRENT)
	item.add_theme_color_override("font_hover_pressed_color", COL_CURRENT)
	item.pressed.connect(_choose.bind(floor_index))
	var current := floor_index == _current
	item.text = floor_name(floor_index, _is_roof(floor_index)) + ("   (HERE)" if current else "")
	item.disabled = current
	var accent := _accent(floor_index)
	if accent.a > 0.0:
		item.add_theme_color_override("font_color", accent)
	_style_item(item, current, accent)
	return item


## Eigene Farbe einer Kachel: Amber fürs Dach, Grün für Keller; NO_ACCENT = gewöhnliche Etage.
func _accent(level: int) -> Color:
	if Levels.is_basement(level):
		return COL_BASEMENT
	if _is_roof(level):
		return COL_ROOF
	return NO_ACCENT


## Aktuelle Etage: heller Rand, keine Hover-Farbe – sie ist nicht wählbar, aber die wichtigste Angabe.
## Dach (Amber, COL_ROOF) und Keller (Grün, COL_BASEMENT) bekommen ihren Rand, solange man nicht selbst darauf steht.
func _style_item(item: Button, current: bool, accent := NO_ACCENT) -> void:
	var marked := accent.a > 0.0
	var border := COL_CURRENT if current else (accent if marked else COL_BORDER.darkened(0.3))
	var width := 2 if current or marked else 1
	item.add_theme_stylebox_override("normal", _box(COL_ITEM, border, width, 4))
	item.add_theme_stylebox_override("hover", _box(COL_ITEM_HOVER, COL_BORDER, width, 4))
	item.add_theme_stylebox_override("pressed", _box(COL_ITEM_HOVER, COL_CURRENT, 2, 4))
	item.add_theme_stylebox_override("disabled", _box(COL_ITEM_HOVER if current else COL_ITEM, border, width, 4))
	item.add_theme_color_override("font_disabled_color", COL_CURRENT if current else COL_DISABLED)


## Kopf- und Fußzeile je nach Zustand; während der Fahrt sind alle Knöpfe gesperrt.
func _set_busy_look() -> void:
	if _busy:
		_title.add_theme_color_override("font_color", COL_BUSY)
		_info.text = "ELEVATOR MOVING – PLEASE WAIT"
	else:
		_title.add_theme_color_override("font_color", COL_TITLE)
		var place := "ON THE ROOF" if _is_roof(_current) else _place_text(_current)
		_info.text = "%s · NOW %s · CLICK = RIDE, ESC = CANCEL" % [_count_text(), place]
	for index in _items.size():
		var item: Button = _items[index]
		if item != null:
			item.disabled = _busy or _stops[index] == _current


## Wo der Agent steht, für die Fußzeile: "ON THE GROUND FLOOR", "ON FLOOR 3", "IN BASEMENT 1".
func _place_text(level: int) -> String:
	if Levels.is_basement(level):
		return "IN " + Levels.label(level)
	return ("ON THE " if level <= 0 else "ON ") + floor_name(level)


## Umfang des Hauses für die Fußzeile, etwa "8 FLOORS + ROOF + 2 BASEMENTS". Das Dach ist keine Etage: "9 FLOORS" für
## acht Geschosse und ein Dach wäre schlicht falsch gezählt. Eingeschossig mit Dach (Kaserne, Tempeltor, kleine
## Zentralen: Liftkiosk in der Halle) heißt "GROUND FLOOR + ROOF", eingeschossig mit Keller (hat seit den Kellern auch
## einen Aufzug) "GROUND FLOOR + 1 BASEMENT" – "1 FLOORS" wäre falsch. Die Keller zählen aus den Haltestellen, nicht aus
## basements: Die Tafel nennt, was sie anbietet.
func _count_text() -> String:
	var above := _floors - 1 if rooftop else _floors
	var count := "GROUND FLOOR" if above <= 1 else "%d FLOORS" % above
	if rooftop:
		count += " + ROOF"
	var cellars := 0
	for level: int in _stops:
		if Levels.is_basement(level):
			cellars += 1
	if cellars == 1:
		count += " + 1 BASEMENT"
	elif cellars > 1:
		count += " + %d BASEMENTS" % cellars
	return count


static func _box(bg: Color, border: Color, border_width: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_content_margin_all(padding)
	return style
