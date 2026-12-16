extends CanvasLayer
## editor_ui.gd – Die Oberfläche des Missionseditors: Leiste oben (Datei mit Speicherstand, Rückgängig, Missionsprüfung,
## Testspiel, Ansicht, Hilfe), Werkzeuge links mit ihren Einstellungen, rechts Inspektor / Objektliste / Skript /
## Mission / Briefing, unten Statuszeile, dazu Etagenleiste, Stadtkarte, Meldungen, Hinweisband und Dialoge.
## Die Formulare selbst bauen editor_inspector.gd (INSPECT), editor_script_panel.gd (SCRIPT, MISSION),
## editor_briefing_panel.gd (BRIEFING) und editor_tool_panel.gd (Einstellungen des Werkzeugs).
##
## Alles, was die Maus über der Oberfläche fängt, erreicht die 3D-Welt nicht: Die Wurzel lässt Klicks durch
## (MOUSE_FILTER_IGNORE), die Tafeln halten sie fest (MOUSE_FILTER_STOP) – der Editor fragt over_ui() ab.
## Ein offener Dialog legt einen dunklen Vorhang über alles: Solange er offen ist, ist nichts anderes klickbar.

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Districts = preload("res://scripts/data/districts.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Inspector = preload("res://scripts/editor/editor_inspector.gd")
const EditorMarkersRef = preload("res://scripts/editor/editor_markers.gd")
## Tafeln aus eigenen Dateien: SCRIPT/MISSION-Reiter und die Werkzeug-Einstellungen links. Beide laden weder diese
## Datei noch mission_editor.gd vor – kein preload-Kreis.
const ScriptPanel = preload("res://scripts/editor/editor_script_panel.gd")
const ToolPanel = preload("res://scripts/editor/editor_tool_panel.gd")
## BRIEFING-Reiter (was der Spieler vor dem Einsatz liest, Waffenkammer) – lädt weder diese Datei noch mission_editor.gd
const BriefingPanel = preload("res://scripts/editor/editor_briefing_panel.gd")
## Freie Karte: NEU-Dialog und die Live-Stadt (Probleme der Karte, Minikarte). Laden mission_editor.gd nicht vor.
const NewMapDialog = preload("res://scripts/editor/new_map_dialog.gd")
const LiveCity = preload("res://scripts/editor/editor_city_live.gd")
const Levels = preload("res://scripts/world/levels.gd")
## Werkzeug POLICE (Farbe des Knopfes, Minikarte)
const PoliceTool = preload("res://scripts/editor/editor_police_tool.gd")
## Kellerkacheln der Etagenleiste: dasselbe Grün wie die Kellerkacheln des Stockwerkswählers im Spiel
## (floor_picker.COL_BASEMENT) – hier als Zahl, damit der Editor die Spieltafel nicht vorladen muss.
const COL_BASEMENT := Color(0.45, 1.0, 0.6)

## CITY auf einer freien Karte: Hinweis und Schritte je Modus (statt der Rasterstadt-Texte in TOOLS)
const FREEFORM_CITY := {
	"roads": {"hint": "Click on the ground to draw a street · double-click, ENTER or right-click finishes · every change shows at once",
		"steps": "1. Click on the ground to start a street – every click adds a bend, curves round off by themselves.\n" +
			"2. End on a street = T-junction · cross one = crossing · end in the open = dead end.\n" +
			"3. Double-click, ENTER or right-click finishes · TAB switches to EDIT (drag junctions and bends)."},
	"houses": {"hint": "Click near a street to build a house – the door faces the street · drag = size · V = door · [ ] = floors",
		"steps": "1. Pick type and size on the left.\n2. Point near a street – the ghost snaps with its door to the street.\n" +
			"3. Click to build (drag = frontage, then depth) · click a house to move, resize or delete it."},
	"terrain": {"hint": "Paint hills and valleys – streets, paving and houses follow when you let go",
		"steps": "1. Pick RAISE, LOWER, SMOOTH or FLATTEN on the left.\n2. Hold the left mouse button and paint.\n" +
			"3. Let go – streets and houses in the painted area follow the new ground at once."},
	"paint": {"hint": "Paint lawns and shallow water · shows at once",
		"steps": "1. Pick GRASS, WATER or ERASE on the left.\n2. Hold the left mouse button and paint.\n3. SHIFT erases · CTRL + WHEEL = brush size."},
}

## Die Werkzeuge. key = Taste (mission_editor vergleicht mit OS.get_keycode_string), hint = Statuszeile/Tooltip,
## steps = zwei, drei nummerierte Zeilen für die INSPECT-Übersicht („CURRENT TOOL“).
const TOOLS := [
	{"id": "select", "name": "SELECT", "key": "1",
		"hint": "Click an object to select it · drag to move · R rotate · DEL delete · CTRL+D duplicate · click a building wall to open that floor",
		"steps": "1. Click a marker in the city – its form opens on the right.\n2. Drag it to move it · R turns it · DEL deletes it.\n3. Click a building to open its floors · drag empty ground to pan."},
	{"id": "agent", "name": "AGENTS", "key": "2",
		"hint": "Click to set the start of the chosen agent (then the next one follows) · click a building wall to open that floor · ESC = done",
		"steps": "1. Pick an agent on the left – or click one in the city.\n2. Click the ground – or a building wall to open a floor.\n3. His weapons are in the form on the right · ESC = done"},
	{"id": "enemy", "name": "ENEMY", "key": "3",
		"hint": "Click to place the chosen enemy – again and again · click a building wall to open that floor · ESC = done",
		"steps": "1. Pick role, weapon and behaviour on the left.\n2. Click the ground – or a building wall to open a floor.\n3. Drag to move · ESC = done"},
	{"id": "person", "name": "PERSON", "key": "4",
		"hint": "Click to place a civilian or neutral person · click a building wall to open that floor · ESC = done",
		"steps": "1. Pick team, role and behaviour on the left.\n2. Click the ground – or a building wall to open a floor.\n3. Drag to move · ESC = done"},
	# MILITIA SPIDER (Taste M ist frei): direkt hinter den Personen-Werkzeugen, damit man sie bei den Einheiten findet
	{"id": "spider", "name": "SPIDER", "key": "M",
		"hint": "Click a roof or a street: places a MILITIA SPIDER. It walks over roofs and up walls. Then click roofs to give it a route · ESC = done",
		"steps": "1. Click a roof or a street – the spider stands there, its feet on a 7.8 m ring (the circle).\n" +
			"2. Then click ROOFS for its patrol route – a street point sends it down into the canyon · ENTER = route done.\n" +
			"3. Drag it to move · R turns it · ESC = done"},
	# POLICE VEHICLE (Taste P, Nutzer 2026-10-21): Streifenwagen, Polizei-Bulli, Flugstreife MIT Besatzung – setzen, Geist und
	# Ziehen führt editor_police_tool.gd (Kind der Marker), die Einstellungen links editor_tool_panel._police_brush
	{"id": "police", "name": "POLICE", "key": "P",
		"hint": "Click the street: places a police vehicle with its crew – patrol car, police van (up to 8) or air patrol · drag one = move · ESC = done",
		"steps": "1. Pick PATROL CAR, POLICE VAN or AIR PATROL on the left and how many officers sit in it.\n" +
			"2. Click the street – it stands along the street like in the game. Drag it to move it.\n" +
			"3. The crew decides itself: shoot from the windows or get out · ESC = done"},
	# ITEM (Kennung bleibt "weapon", Taste 5): legt Waffen UND Missionsgegenstände (Koffer, Datenkern …) an den Boden –
	# Nutzer 2026-10-12: „einen Koffer aus einer Zentrale stehlen und zu einem Punkt bringen“
	{"id": "weapon", "name": "ITEM", "key": "5",
		"hint": "Click to drop the chosen weapon or mission item (briefcase …) on the street, a roof or an open floor · click a building wall to open that floor · ESC = done",
		"steps": "1. Pick a weapon – or a MISSION ITEM (briefcase, data core …) at the top of the list.\n2. Click the ground – or a building wall to open a floor (an HQ office, a vault …).\n3. Agents pick it up · for a mission item: select it, + BRING TO ZONE ▾ · ESC = done"},
	{"id": "patrol", "name": "PATROL", "key": "6",
		"hint": "Select a person, then click waypoints in order · ENTER or right-click = done",
		"steps": "1. Select a person – or place one with PATROL behaviour.\n2. Click the waypoints in walking order.\n3. Drag a waypoint to move it · ENTER = done"},
	{"id": "zone", "name": "ZONE", "key": "7",
		"hint": "Click to mark a named zone (extraction point, ambush area …) for the script · click a building wall to open that floor · ESC = done",
		"steps": "1. Give the zone a name and a size on the left.\n2. Click the ground – or a building wall to open a floor.\n3. Use it in SCRIPT (agents reach it, ambush …) · ESC = done"},
	{"id": "camera", "name": "CUTSCENE", "key": "8",
		"hint": "Fly the camera to a view and press C to record a cutscene shot · ESC = done",
		"steps": "1. Pick or start a cutscene on the left.\n2. Move the camera like in the game (WASD, Q/E, wheel).\n3. Press C to record the view as a shot · ESC = done"},
	{"id": "city", "name": "CITY", "key": "9",
		"hint": "Buildings, districts, streets, hills, grass & water · REBUILD CITY (F6) applies",
		"steps": "1. Pick a mode: buildings, districts, streets, hills or grass & water.\n2. Click or paint blocks in the city.\n3. REBUILD CITY (F6) builds it – grass & water show at once."},
	{"id": "props", "name": "FURNITURE", "key": "0",
		"hint": "Click to place street lights, benches, crates … · right-click removes one · ESC = done",
		"steps": "1. Pick a piece on the left · R turns it.\n2. Click the ground to place it.\n3. Right-click a piece to remove it · ESC = done"},
	{"id": "assets", "name": "ORIGINALS", "key": "B",
		"hint": "Search objects from the original game, pick one, click to place it · ESC = done",
		"steps": "1. Search or browse the objects on the left.\n2. Pick one, click the ground to place it · R turns it.\n3. Right-click one to remove it · ESC = done"},
]

## Gruppen des Werkzeugrasters links: [Überschrift, Tooltip, Werkzeug-Kennungen]. Tasten und Kennungen bleiben, wie sie waren.
const TOOL_GROUPS := [
	["EDIT", "Select, move, turn and delete what is already placed", ["select"]],
	["PEOPLE", "Who is in the mission: your agents, enemies, civilians, spiders, police with crews",
		["agent", "enemy", "person", "spider", "police"]],
	["MISSION", "What the mission is about: items to take, zones to reach, patrol routes, cutscene shots",
		["weapon", "patrol", "zone", "camera"]],
	["WORLD", "The city itself: buildings, streets, hills, furniture and objects from the original game",
		["city", "props", "assets"]],
]

## Ablauf „So entsteht eine Mission“ für die Hilfe (F1) – stand vorher als Textwand in der INSPECT-Übersicht
const HOW_TO := [
	["1  PEOPLE", "AGENTS (2) sets the squad start · ENEMY (3) / PERSON (4) place everyone else · select a person for weapon, behaviour and + GIVE ORDERS (walk, plant a bomb, take a briefcase, leave)."],
	["2  MISSION", "ITEM (5) drops weapons or mission items (briefcase, data core) · ZONE (7) marks places (EXTRACT) · PATROL (6) routes · CUTSCENE (8): fly the camera, C records a shot."],
	["3  SCRIPT", "SCRIPT tab: OBJECTIVES (how to win), DEFEAT, RULES (WHEN … DO …). Shortcut: select any thing and use + WHEN … ▾ (gate opens, enemies appear, cutscene plays)."],
	["4  BRIEFING", "BRIEFING tab: sender, location, text, voice, intel pages, target files, map, armoury · MISSION tab: campaign, place in it, reward, city life."],
	["5  WORLD", "CITY (9): buildings, districts, streets, hills, grass & water · FURNITURE (0) · ORIGINALS (B) · REBUILD CITY (F6) applies grid changes."],
	["6  TEST", "▶ SAVE & PLAY (F5) · the chip next to it says READY or lists the problems · F5 in the game comes back here."],
]

## Alle Tasten und Mausgriffe für die Hilfe (F1), nach Aufgaben geordnet: [Gruppe, [[Taste, Wirkung], …]]
const SHORTCUTS := [
	["CAMERA", [
		["WASD / ARROWS", "move"],
		["Q / E", "turn"],
		["WHEEL", "zoom (SHIFT + WHEEL = fast)"],
		["RIGHT-DRAG", "orbit (or ALT + LEFT-DRAG)"],
		["MIDDLE-DRAG", "pan (or drag empty ground with SELECT)"],
		["T / G", "top view / game view"],
		["F", "fly to the selection (nothing selected = whole mission)"],
	]],
	["SELECT & MOVE", [
		["CLICK", "select"],
		["DRAG", "move"],
		["R / SHIFT + R", "rotate"],
		["DEL", "delete"],
		["CTRL + D", "duplicate"],
		["ESC", "done / cancel"],
	]],
	["PLACE", [
		["1–9, 0, B", "pick a tool"],
		["M", "SPIDER: place a militia spider (then click roofs for its route)"],
		["P", "POLICE: place a patrol car, police van or air patrol with its crew"],
		["RIGHT-CLICK", "stop placing / remove"],
		["CTRL + WHEEL", "brush size"],
		["ENTER", "finish a patrol route"],
	]],
	["STREETS & HOUSES (EMPTY-GROUND MAPS)", [
		["K / H", "draw streets / place houses"],
		["CLICK", "next point of the street"],
		["DOUBLE-CLICK / ENTER / RIGHT-CLICK", "finish the street"],
		["BACKSPACE / ESC", "take back a point / drop the street"],
		["CTRL / SHIFT / ALT", "sharp corner / 15° steps / no snapping"],
		["TAB", "streets: DRAW ↔ EDIT (drag junctions and bends)"],
		["V / R / [ ]", "house door side / turn a free house / floors"],
		["SHIFT + CLICK", "place a house freely (not at a street)"],
	]],
	["FLOORS", [
		["CLICK A BUILDING WALL", "open that floor"],
		["PAGE UP / PAGE DOWN", "floor up / down"],
		["HOME", "close the building"],
	]],
	["FILE & TEST", [
		["CTRL + N / O / S", "new / open / save"],
		["CTRL + SHIFT + S", "save as"],
		["CTRL + Z / Y", "undo / redo"],
		["F5", "save & play"],
		["SHIFT + F5", "briefing preview, then play"],
		["F6", "rebuild city"],
		["F1", "this help"],
		["L", "labels on / off"],
	]],
	# Zuletzt, damit die Aufteilung der Hilfe (drei Gruppen links) bleibt
	["EVENTS", [
		["+ WHEN … ▾", "select an object, zone, person, weapon or item – pick what happens (INSPECT)"],
		["DRAG A GHOST", "where a MOVE OBJECT action takes the object (gate, door, lift)"],
		["SHIFT + DRAG A GHOST", "move that target up / down · R turns it · DEL resets it"],
	]],
]

const LEFT_W := 262.0
const RIGHT_W := 392.0
const TOP_H := 46.0
const STATUS_H := 28.0
const MAP_SIZE := 236.0
const MAP_BAR_H := 30.0          # zugeklappte Stadtkarte: nur die Kopfzeile
const FLOOR_W := 128.0           # Etagenleiste (senkrecht, am rechten Rand der 3D-Ansicht)
const FILE_LABEL_MAX := 220.0    # Dateiname oben: höchstens so breit, bei Platzmangel kürzer (…)
const TOAST_MAX_W := 760.0       # längere Meldungen brechen um
const TOAST_FONT := 17
const TOAST_BG := Color(0.03, 0.02, 0.08, 0.96)
const TITLE_TIP := "Mission title (shown in the main menu)"
## Werkzeuge mit langen Optionslisten: Dort ist die Stadtkarte anfangs zugeklappt (Platz für die Liste)
const MAP_CLOSED_TOOLS := ["weapon", "city", "props", "assets"]

var editor
var inspector: Inspector
var script_panel: ScriptPanel   # editor_script_panel.gd (SCRIPT, MISSION) – vor setup() null
var tool_panel: ToolPanel       # editor_tool_panel.gd (Einstellungen links) – vor setup() null
## editor_briefing_panel.gd (BRIEFING) – vor setup() null. Der Inspektor ruft add_dossier/add_marker/reveal darüber.
var briefing_panel: BriefingPanel
var root: Control
var _tool_buttons := {}
var _tool_box: VBoxContainer
var _tool_scroll: ScrollContainer
var _more_label: Label
var _left_panel: PanelContainer
var _tabs: TabContainer
var _inspect_box: VBoxContainer
var _outline: Tree
var _outline_search: LineEdit
var _outline_form: VBoxContainer
var _outline_building := false
var _script_box: VBoxContainer
var _mission_box: VBoxContainer
var _brief_box: VBoxContainer
var _top_bar: PanelContainer
var _top_row: HBoxContainer
var _title_edit: LineEdit
var _file_label: Label
var _save_state: Label
var _save_button: Button
var _check_chip: Button
var _status_left: Label
var _status_right: Label
var _status_coords: Label
var _issues_button: Button    # „⚠ ISSUES (3)“ in der Statuszeile – nur auf freien Karten mit Problemen
var _issues_wait := 0.0
var _toast_panel: PanelContainer
var _toast: Label
var _toast_time := 0.0
var _banner: PanelContainer
var _floor_bar: PanelContainer
var _floor_title: Label
var _floor_scroll: ScrollContainer
var _floor_box: VBoxContainer
var _rebuild_button: Button
var _undo_button: Button
var _redo_button: Button
var _view_menu: MenuButton
var _view_checks := {}   # "labels" / "light" -> [PopupMenu, Index] (Häkchen im VIEW-Menü)
var _dialog: PanelContainer
var _dialog_kind := ""
var _backdrop: ColorRect
var _minimap: Minimap
var _map_holder: PanelContainer
var _map_toggle: Button
var _map_open := {}   # Werkzeuggruppe ("lists" / "place") -> vom Nutzer umgeschaltet (gilt für die Sitzung)
var _panels: Array[Control] = []
var _dirty_script := true
var _dirty_mission := true
var _dirty_brief := true


func _init() -> void:
	name = "EditorUI"
	layer = 50


func setup(mission_editor) -> void:
	editor = mission_editor
	inspector = Inspector.new(mission_editor)
	root = Control.new()
	root.name = "Root"
	root.theme = EditorTheme.build()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# Vor dem Aufbau: Leiste und Reiter fragen die Tafeln schon beim ersten refresh_all() (Prüf-Chip, Vorlagen)
	script_panel = ScriptPanel.new(mission_editor)
	tool_panel = ToolPanel.new(self)
	briefing_panel = BriefingPanel.new(mission_editor)
	_build_top()
	_build_left()
	_build_right()
	_build_status()
	_build_floor_bar()
	_build_minimap()
	_build_toast()
	root.resized.connect(_fit_top_bar)
	refresh_all()


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _panel(rect_anchor: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_preset(rect_anchor)
	root.add_child(panel)
	_panels.append(panel)
	return panel


func _build_top() -> void:
	_top_bar = _panel(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 6.0
	_top_bar.offset_right = -6.0
	_top_bar.offset_top = 4.0
	_top_bar.offset_bottom = TOP_H
	# Engere Knöpfe: Die Leiste muss in 1600 Punkte passen und zeigt jetzt auch Datei, Prüfung, Fokus und Hilfe
	_top_bar.theme = EditorTheme.compact(13, 2.0)
	_top_row = HBoxContainer.new()
	_top_row.add_theme_constant_override("separation", 4)
	_top_bar.add_child(_top_row)
	var row := _top_row
	# SCHLANKE LEISTE (Nutzer 2026-10-27: „mache ihn schlank, selbst erklärend, aber schmeiße keine Funktionen raus“): Selten
	# Gebrauchtes steckt in zwei Menüs (FILE, VIEW) – jede Funktion bleibt, alle Tasten bleiben, die Menüeinträge nennen sie.
	_menu(row, "FILE ▾", "New, open, save as – Ctrl+N / Ctrl+O / Ctrl+Shift+S", [
		["NEW MISSION", "Ctrl+N", func() -> void: editor.new_mission()],
		["OPEN …", "Ctrl+O", func() -> void: open_dialog()],
		["SAVE AS …", "Ctrl+Shift+S", func() -> void: save_as_dialog()],
		[],
		["BACK TO MAIN MENU", "", func() -> void: editor.quit_to_menu()],
	])
	_save_button = Form.button(row, "SAVE", func() -> void: editor.save(), "Save the mission (Ctrl+S)")
	row.add_child(VSeparator.new())
	_undo_button = Form.button(row, "UNDO", func() -> void: editor.undo(), "Undo (Ctrl+Z)")
	_redo_button = Form.button(row, "REDO", func() -> void: editor.redo(), "Redo (Ctrl+Y)")
	row.add_child(VSeparator.new())
	# Der Titel bleibt, wie er getippt wurde (das Hauptmenü schreibt ihn selbst groß)
	_title_edit = Form.line(row, String(editor.data.get("title", "")), func(v: String) -> void:
		editor.edit("Title", func() -> void: editor.data["title"] = v), "MISSION TITLE")
	_title_edit.custom_minimum_size = Vector2(160.0, 0.0)
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.tooltip_text = TITLE_TIP
	# Datei und Speicherstand: vorher nur im Fenstertitel, den im Spielfenster niemand sieht
	_file_label = Label.new()
	_file_label.clip_text = true
	_file_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_file_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_file_label.add_theme_font_size_override("font_size", 12)
	_file_label.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
	_file_label.mouse_filter = Control.MOUSE_FILTER_PASS   # sonst kein Tooltip
	row.add_child(_file_label)
	_save_state = Label.new()
	_save_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_save_state.add_theme_font_size_override("font_size", 12)
	_save_state.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_save_state)
	_check_chip = Form.button(row, "✔ READY", func() -> void: show_script(true))
	var play := Form.button(row, "▶ SAVE & PLAY (F5)", func() -> void: editor.play_test(), "Save and test-play this mission (F5)")
	play.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
	_rebuild_button = Form.button(row, "⟳ REBUILD CITY (F6)", func() -> void: editor.rebuild_city())
	_rebuild_button.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	row.add_child(VSeparator.new())
	_view_menu = _menu(row, "VIEW ▾", "Camera and display – T / G / F / L", [
		["TOP VIEW – straight down, north up", "T", func() -> void: editor.cam.top_view()],
		["GAME VIEW – the in-game camera angle", "G", func() -> void: editor.cam.game_view()],
		["FOCUS – fly to the selection (or the whole mission)", "F", func() -> void: editor.focus_selection()],
		[],
		["LABELS – names over everything", "L", func() -> void: editor.toggle_labels(), "labels"],
		["WORK LIGHT – brighter city", "", func() -> void: editor.toggle_light(), "light"],
	])
	set_view_check("labels", true)
	Form.button(row, "? HELP (F1)", func() -> void: help_dialog(), "How to build a mission + all mouse and keyboard controls")


## Aufklappmenü der Leiste (FILE, VIEW). entries: [Text, Taste, Callable(, Schalter-Schlüssel)] – [] = Trennlinie. Mit
## Schalter-Schlüssel wird der Eintrag ein Häkchen (set_view_check); die Taste steht rechts daneben, damit man sie lernt.
func _menu(row: Control, text: String, tip: String, entries: Array) -> MenuButton:
	var b := MenuButton.new()
	b.text = text
	b.flat = false
	b.theme_type_variation = "Button"   # sieht aus wie die übrigen Knöpfe der Leiste (das Theme kennt nur „Button“)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.switch_on_hover = true
	row.add_child(b)
	var popup := b.get_popup()
	popup.add_theme_font_size_override("font_size", 14)
	var actions: Array[Callable] = []
	for entry: Array in entries:
		if entry.is_empty():
			popup.add_separator()
			continue
		var label := String(entry[0]) + ("     " + String(entry[1]) if String(entry[1]) != "" else "")
		var id := actions.size()
		if entry.size() > 3:
			popup.add_check_item(label, id)
			_view_checks[String(entry[3])] = [popup, popup.get_item_index(id)]
		else:
			popup.add_item(label, id)
		actions.append(entry[2])
	popup.id_pressed.connect(func(id: int) -> void: actions[id].call())
	return b


## Häkchen eines VIEW-Schalters setzen ("labels", "light") – der Editor ruft das nach jedem Umschalten (auch per Taste)
func set_view_check(key: String, on: bool) -> void:
	if not _view_checks.has(key):
		return
	var pair: Array = _view_checks[key]
	(pair[0] as PopupMenu).set_item_checked(int(pair[1]), on)


## Der Dateiname nimmt, was die Leiste übrig lässt (höchstens FILE_LABEL_MAX): Mit „⚠ 12 PROBLEMS“ oder im schmalen
## Fenster wird er gekürzt (…) – der Speicherstand daneben bleibt immer ganz sichtbar, die Leiste nie breiter als das Bild.
func _fit_top_bar() -> void:
	if _top_row == null or _file_label == null:
		return
	var text := _file_label.text
	if text == "":
		_file_label.custom_minimum_size = Vector2.ZERO
		return
	var font := _file_label.get_theme_font("font")
	var font_size := _file_label.get_theme_font_size("font_size")
	var want := clampf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 4.0, 40.0, FILE_LABEL_MAX)
	_file_label.custom_minimum_size = Vector2.ZERO
	var style := _top_bar.get_theme_stylebox("panel")
	var inner := root.size.x - 12.0 - (style.get_minimum_size().x if style != null else 0.0)
	var room := inner - _top_row.get_combined_minimum_size().x
	_file_label.custom_minimum_size = Vector2(clampf(room, 40.0, want), 0.0)


func _build_left() -> void:
	_left_panel = _panel(Control.PRESET_LEFT_WIDE)
	_left_panel.offset_left = 6.0
	_left_panel.offset_right = 6.0 + LEFT_W
	_left_panel.offset_top = TOP_H + 6.0
	_left_panel.offset_bottom = -(STATUS_H + MAP_SIZE + 12.0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	_left_panel.add_child(box)
	# Werkzeuge in Gruppen (TOOL_GROUPS) statt einer Wand aus 13 Knöpfen – wer etwas sucht, liest nur die Überschrift
	for group: Array in TOOL_GROUPS:
		var head := Label.new()
		head.text = String(group[0])
		head.tooltip_text = String(group[1])
		head.mouse_filter = Control.MOUSE_FILTER_PASS
		head.add_theme_font_size_override("font_size", 11)
		head.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.3))
		box.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 3)
		# Kompakte Knöpfe: Das Raster steht fest oben, darunter braucht jedes Werkzeug Platz für seine Optionen
		grid.theme = EditorTheme.compact(13, 3.0)
		box.add_child(grid)
		for tool: Dictionary in TOOLS:
			if (group[2] as Array).has(tool["id"]):
				_tool_button(grid, tool)   # rohe Einträge: tool_info hängt auf freien Karten den Stadtmodus an den Namen
	Form.separator(box)
	_build_tool_options(box)


