// grass_tuft.gdshader – GRASBÜSCHEL als Sprite (world/grass_sprites.gd): ein Quad je Büschel, das sich um die
// Hochachse zur Kamera dreht (Y-Billboard wie BaseMaterial BILLBOARD_FIXED_Y) und im Wind wiegt. Die Halme zeichnet
// der Shader selbst, keine Textur – alles aus einem Hash der Büschellage:
//   FORM   9 Halme wachsen aus EINEM Fuß in der Mitte und fächern nach oben auf, die äußeren sind kürzer: ein runder
//          Horst statt einer Reihe. Erste Fassung (2026-09-27) hatte 7 dünne Halme nebeneinander auf breitem Quad –
//          aus der Spielkamera lasen sie sich als Lattenzaun, und die Halme (2–12 cm) zerfielen bei halber
//          Renderauflösung in Striche. Jetzt unten ~13 cm breit, oben spitz.
//   FARBE  Fuß im Rasengrün (lawn_surface.gdshader: grass_dark), Spitzen hell; je Halm eine helle und eine dunkle
//          Seite (Licht von links) – das gibt Volumen in der kleinen Palette. Blüten waren probiert und sind raus:
//          Aus der Spielkamera lasen sich die 2-Pixel-Köpfe als weiße Striche, wie ein Bildfehler.
// Licht wie der Boden: Normale nach oben. Eigenleuchten wie der Rasen (self_glow × Farbe), sonst schluckt die
// Nacht-Palette das Grün. Schatten werfen sie nicht (grass_sprites.gd).
// TRANSPARENTER DURCHGANG ohne Tiefe (blend_mix, depth_draw_never), Pixel sind trotzdem hart (discard / ALPHA 1):
// Der Umriss-Post-Process zieht Linien an Tiefensprüngen – mit geschriebener Tiefe umrandete er jeden Halm, und
// die Wiese bekam dunkle Querstreifen. So sieht er die Büschel nicht. Die Reihenfolge innerhalb einer Kachel
// sortiert grass_sprites.gd von hinten nach vorn (Standard-Kamerawinkel).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

#include "res://shaders/underground_cut.gdshaderinc"   // KELLER: Büschel über gezeigtem Untergrund fallen ganz weg

uniform vec3 grass_dark : source_color = vec3(0.05, 0.34, 0.10);
uniform vec3 grass_mid : source_color = vec3(0.10, 0.56, 0.17);
uniform vec3 grass_tip : source_color = vec3(0.46, 0.84, 0.26);
uniform vec3 grass_dry : source_color = vec3(0.55, 0.60, 0.20);
uniform float self_glow = 0.58;
uniform float wind_strength = 0.1;    // Auslenkung der Spitzen in Metern
uniform float wind_speed = 1.6;

varying vec2 origin_xz;
// Fuß des Büschels (Welt): Der Schnitt prüft den FUSS, nicht das Pixel – ein Büschel über der Grube fällt ganz weg,
// statt als halber Halm über dem Loch zu schweben.
varying vec3 foot;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	origin_xz = MODEL_MATRIX[3].xz;
	foot = MODEL_MATRIX[3].xyz;
	// Wind: nur oben (UV.y 0 = oben), Phase aus der Lage – Wellen laufen über die Wiese
	float top = 1.0 - UV.y;
	float gust = sin(TIME * wind_speed + origin_xz.x * 0.35 + origin_xz.y * 0.21)
		+ 0.5 * sin(TIME * wind_speed * 2.3 + origin_xz.y * 0.7);
	VERTEX.x += gust * wind_strength * top * top;
	// Y-Billboard, Maßstab des Büschels bleibt erhalten
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	if (sw2_cut_ground(foot, CAMERA_POSITION_WORLD)) {
		discard;   // KELLER: underground_cut.gdshaderinc
	}
	float x = UV.x;
	float t = 1.0 - UV.y;               // 0 Fuß, 1 oberer Rand
	float seed = hash21(origin_xz * 0.173 + 7.1);
	float hit = 0.0;
	float along = 0.0;                  // Höhe im getroffenen Halm (0 Fuß, 1 Spitze)
	float side = 0.0;                   // -1 linke (helle) bis +1 rechte (dunkle) Halmkante
	float tint = 0.0;
	// Außen zuerst, Mitte zuletzt: die langen mittleren Halme liegen vorn
	for (int k = 0; k < 9; k++) {
		int i = (k % 2 == 0) ? k / 2 : 8 - k / 2;
		float fi = float(i);
		float h1 = hash21(vec2(seed * 31.7 + fi, fi * 3.1 + 1.7));
		float h2 = hash21(vec2(fi * 5.3 + 2.9, seed * 17.3 + fi));
		float u = (fi + 0.5) / 9.0 - 0.5;               // -0.5 … 0.5 von links nach rechts
		float base = 0.5 + u * 0.3;                     // Füße dicht beisammen
		float spread = u * 0.78 + (h1 - 0.5) * 0.16;    // Spitzen fächern auf
		float h = mix(0.55, 1.0, h2) * (1.0 - abs(u) * 0.9);   // außen kürzer: runde Silhouette
		float s = t / h;
		if (s > 1.0) {
			continue;
		}
		float c = base + spread * s * (0.55 + 0.45 * s);   // nach außen gebogen
		float w = mix(0.075, 0.016, s);                 // halbe Breite: unten breit, oben spitz
		float d = x - c;
		if (abs(d) < w) {
			hit = 1.0;
			along = s;
			side = d / w;
			tint = h1;
		}
	}
	if (hit < 0.5) {
		discard;
	}
	vec3 tip = mix(grass_tip, grass_dry, step(0.8, seed) * 0.65);
	vec3 col = mix(grass_dark, mix(grass_mid, tip, smoothstep(0.35, 1.0, along)), smoothstep(0.0, 0.45, along));
	col *= side < -0.15 ? 1.12 : (side > 0.35 ? 0.78 : 0.95);   // Licht von links
	col *= 0.92 + 0.16 * tint;
	ALBEDO = col;
	ALPHA = 1.0;
	ROUGHNESS = 0.9;
	EMISSION = col * self_glow;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
