// car_glass.gdshader – Getönte Autoscheiben: glatt, spiegeln die Neon-Stadt (neon_reflection),
// die Spiegelung wandert beim Fahren über die Scheibe.
shader_type spatial;
render_mode cull_disabled, specular_toon;

#include "res://shaders/neon_reflection.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.2, 0.3, 0.8);
uniform float reflection_strength = 1.4;

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	ALBEDO = tint * 0.25;
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 1.0;

	vec3 mirrored = reflect(-to_camera, world_normal);
	float fresnel = 0.3 + 0.7 * pow(1.0 - clamp(dot(to_camera, world_normal), 0.0, 1.0), 2.5);
	EMISSION = tint * 0.2 + neon_reflection(neon_reflection_u(mirrored, world_pos), mirrored.y) * fresnel * reflection_strength;
}
