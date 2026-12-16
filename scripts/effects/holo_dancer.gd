extends RefCounted
## holo_dancer.gd – DIE HOLO-TÄNZERIN: eine echte, durchgehende Frauenfigur als 3D-Hologramm, die sich in den Hüften wiegt.
##
## Nutzer 2026-10-14: „das Hologramm im Vergnügungsviertel ist noch echt hässlich, das muss sexy sein“ und „auch in den
## Strip-Clubs sind die Holobilder noch echt hässlich, das soll 3D-Holo und sexy sein“. Vorher: auf der HOLO PLAZA die
## Kugel-und-Röhren-Puppe aus humanoid_builder (unter dem additiven Material schien jedes Gelenk durch), vor den Clubs ein
## flaches Geisha-Bild als Plakatfläche.
##
## MODELL: assets/holo_dancer/holo_dancer.glb (.gdignore, zur Laufzeit über GLTFDocument gelesen wie die SW-Objekte) aus
## tools/holo_dancer/build_holo_dancer.py – MPFB-Frau mit Skelett "game_engine" (53 Knochen), Neckholder-Body, Opern-
## handschuhe, Overknees mit Pfennigabsätzen, lange Haare. Die Kleidung steckt als Abstandsfeld in der Punktfarbe, der
## Shader (shaders/holo_dancer.gdshader) zeichnet daraus Stoff, Haut und grelle Säume. Das Netz wird EINMAL gelesen; jede
## Tänzerin teilt Mesh, Skin und Tanz, nur Skelett, Materialwahl und Takt sind ihre eigenen.
##
## TANZ: hier aus Formeln gebaut, nicht aus einer Datei (EINE Animation für alle, 9,6 s Schleife, 20 Schlüssel/s):
##   * Becken: Hüftschwung zur Seite mit Anheben der Standbein-Hüfte, Kippen nach vorn (Hohlkreuz), Achterschleife,
##     zweimal je Schwung leicht in die Knie
##   * Wirbelsäule gegenläufig (S-Kurve), dazu eine Körperwelle vom Becken zum Kopf
##   * Arme in einem langen Bogen: an den Hüften entlang nach vorn und über den Kopf, Handgelenke kreuzen, wieder hinab –
##     der rechte Arm folgt dem linken versetzt
##   * Beine per Zweigelenk-IK: Füße bleiben stehen, das Spielbein hebt die Ferse und knickt nach innen
## Die Achsen sind die des Modells: X = ihre linke Seite, Y = oben, Z = vorn (sie schaut nach +Z).
##
## KOSTEN: Die Animation läuft nur, solange die Figur im Bild ist (VisibleOnScreenEnabler3D). Ohne Modell (Datei fehlt,
## exportiertes Spiel ohne den Ordner) liefert create() null und der Aufrufer baut wie früher.

const Config = preload("res://scripts/config.gd")
const GLB_PATH := "res://assets/holo_dancer/holo_dancer.glb"
const BODY_SHADER := preload("res://shaders/holo_dancer.gdshader")
const HAIR_SHADER := preload("res://shaders/holo_dancer_hair.gdshader")

const LOOP := 9.6        # ganze Schleife (s)
const SWAY := 2.4        # ein Hüftschwung links-rechts-links
const WAVE := 4.8        # eine Körperwelle
const KEY_RATE := 20.0   # Schlüssel je Sekunde
const TURN := 0.6981317           # 40°: Pendeldrehung der ganzen Figur je Schleife
const TURN_FLOOR := 0.4363323     # 25° beim Bodentanz
const STAND := 0
const FLOOR := 1
const SIT := 2               # Sitztanz auf der Hüfte (Nutzer: „auch auf der Hüfte sitzende Tanzbewegungen“)
const TURN_SIT := 0.3490659  # 20°

## Farbsätze: Haut, Haut oben, Stoff, Saum, Haar, Haarspitzen (linear, Helligkeit macht der Shader)
const PALETTES := [
	[Color(1.0, 0.3, 0.7), Color(0.72, 0.45, 1.0), Color(0.45, 0.2, 1.0), Color(1.0, 0.6, 0.92), Color(0.35, 0.85, 1.0), Color(0.85, 0.4, 1.0)],
	[Color(0.35, 0.8, 1.0), Color(0.55, 0.6, 1.0), Color(1.0, 0.2, 0.6), Color(0.75, 0.95, 1.0), Color(1.0, 0.4, 0.8), Color(0.6, 0.4, 1.0)],
	[Color(1.0, 0.45, 0.35), Color(1.0, 0.35, 0.7), Color(0.9, 0.15, 0.35), Color(1.0, 0.85, 0.55), Color(1.0, 0.75, 0.4), Color(1.0, 0.35, 0.5)],
	[Color(0.75, 0.4, 1.0), Color(0.35, 0.7, 1.0), Color(0.2, 1.0, 0.75), Color(0.85, 1.0, 0.95), Color(0.75, 0.5, 1.0), Color(0.3, 0.9, 1.0)],
]

static var _tried := false
static var _meshes: Array[Mesh] = []   # Looks (Outfit + Frisur), alle auf demselben Skelett
static var _skin: Skin = null
static var _names := PackedStringArray()
static var _parents := PackedInt32Array()
static var _rests: Array[Transform3D] = []
static var _height := 1.8
static var _library: AnimationLibrary = null
static var _materials := {}   # Farbsatz -> [Körper, Haar]
static var _static_pose := {}  # Knochen-Index -> Drehung: feste Haltung ohne Spur (Finger)

## ZERSCHIESSBAR (Nutzer 2026-10-20: „warum gehen die holo tänzer nicht kaputt wenn ich die beschieße?“): Jede Tänzerin ist ein
## Objekt von combat/props.gd (Sorte "holo_dancer", ein Trefferzylinder um den Körper) – Kugeln, Strahlen, Flammen und
## Explosionen treffen sie. props hört hier mit, wenn eine entsteht (on_born, gesetzt in props.setup): Die Stadt baut ihre
## Tänzerinnen VOR props.setup (das sammelt die Gruppe "holo_dancers" ein), Etagen, Detail- und Dachpässe danach. Hier liegt
## nur das BILD: ein kurzes Störbild je Treffer (flicker), beim Zerstören Störung und Zerfall (shatter), der Endzustand
## (rest_broken). Die Werte dafür stehen als Instanz-Uniforms glitch/dissolve im Shader – das geteilte Material bleibt unberührt.
static var on_born := Callable()
const STAGE_FX_PATH := "res://scripts/effects/dancer_stage_fx.gd"
static var _stage_script: Script = null   # dancer_stage_fx.gd, beim ersten create geladen (siehe _stage_fx)

