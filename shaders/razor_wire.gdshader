// razor_wire.gdshader – Razor Wire: fast durchsichtiger Stahldraht, der nur schimmert (Nutzer 2026-10-07: „der Draht soll nicht weiß sein,
// sondern fast durchsichtig, der schimmert“). Die Grundhelligkeit ist kaum mehr als ein Hauch; dazu läuft ein Glanzpunkt am Draht entlang,
// und einzelne Stellen funkeln auf (Phase je Stück, instance uniform). Additiv: Wo der Draht nicht glänzt, sieht man hindurch auf den Boden.
// Helligkeit: Hauch 0,035 (zweite Runde: „fast durchsichtig, der schimmert“ – die erste mit 0,09 stand noch als weißes Gitter im Bild), Glanzpunkt bis 0,6 – dünne Linien brauchen Helligkeit statt Dicke (look-lighting-pipeline), bleiben aber
// weit unter der Bloom-Schwelle.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.50, 0.68, 0.92);
instance uniform float phase = 0.0;

varying float v_x;

void vertex() {
	v_x = VERTEX.x;   // 0..1 entlang des Stücks (Einheitsmesh, siehe razor_wires._unit_mesh)
}

void fragment() {
	float run = pow(max(sin(v_x * 16.0 - TIME * 2.4 + phase * 6.2831), 0.0), 14.0);      // Glanzpunkt, der entlangläuft
	float twinkle = pow(0.5 + 0.5 * sin(TIME * 1.6 + phase * 53.0 + v_x * 5.0), 8.0);    // einzelnes Aufblitzen
	float lum = 0.035 + run * 0.42 + twinkle * 0.16;
	vec3 col = mix(tint, vec3(0.72, 0.88, 1.0), clamp(run + twinkle * 0.5, 0.0, 1.0));
	ALBEDO = col * lum;
}
