// air_shadow.gdshader – Luftschatten unter einem Wagen in der Salto-Wende (contact_shadows.gd, ein MultiMesh, nur
// solange jemand wendet). Abgerundetes Rechteck (Superellipse POWER) in der Größe des projizierten Grundrisses:
//   Instanzfarbe (COLOR.a)  = Deckkraft – nahe am Boden dunkel, mit der Höhe heller,
//   INSTANCE_CUSTOM.x       = Weichheit 0..1 – Anteil des Randes, über den er ausläuft (Halbschatten wächst mit der Höhe).
// Mit einer festen Textur ging nur „alles größer“ oder „alles kleiner“; die Prüfung wollte den Schatten nah am Boden
// dunkel und scharf, oben heller und weicher („pitch-black and crisp at 6.5 m, nothing at 0.7 m – runs backwards“).
// Ohne Nebel wie vorher der Luftfleck: 70–90 % der Pixelhelligkeit sind dort Dunst, ein genebelter Fleck dunkelte nur
// die Fahrbahn darunter ab.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 shadow_color : source_color = vec3(0.015, 0.012, 0.03);
uniform float power = 4.0;

varying float v_soft;

void vertex() {
	v_soft = clamp(INSTANCE_CUSTOM.x, 0.02, 0.98);
}

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float d = pow(pow(q.x, power) + pow(q.y, power), 1.0 / power);
	ALBEDO = shadow_color;
	ALPHA = COLOR.a * (1.0 - smoothstep(1.0 - v_soft, 1.0, d));
}
