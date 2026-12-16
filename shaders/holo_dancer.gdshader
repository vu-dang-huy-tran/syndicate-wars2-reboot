// holo_dancer.gdshader – DIE HOLO-TÄNZERIN (scripts/effects/holo_dancer.gd): eine durchgehende, gehäutete Frauenfigur als
// Projektion. Nutzer 2026-10-14: „das muss sexy sein“ – die Form soll lesbar bleiben, also:
//   * NUR DIE VORDERSTE FLÄCHE (depth_prepass_alpha): Additiv ohne Tiefe schienen Rückseite, ferner Arm und Haare durch
//     den Körper, die Figur wurde zur Röntgenpuppe (so sah die alte aus Kugeln und Röhren aus).
//   * Heller Umriss (Fresnel), kaum gefüllte Fläche (Nutzer: „etwas transparenter“) – die Kurven zeichnet der Rand.
//   * KLEIDUNG AUS DER PUNKTFARBE (tools/holo_dancer/build_holo_dancer.py): r = 0,5 + Abstand zur Stoffkante · 5,
//     g = Kleidungsstück (0 Body, 0,33 Handschuhe, 0,66 Strümpfe, 1 Schuhe/Halsband), b = 1 Auge. Der Abstand wird über die
//     Dreiecke interpoliert, die Kante (r = 0,5) läuft daher glatt quer durch das Netz.
//   * Stoff: dichter, Lack-Glanz in der Mitte der Rundungen, Strümpfe als Netz (Rauten aus der UV-Karte).
//   * KEINE BLENDFLECKEN (Nutzer 2026-10-14: „die Blendflecken stören“): Säume, Glanzlichter, Augen und Abtastlinie
//     bleiben UNTER der Glow-Schwelle (1,6 nach Belichtung 1,15 → hier höchstens ~1,3 je Kanal), nichts blüht auf.
//   * Eine helle Abtastlinie wandert alle 6 s langsam hinauf.
//   * STÄNDIGE PROJEKTIONSSTÖRUNGEN (Nutzer 2026-10-20: „Das muss klarer werden, dass die Hologramme sind. Mehr
//     Bildstörungen bei den Girls“ – löst das „die sollen nicht flackern“ vom 14.10. ab). Jede Tänzerin hat ihren eigenen
//     Takt (Zufall aus ihrem Fußpunkt + time_offset), Stellschrauben unten unter RUHESTÖRUNGEN:
//       - grobe Rasterzeilen, die langsam hinaufwandern: Abstand in BILDPUNKTEN (LINE_PX), gestuft nach Zoom, damit sie
//         bei 60–120 px Figurenhöhe sichtbar bleiben und trotzdem nie flimmern (Stufenwechsel weich, Schrägflächen per
//         fwidth ausgeblendet wie in facade.gdshader); das dunkelste Drittel jeder Lücke ist DURCHSICHTIG (fällt aus der
//         Tiefen-Vorstufe: Wasser, Nebel und Lichtkegel dahinter scheinen durch, sonst stanzte die Figur sie aus),
//       - rot/cyan-Farbsaum am Umriss (rechts rot, links cyan – wie ein verrutschter Farbauszug),
//       - Projektionsschein von unten (Füße heller, klingt bis zur Hüfte aus),
//       - leises Grundflackern,
//       - alle 2,6–4,4 s ein Störband, das über die Figur läuft (heller, Rauschpunkte, Wellen zur Seite),
//       - alle ~3–8 s ein Riss-Schub (0,14–0,34 s): waagerechte Scheiben springen seitlich, rot/cyan getrennt, mit hellen
//         Rissnähten, am Anfang ein kurzer Helligkeitseinbruch,
//       - alle 3,5–6,5 s ein Aussetzer (0,05–0,12 s): die ganze Figur oder nur ihr oberer/unterer Teil fast weg und durchsichtig.
//     Ein Treffer (glitch) bleibt deutlich stärker: Versatz 0,3 statt 0,13, 60 % der Scheiben, Stroboskop.
//   * ZERSCHOSSEN (Nutzer 2026-10-20: „warum gehen die holo tänzer nicht kaputt wenn ich die beschieße?“): NUR solange die
//     Instanzwerte glitch/dissolve über 0 stehen (holo_dancer.gd flicker/shatter, gesetzt von props.gd) – Bänder reißen
//     seitlich, Farben spalten sich rot/cyan, Ausfallzeilen, Stroboskop; dissolve zerlegt die Figur von oben in Lichtwürfel
//     mit hellem Saum. Bei 0 bleibt alles wie oben (ein einheitlicher Zweig je Figur, kostet nichts).
// Alles in MODELL-Einheiten (Figur ~1,8 hoch), damit Säume und Risse bei 4,6 m und 22 m gleich aussehen.
shader_type spatial;
render_mode unshaded, blend_add, depth_prepass_alpha, cull_back, shadows_disabled, fog_disabled;

