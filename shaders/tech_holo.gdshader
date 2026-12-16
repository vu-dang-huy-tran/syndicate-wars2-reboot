// tech_holo.gdshader – Holo-Diagnose der Cyberpunk-Techniker (scripts/effects/tech_holo.gd, Nutzer 2026-10-13: „Der Techniker
// muss ein Cyberpunk-Techniker sein.“). Ein Mesh mit zwei Teilen, die Eckpunktfarbe unterscheidet sie:
//   COLOR.a = 0  schräg liegendes PANEL (UV 0..1, oben = 0): Rahmen mit Eckwinkeln, Kopfzeile, Balkendiagramm (Bernstein),
//                Messkurve (Cyan), unten der Fortschritt (Farbe des Rings am Kasten) bzw. ein wandernder Suchbalken (Wartung)
//   COLOR.a = 1  DRAHTGITTER des Kastens darüber (COLOR.rgb = Ecke 0..1 je Achse), dreht sich im Vertex-Shader
// Additiv und ungeleuchtet wie fx_additive. Helligkeiten: Linien bis 1,5 (unter der Glow-Schwelle 1,6 – sie behalten ihre Form,
// look-lighting-pipeline), die Fläche nur ~0,03 (eine helle Fläche brennt additiv weiß aus). Flackern und Scanlines über TIME,
// kein Skript je Bild.
// HOLOGRAMM STATT TAFEL (Prüfer 2026-10-13: „liest sich wie ein Aufkleber am Kasten“): Füllung fast weg, Balken als Umriss mit
// heller Kappe, Rahmen, Eckwinkel und Kurve kräftig, Kanten ins Cyan, deutliche Scanlines, ein wandernder Abtaststreifen und
// seltene Zeilenversätze (Glitch) – man sieht durch das Panel hindurch auf den Kasten.
// SEIT „Techniker weniger prominent und ohne Koffer gestalten.“ (Nutzer 2026-10-13): kleines Bild über dem linken Handschuh,
// gain dämpft alles auf die Hälfte – auch die hellsten Linien bleiben weit unter der Glow-Schwelle.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.12, 1.0);   // Bernstein (Technikerfarbe)
uniform vec4 data : source_color = vec4(0.2, 0.85, 1.0, 1.0);    // Cyan (Messkurve, Drahtgitter)
uniform vec4 bar : source_color = vec4(1.0, 0.62, 0.15, 1.0);    // Fortschritt (Abschalten Bernstein, Reparieren Grün)
uniform float progress = -1.0;   // 0..1; unter 0: Wartung (nur prüfen) – Suchbalken statt Füllstand
uniform float fade = 1.0;        // Einblenden (tech_holo.gd, Tween)
uniform float seed = 0.0;        // je Bild verschieden, damit zwei Holos nicht im Gleichtakt flackern
uniform vec3 cube_center = vec3(0.0, 0.3, -0.12);
uniform float gain = 1.0;        // Gesamthelligkeit (tech_holo.GAIN: kleines Bild am Handgelenk, gedämpft)

varying float v_cube;
varying vec3 v_box;

