// swars_object.gdshaderinc – gemeinsamer Teil der aufgewerteten Original-SW-Objekte (scripts/world/swars_objects.gd).
//
// IDEE: Die Modelle von 1996 haben wenige Flächen und einen 1024 x 512 Pixelatlas. Die Originalfarbe bleibt die
// Grundlage (tiefe Frequenzen: welche Wand welche Farbe hat), alles Feine entsteht hier im Shader:
//   - Atlas 2x mit EPX vergrößert und linear gelesen: runde statt treppiger Formen (swo_atlas)
//   - Material je Pixel aus der Material-ID-Karte von swars-reverse (Beton, Metall, Glas, Leuchtschrift ...)
//   - Kanten (CUSTOM0, von tools/swars_objects_scan.py eingebacken: Abstand zu jeder Formkante des Dreiecks):
//     gefaste Außenkanten, die Licht fangen (die Klötze wirken nicht mehr kantig), Kantenabrieb, Schmutz in Kehlen
//   - Relief ohne Tangenten: Höhe = Helligkeit der Textur + Rauschen + Fugen + Fase, Normale per Ableitung im
//     Sichtraum (Mikkelsen 2010, "bump mapping unparametrized surfaces") - Fenster liegen zurück, Rahmen vor
//   - Schmutz im Objektraum: Schmutzfahnen an Wänden, dunkler Sockel, Flecken, nasse Pfützen auf Dächern
//   - Fenster: swo_windows/swo_winsize kennen je Fensterpixel Mitte und Größe der Scheibe; daraus entstehen im
//     Objektraum echte Zimmer hinter dem Glas (Interior Mapping), je Raum gewürfelt: brennt / aus, warm / kalt,
//     Jalousie, Fernseher. Das gemalte Fenstermuster bleibt als Helligkeit erhalten. Dunkle Scheiben spiegeln
//     eine Neon-Skyline.
//   - Leuchtschrift, Lampen, Blinklichter, Bildschirme (eigene Werbung statt der Fremdfilme) leuchten nachts,
//     manche Dachkanten tragen nachts ein Neonband
// Alle Objekte teilen sich wenige Materialien (eins je Originalklasse). Die Abwechslung je Aufstellung kommt aus
// der Objektposition (MODEL_MATRIX), ohne Instanz-Parameter.
//
// REWORK 2026-10-28 (Nutzer: „die müssen in meine neue welt reinpassen, passe beleuchtung, texturen, geometrie an“).
// Gemessen an einer Vergleichsszene (Stadthäuser neben 41 Original-Objekten, Nacht wie in den Story-Karten): Die Körper
// soffen ins Schwarz ab (Zäune, Mauern, Kuppeln, Statuen praktisch unsichtbar), die Bürofenster brannten als durchgehende
// Lichtbänder und blühten lavendel/pfirsich aus, und vom Verfall der Stadt (Graffiti, Rost, Ruß je Stadtteil) war nichts
// zu sehen. Darum:
//   - VERFALL DES STADTTEILS aus grime.gdshaderinc – DIESELBEN Funktionen wie facade/roof_surface (gr_facade, gr_roof):
//     Tonwolken, Sockelruß, Wasser-/Rostfahnen, Moos, Risse, Graffiti und die Stil-Optik des Viertels (Planen im Slum,
//     Blechpaneele in der Industrie, Plakate im Zentrum …)
//   - STADTSCHEIN: nachts warmes Straßenlicht von unten, violetter Neon-Dunst von oben, kühler Saum an der Silhouette –
//     alles weit unter der Glow-Schwelle (1,6), damit die Formen lesbar bleiben, ohne zu leuchten
//   - FENSTER wie bei den Stadthäusern: weniger brennende Räume, Lichtfaktor des Stadtteils (arm dunkler, reich heller),
//     Leuchtdichte je Bildpunkt gedeckelt (window_cap) – kein Ausblühen mehr
//   - große Leuchtflächen (Schilder, Billboards) mit gedeckelter Leuchtdichte, weiße Flächen schwächer als farbige

#include "res://shaders/grime.gdshaderinc"

uniform sampler2D swo_atlas : source_color, filter_linear_mipmap, repeat_disable;   // 2048 x 1024 (EPX)
uniform sampler2D swo_ids : filter_nearest, repeat_disable;                         // R = Material, G = Wärme
uniform sampler2D swo_windows : filter_nearest, repeat_disable;                     // Fenster/Leuchtteile
uniform sampler2D swo_winsize : filter_nearest, repeat_disable;                     // halbe Fenstergröße
// 0 = Tag (Fenster aus, Leuchtschrift schwach), 1 = Nacht (das Spiel spielt nachts)
uniform float night : hint_range(0.0, 1.0) = 1.0;
// Gesamtregler: Leuchten, Relief, Schmutz, Fasen
uniform float emission_gain = 1.0;
uniform float bump_strength = 1.0;
uniform float grime_strength = 1.0;
uniform float bevel_strength = 1.0;
// Anteil brennender Fenster nachts (Original-Leuchtfenster / dunkle Fenster). Vor dem Rework 0,85 / 0,55: die
// gemalten Fensterbänder brannten fast lückenlos und lasen sich als Leuchtstreifen statt als Zimmer.
uniform float lit_windows = 0.5;
uniform float lit_dark_windows = 0.2;
// Leuchtstärke eines brennenden Zimmers und Deckel der Leuchtdichte je Bildpunkt (unter der Glow-Schwelle 1,6)
uniform float window_energy = 1.3;
uniform float window_cap = 1.35;
uniform float reflection_strength = 1.0;
// Anteil der Objekte mit Neonband an der Dachkante (nachts)
uniform float roof_neon = 0.5;
// Grundhelligkeit ohne Szenenlicht (Vielfaches der Albedo): 0 = nur Licht der Szene. In sehr dunklen Nachtszenen
// (Mond 0,45, Umgebung 0,28) heben 0,1-0,2 die Formen heraus, ohne die Glow-Schwelle zu erreichen.
uniform float self_light = 0.0;
// STADTSCHEIN (Rework): Vielfaches der Albedo als farbiges Eigenlicht bei Nacht (warm von unten, violett von oben) und
// kühler Saum an der Silhouette. 0 = aus (Stand vor dem Rework).
uniform float city_fill = 0.42;
uniform float rim_light = 0.2;
// Verfall des Stadtteils (grime.gdshaderinc) auf Wänden und Dächern: Vielfaches von sw2_decay. 0 = aus.
uniform float district_decay = 1.0;
// ... und wie kräftig er auf den Wänden liegt (gr_facade "wallness"). Mit 1,0 wie auf den Stadtfassaden lagen auf den
// kleinen Original-Objekten Plakatbahnen (Zentrum) und das Rissnetz so dicht, dass eine 3-m-Mauer wie Tarnfleck aussah.
// Graffiti behalten ihre volle Deckung.
uniform float decay_wallness = 0.5;
// Deckel der Leuchtdichte großer Leuchtflächen (Schilder, Billboards, Original-"unlit"-Flächen)
uniform float sign_cap = 1.45;
// Wasser (Seite 2, Feldzeilen 2 und 5): 8 Bilder, im Spiel 5 Runden je Bild bei 16 Runden/s
uniform float water_fps = 3.2;
// Bildschirm je Objekt (swars_objects.gd setzt es aus catalog.json "screen_rect"): x, y = Ecke, z, w = Größe in
// Schirmkoordinaten (Meter). 0 = unbekannt, dann läuft die Werbung ohne Bildausschnitt.
instance uniform vec4 swo_screen_rect = vec4(0.0);
// Schaden je Aufstellung (destruction.gd _show_swo_damage, props.gd _dim_emissive): 0 = heil, 0,3-1 fleckiger Ruß,
// das Leuchten erlischt zwischen 0,55 und 0,95, ab 0,5 flackern Bildschirme und springen, Glas fällt ab 0,95 heraus.
// Instanz-Parameter, weil sich alle Objekte wenige Materialien teilen - ein Materialtausch je Objekt kostete die
// geteilten Materialien, und das deckende Kohlematerial machte ausgestanzte Zäune und Glas zu schwarzen Platten.
instance uniform float swo_damage = 0.0;

