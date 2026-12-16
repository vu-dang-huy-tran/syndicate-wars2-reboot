// street_common.gdshaderinc – Korn und Wetter der FREIFORM-Straßen (road_surface, paving_surface, open_ground).
//
// WARUM EINE KOPIE: street_surface.gdshader (die Rasterstadt) bleibt bis Phase 4 unangetastet. Die gezeichneten
// Straßen sollen im selben Regen trotzdem EXAKT dieselben Pfützen, Wellen, Einschlagringe, denselben Glanz und
// dasselbe Korn zeigen – sonst sieht man an jeder Grenze zwischen Raster- und Freiform-Belag eine Naht.
// Deshalb stehen die vier Funktionen unten WÖRTLICH wie in street_surface.gdshader, und die Wetterzeilen aus dessen
// fragment() stehen wörtlich zwischen den Marken "VERBATIM <name>" und "END VERBATIM".
// tools/freeform_tests/shader_drift_check.py vergleicht beides textuell und schlägt bei jeder Abweichung an:
// Wer street_surface ändert, muss diese Datei nachziehen (oder umgekehrt).
//
// Uniforms mit denselben Namen wie in street_surface: material_library.set_street_wetness / register_weather
// setzen "wetness" und "rain_ripples" auf allen Materialien der Registry, die Texturen kommen aus materials.ground.

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;   // feines Korn (nahtloses Rauschen)
uniform sampler2D puddle_tex : filter_linear_mipmap, repeat_enable;  // hell = trocken, dunkel = Pfütze
uniform float wetness = 1.0;              // 0 = staubtrocken, 1 = nach kräftigem Regen
uniform float rain_ripples = 1.0;         // Stärke der Einschlagringe (folgt der Regenstärke)
uniform float fine_puddles = 0.6;         // kleine Regenpfützen bei starkem Regen: 0 = aus, 1 = volle Maske
uniform float patch_lane = 3.0;          // Flicken-Zelle quer = Spurbreite (wie street_surface; Freiform setzt es nicht)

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

// ---------------------------------------------------------------------------------------------------------------
// Hilfsfunktionen um die wörtlichen Zeilen aus street_surface.fragment() – nur die Verpackung ist neu.
// ---------------------------------------------------------------------------------------------------------------

// Korn in Weltkoordinaten: x = grob (3-m-Kachel), y = fein (0,8-m-Kachel).
vec2 street_grain(vec2 p) {
	// VERBATIM grain
	float grain = texture(grain_tex, p / 3.0).r;
	float grain_fine = texture(grain_tex, p / 0.8 + vec2(0.37, 0.71)).r;
	// END VERBATIM
	return vec2(grain, grain_fine);
}

// Trockenmaske: 0 = Pfütze, 1 = trocken. fine_ok (feine Regenpfützen, nur auf Asphalt) darf NUR aus Uniforms oder
// Konstanten kommen – die zwei zusätzlichen Taps brauchen einheitlichen Kontrollfluss für die Mip-Wahl.
float street_dry(vec2 p, bool fine_ok) {
	// VERBATIM puddles
	float mask = texture(puddle_tex, p / 20.0).r;
	float dry = smoothstep(wetness * 0.5, wetness * 0.5 + 0.38, mask);  // 0 = Pfütze, 1 = trocken
	// END VERBATIM
	// VERBATIM fine_amount
	float fine = clamp((wetness - 0.55) / 0.35, 0.0, 1.0) * fine_puddles;
	// END VERBATIM
	if (fine > 0.001 && fine_ok) {
		// VERBATIM fine_puddles
		float m2 = texture(puddle_tex, p / 4.5 + vec2(0.13, 0.61)).r;
		float m3 = texture(puddle_tex, p / 9.0 + vec2(0.71, 0.29)).r;
		float dry2 = smoothstep(0.3, 0.6, max(m2, m3));  // 0 = Pfütze, 1 = trocken
		dry = min(dry, mix(1.0, dry2, fine));
		// END VERBATIM
	}
	return dry;
}

// Nässe zum Schluss über alles: dunkler, glatter, auf den Wasserflächen laufen Wellen und Einschlagringe.
// skin: 1 = Asphalt (spiegelt), 0,7 = Beton (saugt). track: Radspur-Deckung (dickerer Wasserfilm).
// Liefert true, wenn die Normale gestört wurde; shaped ist dann die WELT-Normale – die Umrechnung in den
// View-Raum (VIEW_MATRIX gibt es nur in fragment()) macht der Aufrufer mit der wörtlichen Zeile von dort.
// LICHTSPUREN (street_gloss.gdshaderinc): px = Meter je Bildpunkt; gloss / gloss_grad gehen an die Varyings
// gloss_k / gloss_n – die Zuweisung macht ebenfalls der Aufrufer (Varyings nur in fragment()).
bool street_wet(vec2 p, float dry, float track, float skin, vec3 world_normal, float px,
		inout vec3 albedo, inout float roughness, inout float specular, out vec3 shaped,
		out vec3 gloss, out vec2 gloss_grad) {
	shaped = world_normal;
	gloss = vec3(0.0);
	gloss_grad = vec2(0.0);
	// VERBATIM wet_amount
	float pool = 1.0 - dry;
	float wet = clamp(wetness * (0.30 + 0.70 * pool + 0.25 * track * (1.0 - pool)), 0.0, 1.0);  // Radspur: dickerer Film
	if (world_normal.y > 0.5 && wet > 0.01) {
	// END VERBATIM
		// VERBATIM wet_body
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
		// END VERBATIM
		// VERBATIM gloss_body
		gloss = street_gloss_weight(p, wetness, rain_ripples, pool, track, skin, px);
		gloss_grad = street_gloss_slope(p, rain_ripples, pool, px);
		// END VERBATIM
		// um die GEOMETRIE-Normale gestört, nicht um die Senkrechte (Gelände: Fahrbahn und Gehweg sind geneigt)
		shaped = normalize(normalize(world_normal) + vec3(-grad.x, 0.0, -grad.y));
		return true;
	}
	return false;
}
