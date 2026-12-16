// loading_lens.gdshader – DIE LINSE DES ZOOMS (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass aufwendiger, das
// muss ein Augenschmaus sein“, Drehbuch ORBITAL INSERTION in loading_view.gd). Ein Rechteck über dem Ladebild
// (intro_screen.gd hängt es zwischen LoadingView und die Telemetrie – die Schrift darüber bleibt scharf), das den
// fertigen Bildschirm liest (hint_screen_texture: Spielwelt, Kugel, Staub) und ihn wie ein Objektiv behandelt:
//   Wackeln (shake – Stöße beim Einrasten, an der Perle, beim Durchbruch, Grollen im Plasma), Dreh- und Zoomunschärfe
//   (swirl beim Herumreißen der Kugel, zoom_blur zum Fluchtpunkt im Sturzflug – die Mitte bleibt scharf), Farbsaum zum
//   Rand (ca, mit r² wachsend), Hitzeflimmern im Plasmaring (heat), Bildstörung der Übergabe vom Orbit- zum Drohnenbild
//   (glitch: Zeilenrisse, RGB-Versatz, angehobene Zeilen), Randabdunklung (vignette), Tilt-Shift-Miniatur nach dem
//   Durchbruch (tilt: oberes und unteres Drittel weich) und EIN analytischer Lichtfleck (flare_*): anamorphotischer
//   Streifen über die ganze Bildbreite, Hof, Sechsstrahl-Stern, drei Geister gespiegelt durch die Bildmitte, Schleier.
//   Der Platz wird nacheinander benutzt – Einrasten, Sonne/Diamantring, Blitz, Durchbruch –, nie zwei zugleich.
// Blitze sind ADDITIV in Violett-Weiß (ein halbdeckendes Weiß liest sich als Grau).
//
// KOSTEN: höchstens 12 Abgriffe für eine Unschärfe (Dreh/Zoom vor dem Übergang, Tilt-Shift danach – nie beides) plus
// zwei für den Farbsaum; Mipmaps des Bildschirms werden nicht gebraucht. Steht alles auf 0, ist es ein einziger Abgriff.
// VORWÄRMEN: intro_screen zeigt das Rechteck schon während des Ladens als 1×1-Punkt – Pipeline und Bildschirmkopie sind
// übersetzt, bevor der Zoom beginnt.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 rect_size = vec2(1152.0, 648.0);
uniform vec2 shake = vec2(0.0);                  // Bildversatz (px)
uniform float flash = 0.0;                       // additiver Blitz 0..1
uniform vec3 flash_col = vec3(0.88, 0.82, 1.0);  // violett-weiß
uniform float ca = 0.0;                          // Farbsaum in den Bildecken (px), wächst mit r²
uniform float swirl = 0.0;                       // Drehunschärfe um swirl_at (Winkelspanne, rad)
uniform vec2 swirl_at = vec2(576.0, 324.0);
uniform float zoom_blur = 0.0;                   // Zoomunschärfe: Anteil des Wegs zum Fluchtpunkt
uniform vec2 zoom_at = vec2(576.0, 324.0);
uniform float heat = 0.0;                        // Hitzeflimmern innerhalb des Plasmarings 0..1
uniform float glitch = 0.0;                      // Bildstörung 0..1
uniform float vignette = 0.0;                    // zusätzliche Randabdunklung 0..1
uniform float tilt = 0.0;                        // Tilt-Shift 0..1
uniform vec2 flare_at = vec2(576.0, 324.0);      // Lichtfleck (px ab oben links)
uniform float flare_k = 0.0;
uniform vec3 flare_col = vec3(1.0);
uniform float flare_star = 0.0;                  // Sechsstrahl-Stern 0..1
uniform float flare_veil = 0.0;                  // Schleier über dem ganzen Bild 0..1
uniform float flare_len = 0.55;                  // Länge des Streifens (Anteil der Bildbreite)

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