func _tool_button(grid: GridContainer, tool: Dictionary) -> void:
	var b := Button.new()
	b.text = "%s  %s" % [tool["key"], tool["name"]]
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.tooltip_text = "%s  (key %s)\n%s" % [tool["name"], tool["key"], tool["hint"]]
	b.clip_text = true
	var id := String(tool["id"])
	b.pressed.connect(func() -> void: editor.set_tool(id))
	if id == "spider":
		# Feindfarbe in der Schrift: eine Einheit wie ENEMY, aber eine besondere – man soll sie im Raster sofort sehen
		b.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE.lightened(0.25))
		b.add_theme_color_override("font_hover_color", EditorTheme.COL_HOSTILE.lightened(0.5))
	elif id == "police":
		# Polizeiblau: die Fahrzeuge stehen bei den Einheiten, sollen aber als eigene Art auffallen
		b.add_theme_color_override("font_color", PoliceTool.COL_POLICE.lightened(0.15))
		b.add_theme_color_override("font_hover_color", PoliceTool.COL_POLICE.lightened(0.45))
	grid.add_child(b)
	_tool_buttons[id] = b


func _build_tool_options(box: VBoxContainer) -> void:
	# Nur die Optionen rollen, das Raster darüber nie (vorher rollte es mit weg)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	box.add_child(holder)
	_tool_scroll = ScrollContainer.new()
	_tool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tool_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_tool_scroll)
	_tool_box = VBoxContainer.new()
	_tool_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_box.add_theme_constant_override("separation", 5)
	_tool_scroll.add_child(_tool_box)
	# „Da kommt noch was“: unten am Rand, solange die Optionen nicht zu Ende gerollt sind
	_more_label = Label.new()
	_more_label.text = "MORE ▼"
	_more_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more_label.add_theme_font_size_override("font_size", 11)
	_more_label.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	_more_label.add_theme_stylebox_override("normal",
		EditorTheme.box(Color(0.03, 0.02, 0.08, 0.92), Color(0.3, 0.34, 0.8, 0.6), 4, 1, 2.0))
	_more_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_more_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_more_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_more_label.visible = false
	holder.add_child(_more_label)
	var bar := _tool_scroll.get_v_scroll_bar()
	bar.changed.connect(_update_more)
	bar.value_changed.connect(func(_v: float) -> void: _update_more())


