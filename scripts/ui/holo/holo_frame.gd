extends RefCounted
## holo_frame.gd – DER PROJEKTOR-AUFBAU EINES RAHMENS, als Hilfsobjekt für holo_box.gd (Kasten) und holo_button.gd
## (Knopf). Beide sind verschiedene Godot-Klassen (PanelContainer bzw. BaseButton) – das gemeinsame Verhalten liegt
## deshalb hier und nicht in einer Basisklasse.
##
## Nachgebaut aus flashy_draw_purple_button (bflib_mitctr.c, Holomenü-Muster), in Sekunden statt Takten:
##   Phase 1  zwei dünne Lichtstrahlen schießen vom Projektor zur linken oberen und rechten unteren Ecke, mit je
##            einem Funken an der Spitze;
##   Phase 2  die OBERKANTE zieht sich links → rechts, die UNTERKANTE rechts → links, jede mit einem Lichtfächer
##            (Dreieck Projektor – Spitze – ein Punkt 15 Originalpixel dahinter) und Funken;
##   Phase 3  RECHTE Kante oben → unten, LINKE unten → oben, ebenso; Ober- und Unterkante stehen schon ganz;
##   danach   der Kasten füllt sich durchscheinend, der Rand steht, der Inhalt blendet ein, Schrift läuft ein.
## Die abgeschrägte Ecke oben rechts (Flag 0x10 des Originals) heißt hier chamfer.
##
## EINZIEHEN (retract, Missionsstart – launch_sequence.gd): derselbe Aufbau RÜCKWÄRTS in kurzer Zeit. Der Inhalt
## verlischt, die Füllung geht, die Seitenkanten fallen zurück, Ober- und Unterkante laufen zurück, und zuletzt ziehen
## sich die beiden Strahlen von den Ecken in den Projektor zurück. Gezeichnet mit demselben Code wie der Aufbau –
## t läuft nur von hinten nach vorn –, deshalb sieht es exakt wie der umgekehrte Film aus.
##
## WER ZEICHNET WAS: Rand und Füllung zeichnet der Rahmen selbst (draw_body im _draw seines Controls – damit schneiden
## Bildlaufflächen ihn richtig ab). Strahlen, Fächer und Funken zeichnet die BÜHNE (holo_stage.gd) in EINER Lichtschicht
## über allem (draw_fx) – das Licht kommt vom Projektor und darf über fremde Kästen fallen.
##
## ÖFFENTLICH (benutzt von holo_box / holo_button / holo_stage; Seiten benutzen die Methoden der Kästen und Knöpfe)
##   state, delay, phase_time, chamfer, chamfer_size, accent (Color, Alpha 0 = keiner), fill_alpha, button_look
##   appear(delay) · vanish() · retract(delay, seconds) · show_now() · hide_now() · duration() -> float · is_shown()
##   is_interactive()
##   update(delta) -> int (Ereignisbits EV_*) · content_alpha() · draw_body(canvas, hot, pressed, disabled)
##   draw_fx(canvas, xform, origin) · animating() -> bool

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")

enum State { IDLE, WAITING, DRAWING, SHOWN, VANISHING, HIDDEN, RETRACTING }

## Ereignisse aus update() – der Besitzer sendet daraus Signale und spielt Töne
const EV_STARTED := 1     # Phase 1 beginnt (Zeichenton)
const EV_APPEARED := 2    # Rand steht, Füllung kommt (Signal appeared, Schrift startet)
const EV_VANISHED := 4    # zusammengeklappt (Signal vanished)

var owner: Control
var state: State = State.IDLE
var delay := 0.0
var t := 0.0                      # Zeit seit Beginn von Phase 1 (negativ = wartet noch)
var phase_time := HoloStyle.PHASE_TIME
var chamfer := false
var chamfer_size := HoloStyle.CHAMFER
var accent := Color(0, 0, 0, 0)
var fill_alpha := HoloStyle.PANEL_FILL_ALPHA
var button_look := false          # Knopf: Cyan/Petrol statt Flieder/Violett
var _vanish_t := 0.0
var _retract_wait := 0.0          # Einziehen: so lange steht der Rahmen noch voll da (Staffelung)
var _retract_rate := 1.0          # Einziehen: so schnell läuft t rückwärts (Aufbauzeit / Einziehzeit)
var _content := 0.0               # Deckkraft des Inhalts 0..1
var _outer := -1                  # 1 = direkt über dem Hintergrund, 0 = in einem Holo-Rahmen, -1 = noch nicht geprüft
var _outer_parent: Node = null    # für dieses Elternteil gilt _outer (umgehängt → neu prüfen)


