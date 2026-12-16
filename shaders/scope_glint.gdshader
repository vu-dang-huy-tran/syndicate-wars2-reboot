// scope_glint.gdshader – ZIELFERNROHR (2026-11-25): Linsenglanz eines Zielfernrohrs, das auf den Betrachter zeigt (Vertrag §4.7).
// Ein Agent mit Meta sw2_scope (ein Spieler schaut durch sein Fernrohr) blitzt für die anderen an seinem Kopf auf – das Gegenspiel
// zum Fernrohr, für alle Spieler gleich (EIN Regelwerk). scope_glint.gd führt EIN MultiMesh (16 Plätze), INSTANCE_CUSTOM.x = Stärke.
// FESTE BILDGRÖSSE (wie ein Lichtreflex auf dem Film, nicht wie ein Gegenstand): Kern 26 px, Strahl waagerecht 90 px, senkrecht
// 40 px (bei 1080 Zeilen, skaliert mit der Bildhöhe). Alle Ecken liegen auf der Tiefe der Mitte -> tiefengeprüft wie ein Punkt
// (nie durch Wände). Farbe 1,0/0,95/0,85 × 3 – darf über die Glow-Schwelle, ist winzig. Unschattiert, additiv, ohne Nebel.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 glint_color = vec3(1.0, 0.95, 0.85);
uniform float glint_gain = 3.0;
uniform float core_px = 26.0;      // Durchmesser des Kerns
uniform float ray_h_px = 90.0;     // waagerechter Strahl (halbe Länge)
uniform float ray_v_px = 40.0;     // senkrechter Strahl (halbe Länge)

varying float v_strength;

void vertex() {
	v_strength = INSTANCE_CUSTOM.x;
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0));
	float s = VIEWPORT_SIZE.y / 1080.0;
	vec2 half_px = vec2(ray_h_px, ray_v_px) * s;
	clip.xy += VERTEX.xy * 2.0 * half_px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	// Lage im Quad in 1080er-Bildpunkten (Mitte 0)
	vec2 p = (UV * 2.0 - 1.0) * vec2(ray_h_px, ray_v_px);
	float cr = core_px * 0.5;
	float core = exp(-dot(p, p) / (cr * cr) * 2.2);
	float hray = exp(-p.y * p.y / 4.0) * pow(1.0 - min(abs(p.x) / ray_h_px, 1.0), 2.2);
	float vray = exp(-p.x * p.x / 2.6) * pow(1.0 - min(abs(p.y) / ray_v_px, 1.0), 2.2);
	float star = core + 0.55 * hray + 0.40 * vray;
	ALBEDO = glint_color * glint_gain * star * v_strength;
	ALPHA = 1.0;
}
