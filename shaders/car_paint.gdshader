// car_paint.gdshader – Lack der SW-Fahrzeugmodelle (vehicle_builder, Flächenklasse "body").
// Farbe aus dem SW-Atlas, darüber eine Klarlackschicht (Glanzlichter der Laternen und Scheinwerfer)
// und dieselbe stilisierte Neon-Spiegelung wie auf den Scheiben (neon_reflection), etwas schwächer. Sie gleitet beim
// Fahren über den Wagen.
// HÄUSERSCHLUCHT: Aus der Spielkamera (40°) spiegelt ein Dach den Himmel – dunkel, der Lack sah matt aus. In einer
// Stadt aus Hochhäusern trifft der gespiegelte Blick aber auf Fassaden. Darum wird die Höhe im Spiegelbild gestaucht
// (sky_squash): Dach und Haube zeigen Fensterraster und Leuchtreklamen, erst sehr steile Flächen den Himmel.
// VERFALL (grime.gdshaderinc, Regler sw2_decay): Die Wagen sind keine Ausstellungsstücke. Dreckflecken, Kratzer, Rostpunkte,
// matter Klarlack – je stärker der Verfall, desto weniger Politur. Das Muster hängt im OBJEKTRAUM (v_obj), nicht in der
// Welt: ein fahrender Wagen trägt seinen Dreck mit sich, er "schwimmt" nicht über das Blech.
// NÄSSE (car_wet.gdshaderinc, Regennacht Teil 3, Config.WET_CARS): Im Regen stehen Perlen auf Dach und Haube, an den Seiten
// laufen Rinnsale; der Wasserfilm macht den Lack glatt (voller Klarlack, Glanzlichter der Laternen), dunkler und lässt ihn
// die Neon-Stadt kräftiger spiegeln – jede Perle ein eigenes Stück davon. Trocken (sw2_wet.x 0) rechnet der Shader wie vorher.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/neon_reflection.gdshaderinc"
#include "res://shaders/grime.gdshaderinc"
#include "res://shaders/car_wet.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
// Eigenleuchten aus der Textur (vehicle_builder.VEHICLE_GLOW): ohne blieben die dunklen SW-Texturen nachts schwarz
uniform float glow = 0.5;
uniform float reflection_strength = 0.5;   // war 0,8: "spiegelt etwas zu doll"
uniform float sky_squash = 0.45;

// Nasser Lack (Stellwerte der Form; Stärken kommen über sw2_wet / sw2_wet_tune aus config.gd)
const float WET_ROUGH = 0.16;        // Rauheit unter dem Wasserfilm (trocken 0,31 und mehr)
const float WET_COAT_ROUGH = 0.10;   // Klarlack nass: scharfe Glanzlichter an den Kanten (tiefer flimmern sie als Einzelpunkte)
const float WET_DARK = 0.80;         // nasser Lack ist dunkler und satter (Faktor auf Farbe und Eigenleuchten; 0,72 vergraute)
const float WET_CLEAN = 0.6;         // so weit überdeckt der Film den matten Dreck (Spiegelung kommt zurück)
const float WET_LIGHT_BUMP = 0.55;   // Anteil des Tropfenreliefs, den das LICHT sieht (voll flimmern die Glanzpunkte)
const float WET_REFL_CAP = 1.45;     // Spiegelung je Bildpunkt gedeckelt (Glow-Schwelle 1,6)
const float WET_RIM_DARK = 0.55;     // dunkler Rand des Tropfens (Linse): Faktor auf den Lack am Rand
const vec3 WET_GLINT = vec3(0.55, 0.68, 0.80);   // kühle Sichel am kameraabgewandten Rand des Tropfens (x sw2_wet_tune.w)
const float WET_SPARK = 1.4;         // Einschlag eines Regentropfens: die Perle blitzt so viel heller als ihre Sichel
// FERNBILD (car_wet.gdshaderinc, film): stehendes Wasser auf Dach und Haube – dunkler, spiegelt kräftiger
const float WET_SHEET_DARK = 0.30;   // Lack unter der Lache um so viel dunkler
const float WET_SHEET_REFL = 1.2;    // Spiegelung in der Lache (1 + Wert)-fach (gedeckelt mit WET_REFL_CAP)

varying vec3 v_obj;   // Position im Modell, in Metern (Maßstab der Instanz eingerechnet)
varying vec3 v_nrm;   // Normale im Modell (Laufrichtung der Rinnsale)

void vertex() {
	v_obj = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_nrm = NORMAL;
}

