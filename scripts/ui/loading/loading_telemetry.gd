extends Control
## loading_telemetry.gd – DIE TELEMETRIE DES ZOOMS ins Spiel (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass
## aufwendiger, das muss ein Augenschmaus sein“; Drehbuch ORBITAL INSERTION im Kopf von loading_view.gd). Eine eigene
## Ebene im IntroScreen ÜBER der Linse (loading_lens.gdshader): Schrift und Linien bleiben scharf, während das Bild darunter
## wackelt, verschwimmt und Farbsäume zieht. Im Look der Holo-Projektorkästen des Menüs (Flieder/Violett, Kirche Gold,
## Strahlen und Lichtfächer vom Projektor – hier von der Zielstadt –, getippte Schrift mit leuchtender Spitze).
##
## WAS WANN (t = Sekunden seit begin_zoom, alles als reine Funktion von t bzw. des Stands aus intro_screen):
##   0–0,35     Eckklammern fliegen aus den Bildecken und rahmen die Kugel; links unten baut sich ein Holo-Kasten auf
##              (Strahlen von der Stadtmarke zu seinen Ecken, Kanten mit Lichtfächern, Füllung) – darin der Name des
##              Orbitalnetzes der Fraktion und je Uplink eine Zeile „UPLINK 07A2 > OK“, genau zum Aufschlag.
##   0,72       Klammern schnappen auf die Stadt (ein Bild Überschwingen); TARGET LOCK mit Stadt und Koordinaten, darunter
##              die Freigabe der Drohne; rechts fährt das Höhenband ein (logarithmische Leiter, Kasten „ALT 19,113 KM“).
##   1,15–2,35  ORBITAL INSERTION, links die Geschwindigkeit, ein Zettel „SAT 3F9A“ reitet am Held-Satelliten.
##   2,64       Diamantring: zwei Bilder Farbstörung der ganzen Schrift (dreifach mit Rot/Blau-Versatz).
##   2,75–3,85  ATMOSPHERIC ENTRY mit blinkendem Chip „HULL 1,840 K“; das Höhenband verwischt im Tempo.
##   3,85–4,85  STORM CELL · SIGNAL DEGRADED; alles gedimmt auf 40 %, flackert mit dem Blitz.
##   Durchbruch VISUAL ACQUIRED blinkt mit Zeilenversatz und tippt sich weg; der Kasten klappt zur Mittellinie.
##   5,55–5,85  keine Schrift: nur Stadt, Regen, Neon.
##   ab 5,85    DRONE FEED ACTIVE, Zähler „SECTOR SCAN · BLDG 0 > 212“ im Takt der Scan-Welle.
##   6,85–7,95  je Agent: Klammern schnappen vom Dreifachen auf 22 px, ein Uplink-Strahl von oben, „AGENT 3F9A > ONLINE“.
##   7,95       DRONE LINK ESTABLISHED unten mittig (Gegenstück zu INITIATING DRONE CONNECTION).
##   8,45–8,7   alles klappt gestaffelt zur Mittellinie wie die Holo-Rahmen des Menüs; danach ist nichts mehr da.
## Nur Hex-Kennungen (Agenten, Drohne, Satelliten, Uplinks), Spieltexte nur Englisch.
##
## KEINE KNOTEN IM FLUG: Alle Texte zeichnet _draw selbst (kein HoloLabel, das über gedeckelte Deltas tippte) – die Zahl
## getippter Zeichen ist (t − Beginn) · Zeichen je Sekunde, ein Ruckler springt an die richtige Stelle. prewarm() zeichnet
## jeden Text einmal unsichtbar, solange das Ladebild noch steht: Der Glyphen-Zwischenspeicher der Schrift ist dann
## gefüllt, bevor der Zoom beginnt.
##
## ÖFFENTLICH
##   func setup(info: Dictionary) -> void      faction, city ({name, lat, lon}), drone, uplinks (3), sat, network
##   func prewarm() -> void                    nächstes Bild: alle Texte einmal unsichtbar zeichnen
##   func update(t: float, state: Dictionary) -> void   Stand dieses Bilds (siehe intro_screen._telemetry_state)
##   const END_AT                              ab hier ist nichts mehr zu sehen

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloFrame = preload("res://scripts/ui/holo/holo_frame.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")

const LOCK_AT := 0.72
const JUNCTION := 5.55
const LINK_AT := [0.22, 0.37, 0.52]
const LINK_GROW := 0.12
const CPS := 66.0                 # Tippen: Zeichen je Sekunde
const LEAD := 4                   # leuchtende Spitze (HoloStyle.LEAD)
## Kasten links unten (Einheiten bei 648 Zeilen)
const PANEL_SIZE := Vector2(292.0, 118.0)
const PANEL_MARGIN := 24.0
const PANEL_FROM := 0.04          # Strahlen schießen los …
const PANEL_PHASE := 0.1          # … je Aufbauphase so lange (Menü: 0,3 s – hier im Flug schneller)
## Höhenband rechts
const TAPE_IN := 0.76
const TAPE_PX_PER_DECADE := 62.0
const TAPE_HALF := 150.0
## Agenten (Beat 9)
const AGENT_FROM := 6.85
const AGENT_STAGGER := 0.22
const AGENT_BOX := 22.0
const ESTABLISHED_AT := 7.95
const COLLAPSE_AT := 8.45
const COLLAPSE_TIME := 0.16
const COLLAPSE_STAGGER := 0.05
const END_AT := COLLAPSE_AT + COLLAPSE_STAGGER * 4.0 + COLLAPSE_TIME

