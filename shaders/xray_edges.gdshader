// xray_edges.gdshader – Gebäude in der Röntgen-Ansicht: nur feine, leicht leuchtende Kantenlinien.
// Ersetzt in diesem Modus das Material der Quader-Meshes. BoxMesh verteilt seine sechs Flächen
// auf ein 3x2-UV-Raster; die Rasterkanten sind also genau die Kanten des Quaders.
// Linienbreite in Bildschirm-Pixeln (fwidth), Rückseiten schwächer mitgezeichnet wie auf einem Röntgenbild.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 edge_color : source_color = vec3(0.35, 0.85, 1.0);
uniform float intensity = 0.1;
uniform float back_intensity = 0.35; // Anteil für verdeckte Rückkanten
uniform float fill = 0.02;           // Hauch von Fläche, damit Körper erkennbar bleiben
uniform float line_width = 1.0;      // in Pixeln
uniform float amount = 1.0;          // Gesamtdeckkraft: 0 = unsichtbar (die Strichzeichnung blendet damit weich ein und aus)
// UNTERGRUND-FOKUS (underground_view.gd, 2026-10-19): Solange ein Keller aufgeschnitten gezeigt wird, lagen die Kantenlinien des
// Hauses darüber (und jedes Sichtblockers) als helle Striche quer über der Grube – sie kommen nach dem Umriss-Post-Process, der
// den Rest der Oberwelt abdunkelt, also dunkeln sie hier selbst ab. 0 = wie immer.
global uniform float sw2_ug_focus;
const float UG_LINES_DIM = 0.75;

void fragment() {
	vec2 cell = UV * vec2(3.0, 2.0);
	vec2 to_edge = min(fract(cell), 1.0 - fract(cell)) / max(fwidth(cell), vec2(1e-5));
	float line = 1.0 - clamp(min(to_edge.x, to_edge.y) - line_width * 0.5, 0.0, 1.0);
	float side = FRONT_FACING ? 1.0 : back_intensity;
	ALBEDO = edge_color * intensity * side;
	ALPHA = max(line, fill) * amount * (1.0 - UG_LINES_DIM * sw2_ug_focus);
}
