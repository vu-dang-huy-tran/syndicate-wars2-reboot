// landmark_arena_floor.gdshader – Boden der KAMPFARENA (scripts/world/landmarks/stadium.gd).
// Alles prozedural: Untergrund, Käfig, Kampfspuren, Gefahrenring. Der BODEN ist das Wahrzeichen – aus 70 Metern
// muss die Arena als zwei gestaffelte Flächen plus Käfigband lesen, nicht als schwarzes Loch:
//   Kampffeld    – die Sechseckfläche im Käfig ist die hellste, wärmste Fläche des Bildes (glutiger Sand, vom
//                  Flutlicht gebadet). Vier weiche Pfützen sind eingebacken, genau dort, wo die Masten zielen.
//   Gefahrenring – kühler, mittelheller Beton rings um den Käfig: kalt gegen das warme Feld, damit sich die zwei
//                  Zonen farblich trennen. Darauf Warnschraffur, sechs Nummernfelder und Gitterroste.
//   Käfig        – ein großes Sechseck (flache Seiten nach ±z, Ecken nach ±x) mit kräftiger Leuchtkante, Pfosten-
//                  takt und Eckpfosten; beidseits eine dunkle Bandenspur.
//   Spuren       – wenige, große Makroformen an FESTEN Plätzen (alles unter 1,5 m verschwindet in der halben
//                  Auflösung, und bei drei Formen entscheidet die Komposition, nicht der Zufall): drei Blutlachen
//                  mit harter Außenkante und je einer Schleifspur Richtung Tor (+x/+z), eine Öllache, eine
//                  Brandellipse von ~3 m, ein hellgrauer Scheuerkreis bei r ≈ 2,1 m, dazu Einschlagkrater.
// UV = lokale Position (x, z) in Metern, Ursprung = Arenamitte (UV.y ist die z-Achse!).
// NORMAL wird aus einer Steigung in der xz-Ebene aufgebaut – der Shader setzt eine WAAGERECHTE Fläche voraus.
// EMISSION nur für Käfigkante, Markierungen und das Grundleuchten des Feldes: das Band liegt bei ~1.71, das Feld
// bei höchstens ~1.32, damit nach dem Tonemapping (AgX) nichts zu Weiß ausbrennt (Glow-Schwelle 1.6).
shader_type spatial;
render_mode cull_back, specular_toon;  // weiches Licht (Config.TOON_DIFFUSE = false)

uniform vec2 field_radius = vec2(12.6, 8.6);  // Halbachsen des Innenraums (bis zur Bande)
uniform float cage_radius = 7.0;              // Eckradius des Sechseck-Käfigs; <= 0 => aus field_radius abgeleitet
uniform float cage_width = 0.78;              // Breite der leuchtenden Käfigkante (überlebt Zoom 70)
uniform float post_spacing = 1.35;            // Pfostenabstand entlang der Käfigkante
uniform float line_width = 0.26;              // Breite der gemalten Markierungen (Rahmen, Striche)
uniform float emblem_size = 2.9;              // Radius des Emblems in der Arenamitte
uniform float glow = 1.85;                    // Grundleuchten des Kampffeldes (Spitze etwa 1.32 EMISSION)
uniform float cage_glow = 1.40;               // Energie der Käfigkante (Spitze 1.71 – gleichauf mit glow.cage 1.8)
uniform float mark_glow = 0.80;               // Energie der Warnschraffur und Zonenfelder (nie über 1.0)
uniform float flicker = 0.07;                 // sehr dezentes Zucken der Käfigkante
uniform float grain_bump = 0.55;              // Stärke der Körnung in der Normale
uniform float albedo_scale = 1.00;            // gemessen zu dunkel: die vier Flutlichter tragen den Boden nicht
uniform vec2 pool_at = vec2(4.5, 2.5);        // Zielpunkte der vier Flutlichtmasten (stadium.gd _build_mast)
uniform float pool_radius = 6.4;              // Halbachse einer Lichtpfütze (Rand mit ~2,5 m Verlauf)
uniform float pool_gain = 0.52;               // Helligkeitsgewinn in der Pfütze (Mitte etwa +50 %)
uniform vec3 sand_color : source_color = vec3(0.095, 0.074, 0.062);   // Untergrund
uniform vec3 floor_color : source_color = vec3(0.615, 0.455, 0.305);  // Kampffeld: warmer, glutiger Sand (erdig, nicht Strand)
uniform vec3 apron_color : source_color = vec3(0.360, 0.350, 0.385);  // Gefahrenring: kühler Beton
uniform vec3 cage_color : source_color = vec3(1.0, 0.12, 0.16);       // Blutrot der Käfigkante
uniform vec3 blood_color : source_color = vec3(0.215, 0.038, 0.040);  // Blutlachen: klar dunkler als das helle
                                                                      // Kampffeld, sonst haben sie keine Kante
