extends Control
## profile_select.gd – NUTZERWAHL vor dem Hauptmenü (Nutzerwunsch 2026-10-05: „Eine USER-Auswahl im Menü, damit sich das
## Spiel je Nutzer merkt: meinen Missionsfortschritt, meine erworbenen Waffen und die Modifikationen meiner Agenten“).
## Eine Seite auf der Holo-Bühne des Hauptmenüs (main_menu.gd): Sie kommt zuerst, wenn kein gültiges Profil aktiv ist,
## und über SWITCH USER.
##
## Links die Nutzer (Name, Guthaben, gewonnene Missionen x / y, zuletzt gespielt) und „+ NEW USER“, rechts eine Karte,
## die je nach Lage etwas anderes zeigt – und dabei vom Projektor NEU AUFGEBAUT wird (holo_stage.appear_all):
##   profile  die Akte des gewählten Nutzers (Guthaben, Siege, Kampagnen, Daten) mit DELETE und CONTINUE ▶;
##   new      Namenseingabe mit Prüfung auf dem Schirm (Profiles.name_problem: leer, zu lang, Zeichen, vergeben);
##   delete   Rückfrage. Gelöscht wird nie still: Profiles.delete legt eine .deleted-Sicherung an.
## Die Seite wählt nur – chosen(id) meldet den Nutzer, das Menü macht ihn aktiv (Profiles.set_active). Ein neuer Nutzer
## ist sofort gewählt.
##
## Tastatur: ↑/↓ durch die Liste, Enter = CONTINUE (bzw. + NEW USER öffnen), Entf = DELETE, Esc = Rückfrage/Eingabe
## abbrechen, sonst zurück (nur wenn schon ein Nutzer aktiv war). Esc wird in _input abgefangen – das Eingabefeld
## schluckte es sonst.
##
## ÖFFENTLICH
##   signal chosen(profile_id: String)
##   signal back                     nur mit can_back (SWITCH USER bei aktivem Nutzer)
##   signal quit_requested           QUIT (die erste Seite muss das Spiel beenden können)
##   func setup(options: Dictionary) -> void
##        can_back: bool, focus: Profilkennung mit dem Fokus, total: Zahl der Missionen (für „x / y“),
##        chains: {Kampagne: Profiles.campaign_missions(…)} für die Kampagnenzeilen, stage: die HoloStage
##   func focus_default() -> void    Fokus setzen (erst im Baum möglich – das Menü ruft es nach show_page)