func _init(p_owner: Control, p_button := false) -> void:
	owner = p_owner
	button_look = p_button
	if button_look:
		fill_alpha = HoloStyle.BUTTON_FILL_ALPHA


## Dauer bis der Rahmen ganz steht (drei Phasen), ohne Verzögerung
func duration() -> float:
	return phase_time * 3.0


func appear(p_delay := 0.0) -> void:
	delay = maxf(p_delay, 0.0)
	t = -delay
	_vanish_t = 0.0
	_content = 0.0
	_outer = -1
	state = State.WAITING if delay > 0.0 else State.DRAWING


## Sofort ganz da (ohne Aufbau): für Rückkehr auf eine Seite, Vorschauen, Tests
func show_now() -> void:
	state = State.SHOWN
	t = duration() + HoloStyle.CONTENT_FADE
	_content = 1.0
	_vanish_t = 0.0
	_outer = -1


func vanish() -> void:
	if state == State.IDLE or state == State.HIDDEN:
		state = State.HIDDEN
		_content = 0.0
		return
	if state == State.WAITING:
		state = State.HIDDEN   # war noch gar nicht zu sehen
		_content = 0.0
		return
	if state != State.VANISHING:
		state = State.VANISHING
		_vanish_t = 0.0


func hide_now() -> void:
	state = State.HIDDEN
	_content = 0.0


## Rückwärts einziehen: nach p_delay in seconds vom jetzigen Stand bis zu den Strahlen im Projektor. Was noch gar nicht
## zu sehen war, ist sofort weg; ein Rahmen, der gerade verschwindet, verschwindet weiter.
func retract(p_delay := 0.0, seconds := 0.35) -> void:
	match state:
		State.IDLE, State.WAITING, State.HIDDEN:
			state = State.HIDDEN
			_content = 0.0
			return
		State.VANISHING, State.RETRACTING:
			return
	var full := duration() + HoloStyle.CONTENT_FADE
	t = clampf(t, 0.0, full)
	_retract_wait = maxf(p_delay, 0.0)
	_retract_rate = full / maxf(seconds, 0.01)
	state = State.RETRACTING


func is_shown() -> bool:
	return state == State.SHOWN


## Darf der Rahmen Eingaben annehmen? Erst, wenn er zu sehen ist – unsichtbare oder verschwindende Knöpfe schlucken
## Klicks und Enter (das Original nimmt Eingaben erst nach Phase 3 an; hier ab Phase 2, damit es nicht träge wirkt).
func is_interactive() -> bool:
	if state == State.SHOWN:
		return true
	return state == State.DRAWING and t >= phase_time


func animating() -> bool:
	return state == State.WAITING or state == State.DRAWING or state == State.VANISHING or state == State.RETRACTING


## Wirft der Rahmen gerade Licht (Strahlen/Fächer)? Die Bühne lässt dann die Linse glimmen.
func beaming() -> bool:
	return (state == State.DRAWING or state == State.RETRACTING) and t >= 0.0 and t < duration()


func content_alpha() -> float:
	return _content


func update(delta: float) -> int:
	var events := 0
	match state:
		State.WAITING:
			t += delta
			if t >= 0.0:
				state = State.DRAWING
				events |= EV_STARTED
		State.DRAWING:
			if t <= 0.0 and t + delta > 0.0:
				events |= EV_STARTED
			var before := t
			t += delta
			if before < duration() and t >= duration():
				events |= EV_APPEARED
			if t >= duration():
				_content = clampf((t - duration()) / HoloStyle.CONTENT_FADE, 0.0, 1.0)
				if _content >= 1.0:
					state = State.SHOWN
		State.VANISHING:
			_vanish_t += delta / HoloStyle.VANISH_TIME
			_content = maxf(0.0, _content - delta / (HoloStyle.VANISH_TIME * 0.5))
			if _vanish_t >= 1.0:
				state = State.HIDDEN
				_content = 0.0
				events |= EV_VANISHED
		State.RETRACTING:
			if _retract_wait > 0.0:
				_retract_wait -= delta
				return events
			t -= delta * _retract_rate
			_content = clampf((t - duration()) / HoloStyle.CONTENT_FADE, 0.0, 1.0)
			if t <= 0.0:
				t = 0.0
				state = State.HIDDEN
				_content = 0.0
				events |= EV_VANISHED
	return events


