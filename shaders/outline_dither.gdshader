// outline_dither.gdshader – Post-Process auf einem Vollbild-Quad vor der Kamera:
// Comic-Umrisse (Sprünge in Tiefe/Normalen) + Ordered Dithering mit reduzierter Farbpalette.
// Dazu die Sichtmodi Röntgen/Infrarot mit Bildstörungen und die Umschalt-Animation.
shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform float outline_width = 1.0;
uniform float outline_strength = 1.0;  // Deckkraft der Linien (weniger Cartoon = kleiner)
uniform float depth_threshold = 0.04;   // relativ zur Entfernung
uniform float normal_threshold = 0.35;
uniform vec3 outline_color : source_color = vec3(0.0);
uniform bool colored_outlines = false;  // Normalansicht: Linie in dunkler Eigenfarbe statt outline_color
uniform float outline_fade_start = 90.0; // ab dieser Entfernung (m) werden Umrisse schwächer
uniform float outline_fade_end = 190.0;
uniform float dither_levels = 16.0;     // 0 = kein Dithering
// Tiefenschärfe (Tilt-Shift). dof_focus setzt look_director.gd auf den Zoomabstand der Kamera.
uniform float dof_strength = 0.0;       // 0 = aus
uniform float dof_focus = 45.0;         // Entfernung der Schärfeebene in Metern
uniform float dof_range = 26.0;         // so weit davor/dahinter bleibt es scharf
uniform float dof_max = 2.6;            // größter Unschärferadius in Pixeln
uniform int view_mode = 0;              // 0 = normal, 1 = Röntgen, 2 = Infrarot
// Lichtstreifen (anamorpher Glow): waagerechte Streifen an allem über streak_threshold. Gerechnet HIER, weil
// dieses Bild noch HDR ist – der Glow des Environments kommt danach und bläht die Streifen zusätzlich auf.
uniform float streak_strength = 0.0;    // 0 = aus
uniform float streak_length = 26.0;     // Länge je Seite in Pixeln
uniform float streak_threshold = 2.0;   // ab dieser Leuchtdichte streift es
uniform vec3 streak_tint : source_color = vec3(0.75, 0.85, 1.0);  // leicht bläulich wie ein Anamorphot
const int STREAK_TAPS = 12;
const float HEAT_THRESHOLD = 30.0;      // Bildwerte darüber gelten als Wärme-Markierung

// Störungen (gesetzt von vision_modes.gd)
uniform float glitch = 0.0;             // 0..1 starke Störung beim Umschalten
uniform float interference = 0.0;       // Dauerstörung in den Sichtmodi (Scanlines, Rauschen, Aussetzer)
uniform float sweep = -1.0;             // Position des Abtastbalkens von oben nach unten, < 0 = aus
uniform vec3 sweep_color : source_color = vec3(0.4, 1.0, 1.0);

// Schwarze Löcher der Graviton Gun (combat/black_holes.gd): LICHTBEUGUNG, je Bild gesetzt, bh_count 0 = aus.
// Hier und nicht auf einer eigenen Scheibe vor der Kamera: Dieses Vollbild läuft im Transparent-Pass, eine Linse
// danach sähe nur die Bildkopie OHNE Umrisse, Tiefenschärfe und Lichtstreifen. So wird alles mitgebogen.
uniform int bh_count = 0;
uniform vec4 bh_pos[8];     // xy = Mitte (Bildschirm-UV), z = Tiefe der Mitte (m), w = Deckkraft 0..1
uniform vec4 bh_size[8];    // x = Radius der Beugung (Anteil der Bildbreite), y = Schatten, z = Einsteinring (Anteile von x), w = Drall (rad)
uniform vec4 bh_glow[8];    // rgb = Photonenring (HDR), a = Aufleuchten beim Kollaps

