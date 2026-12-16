extends BaseButton
## holo_button.gd – HOLO-KNOPF: ein BaseButton (pressed/toggled/button_group/disabled/Tastaturfokus/Enter wie jeder
## Godot-Knopf), den der Projektor aufbaut wie einen Kasten – nur in den Knopffarben des Originals: Cyanrand,
## Petrolfüllung. Ruhend durchscheinend, überfahren oder mit Fokus fast deckend und heller (flashy_draw_purple_button:
## DrawFlags 4 ↔ 0); gedrückt bzw. gewählt (toggle_mode) deckend mit weißlichem Rand. Die Beschriftung ist eine
## HoloLabel, die nach dem Aufbau eintippt.
##
## Überfahren mit der Maus holt den Fokus (focus_on_hover) – Maus und Tastatur teilen sich EINE Hervorhebung, wie die
## Liste des alten Menüs. Töne: Hervorheben (highlight_option), Klick (press_sound, Vorgabe button.wav; für ZURÜCK
## HoloSounds.CANCEL setzen, "" = still), Aufbau (draw_short). Unsichtbare oder wegklappende Knöpfe schlucken Klicks und
## Enter (Seitenwechsel).
##
## Eigene Inhalte (Untertitel, Abzeichen, Symbole) dürfen als Kinder hinein – sie bekommen die Größe des Knopfs nicht
## automatisch: Anker setzen (z. B. PRESET_FULL_RECT mit Rand) und mouse_filter IGNORE. Sie blenden nach dem Aufbau ein;
## HoloLabels darin tippen mit.
##
## ÖFFENTLICH
##   HoloButton.new(text := "", font_size := HoloStyle.BUTTON_FONT_SIZE)
##   signals von BaseButton (pressed, toggled, button_down, button_up) + appeared, vanished, draw_started, highlighted
##   var text: String, var font_size: int, var font_kind := "title", var align: HorizontalAlignment (Mitte)
##   var text_color: Color (Alpha 0 = Vorgabe), var icon: Texture2D (links), var icon_size := Vector2(0, 0) (0 = natürlich)
##   var chamfer, chamfer_size, accent (Variant: Color | true = primär | false), phase_time, fill_alpha
##   var press_sound := HoloSounds.BUTTON, var hover_sound := HoloSounds.HIGHLIGHT, var draw_sound := true
##   var focus_on_hover := true, var auto_appear := true
##   var label: HoloLabel        die Beschriftung (für Feineinstellungen: autowrap, uppercase …)
##   func appear(delay := 0.0) · vanish() · show_now() · hide_now() · has_appeared() · is_shown() · appear_duration()
##   func holo_retract(delay, seconds)   Aufbau rückwärts (Missionsstart, holo_stage.retract_all)
##   func is_hot() -> bool       überfahren oder fokussiert
##
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.3 (G8 „der erste Klick zählt“): Ein Linksklick-DRUCK
## (ohne double_click) auf einen Knopf, der sichtbar im Aufbau steht (frame.state DRAWING, noch nicht interaktiv), wird gemerkt
## (_early) statt verworfen. Sobald der Rahmen interaktiv wird (DRAWING ab phase_time oder SHOWN), die Maus noch über dem Knopf
## steht und er nicht disabled ist, löst er GENAU EINMAL aus wie ein normaler Klick (toggle wie BaseButton, pressed, Ton). Der
## gemerkte Druck verfällt, wenn die Maus den Knopf verlässt, der Rahmen nach WAITING/VANISHING/RETRACTING/HIDDEN geht
## (Seitenwechsel) oder der Knopf disabled wird. In WAITING (unsichtbar) und beim Wegklappen wird nie gemerkt; der zweite Druck
## eines Doppelklicks (double_click) auch nicht – ein Doppelklick auf einen Menüpunkt löst auf der nächsten Seite nichts aus.
## holo_frame.gd bleibt unverändert.

signal appeared
signal vanished
signal draw_started
signal highlighted

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloFrame = preload("res://scripts/ui/holo/holo_frame.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")

const ICON_GAP := 8.0

var text := "":
	set(value):
		text = value
		if label != null:
			label.text = value
		update_minimum_size()
var font_size := HoloStyle.BUTTON_FONT_SIZE:
	set(value):
		font_size = value
		if label != null:
			label.font_size = value
		update_minimum_size()
var font_kind := "title":
	set(value):
		font_kind = value
		if label != null:
			label.font_kind = value
		update_minimum_size()
var align := HORIZONTAL_ALIGNMENT_CENTER:
	set(value):
		align = value
		if label != null:
			label.horizontal_alignment = value
