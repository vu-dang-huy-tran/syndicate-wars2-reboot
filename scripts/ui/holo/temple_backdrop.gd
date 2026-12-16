extends "res://scripts/ui/holo/office_backdrop.gd"
## temple_backdrop.gd – DER PROJEKTORTEMPEL DER KIRCHE HINTER DEM HOLO-MENÜ (Auftrag 2026-10-05: „Kirche = der
## 3D-Tempel, mit derselben Maschine wie das Büro“). Gegenstück zu office_backdrop.gd und dessen Unterklasse: SubViewport
## in Fensterpixeln, Drift + Maus-Parallaxe, Zurücknehmen hinter Seiten, Laden (Import oder GLTFDocument), Freigabe beim
## Verlassen – alles geerbt. Ersetzt werden nur Welt, Szene und Projektor.
##
## SZENE: res://assets/menu/temple/temple_church.glb (Blender, build_temple.py): Höhle mit Biolumineszenz, polierter
## Marmorboden, zwei Kristallspitzen, auf einem Sockel die schwebende Kristallpyramide – mit der Spitze nach UNTEN, ihr
## Ursprung liegt genau dort. "Projector | lens" (Kind der Pyramide, an der unteren Spitze) ist der Projektor des Menüs:
## projector_screen_point() projiziert ihn jedes Bild neu. Leere Hinweisknoten statt Kamera und Lichtern: "Menu camera
## hint" (Lage, extras.fov_deg senkrecht) und sechs "Light hint | …" (extras: light_color/energy/range) – daraus baut
## der Tempel seine Lichter. Fehlt ein Hinweis, gelten die Maße aus build_temple.py (TEMPLE_*).
##
## LEBEN: Die Pyramide schwebt auf und ab (BOB_*) und dreht sich langsam (SPIN_DEG) – die Linse ist ihr Kind, die
## Strahlen der Holo-Rahmen folgen. Die Kristallspitzen schimmern (Emission pulsiert, je Spitze versetzt), die Pyramide
## atmet im Takt ihres Schwebens. Eigene Materialkopien für alles, was sich ändert (die importierte Szene ist geteilt).
##
## LOOK: Volumennebel in Violett-Blau, in dem die Lichter Schächte zeichnen; die beiden Nebelkarten der .glb (Alpha-
## Ebenen mit Kante) weichen BODENNEBEL aus zwei FogVolumes (MIST_*; MIST_AS_FOG = false holt die Karten zurück).
## Spiegelnder Boden: Marmor-Kopie mit Klarlack + Bildschirmspiegelung (SSR), Lücken spiegeln den violetten
## Verlaufshimmel. Ein Lichtschacht steigt aus der Krone der Pyramide, ein Lichtpunkt sitzt an der Linse, Funken
## treiben um den Kristall (größer und schneller als der Büro-Staub – der Raum ist viermal so tief).
##
## MISSIONSSTART (launch_sequence.gd): Die Lagekarte steigt ÜBER DER KRONE der Pyramide auf (holo_base), in
## Tempelmaßen (holo_scale), in Kirchengold (holo_tint); die Kamera hebt sich vor dem Sturz über die Platte
## (holo_approach – aus Augenhöhe sähe man die Karte von unten). set_flare lässt Linse, Kristall, Sockelfuge und
## Kronenschacht aufflammen.
##
## ZWEITER DURCHGANG (2026-10-05, Aufnahmen temple_shots, Vergleich mit Z-PROJ):
##   RAUSCHEN: Das feine violett-weiße Pixelrauschen auf den Rückwänden war nicht der Nebel, sondern die Felswand-Textur
##     selbst – Einzeltexel-Sprenkel (build_temple.py tex_wall), die auch selbst leuchten, bei ≈ 1 Texel je Bildpunkt.
##     Die Wand bekommt eine weiche Kopie (ROCK_*: auf 128 Spalten gemittelt) – Marmorierung statt Sprenkeln.
##   VIOLETT: Der Raum las sich fast nur blau (Boden gemessen R/B 0,16, Original 0,63 – die Marmortextur stimmt, das
##     Licht nicht). Eine Farbkorrektur (GRADE_*, 3D-LUT der Umgebung) kippt Blautöne nach Violett und nimmt etwas
##     Sättigung, die Wachstumslichter rücken selbst Richtung Violett (HINT_COLOR). Türkis und Gold bleiben.
##   RAND: Das schwarze Band unten war die dunkle Bodenlippe in der Kerbe vor der Kamera (Boden endet mittig bei z 8,6
##     – gemessen 74 px über dem Bildrand). Eine Bodenverlängerung (FLOOR_EXT_*) mit derselben Texturabbildung
##     schließt die Kerbe, die Lippe geht aus.
##   KARTE: Die Krone der Pyramide stand beim Missionsstart vor der Vorderkante der goldenen Karte (Kronenspitze bis
##     140 px ÜBER der Plattenkante). holo_base hebt den Fuß der Lichtsäule HOLO_CLEARANCE über die Krone, die Kamera
##     kommt flacher (HOLO_APPROACH): die Kante steht jetzt bis zum Sturz frei (+62 … +16 px, Probe bd_polish/probe5);
##     der Kronenschacht im Nebel überbrückt die Lücke.
##   PUNKTE: Die zwei harten blauen Lichtpunkte auf dem Boden waren Glanzpunkte der Kristallspitzen-Lichter im
##     Spiegelmarmor (eine Lampe ohne Körper). Die Hinweislichter tragen jetzt kaum oder keinen Glanz (HINT_SPECULAR) –
##     gespiegelt wird, was wirklich leuchtet (SSR).
##   EINSCHALTEN (office_backdrop.set_power): Spitzen und Felsen erwachen aus dem Dunkel, die Pyramide glimmt erst, wenn
##     die Linse zündet; weicher als das Leuchtstoff-Zucken des Büros (power_flicker).
##
## ÖFFENTLICH (zusätzlich zu office_backdrop.gd)
##   var temple: Node3D                           die geladene Szene (= office)
##   const TEMPLE_PATH

