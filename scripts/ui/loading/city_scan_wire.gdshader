// city_scan_wire.gdshader – HOLO-SCAN DER STADT nach dem Durchbruch (city_scan_wire.gd, Drehbuch ORBITAL INSERTION in
// loading_view.gd): jedes Haus um den Trupp wächst als Drahtquader in Fraktionsfarbe vom Grundriss auf seine Höhe, in
// einer Welle, die mit SCAN_SPEED vom Trupp ausläuft (dieselbe wie die Landewelle des Rasters). Eine helle Linie klettert
// jeden Quader hinauf, das Dach blitzt, wenn er steht; später blendet er von unten nach oben aus, und das echte Haus
// „materialisiert“ sich darin.
//
// JE ECKPUNKT (CUSTOM0): x = Verzögerung (s ab Wellenstart = Abstand / SCAN_SPEED), y = Unterkante, z = Oberkante (Welt-
// höhe, m), w = 1 für die Dachecken (die wandern mit), 0 für den Grundriss. Das Netz liegt in Weltkoordinaten (Knoten ohne
// Verschiebung). Additiv, ohne Tiefentest, ohne Nebel – die Linien liegen über allem (der Radius bleibt darum klein und
// die Helligkeit fällt mit dem Abstand).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.3, 0.95, 1.0, 1.0);
uniform float scan_t = -10.0;       // Sekunden seit dem Wellenstart
uniform float fade = 0.0;           // Gesamthelligkeit 0..1 (0 = gezeichnet, aber unsichtbar: Vorwärmen)
uniform float out_k = 0.0;          // Ausblenden von unten nach oben 0..1
uniform float rise = 0.42;          // so lange wächst ein Quader (s)
uniform vec2 squad = vec2(0.0);     // Trupp (Welt x, z)
uniform float radius = 280.0;

varying float v_hn;      // Höhenanteil längs der Kante: 0 Grundriss, 1 (wanderndes) Dach
varying float v_k;       // Fortschritt des Wachsens 0..1
varying float v_flash;   // Dachblitz nach dem Stehen
varying float v_fall;    // Helligkeit nach dem Abstand zum Trupp

void vertex() {
	float delay = CUSTOM0.x;
	float k = smoothstep(delay, delay + rise, scan_t);
	v_k = k;
	v_hn = CUSTOM0.w;
	if (CUSTOM0.w > 0.5) {
		VERTEX.y = mix(CUSTOM0.y, CUSTOM0.z, k);
	}
	float since = scan_t - (delay + rise);
	v_flash = since >= 0.0 ? exp(-since * 7.0) : 0.0;
	v_fall = mix(1.0, 0.28, smoothstep(30.0, radius, length(VERTEX.xz - squad)));
}

void fragment() {
	float shown = smoothstep(0.0, 0.04, v_k);
	// Abtastlinie: am Dach am hellsten, der Grundriss nur ein Hauch
	float scan = mix(0.22, 1.0, pow(v_hn, 3.0)) * (1.0 + 1.5 * (1.0 - v_k) * v_hn);
	float roof = v_flash * v_hn * 2.4;
	float keep = smoothstep(out_k - 0.12, out_k + 0.02, v_hn) * (1.0 - smoothstep(0.98, 1.0, out_k));
	vec3 c = mix(tint.rgb, vec3(1.0), 0.25 + 0.5 * v_flash * v_hn);
	ALBEDO = c * (scan + roof) * v_fall * fade * keep * shown * 0.9;
}
