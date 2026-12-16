// scope_lens.gdshader – ZIELFERNROHR (2026-11-25): Okular des Zielfernrohrs auf dem fertigen Bild (Vertrag S/zielfernrohr/VERTRAG.md §4.2).
// Vollbild-ColorRect im ScopeOverlay (CanvasLayer 35, scripts/ui/scope_overlay.gd), also HINTER der Palette: Das Bild darunter ist
// schon gedithert und getönt, Absehen und Schrift (Control darüber) bleiben gestochen scharf. Alles hier rechnet im Anzeigeraum.
// MASSE als Anteil der Bildhöhe H (Bildmitte 0, y nach unten) – so skaliert alles mit der Auflösung; Angaben in "px" meinen
// Bildpunkte bei 1080 Zeilen und werden mit 1/1080 umgerechnet.
// Zwei Zustände:
//   scope_on 0 = FLUG (Welt noch Iso): Vollbild-Blende. Beim Hineingehen schließt eine 9-Lamellen-Iris vom Bildrand zur Mitte
//                (blades 1), beim Hinausgehen öffnet sie sich als Kreis aus der Mitte (blades 0).
//   scope_on 1 = OKULAR: Tonne, Farbsaum ∝ r², Randabfall, Glasrand, Schattensichel, Gehäuse statt Totschwarz, Tropfen auf der
//                Objektivlinse, Schlieren, Mündungsblüte, Rauch, Hitzeflimmern, Richtungsunschärfe, Fokuszug, Leuchtpunkt.
// Kosten: ein Vollbild-Durchgang mit rund 20 Abtastungen; Tropfen nur in ihren Kreisen, Schlieren nur bei Regen.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

uniform float eye_radius = 0.47;          // R als Anteil der Bildhöhe (1080p: 507 px)
uniform float edge_soft = 0.035;          // weiche Okularkante, Anteil von R
uniform float barrel_k1 = 0.035;          // leichte Tonne (r normiert auf R)
uniform float barrel_k2 = 0.010;
uniform float ca_px = 2.4;                // Farbsaum in px bei r = 1, wächst mit r² (Rot außen, Blau innen)
uniform float ca_boost = 1.0;             // Einflug: ×3 -> ×1
uniform float edge_dark = 0.40;           // Randabfall ab edge_dark_from, Exponent edge_dark_pow
uniform float edge_dark_from = 0.58;
uniform float edge_dark_pow = 1.4;
uniform float rim_glow = 0.9;             // Glasrand fängt Licht: Ring r 0,975–0,995 aus dem unscharfen Bild
uniform vec2 shadow_offset = vec2(-6.0, -8.0);   // Schattensichel: Mitte des zweiten Kreises (px)
uniform float shadow_dark = 0.85;
uniform float shadow_soft = 0.10;         // Breite der Sichelkante, Anteil von R
uniform vec3 housing_color = vec3(0.010, 0.010, 0.016);
uniform float housing_noise = 0.006;      // Korn des Gehäuses (0,6 %)
uniform float housing_rim = 0.06;         // heller Hauch knapp außerhalb des Glases (r 1,012, ~2 px)
uniform float iris = 1.0;                 // Blende 0 = zu .. 1 = offen (Okular: Radius R·iris, darf kurz > 1)
uniform float scope_on = 0.0;             // 0 = Flug (Vollbild-Blende), 1 = Okular
uniform float blades = 1.0;               // Flug: 1 = Lamellen (schließen), 0 = Kreis (öffnen)
uniform float warp_boost = 0.0;           // Einflug: Tonne 0,30 -> 0
uniform float focus_blur = 0.0;           // Fokuszug in px (Mip-Stufe)
uniform float steady = 0.0;               // Luft angehalten: Radius −2,5 %, Sättigung −15 %, Rand +0,12
uniform float exposure = 1.0;             // Einflug −30 % -> 0, Schuss +35 % fällt in 0,12 s
uniform float flash = 0.0;                // Mündungsblüte von unten (0,07 s)
uniform float line_flash = 0.0;           // waagerechte Cyan-Linie durchs Okular (0,08 s)
uniform float smoke = 0.0;                // Rauchschwaden im unteren Drittel 1 -> 0 (1,0 s)
uniform float smoke_age = 0.0;            // Sekunden seit dem Schuss (Zug der Schwaden)
uniform float smoke_seed = 0.0;
uniform float heat = 0.0;                 // Hitzeflimmern unten (0,5 s), UV-Versatz 0,004
uniform float kick_blur = 0.0;            // Richtungsunschärfe beim Schuss in px (14 px für 0,05 s)
uniform vec2 kick_dir = vec2(0.0, 1.0);
uniform float zoom_blur = 0.0;            // Austritt: radiale Unschärfe 0..1 (Zoom-out-Schlag)
uniform vec4 drops[16];                   // Tropfen: xy = Mitte (Anteil H zur Bildmitte), z = Radius (Anteil H), w = Deckkraft
uniform int drop_count = 0;
uniform float near_rain = 0.0;            // Schlieren vor der Linse (weather.rain_intensity)
uniform float glitch = 0.0;               // Störrauschen (SIGNAL LOST, Sprung)
uniform float hit_pulse = 0.0;            // roter Randpuls (getroffen, Richtung unbekannt)
uniform float dot_on = 0.0;               // Leuchtpunkt 0..1 (Boot-Flackern, Blinken, außer Reichweite 0,5)
uniform vec3 dot_color = vec3(0.95, 0.20, 0.16);   // = laser_sight.COL_NUMBER


