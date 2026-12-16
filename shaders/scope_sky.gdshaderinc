// scope_sky.gdshaderinc – ZIELFERNROHR (2026-11-25): EINE Himmelsfunktion des Zielfernrohrs (Vertrag S/zielfernrohr/VERTRAG.md §4.8).
// vec3 ss_sky(vec3 dir_world, vec3 eye_world, float time) liefert den Himmel hinter der Stadt in LINEARER HDR-Farbe.
// Zweimal benutzt:
//   1. Kuppel (scope_sky.gdshader) als Kind der Kamera, r = fade_end + 10 – alles jenseits davon ist Kuppel.
//   2. Fern-Überblendung in outline_dither.gdshader: die Stadt zwischen fade_begin und fade_end löst sich in GENAU DIESEN Himmel
//      auf (dieselbe Richtung, dasselbe Auge, dieselbe Uhr) – keine Naht, keine Kreiskante, kein Pumpen.
// ALLE Namen tragen das Präfix ss_ (outline_dither hat eigene hash11/hash21, das Include landet in dessen Namensraum).
//
// FARBRAUM: Verlauf, Natriumband, Wolken, Mondhof, Schleier und Turmkörper werden wie in der Skizze (make_skizze.py) als
// ANZEIGEWERTE gemischt und am Ende mit der sRGB-Kurve linearisiert – so behandelt Godot auch die Environment-Farben
// (Hintergrund 0,01/0,01/0,025, Nebel 0,09/0,075/0,16), der Übergang zu beiden stimmt also. Kleine Lichter (Fenster, Neonbänder,
// Leuchtfeuer, Positionslichter, Sterne, Lichtteppich) kommen danach LINEAR dazu. Die Fläche bleibt unter der Glow-Schwelle 1,6;
// nur Leuchtfeuer und Positionslichter dürfen darüber (winzig).
// FLIMMERN: Alles Feine wird über ss_px_angle (Bogenmaß je Bildpunkt = fov / Bildhöhe) gefiltert, NICHT über fwidth – in
// outline_dither läuft die Funktion in einem Zweig, der je Bildpunkt verschieden ausfällt (Ableitungen dort undefiniert).
// Stellschrauben für den Schliff: ss_gain (Fläche), ss_light_gain (Lichter), die Farben ss_zenith/ss_horizon/ss_sodium/ss_ground.

uniform vec3 ss_zenith = vec3(0.016, 0.012, 0.036);     // Zenit (Anzeigewert)
uniform vec3 ss_horizon = vec3(0.20, 0.075, 0.23);      // Lichtglocke der Stadt am Horizont
uniform vec3 ss_sodium = vec3(0.30, 0.12, 0.06);        // Natriumband, Gauß σ 1,5° bei +1,0°
uniform vec3 ss_ground = vec3(0.035, 0.025, 0.06);      // Boden unter dem Horizont (Brache)
uniform vec3 ss_fog_floor = vec3(0.09, 0.075, 0.16);    // = env.fog_light_color: Horizont nie dunkler als der Nebel
uniform float ss_dusk = 0.0;          // Dämmerung 0..1 (world.dusk): Horizont Orange-Rosa, Wolken von oben warm
uniform float ss_rain = 0.0;          // Regen 0..1 (weather.rain_intensity): Schleier am Horizont
uniform float ss_flash = 0.0;         // Gewitter 0..1 (weather._flash): Wolken hellen flächig auf
uniform float ss_airless = 0.0;       // luftlose Karte: schwarz, Sterne, keine Wolken
uniform vec3 ss_moon_dir = vec3(0.35, 0.82, 0.45);      // Richtung ZUM Mond (Welt)
uniform vec2 ss_map_center = vec2(0.0);                 // Mitte der Skyline-Ringe (x, z)
uniform float ss_ground_y = 0.0;      // Bodenhöhe am Ziel (rig.ground_y)
uniform float ss_carpet_from = 380.0; // Lichtteppich erst ab diesem Abstand vom Auge (= fade_end), davor dunkle Brache
uniform float ss_intro = 0.0;         // = ScopeState.dome: Einblendung im Flug (Kuppel und Fern-Überblendung)
uniform float ss_px_angle = 0.00065;  // Bogenmaß je Bildpunkt (fov / Bildhöhe in echten Pixeln) – Filter gegen Flimmern
uniform float ss_gain = 1.0;          // Schliff: Helligkeit der Fläche
uniform float ss_light_gain = 1.0;    // Schliff: Helligkeit der kleinen Lichter

