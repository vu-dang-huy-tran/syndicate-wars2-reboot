extends RefCounted
## procedural_textures.gd – Zur Laufzeit erzeugte Texturen (keine Bilddateien nötig).


## Seamless Noise -> Graustufen-Maske: dunkel = Pfütze, hell = trockener Asphalt.
static func puddle_mask(noise_seed: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 5

	var img := noise.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_RGB8)
	for y in img.get_height():
		for x in img.get_width():
			var v := lerpf(0.08, 0.9, smoothstep(0.38, 0.55, img.get_pixel(x, y).r))
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Nahtloses feines Korn (Asphalt, Beton), in C++ erzeugt und mit Mipmaps (kein Flimmern aus der Ferne).
static func grain(noise_seed: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.frequency = 0.12
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.6
	var img := noise.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


const FACADE_WINDOWS := "windows"  # Wohnhaus: einzelne Fenster im 8x8-Raster
const FACADE_BANDS := "bands"      # Büro: durchgehende Fensterbänder mit Sprossen
const FACADE_PANEL := "panel"      # Kaufhaus, Datenspeicher, Club: geschlossene Platten, schmale Lichtschlitze
const FACADE_GRID := "grid"        # Klinik, Wohnsilo: ruhiges, gleichmäßiges Raster ohne Neon

const DARK_GLASS := Color(0.03, 0.035, 0.05)
## Oberflächenwerte (R = Rauheit, G = Glas)
const WALL_SURFACE := Color(0.85, 0.0, 0.0)
const GLASS_SURFACE := Color(0.05, 1.0, 0.0)
const LIT_SURFACE := Color(0.2, 0.25, 0.0)
const FRAME_SURFACE := Color(0.5, 0.0, 0.0)


## Fassadentextur (256 px = 8 Stockwerke). Liefert [Albedo, Emission, Oberfläche].
## Oberfläche: Rot = Rauheit, Grün = Glas (Stärke der Spiegelung). Dunkles Glas spiegelt voll,
## beleuchtete Fenster nur leicht, Wände und Sprossen gar nicht.
static func facade(rng: RandomNumberGenerator, tint: Color, style := FACADE_WINDOWS) -> Array[ImageTexture]:
	const TEX_SIZE := 256
	const CELLS := 8
	const CELL := 32

	var albedo := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var emission := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	emission.fill(Color.BLACK)
	var surface := Image.create_empty(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	surface.fill(WALL_SURFACE)

	if style == FACADE_PANEL:
		_facade_panel(albedo, emission, surface, rng, tint)
	elif style == FACADE_GRID:
		_facade_grid(albedo, emission, surface, rng, tint)
	elif style == FACADE_BANDS:
		albedo.fill(Color(0.24, 0.24, 0.28))
		for cy in CELLS:
			var band := Rect2i(0, cy * CELL + 8, TEX_SIZE, CELL - 14)
			albedo.fill_rect(band, DARK_GLASS)
			surface.fill_rect(band, GLASS_SURFACE)
			# Band in Abschnitte teilen, einzelne Büros sind beleuchtet
			var x := 0
			while x < TEX_SIZE:
				var width := rng.randi_range(2, 5) * 16
				if rng.randf() < 0.4:
					var lit := Color(0.75, 0.9, 1.0).lerp(tint, rng.randf() * 0.6) * rng.randf_range(0.5, 0.9)
					var segment := Rect2i(x, band.position.y, mini(width, TEX_SIZE - x), band.size.y)
					albedo.fill_rect(segment, lit)
					emission.fill_rect(segment, lit)
					surface.fill_rect(segment, LIT_SURFACE)
				x += width
			# Fenstersprossen
			for mx in range(0, TEX_SIZE, 16):
				albedo.fill_rect(Rect2i(mx, band.position.y, 2, band.size.y), Color(0.12, 0.12, 0.15))
				emission.fill_rect(Rect2i(mx, band.position.y, 2, band.size.y), Color.BLACK)
				surface.fill_rect(Rect2i(mx, band.position.y, 2, band.size.y), FRAME_SURFACE)
	else:
		albedo.fill(Color(0.2, 0.2, 0.24))
		for cx in CELLS:
			for cy in CELLS:
				var window := Rect2i(cx * CELL + 8, cy * CELL + 9, CELL - 16, CELL - 18)
				if rng.randf() < 0.3:
					# Beleuchtet: warmweiß bis zur Neonfarbe des Gebäudes
					var lit := Color(1.0, 0.85, 0.6).lerp(tint, rng.randf()) * rng.randf_range(0.5, 1.0)
					albedo.fill_rect(window, lit)
					emission.fill_rect(window, lit)
					surface.fill_rect(window, LIT_SURFACE)
				else:
					albedo.fill_rect(window, DARK_GLASS)
					surface.fill_rect(window, GLASS_SURFACE)

	albedo.generate_mipmaps()
	emission.generate_mipmaps()
	surface.generate_mipmaps()
	return [ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(emission), ImageTexture.create_from_image(surface)]


## Geschlossene Platten mit einem schmalen Lichtschlitz je Geschoss (Kaufhaus, Datenspeicher, Club).
## Aus der Entfernung bleibt eine dunkle Masse mit waagerechten Leuchtlinien – der Gegenentwurf zum
## Fensterraster und damit der zweite Umriss, den man ohne Zoom auseinanderhält.
## Der Schlitz liegt auf der Scheibenmitte, weil der Shader dort die Zimmerfarbe abtastet.
static func _facade_panel(albedo: Image, emission: Image, surface: Image, rng: RandomNumberGenerator,
		tint: Color) -> void:
	const TEX := 256
	const CELL := 32
	var plate := Color(0.13, 0.13, 0.155).lerp(tint, 0.12)
	albedo.fill(plate)
	# Plattenfugen: das einzige Raster, das auf 60 Bildpunkten Haushöhe noch als Struktur ankommt
	var seam := plate.darkened(0.45)
	for c in range(0, TEX, CELL):
		albedo.fill_rect(Rect2i(c, 0, 2, TEX), seam)
		albedo.fill_rect(Rect2i(0, c, TEX, 2), seam)
	for cy in TEX / CELL:
		# 4 px = 0,37 m hoch: darunter löst die halbe Renderauflösung eine Linie ohnehin nicht mehr auf
		var slit := Rect2i(0, cy * CELL + 15, TEX, 4)
		albedo.fill_rect(slit, DARK_GLASS)
		surface.fill_rect(slit, GLASS_SURFACE)
		for cx in range(0, TEX, CELL):
			# Knapp die Hälfte brennt: das ist der Nullpunkt, um den der Shader mit signature.x auf- und abregelt
			if rng.randf() < 0.45:
				var lit := Color(0.85, 0.92, 1.0).lerp(tint, rng.randf() * 0.7) * rng.randf_range(0.55, 1.0)
				var segment := Rect2i(cx, slit.position.y, CELL, slit.size.y)
				albedo.fill_rect(segment, lit)
				emission.fill_rect(segment, lit)
				surface.fill_rect(segment, LIT_SURFACE)


## Ruhiges, gleichmäßiges Fensterraster (Klinik, Wohnsilo): jedes Fenster gleich groß, jedes zweite an.
## Die Neonfarbe bleibt hier absichtlich draußen – Farbton und Anteil setzt der Shader über signature,
## sonst wäre die Klinik nicht das eine Haus ohne Neon.
static func _facade_grid(albedo: Image, emission: Image, surface: Image, rng: RandomNumberGenerator,
		tint: Color) -> void:
	const TEX := 256
	const CELL := 32
	var wall := Color(0.21, 0.21, 0.25).lerp(tint, 0.1)
	albedo.fill(wall)
	for cy in TEX / CELL:
		# Geschossband unter jeder Fensterreihe: gibt dem Raster eine Waagerechte, ohne zu leuchten
		albedo.fill_rect(Rect2i(0, cy * CELL + CELL - 5, TEX, 2), wall.lightened(0.12))
		for cx in TEX / CELL:
			var window := Rect2i(cx * CELL + 7, cy * CELL + 8, CELL - 14, CELL - 16)
			if rng.randf() < 0.5:
				# Neutrales Zimmerlicht, nur ungleich hell – die Farbe kommt aus signature.y
				var v := rng.randf_range(0.55, 0.95)
				var lit := Color(v, v * 0.97, v * 0.94)
				albedo.fill_rect(window, lit)
				emission.fill_rect(window, lit)
				surface.fill_rect(window, LIT_SURFACE)
			else:
				albedo.fill_rect(window, DARK_GLASS)
				surface.fill_rect(window, GLASS_SURFACE)


## Weicher Kreis mit radialem Alpha-Verlauf (für Dampf-Partikel).
## --- INNENRAUM-OBERFLÄCHEN ---------------------------------------------------------------------------
## Nahtlose Graustufen-Muster, die als Albedo-Textur ÜBER die Grundfarbe gelegt werden (StandardMaterial3D
## multipliziert beides). Sie liegen deshalb dicht unter 1,0 und dunkeln nur ab: Fugen, Korn, Maserung.
## WARUM: Draußen haben Fassade und Straße Textur (facade.gdshader, street_surface.gdshader), drinnen war
## alles flächige Einfarbe – die Etage war die einzige strukturlose Fläche im Bild, und der Paletten-Shader
## machte daraus Dither-Rauschen. 256 Punkte auf zwei Meter Welt (Config.INTERIOR_TEXTURE_SCALE) sind
## 7,8 mm je Punkt; Fugen sind deshalb DREI Punkte breit, sonst fallen sie aus 12–35 m unter die Bildpunktgröße.
## Gebaut wird über PackedByteArray statt set_pixel: 65.536 Punkte je Muster sind sonst spürbar.
const SURFACE_TILE := "tile"          # Fliesen mit Fugen: Büro, Labor, Klinik, Laden
const SURFACE_CONCRETE := "concrete"  # Estrich mit Plattenstößen: Lager, Serverhalle
const SURFACE_CARPET := "carpet"      # feines Gewebe: Wohnung, Bar, Club, Teppiche
const SURFACE_WOOD := "wood"          # Dielen mit Maserung
const SURFACE_PANEL := "panel"        # Wandpaneele mit waagerechter Fuge
## BODENZONEN (Config.INTERIOR_FLOOR_ZONES). Der Boden war je Raum EIN Ton über die ganze Etage – draußen
## hat die Straße Pfützen und Abrieb, innen gab es nichts dergleichen.
const SURFACE_STRIPE := "stripe"      # Warnstreifen diagonal: Lager, Serverhalle, Laderampen
const SURFACE_SCUFF := "scuff"        # Abrieb und Schmutz: vor Türen, unter Regalen
const SURFACE_KINDS := [SURFACE_TILE, SURFACE_CONCRETE, SURFACE_CARPET, SURFACE_WOOD, SURFACE_PANEL,
	SURFACE_STRIPE, SURFACE_SCUFF]


static func interior_surface(kind: String, tex_seed := 7411) -> ImageTexture:
	const SIZE := 256
	var noise := FastNoiseLite.new()
	noise.seed = tex_seed
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.frequency = 0.25
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	var grain_img := noise.get_seamless_image(SIZE, SIZE)
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	for y in SIZE:
		for x in SIZE:
			var g := grain_img.get_pixel(x, y).r
			var v := 0.96 + (g - 0.5) * 0.10
			match kind:
				SURFACE_TILE:
					# 4 x 4 Fliesen je Kachel, bei Kachelbreite 2 m also 0,5 m je Fliese
					v = 0.94 + (_cell_noise(x / 64, y / 64, tex_seed) - 0.5) * 0.10 + (g - 0.5) * 0.05
					if x % 64 < 3 or y % 64 < 3:
						v *= 0.70      # Fuge
					elif x % 64 < 5 or y % 64 < 5:
						v *= 0.88      # Fase zur Fuge hin
				SURFACE_CONCRETE:
					v = 0.90 + (g - 0.5) * 0.24
					if x % 128 < 2 or y % 128 < 2:
						v *= 0.80      # Plattenstoß alle 1 m
				SURFACE_CARPET:
					var weave := 0.035 if (x / 2 + y / 2) % 2 == 0 else -0.035
					v = 0.95 + (g - 0.5) * 0.14 + weave
				SURFACE_WOOD:
					# Dielen 32 Punkte breit (0,25 m), Maserung längs
					var plank := y / 32
					var streak := sin(float(x) * 0.35 + float(plank) * 2.7) * 0.5 + 0.5
					v = 0.93 + (_cell_noise(0, plank, tex_seed) - 0.5) * 0.12 + (g - 0.5) * 0.08 - streak * 0.05
					if y % 32 < 2:
						v *= 0.72      # Fuge zwischen zwei Dielen
				SURFACE_PANEL:
					v = 0.96 + (g - 0.5) * 0.08
					if y % 64 < 3:
						v *= 0.78      # waagerechte Paneelfuge alle 0,5 m
					elif x % 128 < 2:
						v *= 0.88      # senkrechter Stoß alle 1 m
				SURFACE_STRIPE:
					# Diagonale Warnstreifen, 32 Punkte Teilung. Die Karte wird mit der Grundfarbe
					# MULTIPLIZIERT: helle Streifen lassen das Ocker durch, dunkle machen daraus Schwarz.
					# Der Abrieb (nicht auf jedem Streifen gleich) nimmt dem Muster das Aufgedruckte.
					var band := (x + y) % 64
					v = 1.0 if band < 32 else 0.16
					v *= 0.88 + (g - 0.5) * 0.30
				SURFACE_SCUFF:
					# Fleckig, nach außen auslaufend: zwei Rauschlagen, damit weder Raster noch Kachelkante
					# zu sehen ist. Nie ganz dunkel – es ist Schmutz auf dem Boden, kein Loch.
					v = 0.72 + (g - 0.5) * 0.55 + (_cell_noise(x / 16, y / 16, tex_seed + 31) - 0.5) * 0.35
					v = clampf(v, 0.35, 1.05)
			var b := int(clampf(v, 0.04, 1.0) * 255.0)
			var o := (y * SIZE + x) * 3
			data[o] = b
			data[o + 1] = b
			data[o + 2] = b
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Fester Zufallswert je Zelle (Fliesen- und Dielenton). Ohne RNG-Zustand, damit die Textur bei jedem
## Start dieselbe ist und kein Wurf der Stadt verschoben wird.
static func _cell_noise(cx: int, cy: int, salt: int) -> float:
	var n: int = (cx * 374761393 + cy * 668265263 + salt * 1274126177) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0


static func soft_circle() -> GradientTexture2D:
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 1.0])
	falloff.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = falloff
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
