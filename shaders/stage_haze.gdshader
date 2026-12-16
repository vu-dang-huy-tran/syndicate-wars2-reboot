// stage_haze.gdshader – BÜHNENNEBEL um die Holo-Tänzerinnen (scripts/effects/dancer_stage_fx.gd, Nutzer 2026-10-20:
// „auch nebel und discolichter für die tänzerinnen einbauen“).
// Ein geteiltes Netz aus N Vierecken (je eine Schwade, UV 0..1); COLOR trägt die festen Würfe je Schwade:
//   r = Lage zwischen innerem und äußerem Ring, g = Startwinkel, b = Drift-Tempo/-Richtung, a = Größe.
// Der Vertex-Shader lässt jede Schwade langsam um die Tänzerin kreisen und dreht sie zur Kamera (flach gedrückt: Nebel
// liegt). Zur Kamera hin liegen die Schwaden tiefer und kleiner – aus 40° läge eine 0,9 m hohe Schwade vor ihr sonst
// genau vor ihrem Gesicht.
// VORMULTIPLIZIERT (blend_premul_alpha): Der Nebel legt einen hellen Schleier über den Boden (ALPHA, veil) UND leuchtet, wo
// Licht hineinfällt – unter den Lichtflecken und an den Lampen (spots, je Bild von der Anlage gestellt), dazu ein Grundton in
// der Farbe der Tänzerin (haze_color). Rein additiv war er auf der leuchtenden Tanzfläche unsichtbar (Abnahmebild 2026-10-20).
// Weich in Boden und Möbel (Tiefenpuffer), und über jedem Gesicht (faces) bleibt ein Loch.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 spots[5];          // xyz = Lichtfleck/Lampe relativ zur Anlage, w = Reichweite im Nebel (m)
uniform vec4 spot_color[5];     // rgb = Farbe, a = Stärke (0 = aus)
uniform vec4 faces[4];          // Welt: xyz = Gesicht, w = Radius (0 = leer)
uniform vec3 haze_color = vec3(0.45, 0.3, 0.7);
uniform float haze_glow = 0.45; // Helligkeit des Schleiers ohne Licht
uniform float veil = 0.55;      // wie stark der Schleier abdeckt (Anteil der Dichte)
uniform float density = 0.35;   // Deckkraft einer Schwade
uniform float power = 0.0;      // Ein-/Ausblenden
uniform float flash = 0.0;      // Stroboskop 0..1
uniform vec2 ring = vec2(0.3, 2.4);       // innerer/äußerer Ring der Schwadenmitten (m)
uniform vec2 puff_size = vec2(0.6, 1.1);  // halbe Kantenlänge (m)
uniform vec2 height = vec2(0.1, 0.4);     // Höhe der Schwadenmitten (m)
uniform float top = 0.9;        // darüber dünnt der Nebel aus (m über dem Boden der Anlage)
uniform float drift = 0.1;      // Umlauf (rad/s)
uniform float soft_depth = 0.35;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec2 v_uv;
varying vec3 v_local;
varying float v_seed;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	vec4 p = COLOR;
	float ang = p.g * TAU + TIME * drift * (p.b * 2.0 - 1.0);
	float rr = mix(ring.x, ring.y, p.r) * (1.0 + 0.1 * sin(TIME * 0.27 + p.g * 19.0));
	vec3 c = vec3(sin(ang) * rr, mix(height.x, height.y, fract(p.r * 7.31 + p.g * 3.17)), cos(ang) * rr);
	vec3 eye = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec2 to_eye = normalize(eye.xz + vec2(0.0001));
	float front = smoothstep(0.1, 0.8, dot(normalize(c.xz + vec2(0.0001, 0.0)), to_eye) * smoothstep(0.2, 0.9, rr));
	c.y = mix(c.y, min(c.y, height.x), front);
	float s = mix(puff_size.x, puff_size.y, p.a) * (0.88 + 0.12 * sin(TIME * 0.41 + p.g * 13.0)) * mix(1.0, 0.7, front);
	vec2 corner = UV * 2.0 - 1.0;
	VERTEX = c + (INV_VIEW_MATRIX[0].xyz * corner.x + INV_VIEW_MATRIX[1].xyz * corner.y * 0.6) * s;
	v_uv = corner;
	v_local = VERTEX;
	v_seed = p.g * 31.0 + p.r * 7.0;
	if (power <= 0.0005) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float r2 = dot(v_uv, v_uv);
	if (r2 >= 1.0) {
		discard;
	}
	float body = 1.0 - r2;
	body *= body;
	vec2 q = v_uv * 1.5 + vec2(v_seed, v_seed * 0.7);
	float n = vnoise(q + vec2(TIME * 0.07, -TIME * 0.05)) * 0.62 + vnoise(q * 2.3 - vec2(TIME * 0.11, TIME * 0.03)) * 0.38;
	float dens = body * smoothstep(0.22, 0.78, n);
	dens *= 1.0 - smoothstep(top * 0.45, top, v_local.y);
	vec3 light = haze_color * haze_glow;
	for (int k = 0; k < 5; k++) {
		if (spot_color[k].a <= 0.0) {
			continue;
		}
		vec3 d = v_local - spots[k].xyz;
		d.y *= 1.5;   // im Nebel reicht Licht seitlich weiter als nach oben
		float rad = max(spots[k].w, 0.05);
		light += spot_color[k].rgb * spot_color[k].a * exp(-dot(d, d) / (rad * rad));
	}
	light += vec3(0.85, 0.8, 1.0) * flash * 0.22;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	sv.xyz /= sv.w;
	float soft = clamp((VERTEX.z - sv.z) / soft_depth, 0.0, 1.0);
	float clear = 1.0;
	for (int f = 0; f < 4; f++) {
		if (faces[f].w <= 0.0) {
			continue;
		}
		vec3 fv = (VIEW_MATRIX * vec4(faces[f].xyz, 1.0)).xyz;
		if (VERTEX.z > fv.z - 0.1) {
			vec2 d = VERTEX.xy / -VERTEX.z - fv.xy / -fv.z;
			float r = faces[f].w / -fv.z;
			clear = min(clear, smoothstep(r * 0.8, r * 1.7, length(d)));
		}
	}
	float a = dens * density * power * soft * clear;
	ALBEDO = light * a;
	ALPHA = clamp(a * veil, 0.0, 1.0);
}
