// gas_cloud.gdshader – Giftgaswolke als echtes Nebelvolumen (FogVolume): dichte, wirbelnde Schwaden,
// die sich vom Boden aus aufbauen, farbig leuchten und langsam zerfasern.
shader_type fog;

uniform vec3 gas_color : source_color = vec3(0.4, 1.0, 0.5);
uniform float density = 0.0;       // Gesamtdichte (wird von combat/fx ein- und ausgeblendet)
uniform float glow = 0.6;          // Eigenleuchten in der Gasfarbe
uniform float swirl_speed = 0.6;
uniform float seed = 0.0;

float gas_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float gas_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(gas_hash(i + vec3(0, 0, 0)), gas_hash(i + vec3(1, 0, 0)), f.x),
				   mix(gas_hash(i + vec3(0, 1, 0)), gas_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(gas_hash(i + vec3(0, 0, 1)), gas_hash(i + vec3(1, 0, 1)), f.x),
				   mix(gas_hash(i + vec3(0, 1, 1)), gas_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fog() {
	vec3 local = UVW - 0.5;                // -0.5..0.5 innerhalb des Volumens
	float t = TIME * swirl_speed + seed;
	// Wirbel: Koordinaten um die Hochachse drehen, je höher desto stärker
	float angle = t * 0.6 + local.y * 3.0;
	vec2 xz = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * local.xz;
	vec3 p = vec3(xz.x, local.y, xz.y) * 4.0 + vec3(0.0, -t * 0.8, 0.0) + vec3(seed);
	float n = gas_noise(p) * 0.55 + gas_noise(p * 2.3 + 11.0) * 0.3 + gas_noise(p * 5.1 + 3.0) * 0.15;
	// kugelig-flache Wolke, am Boden dicht, oben ausfransend
	float shape = 1.0 - smoothstep(0.25, 0.5, length(vec3(local.x, (local.y + 0.25) * 1.4, local.z)));
	float clouds = smoothstep(0.35, 0.65, n) * shape;
	DENSITY = density * clouds * 3.0;
	ALBEDO = gas_color;
	EMISSION = gas_color * glow * clouds;
}
