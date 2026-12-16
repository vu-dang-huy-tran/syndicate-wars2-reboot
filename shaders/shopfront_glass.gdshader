// shopfront_glass.gdshader – SCHAUFENSTER im Erdgeschoss (building_builder._add_shopfront, gut die Hälfte aller
// Straßenfronten). Bisher war die Scheibe eine einfarbige Leuchtfläche (emissive(glass_color, 0.9)). Jetzt liest sie
// aus 26–100 m als Ladenfront:
//   Sprossen     – dunkle Metallstege im Takt von 1,2 m, symmetrisch zur Frontmitte
//   Sockelband   – die unteren 30 cm dunkel, wie eine Brüstung unter der Scheibe
//   Lichtleiste  – die obersten 12 cm hell (Glasfarbe halb nach Weiß, Energie 1.4): die EINZIGE Spitze der Fläche,
//                  knapp unter der Glow-Schwelle 1.6 – auf 1000 Fronten darf nichts ausbluten
//   Regalware    – farbige Zellen 0,3 × 0,4 m in drei Tönen um die Glasfarbe (Farbton ±0.08, Helligkeit 0.8..1.15),
//                  ein Fünftel leer (dunkle Rückwand statt schwarzer Löcher), auf Regalbrettern im Takt von 0,8 m.
//                  Die Ware liegt PARALLAKTISCH 25 cm hinter der Scheibe (Blickrichtung in die Wandebene projiziert,
//                  wie beim Interior Mapping der Fassade): dreht man die Kamera, wandert sie waagerecht gegen die
//                  Sprossen – Tiefe ohne ein einziges Dreieck mehr.
//   Glas         – Fresnel-gewichtete Neon-Spiegelung (neon_reflection.gdshaderinc) plus der schräge Sheen-Streifen
//                  der Fassade, beides additiv und geklemmt: Ware (≤ 1.38) + Spiegelung bleibt unter 1.6.
//   Defekte Röhre – 8 % der Fronten (Seed aus der Weltposition) zucken in SCHÜBEN: nur in gut jeder dritten 5-s-Phase
//                  laufen 3-Hz-Aussetzer auf 55 %. Mehr nicht – 1000 dauernd flackernde Fronten machen die Skyline
//                  unruhig. Die Spiegelung flackert nicht mit, sie ist fremdes Licht.
//   Regen        – ab wetness > 0.3 laufen einzelne Rinnsale (6 cm breit, 30 cm lang, 2–3 je 10 m) die Scheibe herab.
//                  wetness/rain_ripples setzt weather.gd über MaterialLibrary.register_weather; gibt es die Registry
//                  (noch) nicht, bleibt wetness 0 und der Regen schläft. Nie als Instanz-Uniform.
// EMISSIONSBUDGET: Mittel der Fläche ≈ 0.8 × Glasfarbe (vorher flach 0.9), die Spitzen liegen höher, die Lichtlache
// auf dem Gehweg (light_pool) ist unverändert. Alles unter 1.5 geklemmt.
// KOORDINATEN: Das Glas ist ein zentriertes BoxMesh wall_box(width, 2.2, 0.08, normal). VERTEX und NORMAL sind im
// fragment() View-Raum, deshalb Varyings: v = local_pos.y + 1.1 ist die Höhe über dem Sockel (0..2.2), die Tangente
// kommt aus der WELT-Normalen (Gebäude sind nie gedreht), u = Meter entlang der Front, 0 in der Frontmitte.
// FERNE: Sprossen, Regalbretter und Zellen werden per fwidth nie dünner als 1,5 Bildpunkte und blenden ab ~3 Bildpunkten
// je Teilung auf ihren Mittelwert – sonst flimmert die halbe Renderauflösung beim Kameraschwenk aus 70 m.
// KEIN ALPHA: das Ausblenden beim Betreten macht GeometryInstance3D.transparency (building_interiors._apply_fade);
// ein Alpha-Modus hier schöbe ~1000 Fenster dauerhaft in die Transparent-Queue.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft

#include "res://shaders/neon_reflection.gdshaderinc"

uniform vec3 glass_color : source_color = vec3(0.7, 0.75, 0.9);  // setzt building_builder._shopfront_material
uniform float depth = 0.25;             // Regalware liegt so weit hinter der Scheibe (Parallaxe)
uniform float mullion_pitch = 1.2;      // Sprossenabstand in Metern
uniform float mullion_width = 0.12;     // Sprossenbreite (mindestens 1,5 Bildpunkte)
uniform float goods_glow = 1.2;         // Grundleuchten der Ware (× Glasfarbe × 0.8..1.15 → Spitze 1.38)
uniform float strip_glow = 1.4;         // Lichtleiste oben – die einzige Spitze
uniform float reflection_strength = 0.3;
uniform float flicker_share = 0.08;     // Anteil der Fronten mit defekter Röhre
uniform float wetness = 0.0;            // 0 = trocken … 1 = Regen (weather.gd über register_weather)
uniform float rain_ripples = 0.0;       // Regenstärke: mehr Rinnsale

varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float sf_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Farbton um die Grauachse drehen (Rodrigues-Rotation) – billiger als HSV hin und zurück. h in Umdrehungen.
// Die Glasfarbe ist zu 55 % nach Warmweiß gezogen, da bleibt bei ±0.08 jeder Kanal positiv; max() nur zur Sicherheit.
vec3 sf_hue(vec3 c, float h) {
	float a = h * 6.28318;
	vec3 k = vec3(0.57735);
	float cs = cos(a);
	return max(c * cs + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cs), vec3(0.0));
}

// Weiche Linie um d = 0 mit Halbbreite half_w (d = Abstand zur Linienmitte in Metern, px = Meter je Bildpunkt):
// nie dünner als 1,5 Bildpunkte, und sobald die Teilung period unter ~3 Bildpunkte fällt, bleibt nur ihr
// Flächenanteil mean übrig – das, was eine Mipmap ohnehin liefern würde. Ohne das flimmern Sprossen und
// Regalbretter aus 70–100 m beim Kameraschwenk.
float sf_line(float d, float half_w, float px, float period, float mean) {
	float hw = max(half_w, px * 0.75);
	float line = 1.0 - smoothstep(hw - px * 0.5, hw + px * 0.5, d);
	float far = smoothstep(period * 0.25, period * 0.4, px);
	return mix(line, mean, far);
}

