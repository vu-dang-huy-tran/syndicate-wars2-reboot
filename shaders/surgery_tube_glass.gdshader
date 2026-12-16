// surgery_tube_glass.gdshader – Milchglas der OP-Röhre im CYBER LAB (scripts/effects/surgery_tube.gd).
// Nutzer 2026-10-12: „Beim Upgrade fährt eine Röhre von der Decke herunter und umschließt den Agenten. Dann wird in der
// Röhre gearbeitet. Coole Effekte.“ – „Man sieht einen Roboterarm, der in der Röhre an meinem Agenten operiert. Man sieht
// nur SCHATTEN.“ – „In der Röhre kniet der Agent nicht mehr, er schwebt, alle Gliedmaßen ausgestreckt.“
//
// WIE „NUR SCHATTEN“ ENTSTEHT (Technik, bewusst so gewählt):
// Das Glas ist MILCHIG und VON INNEN beleuchtet – und es deckt ganz (ALPHA 1). Was drinnen ist, malt dieses Glas als dunklen
// Schattenriss: Für jedes Bildpunkt-Stück liest es den Tiefenpuffer (hint_depth_texture, die Tiefe der undurchsichtigen
// Welt), rechnet die Weltstelle zurück und fragt, ob sie IM ZYLINDER liegt (Radius, über dem Boden, unter dem Deckel).
// Zwölf Abtastungen in einer Scheibe ergeben den Rand, dessen Unschärfe mit dem Abstand hinter der Scheibe wächst
// (Milchglas: was dicht am Glas ist, zeichnet sich schärfer ab, was tiefer liegt, verschwimmt).
// WARUM SO und nicht anders:
//   - Keine fremden Materialien anfassen: Der Körper des Agenten (Rig, Klon-Kopie, Overlays von Bekehrung/Röntgen, Mantel)
//     und Roboterarm/Kabel bleiben, wie sie sind – sie müssen nur undurchsichtig im Tiefenpuffer stehen. Nichts zu merken,
//     nichts zurückzustellen, kein Streit mit clone_fx/conversion_fx/vision_modes.
//   - Kein Schattenlicht: Ein Punktlicht mit Schattenwurf hinter dem Agenten bräuchte einen Würfel-Schattenatlas (6 Durchgänge)
//     und je nach Kamera-Drehung eine andere Lage – und die Figuren werfen im Spiel gar keine Schatten auf durchscheinende Flächen.
//   - UMRISS-PASS: outline_dither.gdshader liegt als ERSTES im Transparent-Durchgang (render_priority -128) und zeichnet die
//     Comic-Linien des Agenten. Dieses Glas kommt danach und deckt sie zu – drinnen bleibt nur der Schatten. Die Linien
//     des Glases selbst macht der dunkle Saum an der Zylinderkante (unten), damit es zum Comic-Look passt.
//   - Pixel-Viewport: alles in Bildpunkten des Viewports (VIEWPORT_SIZE), die Unschärfe wird aus Metern in Bildpunkte
//     umgerechnet – sie bleibt beim Zoomen gleich groß am Körper.
// LICHT DURCH DAS GLAS: Werkzeugblitz, Laserlinie und Funken sind KEINE eigenen Leuchtkörper vor dem Glas, sondern werden
// hier als weiche Lichtflecken gerechnet: Abstand des Sehstrahls zum Lichtpunkt, der Hof wächst mit der Tiefe hinter der
// Scheibe. Liegt der Körper zwischen Glas und Licht, dringt nur ein Rest durch. So sieht man sie DURCH das Milchglas.
// HELLIGKEIT (Glow-Schwelle Config.GLOW_THRESHOLD 1,6): Die Glasfläche bleibt weit unter 1 – eine leuchtende Fläche wäre in
// der Palette sofort ein weißer Zylinder. Über der Schwelle liegen nur kleine Spitzen: Kern des Blitzes, Laserkern, Funken,
// die Spitze des Fortschrittsstreifens.
// SICHTPRÜFUNG 2026-10-13: Schon 0,75 Leuchtdichte (linear) ist nach AgX + Palette (pixel_palette, Lichter-Knie 0,72) zu
// hell – das Glas kam als lavendelweißer Zylinder an, der Dampf als PFIRSICH (die hellen Palettenfarben 207/205/230 und
// 242/199/166). Darum bleibt alles Flächige in MITTELTÖNEN (höchstens ~0,5), Schatten fast schwarz (bis 97 % Deckung).
// BREITERE RÖHRE (Nutzer 2026-10-13: „Mach die Röhre breiter – sonst ragen die Arme raus“, Radius 0,64 -> 1,02): Der Körper
// schwebt jetzt rund 0,4 m tiefer hinter der Scheibe. Weichheit und Aufhellung des Schattenrisses rechnen deshalb mit dem
// Abstand hinter dem Glas RELATIV zum Radius (REF_RADIUS = die Röhre, an der der Look abgestimmt wurde).
// HOCHWERTIGER (Nutzer 2026-10-13: „Das Blau sieht noch etwas BILLIG aus“): statt flächigem Neon-Cyan (0,13/0,56/0,54)
//   - ein dunkles, entsättigtes GRAPHIT-TÜRKIS als Grund,
//   - LICHT VON OBEN: das Gehäuse leuchtet ins Glas, nach unten fällt es ab,
//   - GEGENLICHT hinter dem Körper (halo_y, backlight): ein weicher heller Hof genau dort, wo der Sehstrahl die Achse kreuzt –
//     der Schattenriss steht davor mit vollem Kontrast,
//   - dünne helle SPIEGELSTREIFEN (senkrecht, fest zur Kamera wie eine Reflexion) und ein Fresnel-Saum an den Kanten,
//   - feines Milchglas-KORN und ein paar KONDENSTROPFEN (unten dichter),
//   - dunkle GUNMETAL-STREBEN (vier senkrechte) und RINGE (Fuß, oben, Deckel) mit Lichtkante, die die Fläche gliedern,
//   - WARME Schweißblitze (tool_color kommt je Bild von der Röhre: Kontrolllicht türkis, Blitz weiß-orange) als Kontrast.
// SCHÄRFERE SILHOUETTE (Nutzer 2026-10-13: „Der Agent ist während der OP NACKT – verbessere die Silhouetten“): Die
// Unschärfe ist auf ein gutes Viertel gesunken (Körper in der Röhrenmitte: ~2 statt ~7,6 cm), damit Finger, Daumen, Gelenke
// und die dünnen Kabel lesbar bleiben; die Tiefenabhängigkeit (hinten weicher) bleibt.
// depth_draw_always: Das Glas schreibt im Transparent-Durchgang Tiefe. Durchscheinendes IN der Röhre (Haarsträhnen, Nebel,
// Partikel), das nach dem Glas gezeichnet würde, fällt so am Tiefentest durch und blitzt nicht vor dem Milchglas auf. Der
// Umriss-Pass liest die Tiefe von VOR dem Transparent-Durchgang und bleibt unberührt; dieser Shader liest dieselbe Kopie.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

