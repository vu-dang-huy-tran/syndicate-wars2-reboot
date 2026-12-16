// interior_screen.gdshader – BILDSCHIRME IM INNENRAUM: Monitore, Preisschilder, Monitorwände, Anzeigetafeln.
//
// Vorher trug jeder davon eine glatte Leuchtfläche in einer Farbe: ein totes Rechteck. Draußen laufen auf den
// Reklametafeln schon Videos (video_screen.gdshader), das ist hier aber zu teuer und zu grob – ein Monitor auf
// einem Schreibtisch ist aus der Spielkamera 8 bis 20 Bildpunkte hoch. Was auf dieser Größe ÜBERHAUPT
// ankommt, sind drei Dinge, und genau die macht dieser Shader:
//   1. ZEILEN. Waagerechte Streifen, fest im Objektmaß – sie lesen sich als Anzeige, nicht als Lampe.
//   2. INHALT. Ein paar Blöcke je Art (Balken, Kurve, Textzeilen, Vollbild), die langsam wandern.
//   3. UNRUHE. Ein durchlaufender Auffrischbalken und ein seltenes Flackern.
//
// EIGENLEUCHTEN UND GLOW: Die Bloom-Schwelle liegt bei 1,6 (Config.GLOW_HDR_THRESHOLD). Ein Monitor soll
// leuchten, aber nicht ausblühen, sonst wird er in der 40-Farben-Palette ein weißer Fleck. Deshalb liegt der
// Grundwert bei glow (Vorgabe 1,0) und nur die hellsten Blöcke kommen kurz darüber.
//
// KEIN ZUFALL JE BILD: Alles hängt an TIME und an time_offset, damit nicht alle Schirme eines Raumes im
// Gleichtakt blinken. time_offset kommt aus der Position des Möbels.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 screen_color : source_color = vec3(0.35, 0.85, 1.0);   // Grundton der Anzeige
uniform vec3 accent_color : source_color = vec3(1.0, 0.75, 0.25);   // Hervorhebung (Balkenspitzen, Marken)
uniform float glow = 1.0;              // Eigenleuchten der Grundfläche
uniform int content = 0;               // 0 Balken, 1 Kurve, 2 Textzeilen, 3 Vollbild
uniform float line_count = 26.0;       // Zeilen über die Höhe
uniform float speed = 1.0;
uniform float flicker = 0.35;          // 0 = ruhig; Stärke des seltenen Aussetzers
uniform float time_offset = 0.0;

float sc_hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.31, 289.77))) * 43758.5453);
}

void fragment() {
	float t = TIME * speed + time_offset;
	vec2 uv = UV;
	float lit = 0.35;      // Grundhelligkeit der Fläche, bevor Inhalt dazukommt
	float hot = 0.0;       // Anteil der Hervorhebungsfarbe

	if (content == 0) {
		// BALKEN: acht Spalten, jede mit eigener Höhe, die langsam atmet. Die Spitze bekommt die
		// Hervorhebungsfarbe – aus 12 Bildpunkten liest sich das als Diagramm.
		float col = floor(uv.x * 8.0);
		float h = 0.25 + 0.65 * sc_hash(vec2(col, floor(t * 0.5)));
		float prev = 0.25 + 0.65 * sc_hash(vec2(col, floor(t * 0.5) - 1.0));
		h = mix(prev, h, smoothstep(0.0, 0.35, fract(t * 0.5)));
		lit += step(uv.y, h) * 0.75;
		hot = step(abs(uv.y - h), 0.05) * step(uv.y, h + 0.05);
	} else if (content == 1) {
		// KURVE: eine wandernde Welle mit Nachleuchten darunter.
		float y = 0.5 + 0.28 * sin(uv.x * 9.0 + t * 2.2) * sin(uv.x * 3.1 - t * 0.7);
		float d = abs(uv.y - y);
		lit += (1.0 - smoothstep(0.0, 0.06, d)) * 0.9 + step(uv.y, y) * 0.12;
		hot = 1.0 - smoothstep(0.0, 0.03, d);
	} else if (content == 2) {
		// TEXTZEILEN: Blöcke unterschiedlicher Länge, die alle paar Sekunden weiterrücken (eine Liste, die
		// nachläuft). Das linke Feld bleibt leer – so liest es sich als Rand, nicht als Muster.
		float row = floor(uv.y * 9.0);
		float page = floor(t * 0.25);
		float len = 0.2 + 0.7 * sc_hash(vec2(row, page));
		lit += step(0.08, uv.x) * step(uv.x, 0.08 + len) * 0.8;
		hot = step(row, 0.5) * step(0.08, uv.x) * step(uv.x, 0.08 + len);
	} else {
		// VOLLBILD: eine große Fläche mit wandernden Blöcken – Monitorwände, Werbetafeln im Laden.
		vec2 cell = floor(uv * vec2(5.0, 4.0));
		float v = sc_hash(cell + floor(t * 0.4));
		lit += 0.2 + 0.7 * v;
		hot = step(0.85, v);
	}

	// 1. ZEILEN: feine waagerechte Streifen über alles
	float lines = 0.82 + 0.18 * step(0.45, fract(uv.y * line_count));
	// 2. AUFFRISCHBALKEN: ein heller Streifen, der von unten nach oben durchläuft
	float roll = fract(uv.y - t * 0.22);
	lines *= 1.0 + 0.35 * smoothstep(0.92, 1.0, roll);
	// 3. FLACKERN: die meiste Zeit 1,0, alle paar Sekunden ein kurzer Einbruch
	float beat = floor(t * 3.0);
	float dip = step(0.94, sc_hash(vec2(beat, 7.3)));
	float shake = 1.0 - flicker * dip * (0.5 + 0.5 * sin(t * 90.0));

	vec3 tone = mix(screen_color, accent_color, clamp(hot, 0.0, 1.0));
	vec3 col = tone * clamp(lit, 0.0, 1.6) * lines * shake;
	ALBEDO = col * 0.35;   // die Fläche selbst bleibt dunkel, das Bild macht das Eigenleuchten
	EMISSION = col * glow;
	ROUGHNESS = 0.45;
	METALLIC = 0.0;
}
