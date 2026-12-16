extends RefCounted
## inventory_art.gd – die BILDER DES INVENTARS (Nutzerwunsch 2026-10-12: „Items so machen wie bei Diablo 2: ich habe ein
## Rechteck, das ist mein Inventar. Waffen haben eine gewisse Größe.“).
##
## icon(id) liefert für jede Waffe und jeden Koffer EIN Bild im selben Stil: cyanfarbene 1-Pixel-Strichzeichnung auf
## durchsichtigem Grund. Das Inventarfenster (weapon_picker.gd) legt es auf die Rasterfelder bzw. die Körperplätze,
## draw_fit() zeichnet es seitenrichtig und möglichst scharf in eine Fläche.
##
## WAFFEN: Die Original-Symbole (assets/ui/weapons/<id>.png, 181x42) zeigen die Zeichnung auf einer schrägen dunkelblauen
## Tafel. Im Raster soll nur die Waffe liegen – die Tafel würde jedes Stück zum gleichen Parallelogramm machen, und die
## Größe im Raster (inventory.gd SIZES) wäre nicht mehr zu sehen. Darum: alles außer der hellen Linie durchsichtig,
## kleine Markierungen NEBEN der Zeichnung weg (die Granaten haben vier 4x4-Eckpunkte links/rechts), auf die Linien
## zuschneiden. Gemessen (Python, alle 29 Symbole): Linie = (0, 252, 252) ohne Kantenglättung; Tafel (28, 52, 88) bzw.
## (32, 60, 88); grüne Matrix-Zeichen im Hintergrund (32, 108, 72); Eckpunkte (0, 252, 252) und (0, 132, 132).
## Ausnahme repulsor_rifle: nachgezeichnet, geglättete Linien 100–250 auf (4, 34, 72) mit blauer Tafelkante (19, 78, 149).
## Ein weicher Schlüssel über min(G, B) trennt alle drei Fälle: Tafel, Matrix-Zeichen und blaue Kante bleiben unter
## KEY_LO, die Linie liegt darüber; geglättete Kanten bekommen Teil-Deckung statt einer Treppe.
##
## KOFFER (cargo.gd): Es gibt kein Original-Symbol. Sie werden hier Pixel für Pixel im selben Strich gezeichnet, in ihrer
## GEZEICHNETEN Form (CARGO_ART: Koffer 3x2, Datenkern 1x2 – nicht die Felder im Raster, siehe dort), mit der Leuchtfarbe des
## Koffers für Diode/Siegel – wie das 3D-Modell. draw_fit setzt sie seitenrichtig mittig in ihre Fläche.
##
## SCHÄRFE: Die Zeichenflächen, die draw_fit benutzen, sollten texture_filter = TEXTURE_FILTER_NEAREST haben (wie
## agent_panel/weapon_picker): Vergrößert wird in ganzen bzw. halben Stufen, dann bleiben die Pixel Pixel. Verkleinert
## (eine einzeilige Waffe ist ~38 Pixel hoch, ein Feld oft kleiner) wird NICHT der Filter bemüht – Nearest ließe dabei
## ganze Linien ausfallen –, sondern einmal eine sauber heruntergerechnete Kopie gebaut (Lanczos, vormultipliziert,
## Deckung leicht angehoben) und 1:1 gezeichnet. Die Kopien sind je Zielgröße zwischengespeichert.

const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Inventory = preload("res://scripts/data/inventory.gd")

## Die Linienfarbe der Original-Symbole (0, 252, 252) – für Akzente der Oberfläche (Rahmen, Markierungen).
const LINE := Color(0.0, 0.988, 0.988)

const WEAPON_DIR := "res://assets/ui/weapons/"
## Weicher Schlüssel über min(G, B) (0..255): darunter durchsichtig (Tafel ≤ 88, Matrix-Zeichen 72, blaue Kante 78),
## darüber volle Deckung (Originallinie 252). KEY_HI so tief, dass die geglätteten Repulsor-Linien (meist 130–170) fast
## voll decken – mit 200 wirkte das Symbol neben den anderen blass.
const KEY_LO := 95.0
const KEY_HI := 150.0
## Ab dieser Deckung zählt ein Pixel zur Linie (Zusammenhangskomponenten); schwächere Kantenpixel bleiben nur neben ihr.
const MASK_MIN := 0.25
## Kern der Zeichnung = alle Teile mit mindestens diesem Anteil am größten Teil. Kleinere Teile bleiben nur, wenn sie in
## der Kernfläche liegen (um KEEP_PAD erweitert): die Pünktchen des Razor Wire (bis 4 Pixel über/unter dem Draht) und
## Nieten/Schriftzeichen bleiben, die Eckpunkte der Granaten (seitlich, 5–30 Pixel neben der Zeichnung) fallen weg.
const CORE_SHARE := 0.08
const KEEP_PAD := Vector2i(2, 6)
## Rand um den Zuschnitt (Pixel) – Platz für die Kantenglättung beim Verkleinern
const MARGIN := 1

