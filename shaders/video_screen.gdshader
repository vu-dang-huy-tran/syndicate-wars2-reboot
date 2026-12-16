// video_screen.gdshader – Werbevideo auf einem Bildschirm. Die Einzelbilder liegen als Raster in einer
// Atlas-Textur (siehe scripts/data/ad_videos.gd), abgespielt wird Bild für Bild mit der Original-Bildrate.
// Dazu Scanlines/Flackern wie bei den Holo-Tafeln und ein leicht abgedunkelter Rand.
shader_type spatial;
render_mode unshaded, cull_back;

#include "res://shaders/holo_content.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform int frame_count = 1;
uniform int columns = 1;
uniform int rows = 1;
uniform float fps = 8.0;
uniform float time_offset = 0.0;   // jeder Bildschirm startet an einer anderen Stelle
uniform float brightness = 1.3;

void fragment() {
	float t = TIME + time_offset;
	int frame = int(floor(t * fps)) % frame_count;
	vec2 cell = vec2(float(frame % columns), float(frame / columns));
	// knapp innerhalb der Zelle bleiben, damit keine Nachbarbilder hineinbluten
	vec2 uv = (cell + clamp(UV, 0.002, 0.998)) / vec2(float(columns), float(rows));
	vec3 col = texture(atlas, uv).rgb;

	col *= holo_scan(UV, t);
	vec2 edge = min(UV, 1.0 - UV);
	col *= 0.7 + 0.3 * smoothstep(0.0, 0.05, min(edge.x, edge.y));

	// Helligkeit ins ALBEDO: Mit 'unshaded' verwirft Godot 4 EMISSION ganz. Vorher stand hier
	// ALBEDO = col * 0.08 + EMISSION – übrig blieben 8 %, gemessen mittlere Luma 17 von 255: jede Videowand
	// der Stadt war fast schwarz (die Kinoleinwand hatte sich deshalb schon einen eigenen Shader gebaut).
	ALBEDO = col * brightness;
}
