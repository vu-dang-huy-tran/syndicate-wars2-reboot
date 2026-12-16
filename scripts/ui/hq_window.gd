extends Control
## hq_window.gd – das HQ-FENSTER (Nutzer 2026-10-25, Regeln in world/player_hq.gd, Welt in world/player_hq_site.gd). Taste H oder der
## Knopf HQ im Kopf des Inventars öffnet es für den gewählten Agenten; Esc, das Kreuz oder ein Klick daneben schließen es.
## Gezeichnet im Stil des Inventars (weapon_picker.gd: violettes Feld, cyanfarbene Schrift, Gold fürs Geld), alles von Hand in _draw,
## getroffen über die Rechtecke der Knöpfe (_buttons). Drei Zustände, je nachdem, wo der Agent steht:
##   IN EINEM FREMDEN HAUS – „ESTABLISH HQ“: die Bedingungen mit Haken (jedes Haus – Zentralen erst ohne Nachschub –, keine Eigentümer mehr, kein anderes HQ, Geld),
##     die EIGENTÜMER als Liste (Nutzer 2026-10-25: „zeig mir wer die besitzer sind“ – Hex-Kennung, Etage bzw. ON BREAK/OUTSIDE,
##     erledigt = ELIMINATED/PERSUADED, oben „n OF m LEFT“), Knopf MARK OWNERS (rote Rahmen über den Figuren und Punkte auf der
##     Minikarte, player_hq_site._draw_marks – geht beim Öffnen von selbst an) und der Knopf ESTABLISH HQ. Solange das Fenster offen ist, bezieht floor_life alle Etagen (player_hq_site._process), damit die
##     Zählung der Eigentümer stimmt.
##   IM EIGENEN HQ – „HQ CONSOLE“: die fünf Ausbaustufen (BUY bzw. INSTALLED), HQ AGENTS (+ OUTSIDE / + INSIDE), die WAFFENKAMMER
##     (eine Kachel je nachbaubarer Waffe, Klick = replizieren) und – bei zerstörtem Radar – REPAIR RADAR. Ohne Radar oder Strom steht
##     oben rot „BUYING LOCKED – …“, die Knöpfe sind grau.
##   DRAUSSEN – nur der Hinweis, wo das HQ steht (bzw. dass man in ein Haus gehen muss).
## Gesperrte Knöpfe nennen ihren Grund beim Überfahren und beim Klick (Infozeile unten, Ton weapon_sell).

const PlayerHq = preload("res://scripts/world/player_hq.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")
## Multiplayer Stufe 4 (2026-11-18): im Mehrspieler kauft das Fenster über den Befehl HQ (Abschnitt am Dateiende)
const Command = preload("res://scripts/net/command.gd")
const VerbsAgent = preload("res://scripts/net/verbs_agent.gd")
const Squads = preload("res://scripts/net/squads.gd")

const W := 660.0
const PAD := 16.0
const ROW_H := 34.0
const BTN_W := 150.0
const BTN_H := 22.0
const CHIP_W := 150.0
const CHIP_H := 24.0
const CHIP_GAP := 6.0
const POLL := 0.25
const OWNER_ROW_H := 18.0
const NOTICE_MS := 2600

const COL_BG := Color(0.05, 0.03, 0.11, 0.97)
const COL_BORDER := Color(0.45, 0.3, 0.8)
const COL_DIM := Color(0.0, 0.0, 0.02, 0.42)
const COL_TITLE := Color(0.3, 0.95, 1.0)
const COL_TEXT := Color(0.6, 0.85, 1.0)
const COL_HINT := Color(0.45, 0.52, 0.78)
const COL_SLOT := Color(0.025, 0.018, 0.06)
const COL_SLOT_EDGE := Color(0.3, 0.21, 0.55)
const COL_HOVER := Color(0.62, 0.5, 1.0)
const COL_GOLD: Color = PlayerHq.TINT
const COL_OK := Color(0.35, 1.0, 0.6)
const COL_BAD := Color(1.0, 0.36, 0.3)
const COL_BTN := Color(0.08, 0.52, 0.46, 0.45)
const COL_BTN_OFF := Color(0.12, 0.1, 0.2, 0.8)

