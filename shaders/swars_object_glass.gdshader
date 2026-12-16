// swars_object_glass.gdshader – Glas der Original-SW-Objekte (Originalklasse glass = Ghost-Modus, im Spiel 50 %
// gemischt). Glatt, spiegelt die Neon-Stadt, zum Rand hin (Fresnel) deckender; nachts ein schwacher Schein von
// innen, damit Glaskuppeln, Röhren und Glasdächer nicht als schwarze Löcher wirken.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

#include "res://shaders/swars_object.gdshaderinc"

uniform float opacity = 0.42;
uniform float edge_opacity = 0.9;
uniform vec3 inner_glow : source_color = vec3(0.35, 0.55, 0.8);

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_cam;
varying vec4 v_edge;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_edge = CUSTOM0;
}

void fragment() {
	// Zerstört (destruction.gd, swo_damage): Das Glas ist herausgefallen, der Rahmen bleibt (deckende Flächen des
	// Objekts zeichnen die anderen Shader)
	if (swo_damage >= 0.95) {
		discard;
	}
	SwoSurface s = swo_shade(5, UV, v_opos, v_onrm, NORMAL, VIEW, MODEL_MATRIX, INV_VIEW_MATRIX, TIME,
			dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), dFdx(v_opos), dFdy(v_opos), v_cam, v_edge);
	float fres = pow(1.0 - clamp(dot(s.normal, VIEW), 0.0, 1.0), 3.0);
	// Rahmen: Außenkanten der Glasflächen als dunkle Metallsprossen
	float e_out = 1000.0;
	for (int i = 0; i < 3; i++) {
		float dd = v_edge[i] >= 1999.0 ? v_edge[i] - 2000.0 : v_edge[i];
		if (dd >= 0.0 && dd < 999.0) {
			e_out = min(e_out, dd);
		}
	}
	float mullion = v_edge.w >= 1.0 ? 1.0 - smoothstep(0.04, 0.08, e_out) : 0.0;
	// helle Texturpixel (gemalte Rahmen und Raster) bleiben sichtbar
	float pattern = smoothstep(0.3, 0.65, swo_luma(s.base));
	ALBEDO = mix(mix(s.base * 0.35, s.base * 0.9, pattern), vec3(0.08, 0.085, 0.1), mullion);
	ROUGHNESS = mix(0.05, 0.4, mullion);
	METALLIC = mix(0.1, 0.7, mullion);
	SPECULAR = 0.95;
	// Spiegelung kommt schon aus swo_shade (Glas-Pixel); hier nur der schwache Schein von innen. Begrenzt, damit
	// kein Streifen der Spiegel-Skyline als weißer Fleck ausbrennt.
	float inner = swo_noise(v_opos * 0.7 + 3.0);
	vec3 glow_in = inner_glow * s.albedo * night * (0.25 + 0.35 * inner) * emission_gain;
	EMISSION = min(s.emission + glow_in, vec3(1.3)) * (1.0 - mullion);
	NORMAL = s.normal;
	ALPHA = mix(mix(mix(opacity, edge_opacity, fres), 0.85, pattern * 0.6) * s.alpha, 1.0, mullion);
	if (swo_damage >= 0.5) {
		// Gesprungen: helle, fast deckende Risslinien im Objektraum (kleben am Glas, egal wie es steht)
		float crack = 1.0 - smoothstep(0.0, 0.03, abs(swo_noise(v_opos * 2.7) - 0.5));
		ALPHA = max(ALPHA, crack * 0.9);
		ALBEDO = mix(ALBEDO, vec3(0.72, 0.78, 0.82), crack * 0.7);
	}
}