const HIT_HEIGHT := [1.0, 0.74, 0.62]      # Trefferhöhe je Tanz (STAND, FLOOR, SIT) als Anteil der Standhöhe
const HIT_RADIUS := [0.16, 0.2, 0.24]      # Trefferradius je Tanz als Anteil der Standhöhe, plus HIT_RADIUS_ADD (m)
const HIT_RADIUS_ADD := 0.08
const GLITCH_RATE := 16.0                  # Störtakte je Sekunde: Ruck zur Seite, der Tanz stockt, springt, läuft rückwärts
const GLITCH_TIME := Vector2(0.45, 0.7)    # so lange stört sie nach dem tödlichen Treffer, bevor sie zerfällt (s)
const DISSOLVE_TIME := 0.5                 # Zerfall in Lichtsplitter (s)
const SLUMP := 0.7                         # beim Zerfall sackt sie auf 30 % ihrer Höhe zum Projektor hin zusammen
const STUTTER := [0.0, 0.0, 2.6, -1.8, 1.0, 0.4]   # Tanztempo je Störtakt (zufällig gewählt)


## Baut eine Tänzerin unter parent, Füße auf dessen Ursprung, height = Figurenhöhe im Stand (m). palette = Index in PALETTES,
## phase = Versatz im Tanz (s), damit Nachbarinnen nicht im Gleichschritt tanzen, style = STAND (Hüftschwung im Stehen)
## oder FLOOR (Bodentanz auf den Knien, Nutzer: „in den Clubs gibt es Holotänzerinnen, die auf dem Boden tanzen“).
## null, wenn das Modell fehlt.
static func create(parent: Node3D, height: float, palette := 0, phase := 0.0, intensity := 1.0, style := STAND,
		look := -1) -> Node3D:
	if not _ensure_loaded():
		return null
	var root := Node3D.new()
	root.name = "HoloDancer"
	var s := height / _height
	root.scale = Vector3(s, s, s)
	root.add_to_group("holo_dancers")   # für Messläufe zählbar – und für props.setup (zerschießbar, siehe on_born)
	root.set_meta("holo_style", clampi(style, 0, 2))
	root.set_meta("holo_palette", posmod(palette, PALETTES.size()))
	parent.add_child(root)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	for i in _names.size():
		skeleton.add_bone(_names[i])
	for i in _names.size():
		skeleton.set_bone_parent(i, _parents[i])
		skeleton.set_bone_rest(i, _rests[i])
	skeleton.reset_bone_poses()
	for i: int in _static_pose:
		skeleton.set_bone_pose_rotation(i, _static_pose[i])
	root.add_child(skeleton)
	var body := MeshInstance3D.new()
	body.name = "Body"
	# Look: Outfit und Frisur (tools/holo_dancer/build_holo_dancer.py LOOKS); ohne Vorgabe aus Farbsatz und Takt
	var pick := look if look >= 0 else palette * 3 + int(phase * 10.0)
	var mesh: Mesh = _meshes[posmod(pick, _meshes.size())]
	body.mesh = mesh
	body.skin = _skin
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(body)
	body.skeleton = NodePath("..")
	var mats: Array = _palette_materials(palette, intensity)
	body.set_surface_override_material(0, mats[0])
	if mesh.get_surface_count() > 1:
		body.set_surface_override_material(1, mats[1])
	body.set_instance_shader_parameter("time_offset", phase * 3.7)
	var player := AnimationPlayer.new()
	player.name = "Dance"
	root.add_child(player)
	player.add_animation_library("", _library)
	player.play(["dance", "floor", "sit"][clampi(style, 0, 2)])
	player.seek(fposmod(phase, LOOP), true)
	# Getanzt wird nur im Bild: außerhalb steht der Spieler still (process_mode), das Skelett rechnet nichts
	var enabler := VisibleOnScreenEnabler3D.new()
	enabler.aabb = AABB(Vector3(-0.9, 0.0, -0.7), Vector3(1.8, _height + 0.15, 1.4))
	enabler.enable_node_path = NodePath("../Dance")
	root.add_child(enabler)
	# props.gd meldet sie an, sobald sie im Baum steht (der Aufrufer setzt Lage und Drehung erst nach create)
	if on_born.is_valid():
		on_born.call(root)
	_stage_fx(root)
	return root


## NEBEL UND DISCOLICHT (effects/dancer_stage_fx.gd, Nutzer 2026-10-20: „auch nebel und discolichter für die tänzerinnen
## einbauen“): Jede Tänzerin meldet sich dort an, sobald sie im Baum steht – die meisten werden außerhalb gebaut (Stadt, Etagen).
## Das Skript wird erst hier geladen (kein preload: es lädt seinerseits diese Datei).
static func _stage_fx(root: Node3D) -> void:
	if not Config.STAGE_FX:
		return
	if _stage_script == null:
		_stage_script = load(STAGE_FX_PATH)
		if _stage_script == null:
			return
	var adopt := Callable(_stage_script, "adopt").bind(root)
	if root.is_inside_tree():
		adopt.call()
	else:
		root.tree_entered.connect(adopt, CONNECT_ONE_SHOT)


## Projektor aus (props._holo_base_off): ihre Lichtanlage geht mit aus, loud = die Strahlen flackern dabei.
static func stage_fx_off(root: Node3D, loud := false) -> void:
	if _stage_script != null and root != null:
		_stage_script.call("power_off", root, loud)


## Zur Spielkamera drehen (Config.CAMERA_YAW_DEG: sie schaut von +X/+Z), spread = eigene Abweichung (rad). Für Figuren
## auf Inseln, Sockeln und Tischen: Die Stellplatz-Normale ist dort zufällig, mit ihr zeigte die Hälfte den Rücken.
## Rechnet die Drehung der Eltern heraus (im Baum global, sonst lokal).
static func face_camera(dancer: Node3D, spread := 0.0) -> void:
	var parent_yaw := 0.0
	var parent := dancer.get_parent() as Node3D
	if parent != null:
		parent_yaw = parent.global_rotation.y if parent.is_inside_tree() else parent.rotation.y
	dancer.rotation.y = deg_to_rad(Config.CAMERA_YAW_DEG) + spread - parent_yaw


## Gibt es das Modell (sonst baut der Aufrufer seinen Rückfall)? Lädt es beim ersten Aufruf.
static func available() -> bool:
	return _ensure_loaded()


