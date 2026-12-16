// plasma_lance.gdshader – Der SCHLAUCH der Plasmalanze (scripts/combat/plasma_lances.gd, Neubau 2026-10-19, Nutzerwunsch:
// „überarbeite die plasma lance, die sieht so aus wie auf dem bild“). Vorlage ist eine Szene aus dem Original-Syndicate-Wars:
// ein DICKER, fast weißer, milchiger Plasmaschlauch (gemessen 213–228 je Kanal, kaum merklich bläulich/lavendel), oben heller
// wie ein beleuchtetes Rohr, unten etwas grauer, mit rundem hellem Abschluss am Ziel. Kein dünner Laser.
//
// GEOMETRIE: EIN geteiltes Rohr mit Halbkugel-Kappen (plasma_lances._build_tube_mesh) entlang +Z. Länge und Radius stehen NICHT im
// Mesh, sie kommen je Abschnitt als instance uniforms – ein Mesh und ein Material für alle Lanzen und alle Knicke (Schwarze Löcher,
// Schutzkuppeln). Kodierung: VERTEX.xy = Querschnitt (Einheitskreis, an den Kappen mit cos φ verkleinert), UV2.x = Anteil der Länge
// (0 = Anfang, 1 = Ende), UV2.y = Versatz der Kappe in Radien (−1 … 0 an der Anfangskappe, 0 … +1 an der Endkappe).
//
// WARUM blend_mix UND depth_draw_never: Der Schlauch ist in der Vorlage DECKEND milchig, nicht additiv durchscheinend – additiv läge
// er über hellem Boden als weiße Wand da. Ohne Tiefenschreiben bekommt er keinen Umriss vom Post-Process (outline_dither liest die
// Tiefe), und der weiche Rand (ALPHA über dem Blickwinkel) bleibt weich.
// WARUM cull_disabled + eigener Rückseitentest: Mit cull_back hinge die Sichtbarkeit an der Dreiecksreihenfolge des Meshs. Die
// Normale kommt hier ungespiegelt über v_nrm_view (Godot dreht NORMAL bei cull_disabled für Rückseiten um), und alles, was vom
// Betrachter wegzeigt, fällt per discard heraus – die ferne Rohrhälfte addiert sich so nie zur nahen.
//
// HELLIGKEITSBUDGET (Gedächtnis look-lighting-pipeline: Glow-Schwelle 1,6, Flächen über ~2,5 werden nach AgX entsättigtes Weiß):
//   Körper 0,7 … 1,3 (nach AgX + Palette das Lavendelweiß der Vorlage), Glanzband oben bis ~1,6, ein schmaler, kühl getönter Kern
//   (Mitte der Silhouette, ~20 % der Breite) mit ~1,3 – NICHT darüber: siehe PFIRSICH-FALLE bei core_color.
//   Alles bleibt unter 2,0, der Schwelle der anamorphen Lichtstreifen im Umriss-Post-Process.
// Farben sind LINEARE Werte (kein source_color), das Budget ist linear gerechnet.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float seg_length = 1.0;   // m: Länge dieses Abschnitts (ohne Kappen)
instance uniform float seg_offset = 0.0;   // m: Strahllänge VOR diesem Abschnitt – das Plasma fließt über Knicke ohne Sprung weiter
instance uniform float radius = 0.375;     // m: Halbmesser (stats "width" / 2; beim Loslassen schrumpft er zur Achse)
instance uniform float fade = 1.0;         // 0..1 Deckkraft (Loslassen)
instance uniform float seed = 0.0;         // je Lanze: Phase von Pulsieren und Rauschen
instance uniform vec3 tint = vec3(0.85, 0.92, 1.0);   // stats "color" der Waffe

// PFIRSICH-FALLE (Probelauf 2026-10-19 im Fenster): Ein reinweißer Kern mit 1,75 kam nach Glow, Teal/Orange-LUT und Palette als
// orange-pfirsichfarbene Dither-Strähne in der Strahlmitte und als Flecken auf der Endkappe an (gemessen 236/205/184 gegen 216/208/220
// im Körper). Darum ist der Kern jetzt kühl getönt und bleibt unter der Glow-Schwelle 1,6 – er hebt die Mitte nur leicht an.
uniform vec3 core_color = vec3(0.88, 0.92, 1.0);    // heißer Kern (kühl, NICHT reinweiß – siehe oben)
uniform vec3 rim_color = vec3(0.56, 0.6, 1.0);     // Lavendel-/Blausaum am Rand
uniform vec3 cap_color = vec3(0.8, 0.84, 1.0);     // runder Abschluss am Ziel: heller und kühler
uniform float body_gain = 1.08;                     // Grundhelligkeit des Körpers
uniform float core_gain = 1.3;                      // Kern (unter der Glow-Schwelle 1,6; vorher 1,75 -> Pfirsich)
uniform float opacity = 0.94;                       // milchig, fast deckend
uniform float flow_speed = 11.0;                    // m/s: so schnell strömt das Plasma zum Ziel
uniform float wobble = 0.05;                        // Anteil, um den der Halbmesser längs pulsiert
uniform vec3 light_dir = vec3(-0.3, 1.0, 0.25);     // gedachtes Licht von oben: oben heller, unten grauer (Vorlage)

