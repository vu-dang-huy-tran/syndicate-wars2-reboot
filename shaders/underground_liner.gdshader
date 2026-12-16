// underground_liner.gdshader – DIE HÜLLE DES UNTERGRUNDS (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19):
// Innenwände eines Kellers in voller Höhe bis zum Boden, das schraffierte Schnittband an den nahen Außenflächen bis
// Brüstungshöhe, Boden- und Kappenflächen – damit ein aufgeschnittener Boden nie leeres Schwarz zeigt. Gebaut von
// scripts/world/underground/underground_kit.gd (basement_liner), Sichtebene Config.UNDERGROUND_VISUAL_LAYER.
//
// WARUM DAS FUNKTIONIERT (Strahlen durch die Öffnung, die underground_cut.gdshaderinc in den Boden schneidet):
//   - Jeder verworfene Bodenpixel hat einen Sehstrahl, der die Schnittbox trifft – oben durch die Deckfläche oder vorn
//     durch eine Außenfläche. Die Box ist so groß wie die Außenflächen dieser Hülle (Grundriss + OUTER_GROW).
//   - mode 1 AUSSENFLÄCHE, von außen gesehen (Vorderseite = nahe Wand): unter Brüstungshöhe (cut_info.y) das Schnittband
//     – Poché mit 45°-Schraffur, oben eine leuchtende Linie, an der Bodenplatte eine warme –, darüber verworfen: Der Blick
//     geht über die geschnittene Wand in den Raum. Von innen gesehen (Rückseite = ferne Wand hinter der Wandstärke): Erde.
//   - mode 0 INNENWAND: nur die Vorderseite (die nahe Innenwand zeigt vom Auge weg und fällt weg, wie cull_back), volle
//     Höhe vom Fußboden bis zur Straße, aber ZWEIGETEILT (Umbau 2026-10-19, Nutzer zum ersten Bild: „sehr schwer zu
//     erkennen“ – Wände, Boden und Glas trugen dasselbe Cyan-Raster, nichts gab Tiefe):
//       RAUM bis room_top (B2: unter der B1-Platte, B1: unter der Straßenplatte) – Wand im Stil des Bautyps (cut_info.w),
//         hell genug, dass man sie als Raumwand liest (Grundleuchten nach oben stärker), oben eine HELLE KAPPE wie die
//         Wandkronen der Obergeschosse: die Deckenkante des Raums.
//       SCHNITT darüber – dunkles Poché (Erde in Schichten), bei B2 das schraffierte Band der B1-Platte (cut_info.z),
//         oben ein schmales schraffiertes Band der Straßenplatte und GANZ OBEN die grelle Schnittkante auf Straßenhöhe.
//       ECKLINIEN: senkrechte Leuchtlinien an den Wandenden (UV2 = Abstand zu Anfang/Ende der Wand, underground_kit),
//         damit sich die Grube als Kasten liest.
//   - mode 2 FLÄCHEN (Vertexfarbe r): 0 Erdboden unter Wandring und Raum (y = -Platte), 0,5 Schnittkappe auf
//     Brüstungshöhe über der Wandstärke (fängt Strahlen, die in der Wandstärke absteigen), 1 Portal-Kappe (verschlossene
//     Tür in einer Lücke, solange dahinter nichts gezeigt wird; g = Breite, b = Höhe).
// UV: Wände x = Meter entlang der Wand, y = Höhe über dem Fußboden; Kappen x/y = Meter in der Fläche.
// UV2: Innenwände (Abstand zum Wandanfang, Abstand zum Wandende) in Metern, alle anderen Flächen (99, 99).
// VORDER-/RÜCKSEITE nicht über FRONT_FACING (hängt an der Wicklung und am Backend), sondern über die Mesh-Normale in
// Weltkoordinaten gegen die Blickrichtung: vorn = die Normale zeigt zum Auge. Die Beleuchtungsnormale wird passend gesetzt.
// Beleuchtet (die Kellerlichter der Etage wirken), dazu ein Grundleuchten, damit eine schwach beleuchtete Wand nicht in
// der Nacht-Palette absäuft. Kein Schattenwurf (Knoten), keine GI (Knoten: GI_MODE_DISABLED), kein eigenes Licht.
// Stärken bewusst kräftig (Nutzer): Schraffur 0,2, Raumlichter wie tower_dressing (LIT_STRIP 2,6).
// LEUCHTKANTEN LEISER (Nutzer 2026-10-20 zum Pfeilerbild: „die outlines sind viel zu stark am leuchten“): Schnittkante oben
//   (vorher 3,6 auf 7 cm), Ecklinien (2,0), Schnittlinie der nahen Wand (2,2), Kronenlinie (1,6), Stufenkanten (2,2), Handläufe,
//   Portal- und Schottrahmen (2,6) lagen alle über der Glow-Schwelle 1,6 und trugen breite Höfe. Jetzt Uniforms aus config.gd
//   (underground_kit._liner_material setzt sie, die Vorgaben hier sind dieselben Zahlen): rim_glow/rim_width für die Schnittkante,
//   line_glow für alle Leuchtlinien, crown_glow für das Eigenleuchten der hellen Kronen – etwa ein Drittel, unter der Schwelle,
//   dünne Linien ohne Hof. Raumlichter der Keller (Neonröhren, Natriumstreifen) bleiben, wie sie waren.
// TUNNELLICHTER DEZENT (Nutzer 2026-10-20: „die lauflichter in tunneln viel dezenter machen“): Arbeitsleuchten (Kasten 2,6 auf
//   0,9 × 0,14 m alle 6 m), Rippenkanten (1,7), Kabel (0,9), wandernde Leitstriche (0,9 bei 1,3 m/s) und rote Notlichter
//   (bis 2,6, schnell pulsierend) – alles jetzt Uniforms tunnel_* aus underground_kit (Konstanten TUNNEL_*, Vorgaben hier
//   dieselben Zahlen): unter der Glow-Schwelle, kleiner, seltener, Leitlinie steht und atmet nur langsam. Lesbar bleibt der
//   Tunnel über den gleichmäßig hellen Estrich (Grundlicht höher, Lachen flacher und breiter) und die hellen Tübbingfelder.
//
// TUNNEL (Etappe 2, underground_kit.tunnel_liner) – DIESELBE SCHNITTSPRACHE wie die Grube (Nutzer hat den Kellerlook
// abgenommen): Seitenwände mode 0 mit Stil 5 (TUNNEL), Außenflächen mode 1, Kronen/Erdboden mode 2, dazu
//   mode 3 TUNNELBODEN: heller Estrich wie der Kellerboden (Platten 1,5 m), gelb-schwarzer Warnstreifen am Wandfuß, gelbe
//          Sicherheitslinie, Leitlinie in der Mitte, deren Striche zum näheren Ausgang wandern, Winkel-Schwelle am Schott.
//   KEIN Light3D im Tunnel (final.md §4 FPS): Die warmen Arbeitsleuchten an den Wänden sind Leuchtflächen, ihr Licht auf
//   Boden und Wand ist EMISSION (Lachen im Leuchtentakt, Gauß längs, zur Gegenwand abfallend) – so liest sich der Tunnel
//   wie die beleuchtete Grube, ohne einen Strahler zu kosten.
//   tunnel_info (Instanz): x = lichte Breite, y = Länge (Bogen), z = Lage des Schotts (Bogen, Teilungspunkt), w = frei.
//   Tunnel-Ecken haben COLOR.a = 0: dann ist COLOR.g die Wandseite (0/1, Leuchten um eine halbe Teilung versetzt) und
//   COLOR.b die Wandhöhe relativ zu cut_info.x ((h - cut_info.x) / 8 + 0,5) – unter Gelände folgt die Schnittkante oben dem
//   Boden. Vertexfarben sind 8 Bit: relativ zu kodieren hält die Kante auf 3 cm genau. Kellerecken (a = 1) wie bisher.
//   mode 2 kennt dazu SCHUTT (r 0,15..0,35, Schuttwand nach Einsturz: g = Ton, b = Bewehrung) und SCHOTTRAHMEN
//   (r 0,6..0,85: Warnstreifen, g = 1 Leuchtleiste in der Akzentfarbe).
//
// KIOSKTREPPE (Etappe 3b, Nutzer: „treppe benutzen animation, nicht beamen“ – underground_kit._kiosk_stair_node): mode 2 mit
//   r 0,35..0,45 (STEP_KIND 0,4) = Stufen, Podeste, Mittelwange, Laufplatten. g: 0 Trittfläche/Podest (heller Estrich wie der
//   Kellerboden, uv.y = Abstand zur Vorderkante in m: gelber Kantenschutz 5 cm mit Leuchtlinie in der Akzentfarbe genau an der
//   Kante; Podeste tragen uv.y = 9, also keine Kante), 0,5 Setzstufe (dunkler Beton), 1 Wange/Laufplatte (Beton im Schnitt,
//   schraffiert). Kein Licht im Schacht: das Arbeitslicht ist Emission wie im Tunnel. Die Wände des Schachts sind ein Keller-
//   Liner (Stil BUNKER), die Handläufe Schottrahmen-Leuchtleisten (r 0,7, g 1).
// TÜR OFFEN (tunnel_info.w = 1, underground_kit.set_door_open): Eine Portal-Kappe verwirft ihr Türblatt und – als Tunnelkappe –
//   ihre Außenfläche (mode 1): Am Kiosk-Ausgang geht die Figur durch eine offene Tür statt durch ein Blatt.
// VERFALL (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus“): grime.gdshaderinc gr_ug_wall/gr_ug_floor/
//   gr_ug_metal – Sickerfahnen, Kalkausblühung, feuchtes Fußband, Rostläufer unter Pritsche und Leuchten, Risse, Graffiti an
//   den Wänden; Flecken, Risse, abgeplatzte Platten, Dreckkante, Papierhaufen und Pfützen auf dem Boden; Rost auf Schott und
//   Tür. Stärke = Stadtteil × sw2_decay (F10 „City decay“) × grime_amount (Config.UNDERGROUND_GRIME, underground_kit).
//   Die Umformung entsteht EINMAL oben im fragment() (alle Abtastungen dort, nur auf den Uniform mode verzweigt) und wird in
//   den Zweigen rein rechnerisch angewendet – die Zweige hängen an Bildpunktwerten (Raum/Schnitt, Vertexfarben-Arten).
//   Schnittband, Poché, Erde, Leuchtkanten und Lichter bleiben sauber.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

