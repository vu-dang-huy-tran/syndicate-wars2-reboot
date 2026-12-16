// face_marks.gdshader – Das Gesicht der Figuren: Augen, Brauen, Augenhöhlen, Nasenschatten und Mund, gemalt auf
// eine dünne Haut knapp vor dem Kopf (figure_meshes.face_marks, eine Fläche, ein Material, KEIN zusätzlicher Draw Call).
//
// MULTIPLIZIERT DAS BILD DARUNTER (blend_mul) statt eigene Farbe zu decken: Die dunkle Stelle bleibt Haut – mit ihrer
// Farbe (hell bis dunkel), ihrem Licht und dem Eigenleuchten von character() –, nur abgedunkelt. Darum passt ein
// Material zu jeder Hautfarbe, und weiche Schatten (Augenhöhle, Nase) laufen ohne Kante in die Haut aus.
// Früher waren Augen und Brauen dunkle Kügelchen mit character(): aufgehellt, selbstleuchtend, mit Randlicht –
// nach der Palette blassblaue Punkte, und unter einem Bildpunkt groß, also bei Spielzoom schlicht weg.
//
// SPRITE-LESBARKEIT: Bei ZOOM_DEFAULT (36 m) ist der Kopf 8–9 Bildpunkte breit, ein Bildpunkt deckt 2,4 x 3,2 cm des
// Gesichts. Wie im Original-Sprite soll dann jedes Auge EIN dunkler Punkt sein. Die Augen wachsen deshalb mit der
// Bildpunktgröße (fwidth der Gesichtskoordinaten) auf gut einen Bildpunkt: ein kleineres Merkmal trifft nicht
// verlässlich eine Pixelmitte und flackert beim Gehen. Was sich nicht auf einen Punkt zusammenfassen lässt
// (Brauen, Höhlenschatten, Mund), tritt mit der Entfernung zurück, statt als Rauschen zu flimmern.
// Noch weiter weg (ab ~45 m, Kopf unter 6 Bildpunkten, meist schon in der Tiefenunschärfe) blendet das ganze
// Gesicht aus: Zwei harte Augenpunkte auf einem verschwommenen Kopf wären nur noch Rauschen.
//
// FRAUEN (COLOR.r = 1, figure_meshes.face_marks(…, female)): schmalere, leicht gewölbte Brauen statt des geraden
// Strichs, kürzerer Mund ohne hängende Winkel, leichtere Schatten.
//
// Aus der 40-Grad-Kamera kippt das gewölbte Gesicht waagrechte Striche nach außen hoch (die äußeren Enden liegen
// weiter hinten, erscheinen also höher). Die Brauen steigen deshalb nach außen nur 1,5 mm – mehr, und jede Figur
// schaute im Spiel grimmig wie ein Comic-Bösewicht.
shader_type spatial;
render_mode unshaded, blend_mul, fog_disabled, depth_draw_never, cull_back, shadows_disabled;

varying vec2 face;  // Gesichtskoordinaten des Meshes: x quer (± = Seiten), y hoch, Meter bei 1,8-m-Figur

// Tiefen-Vorsprung als Anteil der Entfernung (36 m: 3,6 mm, 70 m: 7 mm, nah: Bruchteile eines Millimeters) – Reserve
// gegen Tiefenrundung und die Detailstufen des Kopfes, die in der Ferne etwas von der glatten Form abweichen. Entlang
// des Sehstrahls verschoben bleibt das Bild an derselben Stelle, nur die Tiefe ändert sich. Klein halten: Mützenschirm,
// Pony und Polizeivisier liegen erst 1–2 cm vor dem Gesicht und müssen es weiter verdecken.
const float DEPTH_BIAS = 0.0001;

void vertex() {
	face = VERTEX.xy;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - DEPTH_BIAS;
	POSITION = PROJECTION_MATRIX * view;
}

// Angenäherter vorzeichenbehafteter Abstand zu einer Ellipse um den Ursprung (innen negativ), in Metern.
float sd_ellipse(vec2 p, vec2 r) {
	float k0 = length(p / r);
	float k1 = length(p / (r * r));
	return k0 * (k0 - 1.0) / max(k1, 1e-6);
}

// Deckung einer Form mit Abstand sd: harte Kante, über aa Meter geglättet.
float fill(float sd, float aa) {
	return 1.0 - smoothstep(-aa, aa, sd);
}

