// park_path.gdshader – KIESPLATTEN-WEGE des Zentralparks (scripts/world/landmarks/park.gd, _build_ground).
// Vorher ein glattes, hell-beiges Band mit etwas Eigenleuchten; aus 22–45 m las es sich als Papierstreifen auf dem
// Rasen. Jetzt ein Plattenbelag, komplett in WELTKOORDINATEN gezeichnet (das Wege-Mesh hat keine UVs, und seine
// Teile – Teichplatz, Rundweg, Achsen, Diagonale, Ausgänge – ÜBERLAPPEN auf gleicher Höhe: weil Platten, Fugen
// und Pfützen nur aus der Weltposition kommen, sind die Überlappungen pixelgleich; kein Alpha, kein Screen-Trick):
//   PLATTEN   – 0,9-m-Raster mit 6-cm-Fuge (35 % dunkler), Ton je Platte ±8 % per Hash. 0,6 m/4 cm wären aus 35 m
//               (≈8 cm je Pixel) ein halbes Pixel und nach der Ausblendung unsichtbar; so liest das Raster bei 22–45 m.
//               Fugen unter ~2 px blenden per fwidth zum Mittelton aus (Vorlage landmark_casino_tiles) – kein Moiré.
//   KIESKORN  – feines Wertrauschen (25 cm) nur als Rauheit ±0,08 und Albedo ±3 %: Struktur für das Glanzlicht,
//               kein Farbkontrast (alles unter 40 cm dithert die Palette sonst zu Mus).
//   PFÜTZEN   – aus zwei gegeneinander verdrehten Rauschoktaven (2,8 m / 1,7 m) mit Schwelle über wetness: weiche,
//               runde Linsen von 1–3 m. Eine Oktave (1,5 m) mit harter Schwelle gab Kleckse mit geraden Kanten und
//               T-Formen (das Wertrausch-Gitter) und bei Regen 15 % Fläche – der Platz sah aus wie Tarnmuster.
//               Deckung jetzt ~2,5 % bei wetness 0,6 und ~5 % bei 1,0 (über die Rauschverteilung gerechnet), Rand
//               30–40 cm weich. In der Pfütze: spiegelglatt (Rauheit 0,06, Specular 0,9 wie die Straße), nur 22 %
//               dunkler und ein Hauch Himmelston, damit sie als Wasser liest, nicht als Ölfleck – und die Wellen-
//               Normalen der Straße (street_ripple/street_rain_ring aus street_surface.gdshader kopiert), damit
//               Laternen- und SSR-Spiegelung darin zerlaufen.
//   EMISSION  – trockene Albedo × 0,16 (wie das alte Wegmaterial), in Pfützen halb; hält die Wege im Mondlicht hell,
//               ohne dass die Pfützen in die Navy-Stufe der Palette fallen.
// WETTER: wetness (0..1) und rain_ripples (0..1) sind die Stadt-Konvention; MaterialLibrary.register_weather
// (Paket roof-plates) setzt sie mit dem Wetter (Straße läuft zwischen 0,22 und 1,0), park.gd hängt das Material
// dort nur hinter has_method an. Ohne Registry blieben die Wege statisch bei 0,6 (nächtlich-feucht).
shader_type spatial;
render_mode specular_toon, cull_back;  // weiches Licht, nur die Glanzlichter bleiben gestuft

#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

uniform vec3 base_color : source_color = vec3(0.70, 0.64, 0.60);   // heller, warmer Kiesbeton
uniform vec3 puddle_sky : source_color = vec3(0.40, 0.38, 0.55);   // Himmelston, den eine Pfütze spiegelt
uniform float slab_size = 0.9;           // Plattenraster in Metern
uniform float joint_width = 0.06;        // Fuge in Metern
uniform float self_glow = 0.16;          // Eigenleuchten × Albedo (≈ 0.11)
uniform float wetness = 0.6;             // 0 = staubtrocken, 1 = nach kräftigem Regen (Wetter-Konvention)
uniform float rain_ripples = 0.0;        // Stärke der Einschlagringe in den Pfützen

varying vec3 world_pos;


void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}


