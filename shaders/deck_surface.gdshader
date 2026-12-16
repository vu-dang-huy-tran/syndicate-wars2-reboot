// deck_surface.gdshader – BEGEHBARES DACHDECK (scripts/world/rooftop.gd): der Anti-Rutsch-Belag auf der Dachplatte,
// zu sehen, sobald die Agenten ein Dach betreten (Zoom 20–35 m, Kamera 50° von oben, halbe Auflösung: ein
// Bildpunkt sind 6–9 cm – alles Feinere als ~20 cm wäre in der Palette nur Flimmern).
// Was der Spieler sieht, Schicht für Schicht – und warum es die Schicht gibt:
//   PLATTEN       1-m-Raster aus Deckplatten mit HELLEN Fugen (6 cm, mindestens 1,5 Bildpunkte breit). Hell statt
//                 dunkel, weil eine dunkle 1-px-Linie im Dither zu Rauschen zerfällt – eine helle bleibt eine Linie.
//                 Jede Platte hat ihren eigenen Ton (±10 %), darauf ein grobes Korn von 0,4 m (±8 %) als Anti-Rutsch-
//                 Struktur. Das Raster beginnt an der Deckkante (lokale Koordinaten): Die Fugen laufen parallel zur
//                 Brüstung wie bei einem verlegten Belag. Aus der Ferne blenden sie zum Mittelton aus (kein Moiré).
//   WARNSTREIFEN  gelb-dunkel schraffiertes Band 0,45–0,85 m vor der Brüstung (Segmente 35/25 cm entlang der Kante).
//                 Ein durchgehender gelber Rahmen sah zusammen mit dem Handlauf-Licht wieder aus wie ein "Becken mit
//                 Lichtkante" – die Schraffur bricht den Rahmen. Matt und flächig: Emission 0.5, kein Neon. Der
//                 Streifen ändert nur Farbe und Leuchten – Nässe und Pfützen laufen darüber hinweg (nasse Farbe spiegelt).
//   SAUM          kühler Schein (edge_color, die Farbe der Leuchtkante am Handlauf) direkt an der Brüstung, zwischen
//                 Brüstung und Streifen: das Licht des Handlaufs fällt auf den Boden. Nie über die gelben Segmente
//                 (Blau auf Gelb wird in der 40-Farben-Palette grau).
//   PFÜTZEN       Wertrauschen in Weltkoordinaten (Zellen ~2,5 m, je Haus andere), die Schwelle wandert mit der Nässe:
//                 unter wetness 0,2 keine Pfütze, bei 1,0 rund 15 % der Fläche (ein Dach entwässert, anders als die
//                 Straße). In der Pfütze wird der Belag dunkel und glatt, die Normale bekommt Wellen und Regenringe
//                 (Kopie aus street_surface), und der Brüstungssaum reicht weiter und heller hinein: das ist die
//                 NACHGEBAUTE Spiegelung der Leuchtkante – die echte (SSR) gäbe es nur an der kamerafernen Seite.
//   EIGENLEUCHTEN self_glow × Albedo, damit das dunkle Deck nachts nicht als Loch liest (Regel für dunkle Flächen).
// Seiten- und Unterseite der 4-cm-Platte: nur base_color, keine Struktur (davon ist nichts zu sehen).
// Koordinaten: Weltposition (MODEL_MATRIX) für Korn und Pfützen; lokale VERTEX.xz für alles, was den Deckrand
// braucht – das Deck ist eine zentrierte, unverdrehte BoxMesh, deck_half = halbe Kantenlängen (rooftop.gd setzt sie).
// Emission überall ≤ 0.5: Streifen 0.5, Saum 0.15 trocken / 0.45 in der Pfütze, Eigenleuchten ~0.08.
// wetness / rain_ripples: die Wetter-Uniforms (rooftop.gd übernimmt beim Bau den Stand der Straße, weather.gd
// zieht über die Registry der Materialbibliothek nach, sobald es sie gibt).
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie street_surface)

#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)