## Pixel je Einheit der gezeichneten Koffer: so dicht wie die zweizeiligen Original-Waffen (Launcher ≈ 80x35), damit Koffer und
## Waffen gleich dicke Striche haben.
const CARGO_CELL := 22
## Form der Koffer-Zeichnung in CARGO_CELL-Einheiten. Seit 2026-10-12 belegen die Stücke MEHR Felder (Nutzer: „Waffen sollen mehr
## Platz einnehmen“ – Koffer 4x3, Datenkern 2x3), die Zeichnungen sind aber für 3x2 bzw. 1x2 gebaut (Schlösser, Fuge, Schild auf
## festen Pixeln): Auf 88x66 gestreckt säßen sie in der oberen Hälfte eines hohen Kastens. Darum bleibt die gezeichnete Form fest –
## ein Koffer bleibt ein flacher Koffer –, und draw_fit setzt sie mittig in die größere Fläche (bei 4x3 Feldern nur seitlich Luft).
const CARGO_ART := {"data_core": Vector2i(1, 2)}
const CARGO_ART_DEFAULT := Vector2i(3, 2)

## Höchstzahl der verkleinerten Kopien (je Bild und Zielgröße) – darüber wird der Speicher einmal geleert.
const SCALED_MAX := 256

## id -> Texture2D (fertiges Symbol)
static var _cache := {}
## instance_id der Symbol-Textur -> Image: Quelle für die verkleinerten Kopien (get_image ginge über den Grafikserver)
static var _images := {}
## "instance_id:w:h" -> Texture2D (verkleinerte Kopie)
static var _scaled := {}