## Netzname je Fraktion (Kirche in Gold – siehe _ink)
const NETWORK_NAMES := {
	PlayerFaction.EUROCORP: "EUROCORP ORBITAL NETWORK",
	PlayerFaction.CHURCH: "NEW EPOCH CELESTIAL CHOIR",
	PlayerFaction.UNGUIDED: "UNGUIDED HIJACK RELAY",
}

var tint := Color(0.3, 0.95, 1.0)
var faction := PlayerFaction.DEFAULT

var _light: Control               # additive Lichtschicht (Strahlen, Fächer, Funken, Schein)
var _t := -1.0
var _s := {}
var _prewarm := false
var _city_line := ""
var _drone := "0000"
var _sat := "0000"
var _network := ""
var _uplinks := PackedStringArray(["0000", "0000", "0000"])
var _typed_seen := {}             # Text -> zuletzt getippte Zeichenzahl (Tipp-Ticks)
var _want_tick := false
var _glitch := 0.0                # Farbstörung der Schrift 0..1
var _dim := 1.0                   # Gewitter: Schrift gedimmt
var _fx_alpha := 1.0              # laufende Gruppe: Deckkraft
var _fx_bright := 0.0             # laufende Gruppe: Aufhellen beim Zusammenklappen


func _init() -> void:
	name = "Telemetry"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light = Control.new()
	_light.name = "Light"
	_light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = additive
	_light.draw.connect(_draw_light)
	add_child(_light)


func setup(info: Dictionary) -> void:
	faction = PlayerFaction.sanitize(info.get("faction", PlayerFaction.DEFAULT))
	tint = PlayerFaction.color(faction)
	var city: Dictionary = info["city"] if info.get("city") is Dictionary else {}
	var lat := float(city.get("lat", 0.0))
	var lon := float(city.get("lon", 0.0))
	_city_line = "TARGET LOCK  ·  %s  ·  %.2f°%s %.2f°%s" % [str(city.get("name", "UNKNOWN")), absf(lat),
		"N" if lat >= 0.0 else "S", absf(lon), "E" if lon >= 0.0 else "W"]
	_drone = str(info.get("drone", _drone))
	_sat = str(info.get("sat", _sat))
	var links: Variant = info.get("uplinks")
	if links is PackedStringArray and (links as PackedStringArray).size() >= 3:
		_uplinks = links
	_network = str(NETWORK_NAMES.get(faction, NETWORK_NAMES[PlayerFaction.EUROCORP]))


func prewarm() -> void:
	_prewarm = true
	queue_redraw()


func update(t: float, state: Dictionary) -> void:
	_t = t
	_s = state
	queue_redraw()
	_light.queue_redraw()


# ==============================================================================
#  ZEIT UND KURVEN
# ==============================================================================

## Holt Schwung über das Ziel hinaus und federt zurück (Klammern fliegen ein)
static func _out_back(x: float) -> float:
	var k := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + k * k * (2.7 * k + 1.7)


## 1 ab edge, sonst 0 (wie step im Shader)
static func _step(edge: float, x: float) -> float:
	return 1.0 if x >= edge else 0.0


static func _ease_out(x: float) -> float:
	var k := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - k * k * k


## Zusammenklappen ab at (0 = steht, 1 = weg)
func _fold(at: float) -> float:
	return clampf((_t - at) / COLLAPSE_TIME, 0.0, 1.0)


## Gruppe mit Zusammenklappen um die Mittellinie mid_y beginnen (wie holo_frame.VANISHING: Höhe -> 0, kurz heller)
func _group(canvas: CanvasItem, mid_y: float, fold: float, alpha := 1.0) -> bool:
	_fx_alpha = alpha * (1.0 - smoothstep(0.55, 1.0, fold)) * _dim
	_fx_bright = 0.6 * sin(fold * PI)
	var sy := maxf(1.0 - fold * fold, 0.02)
	canvas.draw_set_transform(Vector2(0.0, mid_y * (1.0 - sy)), 0.0, Vector2(1.0, sy))
	return _fx_alpha > 0.004


func _end_group(canvas: CanvasItem) -> void:
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_fx_alpha = 1.0
	_fx_bright = 0.0


## Farbe in der laufenden Gruppe (Deckkraft, Aufhellen)
func _c(col: Color, a := 1.0) -> Color:
	var out := col.lerp(Color.WHITE, _fx_bright)
	out.a = col.a * a * _fx_alpha
	return out


## Linienfarbe der Holo-Elemente: EuroCorp Flieder, Kirche/Unguided ihre Farbe (wie loading_steps.gold)
func _ink() -> Color:
	return tint if faction != PlayerFaction.EUROCORP else HoloStyle.COL_PANEL_LINE


# ==============================================================================
#  SCHRIFT
# ==============================================================================

