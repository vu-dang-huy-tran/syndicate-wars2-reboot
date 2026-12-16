// interior_cone.gdshader – SICHTBARER LICHTKEGEL unter einer Deckenlampe (Config.INTERIOR_LIGHT_CONES).
//
// WARUM NICHT light_beam.gdshader (der Shader der Suchscheinwerfer): Der ist für SCHMALE Kegel gebaut –
// ein Suchscheinwerfer hat 4 Grad halben Öffnungswinkel, seine Kegelwand steht fast senkrecht, und sein
// core = pow(|dot(NORMAL, VIEW)|, 1.5) löscht darum alles außer dem Umriss. Eine Deckenlampe hat 30 bis 58
// Grad. Ihre Kegelwand liegt damit FAST WAAGERECHT, ihre Normale zeigt aus 50 Grad Kameraneigung direkt in
// die Kamera, und derselbe Term wird über die GANZE Kegelfläche zu 1. Gemessen: Der Kegel deckte den
// kompletten Lichtfleck (8 m Durchmesser) additiv ab, doppelt wegen cull_disabled, dazu die Überlappung mit
// den Nachbarkegeln – jede Etage hatte weiße Flecken mit Bloom-Hof, in denen die Möbel verschwanden.
//
// RICHTIG HERUM: Durch einen Lichtschacht sieht man QUER hindurch am meisten Staub – er ist an seinem
// UMRISS hell und in der Mitte durchsichtig. Deshalb gewichtet dieser Shader mit 1 - |dot(NORMAL, VIEW)|,
// also genau andersherum als der Suchscheinwerfer.
//
// OBEN IST OBEN: Die Helligkeit entlang des Schachts hängt an der OBJEKTHÖHE, nicht an UV.y. An welchem
// Ende eines CylinderMesh UV.y = 1 liegt, ist leicht zu verwechseln – beim ersten Versuch war der Kegel
// unten hell und oben dunkel, also genau verkehrt, und am Boden stand statt eines Schachts eine leuchtende
// Scheibe. VERTEX.y ist eindeutig: +cone_height/2 ist die Lampe, -cone_height/2 der Fußboden.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 beam_color : source_color = vec3(0.8, 0.9, 1.0);
uniform float intensity = 0.45;
uniform float cone_height = 2.85;   // = building_interiors.FLOOR_LIGHT_HEIGHT
uniform float base = 0.18;          // Restanteil am unteren Ende: ohne ihn endet der Schacht im Nichts

varying float v_up;

void vertex() {
	v_up = clamp(VERTEX.y / max(cone_height, 0.001) + 0.5, 0.0, 1.0);   // 1 = Lampe, 0 = Fußboden
}

void fragment() {
	float along = mix(base, 1.0, pow(v_up, 1.4));
	// Streifwinkel: hell nur dort, wo die Kegelwand von der Seite getroffen wird.
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = beam_color * intensity * along * pow(rim, 2.2);
}