## Das Symbol eines Stücks (Waffen-Kennung oder Koffer-Kennung), zwischengespeichert. Nie null: Ein Stück ohne Bild
## (neue Waffe ohne PNG) bekommt eine Kiste im Umriss seiner Felder, damit das Raster keine Lücke zeigt.
static func icon(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var image: Image = null
	if Cargo.has(id):
		image = _cargo_image(id)
	else:
		var source := _load_source(WEAPON_DIR + id + ".png")
		if source != null:
			image = _key_line_art(source)
	if image == null:
		image = _placeholder_image(id)
	var tex := ImageTexture.create_from_image(image)
	_images[tex.get_instance_id()] = image
	_cache[id] = tex
	return tex


## Alle Symbole vorab bauen (leer = alle Waffen aus inventory.gd SIZES + alle Koffer). Freistellen kostet je Waffe
## einige Millisekunden (Pixel-Schleifen in GDScript, gemessen ~4–5 ms) – wer das erste Öffnen des Inventars ohne
## Ruckler will, ruft das beim Laden der Mission auf. Pflicht ist es nicht: icon() baut sonst beim ersten Bedarf.
static func warm_up(ids: Array = []) -> void:
	if ids.is_empty():
		ids = Inventory.SIZES.keys()
		ids.append_array(Cargo.ids())
	for id in ids:
		icon(String(id))


## Speicher leeren (z. B. nach dem Austausch eines Symbols) – icon() baut beim nächsten Aufruf neu.
static func clear() -> void:
	_cache.clear()
	_images.clear()
	_scaled.clear()


## Wohin draw_fit das Bild in rect legt (seitenrichtig, mittig, auf ganze Pixel) – für Markierungen am Bild selbst.
## canvas = die Zeichenfläche wie bei draw_fit (ohne: Einheiten = Pixel gerechnet).
static func fit_rect(tex: Texture2D, rect: Rect2, canvas: CanvasItem = null) -> Rect2:
	if tex == null:
		return Rect2(rect.get_center(), Vector2.ZERO)
	var tex_size := tex.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Rect2(rect.get_center(), Vector2.ZERO)
	var px := _pixel_scale(canvas)
	var size := _fit_size(tex_size, rect.size * px) / px
	return Rect2(_snap(canvas, rect.position + (rect.size - size) * 0.5), size)


## Bild seitenrichtig und mittig in rect zeichnen, so groß wie es passt und so scharf wie möglich:
##   passt es größer als 1:1 → ganze Stufen (ab 3x) bzw. halbe Stufen (1x, 1,5x, 2x, 2,5x) – Pixel bleiben Pixel;
##   passt es nur kleiner → eine heruntergerechnete Kopie 1:1 (siehe Kopf).
## Gerechnet wird in ECHTEN BILDSCHIRMPIXELN, nicht in Einheiten der Zeichenfläche: Das HUD ist mit stretch canvas_items auf
## 1152 x 648 Einheiten gestreckt, bei 1080p ist eine Einheit 1,67 Pixel. In Einheiten gerechnet hieß „1:1“ dort 1,67-fach
## mit Nearest gestreckt (Striche abwechselnd 1 und 2 Pixel dick), und ein Rasterfeld von 28 Einheiten (47 Pixel) bekam für
## ein 40 Pixel hohes Symbol eine weichgerechnete Kopie, die danach wieder hochgezogen wurde.
## Die Zeichenfläche sollte texture_filter = TEXTURE_FILTER_NEAREST haben. modulate dimmt/färbt (z. B. die Waffe in der
## Hand, die im Raster abgedunkelt liegen bleibt).
static func draw_fit(canvas: CanvasItem, tex: Texture2D, rect: Rect2, modulate := Color.WHITE) -> void:
	if canvas == null or tex == null:
		return
	var tex_size := tex.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var px := _pixel_scale(canvas)
	var size_px := _fit_size(tex_size, rect.size * px)
	var draw_tex := tex
	if size_px.x < tex_size.x:
		var small := _scaled_copy(tex, Vector2i(int(size_px.x), int(size_px.y)))
		if small != null:
			draw_tex = small
	var size := size_px / px
	var pos := _snap(canvas, rect.position + (rect.size - size) * 0.5)
	canvas.draw_texture_rect(draw_tex, Rect2(pos, size), false, modulate)


## Bildschirmpixel je Einheit der Zeichenfläche (Streckung des Fensters x eigene Skalierung) – wie holo_cam.gd/cyber_lab.gd.
## Ohne Zeichenfläche oder außerhalb des Baums 1 (Einheiten = Pixel).
static func _pixel_scale(canvas: CanvasItem) -> Vector2:
	if canvas == null or not canvas.is_inside_tree():
		return Vector2.ONE
	var s := canvas.get_global_transform_with_canvas().get_scale() * canvas.get_viewport().get_final_transform().get_scale()
	return Vector2(maxf(absf(s.x), 0.01), maxf(absf(s.y), 0.01))


## Linke obere Ecke auf ein ganzes Bildschirmpixel legen (1:1 gezeichnet trifft dann jedes Texel genau ein Pixel). Eine mit
## draw_set_transform gedrehte Zeichnung (Waffe aufrecht im Platz HAND) kennt die Fläche nicht – dort verrutscht es um
## höchstens ein Pixel, schärfer oder unschärfer wird nichts.
static func _snap(canvas: CanvasItem, pos: Vector2) -> Vector2:
	if canvas == null or not canvas.is_inside_tree():
		return pos.floor()
	var xf := canvas.get_viewport().get_final_transform() * canvas.get_global_transform_with_canvas()
	return xf.affine_inverse() * (xf * pos).round()


# ==============================================================================
#  EINPASSEN
# ==============================================================================

## Zielgröße in ganzen Pixeln: größte Stufe, die passt (vergrößert nur ganze/halbe Stufen, verkleinert stufenlos).
## room in Bildschirmpixeln (draw_fit rechnet die Fläche vorher um).
static func _fit_size(tex_size: Vector2, room: Vector2) -> Vector2:
	var s_max := minf(room.x / tex_size.x, room.y / tex_size.y)
	var s := s_max
	if s_max >= 3.0:
		s = floorf(s_max)
	elif s_max >= 1.0:
		s = floorf(s_max * 2.0) * 0.5
	# floor: lieber einen Pixel kleiner als über den Feldrand hinaus
	return Vector2(maxf(1.0, floorf(tex_size.x * s)), maxf(1.0, floorf(tex_size.y * s)))


## Verkleinerte Kopie (vormultipliziert heruntergerechnet, sonst färben die durchsichtigen Nachbarn die Kanten), die
## Deckung leicht angehoben: Eine 1-Pixel-Linie verteilt sich beim Verkleinern auf Teil-Deckung und würde sonst blass.
static func _scaled_copy(tex: Texture2D, size: Vector2i) -> Texture2D:
	var key := "%d:%d:%d" % [tex.get_instance_id(), size.x, size.y]
	if _scaled.has(key):
		return _scaled[key]
	var source: Image = null
	if _images.has(tex.get_instance_id()):
		source = _images[tex.get_instance_id()]
	else:
		source = tex.get_image()
	if source == null or source.is_empty():
		return null
	var image := source.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var scale := float(size.x) / float(maxi(1, image.get_width()))
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, _premultiply(image.get_data()))
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	var boost := minf(1.6, 1.0 / sqrt(maxf(scale, 0.05)))
	image.set_data(size.x, size.y, false, Image.FORMAT_RGBA8, _unpremultiply(image.get_data(), boost))
	var small := ImageTexture.create_from_image(image)
	if _scaled.size() >= SCALED_MAX:
		_scaled.clear()
	_scaled[key] = small
	return small


