// status_led.gdshader – STATUSDIODEN (Config.INTERIOR_MOTION): die kleinen Leuchtpunkte an Racks, Automaten,
// Klemmkästen, Geräten und Aufzügen.
//
// Es gibt im Innenraum Dutzende davon, und bis hierher leuchteten alle gleichmäßig und ewig. Eine blinkende
// Diode kostet nichts und macht aus einem toten Gerät ein laufendes – aber nur, wenn nicht ALLE im selben
// Takt blinken. Genau das wäre passiert: Alle Dioden einer Farbe teilen sich EIN Material (gleiche Farbe und
// Stärke liefern aus der MaterialLibrary dasselbe), und ein Material hat nur eine Zeit.
//
// LÖSUNG OHNE ZWEITES MATERIAL: Der Ursprung der Modellmatrix – die Weltposition dieser einen Diode – liefert
// Phase, Takt und Muster. Derselbe Griff wie beim Laub (foliage.gdshader). Drei Muster:
//   Dauerlicht  – das Gerät ist an (ein Drittel; ohne sie wirkte der Raum wie ein Weihnachtsbaum)
//   Pulsen      – es arbeitet
//   Blitzen     – es meldet etwas (kurz an, lange aus)
//
// Die Dioden sind 5 cm groß, also 1 bis 3 Bildpunkte aus der Spielkamera. Ihre Energie darf deshalb über der
// Bloom-Schwelle 1,6 liegen: Der Glow macht aus dem Punkt einen sichtbaren Funken, und eine Fläche, die
// ausblühen könnte, gibt es hier nicht.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 led_color : source_color = vec3(0.2, 1.0, 0.45);
uniform float energy = 1.8;
uniform float rate = 1.0;
uniform float floor_level = 0.06;   // so viel Restglut bleibt im "Aus" – eine tote Diode wäre ein Loch

void fragment() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float phase = fract(sin(dot(seed.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float mode = fract(sin(dot(seed.xz, vec2(39.3467, 11.135))) * 24634.6345);
	float period = 1.4 + phase * 2.6;                       // 1,4 bis 4,0 s je Diode
	float t = fract((TIME * rate + phase * 7.0) / period);
	float on = 1.0;
	if (mode >= 0.34 && mode < 0.70) {
		on = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 6.2832));   // Pulsen
	} else if (mode >= 0.70) {
		on = step(t, 0.18);                                 // Blitzen
	}
	ALBEDO = led_color * 0.3;
	EMISSION = led_color * energy * max(on, floor_level);
	ROUGHNESS = 0.4;
	METALLIC = 0.0;
}
