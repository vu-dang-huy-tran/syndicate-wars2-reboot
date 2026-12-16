// wind_sway.gdshader – Teile, die im Wind schwingen: Baumkronen, Dachfahnen, Banner.
// Die Bewegung passiert komplett im VERTEX-Shader – kein bewegter Knoten, keine Zeile GDScript je Bild.
// Das ist in dieser Stadt der entscheidende Punkt: Der Frame hängt an der Render-CPU, die GPU hat Luft.
//
//   pivot_y  Höhe im Mesh, ab der sich etwas bewegt. Darunter (bzw. darüber, siehe hang) steht es fest.
//   hang     0 = steht auf dem Boden und biegt sich nach oben weg (Baum), 1 = hängt und schwingt nach unten (Fahne)
//   sway     Ausschlag in Metern je Meter Abstand vom Pivot
//   wind_strength  setzt weather.gd: bei Regen weht es stärker
shader_type spatial;
render_mode specular_toon;  // wie die Standardmaterialien des Projekts (Config.TOON_SPECULAR)

uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;
uniform float pivot_y = 0.0;
uniform float hang = 0.0;
uniform float sway = 0.08;
uniform float wind_speed = 1.1;
uniform float wind_strength = 1.0;

void vertex() {
	float lever = mix(max(VERTEX.y - pivot_y, 0.0), max(pivot_y - VERTEX.y, 0.0), hang);
	if (lever > 0.0 && wind_strength > 0.001) {
		// Phase aus der Weltposition: Nachbarbäume schwingen gegeneinander statt im Gleichschritt
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float phase = world.x * 0.35 + world.z * 0.29;
		float t = TIME * wind_speed;
		float push = sin(t + phase) * 0.65 + sin(t * 1.9 + phase * 2.3) * 0.35;
		float drift = cos(t * 0.8 + phase * 1.4) * 0.4;
		VERTEX.x += push * lever * sway * wind_strength;
		VERTEX.z += drift * lever * sway * wind_strength;
	}
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
}
