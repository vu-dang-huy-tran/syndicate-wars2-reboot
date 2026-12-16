// corrugated_metal.gdshader – Wellblech für das UNGUIDED-VERSTECK (scripts/world/landmarks/hideout.gd):
// die begehbare Kernhalle (14 x 6 x 12 m, rostbraun) und die zwei gestapelten Seecontainer (rot / teal).
// Vorher waren das drei flache Farbquader aus materials.make(); aus der Spielkamera (Zoom 20–70 m, Blick von
// schräg oben) las man nur „dunkle Kiste". Jetzt zeigt jede Fläche, WORAUS sie ist. Alles wird in
// Weltkoordinaten gerechnet, weil die Quader keine brauchbaren UVs haben und Container B verdreht steht.
// WICHTIG für jede Zahl hier: das Bild läuft durch AgX und danach zu 55 % in eine 40-Farben-Palette. Eine dunkle
// Wand (Grundton 0,22, nass x0,75) liegt dort in ein, zwei Palettenstufen – Kontraste unter ±30 % verschwinden
// darin restlos (Bildprüfung Runde 1: ±17 % Sicken waren unsichtbar). Darum sind alle Strukturen kräftig gesetzt.
//   SICKEN      – senkrechte Wellen im Blech (Teilung rib_period): Rinne x0,62, Flanke x1,3, dazu auf dem Grat eine
//                 schmale helle Kante (15 % der Periode, mindestens ~2 px, nochmals x1,35), damit die Sicke auch
//                 nach Palette und Dither als LINIE stehen bleibt. Das Profil ist leicht verhärtet (zwei Töne mit
//                 weichem Übergang statt reinem Sinus – ein Sinusverlauf zerfällt in der Palette zu Dither-Matsch).
//                 Dazu eine WEICHE Normalenkippe von ±rib_tilt (Sinus), damit das Licht der Ölfässer und des lila
//                 Neons über die Wellen läuft. Nie hart gekippt – der Umriss-Shader (outline_dither, Schwelle 0,35)
//                 würde sonst ein Gitter zeichnen. Auf Dachflächen laufen die Sicken quer zur Längsachse des
//                 Körpers (lokale x-Achse aus MODEL_MATRIX, folgt dem verdrehten Container), wie bei echten
//                 Containern. Wird eine Periode schmaler als ~3 px (Zoom heraus, streifender Blick), blendet
//                 fwidth Kippe und Schattierung in den Mittelton aus – sonst Moiré, sobald die Kamera schwenkt.
//                 Aus 26 m ist eine 0,4-m-Periode ~15–19 px, aus 50 m ~7–10 px: dort bleibt alles voll sichtbar.
//   BLECHBAHNEN – die Wand ist aus Tafeln von sheet_width x sheet_height m zusammengeflickt: jede Tafel hat ihren
//                 eigenen Ton (±tone_spread/2), ein Anteil patch_share ist Ersatzblech in patch_color; an jedem waagerechten
//                 Stoß liegt eine 4 cm dunkle Fuge (x0,55) unter der Kante der oberen Tafel, die 3 cm hell (x1,25)
//                 vorsteht. Beides bleibt mindestens ~1 px breit und blendet erst weit draußen aus. Die Tafeln
//                 beginnen an der Unterkante des Körpers (ground_y = Gehweghöhe des Platzes), nicht bei Welt-y 0.
//   ROST        – 3D-Wertrauschen (zwei Oktaven rust_scale / 3,3 x rust_scale, in Weltkoordinaten, damit auch der
//                 verdrehte Container keine gestreckten Muster zeigt) über rust_threshold wird zum Rostfleck
//                 (rust_color, Deckkraft rust_opacity) mit dunklem Rand; unter jedem Fleck laufen Rostfahnen
//                 (in y 1:6 gestreckt) 0,3–1,2 m nach unten. Rost sammelt sich an den Kanten: knapp über dem
//                 Sockel und unter der Dachkante (body_height), wo das Regenwasser abläuft – auf den Containern
//                 ist er nur Akzent (Schwelle 0,72, kleine Flecken, entsättigt), auf der Halle Fläche.
//   SOCKEL      – die untersten dirt_height m über ground_y sind Spritzschmutz und Ruß der Fässer: grau-braune
//                 dirt_color hineingemischt UND abgedunkelt (x0,45), mit einer um ±0,25 m ausgefransten Oberkante
//                 (Rauschen entlang der Wand, nicht in der Höhe – sonst wird aus der Kante ein Fleckenfeld).
//                 Die Mischung mit Grau macht das Band auch auf der Schattenseite lesbar, wo bloßes Abdunkeln
//                 einer ohnehin dunklen Wand in derselben Palettenstufe versinkt.
//   NÄSSE       – wetness dunkelt das Blech ab und macht es glatter; das lila Neon spiegelt schwach (Roughness
//                 nicht unter 0,55: vier Feuer-Omnis direkt an der Wand gäben sonst harte Toon-Glanzscheiben).
//                 Auf Dächern zeichnen rain_ripples Einschlagringe in die Normale (nur dort, Wände tropfen ab).
// Emission: ein kleines Eigenleuchten (self_glow, Halle 0,35) hält die dunkle Wand über dem Schwarzpunkt der
// Palette – erst damit zeigt die Schattenseite überhaupt Struktur (weit unter 1,0, keine Blüte).
// Kein ALPHA: der Kern wird beim Betreten über GeometryInstance3D.transparency ausgeblendet (building_interiors).
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft – wie der Rest der Stadt

