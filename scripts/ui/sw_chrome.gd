extends RefCounted
## sw_chrome.gd – Die BILDSPRACHE der Oberfläche, an einer Stelle. Alles, was der Spieler an Rahmen sieht,
## ist dieselbe Platte: ein stark gerundetes Rechteck in Blau-Violett, oben hell und nach unten dunkel
## verlaufend, mit einem leuchtenden Rand und einem Glanzstrich dicht unter der Oberkante. Darin liegen
## EINGELASSENE Felder (fast schwarz) für das, was Inhalt ist – Balken, Symbole, die Karte.
##
## Warum zentral und nicht je Kachel: Die Leiste oben, die Karte unten links und die Säule am linken Rand
## sind DREI Dateien, müssen aber wie EIN Gerät aussehen. Lagen die Farben und die Rundung dreimal getrennt
## herum, lief das nach der zweiten Änderung auseinander (die Leiste war violett, die Karte blau).
##
## Der Verlauf entsteht über draw_polygon mit einer Farbe JE ECKPUNKT: Ein gerundetes Rechteck ist konvex,
## Godot füllt es also sauber und interpoliert die Farben dazwischen. Das kostet keine Textur und keinen
## Shader, und die Platte lässt sich in jeder Größe zeichnen.

## --- Platte ---------------------------------------------------------------------------------------
const COL_PLATE_TOP := Color(0.105, 0.148, 0.285)      # Oberkante: das helle Blau-Violett des Vorbilds
const COL_PLATE_BOTTOM := Color(0.025, 0.038, 0.095)   # Unterkante: fast schwarzes Indigo
const COL_PLATE_TOP_DEAD := Color(0.16, 0.15, 0.24) # Toter Agent: dieselbe Form, alle Farbe heraus
const COL_PLATE_BOTTOM_DEAD := Color(0.06, 0.06, 0.10)
const COL_RIM := Color(0.29, 0.42, 0.66)            # Rand einer ruhenden Platte
const COL_RIM_BRIGHT := Color(0.28, 0.84, 0.98)      # ausgewählt: der Rand leuchtet cyan
const COL_RIM_DEAD := Color(0.28, 0.28, 0.34)
const COL_RIM_HOT := Color(1.0, 0.50, 0.25)      # überhitzte Waffe: der Rand ihrer Kachel glüht mit
const COL_GLOSS := Color(0.60, 0.85, 1.0, 0.12)      # Glanzstrich unter der Oberkante

## --- Inhalt ---------------------------------------------------------------------------------------
const COL_SLOT := Color(0.035, 0.025, 0.085)        # eingelassenes Feld
const COL_SLOT_EDGE := Color(0.0, 0.0, 0.0, 0.55)   # seine obere Schattenkante
const COL_CYAN := Color(0.25, 0.88, 1.0)            # Symbole und Zahlen
const COL_CYAN_DIM := Color(0.16, 0.45, 0.60)
const COL_HEALTH := Color(0.98, 0.27, 0.29)         # Lebensbalken
## HELLER TROG. Im Vorbild liegt der rote Balken nicht in einer schwarzen Rinne, sondern auf einem fast
## weißen Streifen – deshalb liest man den Gesundheitsstand dort noch im Augenwinkel, während eine dunkle
## Rinne im Nachtbild einfach verschwindet.
const COL_TROUGH := Color(0.74, 0.76, 0.83)
const COL_TROUGH_DEAD := Color(0.30, 0.30, 0.34)
const COL_TICK := Color(1.0, 1.0, 1.0)              # weißer Endstrich am Balken
const COL_TEXT := Color(0.78, 0.84, 1.0)
const COL_TEXT_DIM := Color(0.64, 0.71, 0.84)

## So viele Stützpunkte bekommt JEDE Ecke. 5 sieht bei den kleinen Kacheln rund aus und hält die Punktzahl
## einer Platte bei 24 – wichtig, weil die Leiste vier Kacheln mit je drei Platten je Frame zeichnen kann.
const CORNER_STEPS := 5


