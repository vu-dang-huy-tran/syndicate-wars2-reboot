// holo_dancer_hair.gdshader – die langen Haare der Holo-Tänzerin (holo_dancer.gd). Strähnen aus der UV-Karte des Haarnetzes
// (u = Winkel um den Kopf, v = Länge, tools/holo_dancer/build_holo_dancer.py): helle Strähnenlinien, Glanzband, das langsam
// am Haar hinunterläuft, zu den Spitzen hin verblassend. Beidseitig (der Vorhang ist eine einfache Fläche), wie der Körper
// nur die vorderste Fläche (depth_prepass_alpha).
// STÄNDIGE PROJEKTIONSSTÖRUNGEN (Nutzer 2026-10-20: „Mehr Bildstörungen bei den Girls“): Rasterzeilen, Farbsaum, Flackern,
// Störband, Riss-Schübe und Aussetzer GENAU wie am Körper (holo_dancer.gdshader, dort beschrieben) – derselbe Takt aus
// Fußpunkt + time_offset, dieselben Scheiben, damit Haar und Kopf zusammen reißen. Stellschrauben unten GLEICH halten.
// ZERSCHOSSEN: dieselben Instanzwerte glitch/dissolve und dieselben Bänder wie der Körper (holo_dancer.gdshader), damit Haar
// und Kopf zusammen reißen und zerfallen. Bei 0 unverändert.
shader_type spatial;
render_mode unshaded, blend_add, depth_prepass_alpha, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 hair_color : source_color = vec3(0.35, 0.85, 1.0);
uniform vec3 hair_tip : source_color = vec3(0.8, 0.4, 1.0);
uniform float intensity = 1.0;
instance uniform float time_offset = 0.0;
instance uniform float glitch = 0.0;
instance uniform float dissolve = 0.0;
uniform float model_height = 1.8;

// ---- RUHESTÖRUNGEN: Stellschrauben – GLEICH wie in holo_dancer.gdshader (Takt und Scheiben müssen übereinstimmen)
uniform float idle_glitch : hint_range(0.0, 2.0) = 1.0;   // Gesamtstärke (0 = ruhig wie bis 20.10.)
const float LINE_PX = 5.0;
const float LINE_DEPTH = 0.55;
const float LINE_GAP = 0.3;
const float LINE_SPEED = 0.05;
const vec2 TEAR_EVERY = vec2(4.5, 6.0);
const vec2 TEAR_TIME = vec2(0.14, 0.34);
const float TEAR_SHIFT = 0.13;
const float TEAR_ROWS = 0.4;
const float TEAR_RATE = 18.0;
const vec2 BAND_EVERY = vec2(2.6, 4.4);
const float BAND_TIME = 1.0;
const float BAND_WIDTH = 0.075;
const float BAND_WOBBLE = 0.05;
const float BAND_GAIN = 0.9;
const vec2 DROP_EVERY = vec2(3.5, 6.5);
const vec2 DROP_TIME = vec2(0.05, 0.12);
const float DROP_LEVEL = 0.15;
const float FRINGE = 0.4;
const float FLICKER = 0.05;

varying vec3 v_model;
varying flat vec4 v_idle;   // wie im Körper-Shader
varying flat vec4 v_drop;
varying flat float v_lod;

// Kleiner Zufall je Band und Störtakt (Hash ohne Textur)
float sw2_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Ereignis-Takt je Tänzerin (wie holo_dancer.gdshader)
float sw2_event(float t, float seed, vec2 every, vec2 dur_range, float salt, out float id) {
	float len = mix(every.x, every.y, sw2_hash(vec2(seed * 31.7, salt)));
	float c = floor(t / len);
	float dur = mix(dur_range.x, dur_range.y, sw2_hash(vec2(c + salt, seed * 17.3)));
	float start = sw2_hash(vec2(c * 1.37 + seed, salt + 4.1)) * len * 0.4;
	id = sw2_hash(vec2(c + 0.31, salt + seed * 5.9));
	float p = (t - c * len - start) / dur;
	return (p >= 0.0 && p < 1.0) ? p : -1.0;
}

// Riss: Versatz -1..1 der Scheibe (wie holo_dancer.gdshader)
float sw2_tear_row(float y01, float tick, float id, out float rows) {
	rows = mix(6.0, 15.0, sw2_hash(vec2(tick, id * 7.0)));
	float row = floor(y01 * rows);
	float pick = step(1.0 - TEAR_ROWS, sw2_hash(vec2(row + id * 13.0, tick)));
	float s = sw2_hash(vec2(row + 5.3, tick + id)) * 2.0 - 1.0;
	return sign(s) * (0.35 + 0.65 * abs(s)) * pick;
}

