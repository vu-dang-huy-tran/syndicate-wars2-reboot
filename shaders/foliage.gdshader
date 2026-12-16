// foliage.gdshader – LAUB: Baumkronen, Büsche, Topfpflanzen.
//
// Bis hierher war jede Pflanze der Stadt eine glatte, einfarbige Kugel – aus der Spielkamera ein grüner
// Ball. Dieser Shader macht daraus Laub, ohne ein einziges zusätzliches Dreieck:
//   1. SILHOUETTE. Ein 3D-Rauschen in Objektkoordinaten schneidet Büschel aus der Kugel (Alpha-Scissor).
//      Weil die Löcher bis an den Rand reichen, franst der Umriss aus – der Ball wird eine Krone.
//   2. SCHATTIERUNG. Aus dem Gefälle desselben Rauschens entsteht eine Störung der Normalen: Jedes Büschel
//      bekommt seine eigene Licht- und Schattenseite, statt dass die ganze Kugel gleichmäßig abrundet.
//   3. FARBE. Unten dunkel, oben hell (Laub beschattet sich selbst), dazu ein Ton je Büschel.
//   4. WIND. Derselbe Ausschlag wie wind_sway.gdshader, damit Kronen weiter schwingen (sway > 0).
//
// JE PFLANZE EIN ANDERES MUSTER, ohne zweites Material: Der Ursprung der Modellmatrix geht als Versatz ins
// Rauschen ein. Das gilt auch für MultiMesh-Instanzen (Hofkronen) – dort steckt die Instanz in MODEL_MATRIX.
//
// Kosten: rund zehn Rauschabfragen je Bildpunkt, nur auf Laubflächen. cull_disabled, damit man durch die
// Löcher die Innenseite der Krone sieht statt Hintergrund – sonst sähe eine Krone aus wie ein Sieb.
shader_type spatial;
render_mode specular_toon, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.09, 0.30, 0.17);      // Schattenseite / Unterseite
uniform vec3 albedo_top : source_color = vec3(0.22, 0.52, 0.26);  // Sonnenseite / Oberseite
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;
uniform float glow = 0.0;              // Eigenleuchten (Park: ein Hauch, damit Laub nachts nicht absäuft)
// BÜSCHELGRÖSSE. Zu fein sieht nicht nach Laub aus, sondern nach Moos oder Tarnfleck: Bei 6 Büscheln je
// Meter hat eine 1,3-m-Krone 16 davon, und aus 14 m Kameraabstand ist jedes zwei Bildpunkte groß. 2,6 gibt
// drei bis vier große Blattmassen über die Krone – das liest das Auge als Laub.
uniform float clump_scale = 2.6;
uniform float cut : hint_range(0.0, 0.9) = 0.44;  // wie viel weggeschnitten wird (0 = geschlossene Kugel)
// ZUSÄTZLICHER BISS AM UMRISS. Innen soll die Krone dicht bleiben, ausfransen soll sie AUSSEN. Dort steht
// die Fläche schräg zur Kamera, also erhöht dieser Wert die Schwelle mit dem Streifwinkel: Die Silhouette
// wird ausgefressen, ohne dass die Krone innen löchrig wird.
uniform float edge_bite : hint_range(0.0, 0.5) = 0.20;
uniform float bumpiness : hint_range(0.0, 3.0) = 1.2;
// FORM. Eine Kugel ist keine Pflanze: Diese vier Werte verformen dasselbe Kugelmesh im Vertex-Shader zu
// Tropfen, Eiform, schlanken Säulen und knubbeligen Büschen – je Pflanze anders, weil der Ursprung der
// Modellmatrix die Würfe liefert (bei MultiMesh also je Instanz). Kein zweites Mesh, kein Draw Call mehr.
uniform float taper : hint_range(0.0, 1.0) = 0.38;      // oben schmaler: aus der Kugel wird ein Tropfen
uniform float lobes : hint_range(0.0, 0.8) = 0.26;      // Ausbuchtungen statt glatter Rundung
uniform float lean : hint_range(0.0, 0.5) = 0.12;       // Neigung der Krone (Anteil ihrer Höhe)
uniform float shape_variation : hint_range(0.0, 1.0) = 0.42;  // wie stark sich zwei Pflanzen unterscheiden
uniform float pivot_y = 0.0;           // Höhe, ab der die Krone im Wind schwingt
uniform float sway = 0.0;              // 0 = steht still (Zimmerpflanze)
uniform float wind_speed = 1.1;
uniform float wind_strength = 1.0;

varying vec3 v_local;
varying vec3 v_seed;

