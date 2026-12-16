// roof_surface.gdshader – DACHPLATTEN der ganzen Stadt (materials.roof in material_library.gd).
//
// Aus der 50°-Kamera ist die Dachplatte die größte Flächenklasse der Stadt: rund 1.000 Platten, bisher ein
// glattes, fast schwarzes Rechteck je Haus. Dieser Shader macht daraus ein Bitumendach, ohne ein zweites
// Material oder einen zusätzlichen Draw Call – es bleibt EIN Material stadtweit, und alles wird aus der
// Weltposition gerechnet (die Box-Meshes haben keine brauchbaren UVs; so passt das Muster auf jede Größe):
//   1. BAHNEN.   Bitumenbahnen von strip_width (1 m) Breite, je Haus in x- oder z-Richtung verlegt und mit
//                eigener Phase (Nachbardächer laufen nicht im Gleichschritt). Jede Bahn hat ihren eigenen Ton
//                (±14 %) – erst dieser Unterschied überlebt die 40-Farben-Palette; ±6 % änderte nur die
//                Dither-Dichte, und die Dächer blieben aus 50 m glatt.
//   2. NÄHTE.    Der Überlappungsstoß zwischen zwei Bahnen ist ein dunkler Streifen (seam, 12 cm). Er wird per
//                fwidth auf mindestens ~1,5 Bildpunkte aufgezogen, damit er aus 26 m eine Linie bleibt statt
//                Sub-Pixel-Flimmern, und ab einer Bahnperiode unter ~4 px in den Flächen-Mittelwert überführt
//                (sonst Moiré in der 100-m-Skyline – Vorlage landmark_casino_tiles.gdshader).
//   3. KORN.     Das Straßenkorn (grain_tex) bei 4 m Kachel: Zellen von ~13 cm, aus 26 m knapp 2 px – lesbar,
//                kein Rauschen. Feiner (2,5 m) wäre aus der Spielhöhe nur noch Grieß.
//   4. FLICKEN.  Teerflicken als Schnittmenge zweier versetzter Abtastungen der Pfützenmaske in verschiedenen
//                Maßstäben, aus einer groben Mip-Stufe (glatte Blobs statt Speckle): rund 11 % der Fläche als
//                0,5–1,5-m-Flecken, matt (Roughness 0.6) und dunkel (×0.55). Ein einzelner Schwellwert auf der
//                fast binären Maske träfe die halbe Platte.
//   5. PFÜTZEN.  Dieselbe Maske und dieselbe Nässe-Formel wie street_surface.gdshader: Dach und Straße stehen
//                im selben Regen, weather.gd zieht beide über material_library.set_street_wetness nach. In der
//                Pfütze wird die Fläche dunkler (×0.6), spiegelglatt (Roughness 0.03, Specular 1.0) und
//                bekommt bewegte Wellen plus Regenringe als NORMALEN – dort spiegelt sich die Neon-Skyline der
//                Radiance-Map (reflection_sky) und, wo SSR trifft, eine höhere Fassade dahinter. Der Nässe-Zweig
//                samt TIME-Termen läuft nur, wo wet > 0.01: trocken kostet die Platte zwei Texturabtastungen
//                für Korn und Maske (plus zwei für die Flicken).
//   6. EIGENLEUCHTEN. Albedo × self_glow (0.22) ≈ 0.04–0.07, in der Pfütze auf 30 % – kein Leuchten, nur die
//                Stufe über dem Palettenschwarz, damit Bahnen und Flicken überhaupt lesbar sind.
// SEITEN und UNTERSEITEN (Normale nicht nach oben) zweigen VOR den Flicken-/Pfützenabtastungen ab: Stirnkanten,
// Balkonplatten, Schildrücken, Türblätter, Sturzbalken und Kübelwände (alles nimmt materials.roof) sehen aus
// wie bisher, nur mit Korn – und tasten die Pfützenmaske nie ab.
// JE INSTANZ ANDERS: Der Ursprung der Modellmatrix – im VERTEX-Shader gelesen, denn bei MultiMesh (Hofkübel)
// steckt nur dort die Transform der einzelnen Instanz – liefert Bahnrichtung, Phase und Grundton.
// ABSICHTLICH OHNE surface_tex- und damage-Uniform: destruction.gd erkennt Fassaden am Fassaden-Shader und
// setzt Trefferschäden nur dort; die Dachplatte wird nie verwechselt (ohne surface_tex liefert _pane_at leer).
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie street_surface)

