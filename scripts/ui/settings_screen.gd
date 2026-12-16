extends Control
## settings_screen.gd – SEITE SETTINGS IM HAUPTMENÜ (Nutzerwunsch 2026-10-05: „die Grafikeinstellungen aus dem Panel im
## Spiel (F10) – das will ich jetzt alles im Menü“). Eine Holo-Seite wie Briefing und Waffenkammer: oben Kopf mit den
## Voreinstellungen LOW · MEDIUM · HIGH · ULTRA (CUSTOM, sobald etwas davon abweicht), darunter je Gruppe ein Reiter
## (DISPLAY, IMAGE, LIGHT, FACADE, AIR, FIRE, GORE, PHYSICS, HUD), links die Regler der Gruppe, rechts die Akte des gewählten Reglers
## (Wirkung, Vorgabe, aktueller Wert, Leistungskosten), unten BACK und RESET TO DEFAULTS.
##
## ALLES KOMMT AUS DEM SCHEMA (render/graphics_settings.gd) – dieselbe Liste, aus der das F10-Panel im Spiel baut.
## Änderungen werden sofort (entprellt) gespeichert und gelten, sobald die Stadt entsteht: Die Welt gibt es im Menü noch
## nicht, und diese Seite fasst sie nie an – sie setzt nur Werte. Einzige Ausnahme sind FULLSCREEN und VSYNC (Fenster,
## nicht Welt): die gelten sofort. FULLSCREEN ist gesperrt, solange das Spiel im Spiel-Reiter des Godot-Editors läuft.
##
## Die Seite lebt auf der Holo-Bühne des Menüs (holo_stage.show_page) und baut sich mit ihr gestaffelt auf. Ohne Bühne
## (Vorschau, Test) legt sie sich selbst einen dunklen Grund und das Holo-Theme unter.
##
## Bedienung: Maus; ↑/↓ wandern durch die Regler, ←/→ verstellen einen Schieber, Enter/Leertaste schaltet; Tab /
## Umschalt+Tab oder Bild↑/Bild↓ wechseln den Reiter; Esc geht zurück (Signal back – das Menü räumt die Seite ab).
##
## MENÜ-PRÜFUNG 2026-11-16 („Kein Ton in den Einstellungen“, „Nirgends eine Tastenübersicht“): hinter den Grafikgruppen zwei
## Reiter mehr. AUDIO = vier Lautstärken aus demselben Schema (Gruppe GraphicsSettings.AUDIO_GROUP, nicht in GROUPS – das
## F10-Panel bleibt Grafik); sie gelten SOFORT über scripts/audio/audio_buses.gd, auch hier im Menü. CONTROLS = reine
## Lese-Seite mit allen Tasten und Mausbefehlen des Spiels (CONTROL_LIST, Fundstellen im Kommentar darüber). RESET TO
## DEFAULTS setzt auch die Lautstärken zurück; die Voreinstellungen fassen sie nicht an.
##
## ÖFFENTLICH
##   signal back
##   func open_tab(group: String) -> void        Reiter wählen ("DISPLAY" … "HUD", "AUDIO", "CONTROLS"); die Seite merkt sich
##                                               den letzten

signal back

