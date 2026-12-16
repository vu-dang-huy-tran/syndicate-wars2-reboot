extends RefCounted
## subtitle_style.gd – EIN Untertitel-Stil für Zwischensequenzen (cutscene_player über subtitle_view.gd) und die
## Durchsagen im Einsatz (mission_hud._draw_banners). Nutzerwünsche 2026-10-28: „Untertitel elegant – jetzt lieblos“,
## dann „geisteskrank animieren“.
##   SPRECHER  klein, gesperrt, in seiner Farbe (EuroCorp cyan, Kirche gold, Agent grün, sonst flieder) zwischen zwei
##             Linien, die nach außen auslaufen
##   SATZ      darunter in normaler Schreibung, schlanke Schrift (Bahnschrift, sonst Segoe UI), weicher Schatten
##   BAND      weicher Radialverlauf (flaches Oval) – kein Kasten
## ANIMATION (t = Sekunden seit dem Erscheinen; t groß = alles steht, ruhig):
##   0,00–0,18  Holo-Flackern des Ganzen
##   0,00–0,45  das Band fährt von der Mitte aus auf (ease-out)
##   ab 0,06    der Sprechername ENTSCHLÜSSELT sich: jedes Zeichen rattert durch Zufallszeichen und rastet nacheinander
##              ein – beim Einrasten blitzt es weiß auf
##   ab 0,12    die Linien neben dem Namen wachsen nach außen, ein Funke sitzt an ihrer Spitze
##   danach     der Satz schreibt sich ein: jedes Zeichen gleitet von unten herein, glüht in der Sprecherfarbe auf und
##              kühlt zu Weiß ab; an der Schreibfront läuft ein heller Lichtstrich mit
## Zeilen „SPRECHER: Satz“ (so schreibt die Kampagne Meldungen und Sequenztexte) werden an ": " geteilt (split).

const TEXT_SIZE := 21
const NAME_SIZE := 12
const NAME_GAP := 6.0          # Abstand Sprecherzeile – Satz
const LINE_STEP := 27.0        # Zeilenabstand des Satzes
const BAND_PAD_X := 150.0      # so weit läuft das Band links und rechts über den Text hinaus aus
const BAND_PAD_Y := 14.0
const BAND_ALPHA := 0.58
const RULE_LEN := 46.0         # Länge der Linien neben dem Sprechernamen
const COL_TEXT := Color(0.95, 0.96, 0.99)
const COL_BAND := Color(0.01, 0.012, 0.03)
const COL_EURO := Color(0.36, 0.86, 1.0)
const COL_CHURCH := Color(1.0, 0.79, 0.44)
const COL_AGENT := Color(0.56, 1.0, 0.76)
const COL_OTHER := Color(0.80, 0.76, 1.0)
const EURO := ["ANALYST", "DIRECTOR"]
const CHURCH := ["HIGH PRIEST", "SISTER", "BROTHER 5E7A", "DEACON 6B2F", "PREACHER 9C1A"]
## Zeitplan der Animation (Sekunden)
const FLICKER_TIME := 0.18
const BAND_TIME := 0.45
const NAME_START := 0.06
const NAME_STEP := 0.035       # je Zeichen später einrasten
const NAME_FLASH := 0.12       # so lange blitzt ein eingerastetes Zeichen
const RULE_START := 0.12
const RULE_TIME := 0.5
const TEXT_DELAY := 0.18       # Satz beginnt so lange nach dem Einrasten des halben Namens
const CHAR_STEP := 0.017       # Schreibtempo des Satzes
const CHAR_IN := 0.32          # so lange braucht ein Zeichen von unsichtbar bis ruhig
const CHAR_GLOW := 0.55        # so lange glüht es in der Sprecherfarbe nach
const SCRAMBLE := "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789#%/<>=+"

static var _fonts := {}
static var _band: Texture2D


## Schrift: "text" schlank, "name" kräftig und gesperrt. Systemschrift mit Ersatz auf die Standardschrift.
static func font(kind := "text") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Helvetica Neue", "Arial"])
	sys.font_weight = 600 if kind == "name" else 350
	sys.fallbacks = [ThemeDB.fallback_font]
	var variation := FontVariation.new()
	variation.base_font = sys
	if kind == "name":
		variation.spacing_glyph = 3
	_fonts[kind] = variation
	return variation


## Verlauf des Bandes (einmal gebaut): radial, innen deckend, ab der Mitte weich auf null
static func _band_texture() -> Texture2D:
	if _band != null:
		return _band
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.82), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 256
	tex.height = 64
	_band = tex
	return tex


