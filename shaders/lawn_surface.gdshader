// lawn_surface.gdshader – RASEN des Zentralparks, jeder Grünanlage (block_builder._build_green) und jedes Dachgartens
// (block_builder._hof_dachgarten). Vorher war jede Rasenfläche eine einfarbige grüne Platte; aus der Spielkamera
// (Neigung ~50°, Zoom 20–100 m) las sie sich als flache Tischplatte im dunkelsten Palettengrün. Der Shader baut
// die Fläche aus Schichten auf, alle in WELTKOORDINATEN (keine UVs – die Fächer-, Box- und Kugelmeshes haben keine
// brauchbaren), damit Rasenfläche und die fünf halb eingegrabenen Hügel des Parks im selben Muster weiterlaufen:
//   1. GRASFLECKEN   – grobes Wertrauschen (patch_scale ~3–4 m) mischt dunkles und helleres Grün, darüber vergilbte
//                      Inseln von 3–6 m. Nichts unter 1,3 m Zellgröße: feineres Rauschen dithert die Palette zu Mus.
//                      Beide Rauschgitter sind gegen die Weltachsen VERDREHT (−20° / +30°) und das feine Gitter wiegt
//                      nur 20 %: Die Palette posterisiert Wertrauschen zu flachen Zellen, deren Kanten bei einem
//                      achsparallelen Gitter parallel zu den Weltachsen liegen – aus 24 m las sich das als Quilt aus
//                      Rechtecken. Verdreht und leicht gewichtet bleiben weiche, unregelmäßige Flecken.
//   2. MÄHSTREIFEN   – Bahnen (stripe_pitch), Richtung je Fläche aus einem Hash der Flächenmitte in 45°-Schritten.
//                      Nur AUFHELLUNG (+stripe_contrast in jeder zweiten Bahn), damit die helle Phase über die
//                      Dither-Grenze zum zweiten Palettengrün fällt statt ins Navy. Die Flanken sind ~22 cm weich
//                      (echte Mähkanten sind keine Messerschnitte, und harte Kanten posterisieren zu Blöcken); bei
//                      großem Zoom blendet fwidth die Bahnen zum Mittelwert aus (kein Moiré).
//   3. RASENRAND     – ein 0,7 m breiter, leicht vertrockneter (hellerer) Saum am Flächenrand (SDF eines abgerundeten
//                      Quadrats; die Ecken des Parks sind mit 7 m gerundet, Boxen haben Radius 0). Bewusst heller,
//                      nicht dunkler: ein dunkler Streifen fiele in die Navy-Einträge und doppelte die Tiefen-Outline.
//   4. ABNUTZUNG     – zu Erde ausgetretene Säume entlang der Wege: path_layout 1 = Wegenetz des Zentralparks
//                      (Teichplatz, Rundweg, zwei Achsen, Diagonale, zwei geschwungene Ausgänge als Segmente),
//                      path_layout 2 = Wegekreuz einer Grünanlage. Der Saum ist 1,2 m breit, innen ~0,6 m nackte
//                      Erde (soil_color, hell genug für die Braun-Einträge der Palette), außen niedergetretenes,
//                      olivbraunes Gras – kein dunkles Grün, das fiele ins Navy. Bei 2 zeichnet der Shader die
//                      Wegfläche gleich mit (graue 1,5-m-Platten mit 10-cm-Fuge) – die zwei Wegboxen von früher
//                      sind damit überflüssig.
//   5. HÜGEL         – Flanken (Normale kippt) dunkler, Kuppen (Höhe über dem Mesh-Ursprung) bis 10 % heller, weich.
//   6. NÄSSE         – Rasen wird leicht dunkler und matter Glanz; in Senken (zwei verdrehte Rauschoktaven 5 m / 2,6 m,
//                      nur auf ebener Fläche, nie auf Hügeln oder Wegen) wenige weiche Pfützenlinsen: spiegelglatt,
//                      etwas dunkler mit einem Hauch Himmelston (Wasser, nicht Öl), mit den Wellennormalen der Straße
//                      (street_ripple/street_rain_ring aus street_surface.gdshader kopiert), damit Laternen- und
//                      SSR-Spiegelung darin zerlaufen. Deckung ~3 % bei wetness 0,6, ~5,5 % bei 1,0 (gerechnet
//                      über die Rauschverteilung) – eine Oktave mit harter Schwelle gab Kleckse mit geraden Kanten
//                      und T-Formen (Wertrausch-Gitter) und 15 % Fläche bei Regen.
//   7. EMISSION      – die TROCKENE Farbe × self_glow (Park 0,8): Der Park hat kaum Lichter, ohne Eigenleuchten
//                      verschluckt die dunkle Palette das Grün. Aus der trockenen Farbe, damit die Nässe den
//                      Rasen nicht unter die Palettengrenze drückt. Pfützen leuchten halb so stark, der Plattenweg
//                      des Wegekreuzes mit 0,5 × Albedo, damit er grau statt navy liest.
// Budget: Emission höchstens ~0.6 auf großer Fläche (Glow-Schwelle 1.6), Fragmentkosten ~6 Wertrausch-Abfragen
// + ein SDF + wenige Segment-SDFs; keine Uniforms je Bild, Animation nur über TIME in den Pfützen.
// WETTER: wetness (0..1) und rain_ripples (0..1) sind die Stadt-Konvention; MaterialLibrary.register_weather
// (Paket roof-plates) setzt sie mit dem Wetter (Straße läuft zwischen 0,22 und 1,0), park.gd hängt das Material
// dort nur hinter has_method an. Ohne Registry bliebe der Rasen statisch bei 0,6 (nächtlich-feucht).
// FLÄCHENMITTE: center_from_instance = true nimmt den Ursprung des Meshes (Box-Rasen der Grünanlagen/Dachgärten:
// Ursprung = Flächenmitte, so teilen sich alle 53-m-Grünanlagen EIN Material); der Park setzt center_xz als Uniform,
// weil seine Hügel eigene Ursprünge haben, aber im selben Rand- und Wegenetz liegen.
shader_type spatial;
render_mode specular_toon, cull_back;  // weiches Licht, nur die Glanzlichter bleiben gestuft

