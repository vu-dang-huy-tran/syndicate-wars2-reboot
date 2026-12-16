// wanted_screen.gdshader – Fahndungsbild auf Werbe-Bildschirmen und Himmels-Werbungen (wanted_posters.gd).
// Das Plakat (3:2, aus einem SubViewport) wird unverzerrt eingepasst, der Rand zeigt rot-schwarze
// Warnstreifen. Dazu Bildschirm-Zeilen, Flackern und ab und zu ein Bildfehler.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D poster : source_color, filter_nearest, repeat_disable;
uniform float brightness = 1.1;
uniform float alarm = 0.0;                    // 1 = HÖCHSTE FAHNDUNG: schneller, röter blinkend
instance uniform float screen_aspect = 1.5;   // Breite / Höhe der Fläche

const float POSTER_ASPECT = 1.5;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Die Himmels-Werbung über den Kreuzungen ist beidseitig: von hinten sonst spiegelverkehrt ("TNEGA")
	if (!FRONT_FACING) {
		uv.x = 1.0 - uv.x;
	}
	// Bildfehler: einzelne Zeilen kurz seitlich versetzt
	float glitch_time = floor(TIME * 6.0);
	float band = step(0.93, hash(glitch_time + floor(uv.y * 18.0)));
	uv.x += band * (hash(glitch_time * 1.7) - 0.5) * 0.08;

	vec2 fit = vec2(1.0);
	if (screen_aspect > POSTER_ASPECT) {
		fit.x = screen_aspect / POSTER_ASPECT;
	} else {
		fit.y = POSTER_ASPECT / screen_aspect;
	}
	vec2 p = (uv - 0.5) * fit + 0.5;
	vec3 col;
	if (p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) {
		float stripe = step(0.5, fract((uv.x * screen_aspect + uv.y) * 3.0 - TIME * (0.4 + alarm * 0.8)));
		col = mix(vec3(0.04, 0.0, 0.01), vec3(0.75, 0.04, 0.05), stripe);
	} else {
		col = texture(poster, p).rgb;
	}
	float scan = 0.82 + 0.18 * sin(uv.y * 180.0 - TIME * 10.0);
	float flicker = 0.93 + 0.07 * sin(TIME * 41.0) * sin(TIME * 17.0);
	float blink = mix(1.0, 0.75 + 0.25 * step(0.5, fract(TIME * 2.5)), alarm);
	ALBEDO = col * scan * flicker * blink * brightness;
}