func _update_more() -> void:
	if _more_label == null or _tool_scroll == null:
		return
	var bar := _tool_scroll.get_v_scroll_bar()
	_more_label.visible = bar.max_value - bar.page - bar.value > 4.0


func _build_right() -> void:
	var panel := _panel(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -(RIGHT_W + 6.0)
	panel.offset_right = -6.0
	panel.offset_top = TOP_H + 6.0
	panel.offset_bottom = -(STATUS_H + 6.0)
	_tabs = TabContainer.new()
	_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	# Fünf Reiter (mit BRIEFING) und „SCRIPT ⚠12“ passen nur mit engeren Reitern in die 392 Punkte breite Tafel – sonst
	# schöbe die Leiste den letzten hinter Pfeilknöpfe. Nur die Reiterleiste: Overrides erbt der Inhalt nicht.
	_tabs.add_theme_font_size_override("font_size", 13)
	_tabs.add_theme_stylebox_override("tab_selected", _tab_style(EditorTheme.COL_BUTTON_PRESSED, EditorTheme.COL_CYAN))
	_tabs.add_theme_stylebox_override("tab_unselected", _tab_style(EditorTheme.COL_BUTTON, Color(0.36, 0.40, 0.92, 0.6)))
	_tabs.add_theme_stylebox_override("tab_hovered", _tab_style(EditorTheme.COL_BUTTON_HOVER, EditorTheme.COL_CYAN.darkened(0.2)))
	panel.add_child(_tabs)
	_inspect_box = _tab("INSPECT")
	# OBJECTS: Suche, darunter die Liste und darunter das Formular des gewählten Eintrags – ohne Reiterwechsel
	var objects := VBoxContainer.new()
	objects.name = "OBJECTS"
	objects.add_theme_constant_override("separation", 4)
	_tabs.add_child(objects)
	_outline_search = LineEdit.new()
	_outline_search.placeholder_text = "Search id, role, weapon, item, zone …"
	_outline_search.tooltip_text = "Type part of an id (C3D8), a role, a weapon, an item (briefcase) or a zone name"
	_outline_search.clear_button_enabled = true
	_outline_search.text_changed.connect(func(_t: String) -> void: refresh_outline())
	# Enter gibt die Tastatur wieder frei (WASD, Werkzeugtasten)
	_outline_search.text_submitted.connect(func(_t: String) -> void: _outline_search.release_focus())
	objects.add_child(_outline_search)
	var split := VSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	objects.add_child(split)
	_outline = Tree.new()
	_outline.hide_root = true
	_outline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outline.custom_minimum_size = Vector2(0.0, 140.0)
	_outline.select_mode = Tree.SELECT_ROW
	_outline.item_selected.connect(_on_outline_selected)
	_outline.item_activated.connect(func() -> void: show_inspector())
	split.add_child(_outline)
	var form_scroll := ScrollContainer.new()
	form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	split.add_child(form_scroll)
	_outline_form = VBoxContainer.new()
	_outline_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outline_form.add_theme_constant_override("separation", 6)
	form_scroll.add_child(_outline_form)
	_script_box = _tab("SCRIPT")
	_mission_box = _tab("MISSION")
	_brief_box = _tab("BRIEFING")
	_tabs.set_tab_tooltip(0, "The selected thing – or, with nothing selected, the checklist of what the mission still needs")
	_tabs.set_tab_tooltip(1, "Everything placed in this mission as a searchable list")
	_tabs.set_tab_tooltip(2, "How the mission is won and lost – objectives, defeat, rules (WHEN … DO …), cutscenes")
	_tabs.set_tab_tooltip(3, "Title, player side, campaign and its place, reward, city life, world city")
	_tabs.set_tab_tooltip(4, "What players read before the mission – header, text, intel pages, target files, map, armoury")
	_tabs.tab_changed.connect(_on_tab_changed)


## Rahmen eines Reiters: Farben wie im Theme, aber seitlich enger (5 statt 8 Punkte) – die Höhe bleibt, wie sie war
static func _tab_style(bg: Color, edge: Color) -> StyleBoxFlat:
	var style := EditorTheme.box(bg, edge, 5, 1, 3.0)
	style.content_margin_top = 3.6
	style.content_margin_bottom = 3.6
	return style


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	return box


func _build_status() -> void:
	var bar := _panel(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 6.0
	bar.offset_right = -6.0
	bar.offset_top = -STATUS_H
	bar.offset_bottom = -2.0
	bar.add_theme_stylebox_override("panel", EditorTheme.box(Color(0.03, 0.02, 0.08, 0.92), Color(0.3, 0.34, 0.8, 0.5), 6, 1, 3.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	bar.add_child(row)
	_status_left = Label.new()
	_status_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_left.clip_text = true
	_status_left.add_theme_font_size_override("font_size", 12)
	row.add_child(_status_left)
	# Freie Karte: Probleme der Karte (Fußgänger-Inseln, unerreichbare Türen, kurze Verbindungen, spitze Winkel) –
	# geometrisch geprüft bei jeder Änderung, ein Klick listet sie, ein Klick auf eins fliegt hin
	_issues_button = Form.button(row, "", func() -> void: issues_dialog(), "Problems of this map – click to list them")
	_issues_button.flat = true
	_issues_button.add_theme_font_size_override("font_size", 12)
	_issues_button.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	_issues_button.visible = false
	# Rechts: der Ort in Worten (Viertel · Haus · Etage), ganz rechts klein die Koordinaten
	_status_right = Label.new()
	_status_right.add_theme_font_size_override("font_size", 12)
	_status_right.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	row.add_child(_status_right)
	_status_coords = Label.new()
	_status_coords.add_theme_font_size_override("font_size", 11)
	_status_coords.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	row.add_child(_status_coords)


## Meldungen: dunkle Platte unten in der Mitte der 3D-Ansicht, über der Statuszeile. Vorher schwebte der Text frei
## oben im Bild und lief in die 3D-Beschriftungen hinein. Fängt keine Klicks (nicht in _panels).
func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var mid := (LEFT_W - RIGHT_W) * 0.5   # Mitte der freien 3D-Fläche, nicht des Fensters
	_toast_panel.offset_left = mid
	_toast_panel.offset_right = mid
	_toast_panel.offset_top = -(STATUS_H + 12.0)
	_toast_panel.offset_bottom = -(STATUS_H + 12.0)
	_toast_panel.add_theme_stylebox_override("panel", EditorTheme.box(TOAST_BG, EditorTheme.COL_CYAN, 6, 1, 8.0))
	root.add_child(_toast_panel)
	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", TOAST_FONT)
	_toast.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast)
	_toast_panel.modulate.a = 0.0
	_toast_panel.visible = false


## Etagenleiste: senkrecht am rechten Rand der 3D-Ansicht, DACH oben, ERDGESCHOSS unten – wie das Haus steht.
## Vorher lag eine waagrechte Leiste oben in der Mitte über den 3D-Beschriftungen (und rechts eine zweite, umgedreht).
func _build_floor_bar() -> void:
	_floor_bar = PanelContainer.new()
	_floor_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_floor_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_floor_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_floor_bar.grow_vertical = Control.GROW_DIRECTION_END
	_floor_bar.offset_right = -(RIGHT_W + 12.0)
	_floor_bar.offset_left = -(RIGHT_W + 12.0 + FLOOR_W)
	_floor_bar.offset_top = TOP_H + 8.0
	_floor_bar.offset_bottom = TOP_H + 8.0
	_floor_bar.add_theme_stylebox_override("panel", EditorTheme.box(EditorTheme.COL_PANEL, EditorTheme.COL_PANEL_EDGE, 8, 2, 5.0))
	_floor_bar.theme = EditorTheme.compact(12, 2.0)
	root.add_child(_floor_bar)
	_panels.append(_floor_bar)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_floor_bar.add_child(box)
	_floor_title = Label.new()
	_floor_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_floor_title.add_theme_font_size_override("font_size", 13)
	_floor_title.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	_floor_title.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_floor_title)
	_floor_scroll = ScrollContainer.new()
	_floor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_floor_scroll)
	_floor_box = VBoxContainer.new()
	_floor_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_box.add_theme_constant_override("separation", 2)
	_floor_scroll.add_child(_floor_box)
	# Kurz: Die Leiste ist schmal, „✕ CLOSE BUILDING“ wurde abgeschnitten (Galerie 2026-09-29)
	var close := Form.button(box, "✕ CLOSE", func() -> void: editor.close_building(), "Close the building (HOME)")
	close.clip_text = true
	_floor_bar.visible = false


func _build_minimap() -> void:
	_map_holder = _panel(Control.PRESET_BOTTOM_LEFT)
	_map_holder.offset_left = 6.0
	_map_holder.offset_right = 6.0 + LEFT_W
	_map_holder.offset_top = -(STATUS_H + MAP_SIZE + 6.0)
	_map_holder.offset_bottom = -(STATUS_H + 6.0)
	_map_holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_map_holder.add_theme_stylebox_override("panel", EditorTheme.box(EditorTheme.COL_PANEL, EditorTheme.COL_PANEL_EDGE, 10, 2, 3.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_map_holder.add_child(box)
	# Kopfzeile = Titel und Klappschalter zugleich (flach, ohne Rahmen: sie soll nicht wie ein Werkzeug aussehen)
	_map_toggle = Button.new()
	_map_toggle.flat = true
	_map_toggle.focus_mode = Control.FOCUS_NONE
	_map_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		_map_toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_map_toggle.add_theme_font_size_override("font_size", 11)
	_map_toggle.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	_map_toggle.add_theme_color_override("font_hover_color", EditorTheme.COL_CYAN)
	_map_toggle.add_theme_color_override("font_pressed_color", EditorTheme.COL_CYAN)
	_map_toggle.pressed.connect(_toggle_map)
	box.add_child(_map_toggle)
	_minimap = Minimap.new()
	_minimap.editor = editor
	_minimap.custom_minimum_size = Vector2(MAP_SIZE, MAP_SIZE - 32.0)
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_minimap)


func _map_group(tool_id: String) -> String:
	return "lists" if tool_id in MAP_CLOSED_TOOLS else "place"


func _map_is_open() -> bool:
	var group := _map_group(String(editor.tool))
	return bool(_map_open.get(group, group == "place"))


func _toggle_map() -> void:
	_map_open[_map_group(String(editor.tool))] = not _map_is_open()
	_apply_map_state()


## Stadtkarte auf- oder zuklappen und die Werkzeugtafel darüber mitwachsen lassen
func _apply_map_state() -> void:
	if _map_holder == null or _left_panel == null:
		return
	var open := _map_is_open()
	_minimap.visible = open
	_map_toggle.text = "▾  CITY MAP · click to jump" if open else "▸  CITY MAP"
	_map_toggle.tooltip_text = "Hide the city map (more room for the tool options)" if open else \
		"Show the city map – click to jump there, click a dot to select it"
	if open:
		_map_holder.offset_top = -(STATUS_H + MAP_SIZE + 6.0)
		_left_panel.offset_bottom = -(STATUS_H + MAP_SIZE + 12.0)
	else:
		_map_holder.offset_top = -(STATUS_H + MAP_BAR_H - 4.0)
		_left_panel.offset_bottom = -(STATUS_H + MAP_BAR_H)


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Liegt der Punkt über einer Tafel? (Dann gehört der Klick nicht der 3D-Welt)
func over_ui(pos: Vector2) -> bool:
	if _dialog != null and is_instance_valid(_dialog):
		return true
	for panel: Control in _panels:
		if is_instance_valid(panel) and panel.visible and panel.get_global_rect().has_point(pos):
			return true
	return false


## Wird gerade Text getippt? (Dann gehören Tasten nicht der Kamera und den Kürzeln.) Nur ein Feld, das wirklich
## bearbeitet wird: Nach Enter in einem Zahlenfeld oder ESC behält es zwar den Fokus, WASD und R müssen aber wieder gehen.
func typing() -> bool:
	var focus := root.get_viewport().gui_get_focus_owner()
	if focus is TextEdit:
		return true
	if focus is LineEdit:
		return (focus as LineEdit).is_editing()
	return false


## 0 INSPECT, 1 OBJECTS, 2 SCRIPT, 3 MISSION, 4 BRIEFING
func current_tab() -> int:
	return _tabs.current_tab if _tabs != null else 0


## Eintrag aus TOOLS (id, name, key, hint, steps) – {} für ein unbekanntes Werkzeug. CITY auf einer freien Karte:
## Hinweis und Schritte des gewählten Modus (ROADS, HOUSES, TERRAIN, GRASS/WATER) statt der Rasterstadt-Texte.
func tool_info(id: String) -> Dictionary:
	for tool: Dictionary in TOOLS:
		if String(tool["id"]) == id:
			if id == "city" and editor != null and editor.city_live != null:
				var mode := String(editor.brush.get("city_mode", "roads"))
				var info: Dictionary = tool.duplicate()
				var extra: Dictionary = FREEFORM_CITY.get(mode, FREEFORM_CITY["roads"])
				info["name"] = "CITY › " + {"roads": "ROADS (K)", "houses": "HOUSES (H)", "terrain": "TERRAIN",
					"paint": "GRASS/WATER"}.get(mode, "ROADS") as String
				info["hint"] = extra["hint"]
				info["steps"] = extra["steps"]
				return info
			return tool
	return {}


## NEU: Dialog „leeres Gelände oder generierte Stadt“ (new_map_dialog.gd) als Dialog dieser Oberfläche
func new_map_dialog(on_pick: Callable) -> void:
	NewMapDialog.open(self, on_pick)


# ==============================================================================
#  AKTUALISIEREN
# ==============================================================================

func refresh_all() -> void:
	_dirty_script = true
	_dirty_mission = true
	_dirty_brief = true
	refresh_selection()
	refresh_outline()
	_refresh_tab()
	refresh_top()
	refresh_tool()


func refresh_top() -> void:
	if not _title_edit.has_focus():
		_title_edit.text = String(editor.data.get("title", ""))
	_title_edit.tooltip_text = TITLE_TIP
	_undo_button.disabled = not editor.can_undo()
	_redo_button.disabled = not editor.can_redo()
	# Rückgängig sagt, WAS es zurücknimmt
	_undo_button.tooltip_text = _history_tip("Undo", String(editor.undo_label()), "Ctrl+Z")
	_redo_button.tooltip_text = _history_tip("Redo", String(editor.redo_label()), "Ctrl+Y")
	var path := String(editor.path)
	if path == "":
		_file_label.text = ""
		_file_label.tooltip_text = ""
		_set_save_state("NOT SAVED YET", EditorTheme.COL_NEUTRAL, "This mission has no file yet – SAVE gives it one")
	else:
		_file_label.text = path.get_file()
		_file_label.tooltip_text = path
		if editor.dirty:
			_set_save_state("● UNSAVED", EditorTheme.COL_NEUTRAL, "Changes since the last save – Ctrl+S saves them")
		else:
			_set_save_state("✓ SAVED", EditorTheme.COL_CIVILIAN, "Everything is saved")
	if editor.dirty:
		_save_button.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	else:
		_save_button.remove_theme_color_override("font_color")
	# Missionsprüfung als Chip: grün bereit, gelb mit Anzahl – Klick springt zu SCRIPT
	var problems := _problem_texts()
	var count := problems.size()
	if count == 0:
		_check_chip.text = "✔ READY"
		_tint(_check_chip, EditorTheme.COL_CIVILIAN, 2.0)
		_check_chip.tooltip_text = "Mission check: nothing wrong found – ready to play.\nClick to open the SCRIPT tab."
	else:
		_check_chip.text = "⚠ %d PROBLEM%s" % [count, "" if count == 1 else "S"]
		_tint(_check_chip, EditorTheme.COL_NEUTRAL, 2.0)
		var lines := PackedStringArray()
		for i in mini(count, 6):
			lines.append("• " + String(problems[i]))
		if count > 6:
			lines.append("…")
		_check_chip.tooltip_text = "Click to see and fix them in the SCRIPT tab:\n" + "\n".join(lines)
	_tabs.set_tab_title(2, "SCRIPT ⚠%d" % count if count > 0 else "SCRIPT")
	# REBUILD bleibt sichtbar (vorher tauchte er nur manchmal auf) und sagt, ob etwas wartet. Auf freien Karten gibt
	# es ihn nicht: dort ist jede Straße und jedes Haus sofort gebaut.
	_rebuild_button.visible = editor.city_live == null
	var pending: bool = editor.city_changed()
	_rebuild_button.disabled = not pending
	_rebuild_button.tooltip_text = "Changes wait – rebuild to see them (PLAY always uses the newest city)" if pending \
		else "City is up to date"
	var file_name := path.get_file() if path != "" else "unsaved"
	get_window().title = "SW2 Mission Editor – %s%s" % [file_name, " *" if editor.dirty else ""]
	_fit_top_bar()


static func _history_tip(verb: String, label: String, key: String) -> String:
	if label == "":
		return "Nothing to %s (%s)" % [verb.to_lower(), key]
	return "%s: %s (%s)" % [verb, label, key]


func _set_save_state(text: String, color: Color, tip: String) -> void:
	_save_state.text = text
	_save_state.add_theme_color_override("font_color", color)
	_save_state.tooltip_text = tip


## Fehler der Missionsprüfung (Texte). Die Skript-Tafel kennt zusätzlich die Weltprüfungen (Dächer, Etagen).
func _problem_texts() -> Array:
	if script_panel != null:
		return script_panel.error_texts()
	return MissionData.validate(editor.data)


## Knopf in einer Farbe: Schrift und Rand (Wahl im Dialog, Prüf-Chip)
static func _tint(b: Button, color: Color, pad := 6.0) -> void:
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.35))
	b.add_theme_stylebox_override("normal", EditorTheme.box(EditorTheme.COL_BUTTON, color.darkened(0.3), 6, 1, pad))
	b.add_theme_stylebox_override("hover", EditorTheme.box(EditorTheme.COL_BUTTON_HOVER, color, 6, 1, pad))