uniform vec3 oil_color : source_color = vec3(0.035, 0.032, 0.040);    // Öl-/Brandlachen
uniform vec3 hazard_color : source_color = vec3(0.80, 0.52, 0.10);    // Warnschraffur
uniform vec3 mark_color : source_color = vec3(0.56, 0.53, 0.46);      // Zonenfelder, Startmarkierungen, Scheuerkreis
uniform vec3 emblem_color : source_color = vec3(0.34, 0.21, 0.175);   // mattes Emblem, kein Leuchten

const float HEX_TAN30 = 0.57735027;                        // halbe Kantenlänge / Apothem
const float HEX_COS30 = 0.8660254;                         // Apothem / Eckradius
const vec2 HEX_FOLD = vec2(-0.8660254, 0.5);               // Spiegelachse für die Sechseck-Faltung
const float SECTOR = 1.04719755;                           // 60° – ein Sechseck-Sektor
const vec2 GATE_DIR = vec2(0.866, 0.5);                    // Richtung zum Tor (Kante 0 des Käfigs, zur Kamera)


float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash22(vec2 p) {
	return vec2(hash21(p), hash21(p + vec2(17.31, 5.77)));
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

/// Drei Oktaven, Mittelwert etwa 0.44, Maximum etwa 0.88
float fbm(vec2 p) {
	float v = noise21(p) * 0.5;
	v += noise21(p * 2.03 + vec2(3.1, 7.7)) * 0.25;
	v += noise21(p * 4.11 + vec2(9.3, 1.9)) * 0.125;
	return v;
}

/// In eine Richtung gestrecktes Rauschen – ergibt Schleif- und Schleppspuren
float smear(vec2 p, float ang, float stretch, float scale) {
	vec2 r = vec2(cos(ang), sin(ang));
	return fbm(vec2(dot(p, r) / stretch, dot(p, vec2(-r.y, r.x))) * scale);
}

/// Weiche Ellipse um center, radius = Halbachsen; fade = Breite des Randverlaufs (Anteil des Radius).
float blob(vec2 p, vec2 center, vec2 radius, float fade) {
	return 1.0 - smoothstep(1.0 - fade, 1.0, length((p - center) / radius));
}

/// Sechseck mit flachen Seiten bei ±y (Ecken bei ±x), apothem = Abstand Mitte -> Kantenmitte.
/// Rückgabe: x = vorzeichenbehafteter Abstand (< 0 innen), y = Lauflänge entlang der Kante
/// (0 = Kantenmitte, ±0.5 * Eckradius = Ecke; alle sechs Seiten werden aufeinander gefaltet).
vec2 hex_field(vec2 p, float apothem) {
	vec2 q = abs(p);
	q -= 2.0 * min(dot(HEX_FOLD, q), 0.0) * HEX_FOLD;
	float along = q.x;
	q -= vec2(clamp(q.x, -HEX_TAN30 * apothem, HEX_TAN30 * apothem), apothem);
	return vec2(length(q) * sign(q.y), along);
}

/// Lache mit harter, unregelmäßiger Außenkante; radius = Halbachsen in Metern, seed verschiebt das Randrauschen.
float lake(vec2 p, vec2 center, vec2 radius, float seed) {
	vec2 d = p - center;
	float dist = length(d / radius) + (fbm(d * 0.9 + vec2(seed, seed * 1.7)) - 0.44) * 0.30;
	return 1.0 - smoothstep(0.88, 1.0, dist);
}

/// Schleifspur aus einer Lache heraus, Richtung Tor: len Meter lang, w Meter breit, nach hinten auslaufend.
float trail(vec2 p, vec2 center, float len, float w, float seed) {
	vec2 d = p - center;
	float u = dot(d, GATE_DIR);
	float v = dot(d, vec2(-GATE_DIR.y, GATE_DIR.x));
	float body = step(0.0, u) * (1.0 - smoothstep(0.3 * len, len, u))
		* (1.0 - smoothstep(0.30 * w, 0.5 * w, abs(v)));
	return body * smoothstep(0.30, 0.55, fbm(vec2(u * 1.3, v * 2.6) + vec2(seed, seed)));
}

/// Einschlagkrater mit Randwulst und Rußring; schreibt das Höhenprofil in slope.
/// Rückgabe: x = Grube, y = Randwulst, z = Ruß
vec3 impacts(vec2 p, float gate, inout vec2 slope) {
	vec3 acc = vec3(0.0);
	if (gate < 0.01) {
		return acc;
	}
	vec2 cell = floor(p / 5.6);
	for (int ox = -1; ox <= 1; ox++) {
		for (int oy = -1; oy <= 1; oy++) {
			vec2 c = cell + vec2(float(ox), float(oy));
			float seed = hash21(c * 2.71 + vec2(5.3, 1.7));
			if (seed > 0.5) {
				continue;
			}
			vec2 center = (c + 0.2 + 0.6 * hash22(c + vec2(11.7, 3.3))) * 5.6;
			vec2 d = p - center;
			float dist = max(length(d), 0.0001);
			float rad = 0.8 + seed * 1.3;
			float t = dist / rad;
			acc.x += 1.0 - smoothstep(0.5, 0.95, t);                  // Grube
			acc.y += 1.0 - smoothstep(0.12, 0.45, abs(t - 0.95));     // Randwulst
			// Rußring / Brandfleck, deutlich weiter als der Krater selbst
			float soot = 1.0 - smoothstep(0.7, 1.9, t + (fbm(d * 1.1 + c) - 0.44) * 0.5);
			acc.z += soot * step(seed, 0.28);
			// Höhe h(t) = -0.05 * exp(-3t²) + 0.05 * exp(-18(t-0.95)²), radiale Ableitung
			float rim = t - 0.95;
			float dh = 0.3 * t * exp(-3.0 * t * t) - 1.8 * rim * exp(-18.0 * rim * rim);
			slope += (d / dist) * dh * gate / rad;
		}
	}
	return clamp(acc, 0.0, 1.0) * gate;
}

/// Eine Klinge des Emblems, normierte Koordinaten (Klinge zeigt nach +y)
float blade(vec2 q, float len, float w) {
	float t = clamp((q.y + len) / (2.0 * len), 0.0, 1.0);          // 0 = Griffende, 1 = Spitze
	float width = w * (0.3 + 0.7 * (1.0 - smoothstep(0.66, 1.0, t)));
	float body = step(abs(q.x), width) * step(abs(q.y), len);
	float guard = step(abs(q.x), w * 3.4) * step(abs(q.y + len * 0.7), w * 0.85);
	float grip = step(abs(q.x), w * 1.2) * step(abs(q.y + len * 0.86), len * 0.14);
	return clamp(body + guard + grip, 0.0, 1.0);
}

/// Emblem in der Arenamitte: zwei gekreuzte Klingen in einem Ring mit Zahnkranz
float emblem(vec2 p, float size) {
	vec2 q = p / max(size, 0.1);
	float ca = cos(0.6108652);  // 35°
	float sa = sin(0.6108652);
	vec2 b1 = vec2(dot(q, vec2(ca, -sa)), dot(q, vec2(sa, ca)));
	vec2 b2 = vec2(dot(q, vec2(ca, sa)), dot(q, vec2(-sa, ca)));
	float blades = max(blade(b1, 0.9, 0.095), blade(b2, 0.9, 0.095));
	float r = length(q);
	float ring = step(abs(r - 1.0), 0.04);
	return clamp(blades + ring, 0.0, 1.0);
}


void fragment() {
	vec2 p = UV;
	float cage_r = cage_radius > 0.0 ? cage_radius : min(field_radius.x, field_radius.y) * 0.81;
	float apothem = cage_r * HEX_COS30;
	vec2 hx = hex_field(p, apothem);
	float d = hx.x;                          // < 0 innerhalb des Käfigs
	float ad = abs(d);
	float along = hx.y;
	float ring = length(p / field_radius);   // 0 Mitte ... 1 Bande

	// ---- Untergrund: verdichteter, dunkler Sand/Beton ----
	float grain = fbm(p * 3.4);
	float patch = fbm(p * 0.55 + vec2(12.7, 4.3));
	vec2 slope = vec2(0.0);
	float b0 = noise21(p * 5.5);
	slope += vec2(noise21(p * 5.5 + vec2(0.12, 0.0)) - b0, noise21(p * 5.5 + vec2(0.0, 0.12)) - b0) * grain_bump;

	vec3 col = sand_color * (0.70 + 0.60 * grain);
	col = mix(col, sand_color * 1.45, smoothstep(0.52, 0.88, patch) * 0.65);  // fleckige Verfärbungen
	float rough = 0.95;
	vec3 emission = vec3(0.0);

	// ---- Außenring: kühler Beton, wird Richtung Bande dunkler ----
	float outer = smoothstep(0.0, 0.3, d);
	col = mix(col, apron_color * (0.80 + 0.40 * grain), outer * 0.92);
	col *= 1.0 - smoothstep(0.90, 1.0, ring) * 0.35;   // Rinne am Bandenfuß

	// ---- Kampffeld: warmer, ausgetretener Sand. Körnung bewusst flach, damit es als FLÄCHE liest ----
	float inner = 1.0 - outer;
	float wear = smoothstep(0.08, 0.7, clamp(-d / max(apothem, 0.01), 0.0, 1.0));
	vec3 fight = floor_color * (0.88 + 0.24 * grain);
	col = mix(col, fight, inner * (0.62 + 0.38 * wear));

	// ---- Vier Flutlichtpfützen: dort zielen die Masten. Sie geben dem Feld die Tiefenstaffelung, die vier
	//      Spots allein nicht schaffen, und reichen ein Stück auf den Gefahrenring hinaus. ----
	float pool = 0.0;
	for (int sx = -1; sx <= 1; sx += 2) {
		for (int sz = -1; sz <= 1; sz += 2) {
			vec2 c = vec2(float(sx) * pool_at.x, float(sz) * pool_at.y);
			pool += blob(p, c, vec2(pool_radius * 1.15, pool_radius), 0.7);
		}
	}
	pool = clamp(pool, 0.0, 1.0);
	col *= 1.0 + pool_gain * pool;

	// Schleifspuren: in zwei Richtungen gestrecktes Rauschen, hell freigescheuert (Makroformen ab 1,5 m)
	float drag = max(smoothstep(0.48, 0.66, smear(p, 0.52, 9.0, 0.45)),
		smoothstep(0.52, 0.70, smear(p + vec2(7.3, 2.1), 2.25, 7.0, 0.55)));
	col = mix(col, floor_color * 1.30, inner * drag * 0.6);
	rough = mix(rough, 0.86, inner * drag);
	slope += vec2(0.0, drag * 0.12 - 0.06) * inner;

	// Scheuerkreis: dort dreht sich der Kampf, der Sand ist bis auf den Beton frei gescheuert
	float scuff = (1.0 - smoothstep(0.20, 0.58, abs(length(p) - 2.15))) * inner * (0.6 + 0.4 * grain);
	col = mix(col, mark_color * 0.62, scuff * 0.42);
	rough = mix(rough, 0.88, scuff);

	// Blut, Öl und Schleifspuren: DREI feste Lachen statt Rasterrauschen. Gemessen deckte die alte Zellenlösung
	// 0,5 % des Käfigfeldes ab – das war Körnung, keine Spur eines Kampfes. Jede Lache schleppt eine Spur zum Tor.
	float blood = max(lake(p, vec2(-1.10, 2.40), vec2(1.30, 1.00), 3.1),
		max(lake(p, vec2(2.20, -1.00), vec2(1.05, 0.85), 7.4), lake(p, vec2(-3.00, 0.20), vec2(0.80, 0.65), 11.2)));
	float smeared = max(trail(p, vec2(-1.10, 2.40), 3.8, 1.00, 5.0),
		max(trail(p, vec2(2.20, -1.00), 3.2, 0.85, 9.0), trail(p, vec2(-3.00, 0.20), 2.8, 0.75, 13.0)));
	float oil = lake(p, vec2(3.40, 1.80), vec2(1.10, 0.90), 17.0);
	col = mix(col, blood_color * (0.85 + 0.3 * grain), inner * max(blood, smeared * 0.8) * 0.95);
	col = mix(col, oil_color, inner * oil * 0.9);
	rough = mix(rough, 0.6, inner * max(blood, smeared) * 0.7);
	rough = mix(rough, 0.32, inner * oil * 0.85);

	// Brandellipse: ~3 m, ein einzelner großer Fleck vor dem Tor (keine Körnung, sondern eine Form)
	float burn = blob(p, vec2(-1.60, -3.20), vec2(1.85, 1.35), 0.55);
	burn *= 0.55 + 0.45 * smoothstep(0.30, 0.62, fbm(p * 0.8 + vec2(21.3, 5.9)));
	col = mix(col, oil_color * 1.15, inner * burn * 0.92);
	rough = mix(rough, 0.99, inner * burn);

	// Einschlagkrater und Rußringe
	vec3 im = impacts(p, inner, slope);
	col = mix(col, oil_color * 1.3, im.z * 0.7);                  // Brandfleck
	col = mix(col, col * 0.55, im.x * 0.85);                      // Grube im Schatten
	col = mix(col, floor_color * 1.35, im.y * 0.6 * (1.0 - im.z));  // aufgeworfener Randwulst
	rough = mix(rough, 0.99, max(im.x, im.z));

	// ---- Emblem in der Mitte: matt, teilweise abgelaufen ----
	float emb = emblem(p, emblem_size) * inner * (0.35 + 0.65 * patch);
	col = mix(col, emblem_color, emb * 0.85);
	rough = mix(rough, 0.9, emb);

	// Stand des Kampffeldes MIT allen Spuren: das Grundleuchten unten folgt dieser Farbe und nicht dem sauberen
	// Sandton – sonst überstrahlt die Emission jede Lache, jede Brandellipse und jeden Scheuerkreis (gemessen: bei
	// Zoom 25 war das Feld eine einzige gleichmäßige Fläche).
	vec3 floor_lit = col;

	// ---- Warnschraffur auf dem Außenring (schräge Balken) ----
	float haz_band = smoothstep(1.25, 1.45, d) * (1.0 - smoothstep(2.1, 2.3, d));
	haz_band *= 1.0 - smoothstep(0.88, 0.98, ring);
	float bars = step(0.5, fract((p.x - p.y) / 1.15));
	float haz_paint = haz_band * (0.55 + 0.45 * grain);           // abgelaufene Farbe

	// ---- Nummernfelder der Kampfzonen: eins je Käfigseite, Abstand aus der Ellipse abgeleitet ----
	float ang = atan(p.y, p.x);
	float side = floor((ang - 0.5 * PI) / SECTOR + 0.5);
	float mid = 0.5 * PI + side * SECTOR;
	vec2 dir = vec2(cos(mid), sin(mid));
	vec2 tang = vec2(-dir.y, dir.x);
	float edge_r = 1.0 / max(length(dir / field_radius), 0.0001);
	vec2 fq = vec2(dot(p, tang), dot(p, dir) - mix(apothem, edge_r, 0.24));
	float fu = fq.x / 1.2;                                        // -1 ... 1 über die Feldbreite
	float fv = fq.y / 0.5;                                        // -1 ... 1 über die Feldtiefe
	float field = step(abs(fu), 1.0) * step(abs(fv), 1.0) * step(0.2, d);
	float border = field * step(1.0 - line_width / 1.2, max(abs(fu), abs(fv)));
	// Strichzahl 1–6 je Seite (Startmarkierung der Kampfzone)
	float count = mod(side, 6.0) + 1.0;
	float su = (fu * 0.5 + 0.5 - 0.16) / 0.68 * count;
	float strokes = field * step(0.0, su) * step(su, count)
		* step(0.22, fract(su)) * step(fract(su), 0.7) * step(abs(fv + 0.12), 0.46);
	float zone_paint = clamp(border + strokes, 0.0, 1.0) * (0.6 + 0.4 * grain);
	haz_paint *= 1.0 - field;                                     // Schraffur weicht dem Feld

	col = mix(col, mix(hazard_color, apron_color * 0.5, bars), haz_paint * 0.92);
	col = mix(col, mark_color, zone_paint * 0.65);
	rough = mix(rough, 0.82, max(haz_paint, zone_paint));

	// ---- Gitterrost-Abdeckungen: an den Sechseck-Ecken, jede zweite belegt ----
	float cidx = floor(ang / SECTOR + 0.5);
	float cmid = cidx * SECTOR;
	vec2 cdir = vec2(cos(cmid), sin(cmid));
	vec2 ctang = vec2(-cdir.y, cdir.x);
	float cedge = 1.0 / max(length(cdir / field_radius), 0.0001);
	vec2 gq = vec2(dot(p, ctang), dot(p, cdir) - mix(cage_r, cedge, 0.55));
	float cover = step(max(abs(gq.x), abs(gq.y)), 0.75) * step(0.6, d)
		* step(hash21(vec2(cidx, 3.0)), 0.55) * (1.0 - smoothstep(0.9, 0.99, ring));
	float slat = step(0.45, fract(gq.x / 0.19));
	float frame = cover * step(0.62, max(abs(gq.x), abs(gq.y)));
	col = mix(col, mix(vec3(0.035, 0.033, 0.036), vec3(0.115, 0.112, 0.118), slat), cover * 0.95);
	col = mix(col, vec3(0.095, 0.09, 0.098), frame);
	rough = mix(rough, 0.72, cover);
	slope += ctang * (slat * 2.0 - 1.0) * cover * 0.5;

	// ---- Sechseck-Käfig: dunkle Bandenspur + kräftige Leuchtkante ----
	float rail = 1.0 - smoothstep(cage_width * 0.5, cage_width * 0.5 + 0.07, ad);
	float track = (1.0 - smoothstep(0.6, 1.1, ad)) * (1.0 - rail);
	col = mix(col, vec3(0.042, 0.034, 0.032), track * 0.85);      // Schattenspur unter der Bande
	rough = mix(rough, 0.92, track);
	slope += normalize(p + vec2(0.0001, 0.0)) * sign(d) * track * 0.35;

	float post = step(0.55, fract(along / max(post_spacing, 0.05) + 0.5));
	float corner = 1.0 - smoothstep(0.22, 0.46, abs(abs(along) - cage_r * 0.5));
	float flick = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 2.3 + along * 0.7));
	float rail_lit = rail * (0.72 + 0.28 * post + 0.22 * corner) * flick;
	col = mix(col, cage_color, rail * 0.9);
	rough = mix(rough, 0.45, rail);

	// ---- Licht: Kante, Markierungen und das Grundleuchten des Feldes; große Flächen bleiben unter 1.0 ----
	float spill = (1.0 - smoothstep(0.12, 0.95, ad)) * (1.0 - rail);
	emission += cage_color * cage_glow * rail_lit;                          // Spitze etwa 1.71
	emission += cage_color * 0.12 * spill;                                  // Abstrahlung auf den Boden
	emission += hazard_color * mark_glow * haz_paint * (1.0 - bars) * 0.9;  // nur die hellen Balken
	emission += mark_color * mark_glow * zone_paint * 0.55;
	// Kampffeld: in den Lichtpfützen glutig, am Käfigrand dunkler. Der Deckel bei 0.62 hält die Spitze bei 1.32:
	// freigescheuerte Stellen liegen im Albedo über 1.0, ungedeckelt brannten sie zu reinem Weiß aus (gemessen
	// 12 Pixel (255,255,255) bei Zoom 25).
	emission += min(floor_lit, vec3(0.62)) * glow * inner * (0.5 + 0.3 * wear + 0.35 * pool);

	slope = clamp(slope, vec2(-1.2), vec2(1.2));
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));

	ALBEDO = col * albedo_scale;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = 0.18;   // Sand und Beton: der Toon-Glanzfleck des warmen Innenraum-Omnis brannte bei 0.35 in der
	                   // Feldmitte zu reinem Weiß aus (gemessen 4 Pixel bei Zoom 25)
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	EMISSION = emission;
}