const vec2 SWO_ATLAS = vec2(1024.0, 512.0);
// Werbung auf den Billboards: Leuchtschriften aus dem Originalatlas (Pixelrechteck x, y, Breite, Höhe) statt der
// Fremdfilme des Originals - BULLFROG, GOKURAKU, Kanji-Tafel, Ramen, 100 %
const vec4 SWO_ADS[5] = vec4[](vec4(512.0, 128.0, 96.0, 32.0), vec4(448.0, 224.0, 64.0, 32.0),
	vec4(768.0, 224.0, 96.0, 32.0), vec4(416.0, 160.0, 64.0, 32.0), vec4(480.0, 128.0, 32.0, 32.0));

// Materialnummern (material_map.json, id_map)
const int M_FLAT = 0;
const int M_CONCRETE = 1;
const int M_METAL = 2;
const int M_POLISHED = 3;
const int M_PAINTED = 4;
const int M_WOOD = 5;
const int M_BRICK = 6;
const int M_RUBBLE = 7;
const int M_FACADE = 8;
const int M_WINDOW = 9;
const int M_WINDOW_LIT = 10;
const int M_SIGN = 11;
const int M_LAMP = 12;
const int M_BLINK = 13;
const int M_GLASS = 14;
const int M_GRATE = 15;
const int M_DARK = 16;
const int M_SCREEN = 17;
const int M_WATER = 18;
const int M_ASPHALT = 19;
const int M_PAVEMENT = 20;
const int M_GRASS = 21;
const int M_DIRT = 22;
const int M_MARKING = 23;
const int M_MARKING_LIT = 24;
const int M_GROUND = 25;

// ---------------------------------------------------------------------------------------------------------------
// Rauschen
// ---------------------------------------------------------------------------------------------------------------

float swo_hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float swo_hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float swo_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = swo_hash13(i);
	float b = swo_hash13(i + vec3(1.0, 0.0, 0.0));
	float c = swo_hash13(i + vec3(0.0, 1.0, 0.0));
	float d = swo_hash13(i + vec3(1.0, 1.0, 0.0));
	float e = swo_hash13(i + vec3(0.0, 0.0, 1.0));
	float g = swo_hash13(i + vec3(1.0, 0.0, 1.0));
	float h = swo_hash13(i + vec3(0.0, 1.0, 1.0));
	float k = swo_hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

// 3 Oktaven, Ergebnis 0..1
float swo_fbm(vec3 p) {
	float v = swo_noise(p) * 0.55;
	v += swo_noise(p * 2.03 + 17.1) * 0.3;
	v += swo_noise(p * 4.07 + 41.7) * 0.15;
	return v;
}

// Sichtbarkeit eines Musters mit Wellenlänge L (Meter) bei mpp Metern je Bildpunkt: feine Muster blenden in der
// Ferne weich aus, statt zu flimmern
float swo_lod(float wavelength, float mpp) {
	return 1.0 - smoothstep(0.35, 1.0, mpp * 2.5 / wavelength);
}

float swo_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// ---------------------------------------------------------------------------------------------------------------
// Neon-Skyline als Spiegelbild (wie shaders/neon_reflection.gdshaderinc des Spiels, eigene Kopie)
// ---------------------------------------------------------------------------------------------------------------

const vec3 SWO_NEON[5] = vec3[](
	vec3(0.0, 0.85, 1.0), vec3(1.0, 0.2, 0.7), vec3(0.6, 0.3, 1.0), vec3(1.0, 0.55, 0.1), vec3(0.2, 1.0, 0.5));

vec3 swo_city_reflection(vec3 dir, vec3 wpos) {
	float u = (atan(dir.x, dir.z) / 6.28318 + 0.5) * 36.0 + (wpos.x + wpos.z) * 0.35;
	float v = dir.y;
	float column = floor(u);
	float x = fract(u);
	float height = 0.1 + swo_hash12(vec2(column, 3.0)) * 0.5;
	vec3 neon = SWO_NEON[int(swo_hash12(vec2(column, 7.0)) * 4.99)];
	vec3 col = mix(vec3(0.16, 0.08, 0.24), vec3(0.03, 0.03, 0.09), clamp(v * 1.5, 0.0, 1.0));
	col += neon * 0.35 * exp(-max(v, 0.0) * 4.0);
	if (v < 0.0) {
		float streak = exp(-abs(fract(u * 0.7) - 0.5) * 16.0);
		col = vec3(0.02, 0.02, 0.04) + neon * streak * 0.4 * exp(v * 3.0);
	} else if (v < height && x > 0.08 && x < 0.92) {
		col = vec3(0.05, 0.045, 0.09) + neon * 0.05;
		vec2 cell = vec2(floor(x * 8.0), floor(v * 120.0));
		vec2 ic = vec2(fract(x * 8.0), fract(v * 120.0));
		float window = step(0.25, ic.x) * step(ic.x, 0.8) * step(0.3, ic.y) * step(ic.y, 0.75);
		float lit = step(0.5, swo_hash12(cell + column * 13.0));
		vec3 warm = mix(vec3(1.0, 0.8, 0.55), neon, swo_hash12(cell + 91.0));
		col += warm * window * lit * 0.9;
		float band = step(height * 0.55, v) * step(v, height * 0.55 + 0.015);
		col += neon * band * step(0.35, swo_hash12(vec2(column, 11.0))) * 2.0;
	}
	return col;
}

