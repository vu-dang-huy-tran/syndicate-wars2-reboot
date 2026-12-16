extends Control
## loading_steps.gd – DER KASTEN MIT DEN VERBINDUNGSSCHRITTEN des Ladeschirms (loading_view.gd): Kopf „DRONE LINK“,
## darunter die Schritte, die main.gd beim Stadtbau meldet (intro_screen.set_stage), und ein Fortschrittsbalken aus
## schrägen Segmenten wie die Bedrohungsstufe im Briefing. Optisch ein Holo-Kasten der Menüs (HoloStyle: violette
## Füllung, Fliederrand, abgeschrägte Ecke oben rechts; Kirche: Rand und Füllung in Gold wie ihre Kampagnenkarten).
##
## STEHT IMMER GANZ DA, NIE IM AUFBAU: Ein HoloBox-Rahmen zieht sich über 0,9 s mit Strahlen auf – fiele in diese Zeit
## ein Block des Stadtbaus, hinge der Kasten sekundenlang halb gezeichnet. Hier erscheint jede neue Zeile sofort ganz,
## und der Balken springt auf den neuen Stand (frisch gefüllte Segmente glühen kurz nach – nach der Uhr, eingefroren
## sieht das aus wie „eben gefüllt“). Bewegung gibt es nur, wo jeder eingefrorene Stand gut aussieht: die Punkte hinter
## „SYNC“.
##
## ÖFFENTLICH
##   var tint: Color, var gold: bool (Rand/Füllung in tint statt Flieder/Violett)
##   func set_stage(text: String, progress: float) -> void   neue Zeile (gleicher Text = nur Stand); progress 0..1,
##                                                            < 0 = Stand behalten; der Balken läuft nie zurück
##   func complete() -> void                                  alles erledigt, Balken voll, Kopf „ESTABLISHED“
##   const BOX_SIZE

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")

const BOX_SIZE := Vector2(368.0, 286.0)
const SLOTS := 7
const PAD := 14.0
const HEAD_H := 38.0
const ROW_H := 25.0
const ROW_TOP := 46.0
const BAR_SEGMENTS := 28
const BAR_H := 10.0
const BAR_SKEW := 4.0
const BAR_GAP := 2.0
const FRESH_TIME_US := 450000     # so lange glühen frisch gefüllte Segmente nach
const CUT := 12.0

var tint := Color(0.3, 0.95, 1.0)
var gold := false

var _rows: Array[String] = []
var _complete := false
var _progress := 0.0
var _fresh_from := 0.0            # Balkenstand vor dem letzten Sprung
var _fresh_us := 0                # Uhrzeit des letzten Sprungs


func _init() -> void:
	name = "Steps"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = BOX_SIZE
	size = BOX_SIZE


func _process(_delta: float) -> void:
	# Punkte hinter SYNC und Nachglühen – beides nach der Uhr, jedes Bild neu
	queue_redraw()


func set_stage(text: String, progress: float) -> void:
	var line := text.strip_edges().to_upper()
	if line != "" and (_rows.is_empty() or _rows[_rows.size() - 1] != line):
		_rows.append(line)
		while _rows.size() > SLOTS:
			_rows.remove_at(0)
	_complete = false
	if progress >= 0.0:
		_set_progress(progress)
	queue_redraw()


func complete() -> void:
	_complete = true
	_set_progress(1.0)
	queue_redraw()


