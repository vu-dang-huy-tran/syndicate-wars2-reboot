// lab_code_screen.gdshader – PROGRAMMCODE auf den Bildschirmen des CYBER LABS (Nutzer 2026-10-13: „Man sieht Bildschirme im
// Labor mit Programm Code. Was scrollt“). Gesetzt von scripts/world/code_screen.gd, nur in interior_kit._furnish_cyberlab.
//
// WAS MAN SIEHT: einen Editor im Dunkeln. Links Zeilennummern hinter einem Trennstrich, daneben Code in Funktionen – Kopfzeile
// mit Schlüsselwort, eingerückter Rumpf, darin ein innerer Block eine Stufe tiefer, „return“, Leerzeilen dazwischen, ab und zu
// ein Kommentar (gedämpft) oder eine Zeichenkette (Gegenfarbe). Der Text läuft WEICH nach oben; die unterste Zeile wird gerade
// getippt, dahinter blinkt der Cursor, die Zeile ist leicht hinterlegt. Hier und da ein Haltepunkt (Zeile hinterlegt, roter
// Punkt in der Nummernspalte), auf großen Schirmen eine Statusleiste, und alle 15 bis 25 Sekunden springt ein Übersetzungs-
// kasten mit Titel und Fortschrittsbalken auf. Darüber feine Rasterzeilen, ein Auffrischbalken und dunklere Ränder.
//
// GRÖSSE: Ein Schirm ist aus der Spielkamera klein – die Wandkonsole (1,3 x 0,5 m) ist bei Zoom 36 rund 53 x 16 Bildpunkte groß,
// beim nächsten Zoom 12 etwa 160 x 48. Eine Zeile (line_pitch 5 cm) ist also 1,6 bis 5 Bildpunkte hoch, ein Zeichen 1 bis 3
// breit. Ein Schriftatlas lohnt sich darum NICHT: Selbst bei Zoom 12 wäre ein Buchstabe 2 x 3 Bildpunkte – Brei, der beim
// Scrollen flimmert. Was trägt, sind GLYPHENBALKEN: Wortlängen, Einzug, Leerzeilen und Farben. Daraus liest das Auge „Code“,
// auch aus der Ferne. Lücken zwischen den Zeichen kommen nur dazu, wo ein Zeichen mehrere Bildpunkte breit ist.
// FLIMMERFREI: Alles ist über den Bildpunkt gefiltert (Kastenfilter aus fwidth, cs_cover). Jede Wortkante zählt nur mit dem
// Anteil, den sie vom Bildpunkt überdeckt, und reicht der Bildpunkt über mehr als eine Zeile, gehen die Nachbarzeilen mit ein.
// Ohne das zerfällt ein scrollender Text aus der Ferne in flackernde Moiré-Streifen.
//
// LEUCHTEN (look-lighting-pipeline): Glow-Schwelle 1,6, große Leuchtflächen 0,8 bis 2,0. Hier leuchten nur die Zeichen (glow
// x Farbe, kein Farbkanal über 1,0 -> höchstens 1,3) und der Cursor (knapp an der Schwelle: ein Funke, kein Fleck). Der Grund ist
// fast schwarz – der Schirm blüht nicht als Fläche auf, er bleibt ein dunkles Fenster mit leuchtender Schrift. NICHT unshaded:
// Godot 4 verwirft dort EMISSION (siehe ad_poster.gdshader); die Leuchtkraft steht in EMISSION, ALBEDO ist dunkles Glas.
//
// WELCHE SEITE: Die Schirme sind flache Quader (MeshFactory.box). Vorderseite = die Fläche quer zur DÜNNSTEN Achse auf deren
// NEGATIVER Seite – bei den Möbelstücken des Baukastens zeigt +Z zur Wand, die Raumseite ist -Z; ein quer stehender Schirm
// (Laborbank) schaut nach -X. Die Halbmaße liest der Vertex-Shader aus den Ecken (|VERTEX|), also ohne Uniform: derselbe Shader
// passt auf jede Schirmgröße, Zeilen und Zeichen bleiben überall gleich groß (Meter, nicht UV). Die Kanten sind dunkles
// Gehäuse – vorher leuchteten alle sechs Seiten. Schaut ein Schirm zur +Z-Seite seines Stücks (Empfangstresen: Die
// Kraft sitzt auf +Z), dreht code_screen.gd ihn beim Bau um 180° – derselbe Quader, nur die Leseseite wechselt.
// DOPPELSEITIG (Look-Prüfung 2026-10-13): Mit dunkler Rückseite zeigte die Standardkamera (Gierwinkel 45°) im Labor mit drei
// Wissenschaftlern nur 2 von 8 Schirmen von vorn – Empfang, Behandlungsplätze an der kameranahen Wand und die Wandkonsole dort
// waren schwarze Kästen, und der Nutzerwunsch heißt „man SIEHT Bildschirme mit Code“. Darum trägt auch die Rückseite den Code
// (für den Betrachter nicht gespiegelt), nur die Kanten bleiben Gehäuse. Zurück auf einseitig: front = Normale nach außen
// auf der NEGATIVEN Seite (thin_z ? -v_nrm.z : -v_nrm.x) und back = false.
//
// JE SCHIRM ANDERS ohne zweites Material: Der Instanz-Parameter screen_seed (code_screen.gd, aus der Lage – kein rng-Wurf)
// wählt Farbschema (grün / cyan / bernstein), Tempo, Zeitversatz, den ganzen Text und die Übersetzungsfenster. 0 = nicht
// gesetzt: dann ein Wurf aus der Weltposition. KEIN _process – der Bildlauf ist eine geschlossene Formel der Zeit (BILDLAUF).
//
// STROM (power_grid.gd, Nutzer 2026-10-13: „keine OP mehr, alles DUNKEL“): Instanz-Uniform powered (Vertrag des Stromnetzes) –
// 1 = Schirm läuft, 0 = kein Strom im Haus: Die Schrift erlischt, das Glas bleibt dunkles Glas. Das Netz setzt es je Schirm über
// set_instance_shader_parameter und stellt beim Wiedereinschalten 1 her (Flackern macht das Netz, nicht der Shader).
shader_type spatial;
render_mode specular_disabled;

