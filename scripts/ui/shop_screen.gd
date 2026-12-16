extends Control
## Stadt-Armoury. Links das Angebot mit den Symbolen der Einsatzleiste in
## zwei Reitern WEAPONS / EQUIPMENT und darin nach Spielphase EARLY · MID · LATE GAME; rechts die Akte des gewählten
## Stücks (Name, Symbol doppelt groß, Kampfwerte aus weapon_stats.gd, Besonderheiten, Beschreibung, Preis) mit BUY. Oben
## Nutzer und Guthaben – es läuft beim Kauf sichtbar herunter.
##
## Besitz wird durch durchgehende Linien angezeigt, das übrige Angebot durch ein flimmerndes Hologramm.
## WAHL: Klick oder Pfeiltasten wählen ein Feld, die Akte folgt. Bloßes Überfahren hebt nur hervor – sonst wechselte die
## Akte auf dem Weg der Maus zum BUY-Knopf über die Nachbarfelder derselben Reihe. Ein zweiter Klick bzw. Enter auf das
## gewählte Feld springt zu BUY. Tab wechselt den Reiter, Esc geht zurück.
##
## BUY läuft über den Befehl des ausgewählten Agenten. Im Netz bestätigt die Profilbuchung den Kauf.
## EINBAU wie jede Holo-Seite (holo_stage.gd): page.setup(stage) und dann stage.show_page(page). Ohne Bühne
## (setup(null), oder gar kein setup und kein Holo-Vorfahr) legt die Seite eine eigene an und steht für sich.
##
## ÖFFENTLICH
##   signal back                                   BACK / Esc (die Seite gibt sich nicht selbst frei)
##   signal purchased(weapon_id: String)           nach einem Kauf (schon gespeichert)
##   signal credits_changed(credits: int)          neues Guthaben nach einem Kauf
##   func setup(stage: Control = null) -> void
##   func refresh() -> void                        Profil neu lesen (Guthaben, Besitz, Knöpfe)
##   func select_item(weapon_id: String) -> void   vorwählen, auch vor setup
##   static func stat_pairs(weapon_id: String) -> Array   [[CAPTION, value], …] aus weapon_stats.gd, höchstens 6
##   static func stat_line(weapon_id: String) -> String   dieselben Werte als eine Zeile ("DAMAGE 95  ·  RANGE 70 M …")
##   static func stat_tags(weapon_id: String) -> Array    Besonderheiten ("PIERCES 3", "SILENT", "BELT ITEM" …)

signal back
signal purchased(weapon_id: String)
signal credits_changed(credits: int)

const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloList = preload("res://scripts/ui/holo/holo_list.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloFrame = preload("res://scripts/ui/holo/holo_frame.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Stores = preload("res://scripts/world/armouries.gd")
const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
var buyer
var _waiting_for := ""
var _deadline := 0
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
## Bausteinkiste der Menüseiten: credits_text (alle Seiten schreiben Guthaben gleich – "50,000 CR") und scroll_fade
## (weicher unterer Rand der Listen, solange darunter noch Felder kommen)
const Kit = preload("res://scripts/ui/campaign_screen.gd")

const MARGIN_X := 20.0
const MARGIN_TOP := 10.0          # der Kopf steht auf Höhe der Uhr der Bühne, rechts neben ihr
const MARGIN_BOTTOM := 14.0
const GAP := 10.0
## Lager : Akte. Die Akte braucht das Symbol in doppelter Größe (362 px) plus Rand – der Rest geht an das Raster.
const CATALOG_RATIO := 1.55
const COLUMNS := 4
## Symbol 26 + Name + Preiszeile (je ~14) + Abstände = 56: bei 62 stieß die Preis-/OWNED-Zeile an den unteren Rand
const TILE_H := 70.0
const TILE_ICON_H := 26.0
## Luft unter dem letzten Abschnitt: die letzte Feldreihe rollt ganz (mit ihrem Schein) ins Bild statt am Rand zu kleben
const LIST_TAIL := 12.0
## 181 x 42 genau verdoppelt: ganze Pixelvielfache bleiben scharf (nearest)
const BIG_ICON := Vector2(362.0, 84.0)
const STAT_CELLS := 6
## Felder bauen sich schneller hintereinander auf als ganze Kästen (STAGGER 0,07): 18 Felder mal 0,07 s zögen den
## Aufbau sonst auf über drei Sekunden
const TILE_STAGGER := 0.03
const TAB_STAGGER := 0.05
const SOLIDIFY_TIME := 0.55
const CREDIT_ROLL := 0.6
const FLASH_TIME := 3.2

const TABS := ["weapons", "equipment"]
const TAB_TITLES := {"weapons": "WEAPONS", "equipment": "EQUIPMENT"}
const PHASE_TITLES := {"early": "EARLY GAME", "mid": "MID GAME", "late": "LATE GAME"}
## Draht-Waffen: Kauf mit weapon_wire.wav statt weapon_solid.wav
const WIRE_KINDS := ["wire"]
## Was schießt, hat MUNITION; alles andere (Granaten, Geräte, Medikits) hat LADUNGEN
const GUN_KINDS := ["bullet", "shove", "laser", "lance", "graviton", "mace", "flame", "rocket"]

## Aus der Sprite-Palette nur die Cyan-Linien übernehmen. Die dunkle Platte gehört zur HUD-Leiste.
## In Godot enthält fragment-COLOR bereits die Textur. Die reine Modulation deshalb im Vertex-Schritt lesen.
const ICON_SHADER := """
shader_type canvas_item;
uniform float solid : hint_range(0.0, 1.0) = 1.0;
uniform vec3 wire_color : source_color = vec3(0.0, 0.99, 0.99);
uniform float phase = 0.0;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float line = smoothstep(0.26, 0.49, src.g) * src.a;
	float rows = mod(floor(FRAGCOORD.y), 3.0) < 1.0 ? 0.55 : 1.0;
	float sweep = 1.0 - smoothstep(0.0, 0.12, abs(fract(UV.y * 0.7 - TIME * 0.4 + phase) - 0.5));
	float flick = 0.88 + 0.12 * sin(TIME * 17.0 + phase * 6.3 + UV.y * 5.0);
	vec3 ink = mix(wire_color * (0.85 + 0.6 * sweep), vec3(.82,1.,1.), solid);
	COLOR = vec4(ink, line * mix(rows * flick, 1.0, solid)) * tint;
}
"""
const PICKED_WIRE := HoloStyle.COL_CYAN_PALE
const WIRE_COLOR := Color(0.0, 0.99, 0.99)

static var _icon_shader: Shader = null


## Dünne Linie hinter der Abschnittsüberschrift des Lagers (EARLY GAME ───────)
class Rule extends Control:
	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0.0, 1.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var y := floorf(size.y * 0.5) + 0.5
		draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(HoloStyle.COL_PANEL_LINE, 0.4), 1.0)


