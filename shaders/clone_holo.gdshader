// clone_holo.gdshader – Clone Shield: Hologramm-Schimmer, solange ein Agent zwischen seinem eigenen und dem geklonten
// Körper hin- und herflackert (scripts/effects/clone_fx.gd). Mintgrüne Rasterzeilen, ein heller Rand und eine grelle
// Abtastlinie, die beim Klonen vom Kopf zu den Füßen läuft und beim Auffliegen wieder hinauf.
//
// Als material_overlay wie convert_glow.gdshader: Die Figuren-Materialien sind geteilt und gecacht – an ihnen etwas zu
// ändern, ließe alle Figuren derselben Farbe mitflackern. Je Übergang EIN eigenes ShaderMaterial, das alle Teile beider
// Körper teilen; am Ende nimmt clone_fx.finish() es wieder ab.
//
// ADDITIV (anders als die Bekehrung): Die Figur soll nicht umgefärbt werden, sie soll wie eine Projektion schimmern,
// durch die der Körper durchscheint. Helligkeitsbudget (Gedächtnis look-lighting-pipeline, Glow-Schwelle 1,6 im
// hellsten Kanal): Füllung höchstens ~1,0 im Grünkanal, nur die 6 cm schmale Abtastlinie darf kurz blühen.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 tint = vec3(0.3, 1.0, 0.7);   // lineares Mintgrün
uniform float band_y = 0.0;                // Welt-Höhe der Abtastlinie
uniform float level = 0.0;                 // Gesamtstärke 0..1

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = (1.0 - facing) * (1.0 - facing);
	float d = v_world.y - band_y;
	float band = exp(-(d * d) / (0.06 * 0.06));       // grelle Linie, ~6 cm
	float wake = exp(-abs(d) / 0.3);                   // weicher Schein um die Linie
	// Rasterzeilen in Welthöhe, 8 je Meter, laufen langsam nach oben. Liegen sie enger als ~1 Bildpunkt (fwidth), werden
	// sie ausgeblendet statt zu flimmern – bei Zoom 36 ist eine Figur nur ~40 Bildpunkte hoch.
	float ly = v_world.y * 8.0 - TIME * 1.2;
	float fw = fwidth(ly);
	float lines = (0.5 + 0.5 * cos(ly * 6.2831853)) * (1.0 - smoothstep(0.3, 0.55, fw));
	vec3 col = tint * (0.08 + rim * 0.42 + lines * 0.16 + wake * 0.25);
	col += mix(tint, vec3(1.0), 0.45) * band * 1.35;
	ALBEDO = col * level;
}
