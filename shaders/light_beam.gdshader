// light_beam.gdshader – Sichtbarer Lichtkegel (Suchscheinwerfer): additiv, zur Spitze hin hell,
// zum Ende und zu den Rändern hin weich auslaufend. Ergänzt den volumetrischen Nebel, in dem
// schmale Kegel sonst kaum auffallen.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 beam_color : source_color = vec3(0.8, 0.9, 1.0);
uniform float intensity = 0.6;

void fragment() {
	// UV.y: 0 am weiten Ende (Zylinder-Oberseite), 1 am Scheinwerfer. max(): Am Rand des weiten Endes
	// interpoliert UV.y auf -1e-7, pow(negativ) ist NaN, und aus NaN macht Godots Glow einen weißen
	// 5-m-Fleck mit gepunktetem Rand (sichtbar über Arena und Holo-Plaza, wo die Kegelenden im Bild liegen).
	float along = pow(max(UV.y, 0.0), 2.2);
	// Ränder des Kegels (flach zur Blickrichtung) weicher
	float core = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = beam_color * intensity * along * core;
}
