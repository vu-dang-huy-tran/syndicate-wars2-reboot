// street_gloss.gdshaderinc – LICHTSPUREN: die nasse Straße spiegelt die Lichter vor Ort (Regennacht Teil 2).
//
// WARUM: render_mode specular_toon schreibt sein Glanzlicht in den DIFFUSEN Topf, also mal Albedo. Nasser Asphalt
// hat Albedo 0,03–0,08 – die Laterne spiegelte darum praktisch nicht, SSR trifft bei der steilen Kamera nichts, und
// die Spiegelung kam allein aus der gemalten Skyline (reflection_sky). Auf hellem nassem Beton entstand dagegen die
// harte 20°-Scheibe („weißer Teller“).
//
// WAS: Die Straßen-Shader (street_surface, road_surface, paving_surface, open_ground) rechnen ihr Licht selbst
// (light() in street_gloss_light.gdshaderinc). Trocken (wetness <= GLOSS_FROM), für Mond/Blitz und bei sw2_gloss 0 ist
// das WÖRTLICH die eingebaute Rechnung (Lambert + Toon-Glanz; im Bild gegen den alten Shader geprüft). Auf nassem
// Belag zieht dazu JEDES vorhandene Light3D (Laterne, Neon-Omni, Scheinwerfer, LED-Projektor, Blaulicht,
// Mündungsfeuer, Explosion) eine zur Kamera gestreckte Lichtspur: schmal und kräftig in der Pfütze, breiter und
// schwächer auf dem nassen Film, geschlängelt von den Wellen, gestanzt von den Regentropfen.
// Kein neuer Knoten, kein Light3D, kein GDScript je Bild. Die Spur endet, wo das Licht endet (Kegel, Reichweite,
// Schatten) – Leuchtflächen ohne Light3D spiegeln hier nicht (dafür: light_pool_streak.gdshader).
//
// BRAUCHT vor dem #include: street_hash, street_ripple, street_rain_ring. Die Varyings gloss_n / gloss_k werden in
// fragment() gesetzt (Varyings dürfen nur dort zugewiesen werden) und in light() gelesen.
//
// LOOK-FALLEN: Die Spur hat eine eigene FORM mit Spitze 1 (keine GGX-Normierung – deren Spitze läge bei Rauheit 0,03
// um Größenordnungen über der Glow-Schwelle 1,6). Deckel je Licht (sw2_gloss_tune.xy) und weicher Summendeckel
// GLOSS_TOTAL über alle Lichter halten die Fläche unter der Schwelle; die Farbe wird gesättigt, weil helles Fast-Weiß
// nach LUT und Palette pfirsich oder lavendel wird. Breite nicht unter etwa 0,03 senken (Dither-Flimmern bei Zoom 70).

// Schalter und Stellwerte kommen aus scripts/config.gd (WET_LIGHT_STREAK*), gesetzt in world_environment_builder.gd:
global uniform float sw2_gloss;       // Stärke: 0 = aus (Licht exakt wie eingebaut), 1 = Vorgabe, Regler im F10-Panel bis 2
global uniform vec4 sw2_gloss_tune;   // x Deckel in der Pfütze, y Deckel auf dem nassen Film, z Breite (Faktor), w Wellen

