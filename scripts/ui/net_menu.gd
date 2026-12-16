extends Control
## net_menu.gd – SEITE MULTIPLAYER IM HAUPTMENÜ (Multiplayer Stufe 1, 2026-11-17; Nutzerwunsch: Mehrspieler „gegeneinander,
## aber auch koop“, Verbindung Host + IP/LAN; Regel der Nutzer: „super intuitiv“ – jede Lage erklärt sich selbst).
##
## Links zwei Einträge HOST GAME und JOIN GAME (wechseln erst beim Drücken – die Akte rechts hat Eingabefelder, ein
## Überfahren darf sie nicht umschlagen lassen), darunter in drei Zeilen, wie eine Partie zustande kommt. Rechts die Akte:
##   HOST   PORT · MODE (CO-OP/VERSUS) · PLAY AS · YOUR ADDRESS (was der Mitspieler eintippt) · Firewall-Hinweis ·
##          HOST GAME ▶
##   JOIN   HOST ADDRESS (auch „192.168.1.23 : 7777“ am Stück – so steht es beim Host) · PORT · PLAY AS · CONNECT ▶
##          (während des Verbindens wird daraus CANCEL)
## Darüber die Statuszeile: Verbinden in Cyan, Fehler der Sitzung (Versionsfehler, kein Host, Port belegt …) in Rot mit
## Fehlerton; beim Öffnen steht dort der Grund, warum man hier gelandet ist (args.notice bzw. NetSession.last_notice, z. B.
## CONNECTION LOST). Unten BACK und klein GAME BUILD <Stempel> – zwei Spieler vergleichen ihn, wenn die Version abweicht.
##
## DIE NETZ-SITZUNG (scripts/net/net_session.gd, Knoten /root/NetSession) wird NUR per load() angesprochen, untypisiert
## und nie über den Skriptnamen (VERTRAG 1.1 und 5): Der Einzelspieler lädt sie so nie, und ein Parse dieser Seite hängt
## nicht am Stand des Netzkerns. Ihre Zahlen (Zustände, Vorgabeport) sind unten gespiegelt. Fehlt das Skript, sagt die
## Statuszeile das – die Seite selbst bleibt bedienbar.
##
## Gemerkt in profiles.cfg [game] (Profiles.set_setting, gilt für jeden Nutzer dieses Rechners): mp_port, mp_last_ip,
## mp_tab (zuletzt benutzter Eintrag), mp_mode, mp_faction (Vorgabe: die FREE-ROAM-Fraktion „faction“).
## Multiplayer Stufe 4 (2026-11-18): Karte (FREE ROAM oder eine Mission), Optionen und Ausrüstung wählt man erst in der LOBBY
## (net_lobby.gd) – diese Seite erklärt das nur. Eine Sitzung im Zustand RESULTS (6) gilt hier wie STARTING/IN_GAME als Rest
## einer Partie und wird verlassen; die Rückkehr in die Lobby führt das Menü direkt auf die Seite LOBBY (main_menu.gd).
##
## ÖFFENTLICH (Seitenvertrag mit main_menu.gd, VERTRAG 2.4/2.6)
##   signal back                                ◀ BACK (Esc behandelt das Menü)
##   signal open_lobby                          die Sitzung steht in der Lobby (Host: Port offen; Mitspieler: WELCOME)
##   signal start_game                          (Vertrag; diese Seite startet nie selbst – das tut die Lobby)
##   func setup(stage: Control, args: Dictionary) -> void      args.notice = rote Zeile beim Öffnen; args.tab merkt die
##                                              Seite selbst (Rückkehr aus der Lobby auf denselben Eintrag)
##   func before_back() -> void                 ein laufendes HOSTING/JOINING abbrechen (leave) – das Menü ruft es vor dem
##                                              Zurückgehen; im _exit_tree wird NIE getrennt (beim Weitergehen zur Lobby
##                                              verlässt die Seite den Baum ebenfalls)
##   func focus_default() -> void
## Feste Knotennamen (Testtreiber): HostTab, JoinTab, PortEntry, ModeCoop, ModeVersus, Faction_<key>, HostButton,
##   AddressEntry, JoinPortEntry, ConnectButton, StatusLine, BuildLine

