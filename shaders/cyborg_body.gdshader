// cyborg_body.gdshader – CYBORG-KÖRPER auf der Fertigungsstraße des Cyber Labs (scripts/world/cyborg_line.gd): Rumpfgerüst,
// Arme, Beine, Kopf und Panzerplatten in EINEM Mesh je Baustufe, dazu die Teile in Klaue, Zubringer und Regal. Die Teile sind
// dieselben Einbauteile wie in den Präparattanks (specimen_tanks.gd: _chest/_arms/_legs/_head, echte Agentengröße) und tragen
// deren Vertexfarben: r Chrom, g Leuchten (1 Gelenk, 0,5 Auge), b Gummi. Farben wie specimen_tank_part.gdshader, aber OHNE
// Gerippe und ohne Schweben – die Körper liegen auf dem Band, bewegt werden sie als Ganzes (Träger, Wiege, Drehteller).
// alive (Instanz): 0 = in Montage, Gelenke und Augen glimmen nur; 1 = an der Prüfstation „eingeschaltet“ (cyborg_line blendet es
// beim Aufrichten hoch). Augen sind 1–2 Bildpunkte groß und dürfen über die Glow-Schwelle 1,6 – Flächen nie.
// SCHAULICHT wie bei den Tankteilen (eine feste Lampe im Blickraum): Ohne sie lag ein dunkler Körper auf dem dunklen Gurt als
// Fleck; hier schwächer, weil Deckenstrahler und Etagenlicht die Körper direkt treffen.
// STROM (power_grid.gd): powered dimmt Gelenke und Augen auf 10 %.
shader_type spatial;
render_mode cull_back;

uniform vec3 joint_color = vec3(1.0, 0.5, 0.18);
uniform vec3 accent = vec3(1.0, 0.16, 0.08);
uniform vec3 tint = vec3(0.2, 1.0, 0.8);
instance uniform float alive = 0.0;
instance uniform float powered = 1.0;

void fragment() {
	float chrome = COLOR.r;
	float rubber = COLOR.b;
	vec3 gun = vec3(0.28, 0.31, 0.37);
	vec3 chr = vec3(0.72, 0.74, 0.78);
	vec3 rub = vec3(0.05, 0.05, 0.055);
	vec3 base_col = mix(mix(gun, chr, chrome), rub, rubber);
	ALBEDO = base_col;
	METALLIC = mix(mix(0.3, 0.5, chrome), 0.0, rubber);
	ROUGHNESS = mix(mix(0.45, 0.28, chrome), 0.75, rubber);
	float pw = mix(0.1, 1.0, powered);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float key = max(dot(NORMAL, normalize(vec3(0.35, 0.6, 0.72))), 0.0);
	vec3 e = base_col * (0.04 + 0.2 * key) * (1.0 - rubber * 0.6) * mix(0.6, 1.0, powered);
	e += vec3(0.5, 0.55, 0.58) * 0.1 * rim;
	// Ein eingeschalteter Cyborg trägt einen schwachen Saum in der Etagenfarbe – so liest man den fertigen vom halbfertigen
	e += tint * 0.1 * rim * alive * pw;
	float joint = step(0.75, COLOR.g);
	float eye = step(0.25, COLOR.g) * (1.0 - joint);
	float pulse = 0.85 + 0.15 * sin(TIME * 2.3);
	e += joint_color * joint * mix(0.22, 1.45 * pulse, alive) * pw;
	e += accent * eye * mix(0.2, 2.8, alive) * pw;
	EMISSION = e;
}