const PlayerFaction = preload("res://scripts/data/player_faction.gd")

const TEMPLE_PATH := "res://assets/menu/temple/temple_church.glb"
## Knotennamen der .glb
const NODE_PYRAMID := "Projector | pyramid"
const NODE_LENS := "Projector | lens"
const NODE_RIM := "Projector | pedestal rim light"
const NODE_CAMERA := "Menu camera hint"
const NODE_FLOOR := "Temple | floor"
const NODE_LIP := "Temple | floor front lip"
const NODE_ROCK := "Temple | cavern wall"
const PREFIX_LIGHT := "Light hint | "
const PREFIX_SPIRE := "Temple | spire"
const MIST_NODES := ["Temple | mist back", "Temple | mist corridor"]
## Ersatzwerte, falls Hinweise fehlen (build_temple.py: Kamera (0 | 1,5 | 12,8) blickt −Z, 45° senkrecht; Pyramide
## Spitze y 0,54, Krone 2,37 darüber)
const TEMPLE_CAMERA_POS := Vector3(0.0, 1.5, 12.8)
const TEMPLE_CAMERA_FOV := 45.0
const TEMPLE_LENS := Vector3(0.0, 0.54, 0.0)
const PYRAMID_CROWN := 2.37
## Drift und Parallaxe: Wege × 5 (Kamera 12,8 m vom Sockel statt 2,9 m vom Projektor) – Winkel bleiben wie im Büro
const TEMPLE_MOTION := 5.0
## Pyramide: Schweben (m, s) und Drehung (° je s – eine Runde in 80 s). Abstand Spitze–Sockel 0,12 m: das Schweben
## lässt ≥ 7 cm Luft
const BOB_HEIGHT := 0.05
const BOB_PERIOD := 5.3
const SPIN_DEG := 4.5
## Schimmer: Kristallspitzen pulsieren langsam ±SPIRE_PULSE, darüber ein schnelles Glitzern ±SPIRE_SPARKLE;
## die Pyramide atmet ±PYRAMID_PULSE im Takt des Schwebens (oben am hellsten)
const SPIRE_PULSE := 0.16
const SPIRE_PERIOD := 6.1
const SPIRE_SPARKLE := 0.06
const PYRAMID_PULSE := 0.06
## Projektor: Lichtpunkt an der Linse, Schacht aus der Krone; set_flare legt FLARE_* oben drauf
const COL_LENS := Color(0.62, 1.0, 0.95)
const COL_SHAFT := Color(0.50, 0.80, 1.0)
const LENS_RADIUS := 0.045
const LENS_GLOW := 3.0
const LENS_LIGHT := 0.6
const SHAFT_ENERGY := 1.2
const SHAFT_FOG := 2.5
const SHAFT_ANGLE := 16.0
const SHAFT_RANGE := 7.0
const FLARE_LENS_GLOW := 9.0
const FLARE_CRYSTAL := 2.2
const FLARE_RIM := 6.0
const FLARE_SHAFT := 4.0
const FLARE_SHAFT_FOG := 6.0
## Missionsstart: Platte, Säule, Licht und Sturz × HOLO_SCALE (Platte 1,6 m Radius ≈ doppelte Kronenbreite); Kamera
## vor dem Sturz so weit über/vor der Plattenmitte (≈ 22° Blick nach unten – wie im Büro, nur größer)
const HOLO_SCALE := 4.0
const HOLO_APPROACH := Vector3(0.0, 2.0, 6.4)
## Fuß der Lichtsäule so weit über der Krone (m) – siehe KARTE (vorher 0: Platte 0,96 m über der Krone)
const HOLO_CLEARANCE := 0.8
## Lichter aus den Hinweisen: Verstärkung (Rest 1) und Anteil im Nebel. Der violette Hauptstrahler hängt 10 m über dem
## Boden (1/d-Abfall) – darum ×3,5, als Spot auf den Boden vor dem Sockel, das einzige Licht mit Schatten.
const HINT_GAIN := {"floor key violet": 3.5}
const HINT_FOG := {"floor key violet": 0.25, "pyramid glow": 0.8, "growth L": 0.35, "growth R": 0.35,
	"spire L": 0.3, "spire R": 0.3}
