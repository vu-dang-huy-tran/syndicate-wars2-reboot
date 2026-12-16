// underground_cut.gdshaderinc – SCHNITT IN DEN BODEN über Kellern und Tunneln (Plan „Keller, Kellereingänge, Tunnel und
// Brücken“, 2026-10-19). Jeder Bodenshader (street_surface, road/paving_surface, open_ground, lawn_surface, park_path,
// water_surface, grass_tuft – jeweils direkt eingebunden) ruft GANZ OBEN in fragment():
//     if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) discard;
// Die Kameraposition geht als PARAMETER hinein: Die Stufen-Builtins (CAMERA_POSITION_WORLD …) gibt es nur in fragment(),
// nicht in einer Funktion eines Includes (street_common). Ein Kamera-Abgleich gegen sw2_cut_eye.xyz (0,5 m) sorgt dafür,
// dass Schatten-, SDFGI- und Probe-Durchläufe nie schneiden – deren „Kamera“ steht woanders.
//
// GLOBALS (project.godot [shader_globals], gesetzt von scripts/world/underground/underground_view.gd):
//   sw2_cut_eye             xyz = Position der Spielkamera (Abgleich), w = 1, sobald irgendein Volumen offen ist (sonst 0)
//   sw2_cut0_c .. sw2_cut3_c   xyz = Boxmitte (Welt), w = Drehung um die Hochachse (Bogenmaß, wie Basis(UP, yaw))
//   sw2_cut0_h .. sw2_cut3_h   xyz = halbe Kantenlängen, w = Aufdecken 0..1 (0 = Platz aus; wächst in x/z von der Mitte);
//                              y NEGATIV = Schacht einer KIOSKTREPPE (Etappe 3b): für den Schnitt zählt |y|, nur die
//                              Blickführung (sw2_pit) hebt die Box an (SW2_STAIR_DIM_LIFT, siehe dort)
// REGEL: Ein Bodenpixel p fällt weg, wenn der Strahl Auge -> p (d = p - eye, also t = 1 genau in p) eine aktive Box trifft,
// die HINTER p liegt oder p enthält: t_far >= 1. Dann verdeckt dieser Boden einen Teil des gezeigten Untergrunds – das
// ist die Fußfläche der Grube UND der nahe Streifen davor, durch den man schräg auf die vordere Schnittwand schaut. Eine
// Box VOR p (t_far < 1) schneidet nicht: Hinter der Grube bleibt der Boden ganz. Bei jeder Drehung und Neigung gleich.
// Die Oberkante der Box liegt ~0,25 m über dem Boden (underground_view CUT_TOP_PAD) – nur für diesen Test, damit Gehweg-
// platten und Bordsteine sicher drin liegen; die Hülle (underground_kit) endet an der echten Bodenhöhe.
// Indizes ausgerollt (kein Array über Globals), die Strahlrichtung im Boxraum nie exakt 0 (Division, achsparallele Drehung).
// Kosten: ein einheitlicher Zweig auf sw2_cut_eye.w – ohne offenen Schnitt nur dieser Vergleich je Bodenpixel; offen rund
// 35 ALU je Platz. Der Discard selbst ist fest einkompiliert (Tiefen-Vordurchlauf), siehe final.md §5 FPS.
//
// Das CPU-Abbild derselben Rechnung ist UndergroundView.is_cut (Zielen, Bodentreffer, Lichtlachen) – wer hier etwas
// ändert, ändert es dort mit.
//
// Mehrfach einbindbar (#ifndef-Schutz): underground_glass bindet die Datei ein, die Bodenshader auch.

#ifndef SW2_UNDERGROUND_CUT
#define SW2_UNDERGROUND_CUT

global uniform vec4 sw2_cut_eye;
global uniform vec4 sw2_cut0_c;
global uniform vec4 sw2_cut1_c;
global uniform vec4 sw2_cut2_c;
global uniform vec4 sw2_cut3_c;
global uniform vec4 sw2_cut0_h;
global uniform vec4 sw2_cut1_h;
global uniform vec4 sw2_cut2_h;
global uniform vec4 sw2_cut3_h;

// Kiosktreppe (h.y < 0): Für die Blickführung reicht die Box so hoch über die Straße (die Figur an der Kiosktür und auf den
// obersten Stufen, der Kiosk selbst bleiben hell statt erst grau und dann beim Abstieg plötzlich farbig). Quer (Box-x = quer
// zum Kiosk, UndergroundKit.kiosk_stair_space) um SW2_STAIR_DIM_INSET eingezogen, damit die Fassade neben einem Kellerkiosk
// (0,1 m daneben) nicht als heller Streifen stehen bleibt; längs um SW2_STAIR_DIM_REACH verlängert, damit die Figur schon am
// Türpunkt (0,6 m vor der Kiosktür) hell ist (Platzkiosk: erst auf der hinteren Hälfte des Kioskbodens – die Box endet an der
// Endwand zum Tunnel). Nur Optik; underground_view rechnet auf der CPU nur den Schnitt (is_cut).
const float SW2_STAIR_DIM_LIFT = 3.2;
const float SW2_STAIR_DIM_INSET = 0.3;
const float SW2_STAIR_DIM_REACH = 1.2;

