// disco_beam.gdshader – DISCO-STRAHLEN um die Holo-Tänzerinnen (scripts/effects/dancer_stage_fx.gd, Nutzer 2026-10-20:
// „auch nebel und discolichter für die tänzerinnen einbauen“).
// Ein geteiltes Netz mit bis zu 6 Bändern: UV.x quer (0..1), UV.y längs von der Lampe (0) zum Ziel (1), UV2.x = Nummer des
// Strahls. Lage, Breite und Farbe stellt die Anlage je Bild über die Uniform-Felder IHRES Materials (jede Anlage hat ein
// eigenes, die Netze sind geteilt) – relativ zum Ursprung der Anlage, deren Knoten weder dreht noch skaliert.
// Jedes Band dreht sich im Vertex-Shader zur Kamera (quer = Richtung x (Kamera - Punkt), wie scan_laser._line) – ein Quader
// wäre aus der 40°-Kamera je nach Blickwinkel ein Klumpen (look-lighting-pipeline).
// HELLIGKEIT: Kern ~1,0, Hof ~0,25 – unter der Glow-Schwelle 1,6, „satt, nicht blendend“. Am Boden läuft der Strahl über den
// Tiefenpuffer weich aus, vor den Gesichtern der Tänzerinnen (faces) wird er gedämpft.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 beam_from[6];    // xyz = Lampe (relativ zur Anlage), w = halbe Kernbreite an der Lampe (m)
uniform vec4 beam_to[6];      // xyz = Ziel, w = halbe Kernbreite am Ziel
uniform vec4 beam_color[6];   // rgb = Farbe (hellster Kanal 1), a = Helligkeit 0..1 (0 = Strahl aus, Band entartet)
uniform vec4 faces[4];        // Welt: xyz = Gesicht einer Tänzerin, w = Radius (0 = leer)
uniform float power = 0.0;    // Ein-/Ausblenden der ganzen Anlage
uniform float flash = 0.0;    // Stroboskop 0..1 (weißlicher Zuschlag im Kern)
uniform float glow = 1.0;     // Config.STAGE_FX_BEAM_GLOW
uniform float end_fade = 0.4; // so viel verliert der Strahl zum Ende hin (innen 0,4: er trifft den Boden; draußen 1: er verläuft im Himmel)
uniform float soft_depth = 0.3;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

const float HALO = 2.4;   // Bandbreite in halben Kernbreiten (Platz für den weichen Hof)

varying float v_across;
varying float v_along;
varying vec4 v_color;
varying float v_len;
varying float v_seed;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	int i = clamp(int(UV2.x + 0.5), 0, 5);
	vec3 a = beam_from[i].xyz;
	vec3 b = beam_to[i].xyz;
	vec3 p = mix(a, b, UV.y);
	vec3 eye = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = cross(b - a, eye - p);
	float sl = length(side);
	side = sl > 0.00001 ? side / sl : vec3(1.0, 0.0, 0.0);
	float w = mix(beam_from[i].w, beam_to[i].w, UV.y) * HALO;
	float u = UV.x * 2.0 - 1.0;
	VERTEX = p + side * u * w;
	v_across = u * HALO;
	v_along = UV.y;
	v_color = beam_color[i];
	v_len = length(b - a);
	v_seed = float(i) * 1.37;
	if (v_color.a <= 0.0005 || power <= 0.0005) {
		VERTEX = vec3(0.0);   // aus: entartetes Band, kein Bildpunkt
	}
}

void fragment() {
	float x = v_across;
	float core = exp(-x * x * 2.2);
	float halo = exp(-x * x * 0.35) * 0.24;
	float start = smoothstep(0.0, 0.04, v_along);
	float tail = 1.0 - end_fade * smoothstep(0.45, 1.0, v_along);
	// heller Punkt an der Lampe (Linse), danach Dunst im Strahl: Körnung wandert von der Lampe weg
	float lens = exp(-v_along * v_len * 7.0) * 0.55;
	float dust = 0.74 + 0.36 * vnoise(vec2(v_along * v_len * 1.6 - TIME * 0.8, v_seed));   // nur längs: ein gerader Schaft
	float k = (core * dust + halo) * start * tail + lens * core;
	vec3 col = v_color.rgb * v_color.a * k * glow + vec3(0.9, 0.86, 1.0) * flash * core * 0.3 * start;
	// weich in Boden und Möbel auslaufen (Tiefenpuffer, Godot >= 4.3: NDC-z 0..1)
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	sv.xyz /= sv.w;
	float soft = clamp((VERTEX.z - sv.z) / soft_depth, 0.0, 1.0);
	// Gesichter frei: Liegt der Bildpunkt VOR einem Gesicht und nah daran (im Bild), wird er gedämpft
	float clear = 1.0;
	for (int f = 0; f < 4; f++) {
		if (faces[f].w <= 0.0) {
			continue;
		}
		vec3 fv = (VIEW_MATRIX * vec4(faces[f].xyz, 1.0)).xyz;
		if (VERTEX.z > fv.z - 0.1) {
			vec2 d = VERTEX.xy / -VERTEX.z - fv.xy / -fv.z;
			float r = faces[f].w / -fv.z;
			clear = min(clear, mix(0.25, 1.0, smoothstep(r * 0.7, r * 1.5, length(d))));
		}
	}
	ALBEDO = col * power * soft * clear;
}
