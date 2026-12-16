// reflection_sky.gdshader – Neon-Skyline als SPIEGELQUELLE. Der Himmel wird bei dieser Kamera (50 Grad nach
// unten) nie direkt gesehen; er dient nur als Radiance-Map für Reflexionen (Environment.reflected_light_source).
//
// WARUM: SSR findet auf der Straße fast nie etwas – der Spiegelstrahl einer Bodenfläche geht mit ~50 Grad nach
// oben aus dem Bild, der Fallback war die fast schwarze Hintergrundfarbe. Pfützen waren deshalb schwarze
// Löcher, obwohl street_surface.gdshader Rauheit 0,03 und Wellen liefert. Jetzt spiegeln sie diese Skyline.
//
// FOLGE FÜR DEN INHALT: Der Spiegelstrahl kommt bei ~50 Grad ELEVATION an. Eine Skyline nur am Horizont
// würde nie gespiegelt – die Türme reichen deshalb bis hoch in den Himmel, und darüber hängt eine von
// unten angestrahlte Wolkendecke. Einmalig in eine 128er-Radiance-Map gerendert (Sky.PROCESS_MODE_QUALITY),
// kostet danach nichts.
shader_type sky;

uniform float brightness = 1.0;

const vec3 NEON[6] = vec3[](vec3(0.0, 0.85, 1.0), vec3(1.0, 0.2, 0.7), vec3(0.6, 0.3, 1.0),
	vec3(1.0, 0.55, 0.1), vec3(0.2, 1.0, 0.5), vec3(1.0, 0.3, 0.3));

float sky_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sky_hash(i), sky_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(sky_hash(i + vec2(0.0, 1.0)), sky_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float v = d.y;                                       // -1 unten, 0 Horizont, 1 Zenit
	float u = (atan(d.x, d.z) / 6.28318 + 0.5) * 48.0;   // 48 Türme rundum
	float column = floor(u);
	float x = fract(u);
	vec3 neon = NEON[int(sky_hash(vec2(column, 7.0)) * 6.0)];

	// Himmel: dunkles Violett, am Horizont der Lichtschein der Stadt
	vec3 col = mix(vec3(0.12, 0.06, 0.20), vec3(0.03, 0.02, 0.06), clamp(v * 1.4, 0.0, 1.0));
	col += neon * 0.30 * exp(-max(v, 0.0) * 4.0);

	// Wolkendecke, von unten in Magenta und Cyan angestrahlt – das ist, was die Pfützen meistens sehen
	float cloud = sky_noise(vec2(u * 0.35, v * 6.0)) * 0.6 + sky_noise(vec2(u * 1.1, v * 18.0)) * 0.4;
	vec3 glow = mix(vec3(1.0, 0.25, 0.6), vec3(0.2, 0.75, 1.0), sky_noise(vec2(u * 0.12, v * 2.0)));
	col += glow * smoothstep(0.38, 0.75, cloud) * 0.45 * (1.0 - v * 0.7);

	// Megatürme bis hoch in den Himmel, Fensterraster und Leuchtbänder
	float height = 0.15 + sky_hash(vec2(column, 3.0)) * 0.75;
	if (v < 0.0) {
		col = vec3(0.01, 0.01, 0.02) + neon * 0.15 * exp(v * 6.0);
	} else if (v < height && x > 0.06 && x < 0.94) {
		col = vec3(0.04, 0.035, 0.07) + neon * 0.04;
		vec2 cell = vec2(floor(x * 10.0), floor(v * 90.0));
		vec2 f = vec2(fract(x * 10.0), fract(v * 90.0));
		float window = step(0.25, f.x) * step(f.x, 0.8) * step(0.3, f.y) * step(f.y, 0.75);
		float lit = step(0.4, sky_hash(cell + column * 13.0));
		vec3 warm = mix(vec3(1.0, 0.8, 0.55), neon, sky_hash(cell + 91.0));
		col += warm * window * lit * 1.6;
		for (int i = 0; i < 3; i++) {
			float band_v = height * (0.25 + 0.3 * float(i)) + sky_hash(vec2(column, 20.0 + float(i))) * 0.05;
			float band = step(band_v, v) * step(v, band_v + 0.014);
			col += NEON[int(sky_hash(vec2(column, 30.0 + float(i))) * 6.0)] * band * 4.0;
		}
	}
	COLOR = col * brightness;
}
