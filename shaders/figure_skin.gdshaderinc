// figure_skin.gdshaderinc – HÄUTUNG IM VERTEX-SHADER für den Körperkern der Passanten (Config.FIGURE_SKIN,
// scripts/characters/figure_skin.gd). Nur über `#define SW2_SKIN` in body_skin/head_skin eingebunden (figure_skin.gd baut die
// Zwillings-Shader zur Laufzeit) – die starren Teile zeichnen weiter mit dem unveränderten Weg.
//
// WARUM SO (Messung 2026-10-27, scratchpad perfwave/a2/entwurf.md): Godots eingebaute Häutung (Skeleton3D, Compute je Instanz)
// kostete je bewegter Figur so viel wie die 13 starren Teile, die sie ersetzt. Hier wandern nur 10 Gelenk-Quaternionen und
// 3 Wurzel-Positionen als INSTANZ-Uniforms (ein gemeinsamer Puffer für alle Figuren) – kein Compute, keine Transform-Updates.
//
// Eckpunkt-Daten des gehäuteten Netzes (figure_skin._build_mesh):
//   VERTEX/NORMAL  unverändert im Netzraum des starren Teils (obj/obj_n der Shader bleiben dieselben)
//   CUSTOM0        xyz = Lage des Teils im Raum seines Gelenks (Figurenmaß, ohne Größe s), w = Code (Gelenk + 16 × Handfassung)
//   CUSTOM1        xyz = Ruhelage des Gelenks im Elterngelenk (Knie in der Hüfte, Ellbogen in der Schulter), w frei
//   CUSTOM2        xy  = Ruhelage der Schulter bzw. des Kopfes im Oberkörper (x, y); z kommt aus CUSTOM1.w
// Gelenke: 0 Oberkörper, 1 Kopf, 2 Hüfte L, 3 Knie L, 4 Hüfte R, 5 Knie R, 6 Schulter L, 7 Ellbogen L, 8 Schulter R, 9 Ellbogen R.
// Handfassung: 0 keine, 1 lockere Hand, 2 Faust – die gerade nicht gehaltene fällt auf den Ellbogen zusammen (sk_fig.y/z).

instance uniform vec4 sk_q0 : instance_index(0) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q1 : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q2 : instance_index(2) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q3 : instance_index(3) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q4 : instance_index(4) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q5 : instance_index(5) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q6 : instance_index(6) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q7 : instance_index(7) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q8 : instance_index(8) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_q9 : instance_index(9) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 sk_t0 : instance_index(10);   // Oberkörper-Drehpunkt (Raum der Figur)
instance uniform vec4 sk_t2 : instance_index(11);   // Hüfte links
instance uniform vec4 sk_t4 : instance_index(12);   // Hüfte rechts
instance uniform vec4 sk_fig : instance_index(13) = vec4(1.0, 0.0, 0.0, 0.0);   // x = Größe s, y/z = Faust links/rechts (1)

vec3 sk_rot(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

vec4 sk_quat(int b) {
	if (b == 0) return sk_q0;
	if (b == 1) return sk_q1;
	if (b == 2) return sk_q2;
	if (b == 3) return sk_q3;
	if (b == 4) return sk_q4;
	if (b == 5) return sk_q5;
	if (b == 6) return sk_q6;
	if (b == 7) return sk_q7;
	if (b == 8) return sk_q8;
	return sk_q9;
}

// Punkt p (Netzraum des Teils) in den Raum der Figur. hand = false: Handfassung nicht prüfen (Hilfspunkte wie die Halsachse).
vec3 sk_point(vec3 p, vec4 c0, vec4 c1, vec4 c2, bool hand) {
	float s = sk_fig.x;
	int code = int(c0.w + 0.5);
	int bone = code % 16;
	int grip = code / 16;
	p = (p + c0.xyz) * s;
	if (hand && grip > 0) {
		float fist = bone == 7 ? sk_fig.y : sk_fig.z;
		if ((grip == 2) != (fist > 0.5)) {
			p = vec3(0.0);   // die andere Fassung: auf den Ellbogen zusammenfallen lassen
		}
	}
	if (bone == 3 || bone == 5 || bone == 7 || bone == 9) {
		p = sk_rot(sk_quat(bone), p) + c1.xyz * s;
		bone -= 1;
	}
	if (bone == 1 || bone == 6 || bone == 8) {
		p = sk_rot(sk_quat(bone), p) + vec3(c2.x, c2.y, c1.w) * s;
		bone = 0;
	}
	vec3 t = bone == 2 ? sk_t2.xyz : (bone == 4 ? sk_t4.xyz : sk_t0.xyz);
	return sk_rot(sk_quat(bone), p) + t;
}

// Richtung (Normale) – nur die Drehungen der Kette.
vec3 sk_dir(vec3 d, vec4 c0) {
	int bone = int(c0.w + 0.5) % 16;
	if (bone == 3 || bone == 5 || bone == 7 || bone == 9) {
		d = sk_rot(sk_quat(bone), d);
		bone -= 1;
	}
	if (bone == 1 || bone == 6 || bone == 8) {
		d = sk_rot(sk_quat(bone), d);
		bone = 0;
	}
	return sk_rot(sk_quat(bone), d);
}
