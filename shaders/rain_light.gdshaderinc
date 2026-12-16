// rain_light.gdshaderinc – REGEN NIMMT LICHT AN (Regennacht Teil 1, 2026-11-12). Gemeinsamer light()-Zweig von
// rain_drop.gdshader (Tropfen und Spritzer) und rain_veil.gdshader (Lichtregen); Stellwerte in scripts/config.gd (RAIN_LIT_*).
//
// Ein Tropfen ist kein Lambert-Körper: Er streut Licht in alle Richtungen und am stärksten NACH VORN (die Kamera schaut durch
// ihn zur Lampe). NORMAL wird deshalb gar nicht gefragt – ein Tropfen leuchtet auch von hinten angestrahlt auf.
// Schatten nimmt er nicht an (render_mode shadows_disabled in den beiden Shadern): 3000 + 18000 durchsichtige Streifen gegen die
// Schattenkarten wären Arbeit ohne sichtbaren Gewinn.
//
// DECKEL: Ein Laternenkegel liefert 1 m unter dem Kopf rund das Zehnfache eines Neonlichts. Ohne Stauchung wäre das eine nur ein
// weißer Fleck oder das andere unsichtbar. Darum läuft die Summe aller Lichter über eine weiche Kurve
//   f(x) = cap * (1 - exp(-x / cap))       (Steigung 1 bei schwachem Licht, nähert sich cap)
// auf den STÄRKSTEN Kanal, die Farbe bleibt dabei erhalten (ein warmer Kegel wird nicht weiß). light() läuft je Licht einmal und
// es gibt keinen Schritt nach dem letzten Licht – also wird DIFFUSE_LIGHT nach JEDEM Licht gestaucht gehalten und vor dem nächsten
// exakt zurückgerechnet (f ist umkehrbar): Das Ergebnis hängt nicht von der Reihenfolge der Lichter ab.
// cap liegt mit der Deckkraft der Tropfen unter der Glow-Schwelle (Config.GLOW_THRESHOLD 1,6): kein blühender weißer Schleier.

// TROCKENE KÄSTEN: In einem aufgeschnittenen Haus (Etage offen, Hülle nur noch Strichzeichnung) regnet es nicht. Das Höhenfeld
// des Regens kennt das Dach nur, solange es beim letzten Neuzeichnen SICHTBAR war – danach fiel der Regen in die offene Etage,
// und mit Licht im Tropfen leuchtete er dort in den Farben der Raumlampen (im Probebild gesehen). weather.gd meldet darum die
// Kästen der offenen Häuser; ein Tropfen, dessen Mitte in einem Kasten liegt, fällt auf einen Punkt zusammen (nichts zu zeichnen).
// dry_c: xyz = Kastenmitte (Welt), w = x-Anteil der Haus-x-Achse; dry_h: xyz = halbe Kanten, w = z-Anteil der Haus-x-Achse.
const int DRY_MAX = 6;
uniform int dry_count = 0;
uniform vec4 dry_c[DRY_MAX];
uniform vec4 dry_h[DRY_MAX];

// STRICHBREITE IN DER FERNE (nur der Lichtregen setzt thin_ref): Ein 1,3 cm breiter Tropfen ist bei Zoom 36 ein halber Bildpunkt,
// bei Zoom 60 ein Viertel – der Schleier unter den Laternen verschwand beim Herauszoomen (Probebild). Ab thin_ref Metern zur
// Kamera wird der Tropfen darum im selben Maß breiter gezeichnet (höchstens 2,5-fach), im Bild bleibt er gleich breit.
uniform float thin_ref = 0.0;        // 0 = aus (Tropfen und Spritzer bleiben, wie sie waren)

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	if (thin_ref > 0.0) {
		VERTEX.xz *= clamp(length(CAMERA_POSITION_WORLD - center) / thin_ref, 1.0, 2.5);
	}
	for (int i = 0; i < dry_count; i++) {
		vec3 d = center - dry_c[i].xyz;
		vec3 q = vec3(d.x * dry_c[i].w + d.z * dry_h[i].w, d.y, d.z * dry_c[i].w - d.x * dry_h[i].w);
		vec3 a = abs(q) - dry_h[i].xyz;
		if (max(a.x, max(a.y, a.z)) < 0.0) {
			VERTEX = vec3(0.0);
		}
	}
}

uniform float light_gain = 2.8;      // Stärke des angenommenen Lichts
uniform float light_toe = 1.2;       // schwaches Licht zählt weniger: x -> x * x / (x + toe), je Licht
uniform float forward_gain = 1.0;    // Zuschlag bei Gegenlicht (Vorwärtsstreuung), 0 = rundum gleich
uniform float forward_power = 3.0;   // wie eng die Vorwärtskeule ist
uniform float light_cap = 3.0;       // weicher Deckel auf den stärksten Kanal
uniform float moon_gain = 0.1;       // Anteil des gerichteten Lichts beim Blitz (der Blitz läuft über den Mond)
uniform float moon_floor = 0.8;      // gerichtetes Licht bis zu dieser Stärke zählt nicht (Mond 0,31; Blitz bis 6,5)

void light() {
	float facing = max(dot(-LIGHT, VIEW), 0.0);   // 1 = die Lampe steht genau hinter dem Tropfen
	float phase = 1.0 + forward_gain * pow(facing, forward_power);
	// LIGHT_COLOR trägt Energie mal PI (Godot rechnet das Lambert-1/PI sonst selbst heraus)
	vec3 add = LIGHT_COLOR * (ATTENUATION * phase * light_gain / PI);
	if (LIGHT_IS_DIRECTIONAL) {
		// Der MOND selbst hellt den Regen nicht auf: Er scheint überall, damit wäre der Regen im ganzen Bild heller und der
		// Lichtregen überall sichtbar (im ersten Probebild gesehen – doppelt so viele Streifen, „zu laut“). Erst der Blitz
		// (Mond + Config.LIGHTNING_ENERGY) kommt über die Schwelle und lässt den Regen für einen Augenblick aufleuchten.
		float strength = max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)) / PI;
		add *= moon_gain * smoothstep(moon_floor, moon_floor * 4.0, strength);
	}
	// FUSS DER KURVE: Am Rand großer, schwacher Lichter (Warnleuchte eines Einsatzwagens: Energie 4, 11 m) lag sonst eine Glocke
	// aus Hunderten matter Streifen um den Wagen (Probebild) – viel Fläche, wenig Licht. Jedes Licht für sich muss am Ort des
	// Tropfens etwas hergeben, sonst zählt es kaum: x -> x * x / (x + toe). Laternenkegel und der Kern von Neon bleiben, wie sie sind.
	float lit = max(add.r, max(add.g, add.b));
	add *= lit / (lit + light_toe);
	// bisherige Summe aus dem gestauchten Stand zurückrechnen
	float seen = max(DIFFUSE_LIGHT.r, max(DIFFUSE_LIGHT.g, DIFFUSE_LIGHT.b));
	vec3 sum = add;
	if (seen > 0.0001) {
		float raw = -light_cap * log(1.0 - min(seen / light_cap, 0.999));
		sum += DIFFUSE_LIGHT * (raw / seen);
	}
	float peak = max(sum.r, max(sum.g, sum.b));
	if (peak > 0.0001) {
		DIFFUSE_LIGHT = sum * (light_cap * (1.0 - exp(-peak / light_cap)) / peak);
	} else {
		DIFFUSE_LIGHT = vec3(0.0);
	}
}
