// landmark_cinema_screen.gdshader – Kinoleinwand des HOLO-PALASTS (scripts/world/landmarks/cinema.gd).
// Spielt ein Werbevideo aus einer Atlas-Textur ab (gleiche Parameter wie video_screen.gdshader, siehe
// scripts/data/ad_videos.gd), aber als HELLE Leinwand: Bei render_mode unshaded zählt nur ALBEDO – EMISSION wird
// ignoriert –, deshalb steckt die Helligkeit hier im ALBEDO (HDR > 1 -> Glow). Aus der Ferne ist die Leinwand nur
// wenige Pixel groß; vier versetzte Abtastungen je Pixel glätten das Flimmern der 96x64-Bilder.
shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/holo_content.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform int frame_count = 1;
uniform int columns = 1;
uniform int rows = 1;
uniform float fps = 8.0;
uniform float time_offset = 0.0;   // jede Leinwand startet an einer anderen Stelle
uniform float brightness = 2.6;

vec3 frame_color(vec2 cell, vec2 uv) {
	// knapp innerhalb der Zelle bleiben, damit (lineare Filterung) keine Nachbarbilder hineinbluten
	return texture(atlas, (cell + clamp(uv, 0.008, 0.992)) / vec2(float(columns), float(rows))).rgb;
}

void fragment() {
	float t = TIME + time_offset;
	int frame = int(floor(t * fps)) % frame_count;
	vec2 cell = vec2(float(frame % columns), float(frame / columns));
	vec2 dx = dFdx(UV) * 0.25;
	vec2 dy = dFdy(UV) * 0.25;
	vec3 col = 0.25 * (frame_color(cell, UV + dx + dy) + frame_color(cell, UV - dx + dy)
		+ frame_color(cell, UV + dx - dy) + frame_color(cell, UV - dx - dy));

	// Projektor-Look: Scanlines/Flackern wie bei den Holo-Tafeln, Rand leicht abgedunkelt, Schwarz bleibt nicht ganz schwarz
	col = col * 0.92 + vec3(0.03, 0.02, 0.05);
	col *= holo_scan(UV, t);
	vec2 edge = min(UV, 1.0 - UV);
	col *= 0.75 + 0.25 * smoothstep(0.0, 0.06, min(edge.x, edge.y));

	ALBEDO = col * brightness;
}