static func _premultiply(data: PackedByteArray) -> PackedByteArray:
	for o in range(0, data.size(), 4):
		var a := float(data[o + 3]) / 255.0
		data[o] = int(roundf(data[o] * a))
		data[o + 1] = int(roundf(data[o + 1] * a))
		data[o + 2] = int(roundf(data[o + 2] * a))
	return data


## Zurückrechnen; ganz durchsichtige Pixel bekommen die Linienfarbe (kein dunkler Saum, falls doch gefiltert wird).
static func _unpremultiply(data: PackedByteArray, alpha_boost: float) -> PackedByteArray:
	var line_r := int(roundf(LINE.r * 255.0))
	var line_g := int(roundf(LINE.g * 255.0))
	var line_b := int(roundf(LINE.b * 255.0))
	for o in range(0, data.size(), 4):
		var a := int(data[o + 3])
		if a <= 0:
			data[o] = line_r
			data[o + 1] = line_g
			data[o + 2] = line_b
			continue
		var k := 255.0 / float(a)
		data[o] = mini(255, int(roundf(data[o] * k)))
		data[o + 1] = mini(255, int(roundf(data[o + 1] * k)))
		data[o + 2] = mini(255, int(roundf(data[o + 2] * k)))
		data[o + 3] = mini(255, int(roundf(a * alpha_boost)))
	return data


# ==============================================================================
#  WAFFEN: Original-Symbol freistellen
# ==============================================================================

## Original-PNG als RGBA8-Bild. Normalfall die importierte Textur (wie überall: TextureLoader); kommt dabei kein Bild
## heraus (headless läuft der Grafikserver als Attrappe, get_image liefert dann nichts), die Datei roh lesen.
static func _load_source(path: String) -> Image:
	var image: Image = null
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		var tex := TextureLoader.load_texture(path)
		if tex != null:
			image = tex.get_image()
	if (image == null or image.is_empty()) and FileAccess.file_exists(path):
		image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.is_empty():
		return null
	# Eigene Kopie: Das Bild wird gleich umgeformt, die Textur des TextureLoader-Speichers bleibt unberührt
	image = image.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	# Der Rückfall im TextureLoader hängt Mipmaps an – die Schleifen unten lesen nur die volle Auflösung
	image.clear_mipmaps()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image


