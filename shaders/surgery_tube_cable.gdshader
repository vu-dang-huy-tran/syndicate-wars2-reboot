// surgery_tube_cable.gdshader – Die KABEL in der OP-Röhre (scripts/effects/surgery_tube.gd, Abschnitt KABEL).
// Nutzer 2026-10-13: „In der Röhre sieht man auch VIELE KABEL, die zum Agenten gehen.“
//
// EIN Netz für alle Kabel (surgery_tube._cable_mesh_get): je Kabel Ringe aus wenigen Ecken, Eckpunkt = (cos, sin, 0) des
// Querschnitts, UV.x = t entlang des Kabels (0 = Aufhängung am Ring unter dem Gehäuse, 1 = Stecker am Körper), UV.y = Nummer
// des Kabels. Die Lage rechnet dieser Vertex-Shader: Achse = quadratische Bézierkurve Aufhängung (cab_a) -> Kontrollpunkt
// (cab_c: Durchhang nach unten und außen, Schwanken) -> Ende (cab_b), Querschnitt senkrecht zur Tangente. GDScript schreibt
// je Bild nur die drei Felder – keine Knoten je Kabelstück, keine Netzerzeugung.
// Eingezogen: Radius (cab_a.w) 0 – alle Ecken fallen in einen Punkt, es entsteht nichts.
// NUR SCHATTEN: undurchsichtig, dunkel, unbeleuchtet. Die Kabel stehen damit im Tiefenpuffer, und das Milchglas
// (surgery_tube_glass.gdshader) malt sie als Schattenlinien – genau wie den Roboterarm. Direkt sieht man sie nie: Sie sind
// nur da, solange die Röhre dicht ist, und hängen unter dem Gehäuse.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 cab_a[14];                // = surgery_tube.CABLES. Aufhängung (Röhrenraum = Modellraum), w = Radius (0 = eingezogen)
uniform vec4 cab_c[14];                // Kontrollpunkt der Kurve
uniform vec4 cab_b[14];                // Ende am Körper, w = Stecker (0..1)
uniform vec3 color = vec3(0.025, 0.03, 0.035);

void vertex() {
	int i = clamp(int(UV.y + 0.5), 0, 13);
	vec4 a = cab_a[i];
	vec4 b = cab_b[i];
	vec3 c = cab_c[i].xyz;
	float t = UV.x;
	float u = 1.0 - t;
	vec3 p = u * u * a.xyz + 2.0 * u * t * c + t * t * b.xyz;
	vec3 tangent = 2.0 * u * (c - a.xyz) + 2.0 * t * (b.xyz - c);
	if (dot(tangent, tangent) < 1.0e-8) {
		tangent = vec3(0.0, -1.0, 0.0);
	}
	tangent = normalize(tangent);
	vec3 ref = abs(tangent.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 side = normalize(cross(tangent, ref));
	vec3 up = cross(tangent, side);
	// Stecker: das letzte Stück (t >= 0,97, siehe surgery_tube.CABLE_TS) fast doppelt so dick
	float r = a.w * (1.0 + 0.9 * step(0.97, t) * b.w);
	vec3 ring = side * VERTEX.x + up * VERTEX.y;
	VERTEX = p + ring * r;
	NORMAL = ring;
}

void fragment() {
	ALBEDO = color;
}
