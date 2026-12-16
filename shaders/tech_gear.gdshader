shader_type spatial;
// tech_gear.gdshader – Ausrüstung der Cyberpunk-Techniker (scripts/characters/tech_gear.gd, Nutzer 2026-10-13: „Der Techniker
// muss ein Cyberpunk-Techniker sein.“).
// WARUM ein eigener Shader: Ein Techniker trägt Panzerplatten, Gurte, Akku, Antenne und kleine Leuchtakzente. Mit je einem Figurenmaterial
// (materials.character / emissive) wäre jedes davon ein eigenes Mesh = ein eigener Draw Call. Hier steckt ALLES, was an einem
// Drehpunkt hängt, in EINEM Mesh mit EINEM Material; Farbe, Leuchten und Glanz stehen je Eckpunkt:
//   COLOR.rgb  Farbe (sRGB wie albedo_color)
//   COLOR.a    1 = Stoff/Panzer, 0,5..1 = Leuchtteil (Stärke (1 - a) · 2 · glow_max), unter 0,49 = blinkende Diode ((0,5 - a) · 2)
//   UV         (Rauheit, Metall)
// Stoff und Panzer sehen aus wie materials.character() (aufgehellt, Eigenleuchten, Randlicht), Leuchtteile wie materials.emissive()
// (schwarze Albedo, Emission = Farbe · Stärke).
// Seit „Techniker weniger prominent und ohne Koffer gestalten.“ (Nutzer 2026-10-13) leuchten nur noch Visierband, eine ruhige
// Rucksack-Diode und eine dünne Schulterkante, alle unter der Glow-Schwelle; der Blinkzweig bleibt stehen, wird aber von keinem
// Teil mehr benutzt (blinkendes Licht zieht den Blick – genau das sollte weg).

uniform float lighten = 0.12;   // Config.CHARACTER_LIGHTEN
uniform float self_glow = 0.5;  // Config.CHARACTER_GLOW
uniform float glow_max = 4.0;   // TechGear.GLOW_MAX
uniform float rim_amount = 0.7;
uniform float rim_tint_amount = 0.4;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	float a = COLOR.a;
	bool blinking = a < 0.49;
	float glow = blinking ? (0.5 - a) * 2.0 : (1.0 - a) * 2.0;
	if (glow > 0.02) {
		// Diode: kurzer Doppelblitz statt Rechteck – liest sich als Statuslicht, nicht als Wackelkontakt
		float beat = 1.0;
		if (blinking) {
			float t = fract(TIME * 0.55);
			beat = 0.18 + 0.82 * max(step(t, 0.07), step(0.16, t) * step(t, 0.23));
		}
		ALBEDO = vec3(0.0);
		ROUGHNESS = 0.5;
		EMISSION = to_linear(COLOR.rgb) * glow * glow_max * beat;
	} else {
		vec3 base = to_linear(mix(COLOR.rgb, vec3(1.0), lighten));
		ALBEDO = base;
		ROUGHNESS = UV.x;
		METALLIC = UV.y;
		EMISSION = base * self_glow;
		RIM = rim_amount;
		RIM_TINT = rim_tint_amount;
	}
}