## Nach einer Datenänderung: was sich geändert haben kann, neu aufbauen (aktiver Reiter sofort, die anderen beim
## nächsten Wechsel dorthin)
func data_changed(rebuild_forms: bool) -> void:
	_dirty_script = true
	_dirty_mission = true
	_dirty_brief = true
	if rebuild_forms:
		refresh_selection()
	_refresh_tab()
	refresh_outline()
	refresh_top()
	_minimap.queue_redraw()


## Das Formular der Auswahl gibt es zweimal (INSPECT und unter der Objektliste) – gebaut wird nur das sichtbare,
## das andere beim Wechsel dorthin (_on_tab_changed)
func refresh_selection() -> void:
	match current_tab():
		0:
			inspector.build_inspector(_inspect_box)
		1:
			_build_outline_form()
		2:
			if script_panel != null:
				script_panel.refresh_presets()
	_refresh_floor_bar()
	_minimap.queue_redraw()


## Formular unter der Objektliste. Ohne Auswahl nur ein Hinweis – die große Übersicht steht unter INSPECT.
func _build_outline_form() -> void:
	if (editor.selection as Dictionary).is_empty():
		Inspector.clear(_outline_form)
		Form.note(_outline_form, "Click an entry in the list – its form opens here. Double-click opens it in INSPECT.")
		return
	inspector.build_inspector(_outline_form)


