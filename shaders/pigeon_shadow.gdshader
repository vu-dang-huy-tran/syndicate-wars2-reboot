shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// pigeon_shadow.gdshader – weicher Kontaktschatten unter jeder Taube (pigeons.gd, Quad flach am Boden).
// INSTANCE_CUSTOM.x = Stärke (am Boden 1, beim Auffliegen weniger).

uniform float strength = 0.55;
varying float k;

void vertex() {
	k = INSTANCE_CUSTOM.x;
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(0.25, 1.0, d)) * strength * k;
}
