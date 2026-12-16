shader_type canvas_item;
render_mode unshaded;

varying vec4 tint;
void vertex() {
	tint = COLOR;
}

// Das Titelbild ist vollständig deckend. Nur die Metallflächen haben einen
// starken Grünkanal. Den Leuchtrand aus dieser Maske bilden, nicht aus
// den violetten Farbstufen des Hintergrunds.
float glyph(vec3 c) {
	return smoothstep(.18, .34, c.g);
}

void fragment() {
	vec2 p = vec2(UV.x, (60.0 + UV.y * 90.0) / 480.0);
	vec3 rgb = texture(TEXTURE, p).rgb;
	float face = glyph(rgb);
	float rim = 0.0;
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * TAU / 8.0;
		vec2 delta = vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE;
		float near_mask = glyph(texture(TEXTURE, p + delta * 1.65).rgb);
		rim = max(rim, near_mask);
		halo += near_mask + glyph(texture(TEXTURE, p + delta * 3.8).rgb);
	}
	float shine = 1.0 - smoothstep(0.0, .095, abs(UV.x - (mod(TIME*.28, 2.4)-.25)));
	vec3 metal = mix(vec3(.48,.38,.72), vec3(.97,.98,1.), smoothstep(.26,.94,rgb.g));
	float glow = max(.58 * rim, .05 * halo) * (1.0 - face);
	float alpha = face + glow;
	vec3 ink = metal * face * (1.0 + shine*.32) + vec3(.64,.26,1.) * glow;
	float crop = smoothstep(.22,.31,UV.y) * (1.0 - smoothstep(.91,.995,UV.y));
	COLOR = vec4(ink / max(alpha, .001), alpha * crop) * tint;
}
