// car_cabin.gdshader – Innenraum hinter den durchsichtigen Scheiben (vehicle_builder._cabin_info, Knoten "Cabin"): EINE
// Fläche aus den RÜCKSEITEN der Karosserie (cull_front, zur Glas-Hüllmitte um 0,985 gestaucht – kein Flimmern mit dem
// Verkohlen-Material), den Sitzlehnen und einer Bodenplatte. Die Platte deckt die Schwebefelder ab: deren Leuchtkasten
// ragt 1 cm über den Wagenboden und schien sonst durch die Scheibe.
// UNBELEUCHTET und dunkel: Im Probelauf (Run 2) hellten Unterbodenlicht (Schwebefelder) und Blaulicht den beleuchteten
// Kabinenboden lila-weiß auf, und die Insassen verschwanden davor.
// Vertex-Farbe (vehicle_builder setzt sie IMMER): r = 0 Schale/Platte, r = 1 Sitzlehne (etwas heller: leere Plätze
// erkennbar); g = Höhe zwischen Kabinenboden (0) und Dach (1), beim Bau je Modell eingebacken (ein Material für alle).
// Konvexe Lehnen-Quader sehen mit cull_front gleich aus (unbeleuchtet: nur die Silhouette zählt).
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec3 col_low = vec3(0.02, 0.018, 0.026);
uniform vec3 col_high = vec3(0.055, 0.05, 0.068);
uniform vec3 seat_col = vec3(0.085, 0.078, 0.10);

void fragment() {
	ALBEDO = mix(mix(col_low, col_high, clamp(COLOR.g, 0.0, 1.0)), seat_col, COLOR.r);
}