varying vec3 v_local;      // xy = Querschnitt (Einheitskreis), z = Meter ab Abschnittsanfang
varying vec3 v_nrm_view;   // Flächennormale im Blickraum, NICHT gespiegelt (Rückseitentest)
varying float v_cap;       // 0 Körper .. 1 Spitze der Endkappe

// Wertrauschen (eigene Namen wie cv_* in convert_glow.gdshader)
float pl_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float pl_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(pl_hash(i + vec3(0.0, 0.0, 0.0)), pl_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				   mix(pl_hash(i + vec3(0.0, 1.0, 0.0)), pl_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			   mix(mix(pl_hash(i + vec3(0.0, 0.0, 1.0)), pl_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				   mix(pl_hash(i + vec3(0.0, 1.0, 1.0)), pl_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	float r = max(radius, 0.001);
	float along = UV2.x * seg_length + UV2.y * r;
	// Der Schlauch atmet: zwei langsame Wellen längs, die mit dem Plasma wandern
	float wob = 1.0 + wobble * sin(along * 2.1 - TIME * 17.0 + seed * 6.283) * (0.6 + 0.4 * sin(along * 0.73 + TIME * 5.0));
	v_local = vec3(VERTEX.xy, along);
	v_cap = UV2.x > 0.5 ? max(UV2.y, 0.0) : 0.0;
	VERTEX = vec3(VERTEX.xy * r * wob, along);
	v_nrm_view = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(v_nrm_view);
	float ndv = dot(n, VIEW);
	if (ndv <= 0.0) {
		discard;
	}
	// Rohr-Schattierung aus der WELT-Normale (unabhängig von der Kamera): oben hell, unten grauer, ein Glanzband oben
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float lit = clamp(dot(n_world, normalize(light_dir)) * 0.5 + 0.5, 0.0, 1.0);
	float shade = mix(0.74, 1.1, lit);
	float band = pow(lit, 7.0) * 0.3;
	// Fließendes Plasma: Rauschen auf dem Rohrmantel (Winkel als Kreis, also ohne Naht), das zum Ziel hin strömt
	float ang = atan(v_local.y, v_local.x);
	vec2 ring = vec2(cos(ang), sin(ang));
	float z = v_local.z + seg_offset;
	float f1 = pl_noise(vec3(z * 1.1 - TIME * flow_speed * 1.1, ring * 1.3 + vec2(seed * 7.0, 0.0)));
	float f2 = pl_noise(vec3(z * 2.9 - TIME * flow_speed * 2.9, ring * 2.6 + vec2(0.0, TIME * 1.3)));
	float plasma = f1 * 0.62 + f2 * 0.38;
	// Hellere Knoten, die die Länge entlang wandern, und ein leichtes Pulsieren
	float knots = pow(0.5 + 0.5 * sin((z - TIME * flow_speed) * 1.45 + seed * 6.283), 10.0);
	float pulse = 1.0 + 0.05 * sin(TIME * 23.0 + seed * 11.0) + 0.03 * sin(TIME * 61.0 + seed * 5.0);
	vec3 col = tint * body_gain * shade * (0.86 + 0.28 * plasma) + vec3(band);
	col += tint * knots * 0.16;
	// Heißer Kern: Mitte der Silhouette (ndv nahe 1), schmal. Samt Pulsieren höchstens ~1,4 – über 2,0 (Config.STREAK_THRESHOLD)
	// zöge der Umriss-Post-Process waagerechte Lichtstreifen aus der ganzen Strahllänge, über ~1,6 wird er pfirsichfarben.
	float core = smoothstep(0.9, 1.0, ndv);
	col = mix(col, core_color * core_gain * (0.92 + 0.12 * plasma), core * 0.8);
	// Saum: zum Rand hin Lavendel/Blau
	float rim = 1.0 - ndv;
	col = mix(col, rim_color * body_gain, smoothstep(0.5, 0.95, rim) * 0.7);
	// Runder Abschluss am Ziel: heller, kühler
	col = mix(col, cap_color * body_gain * 1.15, smoothstep(0.0, 0.8, v_cap) * 0.55);
	ALBEDO = col * pulse;
	ALPHA = clamp(smoothstep(0.04, 0.45, ndv) * opacity * (0.93 + 0.07 * plasma) * fade, 0.0, 1.0);
}
