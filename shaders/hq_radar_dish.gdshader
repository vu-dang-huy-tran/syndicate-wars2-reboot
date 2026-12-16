// hq_radar_dish.gdshader – Schüssel des HQ-Radars (scripts/world/hq_radar.gd), ersetzt landmark_barracks_radar.
// Dreht sich im Vertex-Shader um die senkrechte Achse durch den Mesh-Ursprung (kein Skript pro Frame, auch im
// Schattenpass). Zustände kommen als Uniforms:
//   parked 0..1  Blend vom Drehwinkel auf park_yaw (gehackt/zerstört). Das Skript kann TIME nicht lesen, darum
//                wird nicht "angehalten", sondern auf einen festen Winkel überblendet – den Ruck deckt der Hack-Blitz.
//   droop 0..1   die Schüssel nickt um die lokale X-Achse nach vorn ab (droop_angle im Bogenmaß).
//   scorch 0..1  verrußt: dunkel, matt, kein Eigenleuchten.
//   self_glow    leichtes Eigenleuchten unter der Glow-Schwelle, damit die Schüssel nachts lesbar bleibt.
// Beleuchtung im Toon-Stil wie die übrigen Materialien, beidseitig sichtbar (Schüssel von vorn und hinten).
shader_type spatial;
render_mode specular_toon, cull_disabled;

uniform vec3 albedo : source_color = vec3(0.62, 0.68, 0.6);
uniform float spin_speed = 0.7;   // rad/s
uniform float phase = 0.0;        // Startwinkel je Radar (nicht alle im Gleichtakt)
uniform float parked : hint_range(0.0, 1.0) = 0.0;
uniform float park_yaw = 0.0;
uniform float droop : hint_range(0.0, 1.0) = 0.0;
uniform float droop_angle = 0.55;
uniform float scorch : hint_range(0.0, 1.0) = 0.0;
uniform float self_glow = 0.15;
uniform float roughness = 0.5;
uniform float metallic = 0.3;

void vertex() {
	// erst abnicken (lokales Schüsselsystem, die Vorderseite +Z sinkt), dann um die Hochachse drehen
	float n = droop * droop_angle;
	mat2 nod = mat2(vec2(cos(n), sin(n)), vec2(-sin(n), cos(n)));
	VERTEX.yz = nod * VERTEX.yz;
	NORMAL.yz = nod * NORMAL.yz;
	// Drehwinkel auf eine Umdrehung gefaltet: Das Überblenden zum Parkwinkel dreht höchstens einmal herum
	float spin = mod(TIME * spin_speed + phase, 6.28318530718);
	float a = mix(spin, park_yaw, parked);
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.xz = turn * VERTEX.xz;
	NORMAL.xz = turn * NORMAL.xz;
}

void fragment() {
	vec3 base = mix(albedo, vec3(0.035), scorch);
	ALBEDO = base;
	ROUGHNESS = mix(roughness, 0.95, scorch);
	METALLIC = metallic * (1.0 - scorch);
	EMISSION = base * self_glow * (1.0 - scorch);
	// Rückseite: Godot dreht NORMAL bei cull_disabled schon selbst um – hier nicht noch einmal
}
