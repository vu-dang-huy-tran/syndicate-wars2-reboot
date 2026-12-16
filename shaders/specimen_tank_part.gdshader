// specimen_tank_part.gdshader – das schwebende ROBOTERTEIL in einem Präparattank (scripts/world/specimen_tanks.gd).
// Nutzer 2026-10-13: „Rebuild the cyber lab so that ROBOT BODY PARTS are visible in OTHER EXPERIMENT TUBES.“
// Seit Nutzer 2026-10-13 („Das sind ja die Teile, die in den Agenten eingesetzt werden sollen“) genau die vier Einbauteile
// in echter Größe: Brust, Arm, Kopf, Bein (Shop.PARTS).
// EIN Mesh je Teilsorte samt der Kabel, die vom Deckel herabhängen, und EIN Material je Teilsorte und Tönung – die
// Vertexfarbe sagt, was wo ist:
//   COLOR.r  1 = Chrom, 0 = Gunmetal
//   COLOR.g  1 = Gelenk/Kern leuchtet (joint_color, Gegenfarbe der Lösung), 0,5 = Auge (roter Akzent), 0 = dunkel
//   COLOR.b  1 = Kabel/Gummi
//   COLOR.a  wie stark der Punkt dem Schweben und den Gelenken folgt: 1 = Teil, an den Kabeln von 1 (Teil) bis 0 (Drehteller)
// GERIPPE (Nutzer 2026-10-13: „Die Teile sollen sich in der Röhre langsam drehen. Sie sollen sich auch etwas bewegen. Zum
// Beispiel soll der Arm sich anwinkeln und greifen“): Jeder Punkt trägt sein GLIED und die Drehpunkte seiner Fingerkette:
//   UV.x     Glied: 0 Wurzel (Oberarm/Oberschenkel/Schädel/Rumpfgerüst), 1 hinter Gelenk a (Unterarm/Unterschenkel/Kiefer/
//            Rippenkorb), 2 hinter Gelenk b (Hand/Fuß/Auge/Kern), 3..5 Finger- bzw. Zehenglieder (Grund-, Mittel-, Endglied)
//   UV.y     1 = Daumen (andere Achsen als die Finger)
//   CUSTOM0  xyz Grundgelenk (Fingerknöchel, Daumenwurzel, Zehengelenk, Augen- bzw. Kernmitte), w Spreizwinkel des Fingers
//   CUSTOM1  xyz Mittelgelenk, w Verzögerung des Fingers beim Greifen (der kleine Finger schließt zuletzt)
//   CUSTOM2  xyz Endgelenk
// Die festen Gelenke je Sorte (Schulter/Hüfte/Hals, Ellbogen/Knie/Kiefer, Handgelenk/Knöchel) stehen als Uniforms im Material.
// Gedreht wird VORWÄRTS vom tiefsten Glied zur Wurzel, jeweils um den Drehpunkt in RUHELAGE: Endglied um das Endgelenk, dann
// alles ab Mittelglied um das Mittelgelenk, … zuletzt der ganze Arm um die Schulter – so tragen Eltern ihre Kinder mit.
// WARUM SO (statt Teile in Knoten zu zerlegen und per _process zu drehen): Ein Zeichenaufruf je Teil wie bisher, null
// CPU-Kosten, und nichts läuft, solange die Etage versteckt ist – die Grafikkarte zeichnet unsichtbare Etagen gar nicht. Die
// Gelenkdaten (12 Floats je Punkt) entstehen einmal je Lauf mit dem Mesh. Ein Skeleton3D hieße je Tank ein Skin samt
// Knochen-Update im Hauptthread.
// BEWEGUNG: Das Teil DREHT ganz herum (25–30 s je Umdrehung, Richtung und Takt je Tank). Damit sich die Kabel nicht
// aufwickeln, hängen sie an einem Drehteller unter dem Deckel (Lager im Gehäuse): Teller und Kabel drehen STARR mit (Gewicht 1),
// nur das Schweben und die Gelenke laufen an den Kabeln nach oben aus (COLOR.a). Dazu Auf und Ab, leichtes Kippen, ein
// waagerechtes Wabern über die Höhe (die „Brechung“ der Lösung) und je Sorte ein Arbeitstakt (6,5–9,5 s):
//   ARM   Hand öffnet und fächert, Finger rollen zur Faust (kleiner Finger zuletzt), Daumen legt sich gegenüber; dann
//         winkelt der Ellbogen bis ~100° an, die Schulter schwingt zurück, das Handgelenk beugt und dreht; zurück, Hand auf
//   BEIN  Knie beugt bis ~70°, die Hüfte schwingt vor, der Knöchel beugt, die Zehen krallen kurz
//   KOPF  Kiefer öffnet und schließt (zweimal, verschieden weit), Augen blinzeln, der Augenglanz wandert links/rechts,
//         der Kopf nickt und neigt sich am Halsstecker
//   BRUST atmet (Rippenkorb und Brustbein weiten sich nach vorn, ein paar Prozent), der Kern schlägt (Leuchten und Größe),
//         der Oberkörper verwindet sich gegen das Becken
// IM GLAS: Die Schulter schwingt zurück, während der Ellbogen anwinkelt, die Hüfte vor, während das Knie beugt – so bleibt die
// Hand bzw. das Knie näher an der Achse (CPU-Nachbau 2026-10-13 über volle Takte, alle Ausschläge: Arm höchstens 0,27 m,
// Bein 0,31 m, Brust 0,20 m, Kopf 0,14 m von der Achse; Glas innen 0,42; alle Teile zwischen 0,56 und 1,6 m, Spiegel 1,78).
// Der Takt je Tank kommt aus seiner Lage beim Bau (Instanz-Parameter phase_cell, specimen_tanks.build), damit eine Reihe nie im
// Gleichtakt läuft – fest an der Kapsel, nicht an der Weltstelle: Sie fährt an der Hängebahn (lab_conveyor.gd). Alle Perioden sind ganze Teiler einer Stunde (TIME springt nach 3600 s auf 0): kein Ruck beim Überlauf.
// alive = 0 (Glas zerschossen, specimen_tanks.Tank.shatter): Bewegung aus (Ruhelage), Glühen fast aus, und die
// herabhängenden Kabel samt Drehteller verschwinden (discard) – das Teil fällt auf den Sockel, die Kabel blieben sonst
// waagerecht in der Luft stehen.
// HELLIGKEIT: Flächen in Mitteltönen (Gunmetal ~0,34, Chrom ~0,74 bei Metall 0,3/0,45, plus Schaulicht); nur Gelenke, Kern und
// Augen gehen als kleine Punkte über die Glow-Schwelle 1,6.
// STROM (power_grid.gd, Nutzer 2026-10-13: „no power there any more: everything DARK there“): powered = 0 (PowerGrid stellt es
// je Mesh) – Gelenke, Kern und Augen glimmen mit 10 %, Sockel- und Schaulicht gehen auf ein Viertel. Die Bewegung bleibt: Ein
// Umschalten der Zeitachse ließe das Teil in die Ruhelage springen.
// DECKE (lab_conveyor.gd, Nutzer 2026-10-13: „driven up INTO the ceiling“): über ceiling_y (Welt) fällt das Teil samt Kabeln weg –
// die Kapsel fährt in den Deckenschlitz. Vorgabe = keine Decke.
shader_type spatial;
render_mode cull_back;

