// shock_lens.gdshader – KRÜMMUNG einer Explosion: eine zur Kamera gedrehte Scheibe, die das Bild dahinter
// verbiegt. Zwei Wirkungen in einem Shader:
//   1) DRUCKWELLE – auf dem Wellenkamm wird das Bild radial nach AUSSEN geschoben. Der Kamm wandert von der
//      Mitte zum Rand (progress) und verliert dabei an Kraft. Das liest sich als Verdichtungsring, der durch
//      die Strasse läuft: Fassaden hinter ihm knicken kurz weg und federn zurück.
//   2) KERNSOG – nur bei sehr grossen Detonationen (core > 0): direkt am Feuerball zieht es das Bild kurz zur
//      Mitte, wie eine Linse. Das ist der Moment, bevor die Welle losläuft.
// Dazu eine CHROMATISCHE AUFSPALTUNG am Kamm: Rot und Blau werden unterschiedlich weit versetzt, der Ring
// bekommt einen prismatischen Saum. Ohne das sieht die Verzerrung nach Glasfehler aus, nicht nach Druck.
//
// ZUR DECKKRAFT, dieselbe Falle wie bei heat_haze.gdshader: screen_tex entsteht VOR dem Transparent-Pass.
// Wo diese Scheibe voll deckt, verschwindet alles Durchsichtige, das vorher gezeichnet wurde (Feuerball,
// Rauch, Regen). Deshalb deckt sie NUR auf dem schmalen Kamm und läuft überall sonst auf null aus, und sie
// wird über render_priority vor den Partikeln gezeichnet (siehe fx.shock_lens).
//
// progress und strength sind INSTANCE-Uniforms: alle Linsen teilen sich EIN Material, jede hat trotzdem
// ihren eigenen Stand. Ein eigenes ShaderMaterial je Explosion war im Staub schon einmal die Ursache eines
// Rucklers (siehe dust_cloud.gd).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float thickness = 0.28;    // Breite des Kamms (0..1 der Scheibe)
uniform float chroma = 0.55;       // wie weit Rot und Blau auseinanderlaufen (bewusst kräftig)

instance uniform float progress = 0.0;   // 0 = Mitte, 1 = Rand
instance uniform float strength = 0.05;  // Versatz in Bildschirmanteilen
instance uniform float core = 0.0;       // Kernsog (0 = aus)

void vertex() {
	// Billboard: immer zur Kamera, Größe aus der Modellmatrix (wie heat_haze)
	mat4 look = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 size = mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * look * size;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 d = UV - vec2(0.5);
	float len = length(d);
	float r = len * 2.0;                       // 0 in der Mitte, 1 am Rand der Scheibe
	vec2 dir = len > 0.0001 ? d / len : vec2(0.0);

	// Kamm der Druckwelle: schmales Band um den Radius progress
	float ring = smoothstep(thickness, 0.0, abs(r - progress));
	// Die Welle verliert nach aussen an Kraft, und ganz am Rand läuft die Scheibe weich aus
	float fade = (1.0 - progress) * smoothstep(1.0, 0.82, r);
	float push = ring * strength * fade;

	// Kernsog: stark in der Mitte, nur in der ersten Hälfte der Welle
	float pull = core * exp(-r * 5.0) * (1.0 - smoothstep(0.0, 0.55, progress));

	vec2 offset = dir * (push - pull);
	float c = chroma * ring * fade;
	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + offset * (1.0 + c)).r;
	col.g = texture(screen_tex, SCREEN_UV + offset).g;
	col.b = texture(screen_tex, SCREEN_UV + offset * (1.0 - c)).b;

	ALBEDO = col;
	// Nur dort decken, wo wirklich verbogen wird – sonst radiert die Scheibe den Feuerball aus.
	ALPHA = clamp(ring * fade * 1.6 + pull * 10.0, 0.0, 1.0);
}
