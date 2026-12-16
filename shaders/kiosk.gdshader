// kiosk.gdshader – KELLEREINGANG (Kiosk) auf dem Gehweg bzw. dem Platz (Plan „Keller, Kellereingänge, Tunnel und Brücken“,
// Etappe 3, 2026-10-19). Der undurchsichtige Teil eines Kiosks aus scripts/world/underground/underground_kit.gd (kiosk):
// Pfosten, Borde, Dachrahmen, Türrahmen, Leuchtschild, Absatz – und die SCHACHTFLÄCHE, auf der die Treppe nach unten
// gemalt wird. EIN Material für alle Kiosks der Stadt (Cache in underground_kit), alles je Kiosk steht in Instanz-Uniforms
// bzw. Vertexfarben – kein Material wird verändert. Das Glas ist die zweite Oberfläche (skybridge_glass.gdshader).
//
// COLOR.rgb = Farbe, UV2.x = Leuchtstärke (0 = unbeleuchtet), UV2.y = Muster:
//   0 schlicht            1 Warnanstrich (UV in Metern)      2 Blinkfeuer           3 Lauflicht längs UV.x
//   4 SCHACHT (Treppe)    5 Leuchtschild (Rasterzeilen)     6 nur TOT: Sperrbretter (Warnanstrich)
//   7 nur TOT: rotes Warnlicht (blinkt)                      8 Absatz: Pfeilwinkel, die in den Kiosk laufen
//   9 versiegelte Haustür (sealed_door_kit): verschweißtes Blech
//
// DER SCHACHT (Muster 4) – „Interior Mapping“ statt Loch: Der Boden (Ground, Gehwegplatte) bekommt KEIN Loch (final.md E5),
// der Kiosk steht auf dem Gehweg. Über der Öffnung liegt eine waagrechte Fläche knapp über dem Gehweg; ihr Fragment-Shader
// verfolgt den Blickstrahl analytisch in eine gedachte Treppe darunter (Stufen RUN × RISE, abwärts nach -z, Seitenwände
// bei ±shaft.x, hinter shaft.z die Gehwegplatte als Decke, darunter läuft die Treppe weiter ins Dunkel). Getroffen werden
// Trittflächen (leuchtende Stufenkante), Setzstufen, Seitenwände (Neon-Handlauf parallel zur Stufenlinie) und die
// Plattenkante; je tiefer, desto dunkler, ganz unten warmes Licht von der Tür am Fuß. Bei Drehung der Kamera wandert die
// Treppe mit wie echte Tiefe – von oben liest sich der Kiosk als „hier geht es hinunter“. Kosten: höchstens STEPS Zellen
// je Pixel, nur auf der kleinen Schachtfläche.
//   Die Fläche ist reine Emission (ALBEDO 0): Laternen beleuchten das gemalte Loch nicht wie einen Boden.
//
// power (Instanz) = Strom: 1 lebt, 0 tot (sein Haus ist eingestürzt, kiosk_set_dead): alle Leuchtteile aus, dafür
// erscheinen die Sperrbretter (6) und das rote Warnlicht (7). Stärken wie tower_dressing (LIT_STRIP 2,6, LIT_LINE 2,2):
// Der Kiosk muss aus der 40°-Kamera bei Nacht als Leuchtzeichnung stehen (Nutzer: kräftig vor dezent).
// AUSNAHME SCHACHT (Nutzer 2026-10-20: „die outlines sind viel zu stark am leuchten“): Stufenkanten und Handläufe der gemalten
// Treppe leuchten wie die der echten Kiosktreppe (underground_liner line_glow, Config.UNDERGROUND_LINE_GLOW) – vorher 2,2/2,6
// mit breitem Schein, die gemalte Treppe wäre neben der echten jetzt grell. Uniform line_glow, gesetzt beim Anlegen des
// Kioskmaterials (underground_kit); Dach, Tür und Schild des Kiosks bleiben bei LIT_STRIP.
//
// open (Instanz, Etappe 3b „treppe benutzen animation, nicht beamen“) = jemand geht die ECHTE Treppe unter dem Kiosk
// (underground_kit.kiosk_set_open, weich 0 -> 1): Die gemalte Treppe der Schachtfläche fällt sofort weg (darunter steht die
// echte, eine Figur auf den Stufen darf nie unter einer gemalten Fläche liegen), und alles über OPEN_FADE_Y sowie der Bordrahmen
// der Öffnung wird GERASTERT ausgeblendet (4×4-Bayer auf dem Bildpunkt, bis OPEN_FADE): Dach, Schild, Sturz und Pfostenköpfe
// verdecken die Figur aus der 40°-Kamera nicht mehr. Gerastert statt durchsichtig, damit das Material im undurchsichtigen
// Durchlauf bleibt (Tiefe für Umriss und Abdunklung, keine Sortierung) – der Paletten-Dither des Post-Process schluckt das Raster.
// Absatz (Muster 8) und Schwelle bleiben stehen: darauf geht die Figur.
//
// Muster 9 (Etappe 4, sealed_door_kit.gd): VERSIEGELTE HAUSTÜR – verschweißtes Stahlblech mit Sicken, glimmenden Schweißnähten
// und Rostschleier; dieselbe Datei, weil die Tür dieselben Bausteine braucht (Warnanstrich 1, Leuchtschild 5).
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

