// hair_strands.gdshader – Starres Haar mit Strähnen (Haube, Bob, Mähne, lange Haare, Pferdeschwanz, Kurzhaar). Ersetzt für
// Haare das Figurenmaterial character() (material_library.hair): Albedo und Eigenleuchten (Albedo × CHARACTER_GLOW) und
// Randlicht sind dieselben, nur dass die Helligkeit je Strähne schwankt und die Spitzen der hängenden Teile ausfransen.
// Das Muster steht in hair_strands.gdshaderinc (gemeinsam mit dem weichen Haarstoff, soft_cloth.gdshader).
//
// Die Figuren-Meshes haben keine UVs: Winkel und Höhe kommen aus den OBJEKT-Koordinaten (um den Kopfmittelpunkt, wie die
// Haarnetze in figure_meshes.gd gebaut sind). Beim Pferdeschwanz liegt die Achse nicht im Kopf, sondern im Zopf (axis).
shader_type spatial;

#include "res://shaders/hair_strands.gdshaderinc"

uniform vec4 hair_color : source_color = vec4(0.3, 0.2, 0.1, 1.0);   // aufgehellte Albedo wie bei character()
uniform float roughness = 0.8;
uniform float glow = 0.5;                  // Config.CHARACTER_GLOW
uniform float strands = 22.0;              // Strähnen je Umlauf um die Achse
uniform vec2 tips = vec2(0.0, 0.0);        // Höhe (Netzkoordinaten) von Ansatz und Spitze; gleich = keine ausgefransten Spitzen
uniform vec2 axis = vec2(0.0, 0.0);        // Achse des Musters (x, z) in Netzkoordinaten

varying vec3 obj;

void vertex() {
	obj = VERTEX;
}

void fragment() {
	float ang01 = fract(atan(obj.x - axis.x, -(obj.z - axis.y)) / 6.2831853);
	bool has_tips = abs(tips.x - tips.y) > 0.0001;
	float ynorm = has_tips ? clamp((tips.x - obj.y) / (tips.x - tips.y), 0.0, 1.0) : 0.0;
	vec3 look = hair_look(ang01, ynorm, strands, has_tips);
	if (look.z < 0.5) {
		discard;
	}
	ALBEDO = hair_color.rgb * look.x;
	ROUGHNESS = clamp(roughness * mix(1.1, 0.62, look.y), 0.05, 1.0);
	METALLIC = 0.0;
	EMISSION = ALBEDO * glow;
	RIM = 0.7;
	RIM_TINT = 0.4;
}