const float REF_RADIUS = 0.64;         // Radius, an dem Schatten abgestimmt wurden (siehe Kopf, BREITERE RÖHRE)

// Farben (siehe Kopf, HOCHWERTIGER) – alle flächigen in Mitteltönen.
// SICHTPRÜFUNG 2026-10-13 (Fensterlauf, Labor im Hellen): Mit den ersten Werten (Licht oben 0,15/0,34/0,35, Hof 0,2/0,42/0,42,
// Hof 0,62 m breit) kam das Glas als FLÄCHIGES helles Aqua an (gemessen 73/175/180, Sättigung 0,6) und oben um den Kopf als
// blassweißer Fleck (189/207/218) – der weite Hof lag über der ganzen Röhre, der Graphit-Grund war nirgends zu sehen. Die
// Kette AgX + Palette hebt Mitteltöne hier etwa um das 1,6-Fache. Jetzt: Hof enger (halo_at) und kühler-grauer, Licht von
// oben schwächer und kürzer, Grund etwas entsättigt, die Flüssigkeit kaum noch grün.
const vec3 GLASS_BASE = vec3(0.042, 0.08, 0.088);   // Graphit-Türkis, Leuchtdichte ~0,073
const vec3 TOP_LIGHT = vec3(0.11, 0.21, 0.23);      // Licht aus dem Gehäuse (am Deckel, fällt nach unten ab)
const vec3 HALO = vec3(0.18, 0.32, 0.34);           // Gegenlicht hinter dem Körper
const vec3 SHADOW = vec3(0.004, 0.012, 0.015);
const vec3 METAL = vec3(0.04, 0.045, 0.05);         // Gunmetal der Streben und Ringe
const vec3 METAL_EDGE = vec3(0.13, 0.22, 0.23);     // Lichtkante darauf
const vec3 STREAK = vec3(0.4, 0.64, 0.64);          // Spiegelstreifen (dünn)
const vec3 WARM = vec3(1.0, 0.55, 0.22);            // Streulicht der Schweißblitze im Glas

