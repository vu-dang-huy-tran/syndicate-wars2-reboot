// interior_floor.gdshader – FUSSBODENPLATTE einer aufgeschnittenen Etage (scripts/world/interior_kit.gd:
// Floor.pick_palette wählt Stil und Farbe je Nutzung, _build_shell setzt die Plattenmaße je Etage).
// Sobald ein Haus betreten wird, ist diese Platte (bis 53 x 53 m) die größte Fläche im Bild. Bis zum Umbau
// trug sie nur die 2-m-Kacheltextur aus procedural_textures.interior_surface – aus 30 bis 40 m ein
// gleichmäßiges Raster ohne jede Geschichte. Jetzt ZEIGT der Boden, wie der Ort benutzt wird:
//   style 0  FLIESEN 0,5 m (Büro, Labor, Laden, Klinik, Kaufhaus): 2,3-cm-Fuge, Ton ±6 % und Rauheit ±0,15
//            je Fliese – poliert und matt gemischt, damit die SSR-Spiegelung der Neonkanten fliesenweise
//            bricht –, jede ~40. Fliese eine Ersatzfliese im Fremdton.
//   style 1  DIELEN 0,25 x 2,4 m (Wohnung): Stöße je Reihe um eine halbe Diele versetzt, Brettton ±18 %,
//            Streifen im 30-cm-Maß entlang des Bretts (feine Maserung fiele aus 40 m ohnehin unter ein Pixel),
//            Fugen x0,55, damit die Reihen auch aus 35 m stehen.
//   style 2  ESTRICH (Lager, Serverhalle): Plattenstöße alle 1 m, Dehnfugen alle 3 m mit weich gekippter
//            Normale, Ölflecken (dunkel und glänzend), zwei Reifenspuren des Staplers längs der Halle.
//            raised = DOPPELBODEN der Serverhalle: 0,6-m-Platten, jede ~sechste eine Lüftungsplatte mit
//            cyan glimmenden Schlitzen.
//   style 3  TEPPICHFLIESEN 0,5 m (Bar, Club): Schachbrett zweier Töne ±10 % (die Florrichtung wechselt von
//            Fliese zu Fliese), wenige große Fleckwolken im 2- bis 4-m-Maß (x0,65, glänzend).
// KELLER (markings, interior_kit CELLAR_FLOOR, 2026-10-19): gelb-schwarzer Warnstreifen am Wandfuß (die Kellerwand des Liners
// steht 0,25 m innerhalb des Plattenrands) und eine gelbe Sicherheitslinie 1,2 m davor – in der aufgeschnittenen Grube liest
// sich der Boden damit sofort als Kellerboden und der Raum als Rechteck. Leuchten 0,25 (weit unter der Glow-Schwelle).
// ABNUTZUNG auf allen Stilen: ein staubiger, matter RANDSTREIFEN (0,8 m, 20 bis 30 % dunkler) entlang der Wände
// und eine hellere, glattere LAUFSPUR (x1,32, Rauheit −0,30, 0,8 m breit) von der Tür (Obergeschosse: vom
// Aufzug) bis 10 m in die Etage hinein. Klinik (guide): eine 16-cm-Leitlinie in hellem Mint mitten in der Spur.
// PALETTE-SCHWELLE (Sichtprüfung Runde 1): Die Palette (Mix 0,55 + Dithering) verschluckt Flächenunterschiede
// unter ~25 % und dünne Elemente unter 2 bis 3 Pixeln – Laufspur x1,12, Randstaub x0,80, Dielenton ±10 % und
// Fleckwolken x0,85 waren im Bild schlicht nicht da. Deshalb sind alle Mittelfrequenz-Merkmale (Spur, Staub,
// Ölflecken, Dehnfugen, Dielen- und Teppichton, Wolken auf dunklen Böden) bewusst kräftiger als in der
// Wirklichkeit; nur die Fliesen-Variation (±6 %, Rauheit ±0,15) und die Lüftungsplatten lasen schon.
//
// KOORDINATEN: Das Muster liegt in WELTKOORDINATEN (world_pos.xz, Raster am Weltursprung), weil die Lane- und
// Grime-Quads (materials.surface, world-triplanar, Kachel 2 m = Fliese 0,5 m / Diele 0,25 m) wenige Millimeter
// darüber liegen und dasselbe Fugengitter zeigen müssen – ein zweites, verschobenes Raster fiele sofort auf.
// Randstreifen und Laufspur brauchen dagegen Plattenmitte und Türpunkt und rechnen in LOKALEN Koordinaten
// (VERTEX aus dem Vertex-Shader; im Fragment ist VERTEX View-Raum). Instanz-Parameter plate: xy = halbe
// Plattenmaße, zw = Tür- bzw. Aufzugspunkt lokal ((0,0) = keine Laufspur) – EIN vec4, weil Godot höchstens
// 16 Instanz-Slots je Shader kennt und das Material je Nutzung geteilt bleibt (zehn Materialien stadtweit).
// Das SALZ (welche Fliese Ersatz ist, wo Ölflecken und Staub liegen) kommt aus MODEL_MATRIX[3]: Etage 3 hat
// nicht das Fleckenbild von Etage 2, Haus A nicht das von Haus B.
// AUFLÖSUNG: keine Struktur unter 15 cm außer Fugen und Lüftungsschlitzen; Fugen sind nie schmaler als 1,5 Pixel
// (Dehnfugen 2, Leitlinie 2,5 – sonst fallen sie ab ~40 m Zoom unter einen Bildpunkt), und jedes Raster blendet
// per fwidth zum Mittelton aus, sobald eine Zelle nur noch wenige Pixel breit ist – sonst flimmert es im
// Palette-Dithering beim Schwenken (Moiré, Vorlage landmark_casino_tiles.gdshader); die Fugen selbst schon ab
// ~12 Pixeln je Zelle (Dielen erst ab ~8), weil ihre Mindestbreite sonst aus der Ferne ein immer dichteres
// Gitter ergäbe.
// EMISSION insgesamt ≤ 0,8 (Glow-Schwelle 1,6): nur Leitlinie und Lüftungsschlitze leuchten, der Grundton nie –
// das Innenraum-Licht lebt von Deckenstrahlern und Schatten.
// KEIN specular_toon: Config.TOON_SPECULAR ist aus, alle StandardMaterial3D des Innenraums (Wände, Möbel und die
// Quads über der Platte) tragen weiche Schlick-GGX-Glanzlichter. Gestufte Glanzlichter auf der größten Fläche
// darunter wären ein Stilbruch, und die Quads höben sich als fremd beleuchtete Streifen ab.
// VERFALL (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus“): grime.gdshaderinc gr_ug_floor – Flecken,
//   Risse, abgeplatzte/fehlende Fliesen, Dreck in Ecken und an den Wänden, Papierhaufen; im Keller (markings) Pfützen.
//   Stärke = Stadtteil × sw2_decay (F10 „City decay“) × grime_amount (Config.INTERIOR_GRIME): Finanzbüros bleiben fast
//   sauber, Slumwohnungen verkommen. In der Laufspur halb so viel (dort wird getreten, nicht abgelegt). Abtastungen oben,
//   unverzweigt; angewendet nach Laufspur und Markierungen, damit auch sie abgetreten aussehen.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/grime.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.30, 0.31, 0.36);
uniform float roughness_base : hint_range(0.0, 1.0) = 0.50;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.05;
uniform int style : hint_range(0, 3) = 0;        // 0 Fliese, 1 Diele, 2 Estrich, 3 Teppichfliese
uniform bool guide = false;                       // Klinik: Leitlinie in der Laufspur
uniform vec3 guide_color : source_color = vec3(0.50, 0.82, 0.78);   // helles Mint der Klinik-Palette, kein Neon
uniform bool raised = false;                      // Serverhalle: Doppelboden statt Estrich
uniform bool markings = false;                    // Keller: Warnstreifen und Sicherheitslinie an den Plattenrändern
uniform float grime_amount = 1.0;                 // Verfall (Config.INTERIOR_GRIME, interior_kit)
// Je Etage (interior_kit._build_shell): xy = halbe Plattenmaße in Metern, zw = Türpunkt lokal zur Plattenmitte.
// x <= 0 heißt "nicht gesetzt" (Ersatz-Etagen): dann weder Randstreifen noch Laufspur.
instance uniform vec4 plate = vec4(0.0, 0.0, 0.0, 0.0);

varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 world_normal;
varying float salt;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Nicht nur die Höhe: mit y allein hätte jede zweite Etage der Stadt dasselbe Fleckenbild.
	salt = dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.91, 0.53));
}

float floor_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Wertrauschen (weiche Wolken), wie landmark_arena_floor / facade.
float floor_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(floor_hash(i), floor_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(floor_hash(i + vec2(0.0, 1.0)), floor_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Fuge um jede Kante eines 1-D-Rasters mit Teilung pitch: 1 in der Fuge, 0 auf der Platte, ein Pixel weich.
// Die Fuge ist nie schmaler als min_px Pixel (1,5 für Fliesen und Stöße, 2 für die Dehnfugen des Estrichs;
// fw = Meter je Pixel dieser Achse), sonst verschwindet sie ab ~40 m Zoom und flimmert beim Schwenken.
float floor_seam1(float coord, float pitch, float width, float fw, float min_px) {
	float c = fract(coord / pitch) * pitch;
	float dist = min(c, pitch - c);
	float half_w = max(width, min_px * fw) * 0.5;
	return 1.0 - smoothstep(half_w - fw, half_w + fw, dist);
}

// Dasselbe für ein Quadratraster (beide Achsen).
float floor_seam2(vec2 p, float pitch, float width, vec2 fw, float min_px) {
	return max(floor_seam1(p.x, pitch, width, fw.x, min_px), floor_seam1(p.y, pitch, width, fw.y, min_px));
}

// Pixel-Fußabdruck eines Rasters: 0 = Zelle viele Pixel breit, 1 = Zelle nur noch ~2 Pixel – dann zählt nur
// der Mittelwert (siehe landmark_casino_tiles.gdshader). Für Ton- und Rauheitswechsel je Zelle.
float floor_far(float fwm, float pitch) {
	return clamp(fwm / pitch * 2.5 - 0.5, 0.0, 1.0);
}

// Dasselbe für FUGEN, nur früher (rate 6: Zelle 12 -> 4 Pixel; rate 4: Zelle 8 -> 2,7 Pixel, für die Dielen,
// deren Reihen aus 35 m noch stehen sollen): Die Fuge ist mindestens 1,5 Pixel breit und würde bei kleinen
// Zellen ein immer dichteres dunkles Gitter, statt zu verschwinden – ab ~60 m Zoom bleibt nur ihr
// Flächenanteil als leichte Abdunklung.
float floor_far_seam(float fwm, float pitch, float rate) {
	return clamp(fwm / pitch * rate - 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;                      // Muster: Weltraster (deckungsgleich mit den Quads darüber)
	vec2 lp = local_pos.xz;                     // Abnutzung: lokal zur Plattenmitte
	// Ableitungen VOR jeder Verzweigung (in nicht-uniformen Zweigen sind sie undefiniert)
	vec2 fw = max(fwidth(p), vec2(0.00001));    // Meter je Pixel, Weltachsen
	vec2 fwl = max(fwidth(lp), vec2(0.00001));  // Meter je Pixel, lokale Achsen
	float fwm = max(fw.x, fw.y);
	float fwlm = max(fwl.x, fwl.y);
	// Versatz je Haus/Etage für alle Hashes – gebunden auf 0..37, damit die sin-Hashes nicht an Präzision verlieren
	vec2 seed = vec2(fract(salt * 0.0137), fract(salt * 0.0071)) * 37.0;

	vec3 albedo = base_color;
	float rough = roughness_base;
	vec3 emission = vec3(0.0);
	vec2 tilt = vec2(0.0);                      // Normalenkippe (nur Dehnfugen des Estrichs)

	// ---------- VERFALL (Kopf) – einmal, unverzweigt ----------
	vec3 gm = vec3(1.0);
	vec3 gc = vec3(0.0);
	vec2 grr = vec2(1.0, 0.0);
	vec3 ge = vec3(0.0);
	{
		vec2 g_pitch = style == 1 ? vec2(2.4, 0.25) : (style == 2 ? (raised ? vec2(0.6) : vec2(1.0)) : vec2(0.5));
		vec2 g_slab = floor(p / g_pitch) + seed;
		vec2 g_inset = plate.xy - abs(lp);
		float g_edge = plate.x > 0.5 ? min(g_inset.x, g_inset.y) : 9.0;
		float g_broken = style == 0 ? 1.0 : (style == 3 ? 0.0 : 0.4);
		float g_k = gr_zone(p) * grime_amount * (markings ? 1.3 : 1.0);
		// Stadtteil-Look halb so stark wie unter Tage (Innenböden sind gepflegter), im Keller voll
		float g_style = clamp(grime_amount, 0.0, 1.0) * (markings ? 1.0 : 0.5);
		gr_ug_floor(p, g_slab, 0.0, g_edge, g_k, markings ? 0.7 : 0.0, g_broken, g_style, gm, gc, grr, ge);
	}

	if (world_normal.y > 0.5) {
		if (style == 0) {
			// ---------- FLIESEN 0,5 m ----------
			float pitch = 0.5;
			vec2 cell = floor(p / pitch);
			float far = floor_far(fwm, pitch);
			float h_tone = floor_hash(cell + seed);
			float h_rough = floor_hash(cell + seed + vec2(7.3, 2.9));
			float h_odd = floor_hash(cell + seed + vec2(19.1, 5.7));
			float near = 1.0 - far;
			albedo = base_color * (1.0 + (h_tone - 0.5) * 0.12 * near);
			// Ersatzfliese: aus einer anderen Charge, kühler und dunkler
			float odd = step(0.975, h_odd) * near;
			albedo = mix(albedo, base_color * 0.8 + vec3(0.05, 0.05, 0.08), odd);
			rough += (h_rough - 0.5) * 0.30 * near;
			// Fuge 2,3 cm wie die Textur (3 Punkte auf 256 je 2 m), x0,70; aus der Ferne ihr Flächenanteil (~9 %)
			float seam = mix(floor_seam2(p, pitch, 0.023, fw, 1.5), 0.09, floor_far_seam(fwm, pitch, 6.0));
			albedo *= 1.0 - 0.30 * seam;
			rough += 0.25 * seam;
		} else if (style == 1) {
			// ---------- DIELEN 0,25 x 2,4 m ----------
			float width = 0.25;
			float len = 2.4;
			float row = floor(p.y / width);
			float along = p.x + mod(row, 2.0) * len * 0.5 + seed.x;   // halber Versatz je Reihe
			vec2 plank = vec2(floor(along / len), row);
			float far = floor_far(fwm, width);
			float near = 1.0 - far;
			// Brettton ±18 % und Streifen ±6 % im 30-cm-Maß: ±10 % verschwand auf dem dunklen Holz (0,40/0,28/0,18)
			// in der Palette
			float tone = (floor_hash(plank + seed) - 0.5) * 0.36;
			float streak = (floor_noise(vec2(along / 0.3, row * 3.7 + seed.y)) - 0.5) * 0.12;
			albedo = base_color * (1.0 + (tone + streak) * near);
			// Fugen 2,5 cm, x0,55; erst ab ~8 Pixeln je Reihe zum Mittelton (10 % Fläche) ausblenden, damit die
			// Reihen aus 35 m noch stehen
			float seam = max(floor_seam1(p.y, width, 0.025, fw.y, 1.5), floor_seam1(along, len, 0.025, fw.x, 1.5));
			seam = mix(seam, 0.10, floor_far_seam(fwm, width, 4.0));
			albedo *= 1.0 - 0.45 * seam;
			rough += (floor_hash(plank + seed + vec2(3.1, 8.7)) - 0.5) * 0.10 * near + 0.20 * seam;
		} else if (style == 2 && raised) {
			// ---------- DOPPELBODEN 0,6 m (Serverhalle) ----------
			float pitch = 0.6;
			vec2 u = p / pitch;
			vec2 cell = floor(u);
			float far = floor_far(fwm, pitch);
			float near = 1.0 - far;
			float h = floor_hash(cell + seed);
			albedo = base_color * (1.0 + (h - 0.5) * 0.08 * near);
			float seam = mix(floor_seam2(p, pitch, 0.012, fw, 1.5), 0.04, floor_far_seam(fwm, pitch, 6.0));
			albedo *= 1.0 - 0.40 * seam;
			// Lüftungsplatte (jede ~sechste): acht Schlitze quer, 7,5 cm Teilung, 3 cm offen, 6 cm Rand
			float vent = step(h, 0.16);
			float slot_pitch = pitch / 8.0;
			float far_slot = floor_far(fwm, slot_pitch);
			vec2 cf = fract(u) * pitch;
			float inside = step(0.06, min(cf.x, pitch - cf.x)) * step(0.06, min(cf.y, pitch - cf.y));
			float slot = floor_seam1(p.x + slot_pitch * 0.5, slot_pitch, 0.03, fw.x, 1.5) * inside;
			slot = mix(slot, 0.32, far_slot) * vent * (1.0 - seam);
			albedo = mix(albedo, albedo * 0.35, slot);
			emission += vec3(0.2, 0.9, 0.9) * 0.4 * slot;   // Abluft-LEDs unter dem Gitter, 0,36 maximal
			rough += 0.15 * slot;
		} else if (style == 2) {
			// ---------- ESTRICH ----------
			float far1 = floor_far(fwm, 1.0);
			// Plattenton ±3 % je Meter (wie die Textur), Stöße alle 1 m x0,70, Dehnfugen alle 3 m x0,45 (4 cm, nie
			// unter 2 Pixel – sie sind das gröbste Merkmal der Halle und müssen aus 35 m stehen)
			albedo = base_color * (1.0 + (floor_hash(floor(p) + seed) - 0.5) * 0.06 * (1.0 - far1));
			float joint = mix(floor_seam2(p, 1.0, 0.016, fw, 1.5), 0.03, floor_far_seam(fwm, 1.0, 6.0));
			float expan = floor_seam2(p, 3.0, 0.04, fw, 2.0);
			albedo *= 1.0 - 0.30 * joint;
			albedo *= 1.0 - 0.55 * expan;
			rough += 0.10 * (joint + expan);
			// Dehnfuge als Rinne: Normale kippt weich (2 bis 8 cm) zur Fugenmitte, nie hart – outline_dither
			// zeichnete sonst ein Gitter. Aus der Ferne (8 cm unter ~3 Pixeln) entfällt die Kippe ganz.
			vec2 rel = fract(p / 3.0 + 0.5) * 3.0 - 1.5;   // vorzeichenbehafteter Abstand zur nächsten Dehnfuge
			float far_tilt = floor_far(fwm, 0.08);
			tilt = (1.0 - smoothstep(0.02, 0.08, abs(rel))) * sign(rel) * 0.6 * (1.0 - far_tilt);
			// Ölflecken: dunkel und glänzend, zwei Rauschlagen (1,5 m und 0,5 m), weiche Kante; Schwelle tief genug,
			// dass in jeder Halle mehrere Flecken von 0,5 bis 2 m liegen (bei 0,66 war fast keiner da)
			float oil_n = floor_noise(p / 1.5 + seed) * 0.6 + floor_noise(p / 0.5 + seed.yx) * 0.4;
			float oil = smoothstep(0.58, 0.68, oil_n);
			albedo = mix(albedo, albedo * 0.55, oil);
			rough = mix(rough, 0.30, oil);
			// Reifenspuren des Staplers: zwei Bänder 0,4 m (x0,72, glatter), ±0,8 m um eine leicht schlingernde Linie
			// längs der längeren Plattenseite – nur, wenn die Platte gesetzt und breit genug ist
			if (plate.x > 0.5 && min(plate.x, plate.y) > 2.0) {
				bool along_x = plate.x >= plate.y;
				float along = along_x ? lp.x : lp.y;
				float across = along_x ? lp.y : lp.x;
				float half_across = along_x ? plate.y : plate.x;
				float c = (floor_hash(vec2(seed.x, 3.3)) - 0.5) * (half_across - 1.2) * 1.6
					+ sin(along * 0.35 + seed.y) * 0.25;
				float band = abs(abs(across - c) - 0.8);
				float track = 1.0 - smoothstep(0.17, 0.23, band);
				albedo *= 1.0 - 0.28 * track;
				rough -= 0.15 * track;
			}
		} else {
			// ---------- TEPPICHFLIESEN 0,5 m ----------
			float pitch = 0.5;
			vec2 cell = floor(p / pitch);
			float far = floor_far(fwm, pitch);
			float near = 1.0 - far;
			// Schachbrett: die Florrichtung wechselt, Ton ±10 % (±4 % ging auf dem dunklen Teppich unter) und ein
			// Hauch Rauheit je Fliese
			float check = mod(cell.x + cell.y, 2.0);
			float tone = (check - 0.5) * 0.20 + (floor_hash(cell + seed) - 0.5) * 0.04;
			albedo = base_color * (1.0 + tone * near);
			float seam = mix(floor_seam2(p, pitch, 0.01, fw, 1.5), 0.04, floor_far_seam(fwm, pitch, 6.0));
			albedo *= 1.0 - 0.10 * seam;
			rough += (check - 0.5) * 0.06 * near;
			// Fleckwolken 2 bis 4 m (Verschüttetes im Club): wenige, große Flecken, ein Drittel dunkler und glänzend
			float stain = smoothstep(0.52, 0.68, floor_noise(p / 3.0 + seed) * 0.65 + floor_noise(p / 1.6 + seed.yx) * 0.35);
			albedo *= 1.0 - 0.35 * stain;
			rough -= 0.25 * stain;
		}

		// Weiche Wolken im 2-m-Maß auf allen Stilen: eine 53-m-Fläche ohne sie liest sich als ein Ton. Auf den
		// dunklen Böden (Dielen, Estrich, Teppich) ±8 %, sonst frisst die Palette sie; die Fliesen bleiben bei ±4 %.
		float cloud_amp = (style == 0) ? 0.08 : 0.16;
		albedo *= 1.0 + (floor_noise(p / 2.2 + seed + vec2(5.0, 9.0)) - 0.5) * cloud_amp;

		// ---------- ABNUTZUNG ----------
		float lane = 0.0;
		float line = 0.0;
		if (plate.x > 0.5) {
			vec2 door = plate.zw;
			if (length(door) > 0.5) {
				// Laufspur: Strecke Tür -> Plattenmitte, höchstens 10 m, auf den letzten 3 m auslaufend
				// (in 53-m-Hallen liefe sie sonst unter Trennwänden hindurch); 0,8 m breit mit weicher Kante
				// (±25 cm), die Breite atmet leicht. In kleinen Räumen (Tür keine 6 m von der Mitte) läuft sie erst
				// ab der halben Strecke aus, damit wenigstens die erste Hälfte voll steht.
				float total = length(door);
				vec2 dir = -door / total;
				float len = min(total, 10.0);
				float run_out = min(3.0, len * 0.5);
				vec2 rel = lp - door;
				float t = clamp(dot(rel, dir), 0.0, len);
				float dist = length(rel - dir * t);
				float end_fade = 1.0 - smoothstep(len - run_out, len, t);
				float w = 0.80 + (floor_noise(vec2(t / 1.5, seed.x)) - 0.5) * 0.3;
				lane = (1.0 - smoothstep(w - 0.25, w + 0.25, dist)) * end_fade;
				if (guide) {
					// Leitlinie 16 cm (nie unter 2,5 Pixel) mitten in der Spur
					float half_lw = max(0.16, 2.5 * fwlm) * 0.5;
					line = (1.0 - smoothstep(half_lw - fwlm, half_lw + fwlm, dist))
						* (1.0 - smoothstep(len - 0.6, len, t));
				}
			}
			// Randstaub: 0,8 m breit an den Wänden, Maske im 1,5-m-Maß (kein feines Korn), 20 bis 30 % dunkler
			// und deutlich matter – weniger frisst die Palette; in der Laufspur wird er weggetreten
			vec2 inset = plate.xy - abs(lp);
			float d = min(inset.x, inset.y);
			float mask = smoothstep(0.30, 0.80, floor_noise(p / 1.5 + seed + vec2(11.0, 4.0)));
			float dust = (1.0 - smoothstep(0.10, 0.80, d)) * (0.6 + 0.4 * mask) * (1.0 - lane);
			albedo *= 1.0 - 0.32 * dust;
			rough += 0.25 * dust;
			if (markings) {
				// Warnstreifen 0,35 m am Wandfuß, 45°, 0,5-m-Teilung; aus der Ferne zum Mittelton
				float band = smoothstep(0.27 - fwlm, 0.27 + fwlm, d) * (1.0 - smoothstep(0.62 - fwlm, 0.62 + fwlm, d));
				float stripe = mix(step(0.5, fract((lp.x + lp.y) * 2.0)), 0.5, floor_far(fwlm, 0.25));
				vec3 paint = mix(vec3(0.07, 0.07, 0.08), vec3(0.16, 0.16, 0.18), stripe);   // dunkler Stahl statt Gelb-Schwarz (Nutzer 2026-10-25)
				albedo = mix(albedo, paint, band * 0.92);
				rough = mix(rough, 0.6, band);
				// gelbe Sicherheitslinie 12 cm (nie unter 2 Pixel) 1,2 m vor dem Plattenrand
				float half_y = max(0.12, 2.0 * fwlm) * 0.5;
				float yl = 1.0 - smoothstep(half_y - fwlm, half_y + fwlm, abs(d - 1.2));
				albedo = mix(albedo, vec3(0.34, 0.36, 0.40), yl * 0.9);   // hellgraue Linie statt Gelb
				emission += vec3(0.34, 0.36, 0.40) * 0.12 * yl;
			}
		}
		// Laufspur: ein Drittel heller und deutlich glatter (Clamp unten 0,25 bleibt) – erst so übersteht sie
		// die Palette; die Leitlinie leuchtet mit höchstens 0,66, weit unter der Glow-Schwelle 1,6
		albedo *= 1.0 + 0.32 * lane;
		rough -= 0.30 * lane;
		albedo = mix(albedo, guide_color, line);
		emission += guide_color * 0.8 * line;
		// VERFALL (Kopf): über allem, in der Laufspur halb
		albedo = gt_apply(albedo, gm, gc, 1.0 - 0.5 * lane);
		rough = gt_apply_r(rough, grr, 1.0 - 0.5 * lane);
		emission += ge * (1.0 - 0.5 * lane);

		if (abs(tilt.x) + abs(tilt.y) > 0.001) {
			vec3 shaped = normalize(vec3(-tilt.x, 1.0, -tilt.y));
			NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
		}
	} else {
		// Seitenflächen der Platte (Schnittkante): nur der Grundton, etwas dunkler
		albedo = base_color * 0.8;
	}

	ALBEDO = albedo;
	// Deckel nach unten: die Laufspur auf dem polierten Laden-/Klinikboden (0,42) darf kein harter Spiegel
	// werden, sonst bricht die SSR-Spiegelung der Leuchtkanten die Palette in weiße Streifen.
	ROUGHNESS = clamp(rough, 0.25, 0.95);
	METALLIC = metallic_base;
	SPECULAR = 0.5;
	EMISSION = min(emission, vec3(0.8));
}
