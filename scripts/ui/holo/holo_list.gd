extends ScrollContainer
## holo_list.gd – ROLLENDE LISTE VON HOLO-KNÖPFEN (Missionen, Profile, Waffen …): ein ScrollContainer mit einer
## senkrechten Spalte darin, dünner Holo-Rollleiste und dem Rollgeräusch des Originals (scroll_bar.wav, gedrosselt).
## Tastatur: ↑/↓ wandern über Godots Fokus-Nachbarn durch die Einträge, follow_focus rollt mit.
##
## ÖFFENTLICH
##   HoloList.new(separation := 6)
##   signal item_focused(item: Control)          ein Eintrag hat den Fokus bekommen (Maus oder Tastatur)
##   var items: VBoxContainer                    die Spalte (eigene Einträge auch direkt hinein)
##   var scroll_sound := true
##   var scroll_fade: Node2D                     Bildlauf-Hinweis oben/unten (HoloStyle.add_scroll_fade) – von Anfang an
##                                               da; abschalten: scroll_fade.top = false / .bottom = false
##   func add_item(item: Control) -> Control     beliebiges Control als Eintrag (füllt die Breite)
##   func add_button(text: String, on_pressed := Callable()) -> HoloButton
##   func clear_items()                          alle Einträge sofort entfernen
##   func get_items() -> Array[Control]
##   func focus_first() / focus_item(index: int)
##   func appear_items(start := 0.0, step := HoloStyle.STAGGER) -> float   Einträge gestaffelt aufbauen

signal item_focused(item: Control)

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")

const BAR_WIDTH := 6.0
const SCROLL_SOUND_MIN_PX := 2.0   # winzige Korrekturen (follow_focus um 1 px) bleiben stumm

var items: VBoxContainer
var scroll_sound := true
var scroll_fade: Node2D
var _last_scroll := 0.0


func _init(separation := 6) -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Platz für die Rollleiste und für den Hervorhebungsschein der Knöpfe (der ragt ein paar Einheiten über den Rand)
	pad.add_theme_constant_override("margin_left", 3)
	pad.add_theme_constant_override("margin_right", int(BAR_WIDTH) + 5)
	pad.add_theme_constant_override("margin_top", 3)
	pad.add_theme_constant_override("margin_bottom", 3)
	add_child(pad)
	items = VBoxContainer.new()
	items.name = "Items"
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", separation)
	pad.add_child(items)
	_style_bar()
	# Listen werden auf ganze Einträge geschnitten (fit_list der Seiten) – ohne Hinweis sah ein abgeschnittener Rest
	# aus wie das Ende der Liste. Erscheint nur, solange in der Richtung noch Einträge liegen.
	scroll_fade = HoloStyle.add_scroll_fade(self)


func _ready() -> void:
	get_v_scroll_bar().value_changed.connect(_on_scrolled)
	_last_scroll = get_v_scroll_bar().value


func _style_bar() -> void:
	var bar := get_v_scroll_bar()
	bar.custom_minimum_size.x = BAR_WIDTH
	var track := StyleBoxFlat.new()
	track.bg_color = Color(HoloStyle.COL_PANEL_FILL, 0.22)
	track.border_color = Color(HoloStyle.COL_PANEL_LINE, 0.45)
	track.set_border_width_all(1)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(HoloStyle.COL_BUTTON_LINE, 0.6)
	var grab_hot := StyleBoxFlat.new()
	grab_hot.bg_color = Color(HoloStyle.COL_BUTTON_LINE, 0.9)
	var grab_down := StyleBoxFlat.new()
	grab_down.bg_color = HoloStyle.COL_WHITE
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hot)
	bar.add_theme_stylebox_override("grabber_pressed", grab_down)


func _on_scrolled(value: float) -> void:
	if absf(value - _last_scroll) >= SCROLL_SOUND_MIN_PX and scroll_sound and is_visible_in_tree():
		HoloSounds.play(HoloSounds.SCROLL)
	_last_scroll = value


func add_item(item: Control) -> Control:
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_child(item)
	item.focus_entered.connect(func() -> void: item_focused.emit(item))
	return item


func add_button(text: String, on_pressed := Callable()) -> HoloButton:
	var button := HoloButton.new(text)
	button.align = HORIZONTAL_ALIGNMENT_LEFT
	add_item(button)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button


func clear_items() -> void:
	for child: Node in items.get_children():
		items.remove_child(child)
		child.queue_free()


func get_items() -> Array[Control]:
	var out: Array[Control] = []
	for child: Node in items.get_children():
		if child is Control:
			out.append(child as Control)
	return out


func focus_first() -> void:
	focus_item(0)


func focus_item(index: int) -> void:
	var list := get_items()
	if index >= 0 and index < list.size() and list[index].focus_mode != Control.FOCUS_NONE:
		list[index].grab_focus()


## Einträge gestaffelt aufbauen (nur die Holo-Rahmen unter den Einträgen). Rückgabe: Zeit, bis der letzte steht.
func appear_items(start := 0.0, step := HoloStyle.STAGGER) -> float:
	var t := start
	var end := start
	for item: Control in get_items():
		if not item.visible or not item.has_method("holo_appear"):
			continue
		item.call("holo_appear", t)
		end = maxf(end, t + float(item.call("holo_duration")))
		t += step
	return end
