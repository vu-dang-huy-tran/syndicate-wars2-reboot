// body_skin.gdshader – ECHTE KÖRPER (Config.REAL_BODIES, MaterialLibrary.body_skin, figure_meshes.real_body_part).
// Nutzer 2026-10-26: „okay nur der kopf aleine sieht schelcht aus, der kröper muss eigentlich übernommen werden, grad die figuren
// die leicht bekleidet sind“. Die Körperteile (tools/heads/build_bodies.py) sind nackte Haut; die KLEIDUNG malt dieser Shader aus
// den Zonen in der Punktfarbe (Ruhelage der Figur): R = Höhe/2, G = Arm-Anteil, B = Bein-Anteil, A = Lage entlang des Glieds /1,5
// (Arm 0 Schulter … 1 Handgelenk, Hand darüber; Bein 0 Hüfte … 1 Knöchel).
// Schnitte wie der alte Loft-Körper (humanoid_builder): Rumpf bis 0,96 m Unterteil (Hose/Rock-Stoff), 0,96–1,20 Bauch (Haut bei
// bauchfreien Tops), darüber Oberteil bis zum Halsausschnitt; Oberarm/Unterarm je eigene Farbe (Ärmel, Mantel, Haut); Beine bis
// pant_end (Hose 1, Shorts, Hotpants, nackt 0), darunter Haut; Stiefel unter boot_top. Farben = die character()-Materialien der
// Figur (aufgehellte Albedo, sRGB -> source_color), Eigenleuchten = Albedo × glow, Randlicht 0,7 / 0,4 wie character().
// EIN Material je Figurenlook (alle Körperteile der Figur teilen es; gleiche Looks teilen es auch untereinander).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// HÄUTUNG IM VERTEX-SHADER (Config.FIGURE_SKIN): figure_skin.gd baut einen Zwilling dieses Shaders mit `#define SW2_SKIN` für den
// gehäuteten Körperkern der Passanten (EIN Mesh statt elf Teilen). Fragment unverändert, obj/obj_n bleiben im Netzraum des Teils.
#ifdef SW2_SKIN
#include "res://shaders/figure_skin.gdshaderinc"
#endif

uniform vec4 skin_col : source_color = vec4(0.7, 0.55, 0.45, 1.0);
uniform vec4 top_col : source_color = vec4(0.3, 0.3, 0.35, 1.0);
uniform vec4 mid_col : source_color = vec4(0.3, 0.3, 0.35, 1.0);
uniform vec4 bottom_col : source_color = vec4(0.2, 0.2, 0.25, 1.0);
uniform vec4 upper_col : source_color = vec4(0.3, 0.3, 0.35, 1.0);
uniform vec4 lower_col : source_color = vec4(0.3, 0.3, 0.35, 1.0);
uniform vec4 leg_col : source_color = vec4(0.2, 0.2, 0.25, 1.0);
uniform vec4 boot_col : source_color = vec4(0.05, 0.05, 0.06, 1.0);
// Rauheit je Zone (x Oberteil, y Bauch, z Unterteil, w Beine) und (x Oberarm, y Unterarm, z Stiefel, w Haut)
uniform vec4 rough_a = vec4(0.75, 0.75, 0.7, 0.7);
uniform vec4 rough_b = vec4(0.75, 0.75, 0.4, 0.6);
uniform float pant_end = 1.0;     // Bein bedeckt bis t (0 nackt … 1 Knöchel)
uniform float boot_top = 0.0;     // Stiefel bis zu dieser Höhe (m), 0 = keine
uniform float neckline = 1.485;   // Halsausschnitt (m)
uniform float glow = 0.5;         // Config.CHARACTER_GLOW
// Flecktarn (Miliz): Textur wie MaterialLibrary.camo (triplanar in Objektkoordinaten, je Teil ein eigenes Fleckbild)
uniform sampler2D camo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 camo_a = vec4(0.0);   // Flecktarn statt Farbe (1): x Oberteil, y Bauch, z Unterteil, w Beine
uniform vec4 camo_b = vec4(0.0);   // x Oberarm, y Unterarm

