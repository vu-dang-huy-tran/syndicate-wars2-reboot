// conveyor_belt.gdshader – GURT der Fertigungsstraße im Cyber Lab (scripts/world/cyborg_line.gd, Nutzer 2026-10-21: „wie bei
// einem auto werk nur für cyborgs“). Dunkler Gummigurt mit Querrippen; die Rippen wandern mit dem Gurt. KEIN TIME: Der Gurt läuft
// im TAKT (anfahren, eine Teilung, stehen) – genau wie die Werkstückträger darauf. cyborg_line setzt den Laufweg je Bild der Fahrt
// als Instanz-Parameter belt_s (Laufweg minus Lage des Stücks: so schließen die Rippen benachbarter Stücke nahtlos an), im Stand
// gar nicht. Ohne Strom steht er ohnehin.
// FLIMMERN: Eine harte Rippe je 25 cm zerfiele bei Zoom 60 in Bayer-Rauschen (Lehre der Fensterraster, facade.gdshader) – darum
// blendet fwidth die Rippe auf ihren Mittelwert, sobald sie dünner als ein Bildpunkt wird.
// STROM (power_grid.gd): powered dimmt nur die schwache Randnaht; der Gurt leuchtet sonst nicht.
shader_type spatial;
render_mode cull_back;

uniform float rib_pitch = 0.25;        // Teilung 2,5 m = genau 10 Rippen
uniform vec3 tint = vec3(0.2, 1.0, 0.8);
instance uniform float belt_s = 0.0;
instance uniform float powered = 1.0;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float u = (v_local.x - belt_s) / rib_pitch;
	float w = max(fwidth(u), 0.0001);
	float f = fract(u);
	float rib = smoothstep(0.0, w * 1.5, f) - smoothstep(0.24, 0.24 + w * 1.5, f);
	rib = mix(rib, 0.24, clamp(w * 1.6 - 0.4, 0.0, 1.0));
	float side = smoothstep(0.33, 0.41, abs(v_local.z));
	vec3 rubber = vec3(0.07, 0.075, 0.08);
	vec3 ridge = vec3(0.21, 0.22, 0.235);
	vec3 c = mix(rubber, ridge, rib);
	c = mix(c, vec3(0.035, 0.037, 0.04), side * 0.7);
	ALBEDO = c;
	ROUGHNESS = mix(0.84, 0.55, rib);
	METALLIC = 0.0;
	// Randnaht in der Etagenfarbe: hält den Gurt aus 30 m als Band lesbar, bleibt weit unter der Glow-Schwelle
	float seam = smoothstep(0.395, 0.405, abs(v_local.z)) * (1.0 - smoothstep(0.415, 0.42, abs(v_local.z)));
	EMISSION = tint * seam * 0.5 * mix(0.1, 1.0, powered);
}
