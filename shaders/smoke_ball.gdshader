// smoke_ball.gdshader – Rauchballen als Partikel (Kugel-Mesh): wabernde Oberfläche, oben heller, am Rand dichter,
// fleckig ausfransend. Farbe und Deckkraft kommen aus der Partikelfarbe (Farbverlauf im ParticleProcessMaterial),
// so kann der Rauch direkt über dem Feuer orange angeleuchtet sein und oben grau werden.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// AUFHELLUNG. Der Ballen wird nach oben heller, damit eine Staubwolke plastisch wirkt. Für BRANDRAUCH ist
// das falsch: Er soll schwarz bleiben. Mit den Vorgaben verhält sich der Shader wie bisher; fx.gd legt für
// Ruß ein zweites Material mit ambient 0,32 und lit_top 0,16 an (siehe _res["soot_ball"]).
uniform float ambient = 0.55;
uniform float lit_top = 0.7;

varying vec3 local_pos;
varying float v_seed;

float smoke_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float smoke_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(smoke_hash(i + vec3(0, 0, 0)), smoke_hash(i + vec3(1, 0, 0)), f.x),
				   mix(smoke_hash(i + vec3(0, 1, 0)), smoke_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(smoke_hash(i + vec3(0, 0, 1)), smoke_hash(i + vec3(1, 0, 1)), f.x),
				   mix(smoke_hash(i + vec3(0, 1, 1)), smoke_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	v_seed = float(INSTANCE_ID) * 3.17;
	vec3 p = VERTEX * 2.2 + vec3(v_seed, v_seed * 0.5 - TIME * 0.6, TIME * 0.2);
	VERTEX += NORMAL * (smoke_noise(p) - 0.5) * 0.4;
	local_pos = VERTEX;
}

void fragment() {
	float n = smoke_noise(local_pos * 3.0 + vec3(v_seed, -TIME * 0.4, 0.0)) * 0.65
		+ smoke_noise(local_pos * 7.0 + vec3(0.0, v_seed, TIME * 0.3)) * 0.35;
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float top = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = COLOR.rgb * (ambient + lit_top * top) * (0.8 + 0.4 * n);
	ALPHA = COLOR.a * mix(0.6, 0.95, pow(1.0 - facing, 0.8)) * smoothstep(0.2, 0.45, n + 0.2);
}
