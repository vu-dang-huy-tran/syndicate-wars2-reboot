// black_hole_disk.gdshader – Akkretionsscheibe des Schwarzen Lochs der Graviton Gun (combat/black_holes.gd):
// ein flacher Ring aus glühenden Schlieren, innen weißgelb und schnell, außen violett und langsam – wie bei
// Kepler kreist es innen schneller, und die Scherung zwischen den Radien zieht Flecken zu langen Bögen.
//
// UNDURCHSICHTIG mit Alpha-Schere, und das mit Absicht: So steht die Scheibe im Bild VOR dem Umriss-Post-Process
// und wird dort mitgebeugt (bh_* in outline_dither.gdshader). Ihre Rückseite liegt hinter dem Loch und erscheint
// durch die Beugung als Bogen über und unter dem Schatten. Eine durchsichtige Scheibe fehlte in der Bildkopie.
//
// Mesh: PlaneMesh 2 x 2 in der x/z-Ebene (Radius 1 am Rand), skaliert auf den Außenradius.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 hot : source_color = vec3(1.0, 0.84, 0.62);
uniform vec3 cold : source_color = vec3(0.52, 0.24, 1.0);
uniform float inner = 0.38;          // Innenrand als Anteil des Außenradius
uniform float energy = 2.6;          // Leuchtkraft innen; außen läuft sie auf gut ein Drittel aus
instance uniform float power = 1.0;  // Aufblühen und Kollaps (black_holes.gd)
instance uniform float turn = 1.0;   // Drehsinn (+1 / -1), passend zu den kreisenden Trümmern

varying vec3 local;

void vertex() {
	local = VERTEX;
}

float disk_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float disk_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(disk_hash(i), disk_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(disk_hash(i + vec3(0.0, 1.0, 0.0)), disk_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(disk_hash(i + vec3(0.0, 0.0, 1.0)), disk_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(disk_hash(i + vec3(0.0, 1.0, 1.0)), disk_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void fragment() {
	vec2 p = local.xz;
	float r = length(p);
	float t = clamp((r - inner) / (1.0 - inner), 0.0, 1.0);
	// Kepler: innen schneller. Gerechnet über den Winkel auf einem Kreis im Rauschraum – so ist das Muster
	// rundherum nahtlos (atan springt bei ±PI, cos/sin nicht).
	float ang = atan(p.y, p.x) - turn * TIME * (0.8 + 2.8 * (1.0 - t) * (1.0 - t));
	vec3 q = vec3(cos(ang) * 2.2, sin(ang) * 2.2, r * 9.0);
	float n = disk_noise(q) * 0.65 + disk_noise(q * 2.3 + vec3(4.1, 1.7, 2.9)) * 0.35;
	// Ränder: innen hart (dort stürzt es hinein), außen ausfransend
	float body = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.55, 1.0, t));
	float inside = step(inner, r) * step(r, 1.0);
	ALPHA = n * (0.5 + 0.65 * body) * inside * step(0.02, power);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 col = mix(hot, cold, smoothstep(0.0, 0.8, t));
	ALBEDO = col * energy * mix(1.0, 0.35, t) * (0.7 + 0.6 * n) * power;
}