void fragment() {
	vec2 px = max(fwidth(face), vec2(1e-5));          // ein Bildpunkt, auf dem Gesicht gemessen (m)
	float far = smoothstep(0.009, 0.022, px.x);         // 0 bis ZOOM_MIN (12 m), 1 ab ZOOM_DEFAULT (36 m)
	// Kantenglättung nur aus der Nähe; ab ZOOM_MIN harte Kanten wie im Sprite: ein Bildpunkt ist dann Auge oder Haut,
	// nicht halbdunkel (halbdunkle Hauttöne landen in der Palette auf Rot oder Oliv)
	float aa = max(px.x, px.y) * mix(0.35, 0.06, smoothstep(0.003, 0.009, px.x));
	vec2 p = vec2(abs(face.x), face.y);                  // beide Gesichtshälften aus einer Rechnung
	float keep = 1.0;                                    // 1 = Haut unverändert, 0 = schwarz
	float f = COLOR.r;                                   // 1 = Frau (figure_meshes.face_marks)

	// Augenhöhle: weicher Schatten unter dem Brauenbogen – liest sich als tief liegende Augen, nicht als Maske
	float socket = length((p - vec2(0.034, 0.021)) / vec2(0.03, 0.021));
	keep *= 1.0 - 0.26 * (1.0 - smoothstep(0.3, 1.0, socket)) * (1.0 - far);   // FEINER (Nutzer 2026-10-25): vorher 0,4

	// Braue: kräftiger Strich, innen etwas tiefer und dicker (ernster Blick, kein Comic-Zorn), außen spitz auslaufend
	vec2 ba = vec2(0.048, mix(0.0015, 0.004, f));
	vec2 pa = p - vec2(0.013, 0.032);
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	float arch = mix(0.003, 0.005, f) * (1.0 - (2.0 * h - 1.0) * (2.0 * h - 1.0));
	float brow_r = max(mix(mix(0.0030, 0.0016, h), mix(0.0019, 0.0011, h), f), 0.5 * px.y * (1.0 - far));   // FEINER: vorher 0,0048/0,0026 bzw. 0,0030/0,0018
	float brow = fill(length(pa - ba * h - vec2(0.0, arch)) - brow_r, aa);
	keep *= 1.0 - brow * mix(0.62, 0.3, far);

	// Auge: mandelförmig (Oberlid gewölbter als Unterlid), fast schwarz. Wächst auf gut einen Bildpunkt.
	// Beim Wachsen rückt es nach unten (Wange) statt nach oben: Brauen, Pony und Mützenschirm nähmen dem Punkt sonst
	// die Pixelzeile – gemessen bei den Frauen mit Pony (36 m nur noch halbdunkle Augen).
	vec2 grow = 0.62 * px;
	float ry_top = clamp(grow.y, 0.0046, 0.021);   // FEINER: vorher 0,0062
	vec2 q = p - vec2(0.035, 0.0125 - 0.6 * (ry_top - 0.0046));
	float rx = clamp(grow.x, 0.0095, 0.019);   // FEINER: vorher 0,0125
	float ry = q.y > 0.0 ? ry_top : clamp(grow.y, 0.0032, 0.021);
	keep *= 1.0 - mix(0.78, 0.9, far) * fill(sd_ellipse(q, vec2(rx, ry)), aa);
	// Lidstrich: dunkle Kante über dem Auge, außen etwas länger – gibt dem Blick Kontur
	float lid = abs(sd_ellipse(q - vec2(0.0012, -0.0006), vec2(0.0118, 0.0056))) - 0.0008;
	keep *= 1.0 - 0.6 * fill(lid, aa) * step(0.0, q.y) * (1.0 - far);

	// Schatten unter der Nase (die Nase selbst verdeckt die Haut dahinter)
	float under_nose = length((p - vec2(0.0, -0.047)) / vec2(0.013, 0.005));
	keep *= 1.0 - 0.32 * (1.0 - smoothstep(0.2, 1.0, under_nose)) * (1.0 - far);

	// Mund: schmale Linie, Mundwinkel leicht nach unten, dazu der Schatten unter der Unterlippe
	float half_mouth = mix(0.017, 0.014, f);   // FEINER: vorher 0,021/0,016
	float t = min(p.x / half_mouth, 1.0);
	float mouth_y = -0.066 - mix(0.0035, 0.0, f) * t * t;
	float mouth_r = max(mix(0.0013, 0.0007, t * t), 0.4 * px.y * (1.0 - far));
	float mouth = fill(length(vec2(max(p.x - half_mouth, 0.0), p.y - mouth_y)) - mouth_r, aa);
	keep *= 1.0 - mouth * mix(mix(0.5, 0.38, f), 0.12, far);
	float lip = length((p - vec2(0.0, -0.0765)) / vec2(0.014, 0.0045));
	keep *= 1.0 - mix(0.22, 0.12, f) * (1.0 - smoothstep(0.2, 1.0, lip)) * (1.0 - far);

	// Ganz weit weg: das Gesicht blendet aus (siehe Kopf)
	keep = mix(keep, 1.0, smoothstep(0.03, 0.044, px.x));

	// Warme Schatten: tiefes Dunkel verliert etwas Grün und Blau. Sonst landet abgedunkelte helle oder goldene Haut
	// (Zeloten, Agenten) in der Palette auf Oliv- und Petroltönen – grüne Augen statt dunkler.
	ALBEDO = vec3(keep) * mix(vec3(1.0), vec3(1.0, 0.75, 0.77), clamp((1.0 - keep) * 1.4, 0.0, 1.0));
}