# ==============================================================================
#  FARBEN
# ==============================================================================

func line_color() -> Color:
	if accent.a > 0.0:
		return Color(accent, 1.0)
	return HoloStyle.COL_BUTTON_LINE if button_look else HoloStyle.COL_PANEL_LINE


func fill_color() -> Color:
	if accent.a > 0.0:
		return accent.darkened(0.62)
	return HoloStyle.COL_BUTTON_FILL if button_look else HoloStyle.COL_PANEL_FILL


## Füllfarbe mit Deckkraft. Nur Rahmen DIREKT über dem Hintergrund werden dichter (HoloStyle.backdrop_fill): durch sie
## schien das helle Büro. Ein Rahmen in einem Kasten liegt schon auf dessen dichter Füllung – verdichtet und abgedunkelt
## würde eine helle Kachel dort zum dunklen Loch, die Rangfolge Kasten/Kachel kippte.
func _body_fill(color: Color, alpha: float) -> Color:
	if _is_outer():
		return HoloStyle.backdrop_fill(color, alpha, button_look)
	return Color(color, alpha)


func _is_outer() -> bool:
	var parent := owner.get_parent()
	if _outer < 0 or parent != _outer_parent:
		_outer_parent = parent
		_outer = 1
		var node := parent
		while node != null:
			if node.has_method("holo_frame"):
				_outer = 0
				break
			node = node.get_parent()
	return _outer == 1


# ==============================================================================
#  RAND UND FÜLLUNG (im eigenen _draw des Besitzers)
# ==============================================================================

## hot = überfahren/Fokus, pressed = gedrückt bzw. gewählt (Umschalter), disabled = abgeschaltet
func draw_body(canvas: Control, hot := false, pressed := false, disabled := false) -> void:
	var rect := _inner_rect(canvas.size)
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var line := line_color()
	match state:
		State.IDLE, State.WAITING, State.HIDDEN:
			return
		State.DRAWING, State.RETRACTING:
			if t < phase_time:
				return   # Phase 1: nur die Strahlen (Bühne)
			if t < duration():
				_draw_edges(canvas, rect, line)
				return
			# Füllung kommt
			var k := clampf((t - duration()) / HoloStyle.CONTENT_FADE, 0.0, 1.0)
			_draw_full(canvas, rect, line, hot, pressed, disabled, k)
		State.SHOWN:
			_draw_full(canvas, rect, line, hot, pressed, disabled, 1.0)
		State.VANISHING:
			# zur Mittellinie zusammenklappen, dabei kurz aufhellen und verlöschen
			var v := clampf(_vanish_t, 0.0, 1.0)
			var h := rect.size.y * (1.0 - v) * (1.0 - v)
			var squashed := Rect2(rect.position.x, rect.get_center().y - h * 0.5, rect.size.x, maxf(h, 1.0))
			var alpha := 1.0 - v
			var flash := line.lerp(HoloStyle.COL_WHITE, 0.6 * (1.0 - v))
			var body := _body_fill(fill_color(), fill_alpha)
			canvas.draw_rect(squashed, Color(body, body.a * alpha * 0.8))
			canvas.draw_rect(squashed, Color(flash, alpha), false, HoloStyle.LINE_W)


func _inner_rect(size: Vector2) -> Rect2:
	# Halbe Linienbreite nach innen: ein Elternteil mit clip_contents schnitte die Außenkante sonst ab
	var inset := HoloStyle.LINE_W * 0.5
	return Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0)


func _cut() -> float:
	return chamfer_size if chamfer else 0.0


## Umriss als geschlossener Linienzug (mit Schräge oben rechts)
func outline(rect: Rect2) -> PackedVector2Array:
	var c := minf(_cut(), minf(rect.size.x, rect.size.y) * 0.5)
	var pts := PackedVector2Array()
	pts.append(rect.position)
	pts.append(Vector2(rect.end.x - c, rect.position.y))
	if c > 0.0:
		pts.append(Vector2(rect.end.x, rect.position.y + c))
	pts.append(rect.end)
	pts.append(Vector2(rect.position.x, rect.end.y))
	return pts