uniform vec3 tint = vec3(0.36, 0.9, 0.82);
uniform vec3 magenta = vec3(1.0, 0.32, 0.86);
uniform vec3 base_world = vec3(0.0);   // Fußpunkt der Röhrenachse (Boden unter dem Agenten), Welt
uniform float radius = 1.02;
uniform float top_y = 2.88;            // Oberkante über dem Fuß (m)
uniform float bottom_y = 0.0;          // aktuelle Unterkante über dem Fuß (m) – die Röhre fährt von oben herunter
uniform float level = 1.0;             // Deckkraft gesamt
uniform float progress = 0.0;          // Fortschritt der OP 0..1 (Streifen)
uniform float strip = 0.0;             // Streifen ein 0..1
uniform float fluid = 0.0;             // Füllhöhe der Flüssigkeit über dem Fuß (m)
uniform float steam = 0.0;             // Dampf am Ende 0..1
uniform float shatter = 0.0;           // Tod: 0..1 Risse blitzen, dann ist das Glas weg
uniform float flicker = 0.0;           // Schweißblitz: warmes Streulicht im Glas
uniform float seal = 0.0;              // Dichtung am Fuß leuchtet 0..1
uniform float shadow_floor = 0.11;     // darunter zählt nichts als Schatten (Boden, Auswahlring bis 0,1 m)
uniform float halo_y = 1.55;           // Höhe der Körpermitte über dem Fuß (Gegenlicht)
uniform float backlight = 0.0;         // Gegenlicht 0..1
uniform vec4 tool_glow = vec4(0.0);    // xyz Werkzeugspitze (Welt), w Stärke
uniform vec3 tool_color = vec3(1.0, 0.56, 0.24);
uniform vec3 spark_color = vec3(1.0, 0.68, 0.36);
uniform vec3 laser_a = vec3(0.0);
uniform vec3 laser_b = vec3(0.0);
uniform float laser = 0.0;
uniform vec4 sparks[8];                // xyz Welt, w Leben 0..1 (0 = aus)
uniform float seed = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Quadrat (pow mit negativer Basis ist in GLSL undefiniert)
float sq(float x) {
	return x * x;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.6 + vnoise(p * 2.13 + 7.1) * 0.3 + vnoise(p * 4.37 + 3.3) * 0.1;
}

// Weltstelle hinter einem Bildpunkt aus dem Tiefenpuffer (Godot >= 4.3: NDC-z 0..1, Reversed-Z – wie outline_dither)
vec3 world_at(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	return (inv_view * vec4(v.xyz, 1.0)).xyz;
}

// Liegt p im Inneren der Röhre? Weich zur Wand hin (sonst flackert der Rand bei Haaresbreite).
float inside(vec3 p) {
	vec3 q = p - base_world;
	float r = length(q.xz);
	return (1.0 - smoothstep(radius - 0.015, radius + 0.005, r)) * step(shadow_floor, q.y) * step(q.y, top_y);
}

// Wie dunkel ein Stück Schatten ist: dicht am Glas fast schwarz, tief drinnen etwas heller (Milchglas streut) – nur wenig,
// sonst liest sich der Riss als Figur statt als Schatten. Tiefe relativ zum Radius (siehe Kopf, BREITERE RÖHRE).
float darkness(float behind) {
	float k = radius / REF_RADIUS;
	return mix(1.0, 0.82, smoothstep(0.25 * k, 1.1 * k, behind));
}

// Lichtpunkt g hinter dem Glas, gesehen vom Strahl o + dir*t: Hof wächst mit der Tiefe t (size + spread*t), die Spitze
// wird dabei schwächer (dieselbe Lichtmenge auf mehr Fläche)
float glow_point(vec3 g, vec3 o, vec3 dir, float size, float spread) {
	vec3 rel = g - o;
	float t = max(dot(rel, dir), 0.0);
	vec3 perp = rel - dir * t;
	float s = size + spread * t;
	return exp(-dot(perp, perp) / (s * s)) * (size / s);
}

