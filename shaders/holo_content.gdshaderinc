// holo_content.gdshaderinc – Gemeinsame Inhalte für Holo-Werbung (alles prozedural, keine Texturen).
// Wird von holo_billboard.gdshader (Bildschirme) und holo_projection.gdshader (Projektionen) eingebunden.
// UV: (0,0) oben links.
//
// Inhalte (uniform int content):
//   0 = Porträt (Kopf + Schultern)   1 = Produkt (Flasche mit Glitzern)   2 = Logo (Dreieck im Ring, rotiert)
//   3 = Laufschrift (Blockzeichen)   4 = Auge (Iris wandert)
//   5 = Tänzerin (Silhouette, wiegt die Hüften)   6 = Herz (pulsiert, Funken kreisen)
// content_aspect = Breite / Höhe der Fläche, damit Figuren auf breiten Tafeln nicht in die Breite gezogen werden.

uniform float content_aspect = 1.0;

float hc_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hc_fill(float dist) {
	return smoothstep(0.012, 0.0, dist);
}

float hc_box(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Gleichseitiges Dreieck (Inigo Quilez)
float hc_triangle(vec2 p, float r) {
	const float k = 1.7320508;
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) {
		p = vec2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
	}
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y);
}

// Strecke a-b mit Radius r1 (bei a) bis r2 (bei b): Gliedmaßen
float hc_segment(vec2 p, vec2 a, vec2 b, float r1, float r2) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - mix(r1, r2, h);
}

float hc_ellipse(vec2 p, vec2 center, vec2 radii) {
	vec2 q = (p - center) / radii;
	return (length(q) - 1.0) * min(radii.x, radii.y);
}

// Herz (Inigo Quilez): Spitze bei (0,0), Höhe etwa 1
float hc_heart(vec2 p) {
	p.x = abs(p.x);
	if (p.y + p.x > 1.0) {
		return sqrt(dot(p - vec2(0.25, 0.75), p - vec2(0.25, 0.75))) - sqrt(2.0) / 4.0;
	}
	vec2 a = p - vec2(0.0, 1.0);
	vec2 b = p - 0.5 * max(p.x + p.y, 0.0);
	return sqrt(min(dot(a, a), dot(b, b))) * sign(p.x - p.y);
}

// Wandernde Farbbänder als Hintergrund
vec3 holo_background(vec2 uv, vec3 color_a, vec3 color_b, float t) {
	float band = sin(uv.y * 6.0 - t * 1.2) * 0.5 + 0.5;
	return mix(color_a, color_b, band);
}

