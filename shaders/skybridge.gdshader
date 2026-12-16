// skybridge.gdshader – BRÜCKEN ZWISCHEN HÄUSERN (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2, 2026-10-19):
// Deck und Rahmen von scripts/world/underground/skybridge_kit.gd. EIN Material je Modus für die ganze Stadt (Cache in
// skybridge_kit), alles, was je Brücke anders ist, steht in Instanz-Uniforms bzw. Vertexfarben – kein Material wird verändert.
//   mode 0 DECK: das BoxMesh einer Brückenhälfte (bleibt ein BoxMesh, damit die Strichzeichnung von building_interiors
//          greift). Die Flächen werden über die LOKALE Lage/Normale des Quaders unterschieden:
//            oben    Gehfläche in derselben Sprache wie Keller und Tunnel: heller Belag mit Plattenstößen, gelb-schwarzer
//                    Warnstreifen an den Borden, gelbe Sicherheitslinie, Winkel-Schwelle am Schott (Teilungspunkt), eine
//                    Leuchtschwelle an der Fassade; der Schein der Rippen fällt als Emission auf den Belag (kein Light3D)
//            Seiten  dunkle Blende mit greller Akzentlinie an der Unterkante – sie liest sich von der Straße aus
//            unten   zwei Leuchtlinien an den Rändern, Downlights in der Rippenteilung
//            Enden   am Schott Warnanstrich (bleibt nach einem Einsturz als Abrisskante stehen)
//          Stil (deck_info.w): 0 GLASRÖHRE (heller Verbundbelag), 1 NEONDECK (dunkel poliert, leuchtende Fugen, Lauflicht
//          in der Blende), 2 STEG (Gitterrost, Bernstein).
//   mode 1 RAHMEN: ArrayMesh aus Quadern (Rippen, Borde, Handlauf, Kragen, Schottrahmen, Endgeländer). COLOR.rgb = Farbe,
//          UV2.x = Leuchtstärke (0 = unbeleuchtet), UV2.y = Muster: 1 Warnanstrich (UV in Metern), 2 Blinkfeuer,
//          3 Lauflicht längs.
// power (Instanz) = Strom: 1 normal, drop_half lässt es beim Absturz flackern und auf 0 fallen.
// RUHE-PASS (2026-10-20, Nutzer: „warum leuchten brücken so sehr, weniger“): Vorher Stärken wie tower_dressing (LIT_STRIP
// 2,6, LIT_LINE 2,2), Kanten und Leisten blühten mit Hof, der Belag war eine Leuchtplatte. Jetzt kommen ALLE Stärken als
// Uniforms aus skybridge_kit.gd („RUHIGE BRÜCKEN“, die Vorgaben hier sind dieselben Zahlen) und liegen unter der Glow-
// Schwelle (1,6): schmale Linien ohne Hof, ein dezent beleuchteter Gang. Lesbar über Helligkeit (heller Stahl, Warnstreifen).
// LESBARKEIT (Brücken-Sichtprüfung 2026-10-20, skybridge_kit Kopf): Der Belag trägt sein ARBEITSLICHT als Emission (heller
// Estrich wie im Tunnel, kein Light3D) – er steht als helles Band über der dunklen Straße; Warnstreifen leuchten leicht,
// auch auf dem Steg. Die Blende hat unten ein schmales Lichtband, die Unterseite ein Lichtband in der Mitte.
// Rahmen: Muster 4 = Leuchtkante mit hellem Kern (Borde, Traufen, Lichtknoten); Stahl ohne Leuchten bekommt steel_self als
// Eigenleuchten (das Tragwerk liest sich als beleuchtete Struktur, nicht als schwarze Striche); Blinkfeuer mit Grundlicht.
// NAH an der Kamera (eine 15-m-Brücke liegt bei Zoom 36 und Pivot auf der Straße nur ~8 m unter ihr) sind die Leisten vier-
// mal so breit im Bild wie aus 35 m und blühten zu weißen Balken: Leisten und Linien werden dort bis NEAR_LINES gedämpft
// (Abstand = length(VERTEX) im Blickraum); das Arbeitslicht des Belags bleibt.
// VERFALL (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus“): grime.gdshaderinc – Belag mit Flecken,
//   Rissen, Dreck an den Borden, Papierhaufen und Pfützen (gr_ug_floor), Blende/Unterseite/Stirn und unbeleuchteter Stahl mit
//   Rost und Rostläufern (gr_ug_metal). Stärke = Stadtteil × sw2_decay × grime_amount (Config.BRIDGE_GRIME, skybridge_kit).
//   Die Umformung entsteht oben im fragment() unverzweigt (Abtastungen), angewendet wird sie in den Flächenzweigen.
//   Leuchtteile bleiben sauber.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