// VERFALL (2026-11-30, Nutzer: „Tunnel … viel zu clean“): Gehäuse, Warnanstrich, Sperrbretter und Absatz rosten und
//   verschmutzen, an den Seitenwänden gelegentlich Graffiti (grime.gdshaderinc, Stadtteil × sw2_decay × grime_amount =
//   Config.UNDERGROUND_GRIME). Leuchtteile, Schild und gemalter Schacht bleiben sauber. Abtastungen oben, vor jedem discard.
#include "res://shaders/grime.gdshaderinc"
uniform float grime_amount = 1.0;

instance uniform vec4 accent : source_color = vec4(0.0, 0.85, 1.0, 1.0);
instance uniform float power = 1.0;
// 0 zu, 1 offen: echte Treppe in Benutzung (Kopf)
instance uniform float open = 0.0;
// Schacht, alles lokal im Kiosk (m): x = halbe lichte Breite, y = z der obersten Stufenkante (zur Tür hin), z = z der
// Rückkante der Öffnung, w = frei
instance uniform vec4 shaft = vec4(0.55, 0.95, -1.45, 0.0);

// KEIN GELB-SCHWARZ MEHR (Nutzer 2026-10-25: „auch die pfeiler und tunneleingänge“): dunkler Stahl statt Warngelb
const vec3 HAZARD = vec3(0.14, 0.14, 0.16);   // vorher (0,85; 0,66; 0,08)
const vec3 WARM = vec3(1.0, 0.62, 0.32);
const float LIT_STRIP = 2.6;
uniform float line_glow = 0.75;   // Stufenkanten und Handläufe der gemalten Treppe (Kopf: AUSNAHME SCHACHT)
const float RUN = 0.28;        // Auftritt
const float RISE = 0.18;       // Steigung (≈ 33°, wie Entwurf C)
const int STEPS = 22;          // so viele Zellen verfolgt der Strahl (≈ 4 m Tiefe)
const float SLAB = 0.3;        // Gehwegplatte über dem Treppenlauf hinter der Öffnung
const float RAIL_Y = 0.92;     // Handlauf über der Stufenlinie
const float NOSING = 0.05;     // Leuchtkante an der Vorderkante jeder Stufe
const float OPEN_FADE_Y = 1.0; // offen: darüber wird gerastert ausgeblendet (Dach, Schild, Sturz, Pfostenköpfe, Rückwandtafel)
const float OPEN_FADE = 0.85;  // ... höchstens so viel (ein Hauch Kiosk bleibt als Raster stehen)

