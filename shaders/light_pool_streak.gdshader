// light_pool_streak.gdshader – LICHTLACHE MIT SPUR: die gemalte Lichtlache unter Neonstreifen, Schaufenstern, Eingängen
// und Fassadenbildschirmen (material_library.light_pool), die bei Nässe eine Spur vom Fassadenfuß zur Kamera hin zieht.
// Gegenstück zu den Lichtspuren der echten Lichter (street_gloss.gdshaderinc) für Leuchtflächen, die KEIN Light3D
// tragen (60 % der Neonstreifen, Schaufenster, Bildschirme).
//
// EIN Quad, EIN Draw Call wie bisher: Trocken zeichnet der Shader genau die alte Lache (StandardMaterial3D, ungeschattet,
// additiv, Deckkraft x weicher Kreis aus ProceduralTextures.soft_circle = 1 − Radius). Bei Nässe zieht der Vertex-Shader
// das Quad so weit auf, dass Lache UND Spur hineinpassen (CAMERA_POSITION_WORLD – stimmt bei jeder Drehung ohne CPU).
// Der Knoten trägt, was der Shader braucht (mesh_factory.light_pool): Ursprung = Lachenmitte, lokale +Z =
// Fassadennormale, Quadgröße = (Länge entlang der Fassade, 2 x Radius), scale.y = 2 als Marke „hat eine Fassade“
// (die Fläche ist flach, scale.y ändert das Bild nicht; Lachen ohne Marke – Landeplatz, Keller – bleiben rund).
// Spur: DIESELBE Pfützenmaske, Wellen und Regenringe wie die Straße (street_common.gdshaderinc, Weltkoordinaten) –
// in der Pfütze glatt und kräftig, auf dem nassen Belag in Längsfasern gebrochen und schwächer.
// Der Dateiname steht in GLOW_HIDE (destruction.gd, power_grid.gd): Einsturz und Stromausfall verstecken die Lache.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

#include "res://shaders/street_common.gdshaderinc"    // puddle_tex, grain_tex, wetness, rain_ripples, street_dry/_ripple/_rain_ring
#include "res://shaders/underground_cut.gdshaderinc"  // KELLER: die Spur über gezeigtem Untergrund ausgeschnitten wie die Straße

uniform vec3 tint : source_color = vec3(1.0);
uniform float disc_alpha = 0.30;              // Deckkraft der Lache in der Mitte (Config.LIGHT_POOL_ALPHA)
uniform sampler2D disc_tex : source_color, filter_linear_mipmap, repeat_enable;   // ProceduralTextures.soft_circle, wie albedo_texture des alten Materials
uniform float peak = 0.45;                    // hellste Stelle der Spur in der Pfütze (additiv, linear vor Belichtung)
uniform float film = 0.4;                     // Anteil der Spur auf nassem Belag neben den Pfützen
uniform vec2 wet_range = vec2(0.27, 0.85);    // weather.WET_FLOOR 0,22 -> exakt 0 (trocken = nur die Lache)
uniform vec2 fade_range = vec2(110.0, 140.0); // Abstand zur Kamera, über den die Spur ausblendet

varying vec3 v_world;
varying vec2 v_rel;           // Punkt in den Achsen der Lache (m): x entlang der Fassade, y entlang der Normalen
varying flat vec2 v_half;     // halbe Ausdehnung der Lache (entlang der Fassade, Radius)
varying flat vec4 v_shape;    // halbe Breite der Spur, Länge, Stärke, 1/Determinante
varying flat vec4 v_frame;    // xy Querachse der Spur, zw Achse zur Kamera – beide in den Achsen der Lache

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	vec3 az = normalize(MODEL_MATRIX[2].xyz);
	vec3 local = VERTEX - centre;                        // world_vertex_coords: VERTEX ist die Ecke der Lache
	float lx = dot(local, ax);
	float lz = dot(local, az);
	float hx = abs(lx);                                  // halbe Ausdehnung entlang der Fassade
	float hz = abs(lz);                                  // Radius der Lache
	vec2 lo = vec2(-hx, -hz);
	vec2 hi = vec2(hx, hz);
	vec2 d = CAMERA_POSITION_WORLD.xz - centre.xz;
	float dist = max(length(d), 0.001);
	d /= dist;
	bool strip = hx > hz * 1.15;                         // Streifen entlang der Fassade (Schaufenster, Bildschirm)
	float hw = strip ? hx : 0.25 * hz;                   // runde Lache: Spur ein Viertel so breit wie der Radius
	float len = clamp(2.2 * hz + 2.0, 3.0, 10.0);        // große Lache = hohe Quelle = lange Spur
	float toward = dot(az.xz, d);                        // > 0: die Fassade zeigt zur Kamera
	float gain = step(1.5, length(MODEL_MATRIX[1].xyz))  // Marke scale.y = 2 (mesh_factory.light_pool)
		* peak * smoothstep(wet_range.x, wet_range.y, wetness)
		* smoothstep(0.1, 0.45, toward)
		* clamp(1.6 / (0.6 + hw), 0.3, 1.0)               // breite Quellen schwächer (additiv!)
		* (1.0 - smoothstep(fade_range.x, fade_range.y, dist));
	// Rahmen der Spur in den Achsen der Lache: Streifen = Parallelogramm entlang der Fassade, sonst quer zur Blickachse
	vec2 d_l = vec2(dot(d, ax.xz), dot(d, az.xz));
	vec2 u_l = strip ? vec2(1.0, 0.0) : vec2(-d_l.y, d_l.x);
	float det = u_l.x * d_l.y - u_l.y * d_l.x;
	if (gain > 0.004 && abs(det) > 0.05) {
		// Quad so weit aufziehen, dass Lache und Spur hineinpassen
		float xm = 1.5 * hw + 0.8;
		float s0 = -0.5 * hz - 0.5;
		float s1 = len + 0.5;
		vec2 p0 = u_l * xm + d_l * s0;
		vec2 p1 = u_l * xm + d_l * s1;
		vec2 p2 = -u_l * xm + d_l * s0;
		vec2 p3 = -u_l * xm + d_l * s1;
		lo = min(lo, min(min(p0, p1), min(p2, p3)));
		hi = max(hi, max(max(p0, p1), max(p2, p3)));
	} else {
		gain = 0.0;
	}
	vec2 rel = mix(lo, hi, vec2(step(0.0, lx), step(0.0, lz)));
	vec3 world = centre + ax * rel.x + az * rel.y;
	v_rel = rel;
	v_half = vec2(max(hx, 0.001), max(hz, 0.001));
	v_shape = vec4(hw, len, gain, abs(det) > 0.05 ? 1.0 / det : 0.0);
	v_frame = vec4(u_l, d_l);
	v_world = world;
	VERTEX = world;
}

