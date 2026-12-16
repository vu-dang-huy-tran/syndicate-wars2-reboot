// charred.gdshader – Verkohlte Oberfläche für verbrannte Figuren, Autowracks und Trümmer: fast schwarz,
// rissig, in den Rissen glimmt Glut. Instanz-Parameter heat (destruction.gd): 1 = glüht noch, 0 = erkaltet.
shader_type spatial;
render_mode specular_toon;

instance uniform float heat = 0.0;
uniform vec3 char_color : source_color = vec3(0.035, 0.03, 0.028);

float char_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float char_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(char_hash(i + vec3(0, 0, 0)), char_hash(i + vec3(1, 0, 0)), f.x),
				   mix(char_hash(i + vec3(0, 1, 0)), char_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(char_hash(i + vec3(0, 0, 1)), char_hash(i + vec3(1, 0, 1)), f.x),
				   mix(char_hash(i + vec3(0, 1, 1)), char_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = char_noise(world_pos * 5.0) * 0.65 + char_noise(world_pos * 13.0) * 0.35;
	ALBEDO = char_color * (0.55 + n * 0.9);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	// Glut in den Rissen, flackernd und langsam erlöschend.
	// UMBAU 2026-09-23: Die Glut hatte Stärke 3,5 – weit über der Bloom-Schwelle 1,6. Der Glow verschmierte
	// die einzelnen Risse zu einer Fläche, und eine verbrannte Figur lag als durchgehend orange leuchtender
	// Klumpen auf der Straße statt als verkohlter Körper mit glimmenden Rissen. 1,35 bleibt knapp darunter:
	// Die Risse glühen, blühen aber nicht ineinander. Das Fenster ist zugleich schmaler (0,64 bis 0,74),
	// damit es wirklich RISSE sind und nicht die halbe Oberfläche.
	float cracks = smoothstep(0.64, 0.74, char_noise(world_pos * 4.0 + vec3(0.0, TIME * 0.15, 0.0)));
	float flicker = 0.7 + 0.3 * sin(TIME * 9.0 + n * 30.0);
	EMISSION = vec3(1.0, 0.28, 0.04) * cracks * heat * heat * 1.35 * flicker;
}