static func _palette_materials(palette: int, intensity: float) -> Array:
	var key := "%d|%.2f" % [palette, intensity]
	if _materials.has(key):
		return _materials[key]
	var p: Array = PALETTES[posmod(palette, PALETTES.size())]
	var body := ShaderMaterial.new()
	body.shader = BODY_SHADER
	body.set_shader_parameter("skin_color", p[0])
	body.set_shader_parameter("skin_color_top", p[1])
	body.set_shader_parameter("suit_color", p[2])
	body.set_shader_parameter("trim_color", p[3])
	body.set_shader_parameter("intensity", intensity)
	body.set_shader_parameter("model_height", _height)
	var hair := ShaderMaterial.new()
	hair.shader = HAIR_SHADER
	hair.set_shader_parameter("hair_color", p[4])
	hair.set_shader_parameter("hair_tip", p[5])
	hair.set_shader_parameter("intensity", intensity)
	hair.set_shader_parameter("model_height", _height)   # Störbänder wie am Körper (glitch), sonst reißt das Haar anders
	_materials[key] = [body, hair]
	return _materials[key]


# ==============================================================================
#  Zerschießen (props.gd, Sorte "holo_dancer")
# ==============================================================================

## Standhöhe in Weltmetern (Modellhöhe mal aller Maßstab bis zur Welt). Nur im Baum.
static func standing_height(root: Node3D) -> float:
	return _height * absf(root.global_basis.get_scale().y)


## Standhöhe im Maß des Elternknotens (für Geschwister wie die Projektorscheibe).
static func local_height(root: Node3D) -> float:
	return _height * absf(root.scale.y)


## Trefferzylinder in Weltmetern: (Radius, Höhe) über dem Fußpunkt, je Tanz – kniend und sitzend niedriger und breiter.
static func hit_shape(root: Node3D) -> Vector2:
	var standing := standing_height(root)
	var style := clampi(int(root.get_meta("holo_style", STAND)), 0, 2)
	return Vector2(standing * float(HIT_RADIUS[style]) + HIT_RADIUS_ADD, standing * float(HIT_HEIGHT[style]))


## Farbsatz der Tänzerin (PALETTES): Haut, Haut oben, Stoff, Saum, Haar, Haarspitzen – für Splitter und Funken.
static func colors(root: Node3D) -> Array:
	var index := 0
	if root != null and is_instance_valid(root) and root.has_meta("holo_palette"):
		index = int(root.get_meta("holo_palette"))
	return PALETTES[posmod(index, PALETTES.size())]


static func _body(root: Node3D) -> MeshInstance3D:
	return root.get_node_or_null("Skeleton3D/Body") as MeshInstance3D


static func _stop_flicker(root: Node3D) -> void:
	if not root.has_meta("holo_flicker"):
		return
	var old: Variant = root.get_meta("holo_flicker")
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	root.remove_meta("holo_flicker")


## TREFFER, der sie (noch) nicht zerstört: ein kurzes Störbild – Bänder reißen seitlich, Farben spalten sich, die Helligkeit
## springt (Shader-Instanzwert glitch, klingt in seconds ab). props._hit_effect ruft das gedrosselt wie jeden Treffereffekt.
static func flicker(root: Node3D, strength := 0.75, seconds := 0.22) -> void:
	if root == null or not is_instance_valid(root) or root.has_meta("holo_broken") or not root.is_inside_tree():
		return
	var body := _body(root)
	if body == null:
		return
	_stop_flicker(root)
	var tween := root.create_tween()
	tween.tween_method(func(v: float) -> void:
		if is_instance_valid(body):
			body.set_instance_shader_parameter("glitch", v), strength, 0.0, seconds)
	root.set_meta("holo_flicker", tween)


## ZERSTÖRT: GLITCH_TIME lang Störung (Risse, Farbspaltung, Stroboskop im Shader; dazu ruckt die Figur seitlich, der Tanz stockt,
## springt und läuft rückwärts), dann erstarrt sie, burst(root) wirft die Lichtsplitter (props.gd), und sie zerfällt in
## DISSOLVE_TIME von oben nach unten, während sie zum Projektor hin zusammensackt. Danach rest_broken. Genau einmal je Figur.
static func shatter(root: Node3D, burst := Callable()) -> void:
	if root == null or not is_instance_valid(root) or root.has_meta("holo_broken"):
		return
	root.set_meta("holo_broken", true)
	_stop_flicker(root)
	if not root.is_inside_tree():
		rest_broken(root)
		return
	var body := _body(root)
	var player := root.get_node_or_null("Dance") as AnimationPlayer
	var base_pos := root.position
	var base_scale := root.scale
	var jolt := local_height(root) * 0.03   # Ruck zur Seite im Maß des Elternknotens
	var glitch_time := randf_range(GLITCH_TIME.x, GLITCH_TIME.y)
	var last := [-1]   # letzter Störtakt (das Lambda verändert den Inhalt, nicht die Variable)
	var tween := root.create_tween()
	tween.tween_method(func(t: float) -> void:
		var tick := int(t * GLITCH_RATE)
		if tick != int(last[0]):
			last[0] = tick
			var jump := Vector3.ZERO
			if randf() < 0.55:
				jump = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * jolt
			root.position = base_pos + jump
			if player != null and is_instance_valid(player):
				player.speed_scale = float(STUTTER.pick_random())
		if body != null and is_instance_valid(body):
			body.set_instance_shader_parameter("glitch", 0.6 + 0.4 * t / glitch_time), 0.0, glitch_time, glitch_time)
	tween.tween_callback(func() -> void:
		root.position = base_pos
		if player != null and is_instance_valid(player):
			player.speed_scale = 0.0   # erstarrt in der letzten Haltung
		if burst.is_valid():
			burst.call(root))
	tween.tween_method(func(t: float) -> void:
		var sink := t * t
		root.scale = Vector3(base_scale.x * (1.0 + 0.18 * t), base_scale.y * (1.0 - SLUMP * sink), base_scale.z * (1.0 + 0.18 * t))
		if body != null and is_instance_valid(body):
			body.set_instance_shader_parameter("glitch", 1.0 - 0.5 * t)
			body.set_instance_shader_parameter("dissolve", t), 0.0, 1.0, DISSOLVE_TIME)
	tween.tween_callback(func() -> void:
		root.scale = base_scale
		rest_broken(root))