// Hash und Wertrauschen wie in landmark_arena_floor.gdshader – Eingaben klein halten (p / Zellgröße).
float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Dreht einen 2D-Vektor um einen festen Winkel (Kosinus/Sinus vorberechnet): Die zwei Pfützen-Oktaven liegen auf
// verschieden verdrehten Gittern, sonst folgen die Pfützenränder den Gitterachsen (gerade Kanten, T-Formen).
vec2 rotate2(vec2 p, float c, float s) {
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Steigung eines ruhigen Wellenfeldes (drei schräge Wellenzüge) – wörtlich aus street_surface.gdshader.
vec2 street_ripple(vec2 p, float t) {
	vec2 k1 = vec2(3.1, 1.7);
	vec2 k2 = vec2(-1.9, 3.4);
	vec2 k3 = vec2(5.3, -4.1);
	return k1 * cos(dot(p, k1) * 0.35 + t * 1.7) * 0.012
		+ k2 * cos(dot(p, k2) * 0.5 + t * 1.3) * 0.009
		+ k3 * cos(dot(p, k3) * 0.8 + t * 2.6) * 0.004;
}

// Einschlagringe der Regentropfen: je Zelle ein Tropfen, der Ring läuft nach außen und verklingt.
vec2 street_rain_ring(vec2 p, float t) {
	vec2 grid = p * 2.2;
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float r = length(f) + 0.0001;
	float phase = fract(t * 0.8 + hash21(cell) * 7.13);
	float wave = sin((r - phase * 0.5) * 55.0) * exp(-r * 7.0) * (1.0 - phase);
	return (f / r) * wave * 0.05;
}


void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;

	// ---- Platten mit Fuge: Fugenbreite in Plattenanteilen, unter ~2 px zum Mittelton (Fugenanteil 2 w) ----
	vec2 tile = p / slab_size;
	vec2 f = fract(tile);
	float w = joint_width / slab_size;
	float joint = max(step(f.x, w), step(f.y, w));
	float footprint = max(fwidth(tile.x), fwidth(tile.y));
	joint = mix(joint, 2.0 * w, clamp(2.0 * footprint / w - 1.0, 0.0, 1.0));
	float tone = hash21(floor(tile)) * 0.16 - 0.08;              // ±8 % je Platte

	// ---- Kieskorn: nur Rauheit und ein Hauch Albedo ----
	float grain = noise21(p * 4.0);
	vec3 col = base_color * (1.0 + tone) * (0.97 + 0.06 * grain);
	col = mix(col, col * 0.65, joint);
	float rough = 0.82 + (grain - 0.5) * 0.16;
	float spec = 0.3;

	// ---- Nässe: leichter Film auf dem ganzen Belag, wenige weiche Pfützenlinsen in den Senken ----
	vec3 col_dry = col;
	col *= mix(1.0, 0.88, wetness);
	rough = mix(rough, rough - 0.15, wetness);
	// zwei verdrehte Oktaven; Schwelle wandert mit der Nässe (Deckung ~2,5 % bei 0,6, ~5 % bei 1,0), Übergang
	// 0,12 im Rauschwert = weicher Rand von 30–40 cm statt harter Klecks-Kante
	float n_low = 0.6 * noise21(rotate2(p, 0.8192, 0.5736) / 2.8 + 7.3)
		+ 0.4 * noise21(rotate2(p, 0.6157, -0.7880) / 1.7 + 3.1);
	float puddle = smoothstep(0.80 - 0.10 * wetness, 0.92 - 0.10 * wetness, n_low) * step(0.45, wetness);
	if (puddle > 0.001) {
		col = mix(col, col * 0.78, puddle);                  // etwas dunkler, nicht schwarz
		col = mix(col, puddle_sky, 0.25 * puddle);          // Hauch Himmel: Wasser, nicht Öl
		rough = mix(rough, 0.06, puddle);
		spec = mix(spec, 0.9, puddle);
		vec2 grad = street_ripple(p, TIME);
		if (rain_ripples > 0.01) {
			grad += street_rain_ring(p, TIME) * rain_ripples;
		}
		grad *= puddle;
		vec3 shaped = normalize(vec3(-grad.x, 1.0, -grad.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = spec;
	EMISSION = col_dry * self_glow * (1.0 - 0.5 * puddle);
}
