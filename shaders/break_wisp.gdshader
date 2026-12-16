// break_wisp.gdshader – DAMPF UND RAUCH der Pausen (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause“): die Dampffahne
// über einer heißen Nudelschale, der dünne Rauchfaden von der Zigarettenglut, der ausgeatmete Zug – und der Dampf über den
// Töpfen der Nudelküche (interior_kit._furnish_nudelbar). EIN Quad je Fahne, KEINE Partikel: Ein GPUParticles3D je Esser
// wäre ein eigener Prozess-Durchlauf je Bild; hier rechnet das Fragment die Fahne aus Rauschen, das mit der Zeit steigt.
//
// AUSRICHTUNG: Das Quad (QuadMesh, Unterkante am Ursprung: center_offset y 0,5) steht SENKRECHT und dreht sich nur um die
// Hochachse zur Kamera (rechts = Kamerarechte, hoch = Welthoch). Ein voll zur Kamera gedrehtes Quad kippte aus der 40-Grad-
// Kamera mit nach hinten – der Dampf stiege schräg vom Topf weg. Breite und Höhe kommen aus der Skalierung des Knotens.
//
// HELLIGKEIT: unshaded, Farbe um 0,75, Deckung höchstens max_alpha (0,35) – ein heller, weicher Schleier, KEIN Leuchten
// (bleibt weit unter der Glow-Schwelle 1,6, sonst blühte jede Schale wie eine Lampe). depth_draw_never: Durchsichtiges, das
// in die Tiefe schreibt, bekommt vom Umriss-Post-Process (outline_dither) eine Kontur – dieselbe Falle wie bei den
// Grasbüscheln.
//
// INSTANZ-PARAMETER (je Fahne, kein zweites Material):
//   seed      Phase und Form (jede Fahne sieht anders aus)
//   strength  0..1 Deckung (Raucher setzt sie je Bild: Faden aus, solange die Glut im Mund steckt)
//   puff      < 0 = stehende Fahne; 0..1 = Alter eines AUSGEATMETEN Zugs: runde, wachsende, verblassende Wolke
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.78, 0.8, 0.84, 1.0);
uniform float max_alpha = 0.35;
uniform float rise = 0.45;            // wie schnell das Muster steigt (Höhen je Sekunde)

instance uniform float seed = 0.0;
instance uniform float strength = 1.0;
instance uniform float puff = -1.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z) + vec3(0.0001, 0.0, 0.0));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 world = origin + right * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float h = 1.0 - UV.y;               // 0 unten, 1 oben (QuadMesh: UV.y nach unten)
	float t = TIME * rise + seed * 7.31;
	float a = 0.0;
	if (puff < 0.0) {
		// Stehende Fahne: schmal unten, oben breiter, seitlich ausschwingend, in Fetzen zerrissen
		float sway = (vnoise(vec2(h * 2.2 - t * 0.7, seed * 3.1)) - 0.5) * 0.55 * h;
		float x = UV.x - 0.5 - sway;
		float width = mix(0.07, 0.36, h);
		float column = 1.0 - smoothstep(width * 0.35, width, abs(x));
		float n = vnoise(vec2(UV.x * 4.0 + seed * 5.0, h * 3.0 - t * 2.2)) * 0.6
			+ vnoise(vec2(UV.x * 9.0 - seed, h * 7.0 - t * 3.6)) * 0.4;
		float fade = smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(0.4, 1.0, h));
		a = column * smoothstep(0.28, 0.8, n) * fade;
	} else {
		// Ausgeatmeter Zug: Wolke wächst, steigt etwas und verblasst
		vec2 c = UV - vec2(0.5, 0.55 - puff * 0.15);
		float r = length(c * vec2(1.0, 1.25));
		float radius = mix(0.12, 0.46, sqrt(puff));
		float body = 1.0 - smoothstep(radius * 0.4, radius, r);
		float n = vnoise(c * 7.0 + vec2(seed * 3.0, -puff * 2.0)) * 0.5 + 0.5;
		a = body * n * (1.0 - smoothstep(0.35, 1.0, puff)) * smoothstep(0.0, 0.08, puff) * 1.3;
	}
	ALBEDO = tint.rgb;
	ALPHA = clamp(a * strength * max_alpha, 0.0, 1.0);
}
