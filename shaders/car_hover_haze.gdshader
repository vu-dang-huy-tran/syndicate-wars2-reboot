// car_hover_haze.gdshader – Flimmern des Luftkissens: ein flacher Ring am Boden um jedes schwebende Auto, der das
// Bild darunter leicht verzerrt (Technik von heat_haze.gdshader, aber KEIN Billboard – die Fläche liegt flach unter
// dem Wagen). Keine eigene Farbe, also kein heller Fleck: Er zeigt nur, dass unter dem Wagen Luft arbeitet.
//
// Alle Ringe stecken in EINEM MultiMesh (contact_shadows.gd). Je Instanz kommt über INSTANCE_CUSTOM:
//   r = Stärke 0..1 (Schwebehöhe x Tempo; geparkte Wagen bekommen keinen Ring), g = Phase des Wagens
// Zur Deckkraft gilt dasselbe wie beim Hitzeflimmern: Die Bildschirmkopie entsteht VOR dem Transparent-Pass, darum
// zeichnet das Material mit HeatHaze.RENDER_PRIORITY vor den Partikeln und deckt nur im Ring, nicht in der Mitte
// (dort liegt der Kontaktschatten) und nicht am Rand.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength = 0.0035;  // Versatz in Bildschirmanteilen – viel schwächer als über Feuern
uniform float speed = 2.4;        // wie schnell das Flimmern durch den Ring zieht
uniform float scale = 6.0;        // Rauschfrequenz über die Fläche

varying float v_power;
varying float v_phase;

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
	v_power = INSTANCE_CUSTOM.r;
	v_phase = INSTANCE_CUSTOM.g;
}

void fragment() {
	// Ring statt Scheibe: innen frei (unter dem Blech sieht man ohnehin nichts), außen weich auslaufend
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float ring = smoothstep(0.30, 0.62, r) * (1.0 - smoothstep(0.70, 1.0, r));
	float mask = ring * v_power;
	// Eigene Phase je Wagen: sonst flimmerten alle Ringe der Stadt im Gleichtakt
	vec2 p = UV * scale + vec2(v_phase, TIME * speed);
	vec2 wobble = vec2(haze_noise(p) - 0.5, haze_noise(p + vec2(5.2, 1.3)) - 0.5);
	ALBEDO = texture(screen_tex, SCREEN_UV + wobble * strength * mask).rgb;
	ALPHA = mask;
}
