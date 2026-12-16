// soft_cloth.gdshader – Stoff des weichen Mantels bzw. Capes (scripts/characters/soft_coat.gd, SoftBody3D).
//
// ZWEI AUFGABEN:
//  1. KÖRPER NICHT DURCHSTOSSEN (Mantel: Beine, Haare: Rücken, Schultern, Hals): Der Soft-Body kollidiert nicht mit den Beinen (bewegte Kollisionskörper machen Jolts
//     Stoff unruhig, gemessen Kantenstreckung 2-5, siehe soft_coat.gd). Darum schiebt dieser Shader jeden Stoffpunkt
//     beim Zeichnen aus den Beinsegmenten heraus (Kapseln aus Hüfte-Knie und Knie-Knöchel, soft_coat setzt sie jedes
//     Bild neu aus der Haltung der Figur). Der Stoff legt sich damit sichtbar um die Beine, ohne dass die Physik etwas
//     davon weiß – kostet nur Grafikkarte. Der Knoten steht auf Identität (top_level), VERTEX ist also schon Weltlage.
//     RICHTUNG: Der Stoff sackt beim Laufen nach innen zusammen (die Röhre hat kein Formgedächtnis), die Beine stehen dann
//     VOR dem Stoff. Kürzester Weg aus dem Bein hieße darum zur Beinachse hin – falsch. Jeder Punkt wird stattdessen nach
//     AUSSEN geschoben, in Richtung seiner Stelle am Mantel (Winkel aus der Texturkoordinate u: 0 = vorn, 0,25 = rechts,
//     0,5 = hinten, 0,75 = links; body_basis dreht sie in die Welt): durch das Bein hindurch auf dessen Außenseite.
//  2. WIE character(): Das Figurenmaterial (material_library.character) ist ein StandardMaterial3D mit Albedo, Eigenleuchten
//     = Albedo × CHARACTER_GLOW und Randlicht. Hier dasselbe, nur dass Albedo UND Eigenleuchten aus einer Textur mit zwei
//     Texeln kommen (oben Rumpffarbe, unten Rockfarbe, coat_mesh setzt v = 0,25 / 0,75). Die unsichtbaren Überspring-
//     Dreiecke des Netzes (Vertex-Alpha 0) fallen per discard weg – in Farb- UND Schattenpass.
shader_type spatial;
render_mode cull_disabled;   // zweiseitig; die Engine dreht die Normale der Rückseite selbst (DO_SIDE_CHECK)

#include "res://shaders/hair_strands.gdshaderinc"

uniform bool hair = false;               // Haarmodus: Strähnenmuster statt Farbtextur (hair_strands.gdshaderinc)
uniform vec4 hair_color : source_color = vec4(0.3, 0.2, 0.1, 1.0);
uniform float strands = 22.0;
uniform sampler2D cloth_tex : source_color, filter_nearest, repeat_disable;
uniform float roughness = 0.75;
uniform float glow = 0.5;          // Config.CHARACTER_GLOW
uniform float rim_amount = 0.7;
uniform float rim_tint_amount = 0.4;
uniform float margin = 0.012;      // Abstand des Stoffs zur Beinoberfläche (m)
// Körpersegmente in Weltkoordinaten: je Segment zwei Vektoren (Anfang.xyz, Radius am Anfang) und (Ende.xyz, Radius am Ende).
// Mantel: Oberschenkel links, Unterschenkel links, Oberschenkel rechts, Unterschenkel rechts. Haare: Rücken, Schultern, Hals.
// Radius 0 = aus.
uniform vec4 caps[8];
uniform mat3 body_basis;   // Drehung der Figur (Blick nach -Z) in die Welt
uniform vec2 arc = vec2(0.0, 6.2831853);   // Winkelbereich des Netzes (rad, 0 = vorn): u = 0 -> arc.x, u = 1 -> arc.y

void vertex() {
	vec3 p = VERTEX;
	// Außenrichtung dieses Punkts (waagerecht): seine Stelle am Mantel, in Weltrichtung
	float ang = mix(arc.x, arc.y, UV.x);
	vec3 outward = normalize(body_basis * vec3(sin(ang), 0.0, -cos(ang)));
	// zweimal: Wer aus einem Bein geschoben wird, kann im anderen landen (zwischen den Beinen)
	for (int pass = 0; pass < 2; pass++) {
		for (int i = 0; i < 4; i++) {
			vec4 a = caps[i * 2];
			vec4 b = caps[i * 2 + 1];
			if (a.w <= 0.0) {
				continue;
			}
			vec3 ab = b.xyz - a.xyz;
			float t = clamp(dot(p - a.xyz, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0);
			vec3 c = a.xyz + ab * t;
			float r = mix(a.w, b.w, t) + margin;
			vec3 d = p - c;
			float l2 = dot(d, d);
			if (l2 < r * r) {
				// Austritt eines Strahls von p entlang "outward" aus der Kugel um c: p + outward * s mit |d + outward * s| = r
				float bd = dot(d, outward);
				float s = -bd + sqrt(max(bd * bd - l2 + r * r, 0.0));
				p += outward * s;
			}
		}
	}
	VERTEX = p;
}

void fragment() {
	if (COLOR.a < 0.5) {
		discard;   // Überspring-Dreieck (Biegesteifigkeit der Simulation), nie sichtbar
	}
	if (hair) {
		// dasselbe Muster wie das starre Haar: Winkel aus der Lage im Bogen (u), Höhe aus der Reihe (v: 0 Ansatz, 1 Spitze)
		float ang01 = fract(mix(arc.x, arc.y, UV.x) / 6.2831853);
		vec3 look = hair_look(ang01, UV.y, strands, true);
		if (look.z < 0.5) {
			discard;
		}
		ALBEDO = hair_color.rgb * look.x;
		ROUGHNESS = clamp(roughness * mix(1.1, 0.62, look.y), 0.05, 1.0);
	} else {
		ALBEDO = texture(cloth_tex, UV).rgb;
		ROUGHNESS = roughness;
	}
	METALLIC = 0.0;
	EMISSION = ALBEDO * glow;
	RIM = rim_amount;
	RIM_TINT = rim_tint_amount;
}