func show_inspector() -> void:
	_tabs.current_tab = 0


## SCRIPT zeigen; force_rebuild baut den Reiter neu (neue Regel, Sprung zu einem Fehler)
func show_script(force_rebuild := false) -> void:
	if force_rebuild:
		_dirty_script = true
	_tabs.current_tab = 2
	_refresh_tab()


func show_mission(force_rebuild := false) -> void:
	if force_rebuild:
		_dirty_mission = true
	_tabs.current_tab = 3
	_refresh_tab()


## BRIEFING zeigen; force_rebuild baut den Reiter neu (neues Dossier, Sprung zu einer Karte)
func show_briefing(force_rebuild := false) -> void:
	if force_rebuild:
		_dirty_brief = true
	_tabs.current_tab = 4
	_refresh_tab()


func _on_tab_changed(tab: int) -> void:
	if tab == 0:
		inspector.build_inspector(_inspect_box)
	elif tab == 1:
		_build_outline_form()
	_refresh_tab()
	if tab == 2 and script_panel != null:
		script_panel.refresh_presets()


func _refresh_tab() -> void:
	match _tabs.current_tab:
		2:
			if _dirty_script:
				_dirty_script = false
				script_panel.build_script(_script_box)
		3:
			if _dirty_mission:
				_dirty_mission = false
				script_panel.build_mission(_mission_box)
		4:
			if _dirty_brief and briefing_panel != null:
				_dirty_brief = false
				briefing_panel.build(_brief_box)


## Objektliste. Eine Zeilenform für alles, in Großbuchstaben: „C3D8 · RIVAL AGENT · UZI · FLOOR 3“. Das Suchfeld
## filtert die Einträge (Teiltext, Groß/klein egal) und klappt die Gruppen der Treffer auf.
func refresh_outline() -> void:
	_outline_building = true   # select() beim Aufbau ist kein Klick (sonst flöge die Kamera bei jeder Änderung)
	_outline.clear()
	var top := _outline.create_item()
	var data: Dictionary = editor.data
	var sections: Array[TreeItem] = []
	var add_section := func(title: String, color: Color) -> TreeItem:
		var item := _outline.create_item(top)
		item.set_text(0, title)
		item.set_custom_color(0, color)
		item.set_selectable(0, false)
		sections.append(item)
		return item
	var agents: TreeItem = add_section.call("AGENTS", EditorTheme.COL_AGENT)
	var squad: Array = data["squad"]
	for i in squad.size():
		var slot: Dictionary = squad[i]
		_leaf(agents, "AGENT %d · %s%s" % [i + 1, _loadout_text(slot.get("weapons", [])), _floor_suffix(slot)],
			{"type": "agent", "index": i})
	var enemies: TreeItem = add_section.call("ENEMIES", EditorTheme.COL_HOSTILE)
	var people: TreeItem = add_section.call("PEOPLE", EditorTheme.COL_NEUTRAL)
	for unit: Dictionary in data["units"]:
		var parent := enemies if String(unit.get("team", "")) == MissionData.TEAM_HOSTILE else people
		var leaf := _leaf(parent, _unit_text(unit), {"type": "unit", "id": unit["id"]})
		leaf.collapsed = true
		var points: Array = unit["patrol"]["points"]
		for p in points.size():
			_leaf(leaf, "WAYPOINT %d" % (p + 1), {"type": "waypoint", "id": unit["id"], "index": p})
		# BEFEHLE: je Schritt eine Zeile („ORDERS A · 2. ✹ PLACE BOMB …“) – editor_orders.gd
		if editor.get("orders_tool") != null:
			editor.orders_tool.outline_leaves(self, leaf, unit)
	var items: TreeItem = add_section.call("WEAPONS & ITEMS", EditorTheme.COL_ITEM)
	for item: Dictionary in data["items"]:
		_leaf(items, "%s · %s%s" % [item["id"], _weapon_text(String(item.get("weapon", ""))), _floor_suffix(item)],
			{"type": "item", "id": item["id"]})
	var zones: TreeItem = add_section.call("ZONES", EditorTheme.COL_ZONE)
	for zone: Dictionary in data["zones"]:
		_leaf(zones, "%s · %s%s" % [zone["id"], String(zone.get("name", "")).to_upper(), _floor_suffix(zone)],
			{"type": "zone", "id": zone["id"]})
	var scenes: TreeItem = add_section.call("CUTSCENES", EditorTheme.COL_SHOT)
	for scene: Dictionary in data["cutscenes"]:
		var s_item := _outline.create_item(scenes)
		s_item.set_text(0, String(scene.get("name", scene["id"])).to_upper())
		s_item.set_selectable(0, false)
		var shots: Array = scene["shots"]
		for s in shots.size():
			_leaf(s_item, "SHOT %d" % (s + 1), {"type": "shot", "id": scene["id"], "index": s})
	var city: Dictionary = data["city"]
	var city_item: TreeItem = add_section.call("CITY", EditorTheme.COL_CITY)
	var blocks: Dictionary = city["blocks"]
	for key: String in blocks:
		var text := EditorMarkersRef.block_text(blocks[key])
		_leaf(city_item, "BLOCK %s%s" % [key, (" · " + text) if text != "" else ""], {"type": "block", "cell": key})
	# Möbel und Objekte mit Kennung (das Skript nennt sie so: „object 3F9A“) – die Suche findet sie auch darüber
	for prop: Dictionary in city["props"]:
		_leaf(city_item, "%s · %s%s" % [prop["id"], _prop_name(String(prop.get("kind", ""))), _script_suffix(prop)],
			{"type": "prop", "id": prop["id"]})
	var removed: Array = city["removed"]
	for i in removed.size():
		var gone: Dictionary = removed[i]
		_leaf(city_item, "REMOVED " + _prop_name(String(gone.get("kind", ""))), {"type": "removed", "index": i})
	for obj: Dictionary in city["objects"]:
		_leaf(city_item, "%s · OBJECT %s%s" % [obj["id"], _object_name(String(obj.get("asset", ""))), _script_suffix(obj)],
			{"type": "object", "id": obj["id"]})
	for section: TreeItem in sections:
		if section.get_child_count() == 0:
			section.set_custom_color(0, EditorTheme.COL_DIM)
	var query := _outline_search.text.strip_edges().to_lower()
	if query != "":
		var found := false
		for section: TreeItem in sections:
			if _filter_outline(section, query):
				found = true
		if not found:
			var none := _outline.create_item(top)
			none.set_text(0, "Nothing matches '%s'" % query)
			none.set_custom_color(0, EditorTheme.COL_DIM)
			none.set_selectable(0, false)
	_outline_building = false
	var chosen := _outline.get_selected()
	if chosen != null:
		_outline.scroll_to_item(chosen)


## Suche: sichtbar bleibt, was selbst passt oder ein passendes Kind hat; Eltern von Treffern klappen auf
func _filter_outline(item: TreeItem, query: String) -> bool:
	var child_hit := false
	var child := item.get_first_child()
	while child != null:
		if _filter_outline(child, query):
			child_hit = true
		child = child.get_next()
	var own := item.get_metadata(0) is Dictionary and item.get_text(0).to_lower().contains(query)
	item.visible = own or child_hit
	if child_hit:
		item.collapsed = false
	return own or child_hit


func _leaf(parent: TreeItem, text: String, sel: Dictionary) -> TreeItem:
	var item := _outline.create_item(parent)
	item.set_text(0, text)
	item.set_tooltip_text(0, text)
	item.set_metadata(0, sel)
	var current: Dictionary = editor.selection
	if not current.is_empty() and EditorMarkersRef.selection_key(sel) == EditorMarkersRef.selection_key(current):
		item.select(0)
		var up := parent
		while up != null:
			up.collapsed = false
			up = up.get_parent()
	return item


func _on_outline_selected() -> void:
	if _outline_building:
		return
	var item := _outline.get_selected()
	if item == null:
		return
	var sel: Variant = item.get_metadata(0)
	if sel is Dictionary:
		editor.select(sel, true, false)


func _unit_text(unit: Dictionary) -> String:
	return "%s · %s · %s%s" % [unit["id"], Inspector.unit_name(unit), Inspector.unit_weapon(unit), _floor_suffix(unit)]


static func _weapon_text(weapon: String) -> String:
	return Weapons.display_name(weapon).to_upper() if weapon != "" else "UNARMED"


## Ausrüstung eines Agenten: bis zwei Waffen ausgeschrieben, sonst die erste „+n“; leer = freie Wahl
static func _loadout_text(weapons: Variant) -> String:
	if not (weapons is Array) or (weapons as Array).is_empty():
		return "ALL WEAPONS"
	var names := PackedStringArray()
	for w: Variant in weapons:
		names.append(_weapon_text(String(w)))
	if names.size() <= 2:
		return ", ".join(names)
	return "%s +%d" % [names[0], names.size() - 1]


## „ · FLOOR 3“ für Dinge in einem Haus (Etagenname wie überall: EditorWorld.level_name), auf der Straße nichts
func _floor_suffix(holder: Dictionary) -> String:
	if editor.world == null:
		return ""
	var entry = editor.world.building_for(MissionData.v3(holder.get("pos")), int(holder.get("level", 0)))   # auch im Tunnel
	if entry == null:
		return ""
	return " · " + EditorWorld.level_name(entry, int(holder.get("level", 0)))


static func _prop_name(kind: String) -> String:
	var info: Dictionary = CityEdits.PROP_KINDS.get(kind, {})
	return String(info.get("name", kind.replace("_", " "))).to_upper()


## „ · BY SCRIPT“ für Dinge, die erst eine SPAWN-Aktion zeigt (in der Stadt stehen sie halb durchsichtig)
static func _script_suffix(holder: Dictionary) -> String:
	return " · BY SCRIPT" if MissionData.is_scripted(holder) else ""


func _object_name(asset: String) -> String:
	var info: Dictionary = editor.asset_info(asset)
	var text := String(info.get("name_en", asset))
	var cut := text.rfind(" (")
	if cut > 0 and text.ends_with(")"):
		text = text.substr(0, cut)   # Größenangabe „(12 x 4 m)“ gehört nicht in die Liste
	return text.to_upper()


func set_status(left: String, right: String, coords := "") -> void:
	if _status_left.text != left:
		_status_left.text = left
	if _status_right.text != right:
		_status_right.text = right
	if _status_coords.text != coords:
		_status_coords.text = coords


func toast(text: String, color := EditorTheme.COL_CYAN) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast_panel.add_theme_stylebox_override("panel", EditorTheme.box(TOAST_BG, color, 6, 1, 8.0))
	# Sehr lange Meldungen brechen um, statt über die Seitentafeln zu laufen
	var font := _toast.get_theme_font("font")
	var width := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TOAST_FONT).x
	if width > TOAST_MAX_W:
		_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_toast.custom_minimum_size = Vector2(TOAST_MAX_W, 0.0)
	else:
		_toast.autowrap_mode = TextServer.AUTOWRAP_OFF
		_toast.custom_minimum_size = Vector2.ZERO
	# Fehler und Warnungen bleiben länger stehen: Die will man zu Ende lesen
	_toast_time = 6.0 if color == EditorTheme.COL_HOSTILE or color == EditorTheme.COL_NEUTRAL else 2.4
	_toast_panel.modulate.a = 1.0
	_toast_panel.visible = true