void vertex() {
	v_model = VERTEX;
	float y01 = VERTEX.y / model_height;
	float k = idle_glitch;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float seed = sw2_hash(origin.xz * 0.173 + vec2(origin.y * 0.71, 3.3));
	float t = TIME + time_offset + seed * 61.0;
	float tear_id;
	float tear_p = sw2_event(t, seed, TEAR_EVERY, TEAR_TIME, 1.0, tear_id);
	float tick = (tear_p >= 0.0 && k > 0.0) ? floor(t * TEAR_RATE) : -1.0;
	float band_id;
	float band_p = sw2_event(t, seed, BAND_EVERY, vec2(BAND_TIME), 2.0, band_id);
	float band_c = -9.0;
	if (band_p >= 0.0 && k > 0.0) {
		band_c = band_id < 0.5 ? mix(-0.2, 1.2, band_p) : mix(1.2, -0.2, band_p);
	}
	float bright = 1.0 + FLICKER * k * (sw2_hash(vec2(floor(t * 13.0), seed * 9.1)) * 2.0 - 1.0);
	if (tear_p >= 0.0 && tear_p < 0.2) {
		bright *= mix(1.0, 0.45, min(k, 1.0));
	}
	float drop_id;
	float drop_p = sw2_event(t, seed, DROP_EVERY, DROP_TIME, 3.0, drop_id);
	vec3 drop = vec3(1.0, 0.0, 0.0);
	if (drop_p >= 0.0 && k > 0.0) {
		drop.x = mix(1.0, DROP_LEVEL, min(k, 1.0));
		if (drop_id > 0.45) {
			drop.y = mix(0.3, 0.75, fract(drop_id * 7.13));
			drop.z = fract(drop_id * 3.7) < 0.5 ? 1.0 : -1.0;
		}
	}
	vec3 up_view = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz;
	float depth = max(-(VIEW_MATRIX * vec4(origin, 1.0)).z, 0.5);
	float px_unit = length(up_view.xy) * 0.5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / depth;
	v_lod = log2(clamp(px_unit / LINE_PX, 3.0, 400.0));
	v_idle = vec4(t, tick, tear_id, band_c);
	v_drop = vec4(bright, drop);

	vec3 right = normalize(transpose(mat3(MODEL_MATRIX)) * INV_VIEW_MATRIX[0].xyz);
	float shift = 0.0;
	if (tick >= 0.0) {
		float rows;
		shift += sw2_tear_row(y01, tick, tear_id, rows) * TEAR_SHIFT;
		shift += (sw2_hash(vec2(tick, 9.1 + tear_id)) - 0.5) * 0.03;
	}
	if (band_c > -5.0) {
		// x * x statt pow(x, 2.0): pow mit negativer Basis ist in GLSL undefiniert – im Vertex-Shader kam NaN heraus, die
		// Dreiecke unter der Bandmitte verschwanden (Figur „wischte“ sich weg) bzw. wurden zu Splittern verzerrt
		float bd = (y01 - band_c) / BAND_WIDTH;
		float b = exp(-bd * bd);
		shift += sin(y01 * 70.0 + t * 45.0) * BAND_WOBBLE * b;
	}
	shift *= k;
	if (glitch > 0.0) {
		float gtick = floor(TIME * 22.0);
		float grows = mix(5.0, 16.0, sw2_hash(vec2(gtick, 1.7)));
		float band = floor(y01 * grows);
		float pick = step(1.0 - 0.6 * glitch, sw2_hash(vec2(band, gtick)));
		shift += (sw2_hash(vec2(band + 5.3, gtick)) - 0.5) * 0.3 * glitch * pick;
		shift += (sw2_hash(vec2(gtick, 9.1)) - 0.5) * 0.06 * glitch;
	}
	if (isnan(shift) || isinf(shift) || any(isnan(right))) {   // Sicherung: ein NaN-Punkt zerreißt ganze Dreiecke
		shift = 0.0;
		right = vec3(0.0);
	}
	VERTEX += right * shift * model_height / 1.8;
}

