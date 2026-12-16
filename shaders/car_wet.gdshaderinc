// car_wet.gdshaderinc – NÄSSE AUF WAGEN (Regennacht Teil 3): Lack und Scheiben werden im Regen nass.
//
// WAS: Auf flachen Flächen (Dach, Haube) stehen Wasserperlen, an steilen (Türen, Scheiben, Heck) laufen Rinnsale herunter –
// dieselbe Logik wie auf den Fassadenscheiben (facade.gdshader „REGEN AUF GLAS“: schmale Bahnen, je Bahn ein eigener
// Tropfenzug mit eigenem Tempo, die Normale kippt quer zur Bahn), nur im OBJEKTRAUM des Wagens: Er trägt seine Tropfen mit,
// sie „schwimmen“ beim Fahren nicht über das Blech. Solange es regnet, schlagen neue Tropfen ein: Die Perle blitzt kurz auf
// und wächst nach – das Dach funkelt. Dazu der Wasserfilm: glatter, voller Klarlack, kräftigere Spiegelung.
// Die Shader (car_paint, car_glass_textured, car_glass_clear) entscheiden selbst, was sie aus Relief und Masken machen.
//
// WOHER: Alle Wagen teilen sich EIN Material je Flächenklasse (vehicle_builder._class_material) – darum kein Material-
// Parameter und keine Instanz-Uniform, sondern drei Shader-Globals (project.godot [shader_globals]):
//   sw2_wet       x Nässe der Wagen 0..1 (material_library.set_street_wetness: folgt der Straßennässe, hinkt dem Regen
//                 also nach – 18 s nass, 75 s trocken), y Regen JETZT 0..1, z Stärke auf Lack, w Stärke auf Glas
//                 (Config.WET_CARS aus = z und w 0: die Shader rechnen dann wörtlich wie vor Teil 3)
//   sw2_wet_tune  x Relief der Perlen, y Relief der Rinnsale, z Zuschlag der Neon-Spiegelung, w Glanzsichel der Tropfen
//                 (Config.WET_CAR_*, gesetzt in world_environment_builder.gd)
//   sw2_wet_far   Stärke des Fernbilds 0..1 (Config.WET_CAR_FAR, ebenfalls dort gesetzt)
//
// LOOK-FALLEN: Perlen und Rinnsale sind bewusst DICK (Perle 4–7 cm, Rinnsal rund 5 cm) – bei Zoom 36 ist ein Bildpunkt
// 2,4 cm, echte 5-mm-Tropfen wären nur Flimmern. Jede Lage blendet über die Bildpunktgröße (px) aus, bevor sie kleiner als
// drei bis vier Bildpunkte wird. Kein texture() hier (nur ALU): darf hinter einem Uniform-if stehen.
// FERNBILD (Nacharbeit 12.11.): Aus Spielhöhe (Startzoom 36, ein Wagen ist 60–100 Bildpunkte groß) blieben von den Perlen
// nur Punkte von 2–4 Bildpunkten – der Wagen sah im Spielbild gesprenkelt aus, nicht nass. Was man aus der Entfernung an
// einem nassen Wagen sieht, sind FLÄCHEN: stehendes Wasser auf Dach und Haube. Darum blendet ab rund Zoom 16 (voll ab rund
// Zoom 29) ein eigenes Bild ein: Wasserlachen von 25–60 cm (film) – dunkler, spiegeln kräftiger, ihr Rand ist ein Wulst
// (die Normale kippt nach außen) und trägt dieselbe Sichel wie die Perlen, also nur am kameraabgewandten Rand. Ein
// geschlossener heller Rand sah aus wie Kreidekringel (Probebild). Dazu die grobe Lage dicker Tropfen (9–16 cm) dichter und
// heller und Einschlag-Funken des Regens. In der Lache stehen keine Perlen.
// px IST AUF EINEM DACH GRÖSSER ALS DER NENNWERT: Die Kamera sieht es unter 40°, ein Bildpunkt deckt in Blickrichtung das
// 1,56-fache (Zoom 36: 3,8 cm statt 2,4). Alle Schwellen hier meinen dieses px.
// ZEIT ALS PARAMETER (t), nicht TIME: Ein Shader mit discard, der TIME im Fragment liest, gilt für Godot als „animiert“ –
// die Schatten aller Lichter um den Wagen würden dann in jedem Bild neu gezeichnet. car_glass_clear (discard für die
// abgesenkte Scheibe) reicht die Zeit darum als Varying aus vertex() herein; die anderen übergeben TIME direkt.

