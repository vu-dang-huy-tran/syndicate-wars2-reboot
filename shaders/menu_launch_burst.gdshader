// menu_launch_burst.gdshader – Bildstörung beim Sturz ins Hologramm (scripts/ui/holo/launch_sequence.gd): additive
// Abtastzeilen, grobkörniges Rauschen und zerrissene Zeilen, die mit amount 0..1 anschwellen – kurz bevor der
// violett-weiße Blitz kommt. Additiv, damit nichts abgedunkelt wird (der Blitz übernimmt danach das ganze Bild).
shader_type canvas_item;
render_mode blend_add;

uniform float amount = 0.0;
uniform vec4 tint : source_color = vec4(0.75, 0.6, 1.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float t = TIME;
	float lines = 0.5 + 0.5 * sin(FRAGCOORD.y * 1.6 + t * 40.0);
	float n = hash(floor(FRAGCOORD.xy / 2.0) + floor(t * 30.0));
	float row = floor(FRAGCOORD.y / 6.0);
	float torn = step(0.86, hash(vec2(row, floor(t * 18.0))));
	float a = amount * (0.16 * lines + 0.30 * n * n + 0.55 * torn * n);
	COLOR = vec4(mix(tint.rgb, vec3(1.0), n * 0.5) * clamp(a, 0.0, 1.0), 1.0);
}