## "ANALYST: The temple …" -> ["ANALYST", "The temple …"]. Sprecher nur, wenn der Teil vor ": " kurz und in Versalien
## ist (sonst ist der Doppelpunkt Teil des Satzes).
static func split(line: String) -> PackedStringArray:
	var text := line.strip_edges()
	var at := text.find(": ")
	if at > 0 and at <= 26:
		var head := text.substr(0, at)
		if head == head.to_upper() and head.strip_edges() != "":
			return PackedStringArray([head, text.substr(at + 2).strip_edges()])
	return PackedStringArray(["", text])


static func accent(speaker: String) -> Color:
	var who := speaker.to_upper()
	if who in EURO:
		return COL_EURO
	if who in CHURCH or who.begins_with("BROTHER") or who.begins_with("DEACON"):
		return COL_CHURCH
	if who == "AGENT":
		return COL_AGENT
	return COL_OTHER


## Wortumbruch auf max_width – ausgewogen: Braucht der Satz n Zeilen, wird auf etwa ein n-tel der Gesamtbreite umbrochen
## (sonst hing ein einzelnes „them.“ allein in der zweiten Zeile)
static func wrap_rows(text: String, max_width: float) -> PackedStringArray:
	var whole := font("text").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	var lines := ceili(whole / maxf(max_width, 1.0))
	if lines > 1:
		var rows := _wrap(text, minf(max_width, whole / lines + 40.0))
		if rows.size() == lines:
			return rows
	return _wrap(text, max_width)


static func _wrap(text: String, max_width: float) -> PackedStringArray:
	var f := font("text")
	var rows := PackedStringArray()
	var row := ""
	for word: String in text.split(" ", false):
		var probe := word if row == "" else row + " " + word
		if row != "" and f.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x > max_width:
			rows.append(row)
			row = word
		else:
			row = probe
	if row != "":
		rows.append(row)
	return rows


## Höhe des ganzen Untertitels (Sprecherzeile + Satzzeilen) – zum Stapeln und Zentrieren.
static func height(speaker: String, rows: int) -> float:
	return (NAME_SIZE + NAME_GAP if speaker != "" else 0.0) + rows * LINE_STEP


## Sekunden, bis die Animation eines Untertitels ganz steht (danach zeichnet er sich ruhig) – für Redraw-Schleifen.
static func settle_time(speaker: String, text: String) -> float:
	return _text_start(speaker) + text.length() * CHAR_STEP + CHAR_GLOW + 0.1


static func _text_start(speaker: String) -> float:
	if speaker == "":
		return 0.12
	return NAME_START + speaker.length() * NAME_STEP * 0.5 + TEXT_DELAY


static func _ease_out(k: float) -> float:
	var c := clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - c, 3.0)


static func _ease_expo(k: float) -> float:
	var c := clampf(k, 0.0, 1.0)
	return 1.0 if c >= 1.0 else 1.0 - pow(2.0, -10.0 * c)


## Ein Zufallszeichen, das je Zeichen und je 1/40 s wechselt (stabil innerhalb eines Bildes)
static func _scramble_char(i: int, t: float) -> String:
	var h := hash(Vector2i(i, int(t * 40.0)))
	return SCRAMBLE[absi(h) % SCRAMBLE.length()]


