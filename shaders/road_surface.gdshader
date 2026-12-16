// road_surface.gdshader – FAHRBAHN der gezeichneten (Freiform-)Straßen: derselbe Look wie street_surface.gdshader
// (körniger Asphalt, Pfützen, Rinnstein, weiße gestrichelte Randlinien, gelbe Doppelstriche, neongrüne Zebrastreifen,
// Radspuren, Teerflicken, Nässe), aber die Markierungen kommen aus VERTEX-ATTRIBUTEN statt aus dem 66-m-Raster –
// die Straße darf krumm sein, schräg, und an beliebigen Kreuzungen enden. Die Geometrie baut road_mesher.gd.
//
// VERTEX-VERTRAG (road_mesher.gd schreibt genau das; ein Mesh ohne Attribute liest Nullen = schlichter Asphalt):
//   UV      = (u quer in m, 0 = Mittellinie, + = rechts in Fahrtrichtung a->b; v = Bogenlänge der Mittellinie in m)
//   UV2     = (Abstand zum Bordstein in m; along = Bogenlänge der EIGENEN Spalte in m, auf der CPU gemessen)
//             ABWEICHUNG vom Plan (dort UV2.y = Krümmung, along = v·(1 − u·κ)): Diese Näherung springt am Kurven-
//             anfang um v·u·κ (bei v = 200 m gut 30 m Strichphase) – das gäbe einen Schmierstreifen dichter Striche.
//             Die echte Bogenlänge je Spalte ist exakt und kostet nichts im Shader.
//             ABER (Nutzer 2026-09-30: „in den Kurven sind die Mittelstreifen krumm“): along je Spalte SCHERT quer zur
//             Straße um u·θ (θ = seit Bandanfang gedrehter Winkel; gemessen s = −θ exakt). Aus dem gelben „0“-Kasten
//             wurde nach 90° eine Raute, nach einer Kehre eine Nadel – und das blieb bis zur nächsten Kreuzung stehen.
//             Darum: FLÄCHIGE Markierungen (Doppelstrich, Teerflicken) takten nach v (in einer Mesh-Zeile für alle
//             Spalten gleich), DÜNNE Linien nach ihrer eigenen Linienmitte u0: v + u0·(along − v)/u. Exakt, weil
//             along == v in der Mittelspalte (u = 0) und die Linien im Viereck [0, hw − Rinne] liegen. Ändert der
//             Mesher Spalten oder die Bedeutung von UV2.y, muss das hier nachgezogen werden.
//   CUSTOM0 = (hw, v_mouth_a, v_mouth_b, flags)            je Stück konstant -> varying flat
//   CUSTOM1 = (seed01, lanes_fwd, lanes_bwd, lane_w)       je Stück konstant -> varying flat
//   flags: 1 Zebra an Ende a, 2 Zebra an Ende b, 4 Einbahn, 8 ohne Markierung, 16 Kreuzung/Wendekopf, 32 Parkfläche
//
// MÜNDUNGEN: to_mouth = Abstand (entlang v) zur nächsten Kreuzungsmündung. Radspuren und Linien laufen dort IMMER aus;
// das Neonband erscheint NUR mit dem Zebra-Flag, bei to_mouth 1,15..3,85 – dieselben Maße wie im Raster (hw+1..hw+4
// von der Straßenmitte der Querstraße). Mittelblock-Zebras: der Mesher teilt die Straße dort in zwei Stücke mit
// eigenen (virtuellen) Mündungen 2,5 m hinter dem Schnitt, das Band liegt dann symmetrisch um den Schnitt.
// Kreuzungen und Wendeköpfe (Flag 16) zeigen nur den Rinnstein – wie die freien Kreuzungsquadrate im Raster.
// hw > 0 ist das Tor für alles außer dem Grundasphalt.
//
// VORSCHAU (Editor, freeform_materials.preview): view_pull zieht die Punkte entlang des Sehstrahls zur Kamera –
// ein Tiefen-Bias ohne Bildversatz, damit der 3 cm angehobene Vorschau-Streifen auch bei Zoom 70 nie mit der
// fertigen Straße darunter flimmert; preview_tint färbt ihn leicht kühl ein.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft (wie street_surface)

