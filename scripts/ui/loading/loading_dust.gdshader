// loading_dust.gdshader – STAUB, DER AN DER KAMERA VORBEIZIEHT, im Zoom des Ladeschirms (scripts/ui/loading/
// loading_view.gd). Nutzerwünsche 2026-10-05/06: „beim Zoom in die Welt soll Staub an meiner Kamera vorbeirasen“, „ich
// sehe immer noch keinen vorbeiziehenden Dust“ und vor allem „ich meine Weltraum-Dust, was an mir vorbeizieht“. Ein
// eigenes Rechteck ÜBER der Kugel (loading_globe.gdshader), unter Schrift und Bildecken.
//
// EIN ECHTES 3D-FELD, KEIN BILDEFFEKT: Die Kamera fliegt entlang ihrer Blickachse durch eine Staubwolke. Jedes Korn hat
// einen Achsabstand rho, einen Winkel und eine Tiefe z; im Bild steht es bei focal · rho / z um den Fluchtpunkt (die
// Bildmitte, auf die der Sturzflug zielt). Fliegt die Kamera den Weg travel weiter, wird z kleiner: Ferne Körner kriechen
// klein am Fluchtpunkt, nahe werden groß und schnell und rasen nach außen aus dem Bild – echte Parallaxe, keine
// vergrößerte Textur. Die Schliere ist der Weg des Korns in der Belichtungszeit EXPO (von z + speed · EXPO bis z), ihre
// Länge wächst also von selbst mit dem Tempo. Ein vorbeigeflogenes Korn taucht hinten wieder auf, mit neuen Zufallswerten
// (Tiefe zyklisch über travel, je Umlauf ein neuer Würfelwurf).
//
// WARUM IM SHADER STATT GPUParticles3D IN EINEM EIGENEN SUBVIEWPORT: (1) Ein Teilchensystem übersetzt seine Pipelines beim
// ersten Zeichnen – genau beim Zoomstart, dem Moment, der ruckelfrei sein muss. Dieses Rechteck wird schon mit dem
// Ladebild gezeichnet (dust_on = 0, sofort fertig), sein Shader ist längst übersetzt. (2) Alles hängt an travel/zoom_t
// aus der Uhr von loading_view: Ein langes Bild springt an die richtige Stelle, nichts sammelt sich an oder reißt ab.
// (3) Ein Bildschirmdurchgang ohne Szene, Licht oder Schatten – einige Hundert Rechenschritte je Bildpunkt.
//
// SUCHE JE BILDPUNKT: Jede Schicht teilt den Vollkreis um den Fluchtpunkt in n Sektoren mit je EINEM Korn. Ein Korn
// bewegt sich nur radial, bleibt also in seinem Sektor – ein Bildpunkt prüft nur seinen Sektor und den näheren Nachbarn.
// Fünf Schichten feiner Staub (64–120 Sektoren) ergeben mehrere Hundert Körner zugleich.
//
// SCHICHTEN: feiner Staub; Glitzerkörner (wenige, hell, mit Funkelstern); nahe Flocken (groß, weich wie außerhalb der
// Schärfeebene, mit Farbsaum); in Atmosphäre und Wolken große weiche Fetzen (deckend statt leuchtend). Dazu einzelne
// Trümmer und Satelliten, die seitlich nah an der Kamera vorbeiziehen und beim Taumeln aufblitzen.
//
// FARBE: im All kühles Blau/Violett mit einem Hauch Fraktionsfarbe, in der Atmosphäre warmer Staub (warm), in den Wolken
// kühles Weiß (cool). Ausgabe VORMULTIPLIZIERT: Leuchten addiert (Alpha 0), Fetzen decken (Alpha > 0).
//
// AUGENSCHMAUS (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass aufwendiger“, Drehbuch in loading_view.gd), alles
// hinter Uniform-Zweigen, Vorgaben = wie vorher:
//   WARP-SCHLIEREN (hyper_on): 16 Sektoren, sehr lange Belichtung – ein, zwei lange helle Streifen je Sekunde mit weißem
//   Kern, Farbsaum quer, radialem Chroma-Saum und Flare am Kopf.
//   GLUT (ember): beim Eintritt zwei Schichten ganz warm und lang belichtet – orange-weiße Funken reißen nach außen.
//   ZU VIEL STAUB IN DEN WOLKEN (Nutzer: „in den Wolken ist ZU VIEL Dust“): der feine Staub hängt an fine_on (in der Decke
//   0 – die fünf Schichten kosten dort nichts), Glitzer und Fetzen haben eigene Belegungen (glint_occ, wisp_occ) und die
//   Fetzen eine Deckungsgrenze (wisp_cap).
//   HELD-SATELLIT (hero_*): ein naher Satellit zieht vorbei – Rumpf mit Goldfolie, zwei Solarflügel mit Zellraster, rotes
//   Positionslicht, Sonnenblitz an der Kante; mit hero_blur verschwimmt er zur großen Unschärfescheibe mit hellem Rand
//   und Farbsaum (Schärfeverlagerung auf die Kugel).
//   EINTRITTSPLASMA (entry): log-polares Rauschen, das mit plasma_travel nach außen strömt, als Ring vom Bildrand her –
//   außen violett-rosa (Stickstoff), dann orange, innen ein weißglühender Saum mit Zungen; die Mitte bleibt frei.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform vec2 rect_size = vec2(1152.0, 648.0);
uniform vec4 tint : source_color = vec4(0.3, 0.95, 1.0, 1.0);
uniform float dust_on = 0.0;            // 0 = nichts (Ladebild, Übergabe der Kamerafahrt)
uniform float travel = 0.0;             // zurückgelegter Weg durch das Feld (Feldeinheiten)
uniform float speed = 0.0;              // Tempo (Feldeinheiten/s) – Länge der Schlieren
uniform float density = 0.55;           // Anteil belegter Plätze 0..1
uniform float warm = 0.0;               // Atmosphäre: warmer Staub …
uniform float cool = 0.0;               // … Wolken: kühles Weiß
uniform float wisp_on = 0.0;            // große weiche Wolkenfetzen
uniform float roll = 0.0;               // Kamera rollt wie die Kugel (loading_globe: g = rot2(g, roll))
uniform float focal = 580.0;            // Brennweite (px)
uniform float zoom_t = 0.0;             // Sekunden seit begin_zoom: Bahnen der Trümmer
uniform float debris_on = 0.0;
// --- Augenschmaus (siehe Kopf) ---------------------------------------------------------------------------------------
uniform float fine_on = 1.0;            // feiner Staub (fünf Schichten)
uniform float gain = 1.0;               // Helligkeit des Leuchtstaubs
uniform float ember = 0.0;              // Glut beim Eintritt 0..1
uniform float hyper_on = 0.0;           // Warp-Schlieren 0..1
uniform float glint_occ = -1.0;         // Belegung der Glitzerkörner (< 0 = nach density)
uniform float flake_on = 1.0;           // nahe Flocken 0..1
uniform float wisp_occ = 0.75;          // Belegung der Fetzen
uniform float wisp_cap = 0.85;          // höchste Deckung der Fetzen
uniform float hero_on = 0.0;            // Held-Satellit 0..1
uniform vec2 hero_at = vec2(0.0);       // seine Mitte (px ab Bildmitte, y nach oben, ohne Rollen)
uniform float hero_size = 60.0;         // halbe Spannweite (px)
uniform float hero_rot = 0.0;           // Lage im Bild (rad)
uniform float hero_blur = 0.0;          // 0 scharf, 1 Unschärfescheibe
uniform float hero_glint = 0.0;         // Sonnenblitz an der Kante 0..1
uniform float entry = 0.0;              // Eintrittsplasma 0..1
uniform float plasma_travel = 0.0;      // Weg des Plasmas (strömt nach außen)