instance uniform float screen_seed = 0.0;   // Würfel je Schirm, 1..65521 (code_screen.gd); 0 = aus der Weltposition
instance uniform float powered = 1.0;       // Strom im Haus (power_grid.gd): 1 an, 0 aus

uniform float glow = 1.3;              // Leuchtkraft der Zeichen (Farben höchstens 1,0 je Kanal)
uniform float line_pitch = 0.05;       // Zeilenhöhe in Metern
uniform float char_pitch = 0.026;      // Zeichenbreite in Metern
uniform float bezel = 0.018;           // Rahmen ums Bild in Metern
uniform float speed = 1.0;             // Grundtempo des Bildlaufs in Zeilen je Sekunde (je Schirm 0,55- bis 1,3-fach)
uniform float indent_chars = 3.0;      // Zeichen je Einzugsstufe (Schirme unter 24 Textspalten: 2)

varying vec3 v_pos;
varying vec3 v_nrm;
varying flat vec3 v_half;
varying flat float v_seed;

// --- Würfel -------------------------------------------------------------------------------------------------------------
uint cs_mix(uint x) {
	x = x ^ (x >> 16u);
	x = x * 2146121005u;
	x = x ^ (x >> 15u);
	x = x * 2221713035u;
	x = x ^ (x >> 16u);
	return x;
}

// Wurf 0..1 aus Schirm, Zahl (Zeile, Funktion, Fenster) und Kanal
float cs_rand(uint sd, int a, int b) {
	uint h = cs_mix(sd * 747796405u + uint(a) * 2891336453u + uint(b) * 277803737u);
	return float(h >> 8u) * (1.0 / 16777216.0);
}

// Stammfunktion von (1 - cos x)²: Tempo-Anteil, der zwischen 0 und 4 pendelt und im Mittel 1,5 ist (BILDLAUF)
float cs_burst(float x) {
	return 1.5 * x - 2.0 * sin(x) + 0.25 * sin(2.0 * x);
}

// Anteil des Bildpunkts [x - w/2, x + w/2], den das Intervall [a, b] überdeckt (Kastenfilter)
float cs_cover(float x, float w, float a, float b) {
	return clamp((min(b, x + 0.5 * w) - max(a, x - 0.5 * w)) / w, 0.0, 1.0);
}

