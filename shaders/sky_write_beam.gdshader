// sky_write_beam.gdshader – der dünne Schreibstrahl eines Himmelsprojektors (advertising_builder.sky_projector).
// Wunsch: "ein kleiner dünner Strahl, der das Bild zeilen- und reihenweise schreibt". Der Strahl läuft von der Linse
// am Boden genau zu der Zelle, die das Bild oben gerade schreibt – Zeile für Zeile von oben nach unten, in jeder Zeile
// von links nach rechts (write_lines x write_cols Zellen in write_time Sekunden, alle write_period Sekunden neu).
// Dieselbe Uhr und dieselben Zahlen wie holo_projection/holo_figure (write_state), darum trifft die Spitze exakt.
//
// Geometrie im Vertex-Shader: Das Mesh ist ein 1x1-QuadMesh; y (-0,5..0,5) läuft entlang des Strahls, x quer. Das Bild
// oben ist ein Billboard – seine Achsen sind die der Kamera (INV_VIEW_MATRIX) –, daraus folgt die Welt-Position der
// Schreibzelle. Das Band dreht sich zur Kamera (quer = Strahl x Blickrichtung), damit es von überall gleich dünn und
// hell wirkt (siehe scan_laser.gd: Linien brauchen Helligkeit, nicht Dicke). Der Knoten braucht eine custom_aabb
// über die ganze Höhe, sonst verwirft Godot ihn, sobald der Projektor am Boden aus dem Bild ist.
// Außerhalb der Schreibphase ist der Strahl aus.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.4, 0.7);
uniform float intensity = 3.5;
uniform float width = 0.14;
uniform float time_offset = 0.0;
uniform float write_period = 10.0;
uniform float write_time = 6.0;
uniform float write_lines = 36.0;
uniform float write_cols = 48.0;
uniform vec2 image_size = vec2(7.0, 11.0);
uniform float image_center_y = 27.5;    // Bildmitte über dem Knoten (m)
uniform float lens_y = 0.2;
// > = 0: Schreibtakt aus dieser Uhr statt aus TIME + time_offset (sky_projector_node.gd setzt sie jedes Bild, damit
// der Ton genau zum Schreiben passt).
uniform float write_clock = -1.0;

varying float along;
varying float across;
varying float active;

void vertex() {
	float t = write_clock >= 0.0 ? write_clock : TIME + time_offset;
	float cycle = mod(t, write_period);
	float progress = clamp(cycle / write_time, 0.0, 0.99999);
	active = 1.0 - step(write_time, cycle);
	float line_f = progress * write_lines;
	float line = floor(line_f);
	float column = floor(fract(line_f) * write_cols);
	vec2 cell = vec2((column + 0.5) / write_cols, (line + 0.5) / write_lines);

	vec3 base = (MODEL_MATRIX * vec4(0.0, lens_y, 0.0, 1.0)).xyz;
	vec3 center = (MODEL_MATRIX * vec4(0.0, image_center_y, 0.0, 1.0)).xyz;
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 tip = center + right * (cell.x - 0.5) * image_size.x + up * (0.5 - cell.y) * image_size.y;

	along = VERTEX.y + 0.5;
	across = VERTEX.x * 2.0;
	vec3 mid = mix(base, tip, along);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 side = normalize(cross(tip - base, eye - mid));
	vec3 world = mid + side * VERTEX.x * width;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	// weicher Rand, heller weißer Kern – eine Linie, kein Balken
	float edge = 1.0 - smoothstep(0.0, 1.0, abs(across));
	float core = smoothstep(0.55, 1.0, edge);
	float flicker = 0.85 + 0.15 * sin((TIME + time_offset) * 53.0);
	float ends = smoothstep(0.0, 0.02, along) * (0.6 + 0.4 * along);
	vec3 col = color * edge + vec3(1.0) * core * 0.6;
	ALBEDO = col * intensity * flicker * ends * active;
}
