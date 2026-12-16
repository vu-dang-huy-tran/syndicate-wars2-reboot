// menu_beam.gdshader – Weiches Licht des Projektors im Menübüro (scripts/ui/holo/office_backdrop.gd) und die
// Lichtsäule beim Missionsstart (launch_sequence.gd). Additiv, unbeleuchtet. Für einen Kegel oder eine Säule
// (CylinderMesh, Höhe = height): Mitte hell, Ränder weich (je flacher die Fläche zum Blick steht, desto
// schwächer – so hat ein Lichtkegel keine harte Kante), oben ausgeblendet, leichte Längsstreifen und Flackern.
// rise 0..1: wie weit die Säule von unten schon steht. solid > 0: kleine Scheibe (Linse) ohne Kantenweiche.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(0.62, 0.5, 1.0, 1.0);
uniform float energy = 1.0;
uniform float alpha = 0.08;
uniform float height = 1.0;
uniform float rise = 1.0;
uniform float flicker = 0.06;
uniform float soft = 1.6;
uniform float top_fade = 0.35;     // ab diesem Anteil der Höhe blendet es nach oben aus
uniform float solid = 0.0;
uniform float phase = 0.0;

varying float h01;
varying vec3 local;

void vertex() {
	h01 = clamp(VERTEX.y / max(height, 0.0001) + 0.5, 0.0, 1.0);
	local = VERTEX;
}

void fragment() {
	float t = TIME + phase;
	float flick = 1.0 - flicker + flicker * sin(t * 23.0) * sin(t * 7.3 + 0.5);
	if (solid > 0.0) {
		ALBEDO = color.rgb * energy * flick;
		ALPHA = clamp(alpha, 0.0, 1.0);
	} else {
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float body = pow(facing, soft);
		float fade_top = 1.0 - smoothstep(top_fade, 1.0, h01);
		float base = smoothstep(0.0, 0.05, h01);
		float risen = 1.0 - smoothstep(rise - 0.1, rise, h01);
		float streaks = 0.82 + 0.18 * sin(atan(local.x, local.z) * 14.0 + t * 1.3);
		ALBEDO = color.rgb * energy * flick * streaks;
		ALPHA = clamp(alpha * body * fade_top * base * risen, 0.0, 1.0);
	}
}