uniform vec3 tint = vec3(0.2, 1.0, 0.45);
// Gelenke und Kern in der GEGENFARBE der Lösung (Sichtprüfung 2026-10-13: in der Tönung der Lösung verschwanden sie darin)
uniform vec3 joint_color = vec3(1.0, 0.5, 0.18);
uniform vec3 accent = vec3(1.0, 0.16, 0.08);
uniform float alive = 1.0;
uniform float motion = 1.0;   // Config.INTERIOR_MOTION
// Gerippe der Teilsorte (specimen_tanks._part_material): 0 starr, 1 Arm, 2 Bein, 3 Kopf, 4 Brust. Punkte im Teilraum (nach
// center_y), wie VERTEX.
uniform int rig_kind = 0;
uniform vec3 rig_root = vec3(0.0);   // Arm: Schulter, Bein: Hüfte, Kopf: Halsstecker, Brust: Achse der Verwindung
uniform vec3 rig_a = vec3(0.0);      // Arm: Ellbogen, Bein: Knie, Kopf: Kiefergelenk, Brust: Wirbelsäule (Atemmitte, nur z)
uniform vec3 rig_b = vec3(0.0);      // Arm: Handgelenk, Bein: Knöchel
uniform vec2 rig_span = vec2(0.0, 1.0);   // Brust: Verwindung wächst von y = x (Becken) bis y = y (Schultern)
// TAKT JE KAPSEL statt je Weltstelle (Nutzer 2026-10-13: Kapseln fahren an der Hängebahn, lab_conveyor.gd): Aus
// NODE_POSITION_WORLD gewürfelt sprang der Takt beim Transport alle 10 cm auf einen neuen Wert – das Teil zuckte. Gesetzt von
// specimen_tanks.build aus der Lage im Bau (nie 0); 0 = alter Weg über die Weltlage.
instance uniform vec2 phase_cell = vec2(0.0);
instance uniform float powered = 1.0;
instance uniform float ceiling_y = 100000.0;