#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

uniform vec3 grass_dark : source_color = vec3(0.05, 0.36, 0.10);   // Grundton (heutiges Parkgrün)
uniform vec3 grass_mid : source_color = vec3(0.09, 0.55, 0.16);    // helle Flecken – über der Dither-Grenze
uniform vec3 grass_dry : source_color = vec3(0.30, 0.42, 0.12);    // vergilbte Inseln, Randsaum
uniform vec3 soil_color : source_color = vec3(0.32, 0.22, 0.11);   // ausgetretene Erde – hell genug für die Braun-Einträge
uniform vec3 path_color : source_color = vec3(0.38, 0.38, 0.42);   // Plattenweg des Wegekreuzes (path_layout 2)
uniform vec3 puddle_sky : source_color = vec3(0.40, 0.38, 0.55);   // Himmelston, den eine Pfütze spiegelt
uniform float self_glow = 0.75;          // Park 0.8, Grünanlage 0.55, Dachgarten 0.45
uniform float patch_scale = 3.8;         // Zellgröße der Grasflecken (Dachgarten 2.2)
uniform float detail_scale = 1.3;        // feinste Zelle – darunter dithert alles
uniform float stripe_pitch = 1.8;        // Breite einer Mähbahn (Grünanlage 2.4, Dachgarten 1.2)
uniform float stripe_contrast = 0.15;    // Aufhellung der hellen Bahn (Park 0.15, Grünanlage 0.13, Dachgarten 0.12)
uniform int path_layout = 0;             // 0 = nur Rasen, 1 = Park-Wegenetz, 2 = Wegekreuz
uniform bool center_from_instance = false;   // true: Flächenmitte = Mesh-Ursprung statt center_xz
uniform vec2 center_xz = vec2(0.0);      // Weltmitte der Fläche (x, z), wenn center_from_instance = false
uniform float half_extent = 26.5;        // halbe Kantenlänge der Fläche
uniform float corner_radius = 0.0;       // Eckrundung (Park 7 * park_scale)
uniform float park_scale = 1.0;          // Park-Maßstab lot/53: skaliert die LAGE der Wege, nicht ihre Breite
uniform float cross_half = 1.1;          // halbe Wegbreite des Wegekreuzes (path_layout 2)
uniform float wetness = 0.6;             // 0 = staubtrocken, 1 = nach kräftigem Regen (Wetter-Konvention)
uniform float rain_ripples = 0.0;        // Stärke der Einschlagringe in den Pfützen

const float SLAB = 1.5;                  // Plattenraster des Wegekreuzes in Metern
const float JOINT = 0.07;                // Fuge als Anteil der Platte (~10 cm – 6 cm waren aus 45 m ein Pixel und weg)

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