## Der Agent, für den das Fenster gilt (player_hq_site liest es)
var agent = null
var _panel := Rect2()
var _close := Rect2()
var _buttons: Array = []     # {"rect", "action", "arg", "why"} – why "" = frei
var _hover := -1
var _wait := 0.0
var _notice := ""
var _notice_color := COL_TEXT
var _notice_until := 0
var _style: StyleBoxFlat


func _init() -> void:
	name = "HqWindow"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_style = StyleBoxFlat.new()
	_style.bg_color = COL_BG
	_style.border_color = COL_BORDER
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(3)


func _ready() -> void:
	if not visible:
		set_process(false)


func open(for_agent) -> void:
	if for_agent == null or not is_instance_valid(for_agent):
		return
	agent = for_agent
	var hud := get_parent()
	var picker: Variant = hud.get("weapon_picker") if hud != null else null
	if picker is Control and (picker as Control).visible and (picker as Object).has_method("close"):
		(picker as Object).call("close")   # nur ein Fenster zur Zeit
	visible = true
	set_process(true)
	_notice = ""
	HoloSounds.play(HoloSounds.DRAW_SHORT)
	# Eigentümer gleich markieren, wenn er in einem Haus steht, das ein HQ werden kann
	var house: Variant = PlayerHq.building_of(agent)
	var site_node := PlayerHq.site()
	if site_node != null and house != null and PlayerHq.building_problem(house) == "":
		site_node.call("mark", house)
	queue_redraw()


func close() -> void:
	visible = false
	set_process(false)
	agent = null
	_hover = -1
	mouse_default_cursor_shape = Control.CURSOR_ARROW


func _process(delta: float) -> void:
	if agent == null or not is_instance_valid(agent) or not agent.is_alive():
		close()
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = POLL
		queue_redraw()   # Gründe, Eigentümer, Guthaben ändern sich ohne Signal
	if _notice != "" and Time.get_ticks_msec() >= _notice_until:
		_notice = ""
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _hit((event as InputEventMouseMotion).position)
		if hit != _hover:
			_hover = hit
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit >= 0 else Control.CURSOR_ARROW
			if hit >= 0:
				HoloSounds.play(HoloSounds.HIGHLIGHT)
			queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		accept_event()
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if not _panel.has_point(mb.position) or _close.grow(3.0).has_point(mb.position):
			HoloSounds.play(HoloSounds.CANCEL)
			close()
			return
		var hit := _hit(mb.position)
		if hit >= 0:
			_press(_buttons[hit])
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE or key == KEY_H:
			HoloSounds.play(HoloSounds.CANCEL)
			close()
			get_viewport().set_input_as_handled()


func _hit(pos: Vector2) -> int:
	for i in _buttons.size():
		if (_buttons[i]["rect"] as Rect2).has_point(pos):
			return i
	return -1


# ==============================================================================
#  KNÖPFE
# ==============================================================================

func _press(button: Dictionary) -> void:
	var why := String(button["why"])
	if why != "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(why, COL_BAD)
		return
	var arg := String(button["arg"])
	if PlayerHq.me() != 0 and String(button["action"]) != "mark":
		_net_press(String(button["action"]), arg)   # Multiplayer Stufe 4: Befehl HQ, gebucht beim Besitzer
		return
	var result := ""
	match String(button["action"]):
		"establish":
			result = PlayerHq.establish(agent)
		"upgrade":
			result = PlayerHq.upgrade(agent, arg)
		"agent":
			result = PlayerHq.buy_agent(agent, arg)
		"replicate":
			result = PlayerHq.replicate(agent, arg)
		"repair":
			result = PlayerHq.repair_radar(agent)
		"mark":
			var site_node := PlayerHq.site()
			if site_node != null:
				site_node.call("mark", null if PlayerHq.marked_house() != null else PlayerHq.building_of(agent))
			HoloSounds.play(HoloSounds.BUTTON)
			queue_redraw()
			return
	if result != "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(result, COL_BAD)
		return
	HoloSounds.play(HoloSounds.WEAPON_SOLID)
	_flash(_done_text(String(button["action"]), arg) + "  ·  " + _terms(), COL_GOLD)


