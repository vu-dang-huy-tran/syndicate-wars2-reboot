// holo_projection.gdshader – Durchscheinende, frei schwebende Holo-Projektion (additiv).
//   billboard = true:  Fläche zeigt immer zur Kamera (Figuren über Holo-Projektoren)
//   billboard = false: Fläche bleibt in der Welt ausgerichtet (Werbung über Kreuzungen, für die Autos lesbar)
//   turn_period > 0:   dreht sich alle turn_period Sekunden in turn_duration Sekunden um 90° weiter
//   use_video = true:  zeigt statt der Holo-Grafik ein Werbevideo aus einer Atlas-Textur (ad_videos.gd)
//   use_image = true:  zeigt ein Plakatbild (ad_posters.gd) – die Himmelswerbung über den Projektoren
//                      (advertising_builder.sky_projector); gefiltert mit Mipmaps, weil sie groß und fern ist
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "res://shaders/holo_content.gdshaderinc"

uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
uniform int content = 0;
uniform float intensity = 1.3;
uniform float time_offset = 0.0;
uniform bool billboard = true;
uniform float turn_period = 0.0;
uniform float turn_duration = 1.2;

uniform bool use_video = false;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform int frame_count = 1;
uniform int columns = 1;
uniform int rows = 1;
uniform float fps = 8.0;
uniform float video_time_offset = 0.0;
uniform float video_brightness = 0.9;   // additiv: dunkle Bildteile bleiben durchsichtig

uniform bool use_image = false;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float image_brightness = 1.0;
// Himmelsprojektor (advertising_builder.sky_projector): Das Bild wird ZEILEN- UND REIHENWEISE geschrieben – alle
// write_period Sekunden, in write_time Sekunden, Zeile für Zeile von oben nach unten und in jeder Zeile Zelle für
// Zelle von links nach rechts (write_lines x write_cols). Die Schreibzelle leuchtet hell (write_color), dort endet
// der dünne Strahl des Projektors (sky_write_beam.gdshader, dieselbe Uhr TIME + time_offset und dieselben Zahlen).
// Kurz vor dem nächsten Durchgang verlischt das Bild. write_period 0 = aus.
uniform float write_period = 0.0;
uniform float write_time = 6.0;
uniform float write_lines = 36.0;
uniform float write_cols = 48.0;
// > = 0: Schreibtakt aus dieser Uhr statt aus TIME + time_offset (sky_projector_node.gd setzt sie jedes Bild, damit
// der Ton genau zum Schreiben passt).
uniform float write_clock = -1.0;
uniform vec3 write_color : source_color = vec3(1.0, 0.85, 0.95);
// > 0: näher als so viele Meter an der Kamera ausblenden – was hoch hängt, hängt zwangsläufig nah an der Kamera
uniform float near_fade = 0.0;


// Rasterweises Schreiben: x = sichtbar (0/1), y = Helligkeit an der Schreibstelle (Zelle hell, ihre Zeile als Hauch)
vec2 write_state(vec2 uv, float t) {
	if (write_period <= 0.0) {
		return vec2(1.0, 0.0);
	}
	float cycle = mod(write_clock >= 0.0 ? write_clock : t, write_period);
	float writing = 1.0 - step(write_time, cycle);
	float progress = clamp(cycle / write_time, 0.0, 0.99999);
	float line_f = progress * write_lines;
	float line = floor(line_f);
	float column = floor(fract(line_f) * write_cols);
	float row = floor(clamp(uv.y, 0.0, 0.9999) * write_lines);
	float cell = floor(clamp(uv.x, 0.0, 0.9999) * write_cols);
	float done = max(step(row, line - 0.5), step(abs(row - line), 0.5) * step(cell, column - 0.5));
	float shown = max(done, 1.0 - writing) * (1.0 - smoothstep(write_period - 0.4, write_period, cycle));
	float in_line = step(abs(row - line), 0.5);
	float head = in_line * (step(abs(cell - column), 0.5) + 0.12) * writing;
	return vec2(shown, head);
}

float near_factor(vec3 view_pos) {
	if (near_fade <= 0.0) {
		return 1.0;
	}
	return smoothstep(near_fade * 0.5, near_fade, length(view_pos));
}

void vertex() {
	if (turn_period > 0.0) {
		float k = (TIME + time_offset) / turn_period;
		float seconds_in_period = fract(k) * turn_period;
		float turn = smoothstep(turn_period - turn_duration, turn_period, seconds_in_period);
		float angle = (floor(k) + turn) * 1.5707963;
		mat2 rotation = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle)));
		VERTEX.xz = rotation * VERTEX.xz;
		NORMAL.xz = rotation * NORMAL.xz;
	}
	if (billboard) {
		// Volles Billboard (entspricht BILLBOARD_ENABLED von StandardMaterial3D)
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	float t = TIME + time_offset;
	float shape = holo_shape(UV, content, t);
	vec3 bg = holo_background(UV, color_a, color_b, t);
	// Ränder weich ausblenden, Motiv hell, Hintergrund nur als Hauch
	float edge = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x)
		* smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.9, UV.y);
	// Horizontaler Glitch-Versatz einzelner Zeilen
	float glitch_row = floor(UV.y * 24.0);
	float glitch = step(0.985, fract(t * 0.5 + hc_hash(vec2(glitch_row, floor(t * 8.0)))));
	// Dünner Leuchtrahmen, damit die Fläche als Bildschirm erkennbar bleibt
	float border_dist = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float border = 1.0 - smoothstep(0.012, 0.03, border_dist);
	// Motiv bewusst nicht zu hell: große helle Flächen verschwimmen sonst im Glow
	vec3 col;
	if (use_image) {
		vec2 image_uv = clamp(vec2(UV.x + glitch * 0.03, UV.y), 0.0, 1.0);
		vec3 picture = texture(image, image_uv).rgb;
		vec2 write = write_state(UV, t);
		col = (picture * image_brightness + bg * 0.04) * write.x * edge * holo_scan(UV, t) * (1.0 - glitch * 0.5);
		col += write_color * write.y * edge * 1.1;
	} else if (use_video) {
		int frame = int(floor((TIME + video_time_offset) * fps)) % frame_count;
		// Glitch-Zeilen verrutschen im Video seitlich
		vec2 video_uv = clamp(vec2(UV.x + glitch * 0.04, UV.y), 0.002, 0.998);
		vec2 cell = vec2(float(frame % columns), float(frame / columns));
		vec3 video = texture(atlas, (cell + video_uv) / vec2(float(columns), float(rows))).rgb;
		// Hauch der Holo-Farben darunter, damit die Fläche auch in dunklen Szenen als Projektion lesbar bleibt
		col = (video * video_brightness + bg * 0.06) * edge * holo_scan(UV, t) * (1.0 - glitch * 0.5);
	} else {
		col = bg * (0.14 + shape * 0.55) * edge * holo_scan(UV, t) * (1.0 - glitch * 0.8);
	}
	col += mix(color_a, vec3(1.0), 0.3) * border * 0.9;
	ALBEDO = col * intensity * near_factor(VERTEX);
}