uniform vec3 base_color : source_color = vec3(0.27, 0.29, 0.35);   // Deckbelag (rooftop.gd DECK_COLOR)
uniform vec2 deck_half = vec2(3.0, 3.0);                             // halbe Kantenlängen der Deckplatte (x, z)
uniform vec3 stripe_color : source_color = vec3(0.85, 0.75, 0.2);  // Warnstreifen
uniform vec3 edge_color : source_color = vec3(0.55, 0.85, 1.0);    // Brüstungssaum (Farbe der Leuchtkante)
uniform float stripe_glow = 0.5;                                     // Emission der gelben Segmente (matt, Fläche)
uniform float self_glow = 0.25;                                      // Eigenleuchten × Albedo
uniform float wetness : hint_range(0.0, 1.0) = 0.6;                  // 0 = trocken, 1 = nach kräftigem Regen
uniform float rain_ripples : hint_range(0.0, 1.0) = 0.0;             // Stärke der Einschlagringe in den Pfützen

const float PLATE = 1.0;          // Plattenmaß in Metern
const float JOINT = 0.06;         // Fugenbreite in Metern (mindestens; sonst 1,5 Bildpunkte)
const float STRIPE_FROM = 0.45;   // Warnstreifen: Abstand von der Brüstung ...
const float STRIPE_TO = 0.85;     // ... bis hierhin
const float DASH = 0.6;           // Periode der Schraffur entlang der Kante (35 cm gelb, 25 cm dunkel)
const float DASH_ON = 0.58;       // gelber Anteil je Periode

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 local_xz;    // Position auf der Deckplatte, Ursprung = Deckmitte
varying vec2 seed_xz;     // Ursprung des Decks in der Welt: je Haus ein anderes Plattenmuster

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_xz = VERTEX.xz;
	seed_xz = MODEL_MATRIX[3].xz;
}