global uniform vec4 sw2_wet;
global uniform vec4 sw2_wet_tune;
global uniform float sw2_wet_far;   // Stärke des FERNBILDS 0..1 (Config.WET_CAR_FAR, world_environment_builder.gd); 0 = ohne

const float CW_BEAD_CELL = 0.095;   // große Perlen: Raster in Metern (Perle 4–7 cm)
const float CW_BEAD_FINE = 0.045;   // kleine Perlen, nur aus der Nähe (2–3,5 cm)
const float CW_BEAD_FAR = 0.20;     // grobe Lage aus der Ferne (9–16 cm), Teil des Fernbilds
const float CW_FAR_FROM = 0.017;    // FERNBILD: blendet ab so vielen Metern je Bildpunkt ein (rund Zoom 16) ...
const float CW_FAR_FULL = 0.030;    // ... und ist ab hier voll da (rund Zoom 29)
const float CW_FAR_END = 0.085;     // ab hier blendet es wieder aus (jenseits von Zoom 70: Lachen unter 4 Bildpunkten)
const float CW_FAR_FILL = 0.62;     // Anteil besetzter Zellen der groben Lage bei voller Nässe
const float CW_FAR_GAIN = 1.2;      // Glanzpunkte im Fernbild um so viel heller (1 + Wert): unter einem Bildpunkt mitteln sie sich weg
const float CW_SHEET_FREQ = 2.0;    // Wasserlachen auf Dach und Haube: Rauschzellen je Meter (Lachen 25–60 cm)
const float CW_SHEET_FROM = 0.50;   // Rauschwert, ab dem Wasser steht (kleiner = mehr Fläche; 0,50 = knapp die Hälfte)
const float CW_SHEET_EDGE = 0.10;   // Breite des Randwulsts in Rauschwerten (rund 4–8 cm)
const float CW_SHEET_TILT = 0.9;    // Neigung des Wulsts (x sw2_wet_tune.x; 0,9 = rund 40°)
const float CW_SHEET_AMOUNT = 1.0;  // Stärke der Lachen (0 = keine)
const float CW_SPLASH_CELL = 0.14;  // Einschlag-Funken: Raster in Metern (ein Funke 5 cm = 2 Bildpunkte bei Zoom 36)
const float CW_SPLASH_DUTY = 0.10;  // Anteil der Zeit, den eine Zelle funkt
const float CW_SPLASH_AMOUNT = 1.0; // Stärke der Funken (0 = keine)
const float CW_BEAD_FILL = 0.66;    // Anteil besetzter Rasterzellen bei voller Nässe
const float CW_LANES = 8.0;         // Rinnsal-Bahnen je Meter
const float CW_RUN_HALF = 0.21;     // halbe Breite eines Rinnsals in Bahnbreiten (rund 5 cm ganz)
const float CW_RUN_FREQ = 3.4;      // Tropfenzüge je Meter Höhe
const float CW_RUN_SPEED = 1.5;     // Lauftempo (Rauschphasen je Sekunde, je Bahn 0,5..1,4-fach)
const float CW_RUN_SWAY = 0.16;     // seitliches Schlängeln in Bahnbreiten

