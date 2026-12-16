extends RefCounted
## lobby_art.gd – ZEICHENBAUSTEINE DES MENÜS. MENUE-MIX (2026-11-24), Bauplan scratchpad menue_bau/PLAN.md 6: Hauptmenü (Entwurf B
## „geführt“) und Lobby (Entwurf A „ein Blick“) zeigen Bilder statt Text – Kartenskizze mit Basen, Stufenbalken, Figürchen, Wappen,
## Aufstellungs-Bildchen und die vier Kachelbilder. NUR ZEICHNEN: jede Klasse ist ein Control mit _draw, Setter rufen
## queue_redraw, mouse_filter = IGNORE (wer klicken will, legt einen Knopf darüber oder setzt den Filter selbst). _draw läuft nur nach
## queue_redraw (Setter, Größenwechsel) – kein Code je Bild, keine Zufallszahl außer festen Saaten, kein Netz, kein Profil.
## Benutzung: const Art = preload("res://scripts/ui/lobby_art.gd") → Art.MapSketch.new(), Art.TEAM_COLORS[0] …
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 8: MapSketch.ons zeichnet eine Wellenmodus-Karte statt Basen –
## Sammelpunkt (cyan), Tore als rote Warnzeichen mit Pfeil zur Mitte, Kistenpunkte (gold); TilePicture.foot hält unten einen Streifen
## frei (Chip PLAY ONSLAUGHT auf der Kachel VS PC).
## CYBER-SYMBOLE (2026-11-30, Nutzer: „das menu sieht mit den symbolen aus wie ein kinderspiel. das muss schon cyberpunk aussehen“):
## kantige HUD-Vektorgrafik statt Piktogramm-Männchen, Herzen, Pastellkreisen. Regeln: keine Rundungen als Gestalt (Fasen,
## Sechsecke, Eckklammern), Cyan + Neon-Magenta + Warn-Orange auf Schwarzblau, Flieder nur noch als schwache Nebenlinie,
## Technikdetails (Scanlines, Strichcode, Messstriche, Kennzeilen, Warnstreifen), Farbversatz-Doppeldruck an Hauptmotiven.
## Schnittstellen (Klassen, Setter, Mindestgrößen, Ink-Signaturen) unverändert – main_menu.gd/net_lobby.gd brauchen nichts.

const PlayerFaction = preload("res://scripts/data/player_faction.gd")

## Teamfarben A–D (= net_lobby TEAM_LETTER_COLORS)
const TEAM_COLORS := [Color(0.0, 0.88, 1.0), Color(1.0, 0.40, 0.14), Color(1.0, 0.85, 0.22), Color(0.70, 0.42, 1.0)]
const COL_CYAN := Color(0.0, 0.988, 0.988)            # HoloStyle.COL_CYAN
const COL_GRID := Color(0.486, 0.988, 0.988)          # Raster/Linien der Skizze (#7cfcfc)
const COL_LILAC := Color(0.659, 0.533, 0.988)         # Flieder-Linie (#a888fc) – nur noch schwache Nebenlinie
const COL_PALE := Color(0.91, 0.894, 0.988)           # helles Flieder (#e8e4fc) – nur noch schwache Nebenlinie
const COL_DEEP := Color(0.020, 0.024, 0.075)          # Kartengrund (schwarzblau)
const COL_HOLE := Color(0.016, 0.020, 0.055)          # Innen der Basen
const COL_HEART := Color(1.0, 0.165, 0.427)           # Neon-Magenta (#ff2a6d): Med-Kreuz (IMPOSSIBLE+, HANDICAP)
const COL_MAGENTA := Color(1.0, 0.165, 0.427)
const COL_WARN := Color(1.0, 0.72, 0.12)              # Warnstreifen
const COL_GREEN := Color(0.35, 0.95, 0.55)
const COL_GATE := Color(1.0, 0.32, 0.22)              # ONSLAUGHT (2026-11-24): Tore der Wellen (rot)
const COL_CRATE := Color(1.0, 0.82, 0.25)             # ONSLAUGHT (2026-11-24): Kistenpunkte (gold)