// Strahl o + t * d gegen die gedrehte Box (c.xyz Mitte, c.w Drehung) mit halben Kanten hh. Liefert (t_near, t_far);
// getroffen, wenn t_near <= t_far. Drehung zurück in den Boxraum = Inverse von Basis(UP, yaw).
vec2 sw2_box_ray(vec3 o, vec3 d, vec4 c, vec3 hh) {
	float cs = cos(c.w);
	float sn = sin(c.w);
	vec3 lo = o - c.xyz;
	lo = vec3(cs * lo.x - sn * lo.z, lo.y, sn * lo.x + cs * lo.z);
	vec3 ld = vec3(cs * d.x - sn * d.z, d.y, sn * d.x + cs * d.z);
	// nie exakt 0: achsparallele Strahlen (Drehung 0, 90°) teilten sonst durch 0 -> NaN im min/max
	vec3 sg = vec3(ld.x < 0.0 ? -1.0 : 1.0, ld.y < 0.0 ? -1.0 : 1.0, ld.z < 0.0 ? -1.0 : 1.0);
	ld = sg * max(abs(ld), vec3(1e-5));
	vec3 inv = 1.0 / ld;
	vec3 t0 = (-hh - lo) * inv;
	vec3 t1 = (hh - lo) * inv;
	vec3 a = min(t0, t1);
	vec3 b = max(t0, t1);
	return vec2(max(max(a.x, a.y), a.z), min(min(b.x, b.y), b.z));
}

// Liegt die Box (c, h) hinter dem Punkt eye + d oder enthält sie ihn? h.w = Aufdecken (0 = Platz aus).
bool sw2_cut_box(vec3 eye, vec3 d, vec4 c, vec4 h) {
	if (h.w <= 0.0) {
		return false;
	}
	vec2 t = sw2_box_ray(eye, d, c, vec3(h.x * h.w, abs(h.y), h.z * h.w));
	return t.x <= t.y && t.y >= 1.0;
}

// p = Weltposition des Bodenpixels, eye = CAMERA_POSITION_WORLD des aktuellen Durchlaufs. true = discard.
bool sw2_cut_ground(vec3 p, vec3 eye) {
	if (sw2_cut_eye.w < 0.5) {
		return false;   // einheitlicher Zweig: kein Schnitt offen
	}
	vec3 off = eye - sw2_cut_eye.xyz;
	if (dot(off, off) > 0.25) {
		return false;   // nicht die Spielkamera (Schatten, SDFGI, Sonde): nie schneiden
	}
	vec3 d = p - eye;
	bool cut = sw2_cut_box(eye, d, sw2_cut0_c, sw2_cut0_h);
	cut = cut || sw2_cut_box(eye, d, sw2_cut1_c, sw2_cut1_h);
	cut = cut || sw2_cut_box(eye, d, sw2_cut2_c, sw2_cut2_h);
	cut = cut || sw2_cut_box(eye, d, sw2_cut3_c, sw2_cut3_h);
	return cut;
}

// GRUBE (für den Umriss-Post-Process outline_dither, Blickführung 2026-10-19): Liegt der Szenenpunkt p IN einem aktiven
// Volumen und mindestens top_drop unter dessen Oberkante (die Box reicht CUT_TOP_PAD über die Straße – Füße auf dem
// „Glas“ zählen nicht zur Grube)? Rückgabe x = 1 in der Grube, sonst 0; y = waagrechter Abstand zur nächsten aktiven
// Box in Metern (0 darin). Nur Optik, kein Verwerfen: is_cut auf der CPU braucht dafür kein Abbild. ~14 ALU je Platz.
vec2 sw2_pit_one(vec3 p, vec4 c, vec4 h, float top_drop) {
	if (h.w <= 0.0) {
		return vec2(0.0, 1e4);
	}
	float cs = cos(c.w);
	float sn = sin(c.w);
	vec3 lo = p - c.xyz;
	lo = vec3(cs * lo.x - sn * lo.z, lo.y, sn * lo.x + cs * lo.z);
	float hy = abs(h.y);
	vec2 out_xz = max(abs(lo.xz) - h.xz * h.w, vec2(0.0));
	float dist = length(out_xz);
	float inside = (dist < 0.03 && lo.y <= hy - top_drop && lo.y >= -hy - 0.5) ? 1.0 : 0.0;
	if (h.y < 0.0 && inside < 0.5) {
		// Kiosktreppe: über der Box bis SW2_STAIR_DIM_LIFT, eingezogen (Kopf)
		vec2 lift_h = vec2(max(h.x * h.w - SW2_STAIR_DIM_INSET, 0.05), h.z * h.w + SW2_STAIR_DIM_REACH);
		vec2 out_in = max(abs(lo.xz) - lift_h, vec2(0.0));
		inside = (length(out_in) < 0.03 && lo.y > hy - top_drop - 0.01 && lo.y <= hy + SW2_STAIR_DIM_LIFT) ? 1.0 : 0.0;
	}
	return vec2(inside, dist);
}

vec2 sw2_pit(vec3 p, float top_drop) {
	vec2 a = sw2_pit_one(p, sw2_cut0_c, sw2_cut0_h, top_drop);
	vec2 b = sw2_pit_one(p, sw2_cut1_c, sw2_cut1_h, top_drop);
	vec2 c = sw2_pit_one(p, sw2_cut2_c, sw2_cut2_h, top_drop);
	vec2 e = sw2_pit_one(p, sw2_cut3_c, sw2_cut3_h, top_drop);
	return vec2(max(max(a.x, b.x), max(c.x, e.x)), min(min(a.y, b.y), min(c.y, e.y)));
}

#endif
