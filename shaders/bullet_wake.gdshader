// bullet_wake.gdshader – DIE SPUR EINER SNIPERKUGEL im Stil von Matrix: Die Luft entlang der Flugbahn wirft Ringwellen, das Bild
// dahinter wird verbogen. Ein zur Kamera gedrehtes Band von der Mündung bis zum Einschlag (fx.bullet_wake):
//   UV.x quer zur Bahn (0..1, Mitte = die Bahn selbst), UV.y entlang (0 Mündung .. 1 Einschlag), NORMAL = Richtung quer zur
//   Bahn in Weltkoordinaten (das Band liegt in Weltkoordinaten, Modellmatrix = Einheit).
// Drei Dinge machen den Eindruck:
//   1) DIE WELLE LÄUFT DER KUGEL NACH. Eine Front wandert in einem Bruchteil der Lebenszeit von der Mündung zum Einschlag;
//      nur HINTER ihr ist die Luft in Bewegung – davor ist das Bild unberührt.
//   2) RINGWELLEN NACH AUSSEN. An jeder Stelle der Bahn laufen Wellenkämme von der Achse weg und werden dabei schwächer –
//      im Schnitt sind das die konzentrischen Ringe, von der Seite sieht man sie als Bänder, die das Bild seitlich verschieben.
//   3) KERNRÖHRE. Direkt an der Achse zieht die Luft das Bild kurz zusammen, bevor die Wellen losgehen.
// Dazu eine kleine CHROMATISCHE AUFSPALTUNG an den Wellenkämmen (wie bei shock_lens): Sonst sieht es nach Glasfehler aus.
//
// ZUR DECKKRAFT, dieselbe Falle wie bei shock_lens/heat_haze: screen_tex entsteht VOR dem Transparent-Pass. Das Band deckt nur,
// wo es wirklich verbiegt, und wird über render_priority vor den Partikeln gezeichnet. STÄRKE: Erst 0,16 (Bildschirmanteil) – der
// Nutzer fand es „viel zu stark“ (alles verschmiert, Regenbogensäume); gemessen sind schon 0,05 ein deutliches Verbiegen der Gehwegkanten,
// jetzt 0,022 und kaum Aufspaltung: ein Flimmern der Luft, kein Glasfehler.
//
// age/strength sind INSTANCE-Uniforms: alle Spuren teilen sich EIN Material, jede hat trotzdem ihren eigenen Stand.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float chroma = 0.1;           // wie weit Rot und Blau auseinanderlaufen (nur ein Hauch)
uniform float ring_frequency = 8.0;   // Wellenkämme über die halbe Breite (Bogenmaß je Bandbreite): wenige, breite Wellen
uniform float bullet_share = 0.1;     // so viel der Lebenszeit braucht die Kugel von der Mündung bis zum Einschlag

instance uniform float age = 0.0;        // 0 = Schuss, 1 = Spur verflogen
instance uniform float strength = 0.022; // Versatz in Bildschirmanteilen

varying vec2 across_screen;   // Richtung quer zur Bahn im Bild
varying vec2 along_screen;    // Richtung entlang der Bahn im Bild

void vertex() {
	// Richtung quer zur Bahn im Bild (Bildschirm-Y läuft nach unten)
	vec2 v = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xy;
	across_screen = normalize(v + vec2(0.00001)) * vec2(1.0, -1.0);
	along_screen = vec2(across_screen.y, -across_screen.x);
}

void fragment() {
	float u = UV.x * 2.0 - 1.0;     // -1 .. 1 quer
	float t = UV.y;                  // 0 .. 1 entlang
	float a = abs(u);

	// Die Kugel ist bei t angekommen, wenn age >= t * bullet_share. Davor ist hier nichts, danach vergeht die Zeit weiter.
	float since = clamp((age - t * bullet_share) / max(1.0 - t * bullet_share, 0.0001), 0.0, 1.0);
	float reached = smoothstep(0.0, 0.04, age - t * bullet_share);

	// Wellenkämme laufen von der Achse nach außen (a wächst mit der Zeit seit dem Durchgang) und werden schwächer
	float crest = sin((a - since * 1.4) * ring_frequency);
	float falloff = pow(1.0 - a, 1.5) * pow(1.0 - since, 1.3);
	// An den Enden der Bahn weich auslaufen
	float ends = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.93, 1.0, t));
	float env = falloff * reached * ends;

	// Kernröhre: dicht an der Achse zieht es das Bild zur Bahn hin, nur kurz nach dem Durchgang
	float tube = exp(-a * a * 35.0) * (1.0 - smoothstep(0.0, 0.35, since)) * reached * ends;

	float side = u >= 0.0 ? 1.0 : -1.0;
	float push = crest * env * 0.85 - tube * 1.1;          // positiv: nach außen, negativ: zur Achse
	// Auch ENTLANG der Bahn schiebt die Welle (um eine Viertelwelle versetzt): Sonst verschöbe sie Dinge, die QUER über die Bahn
	// laufen (Fahrbahnmarkierungen, Gehwegkanten), nur in ihrer eigenen Richtung – man sähe nichts. So wellen sie sich.
	float swing = sin((a - since * 1.4) * ring_frequency + 1.5708) * env * 0.8;
	vec2 offset = (across_screen * side * push + along_screen * swing) * strength;

	float c = chroma * min(abs(crest * env) * 2.0, 1.0);
	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + offset * (1.0 + c)).r;
	col.g = texture(screen_tex, SCREEN_UV + offset).g;
	col.b = texture(screen_tex, SCREEN_UV + offset * (1.0 - c)).b;

	ALBEDO = col;
	ALPHA = clamp((abs(push) + abs(swing)) * 3.0, 0.0, 1.0);
}