void fragment() {
	// Lache: wie das alte StandardMaterial3D – Deckkraft x Alpha DERSELBEN Textur (soft_circle), in den Achsen des Quads;
	// außerhalb des alten Quads (das aufgezogene ist größer) nichts
	vec2 q = v_rel / v_half;
	float alpha = 0.0;
	if (abs(q.x) < 1.0 && abs(q.y) < 1.0) {
		alpha = disc_alpha * textureLod(disc_tex, q * 0.5 + 0.5, 0.0).a;
	}
	if (v_shape.z > 0.0) {
		if (sw2_cut_ground(v_world, CAMERA_POSITION_WORLD)) {
			discard;
		}
		vec2 p = v_world.xz;
		vec2 u_l = v_frame.xy;
		vec2 d_l = v_frame.zw;
		// Punkt = u * x + d * s  ->  x quer, s zur Kamera hin (0 = Lachenmitte)
		float x0 = (v_rel.x * d_l.y - v_rel.y * d_l.x) * v_shape.w;
		float s0 = (u_l.x * v_rel.y - u_l.y * v_rel.x) * v_shape.w;
		float pool = 1.0 - street_dry(p, true);              // DIESELBE Pfützenmaske wie die Straße
		vec2 grad = street_ripple(p, TIME) * (0.30 + 0.70 * pool);
		if (rain_ripples > 0.01) {
			grad += street_rain_ring(p, TIME) * rain_ripples;
		}
		float hw = v_shape.x;
		float x = abs(x0 + clamp(grad.x * 6.0, -0.5, 0.5));  // Wellen versetzen die Spur seitlich
		float lat = 1.0 - smoothstep(0.5 * hw, 1.5 * hw + 0.2, x);
		float s = s0 + grad.y * 6.0;
		float t = clamp(s / v_shape.y, 0.0, 1.0);
		float lon = smoothstep(-0.5 * v_half.y, 0.3 * v_half.y, s) * (1.0 - t * t) * (1.0 - t * t);
		float px = fwidth(p.x) + fwidth(p.y);
		vec2 to_eye = normalize(CAMERA_POSITION_WORLD.xz - p);
		float fibre = texture(grain_tex, vec2(dot(p, vec2(-to_eye.y, to_eye.x)) / 9.0, dot(p, to_eye) / 180.0)).r;   // Längsfasern ~0,3 x 6 m
		fibre = mix(fibre, 0.5, smoothstep(0.05, 0.12, px));   // fern nur der Mittelton (kein Flimmern)
		float surface = mix(film * (0.4 + 1.2 * fibre), 1.0, smoothstep(0.15, 0.75, pool));
		surface *= clamp(1.0 + 5.0 * dot(grad, to_eye), 0.6, 1.6);  // Wellenkämme und Regenringe funkeln
		alpha += v_shape.z * lat * lon * surface;
	}
	ALBEDO = tint;
	// MAL, nicht gleich: ALPHA startet bei 1 − GeometryInstance3D.transparency. Häuser, die als Gitter/Geist gezeigt werden
	// oder über die Sichtweite ausblenden, nehmen ihre Lache so mit – wie das alte StandardMaterial3D.
	ALPHA *= alpha;
}