## Gemeinsame Pinsel (statisch, zeichnen auf das übergebene CanvasItem) – Kasten je Symbol 24×24
class Ink extends RefCounted:
	## Einheiten-Marke im 24er-Kasten (Name bleibt „figure“): schräge Klinge mit Fase oben rechts und Schlitz – KEINE Menschenform
	## mehr (Nutzer 30.11.: „diese figuren sehen niedlich aus“). visor mit Alpha 0 = dunkler Schlitz, sonst diese Farbe (Gegner rot)
	const BLADE := [Vector2(10.0, 0.0), Vector2(15.5, 0.0), Vector2(17.5, 2.5), Vector2(13.5, 24.0), Vector2(6.5, 24.0)]
	const SLIT := [Vector2(9.2, 5.0), Vector2(16.9, 5.0), Vector2(16.6, 6.8), Vector2(8.9, 6.8)]

	static func figure(ci: CanvasItem, at: Vector2, box: float, col: Color, visor := Color(0, 0, 0, 0)) -> void:
		var s := box / 24.0
		if s <= 0.01:
			return
		ci.draw_colored_polygon(_scaled(at, s, BLADE), col)
		if box < 18.0:
			return   # klein ohne Schlitz – sonst liest sich die Klinge als „i“
		var v := visor if visor.a > 0.0 else Color(0.02, 0.02, 0.06, col.a)
		ci.draw_colored_polygon(_scaled(at, s, SLIT), v)

	## Med-Kreuz in einem gefasten Quadrat um c mit Halbmesser r (Name bleibt „heart“: IMPOSSIBLE+, HANDICAP)
	static func heart(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
		var box := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		chamfer_rect(ci, box, r * 0.4, Color(col, col.a * 0.18))
		chamfer_rect(ci, box, r * 0.4, col, maxf(1.0, r * 0.14))
		var arm := r * 0.58
		var t := r * 0.17
		ci.draw_rect(Rect2(c - Vector2(t, arm), Vector2(t * 2.0, arm * 2.0)), col)
		ci.draw_rect(Rect2(c - Vector2(arm, t), Vector2(arm * 2.0, t * 2.0)), col)

	## Schloss (gesperrte Wahl) im quadratischen Kasten: eckiger Bügel, Körper mit Fase, Schlitz
	static func lock(ci: CanvasItem, at: Vector2, box: float, col: Color) -> void:
		var s := box / 24.0
		ci.draw_polyline(_scaled(at, s, [Vector2(7.3, 11.0), Vector2(7.3, 4.2), Vector2(9.2, 2.4), Vector2(14.8, 2.4),
				Vector2(16.7, 4.2), Vector2(16.7, 11.0)]), col, 2.4 * s, true)
		chamfer_rect(ci, Rect2(at + Vector2(4.0, 10.0) * s, Vector2(16.0, 12.5) * s), 3.0 * s, col)
		ci.draw_rect(Rect2(at + Vector2(11.0, 13.5) * s, Vector2(2.0, 5.5) * s), Color(0.02, 0.02, 0.06, col.a))

	## Fraktionszeichen (PlayerFaction-Schlüssel) im quadratischen Kasten: EUROCORP Winkel + Balken, CHURCH Ring + Stab, UNGUIDED offener
	## Ring + Blitz
	static func crest_symbol(ci: CanvasItem, at: Vector2, box: float, key: String, col: Color) -> void:
		var s := box / 24.0
		if key == PlayerFaction.CHURCH:
			ci.draw_arc(at + Vector2(12.0, 13.0) * s, 7.0 * s, 0.0, TAU, 32, col, 2.6 * s, true)
			ci.draw_rect(Rect2(at + Vector2(10.7, 1.0) * s, Vector2(2.6, 22.0) * s), col)
		elif key == PlayerFaction.UNGUIDED:
			ci.draw_arc(at + Vector2(12.0, 12.0) * s, 9.0 * s, deg_to_rad(8.0), deg_to_rad(340.0), 28, col, 2.6 * s, true)
			ci.draw_colored_polygon(_scaled(at, s, [Vector2(13.5, 4.0), Vector2(8.0, 13.0), Vector2(12.0, 13.0), Vector2(10.0, 20.0),
					Vector2(16.5, 10.0), Vector2(12.5, 10.0)]), col)
		else:
			ci.draw_colored_polygon(_scaled(at, s, [Vector2(2.0, 6.0), Vector2(8.0, 6.0), Vector2(12.0, 13.0), Vector2(16.0, 6.0),
					Vector2(22.0, 6.0), Vector2(12.0, 21.0)]), col)
			ci.draw_rect(Rect2(at + Vector2(7.0, 2.0) * s, Vector2(10.0, 2.4) * s), col)

	static func _scaled(at: Vector2, s: float, pts: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(at + p * s)
		return out

	## Text mittig um c (Grundlinie aus Ober-/Unterlänge), optional mit Umriss in derselben Farbe (wirkt fett)
	static func text_mid(ci: CanvasItem, font: Font, c: Vector2, text: String, fs: int, col: Color, outline := 0) -> void:
		if font == null or text == "" or fs < 1:
			return
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(c.x - tw * 0.5, c.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
		if outline > 0:
			ci.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, col)
		ci.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	## Text mit Farbversatz (Magenta links, Cyan rechts, Hauptfarbe darüber) – Doppeldruck-Glitch
	static func glitch_text(ci: CanvasItem, font: Font, c: Vector2, text: String, fs: int, col: Color, outline := 0,
			off := 1.5) -> void:
		text_mid(ci, font, c + Vector2(-off, 0.0), text, fs, Color(COL_MAGENTA, 0.6 * col.a), outline)
		text_mid(ci, font, c + Vector2(off, 0.0), text, fs, Color(COL_CYAN, 0.6 * col.a), outline)
		text_mid(ci, font, c, text, fs, col, outline)

	## Kennzeile links oben (Grundlinie aus Oberlänge)
	static func text_at(ci: CanvasItem, font: Font, top_left: Vector2, text: String, fs: int, col: Color) -> void:
		if font == null or text == "" or fs < 1:
			return
		ci.draw_string(font, top_left + Vector2(0.0, font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	## Schwacher, kleiner Schein (3 Schichten) – kein weicher Klecks mehr
	static func glow(ci: CanvasItem, c: Vector2, r: float, col: Color, alpha: float) -> void:
		for i in 3:
			ci.draw_circle(c, r * (0.7 - float(i) * 0.18), Color(col, alpha * 0.8), true, -1.0, true)

	## Feines Raster über rect (Schritt step)
	static func grid(ci: CanvasItem, rect: Rect2, step: float, col: Color) -> void:
		if step < 3.0:
			return
		var x := rect.position.x + step
		while x < rect.end.x - 0.5:
			ci.draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), col, 1.0)
			x += step
		var y := rect.position.y + step
		while y < rect.end.y - 0.5:
			ci.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), col, 1.0)
			y += step

	## Rechteck mit Fasen oben links und unten rechts (Umriss geschlossen)
	static func chamfer_pts(rect: Rect2, cut: float) -> PackedVector2Array:
		var c := clampf(cut, 0.0, minf(rect.size.x, rect.size.y) * 0.45)
		var p := rect.position
		var e := rect.end
		return PackedVector2Array([Vector2(p.x + c, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y - c), Vector2(e.x - c, e.y),
				Vector2(p.x, e.y), Vector2(p.x, p.y + c)])

	## Gefastes Rechteck: width < 0 = gefüllt, sonst Umriss
	static func chamfer_rect(ci: CanvasItem, rect: Rect2, cut: float, col: Color, width := -1.0) -> void:
		if rect.size.x < 1.0 or rect.size.y < 1.0:
			return
		var pts := chamfer_pts(rect, cut)
		if width < 0.0:
			ci.draw_colored_polygon(pts, col)
		else:
			pts.append(pts[0])
			ci.draw_polyline(pts, col, width, true)

	## Sechseck-Ecken um c: flat = Spitzen links/rechts, sonst oben/unten
	static func hex_pts(c: Vector2, r: float, flat := true) -> PackedVector2Array:
		var out := PackedVector2Array()
		var start := 0.0 if flat else PI / 6.0
		for i in 6:
			var a := start + TAU * float(i) / 6.0
			out.append(c + Vector2(cos(a), sin(a)) * r)
		return out

	## Sechseck: width < 0 = gefüllt, sonst Umriss
	static func hexagon(ci: CanvasItem, c: Vector2, r: float, col: Color, width := -1.0, flat := true) -> void:
		if r < 0.5:
			return
		var pts := hex_pts(c, r, flat)
		if width < 0.0:
			ci.draw_colored_polygon(pts, col)
		else:
			pts.append(pts[0])
			ci.draw_polyline(pts, col, width, true)

	## Eckklammern um rect (Länge l je Schenkel)
	static func brackets(ci: CanvasItem, rect: Rect2, l: float, col: Color, w := 1.0) -> void:
		var p := rect.position
		var e := rect.end
		var k := minf(l, minf(rect.size.x, rect.size.y) * 0.5)
		for corner: Vector2 in [p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]:
			var dx := k if corner.x == p.x else -k
			var dy := k if corner.y == p.y else -k
			ci.draw_line(corner, corner + Vector2(dx, 0.0), col, w)
			ci.draw_line(corner, corner + Vector2(0.0, dy), col, w)

	## Waagerechte Scanlines über rect
	static func scanlines(ci: CanvasItem, rect: Rect2, col: Color, step := 3.0) -> void:
		var y := rect.position.y + 1.0
		while y < rect.end.y:
			ci.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), col, 1.0)
			y += step

	## Strichcode aus fester Saat
	static func barcode(ci: CanvasItem, rect: Rect2, seed: int, col: Color) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var x := rect.position.x
		while x < rect.end.x - 1.0:
			var bw := float(rng.randi_range(1, 3))
			if rng.randf() < 0.65:
				ci.draw_rect(Rect2(x, rect.position.y, minf(bw, rect.end.x - x), rect.size.y), col)
			x += bw + float(rng.randi_range(1, 2))

	## Schräge Warnstreifen in rect (auf rect zugeschnitten)
	static func hazard(ci: CanvasItem, rect: Rect2, col: Color) -> void:
		var s := rect.size.y
		if s < 1.0 or rect.size.x < 1.0:
			return
		var clip := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
				Vector2(rect.position.x, rect.end.y)])
		var x := rect.position.x - s
		var top := rect.position.y
		var bottom := rect.end.y
		while x < rect.end.x:
			var band := PackedVector2Array([Vector2(x, bottom), Vector2(x + s, top), Vector2(x + s * 1.9, top), Vector2(x + s * 0.9, bottom)])
			for poly: PackedVector2Array in Geometry2D.intersect_polygons(band, clip):
				if poly.size() >= 3:
					ci.draw_colored_polygon(poly, col)
			x += s * 1.8


