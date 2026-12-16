// street_surface.gdshader – Straßen und Gehwege im Stil von Syndicate Wars, komplett in Weltkoordinaten gezeichnet:
//   Fahrbahn:  dunkler, körniger Asphalt mit nassen Pfützen, hellerer Rinnstein an den Bordsteinen, weiße
//              gestrichelte Randlinien, leuchtende gelbe Doppelstriche in der Mitte (Rahmen-Form wie "0"),
//              neongrün leuchtende Zebrastreifen vor jeder Kreuzung. Kreuzungen selbst bleiben frei.
//   Gehweg (sidewalk = true): große Betonplatten mit Fugen und leicht unterschiedlichem Ton, dunklere Bordsteinkante.
// Die Maße (Blockraster, Straßenbreite, Zebrastreifen) setzt material_library.gd aus config.gd.
//
// NÄSSE (wetness, rain_ripples; gesteuert von weather.gd über material_library.set_street_wetness):
// Die Pfützen wachsen und trocknen mit dem Wetter, nasser Asphalt wird dunkler und glatter, und die
// Wasserflächen bekommen bewegte Wellen als NORMALEN. Das ist der Punkt, an dem die ohnehin eingeschaltete
// Screen-Space-Spiegelung (SSR) etwas zu tun bekommt: Auf einer spiegelglatten Fläche steht das Neon-Abbild
// still und sieht aus wie Lack, erst die Wellen lassen es zerlaufen. Kostet nur Rechenzeit im Shader.
//
// ERGÄNZUNGEN (Paket street-surface-extras): mehr Leben zwischen den Markierungen – ohne neues Material, ohne
// Draw Call, ohne GDScript; die neuen Uniforms haben Vorgaben, die sidewalk_variant-Duplikate übernehmen sie automatisch.
//   RADSPUREN:     je Fahrspur zwei polierte Bänder bei |across| 0,8 und 1,95 m (Autos fahren bei LANE_OFFSET 1,5 m).
//                  Feinkorn beruhigt, etwas dunkler, glatter, mit dickerem Wasserfilm: im Laternenpool und in der
//                  Neon-Spiegelung zwei ruhige Streifen; in echten Pfützen verschwinden sie (gewollt). Frei von
//                  Mittelstrich (< 0,22), Randlinie (2,22..2,34) und Rinnstein (> 2,55); vor Zebrastreifen laufen sie aus.
//   TEERFLICKEN:   scharfkantige Rechtecke 1–3 m × 0,7–1,7 m aus einem Hash je 8-m-Zelle und Fahrspur (kein Textur-
//                  Tap), glatter und 20–35 % dunkler. Rechteckig, damit sie sich von den weichen Pfützenblobs abheben;
//                  sie folgen der Fahrtrichtung und ragen nie in Kreuzungen. Markierungen und Rinnstein liegen darüber.
//   FEINE PFÜTZEN: erst bei kräftigem Regen (wetness > 0,55) kommen ~1-m-Pfützen dazu: Schnitt zweier kleiner Masken,
//                  damit sie sparsam bleiben (~7 % der Fläche). Bei WET_FLOOR 0,22 ist der Anteil exakt 0 = Baseline.
//                  ACHTUNG: puddle_tex ist praktisch zweistufig (0,08 in der Pfütze, 0,9 trocken, schmaler Übergang) –
//                  eine Schwelle darauf wirkt wie ein Schalter, nicht wie ein Regler.
//   GULLIDECKEL:   auf dem Gehweg alle 12 m (along = 0, ±12, ±24: nie in der Blockecke, nie unter den Laternen bei
//                  ±14,8) ein runder Gusseisendeckel Ø 0,72 m dicht hinter der Bordsteinkante: dunkel, helle Randfase,
//                  Schlitze quer zur Kante, die per fwidth zum Mittelton ausblenden, sobald ein Pixel > 5 cm deckt.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft

#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)
#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