## Glanzanteil (Rest 0): Punktlichter ohne Körper machten im Spiegelboden harte Punkte (siehe PUNKTE)
const HINT_SPECULAR := {"floor key violet": 0.35, "pyramid glow": 0.3}
## Farbe statt der aus der .glb (siehe VIOLETT): Wachstum vorher (0,2 | 0,35 | 1) – mehr Grün als Rot = Cyanblau
const HINT_COLOR := {"growth L": Color(0.34, 0.28, 1.0), "growth R": Color(0.34, 0.28, 1.0)}
## Farbkorrektur (siehe VIOLETT): Farbton-Band in ° (ab, voll, voll bis, aus) – Blau 185 … 290, Türkis (≈ 175) und
## Magenta (300) bleiben –, Verschiebung darin und Sättigung; LUT mit GRADE_SIZE³ Stützstellen. Ziel Z-PROJ: Wachstum
## ≈ 247°, Wände ≈ 256°, Boden ≈ 262° (vorher 228 / 236 / 244°); +16° hier, den Rest bringen die Wachstumslichter.
## Vorschau auf einer alten Aufnahme (offline gerechnet, +20°): scratchpad bd2/grade_preview.jpg
const GRADE_BAND := Vector4(185.0, 215.0, 255.0, 290.0)
const GRADE_HUE := 16.0
const GRADE_SAT := 0.8
const GRADE_SIZE := 25
## Felswand ohne Sprenkelrauschen (siehe RAUSCHEN): so viele Spalten hat die weiche Kopie, so stark leuchtet sie noch
const ROCK_COLUMNS := 128
const ROCK_EMISSION := 0.7
## Bodenverlängerung (siehe RAND), in Bodenkoordinaten: x-Bereich, z-Bereich (beginnt unter dem Boden, endet hinter
## der Kamera), so tief unter dem Marmor (der Boden deckt sie, wo er selbst liegt)
const FLOOR_EXT_X := Vector2(-7.5, 7.5)
const FLOOR_EXT_Z := Vector2(7.4, 14.5)
const FLOOR_EXT_DROP := 0.004
## Einschalten: so dunkel glimmen Spitzen und Pyramide, bevor sie erwachen bzw. die Linse zündet
const SPIRE_DARK := 0.1
const CRYSTAL_DARK := 0.15
const POWER_FLICKER_TEMPLE := 0.2
const KEY_HINT := "floor key violet"
const PYRAMID_HINT := "pyramid glow"
const KEY_ANGLE := 40.0
const KEY_TARGET := Vector3(0.0, 0.0, 1.0)
## Umgebung
const AMBIENT_ENERGY := 0.25
const FOG_DENSITY := 0.012
const FOG_LENGTH := 34.0          # Kamera bei z 12,8 – der Gang endet bei z −16
const COL_FOG := Color(0.50, 0.42, 1.0)
const FOG_EMISSION := Color(0.010, 0.007, 0.03)
const GLOW_TEMPLE := 0.8
const GLOW_TEMPLE_FOCUSED := 0.6
## Bodennebel statt der Nebelkarten: Dichte, Farbe, Eigenleuchten (sonst bliebe er ohne Licht schwarz)
const MIST_AS_FOG := true
const MIST_DENSITY := 0.12
const COL_MIST := Color(0.55, 0.45, 1.0)
const MIST_EMISSION := Color(0.06, 0.035, 0.16)
## Spiegelboden: höchstens so rau
const FLOOR_ROUGHNESS := 0.06
## Funken um den Kristall: Anzahl, Korn (m – bei 10,6 m Bildhöhe ≈ 3 px), Weg-Faktor
const MOTES := 140
const MOTE_SIZE := 0.028
const MOTE_REACH := 5.0