uniform vec3 base_color : source_color = vec3(0.22, 0.14, 0.1);    // Grundton (RUST der Halle; Container rot/teal)
uniform vec3 rust_color : source_color = vec3(0.5, 0.26, 0.13);    // RUST_LIGHT: heller Rostfleck (Container: entsättigt)
uniform vec3 patch_color : source_color = vec3(0.16, 0.36, 0.36);  // SHEET_TEAL: eingesetztes Ersatzblech
uniform vec3 dirt_color : source_color = vec3(0.12, 0.1, 0.08);    // Schmutzsockel: grau-braun, entsättigt den Grundton
uniform float patch_share = 0.12;      // Anteil der Tafeln in patch_color (Halle 0,12; Container 0,06)
uniform float tone_spread = 0.2;       // Tonstreuung der Tafeln (±10 % Halle; Container 0,1: ein Kasten in EINER Farbe)
uniform float rib_period = 0.4;        // Sickenteilung in Metern (Halle 0,4; Container 0,45)
uniform float rib_tilt = 0.33;         // Normalenkippe an den Flanken (unter der Umriss-Schwelle 0,35)
uniform float sheet_width = 2.0;       // Tafelbreite quer zu den Sicken
uniform float sheet_height = 1.0;      // Tafelhöhe = Abstand der waagerechten Stöße
uniform float ground_y = 0.0;          // Welt-y der Unterkante des Körpers (Sockel und Stöße beziehen sich darauf)
uniform float body_height = 0.0;       // Höhe des Körpers über ground_y: Rost unter der Dachkante (0 = ohne)
uniform float dirt_height = 0.8;       // Höhe des Schmutzsockels über ground_y (0 = keiner)
uniform float rust_threshold = 0.62;   // Rauschwert, ab dem Rost sitzt (kleiner = mehr Rost; Halle 0,62, Container 0,72)
uniform float rust_scale = 0.6;        // Größe der feinen Rostflecken in Metern (Container 0,45)
uniform float rust_opacity = 1.0;      // Deckkraft der Flecken (Container 0,7: der Grundton scheint durch)
uniform float self_glow = 0.25;        // Eigenleuchten x Albedo (dunkle Fläche, siehe Look-Regeln; Halle 0,35)
uniform float wetness = 0.6;           // 0 = trocken, 1 = nach kräftigem Regen (weather.gd zieht nach)
uniform float rain_ripples = 0.0;      // Einschlagringe auf Dachflächen (folgt der Regenstärke)

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 model_x;   // lokale x-Achse des Körpers in Weltkoordinaten (Sickenrichtung auf dem Dach)

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	model_x = normalize(MODEL_MATRIX[0].xyz);
}

