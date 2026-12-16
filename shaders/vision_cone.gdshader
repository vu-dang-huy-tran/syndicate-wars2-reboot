// vision_cone.gdshader – SICHTKEGEL am Boden (scripts/ui/vision_cones.gd, Nutzerwunsch 2026-10-11: „führe sichtkegel ein“).
// Flacher Fächer wie in Commandos / Shadow Tactics: dünn und durchscheinend, kein Fleck. Die Geometrie baut vision_cones.gd
// je Kegel als ArrayMesh im Raum des Beobachters (Füße = Ursprung, Blick = -Z):
//   UV.x  = Anteil des Winkels (0 = linke Kante, 1 = rechte Kante; beim Kreis rundum schließen 0 und 1 aneinander),
//   UV.y  = Anteil des (an Wänden verkürzten) Speichenstrahls: 1 = da endet die Sicht,
//   UV2.x = Abstand vom Beobachter in Metern (für die Abtast-Bänder), UV2.y = 1 für den kleinen Rücken-Bogen
//           (Config.VISION_CLOSE: so nah bemerkt jeder jeden, auch hinter sich).
// HELLIGKEIT: Das Bild geht danach durch Glow (Config.GLOW_THRESHOLD 1,6) und die Pixel-Palette mit Dither. Eine schwache
// Fläche allein bandet und verschwimmt dort, darum trägt eine scharfe 1-Pixel-Kante (fwidth) die Form, die Fläche bleibt
// ein Hauch. Fläche ≤ 0,12, Kante ≤ 0,5: auch auf einer Neonpfütze (1,0) bleibt alles unter der Glow-Schwelle.
// Vertex-Farben wären auf 0..1 geklemmt – Farbe, Einblenden und Pulsieren kommen über instance uniforms (ein Material
// für alle Kegel). render_priority 127 (vision_cones.gd): auch im Röntgenbild darüber, wie die Wegelinien.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ZURÜCKGENOMMEN (Nutzer 2026-10-11: „sichtkegel ist zu prominent dargestellt“): Fläche, Kante, Bänder und Puls etwa auf
// ein Drittel; Kante und Fläche laufen nach außen fast ganz aus, das Ende der Sicht ist nur noch angedeutet.
uniform float fill_strength = 0.032;  // Fläche nah am Beobachter (nach außen bis auf 15 % davon)
uniform float rim_strength = 0.12;    // scharfe Kante: Seiten (nach außen schwächer) und Ende der Sicht (halb so stark)
uniform float band_strength = 0.012;  // nach außen laufende Abtast-Bänder (kaum sichtbar)
uniform float band_spacing = 3.2;     // Meter zwischen zwei Bändern
uniform float band_speed = 1.6;       // Meter je Sekunde nach außen
uniform float arc_strength = 0.07;    // Rücken-Bogen (VISION_CLOSE): nur angedeutet
uniform float pulse_speed = 7.0;      // Puls im Alarmzustand (rad/s)
uniform float lift = 0.04;            // knapp über dem Boden (wie die Kontaktschatten)
// Zur Kamera gezogen (Meter entlang des Sehstrahls): Bordsteine (10 cm) und flache Hänge verschlucken den Fächer nicht,
// Häuser und Figuren davor verdecken ihn trotzdem (Tiefentest bleibt an). Entlang des Sehstrahls verschoben bleibt der
// Fächer im Bild an derselben Stelle – nur die Tiefe ändert sich.
uniform float pull = 0.3;

instance uniform vec4 cone_color = vec4(0.45, 0.85, 1.0, 0.0);  // rgb = Zustandsfarbe, a = Einblenden 0..1
instance uniform vec4 cone_info = vec4(0.0);                    // x = Pulsieren 0..1, y = 1: Kreis rundum (keine Seitenkanten)

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX + vec3(0.0, lift, 0.0), 1.0);
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		view.z += pull;  // orthografisch: der Sehstrahl ist +Z
	} else {
		float d = length(view.xyz);
		view.xyz *= max(d - pull, 0.05) / max(d, 0.0001);
	}
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float pulse = cone_info.x;
	float beat = 1.0 + pulse * 0.12 * sin(TIME * pulse_speed);   // 0,88 .. 1,12 im Alarm
	vec2 w = max(fwidth(UV), vec2(0.00001));
	float value;
	if (UV2.y > 0.5) {
		// Rücken-Bogen: feine Linie am Außenrand, nach innen ein Hauch, die Enden laufen weich aus
		float edge = 1.0 - smoothstep(0.0, w.y * 1.5, 1.0 - UV.y);
		value = (edge + UV.y * UV.y * 0.12) * arc_strength;
		value *= smoothstep(0.0, 0.1, UV.x) * smoothstep(1.0, 0.9, UV.x);
	} else {
		float r = UV.y;
		float apex = smoothstep(0.0, 0.15, r);           // weicher Ansatz an den Füßen
		float radial = mix(1.0, 0.15, r);
		float fill_v = fill_strength * (1.0 + 0.15 * pulse) * apex * radial;
		float outer = (1.0 - smoothstep(0.0, w.y * 1.5, 1.0 - r)) * 0.5;
		float side = 0.0;
		if (cone_info.y < 0.5) {
			side = (1.0 - smoothstep(0.0, w.x * 1.5, min(UV.x, 1.0 - UV.x))) * apex * mix(1.0, 0.35, r);
		}
		float rim = max(outer, side) * rim_strength;
		// Phase wächst mit der Zeit und fällt nach außen: scharfe Vorderkante außen, Schweif nach innen
		float phase = fract(TIME * band_speed / band_spacing - UV2.x / band_spacing);
		float band = smoothstep(0.0, 0.06, phase) * (1.0 - smoothstep(0.06, 0.35, phase));
		band *= band_strength * apex * (1.0 - 0.6 * r);
		value = fill_v + rim + band;
	}
	ALBEDO = cone_color.rgb * value * cone_color.a * beat;
}