var temple: Node3D
var _pyramid: Node3D
var _pyramid_rest := TEMPLE_LENS
var _crown := PYRAMID_CROWN
var _lens: Node3D
var _spire_mats: Array[StandardMaterial3D] = []
var _spire_base := PackedFloat32Array()
var _crystal_mat: StandardMaterial3D
var _crystal_base := 1.45
var _rim_mat: StandardMaterial3D
var _rim_base := 4.0
var _glow := 1.0                  # Einschalten: Leuchten der Spitzen 0..1


func _init() -> void:
	name = "TempleBackdrop"
	rest_position = TEMPLE_CAMERA_POS
	rest_pitch_deg = 0.0
	rest_fov = TEMPLE_CAMERA_FOV
	motion_scale = TEMPLE_MOTION
	glow_free = GLOW_TEMPLE
	glow_focused = GLOW_TEMPLE_FOCUSED
	power_flicker = POWER_FLICKER_TEMPLE


func scene_path() -> String:
	return TEMPLE_PATH


## Linse = untere Spitze der Pyramide; folgt Schweben und Drehung
func lens_point() -> Vector3:
	if _lens != null and is_instance_valid(_lens) and _lens.is_inside_tree():
		return _lens.global_position
	if _pyramid != null and is_instance_valid(_pyramid):
		return _pyramid.position
	return TEMPLE_LENS


## Die Lagekarte steigt über der Krone auf (über der unteren Spitze stünde sie mitten im Kristall), mit Abstand – sonst
## verdeckt die Krone ihre Vorderkante (siehe KARTE). Folgt dem Schweben, nicht der Drehung.
func holo_base() -> Vector3:
	if _pyramid != null and is_instance_valid(_pyramid) and _pyramid.is_inside_tree():
		return _pyramid.global_transform * Vector3(0.0, _crown, 0.0) + Vector3(0.0, HOLO_CLEARANCE, 0.0)
	return lens_point() + Vector3(0.0, _crown + HOLO_CLEARANCE, 0.0)


func holo_scale() -> float:
	return HOLO_SCALE


## Aus Augenhöhe (1,5 m) läge die Platte (≈ 4 m) über der Kamera – vor dem Sturz hebt sich die Kamera darüber
func holo_approach(center: Vector3, _from: Vector3, _closer: float) -> Vector3:
	return center + HOLO_APPROACH


## Der Tempel zeigt das Hologramm immer in Kirchengold
func holo_tint(_fallback: Color) -> Color:
	return PlayerFaction.color(PlayerFaction.CHURCH)


## Aufflammen (set_flare beim Missionsstart, Zündfunke beim Einschalten): Lichtpunkt, Kristall, Sockelfuge,
## Kronenschacht. Vor dem Zünden der Linse ist das alles aus (_lens_on).
func _apply_projector() -> void:
	var flare := _flare + _spark
	if _lens_mat != null:
		_lens_mat.set_shader_parameter("energy", (LENS_GLOW + FLARE_LENS_GLOW * flare) * _lens_on)
	if _beam != null:
		_beam.light_energy = (SHAFT_ENERGY + FLARE_SHAFT * flare) * _lens_on
		_beam.light_volumetric_fog_energy = (SHAFT_FOG + FLARE_SHAFT_FOG * flare) * _lens_on
	if _rim_mat != null:
		_rim_mat.emission_energy_multiplier = (_rim_base + FLARE_RIM * flare) * _lens_on
	_animate_crystal()


## Einschalten: die Spitzen erwachen mit dem Bild, Pyramide und Sockelfuge mit der Linse (_apply_projector)
func _power_changed() -> void:
	_glow = lerpf(SPIRE_DARK, 1.0, smoothstep(0.0, 0.6, _power)) if _power < 1.0 else 1.0
	_animate()


func _process(delta: float) -> void:
	super(delta)
	_animate()


## Schweben, Drehen, Schimmern – je Bild ein paar Zuweisungen
func _animate() -> void:
	var t := _time
	if _pyramid != null:
		_pyramid.position = _pyramid_rest + Vector3(0.0, sin(t * TAU / BOB_PERIOD) * BOB_HEIGHT, 0.0)
		_pyramid.rotation.y = fposmod(deg_to_rad(SPIN_DEG) * t, TAU)
	for i in _spire_mats.size():
		var phase := float(i) * 2.4
		var k := 1.0 + SPIRE_PULSE * sin(t * TAU / SPIRE_PERIOD + phase) \
			+ SPIRE_SPARKLE * sin(t * 5.3 + phase * 1.7) * sin(t * 2.1 + phase)
		_spire_mats[i].emission_energy_multiplier = _spire_base[i] * k * _glow
	_animate_crystal()