## Bildfeld der Akte: dunkle Scheibe mit feinem Raster und Eckwinkeln, darin das Symbol (Kind, mittig)
class Display extends CenterContainer:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.02, 0.01, 0.07, 0.55))
		var grid := Color(HoloStyle.COL_PANEL_LINE, 0.06)
		var y := 6.0
		while y < size.y:
			draw_line(Vector2(0.0, y), Vector2(size.x, y), grid, 1.0)
			y += 12.0
		var edge := Color(HoloStyle.COL_CYAN, 0.7)
		var k := 10.0
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		var dirs := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
		for i in 4:
			var d: Vector2 = dirs[i]
			var p: Vector2 = corners[i] + d
			draw_line(p, p + Vector2(d.x * k, 0.0), edge, 1.5)
			draw_line(p, p + Vector2(0.0, d.y * k), edge, 1.5)


var _stage: Control = null
var _own_stage := false
var _built := false
var _closing := false
var _entered_once := false
var _profile: Dictionary = {}
var _tab := "weapons"
var _selected := ""
var _pending := ""                 # select_item vor setup()
var _click_pick := ""              # Feld, das der laufende Mausklick eben erst gewählt hat
var _detail_live := false          # Akte steht (Text darf neu eintippen)
var _credits_shown := 0
var _credit_tween: Tween
var _flash_left := 0.0
var _buy_reason := ""
var _animating := {}               # Kennung -> true, solange sich ihr Symbol verfestigt

var _page: Control
var _clock_gap: Control
var _header_kicker: HoloLabel
var _header_user: HoloLabel
var _header_credits: HoloLabel
var _catalog_box: HoloBox
var _owned_label: HoloLabel
var _tab_buttons := {}             # Reiter -> HoloButton
var _lists := {}                   # Reiter -> HoloList
var _order := {}                   # Reiter -> Array (Kennungen in Feldreihenfolge)
var _tiles := {}                   # Kennung -> HoloButton
var _tile_icons := {}              # Kennung -> TextureRect
var _tile_status := {}             # Kennung -> HoloLabel
var _tile_group := ButtonGroup.new()
var _tab_group := ButtonGroup.new()
var _detail_box: HoloBox
var _d_kicker: HoloLabel
var _d_name: HoloLabel
var _d_icon: TextureRect
var _d_cells: Array[Control] = []
var _d_caps: Array[HoloLabel] = []
var _d_values: Array[HoloLabel] = []
var _d_tags: HoloLabel
var _d_desc: HoloLabel
var _d_note: HoloLabel             # Status / Grund über Preis und BUY (eigene Zeile, volle Breite)
var _d_price_cap: HoloLabel
var _d_price: HoloLabel
var _buy: HoloButton
var _message: HoloLabel


func _init() -> void:
	name = "Armoury"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Seite bauen. stage = die Holo-Bühne des Menüs (Uhr, Fraktion, Licht); null = eine eigene anlegen. Ein zweiter Aufruf
## liest nur das Profil neu.
func setup(stage: Control = null) -> void:
	if _built:
		refresh()
		return
	_built = true
	_profile = Profiles.active()
	var wallets := Stores.Labs.net_wallets()
	if wallets != null and Commands.forward:
		wallets.connect("booked", _on_booked)
	if stage == null:
		_stage = HoloStage.new()
		_own_stage = true
		add_child(_stage)
		_page = Control.new()
		_page.name = "ArmouryPage"
		_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_stage = stage
		_page = self
	_build(_page)
	var first := _pending if _tiles.has(_pending) else _initial_pick()
	_pending = ""
	_select(first, false)
	_set_tab(_group_of(first), false)
	_refresh_state(false)
	if _own_stage:
		_stage.call("show_page", _page)
	# Nach show_page (gleiches Bild, danach): die Felder schneller staffeln als appear_all es täte
	_restagger.call_deferred()


func _ready() -> void:
	if not _built:
		# Ohne setup eingehängt: in einer Bühne deren Licht und Uhr nutzen, sonst eine eigene (HoloStage.find fiele
		# sonst auf irgendeine Bühne im Baum zurück – die Seite stünde dann ohne Hintergrund daneben)
		var found := HoloStage.find(self)
		setup(found if found != null and found.is_ancestor_of(self) else null)
	_focus_selected.call_deferred()


func _enter_tree() -> void:
	# Wieder eingehängt (das Menü hat die Seite aufbewahrt): Profil kann sich geändert haben, BACK wieder zulassen
	if _entered_once and _built:
		_closing = false
		refresh()
	_entered_once = true


func refresh() -> void:
	if not _built:
		return
	_closing = false   # die Seite steht wieder (das Menü hat sie aufbewahrt und zeigt sie erneut)
	_profile = Profiles.active()
	if _header_kicker != null:
		_header_kicker.text = _kicker()
	_refresh_state(false)
	if _selected != "":
		_show_detail(_selected, false)


func select_item(weapon_id: String) -> void:
	if not _built:
		_pending = weapon_id
		return
	if not _tiles.has(weapon_id):
		return
	_select(weapon_id)
	_set_tab(_group_of(weapon_id), true)
	_focus_selected()
	_reveal_selected.call_deferred()


