// skybridge_glass.gdshader – HOLO-GLAS einer Brücke (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2, 2026-10-19):
// Seitenscheiben und Dach der Glasröhre, die niedrige Brüstung des Neondecks (scripts/world/underground/skybridge_kit.gd).
// ADDITIV und ohne Tiefe: Glas darf die Leute auf der Brücke NIE verdecken (40°-Kamera, man blickt durch das Dach) – es
// legt nur einen kühlen Schimmer, Paneelfugen und einen Fresnel-Rand drüber. Das Dach ist halb so dicht wie die Seiten.
// UV: x = Meter längs, y = Höhe (Seiten) bzw. quer (Dach). COLOR.r: 0 Seite, 1 Dach.
// LICHTHOF (Brücken-Sichtprüfung 2026-10-20): COLOR.g 1 = waagrechtes Band neben dem Deck unter der Bordkante (UV y =
// Abstand von der Bordkante, UV2 = (Länge der Hälfte, Hofbreite)) – ein weicher Lichtsaum, der die Brücke von oben vor der
// dunklen Straße absetzt; zur Fassade hin blendet er aus. Seiten und Ränder heller als vorher (aus 30–40 m Kameraabstand
// in halber Auflösung waren 2-cm-Ränder und 7 % Schimmer unsichtbar). NAH an der Kamera (eine 15-m-Brücke liegt bei
// Zoom 36 nur ~8 m unter ihr) füllen die Scheiben das halbe Bild: Dort werden die FLÄCHEN (Schimmer, Fresnel, Hof) bis auf
// NEAR_KEEP gedämpft, Fugen und Ränder bis NEAR_LINES – sonst wusch die Röhre das Bild grün-weiß aus (Sichtprüfung br_0/br_2).
// Fugen nur schwach: Mit den Leuchtrippen alle 2,4 m legten Fugen alle 1,2 m ein dichtes Gitter vor die Leute in der Röhre.
// Kein Schatten, kein Nebel, kein Tiefenschreiben – der Umriss-Post-Process sieht das Glas nicht (wie underground_glass).
// power (Instanz): beim Absturz flackert das Glas mit dem Rahmen aus.
// RUHE-PASS (2026-10-20, Nutzer: „warum leuchten brücken so sehr, weniger“): glass_glow (Faktor auf Schimmer, Fugen, Ränder,
// Fresnel) und halo_glow setzt skybridge_kit („RUHIGE BRÜCKEN“: 0,2 bzw. 0,06) – die Vorgaben hier sind die ALTEN Zahlen,
// weil der Kiosk (underground_kit) denselben Shader ohne diese Parameter nutzt und unverändert bleiben soll.
// VERFALL (2026-11-30, Nutzer: „Brücken … viel zu clean“): Schmutzschlieren und ein Dreckrand unten auf den Seitenscheiben,
//   Staub auf dem Dach (grime.gdshaderinc, Stadtteil × sw2_decay × grime_amount). Additives Glas kann nicht abdunkeln –
//   der Schmutz NIMMT dem Schimmer Licht weg, die Scheibe wirkt fleckig und trüb.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/grime.gdshaderinc"

instance uniform vec4 accent : source_color = vec4(0.0, 0.85, 1.0, 1.0);
instance uniform float power = 1.0;
uniform float glass_glow = 1.0;   // Faktor auf SIDE/ROOF/SEAM/RIM/FRESNEL (Brücke 0,2)
uniform float halo_glow = 0.3;    // Lichthof an der Bordkante, fällt quadratisch nach außen ab (Brücke 0,06)
uniform float grime_amount = 1.0; // Verfall (Brücke: Config.BRIDGE_GRIME; Kiosk: Vorgabe)