// Lichtlinie a..b (Laser): nächster Punkt zwischen Sehstrahl und Strecke
float glow_line(vec3 a, vec3 b, vec3 o, vec3 dir, float size, float spread) {
	vec3 v = b - a;
	float c = dot(v, v);
	if (c < 0.000001) {
		return glow_point(a, o, dir, size, spread);
	}
	vec3 w0 = o - a;
	float bb = dot(dir, v);
	float d = dot(dir, w0);
	float e = dot(v, w0);
	float den = c - bb * bb;
	float tc = den > 0.00001 ? clamp((e - bb * d) / den, 0.0, 1.0) : 0.0;
	vec3 q = a + v * tc;
	float sc = max(dot(q - o, dir), 0.0);
	vec3 perp = o + dir * sc - q;
	float s = size + spread * sc;
	return exp(-dot(perp, perp) / (s * s)) * (size / s);
}

// Gegenlicht: Wo kreuzt der Sehstrahl die Röhrenachse (waagerechter Abstand, Höhe dort)? Ein weiter weicher Hof um die
// Körpermitte plus ein engerer Kern – der Körper steht genau davor (siehe Kopf, HOCHWERTIGER).
float halo_at(vec3 q, vec3 dir) {
	vec2 dxz = dir.xz;
	float l2 = max(dot(dxz, dxz), 0.0001);
	float tc = -dot(q.xz, dxz) / l2;
	vec3 pc = q + dir * tc;
	float d = length(pc.xz);
	float dy = pc.y - halo_y;
	float wide = exp(-sq(d / 0.46) - sq(dy / 0.8));
	float core = exp(-sq(d / 0.25) - sq(dy / 0.45));
	return wide * 0.7 + core * 0.3;
}

