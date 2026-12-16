shader_type spatial;
render_mode cull_disabled;
// pigeon.gdshader – STADTTAUBE (pigeons.gd, ein MultiMesh). Nutzer 2026-10-28: „gib dir Mühe bei den Tauben, das sieht billig aus“.
// COLOR.a = Bereich (pigeons.gd R_*): 0 Rumpf, .2 Hals, .4 Kopf, .55 Schnabel, .65 Auge, .75 Schwanz, .85 Beine, 1 Flügel.
// UV (nur Flügel) = (Abstand von der Wurzel in m, Seite ±1). INSTANCE_CUSTOM: x = Schlagphase (rad), y = fliegt 0..1,
// z = Kopf vor/zurück (Nicken, m), w = Picken 0..1.
// FLÜGEL: im Mesh gespreizt. Am Boden schwenkt der Shader sie um die Hochachse nach hinten (SWEEP) und rafft die Spannweite
// (FOLD) – die Handschwingen liegen dann über dem Schwanz, wie bei der echten Taube. Im Flug schlagen sie um die Wurzel;
// das Handteil hinter dem Ellbogen knickt beim Aufschlag ab und zieht beim Abschlag nach.
// FÄRBUNG wie die Felsentaube: blaugrau, Kopf etwas dunkler, Hals grün-violett schillernd (Fresnel), Flügel heller mit zwei
// schwarzen Binden, dunkle Handschwingen, Schwanz mit schwarzer Endbinde, heller Bürzel, oranges Auge mit dunkler Pupille,
// Schnabel dunkel mit weißer Wachshaut, Beine korallrot. Leichtes Eigenleuchten, sonst nachts unsichtbar.

uniform vec3 body_color : source_color = vec3(0.47, 0.5, 0.58);
uniform vec3 wing_color : source_color = vec3(0.62, 0.65, 0.72);
uniform vec3 head_color : source_color = vec3(0.36, 0.39, 0.47);
uniform vec3 dark_color : source_color = vec3(0.1, 0.1, 0.12);
uniform vec3 neck_green : source_color = vec3(0.16, 0.5, 0.34);
uniform vec3 neck_purple : source_color = vec3(0.45, 0.22, 0.5);
uniform vec3 eye_color : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 leg_color : source_color = vec3(0.85, 0.3, 0.3);
uniform float self_glow = 0.14;

const float ROOT_X = 0.042;
const float ROOT_Y = 0.128;
const float ROOT_Z = -0.03;
const float ELBOW = 0.13;
const float SWEEP = 1.5;        // angelegt: so weit nach hinten geschwenkt (rad)
const float FOLD = 0.62;        // angelegt: Spannweite gerafft
const float ROLL = 1.15;        // angelegt: Profil um die Flügellängsachse nach unten gerollt (rad)
const float FLANK = 0.064;      // angelegt: Abstand der Flügelfläche von der Mittelebene (Rumpf bis 0,063 breit)

varying float region;
varying vec3 local_pos;         // Lage im Modell VOR der Bewegung (für die Färbung)
varying float span;
varying float hue;              // je Vogel leicht andere Tönung

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void vertex() {
	region = COLOR.a;
	local_pos = VERTEX;
	span = UV.x;
	hue = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float fly = INSTANCE_CUSTOM.y;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (region > 0.95) {
		// Flügel in Flügelkoordinaten: x = Spannweite nach außen, y = hoch, z = Profil nach hinten
		float side = UV.y;
		vec3 p = vec3(v.x * side - ROOT_X, v.y - ROOT_Y, v.z - ROOT_Z);
		vec3 nn = vec3(n.x * side, n.y, n.z);
		float scale = mix(FOLD, 1.0, fly);
		p.x *= scale;
		float elbow = ELBOW * scale;
		float ph = INSTANCE_CUSTOM.x;
		float a1 = fly * (sin(ph) * 0.95 + 0.12);               // Schlag um die Schulter (+ = hoch)
		float a2 = fly * min(sin(ph - 0.9), 0.15) * -0.9;       // Handteil knickt beim Aufschlag nach unten ab
		if (p.x > elbow) {
			vec2 q = rot(vec2(p.x - elbow, p.y), a2);
			p.x = elbow + q.x;
			p.y = q.y;
			nn.xy = rot(nn.xy, a2);
		}
		p.xy = rot(p.xy, a1);
		nn.xy = rot(nn.xy, a1);
		// Anlegen: erst um die Längsachse des Flügels rollen (das Profil zeigt dann nach unten – der Flügel liegt senkrecht an
		// der Flanke statt waagerecht abzustehen), dann um die Hochachse nach hinten schwenken; die Spitzen kreuzen über dem
		// Schwanz
		float rest = 1.0 - fly;
		float roll = ROLL * rest;
		vec2 yz = rot(vec2(p.y, p.z), roll);   // + = Hinterkante nach unten
		p.y = yz.x;
		p.z = yz.y;
		vec2 nyz = rot(vec2(nn.y, nn.z), roll);
		nn.y = nyz.x;
		nn.z = nyz.y;
		float sweep = SWEEP * rest;
		vec2 xz = rot(vec2(p.x, p.z), sweep);
		p.x = xz.x;
		p.z = xz.y;
		vec2 nxz = rot(vec2(nn.x, nn.z), sweep);
		nn.x = nxz.x;
		nn.z = nxz.y;
		// an den Körper: außen auf der Flanke, zur Spitze hin zur Mitte (über den Schwanz), oben am Rücken
		float back = max(p.z, 0.0);
		p.x += rest * (FLANK - ROOT_X - back * 0.18);
		p.y += rest * (0.024 - back * 0.08);
		v = vec3(side * (ROOT_X + p.x), ROOT_Y + p.y, ROOT_Z + p.z);
		n = vec3(nn.x * side, nn.y, nn.z);
	} else if (region > 0.3 && region < 0.7) {
		// Kopf, Schnabel, Augen: nicken (z) und picken (runter und vor)
		float peck = INSTANCE_CUSTOM.w;
		v.z -= INSTANCE_CUSTOM.z;
		v.y -= peck * 0.075;
		v.z -= peck * 0.035;
	} else if (region > 0.1 && region < 0.3) {
		// Hals folgt dem Kopf zur Hälfte
		float k = clamp((v.y - 0.11) / 0.06, 0.0, 1.0);   // oben am Hals ganz, an der Brust gar nicht
		v.z -= INSTANCE_CUSTOM.z * 0.5 * k;
		v.y -= INSTANCE_CUSTOM.w * 0.04 * k;
	} else if (region > 0.7 && region < 0.8) {
		// Schwanz fächert im Flug auf
		float k = clamp((v.z - 0.09) / 0.12, 0.0, 1.0);
		v.x *= mix(1.0, 1.7, fly * k);
	} else if (region > 0.8 && region < 0.9) {
		// Beine im Flug eingezogen
		v.y = mix(v.y, 0.045, fly);
		v.z = mix(v.z, 0.05, fly);
	}
	VERTEX = v;
	NORMAL = normalize(n);
}