func _set_progress(value: float) -> void:
	var target := maxf(clampf(value, 0.0, 1.0), _progress)
	if target > _progress:
		_fresh_from = _progress
		_fresh_us = Time.get_ticks_usec()
	_progress = target


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	var w := size.x
	var h := size.y
	var line := tint if gold else HoloStyle.COL_PANEL_LINE
	var fill := tint.darkened(0.62) if gold else HoloStyle.COL_PANEL_FILL
	var pts := PackedVector2Array([Vector2(0.75, 0.75), Vector2(w - CUT, 0.75), Vector2(w - 0.75, CUT),
		Vector2(w - 0.75, h - 0.75), Vector2(0.75, h - 0.75)])
	draw_colored_polygon(pts, HoloStyle.backdrop_fill(fill, 0.6))
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, Color(line, 0.16), HoloStyle.LINE_W * 4.0)
	draw_polyline(closed, line, HoloStyle.LINE_W)

	var f_title := HoloStyle.font("title")
	var f_tracked := HoloStyle.font("tracked")
	var now := Time.get_ticks_usec()
	# Kopf
	draw_string(f_title, Vector2(PAD, 25.0), "DRONE LINK", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)
	var state := "ESTABLISHED" if _complete else "CONNECTING"
	draw_string(f_tracked, Vector2(PAD, 24.0), state, HORIZONTAL_ALIGNMENT_RIGHT, w - PAD * 2.0 - 6.0, 10,
		HoloStyle.COL_GREEN if _complete else Color(HoloStyle.COL_TEXT_DIM, 0.95))
	draw_line(Vector2(PAD, HEAD_H), Vector2(w - PAD, HEAD_H), Color(line, 0.45), 1.0)

	# Zeilen
	for i in SLOTS:
		var y := ROW_TOP + float(i) * ROW_H
		var mid := y + ROW_H * 0.5
		if i >= _rows.size():
			_draw_empty_row(mid, w)
			continue
		var active := i == _rows.size() - 1 and not _complete
		var text_x := PAD + 20.0
		var status_w := 64.0
		var label := _clipped(_rows[i], f_tracked, 12, w - text_x - PAD - status_w)
		if active:
			draw_rect(Rect2(PAD - 5.0, y + 2.0, w - PAD * 2.0 + 10.0, ROW_H - 4.0), Color(tint, 0.13))
			draw_rect(Rect2(PAD - 5.0, y + 2.0, 2.0, ROW_H - 4.0), tint)
			draw_colored_polygon(PackedVector2Array([Vector2(PAD + 3.0, mid - 4.5), Vector2(PAD + 10.0, mid),
				Vector2(PAD + 3.0, mid + 4.5)]), tint)
			draw_string(f_tracked, Vector2(text_x, mid + 4.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				HoloStyle.COL_WHITE)
			var dots := ".".repeat(int(now / 280000) % 4)
			draw_string(f_tracked, Vector2(w - PAD - status_w, mid + 4.0), "SYNC" + dots, HORIZONTAL_ALIGNMENT_LEFT,
				-1, 10, tint)
		else:
			draw_rect(Rect2(PAD + 3.0, mid - 3.0, 6.0, 6.0), Color(HoloStyle.COL_GREEN, 0.9))
			draw_string(f_tracked, Vector2(text_x, mid + 4.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				HoloStyle.COL_TEXT)
			draw_string(f_tracked, Vector2(PAD, mid + 4.0), "OK", HORIZONTAL_ALIGNMENT_RIGHT, w - PAD * 2.0, 10,
				HoloStyle.COL_GREEN)

	# Balken
	var bar_y := h - PAD - BAR_H
	draw_string(f_tracked, Vector2(PAD, bar_y - 8.0), "UPLINK", HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		HoloStyle.COL_TEXT_DIM)
	draw_string(f_title, Vector2(PAD, bar_y - 7.0), "%d%%" % roundi(_progress * 100.0), HORIZONTAL_ALIGNMENT_RIGHT,
		w - PAD * 2.0, 12, HoloStyle.COL_WHITE)
	var fresh := 1.0 - clampf(float(now - _fresh_us) / float(FRESH_TIME_US), 0.0, 1.0)
	var seg_w := (w - PAD * 2.0 - BAR_SKEW - BAR_GAP * float(BAR_SEGMENTS - 1)) / float(BAR_SEGMENTS)
	for s in BAR_SEGMENTS:
		var x := PAD + float(s) * (seg_w + BAR_GAP)
		var share := clampf(_progress * float(BAR_SEGMENTS) - float(s), 0.0, 1.0)
		draw_colored_polygon(_segment(x, bar_y, seg_w), Color(line, 0.13))
		if share <= 0.0:
			continue
		var col := tint
		var lit_from := _fresh_from * float(BAR_SEGMENTS)
		if fresh > 0.0 and float(s) + 1.0 > lit_from:
			col = tint.lerp(HoloStyle.COL_WHITE, 0.65 * fresh)
		draw_colored_polygon(_segment(x, bar_y, seg_w * share), col)


func _draw_empty_row(mid: float, w: float) -> void:
	var col := Color(HoloStyle.COL_TEXT_DIM, 0.28)
	draw_rect(Rect2(PAD + 4.0, mid - 1.5, 4.0, 3.0), col)
	var x := PAD + 20.0
	while x < w - PAD - 60.0:
		draw_rect(Rect2(x, mid, 2.0, 1.0), col)
		x += 7.0


## Schräges Segment wie die Bedrohungsstufe im Briefing (Parallelogramm, oben nach rechts versetzt)
func _segment(x: float, y: float, seg_w: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y + BAR_H), Vector2(x + BAR_SKEW, y), Vector2(x + BAR_SKEW + seg_w, y),
		Vector2(x + seg_w, y + BAR_H)])


## Zeile auf die Breite kürzen, mit „…“ am Ende (binäre Suche über die Zeichenzahl)
static func _clipped(source: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(source, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return source
	var lo := 0
	var hi := source.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		var probe := source.left(mid).strip_edges(false, true) + "…"
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			lo = mid
		else:
			hi = mid - 1
	return source.left(lo).strip_edges(false, true) + "…"
