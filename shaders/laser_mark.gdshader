// laser_mark.gdshader – Marken des Laservisiers (laser_sight.gd): Punkt auf der Trefferzone, Trefferlinie und Stopp-Balken. Anders als der Strahl selbst (scan_laser.gdshader) OHNE Tiefentest: Eine Person verdeckte
// sonst einen Teil der Marke (sie sitzt in Brusthöhe INNERHALB des Körpers).
// Die Geometrie baut laser_sight.gd; COLOR.rgb = Farbe (0..1), COLOR.a = Form: 0,5 Punkt, 1 Band.
// UV läuft 0..1 über das Viereck; beim Band ist UV.x die Richtung quer zur Linie.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform float intensity = 0.8;   // bewusst unter 1: Die Marken sollen nicht leuchten (kein Glow), nur lesbar sein

void fragment() {
	float kind = COLOR.a;
	float a = 0.0;
	if (kind < 0.75) {
		// Punkt mit weichem Rand
		float r = length(UV - 0.5) * 2.0;
		a = 1.0 - smoothstep(0.45, 1.0, r);
	} else {
		// Band: fast voll deckend, weicher Rand quer
		float c = abs(UV.x - 0.5) * 2.0;
		a = 1.0 - smoothstep(0.55, 1.0, c);
	}
	ALBEDO = COLOR.rgb * a * intensity;
}