const float ZN = 0.14;                  // Tiefe, in der ein Korn an der Kamera vorbei ist (Feldeinheiten)
const float ZF = 6.0;                   // hier taucht es auf
const float EXPO = 0.075;               // Belichtungszeit der Schliere (s)
const int DUST_LAYERS = 5;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

// Abstand längs der Schliere: 0 zwischen Schwanz rt und Kopf rh, sonst bis zum näheren Ende
float along_at(float r, float rh, float rt) {
	return r > rh ? r - rh : (r < rt ? rt - r : 0.0);
}

// Abstand des Punkts p zur Strecke a–b
float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
	return length(pa - ba * h);
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Wertrauschen, in x mit der Periode per (ganze Zahl) – Winkel ohne Naht bei ±π
float vnoise_px(vec2 x, float per) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float i0 = mod(i.x, per);
	float i1 = mod(i.x + 1.0, per);
	float a = hash12(vec2(i0, i.y));
	float b = hash12(vec2(i1, i.y));
	float c = hash12(vec2(i0, i.y + 1.0));
	float d = hash12(vec2(i1, i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Vier Oktaven davon – jede Oktave verdoppelt auch die Periode, so bleibt die Summe nahtlos
float pfbm(vec2 x, float per) {
	float v = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise_px(x, per);
		norm += amp;
		x = x * 2.0 + vec2(0.0, 1.7);
		per *= 2.0;
		amp *= 0.5;
	}
	return v / norm;
}

// Ein Korn im Sektor k (ungewickelt, gehasht wird k mod n) der Schicht lid. pr/pa = Bildpunkt in Polarkoordinaten um den
// Fluchtpunkt (px, rad), sp = derselbe kartesisch. kind: 0 Staub, 1 Glitzerkorn, 2 nahe Flocke, 3 Fetzen (deckend),
// 4 Warp-Schliere. wm = Wärme der Farbe (Glut: 1). Rückgabe: rgb (Leuchten bzw. vormultipliziert) und a (nur Fetzen).
vec4 grain(vec2 sp, float pr, float pa, float k, float n, float lid, float sw, float rho0, float rho1, float occ,
		float expo, int kind, float wm) {
	float kk = mod(k, n);
	float phase = hash12(vec2(kk, lid * 7.13 + 1.7));
	float u = phase - travel / (ZF - ZN);
	float cyc = floor(u);
	float z = ZN + (ZF - ZN) * (u - cyc);
	vec2 cid = vec2(kk + lid * 131.0, cyc * 1.37);
	if (hash12(cid + 0.37) > occ) {
		return vec4(0.0);
	}
	float r2 = hash12(cid + 11.1);
	float r3 = hash12(cid + 23.7);
	float r4 = hash12(cid + 41.3);
	float th = (k + 0.18 + 0.64 * r2) / n * TAU;
	float rho = mix(rho0, rho1, sqrt(r3));
	float rh = focal * rho / z;                         // Kopf: jetzt
	float rt = focal * rho / (z + speed * expo);        // Schwanz: vor expo Sekunden (weiter weg = näher am Fluchtpunkt)
	float sz_true = focal * sw / z;
	float sz = max(sz_true, 0.7);
	float dperp = pr * sin(pa - th);
	float al = along_at(pr, rh, rt);
	float d = length(vec2(dperp, al));
	float len = max(rh - rt, 1e-3);
	float s = clamp((pr - rt) / len, 0.0, 1.0);
	// Kopf hell, Schwanz verglüht; lange Schlieren etwas dunkler (Bewegungsunschärfe verteilt das Licht), aber nie unsichtbar
	float body = mix(0.12, 1.0, s * s) * mix(0.42, 1.0, sz / (sz + 0.25 * len));
	float fade = smoothstep(ZF, ZF * 0.7, z) * smoothstep(ZN, ZN + 0.3, z);
	vec3 space = mix(vec3(0.55, 0.68, 1.0), vec3(0.80, 0.62, 1.0), r4);
	space = mix(space, tint.rgb, 0.22);
	vec3 dusty = mix(vec3(1.0, 0.70, 0.42), vec3(1.0, 0.86, 0.64), r4);
	vec3 col = mix(mix(space, dusty, wm), vec3(0.80, 0.88, 1.0), cool);
	if (kind == 0) {
		// ferne Körner bleiben als feine Pünktchen sichtbar (kriechen langsam am Fluchtpunkt) – auch sie sind Staub
		float amp = clamp(sz_true / 0.7, 0.32, 1.0) * fade * body;
		return vec4(col * exp(-d * d / (sz * sz)) * amp * 0.95, 0.0);
	}
	if (kind == 1) {
		// Glitzerkorn: hell, weißlich, mit Funkelstern um den Kopf, der beim Taumeln aufblitzt
		vec2 q = sp - vec2(cos(th), sin(th)) * rh;
		float tw = pow(0.5 + 0.5 * sin(TIME * (4.0 + 7.0 * r4) + r2 * 50.0), 4.0);
		float spike = sz * (4.0 + 7.0 * tw);
		float star = exp(-abs(q.y) / 0.6) * exp(-abs(q.x) / spike) + exp(-abs(q.x) / 0.6) * exp(-abs(q.y) / spike);
		float amp = clamp(sz_true / 0.7, 0.3, 1.0) * fade;
		vec3 c = mix(col, vec3(1.0), 0.65);
		return vec4(c * (exp(-d * d / (sz * sz)) * body * 2.2 + star * (0.25 + 0.9 * tw)) * amp, 0.0);
	}
	if (kind == 2) {
		// Nahe Flocke: groß und weich (außerhalb der Schärfe), heller Rand wie ein Unschärfescheibchen, Farbsaum radial
		float dr = length(vec2(dperp, along_at(pr - 0.12 * sz, rh, rt)));
		float db = length(vec2(dperp, along_at(pr + 0.12 * sz, rh, rt)));
		vec3 dd = vec3(dr, d, db) / sz;
		vec3 disc = (1.0 - smoothstep(0.7, 1.05, dd)) * 0.55 + exp(-dd * dd * 1.6) * 0.45;
		float amp = clamp(4.5 / sz, 0.1, 0.55) * fade * (1.0 - smoothstep(70.0, 140.0, sz)) * mix(0.5, 1.0, body);
		return vec4(col * disc * amp, 0.0);
	}
	if (kind == 4) {
		// WARP-SCHLIERE: weißer Kern, Farbsaum quer, radialer Chroma-Saum (Rot außen, Blau innen), Flare am Kopf. Nur
		// lange Schlieren zeigen sich – das sind die nahen, schnellen Körner, ein, zwei je Sekunde.
		float vis = fade * smoothstep(12.0, 60.0, len);
		if (vis <= 0.001) {
			return vec4(0.0);
		}
		float wc = 0.55 + 0.4 * clamp(sz / 2.0, 0.0, 1.0);
		float core = exp(-dperp * dperp / (wc * wc));
		float fringe = exp(-dperp * dperp / 10.0);
		float ar = along_at(pr - 2.5, rh, rt);
		float ab = along_at(pr + 2.5, rh, rt);
		vec3 chroma = vec3(exp(-ar * ar / 6.0), exp(-al * al / 6.0), exp(-ab * ab / 6.0));
		vec2 hq = rot2(sp - vec2(cos(th), sin(th)) * rh, -th);
		float flare = exp(-length(hq) / (2.0 + sz)) * 1.4 + exp(-abs(hq.y) / 0.8) * exp(-abs(hq.x) / (16.0 + sz * 5.0)) * 0.7;
		float hb = mix(0.35, 1.0, s * s);
		vec3 c = vec3(1.0) * core * hb * 1.7 + mix(tint.rgb, vec3(0.78, 0.62, 1.0), 0.45) * fringe * hb * 0.5;
		return vec4((c * chroma + vec3(1.0, 0.96, 0.92) * flare) * vis, 0.0);
	}
	// Fetzen: groß, weich, deckend – hell (beschienen) oder blaugrau (Schatten); ziehen lang
	float a = exp(-d * d / (sz * sz) * 0.8) * mix(0.55, 1.0, s) * fade * 0.34;
	vec3 c = mix(vec3(0.56, 0.62, 0.74), vec3(0.95, 0.97, 1.0), r4);
	c = mix(c, mix(c, vec3(1.0, 0.82, 0.62), 0.35), warm);
	return vec4(c * a, a);
}

// Eine ganze Schicht: Sektor des Bildpunkts und der nähere Nachbar
vec4 layer(vec2 sp, float pr, float pa, float n, float lid, float sw, float rho0, float rho1, float occ, float expo,
		int kind, float wm) {
	float sec = pa / TAU * n;
	float k = floor(sec);
	float k2 = k + (sec - k < 0.5 ? -1.0 : 1.0);
	return grain(sp, pr, pa, k, n, lid, sw, rho0, rho1, occ, expo, kind, wm)
		+ grain(sp, pr, pa, k2, n, lid, sw, rho0, rho1, occ, expo, kind, wm);
}

// Fahrplan der Trümmer: Beginn und Dauer je Körper (s ab begin_zoom). Bewusst NICHT zwischen 1,7 und 2,25 s – da zieht der
// Held-Satellit vorbei, und neben ihm soll nichts anderes blitzen.
vec2 debris_slot(int i) {
	if (i == 0) {
		return vec2(0.25, 0.9);
	}
	if (i == 1) {
		return vec2(0.8, 0.8);
	}
	if (i == 2) {
		return vec2(1.15, 0.52);
	}
	if (i == 3) {
		return vec2(2.3, 0.85);
	}
	if (i == 4) {
		return vec2(2.8, 0.8);
	}
	return vec2(3.25, 0.9);
}

// TRÜMMER UND SATELLITEN: wenige Körper auf eigener Bahn (nicht radial) – aus der Tiefe nahe der Achse seitlich nah an der
// Kamera vorbei, mit kurzem Schweif; ihre Flächen blitzen beim Taumeln im Sonnenlicht auf
vec3 debris(vec2 sp) {
	vec3 acc = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		vec2 slot = debris_slot(i);
		float u = (zoom_t - slot.x) / slot.y;
		if (u <= 0.0 || u >= 1.0) {
			continue;
		}
		float a = hash12(vec2(fi, 7.9)) * TAU;
		vec2 dir = vec2(cos(a), sin(a));
		vec2 side = vec2(-dir.y, dir.x);
		vec2 xy0 = dir * (0.08 + 0.1 * hash12(vec2(fi, 9.3)));
		vec2 xy1 = dir * (0.45 + 0.35 * hash12(vec2(fi, 11.9))) + side * (hash12(vec2(fi, 13.3)) - 0.5) * 0.7;
		float up = max(u - 0.07, 0.0);
		float z = mix(3.8, 0.32, u);
		float zp = mix(3.8, 0.32, up);
		vec2 s_now = focal * mix(xy0, xy1, u) / z;
		vec2 s_prev = focal * mix(xy0, xy1, up) / zp;
		float d = seg_dist(sp, s_prev, s_now);
		float sz = max(focal * 0.004 / z, 0.9);
		float hd = length(sp - s_now);
		float flash = pow(abs(sin(u * (12.0 + 9.0 * hash12(vec2(fi, 15.1))) + fi * 2.3)), 18.0);
		vec2 q = sp - s_now;
		float spike = sz * (5.0 + 16.0 * flash);
		float star = exp(-abs(q.y) / 0.8) * exp(-abs(q.x) / spike) + exp(-abs(q.x) / 0.8) * exp(-abs(q.y) / spike);
		float fade = smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.82, 1.0, u));
		vec3 c = mix(vec3(0.85, 0.9, 1.0), tint.rgb, 0.25);
		acc += c * (exp(-d * d / (sz * sz)) * 0.55 + exp(-hd * hd / (sz * sz)) * 0.8 + exp(-hd / (sz * 4.0)) * 0.12
			+ star * flash * 1.3) * fade;
	}
	return acc * debris_on;
}