void fragment() {
	vec3 c = body_color;
	vec3 lp = local_pos;
	float tint = (hue - 0.5) * 0.12;
	if (region < 0.1) {
		// Rumpf: Bauch heller, Bürzel hell, Brust mit leichtem Weinrot-Hauch
		c = body_color;
		c = mix(c, vec3(0.62, 0.64, 0.7), smoothstep(0.075, 0.045, lp.y) * 0.6);
		c = mix(c, vec3(0.78, 0.8, 0.84), smoothstep(0.05, 0.09, lp.z) * smoothstep(0.11, 0.14, lp.y) * 0.7);
		c = mix(c, vec3(0.52, 0.45, 0.52), smoothstep(-0.03, -0.09, lp.z) * 0.5);
	} else if (region < 0.3) {
		// Hals: Grundton dunkel, schillert je nach Blickwinkel grün bis violett
		float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.5);
		vec3 sheen = mix(neck_green, neck_purple, smoothstep(0.25, 0.75, fres + lp.x * 6.0 + 0.2 * sin(lp.y * 120.0)));
		c = mix(head_color, sheen, 0.55 + 0.35 * fres);
	} else if (region < 0.5) {
		c = head_color;
	} else if (region < 0.6) {
		// Schnabel: Wachshaut an der Wurzel weiß, Spitze dunkel
		c = mix(vec3(0.85, 0.85, 0.82), dark_color, smoothstep(-0.13, -0.14, lp.z));
	} else if (region < 0.7) {
		// Auge: oranger Ring, Pupille in der Mitte (zur Seite gewandt)
		float pupil = smoothstep(0.004, 0.0025, length(lp.yz - vec2(0.175, -0.108)));
		c = mix(eye_color, vec3(0.02), pupil * step(0.024, abs(lp.x)));
	} else if (region < 0.8) {
		// Schwanz: grau, schwarze Endbinde
		float d = length(lp.xz - vec2(0.0, 0.09));
		c = mix(body_color * 0.95, dark_color, smoothstep(0.085, 0.095, d));
	} else if (region < 0.9) {
		c = leg_color;
	} else {
		// Flügel: Decken hell mit zwei schwarzen Binden auf dem Armteil, Handschwingen dunkel
		float z = lp.z - ROOT_Z;
		c = wing_color;
		float bars = (smoothstep(0.043, 0.048, z) - smoothstep(0.056, 0.061, z)) + (smoothstep(0.068, 0.073, z) - smoothstep(0.081, 0.086, z));
		c = mix(c, dark_color, clamp(bars, 0.0, 1.0) * (1.0 - smoothstep(0.1, 0.13, span)));
		c = mix(c, vec3(0.2, 0.21, 0.25), smoothstep(0.17, 0.25, span));
		c = mix(c, vec3(0.3, 0.32, 0.37), smoothstep(0.085, 0.1, z) * 0.6);
	}
	c *= 1.0 + tint;
	ALBEDO = c;
	ROUGHNESS = region > 0.15 && region < 0.3 ? 0.35 : 0.75;
	SPECULAR = region > 0.15 && region < 0.3 ? 0.6 : 0.25;
	EMISSION = c * self_glow;
}