uniform bool sidewalk = false;
uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;   // feines Korn (nahtloses Rauschen)
uniform sampler2D puddle_tex : filter_linear_mipmap, repeat_enable;  // hell = trocken, dunkel = Pfütze
uniform float block_spacing = 33.0;
uniform float street_half_width = 3.0;
uniform float street_limit = 50.0;        // Mittellinien bis zu diesem Betrag sind echte Straßen
uniform float crosswalk_offset = 1.0;     // Abstand der Zebrastreifen vom Kreuzungsrand
uniform float crosswalk_width = 3.0;
uniform float sidewalk_half = 13.5;       // halbe Kantenlänge eines Gehweg-Blocks
uniform vec2 plaza_center = vec2(0.0);    // Wahrzeichen-Platz: Mitte der Platte (Weltkoordinaten x, z) ...
uniform float plaza_half = 0.0;           // ... und halbe Kantenlänge; 0 = normaler Block im Raster
uniform vec3 asphalt_color : source_color = vec3(0.15, 0.15, 0.16);
uniform vec3 gutter_color : source_color = vec3(0.3, 0.3, 0.31);
uniform vec3 slab_color : source_color = vec3(0.47, 0.46, 0.43);
uniform vec3 curb_color : source_color = vec3(0.3, 0.3, 0.31);
uniform vec3 center_line_color : source_color = vec3(1.0, 0.7, 0.1);
uniform vec3 edge_line_color : source_color = vec3(0.86, 0.88, 0.92);
uniform vec3 crosswalk_color : source_color = vec3(0.3, 1.0, 0.35);
uniform float marking_glow = 2.2;
uniform float wetness = 1.0;              // 0 = staubtrocken, 1 = nach kräftigem Regen
uniform float rain_ripples = 1.0;         // Stärke der Einschlagringe (folgt der Regenstärke)
uniform float track_inner = 0.8;         // Radspur innen (|quer| ab Straßenmitte), material_library: Spur - 0,95
uniform float track_outer = 1.95;        // Radspur außen: Spur + 0,95
uniform float patch_lane = 3.0;          // Flicken-Zelle quer = Spurbreite
uniform float track_strength = 1.0;       // Radspuren: 0 = aus, 1 = voll
uniform float patch_strength = 1.0;       // Teerflicken: 0 = aus, 1 = voll
uniform float fine_puddles = 0.6;         // kleine Regenpfützen bei starkem Regen: 0 = aus, 1 = volle Maske

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float street_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Teerflicken: je 8-m-Zelle und Fahrspur höchstens ein Rechteck (1–3 m lang, 0,7–1,7 m breit), Lage und Größe aus
// dem Hash der Zelle; ~34 % der Zellen tragen eins (zusammen 3–4 % der Fahrbahn). lane_uv = (entlang, quer + hw),
// seed macht jede Straße anders. Liefert x = Deckung (weicher Rand 6 cm), y = Ton (0,5 frisch .. 0,68 verblasst).
vec2 street_patch(vec2 lane_uv, vec2 seed) {
	vec2 cell_size = vec2(8.0, patch_lane);
	vec2 cell = floor(lane_uv / cell_size);
	vec2 key = cell + seed;
	float tone = 0.5 + 0.18 * street_hash(key + vec2(31.0, 9.0));
	if (street_hash(key + vec2(3.7, 1.3)) > 0.34) {
		return vec2(0.0, tone);
	}
	vec2 f = lane_uv - cell * cell_size;  // 0 .. cell_size
	vec2 sz = vec2(1.0 + 2.0 * street_hash(key + vec2(11.0, 11.0)), 0.7 + 1.0 * street_hash(key + vec2(23.0, 23.0)));
	vec2 pos = cell_size * 0.5 + (vec2(street_hash(key + vec2(5.0, 5.0)), street_hash(key + vec2(7.0, 7.0))) - 0.5) * (cell_size - sz - 0.4);
	vec2 dd = abs(f - pos) - sz * 0.5;
	return vec2(1.0 - smoothstep(-0.06, 0.06, max(dd.x, dd.y)), tone);
}