## Linie behalten, Tafel/Hintergrund/Eckpunkte weg, zuschneiden. null = keine Linie gefunden.
static func _key_line_art(src: Image) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var data := src.get_data()
	var n := w * h
	# 1) Deckung je Pixel aus min(G, B) – siehe KEY_LO/KEY_HI
	var strength := PackedFloat32Array()
	strength.resize(n)
	for i in n:
		var o := i * 4
		if data[o + 3] < 128:
			continue
		var m := float(mini(data[o + 1], data[o + 2]))
		strength[i] = clampf((m - KEY_LO) / (KEY_HI - KEY_LO), 0.0, 1.0)
	# 2) Zusammenhängende Linienteile (8er-Nachbarschaft) mit Größe und Umriss
	var label := PackedInt32Array()
	label.resize(n)
	label.fill(-1)
	var sizes: Array[int] = []
	var boxes: Array[Rect2i] = []
	var stack := PackedInt32Array()
	for sy in h:
		for sx in w:
			var start := sy * w + sx
			if label[start] >= 0 or strength[start] <= MASK_MIN:
				continue
			var comp := sizes.size()
			label[start] = comp
			stack.append(sx)
			stack.append(sy)
			var count := 0
			var x0 := sx
			var y0 := sy
			var x1 := sx
			var y1 := sy
			while not stack.is_empty():
				var top := stack.size()
				var x := stack[top - 2]
				var y := stack[top - 1]
				stack.resize(top - 2)
				count += 1
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
				for dy in range(-1, 2):
					var ny := y + dy
					if ny < 0 or ny >= h:
						continue
					for dx in range(-1, 2):
						var nx := x + dx
						if nx < 0 or nx >= w:
							continue
						var ni := ny * w + nx
						if label[ni] < 0 and strength[ni] > MASK_MIN:
							label[ni] = comp
							stack.append(nx)
							stack.append(ny)
			sizes.append(count)
			boxes.append(Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1))
	if sizes.is_empty():
		return null
	# 3) Kern (große Teile) und was in seiner Fläche liegt behalten; Eckpunkte/Streupunkte daneben fallen weg
	var largest := 0
	for size in sizes:
		largest = maxi(largest, size)
	var keep := PackedByteArray()
	keep.resize(sizes.size())
	var core := Rect2i()
	var has_core := false
	for c in sizes.size():
		if float(sizes[c]) >= float(largest) * CORE_SHARE:
			keep[c] = 1
			core = core.merge(boxes[c]) if has_core else boxes[c]
			has_core = true
	var zone := core.grow_individual(KEEP_PAD.x, KEEP_PAD.y, KEEP_PAD.x, KEEP_PAD.y)
	for c in sizes.size():
		if keep[c] == 0 and zone.encloses(boxes[c]):
			keep[c] = 1
	# 4) Deckung endgültig: Linienpixel behaltener Teile, schwache Kantenpixel nur direkt neben ihnen
	var alpha := PackedFloat32Array()
	alpha.resize(n)
	var bx0 := w
	var by0 := h
	var bx1 := -1
	var by1 := -1
	for y in h:
		for x in w:
			var i := y * w + x
			var s := strength[i]
			if s <= 0.0:
				continue
			var l := label[i]
			if l >= 0:
				if keep[l] == 0:
					continue
			elif not _touches_kept(label, keep, w, h, x, y):
				continue
			alpha[i] = s
			bx0 = mini(bx0, x)
			by0 = mini(by0, y)
			bx1 = maxi(bx1, x)
			by1 = maxi(by1, y)
	if bx1 < 0:
		return null
	# 5) Zuschneiden (+ MARGIN). Farbe = Originalfarbe auf volle Helligkeit gezogen (die Originale sind schon 252 – das
	#    ist die leichte Aufhellung; die dunkleren geglätteten Linien des Repulsor bekommen so denselben Glanz).
	#    Durchsichtige Pixel tragen die Linienfarbe: kein dunkler Saum, falls irgendwo doch linear gefiltert wird.
	var out_w := bx1 - bx0 + 1 + MARGIN * 2
	var out_h := by1 - by0 + 1 + MARGIN * 2
	var out := PackedByteArray()
	out.resize(out_w * out_h * 4)
	var line_r := int(roundf(LINE.r * 255.0))
	var line_g := int(roundf(LINE.g * 255.0))
	var line_b := int(roundf(LINE.b * 255.0))
	for o in range(0, out.size(), 4):
		out[o] = line_r
		out[o + 1] = line_g
		out[o + 2] = line_b
	for y in range(by0, by1 + 1):
		for x in range(bx0, bx1 + 1):
			var i := y * w + x
			var a := alpha[i]
			if a <= 0.0:
				continue
			var o := i * 4
			var peak := float(maxi(1, maxi(data[o], maxi(data[o + 1], data[o + 2]))))
			var p := ((y - by0 + MARGIN) * out_w + (x - bx0 + MARGIN)) * 4
			out[p] = mini(255, int(roundf(data[o] * 255.0 / peak)))
			out[p + 1] = mini(255, int(roundf(data[o + 1] * 255.0 / peak)))
			out[p + 2] = mini(255, int(roundf(data[o + 2] * 255.0 / peak)))
			out[p + 3] = int(roundf(a * 255.0))
	return Image.create_from_data(out_w, out_h, false, Image.FORMAT_RGBA8, out)


