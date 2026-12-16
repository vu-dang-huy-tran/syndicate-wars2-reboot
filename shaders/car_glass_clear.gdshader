// car_glass_clear.gdshader – DURCHSICHTIGE Scheiben der SW-Fahrzeugmodelle (vehicle_builder, Fläche "glass" der geteilten
// Nah-Karosserie "BodyGlass"; Nutzer 2026-10-21: „fenster durchsichtiger, dass ich sehen kann wieviele leute im auto sitzen“).
// Wie car_glass_textured: Neon-Spiegelung (neon_reflection), Fresnel – nur mit Alpha. Der Grundton ist halb Atlas (die SW-Scheibe
// bleibt erkennbar), halb dunkles Blaugrün. Helle Atlas-Texel (gemalte Streben) decken etwas mehr (tex_alpha).
// DACH (COLOR.a = 1, von vehicle_builder gesetzt): Rauchglas – deckt mehr und behält Farbe/Markierung des Dachs (Kreuz, POLICE).
// Transparent-Pass, depth_draw_never: der Umriss-Shader (Transparent-Pass, render_priority -128, liest die OPAKE Tiefe) zeichnet
// die Kanten der Kabine und der Insassen darunter; die Scheibe selbst liegt danach darüber (getönt, mit Spiegelung).
// Emission: Grundton 0,1; Spiegelung je Bildpunkt auf 1,55 gedeckelt (Glow-Schwelle 1,6, Memory look-lighting-pipeline).
// NÄSSE (car_wet.gdshaderinc, Regennacht Teil 3, Config.WET_CARS): Im Regen laufen Rinnsale die Scheiben herunter, auf dem
// Rauchglasdach stehen Perlen. Jeder Tropfen kippt die Normale – er spiegelt ein anderes Stück der Neon-Stadt als die Scheibe
// um ihn. Er ist eine Linse: deckt am Rand mehr, trägt am kameraabgewandten Rand eine kühle Sichel (sonst wäre er auf dunklem
// Rauchglas ohne Spiegelbild unsichtbar) und hat eine hellere Albedo – der Toon-Glanz dieses Shaders zählt mal Albedo, erst
// damit fängt der Tropfen das Licht der Laternen. Der Deckel 1,55 gilt weiter. Trocken (sw2_wet.x 0) rechnet er wie vorher.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_toon;

#include "res://shaders/neon_reflection.gdshaderinc"
#include "res://shaders/car_wet.gdshaderinc"

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform float reflection_strength = 1.4;
uniform float glow = 0.5;
uniform float base_alpha = 0.46;     // senkrecht durchgesehen – GETÖNT (Nutzer 2026-10-21: „das Glas darf nicht zu durchsichtig sein, etwas getönt soll es sein“; vorher 0,30)
uniform float tex_alpha = 0.22;      // + so viel × Helligkeit des Atlas-Texels
uniform float edge_alpha = 0.45;     // + Fresnel am streifenden Rand
uniform float roof_alpha = 0.62;     // Dach (COLOR.a = 1) statt base_alpha (vorher 0,52)
uniform vec3 tint = vec3(0.05, 0.08, 0.13);   // dunkles Rauch-Blaugrün (vorher 0,10/0,16/0,22)
uniform float tex_mix = 0.4;         // Anteil Atlasfarbe an der Scheibe (vorher 0,5 – mehr Tönung)
uniform float roof_tex_mix = 0.8;    // ... am Dach

// SEITENSCHEIBE RUNTER (Nutzer 2026-10-21: „wenn die Waffe aus dem Auto gehalten wird, geht die Seitenscheibe runter“). Je Wagen
// (Instanz-Parameter am MeshInstance "BodyGlass", gesetzt von vehicle_builder/car_occupants): win_down je Sitz 0 vorn links,
// 1 vorn rechts, 2 hinten rechts, 3 hinten links (Reihenfolge wie CABIN_SEATS/MOUNTS), 0 = oben, 1 = ganz unten. Die Scheibe
// fährt in die Tür: Was über der Schnitthöhe liegt, fällt weg. Fensterlage im Modellraum der Karosserie: win_z = (vorn z_min,
// vorn z_max, hinten z_min, hinten z_max), win_y = (Brüstung, Oberkante), win_x = ab diesem |x| zählt Glas als Seitenscheibe.
// Alles 0 (Vorgabe) = keine Wirkung; das Dach (COLOR.a = 1) fährt nie runter.
instance uniform vec4 win_down = vec4(0.0);
instance uniform vec4 win_z = vec4(0.0);
instance uniform vec2 win_y = vec2(0.0);
instance uniform float win_x = 0.0;

varying vec3 local_pos;
varying vec3 local_nrm;
// Zeit für die Rinnsale (car_wet.gdshaderinc). Aus vertex(), NICHT TIME im Fragment: Dieser Shader hat ein discard (Scheibe
// runter), und discard + TIME im Fragment heißt für Godot „animiertes Material“ – dann zeichnet es die Schatten aller Lichter
// um den Wagen in jedem Bild neu. vertex() schreibt VERTEX nicht, also bleibt der Wagen für die Schatten unbewegt.
varying flat float wet_time;

void vertex() {
	local_pos = VERTEX;
	local_nrm = NORMAL;
	wet_time = TIME;
}

float window_amount(vec3 p, vec3 n) {
	if (abs(n.x) < 0.45 || abs(p.x) < win_x) {
		return 0.0;
	}
	bool left = p.x < 0.0;
	if (p.z >= win_z.x && p.z <= win_z.y) {
		return left ? win_down.x : win_down.y;
	}
	if (p.z >= win_z.z && p.z <= win_z.w) {
		return left ? win_down.w : win_down.z;
	}
	return 0.0;
}

