// fog_bank.gdshader – Nebelbank mit echtem Volumen: 3D-Rauschen in zwei Größen formt Schwaden
// mit Lücken, durch die man teilweise hindurchsieht. Die Schwaden ziehen mit dem Wind und wabern,
// zum Rand der Bank und nach oben hin dünnt der Nebel weich aus.
shader_type fog;

uniform sampler3D noise_tex : repeat_enable;          // nahtloses NoiseTexture3D (Werte 0..1)
uniform float density = 0.0;                          // Gesamtdichte, weather.gd blendet sie ein/aus
uniform vec3 albedo : source_color = vec3(0.85, 0.83, 0.95);
uniform vec3 emission : source_color = vec3(0.06, 0.05, 0.09);
uniform vec3 wind = vec3(0.8, 0.0, 0.4);              // m/s, gleiche Richtung wie die Drift der Bank
uniform float noise_scale = 0.07;                     // 1/m: Größe der großen Schwaden (~14 m)
uniform float coverage = 0.45;                        // höher = mehr Lücken
uniform float height_falloff = 0.1;
uniform float ground_y = 0.0;                         // Boden unter der Bank (Gelände, weather.gd); ohne Gelände 0

void fog() {
	vec3 p = WORLD_POSITION;
	// große Schwaden ziehen mit dem Wind, feine Fetzen wabern leicht gegenläufig und steigen auf
	float big = texture(noise_tex, (p - wind * TIME) * noise_scale).r;
	float fine = texture(noise_tex, (p - wind * TIME * 0.6 + vec3(0.0, TIME * 0.35, 0.0)) * noise_scale * 3.3 + vec3(0.37, 0.11, 0.73)).r;
	float shape = big * 0.72 + fine * 0.28;
	float clouds = smoothstep(coverage, coverage + 0.2, shape);

	// weicher Rand: SDF ist innen negativ
	float edge = clamp(-SDF / (min(SIZE.x, SIZE.z) * 0.3), 0.0, 1.0);
	float height = exp(-max(p.y - ground_y, 0.0) * height_falloff);

	DENSITY = density * clouds * edge * height;
	ALBEDO = albedo;
	// Eigenleuchten schwankt mit den feinen Fetzen und nimmt nach oben zu (vom Stadtlicht angestrahlte
	// Oberseiten, dichtere dunklere Kerne) -> die Schwaden wirken plastisch statt flach
	float top = clamp((p.y - OBJECT_POSITION.y) / SIZE.y + 0.5, 0.0, 1.0);
	EMISSION = emission * clouds * (0.4 + 0.9 * fine) * (0.6 + 0.8 * top);
}
