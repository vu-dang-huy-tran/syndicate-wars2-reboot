// landmark_casino_shoji.gdshader – Shoji-Fensterbänder und Eingangstür der PAGODE (scripts/world/landmarks/casino.gd).
// Was der Spieler sieht: statt einer gleichmäßig warm leuchtenden Platte ein Sprossengitter aus dunklem Holz mit
// Papierfeldern, die alle etwas anders hell sind (die Zimmer dahinter sind verschieden beleuchtet), und in einem Teil
// der Felder ein weicher dunkler Fleck, der langsam hinter dem Papier vorbeizieht – ein Gast, der am Fenster
// entlanggeht. Die goldene Eingangstür bekommt dasselbe Gitter, nur feiner und ohne Gäste.
// Warum die einzelnen Schichten:
//   Weltprojektion  – die Bänder sind Surface.ring-Kästen ohne brauchbare UV. Das Gitter wird aus den Weltkoordinaten
//                     relativ zur Instanzmitte (MODEL_MATRIX[3]) aufgespannt; die Ebene folgt der dominanten Achse
//                     der WELT-Normalen (fragment-NORMAL wäre View-Space): ±X-Seiten nehmen z als Laufkoordinate,
//                     ±Z-Seiten x, senkrecht immer die Höhe über dem Gehweg.
//   Deckflächen     – Ober-/Unterseiten der Kästen und die flache Leuchtschwelle im Tor liegen in derselben Surface:
//                     dort gibt es kein Gitter, nur Papierleuchten (mit v = Höhe wäre die ganze Schwelle je nach
//                     Zufall Sprosse oder Papier). Die waagerechten Sprossenreihen sind um eine halbe Zelle versetzt,
//                     damit auch die 6 cm hohe Stirnseite der Schwelle in einer Papierzeile liegt.
//   Sprossen-Fade   – 7-cm-Sprossen sind aus 45 m knapp 2 px, aus 90 m 1 px: die Sprossenmaske wird per fwidth
//                     antialiast und darunter zum Flächenmittel (~23 % dunkel) ausgeblendet – kein Moiré beim Schwenk.
//   Seitenversatz   – der Zell-Hash bekommt je Gebäudeseite einen Versatz, sonst zeigten +X- und +Z-Seite exakt
//                     dasselbe Feldmuster (die Kamera sieht beide Seiten gleichzeitig).
//   Schatten        – langsam (Standard 0,07 Durchläufe/s, aus 45 m 1–2 px/s; schneller flimmert es in der Palette),
//                     weicher Rand, und der Laufweg reicht über beide Zellränder hinaus: der Fleck tritt hinter der
//                     einen Sprosse hervor und verschwindet hinter der anderen, statt an der Zellkante aufzupoppen.
//   Emissionsbudget – Papier glow × (1 ± tone_spread), Sprossen 0, Schatten × (1 − shadow_depth): die Bänder landen
//                     im Mittel bei ~0,75 (Vorgabe ≤ 0,9), die Tür bei ~1,15 (glow 1,6, nur die hellsten Felder
//                     streifen die Glow-Schwelle 1,6). Papier-Albedo dunkel, damit die Torlichter nichts ausbrennen.
//   Keine Körnung auf dem Papier – aus 45 m würde sie nur zu Rauschen verwaschen.
shader_type spatial;
render_mode specular_toon;  // weiches Licht wie der Rest der Stadt, nur die Glanzlichter bleiben gestuft

