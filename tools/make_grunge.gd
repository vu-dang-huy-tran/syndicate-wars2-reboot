extends SceneTree
## make_grunge.gd – erzeugt die zwei Schmutztexturen der Stadt (einmal laufen lassen, Ergebnis liegt im Projekt):
##   assets/grunge.res          RGB, nahtlos, mit Mipmaps – der Shader-Global "sw2_grunge" (shaders/grime.gdshaderinc)
##                              R = Flecken (gleichverteilt 0..1, grobe Tonschwankung, Ölflecken, Abplatzungen)
##                              G = Risse (1 auf dünnen, verzweigten Linien, sonst 0)
##                              B = Körnchen (1 auf verstreuten Punkten: Müll, Kaugummi, Lochfraß)
##   assets/grunge_albedo.res   Graustufen-Albedo für StandardMaterial3D (Weltraum-Triplanar auf Kleinteilen)
## Aufruf:  godot --headless --path <Projekt> --script res://tools/make_grunge.gd
## Alle Kanäle sind rangentzerrt (Histogramm gleichverteilt): Eine Schwelle von 0,8 heißt "die dunkelsten 20 % der Fläche",
## unabhängig davon, wie das Rauschen gerade verteilt ist. Das macht die Shader-Schwellen vorhersagbar.

const SIZE := 512
const OUT_DIR := "res://assets/"


func _init() -> void:
	var blot := _equalize(_noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.0055, 6, 0.55, 101))
	var blot_fine := _equalize(_noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.03, 4, 0.5, 202))

	# Risse: Ränder eines verbogenen Voronoi-Netzes (Abstand zur Zellgrenze ~ (F2 - F1) / 2), selbst gerechnet,
	# weil FastNoiseLites Domain-Warp die Linien in Bruchstücke zerreißt. Zwei Maßstäbe: grobe Schollen (64 px)
	# und feines Haarrissnetz (32 px, halb so stark).
	var warp_x := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.007, 2, 0.5, 505)
	var warp_y := _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.007, 2, 0.5, 606)
	var crack_major := _voronoi_edges(64, 2.6, warp_x, warp_y, 11.0, 11)
	var crack_minor := _voronoi_edges(32, 1.5, warp_x, warp_y, 6.0, 23)

	var speck_noise := FastNoiseLite.new()
	speck_noise.seed = 404
	speck_noise.noise_type = FastNoiseLite.TYPE_VALUE
	speck_noise.frequency = 0.22
	speck_noise.fractal_octaves = 2
	var speck_raw := _equalize(_values(speck_noise.get_seamless_image(SIZE, SIZE)))

	var tex := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var alb := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var crack := maxf(crack_major[i], crack_minor[i] * 0.55)
			var speck := smoothstep(0.90, 0.985, speck_raw[i])
			tex.set_pixel(x, y, Color(blot[i], crack, speck))
			# Albedo fuer Kleinteile: nie unter ~0,4, Mittelwert ~0,78, Risse und Koernchen dunkel, leicht warm
			var v := 0.50 + 0.38 * blot[i] + 0.12 * blot_fine[i]
			v -= crack * 0.30 * smoothstep(0.35, 0.7, blot[i])
			v -= speck * 0.22
			v = clampf(v, 0.32, 1.0)
			alb.set_pixel(x, y, Color(v, v * 0.96, v * 0.90))
	tex.generate_mipmaps()
	alb.generate_mipmaps()
	_save(tex, "grunge.res")
	_save(alb, "grunge_albedo.res")
	# Vorgabe der Stadtteil-Karte (sw2_district_a/b in project.godot): ein Texel, 128/255 in jedem Kanal = Faktor 1,0.
	# Gilt, solange keine Stadt gebaut wurde (Hauptmenue, Editor) – dort soll nichts verdreckt oder aufgedreht sein.
	var neutral := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	neutral.set_pixel(0, 0, Color8(128, 128, 128, 128))
	_save(neutral, "district_default.res")
	# Vorgabe der Stil-Karte (sw2_district_c): R = Stil-Nummer 0 (kein eigener Stil), G = Fensterlicht 1,0, B = Fahrbahn 1,0
	var no_style := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	no_style.set_pixel(0, 0, Color8(0, 128, 128, 0))
	_save(no_style, "district_style_default.res")
	# Sichtprobe fuer Menschen (liegt NICHT im Projekt, sondern im Temp-Ordner des Betriebssystems)
	var dbg := OS.get_environment("GRUNGE_DEBUG_DIR")
	if dbg != "":
		var flat := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for y in SIZE:
			for x in SIZE:
				flat.set_pixel(x, y, tex.get_pixel(x, y))
		flat.save_png(dbg.path_join("grunge_rgb.png"))
		var r_only := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for y in SIZE:
			for x in SIZE:
				var c := tex.get_pixel(x, y)
				r_only.set_pixel(x, y, Color(c.g, c.g, c.g))
		r_only.save_png(dbg.path_join("grunge_cracks.png"))
		alb.save_png(dbg.path_join("grunge_albedo.png"))
	print("grunge: fertig")
	quit()