void fragment() {
	vec3 tex = texture(atlas, UV).rgb;
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	// Verfall: Dreckflecken (großflächig), Kratzer (Rissnetz als feine Linien), Rostpunkte (Körnchen). Triplanar im Objektraum.
	vec3 w = abs(world_normal);
	w /= (w.x + w.y + w.z + 0.0001);
	vec3 gx = gr_tex(v_obj.zy + vec2(1.7, 4.1), 2.6);
	vec3 gy = gr_tex(v_obj.xz + vec2(6.3, 0.9), 2.6);
	vec3 gz = gr_tex(v_obj.xy + vec2(3.3, 8.8), 2.6);
	vec3 g = gx * w.x + gy * w.y + gz * w.z;
	float k = clamp(sw2_decay, 0.0, 1.6);
	float dirt = smoothstep(0.38, 0.92, g.x) * clamp(0.65 * k, 0.0, 0.9);
	float scratch = smoothstep(0.35, 0.8, g.y) * smoothstep(0.55, 0.85, gr_tex(v_obj.xz + vec2(9.1, 2.2), 7.0).x) * clamp(k, 0.0, 1.2);
	float rust = smoothstep(0.90, 0.99, g.z) * clamp(k, 0.0, 1.2);

	vec3 paint = tex;
	paint = mix(paint, paint * vec3(0.52, 0.47, 0.42), dirt);                  // Straßenstaub: dunkler, bräunlich
	paint = mix(paint, vec3(0.38, 0.40, 0.42), scratch * 0.55);                // Kratzer bis aufs blanke Blech
	paint = mix(paint, vec3(0.30, 0.14, 0.07), rust * 0.8);                    // Rostpunkte

	ROUGHNESS = mix(0.14, 0.62, clamp(dirt + 0.35 * k + scratch * 0.3, 0.0, 1.0));   // Politur weg, schon ohne Flecken matter
	METALLIC = 0.15;
	SPECULAR = 0.7;
	CLEARCOAT = clamp(1.0 - 0.55 * k - dirt, 0.15, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.3, clamp(dirt + 0.3 * k, 0.0, 1.0));
	float dull = clamp(dirt + 0.3 * k, 0.0, 1.0);
	float gloss = reflection_strength;
	float glint = 0.0;

	// NÄSSE: Perlen und Rinnsale im Objektraum, Wasserfilm darüber. Nur hinter dem Uniform-if – trocken wie vorher.
	float wet = clamp(sw2_wet.x * sw2_wet.z, 0.0, 1.0);
	vec3 mirror_normal = world_normal;
	if (wet > 0.003) {
		vec3 fw = fwidth(v_obj);
		float px = max(fw.x, max(fw.y, fw.z));
		vec3 bump;
		vec4 drops;
		float spark;
		vec2 film;
		car_wet_drops(v_obj, normalize(v_nrm), world_normal.y, px, wet, sw2_wet.y, TIME, bump, drops, spark, film);
		vec3 bump_world = mat3(MODEL_MATRIX) * bump / max(length(MODEL_MATRIX[0].xyz), 0.001);
		mirror_normal = normalize(world_normal + bump_world);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(world_normal + bump_world * WET_LIGHT_BUMP), 0.0)).xyz);
		ROUGHNESS = mix(ROUGHNESS, WET_ROUGH, wet * 0.9);
		CLEARCOAT = mix(CLEARCOAT, 1.0, wet);
		CLEARCOAT_ROUGHNESS = mix(CLEARCOAT_ROUGHNESS, WET_COAT_ROUGH, wet);
		// Film dunkler; der Tropfen ist eine Linse: Mitte hell wie trockener Lack, Rand dunkel, dahinter eine helle Sichel
		paint *= mix(1.0, mix(WET_DARK, mix(1.0, WET_RIM_DARK, drops.w), drops.z), wet);
		paint *= 1.0 - WET_SHEET_DARK * film.x;
		dull *= 1.0 - WET_CLEAN * wet;
		gloss *= (1.0 + sw2_wet_tune.z * wet) * (1.0 + WET_SHEET_REFL * film.x);
		glint = drops.z * wet * smoothstep(0.45, 0.95, 1.0 - clamp(dot(to_camera, mirror_normal), 0.0, 1.0));
		glint = (glint + WET_SPARK * spark * wet) * car_wet_far_gain(px);
	}
	ALBEDO = paint;

	vec3 mirrored = reflect(-to_camera, mirror_normal);
	float fresnel = 0.25 + 0.75 * pow(1.0 - clamp(dot(to_camera, mirror_normal), 0.0, 1.0), 2.0);
	vec3 city = neon_reflection(neon_reflection_u(mirrored, world_pos), mirrored.y * sky_squash);
	// Spiegelung verblasst mit dem Dreck (matter Lack spiegelt weniger Neon)
	vec3 shine = city * fresnel * gloss * (1.0 - 0.6 * dull);
	if (wet > 0.003) {
		shine = min(shine, vec3(WET_REFL_CAP));
	}
	EMISSION = paint * glow + shine + car_wet_glint(WET_GLINT, sw2_wet_tune.w * glint);
}
