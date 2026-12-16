// holo_billboard.gdshader – Leuchtender Werbe-Bildschirm (Fassade, Dach, Litfaßsäule, Laufschrift).
shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/holo_content.gdshaderinc"

uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
uniform int content = 0;
uniform float brightness = 1.15;
uniform float time_offset = 0.0;

void fragment() {
	float t = TIME + time_offset;
	vec3 bg = holo_background(UV, color_a, color_b, t);
	float shape = holo_shape(UV, content, t);
	vec3 col;
	if (content == 0) {
		col = mix(bg, bg * 0.12, shape * 0.9);                          // dunkle Silhouette
	} else {
		col = mix(bg * 0.3, mix(vec3(1.0), bg, 0.35) * 1.3, shape);     // helles Motiv
	}
	col *= holo_scan(UV, t);
	// Helligkeit ins ALBEDO: Mit 'unshaded' verwirft Godot 4 EMISSION ganz – mit ALBEDO = col * 0.06 +
	// EMISSION leuchtete jede Holotafel der Stadt mit 6 % (gemessen: Motiv kaum vom Grund zu trennen).
	ALBEDO = col * brightness;
}