const float GLOSS_FROM = 0.22;        // = weather.WET_FLOOR: bei Grundnässe keine Spur (trocken = wie eingebaut)
const float GLOSS_FULL = 0.60;        // ab dieser Nässe volle Spur
const float GLOSS_TRACK = 0.3;        // Radspur zählt so weit als Pfütze
const float GLOSS_TOTAL = 1.25;       // ALLE Lichter zusammen (x Belichtung 1,15 = 1,44 < Glow-Schwelle 1,6)
const float GLOSS_GAIN = 3.0;         // wie schnell ein Licht seinen Deckel erreicht (Laterne satt, Neon-Omni 60–90 %)
const float GLOSS_SPEC_REF = 1.0;     // SPECULAR_AMOUNT eines Lichts mit Vorgabe-light_specular (0,5 x 2)
const float GLOSS_WHITE = 0.65;       // weißes Licht nur so hell (Pfirsich/Lavendel-Falle)
// Spur satter als die Lampe: Die Farbe des Lichts wird quadriert (GLOSS_SAT 2), wie von Anfang an – pastellige Laternen
// werden farbig, Blau und Neon tief. AUSNAHME WARME SATTE LICHTER (Rot am hellsten, Grün deutlich vor Blau, Sättigung über
// GLOSS_SAT_KEEP): Sie behalten ihre Farbe, denn das Quadrat dreht Orange ins Rot.
// ALLE WERTE HIER SIND LINEAR (die Lichtfarbe kommt linear an, nicht als sRGB wie im Skript): die Zentrumslaterne
// 1/0,90/0,74 ist linear 1/0,79/0,50 (Sättigung 0,50: wird quadriert), die Feuertonne 1/0,52/0,18 ist linear 1/0,23/0,02
// (Sättigung 0,98: bleibt). Quadriert war die Tonne 1/0,05/0,00 und spiegelte knallrot (Gegenprobe 12.11.); ebenso die
// Natriumlaternen der Slums und die gelben des Tempelviertels.
const float GLOSS_SAT = 2.0;
const float GLOSS_SAT_FROM = 0.60;    // warme Lichter: bis zu dieser Sättigung volles Quadrat ...
const float GLOSS_SAT_KEEP = 0.80;    // ... ab dieser keins mehr
// ORANGE BLEIBT ORANGE: Auch unquadriert zieht die Bildkette (AgX-Fuß je Kanal, Teal/Orange-LUT, Palette ohne dunkles Orange)
// ein dunkles sattes Orange ins Rot – die Spur einer Flamme sah aus wie die eines Rücklichts. Warme Lichter (Rot am hellsten,
// Grün deutlich vor Blau) bekommen darum in der Spur mindestens so viel Grün (linear; 0,40 = Flammenorange, 0,52 war schon
// Goldgelb, ab rund 0,7 wird die Spur gelb). Reines Rot (Rücklicht: kaum Grün über Blau) bleibt unberührt.
const float GLOSS_ORANGE_G = 0.40;
const float GLOSS_LEN_POOL = 0.55;    // Keule längs der Blickrichtung (Steigung des Halbvektors)
const float GLOSS_LEN_FILM = 0.75;
const float GLOSS_WIDTH_POOL = 0.05;  // quer: rund 0,45 m in 5 m Lichtabstand
const float GLOSS_WIDTH_FILM = 0.085; // rund 0,8 m
const float GLOSS_GRAZE = 2.2;        // flach stehende Lichter (Scheinwerfer): Spur so viel breiter, sonst ein zackiger Strich
const float GLOSS_RING = 1.0;         // Einschlagringe, nur solange ein Bildpunkt sie auflöst
const float GLOSS_CHOP = 0.5;         // Regentupfer dellen die Spur so tief ein
const float GLOSS_DOT_SHIFT = 0.56;   // Tupfermitte je Zelle so weit gewürfelt (Zellbreiten, ±0,28) – siehe street_gloss_weight
const float GLOSS_DOT_SIZE = 0.21;    // größter Tupferradius in Zellbreiten (Zelle 0,45 m: 5–10 cm); Versatz + Radius < 0,5
const float GLOSS_TOON_OUT = 1.0;     // so weit weicht der Toon-Teller im Nassen der Spur (1 = ganz)
// BLUT ZÄHLT ALS PFÜTZE (Regennacht Teil 3): Blut-Decals (marks.gd, Config.BLOOD_GLOSS) setzen als KENNUNG etwas Metall –
// die Straße selbst hat nie Metall, alles andere bleibt also, wie es war. Wo die Kennung ankommt, spiegelt der Fleck die
// Lichter wie eine Pfütze: auf trockener Straße mit gut halber Stärke (die Höhe der Kennung trägt sie, Config.BLOOD_GLOSS_SLICK),
// mit der Nässe der STRASSE voll (gk.x). Die Nässe kommt also vom Belag selbst und nicht mehr über die Rauheit des Decals:
// Dessen Rauheit bleibt überall hoch (Config.BLOOD_GLOSS_ROUGH), weil sie auf jeder anderen Fläche unter der Lache
// (Innenboden, Möbel, Leiche, Müll) ins eingebaute GGX-Glanzlicht geht – bei 0,06 bis 0,22 lag dessen Spitze um
// Größenordnungen über der Glow-Schwelle. Blut im Haus folgt der Nässe draußen damit auch nicht mehr.
// Der Toon-Teller weicht unter der Kennung ganz, auch bei sw2_gloss 0 – er zählt mal Albedo, und helles Rot kippt nach AgX
// ins Orange: Auf der Lache läge sonst eine grelle orange Scheibe statt eines Glanzlichts. Trockenes Blut spiegelt dafür in
// einer breiteren, weicheren Keule (GLOSS_SLICK_SPREAD): Es glänzt auch neben der genauen Spiegelachse der Laterne.
const float GLOSS_SLICK_METAL = 0.015;       // ab so viel Metall gilt die Kennung (weich bis GLOSS_SLICK_METAL_FULL)
const float GLOSS_SLICK_METAL_FULL = 0.05;
// Stärke auf TROCKENER Straße aus der Höhe der Kennung: marks._orm_texture schreibt GLOSS_CODE_BASE + GLOSS_CODE_SPAN x Stärke,
// das Decal deckt in der Mitte 93 % (darum hier beide mal 0,93). Am Rand des Flecks kommt weniger an: Die Spur läuft dort aus.
const vec2 GLOSS_SLICK_CODE = vec2(0.0558, 0.093);
const float GLOSS_SLICK_SPREAD = 0.5; // Keule bei trockenem Blut so viel breiter und länger (1 + Wert), nass schmal;
                                      // 1,8 füllte die ganze Lache orange (sah aus wie Farbe, nicht wie ein Glanzlicht)
