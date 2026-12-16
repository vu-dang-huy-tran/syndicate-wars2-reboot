// Lokale Auswahl am Boden. Breite und Kantenglättung folgen dem Kameraabstand.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never, cull_disabled;

uniform bool selected = true;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	float radius = length(ground);
	float px = clamp(fwidth(radius), 0.003, 0.09);
	float aa = 0.52 * px;
	float half_width = max(selected ? 0.023 : 0.014, px * 0.66);
	// Ein kleiner Pfeil zeigt entlang der lokalen Blickrichtung (-Z).
	float tip = max(ground.y + 0.655, abs(ground.x) + 0.70 * (-ground.y - 0.805));
	float shape = abs(radius - 0.585) - half_width;
	if (selected) {
		shape = min(shape, tip);
	}
	float core = 1.0 - smoothstep(-aa, aa, shape);
	float edge = 1.0 - smoothstep(0.0, px * 1.6, shape);
	vec3 ink = selected ? vec3(0.08, 1.15, 0.49) : vec3(0.13, 0.57, 0.52);
	ALBEDO = mix(vec3(0.003, 0.02, 0.03), ink, core);
	ALPHA = mix(edge * 0.66, 1.0, core) * (selected ? 1.0 : 0.72);
}