// ZIVILE VIELFALT (humanoid_builder._civilian_variety): Ärmellänge, V-Ausschnitt, Muster
uniform float sleeve_end = 1.0;   // Ärmel bis t (0,36 T-Shirt, 0,75 Dreiviertel, 1 lang); darüber Haut
uniform float neck_v = 0.0;       // V-Ausschnitt: so viel tiefer (m) vorn in der Mitte
uniform vec4 pat_top = vec4(0.0); // x Art (1 Querstreifen, 2 Karo), y Streifen je Meter, z Stärke – Oberteil und Ärmel
// seit 2026-11-13 dazu Art 3 EIN Band (y Mitte m, w halbe Höhe m) und Art 4 Farbverlauf (von Höhe y bis Höhe w), z Stärke
uniform vec4 pat_top_col : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 pat_bot = vec4(0.0); // dasselbe für Unterteil und Beine (Rock, Hose)
uniform vec4 pat_bot_col : source_color = vec4(0.1, 0.1, 0.1, 1.0);
// Leuchtgürtel der Frauen (Akzent, = emissive(accent, 3)): gemalt knapp über dem Bund statt eigener Kugel – die stach am echten
// Körper je Variante nur stellenweise als Leuchtstrich heraus. a = an (1) / aus (0).
uniform vec4 belt_col : source_color = vec4(0.0);
// dasselbe für den Brust-Leuchtstreifen der Männer (ohne Mantel/Panzer): 18 cm breit, 2,5 cm hoch bei 1,34 m, nur vorn
uniform vec4 chest_col : source_color = vec4(0.0);
// ZIVILKLEIDUNG „ETWAS FUTURISTISCHER“ (humanoid_builder._civilian_future, 2026-11-13 – Nutzer: „kleidung der npc etwas
// futuristischer.“): Farbblöcke, Kragenring und EINE Linie je Figur. Alle Standardwerte = aus: jede andere Rolle rechnet
// wörtlich wie vorher. Nur Material-Uniforms (kein Instanz-Platz, kein Knoten).
// Farbblock: x Art am Rumpf (0 keiner, 1 Schulterpasse ab Höhe y, 2 Mittelbahn mit halber Breite y, 3 Seitenbahnen ab |x| = y),
// z Ärmel in Blockfarbe bis t (0,16 = Schulterkappe der Passe, > 1 = ganzer Ärmel, 0 = nicht),
// w 1 = der Bauch ist Stoff (Block und Frontnaht reichen bis zum Bund, sonst nur bis 1,20 m)
uniform vec4 block = vec4(0.0);
uniform vec4 block_col : source_color = vec4(0.0);   // a = an
// Kragenring zum Stehkragen: runder Kragen um den Halsansatz – alles näher als x (m) am Punkt (Halsachse, Höhe y), die Höhe
// dabei mit z gestaucht (z > 1 = flacher Ring). Liegt über Block und Muster, unter der Haut des Halses.
uniform vec4 collar = vec4(0.0);
uniform vec4 collar_col : source_color = vec4(0.0);  // a = an
// Linie: x Ort (1 Blockkante, 2 Ärmelbund, 3 Hosensaum, 4 Frontnaht bei obj.x = y), z halbe Breite (m),
// w Eigenleuchten (0 = matte Paspel in seam_col; > 0 = Leuchtlinie: Albedo schwarz, Emission seam_col × w – höchstens 1,5,
// der hellste Kanal bleibt unter der Glow-Schwelle 1,6)
uniform vec4 seam = vec4(0.0);
uniform vec4 seam_col : source_color = vec4(0.0);    // a = an
// HALSBAND ohne Naht (Nutzer 2026-10-26: „warum sehe ich ne hals naht ?“): Über 1,46–1,50 m wird die Normale des Halses sanft
// durch die waagrecht-radiale Normale um die Halsachse ersetzt (Senkrechte durch x 0 / z neck_axis_z des Rumpfteils). head_skin
// legt am Kopfstummel DIESELBE Normale an (Senkrechte durch den Kopf-Drehpunkt, der auf derselben Achse sitzt) – Licht und
// Normalenpuffer (Umriss-Post-Process) laufen ohne Sprung über die Schnittlinie, auch bei gedrehtem oder gesenktem Kopf.
uniform float neck_axis_z = 0.02;
// Halbmesser der Halssäule um diese Achse (Haut über dem Ausschnitt, Halsband-Normale): der Körperhals liegt seit dem Neubau
// genau auf dem Kopf-Halsring (build_bodies.head_ring) – Mann bis ~0,084 m, Frau bis ~0,063 m von der Achse
uniform float neck_radius = 0.076;

varying vec3 obj;
varying vec3 obj_n;
varying vec3 w_pos;
varying vec3 w_axis;