varying vec3 lp;    // lokale Lage (Kiosk-Raum: Ursprung Mitte der Grundfläche auf dem Boden, +z = Tür)
varying vec3 ray;   // Blickstrahl Kamera -> Punkt im Kiosk-Raum (unnormiert, linear interpolierbar)
varying vec3 kwp;   // Weltlage (Verfall)
varying vec3 kln;   // lokale Normale (Verfall: Graffiti nur auf senkrechten Flächen)

void vertex() {
	lp = VERTEX;
	kwp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kln = NORMAL;
	mat3 basis = mat3(MODEL_MATRIX);
	vec3 cam = transpose(basis) * (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);   // Kiosk ohne Skalierung
	ray = VERTEX - cam;
}

// 4×4-Bayer-Schwelle (0..1) des Bildpunkts: Bitumkehr der Verschränkung von x^y und y
float kq_bayer(vec2 frag) {
	int x = int(mod(frag.x, 4.0));
	int y = int(mod(frag.y, 4.0));
	int v = x ^ y;
	int b = (v & 1) * 8 + (y & 1) * 4 + ((v >> 1) & 1) * 2 + ((y >> 1) & 1);
	return (float(b) + 0.5) / 16.0;
}

float kq_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// schmales Band |x - c| < w, gegen Flimmern verbreitert und abgeschwächt (wie underground_liner)
float kq_line(float x, float c, float w, float fx) {
	float ww = max(w, fx);
	return (1.0 - step(ww, abs(x - c))) * (w / ww);
}

