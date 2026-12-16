// landmark_casino_neon.gdshader – Traufen-Neon der PAGODE (scripts/world/landmarks/casino.gd).
// Ein Band läuft um jede Dachkante: Außenseite rotes Neon, Oberseite goldene Lichterkette. Wie bei einer
// Kasino-Reklame wandert ein goldener Lichtpuls um das Dach (Lauflicht) – ganz ohne Skript, nur über TIME.
// UV.x = Strecke entlang der Traufe in Metern, UV.y = 0 Außen-/Unterseite (rot), 1 Oberseite (gold).
// Bewusst zurückhaltend hell: Steht die Kamera dicht über einem Dach, füllt das Band viele Pixel – zu viel
// Leuchtkraft brennt dann über den Glow zu einer weißen Fläche aus.
shader_type spatial;
render_mode shadows_disabled;

uniform vec3 color_edge : source_color = vec3(1.0, 0.08, 0.1);
uniform vec3 color_top : source_color = vec3(1.0, 0.72, 0.18);
uniform float intensity = 1.4;
uniform float period = 3.2;   // Abstand der Lichtpulse in Metern
uniform float speed = 1.6;    // Laufgeschwindigkeit in m/s

void fragment() {
	float run = fract((UV.x - TIME * speed) / period);
	float pulse = smoothstep(0.0, 0.12, run) * (1.0 - smoothstep(0.3, 0.45, run));
	float top = step(0.5, UV.y);
	// Außenkante: rot, im Puls kurz golden; Oberkante: gold, im Puls heller
	vec3 edge = mix(color_edge * 0.9, color_top * 1.2, pulse * 0.8);
	vec3 chain = color_top * (0.45 + 0.6 * pulse);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.5;
	EMISSION = mix(edge, chain, top) * intensity;
}