float deck_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Wertrauschen (wie landmark_arena_floor.noise21): weiche Blasen mit Periode 1 in p
float deck_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(deck_hash(i), deck_hash(i + vec2(1.0, 0.0)), f.x),
		mix(deck_hash(i + vec2(0.0, 1.0)), deck_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Steigung eines ruhigen Wellenfeldes (drei schräge Wellenzüge) – Kopie von street_surface.street_ripple,
// direkt als Ableitung hingeschrieben (billiger als Differenzen aus vier Abtastungen).
vec2 deck_ripple(vec2 p, float t) {
	vec2 k1 = vec2(3.1, 1.7);
	vec2 k2 = vec2(-1.9, 3.4);
	vec2 k3 = vec2(5.3, -4.1);
	return k1 * cos(dot(p, k1) * 0.35 + t * 1.7) * 0.012
		+ k2 * cos(dot(p, k2) * 0.5 + t * 1.3) * 0.009
		+ k3 * cos(dot(p, k3) * 0.8 + t * 2.6) * 0.004;
}

// Einschlagringe der Regentropfen (Kopie von street_surface.street_rain_ring): je Zelle ein Tropfen,
// der Ring läuft nach außen und verklingt.
vec2 deck_rain_ring(vec2 p, float t) {
	vec2 grid = p * 2.2;
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float r = length(f) + 0.0001;
	float phase = fract(t * 0.8 + deck_hash(cell) * 7.13);
	float wave = sin((r - phase * 0.5) * 55.0) * exp(-r * 7.0) * (1.0 - phase);
	return (f / r) * wave * 0.05;
}

void fragment() {
	// Pixel-Fußabdrücke VOR der Verzweigung (Ableitungen gehören nicht in bedingten Code)
	vec2 fw = fwidth(local_xz);
	vec2 dv = deck_half - abs(local_xz);                    // Abstand zur x- bzw. z-Kante des Decks
	float d = min(dv.x, dv.y);                              // Abstand zur nächsten Brüstung
	float along = dv.x < dv.y ? local_xz.y : local_xz.x;    // Achse parallel zur nächsten Kante
	float d_px = max(fwidth(d), 0.01);
	float along_px = max(fwidth(along), 0.005);

	if (world_normal.y < 0.5) {
		// Seiten- und Unterseite der Platte: nichts zu sehen, nichts zu rechnen
		ALBEDO = base_color;
		ROUGHNESS = 0.9;
		EMISSION = base_color * self_glow;
	} else {
		vec2 p = world_pos.xz;

		// --- Platten: Ton je Zelle, Korn 0,4 m, helle Fugen ---
		vec2 tile = (local_xz + deck_half) / PLATE;
		vec2 f = fract(tile);
		float tone = deck_hash(floor(tile) + seed_xz) * 0.2 - 0.1;
		float grain = deck_noise(p / 0.4 + vec2(7.3, 2.9)) - 0.5;     // -0.5 .. 0.5
		vec3 albedo = base_color * (1.0 + tone + grain * 0.16);
		vec2 w = max(vec2(JOINT), 1.5 * fw) / PLATE;                   // Fugenbreite, mindestens 1,5 Bildpunkte
		vec2 soft = max(fw, vec2(0.002)) / PLATE;                       // Ausblendung über einen Bildpunkt
		vec2 to_joint = min(f, 1.0 - f);
		float joint = max(1.0 - smoothstep(w.x, w.x + soft.x, to_joint.x),
			1.0 - smoothstep(w.y, w.y + soft.y, to_joint.y));
		joint *= 1.0 - smoothstep(0.12, 0.3, max(fw.x, fw.y));       // aus der Ferne: Mittelton statt Gitter
		albedo = mix(albedo, base_color * 1.5, joint);
		vec3 glow_base = albedo;                                        // Eigenleuchten ohne den gelben Streifen

		// --- Pfützen: Maske aus Weltrauschen, Schwelle wandert mit der Nässe ---
		float mask = deck_noise(p / 2.5 + vec2(13.0)) + grain * 0.12;   // das Korn kräuselt die Uferlinie
		float level = wetness * 0.34 - 0.02;
		float dry = smoothstep(level - 0.05, level + 0.05, mask);      // 0 = Pfütze, 1 = trocken
		float puddle = (1.0 - dry) * smoothstep(0.18, 0.28, wetness); // Restfeuchte der Stadt (0,22) macht keine Pfütze
		dry = 1.0 - puddle;

		// --- Warnstreifen: schraffiertes Band vor der Brüstung ---
		float band = smoothstep(STRIPE_FROM - d_px, STRIPE_FROM + d_px, d)
			* (1.0 - smoothstep(STRIPE_TO - d_px, STRIPE_TO + d_px, d));
		float h = fract(along / DASH);
		float sd = h < DASH_ON ? min(h, DASH_ON - h) : -min(h - DASH_ON, 1.0 - h);   // Abstand zur Segmentgrenze
		float dash_px = along_px / DASH;
		float dash = smoothstep(-dash_px, dash_px, sd);
		dash = mix(dash, DASH_ON, clamp(dash_px * 2.5 - 0.5, 0.0, 1.0));   // aus der Ferne Mischton statt Flimmern
		float yellow = band * dash;
		float dark = band * (1.0 - dash);
		albedo = mix(albedo, stripe_color, yellow);
		albedo = mix(albedo, albedo * 0.6, dark);
		vec3 emission = stripe_color * stripe_glow * yellow;

		// --- Nässe: ein Film über allem, Pfützen dunkel und glatt ---
		float film = wetness * 0.4;
		albedo *= mix(1.0, 0.85, film);
		float roughness = mix(0.9, 0.65, film);
		albedo = mix(albedo, albedo * 0.55, puddle);
		roughness = mix(roughness, 0.1, puddle);   // nicht glatter: das Toon-Glanzlicht des Decklichts würde ein Blob
		gr_roof(p, albedo, roughness);             // VERFALL: Tonwolken, Rostfahnen, Moos, Risse

		// --- Brüstungssaum: trocken nur bis zum Streifen, in der Pfütze weiter und heller (nachgebaute Spiegelung)
		float reach = mix(STRIPE_FROM, 1.6, puddle);
		float fall = 1.0 - clamp(d / reach, 0.0, 1.0);
		float seam = mix(0.15, 0.45, puddle) * fall * mix(1.0, fall, puddle);
		emission += edge_color * seam * (1.0 - yellow);

		// --- Eigenleuchten (nicht in der Pfütze – die soll dunkel spiegeln) ---
		emission += glow_base * self_glow * dry;

		// --- Wellen und Regenringe nur auf dem Wasser ---
		if (puddle > 0.01) {
			vec2 grad = deck_ripple(p, TIME);
			if (rain_ripples > 0.01) {
				grad += deck_rain_ring(p, TIME) * rain_ripples;
			}
			grad *= puddle;
			vec3 shaped = normalize(vec3(-grad.x, 1.0, -grad.y));
			NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
		}

		ALBEDO = albedo;
		ROUGHNESS = roughness;
		EMISSION = emission;
	}
}