const vec3 AX = vec3(1.0, 0.0, 0.0);
const vec3 AY = vec3(0.0, 1.0, 0.0);
const vec3 AZ = vec3(0.0, 0.0, 1.0);

varying float v_phase;
varying vec3 v_local;   // Punkt relativ zu CUSTOM0 in Ruhelage – am Auge: Lage auf dem Augapfel (wandernder Glanz)
varying vec3 v_anim;    // x Auge offen (Lidschlag), y Blick -1 links .. 1 rechts, z am Kern 1 + Herzschlag (sonst 0)
varying float v_wy;     // Welthöhe nach allen Gelenken und dem Schweben (Decke)

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// 0 -> 1 zwischen a0 und a1, 1 -> 0 zwischen b0 und b1 (weich, ohne Knick)
float bump(float x, float a0, float a1, float b0, float b1) {
	return smoothstep(a0, a1, x) * (1.0 - smoothstep(b0, b1, x));
}

// Punkt p und Normale n um die Achse axis (Einheitsvektor) durch pivot drehen (Rodrigues; positiver Winkel um +X führt -Y
// nach -Z, also nach vorn)
void turn(inout vec3 p, inout vec3 n, vec3 pivot, vec3 axis, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	vec3 d = p - pivot;
	p = pivot + d * c + cross(axis, d) * s + axis * dot(axis, d) * (1.0 - c);
	n = n * c + cross(axis, n) * s + axis * dot(axis, n) * (1.0 - c);
}