uniform vec3 skin_color : source_color = vec3(1.0, 0.32, 0.72);
uniform vec3 skin_color_top : source_color = vec3(0.75, 0.45, 1.0);
uniform vec3 suit_color : source_color = vec3(0.45, 0.2, 1.0);
uniform vec3 trim_color : source_color = vec3(1.0, 0.55, 0.9);
uniform vec3 eye_color : source_color = vec3(0.6, 1.0, 1.0);
uniform float intensity = 1.0;
instance uniform float time_offset = 0.0;
instance uniform float glitch = 0.0;     // 0..1 Störung beim Zerschießen, sonst 0
instance uniform float dissolve = 0.0;   // 0..1 Zerfall in Lichtsplitter, sonst 0
uniform float model_height = 1.8;

// ---- RUHESTÖRUNGEN: Stellschrauben (Nutzer 2026-10-20). In holo_dancer_hair.gdshader GLEICH halten – Haar und Kopf
// reißen nur dann zusammen, wenn beide denselben Takt und dieselben Scheiben rechnen.
uniform float idle_glitch : hint_range(0.0, 2.0) = 1.0;   // Gesamtstärke (0 = ruhige Figur wie bis 20.10., 2 = doppelt)
const float FILL_SKIN = 0.07;         // Füllung der Haut (vorher 0,045) – trägt die Rasterzeilen, bleibt durchsichtig
const float FILL_SUIT = 0.045;        // Füllung des Stoffs (vorher 0,025)
const float LINE_PX = 5.0;            // Rasterzeilen: Abstand in Bildpunkten an der Figur (gestuft: 5–10 px je Zoom)
const float LINE_DEPTH = 0.55;        // Rasterzeilen: so viel dunkler ist die Lücke zwischen zwei Zeilen (0..1)
const float LINE_GAP = 0.3;          // Rasterzeilen: das dunkelste Drittel jeder Lücke ist DURCHSICHTIG (schreibt keine Tiefe –
                                     // Wasser, Nebel und Lichtkegel hinter der Figur scheinen durch)
const float LINE_SPEED = 0.05;        // Rasterzeilen: wandern hinauf (Modellmeter je s)
const vec2 TEAR_EVERY = vec2(4.5, 6.0);   // Riss-Schub: Takt je Tänzerin (s); jeder Schub ±40 % versetzt → alle ~3–8 s
const vec2 TEAR_TIME = vec2(0.14, 0.34);  // Riss-Schub: Dauer (s)
const float TEAR_SHIFT = 0.13;        // Riss: größter Seitenversatz einer Scheibe (Modellmeter; Treffer: 0,3)
const float TEAR_ROWS = 0.4;          // Riss: Anteil der Scheiben, die springen (Treffer: bis 0,6)
const float TEAR_RATE = 18.0;         // Riss: neue Scheibenmuster je s
const vec2 BAND_EVERY = vec2(2.6, 4.4);   // Störband: Takt (s)
const float BAND_TIME = 1.0;          // Störband: Laufzeit über die ganze Figur (s)
const float BAND_WIDTH = 0.075;       // Störband: halbe Höhe (Anteil der Figur)
const float BAND_WOBBLE = 0.05;       // Störband: seitliches Wellen (Modellmeter)
const float BAND_GAIN = 0.9;          // Störband: Aufhellung im Band (dazu kühler Schleier und Rauschpunkte)
const vec2 DROP_EVERY = vec2(3.5, 6.5);   // Aussetzer: Takt (s)
const vec2 DROP_TIME = vec2(0.05, 0.12);  // Aussetzer: Dauer (s)
const float DROP_LEVEL = 0.15;        // Aussetzer: Resthelligkeit
const float FRINGE = 0.4;             // rot/cyan-Farbsaum am Umriss, ständig (im Riss und im Band dreifach)
const float FLICKER = 0.05;           // Grundflackern (± Anteil der Helligkeit, 13 Sprünge je s)
const float BASE_GLOW = 0.5;          // Projektionsschein von unten: Zusatz an den Füßen (Anteil), bis zur Hüfte abklingend

