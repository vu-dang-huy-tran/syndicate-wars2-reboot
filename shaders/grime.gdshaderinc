// grime.gdshaderinc – VERFALL der Stadt: Dreck, Risse, Öl, Rost, Flicken, Müll, Moos, Graffiti – und JEDER STADTTEIL HAT SEINE
// EIGENE SHADER-OPTIK. Ein Cyberpunk-Dystopie-Look statt frisch geputzter Modellstadt.
//
// ZWEI EBENEN je Stadtteil (Profile und Stil stehen in scripts/data/district_decay.gd):
//   1. STÄRKEN (Karte A/B): wie viel Verfall, Rost, Moos, Ruß, Graffiti, Müll, vernagelte Fenster, Risse – ein gemeinsamer
//      Grundlook, der je Viertel stärker oder schwächer läuft.
//   2. STIL (Karte C): ein eigener Look mit eigenen Mustern auf Fassade, Straße, Gehweg und Dach:
//        1 SLUMS       Flickwerk: Wellblech, blaue und orange Planen, Bretter über der Wand; Schlamm; Erde über dem Pflaster
//        2 INDUSTRIE   Blechpaneele mit Fugen und Nieten, Warn-Streifen, schwefelgelbe Chemiefahnen, irisierender Ölfilm
//        3 VERGNÜGEN   Rotlicht-Lack: glänzende Wände mit Neon-Schein von unten, bunte Plakate, glatter nasser Belag
//        4 ARENA       Fan-Farben: grün-weiße Sockelbänder, Chevrons, Farbreste und Reifenspuren
//        5 ZENTRUM     Plakatschichten: übereinandergeklebte, eingerissene Papierbahnen
//        6 WOHNEN      Pastellputz: je Wand eine Farbe, darunter eine andere; Wasserflecken unter den Fenstern
//        7 TEMPEL      Mauerwerk aus Quadern mit Mörtelfugen, Weihrauchruß, Goldsplitter
//        8 FINANZ      Smogfilm nach oben, Geschossfugen, Fensterputzer-Bögen, polierter Boden mit Messingfugen
//        9 REGIERUNG   Sichtbeton mit Schalungsfugen und Ankerlöchern, Absperrstreifen am Sockel und am Bordstein
//
// QUELLEN, alle Shader-Globals (project.godot [shader_globals], gesetzt von district_decay.gd / world_environment_builder):
//   sw2_grunge      RGB-Textur (assets/grunge.res, erzeugt von tools/make_grunge.gd): R = Flecken (gleichverteilt 0..1),
//                   G = Risse (Linien), B = Körnchen (Müll, Lochfraß)
//   sw2_decay       Gesamtstärke 0..1,6 (F10-Panel "City decay", Config.DECAY). 0 = sauber wie früher.
//   sw2_district_a/b/c + sw2_district_grid   die STADTTEIL-KARTE, nearest gefiltert (ein Texel je Häuserblock, auf freien
//                   Karten je 11-m-Zelle). A: x Verfall gesamt, y Rost, z Moos, w Ruß   B: x Graffiti, y Müll, z vernagelte
//                   Fenster, w Risse/Öl   C: x Stil-Nummer (Byte = Nummer * 16, 0 = kein eigener Stil).
//                   Je Kanal von A/B Byte = Wert / 2 (0..2). 128 = 1,0 = neutral – genau das enthalten die Vorgabe-Texturen
//                   (assets/district_default.res, district_style_default.res), wenn nie eine Karte gebaut wurde.
// Die Textur ist RANGENTZERRT: eine Schwelle von 0,8 auf R heißt "die dunkelsten/hellsten 20 % der Fläche". Maßstab =
// Meter je Wiederholung der Textur (512 px): Fleckenwolken ~125 px, also tile / 4 Meter groß.
// REGELN, an denen diese Datei hängt:
//   * Kein Verzweigen auf Werten, die je Bildpunkt variieren, VOR einer Abtastung – nur auf Uniforms (sw2_decay):
//     texture() in ungleichförmigem Kontrollfluss hat undefinierte Ableitungen (Mip-Wahl springt, Linien flackern).
//   * Die Stil-Funktionen (gr_wall_*, gr_style_*) rechnen REIN mit ALU (gr_hash, sin, fract) – keine Abtastung, kein fwidth.
//     Darum darf der Stil ein if (sid == n) sein: Die Nummer ist je Block konstant, und an Blockgrenzen gibt es nichts, was
//     verrutschen könnte. Feine Muster (Nieten, Ankerlöcher) blendet der Aufrufer über `fine` aus der Ferne aus.
//   * Dünne Dinge brauchen Kontrast, nicht Breite (Palette + Dither zerlegen 1-px-Linien); Risse darum kräftig dunkel.
//   * Innerhalb eines Stadtteils schwankt die Stärke blockweise (gr_zone), sonst wirkt es wie ein Filter.

global uniform sampler2D sw2_grunge : repeat_enable, filter_linear_mipmap;
global uniform float sw2_decay;
global uniform sampler2D sw2_district_a : filter_nearest, repeat_disable;
global uniform sampler2D sw2_district_b : filter_nearest, repeat_disable;
global uniform sampler2D sw2_district_c : filter_nearest, repeat_disable;
global uniform vec4 sw2_district_grid;

float gr_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Weich berandetes Rechteck (Mitte c, halbe Maße hs), 1 innen, 0 außen
float gr_rect(vec2 p, vec2 c, vec2 hs) {
	vec2 d = abs(p - c) - hs;
	return 1.0 - smoothstep(-0.03, 0.03, max(d.x, d.y));
}

// Eine Abtastung: x Flecken, y Risse, z Körnchen. tile = Meter je Wiederholung.
vec3 gr_tex(vec2 p, float tile) {
	return texture(sw2_grunge, p / tile).rgb;
}

// Stadtteil-Profil an der Weltposition p (x, z). Jeder Kanal 0..2, 1 = neutral.
vec2 gr_district_uv(vec2 p) {
	return (p - sw2_district_grid.xy) / sw2_district_grid.zw;
}
vec4 gr_style_a(vec2 p) {   // x Verfall, y Rost, z Moos, w Ruß
	return texture(sw2_district_a, gr_district_uv(p)) * 2.0;
}
vec4 gr_style_b(vec2 p) {   // x Graffiti, y Müll, z vernagelte Fenster, w Risse/Öl
	return texture(sw2_district_b, gr_district_uv(p)) * 2.0;
}
// Stil-Nummer des Stadtteils (0 = keiner, 1..9 siehe Kopf)
int gr_style_id(vec2 p) {
	return int(floor(texture(sw2_district_c, gr_district_uv(p)).r * 255.0 / 16.0 + 0.5));
}

// Karte C ganz: r Stil-Nummer * 16, g Fensterlicht, b Zustand der Fahrbahn (Byte = Wert / 2, 128 = 1,0 = neutral)
vec4 gr_style_c(vec2 p) {
	return texture(sw2_district_c, gr_district_uv(p));
}
int gr_style_of(vec4 c) {
	return int(floor(c.r * 255.0 / 16.0 + 0.5));
}
// Fensterlicht-Faktor des Stadtteils (arm 0,45 .. reich 1,2). Bei sw2_decay = 0 gilt der alte Zustand (1,0).
float gr_light_k(vec4 c) {
	return mix(1.0, clamp(c.g * 2.0, 0.0, 1.8), clamp(sw2_decay, 0.0, 1.0));
}
// Zustand der Fahrbahn (arm 0,3: Markierungen verblasst und dunkel .. reich 1,3: scharf und leuchtend)
float gr_road_k(vec4 c) {
	return mix(1.0, clamp(c.b * 2.0, 0.0, 1.6), clamp(sw2_decay, 0.0, 1.0));
}

// Farbe einer Fahrbahnmarkierung je Stadtteil. kind: 0 Mittellinie, 1 Randlinie, 2 Zebrastreifen; base = Vorgabe des Materials.
vec3 gr_marking(int sid, int kind, vec3 base) {
	if (sid == 1) { return kind == 2 ? vec3(0.42, 0.52, 0.24) : base * 0.75; }
	if (sid == 2) { return kind == 0 ? vec3(1.0, 0.5, 0.04) : (kind == 2 ? vec3(0.9, 0.72, 0.08) : base); }
	if (sid == 3) { return kind == 0 ? vec3(1.0, 0.14, 0.6) : (kind == 1 ? vec3(0.2, 0.85, 1.0) : vec3(0.85, 0.3, 1.0)); }
	if (sid == 4) { return kind == 0 ? vec3(0.9, 0.92, 0.96) : base; }
	if (sid == 6) { return kind == 0 ? vec3(0.88, 0.82, 0.5) : base; }
	if (sid == 7) { return kind == 0 ? vec3(1.0, 0.72, 0.18) : (kind == 2 ? vec3(0.9, 0.38, 0.2) : base); }
	if (sid == 8) { return kind == 0 ? vec3(0.7, 0.9, 1.0) : (kind == 2 ? vec3(0.2, 0.9, 1.0) : base); }
	if (sid == 9) { return kind == 0 ? vec3(0.95, 0.95, 1.0) : (kind == 2 ? vec3(0.8, 0.88, 1.0) : base); }
	return base;
}