uniform vec3 paper_color : source_color = vec3(1.0, 0.55, 0.2);
uniform vec3 mullion_color : source_color = vec3(0.08, 0.06, 0.05);
uniform vec2 grid = vec2(0.6, 0.55);          // Feldraster in Metern: x = Abstand der senkrechten, y = der waagerechten Sprossen
uniform float mullion = 0.07;                 // Sprossenbreite in Metern
uniform float glow = 1.0;                     // Grundleuchten des Papiers (Tür 1.6)
uniform float tone_spread = 0.2;              // Feldton 1 ± tone_spread (Tür 0.1, sonst brennen helle Felder weiß aus)
uniform float shadow_share = 0.2;             // Anteil der Felder mit einem Gast dahinter (Tür 0)
uniform float shadow_speed = 0.07;            // Durchläufe je Sekunde – ein Durchlauf = einmal quer durch das Feld
uniform vec2 shadow_axes = vec2(0.18, 0.28);  // Halbachsen der Schattenellipse (quer, hoch) in Metern
uniform float shadow_depth = 0.55;            // so viel Leuchten nimmt der Schatten weg

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Sprossenmaske quer zu einer Rasterrichtung: 1 auf der Sprosse (mittig auf der Zellgrenze), Kante um einen Pixel
// weich; wird die Sprosse schmaler als ~2 px, blendet sie zum Flächenanteil mullion/spacing aus (Moiré-Schutz).
float mullion_mask(float inside, float spacing, float footprint) {
	float to_edge = min(inside, spacing - inside);   // Abstand zur nächsten Zellgrenze in Metern
	float px = max(footprint, 1e-5);                 // Meter je Bildschirmpixel entlang dieser Richtung
	float crisp = 1.0 - smoothstep(mullion * 0.5 - px * 0.5, mullion * 0.5 + px * 0.5, to_edge);
	float fade = clamp((2.0 - mullion / px) / 1.5, 0.0, 1.0);   // 0 ab 2 px Sprossenbreite, 1 unter 0,5 px
	return mix(crisp, mullion / spacing, fade);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec3 local = world_pos - MODEL_MATRIX[3].xyz;   // relativ zur Platzmitte: y = Höhe über dem Gehweg
	vec3 paper_albedo = paper_color * 0.15;
	if (n.y >= max(n.x, n.z)) {
		// Deck- und Bodenflächen der Bänder (unter dem Holzring) und die Leuchtschwelle im Tor: reines Papier
		ALBEDO = paper_albedo;
		ROUGHNESS = 0.85;
		SPECULAR = 0.1;
		EMISSION = paper_color * glow;
	} else {
		bool x_side = n.x > n.z;
		float u = x_side ? local.z : local.x;
		float v = local.y;
		// Seitenkennung 0..3 (±X, ±Z) als Versatz des Feldmusters
		float side = (x_side ? 0.0 : 2.0) + step(0.0, world_normal.x + world_normal.z);
		vec2 cell_f = vec2(u / grid.x, v / grid.y + 0.5);   // Reihen um eine halbe Zelle versetzt (siehe Kopf)
		vec2 cell = floor(cell_f);
		vec2 inside = (cell_f - cell) * grid;              // Meter innerhalb der Zelle, 0..grid
		vec2 seed = cell + vec2(side * 37.0, side * 11.0);

		// Sprossengitter: Vereinigung beider Richtungen – im Fade ergibt das genau das Flächenmittel
		float mask_u = mullion_mask(inside.x, grid.x, fwidth(u));
		float mask_v = mullion_mask(inside.y, grid.y, fwidth(v));
		float lattice = 1.0 - (1.0 - mask_u) * (1.0 - mask_v);

		// Papierfeld: eigener Ton je Zelle
		float tone = 1.0 + tone_spread * (hash21(seed) * 2.0 - 1.0);

		// Gästeschatten: in shadow_share der Felder wandert eine weiche Ellipse quer durch das Feld; der Weg reicht
		// 0,45 Zellen über beide Ränder hinaus, so taucht sie hinter der Sprosse auf und verschwindet dort auch
		float has_guest = step(hash21(seed + 7.1), shadow_share);
		float phase = fract(TIME * shadow_speed + hash21(seed + 3.3));
		float path = mix(-0.45, 1.45, phase);
		path = mix(path, 1.0 - path, step(0.5, hash21(seed + 5.5)));   // Laufrichtung je Feld
		vec2 centre = vec2(path * grid.x, 0.5 * grid.y + 0.02);
		vec2 e = (inside - centre) / shadow_axes;
		float shade = (1.0 - smoothstep(0.7, 1.0, length(e))) * has_guest;

		vec3 paper = paper_color * glow * tone * (1.0 - shadow_depth * shade);
		ALBEDO = mix(paper_albedo, mullion_color, lattice);
		ROUGHNESS = mix(0.85, 0.6, lattice);
		SPECULAR = mix(0.1, 0.3, lattice);
		EMISSION = paper * (1.0 - lattice);
	}
}
