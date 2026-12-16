// loading_globe.gdshader – RAUM UND HOLO-WELTKUGEL DES LADESCHIRMS (scripts/ui/loading/loading_view.gd, Nutzerwunsch
// 2026-10-05: „das Laden 'INITIATING DRONE CONNECTION' muss optisch passen“). EIN Rechteck über den ganzen Schirm:
// violetter Raum mit Sternen, die Kugel (Stadtlichter, Küsten, Breiten-/Längengitter, Atmosphärenrand), Fadenkreuz-
// Ringe, eine Umlaufbahn mit Satellit, der Uplink-Strahl zur Missionsstadt und deren Zielmarke. Am Ende öffnet sich von
// der Kugelmitte aus eine Blende ins Spiel (iris).
//
// WARUM ALLES IN EINEM SHADER: Der Stadtbau blockiert den Hauptfaden immer wieder sekundenlang, und in der Zeit wird
// gar nicht gezeichnet. Was hier läuft (Satellit, Abtastband, Funkeln, Puls), hängt nur an TIME und steht nach jeder
// Pause einfach an der richtigen Stelle – es gibt keinen halben Zwischenstand, der eingefroren hässlich aussähe. Die
// Drehung der Kugel kommt als Uniform (spin) aus der Uhr von loading_view.gd: Sie muss über den Wechsel von der
// Kamerafahrt des Menüs (launch_sequence.gd) zum Ladeschirm genau weiterlaufen, und TIME kennt GDScript nicht.
//
// KARTE (assets/ui/globe/globe_holo.png, gebacken von source/bake_globe.py): R Küste, G Land, B Stadtlichter,
// equirektangulär, u = (lon + 180) / 360. Die Glühkante holt sich der Shader aus den Mipmaps (textureLod), die scharfe
// Linie mit textureGrad: An der Datumsgrenze springt u von 1 auf 0 – mit den Ableitungen von u selbst nähme die GPU dort
// die kleinste Mip-Stufe, und quer über die Kugel liefe eine graue Naht.
//
// KOORDINATEN: g = Kugelradien ab Kugelmitte, y nach OBEN. Ansicht = Rx(tilt) * Ry(spin) * Welt; die Welt zählt wie
// WorldCities.direction (lon 0 bei −Z, Norden +Y). Kamera auf +Z.
//
// ZOOM INS SPIEL (Nutzerwunsch 2026-10-05: „nach dem Laden reinzoomen bis zur Stadt“, loading_view.set_zoom): Die Kugel
// wird dafür nicht mehr nur orthografisch gezeichnet, sondern als STRAHL GEGEN DIE EINHEITSKUGEL aus einer Kamera im
// Abstand cam_d. persp = tan(halber Sichtwinkel der Kugel) – 0 = orthografisch (das Ladebild wie bisher, Pixel für
// Pixel), > 0 = Perspektive. radius bleibt in beiden Fällen der Radius des UMRISSES in Bildpunkten, darum wechselt das
// Bild beim Umschalten nicht die Größe, nur der sichtbare Kugelausschnitt schrumpft (Annäherung). Im Sturzflug sinkt die
// Kamera bis knapp über die Oberfläche; dort sagt die Karte (5,7 Texel je Grad) nichts mehr – die Schärfe kommt dann aus
// einem prozeduralen Straßenraster um die Stadt (detail_on). Darunter blendet das echte Spiel ein (world_fade), ein
// Holo-Raster landet darauf (grid_*). Alles, was der Ladeschirm sonst zeigt, ist bei den Vorgabewerten der neuen
// Uniforms unverändert.
//
// EINE KAMERA FÜR WOLKEN UND RASTER (gcam, plane_hit): Jeder Bildpunkt wird als Strahl der Spielkamera gegen eine
// waagerechte Ebene geschnitten – Abstand zum Pivot, Neigung, Drehung und Brennweite genau wie camera_rig.set_view.
// Vor dem Übergang ist das eine gedachte Kamera in Höhe Starthöhe × h / DIVE_H1 über dem Startpivot, danach die echte
// (sie senkt, neigt und dreht sich, ihr Pivot wandert vom Kartenkern zum Trupp). Darum kleben Raster, Straßen und Wolken
// auch beim Neigen und Schwenken an der Welt (vorher: ein flaches Bildraster, das nur senkrecht von oben stimmte).
//
// WOLKEN (Nutzerwunsch 2026-10-05: „die Wolken wirken wie sepiafarbener Kartendunst“): echte Wolken in Weiß und Blaugrau,
// NICHT in Fraktionsfarbe (die gehört nur den Holo-Elementen). Drei Schichten in Vielfachen der Übergangshöhe
// (cloud_unit): hohe Faserwolken, eine dicke Decke (cloud_deck), tiefe Fetzen über der Stadt. Jede Schicht besteht aus
// mehreren Scheiben übereinander, die Dichte kommt aus EINER Bedeckungskarte je Schicht mit höhenabhängiger Schwelle
// (nur dichte Stellen reichen bis oben = gewölbte Haufen, flache Unterseite). Weil jede Scheibe aus der Kamera anders
// projiziert wird, verschieben sie sich gegeneinander (Parallaxe) – das liest sich als Volumen. Oben hell, unten
// blaugrau. Taucht die Kamera in die Decke, kommt ein kurzes Weiß (whiteout, aus loading_view nach der Höhe), unter dem
// das Spiel einblendet.
// FASERWOLKEN WEICH (Fensterlauf 2026-10-05: „flache graue Scheibe mit harter, gerader Diagonalkante“): Die Stauchung
// quer zum Wind machte das Rauschen fast eindimensional – seine Isolinien liefen als gerade Kanten über das ganze Bild,
// innen satt und flach. Jetzt großräumig verwirbelt, mit weicher Schwelle, von einer runden Bedeckung in Flecken
// zerteilt und früher ausgeblendet, bevor sie riesig vergrößert vor der Kamera stehen.
// WOLKENINNERES (cloud_interior; vorher flaches Blaugrau, durch das die Spielwelt samt Schildern schon durchschien):
// Scheiben in festen Welthöhen unter der Kamera wachsen beim Durchfliegen und sind vorbei, wenn sie durchstoßen werden
// (Parallaxe), darunter ein Grundton, der GANZ deckt. Der Wechsel zur echten Stadt fällt komplett in dieses Innere; erst
// dann reißt die Decke auf (deck_open) – als Schwelle über einer weltfesten Bedeckung: dünne Stellen zuerst, die Löcher
// wachsen mit leuchtendem Rand, statt dass das Weiß gleichmäßig verblasst.
//
// LEBEN ÜBER DER KUGEL (Nutzerwunsch 2026-10-06: „der Zoom vom Ladeplaneten auf den Planeten selbst ist so leer, da
// fehlen Partikel“, life_on, nur im Zoom): Polarlicht in Fraktionsfarbe an den Polen und als Vorhänge über dem Rand,
// Dunstteilchen, die langsam um den Kugelrand ziehen, Lichtteilchen, die über den Stadtlichtern aufsteigen (echte
// 3D-Lage durch dieselbe Kamera projiziert – aus der Nähe steigen sie auf die Kamera zu und wachsen), Datenfunken, die
// über Land und an den Küsten auf die Missionsstadt zulaufen. Klein und gedämpft, damit das Einrasten frei bleibt; jeder
// Teil blendet nach der Höhe (life_h) aus, sobald er nichts mehr zeigt. Der Staub, der an der Kamera vorbeirast, ist ein
// eigenes Rechteck darüber (loading_dust.gdshader).
//
// AUGENSCHMAUS (Nutzerwunsch 2026-10-06: „mach das Reinzoomen noch krass aufwendiger, das muss ein Augenschmaus sein“ –
// Drehbuch ORBITAL INSERTION, loading_view.gd). Neu, alles hinter Uniforms, deren Vorgabe AUS ist (Ladebild und
// Kamerafahrt des Menüs bleiben Pixel für Pixel wie vorher), und jeder Teil hinter einem Zweig auf einer Uniform (für alle
// Bildpunkte gleich – wer nicht dran ist, kostet nichts):
//   DREI SATELLITEN (sat_mode 1) feuern nacheinander je einen Uplink zur Stadt (link_k wächst, Funke an der Spitze, beim
//   Aufschlag Funke und enger Ring – link_land); die Zielmarke zieht beim Herumreißen einen Lichtschweif (city_trail);
//   drei Fangringe schnappen beim Einrasten nach innen (lock_rings).
//   HIMMELSKUGEL (sky_k): statt Sternen je Bildzelle echte Richtungen (Oktaeder-Zellen in drei Größen, Milchstraße als
//   Rauschband längs eines Großkreises) – sie drehen mit dem Rollen und bleiben im Sturzflug stehen, während die Kugel
//   wächst: Tiefe statt Kulisse.
//   SCHÄRFEVERLAGERUNG (defocus): Kugel weich, solange der Held-Satellit vorn scharf ist.
//   SONNE UND ATMOSPHÄRE (sun_on): Sonne fest im Blickraum (sun_view), Atmosphärenschale analytisch über den Stoßparameter
//   des Strahls (Rayleigh-Blau auf der Sonnenseite, Mie-Keule Henyey-Greenstein g 0,76 im Gegenlicht, rot-orange
//   Grundschicht, Violett nach außen, grün-cyanes Nachtleuchten), Perle des DIAMANTRINGS (bead). Alles NEUTRAL – nie in
//   Fraktionsfarbe (Sepia-Klage); Sternchen, Streifen und Schleier der Sonne macht die Linse (loading_lens.gdshader).
//   NACHTSEITE (bloom_k): Stadtlichter blühen über drei Mip-Stufen in Natriumorange, über der Zielstadt eine Lichtglocke
//   (dome_k) mit zwei Ping-Ringen in Fraktionsfarbe (ping).
//   GEWITTER (bolt, bolt_pts, bolt_core): der Blitz erhellt die Decke von innen (Unterseiten hell, Oberseiten kaum), sein
//   geknickter Kanal scheint durch dünne Stellen; under_glow lässt Stadtschein magenta/orange durch die Lücken bluten.
//   WOLKENTUNNEL (cloud_interior): dunkles Blaugrau mit hellen Rändern, Schlieren rasen radial nach außen
//   (tunnel_travel), ein Blitz in der Decke erhellt die Wände (deck_flash) – vorher die schwächste Stelle: flaches Grau.
//   Alle Scheiben prüfen jetzt, ob ihre Ebene vor der Kamera liegt (plane_hit, Strahlparameter > 0) – das war die harte
//   Diagonalnaht über den Wolken.
shader_type canvas_item;