## Kartenskizze: Grund mit Raster, gefastes Spielfeld, Blöcke aus seed (vierfach gespiegelt), Mittel-Sechseck mit Fadenkreuz, Wege
## Basis → Mitte, Basen als Sechsecke mit Zielklammern in Teamfarbe, Buchstabe und label darunter
class MapSketch extends Control:
	## [{"pos": Vector2(0..1), "letter": "A", "color": Color, "label": "P1 · P3"}] – pos relativ zum Spielfeld; fehlt pos, gilt
	## default_positions(bases.size()), fehlt color, die Teamfarbe nach Reihenfolge
	var bases: Array = []:
		set(v):
			bases = v
			queue_redraw()
	var seed := 0:
		set(v):
			seed = v
			queue_redraw()
	## Hauptmenü/Kartenwahl: ohne label, dünne Linien, ohne Zierwerk
	var compact := false:
		set(v):
			compact = v
			queue_redraw()
	## gedämpft (gesperrt/nicht gewählt): alles außer dem Grund auf 45 %
	var dim := false:
		set(v):
			dim = v
			queue_redraw()
	## ONSLAUGHT (2026-11-24): Wellenmodus-Karte statt Basen – {"rally": [x, z], "gates": [[x, z] …], "crates": [[x, z] …],
	## "label": "P1 · P2"} in Welt-x/z (net_maps "ons"; Norden = oben). {} = Basen wie bisher
	var ons: Dictionary = {}:
		set(v):
			ons = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(96, 56)

	## Standardlage der Basen je Basenzahl (0..1 im Spielfeld): 2 links/rechts, 3 NW/NE/S, 4 Ecken (A oben links, B unten rechts,
	## C oben rechts, D unten links – Gegner diagonal)
	static func default_positions(sides: int) -> Array:
		match sides:
			1:
				return [Vector2(0.5, 0.5)]
			3:
				return [Vector2(0.16, 0.2), Vector2(0.84, 0.2), Vector2(0.5, 0.84)]
			4:
				return [Vector2(0.12, 0.18), Vector2(0.88, 0.82), Vector2(0.88, 0.18), Vector2(0.12, 0.82)]
		return [Vector2(0.08, 0.5), Vector2(0.92, 0.5)]

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 8.0:
			return
		var k := 0.45 if dim else 1.0
		var thin := 0.7 if compact else 1.0
		var short := minf(w, h)
		var font := get_theme_default_font()
		# Grund + Raster
		draw_rect(Rect2(Vector2.ZERO, size), COL_DEEP)
		Ink.grid(self, Rect2(Vector2.ZERO, size), maxf(6.0, short / (8.0 if compact else 10.0)), Color(COL_GRID, 0.06 * k))
		var label_fs := clampi(int(short * 0.055), 9, 14)
		var ring_r := clampf(short * (0.075 if compact else 0.068), 5.0, 26.0)
		# Spielfeld: Platz für Basen und (nicht kompakt) die Beschriftung darunter
		var pad_x := maxf(w * 0.045, 3.0)
		var pad_top := maxf(h * 0.08, 3.0)
		var pad_bottom := pad_top + (0.0 if compact else float(label_fs) * 0.6)
		var field := Rect2(pad_x, pad_top, w - pad_x * 2.0, h - pad_top - pad_bottom)
		if field.size.x < 4.0 or field.size.y < 4.0:
			return
		var cut := clampf(short * 0.07, 3.0, 16.0)
		Ink.chamfer_rect(self, field, cut, Color(0.0, 0.55, 0.6, 0.06 * k))
		Ink.chamfer_rect(self, field, cut, Color(COL_GRID, 0.55 * k), thin)
		if not compact:
			_draw_hud(field, k)
		if not ons.is_empty():
			_draw_ons(field, ring_r, k, thin, font, label_fs)   # ONSLAUGHT (2026-11-24)
			return
		# Basen (Mittelpunkte in Pixeln) zuerst – Blöcke halten Abstand zu ihnen
		var spots: Array = []
		var defaults := default_positions(bases.size())
		for i in bases.size():
			var b: Dictionary = bases[i] if bases[i] is Dictionary else {}
			var pos: Variant = b.get("pos")
			var rel: Vector2 = pos if pos is Vector2 else (defaults[i] if i < defaults.size() else Vector2(0.5, 0.5))
			var p := field.position + Vector2(clampf(rel.x, 0.0, 1.0), clampf(rel.y, 0.0, 1.0)) * field.size
			p.x = clampf(p.x, ring_r + 2.0, w - ring_r - 2.0)
			p.y = clampf(p.y, ring_r + 2.0, h - ring_r - 2.0 - (0.0 if compact else float(label_fs)))
			spots.append(p)
		var mid := field.get_center()
		var hub := minf(field.size.x, field.size.y) * 0.17
		_draw_blocks(field, spots, mid, hub, ring_r, k, thin)
		# Mitte: Sechseck mit Fadenkreuz, Wege
		Ink.hexagon(self, mid, hub, Color(COL_GRID, 0.05 * k))
		Ink.hexagon(self, mid, hub, Color(COL_GRID, 0.7 * k), thin)
		Ink.hexagon(self, mid, hub * 0.5, Color(COL_GRID, 0.4 * k), thin * 0.8, false)
		var tick := hub * 0.28
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(mid + d * (hub * 0.5 + 1.0), mid + d * (hub * 0.5 + tick), Color(COL_GRID, 0.6 * k), thin)
		draw_rect(Rect2(mid - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), Color(COL_CYAN, 0.8 * k))
		for p: Vector2 in spots:
			var dir := (mid - p)
			if dir.length() > hub + ring_r + 4.0:
				var stop := mid - dir.normalized() * hub
				draw_dashed_line(p + dir.normalized() * (ring_r + 2.0), stop, Color(COL_GRID, 0.35 * k), thin, 4.0 if not compact else 3.0)
		# Basen
		for i in spots.size():
			var b: Dictionary = bases[i] if bases[i] is Dictionary else {}
			var col_v: Variant = b.get("color")
			var col: Color = col_v if col_v is Color else TEAM_COLORS[i % TEAM_COLORS.size()]
			var p: Vector2 = spots[i]
			_base(p, ring_r, col, k)
			var letter := str(b.get("letter", ""))
			if letter != "":
				Ink.text_mid(self, font, p, letter, maxi(6, int(ring_r * 1.2)), Color(col, k), 1 if ring_r >= 9.0 else 0)
			var label := str(b.get("label", ""))
			if not compact and label != "":
				var ly := p.y + ring_r + 3.0 + float(label_fs) * 0.55
				Ink.text_mid(self, font, Vector2(p.x, ly), label, label_fs, Color(col.lerp(Color.WHITE, 0.6), 0.95 * k))

	## Eine Basis: kleiner Schein, Sechseck (dunkel gefüllt, Teamfarbe), Zielklammern außen
	func _base(p: Vector2, ring_r: float, col: Color, k: float) -> void:
		Ink.glow(self, p, ring_r * 2.4, col, 0.07 * k)
		Ink.hexagon(self, p, ring_r, Color(COL_HOLE, k))
		Ink.hexagon(self, p, ring_r, Color(col, k), maxf(1.2, ring_r * (0.15 if compact else 0.18)))
		var o := ring_r * 1.5
		Ink.brackets(self, Rect2(p - Vector2(o, o), Vector2(o, o) * 2.0), ring_r * 0.45, Color(col, 0.7 * k), 1.0)

	## Zierwerk (nicht kompakt): Messstriche an der Oberkante, Fadenkreuz-Marken in den Ecken, Eckklammern ums Ganze
	func _draw_hud(field: Rect2, k: float) -> void:
		var dim_line := Color(COL_GRID, 0.35 * k)
		var n := 24
		for i in n + 1:
			var x := field.position.x + field.size.x * float(i) / float(n)
			var l := 4.0 if i % 6 == 0 else 2.0
			draw_line(Vector2(x, field.position.y - l - 1.0), Vector2(x, field.position.y - 1.0), dim_line, 1.0)
		var m := 4.0
		for c: Vector2 in [Vector2(size.x * 0.04, size.y * 0.92), Vector2(size.x * 0.96, size.y * 0.92)]:
			draw_line(c - Vector2(m, 0.0), c + Vector2(m, 0.0), dim_line, 1.0)
			draw_line(c - Vector2(0.0, m), c + Vector2(0.0, m), dim_line, 1.0)
		Ink.brackets(self, Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), minf(size.x, size.y) * 0.08, Color(COL_CYAN, 0.6 * k), 1.5)

	## Blöcke und Deckungsstücke aus seed: je Viertel 4 Kandidaten, an beiden Achsen gespiegelt; nichts in Basennähe oder in der Mitte
	func _draw_blocks(field: Rect2, spots: Array, mid: Vector2, hub: float, ring_r: float, k: float, thin: float) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed if seed != 0 else 0x5EED
		var fw := field.size.x
		var fh := field.size.y
		var fill := Color(COL_GRID, 0.06 * k)
		var edge := Color(COL_GRID, 0.55 * k)
		var cover := Color(COL_GRID, 0.4 * k)
		for n in 6:
			var big := n < 4
			var bw := rng.randf_range(0.08, 0.14) * fw if big else rng.randf_range(0.015, 0.025) * fw
			var bh := rng.randf_range(0.10, 0.17) * fh if big else rng.randf_range(0.05, 0.09) * fh
			var x := rng.randf_range(0.10, 0.44) * fw
			var y := rng.randf_range(0.06, 0.40) * fh
			for q in 4:
				var qx := x if q % 2 == 0 else fw - x - bw
				var qy := y if q < 2 else fh - y - bh
				var r := Rect2(field.position + Vector2(qx, qy), Vector2(bw, bh))
				if not field.grow(-2.0).encloses(r) or _hits(r, mid, hub * 1.15):
					continue
				var open_spot := true
				for p: Vector2 in spots:
					if _hits(r, p, ring_r * 2.3):
						open_spot = false
						break
				if not open_spot:
					continue
				if big:
					draw_rect(r, fill)
					draw_rect(r, edge, false, thin)
				else:
					draw_rect(r, cover)

	## ONSLAUGHT (2026-11-24), Vertrag 8: Wellenmodus-Karte – alle Punkte (Welt-x/z) maßstabstreu ins Spielfeld (Mitte ihrer Hülle = Mitte
	## des Felds), Blöcke wie sonst mit Abstand zu den Punkten, Tore als rotes Warndreieck mit Pfeil zum Sammelpunkt (gestrichelter Weg),
	## Kistenpunkte als goldene gefaste Quadrate, Sammelpunkt als Cyan-Sechseck und (nicht kompakt) ons.label darunter
	func _draw_ons(field: Rect2, ring_r: float, k: float, thin: float, font: Font, label_fs: int) -> void:
		var rally_w := _ons_xz(ons.get("rally"))
		var gates := _ons_list(ons.get("gates"))
		var crates := _ons_list(ons.get("crates"))
		var lo := rally_w
		var hi := rally_w
		for p: Vector2 in gates + crates:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var inner := field.grow(-maxf(ring_r * 1.4, 3.0))
		if inner.size.x < 4.0 or inner.size.y < 4.0:
			inner = field
		var px_per_m := minf(inner.size.x / maxf(hi.x - lo.x, 1.0), inner.size.y / maxf(hi.y - lo.y, 1.0))
		var mid := field.get_center()
		var center := (lo + hi) * 0.5
		var rally := _ons_px(rally_w, mid, center, px_per_m)
		var gate_px: Array = []
		for p: Vector2 in gates:
			gate_px.append(_ons_px(p, mid, center, px_per_m))
		var crate_px: Array = []
		for p: Vector2 in crates:
			crate_px.append(_ons_px(p, mid, center, px_per_m))
		_draw_blocks(field, gate_px + crate_px + [rally], rally, ring_r * 2.0, ring_r, k, thin)
		var line_w := maxf(1.2, ring_r * (0.16 if compact else 0.2))
		var gate_col := Color(COL_GATE, k)
		for g: Vector2 in gate_px:
			var dir := rally - g
			var dist := dir.length()
			if dist < 1.0:
				continue
			dir /= dist
			draw_dashed_line(g + dir * ring_r * 0.7, rally - dir * ring_r * 1.3, Color(COL_GATE, 0.22 * k), thin, 3.0 if compact else 4.0)
			Ink.glow(self, g, ring_r * 1.6, COL_GATE, 0.06 * k)
			var tr := ring_r * 0.62
			var tri := PackedVector2Array([g + Vector2(0.0, -tr), g + Vector2(tr * 0.95, tr * 0.6), g + Vector2(-tr * 0.95, tr * 0.6),
					g + Vector2(0.0, -tr)])
			draw_colored_polygon(tri.slice(0, 3), Color(COL_HOLE, k))
			draw_polyline(tri, gate_col, line_w, true)
			var side := Vector2(-dir.y, dir.x)
			var tip := g + dir * minf(dist * 0.4, ring_r * 2.4)
			draw_line(g + dir * ring_r * 0.7, tip - dir * ring_r * 0.35, gate_col, line_w, true)
			var head := ring_r * 0.6
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * head + side * head * 0.6, tip - dir * head - side * head * 0.6]),
					gate_col)
		var crate_col := Color(COL_CRATE, k)
		for c: Vector2 in crate_px:
			Ink.glow(self, c, ring_r * 1.5, COL_CRATE, 0.07 * k)
			var half := ring_r * 0.42
			var box := Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0)
			Ink.chamfer_rect(self, box, half * 0.5, Color(COL_HOLE, k))
			Ink.chamfer_rect(self, box, half * 0.5, crate_col, maxf(1.0, ring_r * 0.14))
			Ink.chamfer_rect(self, box.grow(-half * 0.5), half * 0.25, Color(COL_CRATE, 0.8 * k))
		_base(rally, ring_r, COL_CYAN, k)
		Ink.hexagon(self, rally, ring_r * 0.32, Color(COL_CYAN, k), -1.0, false)
		var label := str(ons.get("label", ""))
		if not compact and label != "":
			var ly := rally.y + ring_r + 3.0 + float(label_fs) * 0.55
			Ink.text_mid(self, font, Vector2(rally.x, ly), label, label_fs, Color(COL_CYAN.lerp(Color.WHITE, 0.6), 0.95 * k))

	## ONSLAUGHT (2026-11-24): Welt-x/z → Pixel des Spielfelds
	static func _ons_px(p: Vector2, mid: Vector2, center: Vector2, px_per_m: float) -> Vector2:
		return mid + (p - center) * px_per_m

	## ONSLAUGHT (2026-11-24): ein Punkt [x, z] als Vector2 (sonst 0|0)
	static func _ons_xz(v: Variant) -> Vector2:
		if v is Array and (v as Array).size() >= 2 and typeof((v as Array)[0]) in [TYPE_INT, TYPE_FLOAT] \
				and typeof((v as Array)[1]) in [TYPE_INT, TYPE_FLOAT]:
			return Vector2(float((v as Array)[0]), float((v as Array)[1]))
		return Vector2.ZERO

	## ONSLAUGHT (2026-11-24): Liste [[x, z] …] als Vector2 (Kaputtes fällt weg)
	static func _ons_list(v: Variant) -> Array:
		var out: Array = []
		if not (v is Array):
			return out
		for p: Variant in (v as Array):
			if p is Array and (p as Array).size() >= 2:
				out.append(_ons_xz(p))
		return out

	## Schneidet der Kreis (c, radius) das Rechteck?
	static func _hits(r: Rect2, c: Vector2, radius: float) -> bool:
		var near := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
		return near.distance_to(c) < radius