void fragment() {
	vec3 dir = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 q = wpos - base_world;
	float h = q.y;
	float ang = atan(q.z, q.x);
	vec3 cam_q = CAMERA_POSITION_WORLD - base_world;
	float rel = mod(ang - atan(cam_q.z, cam_q.x) + PI, TAU) - PI;
	// Blick auf die Wand, waagerecht gerechnet: 1 = Mitte der Röhre, 0 = Kante (die Neigung der Kamera zählt nicht)
	vec2 to_cam = CAMERA_POSITION_WORLD.xz - wpos.xz;
	float facing = clamp(dot(normalize(q.xz), normalize(to_cam)), 0.0, 1.0);
	float edge = 1.0 - facing;
	float t = TIME;

	// --- 1. SCHATTENRISS aus dem Tiefenpuffer ---------------------------------------------------------------
	vec2 uv = SCREEN_UV;
	vec3 p0 = world_at(uv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float in0 = inside(p0);
	float behind0 = max(dot(p0 - wpos, dir), 0.0);
	float est = mix(radius, behind0, in0);
	// Weichheit relativ zum Radius (siehe Kopf, BREITERE RÖHRE), seit SCHÄRFERE SILHOUETTE ein gutes Viertel davon
	float blur_m = 0.006 + 0.022 * est * REF_RADIUS / radius;
	float px = blur_m * PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y / max(-VERTEX.z, 0.05);
	px = clamp(px, 0.75, 6.0);
	float acc = in0 * darkness(behind0);
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 2.39996 + seed;
		float rr = sqrt((float(i) + 0.5) / 12.0);
		vec2 off = vec2(cos(a), sin(a)) * rr * px / VIEWPORT_SIZE;
		vec2 tuv = clamp(uv + off, vec2(0.0), vec2(1.0));
		vec3 p = world_at(tuv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		float b = max(dot(p - wpos, dir), 0.0);
		acc += inside(p) * darkness(b);
	}
	float shadow = acc / 13.0;

	// --- 2. MILCHGLAS: Graphit-Türkis, Licht von oben, Gegenlicht hinter dem Körper -----------------------------
	float center = pow(facing, 0.7);
	float top_glow = exp(-max(top_y - h, 0.0) / 0.65);
	float halo = halo_at(q, dir) * backlight;
	vec3 col = GLASS_BASE * (0.8 + 0.2 * center) + TOP_LIGHT * top_glow * (0.55 + 0.45 * center) + HALO * halo;
	// langsames Schimmern (Konvektion im Glas) und feines Milchglas-Korn (fest am Glas, etwa zentimetergroß)
	float n = fbm(vec2(ang * 2.2 + seed, h * 1.6 - t * 0.25));
	col *= 0.93 + 0.12 * n;
	col *= 0.965 + 0.07 * hash(floor(vec2(ang * radius, h) * 85.0) + seed);
	// Flüssigkeit: dichteres, einen Hauch grüneres Türkis, aufsteigende Bläschen, feiner Spiegel an der Oberfläche
	float in_fluid = 1.0 - smoothstep(fluid - 0.015, fluid + 0.015, h);
	col = mix(col, col * vec3(0.86, 1.03, 1.03) + vec3(0.0, 0.008, 0.01), in_fluid * 0.7);
	vec2 bp = vec2(ang * radius * 14.0, h * 9.0 - t * 2.2);
	vec2 cell = floor(bp);
	vec2 f = fract(bp) - 0.5;
	float rnd = hash(cell + seed);
	vec2 bc = vec2(rnd - 0.5, fract(rnd * 7.3) - 0.5) * 0.6;
	float bub = step(0.6, fract(rnd * 13.1)) * (1.0 - smoothstep(0.05, 0.16, length(f - bc)));
	col += tint * bub * in_fluid * 0.12 * (0.4 + halo);
	float men = exp(-sq((h - fluid) / 0.01)) * step(0.05, fluid) * (1.0 - step(top_y - 0.06, fluid));
	col += tint * men * 0.4;
	// Schweißblitz: warmes Streulicht, am stärksten rund ums Werkzeug, ein Hauch im ganzen Glas
	if (flicker > 0.001 && tool_glow.w > 0.001) {
		float scatter = glow_point(tool_glow.xyz, wpos, dir, 0.3, 0.55);
		col += WARM * flicker * (0.32 * scatter + 0.035);
	}
	// Dampf am Ende: das Glas beschlägt und wirbelt, die Schatten verschwimmen darin
	float sn = fbm(vec2(ang * 3.0 - t * 0.4, h * 2.4 - t * 0.9 + seed));
	float st = steam * smoothstep(0.25, 0.75, sn + steam * 0.35);
	col = mix(col, vec3(0.19, 0.31, 0.32) * (0.8 + 0.4 * top_glow), st * 0.75);
	shadow *= 1.0 - 0.75 * steam;
	col = mix(col, SHADOW, clamp(shadow, 0.0, 0.97));

	// --- 3. LICHT DURCH DAS GLAS: Werkzeug, Laser, Funken ------------------------------------------------------
	vec3 glow = vec3(0.0);
	if (tool_glow.w > 0.001) {
		float g = tool_glow.w * glow_point(tool_glow.xyz, wpos, dir, 0.03, 0.22);
		float tg = max(dot(tool_glow.xyz - wpos, dir), 0.0);
		if (in0 > 0.5 && behind0 < tg - 0.04) {
			g *= 0.35;   // der Körper steht davor: nur gestreuter Rest
		}
		glow += tool_color * g * 2.2;
	}
	if (laser > 0.001) {
		glow += magenta * laser * glow_line(laser_a, laser_b, wpos, dir, 0.008, 0.08) * 2.0;
	}
	for (int i = 0; i < 8; i++) {
		if (sparks[i].w > 0.001) {
			glow += spark_color * sparks[i].w * glow_point(sparks[i].xyz, wpos, dir, 0.01, 0.12) * 2.4;
		}
	}
	col += glow;

	// --- 4. OBERFLÄCHE: Kondenstropfen, Spiegelstreifen, Fresnel ------------------------------------------------
	// Tropfen (fest am Glas, unten und im Dampf dichter): dunkler Körper (bricht das Licht), heller Glanzpunkt oben
	vec2 dp = vec2(ang * radius, h) / 0.055;
	vec2 dcell = floor(dp);
	vec2 df = fract(dp) - 0.5;
	float dr = hash(dcell + seed * 3.1 + 17.0);
	float density = 0.05 + 0.08 * (1.0 - smoothstep(0.2, 1.2, h - bottom_y)) + 0.1 * steam;
	if (dr < density) {
		vec2 dc = vec2(fract(dr * 91.7) - 0.5, fract(dr * 53.3) - 0.5) * 0.4;
		float drad = 0.17 + 0.13 * fract(dr * 31.7);
		float drop = 1.0 - smoothstep(drad - 0.06, drad, length(df - dc));
		col = mix(col, col * 0.62, drop * 0.8);
		float hl = 1.0 - smoothstep(0.0, drad * 0.5, length(df - dc - vec2(-0.3, 0.35) * drad));
		col += STREAK * hl * drop * 0.6;
	}
	// Spiegelstreifen: senkrecht, fest zur Kamera (Reflexion einer Lichtleiste), oben kräftiger, leicht unterbrochen
	float sx = sin(rel);
	float sheen = (0.45 + 0.55 * top_glow) * (0.8 + 0.2 * vnoise(vec2(h * 3.0, 1.7 + seed)));
	// Breiten in Radius-Anteilen: ~1 bis 2,5 cm – schmal, aber beim Startzoom (~1,8 cm je Bildpunkt) noch ganze Pixel
	float streaks = (1.0 - smoothstep(0.008, 0.026, abs(sx + 0.55))) * 0.85
		+ (1.0 - smoothstep(0.004, 0.014, abs(sx + 0.68))) * 0.55
		+ (1.0 - smoothstep(0.006, 0.02, abs(sx - 0.8))) * 0.7;
	col += STREAK * streaks * sheen;
	// Fresnel: heller Saum knapp innerhalb der Kante
	col += vec3(0.08, 0.2, 0.21) * smoothstep(0.55, 0.88, edge) * (1.0 - smoothstep(0.9, 0.965, edge)) * (0.6 + 0.4 * top_glow);

	// --- 5. RAHMEN: Gunmetal-Streben, Ringe, Fortschrittsstreifen, Kante -----------------------------------------
	// vier senkrechte Streben (fest an der Röhre), eine Lichtkante auf der Seite zur Kamera
	float seg = TAU / 4.0;
	float da = (fract((ang - 0.785) / seg + 0.5) - 0.5) * seg * radius;   // Meter bis zur nächsten Strebe, mit Vorzeichen
	float strut = 1.0 - smoothstep(0.015, 0.02, abs(da));
	float lit_side = sign(rel) * -1.0;
	float strut_edge = (1.0 - smoothstep(0.003, 0.007, abs(da - lit_side * 0.012))) * strut;
	vec3 metal = METAL * (0.8 + 0.8 * top_glow) + METAL_EDGE * strut_edge * (0.5 + 0.5 * facing);
	col = mix(col, metal, strut);
	// Ringe: Fuß (fährt mit der Unterkante), ein Ring knapp unter dem Gehäuse (sitzt auf der ausgefahrenen Röhre), Deckel
	float hb = h - bottom_y;
	float foot = 1.0 - step(0.06, hb);
	float upper_ring = 1.0 - smoothstep(0.015, 0.02, abs(hb - (top_y - 0.62)));
	float cap = step(top_y - 0.05, h);
	float rings = max(max(foot, upper_ring), cap);
	float ring_edge = (1.0 - smoothstep(0.003, 0.007, abs(hb - 0.055))) * foot
		+ (1.0 - smoothstep(0.003, 0.007, abs(hb - (top_y - 0.62) - 0.014))) * upper_ring;
	col = mix(col, METAL * (0.8 + 0.8 * top_glow) + METAL_EDGE * clamp(ring_edge, 0.0, 1.0), rings);
	col += tint * seal * 1.7 * exp(-sq((hb - 0.025) / 0.008));
	// FORTSCHRITT: senkrechter Streifen links von der Mitte (vom Spieler aus gesehen), füllt sich von unten
	float fx = (rel - 0.62) * radius;
	float band = 1.0 - smoothstep(0.012, 0.019, abs(fx));
	float s0 = bottom_y + 0.3;
	float s1 = top_y - 0.7;
	float sv = (h - s0) / max(s1 - s0, 0.01);
	float in_strip = band * step(0.0, sv) * step(sv, 1.0) * strip;
	float filled = step(sv, progress);
	float ticks = step(0.88, fract(sv * 10.0));
	vec3 strip_col = mix(METAL + tint * ticks * 0.06, tint * 0.95, filled);
	strip_col += mix(tint, magenta, 0.5) * exp(-sq((sv - progress) * (s1 - s0) / 0.02)) * 1.3;
	col = mix(col, strip_col, in_strip);
	// Kante: außen ein dunkler Saum wie die Comic-Umrisse
	col = mix(col, vec3(0.015, 0.03, 0.035), smoothstep(0.9, 0.97, edge));

	// --- 6. BRUCH (Tod): Rissnetz blitzt auf, dann ist das Glas weg ---------------------------------------------
	float alive = 1.0 - smoothstep(0.25, 1.0, shatter);
	if (shatter > 0.0) {
		float ridge = 1.0 - abs(vnoise(vec2(ang * 9.0, h * 6.0) + seed) * 2.0 - 1.0);
		col += vec3(0.6, 0.9, 0.9) * smoothstep(0.9, 0.99, ridge) * (1.0 - shatter) * 2.0;
	}

	ALBEDO = col;
	ALPHA = clamp(level * alive, 0.0, 1.0);
}
