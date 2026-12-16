// path_line.gdshader – Wegstrecke eines Agenten: leuchtende Strichlinie am Boden, die Striche laufen
// zum Ziel hin. Durch Gebäude hindurch sichtbar (wie die Nummern über den Köpfen).
// UV.x: quer (0..1), UV.y: zurückgelegte Meter entlang des Wegs. COLOR.rgb = Farbe, COLOR.a = Stärke.
// COLOR.a < 0 markiert runde Punkte (Knicke und Ziel), dort beschreibt UV die Punktfläche 0..1.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform float dash_length = 0.9;   // Meter pro Strich + Lücke
uniform float dash_speed = 2.2;    // Meter pro Sekunde Richtung Ziel

void fragment() {
	float strength = abs(COLOR.a);
	float shape;
	if (COLOR.a < 0.0) {
		shape = smoothstep(1.0, 0.6, length(UV - 0.5) * 2.0);
	} else {
		float across = 1.0 - abs(UV.x - 0.5) * 2.0;
		float dash = smoothstep(0.35, 0.45, fract(UV.y / dash_length - TIME * dash_speed / dash_length))
			* smoothstep(1.0, 0.9, fract(UV.y / dash_length - TIME * dash_speed / dash_length));
		shape = smoothstep(0.0, 0.5, across) * (0.35 + 0.65 * dash);
	}
	ALBEDO = COLOR.rgb * strength * shape;
}