// STRASSENSCHEIN AM TURMFUSS (facade.gdshader, Config.TOWER_STREET_WASH): Farbe des Straßenlichts je Stadtteil. Zwei Töne;
// which 0..1 blendet von Ton A nach Ton B (abschnittsweise entlang der Wand). Linear, satt und gedeckt (hellster Kanal <= 1):
// nie Grau (die LUT macht daraus Sandbraun) und nie Weiß (wird Pfirsich). Rein ALU wie alle Stil-Funktionen.
// Stil 3 MUSS die beiden Farben des alten Saums behalten (gr_wall_vergnuegen), damit Turm und niedriger Nachbar an derselben
// Wandflucht dieselben Farbabschnitte zeigen. Die Mischung zweier Töne kann grau werden (Zentrum: Cyan + Amber) – der
// Aufrufer senkt deshalb an der Naht zwischen ungleichen Abschnitten die Stärke ab.
vec3 gr_street_tone(int sid, float which) {
	vec3 a = vec3(0.08, 0.55, 0.85);   // 0 = keine Karte (Menü, Editor ohne Stadt, Kartenrand): Cyan / Violett, die Hausfarben des Spiels
	vec3 b = vec3(0.62, 0.20, 0.85);
	if (sid == 1) { a = vec3(1.00, 0.48, 0.08); b = vec3(0.80, 0.20, 0.08); }        // Slums: Natriumdampf-Amber / Glutrot
	else if (sid == 2) { a = vec3(0.92, 0.78, 0.10); b = vec3(1.00, 0.40, 0.05); }   // Industrie: Schwefelgelb / Orange
	else if (sid == 3) { a = vec3(0.95, 0.08, 0.45); b = vec3(0.10, 0.55, 0.95); }   // Vergnügen: Magenta / Cyan (= alter Saum)
	else if (sid == 4) { a = vec3(0.14, 0.90, 0.38); b = vec3(0.12, 0.70, 0.90); }   // Arena: Flutlichtgrün / Türkis
	else if (sid == 5) { a = vec3(0.05, 0.70, 0.95); b = vec3(1.00, 0.50, 0.12); }   // Zentrum: Cyan / Amber (kalt gegen warm)
	else if (sid == 6) { a = vec3(1.00, 0.64, 0.26); b = vec3(0.95, 0.38, 0.28); }   // Wohnen: warmes Lampenlicht / Koralle
	else if (sid == 7) { a = vec3(1.00, 0.74, 0.20); b = vec3(0.95, 0.45, 0.10); }   // Tempel: Gold / Safran
	else if (sid == 8) { a = vec3(0.08, 0.72, 0.95); b = vec3(0.30, 0.42, 1.00); }   // Finanz: kaltes Cyan / Kobalt
	else if (sid == 9) { a = vec3(0.42, 0.60, 1.00); b = vec3(0.22, 0.70, 0.92); }   // Regierung: kühles Blauweiß / Eisblau
	return mix(a, b, which);
}

// BELAG DER FAHRBAHN je Stadtteil (rein ALU), direkt nach dem Grundasphalt, VOR Radspuren, Flicken und Markierungen.
// fine = 1 nah / 0 fern (Fugen und Pflastersteine blenden aus der Ferne aus).
void gr_road_base(int sid, vec2 p, float fine, inout vec3 albedo, inout float roughness) {
	if (sid == 1) {          // Slums: Schotter und festgefahrene Erde
		albedo = mix(albedo, vec3(0.12, 0.09, 0.065) * (0.7 + 0.6 * gr_hash(floor(p * 7.0))), 0.55);
		roughness = mix(roughness, 0.95, 0.6);
	} else if (sid == 2) {   // Industrie: rußschwarz
		albedo *= 0.7;
	} else if (sid == 3) {   // Vergnügen: Hochglanz mit violettem Stich
		albedo *= vec3(1.1, 0.95, 1.2);
		roughness *= 0.6;
	} else if (sid == 4) {   // Arena: rotbraune Laufbahn
		albedo *= vec3(1.5, 0.9, 0.8);
	} else if (sid == 6) {   // Wohnen: ausgebleichter Teer
		albedo *= 1.25;
	} else if (sid == 7) {   // Tempel: Kopfsteinpflaster
		vec2 q = p * 2.4;
		float row = floor(q.y);
		float qx = q.x + 0.5 * mod(row, 2.0);
		vec2 cell = vec2(fract(qx), fract(q.y));
		float joint = 1.0 - smoothstep(0.0, 0.09, min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y)));
		vec3 stone = vec3(0.17, 0.15, 0.13) * (0.7 + 0.6 * gr_hash(vec2(floor(qx), row)));
		albedo = mix(albedo, mix(stone, vec3(0.04), joint * fine), 0.9);
		roughness = mix(roughness, 0.7, 0.6);
	} else if (sid == 8) {   // Finanz: dunkel-bläulich und glatt
		albedo *= vec3(0.8, 0.85, 1.05);
		roughness *= 0.75;
	} else if (sid == 9) {   // Regierung: heller Beton mit Dehnfugen im 5-m-Raster
		vec2 j = abs(fract(p / 5.0) - 0.5);
		float seam = 1.0 - smoothstep(0.0, 0.012, min(0.5 - j.x, 0.5 - j.y));
		albedo = mix(albedo, vec3(0.28, 0.28, 0.29), 0.7);
		albedo *= 1.0 - 0.45 * seam * fine;
	}
}

// Wie verwahrlost ist es HIER? Profil des Stadtteils x Schwankung im Block-Maßstab (0,75 .. 1,25) x sw2_decay.
float gr_zone_a(vec2 p, vec4 sa) {
	return sw2_decay * sa.x * mix(0.75, 1.25, texture(sw2_grunge, p / 330.0 + vec2(0.37, 0.61)).r);
}
float gr_zone(vec2 p) {
	return gr_zone_a(p, gr_style_a(p));
}

vec3 gr_spray_color(float r) {
	// Sprühdosenfarben: ziemlich satt, damit sie die 40-Farben-Palette überleben
	if (r < 0.17) return vec3(0.03, 0.62, 0.78);   // Cyan
	if (r < 0.34) return vec3(0.82, 0.07, 0.42);   // Magenta
	if (r < 0.50) return vec3(0.88, 0.68, 0.06);   // Gelb
	if (r < 0.64) return vec3(0.30, 0.78, 0.14);   // Grün
	if (r < 0.78) return vec3(0.86, 0.30, 0.04);   // Orange
	if (r < 0.90) return vec3(0.62, 0.62, 0.66);   // Silber
	return vec3(0.12, 0.08, 0.5);                  // Blau
}

// ===============================================================================================================
//  STIL-OPTIK AUF FASSADEN (rein ALU). wall = Meter entlang der Wand (x) und Höhe darüber (height), seed = je Wandseite,
//  k = Verfall hier (0..1,8), wallness = 1 auf Wand, 0 auf Glas, fine = 1 nah / 0 fern (Feinheiten ausblenden).
// ===============================================================================================================

// 1 SLUMS – Flickwerk: Wellblech, Planen und Bretter über der Wand
void gr_wall_slums(vec2 wall, float height, float seed, float k, float wallness, inout vec3 albedo, inout float roughness) {
	vec2 cell = vec2(floor(wall.x / 2.4), floor(height / 1.9));
	float on = step(gr_hash(cell + vec2(seed, 1.0)), 0.36 * min(k, 1.4)) * step(0.2, height) * step(height, 9.5);
	vec2 c = (cell + 0.5 + (vec2(gr_hash(cell + vec2(3.1, 0.0)), gr_hash(cell + vec2(7.7, 0.0))) - 0.5) * 0.3) * vec2(2.4, 1.9);
	vec2 hs = vec2(0.65 + 0.45 * gr_hash(cell + vec2(11.0, 0.0)), 0.45 + 0.4 * gr_hash(cell + vec2(13.0, 0.0)));
	float m = gr_rect(vec2(wall.x, height), c, hs) * on * wallness;
	float kind = gr_hash(cell + vec2(17.0, 5.0));
	float rib = 0.5 + 0.5 * sin(wall.x * 22.0);
	vec3 metal = mix(vec3(0.12, 0.115, 0.11), vec3(0.26, 0.24, 0.22), rib);
	metal = mix(metal, vec3(0.34, 0.15, 0.07), 0.5 * gr_hash(floor(vec2(wall.x * 3.0, height * 3.0)) + cell));
	vec3 tarp_c = mix(vec3(0.06, 0.24, 0.55), vec3(0.80, 0.34, 0.05), step(0.5, gr_hash(cell + vec2(23.0, 0.0))));
	vec3 tarp = tarp_c * (0.7 + 0.45 * (0.5 + 0.5 * sin((wall.x + height * 0.6) * 9.0 + gr_hash(cell) * 6.0)));
	vec3 wood = vec3(0.21, 0.14, 0.08) * (0.7 + 0.5 * step(0.12, fract(height * 2.5)));
	vec3 col = kind < 0.45 ? metal : (kind < 0.78 ? tarp : wood);
	albedo = mix(albedo, col, m);
	roughness = mix(roughness, 0.85, m);
}

// 2 INDUSTRIE – Blechpaneele, Nieten, Warnstreifen, Chemiefahnen
void gr_wall_industrie(vec2 wall, float height, float seed, float fine, float wallness, inout vec3 albedo) {
	vec2 fr = fract(vec2(wall.x / 1.5, height / 3.0));
	float dx = min(fr.x, 1.0 - fr.x) * 1.5;   // Meter zur senkrechten Fuge
	float dy = min(fr.y, 1.0 - fr.y) * 3.0;   // Meter zur waagerechten Fuge
	float seam = (1.0 - smoothstep(0.02, 0.05, dx)) + (1.0 - smoothstep(0.015, 0.04, dy));
	albedo *= 1.0 - 0.45 * clamp(seam, 0.0, 1.0) * wallness * fine;
	// Nietenreihe neben jeder senkrechten Fuge, alle 25 cm
	float rv = length(vec2(dx - 0.12, (fract(height * 4.0) - 0.5) * 0.25));
	albedo += vec3(0.05) * (1.0 - smoothstep(0.025, 0.045, rv)) * fine * wallness;
	// gelb-schwarze Warnstreifen am Sockel, abschnittsweise
	float on = step(gr_hash(vec2(floor(wall.x / 6.0), seed + 4.0)), 0.32) * step(height, 1.05);
	float stripe = step(0.5, fract((wall.x + height) * 1.1));
	albedo = mix(albedo, mix(vec3(0.05), vec3(0.78, 0.62, 0.04), stripe), on * 0.85 * wallness);
	// schwefelgelb-grüne Chemiefahnen
	float col_h = gr_hash(vec2(floor(wall.x * 1.1), seed + 9.0));
	float run = step(0.8, col_h) * smoothstep(1.0, 4.0, height) * (0.6 + 0.4 * gr_hash(vec2(floor(height * 0.7), floor(wall.x * 1.1))));
	albedo = mix(albedo, vec3(0.30, 0.34, 0.07), run * 0.45 * wallness);
}

