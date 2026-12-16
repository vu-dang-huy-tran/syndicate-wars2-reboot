// time_bubble.gdshader – Haut der ZEITBLASE des Chromotap (combat/time_bubbles.gd, Nutzerwunsch 2026-10-19: „da wo die Waffe
// hinzielt eine große Zeitblase, alle Figuren darin bewegen sich in Zeitlupe“). Bewusst KEIN Stasis-Blau und keine Sechseck-Kuppel
// wie beim Displacertron, sondern eine schwebende Kugel aus warmem Bernstein:
//   * Fresnel-Rand in Gold mit kühlem, violettem Außensaum (Rot reicht weiter nach innen als Blau – ein prismatischer Glasrand)
//   * zarter Seifenfilm (Regenbogenschlieren, warm verschoben), der langsam über die Haut zieht
//   * drei ZIFFERBLATT-RINGE als dünne Bänder auf der Haut: zwei Randlinien, 60 Striche, jeder fünfte durchgehend, und je ein
//     heller „Sekundenzeiger“ mit Nachschein, der um sein Band läuft. Die Ringe drehen auf der Zeitlupen-Uhr (clock).
//   * KRÄUSELWELLE, wenn jemand ein- oder austritt (ripple0..3: xyz = Richtung vom Mittelpunkt, w = Startzeit auf `age`, < 0 frei):
//     die Haut beult sich dort wirklich aus (Vertex) und leuchtet als Ring auf
//   * surge 0..1: Aufblähen und Platzen (helle Front, Wabern), flicker 0..1: das Ende naht
// Die Linse, das Flimmern, die Tönung innen und das Zifferblatt am Boden rechnet der Umriss-Post-Process (outline_dither.gdshader,
// tb_*) – hier nur die leuchtende Haut. Additiv wie fx_sphere/reflect_dome, depth_draw_never (sonst zeichnet der Umriss-Pass Linien
// um die durchsichtige Hülle). cull_disabled, aber die RÜCKSEITE nur schwach und ohne Film: Vorder- und Rückseite voll addiert
// ergäben die milchige Scheibe, die bei der Schutzkuppel schon einmal die Figuren darunter verschluckt hat.
// Leuchtbudget (look-lighting-pipeline: Flächen unter 1,6): Rand bis ~0,55, Film ~0,1, dünne Linien bis ~1,1, Zeigerkopf ~1,4.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.68, 0.26);
uniform float clock = 0.0;       // Zeitlupen-Uhr der Blase (Ringe, Film)
uniform float age = 0.0;         // echte Sekunden seit dem Entstehen (Wellen)
uniform float strength = 1.0;    // 0..1 Ein-/Ausblenden
uniform float flicker = 0.0;     // 0..1 das Ende naht
uniform float surge = 0.0;       // 0..1 Aufblähen / Platzen
uniform vec3 axis0 = vec3(0.0, 1.0, 0.0);
uniform vec3 axis1 = vec3(0.8, 0.6, 0.0);
uniform vec3 axis2 = vec3(-0.5, 0.6, 0.62);
uniform vec4 ripple0 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple1 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple2 = vec4(0.0, 1.0, 0.0, -1.0);
uniform vec4 ripple3 = vec4(0.0, 1.0, 0.0, -1.0);

varying vec3 v_dir;

// Kräuselwelle: Ring, der vom Ein-/Austrittspunkt über die Kugel läuft (Winkelabstand), und Aufblitzen am Punkt selbst
float wave(vec4 rp, vec3 p) {
	if (rp.w < 0.0) {
		return 0.0;
	}
	float t = age - rp.w;
	if (t < 0.0 || t > 1.8) {
		return 0.0;
	}
	float d = acos(clamp(dot(p, normalize(rp.xyz)), -1.0, 1.0));
	float front = t * 1.9;
	float ring = exp(-pow((d - front) * 7.0, 2.0)) * exp(-t * 1.7);
	float core = exp(-d * 9.0) * exp(-t * 6.0);
	return ring + core;
}

float waves(vec3 p) {
	return wave(ripple0, p) + wave(ripple1, p) + wave(ripple2, p) + wave(ripple3, p);
}