## select_item kommt gleich nach dem Aufbau, bevor das Lager
## einsortiert ist – follow_focus rollte dann nach alten Maßen. Ein Bild später das gewählte Feld sicher ins Bild rollen.
func _reveal_selected() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if _closing or not _tiles.has(_selected) or not _lists.has(_tab):
		return
	var list: HoloList = _lists[_tab]
	var tile: Control = _tiles[_selected]
	if is_instance_valid(list) and is_instance_valid(tile) and list.is_ancestor_of(tile) and list.is_visible_in_tree():
		list.ensure_control_visible(tile)


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build(root: Control) -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(MARGIN_X))
	margin.add_theme_constant_override("margin_right", int(MARGIN_X))
	margin.add_theme_constant_override("margin_top", int(MARGIN_TOP))
	margin.add_theme_constant_override("margin_bottom", int(MARGIN_BOTTOM))
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", int(GAP))
	margin.add_child(column)
	column.add_child(_build_header())
	var body := HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	column.add_child(body)
	body.add_child(_build_catalogue())
	body.add_child(_build_detail())
	column.add_child(_build_footer())


## Kopf rechts neben der Uhr der Bühne: Abteilung + ARMOURY links, Nutzer + Guthaben rechts
func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	_clock_gap = Control.new()
	_clock_gap.name = "ClockGap"
	_clock_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_gap.custom_minimum_size = Vector2(_clock_width(), 0.0)
	row.add_child(_clock_gap)
	var box := HoloBox.new(16.0, 8.0)
	box.name = "Header"
	box.accent = Color("9878ec")
	box.fill_alpha = 1.0
	box.chamfer = true
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 16)
	box.add_child(line)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 0)
	line.add_child(left)
	_header_kicker = HoloLabel.new(_kicker(), 11, HoloStyle.COL_CYAN, "tracked")
	left.add_child(_header_kicker)
	left.add_child(HoloLabel.new("ARMOURY", 24, HoloStyle.COL_WHITE, "title"))
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 0)
	line.add_child(right)
	_header_user = HoloLabel.new("", 11, HoloStyle.COL_CYAN_PALE, "tracked")
	_header_user.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_header_user)
	_header_credits = HoloLabel.new("", 22, HoloStyle.COL_GOLD, "title")
	_header_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_header_credits)
	return row


## Lager: Reiter WEAPONS / EQUIPMENT, darunter je Reiter eine rollende Liste mit Abschnitten je Spielphase
func _build_catalogue() -> Control:
	_catalog_box = HoloBox.new(12.0, 9.0)
	_catalog_box.accent = Color("9878ec")
	_catalog_box.fill_alpha = 1.0
	_catalog_box.name = "Catalogue"
	_catalog_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_box.size_flags_stretch_ratio = CATALOG_RATIO
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	_catalog_box.add_child(column)
	var tabs := HBoxContainer.new()
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	var buckets := _buckets()
	for tab: String in TABS:
		var count := 0
		for phase: String in Shop.PHASES:
			count += (buckets[tab][phase] as Array).size()
		var button := HoloButton.new("%s  %d" % [TAB_TITLES[tab], count], 13)
		button.name = "Tab_" + tab
		button.toggle_mode = true
		button.button_group = _tab_group
		# Reiter wechseln per Klick oder Tab-Taste – mit den Pfeilen bleibt man im Raster und erreicht BUY
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(150.0, 0.0)
		button.pressed.connect(_set_tab.bind(tab, true))
		tabs.add_child(button)
		_tab_buttons[tab] = button
	var push := Control.new()
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(push)
	_owned_label = HoloLabel.new("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_owned_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(_owned_label)
	for tab: String in TABS:
		var list := HoloList.new(6)
		list.name = "List_" + tab
		column.add_child(list)
		_lists[tab] = list
		# 18 Waffen passen bei 1152 x 648 nicht ganz – die letzte Reihe (5. LATE-GAME-Waffe) lag unsichtbar unter dem Rand,
		# und der Rand der Liste fiel zufällig genau auf eine Feldkante. Der weiche Verlauf zeigt: hier geht es weiter.
		Kit.scroll_fade(list)
		var order: Array = []
		for phase: String in Shop.PHASES:
			var ids: Array = buckets[tab][phase]
			if ids.is_empty():
				continue
			list.add_item(_section(phase, ids.size()))
			var grid := GridContainer.new()
			grid.columns = COLUMNS
			grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 6)
			list.add_item(grid)
			for weapon_id: String in ids:
				grid.add_child(_make_tile(weapon_id))
				order.append(weapon_id)
		var tail := Control.new()
		tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tail.custom_minimum_size = Vector2(0.0, LIST_TAIL)
		list.items.add_child(tail)   # direkt in die Spalte: add_item hinge Fokus-Signale an einen Platzhalter
		_order[tab] = order
	return _catalog_box


## Abschnittsüberschrift im Lager: Spielphase, Anzahl, Linie bis zum Rand
func _section(phase: String, count: int) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var title := HoloLabel.new("%s  ·  %d" % [PHASE_TITLES.get(phase, phase.to_upper()), count], 11, HoloStyle.COL_CYAN,
		"tracked")
	row.add_child(title)
	row.add_child(Rule.new())
	return row


## Ein Feld des Lagers: Symbol, Kurzname, darunter Preis oder ✓ OWNED. Ein Umschalter in der Gruppe aller Felder – das
## gewählte steht hell (gedrückt) da.
func _make_tile(weapon_id: String) -> HoloButton:
	var tile := HoloButton.new("", 11)
	tile.name = "Tile_" + weapon_id
	tile.toggle_mode = true
	tile.button_group = _tile_group
	tile.focus_on_hover = false
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0.0, TILE_H)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 6.0
	box.offset_right = -6.0
	# Unten mehr Rand als oben: Die Rahmenlinie (1,5) und der Hervorhebungsschein liegen auf der Kante – die Preiszeile
	# soll sichtbar darüber stehen, nicht darauf
	box.offset_top = 5.0
	box.offset_bottom = -8.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 1)
	tile.add_child(box)
	var icon := TextureRect.new()
	icon.texture = TextureLoader.load_texture(Weapons.icon_path(weapon_id))
	icon.custom_minimum_size = Vector2(0.0, TILE_ICON_H)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# eigene Phase je Feld: die Streifen laufen nicht im Gleichschritt über das ganze Raster
	icon.material = _icon_material(1.0, float(_tiles.size()) * 0.37)
	box.add_child(icon)
	var title := HoloLabel.new(Weapons.short_name(weapon_id).to_upper(), 10, HoloStyle.COL_TEXT, "bold")
	title.clip_text = true
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var status := HoloLabel.new("", 10, HoloStyle.COL_GOLD, "tracked")
	status.clip_text = true
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(status)
	tile.focus_entered.connect(_on_tile_focus.bind(weapon_id))
	tile.pressed.connect(_on_tile_pressed.bind(weapon_id))
	# Gewählt/abgewählt (die Gruppe schaltet das vorige Feld selbst ab): Symbol auf seine Unterlage bringen
	tile.toggled.connect(func(_on: bool) -> void: _style_tile_icon(weapon_id))
	_tiles[weapon_id] = tile
	_tile_icons[weapon_id] = icon
	_tile_status[weapon_id] = status
	return tile