// Blut im Licht dunkler und satter (Faktor 1 - Wert auf das diffuse Licht unter der Kennung): Unter der orangen Laterne sah
// die Lache sonst aus wie orange Farbe. Früher besorgte das ein Metall-Anteil von 0,4 im Decal – der hob aber auch F0 jeder
// anderen Fläche unter der Lache.
const float GLOSS_SLICK_DARK = 0.3;

varying vec3 gloss_n;                 // Spur-Normale im View-Raum (fragment -> light)
varying vec3 gloss_k;                 // x Gewicht (Nässe x Belag), y Pfützenanteil, z Regentupfer

// Gewicht der Spur an diesem Bildpunkt. px = Meter je Bildpunkt (fwidth-Summe des Aufrufers).
// REGENTUPFER: je Zelle (0,45 m) ein Tropfen im Takt von street_rain_ring, aber mit GEWÜRFELTER Mitte und Größe. In der
// Zellmitte standen die Tupfer in geraden Reihen in jeder Lichtspur (Knopfleiste, Gegenprobe 12.11.). Versatz plus Radius
// bleiben unter einer halben Zelle – der Tupfer wird an der Zellgrenze nie abgeschnitten. Ausgeblendet, bevor er kleiner als
// rund zwei Bildpunkte wird (ab etwa Zoom 50), sonst Flimmern.
vec3 street_gloss_weight(vec2 p, float wet_now, float ripples, float pool, float track, float skin, float px) {
	float k = smoothstep(GLOSS_FROM, GLOSS_FULL, wet_now) * skin;
	float dots = 0.0;
	if (ripples > 0.01) {
		vec2 grid = p * 2.2;
		vec2 cell = floor(grid);
		float h = street_hash(cell);
		vec2 mid = (vec2(street_hash(cell + vec2(17.3, 5.9)), street_hash(cell + vec2(3.1, 41.7))) - 0.5) * GLOSS_DOT_SHIFT;
		float size = GLOSS_DOT_SIZE * mix(0.5, 1.0, street_hash(cell + vec2(9.7, 23.1)));
		float phase = fract(TIME * 0.8 + h * 7.13);
		dots = ripples * (1.0 - phase) * (1.0 - phase) * (1.0 - smoothstep(size * 0.3, size, length(fract(grid) - 0.5 - mid)))
			* (1.0 - smoothstep(0.028, 0.05, px));
	}
	return vec3(k, clamp(pool + GLOSS_TRACK * track * (1.0 - pool), 0.0, 1.0), dots);
}

// Steigung der Wasseroberfläche für die Spur: dieselben Wellen wie die Straße; Ringe nur aufgelöst.
vec2 street_gloss_slope(vec2 p, float ripples, float pool, float px) {
	vec2 g = street_ripple(p, TIME) * (sw2_gloss_tune.w * (0.45 + 0.55 * pool));
	if (ripples > 0.01) {   // Ringe haben 5 cm Wellenlänge: nur solange ein Bildpunkt sie auflöst, sonst Flimmern
		g += street_rain_ring(p, TIME) * (ripples * GLOSS_RING * (1.0 - smoothstep(0.02, 0.05, px)));
	}
	return g;
}

// Spur-Normale im View-Raum: um die GEOMETRIE-Normale gestört (Gelände), wie die Wetter-Normale der Straße.
vec3 street_gloss_normal(vec3 wn, vec2 g, mat4 view) {
	return normalize((view * vec4(normalize(normalize(wn) + vec3(-g.x, 0.0, -g.y)), 0.0)).xyz);
}