## Endzustand einer zerschossenen Tänzerin: unsichtbar (die Wurzel – power_grid und das Ein-/Ausblenden der Etagen schalten nur
## den Körper), der Tanz steht still (kein Skelett-Update mehr), Störwerte zurück. Auch für eine Etage, die nach dem Zerschießen
## neu gebaut wird (props._enlist_dancer) – dort ohne jedes Bild davor. Nichts wird freigegeben: Die Etage führt den Körper in
## ihrer Geometrieliste (Ein- und Ausblenden).
static func rest_broken(root: Node3D) -> void:
	if root == null or not is_instance_valid(root):
		return
	root.set_meta("holo_broken", true)
	_stop_flicker(root)
	root.visible = false
	var body := _body(root)
	if body != null:
		body.visible = false
		body.set_instance_shader_parameter("glitch", 0.0)
		body.set_instance_shader_parameter("dissolve", 0.0)
	var player := root.get_node_or_null("Dance") as AnimationPlayer
	if player != null:
		player.speed_scale = 0.0
		player.active = false


# ==============================================================================
#  Modell lesen
# ==============================================================================

static func _ensure_loaded() -> bool:
	if _tried:
		return not _meshes.is_empty()
	_tried = true
	if OS.get_environment("SW2_NO_HOLO_DANCER") != "":
		return false   # Vergleichsläufe: Stadt wie ohne Tänzerin
	if not FileAccess.file_exists(GLB_PATH):
		push_warning("Holo-Tänzerin: %s fehlt – es bleibt bei den alten Hologrammen" % GLB_PATH)
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(GLB_PATH, state) != OK:
		push_warning("Holo-Tänzerin: %s nicht lesbar" % GLB_PATH)
		return false
	# DETAILSTUFEN: 32 000 Dreiecke je Figur, und die Tiefen-Vorstufe zeichnet sie zweimal – 25 Tänzerinnen im Viertel
	# kosteten gemessen rund 2 ms je Bild. Mit LODs (wie der Import-Dialog sie baut) zeichnen ferne Figuren einen
	# Bruchteil; die Skin-Gewichte bleiben erhalten.
	for gltf_mesh: GLTFMesh in state.get_meshes():
		if gltf_mesh.mesh != null:
			gltf_mesh.mesh.generate_lods(25.0, 60.0, [])
	var scene := doc.generate_scene(state)
	if scene == null:
		return false
	var skeleton := _find(scene, "Skeleton3D") as Skeleton3D
	var mesh_nodes: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	mesh_nodes.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	if skeleton == null or mesh_nodes.is_empty():
		push_warning("Holo-Tänzerin: kein Skelett oder Netz in %s" % GLB_PATH)
		scene.free()
		return false
	for i in skeleton.get_bone_count():
		_names.append(skeleton.get_bone_name(i))
		_parents.append(skeleton.get_bone_parent(i))
		_rests.append(skeleton.get_bone_rest(i))
	for node: Node in mesh_nodes:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			_meshes.append(mi.mesh)
			if _skin == null:
				_skin = mi.skin
	if _skin == null:
		_skin = skeleton.create_skin_from_rest_transforms()
	_height = _meshes[0].get_aabb().end.y
	scene.free()
	_library = _build_library()
	return true


static func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for child in node.get_children():
		var hit := _find(child, cls)
		if hit != null:
			return hit
	return null


# ==============================================================================
#  Tanz
# ==============================================================================

const ANIMATED := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r",
	"upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r",
	"thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]


static func _build_library() -> AnimationLibrary:
	var rig := _Rig.new(_names, _parents, _rests)
	var library := AnimationLibrary.new()
	library.add_animation("dance", _bake(rig, _pose, TURN))
	library.add_animation("floor", _bake(rig, _pose_floor, TURN_FLOOR))
	library.add_animation("sit", _bake(rig, _pose_sit, TURN_SIT))
	# Knochen ohne Spur, die der Tanz trotzdem verstellt (eingerollte Finger): einmal fest ins Skelett – in beiden
	# Tänzen dieselbe Haltung (_arms rollt sie gleich ein)
	rig.reset()
	_pose(rig, 0.0)
	for i in _names.size():
		if ANIMATED.has(_names[i]):
			continue
		var q := rig.local_rotation(_names[i])
		if not q.is_equal_approx(_rests[i].basis.orthonormalized().get_rotation_quaternion()):
			_static_pose[i] = q
	return library


## Eine Schleife abtasten: pose(rig, t) stellt die Knochen, dazu Beckenlage und Pendeldrehung des Skeletts.
static func _bake(rig: _Rig, pose: Callable, turn: float) -> Animation:
	var anim := Animation.new()
	anim.length = LOOP
	anim.loop_mode = Animation.LOOP_LINEAR
	var rot_tracks := {}
	for bone: String in ANIMATED:
		if not rig.index.has(bone):
			continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("Skeleton3D:" + bone))
		rot_tracks[bone] = track
	var pos_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos_track, NodePath("Skeleton3D:pelvis"))
	# Sie dreht sich im Takt langsam nach links und rechts (±turn) – auf der Stelle, die Füße drehen mit
	var turn_track := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(turn_track, NodePath("Skeleton3D"))
	var steps := int(round(LOOP * KEY_RATE))
	for k in steps:
		var t := float(k) / KEY_RATE
		rig.reset()
		pose.call(rig, t)
		for bone: String in rot_tracks:
			anim.rotation_track_insert_key(rot_tracks[bone], t, rig.local_rotation(bone))
		anim.position_track_insert_key(pos_track, t, rig.local_origin("pelvis"))
		anim.rotation_track_insert_key(turn_track, t, Quaternion(Vector3.UP, turn * sin(TAU * t / LOOP)))
	return anim


static func _wave(t: float, period: float, shift := 0.0) -> float:
	return sin(TAU * t / period - shift)


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


## Hebung der Arme 0..1 über die Schleife: unten – nach vorn – über den Kopf (oben verweilen) – zurück
static func _raise(t: float) -> float:
	var u := fposmod(t, LOOP) / LOOP
	return _ease(clampf(0.5 - 0.5 * cos(TAU * u) * 1.15, 0.0, 1.0))


