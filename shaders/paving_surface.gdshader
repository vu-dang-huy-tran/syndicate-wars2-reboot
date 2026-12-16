// paving_surface.gdshader – GEHWEG / PFLASTER der gezeichneten (Freiform-)Stadt: 1,5-m-Betonplatten mit Fugen und
// leicht unterschiedlichem Ton, dunklerer Bordsteinstreifen mit heller Oberkante, Gullideckel alle 12 m, Nässe wie
// die Straße. Look und Zahlen wie der Gehweg-Zweig von street_surface.gdshader – nur woher die Koordinaten kommen,
// ist neu: Die Flächen sind krumm und beliebig geschnitten, also liefert road_mesher.gd die Koordinaten je Punkt.
//
// DREI UV-MODI (UV2.x, je Stück konstant):
//   0 CURB  – Bänder entlang eines Bordsteinlaufs: UV = (d Abstand zum Bordstein, s entlang des Laufs). Das
//             Plattenraster folgt der Kante, auch in Kurven (Fugen quer zur Kante laufen radial).
//   1 LOCAL – Ecken und enge Kurven: UV = lokales Raster entlang der Eckhalbierenden (vom Mesher aus frame).
//             Ein Kantenraster würde dort zu einem Sonnenstrahl-Moiré zusammenlaufen.
//   2 WORLD – Innenflächen, Hausflächen, Vorplätze: UV = Welt-xz, das 1,5-m-Raster wie heute.
// Fugen in allen Modi mit fwidth geglättet und aus der Ferne zum Mittelton ausgeblendet (kein Flimmern).
//
// WEITERE ATTRIBUTE:
//   CUSTOM0 = (d Abstand zum nächsten Bordstein, s entlang des Laufs, Lauflänge L, Phasenversatz der Gullideckel)
//             – d für den Bordsteinstreifen in ALLEN Modi (auch um Ecken), s/L/Phase nur für die Gullideckel.
//   UV2.y   = Gullideckel erlaubt (nur CURB-Bänder). Deckel alle 12 m ab der LAUFMITTE (+ Phase 0 oder 6 m, vom
//             Mesher so gewählt, dass keiner unter eine Laterne fällt), nie näher als 1,8 m am Laufende (Ecke).
//   COLOR   = Viertel-Pflasterton in sRGB (hier nach linear umgerechnet, wie source_color es für die Uniforms tut)
//             und in alpha die Art: 1 Band/Ecke, 0,5 Innenfläche, 0 Seitenfläche (Bordstein-/Rückkante).
// Bordsteinfarbe = Pflasterton × 0,65 in sRGB – genau material_library.sidewalk_variant (darkened(0.35)).
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie street_surface)

#include "res://shaders/street_common.gdshaderinc"
#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)
#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

