// banner_cloth.gdshader – Stoffbanner des TEMPELS DER NEUEN EPOCHE (scripts/world/landmarks/temple.gd, _banner).
// Das Banner ist ein flacher Quader (BoxMesh 6 cm dick, 24 Vertices) unter einer goldenen Querstange. Vorher ein
// starres, unbeleuchtetes rotes Leuchtbrett mit einem Zylinder als Sonnenscheibe davor. Jetzt liest man Tuch:
//   1. WIND im VERTEX-Shader (keine Zeile GDScript je Bild): das Tuch hängt an top_y und schwingt darunter, der
//      Ausschlag wächst mit dem Abstand zur Stange (am Saum 6 m × 0,05 = 30 cm). NUR entlang der Breitenachse
//      des Tuchs – ein Ausschlag in Richtung der Wandnormale liefe bei den Mastbannern durch den Mast (6 cm Luft).
//      Die Breitenachse steht an jedem Vertex fest (|x| > |z| oder umgekehrt), die Box bleibt eine Box.
//      Die Phase kommt aus der Weltposition: die sechs Banner schwingen gegeneinander, nicht im Gleichschritt.
//   2. FALTEN: senkrechte Drapierung (ein hängendes Tuch wirft Falten von oben nach unten), als Sinus über die
//      Breite mit leicht wanderndem Rauschversatz. Albedo ±12 % im Tal/auf dem Grat, die Normale kippt weich um
//      bis zu 0,25 rad zur Breitenachse (Flanken) – weich, damit outline_dither keine Linien zieht. Die Falten
//      atmen mit dem Windstoß. Kein diffuse_toon: auf einem bewegten, gefalteten Tuch wanderten sonst harte
//      Lichtbänder über die Fläche.
//   3. SAUM: die untersten Zentimeter sind ausgefranst (zwei Rauschlagen entlang der Breite, bis 25 cm hoch) und
//      werden per Alpha-Scissor weggeschnitten – bleibt im Opaque-Pass. Saum und Falten rechnen aus den
//      UNVERSCHOBENEN lokalen Koordinaten (v_across, v_y, vor dem Wind): so sind Vorder-, Rückseite, beide
//      Schmalseiten und die Unterseite exakt gleich zerfranst (nichts steht über), und nichts kriecht mit der
//      Bewegung. Die Instanz-Transparenz (Torhaus aufgeschnitten, building_interiors._apply_fade) bleibt
//      erhalten: ALPHA wird multipliziert, die Scissor-Schwelle skaliert mit.
//   4. SONNENSCHEIBE: statt eines eigenen Zylinders (der beim Schwingen periodisch im Tuch verschwand und dessen
//      Glow flackerte) ins Tuch gebacken – dunkles Gold als Albedo, GOLD_DEEP × 2,4 als Emission wie style.glow;
//      sie folgt Wind und Falten. Spart einen Draw Call je Banner.
// Emission des Tuchs 0,7 (nicht 1,5 unbeleuchtet wie vorher): Feuerschalen und Goldlicht leuchten es zusätzlich an,
// und ein umgekipptes Banner am Boden ist keine Lampe. Windstärke statisch (wind_strength) – das Material liegt
// nicht im _wind_cache der MaterialLibrary, bei Regen weht es hier nicht stärker; bewusst hingenommen.
shader_type spatial;
render_mode specular_toon;

uniform vec3 cloth_color : source_color = vec3(0.75, 0.08, 0.10);
uniform vec3 glow_color : source_color = vec3(1.0, 0.10, 0.13);
uniform float glow = 0.7;                  // Grundleuchten des Tuchs (große Fläche: unter 0,9 bleiben)
uniform vec3 disc_color : source_color = vec3(1.0, 0.72, 0.28);   // GOLD_DEEP
uniform float disc_glow = 2.4;             // wie style.glow: bloomt golden, brennt nicht weiß aus
uniform float disc_y = 1.2;                // Mitte der Scheibe (lokal): top_y − 0,3 × Länge
uniform float disc_radius = 0.62;          // 0,34 × Breite (1,8 m); die 1,9-m-Torbanner nehmen dasselbe Maß
uniform float top_y = 3.0;                 // Oberkante des Tuchs (lokal) = Stange, darunter schwingt es
uniform float bottom_y = -3.0;             // Unterkante des Tuchs (lokal), darüber der Saum
uniform float sway = 0.05;                 // Ausschlag in Metern je Meter Abstand von der Stange
uniform float wind_speed = 1.1;
uniform float wind_strength = 1.0;
uniform float fold_scale = 12.0;           // Falten je Meter Breite (rad/m): 12 ≈ 3–4 Falten auf 1,8 m
uniform float fold_depth = 0.12;           // Helligkeit im Tal/auf dem Grat (±)
uniform float fold_tilt = 0.25;            // Kippung der Normale an den Flanken (rad)
uniform float roughness_value = 0.85;