// Dreht einen 2D-Vektor um einen festen Winkel (Kosinus/Sinus vorberechnet). Jedes Rauschgitter bekommt seinen
// eigenen Winkel: posterisierte Wertrausch-Zellen liegen sonst achsparallel und lesen sich als Quilt.
vec2 rotate2(vec2 p, float c, float s) {
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Steigung eines ruhigen Wellenfeldes (drei schräge Wellenzüge) – wörtlich aus street_surface.gdshader,
// damit die Pfützen im Park dieselben Wellen tragen wie die auf der Straße daneben.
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

// Abstand zu einem geraden Wegstück von a nach b mit halber Breite hw (< 0 = auf dem Weg).
float segment_sdf(vec2 p, vec2 a, vec2 b, float hw) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - hw;
}


void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;
	vec2 c = center_from_instance ? MODEL_MATRIX[3].xz : center_xz;
	vec2 q = p - c;                                   // relativ zur Flächenmitte
	// Weltnormale aus Godots View-Normale: stimmt auch auf den ungleichmäßig skalierten Hügeln (1.7, 1, 0.8)
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Höhe über dem Mesh-Ursprung: Rasenfächer 0,05, Box-Oberseiten 0,02–0,03, Hügelkuppen bis 0,5 –
	// unabhängig von der Welthöhe, damit ein Dachgarten in 4 m Höhe nicht flächig als Kuppe zählt
	float rise = world_pos.y - MODEL_MATRIX[3].y;

	// ---- 1. Grasflecken: grobe Zellen auf verdrehten Gittern, vergilbte Inseln nur aus dem groben Rauschen ----
	float n_big = noise21(rotate2(p, 0.9397, -0.3420) / patch_scale + 3.7);            // Gitter −20°
	float n_small = noise21(rotate2(p, 0.8660, 0.5000) / detail_scale + vec2(11.3, 5.1));   // Gitter +30°
	float n = 0.8 * n_big + 0.2 * n_small;
	vec3 grass = mix(grass_dark, grass_mid, smoothstep(0.35, 0.75, n));
	grass = mix(grass, grass_dry, 0.6 * smoothstep(0.68, 0.86, n_big));

	// ---- 2. Mähstreifen: Richtung je Fläche (Blockmitten sind Vielfache von 66 m), nur Aufhellung ----
	float turn = floor(hash21(c / 66.0 + vec2(0.37, 0.91)) * 4.0) * 0.25 * PI;
	vec2 dir = vec2(cos(turn), sin(turn));
	float phase = dot(p, dir) / stripe_pitch;
	float tri = abs(fract(phase) * 2.0 - 1.0);         // Dreieckswelle: 1 in der Bahnmitte, 0 auf der Nachbarbahn
	float stripe = smoothstep(0.38, 0.62, tri);        // beide Flanken ~22 cm weich (0,24 × halbe Bahn)
	float footprint = fwidth(phase);                  // Bahnen je Pixel: ab ~0.2 zum Mittelwert ausblenden
	stripe = mix(stripe, 0.5, clamp(footprint * 2.5 - 0.5, 0.0, 1.0));
	grass *= 1.0 + stripe * stripe_contrast;

	// ---- 3. Rasenrand: SDF des abgerundeten Quadrats, heller trockener Saum innen am Rand ----
	vec2 e = abs(q) - vec2(half_extent - corner_radius);
	float d_edge = length(max(e, vec2(0.0))) + min(max(e.x, e.y), 0.0) - corner_radius;
	float seam = smoothstep(-0.9, -0.2, d_edge);
	grass = mix(grass, grass_dry, 0.35 * seam);

	// ---- 4. Abnutzung: Abstand zur nächsten Wegkante (Lage × park_scale, Breiten in Metern wie in park.gd) ----
	float d_path = 1000.0;
	if (path_layout == 1) {
		float r = length(q);
		float ks = park_scale;
		d_path = r - 10.5 * ks;                                                          // Teichplatz (Außenkante)
		d_path = min(d_path, max(17.3 * ks - r, r - 19.7 * ks));                         // Rundweg
		d_path = min(d_path, max(abs(q.y) - 1.9, max(10.2 * ks - q.x, q.x - 26.4 * ks)));   // Achse +x (Breite 3,8)
		d_path = min(d_path, max(abs(q.x) - 1.9, max(10.2 * ks - q.y, q.y - 26.4 * ks)));   // Achse +z
		d_path = min(d_path, segment_sdf(q, vec2(-7.2, -7.2) * ks, vec2(-15.0, -15.0) * ks, 1.6));   // Diagonale zum Pavillon
		// die zwei geschwungenen Ausgänge (Bezier in park.gd) als je zwei gerade Stücke, Breite 2,8
		d_path = min(d_path, segment_sdf(q, vec2(-10.2, 0.0) * ks, vec2(-17.0, 1.2) * ks, 1.4));
		d_path = min(d_path, segment_sdf(q, vec2(-17.0, 1.2) * ks, vec2(-26.4, 4.0) * ks, 1.4));
		d_path = min(d_path, segment_sdf(q, vec2(0.0, -10.2) * ks, vec2(1.2, -17.0) * ks, 1.4));
		d_path = min(d_path, segment_sdf(q, vec2(1.2, -17.0) * ks, vec2(4.0, -26.4) * ks, 1.4));
	} else if (path_layout == 2) {
		d_path = min(abs(q.x), abs(q.y)) - cross_half;
	}
	// Saum 1,2 m breit; innen nackte Erde, außen niedergetretenes olivbraunes Gras (nicht dunkles Grün: das fiele
	// in die Navy-Einträge und läse sich als Kante statt als Trampelpfad)
	float wear = 1.0 - smoothstep(0.0, 1.2, d_path);
	float bare = smoothstep(0.35, 0.75, wear * (0.7 + 0.5 * n_small));
	vec3 trodden = mix(grass * 0.8, soil_color, 0.5);
	vec3 col = mix(grass, mix(trodden, soil_color, bare), 0.95 * wear);

	// Wegekreuz (path_layout 2): graue Platten 1,5 m mit ~10-cm-Fuge (40 % dunkler), Ton ±8 % je Platte; Fugen
	// erst unter ~1 px zum Mittelton ausgeblendet, damit das Raster aus 45 m noch steht (Vorlage casino_tiles).
	// Kein Alpha, harte Kante am Wegrand ±3 cm.
	vec2 tile = p / SLAB;
	vec2 tf = fract(tile);
	float tile_fp = max(fwidth(tile.x), fwidth(tile.y));
	float on_path = 0.0;
	if (path_layout == 2) {
		on_path = 1.0 - smoothstep(-0.03, 0.03, d_path);
		float joint = max(step(tf.x, JOINT), step(tf.y, JOINT));
		joint = mix(joint, 2.0 * JOINT, clamp(tile_fp / JOINT - 1.0, 0.0, 1.0));
		vec3 slab = path_color * (1.0 + hash21(floor(tile)) * 0.16 - 0.08);
		slab = mix(slab, slab * 0.6, joint);
		col = mix(col, slab, on_path);
	}

	// ---- 5. Hügel: Flanken dunkler, Kuppen weich heller (kein harter Ring) ----
	col *= mix(0.82, 1.0, smoothstep(0.55, 0.95, world_normal.y));
	col *= 1.0 + 0.10 * smoothstep(0.10, 0.40, rise);

	// ---- 6. Nässe: leicht dunkler, mäßiger Glanz; Pfützenlinsen nur in Senken auf ebener Fläche ----
	vec3 col_dry = col;
	col *= mix(1.0, 0.85, wetness);
	float rough = mix(0.92, 0.70, wetness);
	float spec = mix(0.25, 0.35, wetness);
	// zwei verdrehte Oktaven (5 m / 2,6 m): weiche, runde Linsen statt Gitter-Kleckse; Schwelle wandert mit der
	// Nässe (Deckung ~3 % bei 0,6, ~5,5 % bei 1,0), Übergang 0,12 im Rauschwert = weicher Rand von 30–40 cm
	float n_low = 0.6 * noise21(rotate2(p, 0.8192, 0.5736) / 5.0 + 41.0)
		+ 0.4 * noise21(rotate2(p, 0.6157, -0.7880) / 2.6 + 17.0);
	float puddle = smoothstep(0.80 - 0.10 * wetness, 0.92 - 0.10 * wetness, n_low) * step(0.45, wetness);
	puddle *= step(0.97, world_normal.y) * (1.0 - smoothstep(0.08, 0.20, rise)) * (1.0 - on_path);
	if (puddle > 0.001) {
		col = mix(col, col * 0.75, puddle);                  // etwas dunkler, nicht schwarz
		col = mix(col, puddle_sky, 0.2 * puddle);           // Hauch Himmel: Wasser, nicht Öl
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

	// ---- 7. Eigenleuchten aus der trockenen Farbe; der Plattenweg leuchtet mit 0,5 × Albedo (grau statt navy) ----
	float glow = mix(self_glow, 0.5, on_path);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = col_dry * glow * (1.0 - 0.5 * puddle);
}