// 3 VERGNÜGEN – glänzender Lack, Neon-Schein von unten, bunte Plakate
// Der Neon-Schein von unten aus gr_wall_vergnuegen, noch einmal als eigener Wert: facade.gdshader zieht ihn bei Türmen wieder
// ab und setzt dafür den Straßenschein (ERSETZEN, nicht addieren). ZWILLING der beiden Zeilen "vec3 spill = ..." und
// "emis += spill * 0.11 ..." dort – wer Farbe, Stärke, Höhe oder Abschnittslänge ändert, ändert beide Stellen.
vec3 gr_spill_vergnuegen(vec2 wall, float height, float seed, float wallness) {
	vec3 spill = mix(vec3(0.95, 0.08, 0.45), vec3(0.10, 0.55, 0.95), step(0.5, gr_hash(vec2(floor(wall.x / 9.0), seed))));
	return spill * 0.11 * (1.0 - smoothstep(0.0, 7.0, height)) * wallness;
}

void gr_wall_vergnuegen(vec2 wall, float height, float seed, float k, float wallness, inout vec3 albedo, inout float roughness, inout vec3 emis) {
	roughness = mix(roughness, 0.28, 0.75 * wallness);
	// ZWILLING: gr_spill_vergnuegen direkt darüber – beide Stellen gemeinsam ändern (Straßenschein am Turmfuß, facade.gdshader)
	vec3 spill = mix(vec3(0.95, 0.08, 0.45), vec3(0.10, 0.55, 0.95), step(0.5, gr_hash(vec2(floor(wall.x / 9.0), seed))));
	emis += spill * 0.11 * (1.0 - smoothstep(0.0, 7.0, height)) * wallness;
	vec2 sc = vec2(floor(wall.x / 1.3), 0.0);
	float on = step(gr_hash(sc + vec2(seed, 31.0)), 0.34 * min(k, 1.4)) * step(0.8, height) * step(height, 3.6);
	vec2 cc = vec2((sc.x + 0.5) * 1.3, 1.5 + 1.5 * gr_hash(sc + vec2(5.0, 0.0)));
	float m = gr_rect(vec2(wall.x, height), cc, vec2(0.42, 0.55)) * on * wallness;
	vec3 pc = gr_spray_color(gr_hash(sc + vec2(9.0, 0.0)));
	float bar = step(0.5, fract(height * 3.0 + gr_hash(sc)));
	albedo = mix(albedo, pc * (0.65 + 0.3 * bar), m);
	emis += pc * 0.16 * m;
}

// 4 ARENA – grün-weiße Sockelbänder und Chevrons
void gr_wall_sport(vec2 wall, float height, float seed, float wallness, inout vec3 albedo) {
	float on = step(gr_hash(vec2(floor(wall.x / 5.0), seed + 2.0)), 0.55);
	float band = step(0.45, height) * step(height, 1.25);
	vec3 team = mix(vec3(0.08, 0.62, 0.30), vec3(0.88, 0.88, 0.86), step(0.5, fract(wall.x * 0.5)));
	albedo = mix(albedo, team * 0.8, band * on * 0.85 * wallness);
	float chev = step(1.25, height) * step(height, 1.55) * step(0.5, fract((wall.x + height) * 1.6));
	albedo = mix(albedo, vec3(0.08, 0.5, 0.25), chev * on * 0.7 * wallness);
}

// 5 ZENTRUM – übereinandergeklebte, eingerissene Plakatschichten
void gr_wall_zentrum(vec2 wall, float height, float seed, float k, float wallness, inout vec3 albedo) {
	for (int layer = 0; layer < 2; layer++) {
		float f = float(layer);
		vec2 cell = vec2(floor((wall.x + f * 0.7) / 1.5), floor((height + f * 0.9) / 2.1));
		float on = step(gr_hash(cell + vec2(seed + f * 13.0, 3.0)), 0.30 * min(k, 1.4)) * step(0.6, height) * step(height, 5.2);
		vec2 c = (cell + 0.5) * vec2(1.5, 2.1) - vec2(f * 0.7, f * 0.9);
		float m = gr_rect(vec2(wall.x, height), c, vec2(0.52, 0.8)) * on * wallness;
		float tone = gr_hash(cell + vec2(7.0, f));
		vec3 paper = mix(vec3(0.30, 0.30, 0.32), vec3(0.56, 0.54, 0.48), tone);
		paper = mix(paper, vec3(0.15, 0.38, 0.45), step(0.85, tone) * 0.6);
		m *= 1.0 - step(gr_hash(floor(vec2(wall.x, height) * 9.0)), 0.04);   // vereinzelt abgerissene Stellen
		albedo = mix(albedo, paper * (0.8 + 0.25 * gr_hash(floor(vec2(wall.x, height) * 3.0))), m);
	}
}

// 6 WOHNEN – Pastellputz, darunter eine andere Farbe, Wasserflecken unter den Fenstern
void gr_wall_wohnen(vec2 wall, float height, float seed, vec3 big, vec3 mid, float wallness, inout vec3 albedo) {
	float a = gr_hash(vec2(seed, 3.0)) * 6.2832;
	vec3 pastel = 0.5 + 0.35 * vec3(sin(a), sin(a + 2.1), sin(a + 4.2));
	albedo = mix(albedo, pastel * 0.42, 0.55 * wallness);
	albedo *= 1.0 - 0.12 * step(0.9, gr_hash(floor(wall * 38.0))) * wallness;   // Putzkörnung
	float peel = smoothstep(0.78, 0.86, mid.x) * smoothstep(0.3, 0.6, big.x);
	vec3 under = 0.5 + 0.35 * vec3(sin(a + 2.6), sin(a + 4.7), sin(a + 0.7));
	albedo = mix(albedo, under * 0.5, peel * 0.8 * wallness);
	float col_s = abs(fract(wall.x / 2.0 + 0.2) - 0.5);
	float stain = (1.0 - smoothstep(0.0, 0.14, col_s)) * smoothstep(0.0, 0.5, fract(height / 3.0)) * smoothstep(1.0, 3.0, height);
	albedo *= 1.0 - 0.28 * stain * wallness;
}

// 7 TEMPEL – Quadermauerwerk mit Mörtelfugen, Goldsplitter, Weihrauchruß
void gr_wall_tempel(vec2 wall, float height, float seed, float fine, float wallness, inout vec3 albedo, inout vec3 emis) {
	float row = floor(height / 0.45);
	float bx = wall.x / 0.95 + 0.5 * mod(row, 2.0);
	vec2 fr = vec2(fract(bx), fract(height / 0.45));
	float mortar = (1.0 - smoothstep(0.02, 0.055, min(fr.x, 1.0 - fr.x) * 0.95)) + (1.0 - smoothstep(0.02, 0.055, min(fr.y, 1.0 - fr.y) * 0.45));
	float tone = gr_hash(vec2(floor(bx), row + seed));
	albedo = mix(albedo, vec3(0.40, 0.33, 0.22) * (0.6 + 0.55 * tone), 0.7 * wallness);
	albedo *= 1.0 - 0.5 * clamp(mortar, 0.0, 1.0) * wallness * fine;
	emis += vec3(1.0, 0.78, 0.30) * 0.35 * step(0.992, gr_hash(floor(wall * 26.0))) * wallness * fine;   // vergoldete Splitter
	float soot_col = step(0.86, gr_hash(vec2(floor(wall.x * 0.9), seed + 2.0)));
	albedo *= 1.0 - 0.35 * soot_col * smoothstep(0.0, 6.0, height) * (1.0 - smoothstep(6.0, 14.0, height)) * wallness;
}

// 8 FINANZ – Smogfilm nach oben, Geschossfugen, Fensterputzer-Bögen
void gr_wall_finanz(vec2 wall, float height, float wallness, float is_glass, inout vec3 albedo, inout float glass_dirt) {
	albedo = mix(albedo, vec3(0.34, 0.36, 0.40), smoothstep(2.0, 40.0, height) * 0.30 * wallness);
	float slab = 1.0 - smoothstep(0.0, 0.05, abs(fract(height / 3.0) - 0.04) * 3.0);
	albedo *= 1.0 - 0.3 * slab * wallness;
	float arc = abs(fract(wall.x * 0.55 + sin(height * 0.9) * 0.18) - 0.5);
	float swipe = 1.0 - smoothstep(0.0, 0.08, arc);
	glass_dirt = max(glass_dirt, 0.35 * (1.0 - swipe) * is_glass * smoothstep(3.0, 20.0, height));
}

// 9 REGIERUNG – Sichtbeton: Schalungsfugen, Ankerlöcher, Absperrstreifen am Sockel
void gr_wall_regierung(vec2 wall, float height, float seed, float fine, float wallness, inout vec3 albedo) {
	vec2 fr = fract(vec2(wall.x / 1.2, height / 0.6)) - 0.5;
	albedo *= 1.0 - 0.5 * (1.0 - smoothstep(0.03, 0.05, length(fr * vec2(1.2, 0.6)))) * wallness * fine;
	vec2 pf = fract(vec2(wall.x / 2.4, height / 1.2));
	float seam = (1.0 - smoothstep(0.0, 0.03, min(pf.x, 1.0 - pf.x) * 2.4)) + (1.0 - smoothstep(0.0, 0.02, min(pf.y, 1.0 - pf.y) * 1.2));
	albedo *= 1.0 - 0.3 * clamp(seam, 0.0, 1.0) * wallness * fine;
	albedo = mix(albedo, albedo * vec3(1.1, 1.08, 1.0) + 0.02, 0.5 * wallness);
	float on = step(gr_hash(vec2(floor(wall.x / 8.0), seed + 6.0)), 0.4) * step(height, 0.75);
	albedo = mix(albedo, mix(vec3(0.05), vec3(0.75, 0.6, 0.05), step(0.5, fract((wall.x + height) * 1.3))), on * 0.85 * wallness);
}