#include "res://shaders/grime.gdshaderinc"

uniform int mode = 0;
uniform float grime_amount = 1.0;   // Config.BRIDGE_GRIME

// Deck: x = Breite, y = Dicke, z = Länge (Schott -> Fassade), w = Stil (0 Glasröhre, 1 Neondeck, 2 Steg)
instance uniform vec4 deck_info = vec4(2.7, 0.35, 6.0, 0.0);
// Deck: x = lichte Breite (zwischen den Borden), y = Rippenteilung (Lichtlachen), z = 1 Schott liegt bei lokal -z, w = frei
instance uniform vec4 deck_extra = vec4(2.4, 2.4, 1.0, 0.0);
instance uniform vec4 accent : source_color = vec4(0.0, 0.85, 1.0, 1.0);
instance uniform vec4 accent2 : source_color = vec4(1.0, 0.1, 0.65, 1.0);
instance uniform float power = 1.0;

// Leuchtstärken (skybridge_kit „RUHIGE BRÜCKEN“ setzt sie beim Anlegen der Materialien; vorher in Klammern)
uniform float edge_glow = 1.1;     // Leuchtkanten: Lichtband der Blende, Türschwelle, Ränder der Unterseite (3,0 / 2,6)
uniform float line_glow = 0.85;    // Leuchtlinien: Schottschwelle, Downlights, Oberkante der Blende (2,2 / 2,4 / 1,6)
uniform float paint_glow = 0.35;   // Faktor auf die gemalten Leuchtteile: Warnstreifen, Fugen, Leitlinie, Rost (1)
uniform float deck_light = 0.13;   // Grundlicht des Belags (× Albedo × WORK_LIGHT) (0,38)
uniform float pool_light = 0.25;   // Lichtlachen in der Rippenteilung obendrauf (0,65)
uniform float steel_self = 0.3;    // Eigenleuchten des unbeleuchteten Stahls (× Albedo) (0,45)

// KEIN GELB-SCHWARZ MEHR (Nutzer 2026-10-25: „die brücken und tunnel sehen seltsam aus mit dem gelb schwarzen rand“): HAZARD ist
// jetzt dunkler Stahl – Borde, Schott-Schwellen, Rahmen und Sockel lesen sich als Riffelblech statt als Warnanstrich.
const vec3 HAZARD = vec3(0.14, 0.14, 0.16);   // vorher gelb (0,85; 0,66; 0,08)
const vec3 WORK_LIGHT = vec3(1.0, 0.86, 0.7);   // Arbeitslicht des Belags: warmweiß, etwas kühler als im Tunnel (Nacht, Glas)
const float FASCIA_BAND = 0.05;    // Lichtband unten an der Blende (m) – vorher 0,11
const float HOT_CORE = 0.15;       // so weit ziehen Leuchtkanten zu Weiß – vorher 0,3
const vec2 NEAR_RANGE = vec2(9.0, 26.0);   // Kameraabstand (m): darunter gedämpfte Leisten, darüber volle Stärke
const float NEAR_LINES = 0.55;

varying vec3 lp;   // lokale Lage im Mesh (Deck: Quadermitte = Ursprung)
varying vec3 ln;   // lokale Normale
varying vec3 wp;   // Weltlage (Verfall: Stadtteil und Muster ohne Naht über beide Hälften)

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float sb_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// schmales Band |x - c| < w, über fx gegen Flimmern verbreitert und abgeschwächt (wie underground_liner)
float sb_line(float x, float c, float w, float fx) {
	float ww = max(w, fx);
	return (1.0 - step(ww, abs(x - c))) * (w / ww);
}