static func _pose(rig: _Rig, t: float) -> void:
	var phi := TAU * t / SWAY
	var s := sin(phi)
	var c := cos(phi)
	var wave := func(k: float) -> float: return deg_to_rad(4.5) * _wave(t, WAVE, k * 0.8)

	# --- Becken ---------------------------------------------------------------------------------------
	var dip := -0.02 - 0.014 * (0.5 + 0.5 * cos(2.0 * phi))
	rig.translate_model("pelvis", Vector3(0.065 * s, dip, 0.014 * sin(2.0 * phi)))
	var pelvis := Basis(Vector3.UP, deg_to_rad(9.0) * c) \
		* Basis(Vector3.RIGHT, deg_to_rad(9.0) + deg_to_rad(3.0) * sin(2.0 * phi) + deg_to_rad(3.5) * _wave(t, WAVE, -0.8)) \
		* Basis(Vector3.BACK, deg_to_rad(14.0) * s)
	rig.rotate_model("pelvis", pelvis)

	# --- Wirbelsäule: gegenläufig (S-Kurve) plus Körperwelle -----------------------------------------
	rig.rotate_model("spine_01", Basis(Vector3.UP, deg_to_rad(-3.0) * c) * Basis(Vector3.RIGHT, deg_to_rad(-6.0) + wave.call(0.0))
		* Basis(Vector3.BACK, deg_to_rad(-6.0) * s))
	rig.rotate_model("spine_02", Basis(Vector3.UP, deg_to_rad(-3.0) * c) * Basis(Vector3.RIGHT, deg_to_rad(-4.0) + wave.call(1.0))
		* Basis(Vector3.BACK, deg_to_rad(-4.5) * s))
	rig.rotate_model("spine_03", Basis(Vector3.UP, deg_to_rad(-4.0) * c) * Basis(Vector3.RIGHT, deg_to_rad(2.0) + wave.call(2.0))
		* Basis(Vector3.BACK, deg_to_rad(-2.5) * s))

	var raise_l := _raise(t)
	var raise_r := _raise(t - 1.3)
	var arms_up := (raise_l + raise_r) * 0.5

	# --- Hals und Kopf: Neigung gegen die Hüfte, Blick schweift, bei erhobenen Armen leicht in den Nacken ----
	rig.rotate_model("neck_01", Basis(Vector3.RIGHT, deg_to_rad(-2.0) + wave.call(3.0) * 0.6) * Basis(Vector3.BACK, deg_to_rad(-3.0) * s))
	rig.rotate_model("head", Basis(Vector3.UP, deg_to_rad(16.0) * sin(TAU * t / LOOP))
		* Basis(Vector3.RIGHT, deg_to_rad(7.0) - deg_to_rad(14.0) * arms_up)
		* Basis(Vector3.BACK, deg_to_rad(-6.0) * s + deg_to_rad(3.0) * sin(phi * 0.5)))

	_arms(rig, raise_l, raise_r, phi)

	# --- Beine: Füße bleiben stehen, Spielbein hebt die Ferse --------------------------------------------
	for side: float in [1.0, -1.0]:
		var sfx := "_l" if side > 0.0 else "_r"
		var free := smoothstep(0.1, 0.9, -s * side)   # Becken zur anderen Seite → dieses Bein ist frei
		rig.leg(sfx, Vector3(-side * 0.012 * free, 0.035 * free, 0.028 * free),
			Vector3(-side * lerpf(0.3, 0.6, free), 0.0, 1.0).normalized(), deg_to_rad(14.0) * free)


## Arme beider Seiten: raise 0 = Hände an den Hüften, 0,5 = seitlich offen, 1 = Hände hinter dem Kopf im Haar.
static func _arms(rig: _Rig, raise_l: float, raise_r: float, phi: float) -> void:
	_arm(rig, 1.0, raise_l, phi)
	_arm(rig, -1.0, raise_r, phi)


## Ein Arm (side +1 = links): raise wie bei _arms.
static func _arm(rig: _Rig, side: float, r: float, phi: float) -> void:
	if true:
		var sfx := "_l" if side > 0.0 else "_r"
		rig.rotate_model("clavicle" + sfx, Basis(Vector3.BACK, side * deg_to_rad(13.0) * r))
		# Unten streichen die Hände über die Hüften, auf halber Höhe gehen die Arme zur Seite auf (nie quer vors
		# Gesicht), erst ganz oben knicken die Ellbogen und die Hände greifen hinter den Kopf ins Haar.
		var down := Vector3(0.3 * side, -0.94, 0.2)
		var mid := Vector3(0.86 * side, -0.08, 0.45)
		var up := Vector3(0.3 * side, 0.93, 0.12)
		var dir: Vector3
		if r < 0.5:
			dir = down.normalized().slerp(mid.normalized(), _ease(r * 2.0))
		else:
			dir = mid.normalized().slerp(up.normalized(), _ease((r - 0.5) * 2.0))
		# im Brustraum gedacht: dreht sich mit dem Oberkörper
		var aim := rig.chest_delta() * dir
		# Außenrotation schon ab halber Höhe: Dann beugt der Ellbogen die Hand nach OBEN statt quer vor Brust und Gesicht
		var twist := -side * deg_to_rad(88.0) * smoothstep(0.2, 0.6, r)
		rig.aim("upperarm" + sfx, "lowerarm" + sfx, aim, twist)
		var elbow := lerpf(deg_to_rad(18.0), deg_to_rad(42.0), smoothstep(0.0, 0.6, r))
		elbow = lerpf(elbow, deg_to_rad(112.0), smoothstep(0.72, 1.0, r))
		rig.hinge("lowerarm" + sfx, "hand" + sfx, elbow)
		rig.hinge("hand" + sfx, "middle_01" + sfx, deg_to_rad(12.0) + deg_to_rad(10.0) * sin(phi + side))
		# Finger locker eingerollt – gestreckt sahen die Hände wie Krallen aus
		for finger: String in ["index", "middle", "ring", "pinky"]:
			rig.curl(finger, sfx, deg_to_rad(16.0) + deg_to_rad(6.0) * float(["index", "middle", "ring", "pinky"].find(finger)))
		rig.curl("thumb", sfx, deg_to_rad(10.0))