// ===============================================================================================================
//  STIL-OPTIK AM BODEN (Fahrbahn, Gehweg, Parkplatz; rein ALU). gutter 0..1 = Nähe zum Bordstein.
// ===============================================================================================================
void gr_style_ground(int sid, vec2 p, float gutter, vec3 big, vec3 mid, float k, inout vec3 albedo, inout float roughness, inout vec3 emission) {
	float kk = clamp(k, 0.0, 1.4);
	if (sid == 1) {          // Slums: Schlamm
		float mud = smoothstep(0.66, 0.88, mid.x) * kk;
		albedo = mix(albedo, vec3(0.065, 0.048, 0.03), mud * 0.7);
		roughness = mix(roughness, 0.25, mud);
	} else if (sid == 2) {   // Industrie: irisierender Ölfilm, Warnstreifen am Rand
		float film = smoothstep(0.80, 0.9, big.x) * kk;
		vec3 irid = 0.5 + 0.5 * sin(vec3(0.0, 2.1, 4.2) + mid.x * 30.0 + p.x * 0.3);
		emission += irid * 0.10 * film;
		albedo = mix(albedo, albedo * 0.6, film * 0.4);
		float stripe = step(0.5, fract((p.x + p.y) * 0.9));
		albedo = mix(albedo, mix(vec3(0.04), vec3(0.7, 0.55, 0.04), stripe), smoothstep(0.88, 0.98, gutter) * 0.55);
	} else if (sid == 3) {   // Vergnügen: nur der glatte, nasse Hochglanz-Belag (gr_road_base), kein Streugut am Boden
		roughness = mix(roughness, 0.18, 0.35);
	} else if (sid == 4) {   // Arena: Farbreste, Reifenspuren
		float stripe = step(0.5, fract(p.x * 0.45 + p.y * 0.1)) * smoothstep(0.80, 0.88, big.x) * kk;
		albedo = mix(albedo, mix(vec3(0.45, 0.10, 0.08), vec3(0.62), step(0.5, mid.z)), stripe * 0.42);
		albedo *= 1.0 - 0.45 * smoothstep(0.88, 0.97, mid.x) * smoothstep(0.5, 0.8, big.x) * kk;
	} else if (sid == 8) {   // Finanz: gepflegt, glatt
		roughness *= 0.75;
	} else if (sid == 9) {   // Regierung: Absperrstreifen am Bordstein
		float stripe = step(0.5, fract((p.x + p.y) * 0.8));
		albedo = mix(albedo, mix(vec3(0.04), vec3(0.72, 0.58, 0.04), stripe), smoothstep(0.7, 0.95, gutter) * 0.5);
	}
}

// DACH-Stil: Planen und Wellblech (Slums), Warnfelder (Industrie), Lack (Vergnügen), Ziegel (Tempel)
void gr_style_roof(int sid, vec2 p, float k, inout vec3 albedo, inout float roughness) {
	float kk = clamp(k, 0.0, 1.4);
	if (sid == 1) {
		vec2 cell = floor(p / 3.2);
		float on = step(gr_hash(cell + 3.0), 0.4 * kk);
		vec2 c = (cell + 0.5) * 3.2 + (vec2(gr_hash(cell + 5.0), gr_hash(cell + 9.0)) - 0.5) * 0.8;
		float m = gr_rect(p, c, vec2(1.0 + gr_hash(cell + 1.0), 0.8 + 0.8 * gr_hash(cell + 2.0))) * on;
		vec3 tarp = mix(vec3(0.06, 0.24, 0.55), vec3(0.80, 0.34, 0.05), step(0.5, gr_hash(cell + 7.0)));
		vec3 metal = mix(vec3(0.2), vec3(0.34, 0.32, 0.30), 0.5 + 0.5 * sin(p.x * 18.0));
		albedo = mix(albedo, mix(tarp, metal, step(0.55, gr_hash(cell + 13.0))), m);
	} else if (sid == 2) {
		vec2 cell = floor(p / 4.0);
		float on = step(gr_hash(cell + 21.0), 0.18 * kk);
		float m = gr_rect(p, (cell + 0.5) * 4.0, vec2(1.5, 1.0)) * on;
		albedo = mix(albedo, mix(vec3(0.04), vec3(0.7, 0.55, 0.04), step(0.5, fract((p.x + p.y) * 1.2))), m * 0.8);
	} else if (sid == 3) {
		roughness = mix(roughness, 0.3, 0.5 * kk);
		albedo = mix(albedo, albedo * vec3(1.35, 0.85, 1.25), 0.35);
	} else if (sid == 7) {
		albedo = mix(albedo, vec3(0.38, 0.16, 0.10) * (0.7 + 0.4 * (0.5 + 0.5 * sin(p.y * 12.0))), 0.55);
	}
}

// ---------------------------------------------------------------------------------------------------------------
// ASPHALT (Fahrbahn, Parkplatz): Tonwolken, Staub, Ölflecken, Schlaglöcher, Risse, Müll – dann der Stil des Stadtteils.
// gutter 0..1 = Nähe zum Rinnstein (dort sammelt sich der Müll). emission: Leuchtanteile des Stils (Glitzer, Öl-Schimmer).
// Läuft VOR der Nässe, über den Markierungen.
// ---------------------------------------------------------------------------------------------------------------
void gr_asphalt(vec2 p, float gutter, inout vec3 albedo, inout float roughness, inout vec3 emission) {
	vec4 sa = gr_style_a(p);
	vec4 sb = gr_style_b(p);
	float k = gr_zone_a(p, sa);
	float sooty = clamp(sa.w - 0.9, 0.0, 1.0);   // 0 = normal, 1 = Industrieviertel
	vec3 big = gr_tex(p, 23.0);
	vec3 mid = gr_tex(p + vec2(7.7, 3.1), 6.3);
	// Tonwolken: ausgebleicht-staubig bis verölt-dunkel (Mittel ~1, damit die Gesamthelligkeit stehen bleibt)
	albedo *= mix(1.0, mix(0.62, 1.45, big.x), 0.9 * clamp(k, 0.0, 1.5));
	// Staub- und Dreckflecken: heller, rau – im Industrieviertel (Ruß) dunkler statt heller
	float dust = smoothstep(0.68, 0.95, mid.x) * clamp(0.55 * k, 0.0, 0.8);
	vec3 dust_tone = mix(vec3(1.5, 1.4, 1.3), vec3(0.45, 0.43, 0.42), sooty);
	albedo = mix(albedo, albedo * dust_tone + 0.012 * (1.0 - sooty), dust);
	roughness = mix(roughness, 0.95, dust);
	// Ölflecken: dunkel und spiegelglatt (Neon im Öl). Industrie (Ruß): größere Flecken und mehr davon.
	float oil = smoothstep(0.86 - 0.06 * sooty, 0.93, gr_tex(p + vec2(2.9, 9.1), 9.0).x) * clamp(k * (0.5 + 0.5 * sa.w), 0.0, 1.4);
	albedo *= 1.0 - 0.62 * oil;
	roughness = mix(roughness, 0.1, oil * 0.85);
	// Schlaglöcher: seltene dunkle Senken, die Wasser halten
	float hole = smoothstep(0.962, 0.985, gr_tex(p + vec2(5.3, 1.7), 29.0).x) * clamp(k * sb.w, 0.0, 1.2);
	albedo *= 1.0 - 0.72 * hole;
	roughness = mix(roughness, 0.05, hole);
	// Risse: nur in Teilen der Fahrbahn (sonst wird sie zum Trockenschlamm)
	float crack_zone = smoothstep(0.56, 0.82, gr_tex(p + vec2(1.1, 8.8), 61.0).x);
	float crack = gr_tex(p, 11.0).y * crack_zone * clamp(k * sb.w, 0.0, 1.4);
	albedo *= 1.0 - 0.88 * clamp(crack, 0.0, 1.0);
	// Müll: Papier, Dosen, Plastik – dichter im Rinnstein und in schmutzigen Zonen
	float litter_zone = smoothstep(0.30, 0.85, big.x * 0.8 + gutter * 0.55);
	float litter = smoothstep(0.3, 0.9, gr_tex(p, 13.0).z) * litter_zone * clamp(k * sb.y, 0.0, 1.3);
	float hue = gr_tex(p, 41.0).x;
	vec3 junk = mix(vec3(0.34, 0.31, 0.25), vec3(0.22, 0.17, 0.12), step(0.6, hue));   // Papier und Pappe, keine bunten Punkte
	albedo = mix(albedo, junk, clamp(litter * 0.85, 0.0, 0.85));
	// EIGENE OPTIK des Stadtteils (Schlamm, Ölfilm, Belag, Absperrstreifen …)
	gr_style_ground(gr_style_id(p), p, gutter, big, mid, k, albedo, roughness, emission);
}