// HELD-SATELLIT (siehe Kopf). spu = Bildpunkt ab Bildmitte (y oben, ohne Rollen). Scharf: deckender Körper (Rumpf in
// Goldfolie, Ausleger, Schüssel, zwei Flügel mit Zellraster) mit Lichtkante zur Sonne, Glanzblitz, rotem Positionslicht.
// Unscharf: leuchtende Scheibe mit hellem Rand (Bokeh) und Farbsaum, kaum deckend. Ausgabe vormultipliziert.
vec4 hero(vec2 spu) {
	vec2 rel = spu - hero_at;
	float ps = 1.0 / max(hero_size, 1.0);            // ein Bildpunkt in Satelliten-Einheiten
	vec2 q = rot2(rel, -hero_rot) * ps;
	float d_bus = sd_box(q, vec2(0.13, 0.10)) - 0.012;
	float d_arm = sd_box(q, vec2(0.32, 0.013));
	float d_wing = min(sd_box(q - vec2(0.63, 0.0), vec2(0.33, 0.115)), sd_box(q + vec2(0.63, 0.0), vec2(0.33, 0.115)));
	float d_dish = length(q - vec2(0.0, 0.15)) - 0.065;
	float d_body = min(min(d_bus, d_arm), d_dish);
	float d = min(d_body, d_wing);
	float blur = clamp(hero_blur, 0.0, 1.0);
	float ew = mix(0.9, 40.0, blur) * ps;
	// scharfe Ansicht
	float shape = 1.0 - smoothstep(-ew, ew, d);
	vec2 sun2 = rot2(normalize(vec2(0.82, 0.57)), -hero_rot);   // Sonne oben rechts, in Satelliten-Lage
	float cx = abs(fract((abs(q.x) - 0.30) * 10.0) - 0.5);
	float cy = abs(fract(q.y * 4.35 + 0.5) - 0.5);
	float cell_line = 1.0 - smoothstep(0.0, 0.16 + ps * 10.0, min(cx, cy * 2.3));
	vec3 wing_c = mix(vec3(0.04, 0.06, 0.18), vec3(0.20, 0.30, 0.62), cell_line * 0.7);
	wing_c += vec3(0.30, 0.42, 0.85) * pow(clamp(0.5 + 0.5 * dot(normalize(q + vec2(0.0, 0.4)), sun2), 0.0, 1.0), 6.0) * 0.5;
	float foil = hash12(floor(q * 46.0)) * 0.35 + 0.65;
	vec3 bus_c = vec3(0.92, 0.70, 0.30) * foil * (0.45 + 0.55 * clamp(0.5 + 0.8 * dot(normalize(q + 1e-4), sun2), 0.0, 1.0));
	vec3 c = d_wing < d_body ? wing_c : bus_c;
	// Lichtkante zur Sonne: die Kante, deren Außenseite zur Sonne zeigt
	float edge = exp(-abs(d) / (1.4 * ps)) * smoothstep(-0.2, 0.8, dot(normalize(q + 1e-4), sun2));
	c += vec3(1.0, 0.95, 0.85) * edge * (0.7 + 2.2 * hero_glint);
	float glint = hero_glint * exp(-length(q - sun2 * 0.18) / (3.0 * ps)) * 2.5;
	vec3 sharp_rgb = c * shape + vec3(1.0, 0.97, 0.9) * glint;
	// Positionslicht am linken Flügelende, blinkt
	float nl = length(q - vec2(-0.97, 0.0)) / ps;
	float blink = step(fract(TIME * 1.3), 0.16);
	sharp_rgb += vec3(1.0, 0.16, 0.10) * (exp(-nl * nl / 5.0) * 2.4 + exp(-nl / 7.0) * 0.5) * blink;
	float sharp_a = shape * 0.97;
	// unscharf: Scheibe mit hellem Rand, Farbsaum (Rot außen, Blau innen)
	float rb = 0.9;
	vec3 db = vec3(length(q * 0.975), length(q), length(q * 1.025)) - rb;
	vec3 disc = 1.0 - smoothstep(-ew, ew, db);
	float rim = smoothstep(-0.35, 0.0, db.y);
	vec3 bokeh_rgb = mix(vec3(0.88, 0.84, 1.0), tint.rgb, 0.2) * disc * (0.16 + 0.42 * rim);
	float bokeh_a = 0.12 * disc.y;
	return vec4(mix(sharp_rgb, bokeh_rgb, blur), mix(sharp_a, bokeh_a, blur)) * hero_on;
}