func _draw_full(canvas: Control, rect: Rect2, line: Color, hot: bool, pressed: bool, disabled: bool, k: float) -> void:
	var fill := fill_color()
	var alpha := fill_alpha
	var edge := line
	if disabled:
		fill = Color(0.05, 0.05, 0.10)
		alpha = 0.4
		edge = Color(HoloStyle.COL_DISABLED, 0.6)
	elif pressed:
		# gewählt/gedrückt: deckend und heller (Original: Radio-Wert gesetzt → DrawFlags 0)
		fill = fill.lightened(0.18)
		alpha = 0.95
		edge = line.lerp(HoloStyle.COL_WHITE, 0.45)
	elif hot:
		alpha = HoloStyle.BUTTON_HOVER_ALPHA if button_look else minf(fill_alpha + 0.25, 0.92)
		edge = line.lerp(HoloStyle.COL_WHITE, 0.3)
	var pts := outline(rect)
	var body := _body_fill(fill, alpha)
	canvas.draw_colored_polygon(pts, Color(body, body.a * k))
	var closed := pts.duplicate()
	closed.append(pts[0])
	if (hot or pressed) and not disabled:
		# leiser Schein um den Rand – das Hologramm „brennt“ heller, solange es gemeint ist
		canvas.draw_polyline(closed, Color(edge, 0.18), HoloStyle.LINE_W * 4.0)
	canvas.draw_polyline(closed, edge, HoloStyle.LINE_W)


## Phase 2 und 3: Kanten, soweit sie schon gezogen sind
func _draw_edges(canvas: Control, rect: Rect2, line: Color) -> void:
	var c := minf(_cut(), minf(rect.size.x, rect.size.y) * 0.5)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var w := rect.size.x
	if t < phase_time * 2.0:
		var k := (t - phase_time) / phase_time
		canvas.draw_line(Vector2(x0, y0), Vector2(x0 + (w - c) * k, y0), line, HoloStyle.LINE_W)
		canvas.draw_line(Vector2(x1 - w * k, y1), Vector2(x1, y1), line, HoloStyle.LINE_W)
		return
	var k3 := (t - phase_time * 2.0) / phase_time
	var top := y0 + c
	canvas.draw_line(Vector2(x0, y0), Vector2(x1 - c, y0), line, HoloStyle.LINE_W)
	if c > 0.0:
		canvas.draw_line(Vector2(x1 - c, y0), Vector2(x1, top), line, HoloStyle.LINE_W)
	canvas.draw_line(Vector2(x0, y1), Vector2(x1, y1), line, HoloStyle.LINE_W)
	canvas.draw_line(Vector2(x1, top), Vector2(x1, top + (y1 - top) * k3), line, HoloStyle.LINE_W)
	canvas.draw_line(Vector2(x0, y1 - (y1 - y0) * k3), Vector2(x0, y1), line, HoloStyle.LINE_W)


# ==============================================================================
#  LICHT DES PROJEKTORS (von der Bühne in ihrer Lichtschicht gezeichnet)
# ==============================================================================

## xform: Koordinaten des Besitzers → Lichtschicht; origin: Projektor in der Lichtschicht. Gezeichnet wird ADDITIV.
func draw_fx(canvas: CanvasItem, xform: Transform2D, origin: Vector2, clock: float) -> void:
	if not beaming():
		return
	var rect := _inner_rect(owner.size)
	var c := minf(_cut(), minf(rect.size.x, rect.size.y) * 0.5)
	var line := line_color()
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var lag := HoloStyle.SWEEP_LAG / maxf(xform.get_scale().x, 0.01)
	if t < phase_time:
		# Phase 1: Strahlen wachsen vom Projektor zu den Ecken
		var k := t / phase_time
		var tl := xform * Vector2(x0, y0)
		var br := xform * Vector2(x1, y1)
		var a := origin.lerp(tl, k)
		var b := origin.lerp(br, k)
		_beam(canvas, origin, a, line)
		_beam(canvas, origin, b, line)
		_sparkle(canvas, a, line, clock)
		_sparkle(canvas, b, line, clock + 0.37)
		return
	if t < phase_time * 2.0:
		var k2 := (t - phase_time) / phase_time
		var w := x1 - x0
		var top_tip := Vector2(x0 + (w - c) * k2, y0)
		var top_lag := Vector2(maxf(top_tip.x - lag, x0), y0)
		var bottom_tip := Vector2(x1 - w * k2, y1)
		var bottom_lag := Vector2(minf(bottom_tip.x + lag, x1), y1)
		_fan(canvas, origin, xform * top_tip, xform * top_lag, line)
		_fan(canvas, origin, xform * bottom_tip, xform * bottom_lag, line)
		_sparkle(canvas, xform * top_tip, line, clock)
		_sparkle(canvas, xform * bottom_tip, line, clock + 0.37)
		return
	var k3 := (t - phase_time * 2.0) / phase_time
	var top := y0 + c
	var right_tip := Vector2(x1, top + (y1 - top) * k3)
	var right_lag := Vector2(x1, maxf(right_tip.y - lag, top))
	var left_tip := Vector2(x0, y1 - (y1 - y0) * k3)
	var left_lag := Vector2(x0, minf(left_tip.y + lag, y1))
	_fan(canvas, origin, xform * right_tip, xform * right_lag, line)
	_fan(canvas, origin, xform * left_tip, xform * left_lag, line)
	_sparkle(canvas, xform * right_tip, line, clock)
	_sparkle(canvas, xform * left_tip, line, clock + 0.37)


