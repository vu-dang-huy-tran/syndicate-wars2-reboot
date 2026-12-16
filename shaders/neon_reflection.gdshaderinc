// neon_reflection.gdshaderinc – Stilisierte Spiegelung einer nächtlichen Neon-Großstadt für Glas.
// Echte Spiegelungen zeigen aus der Vogelperspektive fast nur die dunkle Straße; dieses Spiegelbild
// ist immer lesbar: Skyline mit Fensterlichtern und Leuchtreklamen, Himmelsschein, Lichter der Straße.
// Die Weltposition verschiebt das Bild – beim Kameraschwenk oder fahrenden Auto gleitet es über das Glas.
//   u: waagerechte Position im Spiegelbild (Einheit: ein Gebäude), v: Höhe (-1 Straße … 0 Horizont … 1 Himmel)

const vec3 NR_NEON[5] = vec3[](
	vec3(0.0, 0.85, 1.0), vec3(1.0, 0.2, 0.7), vec3(0.6, 0.3, 1.0), vec3(1.0, 0.55, 0.1), vec3(0.2, 1.0, 0.5));

float nr_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Waagerechte Koordinate aus Spiegelrichtung und Weltposition
float neon_reflection_u(vec3 dir, vec3 world_pos) {
	return (atan(dir.x, dir.z) / 6.28318 + 0.5) * 36.0 + (world_pos.x + world_pos.z) * 0.6;
}

vec3 neon_reflection(float u, float v) {
	float column = floor(u);
	float x = fract(u);
	float height = 0.08 + nr_hash(vec2(column, 3.0)) * 0.45;
	vec3 neon = NR_NEON[int(nr_hash(vec2(column, 7.0)) * 5.0)];

	// Himmel: dunkles Violett, über dem Horizont farbiger Lichtschein der Stadt
	vec3 col = mix(vec3(0.12, 0.07, 0.2), vec3(0.03, 0.03, 0.08), clamp(v * 1.5, 0.0, 1.0));
	col += neon * 0.35 * exp(-max(v, 0.0) * 5.0);

	if (v < 0.0) {
		// Straße: dunkel mit verschwommenen Lichtstreifen von Laternen und Autos
		float streak = exp(-abs(fract(u * 0.7) - 0.5) * 18.0);
		col = vec3(0.02, 0.02, 0.04) + neon * streak * 0.35 * exp(v * 3.0);
	} else if (v < height && x > 0.08 && x < 0.92) {
		// Gebäude-Silhouette mit Fensterraster
		col = vec3(0.05, 0.045, 0.09) + neon * 0.04;
		vec2 cell = vec2(floor(x * 8.0), floor(v * 140.0));
		vec2 in_cell = vec2(fract(x * 8.0), fract(v * 140.0));
		float window = step(0.25, in_cell.x) * step(in_cell.x, 0.8) * step(0.3, in_cell.y) * step(in_cell.y, 0.75);
		float lit = step(0.5, nr_hash(cell + column * 13.0));
		vec3 warm = mix(vec3(1.0, 0.8, 0.55), neon, nr_hash(cell + 91.0));
		col += warm * window * lit * 0.9;
		// Leuchtreklame quer über das Gebäude
		float sign_row = step(0.35, nr_hash(vec2(column, 11.0)));
		float band = step(height * 0.55, v) * step(v, height * 0.55 + 0.012);
		col += neon * band * sign_row * 2.0;
	}
	return col;
}
