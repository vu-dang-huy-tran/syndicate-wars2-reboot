// landmark_tower_glass.gdshader – Dunkle Vorhangfassade des Syndikat-Turms (scripts/world/landmarks/tower.gd).
// Alles wird in Weltkoordinaten rund um die Turmachse gezeichnet, deshalb passt das Raster auf Quader UND auf den
// geloften Turmkörper mit abgeschrägten Ecken: schwarzes Spiegelglas, schmale Pfosten, eine dünne Leuchtlinie je
// Stockwerk, wenige erleuchtete Büros, im Erdgeschoss eine durchgehend helle Lobby. Schräge Flächen (die Schultern
// zwischen den Schäften, die Turmhaube) leuchten als Oberlichter. Flache Dächer bleiben dunkel.
shader_type spatial;
render_mode specular_toon;

#include "res://shaders/neon_reflection.gdshaderinc"

uniform vec3 glass_color : source_color = vec3(0.02, 0.035, 0.055);
uniform vec3 frame_color : source_color = vec3(0.045, 0.055, 0.075);
uniform vec3 line_color : source_color = vec3(0.45, 0.9, 1.0);
uniform vec3 window_color : source_color = vec3(0.7, 0.92, 1.0);
uniform vec3 accent_color : source_color = vec3(0.55, 0.3, 1.0);
uniform vec3 lobby_color : source_color = vec3(0.75, 0.95, 1.0);
uniform vec3 axis = vec3(0.0);        // Turmachse in Weltkoordinaten, y = Gehweghöhe
uniform float floor_height = 3.0;
uniform float pane_width = 1.0;       // Pfostenabstand
uniform float room_width = 2.0;       // ein Büro = so viele Meter Fassade (leuchtet als Ganzes)
uniform float lobby_floors = 1.0;     // so viele Stockwerke ab Gehweg sind hell erleuchtete Lobby
uniform float lit_share = 0.16;       // Anteil erleuchteter Büros
uniform float line_energy = 1.1;
uniform float window_energy = 1.5;
uniform float lobby_energy = 1.2;
uniform float skylight_energy = 0.9;
uniform float reflection_strength = 0.7;

float tg_hash(vec2 p) {
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	if (abs(world_normal.y) > 0.92) {
		// Flachdach / Terrasse
		ALBEDO = frame_color * 1.6;
		ROUGHNESS = 0.85;
		METALLIC = 0.0;
	} else {
		vec2 flat_normal = normalize(world_normal.xz);
		vec3 tangent = vec3(-flat_normal.y, 0.0, flat_normal.x);
		float along = dot(world_pos - axis, tangent);
		float height = world_pos.y - axis.y;
		float level = floor(height / floor_height);
		float in_floor = fract(height / floor_height);
		float in_pane = fract(along / pane_width);

		// Glas zwischen Pfosten und Brüstung
		float pane = step(0.09, in_pane) * step(in_pane, 0.91) * step(0.2, in_floor) * step(in_floor, 0.9);
		float floor_line = step(in_floor, 0.085);

		vec2 room = vec2(floor(along / room_width), level);
		float lobby = step(level, lobby_floors - 0.5) * step(-0.5, level);
		float lit = max(step(tg_hash(room), lit_share), lobby);
		vec3 light = mix(window_color, accent_color, step(0.82, tg_hash(room + vec2(7.0, 3.0))));
		light = mix(light * window_energy * (0.55 + 0.45 * tg_hash(room + vec2(1.0, 9.0))), lobby_color * lobby_energy, lobby);

		// Stilisierte Spiegelung wie bei den übrigen Glasfassaden (facade.gdshader)
		vec3 mirrored = reflect(-to_camera, world_normal);
		float fresnel = 0.35 + 0.65 * pow(1.0 - clamp(dot(to_camera, world_normal), 0.0, 1.0), 3.0);
		float u = neon_reflection_u(mirrored, world_pos);
		float v = world_pos.y * 0.018 - 0.12 - mirrored.y * 0.25;
		float sheen = smoothstep(0.93, 1.0, fract((along - world_pos.y) * 0.11)) * 0.35;
		vec3 reflection = (neon_reflection(u, v) + vec3(0.55, 0.75, 1.0) * sheen) * fresnel * reflection_strength;

		// Schultern und Haube: leuchtende Oberlichter, nach oben heller
		float skylight = smoothstep(0.3, 0.55, world_normal.y);

		ALBEDO = mix(frame_color, glass_color, pane);
		ROUGHNESS = mix(0.55, 0.12, pane);
		METALLIC = 0.0;
		SPECULAR = mix(0.5, 1.0, pane);
		vec3 emission = pane * (light * lit + reflection * (1.0 - lit));
		emission += line_color * line_energy * floor_line * (1.0 - lobby);
		emission = mix(emission, line_color * skylight_energy * (0.25 + 0.75 * step(0.12, in_pane) * step(in_pane, 0.88)), skylight);
		EMISSION = emission;
	}
}