// Helligkeit der Motiv-Form (0 = Hintergrund, 1 = Motiv)
float holo_shape(vec2 uv, int content, float t) {
	if (content == 0) {
		float head = hc_fill(length((uv - vec2(0.5, 0.36)) * vec2(1.0, 0.8)) - 0.14);
		float torso = hc_fill(length((uv - vec2(0.5, 0.95)) * vec2(0.75, 1.3)) - 0.42) * step(0.52, uv.y);
		return clamp(head + torso, 0.0, 1.0);
	}
	if (content == 1) {
		vec2 p = uv - vec2(0.5, 0.5);
		float bottle = min(hc_box(p - vec2(0.0, 0.12), vec2(0.13, 0.24)) - 0.04, hc_box(p - vec2(0.0, -0.2), vec2(0.05, 0.09)));
		float cap = hc_box(p - vec2(0.0, -0.31), vec2(0.07, 0.03));
		float label = hc_box(p - vec2(0.0, 0.14), vec2(0.13, 0.07));
		float sparkle = 0.0;
		for (int i = 0; i < 4; i++) {
			float a = t * 1.5 + float(i) * 1.5708;
			vec2 s = vec2(cos(a) * 0.3, sin(a * 0.7) * 0.3);
			sparkle += hc_fill(length(p - s) - 0.02 * (0.6 + 0.4 * sin(t * 6.0 + float(i))));
		}
		return clamp(hc_fill(bottle) * 0.8 + hc_fill(cap) + hc_fill(label) * 0.4 + sparkle, 0.0, 1.0);
	}
	if (content == 2) {
		vec2 p = (uv - vec2(0.5)) * vec2(1.0, 1.1);
		float a = t * 0.8;
		vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
		float ring = abs(length(p) - 0.36) - 0.035;
		float tri = abs(hc_triangle(q, 0.2)) - 0.03;
		float core = length(p) - 0.06 * (1.0 + 0.3 * sin(t * 4.0));
		return clamp(hc_fill(ring) + hc_fill(tri) + hc_fill(core), 0.0, 1.0);
	}
	if (content == 3) {
		float row = floor(uv.y * 7.0);
		float in_row = step(0.5, mod(row, 2.0));
		vec2 cell = vec2(floor((uv.x + t * 0.18 * (1.0 + mod(row, 3.0) * 0.4)) * 16.0), row);
		vec2 local = fract(vec2((uv.x + t * 0.18 * (1.0 + mod(row, 3.0) * 0.4)) * 16.0, uv.y * 7.0));
		float glyph = step(0.35, hc_hash(cell)) * step(0.15, local.x) * step(local.x, 0.85) * step(0.2, local.y) * step(local.y, 0.8);
		// Blockzeichen aus 3x3 Pixeln
		vec2 px = floor(local * 3.0);
		glyph *= step(0.4, hc_hash(cell * 7.3 + px));
		return glyph * in_row;
	}
	if (content == 5) {
		// Tänzerin: Silhouette von Kopf bis Fuß, Hüfte und Schultern wiegen gegeneinander
		vec2 q = (uv - vec2(0.5)) * vec2(max(content_aspect, 0.6), 1.0);
		float sway = sin(t * 1.8);
		float hx = 0.03 * sway;        // Hüfte
		float sx = -0.016 * sway;      // Schultern
		float d = hc_ellipse(q, vec2(sx * 0.5, -0.375), vec2(0.05, 0.058));                  // Kopf
		d = min(d, hc_ellipse(q, vec2(sx * 0.5 + 0.012 * sway, -0.32), vec2(0.07, 0.115)));  // langes Haar
		d = min(d, hc_segment(q, vec2(sx * 0.5, -0.33), vec2(sx, -0.28), 0.02, 0.022));      // Hals
		d = min(d, hc_ellipse(q, vec2(sx, -0.215), vec2(0.078, 0.07)));                      // Brustkorb
		d = min(d, hc_ellipse(q, vec2((sx + hx) * 0.5, -0.125), vec2(0.05, 0.075)));         // Taille
		d = min(d, hc_ellipse(q, vec2(hx, -0.035), vec2(0.088, 0.072)));                     // Hüfte
		d = min(d, hc_segment(q, vec2(hx - 0.042, 0.0), vec2(hx * 0.4 - 0.05, 0.25), 0.046, 0.03));   // Oberschenkel
		d = min(d, hc_segment(q, vec2(hx + 0.042, 0.0), vec2(hx * 0.4 + 0.035, 0.25), 0.046, 0.03));
		d = min(d, hc_segment(q, vec2(hx * 0.4 - 0.05, 0.25), vec2(-0.04, 0.455), 0.03, 0.016));      // Unterschenkel
		d = min(d, hc_segment(q, vec2(hx * 0.4 + 0.035, 0.25), vec2(0.03, 0.455), 0.03, 0.016));
		// ein Arm erhoben, einer an der Hüfte
		vec2 elbow_up = vec2(-0.17, -0.335 + 0.02 * sway);
		d = min(d, hc_segment(q, vec2(sx - 0.075, -0.25), elbow_up, 0.024, 0.019));
		d = min(d, hc_segment(q, elbow_up, vec2(-0.11 + 0.035 * sway, -0.46), 0.019, 0.013));
		vec2 elbow_hip = vec2(0.175, -0.14);
		d = min(d, hc_segment(q, vec2(sx + 0.075, -0.25), elbow_hip, 0.024, 0.019));
		d = min(d, hc_segment(q, elbow_hip, vec2(hx + 0.085, -0.05), 0.019, 0.013));
		return clamp(hc_fill(d) + 0.35 * hc_fill(abs(d - 0.03) - 0.004), 0.0, 1.0);  // Körper + feine Aura-Linie
	}
	if (content == 6) {
		// Herz: pulsiert im Takt, kleine Funken kreisen
		vec2 q = (uv - vec2(0.5)) * vec2(max(content_aspect, 0.6), 1.0);
		float beat = 1.0 + 0.09 * pow(max(sin(t * 4.2), 0.0), 3.0);
		vec2 h = vec2(q.x, -q.y) / (0.62 * beat) + vec2(0.0, 0.55);
		float heart = hc_heart(h) * 0.62;
		float sparkle = 0.0;
		for (int i = 0; i < 5; i++) {
			float a = t * 1.1 + float(i) * 1.2566;
			sparkle += hc_fill(length(q - vec2(cos(a), sin(a) * 0.8) * 0.4) - 0.014);
		}
		return clamp(hc_fill(heart) * 0.9 + hc_fill(abs(heart - 0.035) - 0.006) * 0.6 + sparkle, 0.0, 1.0);
	}
	// content == 4: Auge
	vec2 p = (uv - vec2(0.5)) * vec2(1.0, 1.6);
	float lid = max(length(p - vec2(0.0, 0.32)) - 0.5, length(p + vec2(0.0, 0.32)) - 0.5);
	vec2 look = vec2(sin(t * 0.7) * 0.12, cos(t * 0.9) * 0.03);
	float iris = length(p - look) - 0.15;
	float pupil = length(p - look) - 0.06;
	float blink = step(0.97, fract(t * 0.21));  // gelegentliches Blinzeln
	float sclera = hc_fill(lid) * (1.0 - blink);
	return clamp(sclera * (1.0 - hc_fill(iris) * 0.45) * (1.0 - hc_fill(pupil)), 0.0, 1.0);
}

// Scanlines, laufender Balken, gelegentliches Flackern
float holo_scan(vec2 uv, float t) {
	float scan = 0.85 + 0.15 * step(0.5, fract(uv.y * 60.0));
	float bar = 0.7 + 0.3 * smoothstep(0.02, 0.0, abs(fract(uv.y * 0.5 + t * 0.15) - 0.5) - 0.02);
	float flicker = mix(1.0, 0.4 + 0.6 * fract(sin(t * 91.7) * 43758.5), step(0.96, fract(t * 0.23)));
	return scan * bar * flicker;
}