uniform sampler2D globe_map : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float map_on = 1.0;             // 0 = Karte fehlt: nur Gitter
uniform vec2 rect_size = vec2(1152.0, 648.0);
uniform vec2 center = vec2(426.0, 376.0);
uniform float radius = 166.0;
uniform vec4 tint : source_color = vec4(0.3, 0.95, 1.0, 1.0);
uniform float spin = 0.0;               // Drehung um die Polachse (rad)
uniform float tilt = 0.3;               // Nordpol zum Betrachter geneigt (rad)
uniform vec3 city_dir = vec3(0.0, 0.0, -1.0);
uniform float city_on = 0.0;            // Zielmarke und Strahl 0..1
uniform float lock_t = 10.0;            // Sekunden seit dem Aufschalten (Fangring zieht sich zusammen)
uniform float iris = 0.0;               // Aufdecken: Lochradius in Kugelradien (0 = zu)
uniform float flash = 0.0;              // Aufhellen zu Beginn des Aufdeckens

// --- Zoom ins Spiel (loading_view.set_zoom) ---------------------------------------------------------------------------
uniform float persp = 0.0;              // tan(halber Sichtwinkel der Kugel); 0 = orthografisch
uniform float roll = 0.0;               // Kamera rollt: Bild dreht im Uhrzeigersinn (rad)
uniform float ui_fade = 1.0;            // Umlaufbahn, Satellit, Fadenkreuz-Ringe, Abtastband
uniform float mark_fade = 1.0;          // Zielmarke und Strahl
uniform float zoom_lock = -1.0;         // Sekunden seit dem Einrasten im Zoom (< 0 = keins): Stoßring
uniform float atmo = 1.0;               // Atmosphärenrand, wächst beim Anflug
uniform float haze = 0.0;               // Dunstschleier über der Oberfläche 0..1
uniform float detail_on = 0.0;          // prozedurales Straßenraster um die Stadt 0..1
uniform vec3 city_east = vec3(-1.0, 0.0, 0.0);
uniform vec3 city_north = vec3(0.0, 1.0, 0.0);
uniform float cloud_on = 0.0;
uniform float world_fade = 0.0;         // 1 = Kugel und Raum weg, das Spiel dahinter ist zu sehen
// Kamera über der Stadt (siehe Kopf): Abstand zum Pivot (m), Neigung (rad, π/2 = senkrecht), Drehung (rad, wie
// camera_rig.rotation.y), Brennweite (px)
uniform vec4 gcam = vec4(210.0, 1.553, 0.0, 600.0);
uniform vec2 gpivot = vec2(0.0);        // Pivot in Weltmetern (x, z)
uniform float gplane = 0.0;             // Boden relativ zum Pivot (m, = −pivot_height)
uniform float cloud_unit = 210.0;       // Kamerahöhe am Übergang (m) – Einheit der Wolkenhöhen
uniform vec2 cloud_deck = vec2(1.03, 1.77);   // Unter- und Oberkante der Wolkendecke (× cloud_unit)
uniform float whiteout = 0.0;           // Kamera taucht in die Decke 0..1 (1 = Inneres deckt ganz)
uniform float deck_open = 0.0;          // die Decke reißt unten auf 0..1 (1 = durch)
uniform float life_on = 0.0;            // Leben über der Kugel (siehe Kopf) 0..1
uniform float life_h = 3.0;             // Kamerahöhe über der Oberfläche (Kugelradien) – blendet dessen Teile
uniform float grid_on = 0.0;            // Holo-Raster auf dem Boden
uniform float grid_lift = 0.0;          // Raster schwebt so hoch über dem Boden (Landung, m)
uniform float grid_cell = 16.5;         // Rasterzelle (m)
uniform vec2 grid_origin = vec2(33.0);  // Rasterlinien kreuzen hier (Weltmeter); jede vierte = Straßenmitte
// 0 = Blockraster der Rasterstadt. 1 = FREIE KARTE: Dort gibt es kein 66-m-Raster, das Raster läge neben den Straßen
// (Fensterlauf dead_end) – es bleibt nur blass und neutral, hell gezeichnet werden die echten Straßen (Bordsteine,
// Mittellinie, Fahrbahn), die Häuser und der Rand des Spielfelds.
uniform int road_mode = 0;
// Zeile 0: Strecken der Mittellinien (a.xz, b.xz), Zeile 1: halbe Fahrbahnbreite, Zeile 2: Häuser (min.xz, max.xz) –
// als Datentextur, weil Uniform-Felder je nach Treiber/Version andere Variant-Typen wollen
uniform sampler2D road_data : filter_nearest, repeat_disable;
uniform int road_n = 0;
uniform int house_n = 0;
uniform vec4 field_box = vec4(0.0);     // Spielfeld (min.xz, max.xz); z ≤ x = keins
uniform float grid_wave = 0.0;          // Radius der Landewelle in Bildpunkten (grid_wave_m ≤ 0)
// Landewelle in WELTMETERN um den Trupp (> 0): dieselbe Welle wie das Ausfahren der Drahthäuser (city_scan_wire.gd) –
// beide laufen mit SCAN_SPEED vom Trupp aus und lesen sich als EIN Scan
uniform float grid_wave_m = 0.0;
uniform vec2 grid_wave_at = vec2(0.0);  // Ursprung der Welle (Welt x, z)
uniform float reticle = 80.0;           // halbe Kantenlänge der Zielklammern (px)
uniform vec2 reticle_at = vec2(0.0);    // ihre Mitte: der Trupp im Bild (px ab Bildmitte, y nach oben)

// --- Augenschmaus (siehe Kopf) – Vorgaben = aus ------------------------------------------------------------------------
uniform int sat_mode = 0;               // 0 = Ladebild (ein Satellit, Strahl ganz), 1 = Zoom: drei Satelliten mit Uplinks
uniform vec3 link_k = vec3(0.0);        // Uplink i ist so weit vom Satelliten zur Stadt gewachsen 0..1
uniform vec3 link_land = vec3(0.0);     // Aufschlag des Uplinks i: Funke und enger Ring an der Stadt 0..1
uniform float sat_in = 1.0;             // Satelliten 2 und 3 blenden ein
uniform vec2 city_trail = vec2(0.0);    // wo die Zielmarke eben noch stand (Kugelkoordinaten dieses Bildes)
uniform float trail_k = 0.0;            // Lichtschweif der Zielmarke 0..1
uniform float lock_rings = -1.0;        // Sekunden seit dem Einrasten (< 0 = keine): drei Fangringe schnappen nach innen
uniform float sky_k = 0.0;              // Himmelskugel statt Bildpunkt-Sterne 0..1
uniform float sky_focal = 1000.0;       // Brennweite der Himmelskugel (px)
uniform float defocus = 0.0;            // Kugel unscharf 0..1 (Schärfe liegt auf dem Held-Satelliten)
uniform float sun_on = 0.0;             // Sonne, Atmosphärenschale, Streuung 0..1
uniform vec3 sun_view = vec3(0.41, 0.19, -0.89);   // Richtung zur Sonne im Blickraum (vor dem Rollen)
uniform vec3 sun_col = vec3(1.0, 0.97, 0.92);       // Farbe der Sonne (rötet sich durch die Schale)
uniform float sun_vis = 1.0;            // Sonne vor dem Rand 0..1 (0 = verdeckt)
uniform float bead = 0.0;               // Diamantring: Perle am Rand 0..1
uniform float bloom_k = 0.0;            // Nachtseite: Stadtlichter blühen (drei Mip-Stufen, Natrium) 0..1
uniform float dome_k = 0.0;             // Lichtglocke über der Zielstadt 0..1
uniform vec2 ping = vec2(-1.0);         // Sekunden seit den zwei Ping-Ringen (< 0 = noch nicht)
uniform vec4 bolt = vec4(0.0);          // Blitz in der Decke: xy Welt (m), z Stärke, w Radius (m)
uniform vec2 bolt_pts[9];               // sein Kanal im Bild (px ab Bildmitte, y nach oben)
uniform float bolt_core = 0.0;          // Kanal sichtbar 0..1
uniform float under_glow = 0.0;         // Stadtschein unter der Decke 0..1
uniform float tunnel_travel = 0.0;      // Weg der Tunnelschlieren
uniform float deck_flash = 0.0;         // Blitz in der Decke (Tunnelwände) 0..1

const float RING_A = 1.46;              // Umlaufbahn: große Halbachse …
const float RING_FLAT = 0.24;           // … und wie flach sie von oben gesehen wirkt
const float RING_ROLL = -0.22;          // Neigung der Bahn im Bild
const float CITY_R = 0.014;             // Ausdehnung der Lichter um die Stadt (rad)
const float STREET_CELL = 0.0024;       // gröbste Stufe des Straßenrasters (rad), jede weitere ein Viertel davon
const int MAX_ROADS = 128;              // Breite von road_data (loading_view.MAX_ROAD_SEGS)
const int MAX_HOUSES = 64;
// Wolkenfarben: Oberseite im Mondlicht, Schattenseite – bewusst ohne tint (das Innere der Decke: cloud_interior)
const vec3 CLOUD_TOP = vec3(0.78, 0.83, 0.93);
const vec3 CLOUD_SHADE = vec3(0.15, 0.18, 0.26);
const vec3 CITY_GLOW = vec3(1.0, 0.45, 0.7) * 0.25;   // Stadtschein von unten (magenta/orange, nie Fraktionsfarbe)
const vec3 BOLT_COL = vec3(0.70, 0.80, 1.0) * 2.2;     // Blitzlicht in der Wolke
// Atmosphäre (NEUTRAL): Grundschicht, Rayleigh-Blau, Violett nach außen, Nachtleuchten
const vec3 ATM_LOW = vec3(1.0, 0.42, 0.16);
const vec3 ATM_BLUE = vec3(0.30, 0.55, 1.0);
const vec3 ATM_VIOLET = vec3(0.42, 0.28, 0.85);
const vec3 AIRGLOW = vec3(0.35, 1.0, 0.65);
const float ATM_H = 0.008;              // Skalenhöhe der Schale (Kugelradien)
const float MIE_G = 0.76;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 rot_x(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x, v.y * c - v.z * s, v.y * s + v.z * c);
}