## BODENTANZ: auf den Knien, die Knie bleiben am Boden stehen. Zweimal je Schleife sinkt sie auf die Fersen zurück und
## biegt sich ins Hohlkreuz (Kopf in den Nacken, Haare fliegen), dazwischen richtet sie sich auf und kreist mit den Hüften.
## Die Arme laufen denselben Bogen wie im Stand, nur versetzt. Knie und Füße setzt rig.kneel – Hüfte, Knie und Fußgelenk
## liegen in der Ebene vor/hinter ihr, die Fußrücken liegen flach auf dem Boden (die Absätze zeigen nach oben).
static func _pose_floor(rig: _Rig, t: float) -> void:
	var phi := TAU * t / SWAY
	var s := sin(phi)
	var c := cos(phi)
	var sit := _ease(0.5 - 0.5 * cos(TAU * t / WAVE))       # 0 aufrecht kniend, 1 auf den Fersen, nach hinten gebogen
	var wave := func(k: float) -> float: return deg_to_rad(7.0) * _wave(t, WAVE * 0.5, k * 0.9)

	# Hüfte: Ziel aus der Kniestellung (Knie fest am Boden bei KNEE_Z), Höhe zwischen aufrecht und Fersensitz
	var it: int = rig.index["thigh_l"]
	var l1 := (rig.grest[rig.index["calf_l"]].origin - rig.grest[it].origin).length()
	var hip_rest: Vector3 = (rig.grest[it].origin + rig.grest[rig.index["thigh_r"]].origin) * 0.5
	var hip_y := lerpf(KNEE_Y + l1 * 0.97, 0.36, sit) - 0.012 * (0.5 + 0.5 * cos(2.0 * phi))
	var reach := sqrt(maxf(l1 * l1 - (hip_y - KNEE_Y) * (hip_y - KNEE_Y) - KNEE_SPREAD * KNEE_SPREAD, 0.0))
	var hip := Vector3(0.05 * s, hip_y, KNEE_Z - reach + 0.03 * c)
	rig.translate_model("pelvis", hip - hip_rest)
	var pelvis := Basis(Vector3.UP, deg_to_rad(8.0) * c) 		* Basis(Vector3.RIGHT, deg_to_rad(12.0) + deg_to_rad(8.0) * sit + deg_to_rad(5.0) * sin(2.0 * phi)) 		* Basis(Vector3.BACK, deg_to_rad(10.0) * s)
	rig.rotate_model("pelvis", pelvis)

	# Wirbelsäule: Körperwelle, beim Zurücksinken ins Hohlkreuz
	rig.rotate_model("spine_01", Basis(Vector3.UP, deg_to_rad(-3.0) * c)
		* Basis(Vector3.RIGHT, lerpf(deg_to_rad(4.0), deg_to_rad(-12.0), sit) + wave.call(0.0)) * Basis(Vector3.BACK, deg_to_rad(-5.0) * s))
	rig.rotate_model("spine_02", Basis(Vector3.UP, deg_to_rad(-3.0) * c)
		* Basis(Vector3.RIGHT, lerpf(deg_to_rad(2.0), deg_to_rad(-10.0), sit) + wave.call(1.0)) * Basis(Vector3.BACK, deg_to_rad(-4.0) * s))
	rig.rotate_model("spine_03", Basis(Vector3.UP, deg_to_rad(-4.0) * c)
		* Basis(Vector3.RIGHT, lerpf(deg_to_rad(2.0), deg_to_rad(-8.0), sit) + wave.call(2.0)) * Basis(Vector3.BACK, deg_to_rad(-2.0) * s))
	rig.rotate_model("neck_01", Basis(Vector3.RIGHT, lerpf(deg_to_rad(0.0), deg_to_rad(-8.0), sit) + wave.call(3.0) * 0.6)
		* Basis(Vector3.BACK, deg_to_rad(-4.0) * s))
	rig.rotate_model("head", Basis(Vector3.UP, deg_to_rad(14.0) * sin(TAU * t / LOOP))
		* Basis(Vector3.RIGHT, lerpf(deg_to_rad(8.0), deg_to_rad(-20.0), sit))
		* Basis(Vector3.BACK, deg_to_rad(-7.0) * s))

	# Arme: Beim Aufrichten gehen sie hoch ins Haar, beim Zurücksinken streichen sie die Schenkel entlang
	_arms(rig, clampf(1.0 - sit * 1.2 + 0.15 * s, 0.0, 1.0), clampf(1.0 - _ease(0.5 - 0.5 * cos(TAU * (t - 0.9) / WAVE)) * 1.2, 0.0, 1.0), phi)

	for side: float in [1.0, -1.0]:
		var sfx := "_l" if side > 0.0 else "_r"
		var knee := Vector3(side * (0.09 + KNEE_SPREAD), KNEE_Y, KNEE_Z)
		rig.kneel(sfx, knee, Vector3(side * 0.07, 0.07, KNEE_Z - 0.42), deg_to_rad(40.0))


const KNEE_Y := 0.06        # Knie auf dem Boden (Modellmaß, Absatzspitze = 0)
const KNEE_Z := 0.12        # Knie etwas vor der Standlinie, damit Fersen und Po auf dem Projektorteller bleiben
const KNEE_SPREAD := 0.04   # Knie etwas weiter als die Hüftgelenke