func _animate_crystal() -> void:
	if _crystal_mat == null:
		return
	var breath := 1.0 + PYRAMID_PULSE * sin(_time * TAU / BOB_PERIOD)
	_crystal_mat.emission_energy_multiplier = _crystal_base * breath * lerpf(CRYSTAL_DARK, 1.0, _lens_on) \
		+ FLARE_CRYSTAL * (_flare + _spark)


# ==============================================================================
#  WELT: Umgebung, Kamera, Bodennebel (Lichter erst mit der Szene – sie kommen aus deren Hinweisen)
# ==============================================================================

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	# Grundlicht und Spiegelungen aus einem Verlaufshimmel: oben Violett, unten Nachtblau. Der Spiegelboden zeigt ihn,
	# wo die Bildschirmspiegelung nichts findet – violetter Schimmer statt schwarzer Löcher (wie das Vorschaubild).
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.18, 0.62)
	sky_mat.sky_horizon_color = Color(0.14, 0.10, 0.36)
	sky_mat.ground_horizon_color = Color(0.06, 0.08, 0.26)
	sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.12)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	# Glühen: Kristalle, Biolumineszenz, Sockelfuge, Linse
	env.glow_enabled = true
	env.glow_intensity = glow_free
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.0
	# Spiegelboden: Pyramide, Spitzen und Biolumineszenz stehen im Marmor
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.5
	# Volumennebel, dünn und violett-blau, mit einem Hauch Eigenleuchten: die Höhle hat Luft, Lichter zeichnen Schächte
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = FOG_DENSITY
	env.volumetric_fog_albedo = COL_FOG
	env.volumetric_fog_emission = FOG_EMISSION
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_length = FOG_LENGTH
	env.volumetric_fog_ambient_inject = 0.06
	env.volumetric_fog_sky_affect = 0.0
	# Blau → Violett (siehe VIOLETT): Farbkorrektur nach dem Tonemapping, nur im Tempel
	env.adjustment_enabled = true
	env.adjustment_color_correction = _violet_grade()

	camera = Camera3D.new()
	camera.name = "TempleCamera"
	camera.fov = rest_fov
	camera.near = 0.1
	camera.far = 70.0
	camera.environment = env
	_env = env
	camera.current = true
	viewport.add_child(camera)
	_place_camera()
	if MIST_AS_FOG:
		# Hinter dem Sockel quer durch die Halle (dort stand "mist back") und den Gang hinunter ("mist corridor")
		viewport.add_child(_mist("MistHall", Vector3(0.0, 0.6, -5.0), Vector3(19.0, 2.2, 4.0)))
		viewport.add_child(_mist("MistCorridor", Vector3(0.0, 0.3, -11.0), Vector3(6.4, 2.2, 8.0)))


## Bodennebel: unten dicht, nach oben auslaufend (height_falloff), weiche Ränder, leuchtet schwach violett von selbst
static func _mist(node_name: String, center: Vector3, box: Vector3) -> FogVolume:
	var fog := FogVolume.new()
	fog.name = node_name
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fog.size = box
	fog.position = center
	var mat := FogMaterial.new()
	mat.density = MIST_DENSITY
	mat.albedo = COL_MIST
	mat.emission = MIST_EMISSION
	mat.height_falloff = 1.2
	mat.edge_fade = 0.35
	fog.material = mat
	return fog


# ==============================================================================
#  SZENE: Hinweise lesen, Lichter bauen, Materialien anziehen, Projektor
# ==============================================================================

func _on_scene_loaded() -> void:
	temple = office
	temple.name = "Temple"
	_pyramid = temple.find_child(NODE_PYRAMID, true, false) as Node3D
	if _pyramid != null:
		_pyramid_rest = _pyramid.position
		_lens = _pyramid.find_child(NODE_LENS, true, false) as Node3D
		if _pyramid is MeshInstance3D and (_pyramid as MeshInstance3D).mesh != null:
			_crown = (_pyramid as MeshInstance3D).get_aabb().end.y
	_read_camera_hint()
	_build_hint_lights()
	_dress_temple()
	_build_lens()
	viewport.add_child(_dust("Motes", Vector3(0.0, 1.8, 0.4), Vector3(2.4, 1.6, 2.4), Color(0.62, 0.85, 1.0, 0.5),
		MOTES, _dust_dot(), MOTE_SIZE, MOTE_REACH))
	_animate()


## Kamera aus dem Hinweisknoten: Lage, Neigung, senkrechter Bildwinkel (Camera3D hält die Höhe – KEEP_HEIGHT)
func _read_camera_hint() -> void:
	var hint := temple.find_child(NODE_CAMERA, true, false) as Node3D
	if hint != null:
		var xf := _xform_in(hint, temple)
		rest_position = xf.origin
		rest_pitch_deg = rad_to_deg(xf.basis.get_euler().x)
		rest_fov = float(_extras(hint).get("fov_deg", TEMPLE_CAMERA_FOV))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_place_camera()


