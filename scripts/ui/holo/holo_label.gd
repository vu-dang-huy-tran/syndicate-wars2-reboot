extends Control
## holo_label.gd – SCHRIFT, DIE SICH MATERIALISIERT: Zeichen laufen nacheinander ein (Original: ein Zeichen je Bild),
## die vordersten LEAD Zeichen leuchten in einem Verlauf – direkt hinter dem fertigen Text Cyan, ganz vorne Weiß
## (flashy_draw_text in bflib_mitctr.c mit den Farben 174/175/176/50 der Projektorpalette).
##
## Liegt die Beschriftung in einem Holo-Rahmen (HoloBox, HoloButton), wartet sie, bis der Rahmen steht (Signal
## appeared), und tippt dann los; klappt der Rahmen weg (vanished), wird sie beim nächsten Aufbau neu eingetippt. Ohne
## Rahmen tippt sie, sobald sie im Baum ist (oder gestaffelt über holo_stage.appear_all). Wird text später zugewiesen,
## steht der neue Text sofort da – set_text(text, true) tippt ihn stattdessen neu ein.
##
## Gezeichnet wird selbst (TextParagraph + TextServer): ein Label kann einzelne Zeichen nicht färben. Fertige Zeilen
## gehen als Ganzes an den TextServer, nur die Zeile mit der Spitze Glyphe für Glyphe – das bleibt billig, auch bei
## langen Briefing-Texten.
##
## ÖFFENTLICH
##   HoloLabel.new(text := "", font_size := HoloStyle.FONT_SIZE, color := HoloStyle.COL_TEXT, font_kind := "body")
##   signal typed                                   Text vollständig da
##   var text: String                               Zuweisung: neuer Text steht sofort da (nach dem ersten Eintippen)
##   var font_size: int, var color: Color
##   var font: Font (null = HoloStyle.font(font_kind)), var font_kind: String ("body" | "bold" | "tracked" | "title")
##   var uppercase := false, var autowrap := false, var clip_text := false (eine Zeile, mit „…“ gekürzt)
##   var horizontal_alignment: HorizontalAlignment, var vertical_alignment: VerticalAlignment
##   var line_spacing := 0.0
##   var chars_per_second := HoloStyle.TYPE_RATE (60), var lead := HoloStyle.LEAD (4), var cyan_lead := true
##   var auto_type := true        beim ersten Erscheinen eintippen (false = Text steht sofort da)
##   var typing_sound := true     leise Tipp-Ticks (gedrosselt, HoloSounds.TYPING)
##   var shadow := true           dunkler Schatten unter der Schrift (lesbar über dem Büro)
##   func set_text(value: String, retype := false)
##   func type_in(delay := 0.0)   von vorne eintippen
##   func finish()                sofort ganz zeigen
##   func clear_typing()          unsichtbar, wartet auf type_in
##   func is_typing() -> bool
##   func get_text_height() -> float
##   func natural_width() -> float  ungekürzte Breite in einer Zeile

signal typed

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")

const SHADOW_COLOR := Color(0.0, 0.0, 0.04, 0.6)

var text := "":
	set(value):
		if value == text:
			return
		text = value
		_relayout()
		if _started:
			finish()   # später geänderter Text (Guthaben, Uhr …) steht sofort da
var font_size := HoloStyle.FONT_SIZE:
	set(value):
		font_size = value
		_relayout()
var color := HoloStyle.COL_TEXT:
	set(value):
		color = value
		queue_redraw()
var font: Font = null:
	set(value):
		font = value
		_relayout()
var font_kind := "body":
	set(value):
		font_kind = value
		_relayout()
var uppercase := false:
	set(value):
		uppercase = value
		_relayout()
var autowrap := false:
	set(value):
		autowrap = value
		_relayout()
var clip_text := false:
	set(value):
		clip_text = value
		_relayout()
var horizontal_alignment := HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		horizontal_alignment = value
		queue_redraw()
var vertical_alignment := VERTICAL_ALIGNMENT_TOP:
	set(value):
		vertical_alignment = value
		queue_redraw()
var line_spacing := 0.0:
	set(value):
		line_spacing = value
		_relayout()
var chars_per_second := HoloStyle.TYPE_RATE
var lead := HoloStyle.LEAD
var cyan_lead := true
var auto_type := true:
	set(value):
		auto_type = value
		if not _started:
			_typed = 0.0 if value else -1.0
			queue_redraw()
var typing_sound := true
var shadow := true

var _para := TextParagraph.new()
var _shown_text := ""             # was wirklich gesetzt ist (Großbuchstaben, gekürzt)
var _typed := 0.0                 # Anzahl eingetippter Zeichen; < 0 = alles sichtbar
var _wait := 0.0                  # Verzögerung vor dem Tippen
var _waiting_for_frame := false
var _started := false             # einmal eingetippt bzw. fertig gezeigt
var _frame_owner: Node = null
var _layout_width := -1.0
var _ts: TextServer