## Akte des gewählten Stücks
func _build_detail() -> Control:
	_detail_box = HoloBox.new(16.0, 12.0)
	_detail_box.name = "Detail"
	_detail_box.chamfer = true
	_detail_box.accent = Color("9878ec")
	_detail_box.fill_alpha = 1.0
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.size_flags_stretch_ratio = 1.0
	_detail_box.appeared.connect(func() -> void: _detail_live = true)
	_detail_box.vanished.connect(func() -> void: _detail_live = false)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 7)
	_detail_box.add_child(column)
	_d_kicker = HoloLabel.new("", 11, HoloStyle.COL_CYAN, "tracked")
	column.add_child(_d_kicker)
	_d_name = HoloLabel.new("", 22, HoloStyle.COL_WHITE, "title")
	_d_name.clip_text = true
	column.add_child(_d_name)
	var display := Display.new()
	display.custom_minimum_size = Vector2(0.0, BIG_ICON.y + 16.0)
	column.add_child(display)
	_d_icon = TextureRect.new()
	_d_icon.custom_minimum_size = BIG_ICON
	_d_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_d_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_d_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_d_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_d_icon.material = _icon_material(1.0, 0.0)
	display.add_child(_d_icon)
	var stats := GridContainer.new()
	stats.columns = 3
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_theme_constant_override("v_separation", 6)
	column.add_child(stats)
	for i in STAT_CELLS:
		var cell := VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		var caption := HoloLabel.new("", 9, HoloStyle.COL_TEXT_DIM, "tracked")
		var value := HoloLabel.new("", 15, HoloStyle.COL_WHITE, "bold")
		cell.add_child(caption)
		cell.add_child(value)
		stats.add_child(cell)
		_d_cells.append(cell)
		_d_caps.append(caption)
		_d_values.append(value)
	_d_tags = HoloLabel.new("", 10, HoloStyle.COL_LILAC, "tracked")
	_d_tags.autowrap = true
	column.add_child(_d_tags)
	_d_desc = HoloLabel.new("", 13, HoloStyle.COL_TEXT)
	_d_desc.autowrap = true
	_d_desc.chars_per_second = 420.0   # lange Beschreibungen sollen in gut einer Sekunde stehen
	column.add_child(_d_desc)
	var push := Control.new()
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(push)
	# Menü-Prüfung 2026-11-16: Status („✓ IN YOUR ARSENAL“) und Grund („NOT ENOUGH CREDITS – 1,000 CR SHORT“) standen in
	# der schmalen Preisspalte neben BUY (rund 197 breit) und endeten mit „…“. Jetzt eine eigene Zeile über Preis und
	# Knopf, über die ganze Breite der Akte, notfalls umbrechend; die Preisspalte zeigt immer PRICE und den Preis.
	_d_note = HoloLabel.new("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_d_note.autowrap = true
	_d_note.visible = false
	column.add_child(_d_note)
	var buy_row := HBoxContainer.new()
	buy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_row.add_theme_constant_override("separation", 12)
	column.add_child(buy_row)
	var price := VBoxContainer.new()
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.add_theme_constant_override("separation", 0)
	buy_row.add_child(price)
	_d_price_cap = HoloLabel.new("", 10, HoloStyle.COL_TEXT_DIM, "tracked")
	_d_price_cap.clip_text = true
	price.add_child(_d_price_cap)
	_d_price = HoloLabel.new("", 20, HoloStyle.COL_GOLD, "title")
	_d_price.clip_text = true
	price.add_child(_d_price)
	_buy = HoloButton.new("BUY  ▶", 15)
	_buy.name = "Buy"
	_buy.accent = true
	_buy.chamfer = true
	_buy.custom_minimum_size = Vector2(190.0, 38.0)
	_buy.press_sound = ""   # Kauf/Ablehnung spielen ihren eigenen Ton (weapon_solid / weapon_sell)
	_buy.pressed.connect(_buy_selected)
	_buy.gui_input.connect(_on_buy_input)
	buy_row.add_child(_buy)
	return _detail_box


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	var back_button := HoloButton.new("◀  BACK", 14)
	back_button.name = "Back"
	back_button.press_sound = ""   # _go_back spielt cancel – auch für Esc
	back_button.custom_minimum_size = Vector2(140.0, 32.0)
	back_button.pressed.connect(_go_back)
	row.add_child(back_button)
	_message = HoloLabel.new("", 12, HoloStyle.COL_TEXT_DIM, "tracked")
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_message.clip_text = true
	row.add_child(_message)
	return row


## Kennungen je Reiter und Spielphase; innerhalb eines Abschnitts nach Preis, gleich teure in der Reihenfolge des Katalogs
func _buckets() -> Dictionary:
	var out := {}
	for tab: String in TABS:
		var phases := {}
		for phase: String in Shop.PHASES:
			phases[phase] = []
		out[tab] = phases
	var rank := {}
	for weapon_id: String in Shop.catalogue():
		rank[weapon_id] = rank.size()
		(out[_group_of(weapon_id)][Shop.phase(weapon_id)] as Array).append(weapon_id)
	for tab: String in TABS:
		for phase: String in Shop.PHASES:
			var ids: Array = out[tab][phase]
			ids.sort_custom(func(a: String, b: String) -> bool:
				var pa := Shop.price(a)
				var pb := Shop.price(b)
				return pa < pb if pa != pb else int(rank[a]) < int(rank[b]))
	return out


static func _group_of(weapon_id: String) -> String:
	var entry: Dictionary = Weapons.WEAPONS.get(weapon_id, {})
	return "weapons" if str(entry.get("kind", "")) == "waffe" else "equipment"


## Erste Wahl beim Öffnen: das erste bezahlbare, noch nicht besessene Stück – das will man im Laden sehen; sonst das
## erste nicht besessene, sonst das erste Feld überhaupt
func _initial_pick() -> String:
	var first := ""
	var missing := ""
	for tab: String in TABS:
		for value: Variant in _order.get(tab, []):
			var weapon_id := str(value)
			if first == "":
				first = weapon_id
			if _owns(weapon_id):
				continue
			if missing == "":
				missing = weapon_id
			if not _profile.is_empty() and Profiles.weapon_problem(_profile, weapon_id) == "":
				return weapon_id
	return missing if missing != "" else first


static func _icon_material(solid: float, phase: float) -> ShaderMaterial:
	if _icon_shader == null:
		_icon_shader = Shader.new()
		_icon_shader.code = ICON_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _icon_shader
	mat.set_shader_parameter("solid", solid)
	mat.set_shader_parameter("phase", phase)
	return mat


# ==============================================================================
#  ZUSTAND
# ==============================================================================

func _owns(weapon_id: String) -> bool:
	return not _profile.is_empty() and Profiles.owns(_profile, weapon_id)


func _credits() -> int:
	return Stores.credits(buyer) if is_instance_valid(buyer) else 0


func _kicker() -> String:
	return "AGENT %02d   /   PERMANENT PURCHASE" % int(buyer.number) if is_instance_valid(buyer) else "PROCUREMENT DIVISION"


## Kopf, Felder, Zähler und BUY nach dem Profil
func _refresh_state(animate_credits: bool) -> void:
	if _profile.is_empty():
		_header_user.text = "NO USER SELECTED"
		_header_credits.text = "---- CR"
		_credits_shown = 0
	else:
		_header_user.text = "USER  " + str(_profile.get("display", ""))
		_roll_credits(_credits(), animate_credits)
	var owned := 0
	for weapon_id: String in _tiles:
		_style_tile(weapon_id)
		if _owns(weapon_id):
			owned += 1
	_owned_label.text = "OWNED  %d / %d" % [owned, _tiles.size()]
	if _selected != "":
		_update_buy()


func _style_tile(weapon_id: String) -> void:
	var owned := _owns(weapon_id)
	var status: HoloLabel = _tile_status[weapon_id]
	var icon: TextureRect = _tile_icons[weapon_id]
	if not _animating.has(weapon_id):
		(icon.material as ShaderMaterial).set_shader_parameter("solid", 1.0 if owned else 0.0)
	_style_tile_icon(weapon_id)
	if owned:
		status.text = "✓ OWNED"
		status.color = HoloStyle.COL_GREEN
		return
	var price := Shop.price(weapon_id)
	status.text = Kit.credits_text(price)
	# Ohne Nutzer gibt es kein „zu teuer“ – die Preise stehen neutral da
	var affordable := _profile.is_empty() or _credits() >= price
	status.color = HoloStyle.COL_GOLD if affordable else Color(HoloStyle.COL_RED, 0.85)


## Auswahl hervorheben, zu teure Artikel nur im ungewählten Zustand abblenden.
func _style_tile_icon(weapon_id: String) -> void:
	if not _tile_icons.has(weapon_id) or not _tiles.has(weapon_id):
		return
	var icon: TextureRect = _tile_icons[weapon_id]
	var picked := (_tiles[weapon_id] as HoloButton).button_pressed
	var mat := icon.material as ShaderMaterial
	mat.set_shader_parameter("wire_color", PICKED_WIRE if picked else WIRE_COLOR)
	var dim := not picked and not _owns(weapon_id) and not _profile.is_empty() and _credits() < Shop.price(weapon_id)
	icon.self_modulate = Color(1.0, 1.0, 1.0, 0.5 if dim else 1.0)


## Preis und BUY der Akte, darüber die Zeile mit Status bzw. Grund (_d_note, leer = ausgeblendet). _buy_reason = warum
## BUY aus ist (für den Klick auf den abgeschalteten Knopf).
func _update_buy() -> void:
	var weapon_id := _selected
	var price := Shop.price(weapon_id)
	_d_price_cap.color = HoloStyle.COL_TEXT_DIM
	_d_price_cap.text = "PRICE"
	_d_price.text = Kit.credits_text(price)
	if _profile.is_empty():
		_buy_reason = Profiles.ERR_NO_USER
		_set_note("NO USER SELECTED", HoloStyle.COL_TEXT_DIM)
		_d_price.color = HoloStyle.COL_TEXT_DIM
		_buy.text = "BUY"
		_buy.disabled = true
		return
	if _owns(weapon_id):
		_buy_reason = Profiles.ERR_OWNED
		_set_note("✓ IN YOUR ARSENAL", HoloStyle.COL_GREEN)
		_d_price.color = HoloStyle.COL_TEXT_DIM
		_buy.text = "OWNED"
		_buy.disabled = true
		return
	_buy_reason = Stores.problem(buyer, weapon_id) if _waiting_for == "" else "AWAITING CONFIRMATION"
	if _buy_reason == "":
		_set_note("EQUIP NOW + UNLOCK" if Stores.fits(buyer, weapon_id) else "PROFILE ONLY · NO FREE SLOT OR ALREADY CARRIED", HoloStyle.COL_CYAN)
		_d_price.color = HoloStyle.COL_GOLD
		_buy.text = "BUY  ▶"
		_buy.disabled = false
	else:
		_set_note(_reason_text(_buy_reason, weapon_id), HoloStyle.COL_RED)
		_d_price.color = Color(HoloStyle.COL_RED, 0.9)
		_buy.text = "BUY"
		_buy.disabled = true


func _set_note(text: String, color: Color) -> void:
	_d_note.color = color
	_d_note.text = text
	_d_note.visible = text != ""


func _reason_text(why: String, weapon_id: String) -> String:
	match why:
		Profiles.ERR_CREDITS:
			return "NOT ENOUGH CREDITS – %s SHORT" % Kit.credits_text(maxi(Shop.price(weapon_id) - _credits(), 0))
		Profiles.ERR_OWNED:
			return "%s IS ALREADY IN YOUR ARSENAL" % Weapons.display_name(weapon_id).to_upper()
		Profiles.ERR_NO_USER:
			return "NO USER – CHOOSE A USER IN THE MAIN MENU"
		Profiles.ERR_SAVE:
			return "SAVE FAILED – NOTHING WAS CHARGED"
	return why


func _roll_credits(target: int, animate: bool) -> void:
	if _credit_tween != null and _credit_tween.is_valid():
		_credit_tween.kill()
	if not animate or not is_inside_tree() or target == _credits_shown:
		_show_credit_value(float(target))
		return
	_credit_tween = create_tween()
	_credit_tween.tween_method(_show_credit_value, float(_credits_shown), float(target), CREDIT_ROLL) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _show_credit_value(value: float) -> void:
	_credits_shown = roundi(value)
	_header_credits.text = Kit.credits_text(_credits_shown)


# ==============================================================================
#  WAHL UND AKTE
# ==============================================================================

func _set_tab(tab: String, stagger := true) -> void:
	if not _lists.has(tab):
		return
	var changed := tab != _tab
	_tab = tab
	for key: String in _lists:
		(_lists[key] as HoloList).visible = key == tab
	var button: HoloButton = _tab_buttons[tab]
	if not button.button_pressed:
		button.button_pressed = true
	if not changed or not stagger:
		return
	(_lists[tab] as HoloList).scroll_vertical = 0
	# Der Projektor baut das andere Lager neu auf – Feld für Feld
	var t := 0.0
	for weapon_id: String in _order[tab]:
		(_tiles[weapon_id] as HoloButton).appear(t)
		t += TILE_STAGGER
	if _group_of(_selected) != tab:
		var order: Array = _order[tab]
		if not order.is_empty():
			_select(str(order[0]))
	_focus_selected()


func _on_tile_focus(weapon_id: String) -> void:
	# Fokus durch einen Mausklick: der Klick hat nur gewählt – sein pressed (beim Loslassen) springt noch nicht zu BUY
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_click_pick = weapon_id
	_select(weapon_id)


func _on_tile_pressed(weapon_id: String) -> void:
	if _click_pick == weapon_id:
		_click_pick = ""
		return
	_click_pick = ""
	if weapon_id != _selected:
		_select(weapon_id)
		return
	# Zweites Mal auf das gewählte Feld: weiter zu BUY (oder gleich sagen, warum es nicht geht)
	if not _buy.disabled:
		_buy.grab_focus()
	else:
		_refuse(_buy_reason)


func _select(weapon_id: String, retype := true) -> void:
	if not _tiles.has(weapon_id):
		return
	var tile: HoloButton = _tiles[weapon_id]
	if not tile.button_pressed:
		tile.button_pressed = true
	if weapon_id == _selected:
		return
	_selected = weapon_id
	_show_detail(weapon_id, retype)


func _focus_selected() -> void:
	if _closing or not is_inside_tree() or not _tiles.has(_selected):
		return
	var tile: HoloButton = _tiles[_selected]
	if tile.is_visible_in_tree():
		tile.grab_focus()


func _show_detail(weapon_id: String, retype: bool) -> void:
	# Neu eintippen nur, wenn die Akte schon steht – vorher tippt sie ohnehin beim Aufbau
	var again := retype and _detail_live
	var entry: Dictionary = Weapons.WEAPONS.get(weapon_id, {})
	var kind := "BELT ITEM" if Weapons.is_item(weapon_id) else ("WEAPON" if str(entry.get("kind", "")) == "waffe" else "EQUIPMENT")
	_put(_d_kicker, "%s  ·  %s" % [kind, PHASE_TITLES.get(Shop.phase(weapon_id), "")], again)
	_put(_d_name, Weapons.display_name(weapon_id).to_upper(), again)
	_d_icon.texture = TextureLoader.load_texture(Weapons.icon_path(weapon_id))
	if not _animating.has(weapon_id):
		(_d_icon.material as ShaderMaterial).set_shader_parameter("solid", 1.0 if _owns(weapon_id) else 0.0)
	var pairs := stat_pairs(weapon_id)
	for i in _d_cells.size():
		var on := i < pairs.size()
		_d_cells[i].visible = on
		if on:
			var pair: Array = pairs[i]
			_put(_d_caps[i], str(pair[0]), again)
			_put(_d_values[i], str(pair[1]), again)
	var tags := stat_tags(weapon_id)
	_d_tags.visible = not tags.is_empty()
	_put(_d_tags, "  ·  ".join(PackedStringArray(tags)), again)
	_put(_d_desc, Weapons.description(weapon_id), again)
	_update_buy()


static func _put(label: HoloLabel, text: String, retype: bool) -> void:
	if retype:
		label.set_text(text, true)
	else:
		label.text = text


# ==============================================================================
#  KAUFEN
# ==============================================================================

func _buy_selected() -> void:
	if _closing or _selected == "" or _waiting_for != "":
		return
	var weapon_id := _selected
	var why := Stores.problem(buyer, weapon_id)
	if why != "":
		_refuse(why)
		return
	var cmd := Command.make(int(buyer.owner_player), Command.BUY, [buyer])
	cmd.arg = weapon_id
	if Commands.forward:
		var wallets := Stores.Labs.net_wallets()
		if wallets == null:
			_refuse("NO CONNECTION")
			return
	var result := Commands.execute(cmd)
	if result.get("branch") == "forwarded":
		Stores.Labs.net_wallets().call("order_item", buyer, weapon_id)
		_waiting_for = weapon_id
		_deadline = Time.get_ticks_msec() + 8000
		_update_buy()
		return
	_purchase_result(weapon_id, result)


func _on_booked(booking: Dictionary, result: Dictionary) -> void:
	if booking.get("k") == Profiles.BOOK_BUY and booking.get("weapon") == _waiting_for:
		_purchase_result(_waiting_for, result)


func _purchase_result(weapon_id: String, result: Dictionary) -> void:
	_waiting_for = ""
	if not result.get("ok", false):
		_refresh_state(false)
		_refuse(str(result.get("why", "PURCHASE FAILED")))
		return
	var stats: Dictionary = WeaponStats.STATS.get(weapon_id, {})
	var wire := str(stats.get("kind", "")) in WIRE_KINDS
	HoloSounds.play(HoloSounds.WEAPON_WIRE if wire else HoloSounds.WEAPON_SOLID)
	_solidify(weapon_id)
	_refresh_state(true)
	# ASCII-Minus wie agent_mods.gd: jede Schrift des Spiels hat es
	var status := "EQUIPPED" if result.get("issued", false) else "UNLOCKED FOR BRIEFING"
	_flash("%s  ·  %s   %s" % [status, Weapons.display_name(weapon_id).to_upper(), Kit.credits_text(-Shop.price(weapon_id))],
		HoloStyle.COL_GREEN)
	purchased.emit(weapon_id)
	credits_changed.emit(_credits())
	_focus_selected()   # BUY ist jetzt aus – der Fokus gehört wieder ins Raster


## Das Drahtmodell verfestigt sich (Feld und, solange gewählt, die Akte)
func _solidify(weapon_id: String) -> void:
	var tile_mat := (_tile_icons[weapon_id] as TextureRect).material as ShaderMaterial
	var detail_mat := _d_icon.material as ShaderMaterial
	if not is_inside_tree():
		tile_mat.set_shader_parameter("solid", 1.0)
		return
	_animating[weapon_id] = true
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		tile_mat.set_shader_parameter("solid", v)
		if _selected == weapon_id:
			detail_mat.set_shader_parameter("solid", v), 0.0, 1.0, SOLIDIFY_TIME) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.finished.connect(func() -> void:
		_animating.erase(weapon_id)
		tile_mat.set_shader_parameter("solid", 1.0 if _owns(weapon_id) else 0.0))


