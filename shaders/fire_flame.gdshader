// fire_flame.gdshader – Flamme: eine zur Kamera gedrehte Fläche, auf der aufsteigendes Rauschen züngelnde
// Flammen formt. Die Fläche wird zur Kamera gezogen, damit die Wand hinter einem Fassadenbrand die Flamme
// nicht abschneidet. Verwendet von fx.gd (fire, burning): Instanz-Parameter seed und strength (0 = aus,
// 1 = volle Höhe), Fuß der Fläche am Ursprung (QuadMesh mit center_offset y = 0.5).
//
// UMBAU 1 (2026-09-23): Vorher formte EIN Feld eine einzelne, fast glatte Zunge – aus der Spielkamera ein
// gelb-weißes Dreieck, und drei davon nebeneinander sahen aus wie aufgestellte Pappe. Seitdem wachsen
// mehrere Zungen aus einem gemeinsamen Fuß, jede mit eigener Höhe, eigenem Schlängeln und Einschnürungen,
// und die Hitze wird an der ÖRTLICHEN Breite der Zunge gemessen statt an einem festen Nenner.
//
// UMBAU 2 (2026-09-23, "wirkt noch comicartig"): Drei Dinge machten den Zeichentrick-Eindruck, und keines
// davon war die Form:
//   1. VIER HARTE FARBSTUFEN. Ein if-else über heat setzte genau vier Flächen nebeneinander – das ist eine
//      Comiczeichnung, egal wie gut der Umriss ist. Jetzt läuft ein stetiger Verlauf über sieben Stützstellen
//      vom fast schwarzen Rußsaum bis zum weißgelben Kern. POSTERISIERT WIRD OHNEHIN: Die 40-Farben-Palette
//      und das Bayer-Dithering (pixel_palette.gdshader) machen daraus am Ende wieder Stufen – aber gestreute,
//      und genau dieser Unterschied trennt "gerastertes Foto" von "ausgemalt".
//   2. UNDURCHSICHTIGER RAND. ALPHA sprang von 0,82 auf 1,0. Eine Flamme hat aber keinen Rand: Sie wird nach
//      außen dünner, und was dahinter liegt, scheint durch. Jetzt fällt die Deckkraft mit der Hitze ab, und
//      zwei überlagerte Zungen mischen sich, statt sich gegenseitig auszustanzen.
//   3. ZU GLATTES RAUSCHEN. Echtes Feuer ist turbulent: gerissene Fäden, keine weichen Wellen. Dafür sorgen
//      jetzt eine DOMAIN-VERZERRUNG (die Abtastkoordinate wird selbst mit Rauschen verschoben) und eine
//      GEKANTETE Lage (abs(noise - 0.5), die typischen scharfen Grate).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float brightness = 1.1;     // >1 leuchtet leicht nach (Glow), zu hoch wird alles weiß
uniform float speed = 1.0;
uniform float depth_pull = 0.8;     // Anteil der Flammenhöhe, um den die Fläche zur Kamera rückt
uniform int tongues = 4;            // Zungen je Fläche
uniform float soot = 0.6;           // wie stark der Kopf der Flamme verrußt
uniform float turbulence = 1.0;     // Stärke der Domain-Verzerrung (0 = glatt wie früher)
instance uniform float seed = 0.0;
instance uniform float strength = 1.0;

varying float v_seed;
varying float v_strength;