// Farbe je Sorte und Schema. Sorten: 0 Text, 1 Schlüsselwort, 2 Zeichenkette, 3 Kommentar, 4 Satzzeichen/Argumente,
// 5 Zeilennummer, 6 Grund. Kein Kanal über 1,0 (siehe LEUCHTEN).
vec3 cs_color(int sort, int scheme) {
	if (scheme == 1) {   // CYAN: Schlüsselwörter magenta, Zeichenketten gelb
		if (sort == 1) return vec3(1.00, 0.42, 0.86);
		if (sort == 2) return vec3(1.00, 0.84, 0.38);
		if (sort == 3) return vec3(0.26, 0.42, 0.58);
		if (sort == 4) return vec3(0.30, 0.62, 0.78);
		if (sort == 5) return vec3(0.16, 0.30, 0.42);
		if (sort == 6) return vec3(0.004, 0.018, 0.04);
		return vec3(0.42, 0.88, 1.00);
	}
	if (scheme == 2) {   // BERNSTEIN: Schlüsselwörter hellgelb, Zeichenketten rotorange
		if (sort == 1) return vec3(1.00, 0.94, 0.62);
		if (sort == 2) return vec3(1.00, 0.42, 0.22);
		if (sort == 3) return vec3(0.52, 0.32, 0.12);
		if (sort == 4) return vec3(0.72, 0.48, 0.18);
		if (sort == 5) return vec3(0.36, 0.22, 0.08);
		if (sort == 6) return vec3(0.035, 0.016, 0.0);
		return vec3(1.00, 0.68, 0.26);
	}
	// GRÜN (Phosphor): Schlüsselwörter fast weiß, Zeichenketten gelb
	if (sort == 1) return vec3(0.82, 1.00, 0.70);
	if (sort == 2) return vec3(1.00, 0.86, 0.34);
	if (sort == 3) return vec3(0.16, 0.44, 0.24);
	if (sort == 4) return vec3(0.22, 0.64, 0.32);
	if (sort == 5) return vec3(0.10, 0.30, 0.16);
	if (sort == 6) return vec3(0.0, 0.03, 0.01);
	return vec3(0.30, 0.96, 0.46);
}