## Liegt ein behaltener Linienpixel direkt daneben (8er-Nachbarschaft)?
static func _touches_kept(label: PackedInt32Array, keep: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	for dy in range(-1, 2):
		var ny := y + dy
		if ny < 0 or ny >= h:
			continue
		for dx in range(-1, 2):
			var nx := x + dx
			if nx < 0 or nx >= w:
				continue
			var l := label[ny * w + nx]
			if l >= 0 and keep[l] == 1:
				return true
	return false


# ==============================================================================
#  KOFFER: Pixelzeichnung im Stil der Waffen-Symbole
# ==============================================================================

## Koffer in seiner gezeichneten Form (CARGO_ART: 3x2 → 66x44, 1x2 → 22x44): Linie in LINE, Diode/Siegel in der Leuchtfarbe
## aus cargo.gd (a = 0 → keine, wie am Modell). Doppelte Umrisslinien wie bei den Original-Symbolen (Medikit, Granaten).
static func _cargo_image(cargo_id: String) -> Image:
	var cells: Vector2i = CARGO_ART.get(cargo_id, CARGO_ART_DEFAULT)
	var w := maxi(1, cells.x) * CARGO_CELL
	var h := maxi(1, cells.y) * CARGO_CELL
	var mid := w >> 1   # halbe Breite (Schieben statt Ganzzahl-Division: keine Warnung)
	var img := _blank(w, h)
	var spec: Dictionary = Cargo.CARGO.get(cargo_id, {})
	var glow: Color = spec.get("glow", Color(0, 0, 0, 0))
	match cargo_id:
		"data_core":
			_draw_data_core(img, glow)
		"metal_case":
			_draw_case_body(img, 1)
			_draw_seam(img, 18)
			# Rippen: Aluminium-Transportkoffer
			for x in range(7, w - 6, 4):
				_vline(img, x, 24, h - 7, LINE)
				_vline(img, x, 12, 15, LINE)
			_draw_combo_lock(img, 9, 15)
			_draw_combo_lock(img, w - 19, 15)
		"secure_case":
			_draw_case_body(img, 3)
			# Siegelstreifen in der Leuchtfarbe statt der Deckelfuge
			_hline(img, 3, w - 4, 17, LINE)
			_hline(img, 3, w - 4, 21, LINE)
			if glow.a > 0.0:
				var seal := Color(glow, 1.0)
				_hline(img, 3, w - 4, 18, Color(seal, 0.75))
				_hline(img, 3, w - 4, 19, seal.lightened(0.25))
				_hline(img, 3, w - 4, 20, Color(seal, 0.75))
			_draw_key_lock(img, 9, 16)
			_draw_key_lock(img, w - 17, 16)
			# Biometrisches Schloss: Feld mit Fingerabdruck-Bögen
			_round_rect(img, Rect2i(mid - 6, 26, 12, 11), 1, LINE)
			_ellipse(img, Vector2(mid - 0.5, 31.0), Vector2(3.5, 3.0), LINE, 0.0, TAU)
			_put(img, mid - 1, 31, LINE)
			_put(img, mid, 31, LINE)
			if glow.a > 0.0:
				_glow_dot(img, w - 9, 36, Color(glow, 1.0))
		_:
			# briefcase (und jeder künftige Koffer ohne eigene Zeichnung)
			_draw_case_body(img, 3)
			_draw_seam(img, 18)
			_draw_key_lock(img, 9, 16)
			_draw_key_lock(img, w - 17, 16)
			# Namensschild in der Mitte, Eckwinkel unten
			_round_rect(img, Rect2i(mid - 6, 27, 12, 6), 1, LINE)
			_hline(img, mid - 3, mid + 2, 29, LINE)
			_hline(img, mid - 3, mid, 31, LINE)
			_vline(img, 5, h - 7, h - 5, LINE)
			_hline(img, 5, 8, h - 5, LINE)
			_vline(img, w - 6, h - 7, h - 5, LINE)
			_hline(img, w - 9, w - 6, h - 5, LINE)
			if glow.a > 0.0:
				_glow_dot(img, w - 10, 27, Color(glow, 1.0))
	return img


## Kofferkörper 3x2: Tragegriff oben (doppelte Linie, Sockel), Körper mit doppeltem Umriss und abgeschrägten Ecken.
static func _draw_case_body(img: Image, chamfer: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var cx := w >> 1
	# Griff: außen und innen, dazwischen eine Pixelreihe Luft – wirkt wie ein dicker Bügel
	_hline(img, cx - 6, cx + 5, 0, LINE)
	_put(img, cx - 7, 1, LINE)
	_put(img, cx + 6, 1, LINE)
	_vline(img, cx - 8, 2, 6, LINE)
	_vline(img, cx + 7, 2, 6, LINE)
	_hline(img, cx - 4, cx + 3, 3, LINE)
	_vline(img, cx - 5, 4, 6, LINE)
	_vline(img, cx + 4, 4, 6, LINE)
	# Griffsockel
	_round_rect(img, Rect2i(cx - 10, 6, 7, 3), 0, LINE)
	_round_rect(img, Rect2i(cx + 3, 6, 7, 3), 0, LINE)
	# Körper
	_round_rect(img, Rect2i(0, 8, w, h - 8), chamfer, LINE)
	_round_rect(img, Rect2i(2, 10, w - 4, h - 12), maxi(0, chamfer - 1), LINE)


## Deckelfuge: doppelte Linie über die Innenbreite.
static func _draw_seam(img: Image, y: int) -> void:
	var w := img.get_width()
	_hline(img, 3, w - 4, y, LINE)
	_hline(img, 3, w - 4, y + 2, LINE)


## Schnappschloss 8x7 über der Fuge (darunter freigeräumt), Schlüsselloch in der Mitte.
static func _draw_key_lock(img: Image, x: int, y: int) -> void:
	_clear_rect(img, Rect2i(x, y, 8, 7))
	_round_rect(img, Rect2i(x, y, 8, 7), 1, LINE)
	_vline(img, x + 3, y + 2, y + 4, LINE)
	_vline(img, x + 4, y + 2, y + 4, LINE)


## Zahlenschloss 10x7: drei Rädchen.
static func _draw_combo_lock(img: Image, x: int, y: int) -> void:
	_clear_rect(img, Rect2i(x, y, 10, 7))
	_round_rect(img, Rect2i(x, y, 10, 7), 0, LINE)
	for k in 3:
		_vline(img, x + 2 + k * 3, y + 2, y + 4, LINE)


## Datenkern 1x2: stehender Zylinder mit Deckel-Ellipse, Ringbändern und leuchtendem Kernfenster.
static func _draw_data_core(img: Image, glow: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var cx := (w - 1) / 2.0
	var rx := (w - 2) / 2.0
	var ry := 3.0
	var top := 4.0
	var bottom := float(h - 5)
	# Deckel (ganze Ellipse), Boden (nur die vordere, untere Hälfte)
	_ellipse(img, Vector2(cx, top), Vector2(rx, ry), LINE, 0.0, TAU)
	_ellipse(img, Vector2(cx, bottom), Vector2(rx, ry), LINE, 0.2, PI - 0.2)
	_vline(img, 0, int(top), int(bottom), LINE)
	_vline(img, w - 1, int(top), int(bottom), LINE)
	# Anschlussstifte auf dem Deckel
	_vline(img, int(cx) - 2, int(top) - 1, int(top), LINE)
	_vline(img, int(cx) + 3, int(top) - 1, int(top), LINE)
	# Ringbänder (vordere Hälfte, doppelt)
	# (Bögen ohne die äußersten Winkel: dort liefen sie neben der Seitenlinie her und machten dicke Knoten)
	for band: float in [top + 6.0, bottom - 7.0]:
		_ellipse(img, Vector2(cx, band), Vector2(rx, ry), LINE, 0.35, PI - 0.35)
		_ellipse(img, Vector2(cx, band + 2.0), Vector2(rx, ry), LINE, 0.35, PI - 0.35)
	# Kernfenster
	var win := Rect2i(int(cx) - 3, int(top) + 14, 8, int(bottom - top) - 25)
	_clear_rect(img, win)
	_round_rect(img, win, 1, LINE)
	if glow.a > 0.0:
		var core := Color(glow, 1.0)
		for y in range(win.position.y + 2, win.end.y - 2):
			_put(img, win.position.x + 2, y, Color(core, 0.7))
			_put(img, win.position.x + 3, y, core.lightened(0.3))
			_put(img, win.position.x + 4, y, core.lightened(0.3))
			_put(img, win.position.x + 5, y, Color(core, 0.7))


## Statusdiode: 2x2 in der Leuchtfarbe (Kern aufgehellt), Schein nur an den vier Seiten – ein voller Kasten drumherum
## las sich auf dunklem Grund als dunkles Quadrat statt als Leuchtpunkt.
static func _glow_dot(img: Image, x: int, y: int, glow: Color) -> void:
	var halo := Color(glow, 0.5)
	for k in 2:
		_put(img, x + k, y - 1, halo)
		_put(img, x + k, y + 2, halo)
		_put(img, x - 1, y + k, halo)
		_put(img, x + 2, y + k, halo)
	for dy in 2:
		for dx in 2:
			_put(img, x + dx, y + dy, glow.lightened(0.45))


## Kiste im Umriss der Felder für ein Stück ohne Bild (Rückfall, siehe icon()).
static func _placeholder_image(id: String) -> Image:
	var cells := Inventory.size_of(id)
	var w := maxi(1, cells.x) * CARGO_CELL
	var h := maxi(1, cells.y) * CARGO_CELL
	var img := _blank(w, h)
	_round_rect(img, Rect2i(1, 1, w - 2, h - 2), 2, LINE)
	_round_rect(img, Rect2i(3, 3, w - 6, h - 6), 1, LINE)
	_line(img, Vector2i(5, 5), Vector2i(w - 6, h - 6), LINE)
	_line(img, Vector2i(5, h - 6), Vector2i(w - 6, 5), LINE)
	return img


# ------------------------------------------------------------------------------
#  Pixel-Stift
# ------------------------------------------------------------------------------

## Leeres Bild; durchsichtige Pixel tragen die Linienfarbe (kein dunkler Saum beim Herunterrechnen).
static func _blank(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(LINE, 0.0))
	return img


## Pixel setzen, wenn er mindestens so deckend ist wie der vorhandene: Linien überdecken den Diodenschein, nicht umgekehrt.
static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if c.a >= img.get_pixel(x, y).a:
		img.set_pixel(x, y, c)


static func _hline(img: Image, x0: int, x1: int, y: int, c: Color) -> void:
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		_put(img, x, y, c)


static func _vline(img: Image, x: int, y0: int, y1: int, c: Color) -> void:
	for y in range(mini(y0, y1), maxi(y0, y1) + 1):
		_put(img, x, y, c)


## Gerade (Bresenham).
static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color) -> void:
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	var p := a
	while true:
		_put(img, p.x, p.y, c)
		if p == b:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			p.x += sx
		if e2 <= dx:
			err += dx
			p.y += sy


## Rechteck-Umriss (r = Position/Größe in Pixeln) mit abgeschrägten Ecken – die Schrägen der SW-Oberfläche statt Rundungen.
static func _round_rect(img: Image, r: Rect2i, chamfer: int, c: Color) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	var k := clampi(chamfer, 0, mini(x1 - x0, y1 - y0) >> 1)
	_hline(img, x0 + k, x1 - k, y0, c)
	_hline(img, x0 + k, x1 - k, y1, c)
	_vline(img, x0, y0 + k, y1 - k, c)
	_vline(img, x1, y0 + k, y1 - k, c)
	if k > 0:
		_line(img, Vector2i(x0, y0 + k), Vector2i(x0 + k, y0), c)
		_line(img, Vector2i(x1 - k, y0), Vector2i(x1, y0 + k), c)
		_line(img, Vector2i(x0, y1 - k), Vector2i(x0 + k, y1), c)
		_line(img, Vector2i(x1 - k, y1), Vector2i(x1, y1 - k), c)


## Ellipsenbogen von a0 bis a1 (Bogenmaß; y wächst nach unten → 0..PI = vordere, untere Hälfte).
static func _ellipse(img: Image, center: Vector2, radius: Vector2, c: Color, a0: float, a1: float) -> void:
	var steps := maxi(8, int(ceilf((radius.x + radius.y) * absf(a1 - a0))))
	for k in steps + 1:
		var a := lerpf(a0, a1, float(k) / float(steps))
		_put(img, int(roundf(center.x + cos(a) * radius.x)), int(roundf(center.y + sin(a) * radius.y)), c)


## Fläche freiräumen (durchsichtig), damit ein Schloss nicht von der Fuge durchkreuzt wird.
static func _clear_rect(img: Image, r: Rect2i) -> void:
	var clear_px := Color(LINE, 0.0)
	for y in range(maxi(0, r.position.y), mini(img.get_height(), r.end.y)):
		for x in range(maxi(0, r.position.x), mini(img.get_width(), r.end.x)):
			img.set_pixel(x, y, clear_px)
