// landmark_arena_seats.gdshader – LEERE Sitzreihen der KAMPFARENA (scripts/world/landmarks/stadium.gd).
// Ersetzt den alten Zuschauer-Shader: hier sitzt niemand mehr. Zwischen zwei Kämpfen stehen die Ränge leer, das
// Flutlicht brennt, und man sieht nur noch die Struktur – Stufe, Sitzschale, Spalt, Stufe, Sitzschale ...
//   Reihen    – je Reihe vorn eine waagerechte Betonstufe, darauf eine schmale dunkle Sitzschale (Anthrazit mit
//               leichter Tonabweichung je Sitz), dazwischen Spalten im Schatten. Die Normale wird mitgekippt, damit
//               die Toon-Beleuchtung echte Stufen zeichnet.
//   Blöcke    – alle block_length Meter ein Treppengang aus hellerem Beton (mit eigenen Stufenkanten), in der
//               Blockmitte unten ein pechschwarzes Ausgangsmundloch.
//   Verfall   – vereinzelt fehlende/zerbrochene Schalen und größere Flickstellen aus nacktem Beton, dazu ein
//               gesperrter Abschnitt der Gegenseite, in dem fast alle Sitze ausgebaut sind. Ein paar
//               zurückgelassene Gegenstände liegen als stumpfe Farbflecken auf den Schalen.
//   Notlicht  – am Gang alle emergency_spacing Meter ein kleines bernsteinfarbenes Leuchtfeld (Energie 1.2, bleibt
//               also unter der Glow-Schwelle und brennt nicht aus); ein Teil der Felder ist ausgefallen. Das gibt
//               dem leeren Rang Tiefe.
// UV.x = Bogenlänge um die Schüssel in Metern, UV.y = Höhe in Metern (-> waagerechte Reihen rundherum),
// UV2.x = Anteil entlang der Profilstrecke (0 = Oberkante des Rangs, 1 = Unterkante).
// Aus der Ferne (Reihe schmaler als ein Pixel) blendet das Feinmuster zum Flächen-Mittelwert aus – sonst flimmern
// die Streifen in der halben Pixel-Auflösung (Moiré), sobald die Kamera schwenkt. Gänge, Mundlöcher und Notlichter
// bleiben erhalten, denn die machen den leeren Rang auch bei Zoom 70 lesbar.
// Das Bild ist dunkel: Albedo der Schalen liegt bei 0.10–0.20, damit die Ränge nicht in reinem Schwarz verschwinden.
shader_type spatial;
render_mode cull_back, specular_disabled;  // weiches Licht (Config.TOON_DIFFUSE = false)

uniform vec3 seat_color : source_color = vec3(0.13, 0.14, 0.17);       // Sitzschalen: Anthrazit mit Blaustich
uniform vec3 step_color : source_color = vec3(0.24, 0.245, 0.255);     // Beton der Stufen und Gänge (heller)
uniform vec3 emergency_color : source_color = vec3(1.0, 0.52, 0.12);   // Notbeleuchtung am Gang
uniform vec2 seat_size = vec2(0.62, 0.42);    // Sitzbreite, Reihenhöhe (Meter)
uniform float lap_length = 100.0;             // Umfang der Schüssel in UV.x-Metern (für den gesperrten Abschnitt)
uniform float block_length = 7.85;            // Abstand der Treppengänge
uniform float emergency_spacing = 2.0;        // Höhenabstand der Notleuchten am Gang (Meter)
uniform float self_glow = 0.45;               // Eigenleuchten: hält die Ränge im dunklen Bild lesbar (kein Bloom)
uniform float glow = 1.0;                     // Regler für die Notbeleuchtung