varying float v_across;   // Position entlang der Breitenachse, lokal, VOR dem Wind
varying float v_y;        // Höhe, lokal, VOR dem Wind
varying vec2 v_seed;      // Standort des Banners: jedes fällt anders
varying float v_push;     // Windstoß dieses Bildes (−1..1), lässt die Falten atmen

float banner_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float banner_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(banner_hash(i), banner_hash(i + vec2(1.0, 0.0)), f.x),
		mix(banner_hash(i + vec2(0.0, 1.0)), banner_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// Breitenachse des Tuchs: wall_box legt die Breite auf x (Normale z) oder auf z (Normale x); die 6-cm-Dicke
	// liegt auf der anderen Achse, also ist die Wahl an allen 24 Vertices dieselbe.
	vec2 wide = abs(VERTEX.x) > abs(VERTEX.z) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	v_across = dot(VERTEX.xz, wide);
	v_y = VERTEX.y;
	v_seed = MODEL_MATRIX[3].xz;
	// Wind wie wind_sway.gdshader (hang = 1): Hebel = Abstand unter der Stange, Phase aus der Weltposition
	float lever = max(top_y - VERTEX.y, 0.0);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = world.x * 0.35 + world.z * 0.29;
	float t = TIME * wind_speed;
	float push = sin(t + phase) * 0.65 + sin(t * 1.9 + phase * 2.3) * 0.35;
	v_push = push;
	VERTEX.xz += wide * push * lever * sway * wind_strength;
}

void fragment() {
	float fade = ALPHA;   // Instanz-Transparenz (Torhaus aufgeschnitten), sonst 1.0 – muss erhalten bleiben
	float t = v_across;
	float y = v_y;
	vec2 seed = v_seed * 0.37;

	// ---- 3. Saum: zwei Rauschlagen entlang der Breite, Kante zwischen 4 und 25 cm über der Unterkante ----
	float fray = 0.6 * banner_noise(vec2(t / 0.25, 0.0) + seed) + 0.4 * banner_noise(vec2(t / 0.09, 0.0) + seed * 1.7);
	float edge = bottom_y + 0.04 + 0.21 * fray;
	float cloth = step(edge, y);
	ALPHA = fade * cloth;
	ALPHA_SCISSOR_THRESHOLD = 0.5 * fade;

	// ---- 2. Falten: senkrechte Drapierung, Tal/Grat in der Farbe, Flanken in der Normale ----
	float wave = t * fold_scale + banner_noise(vec2(t, y) / 0.6 + seed) * 2.5;
	float breathe = 0.8 + 0.2 * v_push;
	float f = sin(wave) * breathe;
	float g = cos(wave) * breathe;
	float hem = smoothstep(bottom_y + 0.9, bottom_y + 0.1, y);   // zum Saum hin etwas schmutzig und stumpf
	float dirt = 1.0 - 0.15 * hem;
	vec3 col = cloth_color * (1.0 + fold_depth * f) * dirt;
	vec3 emission = glow_color * glow * (1.0 + fold_depth * 0.8 * f) * dirt;

	// ---- 4. Sonnenscheibe, ins Tuch gebacken (folgt Wind und Falten; Rand 3 cm weich) ----
	float d = length(vec2(t, y - disc_y));
	float disc = 1.0 - smoothstep(disc_radius - 0.015, disc_radius + 0.015, d);
	col = mix(col, disc_color * 0.4 * (1.0 + fold_depth * 0.6 * f), disc);
	emission = mix(emission, disc_color * disc_glow, disc);

	// Normale weich zur Breitenachse kippen (Tangente = Wandnormale × Hoch), gleiches Vorzeichen auf allen Seiten
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 tangent_world = normalize(cross(world_normal, vec3(0.0, 1.0, 0.0)) + vec3(0.00001, 0.0, 0.0));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tangent_world, 0.0)).xyz * fold_tilt * g);

	ALBEDO = col;
	ROUGHNESS = roughness_value + 0.1 * hem;
	METALLIC = 0.0;
	SPECULAR = 0.2;   // Stoff glänzt kaum, die Scheibe lebt vom Glow
	EMISSION = emission;
}
