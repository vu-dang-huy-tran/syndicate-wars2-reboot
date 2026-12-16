// landmark_arena_shell.gdshader – Fertigteil-HÜLLE der KAMPFARENA (scripts/world/landmarks/stadium.gd).
// Vorher war die Außenhülle (Sockelring, Sims, geneigte Oberwand, Umgang, Torbauten, Pylonen) eine flache
// blaugraue Fläche aus dem make()-Cache. Jetzt liest sie sich aus der hohen Kamera als BAUWERK aus Betonfertigteilen:
//   Fugen        – senkrecht alle 4,5° (80 Felder rund um die Ellipse: zwei je Finnenfeld, die ungeraden liegen exakt
//                  hinter den 40 Leuchtfinnen, die geraden hinter den Arkadenfenstern), waagerecht bei 1,1 / 2,2 m im
//                  Sockel und ab dem Sims alle 2 m. Etwa 20 cm breit, 28 % dunkler und mit WEICHER Normalenkippe
//                  (höchstens ~23°, damit der Umriss-Pass outline_dither keine Gitterlinien daraus macht). Sobald eine
//                  Fuge schmaler als gut ein Pixel wird (fwidth), blendet sie zum Flächenmittel aus – kein Flimmern.
//   Plattenton   – je Fertigteil (Fugenfeld × Reihe) ±8 % Helligkeit; weniger schluckt die 40-Farben-Palette.
//   Sektorfelder – 20 helle Betontafeln 1,2 × 0,8 m alle 18° (Mitten bei 9°, 27°, 45° …: genau zwischen den Finnen,
//                  keine über den Toren), knapp unter dem Neonband, mit dunklem Balken – liest sich ohne Schrift als
//                  Beschilderung. Leichtes Eigenleuchten, sonst verschwinden sie im Dunkeln.
//   Amber-Spill  – die Wand unter dem Hazard-Neonband wirkt angestrahlt: EMISSION läuft 1,5 m unter dem Band aus
//                  (Spitze 0.25 auf großer Fläche – im Budget, weit unter der Glow-Schwelle 1.6). Die Bandhöhe hängt
//                  vom Winkel ab (vorn 6,6 m, hinten 10,9 m) und wird deshalb hier aus dem Ellipsenparameter gerechnet.
//   Regenschlieren – dunkle Tropfspuren in 40 % der ~0,4-m-Spalten: unter dem Neonband nach unten auslaufend
//                  („nasse angestrahlte Wand“) und am Sockel vom Neon-Kerb (2,9 m) bis 0,8 m, mit wetness länger.
//   Nasser Sockel – unter 0,8 m dunkler und glatter (Roughness 0.45): die SSR spiegelt dort die Pflasterlichter.
//   Eigenleuchten – 0.14 × Albedo, damit das dunkle Blaugrau nachts nicht in die Palette absäuft; der helle
//                  Kampfboden bleibt trotzdem das Wahrzeichen.
// KOORDINATEN. Das Mesh der Schüssel (parts.shell) hat keine brauchbaren UVs (Sweeps: Bogenmeter, Platten: Nullen),
// darum arbeitet der Shader nur mit VERTEX/NORMAL:
//   mode 1 (Schüssel, lokal, Ursprung = Platzmitte): t = atan(z·RADIUS_X, x·RADIUS_Z) ist der PARAMETERWINKEL der
//     Ellipse – derselbe, mit dem stadium.gd Finnen, Fenster und Tore setzt (der geometrische Polarwinkel wiche bis
//     5,7° ab, und Fugen/Felder rutschten gegen die Finnen). h = VERTEX.y = Höhe über dem Platz. Innenraumteile im
//     selben Mesh (Käfigpfosten, Fußplatten, Gerät auf dem Gefahrenring bis r ≈ 11 m auf der langen Achse) werden
//     über den normierten Ellipsenradius q = |xz / Halbachsen| < shell_q_min ausgeschlossen: sie bekommen nur
//     Grundfarbe, Plattenton und Eigenleuchten.
//   mode 0 (Torbauten, Pylonen – achsparallele Quader in Weltkoordinaten): h = Welt-y − ground_y (solid_box legt
//     den Ursprung auf halbe Höhe, VERTEX.y wäre keine Bodenhöhe), s = Welt-z auf ±x-Flächen, sonst Welt-x. Der
//     Spill kommt vom amberfarbenen Leuchtrahmen des Tores (Oberkante band_y_flat = 4 m); Sektorfelder gibt es hier
//     nicht (kein Winkel). Der Ursprung der Modellmatrix streut den Plattenton, damit die zwei Tore nicht gleich sind.
// Kosten je Hüllenpixel: 1 atan, 3 Hashes, 1 Wertrauschen, 2 fwidth – keine Texturen, keine Lichter, kein GDScript.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie der Rest der Stadt)