static func _beam(canvas: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	canvas.draw_line(from, to, Color(color, HoloStyle.BEAM_GLOW_ALPHA), HoloStyle.BEAM_W * 4.0, true)
	canvas.draw_line(from, to, Color(color, HoloStyle.BEAM_ALPHA), HoloStyle.BEAM_W, true)


## Lichtfächer: Projektor – Spitze – nachlaufender Punkt. Schattierung wie im Original (draw_purple_screen: Ursprung
## und nachlaufender Punkt hell, die Spitze dunkel) – das Licht „zieht“ hinter der Spitze her.
static func _fan(canvas: CanvasItem, origin: Vector2, tip: Vector2, lagging: Vector2, color: Color) -> void:
	if tip.distance_squared_to(lagging) < 0.25:
		_beam(canvas, origin, tip, color)
		return
	var pts := PackedVector2Array([origin, tip, lagging])
	var cols := PackedColorArray([Color(color, HoloStyle.FAN_ALPHA_ORIGIN), Color(color, HoloStyle.FAN_ALPHA_TIP),
		Color(color, HoloStyle.FAN_ALPHA_LAG)])
	# Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Liegt die Linse (fast) auf der Geraden der Kante (Abstand unter ~0,1 px – Spitze und
	# nachlaufender Punkt haben dieselbe Höhe bzw. dieselbe x), ist das Dreieck entartet; die Engine verwirft es dann mit „Invalid
	# polygon data, triangulation failed“ und zeichnet es nicht (Hauptmenü, Oberkante in Phase 2). Dieselbe Triangulierung vorher
	# fragen und nur dann zeichnen – das Bild bleibt gleich (der Fächer hätte keine Fläche), nur ohne Fehlermeldung.
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		canvas.draw_polygon(pts, cols)
	canvas.draw_line(origin, tip, Color(color, HoloStyle.BEAM_ALPHA * 0.6), HoloStyle.BEAM_W, true)


## Funke: kleiner Stern aus zwei Kreuzen und hellem Kern, leicht flackernd (Sinus, kein Zufall)
static func _sparkle(canvas: CanvasItem, p: Vector2, color: Color, clock: float) -> void:
	var flicker := 0.75 + 0.35 * sin(clock * 47.0 + p.x * 0.31) * sin(clock * 29.0 + p.y * 0.17)
	var r := HoloStyle.SPARKLE_SIZE * flicker
	var hot := color.lerp(HoloStyle.COL_WHITE, 0.6)
	canvas.draw_line(p - Vector2(r, 0.0), p + Vector2(r, 0.0), Color(hot, 0.85), 1.0, true)
	canvas.draw_line(p - Vector2(0.0, r), p + Vector2(0.0, r), Color(hot, 0.85), 1.0, true)
	var d := r * 0.45
	canvas.draw_line(p - Vector2(d, d), p + Vector2(d, d), Color(color, 0.5), 1.0, true)
	canvas.draw_line(p - Vector2(d, -d), p + Vector2(d, -d), Color(color, 0.5), 1.0, true)
	canvas.draw_circle(p, 2.6, Color(color, 0.35))
	canvas.draw_circle(p, 1.3, Color(HoloStyle.COL_WHITE, 0.95))