vec3 rot_y(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
}

vec2 rot2(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

// Komponente i eines Vektors – ohne dynamische Indizierung von Vektoren (nicht jede Shader-Sprache erlaubt sie)
float pick3(vec3 v, int i) {
	return i == 0 ? v.x : (i == 1 ? v.y : v.z);
}

float pick2(vec2 v, int i) {
	return i == 0 ? v.x : v.y;
}

// Gitterlinie bei jeder ganzen Zahl von x, einen Bildpunkt breit, kantengeglättet
float grid_line(float x, float width) {
	float w = max(fwidth(x), 1e-5) * width;
	float d = abs(fract(x - 0.5) - 0.5);
	return 1.0 - smoothstep(0.0, w, d);
}

// Ringlinie bei Radius rad (in Kugelradien), pw = ein Bildpunkt
float ring_at(float r, float rad, float pw, float width) {
	return 1.0 - smoothstep(pw * width * 0.5, pw * width * 1.5, abs(r - rad));
}

// Abstand des Punkts p zur Strecke a–b
float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h);
}

// Wertrauschen (Wolken, Polarlicht) – billig genug für drei Schichten über den ganzen Schirm
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Dasselbe, in x mit der Periode per (ganze Zahl) – für Winkelkoordinaten ohne Naht bei ±π
float vnoise_px(vec2 x, float per) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float i0 = mod(i.x, per);
	float i1 = mod(i.x + 1.0, per);
	float a = hash12(vec2(i0, i.y));
	float b = hash12(vec2(i1, i.y));
	float c = hash12(vec2(i0, i.y + 1.0));
	float d = hash12(vec2(i1, i.y + 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// n Oktaven davon (Wolken: aus der Nähe bliebe ein 4-Oktaven-Ballen nur ein weicher Fleck ohne Ränder)
float fbm_n(vec2 x, int n) {
	float v = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int i = 0; i < 7; i++) {
		if (i >= n) {
			break;
		}
		v += amp * vnoise(x);
		norm += amp;
		x = rot2(x, 0.62) * 2.07 + vec2(3.1, 1.7);
		amp *= 0.5;
	}
	return v / norm;
}

// Strahl der Kamera (gcam, gpivot) durch den Bildpunkt sp (px ab Bildmitte, y nach oben) gegen die waagerechte Ebene in
// Höhe y über dem Pivot -> (Welt x, Welt z, Strahlparameter; ≤ 0 = Ebene liegt hinter der Kamera). Dieselbe Geometrie
// wie camera_rig: Kamera im Abstand gcam.x hinter dem Pivot, um gcam.y nach unten geneigt, Pivot um gcam.z gedreht.
vec3 plane_hit(vec2 sp, float y) {
	float cp = cos(gcam.y);
	float sn = sin(gcam.y);
	vec3 dir = vec3(sp.x, sp.y * cp - gcam.w * sn, -sp.y * sn - gcam.w * cp);
	vec3 cam = vec3(0.0, sn, cp) * gcam.x;
	float t = (y - cam.y) / min(dir.y, -1e-4);
	vec2 r = cam.xz + dir.xz * t;
	float cy = cos(gcam.z);
	float sy = sin(gcam.z);
	return vec3(vec2(r.x * cy + r.y * sy, -r.x * sy + r.y * cy) + gpivot, t);
}

// Oktaeder-Abbildung einer Richtung auf das Quadrat [-1, 1]² (Himmelskugel). Gespiegelt, damit die Blickachse (−z) in
// der Mitte liegt – dort ist die Abbildung am gleichmäßigsten; die Faltnähte liegen hinter der Kamera.
vec2 oct_enc(vec3 n) {
	n = vec3(n.x, n.y, -n.z);
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	if (n.z < 0.0) {
		vec2 s = vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
		return (1.0 - abs(n.yx)) * s;
	}
	return n.xy;
}

vec3 oct_dec(vec2 o) {
	vec3 n = vec3(o, 1.0 - abs(o.x) - abs(o.y));
	float t = max(-n.z, 0.0);
	n.x += n.x >= 0.0 ? -t : t;
	n.y += n.y >= 0.0 ? -t : t;
	n = normalize(n);
	return vec3(n.x, n.y, -n.z);
}

// HIMMELSKUGEL (siehe Kopf): drei Größenklassen, je Zelle höchstens ein Stern im inneren Teil der Zelle (er reicht nie
// über ihren Rand – eine Zelle je Klasse genügt), dazu eine schwache violette Milchstraße. rd = Blickrichtung,
// pxr = Bogenmaß je Bildpunkt.
vec3 star_field(vec3 rd, float pxr) {
	vec3 acc = vec3(0.0);
	vec2 o = oct_enc(rd);
	for (int l = 0; l < 3; l++) {
		float fl = float(l);
		float n = l == 0 ? 56.0 : (l == 1 ? 130.0 : 290.0);
		float chance = l == 0 ? 0.22 : (l == 1 ? 0.28 : 0.2);
		vec2 c = floor((o * 0.5 + 0.5) * n);
		float h = hash12(c + fl * 71.3);
		if (h > chance) {
			continue;
		}
		vec2 at = (c + 0.25 + 0.5 * vec2(hash12(c + fl * 13.7 + 3.1), hash12(c + fl * 29.3 + 7.7))) / n * 2.0 - 1.0;
		vec3 sd = oct_dec(at);
		float d = length(cross(rd, sd)) / pxr;               // Abstand in Bildpunkten
		float mag = l == 0 ? 1.0 : (l == 1 ? 0.42 : 0.2);
		float size = l == 0 ? 1.15 : (l == 1 ? 0.85 : 0.7);
		float tw = 0.72 + 0.28 * sin(TIME * (1.3 + 3.1 * h) + h * 57.0);
		vec3 sc = mix(vec3(0.70, 0.78, 1.0), vec3(1.0, 0.86, 0.72), hash12(c + fl * 5.9));
		acc += sc * mag * tw * (exp(-d * d / (size * size)) + exp(-d / (size * 4.0)) * 0.08 * (1.0 - fl * 0.4));
	}
	// Milchstraße: Band um einen festen Großkreis, Rauschen in den Koordinaten der Bandebene (keine Naht)
	vec3 nb = normalize(vec3(0.52, 0.80, -0.30));
	vec3 e1 = normalize(cross(nb, vec3(0.0, 0.0, 1.0)));
	vec3 e2 = cross(nb, e1);
	float off = dot(rd, nb);
	float band = exp(-off * off / 0.018);
	if (band > 0.01) {
		vec2 q = vec2(dot(rd, e1), dot(rd, e2)) * 5.0 + vec2(off * 9.0, 0.0);
		float cloud = fbm_n(q, 4);
		float lanes = smoothstep(0.42, 0.62, fbm_n(q * 2.3 + 7.0, 3));
		acc += vec3(0.30, 0.20, 0.55) * band * (0.35 + cloud) * (0.45 + 0.55 * lanes) * 0.16;
		acc += vec3(0.75, 0.70, 1.0) * band * pow(cloud, 4.0) * 0.12;
	}
	return acc;
}

// Eine Wolkenschicht zwischen lo und hi (× cloud_unit über dem Boden) als n Scheiben, von oben (der Kamera am nächsten)
// nach unten vorn-nach-hinten gemischt. cover = Bedeckungsschwelle (höher = lockerer), feat = Ballengröße als Anteil der
// Oberkante, wisp 0 = Haufen, 1 = Fasern (quer zum Wind gestaucht, verwirbelt), dens = Deckkraft je Scheibe.
// Fernblende ab far: Liegt die Schicht noch tief unter der Kamera (rho nahe 1), wäre sie nur Rauschen – und die Decke
// soll die Holo-Oberfläche nicht schon zudecken, während die Fasern noch vorbeiziehen. Nahblende bis near: Unmittelbar
// vor der Kamera wäre eine Scheibe riesig vergrößert und damit ein flacher grauer Schleier – dünne Fasern und Fetzen
// sollen vorher nach außen wegrauschen (die Decke darf nah kommen, dort übernimmt das Weiß).
// LICHT: dieselbe Bedeckung ein Stück zum Mond hin abgetastet – wo sie dorthin abnimmt, liegt die beschienene Seite
// eines Ballens (hell), wo sie zunimmt, sein Schatten. Das macht aus weichen Flecken gewölbte Wolken.
// deck = 1: die Decke – nur sie bekommt Blitzlicht von innen und Stadtschein von unten (siehe Kopf).
void cloud_slab(vec2 sp, float lo, float hi, int n, float cover, float feat, float seed, float wisp, float dens,
		float near, float far, float cam_h, float deck, inout vec3 cc, inout float ca) {
	float span = feat * hi * cloud_unit;
	for (int k = 0; k < 8; k++) {
		if (k >= n) {
			break;
		}
		float hk = 1.0 - (float(k) + 0.5) / float(n);   // 1 = Oberkante
		float y = mix(lo, hi, hk) * cloud_unit;
		float rho = (cam_h - y) / max(cam_h, 1e-3);
		if (rho <= 0.0) {
			continue;   // Scheibe liegt schon über der Kamera
		}
		float vis = (1.0 - smoothstep(far - 0.24, far, rho)) * smoothstep(0.0, near, rho);
		if (vis <= 0.001) {
			continue;
		}
		vec3 hit = plane_hit(sp, gplane + y);
		if (hit.z <= 0.0) {
			continue;   // Ebene hinter der Kamera – sonst gespiegelter Unsinn (die harte Diagonalnaht über den Wolken)
		}
		vec2 q0 = rot2(hit.xy / span, seed) + vec2(seed * 3.7, seed * 1.9);
		vec2 q = q0;
		if (wisp > 0.0) {
			// Fasern (siehe Kopf): erst großräumig verbogen, dann gestaucht und fein verwirbelt – keine geraden Kanten
			q += wisp * 1.7 * (vec2(vnoise(q0 * 0.42 + 3.1), vnoise(q0 * 0.42 + 8.4)) - 0.5);
			q.x *= mix(1.0, 0.45, wisp);
			q += wisp * 0.6 * (vec2(vnoise(q * 1.9 + 3.1), vnoise(q * 1.9 + 8.4)) - 0.5);
		}
		float c = fbm_n(q, 6);
		// nur dichte Stellen reichen bis zur Oberkante (gewölbt), die Unterseite ist flacher
		float thr = cover + 0.2 * hk * hk + 0.12 * pow(1.0 - hk, 3.0);
		float d = smoothstep(thr, thr + 0.12 + 0.24 * wisp, c);
		if (wisp > 0.0) {
			// … und in Flecken zerteilt: eine runde, ungestauchte Bedeckung schneidet sie ab
			d *= mix(1.0, smoothstep(0.3, 0.72, vnoise(q0 * 0.75 + seed * 5.0)), wisp);
		}
		if (d <= 0.001) {
			continue;
		}
		float toward = fbm_n(q + vec2(0.07, 0.05), 6);
		float lit = mix(0.4, 1.0, hk) * (0.5 + 0.62 * clamp((c - toward) * 3.5 + 0.45, 0.0, 1.0));
		vec3 shade = CLOUD_SHADE;
		vec3 add = vec3(0.0);
		if (deck > 0.0) {
			// Stadtschein von unten: an den dünnen Rändern und Unterseiten der Ballen
			shade = mix(shade, CITY_GLOW, under_glow * (1.0 - d) * (1.0 - hk));
			if (bolt.z > 0.0) {
				// Blitz im Turm: Licht von innen, Unterseiten hell, Oberseiten kaum
				add = BOLT_COL * bolt.z * exp(-length(hit.xy - bolt.xy) / max(bolt.w, 1.0)) * (1.0 - 0.8 * hk);
			}
		}
		float a = d * dens * vis;
		cc += (mix(shade, CLOUD_TOP, lit) + add) * a * (1.0 - ca);
		ca += a * (1.0 - ca);
	}
}

// WOLKENINNERES = TUNNEL (siehe Kopf), Kamera in Höhe cam_h über dem Boden: vier Scheiben in festen Welthöhen (Abstand
// step_m) unter ihr, jede kommt aus der Tiefe, wächst und ist vorbei, wenn die Kamera sie durchstößt (Sichtbarkeit 0 an
// beiden Enden – der Wechsel der Zählung springt nicht). Dunkle Ballen mit hellen Rändern, darunter ein Grundton, der GANZ
// deckt, mit Schlieren, die radial nach außen rasen. wa = Deckung: Eintauchen (whiteout) und Aufreißen (deck_open) als
// Schwellen über der Bedeckung, nicht als gleichmäßiges Ausblenden.
void cloud_interior(vec2 sp, float cam_h, vec3 tc, out vec3 wc, out float wa) {
	float step_m = 0.09 * cloud_unit;
	float base_y = floor(cam_h / step_m) * step_m;
	vec3 acc = vec3(0.0);
	float aa = 0.0;
	float n_in = 0.0;
	float n_w = 0.0;
	for (int i = 0; i < 4; i++) {
		float y = base_y - float(i) * step_m;
		float u = (cam_h - y) / (4.0 * step_m);          // 0 = an der Kamera, 1 = tief unten
		float vis = smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.72, 1.0, u));
		float sid = floor(y / step_m + 0.5);
		vec3 hit = plane_hit(sp, gplane + y);
		vec2 q = rot2(hit.xy / (0.1 * cloud_unit), sid * 1.7) + vec2(sid * 3.1, sid * 1.3);
		float n = fbm_n(q, 5);
		n_in += n * vis;
		n_w += vis;
		// dunkle Ballen, ihre Ränder hell (Gegenlicht) – kein flaches Grau mehr
		float lit = smoothstep(0.32, 0.78, n);
		float edge = smoothstep(0.40, 0.52, n) * (1.0 - smoothstep(0.52, 0.70, n));
		vec3 c = mix(vec3(0.24, 0.28, 0.40), vec3(0.50, 0.56, 0.70), lit) + vec3(0.62, 0.70, 0.90) * edge * 0.85;
		c += vec3(0.60, 0.70, 1.0) * deck_flash * (0.45 + 1.2 * edge);
		float a = vis * smoothstep(0.28, 0.72, n) * 0.7;
		acc += c * a * (1.0 - aa);
		aa += a * (1.0 - aa);
	}
	n_in = n_w > 0.01 ? n_in / n_w : 0.5;
	// Grundton: dunkles Blaugrau, radiale Schlieren rasen nach außen (Winkel periodisch, keine Naht), aus der Tiefe ein
	// warmer Schimmer der Stadt
	float rr = length(sp) / rect_size.y;
	float ang = atan(sp.y, sp.x);
	float lr = log(rr + 0.04);
	float sk = vnoise_px(vec2(ang / TAU * 150.0, lr * 2.2 - tunnel_travel * 0.9), 150.0);
	float sk2 = vnoise_px(vec2(ang / TAU * 64.0 + 11.0, lr * 1.4 - tunnel_travel * 0.6), 64.0);
	float streak = pow(sk, 4.0) * 1.3 + pow(sk2, 3.0) * 0.5;
	vec3 base = mix(vec3(0.30, 0.34, 0.47), vec3(0.42, 0.47, 0.62), smoothstep(0.25, 0.75, n_in));
	base += vec3(0.55, 0.62, 0.85) * streak * smoothstep(0.08, 0.5, rr) * 0.55;
	base += (vec3(0.9, 0.48, 0.66) * 0.14 * under_glow + tc * 0.03) * exp(-rr * rr / 0.05);
	base += vec3(0.55, 0.65, 1.0) * deck_flash * 0.35;
	wc = acc + base * (1.0 - aa);
	// Aufreißen: weltfeste Bedeckung UNTER der Decke (bleibt auf dem Weg nach unten stets unter der Kamera). Die Kante
	// ist SCHARF und ausgefranst (feines Rauschen dazu), innen ein heller Saum – eine weiche Schwelle über dem großen,
	// langsamen Rauschen ließ das Spiel als grauen Schleier weit über die Löcher hinaus durchscheinen (Lauf 2026-10-06)
	vec3 oh = plane_hit(sp, gplane + (cloud_deck.x - 0.35) * cloud_unit);
	vec2 oq = rot2(oh.xy / (0.32 * cloud_unit), 0.7) + vec2(4.0, 1.5);
	float nm = fbm_n(oq, 4) + (vnoise(oq * 9.0) - 0.5) * 0.07;
	float o = mix(-0.25, 1.25, deck_open);
	float keep = smoothstep(o - 0.025, o + 0.025, nm);
	float rim = exp(-max(nm - o, 0.0) / 0.035) * keep * step(0.001, deck_open);
	// glühender Rand des Risses: weiß mit einem Hauch Violett
	wc = mix(wc, vec3(0.96, 0.92, 1.0), rim * 0.75);
	float oi = mix(1.25, -0.25, whiteout);
	float enter = smoothstep(oi - 0.16, oi + 0.16, n_in);
	wa = enter * keep;
}