void vertex() {
	obj = VERTEX;
	obj_n = NORMAL;
#ifdef SW2_SKIN
	// Halsachse: derselbe Punkt im Netzraum des Rumpfteils, durch dieselbe Gelenkkette
	w_axis = (MODEL_MATRIX * vec4(sk_point(vec3(0.0, VERTEX.y, neck_axis_z), CUSTOM0, CUSTOM1, CUSTOM2, false), 1.0)).xyz;
	VERTEX = sk_point(VERTEX, CUSTOM0, CUSTOM1, CUSTOM2, true);
	NORMAL = sk_dir(NORMAL, CUSTOM0);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#else
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_axis = (MODEL_MATRIX * vec4(0.0, VERTEX.y, neck_axis_z, 1.0)).xyz;
#endif
}

vec3 camo(vec3 base, float on) {
	if (on < 0.5) {
		return base;
	}
	vec3 w = pow(abs(normalize(obj_n)), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 c = texture(camo_tex, obj.zy).rgb * w.x + texture(camo_tex, obj.xz).rgb * w.y + texture(camo_tex, obj.xy).rgb * w.z;
	return c;
}

// Musteranteil 0..1 (Streifen nach Ruhehöhe y, Karo zusätzlich quer über die Objektkoordinaten); mit der Bildpunktgröße auf den
// Mittelwert zurückgenommen (aus der Spielhöhe kein Flimmern)
float pattern(vec4 p, float yy) {
	if (p.x < 0.5) {
		return 0.0;
	}
	// Art 4 Farbverlauf (Dip-Dye, 2026-11-13): 0 bei Höhe p.y, weich bis voll bei Höhe p.w (p.y > p.w dreht die Richtung)
	if (p.x > 3.5) {
		float g4 = clamp((yy - p.y) / (p.w - p.y), 0.0, 1.0);
		return g4 * g4 * (3.0 - 2.0 * g4) * p.z;
	}
	// Art 3 EIN Band (Brustband, Gürtelstrich): Mitte p.y, halbe Höhe p.w; Kante eine Bildpunktbreite weich
	if (p.x > 2.5) {
		float a3 = clamp(fwidth(yy), 0.0005, 0.02);
		return (1.0 - smoothstep(p.w - a3, p.w + a3, abs(yy - p.y))) * p.z;
	}
	float f = yy * p.y;
	float aa = max(fwidth(f), 0.0001);
	float s1 = clamp((abs(fract(f) - 0.5) * 2.0 - 0.5) / (aa * 2.0) + 0.5, 0.0, 1.0);
	float fade = 1.0 - smoothstep(0.25, 0.6, aa);
	float v = s1;
	if (p.x > 1.5) {
		float g = (obj.x + obj.z) * p.y;
		float ag = max(fwidth(g), 0.0001);
		float s2 = clamp((abs(fract(g) - 0.5) * 2.0 - 0.5) / (ag * 2.0) + 0.5, 0.0, 1.0);
		v = max(s1, s2) * 0.6 + s1 * s2 * 0.4;
		fade *= 1.0 - smoothstep(0.25, 0.6, ag);
	}
	return mix(0.5, v, fade) * p.z;
}

void fragment() {
	float y = COLOR.r * 2.0;
	float arm = COLOR.g;
	float leg = COLOR.b;
	float t = COLOR.a * 1.5;
	float e = 0.007;   // weiche Säume (die Zonen sind Punktwerte eines dezimierten Netzes – harte Kanten zackten)
	// Rumpf: Unterteil, Bauch, Oberteil, Hals
	vec3 top = camo(top_col.rgb, camo_a.x);
	vec3 bottom = camo(bottom_col.rgb, camo_a.z);
	float pt = pattern(pat_top, y);
	float pb = pattern(pat_bot, y);
	top = mix(top, pat_top_col.rgb, pt);
	bottom = mix(bottom, pat_bot_col.rgb, pb);
	vec3 col = bottom;
	float rough = rough_a.z;
	// Bund hinten höher (Nutzer 2026-10-26: „bei allen frauen hängt die hose etwas tief, man kann ihre kimme sehen“): Gesäß und
	// Spalte reichen am echten Körper bis ~1,0 m, der Bund steigt darum zum Rücken (+z) auf 1,025 m an
	float waist = 0.96 + 0.065 * smoothstep(0.02, 0.07, obj.z);
	float k = smoothstep(waist - e, waist + e, y);
	col = mix(col, camo(mid_col.rgb, camo_a.y), k);
	rough = mix(rough, rough_a.y, k);
	k = smoothstep(1.2 - e, 1.2 + e, y);
	col = mix(col, top, k);
	rough = mix(rough, rough_a.x, k);
	// FARBBLOCK am Rumpf (2026-11-13): nur auf Stoff (Oberteil; der Bauch, wenn er Stoff ist). bd = Abstand zur Blockkante in
	// Metern (die Linie unten zeichnet sie nach); Passe über die Ruhehöhe, Bahnen über obj.x (bildpunktgenau)
	float bd = 1.0;
	float bzone = 0.0;
	if (block.x > 0.5) {
		float blo = mix(1.2, waist, block.w);
		bzone = smoothstep(blo - e, blo + e, y);
		if (block.x < 1.5) {
			bd = y - block.y;
		} else if (block.x < 2.5) {
			bd = block.y - abs(obj.x);
		} else {
			bd = abs(obj.x) - block.y;
		}
		col = mix(col, block_col.rgb, smoothstep(-0.005, 0.005, bd) * bzone * block_col.a);
	}
	// KRAGENRING: runder Kragen um den Halsansatz in Kragenfarbe (liegt über Block und Muster, unter der Haut)
	float cring = collar_col.a * (1.0 - smoothstep(collar.x - 0.006, collar.x + 0.006,
		length(vec3(obj.x, (y - collar.y) * collar.z, obj.z - neck_axis_z))));
	col = mix(col, collar_col.rgb, cring);
	float vee = smoothstep(0.0, -0.06, obj.z) * (1.0 - smoothstep(0.0, 0.07, abs(obj.x)));
	float neck = neckline - neck_v * vee;
	// Nahprüfung: der waagrechte Schnitt bei 1,485 m legte auch die Schulterkuppen frei (Trapez reicht am echten Körper bis
	// 1,53 m) – jedes Hemd wirkte schulterfrei. Haut nur in der Halssäule (Achse z 0,02, Radius ~0,075) und im V-Ausschnitt.
	float column = 1.0 - smoothstep(neck_radius - 0.008, neck_radius + 0.012, length(vec2(obj.x, obj.z - neck_axis_z)));
	k = smoothstep(neck - e, neck + e, y) * max(column, vee * step(0.001, neck_v));
	col = mix(col, skin_col.rgb, k);
	rough = mix(rough, rough_b.w, k);
	float nskin = k;   // Haut am Hals / im Ausschnitt (die Linie unten spart sie aus)
	// Arme: Oberarm / Unterarm / Hand
	vec3 acol = mix(camo(upper_col.rgb, camo_b.x), camo(lower_col.rgb, camo_b.y), smoothstep(0.5 - e * 3.0, 0.5 + e * 3.0, t));
	float arough = mix(rough_b.x, rough_b.y, step(0.5, t));
	acol = mix(acol, pat_top_col.rgb, pt);
	// Farbblock am Arm: Schulterkappe der Passe bzw. ganzer Ärmel (vor der Ärmellänge – Haut gewinnt)
	acol = mix(acol, block_col.rgb, block_col.a * step(0.001, block.z) * (1.0 - smoothstep(block.z - 0.02, block.z + 0.02, t)));
	// Ärmellänge: darüber Haut
	acol = mix(acol, skin_col.rgb, smoothstep(sleeve_end - e * 3.0, sleeve_end + e * 3.0, t));
	float hand = smoothstep(0.985, 1.0, t);
	acol = mix(acol, skin_col.rgb, hand);
	arough = mix(arough, rough_b.w, hand);
	float wa = smoothstep(0.3, 0.7, arm);
	col = mix(col, acol, wa);
	rough = mix(rough, arough, wa);
	// Beine: Hose bis pant_end, darunter Haut, Stiefel
	float covered = 1.0 - smoothstep(pant_end - e * 2.0, pant_end + e * 2.0, t);
	vec3 lcol = mix(skin_col.rgb, mix(camo(leg_col.rgb, camo_a.w), pat_bot_col.rgb, pb), covered);
	float lrough = mix(rough_b.w, rough_a.w, covered);
	float boots = boot_top > 0.0 ? 1.0 - smoothstep(boot_top - e, boot_top + e, y) : 0.0;
	lcol = mix(lcol, boot_col.rgb, boots);
	lrough = mix(lrough, rough_b.z, boots);
	// Bein-Zonen nur unter dem Bund (0,96 m): darüber gilt der Rumpf (sonst zog die Hose an den Hüftseiten in Zacken hoch)
	float wl = smoothstep(0.3, 0.7, leg) * (1.0 - smoothstep(0.93, 0.97, y));
	col = mix(col, lcol, wl);
	rough = mix(rough, lrough, wl);
	// Leuchtgürtel: 2 cm Band über dem Bund (folgt dessen Anstieg zum Rücken), nur am Rumpf
	float belt = belt_col.a * smoothstep(waist + 0.002, waist + 0.006, y) * (1.0 - smoothstep(waist + 0.022, waist + 0.026, y))
		* (1.0 - wa) * (1.0 - wl);
	float chest = chest_col.a * smoothstep(1.3255, 1.3295, y) * (1.0 - smoothstep(1.3505, 1.3545, y))
		* (1.0 - smoothstep(0.085, 0.092, abs(obj.x))) * smoothstep(-0.03, -0.07, obj.z) * (1.0 - wa);
	belt = max(belt, chest);
	col = mix(col, vec3(0.0), belt);
	// EINE LINIE je Figur (2026-11-13, matte Paspel oder Leuchtlinie): sd = Abstand zur Linienmitte in Metern, lm = wo sie
	// liegen darf. Mindestbreite 0,75 Bildpunkte (fwidth), dafür blasser – beim Gehen kein Flimmern.
	float fline = 0.0;
	if (seam.x > 0.5) {
		float on_arm = step(0.5, arm);
		float sd = 1.0;
		float lm = 0.0;
		float hw = seam.z;
		if (seam.x < 1.5) {
			// Blockkante am Rumpf, am Arm der Rand der Schulterkappe (0,55 m Armlänge je t)
			sd = mix(bd, (t - block.z) * 0.55, on_arm);
			lm = mix(bzone * (1.0 - wl) * (1.0 - nskin), step(0.001, block.z) * step(block.z, 0.99) * step(t, sleeve_end), on_arm);
		} else if (seam.x < 2.5) {
			// Ärmelbund: 4 cm über dem Ärmelende
			sd = (t - (min(sleeve_end, 0.985) - 0.07)) * 0.55;
			lm = wa;
			hw *= 1.5;
		} else if (seam.x < 3.5) {
			// Hosensaum: 8 cm über dem Hosenende (0,86 m Beinlänge je t), nicht im Stiefel
			sd = (t - (pant_end - 0.09)) * 0.86;
			lm = wl * (1.0 - boots);
			hw *= 1.5;
		} else {
			// versetzte Frontnaht: senkrecht bei obj.x = seam.y, nur vorn, vom Bund (bzw. 1,20 m) bis zum Hals
			float flo = mix(1.2, waist, block.w);
			sd = obj.x - seam.y;
			lm = (1.0 - wa) * (1.0 - wl) * (1.0 - nskin) * smoothstep(-0.01, -0.04, obj.z) * smoothstep(flo, flo + 0.02, y);
		}
		float sa = clamp(fwidth(sd), 0.00001, 0.03);
		float sw = max(hw, 0.75 * sa);
		fline = (1.0 - smoothstep(sw - 0.5 * sa, sw + 0.5 * sa, abs(sd))) * clamp(hw / sw, 0.5, 1.0) * lm * seam_col.a;
		col = mix(col, seam.w > 0.0 ? vec3(0.0) : seam_col.rgb, fline);
	}
	// Halsband: Normale wie am Kopfstummel (siehe oben); nur die Halssäule, nicht Schulter/Arme
	float nb = smoothstep(1.46, 1.50, y) * (1.0 - smoothstep(neck_radius - 0.008, neck_radius + 0.012, length(vec2(obj.x, obj.z - neck_axis_z)))) * (1.0 - wa);
	if (nb > 0.0) {
		vec3 rd = w_pos - w_axis;
		rd.y = 0.0;
		vec3 nv = normalize((VIEW_MATRIX * vec4(normalize(rd + vec3(0.0, 0.0, 1e-6)), 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, nv, nb));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	// 1,8 statt der 3,0 der alten Kugel: flächig am Körper blühte 3,0 zur Leuchtpille (Nahprüfung)
	EMISSION = col * glow + (belt_col.rgb * belt_col.a + chest_col.rgb * chest_col.a) * 1.8 * belt + seam_col.rgb * (seam.w * fline);
	RIM = 0.7;
	RIM_TINT = 0.4;
}
