// scope_trace.gdshader – ZIELFERNROHR (2026-11-25): Kugelspur VON HINTEN (Vertrag S/zielfernrohr/VERTRAG.md §4.5).
// Durch das eigene Fernrohr sieht man die Leuchtspur genau von hinten – das 3D-Band (Fx.tracer, bullet_wake) entartete dort zu
// einem Klecks und wird für den eigenen Visier-Schützen gar nicht gebaut. Stattdessen: entlang der Schussbahn zur Kamera gedrehte
// Scheiben, die die Luft radial verbiegen, wenn die Kugel sie passiert – von hinten ein schimmernder Tunnel, der im Ziel
// zusammenläuft. Dazu der Kern: ein blauweißer Kugelpunkt mit kurzem Schweif, additiv.
// EIN MultiMesh, EIN Material (scope_trace.gd). Je Instanz in INSTANCE_CUSTOM:
//   x = Art (0 Scheibe, 1 Kern, 2 Schweif)
//   Scheibe: y = Alter 0..1 (über 0,5 s), z = Radius (m), w = radialer Bildversatz (Bildschirmanteil, 0,018 -> 0)
//   Kern:    y = Stärke (2,2 -> 0), z = Radius (m, vom Skript auf Bildpunkte gedeckelt)
//   Schweif: y = Stärke, z = halbe Breite (m); MODEL_MATRIX[0] = halbe Länge längs der Bahn
// MISCHUNG blend_premul_alpha: Scheiben decken (ALBEDO schon mit ALPHA multipliziert), Kern und Schweif addieren (ALPHA 0).
// DECKKRAFT nur am Kamm, render_priority wie shock_lens/heat_haze (vor den Partikeln, screen_tex entsteht VOR dem Transparent-Pass).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float chroma = 0.15;                        // Farbaufspaltung am Kamm
uniform vec3 core_color = vec3(0.72, 0.86, 1.0);    // blauweiß

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 world;
	if (INSTANCE_CUSTOM.x < 1.5) {
		// Scheibe und Kern: zur Kamera gedreht, Radius aus INSTANCE_CUSTOM.z (QuadMesh 1x1 -> VERTEX.xy in ±0,5)
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		world = center + (right * VERTEX.x + up * VERTEX.y) * 2.0 * INSTANCE_CUSTOM.z;
	} else {
		// Schweif: Band längs der Bahn, quer zur Blickrichtung
		vec3 axis = MODEL_MATRIX[0].xyz;
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 side = cross(axis, center - cam);
		float sl = length(side);
		side = sl > 1e-6 ? side / sl : INV_VIEW_MATRIX[1].xyz;
		world = center + axis * VERTEX.x * 2.0 + side * VERTEX.y * 2.0 * INSTANCE_CUSTOM.z;
	}
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world, 1.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;   // y nach unten wie der Bildschirm
	float rr = length(q);
	float kind = v_custom.x;
	if (kind < 0.5) {
		// Scheibe: Kamm nahe am Rand, ein schwächerer innen; der Kamm wandert mit dem Alter leicht nach außen
		float age = clamp(v_custom.y, 0.0, 1.0);
		float push = v_custom.w;
		float rc = mix(0.70, 0.86, age);
		float crest = exp(-pow((rr - rc) / 0.12, 2.0));
		float inner = exp(-pow((rr - rc * 0.55) / 0.2, 2.0)) * 0.35;
		float env = (crest + inner) * (1.0 - smoothstep(0.97, 1.0, rr));
		vec2 dir = rr > 1e-4 ? q / rr : vec2(0.0);
		vec2 off = dir * push * env;
		vec3 col;
		col.r = texture(screen_tex, SCREEN_UV + off * (1.0 + chroma)).r;
		col.g = texture(screen_tex, SCREEN_UV + off).g;
		col.b = texture(screen_tex, SCREEN_UV + off * (1.0 - chroma)).b;
		float a = clamp(env * 1.6, 0.0, 1.0) * clamp(push / 0.002, 0.0, 1.0);
		ALBEDO = col * a;
		ALPHA = a;
	} else if (kind < 1.5) {
		// Kern: Kugelpunkt, weich, additiv
		float g = exp(-rr * rr * 5.0) * (1.0 - smoothstep(0.9, 1.0, rr));
		ALBEDO = core_color * v_custom.y * g;
		ALPHA = 0.0;
	} else {
		// Schweif: zur Spitze (UV.x = 1) heller, quer weich
		float g = exp(-q.y * q.y * 4.0) * UV.x * UV.x * (1.0 - smoothstep(0.92, 1.0, UV.x));
		ALBEDO = core_color * v_custom.y * g * 0.7;
		ALPHA = 0.0;
	}
}