float flame_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float flame_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(flame_hash(i), flame_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(flame_hash(i + vec2(0.0, 1.0)), flame_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float flame_fbm(vec2 p) {
	return flame_noise(p) * 0.6 + flame_noise(p * 2.1 + 3.7) * 0.3 + flame_noise(p * 4.3 + 9.1) * 0.1;
}

// Gekantetes Rauschen: abs(n - 0.5) legt scharfe Grate hinein – die gerissenen Fäden einer Flamme.
float flame_ridge(vec2 p) {
	return 1.0 - abs(flame_noise(p) - 0.5) * 2.0;
}

// FARBVERLAUF einer rußleuchtenden Flamme, sieben Stützstellen. Unten außen fast schwarz (kalter Ruß),
// dann Dunkelrot, Orangerot, Orange, Bernstein, Strohgelb, und ganz innen ein Weißgelb – aber erst ab 0,9,
// damit der Kern eine Ader bleibt und keine Fläche.
vec3 fire_ramp(float h) {
	vec3 c = mix(vec3(0.05, 0.006, 0.002), vec3(0.42, 0.035, 0.010), smoothstep(0.00, 0.17, h));
	c = mix(c, vec3(0.88, 0.150, 0.018), smoothstep(0.15, 0.37, h));
	c = mix(c, vec3(1.00, 0.360, 0.045), smoothstep(0.35, 0.57, h));
	c = mix(c, vec3(1.00, 0.590, 0.130), smoothstep(0.55, 0.77, h));
	c = mix(c, vec3(1.00, 0.820, 0.400), smoothstep(0.78, 0.94, h));
	c = mix(c, vec3(1.00, 0.950, 0.780), smoothstep(0.945, 1.00, h));
	return c;
}

void vertex() {
	// Zur Kamera gedreht (Bildschirm-oben = Flammen-oben), Größe aus der Skalierung
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(width, 0.0, 0.0, 0.0), vec4(0.0, height, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view_pos.xyz += normalize(-view_pos.xyz) * height * depth_pull;
	POSITION = PROJECTION_MATRIX * view_pos;
	v_seed = seed;
	v_strength = strength;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);  // y: 0 = Fuß, 1 = Spitze
	float t = TIME * speed * 1.6 + v_seed * 13.1;
	float s = clamp(v_strength, 0.0, 1.0);

	// DOMAIN-VERZERRUNG: Die Abtaststelle wird selbst mit Rauschen verschoben, nach oben hin stärker. Das
	// ist der billigste Weg zu turbulenten statt welligen Formen – gerade Fäden gibt es im Feuer nicht.
	float wx = flame_fbm(vec2(uv.x * 2.4 + v_seed * 5.0, uv.y * 1.6 - t * 1.25)) - 0.5;
	float wy = flame_fbm(vec2(uv.x * 3.1 - v_seed * 2.0, uv.y * 2.3 - t * 1.05)) - 0.5;
	vec2 wp = uv + vec2(wx, wy * 0.5) * 0.16 * turbulence * (0.25 + uv.y);

	// Aufsteigendes Rauschen: grob für die Form, gekantet für die gerissenen Fäden, fein für den Rand.
	float n = flame_fbm(vec2(wp.x * 3.4 + v_seed * 7.0, wp.y * 2.2 - t * 1.9));
	float ridge = flame_ridge(vec2(wp.x * 5.2 + v_seed * 2.5, wp.y * 3.4 - t * 2.6));
	float detail = flame_fbm(vec2(wp.x * 8.5 - v_seed * 3.0, wp.y * 6.5 - t * 3.4));
	n = mix(n, n * 0.55 + ridge * 0.45, 0.6 * turbulence);

	// ZUNGEN. Jede hat ihren eigenen Fuß, ihre eigene Höhe und ihr eigenes Schlängeln; body ist das Maximum
	// über alle – so überlagern sie sich, statt sich gegenseitig auszulöschen.
	float body = -1.0;
	float top_h = 0.0;      // Höhe innerhalb der HÖCHSTEN Zunge an dieser Stelle (für Farbe und Ruß)
	float top_w = 0.1;      // halbe Breite EBEN DIESER Zunge – daran wird die Hitze gemessen
	for (int i = 0; i < 8; i++) {
		if (i >= tongues) {
			break;
		}
		float ph = v_seed * 3.7 + float(i) * 2.39;
		float base_x = 0.5 + (flame_noise(vec2(ph, 0.31)) - 0.5) * 0.55;
		// Die Zunge ATMET: Ihre Reichweite schwankt mit der Zeit, sonst steht das Feuer wie gemalt.
		float reach = (0.5 + flame_noise(vec2(ph, 1.73)) * 0.5)
			* (0.78 + 0.34 * flame_noise(vec2(t * 0.7 + ph, 2.41)));
		float h = wp.y / max(s * reach, 0.05);
		float sway = (flame_noise(vec2(t * 0.85 + ph, ph)) - 0.5) * 0.6 * h * h;
		// Einschnürungen: eine Welle entlang der Zunge, damit sie nicht wie ein Kegel zuläuft
		float pinch = 0.7 + 0.3 * sin(wp.y * 12.0 - t * 4.6 + ph * 3.0);
		float w = 0.21 * pow(max(0.0, 1.0 - h), 0.46) * pinch;
		float d = abs(wp.x - base_x - sway);
		float b = w - d + (n - 0.5) * 0.28 * (0.25 + h) + (detail - 0.5) * 0.11;
		b -= smoothstep(0.38, 1.0, h) * (1.0 - n) * 0.32;    // oben reißen die Zungen ab
		if (b > body) {
			body = b;
			top_h = h;
			top_w = max(w, 0.02);
		}
	}
	// Gemeinsamer, runder Fuß – ohne ihn schweben die Zungen einzeln über dem Boden.
	body = min(body, uv.y * 2.6 + 0.03 - abs(uv.x - 0.5) * 0.55);
	if (body <= -0.02) {
		discard;
	}

	// Hitze an der örtlichen Breite dieser Zunge gemessen (fester Nenner war der Pappkarton-Fehler).
	// Der Faktor 0,75 (nicht 1,0) hält den weißgelben Kern schmal: Mit 0,9 erreichte heat in der Mitte jeder
	// Zunge die Eins, und die halbe Flamme war wieder eine helle Fläche.
	float heat = clamp(body / top_w * 0.75 + (1.0 - top_h) * 0.2 + (detail - 0.5) * 0.24, 0.0, 1.0);
	vec3 col = fire_ramp(heat);
	// RUSS: Nach oben wird die Flamme nicht heller, sondern dunkler – dort geht sie in den Rauch über.
	float smoky = smoothstep(0.5, 1.05, top_h) * soot * (0.55 + 0.45 * (1.0 - n));
	col = mix(col, vec3(0.13, 0.065, 0.05), smoky);
	float flicker = 0.92 + 0.08 * sin(TIME * 23.0 + v_seed * 5.0);
	ALBEDO = col * brightness * flicker;
	// WEICHER RAND: Deckkraft steigt mit der Hitze. Der Saum ist fast durchsichtig, der Kern deckt ganz –
	// dadurch mischen sich überlagerte Zungen, statt sich auszustanzen.
	ALPHA = clamp(smoothstep(-0.02, 0.05, body) * (0.34 + 0.66 * heat) * (1.0 - smoky * 0.45), 0.0, 1.0);
}
