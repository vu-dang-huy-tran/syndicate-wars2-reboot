// md_dust_draw.gdshader – Zeichnet ein Staubteilchen des Molecular Dissolvers (md_dust_process.gdshader) als kleines
// Blättchen, das zur Kamera zeigt. Farbe und Deckung kommen aus dem Teilchen (COLOR), die Größe aus seiner Skalierung.
//
// MINDESTGRÖSSE IN BILDPUNKTEN: Bei ZOOM_DEFAULT (36 m) deckt ein Bildpunkt 3–4 cm – Teilchen von 4 cm wären dort
// halbe Pixel, die flimmern oder ganz verschwinden. Darum wächst jedes Blättchen auf mindestens min_pixels Bildpunkte
// (wie die Augen in face_marks.gdshader). Nah heran (12 m) bleibt es so fein, wie es gebaut ist.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float min_pixels = 1.7;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec4 view_center = VIEW_MATRIX * vec4(center, 1.0);
	float depth = max(-view_center.z, 0.05);
	float px_per_m = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / depth;
	float quad = max(s, min_pixels / px_per_m) * step(0.0005, s) * step(0.004, COLOR.a);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world = center + (right * VERTEX.x + up * VERTEX.y) * quad;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float mask = 1.0 - smoothstep(0.45, 1.0, dot(q, q));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * mask;
}
