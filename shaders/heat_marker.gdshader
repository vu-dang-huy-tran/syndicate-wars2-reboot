// heat_marker.gdshader – Wärme-Markierung für Röntgen-/Infrarot-Ansicht.
// Wird als material_overlay auf Menschen und Autos gelegt und schreibt einen extrem hellen Wert
// ins Bild. Der Post-Process (outline_dither.gdshader) erkennt Werte über HEAT_THRESHOLD als "warm".
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform float heat = 1.0;           // 1 = Körper, darunter z. B. Motoren
const float HEAT_SIGNAL = 100.0;    // muss deutlich über der Schwelle im Post-Process liegen

void fragment() {
	// Mitte der Fläche wärmer als die Kanten
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = vec3(HEAT_SIGNAL * heat * (1.0 - 0.45 * rim));
}