// Steigung eines ruhigen Wellenfeldes (drei schräge Wellenzüge). Direkt als Ableitung hingeschrieben,
// das ist billiger als vier zusätzliche Texturabtastungen für Differenzen.
vec2 street_ripple(vec2 p, float t) {
	vec2 k1 = vec2(3.1, 1.7);
	vec2 k2 = vec2(-1.9, 3.4);
	vec2 k3 = vec2(5.3, -4.1);
	return k1 * cos(dot(p, k1) * 0.35 + t * 1.7) * 0.012
		+ k2 * cos(dot(p, k2) * 0.5 + t * 1.3) * 0.009
		+ k3 * cos(dot(p, k3) * 0.8 + t * 2.6) * 0.004;
}

// Einschlagringe der Regentropfen: je Zelle ein Tropfen, der Ring läuft nach außen und verklingt.
vec2 street_rain_ring(vec2 p, float t) {
	vec2 grid = p * 2.2;
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float r = length(f) + 0.0001;
	float phase = fract(t * 0.8 + street_hash(cell) * 7.13);
	float wave = sin((r - phase * 0.5) * 55.0) * exp(-r * 7.0) * (1.0 - phase);
	return (f / r) * wave * 0.05 * (1.0 - smoothstep(0.35, 0.5, r));
}

#include "res://shaders/street_gloss.gdshaderinc"   // LICHTSPUREN: nasse Straße spiegelt die Lichter vor Ort