## Hinweisband oben in der Mitte für Betriebsarten, die man sonst nicht bemerkt (Wegpunkte setzen, im Skript auf
## die Stadt zeigen, Zutritt verteilen): Text und ein Knopf zum Beenden. Immer nur eines.
func mode_banner(text: String, button_text := "", on_button := Callable(), color := EditorTheme.COL_NEUTRAL) -> void:
	clear_mode_banner()
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_END
	var mid := (LEFT_W - RIGHT_W) * 0.5
	_banner.offset_left = mid
	_banner.offset_right = mid
	_banner.offset_top = TOP_H + 8.0
	_banner.offset_bottom = TOP_H + 8.0
	_banner.add_theme_stylebox_override("panel", EditorTheme.box(Color(0.06, 0.045, 0.12, 0.97), color, 8, 2, 8.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_banner.add_child(row)
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	if button_text != "":
		var b := Form.button(row, button_text, func() -> void:
			if on_button.is_valid():
				on_button.call()
			else:
				clear_mode_banner())
		_tint(b, color)
	root.add_child(_banner)
	_panels.append(_banner)
	# Ein offener Dialog bleibt obenauf (Vorhang und Dialog nach vorn)
	if _backdrop != null and is_instance_valid(_backdrop):
		root.move_child(_backdrop, -1)
	if _dialog != null and is_instance_valid(_dialog):
		root.move_child(_dialog, -1)


func clear_mode_banner() -> void:
	if _banner != null and is_instance_valid(_banner):
		_panels.erase(_banner)
		_banner.queue_free()
	_banner = null


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast_panel.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
		if _toast_time <= 0.0:
			_toast_panel.visible = false
	_minimap.tick(delta)
	# Spielfeld der freien Karte: wächst live mit, Rahmen auf dem Boden (editor_city_live.update_field, getaktet)
	if editor != null and editor.city_live != null and editor.cam != null:
		editor.city_live.update_field(editor.data, delta, float(editor.cam.distance))
	_issues_wait -= delta
	if _issues_wait <= 0.0 and _issues_button != null:
		_issues_wait = 0.5   # die Liste rechnet die Live-Stadt bei jeder Änderung – hier nur ablesen
		var count: int = editor.city_live.issues().size() if editor != null and editor.city_live != null else 0
		_issues_button.visible = count > 0
		var text := "⚠ ISSUES (%d)" % count
		if _issues_button.text != text:
			_issues_button.text = text


## Liste der Kartenprobleme (freie Karte). Klick auf eine Zeile fliegt hin und wählt die Straße bzw. das Haus.
func issues_dialog() -> void:
	if editor == null or editor.city_live == null:
		return
	var list: Array = editor.city_live.issues()
	var box := _open_modal("MAP ISSUES", 640.0, "issues")
	if list.is_empty():
		Form.note(box, "Nothing found – pedestrians reach every door, junctions look fine.", EditorTheme.COL_CIVILIAN)
	Form.note(box, "Checked on the drawn map (no navigation bake). Click a line to fly there.")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620.0, minf(40.0 + 30.0 * list.size(), 420.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for issue: Variant in list:
		if not (issue is Dictionary):
			continue
		var entry: Dictionary = issue
		var red := String(entry.get("severity", "amber")) == "red"
		var text := String(entry.get("text", entry.get("kind", "PROBLEM"))).to_upper()
		var go := func() -> void:
			close_dialog()
			editor_focus_issue(entry)
		Form.link(rows, ("⛔ " if red else "⚠ ") + text, go, EditorTheme.COL_HOSTILE if red else EditorTheme.COL_NEUTRAL,
			"Fly there")
	var bar := _dialog_bar(box)
	Form.button(bar, "CLOSE", func() -> void: close_dialog())


## Kamera zum Problem; gehört es zu einer Straße oder einem Haus, wird das gleich gewählt
func editor_focus_issue(issue: Dictionary) -> void:
	var at := LiveCity.issue_pos(issue)
	editor.cam.focus(Vector3(at.x, 0.0, at.y), minf(float(editor.cam.distance), 90.0))
	var id := String(issue.get("id", ""))
	if id != "" and editor.city_live.roads().has(id):
		editor.select({"type": "road", "id": id}, false)
	elif id != "" and editor.city_live.houses().has(id):
		editor.select({"type": "house", "id": id}, false)


# ==============================================================================
#  WERKZEUGE
# ==============================================================================

func refresh_tool() -> void:
	for id: String in _tool_buttons:
		(_tool_buttons[id] as Button).button_pressed = id == editor.tool
	tool_panel.build(_tool_box)
	_apply_map_state()
	# Neue Optionen beginnen oben (die Bildlaufstelle der alten Liste passt nicht zur neuen)
	_tool_scroll.scroll_vertical = 0
	_update_more.call_deferred()
	# Die INSPECT-Übersicht zeigt „CURRENT TOOL“ – ohne Auswahl mit dem Werkzeug neu aufbauen, sonst stand beim
	# Stadt-Werkzeug noch „SELECT“ da (Galerie 2026-09-29)
	if current_tab() == 0 and editor.selection.is_empty():
		inspector.build_inspector(_inspect_box)


# ==============================================================================
#  ETAGENLEISTE
# ==============================================================================

## Die eine Etagenwahl: DACH oben … ERDGESCHOSS unten, je Ebene ein Zähler, was dort steht (rot = Feinde)
func _refresh_floor_bar() -> void:
	Inspector.clear(_floor_box)
	var entry = editor.selected_building
	if entry == null or not is_instance_valid(entry.body):
		_floor_bar.visible = false
		return
	_floor_bar.visible = true
	var world = editor.world
	_floor_title.text = String(world.building_code(entry))
	_floor_title.tooltip_text = String(world.describe(entry))
	var floors := int(entry.floor_count)
	var shown: int = world.shown_level if world.shown_entry == entry else EditorWorld.CLOSED
	var stats := _floor_stats(entry, floors)
	var reveal: Button = null
	# Von oben nach unten: Dach … Erdgeschoss, dann (nur bei Häusern mit Keller) ein grüner Trenner „STREET“ und B1, B2 –
	# dieselbe Ebenenliste wie BILD AUF/AB (editor_world.levels), Keller intern 28/29.
	var levels: Array[int] = world.levels(entry)
	for i in range(levels.size() - 1, -1, -1):
		var level: int = levels[i]
		var basement := Levels.is_basement(level)
		if basement and i + 1 < levels.size() and not Levels.is_basement(levels[i + 1]):
			_floor_box.add_child(_street_divider())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_floor_box.add_child(row)
		var roof := not basement and level >= floors
		var b := Button.new()
		b.text = Levels.short_label(level) if basement else ("ROOF" if roof else ("GROUND" if level == 0 else str(level)))
		b.toggle_mode = true
		b.button_pressed = level == shown
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tip := Levels.label(level) if basement else ("ROOF" if roof else ("GROUND FLOOR" if level == 0 else "FLOOR %d" % level))
		if basement:
			# Keller grün wie im Spiel; erreichbar nur mit dem Aufzug, über einen Tunnel oder einen Kellereingang an der Straße
			for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
					"font_focus_color"]:
				b.add_theme_color_override(color_name, COL_BASEMENT)
			tip += "\nBelow the street – reached by the lift, a tunnel or a street entrance"
		if roof and not bool(world.roof_reachable(entry)):
			# Dach ohne Aufzug: Nur Wachposten stehen dort, Agenten und Waffen wären verloren
			tip += "\nNo lift to this roof – only lookouts can stand here"
			b.modulate = Color(1.0, 1.0, 1.0, 0.5)
		var info: Dictionary = stats.get(level, {})
		var lines := PackedStringArray(info.get("lines", []))
		if not lines.is_empty():
			tip += "\n" + "\n".join(lines)
		b.tooltip_text = tip
		var l: int = level
		b.pressed.connect(func() -> void: editor.show_level(entry, l))
		row.add_child(b)
		row.add_child(_floor_badge(info, lines))
		if level == shown or (shown == EditorWorld.CLOSED and level == 0):
			reveal = b
	# Hohe Türme (bis 25 Ebenen) rollen: höchstens 60 % der Bildhöhe
	var content := _floor_box.get_combined_minimum_size().y
	_floor_scroll.custom_minimum_size = Vector2(0.0, minf(content, root.size.y * 0.6))
	if reveal != null:
		_reveal_floor(reveal)


## Grüner Trenner zwischen Erdgeschoss und Kellern („STREET“): darüber das Haus, darunter, was unter der Straße liegt.
func _street_divider() -> Control:
	var label := Label.new()
	label.text = "── STREET ──"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", COL_BASEMENT)
	label.tooltip_text = "Above: the building · below: its basements under the street"
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label


## Was steht auf welcher Ebene dieses Hauses? level -> {total, hostile, agents, lines}. Keller (intern 28/29) zählen auf
## ihrer eigenen Zeile – auch was in einer Tunnelhälfte des Hauses steht (editor_world.building_for).
func _floor_stats(entry, floors: int) -> Dictionary:
	var stats := {}
	var world = editor.world
	var data: Dictionary = editor.data
	var add := func(level: int, line: String, hostile: bool, agent: bool) -> void:
		var l := level if Levels.is_basement(level) else clampi(level, 0, floors)
		if not stats.has(l):
			stats[l] = {"total": 0, "hostile": 0, "agents": 0, "lines": []}
		var s: Dictionary = stats[l]
		s["total"] = int(s["total"]) + 1
		if hostile:
			s["hostile"] = int(s["hostile"]) + 1
		if agent:
			s["agents"] = int(s["agents"]) + 1
		(s["lines"] as Array).append(line)
	var squad: Array = data["squad"]
	for i in squad.size():
		var slot: Dictionary = squad[i]
		if world.building_for(MissionData.v3(slot["pos"]), int(slot.get("level", 0))) == entry:
			add.call(int(slot.get("level", 0)), "AGENT %d" % (i + 1), false, true)
	for unit: Dictionary in data["units"]:
		if world.building_for(MissionData.v3(unit["pos"]), int(unit.get("level", 0))) == entry:
			add.call(int(unit.get("level", 0)), "%s %s · %s" % [unit["id"], Inspector.unit_name(unit),
				Inspector.unit_weapon(unit)], String(unit.get("team", "")) == MissionData.TEAM_HOSTILE, false)
	for item: Dictionary in data["items"]:
		if world.building_for(MissionData.v3(item["pos"]), int(item.get("level", 0))) == entry:
			add.call(int(item.get("level", 0)), "%s %s" % [item["id"], _weapon_text(String(item.get("weapon", "")))], false, false)
	for zone: Dictionary in data["zones"]:
		if world.building_for(MissionData.v3(zone["pos"]), int(zone.get("level", 0))) == entry:
			add.call(int(zone.get("level", 0)), "ZONE %s %s" % [zone["id"], String(zone.get("name", "")).to_upper()], false, false)
	return stats


## Zähler neben einem Etagenknopf: „5  •2“ = fünf Dinge, davon zwei Feinde (cyan, wenn ein Agent dort startet)
func _floor_badge(info: Dictionary, lines: PackedStringArray) -> Control:
	var badge := HBoxContainer.new()
	badge.custom_minimum_size = Vector2(34.0, 0.0)
	badge.alignment = BoxContainer.ALIGNMENT_END
	badge.add_theme_constant_override("separation", 3)
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	badge.tooltip_text = "\n".join(lines)
	if info.is_empty():
		return badge
	var total := Label.new()
	total.text = str(int(info["total"]))
	total.add_theme_font_size_override("font_size", 12)
	total.add_theme_color_override("font_color", EditorTheme.COL_AGENT if int(info["agents"]) > 0 else EditorTheme.COL_TEXT)
	badge.add_child(total)
	if int(info["hostile"]) > 0:
		var hostile := Label.new()
		hostile.text = "•%d" % int(info["hostile"])
		hostile.add_theme_font_size_override("font_size", 12)
		hostile.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
		badge.add_child(hostile)
	return badge


## Die gezeigte Etage in den sichtbaren Teil rollen – erst nach dem Anordnen (ein Bild später) stimmen die Maße
func _reveal_floor(button: Button) -> void:
	await get_tree().process_frame
	if is_instance_valid(button) and button.is_inside_tree():
		_floor_scroll.ensure_control_visible(button)


# ==============================================================================
#  DIALOGE
# ==============================================================================

func _open_modal(title: String, width := 560.0, kind := "") -> VBoxContainer:
	close_dialog()
	# Vorhang: dunkelt alles ab und fängt jeden Klick – Werkzeuge, Tafeln und die Welt bleiben unberührt
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.55)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_backdrop)
	_dialog = PanelContainer.new()
	_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog.set_anchors_preset(Control.PRESET_CENTER)
	_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	_dialog.custom_minimum_size = Vector2(width, 0.0)
	root.add_child(_dialog)
	_dialog_kind = kind
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_dialog.add_child(box)
	Form.heading(box, title).add_theme_font_size_override("font_size", 16)
	return box


