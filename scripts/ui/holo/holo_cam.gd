extends Control
## holo_cam.gd – HOLOGRAMM IM KAMERABILD (Nutzerwünsche 2026-10-05: „im Menü … wird mir das 3D-Modell als Hologramm
## drehend langsam angezeigt“ und „das kannst du direkt in der TARGET-Tab bei den Cams anzeigen“): füllt den CAM-Rahmen
## einer Akte (briefing_screen._make_still) und zeigt EIN Ding als langsam kreisendes Hologramm. Die Ecken, CAM-Kennung
## und REC des Rahmens zeichnet der Bildschirm darüber – diese Fläche liegt zwischen Rauschgrund und Stempel.
##
## AUFBAU
##   SubViewport mit EIGENER Welt (own_world_3d): durchsichtiger Grund, eigene Kamera, keine Lichter – das Modell steht
##   in keiner Stadt. Ein TextureRect legt das Bild ADDITIV auf den Rahmen (canvas blend_add): Schwarz fügt nichts
##   hinzu, das Hologramm leuchtet über dem Rauschen; ein kleiner Schein (8 Abtastungen) lässt es glimmen.
##   Hologramm-Material JE KAMERA als material_override auf jedem GeometryInstance3D des Modells – die geteilten
##   Materialien von Figuren, Objekten und Waffen bleiben unberührt. Unbeleuchtet und additiv: Fresnel-Rand, Cyan unten
##   → Violett oben (Kirche: Gold → Bernstein), jede dritte Bildzeile dunkler, feine nach oben laufende Linien, eine
##   Abtastbande, leichtes Flackern mit seltenen Einbrüchen und ab und zu ein seitlich verrutschter Streifen (Störung,
##   im Vertex-Shader). Tiefen-Vorpass (depth_prepass_alpha): nur die vorderste Fläche leuchtet – eine durchsichtig
##   aufaddierte Figur wäre ein heller Klumpen ohne Gesicht. Beim ersten Erscheinen baut sich das Modell von unten
##   nach oben hinter einer hellen Kante auf.
##   Darunter ein Projektor: schwacher Bodenring, kleiner Sender und ein Lichtkegel mit Strahlen, aus dem es aufsteigt.
##   Drehteller 20°/s, leicht von oben (PITCH_DEG), Personen ganz von Kopf bis Fuß.
##
## DURCHSCHEINEND STATT MASSIV (Polish 2026-10-05, dritter Durchgang – Konsole und Tank wirkten wie bemalte Klötze):
##   Ein Hologramm liest sich über Umriss und Kanten, die Flächen dazwischen bleiben fast dunkel. Original-Objekte und
##   Straßenmöbel (Meta "holo_facet") rechnen die Flächennormale aus den Bildableitungen – große ebene Flächen sind
##   eben, gemittelte Eckennormalen ließen sie gleichmäßig mittelhell leuchten – mit niedriger Grundhelligkeit und
##   engerem Fresnel. Ihre Knickkanten (Meta "holo_edges", holo_models.edge_lines) leuchten als Linien: sichtbare hell,
##   verdeckte schwach durch das Objekt hindurch (zweiter Durchgang ohne Tiefentest). Jede Fläche deckelt ihre
##   Helligkeit weich (soft_cap: Farbton bleibt, nichts brennt weiß aus), der Schein im Rahmen ebenso. Die Waffe in der
##   Hand (Meta "holo_accent") leuchtet heller und zum Randton hin – sie soll sich neben dem Körper lesen lassen.
##
## BILDAUSSCHNITT (_frame_camera): aus dem RADIALPROFIL des Modells (je Höhenstreifen der größte Abstand zur Drehachse –
##   aus den Ecken jedes Teils bzw. den echten Ecken eines Original-Objekts, Meta "holo_points"), nicht aus einem
##   Zylinder um die ganze Hüllbox: Ein Achteck-Tank ist schmaler als die Diagonale seiner Box, ein Kopf schmaler als
##   die ausgestreckte Waffe. Jeder Profilkreis und der Projektorring müssen in JEDER Drehung im freien Teil des
##   CAM-Rahmens bleiben: oben außen stehen CAM-Kennung und REC (dort nur bis STAMP_Y), unten außen die Eckwinkel.
##   Ein schmaler Kopf darf zwischen Kennung und REC höher hinauf – Personen stehen so größer im Bild. Figuren drehen
##   sich um ihre Füße (Meta "holo_axis"), der Projektorring richtet sich nach dem Fuß des Modells (RING_BASE_SHARE) –
##   eine Waffe im Anschlag macht den Ring nicht breit, und seine Ellipse nimmt der Figur unten keinen Platz.
##
## KOSTEN: Gerendert wird NUR, solange die Kamera wirklich zu sehen ist – Reiter sichtbar, Karte nicht aus der
## Rollfläche gerollt, Rahmen schon eingeblendet (Holo-Aufbau), Bildschirm im Baum. Sonst steht der Drehteller und die
## SubViewport rendert nicht (UPDATE_DISABLED). Bildgröße = Rahmengröße in echten Fensterpixeln, höchstens MAX_PX;
## RENDER_HZ Bilder je Sekunde reichen für 20°/s.
##
## MODELL: kommt aus holo_models.gd (Vorrat des Briefings, höchstens ein Neubau je Bild – bis dahin steht SCANNING da).
## Verlässt die Kamera den Baum, gibt sie das Modell an den Vorrat zurück. Drahtwürfel-Rückfall: NO SCAN DATA.
##
##   HoloCam.new(models, spec, gold := false)    models = holo_models.gd-Instanz, spec = Bauplan (spec_for_*)

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")

