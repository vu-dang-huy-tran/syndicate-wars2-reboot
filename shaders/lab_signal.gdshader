// lab_signal.gdshader – SIGNALLICHTER der Hängebahn im CYBER LAB (scripts/world/lab_conveyor.gd, specimen_tanks.gd).
// Nutzer 2026-10-13: „Tubes are also sometimes driven up into the ceiling and lowered somewhere else. It should look like a
// FACTORY.“ Zwei Lichter, ein Shader, kein _process:
//   mode 0  LEER-Meldung eines Docks: Dioden und Ring auf dem Sockel blinken bernstein (an 55 %, 1,25 s). Die Dioden der
//           Laborgeräte (status_led.gdshader) würfeln ihr Muster aus der Lage – ein Drittel davon leuchtet DAUERND, und ein
//           leeres Dock soll immer blinken. Der Takt je Dock kommt trotzdem aus der Lage (nie alle im Gleichtakt).
//   mode 1  RUNDUMLEUCHTE der Laufkatze: ein heller Lichtkegel läuft um die Achse der Linse (Winkel im Modellraum, 1,1
//           Umdrehungen je Sekunde). Aus, solange die Katze steht; der Instanz-Parameter active schaltet sie je Katze an,
//           ohne zweites Material.
// LEUCHTEN (look-lighting-pipeline): kleine Punkte – Energie darf über die Glow-Schwelle 1,6, der Glow macht den Funken. Der Ring
// des leeren Docks (0,38 m) bleibt mit energy 1,4 darunter: eine Fläche, die blüht, läse sich als Lampe statt als Meldung.
// STROM (power_grid.gd, Nutzer 2026-10-13): powered = 0 dimmt beide Lichter auf 10 % (PowerGrid stellt es je Mesh).
// DECKE: Die Rundumleuchte sitzt auf der Unterflasche, die mit der Kapsel in den Deckenschlitz fährt – darüber (ceiling_y, Welt)
// fällt sie weg wie Kapsel und Flasche (specimen_tank_housing.gdshader). Vorgabe = keine Decke.
shader_type spatial;
render_mode specular_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.55, 0.1);
uniform float energy = 2.4;
uniform int mode = 0;
instance uniform float active = 1.0;   // nur mode 1: 0 = Leuchte aus (Katze steht), 1 = dreht
instance uniform float powered = 1.0;
instance uniform float ceiling_y = 100000.0;

varying vec3 v_local;
varying float v_wy;

void vertex() {
	v_local = VERTEX;
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (v_wy > ceiling_y) {
		discard;
	}
	float on = 1.0;
	if (mode == 0) {
		vec3 seed = MODEL_MATRIX[3].xyz;
		float phase = fract(sin(dot(floor(seed.xz * 4.0), vec2(12.9898, 78.233))) * 43758.5453);
		on = step(fract(TIME * 0.8 + phase), 0.55);
	} else {
		float ang = atan(v_local.z, v_local.x);
		float sweep = 0.5 + 0.5 * cos(ang - TIME * 6.9);
		on = active * (0.25 + 0.75 * pow(sweep, 5.0));
	}
	ALBEDO = color * 0.22;
	ROUGHNESS = 0.4;
	METALLIC = 0.0;
	EMISSION = color * energy * max(on, 0.05) * mix(0.1, 1.0, powered);
}
