// gas_puff.gdshader – Ein Rauchballen einer Gaswolke (Knockout-/Psychogas). Viele davon bilden die Wolke
// (fx.gd: gas_cloud). Die Kugel wabert per Rauschen, ist oben hell und unten dunkel (plastisch aus der
// Vogelperspektive), leuchtet am Rand in der Gasfarbe, ist zur Mitte hin halbdurchsichtig und löst sich
// am Ende fleckig auf. Psychogas wechselt zusätzlich schillernd die Farben.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 gas_color : source_color = vec3(0.4, 1.0, 0.5);
uniform vec3 shade_color : source_color = vec3(0.03, 0.12, 0.08);
uniform float opacity = 0.0;       // Ein-/Ausblenden (Tween)
uniform float dissolve = 0.0;      // 0 = ganz, 1 = aufgelöst (Tween)
uniform float glow = 1.3;
uniform float seed = 0.0;
uniform float psychedelic = 0.0;   // 1 = schillernde Farbwechsel
// 0 = Gasballen: dichter, leuchtender Rand und durchscheinende Mitte (Knockout-/Psychogas).
// 1 = Staub: dichte Mitte, weich auslaufender Rand, keine Leuchtkante. Für Gebäudeeinstürze - mit der
// Gas-Kennlinie sieht jeder Ballen aus wie eine Seifenblase mit hartem Umriss statt wie Staub.
uniform float soft = 0.0;
// STREUUNG AUS DEN INSTANZDATEN. 0 = wie bisher, jeder Ballen ein eigenes Material mit eigenen Uniforms
// (Gaswolken, wenige Ballen). 1 = alle Ballen einer Wolke teilen sich EIN Material, und Wurf, Deckkraft und
// Auflösung kommen je Instanz aus INSTANCE_CUSTOM (Gebäudestaub, bis zu 260 Ballen in einem MultiMesh –
// siehe scripts/effects/dust_cloud.gd). Der Zweig hängt an einem Uniform, kostet also nichts.
uniform float from_instance = 0.0;

varying vec3 local_pos;
varying vec3 world_normal;
// x = Wurf, y = Deckkraft, z = Auflösung. INSTANCE_CUSTOM gibt es nur im Vertex-Schritt, deshalb die Brücke.
varying vec3 v_puff;

float puff_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float puff_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(puff_hash(i + vec3(0, 0, 0)), puff_hash(i + vec3(1, 0, 0)), f.x),
				   mix(puff_hash(i + vec3(0, 1, 0)), puff_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(puff_hash(i + vec3(0, 0, 1)), puff_hash(i + vec3(1, 0, 1)), f.x),
				   mix(puff_hash(i + vec3(0, 1, 1)), puff_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float puff_fbm(vec3 p) {
	return puff_noise(p) * 0.55 + puff_noise(p * 2.1 + 7.3) * 0.3 + puff_noise(p * 4.3 + 1.7) * 0.15;
}

vec3 hue_rotate(vec3 c, float angle) {
	const vec3 k = vec3(0.57735);
	float ca = cos(angle);
	return c * ca + cross(k, c) * sin(angle) + k * dot(k, c) * (1.0 - ca);
}

void vertex() {
	v_puff = from_instance > 0.5
		? vec3(INSTANCE_CUSTOM.x * 60.0, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z)
		: vec3(seed, opacity, dissolve);
	// Ballen quellen und wabern
	vec3 p = VERTEX * 1.6 + vec3(v_puff.x, v_puff.x * 0.7 - TIME * 0.45, TIME * 0.2);
	VERTEX += NORMAL * (puff_fbm(p) - 0.5) * 0.45;
	local_pos = VERTEX;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = puff_fbm(local_pos * 2.6 + vec3(v_puff.x, -TIME * 0.5, TIME * 0.25));
	float top = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);

	// Plastische Schattierung: unten/Rand dunkel, oben hell, Rauschen bricht die Fläche auf
	float light = smoothstep(0.15, 1.0, top * 0.75 + n * 0.55);
	vec3 col = mix(shade_color, gas_color, light);
	col += gas_color * pow(1.0 - facing, 2.5) * 0.9 * (1.0 - soft);   // leuchtender Rand (nur Gas)
	col += gas_color * smoothstep(0.62, 0.8, n) * 0.35;      // helle Schlieren

	if (psychedelic > 0.0) {
		// Farbton schwingt in Schlieren durch den Ballen (Magenta -> Violett/Blau -> Rot/Orange), Sättigung bleibt
		float swing = sin(TIME * 0.9 + n * 7.0 + local_pos.y * 1.5) * 1.9;
		col = mix(col, max(hue_rotate(col, swing), vec3(0.0)), psychedelic);
	}

	// Gas: Mitte durchscheinend, Rand dichter. Staub: genau umgekehrt, damit die Ballen ineinander
	// verlaufen statt sich einzeln abzuzeichnen.
	float gas_alpha = mix(0.35, 0.8, pow(1.0 - facing, 0.6));
	float dust_alpha = mix(0.92, 0.0, pow(1.0 - facing, 0.75));
	float alpha = mix(gas_alpha, dust_alpha, soft) * v_puff.y;
	alpha *= smoothstep(v_puff.z - 0.05, v_puff.z + 0.2, n + 0.15 * (1.0 - v_puff.z));
	ALBEDO = col * glow;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
