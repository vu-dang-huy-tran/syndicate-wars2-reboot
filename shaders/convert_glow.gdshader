// convert_glow.gdshader – "Neural Override": Eine Figur wird vom Persuadertron bekehrt. Der Chip übernimmt das
// Gehirn, und Licht flutet den Körper VON INNEN: erst ein weißglühender Punkt in der Brust, dann läuft eine dünne
// weiße Front nach außen bis in Hände, Füße und Kopf, dahinter ist der Körper tiefblau mit pulsierenden Adern.
// Danach zieht sich das Blau zurück, und die Figur sieht wieder aus wie vorher – das Leuchten gibt es NUR einmal
// beim Bekehren (Wunsch des Spielers; die frühere Dauer-Markierung auf Rumpf und Kopf ist raus). Gesteuert wird
// alles von scripts/effects/conversion_fx.gd.
//
// WARUM ALS material_overlay: Die Figuren-Materialien sind geteilt und gecacht (material_library.character()) –
// wer deren Emission oder next_pass anfasst, lässt hunderte Figuren derselben Farbe mitleuchten. Das Overlay
// zeichnet dieselben Meshes (dieselbe LOD-Stufe, dieselbe Tiefe) ein zweites Mal und lässt die Basis unberührt.
// Je bekehrter Figur gibt es EIGENE ShaderMaterial-Instanzen mit schlichten Uniforms (keine instance uniforms):
// Die sind auf Overlays weniger erprobt, teilen sich den globalen Instanzpuffer und kollidieren über gleiche Namen
// mit anderen Shadern derselben Instanz (heat im Verkohlungs-Shader, progress in der Druckwellen-Linse).
//
// WARUM blend_mix MIT DECKUNG STATT blend_add: Die Figur soll wirklich blau/weiß WERDEN, nicht einen Schein oben-
// drauf bekommen. Additiv hinge das Ergebnis an der Kleidung: ein weißes Hemd (beleuchtet ~0,8) plus Blau 1,0 läge
// über der Bloom-Schwelle 1,6 und blühte zum formlosen Fleck, ein schwarzer Mantel bliebe fast unsichtbar. Mit
// Deckung ist die Helligkeit genau das, was hier steht – das Helligkeitsbudget ist damit planbar. Gerechnet wird
// intern vormultipliziert (Farbe * Deckung) und mit "über" geschichtet, am Ende zurück in ALBEDO/ALPHA.
// depth_draw_never + gleiche Geometrie: Der Tiefentest gegen den schon gezeichneten Körper lässt nur die vorderste
// Fläche je Bildpunkt durch, also überlagern sich die Teile einer Figur nicht doppelt.
//
// HELLIGKEITSBUDGET (siehe Gedächtnis look-lighting-pipeline): Glow-Schwelle 1,6 (Godot misst den hellsten KANAL),
// AgX wäscht Flächen über ~2,5 zu Weiß aus, der Teal/Orange-LUT schiebt blasses Eisblau ins Grau. Darum:
//   Körperfüllung <= ~1,3 im Blaukanal, Blau bleibt überall der stärkste Kanal,
//   nur die 12–15 cm schmale Front (~2,05) und der Glutpunkt in der Brust (~1,9) dürfen kurz blühen.
// Die Farben sind LINEARE Werte (kein source_color), weil das Budget in linearen HDR-Werten gerechnet ist.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 deep_color = vec3(0.15, 0.35, 1.0);   // tiefes, gesättigtes Blau der Füllung
uniform vec3 hot_color = vec3(0.7, 0.92, 1.0);     // heißes Eisblau-Weiß der Front und der Adern
uniform vec3 core = vec3(0.0);                     // Welt: Brustmitte (wird je Schritt nachgeführt, die Figur kann sich bewegen)
uniform float reach = 1.15;                        // m von der Brust bis zur fernsten Stelle (Fußspitze, erhobene Hand)
uniform float progress = 0.0;                      // 0..1 Lauf der Front von der Brust nach außen (1 = über alles hinweg)
uniform float ignite = 0.0;                        // 0..1 Glutpunkt in der Brust + Licht, das durch den Körper scheint
uniform float edge_gain = 0.0;                     // 0..1 Stärke der weißen Front (beim Zurückweichen aus)
uniform float flare = 0.0;                         // 0..1 Höhepunkt: der ganze Körper kurz blauweiß
uniform float level = 0.0;                         // 0..1 Gesamtstärke des Übergangs

varying vec3 v_world;
varying vec3 v_local;

