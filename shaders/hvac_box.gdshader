// hvac_box.gdshader – KLIMAKÄSTEN auf allen Dächern ab 5 m Kantenlänge (building_builder._add_roof; Kästen 0,8–2 m,
// zentriertes BoxMesh). Bisher mats.metal: aus 26–40 m ein schwarzer Klotz. Jetzt liest der Kasten als Gerät:
//   Blech        – hellgrau-bläulich (0.36, 0.38, 0.44 – etwas über mats.metal), Metallic 0.3, dazu 25-cm-Körnung ±6 %
//                  (feiner flimmert aus 60 m beim Schwenk; ab 2 Bildpunkten je Zelle blendet sie ganz weg)
//   Lamellen     – an den SEITEN in der unteren Kastenhälfte: 4 cm dunkle Schlitze im Takt von 12 cm, Kontrast 35 %.
//                  Nie dünner als 1,5 Bildpunkte, ab ~3 Bildpunkten je Takt nur noch der Mittelton (fwidth).
//   Lüfter       – auf der OBERSEITE ein Ring 0,12–0,30 m um die Kastenmitte: dunkler Schacht (0.08), darin vier
//                  Flügel (0.42..0.56, heller zur Vorderkante hin), die sich mit TIME drehen – jeder Kasten in seinem
//                  eigenen Tempo (0.6–1.2 U/s aus der Weltposition); Nabe innen, hellerer Gehäusering außen.
//                  Reine Farbe, keine Geometrie, keine Zeile GDScript je Bild.
//   Statuspunkt  – 10 cm amber bei lokal (+0.28, +0.28), Energie 2.0: ein 3-Bildpunkte-Fleck darf über die
//                  Glow-Schwelle, er wird zum Funken. Blinkmuster 1:1 wie status_led.gdshader (Dauerlicht / Pulsen /
//                  Blitzen, Phase und Muster aus MODEL_MATRIX[3]) – ein Material für die ganze Stadt, kein
//                  Kasten blinkt wie der andere.
// EIN geteiltes Material für alle Kästen, keine Uniforms je Kasten. Eigenleuchten 0.2 × Albedo, damit die Kästen im
// Mondlicht nicht zu schwarzen Löchern werden (Look-Regel für dunkle Flächen; weit unter der Glow-Schwelle).
// KOORDINATEN: VERTEX/NORMAL sind im fragment() View-Raum – bei 40° Kameraneigung hätte eine kameraseitige Wand
// |NORMAL.y| ≈ 0.77 und bekäme den Lüfter. Seiten/Oberseite kommen deshalb aus der WELT-Normalen, Ring, Flügel,
// Lamellenhälfte und Statuspunkt aus der LOKALEN Position (Varyings). Kästen sind nie gedreht.
shader_type spatial;
render_mode specular_toon;  // weiches Licht, nur die Glanzlichter bleiben gestuft

uniform vec3 base_color : source_color = vec3(0.36, 0.38, 0.44);
uniform vec3 led_color : source_color = vec3(1.0, 0.6, 0.15);
uniform float led_energy = 2.0;
uniform float fan_speed = 0.6;      // Umdrehungen je Sekunde, je Kasten +0..0.6
uniform float slat_contrast = 0.35; // wie dunkel die Lamellenschlitze gegen das Blech stehen
uniform float self_glow = 0.2;      // Eigenleuchten × Albedo (dunkle Flächen brauchen es im Mondlicht)

varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hb_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hb_hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// Weiche Linie um d = 0 mit Halbbreite half_w (px = Meter je Bildpunkt): nie dünner als 1,5 Bildpunkte, und sobald
// die Teilung period unter ~3 Bildpunkte fällt, bleibt nur ihr Flächenanteil mean – sonst flimmern die Lamellen
// aus 60 m beim Kameraschwenk.
float hb_line(float d, float half_w, float px, float period, float mean) {
	float hw = max(half_w, px * 0.75);
	float line = 1.0 - smoothstep(hw - px * 0.5, hw + px * 0.5, d);
	float far = smoothstep(period * 0.25, period * 0.4, px);
	return mix(line, mean, far);
}

