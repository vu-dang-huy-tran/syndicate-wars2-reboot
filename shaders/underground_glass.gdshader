// underground_glass.gdshader – LEUCHTENDE SCHNITTKANTE über einem aufgeschnittenen Boden (Plan „Keller, Kellereingänge, Tunnel
// und Brücken“, 2026-10-19): ein additives Quad je aktivem Schnittvolumen knapp über dem Boden. underground_view.gd legt es
// jedes Bild über die Fläche, die der Schnitt vom Auge aus öffnet (die 8 Boxecken auf die Bodenebene projiziert + 0,3 m),
// und hier entscheidet DIESELBE Rechnung wie im Bodenshader (sw2_cut_box), was offen ist:
//   außerhalb der Öffnung   verworfen
//   Randband (edge_w)       helle Kante (Akzentfarbe, zu Weiß gezogen) × edge_glow – die Schnittkante des Bodens; folgt der
//                           Öffnung bei jeder Drehung genau, auch dem nahen Streifen vor der vorderen Schnittwand
//   Saum (SPILL_W)          schwacher Nachschein innen an der Kante (spill_alpha): die Kante „strahlt“ leicht in die Grube
//   innen                   NICHTS – verworfen
// UMBAU 2026-10-19 (Nutzer zum ersten Bild: „sehr schwer zu erkennen“): Vorher lag über der ganzen Öffnung ein Glas mit
// 1-m-Raster, Schraffur und Abtastzeile (Alpha 0,12). Von oben deckte dieses Raster Boden, Wände und Möbel der Grube mit
// demselben Cyan-Gitter zu – keine Tiefe mehr, der Inhalt ertrank. Jetzt bleibt nur die Kante; Figuren oben über der Grube
// liest man über die Abdunklung der Straße (outline_dither, sw2_ug_focus), nicht über ein Glas.
// LEISER 2026-10-20 (Nutzer zum Pfeilerbild: „die outlines sind viel zu stark am leuchten“): Die Kante lag bei 3,3 (zu Weiß
// gezogen) auf 0,13 m, dazu 0,55 m Nachschein – weit über der Glow-Schwelle 1,6, also ein breiter blendender Hof um die ganze
// Grube. Jetzt etwa ein Drittel auf halber Breite, der Nachschein schmal und kaum zu sehen: eine dünne Linie ohne Hof. Die Stärken
// sind Uniforms (Vorgaben = Config.UNDERGROUND_RIM_*), underground_kit.tune_glass setzt sie aus config.gd.
// Die Ränder sind hart (kein weicher Übergang): Palette und Dither des Spiels zerlegen weiche Säume ohnehin in Stufen.
// Kein Schatten, kein Nebel, keine Tiefe (depth_draw_never) – der Umriss-Post-Process sieht das Glas nicht.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/underground_cut.gdshaderinc"

uniform float edge_w = 0.05;      // Breite des leuchtenden Randbands in Metern (Box in x/z um so viel geschrumpft) – Config.UNDERGROUND_RIM_WIDTH
uniform float edge_glow = 1.1;    // Kantenhelligkeit, unter der Glow-Schwelle (kein Hof) – Config.UNDERGROUND_RIM_GLOW
uniform float spill_alpha = 0.05; // Nachschein innen an der Kante (Deckkraft) – Config.UNDERGROUND_RIM_SPILL
const float EDGE_WHITE = 0.3;     // so weit wird die Akzentfarbe zu Weiß gezogen (heller Kern)
const float SPILL_W = 0.2;        // Breite des Nachscheins (m ab Öffnungsrand)

instance uniform int slot = 0;    // welcher Schnittplatz (sw2_cut0..3) – setzt underground_view je Quad
instance uniform vec4 accent : source_color = vec4(0.35, 0.95, 1.0, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Ableitungen VOR jedem Verwerfen und Verzweigen (sonst undefiniert im ungleichförmigen Kontrollfluss)
	vec2 p = world_pos.xz;
	vec2 fw = max(fwidth(p), vec2(0.001));
	vec4 c = sw2_cut0_c;
	vec4 h = sw2_cut0_h;
	if (slot == 1) {
		c = sw2_cut1_c;
		h = sw2_cut1_h;
	} else if (slot == 2) {
		c = sw2_cut2_c;
		h = sw2_cut2_h;
	} else if (slot == 3) {
		c = sw2_cut3_c;
		h = sw2_cut3_h;
	}
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 d = world_pos - eye;
	if (sw2_cut_eye.w < 0.5 || !sw2_cut_box(eye, d, c, h)) {
		discard;
	}
	// Randband: ein Pixel Mindestbreite, sonst reißt die Kante aus der Ferne
	float ew = max(edge_w, max(fw.x, fw.y) * 1.5);
	vec4 hi = vec4(max(h.x - ew, 0.01), h.y, max(h.z - ew, 0.01), h.w);
	vec3 col = accent.rgb;
	if (!sw2_cut_box(eye, d, c, hi)) {
		ALBEDO = mix(col, vec3(1.0), EDGE_WHITE) * edge_glow;
		ALPHA = 1.0;
	} else {
		vec4 hs = vec4(max(h.x - SPILL_W, 0.01), h.y, max(h.z - SPILL_W, 0.01), h.w);
		if (spill_alpha <= 0.0 || sw2_cut_box(eye, d, c, hs)) {
			discard;   // innen: kein Glas, kein Raster – der Blick geht frei in die Grube
		}
		ALBEDO = col;
		ALPHA = spill_alpha;
	}
}
