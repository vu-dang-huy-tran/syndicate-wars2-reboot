// landmark_casino_tiles.gdshader – Ziegeldach der PAGODE (scripts/world/landmarks/casino.gd).
// Karmesinrote Mönch-Nonne-Deckung: runde Ziegelrippen laufen die Dachschräge hinab, dazwischen dunkle Rinnen.
// Toon-Beleuchtung wie der Rest der Stadt, dazu ein schwaches Eigenleuchten, damit die Dächer im bläulichen
// Mondlicht rot bleiben (Erkennungsfarbe des Wahrzeichens aus der Ferne).
// Aus der Ferne (Rippe schmaler als ein paar Pixel) blenden die Rinnen zu einem gleichmäßigen Mischton aus –
// sonst flimmern die Streifen in der niedrigen Pixel-Auflösung (Moiré), sobald die Kamera schwenkt.
// UV.x = Meter entlang der Dachseite (quer zu den Rippen), UV.y = 0 oben .. 1 Traufe.
shader_type spatial;
render_mode specular_toon, cull_disabled;

uniform vec3 tile_color : source_color = vec3(0.58, 0.06, 0.08);
uniform vec3 groove_color : source_color = vec3(0.22, 0.02, 0.05);
uniform float rib_spacing = 1.3;   // Abstand der Ziegelrippen in Metern
uniform float self_glow = 0.6;

void fragment() {
	float phase = UV.x / rib_spacing;
	float rib = abs(fract(phase) - 0.5) * 2.0;   // 0 = Rippenmitte, 1 = Rinne
	float groove = smoothstep(0.55, 0.75, rib);
	// Pixel-Fußabdruck: ab etwa einer halben Rippe pro Pixel nur noch der Flächen-Mittelwert (30 % Rinne)
	float footprint = fwidth(phase);
	groove = mix(groove, 0.3, clamp(footprint * 2.5 - 0.5, 0.0, 1.0));
	vec3 color = mix(tile_color, groove_color, groove);
	ALBEDO = color;
	ROUGHNESS = 0.45;
	METALLIC = 0.2;
	EMISSION = color * self_glow;
}
