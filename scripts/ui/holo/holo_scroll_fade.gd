extends Node2D
## holo_scroll_fade.gd – BILDLAUF-HINWEIS an der Ober-/Unterkante einer Bildlauffläche (Polish 2026-10-05, zweiter
## Durchgang: Listen und Textkästen werden auf ganze Zeilen geschnitten – dass darunter noch etwas kommt, sah man nur an
## der dünnen Rollleiste). Solange in einer Richtung noch Inhalt liegt, läuft dort der Inhalt in einem kurzen Verlauf in
## die Kastenfarbe aus, mittig sitzt ein kleiner pulsierender Cyan-Winkel (▼ unten, ▲ oben). Je näher das Ende, desto
## schwächer der Hinweis – am Ende ist er weg, ohne zu springen.
##
## Anlegen NICHT direkt, sondern über HoloStyle.add_scroll_fade(scroll) (dort steht die API). Der Knoten ist ein
## INTERNES Kind der Bildlauffläche und ein Node2D, kein Control: ScrollContainer legt jedes Control-Kind als Inhalt aus
## (es rollte mit und meldete „mehr als ein Kind“), ein Node2D lässt er in Ruhe. Intern, damit Seiten, die ihre Kinder
## durchgehen oder leeren, ihn weder sehen noch löschen. Er erbt Lage, Beschnitt (clip_contents) und Deckkraft der
## Fläche – blendet also mit dem Inhalt eines Holo-Kastens ein. Gezeichnet wird nach dem Inhalt (also darüber), die
## Rollleiste bleibt frei.
##
## ÖFFENTLICH
##   const NODE_NAME := "HoloScrollFade"
##   var color: Color          Farbe, in die der Inhalt ausläuft (Kastenfüllung, etwas dunkler)
##   var cue_color: Color      Farbe des Winkels
##   var height: float         Höhe des Verlaufs (Oberflächen-Einheiten; höchstens 30 % der Fläche)
##   var top := true, var bottom := true   welche Kanten einen Hinweis bekommen
##   func refresh()            neu prüfen (geschieht von selbst bei Rollen, Größen- und Inhaltsänderung)

const NODE_NAME := "HoloScrollFade"
const MAX_SHARE := 0.3            # Verlauf höchstens so viel der Flächenhöhe – kleine Listen bleiben lesbar
const EDGE_ALPHA := 0.88          # Deckkraft direkt an der Kante
const MID_STOP := 0.45            # Lage der Zwischenstufe (weicher Auslauf statt linearem Keil)
const MID_ALPHA := 0.5            # … und ihr Anteil an EDGE_ALPHA
const CHEVRON_W := 6.0            # halbe Breite des Winkels
const CHEVRON_H := 3.5
const CHEVRON_INSET := 4.0        # Abstand des Winkels von der Kante
const PULSE_PERIOD := 1.6         # s – langsames Atmen, damit der Hinweis gesehen, aber nicht als Warnung gelesen wird

var scroll: ScrollContainer
var color: Color:
	set(value):
		color = value
		queue_redraw()
var cue_color: Color:
	set(value):
		cue_color = value
		queue_redraw()
var height := 22.0:
	set(value):
		height = maxf(value, 2.0)
		refresh()
var top := true:
	set(value):
		top = value
		refresh()
var bottom := true:
	set(value):
		bottom = value
		refresh()

var _up := 0.0        # Stärke oben 0..1
var _down := 0.0      # Stärke unten 0..1
var _time := 0.0


func _init(p_scroll: ScrollContainer, p_color: Color, p_cue: Color, p_height: float) -> void:
	name = NODE_NAME
	scroll = p_scroll
	color = p_color
	cue_color = p_cue
	height = p_height
	set_process(false)


func _ready() -> void:
	if scroll == null:
		return
	var bar := scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float) -> void: refresh())
	bar.changed.connect(refresh)                  # Inhalt/Fläche anders hoch (max_value, page)
	bar.visibility_changed.connect(refresh)       # Rollleiste kommt/geht → Breite des Verlaufs
	scroll.get_h_scroll_bar().visibility_changed.connect(refresh)
	scroll.resized.connect(refresh)
	refresh()


func refresh() -> void:
	if scroll == null or not is_inside_tree():
		return
	var up := 0.0
	var down := 0.0
	if scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		var bar := scroll.get_v_scroll_bar()
		var band := _band()
		if band > 0.0:
			var rest := bar.max_value - bar.page - bar.value
			# halbe Einheit Spiel: follow_focus und ganze Zeilen lassen Rundungsreste stehen
			up = clampf((bar.value - 0.5) / band, 0.0, 1.0) if top else 0.0
			down = clampf((rest - 0.5) / band, 0.0, 1.0) if bottom else 0.0
	if is_equal_approx(up, _up) and is_equal_approx(down, _down):
		return
	_up = up
	_down = down
	set_process(_up > 0.0 or _down > 0.0)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _band() -> float:
	return minf(height, scroll.size.y * MAX_SHARE)


func _draw() -> void:
	if scroll == null or (_up <= 0.0 and _down <= 0.0):
		return
	var width := scroll.size.x
	var vbar := scroll.get_v_scroll_bar()
	if vbar.visible:
		width = minf(width, vbar.position.x)   # die Rollleiste bleibt frei und lesbar
	var bottom_y := scroll.size.y
	var hbar := scroll.get_h_scroll_bar()
	if hbar.visible:
		bottom_y = minf(bottom_y, hbar.position.y)
	var band := _band()
	if width < 4.0 or band < 2.0:
		return
	var pulse := 0.78 + 0.22 * sin(_time * TAU / PULSE_PERIOD)
	if _up > 0.0:
		_draw_band(0.0, band, width, _up, pulse)
	if _down > 0.0:
		_draw_band(bottom_y, -band, width, _down, pulse)


## Verlauf von der Kante (edge) über depth nach innen (negativ = nach oben), dazu der Winkel, der zur Kante zeigt
func _draw_band(edge: float, depth: float, width: float, k: float, pulse: float) -> void:
	var y_mid := edge + depth * MID_STOP
	var y_in := edge + depth
	var c_edge := Color(color, EDGE_ALPHA * k)
	var c_mid := Color(color, EDGE_ALPHA * MID_ALPHA * k)
	var c_in := Color(color, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0.0, edge), Vector2(width, edge), Vector2(width, y_mid), Vector2(0.0, y_mid)]),
		PackedColorArray([c_edge, c_edge, c_mid, c_mid]))
	draw_polygon(PackedVector2Array([Vector2(0.0, y_mid), Vector2(width, y_mid), Vector2(width, y_in), Vector2(0.0, y_in)]),
		PackedColorArray([c_mid, c_mid, c_in, c_in]))
	var dir := signf(depth)                     # +1 = oben (Winkel zeigt nach oben), −1 = unten
	var cx := width * 0.5
	var tip_y := edge + dir * CHEVRON_INSET
	var arm_y := tip_y + dir * CHEVRON_H
	var pts := PackedVector2Array([Vector2(cx - CHEVRON_W, arm_y), Vector2(cx, tip_y), Vector2(cx + CHEVRON_W, arm_y)])
	draw_polyline(pts, Color(cue_color, 0.22 * k * pulse), 3.5, true)
	draw_polyline(pts, Color(cue_color, 0.9 * k * pulse), 1.2, true)