varying vec3 v_model;
varying flat vec4 v_idle;   // x Uhr dieser Tänzerin (s), y Riss-Takt (-1 = kein Riss), z Zufall des Riss-Schubs, w Mitte des Störbands (-9 = keins)
varying flat vec4 v_drop;   // x Helligkeit (Grundflackern), y Aussetzer-Rest (1 = keiner), z Grenze (Anteil der Höhe), w Seite (1 darüber, -1 darunter, 0 ganz)
varying flat float v_lod;   // Zeilen-Stufe: log2(Zeilen je Modellmeter)

// Kleiner Zufall je Band und Störtakt (Hash ohne Textur)
float sw2_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Ereignis-Takt je Tänzerin: Zyklen der Länge len (aus every je Figur gewürfelt), je Zyklus EIN Ereignis an zufälliger
// Stelle in den ersten 40 % – zwei Ereignisse liegen damit 0,6–1,4 Zyklen auseinander. Ergebnis: Fortschritt 0..1 des
// laufenden Ereignisses, sonst -1; id = Zufall dieses Ereignisses.
float sw2_event(float t, float seed, vec2 every, vec2 dur_range, float salt, out float id) {
	float len = mix(every.x, every.y, sw2_hash(vec2(seed * 31.7, salt)));
	float c = floor(t / len);
	float dur = mix(dur_range.x, dur_range.y, sw2_hash(vec2(c + salt, seed * 17.3)));
	float start = sw2_hash(vec2(c * 1.37 + seed, salt + 4.1)) * len * 0.4;
	id = sw2_hash(vec2(c + 0.31, salt + seed * 5.9));
	float p = (t - c * len - start) / dur;
	return (p >= 0.0 && p < 1.0) ? p : -1.0;
}

// Riss: Versatz -1..1 der waagerechten Scheibe, in der y01 liegt (0 = bleibt stehen). Nie ganz klein – eine gerissene
// Scheibe springt sichtbar. rows = Scheiben je Figurenhöhe (wechselt mit jedem Takt).
float sw2_tear_row(float y01, float tick, float id, out float rows) {
	rows = mix(6.0, 15.0, sw2_hash(vec2(tick, id * 7.0)));
	float row = floor(y01 * rows);
	float pick = step(1.0 - TEAR_ROWS, sw2_hash(vec2(row + id * 13.0, tick)));
	float s = sw2_hash(vec2(row + 5.3, tick + id)) * 2.0 - 1.0;
	return sign(s) * (0.35 + 0.65 * abs(s)) * pick;
}