#include "res://shaders/grime.gdshaderinc"

uniform int mode = 0;   // 0 Innenwand, 1 Außenfläche (Schnitt / Erde), 2 Flächen (Erdboden, Schutt, Kappe, Schott, Portal), 3 Tunnelboden
uniform float grime_amount = 1.0;   // Config.UNDERGROUND_GRIME (0 = sauber wie vor 2026-11-30)
uniform bool district_colors = true;   // Config.UNDERGROUND_DISTRICT_COLORS: Tunnel leuchten in den Farben des Viertels

// x = Höhe Fußboden -> Straße, y = Brüstungshöhe (Schnittkante), z = Höhe der Platte darüber liegender Kellerebenen
// (0 = keine), w = Stil (UndergroundKit.theme_of: 0 Bunker, 1 Club, 2 Daten, 3 Klinik, 4 Tresor)
instance uniform vec4 cut_info = vec4(3.5, 1.1, 0.0, 0.0);
instance uniform vec4 accent : source_color = vec4(0.35, 0.95, 1.0, 1.0);
// Tunnel: x = lichte Breite, y = Länge (Bogen, m), z = Lage des Schotts (Bogen, m), w = frei. 0 = kein Tunnel.
instance uniform vec4 tunnel_info = vec4(0.0);

const vec3 POCHE = vec3(0.035, 0.035, 0.045);   // Schnittfläche (Architektur-Poché)
const vec3 EARTH = vec3(0.060, 0.048, 0.040);
const float HATCH_GREY = 0.2;
const float LIT_STRIP = 2.6;     // Raumlichter (Neonröhren, Natriumstreifen, Arbeitsleuchten) – keine Kanten
// Innenwand, Raumteil: Grundleuchten (× Albedo) am Boden und unter der Decke – die Strahler hängen oben und zielen auf den
// Boden, ohne das stünde die Wand im Dunkeln und der Raum läse sich nicht als Raum
const float ROOM_GLOW_LO = 0.24;
const float ROOM_GLOW_HI = 0.42;
const float ROOM_HEIGHT = 3.0;    // Raumhöhe ohne Kellerebene darüber (B1)
const float SLAB_BAND = 0.3;      // B2: Band der B1-Platte unter cut_info.z
const float TOP_BAND = 0.45;      // Straßenplatte im Schnitt unter der Oberkante
// Leuchtkanten (Kopf: LEUCHTKANTEN LEISER) – Vorgaben = Config.UNDERGROUND_RIM_GLOW/_RIM_WIDTH/_LINE_GLOW/_CROWN_GLOW
uniform float rim_glow = 1.1;     // Schnittkante ganz oben an der Straße und Schnittlinie der nahen Wand (vorher 3,6 / 2,2)
uniform float rim_width = 0.05;   // ... ihre Breite (m, vorher 0,07)
uniform float line_glow = 0.75;   // Ecklinien, Kronenlinie, Stufenkanten, Handläufe, Portal-/Schottrahmen (vorher 1,6..2,6)
uniform float crown_glow = 0.3;   // Eigenleuchten der hellen Kronen (vorher 0,45 Schnittkappe, 0,75 Deckenkante)
const float CEIL_LINE = 0.07;     // helle Kappe auf der Deckenkante des Raums
const vec3 CAP_COLOR = vec3(0.70, 0.68, 0.62);
const float CAP_TONE = 0.8;       // Schnittkappe etwas dunkler als die Wandkronen oben: hell, aber kein weißer Balken
const float CAP_LINE = 0.04;      // Leuchtlinie der Schnittkappe zur Raumseite (m, vorher 0,06)
const float CORNER_W = 0.035;     // Ecklinie (m, vorher 0,05)
const vec3 SECTION = vec3(0.13, 0.13, 0.14);   // Beton im Schnitt (Platten)
// Tunnel (Stil 5, mode 3): Farben wie der Kellerboden (interior_kit CELLAR_FLOOR) und die Warnstreifen des Kellers
const vec3 TUNNEL_FLOOR = vec3(0.46, 0.45, 0.42);
const vec3 TUNNEL_WALL = vec3(0.40, 0.39, 0.37);
// KEIN GELB-SCHWARZ MEHR (Nutzer 2026-10-25: „die brücken und tunnel sehen seltsam aus mit dem gelb schwarzen rand“): HAZARD ist
// jetzt dunkler Stahl – Borde, Schott-Schwellen, Rahmen und Sockel lesen sich als Riffelblech statt als Warnanstrich.
const vec3 HAZARD = vec3(0.14, 0.14, 0.16);   // vorher gelb (0,85; 0,66; 0,08)
const vec3 WORK_LIGHT = vec3(1.0, 0.72, 0.45);   // warmweißes Arbeitslicht (wie die Kellerstrahler)
const float RING = 3.0;            // Tübbingring: Rippe alle 3 m
const float RIB_HALF = 0.15;       // halbe Rippenbreite
const float LAMP_Y = 2.3;          // Unterkante der Leuchte über dem Fußboden
const float FRAME_HALF = 0.3;      // halbe Breite des Schottrahmens (m)
// Tunnellichter (Kopf: TUNNELLICHTER DEZENT) – Vorgaben = underground_kit TUNNEL_*, in Klammern der alte Wert
uniform float tunnel_lamp_glow = 0.9;             // Leuchtkasten (2,6)
uniform vec2 tunnel_lamp_size = vec2(0.5, 0.07);  // Leuchtkasten Breite × Höhe, m (0,9 × 0,14)
uniform float tunnel_lamp_spacing = 9.0;          // Leuchte je Wand alle … m, Gegenwand um die Hälfte versetzt (6)
uniform float tunnel_wash = 0.3;                  // Schein auf der Wand unter der Leuchte, × Albedo (0,75)
uniform float tunnel_floor_base = 0.55;           // Grundlicht des Estrichs, × Albedo (0,2)
uniform float tunnel_floor_pool = 0.28;           // Lichtlache unter einer Leuchte obendrauf (0,85)
uniform float tunnel_pool_sigma = 2.2;            // Breite einer Lache längs, m (1,7)
uniform float tunnel_rib_glow = 0.3;              // Leuchtkanten der Tübbingrippen (1,7)
uniform float tunnel_rib_line = 0.012;            // ... halbe Linienbreite, m (0,022)
uniform float tunnel_cable_glow = 0.3;            // Kabel in der Pritsche (0,9)
uniform float tunnel_guide_glow = 0.2;            // Leitlinie in der Bodenmitte (0,9)
uniform float tunnel_guide_speed = 0.0;           // Wandern der Leitstriche zum näheren Ausgang, m/s (1,3)
uniform float tunnel_guide_pulse = 0.3;           // langsames Atmen der Leitlinie, Anteil (0 = ruhig)
uniform float tunnel_alarm_glow = 0.6;            // rote Notlichter, ± 15 % langsam (1,6 ± 1,0 mit 2,5 rad/s)
uniform float tunnel_alarm_spacing = 24.0;        // ... je Wand alle … m, Gegenwand um die Hälfte versetzt (12)

