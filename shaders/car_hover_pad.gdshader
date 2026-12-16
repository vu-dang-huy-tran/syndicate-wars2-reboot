// car_hover_pad.gdshader – Schwebefelder unter den Autos (vehicle_builder.gd): dasselbe Leuchten wie das frühere
// emissive(pad, 3.0), aber mit einem leisen Pulsieren, damit das Luftkissen lebt statt still zu stehen.
//
// Beleuchteter Modus mit Absicht: unshaded verwirft EMISSION (dann bliebe nur das schwarze ALBEDO). Da
// Config.TOON_DIFFUSE/TOON_SPECULAR aus sind, entspricht Standard-Diffus/-Spekular dem alten StandardMaterial3D.
// Das Pulsieren läuft nur NACH UNTEN (0,76 bis 1,0 der alten Stärke): nie heller als heute, sonst kippt der Glow.
// Die Phase ist ein Instanz-Uniform, EINMAL beim Bau gesetzt (vorn und hinten versetzt, von Wagen zu Wagen
// verschieden) – so wandert der Puls über den Wagen, ohne dass die CPU je Bild etwas schreibt, und alle Wagen
// teilen sich trotzdem EIN Material je Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec3 pad_color : source_color = vec3(0.3, 0.6, 1.0);
uniform float energy = 3.0;
instance uniform float phase = 0.0;

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.5;
	// Zwei Sinus mit krummem Verhältnis: ein ruhiges Atmen plus ein feines Zittern, nie ein gleichmäßiges Blinken
	float pulse = 0.88 + 0.12 * (0.7 * sin(TIME * 5.3 + phase) + 0.3 * sin(TIME * 13.7 + phase * 2.3));
	EMISSION = pad_color * energy * pulse;
}