func close_dialog() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		_dialog.queue_free()
	if _backdrop != null and is_instance_valid(_backdrop):
		_backdrop.queue_free()
	_dialog = null
	_backdrop = null
	_dialog_kind = ""


func dialog_open() -> bool:
	return _dialog != null and is_instance_valid(_dialog)


## Knopfleiste unten im Dialog (rechtsbündig)
func _dialog_bar(box: VBoxContainer) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(bar)
	return bar


## Frage mit beliebig vielen Antworten. options: [{"text", "call", "color" (optional)}]. Jeder Knopf schließt erst den
## Dialog und ruft dann call (der darf selbst einen neuen Dialog öffnen). Abbrechen steht immer zuletzt.
func choice(title: String, text: String, options: Array, cancel_text := "CANCEL") -> void:
	var box := _open_modal(title, 560.0, "choice")
	if text != "":
		Form.note(box, text, EditorTheme.COL_TEXT).add_theme_font_size_override("font_size", 14)
	var bar := _dialog_bar(box)
	for option: Variant in options:
		if not (option is Dictionary):
			continue
		var entry: Dictionary = option
		var action: Variant = entry.get("call")
		var b := Form.button(bar, String(entry.get("text", "OK")), func() -> void:
			close_dialog()
			if action is Callable and (action as Callable).is_valid():
				(action as Callable).call())
		if entry.get("color") is Color:
			_tint(b, entry["color"])
	if cancel_text != "":
		Form.button(bar, cancel_text, func() -> void: close_dialog())


## Frage mit zwei Antworten. on_yes wird bei JA gerufen.
func confirm(title: String, text: String, yes: String, on_yes: Callable, no := "CANCEL") -> void:
	choice(title, text, [{"text": yes, "call": on_yes}], no)


## Fortschrittsanzeige über allem (Stadt wird gebaut)
func busy(text: String) -> void:
	var box := _open_modal(text, 560.0, "busy")
	Form.note(box, "Please wait …")


func open_dialog() -> void:
	var box := _open_modal("OPEN MISSION", 640.0, "open")
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(620.0, 320.0)
	box.add_child(list)
	var details := Label.new()
	details.add_theme_font_size_override("font_size", 12)
	details.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	box.add_child(details)
	var rows: Array[Dictionary] = []
	var current := String(editor.path)
	var preselect := -1   # die offene Datei, sonst die erste lesbare
	var first_ok := -1
	for m: Dictionary in MissionData.list_missions(true):   # auch die Karte des freien Spiels (free_roam.json)
		var file := String(m.get("file", String(m.get("path", "")).get_file()))
		if m.has("error"):
			# Kaputte Datei: sichtbar, aber nicht wählbar – vorher verschwand sie wortlos aus der Liste
			var bad := list.add_item("⚠ %s – BROKEN (%s)" % [file, String(m["error"])])
			list.set_item_custom_fg_color(bad, EditorTheme.COL_HOSTILE)
			list.set_item_disabled(bad, true)
			list.set_item_tooltip(bad, "This file is not valid mission JSON. Fix it in a text editor (often a missing " +
				"comma) – until then it can't be opened or played.")
			rows.append(m)
			continue
		var is_current := current != "" and String(m.get("path", "")) == current
		var index := list.add_item("%s%s   (%s)" % ["● " if is_current else "", String(m.get("title", file)), file])
		list.set_item_tooltip(index, String(m.get("path", "")) + ("\nopen now" if is_current else ""))
		if is_current:
			preselect = index
			list.set_item_custom_fg_color(index, EditorTheme.COL_CYAN)
		if first_ok < 0:
			first_ok = index
		rows.append(m)
	if rows.is_empty():
		Form.note(box, "No missions saved yet.")
	var bar := _dialog_bar(box)
	var open := func() -> void:
		var picked := list.get_selected_items()
		if picked.is_empty():
			return
		var path := String(rows[picked[0]].get("path", ""))
		close_dialog()
		editor.open_mission(path)
	var open_button := Form.button(bar, "OPEN", open)
	Form.button(bar, "CANCEL", func() -> void: close_dialog())
	var update := func() -> void:
		var picked := list.get_selected_items()
		open_button.disabled = picked.is_empty()
		details.text = _mission_details(rows[picked[0]]) if not picked.is_empty() else "Pick a mission in the list."
	list.item_selected.connect(func(_i: int) -> void: update.call())
	list.empty_clicked.connect(func(_at: Vector2, _button: int) -> void: update.call())
	list.item_activated.connect(func(_i: int) -> void: open.call())
	if preselect < 0:
		preselect = first_ok
	if preselect >= 0:
		list.select(preselect)
		list.ensure_current_is_visible()
	update.call()


## „9 people · 2 objectives · saved 2026-09-27 21:14“ (Ortszeit)
static func _mission_details(m: Dictionary) -> String:
	var parts := PackedStringArray()
	var units := int(m.get("units", 0))
	parts.append("%d %s" % [units, "person" if units == 1 else "people"])
	if m.has("objectives"):
		var goals := int(m["objectives"])
		parts.append("%d objective%s" % [goals, "" if goals == 1 else "s"])
	var modified := int(m.get("modified", 0))
	if modified > 0:
		var local := modified + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		parts.append("saved " + Time.get_datetime_string_from_unix_time(local, true).substr(0, 16))
	return " · ".join(parts)


## Speichern unter. on_saved läuft nach erfolgreichem Speichern (z. B. das Testspiel), button_text benennt den
## Hauptknopf. Eine vorhandene andere Mission wird nie still überschrieben.
func save_as_dialog(on_saved := Callable(), button_text := "SAVE") -> void:
	var box := _open_modal("SAVE MISSION AS" if button_text == "SAVE" else "SAVE MISSION FIRST", 560.0, "save")
	if button_text != "SAVE":
		Form.note(box, "The mission needs a file name before it can be played.", EditorTheme.COL_TEXT)
	var caption := Label.new()
	caption.text = "MISSION FILE NAME"
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	box.add_child(caption)
	var edit := LineEdit.new()
	var path := String(editor.path)
	edit.text = path.get_file().get_basename() if path != "" else MissionData.slug(String(editor.data.get("title", "mission")))
	box.add_child(edit)
	var target_label := Label.new()
	target_label.add_theme_font_size_override("font_size", 12)
	box.add_child(target_label)
	var target_of := func(text: String) -> String:
		return MissionData.missions_dir() + MissionData.slug(text) + MissionData.EXT
	var show_target := func(text: String) -> void:
		var target: String = target_of.call(text)
		var taken := FileAccess.file_exists(target) and target != String(editor.path)
		target_label.text = "Will be saved as: %s%s" % [target.get_file(), "  – replaces an existing mission" if taken else ""]
		target_label.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL if taken else EditorTheme.COL_CYAN)
	show_target.call(edit.text)
	edit.text_changed.connect(func(t: String) -> void: show_target.call(t))
	var save := func() -> void:
		var target: String = target_of.call(edit.text)
		var go := func() -> void:
			if editor.save_as(target) and on_saved.is_valid():
				on_saved.call()
		if FileAccess.file_exists(target) and target != String(editor.path):
			choice("REPLACE MISSION?", "A mission is already saved as %s. Replace it?" % target.get_file(), [
				{"text": "REPLACE", "call": go, "color": EditorTheme.COL_HOSTILE},
				{"text": "OTHER NAME…", "call": func() -> void: save_as_dialog(on_saved, button_text)}])
			return
		close_dialog()
		go.call()
	edit.text_submitted.connect(func(_t: String) -> void: save.call())
	# ESC im Feld schließt den Dialog gleich (sonst beendet der erste Druck nur das Tippen)
	edit.gui_input.connect(func(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and key.keycode == KEY_ESCAPE:
			edit.accept_event()   # nicht weiter an den Editor (dort hieße ESC „Werkzeug beenden“)
			close_dialog())
	var bar := _dialog_bar(box)
	var main := Form.button(bar, button_text, save)
	main.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
	Form.button(bar, "CANCEL", func() -> void: close_dialog())
	edit.grab_focus.call_deferred()
	edit.select_all.call_deferred()


## Alle Tasten und Mausgriffe auf einer Seite (F1 oder ? HELP). Noch einmal F1 schließt sie. Ein anderer offener
## Dialog (Frage, Speichern) bleibt: F1 soll keine offene Frage wegwerfen.
func help_dialog() -> void:
	if dialog_open():
		if _dialog_kind == "help":
			close_dialog()
		return
	var outer := _open_modal("HELP", 900.0, "help")
	# Ablauf + alle Tasten sind höher als der Bildschirm: der Inhalt rollt, CLOSE bleibt unten stehen
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, minf(root.size.y - 170.0, 860.0))
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	Form.heading(box, "HOW TO BUILD A MISSION")
	var steps := GridContainer.new()
	steps.columns = 2
	steps.add_theme_constant_override("h_separation", 14)
	steps.add_theme_constant_override("v_separation", 4)
	box.add_child(steps)
	for pair: Array in HOW_TO:
		var key := Label.new()
		key.text = String(pair[0])
		key.add_theme_font_size_override("font_size", 13)
		key.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
		steps.add_child(key)
		var what := Label.new()
		what.text = String(pair[1])
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		what.custom_minimum_size = Vector2(720.0, 0.0)
		what.add_theme_font_size_override("font_size", 13)
		what.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
		steps.add_child(what)
	Form.separator(box)
	Form.heading(box, "CONTROLS")
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	box.add_child(columns)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for column: VBoxContainer in [left, right]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 6)
		columns.add_child(column)
	for g in SHORTCUTS.size():
		var group: Array = SHORTCUTS[g]
		var column := left if g < 3 else right   # drei Gruppen je Spalte (seit STREETS & HOUSES dazukam)
		Form.heading(column, String(group[0]))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 3)
		column.add_child(grid)
		for pair: Array in group[1]:
			var key := Label.new()
			key.text = String(pair[0])
			key.add_theme_font_size_override("font_size", 13)
			key.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
			grid.add_child(key)
			var what := Label.new()
			what.text = String(pair[1])
			what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			what.custom_minimum_size = Vector2(220.0, 0.0)
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			what.add_theme_font_size_override("font_size", 13)
			what.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
			grid.add_child(what)
	Form.separator(box)
	Form.note(box, "Every button explains itself when you point at it. The INSPECT tab shows the steps of the current tool.")
	var bar := _dialog_bar(outer)
	Form.button(bar, "CLOSE (F1 / ESC)", func() -> void: close_dialog())


# ==============================================================================
#  STADTKARTE
# ==============================================================================