const TURN_SPEED := deg_to_rad(20.0)
const PITCH_DEG := 16.0            # Kamera leicht von oben
const FOV := 30.0                  # senkrechter Bildwinkel
const START_TURN := deg_to_rad(-28.0)   # Anfangsdrehung zur Meta "holo_yaw": Dreiviertelansicht statt platt von vorn
const RING_POINTS := 12            # Punkte je Kreis beim Einpassen
const PROFILE_BINS := 12           # Höhenstreifen des Radialprofils
const FIT_STEPS := 22              # Halbierungen bei der Suche nach dem Kameraabstand
## Freie Fläche des CAM-Rahmens in Bildkoordinaten (Mitte 0, Rand ±1, oben +). Gehört zu den Stempeln, die
## briefing_screen._paint_still_overlay in den Porträtrahmen 150 x 112 zeichnet: Eckwinkel 6..24 px vom Rand,
## „CAM xxxx“ links oben bis rund 21 px tief und 57 px breit, REC rechts oben.
## Seitlich darf es bis fast an den Rand: Dort stehen nur zwischen den Stempeln oben und den Eckwinkeln unten keine
## Zeichen, und dorthin kommt ein Punkt jenseits von STAMP_X / CORNER_X ohnehin nur zwischen STAMP_Y und CORNER_Y.
const SAFE_X := 0.93               # seitlich
const SAFE_TOP := 0.93             # oben in der Mitte (zwischen Kennung und REC)
const SAFE_BOTTOM := -0.94         # unten in der Mitte
const STAMP_X := 0.2               # außerhalb dieser Mitte stehen oben Kennung und REC …
const STAMP_TEXT_Y := 0.6          # … ihre Schrift bis hier herunter (Grundlinie 21 px unter dem Rand) …
const STAMP_Y := 0.55              # … und jenseits von CORNER_X die oberen Eckwinkel bis hier
const CORNER_X := 0.66             # unten außen die Eckwinkel …
const CORNER_Y := -0.55            # … bis hier hinauf
## Projektorring: Halbmesser zum Fuß des Modells (Torus 1,0 ± 0,03, so skaliert). Gemessen am untersten Viertel des
## Radialprofils, nicht am weitesten Punkt: Unter einer Figur mit Waffe im Anschlag läge sonst ein Ring so breit wie
## die Waffe weit reicht, und seine Ellipse nähme der Figur unten Platz. Mindestens RING_MIN des Modellhalbmessers.
const RING_SCALE := 1.08
const RING_OUTER := 1.03
const RING_BASE_SHARE := 0.25
const RING_MIN := 0.6
## Flächen: Vorgabe Figur (glatte Normalen, Fresnel trägt), Objekt (eben, dunkel – die Kanten tragen)
const FIGURE_BASE := 0.075
const FIGURE_RIM_POWER := 2.4
const FIGURE_RIM_GAIN := 0.95
## Objekt: Eine ebene Fläche hat EINEN Winkel zur Kamera – der Deckel eines Tanks liegt bei 16° Blick von oben fast
## streifend und würde mit dem Fresnel der Figuren (2,4 / 0,95) als helle Platte leuchten. Enger und schwächer.
const OBJECT_BASE := 0.03
const OBJECT_RIM_POWER := 4.5
const OBJECT_RIM_GAIN := 0.55
## Kanten: sichtbare hell, verdeckte durchscheinend; Abstand zur Kamera gegen Z-Fighting (Anteil der Modellgröße)
const EDGE_STRENGTH := 0.72
const EDGE_HIDDEN_STRENGTH := 0.2
const EDGE_LIFT := 0.004
const MAX_PX := 320.0              # längste Bildseite der SubViewport
const MIN_PX := 16
const RENDER_HZ := 30.0
const REVEAL_TIME := 0.7           # Aufbau von unten nach oben
const CAPTION_HZ := 8.0
const ALPHA_MIN := 0.02            # darunter ist der Rahmen (Holo-Aufbau) noch unsichtbar

## Farben: [unten, oben, Rand] – Vorgabe Cyan → Violett, Kirche Gold → Bernstein
const TINT := [Color(0.18, 0.92, 1.0), Color(0.62, 0.38, 1.0), Color(0.78, 1.0, 1.0)]
const TINT_GOLD := [Color(1.0, 0.8, 0.3), Color(1.0, 0.5, 0.16), Color(1.0, 0.96, 0.78)]

const HOLO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_prepass_alpha, world_vertex_coords, fog_disabled;

uniform vec3 tint_low : source_color = vec3(0.18, 0.92, 1.0);
uniform vec3 tint_high : source_color = vec3(0.62, 0.38, 1.0);
uniform vec3 tint_rim : source_color = vec3(0.78, 1.0, 1.0);
uniform float height = 1.8;        // Modellhöhe, Fuß bei y = 0
uniform float glitch_shift = 0.1;  // so weit verrutscht ein Störstreifen (m)
uniform float reveal = 1.0;        // Aufbau 0..1 von unten nach oben
uniform float seed = 0.0;
uniform float wire = 0.0;          // 1 = Linien (Drahtwürfel): ohne Fresnel gleichmäßig hell
uniform float facet = 0.0;         // 1 = Flächennormale aus den Bildableitungen (Objekte: große ebene Flächen)
uniform float base = 0.075;        // Grundhelligkeit einer Fläche, die zur Kamera schaut
uniform float rim_power = 2.4;     // Fresnel: je höher, desto enger am Umriss
uniform float rim_gain = 0.95;
uniform float accent = 0.0;        // 1 = Waffe in der Hand: heller, zum Randton hin

