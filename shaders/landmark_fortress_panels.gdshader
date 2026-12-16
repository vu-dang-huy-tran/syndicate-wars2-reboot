// landmark_fortress_panels.gdshader – Panzerplatten und Schalungsbeton der beiden Festungen
// (scripts/world/landmarks/police_hq.gd: Polizeizentrale, scripts/world/landmarks/barracks.gd: Miliz-Kaserne).
//
// WAS DER SPIELER SIEHT: Statt einer einfarbigen Fläche ein Raster großer Platten – bei der Polizei 2,0 x 1,5 m
// dunkelblaue Panzerplatten, bei der Kaserne 2,4 x 0,6 m Schalungsbänder in Beton. Jede Platte ist einen Tick heller
// oder dunkler als die Nachbarin, dazwischen laufen weiche, dunkle Fugen; unter den Plattenoberkanten hängen
// Regenschlieren, unten sitzt ein nasser Sockel, und in festen Höhenbändern liegt der farbige Schein der Lichtleisten
// auf der Wand (blau unter und über dem äußeren Polizei-Lichtband, grün unter der Mauerkrone der Kaserne). Beton
// (spall) trägt zusätzlich vereinzelte helle Abplatzer.
//
// WARUM SO:
//  * Weltprojektion (world_pos): Die Körper sind BoxMesh, CylinderMesh und ArrayMesh-Batches ohne brauchbare UVs.
//    Kastenprojektion nach der dominanten Normalenkomponente (t = z auf +-X-Wänden, t = x auf +-Z-Wänden, x/z-Raster
//    auf waagerechten Flächen): Fugen laufen über Kern, Brüstung und Pfeiler nahtlos durch. KEINE Tangente aus der
//    Normalen – die entartet auf Zylindern (Plattenbreite hinge von der Weltposition der Turmachse ab: Moiré).
//  * radial = 1 (Türme, Bergfried): Umfangsmeter um die Instanzachse (MODEL_MATRIX[3]) statt Kastenprojektion –
//    sonst springt das Raster an den 45-Grad-Linien des Zylinders. Ein Turm mit r 1,7 zeigt so rund 5 Platten je
//    Umfang; die Naht des Winkels liegt auf -X, von der Kamera abgewandt.
//  * Fugen ausschließlich als WEICHE Normalenkippe (Fase 10-18 cm, Kippe joint_tilt) plus joint_dark dunkler: Harte
//    Kanten würde outline_dither als Gitter nachzeichnen. Erst wenn die Fuge schmaler als ~1 px wird (jenseits von
//    100 m Zoom), nimmt fwidth Fuge und Kippe auf die HÄLFTE zurück – nicht ganz weg: aus der Spielkamera (45 m,
//    halbe Auflösung, 2-3 px je Fuge) war die Wand mit der früheren Voll-Ausblendung ab 2 px wieder eine Fläche.
//    Keine Nieten, keine feinen Strukturen: unter 5 cm verschwindet in der halben Auflösung alles.
//  * Kontrast für Halbauflösung + AgX + Palette: Plattentöne ±22 % (Polizei) / ±15 % (Kaserne), Fugen 18/15 cm und
//    40-45 % dunkler – erst damit überspannen die Platten zwei Palettenstufen und das Raster ist zählbar.
//  * Alle Höhen relativ zu ground_y (Gehweghöhe des Wahrzeichens, Config.SIDEWALK_HEIGHT), damit Spill-Bänder,
//    Sockel und Schalungsbänder am Boden ausgerichtet sind und nicht am Weltursprung.
//  * Budget: ein Hash je Plattenzelle (Ton), ein noise21 (Schlieren), bei spall zwei Hashes je 2-m-Zelle.
//  * Glanz gedrosselt (SPECULAR 0.25, Roughness nie unter 0.5): specular_toon bleibt Konvention der Stadt, aber die
//    Omnis (3.0) und Fluter (7.0) daneben dürfen keine harten Toon-Glanzscheiben auf die Wände werfen.
//  * NÄSSE: wetness ist hier ein FESTER Wert (0.6, nächtlich-regnerisch). Eine Kopplung an weather.gd gibt es erst,
//    wenn material_library.gd eine register_weather()-Registry bekommt – die Bauskripte rufen sie nur hinter
//    has_method() auf, bis dahin bleibt der Regen statisch.
//  * EMISSION ist allein der Spill (spill_color * spill_strength * Band, höchstens 0.2): weit unter der Glow-Schwelle
//    1.6 und ohne Grundglut – die Panzerung bleibt dunkel, das Licht kommt sichtbar von den echten Leisten.
//    Reine Emission 0.2 in Blau geht auf der ohnehin blau angestrahlten Polizeiwand aber unter; darum zieht
//    spill_tint im Band zusätzlich das ALBEDO Richtung Lichtfarbe (hellerer, kälterer Streifen) – das kostet kein
//    Emissionsbudget. Die Kaserne setzt spill_tint 0: der grüne Schein unter der Mauerleiste passt, wie er ist.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (Config.TOON_DIFFUSE = false)