uniform int mode = 1;                                                 // 1 = Schüssel (lokal), 0 = Tore/Pylonen (Welt)
uniform vec3 base_color : source_color = vec3(0.34, 0.37, 0.46);      // Beton der Hülle
uniform vec3 spill_color : source_color = vec3(1.0, 0.3, 0.04);       // HAZARD_COLOR des Neonbands
uniform vec3 field_color : source_color = vec3(0.62, 0.62, 0.58);     // helle Betontafel der Sektorfelder
uniform vec2 ellipse = vec2(22.0, 18.0);        // Halbachsen des Sockelrings (RADIUS_X, RADIUS_Z)
uniform float rim_near = 7.5;                   // Randhöhe vorn ...
uniform float rim_far = 13.0;                   // ... und hinten (RIM_NEAR / RIM_FAR)
uniform float far_angle = 3.8299;               // Winkel des hintersten Punktes: PI + atan2(RADIUS_Z, RADIUS_X)
uniform float drum_height = 3.4;                // Höhe des senkrechten Sockelrings (DRUM_HEIGHT)
uniform float band_fraction = 0.78;             // Neonband beginnt bei diesem Anteil der Oberwand (_wall(t, 0.78))
uniform float band_y_flat = 4.0;                // mode 0: Oberkante des Tor-Leuchtrahmens über dem Boden
uniform float ground_y = 0.1;                   // mode 0: Welt-y des Platzes (center.y)
uniform float shell_q_min = 0.62;               // mode 1: ab diesem normierten Ellipsenradius ist es Hülle
uniform float base_roughness = 0.75;
uniform float base_metallic = 0.2;
uniform float self_glow = 0.14;                 // Eigenleuchten × Albedo (Ränge fahren 0.8, Kacheln 0.6 – hier weniger)
uniform float spill_strength = 0.25;            // Spitze des Amber-Scheins (große Fläche: ≤ 0.35)
uniform float joint_darken = 0.28;              // Fugen dunkler
uniform float wetness = 0.6;                    // 0 = trocken, 1 = nach kräftigem Regen (nächtlich-regnerisch: 0.6)

const float JOINT_TILT = 0.42;                  // tan(23°): höchste Normalenkippe an den Fugenflanken

varying vec3 v_local;
varying vec3 v_world;
varying vec3 v_normal_local;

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

