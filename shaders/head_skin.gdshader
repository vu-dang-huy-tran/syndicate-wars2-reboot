// head_skin.gdshader – Haut der ECHTEN Köpfe (Config.REAL_HEADS, MaterialLibrary.head_skin, figure_meshes.real_part).
// Nutzer 2026-10-26: „okay nimm den kopf für männer aus dem intro, und den kopf für frauen von der tänzerin“ – vorher sahen die
// Gesichter aus „wie bei Lego“. Kopf, Hals und Augäpfel sind EIN Netz (tools/heads/build_heads.py), alles Gemalte steht in der
// Punktfarbe (linear): R = Umgebungsverdeckung, G = Brauen und Wimpernkranz, B = Lippen, A = Auge (0 Haut, 0,5 Lederhaut,
// 0,8 Iris, 1 Pupille). Keine Textur.
//
// EIN Material für alle Köpfe (Draw Calls sind der Engpass, kein Materialwechsel je Hautton): die Hautfarbe kommt als
// INSTANZ-Uniform skin_tone = lineare Albedo von character(skin) (humanoid_builder), a = 1 bei Frauen.
// WIE character() (material_library.gd): Albedo = aufgehellte Hautfarbe, Eigenleuchten = Albedo × glow, Randlicht 0,7 / 0,4,
// Rauheit 0,6, Burley/Schlick-GGX wie StandardMaterial3D – Hände (character(skin)) haben denselben Ton. Die Verdeckung dunkelt
// Albedo und (schwächer) das Eigenleuchten ab: so liest man Augenhöhlen, Nasenflügel und Kinn trotz des Eigenleuchtens, ohne
// dass der Kopf insgesamt dunkler wirkt als die Hände (Nutzer 2026-10-26: „warum sind die gesichter zu dunkel?“).
// Hautfarbe NICHT neu abstimmen (Nutzer 2026-10-26: „hautfarbe war schon okay“).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// HÄUTUNG IM VERTEX-SHADER (Config.FIGURE_SKIN): Zwilling mit `#define SW2_SKIN` für den gehäuteten Körperkern (figure_skin.gd);
// skin_tone liegt dann auf Platz 14 hinter den Gelenk-Uniforms (figure_skin.gdshaderinc).
#ifdef SW2_SKIN
#include "res://shaders/figure_skin.gdshaderinc"
#endif

uniform float glow = 0.5;                 // Config.CHARACTER_GLOW
uniform float roughness = 0.6;
uniform float ao_strength = 0.7;          // wie stark die gebackene Verdeckung die Albedo abdunkelt
uniform float ao_glow = 0.35;             // … und das Eigenleuchten (schwächer: der Kopf soll nicht dunkler wirken als die Hände)
uniform vec3 sclera = vec3(0.42, 0.40, 0.38);   // linear; gedämpft, das Eigenleuchten kommt noch dazu
uniform vec3 iris = vec3(0.035, 0.022, 0.014);
uniform vec3 brow = vec3(0.012, 0.008, 0.006);  // Brauen/Wimpern: fast schwarz, Rest Hautton (siehe unten)

#ifdef SW2_SKIN
instance uniform vec4 skin_tone : instance_index(14) = vec4(0.5, 0.35, 0.27, 0.0);
#else
instance uniform vec4 skin_tone = vec4(0.5, 0.35, 0.27, 0.0);   // rgb lineare Albedo, a = Frau (0/1)
#endif

// BRAUEN UND LIPPEN je Bildpunkt aus der Kopfform (Nutzer 2026-10-26: „frauen haben ne komische lippe, männer haben komische
// augenbrauen“): die Punktmasken G/B des Netzes waren zu grob (Brauen fleckig, Lippenrot lief über lange Dreiecke in die Wange).
// Maße im Netzraum (y oben, -z vorn), gemessen an head_male/head_female.glb (Pupillen, Lidrand, Mundspalte, Mundwinkel).
// Aus G bleibt nur der Wimpernkranz direkt am Auge, B wird nicht mehr benutzt.
varying vec3 obj;
// HALSBAND ohne Naht (Nutzer 2026-10-26: „warum sehe ich ne hals naht ?“): unter dem Kinn (Netz-y < -0,105, voll ab -0,125) und
// nur in der Halssäule wird die Normale sanft durch die waagrecht-radiale Normale um die Senkrechte durch den Kopf-Drehpunkt
// ersetzt (Figur 0 / NECK_Y / Halsachse z – humanoid_builder REAL_NECK_AXIS_Z_*: Mann 0,018, Frau 0,024). body_skin legt am
// Körperhals dieselbe an: kein Licht- und kein Umrisssprung an der Naht, auch bei gedrehtem oder gesenktem Kopf.
varying vec3 w_pos;
varying vec3 w_pivot;

void vertex() {
	obj = VERTEX;
	float axis_z = mix(0.018, 0.024, skin_tone.a);
#ifdef SW2_SKIN
	w_pivot = (MODEL_MATRIX * vec4(sk_point(vec3(0.0, -0.14, axis_z), CUSTOM0, CUSTOM1, CUSTOM2, false), 1.0)).xyz;
	VERTEX = sk_point(VERTEX, CUSTOM0, CUSTOM1, CUSTOM2, true);
	NORMAL = sk_dir(NORMAL, CUSTOM0);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#else
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_pivot = (MODEL_MATRIX * vec4(0.0, -0.14, axis_z, 1.0)).xyz;   // NECK_Y 1,53 - HEAD_Y 1,67
#endif
}

// weiche Kante mit Bildpunktbreite (kein Flimmern aus der Spielkamera)
float band(float d, float half_w) {
	float aa = max(fwidth(d), 0.0002);
	return 1.0 - smoothstep(half_w - aa, half_w + aa, abs(d));
}