// Polarlicht an der Weltrichtung w: welliges Band um 67° Breite, Vorhänge flackern quer dazu. Die Länge geht als Kreis
// ins Rauschen ein – an der Datumsgrenze gäbe es sonst eine Naht.
float aurora_at(vec3 w) {
	float latd = degrees(asin(clamp(w.y, -1.0, 1.0)));
	vec2 ring = w.xz / max(length(w.xz), 1e-4);
	float edge = 66.0 + 10.0 * (vnoise(ring * 2.2 + vec2(TIME * 0.06, 3.0)) - 0.5);
	float band = exp(-pow((abs(latd) - edge) / 3.6, 2.0));
	float rays = 0.3 + 0.7 * vnoise(ring * 60.0 + vec2(TIME * 0.45, w.y * 4.0));
	return band * rays;
}

// Dunstteilchen am Kugelrand: drei Ringe knapp innen und außerhalb des Umrisses, die Teilchen ziehen langsam um die
// Kugel, die Ringe gegeneinander (Tiefe). g = Kugelradien, pw = ein Bildpunkt darin.
float limb_motes(vec2 g, float pw) {
	float ang = atan(g.y, g.x);
	float acc = 0.0;
	for (int b = 0; b < 3; b++) {
		float fb = float(b);
		float n = 150.0 + fb * 45.0;
		float drift = TIME * (0.012 + 0.007 * fb) * (b == 1 ? -1.0 : 1.0);
		float sec = (ang - drift) / TAU * n;
		float k0 = floor(sec);
		for (int c = 0; c < 2; c++) {
			float k = k0 + (c == 0 ? 0.0 : (sec - k0 < 0.5 ? -1.0 : 1.0));
			float kk = mod(k, n);
			float h1 = hash12(vec2(kk, fb * 31.7 + 5.0));
			if (h1 > 0.55) {
				continue;
			}
			float h2 = hash12(vec2(kk, fb * 31.7 + 9.0));
			float a = (k + 0.2 + 0.6 * h2) / n * TAU + drift;
			float rr = 0.975 + 0.055 * fb + 0.05 * hash12(vec2(kk, fb * 31.7 + 13.0));
			float d = length(g - vec2(cos(a), sin(a)) * rr) / pw;
			float tw = 0.45 + 0.55 * sin(TIME * (0.8 + 2.2 * h2) + h1 * 40.0);
			acc += exp(-d * d * 0.7) * max(tw, 0.0) * (1.0 - smoothstep(1.06, 1.16, rr));
		}
	}
	return acc;
}