// Ein Zifferblatt-Ring um den Großkreis senkrecht zu axis: Randlinien, 60 Striche (jeder fünfte durchgehend), Zeiger mit Nachschein.
// width = halbe Bandbreite als Winkel, spin = Drehung in Strichen, hand = Lage des Zeigers in Strichen (0..60)
float dial(vec3 p, vec3 axis, float width, float spin, float hand) {
	float lat = asin(clamp(dot(p, axis), -1.0, 1.0));
	float a = abs(lat) / width;   // 0 Bandmitte, 1 Randlinie
	if (a > 1.5) {
		return 0.0;
	}
	vec3 bx = normalize(cross(axis, abs(axis.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 by = cross(axis, bx);
	float lon = atan(dot(p, by), dot(p, bx));
	float q = lon / TAU * 60.0;
	float qs = q + spin;
	float d1 = abs(qs - round(qs));
	float d5 = abs(qs / 5.0 - round(qs / 5.0)) * 5.0;
	float edges = exp(-pow((a - 1.0) / 0.16, 2.0));
	float minor = (1.0 - smoothstep(0.07, 0.13, d1)) * smoothstep(0.35, 0.45, a) * (1.0 - smoothstep(0.85, 0.92, a));
	float major = (1.0 - smoothstep(0.10, 0.18, d5)) * (1.0 - smoothstep(0.85, 0.92, a));
	// Zeiger: Abstand in Strichen, über die Naht bei ±30 hinweg
	float dh = mod(q - hand + 90.0, 60.0) - 30.0;   // > 0: vor dem Zeiger, < 0: dahinter
	float head = exp(-pow(dh / 0.6, 2.0)) * (1.0 - smoothstep(0.7, 0.95, a));
	float tail = (dh < 0.0 ? exp(dh * 0.35) : 0.0) * (1.0 - smoothstep(0.5, 0.9, a)) * 0.3;
	return edges * 0.75 + max(minor * 0.6, major * 0.95) + head * 1.35 + tail;
}

void vertex() {
	v_dir = normalize(VERTEX);
	// Kräuselwelle: die Haut beult sich an der Stelle wirklich aus (Objektraum = Einheitskugel, × Radius über die Knotenskala)
	float w = waves(v_dir);
	// Aufblähen/Platzen: die ganze Haut wabert
	float wobble = surge * sin(v_dir.y * 9.0 + age * 14.0) * sin(v_dir.x * 7.0 - age * 11.0) * 0.035;
	VERTEX += NORMAL * (w * 0.028 + wobble);
}

void fragment() {
	vec3 p = normalize(v_dir);
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fr = 1.0 - facing;
	float side = FRONT_FACING ? 1.0 : 0.38;   // Rückseite nur gedämpft (siehe Kopf)

	// Fresnel mit Farbsaum: Gold, zum äußersten Rand hin ein kühler violetter Saum
	// Rand und Film etwas kräftiger, Ringe schmaler (Probelauf 2026-10-19): Mit 1,6 m breitem Äquatorband las sich die Blase von der
	// Seite als goldene Trommel – jetzt trägt die gewölbte Haut das Bild, die Ringe liegen als feine Gravur darauf.
	vec3 rim = vec3(pow(fr, 2.1), pow(fr, 2.6), pow(fr, 3.6)) * color * 0.62;
	rim += vec3(0.42, 0.26, 0.62) * pow(fr, 10.0) * 0.32;

	// Seifenfilm: zarte Regenbogenschlieren, warm verschoben, ziehen träge (nur Vorderseite)
	float swirl = sin(p.x * 3.1 + p.y * 1.7 + clock * 0.45) * 0.5 + sin(p.z * 2.3 - p.y * 4.0 - clock * 0.33) * 0.5;
	vec3 irid = 0.5 + 0.5 * cos(TAU * (fr * 1.3 + swirl * 0.4 + vec3(0.0, 0.33, 0.67)));
	vec3 film = irid * mix(color, vec3(1.0), 0.35) * (0.032 + 0.09 * fr) * (FRONT_FACING ? 1.0 : 0.0);

	// Zifferblatt-Ringe: Äquator leicht gekippt, zwei schräge (schmaler), gegenläufig auf der Zeitlupen-Uhr
	float ring_light = dial(p, axis0, 0.042, clock * 0.9, mod(clock * 4.0, 60.0))
		+ dial(p, axis1, 0.032, -clock * 1.4, mod(30.0 - clock * 5.5, 60.0)) * 0.85
		+ dial(p, axis2, 0.028, clock * 2.1, mod(15.0 + clock * 7.0, 60.0)) * 0.75;

	float w = waves(p);
	float glow_front = surge * (0.25 + 0.6 * fr);   // helle Front beim Aufblähen und Platzen

	vec3 col = (rim + film) * side + color * ring_light * side * 0.75;
	col += mix(color, vec3(1.0, 0.92, 0.75), 0.5) * (w * (0.35 + 0.5 * fr) + glow_front);
	float flick = mix(1.0, 0.45 + 0.55 * sin(TIME * 41.0 + p.y * 9.0 + p.x * 5.0), flicker);
	ALBEDO = col * strength * flick;
}
