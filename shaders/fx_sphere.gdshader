// fx_sphere.gdshader – Leuchtende Kugel für Feuerbälle, Stasisfeld-Kuppeln und Energiekerne.
// Additiv mit hellem Rand (Fresnel) und wabernder Oberfläche.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.5, 0.1);
uniform float intensity = 2.0;
uniform float fade = 1.0;
uniform float core = 0.35;       // Helligkeit der Mitte (1 = voll, 0 = nur Rand)
uniform float rim_power = 2.0;
uniform float turbulence = 0.3;  // Wabern der Oberfläche

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, rim_power);
	vec3 local = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float noise = 0.5 + 0.5 * sin(local.x * 7.0 + TIME * 9.0) * sin(local.y * 6.0 - TIME * 7.0) * sin(local.z * 8.0 + TIME * 5.0);
	float shape = (core * facing + rim) * (1.0 - turbulence + turbulence * noise * 2.0);
	ALBEDO = color * intensity * shape * fade;
}
