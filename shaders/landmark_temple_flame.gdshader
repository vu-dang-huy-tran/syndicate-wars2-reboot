// landmark_temple_flame.gdshader – Ewige Flamme des Tempels der Neuen Epoche: eine um die Hochachse zur Kamera
// gedrehte Fläche, auf der aufsteigendes Rauschen eine ruhige, goldene Flamme formt. Harte Farbstufen passend zum
// Pixel-Look (hellgoldener Kern, Gold, Bernstein) – bewusst NICHT orange-rot wie fire_flame.gdshader, damit
// niemand die Feuerschalen mit einem Brand verwechselt.
// Verwendet von scripts/world/landmarks/temple.gd: QuadMesh 1 x 1 mit center_offset y = 0.5 (Fuß am Ursprung),
// Breite/Höhe über die Skalierung des Knotens, Instanz-Parameter seed gegen Gleichtakt.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float brightness = 1.1;   // >1 strahlt über den Glow nach
uniform float speed = 1.0;
instance uniform float seed = 0.0;

varying float v_seed;

float temple_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float temple_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(temple_hash(i), temple_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(temple_hash(i + vec2(0.0, 1.0)), temple_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float temple_fbm(vec2 p) {
	return temple_noise(p) * 0.65 + temple_noise(p * 2.3 + 5.1) * 0.35;
}

void vertex() {
	// Nur um die Hochachse zur Kamera drehen: die Flamme steht senkrecht und ragt nicht in Wände hinter ihr
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 forward = cross(right, up);
	mat4 facing = mat4(vec4(right * width, 0.0), vec4(up * height, 0.0), vec4(forward, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_seed = seed;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);  // y: 0 = Fuß, 1 = Spitze
	float t = TIME * speed * 1.3 + v_seed * 11.7;

	// Aufsteigendes Rauschen formt die Zungen, zur Spitze hin schwankt die Flamme stärker
	float n = temple_fbm(vec2(uv.x * 3.0 + v_seed * 5.0, uv.y * 2.2 - t * 1.5));
	float sway = (temple_noise(vec2(t * 0.7, v_seed * 3.0)) - 0.5) * 0.28 * uv.y;
	float half_width = 0.42 * pow(max(0.0, 1.0 - uv.y), 0.75);
	float dist = abs(uv.x - 0.5 - sway);
	float body = half_width - dist + (n - 0.5) * 0.32 * (0.15 + uv.y);
	body = min(body, uv.y * 3.0 + 0.04 - dist * 0.5);  // runder Fuß
	if (body <= 0.0) {
		discard;
	}

	// Hitze: innen und unten am hellsten; harte Stufen
	float heat = clamp(body / 0.26 + (1.0 - uv.y) * 0.25, 0.0, 1.0);
	// Farben nahe an den Goldtönen der Spielpalette – ein fast weißer Kern würde dort zu kühlem Lavendel
	vec3 col = vec3(1.0, 0.5, 0.16);        // Bernstein (Saum)
	if (heat > 0.3) {
		col = vec3(1.0, 0.74, 0.24);        // Gold
	}
	if (heat > 0.7) {
		col = vec3(1.0, 0.92, 0.55);        // helles Gold (Kern)
	}
	float flicker = 0.92 + 0.08 * sin(TIME * 19.0 + v_seed * 7.0);
	ALBEDO = col * brightness * flicker;
	ALPHA = 1.0;
}