## Je "Light hint | …" ein Licht: Hauptlicht als Spot mit Schatten auf den Boden, der Kristallschein als Kind der
## Pyramide (schwebt mit), der Rest Punktlichter an Ort und Stelle
func _build_hint_lights() -> void:
	for node: Node in temple.find_children(PREFIX_LIGHT + "*", "Node3D", true, false):
		var hint := node as Node3D
		var key := String(hint.name).trim_prefix(PREFIX_LIGHT)
		var extras := _extras(hint)
		var color := _to_color(extras.get("light_color"), Color(0.6, 0.5, 1.0))
		if HINT_COLOR.has(key):
			color = HINT_COLOR[key]
		var energy := float(extras.get("light_energy", 1.0)) * float(HINT_GAIN.get(key, 1.0))
		var reach := float(extras.get("light_range", 5.0))
		var at := _xform_in(hint, temple).origin
		var light: Light3D
		if key == KEY_HINT:
			var spot := SpotLight3D.new()
			spot.transform = Transform3D(Basis.looking_at(KEY_TARGET - at, Vector3.UP), at)
			spot.spot_range = reach
			spot.spot_angle = KEY_ANGLE
			spot.spot_angle_attenuation = 1.0
			spot.light_size = 0.4
			spot.shadow_enabled = true
			spot.shadow_blur = 2.0
			light = spot
			viewport.add_child(spot)
		else:
			var omni := _omni("Hint", at, color, energy, reach)
			light = omni
			if key == PYRAMID_HINT and _pyramid != null:
				_pyramid.add_child(omni)
				omni.position = _pyramid.transform.affine_inverse() * at
			else:
				viewport.add_child(omni)
		light.name = "Light " + key
		light.light_color = color
		light.light_energy = energy
		light.light_specular = float(HINT_SPECULAR.get(key, 0.0))
		light.light_volumetric_fog_energy = float(HINT_FOG.get(key, 0.3))


## Eigene Kopien: jede Kristallspitze (schimmern versetzt), Pyramide (atmet, flammt auf), Sockelfuge (flammt auf),
## Marmorboden (glatter, Klarlack – spiegelt), Felswand (weich statt Sprenkel). Nebelkarten aus, wenn Bodennebel sie
## ersetzt; die Kerbe vor der Kamera schließt eine Bodenverlängerung, dann geht die Lippe aus (siehe RAND).
func _dress_temple() -> void:
	var floors := {}   # Originalmaterial -> Kopie
	var rocks := {}
	var floor_mi: MeshInstance3D = null
	for node: Node in temple.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var node_name := String(mi.name)
		if MIST_AS_FOG and MIST_NODES.has(node_name):
			mi.visible = false
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if not (mat is StandardMaterial3D):
				continue
			var source := mat as StandardMaterial3D
			if node_name.begins_with(PREFIX_SPIRE):
				var spire := source.duplicate() as StandardMaterial3D
				_spire_mats.append(spire)
				_spire_base.append(spire.emission_energy_multiplier)
				mi.set_surface_override_material(s, spire)
			elif node_name == NODE_PYRAMID:
				_crystal_mat = source.duplicate() as StandardMaterial3D
				_crystal_base = _crystal_mat.emission_energy_multiplier
				mi.set_surface_override_material(s, _crystal_mat)
			elif node_name == NODE_RIM:
				_rim_mat = source.duplicate() as StandardMaterial3D
				_rim_base = _rim_mat.emission_energy_multiplier
				mi.set_surface_override_material(s, _rim_mat)
			elif node_name == NODE_FLOOR:
				if not floors.has(mat):
					var marble := source.duplicate() as StandardMaterial3D
					marble.roughness = minf(marble.roughness, FLOOR_ROUGHNESS)
					marble.metallic_specular = 0.7
					marble.clearcoat_enabled = true
					marble.clearcoat = maxf(marble.clearcoat, 0.6)
					marble.clearcoat_roughness = 0.05
					floors[mat] = marble
				mi.set_surface_override_material(s, floors[mat])
				floor_mi = mi
			elif node_name.begins_with(NODE_ROCK):
				if not rocks.has(mat):
					rocks[mat] = _calm_rock(source)
				mi.set_surface_override_material(s, rocks[mat])
	if floor_mi != null and floor_mi.get_surface_override_material(0) != null \
			and _extend_floor(floor_mi, floor_mi.get_surface_override_material(0)):
		var lip := temple.find_child(NODE_LIP, true, false) as Node3D
		if lip != null:
			lip.visible = false