const float SIDE_GLOW = 0.1;      // Grundschimmer der Seitenscheiben
const float ROOF_GLOW = 0.045;    // Dach: halb so dicht – darunter laufen die Leute
const float SEAM_GLOW = 0.4;      // Paneelfugen alle 1,2 m
const float RIM_GLOW = 1.6;       // Unter- und Oberkante der Seitenscheiben
const float RIM_W = 0.045;
const float FRESNEL_GLOW = 0.32;
const float HALO_END = 0.9;       // so weit (m) vor der Fassade blendet der Hof aus
const vec2 NEAR_RANGE = vec2(9.0, 26.0);   // Kameraabstand (m): darunter gedämpft, darüber volle Flächen
const float NEAR_KEEP = 0.3;
const float NEAR_LINES = 0.55;

varying vec3 world_pos;
varying vec3 world_n;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float sg_line(float x, float c, float w, float fx) {
	float ww = max(w, fx);
	return (1.0 - step(ww, abs(x - c))) * (w / ww);
}

void fragment() {
	vec2 uv = UV;
	float near_s = smoothstep(NEAR_RANGE.x, NEAR_RANGE.y, length(CAMERA_POSITION_WORLD - world_pos));
	float near_k = mix(NEAR_KEEP, 1.0, near_s);
	// VERFALL (Kopf) – Abtastungen unverzweigt
	float g_k = clamp(gr_zone(world_pos.xz) * grime_amount, 0.0, 1.5);
	vec3 g_side = gr_tex(vec2(world_pos.x + world_pos.z, world_pos.y * 2.2), 3.1);
	vec3 g_roof = gr_tex(world_pos.xz, 2.6);
	if (COLOR.g > 0.5) {
		// LICHTHOF neben dem Deck
		float t = clamp(uv.y / max(UV2.y, 0.1), 0.0, 1.0);
		float fall = (1.0 - t) * (1.0 - t);
		float ends = smoothstep(0.0, HALO_END, UV2.x - uv.x);
		ALBEDO = mix(accent.rgb, vec3(0.85, 0.95, 1.0), 0.2) * halo_glow * fall * ends * near_k * power;
	} else {
		float fu = max(fwidth(uv.x), 0.0005);
		float fv = max(fwidth(uv.y), 0.0005);
		float roof = step(0.5, COLOR.r);
		vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
		float fres = pow(1.0 - abs(dot(view, world_n)), 3.0);
		float seam = sg_line(fract(uv.x / 1.2) * 1.2, 0.0, 0.02, fu) + sg_line(fract(uv.x / 1.2) * 1.2, 1.2, 0.02, fu);
		// Seiten: helle Leiste an Unter- und Oberkante (UV2.y = Scheibenhöhe), schräger Lichtstreif, der langsam wandert
		float rim = (sg_line(uv.y, RIM_W, RIM_W, fv) + sg_line(uv.y, UV2.y - RIM_W, RIM_W, fv)) * (1.0 - roof);
		float streak = smoothstep(0.75, 1.0, fract((uv.x + uv.y * 0.6) * 0.18 - TIME * 0.03)) * 0.5;
		float area = mix(SIDE_GLOW, ROOF_GLOW, roof) * (1.0 + streak) + fres * FRESNEL_GLOW * (1.0 - roof * 0.6);
		// Schlieren (Seiten) bzw. Staubwolken (Dach) und ein Dreckrand unten an den Seitenscheiben (0 .. 0,5 m)
		float smear = smoothstep(0.35, 0.85, mix(g_side.x, g_roof.x, roof));
		float sill = (1.0 - roof) * (1.0 - smoothstep(0.05, 0.25 + 0.3 * g_side.y, uv.y));
		float dirt = clamp((smear * 0.75 + sill) * g_k, 0.0, 0.85);
		area *= 1.0 - dirt;
		float glow = area * near_k + (seam * SEAM_GLOW + rim * RIM_GLOW * (1.0 - 0.6 * dirt)) * mix(NEAR_LINES, 1.0, near_s);
		ALBEDO = mix(accent.rgb, vec3(0.8, 0.95, 1.0), 0.25) * glow * glass_glow * power;
	}
}