func _init(p_text := "", p_font_size := HoloStyle.FONT_SIZE, p_color := HoloStyle.COL_TEXT, p_font_kind := "body") -> void:
	_ts = TextServerManager.get_primary_interface()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_size = p_font_size
	color = p_color
	font_kind = p_font_kind
	text = p_text


func _ready() -> void:
	# Läuft schon ein type_in (Seite vor dem Einhängen gestaffelt gestartet), weiterlaufen lassen
	set_process(is_typing())
	resized.connect(_on_resized)
	_relayout()
	_hook_frame()
	if _started or not auto_type:
		return
	if _frame_owner != null:
		if bool(_frame_owner.call("has_appeared")):
			type_in()
		else:
			_waiting_for_frame = true
	else:
		# ohne Rahmen: erst im nächsten Schritt, damit holo_stage.appear_all eine Staffelung setzen kann
		_start_unframed.call_deferred()


func _exit_tree() -> void:
	if _frame_owner != null and is_instance_valid(_frame_owner):
		if _frame_owner.is_connected("appeared", _on_frame_appeared):
			_frame_owner.disconnect("appeared", _on_frame_appeared)
		if _frame_owner.is_connected("vanished", _on_frame_vanished):
			_frame_owner.disconnect("vanished", _on_frame_vanished)
	_frame_owner = null


func _hook_frame() -> void:
	var node := get_parent()
	while node != null:
		if node.has_signal("appeared") and node.has_method("has_appeared"):
			_frame_owner = node
			break
		node = node.get_parent()
	if _frame_owner != null:
		if not _frame_owner.is_connected("appeared", _on_frame_appeared):
			_frame_owner.connect("appeared", _on_frame_appeared)
		if not _frame_owner.is_connected("vanished", _on_frame_vanished):
			_frame_owner.connect("vanished", _on_frame_vanished)


func _start_unframed() -> void:
	if not _started and auto_type and is_inside_tree():
		type_in()


func _on_frame_appeared() -> void:
	_waiting_for_frame = false
	if auto_type:
		type_in()
	else:
		finish()


func _on_frame_vanished() -> void:
	# Der Rahmen ist weggeklappt: beim nächsten Aufbau wieder eintippen
	if auto_type:
		clear_typing()
		_waiting_for_frame = true


## Für holo_stage.appear_all: Beschriftungen OHNE Rahmen werden mitgestaffelt
func holo_appear(delay: float) -> void:
	type_in(delay)


func holo_duration() -> float:
	return float(_shown_text.length() + lead) / maxf(chars_per_second, 1.0)


func holo_framed() -> bool:
	return _frame_owner != null


# ==============================================================================
#  TEXT
# ==============================================================================

func set_text(value: String, retype := false) -> void:
	text = value
	if retype:
		type_in()


func get_text() -> String:
	return text


func type_in(delay := 0.0) -> void:
	_started = true
	_waiting_for_frame = false
	_wait = maxf(delay, 0.0)
	_typed = 0.0
	set_process(true)
	if HoloStyle.is_instant(self):
		# Sofort-Seite (Lobby): beim Seitenaufbau schnell eintippen (SCHNELLER LASER 2026-11-25), später geänderte Schrift sofort
		if not HoloStyle.fast_build(self):
			finish()   # typed kommt trotzdem
			return
		chars_per_second = maxf(chars_per_second, HoloStyle.FAST_TYPE_RATE)
	queue_redraw()


func finish() -> void:
	var was_typing := _typed >= 0.0 and _started
	_typed = -1.0
	_wait = 0.0
	_waiting_for_frame = false
	_started = true
	set_process(false)
	queue_redraw()
	if was_typing:
		typed.emit()


func clear_typing() -> void:
	_typed = 0.0
	_wait = 0.0
	_started = false
	set_process(false)
	queue_redraw()


func is_typing() -> bool:
	return _typed >= 0.0 and _started


func get_text_height() -> float:
	return _para.get_size().y + line_spacing * maxf(float(_para.get_line_count() - 1), 0.0)