## Felswand ohne Sprenkelrauschen (siehe RAUSCHEN): Farbe und Leuchten aus einer gemittelten Kopie der Textur (jede
## Halbierung mittelt 2 x 2 – die Sprenkel werden zu Marmorierung), etwas schwächer leuchtend. Ohne lesbares Bild
## (headless) bleibt die Wand, wie sie ist.
static func _calm_rock(source: StandardMaterial3D) -> StandardMaterial3D:
	var rock := source.duplicate() as StandardMaterial3D
	var soft := _soft_texture(source.albedo_texture)
	if soft != null:
		rock.albedo_texture = soft
		if source.emission_texture == source.albedo_texture:
			rock.emission_texture = soft
		elif source.emission_texture != null:
			var soft_glow := _soft_texture(source.emission_texture)
			if soft_glow != null:
				rock.emission_texture = soft_glow
	rock.emission_energy_multiplier = source.emission_energy_multiplier * ROCK_EMISSION
	return rock


static func _soft_texture(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	image = image.duplicate() as Image   # nie das Bild der Textur selbst verändern
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var w := image.get_width()
	var h := image.get_height()
	while w > ROCK_COLUMNS and h > 2:
		w = int(w / 2.0)
		h = int(h / 2.0)
		image.resize(w, h, Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Bodenverlängerung (siehe RAND): eine Platte knapp unter dem Marmor, als Kind des Bodens (gleiche Koordinaten), mit
## derselben Abbildung der Textur. Blender bildet planar von oben ab (gemessen u = 0,5 + x/9, v = 0,7 + z/9) – hier
## per Ausgleichsgerade aus den Bodenpunkten bestimmt; passt sie nicht genau (andere .glb), keine Verlängerung.
func _extend_floor(floor_mi: MeshInstance3D, material: Material) -> bool:
	if floor_mi.mesh == null or floor_mi.mesh.get_surface_count() < 1:
		return false
	var arrays := floor_mi.mesh.surface_get_arrays(0)
	if arrays.size() <= Mesh.ARRAY_TEX_UV or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array) \
			or not (arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array):
		return false
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if verts.size() < 3 or uvs.size() != verts.size():
		return false
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	var us := PackedFloat32Array()
	var vs := PackedFloat32Array()
	for i in verts.size():
		xs.append(verts[i].x)
		zs.append(verts[i].z)
		us.append(uvs[i].x)
		vs.append(uvs[i].y)
	var fit_u := _fit_line(xs, us)
	var fit_v := _fit_line(zs, vs)
	if fit_u.z > 0.003 or fit_v.z > 0.003:
		return false
	var top := 0.0
	for p: Vector3 in verts:
		top = maxf(top, p.y)
	var y := top - FLOOR_EXT_DROP
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners: Array[Vector3] = [Vector3(FLOOR_EXT_X.x, y, FLOOR_EXT_Z.x), Vector3(FLOOR_EXT_X.y, y, FLOOR_EXT_Z.x),
		Vector3(FLOOR_EXT_X.y, y, FLOOR_EXT_Z.y), Vector3(FLOOR_EXT_X.x, y, FLOOR_EXT_Z.y)]
	for k: int in [0, 1, 2, 0, 2, 3]:   # von oben gesehen im Uhrzeigersinn = Vorderseite (Godot)
		var c := corners[k]
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(fit_u.x * c.x + fit_u.y, fit_v.x * c.z + fit_v.y))
		st.add_vertex(c)
	st.generate_tangents()
	var ext := MeshInstance3D.new()
	ext.name = "FloorExtension"
	ext.mesh = st.commit()
	ext.material_override = material
	ext.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mi.add_child(ext)
	return true


## Ausgleichsgerade b = m·a + c; Rückgabe (m, c, größte Abweichung)
static func _fit_line(a: PackedFloat32Array, b: PackedFloat32Array) -> Vector3:
	var n := float(a.size())
	var sa := 0.0
	var sb := 0.0
	var saa := 0.0
	var sab := 0.0
	for i in a.size():
		sa += a[i]
		sb += b[i]
		saa += a[i] * a[i]
		sab += a[i] * b[i]
	var den := n * saa - sa * sa
	if absf(den) < 0.000001:
		return Vector3(0.0, 0.0, INF)
	var m := (n * sab - sa * sb) / den
	var c := (sb - m * sa) / n
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, absf(m * a[i] + c - b[i]))
	return Vector3(m, c, worst)


