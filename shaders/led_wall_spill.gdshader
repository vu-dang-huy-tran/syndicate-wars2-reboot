// led_wall_spill.gdshader – LICHTZUNGE unter einer Riesen-LED-Wand (advertising_builder._mega_spill,
// Config.mega_glow_on): ein Quad 3 cm vor der eigenen Fassade, von der Bildunterkante abwärts. Die Wand strahlt
// ihr Haus an – und kündigt sich an, wenn sie selbst über der Bildkante hängt.
// KEIN Licht: additive Fläche. Was vor der Fassade hängt (Balkone, Klimakästen, Rohre, Bänder), verdeckt sie über den
// Tiefentest und steht als dunkle Silhouette im Schein. depth_draw_never: Durchsichtiges, das in die Tiefe schreibt,
// bekommt vom Umriss-Post-Process (outline_dither) eine Kontur (dieselbe Falle wie break_wisp, Grasbüschel).
// HELLIGKEIT: additiv, linear vor Belichtung. strength bleibt weit unter 1: Auf einer beleuchteten Scheibe (bis 2,2)
// liegt die Summe sonst über der Glow-Schwelle 1,6 und kippt nach AgX und Palette ins Pfirsichfarbene.
// VERLAUF IN METERN (spill je Tafel): Jede Zunge sieht an der Wand gleich aus, egal wie lang das Quad ist. Die
// Reichweite hängt an der Länge (advertising_builder: Länge / Config.MEGA_GLOW_REACH_DIV) – lange Zungen hoher Wände
// tragen so mehr als nur den Schweif ins Bild.
// FARBE: tint je Tafel (Farbe der Leuchtleisten). white_cut nimmt den neutralen Anteil zurück – ICE (0,7/0,9/1,0) und
// GOLD wären sonst fast weiß; danach ist der stärkste Kanal 1, strength also die echte Obergrenze.
// Der Dateiname steht in GLOW_HIDE (destruction.gd, power_grid.gd): Einsturz und Stromausfall verstecken die Zunge.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float strength = 0.3;        // hellste Stelle direkt unter der Wand
uniform float end_fade = 1.5;        // m: Auslauf vor der Unterkante des Quads (kein Strich am Ende)
uniform float side_soft = 1.6;       // m: weiche Seitenkante oben (13.11. von 0,7: die Kante stand als harter Rand) …
uniform float side_spread = 0.3;     // … und je Meter nach unten so viel weicher (von 0,12: die Zunge läuft schmal aus)
uniform float streaks = 0.3;         // 0 = glatt, 1 = kräftige senkrechte Bahnen (bricht die Palettenstufen)
uniform float white_cut = 0.5;       // Anteil des neutralen Lichts, der abgezogen wird
uniform float norm_floor = 0.4;      // dunkler als so wird nicht mehr auf 1 hochgezogen (schwarze Bildkante bleibt dunkel)
// AUSBAUSTUFE (Config.MEGA_GLOW_IMAGE, Vorgabe AUS): unterste Bildzeile des Plakats als Farbe. image_mix 0 = nur tint.
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform float image_mix = 0.0;
uniform float image_aspect = 0.6667; // Breite / Höhe des BILDES (wie ad_poster.poster_aspect)
uniform float crop_bias = 0.35;      // wie ad_poster.crop_bias
uniform float image_lod = 6.0;       // 1024 x 1536 -> 16 x 24 Texel: eine weiche Farbreihe, kein Motiv

// Je Tafel (set_instance_shader_parameter): EIN Material für alle Wände der Stadt.
instance uniform vec3 tint : source_color = vec3(0.0, 0.85, 1.0);
instance uniform vec4 spill = vec4(6.0, 6.0, 2.7, 1.0);   // Breite, Höhe des Quads (m), Reichweite bis 1/e (m), Stärke 0..1 (Viertel)
instance uniform float seed = 0.0;                         // Lage der Bahnen
instance uniform float screen_aspect = 0.6667;             // Breite / Höhe der BILDFLÄCHE (nur mit image)

float sp_hash(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float sp_noise(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(sp_hash(i), sp_hash(i + 1.0), u);
}

void fragment() {
	float x = (UV.x - 0.5) * spill.x;           // m, 0 = Mitte der Wand
	float d = UV.y * spill.y;                   // m unter der Bildunterkante (QuadMesh: UV.y läuft nach unten)
	// Versucht und verworfen (13.11.): ein hellerer Saum direkt unter der Wand (+60 % auf 0,6 m) – die Palette hat über
	// diesem Magenta keine weitere Stufe, im Bild änderte sich nichts.
	float fall = exp(-d / max(spill.z, 0.01)) * (1.0 - smoothstep(spill.y - end_fade, spill.y, d));
	float side = smoothstep(0.0, side_soft + d * side_spread, 0.5 * spill.x - abs(x));
	// Senkrechte Bahnen: weiches Rauschen entlang der Wand, in Metern, ohne TIME (nichts flimmert)
	float lanes = 0.6 * sp_noise(x * 1.1 + seed) + 0.4 * sp_noise(x * 2.7 - seed * 1.7);
	float lane = mix(1.0, 0.45 + 1.1 * lanes, streaks * smoothstep(0.3, 2.0, d));
	vec3 src = tint;
	if (image_mix > 0.001) {
		// derselbe Ausschnitt wie ad_poster.gdshader ("cover"), davon die Zeile kurz über der Unterkante
		vec2 fit = vec2(1.0);
		if (screen_aspect > image_aspect) {
			fit.y = image_aspect / screen_aspect;
		} else {
			fit.x = screen_aspect / image_aspect;
		}
		float shift = (1.0 - fit.y) * 0.5 * clamp(crop_bias, 0.0, 1.0);
		float u = clamp(0.5 + x / max(spill.x - 0.6, 0.5), 0.06, 0.94);        // das Quad ist 0,6 m breiter als das Bild
		vec2 p = (vec2(u, 0.88) - 0.5) * fit + 0.5 - vec2(0.0, shift);
		vec3 img = textureLod(image, clamp(p, vec2(0.0), vec2(1.0)), image_lod).rgb;
		img = pow(max(img, vec3(0.0)), vec3(0.75));                            // LED-Kurve grob (mid_lift)
		float luma = dot(img, vec3(0.2126, 0.7152, 0.0722));
		img = clamp(mix(vec3(luma), img, 1.8), vec3(0.0), vec3(1.0));          // Farbe vor Helligkeit (wie led_wall_projector)
		src = mix(tint, img, image_mix);
	}
	vec3 col = max(src - white_cut * min(src.r, min(src.g, src.b)), vec3(0.0));
	col /= max(max(col.r, max(col.g, col.b)), norm_floor);
	ALBEDO = col;
	// MAL, nicht gleich: ALPHA startet bei 1 − GeometryInstance3D.transparency (Schnittansicht, Sichtblocker, Röntgen)
	ALPHA *= clamp(strength * spill.w * fall * side * lane, 0.0, 1.0);
}
