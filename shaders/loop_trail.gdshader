// loop_trail.gdshader – Lichtspur der Salto-Wende (traffic.gd, erster Plan): zwei dünne Bänder unter den
// Schwebefeldern zeichnen den Looping nach. Das Mesh baut traffic EINMAL beim Abheben (UV.x = Loopingwinkel / 2π,
// UV.y quer über das Band); je Bild ändert sich nur das Instanz-Uniform head (wo der Wagen gerade ist). Hinter dem
// Kopf verblasst die Spur über TAIL, vor ihm ist nichts. Nach dem Aufsetzen blendet fade aus.
// Additiv und unbeleuchtet wie fx_additive; die Farbe (tint = Schwebefeldfarbe × LOOP_TRAIL_ENERGY) bleibt mit dem
// weichen Querprofil unter der Glow-Schwelle 1,6 – kein weißer Strich, nur ein farbiger Hauch.
// SCHRAUBE (twist = zwei Drehfenster / 2π, Hochziehen und Sturz – loop_turn Runde 4): Dort leuchtet die Spur TWIST_BOOST-mal so hell und bleibt länger stehen – die
// beiden Bänder winden sich im Sturz sichtbar umeinander. Die Prüfung sah den stürzenden Wagen von oben 0,5 s lang
// nur als dunkles Knäuel („die Halbrolle liest sich als Taumeln“); die Schraube macht die Drehung lesbar. Der Kern
// darf dort die Glow-Schwelle knapp überschreiten (ein leichter Schein um die Schraube, gewollt).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float head = 0.0;
instance uniform float fade = 1.0;
instance uniform vec3 tint = vec3(0.3, 0.6, 1.0);
instance uniform vec4 twist = vec4(-1.0);

const float TAIL = 0.3;
const float TWIST_TAIL = 0.45;
const float TWIST_BOOST = 1.9;

void fragment() {
	float u = UV.x;
	// Drehfenster mit weichen Rändern (0 außerhalb)
	float in_twist = max(
		smoothstep(twist.x - 0.02, twist.x + 0.03, u) * (1.0 - smoothstep(twist.y - 0.03, twist.y + 0.02, u)),
		smoothstep(twist.z - 0.02, twist.z + 0.03, u) * (1.0 - smoothstep(twist.w - 0.03, twist.w + 0.02, u)));
	float tail = mix(TAIL, TWIST_TAIL, in_twist);
	float along = smoothstep(head - tail, head, u) * step(u, head + 0.004);
	float across = clamp(1.0 - abs(UV.y - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = tint * (along * along * across * fade) * (1.0 + (TWIST_BOOST - 1.0) * in_twist);
}