void vertex() {
	v_local = VERTEX;
	v_normal_local = NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// ---- Koordinaten: h = Höhe über dem Platz, f = Fugenkoordinate (ganze Zahlen = senkrechte Fugen),
	//      f_scale = Meter je Fugenfeld, band_y = Höhe des Neonbands, shell = 1 auf der Außenhülle ----
	float h;
	float f;
	float f_scale;
	float t = 0.0;
	float r = 1.0;
	float band_y;
	float shell = 1.0;
	float col_coord;          // Spaltenkoordinate der Regenschlieren (Einheit = eine ~0,4-m-Spalte)
	vec3 tan_local;           // Richtung wachsender s in Modellkoordinaten (für die Fugenkippe)
	vec2 cell_seed = vec2(0.0);
	if (mode == 1) {
		vec2 e = v_local.xz * ellipse.yx;
		if (dot(e, e) < 0.000001) {
			e = vec2(1.0, 0.0);   // Platzmitte: atan(0, 0) vermeiden
		}
		t = atan(e.y, e.x);                                   // Parameterwinkel der Ellipse (wie _point in stadium.gd)
		r = max(length(v_local.xz), 0.5);
		h = v_local.y;
		float rise = smoothstep(0.1, 0.9, 0.5 + 0.5 * cos(t - far_angle));   // = _rise(t)
		band_y = drum_height + band_fraction * (mix(rim_near, rim_far, rise) - drum_height);   // = _wall(t, 0.78).y
		f = t * (80.0 / TAU);                                 // zwei Fugenfelder je Finnenfeld (Finnen bei ungeraden f)
		f_scale = r * (TAU / 80.0);
		col_coord = f * 4.0;                                  // vier Schlierenspalten je Fugenfeld (~0,4 m)
		shell = step(shell_q_min, length(v_local.xz / ellipse));
		tan_local = normalize(vec3(-ellipse.x * sin(t), 0.0, ellipse.y * cos(t)));
	} else {
		h = v_world.y - ground_y;
		bool along_z = abs(v_normal_local.x) > abs(v_normal_local.z);
		float s = along_z ? v_world.z : v_world.x;
		tan_local = along_z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		f = s / 2.0;                                          // senkrechte Fugen alle 2 m
		f_scale = 2.0;
		col_coord = s / 0.42;
		band_y = band_y_flat;
		cell_seed = floor(MODEL_MATRIX[3].xz * 0.37);         // je Tor ein anderes Plattenmuster
	}
	float wall = 1.0 - smoothstep(0.5, 0.8, abs(v_normal_local.y));   // 0 auf Sims, Umgang, Dächern
	float px_s = fwidth(f) * f_scale;                         // Meter je Pixel tangential ...
	float px_h = fwidth(h);                                   // ... und in der Höhe

	// ---- Senkrechte Fugen ----
	float sv = (fract(f + 0.5) - 0.5) * f_scale;              // Meter von der nächsten Fuge (signiert)
	float dv = abs(sv);
	float fade_v = smoothstep(0.14, 0.34, px_s);              // schmaler als gut ein Pixel -> Flächenmittel
	float joint_v = (1.0 - smoothstep(0.07, 0.13, dv)) * (1.0 - fade_v);
	float flank_v = smoothstep(0.04, 0.09, dv) * (1.0 - smoothstep(0.11, 0.17, dv)) * (1.0 - fade_v);

	// ---- Waagerechte Fugen: Sockel 1,1 / 2,2 m, ab dem Sims alle 2 m (nur auf stehenden Flächen) ----
	float jh;
	float row;
	if (h < drum_height - 0.05) {
		jh = h < 1.65 ? 1.1 : 2.2;
		row = floor(h / 1.1);
	} else {
		jh = drum_height + 2.0 * floor((h - drum_height) / 2.0 + 0.5);
		row = 4.0 + floor((h - drum_height) / 2.0);
	}
	float sh = h - jh;
	float dh = abs(sh);
	float fade_h = smoothstep(0.14, 0.34, px_h);
	float joint_h = (1.0 - smoothstep(0.07, 0.13, dh)) * (1.0 - fade_h) * wall;
	float flank_h = smoothstep(0.04, 0.09, dh) * (1.0 - smoothstep(0.11, 0.17, dh)) * (1.0 - fade_h) * wall;

	// ---- Plattenton je Fertigteil ----
	float tone = 1.0 + (hash21(vec2(floor(f), row) + cell_seed) - 0.5) * 0.16;

	// ---- Sektorfelder (nur Schüssel): 20 Tafeln alle 18°, zwischen den Finnen, nicht über den Toren ----
	float field = 0.0;
	float field_bar = 0.0;
	if (mode == 1) {
		float sec = fract(t * (20.0 / TAU));                  // Mitte (0.5) bei 9° + k·18°
		float du = (sec - 0.5) * r * (TAU / 20.0);            // Meter von der Feldmitte
		float top = band_y - 1.7;
		float bottom = band_y - 2.5;
		bool at_gate = (cos(t) > 0.0 && abs(sin(t)) * ellipse.y < 5.3)
			|| (sin(t) > 0.0 && abs(cos(t)) * ellipse.x < 5.3);   // = _at_gate(t, 5.3)
		float fx = 1.0 - smoothstep(0.56, 0.62, abs(du));
		float fy = smoothstep(bottom, bottom + 0.05, h) * (1.0 - smoothstep(top - 0.05, top, h));
		field = fx * fy * (at_gate ? 0.0 : 1.0) * shell * wall;
		// dunkler Balken 0,15 m im oberen Drittel; ab ~1 px Höhe ausblenden
		field_bar = field * step(abs(h - (top - 0.22)), 0.075) * step(abs(du), 0.46)
			* (1.0 - smoothstep(0.10, 0.20, px_h));
	}
	float keep = 1.0 - field;                                 // die Tafel deckt Fugen und Schlieren ab

	// ---- Regenschlieren: 40 % der Spalten, in der Höhe gestrecktes Rauschen als Tropfspur ----
	float col_id = floor(col_coord);
	float col_soft = 1.0 - smoothstep(0.30, 0.50, abs(fract(col_coord) - 0.5));
	float streak_on = step(hash21(vec2(col_id, 7.0) + cell_seed), 0.4);
	float drip = smoothstep(0.38, 0.62, noise21(vec2(col_id * 0.71 + 3.3, h * 0.5 + hash21(vec2(col_id, 2.0)) * 9.0)));
	float streak_len = 2.5 * (0.5 + 0.85 * wetness);          // wetness 0.6 -> 2,5 m unter dem Band
	float zone_upper = smoothstep(band_y - 0.1 - streak_len, band_y - 0.8, h) * (1.0 - step(band_y - 0.1, h));
	float zone_socle = smoothstep(0.8, 2.0, h) * (1.0 - step(2.9, h));
	float streak = streak_on * drip * col_soft * max(zone_upper, zone_socle) * shell * wall * keep;

	// ---- Nasser Sockel und Amber-Spill ----
	float wet_base = (1.0 - smoothstep(0.55, 0.9, h)) * clamp(wetness * 1.6, 0.0, 1.0) * shell;
	float spill = smoothstep(band_y - 1.5, band_y - 0.1, h) * (1.0 - step(band_y, h)) * shell;

	// ---- Farbe zusammensetzen ----
	vec3 col = base_color * tone;
	col *= 1.0 - 0.3 * wet_base;
	float joint = max(joint_v, joint_h) * shell * keep;
	col *= 1.0 - joint_darken * joint;
	col *= 1.0 - 0.03 * max(fade_v, fade_h * wall) * shell;   // Flächenmittel der ausgeblendeten Fugen
	col *= 1.0 - 0.28 * streak;
	col = mix(col, field_color, field);
	col = mix(col, base_color * 0.55, field_bar);

	float rough = base_roughness;
	rough = mix(rough, 0.45, wet_base);
	rough = mix(rough, 0.55, streak * 0.6);
	rough = mix(rough, 0.6, field);

	// ---- Fugen als weiche Normalenkippe: Flanke rechts kippt nach -s, oben nach -h (Nut, kein Grat) ----
	vec3 n_view = normalize(NORMAL);
	vec3 tan_view = (VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * tan_local, 0.0)).xyz;
	tan_view -= n_view * dot(tan_view, n_view);
	float tan_len = length(tan_view);
	tan_view = tan_len > 0.0001 ? tan_view / tan_len : vec3(0.0);
	vec3 up_view = cross(tan_view, n_view);
	float up_len = length(up_view);
	up_view = up_len > 0.0001 ? up_view / up_len : vec3(0.0);
	float tilt_v = -sign(sv) * flank_v * shell * keep;
	float tilt_h = -sign(sh) * flank_h * shell * keep;
	NORMAL = normalize(n_view + (tan_view * tilt_v + up_view * tilt_h) * JOINT_TILT);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = base_metallic * (1.0 - 0.5 * field);
	SPECULAR = 0.18;   // wie der Kampfboden: die Tor-Omnis (2,6 m vor dem Sockel) dürfen keine Toon-Glanzscheibe zeichnen
	EMISSION = spill_color * spill_strength * spill
		+ field_color * 0.3 * field * (1.0 - field_bar)
		+ col * self_glow;
}