// ---------------------------------------------------------------------------------------------------------------
// GEHWEG / PFLASTER: Platten verschieden verwittert, Flecken, Fett, Risse, kaputte Platten, Unkraut/Moos in den Fugen, Müll,
// dann der Stil des Stadtteils. slab = Plattennummer, grout 0/1 = auf der Fuge, edge = Abstand zum Bordstein in Metern.
// ---------------------------------------------------------------------------------------------------------------
void gr_pavement(vec2 p, vec2 slab, float grout, float edge, inout vec3 albedo, inout float roughness, inout vec3 emission) {
	vec4 sa = gr_style_a(p);
	vec4 sb = gr_style_b(p);
	float k = gr_zone_a(p, sa);
	float sooty = clamp(sa.w - 0.9, 0.0, 1.0);
	float h = gr_hash(slab + vec2(3.3, 9.9));
	float h2 = gr_hash(slab + vec2(17.1, 2.2));
	vec3 big = gr_tex(p, 19.0);
	vec3 mid = gr_tex(p + vec2(4.1, 6.6), 4.7);
	// jede Platte anders verwittert, dazu Flecken über mehrere Platten
	albedo *= mix(1.0, mix(0.55, 1.3, h), 0.75 * clamp(k, 0.0, 1.4));
	albedo *= mix(1.0, mix(0.5, 1.22, big.x), 0.9 * clamp(k, 0.0, 1.4));
	// Wasser-/Fettflecken: dunkler, bräunlich, glatter (Ruß-Viertel: schwarz)
	float stain = smoothstep(0.76, 0.92, mid.x) * clamp(k, 0.0, 1.2);
	albedo = mix(albedo, albedo * mix(vec3(0.52, 0.47, 0.42), vec3(0.3, 0.3, 0.3), sooty), stain * 0.85);
	roughness = mix(roughness, 0.4, stain * 0.5);
	// Risse (jede dritte Platte, im Stück des Musters)
	float crack = gr_tex(p, 6.0).y * step(0.62, h2) * clamp(k * sb.w, 0.0, 1.4);
	albedo *= 1.0 - 0.85 * clamp(crack, 0.0, 1.0);
	// kaputte Platte: aufgerissen, Erde und Schutt darunter
	float broken = step(0.972 - 0.02 * clamp(sb.w - 1.0, 0.0, 1.0), h) * clamp(k, 0.0, 1.0) * (1.0 - grout);
	vec3 rubble = vec3(0.075, 0.062, 0.05) * (0.7 + 1.1 * gr_tex(p, 2.3).x);
	albedo = mix(albedo, rubble, broken);
	roughness = mix(roughness, 0.97, broken);
	// Unkraut und Moos in den Fugen (Tempel, Park: üppig)
	float weeds = grout * smoothstep(0.45, 0.8, big.x * 0.6 + mid.x * 0.4) * clamp(k * sa.z, 0.0, 1.3);
	albedo = mix(albedo, vec3(0.055, 0.12, 0.035) * (0.6 + mid.z + 0.6 * h2), weeds * 0.85);
	// Straßendreck an der Bordsteinkante
	float curb_dirt = (1.0 - smoothstep(0.4, 1.9, edge)) * clamp(0.6 * k, 0.0, 0.8);
	albedo *= 1.0 - 0.45 * curb_dirt;
	// Müll
	float litter = smoothstep(0.3, 0.9, gr_tex(p + vec2(3.7, 1.9), 13.0).z) * smoothstep(0.28, 0.8, big.x + curb_dirt * 0.4) * clamp(k * sb.y, 0.0, 1.3);
	float hue = gr_tex(p + vec2(3.7, 1.9), 37.0).x;
	vec3 junk = mix(vec3(0.36, 0.33, 0.27), vec3(0.24, 0.19, 0.13), step(0.6, hue));
	albedo = mix(albedo, junk, clamp(litter * 0.85, 0.0, 0.85));
	// EIGENE OPTIK des Stadtteils: gemeinsame Bodenmuster (Schlamm, Ölfilm, Belag, Absperrstreifen) plus
	// Gehweg-Eigenes: Slums Erde über den Platten, Industrie gelbe Sicherheitslinie, Finanz Messingfugen und Politur
	int sid = gr_style_id(p);
	float gutter = 1.0 - smoothstep(0.4, 1.9, edge);
	gr_style_ground(sid, p, gutter, big, mid, k, albedo, roughness, emission);
	float kk = clamp(k, 0.0, 1.4);
	if (sid == 1) {
		float soil = smoothstep(0.62, 0.84, big.x) * kk;
		albedo = mix(albedo, vec3(0.12, 0.09, 0.06) * (0.7 + 0.6 * mid.x), soil * 0.8);
		roughness = mix(roughness, 0.95, soil);
	} else if (sid == 2) {
		float yline = (1.0 - smoothstep(0.04, 0.09, abs(edge - 0.75))) * step(0.35, gr_hash(floor(p / 6.0)));
		albedo = mix(albedo, vec3(0.56, 0.44, 0.04), yline * 0.8);
	} else if (sid == 8) {
		albedo = mix(albedo, vec3(0.30, 0.22, 0.10), grout * 0.6);
		roughness *= 0.8;
	}
}

// ---------------------------------------------------------------------------------------------------------------
// DACH / BELAG: Tonwolken, Rostfahnen, Ruß, Moos, Risse, dann der Stil des Stadtteils (Planen, Warnfelder, Ziegel …).
// ---------------------------------------------------------------------------------------------------------------
void gr_roof(vec2 p, inout vec3 albedo, inout float roughness) {
	vec4 sa = gr_style_a(p);
	vec4 sb = gr_style_b(p);
	float k = gr_zone_a(p, sa);
	vec3 big = gr_tex(p, 17.0);
	vec3 mid = gr_tex(p + vec2(6.1, 2.3), 4.3);
	albedo *= mix(1.0, mix(0.58, 1.5, big.x), 0.9 * clamp(k, 0.0, 1.4));
	// Ruß (Industrie): das ganze Dach dunkel verschmiert
	albedo *= 1.0 - 0.35 * clamp(sa.w - 0.9, 0.0, 1.0) * smoothstep(0.2, 0.8, big.x) * clamp(sw2_decay, 0.0, 1.5);
	// Rostfahnen und Wasserlachen-Ränder
	float rust = smoothstep(0.80 - 0.06 * clamp(sa.y - 1.0, 0.0, 1.0), 0.93, mid.x) * clamp(k * sa.y, 0.0, 1.3);
	albedo = mix(albedo, vec3(0.33, 0.16, 0.08) * (0.7 + 0.8 * big.z), rust * 0.7);
	// Moos und Algen in den feuchten Ecken
	float moss = smoothstep(0.86 - 0.12 * clamp(sa.z - 1.0, 0.0, 1.0), 0.96, big.x * 0.5 + mid.x * 0.5 + 0.05) * clamp(k * sa.z, 0.0, 1.3);
	albedo = mix(albedo, vec3(0.06, 0.12, 0.05), moss * 0.55);
	// Risse
	float crack = gr_tex(p, 9.0).y * smoothstep(0.58, 0.84, big.x) * clamp(k * sb.w, 0.0, 1.4);
	albedo *= 1.0 - 0.8 * clamp(crack, 0.0, 1.0);
	roughness = mix(roughness, 0.95, clamp(rust + moss, 0.0, 1.0));
	gr_style_roof(gr_style_id(p), p, k, albedo, roughness);
}

// GRAFFITI: unten an der Wand (0,35 .. 3,6 m), je 5,5-m-Abschnitt wird gewürfelt, ob eine Fläche besprüht ist
// (Häufigkeit nach Stadtteil: Slums und Vergnügungsviertel voll, Regierungsviertel fast nichts – sbx = Kanal B.x).
// Zwei Stile: ausgefülltes "Throw-up" (Fleck mit dunklem Rand) oder Strichgekritzel (das Rissnetz, ausgeschnitten).
// Alles ohne Verzweigung auf Bildpunktwerten (siehe Regeln oben): die Abtastungen stehen immer da, gewürfelt wird mit step().
// Liefert rgb = Sprühfarbe, a = Deckung. (Aus gr_facade herausgelöst, 2026-11-30 – Tunnel und Keller nutzen es mit.)
vec4 gr_graffiti(vec2 wall, float height, float side_seed, float k, float sbx, float wallness) {
	float seg = floor(wall.x / 5.5);
	float cell_seed = gr_hash(vec2(seg, side_seed));
	float want = step(cell_seed, 0.26 * min(k, 1.5) * sbx) * step(0.3, height) * step(height, 3.6);
	vec2 tag_uv = wall + vec2(seg * 5.3, side_seed);
	float blob_v = gr_tex(tag_uv, 2.4).x;
	float scribble = gr_tex(wall + vec2(seg * 3.7, side_seed), 3.0).y;
	vec2 c = vec2((seg + 0.5 + (gr_hash(vec2(seg, side_seed + 3.0)) - 0.5) * 0.35) * 5.5, -(1.2 + 1.2 * gr_hash(vec2(seg, side_seed + 7.0))));
	vec2 half_size = vec2(1.0 + 1.0 * gr_hash(vec2(seg, side_seed + 11.0)), 0.55 + 0.45 * gr_hash(vec2(seg, side_seed + 13.0)));
	vec2 d = (wall - c) / half_size;
	float inside = 1.0 - smoothstep(0.75, 1.0, length(d));
	vec3 col = gr_spray_color(gr_hash(vec2(seg, side_seed + 19.0)));
	float style = step(0.5, gr_hash(vec2(seg, side_seed + 23.0)));
	float blob = smoothstep(0.35, 0.5, blob_v);
	float paint = mix(blob, clamp(scribble * 1.6, 0.0, 1.0), style) * inside;
	// dunkler Rand um die gefüllte Fläche: schmaler Streifen knapp unter der Schwelle des Flecks
	float rim = (1.0 - style) * smoothstep(0.22, 0.34, blob_v) * (1.0 - blob) * inside;
	// Läufer: Farbtropfen unter der Fläche
	float col_id = floor(wall.x * 9.0);
	float drip_len = 0.12 + 0.55 * gr_hash(vec2(col_id, seg + side_seed));
	float drip_col = step(0.30, fract(wall.x * 9.0)) * step(fract(wall.x * 9.0), 0.62) * step(0.55, gr_hash(vec2(col_id + 5.0, seg)));
	float below = height - (-c.y - half_size.y * 0.45);
	float drip = drip_col * step(below, 0.0) * step(-drip_len, below) * (1.0 - smoothstep(0.75, 1.0, abs(d.x))) * step(0.1, paint + inside * 0.4);
	float cover = clamp(paint + drip * 0.9, 0.0, 1.0);
	return vec4(mix(col, vec3(0.02), rim * 0.9), max(cover, rim * 0.9) * wallness * want);
}

