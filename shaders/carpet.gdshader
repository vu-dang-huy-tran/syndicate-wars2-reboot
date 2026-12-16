// carpet.gdshader – Roter Teppich der Wahrzeichen: PAGODE (zwei Tore, Teppichkreuz entlang +X und +Z, 3 m breit) und
// HOLO-PALAST (Vorplatz, diagonal von der Tür zur Straßenecke, 2,4 m breit); scripts/world/landmarks/casino.gd, cinema.gd.
// Was der Spieler sieht: kein gleichmäßig leuchtendes rotes Brett mehr, sondern Teppichflor mit leichter Fleckung, in
// der Mitte eine dunklere, abgelaufene Laufspur (dort gehen alle), zu den Kanten hin hellere Ränder – unter dem
// goldenen Lichtteich der Tore glänzt der nasse Rand, die matte Spur nicht.
// Warum die einzelnen Schichten:
//   Weltprojektion      – die Teppiche liegen in Sammel-Meshes (Surface/Batch) ohne UV; Flor und Flecken hängen an
//                         world_pos.xz. Die Teppichmitte kommt als MESH-LOKALER Versatz (lane_center) und wird mit
//                         MODEL_MATRIX[3] zur Weltmitte: beide Sammel-Meshes hängen unrotiert an einem Knoten, dessen
//                         Ursprung die Platzmitte ist – kein Welt-Uniform, das beim Verschieben des Platzes veraltet.
//   Zwei Laufrichtungen – die Pagode hat zwei Bahnen (+X und +Z), das Kino eine diagonale: der Querabstand zur Bahn
//                         ist das Minimum über beide Richtungen (Pagode (1,0)/(0,1), Kino zweimal die Diagonale).
//   Nur waagerecht      – dieselbe Surface enthält Setzstufen, die senkrechten Leuchtränder der Namenstafeln und die
//                         Kino-Kordeln. Flächen, deren Welt-Normale nicht nach oben zeigt oder die höher als lane_top
//                         über der Platzmitte liegen, bleiben gleichmäßig hell (wie bisher) – sonst bekäme der 7 m
//                         lange Tafelrand eine dunkle Senke in der Mitte.
//   Zonen als Uniforms  – Pagode 3 m breit (Spur ±0,5, Rand ab 1,2), Kino 2,4 m (Spur ±0,4, Rand ab 0,85); mit einem
//                         festen Rand ab 1,2 m hätte der Kino-Teppich nie einen.
//   Rauschen            – Flor bei 0,3 m (±5 % Albedo, aus 45 m fast unsichtbar, harmlos) und gröbere Flecken bei
//                         1,2 m (±4 % Emission), damit die Fläche in der Palette nicht wieder als Platte einrastet.
//   Emissionsbudget     – Spur glow_center × 0,85, Mitte glow_center (0,9 Pagode, 0,4 Kino), nur die schmalen Ränder
//                         glow_edge (1,3 / 0,6): alles unter der Glow-Schwelle 1,6, die große Fläche im Mittel < 1,0.
//   wetness             – konstantes Uniform (0.6 = nächtlich-regnerisch): Randglanz mix(0.9, 0.5, wetness) und leichte
//                         Dunkelung; die Wetter-Registry der Straßen (set_street_wetness) bedient nur Straße/Gehweg/
//                         Fassaden, deshalb keine Anmeldung.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter (nasser Rand unter dem Lichtteich) bleiben gestuft

uniform vec3 carpet_color : source_color = vec3(0.95, 0.05, 0.08);
uniform vec2 lane_center = vec2(0.0, 0.0);   // Teppichmitte in Mesh-Koordinaten (x, z); Weltmitte = MODEL_MATRIX[3].xz + lane_center
uniform vec2 lane_dir_a = vec2(1.0, 0.0);    // Laufrichtungen der Bahnen in der xz-Ebene (Einheitsvektoren)
uniform vec2 lane_dir_b = vec2(0.0, 1.0);
uniform float lane_half = 0.5;               // halbe Breite der abgelaufenen Spur in Metern
uniform float edge_start = 1.2;              // ab diesem Querabstand beginnt der helle Rand (Halbbreite minus ~0,3)
uniform float lane_top = 1.0;                // Spur/Rand nur auf Flächen bis zu dieser Höhe über der Instanzmitte
uniform float glow_center = 0.9;             // Leuchten in Spur und Mitte
uniform float glow_edge = 1.3;               // Leuchten am Rand
uniform float wetness = 0.6;                 // 0 trocken .. 1 nass: Glanz und leichte Dunkelung am Rand

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = world_pos.xz;
	float pile = noise21(p / 0.3) - 0.5;                      // Flor, ±0.5
	float patch = noise21(p / 1.2 + vec2(7.3, 2.9)) - 0.5;   // gröbere Fleckung, ±0.5
	vec3 base = carpet_color * (1.0 + pile * 0.1);
	float height = world_pos.y - MODEL_MATRIX[3].y;
	if (world_normal.y > 0.5 && height < lane_top) {
		vec2 d = p - (MODEL_MATRIX[3].xz + lane_center);
		float across = min(abs(dot(d, vec2(-lane_dir_a.y, lane_dir_a.x))), abs(dot(d, vec2(-lane_dir_b.y, lane_dir_b.x))));
		float lane = 1.0 - smoothstep(lane_half - 0.12, lane_half + 0.12, across);   // 1 in der Laufspur
		float edge = smoothstep(edge_start - 0.15, edge_start + 0.15, across);       // 1 am Rand
		float worn = mix(1.0, 0.85, lane);                                           // abgelaufen: dunkler, matter
		ALBEDO = base * worn * mix(1.0, 1.0 - 0.12 * wetness, edge);
		ROUGHNESS = mix(mix(0.9, 0.95, lane), mix(0.9, 0.5, wetness), edge);
		SPECULAR = mix(0.2, 0.5, edge);
		EMISSION = carpet_color * mix(glow_center, glow_edge, edge) * worn * (1.0 + patch * 0.08);
	} else {
		// Setzstufen, Tafel-Leuchtränder, Kordeln: gleichmäßig hell wie bisher (Pagode 1.2, Kino 0.55)
		ALBEDO = base;
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		EMISSION = carpet_color * mix(glow_center, glow_edge, 0.75) * (1.0 + patch * 0.08);
	}
}
