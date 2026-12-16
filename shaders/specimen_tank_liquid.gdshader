// specimen_tank_liquid.gdshader – Glas und Nährlösung der PRÄPARATTANKS im CYBER LAB (scripts/world/specimen_tanks.gd).
// Nutzer 2026-10-13: „Rebuild the cyber lab so that ROBOT BODY PARTS are visible in OTHER EXPERIMENT TUBES.“
// Anders als die OP-Röhre (surgery_tube_glass: Milchglas, deckt ganz, zeigt nur Schatten) ist dieses Glas KLAR – man soll das
// Präparat darin SEHEN. Darum:
//   - Die Flüssigkeit färbt nach der STRECKE, die der Sehstrahl in ihr zurücklegt (Ein- bis Austritt am Zylinder, analytisch),
//     und die Strecke endet am Undurchsichtigen dahinter (Tiefenpuffer, wie die OP-Röhre). Vor dem Präparat liegen nur ein paar
//     Zentimeter Lösung – dort bleibt es klar (Deckung ~0,2); wo der Blick durch den ganzen Tank geht, steht die Lösung als
//     farbiger Körper da (bis ~0,45). Das Teil liest sich so von selbst als „klarer Kern im grünen Wasser“.
//   - Licht kommt aus dem Sockel: die Lösung leuchtet unten und fällt nach oben ab (Mitteltöne, siehe HELLIGKEIT).
//   - Bläschen steigen in drei Strömen auf; sie werden an der Stelle geprüft, an der der Sehstrahl dem Strom am nächsten kommt
//     (zwei Kandidaten je Strom) – sechs Abstandsrechnungen je Bildpunkt, kein Partikelsystem, keine Knoten.
//   - Über der Füllhöhe ein Luftspalt: heller Meniskus am Glas, die Oberfläche als getönte Ellipse, Kondenstropfen.
//   - Glas: Spiegelstreifen fest zur Kamera, Fresnel-Saum und ein dunkler Rand an der Silhouette – der Umriss-Pass
//     (outline_dither, ERSTES im Transparent-Durchgang) zeichnet Durchsichtiges nicht, der Rand ist der Comic-Umriss des Glases.
// Das Wabern („slight refraction/wobble“) sitzt im Präparat selbst (specimen_tank_part.gdshader): Ein Bildschirm-Versatz hier
// würde die Umrisslinien des Teils verlieren – die Kopie des Bildschirms entsteht VOR dem Umriss-Pass.
// HELLIGKEIT (Glow-Schwelle 1,6, Lichter-Knie der Palette 0,72): alles Flächige bleibt in Mitteltönen (Lösung höchstens ~0,4 im
// Kanal der Tönung) – heller kam schon das Glas der OP-Röhre als lavendelweißer Zylinder an. Nur Bläschen und Meniskus sind
// kleine helle Spitzen.
// ALPHA *= statt ALPHA =: ALPHA beginnt mit 1 - GeometryInstance3D.transparency, und darüber blendet building_interiors die
// Etage ein (interior_geometry). Mit „=“ stünde der Tank beim Aufschneiden sofort voll da.
// STROM (power_grid.gd, Nutzer 2026-10-13: „no power there any more: everything DARK there“): powered = 0 (PowerGrid stellt es
// je Mesh) – das Licht aus dem Sockel geht auf 10 %, Bläschen und Meniskus auf ein Drittel; die Lösung bleibt als dunkler,
// getönter Körper stehen (Deckung unverändert).
// DECKE (lab_conveyor.gd, Nutzer 2026-10-13: „driven up INTO the ceiling“): Über ceiling_y (Welt) fällt das Glas weg – die Kapsel
// fährt in den Deckenschlitz. Vorgabe = keine Decke (im Dock kommt keine Kapsel an die Decke).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform vec3 tint = vec3(0.2, 1.0, 0.45);   // Farbe der Lösung (Neon der Etage, in der Klinik ein Türkis)
uniform float radius = 0.42;                // Innenradius des Glases (m) = Radius des Zylinder-Meshes
uniform float height = 1.7;                 // Glashöhe (m), Mesh mittig um den Knoten
uniform float fill = 1.48;                  // Füllhöhe über der Unterkante des Glases (m)
uniform float motion = 1.0;                 // Config.INTERIOR_MOTION: 0 = Bläschen und Schimmern stehen
// Takt je Kapsel (siehe specimen_tank_part.gdshader, phase_cell): fest an der Kapsel, damit die Bläschenströme beim Transport an
// der Hängebahn (lab_conveyor.gd) nicht alle 10 cm springen. 0 = alter Weg über die Weltlage.
instance uniform vec2 phase_cell = vec2(0.0);
instance uniform float powered = 1.0;
instance uniform float ceiling_y = 100000.0;