// Braue: Bogen über dem Auge, innen kräftig, außen spitz. u = |x|.
float brow_mask(vec3 p, float female) {
	float u = abs(p.x);
	float fwd = -p.z;
	// Mann: innen 0,012 / 0,029, Bogen 0,038 / 0,034, außen 0,058 / 0,028 – Frau: höherer, feinerer Bogen
	float u0 = mix(0.011, 0.012, female);
	float u1 = mix(0.058, 0.051, female);
	float t = clamp((u - u0) / (u1 - u0), 0.0, 1.0);
	float y_in = mix(0.0285, 0.0295, female);
	float y_peak = mix(0.0345, 0.0365, female);
	float y_out = mix(0.0285, 0.0315, female);
	float peak_t = mix(0.62, 0.6, female);
	float y = t < peak_t ? mix(y_in, y_peak, sin(t / peak_t * 1.5708)) : mix(y_peak, y_out, smoothstep(peak_t, 1.0, t));
	float th = mix(mix(0.0033, 0.0023, female), mix(0.0012, 0.0008, female), t * t);
	float m = band(p.y - y, th);
	// Enden weich: innen rund, außen spitz auslaufend
	float aa = max(fwidth(u), 0.0002);
	m *= smoothstep(u0 - aa, u0 + 0.002, u) * (1.0 - smoothstep(u1 - 0.004, u1 + aa, u));
	// nur vorn (nicht durch den Kopf auf den Hinterkopf)
	m *= step(0.03, fwd);
	return m;
}

// Lippen: Ober- und Unterlippe zwischen Mundspalte und Rand, Amorbogen in der Mitte. Frau voller und röter, Mann schmal.
float lip_mask(vec3 p, float female) {
	float u = abs(p.x);
	float w = mix(0.0235, 0.0205, female);          // halbe Mundbreite
	float q = clamp(u / w, 0.0, 1.0);
	float mouth = mix(-0.0630, -0.0532, female) - mix(0.0014, 0.0016, female) * q * q;
	float up_h = mix(0.0034, 0.0062, female) * pow(1.0 - q * q, 0.75);
	up_h -= mix(0.0004, 0.0009, female) * exp(-u * u / 0.000009);   // Amorbogen
	float lo_h = mix(0.0052, 0.0095, female) * pow(1.0 - q * q, 0.6);
	float d = p.y - mouth;
	float top = d > 0.0 ? band(d - up_h * 0.5, up_h * 0.5) : band(d + lo_h * 0.5, lo_h * 0.5);
	float aa = max(fwidth(u), 0.0002);
	top *= 1.0 - smoothstep(w - aa * 2.0, w + aa, u);
	top *= step(0.06, -p.z);
	return top;
}

void fragment() {
	vec4 c = COLOR;
	vec3 skin = skin_tone.rgb;
	float female = skin_tone.a;
	float ao = mix(1.0, c.r, ao_strength);
	vec3 col = skin;
	// Lippen: kühler und röter als die Haut; Frau dezent geschminkt, Mann kaum vom Hautton abgesetzt
	float lip = lip_mask(obj, female);
	col = mix(col, skin * mix(vec3(0.9, 0.7, 0.7), vec3(0.88, 0.52, 0.55), female), lip * mix(0.55, 0.8, female));
	// Brauen + Wimpernkranz: dunkel, mit etwas Hautton (sonst stehen sie auf heller Haut wie aufgemalt). Der Kranz aus der
	// Punktmaske nur direkt am Lidrand (darüber lag die grobe alte Braue)
	float lid_top = mix(0.0245, 0.0262, female);
	float lash = clamp(c.g, 0.0, 1.0) * (1.0 - smoothstep(lid_top, lid_top + 0.0025, obj.y));
	float brw = brow_mask(obj, female);
	float hair = max(brw * mix(0.8, 0.78, female), lash * mix(0.7, 0.85, female));
	col = mix(col, brow + skin * 0.3, hair);
	// Augen
	float eye = step(0.3, c.a);
	float iris_w = smoothstep(0.62, 0.78, c.a);
	float pupil = smoothstep(0.93, 0.99, c.a);
	vec3 eyecol = mix(sclera, iris, iris_w) * mix(1.0, 0.35, pupil);
	col = mix(col, eyecol, eye);
	float axis_z = mix(0.018, 0.024, female);
	float nb = (1.0 - smoothstep(-0.125, -0.105, obj.y)) * (1.0 - smoothstep(0.065, 0.08, length(vec2(obj.x, obj.z - axis_z))));
	if (nb > 0.0) {
		vec3 rd = w_pos - w_pivot;
		rd.y = 0.0;
		vec3 nv = normalize((VIEW_MATRIX * vec4(normalize(rd + vec3(0.0, 0.0, 1e-6)), 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, nv, nb));
	}
	ALBEDO = col * ao;
	float ao_e = mix(1.0, c.r, ao_glow);
	// Härchen matt: dunkle Flächen spiegelten sonst das grüne/pinke Neon der Umgebung
	// Auge glänzt nur mäßig: die Augenmaske reicht über Lidpunkte hinaus, dort spiegelte sich sonst grünes Neon
	ROUGHNESS = mix(mix(mix(roughness, 0.45, lip), 0.95, hair), 0.32, eye);
	SPECULAR = mix(mix(0.5, 0.15, hair), 0.5, eye);
	METALLIC = 0.0;
	EMISSION = col * ao_e * glow * mix(1.0, 0.55, eye);
	RIM = mix(0.7, 0.2, hair);
	RIM_TINT = 0.4;
}