// EINTRITTSPLASMA (siehe Kopf). spu = Bildpunkt ab Mitte. Leuchten (additiv).
vec3 plasma(vec2 spu) {
	float r = length(spu) / rect_size.y;               // Bildhöhen ab Mitte
	float a = atan(spu.y, spu.x);
	float lr = log(r + 0.02);
	vec2 q = vec2(a / TAU * 14.0, lr * 3.2 - plasma_travel * 1.4);
	float n = pfbm(q, 14.0);
	float n2 = pfbm(vec2(q.x * 3.0, q.y * 0.45 + 7.0), 42.0);
	float inner = 0.57 - 0.14 * n;                     // Zungen fransen nach innen aus
	float body = smoothstep(inner, inner + 0.24, r);
	float rim = exp(-pow((r - inner - 0.035) / 0.03, 2.0)) * smoothstep(0.35, 0.75, n);
	vec3 c = mix(vec3(1.0, 0.50, 0.15), vec3(0.80, 0.30, 0.95), smoothstep(0.66, 1.02, r));
	c = mix(c, vec3(1.0, 0.95, 0.88), rim);
	float tongues = pow(n2, 2.2) * 1.5;
	return c * (body * (0.22 + 0.7 * n + tongues) * 0.85 + rim * 1.5);
}

