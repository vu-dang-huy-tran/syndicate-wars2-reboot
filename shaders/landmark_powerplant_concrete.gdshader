// landmark_powerplant_concrete.gdshader – Sichtbeton und Wellblech des KRAFTWERKS (scripts/world/landmarks/powerplant.gd).
// Ersetzt die glatten make()-Materialien der Kühlturm-Mäntel, der Reaktortrommel, der Hallen, Flügel, Pfeiler und
// Ringe (Beton) sowie des Tonnendachs und der Sheddach-Zähne (Wellblech). Alles prozedural: kein Mesh ändert sich,
// keine Textur, keine Zeile GDScript je Bild, keine Instanz-Uniforms (destruction.gd tauscht das ganze Material).
//
//   kind 0  BETON in WELTKOORDINATEN (Quader, Ringe, Pfeiler, Pfosten). Wände erkennt der Shader an der Weltnormale
//           (|n.y| < 0.5); auf Deck- und Unterseiten gibt es nur Korn und Flecken. Die Schlierenspalten laufen über
//           Welt-x oder Welt-z – je nachdem, wohin die Wand zeigt. So bleiben sie auch auf den um 45°+k·36° gedrehten
//           Strebepfeilern SENKRECHT (x = const ist immer eine lotrechte Linie, nur die Spaltenbreite wächst bis
//           auf 0,85 m) und funktionieren auf runden Ringen und Sockeln: eine Tangentenprojektion dreht sich dort
//           mit der Normale mit und zerfällt zu Rauschen.
//   kind 1  BETON ZYLINDRISCH in lokalen Koordinaten (Kühlturm-Mantel = Hyperboloid, Reaktortrommel): Winkel
//           a = atan(z, x), Höhe y. Die Schlierenspalten sind MERIDIANE (floor(a/TAU*columns)) – Wasser läuft auf
//           dem Hyperboloid geradeaus nach unten, und weil der Radius von 7,8 m auf 5 m fällt, würde eine Spaltenwahl
//           über die Bogenlänge a·r mit der Höhe springen (Zickzack). Die Bogenlänge dient nur noch dem Korn und den
//           Flecken. Die atan-Naht liegt bei lokal -X, also von der Kamera (+X/+Z) abgewandt. Nur hier: der warme
//           Glut-Spill über dem Lufteinlass (spill_y) und kühles Himmelslicht an den Kronen (Fresnel).
//   kind 2  WELLBLECH. Tonnendach: Sicken um den Bogen (rib_axis = lokal y = Hallenlänge, Stöße entlang des Bogens);
//           Sheddach-Zähne: Sicken entlang lokal z (Zahnlänge), Stöße über das Gefälle (lokal x). Die Sicken sind
//           eine weiche Normalenwelle (rib_tilt) plus Helligkeitswelle (rib_shade) und blenden per fwidth zum
//           Mittelwert aus (rib_fade), sobald eine Sicke nur noch wenige Pixel breit ist – im halb aufgelösten Bild
//           gäbe es sonst Moiré. Beide Wellen blenden gemeinsam aus. Blechstöße alle seam_pitch Meter quer zu den
//           Sicken, je Tafel ein eigener Ton, Rostflecken beginnend an den Stößen, Nässe auf den Sickenrücken
//           (rib_rough), Türkis-Spill vom Reaktor-Leuchtband (Weltabstand zur Firstlinie ridge_point + rib_axis).
//           Deckel- und Stirnflächen (Normale ‖ rib_axis) sind glatte Bleche: nur Rost.
//           Tonnendach und Zähne tragen die Sicken verschieden: die Zähne kräftig in der Normale (±0.3), das
//           Tonnendach fast nur in der Helligkeit (±8 %, Normale ±0.10, Rauheit nie unter 0.6). Der Grund: das blaue
//           Fülllicht über dem Hof trifft das Tonnendach flach, und specular_toon plus Lambert machten aus einer
//           kräftigen Normalenwelle harte blaue Streifen, die in der Palette zu Blöcken zerfielen (Runde 0).
//
// Betonschichten (kind 0/1), alle Höhen relativ zu base_y (Unterkante der Fläche im jeweiligen Koordinatensystem):
//   Betonierabschnitte alle band_pitch Meter mit ±7 % Ton je Abschnitt (weniger geht in den Palettenstufen unter),
//   Fuge als dunkle Linie UND sanfte V-Kippe der Normale ±0.15 – hart gekippt zeichnete outline_dither ein Gitter;
//   senkrechte Regenschlieren in 40 % der 0,6-m-Spalten, nach unten dunkler (halbe streak_depth oben … volle am Fuß;
//   am Turm nur 0.20, sonst wurden die Spalten im warmen Fluterlicht zu breiten braunen Streifen);
//   feuchter dunkler Sockel auf den unteren 1,5 m (Albedo ×0.75, Rauheit 0.6), Moos-/Rostflecken von 2–4 m nahe dem
//   Fuß (stain_amount, Rostanteil stain_rust – am Turm nur Moos), grobes Korn in 40-cm-Zellen ±4 % (feiner flimmert
//   es beim Schwenk unter dem Bayer-Dither).
// Glut-Spill (kind 1): Maximum an der Lippen-Oberkante spill_y, 2 m darüber aus; waagerechte Lippenflächen ohne
//   Schein, die senkrechte Lippenaußenfläche zur Hälfte, und im Schein weder Sockel-Abdunklung noch Flecken: helle
//   Albedo + warmes Licht liest sich als Orange, dunkle Albedo + Orange als Weinrot (Runde 0: roter Ring am Fuß).
// Linienbreiten hängen an der Pixelgröße: max(0.10 m, 1.5·fwidth) – 3-cm-Fugen wären bei 7 px/m reines Flimmern.
// Emissionen bleiben ≤ 0.18 (Fläche), weit unter der Glow-Schwelle 1.6. Die zwei Kühltürme teilen Mesh und Material;
// ihre Variation kommt aus MODEL_MATRIX[3].xz. Die Normale kippt immer entlang einer Tangente (Aufwärtsachse bzw.
// Sickenachse), gebaut im Weltraum und mit VIEW_MATRIX in den View-Raum gebracht (Muster facade.gdshader).
// wetness kommt über material_library.register_weather vom Wetter (im Regen 1.0); rain_ripples wird nicht gebraucht.
shader_type spatial;
render_mode specular_toon;  // weiches Licht wie der Rest der Stadt, nur die Glanzlichter bleiben gestuft

