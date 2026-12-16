// scope_sky.gdshader – ZIELFERNROHR (2026-11-25): Himmelskuppel des Zielfernrohrs (Vertrag S/zielfernrohr/VERTRAG.md §4.8).
// SphereMesh 48x24 mit r = fade_end + 10 (390 m) als Kind der Kamera (scripts/effects/scope_sky.gd), innen gesehen (cull_front).
// Nur sichtbar, solange ScopeState.dome > 0 – in Iso ist die Kuppel unsichtbar, das Bild bleibt bitgleich.
// Der Himmel selbst steht in scope_sky.gdshaderinc (EINE Funktion, auch für die Fern-Überblendung in outline_dither).
//
// TIEFE: Die Kuppel schreibt Tiefe (depth_draw_opaque), und zwar EXAKT auf der Kugel ss_dome_radius – nicht auf der Facette. Die
// 24 Ringe liegen bis 3,3 m innerhalb der Kugel; mit der Facetten-Tiefe gäbe es eine Schale 386,7–390 m, in der die Stadt weder
// überblendet noch verdeckt würde. So ist jeder Kuppel-Bildpunkt radial genau 390 m entfernt, und outline_dither überblendet
// alles, was davor liegt (radial < fade_end + 9), und lässt die Kuppel selbst samt Tiefenschärfe in Ruhe.
// ss_intro (= ScopeState.dome) mischt von der Hintergrundfarbe des Environments zum Himmel: beim Einblenden im Flug keine Kante.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_opaque, shadows_disabled;

#include "res://shaders/scope_sky.gdshaderinc"

uniform vec3 ss_bg = vec3(0.01, 0.01, 0.025);   // = env.background_color (Anzeigewert, wird wie dort linearisiert)
uniform float ss_dome_radius = 390.0;           // = fade_end + 10 (scope_sky.gd)

void fragment() {
	vec3 dir_v = normalize(VERTEX);
	vec3 dir_w = normalize(mat3(INV_VIEW_MATRIX) * dir_v);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 sky = ss_sky(dir_w, eye, TIME);
	ALBEDO = mix(ss_lin(ss_bg), sky, clamp(ss_intro, 0.0, 1.0));
	vec4 clip = PROJECTION_MATRIX * vec4(dir_v * ss_dome_radius, 1.0);
	DEPTH = clip.z / clip.w;
}