## Ablehnung: weapon_sell.wav, Grund in der Fußzeile, Guthaben blinkt rot
func _refuse(why: String) -> void:
	HoloSounds.play(HoloSounds.WEAPON_SELL)
	_flash(_reason_text(why, _selected), HoloStyle.COL_RED)
	if is_inside_tree() and not _profile.is_empty():
		var tween := create_tween()
		tween.tween_property(_header_credits, "color", HoloStyle.COL_GOLD, 0.55).from(HoloStyle.COL_RED)


## Klick oder Enter auf den ABGESCHALTETEN BUY-Knopf (BaseButton meldet dann kein pressed) – sagen, warum nicht
func _on_buy_input(event: InputEvent) -> void:
	if not _buy.disabled or not _buy.has_appeared():
		return
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if click or event.is_action_pressed("ui_accept"):
		_refuse(_buy_reason)


func _flash(text: String, color: Color) -> void:
	_message.color = color
	_message.set_text(text, true)
	_flash_left = FLASH_TIME


# ==============================================================================
#  ABLAUF
# ==============================================================================

## Die Felder des sichtbaren Lagers schneller staffeln als appear_all (siehe TILE_STAGGER). Erst wenn der Kasten
## darum aufgebaut wird – ein Feld vor seinem Kasten wäre unsichtbar (Inhalt blendet erst nach dem Rahmen ein).
func _restagger() -> void:
	if _catalog_box == null or not is_instance_valid(_catalog_box):
		return
	var frame: HoloFrame = _catalog_box.holo_frame()
	if frame.state == HoloFrame.State.IDLE or frame.state == HoloFrame.State.HIDDEN \
			or frame.state == HoloFrame.State.VANISHING:
		return
	var t := 0.0 if frame.state == HoloFrame.State.SHOWN else maxf(frame.duration() - frame.t, 0.0)
	for tab: String in TABS:
		(_tab_buttons[tab] as HoloButton).appear(t)
		t += TAB_STAGGER
	for weapon_id: String in _order[_tab]:
		(_tiles[weapon_id] as HoloButton).appear(t)
		t += TILE_STAGGER