#include "res://shaders/street_common.gdshaderinc"
#include "res://shaders/grime.gdshaderinc"   // VERFALL: Dreck, Risse, Öl, Flicken, Müll (sw2_decay)
#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Schnitt in den Boden über gezeigtem Untergrund

uniform vec3 asphalt_color : source_color = vec3(0.15, 0.15, 0.16);
uniform vec3 gutter_color : source_color = vec3(0.3, 0.3, 0.31);
uniform vec3 center_line_color : source_color = vec3(1.0, 0.7, 0.1);
uniform vec3 edge_line_color : source_color = vec3(0.86, 0.88, 0.92);
uniform vec3 crosswalk_color : source_color = vec3(0.3, 1.0, 0.35);
uniform float marking_glow = 2.2;
uniform float track_strength = 1.0;       // Radspuren: 0 = aus, 1 = voll
uniform float patch_strength = 1.0;       // Teerflicken: 0 = aus, 1 = voll
uniform float view_pull = 0.0;            // Vorschau: Meter entlang des Sehstrahls zur Kamera (0 = aus)
uniform float preview_tint = 0.0;         // Vorschau: kühle Tönung 0..1

// Zebra-Maße relativ zur Mündung (Config.CROSSWALK_OFFSET 1, CROSSWALK_WIDTH 3 – wie street_surface)
const float CROSS_FROM = 1.0;
const float CROSS_TO = 4.0;
const float STOP_GAP = 0.55;             // Haltelinie: so weit hinter dem Zebrastreifen (ohne Zebra: hinter der Mündung)
const float STOP_W = 0.4;                // Breite der Haltelinie
const float GUIDE_DASH = 1.1;
const float BOX_LINE = 0.12;      // Box in der Kreuzungsmitte: Rahmenbreite
const float BOX_HATCH = 3.6;     // Abstand der Schraffurlinien (45° im Achsenkreuz der beiden Straßen)
const float BOX_HATCH_W = 0.09;            // Leitlinie durch die Kreuzung: Takt wie die Randlinie (0,6 Strich, 0,5 Lücke)
const float GUTTER = 0.45;               // Rinnstein: Abstand zum Bordstein < 0,45 m (im Raster a > hw − 0,45)

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 lat_v;             // x = u quer, y = v Bogenlänge der Mittellinie
varying vec2 curb_along;        // x = Abstand zum Bordstein, y = along (Strichphase)
varying flat vec4 piece;        // hw, v_mouth_a, v_mouth_b, flags
varying flat vec4 lane_info;    // seed01, lanes_fwd, lanes_bwd, lane_w

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lat_v = UV;
	curb_along = UV2;
	piece = CUSTOM0;
	lane_info = CUSTOM1;
	if (view_pull > 0.0) {
		// entlang des Sehstrahls verschieben: gleiche Bildposition, nur näher an der Kamera (Tiefen-Bias)
		vec3 cam_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		VERTEX += normalize(cam_local - VERTEX) * view_pull;
	}
}

