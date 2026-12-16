extends PanelContainer
## holo_box.gd – HOLO-KASTEN: ein Container, den der Projektor aufbaut (Strahlen → Kanten mit Lichtfächern →
## durchscheinend violette Füllung, Flieder-Rand). Kinder liegen wie in einem PanelContainer mit Innenabstand darin –
## Seiten bauen ihn also mit VBox/HBox/Grid-Inhalt wie jedes andere Panel. Der Inhalt blendet erst ein, wenn der Rahmen
## steht; HoloLabels darin tippen dann ihren Text ein (sie hören auf das Signal appeared).
##
## ÖFFENTLICH
##   HoloBox.new(pad_x := HoloStyle.PAD_X, pad_y := HoloStyle.PAD_Y)
##   signal appeared            Rand steht, Füllung kommt (Schrift startet)
##   signal vanished            nach vanish() zusammengeklappt
##   signal draw_started        Phase 1 beginnt
##   var chamfer: bool          abgeschrägte Ecke oben rechts (Original Flag 0x10)
##   var chamfer_size: float
##   var accent: Variant        Color = Rand/Füllung in dieser Farbe (Fraktion), true = primär (heller Rand), false = keiner
##   var fill_alpha: float      Deckkraft der Füllung (0,5 wie das Original; Textseiten dürfen dichter, z. B. 0,7)
##   var phase_time: float      Dauer je Aufbauphase (0,3 s)
##   var big: int               Zeichenton: -1 = nach Fläche, 0 = kurz, 1 = lang
##   var sound := true          beim Aufbau einen Zeichenton spielen
##   var auto_appear := true    ohne appear()-Aufruf baut er sich im ersten Bild von selbst auf
##   func appear(delay := 0.0)  Aufbau starten (nochmal aufrufen = neu aufbauen)
##   func vanish()              schnell zusammenklappen (Seitenwechsel)
##   func retract(delay := 0.0, seconds := 0.35)   den Aufbau rückwärts: Kanten fallen zurück, die Strahlen ziehen sich
##                              in den Projektor (Missionsstart, launch_sequence.gd); danach Signal vanished
##   func show_now()            sofort ganz da, Schrift fertig
##   func hide_now()            sofort weg
##   func has_appeared() -> bool / is_shown() -> bool / appear_duration() -> float
##   func set_padding(x, y)

signal appeared
signal vanished
signal draw_started

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloFrame = preload("res://scripts/ui/holo/holo_frame.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")

## Ab dieser Fläche (Einheiten²) gilt ein Kasten als groß: langer Zeichenton
const BIG_AREA := 60000.0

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
		queue_redraw()
var fill_alpha := HoloStyle.PANEL_FILL_ALPHA:
	set(value):
		fill_alpha = value
		frame.fill_alpha = value
		queue_redraw()
var phase_time := HoloStyle.PHASE_TIME:
	set(value):
		phase_time = maxf(value, 0.01)
		frame.phase_time = phase_time
var big := -1
var sound := true
var auto_appear := true

var frame: HoloFrame
var _stage: Node = null


func _init(pad_x := HoloStyle.PAD_X, pad_y := HoloStyle.PAD_Y) -> void:
	frame = HoloFrame.new(self, false)
	set_padding(pad_x, pad_y)
	mouse_filter = Control.MOUSE_FILTER_PASS
	child_entered_tree.connect(_on_child_entered)


func set_padding(pad_x: float, pad_y: float) -> void:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	add_theme_stylebox_override("panel", box)


func _ready() -> void:
	_apply_content_alpha()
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


## Erst im nächsten Schritt: Hat die Seite gleich nach add_child gestaffelt appear() gerufen, gilt deren Verzögerung.
func _auto_start() -> void:
	if frame.state == HoloFrame.State.IDLE and is_visible_in_tree():
		appear(0.0)


func _on_visibility_changed() -> void:
	if visible and auto_appear and frame.state == HoloFrame.State.IDLE and is_inside_tree():
		_auto_start.call_deferred()


func appear(delay := 0.0) -> void:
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
	frame.vanish()
	set_process(true)
	queue_redraw()
	if frame.state == HoloFrame.State.HIDDEN:
		_apply_content_alpha()
		vanished.emit()
	# Rahmen darin klappen mit weg – ein unsichtbarer, aber noch stehender Knopf nähme sonst weiter Klicks an
	for node: Node in find_children("*", "", true, false):
		if node.has_method("holo_frame") and node.has_method("vanish"):
			node.call("vanish")


## Rahmen darin zieht die Bühne selbst ein (retract_all sammelt alle) – hier nur dieser eine
func retract(delay := 0.0, seconds := 0.35) -> void:
	frame.retract(delay, seconds)
	set_process(true)
	_register()
	queue_redraw()
	if frame.state == HoloFrame.State.HIDDEN:
		_apply_content_alpha()


func holo_retract(delay: float, seconds: float) -> void:
	retract(delay, seconds)


func show_now() -> void:
	frame.show_now()
	_apply_content_alpha()
	_unregister()
	queue_redraw()
	appeared.emit()
	# „sofort ganz da“ gilt auch für die Schrift darin (appeared hat sie eben erst losgeschickt)
	for node: Node in find_children("*", "", true, false):
		if node.has_method("holo_framed"):
			node.call("finish")


func hide_now() -> void:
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


## Für holo_stage.appear_all (Duck-Typing, damit Bühne und Kasten sich nicht gegenseitig laden müssen)
func holo_appear(delay: float) -> void:
	appear(delay)


func holo_duration() -> float:
	return appear_duration()


func holo_frame() -> HoloFrame:
	return frame


func _process(delta: float) -> void:
	var events := frame.update(delta)
	if events & HoloFrame.EV_STARTED:
		draw_started.emit()
		if sound:
			var long := big == 1 or (big == -1 and size.x * size.y >= BIG_AREA)
			HoloSounds.play(HoloSounds.DRAW_LONG if long else HoloSounds.DRAW_SHORT)
	if events & HoloFrame.EV_APPEARED:
		appeared.emit()
	if events & HoloFrame.EV_VANISHED:
		vanished.emit()
	_apply_content_alpha()
	queue_redraw()
	if not frame.animating():
		_unregister()
		set_process(false)


func _draw() -> void:
	frame.draw_body(self)


## Inhalt erst zeigen, wenn der Rahmen steht: Deckkraft der direkten Kinder (Kinder von Kindern erben sie)
func _apply_content_alpha() -> void:
	var alpha := frame.content_alpha()
	for child: Node in get_children():
		if child is CanvasItem:
			var item := child as CanvasItem
			item.modulate.a = alpha


func _on_child_entered(child: Node) -> void:
	if child is CanvasItem:
		(child as CanvasItem).modulate.a = frame.content_alpha()


# --- Anmeldung bei der Bühne (Lichtschicht) ------------------------------------------------------------

func _register() -> void:
	if not is_inside_tree():
		return
	var stage := _find_stage()
	if stage != null and stage != _stage:
		_unregister()
		_stage = stage
		stage.holo_register(self)
	elif stage != null:
		stage.holo_register(self)


func _unregister() -> void:
	if _stage != null and is_instance_valid(_stage):
		_stage.holo_unregister(self)
	_stage = null


## Nächste Bühne über den Vorfahren, sonst die erste im Baum (Seite in einer eigenen CanvasLayer)
func _find_stage() -> Node:
	var node := get_parent()
	while node != null:
		if node.has_method("holo_register"):
			return node
		node = node.get_parent()
	if is_inside_tree():
		return get_tree().get_first_node_in_group("holo_stage")
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and frame != null and frame.animating():
		_register.call_deferred()
