// facade.gdshader – Hausfassade: Fenster- und Wandtextur in Weltkoordinaten (keine UV-Verzerrung
// bei beliebigen Quadergrößen), beleuchtete Fenster, spiegelndes dunkles Glas, Toon-Licht.
// Texturen kommen aus ProceduralTextures.facade(): Albedo, Emission, Oberfläche (R Rauheit, G Glas).
//
// ZIMMER HINTER DER SCHEIBE (Interior Mapping): Statt einer aufgemalten Leuchtfläche wird je Scheibe ein
// Kasten hinter der Wand geschnitten – Rückwand, Seitenwände, Decke mit Lampe, Möbelstück, manchmal jemand
// am Fenster oder ein flackernder Fernseher. Dreht man die Kamera, wandert der Blick in die Zimmer hinein.
// Das passiert komplett im Fragment-Shader: keine Geometrie, kein Licht, keine Zeile GDScript je Bild.
//
// RELIEF: Fenster liegen zurück, Rahmen stehen vor. Die Normalen werden aus der Glasmaske abgeleitet,
// dadurch bekommen die Laibungen echte Schattierung – aus dem Quader wird eine Fassade.
//
// VARIATION: 1008 Häuser teilen sich 10 Fassadenmaterialien. Der Instanz-Parameter `variation` verschiebt
// Farbe, Helligkeit und die Fensterspalten je Haus, ohne ein zweites Material anzulegen.
//
// VERFALL (grime.gdshaderinc, Regler sw2_decay): Die Fassade ist nie sauber. Sockelruß, Wasser- und Rostfahnen,
// abgeplatzter Putz, Risse, Graffiti bis 3,6 m, trübes Glas, vernagelte und dauerhaft zerbrochene Scheiben. Wie stark,
// hängt vom Viertel ab (gr_zone) und von der Lichtsignatur (signature.w).
//
// STRASSENSCHEIN AM TURMFUSS (Config.TOWER_STREET_WASH, Uniform street_wash): Hochhäuser (Baukörper ab 18 m) stehen unten im
// Neonlicht ihres Viertels – Farbverlauf vom Hausfuß nach oben, alle 9 m ein anderer Ton, nur auf Wand. Fuß und Höhe des
// Hauses kommen OHNE Instanz-Parameter aus dem Quader (vertex(): fb_house). 0 = aus, dann rechnet alles wie vorher.
//
// Schaden (Instanz-Parameter damage, destruction.gd): Ruß breitet sich aus, Fenster erlöschen, glühende Risse,
// in einzelnen Fenstern brennt es.
// Zerbrochene Scheiben (Instanz-Parameter broken_0..11 = Trefferpunkt, w = 1): die ganze Scheibe wird dunkel,
// nur gezackte Glasreste am Rahmen bleiben (destruction.gd: hit_glass).
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft

#include "res://shaders/neon_reflection.gdshaderinc"
#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Rost, Graffiti, vernagelte Fenster (sw2_decay)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 0.0416667;       // 1/24: 8 Stockwerke pro Texturkachel -> 3 m pro Etage
uniform float emission_energy = 2.0;
uniform float reflection_strength = 1.3;
uniform float reflection_height_scale = 0.018;  // wie schnell das Spiegelbild mit der Gebäudehöhe zum Himmel wandert
uniform float interior_depth = 2.6;       // Tiefe des Zimmers hinter der Scheibe in Metern (0 = aus)
uniform float interior_strength = 1.0;    // 0 = wie früher, eine flache Leuchtfläche
uniform float relief_strength = 0.40;     // Stärke der Fensterlaibungen (0 = glatte Wand)
uniform float grime_strength = 0.5;       // Schmutzfahnen auf der Wand (0 = saubere Fassade)
uniform float wetness = 0.0;              // Regen auf den Scheiben: Rinnsale (setzt weather.gd über material_library)
// STRASSENSCHEIN AM TURMFUSS. Stärke (Faktor auf die wahrgenommene Wandhelligkeit), 0 = aus. Gewöhnliches Uniform mit
// Vorgabe 0 (KEIN Shader-Global: project.godot bleibt unberührt, und was ohne Stadtbau eine Fassade zeigt, sieht aus wie
// vorher). Gesetzt von material_library._facade_material (Config.tower_wash_level) und vom Regler „Street glow on towers“
// (graphics_settings); Materialkopien (Einsturzpakete) erben den Wert.
uniform float street_wash = 0.0;
const float WASH_MIN_HOUSE = 17.95;     // Baukörper ab 18 m (TowerDressing.MIN_HEIGHT); 5 cm Luft für die Rundung im Varying
const float WASH_SEGMENT = 9.0;         // Farbabschnitt entlang der Wand – MUSS 9 bleiben: gr_wall_vergnuegen teilt genauso
const float WASH_REACH_SHARE = 0.40;    // Reichweite über dem Fuß = dieser Anteil der Haushöhe ...
const float WASH_REACH_MIN = 10.0;      // ... mindestens 10 m: das Vordach der Türme (3,6 m) verdeckt den Fuß, darüber muss noch etwas stehen
const float WASH_REACH_MAX = 16.0;      // ... höchstens 16 m (bei Zoom 36 endet das Bild auf Pivot-Tiefe bei 13 m)
const float WASH_PLATEAU = 0.25;        // unterstes Viertel der Reichweite volle Stärke, darüber weicher Auslauf ...
const float WASH_PLATEAU_MIN = 4.5;     // ... mindestens aber bis 4,5 m über dem Fuß: sonst läge die volle Stärke ganz hinter dem Vordach
const float WASH_WALL_GAMMA = 0.5;      // Wandhelligkeit = Luma hoch das: 0,5 = wie das Auge sie sieht (Putz 0,047 linear -> 0,22);
                                        // 1,0 = streng linear (dann Stärke um 2 nötig), 0 = glatter Farbfilm ohne Wandstruktur