#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)

uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;   // feines Korn (dieselbe Textur wie die Straße)
uniform sampler2D puddle_tex : filter_linear_mipmap, repeat_enable;  // hell = trocken, dunkel = Pfütze (wie die Straße)
uniform vec3 base_color : source_color = vec3(0.20, 0.20, 0.24);     // Bitumen der Oberseite (angehoben: sonst frisst die Palette alles)
uniform vec3 side_color : source_color = vec3(0.16, 0.16, 0.19);     // Seiten und Unterseiten – der alte Dachton
uniform float strip_width = 1.0;       // Breite einer Bitumenbahn in Metern
uniform float seam = 0.12;             // Breite des dunklen Stoßes in Metern (wird auf mindestens ~1,5 px aufgezogen)
uniform float patch_strength = 1.0;    // 0 = keine Teerflicken
uniform float self_glow = 0.22;        // Eigenleuchten × Albedo: gegen das Palettenschwarz, kein Leuchten (nie über 0.35)
uniform float wetness = 1.0;           // 0 = staubtrocken, 1 = nach kräftigem Regen (setzt weather.gd über material_library)
uniform float rain_ripples = 1.0;      // Stärke der Einschlagringe (folgt der Regenstärke)

varying vec3 world_pos;
varying vec3 world_normal;
varying flat vec2 v_seed;   // Ursprung dieser Instanz (x, z); flat = exakt derselbe Wert in jedem Bildpunkt
varying flat vec2 v_inst;   // zwei Würfe je Instanz: x = Bahnrichtung und Phase, y = Grundton

// Hash, der auch mit großen Weltkoordinaten (±500 m) sauber bleibt – sin(dot(...)) kippt dort in Rundungsrauschen.
float roof_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_seed = MODEL_MATRIX[3].xz;   // bei MultiMesh: diese Instanz (foliage.gdshader liest es genauso)
	v_inst = vec2(roof_hash(v_seed), roof_hash(v_seed + vec2(1.7, 1.7)));
}

// --- wörtlich aus street_surface.gdshader (kein gemeinsames Include: die Boden-Shader entstehen parallel) ---
float street_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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
	return (f / r) * wave * 0.05;
}
// --- Ende der Kopie ---