varying vec3 world_pos;
varying vec3 face_n;   // Mesh-Normale in Weltkoordinaten (ungespiegelt)

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lv_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Schmales Band |x - c| < w, über fx (Meter je Pixel) gegen Flimmern verbreitert und abgeschwächt
float lv_line(float x, float c, float w, float fx) {
	float ww = max(w, fx);
	return (1.0 - step(ww, abs(x - c))) * (w / ww);
}

// 45°-Schraffur auf einer Fläche (u, v in Metern), 4 Linien je Meter; aus der Ferne zum Mittelwert
float lv_hatch(vec2 uv, float f) {
	float k = fract((uv.x + uv.y) * 4.0);
	float on = step(0.82, k);
	return mix(on, 0.18, clamp(f * 4.0 - 0.5, 0.0, 1.0));
}

// Beton im Schnitt: Grau mit 45°-Schraffur, leicht eigenleuchtend (bleibt im Dunkel der Grube lesbar)
vec3 lv_section(vec2 uv, float f, out vec3 emission) {
	float hatch = lv_hatch(uv, f);
	emission = vec3(0.07) + vec3(HATCH_GREY * 0.45) * hatch;
	return SECTION + vec3(HATCH_GREY) * hatch;
}

// Tunnel: Lichtlache der Arbeitsleuchten EINER Wand (side 0/1) an der Bogenstelle s – Gauß längs um die nächste Leuchte
// (0..1). Bei 9 m Teilung Leuchten der Wand 0 bei s = 4,5, 13,5 …, der Wand 1 bei 0, 9, 18 … (dieselbe Formel wie die
// Leuchtkästen).
float lv_lamp_dl(float s, float side) {
	float sp = max(tunnel_lamp_spacing, 1.0);
	return (fract(s / sp + 0.5 * side) - 0.5) * sp;
}

