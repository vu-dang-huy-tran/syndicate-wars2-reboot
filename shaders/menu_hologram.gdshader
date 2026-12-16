// menu_hologram.gdshader – Die Lagekarte als 3D-Hologramm über dem Projektor beim Missionsstart
// (scripts/ui/holo/launch_hologram.gd, launch_sequence.gd). Additiv und unbeleuchtet: Licht, das vom Projektor kommt,
// wirft keinen Schatten und verdeckt nichts. Die Geometrie liegt in Plattenmaßen (Radius 1), y = Höhe über der Platte.
//   grow    0..1 – die Häuser wachsen aus der Platte, die Mitte zuerst (Vertex-Shader staucht y);
//   reveal  Radius der sichtbaren Scheibe – die Karte breitet sich von der Mitte aus, mit hellem Saum an der Kante;
//   pulse   > 0: Helligkeit pulsiert (Zielmarker);
// dazu Abtastzeilen in Bildpunkten, ein schräger Lichtstreif, der über die Karte wandert, und leichtes Flackern.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.3, 0.95, 1.0, 1.0);
uniform float energy = 1.6;
uniform float alpha = 1.0;
uniform float grow = 1.0;
uniform float reveal = 1.6;
uniform float pulse = 0.0;
uniform float pulse_rate = 1.6;   // Pulse je Sekunde
uniform float scan = 1.0;         // Stärke der Abtastzeilen

varying vec3 local;

void vertex() {
	// Mitte zuerst: bei grow 0,55 steht die Mitte schon, der Rand beginnt erst
	float r = length(VERTEX.xz);
	float g = clamp(grow * 1.8 - r * 0.8, 0.0, 1.0);
	g = g * g * (3.0 - 2.0 * g);
	VERTEX.y *= g;
	local = VERTEX;
}

void fragment() {
	float r = length(local.xz);
	float edge = 1.0 - smoothstep(reveal - 0.06, reveal, r);
	float rim = smoothstep(reveal - 0.09, reveal - 0.01, r) * edge;
	float lines = 1.0 - scan * 0.22 * (0.5 + 0.5 * sin(FRAGCOORD.y * 1.7 + TIME * 6.0));
	float sweep_pos = fract(TIME * 0.28) * 2.8 - 1.4;
	float sweep_d = local.x * 0.8 + local.z * 0.6 - sweep_pos;
	float sweep = exp(-sweep_d * sweep_d * 40.0);
	float flick = 0.94 + 0.06 * sin(TIME * 37.0) * sin(TIME * 13.0 + 1.3);
	float beat = 1.0;
	if (pulse > 0.0) {
		beat = mix(1.0, 0.4 + 0.6 * (0.5 + 0.5 * sin(TIME * pulse_rate * 6.2831853)), clamp(pulse, 0.0, 1.0));
	}
	vec3 col = COLOR.rgb * tint.rgb;
	col = mix(col, vec3(1.0), clamp(rim * 0.6 + sweep * 0.25, 0.0, 1.0));
	ALBEDO = col * energy * lines * flick * beat * (1.0 + sweep * 0.8 + rim * 2.0);
	ALPHA = clamp(COLOR.a * alpha * edge, 0.0, 1.0);
}