// Wertrauschen wie char_noise in charred.gdshader (eigene Namen, damit nichts kollidiert, falls ein Shader beide
// Dateien einmal per include zusammenführt).
float cv_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float cv_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(cv_hash(i + vec3(0, 0, 0)), cv_hash(i + vec3(1, 0, 0)), f.x),
				   mix(cv_hash(i + vec3(0, 1, 0)), cv_hash(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(cv_hash(i + vec3(0, 0, 1)), cv_hash(i + vec3(1, 0, 1)), f.x),
				   mix(cv_hash(i + vec3(0, 1, 1)), cv_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Adern in TEIL-Koordinaten, auf Meter skaliert: Sie kleben am Unterarm, am Rumpf, am Kopf und wandern mit.
	// Weltkoordinaten ließen das Muster über die laufende Figur gleiten, als zöge sie durch ein Gitter. Die Skalierung
	// aus der Modellmatrix macht aus den Mesh-Einheiten Meter (die Figur ist mit s = Größe / 1,8 skaliert), damit die
	// Aderdichte auf jedem Teil gleich ist; die Drehung bleibt draußen, sonst glitten die Adern beim Armschwung.
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_local = VERTEX * scale;
}

void fragment() {
	// Durchleuchtet wie Milchglas: Wo man senkrecht auf die Fläche schaut (Mitte eines Arms), ist am wenigsten Stoff
	// zwischen Licht und Auge – dort ist es hell. Am Umriss (streifender Blick) sattes, dunkleres Blau.
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float facing3 = facing * facing * facing;

	float dm = distance(v_world, core);                 // Meter von der Brustmitte
	float fm = mix(0.10, reach + 0.22, progress);       // Front in Metern: startet in der Brust, endet hinter der Fußspitze
	float ahead = dm - fm;                              // > 0: die Front ist hier noch nicht angekommen

	// ADERN: Höhenlinien des Rauschens bei 0,5 ergeben geschwungene, dünne Linien – zwei Sätze für ein Geflecht.
	// Absichtlich GROSS (2,0 bzw. 3,7 je Meter, also Zellen von 27–50 cm): feines Rauschen flimmert auf einer
	// 30 Bildpunkte großen Figur. Die Linienbreite ist mindestens ~1 Bildpunkt (fwidth), sonst zerlegt das
	// Bayer-Dithering der Palette sie in Punkte. Ist die Figur so klein, dass selbst das die halbe Fläche füllen
	// würde, werden die Adern ausgeblendet statt zu flimmern.
	float n1 = cv_noise(v_local * 2.0);
	float n2 = cv_noise(v_local * 3.7 + vec3(7.31, 1.73, 4.19));
	float w1 = fwidth(n1);
	float w2 = fwidth(n2);
	float l1 = (1.0 - smoothstep(0.0, max(0.035, w1 * 1.25), abs(n1 - 0.5))) * (1.0 - smoothstep(0.07, 0.18, w1));
	float l2 = (1.0 - smoothstep(0.0, max(0.03, w2 * 1.25), abs(n2 - 0.5))) * (1.0 - smoothstep(0.07, 0.18, w2));
	float veins = max(l1, l2 * 0.6);

	// ================= ÜBERGANG =================
	float inside = 1.0 - smoothstep(-0.07, 0.02, ahead);              // hinter der Front: schon übernommen
	float edge = exp(-(ahead * ahead) / (0.075 * 0.075)) * edge_gain; // Gauß mit ~12,5 cm Halbwertsbreite
	float wake = inside * exp(min(ahead, 0.0) / 0.22) * edge_gain;    // Nachglühen direkt hinter der Front: zeigt die Bewegung
	float leak = (1.0 - inside) * exp(-max(ahead, 0.0) / 0.16) * edge_gain; // Licht, das der Front durch den Stoff vorauseilt
	float inner = ignite * exp(-dm / 0.38);                           // Glut in der Brust scheint schwach durch den ganzen Körper
	float spot = ignite * exp(-(dm * dm) / (0.19 * 0.19));            // der weißglühende Punkt selbst
	float fall = 1.0 - 0.25 * clamp(dm / reach, 0.0, 1.0);            // Brust am hellsten, Hände und Füße etwas dunkler
	float pulse = 0.55 + 0.45 * sin(TIME * 7.0 - dm * 11.0);          // Signale laufen die Adern entlang nach außen

	vec3 fill = deep_color * (0.45 + 0.45 * facing) + hot_color * 0.22 * facing3;
	fill = fill * fall + mix(deep_color, hot_color, 0.55) * veins * pulse * 0.5 + hot_color * wake * 0.35;
	// Höhepunkt: blauweiß, aber knapp UNTER der Bloom-Schwelle – sonst verliert die Figur ihre Form. Den Knall
	// liefern Ring, Funken, Schale und Licht aus conversion_fx.gd.
	fill = mix(fill, hot_color * 1.45 + vec3(0.1), flare * 0.8);

	// Schichten, vormultipliziert: Füllung, davor das vorauseilende Licht, darüber Glutpunkt und Front.
	vec3 p = fill * inside * 0.9;
	float a = inside * 0.9;   // 10 % Basis scheint durch: Falten und Kanten der Kleidung bleiben lesbar
	float glow_a = clamp(max(leak * 0.5, inner * 0.42), 0.0, 1.0) * (1.0 - inside);
	p += deep_color * (0.55 + 0.6 * facing) * glow_a;
	a += glow_a;
	float spot_a = clamp(spot * (0.45 + 0.55 * facing), 0.0, 1.0);
	vec3 spot_col = mix(hot_color, vec3(1.0), 0.3) * (1.1 + 0.8 * facing3);
	p = spot_col * spot_a + p * (1.0 - spot_a);
	a = spot_a + a * (1.0 - spot_a);
	float edge_a = clamp(edge, 0.0, 1.0) * 0.95;
	p = (hot_color * 1.85 + vec3(0.2)) * edge_a + p * (1.0 - edge_a);   // weißer Kern NUR in der Front
	a = edge_a + a * (1.0 - edge_a);
	p *= level;
	a *= level;
	ALPHA = clamp(a, 0.0, 1.0);
	ALBEDO = p / max(a, 0.0001);
}