const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloList = preload("res://scripts/ui/holo/holo_list.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
## Bausteinkiste der Menüseiten (fit_list: Liste auf ganze Zeilen kürzen)
const Kit = preload("res://scripts/ui/campaign_screen.gd")

const MARGIN_X := 24.0
const MARGIN_TOP := 18.0          # ohne Bühnen-Uhr
const MARGIN_BOTTOM := 18.0
const CLOCK_GAP := 12.0           # Abstand unter der Uhr der Bühne
const GAP := 10.0
const DETAIL_WIDTH := 300.0
const ROW_H := 30.0
const LABEL_W := 236.0
const READOUT_W := 96.0
const CONFIRM_TIME := 3.0         # RESET TO DEFAULTS: so lange steht die Rückfrage
const SLIDER_TICK_DB := -6.0      # leises Tippen beim Schieben (HoloSounds drosselt auf einen Tick je 55 ms)

## Was die Voreinstellungen tun – in der Akte, solange ein Voreinstellungs-Knopf hervorgehoben ist
const PRESET_TEXT := {
	"low": "For weak graphics cards: half resolution, no anti-aliasing, no glow, no screen-space effects or global light, no volumetric fog or lamp shadows, small fire and ragdoll budgets.",
	"medium": "75 % resolution upscaled with FSR, light anti-aliasing, glow and contact shadows, volumetric fog, two lamp shadows, medium fire and ragdoll budgets. No reflections, neon bounce or global light.",
	"high": "The city as designed: full resolution, 4x anti-aliasing, reflections, neon bounce, global light, six lamp shadows, full fire and ragdoll budgets.",
	"ultra": "Everything on and more of it: 8x anti-aliasing, twelve lamp shadows, thirty full fires, twenty ragdolls. For strong graphics cards.",
}
const COST_COLORS := {"HIGH": Color(1.0, 0.45, 0.4), "MEDIUM": Color(1.0, 0.82, 0.3), "LOW": Color(0.22, 0.83, 0.5)}

## Reiter hinter den Grafikgruppen (Menü-Prüfung 2026-11-16, siehe Kopf)
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")
const AUDIO := "AUDIO"
const CONTROLS := "CONTROLS"
const CONTROLS_TITLE := "KEYS AND MOUSE  ·  READ ONLY"
const NOTE_GRAPHICS := "Changes are saved at once and take effect when the city is built. Fullscreen and VSync apply now."
const NOTE_AUDIO := "Changes are saved and heard at once – in the menu and in the game."
const NOTE_CONTROLS := "Keys cannot be rebound. This is how the game reads them."
## Alle Tasten und Mausbefehle des Spiels: [Gruppe, [[Eingabe, Aktion, Erklärung], …]]. NUR was der Code tut – Fundstellen:
## SQUAD   main.gd _unhandled_input (1–5), squad.select (Umschalt = dazu/weg), agent_panel._gui_input (Kachel), main.gd
##         _handle_move_click (Gehen/Doppelklick-Rennen nach Config.RUN_DOUBLE_CLICK_MS, Person = folgen, Auto = einsteigen,
##         Waffe = aufheben bzw. Strg = nur Munition, Leiche = packen/loslassen, Aufzug = Etagentafel), Taste F,
##         agent_panel._stance_input (Regler: ziehen/Rad, Rechtsklick = Mitte, Umschalt = alle Ausgewählten)
## COMBAT  main.gd Rechtsklick -> combat.set_trigger (Schuss/Dauerfeuer, zieht zuerst die Waffen; Werfen, Zünden, Bekehren,
##         Klonen, MD-9, Radar hacken), Stromkasten (power_orders.request_box), Ladung weapon_stats "charge" (Pulslaser, Mace),
##         main._input Tab / Strg+Tab, Strg+1…0 (_quick_weapon), agent_panel (Kachel links = Inventar, rechts = ziehen,
##         Medikit-Knopf), weapon_picker (Ziehen = sortieren, aus dem Fenster = ablegen)
## CAMERA  camera_rig._process (WASD/Pfeile), _turn_input (Q/E), main.gd Mausrad, Leertaste, _follow_target (gehalten),
##         minimap._gui_input
## INTERFACE mission_hud._unhandled_input (Esc), main.gd X, I, H (hq_window: H/Esc schließt), J (job_board: J/Esc),
##         F10, side_column (Balken), cutscene_player._input (Esc/Leertaste)
## SYSTEM  main.gd M, N, +/- (_adjust_brightness = IMAGE › EXPOSURE), screen_recorder (F12), mission_hud (F5 nur aus dem Editor)
const CONTROL_LIST := [
	["SQUAD", [
		["1 – 4", "Select agent", "Selects this agent alone. SHIFT + number adds him to the selection or takes him out."],
		["5", "Select all agents", "Selects the whole squad."],
		["CLICK AGENT TILE", "Select agent", "Same as the number keys. SHIFT + click adds or removes him."],
		["LEFT CLICK", "Walk", "Sends the selected agents to the spot at walking pace. One ring marks the target."],
		["DOUBLE CLICK", "Run", "A second click on the same spot within 0.8 seconds turns the walk into a run."],
		["CLICK PERSON", "Follow", "The selection stays on the person and follows at running pace."],
		["CLICK CAR", "Get in · drive", "Agents get into the car. With agents inside, a click on the ground drives there."],
		["CLICK WEAPON", "Pick up", "The nearest selected agent walks over and picks it up. CTRL + click takes only its ammo for a weapon of the same kind."],
		["CLICK BODY", "Grab · let go", "The nearest free agent drags the body along. Click it again to let go."],
		["CLICK LIFT  ·  F", "Choose floor", "Opens the floor panel when a selected agent stands at a lift."],
		["STANCE SLIDER", "Aggression", "In the agent tile: drag it or turn the mouse wheel over it, right-click sets it back to the middle. SHIFT changes all selected agents."],
	]],
	["COMBAT", [
		["RIGHT MOUSE", "Fire", "Selected agents fire at the cursor – hold for continuous fire. Holstered weapons are drawn first."],
		["HOLD RIGHT MOUSE", "Charge shot", "Pulse Laser and Electron Mace charge while held and fire on release. Longer charge, stronger shot."],
		["RIGHT CLICK PERSON", "Persuade · clone · dissolve", "With a Persuadertron, Clone Shield or MD-9 in the selection, its carrier walks over and uses it."],
		["RIGHT CLICK", "Detonate", "With a Remote Explosive armed, the next right-click sets it off."],
		["RIGHT CLICK", "Throw body", "An agent dragging a body throws it towards the cursor."],
		["RIGHT CLICK RADAR", "Hack", "An agent walks to a faction radar and hacks it."],
		["RIGHT CLICK POWER BOX", "Power off · repair", "An agent walks to the power box and switches it off, or repairs it."],
		["TAB", "Draw · holster", "Draws or holsters the weapons of all selected agents."],
		["CTRL + TAB", "Put weapon down", "Selected agents lay their weapon on the ground."],
		["CTRL + 1 … 0", "Quick weapon", "Draws weapon 1 to 10 from each selected agent's inventory."],
		["CLICK WEAPON TILE", "Inventory", "Opens the agent's inventory. Drag weapons to reorder them, or out of the window to drop them."],
		["RIGHT CLICK WEAPON TILE", "Draw · holster", "Draws or holsters this agent's weapon."],
		["MEDIKIT BUTTON", "Heal", "Uses one charge of the medikit at once."],
	]],
	["CAMERA", [
		["W A S D  ·  ARROWS", "Move camera", "Moves the camera over the city."],
		["Q  ·  E", "Rotate camera", "Turns the camera around its centre."],
		["MOUSE WHEEL", "Zoom", "Zooms in and out."],
		["SPACE", "Centre on selection", "Brings the selected agents back into view."],
		["HOLD 1 – 5", "Follow agent", "While the number (or the agent tile) is held, the camera stays on that agent – with 5 on the whole selection."],
		["CLICK MINIMAP", "Jump there", "Click or drag on the minimap to move the camera."],
	]],
	["INTERFACE", [
		["ESC", "Pause menu", "Pauses the mission and opens the pause menu."],
		["X", "X-ray view", "Switches the X-ray view on or off."],
		["I", "Vision cones", "Shows what scanned people around you can see."],
		["CLICK SIDE BARS", "View mode", "The bars at the left edge switch between normal, X-ray and vision cones."],
		["H", "HQ window", "Found and upgrade your own HQ. H or ESC closes it."],
		["J", "Job board", "Free Roam: accept, decline or abandon jobs. J or ESC closes it."],
		["F10", "Graphics panel", "Opens the graphics panel over the running game."],
		["ESC  ·  SPACE", "Skip cutscene", "Skips the running cutscene."],
	]],
	["SYSTEM", [
		["M", "Music on · off", "Pauses or resumes the music."],
		["N", "Next track", "Skips to the next music track."],
		["+  ·  -", "Brightness", "Raises or lowers the exposure – the same value as the EXPOSURE slider under IMAGE."],
		["F12", "Recording", "Starts or stops a video recording of the screen."],
		["F5", "Back to editor", "Only in test runs started from the mission editor."],
	]],
]
const KEY_W := 236.0

## Letzter Reiter über das Öffnen hinweg (eine Sitzung lang)
static var _last_group := "DISPLAY"


## Eine Zeile der Liste: Name, Regler, Wert. Hervorgehoben (Maus oder Tastaturfokus) mit Petrolfläche und Cyanrand wie
## ein Holo-Knopf; eine goldene Kante links markiert „weicht von der Vorgabe ab“.
class Row extends HBoxContainer:
	var key := ""
	var hot := false:
		set(value):
			hot = value
			queue_redraw()
	var focused := false:
		set(value):
			focused = value
			queue_redraw()
	var changed := false:
		set(value):
			changed = value
			queue_redraw()

	func _init(p_key: String) -> void:
		key = p_key
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(0.0, ROW_H)
		add_theme_constant_override("separation", 10)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if hot or focused:
			draw_rect(rect, Color(HoloStyle.COL_BUTTON_FILL, 0.5 if focused else 0.3))
			draw_rect(rect.grow(-0.5), Color(HoloStyle.COL_BUTTON_LINE, 0.7 if focused else 0.35), false, 1.0)
		if changed:
			draw_rect(Rect2(0.0, 3.0, 3.0, maxf(size.y - 6.0, 0.0)), HoloStyle.COL_GOLD)


var _group := ""
var _built := false
var _closing := false
var _tabs := {}                   # Gruppe -> HoloButton
var _tab_group := ButtonGroup.new()
var _preset_buttons := {}         # Voreinstellung -> HoloButton
var _preset_state: HoloLabel
var _changes: HoloLabel
var _list_box: HoloBox
var _group_title: HoloLabel
var _group_sub: HoloLabel
var _group_info: HoloLabel
var _list: HoloList
var _rows := {}                   # Schlüssel -> {"row": Row, "control": Control, "readout": Label}
var _detail_box: HoloBox
var _d_kicker: HoloLabel
var _d_name: HoloLabel
var _d_hint: HoloLabel
var _d_lines: Array[Label] = []   # je Zeile [Bezeichnung, Wert] im Wechsel
var _d_note: HoloLabel
var _detail_key := ""
var _reset: HoloButton
var _reset_armed := 0.0
var _control_rows: Array[Row] = []   # Zeilen des Reiters CONTROLS (fokussierbar: ↑/↓ rollen die Liste)


func _init() -> void:
	name = "SettingsScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if not _built:
		_build()
		_built = true
	set_process(false)


func _enter_tree() -> void:
	_closing = false


func _exit_tree() -> void:
	GraphicsSettings.flush()   # eine laufende Entprellung nicht verlieren (die Seite verschwindet mit dem Menü)


func open_tab(group: String) -> void:
	if not _all_groups().has(group):
		return
	if _built:
		_select_group(group, false)
	else:
		_last_group = group


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build() -> void:
	var stage := HoloStage.find(self)
	var top := MARGIN_TOP
	if stage == null:
		# Ohne Bühne: dunkler Grund (die Holo-Kästen sind durchscheinend) und das Holo-Theme für Schieber & Co.
		theme = HoloStyle.theme()
		var shade := ColorRect.new()
		shade.name = "Shade"
		shade.color = Color(0.02, 0.01, 0.05, 0.94)
		shade.mouse_filter = Control.MOUSE_FILTER_STOP
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(shade)
	else:
		var area: Variant = stage.call("clock_area") if stage.has_method("clock_area") else Rect2()
		var clock: Rect2 = area if area is Rect2 else Rect2()
		if clock.size.y > 0.0:
			top = maxf(top, clock.end.y + CLOCK_GAP)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(MARGIN_X))
	margin.add_theme_constant_override("margin_right", int(MARGIN_X))
	margin.add_theme_constant_override("margin_top", int(top))
	margin.add_theme_constant_override("margin_bottom", int(MARGIN_BOTTOM))
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(GAP))
	margin.add_child(column)

	column.add_child(_build_header())
	column.add_child(_build_tabs())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	column.add_child(body)
	body.add_child(_build_list_box())
	body.add_child(_build_detail_box())

	column.add_child(_build_footer())

	var start := _last_group if _tab_available(_last_group) else _first_group()
	_select_group(start, false)
	_update_header()
	_focus_first_row.call_deferred()


