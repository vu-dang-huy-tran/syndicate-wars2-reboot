// surgery_tube_housing.gdshader – Deckengehäuse der OP-Röhre im CYBER LAB (scripts/effects/surgery_tube.gd,
// Nutzer 2026-10-12: „beim Upgrade fährt eine Röhre von der Decke herunter“).
// Ein flacher Metallzylinder knapp unter der Decke (Etagenhöhe 3 m, die Schnittkante der Wände liegt bei 1,1 m – das
// Gehäuse hängt also in der „Deckenwelt“ über dem Raum, siehe Config.INTERIOR_CEILING). Von oben (Kamera 40°) sieht man vor
// allem den DECKEL: darauf zeigt ein Lichtbogen den Fortschritt der OP, ein Kranz aus LEDs läuft im Kreis, an der Seite
// blinken weitere LEDs.
// EIN- UND AUSBLENDEN per geordnetem Raster (discard nach Bayer-Matrix) statt Transparenz: Das Gehäuse bleibt im
// undurchsichtigen Durchgang, steht im Tiefenpuffer (der Umriss-Pass zeichnet es mit) und löst sich pixelig auf – passt zum
// Pixel-Look.
// HELLIGKEIT: Nur die LED-Punkte und die Spitze des Bogens liegen über Config.GLOW_THRESHOLD (1,6), alles klein.
// BREITERE RÖHRE (Nutzer 2026-10-13, Gehäuse 0,74 -> 1,12 m Radius): Das Deckelmuster liegt auf denselben ANTEILEN des
// Deckels (deck_scale = Radius / 0,74 – Rillen, Nabe, Bogen, LED-Kranz wachsen mit), die LED-Zahl wächst mit dem Umfang, damit
// ihr Abstand gleich bleibt (Deckel 24 -> 40, Seite 36 -> 60).
// HOCHWERTIGER (Nutzer 2026-10-13: „Das Blau sieht noch etwas BILLIG aus“): dunkleres Gunmetal, und unten an der Seite eine
// schmale LICHTKANTE (lip) – von hier fällt das Licht ins Glas (surgery_tube_glass.gdshader, Licht von oben). Mittelton,
// weit unter der Glow-Schwelle: eine Lichtleiste, kein weißer Ring.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec3 tint = vec3(0.3, 1.0, 0.7);
uniform vec3 magenta = vec3(1.0, 0.32, 0.86);
uniform float fade = 1.0;        // 0 = weg, 1 = ganz da
uniform float led = 0.0;         // LED-Helligkeit 0..1 (Blinken beim Erscheinen)
uniform float chase = 0.0;       // Phase des Lauflichts (läuft hoch)
uniform float progress = 0.0;    // OP-Fortschritt 0..1
uniform float ring_on = 0.0;     // Fortschrittsbogen sichtbar 0..1
uniform float side_radius = 0.72;
uniform float deck_scale = 1.0;  // Gehäuseradius / 0,74 (siehe Kopf, BREITERE RÖHRE)
uniform float lip = 0.0;         // Lichtkante unten an der Seite 0..1 (siehe Kopf, HOCHWERTIGER)
uniform float height = 0.13;     // Gehäusehöhe (surgery_tube.HOUSING_H)

varying vec3 obj;
varying vec3 onrm;

const float BAYER[16] = float[](
	 0.0,  8.0,  2.0, 10.0,
	12.0,  4.0, 14.0,  6.0,
	 3.0, 11.0,  1.0,  9.0,
	15.0,  7.0, 13.0,  5.0);

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	int ix = int(mod(FRAGCOORD.x, 4.0));
	int iy = int(mod(FRAGCOORD.y, 4.0));
	float th = (BAYER[iy * 4 + ix] + 0.5) / 16.0;
	if (th > fade) {
		discard;
	}
	float ang = atan(obj.z, obj.x);
	float a01 = fract(ang / TAU + 0.5);
	float r = length(obj.xz);
	float rn = r / max(deck_scale, 0.01);              // Deckel in Anteilen des ersten Gehäuses (Radius 0,74)
	float rows = max(floor(3.0 * deck_scale + 0.5), 1.0);
	vec3 alb = vec3(0.075, 0.08, 0.088);
	vec3 emi = vec3(0.0);
	if (onrm.y > 0.5) {
		// DECKEL: Rillen, Nabe, Fortschrittsbogen, LED-Kranz
		float groove = (1.0 - smoothstep(0.003, 0.008, abs(rn - 0.66))) + (1.0 - smoothstep(0.003, 0.008, abs(rn - 0.4)));
		alb *= 1.0 - 0.55 * clamp(groove, 0.0, 1.0);
		alb = mix(alb, vec3(0.17, 0.18, 0.19), 1.0 - step(0.13, rn));
		alb = mix(alb, vec3(0.05, 0.05, 0.06), (1.0 - step(0.05, rn)));
		float arc = 1.0 - smoothstep(0.008, 0.016, abs(rn - 0.53));
		float filled = step(a01, progress);
		emi += tint * arc * ring_on * mix(0.1, 1.25, filled);
		float tipd = abs(a01 - progress);
		tipd = min(tipd, 1.0 - tipd) * TAU * 0.53;
		emi += mix(tint, magenta, 0.5) * arc * ring_on * exp(-pow(tipd / 0.035, 2.0)) * 1.4;
		float n_deck = 8.0 * rows;                    // 24 beim ersten Gehäuse
		float k = a01 * n_deck;
		float cell = floor(k);
		float fx = (fract(k) - 0.5) * TAU * 0.6 / n_deck;
		float dotm = 1.0 - smoothstep(0.007, 0.013, length(vec2(fx, rn - 0.6)));
		float on = 0.2 + 0.8 * step(0.66, fract(chase - cell / 8.0));
		emi += tint * dotm * led * on * 1.9;
	} else if (onrm.y > -0.5) {
		// SEITE: eine Reihe LEDs, die abwechselnd blinken
		float n_side = 12.0 * rows;                   // 36 beim ersten Gehäuse
		float k = a01 * n_side;
		float cell = floor(k);
		float fx = (fract(k) - 0.5) * TAU * side_radius / n_side;
		float dotm = 1.0 - smoothstep(0.008, 0.014, length(vec2(fx, obj.y)));
		float on = 0.35 + 0.65 * step(0.5, fract(chase * 0.5 + cell * 0.5));
		emi += tint * dotm * led * on * 2.0;
		alb *= 0.85 + 0.15 * step(0.03, abs(obj.y));
		// Lichtkante: schmales Band ganz unten, kühles Weiß-Türkis im Mittelton
		float band = 1.0 - smoothstep(0.008, 0.014, obj.y + height * 0.5);
		emi += vec3(0.3, 0.6, 0.58) * band * lip;
	}
	ALBEDO = alb;
	METALLIC = 0.7;
	ROUGHNESS = 0.35;
	EMISSION = emi;
}
