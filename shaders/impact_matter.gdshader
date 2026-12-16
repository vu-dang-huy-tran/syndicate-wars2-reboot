// impact_matter.gdshader – Zeichnet die DECKENDEN Teile eines Kugel-Einschlags (scripts/combat/impacts.gd): Staubwölkchen,
// Beton- und Erdkrümel, Wassertropfen. Daten je Teilchen siehe impact_particles.gdshader.
//
// Unbeleuchtet mit fester Farbe, wie alle Kampfeffekte: Ein beleuchteter Staubpuff wäre nachts zwischen den Laternen schwarz.
// Die Farben bleiben unter der Glow-Schwelle (Staub leuchtet nicht, er verdeckt) und ÜBER ~0,1 – darunter ist nachts nichts
// mehr zu sehen (Erfahrung mit der Asche des Molecular Dissolvers). Neutrales Grau kippt durch den Teal/Orange-LUT ins
// Sandfarbene – für Betonstaub genau richtig.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float min_pixels = 1.5;   // Mindestgröße eines Krümels/Tropfens in Bildpunkten (sonst flimmert er weg)

varying vec4 v_color;
varying vec2 v_uv;
varying float v_shape;   // 0 = Staub (weich), 1 = Krümel (eckig), 2 = Tropfen (rund)
varying float v_seed;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = MODEL_MATRIX[1].x;
	float spin = MODEL_MATRIX[1].z;
	float age = INSTANCE_CUSTOM.y;
	float life = max(INSTANCE_CUSTOM.w, 0.001);
	float f = clamp(age / life, 0.0, 1.0);
	float kind = floor(INSTANCE_CUSTOM.z + 0.001);
	v_seed = fract(INSTANCE_CUSTOM.z);
	float depth = max(-(VIEW_MATRIX * vec4(center, 1.0)).z, 0.05);
	float px = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / depth;
	float s;
	float angle = spin * 6.2832;
	float alpha;
	if (kind < 3.5) {
		// STAUB: quillt schnell auf (Kurve wie ein Druckstoß), dünnt dann aus
		s = size * mix(0.35, 1.0, 1.0 - pow(1.0 - f, 3.0));
		alpha = smoothstep(0.0, 0.06, f) * pow(1.0 - f, 1.5);
		angle += age * (spin - 0.5) * 1.5;
		v_shape = 0.0;
	} else if (kind < 4.5) {
		// SPLITTER: taumelt, blendet am Ende kurz aus
		s = max(size, min_pixels / px);
		angle += age * (8.0 + 14.0 * spin);
		alpha = 1.0 - smoothstep(0.8, 1.0, f);
		v_shape = 1.0;
	} else {
		s = max(size, min_pixels / px);
		alpha = 1.0 - smoothstep(0.7, 1.0, f);
		v_shape = 2.0;
	}
	vec2 q = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	vec3 world = center + (INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y) * s;
	if (size <= 0.0) {
		world = center;   // abgelaufen (Lage 0 vom Kopierschritt)
	}
	v_uv = VERTEX.xy + 0.5;
	v_color = vec4(COLOR.rgb, COLOR.a * alpha);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 q = v_uv - 0.5;
	float r = length(q) * 2.0;
	float mask;
	vec3 col = v_color.rgb;
	if (v_shape < 0.5) {
		// Fetzen statt Wattebausch: weicher Abfall zum Rand (kein Kantenring) mal kräftiges Rauschen je Teilchen – im ersten
		// Testbild lasen sich gleichmäßig gefüllte Scheiben mit fester Kante als graue Wattekugeln. Unten etwas dunkler (Volumen).
		float lumps = noise(q * 4.0 + v_seed * 17.0) * 0.6 + noise(q * 9.0 - v_seed * 9.0) * 0.4;
		float fall = clamp(1.0 - r * r, 0.0, 1.0);
		mask = clamp(fall * fall * (0.2 + 1.3 * lumps), 0.0, 1.0);
		col *= mix(0.78, 1.08, v_uv.y);
	} else if (v_shape < 1.5) {
		// unregelmäßiges Viereck: harte Kante, eine Ecke abgeschlagen
		float d = max(abs(q.x), abs(q.y) * 1.3) + max(q.x + q.y - 0.3, 0.0);
		mask = step(d, 0.42);
		col *= mix(0.8, 1.15, v_uv.y);
	} else {
		mask = 1.0 - smoothstep(0.55, 1.0, r);
		col += vec3(0.25) * (1.0 - smoothstep(0.0, 0.5, length(q - vec2(-0.12, 0.14)) * 2.0));   // Glanzpunkt
	}
	ALBEDO = col;
	ALPHA = v_color.a * mask;
}
