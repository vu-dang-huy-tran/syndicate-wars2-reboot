// landmark_temple_marble.gdshader – Marmor des TEMPELS DER NEUEN EPOCHE (scripts/world/landmarks/temple.gd).
// Vorher waren Stufen, Terrassen, Treppe, Torhaus, Pylone und Obelisk EINE glatte weiß-goldene Fläche: aus der
// Spielkamera (steil von oben, 20–100 m) rund 3.500 m² ohne jede Struktur. Der Shader macht daraus Steinbau,
// ohne ein Dreieck oder einen Draw Call mehr – alles aus der Weltposition, denn die Meshes aus MeshBuilder,
// _frustum und _stair_mesh haben weder UVs noch Tangenten:
//   1. QUADERWERK an senkrechten Flächen (auch Böschungen, n.y < 0,7): Lagerfugen alle 1,0 m ab dem Fußpunkt der
//      Pyramide (origin.y), Stoßfugen alle 2,0 m entlang der Tangente, jede zweite Lage um einen halben Block
//      versetzt (Läuferverband). Die Fuge ist nur FARBE (25 % dunkler), nie ein Normalensprung – outline_dither
//      zöge sonst ein Gitter über den Tempel. Aus der Ferne wird eine 8-cm-Fuge schmaler als ein Bildpunkt:
//      dann wird sie per fwidth auf 1,5 px verbreitert und im selben Maß abgeschwächt (energieerhaltend), so
//      flimmert beim Schwenken nichts.
//   2. BLOCKTON: lesbarer als die Fuge ist, dass jeder Quader seinen eigenen Ton hat – ±6 % Helligkeit plus ein
//      Warm/Kalt-Hauch aus einem 3D-Hash je Block. 3D, damit Rundsäulen (Lathe) und Zylinder keine Naht bekommen,
//      wo die Tangentialachse von x auf z wechselt. Alle Kontraste bleiben unter 8 %: die 40-Farben-Palette
//      rastet Weiß sonst zu Graustufen.
//   3. ÄDERUNG: zwei Oktaven Werterauschen mit 3-m-Zellen, domain-warped, nur 5 % Kontrast in Warmgrau.
//   4. TERRASSEN (n.y > 0,7): Plattenraster 1,5 m mit 4-cm-Fuge (20 %), Plattenton ±5 % je Platte (bei 35–60 m
//      ist die Fuge unter einem Pixel – der Plattenton trägt dann das Raster allein) und Verschmutzung zur
//      Plattenkante hin (8 %). Nässe macht die Terrassen dunkler und glatter, die SSR spiegelt dann die Goldbänder.
//   5. TREPPE (Instanz-Parameter wear = 1, nur auf dem Treppenmesh): Setzstufen sind 0,5 m hoch – 1-m-Lagerfugen
//      lägen auf halber Höhe. Dort gibt es nur Blockton je Stufe, Stoßfugen quer alle 2 m und eine 8 % dunklere
//      Laufspur in der Mitte (|z − Ursprung der Treppengruppe| < 2 m).
//   6. SCHMUTZFAHNEN (Instanz-Parameter top_y, nur auf Stufenkörpern, Torhaus, Pylonen, Obelisk gesetzt): in den
//      obersten 0,8 m unter dem Goldband 10 % dunkler mit senkrecht gestreckter Rauschmaske – Regenschmutz, der
//      unter dem Gesims herunterläuft. Ohne top_y (Vorgabe sehr hoch) passiert nichts.
// Die Emission ist das alte schwache Nachglimmen (WARM_WHITE × 0,06 bzw. 0,04) und folgt dem Ton, damit das
// Raster auch auf der Schattenseite noch zu lesen ist. render_mode wie temple._lit_material (DIFFUSE_TOON +
// SPECULAR_TOON), sonst wechselte der Tempel sein Lichtverhalten gegenüber Gold und Bronze.
// Weltprojektion: world_pos aus MODEL_MATRIX, Normale aus INV_VIEW_MATRIX (flache Normalen der MeshBuilder-Meshes).
// wetness / rain_ripples folgen weather.gd, sobald die MaterialLibrary die Nässe-Registry hat; bis dahin statisch.
shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec3 base_color : source_color = vec3(0.9, 0.89, 0.86);
uniform float tint = 1.0;                  // 1.0 = heller Marmor, 0.87 = abgeschattete Teile (Böschungen, Sockel)
uniform float roughness_base = 0.35;
uniform vec3 glow_color : source_color = vec3(1.0, 0.88, 0.64);   // WARM_WHITE
uniform float glow = 0.06;                 // schwaches Nachglimmen, unverändert gegenüber dem alten Material
uniform vec3 origin = vec3(0.0, 0.0, 0.0); // Pyramidenmitte am Boden (Welt): Fußpunkt der Lagen, Nullpunkt der Raster
uniform float course = 1.0;                // Lagenhöhe der Quader (m)
uniform float stone = 2.0;                 // Blocklänge (m)
uniform float joint = 0.08;                // Fugenbreite an Wänden (m)
uniform float plate = 1.5;                 // Terrassenplatte (m)
uniform float plate_joint = 0.04;          // Plattenfuge (m)
uniform float wetness = 0.3;               // Nässe der Deckflächen (0 trocken .. 1 Regen)
uniform float rain_ripples = 0.0;          // Regenringe auf nassen Terrassen (nur mit Wetter-Registry > 0)
instance uniform float wear = 0.0;         // 1 = Treppenlauf (siehe Kopf, Punkt 5)
instance uniform float top_y = 1000000.0;  // Welt-Oberkante der sichtbaren Wand: darunter Schmutzfahnen (Punkt 6)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float marble_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float marble_hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float marble_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(marble_hash(i), marble_hash(i + vec2(1.0, 0.0)), f.x),
		mix(marble_hash(i + vec2(0.0, 1.0)), marble_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

/// Fugenlinie 0..1 im Raster spacing (Koordinate c in Metern, Fugenbreite width). Unter etwa 1,5 px wird die
/// Fuge verbreitert und im selben Maß abgeschwächt: die Fläche bleibt im Mittel gleich hell, nichts flimmert.
float marble_joint(float c, float spacing, float width) {
	float d = (0.5 - abs(fract(c / spacing) - 0.5)) * spacing;   // Abstand zur nächsten Fuge in Metern
	float fw = max(fwidth(c), 0.0001);                           // Meter je Bildpunkt entlang c
	float half_w = max(width * 0.5, fw * 0.75);
	float line = 1.0 - smoothstep(half_w, half_w + fw, d);
	return line * min(width * 0.5 / half_w, 1.0);
}

/// Ton eines Blocks bzw. einer Platte: Helligkeit ±amount und ein Warm/Kalt-Hauch (zwei Hash-Würfe h1, h2)
vec3 marble_tone(float h1, float h2, float amount) {
	vec3 drift = mix(vec3(0.92, 0.95, 1.0), vec3(1.0, 0.97, 0.92), h2);
	return (1.0 + (h1 - 0.5) * 2.0 * amount) * mix(vec3(1.0), drift, 0.7);
}

/// Steigung eines ruhigen Wellenfeldes (wie street_surface.gdshader) – nur bei Regen auf nassen Terrassen
vec2 marble_ripple(vec2 p, float t) {
	vec2 k1 = vec2(3.1, 1.7);
	vec2 k2 = vec2(-1.9, 3.4);
	vec2 k3 = vec2(5.3, -4.1);
	return k1 * cos(dot(p, k1) * 0.35 + t * 1.7) * 0.012
		+ k2 * cos(dot(p, k2) * 0.5 + t * 1.3) * 0.009
		+ k3 * cos(dot(p, k3) * 0.8 + t * 2.6) * 0.004;
}

/// Einschlagringe der Regentropfen: je Zelle ein Tropfen, der Ring läuft nach außen und verklingt.
vec2 marble_rain_ring(vec2 p, float t) {
	vec2 grid = p * 2.2;
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float r = length(f) + 0.0001;
	float phase = fract(t * 0.8 + marble_hash(cell) * 7.13);
	float wave = sin((r - phase * 0.5) * 55.0) * exp(-r * 7.0) * (1.0 - phase);
	return (f / r) * wave * 0.05;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 rel = world_pos - origin;
	// 1 = Deckfläche, 0 = Wand/Böschung. Schwelle hoch, weil die oberen Taluds fast 45° stehen (n.y bis 0,75) und
	// als Quaderwerk mit Lagen lesen sollen, nicht als schräg projiziertes Plattenraster.
	float deck = smoothstep(0.85, 0.95, n.y);
	float ax = abs(n.x);
	float az = abs(n.z);
	// Tangentialachse der Wand: Normale nach x -> Fugen laufen entlang z, sonst entlang x; weich überblendet,
	// damit Rundsäulen und Zylinder bei 45° keine Naht zeigen
	float xfacing = smoothstep(0.4, 0.6, ax / max(ax + az, 0.0001));
	float along = mix(rel.x, rel.z, xfacing);
	float stair = step(0.5, wear);

	// ---- 1./2. Quaderwerk und Blockton (Wände, Böschungen, Setzstufen) ----
	// Lagen ab dem Fußpunkt der Pyramide; auf der Treppe eine Lage je 0,5-m-Stufe ab dem Ursprung der Treppengruppe
	float cy = mix(rel.y / course, (world_pos.y - MODEL_MATRIX[3].y) / 0.5 - 0.02, stair);
	float row = floor(cy);
	float odd = mod(row, 2.0);                                     // jede zweite Lage um einen halben Block versetzt
	float tx = rel.x + odd * stone * 0.5;
	float tz = rel.z + odd * stone * 0.5;
	float head_x = marble_joint(tx, stone, joint);
	float head_z = marble_joint(tz, stone, joint);
	float head = mix(mix(head_x, head_z, xfacing), head_z, stair);  // Treppe: Stoßfugen immer quer (entlang z)
	float bed = marble_joint(rel.y, course, joint) * (1.0 - stair);
	vec3 cell = floor(vec3(tx / stone * (1.0 - stair), cy, tz / stone));
	vec3 wall_tone = marble_tone(marble_hash3(cell), marble_hash3(cell + vec3(7.3, 1.9, 3.1)), 0.06);
	vec3 wall = wall_tone * (1.0 - 0.25 * max(head, bed));

	// ---- 4. Terrassenplatten (Deckflächen) ----
	vec2 pc = rel.xz / plate;
	vec2 plate_id = floor(pc);
	vec3 deck_tone = marble_tone(marble_hash(plate_id), marble_hash(plate_id + vec2(3.7, 9.1)), 0.05);
	float deck_joint = max(marble_joint(rel.x, plate, plate_joint), marble_joint(rel.z, plate, plate_joint));
	vec2 pf = abs(fract(pc) - 0.5);                                // 0 Plattenmitte .. 0.5 Plattenkante
	float to_edge = (0.5 - max(pf.x, pf.y)) * plate;               // Meter bis zur nächsten Plattenkante
	float edge_dirt = (1.0 - smoothstep(0.0, 0.35, to_edge))
		* smoothstep(0.4, 0.7, marble_noise(rel.xz / 0.6 + vec2(5.0, 2.0)));
	vec3 deck_col = deck_tone * (1.0 - 0.20 * deck_joint) * (1.0 - 0.08 * edge_dirt);
	// 5. Treppe: Auftritte tragen den Blockton ihrer Stufe und die Stoßfugen quer, kein Plattenraster;
	//    Laufspur in der Mitte (Ursprung der Treppengruppe liegt auf der Pyramidenmitte in z)
	vec3 tread = wall_tone * (1.0 - 0.25 * head_z);
	deck_col = mix(deck_col, tread, stair);
	float track = (1.0 - smoothstep(1.5, 2.0, abs(world_pos.z - MODEL_MATRIX[3].z))) * stair;
	deck_col *= 1.0 - 0.08 * track;
	// Nässe: nasse Terrassen sind dunkler (und unten glatter)
	deck_col *= mix(1.0, 0.85, wetness);

	vec3 shade = mix(wall, deck_col, deck);

	// ---- 3. Äderung: domain-warped, nur 5 % in Warmgrau ----
	vec2 pv = mix(vec2(along, rel.y), rel.xz, deck);
	float warp = marble_noise(pv / 5.0);
	vec2 q = pv + (warp - 0.5) * 1.2;
	float vein = marble_noise(q / 3.0) * 0.65 + marble_noise(q / 1.5 + vec2(11.3, 4.7)) * 0.35;
	shade *= mix(vec3(1.0), vec3(0.911, 0.899, 0.884), smoothstep(0.35, 0.65, vein) * 0.55);

	// ---- 6. Schmutzfahnen unter dem Goldband (nur wo top_y gesetzt ist) ----
	float below = top_y - world_pos.y;
	if (below > 0.0 && below < 0.8) {
		float streak = marble_noise(vec2(along / 0.3, rel.y / 1.8) + vec2(2.0, 0.0));   // 1:6 senkrecht gestreckt
		float mask = smoothstep(0.45, 0.75, streak) * (1.0 - below / 0.8) * (1.0 - deck);
		shade *= 1.0 - 0.10 * mask;
	}

	ALBEDO = base_color * tint * shade;
	ROUGHNESS = mix(roughness_base, 0.3, wetness * deck);
	METALLIC = 0.0;
	EMISSION = glow_color * glow * shade;

	// Regenringe auf nassen Terrassen: sehr flache, weiche Wellen in der Normale (nur mit rain_ripples > 0)
	float ripple = wetness * rain_ripples * deck;
	if (ripple > 0.01) {
		vec2 slope = marble_ripple(rel.xz, TIME) + marble_rain_ring(rel.xz, TIME);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * ripple);
	}
}