// ---------------------------------------------------------------------------------------------------------------
// FASSADE. wall = Meter entlang der Wand (x) und NACH UNTEN (y), world_xz = Weltposition für den Stadtteil, fine = 1 nah,
// 0 fern (für Nieten und Ankerlöcher). Liefert in albedo/roughness den verwitterten Zustand samt Stil des Stadtteils, in
// tag (rgb = Sprühfarbe, a = Deckung) das Graffiti, das der Aufrufer selbst mischt, in glass_dirt (0..1) die Trübung des
// Glases und in emis Leuchtanteile des Stils (Neon-Schein, Goldsplitter, Plakate), die der Aufrufer zur Emission addiert.
// ---------------------------------------------------------------------------------------------------------------
void gr_facade(vec2 wall, vec2 world_xz, float side_seed, float extra, float is_glass, float fine,
		inout vec3 albedo, inout float roughness, out vec4 tag, out float glass_dirt, out vec3 emis) {
	vec4 sa = gr_style_a(world_xz);
	vec4 sb = gr_style_b(world_xz);
	int sid = gr_style_id(world_xz);
	float height = -wall.y;
	float k = clamp(gr_zone_a(world_xz, sa) + extra, 0.0, 1.8);
	vec3 big = gr_tex(wall, 17.0);
	vec3 mid = gr_tex(wall + vec2(5.0, 9.0), 4.1);
	float wallness = 1.0 - is_glass;
	emis = vec3(0.0);

	// MATERIAL des Stadtteils (Pastellputz, Quadermauerwerk, Sichtbeton): kommt VOR dem Verfall, der Dreck liegt darüber.
	// Die Auflagen (Planen, Plakate, Streifen, Smog) kommen weiter unten danach.
	if (sid == 6) {
		gr_wall_wohnen(wall, height, side_seed, big, mid, wallness, albedo);
	} else if (sid == 7) {
		gr_wall_tempel(wall, height, side_seed, fine, wallness, albedo, emis);
	} else if (sid == 9) {
		gr_wall_regierung(wall, height, side_seed, fine, wallness, albedo);
	}

	// Tonwolken: die Wand ist nie einfarbig
	albedo *= mix(1.0, mix(0.58, 1.38, big.x), 0.9 * min(k, 1.4) * wallness);

	// Spritzwasser und Straßenruß am Sockel: dunkles, unregelmäßig hohes Band – im Industrieviertel (Ruß) bis ~9 m hoch
	float soot_top = (3.2 + 3.0 * big.x + 2.0 * mid.x) * mix(0.8, 1.7, clamp(sa.w * 0.5, 0.0, 1.0));
	float soot = (1.0 - smoothstep(0.4, soot_top, height)) * min(k * (0.6 + 0.4 * sa.w), 1.5) * wallness;
	albedo = mix(albedo, albedo * vec3(0.42, 0.38, 0.34), clamp(soot, 0.0, 1.0) * 0.8);

	// Wasserfahnen: lange, schmale Läufe von oben nach unten, so hoch wie die Wand
	vec2 streak_uv = vec2(wall.x / 2.4, wall.y / 38.0);
	float run = smoothstep(0.70, 0.92, texture(sw2_grunge, streak_uv + vec2(0.13, 0.0)).r) * smoothstep(1.2, 8.0, height);
	albedo *= 1.0 - 0.55 * run * min(k, 1.3) * wallness;
	// Rostfahnen: seltener, orange-braun; im Slum und Industrieviertel häufiger und breiter
	float rust_edge = 0.78 - 0.08 * clamp(sa.y - 1.0, 0.0, 1.0);
	float rusty = smoothstep(rust_edge, 0.94, texture(sw2_grunge, vec2(wall.x / 3.1, wall.y / 21.0) + vec2(0.61, 0.37)).r) * smoothstep(1.0, 6.0, height);
	albedo = mix(albedo, vec3(0.26, 0.13, 0.07) * (0.8 + 0.6 * mid.z), clamp(rusty * min(k, 1.3) * sa.y * 0.7, 0.0, 1.0) * 0.7 * wallness);

	// Algen und Moos: grün am Sockel und in feuchten Streifen (Tempelviertel, Park, Slums)
	float algae = smoothstep(0.35, 0.8, big.x * 0.6 + mid.x * 0.4) * (1.0 - smoothstep(0.5, 7.0, height)) * clamp(min(k, 1.3) * sa.z, 0.0, 1.4) * wallness;
	albedo = mix(albedo, vec3(0.05, 0.13, 0.05) * (0.7 + 0.7 * mid.z), clamp(algae, 0.0, 1.0) * 0.7);

	// abgeplatzter Putz: heller, rauer Beton darunter
	float peel = smoothstep(0.80, 0.88, mid.x) * smoothstep(0.32, 0.62, big.x) * min(k, 1.3) * wallness;
	albedo = mix(albedo, vec3(0.25, 0.235, 0.21) * (0.75 + 0.5 * gr_tex(wall, 1.7).x), clamp(peel, 0.0, 1.0) * 0.85);
	roughness = mix(roughness, 1.0, clamp(peel, 0.0, 1.0));

	// Risse in Teilen der Wand
	float crack = gr_tex(wall, 7.5).y * smoothstep(0.52, 0.8, big.x) * min(k * sb.w, 1.4) * wallness;
	albedo *= 1.0 - 0.88 * clamp(crack, 0.0, 1.0);

	// Schmutz auf dem Glas: matte Schlieren, es spiegelt weniger und ist trüber
	glass_dirt = smoothstep(0.25, 0.85, gr_tex(wall, 3.3).x * 0.65 + big.x * 0.35) * min(k, 1.4) * is_glass;

	// EIGENE OPTIK des Stadtteils (nach dem gemeinsamen Verfall: sie legt ihre Muster darüber)
	if (sid == 1) {
		gr_wall_slums(wall, height, side_seed, k, wallness, albedo, roughness);
	} else if (sid == 2) {
		gr_wall_industrie(wall, height, side_seed, fine, wallness, albedo);
	} else if (sid == 3) {
		gr_wall_vergnuegen(wall, height, side_seed, k, wallness, albedo, roughness, emis);
	} else if (sid == 4) {
		gr_wall_sport(wall, height, side_seed, wallness, albedo);
	} else if (sid == 5) {
		gr_wall_zentrum(wall, height, side_seed, k, wallness, albedo);
	} else if (sid == 8) {
		gr_wall_finanz(wall, height, wallness, is_glass, albedo, glass_dirt);
	}
	roughness = mix(roughness, 0.62, glass_dirt);

	tag = gr_graffiti(wall, height, side_seed, k, sb.x, wallness);
}

// ===============================================================================================================
//  UNTERGRUND, BRÜCKEN, ETAGEN (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus")
//  Diese Shader verzweigen stark auf Bildpunktwerten (Raum/Schnitt, Vertexfarben-Arten, Flächenrichtung). Darum rechnen
//  die Funktionen hier NICHT direkt auf albedo, sondern bauen eine UMFORMUNG auf, die oben im fragment() EINMAL und
//  unverzweigt entsteht (alle Abtastungen dort) und in den Zweigen rein rechnerisch angewendet wird:
//      albedo' = albedo * gm + gc          rough' = rough * gr.x + gr.y
//  Jeder Schritt ist entweder ein Abdunkeln (gt_mul) oder ein Hinmischen zu einer Farbe (gt_mix) – beides lässt sich so
//  hintereinanderschalten. Anfang: gm = vec3(1), gc = vec3(0), gr = vec2(1, 0). Anwenden: gt_apply / gt_apply_r mit
//  einem Gewicht w (0 = Leuchtteil/Schnitt bleibt sauber).
//  k = gr_zone (Stadtteil × sw2_decay) × Stärke des Aufrufers (Config.*_GRIME über einen Uniform grime_amount).
//  STIL je Stadtteil (Nutzer 2026-11-30: „je nach District soll es anders sein“): style_w (0..1) = wie stark der eigene Look
//  des Viertels durchschlägt (gr_ug_style_wall/gr_ug_style_floor, siehe dort); ge = Leuchtanteile des Stils (Emission).
// ===============================================================================================================

void gt_mul(inout vec3 gm, inout vec3 gc, vec3 m) {
	gm *= m;
	gc *= m;
}
void gt_mix(inout vec3 gm, inout vec3 gc, vec3 col, float a) {
	gm *= 1.0 - a;
	gc = gc * (1.0 - a) + col * a;
}
void gt_rough(inout vec2 gr, float target, float a) {
	gr = vec2(gr.x * (1.0 - a), gr.y * (1.0 - a) + target * a);
}
vec3 gt_apply(vec3 albedo, vec3 gm, vec3 gc, float w) {
	return mix(albedo, albedo * gm + gc, w);
}
float gt_apply_r(float rough, vec2 gr, float w) {
	return mix(rough, rough * gr.x + gr.y, w);
}

// STADTTEIL-STIL UNTER TAGE / AUF BRÜCKEN / IN ETAGEN (Nutzer 2026-11-30: „je nach District soll es anders sein“).
// Die Stil-Funktionen der Fassaden und Böden (gr_wall_*, gr_style_ground) sind AFFIN in albedo und roughness: Jeder Schritt ist
// ein Hinmischen (mix) oder Vervielfachen. Darum ergibt sich ihre Umformung aus zwei Durchläufen: f(0) = C, f(1) - f(0) = M.
// gt_compose hängt sie mit Gewicht w an die laufende Umformung (f_w(a) = mix(a, f(a), w)). Wer eine Stil-Funktion ändert:
// NIE albedo nichtlinear verwenden (max, Helligkeit als Schwelle, pow) – dann stimmt diese Zerlegung nicht mehr.
// Gelb-schwarze Warnstreifen gibt es unter Tage NICHT (Nutzer 2026-10-25) – Industrie und Regierung haben hier eigene Fassungen.
void gt_compose(inout vec3 gm, inout vec3 gc, inout vec2 gr, vec3 a0, vec3 a1, float r0, float r1, float w) {
	vec3 m = mix(vec3(1.0), a1 - a0, w);
	vec3 c = a0 * w;
	gm *= m;
	gc = gc * m + c;
	float rm = mix(1.0, r1 - r0, w);
	gr = vec2(gr.x * rm, gr.y * rm + r0 * w);
}

