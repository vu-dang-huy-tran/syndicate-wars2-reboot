extends Control
## job_board.gd – die AUFTRAGSTAFEL des freien Spiels (Nutzer 2026-10-25: „Jobs sind zeitlich begrenzt, ich kann sie annehmen oder
## nicht, wenn ich sie nicht lösen kann, kostet mich das Geld“; Aufträge und Regeln in mission/free_jobs.gd). Taste J öffnet und
## schließt sie, Esc und ein Klick daneben schließen. Gezeichnet im Stil des HQ-Fensters (ui/hq_window.gd).
## OBEN die ANGEBOTE: Ziel, Lohn, Frist nach der Annahme, was ein Scheitern kostet, wie lange das Angebot noch steht – ACCEPT / DECLINE.
## DARUNTER die ANGENOMMENEN: Nummer in ihrer Farbe, Fortschritt, Restzeit – ABANDON (kostet wie ein Scheitern).
## Unten das Guthaben und die Regel in einem Satz. Ein offenes Fenster hält das Spiel NICHT an – die Fristen laufen weiter.

const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")

const W := 700.0
const PAD := 16.0
const ROW_H := 46.0
const BTN_W := 96.0
const BTN_H := 22.0

const COL_BG := Color(0.05, 0.03, 0.11, 0.97)
const COL_BORDER := Color(0.45, 0.3, 0.8)
const COL_DIM := Color(0.0, 0.0, 0.02, 0.35)
const COL_TITLE := Color(0.3, 0.95, 1.0)
const COL_TEXT := Color(0.6, 0.85, 1.0)
const COL_HINT := Color(0.45, 0.52, 0.78)
const COL_SLOT := Color(0.025, 0.018, 0.06)
const COL_SLOT_EDGE := Color(0.3, 0.21, 0.55)
const COL_HOVER := Color(0.62, 0.5, 1.0)
const COL_GOLD := Color(1.0, 0.82, 0.3)
const COL_OK := Color(0.08, 0.52, 0.46, 0.55)
const COL_NO := Color(0.5, 0.12, 0.14, 0.55)
const COL_BAD := Color(1.0, 0.36, 0.3)

var _jobs: Node = null
var _panel := Rect2()
var _close := Rect2()
var _buttons: Array = []   # {"rect", "action", "job", "label", "fill"}
var _hover := -1
var _notice := ""
var _notice_until := 0
var _style: StyleBoxFlat


func _init() -> void:
	name = "JobBoard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_style = StyleBoxFlat.new()
	_style.bg_color = COL_BG
	_style.border_color = COL_BORDER
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(3)


func setup(jobs: Node) -> void:
	_jobs = jobs
	if jobs.has_signal("changed"):
		jobs.changed.connect(func() -> void:
			if visible:
				queue_redraw())


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	var hud := get_parent()
	for other: String in ["weapon_picker", "hq_window"]:
		var window: Variant = hud.get(other) if hud != null else null
		if window is Control and (window as Control).visible and (window as Object).has_method("close"):
			(window as Object).call("close")
	visible = true
	_notice = ""
	HoloSounds.play(HoloSounds.DRAW_SHORT)
	queue_redraw()


func close() -> void:
	visible = false
	_hover = -1
	mouse_default_cursor_shape = Control.CURSOR_ARROW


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
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.keycode == KEY_J):
		HoloSounds.play(HoloSounds.CANCEL)
		close()
		get_viewport().set_input_as_handled()


func _hit(pos: Vector2) -> int:
	for i in _buttons.size():
		if (_buttons[i]["rect"] as Rect2).has_point(pos):
			return i
	return -1