void vertex() {
	vec2 cell = abs(phase_cell.x) + abs(phase_cell.y) > 0.0 ? phase_cell : floor(NODE_POSITION_WORLD.xz * 10.0) * 0.1;
	float h1 = hash1(cell);
	float h2 = hash1(cell + vec2(3.17, 1.93));
	float h3 = hash1(cell + vec2(7.41, 5.27));
	float h4 = hash1(cell + vec2(2.63, 9.11));
	float ph = h1 * 6.2832;
	v_phase = ph;
	float live = alive * motion;
	float w = COLOR.a * live;
	float t = TIME;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	v_local = VERTEX - CUSTOM0.xyz;
	v_anim = vec3(1.0, 0.0, 0.0);
	// Arbeitstakt: 380..549 Takte je Stunde = 6,6..9,5 s; jeder Durchgang etwas anders weit (amp), Wechsel nur bei c = 0, wo
	// alle Ausschläge null sind
	float beats = t * (380.0 + floor(h2 * 170.0)) / 3600.0 + h3;
	float c = fract(beats);
	float amp = 0.8 + 0.2 * hash1(vec2(floor(beats), h1 * 17.0));
	// leises Eigenleben, drei unabhängige Schwingungen
	float s1 = sin(t * 0.9 + ph);
	float s2 = sin(t * 0.63 + ph * 1.7);
	float s3 = sin(t * 1.13 + ph * 2.9);
	float lv = UV.x;
	if (rig_kind == 1) {
		// ARM: öffnen (0..0,26), Faust (0,12..0,97), anwinkeln (0,24..0,9) – Faust und Ellbogen überlappen: greifen, heben
		float open = bump(c, 0.0, 0.1, 0.12, 0.26);
		float bend = bump(c, 0.24, 0.55, 0.62, 0.9) * amp;
		if (lv > 2.5) {
			if (UV.y > 0.5) {
				// Daumen: Endglied beugt zur Hand, die Wurzel schwenkt VOR die Handfläche (Opposition)
				float fist_t = bump(c, 0.14, 0.32, 0.8, 0.95);
				if (lv > 3.5) {
					turn(p, n, CUSTOM1.xyz, vec3(0.0, 0.6, -0.8), (0.7 * fist_t - 0.15 * open) * w);
				}
				turn(p, n, CUSTOM0.xyz, AY, (1.0 * fist_t - 0.35 * open) * w);
			} else {
				float fist = bump(c - CUSTOM1.w, 0.12, 0.3, 0.8, 0.95);
				float s = CUSTOM0.w;
				vec3 ax = vec3(cos(s), sin(s), 0.0);   // quer zum Finger in der Handebene: krümmt zur Handfläche (-Z)
				if (lv > 4.5) {
					turn(p, n, CUSTOM2.xyz, ax, (0.75 * fist - 0.12 * open + 0.04 * s3) * w);
				}
				if (lv > 3.5) {
					turn(p, n, CUSTOM1.xyz, ax, (1.35 * fist - 0.25 * open + 0.05 * s2) * w);
				}
				turn(p, n, CUSTOM0.xyz, ax, (1.3 * fist - 0.2 * open + 0.06 * s1) * w);
				turn(p, n, CUSTOM0.xyz, AZ, s * 2.5 * open * w);   // offene Hand fächert
			}
		}
		if (lv > 1.5) {
			turn(p, n, rig_b, AX, (0.5 * bend - 0.3 * open + 0.08 * s2) * w);   // Handgelenk beugen (+ zur Handfläche)
			turn(p, n, rig_b, AY, (0.6 * bump(c, 0.3, 0.5, 0.62, 0.85) + 0.12 * s3) * w);   // Unterarm dreht die Hand
		}
		if (lv > 0.5) {
			turn(p, n, rig_a, AX, 1.75 * bend * w);   // Ellbogen ~100°
		}
		turn(p, n, rig_root, AX, (-0.5 * bend + 0.05 * s1) * w);   // Schulter schwingt zurück: Hand bleibt nahe der Achse
		turn(p, n, rig_root, AZ, 0.06 * s2 * w);
	} else if (rig_kind == 2) {
		// BEIN: Knie bis ~70° (Unterschenkel nach hinten), Hüfte vor, Knöchel beugt, Zehen krallen kurz
		float stride = bump(c, 0.08, 0.42, 0.55, 0.9) * amp;
		if (lv > 2.5) {
			turn(p, n, CUSTOM0.xyz, AX, (-0.4 * bump(c, 0.3, 0.45, 0.6, 0.78) + 0.06 * s3) * w);
		}
		if (lv > 1.5) {
			turn(p, n, rig_b, AX, (0.35 * stride + 0.14 * sin(c * 12.566 + ph)) * w);
		}
		if (lv > 0.5) {
			turn(p, n, rig_a, AX, (-1.22 * stride - 0.03 * (1.0 + s2)) * w);
		}
		turn(p, n, rig_root, AX, (0.55 * stride + 0.04 * s1) * w);
		turn(p, n, rig_root, AZ, 0.05 * s2 * w);
	} else if (rig_kind == 3) {
		// KOPF: Kiefer zweimal je Takt auf und zu, Nicken und Neigen am Halsstecker
		float talk = bump(c, 0.05, 0.22, 0.3, 0.45) * amp + 0.55 * bump(c, 0.55, 0.63, 0.68, 0.8);
		if (lv > 0.5 && lv < 1.5) {
			turn(p, n, rig_a, AX, -0.3 * talk * w);
		}
		turn(p, n, rig_root, AX, 0.08 * s1 * w);
		turn(p, n, rig_root, AZ, 0.1 * s2 * w);
		// Lidschlag alle 3,5..4,7 s (~0,2 s dunkel), Blick wandert mit Haltepunkten links und rechts
		float blink = bump(fract(t * (760.0 + floor(h3 * 260.0)) / 3600.0 + h2), 0.0, 0.012, 0.03, 0.045);
		v_anim.x = 1.0 - blink * live;
		v_anim.y = clamp(sin(t * 0.47 + ph * 2.0) * 1.8, -1.0, 1.0) * 0.7 * live;
	} else if (rig_kind == 4) {
		// BRUST: Atmen alle 3,9..5 s, Herzschlag ~1 s (Doppelschlag), Verwindung gegen das Becken
		float breath = 0.5 - 0.5 * cos(6.2832 * fract(t * (720.0 + floor(h3 * 200.0)) / 3600.0 + h2));
		float hb = fract(t * (3300.0 + floor(h2 * 600.0)) / 3600.0 + h1);
		float beat = pow(0.5 + 0.5 * cos(6.2832 * (hb - 0.08)), 24.0) + 0.55 * pow(0.5 + 0.5 * cos(6.2832 * (hb - 0.28)), 24.0);
		if (lv > 1.5) {
			p = CUSTOM0.xyz + (p - CUSTOM0.xyz) * (1.0 + 0.12 * beat * w);
			v_anim.z = 1.0 + beat * live;
		}
		if (lv > 0.5) {
			float sx = 1.0 + 0.04 * breath * w;
			float sz = 1.0 + 0.09 * breath * w;
			p.x *= sx;
			p.z = rig_a.z + (p.z - rig_a.z) * sz;
			p.y += 0.004 * breath * w;
			n = normalize(vec3(n.x / sx, n.y, n.z / sz));
		}
		float twist = (0.12 * s1 + 0.04 * s3) * w * smoothstep(rig_span.x, rig_span.y, p.y);
		turn(p, n, rig_root, AY, twist);
	}
	// Schweben: leicht kippen, ganz herumdrehen (STARR mit Teller und Kabeln), auf und ab, Wabern der Lösung
	turn(p, n, vec3(0.0), AX, sin(t * 0.57 + ph * 2.3) * 0.06 * w);
	float turns = 120.0 + floor(h4 * 25.0);   // Umdrehungen je Stunde: 25..30 s je Umdrehung
	float dir = fract(h4 * 25.0) < 0.5 ? -1.0 : 1.0;
	turn(p, n, vec3(0.0), AY, (dir * 6.2832 * fract(t * turns / 3600.0) + 0.15 * sin(t * 0.37 + ph)) * live);
	p.y += sin(t * 0.83 + ph * 1.7) * 0.035 * w;
	p.x += sin(p.y * 7.0 + t * 1.3 + ph) * 0.009 * w;
	p.z += sin(p.y * 5.0 - t * 1.1 + ph * 0.7) * 0.006 * w;
	VERTEX = p;
	NORMAL = n;
	v_wy = (MODEL_MATRIX * vec4(p, 1.0)).y;
}