// ZEITBLASEN des Chromotap (combat/time_bubbles.gd, Nutzerwunsch 2026-10-19): je Bild gesetzt, tb_count 0 = aus. Aus demselben
// Grund wie die Schwarzen Löcher HIER und nicht als eigene Bildkopie: Linse, Flimmern und Tönung biegen Umrisse und Tiefenschärfe mit.
// Gerechnet wird analytisch über den Tiefenpuffer – Strahl je Bildpunkt gegen die Kugel, Weltpunkt der Szene gegen den Radius:
//   * LINSE: am Umriss der Kugel wird das Bild nach außen gezogen (Glasrand), mit prismatischem Saum
//   * FLIMMERN: was man DURCH die Blase sieht, wabert leicht (Rauschen im Weltraum, läuft auf der Zeitlupen-Uhr)
//   * TÖNUNG: was IN der Blase steht, wird bernsteinfarben entsättigt (weich über 1,5 m wie die Zeitlupe selbst), was dahinter
//     liegt, schwächer nach der Länge des Wegs durch die Blase; dazu langsame Zeitwellen über Boden und Wände
//   * ZIFFERBLATT: wo die Kugel Boden oder Wand schneidet, eine leuchtende Naht; auf dem Boden 60 Striche, jeder fünfte lang,
//     und ein Zeiger, der während der Standzeit genau einmal herumläuft (die Restzeit), mit Nachschein wie ein Radar
// Leuchtwerte unter der Glow-Schwelle 1,6 (look-lighting-pipeline): dünne Striche 1,3, Fläche höchstens ~0,15.
uniform int tb_count = 0;
uniform vec4 tb_sphere[4];  // xyz = Kugelmitte (Welt), w = Radius in m (wächst beim Entstehen, schrumpft beim Platzen)
uniform vec4 tb_state[4];   // x = Stärke 0..1, y = Uhr der Blase (s, läuft in Zeitlupe), z = Zeiger 0..1, w = Flackern 0..1 (Ende naht)
uniform vec3 tb_color : source_color = vec3(1.0, 0.68, 0.26);   // Bernstein

// UNTERGRUND-FOKUS (Plan „Keller, Kellereingänge, Tunnel und Brücken“; Nutzer 2026-10-19 zum ersten Kellerbild: „sehr schwer zu
// erkennen“ – Straße, Laternen und die Figuren oben auf dem „Glas“ waren so hell wie die Grube). Solange ein Keller aufgeschnitten
// gezeigt wird, blendet underground_view.gd sw2_ug_focus auf 1. Jeder Bildpunkt, dessen Weltpunkt (Tiefenpuffer, wie tb_world)
// NICHT in einem Schnittvolumen liegt (sw2_pit, underground_cut.gdshaderinc), wird entsättigt (kühles Grau), in den Spitzen
// gezähmt (Laternen blühen nicht mehr) und abgedunkelt – zum Bildrand hin etwas mehr. Die Grube bleibt unberührt und ist danach
// das Hellste im Bild. Durchsichtiges kommt nach diesem Vollbild (Regen, Lichtlachen, die Glaskante) und bleibt, wie es ist.
// sw2_ug_focus 0 = einheitlicher Zweig, nichts gerechnet (Editor, Menü, Stadt ohne Keller); underground_view.release setzt 0.
// Kosten nur bei offenem Keller: eine Tiefenabfrage, zwei Matrizen, ~14 ALU je aktivem Platz.
#include "res://shaders/underground_cut.gdshaderinc"
global uniform float sw2_ug_focus;
uniform float ug_dim = 0.5;        // Config.UNDERGROUND_DIM (outline_post_process.gd)
uniform float ug_dim_far = 0.22;   // Config.UNDERGROUND_DIM_FAR
uniform float ug_desat = 0.7;      // Config.UNDERGROUND_DESAT

// ZIELFERNROHR (2026-11-25): Fern-Überblendung in den Fernrohrhimmel (Vertrag S/zielfernrohr/VERTRAG.md §4.8). scope_sky.gd setzt
// beide Werte nur, solange die Himmelskuppel steht (ScopeState.dome > 0), sonst 0 = aus: ohne Fernrohr bitgleich.
uniform float scope_fade_begin = 0.0;
uniform float scope_fade_end = 0.0;
#include "res://shaders/scope_sky.gdshaderinc"

// 4x4 Bayer-Matrix für Ordered Dithering
const float BAYER[16] = float[](
	 0.0,  8.0,  2.0, 10.0,
	12.0,  4.0, 14.0,  6.0,
	 3.0, 11.0,  1.0,  9.0,
	15.0,  7.0, 13.0,  5.0);