func _press(button: Dictionary) -> void:
	var job = button["job"]
	if _jobs.has_method("net_on") and bool(_jobs.call("net_on")):
		_net_press(String(button["action"]), job)   # Multiplayer Stufe 4 (2026-11-18): Befehl JOB beim Host
		return
	match String(button["action"]):
		"accept":
			var why := String(_jobs.call("accept", job))
			if why != "":
				HoloSounds.play(HoloSounds.WEAPON_SELL)
				_flash(why)
			else:
				HoloSounds.play(HoloSounds.MAP_LOCK)
		"decline":
			_jobs.call("decline", job)
			HoloSounds.play(HoloSounds.CANCEL)
		"abandon":
			_jobs.call("abandon", job)
	queue_redraw()


func _flash(text: String) -> void:
	_notice = text
	_notice_until = Time.get_ticks_msec() + 2500


func _draw() -> void:
	if _jobs == null or not is_instance_valid(_jobs):
		return
	_buttons.clear()
	var font := get_theme_default_font()
	var list: Array = _jobs.call("jobs")
	var offers := 0
	for job in list:
		if not job.accepted:
			offers += 1
	var active := list.size() - offers
	var rows := maxi(offers, 1) + maxi(active, 1)
	var h := PAD + 40.0 + 2.0 * 24.0 + float(rows) * ROW_H + 60.0 + PAD
	var pos := ((size - Vector2(W, h)) * 0.5).floor()
	pos.y = maxf(pos.y, 84.0)
	_panel = Rect2(pos, Vector2(W, h))
	_close = Rect2(_panel.end.x - PAD - 14.0, pos.y + PAD - 2.0, 14.0, 14.0)
	draw_rect(Rect2(Vector2.ZERO, size), COL_DIM)
	draw_style_box(_style, _panel)
	var x := pos.x + PAD
	var inner := W - PAD * 2.0
	draw_string(font, Vector2(x, pos.y + PAD + 14.0), "JOB BOARD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_TITLE)
	draw_string(font, Vector2(x, pos.y + PAD + 31.0), "Accept or decline offers  ·  failing or abandoning an accepted job costs money  ·  J / Esc: close",
		HORIZONTAL_ALIGNMENT_LEFT, inner, 10, COL_HINT)
	var c := _close.grow(-3.0)
	draw_line(c.position, c.end, COL_HINT, 1.5)
	draw_line(Vector2(c.end.x, c.position.y), Vector2(c.position.x, c.end.y), COL_HINT, 1.5)
	var y := pos.y + PAD + 40.0
	# ANGEBOTE
	draw_string(font, Vector2(x, y + 14.0), "OFFERS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
	y += 24.0
	if offers == 0:
		draw_string(font, Vector2(x, y + 20.0), "No offers right now – new ones come in over time.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
		y += ROW_H
	for job in list:
		if job.accepted:
			continue
		var row := Rect2(x, y, inner, ROW_H - 6.0)
		draw_rect(row, COL_SLOT)
		draw_rect(row, COL_SLOT_EDGE, false, 1.0)
		draw_string(font, row.position + Vector2(8.0, 15.0), String(_jobs.call("title_of", job)), HORIZONTAL_ALIGNMENT_LEFT,
			inner - BTN_W * 2.0 - 30.0, 12, COL_TEXT)
		var terms := "PAY %s  ·  TIME %s  ·  FAIL −%s  ·  %d M  ·  OFFER ENDS %s" % [Kit.credits_text(int(job.reward)),
			_jobs.call("clock_text", float(job.limit)), Kit.credits_text(int(job.penalty)), roundi(float(job.distance)),
			_jobs.call("clock_text", float(_jobs.call("time_left", job)))]
		draw_string(font, row.position + Vector2(8.0, 31.0), terms, HORIZONTAL_ALIGNMENT_LEFT, inner - BTN_W * 2.0 - 30.0, 10, COL_GOLD)
		var by := row.position.y + (row.size.y - BTN_H) * 0.5
		_buttons.append({"rect": Rect2(row.end.x - (BTN_W + 6.0) * 2.0, by, BTN_W, BTN_H), "action": "accept", "job": job,
			"label": "ACCEPT", "fill": COL_OK})
		_buttons.append({"rect": Rect2(row.end.x - (BTN_W + 6.0), by, BTN_W, BTN_H), "action": "decline", "job": job,
			"label": "DECLINE", "fill": COL_NO})
		y += ROW_H
	# ANGENOMMEN
	y += 4.0
	draw_string(font, Vector2(x, y + 14.0), "ACCEPTED  %d / %d" % [active, int(_jobs.call("max_active"))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		COL_HINT)
	y += 24.0
	if active == 0:
		draw_string(font, Vector2(x, y + 20.0), "None.", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_HINT)
		y += ROW_H
	for job in list:
		if not job.accepted:
			continue
		var row := Rect2(x, y, inner, ROW_H - 6.0)
		var color: Color = _jobs.call("color_of", job)
		draw_rect(row, COL_SLOT)
		draw_rect(row, color, false, 1.0)
		draw_string(font, row.position + Vector2(8.0, 15.0), "%d · %s" % [int(job.slot) + 1, String(_jobs.call("title_of", job))],
			HORIZONTAL_ALIGNMENT_LEFT, inner - BTN_W - 30.0, 12, color)
		var left := float(_jobs.call("time_left", job))
		draw_string(font, row.position + Vector2(8.0, 31.0), "PAY %s  ·  TIME LEFT %s  ·  FAIL −%s" % [Kit.credits_text(int(job.reward)),
			_jobs.call("clock_text", left), Kit.credits_text(int(job.penalty))], HORIZONTAL_ALIGNMENT_LEFT, inner - BTN_W - 30.0, 10,
			COL_BAD if left < 60.0 else COL_GOLD)
		_buttons.append({"rect": Rect2(row.end.x - BTN_W - 6.0, row.position.y + (row.size.y - BTN_H) * 0.5, BTN_W, BTN_H),
			"action": "abandon", "job": job, "label": "ABANDON", "fill": COL_NO})
		y += ROW_H
	# Fuß: Guthaben, Meldung
	var cash := int(_jobs.call("credits"))
	var foot := "CREDITS " + (Kit.credits_text(cash) if cash >= 0 else "– (NO PROFILE)")
	draw_string(font, Vector2(x, _panel.end.y - PAD - 8.0), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_GOLD)
	if _notice != "" and Time.get_ticks_msec() < _notice_until:
		draw_string(font, Vector2(x + 220.0, _panel.end.y - PAD - 8.0), _notice, HORIZONTAL_ALIGNMENT_LEFT, inner - 220.0, 12, COL_BAD)
	for i in _buttons.size():
		var b: Dictionary = _buttons[i]
		var r: Rect2 = b["rect"]
		var lit := i == _hover
		var fill: Color = b["fill"]
		draw_rect(r, fill.lightened(0.25) if lit else fill)
		draw_rect(r, COL_HOVER if lit else COL_SLOT_EDGE, false, 1.0)
		draw_string(font, r.position + Vector2(0.0, r.size.y * 0.5 + 4.0), String(b["label"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11,
			Color.WHITE)


# ==============================================================================
#  MEHRSPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6)
# ==============================================================================
## Annehmen/Ablehnen/Abbrechen gehen als Befehl JOB zum Host (free_jobs.net_request); die Tafel zeigt beim Mitspieler den Spiegel
## seiner eigenen Aufträge, das Guthaben aus dem eigenen Profil. Rückmeldung (Ton, Hinweis) wie im Einzelspieler.

func _net_press(action: String, job) -> void:
	var why := String(_jobs.call("net_request", action, job))
	match action:
		"accept":
			if why != "":
				HoloSounds.play(HoloSounds.WEAPON_SELL)
				_flash(why)
			else:
				HoloSounds.play(HoloSounds.MAP_LOCK)
		"decline":
			HoloSounds.play(HoloSounds.CANCEL)
		"abandon":
			if why != "":
				_flash(why)
	queue_redraw()