## Punkte eines gerundeten Rechtecks, im Uhrzeigersinn ab der linken oberen Ecke.
## Der Radius wird auf die halbe kürzere Kante gedeckelt – sonst überschlagen sich die Ecken bei flachen
## Kacheln, und aus der Platte wird eine Schleife.
static func rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var points := PackedVector2Array()
	if r <= 0.5:
		points.append(rect.position)
		points.append(Vector2(rect.end.x, rect.position.y))
		points.append(rect.end)
		points.append(Vector2(rect.position.x, rect.end.y))
		return points
	var centers := [
		Vector2(rect.position.x + r, rect.position.y + r), Vector2(rect.end.x - r, rect.position.y + r),
		Vector2(rect.end.x - r, rect.end.y - r), Vector2(rect.position.x + r, rect.end.y - r)]
	for corner in 4:
		var start: float = PI + corner * PI / 2.0
		for step in CORNER_STEPS + 1:
			var angle: float = start + PI / 2.0 * float(step) / float(CORNER_STEPS)
			points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * r)
	return points


## Eine Platte: Verlauf von oben nach unten, leuchtender Rand, Glanzstrich.
## tint mischt sich in die Füllung (die Hitze einer Waffe färbt so die ganze Kachel, ohne dass hier eine
## zweite Zeichenform nötig wäre).
static func plate(canvas: CanvasItem, rect: Rect2, radius: float, rim: Color, rim_width := 2.0,
		top := COL_PLATE_TOP, bottom := COL_PLATE_BOTTOM, tint := Color(0, 0, 0, 0)) -> void:
	var points := rounded(rect, radius)
	var colors := PackedColorArray()
	var oben := top.lerp(tint, tint.a)
	var unten := bottom.lerp(tint, tint.a)
	for p: Vector2 in points:
		colors.append(oben.lerp(unten, clampf((p.y - rect.position.y) / maxf(rect.size.y, 0.01), 0.0, 1.0)))
	canvas.draw_polygon(points, colors)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, rim, rim_width)
	# Glanz: eine waagerechte Linie knapp unter der Oberkante, die an den Rundungen endet
	var inset := minf(radius, rect.size.y * 0.5) * 0.8
	if rect.size.x > inset * 2.0 + 4.0:
		canvas.draw_line(Vector2(rect.position.x + inset, rect.position.y + rim_width + 1.0),
			Vector2(rect.end.x - inset, rect.position.y + rim_width + 1.0), COL_GLOSS, 1.0)


## Eingelassenes Feld in einer Platte: fast schwarz, mit einer dunklen Kante oben, damit es TIEFER wirkt
## als die Platte darum.
static func slot(canvas: CanvasItem, rect: Rect2, radius: float, fill := COL_SLOT) -> void:
	canvas.draw_polygon(rounded(rect, radius), PackedColorArray([fill]))
	canvas.draw_line(rect.position + Vector2(radius, 0.5), Vector2(rect.end.x - radius, rect.position.y + 0.5),
		COL_SLOT_EDGE, 1.0)


## Balken im Stil des Vorbilds: heller Trog, farbige Füllung von links, weißer Endstrich ganz rechts.
## Die Füllung bekommt oben eine hellere Kante – dasselbe Mittel wie bei der Platte, nur eine Zeile.
static func gauge(canvas: CanvasItem, rect: Rect2, ratio: float, fill: Color, trough := COL_TROUGH) -> void:
	var radius := rect.size.y * 0.5
	canvas.draw_polygon(rounded(rect, radius), PackedColorArray([trough]))
	var teil := clampf(ratio, 0.0, 1.0)
	if teil > 0.01:
		var füllung := Rect2(rect.position, Vector2(maxf(rect.size.x * teil, rect.size.y), rect.size.y))
		canvas.draw_polygon(rounded(füllung, radius), PackedColorArray([fill]))
		canvas.draw_line(füllung.position + Vector2(radius, 1.5), Vector2(füllung.end.x - radius, füllung.position.y + 1.5),
			fill.lightened(0.45), 1.0)
	canvas.draw_line(Vector2(rect.end.x - 1.5, rect.position.y), Vector2(rect.end.x - 1.5, rect.end.y), COL_TICK, 2.0)


## Cyanfarbenes Kreuz (Medikit-Kachel des Vorbilds). Wird auch als Symbol für „Agent lebt“ benutzt.
static func cross(canvas: CanvasItem, center: Vector2, arm: float, thick: float, color: Color) -> void:
	canvas.draw_rect(Rect2(center.x - arm, center.y - thick * 0.5, arm * 2.0, thick), color)
	canvas.draw_rect(Rect2(center.x - thick * 0.5, center.y - arm, thick, arm * 2.0), color)