signal chosen(profile_id: String)
signal back
signal quit_requested

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloList = preload("res://scripts/ui/holo/holo_list.gd")
const HoloEntry = preload("res://scripts/ui/holo/holo_entry.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Shop = preload("res://scripts/data/shop.gd")

const ROW_H := 54.0
const LIST_RATIO := 0.9
const NEW_INDEX := -1             # „+ NEW USER“ in der Liste

var _stage: HoloStage = null
var _can_back := false
var _total := 0
var _chains := {}
var _profiles: Array[Dictionary] = []   # Profiles.list()
var _loaded := {}                      # id -> volles Profil (für die Akte, einmal gelesen)
var _focus_id := ""
var _focus_index := 0
var _mode := ""                        # "profile" | "new" | "delete"
var _shown := -2
var _done := false

var _list: HoloList
var _list_head: HoloLabel
var _buttons: Array[HoloButton] = []   # Profile, zuletzt + NEW USER
var _card: HoloBox
var _card_body: VBoxContainer
var _back_button: HoloButton

# Karte "profile"
var _c_kicker: HoloLabel
var _c_name: HoloLabel
var _c_facts: GridContainer
var _c_delete: HoloButton
var _c_go: HoloButton
# Karte "new"
var _entry: HoloEntry
var _problem: HoloLabel
var _create: HoloButton
# Karte "delete"
var _delete_id := ""
var _cancel: HoloButton


func _init() -> void:
	name = "ProfileSelect"


func setup(options: Dictionary) -> void:
	_can_back = bool(options.get("can_back", false))
	_focus_id = str(options.get("focus", ""))
	_total = int(options.get("total", 0))
	_chains = options.get("chains", {}) if options.get("chains") is Dictionary else {}
	_stage = options.get("stage") as HoloStage
	_profiles = Profiles.list()
	_focus_index = _index_of(_focus_id)
	_build()
	if _profiles.is_empty():
		_set_mode("new", false)
	else:
		_set_mode("profile", false)
		_show_profile(_focus_index)


func _index_of(id: String) -> int:
	for i in _profiles.size():
		if str(_profiles[i]["id"]) == id:
			return i
	return 0 if not _profiles.is_empty() else NEW_INDEX


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build() -> void:
	var column := Kit.page_frame(self)
	column.add_child(Kit.header_box("NEURAL LINK  ·  OPERATOR AUTHENTICATION", "SELECT USER", HoloStyle.COL_WHITE,
		"Every user keeps their own credits, weapons, agent upgrades and mission progress."))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)

	var list_box := HoloBox.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.size_flags_stretch_ratio = LIST_RATIO
	body.add_child(list_box)
	var list_column := VBoxContainer.new()
	list_column.add_theme_constant_override("separation", 8)
	list_box.add_child(list_column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	list_column.add_child(head)
	_list_head = Kit.make_label("", 11, HoloStyle.COL_LILAC, "tracked")
	head.add_child(_list_head)
	head.add_child(Kit.Rule.new(Color(HoloStyle.COL_LILAC, 0.35)))
	_list = HoloList.new(6)
	list_column.add_child(_list)
	_fill_list()

	_card = HoloBox.new()
	_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card.fill_alpha = 0.62
	_card.chamfer = true
	body.add_child(_card)
	_card_body = VBoxContainer.new()
	_card_body.add_theme_constant_override("separation", 8)
	_card.add_child(_card_body)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	_back_button = HoloButton.new("◀  BACK", 14)
	_back_button.press_sound = HoloSounds.CANCEL
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.custom_minimum_size = Vector2(150.0, 36.0)
	_back_button.visible = _can_back
	_back_button.pressed.connect(_go_back)
	footer.add_child(_back_button)
	footer.add_child(Kit.spacer(false))
	var quit := HoloButton.new("QUIT", 14)
	quit.press_sound = HoloSounds.CANCEL
	quit.focus_mode = Control.FOCUS_NONE
	quit.custom_minimum_size = Vector2(130.0, 36.0)
	quit.pressed.connect(func() -> void:
		if not _done:
			_done = true
			quit_requested.emit())
	footer.add_child(quit)


## Liste (neu) füllen: ein Knopf je Nutzer, am Ende + NEW USER
func _fill_list() -> void:
	_list.clear_items()
	_buttons.clear()
	_list_head.text = "USERS ON FILE  ·  %d" % _profiles.size()
	for i in _profiles.size():
		_list.add_item(_profile_button(i))
	var add := HoloButton.new("+  NEW USER", 15)
	add.align = HORIZONTAL_ALIGNMENT_LEFT
	add.custom_minimum_size = Vector2(0.0, 42.0)
	add.focus_entered.connect(_on_focus.bind(NEW_INDEX))
	add.pressed.connect(func() -> void: _set_mode("new"))
	_list.add_item(add)
	_buttons.append(add)


func _profile_button(i: int) -> HoloButton:
	var info: Dictionary = _profiles[i]
	var button := HoloButton.new("", 15)
	button.custom_minimum_size = Vector2(0.0, ROW_H)
	if str(info["id"]) == Profiles.active_id():
		button.accent = true   # der gerade angemeldete Nutzer (SWITCH USER)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14.0
	box.offset_right = -14.0
	box.offset_top = 6.0
	box.offset_bottom = -6.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	top.add_child(Kit.clip_label(str(info["display"]), 16, HoloStyle.COL_WHITE, "title"))
	top.add_child(Kit.make_label(Kit.credits_text(int(info["credits"])), 13, HoloStyle.COL_GOLD, "bold"))
	box.add_child(Kit.clip_label("WON %d / %d  ·  LAST PLAYED %s" % [int(info["wins"]), _total,
		Kit.when_text(int(info["last_played"]))], 10, HoloStyle.COL_TEXT_DIM, "tracked"))
	button.focus_entered.connect(_on_focus.bind(i))
	button.pressed.connect(_continue.bind(i))
	_buttons.append(button)
	return button


# ==============================================================================
#  KARTE RECHTS
# ==============================================================================

## Karte umbauen und vom Projektor neu zeichnen lassen. animate = false beim ersten Aufbau (dann baut die Bühne die
## ganze Seite gestaffelt auf).
func _set_mode(mode: String, animate := true) -> void:
	# Schon bei der Namenseingabe (erneuter Klick auf + NEW USER / CONTINUE): Karte NICHT neu bauen,
	# sonst wäre der getippte Name weg – nur den Fokus zurück ins Feld
	if mode == "new" and _mode == "new" and _entry != null:
		if is_inside_tree():
			_entry.grab_focus()
		return
	_mode = mode
	_shown = -2
	for child: Node in _card_body.get_children():
		_card_body.remove_child(child)
		child.queue_free()
	_c_kicker = null
	_c_name = null
	_c_facts = null
	_entry = null
	_problem = null
	match mode:
		"new":
			_build_new_card()
		"delete":
			_build_delete_card()
		_:
			_build_profile_card()
	# Während der Eingabe holt das Überfahren der Liste NICHT den Fokus – sonst tippte man ins Leere
	for button: HoloButton in _buttons:
		button.focus_on_hover = mode == "profile"
	if animate and _stage != null and is_inside_tree():
		_stage.appear_all(_card, 0.0)
	if is_inside_tree():
		_focus_for_mode()


func _focus_for_mode() -> void:
	match _mode:
		"new":
			if _entry != null:
				_entry.grab_focus()
		"delete":
			if _cancel != null:
				_cancel.grab_focus()
		_:
			if not _buttons.is_empty():
				var i := _focus_index if _focus_index >= 0 else _buttons.size() - 1
				_buttons[clampi(i, 0, _buttons.size() - 1)].grab_focus()


func _build_profile_card() -> void:
	_c_kicker = Kit.make_label("USER FILE", 11, HoloStyle.COL_CYAN, "tracked")
	_card_body.add_child(_c_kicker)
	_c_name = Kit.clip_label("", 28, HoloStyle.COL_WHITE, "title")
	_card_body.add_child(_c_name)
	_card_body.add_child(Kit.Rule.new())
	_c_facts = GridContainer.new()
	_c_facts.columns = 2
	_c_facts.add_theme_constant_override("h_separation", 24)
	_c_facts.add_theme_constant_override("v_separation", 5)
	_card_body.add_child(_c_facts)
	_card_body.add_child(Kit.spacer())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_card_body.add_child(actions)
	_c_delete = HoloButton.new("DELETE", 13)
	_c_delete.focus_mode = Control.FOCUS_NONE   # Tastatur bleibt in der Liste: Entf
	_c_delete.text_color = HoloStyle.COL_RED
	_c_delete.custom_minimum_size = Vector2(120.0, 36.0)
	_c_delete.pressed.connect(func() -> void:
		if _focus_index >= 0:
			_ask_delete(_focus_index))
	actions.add_child(_c_delete)
	actions.add_child(Kit.spacer(false))
	_c_go = HoloButton.new("CONTINUE  ▶", 15)
	_c_go.accent = true
	_c_go.chamfer = true
	_c_go.focus_mode = Control.FOCUS_NONE
	_c_go.custom_minimum_size = Vector2(220.0, 38.0)
	_c_go.pressed.connect(func() -> void:
		if _focus_index >= 0:
			_continue(_focus_index)
		else:
			_set_mode("new"))
	actions.add_child(_c_go)


## Akte eines Nutzers (index NEW_INDEX: Vorschau auf + NEW USER)
func _show_profile(index: int) -> void:
	if _mode != "profile" or index == _shown or _c_name == null:
		return
	_shown = index
	for child: Node in _c_facts.get_children():
		_c_facts.remove_child(child)
		child.queue_free()
	if index < 0 or index >= _profiles.size():
		Kit.retext(_c_kicker, "NEW USER")
		Kit.retext(_c_name, "+ NEW USER")
		_fact("STARTING CREDITS", Kit.credits_text(Shop.START_CREDITS), HoloStyle.COL_GOLD)
		_fact("SQUAD", "FOUR AGENTS, STANDARD WEAPONS")
		_fact("UPGRADES", "NONE YET")
		_c_delete.visible = false
		_c_go.text = "CREATE USER  ▶"
		return
	var info: Dictionary = _profiles[index]
	var id := str(info["id"])
	var profile := _profile(id)
	Kit.retext(_c_kicker, "USER FILE  ·  ACTIVE" if id == Profiles.active_id() else "USER FILE")
	Kit.retext(_c_name, str(info["display"]))
	_fact("CREDITS", Kit.credits_text(int(info["credits"])), HoloStyle.COL_GOLD)
	_fact("MISSIONS WON", "%d / %d" % [int(info["wins"]), _total])
	for key: String in PlayerFaction.CAMPAIGN_KEYS:
		var chain: Array = _chains.get(key, []) if _chains.get(key) is Array else []
		var progress := Profiles.campaign_progress(profile, key, chain) if not chain.is_empty() else {"done": 0, "total": 0}
		var text := "%d / %d" % [int(progress["done"]), int(progress["total"])]
		if bool(progress.get("complete", false)):
			text += "  ·  COMPLETE"
		_fact(PlayerFaction.campaign_title(key), text, PlayerFaction.color(key))
	if not profile.is_empty():
		var owned: Array = profile.get("owned", []) if profile.get("owned") is Array else []
		_fact("WEAPONS OWNED", "%d / %d" % [owned.size(), Shop.catalogue().size()])
		_fact("AGENT UPGRADES", "%d / %d" % [Kit.mod_total(profile), Kit.mod_max()])
	_fact("LAST PLAYED", Kit.when_text(int(info["last_played"])))
	_fact("CREATED", Kit.when_text(int(info["created"])))
	_c_delete.visible = true
	_c_go.text = "CONTINUE  ▶"


func _fact(caption: String, value: String, color := HoloStyle.COL_WHITE) -> void:
	_c_facts.add_child(Kit.make_label(caption, 11, HoloStyle.COL_TEXT_DIM, "tracked"))
	_c_facts.add_child(Kit.make_label(value, 13, color, "bold"))


func _profile(id: String) -> Dictionary:
	if not _loaded.has(id):
		_loaded[id] = Profiles.load(id)
	return _loaded[id]


func _build_new_card() -> void:
	_card_body.add_child(Kit.make_label("NEW USER", 11, HoloStyle.COL_CYAN, "tracked"))
	_card_body.add_child(Kit.clip_label("ENTER YOUR NAME", 24, HoloStyle.COL_WHITE, "title"))
	_card_body.add_child(Kit.body_label("Up to %d characters: letters, digits, space and - _ ." % Profiles.DISPLAY_MAX,
		12, HoloStyle.COL_TEXT_DIM))
	_entry = HoloEntry.new("NAME", Profiles.DISPLAY_MAX)
	_entry.custom_minimum_size = Vector2(280.0, 0.0)
	_entry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_entry.text_changed.connect(_on_name_changed)
	_entry.text_submitted.connect(func(_text: String) -> void: _create_user())
	_card_body.add_child(_entry)
	_problem = Kit.make_label("", 11, HoloStyle.COL_TEXT_DIM, "tracked")
	_card_body.add_child(_problem)
	_card_body.add_child(Kit.Rule.new())
	_card_body.add_child(Kit.body_label("You start with %s, four agents and their standard weapons. Earn credits on missions, buy weapons in the ARMOURY and upgrade your agents in a CYBER LAB in the city." % Kit.credits_text(Shop.START_CREDITS), 13))
	_card_body.add_child(Kit.spacer())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	_card_body.add_child(actions)
	if not _profiles.is_empty():
		var cancel := HoloButton.new("CANCEL", 13)
		cancel.press_sound = HoloSounds.CANCEL
		cancel.focus_mode = Control.FOCUS_NONE
		cancel.custom_minimum_size = Vector2(120.0, 36.0)
		cancel.pressed.connect(_cancel_mode)
		actions.add_child(cancel)
	actions.add_child(Kit.spacer(false))
	_create = HoloButton.new("CREATE USER  ▶", 15)
	_create.accent = true
	_create.chamfer = true
	_create.press_sound = ""   # _create_user spielt Bestätigung oder Fehler
	_create.focus_mode = Control.FOCUS_NONE
	_create.custom_minimum_size = Vector2(220.0, 38.0)
	_create.pressed.connect(_create_user)
	actions.add_child(_create)
	_on_name_changed("")


func _build_delete_card() -> void:
	var info: Dictionary = _profiles[_focus_index] if _focus_index >= 0 and _focus_index < _profiles.size() else {}
	_delete_id = str(info.get("id", ""))
	_card_body.add_child(Kit.make_label("DELETE USER", 11, HoloStyle.COL_RED, "tracked"))
	_card_body.add_child(Kit.clip_label(str(info.get("display", "")), 28, HoloStyle.COL_RED, "title"))
	_card_body.add_child(Kit.Rule.new(Color(HoloStyle.COL_RED, 0.45)))
	_card_body.add_child(Kit.body_label("Credits, weapons, agent upgrades and the mission progress of this user are removed from the game. A backup copy stays in the profiles folder.", 13))
	_card_body.add_child(Kit.spacer())
	var actions := HoloButton.new("CANCEL", 13)
	actions.press_sound = HoloSounds.CANCEL
	actions.custom_minimum_size = Vector2(140.0, 36.0)
	actions.pressed.connect(_cancel_mode)
	_cancel = actions
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_card_body.add_child(row)
	row.add_child(actions)
	row.add_child(Kit.spacer(false))
	var confirm := HoloButton.new("DELETE USER", 15)
	confirm.accent = HoloStyle.COL_RED
	confirm.text_color = HoloStyle.COL_RED
	confirm.custom_minimum_size = Vector2(200.0, 38.0)
	confirm.pressed.connect(_delete_confirmed)
	row.add_child(confirm)


# ==============================================================================
#  ABLÄUFE
# ==============================================================================

func focus_default() -> void:
	_focus_for_mode()


func _on_focus(index: int) -> void:
	_focus_index = index
	if _mode == "profile":
		_show_profile(index)


func _continue(index: int) -> void:
	if _done:
		return
	if _mode != "profile":
		# Klick auf einen Nutzer während Eingabe/Rückfrage: zurück zu dessen Akte statt ihn sofort zu wählen
		if index >= 0 and index < _profiles.size():
			_focus_index = index
			_cancel_mode()
		return
	if index < 0 or index >= _profiles.size():
		_set_mode("new")
		return
	_done = true
	chosen.emit(str(_profiles[index]["id"]))


func _on_name_changed(text: String) -> void:
	if _problem == null:
		return
	var problem := Profiles.name_problem(text)
	var typed := text.strip_edges() != ""
	# Leeres Feld ist kein Fehler, nur ein Hinweis – rot erst, wenn wirklich etwas nicht stimmt
	_problem.color = HoloStyle.COL_RED if typed and problem != "" else HoloStyle.COL_TEXT_DIM
	_problem.text = problem if problem != "" else "NAME OK – PRESS ENTER"
	if problem == "":
		_problem.color = HoloStyle.COL_GREEN
	_entry.set_invalid(typed and problem != "")
	if _create != null:
		_create.disabled = problem != ""


func _create_user() -> void:
	if _done or _entry == null:
		return
	var problem := Profiles.name_problem(_entry.text)
	if problem != "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_problem.color = HoloStyle.COL_RED
		_problem.text = problem
		_entry.set_invalid(true)
		return
	var id := Profiles.create(_entry.text)
	if id == "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_problem.color = HoloStyle.COL_RED
		_problem.text = "COULD NOT SAVE THE USER – SEE THE CONSOLE"
		return
	HoloSounds.play(HoloSounds.BUTTON)
	_done = true
	chosen.emit(id)


func _ask_delete(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		return
	_focus_index = index
	_set_mode("delete")


func _delete_confirmed() -> void:
	if _delete_id == "":
		_cancel_mode()
		return
	if not Profiles.delete(_delete_id):
		HoloSounds.play(HoloSounds.WEAPON_SELL)
	_loaded.erase(_delete_id)
	_delete_id = ""
	_profiles = Profiles.list()
	# War es der angemeldete Nutzer, gibt es kein Zurück mehr: das Menü braucht einen Nutzer
	if Profiles.active().is_empty():
		_can_back = false
		_back_button.visible = false
	_focus_index = clampi(_focus_index, 0, _profiles.size() - 1) if not _profiles.is_empty() else NEW_INDEX
	_fill_list()
	_list.appear_items(0.0)
	_set_mode("profile" if not _profiles.is_empty() else "new")
	if _mode == "profile":
		_show_profile(_focus_index)


## Eingabe oder Rückfrage verlassen, zurück zur Akte des gewählten Nutzers
func _cancel_mode() -> void:
	if _profiles.is_empty():
		return   # ohne Nutzer gibt es nichts anderes als die Eingabe
	_set_mode("profile")
	_show_profile(_focus_index)


func _go_back() -> void:
	if _done or not _can_back:
		return
	_done = true
	back.emit()


func _input(event: InputEvent) -> void:
	if _done or not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE:
			if _mode != "profile" and not _profiles.is_empty():
				get_viewport().set_input_as_handled()
				HoloSounds.play(HoloSounds.CANCEL)
				_cancel_mode()
			elif _mode == "profile" and _can_back:
				get_viewport().set_input_as_handled()
				HoloSounds.play(HoloSounds.CANCEL)
				_go_back()
		KEY_DELETE:
			# Nur aus der Liste – im Eingabefeld löscht Entf Buchstaben
			var focus_owner := get_viewport().gui_get_focus_owner()
			if _mode == "profile" and _focus_index >= 0 and _focus_index < _profiles.size() \
					and focus_owner is HoloButton and _buttons.has(focus_owner):
				get_viewport().set_input_as_handled()
				HoloSounds.play(HoloSounds.BUTTON)
				_ask_delete(_focus_index)
