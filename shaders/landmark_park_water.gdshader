// landmark_park_water.gdshader – Teich im Zentralpark: dunkles, glattes Wasser (spiegelt über SSR Hologramm und
// Laternen) mit Ringwellen, die vom Brunnen in der Mitte nach außen wandern. Die Wellenkämme leuchten schwach in
// der Farbe der Beckenbeleuchtung – harte Kanten, damit sie im Pixel-Look als klare Bögen stehen bleiben.
// Darunter ziehen ein paar Koi ihre Kreise (nur Farbe im Shader, keine Geometrie).
shader_type spatial;
render_mode specular_toon;

uniform vec3 deep_color : source_color = vec3(0.02, 0.08, 0.12);
uniform vec3 glint_color : source_color = vec3(0.25, 0.95, 0.85);
uniform float glint_strength = 1.1;
uniform float pond_radius = 5.7;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

// Ein Koi auf einer Kreisbahn: 1 im Körper, 0 außerhalb. speed < 0 schwimmt andersherum.
float koi(vec2 p, float radius, float speed, float phase) {
	float a = TIME * speed + phase;
	vec2 center = vec2(cos(a), sin(a)) * radius;
	vec2 heading = vec2(-sin(a), cos(a)) * sign(speed);
	vec2 d = p - center;
	float along = dot(d, heading);
	float across = dot(d, vec2(heading.y, -heading.x));
	// der Schwanz schlägt, der Kopf bleibt ruhig
	across += sin(TIME * 5.0 + phase + along * 5.0) * 0.07 * smoothstep(0.15, -0.5, along);
	// vorn rund, nach hinten schmal
	float width = mix(0.07, 0.17, smoothstep(-0.55, 0.2, along));
	return 1.0 - step(1.0, length(vec2(along / 0.55, across / width)));
}

void fragment() {
	vec2 p = local_pos.xz;
	float dist = length(p);
	float angle = atan(p.y, p.x);
	// Ringwellen nach außen, in Bögen zerbrochen (sonst wirkt es wie eine Zielscheibe)
	float rings = sin(dist * 3.4 - TIME * 1.5);
	float broken = sin(angle * 5.0 + dist * 0.9 + TIME * 0.25) * 0.5 + 0.5;
	float crest = smoothstep(0.86, 0.97, rings) * smoothstep(0.35, 0.6, broken);
	// zum Rand hin ruhiger, direkt am Brunnen aufgewühlt
	float calm = 1.0 - smoothstep(pond_radius * 0.35, pond_radius, dist) * 0.65;
	float churn = smoothstep(2.4, 1.2, dist) * (0.5 + 0.5 * sin(angle * 9.0 - TIME * 3.0));

	float orange_koi = max(koi(p, 3.4, 0.22, 0.0), koi(p, 4.6, -0.17, 2.4));
	float white_koi = max(koi(p, 4.0, 0.19, 4.1), koi(p, 2.9, -0.25, 1.2));
	vec3 fish = vec3(1.0, 0.42, 0.1) * orange_koi + vec3(0.95, 0.9, 0.85) * white_koi * (1.0 - orange_koi);

	ALBEDO = mix(deep_color, fish, max(orange_koi, white_koi));
	ROUGHNESS = 0.05;
	METALLIC = 0.6;
	SPECULAR = 0.9;
	EMISSION = glint_color * (crest * calm + churn * 0.6) * glint_strength + deep_color * 0.35 + fish * 0.55;
}