// QUELLZEILE L: Leuchtfarbe an Spalte xc (der Bildpunkt ist cpp Spalten breit), schon mit dem überdeckten Anteil gewichtet.
// typed = Anteil der Zeile, der schon getippt ist (0..1); caret = Spalte hinter dem Getippten; mark = Haltepunkt.
vec3 cs_row(uint sd, int L, float xc, float cpp, float cols, float typed, int scheme, out float caret, out float mark) {
	caret = 0.0;
	mark = 0.0;
	if (L < 0) {
		return vec3(0.0);
	}
	// ZEILENNUMMER rechtsbündig vor dem Trennstrich (höchstens drei Stellen) – auch vor Leerzeilen, wie im Editor
	int number = L + 1;
	float digits = number >= 100 ? 3.0 : (number >= 10 ? 2.0 : 1.0);
	vec3 acc = cs_color(5, scheme) * cs_cover(xc, cpp, -1.2 - digits, -1.2);
	// FUNKTIONEN zu je 12 Zeilen: Kopf, Rumpf eine Stufe tiefer, darin ein innerer Block noch eine tiefer, „return“, dann
	// Leerzeilen – meist eine, selten bis vier (vier von neun Zeilen eines Schirms leer sahen nach Absturz aus, nicht nach
	// Code). Auf breiten Schirmen ist etwa jede dritte Funktion eine Methode (alles eine Stufe tiefer).
	int fn = L / 12;
	int k = L - fn * 12;
	float rb = cs_rand(sd, fn, 11);
	int body = 11 - int(rb * rb * rb * 4.0);
	if (k >= body) {
		return acc;
	}
	// BREITE Schirme (Wandkonsole, ~48 Spalten) bekommen längere Zeilen – mit den kurzen der kleinen Schirme blieb die
	// rechte Hälfte leer
	bool wide = cols > 30.0;
	int kb = 2 + int(cs_rand(sd, fn, 12) * 2.0);        // Kopf des inneren Blocks (if / for)
	int ke = kb + 1 + int(cs_rand(sd, fn, 13) * 3.0);   // letzte Zeile des inneren Blocks
	int kind = 4;   // 1 Kopf, 2 Kommentar, 3 Blockkopf, 4 Anweisung, 5 return, 6 Aufruf
	int depth = 1;
	if (k == 0) {
		kind = 1;
		depth = 0;
	} else if (k == body - 1) {
		kind = 5;
	} else if (k == 1 && cs_rand(sd, L, 14) < 0.45) {
		kind = 2;
	} else if (k == kb) {
		kind = 3;
	} else if (k > kb && k <= ke) {
		depth = 2;
	}
	if (kind == 4 && cs_rand(sd, L, 19) < 0.3) {
		kind = 6;
	}
	if (wide && cs_rand(sd, fn, 15) < 0.33) {   // Methoden nur, wo der Einzug Platz hat
		depth += 1;
	}
	mark = (kind != 1 && cs_rand(sd, L, 16) < 0.045) ? 1.0 : 0.0;
	int count = 3 + int(cs_rand(sd, L, 17) * (wide ? 4.0 : 3.0));   // Anweisung: Name, =, ein bis drei (vier) Ausdrücke
	if (kind == 1) {
		count = 4;
	} else if (kind == 2) {
		count = (wide ? 3 : 2) + int(cs_rand(sd, L, 18) * 4.0);
	} else if (kind == 3) {
		count = 3;
	} else if (kind == 5) {
		count = 2;
	} else if (kind == 6) {
		count = wide ? 3 : 2;
	}
	// auf breiten Schirmen hängt an manchen Anweisungen ein Kommentar (die letzten zwei Token)
	int tail = (wide && kind == 4 && count >= 5 && cs_rand(sd, L, 9) < 0.35) ? count - 2 : 99;
	float spread = wide ? 11.0 : 8.0;
	// Kleine Schirme (Empfang, Behandlungsplatz: 12 bis 16 Textspalten) rücken zwei Zeichen je Stufe ein – mit drei stand der
	// innere Block schon an der rechten Kante
	float x0 = float(depth) * (cols < 24.0 ? 2.0 : indent_chars);
	float reveal = x0 + typed * max(cols - x0, 0.0);
	float x = x0;
	float end = x0;
	for (int i = 0; i < 6; i++) {
		if (i >= count) {
			break;
		}
		float r = cs_rand(sd, L, 20 + i);
		float len = 2.0 + floor(r * r * spread);   // 2..9 (breit 2..12) Zeichen, kurze häufiger
		int sort = 0;
		if (kind == 1) {            // func name(args):
			if (i == 0) {
				sort = 1;
				len = 4.0;
			} else if (i == 1) {
				len = 4.0 + floor(r * 7.0);
			} else if (i == 2) {
				sort = 4;
				len = 2.0 + floor(r * (wide ? 15.0 : 9.0));
			} else {
				sort = 4;
				len = 1.0;
			}
		} else if (kind == 2) {     // # Kommentar
			sort = 3;
			if (i == 0) {
				len = 1.0;
			}
		} else if (kind == 3) {     // if / for Bedingung:
			if (i == 0) {
				sort = 1;
				len = 2.0 + floor(r * 4.0);
			} else if (i == 2) {
				sort = 4;
				len = 1.0;
			}
		} else if (kind == 5) {     // return Wert
			if (i == 0) {
				sort = 1;
				len = 6.0;
			}
		} else if (kind == 6) {     // aufruf(argumente)
			if (i == 0) {
				len = 4.0 + floor(r * 7.0);
			} else {
				sort = 4;
			}
		} else if (i >= tail) {     // ... # Kommentar am Zeilenende
			sort = 3;
			if (i == tail) {
				len = 1.0;
			}
		} else {                    // name = ausdruck
			if (i == 1) {
				sort = 4;
				len = 1.0;
			} else if (i >= 2 && r > 0.8) {
				sort = 2;
			} else if (i >= 2 && r < 0.1) {
				sort = 1;
			}
		}
		float a = x;
		float b = min(x + len, cols);
		acc += cs_color(sort, scheme) * cs_cover(xc, cpp, a, min(b, reveal));
		end = b;
		x = b + 1.0;
		if (x >= cols) {
			break;
		}
	}
	caret = clamp(reveal, x0, end);
	return acc;
}

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
	v_half = abs(VERTEX);   // Quader ohne Unterteilung: jede Ecke trägt die Halbmaße
	float s = screen_seed;
	if (s < 0.5) {
		vec3 w = floor(MODEL_MATRIX[3].xyz * 4.0);
		s = 1.0 + floor(fract(sin(dot(w, vec3(12.9898, 78.233, 37.719))) * 43758.5453) * 65000.0);
	}
	v_seed = s;
}