## Farbkorrektur als 3D-LUT (siehe VIOLETT): x = Rot, y = Grün, Schicht = Blau, Stützstellen bei i/(n−1). Im Blauband
## rückt der Farbton um bis zu GRADE_HUE nach Violett und verliert etwas Sättigung; Helligkeit bleibt, Grau und
## Schwarz bleiben (Farbton 0 liegt außerhalb des Bands). Die Ränder des Bands sind flach genug, dass sich keine zwei
## Farbtöne überholen (Steigung ≥ 1 − GRADE_HUE · 1,5 / 35 > 0).
static func _violet_grade() -> ImageTexture3D:
	var n := GRADE_SIZE
	var layers: Array[Image] = []
	for b in n:
		var layer := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		for g in n:
			for r in n:
				var c := Color(float(r) / (n - 1), float(g) / (n - 1), float(b) / (n - 1))
				var hue := c.h * 360.0
				var w := smoothstep(GRADE_BAND.x, GRADE_BAND.y, hue) * (1.0 - smoothstep(GRADE_BAND.z, GRADE_BAND.w, hue))
				if w > 0.0:
					c = Color.from_hsv(fposmod(hue + GRADE_HUE * w, 360.0) / 360.0, c.s * lerpf(1.0, GRADE_SAT, w), c.v)
				layer.set_pixel(r, g, c)
		layers.append(layer)
	var lut := ImageTexture3D.new()
	if lut.create(Image.FORMAT_RGBA8, n, n, n, false, layers) != OK:
		return null
	return lut


## Lichtpunkt an der Linse (Kind der Linse: schwebt und dreht mit) mit kleinem Licht auf das Sockelbett, dazu der
## Schacht aus der Krone nach oben – im Nebel eine weiche Lichtsäule, die beim Missionsstart aufflammt
func _build_lens() -> void:
	var holder: Node3D = _lens if _lens != null else _pyramid
	var shader := load(SHADER_BEAM) as Shader
	if shader != null:
		var dot := MeshInstance3D.new()
		dot.name = "ProjectorLens"
		var ball := SphereMesh.new()
		ball.radius = LENS_RADIUS
		ball.height = LENS_RADIUS * 2.0
		ball.radial_segments = 16
		ball.rings = 8
		dot.mesh = ball
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lens_mat = ShaderMaterial.new()
		_lens_mat.shader = shader
		_lens_mat.set_shader_parameter("color", COL_LENS)
		_lens_mat.set_shader_parameter("energy", LENS_GLOW)
		_lens_mat.set_shader_parameter("alpha", 0.9)
		_lens_mat.set_shader_parameter("solid", 1.0)
		_lens_mat.set_shader_parameter("flicker", 0.08)
		dot.material_override = _lens_mat
		_attach(dot, holder, TEMPLE_LENS)
	var bed := _omni("LensLight", Vector3.ZERO, COL_LENS, LENS_LIGHT, 1.0)
	bed.light_specular = 0.2
	_attach(bed, holder, TEMPLE_LENS)
	_beam = SpotLight3D.new()
	_beam.name = "CrownShaft"
	_beam.light_color = COL_SHAFT
	_beam.light_energy = SHAFT_ENERGY
	_beam.spot_range = SHAFT_RANGE
	_beam.spot_angle = SHAFT_ANGLE
	_beam.light_volumetric_fog_energy = SHAFT_FOG
	_beam.shadow_enabled = false
	if _pyramid != null:
		_pyramid.add_child(_beam)
		_beam.position = Vector3(0.0, _crown, 0.0)
	else:
		viewport.add_child(_beam)
		_beam.position = TEMPLE_LENS + Vector3(0.0, _crown, 0.0)
	_beam.rotation_degrees = Vector3(90.0, 0.0, 0.0)   # −Z nach oben


## An den Halter hängen (lokal im Ursprung), ohne Halter frei an die Stelle in der Welt
func _attach(node: Node3D, holder: Node3D, fallback: Vector3) -> void:
	if holder != null:
		holder.add_child(node)
		node.position = Vector3.ZERO
	else:
		viewport.add_child(node)
		node.position = fallback


## Lage eines Knotens relativ zur Welt des SubViewports – auch bevor der Baum steht (global_transform bräuchte ihn)
static func _xform_in(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk: Node = node
	while walk != null and walk != root:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return root.transform * xf


## glTF-extras des Knotens (Godot legt sie als Meta "extras" ab). has_meta zuerst – get_meta(name, null) ist eine Falle.
static func _extras(node: Node) -> Dictionary:
	if node.has_meta("extras") and node.get_meta("extras") is Dictionary:
		return node.get_meta("extras")
	return {}


static func _to_color(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value
	if value is Array and (value as Array).size() >= 3:
		var rgb := value as Array
		return Color(float(rgb[0]), float(rgb[1]), float(rgb[2]))
	return fallback