## SITZTANZ AUF DER HÜFTE: Sie sitzt auf dem Boden, zurückgelehnt, die rechte Hand stützt hinten auf. Die Knie öffnen
## und schließen sich im Takt (Schmetterling), abwechselnd streckt sie ein Bein mit gestreckter Fußspitze in die Luft,
## der linke Arm streicht durchs Haar und am Bein entlang. Becken rollt, Körperwelle, Kopf neigt sich zum Publikum.
static func _pose_sit(rig: _Rig, t: float) -> void:
	var phi := TAU * t / SWAY
	var s := sin(phi)
	var c := cos(phi)
	var u := TAU * t / LOOP
	var wave := func(k: float) -> float: return deg_to_rad(5.0) * _wave(t, WAVE * 0.5, k * 0.9)

	var it: int = rig.index["thigh_l"]
	var hip_rest: Vector3 = (rig.grest[it].origin + rig.grest[rig.index["thigh_r"]].origin) * 0.5
	var hip := Vector3(0.03 * s, SIT_HIP_Y + 0.008 * sin(2.0 * phi), 0.0)
	rig.translate_model("pelvis", hip - hip_rest)
	rig.rotate_model("pelvis", Basis(Vector3.UP, deg_to_rad(8.0) * c)
		* Basis(Vector3.RIGHT, deg_to_rad(-24.0) + deg_to_rad(4.0) * sin(2.0 * phi))
		* Basis(Vector3.BACK, deg_to_rad(7.0) * s))
	rig.rotate_model("spine_01", Basis(Vector3.RIGHT, deg_to_rad(3.0) + wave.call(0.0)) * Basis(Vector3.BACK, deg_to_rad(-4.0) * s))
	rig.rotate_model("spine_02", Basis(Vector3.RIGHT, deg_to_rad(2.0) + wave.call(1.0)) * Basis(Vector3.BACK, deg_to_rad(-3.0) * s))
	rig.rotate_model("spine_03", Basis(Vector3.UP, deg_to_rad(-5.0) * c) * Basis(Vector3.RIGHT, deg_to_rad(2.0) + wave.call(2.0)))
	rig.rotate_model("neck_01", Basis(Vector3.RIGHT, deg_to_rad(6.0) + wave.call(3.0) * 0.5))
	rig.rotate_model("head", Basis(Vector3.UP, deg_to_rad(12.0) * sin(u)) * Basis(Vector3.RIGHT, deg_to_rad(10.0))
		* Basis(Vector3.BACK, deg_to_rad(-7.0) * s))

	# Beine: Schmetterling, abwechselnd ein Bein hoch
	var open := 0.5 - 0.5 * cos(phi)
	for side: float in [1.0, -1.0]:
		var sfx := "_l" if side > 0.0 else "_r"
		var lift := pow(maxf(0.0, sin(u) * side), 1.5)
		var l1 := (rig.grest[rig.index["calf" + sfx]].origin - rig.grest[rig.index["thigh" + sfx]].origin).length()
		var l2 := (rig.grest[rig.index["foot" + sfx]].origin - rig.grest[rig.index["calf" + sfx]].origin).length()
		var hip_j := rig.global(rig.index["thigh" + sfx]).origin
		var bent := Vector3(side * (0.1 + 0.05 * open), 0.075, hip_j.z + 0.44 - 0.05 * open)
		var raised := hip_j + Vector3(side * 0.1, 0.86, 0.5).normalized() * (l1 + l2) * 0.97
		var ankle := bent.lerp(raised, _ease(lift))
		var pole := Vector3(side * (0.25 + 0.9 * open * (1.0 - lift)), 1.0, 0.35).normalized()
		var knee: Vector3 = _two_bone(hip_j, ankle, l1, l2, pole)[0]
		rig.kneel(sfx, knee, ankle, lerpf(deg_to_rad(-12.0), deg_to_rad(25.0), lift))

	# Rechte Hand stützt hinten auf dem Boden, der linke Arm tanzt
	var sh := rig.global(rig.index["upperarm_r"]).origin
	var lu := (rig.grest[rig.index["lowerarm_r"]].origin - rig.grest[rig.index["upperarm_r"]].origin).length()
	var lf := (rig.grest[rig.index["hand_r"]].origin - rig.grest[rig.index["lowerarm_r"]].origin).length()
	var wrist := Vector3(-0.24, 0.05, hip.z - 0.3)
	var elbow: Vector3 = _two_bone(sh, wrist, lu, lf, Vector3(-0.6, 0.0, -0.8).normalized())[0]
	rig.rotate_model("clavicle_r", Basis(Vector3.BACK, deg_to_rad(8.0)))
	rig.limb("upperarm_r", "lowerarm_r", elbow, wrist)
	_arm(rig, 1.0, clampf(0.55 + 0.45 * sin(u * 2.0 + 0.6), 0.0, 1.0), phi)


const SIT_HIP_Y := 0.115      # Hüftgelenke beim Sitzen auf dem Boden (Modellmaß)


## Zweigelenk-Lösung: [Mittelgelenk, Endpunkt] für Wurzel root, Ziel target, Längen l1/l2, Beugung Richtung pole.
static func _two_bone(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var to := target - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.0005)
	var dir := to.normalized()
	var a := (l1 * l1 + dist * dist - l2 * l2) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	return [root + dir * a + bend * h, root + dir * dist]