const float WASH_SEAM_DIP = 0.7;        // an der Naht zwischen UNGLEICHEN Farbabschnitten so viel dunkler (die Mischung wäre sonst grau)
const float WASH_PLEASURE_GAIN = 1.5;   // Vergnügungsviertel: der Schein ersetzt dort den alten Saum (0,11 flach) und darf nicht dunkler sein
const float WASH_UNPOWERED = 0.0;       // Rest bei stromlosem Haus (signature.x und .z = 0): 0 = Turmfuß mit aus
const float WASH_CAP = 0.25;            // Deckel je Kanal: Plakate, Graffiti, heller Putz – bleibt unter dem dunkelsten Fenster
instance uniform float damage = 0.0;            // 0 = intakt, 1 = ausgebrannt
uniform vec2 pane_size = vec2(32.0, 32.0);      // eine Scheibe in Texturpixeln (Fensterbänder: 16 x 32)
// Pro Haus: x = Farbversatz (-1 kühl … +1 warm), y = Helligkeit, z = Versatz der Fensterspalten (0..1).
// Ein einziger vec4, weil Godot nur eine begrenzte Zahl Instanz-Parameter je Shader zulässt und broken_0..11
// davon schon zwölf belegen.
instance uniform vec4 variation = vec4(0.0, 1.0, 0.0, 0.0);
// LICHTSIGNATUR des Bautyps (building_types.gd). Aus 100 m Entfernung ist sie das einzige, woran man
// ein Haus erkennt – nicht die Fassade, sondern Farbe und Muster des Eigenleuchtens.
//   x = lit    Anteil beleuchteter Fenster (0.08 = fast dunkle Masse, 1 = jedes Fenster an)
//   y = warm   Farbtemperatur der Zimmer (0 = kaltweiß, 0.5 = wie die Textur, 1 = warmes Amber)
//   z = band   1 = umlaufendes Leuchtband je Geschoss ZUSÄTZLICH zum Fensterraster (Kaufhaus, Spielhalle)
//   w = grime  zusätzliche Verwitterung, addiert auf grime_strength
// 0.5, 0.5, 0, 0 ist bewusst der neutrale Fall: genau die Fassade wie vor der Signatur.
// Godot lässt 16 Instanz-Parameter je Shader zu, damage, variation und broken_0..11 belegen 14 –
// signature ist der fünfzehnte, mehr passt nicht hinein.
instance uniform vec4 signature = vec4(0.5, 0.5, 0.0, 0.0);
instance uniform vec4 broken_0 = vec4(0.0);
instance uniform vec4 broken_1 = vec4(0.0);
instance uniform vec4 broken_2 = vec4(0.0);
instance uniform vec4 broken_3 = vec4(0.0);
instance uniform vec4 broken_4 = vec4(0.0);
instance uniform vec4 broken_5 = vec4(0.0);
instance uniform vec4 broken_6 = vec4(0.0);
instance uniform vec4 broken_7 = vec4(0.0);
instance uniform vec4 broken_8 = vec4(0.0);
instance uniform vec4 broken_9 = vec4(0.0);
instance uniform vec4 broken_10 = vec4(0.0);
instance uniform vec4 broken_11 = vec4(0.0);

float facade_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float facade_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(facade_hash(i), facade_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(facade_hash(i + vec2(0.0, 1.0)), facade_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Zimmerlicht nach Farbtemperatur: kaltweiß (warm = 0, Klinik) bis warmes Amber (warm = 1, Wohnsilo).
vec3 facade_room_tint(float warm) {
	return mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.66, 0.30), warm);
}

// Versatz der Fensterspalten in GANZEN Scheibenbreiten: Das Raster bleibt an derselben Stelle, nur der Inhalt
// wandert. Wichtig, weil destruction.gd die Scheiben nach demselben Raster nummeriert – ein krummer Versatz
// würde Risse und zersprungene Scheiben um eine halbe Scheibe verschieben.
float facade_column_offset() {
	return floor(clamp(variation.z, 0.0, 0.999) * 8.0) * (pane_size.x / 256.0);
}

// Textur-Koordinaten einer Fassadenseite (Wände senkrecht projiziert, Dach von oben)
vec2 facade_uv(vec3 pos, vec3 normal) {
	vec3 axis = abs(normal);
	if (axis.x > 0.5) {
		return vec2(pos.z * sign(normal.x), -pos.y) * uv_scale + vec2(facade_column_offset(), 0.0);
	} else if (axis.z > 0.5) {
		return vec2(-pos.x * sign(normal.z), -pos.y) * uv_scale + vec2(facade_column_offset(), 0.0);
	}
	return pos.xz * uv_scale;
}

// Liegt der Trefferpunkt hit auf derselben Seite und in derselben Scheibe wie der Pixel?
bool pane_broken(vec4 hit, vec2 pane, vec3 pos, vec3 normal) {
	if (hit.w < 0.5 || abs(dot(hit.xyz - pos, normal)) > 0.4) {
		return false;
	}
	return all(equal(floor(facade_uv(hit.xyz, normal) * 256.0 / pane_size), pane));
}

// Strecke bis zur Wand des Zimmerkastens (Kasten 0..1), Start s, Richtung d. 1e9 = diese Achse wird nie erreicht.
float facade_box_t(float s, float d) {
	if (abs(d) < 0.0001) {
		return 1e9;
	}
	return ((d > 0.0 ? 1.0 : 0.0) - s) / d;
}