class Minimap extends Control:
	const Config = preload("res://scripts/config.gd")
	const Districts = preload("res://scripts/data/districts.gd")
	const MissionData = preload("res://scripts/mission/mission_data.gd")
	const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
	const CityEdits = preload("res://scripts/world/city_edits.gd")
	const Inspector = preload("res://scripts/editor/editor_inspector.gd")
	const Weapons = preload("res://scripts/data/weapons.gd")
	const LiveCity = preload("res://scripts/editor/editor_city_live.gd")
	const PoliceTool = preload("res://scripts/editor/editor_police_tool.gd")
	const DOT_PICK_PX := 6.0

	var editor
	var _wait := 0.0
	var _dragging := false
	# Freie Karte: Straßenlinien (Welt-x/z) und Hausgrundrisse je Modellstand – gezeichnet über eine skalierte
	# Zeichentransformation, damit die 10-Hz-Neuzeichnung keine Punkte in GDScript umrechnen muss
	var _ff_key := []
	var _ff_roads: Array = []    # [{"line": PackedVector2Array, "road": Breite, "walk": Breite mit Gehwegen}]
	var _ff_nodes: Array = []    # [[Vector2, Radius]]
	var _ff_houses: Array = []   # [PackedVector2Array]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func tick(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0:
			_wait = 0.1   # 10 Hz reicht für die Kamera-Markierung (die Minikarte des Spiels lehrt: nicht je Bild)
			queue_redraw()

	func _scale() -> float:
		return minf(size.x, size.y) / (Config.city_size() + 20.0)   # kleinere Stadt einer Mission (city_size.gd) füllt die Übersicht

	func _to_map(p: Vector3) -> Vector2:
		return size * 0.5 + Vector2(p.x, p.z) * _scale()

	func _to_world(m: Vector2) -> Vector3:
		var v := (m - size * 0.5) / _scale()
		return Vector3(v.x, 0.0, v.y)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var sel := _dot_at(mb.position)
				if not sel.is_empty():
					# Punkt getroffen: diese Figur / Waffe auswählen (die Kamera fliegt hin), nicht nur hinschauen
					_dragging = false
					editor.select(sel, true)
					if editor.ui.current_tab() != 2:
						editor.ui.show_inspector()
					accept_event()
					return
				_dragging = true
				editor.cam.focus(_to_world(mb.position))
			else:
				_dragging = false
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			editor.cam.focus(_to_world((event as InputEventMouseMotion).position))
			accept_event()
		elif mb != null and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			editor.cam.distance = clampf(editor.cam.distance * (0.85 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.18), 6.0, 1150.0)
			accept_event()

	## Agent, Figur oder Waffe unter dem Punkt der Karte (höchstens DOT_PICK_PX entfernt) – {} wenn keiner
	func _dot_at(at: Vector2) -> Dictionary:
		if editor == null or editor.data.is_empty():
			return {}
		var best := {}
		var best_d := DOT_PICK_PX
		var data: Dictionary = editor.data
		var squad: Array = data["squad"]
		for i in squad.size():
			var slot: Dictionary = squad[i]
			var d := _to_map(MissionData.v3(slot["pos"])).distance_to(at)
			if d < best_d:
				best_d = d
				best = {"type": "agent", "index": i}
		for unit: Dictionary in data["units"]:
			var d := _to_map(MissionData.v3(unit["pos"])).distance_to(at)
			if d < best_d:
				best_d = d
				best = {"type": "unit", "id": unit["id"]}
		for item: Dictionary in data["items"]:
			var d := _to_map(MissionData.v3(item["pos"])).distance_to(at)
			if d < best_d:
				best_d = d
				best = {"type": "item", "id": item["id"]}
		return best

	func _dot_text(sel: Dictionary) -> String:
		match String(sel.get("type", "")):
			"agent":
				return "AGENT %d" % (int(sel["index"]) + 1)
			"unit":
				var unit := MissionData.find(editor.data, "units", String(sel["id"]))
				return "%s %s" % [sel["id"], Inspector.unit_name(unit)]
			"item":
				var item := MissionData.find(editor.data, "items", String(sel["id"]))
				return "%s %s" % [sel["id"], Weapons.display_name(String(item.get("weapon", ""))).to_upper()]
		return ""

	## Tooltip: Viertel und Block unter dem Zeiger – oder was der Punkt dort ist
	func _get_tooltip(at_position: Vector2) -> String:
		if editor == null or editor.data.is_empty():
			return ""
		var sel := _dot_at(at_position)
		if not sel.is_empty():
			return _dot_text(sel) + " – click to select"
		var p := _to_world(at_position)
		if editor.city_live != null:
			var house: String = editor.city_live.house_at(p)
			if house != "":
				return "HOUSE %s – click to jump there" % house
			var road: String = editor.city_live.road_at(p)
			if road != "":
				return "STREET %s – click to jump there" % road
			return "X %d · Z %d – click or drag to move the camera" % [roundi(p.x), roundi(p.z)]
		var cell := Vector2i(roundi(p.x / Config.BLOCK_SPACING), roundi(p.z / Config.BLOCK_SPACING))
		var half := Config.half_blocks()
		if absi(cell.x) > half or absi(cell.y) > half:
			return "Click or drag to move the camera"
		var blocks: Dictionary = editor.data["city"]["blocks"]
		var painted := String((blocks.get(CityEdits.block_key(cell), {}) as Dictionary).get("district", ""))
		var district := painted if painted != "" else Districts.of_block(cell.x, cell.y)
		var text := "%s · BLOCK %d,%d" % [String(Districts.info(district).get("name", district.to_upper())), cell.x, cell.y]
		var landmark := Districts.landmark_at(cell.x, cell.y)
		if not landmark.is_empty():
			text += " · " + String(landmark.get("name", ""))
		return text

	func _draw() -> void:
		if editor == null or editor.data.is_empty():
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.05))
		var s := _scale()
		if editor.city_live != null:
			_draw_freeform(s)
		else:
			var half := Config.half_blocks()
			var blocks: Dictionary = editor.data["city"]["blocks"]
			var block_px := Config.SIDEWALK_SIZE * s
			for gx in range(-half, half + 1):
				for gz in range(-half, half + 1):
					var key := CityEdits.block_key(Vector2i(gx, gz))
					var painted := String((blocks.get(key, {}) as Dictionary).get("district", ""))
					var district := painted if painted != "" else Districts.of_block(gx, gz)
					var color: Color = Districts.info(district).get("map_color", Color(0.3, 0.3, 0.4))
					color = color.darkened(0.45)
					if not Districts.landmark_at(gx, gz).is_empty():
						color = color.lightened(0.25)
					var c := _to_map(Vector3(gx * Config.BLOCK_SPACING, 0.0, gz * Config.BLOCK_SPACING))
					draw_rect(Rect2(c - Vector2.ONE * block_px * 0.5, Vector2.ONE * block_px), color)
					if blocks.has(key) and String((blocks[key] as Dictionary).get("archetype", "")) != "":
						draw_rect(Rect2(c - Vector2.ONE * block_px * 0.5, Vector2.ONE * block_px), EditorTheme.COL_CITY, false, 1.0)
		var data: Dictionary = editor.data
		for zone: Dictionary in data["zones"]:
			draw_circle(_to_map(MissionData.v3(zone["pos"])), maxf(float(zone.get("radius", 6.0)) * s, 2.5), Color(EditorTheme.COL_ZONE, 0.6))
		# Punkte mit dunklem Rand: auf den bunten Vierteln sonst kaum zu sehen
		var rim := Color(0.0, 0.0, 0.0, 0.9)
		for item: Dictionary in data["items"]:
			var at := _to_map(MissionData.v3(item["pos"]))
			if Inspector.is_cargo(item):
				# Missionsgegenstand (Koffer …): größere Raute – das Ding, um das sich die Mission dreht, sieht man sofort
				var r := 4.5
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
					at + Vector2(-r, 0)]), rim)
				r = 3.0
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
					at + Vector2(-r, 0)]), EditorTheme.COL_ITEM)
				continue
			draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5, 5)), rim)
			draw_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3, 3)), EditorTheme.COL_ITEM)
		for unit: Dictionary in data["units"]:
			var at := _to_map(MissionData.v3(unit["pos"]))
			var team_col := EditorTheme.team_color(String(unit.get("team", "")))
			if MissionData.is_spider(unit):
				# Spinne: größere Scheibe mit acht kurzen Beinen – auf der Karte sofort von den Figuren zu unterscheiden
				for k in 8:
					var leg := Vector2.from_angle(TAU * (float(k) + 0.5) / 8.0)
					draw_line(at + leg * 3.0, at + leg * 9.0, rim, 3.0)
					draw_line(at + leg * 3.0, at + leg * 8.5, team_col, 1.5)
				draw_circle(at, 5.5, rim)
				draw_circle(at, 4.5, team_col)
				continue
			if MissionData.is_police_vehicle(unit):
				# Polizeifahrzeug: Rechteck mit blauem Rand in Teamfarbe (Flugstreife hohl) – kein Punkt wie eine Figur
				var box := Rect2(at - Vector2(5.0, 3.5), Vector2(10.0, 7.0))
				draw_rect(box.grow(1.5), rim)
				draw_rect(box, PoliceTool.COL_POLICE)
				draw_rect(box.grow(-2.0), rim if MissionData.vehicle_of(unit) == MissionData.VEHICLE_FLYER else team_col)
				continue
			draw_circle(at, 4.5, rim)
			draw_circle(at, 3.5, team_col)
		for slot: Dictionary in data["squad"]:
			var at := _to_map(MissionData.v3(slot["pos"]))
			draw_circle(at, 4.5, rim)
			draw_circle(at, 3.5, EditorTheme.COL_AGENT)
		# Auswahl: weißer Ring – so findet man das Gewählte auch auf der Karte
		var selection: Dictionary = editor.selection
		if not selection.is_empty():
			var chosen: Vector3 = editor.selection_position(selection)
			if chosen != Vector3.INF:
				draw_arc(_to_map(chosen), 6.5, 0.0, TAU, 24, Color.WHITE, 1.5, true)
		# Kamera: Pivot und Blickrichtung
		var pivot := _to_map(editor.cam.pivot)
		var yaw := deg_to_rad(float(editor.cam.yaw))
		var forward := Vector2(-sin(yaw), -cos(yaw))
		var reach := clampf(float(editor.cam.distance) * s, 6.0, 60.0)
		draw_line(pivot, pivot + forward * reach, Color(1, 1, 1, 0.8), 1.5)
		draw_arc(pivot, reach * 0.6, 0.0, TAU, 24, Color(1, 1, 1, 0.5), 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.34, 0.8, 0.7), false, 1.0)

	## Freie Karte: Kartenfläche, Gehwege, Fahrbahnen und Häuser aus dem Modell (je Modellstand zwischengespeichert)
	func _draw_freeform(s: float) -> void:
		var live = editor.city_live
		var half := LiveCity.MAP_HALF
		draw_rect(Rect2(_to_map(Vector3(-half, 0.0, -half)), Vector2.ONE * half * 2.0 * s), Color(0.07, 0.07, 0.1))
		var key := [live.model.get_instance_id(), live.revision()]
		if key != _ff_key:
			_ff_key = key
			_ff_roads.clear()
			_ff_nodes.clear()
			_ff_houses.clear()
			var road_list: Dictionary = live.roads()
			var lines: Dictionary = live.all_lines()
			for id: Variant in lines:
				var r: Dictionary = road_list.get(id, {})
				var walk: Vector2 = LiveCity._walk(r)
				var w := float(r.get("w", 6.0))
				_ff_roads.append({"line": lines[id], "road": w, "walk": w + walk.x + walk.y})
			for id: Variant in live.nodes():
				var p: Vector2 = live.node_pos(str(id))
				if p != Vector2.INF:
					_ff_nodes.append([p, 6.5])
			for poly: Variant in live.all_footprints().values():
				if poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3:
					_ff_houses.append(poly)
		# Welt-Meter direkt zeichnen: Mitte der Karte = Mitte des Felds, s Punkte je Meter
		draw_set_transform(size * 0.5, 0.0, Vector2(s, s))
		var walk_color := Color(0.32, 0.34, 0.42)
		var road_color := Color(0.14, 0.14, 0.2)
		for r: Dictionary in _ff_roads:
			if (r["line"] as PackedVector2Array).size() >= 2:
				draw_polyline(r["line"], walk_color, float(r["walk"]))
		for n: Array in _ff_nodes:
			draw_circle(n[0], float(n[1]), walk_color)
		for r: Dictionary in _ff_roads:
			if (r["line"] as PackedVector2Array).size() >= 2:
				draw_polyline(r["line"], road_color, float(r["road"]))
		for poly: PackedVector2Array in _ff_houses:
			draw_colored_polygon(poly, Color(0.5, 0.62, 0.95, 0.9))
		# Spielfeld (live, siehe editor_city_live.update_field): außen abgedunkelt, innen gerahmt
		var f: Rect2 = live.field
		if f.has_area():
			var shade := Color(0.0, 0.0, 0.0, 0.45)
			draw_rect(Rect2(-half, -half, half * 2.0, maxf(f.position.y + half, 0.0)), shade)
			draw_rect(Rect2(-half, f.end.y, half * 2.0, maxf(half - f.end.y, 0.0)), shade)
			draw_rect(Rect2(-half, f.position.y, maxf(f.position.x + half, 0.0), f.size.y), shade)
			draw_rect(Rect2(f.end.x, f.position.y, maxf(half - f.end.x, 0.0), f.size.y), shade)
			draw_rect(f, Color(0.6, 0.88, 1.0, 0.85), false, 1.5 / maxf(s, 0.001))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
