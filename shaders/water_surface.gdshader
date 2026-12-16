// water_surface.gdshader – Flaches, begehbares Wasser (Wasserplätze, Becken, Teiche; scripts/effects/water.gd).
// Sehr glatt und dunkel, damit die Bildschirm-Spiegelungen (SSR) Neonschilder, Fenster und Laternen zeigen.
// Die Oberfläche lebt durch ihre Normalen:
//   - sanfte Dünung aus zwei wandernden Wellenfeldern,
//   - Wellenringe um jede Stelle, an der gerade jemand durchs Wasser läuft (ripples: x, z, Alter in s, Stärke),
//   - bei Regen kleine Tropfenringe (rain 0..1).
// An Wellenkämmen glitzert es leicht in der Tönung des Wassers (damit man die Ringe auch ohne Spiegelbild sieht).
// Alles in Weltkoordinaten: Ein Material gilt für sämtliche Wasserflächen der Stadt.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

const int RIPPLE_COUNT = 24;

uniform vec3 deep_color : source_color = vec3(0.02, 0.065, 0.09);
uniform vec3 glint_color : source_color = vec3(0.35, 0.85, 1.0);
uniform float swell = 0.035;          // Stärke der Dünung (Normalen-Neigung)
uniform float rain = 0.0;             // 0..1 Regenstärke (Tropfenringe)
uniform vec4 ripples[24];             // x, z (Welt), Alter in Sekunden, Stärke; Stärke 0 = frei

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ring um center: liefert die Neigung (Gradient) der Wellenhöhe in der Ebene
vec2 ring_slope(vec2 p, vec2 center, float age, float strength) {
	vec2 to = p - center;
	float dist = length(to) + 0.0001;
	float radius = 0.25 + age * 2.0;                 // Ausbreitung 2 m/s
	float band = dist - radius;
	float envelope = exp(-band * band * 7.0)         // schmaler Wellenzug: ein Kamm mit zwei flachen Tälern
		* exp(-age * 1.7)                           // klingt in ~2 s ab
		* smoothstep(0.0, 0.2, age + 0.05);
	float wave = cos(band * 5.5) * envelope * strength;
	return (to / dist) * wave;
}

void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;

	// Dünung: zwei schräg wandernde Wellenfelder
	vec2 slope = vec2(0.0);
	slope += vec2(cos(p.x * 1.3 + p.y * 0.7 + TIME * 0.9), sin(p.x * 0.6 - p.y * 1.1 + TIME * 0.7)) * swell;
	slope += vec2(sin(p.x * 3.1 - p.y * 2.3 - TIME * 1.6), cos(p.x * 2.2 + p.y * 3.4 + TIME * 1.3)) * swell * 0.45;

	// Wellenringe der Figuren
	float crest = 0.0;
	for (int i = 0; i < RIPPLE_COUNT; i++) {
		vec4 r = ripples[i];
		if (r.w <= 0.0) {
			continue;
		}
		vec2 s = ring_slope(p, r.xy, r.z, r.w);
		slope += s * 0.4;
		crest += length(s);
	}

	// Regentropfen: je Zelle ein Tropfen mit eigenem Takt
	if (rain > 0.01) {
		vec2 cell = floor(p / 1.4);
		for (int ox = -1; ox <= 1; ox++) {
			for (int oy = -1; oy <= 1; oy++) {
				vec2 c = cell + vec2(float(ox), float(oy));
				float seed = hash21(c);
				float period = 1.2 + seed * 1.6;
				float age = fract(TIME / period + seed * 7.0) * period;
				vec2 center = (c + vec2(hash21(c + 3.7), hash21(c + 9.1))) * 1.4;
				vec2 s = ring_slope(p, center, age * 0.6, 0.5 * rain * step(seed, 0.35 + 0.6 * rain));
				slope += s * 0.4;
				crest += length(s) * 0.5;
			}
		}
	}

	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = deep_color * (1.0 + fresnel * 1.5);
	ROUGHNESS = 0.03 + clamp(crest, 0.0, 1.0) * 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	// Glitzern auf den Wellenkämmen + kühler Schimmer im flachen Blickwinkel
	EMISSION = glint_color * (clamp(crest * 0.45, 0.0, 0.3) + fresnel * 0.04);
}
