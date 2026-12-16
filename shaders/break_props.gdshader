// break_props.gdshader – Die Kleinteile der PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine
// Agents.“ / „Wissenschaftler … essen in der Noodle Bar“): Nudelschale mit Brühe, Ei und Nori, Essstäbchen mit Nudelfaden,
// Zigarette mit Glut, Getränkedose. Alle Teile sind EIN Netz je Sorte (scripts/characters/break_props.gd backt sie mit
// Eckpunktfarben) und teilen sich DIESES eine Material – ein Raucher und ein Esser kosten zusammen drei Draw Calls statt
// eines Dutzends.
//
// WIE EIN FIGURENMATERIAL (material_library.character): Albedo aus der Eckpunktfarbe, um CHARACTER_LIGHTEN aufgehellt,
// Eigenleuchten = Albedo · CHARACTER_GLOW (0,5, unter der Glow-Schwelle 1,6) und Randlicht – sonst verschwände eine
// dunkle Schale in der Nachtstadt, während die Hand, die sie hält, lesbar bleibt.
//
// COLOR.a ist die SORTE des Eckpunkts (ein Byte genügt, darum nur 0 / 0,5 / 1):
//   1   gewöhnlich (Schale, Stäbchen, Papier, Filter)
//   0,5 eingefärbt mit dem Instanz-Parameter tint (Dosenkörper: Markenfarbe je Person – eine Netzform für alle Dosen)
//   0   GLUT der Zigarette: Emission über der Glow-Schwelle (glow_ember … + heat · ember_gain = 2,0 bis 4,5) – der einzige
//       Punkt dieser Teile, der blühen darf; ein 8-mm-Ende, aus der Spielkamera ein glimmender Bildpunkt. heat setzt
//       break_poses.gd je Bild (Zug = 1, klingt danach ab).
shader_type spatial;
render_mode cull_back;

uniform float lighten = 0.12;        // = Config.CHARACTER_LIGHTEN
uniform float self_glow = 0.5;       // = Config.CHARACTER_GLOW
uniform vec3 ember_color : source_color = vec3(1.0, 0.36, 0.08);
uniform float ember_base = 2.0;
uniform float ember_gain = 2.5;

instance uniform float heat = 0.0;
instance uniform vec4 tint : source_color = vec4(0.95, 0.2, 0.6, 1.0);

void fragment() {
	float kind = COLOR.a;
	vec3 base = COLOR.rgb;
	if (kind > 0.25 && kind < 0.75) {
		base = tint.rgb;
	}
	vec3 albedo = mix(base, vec3(1.0), lighten);
	if (kind < 0.25) {
		// Glut: dunkle Asche, darin die Glut (Rand dunkler, Mitte heller – über die Normale zur Kamera)
		float face = clamp(dot(NORMAL, vec3(0.0, 0.0, 1.0)), 0.0, 1.0);
		ALBEDO = vec3(0.08, 0.05, 0.04);
		EMISSION = ember_color * (ember_base + heat * ember_gain) * (0.55 + 0.45 * face);
		ROUGHNESS = 0.9;
	} else {
		ALBEDO = albedo;
		EMISSION = albedo * self_glow;
		ROUGHNESS = 0.55;
		RIM = 0.7;
		RIM_TINT = 0.4;
	}
}