void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;
	float grain = texture(grain_tex, p / 3.0).r;
	float grain_fine = texture(grain_tex, p / 0.8 + vec2(0.37, 0.71)).r;
	// Pfützen wachsen und trocknen: die Schwelle auf der Maske wandert mit der Nässe, der Rand bleibt weich
	float mask = texture(puddle_tex, p / 20.0).r;
	float dry = smoothstep(wetness * 0.5, wetness * 0.5 + 0.38, mask);  // 0 = Pfütze, 1 = trocken
	// Feine Regenpfützen (nur Fahrbahn): erst ab wetness 0,55 (bei WET_FLOOR 0,22 exakt 0 -> Baseline-Look). Schnitt
	// zweier kleiner Masken (4,5-m- und 9-m-Kachel): Pfütze nur, wo BEIDE dunkel sind – sparsame, klar getrennte
	// ~1-m-Pfützen statt einer halb überfluteten Straße. Die Bedingung hängt nur von Uniforms ab (einheitlicher
	// Kontrollfluss, saubere Mip-Wahl der beiden zusätzlichen Taps, die nur bei Regen anfallen).
	float fine = clamp((wetness - 0.55) / 0.35, 0.0, 1.0) * fine_puddles;
	if (fine > 0.001 && !sidewalk) {
		float m2 = texture(puddle_tex, p / 4.5 + vec2(0.13, 0.61)).r;
		float m3 = texture(puddle_tex, p / 9.0 + vec2(0.71, 0.29)).r;
		float dry2 = smoothstep(0.3, 0.6, max(m2, m3));  // 0 = Pfütze, 1 = trocken
		dry = min(dry, mix(1.0, dry2, fine));
	}
	float px = fwidth(p.x) + fwidth(p.y);  // Meter je Bildpunkt (grob) – blendet feine Struktur in der Ferne aus
	// Stadtteil-Karte C: Stil (Belag und Farben der Markierungen) und Zustand der Fahrbahn (arm = verblasst, dunkel)
	vec4 style_c = gr_style_c(p);
	int rsid = sw2_decay > 0.001 ? gr_style_of(style_c) : 0;
	float road_k = gr_road_k(style_c);
	float glow_k = clamp(road_k, 0.0, 1.35);
	float track = 0.0;  // Radspur-Deckung (Fahrbahn); der Nässe-Block gibt der Spur einen dickeren Wasserfilm
	float cover = 0.0;  // Gullideckel-Deckung (Gehweg)
	vec3 albedo;
	vec3 emission = vec3(0.0);
	float roughness;
	float specular = 0.5;
	float gutter_near = 0.0;   // 0..1: Nähe zum Rinnstein (dort sammelt sich der Müll)

	if (sidewalk) {
		if (world_normal.y < 0.5) {
			// Seitenfläche des Bordsteins
			albedo = curb_color * (0.75 + 0.5 * grain);
			roughness = 0.8;
		} else {
			vec2 block = p - round(p / block_spacing) * block_spacing;  // relativ zur Blockmitte
			float edge = sidewalk_half - max(abs(block.x), abs(block.y));
			if (plaza_half > 0.0) {
				// große Platte über mehrere Blöcke: Bordstein nur am eigenen Rand, nicht im Blockraster
				vec2 from_center = p - plaza_center;
				edge = plaza_half - max(abs(from_center.x), abs(from_center.y));
			}
			// Betonplatten 1,5 m mit Fugen und leicht unterschiedlichem Ton
			vec2 tile = p / 1.5;
			vec2 f = fract(tile);
			float grout = max(step(f.x, 0.035), step(f.y, 0.035));
			float tone = street_hash(floor(tile)) * 0.2 - 0.1;
			albedo = slab_color * (0.72 + 0.35 * grain + 0.18 * grain_fine + tone);
			albedo = mix(albedo, albedo * 0.35, grout);
			// Gullideckel: alle 12 m entlang der Bordsteinkante (along = 0, ±12, ±24 – nie in der Blockecke, nie unter den
			// Laternen bei ±14,8) ein runder Gusseisendeckel Ø 0,72 m, Mitte 0,82 m hinter der Kante (Bordstein endet bei 0,4).
			// Wahrzeichen-Platten: dieselbe Regel am Plattenrand (rel = from_center). Deckel näher als 1,8 m an einer Ecke
			// entfallen – dort wechselt die Kantenachse und der Kreis würde zerschnitten.
			vec2 rel = (plaza_half > 0.0) ? (p - plaza_center) : block;
			float half_len = (plaza_half > 0.0) ? plaza_half : sidewalk_half;
			float edge_along = (abs(rel.x) > abs(rel.y)) ? rel.y : rel.x;
			float cover_at = round(edge_along / 12.0) * 12.0;
			float la = edge_along - cover_at;
			float r = length(vec2(la, edge - 0.82));
			float aa = max(px, 0.005);
			if (abs(cover_at) < half_len - 1.8) {
				cover = 1.0 - smoothstep(0.36 - aa, 0.36 + aa, r);
			}
			if (cover > 0.001) {
				float rim = smoothstep(0.29, 0.31, r);  // helle Randfase außen (5 cm)
				// Schlitze quer zur Kante, 20-cm-Teilung; deckt ein Pixel mehr als ~5 cm, bleibt nur der Mittelton (kein Moiré)
				float slots = step(0.5, fract(la * 5.0 + 0.25)) * (1.0 - rim);
				slots = mix(slots, 0.5 * (1.0 - rim), smoothstep(0.04, 0.09, px));
				vec3 iron = slab_color * 0.47 * (0.85 + 0.3 * grain);
				iron *= (1.0 - 0.2 * slots) * (1.0 + 0.3 * rim);
				albedo = mix(albedo, iron, cover);
			}
			// Bordsteinkante: dunklerer Streifen mit heller Oberkante
			if (edge < 0.4) {
				albedo = curb_color * (0.75 + 0.5 * grain);
				albedo *= 1.0 + step(edge, 0.06) * 0.35;
			}
			roughness = mix(0.25, 0.8, dry);
			roughness = mix(roughness, 0.4, cover);  // Gusseisen: glatter als Beton
			albedo *= mix(0.75, 1.0, dry);
			// VERFALL: Platten verschieden verwittert, Flecken, Risse, kaputte Platten, Unkraut, Müll
			gr_pavement(p, floor(tile), grout, edge, albedo, roughness, emission);
		}
	} else {
		vec2 line = (floor(p / block_spacing) + 0.5) * block_spacing;
		vec2 d = p - line;  // x: Abstand zur Nord-Süd-Straßenmitte, y: zur Ost-West-Straßenmitte
		bool ns = abs(d.x) < street_half_width && abs(line.x) < street_limit;
		bool ew = abs(d.y) < street_half_width && abs(line.y) < street_limit;

		// Körniger Asphalt; Pfützen dunkler und glatt (spiegeln)
		albedo = asphalt_color * (0.45 + 0.8 * grain + 0.45 * grain_fine);
		albedo *= mix(0.55, 1.0, dry);
		roughness = mix(0.05, 0.85, dry);
		gr_road_base(rsid, p, 1.0 - smoothstep(0.08, 0.25, px), albedo, roughness);   // Belag je Stadtteil (Kopfstein, Schotter, Beton …)

		if ((ns && !ew) || (ew && !ns)) {
			float across = ns ? d.x : d.y;
			float along = ns ? p.y : p.x;
			float to_junction = abs(ns ? d.y : d.x);
			float a = abs(across);
			float hw = street_half_width;
			gutter_near = smoothstep(hw - 1.6, hw - 0.1, a);
			float worn = step(mix(0.80, 0.18, clamp(road_k, 0.0, 1.0)), grain_fine);  // abgefahrene Stellen; in armen Vierteln fast alles
			float cross_from = hw + crosswalk_offset;
			float cross_to = cross_from + crosswalk_width;

			// Polierte Radspuren: Autos fahren bei |across| = 1,5 m, die Räder laufen bei ~0,8 und ~1,95 m. Bänder 0,36 m
			// breit mit 8 cm weichem Rand (0,54..1,06 und 1,69..2,21): frei von Mittelstrich und Randlinie. Vor den
			// Zebrastreifen laufen sie aus. Feinkorn raus, etwas dunkler (max ×0,85), glatter – im Laternenpool und in der
			// Neon-Spiegelung zwei ruhige Streifen; in Pfützen (dry = 0) bleibt die Rauheit die der Pfütze.
			track = max(1.0 - smoothstep(0.18, 0.26, abs(a - track_inner)), 1.0 - smoothstep(0.18, 0.26, abs(a - track_outer)));
			track *= track_strength * smoothstep(cross_to - 0.15, cross_to + 0.5, to_junction);
			if (track > 0.001) {
				vec3 polished = asphalt_color * (0.45 + 0.8 * grain + 0.18 * grain_fine) * 0.85 * mix(0.55, 1.0, dry);
				albedo = mix(albedo, polished, track);
				roughness -= 0.12 * track * dry;
			}

			// Teerflicken: scharfkantige Rechtecke je Fahrspur (Zellen entlang der Fahrtrichtung, damit sie nie in die
			// Kreuzung ragen), glatter und dunkler, ohne Feinkorn. Markierungen und Rinnstein überschreiben sie danach.
			vec2 tp = street_patch(vec2(along, across + hw), vec2((ns ? line.x : line.y) * 0.113, ns ? 17.0 : 0.0));
			float patched = tp.x * patch_strength;
			if (patched > 0.001) {
				vec3 tar = asphalt_color * (tp.y + 0.35 * grain) * mix(0.55, 1.0, dry);
				albedo = mix(albedo, tar, patched * 0.9);
				roughness = mix(roughness, 0.65, patched * dry);
			}

			// Rinnstein entlang der Bordsteine, dunkle Rinne direkt an der Kante
			if (a > hw - 0.45) {
				albedo = gutter_color * (0.7 + 0.5 * grain) * mix(0.7, 1.0, dry);
				albedo *= 1.0 - step(hw - 0.08, a) * 0.5;
				roughness = mix(0.2, 0.8, dry);
			}

			if (to_junction > cross_from + 0.15 && to_junction < cross_to - 0.15 && a < hw - 0.15) {
				// Neongrüne Zebrastreifen: Balken in Fahrtrichtung, heller Kern
				float u = fract((across + hw) / 0.6);
				if (u > 0.12 && u < 0.62) {
					float core = 1.0 - abs(u - 0.37) / 0.25;
					vec3 stripe = mix(gr_marking(rsid, 2, crosswalk_color), vec3(0.85, 1.0, 0.85), step(0.6, core));
					albedo = stripe * 0.6;
					emission = stripe * marking_glow * (0.75 + 0.25 * core) * worn * glow_k;
					roughness = 0.5;
				}
			} else if (to_junction > cross_to + 0.6) {
				// Weiße gestrichelte Randlinien
				if (abs(a - (hw - 0.72)) < 0.06 && fract(along / 1.1) < 0.55) {
					albedo = mix(albedo, gr_marking(rsid, 1, edge_line_color), worn);
					emission = gr_marking(rsid, 1, edge_line_color) * 0.45 * worn * glow_k;
					roughness = 0.5;
				}
				// Gelbe Doppelstriche: zwei Balken, an beiden Enden verbunden
				float period = 2.4;
				float dash_length = 1.2;
				float local_along = fract(along / period) * period;
				if (local_along < dash_length && a < 0.22) {
					bool bar = a > 0.11;
					bool cap = local_along < 0.1 || local_along > dash_length - 0.1;
					if (bar || cap) {
						albedo = gr_marking(rsid, 0, center_line_color) * 0.8;
						emission = gr_marking(rsid, 0, center_line_color) * marking_glow * worn * glow_k;
						roughness = 0.4;
					}
				}
			}
		}
	}

	// VERFALL der Fahrbahn: Tonwolken, Staub, Öl, Schlaglöcher, Risse, Müll – über den Markierungen, damit auch sie
	// verdreckt sind; wo der Dreck die Fläche abdunkelt, leuchtet die Neonmarkierung entsprechend schwächer.
	if (!sidewalk) {
		vec3 before = albedo;
		vec3 style_glow = vec3(0.0);   // Leuchtanteile der Stadtteil-Optik (Glitzer, Ölschimmer): nicht mit abdunkeln
		gr_asphalt(p, gutter_near, albedo, roughness, style_glow);
		emission = emission * mix(1.0, clamp(dot(albedo, vec3(1.0)) / max(dot(before, vec3(1.0)), 0.001), 0.0, 1.0), 0.85) + style_glow;
	}

	vec3 gloss = vec3(0.0);       // LICHTSPUREN (street_gloss.gdshaderinc): Gewicht, Pfützenanteil, Regentupfer
	vec2 gloss_grad = vec2(0.0);  // Steigung der Wasseroberfläche für die Spur
	// Nässe zum Schluss über alles: dunkler, glatter, und auf den Wasserflächen laufen Wellen.
	// In der Pfütze am stärksten, auf dem übrigen Belag nur ein Film.
	float pool = 1.0 - dry;
	float wet = clamp(wetness * (0.30 + 0.70 * pool + 0.25 * track * (1.0 - pool)), 0.0, 1.0);  // Radspur: dickerer Film
	if (world_normal.y > 0.5 && wet > 0.01) {
		float skin = sidewalk ? 0.7 : 1.0;  // Beton saugt, Asphalt spiegelt
		albedo *= mix(1.0, 0.60, wet * skin);
		// Ferne Ringe sind kleiner als ein Pixel. Ihre Energie wird breiter reflektiert.
		float detail = 1.0 - smoothstep(0.02, 0.05, px);
		roughness = mix(roughness, mix(0.165, 0.105, detail), wet * skin);
		specular = mix(0.5, 0.73, wet * skin);
		vec2 grad = street_ripple(p, TIME) * (0.12 + 0.27 * pool);
		if (rain_ripples > 0.01) {
			grad += street_rain_ring(p, TIME) * (rain_ripples * detail);
		}
		grad *= wet * skin;
		gloss = street_gloss_weight(p, wetness, rain_ripples, pool, track, skin, px);
		gloss_grad = street_gloss_slope(p, rain_ripples, pool, px);
		// um die GEOMETRIE-Normale gestört, nicht um die Senkrechte: auf dem Gelände (terrain.gd) sind Fahrbahn und
		// Gehweg geneigt – mit (0, 1, 0) als Grundlage wären sie für Licht und Spiegelung wieder flach
		vec3 shaped = normalize(normalize(world_normal) + vec3(-grad.x, 0.0, -grad.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
	}
	gloss_k = gloss;
	gloss_n = street_gloss_normal(world_normal, gloss_grad, VIEW_MATRIX);

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission;
}

#include "res://shaders/street_gloss_light.gdshaderinc"   // light(): Lichtspuren auf nassem Belag