// ---------------------------------------------------------------------------------------------------------------
// Bildschirm (Billboards): eigene, laufende Neon-Werbung statt der Fremdfilme
// p = Position auf dem Schirm in Metern, t = Zeit, s = Zufall je Schirm
// ---------------------------------------------------------------------------------------------------------------

vec3 swo_screen(vec2 p, float t, float s) {
	float slot = floor(t / 5.0 + s * 7.0);
	float ph = fract(t / 5.0 + s * 7.0);
	vec3 c1 = SWO_NEON[int(mod(slot + s * 5.0, 5.0))];
	vec3 c2 = SWO_NEON[int(mod(slot * 3.0 + 2.0 + s * 5.0, 5.0))];
	float kind = mod(slot, 3.0);
	vec3 col = mix(c1, c2, smoothstep(-2.0, 4.0, p.y + sin(p.x * 0.6 + t) * 0.6)) * 0.12;
	if (kind < 1.0) {
		// große Laufschrift: Blockzeichen
		vec2 g = vec2(p.x * 1.4 + t * 2.2, p.y * 1.4);
		vec2 cell = floor(g);
		vec2 f = fract(g);
		float on = step(0.45, swo_hash12(cell + slot * 17.0)) * step(0.15, f.x) * step(f.x, 0.85) * step(0.1, f.y) * step(f.y, 0.9);
		col += c2 * on * 1.3;
	} else if (kind < 2.0) {
		// Zeichenspalten, die herunterlaufen
		float colx = floor(p.x * 3.0);
		float fall = fract(p.y * 0.25 + t * (0.3 + swo_hash12(vec2(colx, slot)) * 0.5) + swo_hash12(vec2(colx, 5.0)));
		vec2 gcell = floor(vec2(p.x * 3.0, p.y * 4.0));
		float glyph = step(0.4, swo_hash12(gcell + floor(t * 6.0) * 0.01));
		col += c1 * glyph * pow(fall, 3.0) * 1.6;
	} else {
		// Kreis und Balken wie ein Logo
		float ring = abs(length(p - vec2(0.0, 2.0)) - 1.5 - 0.2 * sin(t * 3.0));
		col += c2 * (1.0 - smoothstep(0.08, 0.25, ring)) * 1.6;
		col += c1 * step(0.8, fract(p.y * 0.8 - t * 0.7)) * 0.8;
	}
	// Zeilen, Einblenden beim Wechsel
	col *= 0.75 + 0.25 * sin(p.y * 60.0);
	col *= smoothstep(0.0, 0.08, ph) * (1.0 - 0.6 * smoothstep(0.93, 1.0, ph));
	return col;
}

// Werbung: st = 0..1 auf dem Schirm, aspect = Breite/Höhe des Schirms. Alle 6 s eine andere Leuchtschrift aus dem
// Atlas, eingepasst, in wechselnder Neonfarbe; dahinter ein laufender Farbverlauf, Zeilen, kurzes Flackern beim
// Wechsel.
vec3 swo_screen_ad(vec2 st, float aspect, float t, float s) {
	float slot = floor(t / 6.0 + s * 11.0);
	float ph = fract(t / 6.0 + s * 11.0);
	vec4 ad = SWO_ADS[int(mod(slot + floor(s * 5.0), 5.0))];
	vec3 c1 = SWO_NEON[int(mod(slot * 2.0 + s * 5.0, 5.0))];
	vec3 c2 = SWO_NEON[int(mod(slot * 3.0 + 1.0 + s * 5.0, 5.0))];
	float ad_aspect = ad.z / ad.w;
	vec2 fit = aspect > ad_aspect ? vec2(ad_aspect / aspect, 1.0) : vec2(1.0, aspect / ad_aspect);
	fit *= 0.86;
	vec2 a = (st - 0.5) / fit + 0.5;
	// Hintergrund: dunkler, langsam laufender Verlauf mit Rautenmuster
	vec3 col = mix(c1, c2, st.y + 0.25 * sin(st.x * 6.0 + t * 0.8)) * 0.06;
	col += c2 * 0.035 * step(0.5, fract((st.x * aspect + st.y) * 6.0 - t * 0.5));
	if (a.x > 0.0 && a.x < 1.0 && a.y > 0.0 && a.y < 1.0) {
		// Zeile flackert beim Wechsel seitlich
		float glitch = step(0.9, ph) * (swo_hash12(vec2(floor(a.y * 20.0), floor(t * 20.0))) - 0.5) * 0.1;
		vec2 uv = (ad.xy + vec2(clamp(a.x + glitch, 0.0, 1.0), 1.0 - a.y) * ad.zw) / SWO_ATLAS;
		vec3 tex = textureLod(swo_atlas, uv, 0.0).rgb;
		float l = swo_luma(tex);
		col = mix(col, tex * mix(vec3(1.0), c1 * 1.4, 0.7), smoothstep(0.15, 0.4, l));
	}
	col *= 0.78 + 0.22 * sin(st.y * 280.0);
	col *= smoothstep(0.0, 0.05, ph) * (1.0 - 0.7 * smoothstep(0.95, 1.0, ph));
	return col;
}

// ---------------------------------------------------------------------------------------------------------------
// Wasser wie im Spiel (anim_tmaps)
// ---------------------------------------------------------------------------------------------------------------

vec2 swo_water_uv(vec2 uv, float time) {
	vec2 px = uv * SWO_ATLAS;
	if (px.x >= 512.0 && px.x < 768.0 && px.y < 256.0) {
		float row = floor(px.y / 32.0);
		if (row == 2.0 || row == 5.0) {
			float frame = mod(floor(time * water_fps), 8.0);
			px.x = 512.0 + frame * 32.0 + mod(px.x - 512.0, 32.0);
			return px / SWO_ATLAS;
		}
	}
	return uv;
}

// ---------------------------------------------------------------------------------------------------------------
// Zimmer hinter der Scheibe (Interior Mapping wie shaders/facade.gdshader des Spiels, aber ohne Tangenten):
// Die Scheibe ist ein Rechteck (Mitte c, halbe Achsen ua/va im Objektraum), dahinter ein Kasten der Tiefe depth.
// Der Blickstrahl wird im Kasten geschnitten: Rückwand, Seitenwände, Boden, Decke mit Lampe, manchmal ein Möbel.
// Ergebnis: rgb = Helligkeit/Farbe als Faktor auf das Raumlicht, w = 1 am Fensterrahmen
// ---------------------------------------------------------------------------------------------------------------

