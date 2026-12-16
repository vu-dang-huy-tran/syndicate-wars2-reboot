// reflect_dome.gdshader – Schutzkuppel des Displacertron: blau schimmernde Halbkugel aus Sechseck-Feld, hellem Rand (Fresnel)
// und hellem Fußring am Boden. Die Zellen funkeln einzeln (Zufallsphase je Zelle), ein Glanzband wandert über die Haut, und
// jede Reflexion läuft als Welle über die Kuppel (ripple0..3: xyz = Richtung vom Mittelpunkt zum Einschlag, w = Startzeit auf
// der Uhr `clock`; w < 0 = frei). Additiv wie fx_sphere.gdshader.
// DEZENT (Nutzer 2026-10-07: „es soll nicht so stark sein, es schimmert das Schild“): Rand 0,2, Gitter 0,11, Zellen bis 0,07, nur die
// Reflexionswelle blitzt kurz auf (bis ~1,0). Die Kuppel ist eine große FLÄCHE und bleibt weit unter der Bloom-Schwelle
// (look-lighting-pipeline: Flächen 0,8 bis 2,0, darüber werden sie zum Fleck). Nur die Außenhaut wird gezeichnet
// (cull_back): sonst addieren sich Vorder- und Rückseite zu einer milchigen Scheibe, und die Figuren darunter wären nicht zu sehen.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.25, 0.55, 1.0);
uniform float fade = 1.0;          // 1 = voll, 0 = weg; unter 1 flackert die Kuppel (läuft aus)
uniform float clock = 0.0;
uniform vec4 ripple0 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple1 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple2 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple3 = vec4(0.0, 1.0, 0.0, -1.0);
uniform float cells = 4.5;         // Sechsecke über den halben Durchmesser

varying vec3 v_pos;

// Abstand zur Kante des Sechsecks (0 an der Kante, 0,5 in der Mitte); id = Kennung der Zelle (für das Funkeln)
float hex_edge(vec2 uv, out vec2 id) {
	const vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	bool first = dot(a, a) < dot(b, b);
	vec2 gv = first ? a : b;
	id = first ? floor(uv / r) : floor((uv - h) / r) + vec2(0.5);
	vec2 p = abs(gv);
	return 0.5 - max(dot(p, vec2(0.5, 0.8660254)), p.x);
}

float wave(vec4 rp, vec3 p) {
	if (rp.w < 0.0) {
		return 0.0;
	}
	float age = clock - rp.w;
	if (age < 0.0 || age > 1.6) {
		return 0.0;
	}
	float d = acos(clamp(dot(p, normalize(rp.xyz)), -1.0, 1.0));   // Winkelabstand zum Einschlag
	float front = age * 2.6;
	float ring = exp(-pow((d - front) * 5.5, 2.0));
	float core = exp(-d * 5.0) * exp(-age * 7.0) * 1.6;           // Aufblitzen am Einschlagpunkt
	return (ring * exp(-age * 1.6) + core);
}

void vertex() {
	v_pos = VERTEX;
}

void fragment() {
	vec3 p = normalize(v_pos);
	if (p.y < -0.02) {
		discard;
	}
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.4);

	// Sechseckfeld: stereografisch von oben auf die Ebene gelegt, damit die Zellen über die ganze Kuppel gleich groß bleiben
	vec2 q = p.xz / (1.0 + max(p.y, 0.0));
	vec2 cell_id;
	float edge = hex_edge(q * cells, cell_id);
	float line = 1.0 - smoothstep(0.0, 0.07, edge);

	// Schimmern: jede Zelle funkelt mit eigener Phase, dazu ein Glanzband, das langsam über die Haut zieht
	float phase = fract(sin(dot(cell_id, vec2(127.1, 311.7))) * 43758.5453);
	float twinkle = pow(0.5 + 0.5 * sin(clock * 1.9 + phase * 6.2831), 3.0);
	float sheen = pow(max(sin(dot(p, vec3(0.8, 1.6, 0.4)) * 3.5 - clock * 1.1), 0.0), 8.0);

	float w = wave(ripple0, p) + wave(ripple1, p) + wave(ripple2, p) + wave(ripple3, p);

	// Fußring: heller Saum, wo die Kuppel den Boden berührt
	float foot = smoothstep(0.10, 0.0, p.y);

	float lum = 0.012 + rim * 0.20 + line * (0.11 + w * 0.7) + twinkle * 0.07 + sheen * 0.11 + w * 0.35 + foot * 0.30;
	// Helle Stellen (Wellen, Glanz, Kanten) kippen ins Eisweiße, der Rest bleibt tiefblau
	vec3 tint = mix(color, vec3(0.75, 0.95, 1.0), clamp(w * 0.3 + sheen * 0.4 + twinkle * 0.12, 0.0, 0.5));
	float flicker = mix(1.0, 0.55 + 0.45 * sin(clock * 38.0 + p.x * 9.0), 1.0 - fade);
	ALBEDO = tint * lum * fade * flicker;
}