// Das Zimmer hinter einer Scheibe. Der Sehstrahl dir startet auf der Scheibe bei in_pane und wird im
// Einheitskasten geschnitten (x quer, y nach unten, z in die Tiefe). Die zuerst getroffene Wand bestimmt
// die Helligkeit – daraus entsteht der Eindruck von Raumtiefe. light ist die Zimmerfarbe dieser Scheibe.
vec3 facade_room(vec2 in_pane, vec2 pane_id, vec3 dir, vec3 light) {
	float tx = facade_box_t(in_pane.x, dir.x);
	float ty = facade_box_t(in_pane.y, dir.y);
	float tz = 1.0 / max(dir.z, 0.0001);
	float t = min(tz, min(tx, ty));
	vec3 hit = vec3(in_pane, 0.0) + dir * t;

	float back = step(tz, min(tx, ty) + 0.00001);
	float side = (1.0 - back) * step(tx, ty + 0.00001);
	float updown = 1.0 - back - side;
	float ceiling = updown * step(hit.y, 0.5);   // y zeigt nach unten: 0 ist oben
	float ground = updown - ceiling;

	// Decke am hellsten (dort hängt die Lampe), Seitenwände am dunkelsten – das macht die Tiefe lesbar
	float shade = back * 0.62 + side * 0.34 + ceiling * 0.85 + ground * 0.30;
	// Deckenlampe hinten im Raum und ihr Abglanz oben an der Rückwand
	float lamp = ceiling * smoothstep(0.55, 0.95, hit.z) + back * smoothstep(0.30, 0.02, hit.y) * 0.7;

	float r1 = facade_hash(pane_id + vec2(3.7, 11.1));
	float r2 = facade_hash(pane_id + vec2(19.3, 7.7));
	float r3 = facade_hash(pane_id + vec2(41.0, 3.0));

	// Möbelstück vor der Rückwand (Schrank, Sofa): dunkle Silhouette vor heller Fläche
	float furniture = back * step(0.60 + r1 * 0.18, hit.y)
		* (1.0 - smoothstep(0.13, 0.19, abs(hit.x - (0.22 + r1 * 0.56))));

	// In etwa jedem fünften Zimmer steht jemand am Fenster und wiegt sich langsam
	float person_x = 0.2 + 0.6 * r2 + sin(TIME * 0.5 + r2 * 31.0) * 0.07;
	float person = step(0.80, r2) * back
		* (1.0 - smoothstep(0.045, 0.075, abs(hit.x - person_x)))
		* smoothstep(0.30, 0.36, hit.y);

	// Fernseher: kaltes, unruhiges Licht statt warmem Zimmerlicht
	float tv = step(0.74, r3);
	float lit = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
	float flicker = 0.55 + 0.45 * sin(TIME * 8.7 + r3 * 37.0) * sin(TIME * 3.1 + r1 * 19.0);
	vec3 room_light = mix(light, vec3(0.38, 0.56, 1.0) * (0.35 + 0.65 * lit), tv * 0.65);
	room_light *= mix(1.0, flicker, tv);

	vec3 room = room_light * (shade + lamp * 0.55);
	room *= 1.0 - furniture * 0.72;
	room *= 1.0 - person * 0.80;

	// Jalousien liegen in der Scheibenebene und wandern deshalb NICHT mit dem Blickwinkel
	float blinds = step(0.80, facade_hash(pane_id + vec2(5.9, 23.4))) * step(0.5, fract(in_pane.y * 8.0));
	return room * (1.0 - blinds * 0.65);
}

// EINSTURZ-STÜCKE (building_collapse.gd, Nutzer 2026-10-08: „der Einsturz von großen Gebäuden ist sehr starr“): Die Fassade rechnet
// sonst ALLES in Weltkoordinaten – sinkt oder kippt ein Haus, bleiben Fenster, Zimmer und Dreck im Raum stehen, und die Wand gleitet
// durch sie hindurch. Ein Einsturzstück bekommt eine Kopie des Materials mit piece_mode = 1 und piece_rest = seiner Weltlage VOR dem
// Einsturz: Position, Normale und Blickrichtung werden in diese Ruhelage zurückgerechnet, danach läuft der Shader unverändert – die
// Fassade hängt am Stück, als wäre es ein fester Körper. Der Normalenvektor für das LICHT wird zurück in den echten Weltraum gedreht.
// piece_mode = 0 (alle Häuser der Stadt): nichts davon ist aktiv, die Rechnung bleibt wie vorher.
uniform float piece_mode : hint_range(0.0, 1.0) = 0.0;
uniform mat4 piece_rest = mat4(1.0);
// Nur Einsturzpakete (building_collapse._piece_material): x = Welthöhe des Hausfußes, y = Höhe des Baukörpers VOR dem
// Einsturz. Ein Paket ist nur ein Höhenband des Hauses – aus seinem eigenen Quader läse der Shader ein niedriges Haus.
// (0, 0) = nicht gesetzt: dann gelten die Maße des Stücks selbst (mitgewanderter Aufbau).
uniform vec2 piece_house = vec2(0.0);
varying vec3 pc_pos;
varying vec3 pc_normal;
varying vec3 pc_m0;   // Drehung Welt -> Ruhelage, Spalten
varying vec3 pc_m1;
varying vec3 pc_m2;
// HAUSMASSE OHNE INSTANZ-PARAMETER (Straßenschein am Turmfuß). x = Welthöhe des Hausfußes, y = Höhe des Baukörpers in
// Metern. Der Baukörper ist ein ununterteiltes BoxMesh in Hausgröße mit Ursprung in der Mitte (MeshFactory.static_box/box):
// An JEDER seiner 24 Ecken ist |VERTEX.y| die halbe Haushöhe, und MODEL_MATRIX[3] ist die Hausmitte in der Welt. flat, weil
// der Wert je Quader konstant ist (keine Interpolation, keine Perspektivkorrektur).
varying flat vec2 fb_house;