func _process(delta: float) -> void:
	if _waiting_for != "" and Time.get_ticks_msec() >= _deadline:
		_purchase_result(_waiting_for, {"ok": false, "why": "PURCHASE NOT CONFIRMED"})
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_message.text = ""
	if _clock_gap != null:
		var w := _clock_width()
		if absf(w - _clock_gap.custom_minimum_size.x) > 0.5:
			_clock_gap.custom_minimum_size = Vector2(w, 0.0)


## Platz für die Uhr der Bühne links neben dem Kopf (0, wenn die Bühne keine zeigt)
func _clock_width() -> float:
	if _stage == null or not is_instance_valid(_stage) or not _stage.has_method("clock_area"):
		return 0.0
	var area: Rect2 = _stage.call("clock_area")
	if area.size.x <= 0.0:
		return 0.0
	return maxf(area.end.x + GAP - MARGIN_X, 0.0)


## Ist diese Seite die gezeigte? Eine Seite, die die Bühne gerade wegklappt, nimmt kein Esc/Tab mehr an.
func _is_current() -> bool:
	if _own_stage or _stage == null or not is_instance_valid(_stage) or not _stage.has_method("current_page"):
		return true
	var current: Control = _stage.call("current_page")
	return current == null or current == self or current.is_ancestor_of(self)


