// landmark_powerplant_stripes.gdshader – Warnanstrich für das Kraftwerk (scripts/world/landmarks/powerplant.gd):
// zwei Farben im Wechsel, ohne dass dafür je Streifen ein eigenes Mesh nötig wäre.
//   mode 0: schräge Streifen in Weltkoordinaten (gelb/schwarze Mauern, Torbalken) – unabhängig von der Boxgröße
//   mode 1: Bänder entlang direction in lokalen Koordinaten (rot/weiße Ringe an Schornstein und Kühlturm)
//   mode 2: Sektoren rund um die lokale Y-Achse, period = Anzahl (Stützen vor dem glühenden Lufteinlass)
// glow_a/glow_b lassen die Farben leicht selbst leuchten, damit der Anstrich auch nachts lesbar bleibt.
shader_type spatial;
render_mode specular_toon;

uniform vec3 color_a : source_color = vec3(1.0, 0.8, 0.1);
uniform vec3 color_b : source_color = vec3(0.05, 0.05, 0.06);
uniform int mode = 0;
uniform vec3 direction = vec3(1.0, 1.0, 1.0);
uniform float period = 1.6;
uniform float offset = 0.0;
uniform float glow_a = 0.0;
uniform float glow_b = 0.0;
uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.33);
uniform float base_below = -1000.0;  // lokale Höhe, unter der nur base_color gilt (Mauersockel aus Beton)

varying vec3 local_pos;
varying vec3 world_pos;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float coord;
	if (mode == 2) {
		coord = atan(local_pos.x, local_pos.z) / TAU * period;
	} else if (mode == 1) {
		coord = (dot(local_pos, direction) - offset) / period;
	} else {
		coord = (dot(world_pos, direction) - offset) / period;
	}
	float stripe = step(0.5, fract(coord));
	vec3 albedo = mix(color_a, color_b, stripe);
	vec3 glow = mix(color_a * glow_a, color_b * glow_b, stripe);
	if (local_pos.y < base_below) {
		albedo = base_color;
		glow = vec3(0.0);
	}
	ALBEDO = albedo;
	EMISSION = glow;
	ROUGHNESS = 0.85;
}