float fo_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float fo_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(fo_hash(i + vec3(0.0, 0.0, 0.0)), fo_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(fo_hash(i + vec3(0.0, 1.0, 0.0)), fo_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(fo_hash(i + vec3(0.0, 0.0, 1.0)), fo_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(fo_hash(i + vec3(0.0, 1.0, 1.0)), fo_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

// Zwei Lagen: große Blattmassen und feinere Gruppen darauf. Der Kontrast wird gespreizt, damit aus dem
// weichen Rauschen klar getrennte Büschel werden statt eines Verlaufs (die Schwelle schneidet sonst
// überall halb durch und die Krone franst nur aus).
float fo_clumps(vec3 p) {
	float n = fo_noise(p) * 0.68 + fo_noise(p * 2.9 + vec3(13.1, 7.3, 21.7)) * 0.32;
	return clamp((n - 0.5) * 1.7 + 0.5, 0.0, 1.0);
}

void vertex() {
	v_seed = MODEL_MATRIX[3].xyz;   // Ursprung dieser Pflanze (bei MultiMesh: dieser Instanz)
	// Drei feste Würfe je Pflanze aus ihrem Standort – gleicher Ort, gleiche Form, jeden Start.
	float r1 = fract(sin(dot(v_seed.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float r2 = fract(sin(dot(v_seed.xz, vec2(39.3467, 11.135))) * 24634.6345);
	float r3 = fract(sin(dot(v_seed.xz, vec2(73.156, 52.235))) * 13758.5453);

	// 1. VERJÜNGUNG: oben schmaler. NORMAL.y statt VERTEX.y, damit es auch für gestauchte Kugeln,
	//    Kegel und flache Büsche stimmt (die Krone ist nicht immer eine echte Kugel).
	float h = clamp(NORMAL.y, -1.0, 1.0);
	float narrow = 1.0 - taper * smoothstep(-0.15, 1.0, h);
	// 2. AUSBUCHTUNGEN: zwei überlagerte Wellen über die Richtung -> knubbelige statt glatter Silhouette
	vec3 dir = normalize(VERTEX + vec3(0.0001));
	float bump = 1.0 + lobes * (sin(dir.x * 3.1 + r1 * 6.2832) + sin(dir.z * 2.7 + r2 * 6.2832)) * 0.5;
	// 3. PROPORTION je Pflanze: mal breit und flach, mal schmal und hoch
	float wide = 1.0 + (r1 - 0.5) * shape_variation;
	float tall = 1.0 - (r1 - 0.5) * shape_variation * 0.7;
	VERTEX.x *= narrow * bump * wide * (1.0 + (r2 - 0.5) * shape_variation * 0.4);
	VERTEX.z *= narrow * bump * wide * (1.0 - (r2 - 0.5) * shape_variation * 0.4);
	VERTEX.y *= tall * mix(1.0, bump, 0.35);
	// 4. NEIGUNG: keine zwei stehen gleich gerade
	VERTEX.x += (r3 - 0.5) * lean * VERTEX.y * 2.0;
	VERTEX.z += (r2 - 0.5) * lean * VERTEX.y * 2.0;

	v_local = VERTEX;
	float lever = max(VERTEX.y - pivot_y, 0.0);
	if (lever > 0.0 && sway > 0.001 && wind_strength > 0.001) {
		// Phase aus der Weltposition: Nachbarbäume schwingen gegeneinander statt im Gleichschritt
		float phase = v_seed.x * 0.35 + v_seed.z * 0.29;
		float t = TIME * wind_speed;
		float push = sin(t + phase) * 0.65 + sin(t * 1.9 + phase * 2.3) * 0.35;
		float drift = cos(t * 0.8 + phase * 1.4) * 0.4;
		VERTEX.x += push * lever * sway * wind_strength;
		VERTEX.z += drift * lever * sway * wind_strength;
	}
}

void fragment() {
	vec3 p = v_local * clump_scale + v_seed * 0.83;
	float n = fo_clumps(p);

	// 1. Silhouette: Lücken zwischen den Büscheln fallen weg, am Umriss stärker (siehe edge_bite)
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALPHA = n;
	ALPHA_SCISSOR_THRESHOLD = cut + rim * rim * edge_bite;

	// 2. Schattierung: Gefälle des Rauschens als Störung der Normalen (Objekt- ~ Weltrichtung, die
	//    Pflanzen werden nur verschoben und gleichmäßig skaliert)
	float e = 0.45;
	vec3 grad = vec3(
		fo_clumps(p + vec3(e, 0.0, 0.0)) - fo_clumps(p - vec3(e, 0.0, 0.0)),
		fo_clumps(p + vec3(0.0, e, 0.0)) - fo_clumps(p - vec3(0.0, e, 0.0)),
		fo_clumps(p + vec3(0.0, 0.0, e)) - fo_clumps(p - vec3(0.0, 0.0, e)));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(grad, 0.0)).xyz * bumpiness);

	// 3. Farbe: unten dunkel, oben hell, dazu ein Ton je Büschel
	float up = clamp(normalize(v_local + vec3(0.0001)).y * 0.5 + 0.5, 0.0, 1.0);
	float tone = fract(n * 3.7);
	vec3 leaf = mix(albedo, albedo_top, clamp(up * 0.85 + tone * 0.3, 0.0, 1.0));
	ALBEDO = leaf;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	if (glow > 0.0) {
		EMISSION = leaf * glow;
	}
}
