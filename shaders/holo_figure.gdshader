// holo_figure.gdshader – FREIGESTELLTE FIGUR als Hologramm (ad_posters.gd HOLO_FIGURES,
// material_library.holo_figure). Vorlage ist ein Bild mit WEISSEM Hintergrund: Der Hintergrund wird im
// Shader weggeschnitten, die Figur bleibt stehen und leuchtet wie die übrigen Hologramme der Stadt
// (additiv, Scanlines, Flackern) – die Werbefigur vor den Clubs im Vergnügungsviertel.
//
// WEISS-KEY, warum so: Ein reiner Helligkeits-Schwellwert frisst die hellen Hautstellen und die weißen
// Blüten der Figur. Weiß ist aber nicht nur HELL, sondern auch FARBLOS. Der Key verlangt deshalb beides:
// Luminanz über key_lum UND Sättigung unter key_sat. Haut liegt bei Sättigung 0,15–0,35 und bleibt damit
// stehen, der Hintergrund liegt bei 0,00–0,02. Beide Kanten sind weich (smoothstep), damit der Rand der
// Figur nicht ausfranst – bei additivem Mischen sieht ein harter Key aus wie ausgeschnittenes Papier.
//
// FARBE: tint_strength mischt die Figur in Richtung tint (Neon des Viertels), 0 lässt sie im Original.
// Ein Hologramm in dieser Stadt ist selten farbecht – aber ganz ohne Originalfarbe geht das Kimono-Muster
// verloren, deshalb ist der Standard eine Mischung.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D figure : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0, 0.25, 0.55);
uniform float tint_strength = 0.45;
uniform float intensity = 1.6;
uniform float key_lum = 0.82;        // ab dieser Helligkeit kommt der Hintergrund in Frage
uniform float key_lum_soft = 0.10;   // weicher Übergang darüber
uniform float key_sat = 0.14;        // bis zu dieser Sättigung gilt es als farblos = Hintergrund
uniform float key_sat_soft = 0.10;
uniform float scan_strength = 0.35;
uniform float sweep_speed = 0.35;    // wandernder heller Streifen (Projektor-Zeile)
uniform float time_offset = 0.0;
uniform bool billboard = true;       // Fläche dreht sich zur Kamera (wie holo_projection.gdshader)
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

varying float local_y;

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
	local_y = VERTEX.y;
	if (billboard) {
		// Ausrichtung der Kamera übernehmen, Größe der Welt behalten (wie holo_projection.gdshader)
		mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
		mv[0] = vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0);
		mv[1] = vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0);
		mv[2] = vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0);
		MODELVIEW_MATRIX = mv;
	}
}

void fragment() {
	vec4 src = texture(figure, UV);
	vec3 col = src.rgb;
	float mx = max(col.r, max(col.g, col.b));
	float mn = min(col.r, min(col.g, col.b));
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float sat = (mx - mn) / max(mx, 0.0001);
	// Hintergrund = hell UND farblos. Beide Bedingungen weich, dann multiplizieren.
	float bright = smoothstep(key_lum, key_lum + key_lum_soft, lum);
	float flat_color = 1.0 - smoothstep(key_sat, key_sat + key_sat_soft, sat);
	float alpha = (1.0 - bright * flat_color) * src.a;

	float t = TIME + time_offset;
	float scan = 1.0 - scan_strength * step(0.5, fract(local_y * 2.6 - t * 1.4));
	float sweep = 1.0 + 0.5 * smoothstep(0.92, 1.0, fract(local_y * 0.35 - t * sweep_speed));
	float flicker = 0.92 + 0.08 * sin(t * 23.0) * sin(t * 7.0);

	vec3 shown = mix(col, tint * (0.35 + 0.65 * lum), clamp(tint_strength, 0.0, 1.0));
	vec2 write = write_state(UV, t);
	// Additiv: ALPHA steuert nichts mehr, die Durchsichtigkeit steckt in der Helligkeit. Die Schreibzeile leuchtet
	// über der Figur voll, daneben nur als Hauch (der Projektorstrahl streicht über die ganze Breite).
	vec3 lit = shown * alpha * write.x * scan * sweep * flicker * intensity;
	lit += write_color * write.y * (0.2 + 0.8 * alpha) * intensity * 1.1;
	ALBEDO = lit * near_factor(VERTEX);
}