uniform vec3 base_color : source_color = vec3(0.19, 0.23, 0.32);
uniform float metallic = 0.0;
uniform float base_roughness = 0.72;     // trocken
uniform float wet_roughness = 0.5;       // bei wetness 1 (nie unter 0.5, sonst Toon-Glanzscheiben der Omnis)
uniform float wetness = 0.6;             // FEST (siehe Kopf): 0 = trocken, 1 = nach kräftigem Regen
uniform float joint_x = 2.0;             // Plattenlänge entlang der Wand in Metern
uniform float joint_y = 1.5;             // Plattenhöhe in Metern (Kaserne 0.6 = Schalungsbänder)
uniform float joint_width = 0.18;        // Fugenbreite in Metern (Polizei 0.18, Kaserne 0.15: 2-3 px bei 45 m)
uniform float joint_bevel = 0.18;        // Breite der Fase neben der Fuge in Metern (weiche Normalenkippe)
uniform float joint_tilt = 0.5;          // Stärke der Normalenkippe an der Fase
uniform float joint_dark = 0.45;         // Fuge so viel dunkler als die Platte
uniform float tone_spread = 0.22;        // +- Plattenton je Zelle
uniform float streak_strength = 0.25;    // Regenschlieren unter den Plattenoberkanten: so viel dunkler
uniform vec3 spill_color : source_color = vec3(0.3, 0.55, 1.0);
// Zwei Höhenbänder (y0..y1 und y2..y3) relativ zu ground_y, in denen der Schein der Lichtleisten liegt.
// Ein Band mit y1 <= y0 ist aus (-100, -100).
uniform vec4 spill_bands = vec4(-100.0, -100.0, -100.0, -100.0);
uniform float spill_strength = 0.2;      // Emission im Band (Polizei 0.2, Kaserne 0.18)
uniform float spill_edge = 0.25;         // weicher Rand der Bänder in Metern
uniform float spill_tint = 0.35;         // Albedo im Band so weit Richtung spill_color * 0.6 ziehen (Kaserne 0)
uniform float ground_y = 0.0;            // Welt-y des Gehwegs unter dem Wahrzeichen
uniform bool spall = false;              // helle Abplatzer (Beton), nur auf senkrechten Flächen
uniform int radial = 0;                  // 1 = Umfangsprojektion um die Instanzachse (Türme, Bergfried)

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 instance_xz;   // Achse des Körpers (Zylindermitte) für radial = 1


void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	instance_xz = MODEL_MATRIX[3].xz;
}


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


/// Ein Höhenband y0..y1 mit weichem Rand (edge); y1 <= y0 schaltet es ab.
float spill_band(float y, float y0, float y1, float edge) {
	if (y1 <= y0) {
		return 0.0;
	}
	float e = min(edge, (y1 - y0) * 0.5);
	return smoothstep(y0, y0 + e, y) * (1.0 - smoothstep(y1 - e, y1, y));
}