// Licht EINES Lichts: diff = eingebautes Lambert + Toon-Glanz (der im nassen Anteil der Spur weicht), spec = die Spur.
void street_gloss_light(vec3 n, vec3 ng, vec3 v, vec3 l, vec3 lcol, float att, float sa, bool directional,
		float rough, float metal, vec3 gk, out vec3 diff, out vec3 spec) {
	// eingebaute Rechnung, wörtlich nach scene_forward_lights_inc.glsl (Lambert; SPECULAR_TOON schreibt nach diffus)
	float flag = smoothstep(GLOSS_SLICK_METAL, GLOSS_SLICK_METAL_FULL, metal);
	diff = lcol * (max(min(dot(n, l), 1.0), 0.0) * (1.0 / PI) * att * (1.0 - GLOSS_SLICK_DARK * flag));
	spec = vec3(0.0);
	// Blut: trocken die Stärke aus der Kennung, mit der Nässe des Belags (gk.x) bis zur vollen Pfütze
	float slick = flag * mix(clamp((metal - GLOSS_SLICK_CODE.x) / GLOSS_SLICK_CODE.y, 0.0, 1.0), 1.0, gk.x);
	float k = directional ? 0.0 : max(gk.x, slick);            // Mond/Blitz: keine Spur, Teller bleibt wie er war
	if (rough > 0.0) {
		vec3 r = normalize(-reflect(l, n));
		float mid = (1.0 - rough) * (1.0 - rough);
		float toon = smoothstep(mid - rough * 0.5, mid + rough * 0.5, dot(r, v)) * mid;
		// Unter der Blut-Kennung weicht der Teller IMMER (auch bei sw2_gloss 0, Regler „Wet light trails“ auf 0): Sonst läge
		// auf trockener Straße die orange Scheibe auf der Lache. Ohne Kennung bleibt die Straße bei sw2_gloss 0 wörtlich eingebaut.
		diff += lcol * (toon * att * sa * (1.0 - max(GLOSS_TOON_OUT * k * clamp(sw2_gloss, 0.0, 1.0), directional ? 0.0 : flag)));
	}
	if (k * sw2_gloss > 0.002) {
		vec3 h = normalize(l + v);
		float ndh = dot(ng, h);
		float ndl = dot(ng, l);
		vec3 t = v - ng * dot(v, ng);                          // am Boden zur Kamera hin
		float tl = length(t);
		// light_specular dämpft nur mit der Wurzel: LED-Projektoren (0,1) sollen spiegeln, die Spur ist ohnehin gedeckelt
		vec3 lc = lcol * (att * sqrt(sa / GLOSS_SPEC_REF));
		float lum = max(lc.r, max(lc.g, lc.b));
		if (ndh > 0.05 && tl > 0.001 && lum > 0.0005 && ndl > 0.0) {
			t /= tl;
			float pool = max(gk.y, slick);
			float graze = 1.0 + (GLOSS_GRAZE - 1.0) * (1.0 - smoothstep(0.08, 0.45, ndl));
			float spread = 1.0 + GLOSS_SLICK_SPREAD * flag * (1.0 - gk.x);
			float hx = dot(h, t) / (ndh * mix(GLOSS_LEN_FILM, GLOSS_LEN_POOL, pool) * spread);
			float hy = dot(h, cross(ng, t)) / (ndh * mix(GLOSS_WIDTH_FILM, GLOSS_WIDTH_POOL, pool) * max(sw2_gloss_tune.z, 0.2) * graze * spread);
			float q = 1.0 + hx * hx + hy * hy;                 // Form mit Spitze 1, KEINE GGX-Normierung
			vec3 hue = lc / lum;
			float sat = 1.0 - min(hue.r, min(hue.g, hue.b));
			float warm = hue.r >= 0.999 ? smoothstep(0.06, 0.20, (hue.g - hue.b) / max(1.0 - hue.b, 0.001)) : 0.0;
			hue = mix(pow(hue, vec3(GLOSS_SAT)), hue, smoothstep(GLOSS_SAT_FROM, GLOSS_SAT_KEEP, sat) * warm);
			hue.g = max(hue.g, GLOSS_ORANGE_G * warm);
			sat = 1.0 - min(hue.r, min(hue.g, hue.b));
			float cap = mix(sw2_gloss_tune.y, sw2_gloss_tune.x, pool) * mix(GLOSS_WHITE, 1.0, sat) * sw2_gloss;
			spec = hue * (cap * (1.0 - exp(-lum * GLOSS_GAIN)) * (1.0 - GLOSS_CHOP * gk.z) * k / (q * q));
		}
	}
}
