// specimen_tank_housing.gdshader – Sockel, Deckel, Streben, Rohre und Schild der PRÄPARATTANKS (scripts/world/specimen_tanks.gd).
// Alles Metall eines Tanks ist EIN Mesh mit Vertexfarben (rgb = Grundfarbe, a = Leuchtanteil) und EIN Material je Tönung – ein
// Zeichenaufruf je Tank statt eines Dutzends Zylinder mit eigenem Material.
// power: 1 = in Betrieb; 0,08 = Glas zerschossen (Leuchtband und Sockellicht gehen aus, specimen_tanks.Tank.shatter).
// HELLIGKEIT: Leuchtband am Sockel und Deckelring sind dünne Leisten (a = 1 -> 2,2, darf blühen); die Lichtscheibe im Sockel
// (a ~0,45) und das Schild bleiben unter der Glow-Schwelle 1,6.
// STROM (power_grid.gd, Nutzer 2026-10-13: „no power there any more: everything DARK there“): Instanz-Parameter powered, den
// PowerGrid je Mesh auf 0/1 stellt – ohne Strom glimmt das Leuchten nur noch mit 10 %, der gelbe Lack (unten) mit der Hälfte.
// DECKE (lab_conveyor.gd, Nutzer 2026-10-13: „Tubes are … driven up INTO the ceiling“): Was über ceiling_y (Welt) liegt, fällt
// weg – die Kapsel fährt in den Deckenschlitz, die Unterflasche der Bahn verschwindet mit ihr darin. Der Vorgabewert heißt „keine
// Decke“: Docks, Schlitz und alles andere mit diesem Material setzen ihn nie.
// WARNGELB (Greifband der Nabe, Backen, Unterflasche, Luken der Bahn): Eine Vertexfarbe mit r − b ≥ ~0,5 ist LACK, kein blankes
// Metall – kaum metallisch und mit etwas Eigenleuchten in der eigenen Farbe. Sichtprüfung 2026-10-13: Unter dem türkisen Licht
// des Labors (0,7/0,95/1,0) wurde das alte Gelb (0,6/0,46/0,09) oliv – Grün lag nach der Beleuchtung über Rot.
// Fensterlauf 2026-10-13: Mit 0,2 Eigenleuchten kippten Streifen in grünlichen Lichtpfützen noch ins Oliv (Palette) – jetzt 0,32.
shader_type spatial;
render_mode cull_back;

uniform vec3 tint = vec3(0.2, 1.0, 0.45);
uniform float power = 1.0;
instance uniform float powered = 1.0;
instance uniform float ceiling_y = 100000.0;

varying float v_wy;

void vertex() {
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (v_wy > ceiling_y) {
		discard;
	}
	float paint = smoothstep(0.45, 0.6, COLOR.r - COLOR.b);
	ALBEDO = COLOR.rgb;
	METALLIC = mix(0.55, 0.12, paint);
	ROUGHNESS = mix(0.4, 0.5, paint);
	EMISSION = tint * COLOR.a * 2.2 * power * mix(0.1, 1.0, powered) + COLOR.rgb * paint * 0.32 * mix(0.5, 1.0, powered);
}
