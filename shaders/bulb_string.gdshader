// bulb_string.gdshader – Lichterketten und Neonröhren des UNGUIDED-VERSTECKS (scripts/world/landmarks/hideout.gd).
// Ersetzt das additive StandardMaterial der drei Sammel-Meshes HideoutBulbs, HideoutNeon und HideoutTowerNeon
// (Farbe je Ecke, EIN Material für alle drei) und verhält sich nach außen genauso: unshaded, additiv, kein
// Tiefenschreiben (depth_draw_opaque + blend_add), Nebel an, kein ALPHA – so blendet building_interiors die
// Neonteile mit dem Kern über GeometryInstance3D.transparency aus, und der Umriss-Shader zeichnet keine schwarze
// Linie um Röhren und Birnen (Additives wird nach ihm gezeichnet).
// WAS DER SPIELER SIEHT: Vorher brannten alle ~150 Birnen der Ketten gleich hell und gleich stur. Jetzt zwinkert
// jede Birne für sich (eigene Frequenz und Phase, zwei überlagerte Wellen), etwa jede 17. hat Wackelkontakt und
// flackert hart, die Röhren brummen kaum merklich. Das macht den Hof lebendig – ohne ein einziges Licht und ohne
// eine Zeile GDScript je Bild, alles über TIME.
// SEED JE BIRNE: hideout.gd legt ihn in COLOR.a ab (0,05..0,65; _string_lights, deterministisch aus der Position,
// KEIN Würfelzug). Alles andere im Glow-Mesh hat a = 1 und läuft als Röhre. Ein Seed aus der Weltposition ginge
// nicht: eine 26-cm-Birne überspannt in jedem Raster mehrere Zellen und würde in verschieden blinkende
// Teilflächen zerfallen. Die Vertexfarben liegen als RGBA8 im ArrayMesh – 1/255 reicht für ~150 Seeds.
// FARBE: COLOR ist der rohe sRGB-Eckwert (vertex_color_is_srgb) und wird exakt wie im StandardMaterial
// linearisiert; brightness 1,82 ist die alte albedo_color 1,3 nach derselben sRGB->linear-Wandlung
// ((1,3 + 0,055) / 1,055)^2,4 – die Kette ist im Mittel etwa so hell wie zuvor. Spitze 1,1 x 1,82 = 2,0: über der
// Glow-Schwelle 1,6 (wie bisher, konstant), aber unter ~2,5, ab der AgX nach Weiß ausbrennt – die Birnen bleiben
// farbige Punkte. Kein Fresnel-„Halo": Soup-Normalen sind je Fläche konstant, der würde nur Schrägflächen aufhellen;
// die Rundung liefert der Glow-Nachbearbeitung.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_back;

uniform float brightness = 1.82;   // = ((1.3 + 0.055) / 1.055)^2.4, siehe oben
uniform float twinkle = 1.0;       // 0 = alle Birnen stur an (wie früher), 1 = volles Zwinkern
uniform float hum = 0.03;          // Brummen der Röhren (Amplitude; 0 = ganz ruhig)

varying vec3 lin_color;
varying float seed;

float bulb_hash(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

void vertex() {
	// vertex_color_is_srgb: dieselbe Umrechnung, die BaseMaterial3D in den Vertex-Shader schreibt
	vec3 c = COLOR.rgb;
	lin_color = mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	seed = COLOR.a;
}

void fragment() {
	float b = 1.0;
	if (seed < 0.75) {
		// Birne: eigene Frequenz (1,5–3,5 rad/s) und Phase; zwei Wellen -> unregelmäßiges Zwinkern zwischen 0,4 und 1,1
		float h = clamp((seed - 0.05) / 0.6, 0.0, 1.0);
		float w = 1.5 + 2.0 * h;
		float wave = 0.25 * sin(TIME * w + h * 6.283) + 0.10 * sin(TIME * w * 2.3 + h * 19.0);
		b = mix(1.0, 0.75 + wave, twinkle);
		// Wackelkontakt (h < 0,06): neun Mal je Sekunde neu gewürfelt, 45 % der Zeit aus
		if (h < 0.06) {
			b *= mix(1.0, step(0.45, bulb_hash(floor(TIME * 9.0) + h * 13.0)), twinkle);
		}
	} else {
		// Röhre: leises Brummen mit EINER Phase je Mesh (MODEL_MATRIX[3]) – ein Ortsterm würde die Röhre
		// in 25-cm-Segmente mit verschiedener Helligkeit zerlegen
		float m = dot(MODEL_MATRIX[3].xyz, vec3(0.31, 0.17, 0.23));
		b = 1.0 - hum * bulb_hash(floor(TIME * 12.0) + m);
	}
	ALBEDO = lin_color * brightness * b;
}
