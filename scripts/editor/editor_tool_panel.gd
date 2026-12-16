extends RefCounted
## editor_tool_panel.gd – Die Einstellungen des gewählten Werkzeugs in der linken Tafel des Missionseditors
## (unter dem Werkzeug-Raster). editor_ui.gd ruft build(_tool_box) aus refresh_tool() auf.
##
## Grundsätze (Nutzerwunsch „der Editor muss super intuitiv sein“):
##   - Jedes Platzier-Werkzeug beginnt mit „✓ DONE (ESC)“ – der Ausweg ist sichtbar, nicht nur ESC/Rechtsklick.
##   - Die aktuelle Wahl steht OBEN (CHOSEN-Karte, gedrückter Knopf), nicht irgendwo unter der Falz.
##   - Auswahllisten stehen auf eigener Zeile in voller Breite (Form.stacked): in 262 px neben einer 92-px-Beschriftung
##     wurden „GUARD – holds position“ oder „HIGH-RISE“ mitten im Wort abgeschnitten.
##   - Was sich ändert, ohne dass refresh_tool läuft (Auswahl, Waffen der Agenten, geplante Stadt), hält ein kleiner
##     Ticker aktuell, statt die Tafel neu zu bauen: Neubau setzt die Bildlaufleiste zurück und nimmt Feldern den Fokus.

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Districts = preload("res://scripts/data/districts.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const CitySize = preload("res://scripts/world/city_size.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Inspector = preload("res://scripts/editor/editor_inspector.gd")
const EditorAudioField = preload("res://scripts/editor/editor_audio_field.gd")
## Werkzeug POLICE: Pinselwerte, Modellvorschau und Farbe teilt sich die Tafel mit dem Werkzeugknoten
const PoliceTool = preload("res://scripts/editor/editor_police_tool.gd")

## Bildpunkte je Seite im Objekt-Browser (Vorschaubilder werden je Seite frisch geladen)
const ASSET_PAGE := 40
## Aufgehellte Vorschaubilder im Speicher: 256² RGB je Bild – ganz durchgeblättert wären das über 300 MB, darum
## wird der Vorrat geleert, sobald er so groß wird (die aktuelle Seite lädt dann einmal neu)
const THUMB_CACHE := 160
## Kantenlänge der Objekt-Kacheln: 2 Spalten + Abstand passen gerade in die linke Tafel
const ASSET_TILE := 112.0
## Anzeigenamen der Kategorien des Katalogs (swars_objects catalog.json "category")
const ASSET_CATEGORIES := {
	"building": "BUILDINGS", "tower": "TOWERS", "structure": "STRUCTURES", "statue": "STATUES", "sculpture": "SCULPTURES",
	"monument": "MONUMENTS", "bridge": "BRIDGES", "road piece": "ROAD PIECES", "train track": "TRAIN TRACKS",
	"train station": "TRAIN STATION", "shuttle tube": "SHUTTLE TUBES", "fence": "FENCES", "wall": "WALLS", "gate": "GATES",
	"sign": "SIGNS", "billboard": "BILLBOARDS", "dome": "DOMES", "industrial": "INDUSTRIAL", "prop": "PROPS",
	"street furniture": "STREET FURNITURE", "debris": "DEBRIS", "ruin": "RUINS", "vehicle": "VEHICLES",
	"weapon mount": "WEAPON MOUNTS", "rotor": "ROTORS"}
const TERRAIN_MODES := [["raise", "RAISE", "Lift the ground"], ["lower", "LOWER", "Dig into the ground"],
	["smooth", "SMOOTH", "Soften edges and bumps"], ["flatten", "FLATTEN", "Level to the height where you started the stroke"],
	["reset", "TO ZERO", "Back to street level (0 m)"]]
const PLACE_LINE := "Click empty ground = place · click one = select · drag one = move · right-click = stop"
const REMOVE_LINE := "Click empty ground = place · click one = select · drag one = move · right-click = remove"

var ui
var editor
var _box: VBoxContainer
var _ticker: Ticker
var _compact: Theme          # Waffenliste: Schrift 13, Innenrand 2 – 28 Einträge ohne Endlos-Scrollen
var _tile_theme: Theme       # Objekt-Kacheln: Innenrand 3, damit das Vorschaubild den Knopf füllt
var _swatches := {}          # Farbe (html) -> ImageTexture 14 px (Viertel-Knöpfe)
var _thumbs := {}            # Objekt-id -> aufgehellte Textur
var _size_suffix: RegEx
# Objekt-Browser (ORIGINALS): Teile, die beim Suchen ohne Neubau der Tafel nachgeführt werden
var _asset_search: LineEdit
var _asset_cats: OptionButton
var _asset_grid: GridContainer
var _asset_count: Label
var _asset_chosen: Label
var _asset_pagers: Array = []   # [{row, prev, label, next}] oben und unter dem Raster


func _init(editor_ui) -> void:
	ui = editor_ui
	editor = ui.editor
	_size_suffix = RegEx.new()
	_size_suffix.compile("\\s*\\([^()]*\\)\\s*$")


# ==============================================================================
#  AUFBAU
# ==============================================================================

## Leert box und baut die Einstellungen für editor.tool
func build(box: VBoxContainer) -> void:
	Inspector.clear(box)
	_box = box
	_ticker = null
	_asset_grid = null
	_asset_cats = null
	_asset_search = null
	_asset_count = null
	_asset_chosen = null
	_asset_pagers = []
	var brush: Dictionary = editor.brush
	match String(editor.tool):
		"select":
			Form.heading(_box, "SELECT")
			Form.note(_box, "Click an object to select it · drag it to move · drag empty ground to pan · " +
				"click a building to open its floors.")
		"agent":
			_agent_brush(brush)
		"enemy", "person":
			_people_brush(brush)
		"spider":
			_spider_brush(brush)
		"police":
			_police_brush(brush)
		"weapon":
			_weapon_brush(brush)
		"patrol":
			_patrol_brush(brush)
		"zone":
			_zone_brush(brush)
		"camera":
			_camera_brush(brush)
		"city":
			_city_brush(brush)
		"props":
			_props_brush(brush)
		"assets":
			_assets_brush(brush)
	_clip_buttons(_box)


## Lange Beschriftungen dürfen die linke Tafel nicht verbreitern: alle Knöpfe schneiden ab und füllen die Breite.
## Ausnahmen tragen das Meta "keep" (kleine Symbolknöpfe wie ✕) oder "wrap" (umbrechende Rasterknöpfe – mit
## clip_text wüchse ihre Höhe nicht mit, die zweite Zeile wäre abgeschnitten).
static func _clip_buttons(node: Node) -> void:
	for child in node.get_children():
		if child is Button and not child.has_meta("keep"):
			if not child.has_meta("wrap"):
				(child as Button).clip_text = true
			(child as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_clip_buttons(child)


## Oben in jedem Platzier-Werkzeug: der sichtbare Ausweg, darunter in einer Zeile, was Klicks hier tun
func _done_bar(line := PLACE_LINE, text := "✓ DONE (ESC)", on_press := Callable()) -> Button:
	var done := on_press
	if not done.is_valid():
		done = func() -> void: editor.set_tool("select")
	var b := Form.button(_box, text, done, "Stop and go back to the SELECT tool")
	b.add_theme_color_override("font_color", EditorTheme.COL_CIVILIAN)
	b.add_theme_stylebox_override("normal", EditorTheme.box(EditorTheme.COL_BUTTON, Color(EditorTheme.COL_CIVILIAN, 0.55)))
	b.add_theme_stylebox_override("hover", EditorTheme.box(EditorTheme.COL_BUTTON_HOVER, EditorTheme.COL_CIVILIAN))
	if line != "":
		Form.note(_box, line)
	return b


## Hält eine Stelle der Tafel aktuell (etwa 4x je Sekunde) – fn läuft sofort einmal
func _live(fn: Callable) -> void:
	if _ticker == null:
		_ticker = Ticker.new()
		_box.add_child(_ticker)
	_ticker.calls.append(fn)
	fn.call()


## Tafel neu bauen, aber erst nach dem laufenden Signal (der auslösende Knopf gehört noch zur alten Tafel)
func _rebuild_later() -> void:
	Callable(ui, "refresh_tool").call_deferred()


func _toggle(parent: Control, text: String, pressed: bool, on_press: Callable, tooltip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = pressed
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tooltip
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(grid)
	return grid


## Knopf im Raster, der bei langen Namen umbricht statt abzuschneiden („VENDING MACHINE“ in einer halben Tafel)
func _wrap(b: Button) -> Button:
	b.set_meta("wrap", true)
	b.clip_text = false
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Knopf-Stil mit kleinerem Innenrand aus dem Editor-Theme abgeleitet (gleiche Farben, wenn EditorTheme sich ändert)
func _theme_with_margins(pad_h: float, pad_v: float, font_size := 0) -> Theme:
	var base: Theme = null
	if ui.root != null and ui.root.theme != null:
		base = ui.root.theme
	else:
		base = EditorTheme.build()
	var t := Theme.new()
	for key: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var s := base.get_stylebox(key, "Button").duplicate() as StyleBox
		s.content_margin_left = pad_h
		s.content_margin_right = pad_h
		s.content_margin_top = pad_v
		s.content_margin_bottom = pad_v
		t.set_stylebox(key, "Button", s)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	if font_size > 0:
		t.set_font_size("font_size", "Button", font_size)
	return t


# ==============================================================================
#  AGENTEN
# ==============================================================================

func _agent_brush(brush: Dictionary) -> void:
	_done_bar()
	Form.heading(_box, "AGENT START POSITIONS")
	var squad: Array = editor.data.get("squad", [])
	var buttons: Array[Button] = []
	for i in squad.size():
		var b := _toggle(_box, "", false, func() -> void:
			brush["agent"] = i
			editor.select({"type": "agent", "index": i}, true)
			if ui.current_tab() != 2:
				ui.show_inspector()
			ui.refresh_tool(), "Choose this agent – the next click on the ground moves the agent there")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		buttons.append(b)
	# Waffen ändern sich im Formular rechts, der nächste Agent nach jedem Klick in die Stadt: live nachführen
	_live(func() -> void:
		var slots: Array = editor.data.get("squad", [])
		for i in mini(buttons.size(), slots.size()):
			var text := "AGENT %d · %s" % [i + 1, _loadout_text(slots[i])]
			# Starttarnung (COVER im Formular): „AGENT 1 · UZI · AS ZEALOT“
			var look: Dictionary = MissionData.disguise_of(editor.data, slots[i], i) if slots[i] is Dictionary else {}
			var role := String(look.get("role", ""))
			if role != "":
				text += " · AS " + String(MissionData.ROLE_WORDS.get(role, role)).to_upper()
			if buttons[i].text != text:
				buttons[i].text = text
				buttons[i].tooltip_text = text
			buttons[i].set_pressed_no_signal(int(editor.brush.get("agent", 0)) == i))
	Form.note(_box, "Click the ground to move the highlighted agent. His weapons and his start disguise (COVER) " +
		"are in the form on the right.",
		EditorTheme.COL_TEXT)


## „UZI +1“ (erste Waffe + Zahl der übrigen), „ALL WEAPONS“ bei leerer Ausrüstung (= freie Wahl wie im Spiel)
static func _loadout_text(slot: Dictionary) -> String:
	var weapons: Array = slot.get("weapons", [])
	if weapons.is_empty():
		return "ALL WEAPONS"
	var first := Weapons.short_name(String(weapons[0])).to_upper()
	return first if weapons.size() == 1 else "%s +%d" % [first, weapons.size() - 1]


# ==============================================================================
#  FEINDE, PERSONEN
# ==============================================================================

func _people_brush(brush: Dictionary) -> void:
	var hostile: bool = editor.tool == "enemy"
	_done_bar()
	Form.heading(_box, "ENEMY TO PLACE" if hostile else "PERSON TO PLACE")
	var civilian := false
	if not hostile:
		var teams: Array = Inspector.TEAM_ITEMS.filter(func(item: Variant) -> bool: return String(item[0]) != "hostile")
		Form.option(Form.stacked(_box, "TEAM"), teams, brush.get("person_team", "civilian"), func(v: Variant) -> void:
			brush["person_team"] = v
			_rebuild_later())
		civilian = String(brush.get("person_team", "civilian")) == MissionData.TEAM_CIVILIAN
	var role_key := "enemy_role" if hostile else "person_role"
	var weapon_key := "enemy_weapon" if hostile else "person_weapon"
	var roles: Array = Inspector.ROLES.slice(0, 6) if hostile else Inspector.ROLES
	var current := String(brush.get(role_key, roles[0][0]))
	Form.option(Form.stacked(_box, "ROLE"), roles, current, func(v: Variant) -> void:
		brush[role_key] = v
		brush[weapon_key] = editor.default_weapon(String(v), hostile)
		_rebuild_later())
	if not brush.has(weapon_key):
		brush[weapon_key] = editor.default_weapon(current, hostile)
	# Zivilisten tragen nie Waffen (mission_editor legt sie unbewaffnet an) – die Liste darf dann nicht UZI zeigen
	var weapon := Form.option(Form.stacked(_box, "WEAPON"), Inspector.weapon_items(true, true),
		"" if civilian else brush.get(weapon_key, ""), func(v: Variant) -> void: brush[weapon_key] = v)
	if civilian:
		weapon.disabled = true
		Form.note(_box, "Civilians never carry weapons – choose NEUTRAL for an armed person", EditorTheme.COL_NEUTRAL)
	var behavior_key := "enemy_behavior" if hostile else "person_behavior"
	var behavior := String(brush.get(behavior_key, "guard" if hostile else "wander"))
	Form.option(Form.stacked(_box, "BEHAVIOR"), Inspector.BEHAVIOR_ITEMS, behavior, func(v: Variant) -> void:
		brush[behavior_key] = v
		_rebuild_later())
	if behavior == MissionData.BEHAVIOR_PATROL:
		Form.note(_box, "After placing, click the waypoints – ENTER when done.")
	var spawn_key := "enemy_spawn" if hostile else "person_spawn"
	var spawn := String(brush.get(spawn_key, "start"))
	Form.option(Form.stacked(_box, "APPEARS"), Inspector.SPAWN_ITEMS, spawn, func(v: Variant) -> void:
		brush[spawn_key] = v
		_rebuild_later())
	if spawn == "script":
		Form.note(_box, "Invisible until a rule in the SCRIPT tab spawns them.")
	Form.separator(_box)
	var route := Form.button(_box, "+ PATROL ROUTE FOR SELECTED (6)", func() -> void: editor.start_patrol_tool(),
		"Click waypoints for the selected person, ENTER when done")
	# Die Auswahl wechselt bei jedem Klick in die Stadt, ohne dass die Tafel neu gebaut wird
	_live(func() -> void: route.disabled = editor.patrol_unit().is_empty())


# ==============================================================================
#  MILITIA SPIDER
# ==============================================================================

## SPIDER (Taste M): Oben eine Karte, die in drei Zeilen sagt, was die Spinne ist und was nach dem Klick kommt (die Route
## auf die Dächer klicken) – darunter nur die Werte, die man vor dem Setzen wählen will. Rolle und Waffe gibt es nicht:
## Sie ist immer Miliz mit vier Pulslasern. Vorgabe PATROL: Nach dem Setzen geht es gleich ans Routenklicken.
func _spider_brush(brush: Dictionary) -> void:
	_done_bar("Click a roof or a street = place · click a spider = select · drag it = move · right-click = stop")
	var card := Form.card(_box, EditorTheme.COL_HOSTILE)
	var title := Label.new()
	title.text = Inspector.SPIDER_NAME
	title.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE.lightened(0.2))
	title.add_theme_font_size_override("font_size", 15)
	card.add_child(title)
	Form.hint(card, "Walks over roofs and up walls – its legs span narrow street canyons. Fires 4 pulse lasers " +
		"at up to 4 targets at once. Weak on top – hit it from above (roofs).")
	Form.note(card, "1. Click a ROOF (or a street) to place it.\n2. Then click ROOFS for its route – ENTER when done.",
		EditorTheme.COL_CYAN)
	var hostile := String(brush.get("spider_team", MissionData.TEAM_HOSTILE)) != MissionData.TEAM_NEUTRAL
	Form.option(Form.stacked(_box, "TEAM"), Inspector.SPIDER_TEAM_ITEMS,
		MissionData.TEAM_HOSTILE if hostile else MissionData.TEAM_NEUTRAL,
		func(v: Variant) -> void:
			brush["spider_team"] = v
			_rebuild_later())
	var behavior := String(brush.get("spider_behavior", MissionData.BEHAVIOR_PATROL))
	Form.option(Form.stacked(_box, "BEHAVIOR"), Inspector.SPIDER_BEHAVIOR_ITEMS, behavior,
		func(v: Variant) -> void:
			brush["spider_behavior"] = v
			_rebuild_later())
	if behavior == MissionData.BEHAVIOR_PATROL:
		Form.note(_box, "After placing, click the ROOFS of its route – ENTER when done.", EditorTheme.COL_TEXT)
	if hostile:
		Form.spin(Form.row(_box, "ALERT", "How close the squad may come before it attacks (it sees 60 m)"),
			float(brush.get("spider_alert", MissionData.SPIDER_ALERT)), 3.0, 60.0, 1.0,
			func(v: float) -> void: brush["spider_alert"] = v, " m")
	Form.spin(Form.row(_box, "HEALTH", "100 % = normal (heavily armoured). 200 % takes twice as many hits"),
		float(brush.get("spider_health", 1.0)) * 100.0, 10.0, 1000.0, 10.0,
		func(v: float) -> void: brush["spider_health"] = v / 100.0, " %")
	var spawn := String(brush.get("spider_spawn", MissionData.SPAWN_START))
	Form.option(Form.stacked(_box, "APPEARS"), Inspector.SPAWN_ITEMS, spawn,
		func(v: Variant) -> void:
			brush["spider_spawn"] = v
			_rebuild_later())
	if spawn == MissionData.SPAWN_SCRIPT:
		Form.note(_box, "Invisible until a rule in the SCRIPT tab spawns it.")
	Form.separator(_box)
	var route := Form.button(_box, "+ ROUTE FOR SELECTED SPIDER (6)", func() -> void: editor.start_patrol_tool(),
		"Click roofs for the selected spider's route, ENTER when done")
	# Die Auswahl wechselt bei jedem Klick in die Stadt, ohne dass die Tafel neu gebaut wird
	_live(func() -> void: route.disabled = not MissionData.is_spider(editor.patrol_unit()))


# ==============================================================================
#  POLIZEIFAHRZEUG (Taste P)
# ==============================================================================

## POLICE: Karte oben (was es ist, was die Besatzung selbst entscheidet), drei Knöpfe für die Art, darunter das Modell der
## gewählten Art in einer kleinen drehenden Vorschau, dann die Werte vor dem Setzen: BESATZUNG als Schieber (je Art gemerkt),
## Verhalten der Art, Seite, Alarmweite (feindlich), Erscheinen. Gesetzt wird per Klick auf die Straße (editor_police_tool.gd).
func _police_brush(brush: Dictionary) -> void:
	_done_bar("Click the street = place · click a vehicle = select · drag it = move · right-click = stop")
	var kind := PoliceTool.brush_kind(brush)
	var card := Form.card(_box, PoliceTool.COL_POLICE)
	var title := Label.new()
	title.text = "POLICE VEHICLE WITH CREW"
	title.add_theme_color_override("font_color", PoliceTool.COL_POLICE.lightened(0.2))
	title.add_theme_font_size_override("font_size", 15)
	card.add_child(title)
	Form.hint(card, "The officers decide themselves: stay inside and shoot from the windows, or get out and fight on foot. " +
		"Destroying the vehicle kills everybody inside.")
	Form.note(card, "1. Pick the vehicle and its crew below.\n2. Click the STREET – it lines up along the street.",
		EditorTheme.COL_CYAN)
	var grid := _grid(3)
	for entry: Array in [["car", "PATROL CAR", "1–4 officers · drives on the street"],
			["van", "POLICE VAN", "Up to 8 officers · street only (too tall for the skywalks)"],
			["flyer", "AIR PATROL", "Flying patrol car · 1–4 officers · lands to let them out"]]:
		var id := String(entry[0])
		_wrap(_toggle(grid, String(entry[1]), kind == id, func() -> void:
			brush["police_vehicle"] = id
			_rebuild_later(), String(entry[2])))
	PoliceTool.model_preview(_box, kind, editor.materials)
	var span := MissionData.crew_range(kind)
	var row := Form.row(_box, "CREW", Inspector.VEHICLE_CREW_TIP)
	var shown := Label.new()
	shown.custom_minimum_size = Vector2(54.0, 0.0)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.add_theme_font_size_override("font_size", 13)
	shown.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	Form.slider(row, float(PoliceTool.brush_crew(brush, kind)), float(span.x), float(span.y), 1.0,
		func(v: float) -> void: brush["police_crew_" + kind] = roundi(v), shown, "%d OF " + str(span.y))
	row.add_child(shown)
	var items: Array = Inspector.FLYER_BEHAVIOR_ITEMS if kind == MissionData.VEHICLE_FLYER else Inspector.VEHICLE_BEHAVIOR_ITEMS
	Form.option(Form.stacked(_box, "BEHAVIOR"), items, PoliceTool.brush_behavior(brush, kind), func(v: Variant) -> void:
		brush["police_behavior_" + kind] = v
		_rebuild_later())
	var hostile := String(brush.get("police_team", MissionData.TEAM_NEUTRAL)) == MissionData.TEAM_HOSTILE
	Form.option(Form.stacked(_box, "TEAM"), Inspector.VEHICLE_TEAM_ITEMS,
		MissionData.TEAM_HOSTILE if hostile else MissionData.TEAM_NEUTRAL, func(v: Variant) -> void:
			brush["police_team"] = v
			_rebuild_later())
	if hostile:
		Form.spin(Form.row(_box, "ALERT", "How close the squad may come before the crew attacks (the windows shoot 24 m)"),
			float(brush.get("police_alert", MissionData.VEHICLE_ALERT)), 3.0, 60.0, 1.0,
			func(v: float) -> void: brush["police_alert"] = v, " m")
	var spawn := String(brush.get("police_spawn", MissionData.SPAWN_START))
	Form.option(Form.stacked(_box, "APPEARS"), Inspector.SPAWN_ITEMS, spawn, func(v: Variant) -> void:
		brush["police_spawn"] = v
		_rebuild_later())
	if spawn == MissionData.SPAWN_SCRIPT:
		Form.note(_box, "Not there until a rule in the SCRIPT tab spawns it.")
	if PoliceTool.brush_behavior(brush, kind) == MissionData.VEHICLE_RESPOND:
		Form.note(_box, "RESPOND: waits and comes to the squad when the mission ALARM goes" +
			(" – or as soon as it sees them." if hostile else "."), EditorTheme.COL_TEXT)


# ==============================================================================
#  WAFFEN
# ==============================================================================

## Werkzeug ITEM (Kennung "weapon", Taste 5): Waffen UND Missionsgegenstände (Koffer, Datenkern … – Nutzer 2026-10-12)
## an den Boden legen. Die Gegenstände stehen als eigene Gruppe MISSION ITEMS oben in der Liste; ihre Karte zeigt den
## Namen aus cargo.gd und statt eines Waffensymbols (das es für sie nicht gibt) den Weg zum Lieferziel.
func _weapon_brush(brush: Dictionary) -> void:
	_done_bar()
	var chosen := String(brush.get("weapon_item", "minigun"))
	var cargo := Cargo.has(chosen)
	var card := Form.card(_box, EditorTheme.COL_ITEM)
	var title := Label.new()
	title.text = "CHOSEN: " + (Cargo.display_name(chosen) if cargo else Weapons.display_name(chosen)).to_upper()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override("font_color", EditorTheme.COL_ITEM)
	title.add_theme_font_size_override("font_size", 15)
	card.add_child(title)
	if cargo:
		Form.hint(card, Cargo.description(chosen))
		Form.note(card, "MISSION ITEM – an agent picks it up and carries it in his left hand. Select it after placing: " +
			"+ BRING TO ZONE ▾ makes the delivery objective.", EditorTheme.COL_ITEM)
	# Waffensymbol nur für echte Waffen: Für Gegenstände gibt es keine PNG (kein Ladeversuch ins Leere)
	var icon_tex: Texture2D = null
	if not cargo:
		icon_tex = TextureLoader.load_texture(Weapons.icon_path(chosen))
	if icon_tex != null:
		# Das Symbol aus dem Originalspiel (181 x 42) – daran erkennt man die Waffe schneller als am Namen
		var icon := TextureRect.new()
		icon.texture = icon_tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(0.0, 42.0)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		card.add_child(icon)
	if not cargo:
		Form.hint(card, Weapons.description(chosen))
		# Eine Zeile, damit man die Gegenstände oben in der Liste nicht für Waffen hält
		Form.note(_box, "MISSION ITEMS (top of the list): an agent carries them – deliver them to a ZONE.")
	# Eine Spalte, kompakt: zwei Spalten schnitten „MOLECULAR DISSOLVER“ oder „NUCLEAR GRENADE“ ab
	if _compact == null:
		_compact = _theme_with_margins(6.0, 2.0, 13)
	var list := VBoxContainer.new()
	list.theme = _compact
	list.add_theme_constant_override("separation", 3)
	_box.add_child(list)
	for item: Array in Inspector.weapon_items(false, true, true):
		if String(item[0]) == Form.SEP:
			Form.heading(list, String(item[1]))
			continue
		var id := String(item[0])
		var b := _toggle(list, String(item[1]), chosen == id, func() -> void:
			brush["weapon_item"] = id
			ui.refresh_tool(), String(item[2]) if item.size() > 2 else Weapons.description(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT


# ==============================================================================
#  WEGPUNKTE
# ==============================================================================

func _patrol_brush(_brush: Dictionary) -> void:
	_done_bar("", "✓ DONE (ENTER)", func() -> void: editor.finish_patrol())
	Form.heading(_box, "PATROL ROUTE")
	var note := Form.note(_box, "", EditorTheme.COL_TEXT)
	# Wegpunkte kommen per Klick in die Stadt dazu oder verschwinden im Formular rechts: Zeile live nachführen
	_live(func() -> void:
		var unit: Dictionary = editor.patrol_unit()
		var text := ""
		if unit.is_empty():
			text = "Click a person first – then click the ground for each waypoint."
		else:
			var who := "%s (%s)" % [unit["id"], Inspector.unit_name(unit)]
			var count := (unit["patrol"]["points"] as Array).size()
			var insert := int(editor.brush.get("patrol_insert", -1))
			if insert >= 0:
				text = "Inserting waypoints for %s after waypoint %d." % [who, insert]
			else:
				text = "Adding waypoints for %s (%d so far)." % [who, count]
			if MissionData.is_spider(unit):
				text += "\nClick ROOFS – it walks from roof to roof. A street point sends it down into the canyon."
		if note.text != text:
			note.text = text
			note.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL if unit.is_empty() else EditorTheme.COL_TEXT))
	Form.note(_box, "Click the ground = next waypoint · click a waypoint = select it · ENTER or right-click = done")


# ==============================================================================
#  ZONEN
# ==============================================================================

func _zone_brush(brush: Dictionary) -> void:
	_done_bar()
	Form.heading(_box, "NEW ZONE")
	Form.note(_box, "A zone is a named place the script reacts to – the extraction point, an ambush trigger …",
		EditorTheme.COL_TEXT)
	Form.line(Form.row(_box, "NAME"), String(brush.get("zone_name", "ZONE")),
		func(v: String) -> void: brush["zone_name"] = v, "e.g. EXTRACT, AMBUSH")
	Form.spin(Form.row(_box, "RADIUS", "CTRL + WHEEL changes it"), float(brush.get("zone_radius", 6.0)), 1.0, 120.0, 0.5,
		func(v: float) -> void: brush["zone_radius"] = v, " m")
	Form.note(_box, "CTRL + WHEEL changes it")


# ==============================================================================
#  ZWISCHENSEQUENZEN (Werkzeug „camera“)
# ==============================================================================

func _camera_brush(brush: Dictionary) -> void:
	_done_bar("Fly the camera, press C to record a shot · click a shot marker = select it")
	Form.heading(_box, "CUTSCENE")
	var scenes: Array = editor.data["cutscenes"]
	var items: Array = []
	for scene: Dictionary in scenes:
		items.append([String(scene["id"]), String(scene.get("name", scene["id"]))])
	var current := String(brush.get("cutscene", ""))
	if MissionData.find(editor.data, "cutscenes", current).is_empty():
		current = String(scenes[0]["id"]) if not scenes.is_empty() else ""
		brush["cutscene"] = current
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	_box.add_child(top)
	if not items.is_empty():
		Form.option(top, items, current, func(v: Variant) -> void:
			brush["cutscene"] = v
			_rebuild_later())
	var add := Form.button(top, "+ NEW" if not items.is_empty() else "+ NEW CUTSCENE", func() -> void:
		var id := MissionData.new_id(editor.data)
		editor.edit("New cutscene", func() -> void: scenes.append(MissionData.new_cutscene(id)))
		brush["cutscene"] = id
		ui.refresh_tool(), "Start a new, empty cutscene")
	if not items.is_empty():
		add.set_meta("keep", true)
	if current == "":
		Form.note(_box, "No cutscene yet – make one, fly to the first view and press C.", EditorTheme.COL_TEXT)
		return
	var scene := MissionData.find(editor.data, "cutscenes", current)
	var shots: Array = scene["shots"]
	Form.line(Form.row(_box, "NAME"), String(scene.get("name", "")), func(v: String) -> void:
		editor.edit("Cutscene name", func() -> void: scene["name"] = v)
		_rebuild_later(), "e.g. INTRO")
	# MUSIK der Sequenz (statt der Spielmusik, solange sie läuft). Die Wahl kann später kommen (Auswahldialog, Import):
	# dann die Sequenz frisch holen – ein Rückgängig dazwischen hätte die Daten ersetzt. Lautstärke: MISSION-Reiter.
	EditorAudioField.build(_box, editor, String(scene.get("music", "")), func(path: String) -> void:
		var now := MissionData.find(editor.data, "cutscenes", current)
		if now.is_empty():
			return
		editor.edit("Cutscene music", func() -> void: now["music"] = path)
		_rebuild_later(), "MUSIC", 52.0)   # schmale Beschriftung: die Tafel ist 262 px breit, der Dateiname braucht Platz
	Form.note(_box, "Plays instead of the game music while the cutscene runs (▶ PREVIEW plays it too).")
	# Wer spielt die Sequenz ab? Ohne Regel sieht der Spieler sie nie – das muss man hier sehen, nicht erst im Test
	var played := ""
	if ui.script_panel != null:
		played = String(ui.script_panel.played_by(current))
		if played != "":
			Form.note(_box, "PLAYED BY: " + played, EditorTheme.COL_CIVILIAN)
		else:
			Form.note(_box, "NOT PLAYED YET", EditorTheme.COL_NEUTRAL)
			Form.button(_box, "PLAY AT MISSION START", func() -> void:
				ui.script_panel.play_at_start(current)
				_rebuild_later(), "Adds a rule: MISSION STARTS → PLAY CUTSCENE")
	Form.note(_box, "Move the camera like in the game (WASD, Q/E, wheel, right-drag), then:", EditorTheme.COL_TEXT)
	Form.button(_box, "● + SHOT FROM VIEW (C)", func() -> void: editor.add_shot_from_view(current),
		"Record what the camera sees now as the next shot")
	Form.button(_box, "▶ PREVIEW CUTSCENE", func() -> void: editor.preview_cutscene(current),
		"Play it like in the game – ESC or click stops")
	Form.heading(_box, "SHOTS (%d)" % shots.size())
	if shots.is_empty():
		Form.note(_box, "No shots yet – fly to the first view and press C.")
	var normal := EditorTheme.box(Color(0.08, 0.07, 0.2, 0.95), Color(0.3, 0.34, 0.8, 0.5), 6, 1, 4.0)
	var marked := EditorTheme.box(Color(0.16, 0.2, 0.52, 0.95), EditorTheme.COL_CYAN, 6, 2, 4.0)
	var rows: Array = []   # [PanelContainer, Button, markiert?] je Einstellung
	for s in shots.size():
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", normal)
		_box.add_child(panel)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		panel.add_child(v)
		var title := Button.new()
		title.focus_mode = Control.FOCUS_NONE
		title.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# 13 px: „#1  <18 Zeichen> · 3.8 s“ passt so ganz in die Zeile – abgeschnitten fehlte gerade die Dauer
		title.add_theme_font_size_override("font_size", 13)
		Form.flat_style(title)
		title.pressed.connect(func() -> void:
			editor.select({"type": "shot", "id": current, "index": s}, false)
			if ui.current_tab() != 2:
				ui.show_inspector())
		v.add_child(title)
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 4)
		v.add_child(bar)
		# Index prüfen: Wird eine Einstellung anderswo gelöscht (DEL, Formular, MISSION-Reiter), baut erst der Ticker
		# die Zeilen neu – bis dahin zeigte die letzte Zeile hinter das Ende der Liste
		Form.button(bar, "VIEW", func() -> void:
			if s < shots.size():
				editor.view_shot(shots[s]), "Look through this shot")
		Form.button(bar, "RE-RECORD", func() -> void:
			if s < shots.size():
				editor.set_shot_from_view(shots[s]), "Replace this shot with the current view")
		var x := Form.button(bar, "✕", func() -> void: _delete_shot(current, shots, s), "Delete this shot")
		x.set_meta("keep", true)
		x.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
		rows.append([panel, title, false])
	# Auswahl (auch per Klick auf die Marker in der Stadt) und Bildtexte aus dem Formular rechts live nachführen;
	# kommen oder gehen Einstellungen oder ändert sich die abspielende Regel, wird die Tafel neu gebaut
	var shown_count := shots.size()
	var shown_played := played
	var stale := [false]
	_live(func() -> void:
		if stale[0]:
			return
		var now := MissionData.find(editor.data, "cutscenes", current)
		if now.is_empty() or (now["shots"] as Array).size() != shown_count or \
				(ui.script_panel != null and String(ui.script_panel.played_by(current)) != shown_played):
			stale[0] = true   # nur EIN Neubau, auch wenn der Ticker bis dahin noch einmal schlägt
			_rebuild_later()
			return
		var sel: Dictionary = editor.selection
		var sel_index := int(sel.get("index", -1)) if String(sel.get("type", "")) == "shot" and \
			String(sel.get("id", "")) == current else -1
		var list: Array = now["shots"]
		for i in rows.size():
			var row: Array = rows[i]
			var text := _shot_text(i, list[i])
			var button: Button = row[1]
			if button.text != text:
				button.text = text
				var caption := String((list[i] as Dictionary).get("text", "")).strip_edges()
				button.tooltip_text = caption if caption != "" else "Shot %d has no caption" % (i + 1)
			# Stil nur bei Wechsel setzen: jede Überschreibung löst ein neues Layout der Tafel aus
			if bool(row[2]) != (i == sel_index):
				row[2] = i == sel_index
				(row[0] as PanelContainer).add_theme_stylebox_override("panel", marked if i == sel_index else normal))


## „#1  Sector 0-0. EuroCo… · 3.8 s“: Anfang des Bildtexts und Dauer (Flug + Halten) – so sind Einstellungen
## unterscheidbar, ohne jede anzusehen
static func _shot_text(index: int, shot: Dictionary) -> String:
	var caption := String(shot.get("text", "")).strip_edges().replace("\n", " ")
	if caption == "":
		caption = "(no caption)"
	elif caption.length() > 18:
		caption = caption.left(17).strip_edges() + "…"
	var seconds := float(shot.get("move", 0.0)) + float(shot.get("hold", 0.0))
	return "#%d  %s · %.1f s" % [index + 1, caption, seconds]


func _delete_shot(scene_id: String, shots: Array, index: int) -> void:
	if index < 0 or index >= shots.size():
		return
	editor.edit("Delete shot", func() -> void: shots.remove_at(index))
	# Die Auswahl zeigt über den Index auf eine Einstellung: nach dem Löschen nachziehen, sonst wäre plötzlich die
	# nächste Einstellung gewählt
	var sel: Dictionary = editor.selection
	if String(sel.get("type", "")) == "shot" and String(sel.get("id", "")) == scene_id:
		var at := int(sel.get("index", -1))
		if at == index:
			editor.select({})
		elif at > index:
			editor.select({"type": "shot", "id": scene_id, "index": at - 1}, false)
	ui.toast("SHOT %d DELETED – CTRL+Z UNDOES" % (index + 1))
	_rebuild_later()


# ==============================================================================
#  STADT
# ==============================================================================

func _city_brush(brush: Dictionary) -> void:
	if editor.city_live != null:
		_freeform_city_brush(brush)
		return
	Form.heading(_box, "CITY")
	# Geplante Änderungen (Blöcke, Viertel, Straßen, Gelände) sieht man erst nach dem Neubau – die Karte sagt es,
	# sobald etwas wartet (auch direkt nach dem Malen eines Viertels, ohne dass die Tafel neu gebaut wird)
	var card := Form.card(_box, EditorTheme.COL_NEUTRAL)
	var head := Label.new()
	head.text = "NOT BUILT YET"
	head.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	head.add_theme_font_size_override("font_size", 15)
	card.add_child(head)
	Form.note(card, "Your city changes are planned – the 3D view still shows the old city.", EditorTheme.COL_TEXT)
	var rebuild := Form.button(card, "⟳ REBUILD CITY (F6)", func() -> void: editor.rebuild_city(),
		"Build the city with your changes (takes a few seconds) – UNDO keeps working")
	rebuild.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
	var holder := card.get_parent() as Control
	# auch geplanter Untergrund (CITY › UNDERGROUND / BRIDGES schreiben nur Daten, gebaut wird mit F6)
	_live(func() -> void: holder.visible = editor.city_changed() or _ug_pending())
	# STADTGRÖSSE (Nutzer 2026-10-13: „Mach die Free-Roam-Map etwas kleiner. Es ruckelt auf meiner Kiste.“) – ein Klick baut neu
	Form.note(_box, "CITY SIZE – smaller cities run faster", EditorTheme.COL_TEXT)
	var sizes := _grid(4)
	var current := CitySize.blocks_of(editor.data)
	for n: int in CitySize.SIZES:
		var blocks := n
		var tip := "%d x %d blocks. Landmarks move inward – people, zones and objects on them move along. Rebuilds the city." % [
			blocks, blocks]
		_toggle(sizes, "%d×%d" % [blocks, blocks], current == blocks, func() -> void:
			editor.set_city_size(blocks)
			_rebuild_later(), tip)
	var modes := _grid(2)
	var mode := String(brush.get("city_mode", "building"))
	for m: Array in [["building", "BUILDINGS"], ["district", "DISTRICTS"], ["streets", "STREETS"], ["terrain", "TERRAIN"],
			["paint", "GRASS/WATER"], ["underground", "UNDERGROUND (U)"], ["bridges", "BRIDGES (Y)"]]:
		var key := String(m[0])
		_toggle(modes, String(m[1]), mode == key, func() -> void:
			brush["city_mode"] = key
			editor.city_mode_changed()
			ui.refresh_tool())
	Form.separator(_box)
	match mode:
		"building":
			_buildings_brush(brush)
		"district":
			_districts_brush(brush)
		"streets":
			_streets_brush()
		"terrain":
			_terrain_brush(brush)
		"paint":
			_paint_brush(brush)
		"underground", "bridges":
			_underground_brush(mode)


## CITY auf einer FREIEN KARTE (leeres Gelände): Straßen zeichnen, Häuser setzen, Gelände, Gras/Wasser – alles live,
## deshalb keine „NOT BUILT YET“-Karte und kein REBUILD. Die Modi ROADS und HOUSES bauen ihre Tafel selbst
## (editor_roads.gd / editor_houses.gd build_panel), mit denselben Bausteinen wie hier.
func _freeform_city_brush(brush: Dictionary) -> void:
	_done_bar("")
	Form.heading(_box, "CITY – YOUR OWN MAP")
	var mode := String(brush.get("city_mode", "roads"))
	if not (mode in ["roads", "houses", "districts", "terrain", "paint", "underground", "bridges"]):
		mode = "roads"
		brush["city_mode"] = mode
	var modes := _grid(2)
	for m: Array in [["roads", "ROADS (K)", "Draw streets – curves, any angle, crossings"],
			["houses", "HOUSES (H)", "Place houses along your streets"],
			["districts", "DISTRICTS", "Paint districts – each has its own look: rust, soot, moss, graffiti, laundry lines …"],
			["terrain", "TERRAIN", "Hills and valleys – streets and houses follow"],
			["paint", "GRASS/WATER", "Paint lawns and shallow water"],
			["underground", "UNDERGROUND (U)", "Basements, street entrances, tunnels – and sealed doors"],
			["bridges", "BRIDGES (Y)", "Sky bridges between two houses, from floor 2 up"]]:
		var key := String(m[0])
		_toggle(modes, String(m[1]), mode == key, func() -> void:
			brush["city_mode"] = key
			editor.city_mode_changed()
			ui.refresh_tool(), String(m[2]))
	Form.separator(_box)
	match mode:
		"roads":
			if editor._roads != null:
				editor._roads.build_panel(_box)
		"houses":
			if editor._houses != null:
				editor._houses.build_panel(_box)
		"districts":
			if editor._districts != null:
				editor._districts.build_panel(_box)
		"terrain":
			_terrain_brush(brush)
		"paint":
			_paint_brush(brush)
		"underground", "bridges":
			_underground_brush(mode)


## CITY › UNDERGROUND / BRIDGES (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4) – auf BEIDEN Kartenarten; die
## Werkzeuge (editor_underground.gd / editor_bridges.gd) bauen ihre Tafel selbst
func _underground_brush(mode: String) -> void:
	var t := _city_mode_tool(mode)
	if t == null or not t.has_method("build_panel"):
		Form.note(_box, "This tool is not available here.", EditorTheme.COL_NEUTRAL)
		return
	t.call("build_panel", _box)


## Werkzeug zu einem Stadtmodus UNDERGROUND / BRIDGES (null, wenn der Editor es nicht hat)
func _city_mode_tool(mode: String) -> Object:
	var getter := "underground_tool" if mode == "underground" else "bridges_tool"
	if editor.has_method(getter):
		var found: Variant = editor.call(getter)
		if found is Object:
			return found
	var held: Variant = editor.get("_underground" if mode == "underground" else "_bridges")
	return held if held is Object else null


## Rasterstadt: Untergrund geplant, aber noch nicht gebaut (die NOT-BUILT-YET-Karte zeigt es)
func _ug_pending() -> bool:
	var t := _city_mode_tool("underground")
	return t != null and t.has_method("not_built") and bool(t.call("not_built"))


func _buildings_brush(brush: Dictionary) -> void:
	Form.note(_box, "Pick what to build, then click blocks. Right-click resets a block.", EditorTheme.COL_TEXT)
	var arche := String(brush.get("arche", "solitaer"))
	# Erster Eintrag nur zum Ansehen: vorher ersetzte jeder Klick den Block durch ein 72-m-Hochhaus
	var items: Array = [["__pick", "— JUST SELECT A BLOCK —"]] + Inspector.ARCHETYPE_ITEMS
	Form.option(Form.stacked(_box, "BUILDING"), items, arche, func(v: Variant) -> void:
		var value := String(v)
		brush["arche"] = value
		# AUTO würfelt die Höhe selbst: die 72 m vom Hochhaus dürfen nicht stehen bleiben
		if value == "" or value == "__pick":
			brush["height"] = 0.0
		elif value in ["solitaer", "tuerme"] and float(brush.get("height", 0.0)) <= 0.0:
			brush["height"] = 72.0
		_rebuild_later())
	if arche == "__pick":
		Form.note(_box, "Click a block to see it in the form on the right – nothing changes.")
		return
	if arche == "solitaer":
		var types: Array = [["", "AUTO"]]
		for key: String in BuildingTypes.BIG:
			types.append([key, String(BuildingTypes.BIG[key].get("name", key))])
		Form.option(Form.stacked(_box, "TYPE"), types, brush.get("big_type", "turm"),
			func(v: Variant) -> void: brush["big_type"] = v)
	if arche in ["solitaer", "tuerme", ""]:
		var height := float(brush.get("height", 72.0))
		var floors := Form.note(_box, "", EditorTheme.COL_TEXT)
		var warn := Form.note(_box, "Above 72 m the upper part is solid – only %d floors can be entered." % Config.MAX_FLOORS,
			EditorTheme.COL_NEUTRAL)
		var show := func(h: float) -> void:
			floors.visible = h > 0.0
			floors.text = "%d m ≈ %d floors · every floor and the roof walkable" % [roundi(h),
				clampi(int(h / Config.FLOOR_HEIGHT), 1, Config.MAX_FLOORS)]
			warn.visible = h > float(Config.MAX_FLOORS) * Config.FLOOR_HEIGHT
		var row := Form.row(_box, "HEIGHT", "0 = random height · TWIN TOWERS and AUTO vary around it")
		_box.move_child(row, floors.get_index())
		Form.spin(row, height, 0.0, 150.0, 3.0, func(v: float) -> void:
			brush["height"] = v
			show.call(v), " m")
		var zero := Form.note(_box, "0 = random")
		_box.move_child(zero, floors.get_index())
		show.call(height)
	Form.note(_box, "Blue ghost = planned · REBUILD CITY (F6) builds it.", EditorTheme.COL_CITY)


func _districts_brush(brush: Dictionary) -> void:
	Form.note(_box, "Click or drag over blocks to paint them. Right-click resets a block to its natural district. " +
		"Colours show the plan – REBUILD CITY (F6) builds it.", EditorTheme.COL_TEXT)
	var current := String(brush.get("district", "zentrum"))
	for key: String in Districts.DISTRICTS:
		var info: Dictionary = Districts.info(key)
		var color: Color = info.get("map_color", Color(0.3, 0.3, 0.4))
		var k := key
		var b := _toggle(_box, String(info.get("name", key)), current == key, func() -> void:
			brush["district"] = k
			ui.refresh_tool())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# Farbfeld wie auf der Stadtkarte (dort dunkler gemischt) – so findet man das Viertel auf der Karte wieder
		b.icon = _swatch(color.darkened(0.45))
		b.add_theme_color_override("font_color", color.lightened(0.35))
	Form.note(_box, "A district sets facades, neon colours, street light colour, building heights and types, and who walks there.")


func _streets_brush() -> void:
	Form.note(_box, "Click a street to close it, click a red one to reopen · REBUILD CITY (F6)", EditorTheme.COL_TEXT)
	Form.note(_box, "A closed street becomes a pedestrian zone: the blocks on both sides join, cars turn at dead ends. " +
		"Close all four streets of a crossing and the crossing disappears too.")
	var streets: Dictionary = editor.data["city"]["streets"]
	var closed: Array = streets.get("removed", [])
	Form.note(_box, Inspector.plural(closed.size(), "street") + " closed.", EditorTheme.COL_TEXT)
	if not closed.is_empty():
		Form.button(_box, "REOPEN ALL STREETS", func() -> void:
			editor.edit("Reopen streets", func() -> void: (editor.data["city"]["streets"] as Dictionary).erase("removed"))
			ui.toast("ALL STREETS REOPENED – REBUILD CITY (F6) TO SEE IT")
			_rebuild_later())


func _terrain_brush(brush: Dictionary) -> void:
	Form.note(_box, "Hold the left mouse button and paint hills and valleys. Streets climb with the ground, " +
		"buildings stand on plinths.", EditorTheme.COL_TEXT)
	Form.note(_box, "CTRL + WHEEL = brush size · SHIFT = lower / erase")
	var grid := _grid(2)
	var mode := String(brush.get("terrain_mode", "raise"))
	for m: Array in TERRAIN_MODES:
		var key := String(m[0])
		_toggle(grid, String(m[1]), mode == key, func() -> void:
			brush["terrain_mode"] = key
			ui.refresh_tool(), String(m[2]))
	Form.spin(Form.row(_box, "SIZE", "Brush radius · CTRL + WHEEL changes it"), float(brush.get("terrain_radius", 20.0)),
		6.0, 200.0, 1.0, func(v: float) -> void: brush["terrain_radius"] = v, " m")
	Form.spin(Form.row(_box, "SPEED", "How fast the ground moves while you hold the mouse"),
		float(brush.get("terrain_strength", 4.0)), 0.2, 20.0, 0.2,
		func(v: float) -> void: brush["terrain_strength"] = v, " m/s")
	Form.note(_box, "how fast the ground moves while you hold the mouse")
	var span_note := Form.note(_box, "", EditorTheme.COL_TEXT)
	var flatten := Form.button(_box, "FLATTEN WHOLE CITY", func() -> void:
		ui.confirm("FLATTEN TERRAIN", "Set the whole city back to street level?", "FLATTEN",
			func() -> void: editor.reset_terrain()), "Set every hill and valley back to street level")
	# height_range() läuft in GDScript über 28 000 Höhen (~2 ms): selten nachführen und nie mitten im Pinselstrich
	var wait := [0.0, true]   # [Schläge bis zur nächsten Messung, erste Messung steht noch aus]
	var update := func() -> void:
		wait[0] -= 1.0
		if not wait[1] and (wait[0] > 0.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			return
		wait[1] = false
		wait[0] = 4.0   # Ticker läuft ~4x je Sekunde: einmal je Sekunde messen
		var span: Vector2 = editor.terrain_edit.height_range() if editor.terrain_edit != null else Vector2.ZERO
		span_note.text = "Lowest %.1f m · highest %.1f m" % [span.x, span.y]
		flatten.disabled = span == Vector2.ZERO
	_live(update)
	Form.note(_box, "Red hatching = steeper than %d°: buildings get steep ramps at their doors there. " % roundi(Config.TERRAIN_HATCH_SLOPE_DEG) +
		"Solid red = steeper than %d°: nobody can walk it." % roundi(Config.WALK_MAX_SLOPE_DEG), Color(1.0, 0.45, 0.4))
	if editor.city_live != null:
		Form.note(_box, "Let go of the mouse – streets, sidewalks and houses in the painted area follow the new ground at once.",
			EditorTheme.COL_CITY)
	else:
		Form.note(_box, "Landmarks keep a level base automatically. REBUILD CITY (F6) builds the city on the new ground.",
			EditorTheme.COL_CITY)


## GRAS & WASSER: Pinsel wie beim Gelände, nur mit Sorte statt Höhe (surface_paint.gd) – wirkt sofort
func _paint_brush(brush: Dictionary) -> void:
	Form.note(_box, "Hold the left mouse button and paint lawns and water. Water is shallow – people wade through it. " +
		"Nothing grows under buildings. Shows at once.", EditorTheme.COL_TEXT)
	Form.note(_box, "CTRL + WHEEL = brush size · SHIFT = lower / erase")
	var grid := _grid(2)
	var kind := String(brush.get("paint_kind", "grass"))
	for m: Array in [["grass", "GRASS", "Paint lawn"], ["water", "WATER", "Paint shallow water"],
			["erase", "ERASE", "Remove grass and water"]]:
		var key := String(m[0])
		_toggle(grid, String(m[1]), kind == key, func() -> void:
			brush["paint_kind"] = key
			ui.refresh_tool(), String(m[2]))
	Form.spin(Form.row(_box, "SIZE", "Brush radius · CTRL + WHEEL changes it"), float(brush.get("paint_radius", 6.0)),
		1.0, 60.0, 0.5, func(v: float) -> void: brush["paint_radius"] = v, " m")
	var area := Form.note(_box, "", EditorTheme.COL_TEXT)
	var clear := Form.button(_box, "CLEAR ALL GRASS & WATER", func() -> void:
		ui.confirm("CLEAR", "Remove all painted grass and water?", "CLEAR", func() -> void: editor.clear_paint()),
		"Remove every painted lawn and pool")
	# PackedByteArray.count läuft in C++: billig genug für jeden Ticker-Schlag
	_live(func() -> void:
		var grass := SurfacePaint.area_of(SurfacePaint.GRASS)
		var water := SurfacePaint.area_of(SurfacePaint.WATER)
		var text := "Grass %d m² · water %d m²" % [roundi(grass), roundi(water)]
		if area.text != text:
			area.text = text
		clear.disabled = grass + water <= 0.0)


## 14-px-Farbfeld mit hellem Rand (auf den dunklen Knöpfen sonst kaum sichtbar), einmal je Farbe erzeugt
func _swatch(color: Color) -> ImageTexture:
	var key := color.to_html()
	if _swatches.has(key):
		return _swatches[key]
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(color.lightened(0.45))
	img.fill_rect(Rect2i(1, 1, 12, 12), color)
	var tex := ImageTexture.create_from_image(img)
	_swatches[key] = tex
	return tex


# ==============================================================================
#  MÖBEL & LAMPEN (Werkzeug „props“)
# ==============================================================================

func _props_brush(brush: Dictionary) -> void:
	_done_bar(REMOVE_LINE)
	Form.heading(_box, "FURNITURE & LIGHTS")
	var erase := bool(brush.get("prop_erase", false))
	var modes := _grid(2)
	for m: Array in [[false, "ADD", "Click to place the chosen piece"], [true, "REMOVE", "Click a piece to remove it"]]:
		var value := bool(m[0])
		_toggle(modes, String(m[1]), erase == value, func() -> void:
			brush["prop_erase"] = value
			ui.refresh_tool(), String(m[2]))
	if erase:
		Form.note(_box, "Click a street light, bench, crate, barrel, planter, ad column or vending machine to remove it " +
			"from the mission. The red ring shows what goes.", EditorTheme.COL_TEXT)
		return
	var current := String(brush.get("prop", "street_light"))
	var grid := _grid(2)
	for kind: String in CityEdits.PROP_ORDER:
		var k := kind
		var name := String(CityEdits.PROP_KINDS[kind]["name"])
		_wrap(_toggle(grid, name, current == kind, func() -> void:
			brush["prop"] = k
			ui.refresh_tool(), name))
	Form.note(_box, "LEFT-CLICK = add · RIGHT-CLICK = remove · R turns the next piece", EditorTheme.COL_TEXT)


# ==============================================================================
#  ORIGINAL-OBJEKTE (Werkzeug „assets“)
# ==============================================================================

func _assets_brush(brush: Dictionary) -> void:
	_done_bar(REMOVE_LINE)
	Form.heading(_box, "ORIGINAL GAME OBJECTS")
	if not editor.assets_available():
		Form.note(_box, "The object library is missing (assets/swars_objects).", EditorTheme.COL_NEUTRAL)
		return
	_asset_chosen = Label.new()
	_asset_chosen.clip_text = true
	_asset_chosen.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_asset_chosen.mouse_filter = Control.MOUSE_FILTER_PASS
	_asset_chosen.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	_asset_chosen.add_theme_font_size_override("font_size", 12)
	_box.add_child(_asset_chosen)
	_asset_search = LineEdit.new()
	_asset_search.placeholder_text = "search: statue, tower, bridge …"
	_asset_search.text = String(brush.get("asset_query", ""))
	_asset_search.clear_button_enabled = true
	_asset_search.tooltip_text = "English or German words · ENTER gives the keys back to the camera"
	_asset_search.text_changed.connect(func(v: String) -> void:
		brush["asset_query"] = v
		brush["asset_page"] = 0
		_fill_assets(true))
	# Nach ENTER gehören WASD, R und die Werkzeugtasten wieder der Stadt, nicht dem Suchfeld
	_asset_search.text_submitted.connect(func(_v: String) -> void: _asset_search.release_focus())
	_box.add_child(_asset_search)
	_asset_cats = OptionButton.new()
	_asset_cats.focus_mode = Control.FOCUS_NONE
	_asset_cats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_asset_cats.fit_to_longest_item = false
	_asset_cats.clip_text = true
	_asset_cats.item_selected.connect(func(index: int) -> void:
		brush["asset_category"] = String(_asset_cats.get_item_metadata(index))
		brush["asset_page"] = 0
		_asset_cats.tooltip_text = _asset_cats.get_item_text(index)
		_fill_assets(false))
	_box.add_child(_asset_cats)
	_asset_pager()
	_asset_count = Label.new()
	_asset_count.add_theme_font_size_override("font_size", 11)
	_asset_count.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	_box.add_child(_asset_count)
	if _tile_theme == null:
		_tile_theme = _theme_with_margins(3.0, 3.0)
	_asset_grid = GridContainer.new()
	_asset_grid.columns = 2
	_asset_grid.theme = _tile_theme
	_asset_grid.add_theme_constant_override("h_separation", 4)
	_asset_grid.add_theme_constant_override("v_separation", 6)
	_box.add_child(_asset_grid)
	_asset_pager()
	_fill_assets(true)


func _asset_pager() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_box.add_child(row)
	var prev := Form.button(row, "◀", func() -> void: _turn_page(-1, row), "Previous page")
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 12)
	row.add_child(label)
	var next := Form.button(row, "▶", func() -> void: _turn_page(1, row), "Next page")
	_asset_pagers.append({"row": row, "prev": prev, "label": label, "next": next})


func _turn_page(delta: int, from_row: Control) -> void:
	var brush: Dictionary = editor.brush
	brush["asset_page"] = maxi(int(brush.get("asset_page", 0)) + delta, 0)
	_fill_assets(false)
	# Blättern mit dem unteren Pfeil: an den Anfang der neuen Seite springen, nicht an ihrem Ende stehen bleiben
	if not _asset_pagers.is_empty() and from_row != _asset_pagers[0]["row"]:
		var scroll := _scroll_of(_box)
		if scroll != null:
			var top_row: Control = _asset_pagers[0]["row"]
			scroll.set_deferred("scroll_vertical", int(top_row.position.y))


static func _scroll_of(node: Node) -> ScrollContainer:
	var p := node.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


## Anzeigename ohne die Größe am Ende: „Statue: figure holding a red ball, with rays (4x1x6 m)“ → ohne „(4x1x6 m)“
func _asset_name(info: Dictionary) -> String:
	var name := String(info.get("name_en", info.get("id", "")))
	return _size_suffix.sub(name, "").strip_edges()


func _fill_assets(refill_categories: bool) -> void:
	if _asset_grid == null or not is_instance_valid(_asset_grid):
		return
	Inspector.clear(_asset_grid)
	var brush: Dictionary = editor.brush
	# Suche einmal, Kategorien zählen die Treffer VOR dem Kategorienfilter („ALL CATEGORIES (27)“ bei „statue“)
	var hits: Array = editor.search_assets(String(brush.get("asset_query", "")), 100000)
	if refill_categories:
		_fill_categories(hits)
	var cat := String(brush.get("asset_category", ""))
	var found: Array = hits
	if cat != "":
		found = hits.filter(func(info: Variant) -> bool: return info is Dictionary and String(info.get("category", "")) == cat)
	# Erster Treffer wird nur gewählt, wenn noch nichts gewählt ist – eine bestehende Wahl bleibt
	if String(brush.get("asset", "")) == "" and not found.is_empty():
		brush["asset"] = String((found[0] as Dictionary).get("id", ""))
	var pages := maxi(int(ceil(float(found.size()) / ASSET_PAGE)), 1)
	var page := clampi(int(brush.get("asset_page", 0)), 0, pages - 1)
	brush["asset_page"] = page
	for pager: Dictionary in _asset_pagers:
		(pager["label"] as Label).text = "PAGE %d / %d" % [page + 1, pages]
		(pager["prev"] as Button).disabled = page <= 0
		(pager["next"] as Button).disabled = page >= pages - 1
	if _asset_pagers.size() > 1:
		(_asset_pagers[1]["row"] as Control).visible = pages > 1
	if _asset_count != null and is_instance_valid(_asset_count):
		_asset_count.text = Inspector.plural(found.size(), "object")
	if _thumbs.size() >= THUMB_CACHE:
		_thumbs.clear()
	var chosen := String(brush.get("asset", ""))
	for k in range(page * ASSET_PAGE, mini((page + 1) * ASSET_PAGE, found.size())):
		var info: Dictionary = found[k]
		var id := String(info.get("id", ""))
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		_asset_grid.add_child(cell)
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = chosen == id
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(ASSET_TILE, ASSET_TILE)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.clip_text = true
		b.icon = _thumb(id)
		b.set_meta("asset_id", id)
		var size: Array = info.get("size", [0.0, 0.0, 0.0])
		var name := _asset_name(info)
		var about := String(info.get("description_en", "")).strip_edges()
		b.tooltip_text = "%s%s\n%.1f × %.1f × %.1f m" % [name, ("\n" + about) if about != "" else "",
			float(size[0]), float(size[1]), float(size[2])]
		b.pressed.connect(func() -> void:
			editor.brush["asset"] = id
			_mark_assets())
		cell.add_child(b)
		var label := Label.new()
		label.text = name
		label.custom_minimum_size = Vector2(ASSET_TILE, 0.0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.max_lines_visible = 2
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size", 11)
		cell.add_child(label)
	if found.is_empty():
		Form.note(_asset_grid, "Nothing found.")
	_mark_assets()


## Gedrückt-Zustand und CHOSEN-Zeile nachführen, ohne die Seite neu zu laden
func _mark_assets() -> void:
	var chosen := String(editor.brush.get("asset", ""))
	if _asset_grid != null and is_instance_valid(_asset_grid):
		for cell in _asset_grid.get_children():
			for child in cell.get_children():
				if child is Button and child.has_meta("asset_id"):
					(child as Button).set_pressed_no_signal(String(child.get_meta("asset_id")) == chosen)
	if _asset_chosen != null and is_instance_valid(_asset_chosen):
		if chosen == "":
			_asset_chosen.text = "PICK AN OBJECT IN THE LIST"
			_asset_chosen.tooltip_text = ""
			_asset_chosen.add_theme_color_override("font_color", EditorTheme.COL_NEUTRAL)
		else:
			var name := _asset_name(editor.asset_info(chosen))
			_asset_chosen.text = "CHOSEN: " + name.to_upper()
			_asset_chosen.tooltip_text = name
			_asset_chosen.add_theme_color_override("font_color", EditorTheme.COL_CYAN)


func _fill_categories(hits: Array) -> void:
	if _asset_cats == null or not is_instance_valid(_asset_cats):
		return
	var counts := {}
	for info: Variant in hits:
		if info is Dictionary:
			var c := String((info as Dictionary).get("category", ""))
			counts[c] = int(counts.get(c, 0)) + 1
	var current := String(editor.brush.get("asset_category", ""))
	if current != "" and not counts.has(current):
		counts[current] = 0   # gewählte Kategorie bleibt in der Liste, auch wenn die Suche dort nichts findet
	var keys: Array = counts.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(counts[a]) > int(counts[b]))
	_asset_cats.clear()
	_asset_cats.add_item("ALL CATEGORIES (%d)" % hits.size())
	_asset_cats.set_item_metadata(0, "")
	var selected := 0
	for cat: Variant in keys:
		var key := String(cat)
		_asset_cats.add_item("%s (%d)" % [String(ASSET_CATEGORIES.get(key, key.to_upper())), int(counts[cat])])
		_asset_cats.set_item_metadata(_asset_cats.item_count - 1, key)
		if key == current:
			selected = _asset_cats.item_count - 1
	_asset_cats.select(selected)
	_asset_cats.tooltip_text = _asset_cats.get_item_text(selected)


## Vorschaubild aufgehellt: die Bilder der Asset-Pipeline sind dunkle Modelle auf fast schwarzem Grund – auf den
## Indigo-Knöpfen war kaum zu erkennen, ob es eine Statue oder eine Laterne ist. Einmal je Bild, dann aus dem Vorrat.
func _thumb(id: String) -> Texture2D:
	if _thumbs.has(id):
		return _thumbs[id]
	var tex: Texture2D = editor.asset_thumbnail(id)
	var out: Texture2D = tex
	if tex != null:
		var src := tex.get_image()
		if src != null and not src.is_empty():
			# Kopie: je nach Renderer liefert get_image() das Bild, das die Textur selbst hält – aufhellen darf nur
			# unsere Fassung, nicht die im Vorrat von swars_objects.gd
			var img := src.duplicate() as Image
			if img.is_compressed():
				img.decompress()
			# Kontrast bleibt 1.0: adjust_bcs dreht den Kontrast um 0,5 – bei diesen fast schwarzen Bildern machte
			# Kontrast > 1 (der Vorschlag 1.35/1.15/1.1) das Bild DUNKLER (gemessen swo_0017: Helligkeit 0,120 → 0,111).
			# 1.7/1.0/1.15 hebt es auf ~0,21: Modell klar erkennbar, Grund wird ein Indigo passend zu den Knöpfen.
			img.adjust_bcs(1.7, 1.0, 1.15)
			out = ImageTexture.create_from_image(img)
	_thumbs[id] = out
	return out


# ==============================================================================
#  TICKER
# ==============================================================================

## Kleiner Knoten in der Werkzeugtafel, der Anzeigen nachführt. Verschwindet mit dem nächsten build() (clear).
class Ticker extends Node:
	const EVERY := 0.25
	var calls: Array[Callable] = []
	var _wait := 0.0

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait > 0.0:
			return
		_wait = EVERY
		for c: Callable in calls.duplicate():
			if c.is_valid():
				c.call()