func _noise(kind: int, freq: float, octaves: int, gain: float, noise_seed: int) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = kind
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_gain = gain
	return _values(n.get_seamless_image(SIZE, SIZE))


## Linien auf den Grenzen eines Voronoi-Netzes mit Zellgröße cs (px) auf dem Torus (nahtlos). width = Linienbreite in px,
## warp_* verschieben die Abtastposition (0..1 -> ±amp px), damit die Kanten krumm laufen. Ergebnis 0..1, 1 auf der Linie.
func _voronoi_edges(cs: int, width: float, warp_x: PackedFloat32Array, warp_y: PackedFloat32Array, amp: float,
		point_seed: int) -> PackedFloat32Array:
	var cells := SIZE / cs
	var rng := RandomNumberGenerator.new()
	rng.seed = point_seed
	var pts := PackedVector2Array()
	pts.resize(cells * cells)
	for cy in cells:
		for cx in cells:
			pts[cy * cells + cx] = Vector2((cx + rng.randf_range(0.1, 0.9)) * cs, (cy + rng.randf_range(0.1, 0.9)) * cs)
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	var span := float(SIZE)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var px := fposmod(float(x) + (warp_x[i] - 0.5) * 2.0 * amp, span)
			var py := fposmod(float(y) + (warp_y[i] - 0.5) * 2.0 * amp, span)
			var bx := int(px) / cs
			var by := int(py) / cs
			var f1 := 1e9
			var f2 := 1e9
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var nx := bx + ox
					var ny := by + oy
					var wrap_x := 0.0
					var wrap_y := 0.0
					if nx < 0:
						nx += cells
						wrap_x = -span
					elif nx >= cells:
						nx -= cells
						wrap_x = span
					if ny < 0:
						ny += cells
						wrap_y = -span
					elif ny >= cells:
						ny -= cells
						wrap_y = span
					var p := pts[ny * cells + nx]
					var d := Vector2(p.x + wrap_x - px, p.y + wrap_y - py).length()
					if d < f1:
						f2 = f1
						f1 = d
					elif d < f2:
						f2 = d
			var edge := (f2 - f1) * 0.5
			out[i] = 1.0 - smoothstep(width * 0.25, width, edge)
	return out


func _values(img: Image) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIZE * SIZE)
	for y in SIZE:
		for x in SIZE:
			out[y * SIZE + x] = img.get_pixel(x, y).r
	return out


## Rangentzerrung: jeder Wert wird durch seinen Platz in der sortierten Reihe ersetzt (0..1, gleichverteilt)
func _equalize(values: PackedFloat32Array) -> PackedFloat32Array:
	var order: Array = range(values.size())
	order.sort_custom(func(a: int, b: int) -> bool: return values[a] < values[b])
	var out := PackedFloat32Array()
	out.resize(values.size())
	var n := float(values.size() - 1)
	for rank in order.size():
		out[order[rank]] = float(rank) / n
	return out


func _save(img: Image, file: String) -> void:
	var tex := ImageTexture.create_from_image(img)
	var err := ResourceSaver.save(tex, OUT_DIR + file)
	print("grunge: ", file, " -> ", err, " (0 = ok)")