// Oberkante der abgesenkten Scheibe: ein schmaler heller Saum (Paket W 2026-10-21) – sonst endet das Glas als unsichtbarer Schnitt
// und man sieht nicht, dass die Scheibe nur halb unten ist
const float WIN_RIM = 0.022;
// Nasse Scheibe (Stellwerte der Form; Stärken über sw2_wet / sw2_wet_tune aus config.gd)
const float WET_ALPHA = 0.07;                          // so viel mehr deckt ein Tropfen (Wasser bricht das Licht) ...
const float WET_RIM_ALPHA = 0.30;                      // ... und so viel mehr sein Rand (dunkler Saum der Linse)
const vec3 WET_GLINT = vec3(0.55, 0.68, 0.80);         // kühle Sichel am kameraabgewandten Rand (x sw2_wet_tune.w)
const vec3 WET_DROP_ALBEDO = vec3(0.50, 0.56, 0.64);   // Albedo im Tropfen: fängt Laternenlicht (Toon-Glanz mal Albedo)
const vec3 WET_FILM_ALBEDO = vec3(0.16, 0.19, 0.24);   // ... und auf dem Wasserfilm der Scheibe
const float WET_SPARK = 1.4;                           // Einschlag eines Regentropfens: die Perle blitzt kurz auf
// FERNBILD (car_wet.gdshaderinc, film): stehendes Wasser auf dem Glasdach – deckt mehr, spiegelt kräftiger
const float WET_SHEET_ALPHA = 0.10;
const float WET_SHEET_REFL = 1.2;

void fragment() {
	vec3 wet_fw = fwidth(local_pos);   // vor dem discard unten: Ableitungen nur in einheitlichem Kontrollfluss
	float rim = 0.0;
	if (COLOR.a < 0.5 && win_y.y > win_y.x) {
		float down = window_amount(local_pos, normalize(local_nrm));
		float cut = mix(win_y.y, win_y.x, down);
		if (down > 0.001 && local_pos.y > cut) {
			discard;
		}
		if (down > 0.001 && down < 0.999) {
			rim = 1.0 - smoothstep(0.0, WIN_RIM, cut - local_pos.y);
		}
	}
	vec3 tex = texture(atlas, UV).rgb;
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_camera = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// NÄSSE: Perlen (Dach) und Rinnsale (Scheiben) im Objektraum des Wagens; nur hinter dem Uniform-if – trocken wie vorher
	float wet = clamp(sw2_wet.x * sw2_wet.w, 0.0, 1.0);
	float drop = 0.0;
	float drop_rim = 0.0;
	float wet_refl = 1.0;
	float wet_spark = 0.0;
	float wet_far = 1.0;
	vec2 film = vec2(0.0);
	if (wet > 0.003) {
		float sc = length(MODEL_MATRIX[0].xyz);
		float px = max(wet_fw.x, max(wet_fw.y, wet_fw.z)) * sc;
		vec3 bump;
		vec4 drops;
		car_wet_drops(local_pos * sc, normalize(local_nrm), world_normal.y, px, wet, sw2_wet.y, wet_time, bump, drops, wet_spark, film);
		wet_spark *= wet;
		wet_far = car_wet_far_gain(px);
		world_normal = normalize(world_normal + mat3(MODEL_MATRIX) * bump / max(sc, 0.001));
		NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
		drop = drops.z * wet;
		drop_rim = drops.w * drop;
		wet_refl = (wet_refl + sw2_wet_tune.z * drop) * (1.0 + WET_SHEET_REFL * film.x);
	}
	float facing = clamp(dot(to_camera, world_normal), 0.0, 1.0);
	vec3 mirrored = reflect(-to_camera, world_normal);
	float fresnel = 0.3 + 0.7 * pow(1.0 - facing, 2.5);
	vec3 refl = neon_reflection(neon_reflection_u(mirrored, world_pos), mirrored.y) * fresnel * reflection_strength * wet_refl;
	refl = min(refl, vec3(1.55));
	float refl_l = dot(refl, vec3(0.3, 0.59, 0.11));
	float roof = COLOR.a;
	vec3 base = mix(tint, tex, mix(tex_mix, roof_tex_mix, roof));
	float lum = dot(tex, vec3(0.3, 0.59, 0.11));
	float a = clamp(mix(base_alpha, roof_alpha, roof) + tex_alpha * lum + edge_alpha * pow(1.0 - facing, 3.0) + refl_l * 0.5,
		0.0, 0.92);
	a = clamp(a + WET_ALPHA * drop + WET_RIM_ALPHA * drop_rim + WET_SHEET_ALPHA * film.x, 0.0, 0.92);
	a = mix(a, 0.85, rim);
	if (wet > 0.003) {
		base = mix(mix(base, WET_FILM_ALBEDO, 0.5 * wet), WET_DROP_ALBEDO, 0.5 * drop * (1.0 - 0.6 * drop_rim));   // 0,7 wirkte milchig
	}
	float glint = (drop * smoothstep(0.45, 0.95, 1.0 - facing) + WET_SPARK * wet_spark) * wet_far;
	ALBEDO = base;
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 1.0;
	// blend_mix multipliziert mit ALPHA: Spiegelung durch a teilen, damit der Streifen so hell bleibt wie auf dem opaken Glas
	EMISSION = base * glow * 0.4 + refl / max(a, 0.3) + vec3(0.35, 0.5, 0.6) * rim + car_wet_glint(WET_GLINT, sw2_wet_tune.w * glint);
	ALPHA = a;
}