func _input(event: InputEvent) -> void:
	if not _built or _closing or not is_visible_in_tree() or not _is_current():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			var next := TABS[(TABS.find(_tab) + 1) % TABS.size()] as String
			HoloSounds.play(HoloSounds.BUTTON)
			_set_tab(next, true)


func _go_back() -> void:
	if _closing:
		return
	_closing = true
	HoloSounds.play(HoloSounds.CANCEL)
	back.emit()


# ==============================================================================
#  KAMPFWERTE (statisch – auch fürs Briefing)
# ==============================================================================

## Die wichtigsten Kampfwerte als [[CAPTION, Wert], …]: Wirkung, Reichweite, Radius, Dauer, Zünder, Munition, Takt,
## Magazin, Nachladen – in dieser Rangfolge, höchstens STAT_CELLS. Unbekannte Kennung: [].
static func stat_pairs(weapon_id: String) -> Array:
	var s: Dictionary = WeaponStats.STATS.get(weapon_id, {})
	if s.is_empty():
		return []
	var kind := str(s.get("kind", ""))
	var damage := float(s.get("damage", 0.0))
	var out: Array = []
	match kind:
		"heal":
			out.append(["HEALS", "%s HP" % _num(damage)])
		"timebubble":   # Chromotap (time_bubbles.gd, seit 2026-10-19 statt des Lebenssaugers)
			out.append(["EFFECT", "TIME BUBBLE"])
		"lance", "flame":
			out.append(["DAMAGE", "%s/S" % _num(damage)])
		"satellite":
			out.append(["DAMAGE", "%s ×%d" % [_num(damage), int(s.get("strikes", 1))]])
		"persuade":
			out.append(["CONVERTS", "ALL FACTIONS" if bool(s.get("police", false)) else "CIVILIANS"])
		"shove":
			var shove: Dictionary = s.get("shove", {})
			out.append(["PUSH", "%s M/S" % _num(float(shove.get("speed", 0.0)))])
		"disrupt":
			out.append(["EFFECT", "FREES CONVERTS"])
		"disguise":
			out.append(["EFFECT", "BODY CLONE"])
		"dissolve":
			out.append(["EFFECT", "DISSOLVES"])
		"stasis":
			out.append(["EFFECT", "SLOWS TIME"])
		"displace":
			out.append(["EFFECT", "SHIELD DOME"])
		"grenade":
			var payload := str(s.get("payload", ""))
			if payload == "knockout":
				out.append(["EFFECT", "KNOCKOUT"])
			elif payload == "psycho":
				out.append(["EFFECT", "FRENZY"])
			elif damage > 0.0:
				out.append(["DAMAGE", _num(damage)])
		_:
			if damage > 0.0:
				out.append(["DAMAGE", _num(damage)])
	if s.has("range"):
		if kind in WeaponStats.TOUCH_KINDS:
			out.append(["REACH", "TOUCH"])
		else:
			out.append(["RANGE", "%s M" % _num(float(s["range"]))])
	if s.has("radius"):
		out.append(["RADIUS", "%s M" % _num(float(s["radius"]))])
	if s.has("duration"):
		# Clone Shield: duration 0 = Tarnung hält bis zum feindlichen Treffer
		if kind == "disguise" and float(s["duration"]) <= 0.0:
			out.append(["DURATION", "UNTIL HIT"])
		else:
			out.append(["DURATION", "%s S" % _num(float(s["duration"]))])
	if s.has("fuse"):
		out.append(["FUSE", "%s S" % _num(float(s["fuse"]))])
	elif kind == "remote":
		out.append(["FUSE", "REMOTE"])   # Remote Explosive (2026-10-19): kein Zeitzünder, der Rechtsklick zündet
	var ammo := int(s.get("ammo", 0))
	out.append(["AMMO" if kind in GUN_KINDS else "CHARGES", str(ammo) if ammo > 0 else "UNLIMITED"])
	var interval := float(s.get("interval", 0.0))
	if interval > 0.0:
		if interval < 1.0:
			out.append(["RATE", "%s/S" % _num(1.0 / interval)])
		else:
			out.append(["CYCLE", "%s S" % _num(interval)])
	var mag := int(s.get("mag", 0))
	if mag > 1:
		out.append(["MAGAZINE", str(mag)])
		if s.has("reload"):
			out.append(["RELOAD", "%s S" % _num(float(s["reload"]))])
	return out.slice(0, STAT_CELLS)


