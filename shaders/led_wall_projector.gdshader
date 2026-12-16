// led_wall_projector.gdshader – rechnet das Bild einer LED-Wand klein für den Lichtprojektor (scripts/world/led_wall_light.gd).
// Läuft als texture_blit (Godot 4.8, DrawableTexture2D.blit_rect) auf der GPU: nichts wird zurückgelesen, die Bildquelle ist
// dieselbe Textur wie an der Wand.
//   Plakat (mode 0): dasselbe Bild, derselbe Ausschnitt wie ad_poster.gdshader ("cover").
//   Video  (mode 1): dasselbe Einzelbild wie video_screen.gdshader (gleiche Formel, gleiche Shader-Uhr TIME).
//   Holo   (mode 2): dieselbe Rechnung wie holo_billboard.gdshader, ohne Zeilen und Flackern.
// LAGE AUF DEM BODEN: Der Projektor legt Bild-oben auf die lokale +Y-Seite des Lichts; led_wall_light dreht diese Seite zur Wand.
// Darum hier die Spiegelung in v: Die Unterkante des Bildes liegt an der Wand, die Oberkante weit draußen, links bleibt links,
// also wie das Spiegelbild der Wand auf nassem Boden.
// MISCHEN: blend_mix, Deckkraft amount: 1 ersetzt den Inhalt (neue Wand), kleiner mischt über den alten (laufendes Video, weiche Schnitte). Das
// Licht multipliziert mit Alpha, Alpha bleibt hier aber 1: Quelle a + Ziel 1 * (1 - a).
// FARBE: Die Werte bleiben sRGB-kodiert (kein source_color): Das Licht liest den Atlas über seine sRGB-Sicht und dekodiert selbst.
shader_type texture_blit;
render_mode blend_mix;

#include "res://shaders/holo_content.gdshaderinc"

uniform sampler2D source_texture0 : hint_blit_source0, filter_linear_mipmap, repeat_disable;
uniform int mode = 0;
uniform vec4 dest = vec4(0.0, 0.0, 1.0, 1.0);   // Zielrechteck im Projektor (0..1), für Plakatreihen nebeneinander
uniform vec4 crop = vec4(0.0, 0.0, 1.0, 1.0);   // Plakat: sichtbarer Bildausschnitt
uniform int frame_count = 1;                    // Video: wie video_screen.gdshader
uniform int columns = 1;
uniform int rows = 1;
uniform float fps = 8.0;
uniform float time_offset = 0.0;                // Video und Holo: Startpunkt der Tafel
uniform vec3 color_a = vec3(1.0);               // Holo
uniform vec3 color_b = vec3(1.0);
uniform int content = 0;
uniform float saturation = 2.4;                 // Das Licht ist auf dunklem Asphalt schwach: Farbe vor Helligkeit
uniform float lift = 0.75;                      // hebt dunkle Bildteile (Videos sind meist dunkel), sonst bleibt nur ein Punkt übrig
uniform float knee = 1.2;                       // staucht helle Plakate: Sonst läuft der Fleck auf hellem Pflaster nach AgX in Pfirsich-Weiß aus
uniform float white_cut = 0.35;                 // nimmt nur den neutralen Anteil zurück: Satte Farben bleiben, ein weißes Bild hebt Zebrastreifen nicht über die Glow-Schwelle
uniform float amount = 1.0;                     // Deckkraft dieses Blits über dem alten Inhalt, siehe oben
uniform float peak = 0.52;                      // Deckel für den stärksten Kanal, Farbton bleibt: Das Bloom hängt am hellsten Kanal, reine Farben brachten Haltelinien und Zebrastreifen zum Glühen. Grün etwas enger (Zebrastreifen sind grünlich), Blau etwas weiter (wirkt schwach)
uniform float blur = 0.09;                      // Unschärfe im Bild (Anteil der Bildbreite): weicher Schein, kein Muster auf dem Pflaster

vec3 source_at(vec2 uv, vec2 cell) {
	vec2 p = clamp(uv, vec2(0.002), vec2(0.998));
	if (mode == 1) {
		return texture(source_texture0, (cell + p) / vec2(float(columns), float(rows))).rgb;
	}
	return texture(source_texture0, crop.xy + p * crop.zw).rgb;
}

void blit() {
	vec2 g = dest.xy + UV * dest.zw;            // Lage im ganzen Projektor (für den Rand)
	vec2 uv = vec2(UV.x, 1.0 - UV.y);           // Spiegelbild, siehe oben
	vec3 col;
	if (mode == 2) {
		float t = TIME + time_offset;
		vec3 bg = holo_background(uv, color_a, color_b, t);
		float shape = holo_shape(uv, content, t);
		if (content == 0) {
			col = mix(bg, bg * 0.12, shape * 0.9);
		} else {
			col = mix(bg * 0.3, mix(vec3(1.0), bg, 0.35) * 1.3, shape);
		}
	} else {
		vec2 cell = vec2(0.0);
		if (mode == 1) {
			int frame = int(floor((TIME + time_offset) * fps)) % frame_count;
			cell = vec2(float(frame % columns), float(frame / columns));
		}
		col = source_at(uv, cell);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7853982;
			vec2 d = vec2(cos(a), sin(a)) * blur;
			col += source_at(uv + d, cell) + source_at(uv + d * 0.5, cell);
		}
		col /= 17.0;
	}
	col = pow(max(col, vec3(0.0)), vec3(lift));
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = clamp(mix(vec3(luma), col, saturation), vec3(0.0), vec3(1.0));
	// Stauchung nach Wirkung, nicht nach Leuchtdichte: Sattes Rot wiegt hier so viel wie Grün, sonst bringt es gelbe Fahrbahnstriche und Taxis zum Blühen
	col /= 1.0 + knee * dot(col, vec3(0.45, 0.5, 0.05));
	col -= white_cut * min(col.r, min(col.g, col.b));
	col *= min(1.0, peak / max(max(col.r, max(col.g * 1.1, col.b * 0.87)), 0.001));
	// Rand rund statt rechteckig: Der Fleck liest sich als Schein, nicht als heruntergeklapptes Plakat
	float soft = smoothstep(1.02, 0.4, length((g - vec2(0.5)) * 2.0));
	COLOR0 = vec4(col * soft, amount);
}