float lens_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float lens_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(lens_hash(i), lens_hash(i + vec2(1.0, 0.0)), f.x),
		mix(lens_hash(i + vec2(0.0, 1.0)), lens_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Punkt q (Anteil H, Bildmitte 0) -> Bildschirm-UV
vec2 lens_uv(vec2 q, vec2 res) {
	return clamp(q * vec2(res.y / res.x, 1.0) + 0.5, vec2(0.0005), vec2(0.9995));
}

vec3 lens_tap(vec2 q, vec2 res, float lod) {
	return textureLod(screen_tex, lens_uv(q, res), lod).rgb;
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;            // echte Bildpunkte
	float one = 1.0 / res.y;                       // ein echter Bildpunkt in Anteilen von H
	float k1080 = 1.0 / 1080.0;                    // ein 1080er-Bildpunkt in Anteilen von H
	vec2 p = (SCREEN_UV - 0.5) * vec2(res.x / res.y, 1.0);
	float r = length(p);
	vec2 dir = r > 1e-5 ? p / r : vec2(0.0);
	vec3 outc = vec3(0.0);

	// Störung (SIGNAL LOST / Sprung): Zeilen reißen seitlich, das Bild springt
	float gl = clamp(glitch, 0.0, 1.0);
	vec2 pj = p;
	if (gl > 0.001) {
		float tick = floor(TIME * 24.0);
		float row = floor(SCREEN_UV.y * mix(18.0, 60.0, lens_hash(vec2(tick, 3.0))));
		float tear = step(1.0 - gl * 0.7, lens_hash(vec2(row, tick)));
		pj.x += (lens_hash(vec2(row * 1.7, tick + 1.0)) - 0.5) * 0.12 * gl * tear;
		pj.y += (lens_hash(vec2(tick, 9.0)) - 0.5) * 0.02 * gl * gl;
	}

	if (scope_on < 0.5) {
		// ---------- FLUG: Vollbild-Blende ----------
		float half_diag = 0.5 * length(vec2(res.x / res.y, 1.0));
		float ra = max(iris, 0.0) * half_diag * 1.06;
		float rp = ra;
		if (blades > 0.5) {
			// 9 Lamellen: Polygon mit Umkreis ra, dreht sich beim Schließen ein Stück mit
			float seg = 6.2831853 / 9.0;
			float rot = (1.0 - iris) * 0.9 + 0.3;
			float a = mod(atan(p.y, p.x) - rot, seg) - seg * 0.5;
			rp = ra * cos(seg * 0.5) / cos(a);
		}
		float m = 1.0 - smoothstep(rp - 2.0 * one, rp + one, r);
		vec3 img = lens_tap(pj, res, 0.0);
		// zum Lamellenrand hin dunkler, je weiter die Blende zu ist
		img *= 1.0 - 0.45 * smoothstep(0.55, 1.0, r / max(rp, 1e-4)) * clamp((1.0 - iris) * 1.5, 0.0, 1.0);
		// Lamellenkante: feiner Metallglanz, Licht von oben links
		float lip = exp(-pow((r - rp) / (1.5 * one), 2.0)) * step(r, rp + 3.0 * one) * step(0.001, 1.0 - iris);
		float lit = 0.4 + 0.6 * max(dot(dir, normalize(vec2(-0.6, -0.8))), 0.0);
		vec3 blade = housing_color + vec3(0.05, 0.055, 0.07) * lip * lit;
		outc = mix(blade, img, m);
	} else {
		// ---------- OKULAR ----------
		float R = eye_radius * (1.0 - 0.025 * steady);
		float Ri = R * max(iris, 0.0);
		float rn = r / max(R, 1e-4);
		float rn2 = rn * rn;
		float warp = 1.0 + (barrel_k1 + warp_boost) * rn2 + barrel_k2 * rn2 * rn2;
		vec2 q = pj * warp;
		// Hitzeflimmern unten nach dem Schuss
		if (heat > 0.001) {
			float low = smoothstep(0.15, 0.9, p.y / max(R, 1e-4));
			vec2 hn = vec2(lens_noise(p * 40.0 + vec2(0.0, TIME * 3.0)), lens_noise(p * 40.0 + vec2(5.2, TIME * 3.3))) - 0.5;
			q += hn * 0.008 * heat * low;
		}
		float lod = log2(max(focus_blur * res.y * k1080, 1.0));
		float ca = ca_px * k1080 * ca_boost * rn2;
		vec3 col;
		if (kick_blur > 0.3 || zoom_blur > 0.01) {
			// Schuss: Richtungsunschärfe längs des Rückstoßes; Austritt: radialer Zoom-out-Schlag
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 6; i++) {
				float f = float(i) / 5.0;
				vec2 qq = q + kick_dir * (f - 0.5) * kick_blur * k1080;
				qq *= 1.0 - zoom_blur * 0.12 * f;
				acc += lens_tap(qq, res, lod);
			}
			col = acc / 6.0;
		} else {
			col.r = textureLod(screen_tex, lens_uv(q - dir * ca, res), lod).r;
			col.g = textureLod(screen_tex, lens_uv(q, res), lod).g;
			col.b = textureLod(screen_tex, lens_uv(q + dir * ca, res), lod).b;
		}
		// Tropfen auf der Objektivlinse: weit vor der Schärfe, also stark unscharf; zeigen die Umgebung gespiegelt und gestaucht.
		// Helle Unterkante 6 %, KEIN Glanzpunkt (sonst Seifenblasen, in der Skizze ausprobiert).
		float drop_lod = 3.0 + log2(max(res.y / 1080.0, 0.5));
		for (int i = 0; i < 16; i++) {
			if (i >= drop_count) {
				break;
			}
			vec4 dr = drops[i];
			vec2 dq = (p - dr.xy) / max(dr.z, 1e-4);
			float dd = dot(dq, dq);
			if (dd < 1.0) {
				float ln = sqrt(dd);
				vec2 src = dr.xy - dq * dr.z * (1.6 + 1.2 * dd);
				vec3 refr = lens_tap(src * warp, res, drop_lod) * 1.04;
				float mask = 1.0 - smoothstep(0.82, 1.0, ln);
				float rim = smoothstep(0.70, 0.96, ln) * smoothstep(0.15, 0.85, dq.y) * 0.06;
				float men = 1.0 - 0.22 * smoothstep(0.75, 1.0, ln);
				col = mix(col, refr * men + vec3(rim), mask * clamp(dr.w, 0.0, 1.0));
			}
		}
		// Schlieren: 7 breite, unscharfe Regenstreifen direkt vor der Linse, Farbe aus dem Bild darunter, fallen schnell
		if (near_rain > 0.001) {
			float acc_r = 0.0;
			for (int i = 0; i < 7; i++) {
				float fi = float(i);
				float len_s = mix(300.0, 700.0, lens_hash(vec2(fi, 1.0))) * k1080;
				float wid = mix(10.0, 30.0, lens_hash(vec2(fi, 2.0))) * k1080;
				float spd = mix(2.2, 3.4, lens_hash(vec2(fi, 3.0)));
				float period = (1.2 + len_s) / spd + mix(0.2, 1.2, lens_hash(vec2(fi, 4.0)));
				float tt = TIME + fi * 0.37;
				float cyc = floor(tt / period);
				float ph = fract(tt / period) * period;
				float x = (lens_hash(vec2(fi, cyc + 5.0)) - 0.5) * 1.8 * R;
				float ytop = -0.6 - len_s + ph * spd;
				float ax = (p.x - x) / wid;
				float ay = (p.y - ytop) / len_s;
				float s = exp(-ax * ax * 3.0) * smoothstep(0.0, 0.2, ay) * (1.0 - smoothstep(0.75, 1.0, ay));
				acc_r += s * mix(0.04, 0.07, lens_hash(vec2(fi, cyc + 9.0)));
			}
			if (acc_r > 0.0005) {
				vec3 under = lens_tap(q, res, 4.0);
				col = mix(col, under * 1.5 + 0.015, clamp(acc_r * near_rain, 0.0, 0.3));
			}
		}
		// Rauch: 3–5 Schwaden ziehen durchs untere Drittel (Deckkraft 0,12 -> 0)
		if (smoke > 0.001) {
			vec2 sp = p * vec2(3.0, 5.0) + vec2(smoke_age * 0.35 + smoke_seed, -smoke_age * 0.55);
			float n = lens_noise(sp) * 0.6 + lens_noise(sp * 2.1 + 3.3) * 0.4;
			float low = smoothstep(0.05, 0.75, p.y / max(R, 1e-4));
			float wisp = smoothstep(0.45, 0.8, n) * low;
			vec3 smoke_col = lens_tap(q, res, 5.0) * 0.6 + vec3(0.10, 0.10, 0.11);
			col = mix(col, smoke_col, wisp * 0.12 * clamp(smoke, 0.0, 1.0));
		}
		// Randabfall, Luft anhalten (enger, entsättigt, dunklerer Rand), Belichtung
		float ed = edge_dark + 0.12 * steady;
		col *= 1.0 - ed * pow(clamp((rn - edge_dark_from) / max(1.0 - edge_dark_from, 0.001), 0.0, 1.0), edge_dark_pow);
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(lum), 0.15 * steady);
		col *= exposure;
		// Mündungsblüte von unten: Mitte 1,05 R unter der Bildmitte, Radius 0,75 R, Warmweiß × 1,4
		if (flash > 0.001) {
			float db = length(p - vec2(0.0, 1.05 * R)) / (0.75 * R);
			col += vec3(1.0, 0.86, 0.62) * 1.4 * pow(clamp(1.0 - db, 0.0, 1.0), 1.5) * flash;
		}
		// anamorphe Signatur des Spiels: waagerechte Cyan-Linie (3 px) mit weichem Hof
		if (line_flash > 0.001) {
			float ly = p.y / (1.5 * k1080);
			col += vec3(0.25, 0.88, 1.0) * line_flash * (exp(-ly * ly) * 0.9 + exp(-ly * ly / 64.0) * 0.18)
				* (1.0 - smoothstep(0.85, 1.0, rn));
		}
		// Schattensichel: außerhalb des zweiten, versetzten Kreises 85 % dunkel, weich
		float sd = length(p - shadow_offset * k1080);
		col *= 1.0 - shadow_dark * smoothstep(Ri * (1.0 - shadow_soft), Ri * (1.0 + shadow_soft * 0.3), sd);
		// getroffen ohne bekannte Richtung: roter Randpuls
		col += vec3(0.85, 0.08, 0.06) * hit_pulse * smoothstep(0.72, 1.0, rn) * 0.55;
		// Leuchtpunkt (r 2,8 px, Hof 10 px bei 35 %), Helligkeit nach dem Bild um die Mitte: 0,8 nachts .. 1,2 vor LED-Wänden
		if (dot_on > 0.001) {
			vec3 avg = textureLod(screen_tex, vec2(0.5), 6.0).rgb;
			float gain = mix(0.8, 1.2, smoothstep(0.04, 0.45, dot(avg, vec3(0.299, 0.587, 0.114))));
			float rp = r / k1080;
			float core = 1.0 - smoothstep(2.3, 3.3, rp);
			float halo = exp(-pow(rp / 10.0, 2.0) * 2.0) * 0.35;
			col = mix(col, dot_color * gain * 1.15, core * dot_on);
			col += dot_color * halo * gain * dot_on;
		}
		// Okularkante weich, dahinter das Gehäuse (kein Totschwarz: Verlauf, Korn, heller Hauch knapp außerhalb des Glases)
		float m = 1.0 - smoothstep(Ri - edge_soft * R, Ri, r);
		float rr = r / max(Ri, 1e-4);
		float ring = smoothstep(0.962, 0.975, rr) * (1.0 - smoothstep(0.995, 1.008, rr));
		vec3 glow = lens_tap(p, res, 5.0) * rim_glow * ring * step(0.02, iris);
		float vg = 1.0 + 0.15 * clamp(-p.y / 0.5, -1.0, 1.0);
		vec3 house = housing_color * vg + vec3((lens_hash(floor(SCREEN_UV * res)) - 0.5) * housing_noise);
		float lit = 0.45 + 0.55 * max(dot(dir, normalize(vec2(-0.6, -0.8))), 0.0);
		house += vec3(0.75, 0.80, 0.95) * housing_rim * exp(-pow((r - Ri * 1.012) / (1.2 * one), 2.0)) * lit * step(0.02, iris);
		outc = mix(max(house, vec3(0.0)), col, m) + glow;
	}

	// Störung: entsättigt, Schnee, Zeilen
	if (gl > 0.001) {
		float nz = lens_hash(floor(SCREEN_UV * res * 0.5) + vec2(floor(TIME * 30.0) * 13.1, 7.0));
		float lum2 = dot(outc, vec3(0.299, 0.587, 0.114));
		outc = mix(outc, vec3(lum2) * vec3(0.7, 1.0, 1.05), gl * 0.6);
		outc = mix(outc, vec3(nz) * vec3(0.55, 0.9, 1.0), gl * gl * 0.45);
		outc *= 1.0 - 0.25 * gl * step(1.0, mod(floor(SCREEN_UV.y * res.y), 2.0));
	}
	COLOR = vec4(outc, 1.0);
}
