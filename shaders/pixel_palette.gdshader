// pixel_palette.gdshader – Letzter Bildschritt auf dem hochskalierten Pixel-Bild (SubViewportContainer):
// Farbstimmung, Vignette, Farbsaum an den Rändern, Filmkorn und Reduktion auf eine feste
// Cyberpunk-Palette mit Ordered Dithering. Läuft nach Tonemapping und Glow, also auf den
// endgültigen Farben – die Palette wird dadurch exakt getroffen.
shader_type canvas_item;

uniform float palette_mix = 1.0;          // 0 = Originalfarben, 1 = volle Palette
uniform float dither_spread = 0.09;       // Stärke des Bayer-Versatzes vor der Farbsuche
uniform float vignette = 0.45;
uniform float chromatic_aberration = 1.5; // Versatz in Pixeln am Bildrand
uniform float grain = 0.035;
uniform vec3 shadow_tint : source_color = vec3(0.02, 0.05, 0.07);    // Schatten Richtung Petrol
uniform vec3 highlight_tint : source_color = vec3(0.10, 0.02, 0.06); // Lichter Richtung Magenta
uniform float grade_strength = 1.0;
uniform float highlight_knee = 0.72;     // ab dieser Helligkeit rollen die Lichter weich ab (1 = aus)
uniform float highlight_dither = 2.5;    // Dither-Versatz in den Lichtern (bricht weiße Flächen auf)

const int PALETTE_SIZE = 40;
// sRGB-Farben: Dunkeltöne, Blau, Cyan, Grün, Magenta, Rot/Orange, Gelb, Haut, Graustufen
const vec3 PALETTE[PALETTE_SIZE] = vec3[](
	vec3(0.027, 0.024, 0.051), vec3(0.071, 0.059, 0.122), vec3(0.110, 0.090, 0.200), vec3(0.165, 0.133, 0.278),
	vec3(0.231, 0.184, 0.369), vec3(0.063, 0.125, 0.180), vec3(0.090, 0.204, 0.286), vec3(0.122, 0.290, 0.369),
	vec3(0.145, 0.192, 0.478), vec3(0.212, 0.318, 0.722), vec3(0.310, 0.494, 0.910), vec3(0.498, 0.698, 1.000),
	vec3(0.106, 0.435, 0.525), vec3(0.157, 0.659, 0.722), vec3(0.310, 0.878, 0.902), vec3(0.690, 0.984, 1.000),
	vec3(0.114, 0.353, 0.271), vec3(0.184, 0.580, 0.388), vec3(0.373, 0.827, 0.541), vec3(0.714, 0.961, 0.627),
	vec3(0.353, 0.102, 0.369), vec3(0.604, 0.165, 0.541), vec3(0.878, 0.294, 0.690), vec3(1.000, 0.561, 0.839),
	vec3(0.431, 0.102, 0.165), vec3(0.722, 0.157, 0.235), vec3(1.000, 0.302, 0.302), vec3(1.000, 0.541, 0.239),
	vec3(0.780, 0.604, 0.180), vec3(1.000, 0.824, 0.290), vec3(1.000, 0.953, 0.659), vec3(0.290, 0.176, 0.165),
	vec3(0.541, 0.353, 0.267), vec3(0.816, 0.573, 0.455), vec3(0.949, 0.780, 0.651), vec3(0.294, 0.290, 0.400),
	vec3(0.435, 0.435, 0.561), vec3(0.616, 0.608, 0.722), vec3(0.812, 0.804, 0.902), vec3(1.000, 1.000, 1.000));

const float BAYER[16] = float[](
	 0.0,  8.0,  2.0, 10.0,
	12.0,  4.0, 14.0,  6.0,
	 3.0, 11.0,  1.0,  9.0,
	15.0,  7.0, 13.0,  5.0);

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// Oklab: wahrnehmungsnaher Farbraum, damit "nächste Farbe" auch für das Auge die nächste ist
vec3 linear_to_oklab(vec3 c) {
	float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
	float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
	float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
	l = pow(max(l, 0.0), 1.0 / 3.0);
	m = pow(max(m, 0.0), 1.0 / 3.0);
	s = pow(max(s, 0.0), 1.0 / 3.0);
	return vec3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// Auf die Mitte des Render-Pixels einrasten -> alle Effekte bleiben im Pixelraster
	vec2 texel_size = TEXTURE_PIXEL_SIZE;
	vec2 texel = floor(UV / texel_size);
	vec2 uv = (texel + 0.5) * texel_size;
	vec2 from_center = uv - 0.5;

	// Farbsaum: Rot und Blau zum Rand hin um ganze Pixel verschoben
	vec2 shift = round(from_center * dot(from_center, from_center) * 4.0 * chromatic_aberration) * texel_size;
	vec3 col = vec3(
		texture(TEXTURE, uv + shift).r,
		texture(TEXTURE, uv).g,
		texture(TEXTURE, uv - shift).b);

	// Farbstimmung: dunkle Bereiche kühl-petrol, helle Bereiche warm-magenta
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col += shadow_tint * pow(1.0 - lum, 3.0) * grade_strength;
	col += highlight_tint * lum * lum * grade_strength;

	// Vignette
	vec2 aspect = vec2(texel_size.y / texel_size.x, 1.0);
	col *= 1.0 - vignette * smoothstep(0.35, 0.85, length(from_center * aspect));

	// Filmkorn, ändert sich 12x pro Sekunde
	col += (hash21(texel + floor(TIME * 12.0) * vec2(17.0, 31.0)) - 0.5) * grain;
	col = clamp(col, 0.0, 1.0);

	// Lichter weich abrollen statt abschneiden: Leuchtschilder kommen aus dem Tonemapping fast weiß
	// heraus, und die Palette macht daraus reines Weiß. Die Helligkeit oberhalb des Knies wird
	// zusammengeschoben und die verbliebene Farbigkeit verstärkt -> Leuchtkerne bleiben farbig.
	float bright = dot(col, vec3(0.299, 0.587, 0.114));
	float over = max(bright - highlight_knee, 0.0) / max(1.0 - highlight_knee, 0.001);
	if (over > 0.0) {
		float rolled = highlight_knee + (1.0 - highlight_knee) * over / (1.0 + over);
		col = clamp(vec3(rolled) + (col - vec3(bright)) * (1.0 + 0.6 * over), 0.0, 1.0);
	}

	if (palette_mix > 0.0) {
		ivec2 p = ivec2(mod(texel, 4.0));
		float threshold = (BAYER[p.y * 4 + p.x] + 0.5) / 16.0 - 0.5;
		// In den Lichtern stärker dithern, sonst bleibt eine glatte weiße Fläche ohne Pixelstruktur
		float spread = dither_spread * (1.0 + (highlight_dither - 1.0) * over);
		vec3 target = linear_to_oklab(srgb_to_linear(clamp(col + threshold * spread, 0.0, 1.0)));
		vec3 best = col;
		float best_distance = 1e9;
		for (int i = 0; i < PALETTE_SIZE; i++) {
			vec3 lab = linear_to_oklab(srgb_to_linear(PALETTE[i]));
			vec3 d = lab - target;
			float dist = d.x * d.x * 1.2 + d.y * d.y + d.z * d.z;  // Helligkeit etwas stärker gewichtet
			if (dist < best_distance) {
				best_distance = dist;
				best = PALETTE[i];
			}
		}
		col = mix(col, best, palette_mix);
	}
	COLOR = vec4(col, 1.0);
}