void vertex() {
	// Quad direkt auf die Near-Plane legen (Godot >= 4.3, Reversed-Z)
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -view.z / view.w;
}

// Zeitblasen: Weltpunkt hinter einem Bildpunkt (Tiefe -> Sichtraum -> Welt)
vec3 tb_world(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	float d = texture(depth_tex, uv).r;
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return (inv_view * vec4(view.xyz / view.w, 1.0)).xyz;
}

// Zeitblasen: weiches Wertrauschen fürs Flimmern
float tb_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// --- Störungsstärke: Umschalten + in den Sichtmodi kurze zufällige Aussetzer ---
	float tick = floor(TIME * 12.0);
	float burst = step(0.95, hash11(tick)) * interference;
	float amount = max(glitch, burst * 0.45);

	// --- Bildverzerrung: horizontal verrutschte Streifen und leichtes Wabern ---
	vec2 uv = SCREEN_UV;
	float bands = mix(10.0, 48.0, hash11(tick + 7.0));
	float band = floor(uv.y * bands);
	float jump = floor(TIME * 24.0);
	float torn = step(1.0 - amount * 0.9, hash11(band * 1.37 + jump));  // nur einzelne Streifen
	uv.x += (hash11(band + jump * 3.1) - 0.5) * 0.2 * amount * torn;
	uv.y += (hash11(jump + 5.0) - 0.5) * 0.04 * amount * amount;        // Bild springt vertikal
	uv.x += sin(uv.y * 90.0 + TIME * 7.0) * 0.0007 * interference;

	// --- Schwarze Löcher: Punktlinse. Jeder Bildpunkt zeigt, was eigentlich NÄHER an der Mitte liegt
	// (beta = theta - einstein^2 / theta), innerhalb des Einsteinrings das Spiegelbild der Gegenseite, im Schatten
	// nichts mehr. Nahe am Schatten dreht sich die Richtung mit (Drall). Zum Rand läuft alles auf null aus.
	// VORDERGRUND wird nicht gebeugt: Was näher an der Kamera liegt als das Loch, bekommt kein Licht von hinten.
	// Weich über einige Meter, sonst liefe über den Boden vor dem Loch eine harte Kante.
	vec2 uv_plain = uv;
	float bh_shadow = 0.0;
	vec3 bh_light = vec3(0.0);
	if (bh_count > 0) {
		float d_here = linear_depth(uv, INV_PROJECTION_MATRIX);
		for (int i = 0; i < 8; i++) {
			if (i >= bh_count) {
				break;
			}
			vec4 hp = bh_pos[i];
			vec4 hs = bh_size[i];
			float big_r = max(hs.x * VIEWPORT_SIZE.x, 1.0);   // Radius der Beugung in Pixeln
			vec2 dp = (uv - hp.xy) * VIEWPORT_SIZE;
			float rho = length(dp) / big_r;
			if (rho >= 1.0) {
				continue;
			}
			// Nahe der Mitte STRENG: Was davor liegt (vordere Scheibenhälfte, Trümmer), bleibt ungebogen und verdeckt den
			// Schatten. Außen WEICH über 3 m, sonst liefe über den Boden vor dem Loch eine harte Kante.
			float strict = smoothstep(hp.z - 1.0, hp.z - 0.4, d_here);
			float soft = smoothstep(hp.z - 4.0, hp.z - 1.0, d_here);
			float behind = mix(strict, soft, smoothstep(0.4, 0.6, rho)) * hp.w;
			float front = strict * hp.w;
			float rs = hs.y;
			float re = hs.z;
			vec2 dir = rho > 0.0001 ? dp / (rho * big_r) : vec2(0.0, -1.0);
			float fade_edge = 1.0 - smoothstep(0.45, 1.0, rho);
			float rr = max(rho, rs * 0.6);
			float src = rho - re * re / rr * fade_edge * behind;
			float tw = hs.w * re * re / (rr * rr) * fade_edge * behind;
			vec2 sd = vec2(cos(tw) * dir.x - sin(tw) * dir.y, sin(tw) * dir.x + cos(tw) * dir.y);
			// am Bildrand festhalten: Die Abtaster wiederholen sonst und holten die Gegenkante ins Bild
			uv = clamp(hp.xy + sd * src * big_r / VIEWPORT_SIZE, vec2(0.0), vec2(1.0));
			// Schatten und Photonenring nur, wo das Bild HINTER der Mitte liegt – Trümmer davor verdecken sie. Der Ring
			// eines ferneren Lochs zählt nur außerhalb der Schatten der näheren (die Löcher kommen nach Nähe sortiert).
			float ring_w = max(0.012, 1.5 / big_r);
			float ring_q = (rho - rs * 1.1) / ring_w;
			float ring = exp(-ring_q * ring_q);
			bh_light += bh_glow[i].rgb * ring * front * (1.0 + 3.0 * bh_glow[i].a) * (1.0 - bh_shadow);
			bh_shadow = max(bh_shadow, (1.0 - smoothstep(rs * 0.94, rs * 1.04, rho)) * front);
		}
	}
	vec2 bh_off = uv - uv_plain;

	// --- Zeitblasen (siehe Kopf): Strahl dieses Bildpunkts gegen jede Kugel ---
	float tb_grade = 0.0;        // Anteil der Bernstein-Tönung
	vec3 tb_add = vec3(0.0);     // Naht, Zifferblatt, Zeiger, Zeitwellen (HDR, wird addiert)
	vec2 tb_fringe = vec2(0.0);  // prismatischer Saum am Rand (Bildschirmanteile)
	if (tb_count > 0 && view_mode == 0) {
		vec3 tb_cam = INV_VIEW_MATRIX[3].xyz;
		vec3 tb_p = tb_world(uv_plain, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		vec3 tb_ray = tb_p - tb_cam;
		float t_scene = min(length(tb_ray), 100000.0);
		vec3 rd = tb_ray / max(t_scene, 0.0001);
		vec3 n_world = normalize(mat3(INV_VIEW_MATRIX) * (texture(normal_tex, uv_plain).rgb * 2.0 - 1.0));
		vec2 tb_off = vec2(0.0);   // Versatz in Bildpunkten
		for (int i = 0; i < 4; i++) {
			if (i >= tb_count) {
				break;
			}
			vec3 c = tb_sphere[i].xyz;
			float r = tb_sphere[i].w;
			vec4 st = tb_state[i];
			if (r < 0.05 || st.x <= 0.0) {
				continue;
			}
			float s = st.x;
			float clock = st.y;
			float flick = mix(1.0, 0.45 + 0.55 * sin(TIME * 38.0 + c.x), st.w);
			float dist = length(tb_p - c);
			// NAHT: wo die Kugelhaut Boden, Wand oder Figur schneidet. VOR dem Strahltest – sie hängt nur am Szenenpunkt, und ihre
			// äußere Hälfte liegt dort, wo der Sehstrahl die Kugel gar nicht trifft (sonst wäre sie auf der Kameraseite halbiert).
			float seam = exp(-pow((dist - r) / 0.14, 2.0));
			tb_add += tb_color * seam * 1.15 * s * flick;
			vec3 oc = tb_cam - c;
			float b = dot(oc, rd);
			float disc = b * b - (dot(oc, oc) - r * r);
			if (disc <= 0.0) {
				continue;   // der Strahl geht an der Kugel vorbei
			}
			float sq = sqrt(disc);
			float t0 = -b - sq;
			float t1 = -b + sq;
			if (t1 <= 0.0 || t0 >= t_scene) {
				continue;   // hinter der Kamera oder ganz verdeckt (Haus davor)
			}
			// Weg durch die Blase bis zur Szene, Anteil am Durchmesser
			float thru = clamp((min(t1, t_scene) - max(t0, 0.0)) / (2.0 * r), 0.0, 1.0);
			float inside = 1.0 - smoothstep(r - 1.5, r, dist);
			// LINSE am Umriss: edge = Abstand des Strahls von der Mitte (0 Mitte, 1 Umriss). Bildschirmrichtung von der projizierten
			// Mitte weg; ihr Radius in Bildpunkten ergibt sich aus Abstand / edge (bei kleinem Blickwinkel fast linear).
			float edge = sqrt(max(dot(oc, oc) - b * b, 0.0)) / r;
			vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c, 1.0));
			vec2 cuv = cc.xy / max(cc.w, 0.0001) * 0.5 + 0.5;
			vec2 away = (uv_plain - cuv) * VIEWPORT_SIZE;
			float away_len = length(away);
			vec2 adir = away_len > 0.5 ? away / away_len : vec2(0.0);
			float rs_px = away_len / max(edge, 0.05);
			float band = smoothstep(0.70, 0.95, edge) * (1.0 - smoothstep(0.95, 1.0, edge));
			if (t0 > 0.0) {
				float breathe = 1.0 + 0.18 * sin(clock * 1.7 + atan(adir.y, adir.x) * 3.0);
				tb_off += adir * band * 0.055 * rs_px * s * breathe;
				tb_fringe += adir * band * 3.0 * s / VIEWPORT_SIZE;
			}
			// FLIMMERN: Rauschen im Weltraum der Szene, auf der Zeitlupen-Uhr – fließt träge wie Hitze über Asphalt
			float haze = max(inside, thru) * s;
			if (haze > 0.001) {
				vec2 q = tb_p.xz * 0.55 + tb_p.y * vec2(0.31, -0.23);
				float n1 = tb_noise(q + vec2(clock * 0.35, -clock * 0.22)) - 0.5;
				float n2 = tb_noise(q * 1.3 + vec2(7.3, 2.1) - vec2(clock * 0.27, clock * 0.31)) - 0.5;
				tb_off += vec2(n1, n2) * 4.0 * haze;
			}
			// TÖNUNG: drinnen kräftig, dahinter nach Weglänge
			tb_grade = max(tb_grade, max(inside * 0.85, thru * 0.45) * s);
			// ZEITWELLEN: langsame Ringe laufen über alles in der Blase nach außen
			float wave = pow(0.5 + 0.5 * sin(dist * 1.3 - clock * 2.4), 8.0);
			tb_add += tb_color * wave * 0.07 * inside * s * flick;
			// ZIFFERBLATT auf dem Boden (nur waagerechte Flächen): Striche innen an der Naht, ein Zeiger aus der Mitte
			float flat_ground = smoothstep(0.6, 0.85, n_world.y);
			if (flat_ground > 0.0 && dist < r) {
				vec2 v = tb_p.xz - c.xz;
				float vr = length(v);
				float ang = atan(v.y, v.x);
				float q60 = ang / 6.2831853 * 60.0 + clock * 0.05;   // dreht sich ganz langsam mit
				float d1 = abs(q60 - round(q60));
				float d5 = abs(q60 / 5.0 - round(q60 / 5.0)) * 5.0;
				float rim_in = r - dist;   // Abstand innen zur Naht (m)
				float minor = (1.0 - smoothstep(0.05, 0.09, d1)) * step(0.3, rim_in) * (1.0 - step(0.9, rim_in));
				float major = (1.0 - smoothstep(0.07, 0.12, d5)) * step(0.3, rim_in) * (1.0 - step(1.55, rim_in));
				float circle = exp(-pow((rim_in - 1.75) / 0.05, 2.0));
				float hand_ang = st.z * 6.2831853 - 1.5707963;   // Start oben (Bildschirm: zur Kamera abgewandt)
				vec2 hdir = vec2(cos(hand_ang), sin(hand_ang));
				float along = dot(v, hdir);
				float across = abs(v.x * hdir.y - v.y * hdir.x);
				// Zeiger schlank und spitz zulaufend, zur Spitze hin ausgeblendet (Probelauf 2026-10-19: 7 cm breit und 1,25 hell
				// sah aus der Nähe aus wie ein Lichtschwert)
				float hand_w = mix(0.04, 0.012, clamp(along / max(r, 0.1), 0.0, 1.0));
				float hand = exp(-pow(across / hand_w, 2.0)) * smoothstep(0.3, 1.2, along) * smoothstep(2.0, 3.2, rim_in);
				float behind = mod(hand_ang - ang + 6.2831853 * 4.0, 6.2831853);
				float radar = exp(-behind * 2.2) * smoothstep(0.0, 1.0, along) * step(2.0, rim_in) * 0.10;
				float dial = max(max(minor, major) * 1.3, circle * 0.8) + hand * 0.8 + radar;
				tb_add += tb_color * dial * flat_ground * s * flick;
			}
		}
		uv = clamp(uv + tb_off / VIEWPORT_SIZE, vec2(0.0), vec2(1.0));
	}

	vec2 px = outline_width / VIEWPORT_SIZE;
	float dc = linear_depth(uv, INV_PROJECTION_MATRIX);
	vec3 nc = texture(normal_tex, uv).rgb * 2.0 - 1.0;

	vec2 offsets[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	float edge = 0.0;
	for (int i = 0; i < 4; i++) {
		float d = linear_depth(uv + offsets[i], INV_PROJECTION_MATRIX);
		vec3 n = texture(normal_tex, uv + offsets[i]).rgb * 2.0 - 1.0;
		edge += step(depth_threshold * dc, abs(d - dc));
		edge += step(normal_threshold, 1.0 - dot(n, nc));
	}
	edge = clamp(edge, 0.0, 1.0);

	// Farbkanäle leicht gegeneinander verschoben (chromatische Aberration): die Bildstörung und der prismatische Saum
	// der Schwarzen Löcher (Rot und Blau verschieden weit gebogen) ZUSAMMEN – sonst überschriebe einer den anderen
	float split = 0.006 * amount;  // Keine versetzten HDR-Kopien im ruhenden Röntgenbild.
	vec2 fringe = vec2(split, 0.0) + bh_off * 0.07 + tb_fringe;   // + Glasrand der Zeitblasen
	vec3 col = texture(screen_tex, uv).rgb;
	if (dot(fringe, fringe) > 0.0) {
		col.r = texture(screen_tex, clamp(uv + fringe, vec2(0.0), vec2(1.0))).r;
		col.b = texture(screen_tex, clamp(uv - fringe, vec2(0.0), vec2(1.0))).b;
	}
	bool hot = dot(col, vec3(0.299, 0.587, 0.114)) > HEAT_THRESHOLD;

	// Tiefenschärfe: Ring aus acht Abtastungen, dessen Radius mit dem Abstand zur Schärfeebene wächst.
	// Nur in der Normalansicht – Röntgen und Infrarot sind Werkzeuge und bleiben scharf.
	if (dof_strength > 0.001 && view_mode == 0) {
		float away = abs(dc - dof_focus);
		float blur = clamp((away - dof_range) / max(dof_range, 1.0), 0.0, 1.0) * dof_strength * dof_max;
		if (blur > 0.25) {
			vec2 r = blur / VIEWPORT_SIZE;
			vec2 q = r * 0.7071;
			vec3 sum = col;
			sum += texture(screen_tex, uv + vec2(r.x, 0.0)).rgb;
			sum += texture(screen_tex, uv - vec2(r.x, 0.0)).rgb;
			sum += texture(screen_tex, uv + vec2(0.0, r.y)).rgb;
			sum += texture(screen_tex, uv - vec2(0.0, r.y)).rgb;
			sum += texture(screen_tex, uv + q).rgb;
			sum += texture(screen_tex, uv - q).rgb;
			sum += texture(screen_tex, uv + vec2(q.x, -q.y)).rgb;
			sum += texture(screen_tex, uv - vec2(q.x, -q.y)).rgb;
			col = sum / 9.0;
		}
	}

	// Zeitblasen: warm entsättigt (Bernstein, wie ein altes Foto – die Zeit steht fast), dann Naht, Zifferblatt und Wellen darauf
	if (tb_grade > 0.001) {
		float tb_l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, tb_l * vec3(1.26, 0.98, 0.64), tb_grade * 0.62);
	}
	col += tb_add;

	// Lichtstreifen: waagerechter Zug aus den hellen Stellen links und rechts, nach außen abfallend
	if (streak_strength > 0.001 && view_mode == 0) {
		// Nicht auf die Gewichtssumme normiert: eine Laterne ist zwei Bildpunkte breit und trifft nur zwei von
		// 24 Abtastungen – normiert bliebe davon nichts übrig. Stattdessen fester Teiler und Deckel, damit
		// eine große helle Fläche (Videowand) keinen Balken zieht.
		vec3 acc = vec3(0.0);
		for (int i = 1; i <= STREAK_TAPS; i++) {
			float t = float(i) / float(STREAK_TAPS);
			float w = (1.0 - t) * (1.0 - t);
			float dx = streak_length * t / VIEWPORT_SIZE.x;
			vec3 a = min(texture(screen_tex, uv + vec2(dx, 0.0)).rgb, vec3(8.0));  // Wärme-Marker (100) nicht mitziehen
			vec3 b = min(texture(screen_tex, uv - vec2(dx, 0.0)).rgb, vec3(8.0));
			float la = dot(a, vec3(0.299, 0.587, 0.114));
			float lb = dot(b, vec3(0.299, 0.587, 0.114));
			// Anteil über der Schwelle, in der FARBE der Quelle (Kanalweise abziehen würde Magenta rot machen)
			acc += a * max(la - streak_threshold, 0.0) / max(la, 0.001) * w;
			acc += b * max(lb - streak_threshold, 0.0) / max(lb, 0.001) * w;
		}
		col += min(acc / 3.0, vec3(1.5)) * streak_strength * streak_tint;
	}

	// Untergrund-Fokus (siehe Kopf): außerhalb der Grube kühler, gezähmt und dunkler; 0,18 m unter der Boxoberkante = 7 cm über
	// der Straße – die Füße der Figuren auf dem „Glas“ zählen nicht zur Grube, die Schnittkante oben an der Wand schon
	if (sw2_ug_focus > 0.001 && view_mode == 0) {
		vec2 pit = sw2_pit(tb_world(uv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX), 0.18);
		float ug = sw2_ug_focus * (1.0 - pit.x);
		if (ug > 0.001) {
			float ug_l = dot(col, vec3(0.299, 0.587, 0.114));
			col = mix(col, ug_l * vec3(0.62, 0.70, 0.92), ug_desat * ug);
			col = col / (1.0 + col * 0.6 * ug);
			col *= 1.0 - ug * (ug_dim + ug_dim_far * smoothstep(2.0, 28.0, pit.y));
		}
	}

	// Sichtmodi: Werte über HEAT_THRESHOLD stammen von der Wärme-Markierung (heat_marker.gdshader)
	if (view_mode != 0) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		float heat = clamp((lum - HEAT_THRESHOLD) / 70.0, 0.0, 1.0);
		float cold = lum / (1.0 + lum);  // restliche Szene auf 0..1 gestaucht
		if (view_mode == 1) {
			// Röntgen: cyan-monochrom, Lebewesen und Motoren leuchten weiß-cyan
			if (lum > HEAT_THRESHOLD) {
				// Zeichnung unter der Bloom-Schwelle erhalten, auch wenn Figuren dicht stehen.
				col = mix(vec3(0.12, 0.62, 0.83), vec3(1.08, 1.36, 1.42), heat);
			} else {
				col = mix(vec3(0.0, 0.02, 0.05), vec3(0.12, 0.48, 0.65), pow(cold, 0.78));
			}
		} else {
			// Infrarot: kalte Umgebung dunkelblau bis violett, Wärme rot -> gelb -> weiß
			if (lum > HEAT_THRESHOLD) {
				vec3 warm = mix(vec3(0.9, 0.08, 0.05), vec3(1.0, 0.85, 0.1), smoothstep(0.0, 0.6, heat));
				col = mix(warm, vec3(1.0), smoothstep(0.6, 1.0, heat)) * 2.5;
			} else {
				col = mix(vec3(0.0, 0.0, 0.07), vec3(0.3, 0.05, 0.45), smoothstep(0.0, 0.8, cold)) * 0.9;
			}
		}
	}

	// ZIELFERNROHR (2026-11-25): Ferne löst sich exakt in den Fernrohrhimmel auf (§4.8) – dieselbe Funktion wie die Kuppel, also
	// keine Naht. RADIALER Abstand statt der Ebenen-Tiefe dc: Die Kuppel ist eine Kugel (scope_sky.gdshader schreibt ihre Tiefe exakt
	// auf r = fade_end + 10); mit dc stünde die Stadt bei 1x in den Bildecken (dc = 0,8 · Abstand) nur halb überblendet direkt neben
	// der Kuppel. Die Kuppel selbst (radial fade_end + 10) bleibt unberührt und behält ihre Tiefenschärfe.
	if (scope_fade_end > 0.0 && dc < scope_fade_end + 9.0) {
		vec4 vr = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, 0.0, 1.0);
		vec3 dir_v = normalize(vr.xyz / vr.w);
		float dr = dc / max(-dir_v.z, 0.0001);
		if (dr < scope_fade_end + 9.0) {
			vec3 dir_w = normalize(mat3(INV_VIEW_MATRIX) * dir_v);
			float f = smoothstep(scope_fade_begin, scope_fade_end, dr) * ss_intro;
			col = mix(col, ss_sky(dir_w, INV_VIEW_MATRIX[3].xyz, TIME), f);
			edge *= 1.0 - f;
		}
	}

	// --- Bildstörungen ---
	vec2 cell = floor(FRAGCOORD.xy);
	float noise = hash21(cell + vec2(fract(TIME * 7.13) * 911.0, fract(TIME * 3.71) * 577.0));
	if (interference > 0.0) {
		col *= 1.0 - 0.22 * interference * step(1.0, mod(cell.y, 2.0));          // Scanlines
		col += (noise - 0.5) * 0.08 * interference;                               // Bildrauschen
		float roll = fract(SCREEN_UV.y - TIME * 0.18) - 0.5;                      // wandernder heller Balken
		col *= 1.0 + 0.25 * interference * exp(-roll * roll * 150.0);
		col *= 1.0 + (hash11(floor(TIME * 20.0)) - 0.5) * 0.08 * interference;   // Flackern
	}
	if (amount > 0.0) {
		col = mix(col, sweep_color * noise * 1.2, amount * amount * 0.6);        // Schnee in der Farbe des neuen Modus
		col *= 1.0 + amount * 0.6;                                                 // Aufblitzen
	}
	if (sweep >= 0.0) {
		float d = SCREEN_UV.y - sweep;
		float bar = exp(-d * d * 6000.0) * 2.5 + step(d, 0.0) * exp(d * 14.0) * 0.35;  // Linie + Nachleuchten
		col += sweep_color * bar;
	}
	col = max(col, vec3(0.0));

	if (dither_levels > 0.0) {
		// HDR auf 0..1 stauchen und in den Gamma-Raum (wahrnehmungsnah) bringen,
		// dort quantisieren + dithern, dann zurück nach linear/HDR (Glow bleibt erhalten)
		ivec2 p = ivec2(FRAGCOORD.xy) % 4;
		float threshold = (BAYER[p.y * 4 + p.x] + 0.5) / 16.0 - 0.5;
		vec3 t = pow(col / (1.0 + col), vec3(1.0 / 2.2));
		t = floor(t * dither_levels + threshold) / dither_levels;
		t = clamp(t, 0.0, 0.985);
		t = pow(t, vec3(2.2));
		col = t / (1.0 - t);
	}

	// In den Sichtmodi keine Umrisse über Wärmequellen – kleine Figuren würden sonst ganz zur Linie
	if (view_mode != 0 && hot) {
		edge = 0.0;
	}
	vec3 line = outline_color;
	if (colored_outlines && view_mode == 0) {
		// dunkelste Farbe aus der Nachbarschaft, stark abgedunkelt -> Linie passt zur Fläche
		vec3 darkest = col;
		for (int i = 0; i < 4; i++) {
			vec3 c = texture(screen_tex, uv + offsets[i]).rgb;
			if (dot(c, vec3(0.299, 0.587, 0.114)) < dot(darkest, vec3(0.299, 0.587, 0.114))) {
				darkest = c;
			}
		}
		// weniger Cartoon: die Linie bleibt eine dunklere Variante der Fläche statt fast Schwarz
		line = darkest / (1.0 + darkest) * 0.42;
		edge *= 1.0 - 0.5 * smoothstep(outline_fade_start, outline_fade_end, dc);
	}
	vec3 result = mix(col, line, edge * outline_strength * (1.0 - amount));
	ALBEDO = mix(result, vec3(0.0), bh_shadow) + bh_light;
}