static func stat_line(weapon_id: String) -> String:
	var parts := PackedStringArray()
	for pair: Variant in stat_pairs(weapon_id):
		var entry: Array = pair
		parts.append("%s %s" % [entry[0], entry[1]])
	return "  ·  ".join(parts)


## Besonderheiten, die keine Zahl sind (Durchschlag, Visier, Laden, lautlos, Scanner …)
static func stat_tags(weapon_id: String) -> Array:
	var s: Dictionary = WeaponStats.STATS.get(weapon_id, {})
	var tags: Array = []
	if Weapons.is_item(weapon_id):
		tags.append("BELT ITEM")
	if int(s.get("pierce", 0)) > 1:
		tags.append("PIERCES %d" % int(s["pierce"]))
	if bool(s.get("precision", false)):
		tags.append("HEADSHOTS")
	if bool(s.get("sight", false)):
		tags.append("LASER SIGHT")
	if s.has("charge"):
		tags.append("CHARGE SHOT")
	if int(s.get("chain", 0)) > 0:
		tags.append("CHAIN ×%d" % int(s["chain"]))
	if s.get("shove") is Dictionary and bool((s["shove"] as Dictionary).get("disarm", false)):
		tags.append("DISARMS")
	if bool(s.get("silent", false)):
		tags.append("SILENT")
	if bool(s.get("concealed", false)):
		tags.append("SCANNER-PROOF")
	if bool(s.get("police", false)):
		tags.append("CONVERTS POLICE")
	if bool(s.get("passive", false)):
		tags.append("SELF-ACTIVATING")
	if float(s.get("car_factor", 1.0)) < 0.2:
		tags.append("WEAK VS VEHICLES")
	if bool(s.get("auto", false)) and float(s.get("interval", 1.0)) < 0.5:
		tags.append("FULL AUTO")
	if String(s.get("kind", "")) == "timebubble":   # Chromotap: Zeitlupe für ALLE darin, auch die eigenen Agenten und Raketen
		tags.append("SLOWS ALL INSIDE")
	if String(s.get("kind", "")) == "remote":   # Remote Explosive (remote_bombs.gd): haftet, Fernzündung, lässt sich entfernen
		tags.append("STICKS TO SURFACES")
		tags.append("REMOTE DETONATION")
		tags.append("CAN BE REMOVED")
	return tags


## Zahl ohne überflüssiges Komma: 95, 1.6, 9.1
static func _num(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return "%.1f" % value