## Breite des ganzen Texts in einer Zeile, ungekürzt (Knöpfe messen damit ihre Mindestbreite)
func natural_width() -> float:
	var source := text.to_upper() if uppercase else text
	var widest := 0.0
	for line: String in source.split("\n"):
		widest = maxf(widest, _font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return ceilf(widest)


func _process(delta: float) -> void:
	if _typed < 0.0:
		set_process(false)
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			queue_redraw()
		return
	var before := int(_typed)
	_typed += delta * chars_per_second
	var now := int(_typed)
	if typing_sound and now > before and before < _shown_text.length() and is_visible_in_tree():
		# nur bei sichtbaren Zeichen ticken (Leerzeichen und Zeilenumbrüche sind stumm)
		if _shown_text.substr(before, now - before).strip_edges() != "":
			HoloSounds.play(HoloSounds.TYPING)
	if _typed >= float(_shown_text.length() + lead):
		finish()
		return
	queue_redraw()


# ==============================================================================
#  SATZ UND MASSE
# ==============================================================================

func _font() -> Font:
	return font if font != null else HoloStyle.font(font_kind)


func _relayout() -> void:
	if _ts == null:
		return   # noch in _init vor dem TextServer
	var source := text.to_upper() if uppercase else text
	var f := _font()
	if clip_text and not autowrap:
		if source.find("\n") >= 0:
			source = source.get_slice("\n", 0)
		if size.x > 4.0:
			source = _clipped(source, f, font_size, size.x)
	_shown_text = source
	_para.clear()
	_para.break_flags = (TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE) \
		if autowrap else TextServer.BREAK_MANDATORY
	_para.width = size.x if autowrap and size.x > 1.0 else -1.0
	_para.add_string(source, f, font_size)
	_layout_width = size.x
	update_minimum_size()
	queue_redraw()


## Eine Zeile auf die Breite kürzen, mit „…“ am Ende – selbst gekürzt statt Godots Auslassung: deren Glyphen kommen
## nicht über shaped_text_get_glyphs, die Schriftspitze könnte sie nicht färben. Binäre Suche über die Zeichenzahl.
static func _clipped(source: String, f: Font, p_size: int, width: float) -> String:
	if f.get_string_size(source, HORIZONTAL_ALIGNMENT_LEFT, -1, p_size).x <= width:
		return source
	var lo := 0
	var hi := source.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		var probe := source.left(mid).strip_edges(false, true) + "…"
		if f.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, p_size).x <= width:
			lo = mid
		else:
			hi = mid - 1
	return source.left(lo).strip_edges(false, true) + "…"


func _get_minimum_size() -> Vector2:
	var h := maxf(get_text_height(), _font().get_height(font_size))
	if autowrap or clip_text:
		return Vector2(0.0, h)
	return Vector2(ceilf(_para.get_size().x), h)


func _on_resized() -> void:
	if (autowrap or clip_text) and absf(size.x - _layout_width) > 0.5:
		_relayout()
	else:
		queue_redraw()


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	if _shown_text == "":
		return
	if _typed >= 0.0 and (not _started or _wait > 0.0 or _waiting_for_frame):
		return   # wartet noch auf Rahmen oder Staffelung
	var lines := _para.get_line_count()
	var y := 0.0
	match vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			y = floorf((size.y - get_text_height()) * 0.5)
		VERTICAL_ALIGNMENT_BOTTOM:
			y = size.y - get_text_height()
	var canvas := get_canvas_item()
	var typed := int(_typed) if _typed >= 0.0 else 1 << 30
	var frac := _typed - floorf(_typed) if _typed >= 0.0 else 0.0
	var shade := Color(SHADOW_COLOR, SHADOW_COLOR.a * color.a)
	for i in lines:
		var rid := _para.get_line_rid(i)
		var line_size := _para.get_line_size(i)
		var line_range: Vector2i = _ts.shaped_text_get_range(rid)
		if line_range.x >= typed + lead:
			break   # diese und alle weiteren Zeilen sind noch nicht dran
		var pos := Vector2(_align_x(line_size.x), y)
		if line_range.y <= typed:
			if shadow:
				_para.draw_line(canvas, pos + Vector2(1.0, 1.0), i, shade)
			_para.draw_line(canvas, pos, i, color)
		else:
			_draw_partial(canvas, rid, pos + Vector2(0.0, _para.get_line_ascent(i)), typed, frac, shade)
		y += line_size.y + line_spacing


func _align_x(line_width: float) -> float:
	match horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER:
			return floorf((size.x - line_width) * 0.5)
		HORIZONTAL_ALIGNMENT_RIGHT:
			return size.x - line_width
	return 0.0


## Zeile mit der Schriftspitze: Glyphe für Glyphe. Fertige Zeichen in der Textfarbe, die nächsten lead Zeichen im
## Verlauf (die vorderste blendet mit dem Bruchteil des laufenden Zeichens auf), dahinter nichts.
func _draw_partial(canvas: RID, rid: RID, baseline: Vector2, typed: int, frac: float, shade: Color) -> void:
	var glyphs: Array = _ts.shaped_text_get_glyphs(rid)
	var pen := baseline
	for g: Dictionary in glyphs:
		var start: int = g["start"]
		if start >= typed + lead:
			break
		var advance: float = g["advance"]
		var repeat: int = maxi(int(g["repeat"]), 1)
		var font_rid: RID = g["font_rid"]
		var index: int = g["index"]
		var glyph_size: int = g["font_size"]
		var offset: Vector2 = g["offset"]
		var col := color
		if start >= typed:
			var i := start - typed
			col = HoloStyle.lead_color(i, lead, cyan_lead)
			col.a *= color.a
			if i == lead - 1:
				col.a *= frac
		for r in repeat:
			if font_rid.is_valid():
				if shadow and start < typed:
					_ts.font_draw_glyph(font_rid, canvas, glyph_size, pen + offset + Vector2(1.0, 1.0), index, shade)
				_ts.font_draw_glyph(font_rid, canvas, glyph_size, pen + offset, index, col)
			pen.x += advance
