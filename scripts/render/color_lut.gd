extends RefCounted
## color_lut.gd – Teal-Orange-Farbkurve als 3D-Nachschlagetabelle (Environment.adjustment_color_correction).
## Läuft nach Tonemapping und Glow, VOR dem Paletten-Shader: Schatten ziehen nach Petrol/Teal, Lichter nach
## Orange, dazu eine leichte S-Kurve und etwas mehr Sättigung. Das ist der klassische Kino-Kontrast, den die
## zwei Tönungen des Paletten-Shaders (Schatten Petrol, Lichter Magenta) allein nicht hergeben – vor allem
## nimmt die warme Lichterseite dem Bild den blauen Einheitston.
## strength 0 = Identität (Bild unverändert), 1 = volle Kurve. 32³ Einträge, einmal beim Start gerechnet (~33k Pixel).

const SIZE := 32

const TEAL := Vector3(-0.04, 0.10, 0.14)      # Schattenversatz
const ORANGE := Vector3(0.16, 0.06, -0.10)    # Lichterversatz


static func build(strength: float) -> ImageTexture3D:
	var layers: Array[Image] = []
	var last := float(SIZE - 1)
	for b in SIZE:
		var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for g in SIZE:
			for r in SIZE:
				var c := Vector3(float(r) / last, float(g) / last, float(b) / last)
				var out := c.lerp(_grade(c), strength)
				img.set_pixel(r, g, Color(out.x, out.y, out.z))
		layers.append(img)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, layers)
	return tex


static func _grade(c: Vector3) -> Vector3:
	var lum := c.dot(Vector3(0.299, 0.587, 0.114))
	# Split-Toning: Schatten kühl, Lichter warm; die Mitten bleiben, wo sie sind
	var shadow_w := pow(1.0 - lum, 2.2)
	var high_w := pow(lum, 1.6)
	var out := c + TEAL * shadow_w * 0.8 + ORANGE * high_w * 0.9
	# Leichte S-Kurve: Schatten etwas satter, Lichter etwas offener
	var curve := Vector3(_s(out.x), _s(out.y), _s(out.z))
	out = out.lerp(curve, 0.5)
	# Sättigung +10 %
	var grey := out.dot(Vector3(0.299, 0.587, 0.114))
	out = Vector3(grey, grey, grey).lerp(out, 1.10)
	return out.clamp(Vector3.ZERO, Vector3.ONE)


static func _s(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
