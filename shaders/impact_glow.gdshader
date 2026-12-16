// impact_glow.gdshader – Zeichnet die LEUCHTENDEN Teile eines Kugel-Einschlags (scripts/combat/impacts.gd): Funkenstreifen,
// den kurzen Einschlagblitz und Glassplitter-Glitzern. Daten je Teilchen siehe impact_particles.gdshader.
//
// WARUM SO UND NICHT ALS KUGELN (das alte Fx.sparks): 3–5-cm-Würfel mit Leuchtkraft 8 lagen fünffach über der Glow-Schwelle
// (Config.GLOW_THRESHOLD 1,6) und vierfach über der Lichtstreifen-Schwelle (STREAK_THRESHOLD 2,0). Vom Würfel blieb nur der Bloom:
// eine runde gelbe Kugel mit weißem Kern und waagerechtem Streifen, unter Minigun-Feuer ein Feuerball. Hier dagegen:
//   * Ein Funke ist ein zur KAMERA gedrehtes Band entlang seiner Flugrichtung (across = dir x Blick, wie scan_laser/_ribbon) – ein
//     Strich, der seine Bahn der letzten STREAK_TIME Sekunden zeigt, kein Klumpen. Nie länger als der bisherige Flug, sonst steckte
//     sein Schwanz in der Wand.
//   * Er KÜHLT AB: weißgelb -> orange -> dunkelrot, die Helligkeit fällt mit. Nur der Kopf eines frischen Funkens liegt kurz über
//     1,6 (kleiner, gewollter Glanz), der Rest seines Lebens darunter – so behält er seine Form.
//   * Mindestbreite in BILDPUNKTEN (wie md_dust_draw): Aus Zoom 70 bleibt ein Funke ein Strich, aus Zoom 12 wird er nicht dicker
//     als er ist (1–2 cm).
//   * Der Blitz ist EINE flache Scheibe (Kern ~1,8, Rand weich), zwei bis drei Bilder lang – kein Licht je Treffer.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// DÜNNE LINIEN BRAUCHEN HELLIGKEIT, NICHT DICKE (Erfahrung Laservisier): Ein Funke ist nur 1–2 Bildpunkte breit. Mit 2,2 und einem
// spitzen Querprofil lag er im ersten Testbild nach dem Abtasten bei ~0,6 und zerfiel im Bayer-Dithering der Palette zu einzelnen
// Pünktchen. Darum: fast flaches Querprofil, Kopf 3,0, Mindestbreite 1,8 Bildpunkte. Die Fläche bleibt winzig – das gibt einen
// kurzen Glanz am Kopf, keinen Ball.
uniform float min_pixels = 1.8;      // Mindestbreite eines Funkens in Bildpunkten
uniform float streak_time = 0.04;    // Länge eines Funkenstreifens = Tempo x diese Zeit (8 m/s -> 32 cm)
uniform float spark_glow = 3.0;      // Kopf eines frischen Funkens
uniform float flash_glow = 1.15;     // Einschlagblitz: Fläche ~1, Mitte ~1,8
uniform float glint_glow = 1.5;      // Glitzern auf dem Höhepunkt des Funkelns

varying vec3 v_color;
varying vec2 v_uv;
varying float v_shape;   // 0 = Funkenstreifen, 1 = Blitzscheibe, 2 = Glitzerraute

void vertex() {
	vec3 head = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	float size = MODEL_MATRIX[1].x;
	float spin = MODEL_MATRIX[1].z;
	float age = INSTANCE_CUSTOM.y;
	float life = max(INSTANCE_CUSTOM.w, 0.001);
	float f = clamp(age / life, 0.0, 1.0);
	float kind = floor(INSTANCE_CUSTOM.z + 0.001);
	float seed = fract(INSTANCE_CUSTOM.z);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float depth = max(-(VIEW_MATRIX * vec4(head, 1.0)).z, 0.05);
	float px = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / depth;   // Bildpunkte je Meter an dieser Stelle
	v_uv = VERTEX.xy + 0.5;
	vec3 world = head;
	if (kind < 0.5) {
		// FUNKE
		float speed = length(vel);
		vec3 dir = speed > 0.001 ? vel / speed : vec3(0.0, 1.0, 0.0);
		float len = min(speed * streak_time, (age + 0.012) * speed);
		len = max(len, 2.5 / px);
		vec3 across = cross(dir, eye - head);
		across = dot(across, across) > 1e-10 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
		float w = max(size, min_pixels / px);
		world = head - dir * len * (0.5 - VERTEX.y) + across * w * VERTEX.x;
		vec3 c = mix(vec3(1.0, 0.93, 0.78), vec3(1.0, 0.55, 0.18), smoothstep(0.0, 0.35, f));
		c = mix(c, vec3(0.85, 0.18, 0.04), smoothstep(0.35, 1.0, f));
		float glow = spark_glow * mix(1.0, 0.32, smoothstep(0.0, 0.55, f)) * (1.0 - smoothstep(0.72, 1.0, f));
		v_color = c * COLOR.rgb * COLOR.a * glow;
		v_shape = 0.0;
	} else if (kind < 1.5) {
		// BLITZ: geht in den ersten Bildern ein Stück auf und verlischt dabei
		float s = max(size * mix(0.75, 1.15, sqrt(f)), 5.0 / px);
		world = head + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
		v_color = COLOR.rgb * COLOR.a * flash_glow * pow(1.0 - f, 1.5);
		v_shape = 1.0;
	} else {
		// GLITZER: kleine Raute, die sich dreht und funkelt (Licht trifft die Fläche eines taumelnden Splitters)
		float s = max(size, min_pixels * 1.4 / px);
		float a = spin * 6.2832 + age * (9.0 + 8.0 * seed);
		vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
		world = head + (INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y) * s;
		float twinkle = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(age * 41.0 + seed * 37.0), 3.0);
		v_color = COLOR.rgb * COLOR.a * glint_glow * twinkle * (1.0 - smoothstep(0.6, 1.0, f));
		v_shape = 2.0;
	}
	// Abgelaufene Teilchen hat der Kopierschritt auf Lage 0 gesetzt (Größe 0): zu einem Punkt zusammenfallen lassen
	if (size <= 0.0) {
		world = head;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float shape;
	if (v_shape < 0.5) {
		// Querprofil fast flach (nur der äußerste Rand weich), längs vom Kopf (v_uv.y = 1) zum Schwanz auslaufend
		float across = clamp(1.0 - abs(v_uv.x - 0.5) * 2.0, 0.0, 1.0);
		float core = smoothstep(0.0, 0.55, across);
		shape = core * mix(0.18, 1.0, v_uv.y * v_uv.y);
	} else if (v_shape < 1.5) {
		float r = clamp(1.0 - length(v_uv - 0.5) * 2.0, 0.0, 1.0);
		shape = pow(r, 2.2) + pow(r, 12.0) * 0.6;
	} else {
		float d = clamp(1.0 - (abs(v_uv.x - 0.5) + abs(v_uv.y - 0.5)) * 2.0, 0.0, 1.0);
		shape = d * d * 1.6;
	}
	ALBEDO = v_color * shape;
}