void fragment() {
	vec3 n = world_nrm;
	float top = step(0.5, n.y);
	float side = 1.0 - step(0.5, abs(n.y));
	vec2 seed = MODEL_MATRIX[3].xz;   // Weltposition des Kastens: Tempo, Blinkmuster
	// Alle Ableitungen VOR den Masken – fwidth in bedingtem Code ist undefiniert.
	float px = length(fwidth(world_pos));
	float y_g = -local_pos.y;                  // 0 an der Kastenmitte, wächst nach unten
	float py = fwidth(y_g);
	float r = length(local_pos.xz);
	float pr = fwidth(r);

	// KÖRNUNG: 25-cm-Zellen ±6 %, ab 2 Bildpunkten je Zelle ausgeblendet
	float grain_far = smoothstep(0.08, 0.13, px);
	float grain = (hb_hash3(floor(world_pos * 4.0)) - 0.5) * 0.12 * (1.0 - grain_far);
	vec3 color = base_color * (1.0 + grain);
	float rough = 0.5;
	vec3 emis = vec3(0.0);

	// SEITEN: Lamellen in der unteren Hälfte – Schlitze mittig in jedem 12-cm-Takt, der erste 4 cm unter der Mitte
	float lower = smoothstep(-0.01, 0.01, y_g);
	float slat_d = abs(fract(y_g / 0.12 + 0.5) - 0.5) * 0.12;
	float slat = hb_line(slat_d, 0.02, py, 0.12, 0.333) * lower * side;
	color *= 1.0 - slat * slat_contrast;
	rough += slat * 0.2;

	// OBERSEITE: Lüfteröffnung – vier Flügel im dunklen Schacht, Nabe innen, Gehäusering außen
	float rate = fan_speed + 0.6 * hb_hash(seed);
	float ang = atan(local_pos.z, local_pos.x) / 6.28318;
	float f = fract((ang + TIME * rate) * 4.0);
	float fa = px * 4.0 / (6.28318 * max(r, 0.05));   // ein Bildpunkt in Flügelkoordinaten (wächst zur Nabe hin)
	float blade = smoothstep(0.0, 0.10 + fa, f) * (1.0 - smoothstep(0.45 - fa, 0.5 + fa, f));
	vec3 blade_col = vec3(0.42 + 0.14 * clamp(f * 2.0, 0.0, 1.0)) * vec3(0.95, 0.97, 1.0);
	vec3 fan = mix(vec3(0.08), blade_col, blade);
	// Ferne: der Ring ist 18 cm breit – ab ~5 Bildpunkten Breite nur noch der Mittelwert (halb Flügel, halb Schacht)
	float ring_far = smoothstep(0.03, 0.06, pr);
	fan = mix(fan, vec3(0.285), ring_far);
	float ring = smoothstep(0.12 - pr, 0.12 + pr, r) * (1.0 - smoothstep(0.30 - pr, 0.30 + pr, r));
	float hub = 1.0 - smoothstep(0.12 - pr, 0.12 + pr, r);
	float rim = smoothstep(0.30 - pr, 0.30 + pr, r) * (1.0 - smoothstep(0.335 - pr, 0.335 + pr, r));
	vec3 top_color = mix(color, fan, ring);
	top_color = mix(top_color, base_color * 0.75, hub);
	top_color = mix(top_color, base_color * 1.18, rim);
	color = mix(color, top_color, top);
	rough = mix(rough, 0.35, (hub + rim) * top);

	// STATUSPUNKT: 10 cm bei (+0.28, +0.28) – passt in jeden Kasten ab 0,8 m; Blinkmuster wie status_led.gdshader
	float led = (1.0 - smoothstep(0.05 - pr, 0.05 + pr, length(local_pos.xz - vec2(0.28)))) * top;
	float phase = fract(sin(dot(seed, vec2(12.9898, 78.233))) * 43758.5453);
	float mode = fract(sin(dot(seed, vec2(39.3467, 11.135))) * 24634.6345);
	float period = 1.4 + phase * 2.6;                       // 1,4 bis 4,0 s je Kasten
	float t = fract((TIME + phase * 7.0) / period);
	float on = 1.0;
	if (mode >= 0.34 && mode < 0.70) {
		on = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 6.2832));   // Pulsen
	} else if (mode >= 0.70) {
		on = step(t, 0.18);                                 // Blitzen
	}
	color = mix(color, led_color * 0.3, led);
	emis += led_color * led_energy * max(on, 0.06) * led;

	ALBEDO = color;
	EMISSION = emis + color * self_glow;
	ROUGHNESS = rough;
	METALLIC = 0.3;
}