vec4 swo_room(vec3 p, vec3 c, vec3 ua, vec3 va, vec3 n, vec3 cam, float r) {
	float lu = dot(ua, ua);
	float lv = dot(va, va);
	if (lu < 1e-8 || lv < 1e-8) {
		return vec4(vec3(0.8), 0.0);
	}
	vec3 rel = p - c;
	vec3 p0 = vec3(dot(rel, ua) / lu, dot(rel, va) / lv, 0.0);
	// Rahmen: schmale Leiste am Scheibenrand (etwa 5 cm)
	vec2 edge_m = (vec2(1.0) - abs(p0.xy)) * vec2(sqrt(lu), sqrt(lv));
	float frame = 1.0 - smoothstep(0.025, 0.06, min(edge_m.x, edge_m.y));
	float depth = clamp(1.8 * max(sqrt(lu), sqrt(lv)), 0.9, 3.5);
	vec3 d = normalize(p - cam);
	vec3 dl = vec3(dot(d, ua) / lu, dot(d, va) / lv, dot(d, -n) / depth);
	if (dl.z <= 1e-4) {
		return vec4(vec3(0.7), frame);
	}
	vec3 sgn = vec3(dl.x >= 0.0 ? 1.0 : -1.0, dl.y >= 0.0 ? 1.0 : -1.0, 1.0);
	vec3 safe = sgn * max(abs(dl), vec3(1e-5));
	vec3 tq = (sgn - p0) / safe;
	float th = min(tq.x, min(tq.y, tq.z));
	vec3 hit = p0 + dl * th;
	float up_v = va.y >= 0.0 ? 1.0 : -1.0;   // zeigt lokales +y nach oben?
	float hy = hit.y * up_v;                  // -1 Boden .. +1 Decke
	float r2 = fract(r * 17.3);
	vec3 col;
	if (th == tq.z) {
		col = vec3(0.72);
		float fx = r2 * 1.2 - 0.6;
		if (r2 > 0.35 && abs(hit.x - fx) < 0.22 && hy < -0.15 + 0.45 * fract(r * 5.1)) {
			col = vec3(0.12);   // Möbel / Person vor der Rückwand
		}
		if (r2 < 0.2 && abs(hit.x + 0.3) < 0.25 && abs(hy - 0.2) < 0.18) {
			col = SWO_NEON[int(fract(r * 3.7) * 4.99)] * 1.1;   // Bild / Bildschirm an der Wand
		}
	} else if (th == tq.x) {
		col = vec3(0.5);
	} else if (hy > 0.0) {
		float lamp = exp(-7.0 * (hit.x * hit.x + (hit.z - 0.45) * (hit.z - 0.45)));
		col = vec3(0.7 + 1.1 * lamp);
	} else {
		col = mix(vec3(0.38, 0.3, 0.24), vec3(0.3), r2) * (1.1 - 0.5 * hit.z);
	}
	col *= mix(1.05, 0.6, hit.z);
	return vec4(col, frame);
}

// ---------------------------------------------------------------------------------------------------------------
// Die eigentliche Oberfläche
// ---------------------------------------------------------------------------------------------------------------

struct SwoSurface {
	vec3 albedo;
	float roughness;
	float metallic;
	float specular;
	vec3 emission;
	vec3 normal;     // Sichtraum
	float alpha;
	vec3 base;       // Originalfarbe des Atlas
};