float lv_pool(float s, float side) {
	float dl = lv_lamp_dl(s, side);
	float sg = max(tunnel_pool_sigma, 0.1);
	return exp(-dl * dl / (2.0 * sg * sg));
}

void fragment() {
	vec2 uv = UV;
	// Ableitungen vor jedem Verwerfen
	float f = max(fwidth(uv.x + uv.y), 0.0005);
	float fu = max(fwidth(uv.x), 0.0005);
	float fv = max(fwidth(uv.y), 0.0005);
	vec2 ends = UV2;
	float fe = max(fwidth(min(ends.x, ends.y)), 0.0005);
	// Tunnel-Ecken (COLOR.a = 0) tragen ihre Wandhöhe relativ zu cut_info.x (siehe Kopf), Kellerecken nicht
	bool tunnel_vtx = COLOR.a < 0.5;
	float height = tunnel_vtx ? cut_info.x + (COLOR.b - 0.5) * 8.0 : cut_info.x;
	float rail = cut_info.y;
	bool front = dot(face_n, CAMERA_POSITION_WORLD - world_pos) > 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(front ? face_n : -face_n, 0.0)).xyz);
	vec3 albedo = POCHE;
	vec3 emission = vec3(0.0);
	float rough = 0.9;
	float metal = 0.0;

	// ---------- VERFALL (Kopf) – einmal, unverzweigt auf Bildpunktwerten ----------
	int g_theme = int(cut_info.w + 0.5);
	float g_room_top = cut_info.z > 0.0 ? cut_info.z - SLAB_BAND : min(ROOM_HEIGHT, height - TOP_BAND);
	float g_k = gr_zone(world_pos.xz) * grime_amount;
	float g_node = fract(dot(NODE_POSITION_WORLD.xz, vec2(0.0131, 0.0277))) * 40.0;
	vec3 gm = vec3(1.0);
	vec3 gc = vec3(0.0);
	vec2 grr = vec2(1.0, 0.0);
	vec3 gm2 = vec3(1.0);   // mode 2: Metall (Schott, Portal) neben dem Boden (Stufen)
	vec3 gc2 = vec3(0.0);
	vec2 grr2 = vec2(1.0, 0.0);
	vec3 ge = vec3(0.0);    // Leuchtanteile des Stadtteil-Stils (Plakate, Neon-Schein, Ölfilm)
	float g_style = clamp(grime_amount, 0.0, 1.0);   // Stadtteil-Look (Nutzer 2026-11-30: „je nach District soll es anders sein“)
	if (mode == 0) {
		// Tunnel und Bunker voll, die ausgebauten Keller (Club, Daten, Klinik, Tresor) gepflegter
		float tk = (g_theme == 5 || g_theme == 0) ? 1.0 : 0.5;
		float wet = g_theme == 5 ? 1.0 : (g_theme == 0 ? 0.7 : 0.35);
		float rust_y = g_theme == 5 ? 1.85 : (g_theme == 0 ? 2.15 : 0.0);
		float side_seed = g_node + (tunnel_vtx ? step(0.5, COLOR.g) * 7.0 : round(face_n.x * 2.0) + round(face_n.z * 2.0) * 5.0);
		gr_ug_wall(uv, g_room_top, side_seed, world_pos.xz, g_k * tk, wet, rust_y, g_style * tk, gm, gc, grr, ge);
	} else if (mode == 3) {
		float w2g = max(tunnel_info.x * 0.5, 0.5);
		vec2 slab_id = floor(vec2(uv.x / 1.5, uv.y > 0.0 ? 3.0 : 1.0));
		float jl = fract(uv.x / 1.5) * 1.5;
		float grout = clamp(max(lv_line(jl, 0.0, 0.03, fu) + lv_line(jl, 1.5, 0.03, fu), lv_line(uv.y, 0.0, 0.03, fv)), 0.0, 1.0);
		gr_ug_floor(world_pos.xz, slab_id, grout, w2g - abs(uv.y), g_k, 1.0, 1.0, g_style, gm, gc, grr, ge);
	} else if (mode == 2) {
		vec2 sid = vec2(floor(world_pos.y * 5.3), floor(world_pos.x + world_pos.z));
		gr_ug_floor(world_pos.xz, sid, 0.0, 9.0, g_k, 0.0, 0.6, g_style * 0.7, gm, gc, grr, ge);
		gr_ug_metal(world_pos.xz + vec2(world_pos.y * 0.7, world_pos.y), max(0.0, 2.2 - uv.y), g_k, gm2, gc2, grr2);
	}

	// LICHTFARBE DES STADTTEILS für alles, was zum TUNNEL gehört (Röhre, Tunnelboden, Schott- und Portalrahmen – Nutzer
	// 2026-11-30: „die Tunneleingänge sehen noch nicht richtig aus pro District“): eine der zwei Farben des Viertels
	// (gr_street_tone, Zwilling DistrictDecay.LIGHT_TONES), je Tunnelstück gewürfelt. Keller behalten die Farbe ihres Hauses.
	vec3 acc = accent.rgb;
	int g_sid = gr_style_id(world_pos.xz);
	bool g_tube = tunnel_vtx || mode == 3 || (mode == 2 && COLOR.r > 0.6);
	if (district_colors && g_tube && g_sid > 0) {
		acc = gr_street_tone(g_sid, step(0.5, fract(g_node * 0.37)));
	}
	bool door_open = tunnel_info.w > 0.5;
	if (mode == 1) {
		if (door_open) {
			discard;   // Außenfläche einer offenen Tunnelkappe (Kopf: TÜR OFFEN) – die Hülle selbst setzt w nie
		}
		if (front) {
			// Nahe Wand von außen: Schnittband bis Brüstungshöhe, darüber ist die Wand weggeschnitten
			if (uv.y > rail) {
				discard;
			}
			float hatch = lv_hatch(uv, f);
			albedo = POCHE + vec3(HATCH_GREY) * hatch;
			emission = vec3(HATCH_GREY * 0.35) * hatch;
			if (uv.y < 0.0) {
				// Bodenplatte im Schnitt: dichter, kühler
				albedo = POCHE * 1.3 + vec3(0.12) * lv_hatch(uv * 1.7, f * 1.7);
			}
			emission += acc * rim_glow * step(rail - max(rim_width, fv * 1.5), uv.y);       // Schnittkante oben
			emission += vec3(1.0, 0.55, 0.2) * line_glow * (1.0 - step(0.03, abs(uv.y + 0.02)));   // Plattenoberkante, warm
			rough = 1.0;
		} else {
			// Ferne Wand hinter der Wandstärke, von innen gesehen: Erde mit leichten Schichten
			float strata = 0.85 + 0.15 * sin(world_pos.y * 9.0 + 2.0 * lv_hash(vec2(floor(world_pos.y * 3.0), 1.7)));
			albedo = EARTH * strata;
			emission = albedo * 0.25;
			rough = 1.0;
		}
	} else if (mode == 2) {
		float kind = COLOR.r;
		if (kind < 0.15) {
			albedo = EARTH * 0.8;
			emission = albedo * 0.2;
			rough = 1.0;
		} else if (kind < 0.35) {
			// SCHUTT (Schuttwand nach einem Einsturz): Betonbrocken im Ton g, Bewehrung b (rostig, metallisch); vom
			// Arbeitslicht des Tunnels angestrahlt – ohne das ertränke der Haufen im Dunkel der Grube
			float tone = COLOR.g;
			float rebar = COLOR.b;
			vec3 conc = vec3(0.42, 0.41, 0.38) * (0.55 + 0.55 * tone);
			conc *= 1.0 - 0.35 * lv_hatch(uv * 1.3, f * 1.3) * 0.5;   // Bruchflächen leicht schraffiert
			albedo = mix(conc, vec3(0.20, 0.11, 0.06), rebar);
			emission = albedo * WORK_LIGHT * 0.3;
			rough = mix(0.95, 0.55, rebar);
			metal = 0.6 * rebar;
		} else if (kind < 0.45) {
			// KIOSKTREPPE (Kopf): Tritt/Podest, Setzstufe, Wange/Laufplatte nach g
			float part = COLOR.g;
			if (part < 0.25) {
				float n = lv_hash(vec2(floor(world_pos.y * 5.3), 2.7));   // Ton je Stufe (nach der Höhe)
				albedo = TUNNEL_FLOOR * (0.9 + 0.14 * n);
				float nose = 1.0 - step(0.05, uv.y);
				albedo = mix(albedo, HAZARD, nose * 0.9);
				albedo = gt_apply(albedo, gm, gc, 1.0);   // VERFALL (Kopf): abgetretene, fleckige Stufen
				emission = albedo * WORK_LIGHT * 0.32 + HAZARD * 0.3 * nose
					+ acc * line_glow * lv_line(uv.y, 0.01, 0.01, fv);
				rough = gt_apply_r(0.85, grr, 1.0);
			} else if (part < 0.75) {
				albedo = gt_apply(vec3(0.17, 0.17, 0.18), gm, gc, 0.7);
				emission = albedo * WORK_LIGHT * 0.3;
				rough = 0.9;
			} else {
				albedo = lv_section(uv, f, emission);
				rough = 1.0;
			}
		} else if (kind < 0.6) {
			// Schnittkappe (Krone der vorn auf Brüstungshöhe geschnittenen Wand): hell wie die Wandkronen der Obergeschosse,
			// zur Raumseite (uv.y = 0) eine Leuchtlinie in der Akzentfarbe
			albedo = CAP_COLOR * CAP_TONE;
			emission = albedo * crown_glow + acc * line_glow * (1.0 - step(max(CAP_LINE, fv * 1.5), uv.y));
			rough = 0.8;
		} else if (kind < 0.85) {
			// SCHOTTRAHMEN (Tunnel am Teilungspunkt, Absperrung vor der Schuttwand): gelb-schwarzer Warnanstrich in
			// Metern der Fläche, g = 1 eine Leuchtleiste in der Akzentfarbe (Kante des Schotts, Oberkante der Pfosten)
			float glow = COLOR.g;
			float stripe = step(0.5, fract((uv.x + uv.y) * 2.5));
			albedo = mix(mix(vec3(0.04), HAZARD, stripe), vec3(0.03), glow);
			emission = HAZARD * 0.3 * stripe * (1.0 - glow) + mix(acc, vec3(1.0), 0.2) * line_glow * glow;
			albedo = gt_apply(albedo, gm2, gc2, 1.0 - glow);   // VERFALL: Rost auf dem Stahl, Leuchtleiste sauber
			rough = gt_apply_r(0.55, grr2, 1.0 - glow);
			metal = 0.3;
		} else {
			// Portal-Kappe: verschlossene Tür mit leuchtendem Rahmen, zwei Fugen, Warnstreifen unten
			if (door_open) {
				discard;   // offen (Kiosk-Ausgang beim Treppengang)
			}
			float w = max(COLOR.g * 8.0, 0.1);
			float hgt = max(COLOR.b * 8.0, 0.1);
			float frame = 1.0 - step(0.1, min(min(uv.x, w - uv.x), min(uv.y, hgt - uv.y)));
			float seam = lv_line(uv.x, w * 0.5, 0.015, fu) + lv_line(uv.x, w * 0.25, 0.01, fu) + lv_line(uv.x, w * 0.75, 0.01, fu);
			float stripe = step(0.5, fract((uv.x + uv.y) * 2.5)) * (1.0 - step(0.35, uv.y));
			albedo = vec3(0.05, 0.05, 0.06) * (1.0 - 0.5 * clamp(seam, 0.0, 1.0)) + vec3(0.05, 0.05, 0.06) * stripe;
			emission = acc * line_glow * frame + HAZARD * 0.25 * stripe;
			albedo = gt_apply(albedo, gm2, gc2, 1.0 - frame);   // VERFALL: Rost auf dem Türblatt
			rough = gt_apply_r(0.6, grr2, 1.0 - frame);
			metal = 0.4;
		}
	} else if (mode == 3) {
		// ---------- TUNNELBODEN ---------- (UV x = Bogen ab Tunnelanfang, y = quer, 0 in der Mitte; Meter)
		float w2 = max(tunnel_info.x * 0.5, 0.5);
		float len = max(tunnel_info.y, 0.1);
		float s = uv.x;
		float c = uv.y;
		float d = w2 - abs(c);   // Abstand zur nächsten Wand
		// Estrichplatten 1,5 m längs, Stoß in der Mitte; Ton je Platte ±8 % (weniger frisst die Palette)
		float n = lv_hash(floor(vec2(s / 1.5, c > 0.0 ? 3.0 : 1.0)));
		albedo = TUNNEL_FLOOR * (0.9 + 0.16 * n);
		float joint = max(lv_line(fract(s / 1.5) * 1.5, 0.0, 0.014, fu) + lv_line(fract(s / 1.5) * 1.5, 1.5, 0.014, fu),
			lv_line(c, 0.0, 0.014, fv));
		albedo *= 1.0 - 0.35 * clamp(joint, 0.0, 1.0);
		// Warnstreifen 0,3 m am Wandfuß (45°, 0,5-m-Teilung) und gelbe Sicherheitslinie 0,55 m vor der Wand
		float band = 1.0 - step(0.3, d);
		float stripe = mix(step(0.5, fract((s + c) * 2.0)), 0.5, clamp(f * 6.0 - 0.5, 0.0, 1.0));
		albedo = mix(albedo, mix(vec3(0.05), HAZARD, stripe), band * 0.92);
		float yl = lv_line(d, 0.55, 0.05, fv);
		albedo = mix(albedo, vec3(0.34, 0.36, 0.40), yl * 0.9);
		emission = HAZARD * 0.25 * (band * stripe + yl);
		// Leitlinie: 0,8-m-Striche in der Mitte, schmal und leise (Kopf: TUNNELLICHTER DEZENT). Sie wandern nur, wenn
		// tunnel_guide_speed > 0 (dann zum NÄHEREN Ende: vorn s = 0, hinten s = len), sonst stehen sie und atmen langsam.
		float flow = s < len * 0.5 ? 1.0 : -1.0;
		float dash = (1.0 - step(0.55, fract((s + flow * TIME * tunnel_guide_speed) / 1.4)))
			* lv_line(c, 0.0, 0.035, fv);
		dash *= step(0.6, min(s, len - s));   // nicht in den Portalen
		float breath = 1.0 - tunnel_guide_pulse * (0.5 + 0.5 * sin(TIME * 0.7));
		albedo = mix(albedo, acc * 0.45, dash * 0.5);
		emission += acc * tunnel_guide_glow * breath * dash;
		// SCHOTT am Teilungspunkt: Winkel-Warnstreifen über die ganze Breite, je Seite eine Leuchtkante
		if (tunnel_info.y > 0.0) {
			float ds = abs(s - tunnel_info.z);
			float sill = 1.0 - step(FRAME_HALF + 0.12, ds);
			float chev = step(0.5, fract((ds + abs(c) * 0.7) * 2.2));
			albedo = mix(albedo, mix(vec3(0.05), HAZARD, chev), sill * 0.95);
			emission += HAZARD * 0.3 * chev * sill
				+ acc * line_glow * lv_line(ds, FRAME_HALF + 0.12, 0.03, fu);
		}
		// Arbeitslicht: gleichmäßig heller Estrich (Grundlicht), darauf flache, breite Lachen unter den Leuchten beider
		// Wände (Wand 1 liegt bei c = +w2), zur Gegenwand weicher – kein Fleckenmuster mehr, das von Seite zu Seite springt
		float near1 = smoothstep(2.0 * w2 + 0.5, 0.0, w2 - c);
		float near0 = smoothstep(2.0 * w2 + 0.5, 0.0, w2 + c);
		float pool = lv_pool(s, 1.0) * near1 + lv_pool(s, 0.0) * near0;
		// VERFALL (Kopf): Flecken, Risse, Dreckkante, Papierhaufen, Pfützen – vor dem Arbeitslicht, das auf der Albedo liegt
		albedo = gt_apply(albedo, gm, gc, 1.0);
		emission += albedo * WORK_LIGHT * (tunnel_floor_base + tunnel_floor_pool * pool) + ge;
		rough = gt_apply_r(0.85, grr, 1.0);
	} else {
		// Innenwand: nur die Vorderseite
		if (!front) {
			discard;
		}
		int theme = int(cut_info.w + 0.5);
		float u = uv.x;
		float v = uv.y;
		float slab = cut_info.z;
		// Raumhöhe: B2 bis unter die B1-Platte, B1 bis unter die Straßenplatte
		float room_top = slab > 0.0 ? slab - SLAB_BAND : min(ROOM_HEIGHT, height - TOP_BAND);
		if (v < room_top) {
			// ---------- RAUM ----------
			if (theme == 1) {
				// CLUB: dunkelvioletter Lack, senkrechte Neonröhren alle 3 m (Magenta/Cyan im Wechsel), Leuchtlinie am Boden
				albedo = vec3(0.12, 0.085, 0.14);
				rough = 0.2;
				float cell = floor(u / 3.0);
				float tube = lv_line(fract(u / 3.0) * 3.0, 1.5, 0.04, fu) * step(0.3, v) * (1.0 - step(min(2.5, room_top - 0.2), v));
				vec3 tube_col = mod(cell, 2.0) < 0.5 ? vec3(1.0, 0.1, 0.75) : vec3(0.1, 0.9, 1.0);
				emission = tube_col * LIT_STRIP * tube + acc * 2.0 * (1.0 - step(0.05, v));
			} else if (theme == 2) {
				// DATEN: blauschwarz, blinkendes LED-Raster, Kabelpritsche oben
				albedo = vec3(0.07, 0.10, 0.16);
				rough = 0.5;
				vec2 cell = floor(vec2(u, v) / 0.2);
				vec2 fr = fract(vec2(u, v) / 0.2);
				float dot_on = step(fr.x, 0.3) * step(fr.y, 0.3) * step(0.4, v) * (1.0 - step(2.4, v));
				float blink = step(0.7, lv_hash(cell + floor(TIME * 2.0 + lv_hash(cell) * 7.0)));
				vec3 led = mix(vec3(0.1, 1.0, 0.5), vec3(0.2, 0.8, 1.0), lv_hash(cell + 3.1));
				emission = led * 1.5 * dot_on * blink * (1.0 - clamp(fu * 20.0 - 0.5, 0.0, 1.0))
					+ vec3(0.1, 0.8, 1.0) * 1.2 * lv_line(v, 2.5, 0.05, fv);
			} else if (theme == 3) {
				// KLINIK: weiß-türkise Fliesen, türkiser Streifen auf Hüfthöhe, rote Kreuze alle 6 m
				vec2 g = abs(fract(vec2(u, v) / 0.3 + 0.5) - 0.5) * 0.3;
				float joint = 1.0 - step(0.012, min(g.x, g.y));
				albedo = mix(vec3(0.70, 0.80, 0.80), vec3(0.45, 0.58, 0.58), joint);
				rough = 0.3;
				vec2 q = vec2(fract(u / 6.0 + 0.5) * 6.0 - 3.0, v - 1.7);
				float plus = max(step(abs(q.x), 0.08) * step(abs(q.y), 0.25), step(abs(q.x), 0.25) * step(abs(q.y), 0.08));
				emission = vec3(0.1, 0.9, 0.8) * 1.4 * lv_line(v, 1.0, 0.05, fv) + vec3(1.0, 0.08, 0.06) * 2.0 * plus;
			} else if (theme == 4) {
				// TRESOR: bernsteinfarbene Stahlpaneele mit Fugen und Nieten, Bernsteinstreifen
				vec2 pn = vec2(u / 1.2, v / 1.0);
				vec2 fr = fract(pn);
				float seam = 1.0 - step(0.015, min(min(fr.x, 1.0 - fr.x) * 1.2, min(fr.y, 1.0 - fr.y)));
				vec2 rc = min(fr, 1.0 - fr) * vec2(1.2, 1.0);
				float rivet = 1.0 - step(0.03, length(rc - vec2(0.08)));
				albedo = mix(vec3(0.30, 0.20, 0.08), vec3(0.08, 0.05, 0.02), seam) + vec3(0.4, 0.3, 0.12) * rivet;
				rough = 0.45;
				metal = 0.6;
				emission = vec3(1.0, 0.6, 0.1) * 2.0 * lv_line(v, 2.13, 0.03, fv);
			} else if (theme == 5) {
				// TUNNEL: helle Tübbingfelder zwischen dunklen Rippen (0,3 m alle 3 m) mit leise leuchtenden Innenkanten,
				// Warnsockel, Kabelpritsche auf 1,9 m, kleine warme Arbeitsleuchten (tunnel_lamp_spacing, die Gegenwand um
				// die Hälfte versetzt), seltene rote Notlichter (tunnel_alarm_spacing). Alles dezent (Kopf: TUNNELLICHTER
				// DEZENT). Das Licht der Leuchten auf der Wand ist Emission (kein Light3D).
				float side = tunnel_vtx ? step(0.5, COLOR.g) : 0.0;
				float n = lv_hash(vec2(floor(u / RING), side * 7.0 + floor(v / 1.5)));
				albedo = TUNNEL_WALL * (0.88 + 0.22 * n);
				float rc = abs(fract(u / RING + 0.5) - 0.5) * RING;   // Abstand zur nächsten Rippenmitte
				float rib = 1.0 - step(RIB_HALF, rc);
				albedo = mix(albedo, vec3(0.07, 0.07, 0.085), rib);
				float in_room = step(0.32, v) * (1.0 - step(room_top - 0.06, v));
				emission = acc * tunnel_rib_glow * lv_line(rc, RIB_HALF, tunnel_rib_line, fu) * in_room;
				// Warnsockel 0,3 m
				float skirt = 1.0 - step(0.3, v);
				float stripe = step(0.5, fract((u + v) * 2.0));
				albedo = mix(albedo, mix(vec3(0.04), HAZARD, stripe), skirt);
				emission += HAZARD * 0.25 * stripe * skirt;
				// Kabelpritsche: dunkles Blech, drei Kabel (rot, Akzent, weiß)
				float tray = step(1.85, v) * (1.0 - step(2.05, v));
				albedo = mix(albedo, vec3(0.05, 0.05, 0.06), tray);
				emission += (vec3(1.0, 0.25, 0.1) * lv_line(v, 1.91, 0.012, fv) + acc * lv_line(v, 1.96, 0.012, fv)
					+ vec3(0.8) * lv_line(v, 2.0, 0.01, fv)) * tunnel_cable_glow * tray;
				// Arbeitsleuchte: kleiner Leuchtkasten (tunnel_lamp_size), darunter ein schwacher Schein auf der Wand
				float dl = lv_lamp_dl(u, side);
				float lamp = (1.0 - step(tunnel_lamp_size.x * 0.5, abs(dl))) * step(LAMP_Y, v)
					* (1.0 - step(LAMP_Y + tunnel_lamp_size.y, v));
				albedo = mix(albedo, vec3(0.75, 0.7, 0.62), lamp);
				emission += WORK_LIGHT * tunnel_lamp_glow * lamp;
				float wash = lv_pool(u, side) * smoothstep(0.0, LAMP_Y, v) * (1.0 - step(LAMP_Y + 0.2, v));
				emission += albedo * WORK_LIGHT * tunnel_wash * wash * (1.0 - lamp);
				// Notlicht: kleine rote Punkte auf 0,6 m, selten, kaum merklich pulsierend
				float asp = max(tunnel_alarm_spacing, 1.0);
				float dr = (fract(u / asp + 0.25 + side * 0.5) - 0.5) * asp;
				float red = (1.0 - step(0.05, abs(dr))) * (1.0 - step(0.05, abs(v - 0.62)));
				emission += vec3(1.0, 0.06, 0.04) * tunnel_alarm_glow * (1.0 + 0.15 * sin(TIME * 0.7)) * red;
				rough = 0.85;
			} else {
				// BUNKER: helle Betonpaneele mit 2,4-m-Fugen, gelb-schwarzer Warnsockel, Natriumstreifen auf 2,2 m
				float n = lv_hash(floor(vec2(u / 2.4, v / 1.2)));
				albedo = vec3(0.42, 0.41, 0.39) * (0.85 + 0.25 * n);
				float joint = max(lv_line(fract(u / 2.4) * 2.4, 0.0, 0.03, fu) + lv_line(fract(u / 2.4) * 2.4, 2.4, 0.03, fu),
					lv_line(fract(v / 1.2) * 1.2, 0.0, 0.02, fv));
				albedo *= 1.0 - 0.5 * clamp(joint, 0.0, 1.0);
				float skirt = 1.0 - step(0.3, v);
				float stripe = step(0.5, fract((u + v) * 2.0));
				albedo = mix(albedo, mix(vec3(0.04), HAZARD, stripe), skirt);
				emission = HAZARD * 0.25 * stripe * skirt
					+ vec3(1.0, 0.55, 0.15) * LIT_STRIP * lv_line(v, min(2.23, room_top - 0.25), 0.03, fv);
			}
			// VERFALL (Kopf) – vor dem Grundleuchten, damit der Dreck auch das Eigenleuchten der Wand dämpft
			albedo = gt_apply(albedo, gm, gc, 1.0);
			rough = gt_apply_r(rough, grr, 1.0);
			emission += ge;
			// Grundleuchten nach oben stärker: die Deckenstrahler streifen die Wand von oben
			emission += albedo * mix(ROOM_GLOW_LO, ROOM_GLOW_HI, clamp(v / max(room_top, 0.1), 0.0, 1.0));
			// SCHOTT am Teilungspunkt eines Tunnels (door_passed fällt hier – der Türton braucht einen sichtbaren Rahmen):
			// Rahmen in voller Raumhöhe auf beiden Wänden, Warnanstrich mit Leuchtkanten außen und einer Fuge in der Mitte
			if (tunnel_vtx && tunnel_info.y > 0.0) {
				float ds = abs(u - tunnel_info.z);
				float fr = 1.0 - step(FRAME_HALF, ds);
				float chev = step(0.5, fract((ds + v * 0.5) * 2.5));
				albedo = mix(albedo, mix(vec3(0.05), HAZARD, chev), fr);
				emission = mix(emission, HAZARD * 0.3 * chev, fr);
				emission += mix(acc, vec3(1.0), 0.2) * line_glow
					* (lv_line(ds, FRAME_HALF, 0.035, fu) + 0.6 * lv_line(ds, 0.0, 0.02, fu));
			}
		} else {
			// ---------- SCHNITT über dem Raum ----------
			// Poché: dunkle Erde in Schichten (0,4-m-Lagen, Ton ±30 %), ohne jedes Raster
			float strata = 0.65 + 0.35 * lv_hash(vec2(floor(v * 2.5), 3.1));
			albedo = EARTH * strata;
			emission = albedo * 0.15;
			rough = 1.0;
			metal = 0.0;
			// B2: Platte der Kellerebene darüber (B1-Fußboden) im Schnitt, oben eine warme Linie
			if (slab > 0.0 && v < slab) {
				albedo = lv_section(uv, f, emission);
				emission += vec3(1.0, 0.55, 0.2) * line_glow * step(slab - 0.04, v);
			}
			// Straßenplatte im Schnitt unter der Oberkante
			if (v > height - TOP_BAND) {
				albedo = lv_section(uv, f, emission);
			}
		}
		// DECKENKANTE des Raums: helle Kappe (wie die Wandkronen der Obergeschosse) – die Linie, an der der Raum endet und
		// der Schnitt beginnt, gibt der Grube die Tiefe
		float ceil_l = lv_line(v, room_top - CEIL_LINE * 0.5, CEIL_LINE * 0.5, fv);
		albedo = mix(albedo, CAP_COLOR, ceil_l);
		emission = mix(emission, CAP_COLOR * crown_glow * 1.5, ceil_l);
		// ECKLINIEN über die ganze Höhe
		float corner = 1.0 - step(max(CORNER_W, fe * 1.5), min(ends.x, ends.y));
		emission += acc * line_glow * corner;
		// SCHNITTKANTE oben an der Straße: hell, leicht zu Weiß gezogen, schmal und ohne Hof
		emission += mix(acc, vec3(1.0), 0.25) * rim_glow * step(height - max(rim_width, fv * 1.5), v);
	}
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = rough;
	METALLIC = metal;
}
