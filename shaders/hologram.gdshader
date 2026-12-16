// hologram.gdshader – Durchscheinendes 3D-Hologramm (additiv): leuchtende Kanten (Fresnel),
// wandernde Scanlines, Flackern. Dreht sich im Vertex-Shader um die senkrechte Achse.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.2, 0.9, 1.0);
uniform float intensity = 2.5;
uniform float spin_speed = 0.6;   // Umdrehungen in rad/s (0 = steht still, z. B. Lichtkegel)
uniform float tilt = 0.0;         // Kippung um X vor dem Drehen (z. B. senkrechter Ring)
uniform float time_offset = 0.0;

varying float world_y;

void vertex() {
	float ct = cos(tilt);
	float st = sin(tilt);
	VERTEX.yz = mat2(vec2(ct, st), vec2(-st, ct)) * VERTEX.yz;
	NORMAL.yz = mat2(vec2(ct, st), vec2(-st, ct)) * NORMAL.yz;
	float a = (TIME + time_offset) * spin_speed;
	float c = cos(a);
	float s = sin(a);
	VERTEX.xz = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xz;
	NORMAL.xz = mat2(vec2(c, s), vec2(-s, c)) * NORMAL.xz;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float t = TIME + time_offset;
	float rim = pow(max(1.0 - abs(dot(NORMAL, VIEW)), 0.0), 2.0);
	float scan = 0.55 + 0.45 * step(0.5, fract(world_y * 3.0 - t * 1.5));
	float flicker = mix(1.0, 0.5, step(0.95, fract(t * 0.31)));
	ALBEDO = color * intensity * (0.1 + rim * 1.2) * scan * flicker;
}
