// md_dissolve.gdshaderinc – Molecular Dissolver (MD-9): die Auflösung selbst, gemeinsam für den Körper
// (md_figure.gdshader, md_figure_2s.gdshader) und das Gesicht (face_marks.gdshader, zur Laufzeit ergänzt,
// scripts/effects/dissolve_fx.gd). Alle drei MÜSSEN dieselbe Front rechnen, sonst schwebten Augen und Mund noch
// vor einem Kopf, der schon zu Staub zerfallen ist.
//
// BILD: Die Oberfläche zerfällt in MOLEKÜLZELLEN (3D-Voronoi in Weltkoordinaten, ~7 Zellen je Meter). Vor der Front
// glühen die Zellwände als feines Gitter auf (das Gefüge bricht), jede Zelle hat ihren eigenen Zeitversatz – der
// Körper zerfällt also Zelle für Zelle, nicht als glatte Linie. An der Front brennt ein schmaler, weißglühender
// Saum, dahinter ist nichts mehr (discard). Die Teilchen, die dort abreißen, zeichnet dissolve_fx.gd.
//
// Die Welt steht während der Auflösung still (die Figur ist erstarrt): Weltkoordinaten sind hier stabil, und die
// Teilchen auf der CPU können dieselbe Ankunftszeit ungefähr nachrechnen (Abstand zum Einstich + Zellversatz).
//
// HELLIGKEIT (Gedächtnis look-lighting-pipeline, Glow-Schwelle 1,6 im hellsten Kanal): Gitter höchstens ~1,2,
// nur der 2–3 cm schmale Saum darf mit ~3 blühen – eine dünne Linie verträgt das, eine Fläche nicht.

uniform vec3 md_origin = vec3(0.0, -1000.0, 0.0);  // Welt: Einstichpunkt
uniform float md_front = -1.0;                     // m: alles mit kleinerer Ankunft ist weg
uniform float md_heat = 0.0;                       // 0..1 Stärke des Gitterglühens vor der Front
uniform float md_cells = 7.0;                      // Zellen je Meter
uniform float md_jitter = 0.28;                    // m Ankunftsversatz je Zelle (Zelle für Zelle statt glatter Linie)
uniform vec3 md_hot = vec3(0.55, 1.0, 0.95);       // lineares Cyan-Weiß der Front
uniform vec3 md_deep = vec3(0.05, 0.55, 0.75);     // tiefes Petrol des Gitters

vec3 md_hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

// Voronoi: x = Abstand zum nächsten Zellkern, y = Abstand zur Zellwand (F2 - F1), z = Zufallswert der Zelle
vec3 md_voronoi(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 h = md_hash3(cell + g);
				vec3 r = g + h * 0.85 - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = h.x;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2) - sqrt(d1), id);
}

// Ankunft der Front an diesem Punkt (m). wall = Nähe zur Zellwand (0..1, 1 = auf der Wand).
float md_arrival(vec3 w, out float wall) {
	vec3 v = md_voronoi(w * md_cells);
	wall = 1.0 - smoothstep(0.0, 0.12, v.y);
	return distance(w, md_origin) + v.z * md_jitter + (1.0 - wall) * 0.015;
}

// Ergebnis für einen Bildpunkt: x = gone (1 = verwerfen), yzw = Leuchten (EMISSION, linear)
vec4 md_dissolve(vec3 w) {
	if (md_front < -0.5) {
		return vec4(0.0);
	}
	float wall;
	float arrival = md_arrival(w, wall);
	float ahead = arrival - md_front;          // > 0: die Front ist hier noch nicht angekommen
	if (ahead < 0.0) {
		return vec4(1.0, 0.0, 0.0, 0.0);
	}
	float edge = 1.0 - smoothstep(0.0, 0.05, ahead);                // weißglühender Saum (~5 cm)
	float near = 1.0 - smoothstep(0.0, 0.45, ahead);                 // Heizzone vor der Front
	float flicker = 0.75 + 0.25 * sin(TIME * 41.0 + arrival * 63.0);
	// Gitter und Vorglühen treten unter dem Saum zurück (1 - edge): Addiert lagen sie an der Front über 2,0 und
	// zogen trotz des abgesenkten Saums Lichtstreifen (Prüfbefund 2026-09-26)
	vec3 glow = md_deep * wall * near * near * 1.6 * md_heat * flicker * (1.0 - edge);
	// knapp UNTER 2,0: Deckende Bildpunkte darüber zieht der Umriss-Post-Process zu waagerechten Lichtstreifen
	// (anamorph) – aus Spielhöhe lag dann ein Balken über der Figur. Über 1,6 blüht der Saum trotzdem.
	glow += mix(md_hot, vec3(1.0), 0.35) * edge * 1.9;
	glow += md_hot * near * 0.18 * md_heat * (1.0 - edge);           // die ganze Zone glimmt leicht vor
	return vec4(0.0, glow);
}