signal back
signal open_lobby
signal start_game

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloEntry = preload("res://scripts/ui/holo/holo_entry.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
## Bausteinkiste aller Menüseiten (page_frame, header_box, section …)
const Kit = preload("res://scripts/ui/campaign_screen.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Names = preload("res://scripts/data/names.gd")

## Netz-Sitzung: nur per load() (siehe Kopf)
const NET_SESSION_PATH := "res://scripts/net/net_session.gd"
const NET_NODE := "NetSession"
## Spiegel von net_session.gd (Zahlen gleich halten – die Seite liest sie nicht über den Skriptnamen)
const ST_IDLE := 0
const ST_HOSTING := 1
const ST_JOINING := 2
const ST_LOBBY := 3
const DEFAULT_PORT := 7777
const MODE_COOP := "coop"
const MODE_VERSUS := "versus"

const PORT_MIN := 1024
const PORT_MAX := 65535
const PORT_SETTING := "mp_port"
const IP_SETTING := "mp_last_ip"
const TAB_SETTING := "mp_tab"
const MODE_SETTING := "mp_mode"
const FACTION_SETTING := "mp_faction"
const FREE_FACTION_SETTING := "faction"   # FREE-ROAM-Fraktion (main_menu.gd FACTION_SETTING) – Vorgabe für PLAY AS
const ADDRESS_MAX := 64

const MENU_WIDTH := 330.0
const ENTRY_H := 38.0
const CAPTION_W := 150.0
const FIELD_H := 32.0

const TXT_FIREWALL := "FIRST TIME HOSTING? WINDOWS MAY ASK FOR NETWORK ACCESS – ALLOW IT FOR PRIVATE NETWORKS."
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.2: VERSUS = bis vier Trupps in Teams, Computer füllen
## freie Plätze (kein „jeder für sich“ / „1 gegen 1“ mehr)
const TXT_MODE := {MODE_COOP: "Both squads fight on the same side.",
	MODE_VERSUS: "Squads in teams – computers fill free slots."}   # E2: kurz – steht abgeschnitten neben den Knöpfen
const TXT_HEAD := "Play together – co-op missions, the open city, or squads in teams against each other. One player hosts, the others join."
const TXT_MISSING := "NETWORK MODULE MISSING – THIS GAME BUILD CANNOT PLAY MULTIPLAYER"
const TXT_BAD_PORT := "PORT MUST BE A NUMBER FROM 1024 TO 65535"
const TXT_NO_ADDRESS := "TYPE THE HOST'S ADDRESS – IT IS SHOWN ON THEIR SCREEN UNDER YOUR ADDRESS"
const TXT_BAD_ADDRESS := "THAT IS NOT AN ADDRESS – E.G. 192.168.1.23"

var _stage: Control = null
var _args: Dictionary = {}
var _tab := "host"
var _mode := MODE_COOP
var _faction := PlayerFaction.DEFAULT
var _net: Node = null              # Sitzung, deren Signale die Seite hört (untypisiert benutzt)
var _done := false                 # open_lobby bzw. back gemeldet – die Seite tut nichts mehr
var _fail_seen := false            # die Sitzung hat ihren Fehler schon gemeldet (failed) – kein zweiter Fehlerton
var _join_at := -100000            # MP-PRÜFUNG (2026-11-30): Zeitpunkt (ms) des letzten JOIN-Starts – Abbrechen erst nach JOIN_CANCEL_MS
const JOIN_CANCEL_MS := 600         # MP-PRÜFUNG (2026-11-30): Doppelklick/zweimal Enter bricht das Verbinden nicht sofort wieder ab
var _addresses := PackedStringArray()

var _tabs := {}                    # "host"/"join" -> HoloButton
var _d_kicker: HoloLabel
var _d_title: HoloLabel
var _d_text: HoloLabel
var _host_fields: VBoxContainer
var _join_fields: VBoxContainer
var _host_info: VBoxContainer
var _port_entry: HoloEntry
var _join_port_entry: HoloEntry
var _address_entry: HoloEntry
var _mode_buttons := {}
var _mode_tip: HoloLabel
var _faction_buttons := {}
var _faction_tip: HoloLabel
var _address_line: HoloLabel
var _address_more: HoloLabel         # weitere Adressen dieses Rechners, klein
var _status_line: HoloLabel
var _host_button: HoloButton
var _connect_button: HoloButton
var _build_line: HoloLabel


func _init() -> void:
	name = "NetMenuPage"


# ==============================================================================
#  AUFBAU
# ==============================================================================

func setup(stage: Control, args: Dictionary) -> void:
	_stage = stage
	_args = args
	var tab := str(args.get("tab", Profiles.get_setting(TAB_SETTING, "host")))
	_tab = "join" if tab == "join" else "host"
	_mode = MODE_VERSUS if str(Profiles.get_setting(MODE_SETTING, MODE_COOP)) == MODE_VERSUS else MODE_COOP
	_faction = PlayerFaction.sanitize(Profiles.get_setting(FACTION_SETTING,
		Profiles.get_setting(FREE_FACTION_SETTING, PlayerFaction.DEFAULT)))
	var script := _session_script()
	if _has_static(script, "local_addresses"):
		var found: Variant = script.call("local_addresses")
		if found is PackedStringArray:
			_addresses = found
		elif found is Array:
			_addresses = PackedStringArray(found)
	_build(script)
	_select_tab(_tab, false)
	# Warum man hier ist (CONNECTION LOST, HOST CLOSED THE GAME …): einmal zeigen, dann leeren
	var note := str(args.get("notice", ""))
	if script != null:
		if note == "":
			note = _text(script.get("last_notice"))
		script.set("last_notice", "")
	if note != "":
		_set_status(note, HoloStyle.COL_RED)
	elif script == null:
		_set_status(TXT_MISSING, HoloStyle.COL_RED)
	_adopt_session()


func _build(script: Script) -> void:
	var column := Kit.page_frame(self)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	head.add_child(Kit.header_box("NETWORK TERMINAL  ·  " + Names.person_id(0x4E37), "MULTIPLAYER", HoloStyle.COL_WHITE,
		TXT_HEAD))   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Kurztext ohne „squad against squad“
	head.add_child(Kit.user_box(Profiles.active()))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	body.add_child(_build_menu())
	var detail_box := HoloBox.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.fill_alpha = 0.62
	detail_box.chamfer = true
	body.add_child(detail_box)
	detail_box.add_child(_build_detail())

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	var back_button := HoloButton.new("◀  BACK", 14)
	back_button.name = "BackButton"
	back_button.press_sound = HoloSounds.CANCEL
	back_button.focus_mode = Control.FOCUS_NONE   # zurück geht über Esc; die Tastatur bleibt bei den Einträgen
	back_button.custom_minimum_size = Vector2(150.0, 36.0)
	back_button.pressed.connect(_on_back_pressed)
	footer.add_child(back_button)
	footer.add_child(Kit.spacer(false))
	# Spielstand-Stempel (einmal je Prozess gerechnet, ~0,1 s): zwei Spieler vergleichen ihn, wenn JOIN abgelehnt wird
	var stamp := "UNKNOWN"
	if _has_static(script, "build_stamp"):
		var value := _text(script.call("build_stamp")).strip_edges()
		if value != "":
			stamp = value.left(12).to_upper()
	_build_line = Kit.make_label("GAME BUILD  " + stamp, 10, HoloStyle.COL_TEXT_DIM, "tracked")
	_build_line.name = "BuildLine"
	_build_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_build_line)


## Links: die beiden Einträge (wie die Hauptliste) und darunter der Ablauf in drei Schritten
func _build_menu() -> Control:
	var box := HoloBox.new(10.0, 10.0)
	box.custom_minimum_size = Vector2(MENU_WIDTH, 0.0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	box.add_child(list)
	list.add_child(_tab_button("host", "HostTab", "HOST GAME", "OPEN A GAME"))
	list.add_child(_tab_button("join", "JoinTab", "JOIN GAME", "ENTER AN ADDRESS"))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 10.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(gap)
	list.add_child(Kit.section("HOW IT WORKS"))
	var steps := [["1", "One player hosts and reads out YOUR ADDRESS."],
		["2", "The other joins with that address."],
		["3", "The host picks map and mode, both pick their gear and press READY – the host starts."]]
	for step: Array in steps:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		list.add_child(row)
		var num := Kit.make_label(str(step[0]), 14, HoloStyle.COL_CYAN, "bold")
		num.custom_minimum_size = Vector2(14.0, 0.0)
		row.add_child(num)
		var text := Kit.body_label(str(step[1]), 12, HoloStyle.COL_TEXT)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
	list.add_child(Kit.body_label("Same network (LAN): just use the address. Over the internet the host forwards the port on the router.",
		11, HoloStyle.COL_TEXT_DIM))
	return box


func _tab_button(id: String, node_name: String, title: String, tag_text: String) -> HoloButton:
	var button := HoloButton.new(title, 16)
	button.name = node_name
	button.align = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0.0, ENTRY_H)
	button.toggle_mode = true
	var tag := Kit.make_label(tag_text, 11, HoloStyle.COL_TEXT_DIM, "tracked")
	tag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tag.offset_right = -14.0
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_child(tag)
	# Erst beim Drücken wechseln (siehe Kopf); der Knopf bleibt dabei gedrückt – kein Zurückschalten durch einen zweiten Klick
	button.pressed.connect(func() -> void: _select_tab(id, true))
	_tabs[id] = button
	return button


## Rechts: Akte mit beiden Feldgruppen; _select_tab zeigt die passende
func _build_detail() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	_d_kicker = Kit.make_label("", 11, HoloStyle.COL_CYAN, "tracked")
	box.add_child(_d_kicker)
	_d_title = Kit.clip_label("", 26, HoloStyle.COL_WHITE, "title")
	box.add_child(_d_title)
	box.add_child(Kit.Rule.new())
	_d_text = Kit.body_label("", 13)
	box.add_child(_d_text)

	var port := _saved_port()
	# HOST: Port und Modus
	_host_fields = VBoxContainer.new()
	_host_fields.name = "HostFields"
	_host_fields.add_theme_constant_override("separation", 7)
	box.add_child(_host_fields)
	_port_entry = _port_field("PortEntry", port)
	_port_entry.text_submitted.connect(func(_t: String) -> void: _on_host_pressed())
	_port_entry.text_changed.connect(func(_t: String) -> void: _refresh_address())
	_host_fields.add_child(_field_row("PORT", _port_entry, "DEFAULT %d" % DEFAULT_PORT))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for item: Array in [[MODE_COOP, "ModeCoop", "CO-OP"], [MODE_VERSUS, "ModeVersus", "VERSUS"]]:
		var key := str(item[0])
		var button := HoloButton.new(str(item[2]), 13)
		button.name = str(item[1])
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE   # Fokus bleibt im Eingabefeld bzw. in der Liste
		button.custom_minimum_size = Vector2(110.0, FIELD_H)
		button.button_pressed = key == _mode
		button.pressed.connect(func() -> void: _set_mode(key))
		mode_row.add_child(button)
		_mode_buttons[key] = button
	_mode_tip = Kit.clip_label(str(TXT_MODE[_mode]), 12, HoloStyle.COL_TEXT_DIM)
	_mode_tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_row.add_child(_mode_tip)
	_host_fields.add_child(_field_row("MODE", mode_row))

	# JOIN: Adresse und Port
	_join_fields = VBoxContainer.new()
	_join_fields.name = "JoinFields"
	_join_fields.add_theme_constant_override("separation", 7)
	box.add_child(_join_fields)
	_address_entry = HoloEntry.new("E.G. 192.168.1.23", ADDRESS_MAX)
	_address_entry.name = "AddressEntry"
	_address_entry.force_uppercase = false   # Rechnernamen bleiben, wie getippt
	_address_entry.custom_minimum_size = Vector2(280.0, FIELD_H)
	_address_entry.text = str(Profiles.get_setting(IP_SETTING, ""))
	_address_entry.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	_address_entry.text_changed.connect(func(_t: String) -> void: _address_entry.set_invalid(false))
	_join_fields.add_child(_field_row("HOST ADDRESS", _address_entry, "THE ADDRESS ON THE HOST'S SCREEN"))
	_join_port_entry = _port_field("JoinPortEntry", port)
	_join_port_entry.text_submitted.connect(func(_t: String) -> void: _on_connect_pressed())
	_join_fields.add_child(_field_row("PORT", _join_port_entry, "SAME AS THE HOST'S"))

	# Beide: Fraktion
	var faction_row := HBoxContainer.new()
	faction_row.add_theme_constant_override("separation", 8)
	var faction_group := ButtonGroup.new()
	for item: Array in PlayerFaction.ITEMS:
		var key := str(item[0])
		var button := HoloButton.new(str(item[1]), 13)
		button.name = "Faction_" + key
		button.toggle_mode = true
		button.button_group = faction_group
		button.focus_mode = Control.FOCUS_NONE
		button.accent = PlayerFaction.color(key)
		button.text_color = PlayerFaction.color(key)
		button.custom_minimum_size = Vector2(124.0, FIELD_H)
		button.button_pressed = key == _faction
		button.tooltip_text = str(item[2])
		button.pressed.connect(func() -> void: _set_faction(key))
		faction_row.add_child(button)
		_faction_buttons[key] = button
	box.add_child(_field_row("PLAY AS", faction_row))
	_faction_tip = Kit.body_label(_faction_text(_faction), 11, HoloStyle.COL_TEXT_DIM)
	box.add_child(_indented(_faction_tip))

	# HOST: was der Mitspieler eintippt, und die Frage der Windows-Firewall
	_host_info = VBoxContainer.new()
	_host_info.name = "HostInfo"
	_host_info.add_theme_constant_override("separation", 4)
	box.add_child(_host_info)
	_address_line = Kit.clip_label("", 15, HoloStyle.COL_CYAN, "bold")
	_address_line.name = "AddressLine"
	_host_info.add_child(_field_row("YOUR ADDRESS", _address_line))
	# Weitere Netze (VPN, virtuelle Adapter) klein darunter – die erste Adresse ist die übliche LAN-Adresse
	_address_more = Kit.clip_label("", 10, HoloStyle.COL_TEXT_DIM, "tracked")
	_address_more.visible = _addresses.size() > 1
	_host_info.add_child(_indented(_address_more))
	_host_info.add_child(_indented(Kit.body_label(TXT_FIREWALL, 11, HoloStyle.COL_TEXT_DIM)))
	_refresh_address()

	box.add_child(Kit.spacer())
	_status_line = Kit.body_label("", 12, HoloStyle.COL_TEXT_DIM)
	_status_line.name = "StatusLine"
	_status_line.font_kind = "tracked"
	box.add_child(_status_line)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	box.add_child(actions)
	actions.add_child(Kit.spacer(false))
	_host_button = _action_button("HostButton", "HOST GAME  ▶")
	_host_button.pressed.connect(_on_host_pressed)
	actions.add_child(_host_button)
	_connect_button = _action_button("ConnectButton", "CONNECT  ▶")
	_connect_button.pressed.connect(_on_connect_pressed)
	actions.add_child(_connect_button)
	return box


func _action_button(node_name: String, text: String) -> HoloButton:
	var button := HoloButton.new(text, 15)
	button.name = node_name
	button.accent = true
	button.chamfer = true
	button.focus_mode = Control.FOCUS_NONE   # Fokus bleibt im Feld bzw. in der Liste; Enter im Feld löst ihn aus
	button.custom_minimum_size = Vector2(250.0, 38.0)
	return button


## Zeile „BESCHRIFTUNG  [Feld]  Hinweis“ – Beschriftung links in fester Breite wie die Faktenzeilen der Hauptseite
func _field_row(caption: String, field: Control, hint := "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Kit.make_label(caption, 11, HoloStyle.COL_TEXT_DIM, "tracked")
	label.custom_minimum_size = Vector2(CAPTION_W, 0.0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(field)
	if hint != "":
		var tip := Kit.clip_label(hint, 10, HoloStyle.COL_TEXT_DIM, "tracked")
		tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tip)
	return row


## Unter einer Feldzeile, bündig mit den Feldern
func _indented(node: Control) -> Control:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(CAPTION_W) + 12)
	margin.add_child(node)
	return margin


func _port_field(node_name: String, port: int) -> HoloEntry:
	var entry := HoloEntry.new(str(DEFAULT_PORT), 5)
	entry.name = node_name
	entry.custom_minimum_size = Vector2(110.0, FIELD_H)
	entry.text = str(port)
	entry.text_changed.connect(func(t: String) -> void: _digits_only(entry, t))
	return entry


## Nur Ziffern im Portfeld (Buchstaben fallen beim Tippen heraus)
func _digits_only(entry: HoloEntry, typed: String) -> void:
	var clean := ""
	for c: String in typed:
		if c >= "0" and c <= "9":
			clean += c
	if clean != typed:
		var caret := entry.caret_column
		entry.text = clean
		entry.caret_column = mini(caret, clean.length())
	entry.set_invalid(false)


# ==============================================================================
#  ANZEIGE
# ==============================================================================

func _select_tab(id: String, from_press: bool) -> void:
	if _done:
		return
	if from_press and id != _tab and _state() in [ST_HOSTING, ST_JOINING]:
		# Anderer Eintrag während des Verbindens: das Verbinden abbrechen, sonst stünde es unsichtbar weiter
		_leave_session()
		_set_status("CANCELLED", HoloStyle.COL_TEXT_DIM)
	_tab = id
	_args["tab"] = id
	for key: String in _tabs.keys():
		var button: HoloButton = _tabs[key]
		button.set_pressed_no_signal(key == id)
		button.queue_redraw()
	var host := id == "host"
	Kit.retext(_d_kicker, "HOST  ·  YOU OPEN THE GAME" if host else "JOIN  ·  YOUR PARTNER HOSTS")
	Kit.retext(_d_title, "HOST GAME" if host else "JOIN GAME")
	Kit.retext(_d_text, "Open a game on this computer. Your partner joins with the address shown below – then you meet in the lobby, pick map, mode and gear, and start." if host
		else "Join a game your partner is hosting. Type the address shown on their screen under YOUR ADDRESS, then CONNECT.")
	_host_fields.visible = host
	_host_info.visible = host
	_join_fields.visible = not host
	_host_button.visible = host
	_connect_button.visible = not host
	_refresh_buttons()


func _set_mode(key: String) -> void:
	_mode = MODE_VERSUS if key == MODE_VERSUS else MODE_COOP
	Profiles.set_setting(MODE_SETTING, _mode)
	for other: String in _mode_buttons.keys():
		(_mode_buttons[other] as HoloButton).set_pressed_no_signal(other == _mode)
	Kit.retext(_mode_tip, str(TXT_MODE[_mode]))


func _set_faction(key: String) -> void:
	_faction = PlayerFaction.sanitize(key)
	Profiles.set_setting(FACTION_SETTING, _faction)
	for other: String in _faction_buttons.keys():
		var button: HoloButton = _faction_buttons[other]
		button.set_pressed_no_signal(other == _faction)
		button.queue_redraw()
	Kit.retext(_faction_tip, _faction_text(_faction))


static func _faction_text(key: String) -> String:
	for item: Array in PlayerFaction.ITEMS:
		if str(item[0]) == key:
			return str(item[2])
	return ""


## YOUR ADDRESS mit dem Port aus dem Feld; ohne Netz ehrlich sagen, dass nur dieser Rechner geht
func _refresh_address() -> void:
	if _address_line == null:
		return
	var port := _read_port(_port_entry)
	var port_text := str(port) if port > 0 else "?"
	if _addresses.is_empty():
		_address_line.color = HoloStyle.COL_RED
		_address_line.text = "NO NETWORK FOUND – ONLY THIS COMPUTER (127.0.0.1 : %s)" % port_text
		return
	_address_line.color = HoloStyle.COL_CYAN
	# Groß nur die erste (net_session.local_addresses: 192.168.* zuerst) – im Menülauf stand 172.20.* (virtueller Adapter)
	# sonst gleich groß daneben, und man wüsste nicht, welche man vorliest
	_address_line.text = "%s : %s" % [_addresses[0], port_text]
	if _address_more != null and _addresses.size() > 1:
		_address_more.text = "OTHER NETWORKS ON THIS COMPUTER:  " + "  ·  ".join(_addresses.slice(1))


func _set_status(text: String, color: Color) -> void:
	if _status_line == null:
		return
	_status_line.color = color
	Kit.retext(_status_line, text)


## Fehler zeigen: rote Statuszeile, Fehlerton, fehlerhaftes Feld rot
func _fail(text: String, field: HoloEntry = null) -> void:
	HoloSounds.play(HoloSounds.WEAPON_SELL)
	_set_status(text, HoloStyle.COL_RED)
	if field != null:
		field.set_invalid(true)
	_refresh_buttons()


func _refresh_buttons() -> void:
	if _host_button == null:
		return
	var state := _state()
	_host_button.disabled = state == ST_HOSTING or state == ST_JOINING
	_host_button.text = "OPENING …" if state == ST_HOSTING else "HOST GAME  ▶"
	_connect_button.disabled = state == ST_HOSTING
	_connect_button.text = "CANCEL" if state == ST_JOINING else "CONNECT  ▶"
	_connect_button.press_sound = HoloSounds.CANCEL if state == ST_JOINING else HoloSounds.BUTTON


func focus_default() -> void:
	var button: HoloButton = _tabs.get(_tab) if _tabs.get(_tab) is HoloButton else null
	if button != null and button.is_inside_tree():
		button.grab_focus()


# ==============================================================================
#  SITZUNG
# ==============================================================================

## Skript der Netz-Sitzung oder null (fehlt / lässt sich nicht laden) – NIE preload (siehe Kopf)
static func _session_script() -> Script:
	if not ResourceLoader.exists(NET_SESSION_PATH):
		return null
	var script: Variant = load(NET_SESSION_PATH)
	if script is Script and (script as Script).can_instantiate():
		return script
	return null


## Hat das Skript diese statische Funktion? (has_method sieht statische Skriptfunktionen nicht – Methodenliste wie
## campaign_screen._style_takes; ein Aufruf einer fehlenden hielte die Seite mit einem Skriptfehler an)
static func _has_static(script: Script, method: String) -> bool:
	if script == null:
		return false
	for info: Dictionary in script.get_script_method_list():
		if str(info.get("name", "")) == method:
			return true
	return false


## Text aus einem Wert der Sitzung ("" statt "<null>", falls es das Feld nicht gibt)
static func _text(value: Variant) -> String:
	return str(value) if value is String or value is StringName else ""


## Die lebende Sitzung: /root/NetSession, wenn es sie gibt und sie nicht schon abgebaut wird (leave → queue_free)
func _session() -> Node:
	if not is_inside_tree():
		return null
	var node := get_tree().root.get_node_or_null(NET_NODE)
	if node == null or node.is_queued_for_deletion():
		return null
	return node


func _state() -> int:
	var net := _session()
	return int(net.get("state")) if net != null else ST_IDLE


## Beim Öffnen: Verbindet die Sitzung noch (Seite neu gebaut), weiter darauf hören; steht sie schon in der Lobby, dorthin;
## Reste einer Partie (STARTING/IN_GAME – hier gibt es kein Spiel mehr) sauber verlassen
func _adopt_session() -> void:
	var net := _session()
	if net == null:
		return
	match int(net.get("state")):
		ST_IDLE:
			return
		ST_HOSTING, ST_JOINING:
			_attach(net)
			_set_status("CONNECTING …", HoloStyle.COL_CYAN)
		ST_LOBBY:
			_attach(net)
			_go_lobby.call_deferred()
		_:
			net.call("leave", "")
	_refresh_buttons()


func _attach(net: Node) -> void:
	if net == _net:
		return
	_detach()
	_net = net
	if net.has_signal("state_changed"):
		net.connect("state_changed", _on_state_changed)
	if net.has_signal("failed"):
		net.connect("failed", _on_failed)


## Nur die Signale lösen – die Sitzung selbst bleibt (siehe Kopf: getrennt wird nur in before_back)
func _detach() -> void:
	if _net != null and is_instance_valid(_net):
		if _net.has_signal("state_changed") and _net.is_connected("state_changed", _on_state_changed):
			_net.disconnect("state_changed", _on_state_changed)
		if _net.has_signal("failed") and _net.is_connected("failed", _on_failed):
			_net.disconnect("failed", _on_failed)
	_net = null


func _exit_tree() -> void:
	_detach()


## Sitzung anlegen bzw. die vorhandene nehmen. Wird die alte gerade abgebaut (leave am Ende dieses Bildes), erst ein Bild
## warten – ensure gäbe sonst den sterbenden Knoten zurück.
func _fresh_session(script: Script) -> Node:
	var old := get_tree().root.get_node_or_null(NET_NODE)
	if old != null and old.is_queued_for_deletion():
		await get_tree().process_frame
		if not is_inside_tree() or _done:
			return null
	if not _has_static(script, "ensure"):
		return null
	var made: Variant = script.call("ensure", get_tree())
	if not (made is Node) or not (made as Node).has_method("host") or not (made as Node).has_method("join"):
		return null
	return made as Node


func _leave_session() -> void:
	var net := _session()
	if net != null:
		net.call("leave", "")
	_refresh_buttons()


func _on_host_pressed() -> void:
	if _done or _tab != "host" or _state() in [ST_HOSTING, ST_JOINING]:
		return
	var port := _read_port(_port_entry)
	if port < 0:
		_fail(TXT_BAD_PORT, _port_entry)
		return
	var script := _session_script()
	if script == null:
		_fail(TXT_MISSING)
		return
	Profiles.set_setting(PORT_SETTING, port)
	Profiles.set_setting(TAB_SETTING, "host")
	_join_port_entry.text = str(port)
	var net := await _fresh_session(script)
	if net == null:
		if not _done and is_inside_tree():
			_fail(TXT_MISSING)
		return
	_attach(net)
	_fail_seen = false
	_set_status("OPENING PORT %d …" % port, HoloStyle.COL_CYAN)
	_refresh_buttons()
	var ok: Variant = net.call("host", port, _mode, _faction)
	if _done:
		return
	if ok == true and int(net.get("state")) == ST_LOBBY:
		_go_lobby()
	elif ok != true and not _fail_seen:
		var why := _text(net.get("last_failure")) if is_instance_valid(net) else ""
		_fail(why if why != "" else "PORT %d IS ALREADY IN USE" % port)
	_refresh_buttons()


func _on_connect_pressed() -> void:
	if _done or _tab != "join":
		return
	var state := _state()
	# MP-PRÜFUNG (2026-11-30): kurz nach dem Start von JOIN zählt ein zweiter Druck nicht (weder CANCEL noch ein zweites JOIN, auch
	# nicht, während _fresh_session noch wartet)
	if Time.get_ticks_msec() - _join_at < JOIN_CANCEL_MS:
		return
	if state == ST_JOINING:
		# Zweiter Druck während des Verbindens = abbrechen (der Knopf heißt dann CANCEL)
		_leave_session()
		_set_status("CANCELLED", HoloStyle.COL_TEXT_DIM)
		return
	if state != ST_IDLE:
		return
	var split := _split_address(_address_entry.text)
	var address := str(split[0])
	if int(split[1]) > 0:
		# „192.168.1.23 : 7777“ am Stück eingetippt – Port ins Portfeld, Adresse bleibt allein stehen
		_join_port_entry.text = str(int(split[1]))
		_address_entry.text = address
	if address == "":
		_fail(TXT_NO_ADDRESS, _address_entry)
		return
	if not _plausible_address(address):
		_fail(TXT_BAD_ADDRESS, _address_entry)
		return
	var port := _read_port(_join_port_entry)
	if port < 0:
		_fail(TXT_BAD_PORT, _join_port_entry)
		return
	var script := _session_script()
	if script == null:
		_fail(TXT_MISSING)
		return
	Profiles.set_setting(IP_SETTING, address)
	Profiles.set_setting(PORT_SETTING, port)
	Profiles.set_setting(TAB_SETTING, "join")
	_port_entry.text = str(port)
	_refresh_address()
	_join_at = Time.get_ticks_msec()   # MP-PRÜFUNG (2026-11-30): Sperre gegen sofortiges CANCEL
	var net := await _fresh_session(script)
	if net == null:
		if not _done and is_inside_tree():
			_fail(TXT_MISSING)
		return
	_attach(net)
	_fail_seen = false
	_set_status("CONNECTING TO %s : %d …" % [address, port], HoloStyle.COL_CYAN)
	net.call("join", address, port, _faction)
	_join_at = Time.get_ticks_msec()   # MP-PRÜFUNG (2026-11-30): die Sperre zählt ab dem echten JOIN
	if _done:
		return
	if int(net.get("state")) == ST_LOBBY:
		_go_lobby()
	_refresh_buttons()


func _on_state_changed(state: int) -> void:
	if _done:
		return
	if state == ST_LOBBY:
		_go_lobby()
		return
	_refresh_buttons()


func _on_failed(text: String) -> void:
	_fail_seen = true
	if _done:
		return
	_fail(text if text != "" else "CONNECTION FAILED")


func _go_lobby() -> void:
	if _done:
		return
	_done = true
	_args["tab"] = _tab
	HoloSounds.play(HoloSounds.MAP_LOCK)
	open_lobby.emit()


func _on_back_pressed() -> void:
	if _done:
		return
	_done = true
	back.emit()


## Das Menü geht zurück (BACK oder Esc): ein laufendes Öffnen/Verbinden abbrechen. Eine Sitzung in der Lobby gehört dann
## schon der Seite LOBBY – die trennt in IHREM before_back.
func before_back() -> void:
	_done = true
	if _state() in [ST_HOSTING, ST_JOINING]:
		_leave_session()


# ==============================================================================
#  EINGABEN PRÜFEN
# ==============================================================================

static func _saved_port() -> int:
	var port := str(Profiles.get_setting(PORT_SETTING, DEFAULT_PORT)).to_int()
	return port if port >= PORT_MIN and port <= PORT_MAX else DEFAULT_PORT


## Port aus einem Feld; -1 = leer oder außerhalb 1024–65535
static func _read_port(entry: HoloEntry) -> int:
	if entry == null:
		return -1
	var text := entry.text.strip_edges()
	if not text.is_valid_int():
		return -1
	var port := text.to_int()
	return port if port >= PORT_MIN and port <= PORT_MAX else -1


## [Adresse, Port oder -1]: Leerzeichen raus, „Adresse:Port“ (genau ein Doppelpunkt) auftrennen – IPv6 bleibt ganz
static func _split_address(raw: String) -> Array:
	var text := raw.strip_edges().replace(" ", "")
	var port := -1
	if text.count(":") == 1:
		var parts := text.split(":")
		text = parts[0]
		if parts[1].is_valid_int():
			port = parts[1].to_int()
	return [text, port]


## IP-Adresse oder Rechnername (Buchstaben, Ziffern, Punkt, Bindestrich)
static func _plausible_address(address: String) -> bool:
	if address.is_valid_ip_address():
		return true
	if address.length() > ADDRESS_MAX:
		return false
	for c: String in address:
		var ok := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "." or c == "-"
		if not ok:
			return false
	return true
