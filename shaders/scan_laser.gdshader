// scan_laser.gdshader – Hellblaues Laserlicht des Polizei-Scanners (additiv, HDR -> leuchtet im Glow).
// Die Geometrie baut scan_laser.gd; die Vertex-Farbe beschreibt jedes Teil:
//   COLOR.r = Helligkeit, COLOR.g = 1 für die Fächerfläche, COLOR.b = Zufallswert fürs Flackern,
//   COLOR.a = 1 für runde Leuchtpunkte. UV.x läuft quer über einen Strahl, UV.y von der Quelle weg.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 laser_color : source_color = vec3(0.3, 0.75, 1.0);
uniform float intensity = 1.0;  // zum Ein-/Ausblenden
// Staerke der Lichtimpulse, die den Strahl entlanglaufen. 1 = Polizeiscanner (er tastet ab, das SOLL
// pulsieren). Das Laservisier setzt 0: Ein Laserpointer ist eine durchgehende Linie, mit Impulsen sieht
// er gestrichelt aus.
uniform float pulse_strength = 1.0;
// Farbe des fast weissen Kerns. Blauweiss passt zum Polizeiscanner; ein roter Laser braucht einen warmen
// Kern, sonst wechseln sich auf einer haarfeinen Linie rote und blauweisse Pixel ab und sie wirkt gestrichelt.
uniform vec3 core_color : source_color = vec3(0.75, 0.95, 1.0);

void fragment() {
	float brightness = COLOR.r;
	float fill = COLOR.g;
	float dot_shape = COLOR.a;

	float across = clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float radial = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	float beam = pow(across, 2.5);
	float shape = mix(mix(beam, UV.y * UV.y, fill), radial * radial, dot_shape);

	// Lichtimpulse laufen die Strahlen entlang, alles flackert leicht
	float pulse = mix(1.0 - 0.4 * pulse_strength * (0.5 - 0.5 * sin(UV.y * 36.0 - TIME * 30.0 + COLOR.b * 40.0)), 1.0, max(fill, dot_shape));
	float flicker = 0.85 + 0.15 * sin(TIME * 83.0 + COLOR.b * 97.0);

	vec3 col = laser_color * brightness * shape * pulse * flicker;
	// fast weißer Kern in Strahlen und Punkten
	float core = pow(mix(across, radial, dot_shape), 10.0) * (1.0 - fill);
	col += core_color * brightness * 0.4 * core * flicker;
	ALBEDO = col * intensity;
}
