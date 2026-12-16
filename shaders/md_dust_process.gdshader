// md_dust_process.gdshader – Molecular Dissolver: der Staub, in den die Figur zerfällt (scripts/effects/dissolve_fx.gd).
// JEDES Teilchen ist ein Punkt auf der Oberfläche der erstarrten Figur (auf der CPU aus den Körper-Meshes gezogen,
// samt Normale und Stofffarbe, in drei Datentexturen). Es wartet unsichtbar an seinem Platz, bis die Auflösungsfront
// (md_dissolve.gdshaderinc) dort ankommt – Freigabezeit in pos_tex.w –, und reißt dann ab: erst weißglühend, dann in
// der Farbe des Stoffs, dann Asche. So zerfällt der Körper sichtbar IN die Wolke, statt dass eine Wolke über ihm
// erscheint.
//
// Drei Sorten (col_tex.a):
//   0 STAUB    – weht mit Auftrieb, Wind und Wirbeln davon, schrumpft und verblasst (die große Masse)
//   1 ASCHE    – schwer: fällt, bleibt am Boden liegen und bildet mit dem Häufchen (dissolve_fx) den Rest
//   2 FUNKE    – kurz, schnell, sehr hell: Energie, die an der Front abspritzt
// CUSTOM: x = Freigabezeit, y = Alter seit Start, z = Zufall, w = Sorte (+4, sobald losgeflogen)
shader_type particles;

uniform sampler2D pos_tex : filter_nearest;   // xyz Welt, w Freigabe (s)
uniform sampler2D nrm_tex : filter_nearest;   // xyz Normale, w Zufall
uniform sampler2D col_tex : filter_nearest;   // rgb Stofffarbe (linear), a Sorte
uniform int tex_width = 64;
uniform float ground_y = 0.0;
uniform vec3 wind = vec3(0.45, 0.0, 0.2);
uniform float size = 0.03;
uniform vec3 hot = vec3(0.55, 1.0, 0.95);     // lineares Cyan-Weiß wie die Front
uniform vec3 ash = vec3(0.15, 0.15, 0.17);    // kalte Asche: hellgrau mit einem Blaustich (neutrales Grau kippt durch den LUT ins Beige, zu dunkel verschwand das Häufchen nachts)

