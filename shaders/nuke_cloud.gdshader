// nuke_cloud.gdshader – Atompilz (Säule und Hut) als Drehkörper mit Rauchoberfläche.
// DECKEND mit Rauschausschnitt (wie foliage.gdshader) statt halbdurchsichtig: Zwei große halbtransparente
// Körper ineinander sortieren sich je nach Kamerawinkel um, ein deckender Körper nicht – und der Umriss-
// Shader zeichnet ihm eine Kontur, wie jedem anderen Körper der Stadt. Wo der Ausschnitt ein Loch lässt,
// sieht man die RÜCKSEITE (cull_disabled) als glühendes Innere: Feuer unter einer Rußhaut.
//   heat      1 = frisch (die Haut reißt auf, orange bis weißgelb) … 0 = erkaltet (Ruß und Aschestaub)
//   dissolve  0 … 1 = löst sich in Schwaden auf (Schwelle des Rauschens steigt, Kanten fransen aus)
//   roll_speed  Hut: das Rauschmuster läuft als Wirbelring um den Wulst (oben nach außen, unten nach innen)
//               Säule: 0, das Muster steigt stattdessen mit flow_up
// Leuchtstärke bleibt unter 1,7: Der Pilz ist eine FLÄCHE, und was größer ist als ein Kopf, darf nicht über
// die Bloom-Schwelle (siehe look-lighting-pipeline: „alles darüber wird zu einem Fleck“).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float bump = 0.06;               // Beulen entlang der Normalen, in Mesh-Einheiten
uniform vec3 world_scale = vec3(1.0);    // Knotengröße in Metern: das Rauschen rechnet in Metern, nie verzerrt
uniform float roll_speed = 0.0;
uniform vec2 ring = vec2(0.82, 0.03);    // Wirbelmitte (Radius, Höhe) im Mesh-Raum des Huts
uniform float flow_up = 0.0;
uniform float lump = 0.3;                // Ballen je Meter

varying vec3 v_local;

float nh(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(nh(i + vec3(0, 0, 0)), nh(i + vec3(1, 0, 0)), f.x),
				   mix(nh(i + vec3(0, 1, 0)), nh(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(nh(i + vec3(0, 0, 1)), nh(i + vec3(1, 0, 1)), f.x),
				   mix(nh(i + vec3(0, 1, 1)), nh(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Rauschkoordinate in Metern. Beim Hut wird der Punkt vorher im (Radius, Höhe)-Schnitt um die Wirbelmitte
// gedreht; auf der Achse (r klein) blendet das aus, sonst springt die Richtung dort um.
vec3 sample_point(vec3 lp) {
	vec3 q = lp;
	if (roll_speed != 0.0) {
		float r = length(q.xz);
		vec2 d = q.xz / max(r, 0.0001);
		vec2 c = vec2(r - ring.x, q.y - ring.y);
		float a = TIME * roll_speed;
		vec2 cr = vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a));
		vec2 r2 = d * (ring.x + cr.x);
		q = mix(q, vec3(r2.x, ring.y + cr.y, r2.y), smoothstep(0.2, 0.6, r));
	}
	return q * world_scale + vec3(seed, -TIME * flow_up, seed * 0.37);
}

vec3 fire_ramp(float h) {
	// tiefrot -> orange -> gelbweiß
	vec3 a = vec3(0.42, 0.06, 0.02);
	vec3 b = vec3(1.30, 0.46, 0.08);
	vec3 c = vec3(1.65, 1.25, 0.65);
	return h < 0.5 ? mix(a, b, h * 2.0) : mix(b, c, (h - 0.5) * 2.0);
}

void vertex() {
	vec3 p = sample_point(VERTEX) * lump;
	float d = noise3(p) * 0.65 + noise3(p * 2.3 + 7.1) * 0.35 - 0.5;
	VERTEX += NORMAL * d * bump;
	v_local = VERTEX;
}

void fragment() {
	vec3 p = sample_point(v_local) * lump;
	float n1 = noise3(p) * 0.6 + noise3(p * 2.1 + 3.7) * 0.4;           // große Ballen
	float n2 = noise3(p * 3.4 + 9.3);                                    // Fleckung
	float n3 = noise3(p * 8.0 + 21.1);                                   // Korn
	float field = n1 * 0.55 + n2 * 0.30 + n3 * 0.15;

	// Falten zwischen den Blumenkohl-Ballen: dort, wo ein gröberes Rauschen den Mittelwert kreuzt
	float big = noise3(p * 0.9 + 2.0) * 0.65 + noise3(p * 1.9 + 8.0) * 0.35;
	float crease = 1.0 - smoothstep(0.0, 0.14, abs(big - 0.5));         // 1 in der Falte, 0 auf dem Ballen

	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = 1.0 - facing;

	// Ausschnitt: Rand franst aus, beim Auflösen steigt die Schwelle durch das ganze Rauschfeld. Beim Auflösen
	// wandert das Rauschen vom Ballen- zum Kornmaßstab: Es erodiert in feine Schwaden statt in flache Brocken.
	float erode = mix(field, n3 * 0.6 + n2 * 0.4, smoothstep(0.0, 0.6, dissolve) * 0.8);
	ALPHA = erode + 0.40 - dissolve * 1.15 - rim * rim * 0.22;
	ALPHA_SCISSOR_THRESHOLD = 0.5;

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float top = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);

	// Haut: Ruß, oben vom Himmel her aschegrau aufgehellt (neutrales Grau kippt im Teal/Orange-LUT warm:
	// deshalb beim Ruß 0,03 bis 0,05, nicht 0,2). Die Ballen sind unterschiedlich hell, die Falten dunkel.
	vec3 soot = vec3(0.030, 0.028, 0.036);
	vec3 ash = vec3(0.24, 0.19, 0.16);
	float lit = top * (0.10 + 0.90 * smoothstep(0.25, 0.75, big)) * (0.45 + 0.95 * n2);
	vec3 col = mix(soot, ash, clamp(lit, 0.0, 1.0) * (1.0 - 0.5 * heat));
	col *= mix(1.0, 0.40, crease * (1.0 - heat * 0.6));

	// Glut: frisch glüht die ganze Haut, später nur noch das Innere in den Falten
	float hv = clamp(heat * (0.30 + 1.10 * n1) + crease * heat * 0.6 - 0.15 * (1.0 - n2), 0.0, 1.0);
	// Restglut: In den Falten bleibt auch die erkaltete Wolke dunkelorange, bis sie sich auflöst
	float ember = max(heat, 0.26 * (1.0 - dissolve));
	float glow = clamp(smoothstep(0.20, 0.60, hv) * heat + crease * ember * ember * 1.6, 0.0, 1.0);
	col = mix(col, fire_ramp(clamp(hv + crease * 0.25, 0.0, 1.0)), glow);
	// Dünner Rauch am Ende ist dunkel und blau und verschwindet im Nachthimmel statt als beige Splitter zu stehen
	col = mix(col, vec3(0.04, 0.045, 0.07), smoothstep(0.2, 1.0, dissolve) * 0.65);

	// Rückseite (durch ein Loch gesehen): das glühende Innere
	if (!FRONT_FACING) {
		float inner = clamp(0.30 + heat * 0.65, 0.0, 1.0);
		col = fire_ramp(inner * (0.55 + 0.45 * n2)) * (0.35 + 0.65 * heat);
	}

	col *= mix(1.0, 0.6, rim * rim * (1.0 - glow));
	ALBEDO = col;
}
