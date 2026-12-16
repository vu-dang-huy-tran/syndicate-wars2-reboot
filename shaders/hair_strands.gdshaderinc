// hair_strands.gdshaderinc – Das Strähnenmuster der Haare (Nutzerwunsch 2026-10-08: „einen shader bauen, dass die Haare
// strähniger aussehen“). Gemeinsam für das starre Haar (hair_strands.gdshader) und den weichen Haarstoff (soft_cloth.gdshader,
// Haarmodus): beide rechnen dieselben Strähnen aus demselben Winkel, ein Wechsel zwischen starr und weich ändert nichts.
//
// Das Muster hängt nur am WINKEL um die Kopfachse (0 = vorn, 1 = einmal herum) und an der Höhe entlang der Strähne
// (ynorm: 0 = Ansatz, 1 = Spitze) – die Figuren-Meshes haben keine UVs, der Winkel kommt aus den Netzkoordinaten.
//
// WAS MAN SIEHT: Strähnen mit dunkler Fuge dazwischen, einem hellen Glanzstreifen und eigener Helligkeit je Strähne; sie
// schlängeln leicht; feine Haare darüber; der Ansatz am Kopf ist dunkler; einzelne Strähnen enden früher (ausgefranste
// Spitzen). GRÖSSE: Bei ZOOM_DEFAULT (36 m) deckt ein Bildpunkt 2-3 cm – darum nur ~22 Strähnen je Umlauf. Das Muster
// wird mit der Bildpunktgröße (fwidth) auf den Mittelwert zurückgenommen, sonst flimmert es beim Gehen (wie face_marks).

float hair_hash(float n) {
	return fract(sin(n * 12.9898 + 78.233) * 43758.5453);
}

// ang01: Winkel/Umlauf, ynorm: 0..1 entlang der Strähne, strands: Strähnen je Umlauf, tips: Spitzen ausfransen?
// Rückgabe: x = Helligkeitsfaktor, y = Glanz 0..1 (senkt die Rauheit), z = 1 wenn Haar da ist, 0 wo die Strähne schon endet
vec3 hair_look(float ang01, float ynorm, float strands, bool tips) {
	float base = ang01 * strands;
	float h0 = hair_hash(floor(base));
	// Strähnen schlängeln leicht
	float x = base + 0.28 * sin(ynorm * 11.0 + h0 * 6.2831);
	float id = floor(x);
	float f = fract(x);
	float h = hair_hash(id + 3.0);
	float h2 = hair_hash(id + 29.0);
	float len = 1.0 - 0.26 * h2 * h2;   // manche Strähnen enden früher
	// feine Haare zwischen den Strähnen
	float xf = base * 4.3 + 0.5 * sin(ynorm * 17.0 + h * 9.0);
	float hf = hair_hash(floor(xf) + 101.0);
	float ff = fract(xf);
	// Fuge zwischen den Strähnen und Glanzstreifen in ihrer Mitte
	float groove = smoothstep(0.0, 0.2, f) * smoothstep(1.0, 0.8, f);
	float sheen = smoothstep(0.35, 0.0, abs(f - (0.3 + 0.4 * h2)));
	float shade = mix(0.6, 1.1, h) * mix(0.6, 1.0, groove) + 0.2 * sheen;
	float fine = mix(0.88, 1.08, hf) * mix(0.9, 1.0, smoothstep(0.0, 0.25, ff));
	// Entfernung: auf Bildpunktgröße mitteln
	float px = fwidth(base);
	float fade = 1.0 - smoothstep(0.3, 0.8, px);
	float fade_fine = 1.0 - smoothstep(0.12, 0.35, px);
	shade = mix(0.92, shade, fade);
	fine = mix(1.0, fine, fade_fine);
	float root = tips ? mix(0.7, 1.0, smoothstep(0.0, 0.22, ynorm)) : 1.0;   // Ansatz am Kopf dunkler
	float keep = (tips && ynorm > len) ? 0.0 : 1.0;
	return vec3(shade * fine * root, sheen * fade, keep);
}