## Text mit Schatten und – bei Farbstörung – dreifach mit Rot/Blau-Versatz
func _str(canvas: CanvasItem, font: Font, pos: Vector2, text: String, fsize: int, col: Color) -> void:
	if text == "":
		return
	canvas.draw_string(font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize,
		Color(0.0, 0.0, 0.04, 0.6 * col.a))
	if _glitch > 0.01:
		canvas.draw_string(font, pos + Vector2(-2.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize,
			Color(1.0, 0.2, 0.3, 0.7 * col.a * _glitch))
		canvas.draw_string(font, pos + Vector2(2.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize,
			Color(0.3, 0.5, 1.0, 0.7 * col.a * _glitch))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


## Getippter Text ab t0 (siehe Kopf): fertige Zeichen in col, davor LEAD Zeichen im Verlauf der Holo-Schrift
## (Cyan bzw. Flieder -> Weiß, die vorderste blendet ein). align 0 links, 1 Mitte (pos = Mitte der Grundlinie).
func _typed(canvas: CanvasItem, font: Font, pos: Vector2, text: String, fsize: int, col: Color, t0: float,
		cps := CPS, align := 0) -> void:
	var typed := (_t - t0) * cps
	if typed <= 0.0 or text == "":
		return
	var n := text.length()
	var key := text + str(t0)
	var ti := int(typed)
	if not _prewarm and ti < n and int(_typed_seen.get(key, -1)) < ti and text.substr(ti, 1).strip_edges() != "":
		_want_tick = true
	_typed_seen[key] = ti
	var x0 := pos.x
	if align == 1:
		x0 -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x * 0.5
	var full := mini(ti, n)
	if full > 0:
		_str(canvas, font, Vector2(x0, pos.y), text.substr(0, full), fsize, col)
	if ti >= n + LEAD:
		return
	var frac := typed - floorf(typed)
	var cyan := faction == PlayerFaction.EUROCORP
	for i in LEAD:
		var idx := full + i
		if idx >= n:
			break
		var ch := text.substr(idx, 1)
		var lc := HoloStyle.lead_color(i, LEAD, cyan)
		lc.a = col.a * (frac if i == LEAD - 1 else 1.0)
		var x := x0 + font.get_string_size(text.substr(0, idx), HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		canvas.draw_string(font, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, lc)


## Tausenderpunkte wie im Englischen: 19113 -> "19,113"
static func _thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if value < 0 else "") + out


static func _alt_text(alt_m: float) -> String:
	if alt_m >= 10000.0:
		return "%s KM" % _thousands(roundi(alt_m / 1000.0))
	return "%s M" % _thousands(roundi(maxf(alt_m, 0.0)))


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	if _prewarm:
		_draw_prewarm()
		_prewarm = false
		return
	if _t < 0.0:
		return
	_want_tick = false
	var bead := float(_s.get("bead", 0.0))
	_glitch = clampf((bead - 0.45) * 2.5, 0.0, 1.0)
	var bolt_u := float(_s.get("bolt_u", -1.0))
	var flicker := 0.0
	if bolt_u >= 0.0 and bolt_u < 0.3:
		flicker = 0.6 * (exp(-pow((bolt_u - 0.03) / 0.02, 2.0)) + 0.9 * exp(-pow((bolt_u - 0.15) / 0.03, 2.0)))
	var storm := smoothstep(3.9, 4.1, _t) * (1.0 - smoothstep(5.25, 5.42, _t))
	_dim = clampf(1.0 - 0.6 * storm + flicker * storm, 0.0, 1.0)
	_draw_brackets()
	_draw_panel()
	_draw_captions()
	_draw_tape()
	_draw_velocity()
	_draw_hero_tag()
	_dim = 1.0
	_draw_agents()
	_draw_established()
	if _want_tick:
		HoloSounds.play(HoloSounds.TYPING)


## Alle Texte einmal unsichtbar (Glyphen-Zwischenspeicher füllen, siehe Kopf)
func _draw_prewarm() -> void:
	var ghost := Color(1.0, 1.0, 1.0, 0.004)
	var texts := PackedStringArray([_city_line, "DRONE %s  ·  INSERTION AUTHORISED" % _drone, "ORBITAL INSERTION",
		"ATMOSPHERIC ENTRY", "HULL 1,840 K", "STORM CELL  ·  SIGNAL DEGRADED", "VISUAL ACQUIRED", "DRONE FEED ACTIVE",
		"SECTOR SCAN  ·  BLDG 0 > 0123456789", "DRONE LINK ESTABLISHED", "AGENT ABCDEF > ONLINE", _network, "SAT " + _sat,
		"UPLINK 0123456789ABCDEF > OK", "ALT 0123456789,. KM M", "VEL KM/S M/S", "SIGNAL LINK"])
	for kind: String in ["title", "tracked", "bold", "body"]:
		var font := HoloStyle.font(kind)
		for fsize: int in [9, 10, 11, 12, 13, 16, 18, 20, 24, 26]:
			for text: String in texts:
				draw_string(font, Vector2(4.0, 40.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, ghost)


# --- Eckklammern: fliegen ein, rahmen die Kugel, schnappen auf die Stadt -------------------------------------------

func _draw_brackets() -> void:
	var center: Vector2 = _s.get("center", size * 0.5)
	var radius := float(_s.get("radius", 160.0))
	var city: Vector2 = _s.get("city_px", size * 0.5)
	var breach := float(_s.get("breach_u", -1.0))
	var fold := clampf(breach / COLLAPSE_TIME, 0.0, 1.0) if breach >= 0.0 else 0.0
	if fold >= 1.0:
		return
	var box_c := center
	var half := Vector2(radius, radius) * 1.16
	var arm := 24.0
	if _t >= LOCK_AT:
		# Schnappen: vom Kugelrahmen auf die Stadt, ein Bild Überschwingen, dann ruhiges Atmen
		var k := _out_back((_t - LOCK_AT) / 0.09)
		var lock_half := 30.0 + 3.0 * sin((_t - LOCK_AT) * 5.0)
		box_c = center.lerp(city, clampf(k, 0.0, 1.0))
		half = half.lerp(Vector2(lock_half, lock_half), k)
		arm = lerpf(24.0, 11.0, clampf(k, 0.0, 1.0))
	var fly := _out_back(_t / 0.35)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var inset := 18.0
	var screen := [Vector2(inset, inset), Vector2(size.x - inset, inset), Vector2(size.x - inset, size.y - inset),
		Vector2(inset, size.y - inset)]
	if not _group(self, box_c.y, fold):
		_end_group(self)
		return
	var col := _c(tint, 0.9)
	var lock_hot := clampf(1.0 - (_t - LOCK_AT) * 6.0, 0.0, 1.0) if _t >= LOCK_AT else 0.0
	for i in 4:
		var d: Vector2 = corners[i]
		var target := box_c + d * half
		var p := (screen[i] as Vector2).lerp(target, fly)
		var c := col.lerp(_c(Color.WHITE), lock_hot * 0.7)
		draw_line(p, p - Vector2(d.x, 0.0) * arm, c, 1.6, true)
		draw_line(p, p - Vector2(0.0, d.y) * arm, c, 1.6, true)
	if _t >= LOCK_AT:
		# Fadenkreuz-Striche zur Mitte, sobald die Klammern sitzen
		var k2 := smoothstep(LOCK_AT + 0.05, LOCK_AT + 0.2, _t)
		var tick := Color(col, col.a * 0.6 * k2)
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(box_c + d * (half.x + 4.0), box_c + d * (half.x + 12.0), tick, 1.2, true)
	_end_group(self)


# --- Holo-Kasten links unten: Orbitalnetz und Uplinks ----------------------------------------------------------------

func _panel_rect() -> Rect2:
	return Rect2(Vector2(PANEL_MARGIN, size.y - PANEL_MARGIN - PANEL_SIZE.y), PANEL_SIZE)


func _panel_fold() -> float:
	var breach := float(_s.get("breach_u", -1.0))
	return clampf(breach / COLLAPSE_TIME, 0.0, 1.0) if breach >= 0.0 else 0.0


## Aufbau des Kastens 0..4: 0–1 Strahlen, 1–2 Ober-/Unterkante, 2–3 Seiten, 3–4 Füllung
func _panel_k() -> float:
	return clampf((_t - PANEL_FROM) / PANEL_PHASE, 0.0, 4.0)


func _draw_panel() -> void:
	var rect := _panel_rect()
	var fold := _panel_fold()
	var k := _panel_k()
	if k <= 1.0 or fold >= 1.0:
		return
	if not _group(self, rect.get_center().y, fold):
		_end_group(self)
		return
	var ink := _ink()
	var cut := 10.0
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	if k < 3.0:
		# Kanten im Aufbau (wie holo_frame._draw_edges)
		var w := rect.size.x
		if k < 2.0:
			var k2 := k - 1.0
			draw_line(Vector2(x0, y0), Vector2(x0 + (w - cut) * k2, y0), _c(ink), 1.5)
			draw_line(Vector2(x1 - w * k2, y1), Vector2(x1, y1), _c(ink), 1.5)
		else:
			var k3 := k - 2.0
			var top := y0 + cut
			draw_line(Vector2(x0, y0), Vector2(x1 - cut, y0), _c(ink), 1.5)
			draw_line(Vector2(x1 - cut, y0), Vector2(x1, top), _c(ink), 1.5)
			draw_line(Vector2(x0, y1), Vector2(x1, y1), _c(ink), 1.5)
			draw_line(Vector2(x1, top), Vector2(x1, top + (y1 - top) * k3), _c(ink), 1.5)
			draw_line(Vector2(x0, y1 - (y1 - y0) * k3), Vector2(x0, y1), _c(ink), 1.5)
		_end_group(self)
		return
	var fill_k := clampf(k - 3.0, 0.0, 1.0)
	var fill := tint.darkened(0.62) if faction != PlayerFaction.EUROCORP else HoloStyle.COL_PANEL_FILL
	var pts := PackedVector2Array([Vector2(x0, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut), Vector2(x1, y1),
		Vector2(x0, y1)])
	var body := HoloStyle.backdrop_fill(fill, HoloStyle.PANEL_FILL_ALPHA)
	draw_colored_polygon(pts, _c(body, fill_k))
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, _c(Color(ink, 0.16)), 6.0)
	draw_polyline(closed, _c(ink), 1.5)
	if fill_k < 0.3:
		_end_group(self)
		return
	var f_head := HoloStyle.font("tracked")
	var f_row := HoloStyle.font("tracked")
	var head_col := HoloStyle.COL_GOLD if faction == PlayerFaction.CHURCH else tint
	_typed(self, f_head, Vector2(x0 + 12.0, y0 + 21.0), _network, 11, _c(head_col), PANEL_FROM + PANEL_PHASE * 3.2)
	draw_line(Vector2(x0 + 12.0, y0 + 30.0), Vector2(x1 - 14.0, y0 + 30.0), _c(Color(ink, 0.45)), 1.0)
	for i in 3:
		var at := float(LINK_AT[i])
		var y := y0 + 48.0 + float(i) * 18.0
		var landed := _t >= at + LINK_GROW
		var line := "UPLINK %s >" % _uplinks[i]
		if _t >= at - 0.06:
			draw_rect(Rect2(x0 + 12.0, y - 7.0, 5.0, 5.0), _c(HoloStyle.COL_GREEN if landed else Color(tint, 0.6)))
		_typed(self, f_row, Vector2(x0 + 24.0, y), line, 11, _c(HoloStyle.COL_TEXT), at - 0.06)
		if landed:
			var flash := clampf(1.0 - (_t - at - LINK_GROW) * 5.0, 0.0, 1.0)
			var lx := x0 + 24.0 + f_row.get_string_size(line + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			_str(self, HoloStyle.font("bold"), Vector2(lx, y), "OK", 11, _c(HoloStyle.COL_GREEN.lerp(Color.WHITE, flash)))
	# Signal: drei Segmente füllen sich mit den Aufschlägen, im Gewitter flackern sie
	var bar_y := y1 - 13.0
	_str(self, f_row, Vector2(x0 + 12.0, bar_y + 4.0), "SIGNAL", 9, _c(HoloStyle.COL_TEXT_DIM))
	var seg_w := 26.0
	for i in 9:
		var sx := x0 + 62.0 + float(i) * (seg_w + 3.0)
		var lit := 0.0
		for l in 3:
			if _t >= float(LINK_AT[l]) + LINK_GROW and i < (l + 1) * 3:
				lit = 1.0
		var storm := smoothstep(3.9, 4.1, _t)
		if storm > 0.0 and i >= 3:
			lit *= 0.25 + 0.75 * _step(0.5, fposmod(sin(_t * 23.0 + float(i) * 1.7) * 7.0, 1.0)) * (1.0 - storm * 0.6)
		var seg := PackedVector2Array([Vector2(sx, bar_y + 4.0), Vector2(sx + 3.0, bar_y - 4.0),
			Vector2(sx + 3.0 + seg_w, bar_y - 4.0), Vector2(sx + seg_w, bar_y + 4.0)])
		draw_colored_polygon(seg, _c(Color(ink, 0.15)))
		if lit > 0.0:
			draw_colored_polygon(seg, _c(tint, lit))
	_end_group(self)


# --- Titelzeilen oben mittig ----------------------------------------------------------------------------------------

## Eine Titelzeile von t_in bis t_out (danach klappt sie in COLLAPSE_TIME zusammen); kicker darunter, optional
func _caption(text: String, t_in: float, t_out: float, fsize: int, col: Color, kicker := "", kicker_at := -1.0) -> void:
	if _t < t_in or _t > t_out + COLLAPSE_TIME:
		return
	var y := 62.0
	if not _group(self, y + 6.0, _fold(t_out)):
		_end_group(self)
		return
	var mid := size.x * 0.5
	_typed(self, HoloStyle.font("title"), Vector2(mid, y), text, fsize, _c(col), t_in, CPS, 1)
	if kicker != "":
		_typed(self, HoloStyle.font("tracked"), Vector2(mid, y + 22.0), kicker, 11, _c(tint), kicker_at, 80.0, 1)
	_end_group(self)


func _draw_captions() -> void:
	var white := HoloStyle.COL_WHITE
	_caption(_city_line, LOCK_AT + 0.04, 1.58, 18, white, "DRONE %s  ·  INSERTION AUTHORISED" % _drone, LOCK_AT + 0.3)
	_caption("ORBITAL INSERTION", 1.78, 2.58, 20, white)
	_caption("ATMOSPHERIC ENTRY", 2.8, 3.82, 20, white)
	if _t >= 2.95 and _t < 3.82 + COLLAPSE_TIME:
		# Chip HULL: zählt mit dem Plasma hoch, blinkt
		var chip_col := HoloStyle.COL_RED if faction == PlayerFaction.CHURCH else HoloStyle.COL_GOLD
		var temp := lerpf(240.0, 1840.0, smoothstep(2.95, 3.45, _t))
		var text := "HULL %s K" % _thousands(roundi(temp / 10.0) * 10)
		var blink := 0.55 + 0.45 * _step(0.5, fposmod(_t * 3.2, 1.0))
		if _group(self, 98.0, _fold(3.82)):
			var font := HoloStyle.font("bold")
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
			var r := Rect2(Vector2(size.x * 0.5 - w * 0.5, 88.0), Vector2(w, 20.0))
			draw_rect(r, _c(Color(chip_col, 0.16 * blink)))
			draw_rect(r, _c(chip_col, blink), false, 1.2)
			_str(self, font, Vector2(r.position.x + 9.0, r.position.y + 14.5), text, 12, _c(chip_col, blink))
		_end_group(self)
	_caption("STORM CELL  ·  SIGNAL DEGRADED", 3.96, 5.05, 18, Color(0.82, 0.84, 0.95))
	_draw_stamp()
	_caption("DRONE FEED ACTIVE", JUNCTION + 0.3, 6.78, 18, white)
	var total := int(_s.get("scan_total", 0))
	if total > 0 and _t >= JUNCTION + 0.42 and _t < 6.78 + COLLAPSE_TIME:
		var count := int(_s.get("scan_count", 0))
		var line := "SECTOR SCAN  ·  BLDG %d > %d" % [count, total]
		if _group(self, 88.0, _fold(6.78)):
			var font := HoloStyle.font("tracked")
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			_str(self, font, Vector2(size.x * 0.5 - w * 0.5, 88.0), line, 11, _c(tint))
		_end_group(self)


## VISUAL ACQUIRED: blinkt beim Durchbruch mit Zeilenversatz, tippt sich dann weg (vor dem Übergang ist es fort)
func _draw_stamp() -> void:
	var u := float(_s.get("breach_u", -1.0))
	if u < 0.0 or u > 0.3:
		return
	var text := "VISUAL ACQUIRED"
	var blink := _step(0.5, fposmod(u * 22.0, 1.0)) if u < 0.14 else 1.0
	var keep := text.length() - int(clampf((u - 0.16) / 0.12, 0.0, 1.0) * float(text.length()))
	if keep <= 0 or blink <= 0.0:
		return
	var shown := text.substr(0, keep)
	var font := HoloStyle.font("title")
	var w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var pos := Vector2(size.x * 0.5 - w * 0.5, size.y * 0.5 + 9.0)
	var tear := 6.0 * sin(u * 90.0) if u < 0.12 else 0.0
	_glitch = maxf(_glitch, 1.0 - smoothstep(0.08, 0.14, u))
	draw_rect(Rect2(pos + Vector2(-14.0, -28.0), Vector2(w + 28.0, 38.0)), Color(0.02, 0.01, 0.07, 0.45))
	draw_rect(Rect2(pos + Vector2(-14.0, -28.0), Vector2(w + 28.0, 38.0)), Color(tint, 0.9), false, 1.5)
	_str(self, font, pos + Vector2(tear, 0.0), shown, 26, Color(HoloStyle.COL_WHITE, 1.0))
	_glitch = 0.0


# --- Höhenband rechts: logarithmische Leiter, Kasten mit der Höhe ----------------------------------------------------

func _draw_tape() -> void:
	if _t < TAPE_IN:
		return
	var alt := maxf(float(_s.get("alt_m", 0.0)), 1.0)
	var slide := _ease_out((_t - TAPE_IN) / 0.25)
	var x := size.x - 70.0 + (1.0 - slide) * 90.0
	var mid := size.y * 0.5
	if not _group(self, mid, _fold(COLLAPSE_AT)):
		_end_group(self)
		return
	var ink := _ink()
	var rate := absf(float(_s.get("rate", 0.0)))
	var smear := clampf(rate * 6.0, 0.0, 18.0) * (1.0 if _t < JUNCTION else 0.0)
	draw_line(Vector2(x, mid - TAPE_HALF), Vector2(x, mid + TAPE_HALF), _c(Color(ink, 0.55)), 1.2)
	var lg := log(alt) / log(10.0)
	var first := floori(lg - TAPE_HALF / TAPE_PX_PER_DECADE) - 1
	var last := ceili(lg + TAPE_HALF / TAPE_PX_PER_DECADE) + 1
	var f_lab := HoloStyle.font("tracked")
	for dec in range(maxi(first, 0), last + 1):
		for m: float in [1.0, 2.0, 5.0]:
			var v := m * pow(10.0, float(dec))
			var y := mid - (log(v) / log(10.0) - lg) * TAPE_PX_PER_DECADE
			if absf(y - mid) > TAPE_HALF:
				continue
			var edge := 1.0 - smoothstep(TAPE_HALF * 0.7, TAPE_HALF, absf(y - mid))
			var major := is_equal_approx(m, 1.0)
			var len := 12.0 if major else 6.0
			var col := _c(Color(ink, (0.9 if major else 0.5) * edge))
			if smear > 0.5:
				# im Sturz verwischt die Leiter (Bewegungsunschärfe längs des Bands)
				draw_rect(Rect2(Vector2(x - len, y - smear * 0.5), Vector2(len, smear)), _c(Color(ink, 0.12 * edge)))
			draw_line(Vector2(x - len, y), Vector2(x, y), col, 1.2)
			if major:
				_str(self, f_lab, Vector2(x - 58.0, y + 3.5), _alt_text(v).replace(" ", " "), 9,
					_c(Color(HoloStyle.COL_TEXT_DIM, edge)))
	# Kasten mit der Höhe, Zeiger zur Leiter
	var text := "ALT " + _alt_text(alt)
	var font := HoloStyle.font("bold")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0
	var r := Rect2(Vector2(x - w - 18.0, mid - 11.0), Vector2(w, 22.0))
	draw_rect(r, _c(Color(0.02, 0.01, 0.08, 0.7)))
	draw_rect(r, _c(tint), false, 1.4)
	draw_colored_polygon(PackedVector2Array([Vector2(r.end.x, mid - 5.0), Vector2(x - 2.0, mid), Vector2(r.end.x, mid + 5.0)]),
		_c(tint))
	_str(self, font, Vector2(r.position.x + 8.0, mid + 4.5), text, 12, _c(HoloStyle.COL_WHITE))
	_end_group(self)


# --- Geschwindigkeit links -------------------------------------------------------------------------------------------

## Angezeigte Geschwindigkeit (m/s): im All die Bahngeschwindigkeit nach der Höhe (steigt beim Sinken), im Sturz kurz
## darüber (Gipfel), dann die echte Sinkgeschwindigkeit aus Höhe und Tempo – nahtlos über den Übergang
func _velocity() -> float:
	var alt := maxf(float(_s.get("alt_m", 0.0)), 0.0)
	var rate := maxf(float(_s.get("rate", 0.0)), 0.0)
	var orbital := 7900.0 * sqrt(6.371e6 / (6.371e6 + alt))
	var boost := 1.0 + 0.42 * smoothstep(2.75, 3.25, _t) * (1.0 - smoothstep(3.35, 3.85, _t))
	var k := lerpf(2.566, 1.0, smoothstep(JUNCTION - 0.6, JUNCTION + 0.3, _t))
	var real := minf(alt * rate * k, orbital)
	return lerpf(orbital * boost, real, smoothstep(3.6, 4.15, _t))


func _draw_velocity() -> void:
	if _t < 1.15:
		return
	var slide := _ease_out((_t - 1.15) / 0.25)
	var mid := size.y * 0.5
	var x := 34.0 - (1.0 - slide) * 90.0
	if not _group(self, mid, _fold(COLLAPSE_AT + COLLAPSE_STAGGER)):
		_end_group(self)
		return
	var v := _velocity()
	var text := ("%.2f KM/S" % (v / 1000.0)) if v >= 1000.0 else ("%d M/S" % roundi(v))
	var font := HoloStyle.font("bold")
	var w := maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0, 96.0)
	var r := Rect2(Vector2(x, mid - 11.0), Vector2(w, 22.0))
	_str(self, HoloStyle.font("tracked"), Vector2(x, mid - 17.0), "VEL", 9, _c(HoloStyle.COL_TEXT_DIM))
	draw_rect(r, _c(Color(0.02, 0.01, 0.08, 0.7)))
	draw_rect(r, _c(_ink()), false, 1.4)
	_str(self, font, Vector2(x + 8.0, mid + 4.5), text, 12, _c(HoloStyle.COL_WHITE))
	# kleine Tempoleiste: füllt sich mit dem Tempo
	var fill := clampf(v / 11500.0, 0.0, 1.0)
	draw_rect(Rect2(Vector2(x, mid + 15.0), Vector2(w, 3.0)), _c(Color(_ink(), 0.2)))
	draw_rect(Rect2(Vector2(x, mid + 15.0), Vector2(w * fill, 3.0)), _c(tint))
	_end_group(self)


# --- Zettel am Held-Satelliten ---------------------------------------------------------------------------------------

func _draw_hero_tag() -> void:
	var k := float(_s.get("hero_k", 0.0))
	if k <= 0.02:
		return
	var p: Vector2 = _s.get("hero_px", Vector2.ZERO)
	var r := float(_s.get("hero_size", 20.0))
	var elbow := p + Vector2(r * 0.7 + 18.0, -r * 0.7 - 18.0)
	var text := "SAT " + _sat
	var font := HoloStyle.font("tracked")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	var col := Color(tint, 0.85 * k * _dim)
	draw_line(p + Vector2(r * 0.55, -r * 0.55), elbow, col, 1.0, true)
	draw_line(elbow, elbow + Vector2(w, 0.0), col, 1.0, true)
	draw_rect(Rect2(elbow + Vector2(0.0, -17.0), Vector2(w, 15.0)), Color(0.02, 0.01, 0.07, 0.5 * k))
	_str(self, font, elbow + Vector2(5.0, -5.0), text, 11, Color(HoloStyle.COL_WHITE, k * _dim))


# --- Agenten aufschalten (Beat 9) ------------------------------------------------------------------------------------

func _draw_agents() -> void:
	var agents: Array = _s.get("agents", [])
	if agents.is_empty() or _t < AGENT_FROM:
		return
	for i in agents.size():
		var info: Dictionary = agents[i]
		if not bool(info.get("vis", false)):
			continue
		var t_i := AGENT_FROM + AGENT_STAGGER * float(i)
		if _t < t_i:
			continue
		var p: Vector2 = info["px"]
		var fold := _fold(COLLAPSE_AT + COLLAPSE_STAGGER * (2.0 + float(i) * 0.25))
		if not _group(self, p.y, fold):
			_end_group(self)
			continue
		var k := _out_back((_t - t_i) / 0.18)
		var half := lerpf(AGENT_BOX * 1.5, AGENT_BOX * 0.5, k)
		var hot := clampf(1.0 - (_t - t_i - 0.18) * 5.0, 0.0, 1.0) if _t >= t_i + 0.18 else 1.0
		var col := _c(tint.lerp(Color.WHITE, hot * 0.6))
		var arm := half * 0.55
		for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c := p + d * half
			draw_line(c, c - Vector2(d.x, 0.0) * arm, col, 1.6, true)
			draw_line(c, c - Vector2(0.0, d.y) * arm, col, 1.6, true)
		var text := "AGENT %s > ONLINE" % str(info.get("id", "0000"))
		var font := HoloStyle.font("tracked")
		var tp := p + Vector2(half + 8.0, -half + 9.0)
		_typed(self, font, tp, text, 11, _c(HoloStyle.COL_WHITE), t_i + 0.1, 72.0)
		_end_group(self)


# --- DRONE LINK ESTABLISHED unten mittig ------------------------------------------------------------------------------

func _draw_established() -> void:
	if _t < ESTABLISHED_AT:
		return
	var y := size.y - 66.0
	if not _group(self, y - 6.0, _fold(COLLAPSE_AT)):
		_end_group(self)
		return
	var text := "DRONE LINK ESTABLISHED"
	var font := HoloStyle.font("title")
	_typed(self, font, Vector2(size.x * 0.5, y), text, 22, _c(HoloStyle.COL_WHITE), ESTABLISHED_AT, 60.0, 1)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var k := smoothstep(ESTABLISHED_AT, ESTABLISHED_AT + 0.35, _t)
	var line := _c(Color(tint, 0.7))
	draw_line(Vector2(size.x * 0.5 - w * 0.5 * k, y + 10.0), Vector2(size.x * 0.5 + w * 0.5 * k, y + 10.0), line, 1.2)
	_end_group(self)


# ==============================================================================
#  LICHTSCHICHT (additiv): Strahlen und Fächer des Kastens, Uplink-Strahlen zu den Agenten, Schein
# ==============================================================================

func _draw_light() -> void:
	if _prewarm or _t < 0.0:
		return
	var ink := _ink()
	# Aufbau des Kastens: Projektor = Zielmarke der Stadt
	var k := _panel_k()
	var rect := _panel_rect()
	var origin: Vector2 = _s.get("city_px", size * 0.5)
	if k > 0.0 and k < 3.0 and _panel_fold() <= 0.0:
		var x0 := rect.position.x
		var y0 := rect.position.y
		var x1 := rect.end.x
		var y1 := rect.end.y
		var cut := 10.0
		var lag := HoloStyle.SWEEP_LAG
		if k < 1.0:
			var a := origin.lerp(Vector2(x0, y0), k)
			var b := origin.lerp(Vector2(x1, y1), k)
			HoloFrame._beam(_light, origin, a, ink)
			HoloFrame._beam(_light, origin, b, ink)
			HoloFrame._sparkle(_light, a, ink, _t)
			HoloFrame._sparkle(_light, b, ink, _t + 0.37)
		elif k < 2.0:
			var k2 := k - 1.0
			var w := x1 - x0
			var top_tip := Vector2(x0 + (w - cut) * k2, y0)
			var bottom_tip := Vector2(x1 - w * k2, y1)
			HoloFrame._fan(_light, origin, top_tip, Vector2(maxf(top_tip.x - lag, x0), y0), ink)
			HoloFrame._fan(_light, origin, bottom_tip, Vector2(minf(bottom_tip.x + lag, x1), y1), ink)
			HoloFrame._sparkle(_light, top_tip, ink, _t)
			HoloFrame._sparkle(_light, bottom_tip, ink, _t + 0.37)
		else:
			var k3 := k - 2.0
			var top := y0 + cut
			var right_tip := Vector2(x1, top + (y1 - top) * k3)
			var left_tip := Vector2(x0, y1 - (y1 - y0) * k3)
			HoloFrame._fan(_light, origin, right_tip, Vector2(x1, maxf(right_tip.y - lag, top)), ink)
			HoloFrame._fan(_light, origin, left_tip, Vector2(x0, minf(left_tip.y + lag, y1)), ink)
			HoloFrame._sparkle(_light, right_tip, ink, _t)
			HoloFrame._sparkle(_light, left_tip, ink, _t + 0.37)
	# Uplink-Strahlen von oben auf jeden Agenten (0,3 s), Verlauf von hell (Agent) nach durchsichtig (Bildrand)
	var agents: Array = _s.get("agents", [])
	for i in agents.size():
		var info: Dictionary = agents[i]
		if not bool(info.get("vis", false)):
			continue
		var t_i := AGENT_FROM + AGENT_STAGGER * float(i)
		var u := (_t - t_i) / 0.3
		if u < 0.0 or u > 1.0:
			continue
		var p: Vector2 = info["px"]
		var a := sin(u * PI)
		var w_top := 26.0 * (1.0 - u * 0.6)
		var poly := PackedVector2Array([Vector2(p.x - w_top, 0.0), Vector2(p.x + w_top, 0.0), Vector2(p.x + 2.0, p.y),
			Vector2(p.x - 2.0, p.y)])
		var cols := PackedColorArray([Color(tint, 0.0), Color(tint, 0.0), Color(tint.lerp(Color.WHITE, 0.5), 0.5 * a),
			Color(tint.lerp(Color.WHITE, 0.5), 0.5 * a)])
		_light.draw_polygon(poly, cols)
		_light.draw_line(Vector2(p.x, 0.0), p, Color(Color.WHITE, 0.35 * a), 1.0, true)
		_light.draw_circle(p, 6.0 + 10.0 * u, Color(tint, 0.25 * a))
