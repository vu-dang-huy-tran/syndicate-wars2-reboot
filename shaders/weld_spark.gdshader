// weld_spark.gdshader – SCHWEISSFUNKEN der Fertigungsstraße (scripts/world/cyborg_line.gd): Zeichenmaterial eines GPUParticles3D.
// Jeder Funke ist ein kurzer Strich ENTLANG seiner Flugrichtung, quer zur Kamera gedreht (Lehre laser_sight/scan_laser: ein Quader
// oder ein rundes Billboard wäre aus der 40-Grad-Kamera ein Klumpen). Die Prozessseite (ParticleProcessMaterial,
// particle_flag_align_y) legt die Y-Achse des Teilchens auf die Geschwindigkeit; hier wird das Band aus Mitte, Flugrichtung und
// Blickrichtung gebaut, der Schweif zeigt nach hinten. INSTANCE_CUSTOM.y ist die Lebensphase 0..1: weißgelb → orange → rot,
// zugleich dunkler. Die einzigen Teile der Straße über der Glow-Schwelle 1,6 – 1 bis 2 Bildpunkte groß (Merksatz: Flächen nie).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 hot = vec3(1.0, 0.86, 0.55);
uniform vec3 cool = vec3(1.0, 0.32, 0.05);
uniform float energy = 3.6;
uniform float width = 0.022;
uniform float streak = 0.12;

varying float v_age;
varying float v_across;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len_axis = length(axis);
	vec3 dir = len_axis > 0.0001 ? axis / len_axis : vec3(0.0, 1.0, 0.0);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - origin);
	vec3 side = cross(dir, to_cam);
	float side_len = length(side);
	side = side_len > 0.001 ? side / side_len : vec3(1.0, 0.0, 0.0);
	vec3 world = origin + side * VERTEX.x * width - dir * (0.5 - VERTEX.y) * streak;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_across = VERTEX.x * 2.0;
}

void fragment() {
	float life = 1.0 - v_age;
	float core = 1.0 - abs(v_across);
	ALBEDO = mix(cool, hot, life * life) * energy * life * (0.35 + 0.65 * core);
}
