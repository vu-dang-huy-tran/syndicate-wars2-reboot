// landmark_powerplant_dome.gdshader – Reaktorkuppel des Kraftwerks (scripts/world/landmarks/powerplant.gd):
// dunkle Panzerplatten, dazwischen glühende Fugen (Längen- und Breitenkreise). Der Puls wandert vom Sockel
// zur Kuppelspitze; jede Platte glimmt leicht von innen. Rechnet in lokalen Koordinaten einer Halbkugel,
// deren Mittelpunkt im Ursprung liegt (SphereMesh mit is_hemisphere, height = radius).
shader_type spatial;
render_mode specular_toon;

uniform vec3 shell_color : source_color = vec3(0.04, 0.13, 0.14);
uniform vec3 glow_color : source_color = vec3(0.1, 1.0, 0.75);
uniform float radius = 5.7;
uniform float meridians = 12.0;
uniform float parallels = 4.0;
uniform float seam_width = 0.3;      // Meter
uniform float seam_energy = 4.0;
uniform float panel_energy = 0.4;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 n = normalize(local_pos);
	float lat = asin(clamp(n.y, -1.0, 1.0));
	float lon = atan(n.x, n.z);
	// Abstand zur nächsten Fuge in Metern (Längenkreise rücken zur Spitze hin zusammen)
	float fm = fract(lon / TAU * meridians);
	float dm = min(fm, 1.0 - fm) * (TAU / meridians) * radius * cos(lat);
	float fp = fract(lat / (PI * 0.5) * parallels);
	float dp = min(fp, 1.0 - fp) * (PI * 0.5 / parallels) * radius;
	float seam = 1.0 - smoothstep(seam_width * 0.5, seam_width, min(dm, dp));
	float pulse = 0.55 + 0.45 * sin(TIME * 2.0 - lat * 5.0);
	float cell = floor(lon / TAU * meridians) + 17.0 * floor(lat / (PI * 0.5) * parallels);
	float shimmer = 0.7 + 0.3 * sin(TIME * 0.9 + cell * 2.4);
	ALBEDO = shell_color;
	ROUGHNESS = 0.25;
	METALLIC = 0.4;
	EMISSION = glow_color * (seam * seam_energy * pulse + panel_energy * shimmer);
}