void fragment() {
	vec3 n = normalize(world_normal);
	vec3 a = abs(n);
	float y_rel = world_pos.y - ground_y;
	bool flat_face = a.y > 0.6;   // Dach-, Deck- und Pfeileroberseiten: Raster in x/z, kein Regen, kein Spill

	// --- Zellachsen: t entlang der Wand, u nach oben (auf waagerechten Flächen x und z) ----------------------------
	float t;
	float u;
	vec3 axis_t;   // Weltrichtung von +t und +u für die Normalenkippe
	vec3 axis_u;
	float cell_h = joint_y;
	vec2 seed = vec2(0.0);
	if (flat_face) {
		t = world_pos.x;
		u = world_pos.z;
		axis_t = vec3(1.0, 0.0, 0.0);
		axis_u = vec3(0.0, 0.0, 1.0);
		cell_h = joint_x;
	} else if (radial == 1) {
		vec2 d = world_pos.xz - instance_xz;
		float r = max(length(d), 0.05);
		t = atan(d.y, d.x) * r;   // Umfangsmeter um die Achse
		u = y_rel;
		axis_t = vec3(-d.y, 0.0, d.x) / r;
		axis_u = vec3(0.0, 1.0, 0.0);
		seed = floor(instance_xz);   // jeder Turm ein eigenes Plattenmuster
	} else if (a.x > a.z) {
		t = world_pos.z;
		u = y_rel;
		axis_t = vec3(0.0, 0.0, 1.0);
		axis_u = vec3(0.0, 1.0, 0.0);
	} else {
		t = world_pos.x;
		u = y_rel;
		axis_t = vec3(1.0, 0.0, 0.0);
		axis_u = vec3(0.0, 1.0, 0.0);
	}

	// --- Plattenraster ------------------------------------------------------------------------------------------
	vec2 cell_uv = vec2(t / joint_x, u / cell_h);
	vec2 cell = floor(cell_uv);
	vec2 f = cell_uv - cell;
	vec2 s = (f - step(0.5, f)) * vec2(joint_x, cell_h);   // Meter zur nächsten Fuge, mit Vorzeichen (Seite)
	vec2 dist = abs(s);
	float half_w = joint_width * 0.5;
	// Pixel-Fußabdruck in Metern: erst wenn die Fuge schmaler als ~1 px wird, geht sie (und die Kippe) auf die Hälfte
	// zurück – bei 45 m sind es 2-3 px, dort muss das Raster voll stehen
	float px = max(max(fwidth(t), fwidth(u)), 0.0001);
	float far = 1.0 - smoothstep(0.5, 1.0, joint_width / px);
	float aa = max(0.015, px * 0.7);
	float joint = 1.0 - smoothstep(half_w - aa, half_w + aa, min(dist.x, dist.y));
	float joint_mean = clamp(joint_width * (1.0 / joint_x + 1.0 / cell_h), 0.0, 1.0);
	joint = mix(joint, max(joint_mean, joint * 0.5), far);

	// Fase: die Platte fällt zur Fuge hin ab -> Normale kippt zur nächsten Fuge (Kehle, beidseitig schattiert).
	// Das Profil 4x(1-x) ist in der Fugenmitte und auf der Platte null und dazwischen weich – nirgends ein harter
	// Normalensprung, den outline_dither als Gitter nachzeichnen könnte. In der Ferne halbiert sich die Kippe mit der Fuge.
	vec2 flank = clamp(dist / (half_w + joint_bevel), 0.0, 1.0);
	vec2 k = -sign(s) * 4.0 * flank * (1.0 - flank);
	vec3 tilt = (axis_t * k.x + axis_u * k.y) * (joint_tilt * (1.0 - 0.5 * far));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt, 0.0)).xyz);

	// Plattenton: EIN Hash je Zelle
	float h = hash21(cell + seed);
	vec3 albedo = base_color * (1.0 + (h - 0.5) * 2.0 * tone_spread);
	float rough = mix(base_roughness, wet_roughness, wetness);

	if (!flat_face) {
		// --- Regenschlieren: Wasser läuft aus der Fuge über die Plattenoberkante, ~50 % der 0,5-m-Spalten,
		// in y 1:6 gestreckt, mit der Nässe länger (Kaserne: dunkle Feuchtzungen unter den Bandkanten) ------------
		float column = noise21(vec2(t * 2.0, u * 0.3333));
		float streak_mask = smoothstep(0.5, 0.65, column);
		float below_top = (1.0 - f.y) * cell_h;   // Meter unter der Oberkante der Platte
		float run_len = mix(0.4, 1.4, wetness);
		float streak = streak_mask * (1.0 - smoothstep(0.0, run_len, below_top));
		albedo *= 1.0 - streak * streak_strength;
		rough = max(0.5, rough - streak * 0.08);

		// --- Nass-Sockel: die unteren 30-60 cm deutlich dunkler und glatter (Spritzwasser vom Gehweg) -------------
		float base_wet = (1.0 - smoothstep(0.3, 0.6, y_rel)) * clamp(wetness / 0.6, 0.0, 1.0);
		albedo *= 1.0 - base_wet * 0.35;
		rough = mix(rough, max(0.5, wet_roughness - 0.05), base_wet);

		// --- Abplatzer (Beton): helle Scheiben 36-56 cm (Radius 18-28 cm), fest aus dem Hash je 2-m-Zelle gestreut,
		// ohne dunklen Rand (1 px verschwände ohnehin), nur auf senkrechten Flächen und nie in der Fuge; deutlich
		// heller als der Beton, sonst frisst die Palette die Scheibe ---------------------------------------------------
		if (spall && a.y < 0.5) {
			vec2 sp = vec2(t, u) * 0.5;
			vec2 sc = floor(sp);
			vec2 sf = sp - sc;
			float h1 = hash21(sc + seed + vec2(7.3, 2.9));
			float h2 = hash21(sc + seed + vec2(3.1, 9.7));
			vec2 centre = vec2(0.15) + vec2(h1, h2) * 0.7;   // bleibt samt Radius in der Zelle
			float radius = 0.18 + 0.10 * fract(h1 * 9.37);
			float present = step(fract(h2 * 7.91), 0.9);      // ~1 Abplatzer je 4,5 m²
			float dd = length((sf - centre) * 2.0);           // Meter zur Scheibenmitte
			float disc = present * (1.0 - smoothstep(radius - aa, radius + aa, dd)) * (1.0 - joint);
			albedo = mix(albedo, base_color * 1.45 + vec3(0.06), disc);   // frisch freigelegter, hellerer Beton
		}
	}

	// --- Lichtspill der Leisten: zwei Höhenbänder, nur auf senkrechten Flächen ----------------------------------
	float spill = 0.0;
	if (!flat_face) {
		spill = clamp(spill_band(y_rel, spill_bands.x, spill_bands.y, spill_edge)
			+ spill_band(y_rel, spill_bands.z, spill_bands.w, spill_edge), 0.0, 1.0);
		// Albedo im Band Richtung Lichtfarbe: Emission 0.2 allein geht auf einer schon blau angestrahlten Wand unter,
		// der hellere, kältere Streifen hebt sich ab – vor der Fugenabdunklung, damit die Fugen im Band bleiben
		albedo = mix(albedo, spill_color * 0.6, spill * spill_tint);
	}

	ALBEDO = mix(albedo, albedo * (1.0 - joint_dark), joint);
	ROUGHNESS = clamp(rough, 0.5, 1.0);
	METALLIC = metallic;
	SPECULAR = 0.25;
	EMISSION = spill_color * (spill_strength * spill);
}