var text_color := Color(0, 0, 0, 0):
	set(value):
		text_color = value
		_refresh_look()
var icon: Texture2D = null:
	set(value):
		icon = value
		_layout_label()
		update_minimum_size()
		queue_redraw()
var icon_size := Vector2.ZERO:
	set(value):
		icon_size = value
		_layout_label()
		update_minimum_size()
		queue_redraw()
var chamfer := false:
	set(value):
		chamfer = value
		frame.chamfer = value
		queue_redraw()
var chamfer_size := HoloStyle.CHAMFER:
	set(value):
		chamfer_size = value
		frame.chamfer_size = value
		queue_redraw()
var accent: Variant = false:
	set(value):
		accent = value
		frame.accent = HoloStyle.accent_of(value)
		_refresh_look()
		queue_redraw()
var fill_alpha := HoloStyle.BUTTON_FILL_ALPHA:
	set(value):
		fill_alpha = value
		frame.fill_alpha = value
		queue_redraw()
var phase_time := HoloStyle.PHASE_TIME:
	set(value):
		phase_time = maxf(value, 0.01)
		frame.phase_time = phase_time
var press_sound := HoloSounds.BUTTON
var hover_sound := HoloSounds.HIGHLIGHT
var draw_sound := true
var focus_on_hover := true
var auto_appear := true

var frame: HoloFrame
var label: HoloLabel
var _hover := false
var _stage: Node = null
var _early := false               # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: Druck im sichtbaren Aufbau gemerkt (höchstens einer)


func _init(p_text := "", p_font_size := HoloStyle.BUTTON_FONT_SIZE) -> void:
	frame = HoloFrame.new(self, true)
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label = HoloLabel.new("", p_font_size, HoloStyle.COL_BUTTON_TEXT, font_kind)
	label.name = "Caption"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.cyan_lead = true
	add_child(label, false, Node.INTERNAL_MODE_FRONT)
	font_size = p_font_size
	text = p_text
	_layout_label()
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_focus_changed.bind(true))
	focus_exited.connect(_on_focus_changed.bind(false))
	pressed.connect(_on_pressed)
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	child_entered_tree.connect(_on_child_entered)


func _ready() -> void:
	_apply_content_alpha()
	_refresh_look()
	if auto_appear:
		_auto_start.call_deferred()
	visibility_changed.connect(_on_visibility_changed)
	# MENUE-MIX (2026-11-24): vor dem Einhängen gestaffelt gestartet, aber auf einer Sofort-Seite → beim Seitenaufbau schneller
	# Laser (SCHNELLER LASER 2026-11-25; erst jetzt im Baum, also erst jetzt bei der Bühne anmelden), sonst gleich ganz da
	if (frame.state == HoloFrame.State.WAITING or frame.state == HoloFrame.State.DRAWING) and HoloStyle.is_instant(self):
		if HoloStyle.fast_build(self):
			frame.phase_time = minf(frame.phase_time, HoloStyle.FAST_PHASE)
			_register()
		else:
			show_now()


func _exit_tree() -> void:
	_unregister()


func _auto_start() -> void:
	if frame.state == HoloFrame.State.IDLE and is_visible_in_tree():
		appear(0.0)


func _on_visibility_changed() -> void:
	if visible and auto_appear and frame.state == HoloFrame.State.IDLE and is_inside_tree():
		_auto_start.call_deferred()


# ==============================================================================
#  AUFBAU
# ==============================================================================

func appear(delay := 0.0) -> void:
	_early = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: neuer Aufbau – ein alter Druck gilt nicht
	if HoloStyle.is_instant(self):
		# Sofort-Seite (Lobby): beim Seitenaufbau schneller Laser (SCHNELLER LASER 2026-11-25), später Dazugekommenes sofort da
		if not HoloStyle.fast_build(self):
			show_now()
			return
		frame.phase_time = minf(frame.phase_time, HoloStyle.FAST_PHASE)
	frame.appear(delay)
	_apply_content_alpha()
	set_process(true)
	_register()
	queue_redraw()


func vanish() -> void:
	_early = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: Seitenwechsel
	frame.vanish()
	set_process(true)
	queue_redraw()
	if frame.state == HoloFrame.State.HIDDEN:
		_apply_content_alpha()
		vanished.emit()


## Den Aufbau rückwärts (Missionsstart, holo_stage.retract_all) – wie holo_box.retract
func holo_retract(delay: float, seconds: float) -> void:
	_early = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8
	frame.retract(delay, seconds)
	set_process(true)
	_register()
	queue_redraw()
	if frame.state == HoloFrame.State.HIDDEN:
		_apply_content_alpha()


