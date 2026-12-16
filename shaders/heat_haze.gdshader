// heat_haze.gdshader – Hitzeflimmern über Dampfgullis und Feuern: eine zur Kamera gedrehte Fläche, die das
// Bild dahinter mit wanderndem Rauschen verzerrt. Kein Licht, keine Partikel, ein Quad.
//
// Zur Deckkraft: Die Bildschirmkopie (screen_tex) entsteht VOR dem Transparent-Pass. Wo die Fläche voll
// deckt, verschwindet also alles Durchsichtige, das vorher gezeichnet wurde (Dampfballen, Regen). Deshalb
// wird die Fläche mit render_priority VOR den Partikeln gezeichnet (heat_haze.gd) und deckt nur dort,
// wo sie wirklich verzerrt – am Rand läuft sie auf null aus.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength = 0.014;   // Versatz in Bildschirmanteilen
uniform float speed = 1.6;        // wie schnell das Flimmern nach oben zieht
uniform float scale = 3.5;        // Rauschfrequenz über die Fläche

float haze_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float haze_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(haze_hash(i), haze_hash(i + vec2(1.0, 0.0)), f.x),
			   mix(haze_hash(i + vec2(0.0, 1.0)), haze_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// Billboard: immer zur Kamera, Größe aus der Modellmatrix
	mat4 look = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 size = mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * look * size;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	// Weiche Maske: unten voll, nach oben und zu den Seiten auslaufend (UV.y = 0 ist oben)
	float mask = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x) * smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.85, UV.y);
	vec2 p = UV * scale + vec2(0.0, TIME * speed);
	vec2 wobble = vec2(haze_noise(p) - 0.5, haze_noise(p + vec2(5.2, 1.3)) - 0.5);
	vec2 offset = wobble * strength * mask;
	ALBEDO = texture(screen_tex, SCREEN_UV + offset).rgb;
	ALPHA = mask;
}