void fragment() {
	vec4 outc = vec4(0.0);
	vec2 spu = (UV - 0.5) * rect_size;
	spu.y = -spu.y;
	if (dust_on > 0.001) {
		vec2 sp = rot2(spu, roll);
		float pr = max(length(sp), 1e-3);
		float pa = atan(sp.y, sp.x);
		vec3 glow = vec3(0.0);
		if (fine_on > 0.001) {
			for (int i = 0; i < DUST_LAYERS; i++) {
				float fi = float(i);
				glow += layer(sp, pr, pa, 64.0 + fi * 14.0, fi, 0.0016 + 0.0004 * fi, 0.03, 1.3, density, EXPO, 0,
					warm).rgb * fine_on;
			}
		}
		if (ember > 0.001) {
			glow += layer(sp, pr, pa, 52.0, 11.0, 0.0024, 0.05, 1.3, 0.25, 0.12, 0, 1.0).rgb * ember * 1.5;
			glow += layer(sp, pr, pa, 76.0, 12.0, 0.0019, 0.05, 1.3, 0.25, 0.12, 0, 1.0).rgb * ember * 1.5;
		}
		float gocc = glint_occ >= 0.0 ? glint_occ : 0.35 + 0.4 * density;
		glow += layer(sp, pr, pa, 18.0, 7.0, 0.0022, 0.06, 1.2, gocc, EXPO, 1, warm).rgb;
		if (flake_on > 0.001) {
			glow += layer(sp, pr, pa, 10.0, 8.0, 0.012, 0.3, 1.3, 0.3 + 0.35 * density, EXPO, 2, warm).rgb * flake_on;
		}
		if (hyper_on > 0.001) {
			glow += layer(sp, pr, pa, 16.0, 13.0, 0.0026, 0.08, 1.25, 0.6, EXPO * 3.5, 4, warm).rgb * hyper_on;
		}
		glow += debris(sp);
		glow *= gain;
		vec4 over = vec4(0.0);
		if (wisp_on > 0.001) {
			over = layer(sp, pr, pa, 9.0, 9.0, 0.07, 0.35, 1.4, wisp_occ, EXPO * 2.2, 3, warm) * wisp_on;
			if (over.a > wisp_cap) {
				over *= wisp_cap / over.a;
			}
		}
		outc = vec4(glow * (1.0 - 0.5 * over.a) + over.rgb, over.a) * dust_on;
	}
	if (entry > 0.001) {
		outc.rgb += plasma(spu) * entry;
	}
	if (hero_on > 0.001) {
		vec4 hc = hero(spu);
		outc = vec4(hc.rgb + outc.rgb * (1.0 - hc.a), hc.a + outc.a * (1.0 - hc.a));
	}
	COLOR = outc * COLOR.a;
}