void vertex() {
	v_cube = COLOR.a;
	v_box = COLOR.rgb;
	if (COLOR.a > 0.5) {
		float a = TIME * 0.8 + seed;
		vec3 p = VERTEX - cube_center;
		float c = cos(a);
		float s = sin(a);
		p = vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
		VERTEX = cube_center + p + vec3(0.0, sin(TIME * 1.9 + seed) * 0.012, 0.0);
	}
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

// weiches Rechteck lo..hi (UV), aa = Kantenbreite
float rect(vec2 uv, vec2 lo, vec2 hi, vec2 aa) {
	vec2 a = smoothstep(lo - aa, lo + aa, uv) * (1.0 - smoothstep(hi - aa, hi + aa, uv));
	return a.x * a.y;
}

void fragment() {
	float t = TIME + seed;
	// Flackern: Zittern und seltene Aussetzer (je 1/9 s ausgewürfelt)
	float flick = 0.84 + 0.16 * sin(t * 41.0) * sin(t * 17.0);
	flick *= 1.0 - 0.7 * step(0.9, hash(floor(t * 9.0) + seed * 7.0));
	vec3 col = vec3(0.0);
	// Ableitungen vor jeder Verzweigung (in ungleichmäßigem Kontrollfluss sind sie undefiniert)
	vec2 fw_uv = fwidth(UV);
	vec3 fw_box = fwidth(v_box);
	if (v_cube > 0.5) {
		vec3 q = v_box;
		vec3 d = min(q, 1.0 - q);
		vec3 aa = fw_box + 0.0001;
		vec3 e = 1.0 - smoothstep(vec3(0.05), vec3(0.05) + aa * 1.5, d);
		float edge = max(max(e.x * e.y, e.y * e.z), e.x * e.z);
		float scan = 1.0 - smoothstep(0.0, 0.09, abs(fract(t * 0.45) - q.y));
		col = data.rgb * (edge * 1.45 + 0.05 + scan * 0.3);
	} else {
		vec2 uv = UV;
		// Glitch: selten springt ein Zeilenband ein Stück zur Seite
		float band = floor(uv.y * 9.0);
		float glitch = step(0.94, hash(floor(t * 13.0) + band * 3.1 + seed));
		uv.x += glitch * (hash(band + floor(t * 13.0)) - 0.5) * 0.12;
		vec2 aa = fw_uv * 0.75 + 0.0005;
		// Grundfläche: nur ein Hauch, oben etwas heller
		col = tint.rgb * (0.022 + 0.022 * (1.0 - uv.y));
		// Rahmen (Kanten ins Cyan) und hellere Eckwinkel
		vec2 dd = min(uv, 1.0 - uv) * vec2(1.6, 1.0);   // Seitenverhältnis 1,6 : 1 – gleich dicke Linien
		float edge_d = min(dd.x, dd.y);
		float frame = 1.0 - smoothstep(0.016, 0.016 + max(aa.x, aa.y) * 1.6, edge_d);
		float corner = frame * step(max(dd.x, dd.y), 0.16);
		vec3 rim = mix(tint.rgb, data.rgb, 0.45);
		col += rim * (frame * 0.85) + tint.rgb * corner * 0.6;
		// Kopfzeile: Balken und blinkender Block
		col += tint.rgb * 0.45 * rect(uv, vec2(0.07, 0.07), vec2(0.5, 0.15), aa);
		col += tint.rgb * 1.2 * rect(uv, vec2(0.86, 0.07), vec2(0.93, 0.15), aa) * step(0.5, fract(t * 1.3));
		// Balkendiagramm links: sechs Säulen, Höhe wandert
		vec2 g = (uv - vec2(0.08, 0.24)) / vec2(0.38, 0.5);
		if (g.x > 0.0 && g.x < 1.0 && g.y > 0.0 && g.y < 1.0) {
			float k = floor(g.x * 6.0);
			float h = 0.25 + 0.65 * (0.5 + 0.5 * sin(t * (1.3 + hash(k) * 1.7) + k * 2.1));
			float fx = fract(g.x * 6.0);
			float in_col = step(0.18, fx) * step(fx, 0.82);
			float lit = in_col * step(1.0 - h, g.y);
			// Säule als Umriss: Kanten und Kappe hell, innen nur schwach (durchsichtig)
			float side_edge = (1.0 - step(0.26, fx)) + step(0.74, fx);
			float cap = 1.0 - step(0.045, abs(g.y - (1.0 - h)));
			col += tint.rgb * max(lit * (0.18 + 0.75 * side_edge), in_col * cap * 1.25);
		}
		// Messkurve rechts (Cyan)
		vec2 w = (uv - vec2(0.54, 0.24)) / vec2(0.38, 0.5);
		if (w.x > 0.0 && w.x < 1.0 && w.y > 0.0 && w.y < 1.0) {
			float curve = 0.5 + 0.3 * sin(w.x * 15.0 - t * 4.0) * (0.6 + 0.4 * sin(w.x * 4.0 + t * 1.3));
			float dist = abs(w.y - curve) / max(fw_uv.y * 3.0, 0.045);
			col += data.rgb * 1.5 * (1.0 - smoothstep(0.6, 1.4, dist));
			col += data.rgb * 0.12 * step(0.96, fract(w.x * 5.0));   // Gitter
		}
		// Fortschritt unten
		float slot = rect(uv, vec2(0.07, 0.8), vec2(0.93, 0.9), aa);
		float fill;
		if (progress < 0.0) {
			float head = fract(t * 0.35);
			fill = 1.0 - smoothstep(0.0, 0.18, abs((uv.x - 0.07) / 0.86 - head));
		} else {
			fill = step((uv.x - 0.07) / 0.86, progress);
		}
		col += bar.rgb * slot * (0.08 + 1.25 * fill);
		// Abtaststreifen läuft über das Panel nach unten
		float sweep = 1.0 - smoothstep(0.0, 0.06, abs(fract(t * 0.6 + seed) - uv.y));
		col += rim * sweep * 0.22;
		// Scanlines wandern nach oben (kräftig: dazwischen fast nichts). Werden sie feiner als ein Bildpunkt (das kleine Bild am
		// Handgelenk aus der Spielkamera), gilt ihr Mittelwert – sonst flimmert das Panel als Glitzern und zieht den Blick an.
		float scan = step(0.5, fract(uv.y * 40.0 + t * 1.6));
		scan = mix(scan, 0.5, smoothstep(0.35, 0.8, fw_uv.y * 40.0));
		col *= 0.4 + 0.6 * scan;
	}
	ALBEDO = col * flick * fade * gain;
}
