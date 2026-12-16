// plasma_glow.gdshader – Leuchten am Ende der Plasmalanze (scripts/combat/plasma_lances.gd, Neubau 2026-10-19 nach der Vorlage aus
// dem Original-Syndicate-Wars). Zwei Arten über "kind" (je Art ein geteiltes Material, je Lanze instance uniforms):
//   kind 0 GLUTFLECK  wo der Strahl eine Wand, den Boden, ein Auto oder ein Objekt trifft: weißblauer heißer Kern, lavendelfarbener
//                     Hof, ein Hauch warmer Glut im Ring (geschmolzenes Material). Zur Kamera gedrehte flache Scheibe, um "pull"
//                     vorgezogen – eine Kugel steckte sichtbar in der Wand (Gedächtnis look-lighting-pipeline).
//   kind 1 AURA       eine getroffene FIGUR steht in blau-weißem elektrischem Leuchten: zerrissener, zuckender Ring um den Körper,
//                     schwache blaue Füllung und senkrechte Entladungsstriche (in der Vorlage liegen helle blauweiße Striche über
//                     den Getroffenen). Die Scheibe dreht sich nur um die Hochachse zur Kamera und STEHT wie die Figur – aus der
//                     schrägen Draufsicht verkürzt sie sich mit ihr; das Quad hat die Maße des Körpers.
// ADDITIV, weil beides Licht ist, das auf etwas liegt. Budget: nur die schmalen Teile (Kern des Flecks ~2,1, Ringband ~1,75) liegen
// über der Glow-Schwelle 1,6, die Flächen deutlich darunter (Hof 0,42, Füllung 0,2). Farben LINEAR.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float level = 1.0;     // 0..1 Ein-/Ausblenden
instance uniform float seed = 0.0;      // je Lanze

uniform int kind = 0;                               // 0 = Glutfleck, 1 = Aura
uniform float pull = 0.3;                           // m zur Kamera vorgezogen
uniform vec3 hot_color = vec3(0.9, 0.95, 1.0);      // Weißblau
uniform vec3 cool_color = vec3(0.32, 0.52, 1.0);    // Elektrisch-Blau
uniform vec3 ember_color = vec3(1.0, 0.55, 0.25);   // warme Glut im Fleck
uniform float spot_core = 2.1;
uniform float spot_halo = 0.42;
uniform float spot_ember = 0.22;
uniform float aura_band = 1.75;
uniform float aura_fill = 0.2;
uniform float aura_streak = 1.1;

float pg_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float pg_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(pg_hash(i + vec3(0.0, 0.0, 0.0)), pg_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				   mix(pg_hash(i + vec3(0.0, 1.0, 0.0)), pg_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			   mix(mix(pg_hash(i + vec3(0.0, 0.0, 1.0)), pg_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				   mix(pg_hash(i + vec3(0.0, 1.0, 1.0)), pg_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 to_eye = INV_VIEW_MATRIX[2].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	if (kind == 1) {
		vec3 flat_right = cross(vec3(0.0, 1.0, 0.0), to_eye);
		if (dot(flat_right, flat_right) > 0.0001) {
			right = normalize(flat_right);
			up = vec3(0.0, 1.0, 0.0);
		}
	}
	vec3 fwd = normalize(cross(right, up));
	vec3 center = MODEL_MATRIX[3].xyz + to_eye * pull;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sx, 0.0), vec4(up * sy, 0.0), vec4(fwd, 0.0), vec4(center, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 dir = r > 0.0001 ? p / r : vec2(1.0, 0.0);
	float t = TIME;
	vec3 col;
	if (kind == 0) {
		// GLUTFLECK
		float flick = 0.82 + 0.18 * pg_noise(vec3(t * 13.0, seed * 17.0, 0.5));
		float jag = pg_noise(vec3(dir * 2.2 + vec2(seed * 5.0, 0.0), t * 6.0));
		float r2 = r * r;
		float core = exp(-r2 * 22.0 * (0.8 + 0.4 * jag));
		float halo = exp(-r2 * 4.0) * (1.0 - smoothstep(0.7, 1.0, r));
		float ember = exp(-pow((r - 0.42) / 0.16, 2.0)) * (0.7 + 0.3 * jag);
		col = hot_color * core * spot_core
			+ mix(cool_color, hot_color, 0.4) * halo * spot_halo
			+ ember_color * ember * spot_ember;
		col *= flick;
	} else {
		// AURA
		float tick = floor(t * 18.0);
		float n1 = pg_noise(vec3(dir * 1.8 + vec2(seed * 7.0, 0.0), t * 9.0));
		float rr = 0.78 + 0.26 * (n1 - 0.5);
		float band = exp(-pow((r - rr) / 0.055, 2.0));
		band *= smoothstep(0.32, 0.62, pg_noise(vec3(dir * 2.6, tick * 0.37 + seed * 3.0)));   // zerrissen, springt mit dem Takt
		float fill = 1.0 - smoothstep(0.2, 0.95, r);
		float s = pg_noise(vec3(p.x * 6.5 + seed * 11.0, p.y * 1.4 - t * 4.0, tick * 0.61));
		float streak = smoothstep(0.8, 0.93, s) * (1.0 - smoothstep(0.55, 0.9, r));
		float flick = 0.7 + 0.3 * pg_hash(vec3(tick, seed * 31.0, 1.7));
		col = mix(cool_color, hot_color, band * 0.75) * band * aura_band
			+ cool_color * fill * aura_fill
			+ mix(cool_color, hot_color, 0.6) * streak * aura_streak;
		col *= flick;
	}
	ALBEDO = col * level;
}
