// ad_poster.gdshader – Standbild-PLAKAT auf einer Werbefläche (ad_posters.gd, material_library.poster).
// Anders als video_screen.gdshader zeigt es kein Atlas-Video, sondern ein einzelnes Bild – ein echtes
// Werbeplakat, wie es in dieser Stadt an einer Hochhausfassade hängt.
//
// EINPASSEN: "cover" statt "contain" (wanted_screen.gdshader macht contain, weil dort der rote Warnrand
// zum Fahndungsplakat gehört). Eine Werbefläche soll VOLL sein – schwarze Balken sähen nach Fehler aus.
// Passt das Format nicht genau, wird beschnitten statt gestaucht; der Bildausschnitt hält dabei
// crop_bias: 0 = Mitte, 1 = oberer Rand (bei Hochformat-Plakaten sitzt dort das Gesicht).
//
// LED-WAND ("alles ist so dunkel. das ist ne led wand"): Die Tafel leuchtet selbst. Nur heller drehen
// reicht dafür nicht – AgX staucht alles über ~1 in seine Schulter und nimmt dort die Farbe (Magenta
// verlor bei 1,75 fast die Hälfte seiner Sättigung, die Haut wurde grau-rosa). Drei Stellschrauben,
// an der ganzen Kette nachgerechnet (Belichtung 1,15, AgX, Kontrast/Sättigung, Teal/Orange-LUT,
// 40-Farben-Palette) und im Spiel gegengemessen:
//   mid_lift   – Gamma auf das LINEARE Bild. < 1 hebt die Mitteltöne, Schwarz bleibt Schwarz, Weiß bleibt Weiß:
//                das Bild wirkt von innen beleuchtet statt angestrahlt.
//   saturation – um die Luminanz; gibt zurück, was Lift und AgX-Schulter an Farbe nehmen.
//   brightness – Gesamthelligkeit. Mit 2,0 / 0,75 / 1,3 ist die Tafel im Mittel ~30 % heller als die alte
//                graue Fassung, Schwarz liegt bei L* ~10 statt 34, Magenta bleibt Magenta. Die hellsten
//                ~12 % (Neonschrift, Laternen) liegen über der Glow-Schwelle und blühen – das ist die LED.
// SCHWARZWERT: black_level ist LINEAR. Die alten 0,09 sahen harmlos aus, sind aber sRGB 85/255 – ein Drittel
// Grau. Und max() wirkt je KANAL: Es hob auch den leeren Grün-/Blaukanal satter Farben. 55 % des Plakats
// wurden EIN Grau, Magenta kippte nach Orange, die Palette rastete alles auf denselben Eintrag. 0,02 lässt
// ein Grundleuchten der Tafel (sRGB ~39/255); unter 0,015 ist es nach Kontrast 1,18 gar nicht mehr zu sehen.
// Die Zeilen (scan) und das Flackern sind bewusst schwach: Das Bild soll lesbar bleiben, nur eben als
// Bildschirm und nicht als Anstrich. Mit tiefem Schwarz treten die Zeilen doppelt so stark hervor wie vorher,
// darum 0,04 statt 0,10.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