## Zeichnen. bottom = Unterkante des Satzes, center_x = Mitte. t = Sekunden seit dem Erscheinen (groß = alles steht),
## rise = Versatz nach unten (Aufrufer: Ein-/Ausblenden). Rückgabe: Oberkante (für die nächste Durchsage darüber).
static func draw(canvas: CanvasItem, center_x: float, bottom: float, max_width: float, speaker: String, text: String,
		alpha: float, t := 99.0, rise := 0.0) -> float:
	var rows := wrap_rows(text, max_width)
	var f := font("text")
	var fn := font("name")
	var total := height(speaker, rows.size())
	var top := bottom - total + rise
	if alpha <= 0.004:
		return bottom - total
	# Holo-Flackern am Anfang
	if t < FLICKER_TIME:
		alpha *= [1.0, 0.25, 0.9, 0.45, 1.0, 0.7][int(t * 33.0) % 6]
	var tint := accent(speaker)
	var widest := 0.0
	for row: String in rows:
		widest = maxf(widest, f.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x)
	# Band: fährt von der Mitte auf
	var open := _ease_expo(t / BAND_TIME)
	var half := (widest * 0.5 + BAND_PAD_X) * lerpf(0.15, 1.0, open)
	var band := Rect2(center_x - half, top - BAND_PAD_Y - 12.0, half * 2.0, total + BAND_PAD_Y * 2.0 + 18.0)
	canvas.draw_texture_rect(_band_texture(), band, false, Color(COL_BAND, BAND_ALPHA * alpha * 1.15 * open))
	var y := top
	# Sprecher: Name entschlüsselt sich Zeichen für Zeichen, Linien wachsen nach außen
	if speaker != "":
		var name := speaker.to_upper()
		var nw := fn.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
		var base := y + NAME_SIZE
		var x := center_x - nw * 0.5
		for i in name.length():
			var ch := name[i]
			var settle := NAME_START + i * NAME_STEP
			var adv := fn.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
			if t >= NAME_START and ch != " ":
				var shown := ch if t >= settle else _scramble_char(i, t)
				var col := Color(tint, 0.95 * alpha)
				if t < settle:
					col = Color(tint.lerp(Color.WHITE, 0.2), 0.55 * alpha)
				elif t < settle + NAME_FLASH:
					col = Color(Color.WHITE.lerp(tint, (t - settle) / NAME_FLASH), alpha)
				canvas.draw_string(fn, Vector2(x, base + 1.0), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE,
					Color(0, 0, 0, 0.5 * col.a))
				canvas.draw_string(fn, Vector2(x, base), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, col)
			x += adv
		var grow := _ease_out((t - RULE_START) / RULE_TIME)
		if grow > 0.0:
			var mid := base - NAME_SIZE * 0.36
			var gap := nw * 0.5 + 10.0
			var length := RULE_LEN * grow
			for side: float in [-1.0, 1.0]:
				var a := Vector2(center_x + side * gap, mid)
				var b := Vector2(center_x + side * (gap + length), mid)
				canvas.draw_polyline_colors(PackedVector2Array([a, b]),
					PackedColorArray([Color(tint, 0.85 * alpha), Color(tint, 0.0 if grow >= 1.0 else 0.6 * alpha)]), 1.0, true)
				if grow < 1.0:   # Funke an der Spitze
					canvas.draw_circle(b, 3.2, Color(tint, 0.25 * alpha * (1.0 - grow)))
					canvas.draw_circle(b, 1.4, Color(Color.WHITE, 0.9 * alpha * (1.0 - grow)))
		y += NAME_SIZE + NAME_GAP
	# Satz: jedes Zeichen gleitet herein, glüht in der Sprecherfarbe auf und kühlt ab; Lichtstrich an der Schreibfront
	var start := _text_start(speaker)
	var index := 0
	var front := Vector2(-1.0, 0.0)
	var front_k := 1.0
	for row: String in rows:
		var rw := f.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		y += LINE_STEP
		var x := center_x - rw * 0.5
		var baseline := y - 7.0
		for i in row.length():
			var ch := row[i]
			var adv := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
			var appear := start + index * CHAR_STEP
			index += 1
			var k := (t - appear) / CHAR_IN
			if k > 0.0 and ch != " ":
				var e := _ease_out(k)
				var at := Vector2(x, baseline + (1.0 - e) * 11.0)
				var glow := clampf(1.0 - (t - appear) / CHAR_GLOW, 0.0, 1.0)
				var col := Color(COL_TEXT.lerp(tint.lerp(Color.WHITE, 0.35), glow), e * alpha)
				canvas.draw_string(f, at + Vector2(0, 2), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE,
					Color(0, 0, 0, 0.55 * e * alpha))
				if glow > 0.02:
					canvas.draw_string_outline(f, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 5,
						Color(tint, 0.35 * glow * e * alpha))
				canvas.draw_string(f, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, col)
			if k > 0.0 and k < 1.0:
				front = Vector2(x + adv, baseline)
				front_k = k
			x += adv
	# Lichtstrich an der Schreibfront (solange geschrieben wird)
	if front.x >= 0.0:
		var h := TEXT_SIZE * 0.9
		canvas.draw_rect(Rect2(front.x + 1.0, front.y - h, 2.0, h + 4.0), Color(tint.lerp(Color.WHITE, 0.5), 0.8 * alpha))
		canvas.draw_rect(Rect2(front.x - 3.0, front.y - h - 2.0, 10.0, h + 8.0), Color(tint, 0.12 * alpha * (1.0 - front_k * 0.5)))
	return bottom - total