// 2 INDUSTRIE unter Tage: Blechpaneele mit Fugen und Nieten, Abluftruß unter der Decke, schwefelgelb-grüne Chemiefahnen
void gr_ug_wall_industrie(vec2 wall, float height, float room_h, float seed, inout vec3 albedo) {
	vec2 fr = fract(vec2(wall.x / 1.5, height / 3.0));
	float dx = min(fr.x, 1.0 - fr.x) * 1.5;
	float dy = min(fr.y, 1.0 - fr.y) * 3.0;
	float seam = (1.0 - smoothstep(0.02, 0.05, dx)) + (1.0 - smoothstep(0.015, 0.04, dy));
	albedo = mix(albedo, vec3(0.20, 0.21, 0.22), 0.55);   // Blech statt Beton
	albedo *= 1.0 - 0.45 * clamp(seam, 0.0, 1.0);
	float rv = length(vec2(dx - 0.12, (fract(height * 4.0) - 0.5) * 0.25));
	albedo += vec3(0.05) * (1.0 - smoothstep(0.025, 0.045, rv));
	albedo *= 1.0 - 0.35 * smoothstep(room_h * 0.55, room_h, height);
	float col_h = gr_hash(vec2(floor(wall.x * 1.1), seed + 9.0));
	float run = step(0.78, col_h) * smoothstep(0.3, room_h, height) * (0.6 + 0.4 * gr_hash(vec2(floor(height * 1.4), floor(wall.x * 1.1))));
	albedo = mix(albedo, vec3(0.30, 0.34, 0.07), run * 0.5);
}

// 9 REGIERUNG unter Tage: Sichtbeton mit Schalungsfugen und Ankerlöchern, hell und kühl – ohne Absperrstreifen
void gr_ug_wall_regierung(vec2 wall, float height, inout vec3 albedo) {
	albedo = mix(albedo, vec3(0.46, 0.47, 0.48), 0.5);
	vec2 fr = fract(vec2(wall.x / 1.2, height / 0.6)) - 0.5;
	albedo *= 1.0 - 0.5 * (1.0 - smoothstep(0.03, 0.05, length(fr * vec2(1.2, 0.6))));
	vec2 pf = fract(vec2(wall.x / 2.4, height / 1.2));
	float seam = (1.0 - smoothstep(0.0, 0.03, min(pf.x, 1.0 - pf.x) * 2.4)) + (1.0 - smoothstep(0.0, 0.02, min(pf.y, 1.0 - pf.y) * 1.2));
	albedo *= 1.0 - 0.3 * clamp(seam, 0.0, 1.0);
}

// Wand-Stil in zwei Phasen wie gr_facade: phase 0 = MATERIAL (Wohnen-Putz, Tempel-Quader, Regierungs-Sichtbeton, Industrie-
// Blech) vor dem Verfall, phase 1 = AUFLAGEN (Slum-Flickwerk, Plakate, Fan-Bänder, Plakatschichten, Smogfilm) danach.
// wall = (Meter entlang, −Höhe) wie bei der Fassade, height = Höhe über dem Fußboden. ge sammelt Leuchtanteile (Plakate,
// Neon-Schein, Goldsplitter), schon mit w gewichtet.
void gr_ug_style_wall(int sid, int phase, vec2 wall, float height, float room_h, float seed, float k, vec3 big, vec3 mid,
		float w, inout vec3 gm, inout vec3 gc, inout vec2 gr, inout vec3 ge) {
	if (w <= 0.0) {
		return;
	}
	vec3 a0 = vec3(0.0);
	vec3 a1 = vec3(1.0);
	float r0 = 0.0;
	float r1 = 1.0;
	vec3 e = vec3(0.0);
	vec3 e_dummy = vec3(0.0);
	float g_dummy = 0.0;
	float kk = clamp(k, 0.0, 1.8);
	bool any = true;
	if (phase == 0) {
		if (sid == 2) {
			gr_ug_wall_industrie(wall, height, room_h, seed, a0);
			gr_ug_wall_industrie(wall, height, room_h, seed, a1);
		} else if (sid == 6) {
			gr_wall_wohnen(wall, height, seed, big, mid, 1.0, a0);
			gr_wall_wohnen(wall, height, seed, big, mid, 1.0, a1);
		} else if (sid == 7) {
			gr_wall_tempel(wall, height, seed, 1.0, 1.0, a0, e);
			gr_wall_tempel(wall, height, seed, 1.0, 1.0, a1, e_dummy);
		} else if (sid == 9) {
			gr_ug_wall_regierung(wall, height, a0);
			gr_ug_wall_regierung(wall, height, a1);
		} else {
			any = false;
		}
	} else {
		if (sid == 1) {
			gr_wall_slums(wall, height, seed, max(kk, 0.6) * 1.3, 1.0, a0, r0);
			gr_wall_slums(wall, height, seed, max(kk, 0.6) * 1.3, 1.0, a1, r1);
		} else if (sid == 3) {
			gr_wall_vergnuegen(wall, height, seed, max(kk, 0.6) * 1.2, 1.0, a0, r0, e);
			gr_wall_vergnuegen(wall, height, seed, max(kk, 0.6) * 1.2, 1.0, a1, r1, e_dummy);
		} else if (sid == 4) {
			gr_wall_sport(wall, height, seed, 1.0, a0);
			gr_wall_sport(wall, height, seed, 1.0, a1);
		} else if (sid == 5) {
			gr_wall_zentrum(wall, height, seed, max(kk, 0.6) * 1.2, 1.0, a0);
			gr_wall_zentrum(wall, height, seed, max(kk, 0.6) * 1.2, 1.0, a1);
		} else if (sid == 8) {
			gr_wall_finanz(wall, height * 6.0, 1.0, 0.0, a0, g_dummy);   // Smogfilm über die niedrige Raumhöhe gestreckt
			gr_wall_finanz(wall, height * 6.0, 1.0, 0.0, a1, g_dummy);
		} else {
			any = false;
		}
	}
	if (any) {
		gt_compose(gm, gc, gr, a0, a1, r0, r1, w);
		ge += e * w;
	}
}

// Boden-Stil: die Straßenstile ohne Bordstein-Streifen (gutter 0) – Slum-Schlamm, Industrie-Ölfilm (irisierend, Emission),
// Vergnügen-Hochglanz, Arena-Farbreste, Finanz-Politur – dazu unter Tage: Tempel Moos in den Fugen, Wohnen Wasserränder,
// Regierung sauberer, heller Belag.
void gr_ug_style_floor(int sid, vec2 p, float grout, float k, vec3 big, vec3 mid, float w,
		inout vec3 gm, inout vec3 gc, inout vec2 gr, inout vec3 ge) {
	if (w <= 0.0) {
		return;
	}
	vec3 a0 = vec3(0.0);
	vec3 a1 = vec3(1.0);
	float r0 = 0.0;
	float r1 = 1.0;
	vec3 e = vec3(0.0);
	vec3 e_dummy = vec3(0.0);
	float kk = max(k, 0.5);
	gr_style_ground(sid, p, 0.0, big, mid, kk, a0, r0, e);
	gr_style_ground(sid, p, 0.0, big, mid, kk, a1, r1, e_dummy);
	gt_compose(gm, gc, gr, a0, a1, r0, r1, w);
	ge += e * w;
	float kc = clamp(kk, 0.0, 1.4) * w;
	if (sid == 7) {
		float moss = smoothstep(0.4, 0.75, big.x * 0.6 + mid.x * 0.4) * kc * max(grout, 0.35 * smoothstep(0.7, 0.9, mid.x));
		gt_mix(gm, gc, vec3(0.05, 0.12, 0.045) * (0.7 + 0.6 * mid.z), clamp(moss, 0.0, 0.85));
	} else if (sid == 6) {
		float ring = smoothstep(0.02, 0.0, abs(mid.x - 0.8)) * smoothstep(0.4, 0.7, big.x) * kc;
		gt_mul(gm, gc, vec3(1.0 - 0.4 * ring));
	} else if (sid == 9) {
		gt_mix(gm, gc, vec3(0.42, 0.43, 0.44), 0.25 * w);
	}
}