## Vier Stufenbalken (EASY … IMPOSSIBLE), scharf schräg, gefüllt = color mit heller Oberkante, leer = dunkle Kontur, filled 0..4;
## plus = Med-Kreuz rechts (IMPOSSIBLE+)
class LevelBars extends Control:
	var filled := 1:
		set(v):
			filled = v
			queue_redraw()
	var plus := false:
		set(v):
			plus = v
			queue_redraw()
	var color := Color(0.0, 0.988, 0.988):
		set(v):
			color = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(64, 16)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 8.0 or h < 4.0:
			return
		var heart := h * 0.95 if plus else 0.0
		var room := w - (heart + h * 0.2 if plus else 0.0)
		var bh := h * 0.7
		var top := (h - bh) * 0.5
		var lean := bh * 0.6
		var gap := maxf(2.0, room * 0.05)
		var bw := (room - lean - gap * 3.0) / 4.0
		if bw < 1.0:
			return
		var on := clampi(filled, 0, 4)
		for i in 4:
			var x := float(i) * (bw + gap)
			var pts := PackedVector2Array([Vector2(x + lean, top), Vector2(x + lean + bw, top), Vector2(x + bw, top + bh),
					Vector2(x, top + bh), Vector2(x + lean, top)])
			if i < on:
				draw_colored_polygon(pts.slice(0, 4), color)
				draw_line(pts[0], pts[1], color.lerp(Color.WHITE, 0.6), 1.0)
			else:
				draw_colored_polygon(pts.slice(0, 4), Color(0.02, 0.03, 0.08, 0.7))
				draw_polyline(pts, Color(COL_GRID, 0.3), 1.0, true)
		if plus:
			Ink.heart(self, Vector2(w - heart * 0.5, h * 0.5), heart * 0.44, COL_HEART)