float sheet_hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 3D-Wertrauschen wie in charred.gdshader – Rost muss auch um Ecken und auf der verdrehten Wand stimmig sein.
float sheet_hash31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float sheet_noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(sheet_hash31(i + vec3(0, 0, 0)), sheet_hash31(i + vec3(1, 0, 0)), f.x),
				   mix(sheet_hash31(i + vec3(0, 1, 0)), sheet_hash31(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(sheet_hash31(i + vec3(0, 0, 1)), sheet_hash31(i + vec3(1, 0, 1)), f.x),
				   mix(sheet_hash31(i + vec3(0, 1, 1)), sheet_hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Rostfeld: grobe Flecken (3,3 x rust_scale) mit feinerer Zerfransung (rust_scale) – Strukturen 30 cm bis 2 m.
float rust_field(vec3 p) {
	return sheet_noise3(p / rust_scale) * 0.6 + sheet_noise3(p / (rust_scale * 3.33) + vec3(11.3, 5.1, 7.7)) * 0.4;
}

// Einschlagringe der Regentropfen (Kopie aus street_surface.gdshader): je Zelle ein Tropfen, der Ring läuft nach außen.
vec2 sheet_rain_ring(vec2 p, float t) {
	vec2 grid = p * 2.2;
	vec2 cell = floor(grid);
	vec2 f = fract(grid) - 0.5;
	float r = length(f) + 0.0001;
	float phase = fract(t * 0.8 + sheet_hash21(cell) * 7.13);
	float wave = sin((r - phase * 0.5) * 55.0) * exp(-r * 7.0) * (1.0 - phase);
	return (f / r) * wave * 0.05;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float roof = step(0.7, abs(n.y));   // 1 = Dach/Boden, 0 = Wand
	// Achse QUER zu den Sicken: an der Wand waagerecht die Wand entlang, auf dem Dach die lokale x-Achse des Körpers.
	// Beide über mix statt if, damit fwidth unten in einheitlichem Kontrollfluss steht.
	vec3 wall_axis = cross(vec3(0.0, 1.0, 0.0), n);
	vec3 roof_axis = model_x - n * dot(model_x, n);
	vec3 t_axis = mix(wall_axis, roof_axis, roof);
	t_axis /= max(length(t_axis), 1e-4);
	vec3 b_axis = cross(n, t_axis);   // Richtung ENTLANG der Sicken
	float t = dot(world_pos, t_axis);                                      // Meter quer zu den Sicken
	float v = mix(world_pos.y - ground_y, dot(world_pos, b_axis), roof);   // Meter entlang der Sicken (Wand: Höhe über dem Boden)

	// --- Sicken: zwei Töne mit weichem Übergang, helle Gratkante; unter ~3 px je Periode nur noch der Mittelton ---
	float phase = t / rib_period;                              // kontinuierlich -> fwidth ohne Sprünge
	float fw = max(fwidth(phase), 1e-5);                       // Perioden je Bildpunkt
	float detail = smoothstep(2.5, 4.0, 1.0 / fw);
	float crest = 0.5 + 0.5 * cos(phase * TAU);                // 1 = Grat, 0 = Rinne
	float shape = smoothstep(0.15, 0.85, crest);               // Flanken leicht verhärtet (siehe Kopf)
	float ridge_d = abs(fract(phase + 0.5) - 0.5);             // Abstand zum Grat in Perioden (0 = Grat, 0,5 = Rinne)
	float ridge_w = max(0.075, 0.9 * fw);                      // halbe Kantenbreite: 7,5 % der Periode, mindestens ~2 px gesamt
	float ridge = 1.0 - smoothstep(ridge_w * 0.5, ridge_w, ridge_d);
	float tilt = sin(phase * TAU) * rib_tilt * detail;         // Flanken kippen abwechselnd nach links/rechts (weich)
	float rib_shade = mix(0.98, mix(0.62, 1.3, shape) * (1.0 + 0.35 * ridge), detail);   // Mittel über die Periode ~1,0

	// --- Blechbahnen: Ton je Tafel, Ersatzbleche, Stöße ---
	vec2 cell = vec2(floor(t / sheet_width), floor(v / sheet_height));
	float tone = 1.0 + tone_spread * (sheet_hash21(cell + vec2(3.1, 7.7)) - 0.5);
	float is_patch = step(sheet_hash21(cell + vec2(19.3, 41.0)), patch_share);
	vec3 color = mix(base_color, patch_color, is_patch) * tone * rib_shade;
	float seam_v = fract(v / sheet_height) * sheet_height;     // Meter über dem waagerechten Stoß
	float seam_u = fract(t / sheet_width) * sheet_width;       // Meter neben dem senkrechten Stoß
	float aa_v = max(fwidth(v), 1e-5);                         // Meter je Bildpunkt in Sickenrichtung
	float aa_t = max(fwidth(t), 1e-5);                         // Meter je Bildpunkt quer dazu
	float seam_px = smoothstep(0.3, 0.8, 0.04 / aa_v);         // weit draußen (Fuge < 1/3 px) in den Mittelton
	float joint_w = max(0.04, 1.2 * aa_v);                     // 4 cm Fuge, aber nie schmaler als ~ein Pixel
	float lip_w = max(0.03, 1.0 * aa_v);                       // 3 cm vorstehende Kante darüber
	float joint = smoothstep(sheet_height - joint_w - aa_v, sheet_height - joint_w + aa_v, seam_v) * seam_px;   // Fuge unter dem Stoß
	float lip = (1.0 - smoothstep(lip_w - aa_v, lip_w + aa_v, seam_v)) * seam_px;                               // Kante über dem Stoß fängt Licht
	float side_seam = (1.0 - smoothstep(0.025 - aa_t, 0.025 + aa_t, seam_u)) * smoothstep(0.3, 0.8, 0.025 / aa_t);
	color *= (1.0 - 0.45 * joint) * (1.0 + 0.25 * lip) * (1.0 - 0.3 * side_seam);

	// --- Rost: Flecken mit dunklem Rand, darunter Rostfahnen (nur an Wänden: sie laufen nach unten) ---
	// An den Kanten mehr: knapp über dem Sockel (Spritzwasser) und unter der Dachkante (Ablauf) sitzt der Rost zuerst.
	float edge_bias = (1.0 - smoothstep(dirt_height, dirt_height + 0.8, v)) * 0.08
		+ smoothstep(body_height - 0.4, body_height, v) * step(0.01, body_height) * 0.06;
	float rf = rust_field(world_pos) + edge_bias * (1.0 - roof);
	float rust_mask = smoothstep(rust_threshold, rust_threshold + 0.05, rf);
	float rim = smoothstep(rust_threshold - 0.05, rust_threshold, rf) - rust_mask;
	float rust = rust_mask * rust_opacity;
	float above = max(rust_field(world_pos + vec3(0.0, 0.45, 0.0)), rust_field(world_pos + vec3(0.0, 0.95, 0.0)));
	float streak_n = sheet_noise3(vec3(world_pos.x / 0.2, world_pos.y / 1.2, world_pos.z / 0.2));
	float streak = smoothstep(rust_threshold, rust_threshold + 0.08, above) * smoothstep(0.45, 0.7, streak_n)
		* (1.0 - rust_mask) * (1.0 - roof);
	color = mix(color, rust_color * (0.8 + 0.4 * sheet_noise3(world_pos * 3.5)), rust);   // Körnung im Fleck, ~30-cm-Zellen
	color *= 1.0 - 0.3 * rim * rust_opacity;
	color = mix(color, rust_color * 0.7, streak * 0.6 * rust_opacity);

	// --- Sockel: Spritzschmutz über der Unterkante, Oberkante entlang der Wand ausgefranst (±0,25 m) ---
	float fray = (sheet_noise3(vec3(world_pos.x * 2.5, world_pos.z * 2.5, 1.7)) - 0.5) * 0.5;
	float dirt_edge = ground_y + dirt_height + fray;
	float dirt = (1.0 - smoothstep(dirt_edge - 0.25, dirt_edge + 0.1, world_pos.y)) * step(0.01, dirt_height);
	dirt *= 0.8 + 0.2 * sheet_noise3(world_pos * 4.0);        // leicht körnig, kein glatter Balken
	color = mix(color, dirt_color, 0.75 * dirt) * mix(1.0, 0.45, dirt);

	// --- Nässe ---
	color *= mix(1.0, 0.75, wetness);

	// Normale: Sickenkippe im VIEW-Raum (NORMAL ist dort), auf dem Dach dazu die Regenringe
	vec3 bump = t_axis * tilt;
	vec2 ring = sheet_rain_ring(world_pos.xz, TIME) * rain_ripples * wetness * roof;
	bump += vec3(ring.x, 0.0, ring.y);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz);

	ALBEDO = color;
	ROUGHNESS = clamp(mix(0.85, 0.55, wetness) + rust * 0.15, 0.3, 1.0);
	METALLIC = 0.2 * (1.0 - 0.6 * rust);
	SPECULAR = 0.5;
	EMISSION = color * self_glow;
}