// Treppe hinter der Schachtfläche (Kopf). o = Eintritt (lokal), d = Blickrichtung (normiert), sh = shaft, glow = Akzent,
// pwr = Strom (Instanz-Uniforms als Parameter – nur fragment() liest sie). Liefert die Farbe als Emission (die Fläche
// selbst hat keine Albedo).
vec3 kq_shaft(vec3 o, vec3 d, float fw, vec4 sh, vec3 glow, float pwr) {
	float hw = max(sh.x, 0.2);
	float z_top = sh.y;
	float z_back = sh.z;
	float y0 = o.y;
	d.y = min(d.y, -0.03);   // streifender Blick: nie waagrecht (Teilung durch d.y)
	float t_hit = 1e6;
	int what = 0;            // 0 Tiefe, 1 Trittfläche, 2 Setzstufe, 3 Seitenwand, 4 Plattenkante
	float k_hit = 0.0;
	// Stufenzellen längs z: Zelle k = [z_top - (k+1) RUN, z_top - k RUN], Trittfläche bei y0 - (k+1) RISE; k < 0 = unter
	// dem Absatz (massiv ab Straßenniveau)
	float k = floor((z_top - o.z) / RUN);
	float step_k = d.z < 0.0 ? 1.0 : -1.0;
	float t = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float zh = z_top - k * RUN;
		float zl = zh - RUN;
		float tread = k < 0.0 ? y0 : y0 - (k + 1.0) * RISE;
		float t_exit = abs(d.z) > 1e-5 ? ((d.z < 0.0 ? zl : zh) - o.z) / d.z : 1e6;
		float t_tread = (tread - o.y) / d.y;
		if (t_tread < t) {
			t_hit = t;          // schon unter der Trittfläche beim Eintritt: die Setzstufe an der Zellgrenze
			what = 2;
			k_hit = k;
			break;
		}
		if (t_tread <= t_exit) {
			t_hit = t_tread;
			what = 1;
			k_hit = k;
			break;
		}
		t = t_exit;
		k += step_k;
	}
	// Seitenwand (in der Luft getroffen, wenn vor der Treppe)
	if (abs(d.x) > 1e-5) {
		float t_wall = ((d.x > 0.0 ? hw : -hw) - o.x) / d.x;
		if (t_wall < t_hit) {
			t_hit = t_wall;
			what = 3;
		}
	}
	// Plattenkante hinter der Öffnung: oberhalb von y0 - SLAB ist dort Gehweg (Decke des Treppenlaufs)
	if (d.z < -1e-5) {
		float t_back = (z_back - o.z) / d.z;
		float y_back = o.y + d.y * t_back;
		if (t_back < t_hit && y_back > y0 - SLAB) {
			t_hit = t_back;
			what = 4;
		}
	}
	vec3 p = o + d * min(t_hit, 8.0);
	float depth = max(y0 - p.y, 0.0);
	float fade = exp(-depth * 0.75);          // Schachtlicht von oben: nach unten dunkler
	float glow_fade = exp(-depth * 0.32);     // Leuchtkanten tragen weiter
	float bottom = smoothstep(1.4, 3.4, depth);   // warmes Licht der Tür am Fuß
	vec3 col = vec3(0.0);
	float pw = mix(0.12, 1.0, pwr);
	if (what == 1) {
		float zl = z_top - (k_hit + 1.0) * RUN;
		float n = kq_hash(vec2(k_hit, 3.0));
		vec3 conc = vec3(0.36, 0.355, 0.34) * (0.9 + 0.15 * n);
		col = conc * (0.55 * fade + 0.5 * bottom) * pw;
		// Stufenkante zur Tiefe hin: leuchtende Linie (bei k < 0 = Absatzkante oben)
		float nose = 1.0 - step(NOSING, p.z - zl);
		col += glow * line_glow * nose * glow_fade * pwr;
		// Warnstreifen am Rand der Trittfläche (gelb), leise
		float edge = 1.0 - step(0.08, hw - abs(p.x));
		col += HAZARD * 0.35 * edge * fade * pwr;
	} else if (what == 2) {
		// Setzstufe (nur von unten/hinten zu sehen, Blick nach +z): Oberkante = Trittfläche der betretenen Zelle
		col = vec3(0.10, 0.10, 0.11) * (0.5 * fade + 0.45 * bottom) * pw;
		col += glow * 0.5 * kq_line(p.y, y0 - (k_hit + 1.0) * RISE - 0.015, 0.012, fw) * glow_fade * pwr;
	} else if (what == 3) {
		// Seitenwand: dunkle Fliesen, Neon-Handlauf parallel zur Stufenlinie, darunter ein leiser Schein
		vec2 g = abs(fract(vec2(p.z, p.y) / 0.3 + 0.5) - 0.5) * 0.3;
		float joint = 1.0 - step(0.012, min(g.x, g.y));
		vec3 tile = mix(vec3(0.075, 0.08, 0.095), vec3(0.03), joint);
		col = tile * (0.9 * fade + 0.4 * bottom) * pw;
		float stair_y = y0 - max(z_top - p.z, 0.0) * RISE / RUN;
		float rail = kq_line(p.y, stair_y + RAIL_Y, 0.03, fw * 2.0);
		col += glow * line_glow * rail * glow_fade * pwr;
		col += glow * 0.1 * line_glow * smoothstep(0.4, 0.0, abs(p.y - stair_y - RAIL_Y)) * glow_fade * pwr;
	} else if (what == 4) {
		// Plattenkante im Schnitt: Beton, schraffiert, unten eine warme Linie
		float hatch = step(0.82, fract((p.x + p.y) * 4.0));
		col = (vec3(0.13, 0.13, 0.14) + vec3(0.09) * hatch) * pw;
		col += WARM * 1.2 * kq_line(p.y, y0 - SLAB + 0.02, 0.02, fw) * pwr;
	} else {
		col = vec3(0.0);
	}
	col += WARM * 0.55 * bottom * pwr;
	return col;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float energy = UV2.x;
	float flag = UV2.y;
	vec3 albedo = col;
	vec3 emission = vec3(0.0);
	float rough = 0.45;
	float metal = 0.55;
	// ---------- VERFALL (Kopf) – vor jedem discard und jeder Verzweigung auf Bildpunktwerten ----------
	float g_k = gr_zone(kwp.xz) * grime_amount;
	vec3 gm = vec3(1.0);
	vec3 gc = vec3(0.0);
	vec2 grr = vec2(1.0, 0.0);
	float g_vert = 1.0 - step(0.5, abs(kln.y));
	// STADTTEIL-STIL (Nutzer 2026-11-30: „je nach District soll es anders sein“): Material, Verfall, Auflagen wie an der Fassade
	vec3 ge = vec3(0.0);
	int g_sid = gr_style_id(kwp.xz);
	vec2 g_wall = vec2(lp.x + lp.z * 1.7, -lp.y);
	float g_seed = fract(dot(NODE_POSITION_WORLD.xz, vec2(0.013, 0.029))) * 40.0;
	vec3 g_big = gr_tex(g_wall + vec2(g_seed, 0.0), 13.0);
	vec3 g_mid = gr_tex(g_wall + vec2(5.0, 9.0 + g_seed), 3.7);
	float g_sw = clamp(grime_amount, 0.0, 1.0) * g_vert;
	gr_ug_style_wall(g_sid, 0, g_wall, lp.y, 3.0, g_seed, max(g_k, 0.7), g_big, g_mid, g_sw, gm, gc, grr, ge);
	gr_ug_metal(kwp.xz + vec2(kwp.y * 0.7, kwp.y), max(0.0, 2.6 - lp.y), g_k, gm, gc, grr);
	gr_ug_style_wall(g_sid, 1, g_wall, lp.y, 3.0, g_seed, max(g_k, 0.7), g_big, g_mid, g_sw, gm, gc, grr, ge);
	vec4 g_tag = gr_graffiti(vec2(lp.x + lp.z * 1.7, -lp.y), lp.y, fract(dot(NODE_POSITION_WORLD.xz, vec2(0.013, 0.029))) * 40.0,
		clamp(g_k, 0.0, 1.5) * 1.6, gr_style_b(kwp.xz).x, g_vert);
	gt_mix(gm, gc, g_tag.rgb * 0.8, g_tag.a * 0.9);
	if (open > 0.001) {
		if (abs(flag - 4.0) < 0.5) {
			discard;   // gemalte Treppe weg: die echte darunter ist offen
		}
		bool fades = lp.y > OPEN_FADE_Y || abs(flag - 1.0) < 0.5;
		if (fades && kq_bayer(FRAGCOORD.xy) < open * OPEN_FADE) {
			discard;
		}
	}
	if (abs(flag - 4.0) < 0.5) {
		// ---------- SCHACHT ----------
		vec3 d = normalize(ray);
		float fw = max(fwidth(lp.x + lp.z), 0.0008);
		ALBEDO = vec3(0.0);
		EMISSION = kq_shaft(lp, d, fw, shaft, accent.rgb, power);
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
		SPECULAR = 0.0;
	} else {
		if (abs(flag - 6.0) < 0.5 || abs(flag - 7.0) < 0.5) {
			if (power > 0.5) {
				discard;   // nur am toten Kiosk
			}
		}
		if (energy > 0.0) {
			albedo = col * 0.12;
			emission = col * energy;
			rough = 0.4;
			metal = 0.0;
		}
		float pw = power;
		if (abs(flag - 1.0) < 0.5 || abs(flag - 6.0) < 0.5) {
			float stripe = step(0.5, fract((UV.x + UV.y) * 2.5));
			albedo = mix(vec3(0.04), HAZARD, stripe);
			emission = HAZARD * 0.3 * stripe;
			metal = 0.3;
			if (abs(flag - 6.0) < 0.5) {
				pw = 1.0;   // Sperrbretter leuchten nur schwach selbst, aber immer
			}
		} else if (abs(flag - 2.0) < 0.5 || abs(flag - 7.0) < 0.5) {
			float phase = kq_hash(floor(NODE_POSITION_WORLD.xz * 0.5));
			emission *= step(0.6, fract(TIME * (abs(flag - 7.0) < 0.5 ? 1.3 : 0.7) + phase));
			if (abs(flag - 7.0) < 0.5) {
				pw = 1.0;
			}
		} else if (abs(flag - 3.0) < 0.5) {
			emission *= 0.35 + 0.65 * step(0.6, fract(UV.x * 0.8 - TIME * 1.5));
		} else if (abs(flag - 5.0) < 0.5) {
			// Leuchtschild: Akzentfarbe mit Rasterzeilen und einem langsam wandernden hellen Streif
			float fy = max(fwidth(UV.y), 0.0005);
			float scan = 0.7 + 0.3 * step(0.5, fract(UV.y * 14.0));
			float sweep = smoothstep(0.85, 1.0, fract(UV.x * 0.35 - TIME * 0.25));
			albedo = accent.rgb * 0.15;
			emission = accent.rgb * LIT_STRIP * mix(scan, 0.85, clamp(fy * 20.0, 0.0, 1.0)) + vec3(1.0) * 1.2 * sweep;
			rough = 0.3;
			metal = 0.0;
		} else if (abs(flag - 9.0) < 0.5) {
			// VERSIEGELTE TÜR: dunkles Stahlblech, senkrechte Sicken alle 0,2 m, waagrechte Schweißnähte alle 0,6 m, die leise
			// nachglühen (UV = Meter auf der Vorderseite), Rostschleier von unten
			float fu = max(fwidth(UV.x), 0.0005);
			float fv = max(fwidth(UV.y), 0.0005);
			float rib = kq_line(fract(UV.x / 0.2) * 0.2, 0.1, 0.025, fu);
			float sy = fract(UV.y / 0.6) * 0.6;
			float seam = kq_line(sy, 0.0, 0.012, fv) + kq_line(sy, 0.6, 0.012, fv);
			float rust = smoothstep(1.4, 0.0, UV.y) * (0.5 + 0.5 * kq_hash(floor(UV * 7.0)));
			albedo = mix(vec3(0.12, 0.12, 0.13), vec3(0.22, 0.10, 0.04), rust * 0.55) * (1.0 - 0.45 * rib);
			emission = vec3(1.0, 0.42, 0.12) * 0.8 * seam;
			rough = 0.55;
			metal = 0.7;
		} else if (abs(flag - 8.0) < 0.5) {
			// Absatz: dunkler Rost, Pfeilwinkel in der Akzentfarbe laufen auf die Treppe zu (lokal -z; UV = (z, x))
			float chev = step(0.62, fract((UV.x - abs(UV.y) * 0.9) * 2.4 + TIME * 0.9));
			float bars = step(0.5, fract(UV.x * 16.0));
			albedo = mix(vec3(0.04), vec3(0.09, 0.09, 0.1), bars);
			// KEIN WARNSTREIFEN (Nutzer 2026-10-25 gegen Gelb-Schwarz): Seit die Kiosks in den Farben ihres Viertels leuchten
			// (2026-11-30), wären Amber/Gold-Winkel auf Schwarz genau das. Darum leuchtet der Absatz durchgehend und die Winkel
			// heben sich nur leicht ab – ein beleuchteter Zugang, kein Warnanstrich.
			emission = accent.rgb * 1.6 * mix(0.3, 0.7, chev);
			rough = 0.7;
		}
		emission *= pw;
		// VERFALL (Kopf): unbeleuchtete Teile (Blech, Warnanstrich, Tür, Absatz) – nicht das Leuchtschild
		float gw = (1.0 - step(0.001, energy)) * step(0.5, abs(flag - 5.0));
		albedo = gt_apply(albedo, gm, gc, gw);
		rough = gt_apply_r(rough, grr, gw);
		emission += ge * gw * pw;
		ALBEDO = albedo;
		EMISSION = emission;
		ROUGHNESS = rough;
		METALLIC = metal;
	}
}