const vec3 STREAK = vec3(0.34, 0.46, 0.46);   // Spiegelstreifen (dünn)
const vec3 RIM_DARK = vec3(0.012, 0.025, 0.028);

varying vec3 wpos;
varying vec3 axis0;   // Weltpunkt der Achse auf der Unterkante des Glases
varying flat vec2 v_cell;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis0 = (MODEL_MATRIX * vec4(0.0, -0.5 * height, 0.0, 1.0)).xyz;
	v_cell = abs(phase_cell.x) + abs(phase_cell.y) > 0.0 ? phase_cell : floor(axis0.xz * 10.0) * 0.1;
}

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

// Weltstelle hinter einem Bildpunkt aus dem Tiefenpuffer (Godot >= 4.3: NDC-z 0..1, Reversed-Z – wie die OP-Röhre)
vec3 world_at(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	return (inv_view * vec4(v.xyz, 1.0)).xyz;
}

// Schicht (Farbe c, Deckung a) über das bisher Gesammelte legen – vormultipliziert, damit die Schichten sich nicht aufaddieren
void over(inout vec3 acc, inout float cover, vec3 c, float a) {
	a = clamp(a, 0.0, 1.0);
	acc = c * a + acc * (1.0 - a);
	cover = a + cover * (1.0 - a);
}