// Lichtteilchen über den Stadtlichtern (siehe Kopf): zwei Zellgrößen (je ein Viertel), je Zelle höchstens ein Teilchen,
// Wahrscheinlichkeit = Lichtdichte der Karte dort. Geprüft werden die vier Zellen um den Punkt unter dem Bildpunkt; ein
// Teilchen steigt höchstens eine halbe Zelle und bleibt so in der Suche. Es wird über seine 3D-Lage projiziert (wie die
// Kugel, cam_d/persp) und blendet aus, wenn es aus der Nähe zu groß würde.
float light_motes(vec3 w, vec2 g, float pw, float cam_d) {
	float lat = asin(clamp(w.y, -1.0, 1.0));
	float lon = atan(-w.x, -w.z);
	float acc = 0.0;
	float cell = 0.024;
	for (int i = 0; i < 2; i++) {
		vec2 cq = vec2(lon, lat) / cell;
		vec2 b = floor(cq);
		vec2 f = cq - b;
		vec2 o = vec2(f.x < 0.5 ? -1.0 : 1.0, f.y < 0.5 ? -1.0 : 1.0);
		for (int j = 0; j < 4; j++) {
			vec2 id = b + vec2(float(j & 1), float(j >> 1)) * o;
			float h1 = hash12(id + float(i) * 57.0);
			vec2 cl = (id + 0.2 + 0.6 * vec2(hash12(id + 3.7), hash12(id + 9.1))) * cell;
			float lights = textureLod(globe_map, vec2(cl.x / TAU + 0.5, 0.5 - cl.y / PI), 3.0 - 2.0 * float(i)).b;
			if (h1 > lights * 2.4 * map_on) {
				continue;
			}
			float ph = fract(TIME * (0.16 + 0.12 * hash12(id + 5.3)) + h1 * 7.0);
			vec3 base = vec3(-sin(cl.x) * cos(cl.y), sin(cl.y), -cos(cl.x) * cos(cl.y));
			vec3 v = rot_x(rot_y(base * (1.0 + ph * cell * 0.45), spin), tilt);
			if (v.z <= 0.05) {
				continue;
			}
			float k = persp < 1e-4 ? 1.0 : 1.0 / (max(cam_d - v.z, 1e-4) * persp);
			float sz = max(cell * 0.09 * k / pw, 0.6);
			float d = length(g - v.xy * k) / pw;
			acc += (exp(-d * d / (sz * sz)) + exp(-d / (sz * 3.0)) * 0.12) * sin(ph * PI)
				* (1.0 - smoothstep(6.0, 14.0, sz)) * smoothstep(0.05, 0.3, v.z);
		}
		cell *= 0.25;
	}
	return acc;
}

// Datenfunken zur Missionsstadt (siehe Kopf): Bahnen auf Peilungen um die Stadt, je Bahn Funken mit Schweif, die auf
// die Stadt zulaufen – über Land und Lichtern hell, über See nur ein Hauch; auf den Küsten laufen Pulse mit.
float streams(vec3 w, vec4 m, vec4 g1) {
	vec3 loc = vec3(dot(w, city_east), dot(w, city_north), dot(w, city_dir));
	float d = atan(length(loc.xy), loc.z);              // Winkelabstand zur Stadt (rad)
	float brg = atan(loc.y, loc.x);
	float dw = max(fwidth(d), 1e-6);                     // rad je Bildpunkt
	float n = 48.0;
	float sec = brg / TAU * n;
	float k = floor(sec);
	float kk = mod(k, n);
	float hk = hash12(vec2(kk, 3.3));
	float lane = (k + 0.5 + (hk - 0.5) * 0.5) / n * TAU;
	float perp = abs(sin(brg - lane)) * sin(d) / dw;
	// Funken im Abstand 0,05 rad; f = 0 ist der Kopf (stadtnah), dahinter der Schweif
	float u = d / 0.05 + TIME * (0.7 + 0.7 * hk) + hk * 13.0;
	float f = fract(u);
	float on = step(hash12(vec2(kk, floor(u))), 0.42);
	float head = exp(-pow(f * 0.05 / (dw * 1.6), 2.0)) + exp(-pow((1.0 - f) * 0.05 / (dw * 1.2), 2.0));
	float spark = exp(-perp * perp * 0.6) * (exp(-f * 0.05 / 0.009) * 0.7 + head) * on;
	float land = clamp(m.g * 0.8 + g1.r * 1.5 + g1.b * 1.2, 0.12, 1.0);
	float pulse = pow(0.5 + 0.5 * cos(TAU * (d / 0.025 + TIME * 0.9)), 10.0);
	float coast = (m.r + g1.r * 0.6) * pulse;
	return (spark * land + coast * 0.9) * smoothstep(0.004, 0.03, d) * (1.0 - smoothstep(0.35, 0.7, d));
}