void vertex() {
	v_model = VERTEX;
	float y01 = VERTEX.y / model_height;
	float k = idle_glitch;
	// Eigener Takt je Tänzerin: Fußpunkt (Weltlage der Figur) + time_offset aus holo_dancer.gd
	vec3 origin = MODEL_MATRIX[3].xyz;
	float seed = sw2_hash(origin.xz * 0.173 + vec2(origin.y * 0.71, 3.3));
	float t = TIME + time_offset + seed * 61.0;
	// Riss-Schub
	float tear_id;
	float tear_p = sw2_event(t, seed, TEAR_EVERY, TEAR_TIME, 1.0, tear_id);
	float tick = (tear_p >= 0.0 && k > 0.0) ? floor(t * TEAR_RATE) : -1.0;
	// Störband (läuft je nach Zufall hinauf oder hinunter)
	float band_id;
	float band_p = sw2_event(t, seed, BAND_EVERY, vec2(BAND_TIME), 2.0, band_id);
	float band_c = -9.0;
	if (band_p >= 0.0 && k > 0.0) {
		band_c = band_id < 0.5 ? mix(-0.2, 1.2, band_p) : mix(1.2, -0.2, band_p);
	}
	// Grundflackern, Einbruch am Anfang jedes Riss-Schubs, Aussetzer (ganz oder nur oben/unten)
	float bright = 1.0 + FLICKER * k * (sw2_hash(vec2(floor(t * 13.0), seed * 9.1)) * 2.0 - 1.0);
	if (tear_p >= 0.0 && tear_p < 0.2) {
		bright *= mix(1.0, 0.45, min(k, 1.0));
	}
	float drop_id;
	float drop_p = sw2_event(t, seed, DROP_EVERY, DROP_TIME, 3.0, drop_id);
	vec3 drop = vec3(1.0, 0.0, 0.0);
	if (drop_p >= 0.0 && k > 0.0) {
		drop.x = mix(1.0, DROP_LEVEL, min(k, 1.0));
		if (drop_id > 0.45) {
			drop.y = mix(0.3, 0.75, fract(drop_id * 7.13));
			drop.z = fract(drop_id * 3.7) < 0.5 ? 1.0 : -1.0;
		}
	}
	// Zeilen-Stufe: Bildpunkte je Modellmeter am Fußpunkt (für die ganze Figur gleich, also gleichmäßige Zeilen)
	vec3 up_view = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz;
	float depth = max(-(VIEW_MATRIX * vec4(origin, 1.0)).z, 0.5);
	float px_unit = length(up_view.xy) * 0.5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / depth;
	v_lod = log2(clamp(px_unit / LINE_PX, 3.0, 400.0));
	v_idle = vec4(t, tick, tear_id, band_c);
	v_drop = vec4(bright, drop);

	// Seitlicher Versatz in BILDRICHTUNG (Kamera-Rechts im Modellraum; die Figur ist gleichmäßig skaliert)
	vec3 right = normalize(transpose(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[0].xyz);
	float shift = 0.0;
	if (tick >= 0.0) {
		float rows;
		shift += sw2_tear_row(y01, tick, tear_id, rows) * TEAR_SHIFT;
		shift += (sw2_hash(vec2(tick, 9.1 + tear_id)) - 0.5) * 0.03;
	}
	if (band_c > -5.0) {
		// x * x statt pow(x, 2.0): pow mit negativer Basis ist in GLSL undefiniert – im Vertex-Shader kam NaN heraus, die
		// Dreiecke unter der Bandmitte verschwanden (Figur „wischte“ sich weg) bzw. wurden zu Splittern verzerrt
		float bd = (y01 - band_c) / BAND_WIDTH;
		float b = exp(-bd * bd);
		shift += sin(y01 * 70.0 + t * 45.0) * BAND_WOBBLE * b;
	}
	shift *= k;
	// Risse beim Zerschießen: einzelne waagerechte Bänder springen seitlich, 22 neue Muster je Sekunde, die Bandbreite wechselt mit
	if (glitch > 0.0) {
		float gtick = floor(TIME * 22.0);
		float grows = mix(5.0, 16.0, sw2_hash(vec2(gtick, 1.7)));
		float band = floor(y01 * grows);
		float pick = step(1.0 - 0.6 * glitch, sw2_hash(vec2(band, gtick)));
		shift += (sw2_hash(vec2(band + 5.3, gtick)) - 0.5) * 0.3 * glitch * pick;
		shift += (sw2_hash(vec2(gtick, 9.1)) - 0.5) * 0.06 * glitch;
	}
	if (isnan(shift) || isinf(shift) || any(isnan(right))) {   // Sicherung: ein NaN-Punkt zerreißt ganze Dreiecke
		shift = 0.0;
		right = vec3(0.0);
	}
	VERTEX += right * shift * model_height / 1.8;
}

void fragment() {
	float t = v_idle.x;
	float k = idle_glitch;
	float hy = v_model.y / model_height;   // ungeklemmt: Störband, Risse und Aussetzer
	float h = clamp(hy, 0.0, 1.0);
	// MSAA (4x im Spiel) wertet an Fingern, Zehen, Augen und Absatzspitze Abtastpunkte JENSEITS der Dreieckskante aus;
	// die gemittelten Normalen heben sich dort auf, normalize() liefert NaN – und EIN NaN-Bildpunkt blähte der Glow zu
	// einem grellen Ball mit Punkt in der Mitte auf (Nutzer: „die Blendflecken stören“, in der Vorschau ohne MSAA nie).
	vec3 n = NORMAL;
	if (any(isnan(n)) || dot(n, n) < 1e-6) {
		n = VIEW;
	}
	float facing = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.4);

	// Rasterzeilen, wandern langsam hinauf. Zwei Stufen (n und 2n Zeilen je Modellmeter, die Spitzen der groben liegen auf
	// denen der feinen) werden je Zoom überblendet – so bleibt der Abstand 5–10 Bildpunkte und nichts springt. Wo eine
	// schräge Fläche (Schultern, Scheitel von oben) die Zeilen zusammendrückt, blendet fwidth sie aus (sonst Moiré).
	float lfl = floor(v_lod);
	float lw = smoothstep(0.0, 1.0, v_lod - lfl);
	float ly = (v_model.y - t * LINE_SPEED) * exp2(lfl);
	float sl = mix(0.5 + 0.5 * cos(ly * 6.2831853), 0.5 + 0.5 * cos(ly * 12.5663706), lw);
	float lfade = 1.0 - smoothstep(0.3, 0.5, fwidth(ly) * (1.0 + lw));
	float lines = sl * lfade;
	float hfw = fwidth(hy);

	// Kleidung
	float zone = (COLOR.r - 0.5) / 5.0;
	float zfw = max(fwidth(zone), 1e-5);
	float suit = smoothstep(-zfw, zfw, zone);
	float tw = max(0.0035, zfw * 0.9);
	float trim = 1.0 - smoothstep(tw, tw + zfw * 1.5, abs(zone));
	float garment = COLOR.g;
	float eye = step(0.5, COLOR.b);

	vec3 skin_tint = mix(skin_color, skin_color_top, smoothstep(0.35, 1.0, h));
	vec3 col_skin = skin_tint * (FILL_SKIN + 0.03 * lines + rim * 0.85);

	// Lack: dunkler Grund, harte Glanzlichter von einem festen Licht schräg oben (Ansichtsraum) – sie wandern beim
	// Tanzen über die Rundungen
	vec3 L = normalize(vec3(-0.45, 0.65, 0.6));
	vec3 H = normalize(L + VIEW);
	float spec = pow(max(dot(n, H), 0.0), 36.0);
	float spec2 = pow(max(dot(n, normalize(vec3(0.55, 0.2, 0.8) + VIEW)), 0.0), 60.0);
	// Netz für die Strümpfe (Rauten), abgeblendet wenn zu fein
	vec2 uv = UV * 90.0;
	float a = abs(fract(uv.x + uv.y) - 0.5);
	float b = abs(fract(uv.x - uv.y) - 0.5);
	float nfw = fwidth(uv.x + uv.y);
	float net = (1.0 - smoothstep(0.06, 0.06 + nfw * 1.5, min(a, b))) * (1.0 - smoothstep(0.12, 0.3, nfw));
	float stocking = smoothstep(0.5, 0.6, garment) * (1.0 - smoothstep(0.9, 0.95, garment));
	vec3 col_suit = suit_color * (FILL_SUIT + 0.03 * lines + rim * 0.85) + mix(suit_color, vec3(1.0), 0.35) * (spec * 0.42 + spec2 * 0.22);
	vec3 col_net = skin_tint * (0.03 + rim * 0.7) + mix(suit_color, trim_color, 0.5) * net * 0.55 + suit_color * spec * 0.3;
	col_suit = mix(col_suit, col_net, stocking);

	vec3 col = mix(col_skin, col_suit, suit);
	col += trim_color * trim * 0.85;
	col = mix(col, eye_color * 0.9, eye);

	// wandernde Abtastlinie (alle ~6 s von unten nach oben)
	float sweep_y = fract(t / 6.0) * 1.3 - 0.15;
	float sd = (h - sweep_y) / max(0.012, hfw * 2.0);
	float sweep = exp(-sd * sd);
	col += skin_color_top * sweep * 0.3;

	// ---- RUHESTÖRUNGEN (Kopf der Datei) ----
	// Projektionsschein von unten
	col *= 1.0 + BASE_GLOW * k * (1.0 - smoothstep(0.0, 0.45, h));
	// Störband: heller, Rauschpunkte (2 × 2 Bildpunkte, 30 neue Muster je s)
	float band = 0.0;
	if (v_idle.w > -5.0) {
		float bd = (hy - v_idle.w) / BAND_WIDTH;
		band = exp(-bd * bd) * k;
	}
	col *= 1.0 + BAND_GAIN * band;
	float speck = step(0.8, sw2_hash(floor(FRAGCOORD.xy * 0.5) + vec2(floor(t * 30.0) * 13.0, 0.0)));
	col += mix(skin_color_top, vec3(1.0), 0.3) * speck * band * 0.6 + vec3(0.2, 0.5, 0.55) * band * 0.2;
	// Riss-Schub: gesprungene Scheiben rot bzw. cyan getrennt, helle Nähte an ihren Kanten
	float tearing = 0.0;
	if (v_idle.y >= 0.0) {
		tearing = 1.0;
		float rows;
		float s = sw2_tear_row(hy, v_idle.y, v_idle.z, rows);
		vec3 split = s > 0.0 ? vec3(col.r * 1.45 + 0.04, col.g * 0.35, col.b * 0.65)
			: vec3(col.r * 0.3, col.g * 1.25 + 0.04, col.b * 1.35 + 0.05);
		col = mix(col, split, step(0.01, abs(s)) * min(k, 1.0));
		float rf = fract(hy * rows);
		float rfw = max(hfw * rows, 1e-4);
		float seam = (1.0 - smoothstep(rfw, rfw * 2.5, min(rf, 1.0 - rf))) * step(0.01, abs(s));
		col += mix(trim_color, vec3(1.0), 0.4) * seam * 0.45 * min(k, 1.0);
	}
	// Farbsaum am Umriss: rechte Kante rot, linke cyan (Normale im Ansichtsraum)
	float side = clamp(n.x * 1.5, -1.0, 1.0);
	vec3 fringe_col = side > 0.0 ? vec3(1.0, 0.12, 0.05) : vec3(0.0, 0.9, 0.85);
	col += fringe_col * rim * abs(side) * FRINGE * k * (1.0 + 2.0 * max(band, tearing));
	// Rasterzeilen als Maske über alles (im Störband tiefer)
	float ldepth = min(LINE_DEPTH * (1.0 + 0.6 * band), 0.9) * min(k, 1.0) * lfade;
	col *= mix(1.0 - ldepth, 1.0 + ldepth * 0.4, sl);
	// Grundflackern und Aussetzer
	float region = v_drop.w == 0.0 ? 1.0 : (v_drop.w > 0.0 ? step(v_drop.z, hy) : step(hy, v_drop.z));
	col *= v_drop.x * mix(1.0, v_drop.y, region);
	// DURCHSICHTIG: ALPHA unter 0,99 fällt aus der Tiefen-Vorstufe (depth_prepass_alpha) – an diesen Stellen deckt die Figur
	// nichts ab, was hinter ihr liegt (Zeilenlücken, Aussetzer). Additiv ändert 0,97 an der Farbe praktisch nichts.
	float see_through = max(step(sl, LINE_GAP) * step(0.5, lfade) * step(0.001, k), step(0.5, region * (1.0 - v_drop.y)));

	// ZERSCHOSSEN: glitch/dissolve > 0 (siehe Kopf) – deutlich stärker als die Ruhestörungen
	if (glitch > 0.0 || dissolve > 0.0) {
		float tick = floor(TIME * 22.0);
		float gband = floor(v_model.y * 24.0);
		vec3 shifted = sw2_hash(vec2(gband, tick)) < 0.5
			? vec3(col.r * 1.7 + 0.04, col.g * 0.2, col.b * 0.5)
			: vec3(col.r * 0.15, col.g * 1.4 + 0.03, col.b * 1.6 + 0.04);
		col = mix(col, shifted, glitch * step(0.4, sw2_hash(vec2(gband * 1.7, tick + 3.0))));
		col *= 1.0 - glitch * 0.9 * step(0.8, sw2_hash(vec2(gband + 11.0, tick)));
		col *= mix(1.0, 0.2 + 1.7 * sw2_hash(vec2(tick, 5.3)), glitch);
		if (dissolve > 0.0) {
			vec3 cell = floor(v_model * 34.0);
			float kk = sw2_hash(cell.xy + cell.z * vec2(1.37, 7.13)) * 0.7 + (1.0 - h) * 0.3;   // oben zuerst
			float edge = kk - dissolve * 1.05;
			if (edge < 0.0) {
				discard;
			}
			col += trim_color * (1.0 - smoothstep(0.0, 0.08, edge)) * 0.9;
		}
	}
	col *= intensity;
	// Letzte Sicherung: nichts Ungültiges und nichts über der Glow-Schwelle ins Bild
	if (any(isnan(col)) || any(isinf(col))) {
		col = vec3(0.0);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.3));
	ALPHA = 1.0 - 0.03 * see_through;
}