void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: Boden über gezeigtem Untergrund aufgeschnitten (underground_cut.gdshaderinc)
	}
	vec2 p = world_pos.xz;
	// Stadtteil-Karte C: Stil (Belag und Farben der Markierungen) und Zustand der Fahrbahn (arm = verblasst, dunkel)
	vec4 style_c = gr_style_c(p);
	int rsid = sw2_decay > 0.001 ? gr_style_of(style_c) : 0;
	float road_k = gr_road_k(style_c);
	float glow_k = clamp(road_k, 0.0, 1.35);
	float road_px = fwidth(p.x) + fwidth(p.y);
	vec2 gr = street_grain(p);
	float grain = gr.x;
	float grain_fine = gr.y;
	float dry = street_dry(p, true);
	float track = 0.0;
	vec3 emission = vec3(0.0);
	float specular = 0.5;

	// Körniger Asphalt; Pfützen dunkler und glatt (spiegeln) – wörtlich wie im Raster
	vec3 albedo = asphalt_color * (0.45 + 0.8 * grain + 0.45 * grain_fine);
	albedo *= mix(0.55, 1.0, dry);
	float roughness = mix(0.05, 0.85, dry);
	gr_road_base(rsid, p, 1.0 - smoothstep(0.08, 0.25, road_px), albedo, roughness);   // Belag je Stadtteil (Kopfstein, Schotter, Beton …)

	float hw = piece.x;
	if (hw > 0.0) {
		int flags = int(piece.w + 0.5);
		float u = lat_v.x;
		float v = lat_v.y;
		float a = abs(u);
		float curb = curb_along.x;
		float along = curb_along.y;
		bool junction = (flags & 16) != 0;
		if ((flags & 128) != 0) {
			// Box in der Kreuzungsmitte (road_mesher._box): u/v = Abstand zur Achse von Straße 1/2, Halbmaße in
			// lane_info.y/z; gelber Rahmen und Kreuzschraffur, abgefahren wie die übrigen Markierungen
			float worn_b = step(mix(0.9, 0.4, clamp(road_k, 0.0, 1.0)), grain_fine) * 0.55;   // dezent (Nutzer: „nicht so krass“)
			float edge = min(lane_info.y - abs(u), lane_info.z - abs(v));
			float hw_h = BOX_HATCH_W * 0.7071;   // halbe Linienbreite senkrecht = Abstand in (u ± v) / √2
			float h1 = abs(fract((u + v) / BOX_HATCH + 0.5) - 0.5) * BOX_HATCH;
			float h2 = abs(fract((u - v) / BOX_HATCH + 0.5) - 0.5) * BOX_HATCH;
			if (edge > 0.0 && (edge < BOX_LINE || min(h1, h2) < hw_h)) {
				vec3 yel = gr_marking(rsid, 0, center_line_color);
				albedo = mix(albedo, yel * 0.8, worn_b);
				emission = yel * 0.12 * worn_b * glow_k;
				roughness = 0.45;
			}
		} else if ((flags & 64) != 0) {
			// Leitlinie durch die Kreuzung: eigener 0,12-m-Streifen knapp über dem Kreuzungsasphalt, v = Meter entlang
			float worn_g = step(mix(0.80, 0.18, clamp(road_k, 0.0, 1.0)), grain_fine);
			if (fract(v / GUIDE_DASH) < 0.55) {
				albedo = mix(albedo, gr_marking(rsid, 1, edge_line_color), worn_g);
				emission = gr_marking(rsid, 1, edge_line_color) * 0.45 * worn_g * glow_k;
				roughness = 0.5;
			}
		} else if (!junction) {
			bool marks = (flags & (8 | 32)) == 0;
			bool oneway = (flags & 4) != 0;
			float to_a = v - piece.y;
			float to_b = piece.z - v;
			float to_mouth = min(to_a, to_b);
			bool cross_here = (to_a <= to_b) ? ((flags & 1) != 0) : ((flags & 2) != 0);
			float worn = step(mix(0.80, 0.18, clamp(road_k, 0.0, 1.0)), grain_fine);  // abgefahrene Stellen; in armen Vierteln fast alles
			// Spuren: Vorwärtsspuren (a->b) rechts (u > 0), die Trennung liegt bei u_div
			float lane_w = max(lane_info.w, 0.5);
			float u_div = (lane_info.z - lane_info.y) * 0.5 * lane_w;
			float t = abs(u - u_div);                        // Abstand zur Trennlinie
			float lanes_side = (u >= u_div) ? lane_info.y : lane_info.z;
			float k = clamp(floor(t / lane_w), 0.0, max(lanes_side - 1.0, 0.0));
			float c = (k + 0.5) * lane_w;                     // Mitte der eigenen Spur

			// Polierte Radspuren bei Spurmitte −0,7 / +0,45 (eine Spur je Richtung: 0,8 und 1,95 wie im Raster);
			// vor jeder Mündung laufen sie aus, auch ohne Zebra.
			track = max(1.0 - smoothstep(0.18, 0.26, abs(t - (c - 0.7))), 1.0 - smoothstep(0.18, 0.26, abs(t - (c + 0.45))));
			track *= track_strength * smoothstep(CROSS_TO - 0.15, CROSS_TO + 0.5, to_mouth);
			if (track > 0.001) {
				vec3 polished = asphalt_color * (0.45 + 0.8 * grain + 0.18 * grain_fine) * 0.85 * mix(0.55, 1.0, dry);
				albedo = mix(albedo, polished, track);
				roughness -= 0.12 * track * dry;
			}

			// Teerflicken: Zellen entlang der Fahrtrichtung, Muster je Straße aus ihrem Seed
			// (nach v, nicht along: along je Spalte schert die Flicken in Kurven – siehe Kopf)
			vec2 tp = street_patch(vec2(v, u + hw), vec2(floor(lane_info.x * 4096.0) * 0.113, 17.0));
			float patched = tp.x * patch_strength;
			if (patched > 0.001) {
				vec3 tar = asphalt_color * (tp.y + 0.35 * grain) * mix(0.55, 1.0, dry);
				albedo = mix(albedo, tar, patched * 0.9);
				roughness = mix(roughness, 0.65, patched * dry);
			}

			// Rinnstein entlang der Bordsteine, dunkle Rinne direkt an der Kante
			if (curb < GUTTER) {
				albedo = gutter_color * (0.7 + 0.5 * grain) * mix(0.7, 1.0, dry);
				albedo *= 1.0 - step(curb, 0.08) * 0.5;
				roughness = mix(0.2, 0.8, dry);
			}

			if (marks && cross_here && to_mouth > CROSS_FROM + 0.15 && to_mouth < CROSS_TO - 0.15 && a < hw - 0.15) {
				// Neongrüne Zebrastreifen: Balken in Fahrtrichtung, heller Kern
				float s = fract((u + hw) / 0.6);
				if (s > 0.12 && s < 0.62) {
					float core = 1.0 - abs(s - 0.37) / 0.25;
					vec3 stripe = mix(gr_marking(rsid, 2, crosswalk_color), vec3(0.85, 1.0, 0.85), step(0.6, core));
					albedo = stripe * 0.6;
					emission = stripe * marking_glow * (0.75 + 0.25 * core) * worn * glow_k;
					roughness = 0.5;
				}
			} else if (marks && to_mouth > CROSS_TO + 0.6) {
				// Scherung der Spalten-Bogenlänge je Meter quer (along − v = u·shear, siehe Kopf); nahe der Mitte 0
				float shear = (a > 0.5) ? (along - v) / u : 0.0;
				// Weiße gestrichelte Randlinien, 0,72 m vor dem Bordstein – Phase an der Linienmitte, sonst enden die
				// Striche in Kurven spitz und schräg
				float u_edge = sign(u) * (hw - 0.72);
				if (abs(curb - 0.72) < 0.06 && fract((v + u_edge * shear) / 1.1) < 0.55) {
					albedo = mix(albedo, gr_marking(rsid, 1, edge_line_color), worn);
					emission = gr_marking(rsid, 1, edge_line_color) * 0.45 * worn * glow_k;
					roughness = 0.5;
				}
				// Mehrspurig: weiße Striche zwischen gleichgerichteten Spuren
				float kk = floor(t / lane_w + 0.5);
				float u_lane = u_div + sign(u - u_div) * kk * lane_w;
				if (kk >= 1.0 && kk < lanes_side && abs(t - kk * lane_w) < 0.06 && fract((v + u_lane * shear) / 3.0) < 0.5) {
					albedo = mix(albedo, gr_marking(rsid, 1, edge_line_color), worn);
					emission = gr_marking(rsid, 1, edge_line_color) * 0.45 * worn * glow_k;
					roughness = 0.5;
				}
				// Gelbe Doppelstriche: zwei Balken, an beiden Enden verbunden (nicht auf Einbahnstraßen)
				if (!oneway) {
					float period = 2.4;
					float dash_length = 1.2;
					// Beide Balken und die Kappen in EINER Phase: nach v (Mittellinie) bzw. an der versetzten
					// Trennlinie v + u_div·shear – unter 0,75 m Versatz reicht v (der Schutz a > 0,5 griffe sonst mitten
					// im 0,44-m-Kasten und die Phase spränge)
					float line_along = (abs(u_div) < 0.75) ? v : v + u_div * shear;
					float local_along = fract(line_along / period) * period;
					float ad = abs(u - u_div);
					if (local_along < dash_length && ad < 0.22) {
						bool bar = ad > 0.11;
						bool cap = local_along < 0.1 || local_along > dash_length - 0.1;
						if (bar || cap) {
							albedo = gr_marking(rsid, 0, center_line_color) * 0.8;
							emission = gr_marking(rsid, 0, center_line_color) * marking_glow * worn * glow_k;
							roughness = 0.4;
						}
					}
				}
			}
			// Haltelinie quer über die ANKOMMENDEN Spuren vor jeder echten Mündung (Kreuzung oder Mittelblock-Zebra):
			// an Mündung b fahren die Vorwärtsspuren (u > u_div) hinein, an Mündung a die Rückwärtsspuren
			bool at_b = to_b < to_a;
			bool real_mouth = at_b ? (piece.z < 1.0e5) : (piece.y > -1.0e5);
			if (marks && real_mouth) {
				float s0 = cross_here ? CROSS_TO + STOP_GAP : STOP_GAP;
				bool incoming = at_b ? (u >= u_div && lane_info.y > 0.5) : (u <= u_div && lane_info.z > 0.5);
				if (incoming && to_mouth > s0 && to_mouth < s0 + STOP_W && curb > GUTTER + 0.15) {
					albedo = mix(albedo, gr_marking(rsid, 1, edge_line_color), worn);
					emission = gr_marking(rsid, 1, edge_line_color) * 0.45 * worn * glow_k;
					roughness = 0.5;
				}
			}
		} else if (curb < GUTTER) {
			// Kreuzung / Wendekopf: nur der Rinnstein entlang der Bordsteinketten
			albedo = gutter_color * (0.7 + 0.5 * grain) * mix(0.7, 1.0, dry);
			albedo *= 1.0 - step(curb, 0.08) * 0.5;
			roughness = mix(0.2, 0.8, dry);
		}
	}

	// VERFALL der Fahrbahn (siehe street_surface): über den Markierungen, Neonmarkierung leuchtet durch Dreck schwächer
	{
		vec3 before = albedo;
		vec3 style_glow = vec3(0.0);   // Leuchtanteile der Stadtteil-Optik (Glitzer, Ölschimmer): nicht mit abdunkeln
		gr_asphalt(p, 1.0 - smoothstep(0.1, 1.6, curb_along.x), albedo, roughness, style_glow);
		emission = emission * mix(1.0, clamp(dot(albedo, vec3(1.0)) / max(dot(before, vec3(1.0)), 0.001), 0.0, 1.0), 0.85) + style_glow;
	}

	vec3 shaped;
	vec3 gloss;        // LICHTSPUREN (street_gloss.gdshaderinc)
	vec2 gloss_grad;
	if (street_wet(p, dry, track, 1.0, world_normal, road_px, albedo, roughness, specular, shaped, gloss, gloss_grad)) {
		NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);
	}
	gloss_k = gloss;
	gloss_n = street_gloss_normal(world_normal, gloss_grad, VIEW_MATRIX);
	if (preview_tint > 0.0) {
		// Vorschau: kühl getönt und leicht selbstleuchtend, damit der Strich vor der fertigen Straße lesbar bleibt
		albedo = mix(albedo, albedo * vec3(0.7, 1.0, 1.25), preview_tint);
		emission += vec3(0.05, 0.16, 0.22) * preview_tint;
	}

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission;
}

#include "res://shaders/street_gloss_light.gdshaderinc"   // light(): Lichtspuren auf nassem Belag