// cls: 0 Körper (Textur + Licht), 1 glänzend, 2 selbstleuchtend (Original "unlit"), 3 Blinklicht, 4 Bildschirm,
//      5 Glas (swars_object_glass.gdshader)
// edge: CUSTOM0 (xyz Abstand zu den Formkanten, + außen / - innen / 1000 keine, w = 1 + Zufall je Fläche)
SwoSurface swo_shade(int cls, vec2 uv_in, vec3 opos, vec3 onrm, vec3 vnrm, vec3 view,
		mat4 model, mat4 inv_view, float time,
		vec3 dpdx, vec3 dpdy, vec2 duvx, vec2 duvy, vec3 dox, vec3 doy, vec3 cam_obj, vec4 edge) {
	SwoSurface s;
	vec2 uv = swo_water_uv(uv_in, time);
	vec4 tex = textureGrad(swo_atlas, uv, duvx, duvy);
	ivec2 texel = ivec2(clamp(uv * SWO_ATLAS, vec2(0.0), SWO_ATLAS - 1.0));
	int id = int(texelFetch(swo_ids, texel, 0).r * 255.0 + 0.5);
	vec4 win = texelFetch(swo_windows, texel, 0);
	vec4 wsz = texelFetch(swo_winsize, texel, 0);
	int part = int(win.a * 3.0 + 0.5);  // 3 leuchtendes Fenster, 2 dunkles Fenster, 1 Leuchtschrift/Lampe, 0 nichts

	vec3 origin = model[3].xyz;
	float seed = swo_hash13(floor(origin * 0.5) + 0.37);
	vec3 wpos = (model * vec4(opos, 1.0)).xyz;
	float mpp = max(length(dox) + length(doy), 1e-4) * 0.5;   // Meter je Bildpunkt
	vec3 n_obj = normalize(onrm);
	float up = n_obj.y;
	float wall = 1.0 - smoothstep(0.35, 0.75, abs(up));
	float flat_face = step(length(duvx) + length(duvy), 1e-7);  // einfarbige Fläche (alle Ecken dieselbe UV)

	// Kanten aus CUSTOM0
	float e_out = 1000.0;
	float e_out2 = 1000.0;     // zweitnächste Außenkante (für dünne Flächen)
	float e_in = 1000.0;
	float e_roof = 1000.0;
	float face_rand = 0.5;
	if (edge.w >= 1.0) {
		for (int i = 0; i < 3; i++) {
			float dd = edge[i];
			bool roof_edge = dd >= 1999.0;
			if (roof_edge) {
				dd -= 2000.0;
			}
			if (dd < 999.0) {
				if (dd >= 0.0) {
					e_out2 = min(e_out2, max(e_out, dd));
					e_out = min(e_out, dd);
					if (roof_edge) {
						e_roof = min(e_roof, dd);
					}
				} else {
					e_in = min(e_in, -dd);
				}
			}
		}
		face_rand = clamp((edge.w - 1.0) / 0.98, 0.0, 1.0);
	}
	// Abbildung Atlas -> Objektraum auf diesem Dreieck (Meter je Atlaspixel in u und v)
	float det2 = duvx.x * duvy.y - duvx.y * duvy.x;
	vec3 dpdu = vec3(0.0);
	vec3 dpdv = vec3(0.0);
	float texel_m = 0.15;
	if (abs(det2) > 1e-14) {
		vec2 au = vec2(duvy.y, -duvx.y) / det2;
		vec2 av = vec2(-duvy.x, duvx.x) / det2;
		dpdu = (dox * au.x + doy * au.y) / SWO_ATLAS.x;
		dpdv = (dox * av.x + doy * av.y) / SWO_ATLAS.y;
		texel_m = clamp(sqrt(length(dpdu) * length(dpdv)), 0.004, 0.6);
	}

	vec3 base = tex.rgb;
	float lum = swo_luma(base);
	bool horizontal = abs(n_obj.y) > 0.7;
	if (horizontal && (id == M_WINDOW || id == M_WINDOW_LIT)) {
		// dieselben Felder dienen als Dachrand, Bodenplatte, Oberlicht - dort keine Zimmer
		id = M_CONCRETE;
		part = 0;
	}
	float sat = max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b));

	// ---- Grundwerte je Material
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.4;
	float bump_tex = 0.5;      // Relief aus der Texturhelligkeit (Vielfaches der Atlaspixelgröße)
	float noise_amp = 0.18;    // Farbflecken
	float grime = 0.8;         // Schmutzfahnen, Sockel
	float wet = 0.6;           // Pfützen auf waagerechten Flächen
	float seams = 0.0;         // Plattenfugen
	float wear = 0.6;          // Kantenabrieb
	float bevel = 1.0;         // Fase an Außenkanten
	float glow = 0.0;          // Leuchten (Vielfaches der Texturfarbe)
	float refl = 0.0;          // Neon-Spiegelung
	int mid = id;
	if (mid == M_FLAT || flat_face > 0.5) {
		mid = sat > 0.18 ? M_PAINTED : M_CONCRETE;
		bump_tex = 0.0;
	}
	if (mid == M_CONCRETE || mid == M_FACADE) {
		rough = 0.9; spec = 0.35; noise_amp = 0.24; seams = 1.0; wear = 0.7;
	} else if (mid == M_METAL || mid == M_GRATE) {
		rough = 0.5; metal = 0.55; spec = 0.5; bump_tex *= 1.2; noise_amp = 0.16; grime = 0.6; wear = 1.0;
	} else if (mid == M_POLISHED) {
		rough = 0.22; metal = 0.9; spec = 0.6; bump_tex *= 0.3; noise_amp = 0.06; grime = 0.25; refl = 0.35; wear = 0.3;
	} else if (mid == M_PAINTED) {
		rough = 0.5; metal = 0.1; spec = 0.5; bump_tex *= 0.6; noise_amp = 0.12; grime = 0.55; wear = 1.0;
	} else if (mid == M_WOOD) {
		rough = 0.8; bump_tex *= 1.3; noise_amp = 0.25;
	} else if (mid == M_BRICK) {
		rough = 0.92; bump_tex *= 1.8; noise_amp = 0.2; wear = 0.8;
	} else if (mid == M_RUBBLE) {
		rough = 0.95; bump_tex *= 2.0; noise_amp = 0.3; grime = 1.0;
	} else if (mid == M_WINDOW || mid == M_GLASS) {
		rough = 0.07; metal = 0.2; spec = 0.9; bump_tex = 0.0; noise_amp = 0.03; grime = 0.15; refl = 1.0; wet = 0.0;
		wear = 0.0;
	} else if (mid == M_WINDOW_LIT) {
		rough = 0.1; spec = 0.8; bump_tex = 0.0; noise_amp = 0.0; grime = 0.1; wet = 0.0; glow = 1.4; wear = 0.0;
	} else if (mid == M_SIGN) {
		rough = 0.6; spec = 0.25; bump_tex = 0.0; noise_amp = 0.0; grime = 0.0; wet = 0.0; glow = 2.2; wear = 0.0;
	} else if (mid == M_LAMP) {
		// weiße Leuchtflächen schwächer als farbige (sonst brennen große Lichtfelder zu weißen Flecken aus)
		rough = 0.65; spec = 0.2; bump_tex = 0.0; noise_amp = 0.0; grime = 0.0; wet = 0.0; wear = 0.0;
		glow = 2.2 * mix(0.45, 1.0, clamp(sat * 3.0, 0.0, 1.0));
	} else if (mid == M_BLINK) {
		rough = 0.3; bump_tex = 0.0; noise_amp = 0.0; grime = 0.0; wet = 0.0; glow = 2.5; wear = 0.0;
	} else if (mid == M_DARK) {
		rough = 0.95; spec = 0.2; bump_tex = 0.0; noise_amp = 0.05; grime = 0.0; wear = 0.0;
	} else if (mid == M_SCREEN) {
		rough = 0.2; spec = 0.6; bump_tex = 0.0; noise_amp = 0.0; grime = 0.0; glow = 1.2; wear = 0.0;
	} else if (mid == M_WATER) {
		rough = 0.05; spec = 0.9; bump_tex = 0.0; noise_amp = 0.05; grime = 0.0; refl = 0.8; wet = 0.0; wear = 0.0;
	} else if (mid == M_ASPHALT) {
		rough = 0.75; bump_tex *= 0.8; noise_amp = 0.2; wet = 1.0; grime = 0.4; wear = 0.3;
	} else if (mid == M_PAVEMENT || mid == M_GROUND) {
		rough = 0.8; bump_tex *= 1.2; noise_amp = 0.18; wet = 0.9; grime = 0.5; wear = 0.4;
	} else if (mid == M_GRASS || mid == M_DIRT) {
		rough = 0.95; spec = 0.2; bump_tex *= 1.5; noise_amp = 0.3; wet = 0.2; grime = 0.2; wear = 0.0;
	} else if (mid == M_MARKING) {
		rough = 0.6; bump_tex *= 0.4; noise_amp = 0.15; wet = 0.6; grime = 0.3; wear = 0.5;
	} else if (mid == M_MARKING_LIT) {
		rough = 0.4; bump_tex = 0.0; noise_amp = 0.0; grime = 0.0; wet = 0.0; glow = 1.8; wear = 0.0;
	}
	if (cls == 1) {  // Original "shiny" (GFlags 0x80)
		rough = clamp(rough, 0.22, 0.3); metal = max(metal, 0.5); refl = max(refl, 0.2); bump_tex *= 0.4;
	}
	if (cls == 4) {
		bevel = 0.0;
		wear = 0.0;
	}

	// ---- Rauschen im Objektraum (klebt am Objekt, egal wie es steht)
	vec3 q = opos + seed * 37.0;
	float lod_big = swo_lod(0.8, mpp);
	float lod_fine = swo_lod(0.12, mpp);
	float n_big = swo_fbm(q * 1.3);
	float n_fine = swo_noise(q * 9.0);
	float n_streak = swo_noise(vec3(q.x * 2.2 + q.z * 2.2, q.y * 0.18, q.z * 0.7));
	float n_drip = swo_noise(vec3(q.x * 7.0 + q.z * 7.0, q.y * 0.6, 0.0));

	vec3 albedo = base;
	// je ebene Fläche ein wenig andere Tönung (Platten, Bleche wirken nicht wie ein Guss)
	albedo *= 1.0 + (face_rand - 0.5) * 0.16 * step(0.001, noise_amp);
	// Farbflecken und feine Körnung
	albedo *= 1.0 + noise_amp * ((n_big - 0.5) * 1.5 * lod_big + (n_fine - 0.5) * 0.9 * lod_fine);
	// Schmutzfahnen an Wänden (von oben nach unten), dunkler Sockel
	float streaks = smoothstep(0.42, 0.85, n_streak) * (0.5 + 0.5 * n_drip) * wall;
	float base_dirt = 1.0 - smoothstep(0.0, 1.8 + n_big * 1.4, opos.y);
	// mit dem Verfall des Stadtteils (unten) nur noch die Hälfte des eigenen Schmutzes – sonst liegt beides doppelt
	float g = grime * grime_strength * (district_decay * sw2_decay > 0.001 ? 0.55 : 1.0);
	albedo *= 1.0 - g * (0.22 * streaks + 0.32 * base_dirt);
	albedo = mix(albedo, albedo * vec3(0.85, 0.76, 0.64), g * base_dirt * 0.55);
	// Himmelslicht: unten etwas dunkler (Verschattung durch Nachbarn), wirkt wie weiches AO
	albedo *= mix(0.75, 1.0, smoothstep(0.0, 5.0, opos.y));
	rough = clamp(rough + (n_big - 0.5) * 0.25 * lod_big, 0.03, 1.0);

	// Kehlen: Schmutz und Verschattung, wo zwei Flächen nach innen zusammenstoßen
	float cav = 1.0 - smoothstep(0.0, 0.9, e_in);
	albedo *= 1.0 - 0.5 * cav * cav * grime_strength;
	// Außenkanten: Fase (Relief unten) und Abrieb (heller, glatter), vom Rauschen aufgebrochen
	// Fasenbreite: mindestens gut 2 Bildpunkte, höchstens 30 cm und höchstens 30 % einer dünnen Fläche (sonst
	// wird eine schmale Strebe ganz zur Fase und dunkel)
	float bw = max(min(clamp(mpp * 2.2, 0.05, 0.3), 0.3 * (e_out + e_out2)), 0.004);
	float rim = 1.0 - clamp(e_out / bw, 0.0, 1.0);
	float chip = (1.0 - smoothstep(bw * 0.3, bw * 1.3, e_out)) * smoothstep(0.5, 0.65, n_big);
	albedo = mix(albedo, min(albedo * 1.35 + 0.04, vec3(1.0)), chip * wear * 0.5);
	rough = mix(rough, rough * 0.7, chip * wear);

	// Fugen in Beton (Plattenraster 3 m x 1,5 m auf Wänden)
	float groove = 0.0;
	if (seams > 0.0 && wall > 0.5) {
		float hx = opos.x + opos.z;
		float gx = abs(fract(hx / 3.0 + 0.5) - 0.5) * 3.0;
		float gy = abs(fract(opos.y / 1.5 + 0.5) - 0.5) * 1.5;
		groove = (1.0 - smoothstep(0.012, 0.03, min(gx, gy))) * swo_lod(0.25, mpp) * seams;
		albedo *= 1.0 - 0.2 * groove;
	}

	// Nasse Pfützen auf waagerechten Flächen (Dächer, Plattformen, Straßenteile)
	float puddle = 0.0;
	if (up > 0.7 && wet > 0.0) {
		puddle = smoothstep(0.52, 0.6, swo_fbm(q * 0.45 + vec3(3.1, 0.0, 7.7))) * wet;
		albedo *= 1.0 - 0.25 * puddle;
		rough = mix(rough, 0.05, puddle);
		spec = mix(spec, 0.9, puddle);
		refl = max(refl, puddle * 0.75);
	}

	// ---- VERFALL DES STADTTEILS (Rework, grime.gdshaderinc wie facade/roof_surface): nur auf Wand- und Dachmaterial,
	// nicht auf Fenstern, Glas, Leuchtteilen, Wasser und Bildschirmen. Die Abtastungen laufen für jeden Bildpunkt (Regel der
	// grime.gdshaderinc: texture() nie in einer Verzweigung auf Bildpunktwerten) – verzweigt wird nur auf Uniforms.
	// Wandkoordinate wie in facade.gdshader: Meter entlang der Wand (Welt-x bzw. -z nach der größeren Normalachse), nach
	// UNTEN gezählte Höhe über dem Fuß des Objekts – Graffiti, Sockelruß und Moos sitzen damit unten am Objekt.
	vec3 n_world = normalize(mat3(model) * n_obj);
	float h_base = wpos.y - origin.y;      // Meter über dem Fuß des Objekts
	vec4 tag = vec4(0.0);
	vec3 style_emis = vec3(0.0);
	if (district_decay * sw2_decay > 0.001) {
		bool surface_mat = noise_amp > 0.001 && glow == 0.0 && mid != M_WINDOW && mid != M_WINDOW_LIT && mid != M_GLASS
				&& mid != M_WATER && mid != M_SCREEN && part < 2 && cls != 4;
		float fine = 1.0 - smoothstep(0.03, 0.09, mpp);
		bool x_wall = abs(n_world.x) > abs(n_world.z);
		vec2 wall_uv = vec2(x_wall ? wpos.z : wpos.x, -h_base);
		float side_seed = x_wall ? 31.0 * sign(n_world.x) + floor(wpos.x / 8.0) : 57.0 * sign(n_world.z) + floor(wpos.z / 8.0);
		vec3 wall_alb = albedo;
		float wall_rough = rough;
		float glass_dirt;
		float wallness = clamp(decay_wallness, 0.05, 1.0);
		gr_facade(wall_uv, wpos.xz, side_seed, 0.0, 1.0 - wallness, fine, wall_alb, wall_rough, tag, glass_dirt, style_emis);
		tag.a = min(tag.a / wallness, 1.0);
		vec3 roof_alb = albedo;
		float roof_rough = rough;
		gr_roof(wpos.xz, roof_alb, roof_rough);
		float decay_w = clamp(district_decay, 0.0, 1.0) * (surface_mat ? 1.0 : 0.0);
		float on_wall = wall * decay_w;
		float on_roof = smoothstep(0.6, 0.85, up) * decay_w;
		albedo = mix(albedo, wall_alb, on_wall);
		rough = mix(rough, wall_rough, on_wall);
		albedo = mix(albedo, roof_alb, on_roof * (1.0 - puddle * 0.6));
		rough = mix(rough, roof_rough, on_roof * (1.0 - puddle));
		tag.a *= on_wall;
		style_emis *= on_wall;
		albedo = mix(albedo, tag.rgb, tag.a);
		rough = mix(rough, 0.6, tag.a);
	}
	// Fensterlicht des Stadtteils (arm 0,45 .. reich 1,2, wie facade.gdshader) – hier, außerhalb jeder Verzweigung
	float light_k = gr_light_k(gr_style_c(wpos.xz));

	// ---- Relief: Höhe = Texturhelligkeit + Rauschen - Fugen - Fase, Normale aus den Bildschirm-Ableitungen
	float smooth_mat = step(0.3, rough);   // glatte Flächen ohne Feinrelief (sonst Glitzern)
	float h = (lum - 0.5) * bump_tex * texel_m;
	h += (n_fine - 0.5) * 0.008 * lod_fine * (1.0 - puddle) * smooth_mat * step(0.001, noise_amp);
	h += (n_big - 0.5) * 0.025 * lod_big * noise_amp;
	h -= groove * 0.02;
	h *= bump_strength;
	h -= bw * 0.75 * rim * rim * bevel * bevel_strength;
	vec3 N = normalize(vnrm);
	{
		float dhx = dFdx(h);
		float dhy = dFdy(h);
		vec3 r1 = cross(dpdy, N);
		vec3 r2 = cross(N, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
		vec3 nn = normalize(abs(det) * N - grad);
		if (abs(det) > 1e-12) {
			N = nn;
		}
	}

	// ---- Fenster und Leuchtteile
	vec3 emission = vec3(0.0);
	if (part >= 2) {
		// Fenster: Mitte und Achsen im Objektraum aus dem UV-Versatz (swo_windows) über die Ableitungen - auf einem
		// ebenen Dreieck ist die Abbildung UV -> Objektraum linear
		vec2 d_px = (vec2(win.g, win.b) * 255.0 - 128.0) / 4.0;
		vec2 hs_px = max(wsz.rg * 255.0 / 8.0, vec2(0.5));
		vec3 centre = opos + dpdu * d_px.x + dpdv * d_px.y;
		vec3 ua = dpdu * hs_px.x;
		vec3 va = dpdv * hs_px.y;
		// Licht je Raum (Etage 3 m, 3,5 m breit), damit benachbarte Scheiben zusammenpassen
		float r = swo_hash13(floor(centre * 4.0 + 0.5) + seed * 13.0 + win.r * 7.0);
		vec2 room_cell = vec2(floor(centre.y / 3.0), floor((centre.x + centre.z) / 3.5 + n_obj.x * 3.1 + n_obj.z * 5.7));
		float rr = swo_hash12(room_cell + seed * 31.0);
		float rt = fract(rr * 9.17);
		// kalte Räume satter als früher (0,75/0,9/1,0): helles Weiß-Blau kippt nach AgX + Palette ins Lavendel
		vec3 tint = rt < 0.6 ? vec3(1.0, 0.74, 0.42) : (rt < 0.9 ? vec3(0.42, 0.74, 1.0) : SWO_NEON[int(fract(rt * 13.7) * 4.99)]);
		float share = (part == 3 ? lit_windows : lit_dark_windows) * light_k;
		// manche Räume ganz dunkel, sonst jedes Fenster für sich
		float lit = step(0.15, rr) * step(r, share / 0.85) * night;
		float bright = 0.9 + 0.5 * fract(rr * 3.3);
		// Fernseher flackern in manchen Räumen
		float tv = fract(rr * 23.1) > 0.9 ? 0.65 + 0.35 * sin(time * 11.0 + rr * 40.0) * sin(time * 2.7 + r) : 1.0;
		vec4 room = swo_room(opos, centre, ua, va, n_obj, cam_obj, r + rr);
		// Jalousien bei manchen Räumen: Lamellen in der Scheibenebene, vom Raum angeleuchtet
		if (fract(rr * 41.3) > 0.72) {
			float slat = 0.6 + 0.4 * step(0.35, fract(opos.y * 7.0));
			room.rgb = mix(room.rgb, vec3(0.9 * slat), 0.85);
		}
		// Raumlicht: bei Original-Leuchtfenstern die gemalte Farbe (Muster bleibt), sonst die Lampenfarbe
		// (Rework: Raumfarbe 0,9 statt 0,75 – gemalte weiße Fenster kippten nach AgX + Palette ins Lavendel)
		vec3 lamp = part == 3 ? mix(vec3(lum), base, 0.5) * mix(vec3(1.0), tint * 1.15, 0.9) + tint * 0.15 : tint;
		vec3 inside = lamp * room.rgb * bright * tv;
		float frame = room.a;
		float glass = 1.0 - frame;
		// Leuchtdichte je Bildpunkt gedeckelt (Rework): Lampe x Raum x Helligkeit erreichten vorher bis ~6 und blühten
		// als lavendel-weiße Flecken aus (Merksatz der Renderkette: über 1,6 wird jede Fläche zum Fleck)
		vec3 win_e = inside * lit * window_energy * glass;
		win_e *= min(1.0, window_cap / max(swo_luma(win_e), 1e-4));
		emission += win_e;
		float off = 1.0 - lit;
		emission += inside * off * 0.04 * glass;
		albedo = mix(albedo * 0.5, vec3(0.02, 0.025, 0.04), glass);
		rough = mix(0.45, 0.05, glass);
		spec = mix(0.4, 0.95, glass);
		metal = mix(0.5, 0.0, glass);
		refl = max(refl, glass * mix(0.3, 1.0, off));
		glow = 0.0;
		if (part == 3) {
			// tagsüber: Originalhelligkeit, gedämpft
			emission += base * (1.0 - night) * 0.3 * glass;
		}
	} else if (part == 1) {
		// Leuchtschrift / Lampe: manche Schriften flackern
		float r = swo_hash13(floor(opos * 0.5) + win.r * 97.0 + seed * 13.0);
		if (r < 0.1) {
			float f = swo_noise(vec3(time * 9.0, r * 50.0, 0.0));
			glow *= f > 0.35 ? 1.0 : 0.15;
		}
	}
	if ((mid == M_WINDOW || mid == M_WINDOW_LIT) && part == 0) {
		// Sprossen und Rahmen zwischen den gemalten Scheiben
		glow = 0.0;
		refl = 0.0;
		rough = 0.45;
		metal = 0.5;
		spec = 0.5;
		albedo *= 0.6;
	}
	if (mid == M_GLASS) {
		// echtes Glas (Originalklasse glass) dunkel und spiegelnd; deckende Flächen mit Glastextur (Vordächer,
		// Raketenhülle) behalten mehr von ihrer Farbe, sonst werden weiße Teile violett-schwarz
		albedo *= cls == 5 ? 0.3 : 0.7;
		refl = cls == 5 ? refl : 0.5;
	}
	if (cls == 3) {
		glow = max(glow, 2.2);
	} else if (cls == 2 && flat_face > 0.5) {
		glow = max(glow, 0.8);
	}
	if (glow > 0.0) {
		float g_night = mix(0.4, 1.0, night);
		if (mid == M_BLINK || cls == 3) {
			g_night *= step(0.5, fract(time * 0.9 + seed));
		}
		vec3 sat_col = clamp(mix(vec3(lum), base, 1.45), 0.0, 1.5);
		vec3 glow_e = sat_col * glow * g_night;
		if (mid == M_SIGN || mid == M_WINDOW_LIT || (cls == 2 && mid != M_LAMP && mid != M_BLINK)) {
			// GROSSE Leuchtflächen (Rework): weiße Flächen schwächer als farbige und die Leuchtdichte gedeckelt – das
			// MANGA-Schild brannte vorher als weiße Tafel mit Hof aus. Kleine Lampen und Blinklichter bleiben hell.
			glow_e *= mix(0.6, 1.0, clamp(sat * 3.0, 0.0, 1.0));
			glow_e *= min(1.0, sign_cap / max(swo_luma(glow_e), 1e-4));
		}
		emission += glow_e;
		albedo *= 0.35;
	}
	if (cls == 2 && glow == 0.0 && part == 0) {
		// Originalklasse "unlit": das Spiel zeichnet sie immer voll hell - hier normal beleuchtet plus etwas
		// Eigenleuchten, damit nichts düster wird, was im Original hell war
		emission += base * 0.12 * (0.5 + 0.5 * night);
	}
	// Neonband an der Dachkante (nachts, bei einem Teil der Objekte): Außenkanten der Dachflächen hoher Gebäude
	if (e_roof < 1.0 && seed < roof_neon && glow == 0.0 && cls != 4) {
		float nb = max(0.08, mpp * 1.6);
		float band = 1.0 - smoothstep(nb * 0.6, nb, e_roof);
		vec3 neon = SWO_NEON[int(fract(seed * 7.3) * 4.99)];
		emission += neon * band * 2.6 * night;
		albedo = mix(albedo, vec3(0.05), band);
	}
	if (cls == 4) {
		// Bildschirm: Koordinate auf der Fläche aus der Objektposition (größte Normalachse)
		vec3 an = abs(n_obj);
		vec2 sp = an.x > an.z ? vec2(-opos.z * sign(n_obj.x), opos.y) : vec2(opos.x * sign(n_obj.z), opos.y);
		if (swo_screen_rect.z > 0.01 && swo_screen_rect.w > 0.01) {
			vec2 st = clamp((sp - swo_screen_rect.xy) / swo_screen_rect.zw, 0.0, 1.0);
			emission = swo_screen_ad(st, swo_screen_rect.z / swo_screen_rect.w, time, seed) * 1.5;
		} else {
			emission = swo_screen(sp, time, seed) * 1.3;
		}
		emission *= min(1.0, sign_cap / max(swo_luma(emission), 1e-4));
		albedo = vec3(0.02);
		rough = 0.15;
	}

	// ---- Spiegelung der Neon-Stadt (Glas, dunkle Fenster, Pfützen, Chrom)
	if (refl > 0.0) {
		vec3 rv = reflect(-view, N);
		vec3 rw = normalize((inv_view * vec4(rv, 0.0)).xyz);
		float fres = 0.12 + 0.88 * pow(1.0 - clamp(dot(N, view), 0.0, 1.0), 4.0);
		emission += min(swo_city_reflection(rw, wpos), vec3(1.6)) * refl * fres * reflection_strength * mix(0.4, 1.0, night);
	}

	// ---- Graffiti und Stil-Optik des Stadtteils leuchten leise (wie facade.gdshader: Sprühfarbe 0,22, Neon-Schein, Plakate)
	emission += tag.rgb * tag.a * 0.22 + style_emis;

	// ---- STADTSCHEIN (Rework): Die Stadthäuser stehen in Laternenlicht, Lichtlachen und dem Schein ihrer Nachbarn – ein
	// Original-Objekt zwischen ihnen soff ohne eigenes Licht ins Schwarz ab. Nachts hellt darum ein farbiges Eigenlicht die
	// Albedo auf: warm von der Straße (nur die unteren Meter der Wände), violetter Neon-Dunst auf allem, was nach oben
	// schaut, ein schwacher Grundschein – wie material_library.character() bei den Figuren, nur farbig und schwächer. Dazu
	// ein kühler Saum an der Silhouette, der die Form vom dunklen Boden trennt. Alles weit unter der Glow-Schwelle.
	vec3 street_glow = vec3(1.0, 0.62, 0.36) * (1.0 - smoothstep(0.5, 9.0, h_base)) * wall;
	vec3 haze_glow = vec3(0.5, 0.42, 0.95) * smoothstep(-0.3, 1.0, n_world.y);
	vec3 fill = (street_glow * 0.55 + haze_glow * 0.6 + vec3(0.38, 0.42, 0.62) * 0.45) * city_fill * night;
	float silhouette = pow(1.0 - clamp(dot(normalize(vnrm), view), 0.0, 1.0), 3.0);
	emission += clamp(albedo, 0.0, 1.0) * fill + vec3(0.32, 0.5, 0.9) * silhouette * rim_light * night * (0.25 + lum);

	s.albedo = clamp(albedo, 0.0, 1.0);
	s.roughness = rough;
	s.metallic = metal;
	s.specular = spec;
	s.emission = emission * emission_gain + s.albedo * self_light;
	s.normal = N;
	s.alpha = tex.a;
	s.base = base;
	if (swo_damage > 0.001) {
		// Schaden je Aufstellung (destruction.gd/props.gd): fleckiger Ruß, Leuchten erlischt, Bildschirm flackert und bricht
		float patch = swo_noise(opos * 1.3 + 7.0);
		float soot = smoothstep(0.3, 1.0, swo_damage) * mix(0.6, 1.0, patch);
		s.albedo = mix(s.albedo, s.albedo * 0.12 + vec3(0.02), soot);
		s.base = mix(s.base, s.base * 0.2, soot);
		s.roughness = mix(s.roughness, 1.0, soot);
		s.metallic *= 1.0 - soot;
		float lit = 1.0 - smoothstep(0.55, 0.95, swo_damage);
		if (cls == 4 && swo_damage >= 0.5) {
			float crack = 1.0 - smoothstep(0.0, 0.035, abs(swo_noise(opos * 3.1) - 0.5));
			lit *= step(0.35, fract(time * 7.3 + seed * 13.0 + patch)) * (1.0 - crack);
			s.albedo = mix(s.albedo, vec3(0.5), crack * 0.6);
		}
		s.emission *= lit;
	}
	return s;
}