uniform vec3 base_color : source_color = vec3(0.47, 0.48, 0.52);
uniform int kind = 0;                // 0 = Beton Welt, 1 = Beton zylindrisch lokal, 2 = Wellblech
uniform float base_y = 0.1;          // Unterkante: Welt-y (kind 0) bzw. lokales y (kind 1)
uniform float band_pitch = 1.2;      // Höhe eines Betonierabschnitts in Metern
uniform int columns = 64;            // kind 1: Schlierenspalten je Umfang (Meridiane)
uniform float column_width = 0.6;    // kind 0: Spaltenbreite in Metern
uniform float streak_depth = 0.30;   // Abdunklung der Schlieren am Fuß (oben die Hälfte); Kühlturm 0.20
uniform float stain_amount = 0.15;   // Deckung der Moos-/Rostflecken nahe dem Fuß; Kühlturm 0.08
uniform float stain_rust = 1.0;      // Rostanteil der Flecken: 1 = jede zweite Fleckenzelle Rost, 0 = nur Moos (Kühlturm)
uniform float wetness = 0.6;         // 0 = trocken, 1 = nach kräftigem Regen (material_library.register_weather)
uniform vec3 spill_color : source_color = vec3(1.0, 0.42, 0.06);
uniform float spill_strength = 0.0;  // Spitze der Emission (0 = aus)
uniform float spill_y = -100.0;      // kind 1: lokale Höhe der Lippen-Oberkante = Maximum des Scheins, 2 m darüber aus
uniform float spill_radius = 1.5;    // kind 2: Reichweite des Scheins von der Firstlinie (Weltmeter)
uniform float spill_extent = 1000.0; // kind 2: halbe Länge des Leuchtbands entlang der Firstlinie ab ridge_point
uniform vec3 ridge_point = vec3(0.0);  // kind 2: ein Punkt der Firstlinie in lokalen (unskalierten) Koordinaten
uniform int rib_axis = 1;            // kind 2: 0 = lokal x, 1 = lokal y, 2 = lokal z – entlang dieser Achse wellt das Blech
uniform float rib_pitch = 0.5;       // Sickenabstand in lokalen Metern
uniform float rib_tilt = 0.3;        // Normalenausschlag der Sicken (unter der Umriss-Schwelle 0.35); Tonnendach 0.10
uniform float rib_shade = 0.06;      // Helligkeitshub der Sicken (±); Tonnendach 0.08
uniform vec2 rib_fade = vec2(0.25, 0.5);   // fwidth(t)-Schwellen: Beginn / Ende der Ausblendung; Tonnendach (0.12, 0.30)
uniform vec2 rib_rough = vec2(0.6, 0.45);  // Rauheit trocken / nass auf dem Sickenrücken; Tonnendach (0.7, 0.6)
uniform float seam_pitch = 2.5;      // Blechstöße quer zu den Sicken