func _done_text(action: String, arg: String) -> String:
	match action:
		"establish":
			return "HQ ESTABLISHED"
		"upgrade":
			return "%s INSTALLED" % String(PlayerHq.UPGRADE_TITLES.get(arg, arg))
		"agent":
			return "HQ AGENT HIRED (%s)" % ("OUTSIDE" if arg == PlayerHq.SIDE_OUT else "INSIDE")
		"replicate":
			return "%s REPLICATED" % Weapons.display_name(arg).to_upper()
		"repair":
			return "RADAR REBUILT"
	return "DONE"


func _terms() -> String:
	return "PAID WHEN THE MISSION IS WON" if PlayerHq.pending_mode() else "BOOKED AT ONCE"


func _flash(text: String, color: Color) -> void:
	_notice = text
	_notice_color = color
	_notice_until = Time.get_ticks_msec() + NOTICE_MS
	queue_redraw()


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	if agent == null or not is_instance_valid(agent):
		return
	_buttons.clear()
	var font := get_theme_default_font()
	var house: Variant = PlayerHq.building_of(agent)
	var mine := house != null and PlayerHq.is_hq(house, PlayerHq.me())   # Multiplayer Stufe 4: das EIGENE HQ
	# Höhe nach Inhalt (erst rechnen, dann zeichnen: die Zeilen setzen die Knöpfe)
	var body_h := 120.0
	if mine:
		var chips := PlayerHq.replicable(agent).size() if PlayerHq.has_upgrade("armory") else 0
		var chip_rows := ceili(float(chips) / float(_chips_per_row())) if chips > 0 else 1
		body_h = 26.0 + PlayerHq.UPGRADES.size() * ROW_H + 18.0 + 26.0 + ROW_H + 18.0 + 26.0 + chip_rows * (CHIP_H + CHIP_GAP) + 10.0
		if bool(PlayerHq.record().get("radar_down", false)):
			body_h += ROW_H
	elif house != null:
		var owner_lines := ceili(float(PlayerHq.owner_rows(house).size()) / 2.0)
		body_h = 26.0 + 4.0 * 26.0 + 16.0 + 40.0 + 30.0 + maxf(float(owner_lines), 1.0) * OWNER_ROW_H + 12.0
	var h := PAD + 44.0 + 28.0 + body_h + 34.0 + PAD
	var pos := ((size - Vector2(W, h)) * 0.5).floor()
	pos.y = maxf(pos.y, 84.0)
	_panel = Rect2(pos, Vector2(W, h))
	_close = Rect2(_panel.end.x - PAD - 14.0, pos.y + PAD - 2.0, 14.0, 14.0)
	draw_rect(Rect2(Vector2.ZERO, size), COL_DIM)
	draw_style_box(_style, _panel)
	var x := pos.x + PAD
	var y := pos.y + PAD + 14.0
	var code := PlayerHq.code_of(house) if house != null else ""
	var title := "HQ CONSOLE" if mine else ("ESTABLISH HQ" if house != null else "HEADQUARTERS")
	draw_string(font, Vector2(x, y), "%s%s  ·  AGENT %d" % [title, ("  ·  BLDG " + code) if code != "" else "", int(agent.number)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_TITLE)
	draw_string(font, Vector2(x, y + 17.0), _hint(mine, house != null), HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, 10, COL_HINT)
	var c := _close.grow(-3.0)
	draw_line(c.position, c.end, COL_HINT, 1.5)
	draw_line(Vector2(c.end.x, c.position.y), Vector2(c.position.x, c.end.y), COL_HINT, 1.5)
	y = pos.y + PAD + 44.0
	y = _draw_status(font, x, y, mine)
	if mine:
		y = _draw_console(font, x, y)
	elif house != null:
		y = _draw_establish(font, x, y, house)
	else:
		y = _draw_outside(font, x, y)
	# Infozeile: Meldung, sonst der Grund des überfahrenen Knopfs
	var info := _notice
	var info_color := _notice_color
	if info == "" and _hover >= 0 and _hover < _buttons.size():
		info = String(_buttons[_hover]["why"])
		info_color = COL_BAD
		if info == "":
			info = String(_buttons[_hover].get("tip", ""))
			info_color = COL_TEXT
	var info_rect := Rect2(x, _panel.end.y - PAD - 26.0, W - PAD * 2.0, 24.0)
	draw_rect(info_rect, COL_SLOT)
	draw_rect(info_rect, COL_SLOT_EDGE, false, 1.0)
	if info != "":
		draw_string(font, info_rect.position + Vector2(8.0, 16.0), info, HORIZONTAL_ALIGNMENT_LEFT, info_rect.size.x - 16.0, 11, info_color)
	for i in _buttons.size():
		_draw_button(font, _buttons[i], i == _hover)


func _hint(mine: bool, inside: bool) -> String:
	if mine:
		return "Buy upgrades and HQ agents  ·  Click a weapon to replicate it  ·  H / Esc: close"
	if inside:
		return "Eliminate or persuade every owner of this building, then establish your HQ here  ·  H / Esc: close"
	return "Walk an agent into a building to set up an HQ  ·  H / Esc: close"


## Guthaben, Radar, Strom, Buchungsart – und rot, wenn Kaufen gesperrt ist
func _draw_status(font: Font, x: float, y: float, mine: bool) -> float:
	var parts: Array = [["CREDITS " + Kit.credits_text(CyberLabs.credits()), COL_GOLD]]
	if PlayerHq.hq_entry() != null:
		var rec := PlayerHq.record()
		var supply := PlayerHq.supply_problem()
		parts.append(["RADAR " + ("DESTROYED" if bool(rec.get("radar_down", false)) or supply == PlayerHq.ERR_RADAR else "ONLINE"),
			COL_BAD if supply == PlayerHq.ERR_RADAR else COL_OK])
		parts.append(["POWER " + ("OFF" if supply == PlayerHq.ERR_NO_POWER else "ON"), COL_BAD if supply == PlayerHq.ERR_NO_POWER else COL_OK])
	parts.append([_terms(), COL_HINT])
	var at := x
	for part: Array in parts:
		draw_string(font, Vector2(at, y), String(part[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, part[1])
		at += font.get_string_size(String(part[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 18.0
	if mine:
		var supply := PlayerHq.supply_problem()
		if supply != "":
			draw_string(font, Vector2(x, y + 16.0), "BUYING LOCKED – %s" % supply, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_BAD)
	return y + 28.0


func _draw_establish(font: Font, x: float, y: float, house) -> float:
	_caption(font, x, y, "REQUIREMENTS")
	y += 22.0
	var building := PlayerHq.building_problem(house)
	var owners := PlayerHq.owners_left(house)
	var left := int(owners.get("left", 0))
	var checking := int(owners.get("checking", 0))
	var other: Variant = PlayerHq.hq_entry()
	var rows: Array = [
		[building == "", "BUILDING CAN BE TAKEN" if building == "" else building],
		[left == 0 and checking == 0, "ALL OWNERS ELIMINATED OR PERSUADED" if left == 0 and checking == 0
			else (PlayerHq.owners_text(owners) if left > 0 else "%s (%d)" % [PlayerHq.ERR_CHECKING, checking])],
		[other == null, "NO OTHER HQ" if other == null else "YOUR HQ IS BLDG %s · %d M AWAY" % [PlayerHq.code_of(other),
			roundi(_distance_to(other))]],
		[CyberLabs.credits() >= PlayerHq.ESTABLISH_COST, "COST " + Kit.credits_text(PlayerHq.ESTABLISH_COST)],
	]
	for row: Array in rows:
		_check(font, x, y, bool(row[0]), String(row[1]))
		y += 26.0
	y += 8.0
	y = _draw_owners(font, x, y, house)
	_buttons.append({"rect": Rect2(x, y, 300.0, 30.0), "action": "establish", "arg": "", "why": PlayerHq.site_problem(agent),
		"label": "ESTABLISH HQ · " + Kit.credits_text(PlayerHq.ESTABLISH_COST),
		"tip": "Your HQ: a radar on the roof, keycards, upgrades, HQ agents and an armory."})
	return y + 40.0


## WER SIND DIE EIGENTÜMER (siehe Kopf): „OWNERS · 2 OF 4 LEFT“, Knopf MARK OWNERS, dann zwei Spalten „3F9A  FLOOR 3“ – offen rot,
## erledigt grün und durchgestrichen
func _draw_owners(font: Font, x: float, y: float, house) -> float:
	var rows := PlayerHq.owner_rows(house)
	var left := 0
	for row: Dictionary in rows:
		if String(row["state"]) == "open":
			left += 1
	var checking := int(PlayerHq.owners_left(house).get("checking", 0))
	var head := "OWNERS  ·  %d OF %d LEFT" % [left, rows.size()]
	if checking > 0:
		head += "  ·  CHECKING %d FLOOR%s" % [checking, "S" if checking > 1 else ""]
	_caption(font, x, y, head)
	var marked: bool = PlayerHq.marked_house() == house
	_buttons.append({"rect": Rect2(x + W - PAD * 2.0 - BTN_W, y - 4.0, BTN_W, 20.0), "action": "mark", "arg": "", "why": "",
		"label": "MARKERS ON" if marked else "MARK OWNERS",
		"tip": "Red frames over every owner left (also through floors) and red dots on the minimap."})
	y += 26.0
	if rows.is_empty():
		draw_string(font, Vector2(x, y + 12.0), "Nobody lives here." if checking == 0 else "Checking the floors …",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
		return y + OWNER_ROW_H + 12.0
	var col_w := (W - PAD * 2.0) * 0.5
	for i in rows.size():
		var row: Dictionary = rows[i]
		var open := String(row["state"]) == "open"
		var at := Vector2(x + float(i % 2) * col_w, y + float(i / 2) * OWNER_ROW_H + 12.0)
		var status := String(row["where"]) if open else ("ELIMINATED" if String(row["state"]) == "dead" else "PERSUADED")
		var color := COL_BAD if open else COL_OK
		draw_string(font, at, String(row["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
		var id_w := font.get_string_size(String(row["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		if not open:
			draw_line(at + Vector2(0.0, -4.0), at + Vector2(id_w, -4.0), COL_OK, 1.0)
		draw_string(font, at + Vector2(48.0, 0.0), status, HORIZONTAL_ALIGNMENT_LEFT, col_w - 56.0, 11, color if not open else COL_TEXT)
	return y + ceilf(float(rows.size()) / 2.0) * OWNER_ROW_H + 12.0


func _draw_outside(font: Font, x: float, y: float) -> float:
	var other: Variant = PlayerHq.hq_entry()
	if other != null:
		draw_string(font, Vector2(x, y + 10.0), "YOUR HQ: BLDG %s · %d M AWAY" % [PlayerHq.code_of(other), roundi(_distance_to(other))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COL_GOLD)
		draw_string(font, Vector2(x, y + 32.0), "Walk in to buy upgrades, HQ agents or weapons.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT)
	else:
		draw_string(font, Vector2(x, y + 10.0), PlayerHq.ERR_OUTSIDE, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COL_BAD)
		draw_string(font, Vector2(x, y + 32.0), "Take any building: kill or persuade everyone who owns it, then establish your HQ.",
			HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, 11, COL_TEXT)
	return y + 60.0


func _draw_console(font: Font, x: float, y: float) -> float:
	var inner := W - PAD * 2.0
	var counts: Dictionary = {}
	var site_node := PlayerHq.site()
	if site_node != null:
		counts = site_node.call("guard_counts")
	_caption(font, x, y, "UPGRADES")
	y += 18.0
	for name: String in PlayerHq.UPGRADES:
		var row := Rect2(x, y, inner, ROW_H - 4.0)
		draw_rect(row, COL_SLOT)
		draw_rect(row, COL_SLOT_EDGE, false, 1.0)
		var installed := PlayerHq.has_upgrade(name)
		draw_string(font, row.position + Vector2(8.0, 13.0), String(PlayerHq.UPGRADE_TITLES[name]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			COL_GOLD if installed else COL_TITLE)
		var text := String(PlayerHq.UPGRADE_TEXT[name])
		var kind := String({"snipers": "sniper", "patrol_out": "out", "patrol_in": "in"}.get(name, ""))
		if installed and counts.has(kind):
			var line: Array = counts[kind]
			text += "  (%d/%d ON DUTY)" % [int(line[0]), int(line[1])]
		draw_string(font, row.position + Vector2(8.0, 26.0), text, HORIZONTAL_ALIGNMENT_LEFT, inner - BTN_W - 24.0, 10, COL_TEXT)
		var btn := Rect2(row.end.x - BTN_W - 5.0, row.position.y + (row.size.y - BTN_H) * 0.5, BTN_W, BTN_H)
		if installed:
			draw_string(font, btn.position + Vector2(0.0, 15.0), "INSTALLED", HORIZONTAL_ALIGNMENT_CENTER, BTN_W, 11, COL_OK)
		else:
			_buttons.append({"rect": btn, "action": "upgrade", "arg": name, "why": PlayerHq.upgrade_problem(agent, name),
				"label": "BUY " + Kit.credits_text(int(PlayerHq.UPGRADE_COST[name])), "tip": text})
		y += ROW_H
	y += 8.0
	# HQ-AGENTEN
	var rec := PlayerHq.record()
	_caption(font, x, y, "HQ AGENTS  %d / %d" % [PlayerHq.agent_count(), PlayerHq.AGENTS_MAX])
	y += 18.0
	var row := Rect2(x, y, inner, ROW_H - 4.0)
	draw_rect(row, COL_SLOT)
	draw_rect(row, COL_SLOT_EDGE, false, 1.0)
	draw_string(font, row.position + Vector2(8.0, 13.0), "OUTSIDE %d  ·  INSIDE %d" % [int(rec.get("agents_out", 0)),
		int(rec.get("agents_in", 0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_TITLE)
	draw_string(font, row.position + Vector2(8.0, 26.0), "Armed agents who patrol your HQ. Killed = gone.", HORIZONTAL_ALIGNMENT_LEFT,
		inner - BTN_W * 2.0 - 30.0, 10, COL_TEXT)
	for i in 2:
		var side: String = [PlayerHq.SIDE_OUT, PlayerHq.SIDE_IN][i]
		var btn := Rect2(row.end.x - (BTN_W + 5.0) * float(2 - i), row.position.y + (row.size.y - BTN_H) * 0.5, BTN_W, BTN_H)
		_buttons.append({"rect": btn, "action": "agent", "arg": side, "why": PlayerHq.agent_problem(agent, side),
			"label": "+ %s %s" % ["OUTSIDE" if i == 0 else "INSIDE", Kit.credits_text(PlayerHq.AGENT_COST)],
			"tip": "Hire an HQ agent who patrols %s the building." % ("around" if i == 0 else "inside")})
	y += ROW_H
	# RADAR
	if bool(rec.get("radar_down", false)):
		var r := Rect2(x, y, inner, ROW_H - 4.0)
		draw_rect(r, COL_SLOT)
		draw_rect(r, COL_BAD, false, 1.0)
		draw_string(font, r.position + Vector2(8.0, 19.0), "RADAR DESTROYED – rebuild it to buy again.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_BAD)
		_buttons.append({"rect": Rect2(r.end.x - BTN_W - 5.0, r.position.y + (r.size.y - BTN_H) * 0.5, BTN_W, BTN_H),
			"action": "repair", "arg": "", "why": PlayerHq.repair_problem(agent),
			"label": "REPAIR " + Kit.credits_text(PlayerHq.RADAR_REPAIR_COST), "tip": "Rebuild the roof radar."})
		y += ROW_H
	y += 8.0
	# WAFFENKAMMER
	_caption(font, x, y, "ARMORY  ·  REPLICATE FOR %d %% OF THE SHOP PRICE" % roundi(PlayerHq.REPLICATE_SHARE * 100.0))
	y += 18.0
	if not PlayerHq.has_upgrade("armory"):
		draw_string(font, Vector2(x, y + 15.0), "Buy the ARMORY upgrade to replicate weapons.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
		return y + CHIP_H + CHIP_GAP
	var ids := PlayerHq.replicable(agent)
	if ids.is_empty():
		draw_string(font, Vector2(x, y + 15.0), "Nothing to replicate.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
		return y + CHIP_H + CHIP_GAP
	var per_row := _chips_per_row()
	for i in ids.size():
		var cx := x + float(i % per_row) * (CHIP_W + CHIP_GAP)
		var cy := y + float(i / per_row) * (CHIP_H + CHIP_GAP)
		var id: String = ids[i]
		_buttons.append({"rect": Rect2(cx, cy, CHIP_W, CHIP_H), "action": "replicate", "arg": id,
			"why": PlayerHq.replicate_problem(agent, id), "chip": true,
			"label": "%s  %s" % [Weapons.short_name(id).to_upper(), Kit.credits_text(PlayerHq.replicate_price(id))],
			"tip": "Replicate %s into this agent's inventory." % Weapons.display_name(id)})
	return y + ceilf(float(ids.size()) / float(per_row)) * (CHIP_H + CHIP_GAP)


func _chips_per_row() -> int:
	return maxi(int((W - PAD * 2.0 + CHIP_GAP) / (CHIP_W + CHIP_GAP)), 1)


func _draw_button(font: Font, button: Dictionary, lit: bool) -> void:
	var r: Rect2 = button["rect"]
	var free := String(button["why"]) == ""
	var fill := COL_BTN if free else COL_BTN_OFF
	if lit:
		fill = fill.lightened(0.25)
	draw_rect(r, fill)
	draw_rect(r, COL_HOVER if lit else (COL_GOLD if free else COL_SLOT_EDGE), false, 1.0)
	var size_px := 11 if not button.get("chip", false) else 10
	draw_string(font, r.position + Vector2(0.0, r.size.y * 0.5 + 4.0), String(button["label"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
		size_px, Color.WHITE if free else COL_HINT)


func _caption(font: Font, x: float, y: float, text: String) -> void:
	draw_string(font, Vector2(x, y + 10.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_HINT)


func _check(font: Font, x: float, y: float, ok: bool, text: String) -> void:
	var box := Rect2(x, y + 2.0, 14.0, 14.0)
	draw_rect(box, COL_SLOT)
	draw_rect(box, COL_OK if ok else COL_BAD, false, 1.0)
	if ok:
		draw_polyline(PackedVector2Array([box.position + Vector2(3, 7), box.position + Vector2(6, 11), box.position + Vector2(11, 3)]),
			COL_OK, 2.0)
	else:
		draw_line(box.position + Vector2(3, 3), box.end - Vector2(3, 3), COL_BAD, 1.5)
		draw_line(Vector2(box.end.x - 3, box.position.y + 3), Vector2(box.position.x + 3, box.end.y - 3), COL_BAD, 1.5)
	draw_string(font, Vector2(x + 22.0, y + 14.0), text, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0 - 22.0, 12, COL_TEXT if ok else COL_BAD)


func _distance_to(house) -> float:
	var door := CyberLabs.door_of(house)
	return Vector2(door.x - agent.global_position.x, door.z - agent.global_position.z).length()


# ==============================================================================
#  MEHRSPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6)
# ==============================================================================
## Kaufen über den Befehl HQ (verbs_agent._hq → PlayerHq.net_command): Beim Host läuft er sofort (Ergebnis wie bisher), beim Mitspieler
## geht er zum Host – das Ergebnis kommt mit seinem HQ-Spiegel zurück (player_hq_site._net_apply → net_result).

func _net_press(action: String, arg: String) -> void:
	var cmd = Command.make(Squads.LOCAL_PLAYER, Command.HQ, [agent])
	cmd.arg = {"what": action, "arg": arg}
	var res: Dictionary = VerbsAgent.run(cmd)
	if str(res.get("branch", "")) == "forwarded":
		HoloSounds.play(HoloSounds.BUTTON)
		_flash("REQUEST SENT …", COL_TEXT)
		return
	net_result({"what": action, "arg": arg, "why": str(res.get("why", "")) if not bool(res.get("ok", false)) else ""})


## Ergebnis eines HQ-Befehls ({"what", "arg", "why"}; why "" = erledigt) – wie die Rückmeldung von _press
func net_result(last: Dictionary) -> void:
	if not visible:
		return
	var why := str(last.get("why", ""))
	if why != "":
		HoloSounds.play(HoloSounds.WEAPON_SELL)
		_flash(why, COL_BAD)
		return
	HoloSounds.play(HoloSounds.WEAPON_SOLID)
	_flash(_done_text(str(last.get("what", "")), str(last.get("arg", ""))) + "  ·  " + _terms(), COL_GOLD)
