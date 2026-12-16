// landmark_cinema_reel.gdshader – Leuchtende Löcher der Filmspule auf dem HOLO-PALAST (scripts/world/landmarks/cinema.gd).
// Die Spule "läuft": Das Mesh (sechs flache Scheiben um die Achse) dreht sich im Vertex-Shader um die senkrechte Achse –
// ohne Skript und ohne CPU-Kosten. Unshaded: Die Leuchtkraft steckt im ALBEDO (HDR > 1 -> Glow); die Normalen bleiben
// senkrecht wie die Spulenscheibe darunter, deshalb zeichnet der Umriss-Filter keine Ränder um die Löcher.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.1, 0.65);
uniform float energy = 2.0;
uniform float spin_speed = 0.35;   // rad/s

void vertex() {
	float a = TIME * spin_speed;
	float c = cos(a);
	float s = sin(a);
	VERTEX.xz = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xz;
}

void fragment() {
	ALBEDO = color * energy;
}
