// menu_office_screen.gdshader – Lebende Bildschirme im Menübüro (scripts/ui/holo/office_backdrop.gd). Ersetzt je
// Bildschirm das unbeleuchtete Bildmaterial der .glb (eigene Kopie, nichts Geteiltes wird verändert) und zeigt
// dieselbe Textur, nur bewegt:
//   mode 0 – TERMINAL: der Textblock zwischen Kopf- und Eingabezeile rollt zeilenweise ruckend nach oben (Raster
//            43 px auf 1032, 17 Zeilen – der Block wiederholt sich nahtlos), der Cursor blinkt;
//   mode 1 – MONITORBAND: jeder der sieben Rückbildschirme flackert leicht für sich (phase), ein Auffrischbalken
//            läuft durch, ab und zu verrutscht ein Streifen waagrecht (Bildstörung) – innerhalb von region, damit kein
//            Nachbarbereich der Textur hereinschaut.
// Beide: Abtastzeilen und eine leichte Überhöhung (boost), damit helle Schrift/Symbole im Glühen etwas ausblühen.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D screen : source_color, filter_linear_mipmap, repeat_enable;
uniform int mode = 0;
uniform float boost = 1.25;
uniform float phase = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Terminal: Rollbereich (v) und Zeilenhöhe, Cursor-Rechteck (u0, v0, u1, v1)
uniform float scroll_top = 0.1095;
uniform float scroll_bottom = 0.8178;
uniform float line_h = 0.041667;
uniform float scroll_rate = 1.4;   // Zeilen je Sekunde
uniform vec4 cursor = vec4(0.222, 0.862, 0.240, 0.898);
// Monitorband: UV-Bereich dieses Bildschirms (u0, v0, u1, v1)
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME + phase;
	float gain = 1.0;
	if (mode == 0) {
		if (uv.y > scroll_top && uv.y < scroll_bottom) {
			float span = scroll_bottom - scroll_top;
			float off = floor(t * scroll_rate) * line_h;
			uv.y = scroll_top + mod(uv.y - scroll_top + off, span);
		}
		if (uv.x > cursor.x && uv.x < cursor.z && uv.y > cursor.y && uv.y < cursor.w && fract(t * 1.1) > 0.5) {
			gain = 0.12;
		}
		// Auffrischbalken von oben nach unten (alle 3,7 s)
		float band = fract(t / 3.7);
		gain *= 1.0 + 0.35 * exp(-pow((UV.y - band) * 18.0, 2.0));
	} else {
		vec2 size = region.zw - region.xy;
		vec2 rel = (uv - region.xy) / max(size, vec2(0.0001));
		// Bildstörung: alle paar Sekunden für 0,12 s ein verrutschter Streifen
		float slot = floor(t / 2.9);
		float glitch = step(0.62, hash(slot + phase * 7.0)) * step(fract(t / 2.9), 0.04);
		float stripe = step(abs(rel.y - hash(slot * 3.1 + phase)), 0.12);
		rel.x += glitch * stripe * (hash(slot + 5.0) - 0.5) * 0.18;
		rel = clamp(rel, vec2(0.002), vec2(0.998));
		uv = region.xy + rel * size;
		float band = fract(t / 2.3);
		gain *= 1.0 + 0.4 * exp(-pow((rel.y - band) * 9.0, 2.0));
		gain *= 0.88 + 0.12 * sin(t * 2.1) * sin(t * 0.7 + phase);
		gain *= 1.0 + glitch * 0.5;
	}
	float flick = 0.96 + 0.04 * sin(t * 47.0 + phase * 3.0);
	float lines = 0.9 + 0.1 * sin(FRAGCOORD.y * 2.2);
	vec3 col = texture(screen, uv).rgb * tint.rgb;
	ALBEDO = col * boost * gain * flick * lines;
}