void fragment() {
	float t = v_idle.x;
	float k = idle_glitch;
	float hy = v_model.y / model_height;
	vec3 n = NORMAL;   // NaN-Schutz wie im Körper-Shader (MSAA an den Strähnenspitzen)
	if (any(isnan(n)) || dot(n, n) < 1e-6) {
		n = VIEW;
	}
	float facing = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.0);
	float u = UV.x * 140.0;
	float ufw = fwidth(u);
	float strands = (0.5 + 0.5 * cos(u * 6.2831853 + sin(UV.y * 9.0) * 1.5)) * (1.0 - smoothstep(0.12, 0.3, ufw));
	float v = UV.y;                    // 1 am Scheitel, 0 an den Spitzen
	float sd = (v - (1.0 - fract(t / 4.5) * 1.2)) / 0.05;
	float shine = exp(-sd * sd);
	vec3 tint = mix(hair_tip, hair_color, smoothstep(0.0, 0.7, v));
	vec3 col = tint * (0.05 + 0.14 * strands + rim * 0.62 + shine * 0.25);   // durchscheinend, unter der Glow-Schwelle
	col *= mix(0.55, 1.0, smoothstep(0.0, 0.25, v));

	// ---- RUHESTÖRUNGEN (wie am Körper) ----
	float lfl = floor(v_lod);
	float lw = smoothstep(0.0, 1.0, v_lod - lfl);
	float ly = (v_model.y - t * LINE_SPEED) * exp2(lfl);
	float sl = mix(0.5 + 0.5 * cos(ly * 6.2831853), 0.5 + 0.5 * cos(ly * 12.5663706), lw);
	float lfade = 1.0 - smoothstep(0.3, 0.5, fwidth(ly) * (1.0 + lw));
	float hfw = fwidth(hy);
	float band = 0.0;
	if (v_idle.w > -5.0) {
		float bd = (hy - v_idle.w) / BAND_WIDTH;
		band = exp(-bd * bd) * k;
	}
	col *= 1.0 + BAND_GAIN * band;
	float speck = step(0.8, sw2_hash(floor(FRAGCOORD.xy * 0.5) + vec2(floor(t * 30.0) * 13.0, 0.0)));
	col += mix(hair_color, vec3(1.0), 0.3) * speck * band * 0.6 + vec3(0.2, 0.5, 0.55) * band * 0.2;
	float tearing = 0.0;
	if (v_idle.y >= 0.0) {
		tearing = 1.0;
		float rows;
		float s = sw2_tear_row(hy, v_idle.y, v_idle.z, rows);
		vec3 split = s > 0.0 ? vec3(col.r * 1.45 + 0.04, col.g * 0.35, col.b * 0.65)
			: vec3(col.r * 0.3, col.g * 1.25 + 0.04, col.b * 1.35 + 0.05);
		col = mix(col, split, step(0.01, abs(s)) * min(k, 1.0));
		float rf = fract(hy * rows);
		float rfw = max(hfw * rows, 1e-4);
		float seam = (1.0 - smoothstep(rfw, rfw * 2.5, min(rf, 1.0 - rf))) * step(0.01, abs(s));
		col += mix(hair_tip, vec3(1.0), 0.4) * seam * 0.45 * min(k, 1.0);
	}
	float side = clamp(n.x * 1.5, -1.0, 1.0);
	vec3 fringe_col = side > 0.0 ? vec3(1.0, 0.12, 0.05) : vec3(0.0, 0.9, 0.85);
	col += fringe_col * rim * abs(side) * FRINGE * k * (1.0 + 2.0 * max(band, tearing));
	float ldepth = min(LINE_DEPTH * (1.0 + 0.6 * band), 0.9) * min(k, 1.0) * lfade;
	col *= mix(1.0 - ldepth, 1.0 + ldepth * 0.4, sl);
	float region = v_drop.w == 0.0 ? 1.0 : (v_drop.w > 0.0 ? step(v_drop.z, hy) : step(hy, v_drop.z));
	col *= v_drop.x * mix(1.0, v_drop.y, region);
	// DURCHSICHTIG: ALPHA unter 0,99 fällt aus der Tiefen-Vorstufe (depth_prepass_alpha) – an diesen Stellen deckt die Figur
	// nichts ab, was hinter ihr liegt (Zeilenlücken, Aussetzer). Additiv ändert 0,97 an der Farbe praktisch nichts.
	float see_through = max(step(sl, LINE_GAP) * step(0.5, lfade) * step(0.001, k), step(0.5, region * (1.0 - v_drop.y)));

	if (glitch > 0.0 || dissolve > 0.0) {
		float tick = floor(TIME * 22.0);
		float gband = floor(v_model.y * 24.0);
		vec3 shifted = sw2_hash(vec2(gband, tick)) < 0.5
			? vec3(col.r * 1.7 + 0.04, col.g * 0.2, col.b * 0.5)
			: vec3(col.r * 0.15, col.g * 1.4 + 0.03, col.b * 1.6 + 0.04);
		col = mix(col, shifted, glitch * step(0.4, sw2_hash(vec2(gband * 1.7, tick + 3.0))));
		col *= 1.0 - glitch * 0.9 * step(0.8, sw2_hash(vec2(gband + 11.0, tick)));
		col *= mix(1.0, 0.2 + 1.7 * sw2_hash(vec2(tick, 5.3)), glitch);
		if (dissolve > 0.0) {
			float h = clamp(hy, 0.0, 1.0);
			vec3 cell = floor(v_model * 34.0);
			float kk = sw2_hash(cell.xy + cell.z * vec2(1.37, 7.13)) * 0.7 + (1.0 - h) * 0.3;
			float edge = kk - dissolve * 1.05;
			if (edge < 0.0) {
				discard;
			}
			col += hair_tip * (1.0 - smoothstep(0.0, 0.08, edge)) * 0.9;
		}
	}
	col *= intensity;
	if (any(isnan(col)) || any(isinf(col))) {
		col = vec3(0.0);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.3));
	ALPHA = 1.0 - 0.03 * see_through;
}
