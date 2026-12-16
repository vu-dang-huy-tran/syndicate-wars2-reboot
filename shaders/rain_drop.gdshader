// rain_drop.gdshader – Regentropfen und Spritzer, die das Licht der Umgebung annehmen (Regennacht Teil 1, 2026-11-12;
// scripts/effects/rain.gd, Schalter Config.RAIN_LIT). Vorher: StandardMaterial3D, ungeschattet, überall gleich blau.
//
// GRUNDFARBE = EMISSION: Ohne Licht in der Nähe kommt exakt die alte Farbe heraus (base_color ist source_color wie das
// albedo_color des alten Materials; Umgebungslicht ist abgeschaltet, sonst färbte SDFGI die Grundfarbe um). Das Licht der
// Clusterlichter kommt über light() obendrauf (rain_light.gdshaderinc) – kein Light3D mehr als vorher.
// Deckkraft wie bisher: base_color.a (Tropfen 0,22 – unter 0,2 zerlegt das Paletten-Dithering die Streifen in Punkte).
// COLOR: bei den Tropfen weiß, bei den Spritzern der Farbverlauf aus dem ParticleProcessMaterial (Farbe und Ausblenden).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, shadows_disabled, specular_disabled, ambient_light_disabled;

uniform vec4 base_color : source_color = vec4(0.62, 0.80, 1.05, 0.22);
// ZIELFERNROHR (2026-11-25): Nahausblendung im Visier (scope_world.gd setzt 1,8 m x Vergrößerung, sonst 0 = aus, bitgleich).
// Bei 10x wären Tropfen dicht vor der Linse armdicke Balken quer durchs Bild.
uniform float near_fade = 0.0;

#include "res://shaders/rain_light.gdshaderinc"

void fragment() {
	vec4 base = base_color * COLOR;
	ALBEDO = vec3(1.0);       // das angenommene Licht kommt in seiner eigenen Farbe an
	EMISSION = base.rgb;
	ALPHA = base.a;
	ALPHA *= near_fade > 0.0 ? smoothstep(near_fade * 0.4, near_fade, -VERTEX.z) : 1.0;   // ZIELFERNROHR (2026-11-25)
}