void vertex() {
	// Hausmaße – mal die Länge der Y-Achse, falls der Körper je skaliert wird (heute nie: Länge 1)
	float fb_half = abs(VERTEX.y) * length(MODEL_MATRIX[1].xyz);
	fb_house = vec2(MODEL_MATRIX[3].y - fb_half, 2.0 * fb_half);
	if (piece_mode > 0.5) {
		// Einsturzstück. Das Fragment rechnet in der RUHELAGE (pc_pos), also auch Fuß und Höhe von dort: Pakete des
		// Fassadenquaders bekommen die Hausmaße mit (piece_house), alles andere (Aufbau) nimmt seinen eigenen Quader in piece_rest.
		float rest_half = abs(VERTEX.y) * length(piece_rest[1].xyz);
		fb_house = piece_house.y > 0.0 ? piece_house : vec2(piece_rest[3].y - rest_half, 2.0 * rest_half);
		pc_pos = (piece_rest * vec4(VERTEX, 1.0)).xyz;
		pc_normal = mat3(piece_rest) * NORMAL;
		// Skalierung (Stauchung des Stücks) abziehen: nur die Drehung zählt
		mat3 mb = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
		mat3 rb = mat3(normalize(piece_rest[0].xyz), normalize(piece_rest[1].xyz), normalize(piece_rest[2].xyz));
		mat3 w2r = rb * transpose(mb);
		pc_m0 = w2r[0];
		pc_m1 = w2r[1];
		pc_m2 = w2r[2];
	}
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	mat3 piece_w2r = mat3(1.0);   // Welt -> Ruhelage (Einheit, solange kein Einsturzstück)
	if (piece_mode > 0.5) {
		piece_w2r = mat3(pc_m0, pc_m1, pc_m2);
		world_pos = pc_pos;
		world_normal = normalize(pc_normal);
		to_camera = normalize(piece_w2r * to_camera);
	}

	// Projektion passend zur Seite des Quaders (Wände senkrecht, Dach von oben)
	vec3 axis = abs(world_normal);
	vec2 uv = facade_uv(world_pos, world_normal);
	vec2 wall = uv / uv_scale;   // Meter entlang der Fassade; wall.y zeigt nach UNTEN
	float is_wall = 1.0 - step(0.5, axis.y);  // 0 auf Dachflächen
	// Achsen der Wand in Weltkoordinaten: Richtung von +uv.x und von +uv.y
	vec3 wall_right = axis.x > 0.5 ? vec3(0.0, 0.0, sign(world_normal.x)) : vec3(-sign(world_normal.z), 0.0, 0.0);
	vec3 wall_down = vec3(0.0, -1.0, 0.0);

	vec3 surface = texture(surface_tex, uv).rgb;
	float glass = surface.g * is_wall;  // Dachflächen spiegeln nicht

	// Scheibennummer und Entfernungs-Überblendung stehen hier oben (nicht erst bei der Lichtsignatur): Die vernagelten
	// Scheiben unten brauchen sie, und die Ableitungen gehören nach oben in den einheitlichen Kontrollfluss.
	vec2 pane_uv = uv * 256.0 / pane_size;
	vec2 pane_id = floor(pane_uv);
	vec2 in_pane = fract(pane_uv);
	// FERNE: Sobald ein Bildpunkt mehrere Scheiben abdeckt, hat eine harte 0/1-Maske keine Mipmap, die sie
	// mitteln könnte – die Fassade flimmert. Bei HALBER Renderauflösung passiert das früh. fwidth misst, wie
	// viele Scheiben auf einen Bildpunkt fallen; ab einer halben wird auf den ERWARTUNGSWERT zurückgeblendet,
	// also auf das, was eine Mipmap der Maske ohnehin liefern würde.
	float pane_px = max(fwidth(pane_uv.x), fwidth(pane_uv.y));
	float pane_far = smoothstep(0.35, 0.90, pane_px);

	// Wie verwahrlost ist es hier? Zone (Block-Maßstab) + Zuschlag der Lichtsignatur (Datenspeicher, Pfandhaus)
	float decay_k = clamp(gr_zone(world_pos.xz) + clamp(signature.w, 0.0, 1.0) * 0.5 * sw2_decay, 0.0, 1.8);
	// Vernagelte Scheiben (Holz oder Blech) und dauerhaft zerbrochene: je Scheibe ein fester Wurf. In Slums häufiger.
	float pane_glassy = step(0.05, surface.g) * is_wall;
	// Stadtteil-Profil: in den Slums ist fast jedes fünfte Fenster vernagelt, im Regierungsviertel kaum eines
	float boards_k = clamp(gr_style_b(world_pos.xz).z, 0.0, 2.0);
	float board = step(1.0 - min(0.07 * min(decay_k, 1.6) * boards_k, 0.25), gr_hash(pane_id + vec2(41.3, 6.7))) * pane_glassy * (1.0 - pane_far);
	float perm_broken = step(1.0 - min(0.055 * min(decay_k, 1.6) * boards_k, 0.2), gr_hash(pane_id + vec2(7.7, 13.1))) * (1.0 - board);
	glass *= 1.0 - board;

	vec3 albedo = texture(albedo_tex, uv).rgb;
	ROUGHNESS = surface.r;
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 1.0, glass);

	// Pro Haus leicht andere Fassade: Farbe wärmer/kühler und insgesamt heller/dunkler
	albedo *= vec3(1.0 + variation.x * 0.16, 1.0, 1.0 - variation.x * 0.16) * variation.y;

	// Relief: Glas (surface.g = 1) liegt zurück, Wand und Rahmen stehen vor. Die Steigung der Glasmaske
	// ergibt die Störung der Normalen -> jede Fensterlaibung bekommt ihre eigene Schattierung.
	if (relief_strength > 0.001 && is_wall > 0.5) {
		float step_uv = 1.0 / 256.0;
		float hx = texture(surface_tex, uv + vec2(step_uv, 0.0)).g - texture(surface_tex, uv - vec2(step_uv, 0.0)).g;
		float hy = texture(surface_tex, uv + vec2(0.0, step_uv)).g - texture(surface_tex, uv - vec2(0.0, step_uv)).g;
		vec3 shaped = normalize(world_normal + (wall_right * hx + wall_down * hy) * relief_strength);
		NORMAL = normalize((VIEW_MATRIX * vec4(transpose(piece_w2r) * shaped, 0.0)).xyz);   // Licht rechnet im echten Weltraum
	}

	// REGEN AUF GLAS: Rinnsale laufen die Scheiben herunter. Schmale Bahnen, je Bahn ein eigener Tropfenzug
	// mit eigenem Tempo; die Normale kippt quer zur Bahn, dadurch fängt das Rinnsal Licht, und die Scheibe
	// wird darunter spiegelglatt. Nur bei Nässe, nur auf Glas.
	float rain_sheen = 0.0;
	if (wetness > 0.01 && glass > 0.05 && is_wall > 0.5) {
		float rain_height = -wall.y;
		float lane = wall.x * 5.0;                        // fünf Bahnen je Meter
		float lane_id = floor(lane);
		float lane_x = fract(lane) - 0.5;
		float speed = 0.5 + facade_hash(vec2(lane_id, 1.0)) * 0.9;
		float drop = facade_noise(vec2(lane_id * 3.1, rain_height * 1.6 + TIME * speed));
		float rivulet = smoothstep(0.58, 0.78, drop) * (1.0 - smoothstep(0.12, 0.30, abs(lane_x)));
		float film = wetness * glass;
		vec3 base = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);  // ggf. schon mit Relief
		vec3 shaped = normalize(base + transpose(piece_w2r) * (wall_right * lane_x * 1.4 + wall_down * (drop - 0.5) * 0.8) * rivulet * film);
		NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
		ROUGHNESS = mix(ROUGHNESS, 0.04, film * 0.8);
		rain_sheen = rivulet * film;
	}

	// Schmutzfahnen: Regen läuft die Wand herunter, weiter oben stärker. Nur auf der Wand, nicht auf Glas.
	// Der Zuschlag aus der Signatur macht einzelne Bauten (Datenspeicher, Pfandhaus) sichtbar verwahrloster.
	float grime = grime_strength + clamp(signature.w, 0.0, 1.0);
	if (grime > 0.001 && is_wall > 0.5) {
		float height = -wall.y;  // Meter über dem Boden
		float streak = facade_noise(vec2(wall.x * 0.7, height * 0.05));
		float run = smoothstep(0.40, 0.92, streak) * smoothstep(2.0, 14.0, height);
		// Der Faktor MUSS geklemmt werden: grime_strength geht im Grafik-Panel bis 1.5, der Zuschlag aus der
		// Signatur bis 1.0 – 2.5 * 0.5 zieht die Albedo rechnerisch unter null, und eine negative Albedo
		// liefert an der Wand Farben, die es nicht gibt.
		albedo *= max(0.0, 1.0 - run * grime * 0.5 * (1.0 - glass));
	}

	// VERWITTERUNG (grime.gdshaderinc): Tonwolken, Sockelruß, Wasser- und Rostfahnen, abgeplatzter Putz, Risse, trübes
	// Glas und die Graffiti-Fläche dieser Wand. Das Graffiti (tag) liegt nur auf der Wand, nicht auf Glas.
	vec4 tag;
	float glass_dirt;
	vec3 style_emis;
	float rough = ROUGHNESS;
	// Feinheiten der Stadtteil-Optik (Nieten, Ankerlöcher, Mörtelfugen) nur aus der Nähe: Meter je Bildpunkt entlang der Wand
	float fine = 1.0 - smoothstep(0.03, 0.09, max(fwidth(wall.x), fwidth(wall.y)));
	if (sw2_decay > 0.001 && is_wall > 0.5) {
		// Seed je Wandseite UND je Hausreihe, damit zwei Häuser nicht dieselben Graffiti an derselben Stelle tragen
		float side_seed = axis.x > 0.5 ? 31.0 * sign(world_normal.x) + floor(world_pos.x / 8.0) : 57.0 * sign(world_normal.z) + floor(world_pos.z / 8.0);
		gr_facade(wall, world_pos.xz, side_seed, clamp(signature.w, 0.0, 1.0) * 0.5 * sw2_decay, glass, fine, albedo, rough, tag, glass_dirt, style_emis);
	} else {
		tag = vec4(0.0);
		glass_dirt = 0.0;
		style_emis = vec3(0.0);
	}
	ROUGHNESS = rough;
	albedo = mix(albedo, tag.rgb, tag.a);
	ROUGHNESS = mix(ROUGHNESS, 0.6, tag.a);
	// Vernagelte Scheibe: Holz oder Blech mit Brettfugen, kein Glas, kein Licht
	vec3 board_col = mix(vec3(0.20, 0.135, 0.08), vec3(0.15, 0.16, 0.17), step(0.5, gr_hash(pane_id + vec2(8.1, 1.3))));
	board_col *= 0.7 + 0.5 * step(0.10, fract(in_pane.y * 5.0));
	albedo = mix(albedo, board_col, board);
	ROUGHNESS = mix(ROUGHNESS, 0.92, board);
	SPECULAR = mix(SPECULAR, 0.3, board);

	// LICHTSIGNATUR: Welche Scheibe brennt, entscheidet nicht mehr allein die Textur. Je Scheibe fällt ein
	// fester Wurf, den lit gegen zwei Schwellen prüft: unter 0.5 erlöschen Fenster der Textur, über 0.5
	// kommen dunkle Scheiben dazu. Genau bei 0.5 bleibt die Fassade Pixel für Pixel die von vorher.
	float sig_warm = clamp(signature.y, 0.0, 1.0);
	vec3 sig_tint = facade_room_tint(sig_warm);
	// Zimmerfarbe je Scheibe in der Scheibenmitte abtasten, damit sie im ganzen Fenster gleich ist.
	// textureLod, weil die Mitte innerhalb einer Scheibe konstant ist und die Ableitung sonst an den
	// Scheibenrändern in die falsche Mip-Stufe springt.
	vec2 center_uv = (pane_id + 0.5) * pane_size / 256.0;
	vec3 tex_light = textureLod(emission_tex, center_uv, 0.0).rgb;
	float tex_on = step(0.02, max(tex_light.r, max(tex_light.g, tex_light.b)));
	float pane_rand = facade_hash(pane_id + vec2(11.7, 29.3));
	// STADTTEIL: ärmere Viertel haben weniger beleuchtete Fenster, reiche mehr (Karte C, grime.gdshaderinc)
	vec4 style_c = gr_style_c(world_pos.xz);   // EINE Abtastung der Karte C: Fensterlicht hier, Stil-Nummer für den Straßenschein unten
	float lit_k = gr_light_k(style_c);
	float keep = clamp(signature.x * 2.0, 0.0, 1.0) * min(lit_k, 1.0);         // lit < 0.5: Fenster der Textur gehen aus
	float extra = clamp(signature.x * 2.0 - 1.0, 0.0, 1.0) * min(lit_k, 1.0) + max(lit_k - 1.0, 0.0) * 0.35;  // lit > 0.5: dunkle Scheiben kommen dazu
	float pane_on = max(tex_on * step(pane_rand, keep), step(pane_rand, extra));
	// Scheiben, die die Textur dunkel lässt, hat niemand eingefärbt – sie bekommen das Zimmerlicht der
	// Signatur, ungleich hell, damit kein Fenster wie das andere aussieht.
	vec3 pane_light = mix(sig_tint * (0.40 + 0.35 * facade_hash(pane_id + vec2(3.1, 47.9))), tex_light, tex_on);
	// Farbtemperatur: bei 0.5 unberührt (Neonfenster der Textur), zu den Enden hin voll nach kaltweiß bzw.
	// Amber gezogen. Der Faktor 1.2 hält die Helligkeit, weil beide Tönungen dunkler als Weiß sind.
	float tint_pull = abs(sig_warm - 0.5) * 2.0;
	pane_light = mix(pane_light, sig_tint * dot(pane_light, vec3(0.299, 0.587, 0.114)) * 1.2, tint_pull);

	// Fensterhelligkeit: entweder wie früher die flache Leuchtfläche oder das Zimmer dahinter.
	// Neu angeschaltete Scheiben hat die Textur nicht gezeichnet, sie holen sich ihre Form aus der Glasmaske.
	float window_mask = step(0.05, surface.g) * is_wall * (1.0 - board);
	vec3 tex_emission = texture(emission_tex, uv).rgb;   // über die Mipmaps gemittelt, flimmert nie
	vec3 near_emission = mix(pane_light * window_mask, tex_emission, tex_on) * pane_on;
	// Erwartungswert für die Ferne: die gemittelte Textur mal dem Anteil, den keep stehen lässt, plus die
	// zusätzlich angeschalteten Scheiben. Deren Fläche ist der Glasanteil des Bildpunkts mal 0.5 – die
	// Texturen lassen je nach Stil 50 bis 70 % der Scheiben dunkel. sig_tint * 0.575 ist der Mittelwert von
	// pane_light OHNE den Wurf je Scheibe, der aus der Ferne sonst genauso flimmern würde.
	// Beim Neutralfall (keep = 1, extra = 0) steht hier exakt die alte Fassade: tex_emission.
	vec3 far_emission = tex_emission * keep + sig_tint * 0.575 * glass * extra * 0.5;
	vec3 window_emission = mix(near_emission, far_emission, pane_far) * emission_energy * mix(1.0, variation.y, 0.6);
	// Das Zimmer hinter der Scheibe wird mit derselben Entfernung ausgeblendet. Es MUSS hier stehen: es
	// überschreibt window_emission auf jedem Glaspixel vollständig, und da es seinerseits am harten
	// Schaltzustand pane_on und an Würfen je Scheibe hängt, käme das Flimmern über das Zimmer zurück.
	// Ein Raum hinter einer Scheibe, die kleiner als ein Bildpunkt ist, ist ohnehin nur Rauschen –
	// aus der Ferne bleibt die gemittelte Leuchtfläche übrig, und der Strahlschnitt entfällt ganz.
	if (interior_depth > 0.01 && interior_strength > 0.001 && glass > 0.01 && pane_far < 0.995) {
		vec2 pane_m = pane_size / (256.0 * uv_scale);  // Scheibenmaße in Metern
		vec3 into = -to_camera;
		vec3 dir = vec3(dot(into, wall_right) / pane_m.x,
			dot(into, wall_down) / pane_m.y,
			max(dot(to_camera, world_normal), 0.05) / interior_depth);
		// Das Zimmer erbt Farbe und Schaltzustand der Scheibe: ein dunkles Haus ist auch hinter dem Glas dunkel,
		// der Rest des Grundwerts hält die Zimmer gerade noch lesbar.
		vec3 light = pane_light * pane_on * emission_energy + vec3(0.05, 0.055, 0.08);
		// Deckel bei 2.2: eine große Leuchtfläche darüber kippt nach AgX und Palette ins entsättigte Weiß
		vec3 room = min(facade_room(in_pane, pane_id, dir, light), vec3(2.2));
		window_emission = mix(window_emission, room, glass * interior_strength * (1.0 - pane_far));
	}

	// Umlaufendes Leuchtband je Geschoss. Die Teilung kommt aus der WELTHÖHE mit Config.FLOOR_HEIGHT = 3 m,
	// damit das Band über Vor- und Rücksprünge hinweg auf einer Höhe umläuft. Große Fläche, deshalb 1.5 statt
	// der Neonleisten-Energie – ab 2.5 kippt sie ins weiße Nichts.
	// Das Band ist kein reiner ERSATZ für das Fensterraster: band = 1 bekommen auch Häuser MIT Fenstern –
	// die Spielhalle und jedes zehnte gewöhnliche Haus nehmen die Fassade des Viertels (building_types.gd,
	// building_builder.facade_signature). Ein Riegel, dem dabei alle Fenster ausgehen, ist aus der Ferne ein
	// totes Haus. Deshalb max() statt mix(): beleuchtete Fenster bleiben stehen, das Band füllt die Wand
	// dazwischen. Eine echte Addition wäre zu hell – beim Kaufhaus lägen Lichtschlitz (1.6) und Band (1.5)
	// übereinander und die Fläche kippte ins Weiß. Die Albedo des Bandes liegt nur auf der WAND, damit das
	// Band die Scheiben nicht übermalt.
	float sig_band = clamp(signature.z, 0.0, 1.0) * min(lit_k, 1.0);
	if (sig_band > 0.001 && is_wall > 0.5) {
		float in_floor = fract(-wall.y / 3.0);
		float strip = smoothstep(0.32, 0.40, in_floor) * smoothstep(0.68, 0.60, in_floor);
		albedo = mix(albedo, sig_tint * 0.30, strip * sig_band * (1.0 - glass));
		window_emission = max(window_emission, sig_tint * strip * 1.5 * mix(1.0, variation.y, 0.5) * sig_band);
	}

	// Spiegelung: im flachen Blickwinkel stärker (Fresnel)
	// Aus der Vogelperspektive zeigt eine senkrechte Scheibe physikalisch nur die dunkle Straße.
	// Stilisiert: unten am Gebäude spiegeln sich Nachbarhäuser, weiter oben Leuchtreklamen und Himmelsschein.
	vec3 mirrored = reflect(-to_camera, world_normal);
	float fresnel = 0.35 + 0.65 * pow(1.0 - clamp(dot(to_camera, world_normal), 0.0, 1.0), 3.0);
	float u = neon_reflection_u(mirrored, world_pos);
	float v = world_pos.y * reflection_height_scale - 0.12 - mirrored.y * 0.25;
	// schräge Glanzstreifen über die Glasflächen -> sofort als Glas lesbar
	float along = uv.x / uv_scale;
	float sheen = smoothstep(0.93, 1.0, fract((along - world_pos.y) * 0.11)) * 0.35;

	// STRASSENSCHEIN AM TURMFUSS (Config.TOWER_STREET_WASH; street_wash = Stärke, 0 = aus). Gemaltes Licht der Straße:
	// Farbverlauf vom HAUSFUSS nach oben, in der Farbe des Viertels, alle 9 m entlang der Wand einer von zwei Tönen.
	//   * Nur Baukörper ab 18 m (fb_house.y aus vertex()) – niedrige Häuser, Aufbauten, Brocken laufen hier nie hinein.
	//   * MAL der Wandhelligkeit (albedo steht hier fertig da: Variation, Schmutzfahnen, Verfall, Stil, Graffiti, Bretter,
	//     Leuchtband) – Ruß, Algen, Risse und Sprühfarbe zeichnen sich im Schein ab, es wird kein glatter Farbfilm.
	//   * Nur auf Wand (1 - glass): Scheiben behalten Zimmer, Spiegelbild und Bruch.
	//   * Geht mit dem Strom des Hauses aus (signature.x und .z = 0, power_grid / destruction) – kein eigener Parameter.
	//   * Reine ALU, keine Abtastung, kein fwidth: darf in dieser Verzweigung stehen (Regel der grime.gdshaderinc).
	vec3 street_glow = vec3(0.0);
	if (street_wash > 0.001 && is_wall > 0.5 && fb_house.y >= WASH_MIN_HOUSE) {
		int wash_sid = gr_style_of(style_c);
		float wash_foot = -wall.y - fb_house.x;   // Meter über dem Hausfuß (nicht Welthöhe: Gelände; im Einsturz Ruhelage)
		// Seed der Wandseite – wörtlich die Rechnung von side_seed im Verfallszweig oben (dort lokal). MUSS gleich bleiben:
		// Im Vergnügungsviertel wird damit der alte Saum DIESER Wand abgezogen, und die Farbabschnitte laufen über die
		// Hausgrenze zum niedrigen Nachbarn in derselben Flucht durch.
		float wash_seed = axis.x > 0.5 ? 31.0 * sign(world_normal.x) + floor(world_pos.x / 8.0) : 57.0 * sign(world_normal.z) + floor(world_pos.z / 8.0);
		// ABSCHNITTE: dieselbe 9-m-Teilung und derselbe Wurf wie gr_wall_vergnuegen (floor(wall.x / 9.0), seed), aber weich –
		// gerechnet wird von Abschnittsmitte zu Abschnittsmitte, um die Grenze herum blendet es über 2,5 m.
		float wash_seg = wall.x / WASH_SEGMENT - 0.5;
		float wash_cell = floor(wash_seg);
		float wash_blend = smoothstep(0.36, 0.64, wash_seg - wash_cell);
		float wash_h0 = gr_hash(vec2(wash_cell, wash_seed));
		float wash_h1 = gr_hash(vec2(wash_cell + 1.0, wash_seed));
		float wash_pick = mix(step(0.5, wash_h0), step(0.5, wash_h1), wash_blend);        // welcher der zwei Töne
		float wash_var = mix(fract(wash_h0 * 7.31), fract(wash_h1 * 7.31), wash_blend);   // 0..1 je Abschnitt: näher an einer Reklame oder ferner
		// VERLAUF: unten volle Stärke (mindestens bis über das Vordach), darüber weicher Auslauf; Reichweite nach Haushöhe,
		// je Abschnitt etwas anders
		float wash_reach = clamp(fb_house.y * WASH_REACH_SHARE, WASH_REACH_MIN, WASH_REACH_MAX) * mix(0.82, 1.12, wash_var);
		float wash_fall = 1.0 - smoothstep(max(wash_reach * WASH_PLATEAU, WASH_PLATEAU_MIN), wash_reach, wash_foot);
		// WANDHELLIGKEIT, wie das Auge sie sieht (siehe WASH_WALL_GAMMA): Der Putz der Textur (0,24) ist linear nur 0,047
		float wash_wall = pow(max(dot(albedo, vec3(0.299, 0.587, 0.114)), 0.0001), WASH_WALL_GAMMA);
		// STADTTEIL: arme Viertel haben weniger Neon – derselbe Wohlstandsfaktor wie das Fensterlicht (Karte C, Kanal G),
		// abgeflacht: Slums 0,64, Industrie 0,74, Wohnen 0,90, Zentrum 1,0, Finanz 1,13. Bei sw2_decay 0 überall 1,0.
		float wash_district = clamp(0.35 + 0.65 * lit_k, 0.6, 1.15);
		float wash_power = mix(WASH_UNPOWERED, 1.0, step(0.0005, max(signature.x, signature.z)));
		float wash_amount = street_wash * wash_district * wash_power * wash_fall * mix(0.85, 1.15, wash_var) * (1.0 - glass);
		// NAHT zwischen ungleichen Abschnitten: wash_pick ist nur dort gebrochen. Die Mitte zweier Töne kann neutral grau sein
		// (Zentrum: Cyan + Amber), und Grau macht die Palette sandbraun – also dort dunkler: zwei Lichtquellen mit Fuge.
		wash_amount *= 1.0 - WASH_SEAM_DIP * 4.0 * wash_pick * (1.0 - wash_pick);
		if (wash_sid == 3) {
			// VERGNÜGUNGSVIERTEL: Der alte Saum (gr_wall_vergnuegen, steckt in style_emis) wird bei Türmen ERSETZT, nicht
			// verdoppelt – also hier wieder abgezogen (Zwilling gr_spill_vergnuegen; Plakate und Goldsplitter bleiben stehen).
			// max(): ohne Verfall (sw2_decay 0) war nichts addiert, und Rundungsreste dürfen nicht negativ werden.
			style_emis = max(style_emis - gr_spill_vergnuegen(wall, -wall.y, wash_seed, 1.0 - glass), vec3(0.0));
			wash_amount *= WASH_PLEASURE_GAIN;
		}
		street_glow = min(gr_street_tone(wash_sid, wash_pick) * (wash_wall * wash_amount), vec3(WASH_CAP));
	}

	vec3 emission = window_emission
		+ (neon_reflection(u, v) + vec3(0.55, 0.75, 1.0) * sheen) * glass * fresnel * reflection_strength * (1.0 - 0.6 * glass_dirt)
		+ vec3(0.55, 0.75, 1.0) * rain_sheen * 0.45  // Rinnsale glänzen (unter der Glow-Schwelle)
		+ tag.rgb * tag.a * 0.22                     // Sprühfarbe leuchtet leise, damit sie auf dunkler Wand nicht untergeht
		+ style_emis;                                // Neon-Schein, Goldsplitter, Plakate der Stadtteil-Optik

	float wash_keep = 1.0;   // was Brandruß und Risse vom Straßenschein übrig lassen (nur im Schadensblock kleiner)
	if (damage > 0.001) {
		float n = facade_noise(wall * 0.3) * 0.6 + facade_noise(wall * 1.1) * 0.3 + facade_noise(wall * 3.7) * 0.1;
		// Ruß: bedeckt mit wachsendem Schaden immer mehr der Wand
		float soot = smoothstep(n - 0.12, n + 0.12, damage * 1.15);
		albedo = mix(albedo, vec3(0.03, 0.026, 0.024), soot * 0.92);
		glass *= 1.0 - soot * 0.8;
		// Fenster erlöschen zellweise (Stockwerk 3 m, Fensterachse 2 m)
		vec2 cell = floor(wall / vec2(2.0, 3.0));
		float cell_rand = facade_hash(cell);
		float lights_out = max(step(cell_rand, damage * 1.25), soot);
		emission *= 1.0 - lights_out * 0.95;
		// RISSE (Nutzer 2026-10-11 über die alten glühenden Höhenlinien eines Rauschfelds: "sieht nicht gut aus"): ein kantiges
		// Rissnetz aus der Grunge-Textur (G = Kanten eines verbogenen Voronoi-Netzes, tools/make_grunge.gd) in zwei Maßstäben.
		// Es wächst mit dem Schaden von einzelnen Stellen aus über die Wand (Schwelle gegen grobe Flecken) und ist DUNKEL –
		// Mauerwerk reißt, es glüht nicht. texture() hier ist unbedenklich: damage ist je Haus fest, kein Bildpunktwert.
		float spread = gr_tex(wall + vec2(3.7, 1.9), 23.0).x;
		float crack_zone = smoothstep(spread - 0.1, spread + 0.1, damage * 1.2 - 0.15);
		float crack_line = max(gr_tex(wall, 9.0).y, gr_tex(wall + vec2(5.3, 2.1), 3.4).y * smoothstep(0.4, 0.8, damage));
		// Kern des Risses tiefschwarz, daneben eine helle Abbruchkante (abgeplatzter Putz) – so liest er sich auch auf
		// dunkler Fassade bei Nacht, ganz ohne zu leuchten (das Glühen war der Kritikpunkt)
		float crack = smoothstep(0.45, 0.8, crack_line) * crack_zone;
		float chipped = smoothstep(0.12, 0.35, crack_line) * (1.0 - smoothstep(0.4, 0.6, crack_line)) * crack_zone;
		albedo = mix(albedo, albedo * 1.6 + vec3(0.05, 0.048, 0.045), chipped * 0.6);
		albedo = mix(albedo, vec3(0.006, 0.005, 0.005), crack);
		emission *= 1.0 - crack;
		glass *= 1.0 - crack;
		// BRANDZONEN: grobe Flecken, in denen es drinnen brennt – erst ab gut halbem Schaden. Nur dort Feuerfenster.
		float fire_zone = smoothstep(0.55, 0.75, gr_tex(wall + vec2(9.1, 4.4), 17.0).x) * smoothstep(0.5, 0.95, damage);
		// BRENNENDE FENSTER: Flammen züngeln vom Boden des Stockwerks hoch (nach oben wandernde Flecken der Grunge-Textur),
		// unten gelb, oben dunkelrot, darüber Rauch im Fenster statt einer flach orange gefüllten Scheibe
		float fire_rand = facade_hash(cell + vec2(17.3, 5.1));
		float burning = step(1.0 - 0.5 * fire_zone, fire_rand) * step(0.1, surface.g) * is_wall;
		float from_floor = fract(wall.y / 3.0);   // 0 an der Decke, 1 am Boden des Stockwerks (wall.y zeigt nach unten)
		float tongue = texture(sw2_grunge, vec2(wall.x * 0.9, wall.y * 0.55 + TIME * 0.9) / 3.0).r;
		float flame = clamp(from_floor * 1.5 - 0.45 + (tongue - 0.5) * 1.1, 0.0, 1.0);
		vec3 fire_col = mix(vec3(0.75, 0.10, 0.02), vec3(1.0, 0.55, 0.14), flame * flame);
		float flicker = 0.8 + 0.2 * sin(TIME * 9.0 + fire_rand * 40.0);
		emission += fire_col * flame * burning * flicker * 2.2;
		albedo = mix(albedo, vec3(0.02, 0.018, 0.017), burning * (1.0 - flame) * 0.8);
		ROUGHNESS = mix(surface.r, 1.0, soot);
		SPECULAR = mix(0.5, 1.0, glass);
		// Straßenschein: fremdes Licht – es erlischt NICHT zellweise mit den Fenstern (lights_out), geht aber unter dem Ruß
		// unter (gleicher Faktor 0,95) und in den Rissen aus.
		wash_keep = (1.0 - soot * 0.95) * (1.0 - crack);
	}
	// STRASSENSCHEIN dazu – nach dem Schadensblock (siehe wash_keep), vor den zerbrochenen Scheiben (die überschreiben die
	// Emission auf Glas ohnehin). Hinter der Uniform-Abfrage, damit bei Stärke 0 kein Rechenschritt dazukommt.
	if (street_wash > 0.001) {
		emission += street_glow * wash_keep;
	}
	// Zerbrochene Scheiben: dunkles Loch, gezackte Glasreste am Rahmen
	if (surface.g > 0.1 && axis.y < 0.5) {
		// pane_id aus der Lichtsignatur oben ist dieselbe Scheibennummer – zwei Namen für dieselbe Rechnung
		// hätten bedeutet, dass eine spätere Änderung an pane_size nur einen von beiden erwischt.
		bool broken = pane_broken(broken_0, pane_id, world_pos, world_normal) || pane_broken(broken_1, pane_id, world_pos, world_normal)
			|| pane_broken(broken_2, pane_id, world_pos, world_normal) || pane_broken(broken_3, pane_id, world_pos, world_normal)
			|| pane_broken(broken_4, pane_id, world_pos, world_normal) || pane_broken(broken_5, pane_id, world_pos, world_normal)
			|| pane_broken(broken_6, pane_id, world_pos, world_normal) || pane_broken(broken_7, pane_id, world_pos, world_normal)
			|| pane_broken(broken_8, pane_id, world_pos, world_normal) || pane_broken(broken_9, pane_id, world_pos, world_normal)
			|| pane_broken(broken_10, pane_id, world_pos, world_normal) || pane_broken(broken_11, pane_id, world_pos, world_normal);
		if (broken || perm_broken > 0.5) {
			float px = 3.0 / 256.0;
			float near_frame = 0.0;
			near_frame = max(near_frame, step(texture(surface_tex, uv + vec2(px, 0.0)).g, 0.1));
			near_frame = max(near_frame, step(texture(surface_tex, uv - vec2(px, 0.0)).g, 0.1));
			near_frame = max(near_frame, step(texture(surface_tex, uv + vec2(0.0, px)).g, 0.1));
			near_frame = max(near_frame, step(texture(surface_tex, uv - vec2(0.0, px)).g, 0.1));
			float jag = facade_hash(floor(uv * 256.0 / 1.5));
			float shard = near_frame * step(0.35, jag);
			albedo = mix(vec3(0.01, 0.01, 0.012), vec3(0.45, 0.6, 0.72), shard);
			emission = vec3(0.15, 0.22, 0.3) * shard;
			ROUGHNESS = mix(1.0, 0.1, shard);
		}
	}
	ALBEDO = albedo;
	EMISSION = emission;
}