varying vec3 local_pos;
varying vec3 local_nrm;
varying vec3 world_pos;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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

void fragment() {
	// Je Instanz ein fester Wurf: die beiden Kühltürme teilen Mesh und Material, sollen aber nicht identisch sein
	float seed = hash21(MODEL_MATRIX[3].xz * 0.37 + vec2(0.13, 0.71));
	vec3 world_n = normalize(MODEL_NORMAL_MATRIX * local_nrm);
	vec3 albedo = base_color;
	float rough = 0.9;
	float metal = 0.0;
	vec3 emission = vec3(0.0);
	vec3 axis_w = vec3(0.0, 1.0, 0.0);  // Welt-Tangente, entlang derer die Normale kippt
	float tilt = 0.0;

	if (kind == 2) {
		// ---------------------------------------------------------------- WELLBLECH
		vec3 axis_l = rib_axis == 0 ? vec3(1.0, 0.0, 0.0) : (rib_axis == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
		// Richtung, keine Normale: die 0,55-Skalierung des Tonnendachs liegt quer zur Achse und ist damit unschädlich
		axis_w = normalize(mat3(MODEL_MATRIX) * axis_l);
		float cap = step(0.9, abs(dot(local_nrm, axis_l)));  // Deckel/Stirnseite: glattes Blech
		float along = dot(local_pos, axis_l);                  // Meter entlang der Sickenachse (unskaliert)
		float cross;                                           // Querkoordinate der Blechstöße
		vec2 sc;                                               // Flächenkoordinaten für den Rost
		if (rib_axis == 1) {
			// Zylinder um lokal y: Bogenlänge; die atan-Naht liegt bei lokal -x = Unterseite in der Halle
			cross = atan(local_pos.z, local_pos.x) * length(local_pos.xz);
			sc = mix(vec2(cross, along), local_pos.xz, cap);
		} else if (rib_axis == 2) {
			cross = local_pos.x;
			sc = mix(vec2(cross, along), local_pos.xy, cap);
		} else {
			cross = local_pos.y;
			sc = mix(vec2(cross, along), local_pos.yz, cap);
		}

		// Sicken: weiche Welle in Normale UND Helligkeit. Die Ausblendung hängt an fwidth derselben Koordinate wie die
		// Welle (keine springende Phase aus den Ableitungs-Quads) und nimmt die Normalenkippe mit, nicht nur den Ton.
		float t = along / rib_pitch;
		float fade = smoothstep(rib_fade.x, rib_fade.y, fwidth(t));
		float amp = (1.0 - fade) * (1.0 - cap);
		float phase = TAU * t;
		float crest = 0.5 + 0.5 * cos(phase);                  // 1 = Sickenrücken (dort steht das Wasser nicht)
		tilt = rib_tilt * sin(phase) * amp;
		albedo *= 1.0 + rib_shade * (2.0 * crest - 1.0) * amp;
		// Rauheit auf dem Rücken nur bis rib_rough.y: specular_toon macht aus dem blauen Fülllicht sonst einen harten
		// Glanzfleck, der auf der Welle zu Streifen zerfällt (Tonnendach darum nie unter 0.6)
		rough = mix(rib_rough.x, rib_rough.y, wetness * mix(0.5, crest, amp));
		metal = 0.25;  // wie das alte make()-Dach: Stahl schluckt nachts alles Licht, darum kaum metallisch

		// Blechstöße quer zu den Sicken, je Tafel ein eigener Ton
		float q = cross / seam_pitch + seed;
		float qf = fract(q);
		float d_seam = min(qf, 1.0 - qf) * seam_pitch;
		float ws = max(0.10, 1.5 * fwidth(cross));
		float seam = (1.0 - smoothstep(ws * 0.5, ws, d_seam)) * (1.0 - cap);
		albedo *= 1.0 - 0.2 * seam;
		albedo *= 1.0 + (hash21(vec2(floor(q), 2.1) + seed * 9.0) - 0.5) * 0.10 * (1.0 - cap);

		// Rostflecken 1–3 m, an den Stößen bevorzugt (dort dringt das Wasser ein)
		float rn = noise21(sc / 2.0 + seed * 31.0) + 0.12 * (1.0 - smoothstep(0.0, 0.5, d_seam)) * (1.0 - cap);
		float rust = smoothstep(0.62, 0.72, rn);
		albedo = mix(albedo, vec3(0.45, 0.26, 0.13), rust * 0.85);
		rough = mix(rough, 0.85, rust);
		metal *= 1.0 - rust;

		// Türkis-Spill des Leuchtbands am First: Weltabstand zur Firstlinie (ridge_point + s·axis), begrenzt auf die
		// Bandlänge. Nahe dem First ist das Dach fast waagerecht, darum ein Abstand im Raum, keine lokale Höhe.
		vec3 ridge_w = (MODEL_MATRIX * vec4(ridge_point, 1.0)).xyz;
		vec3 dp = world_pos - ridge_w;
		float along_w = dot(dp, axis_w);
		float d_ridge = length(dp - axis_w * along_w);
		float reach = (1.0 - smoothstep(spill_radius * 0.25, spill_radius, d_ridge))
			* (1.0 - smoothstep(spill_extent, spill_extent + 0.5, abs(along_w)));
		emission = spill_color * spill_strength * reach;
	} else {
		// ---------------------------------------------------------------- BETON
		float wall = 1.0 - step(0.5, abs(world_n.y));  // 1 = Wand, 0 = Deck- oder Unterseite
		float h;           // Meter über der Unterkante
		float col_coord;   // Spaltenkoordinate der Schlieren (1 = eine Spalte)
		vec2 sc;           // Flächenkoordinaten in Metern für Korn und Flecken
		float glow = 0.0;  // Anteil des Glut-Scheins (kind 1): dort weder Sockelnässe noch Flecken
		if (kind == 1) {
			float a = atan(local_pos.z, local_pos.x);   // Naht bei lokal -X, kameraabgewandt
			float r = length(local_pos.xz);
			h = local_pos.y - base_y;
			col_coord = (a / TAU + 0.5) * float(columns);  // Meridiane, unabhängig vom Radius
			sc = vec2(a * r, local_pos.y);
			axis_w = normalize(mat3(MODEL_MATRIX) * vec3(0.0, 1.0, 0.0));
			// kühles Himmelslicht streift die Kronen (Fresnel gegen die Kamera), nur weit oben
			float f = 1.0 - abs(dot(NORMAL, VIEW));
			albedo += vec3(0.05, 0.07, 0.12) * smoothstep(9.0, 17.0, h) * f * f;
			// Glut-Spill des Lufteinlasses: ein Schein mit Maximum an der Lippen-Oberkante (spill_y), 2 m darüber
			// aus. Waagerechte Flächen (Ober-/Unterseite der Lippe) bleiben ohne Schein, die senkrechte Außenfläche
			// der Lippe unter der Oberkante bekommt die Hälfte – voller Schein auf der ganzen Lippe ergab in Runde 0
			// zusammen mit Sockelnässe und Rost einen weinroten Ring statt eines warmen Übergangs.
			if (spill_strength > 0.0) {
				glow = 1.0 - smoothstep(spill_y, spill_y + 2.0, local_pos.y);  // 1 an der Oberkante, 0 zwei Meter darüber
				float flat_face = step(0.5, abs(local_nrm.y));
				float lip_face = 1.0 - step(spill_y, local_pos.y);
				emission = spill_color * spill_strength * glow * (1.0 - flat_face) * mix(1.0, 0.5, lip_face);
			}
		} else {
			h = world_pos.y - base_y;
			float use_x = step(abs(world_n.x), abs(world_n.z));  // Wand zeigt eher nach ±z -> Spalten über x
			float u = mix(world_pos.z, world_pos.x, use_x);
			col_coord = u / column_width;
			sc = mix(world_pos.xz, vec2(u, world_pos.y), wall);
		}

		// Betonierabschnitte: Tonsprung je Abschnitt, Fuge als dunkle Linie und sanfte V-Kippe (nur an Wänden)
		float band = h / band_pitch;
		float band_id = floor(band);
		float band_f = fract(band);
		float tone = (hash21(vec2(band_id, 3.7) + seed * 11.0) - 0.5) * 0.14;
		albedo *= 1.0 + tone * wall;
		float w = max(0.10, 1.5 * fwidth(h));
		float sd = (band_f - step(0.5, band_f)) * band_pitch;  // Abstand zur nächsten Fuge, + = darüber
		float fuge = (1.0 - smoothstep(w * 0.5, w, abs(sd))) * wall;
		albedo *= 1.0 - 0.15 * fuge;
		float g = clamp(sd / w, -1.0, 1.0);
		tilt = -0.15 * g * (1.0 - g * g) * 2.6 * wall;  // über der Fuge kippt die Fläche nach unten, darunter nach oben

		// Regenschlieren: 40 % der Spalten, 0,3–0,6 m breit, entlang der Höhe wolkig, unten dunkler (streak_depth)
		float col_id = floor(col_coord);
		float col_f = fract(col_coord);
		float aa = max(fwidth(col_coord), 1e-4);
		float present = step(hash21(vec2(col_id, 1.3) + seed * 17.0), 0.4);
		float half_w = mix(0.25, 0.5, hash21(vec2(col_id, 5.9) + seed * 17.0));
		float lateral = 1.0 - smoothstep(half_w - aa, half_w + aa, abs(col_f - 0.5));
		float run = smoothstep(0.30, 0.65, noise21(vec2(col_id * 1.7 + seed * 23.0, h / 8.0)));
		float streak = present * lateral * run;
		streak = mix(streak, 0.12, smoothstep(0.25, 0.6, aa));  // Ferne: Spalten unter ~3 px -> Mittelwert
		float depth = streak_depth * mix(0.5, 1.0, 1.0 - smoothstep(0.0, 12.0, h));
		albedo *= 1.0 - streak * depth * wall;

		// feuchter Sockel, Moos/Rost nahe dem Fuß, grobes Korn – alles außerhalb des Glut-Scheins (glow)
		float wet = (1.0 - smoothstep(0.0, 1.5, h)) * smoothstep(0.0, 0.5, wetness) * (1.0 - glow);
		albedo *= 1.0 - 0.25 * wet;
		rough = mix(0.9, 0.6, wet);
		float patch = noise21(sc / 3.0 + seed * 41.0);
		float pick = step(1.0 - 0.5 * stain_rust, noise21(sc / 5.0 + vec2(19.0, 7.0)));  // Rost nur mit stain_rust
		vec3 stain_col = mix(vec3(0.30, 0.34, 0.24), vec3(0.45, 0.28, 0.16), pick);
		float stain = smoothstep(0.45, 0.75, patch) * (1.0 - smoothstep(0.5, 3.0, h)) * (1.0 - glow);
		albedo = mix(albedo, stain_col, stain_amount * stain);
		float grain = hash21(floor(sc * 2.5) + seed * 7.0);
		albedo *= 1.0 + (grain - 0.5) * 0.08;
	}

	// Normale entlang der Tangente kippen (Fugen ±0.15, Sicken bis ±0.3 – beides unter der Umriss-Schwelle 0.35)
	vec3 axis_v = normalize(mat3(VIEW_MATRIX) * axis_w);
	NORMAL = normalize(NORMAL + tilt * axis_v);
	ALBEDO = max(albedo, vec3(0.0));
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emission;
}
