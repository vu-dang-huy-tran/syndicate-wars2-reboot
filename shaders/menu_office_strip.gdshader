// menu_office_strip.gdshader – Die senkrechten Lichtleisten an der Rückwand des Menübüros
// (scripts/ui/holo/office_backdrop.gd). Vorher: warmweißes Emissionsmaterial mit Stärke 3,4 – unter ACES brannte es
// reinweiß aus und verlor jede Farbe. Jetzt: blasses Violett unten → kühles Cyan oben (wie die Leisten des Originals
// S-PROJ), die Enden weich ausgeblendet, kontrollierte Stärke (knapp über der Glühschwelle 0,95 – ein Hof, kein
// weißer Balken) und ein kaum merkliches Atmen. Höhe in Weltkoordinaten (y_low..y_high), weil die UVs der Leisten
// nur einen Streifen einer Atlastextur abdecken.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec4 color_low : source_color = vec4(0.70, 0.56, 1.0, 1.0);
uniform vec4 color_high : source_color = vec4(0.56, 0.86, 1.0, 1.0);
uniform float energy = 1.9;
uniform float y_low = 0.73;
uniform float y_high = 1.22;
uniform float phase = 0.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = clamp((world.y - y_low) / max(y_high - y_low, 0.001), 0.0, 1.0);
	float ends = smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(0.86, 1.0, h));
	vec3 c = mix(color_low.rgb, color_high.rgb, h);
	float breathe = 0.95 + 0.05 * sin(TIME * 0.9 + phase);
	ALBEDO = c * energy * (0.45 + 0.55 * ends) * breathe;
}