const float SS_RING_R[3] = float[](1100.0, 1600.0, 2300.0);   // Skyline-Schichten um die Kartenmitte
const float SS_RING_HAZE[3] = float[](0.34, 0.52, 0.72);      // Dunst je Schicht zur Himmelsfarbe
// Höhen: die Masse bleibt im Band −0,5° … +3,5° über dem Horizont (Vertrag), seltene Megatürme bis 400 m stechen heraus
const float SS_RING_HLO[3] = float[](30.0, 40.0, 60.0);
const float SS_RING_HHI[3] = float[](150.0, 200.0, 300.0);
const vec3 SS_NEON[5] = vec3[](vec3(0.0, 0.85, 1.0), vec3(1.0, 0.2, 0.7), vec3(0.6, 0.3, 1.0), vec3(1.0, 0.55, 0.1),
	vec3(0.2, 1.0, 0.5));


// sRGB -> linear, exakt wie Godot die Environment-Farben umrechnet (pow 2,2 wäre bei 0,01 vier Blenden zu dunkel)
vec3 ss_lin(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Hash ohne sin (Hoskins): stabil auch bei Weltkoordinaten von einigen Kilometern
float ss_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ss_hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float ss_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = ss_hash12(i);
	float b = ss_hash12(i + vec2(1.0, 0.0));
	float c = ss_hash12(i + vec2(0.0, 1.0));
	float d = ss_hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 4 Oktaven. cell_px = Größe der Grundzelle in Bildpunkten: Oktaven unter ~2 Bildpunkten laufen auf ihren Mittelwert aus
// (sonst flimmert die Wolkendecke zum Horizont hin, wo ein Bildpunkt viele hundert Meter Ebene überdeckt)
float ss_fbm4(vec2 p, float cell_px) {
	float s = 0.0;
	float amp = 0.5;
	float tot = 0.0;
	float cpx = cell_px;
	for (int i = 0; i < 4; i++) {
		s += amp * mix(0.5, ss_noise(p), smoothstep(1.5, 4.0, cpx));
		tot += amp;
		p = p * 2.03 + vec2(17.1, 9.7);
		amp *= 0.5;
		cpx *= 0.5;
	}
	return s / tot;
}

// Lichtpunkt: Gauß über den Abstand in BILDPUNKTEN (ang in Bogenmaß), r_px = Radius in Bildpunkten
float ss_dot(float ang, float r_px) {
	float d = ang / max(ss_px_angle, 1e-6);
	return exp(-(d * d) / max(r_px * r_px, 0.25));
}

vec3 ss_neon(float id) {
	return SS_NEON[int(min(ss_hash11(id * 9.13 + 4.7) * 5.0, 4.0))];
}

// Suchscheinwerfer i (0..2): Quelle 1500 m vor der Kartenmitte am Boden, schwenkt (höchstens 0,05 rad/s) zur Stadt hin
void ss_beam(int i, float time, out vec3 src, out vec3 dir) {
	float fi = float(i);
	float a = 0.9 + fi * 2.2;
	src = vec3(ss_map_center.x + cos(a) * 1500.0, ss_ground_y, ss_map_center.y + sin(a) * 1500.0);
	float sw = a + 3.14159265 + 0.9 * sin(time * 0.055 + fi * 1.7);
	float tilt = 0.30 + 0.08 * sin(time * 0.04 + fi * 2.9);
	dir = vec3(sin(tilt) * cos(sw), cos(tilt), sin(tilt) * sin(sw));
}

// Lichtteppich auf der Bodenebene gp (Abstand tg längs des Strahls): Straßenraster 66 m mit Natrium- und LED-Laternen alle 11 m,
// Fensterpunkte in den Blöcken, vereinzelte Werbeflecken. Linear. Jede Sorte hat einen Mittelwert, auf den sie ausläuft, sobald ihr
// Raster unter ~2 Bildpunkte fällt (zum Horizont hin) – das ergibt dort das gleichmäßige Lichtband statt Flimmern.
vec3 ss_carpet(vec3 gp, vec3 d, float tg) {
	float pxa = max(ss_px_angle, 1e-6);
	float sinv = max(-d.y, 0.0015);                  // Verkürzung der Bodenfläche in Blickrichtung
	vec2 fwd = normalize(d.xz + vec2(1e-6));
	vec2 side = vec2(-fwd.y, fwd.x);
	float m_px = tg * pxa;                           // ein Bildpunkt quer (m)
	vec3 acc = vec3(0.0);
	// --- Laternen: Straßen längs x = k·66 und z = k·66, je Seite 5 m neben der Mitte, alle 11 m ---
	float spacing_px = 11.0 * sinv / m_px;           // Laternenabstand in Blickrichtung (Bildpunkte)
	float lod = smoothstep(1.5, 4.0, spacing_px);
	float r_m = 1.4;
	float r_px = max(r_m / m_px, 0.85);
	vec3 exact = vec3(0.0);
	for (int axis = 0; axis < 2; axis++) {
		vec2 g = axis == 0 ? gp.xz : gp.zx;           // Straße läuft längs g.y
		float sx = floor(g.x / 66.0 + 0.5) * 66.0;
		float side_off = g.x - sx >= 0.0 ? 5.0 : -5.0;
		float lz = floor(g.y / 11.0 + 0.5) * 11.0;
		vec2 lp = vec2(sx + side_off, lz);
		vec2 off = g - lp;
		vec2 offw = axis == 0 ? off : off.yx;
		float ax = dot(offw, side) / m_px;
		float ay = dot(offw, fwd) * sinv / m_px;
		float h = ss_hash12(lp + vec2(float(axis) * 7.0, 3.0));
		vec3 lc = h < 0.62 ? vec3(1.0, 0.55, 0.22) : vec3(0.70, 0.86, 1.0);
		exact += lc * exp(-(ax * ax + ay * ay) / (r_px * r_px)) * step(0.12, h);
	}
	// Mittelwert: 24 Laternen je Block (66 x 66 m), Energie je Laterne π·r_px² Bildpunkte, Fläche je Bildpunkt m_px² / sinv
	float per_px = 24.0 / 4356.0 * (m_px * m_px / sinv) * 3.14159 * r_px * r_px;
	vec3 avg = vec3(0.85, 0.58, 0.32) * min(per_px, 1.2) * 0.88;
	acc += mix(avg, exact, lod) * 1.25;
	// --- Fensterpunkte in den Blöcken (8-m-Raster, 18 % an), schwach und warm ---
	vec2 wq = gp.xz / 8.0;
	vec2 wi = floor(wq);
	vec2 wf = fract(wq) - 0.5;
	float blockx = abs(fract(gp.x / 66.0 + 0.5) - 0.5) * 66.0;
	float blockz = abs(fract(gp.z / 66.0 + 0.5) - 0.5) * 66.0;
	float in_block = step(9.0, blockx) * step(9.0, blockz);
	float won = step(ss_hash12(wi + vec2(31.0, 5.0)), 0.18) * in_block;
	float wax = dot(wf * 8.0, side) / m_px;
	float way = dot(wf * 8.0, fwd) * sinv / m_px;
	float wr = max(0.8 / m_px, 0.7);
	float wexact = won * exp(-(wax * wax + way * way) / (wr * wr));
	float wlod = smoothstep(1.5, 4.0, 8.0 * sinv / m_px);
	float wavg = 0.18 * 0.73 * (m_px * m_px / sinv) / 64.0 * 3.14159 * wr * wr;
	acc += vec3(1.0, 0.74, 0.46) * mix(min(wavg, 0.8), wexact, wlod) * 0.55;
	// --- Werbeflecken: 90-m-Raster, 7 % Chance, 12 x 5 m in Neonfarben ---
	vec2 aq = gp.xz / 90.0;
	vec2 ai = floor(aq);
	float ah = ss_hash12(ai + vec2(77.0, 13.0));
	if (ah > 0.93) {
		vec2 ac = (ai + 0.5) * 90.0;
		vec2 ao = abs(gp.xz - ac);
		float pad = m_px * 1.5;
		float patch_m = (1.0 - smoothstep(6.0 - pad, 6.0 + pad, ao.x)) * (1.0 - smoothstep(2.5 - pad, 2.5 + pad, ao.y));
		acc += ss_neon(ai.x * 13.0 + ai.y) * patch_m * 0.9;
	}
	return acc;
}

// Ein Skyline-Ring (Schicht 0..2, Radius SS_RING_R um ss_map_center) mit ECHTER Parallaxe aus dem Auge. Rückgabe: Deckung des
// Turmkörpers (0..1, kantengeglättet über ss_px_angle). body = Körperfarbe (Anzeige, schon im Dunst zur Himmelsfarbe haze_col),
// lit = Fenster und Neonband (linear, nur auf dem Körper), beacon = rotes Leuchtfeuer ÜBER dem Turm (linear, nicht in der Deckung).
float ss_ring(vec3 d, vec3 eye, int layer, vec3 haze_col, float time, out vec3 body, out vec3 lit, out vec3 beacon) {
	body = vec3(0.0);
	lit = vec3(0.0);
	beacon = vec3(0.0);
	float rr = SS_RING_R[layer];
	float haze = SS_RING_HAZE[layer];
	vec2 o = eye.xz - ss_map_center;
	float dl = length(d.xz);
	if (dl < 1e-4) {
		return 0.0;
	}
	vec2 dn = d.xz / dl;
	float b = dot(o, dn);
	float disc = b * b - (dot(o, o) - rr * rr);
	if (disc <= 0.0) {
		return 0.0;
	}
	float s = -b + sqrt(disc);   // waagerechter Weg bis zum Ring (das Auge steht innen)
	if (s <= 0.0) {
		return 0.0;
	}
	float t = s / dl;
	float y = eye.y + d.y * t - ss_ground_y;   // Höhe über dem Boden am Ring
	if (y < -2.0) {
		return 0.0;   // der Strahl trifft vorher den Boden (Lichtteppich)
	}
	float pxm = max(t * max(ss_px_angle, 1e-6), 0.02);   // ein Bildpunkt in Metern am Ring
	vec2 hp = o + dn * s;
	float ang = atan(hp.y, hp.x) + 3.14159265;
	float n = floor(6.2831853 * rr / 46.0);   // ganze Zahl Zellen à ~46 m: nahtlos rundum
	float ca = 6.2831853 / n;
	float cf = ang / ca;
	float ci = floor(cf);
	float cw = ca * rr;
	float lx = (cf - ci) * cw;
	float fl = float(layer);
	float id = mod(ci, n) + fl * 4096.0;
	float h1 = ss_hash11(id * 1.37 + 0.51);
	float h2 = ss_hash11(id * 2.11 + 7.31);
	float h3 = ss_hash11(id * 3.71 + 2.93);
	float h4 = ss_hash11(id * 5.29 + 1.13);
	float w = mix(12.0, cw - 3.0, h1);              // 12 … ~43 m breit
	float x0 = (cw - w) * h2 + 1.5;
	float hgt = mix(SS_RING_HLO[layer], SS_RING_HHI[layer], pow(h3, 2.2));
	if (h4 > 0.965) {
		hgt = mix(260.0, 400.0, h1);                 // seltene Megatürme
	}
	float inx = smoothstep(x0 - pxm, x0 + pxm, lx) * (1.0 - smoothstep(x0 + w - pxm, x0 + w + pxm, lx));
	float iny = 1.0 - smoothstep(hgt - pxm, hgt + pxm, y);
	float cov = inx * iny;
	float top = hgt;
	float tip_x = x0 + w * 0.5;
	if (h4 > 0.45) {
		// gestufte Krone: schmaler Aufsatz
		float kw = w * mix(0.35, 0.6, h2);
		float kx = x0 + (w - kw) * h1;
		float kh = mix(8.0, 30.0, h3);
		float kin = smoothstep(kx - pxm, kx + pxm, lx) * (1.0 - smoothstep(kx + kw - pxm, kx + kw + pxm, lx))
			* (1.0 - smoothstep(hgt + kh - pxm, hgt + kh + pxm, y));
		cov = max(cov, kin);
		top = hgt + kh;
		tip_x = kx + kw * 0.5;
	}
	// Körper: dunkel, unten etwas Bodenschein, im Dunst zur Himmelsfarbe
	vec3 dark = mix(vec3(0.04, 0.028, 0.065), vec3(0.09, 0.05, 0.13), fl * 0.5);
	dark *= 1.0 + 0.7 * exp(-max(y, 0.0) / 30.0);
	body = mix(dark, haze_col, haze);
	// Fenster im 3,5-m-Raster, 30–55 % an, warm oder kühl; unter ~2 Bildpunkten Raster als Mittelwert
	vec2 wq = vec2((lx - x0) / 3.5, y / 3.5);
	vec2 wi = floor(wq);
	vec2 wf = fract(wq);
	float plit = mix(0.30, 0.55, h2);
	float on = step(ss_hash12(wi + vec2(id * 0.37, id * 1.91)), plit);
	float shape = step(0.22, wf.x) * step(wf.x, 0.74) * step(0.28, wf.y) * step(wf.y, 0.72);
	float k = smoothstep(1.6, 4.0, 3.5 / pxm);
	float win = mix(plit * 0.26, on * shape, k) * inx * iny * step(0.0, y);
	vec3 wc = mix(vec3(1.0, 0.70, 0.40), vec3(0.55, 0.78, 1.0), step(0.62, ss_hash12(wi * 1.31 + vec2(id, 3.0))));
	float wb = mix(0.45, 1.0, ss_hash12(wi + vec2(17.0, id)));
	lit = wc * wb * win * 0.95;
	// Neonband quer über die Fassade (35 % der Türme)
	if (h3 > 0.65) {
		float by = hgt * mix(0.15, 0.6, h1);
		float bpx = 1.4 / pxm;
		float dy = abs(y - by) / pxm;
		float bw = max(bpx * 0.5, 0.6);
		lit += ss_neon(id) * exp(-dy * dy / (bw * bw)) * min(bpx, 1.0) * inx * 1.25;
	}
	lit *= 1.0 - haze;
	// rotes Leuchtfeuer auf der Spitze, 1 Hz, Phase je Turm
	if (h2 > 0.5) {
		float dx_px = (lx - tip_x) / pxm;
		float dy_px = (y - (top + 1.5)) / pxm;
		float rb = max(1.0 / pxm, 0.9);
		float g = exp(-(dx_px * dx_px + dy_px * dy_px) / (rb * rb));
		float ph = fract(time + h3);
		float blink = smoothstep(0.0, 0.06, ph) * (1.0 - smoothstep(0.42, 0.5, ph));
		beacon = vec3(3.5, 0.32, 0.22) * g * blink * (1.0 - haze * 0.6);
	}
	return cov;
}


vec3 ss_sky(vec3 dir_world, vec3 eye_world, float time) {
	vec3 d = normalize(dir_world);
	float pxa = max(ss_px_angle, 1e-6);
	float e = asin(clamp(d.y, -1.0, 1.0));
	float ed = degrees(e);
	float air = 1.0 - clamp(ss_airless, 0.0, 1.0);
	float dusk = clamp(ss_dusk, 0.0, 1.0);

	// ---------- Verlauf (Anzeigewerte): Zenit -> Lichtglocke, Natriumband, nie dunkler als der Nebel ----------
	vec3 zen = mix(ss_zenith, vec3(0.085, 0.05, 0.13), dusk);
	vec3 hor = mix(ss_horizon, vec3(0.66, 0.33, 0.30), dusk);
	vec3 sod = mix(ss_sodium, vec3(0.45, 0.22, 0.08), dusk);
	float hgt = clamp(e / 1.5707963, 0.0, 1.0);
	vec3 col = mix(hor, zen, pow(hgt, 0.45));
	col += sod * exp(-0.5 * pow((ed - 1.0) / 1.5, 2.0));
	col = max(col, ss_fog_floor * (1.0 - smoothstep(0.0, 14.0, abs(ed))));
	col *= air;
	vec3 base = col;              // Dunstfarbe der Skyline (ohne Wolken und Strahlen)
	vec3 far_lights = vec3(0.0);  // hinter der Skyline: Positionslichter, Sterne, Lichtteppich (linear)
	vec3 lights = vec3(0.0);      // vor allem anderen (linear)

	// ---------- Wolkendecke 380 m über dem Boden, von unten angestrahlt ----------
	if (d.y > 0.0004 && air > 0.0) {
		float cloud_y = ss_ground_y + 380.0;
		float tc = (cloud_y - eye_world.y) / d.y;
		if (tc > 0.0) {
			vec3 cp = eye_world + d * tc;
			vec2 q = vec2((cp.x + time * 2.0) / 700.0, cp.z / 2600.0);   // gestreckt 700 x 2600 m, Drift 2 m/s
			float foot = tc * pxa / max(d.y, 0.02);
			float n = ss_fbm4(q, 700.0 / max(foot, 0.01));
			float dens = smoothstep(0.42, 0.72, n) * smoothstep(0.0012, 0.02, e);
			float tint = ss_noise(q * 0.35 + vec2(7.0, 3.0));
			vec3 lit = mix(vec3(0.80, 0.16, 0.56), vec3(0.12, 0.50, 0.78), tint);
			lit = mix(lit, vec3(0.95, 0.52, 0.38), dusk * 0.7);
			float under = 0.3 + 0.7 * exp(-22.0 * e);
			// Flecken der Suchscheinwerfer an der Wolkenunterseite
			float spot = 0.0;
			for (int i = 0; i < 3; i++) {
				vec3 bs;
				vec3 bd;
				ss_beam(i, time, bs, bd);
				vec3 bh = bs + bd * ((cloud_y - bs.y) / max(bd.y, 0.05));
				vec2 dv = cp.xz - bh.xz;
				spot += exp(-dot(dv, dv) / (48.0 * 48.0));
			}
			col = col * (1.0 - dens * 0.55) + lit * dens * under * 0.25 * (1.0 + 5.0 * ss_flash);
			// Mondhof nur durch die Wolkenränder
			float edge = 4.0 * dens * (1.0 - dens);
			float mang = length(d - normalize(ss_moon_dir));
			col += vec3(0.30, 0.31, 0.42) * exp(-pow(mang / 0.14, 2.0)) * (0.12 + 0.88 * edge) * 0.55;
			col += vec3(0.55, 0.62, 0.85) * spot * (0.4 + 0.6 * dens) * 0.35;
		}
	}
	// Gewitter: der ganze Himmel hellt flächig mit auf
	col += vec3(0.05, 0.05, 0.08) * ss_flash * air * smoothstep(-2.0, 4.0, ed);

	// ---------- Lichtkegel der Suchscheinwerfer (echte 3D-Linien, kantengeglättet) ----------
	if (air > 0.0) {
		float beam = 0.0;
		for (int i = 0; i < 3; i++) {
			vec3 bs;
			vec3 bd;
			ss_beam(i, time, bs, bd);
			float umax = (380.0) / max(bd.y, 0.05);
			vec3 w0 = eye_world - bs;
			float bb = dot(d, bd);
			float den = max(1.0 - bb * bb, 1e-5);
			float dd = dot(d, w0);
			float ee = dot(bd, w0);
			float u = clamp((ee - bb * dd) / den, 0.0, umax);
			vec3 qb = bs + bd * u;
			float sv = max(dot(qb - eye_world, d), 0.0);
			float dist = length(eye_world + d * sv - qb);
			float r = 3.0 + 0.07 * u;
			float r_eff = max(r, sv * pxa * 1.2);
			beam += exp(-pow(dist / r_eff, 2.0)) * (r / r_eff) * pow(1.0 - u / umax, 0.6) * smoothstep(0.0, 40.0, u)
				* step(0.0, dot(qb - eye_world, d));
		}
		col += vec3(0.42, 0.52, 0.78) * beam * 0.12;
	}

	// ---------- Luftverkehr: 3 Bahnen bei 2,5° / 4,9° / 7,3°, blinkende Positionslichter ----------
	if (air > 0.0 && ed > 1.0 && ed < 9.5) {
		for (int l = 0; l < 3; l++) {
			float fl = float(l);
			float el = radians(2.5 + fl * 2.4);
			if (abs(e - el) > 0.02) {
				continue;
			}
			for (int k = 0; k < 2; k++) {
				float fk = float(k);
				float ph = ss_hash11(fl * 7.0 + fk * 3.0 + 1.0) * 6.2831853;
				float sgn = mod(fl + fk, 2.0) < 0.5 ? 1.0 : -1.0;
				float wv = (0.006 + 0.004 * ss_hash11(fl * 5.0 + fk)) * sgn;
				float a = ph + wv * time;
				vec3 ld = vec3(cos(el) * sin(a), sin(el), cos(el) * cos(a));
				float ang = length(d - ld);
				if (ang > 40.0 * pxa + 0.004) {
					continue;
				}
				vec3 fly = vec3(cos(a), 0.0, -sin(a)) * sgn;
				vec3 l2 = normalize(ld - fly * 0.0022);
				float red = step(0.45, fract(time * 0.9 + ph));
				float strobe = step(0.92, fract(time * 1.1 + ph * 1.3));
				far_lights += vec3(3.0, 0.35, 0.25) * ss_dot(ang, 1.1) * red;
				far_lights += vec3(2.6, 2.6, 3.0) * ss_dot(length(d - l2), 1.0) * strobe;
			}
		}
	}

	// ---------- Luftlos: Sterne ----------
	if (ss_airless > 0.001 && d.y > 0.0) {
		float az = atan(d.x, d.z);
		vec2 g = vec2(az * cos(e), e) / 0.008;
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5;
		float h = ss_hash12(cell + vec2(11.0, 7.0));
		if (h > 0.72) {
			vec2 o = vec2(ss_hash12(cell + 3.7), ss_hash12(cell + 9.1)) - 0.5;
			float dist = length(f - o * 0.8) * 0.008;
			far_lights += vec3(0.9, 0.92, 1.0) * ss_dot(dist, 0.9) * (h - 0.72) * 4.0 * ss_airless;
		}
	}

	// ---------- Unter dem Horizont: Brache, dann der Lichtteppich ----------
	if (d.y < 0.0) {
		float gy = ss_ground_y - 1.0;
		float tg = (eye_world.y - gy) / max(-d.y, 1e-4);
		vec3 gp = eye_world + d * tg;
		float hd = length(gp.xz - eye_world.xz);
		vec3 grd = mix(ss_ground, ss_ground * 0.45, smoothstep(0.0, 25.0, -ed));
		float gh = 1.0 - exp(-hd / 2200.0);   // Dunst zum Horizont
		grd = mix(grd, hor * air + ss_fog_floor * (1.0 - air) * 0.3, gh * (0.55 + 0.3 * air));
		col = grd;
		float kc = smoothstep(ss_carpet_from, ss_carpet_from + 120.0, hd);
		if (kc > 0.001) {
			far_lights += ss_carpet(gp, d, tg) * kc * (1.0 - gh * 0.7);
		}
	}

	// ---------- Ferne Skyline: 3 Ringe vorn nach hinten ----------
	float rem = 1.0;
	if (ed > -8.0 && ed < 22.0) {
		vec3 acc = vec3(0.0);
		for (int layer = 0; layer < 3; layer++) {
			vec3 bc;
			vec3 lt;
			vec3 bk;
			float cov = ss_ring(d, eye_world, layer, base, time, bc, lt, bk);
			lights += bk * rem;
			float cv = cov * rem;
			acc += bc * cv;
			lights += lt * cv;
			rem *= 1.0 - cov;
			if (rem < 0.01) {
				break;
			}
		}
		col = acc + col * rem;
	}
	lights += far_lights * rem;

	// ---------- Regen: senkrechte Schleier am Horizont ----------
	if (ss_rain > 0.001 && air > 0.0 && ed > -1.5 && ed < 10.0) {
		float az = atan(d.x, d.z);
		float n1 = ss_noise(vec2(az * 38.0, ed * 0.35 - time * 0.25));
		float n2 = ss_noise(vec2(az * 110.0 + 13.0, ed * 0.8 - time * 0.6));
		float veil = smoothstep(0.45, 0.9, n1 * 0.7 + n2 * 0.3) * (1.0 - smoothstep(1.0, 9.0, ed)) * smoothstep(-1.5, 0.3, ed);
		col = mix(col, col * 1.25 + vec3(0.05, 0.045, 0.07), veil * clamp(ss_rain, 0.0, 1.0) * 0.6);
	}

	return ss_lin(col) * ss_gain + lights * ss_light_gain;
}