void fragment() {
	if (wpos.y > ceiling_y) {
		discard;
	}
	float pw = mix(0.1, 1.0, powered);        // Licht aus dem Sockel
	float pw_soft = mix(0.33, 1.0, powered);  // Bläschen und Meniskus (sie spiegeln auch das Raumlicht)
	// IM TANKRAUM gerechnet (Drehung aus MODEL_MATRIX, keine Skalierung): An der Hängebahn (lab_conveyor.gd) pendelt die Kapsel
	// ein paar Grad – mit Weltachsen stünde der gerechnete Zylinder dann schief im Glas. Für einen stehenden Tank ändert das
	// nur, wo die Bläschenströme um die Achse liegen.
	mat3 inv_rot = transpose(mat3(MODEL_MATRIX));
	vec3 dir_w = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 dir = inv_rot * dir_w;
	vec3 q = inv_rot * (wpos - axis0);
	float h = q.y;
	float t = TIME * motion;
	float seed = hash(v_cell + 0.37);   // je Tank ein anderer Takt

	// --- 1. STRECKE IN DER LÖSUNG --------------------------------------------------------------------------------
	// Austritt auf der Rückseite des (unendlichen) Zylinders um die Achse
	vec2 o = q.xz;
	vec2 d = dir.xz;
	float a2 = max(dot(d, d), 0.00001);
	float b2 = dot(o, d);
	float c2 = dot(o, o) - radius * radius;
	float t_far = (-b2 + sqrt(max(b2 * b2 - a2 * c2, 0.0))) / a2;
	// Undurchsichtiges dahinter (Präparat, Sockel, Kabel, Wand): dort endet der Weg
	vec3 p_op = world_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float t_op = max(dot(p_op - wpos, dir_w), 0.0);
	float t_end = min(t_far, t_op);
	// Luftspalt: Über der Füllhöhe taucht der Strahl erst am Spiegel ein (die Kamera blickt immer von oben)
	float t_in = 0.0;
	if (h > fill) {
		t_in = dir.y < -0.0001 ? (fill - h) / dir.y : 1000000.0;
	}
	float path = max(t_end - t_in, 0.0);
	float y_mid = h + dir.y * (t_in + 0.5 * path);

	float ang = atan(q.z, q.x);
	// SICHTPRÜFUNG 2026-10-13 (Fensterlauf, Testkarte): Mit Lösung 0,07 + 0,30 x Sockellicht und Deckung bis 0,8 x Strecke stand
	// das Teil hinter einer hellen Aqua- bzw. Giftgrün-Fläche, nur die Gelenke waren zu lesen. Jetzt dunkler und dünner – die
	// Lösung trägt die Farbe, das Teil den Kontrast.
	float base_glow = exp(-max(y_mid, 0.0) / 0.4);        // Licht aus dem Sockel, nach oben abfallend
	float shimmer = vnoise(vec2(ang * 2.0 + seed * 9.0, h * 3.0 - t * 0.45));
	float absorb = 1.0 - exp(-path * 1.0);                // 0,84 m Durchmesser -> 0,57; vor dem Präparat (~0,25 m) -> 0,22
	vec3 acc = tint * (0.035 + 0.16 * base_glow) * (0.85 + 0.3 * shimmer) * pw;
	float cover = absorb * (0.42 + 0.2 * base_glow);

	// --- 2. BLÄSCHEN: drei Ströme, je Strom die zwei Bläschen nahe der dichtesten Stelle des Strahls ---------------------
	for (int s = 0; s < 3; s++) {
		float fs = float(s);
		float sa = seed * 6.2832 + fs * 2.1;
		vec2 sp = vec2(cos(sa), sin(sa)) * radius * (0.5 + 0.22 * fract(seed * 7.0 + fs * 0.37));
		vec2 w0 = o - sp;
		float tc = -dot(w0, d) / a2;
		float yc = h + dir.y * tc;
		float speed = 0.2 + 0.07 * fs;
		float spacing = 0.15 + 0.05 * fs;
		float u = (yc - t * speed) / spacing;
		for (int k = 0; k < 2; k++) {
			float idx = floor(u) + float(k);
			float yb = idx * spacing + t * speed;
			if (yb < 0.08 || yb > fill - 0.03) {
				continue;
			}
			float rnd = hash(vec2(idx, fs + seed * 13.0));
			if (rnd < 0.22) {
				continue;   // Lücken im Strom
			}
			float wob = sin(yb * 9.0 + rnd * 6.2832) * 0.02;
			vec3 bc = vec3(sp.x + wob, yb, sp.y - wob * 0.6);
			float br = 0.012 + 0.011 * rnd;
			vec3 rel = bc - q;
			float tb = dot(rel, dir);
			if (tb < 0.0 || tb > t_end) {
				continue;   // hinter dem Präparat oder außerhalb des Glases
			}
			float dd = length(rel - dir * tb) / br;
			if (dd < 1.0) {
				// Rand heller als die Mitte (Lichtbrechung an der Blasenhaut), oben am Spiegel platzen sie
				float skin = 0.55 + 0.45 * smoothstep(0.35, 0.95, dd);
				float pop = 1.0 - smoothstep(fill - 0.12, fill - 0.03, yb);
				over(acc, cover, mix(tint, vec3(0.75, 0.85, 0.85), 0.45) * (0.5 + 0.2 * base_glow) * skin * pw_soft, 0.55 * pop);
			}
		}
	}

	// --- 3. SPIEGEL: Oberfläche der Lösung (von oben durch den Luftspalt) und Meniskus am Glas ----------------------------
	if (h > fill && t_in < t_end) {
		over(acc, cover, tint * 0.22 * (0.8 + 0.4 * shimmer) * pw, 0.22);
	}
	float men = exp(-sq((h - fill) / 0.012));
	over(acc, cover, mix(tint, vec3(0.8), 0.35) * 0.55 * pw_soft, 0.65 * men);
	// Kondenstropfen im Luftspalt: dunkler Tropfen, heller Punkt
	if (h > fill + 0.015) {
		vec2 dp = vec2(ang * radius, h) / 0.035;
		vec2 dcell = floor(dp);
		float dr = hash(dcell + seed * 3.1);
		if (dr < 0.18) {
			vec2 df = fract(dp) - 0.5 - (vec2(fract(dr * 91.7), fract(dr * 53.3)) - 0.5) * 0.4;
			float drop = 1.0 - smoothstep(0.18, 0.3, length(df));
			over(acc, cover, tint * 0.1 * pw + vec3(0.12, 0.16, 0.16) * step(length(df + vec2(0.08, -0.08)), 0.09), 0.45 * drop);
		}
	}

	// --- 4. GLAS: Grundton, Spiegelstreifen (fest zur Kamera), Fresnel-Saum, dunkler Rand ---------------------------------
	vec2 to_cam = (inv_rot * (CAMERA_POSITION_WORLD - wpos)).xz;
	float facing = clamp(dot(normalize(q.xz), normalize(to_cam)), 0.0, 1.0);
	float edge = 1.0 - facing;
	over(acc, cover, vec3(0.05, 0.08, 0.085), 0.05);
	vec3 cam_q = inv_rot * (CAMERA_POSITION_WORLD - axis0);
	float rel_a = mod(ang - atan(cam_q.z, cam_q.x) + PI, TAU) - PI;
	float sx = sin(rel_a);
	float streaks = (1.0 - smoothstep(0.012, 0.032, abs(sx + 0.52))) * 0.8
		+ (1.0 - smoothstep(0.006, 0.018, abs(sx - 0.74))) * 0.55;
	float sheen = 0.6 + 0.4 * vnoise(vec2(h * 2.5, 3.1 + seed));
	over(acc, cover, STREAK, 0.55 * streaks * sheen);
	float fres = smoothstep(0.5, 0.88, edge) * (1.0 - smoothstep(0.9, 0.96, edge));
	over(acc, cover, mix(tint * 0.3 * pw, vec3(0.16, 0.22, 0.23), 0.5), 0.35 * fres);
	over(acc, cover, RIM_DARK, 0.85 * smoothstep(0.9, 0.975, edge));

	ALBEDO = acc / max(cover, 0.0001);
	ALPHA *= clamp(cover, 0.0, 0.95);
}
