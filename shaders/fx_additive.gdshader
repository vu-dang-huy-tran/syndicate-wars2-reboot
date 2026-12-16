// fx_additive.gdshader – Leuchtende Kampfeffekte (Leuchtspuren, Strahlen, Blitze, Ringe, Punkte).
// Additiv und HDR, damit sie im Glow strahlen. Die Geometrie baut fx.gd; die Vertex-Farbe beschreibt:
//   COLOR.rgb = Farbe * Helligkeit, COLOR.a = Form (0 = Strahl mit weichem Rand und hellem Kern,
//   1 = runder Punkt, 2 = volle Fläche). UV.x läuft quer über einen Strahl.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float fade = 1.0;
uniform vec3 tint = vec3(1.0);  // Farbe/Helligkeit für geteilte Meshes (z. B. Ringe)
uniform float flicker = 0.0;   // 0 = ruhig, 1 = stark flackernd (Blitze, Plasma)

void fragment() {
	float across = clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float radial = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	float beam = pow(across, 1.6) + pow(across, 14.0) * 1.8;
	float dot_shape = radial * radial + pow(radial, 8.0) * 2.0;
	float shape = COLOR.a < 0.5 ? beam : (COLOR.a < 1.5 ? dot_shape : 1.0);
	float wobble = 1.0 - flicker * 0.5 * (0.5 + 0.5 * sin(TIME * 90.0 + UV.y * 23.0));
	ALBEDO = COLOR.rgb * tint * shape * fade * wobble;
}
