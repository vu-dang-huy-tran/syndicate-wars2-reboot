// plasma_orb.gdshader – Die KUGEL an der Mündung der Plasmalanze (scripts/combat/plasma_lances.gd, Neubau 2026-10-19 nach der
// Vorlage aus dem Original-Syndicate-Wars): eine große, weich leuchtende Kugel (gut anderthalbmal so dick wie der Strahl), aus der
// der Schlauch kommt – innen fast weiß, der Körper weiß mit grünlichem Schimmer (Vorlage 206/220/210; hier im Randring, siehe
// FARBFALLE unten), ein weicher grauer Saum.
// Dazu wabert der Rand, innen dreht sich das Plasma, und dünne helle Linien knistern über die Fläche (in der Vorlage liegen weiße
// Blitzlinien über der Kugel).
//
// Eine zur Kamera gedrehte Scheibe statt einer Kugel-Geometrie: Die Kugel sieht aus jedem Winkel gleich aus, und die Scheibe kann
// um "pull" zur Kamera vorgezogen werden – so liegt sie ÜBER Arm und Waffe des Schützen wie in der Vorlage, statt halb darin zu
// stecken. Die Größe kommt aus der Skalierung des Knotens (Quad 1 x 1, Kugelradius = edge des halben Quads).
// blend_mix wie der Schlauch (Vorlage: milchig deckend). Budget: Körper ~1,1, nur die Mitte (~1,85) und die feinen Knisterlinien
// blühen. Farben LINEAR.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float fade = 1.0;      // 0..1 (Loslassen)
instance uniform float seed = 0.0;      // je Lanze

// FARBFALLE (Gedächtnis look-lighting-pipeline, OP-Röhre): helles Weiß-Türkis kommt nach AgX + Palette als PFIRSICH an – die
// Palette hat dort keine helle Cyan-Stufe. Darum ist der helle Körper Lavendelweiß wie der Schlauch, und der grünliche Schimmer der
// Vorlage sitzt im dunkleren Randring: gesättigtes Türkis um ~0,5 Leuchtdichte bleibt Türkis.
uniform vec3 core_color = vec3(1.0, 1.0, 0.98);    // weiße Mitte
uniform vec3 body_color = vec3(0.85, 0.92, 1.0);   // Lavendelweiß wie der Schlauch
uniform vec3 rim_color = vec3(0.3, 0.66, 0.62);    // grünlich-türkiser Randring
uniform vec3 haze_color = vec3(0.42, 0.5, 0.52);   // weicher Saum um die Kugel
uniform float gain = 1.12;
uniform float core_gain = 1.85;
uniform float haze = 0.45;          // Deckkraft des Saums direkt am Kugelrand
uniform float pull = 0.35;          // m zur Kamera vorgezogen
uniform float edge = 0.74;          // Kugelradius als Anteil des halben Quads (der Rest ist Saum)
uniform float crackle = 1.0;        // Stärke der Knisterlinien

float po_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float po_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(po_hash(i + vec3(0.0, 0.0, 0.0)), po_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				   mix(po_hash(i + vec3(0.0, 1.0, 0.0)), po_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			   mix(mix(po_hash(i + vec3(0.0, 0.0, 1.0)), po_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				   mix(po_hash(i + vec3(0.0, 1.0, 1.0)), po_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[2].xyz * pull;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2], vec4(center, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 dir = r > 0.0001 ? p / r : vec2(1.0, 0.0);
	float t = TIME;
	// Wabernder Rand (Rauschen über den Winkel als Kreis – ohne Naht)
	float wob = po_noise(vec3(dir * 1.7 + vec2(seed * 9.0, 0.0), t * 3.5)) - 0.5;
	float e = edge * (1.0 + 0.08 * wob + 0.025 * sin(t * 19.0 + seed * 4.0));
	float q = r / e;                               // 1 = Kugelrand
	float ball = 1.0 - smoothstep(0.86, 1.04, q);
	// Kugel-Schattierung aus einer gedachten Normale der Scheibe: oben links heller
	float zz = sqrt(max(1.0 - q * q, 0.0));
	vec3 nrm = normalize(vec3(p / e, zz));
	float lit = clamp(dot(nrm, normalize(vec3(-0.35, 0.6, 0.72))), 0.0, 1.0);
	// Plasma, das sich innen dreht
	float swirl = po_noise(vec3(dir * (1.0 + 2.2 * q) + vec2(t * 0.9, -t * 0.7), t * 2.4 + seed * 5.0 + q * 2.0));
	vec3 col = mix(rim_color, body_color, smoothstep(0.98, 0.38, q));
	col *= gain * (0.82 + 0.3 * lit) * (0.9 + 0.2 * swirl);
	float hot = 1.0 - smoothstep(0.0, 0.55, q);
	col = mix(col, core_color * core_gain, hot * hot);
	// Knistern: der Grat eines Rauschens ergibt dünne, verästelte Linien; alle 1/16 s neu gewürfelt
	float step_t = floor(t * 16.0);
	float ridge = 1.0 - abs(po_noise(vec3(p * 3.4, step_t * 1.37 + seed * 13.0)) * 2.0 - 1.0);
	float lines = smoothstep(0.955, 0.99, ridge) * (1.0 - smoothstep(0.5, 1.05, q)) * crackle;
	col += vec3(0.9, 0.97, 1.0) * lines * 1.6;
	// Saum: vom Kugelrand bis zum Quadrand weich auslaufend (Ecken bleiben leer)
	float halo = (1.0 - smoothstep(0.95, 1.0 / edge, q)) * haze;
	float alpha = max(ball * 0.96, halo * (1.0 - ball));
	float pulse = 1.0 + 0.04 * sin(t * 27.0 + seed * 3.0);
	// Deckel unter der Streifen-Schwelle 2,0: Kern + Knisterlinie zögen sonst waagerechte Lichtstreifen durch den Schützen
	col = min(col * pulse, vec3(1.95));
	ALBEDO = mix(haze_color, col, ball);
	ALPHA = clamp(alpha * fade, 0.0, 1.0);
}