void fragment() {
	vec3 albedo = vec3(0.08);
	vec3 emission = vec3(0.0);
	float rough = 0.6;
	float metal = 0.3;
	float near_e = mix(NEAR_LINES, 1.0, smoothstep(NEAR_RANGE.x, NEAR_RANGE.y, length(VERTEX)));
	// ---------- VERFALL (Kopf) – einmal, unverzweigt auf Bildpunktwerten ----------
	float g_k = gr_zone(wp.xz) * grime_amount;
	vec3 gm = vec3(1.0);    // Belag
	vec3 gc = vec3(0.0);
	vec2 grr = vec2(1.0, 0.0);
	vec3 gm2 = vec3(1.0);   // Stahl
	vec3 gc2 = vec3(0.0);
	vec2 grr2 = vec2(1.0, 0.0);
	vec2 g_metal_p = wp.xz + vec2(wp.y * 0.7, wp.y);
	vec3 ge = vec3(0.0);    // Leuchtanteile des Stadtteil-Stils (Ölfilm der Industrie)
	if (mode == 0) {
		float gu = lp.z + deck_info.z * 0.5;
		float gcq = lp.x;
		float gfu = max(fwidth(gu), 0.0005);
		float gfc = max(fwidth(gcq), 0.0005);
		float jl = fract(gu / 1.2) * 1.2;
		float grout = clamp(max(sb_line(jl, 0.0, 0.025, gfu) + sb_line(jl, 1.2, 0.025, gfu), sb_line(gcq, 0.0, 0.025, gfc)), 0.0, 1.0);
		vec2 slab_id = vec2(floor(gu / 1.2), gcq > 0.0 ? 2.0 : 1.0);
		gr_ug_floor(wp.xz, slab_id, grout, deck_extra.x * 0.5 - abs(gcq), g_k, 0.6, 0.5, clamp(grime_amount, 0.0, 1.0), gm, gc, grr, ge);
		gr_ug_metal(g_metal_p, max(0.0, deck_info.y * 0.5 - lp.y), g_k, gm2, gc2, grr2);
	} else {
		gr_ug_metal(g_metal_p, 0.0, g_k, gm2, gc2, grr2);
	}
	if (mode == 0) {
		float W = deck_info.x;
		float T = deck_info.y;
		float L = deck_info.z;
		int style = int(deck_info.w + 0.5);
		float clear = deck_extra.x;
		float rib = max(deck_extra.y, 0.5);
		float u = lp.z + L * 0.5;   // 0 am Schott, L an der Fassade
		float c = lp.x;             // quer, 0 in der Mitte
		float fu = max(fwidth(u), 0.0005);
		float fc = max(fwidth(c), 0.0005);
		if (ln.y > 0.5) {
			// ---------- GEHFLÄCHE ----------
			float d = clear * 0.5 - abs(c);   // Abstand zum Bord (negativ: auf dem Bord)
			// Schein der Rippen / Pfosten auf dem Belag: Lachen in der Rippenteilung, zu den Borden heller (kein Light3D)
			float dl = (fract(u / rib) - 0.5) * rib;
			float pool = exp(-dl * dl / 0.9) * (0.45 + 0.55 * smoothstep(0.0, clear * 0.5, abs(c)));
			vec3 lamp = WORK_LIGHT;
			if (style == 1) {
				// NEONDECK: polierter Kunststein, Fugen alle 1,2 m leuchten in der Zweitfarbe, Lachen in den Neonfarben
				albedo = vec3(0.24, 0.24, 0.28) * (0.9 + 0.2 * sb_hash(vec2(floor(u / 1.2), 1.0)));
				rough = 0.3;
				metal = 0.3;
				float seam = sb_line(fract(u / 1.2) * 1.2, 0.0, 0.03, fu) + sb_line(fract(u / 1.2) * 1.2, 1.2, 0.03, fu);
				emission += accent2.rgb * 1.6 * paint_glow * clamp(seam, 0.0, 1.0) * step(0.3, d) * power;
				lamp = mix(WORK_LIGHT, mix(accent.rgb, accent2.rgb, step(0.0, c)), 0.55);
			} else if (style == 2) {
				// STEG: Gitterrost (Stäbe quer alle 6 cm, Tragstäbe längs alle 0,6 m), Roststahl; durch die Lücken scheint
				// das Bernsteinlicht der Glühbirnen von unten – aus der Ferne ein warmes, helles Band
				float far_w = clamp(fu * 25.0 - 0.5, 0.0, 1.0);
				float bars = sb_line(fract(u / 0.06) * 0.06, 0.03, 0.01, fu);
				float bearers = sb_line(fract(c / 0.6 + 0.5) * 0.6, 0.3, 0.015, fc);
				float grate = mix(clamp(bars * (1.0 - far_w) + bearers, 0.0, 1.0), 0.5, far_w);
				albedo = mix(vec3(0.10, 0.08, 0.06), vec3(0.42, 0.32, 0.22), grate);
				emission += vec3(1.0, 0.62, 0.28) * 0.32 * paint_glow * (1.0 - grate) * power;
				lamp = vec3(1.0, 0.72, 0.45);
				rough = 0.7;
				metal = 0.5;
			} else {
				// GLASRÖHRE: heller Verbundbelag wie der Keller-Estrich, Plattenstöße alle 1,2 m und in der Mitte
				albedo = vec3(0.56, 0.56, 0.54) * (0.9 + 0.16 * sb_hash(vec2(floor(u / 1.2), c > 0.0 ? 2.0 : 1.0)));
				float joint = max(sb_line(fract(u / 1.2) * 1.2, 0.0, 0.012, fu) + sb_line(fract(u / 1.2) * 1.2, 1.2, 0.012, fu),
					sb_line(c, 0.0, 0.012, fc));
				albedo *= 1.0 - 0.35 * clamp(joint, 0.0, 1.0);
				rough = 0.7;
				metal = 0.1;
			}
			// Warnstreifen 0,3 m an den Borden (alle Stile), gelbe Sicherheitslinie 0,55 m davor – leuchten leicht
			float band = (1.0 - step(0.3, d)) * step(0.0, d);
			float stripe = mix(step(0.5, fract((u + c) * 2.0)), 0.5, clamp(fu * 6.0 - 0.5, 0.0, 1.0));
			albedo = mix(albedo, mix(vec3(0.05), HAZARD, stripe), band * 0.92);
			float yl = sb_line(d, 0.55, 0.05, fc);
			albedo = mix(albedo, vec3(0.34, 0.36, 0.40), yl * 0.9);
			emission += HAZARD * (0.45 * band * stripe + 0.7 * yl) * paint_glow * power;
			// Bord (außerhalb der lichten Breite): Stahlblech (der Rahmen legt die Leuchtkante darauf)
			albedo = mix(albedo, vec3(0.12, 0.12, 0.13), step(d, 0.0));
			// Schott: Winkel-Warnstreifen über die ganze Breite, Leuchtkante zum Gang
			float sill = 1.0 - step(0.4, u);
			float chev = step(0.5, fract((u + abs(c) * 0.7) * 2.2));
			albedo = mix(albedo, mix(vec3(0.05), HAZARD, chev), sill);
			emission += (HAZARD * 0.45 * paint_glow * chev * sill + vec3(1.0, 0.75, 0.3) * line_glow * sb_line(u, 0.4, 0.03, fu)) * power;
			// Fassade: Leuchtschwelle der Tür
			emission += accent.rgb * edge_glow * sb_line(u, L - 0.35, 0.03, fu) * power;
			// Leitlinie in der Mitte (gestrichelt)
			float dash = (1.0 - step(0.5, fract(u / 1.2))) * (1.0 - step(0.06, abs(c))) * step(0.6, u) * step(u, L - 0.6);
			albedo = mix(albedo, accent.rgb * 0.5, dash);
			emission += accent.rgb * 1.1 * paint_glow * dash * power;
			// VERFALL (Kopf): vor dem Arbeitslicht, das auf der Albedo liegt
			albedo = gt_apply(albedo, gm, gc, 1.0);
			rough = gt_apply_r(rough, grr, 1.0);
			// ARBEITSLICHT als Emission: Grundlicht plus Lachen – dezent, ein beleuchteter Gang, keine Leuchtplatte
			emission = emission * near_e + albedo * lamp * (deck_light + pool_light * pool) * power + ge;
		} else if (ln.y < -0.5) {
			// ---------- UNTERSEITE ---------- Lichtband in der Mitte, Leuchtlinien an den Rändern, Downlights
			albedo = gt_apply(vec3(0.07, 0.07, 0.08), gm2, gc2, 1.0);   // VERFALL: Wasserränder, Rost
			vec3 col = style == 2 ? vec3(1.0, 0.62, 0.28) : (style == 1 ? accent2.rgb : accent.rgb);
			float edge = sb_line(abs(c), W * 0.5 - 0.1, 0.05, fc);
			float mid = sb_line(c, 0.0, 0.06, fc);
			emission = (col * edge_glow * edge + mix(col, vec3(1.0), 0.2) * edge_glow * mid) * power;
			float dl = (fract(u / rib) - 0.5) * rib;
			float spot = 1.0 - step(0.14, length(vec2(dl, abs(c) - W * 0.25)));
			emission += vec3(1.0, 0.95, 0.85) * line_glow * spot * power;
			emission = emission * near_e + albedo * 0.5;
			rough = gt_apply_r(0.8, grr2, 1.0);
		} else if (abs(ln.x) > 0.5) {
			// ---------- BLENDE ---------- unten ein schmales Lichtband, oben eine feine Kante, dazwischen
			// dunkles Blech mit einem Hauch Akzent (sonst verschmilzt die Seite mit der Straße)
			float v = lp.y + T * 0.5;   // 0 unten .. T oben
			float fv = max(fwidth(v), 0.0005);
			albedo = gt_apply(vec3(0.09, 0.09, 0.11), gm2, gc2, 1.0);   // VERFALL: Rostläufer, Schmutz
			rough = gt_apply_r(0.35, grr2, 1.0);
			metal = 0.6;
			vec3 line_col = style == 1 ? accent2.rgb : (style == 2 ? vec3(1.0, 0.6, 0.2) : accent.rgb);
			float low = 1.0 - step(FASCIA_BAND, v);
			float chase = 1.0;
			if (style == 1) {
				// Lauflicht: Striche wandern zur Fassade
				chase = 0.45 + 0.55 * step(0.55, fract(u * 0.7 - TIME * 1.4));
			}
			emission = mix(line_col, vec3(1.0), HOT_CORE * 0.7) * edge_glow * low * chase
				+ accent.rgb * line_glow * sb_line(v, T - 0.03, 0.02, fv) + line_col * 0.12 * paint_glow * (1.0 - low);
			emission *= power * near_e;
		} else {
			// ---------- STIRNSEITEN ---------- am Schott Warnanstrich (Abrisskante nach einem Einsturz)
			albedo = vec3(0.06);
			if (lp.z * deck_extra.z < 0.0) {
				float stripe = step(0.5, fract((lp.x + lp.y) * 3.0));
				albedo = mix(vec3(0.05), HAZARD, stripe);
				emission = HAZARD * 0.4 * paint_glow * stripe;
			}
			albedo = gt_apply(albedo, gm2, gc2, 1.0);
			rough = gt_apply_r(0.8, grr2, 1.0);
		}
	} else {
		// ---------- RAHMEN ----------
		vec3 col = COLOR.rgb;
		float energy = UV2.x;
		float flag = UV2.y;
		if (energy > 0.0) {
			albedo = col * 0.12;
			emission = col * energy;
			rough = 0.4;
			metal = 0.0;
		} else {
			// unbeleuchteter Stahl: leicht selbstleuchtend (beleuchtete Struktur statt schwarzer Striche)
			albedo = col;
			emission = col * steel_self;
			rough = 0.45;
			metal = 0.45;
		}
		if (abs(flag - 1.0) < 0.5) {
			float stripe = step(0.5, fract((UV.x + UV.y) * 2.5));
			albedo = mix(vec3(0.04), HAZARD, stripe);
			emission = HAZARD * 0.45 * paint_glow * stripe;
			metal = 0.3;
		} else if (abs(flag - 2.0) < 0.5) {
			// Blinkfeuer: Grundlicht plus kurze Blitze, Phase je Lage (sonst blinken alle Brücken im Takt)
			float phase = sb_hash(floor(NODE_POSITION_WORLD.xz * 0.5));
			emission *= 0.22 + 0.78 * step(0.8, fract(TIME * 0.7 + phase));
		} else if (abs(flag - 3.0) < 0.5) {
			emission *= 0.35 + 0.65 * step(0.6, fract(UV.x * 0.8 - TIME * 1.5));
		} else if (abs(flag - 4.0) < 0.5) {
			// Leuchtkante: heller Kern
			emission = mix(col, vec3(1.0), HOT_CORE) * energy;
		}
		if (energy > 0.0) {
			emission *= near_e;
		}
		emission *= power;
		// VERFALL (Kopf): nur unbeleuchteter Stahl und Warnanstrich rosten, Leuchtteile bleiben sauber
		float gw = 1.0 - step(0.001, energy);
		albedo = gt_apply(albedo, gm2, gc2, gw);
		rough = gt_apply_r(rough, grr2, gw);
		// Eigenleuchten des Stahls folgt der verschmutzten Farbe (sonst glimmt der Rost hell durch)
		float steel = gw * step(0.5, abs(flag - 1.0));
		emission = mix(emission, albedo * steel_self * power, steel);
	}
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = rough;
	METALLIC = metal;
}