void fragment() {
	vec4 inc = COLOR;   // darin stecken modulate (Einblenden der Übergabe) und die Farbe des Rechtecks
	vec2 p = UV * rect_size;
	vec2 g = (p - center) / radius;
	g.y = -g.y;
	g = rot2(g, roll);   // Kamera rollt: die Szene wird gedreht abgetastet, das Bild dreht im Uhrzeigersinn
	float pw = max(fwidth(g.x), 1e-7);
	float r = length(g);
	vec3 tc = tint.rgb;
	vec3 white = vec3(1.0);
	vec3 hot = mix(tc, white, 0.5);
	// Schärfeverlagerung: Linien breiter, Karte aus gröberen Mip-Stufen (siehe Kopf)
	float aa = 1.0 + 6.0 * defocus;

	// --- Raum: violetter Verlauf, Vignette, Sterne, Hof hinter der Kugel ---------------------------------------
	float far = length((p - center) / rect_size.y);
	vec3 col = mix(vec3(0.062, 0.034, 0.130), vec3(0.015, 0.009, 0.042), smoothstep(0.05, 0.95, far));
	col *= 1.0 - 0.35 * smoothstep(0.6, 1.5, length(UV * 2.0 - 1.0));
	vec2 cell = floor(p / 5.0);
	float h = hash12(cell);
	if (h > 0.985) {
		vec2 off = vec2(hash12(cell + 17.3), hash12(cell + 41.7)) - 0.5;
		float d = length(fract(p / 5.0) - 0.5 - off * 0.6);
		float twinkle = 0.55 + 0.45 * sin(TIME * (0.7 + h * 2.3) + h * 61.0);
		col += mix(vec3(0.66, 0.53, 0.99), white, h) * (1.0 - smoothstep(0.0, 0.28, d)) * twinkle * 0.5
			* (h - 0.985) / 0.015 * (1.0 - sky_k);
	}
	// Himmelskugel (siehe Kopf): Richtung je Bildpunkt um die Bildmitte, mit dem Rollen gedreht
	vec2 sp_c = vec2(p.x - rect_size.x * 0.5, rect_size.y * 0.5 - p.y);
	if (sky_k > 0.001) {
		vec3 rd_sky = normalize(vec3(rot2(sp_c, roll) / sky_focal, -1.0));
		col += star_field(rd_sky, 1.0 / sky_focal) * sky_k;
	}
	float out_r = max(r - 1.0, 0.0);
	col += tc * 0.10 * exp(-out_r * 2.2) * step(1.0, r) * (1.0 - 0.6 * sun_on);

	// --- Kugel: Strahl gegen die Einheitskugel (orthografisch oder aus cam_d, siehe Kopf) ------------------------
	// hit_q = Diskriminante; am Rand auf 0,001 gehalten (wie früher r ≤ 0,9995), sonst kippen dort die Ableitungen
	vec3 ro;
	vec3 rd;
	float hit_q;
	float cam_d = 1e6;
	if (persp < 1e-4) {
		ro = vec3(g, 2.0);
		rd = vec3(0.0, 0.0, -1.0);
		hit_q = 1.0 - r * r;
	} else {
		cam_d = sqrt(1.0 + 1.0 / (persp * persp));
		ro = vec3(0.0, 0.0, cam_d);
		rd = normalize(vec3(g * persp, -1.0));
		hit_q = 1.0 - cam_d * cam_d * dot(rd.xy, rd.xy);   // so statt b² − c: keine Auslöschung bei großem cam_d
	}
	// SONNE (siehe Kopf): vor der Kugel gezeichnet, die Kugel deckt sie zu – Scheibe, Hof und Rötung durch die Schale
	if (sun_on > 0.001) {
		float mu = dot(rd, normalize(sun_view));
		float ang = sqrt(max(2.0 * (1.0 - mu), 0.0));     // Winkelabstand (rad, klein)
		float spx = ang * radius / max(persp, 1e-4);      // in Bildpunkten (Brennweite = Umrissradius / persp)
		vec3 sc = sun_col * sun_vis * sun_on;
		col += sc * (1.0 - smoothstep(3.2, 4.6, spx)) * 2.4;
		col += sc * (exp(-spx / 14.0) * 0.55 + exp(-spx / 70.0) * 0.16);
	}
	float th = -dot(ro, rd) - sqrt(max(hit_q, 0.001));
	vec3 nv = normalize(ro + rd * th);
	float z = clamp(dot(nv, -rd), 0.0, 1.0);             // Blick zur Flächennormale (orthografisch = nv.z)
	vec3 w = rot_y(rot_x(nv, -tilt), -spin);
	float lat = asin(clamp(w.y, -1.0, 1.0));
	float lon = atan(-w.x, -w.z);
	vec2 muv = vec2(lon / TAU + 0.5, 0.5 - lat / PI);
	// Naht an der Datumsgrenze: je Richtung die kleinere Ableitung (die von u + 0,5 springt woanders)
	vec2 muv2 = vec2(fract(muv.x + 0.5), muv.y);
	vec2 dx = dFdx(muv);
	vec2 dy = dFdy(muv);
	vec2 dx2 = dFdx(muv2);
	vec2 dy2 = dFdy(muv2);
	dx.x = abs(dx2.x) < abs(dx.x) ? dx2.x : dx.x;
	dy.x = abs(dy2.x) < abs(dy.x) ? dy2.x : dy.x;
	float blur_k = exp2(3.0 * defocus);
	vec4 m = textureGrad(globe_map, muv, dx * blur_k, dy * blur_k) * map_on;
	vec4 g1 = textureLod(globe_map, muv, 2.5) * map_on;
	vec4 g2 = textureLod(globe_map, muv, 4.5) * map_on;

	float latd = degrees(lat);
	float lond = degrees(lon);
	float polar = 1.0 - smoothstep(66.0, 84.0, abs(latd));   // Längenlinien laufen an den Polen zusammen
	float grid = max(grid_line(latd / 15.0, 1.2 * aa), grid_line(lond / 15.0, 1.2 * aa) * polar) / mix(1.0, aa, 0.5);
	float equator = 1.0 - smoothstep(0.0, max(fwidth(latd), 1e-4) * 1.6 * aa, abs(latd));
	// Datenpunkte auf dem Land: Raster alle 2 Grad, zum Rand hin ausgeblendet (dort stauchen sie zu Moiré)
	float dots = (1.0 - smoothstep(0.17, 0.29, length(fract(vec2(lond, latd) * 0.5) - 0.5))) * smoothstep(0.12, 0.5, z);
	// Im Sturzflug wüchse ein Datenpunkt (2° Raster) zu einer bildfüllenden Scheibe – er weicht dem Straßenraster
	dots *= 1.0 - detail_on;

	vec3 gc = vec3(0.022, 0.012, 0.060) + tc * 0.035;            // See
	gc += tc * m.g * (0.075 + 0.11 * dots);                       // Land: Fläche und Datenpunkte
	gc += mix(tc, white, 0.45) * m.r * 1.15;                      // Küste, scharf …
	gc += tc * (g1.r * 0.85 + g2.r * 0.45) * 0.55;                // … und glühend
	// Stadtlichter – im Sturzflug gedämpft: aus der Nähe sind sie nur noch weiche Flecken (wirkt unscharf), die Schärfe
	// übernimmt dort das Straßenraster. NACHTSEITE (bloom_k): über drei weitere Mip-Stufen blühend, Natriumorange.
	float city_lights = m.b * 1.5 + g1.b * 0.7;
	vec3 light_col = mix(white, tc, 0.3);
	if (bloom_k > 0.001) {
		city_lights += (textureLod(globe_map, muv, 4.0).b * 0.5 + textureLod(globe_map, muv, 5.5).b * 0.35) * bloom_k
			* map_on;
		light_col = mix(light_col, mix(vec3(1.0, 0.62, 0.30), tc, 0.25), bloom_k);
	}
	gc += light_col * city_lights * (1.0 - 0.55 * detail_on);
	gc += tc * (grid * 0.16 + equator * 0.22);

	// STRASSENRASTER UM DIE STADT (Sturzflug): Die Karte ist dort nur noch ein weicher Fleck. Ebene Koordinaten um die
	// Stadt (gnomonisch, ≈ Bogenmaß), drei Stufen je ein Viertel feiner, leicht gegeneinander gedreht. Eine Stufe zeigt
	// sich erst, wenn ihre Zellen ein paar Bildpunkte groß sind (sonst Moiré); bebaut ist eine Zelle mit der
	// Wahrscheinlichkeit der Lichtdichte (Ballungsraum um die Stadt + Nachtlichter der Karte), beleuchtet ist nur ein
	// Teil der Straßen, Kreuzungen glimmen heller. detail_on ist eine Uniform – der Zweig ist für alle Pixel gleich.
	if (detail_on > 0.001) {
		vec3 loc = vec3(dot(w, city_east), dot(w, city_north), dot(w, city_dir));
		vec2 q = loc.xy / max(loc.z, 0.05);
		float qpx = max(max(fwidth(q.x), fwidth(q.y)), 1e-9);
		float sprawl = exp(-dot(q, q) / (CITY_R * CITY_R)) * step(0.0, loc.z);
		float lit_map = clamp(g1.b * 1.4 + m.b * 0.8, 0.0, 1.0);
		float dens = clamp(sprawl * 1.15 + lit_map * 0.55, 0.0, 0.95);
		float streets = 0.0;
		float cell_q = STREET_CELL;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			vec2 qq = rot2(q, 0.31 + fi * 0.47) / cell_q;
			float vis = smoothstep(4.0, 12.0, cell_q / qpx);
			float built = step(hash12(floor(qq) + fi * 17.0), dens);
			float lx = grid_line(qq.x, 1.0) * step(0.35, hash12(vec2(floor(qq.x + 0.5), fi * 5.3 + 1.0)));
			float lz = grid_line(qq.y, 1.0) * step(0.35, hash12(vec2(floor(qq.y + 0.5), fi * 5.3 + 2.0)));
			streets += (max(lx, lz) * (0.5 - 0.1 * fi) + min(lx, lz) * 0.9) * built * vis;
			cell_q *= 0.25;
		}
		vec3 street_col = mix(mix(tc, white, 0.55), mix(vec3(1.0, 0.70, 0.40), tc, 0.35), bloom_k * 0.6);
		gc += street_col * streets * detail_on * 1.7;
		gc += tc * (sprawl * 0.12 + lit_map * 0.06) * detail_on;
	}
	// LICHTGLOCKE ÜBER DER ZIELSTADT mit zwei Ping-Ringen (siehe Kopf; Ringe in Fraktionsfarbe = Holo)
	if (dome_k > 0.001) {
		vec3 loc = vec3(dot(w, city_east), dot(w, city_north), dot(w, city_dir));
		vec2 q = loc.xy / max(loc.z, 0.05);
		float qd = length(q);
		float qpx = max(max(fwidth(q.x), fwidth(q.y)), 1e-9);
		float front_c = step(0.0, loc.z);
		float dome = exp(-qd * qd / (0.0045 * 0.0045)) * 0.9 + exp(-qd / 0.011) * 0.35;
		gc += mix(vec3(1.0, 0.68, 0.40), white, 0.25) * dome * dome_k * front_c;
		for (int i = 0; i < 2; i++) {
			float pt = pick2(ping, i);
			if (pt < 0.0 || pt > 1.4) {
				continue;
			}
			float rp = mix(0.002, 0.075, 1.0 - pow(1.0 - pt / 1.4, 2.0));
			float ring = 1.0 - smoothstep(qpx * 0.8, qpx * 2.6 + rp * 0.03, abs(qd - rp));
			gc += mix(tc, white, 0.35) * ring * (1.0 - pt / 1.4) * 1.1 * front_c;
		}
	}

	gc *= 0.55 + 0.55 * clamp(dot(nv, normalize(vec3(-0.5, 0.55, 0.65))), 0.0, 1.0);
	// Abtastband läuft von oben nach unten über die Kugel (im Zoom aus – aus der Nähe wäre es eine Wand)
	float sweep = 1.25 - fract(TIME * 0.18) * 2.5;
	float band = exp(-pow((g.y - sweep) * 7.0, 2.0)) * ui_fade;
	gc += tc * band * (0.06 + 0.5 * (m.r + grid * 0.6 + m.g * 0.15));
	gc += tc * pow(1.0 - z, 2.2) * 0.6 * atmo * (1.0 - 0.45 * sun_on);   // Fresnel-Rand
	// Dunst beim Anflug: die Oberfläche versinkt etwas in Luft, bevor die Wolken kommen. DUNKEL – ein heller Schleier
	// machte alles milchig (CPU-Vorschau: beiger Brei) – und NEUTRAL nachtblau: in Fraktionsfarbe (Kirche = Gold) las
	// sich der Anflug als Sepia-Karte (Fensterlauf 2026-10-05); nur ein Hauch tint bleibt, die Holo-Linien tragen sie
	gc = mix(gc, vec3(0.035, 0.045, 0.075) + tc * 0.025, haze * 0.45) + vec3(0.02, 0.026, 0.04) * haze;
	// LEBEN (siehe Kopf): Polarlicht, aufsteigende Lichtteilchen, Datenfunken zur Stadt – nur im Zoom. Der Zweig hängt an
	// einer Uniform (für alle Bildpunkte gleich), darum dürfen streams() darin Ableitungen nehmen.
	if (life_on > 0.001) {
		gc += mix(tc, white, 0.2) * aurora_at(w) * 0.4 * smoothstep(0.35, 1.0, life_h) * smoothstep(0.0, 0.3, z) * life_on;
		gc += mix(white, tc, 0.35) * light_motes(w, g, pw, cam_d) * 0.85 * life_on;
		gc += hot * streams(w, m, g1) * (1.0 - smoothstep(0.3, 0.85, detail_on)) * life_on;
	}
	gc *= 0.84 + 0.16 * sin(FRAGCOORD.y * 1.5708);                // Holo-Zeilen
	float disc = 1.0 - smoothstep(1.0 - pw * 1.5 * aa, 1.0, r);
	col = mix(col, gc, disc);
	// Atmosphäre und Randlinie
	col += tc * (exp(-out_r * 16.0) * 0.45 + exp(-out_r * 4.0) * 0.08) * (1.0 - disc) * atmo * (1.0 - 0.55 * sun_on);
	col += tc * 0.8 * ring_at(r, 1.0, pw, 1.2 * aa) / aa;
	// ATMOSPHÄRENSCHALE (siehe Kopf): Stoßparameter b des Strahls (Abstand zur Kugelmitte), Dichte fällt mit der Höhe
	// über dem Rand; Rayleigh auf der Sonnenseite, Mie-Keule im Gegenlicht, Nachtleuchten auf der dunklen Seite
	if (sun_on > 0.001) {
		vec3 sv = normalize(sun_view);
		float tca = -dot(ro, rd);
		float b = length(ro + rd * tca);
		vec3 shell_dir = normalize(ro + rd * tca);
		float above = b - 1.0;
		float up = max(above, 0.0);
		float dens = exp(-up / ATM_H) * smoothstep(-0.02, 0.0, above);
		float halo = exp(-up / 0.05) * step(0.0, above);
		float lit = smoothstep(-0.25, 0.3, dot(shell_dir, sv));
		float mu = dot(rd, sv);
		float hg = (1.0 - MIE_G * MIE_G) / pow(1.0 + MIE_G * MIE_G - 2.0 * MIE_G * mu, 1.5);
		float mie = hg * (1.0 - MIE_G) * (1.0 - MIE_G) / (1.0 + MIE_G);   // 1 genau zur Sonne
		vec3 layer = mix(ATM_LOW, ATM_BLUE, smoothstep(0.0, 0.0045, up));
		layer = mix(layer, ATM_VIOLET, smoothstep(0.009, 0.03, up));
		vec3 shell = layer * dens * (lit * 0.75 + mie * 2.6) + ATM_VIOLET * halo * (0.10 + 0.5 * mie) * (0.3 + lit);
		shell += mix(white, vec3(1.0, 0.78, 0.45), 0.5) * dens * mie * 1.6;
		float airglow = exp(-pow((b - 1.012) / 0.0022, 2.0)) * (1.0 - lit) * 0.5;
		col += (shell + AIRGLOW * airglow) * sun_on;
		// Diamantring: die Perle sitzt genau auf dem Rand, wo die Sonne verschwindet
		if (bead > 0.001) {
			float ang = sqrt(max(2.0 * (1.0 - mu), 0.0)) * radius / max(persp, 1e-4);
			col += mix(white, sun_col, 0.3) * (exp(-ang * ang / 9.0) * 3.0 + exp(-ang / 18.0) * 0.8) * bead;
		}
	}
	// Leben am Rand (siehe Kopf): Dunstteilchen und Polarlicht-Vorhänge über dem Umriss (Randrichtung = der Punkt auf dem
	// Umriss in Richtung des Bildpunkts) – blenden aus, sobald der Rand aus dem Bild ist
	if (life_on > 0.001) {
		float limb_k = smoothstep(0.2, 0.7, life_h) * life_on;
		col += mix(tc, white, 0.5) * limb_motes(g, pw) * 0.6 * limb_k;
		vec3 wl = rot_y(rot_x(vec3(g / max(r, 1e-4), 0.0), -tilt), -spin);
		col += mix(tc, white, 0.2) * aurora_at(wl) * exp(-out_r * 7.0) * (1.0 - disc) * 0.55
			* smoothstep(0.35, 1.0, life_h) * life_on;
	}

	// --- Fadenkreuz-Ringe: Strichkranz und vier Klammern, gegenläufig langsam ----------------------------------
	float ang = atan(g.y, g.x);
	float dash = step(0.45, fract(ang / TAU * 72.0 + TIME * 0.4));
	col += tc * ring_at(r, 1.13, pw, 1.1) * dash * 0.28 * ui_fade;
	float seg = step(0.8, fract(ang / TAU * 4.0 - TIME * 0.025 + 0.1));
	col += tc * ring_at(r, 1.21, pw, 1.5) * seg * 0.55 * ui_fade;

	// --- Missionsstadt: Lage im Bild ----------------------------------------------------------------------------
	// orthografisch einfach cv.xy, in der Perspektive durch die Kamera projiziert; sichtbar ist die Stadt, solange sie
	// vor dem Horizont der Kamera liegt (cv.z > 1 / cam_d)
	vec3 cv = rot_x(rot_y(city_dir, spin), tilt);
	vec2 cg = persp < 1e-4 ? cv.xy : cv.xy / (max(cam_d - cv.z, 1e-4) * persp);
	float horizon = 1.0 / cam_d;
	float front = smoothstep(horizon, horizon + 0.25, cv.z) * city_on * mark_fade;

	// --- Umlaufbahn mit Satelliten (vordere Hälfte unten; die obere liegt hinter der Kugel) ---------------------
	// Ladebild: ein Satellit mit vollem Uplink. Zoom (sat_mode 1): drei, je 120° versetzt, ihre Uplinks wachsen nach
	// link_k zur Stadt und schlagen dort mit Funke und engem Ring auf (link_land) – das Dreieck schließt sich.
	vec2 ab = vec2(RING_A, RING_A * RING_FLAT);
	vec2 e = rot2(g, -RING_ROLL);
	float k0 = length(e / ab);
	float k1 = length(e / (ab * ab));
	float ed = k0 * (k0 - 1.0) / max(k1, 1e-4);
	float orbit = 1.0 - smoothstep(pw * 0.5, pw * 1.7, abs(ed));
	float behind = step(0.0, e.y) * disc;
	float theta0 = mod(TIME * 0.55, TAU) - PI;
	float phi = atan(e.y / ab.y, e.x / ab.x);
	int n_sat = sat_mode == 0 ? 1 : 3;
	float trail = 0.0;
	for (int i = 0; i < 3; i++) {
		if (i >= n_sat) {
			break;
		}
		float theta = theta0 + float(i) * 2.0944;
		float sa = i == 0 ? 1.0 : sat_in;
		trail = max(trail, exp(-mod(theta - phi, TAU) * 1.4) * sa);
		vec2 sat_e = vec2(cos(theta), sin(theta)) * ab;
		vec2 sat_g = rot2(sat_e, RING_ROLL);
		float sat_hidden = step(0.0, sat_e.y) * step(length(sat_g), 1.0);
		float sd = length(g - sat_g);
		float sat = (1.0 - smoothstep(pw * 1.0, pw * 3.0, sd)) + exp(-sd * 28.0) * 0.6;
		col += mix(tc, white, 0.6) * sat * (1.0 - sat_hidden * 0.92) * ui_fade * sa;
		// Uplink-Strahl vom Satelliten zur Stadt (Ladebild: ganz, nur von vorn; Zoom: wächst nach link_k)
		float lk = sat_mode == 0 ? 1.0 : pick3(link_k, i);
		float sat_front = sat_mode == 0 ? 1.0 - smoothstep(-0.35, 0.05, sat_e.y / ab.y) : 1.0 - 0.45 * sat_hidden;
		if (lk > 0.0) {
			vec2 tip = mix(sat_g, cg, lk);
			vec2 pa = g - sat_g;
			vec2 ba = tip - sat_g;
			float hs = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
			float bd = length(pa - ba * hs);
			float beam = (1.0 - smoothstep(pw * 0.4, pw * 1.6, bd)) * 0.55 + exp(-bd * 60.0) * 0.18;
			float pulse = exp(-pow((fract(hs * 2.0 - TIME * 1.3) - 0.5) * 7.0, 2.0));
			float beam_k = sat_mode == 0 ? front : sa * mark_fade * city_on;
			col += mix(tc, white, 0.3) * beam * (0.5 + 1.2 * pulse) * beam_k * sat_front * 0.9 * ui_fade;
			if (sat_mode == 1 && lk < 1.0) {
				// Funke an der wachsenden Spitze
				float tdist = length(g - tip);
				col += mix(tc, white, 0.7) * (exp(-tdist * 40.0) * 0.9 + exp(-tdist / (pw * 2.0)) * 0.8) * sa * ui_fade;
			}
		}
		if (sat_mode == 1 && pick3(link_land, i) > 0.001) {
			// Aufschlag an der Stadt: weißer Funke und ein enger Ring, der sich kurz aufweitet
			float cdist = length(g - cg);
			float lr = pick3(link_land, i);
			col += white * (exp(-cdist * 55.0) * 1.2 + exp(-cdist / (pw * 2.5)) * 0.9) * lr * front;
			col += mix(tc, white, 0.6) * ring_at(cdist, 0.028 + 0.05 * (1.0 - lr), pw, 1.4) * lr * front;
		}
	}
	col += tc * orbit * (0.22 + 0.95 * trail) * (1.0 - behind * 0.9) * 0.75 * ui_fade;

	// --- Missionsstadt: Zielmarke, Fangring, Schweif -------------------------------------------------------------
	float cd = length(g - cg);
	vec2 dv = g - cg;
	float lk = clamp(lock_t / 0.45, 0.0, 1.0);
	float settle = smoothstep(0.7, 1.0, lk);
	float mark = 1.0 - smoothstep(pw * 1.0, pw * 2.5, cd - 0.012);
	mark += ring_at(cd, 0.045, pw, 1.2) * settle;
	float ping_t = fract(TIME * 0.7);
	mark += ring_at(cd, mix(0.03, 0.16, ping_t), pw, 1.2) * (1.0 - ping_t) * 0.8 * settle;
	mark += (1.0 - smoothstep(pw * 0.5, pw * 1.5, min(abs(dv.x), abs(dv.y)))) * step(0.062, cd) * step(cd, 0.095);
	col += hot * mark * front;
	float lock_r = mix(0.40, 0.045, 1.0 - pow(1.0 - lk, 3.0));
	col += mix(tc, white, 0.3) * ring_at(cd, lock_r, pw, 1.6) * (1.0 - smoothstep(0.85, 1.0, lk)) * front;
	// Lichtschweif beim Herumreißen der Kugel: verjüngt von der Marke zu ihrer Lage von eben
	if (trail_k > 0.001) {
		vec2 pa = g - cg;
		vec2 ba = city_trail - cg;
		float hs = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
		float bd = length(pa - ba * hs);
		float tw = mix(pw * 2.4, pw * 0.5, hs);
		col += hot * (1.0 - smoothstep(tw * 0.5, tw * 1.5, bd)) * (1.0 - hs) * trail_k * front * 1.4;
		col += tc * exp(-bd / (pw * 7.0)) * (1.0 - hs) * 0.35 * trail_k * front;
	}
	// Einrasten vor dem Sturzflug: Marke glüht auf, ein Stoßring läuft von der Stadt über die Kugel
	if (zoom_lock >= 0.0) {
		float burst = exp(-zoom_lock * 4.0);
		col += hot * mark * front * burst * 1.4;
		col += mix(tc, white, 0.5) * ring_at(cd, 0.045 + zoom_lock * 1.1, pw, 2.2) * exp(-zoom_lock * 3.2) * front;
		col += tc * exp(-cd * 9.0) * burst * 0.5 * front;
	}
	// Drei Fangringe schnappen nacheinander nach innen (0 / 0,06 / 0,12 s nach dem Einrasten) und blitzen beim Sitzen
	if (lock_rings >= 0.0) {
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float u = lock_rings - fi * 0.06;
			if (u < 0.0) {
				continue;
			}
			float k = 1.0 - pow(1.0 - clamp(u / 0.14, 0.0, 1.0), 3.0);
			float rad = mix(0.62 - fi * 0.1, 0.055 + 0.03 * fi, k);
			float land = step(0.14, u) * exp(-(u - 0.14) * 10.0);
			float fade = 1.0 - smoothstep(0.35, 0.95, u);
			float dashes = mix(1.0, step(0.35, fract(atan(dv.y, dv.x) / TAU * (12.0 + 6.0 * fi) + fi * 0.3 + u)), 0.6);
			col += mix(tc, white, 0.25 + 0.65 * land) * ring_at(cd, rad, pw, 1.3 + 1.6 * land) * dashes * fade
				* (0.8 + 0.8 * land) * city_on;
		}
	}

	// --- Blitz und leichte Bildzeilen über allem -----------------------------------------------------------------
	col += (tc * 0.35 + white * 0.15 * disc) * flash * (disc + exp(-out_r * 3.0));
	col *= 0.95 + 0.05 * sin(FRAGCOORD.y * 1.5708);

	// --- Aufdecken: Blende ab Kugelmitte, Rand leuchtet und reißt zeilenweise ------------------------------------
	float a = 1.0;
	if (iris > 0.0) {
		float row = floor(FRAGCOORD.y / 3.0);
		float jitter = (hash12(vec2(row, floor(TIME * 40.0))) - 0.5) * 0.12 * smoothstep(0.0, 0.4, iris);
		float rr = length(g + vec2(jitter, 0.0));
		float ew = 0.12;
		float hole = 1.0 - smoothstep(iris - ew, iris, rr);
		float edge = exp(-pow((rr - iris) / (ew * 0.45), 2.0));
		float film = hole * exp(-max(iris - rr, 0.0) * 4.0) * (0.6 + 0.4 * sin(FRAGCOORD.y * 1.5708));
		float keep = 1.0 - hole;
		float ea = edge * 0.9 + film * 0.3;
		a = clamp(keep + ea, 0.0, 1.0);
		col = (col * keep + mix(tc, white, 0.45) * ea) / max(a, 1e-3);
	}
	if (world_fade <= 0.0 && cloud_on <= 0.0 && grid_on <= 0.0) {
		COLOR = vec4(col, a) * inc;   // Ladebild und Aufdecken: wie bisher
	} else {
		// --- Zoom: das Spiel kommt hinter der Kugel hervor, Wolken und Raster liegen darüber ----------------------
		// Gerechnet wird vormultipliziert (Farbe × Deckung) und am Ende zurückgeteilt – drei Schichten übereinander
		vec2 sp = sp_c;   // Bildpunkte ab Bildmitte, y nach oben
		float base_a = a * (1.0 - world_fade);
		vec3 acc = col * base_a;
		float acc_a = base_a;

		// WOLKEN (siehe Kopf): hohe Fasern, die Decke, tiefe Fetzen – vorn nach hinten, die oberste ist der Kamera am
		// nächsten; Schichten über der Kamera fallen von selbst heraus. In der Decke legt sich ihr Inneres davor.
		float wo_a = 0.0;   // Deckung des Wolkeninneren am Bildpunkt (das Raster zeigt sich erst in seinen Löchern)
		float cloud_a = 0.0;
		if (cloud_on > 0.0) {
			float cam_h = gcam.x * sin(gcam.y) - gplane;   // Kamerahöhe über dem Boden (m)
			vec3 cloud_c = vec3(0.0);
			cloud_slab(sp, 4.2, 4.7, 2, 0.5, 0.55, 0.9, 1.0, 0.22, 0.6, 0.86, cam_h, 0.0, cloud_c, cloud_a);
			cloud_slab(sp, cloud_deck.x, cloud_deck.y, 6, 0.44, 0.42, 2.3, 0.0, 0.55, 0.04, 0.72, cam_h, 1.0, cloud_c,
				cloud_a);
			cloud_slab(sp, 0.42, 0.62, 3, 0.56, 0.5, 4.1, 0.7, 0.22, 0.4, 0.8, cam_h, 0.0, cloud_c, cloud_a);
			if (whiteout > 0.0) {
				vec3 wc;
				cloud_interior(sp, cam_h, tc, wc, wo_a);
				cloud_c = wc * wo_a + cloud_c * (1.0 - wo_a);
				cloud_a = wo_a + cloud_a * (1.0 - wo_a);
			}
			cloud_a *= cloud_on;
			cloud_c *= cloud_on;
			// Stadtschein in den Lücken der Decke (unter ihr glüht die Stadt)
			acc += CITY_GLOW * 0.55 * under_glow * base_a * (1.0 - cloud_a);
			acc = cloud_c + acc * (1.0 - cloud_a);
			acc_a = cloud_a + acc_a * (1.0 - cloud_a);
		}
		// BLITZKANAL (siehe Kopf): geknickt, scheint durch dünne Stellen der Decke
		if (bolt_core > 0.001) {
			float bd = 1e6;
			for (int i = 0; i < 8; i++) {
				bd = min(bd, seg_dist(sp, bolt_pts[i], bolt_pts[i + 1]));
			}
			vec3 bc = vec3(0.86, 0.92, 1.0) * (exp(-bd / 1.1) * 1.6 + exp(-bd / 7.0) * 0.35) * bolt_core
				* (1.0 - 0.7 * cloud_a);
			acc += bc * acc_a;
		}

		// HOLO-RASTER AUF DEM BODEN (Ebene grid_lift über dem Boden, siehe plane_hit). Rasterstadt: Zelle grid_cell, jede
		// vierte Linie = Straßenmitte (grid_origin). Freie Karte (road_mode 1): blasses neutrales Raster, hell die echten
		// Straßen (Bordsteinkanten als Abstandsfeld der Mittellinien minus halbe Breite, Mittellinie, Fahrbahn leicht
		// gefüllt), Häuser und gestrichelt der Rand des Spielfelds. Linienbreite in Bildpunkten über Meter je Bildpunkt (mpp).
		// Es baut sich als Welle auf – in Weltmetern um den Trupp (grid_wave_m), sonst ab der Bildmitte; dazu Zielklammern
		// um den Trupp (reticle_at).
		if (grid_on > 0.0) {
			vec3 gh = plane_hit(sp, gplane + grid_lift);
			vec2 wp = gh.xy;
			float mpp = max(length(dFdx(wp)), length(dFdy(wp))) + 1e-5;
			float minor = 0.0;
			float major = 0.0;
			float extra = 0.0;
			if (road_mode == 0) {
				vec2 v = (wp - grid_origin) / grid_cell;
				minor = max(grid_line(v.x, 1.0), grid_line(v.y, 1.0));
				major = max(grid_line(v.x * 0.25, 1.7), grid_line(v.y * 0.25, 1.7));
			} else {
				vec2 v = wp / grid_cell;
				minor = max(grid_line(v.x, 1.0), grid_line(v.y, 1.0)) * 0.45;
				float dc = 1e6;
				float ds = 1e6;
				for (int i = 0; i < MAX_ROADS; i++) {
					if (i >= road_n) {
						break;
					}
					vec4 sg = texelFetch(road_data, ivec2(i, 0), 0);
					float hw = texelFetch(road_data, ivec2(i, 1), 0).x;
					vec2 pa = wp - sg.xy;
					vec2 ba = sg.zw - sg.xy;
					float hs = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
					float d = length(pa - ba * hs);
					dc = min(dc, d);
					ds = min(ds, d - hw);
				}
				float dh = 1e6;
				for (int i = 0; i < MAX_HOUSES; i++) {
					if (i >= house_n) {
						break;
					}
					vec4 hb = texelFetch(road_data, ivec2(i, 2), 0);
					vec2 hq = abs(wp - (hb.xy + hb.zw) * 0.5) - (hb.zw - hb.xy) * 0.5;
					dh = min(dh, length(max(hq, 0.0)) + min(max(hq.x, hq.y), 0.0));
				}
				float curb = 1.0 - smoothstep(0.5, 1.6, abs(ds) / mpp);
				float mid = 1.0 - smoothstep(0.4, 1.3, dc / mpp);
				float wall = 1.0 - smoothstep(0.5, 1.4, abs(dh) / mpp);
				float border = 0.0;
				if (field_box.z > field_box.x) {
					vec2 fq = abs(wp - (field_box.xy + field_box.zw) * 0.5) - (field_box.zw - field_box.xy) * 0.5;
					float df = length(max(fq, 0.0)) + min(max(fq.x, fq.y), 0.0);
					border = (1.0 - smoothstep(0.5, 1.6, abs(df) / mpp)) * step(0.45, fract((wp.x + wp.y) / 6.0));
				}
				// Bordsteine heller als ein Blockraster-Strich: über der bunten Stadt sollen die Straßen klar zu lesen sein
				major = max(curb * 1.3, max(wall * 0.8, border * 0.6));
				extra = (1.0 - smoothstep(-mpp, mpp, ds)) * 0.1 + (1.0 - smoothstep(-mpp, mpp, dh)) * 0.06 + mid * 0.3;
			}
			float ahead = step(0.0, gh.z);
			float inside;
			float wave;
			if (grid_wave_m > 0.0) {
				// Welle in Weltmetern um den Trupp – dieselbe wie die Drahthäuser
				float wr = length(wp - grid_wave_at);
				inside = 1.0 - smoothstep(grid_wave_m - 14.0, grid_wave_m, wr);
				wave = exp(-pow((wr - grid_wave_m) / max(mpp * 9.0, 2.5), 2.0));
			} else {
				float sr = length(sp);
				inside = 1.0 - smoothstep(grid_wave - 60.0, grid_wave, sr);
				wave = exp(-pow((sr - grid_wave) / 22.0, 2.0)) * step(1.0, grid_wave);
			}
			// zum Trupp hin hell, zum Rand weg – ein gleichmäßiges Gitter über den ganzen Schirm war nur Unruhe
			float fall = 0.2 + 0.8 * exp(-length(sp - reticle_at) / (rect_size.y * 0.42));
			// Die Welle hebt NUR die Linien an ihrer Front hervor. Früher trug sie einen eigenen Grundschimmer – über die
			// ganze Front ein breiter Ring in Fraktionsfarbe (Kirche: sepiafarben), der übers Bild fegte (Fensterlauf
			// 2026-10-05, Bild 71c).
			float lines = ((minor * 0.13 + major * 0.62 + extra) * inside * fall
				+ wave * 0.35 * max(minor * 0.4, major)) * ahead;
			vec2 ab2 = abs(sp - reticle_at);
			float box = 1.0 - smoothstep(0.6, 1.8, abs(max(ab2.x, ab2.y) - reticle));
			float corners = box * smoothstep(reticle * 0.52, reticle * 0.58, min(ab2.x, ab2.y));
			float ga = clamp(lines + corners * 0.9, 0.0, 1.0) * grid_on * (1.0 - 0.85 * wo_a * cloud_on);
			vec3 gcol = mix(tc, white, 0.25 + 0.45 * max(major, corners));
			acc = gcol * ga + acc * (1.0 - ga);
			acc_a = ga + acc_a * (1.0 - ga);
		}
		COLOR = vec4(acc / max(acc_a, 1e-4), acc_a) * inc;
	}
}
