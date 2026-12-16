// impact_particles.gdshader – Physik der Kugel-Einschläge (scripts/combat/impacts.gd, Nutzer 2026-10-07: „bei uzi und maschine
// gun ist der effekt wenn die kugel auf etwas trifft echt hässlich“).
//
// EIN Pool für alle Einschläge der Stadt: impacts.gd hält zwei dauerhafte GPUParticles3D (Leuchten additiv, Materie deckend),
// die NIE von selbst emittieren. Jedes Teilchen kommt über emit_particle() mit allem, was es braucht – kein Knoten je Treffer.
// Darum liest dieser Shader in start() nichts nach und würfelt nichts: Ort, Tempo, Farbe und die Daten unten stehen schon da.
//
// DATEN JE TEILCHEN (von impacts.gd._emit gesetzt, vom Zeichen-Shader gelesen):
//   TRANSFORM[3].xyz  Ort (die Engine zieht ihn nach jedem process() um VELOCITY * DELTA weiter)
//   TRANSFORM[0].xyz  aktuelles Tempo – der Zeichen-Shader kennt VELOCITY nicht, richtet die Funkenstreifen aber danach aus
//   TRANSFORM[1].x    Größe in Metern
//   TRANSFORM[1].y    Bodenhöhe unter dem Einschlag: dort springen Funken, Splitter und Glitzer ab
//   TRANSFORM[1].z    Zufall 0..1 (Drehung, Funkeln)
//   COLOR             rgb = Grundfarbe, a = Verstärkung (Helligkeit bzw. Deckkraft)
//   CUSTOM            x frei, y = Alter in s (läuft hier), z = Sorte + Zufall*0,9 (ganzzahliger Teil = Sorte), w = Lebensdauer in s
// Die Lage-Spalten sind hier REINE DATEN: Die Zeichen-Shader schreiben POSITION selbst und bauen ihr Quad aus Kamera und Tempo.
//
// SORTEN (ganzzahliger Teil von CUSTOM.z):
//   0 FUNKE    glühender Metall-/Steinsplitter: fliegt schnell, fällt im Bogen, springt einmal vom Boden ab
//   1 BLITZ    Mündungsblitz des Einschlags: steht still, lebt zwei, drei Bilder
//   2 GLITZER  Glassplitterchen: fällt, funkelt, springt kaum
//   3 STAUB    Staubwölkchen: bremst stark, steigt ein wenig
//   4 SPLITTER Beton-/Erdkrümel: fällt schwer, springt, rutscht aus
//   5 TROPFEN  Wasserspritzer: fällt, verschwindet unter der Wasserfläche
shader_type particles;

uniform float gravity = 9.8;

void start() {
	// Ohne Emissionsdaten (darf nicht vorkommen – der Knoten emittiert nie selbst) erlischt das Teilchen im ersten Schritt
	if (RESTART_CUSTOM || RESTART_ROT_SCALE) {
		CUSTOM = vec4(0.0);
		TRANSFORM[1] = vec4(0.0);
	}
	CUSTOM.y = 0.0;
}

void process() {
	CUSTOM.y += DELTA;
	float kind = floor(CUSTOM.z + 0.001);
	vec3 pos = TRANSFORM[3].xyz;
	float ground = TRANSFORM[1].y;
	// Je Sorte: Anteil der Schwerkraft, Luftwiderstand, Rückprall am Boden (-1 = keiner), Rutschen nach dem Aufprall
	float fall = 0.0;
	float drag = 0.0;
	float bounce = -1.0;
	float slide = 0.6;
	if (kind < 0.5) {
		fall = 0.75; drag = 1.6; bounce = 0.38; slide = 0.55;
	} else if (kind < 1.5) {
		VELOCITY = vec3(0.0);
	} else if (kind < 2.5) {
		fall = 0.9; drag = 1.4; bounce = 0.2; slide = 0.35;
	} else if (kind < 3.5) {
		fall = -0.035; drag = 3.8;   // leichter Auftrieb: Staub steht und steigt ein wenig
	} else if (kind < 4.5) {
		fall = 1.0; drag = 0.35; bounce = 0.3; slide = 0.5;
	} else {
		fall = 1.0; drag = 0.25;
	}
	VELOCITY.y -= gravity * fall * DELTA;
	VELOCITY *= 1.0 - min(drag * DELTA, 0.6);
	// Aufprall: nur wer von OBERHALB des Bodens kommt (ein Teilchen, das unter seiner Bodenhöhe startet, fällt einfach durch)
	if (bounce >= 0.0 && VELOCITY.y < 0.0 && pos.y >= ground - 0.02 && pos.y + VELOCITY.y * DELTA < ground) {
		VELOCITY.y = -VELOCITY.y * bounce;
		VELOCITY.xz *= slide;
		if (VELOCITY.y < 0.35) {
			VELOCITY.y = 0.0;   // liegt – kein Zittern auf dem Boden
		}
		TRANSFORM[3].y = ground + 0.004;
	}
	TRANSFORM[0].xyz = VELOCITY;
	// Tropfen tauchen ins Wasser: weg, sobald sie unter die Fläche fallen
	if (CUSTOM.y >= CUSTOM.w || (kind > 4.5 && VELOCITY.y < 0.0 && pos.y < ground - 0.03)) {
		ACTIVE = false;
	}
}
