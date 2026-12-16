// rain_veil.gdshader – LICHTREGEN (Regennacht Teil 1, 2026-11-12; scripts/effects/rain.gd build_veil, Config.RAIN_VEIL).
// Nachts sieht man Regen nur dort, wo Licht hineinfällt. Die 3000 sichtbaren Tropfen sind dafür zu dünn gesät (im Kegel einer
// Laterne im Mittel anderthalb) – ein Schleier unter der Laterne braucht Dichte. Diese zweite Lage ist dicht, aber ADDITIV und
// ohne Eigenfarbe: Ohne Licht addiert sie Schwarz, ist also unsichtbar, und macht den Regen im Dunkeln nicht lauter.
// Im Licht leuchtet sie in dessen Farbe (rain_light.gdshaderinc, derselbe Deckel wie bei den Tropfen).
// fog_disabled: Der Nebel mischte sonst sein Streulicht in JEDEN Tropfen – additiv läge dann ein grauer Schleier über dem Bild.
shader_type spatial;
render_mode blend_add, depth_draw_opaque, cull_back, shadows_disabled, specular_disabled, ambient_light_disabled, fog_disabled;

uniform float veil_alpha = 0.22;  // Anteil, mit dem das angenommene Licht aufs Bild addiert wird
// ZIELFERNROHR (2026-11-25): Nahausblendung im Visier wie rain_drop.gdshader (scope_world.gd; 0 = aus, bitgleich).
uniform float near_fade = 0.0;

#include "res://shaders/rain_light.gdshaderinc"

void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = veil_alpha * COLOR.a;
	ALPHA *= near_fade > 0.0 ? smoothstep(near_fade * 0.4, near_fade, -VERTEX.z) : 1.0;   // ZIELFERNROHR (2026-11-25)
}
