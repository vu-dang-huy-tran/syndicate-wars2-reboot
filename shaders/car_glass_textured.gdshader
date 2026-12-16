// car_glass_textured.gdshader – Scheiben und Chrom der SW-Fahrzeugmodelle (vehicle_builder, Flächenklasse "shiny" =
// im Original Flächen mit Umgebungsspiegelung, GFlags 0x80). Wie car_glass.gdshader: glatt, spiegelt die Neon-Stadt
// (neon_reflection), die Spiegelung wandert beim Fahren über die Scheibe – nur kommt die Grundfarbe aus dem SW-Atlas
// statt aus einer Tönung. Dunkle Texel (Glas) spiegeln voll, helle lackierte Flächen schwächer.
// NÄSSE (car_wet.gdshaderinc, Regennacht Teil 3, Config.WET_CARS): Rinnsale an steilen Flächen, Perlen auf flachen – jeder
// Tropfen spiegelt ein anderes Stück der Neon-Stadt. Spiegelung nass je Bildpunkt gedeckelt. Trocken wie vorher.
shader_type spatial;
render_mode cull_back, specular_toon;

#include "res://shaders/neon_reflection.gdshaderinc"
#include "res://shaders/car_wet.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform float reflection_strength = 1.4;
// Eigenleuchten aus der Textur wie bei der Karosserie (vehicle_builder.VEHICLE_GLOW)
uniform float glow = 0.5;

// Tropfen als Linse wie in car_glass_clear: kühle Sichel am kameraabgewandten Rand, hellere Albedo (fängt Laternenlicht)
const vec3 WET_GLINT = vec3(0.55, 0.68, 0.80);
const vec3 WET_DROP_ALBEDO = vec3(0.50, 0.56, 0.64);
const float WET_RIM_DARK = 0.55;                // dunkler Rand des Tropfens
const float WET_SPARK = 1.4;                    // Einschlag eines Regentropfens: die Perle blitzt kurz auf
const float WET_REFL_CAP = 1.55;                // Spiegelung nass je Bildpunkt gedeckelt (Glow-Schwelle 1,6)
// FERNBILD (car_wet.gdshaderinc, film): stehendes Wasser auf Rauchglasdach und Chrom – dunkler, spiegelt kräftiger
const float WET_SHEET_DARK = 0.30;
const float WET_SHEET_REFL = 1.2;

varying vec3 local_pos;
varying vec3 local_nrm;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
}

void fragment() {
	vec3 tex = texture(atlas, UV).rgb;
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// NÄSSE: nur hinter dem Uniform-if – trocken wie vorher
	float wet = clamp(sw2_wet.x * sw2_wet.w, 0.0, 1.0);
	float drop = 0.0;
	float drop_rim = 0.0;
	float wet_refl = 1.0;
	float wet_spark = 0.0;
	float wet_far = 1.0;
	vec2 film = vec2(0.0);
	if (wet > 0.003) {
		float sc = length(MODEL_MATRIX[0].xyz);
		vec3 fw = fwidth(local_pos) * sc;
		float px = max(fw.x, max(fw.y, fw.z));
		vec3 bump;
		vec4 drops;
		car_wet_drops(local_pos * sc, normalize(local_nrm), world_normal.y, px, wet, sw2_wet.y, TIME, bump, drops, wet_spark, film);
		wet_spark *= wet;
		wet_far = car_wet_far_gain(px);
		world_normal = normalize(world_normal + mat3(MODEL_MATRIX) * bump / max(sc, 0.001));
		NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
		drop = drops.z * wet;
		drop_rim = drops.w * drop;
		wet_refl = (wet_refl + sw2_wet_tune.z * drop) * (1.0 + WET_SHEET_REFL * film.x);
	}

	ALBEDO = mix(tex * (1.0 - (1.0 - WET_RIM_DARK) * drop_rim), WET_DROP_ALBEDO, 0.5 * drop * (1.0 - drop_rim)) * (1.0 - WET_SHEET_DARK * film.x);
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 1.0;

	vec3 mirrored = reflect(-to_camera, world_normal);
	float fresnel = 0.3 + 0.7 * pow(1.0 - clamp(dot(to_camera, world_normal), 0.0, 1.0), 2.5);
	float glass = mix(1.0, 0.35, clamp(dot(tex, vec3(0.3, 0.59, 0.11)) * 1.6, 0.0, 1.0));
	vec3 shine = neon_reflection(neon_reflection_u(mirrored, world_pos), mirrored.y) * fresnel * glass * reflection_strength * wet_refl;
	if (wet > 0.003) {
		shine = min(shine, vec3(WET_REFL_CAP));
	}
	float glint = (drop * smoothstep(0.45, 0.95, 1.0 - clamp(dot(to_camera, world_normal), 0.0, 1.0)) + WET_SPARK * wet_spark) * wet_far;
	EMISSION = tex * glow * (1.0 - (1.0 - WET_RIM_DARK) * drop_rim) * (1.0 - WET_SHEET_DARK * film.x) + shine
		+ car_wet_glint(WET_GLINT, sw2_wet_tune.w * glint);
}