func show_now() -> void:
	frame.show_now()
	_apply_content_alpha()
	_unregister()
	queue_redraw()
	appeared.emit()
	# „sofort ganz da“ gilt auch für die Schrift darin (appeared hat sie eben erst losgeschickt)
	label.finish()
	for node: Node in find_children("*", "", true, false):
		if node.has_method("holo_framed"):
			node.call("finish")


func hide_now() -> void:
	_early = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8
	frame.hide_now()
	_apply_content_alpha()
	_unregister()
	queue_redraw()


func has_appeared() -> bool:
	return frame.state == HoloFrame.State.SHOWN or (frame.state == HoloFrame.State.DRAWING and frame.t >= frame.duration())


func is_shown() -> bool:
	return frame.is_shown()


func appear_duration() -> float:
	return frame.duration() + HoloStyle.CONTENT_FADE


func holo_appear(delay: float) -> void:
	appear(delay)


func holo_duration() -> float:
	return appear_duration()


func holo_frame() -> HoloFrame:
	return frame


func is_hot() -> bool:
	return not disabled and (_hover or has_focus())


func _process(delta: float) -> void:
	var events := frame.update(delta)
	if events & HoloFrame.EV_STARTED:
		draw_started.emit()
		if draw_sound:
			HoloSounds.play(HoloSounds.DRAW_SHORT)
	if events & HoloFrame.EV_APPEARED:
		appeared.emit()
	if events & HoloFrame.EV_VANISHED:
		vanished.emit()
	_apply_content_alpha()
	queue_redraw()
	_early_check()   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: gemerkter Druck auslösen oder verwerfen
	if not frame.animating():
		_unregister()
		set_process(false)


func _draw() -> void:
	_update_caption_color()   # disabled/button_pressed ändern sich ohne eigene Meldung – BaseButton zeichnet dann neu
	var lit := is_hot() and frame.state == HoloFrame.State.SHOWN
	var mode := get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	frame.draw_body(self, lit, down, disabled)
	if icon != null and frame.content_alpha() > 0.0:
		var r := _icon_rect()
		draw_texture_rect(icon, r, false, Color(1, 1, 1, frame.content_alpha() * (0.45 if disabled else 1.0)))


# ==============================================================================
#  EINGABE UND ZUSTAND
# ==============================================================================

## Unsichtbar, im Aufbau (Phase 1) oder beim Wegklappen: Klicks und Enter schlucken, nichts auslösen.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: ein Linksklick-DRUCK ohne double_click im sichtbaren Aufbau (DRAWING) wird gemerkt –
## _early_check löst ihn aus, sobald der Rahmen interaktiv ist (siehe Kopf)
func _gui_input(event: InputEvent) -> void:
	if not frame.is_interactive():
		if event is InputEventMouseButton or event.is_action("ui_accept"):
			var mouse := event as InputEventMouseButton
			if mouse != null and mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed and not mouse.double_click \
					and frame.state == HoloFrame.State.DRAWING and not disabled:
				_early = true
			accept_event()


## PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: gemerkten Druck prüfen (je Bild aus _process, solange der Rahmen läuft) – verwerfen bei
## disabled oder einem Rahmen in WAITING/VANISHING/RETRACTING/HIDDEN/IDLE; auslösen, sobald er interaktiv ist (genau einmal)
func _early_check() -> void:
	if not _early:
		return
	var st := frame.state
	if disabled or st == HoloFrame.State.WAITING or st == HoloFrame.State.VANISHING \
			or st == HoloFrame.State.RETRACTING or st == HoloFrame.State.HIDDEN or st == HoloFrame.State.IDLE:
		_early = false
		return
	if not frame.is_interactive() or not is_visible_in_tree():
		return
	_early = false
	_early_fire()


## PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: wie ein normaler Klick – toggle_mode schaltet um (set_pressed: Gruppe, toggled; ein
## gedrückter Knopf einer Gruppe ohne allow_unpress bleibt gedrückt wie bei BaseButton), dann pressed (der Ton kommt aus _on_pressed)
func _early_fire() -> void:
	if toggle_mode:
		var keep := button_pressed and button_group != null and not button_group.allow_unpress
		if not keep:
			button_pressed = not button_pressed
	pressed.emit()
	queue_redraw()