const float SLAB = 1.5;          // Plattenmaß
const float GROUT = 0.0175;      // halbe Fugenbreite in Plattenmaßen (0,035 wie im Raster = 5 cm)

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 slab_uv;            // Modus-Koordinaten in m
varying vec4 curb_run;           // d, s, L, Phase
varying flat vec2 mode_ok;       // Modus, Gullideckel erlaubt
varying flat vec4 tint_kind;     // sRGB-Ton, Art

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	slab_uv = UV;
	curb_run = CUSTOM0;
	mode_ok = UV2;
	tint_kind = COLOR;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;
	vec2 gr = street_grain(p);
	float grain = gr.x;
	float grain_fine = gr.y;
	float dry = street_dry(p, false);   // feine Regenpfützen gibt es nur auf der Fahrbahn
	float px = fwidth(p.x) + fwidth(p.y);  // Meter je Bildpunkt (grob)
	vec3 tint = clamp(tint_kind.rgb, vec3(0.0), vec3(1.0));
	vec3 slab_color = srgb_to_linear(tint);
	vec3 curb_color = srgb_to_linear(tint * 0.65);
	float kind = tint_kind.a;
	float cover = 0.0;
	vec3 albedo;
	float roughness;
	float specular = 0.5;
	vec3 emission = vec3(0.0);   // Leuchtanteile der Stadtteil-Optik (Konfetti, Blütenblätter)

	if (kind < 0.25 || world_normal.y < 0.5) {
		// Seitenfläche: Bordstein zur Fahrbahn oder Rückkante zum offenen Boden
		albedo = curb_color * (0.75 + 0.5 * grain);
		roughness = 0.8;
	} else {
		// Betonplatten 1,5 m mit Fugen und leicht unterschiedlichem Ton
		vec2 tile = slab_uv / SLAB;
		vec2 fw = fwidth(tile);
		vec2 line_d = abs(fract(tile - GROUT + 0.5) - 0.5);        // Abstand zur Fugenmitte in Plattenmaßen
		vec2 g2 = 1.0 - smoothstep(vec2(GROUT) - fw * 0.5, vec2(GROUT) + fw * 0.5, line_d);
		float grout = max(g2.x, g2.y);
		grout = mix(grout, 4.0 * GROUT, smoothstep(0.02, 0.06, max(fw.x, fw.y)));  // Ferne: mittlere Fugendichte
		float tone = street_hash(floor(tile)) * 0.2 - 0.1;
		albedo = slab_color * (0.72 + 0.35 * grain + 0.18 * grain_fine + tone);
		albedo = mix(albedo, albedo * 0.35, grout);

		float d = curb_run.x;
		// Gullideckel: nur auf CURB-Bändern, alle 12 m ab der Laufmitte, Mitte 0,82 m hinter der Kante (Ø 0,72 m)
		if (mode_ok.x < 0.5 && mode_ok.y > 0.5) {
			float s = curb_run.y;
			float run_len = curb_run.z;
			float anchor = run_len * 0.5 + curb_run.w;
			float cover_at = anchor + round((s - anchor) / 12.0) * 12.0;
			float la = s - cover_at;
			float r = length(vec2(la, d - 0.82));
			float aa = max(px, 0.005);
			if (cover_at > 1.8 && cover_at < run_len - 1.8) {
				cover = 1.0 - smoothstep(0.36 - aa, 0.36 + aa, r);
			}
			if (cover > 0.001) {
				float rim = smoothstep(0.29, 0.31, r);  // helle Randfase außen (5 cm)
				// Schlitze quer zur Kante, 20-cm-Teilung; deckt ein Pixel mehr als ~5 cm, bleibt nur der Mittelton
				float slots = step(0.5, fract(la * 5.0 + 0.25)) * (1.0 - rim);
				slots = mix(slots, 0.5 * (1.0 - rim), smoothstep(0.04, 0.09, px));
				vec3 iron = slab_color * 0.47 * (0.85 + 0.3 * grain);
				iron *= (1.0 - 0.2 * slots) * (1.0 + 0.3 * rim);
				albedo = mix(albedo, iron, cover);
			}
		}
		// Bordsteinkante: dunklerer Streifen mit heller Oberkante (in allen Modi, auch um die Ecken)
		if (d < 0.4) {
			albedo = curb_color * (0.75 + 0.5 * grain);
			albedo *= 1.0 + step(d, 0.06) * 0.35;
		}
		roughness = mix(0.25, 0.8, dry);
		roughness = mix(roughness, 0.4, cover);  // Gusseisen: glatter als Beton
		albedo *= mix(0.75, 1.0, dry);
		// VERFALL (siehe street_surface): Platten verschieden verwittert, Flecken, Risse, kaputte Platten, Unkraut, Müll
		gr_pavement(p, floor(tile), grout, d, albedo, roughness, emission);
	}

	vec3 shaped;
	vec3 gloss;        // LICHTSPUREN (street_gloss.gdshaderinc)
	vec2 gloss_grad;
	if (street_wet(p, dry, 0.0, 0.7, world_normal, px, albedo, roughness, specular, shaped, gloss, gloss_grad)) {
		NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
	}
	gloss_k = gloss;
	gloss_n = street_gloss_normal(world_normal, gloss_grad, VIEW_MATRIX);

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission;
}

#include "res://shaders/street_gloss_light.gdshaderinc"   // light(): Lichtspuren auf nassem Belag