## count Agenten-Silhouetten (0..8) in color nebeneinander, Höhe = Höhe des Controls (Vorlage: 10 px)
class AgentPips extends Control:
	var count := 4:
		set(v):
			count = v
			update_minimum_size()
			queue_redraw()
	var color := Color.WHITE:
		set(v):
			color = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 10)

	func _get_minimum_size() -> Vector2:
		return Vector2(float(clampi(count, 0, 8)) * 8.0, 10.0)

	func _draw() -> void:
		var n := clampi(count, 0, 8)
		var box := size.y
		if n == 0 or box < 3.0:
			return
		var step := minf(box * 0.8, size.x / float(n))
		for i in n:
			Ink.figure(self, Vector2(float(i) * step - box * 0.14, 0.0), box, color)


## Wappen je PlayerFaction-Schlüssel: dunkles Sechseck mit Cyan-Kontur und heller Fasenkante, darin das Fraktionszeichen
class Crest extends Control:
	var faction := "eurocorp":
		set(v):
			faction = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(20, 20)

	func _draw() -> void:
		var d := minf(size.x, size.y)
		if d < 6.0:
			return
		var o := (size - Vector2(d, d)) * 0.5
		var hexa := PackedVector2Array([o + Vector2(0.25, 0.0) * d, o + Vector2(0.75, 0.0) * d, o + Vector2(1.0, 0.5) * d,
				o + Vector2(0.75, 1.0) * d, o + Vector2(0.25, 1.0) * d, o + Vector2(0.0, 0.5) * d])
		draw_colored_polygon(hexa, Color(0.02, 0.03, 0.08, 0.9))
		var ring := hexa.duplicate()
		ring.append(hexa[0])
		draw_polyline(ring, Color(COL_CYAN, 0.5), 1.0, true)
		draw_line(hexa[0], hexa[1], Color(COL_CYAN, 0.95), 1.5)
		var key := PlayerFaction.sanitize(faction)
		var inner := d * 0.6
		Ink.crest_symbol(self, o + Vector2(d - inner, d - inner) * 0.5, inner, key, PlayerFaction.color(key))


## Silhouetten-Gruppen der Aufstellung „1v1“, „2v2“, „1v3“, „ffa“ in Teamfarben (Kasten 64×24), bei VS ein schräger Trennstrich;
## locked = 35 % + Schloss oben rechts
class PresetIcon extends Control:
	## je Taste [x im 64er-Kasten, Team-Index]
	const LAYOUTS := {"1v1": [[12, 0], [38, 1]], "2v2": [[2, 0], [15, 0], [35, 1], [48, 1]],
			"1v3": [[4, 0], [24, 1], [36, 1], [48, 1]], "ffa": [[6, 0], [20, 1], [34, 2], [48, 3]]}
	var key := "1v1":
		set(v):
			key = v
			queue_redraw()
	var locked := false:
		set(v):
			locked = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(64, 28)

	func _draw() -> void:
		var s := minf(size.x / 64.0, size.y / 24.0)
		if s <= 0.05:
			return
		var o := (size - Vector2(64.0, 24.0) * s) * 0.5
		var a := 0.35 if locked else 1.0
		var fig := 12.0 if key == "ffa" else 14.0
		var list: Array = LAYOUTS.get(key, LAYOUTS["1v1"])
		var last_a := -1.0
		var first_b := 999.0
		for e: Variant in list:
			var row: Array = e
			var team := int(row[1])
			var col: Color = TEAM_COLORS[team % TEAM_COLORS.size()]
			Ink.figure(self, o + Vector2(float(row[0]), 5.0) * s, fig * s, Color(col, a))
			if team == 0:
				last_a = maxf(last_a, float(row[0]) + fig)
			elif team == 1:
				first_b = minf(first_b, float(row[0]))
		if key != "ffa" and last_a > 0.0 and first_b < 999.0:
			var x := (last_a + first_b) * 0.5
			draw_line(o + Vector2(x + 2.0, 4.0) * s, o + Vector2(x - 2.0, 20.0) * s, Color(COL_MAGENTA, 0.8 * a), maxf(1.0, s))
		if locked:
			Ink.lock(self, o + Vector2(53.0, -1.0) * s, 11.0 * s, Color(COL_PALE, 0.85))