func _on_mouse_entered() -> void:
	_hover = true
	if disabled or not frame.is_interactive():
		queue_redraw()
		return
	if focus_on_hover and focus_mode != Control.FOCUS_NONE and not has_focus():
		grab_focus()   # der Fokuswechsel spielt den Ton
	else:
		_highlight()
	_refresh_look()


func _on_mouse_exited() -> void:
	_hover = false
	_early = false   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G8: Maus raus – der gemerkte Druck verfällt
	_refresh_look()


func _on_focus_changed(on: bool) -> void:
	if on and not disabled:
		_highlight()
	_refresh_look()


func _highlight() -> void:
	if hover_sound != "" and frame.is_interactive():
		HoloSounds.play(hover_sound)
	highlighted.emit()


func _on_pressed() -> void:
	if press_sound != "":
		HoloSounds.play(press_sound)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			if frame != null and frame.animating():
				_register.call_deferred()
		NOTIFICATION_RESIZED:
			_layout_label()


func _refresh_look() -> void:
	queue_redraw()


## Schriftfarbe nach Zustand: ruhend durchscheinend (Original Geistermodus), hervorgehoben/gewählt hell
func _update_caption_color() -> void:
	if label == null:
		return
	var base := text_color if text_color.a > 0.0 else HoloStyle.COL_BUTTON_TEXT
	var wanted := Color(base, 0.82)
	if disabled:
		wanted = Color(HoloStyle.COL_DISABLED, 0.85)
	elif is_hot() or button_pressed or get_draw_mode() == BaseButton.DRAW_PRESSED:
		wanted = HoloStyle.COL_WHITE if text_color.a <= 0.0 else base.lightened(0.25)
	if label.color != wanted:
		label.color = wanted


# ==============================================================================
#  MASSE
# ==============================================================================

func _get_minimum_size() -> Vector2:
	var caption := label.get_combined_minimum_size() if label != null else Vector2.ZERO
	if label != null and text != "":
		# Beschriftung kürzt sich selbst (clip_text) – ihre natürliche Breite zählt trotzdem für den Knopf
		caption.x = label.natural_width()
	var w := caption.x + HoloStyle.BUTTON_PAD_X * 2.0
	var h := caption.y + HoloStyle.BUTTON_PAD_Y * 2.0
	if icon != null:
		var isz := _icon_natural()
		w += isz.x + (ICON_GAP if text != "" else 0.0)
		h = maxf(h, isz.y + HoloStyle.BUTTON_PAD_Y * 2.0)
	if chamfer:
		w += chamfer_size * 0.5
	return Vector2(ceilf(w), ceilf(h))


func _icon_natural() -> Vector2:
	if icon == null:
		return Vector2.ZERO
	if icon_size.x > 0.0 and icon_size.y > 0.0:
		return icon_size
	return Vector2(icon.get_size())


func _icon_rect() -> Rect2:
	var isz := _icon_natural()
	if isz.y > size.y - 4.0:
		isz *= (size.y - 4.0) / isz.y
	var x := HoloStyle.BUTTON_PAD_X if text != "" else (size.x - isz.x) * 0.5
	return Rect2(Vector2(x, (size.y - isz.y) * 0.5).round(), isz)


func _layout_label() -> void:
	if label == null:
		return
	var left := HoloStyle.BUTTON_PAD_X
	if icon != null and text != "":
		left += _icon_rect().size.x + ICON_GAP
	var right := HoloStyle.BUTTON_PAD_X + (chamfer_size * 0.5 if chamfer else 0.0)
	label.position = Vector2(left, 0.0)
	label.size = Vector2(maxf(size.x - left - right, 0.0), size.y)


func _apply_content_alpha() -> void:
	var alpha := frame.content_alpha()
	for child: Node in get_children(true):
		if child is CanvasItem:
			(child as CanvasItem).modulate.a = alpha


func _on_child_entered(child: Node) -> void:
	if child is CanvasItem:
		(child as CanvasItem).modulate.a = frame.content_alpha()


# --- Anmeldung bei der Bühne (Lichtschicht) ------------------------------------------------------------

func _register() -> void:
	if not is_inside_tree():
		return
	var stage := _find_stage()
	if stage == null:
		return
	if stage != _stage:
		_unregister()
		_stage = stage
	stage.holo_register(self)


func _unregister() -> void:
	if _stage != null and is_instance_valid(_stage):
		_stage.holo_unregister(self)
	_stage = null


func _find_stage() -> Node:
	var node := get_parent()
	while node != null:
		if node.has_method("holo_register"):
			return node
		node = node.get_parent()
	if is_inside_tree():
		return get_tree().get_first_node_in_group("holo_stage")
	return null