vec3 tap(vec2 uv) {
	return textureLod(screen_tex, clamp(uv, vec2(0.0005), vec2(0.9995)), 0.0).rgb;
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 inv = 1.0 / rect_size;
	vec2 mid = rect_size * 0.5;
	// Versatz: Wackeln, Zeilenrisse, Hitzeflimmern
	vec2 off = -shake;
	if (glitch > 0.001) {
		float row = floor(px.y / 6.0);
		float tear = hash12(vec2(row, floor(TIME * 30.0)));
		off.x += (tear > 0.7 ? (tear - 0.85) * 64.0 : 0.0) * glitch;
	}
	if (heat > 0.001) {
		float rr = length(px - mid) / rect_size.y;
		float inside = 1.0 - smoothstep(0.42, 0.62, rr);
		off += vec2(sin(px.y * 0.09 + TIME * 14.0) + 0.5 * sin(px.y * 0.23 - TIME * 9.0),
			cos(px.x * 0.07 + TIME * 11.0)) * 1.7 * heat * inside;
	}
	vec2 base = SCREEN_UV + off * inv;
	vec3 col;
	if (zoom_blur > 0.001 || swirl > 0.0005) {
		// Zoom- und Drehunschärfe in 12 Abgriffen; der Zoomanteil wächst mit dem Abstand zur Mitte (Mitte bleibt scharf)
		vec2 to_vp = zoom_at - px;
		float kz = zoom_blur * smoothstep(0.04, 0.75, length(px - zoom_at) / rect_size.y);
		vec2 rel = px - swirl_at;
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float f = (float(i) + 0.5) / 12.0;
			vec2 sp = swirl_at + rot2(rel, swirl * (f - 0.5)) + to_vp * kz * f;
			acc += tap(base + (sp - px) * inv);
		}
		col = acc / 12.0;
	} else if (tilt > 0.001) {
		// Tilt-Shift: Scheibenunschärfe (goldener Winkel), Radius nach dem Band – Mitte scharf, oben und unten weich
		float band = smoothstep(0.15, 0.48, abs(px.y / rect_size.y - 0.5));
		float rad = tilt * band * 5.5;
		if (rad > 0.25) {
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 12; i++) {
				float fi = float(i);
				vec2 o = vec2(cos(fi * 2.39996), sin(fi * 2.39996)) * sqrt((fi + 0.5) / 12.0) * rad;
				acc += tap(base + o * inv);
			}
			col = acc / 12.0;
		} else {
			col = tap(base);
		}
	} else {
		col = tap(base);
	}
	// Farbsaum zum Rand (und RGB-Versatz der Bildstörung)
	float cak = ca + glitch * 3.0;
	if (cak > 0.01) {
		vec2 dir = (px - mid) / length(mid);
		vec2 sh = dir * cak * dot(dir, dir) + vec2(glitch * 3.0, 0.0);
		col.r = tap(base + sh * inv).r;
		col.b = tap(base - sh * inv).b;
	}
	if (glitch > 0.001) {
		col += vec3(0.05, 0.06, 0.09) * glitch * step(0.5, fract(px.y * 0.5));   // angehobene Zeilen
	}
	// Lichtfleck (additiv, analytisch)
	if (flare_k > 0.001) {
		vec2 d = px - flare_at;
		float wlen = rect_size.x * flare_len;
		float streak = exp(-abs(d.y) / 1.5) * exp(-abs(d.x) / wlen) * 1.2
			+ exp(-abs(d.y) / 7.0) * exp(-abs(d.x) / (wlen * 0.55)) * 0.32;
		float rr = length(d);
		float halo = exp(-rr / 24.0) * 0.65 + exp(-rr / 95.0) * 0.18;
		vec3 add = flare_col * streak + mix(flare_col, vec3(1.0), 0.5) * halo;
		if (flare_star > 0.001) {
			float ang = atan(d.y, d.x);
			float rays = pow(abs(cos(3.0 * ang + 0.35)), 40.0) / max(rr / 20.0, 0.3);
			add += mix(flare_col, vec3(1.0), 0.6) * rays * 0.55 * flare_star * exp(-rr / (rect_size.y * 0.4));
		}
		// drei Geister, gespiegelt durch die Bildmitte – Ringe in leicht wechselnder Farbe
		for (int i = 0; i < 3; i++) {
			float gk = i == 0 ? 0.6 : (i == 1 ? -0.4 : -1.1);
			vec2 gp = mid + (mid - flare_at) * gk;
			float gr = 16.0 + 26.0 * abs(gk);
			float gd = length(px - gp);
			float ring = (1.0 - smoothstep(gr * 0.86, gr, gd)) * (0.35 + 0.65 * smoothstep(gr * 0.4, gr * 0.95, gd));
			add += mix(flare_col, vec3(0.62, 0.52, 1.0), 0.35 + 0.2 * float(i)) * ring * 0.075;
		}
		col += add * flare_k;
	}
	if (flare_veil > 0.001) {
		col += mix(flare_col, vec3(1.0), 0.7) * flare_veil * (0.22 + 0.5 * exp(-length(px - flare_at) / (rect_size.y * 0.5)));
	}
	col += flash_col * flash;
	if (vignette > 0.001) {
		vec2 vq = (px - mid) / rect_size.y;
		col *= 1.0 - vignette * smoothstep(0.32, 0.95, length(vq));
	}
	COLOR = vec4(col, 1.0);
}