void fragment() {
	vec3 n = world_nrm;
	vec3 axis = abs(n);
	// Richtung, in der u entlang der Front wächst – von außen gesehen nach rechts, wie facade_uv der Fassade.
	// Ober-/Unterseite der 8-cm-Scheibe (keine waagerechte Normale) nehmen +x, sie sind ohnehin nur Kanten.
	vec3 wall_right = axis.x > 0.5 ? vec3(0.0, 0.0, sign(n.x))
		: (axis.z > 0.5 ? vec3(-sign(n.z), 0.0, 0.0) : vec3(1.0, 0.0, 0.0));
	vec3 origin = MODEL_MATRIX[3].xyz;         // Mitte der Scheibe in Weltkoordinaten
	float seed = sf_hash(origin.xz);           // ein Wurf je Front
	float u = dot(world_pos - origin, wall_right);   // Meter entlang der Front, 0 = Frontmitte
	float v = local_pos.y + 1.1;                     // Höhe über dem Sockel, 0..2.2
	float px_u = fwidth(u);
	float px_v = fwidth(v);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	// ZONEN: Sockelband unten, Lichtleiste oben, dazwischen Glas mit Sprossen
	float plinth = 1.0 - smoothstep(0.30 - px_v, 0.30 + px_v, v);
	float strip = smoothstep(2.08 - px_v, 2.08 + px_v, v);
	float glass_zone = (1.0 - plinth) * (1.0 - strip);
	// Sprossen bei u = ±0.6, ±1.8, … (die Frontmitte ist Scheibe, nicht Steg)
	float mull_d = abs(fract(u / mullion_pitch + 0.5) - 0.5) * mullion_pitch;
	float mullion = sf_line(mull_d, mullion_width * 0.5, px_u, mullion_pitch, mullion_width / mullion_pitch) * glass_zone;
	float glass = glass_zone * (1.0 - mullion);

	// PARALLAXE: der Sehstrahl läuft hinter der Scheibe bis zur Rückwand in Tiefe depth weiter. Die Kamera dreht sich
	// (Q/E), das Vorzeichen kommt aus der Normalen, nicht aus einer Annahme über die Blickrichtung.
	float t_n = max(dot(to_camera, n), 0.2);
	float t_x = dot(-to_camera, wall_right);
	float t_y = -to_camera.y;
	float u_in = u + t_x / t_n * depth;
	float v_in = v + t_y / t_n * depth;

	// REGALWARE: Zellen 0,3 × 0,4 m, je Zelle ein Ton um die Glasfarbe oder leer (dunkle Rückwand)
	vec2 cell_uv = vec2(u_in / 0.3, v_in / 0.4);
	vec2 cell = floor(cell_uv);
	vec2 in_cell = fract(cell_uv);
	float r1 = sf_hash(cell + seed * 37.0 + vec2(3.1, 7.7));
	float r2 = sf_hash(cell + seed * 37.0 + vec2(11.3, 5.9));
	float empty = step(r1, 0.2);
	float tone = (floor(clamp((r1 - 0.2) / 0.8, 0.0, 0.999) * 3.0) - 1.0) * 0.08;   // -0.08, 0, +0.08
	float bright = 0.8 + r2 * 0.35;
	vec3 ware = sf_hue(glass_color, tone) * bright;
	ware *= 0.95 + 0.08 * in_cell.y;   // Oberkante jeder Zelle ein wenig heller: vom Leistenlicht getroffen
	vec3 goods = mix(ware, glass_color * 0.35, empty);
	// Ferne: eine Zelle unter ~3 Bildpunkten hat keine Mipmap – auf den Erwartungswert (0.8 × 0.975 + 0.2 × 0.35)
	float cell_far = smoothstep(0.075, 0.15, max(px_u, px_v));
	goods = mix(goods, glass_color * 0.85, cell_far);
	// Regalbretter: 8 cm dunkle Bretter unter jeder Tierkante (Takt 0,8 m), die Ware steht darauf
	float shelf_d = abs(fract((v_in + 0.04) / 0.8 + 0.5) - 0.5) * 0.8;
	float shelf = sf_line(shelf_d, 0.04, px_v, 0.8, 0.1);
	// Boden (v_in < 0) und Decke (v_in > 2.08) des Ladens statt endlos weiterlaufender Ware
	float floor_m = 1.0 - smoothstep(-px_v, px_v, v_in);
	float ceil_m = smoothstep(2.08 - px_v, 2.08 + px_v, v_in);
	vec3 interior = mix(goods, glass_color * 0.25, floor_m);
	interior = mix(interior, glass_color * 0.5, ceil_m);

	vec3 albedo = mix(glass_color * 0.05, vec3(0.05), shelf);
	vec3 emis = interior * goods_glow * (1.0 - shelf);   // Bretter leuchten nicht
	// Sprossen: dunkles Metall, kein Licht
	albedo = mix(albedo, vec3(0.05), mullion);
	emis *= 1.0 - mullion;
	// Sockelband
	albedo = mix(albedo, vec3(0.08), plinth);
	emis *= 1.0 - plinth;
	// Lichtleiste – die einzige Spitze
	vec3 strip_col = mix(glass_color, vec3(1.0), 0.5) * strip_glow;
	albedo = mix(albedo, vec3(0.2), strip);
	emis = mix(emis, strip_col, strip);

	// DEFEKTE RÖHRE: Schübe (5-s-Phasen, gut jede dritte) mit 3-Hz-Aussetzern auf 55 %
	float flick = 1.0;
	if (seed < flicker_share) {
		float burst = step(sf_hash(vec2(floor(TIME * 0.2), seed * 7.0)), 0.35);
		float drop = step(0.15, sf_hash(vec2(floor(TIME * 3.0), seed * 13.0)));
		flick = mix(1.0, 0.55 + 0.45 * drop, burst);
	}
	emis *= flick;

	// GLAS: Neon-Spiegelung mit Fresnel-Sockel (reines pow(…,3) wäre bei 40° Blick unsichtbar) plus schräger
	// Sheen-Streifen wie auf der Fassade – erst der macht die Scheibe als Glas lesbar. Reklamebänder der Spiegelung
	// liefern bis 2.0, deshalb vor der Addition auf 0.6 geklemmt.
	vec3 mirrored = reflect(-to_camera, n);
	float fresnel = 0.35 + 0.65 * pow(1.0 - clamp(dot(to_camera, n), 0.0, 1.0), 3.0);
	float ru = neon_reflection_u(mirrored, world_pos);
	float rv = world_pos.y * 0.018 - 0.12 - mirrored.y * 0.25;
	vec3 refl = min(neon_reflection(ru, rv), vec3(0.6));
	vec3 sheen_col = vec3(0.55, 0.75, 1.0);
	float sheen = smoothstep(0.93, 1.0, fract((u - world_pos.y) * 0.11)) * 0.35;
	emis += (refl + sheen_col * sheen) * glass * fresnel * reflection_strength * (1.0 + 0.4 * wetness);

	// REGEN: Rinnsale in 0,5-m-Spalten, nur jede sechste bis vierte Spalte führt eines (2–3 je 10 m)
	if (wetness > 0.3) {
		float col = floor(u * 2.0);
		float rc = sf_hash(vec2(col, seed * 19.0));
		float active = step(rc, 0.15 + 0.10 * rain_ripples);
		float lane_x = (col + 0.2 + 0.6 * sf_hash(vec2(col, seed * 23.0 + 1.0))) * 0.5;
		float speed = 0.4 + 0.3 * sf_hash(vec2(col, seed * 29.0 + 2.0));
		float head = 2.3 - fract(TIME * speed + rc * 7.0) * 2.8;   // Tropfenkopf läuft von oben nach unten
		float d = v - head;                                       // die Fahne hängt über dem Kopf
		float along = smoothstep(0.0, 0.04, d) * (1.0 - smoothstep(0.08, 0.30, d));
		float across = 1.0 - smoothstep(0.02, 0.04 + px_u, abs(u - lane_x));
		float rivulet = active * along * across * glass * smoothstep(0.3, 0.6, wetness);
		emis += sheen_col * 0.3 * rivulet;
	}

	ALBEDO = albedo;
	EMISSION = min(emis, vec3(1.5));   // Sicherheitsdeckel unter der Glow-Schwelle 1.6
	ROUGHNESS = mix(0.6, 0.2 - 0.1 * wetness, glass);
	METALLIC = 0.0;
	SPECULAR = mix(0.4, 0.6, glass);
}
