// md_figure_body.gdshaderinc – Körper einer Figur, die der Molecular Dissolver gerade auflöst. Bildet die
// Figuren-Materialien nach (material_library: character(), camo(), emissive()) – Farbe, Rauheit, Metall,
// Eigenleuchten, Randlicht, Flecktarn triplanar in OBJEKT-Koordinaten –, damit die Figur bis zur Front genau so
// aussieht wie vorher, und löst sie dann auf (md_dissolve.gdshaderinc). Warum nachgebaut: Den generierten Shader
// eines StandardMaterial3D kann ein Skript in Godot 4.7 nicht auslesen (get_shader_rid ist nicht freigegeben).
// Werte kopiert scripts/effects/dissolve_fx.gd aus dem Material der Figur. Eingebunden von md_figure.gdshader
// (einseitig) und md_figure_2s.gdshader (beidseitig: Mantel, Kragen, Kapuze).
//
// Toon-Licht: Config.TOON_DIFFUSE und TOON_SPECULAR stehen auf false – die Figuren benutzen also das normale
// Burley/Schlick-GGX-Licht, genau wie hier. Wer dort umschaltet, muss die render_mode hier mitziehen.

#include "res://shaders/md_dissolve.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform float triplanar_sharpness = 4.0;
uniform vec3 uv1_scale = vec3(1.0);
uniform float roughness = 0.75;
uniform float metallic = 0.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform bool emission_from_texture = false;
uniform float rim = 0.0;
uniform float rim_tint = 0.0;

varying vec3 tri_pos;
varying vec3 tri_weights;

void vertex() {
	// wie der generierte Code von StandardMaterial3D (uv1_triplanar, Objektraum)
	tri_weights = pow(abs(NORMAL), vec3(triplanar_sharpness));
	tri_weights /= dot(tri_weights, vec3(1.0));
	tri_pos = VERTEX * uv1_scale * vec3(1.0, -1.0, 1.0);
}

vec4 md_triplanar(vec3 weights, vec3 pos) {
	vec4 samp = texture(texture_albedo, pos.xy) * weights.z;
	samp += texture(texture_albedo, pos.xz) * weights.y;
	samp += texture(texture_albedo, pos.zy * vec2(-1.0, 1.0)) * weights.x;
	return samp;
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 md = md_dissolve(w);
	if (md.x > 0.5) {
		discard;
	}
	vec3 tex = use_texture ? md_triplanar(tri_weights, tri_pos).rgb : vec3(1.0);
	ALBEDO = albedo.rgb * tex;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.5;
	RIM = rim;
	RIM_TINT = rim_tint;
	vec3 em = emission * emission_energy;
	if (emission_from_texture) {
		em *= tex;
	}
	EMISSION = em + md.yzw;
}