void fragment() {
	// Zerschossen: die Kabel vom Deckel sind abgerissen, der Drehteller bleibt mit ihnen weg (siehe Kopf)
	if ((alive < 0.5 && COLOR.a < 0.97) || v_wy > ceiling_y) {
		discard;
	}
	float pw = mix(0.1, 1.0, powered);
	float pw_lamp = mix(0.25, 1.0, powered);
	float chrome = COLOR.r;
	float rubber = COLOR.b;
	// SICHTPRÜFUNG 2026-10-13 (Labor Ost, Zoom 12): Mit Metall 0,6/0,8 spiegelte das Teil nur die dunkle Halle und stand als
	// fast schwarze, grün getönte Silhouette im Tank – nur die orangen Gelenke waren zu lesen (Bein = „Stab mit Ringen“,
	// Schädel = Kugel). Jetzt heller und weniger metallisch, dazu das SCHAULICHT unten.
	// Gunmetal mit leichtem Blaustich wie die Muskelstränge der Original-Cryo-Bilder (assets/ui/cryo), gleiche Helligkeit
	vec3 gun = vec3(0.31, 0.34, 0.41);
	vec3 chr = vec3(0.74, 0.76, 0.8);
	vec3 rub = vec3(0.05, 0.05, 0.055);
	vec3 base_col = mix(mix(gun, chr, chrome), rub, rubber);
	ALBEDO = base_col;
	METALLIC = mix(mix(0.3, 0.45, chrome), 0.0, rubber);
	ROUGHNESS = mix(mix(0.42, 0.26, chrome), 0.75, rubber);
	// Licht von unten aus dem Sockel (die Lösung leuchtet dort) und ein heller, NEUTRALER Saum: Er hebt die Silhouette gegen die
	// getönte Lösung ab (ein Saum in der Tönung ging darin unter) – beides schwach, Mitteltöne
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 e = (tint * (0.07 * max(-nw.y, 0.0) + 0.02) * pw_lamp + vec3(0.5, 0.55, 0.58) * 0.2 * rim) * (0.35 + 0.65 * alive);
	// SCHAULICHT: eine feste Lampe schräg über der Kamera (Blickraum), wie ein Präparat in der Vitrine – die Deckenspots
	// treffen das Teil durchs Glas kaum, ohne sie zeigte es keine Form. Lambert mit Grundanteil, höchstens ~0,33 (Chrom),
	// bleibt in den Mitteltönen unter dem Lichter-Knie der Palette; zerschossen (Licht aus) nur noch die Hälfte.
	float key = max(dot(NORMAL, normalize(vec3(0.35, 0.6, 0.72))), 0.0);
	e += base_col * (0.06 + 0.36 * key) * (1.0 - rubber * 0.6) * mix(0.5, 1.0, alive) * pw_lamp;
	// Gelenke in der Gegenfarbe mit langsamem Pulsieren; der KERN der Brust schlägt statt dessen (v_anim.z = 1 + Schlag)
	float joint = step(0.75, COLOR.g);
	float eye = step(0.25, COLOR.g) * (1.0 - joint);
	float pulse = 0.82 + 0.18 * sin(TIME * 2.1 * motion + v_phase);
	float core = step(0.5, v_anim.z);
	pulse = mix(pulse, 0.55 + 1.1 * (v_anim.z - 1.0), core);
	// Augen im roten Akzent: ein heller Glanzfleck, der mit dem Blick (v_anim.y) über den Augapfel wandert, und der Lidschlag
	// (v_anim.x) – im Mittel so hell wie vorher (2,6)
	vec3 ed = v_local / max(length(v_local), 0.0001);
	float look = smoothstep(0.35, 0.9, dot(ed, normalize(vec3(v_anim.y * 0.8, 0.0, -1.0))));
	float eye_glow = mix(1.1, 3.4, look) * mix(0.03, 1.0, v_anim.x);
	e += (joint_color * joint * 2.0 * mix(0.1, pulse, alive) + accent * eye * mix(0.26, eye_glow, alive)) * pw;
	EMISSION = e;
}