float seat_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// --- Raster: ein Sitz je Zelle (UV.x), eine Reihe je Zeile (UV.y) ---
	float seat_f = UV.x / max(seat_size.x, 0.05);
	float row_f = UV.y / max(seat_size.y, 0.05);
	vec2 id = vec2(floor(seat_f), floor(row_f));
	float sx = fract(seat_f);
	float sy = fract(row_f);                      // 0 = vordere Stufenkante, 1 = Anschluss an die nächste Reihe
	float pick = seat_hash(id);
	float tone = seat_hash(id + vec2(13.1, 7.7));
	float litter = seat_hash(id + vec2(41.0, 3.3));

	// --- Blöcke: Treppengang bei in_block = 0, Ausgangsmundloch unten in der Blockmitte ---
	float in_block = fract(UV.x / max(block_length, 1.0));
	float to_aisle = min(in_block, 1.0 - in_block) * block_length;   // Meter bis zur Gangmitte (läuft über die Naht)
	float aisle = 1.0 - smoothstep(0.32, 0.44, to_aisle);
	float to_mouth = abs(in_block - 0.5) * block_length;
	float mouth = (1.0 - smoothstep(0.40, 0.50, to_mouth))
		* smoothstep(0.64, 0.68, UV2.x) * (1.0 - smoothstep(0.92, 0.96, UV2.x));

	// --- Gesperrter Abschnitt: auf der Gegenseite sind die Sitze ausgebaut ---
	float sector = fract(UV.x / max(lap_length, 1.0));
	float derelict = 1.0 - smoothstep(0.0, 0.025, abs(sector - 0.52) - 0.025);

	// --- Stufenprofil einer Reihe: vorn die Trittfläche, darauf die Schale, oben der Schattenspalt ---
	float tread = 1.0 - smoothstep(0.30, 0.38, sy);
	float shadow = smoothstep(0.88, 0.94, sy);
	float side_gap = clamp(smoothstep(0.10, 0.06, sx) + smoothstep(0.90, 0.94, sx), 0.0, 1.0);
	float shell = (1.0 - tread) * (1.0 - shadow) * (1.0 - side_gap);
	float crevice = max(shadow, side_gap * (1.0 - tread));

	// --- Fehlstellen: einzelne zerbrochene Schalen, gröbere Flickstellen, im gesperrten Abschnitt fast alles ---
	float broken = step(mix(0.955, 0.30, derelict), pick);
	vec2 patch_id = floor(vec2(seat_f / 4.0, row_f / 2.0));
	float patch = step(0.92, seat_hash(patch_id + vec2(5.5, 19.0)));
	float bare = clamp(broken + patch, 0.0, 1.0) * (1.0 - aisle);

	// --- Farben ---
	vec3 seat = seat_color * (0.85 + 0.30 * tone);
	vec3 concrete = step_color * (0.90 + 0.20 * seat_hash(id * 0.37 + vec2(2.0, 9.0)));
	vec3 stair = step_color * mix(1.1, 1.45, 1.0 - smoothstep(0.10, 0.17, sy));  // Gang mit heller Stufenkante
	vec3 color = concrete;
	color = mix(color, seat, shell * (1.0 - bare));
	color = mix(color, seat_color * 0.42, shell * bare);        // dunkle Lücke, wo eine Schale fehlt
	color = mix(color, seat_color * 0.30, crevice * 0.85);
	color = mix(color, stair, aisle);

	// --- Zurückgelassene Gegenstände: nur stumpfe Farbflecken auf der Schale ---
	vec3 litter_color = vec3(0.30, 0.09, 0.07);                 // umgekippter Becher
	if (litter > 0.994) {
		litter_color = vec3(0.30, 0.28, 0.22);                  // zerknülltes Papier
	} else if (litter > 0.988) {
		litter_color = vec3(0.09, 0.19, 0.25);                  // liegengebliebene Jacke
	}
	float blob = 1.0 - smoothstep(0.17, 0.26, length((vec2(sx, sy) - vec2(0.5, 0.52)) * vec2(1.0, 1.25)));
	color = mix(color, litter_color, step(0.982, litter) * blob * shell * (1.0 - bare));

	// --- Moiré-Schutz: ab etwa einer Reihe pro Pixel nur noch der Flächen-Mittelwert ---
	float footprint = max(fwidth(seat_f), fwidth(row_f));
	float sharp = 1.0 - clamp(footprint * 1.6 - 0.35, 0.0, 1.0);
	vec3 far_tone = mix(seat_color, step_color, 0.34) * 0.94;
	far_tone = mix(far_tone, step_color * 0.62, derelict);
	color = mix(mix(far_tone, step_color * 1.18, aisle), color, sharp);
	color = mix(color, vec3(0.02, 0.02, 0.028), mouth);

	// --- Notbeleuchtung: alle emergency_spacing Meter ein Leuchtfeld am Gang, ein Teil ist ausgefallen ---
	// aisle_id zählt die Gänge (über die Gangmitte hinweg gleich!), damit eine Leuchte nicht halb ausfällt.
	float lamp_span = max(emergency_spacing, 0.5);
	float aisle_id = floor(UV.x / max(block_length, 1.0) + 0.5);
	float lamp_phase = seat_hash(vec2(aisle_id, 7.0));      // jeder Gang setzt seine Leuchten etwas anders an
	float lamp_step = UV.y / lamp_span + 0.5 - lamp_phase;
	float lamp_y = abs(fract(lamp_step) - 0.5) * lamp_span;
	float dead = step(0.74, seat_hash(vec2(aisle_id, floor(lamp_step))));
	float lamp = (1.0 - smoothstep(0.13, 0.19, to_aisle)) * (1.0 - smoothstep(0.12, 0.18, lamp_y)) * (1.0 - dead);
	float halo = (1.0 - smoothstep(0.18, 0.60, to_aisle)) * (1.0 - smoothstep(0.20, 0.75, lamp_y)) * (1.0 - dead);
	color = mix(color, emergency_color * 0.55, lamp);
	color += emergency_color * halo * 0.045;

	// --- Tiefe des Rangs: oben liegt er im Schatten der Randkrone, unten im Flutlicht des Kampfbodens ---
	float depth_shade = mix(0.82, 1.08, UV2.x);

	// --- Stufen sichtbar machen: Trittflächen nach oben, Schalen leicht nach vorn, Spalten nach unten ---
	float tilt = mix(-0.22, 0.85, max(tread, aisle));
	tilt = mix(tilt, -0.70, crevice);
	tilt = mix(tilt, 0.0, mouth);
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_normal = normalize(world_normal + vec3(0.0, 0.55 * tilt * sharp, 0.0));

	// Die Schüssel steht im Eigenschatten von Randkrone und Dach: ohne ein Eigenleuchten säuft der halbe Bildschirm
	// im dunklen Bild ab. Das Leuchten trägt das Stufenmuster, bleibt aber weit unter der Glow-Schwelle (1.6).
	vec3 shaded = color * depth_shade;
	ALBEDO = shaded;
	ROUGHNESS = mix(0.58, 0.92, max(max(tread, aisle), bare * shell));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	EMISSION = shaded * self_glow
		+ emergency_color * (lamp * 1.2 + halo * (1.0 - lamp) * 0.22 + mouth * 0.1) * glow;
}