float cw_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 cw_hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float cw_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cw_hash(i), cw_hash(i + vec2(1.0, 0.0)), f.x),
		mix(cw_hash(i + vec2(0.0, 1.0)), cw_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Eine Lage Perlen im Raster cell (Meter). xy = Neigung der Kuppel (nach außen, wächst zum Rand), z = Kern 0..1,
// w = Einschlag 0..1 (nur bei Regen: ein neuer Tropfen trifft die Perle, sie blitzt kurz und wächst nach).
// fill = Anteil besetzter Zellen.
vec4 cw_beads(vec2 p, float cell, float fill, float rain, float t) {
	vec2 g = p / cell;
	vec2 id = floor(g);
	float on = step(cw_hash(id + vec2(17.3, 4.9)), fill);
	float r = mix(0.22, 0.40, cw_hash(id + vec2(5.1, 9.7)));
	float hit = 0.0;
	if (rain > 0.01) {
		float phase = fract(t * (0.25 + 0.35 * cw_hash(id + vec2(2.2, 8.1))) + cw_hash(id + vec2(1.7, 3.3)));
		r *= mix(1.0, 0.55 + 0.45 * smoothstep(0.0, 0.35, phase), rain);
		hit = rain * (1.0 - smoothstep(0.0, 0.14, phase));
	}
	vec2 c = 0.5 + (cw_hash2(id) - 0.5) * (1.0 - 2.0 * r);   // Mitte verwürfelt, die Perle bleibt in ihrer Zelle
	vec2 d = (fract(g) - c) / r;
	float q = length(d);
	float inside = (1.0 - smoothstep(0.80, 1.0, q)) * on;
	return vec4(d * inside, inside, hit * inside);
}

// Rinnsale an einer steilen Fläche: u = waagerecht entlang der Fläche (m), hgt = Höhe (m), amount 0..1 = wie viele Bahnen
// laufen. x = Lage quer im Rinnsal (-1..1), y = Wellung längs (-0,5..0,5), z = Stärke 0..1.
vec3 cw_rivulets(float u, float hgt, float amount, float t) {
	float lane = u * CW_LANES;
	float id = floor(lane);
	float sway = (cw_noise(vec2(id * 7.3 + 0.5, hgt * 6.0)) - 0.5) * 2.0 * CW_RUN_SWAY;
	float x = fract(lane) - 0.5 - sway;
	float speed = CW_RUN_SPEED * (0.5 + 0.9 * cw_hash(vec2(id, 1.0)));
	float drop = cw_noise(vec2(id * 3.1, hgt * CW_RUN_FREQ + t * speed));
	float from = mix(0.82, 0.46, amount);
	float run = smoothstep(from, from + 0.16, drop) * (1.0 - smoothstep(CW_RUN_HALF * 0.55, CW_RUN_HALF, abs(x)));
	return vec3(clamp(x / CW_RUN_HALF, -1.0, 1.0), drop - 0.5, run);
}

// Tropfenbild an einem Punkt des Wagens.
//   p      Ort im Wagen in Metern (Objektraum, Maßstab eingerechnet), n_obj Normale im Objektraum
//   up     y der WELT-Normalen (der Regen fällt in der Welt): > 0,7 flach = Perlen, darunter steil = Rinnsale, Unterseite trocken
//   px     Meter je Bildpunkt (fwidth des Orts) – blendet jede Lage aus, bevor sie flimmert
//   wet    Nässe 0..1 (Perlen und Bahnen kommen und gehen mit ihr), rain Regen jetzt 0..1, t Zeit in Sekunden
// bump:  Störung der Normalen im OBJEKTRAUM (zur Normalen addieren, dann normalisieren)
// mask:  x Perlen-Kern, y Rinnsal, z beides (Tropfen überhaupt), w Rand des Tropfens (0 Mitte .. 1 Rand), jeweils 0..1
// spark: Einschlag-Blitz der Perlen und Einschlag-Funken des Fernbilds 0..1 (nur bei Regen)
// film:  FERNBILD – x stehendes Wasser 0..1 (Lache auf Dach/Haube), y ihr Randwulst 0..1; aus der Nähe beides 0
void car_wet_drops(vec3 p, vec3 n_obj, float up, float px, float wet, float rain, float t, out vec3 bump, out vec4 mask, out float spark, out vec2 film) {
	float flat_k = smoothstep(0.35, 0.72, up);
	float steep_k = (1.0 - smoothstep(0.50, 0.86, up)) * smoothstep(-0.45, -0.10, up);
	float far_k = clamp(sw2_wet_far, 0.0, 1.0);
	float far = smoothstep(CW_FAR_FROM, CW_FAR_FULL, px) * (1.0 - smoothstep(CW_FAR_END, CW_FAR_END * 1.4, px)) * far_k;
	float lod_big = (1.0 - smoothstep(0.22, 0.50, px / CW_BEAD_CELL)) * (1.0 - 0.6 * far);
	float lod_fine = 1.0 - smoothstep(0.30, 0.70, px / CW_BEAD_FINE);
	float lod_far = mix(smoothstep(0.014, 0.030, px), smoothstep(CW_FAR_FROM, CW_FAR_FULL, px), far_k) * (1.0 - smoothstep(0.30, 0.70, px / CW_BEAD_FAR));
	float lod_run = 1.0 - smoothstep(0.26, 0.60, px * CW_LANES);
	bump = vec3(0.0);
	mask = vec4(0.0);
	spark = 0.0;
	film = vec2(0.0);
	// Perlen auf Dach und Haube (waagerechte Ebene des Wagens); stellenweise dichter, stellenweise fast keine
	if (flat_k > 0.002) {
		float patchy = 0.45 + 1.1 * cw_noise(p.xz * 2.3 + vec2(4.1, 7.7));
		// FERNBILD: Wasserlachen (stehendes Wasser zwischen den Perlenfeldern), nur solange sie mehrere Bildpunkte groß sind
		if (far > 0.002 && CW_SHEET_AMOUNT > 0.0) {
			vec2 sq = p.xz * CW_SHEET_FREQ + vec2(11.3, 5.7);
			float sheet_n = cw_noise(sq);
			float sheet_k = far * flat_k * wet * CW_SHEET_AMOUNT;
			float from = CW_SHEET_FROM + 0.25 * (1.0 - wet);   // beim Trocknen schrumpfen die Lachen
			film.x = smoothstep(from, from + CW_SHEET_EDGE, sheet_n) * sheet_k;
			film.y = (1.0 - smoothstep(0.0, CW_SHEET_EDGE, abs(sheet_n - from - 0.5 * CW_SHEET_EDGE))) * sheet_k;
			// Randwulst: Die Normale kippt von der Lache weg nach außen (Gefälle des Rauschens zeigt hinein)
			vec2 sheet_g = vec2(cw_noise(sq + vec2(0.16, 0.0)), cw_noise(sq + vec2(0.0, 0.16))) - sheet_n;
			vec2 sheet_out = -sheet_g / max(length(sheet_g), 0.0005);
			bump += vec3(sheet_out.x, 0.0, sheet_out.y) * (film.y * CW_SHEET_TILT * sw2_wet_tune.x);
		}
		vec4 coarse = cw_beads(p.xz + vec2(8.3, 2.6), CW_BEAD_FAR, mix(0.5, CW_FAR_FILL, far_k) * wet * patchy, rain, t) * (lod_far * flat_k * (1.0 - film.x));
		vec4 big = cw_beads(p.xz, CW_BEAD_CELL, CW_BEAD_FILL * wet * patchy, rain, t) * (lod_big * flat_k * (1.0 - coarse.z) * (1.0 - film.x));
		vec4 fine = cw_beads(p.xz + vec2(3.7, 1.9), CW_BEAD_FINE, 0.5 * wet * patchy, rain, t) * (lod_fine * flat_k * (1.0 - big.z) * (1.0 - film.x));
		vec2 tilt = coarse.xy + big.xy + fine.xy * 0.8;
		bump += vec3(tilt.x, 0.0, tilt.y) * sw2_wet_tune.x;
		mask.x = max(max(coarse.z, max(big.z, fine.z)), film.y);   // der Wulst der Lache zählt als Tropfen: Sichel, Spiegelung
		mask.w = clamp(length(tilt), 0.0, 1.0);
		spark = max(coarse.w, max(big.w, fine.w));
		// FERNBILD: Einschlag-Funken – der Regen spritzt auf Dach und Haube auf. Je Zelle und Takt ein Funke an gewürfelter Stelle.
		if (rain > 0.01 && far > 0.002 && CW_SPLASH_AMOUNT > 0.0) {
			vec2 sg = p.xz / CW_SPLASH_CELL + vec2(2.7, 9.1);
			vec2 sid = floor(sg);
			float beat = t * (0.9 + 0.8 * cw_hash(sid + vec2(6.6, 1.2))) + cw_hash(sid + vec2(3.9, 7.4)) * 9.0;
			float ph = fract(beat);
			vec2 sc = 0.5 + (cw_hash2(sid + floor(beat) * vec2(1.3, 2.1)) - 0.5) * 0.5;
			float sd = length(fract(sg) - sc);
			float flash = (1.0 - smoothstep(0.0, CW_SPLASH_DUTY, ph)) * (1.0 - smoothstep(0.12, 0.26, sd));
			spark = max(spark, flash * rain * far * flat_k * CW_SPLASH_AMOUNT);
		}
	}
	// Rinnsale an Türen, Scheiben, Front und Heck: Bahnen entlang der längeren waagerechten Achse der Fläche
	if (steep_k > 0.002) {
		bool side = abs(n_obj.x) > abs(n_obj.z);
		float u = side ? p.z : p.x;
		vec3 across = side ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 run = cw_rivulets(u, p.y, wet * mix(0.45, 1.0, rain), t);
		float k = run.z * lod_run * steep_k;
		bump += (across * run.x * 1.3 + vec3(0.0, 1.0, 0.0) * run.y * 0.7) * (k * sw2_wet_tune.y);
		mask.y = k;
		// dazwischen hängende Tropfen (nur aus der Nähe)
		vec4 hang = cw_beads(vec2(u, p.y) + vec2(1.3, 6.1), CW_BEAD_FINE * 1.25, 0.42 * wet, 0.0, t) * (lod_fine * steep_k * (1.0 - k));
		bump += (across * hang.x + vec3(0.0, 1.0, 0.0) * hang.y) * (0.8 * sw2_wet_tune.x);
		mask.x = max(mask.x, hang.z);
		mask.w = max(mask.w, max(abs(run.x) * k, clamp(length(hang.xy), 0.0, 1.0)));
	}
	mask.z = max(mask.x, mask.y);
	// Der dunkle Rand der Linse nur, solange ein Tropfen mehrere Bildpunkte groß ist: Aus Spielhöhe (Zoom 36) wurde er zu
	// Pfeffer-und-Salz-Rauschen, das die Lackfarbe vergraute (gelbes Taxi sah sandig aus statt nass).
	mask.w *= 1.0 - smoothstep(0.014, 0.030, px);
}

// Aus der Ferne wird ein Glanzpunkt kleiner als ein Bildpunkt und mittelt sich weg: so viel heller darf er dann sein
// (1 nah .. 1 + CW_FAR_GAIN im Fernbild; ohne Fernbild wie vor der Nacharbeit 1 .. 1,8), damit der nasse Wagen aus
// Spielhöhe noch funkelt.
float car_wet_far_gain(float px) {
	return 1.0 + mix(0.8 * smoothstep(0.014, 0.040, px), CW_FAR_GAIN * smoothstep(CW_FAR_FROM, CW_FAR_FULL, px), clamp(sw2_wet_far, 0.0, 1.0));
}

// Leuchten der Tropfen (Sichel, Einschlag, Rand der Wasserlache) je Bildpunkt gedeckelt: Einzelpunkte dürfen hell sein, aber
// nicht über die Glow-Schwelle 1,6 – sonst läge um jeden nassen Wagen ein Schein. amount = Stärke x sw2_wet_tune.w.
vec3 car_wet_glint(vec3 tint, float amount) {
	return tint * min(amount, 1.75);
}
