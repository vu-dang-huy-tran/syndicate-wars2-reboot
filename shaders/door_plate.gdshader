shader_type spatial;
render_mode cull_disabled;   // Türblatt ist eine einzelne Fläche
// door_plate.gdshader – BEGEHBARE TÜR (building_interiors._door_mesh, ein Mesh für die ganze Stadt). Nutzer 2026-10-28: „die Türen
// sind echt hässlich“ – vorher leuchteten Rahmen und die ganze Türfläche flächig grün bzw. rot. Jetzt eine richtige Tür: dunkler
// Metallrahmen, zweiflügeliges Türblatt (oben Glas mit warmem Innenlicht und Spiegelung, unten Trittblech aus gebürstetem Metall,
// Chrom-Drückerstange), und nur noch ein schmaler LEUCHTSTREIFEN innen am Rahmen plus die Lampe darüber in der Zugangsfarbe
// (grün: öffentlich, rot: Privatbesitz) – die Lesbarkeit aus der Spielkamera bleibt.
// COLOR.r = Teil: 0 Rahmen, .25 Leuchtstreifen, .5 Türblatt (UV 0..1 quer/hoch), .75 Lampe.
// access_color: Zugangsfarbe je Tür (building_interiors._apply_door_materials). powered: Vertrag des Stromnetzes (power_grid.gd) –
// ohne Strom bleiben Streifen, Lampe und Innenlicht dunkel.

instance uniform vec3 access_color : source_color = vec3(0.4, 1.0, 0.85);
instance uniform float powered = 1.0;
uniform float strip_energy = 2.0;
uniform float lamp_energy = 4.0;
uniform vec3 interior_light : source_color = vec3(1.0, 0.78, 0.55);
uniform float interior_energy = 0.22;

varying float part;

void vertex() {
	part = COLOR.r;
}

float band(float x, float a, float b, float soft) {
	return smoothstep(a - soft, a, x) * (1.0 - smoothstep(b, b + soft, x));
}

void fragment() {
	float on = clamp(powered, 0.0, 1.0);
	vec3 albedo = vec3(0.07, 0.075, 0.09);
	vec3 emission = vec3(0.0);
	float rough = 0.42;
	float metal = 0.6;
	if (part < 0.12) {
		// Rahmen: dunkles, eloxiertes Metall
		albedo = vec3(0.075, 0.08, 0.095);
	} else if (part < 0.37) {
		// Leuchtstreifen in der Zugangsfarbe
		albedo = access_color * 0.3;
		emission = access_color * strip_energy * on;
		rough = 0.3;
		metal = 0.0;
	} else if (part < 0.62) {
		vec2 uv = UV;
		float glass_from = 0.3;
		bool glass = uv.y > glass_from && uv.y < 0.95;
		// Mittelfuge der beiden Flügel, Sprossen am Glasrand
		float mullion = band(uv.x, 0.49, 0.51, 0.004);
		float edge = 1.0 - band(uv.x, 0.04, 0.96, 0.003);
		float rail = band(uv.y, glass_from - 0.02, glass_from + 0.01, 0.004) + band(uv.y, 0.95, 1.0, 0.004);
		if (glass) {
			// Glas: dahinter der Laden – Innenlicht mit Vignette (Mitte heller), Regale als dunkle Querlinien, Lichtkegel von oben;
			// davor schräge Spiegelstreifen der Straße
			float gy = (uv.y - glass_from) / (0.95 - glass_from);
			float leaf_u = fract(uv.x * 2.0);                       // je Flügel 0..1
			float vign = 1.0 - pow(abs(leaf_u - 0.5) * 2.0, 2.0) * 0.55;
			float shelves = 1.0 - 0.45 * band(fract(gy * 3.0), 0.0, 0.07, 0.02);
			float spot = 0.6 + 0.4 * smoothstep(0.2, 1.0, gy);
			float streak = smoothstep(0.75, 1.0, 0.5 + 0.5 * sin((uv.x * 1.3 + uv.y * 0.9) * 9.0));
			albedo = vec3(0.015, 0.018, 0.024);
			emission = interior_light * interior_energy * vign * shelves * spot * on + access_color * 0.03 * on;
			emission += vec3(0.45, 0.55, 0.7) * 0.08 * streak;
			rough = 0.22;      // spiegelglatt warf es den hellen Nachthimmel zurück – die Tür sah aus wie Papier
			metal = 0.0;
		} else {
			// Trittblech: gebürstetes Metall mit feinen Riefen
			float brushed = 0.5 + 0.5 * sin(uv.x * 420.0);
			albedo = vec3(0.16, 0.165, 0.18) * (0.9 + 0.1 * brushed);
			rough = 0.35;
			metal = 0.85;
		}
		// Drückerstange (Chrom) quer über beide Flügel
		float bar = band(uv.y, 0.385, 0.405, 0.003) * band(uv.x, 0.1, 0.9, 0.003) * (1.0 - band(uv.x, 0.46, 0.54, 0.003));
		vec3 frame = vec3(0.07, 0.075, 0.09);
		albedo = mix(albedo, frame, clamp(mullion + edge + rail, 0.0, 1.0));
		emission *= 1.0 - clamp(mullion + edge + rail, 0.0, 1.0);
		albedo = mix(albedo, vec3(0.75, 0.77, 0.8), bar);
		rough = mix(rough, 0.15, bar);
		metal = mix(metal, 1.0, bar);
	} else {
		// Lampe über der Tür
		albedo = access_color * 0.4;
		emission = access_color * lamp_energy * on;
		metal = 0.0;
	}
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = part > 0.37 && part < 0.62 ? 0.25 : 0.5;
}