func _build_header() -> Control:
	var box := HoloBox.new(16.0, 8.0)
	box.name = "Header"
	box.chamfer = true
	box.big = 1
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(titles)
	titles.add_child(HoloLabel.new("SYSTEM CONFIGURATION  ·  RENDER CHAIN", 11, HoloStyle.COL_CYAN, "tracked"))
	titles.add_child(HoloLabel.new("SETTINGS", 24, HoloStyle.COL_WHITE, "title"))
	_changes = HoloLabel.new("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	titles.add_child(_changes)

	var presets := VBoxContainer.new()
	presets.add_theme_constant_override("separation", 4)
	presets.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(presets)
	_preset_state = HoloLabel.new("QUALITY PRESET", 11, HoloStyle.COL_CYAN, "tracked")
	_preset_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	presets.add_child(_preset_state)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	presets.add_child(buttons)
	for preset: String in GraphicsSettings.PRESETS:
		var knob := HoloButton.new(GraphicsSettings.preset_label(preset), 13)
		knob.name = "Preset_" + preset
		knob.toggle_mode = true
		knob.custom_minimum_size = Vector2(88.0, 28.0)
		knob.pressed.connect(_on_preset.bind(preset))
		knob.highlighted.connect(_show_preset_detail.bind(preset))
		buttons.add_child(knob)
		_preset_buttons[preset] = knob
	return box


func _build_tabs() -> Control:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", 6)
	for group: String in _all_groups():
		if not _tab_available(group):
			continue
		var tab := HoloButton.new(group, 14)
		tab.name = "Tab_" + group
		tab.toggle_mode = true
		tab.button_group = _tab_group
		# Elf Reiter (Menü-Prüfung 2026-11-16: AUDIO, CONTROLS) passen mit je 104 nicht mehr in 1152 Breite – sie teilen
		# sich die Zeile, jeder mindestens so breit wie seine Schrift
		tab.custom_minimum_size = Vector2(0.0, 32.0)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_select_group.bind(group, false))
		row.add_child(tab)
		_tabs[group] = tab
	return row


