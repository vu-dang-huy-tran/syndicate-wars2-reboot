// open_ground.gdshader – OFFENER BODEN der gezeichneten (Freiform-)Karten: alles, was weder Fahrbahn noch Pflaster ist
// (freeform_ground.gd schneidet die Bodenkacheln exakt an der befestigten Fläche aus).
// WARUM ein eigener Shader: Der Boden der Rasterstadt ist der Straßenasphalt (street_surface) – auf einer leeren Karte
// zeichnete er die 66-m-Phantomstraßen samt Zebrastreifen quer übers Gelände. Hier gibt es KEINE Markierungen, nur
// Belag, Korn und dasselbe Wetter (Pfützen, Wellen, Ringe) wie auf der Straße.
// Stile (style, freeform_materials.set_ground_style):
//   0 concrete – gegossene Betonfläche: große 6-m-Felder mit schwachen Dehnfugen, Flecken, fleckiger Ton
//   1 dirt     – festgetretene Erde: dunkler, rauer, stärker gekörnt, mehr Pfützen
//   2 lot      – alter Parkplatz-Asphalt: wie die Fahrbahn ohne Linien, mit Teerflicken und feinen Regenpfützen
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie street_surface)

#include "res://shaders/street_common.gdshaderinc"
#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)
#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

uniform int style = 0;
uniform vec3 concrete_color : source_color = vec3(0.34, 0.34, 0.33);
uniform vec3 dirt_color : source_color = vec3(0.23, 0.2, 0.17);
uniform vec3 lot_color : source_color = vec3(0.15, 0.15, 0.16);
uniform float patch_strength = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;
	float px = fwidth(p.x) + fwidth(p.y);  // Meter je Bildpunkt (grob) – für die Lichtspuren
	vec2 gr = street_grain(p);
	float grain = gr.x;
	float grain_fine = gr.y;
	float dry = street_dry(p, style == 2);   // feine Regenpfützen nur auf Asphalt (Bedingung hängt nur am Uniform)
	vec3 albedo;
	float roughness;
	float specular = 0.5;
	float skin = 0.7;
	vec3 emission = vec3(0.0);   // Leuchtanteile der Stadtteil-Optik
	// großflächige Fleckigkeit aus der Pfützenmaske in grober Kachel (kein weiterer Texturtyp)
	float blotch = texture(puddle_tex, p / 57.0 + vec2(0.31, 0.77)).r;

	if (style == 1) {
		// Erde: dunkel, grob gekörnt, fleckig; saugt kaum Glanz, steht aber schneller unter Wasser
		albedo = dirt_color * (0.55 + 0.9 * grain + 0.35 * grain_fine) * mix(0.8, 1.15, blotch);
		albedo *= mix(0.5, 1.0, dry);
		roughness = mix(0.1, 0.95, dry);
		skin = 0.55;
	} else if (style == 2) {
		// Parkplatz-Asphalt: der Belag der Fahrbahn, dazu Teerflicken auf einem Weltraster (keine Fahrtrichtung)
		albedo = lot_color * (0.45 + 0.8 * grain + 0.45 * grain_fine);
		albedo *= mix(0.55, 1.0, dry);
		roughness = mix(0.05, 0.85, dry);
		vec2 tp = street_patch(p, vec2(41.0, 7.0));
		float patched = tp.x * patch_strength;
		if (patched > 0.001) {
			vec3 tar = lot_color * (tp.y + 0.35 * grain) * mix(0.55, 1.0, dry);
			albedo = mix(albedo, tar, patched * 0.9);
			roughness = mix(roughness, 0.65, patched * dry);
		}
		gr_asphalt(p, 0.0, albedo, roughness, emission);   // VERFALL: Öl, Schlaglöcher, Risse, Müll
		skin = 1.0;
	} else {
		// Beton: 6-m-Gussfelder, Dehnfugen nur angedeutet (−15 %) und aus der Ferne ausgeblendet – sie sollen nicht
		// als Straßenraster lesen, nur die Fläche gliedern
		vec2 field = p / 6.0;
		vec2 fw = fwidth(field);
		vec2 line_d = abs(fract(field + 0.5) - 0.5);
		vec2 j2 = 1.0 - smoothstep(vec2(0.006) - fw * 0.5, vec2(0.006) + fw * 0.5, line_d);
		float joint = max(j2.x, j2.y) * (1.0 - smoothstep(0.01, 0.03, max(fw.x, fw.y)));
		float tone = street_hash(floor(field) + vec2(13.0, 5.0)) * 0.12 - 0.06;
		albedo = concrete_color * (0.7 + 0.35 * grain + 0.15 * grain_fine + tone) * mix(0.85, 1.1, blotch);
		albedo *= 1.0 - 0.15 * joint;
		albedo *= mix(0.75, 1.0, dry);
		roughness = mix(0.25, 0.85, dry);
		gr_pavement(p, floor(field), joint, 9.0, albedo, roughness, emission);   // VERFALL: Flecken, Risse, Unkraut in den Dehnfugen
	}

	vec3 shaped;
	vec3 gloss;        // LICHTSPUREN (street_gloss.gdshaderinc)
	vec2 gloss_grad;
	if (street_wet(p, dry, 0.0, skin, world_normal, px, albedo, roughness, specular, shaped, gloss, gloss_grad)) {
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