## Kachelbilder des Hauptmenüs: „vs_pc“ (Agent gegen drei markierte Ziele), „multiplayer“ (zwei Knoten im Datennetz, UPLINK),
## „campaign“ (zwei Schilde an harter Diagonale, Fortschrittsband = progress 0..1), „free“ (Regennacht-Skyline, Holo-Ring in
## faction-Farbe). Gemeinsamer Überzug: Scanlines, Eckklammern, Kennzeile + Strichcode oben links
class TilePicture extends Control:
	## Häuser der Skyline (x, Breite, Höhe – Anteile des Bildes)
	const TOWERS := [[0.02, 0.10, 0.30], [0.13, 0.07, 0.52], [0.21, 0.11, 0.40], [0.33, 0.06, 0.66], [0.40, 0.12, 0.34],
			[0.53, 0.08, 0.58], [0.62, 0.10, 0.44], [0.73, 0.07, 0.74], [0.81, 0.11, 0.38], [0.93, 0.06, 0.50]]
	const CODES := {"vs_pc": "SEC-01 // SKIRMISH", "multiplayer": "NET-02 // LINK", "campaign": "OPS-03 // STORY",
			"free": "ZONE-04 // OPEN"}
	var kind := "vs_pc":
		set(v):
			kind = v
			queue_redraw()
	var progress := 0.0:
		set(v):
			progress = v
			queue_redraw()
	var faction := "eurocorp":
		set(v):
			faction = v
			queue_redraw()
	## ONSLAUGHT (2026-11-24): unten freizuhaltender Streifen in Pixeln (Chip PLAY ONSLAUGHT auf VS PC) – das Bild rückt darüber
	var foot := 0.0:
		set(v):
			foot = maxf(v, 0.0)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(120, 80)

	func _draw() -> void:
		var w := size.x
		var h := size.y - foot   # ONSLAUGHT (2026-11-24): das Motiv steht über dem freien Streifen (Grund und Rand bleiben ganz)
		if w < 16.0 or h < 16.0:
			return
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.018, 0.055))
		match kind:
			"multiplayer":
				_multiplayer(w, h, font)
			"campaign":
				_campaign(w, h, font)
			"free":
				_free(w, h)
			_:
				_vs_pc(w, h, font)
		# Überzug
		var all := Rect2(Vector2.ZERO, size)
		Ink.scanlines(self, all, Color(0.0, 0.0, 0.0, 0.22), 3.0)
		draw_rect(all, Color(COL_GRID, 0.14), false, 1.0)
		Ink.brackets(self, all.grow(-1.0), minf(w, size.y) * 0.1, Color(COL_CYAN, 0.85), 2.0)
		var fs := clampi(int(minf(w, h) * 0.065), 7, 10)
		Ink.text_at(self, font, Vector2(7.0, 6.0), str(CODES.get(kind, "")), fs, Color(COL_GRID, 0.65))
		Ink.barcode(self, Rect2(7.0, 8.0 + float(fs) * 1.2, minf(w * 0.18, 48.0), 3.0), kind.hash(), Color(COL_GRID, 0.4))

	## Zielfernrohr-Ansicht: Bodenraster in Fluchtperspektive, drei Ziel-Sechsecke (HOSTILE + Entfernung), Fadenkreuz mit Klammern auf
	## dem markierten Ziel (LOCK), Laservisier von unten links, eigener Trupp als vier Cyan-Klingen unten links. Keine Menschenformen.
	func _vs_pc(w: float, h: float, font: Font) -> void:
		var vp := Vector2(w * 0.5, h * 0.36)
		var floor_line := Color(COL_GRID, 0.1)
		for i in 13:
			var x := w * (-0.3 + 1.6 * float(i) / 12.0)
			draw_line(vp, Vector2(x, h), floor_line, 1.0)
		var y := vp.y
		var gap := h * 0.02
		while y < h:
			draw_line(Vector2(0.0, y), Vector2(w, y), floor_line, 1.0)
			gap *= 1.45
			y += gap
		draw_line(Vector2(0.0, vp.y), Vector2(w, vp.y), Color(COL_GRID, 0.35), 1.0)
		var fs := clampi(int(h * 0.07), 7, 10)
		var red := Color(1.0, 0.16, 0.26)
		var targets := [[Vector2(w * 0.22, h * 0.52), 0.7, "28M"], [Vector2(w * 0.6, h * 0.47), 0.55, "52M"], [Vector2(w * 0.84, h * 0.6), 0.85, "19M"]]
		var lock: Vector2 = targets[1][0]
		for i in targets.size():
			var tg: Array = targets[i]
			var c: Vector2 = tg[0]
			var r := h * 0.07 * float(tg[1])
			var col := red if i == 1 else Color(TEAM_COLORS[1], 0.9)
			Ink.glow(self, c, r * 3.0, col, 0.06)
			Ink.hexagon(self, c, r, Color(col, 0.25), -1.0, false)
			Ink.hexagon(self, c, r, col, 1.5, false)
			draw_rect(Rect2(c - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), col.lerp(Color.WHITE, 0.5))
			var right_side := c.x < w * 0.75
			var lab := c + Vector2((r + 4.0) if right_side else -(r + 4.0 + float(fs) * 2.0), -r - float(fs) * 0.6)
			Ink.text_at(self, font, lab, str(tg[2]), fs, Color(col.lerp(Color.WHITE, 0.3), 0.9))
		# Fadenkreuz quer durchs Bild, Lücke um das Ziel, Messstriche
		var cross := Color(COL_CYAN, 0.55)
		var hole := h * 0.13
		draw_line(Vector2(0.0, lock.y), Vector2(lock.x - hole, lock.y), cross, 1.0)
		draw_line(Vector2(lock.x + hole, lock.y), Vector2(w, lock.y), cross, 1.0)
		draw_line(Vector2(lock.x, 0.0), Vector2(lock.x, lock.y - hole), cross, 1.0)
		draw_line(Vector2(lock.x, lock.y + hole), Vector2(lock.x, h), cross, 1.0)
		for j in range(1, 9):
			var d := hole + float(j) * h * 0.05
			var l := 4.0 if j % 2 == 0 else 2.0
			for sgn: float in [-1.0, 1.0]:
				draw_line(Vector2(lock.x + sgn * d, lock.y - l), Vector2(lock.x + sgn * d, lock.y + l), cross, 1.0)
				draw_line(Vector2(lock.x - l, lock.y + sgn * d), Vector2(lock.x + l, lock.y + sgn * d), cross, 1.0)
		var box := Rect2(lock - Vector2(hole, hole) * 0.8, Vector2(hole, hole) * 1.6)
		Ink.brackets(self, box, hole * 0.4, Color(red, 0.95), 2.0)
		Ink.glitch_text(self, font, Vector2(box.position.x + box.size.x * 0.5, box.end.y + float(fs) * 0.9), "LOCK", fs + 1, red, 0, 1.0)
		# Laservisier von unten links
		var from := Vector2(w * 0.08, h * 0.98)
		draw_line(from, lock, Color(red, 0.15), 3.0)
		draw_line(from, lock, Color(red, 0.8), 1.0)
		# Eigener Trupp: vier Klingen unten links
		var bh := h * 0.16
		var sq := Rect2(w * 0.04, h * 0.95 - bh - 4.0, bh * 2.6 + 8.0, bh + 8.0)
		draw_rect(sq, Color(0.015, 0.018, 0.055, 0.85))
		Ink.brackets(self, sq, bh * 0.25, Color(COL_CYAN, 0.8), 1.0)
		for i in 4:
			Ink.figure(self, sq.position + Vector2(4.0 + float(i) * bh * 0.62, 4.0), bh, TEAM_COLORS[0])
		Ink.text_at(self, font, sq.position + Vector2(0.0, -float(fs) * 1.3), "SQUAD 4/4", fs, Color(COL_CYAN, 0.85))
		Ink.glitch_text(self, font, Vector2(w * 0.3, h * 0.2), "3 HOSTILES", maxi(8, int(h * 0.09)), Color(1.0, 0.85, 0.85), 0, 1.5)

	## Zwei Spieler-Knoten (Sechseck mit Hex-ID), dazwischen ein Datennetz mit Paketstrichen, Signalbalken, „UPLINK“
	func _multiplayer(w: float, h: float, font: Font) -> void:
		Ink.grid(self, Rect2(Vector2.ZERO, Vector2(w, h)), h / 6.0, Color(COL_GRID, 0.04))
		var hr := minf(h * 0.27, w * 0.16)
		var left := Vector2(w * 0.18, h * 0.52)
		var right := Vector2(w * 0.82, h * 0.52)
		var nodes: Array = [left, Vector2(w * 0.38, h * 0.3), Vector2(w * 0.5, h * 0.58), Vector2(w * 0.63, h * 0.32),
				Vector2(w * 0.42, h * 0.8), Vector2(w * 0.6, h * 0.76), right]
		var edges := [[0, 1], [0, 4], [1, 2], [1, 3], [2, 3], [4, 2], [2, 5], [3, 6], [5, 6], [4, 5]]
		var line := Color(COL_GRID, 0.35)
		for e: Array in edges:
			var p: Vector2 = nodes[int(e[0])]
			var q: Vector2 = nodes[int(e[1])]
			draw_line(p, q, line, 1.0)
		# Pakete: kurze helle Striche auf festen Stellen der Kanten
		var packets := [[0, 0.55, COL_CYAN], [2, 0.4, COL_MAGENTA], [7, 0.5, COL_CYAN], [6, 0.65, COL_MAGENTA], [3, 0.3, COL_GREEN]]
		for pk: Array in packets:
			var e: Array = edges[int(pk[0])]
			var p: Vector2 = nodes[int(e[0])]
			var q: Vector2 = nodes[int(e[1])]
			var t := float(pk[1])
			var d := (q - p).normalized() * minf(w, h) * 0.05
			var c := p.lerp(q, t)
			var pc: Color = pk[2]
			draw_line(c - d, c + d, pc, 2.0)
		for i in range(1, nodes.size() - 1):
			var n: Vector2 = nodes[i]
			draw_rect(Rect2(n - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), Color(0.015, 0.018, 0.055))
			draw_rect(Rect2(n - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), Color(COL_GRID, 0.9), false, 1.0)
		var cols := [TEAM_COLORS[0], COL_GREEN]
		for i in 2:
			var c: Vector2 = [left, right][i]
			var col: Color = cols[i]
			Ink.glow(self, c, hr * 1.5, col, 0.05)
			Ink.hexagon(self, c, hr, Color(0.015, 0.03, 0.07))
			Ink.hexagon(self, c, hr, col, 1.5, false)
			Ink.hexagon(self, c, hr * 1.16, Color(col, 0.3), 1.0, false)
			var id := "3F9A" if i == 0 else "C07E"   # Hex-IDs statt Namen (Weltregel)
			Ink.glitch_text(self, font, c - Vector2(0.0, hr * 0.12), id, maxi(8, int(hr * 0.42)), col, 0, 1.2)
			Ink.text_mid(self, font, c + Vector2(0.0, hr * 0.38), "P%d" % (i + 1), maxi(7, int(hr * 0.22)), Color(col, 0.7))
		# Signalbalken unten Mitte
		var base := Vector2(w * 0.5 - 12.0, h * 0.95)
		for i in 4:
			var bh := 3.0 + float(i) * 2.5
			draw_rect(Rect2(base + Vector2(float(i) * 6.0, -bh), Vector2(4.0, bh)), Color(COL_CYAN, 0.9 if i < 3 else 0.25))
		Ink.glitch_text(self, font, Vector2(w * 0.5, h * 0.13), "UPLINK", maxi(7, int(h * 0.09)), Color(COL_GRID, 0.95), 0, 1.0)

	## Zwei Seiten an harter, glühender Diagonale: EUROCORP (Petrol, Sechseck-Schild) links, CHURCH (Blut-Bernstein, Chevron-Schild)
	## rechts, unten das Fortschrittsband mit Messstrichen
	func _campaign(w: float, h: float, _font: Font) -> void:
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w * 0.62, 0.0), Vector2(w * 0.38, h), Vector2(0.0, h)]),
				Color(0.01, 0.13, 0.16))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.62, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(w * 0.38, h)]),
				Color(0.17, 0.05, 0.03))
		Ink.grid(self, Rect2(Vector2.ZERO, Vector2(w, h)), h / 7.0, Color(COL_GRID, 0.035))
		var cut_a := Vector2(w * 0.62, 0.0)
		var cut_b := Vector2(w * 0.38, h)
		draw_line(cut_a, cut_b, Color(1.0, 0.85, 0.6, 0.12), 6.0)
		draw_line(cut_a, cut_b, Color(1.0, 0.9, 0.75, 0.85), 1.2)
		var eu := PlayerFaction.color(PlayerFaction.EUROCORP)
		var ch := PlayerFaction.color(PlayerFaction.CHURCH)
		# EUROCORP: Sechseck-Schild
		var c1 := Vector2(w * 0.2, h * 0.4)
		var r1 := h * 0.23
		Ink.glow(self, c1, r1 * 1.6, eu, 0.05)
		Ink.hexagon(self, c1, r1, Color(0.01, 0.06, 0.09), -1.0, false)
		Ink.hexagon(self, c1, r1, eu, 2.0, false)
		Ink.hexagon(self, c1, r1 * 1.18, Color(eu, 0.3), 1.0, false)
		Ink.crest_symbol(self, c1 - Vector2(r1, r1) * 0.55, r1 * 1.1, PlayerFaction.EUROCORP, eu.lerp(Color.WHITE, 0.3))
		# CHURCH: Chevron-Schild (oben gerade, unten Spitze)
		var c2 := Vector2(w * 0.72, h * 0.5)
		var r2 := h * 0.22
		var shield := PackedVector2Array([c2 + Vector2(-r2, -r2 * 0.95), c2 + Vector2(r2, -r2 * 0.95), c2 + Vector2(r2, r2 * 0.3),
				c2 + Vector2(0.0, r2 * 1.1), c2 + Vector2(-r2, r2 * 0.3)])
		Ink.glow(self, c2, r2 * 1.6, ch, 0.05)
		draw_colored_polygon(shield, Color(0.09, 0.03, 0.01))
		var outline := shield.duplicate()
		outline.append(shield[0])
		draw_polyline(outline, ch, 2.0, true)
		Ink.crest_symbol(self, c2 - Vector2(r2, r2) * 0.6, r2 * 1.2, PlayerFaction.CHURCH, ch.lerp(Color.WHITE, 0.2))
		# Fortschritt: Band aus Feldern, gefüllt bis progress, Messstriche je 5 Felder
		var band := Rect2(w * 0.04, h * 0.87, w * 0.92, maxf(3.0, h * 0.05))
		var cells := 20
		var cw := band.size.x / float(cells)
		var done := clampf(progress, 0.0, 1.0) * float(cells)
		for i in cells:
			var r := Rect2(band.position + Vector2(float(i) * cw + 0.5, 0.0), Vector2(maxf(1.0, cw - 1.5), band.size.y))
			if float(i) + 0.5 <= done:
				draw_rect(r, COL_CYAN)
			else:
				draw_rect(r, Color(COL_GRID, 0.1))
				draw_rect(r, Color(COL_GRID, 0.25), false, 1.0)
			if i % 5 == 0:
				draw_line(r.position - Vector2(0.0, 2.0), r.position - Vector2(0.0, 5.0), Color(COL_GRID, 0.5), 1.0)

	## Regennacht-Skyline: Dachaufbauten, Antennen mit Warnlicht, Neon-Schilder, Fensterreihen, Holo-Ring in Fraktionsfarbe mit
	## Projektorstrahl, Flugwagen-Lichtspur, schräger Regen
	func _free(w: float, h: float) -> void:
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0.0), Vector2(w, h), Vector2(0.0, h)]),
				PackedColorArray([Color(0.015, 0.018, 0.06), Color(0.015, 0.018, 0.06), Color(0.16, 0.03, 0.17), Color(0.16, 0.03, 0.17)]))
		# Holo-Ring über dem Turm bei x 0,33 (Fraktionsfarbe)
		var fac := PlayerFaction.color(PlayerFaction.sanitize(faction)).lerp(Color.WHITE, 0.2)
		var ring := Vector2(w * 0.36, h * 0.2)
		var rr := h * 0.1
		var tower_top := Vector2(w * 0.36, h * (1.0 - 0.66))
		draw_colored_polygon(PackedVector2Array([ring + Vector2(-rr * 0.9, rr * 0.5), ring + Vector2(rr * 0.9, rr * 0.5),
				tower_top + Vector2(2.0, 0.0), tower_top - Vector2(2.0, 0.0)]), Color(fac, 0.1))
		Ink.glow(self, ring, rr * 2.0, fac, 0.05)
		Ink.hexagon(self, ring, rr, Color(fac, 0.9), 1.5)
		Ink.hexagon(self, ring, rr * 0.6, Color(fac, 0.6), 1.0, false)
		for i in 3:
			var y := ring.y - rr * 0.5 + float(i) * rr * 0.5
			draw_line(Vector2(ring.x - rr * 1.3, y), Vector2(ring.x + rr * 1.3, y), Color(fac, 0.18), 1.0)
		# Flugwagen-Lichtspur
		var trail := PackedVector2Array()
		for i in 9:
			var t := float(i) / 8.0
			trail.append(Vector2(w * (0.48 + 0.5 * t), h * (0.36 - 0.1 * t + 0.08 * t * t)))
		draw_polyline(trail, Color(1.0, 0.2, 0.35, 0.18), 3.0, true)
		draw_polyline(trail, Color(1.0, 0.3, 0.4, 0.75), 1.0, true)
		draw_rect(Rect2(trail[0] - Vector2(1.5, 1.0), Vector2(3.0, 2.0)), Color(1.0, 0.95, 0.9))
		# Häuser
		var dot := maxf(1.0, h * 0.014)
		var step := maxf(4.0, h * 0.05)
		var neon := [COL_MAGENTA, COL_CYAN, COL_WARN]
		for ti in TOWERS.size():
			var row: Array = TOWERS[ti]
			var r := Rect2(w * float(row[0]), h * (1.0 - float(row[2])), w * float(row[1]), h * float(row[2]))
			var edge: Color = neon[ti % 2]
			draw_rect(r, Color(0.03, 0.025, 0.07))
			# Dachaufbau / Antenne bei hohen Türmen
			if float(row[2]) > 0.5:
				var cap := Rect2(r.position + Vector2(r.size.x * 0.25, -h * 0.035), Vector2(r.size.x * 0.5, h * 0.035))
				draw_rect(cap, Color(0.03, 0.025, 0.07))
				var ax := cap.position.x + cap.size.x * 0.7
				draw_line(Vector2(ax, cap.position.y), Vector2(ax, cap.position.y - h * 0.07), Color(0.5, 0.5, 0.6, 0.7), 1.0)
				draw_rect(Rect2(ax - 1.0, cap.position.y - h * 0.07 - 1.0, 2.0, 2.0), Color(1.0, 0.15, 0.2))
			draw_line(r.position, Vector2(r.end.x, r.position.y), Color(edge, 0.85), 1.5)
			var wy := r.position.y + step * 0.8
			var line_i := 0
			while wy < h - step * 0.5:
				if (line_i + ti) % 3 != 0:
					var wx := r.position.x + step * 0.5
					var wc: Color = neon[(line_i + ti) % 3]
					while wx < r.end.x - dot:
						draw_rect(Rect2(wx, wy, dot, dot), Color(wc.lerp(Color.WHITE, 0.4), 0.38))
						wx += step * 0.7
				wy += step
				line_i += 1
			# senkrechte Neon-Schilder an drei Türmen
			if ti in [1, 5, 8]:
				var sign_col: Color = neon[ti % 3]
				var sr := Rect2(r.position.x + 2.0, r.position.y + h * 0.08, maxf(2.0, w * 0.012), h * 0.18)
				draw_rect(sr.grow(2.0), Color(sign_col, 0.15))
				draw_rect(sr, Color(sign_col, 0.9))
		# Bodendunst und Regen
		draw_rect(Rect2(0.0, h * 0.84, w, h * 0.16), Color(COL_MAGENTA, 0.07))
		var rng := RandomNumberGenerator.new()
		rng.seed = 7741
		var rain := Color(0.6, 0.8, 1.0, 0.16)
		for i in 46:
			var p := Vector2(rng.randf() * w, rng.randf() * h)
			var l := h * rng.randf_range(0.04, 0.08)
			draw_line(p, p + Vector2(-l * 0.25, l), rain, 1.0)