void fragment() {
	vec2 p = world_pos.xz;
	// Bildpunkt-Fußabdruck in Metern (x, z), VOR den Verzweigungen gerechnet: Ableitungen sind nur dort
	// verlässlich, wo alle vier Bildpunkte eines Quads denselben Weg nehmen.
	vec2 dp = fwidth(p);

	if (world_normal.y <= 0.5) {
		// SEITEN und UNTERSEITEN: Stirnkanten der Platten, Balkonplatten von unten, Schildrücken, Türblätter,
		// Kübelwände. Nur Korn, triplanar gewählt – auf senkrechten Flächen zöge die xz-Projektion Streifen.
		vec2 sp = (abs(world_normal.y) > 0.5) ? p : ((abs(world_normal.x) > abs(world_normal.z)) ? world_pos.zy : world_pos.xy);
		float side_grain = texture(grain_tex, sp / 4.0).r;
		vec3 side = side_color * (0.85 + 0.3 * side_grain);
		ALBEDO = side;
		ROUGHNESS = 0.9;
		SPECULAR = 0.4;
		EMISSION = side * 0.1;
	} else {
		// OBERSEITE --------------------------------------------------------------------------------------
		// 1. Bahnen: Richtung und Phase je Haus, Ton je Bahn. u läuft QUER zu den Bahnen (über die Nähte).
		bool along_x = v_inst.x < 0.5;
		float u = (along_x ? p.y : p.x) + v_inst.x * 7.3;
		float su = u / strip_width;
		float px = max((along_x ? dp.y : dp.x) / strip_width, 1e-4);   // Bildpunkt-Fußabdruck in Bahnbreiten
		float strip_id = floor(su);
		float tone = roof_hash(vec2(strip_id, v_inst.x * 37.0)) * 0.28 - 0.14;   // ±14 % je Bahn
		tone *= 1.0 - smoothstep(0.5, 1.0, px);   // unter 2 px je Bahn wäre der Bahnton nur noch Pixelrauschen

		// 2. Naht: mindestens ~1,5 px breit; ab ~4 px Bahnperiode in den Flächen-Mittelwert (= Nahtanteil w)
		//    überführt, damit die Skyline keine Moiré-Streifen zeigt und die Platte beim Zoomen nicht springt.
		float w = min(max(seam / strip_width, 1.5 * px), 0.35);
		float seam_mask = 1.0 - smoothstep(w, w + px, fract(su));
		seam_mask = mix(seam_mask, w, smoothstep(0.15, 0.3, px));

		// 3. Korn
		float grain = texture(grain_tex, p / 4.0).r;

		// 4. Teerflicken: Schnittmenge zweier versetzter Abtastungen der Pfützenmaske (Kacheln 7 m und 4,3 m) aus
		//    Mip-Stufe 4 (16 px): die feinen Oktaven der Maske fallen weg, übrig bleiben glatte Blobs von 0,5–1,5 m
		//    statt Speckle – Teerflicken, kein Schmutz. Schwellen so gemessen, dass ~11 % der Fläche Flicken sind.
		float pa = textureLod(puddle_tex, p / 7.0 + vec2(0.41, 0.17) + v_seed * 0.021, 4.0).r;
		float pb = textureLod(puddle_tex, p / 4.3 + vec2(0.73, 0.29), 4.0).r;
		float patch = (1.0 - smoothstep(0.4, 0.55, pa)) * (1.0 - smoothstep(0.4, 0.55, pb)) * patch_strength;

		// Grundton je Haus ±6 %, Bahnton, Korn, Naht ×0.45, Flicken ×0.55 und matt
		float inst_tone = 1.0 + (v_inst.y - 0.5) * 0.12;
		vec3 albedo = base_color * inst_tone * (1.0 + tone) * (0.75 + 0.5 * grain);
		albedo *= mix(1.0, 0.45, seam_mask);
		albedo *= mix(1.0, 0.55, patch);
		float roughness = mix(0.9, 0.6, patch);
		float specular = 0.4;
		gr_roof(p, albedo, roughness);   // VERFALL: Tonwolken, Rostfahnen, Moos, Risse

		// 5. Pfützen – die Formel von street_surface, Maske in 12-m-Kacheln mit Versatz je Haus
		float mask = texture(puddle_tex, p / 12.0 + v_seed * 0.013).r;
		float dry = smoothstep(wetness * 0.5, wetness * 0.5 + 0.38, mask);   // 0 = Pfütze, 1 = trocken
		float pool = 1.0 - dry;
		// Nässefilm auf der Fläche (30 %), NICHT auf den Flicken (die bleiben matt-dunkel); in der Pfütze voll
		float wet = clamp(wetness * (0.30 * (1.0 - patch) + 0.70 * pool), 0.0, 1.0);
		if (wet > 0.01) {
			albedo *= mix(1.0, 0.60, wet);
			roughness = mix(roughness, 0.03, wet);
			specular = mix(0.4, 1.0, wet);
			vec2 grad = street_ripple(p, TIME) * (0.30 + 0.70 * pool);
			if (rain_ripples > 0.01) {
				grad += street_rain_ring(p, TIME) * rain_ripples;
			}
			grad *= wet;
			vec3 shaped = normalize(vec3(-grad.x, 1.0, -grad.y));
			NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
		}

		ALBEDO = albedo;
		ROUGHNESS = roughness;
		SPECULAR = specular;
		// 6. Eigenleuchten: nur die Stufe über Schwarz; in der Pfütze auf 30 %, damit die Spiegelung Kontrast hat
		EMISSION = albedo * self_glow * mix(0.3, 1.0, dry);
	}
}