## Rechenhilfe für EIN Bild der Animation: lokale Transformationen je Knochen, Ruhelage, Vorwärtskinematik.
class _Rig:
	var names: PackedStringArray
	var parents: PackedInt32Array
	var rests: Array[Transform3D]
	var grest: Array[Transform3D] = []
	var local: Array[Transform3D] = []
	var index := {}

	func _init(p_names: PackedStringArray, p_parents: PackedInt32Array, p_rests: Array[Transform3D]) -> void:
		names = p_names
		parents = p_parents
		rests = p_rests
		for i in names.size():
			index[names[i]] = i
			var g: Transform3D = rests[i]
			if parents[i] >= 0:
				g = grest[parents[i]] * rests[i]
			grest.append(g)
		reset()

	func reset() -> void:
		local = rests.duplicate()

	func has(bone: String) -> bool:
		return index.has(bone)

	func global(i: int) -> Transform3D:
		var g: Transform3D = local[i]
		var p := parents[i]
		while p >= 0:
			g = local[p] * g
			p = parents[p]
		return g

	func local_rotation(bone: String) -> Quaternion:
		return local[index[bone]].basis.orthonormalized().get_rotation_quaternion()

	func local_origin(bone: String) -> Vector3:
		return local[index[bone]].origin

	## Drehung im Modellraum um das eigene Gelenk, relativ zur Ruhelage und zum (bewegten) Elternknochen.
	func rotate_model(bone: String, r: Basis) -> void:
		if not index.has(bone):
			return
		var i: int = index[bone]
		var g := grest[i].basis.orthonormalized()
		_set_basis(i, rests[i].basis * (g.inverse() * r * g))

	## Verschiebung im Modellraum (Eltern in Ruhelage gedacht – nur für das Becken).
	func translate_model(bone: String, offset: Vector3) -> void:
		var i: int = index[bone]
		var p := parents[i]
		var pb := grest[p].basis.orthonormalized() if p >= 0 else Basis()
		var tr: Transform3D = local[i]
		tr.origin = rests[i].origin + pb.inverse() * offset
		local[i] = tr

	## Drehung des Brustkorbs gegenüber der Ruhelage (für Armziele im Brustraum).
	func chest_delta() -> Basis:
		var i: int = index["spine_03"]
		return global(i).basis.orthonormalized() * grest[i].basis.orthonormalized().inverse()

	## Knochen so drehen, dass er (zum Kindgelenk hin) in Richtung dir zeigt, dann um seine Achse verdrehen.
	func aim(bone: String, child: String, dir: Vector3, twist: float) -> void:
		if not index.has(bone) or not index.has(child):
			return
		var i: int = index[bone]
		var parent_g := global(parents[i])
		var cur := parent_g * Transform3D(rests[i].basis, local[i].origin)
		var cur_dir := (cur.basis * rests[index[child]].origin).normalized()
		var want := dir.normalized()
		var q := Quaternion(cur_dir, want) if cur_dir.dot(want) > -0.999 else Quaternion(Vector3.FORWARD, PI)
		var new_basis := Basis(want, twist) * Basis(q) * cur.basis
		_set_basis(i, parent_g.basis.orthonormalized().inverse() * new_basis)

	## Beugen um die Scharnierachse der Ruhelage (quer zum Knochen, Beugung nach vorn).
	func hinge(bone: String, child: String, angle: float) -> void:
		if not index.has(bone) or not index.has(child):
			return
		var i: int = index[bone]
		var d := (grest[index[child]].origin - grest[i].origin).normalized()
		var axis := d.cross(Vector3.BACK)
		if axis.length() < 0.01:
			return
		rotate_model(bone, Basis(axis.normalized(), angle))

	## Finger einrollen: jedes Glied um die Achse, um die der Finger in Ruhe schon leicht gekrümmt ist.
	func curl(finger: String, sfx: String, angle: float) -> void:
		var bones := [finger + "_01" + sfx, finger + "_02" + sfx, finger + "_03" + sfx]
		for b: String in bones:
			if not index.has(b):
				return
		var p0 := grest[index[bones[0]]].origin
		var p1 := grest[index[bones[1]]].origin
		var p2 := grest[index[bones[2]]].origin
		var axis := (p1 - p0).cross(p2 - p1)
		if axis.length() < 1e-7:
			return
		for b: String in bones:
			rotate_model(b, Basis(axis.normalized(), angle))

	## Arm (Ober- und Unterarm) auf Ellbogen- und Handgelenk-Ziel richten; Bezugsachse Z (die Ruhe-Arme liegen in der
	## Frontalebene, die Ziele hinten unten – nie parallel zu Z). Die Hand folgt dem Unterarm.
	func limb(upper: String, lower: String, joint: Vector3, end: Vector3) -> void:
		var iu: int = index[upper]
		var il: int = index[lower]
		var ie: int = index["hand" + upper.substr(upper.length() - 2)]
		var lu := (grest[il].origin - grest[iu].origin).length()
		var root := global(iu).origin
		var up_dir := (joint - root).normalized()
		var real_joint := root + up_dir * lu
		var r1 := _frame(up_dir, Vector3.BACK) * _frame((grest[il].origin - grest[iu].origin).normalized(), Vector3.BACK).inverse()
		var upper_new := r1 * grest[iu].basis.orthonormalized()
		_set_basis(iu, global(parents[iu]).basis.orthonormalized().inverse() * upper_new)
		var r2 := _frame((end - real_joint).normalized(), Vector3.BACK) \
			* _frame((grest[ie].origin - grest[il].origin).normalized(), Vector3.BACK).inverse()
		var lower_new := r2 * grest[il].basis.orthonormalized()
		_set_basis(il, upper_new.inverse() * lower_new)
		_set_basis(ie, lower_new.inverse() * (r2 * grest[ie].basis.orthonormalized()))

	## KNIEN: Oberschenkel von der Hüfte zum Knie-Ziel, Unterschenkel vom (tatsächlichen) Knie zum Fußgelenk-Ziel. Die
	## Bezugsachse der Rahmen ist die Querachse X (Kniescharnier) – mit einem Pol nach vorn würde der waagerechte
	## Oberschenkel beim Fersensitz parallel zum Pol und der Rahmen kippte. Der Fuß folgt dem Unterschenkel und wird um
	## extra gestreckt (Fußrücken flach am Boden).
	func kneel(sfx: String, knee: Vector3, ankle: Vector3, extra: float) -> void:
		var it: int = index["thigh" + sfx]
		var ic: int = index["calf" + sfx]
		var iff: int = index["foot" + sfx]
		var l1 := (grest[ic].origin - grest[it].origin).length()
		var hip := global(it).origin
		var thigh_dir := (knee - hip).normalized()
		var real_knee := hip + thigh_dir * l1
		var rest_thigh_dir := (grest[ic].origin - grest[it].origin).normalized()
		var r1 := _frame(thigh_dir, Vector3.RIGHT) * _frame(rest_thigh_dir, Vector3.RIGHT).inverse()
		var thigh_new := r1 * grest[it].basis.orthonormalized()
		_set_basis(it, global(parents[it]).basis.orthonormalized().inverse() * thigh_new)
		var rest_calf_dir := (grest[iff].origin - grest[ic].origin).normalized()
		var r2 := _frame((ankle - real_knee).normalized(), Vector3.RIGHT) * _frame(rest_calf_dir, Vector3.RIGHT).inverse()
		var calf_new := r2 * grest[ic].basis.orthonormalized()
		_set_basis(ic, thigh_new.inverse() * calf_new)
		var foot_new := r2 * Basis(Vector3.RIGHT, extra) * grest[iff].basis.orthonormalized()
		_set_basis(iff, calf_new.inverse() * foot_new)

	## Zweigelenk-IK für ein Bein: Fußgelenk-Ziel = Ruhelage + lift (Modellraum), Knie zeigt Richtung pole, Fuß um
	## extra zusätzlich gestreckt (Ferse hoch).
	func leg(sfx: String, lift: Vector3, pole: Vector3, extra: float) -> void:
		var it: int = index["thigh" + sfx]
		var ic: int = index["calf" + sfx]
		var iff: int = index["foot" + sfx]
		var l1 := (grest[ic].origin - grest[it].origin).length()
		var l2 := (grest[iff].origin - grest[ic].origin).length()
		var thigh_g := global(it)
		var hip := thigh_g.origin
		var target := grest[iff].origin + lift
		var to := target - hip
		var dist := clampf(to.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.0005)
		var dir := to.normalized()
		var a := (l1 * l1 + dist * dist - l2 * l2) / (2.0 * dist)
		var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
		var bend := (pole - dir * pole.dot(dir)).normalized()
		var knee := hip + dir * a + bend * h
		var ankle := hip + dir * dist
		# Oberschenkel
		var rest_thigh_dir := (grest[ic].origin - grest[it].origin).normalized()
		var r1 := _frame(knee - hip, pole) * _frame(rest_thigh_dir, pole).inverse()
		var thigh_new := r1 * grest[it].basis.orthonormalized()
		var pelvis_g := global(parents[it])
		_set_basis(it, pelvis_g.basis.orthonormalized().inverse() * thigh_new)
		# Unterschenkel
		var rest_calf_dir := (grest[iff].origin - grest[ic].origin).normalized()
		var r2 := _frame(ankle - knee, pole) * _frame(rest_calf_dir, pole).inverse()
		var calf_new := r2 * grest[ic].basis.orthonormalized()
		_set_basis(ic, thigh_new.inverse() * calf_new)
		# Fuß: steht wie in der Ruhe, nur gestreckt
		var foot_new := Basis(Vector3.RIGHT, extra) * grest[iff].basis.orthonormalized()
		_set_basis(iff, calf_new.inverse() * foot_new)

	func _set_basis(i: int, b: Basis) -> void:
		var tr: Transform3D = local[i]
		tr.basis = b
		local[i] = tr

	static func _frame(u: Vector3, p: Vector3) -> Basis:
		var x := u.normalized()
		var y := (p - x * p.dot(x)).normalized()
		return Basis(x, y, x.cross(y))