varying float h01;
varying float slice;

float hash1(float n) {
	return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

// Helligkeit weich deckeln, Farbton behalten: über knee läuft die hellste Komponente gegen ceil_v
vec3 soft_cap(vec3 c, float knee, float ceil_v) {
	float peak = max(c.r, max(c.g, c.b));
	if (peak <= knee) {
		return c;
	}
	float span = ceil_v - knee;
	return c * ((knee + span * (1.0 - exp(-(peak - knee) / span))) / peak);
}

void vertex() {
	h01 = VERTEX.y / max(height, 0.001);
	// Störung: in seltenen Zeitfenstern verrutscht ein waagrechter Streifen seitlich (Bildschirm-rechts)
	float t = TIME * 2.3 + seed;
	float slot = floor(t);
	float on = step(0.86, hash1(slot)) * step(fract(t), 0.28);
	float band = mix(0.12, 0.88, hash1(slot + 17.0));
	slice = on * step(abs(h01 - band), 0.05);
	VERTEX += INV_VIEW_MATRIX[0].xyz * (hash1(slot + 31.0) - 0.5) * 2.0 * glitch_shift * slice;
}

void fragment() {
	// Ableitungen vor dem discard (danach sind die Nachbarn im Pixelvierer nicht mehr verlässlich)
	vec3 flat_n = cross(dFdx(VERTEX), dFdy(VERTEX));
	if (h01 > reveal + 0.002) {
		discard;
	}
	vec3 view = normalize(VIEW);
	float n_len = length(NORMAL);
	float facing = n_len > 0.0001 ? abs(dot(NORMAL / n_len, view)) : 1.0;
	float flat_len = length(flat_n);
	if (flat_len > 1e-14) {
		facing = mix(facing, abs(dot(flat_n / flat_len, view)), facet);
	}
	float fres = pow(1.0 - clamp(facing, 0.0, 1.0), rim_power);
	vec3 col = mix(mix(tint_low, tint_high, clamp(h01, 0.0, 1.0)), tint_rim, accent * 0.4);
	float body = mix(base + rim_gain * fres, 0.9, wire) * (1.0 + accent * 1.3);
	float rows = mod(floor(FRAGCOORD.y), 3.0) < 1.0 ? mix(0.55, 0.4, facet) : 1.0;
	float lines = 0.8 + 0.2 * step(0.5, fract(h01 * 40.0 - TIME * 0.4));
	float sweep_y = fract(TIME / 3.2 + seed * 0.13) * 1.3 - 0.15;
	float sweep = smoothstep(0.06, 0.0, abs(h01 - sweep_y)) * mix(0.4, 0.05 + 0.35 * fres, facet);
	float flick = 0.93 + 0.07 * sin(TIME * 31.0 + seed) * sin(TIME * 7.3);
	flick -= step(0.97, hash1(floor(TIME * 9.0))) * 0.35;
	float front = smoothstep(0.035, 0.0, abs(h01 - reveal)) * step(reveal, 0.999);
	vec3 c = col * body * rows * lines
		+ tint_rim * (fres * 0.3 * rim_gain * (1.0 - wire) + sweep + slice * 0.5 + front * 1.4);
	ALBEDO = soft_cap(c * flick, 0.5, 0.88);
	ALPHA = 1.0;
}
"""

## Knickkanten der Objekte (Meta "holo_edges", Linien): dieselbe Störung und derselbe Aufbau wie die Flächen, damit
## Kante und Fläche zusammen verrutschen. {EXTRA} = ", depth_test_disabled" für den Durchschein-Pass der verdeckten.
const EDGE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, world_vertex_coords, fog_disabled{EXTRA};

uniform vec3 tint_low : source_color = vec3(0.18, 0.92, 1.0);
uniform vec3 tint_high : source_color = vec3(0.62, 0.38, 1.0);
uniform vec3 tint_rim : source_color = vec3(0.78, 1.0, 1.0);
uniform float height = 1.8;
uniform float glitch_shift = 0.1;
uniform float reveal = 1.0;
uniform float seed = 0.0;
uniform float strength = 0.7;      // sichtbare Kanten hell, verdeckte schwach
uniform float lift = 0.01;         // so weit zur Kamera gerückt: die Linie liegt sonst genau auf ihrer Fläche

varying float h01;
varying float slice;

float hash1(float n) {
	return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

void vertex() {
	h01 = VERTEX.y / max(height, 0.001);
	float t = TIME * 2.3 + seed;
	float slot = floor(t);
	float on = step(0.86, hash1(slot)) * step(fract(t), 0.28);
	float band = mix(0.12, 0.88, hash1(slot + 17.0));
	slice = on * step(abs(h01 - band), 0.05);
	VERTEX += INV_VIEW_MATRIX[0].xyz * (hash1(slot + 31.0) - 0.5) * 2.0 * glitch_shift * slice;
	VERTEX += normalize(INV_VIEW_MATRIX[3].xyz - VERTEX) * lift;
}

void fragment() {
	if (h01 > reveal + 0.002) {
		discard;
	}
	vec3 col = mix(mix(tint_low, tint_high, clamp(h01, 0.0, 1.0)), tint_rim, 0.35);
	float sweep_y = fract(TIME / 3.2 + seed * 0.13) * 1.3 - 0.15;
	float sweep = smoothstep(0.06, 0.0, abs(h01 - sweep_y));
	float flick = 0.93 + 0.07 * sin(TIME * 31.0 + seed) * sin(TIME * 7.3);
	flick -= step(0.97, hash1(floor(TIME * 9.0))) * 0.35;
	float front = smoothstep(0.035, 0.0, abs(h01 - reveal)) * step(reveal, 0.999);
	vec3 c = (col * (1.0 + sweep * 0.8) + tint_rim * (slice * 0.4 + front * 1.2)) * strength;
	ALBEDO = c * flick;
	ALPHA = 1.0;
}
"""

const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(0.3, 0.95, 1.0);
uniform float strength = 1.0;
uniform float cone = 1.0;          // 1 = Lichtkegel (Verlauf nach oben, Strahlen), 0 = Ring am Boden (gleichmäßig)

varying float y01;
varying float ang;

void vertex() {
	y01 = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	ang = atan(VERTEX.x, VERTEX.z);
}

void fragment() {
	float n_len = length(NORMAL);
	float edge = n_len > 0.0001 ? 1.0 - abs(dot(NORMAL / n_len, normalize(VIEW))) : 0.0;
	float rays = 0.55 + 0.45 * sin(ang * 14.0 + TIME * 0.8);
	float fade = pow(1.0 - y01, 1.6);
	float flick = 0.9 + 0.1 * sin(TIME * 23.0);
	float k = mix(0.5, fade * (0.015 + 0.08 * edge) * rays, cone);
	ALBEDO = tint * k * strength * flick;
	ALPHA = 1.0;
}
"""

const COMPOSITE_SHADER := """
shader_type canvas_item;
render_mode blend_add;

uniform float fade = 1.0;          // Deckkraft des Rahmens (Holo-Aufbau) – COLOR enthält hier schon die Textur
uniform float glow = 0.45;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec3 src = texture(TEXTURE, UV).rgb;
	vec3 halo = texture(TEXTURE, UV + vec2(2.0, 0.0) * px).rgb + texture(TEXTURE, UV - vec2(2.0, 0.0) * px).rgb
		+ texture(TEXTURE, UV + vec2(0.0, 2.0) * px).rgb + texture(TEXTURE, UV - vec2(0.0, 2.0) * px).rgb
		+ texture(TEXTURE, UV + vec2(4.0, 4.0) * px).rgb + texture(TEXTURE, UV - vec2(4.0, 4.0) * px).rgb
		+ texture(TEXTURE, UV + vec2(4.0, -4.0) * px).rgb + texture(TEXTURE, UV - vec2(4.0, -4.0) * px).rgb;
	vec3 c = src + halo * (glow / 8.0);
	// Samt Schein weich gedeckelt (Farbton bleibt): ein großes Objekt brennt sonst im Rahmen weiß aus
	float peak = max(c.r, max(c.g, c.b));
	if (peak > 0.6) {
		c *= (0.6 + 0.35 * (1.0 - exp(-(peak - 0.6) / 0.35))) / peak;
	}
	COLOR = vec4(c * fade, 1.0);
}
"""


## Beschriftung über dem Bild (SCANNING / NO SCAN DATA) – zeichnet über die Kamera
class Caption extends Control:
	var cam   # holo_cam.gd (ungetypt: die Felder der äußeren Klasse kennt der Prüfer hier nicht)

	func _init(p_cam: Control) -> void:
		cam = p_cam
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		cam._paint_caption(self)


var _models   # holo_models.gd-Instanz (ungetypt: der Bildschirm reicht sie durch)
var _spec: Dictionary = {}
var _tint: Array = TINT
var _viewport: SubViewport
var _pivot: Node3D
var _camera: Camera3D
var _ring: MeshInstance3D
var _emitter: MeshInstance3D
var _cone: MeshInstance3D
var _view: TextureRect
var _caption: Caption
var _model: Node3D
var _fallback := false
var _mat: ShaderMaterial          # Flächen
var _wire_mat: ShaderMaterial     # Linien des Drahtwürfels
var _accent_mat: ShaderMaterial   # Waffe in der Hand
var _edge_mat: ShaderMaterial     # Knickkanten (sichtbar); next_pass = _edge_hidden_mat
var _edge_hidden_mat: ShaderMaterial
var _model_mats: Array[ShaderMaterial] = []   # alle Hologramm-Materialien (Aufbau, Höhe, Störung gemeinsam)
var _profile := PackedVector3Array()   # Radialprofil: je Höhenstreifen (unten, oben, Halbmesser)
var _framed_aspect := -1.0        # Seitenverhältnis des letzten Einpassens (reines Skalieren passt nicht neu ein)
var _ring_mat: ShaderMaterial
var _cone_mat: ShaderMaterial
var _composite: ShaderMaterial
var _active := false
var _shown_once := false          # erstes Bild angefordert: erst dann zeigt das TextureRect etwas
var _render_wait := 0.0
var _turn := 0.0
var _reveal := 1.0
var _px := Vector2i.ZERO
var _radius := 0.5
var _ring_r := 0.54                # Halbmesser des Projektorrings (Mitte des Torus)
var _height := 1.0
var _clock := 0.0
var _caption_wait := 0.0
var _fade := -1.0


func _init(models, spec: Dictionary, gold := false) -> void:
	name = "HoloCam"
	_models = models
	_spec = spec
	_tint = TINT_GOLD if gold else TINT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_viewport = SubViewport.new()
	_viewport.name = "World"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.gui_disable_input = true
	_viewport.audio_listener_enable_3d = false
	_viewport.positional_shadow_atlas_size = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.size = Vector2i(MIN_PX, MIN_PX)
	add_child(_viewport)
	var root := Node3D.new()
	root.name = "Stage"
	_viewport.add_child(root)
	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	root.add_child(_pivot)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = FOV
	_camera.current = true
	root.add_child(_camera)

	var code: String = HOLO_SHADER
	var holo_shader: Shader = _models.shared("holo", code) if _models != null else _shader(code)
	_mat = _holo_material(holo_shader, 0.0)
	_wire_mat = _holo_material(holo_shader, 1.0)
	_accent_mat = _holo_material(holo_shader, 0.0)
	_accent_mat.set_shader_parameter("accent", 1.0)
	_accent_mat.set_shader_parameter("facet", 0.5)   # Waffen sind kantig gebaut
	var edge_code: String = EDGE_SHADER.replace("{EXTRA}", "")
	var hidden_code: String = EDGE_SHADER.replace("{EXTRA}", ", depth_test_disabled")
	_edge_mat = _tinted(_models.shared("edge", edge_code) if _models != null else _shader(edge_code))
	_edge_mat.set_shader_parameter("strength", EDGE_STRENGTH)
	_edge_hidden_mat = _tinted(_models.shared("edge_hidden", hidden_code) if _models != null else _shader(hidden_code))
	_edge_hidden_mat.set_shader_parameter("strength", EDGE_HIDDEN_STRENGTH)
	_edge_hidden_mat.set_shader_parameter("lift", 0.0)
	_edge_mat.next_pass = _edge_hidden_mat
	_model_mats = [_mat, _wire_mat, _accent_mat, _edge_mat, _edge_hidden_mat]
	var beam_code: String = BEAM_SHADER
	var beam_shader: Shader = _models.shared("beam", beam_code) if _models != null else _shader(beam_code)
	_ring_mat = _beam_material(beam_shader, 0.0, 0.5)
	_cone_mat = _beam_material(beam_shader, 1.0, 1.0)
	_build_projector()

	_view = TextureRect.new()
	_view.name = "View"
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.visible = false
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_composite = ShaderMaterial.new()
	var composite_code: String = COMPOSITE_SHADER
	_composite.shader = _models.shared("composite", composite_code) if _models != null else _shader(composite_code)
	_view.material = _composite
	add_child(_view)
	_caption = Caption.new(self)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_caption)


static func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	return shader


func _holo_material(shader: Shader, wire: float) -> ShaderMaterial:
	var mat := _tinted(shader)
	mat.set_shader_parameter("wire", wire)
	return mat


## Material mit Farben und Störungs-Würfel der Kamera – derselbe seed für Flächen und Kanten, sonst verrutschten sie
## nicht gemeinsam
func _tinted(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint_low", _tint[0])
	mat.set_shader_parameter("tint_high", _tint[1])
	mat.set_shader_parameter("tint_rim", _tint[2])
	mat.set_shader_parameter("seed", float(absi(hash(str(_spec.get("key", "")))) % 997) * 0.1)
	return mat


func _beam_material(shader: Shader, cone: float, strength: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", (_tint[0] as Color).lerp(_tint[2], 0.3))
	mat.set_shader_parameter("cone", cone)
	mat.set_shader_parameter("strength", strength)
	return mat


## Projektor unter dem Modell: Bodenring, kleiner Sender, Lichtkegel (Maßstab setzt _fit_model nach dem Modell).
## Hängt am Drehteller – die Strahlen im Kegel kreisen mit.
func _build_projector() -> void:
	_ring = _projector_part(_torus(1.0, 0.03), _ring_mat)
	_emitter = _projector_part(_torus(0.3, 0.05), _ring_mat)
	var cone := CylinderMesh.new()
	cone.top_radius = 1.0
	cone.bottom_radius = 0.3
	cone.height = 1.0
	cone.radial_segments = 32
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	_cone = _projector_part(cone, _cone_mat)
	for part: MeshInstance3D in [_ring, _emitter, _cone]:
		part.visible = false
		_pivot.add_child(part)


func _projector_part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


static func _torus(radius: float, thickness: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 48
	mesh.ring_segments = 4
	return mesh


func _ready() -> void:
	_view.texture = _viewport.get_texture()


## Kamera geht (Karte ersetzt, Bildschirm zu): Modell zurück in den Vorrat. Die Kinder sind schon aus dem Baum, der
## Drehteller ist nicht mehr gesperrt – das Lösen ist hier erlaubt.
func _exit_tree() -> void:
	_active = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _model != null and is_instance_valid(_model):
		var model := _model
		_model = null
		if _models != null:
			_models.give_back(str(_spec.get("key", "")), model)
	_model = null
	_shown_once = false
	_view.visible = false


func _process(delta: float) -> void:
	_clock += delta
	var want := _wanted()
	if want != _active:
		_active = want
		if not want:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			_render_wait = 0.0
	if not _active:
		return
	_update_caption(delta)
	_fit_pixels()
	if _model == null:
		_try_take()
		if _model == null:
			return
	_turn = fmod(_turn + delta * TURN_SPEED, TAU)
	_pivot.rotation.y = _turn
	if _reveal < 1.0:
		_reveal = minf(_reveal + delta / REVEAL_TIME, 1.0)
		_set_all("reveal", _reveal)
	_render_wait -= delta
	if _render_wait <= 0.0:
		_render_wait = 1.0 / RENDER_HZ
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if not _shown_once:
			_shown_once = true
			_view.visible = true


## Zu sehen? Sichtbar im Baum, Rahmen eingeblendet und innerhalb aller beschneidenden Vorfahren (Rollfläche) im Fenster
func _wanted() -> bool:
	if not is_visible_in_tree() or size.x < 4.0 or size.y < 4.0:
		return false
	var fade := _alpha()
	if not is_equal_approx(fade, _fade):
		_fade = fade
		_composite.set_shader_parameter("fade", clampf(fade, 0.0, 1.0))
	if fade < ALPHA_MIN:
		return false
	var rect := get_global_rect()
	var clip := get_viewport_rect()
	var node := get_parent()
	while node != null:
		var control := node as Control
		if control == null:
			break
		if control.clip_contents:
			clip = clip.intersection(control.get_global_rect())
		node = node.get_parent()
	return clip.intersects(rect)


## Deckkraft samt aller Vorfahren (der Holo-Kasten blendet seinen Inhalt über modulate ein)
func _alpha() -> float:
	var a := modulate.a * self_modulate.a
	var node := get_parent()
	while node != null:
		var item := node as CanvasItem
		if item == null:
			break
		a *= item.modulate.a
		node = node.get_parent()
	return a


## Bildgröße der SubViewport = Rahmen in echten Fensterpixeln (Menü: Oberfläche 1152 breit, Fenster 1920), höchstens MAX_PX
func _fit_pixels() -> void:
	var scale := get_global_transform_with_canvas().get_scale() * get_viewport().get_final_transform().get_scale()
	var want := size * Vector2(absf(scale.x), absf(scale.y))
	var longest := maxf(want.x, want.y)
	if longest > MAX_PX:
		want *= MAX_PX / longest
	var px := Vector2i(maxi(roundi(want.x), MIN_PX), maxi(roundi(want.y), MIN_PX))
	if px == _px:
		return
	_px = px
	_viewport.size = px
	# Der Ausschnitt hängt nur am Seitenverhältnis – beim Holo-Aufbau skaliert der Rahmen in jedem Bild
	var aspect := float(px.x) / float(px.y)
	if _model != null and absf(aspect - _framed_aspect) > 0.005:
		_frame_camera()


func _try_take() -> void:
	if _models == null:
		return
	var node: Node3D = _models.take(_spec)
	if node != null:
		_attach(node)


## Modell auf den Drehteller: Hologramm-Material je Teil (Flächen, Drahtwürfel-Linien, Knickkanten, Waffe in der
## Hand), Lichter und Schilder aus, auf die Achse gerückt (Mitte der Grundfläche, Fuß bei y = 0), Kamera eingepasst,
## Aufbau von unten beginnt. Meta "holo_facet" (0..1) am Modell: wie eben seine Flächen gerechnet werden.
func _attach(node: Node3D) -> void:
	_model = node
	_fallback = node.has_meta("holo_fallback")
	_pivot.rotation = Vector3.ZERO
	node.position = Vector3.ZERO
	node.rotation = Vector3.ZERO
	_pivot.add_child(node)
	var facet := clampf(float(node.get_meta("holo_facet")), 0.0, 1.0) if node.has_meta("holo_facet") else 0.0
	_mat.set_shader_parameter("facet", facet)
	_mat.set_shader_parameter("base", lerpf(FIGURE_BASE, OBJECT_BASE, facet))
	_mat.set_shader_parameter("rim_power", lerpf(FIGURE_RIM_POWER, OBJECT_RIM_POWER, facet))
	_mat.set_shader_parameter("rim_gain", lerpf(FIGURE_RIM_GAIN, OBJECT_RIM_GAIN, facet))
	for found: Node in node.find_children("*", "GeometryInstance3D", true, false):
		var geo := found as GeometryInstance3D
		if geo is Label3D:
			geo.visible = false
			continue
		var mat := _mat
		if geo.has_meta("holo_wire"):
			mat = _wire_mat
		elif geo.has_meta("holo_edges"):
			mat = _edge_mat
		elif _in_accent(geo, node):
			mat = _accent_mat
		geo.material_override = mat
		geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geo.visibility_range_begin = 0.0
		geo.visibility_range_end = 0.0
	for found: Node in node.find_children("*", "Light3D", true, false):
		(found as Light3D).visible = false
	_fit_model(node)
	var yaw := float(node.get_meta("holo_yaw")) if node.has_meta("holo_yaw") else 0.0
	_turn = yaw + START_TURN
	_pivot.rotation.y = _turn
	_reveal = 0.0
	_set_all("reveal", 0.0)
	_caption.queue_redraw()


## Teil der Waffe in der Hand? (Meta "holo_accent" an ihm oder einem Vorfahren unterhalb des Modells)
static func _in_accent(geo: Node, root: Node) -> bool:
	var walk := geo
	while walk != null and walk != root:
		if walk.has_meta("holo_accent"):
			return true
		walk = walk.get_parent()
	return false


func _set_all(param: String, value: Variant) -> void:
	for mat: ShaderMaterial in _model_mats:
		mat.set_shader_parameter(param, value)


## Hüllbox und Radialprofil in Drehteller-Koordinaten messen (nur sichtbare Geometrie – das unsichtbare Handy der
## Punks zählt nicht), das Modell auf die Achse rücken, Projektor und Kamera danach setzen. Profilpunkte: die echten
## Ecken eines Original-Objekts (Meta "holo_points", holo_models._object), sonst die Ecken der Hüllbox JEDES Teils –
## ein Arm ist eine schmale Box entlang des Arms, die ganze Figur eine breite.
func _fit_model(node: Node3D) -> void:
	var box := AABB()
	var has := false
	var inv := _pivot.global_transform.affine_inverse()
	var points := PackedVector3Array()
	for found: Node in node.find_children("*", "GeometryInstance3D", true, false):
		var geo := found as GeometryInstance3D
		if not geo.is_visible_in_tree():
			continue
		var xf := inv * geo.global_transform
		var part := geo.get_aabb()
		var local := xf * part
		box = box.merge(local) if has else local
		has = true
		for k in 8:
			points.append(xf * part.get_endpoint(k))
	if not has or box.size.length() < 0.001:
		box = AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
		points = PackedVector3Array()
	if node.has_meta("holo_points"):
		var exact: Variant = node.get_meta("holo_points")
		if exact is PackedVector3Array and not (exact as PackedVector3Array).is_empty():
			var xf := inv * node.global_transform
			points = PackedVector3Array()
			for p: Vector3 in (exact as PackedVector3Array):
				points.append(xf * p)
	# Drehachse: Mitte der Grundfläche, außer das Modell nennt eine eigene (Meta "holo_axis": Figuren um ihre Füße)
	var center := box.get_center()
	if node.has_meta("holo_axis") and node.get_meta("holo_axis") is Vector2:
		var axis: Vector2 = node.get_meta("holo_axis")
		var at := inv * node.global_transform * Vector3(axis.x, 0.0, axis.y)
		center = Vector3(at.x, center.y, at.z)
	node.position = Vector3(-center.x, -box.position.y, -center.z)
	_height = maxf(box.size.y, 0.05)
	_build_profile(points, Vector3(center.x, box.position.y, center.z))
	var height := _height
	_set_all("height", height)
	_set_all("glitch_shift", 0.12 * maxf(_radius, height * 0.3))
	_edge_mat.set_shader_parameter("lift", EDGE_LIFT * maxf(_radius, height))
	_ring.scale = Vector3.ONE * _ring_r
	_ring.position = Vector3(0.0, 0.01, 0.0)
	_emitter.scale = Vector3.ONE * minf(_radius, _ring_r)
	_emitter.position = Vector3(0.0, 0.005, 0.0)
	var cone_h := height * 0.95
	# Lichtkegel nicht breiter als der Ring trägt (Figur mit Waffe: der Strahl umfängt den Körper, nicht die Waffe)
	var cone_r := minf(_radius, _ring_r * 1.1) * 0.95
	_cone.scale = Vector3(cone_r, cone_h, cone_r)
	_cone.position = Vector3(0.0, cone_h * 0.5, 0.0)
	for part: MeshInstance3D in [_ring, _emitter, _cone]:
		part.visible = not _fallback
	_frame_camera()


## Radialprofil aus Punkten in Drehteller-Koordinaten (vor dem Rücken; base = Mitte der Grundfläche): je Höhenstreifen
## tiefste und höchste Höhe und der größte Abstand zur Drehachse. Leere Streifen zwischen zwei belegten (eine schräge
## Fläche hat nur oben und unten Ecken) bekommen den größeren Halbmesser der Nachbarn – vorsichtig, nie zu schmal.
func _build_profile(points: PackedVector3Array, base: Vector3) -> void:
	_radius = 0.05
	_profile = PackedVector3Array()
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var rad := PackedFloat32Array()
	lo.resize(PROFILE_BINS)
	hi.resize(PROFILE_BINS)
	rad.resize(PROFILE_BINS)
	rad.fill(-1.0)
	for p: Vector3 in points:
		var y := clampf(p.y - base.y, 0.0, _height)
		var r := Vector2(p.x - base.x, p.z - base.z).length()
		var b := clampi(int(y / _height * PROFILE_BINS), 0, PROFILE_BINS - 1)
		if rad[b] < 0.0:
			lo[b] = y
			hi[b] = y
		else:
			lo[b] = minf(lo[b], y)
			hi[b] = maxf(hi[b], y)
		rad[b] = maxf(rad[b], r)
		_radius = maxf(_radius, r)
	if points.is_empty():
		# Keine Geometrie: Drehzylinder um die Ersatzbox wie früher
		_radius = 0.71
		_ring_r = _radius * RING_SCALE
		_profile.append(Vector3(0.0, _height, _radius))
		return
	# Projektorring nach dem Fuß des Modells (siehe RING_BASE_SHARE)
	var base_r := 0.0
	for b in PROFILE_BINS:
		if rad[b] >= 0.0 and lo[b] <= _height * RING_BASE_SHARE:
			base_r = maxf(base_r, rad[b])
	_ring_r = maxf(base_r, _radius * RING_MIN) * RING_SCALE
	for b in PROFILE_BINS:
		if rad[b] >= 0.0:
			_profile.append(Vector3(lo[b], hi[b], rad[b]))
			continue
		var below := -1.0
		var above := -1.0
		for k in range(b - 1, -1, -1):
			if rad[k] >= 0.0:
				below = rad[k]
				break
		for k in range(b + 1, PROFILE_BINS):
			if rad[k] >= 0.0:
				above = rad[k]
				break
		if below >= 0.0 and above >= 0.0:
			var y0 := _height * float(b) / PROFILE_BINS
			_profile.append(Vector3(y0, y0 + _height / PROFILE_BINS, maxf(below, above)))


## Kamera so nah wie möglich, ohne dass das drehende Modell den freien Teil des CAM-Rahmens verlässt (siehe Kopf und
## SAFE_* / STAMP_* / CORNER_*): Halbierungssuche über den Abstand d. Je Abstand verschiebt _fit_at das Ziel senkrecht,
## bis der Spielraum oben und unten gleich ist – breite Objekte stehen so mittig im erlaubten Band, schmale Figuren mit
## dem Kopf zwischen Kennung und REC.
func _frame_camera() -> void:
	var aspect := float(maxi(_px.x, 1)) / float(maxi(_px.y, 1))
	_framed_aspect = aspect
	var tan_v := tan(deg_to_rad(FOV) * 0.5)
	var tan_h := tan_v * aspect
	var pitch := deg_to_rad(PITCH_DEG)
	var sp := sin(pitch)
	var cp := cos(pitch)
	var back := Vector3(0.0, sp, cp)
	var points := _frame_points()
	var reach := Vector2(maxf(_radius, _ring_r * RING_OUTER), _height * 0.5).length()
	var near_d := reach * 0.2      # sicher zu nah
	var far_d := reach * 40.0      # sicher weit genug
	var ty := _height * 0.5
	var far_ty := ty
	for step in FIT_STEPS:
		var d := (near_d + far_d) * 0.5
		var fit := _fit_at(points, d, ty, tan_h, tan_v, sp, cp)
		ty = fit.y
		if fit.x > 0.0:
			far_d = d
			far_ty = ty
		else:
			near_d = d
	var d := far_d
	ty = _fit_at(points, d, far_ty, tan_h, tan_v, sp, cp).y
	_camera.transform = Transform3D(Basis.looking_at(-back, Vector3.UP), Vector3(0.0, ty, 0.0) + back * d)
	_camera.near = maxf((d - reach * 1.5) * 0.5, 0.01)
	_camera.far = d + reach * 4.0 + 1.0


## Punkte, die in jeder Drehung im Bild bleiben müssen: je Profilstreifen ein Kreis unten und oben, dazu der Projektorring
func _frame_points() -> PackedVector3Array:
	var circles: Array[Vector2] = []   # (Höhe, Halbmesser)
	for entry: Vector3 in _profile:
		circles.append(Vector2(entry.x, entry.z))
		if entry.y > entry.x:
			circles.append(Vector2(entry.y, entry.z))
	if not _fallback:
		circles.append(Vector2(0.01, _ring_r * RING_OUTER))
	var points := PackedVector3Array()
	for circle: Vector2 in circles:
		for k in RING_POINTS:
			var a := TAU * float(k) / float(RING_POINTS)
			points.append(Vector3(cos(a) * circle.y, circle.x, sin(a) * circle.y))
	return points


## Passt das Modell bei Abstand d? Liefert (1 = ja / 0 = nein, Zielhöhe). Bildkoordinaten je Punkt (Mitte 0, Rand ±1):
## x hängt fast nur am Abstand, y am Ziel. Je Punkt gilt oben y <= Grenze(x), unten y >= Grenze(x); daraus folgt, wie
## weit das Bild mindestens (need) und höchstens (room) nach unten rücken darf. Die Mitte davon wird in eine neue
## Zielhöhe umgerechnet (linear, darum zwei Durchgänge).
static func _fit_at(points: PackedVector3Array, d: float, ty: float, tan_h: float, tan_v: float, sp: float,
		cp: float) -> Vector2:
	var ok := false
	for pass_index in 2:
		var need := -INF
		var room := INF
		for p: Vector3 in points:
			var dy := p.y - ty
			var z := d - dy * sp - p.z * cp
			if z <= d * 0.05:
				return Vector2(0.0, ty)   # Punkt an oder hinter der Kamera: viel zu nah
			var x := absf(p.x) / (z * tan_h)
			if x > SAFE_X:
				return Vector2(0.0, ty)   # seitlich zu breit – daran ändert keine Zielhöhe etwas
			var y := (dy * cp - p.z * sp) / (z * tan_v)
			need = maxf(need, y - _top_limit(x))
			room = minf(room, y - (SAFE_BOTTOM if x <= CORNER_X else CORNER_Y))
		ok = need <= room
		ty += (need + room) * 0.5 * d * tan_v / cp   # Ziel höher = Bild rückt nach unten
	return Vector2(1.0 if ok else 0.0, ty)


## Obere Grenze bei Abstand x zur Bildmitte: frei zwischen Kennung und REC, unter deren Schrift, unter den Eckwinkeln
static func _top_limit(x: float) -> float:
	if x <= STAMP_X:
		return SAFE_TOP
	return STAMP_TEXT_Y if x <= CORNER_X else STAMP_Y


# ------------------------------------------------------------------ Beschriftung

func _update_caption(delta: float) -> void:
	if _model != null and not _fallback:
		if _caption_wait > -1.0:
			_caption_wait = -1.0
			_caption.queue_redraw()   # Schrift weg
		return
	_caption_wait -= delta
	if _caption_wait <= 0.0:
		_caption_wait = 1.0 / CAPTION_HZ
		_caption.queue_redraw()


## SCANNING (Modell kommt im nächsten Bild) mit wandernder Abtastlinie; NO SCAN DATA unter dem Drahtwürfel
func _paint_caption(c: Control) -> void:
	if _model != null and not _fallback:
		return
	var font := HoloStyle.font("tracked")
	var s := c.size
	var color: Color = _tint[2]
	var text := "NO SCAN DATA" if _fallback else "SCANNING" + ".".repeat(int(_clock * 3.0) % 4)
	var font_size := 9
	var w := font.get_string_size("NO SCAN DATA" if _fallback else "SCANNING...", HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size).x
	var pos := Vector2((s.x - w) * 0.5, s.y - 12.0)
	if not _fallback:
		var y := fmod(_clock * 0.6, 1.0) * s.y
		c.draw_line(Vector2(6.0, y), Vector2(s.x - 6.0, y), Color(color, 0.35), 1.0)
		pos.y = s.y * 0.5 + 4.0
	elif int(_clock * 1.2) % 2 == 1:
		return   # langsam blinkend
	c.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.0, 0.0, 0.0, 0.85))
	c.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