func _build_list_box() -> Control:
	_list_box = HoloBox.new(14.0, 10.0)
	_list_box.name = "Settings"
	_list_box.fill_alpha = 0.62
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_list_box.add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	column.add_child(head)
	_group_title = HoloLabel.new("", 20, HoloStyle.COL_WHITE, "title")
	_group_title.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_group_title)
	_group_sub = HoloLabel.new("", 11, HoloStyle.COL_CYAN, "tracked")
	_group_sub.size_flags_vertical = Control.SIZE_SHRINK_END
	_group_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_group_sub.clip_text = true
	head.add_child(_group_sub)
	_group_info = HoloLabel.new("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_group_info.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_group_info)
	column.add_child(HSeparator.new())

	_list = HoloList.new(2)
	_list.name = "List"
	column.add_child(_list)
	# Unten keine halb abgeschnittene Zeile (auf den Bildern sah die letzte wie kaputt aus): die Liste endet an einer
	# Zeilenkante, der Rest des Kastens bleibt als Luft darunter; gerollt steht die letzte Zeile ebenso ganz da
	Kit.fit_list(_list, column)
	return _list_box


func _build_detail_box() -> Control:
	_detail_box = HoloBox.new(14.0, 10.0)
	_detail_box.name = "Detail"
	_detail_box.fill_alpha = 0.66
	_detail_box.chamfer = true
	_detail_box.custom_minimum_size = Vector2(DETAIL_WIDTH, 0.0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_detail_box.add_child(column)

	_d_kicker = HoloLabel.new("SETTING", 11, HoloStyle.COL_CYAN, "tracked")
	column.add_child(_d_kicker)
	_d_name = HoloLabel.new("", 18, HoloStyle.COL_WHITE, "title")
	_d_name.autowrap = true
	_d_name.uppercase = true
	column.add_child(_d_name)
	_d_hint = HoloLabel.new("", 14, HoloStyle.COL_TEXT)
	_d_hint.autowrap = true
	_d_hint.chars_per_second = 140.0
	column.add_child(_d_hint)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	for i in 3:
		var caption := _plain_label("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
		grid.add_child(caption)
		var value := _plain_label("", 14, HoloStyle.COL_WHITE, "bold")
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		_d_lines.append(caption)
		_d_lines.append(value)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_d_note = HoloLabel.new(NOTE_GRAPHICS, 11, HoloStyle.COL_TEXT_DIM)
	_d_note.autowrap = true
	column.add_child(_d_note)
	return _detail_box


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.name = "Footer"
	row.add_theme_constant_override("separation", 10)
	var back_button := HoloButton.new("◀  BACK", 15)
	back_button.name = "Back"
	back_button.press_sound = HoloSounds.CANCEL
	back_button.custom_minimum_size = Vector2(150.0, 36.0)
	back_button.pressed.connect(_go_back.bind(false))
	row.add_child(back_button)
	var hint := HoloLabel.new("ESC BACK  ·  TAB NEXT GROUP  ·  ←/→ ADJUST", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.clip_text = true
	row.add_child(hint)
	_reset = HoloButton.new("RESET TO DEFAULTS", 15)
	_reset.name = "Reset"
	_reset.custom_minimum_size = Vector2(230.0, 36.0)
	_reset.pressed.connect(_on_reset)
	row.add_child(_reset)
	return row


static func _plain_label(text: String, font_size: int, color: Color, kind := "body") -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", HoloStyle.font(kind))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.04, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


# ==============================================================================
#  REITER UND ZEILEN
# ==============================================================================

## Grafikgruppen, dann AUDIO und CONTROLS (Menü-Prüfung 2026-11-16)
static func _all_groups() -> Array[String]:
	var out: Array[String] = []
	out.append_array(GraphicsSettings.GROUPS)
	out.append(AUDIO)
	out.append(CONTROLS)
	return out


## Ohne Welt entscheidet Config, ob ein Regler ein Ziel hätte (kein Paletten-Shader im Build → keine Palettenregler).
static func _tab_available(group: String) -> bool:
	if group == CONTROLS:
		return true
	for key: String in GraphicsSettings.keys_in(group):
		if GraphicsSettings.is_available(key):
			return true
	return false


static func _first_group() -> String:
	for group: String in GraphicsSettings.GROUPS:
		if _tab_available(group):
			return group
	return GraphicsSettings.GROUPS[0]


func _select_group(group: String, keyboard: bool) -> void:
	if not _tabs.has(group):
		return
	var same := group == _group
	_group = group
	_last_group = group
	for g: String in _tabs:
		(_tabs[g] as HoloButton).set_pressed_no_signal(g == group)
	if same and not (_rows.is_empty() and _control_rows.is_empty()):
		return
	_rows.clear()
	_control_rows.clear()
	_list.clear_items()
	if group == CONTROLS:
		_add_control_rows()
	else:
		for key: String in GraphicsSettings.keys_in(group):
			if GraphicsSettings.is_available(key):
				_add_row(key)
	_retype(_group_title, group)
	_retype(_group_sub, CONTROLS_TITLE if group == CONTROLS else GraphicsSettings.group_title(group))
	_retype(_d_note, NOTE_CONTROLS if group == CONTROLS else (NOTE_AUDIO if group == AUDIO else NOTE_GRAPHICS))
	_update_group_info()
	_list.scroll_vertical = 0
	var keys := _rows.keys()
	if not keys.is_empty():
		_show_detail(str(keys[0]))
	elif not _control_rows.is_empty():
		_show_control_detail(_control_rows[0])
	if keyboard:
		_focus_first_row.call_deferred()


func _add_row(key: String) -> void:
	var e := GraphicsSettings.entry(key)
	var value: Variant = GraphicsSettings.get_value(key)
	var lock := GraphicsSettings.display_lock(key)
	var row := Row.new(key)
	row.name = "Row_" + key

	var pad := Control.new()
	pad.custom_minimum_size = Vector2(4.0, 0.0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad)
	var caption := HoloLabel.new(str(e["label"]), 14, HoloStyle.COL_TEXT)
	caption.uppercase = true
	caption.clip_text = true
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.custom_minimum_size = Vector2(LABEL_W, 0.0)
	caption.size_flags_vertical = Control.SIZE_FILL
	row.add_child(caption)

	var control: Control = null
	match str(e["type"]):
		"slider":
			var bar := HSlider.new()
			bar.min_value = float(e["min"])
			bar.max_value = float(e["max"])
			bar.step = float(e["step"])
			bar.set_value_no_signal(float(value))
			bar.scrollable = false   # das Mausrad rollt die Liste, statt still den Regler unter dem Zeiger zu verstellen
			bar.custom_minimum_size = Vector2(160.0, 18.0)
			bar.value_changed.connect(func(v: float) -> void: _on_value(key, v))
			control = bar
		"check":
			var box := CheckBox.new()
			box.set_pressed_no_signal(bool(value))
			box.toggled.connect(func(on: bool) -> void: _on_value(key, on))
			control = box
		"option":
			var picker := OptionButton.new()
			for item: Variant in (e["items"] as Array):
				picker.add_item(str(item).to_upper())
			picker.select(int(value))
			picker.item_selected.connect(func(index: int) -> void: _on_value(key, index))
			control = picker
	if control == null:
		return
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not (control is CheckBox) else Control.SIZE_SHRINK_BEGIN
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.focus_mode = Control.FOCUS_ALL
	# Der Fokus zeigt sich an der ZEILE (Row) – ein eigener Fokusrahmen des Reglers wäre ein zweiter Kasten im Kasten
	control.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if lock != "":
		if control is BaseButton:
			(control as BaseButton).disabled = true
		else:
			control.focus_mode = Control.FOCUS_NONE
	row.add_child(control)
	if control is CheckBox:
		var push := Control.new()
		push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		push.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(push)

	var readout := _plain_label("", 14, HoloStyle.COL_WHITE, "bold")
	readout.custom_minimum_size = Vector2(READOUT_W, 0.0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(readout)
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(4.0, 0.0)
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tail)

	_list.add_item(row)
	row.focus_mode = Control.FOCUS_NONE   # add_item hängt focus_entered an die Zeile – den Fokus trägt der Regler
	_rows[key] = {"row": row, "control": control, "readout": readout, "lock": lock}
	row.mouse_entered.connect(_on_row_hover.bind(key, true))
	row.mouse_exited.connect(_on_row_hover.bind(key, false))
	control.mouse_entered.connect(_on_row_hover.bind(key, true))
	control.focus_entered.connect(_on_row_focus.bind(key, true))
	control.focus_exited.connect(_on_row_focus.bind(key, false))
	_refresh_row(key)


func _on_row_hover(key: String, inside: bool) -> void:
	if not _rows.has(key):
		return
	var row: Row = _rows[key]["row"]
	if not inside and row.get_global_rect().has_point(row.get_global_mouse_position()):
		return   # nur auf ein Kind der Zeile gewechselt
	row.hot = inside
	if inside:
		_show_detail(key)


func _on_row_focus(key: String, on: bool) -> void:
	if not _rows.has(key):
		return
	var row: Row = _rows[key]["row"]
	row.focused = on
	if on:
		HoloSounds.play(HoloSounds.HIGHLIGHT)
		_show_detail(key)


func _focus_first_row() -> void:
	if not is_inside_tree() or _closing:
		return
	if not _control_rows.is_empty():
		_control_rows[0].grab_focus()
		return
	for key: String in _rows:
		var control: Control = _rows[key]["control"]
		if control.focus_mode != Control.FOCUS_NONE and not (control is BaseButton and (control as BaseButton).disabled):
			control.grab_focus()
			return


## Reiter CONTROLS (Menü-Prüfung 2026-11-16): je Gruppe eine Überschrift, darunter Zeilen „Eingabe | Aktion“ im Look der
## Reglerzeilen. Die Zeilen selbst nehmen den Fokus (↑/↓ wandern, die Liste rollt mit); die Akte rechts erklärt die Zeile.
func _add_control_rows() -> void:
	for section: Array in CONTROL_LIST:
		var head := HoloLabel.new(str(section[0]), 12, HoloStyle.COL_CYAN, "tracked")
		head.name = "Section_" + str(section[0])
		head.custom_minimum_size = Vector2(0.0, ROW_H)
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_list.add_item(head)
		head.focus_mode = Control.FOCUS_NONE
		for line: Array in (section[1] as Array):
			var row := Row.new("")
			row.name = "Control_%d" % _control_rows.size()
			row.set_meta("control", [str(section[0]), str(line[0]), str(line[1]), str(line[2])])
			var pad := Control.new()
			pad.custom_minimum_size = Vector2(4.0, 0.0)
			pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(pad)
			var keys := _plain_label(str(line[0]), 14, HoloStyle.COL_CYAN_LIGHT, "bold")
			keys.custom_minimum_size = Vector2(KEY_W, 0.0)
			keys.clip_text = true
			keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(keys)
			var action := HoloLabel.new(str(line[1]), 14, HoloStyle.COL_TEXT)
			action.uppercase = true
			action.clip_text = true
			action.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			action.size_flags_vertical = Control.SIZE_FILL
			row.add_child(action)
			_list.add_item(row)
			row.focus_mode = Control.FOCUS_ALL
			row.mouse_entered.connect(_on_control_hover.bind(row, true))
			row.mouse_exited.connect(_on_control_hover.bind(row, false))
			row.focus_entered.connect(_on_control_focus.bind(row, true))
			row.focus_exited.connect(_on_control_focus.bind(row, false))
			_control_rows.append(row)


func _on_control_hover(row: Row, inside: bool) -> void:
	if not is_instance_valid(row):
		return
	if not inside and row.get_global_rect().has_point(row.get_global_mouse_position()):
		return
	row.hot = inside
	if inside:
		_show_control_detail(row)


func _on_control_focus(row: Row, on: bool) -> void:
	if not is_instance_valid(row):
		return
	row.focused = on
	if on:
		HoloSounds.play(HoloSounds.HIGHLIGHT)
		_show_control_detail(row)


## Akte einer CONTROLS-Zeile: Aktion, Erklärung, Eingabe und Gruppe
func _show_control_detail(row: Row) -> void:
	if not row.has_meta("control"):
		return
	var info: Array = row.get_meta("control")
	_detail_key = ""
	_d_kicker.text = "CONTROLS  ·  %s" % str(info[0])
	_retype(_d_name, str(info[2]))
	_d_hint.color = HoloStyle.COL_TEXT
	_retype(_d_hint, str(info[3]))
	_set_line(0, "INPUT", str(info[1]), HoloStyle.COL_CYAN_LIGHT)
	_set_line(1, "", "", HoloStyle.COL_WHITE)
	_set_line(2, "", "", HoloStyle.COL_WHITE)


# ==============================================================================
#  WERTE
# ==============================================================================

## Regler bewegt: merken (entprellt gespeichert). Nie die Welt anfassen – die gibt es hier nicht; nur das Fenster
## (FULLSCREEN, VSYNC) stellt sich sofort um.
func _on_value(key: String, value: Variant) -> void:
	var e := GraphicsSettings.entry(key)
	var effective: Variant = GraphicsSettings.set_value(key, value, false)
	GraphicsSettings.save_later(get_tree())
	if str(e.get("group", "")) == "DISPLAY":
		GraphicsSettings.apply_display_key(key, effective)
	elif str(e.get("group", "")) == GraphicsSettings.AUDIO_GROUP:
		AudioBuses.apply()   # Lautstärken gelten sofort (Menü-Prüfung 2026-11-16) – auch der Tippton gleich unten
	if str(e.get("type", "")) == "slider":
		HoloSounds.play(HoloSounds.TYPING, SLIDER_TICK_DB)
	else:
		HoloSounds.play(HoloSounds.BUTTON)
	_refresh_row(key)
	_update_group_info()
	_update_header()
	if _detail_key == key:
		_update_detail_values(key)


## Wert einer Zeile neu zeigen (nach Voreinstellung/RESET auch den Regler – ohne Signal, sonst liefe _on_value mit).
func _refresh_row(key: String, sync_control := false) -> void:
	if not _rows.has(key):
		return
	var info: Dictionary = _rows[key]
	var value: Variant = GraphicsSettings.get_value(key)
	var changed := not GraphicsSettings.is_default(key)
	var readout: Label = info["readout"]
	if str(info["lock"]) != "":
		readout.text = "LOCKED"
		readout.add_theme_color_override("font_color", HoloStyle.COL_DISABLED)
	else:
		readout.text = GraphicsSettings.format_value(key, value)
		readout.add_theme_color_override("font_color", HoloStyle.COL_GOLD if changed else HoloStyle.COL_WHITE)
	(info["row"] as Row).changed = changed
	if sync_control:
		var control: Control = info["control"]
		if control is HSlider:
			(control as HSlider).set_value_no_signal(float(value))
		elif control is OptionButton:
			(control as OptionButton).select(int(value))
		elif control is BaseButton:
			(control as BaseButton).set_pressed_no_signal(bool(value))


func _refresh_all_rows() -> void:
	for key: String in _rows:
		_refresh_row(key, true)
	_update_group_info()
	_update_header()
	if _detail_key != "" and _rows.has(_detail_key):
		_update_detail_values(_detail_key)


func _on_preset(preset: String) -> void:
	var changed := GraphicsSettings.apply_preset(preset, false)
	if not changed.is_empty():
		GraphicsSettings.save_later(get_tree())
	for key: String in changed:
		if str(GraphicsSettings.entry(key).get("group", "")) == "DISPLAY":
			GraphicsSettings.apply_display_key(key, GraphicsSettings.get_value(key))
	_refresh_all_rows()
	_show_preset_detail(preset)


## Zweistufig: Der erste Druck fragt nach (CONFIRM RESET, rot), erst der zweite innerhalb CONFIRM_TIME setzt zurück –
## ein eingestellter Satz Werte ist sonst mit einem Fehlklick weg.
func _on_reset() -> void:
	if _reset_armed <= 0.0:
		_reset_armed = CONFIRM_TIME
		_reset.text = "CONFIRM RESET"
		_reset.accent = HoloStyle.COL_RED
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		set_process(true)
		return
	_disarm_reset()
	var changed := GraphicsSettings.reset(false, true)   # samt Lautstärken (Menü-Prüfung 2026-11-16)
	if not changed.is_empty():
		GraphicsSettings.save_later(get_tree())
	var audio := false
	for key: String in changed:
		var group := str(GraphicsSettings.entry(key).get("group", ""))
		if group == "DISPLAY":
			GraphicsSettings.apply_display_key(key, GraphicsSettings.get_value(key))
		elif group == GraphicsSettings.AUDIO_GROUP:
			audio = true
	if audio:
		AudioBuses.apply()
	_refresh_all_rows()


func _disarm_reset() -> void:
	_reset_armed = 0.0
	_reset.text = "RESET TO DEFAULTS"
	_reset.accent = false
	set_process(false)


func _process(delta: float) -> void:
	if _reset_armed > 0.0:
		_reset_armed -= delta
		if _reset_armed <= 0.0:
			_disarm_reset()


# ==============================================================================
#  KOPF, GRUPPENZEILE, AKTE
# ==============================================================================

func _update_header() -> void:
	var current := GraphicsSettings.current_preset()
	_preset_state.text = "QUALITY PRESET  ·  %s" % GraphicsSettings.preset_label(current)
	_preset_state.color = HoloStyle.COL_GOLD if current == GraphicsSettings.CUSTOM else HoloStyle.COL_CYAN
	for preset: String in _preset_buttons:
		(_preset_buttons[preset] as HoloButton).set_pressed_no_signal(preset == current)
	var count := GraphicsSettings.changed_keys().size()
	_changes.text = "ALL SETTINGS AT GAME DEFAULTS" if count == 0 else \
		("%d SETTING%s CHANGED FROM DEFAULT" % [count, "" if count == 1 else "S"])


func _update_group_info() -> void:
	if _group == CONTROLS:
		_group_info.text = "%d COMMANDS" % _control_rows.size()
		return
	var changed := 0
	for key: String in _rows:
		if not GraphicsSettings.is_default(key):
			changed += 1
	var text := "%d SETTING%s" % [_rows.size(), "" if _rows.size() == 1 else "S"]
	if changed > 0:
		text += "  ·  %d CHANGED" % changed
	_group_info.text = text


func _show_detail(key: String) -> void:
	var e := GraphicsSettings.entry(key)
	if e.is_empty():
		return
	if key != _detail_key:
		_detail_key = key
		_d_kicker.text = "SETTING  ·  %s" % str(e["group"])
		_retype(_d_name, str(e["label"]))
		var lock := GraphicsSettings.display_lock(key)
		_d_hint.color = HoloStyle.COL_RED if lock != "" else HoloStyle.COL_TEXT
		_retype(_d_hint, lock if lock != "" else str(e.get("hint", "")))
	_update_detail_values(key)


func _update_detail_values(key: String) -> void:
	var e := GraphicsSettings.entry(key)
	var value: Variant = GraphicsSettings.get_value(key)
	var cost := GraphicsSettings.cost_label(key)
	_set_line(0, "DEFAULT", GraphicsSettings.format_value(key, e["default"]), HoloStyle.COL_WHITE)
	_set_line(1, "CURRENT", GraphicsSettings.format_value(key, value),
		HoloStyle.COL_WHITE if GraphicsSettings.is_default(key) else HoloStyle.COL_GOLD)
	if str(e.get("group", "")) == GraphicsSettings.AUDIO_GROUP:
		_set_line(2, "APPLIES", "AT ONCE", HoloStyle.COL_TEXT_DIM)   # Lautstärke kostet keine Leistung
	else:
		_set_line(2, "PERFORMANCE COST", cost, COST_COLORS.get(cost, HoloStyle.COL_TEXT_DIM))


## Akte für eine Voreinstellung (Knopf hervorgehoben/gedrückt): was sie tut und wie viele Werte sie umstellt.
func _show_preset_detail(preset: String) -> void:
	_detail_key = ""
	_d_kicker.text = "QUALITY PRESET"
	_retype(_d_name, GraphicsSettings.preset_label(preset))
	_d_hint.color = HoloStyle.COL_TEXT
	_retype(_d_hint, str(PRESET_TEXT.get(preset, "")))
	var values := GraphicsSettings.preset_values(preset)
	var differ := 0
	for key: String in values:
		if GraphicsSettings.format_value(key, GraphicsSettings.get_value(key)) != GraphicsSettings.format_value(key, values[key]):
			differ += 1
	var current := GraphicsSettings.current_preset()
	_set_line(0, "SETTINGS IT SETS", "%d" % values.size(), HoloStyle.COL_WHITE)
	_set_line(1, "WOULD CHANGE", "%d" % differ, HoloStyle.COL_GOLD if differ > 0 else HoloStyle.COL_WHITE)
	_set_line(2, "ACTIVE NOW", GraphicsSettings.preset_label(current),
		HoloStyle.COL_GOLD if current == GraphicsSettings.CUSTOM else HoloStyle.COL_CYAN)


## Neuer Text tippt neu ein – aber erst, wenn die Seite steht: Beim Aufbau warten die Beschriftungen auf ihren Kasten
## (sonst tippten sie unsichtbar, bevor der Projektor ihn gezeichnet hat). Gleicher Text: nichts tun, kein Flackern.
func _retype(label: HoloLabel, value: String) -> void:
	if label.text == value:
		return
	if _built:
		label.set_text(value, true)
	else:
		label.text = value


func _set_line(index: int, caption: String, value: String, color: Color) -> void:
	_d_lines[index * 2].text = caption
	_d_lines[index * 2 + 1].text = value
	_d_lines[index * 2 + 1].add_theme_color_override("font_color", color)


# ==============================================================================
#  EINGABE
# ==============================================================================

func _input(event: InputEvent) -> void:
	if _closing or not _built or not is_visible_in_tree():
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_go_back(true)
		KEY_TAB:
			get_viewport().set_input_as_handled()
			_step_tab(-1 if key.shift_pressed else 1)
		KEY_PAGEUP:
			get_viewport().set_input_as_handled()
			_step_tab(-1)
		KEY_PAGEDOWN:
			get_viewport().set_input_as_handled()
			_step_tab(1)


func _step_tab(direction: int) -> void:
	var order: Array[String] = []
	for group: String in _all_groups():
		if _tabs.has(group):
			order.append(group)
	if order.is_empty():
		return
	var index := order.find(_group)
	var next := order[posmod(index + direction, order.size())]
	HoloSounds.play(HoloSounds.HIGHLIGHT)
	_select_group(next, true)


## Zurück ins Menü. Esc spielt den Abbruchton selbst; der BACK-Knopf hat ihn als eigenen Klickton.
func _go_back(from_key: bool) -> void:
	if _closing:
		return
	_closing = true
	GraphicsSettings.flush()
	if from_key:
		HoloSounds.play(HoloSounds.CANCEL)
	back.emit()