void fragment() {
	// --- Fläche (siehe WELCHE SEITE) ---
	vec3 hf = v_half;
	bool thin_z = hf.z <= hf.x && hf.z <= hf.y;
	float nrm = thin_z ? v_nrm.z : v_nrm.x;
	float front = abs(nrm);      // beide großen Flächen zeigen Code (DOPPELSEITIG, siehe WELCHE SEITE), Kanten nicht
	bool back = nrm > 0.0;
	vec2 size = thin_z ? 2.0 * hf.xy : 2.0 * hf.zy;
	// Meter ab der oberen linken Ecke, so wie der Betrachter die Fläche sieht – auch von hinten nicht gespiegelt
	// (Blick nach +Z: rechts ist -X, nach -Z: +X; Blick nach +X: rechts ist +Z, nach -X: -Z)
	vec2 face = thin_z ? vec2(back ? v_pos.x + hf.x : hf.x - v_pos.x, hf.y - v_pos.y)
		: vec2(back ? hf.z - v_pos.z : v_pos.z + hf.z, hf.y - v_pos.y);
	vec3 casing = vec3(0.045, 0.05, 0.058);
	vec3 albedo = casing;
	vec3 light = vec3(0.0);
	float rough = 0.55;
	if (front > 0.5) {
		uint sd = uint(v_seed + 0.5);
		float pick = cs_rand(sd, 0, 1);
		int scheme = pick < 0.42 ? 0 : (pick < 0.77 ? 1 : 2);
		vec2 area = max(size - 2.0 * bezel, vec2(0.01));
		vec2 p = face - bezel;   // Meter ab der oberen linken Bildecke
		vec2 fw = max(fwidth(p), vec2(1e-5));
		float inside = cs_cover(p.x, fw.x, 0.0, area.x) * cs_cover(p.y, fw.y, 0.0, area.y);
		// Raster in Zeichen (x) und Zeilen (y)
		float cols_all = area.x / char_pitch;
		float rows_all = area.y / line_pitch;
		float xa = p.x / char_pitch;
		float ya = p.y / line_pitch;
		float cpp = max(fwidth(xa), 1e-4);   // Zeichen je Bildpunkt
		float lpp = max(fwidth(ya), 1e-4);   // Zeilen je Bildpunkt
		float status = rows_all >= 8.0 ? 0.9 : 0.0;   // Statusleiste nur auf großen Schirmen (Wandkonsole)
		float rows = rows_all - status;
		float gutter = cols_all >= 17.0 ? 5.0 : 0.6;  // Spalten der Zeilennummern (kleine Schirme ohne)
		float cols = cols_all - gutter - 0.5;
		float xc = xa - gutter;

		// BILDLAUF: Position s in Zeilen als Formel der Zeit, damit nichts je Bild gerechnet werden muss. Das Tempo ist
		// v · (0,25 + 0,35·(1 - cos w1·t)² + 0,15·(1 - cos w2·t)²): im Mittel v, mal fast stehend (0,25 v – man liest
		// mit), mal ein Schub bis 2,25 v (Ausgabe rauscht durch). Zwei Perioden (9..15 s und 25..42 s), die nie
		// zusammenfallen, und s ist das Integral davon – stetig und nie rückwärts.
		float t = TIME + 600.0 * cs_rand(sd, 0, 3);
		float v = speed * (0.55 + 0.75 * cs_rand(sd, 0, 2));
		float w1 = 0.42 + 0.24 * cs_rand(sd, 0, 4);
		float w2 = 0.15 + 0.10 * cs_rand(sd, 0, 5);
		float s = v * (0.25 * t + 0.35 * cs_burst(w1 * t) / w1 + 0.15 * cs_burst(w2 * t) / w2);
		float q = ya + s;          // Quellzeile an diesem Bildpunkt (läuft mit s nach oben)
		float q_end = rows + s;
		// GETIPPT wird die unterste ganze Zeile: Während sie eine Zeilenhöhe hochrückt, füllt sie sich von links
		int typing = int(floor(q_end)) - 1;
		float typed_now = fract(q_end);
		float blink = step(0.45, fract(TIME * 1.7 + cs_rand(sd, 0, 6)));

		// ZEILEN: die eigene, und reicht der Bildpunkt über mehr als ~0,3 Zeilen, auch die Nachbarn (Kastenfilter)
		vec3 text = vec3(0.0);
		vec3 band = vec3(0.0);
		int L0 = int(floor(q));
		int j0 = lpp > 0.3 ? -1 : 0;
		int j1 = lpp > 0.3 ? 1 : 0;
		for (int j = j0; j <= j1; j++) {
			int L = L0 + j;
			float fl = float(L);
			float vb = cs_cover(q, lpp, fl, fl + 1.0);         // ganze Zeilenhöhe (Hinterlegung)
			if (vb <= 0.0) {
				continue;
			}
			float vg = cs_cover(q, lpp, fl + 0.2, fl + 0.8);   // Schriftband der Zeile
			float typed = L < typing ? 1.0 : (L == typing ? typed_now : 0.0);
			float caret;
			float mark;
			text += cs_row(sd, L, xc, cpp, cols, typed, scheme, caret, mark) * vg;
			if (L == typing) {
				// aktuelle Zeile leicht hinterlegt, Cursorblock hinter dem Getippten
				band += cs_color(0, scheme) * 0.07 * vb;
				text += cs_color(1, scheme) * 1.25 * blink * cs_cover(xc, cpp, caret + 0.15, caret + 1.0)
					* cs_cover(q, lpp, fl + 0.1, fl + 0.9);
			}
			if (mark > 0.0) {
				// HALTEPUNKT: Zeile in der Zeichenkettenfarbe hinterlegt, roter Punkt in der Nummernspalte
				band += cs_color(2, scheme) * 0.12 * vb;
				text += vec3(1.0, 0.22, 0.16) * cs_cover(xc, cpp, -4.6, -3.9) * cs_cover(q, lpp, fl + 0.25, fl + 0.75);
			}
		}
		// Lücken zwischen den Zeichen erst, wenn ein Zeichen gut zwei Bildpunkte breit ist – sonst ihr Mittelwert
		float gaps = mix(0.8, cs_cover(fract(xc), cpp, 0.1, 0.9), 1.0 - smoothstep(0.25, 0.5, cpp));
		float text_area = cs_cover(ya, lpp, -1.0, rows);
		light = cs_color(6, scheme) + (band + text * gaps) * glow * text_area;
		if (gutter > 1.0) {
			light += cs_color(5, scheme) * 0.6 * glow * cs_cover(xc, cpp, -0.6, -0.45) * text_area;   // Trennstrich
		}

		// STATUSLEISTE (große Schirme): heller Modusblock links, dunkle Schrift darin, rechts Zeile:Spalte
		if (status > 0.0) {
			vec3 kw = cs_color(1, scheme);
			float bar = cs_cover(ya, lpp, rows + 0.08, rows_all);
			float mode = cs_cover(xa, cpp, 0.0, 7.0);
			float ink_y = cs_cover(ya, lpp, rows + 0.3, rows_all - 0.22);
			float ink = (cs_cover(xa, cpp, 1.0, 6.0) + cs_cover(xa, cpp, 9.0, 13.0 + 6.0 * cs_rand(sd, 0, 7))
				+ cs_cover(xa, cpp, cols_all - 9.0, cols_all - 1.0)) * ink_y;
			vec3 strip = mix(kw * 0.16, kw * 0.55, mode);
			strip = mix(strip, mix(kw * 0.62, cs_color(6, scheme), mode), clamp(ink, 0.0, 1.0));
			light = mix(light, strip * glow, bar);
		}

		// ÜBERSETZEN: in manchen Fenstern von 15..25 s ein Kasten für ~5 s – Titel („COMPILING“, fertig „DONE“) und Prozent als
		// Balken, darunter der Fortschritt in Zellen; der Code läuft dahinter weiter
		float period = 15.0 + 10.0 * cs_rand(sd, 0, 50);
		float tc = TIME + period * cs_rand(sd, 0, 51);
		float win = floor(tc / period);
		float lt = tc - win * period;
		if (lt < 5.2 && rows >= 4.0 && cs_rand(sd, int(win), 52) < 0.65) {
			vec3 kw = cs_color(1, scheme);
			vec3 tx = cs_color(0, scheme);
			float bw = min(cols_all - 2.0, 26.0);
			float bx0 = 0.5 * (cols_all - bw);
			float bx1 = bx0 + bw;
			float by0 = max(0.4, floor(rows * 0.5) - 1.2);
			float by1 = by0 + 2.6;
			float box = cs_cover(xa, cpp, bx0, bx1) * cs_cover(ya, lpp, by0, by1);
			float inner = cs_cover(xa, cpp, bx0 + 0.35, bx1 - 0.35) * cs_cover(ya, lpp, by0 + 0.14, by1 - 0.14);
			float done = step(3.9, lt);
			float prog = clamp((lt - 0.35) / 3.5, 0.0, 1.0);
			prog = 1.0 - (1.0 - prog) * (1.0 - prog);   // schnell an, langsam ans Ende
			float title_y = cs_cover(ya, lpp, by0 + 0.42, by0 + 1.05);
			float title = cs_cover(xa, cpp, bx0 + 1.2, bx0 + 1.2 + mix(9.0, 4.0, done)) * title_y;
			float pct = cs_cover(xa, cpp, bx1 - 5.2, bx1 - 1.2) * title_y;
			float bar_x0 = bx0 + 1.2;
			float bar_x1 = bx1 - 1.2;
			float bar_y = cs_cover(ya, lpp, by0 + 1.45, by0 + 2.1);
			float filled_to = bar_x0 + floor(prog * (bar_x1 - bar_x0));
			float fill = cs_cover(xa, cpp, bar_x0, filled_to) * bar_y;
			float empty = cs_cover(xa, cpp, filled_to, bar_x1) * bar_y;
			vec3 pane = cs_color(6, scheme) * 2.5 + kw * (box - inner) * 0.85;
			pane += kw * title * mix(1.0, 0.6 + 0.4 * blink, done);
			pane += tx * pct * 0.8;
			pane += mix(tx, kw, done) * fill * gaps;
			pane += cs_color(3, scheme) * empty * 0.45 * gaps;
			light = mix(light, pane * glow, box);
		}

		// GLAS: Rasterzeilen (drei je Textzeile, nur wo sie gut zwei Bildpunkte hoch sind – feiner flimmern sie),
		// ein Auffrischbalken, der langsam nach unten wandert, dunklere Ränder und ganz selten ein kurzer Aussetzer
		float scan_amt = 0.12 * (1.0 - smoothstep(0.3, 0.55, lpp * 3.0));
		light *= 1.0 - scan_amt * (0.5 + 0.5 * cos(6.2831853 * ya * 3.0));
		float roll = fract(p.y / area.y * 0.6 - TIME * 0.11 + cs_rand(sd, 0, 8));
		light *= 1.0 + 0.08 * smoothstep(0.88, 1.0, roll);
		vec2 pn = clamp(p / area, 0.0, 1.0);
		float vig = smoothstep(0.0, 0.06, pn.x) * smoothstep(0.0, 0.06, 1.0 - pn.x)
			* smoothstep(0.0, 0.1, pn.y) * smoothstep(0.0, 0.1, 1.0 - pn.y);
		light *= 0.7 + 0.3 * vig;
		light *= 1.0 - 0.25 * step(0.988, cs_rand(sd, int(floor(TIME * 8.0)), 61));
		light *= inside;
		albedo = mix(casing, vec3(0.012, 0.014, 0.018), inside);
		rough = mix(0.55, 0.25, inside);
	}
	ALBEDO = albedo;
	EMISSION = light * clamp(powered, 0.0, 1.0);
	ROUGHNESS = rough;
	METALLIC = 0.0;
}