// WAND UNTER TAGE (Tunnel, Keller). wall.x = Meter entlang der Wand, wall.y = Höhe über dem Fußboden, room_h = Raumhöhe
// (bis zur Decke), side_seed je Wand, wet = Feuchte (Tunnel 1, Keller 0,7), rust_y = Höhe einer Pritsche/Leuchte, unter
// der Rost herabläuft (0 = keine), k = Verfall hier.
// Sickerfahnen von der Decke, helle Kalkausblühung an ihrem Kopf, feuchtes Fußband, Rostläufer, Risse, Ruß oben,
// Tonwolken, Graffiti (Tunnel sind beliebte Wände). Alles Fläche, keine Punkte.
void gr_ug_wall(vec2 wall, float room_h, float side_seed, vec2 world_xz, float k, float wet, float rust_y, float style_w,
		inout vec3 gm, inout vec3 gc, inout vec2 gr, inout vec3 ge) {
	vec4 sb = gr_style_b(world_xz);
	int sid = gr_style_id(world_xz);
	float kk = clamp(k, 0.0, 1.6);
	float v = wall.y;
	vec2 w2 = vec2(wall.x, -v);
	vec3 big = gr_tex(w2 + vec2(side_seed * 3.1, 0.0), 13.0);
	vec3 mid = gr_tex(w2 + vec2(5.0, 9.0 + side_seed), 3.7);
	// STADTTEIL: Material zuerst (der Dreck liegt darüber)
	gr_ug_style_wall(sid, 0, w2, v, room_h, side_seed, k, big, mid, style_w, gm, gc, gr, ge);
	// Tonwolken: nie eine gleichmäßige Fläche
	gt_mul(gm, gc, vec3(mix(1.0, mix(0.55, 1.25, big.x), 0.85 * min(kk, 1.3))));
	// Sickerfahnen: schmale dunkle Läufe von der Decke, nach unten auslaufend (Länge je Fahne über die Textur)
	float seep_src = texture(sw2_grunge, vec2(wall.x / 1.9 + side_seed * 0.17, 0.31)).r;
	float seep_len = room_h * (0.25 + 0.7 * texture(sw2_grunge, vec2(wall.x / 0.8 + side_seed * 0.11, 0.77)).r);
	float seep = smoothstep(0.62, 0.86, seep_src) * smoothstep(room_h - seep_len, room_h - seep_len * 0.4, v)
		* (0.75 + 0.25 * mid.x);
	gt_mul(gm, gc, vec3(1.0 - 0.6 * clamp(seep * kk * wet, 0.0, 1.0)));
	gt_rough(gr, 0.35, clamp(seep * wet, 0.0, 1.0) * 0.6);   // nass glänzend
	// Kalkausblühung: neutral hellgrau (nie warm – die LUT macht daraus Sand), krustig am Kopf der Fahnen
	float efflo = smoothstep(0.7, 0.9, seep_src) * smoothstep(room_h - 0.9, room_h - 0.15, v) * smoothstep(0.45, 0.8, mid.x);
	gt_mix(gm, gc, vec3(0.50, 0.51, 0.50), clamp(efflo * kk * wet, 0.0, 1.0) * 0.55);
	gt_rough(gr, 1.0, clamp(efflo, 0.0, 1.0));
	// Feuchtes Fußband: unregelmäßig hoch (0,2 .. 1 m), dunkel und leicht glänzend
	float foot_h = 0.2 + 0.55 * big.y + 0.35 * big.x * wet;
	float foot = (1.0 - smoothstep(foot_h * 0.6, foot_h, v)) * clamp(kk, 0.0, 1.2);
	gt_mul(gm, gc, vec3(1.0 - 0.5 * foot));
	gt_rough(gr, 0.45, foot * wet * 0.7);
	// Rostläufer unter Kabelpritsche / Leuchten
	float run_x = texture(sw2_grunge, vec2(wall.x / 1.3 + side_seed * 0.23, 0.55)).r;
	float run_len = 0.25 + 1.1 * mid.z + 0.6 * run_x;
	float rust = smoothstep(0.7, 0.9, run_x) * step(0.01, rust_y) * step(v, rust_y)
		* (1.0 - smoothstep(0.0, run_len, rust_y - v));
	gt_mix(gm, gc, vec3(0.24, 0.12, 0.065) * (0.8 + 0.5 * big.x), clamp(rust * kk, 0.0, 1.0) * 0.75);
	// Risse in Teilen der Wand
	float crack = gr_tex(w2, 6.5).y * smoothstep(0.5, 0.78, big.x) * min(kk * sb.w, 1.4);
	gt_mul(gm, gc, vec3(1.0 - 0.85 * clamp(crack, 0.0, 1.0)));
	// Ruß unter der Decke: dunkler Schleier im oberen Viertel
	float soot = smoothstep(room_h * 0.7, room_h, v) * smoothstep(0.3, 0.8, big.x) * clamp(kk * 0.8, 0.0, 1.0);
	gt_mul(gm, gc, vec3(1.0 - 0.4 * soot));
	// Graffiti (Tunnel sind beliebte Wände: Würfel großzügiger)
	// STADTTEIL: Auflagen (Flickwerk, Plakate, Fan-Bänder, Smog) über dem Verfall, Graffiti zuoberst
	gr_ug_style_wall(sid, 1, w2, v, room_h, side_seed, k, big, mid, style_w, gm, gc, gr, ge);
	vec4 tag = gr_graffiti(w2, v, side_seed, kk * 1.4, sb.x, 1.0);
	gt_mix(gm, gc, tag.rgb * 0.8, tag.a * 0.9);
}

// BODEN UNTER TAGE / AUF BRÜCKEN / IN ETAGEN. p = Weltposition (x, z), slab = Plattennummer (2D), grout 0/1 = auf der Fuge,
// edge = Abstand zur Wand bzw. zum Bord (m), puddles = Pfützen-Anteil (Tunnel 1, Brücke 0,6, Etage 0, Keller 0,6),
// broken_k = Anteil abgeplatzter Platten (1 = normal), k = Verfall hier.
// Tonwolken, Flecken, Risse, abgeplatzte Platten, Dreck in den Fugen, Dreckkante + Papiermüll an der Wand, Pfützen.
void gr_ug_floor(vec2 p, vec2 slab, float grout, float edge, float k, float puddles, float broken_k, float style_w,
		inout vec3 gm, inout vec3 gc, inout vec2 gr, inout vec3 ge) {
	vec4 sb = gr_style_b(p);
	float kk = clamp(k, 0.0, 1.6);
	float h = gr_hash(slab + vec2(3.3, 9.9));
	float h2 = gr_hash(slab + vec2(17.1, 2.2));
	vec3 big = gr_tex(p + vec2(2.7, 5.1), 11.0);
	vec3 mid = gr_tex(p + vec2(4.1, 6.6), 3.3);
	// jede Platte anders abgenutzt, dazu Wolken über mehrere Platten
	gt_mul(gm, gc, vec3(mix(1.0, mix(0.62, 1.2, h), 0.7 * min(kk, 1.3))));
	gt_mul(gm, gc, vec3(mix(1.0, mix(0.5, 1.2, big.x), 0.85 * min(kk, 1.3))));
	// Wasser-/Ölflecken: dunkel, grau, glatter
	float stain = smoothstep(0.74, 0.92, mid.x) * clamp(kk, 0.0, 1.2);
	gt_mul(gm, gc, mix(vec3(1.0), vec3(0.5, 0.48, 0.46), stain * 0.85));
	gt_rough(gr, 0.3, stain * 0.5);
	// Risse: jede zweite bis dritte Platte und nur in Teilen der Fläche (überall wirkte der Boden wie Trockenschlamm – Bild
	// 2026-11-30), mittlerer Kontrast
	float crack = gr_tex(p, 5.0).y * step(0.55, h2) * smoothstep(0.55, 0.8, big.x) * clamp(kk * sb.w, 0.0, 1.4);
	gt_mul(gm, gc, vec3(1.0 - 0.6 * clamp(crack, 0.0, 1.0)));
	// abgeplatzte Platte: Schutt und Beton darunter
	float broken = step(1.0 - 0.045 * broken_k, h) * clamp(kk, 0.0, 1.0) * (1.0 - grout);
	gt_mix(gm, gc, vec3(0.085, 0.08, 0.075) * (0.7 + 1.0 * gr_tex(p, 1.9).x), broken);
	gt_rough(gr, 0.97, broken);
	// Dreck in den Fugen
	gt_mul(gm, gc, vec3(1.0 - 0.35 * grout * clamp(kk, 0.0, 1.0)));
	// Dreckkante an der Wand / am Bord: 0 .. 1,1 m, unregelmäßig
	float wall_dirt = (1.0 - smoothstep(0.1, 0.5 + 0.6 * big.x, edge)) * clamp(0.7 * kk, 0.0, 0.9);
	gt_mul(gm, gc, vec3(1.0 - 0.5 * wall_dirt));
	gt_rough(gr, 0.95, wall_dirt * 0.6);
	// Papiermüll: als FLÄCHE (zusammengewehte Haufen an der Wand), Papier-/Pappeton, nie bunte Punkte
	float pile = smoothstep(0.55, 0.85, big.y * 0.4 + gr_tex(p + vec2(3.7, 1.9), 4.0).x * 0.6)
		* (1.0 - smoothstep(0.2, 1.1, edge)) * clamp(kk * sb.y, 0.0, 1.3);
	vec3 junk = mix(vec3(0.33, 0.31, 0.27), vec3(0.20, 0.16, 0.12), step(0.55, mid.y + mid.z));
	gt_mix(gm, gc, junk, clamp(pile * 0.8, 0.0, 0.8));
	gt_rough(gr, 0.95, clamp(pile, 0.0, 1.0));
	// Pfützen: stehendes Wasser, dunkel und spiegelglatt (fängt die Leuchten) – große Flächen, keine Tropfen
	float pud = smoothstep(0.80, 0.88, gr_tex(p + vec2(9.3, 4.4), 8.0).x * 0.75 + big.x * 0.25) * clamp(kk, 0.0, 1.2) * puddles;
	gt_mul(gm, gc, vec3(1.0 - 0.45 * clamp(pud, 0.0, 1.0)));
	gt_rough(gr, 0.05, clamp(pud, 0.0, 1.0));
	// STADTTEIL: Belag-Stil obendrauf
	gr_ug_style_floor(gr_style_id(p), p, grout, k, big, mid, style_w, gm, gc, gr, ge);
}

// STAHL / BLECH (Brückenblende, Unterseite, Tragwerk, Kioskgehäuse, Schottrahmen). p = 2D-Lage auf der Fläche in Metern
// (für den Stadtteil wird p als Weltposition x, z gelesen – der Aufrufer gibt Welt-xz oder etwas Ähnliches), down = Meter
// unter der Oberkante (Rostläufer, 0 = keine), k = Verfall. Tonwolken, Rostflecken und -läufer, matter Schmutzschleier.
void gr_ug_metal(vec2 p, float down, float k, inout vec3 gm, inout vec3 gc, inout vec2 gr) {
	vec4 sa = gr_style_a(p);
	float kk = clamp(k, 0.0, 1.6);
	vec3 big = gr_tex(p + vec2(1.3, 7.7), 7.0);
	vec3 mid = gr_tex(p + vec2(8.1, 2.4), 2.1);
	gt_mul(gm, gc, vec3(mix(1.0, mix(0.6, 1.2, big.x), 0.8 * min(kk, 1.3))));
	float rust = smoothstep(0.76 - 0.06 * clamp(sa.y - 1.0, 0.0, 1.0), 0.93, mid.x * 0.6 + big.x * 0.4)
		* clamp(kk * sa.y, 0.0, 1.3);
	float run = smoothstep(0.78, 0.92, texture(sw2_grunge, vec2(p.x / 0.9, down / 5.0 + 0.4)).r)
		* step(0.001, down) * (1.0 - smoothstep(0.0, 0.6 + 0.8 * big.z, down)) * clamp(kk, 0.0, 1.2);
	float r = clamp(rust * 0.8 + run * 0.7, 0.0, 0.9);
	gt_mix(gm, gc, vec3(0.24, 0.12, 0.065) * (0.75 + 0.6 * mid.z), r);
	gt_rough(gr, 0.92, r);
	// matter Schmutzschleier (Abgase, Staub)
	gt_rough(gr, 0.85, smoothstep(0.4, 0.8, big.x) * clamp(kk * 0.6, 0.0, 0.7));
}