// Anisotrop: Die Tafel wird fast immer schräg von unten/oben gesehen; trilinear allein wählt die Mip-Stufe
// nach der längeren Achse und zeichnet die kürzere weich (unteres Plakatdrittel +7 % schärfer gemessen).
uniform sampler2D poster : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float brightness = 2.0;
uniform float mid_lift = 0.75;          // Gamma auf das lineare Bild (1 = aus)
uniform float saturation = 1.3;         // um die Luminanz (1 = aus)
uniform float poster_aspect = 0.6667;   // Breite / Höhe des BILDES
uniform float scan_strength = 0.04;     // Bildschirmzeilen
uniform float flicker_strength = 0.05;  // Helligkeitsflackern
uniform float crop_bias = 0.35;         // 0 = mittig beschneiden, 1 = oben bündig
uniform float black_level = 0.02;       // LINEARES Grundleuchten der LED-Wand (0 = echtes Schwarz)
// Je Fläche gesetzt (set_instance_shader_parameter), damit EIN Material für alle Plakate reicht:
instance uniform float screen_aspect = 0.6667;   // Breite / Höhe der FLÄCHE
instance uniform float phase = 0.0;              // eigener Flacker-Takt je Tafel
// Litfaßsäule (CylinderMesh): Das Bild läuft zweimal ums Rund (x 2), und die Mantel-UV reicht nur bis v 0,5 –
// der Rest gehört den Deckeln (y 2). Quads lassen es bei (1, 1).
instance uniform vec2 uv_scale = vec2(1.0, 1.0);

void fragment() {
	// "cover": Die Achse, die im Bild zu viel hat, wird beschnitten (fit < 1 = Ausschnitt).
	vec2 fit = vec2(1.0);
	if (screen_aspect > poster_aspect) {
		fit.y = poster_aspect / screen_aspect;   // Fläche breiter als das Bild -> oben/unten beschneiden
	} else {
		fit.x = screen_aspect / poster_aspect;   // Fläche schmaler -> links/rechts beschneiden
	}
	// Beschnitt-Versatz: Bei Hochformat bleibt der obere Teil (Kopf) stehen.
	float shift = (1.0 - fit.y) * 0.5 * clamp(crop_bias, 0.0, 1.0);
	vec2 cont = UV * uv_scale;   // stetig – für die Mip-Wahl an der Naht der Litfaßsäule
	vec2 uv = vec2(uv_scale.x > 1.0 ? fract(cont.x) : UV.x, cont.y);
	vec2 p = (uv - 0.5) * fit + 0.5 - vec2(0.0, shift);
	vec3 col = textureGrad(poster, clamp(p, vec2(0.0), vec2(1.0)), dFdx(cont) * fit, dFdy(cont) * fit).rgb;

	// LED-Kurve: erst die Mitteltöne heben, dann die Farbe zurückholen (Reihenfolge wie nachgerechnet)
	col = pow(max(col, vec3(0.0)), vec3(mid_lift));
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = max(mix(vec3(luma), col, saturation), vec3(0.0));

	float t = TIME + phase;
	// Zeilen nur, solange der Bildpunkt sie auflöst: 35 Zeilen auf einer 3-m-Clubtafel sind bei Spielzoom ~2 Pixel je
	// Zeile – die laufenden Zeilen wurden zu Moiré, die kleinen Plakate (Geisha über den Strip-Clubs) flackerten
	// (Nutzer 2026-10-14: „die kleinen Geishas flackern zu sehr“). Auf den Riesenwänden bleibt alles wie es war.
	// Dasselbe Maß regelt das Helligkeitsflackern: Um ein kleines Bild ist der Glow-Hof groß, jedes Prozent Pulsieren
	// sieht man dort als Flackern des ganzen Hofs. Kleine Tafeln stehen ruhig, die Riesenwände behalten ihr LED-Leben.
	float lines = uv.y * 35.0;
	float resolve = 1.0 - smoothstep(0.1, 0.25, fwidth(lines));
	float scan = 1.0 - scan_strength * resolve * (0.5 + 0.5 * sin(lines * 6.2831853 - t * 6.0));
	float flicker = 1.0 - flicker_strength * resolve * (0.5 + 0.5 * sin(t * 37.0) * sin(t * 11.0));
	vec3 lit = col * scan * flicker * brightness;
	lit = max(lit, vec3(black_level));
	// KEIN EMISSION: Mit 'unshaded' geht in Godot 4 nur ALBEDO ins Bild (EMISSION wird verworfen) – mit
	// EMISSION und abgesenktem ALBEDO war die Tafel fast schwarz.
	ALBEDO = lit;
}