ivec2 cell_of(uint index) {
	int i = int(index);
	return ivec2(i % tex_width, i / tex_width);
}

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void start() {
	ivec2 c = cell_of(INDEX);
	vec4 p = texelFetch(pos_tex, c, 0);
	vec4 n = texelFetch(nrm_tex, c, 0);
	vec4 col = texelFetch(col_tex, c, 0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = p.xyz;
	TRANSFORM[0].x = 0.0;   // bis zur Freigabe unsichtbar (Größe 0)
	TRANSFORM[1].y = 0.0;
	TRANSFORM[2].z = 0.0;
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(p.w, 0.0, n.w, col.a);
	COLOR = vec4(col.rgb, 0.0);
}

void process() {
	CUSTOM.y += DELTA;
	float age = CUSTOM.y - CUSTOM.x;
	if (age < 0.0) {
		// wartet unsichtbar auf die Front (in process() ist return nicht erlaubt – darum der else-Zweig)
		VELOCITY = vec3(0.0);
		COLOR.a = 0.0;
	} else {
	ivec2 c = cell_of(INDEX);
	float rnd = CUSTOM.z;
	float kind = mod(CUSTOM.w, 4.0);
	vec3 cloth = texelFetch(col_tex, c, 0).rgb;
	vec3 pos = TRANSFORM[3].xyz;
	if (CUSTOM.w < 4.0) {
		// LOSREISSEN: Anfangsschwung einmal
		vec3 nrm = texelFetch(nrm_tex, c, 0).xyz;
		float r2 = hash1(rnd * 91.7 + 3.1);
		float r3 = hash1(rnd * 47.3 + 8.9);
		vec3 jitter = vec3(hash1(rnd * 13.1) - 0.5, hash1(rnd * 29.3) - 0.5, hash1(rnd * 71.9) - 0.5);
		if (kind < 0.5) {
			VELOCITY = nrm * (0.25 + 0.55 * rnd) + vec3(0.0, 0.35 + 0.75 * r2, 0.0) + wind * (0.3 + 0.7 * r3) + jitter * 0.5;
		} else if (kind < 1.5) {
			VELOCITY = nrm * (0.15 + 0.3 * rnd) + vec3(0.0, 0.15 * r2, 0.0) + jitter * 0.3;
		} else {
			VELOCITY = nrm * (1.8 + 2.2 * rnd) + vec3(0.0, 0.8 + 1.4 * r2, 0.0) + jitter * 1.6;
		}
		CUSTOM.w += 4.0;
	}
	float t = CUSTOM.y;
	float scale = size;
	vec3 color;
	float alpha = 1.0;
	if (kind < 0.5) {
		// STAUB: Auftrieb erst, dann sinkt er langsam; Wirbel; Luftwiderstand
		vec3 swirl = vec3(sin(pos.y * 3.1 + t * 2.3 + rnd * 6.28), sin(pos.z * 2.7 + t * 1.7 + rnd * 3.1) * 0.6,
			sin(pos.x * 3.3 + t * 2.1 + rnd * 4.7));
		VELOCITY += (swirl * 1.3 + vec3(0.0, age < 0.9 ? 0.55 : -0.2, 0.0) + wind * 0.4) * DELTA;
		VELOCITY *= 1.0 - min(1.6 * DELTA, 0.5);
		float life = 1.3 + 1.1 * rnd;
		alpha = 1.0 - smoothstep(life * 0.55, life, age);
		scale = size * mix(1.0, 0.35, clamp(age / life, 0.0, 1.0)) * (0.7 + 0.6 * hash1(rnd * 5.3));
		// GLÜHENDER Staub, kein Konfetti: erst cyan-weiß, dann kühlt er über ein schwach getöntes Cyan (ein Hauch
		// Stofffarbe) zu dunkler Asche ab – die Stofffarbe allein las sich im Testbild wie bunte Schnipsel
		color = mix(hot * 2.6, hot * 0.55 + cloth * 0.35, smoothstep(0.0, 0.35, age));
		color = mix(color, ash + cloth * 0.08, smoothstep(0.3, 0.95, age));
	} else if (kind < 1.5) {
		// ASCHE: fällt und bleibt liegen
		VELOCITY.y -= 5.5 * DELTA;
		VELOCITY.xz *= 1.0 - min(1.2 * DELTA, 0.5);
		if (pos.y + VELOCITY.y * DELTA <= ground_y + 0.012) {
			TRANSFORM[3].y = ground_y + 0.012;
			VELOCITY = vec3(0.0);
		}
		scale = size * (1.0 + 0.5 * hash1(rnd * 7.7));
		color = mix(hot * 2.2, hot * 0.4 + cloth * 0.3, smoothstep(0.0, 0.3, age));
		color = mix(color, ash * 1.2 + cloth * 0.1, smoothstep(0.35, 1.4, age));
		// Glut: einzelne Körnchen glimmen am Boden noch nach und verlöschen
		float ember = step(0.86, hash1(rnd * 3.3)) * (1.0 - smoothstep(0.8, 5.0, age));
		color += hot * 0.7 * ember * (0.6 + 0.4 * sin(t * 9.0 + rnd * 40.0));
		alpha = 1.0 - smoothstep(LIFETIME - 1.2, LIFETIME - 0.1, t);
	} else {
		// FUNKE: schnell, hell, kurz
		VELOCITY.y -= 3.0 * DELTA;
		VELOCITY *= 1.0 - min(2.5 * DELTA, 0.5);
		float life = 0.25 + 0.3 * rnd;
		alpha = 1.0 - smoothstep(life * 0.4, life, age);
		scale = size * 0.6;
		color = hot * 3.2;
	}
	TRANSFORM[0].xyz = vec3(scale, 0.0, 0.0);
	TRANSFORM[1].xyz = vec3(0.0, scale, 0.0);
	TRANSFORM[2].xyz = vec3(0.0, 0.0, scale);
	COLOR = vec4(color, alpha);
	}
}
