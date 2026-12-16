extends Node
## wanted_posters.gd – Fahndungsbilder: Sobald ein Agent GESUCHT wird (notoriety.gd), zeigen die Himmels-Werbungen
## über den Kreuzungen (Gruppe "sky_ads") und der Fahndungsschirm der Polizeizentrale (Gruppe "wanted_screens") sein
## Fahndungsplakat: ein Live-Kamerabild seines Gesichts, „GESUCHT“, Agentennummer, Hex-Kennung, Stufe und Kopfgeld.
## Mehrere gesuchte Agenten wechseln sich auf den Tafeln ab. Fällt die Stufe wieder, laufen die Werbungen weiter.
## NUR diese: Früher schalteten auch alle Fassaden-, Dach- und Riesenwände um (Gruppe "ad_screens") – dann war die
## ganze Stadt ein Fahndungsplakat und alle Werbebilder weg. Wunsch (26.09.): "Es reicht nur die Kreuzungen".
##
## Aufbau je Agent: SubViewport mit Kamera vor dem Gesicht (teilt die 3D-Welt, eigenes helles Environment)
## -> 2D-SubViewport mit dem Plakat -> ShaderMaterial wanted_screen.gdshader auf den Bildschirmen.

const Notoriety = preload("res://scripts/combat/notoriety.gd")
const Names = preload("res://scripts/data/names.gd")
const SCREEN_SHADER = preload("res://shaders/wanted_screen.gdshader")

const WANTED_STAGE := 2
const PORTRAIT_SIZE := Vector2i(56, 68)
const POSTER_SIZE := Vector2i(192, 128)   # 3:2 wie die Werbevideos
const PORTRAIT_INTERVAL := 0.2            # so oft wird das Kamerabild erneuert
const CYCLE_TIME := 6.0                   # mehrere Gesuchte: so lange zeigt eine Tafel dasselbe Plakat
const COL_RED := Color(1.0, 0.12, 0.15)
const COL_BG := Color(0.07, 0.01, 0.03)

class Poster:
	var agent
	var portrait: SubViewport
	var camera: Camera3D
	var sheet: SubViewport
	var material: ShaderMaterial
	var title: Label
	var stage_label: Label
	var bounty_label: Label
	var timer := 0.0

var _squad
var _notoriety
var _posters: Array[Poster] = []
var _originals := {}   # MeshInstance3D -> ursprüngliches Material
var _cycle := 0.0
var _slot := 0
var _environment: Environment


func _init() -> void:
	name = "WantedPosters"


func setup(squad, notoriety) -> void:
	_squad = squad
	_notoriety = notoriety
	notoriety.stage_changed.connect(_on_stage_changed)
	# Porträt-Kamera: hell und ohne Nebel, damit das Gesicht auch nachts erkennbar ist
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color(0.15, 0.02, 0.05)
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(1.0, 0.92, 0.85)
	_environment.ambient_light_energy = 1.6
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC


func _exit_tree() -> void:
	_restore_all()


## Ist gerade ein Fahndungsplakat für diesen Agenten aktiv?
func is_wanted(agent) -> bool:
	return _find(agent) != null


func _on_stage_changed(agent, stage: int) -> void:
	var poster := _find(agent)
	if stage >= WANTED_STAGE and poster == null:
		_posters.append(_create(agent))
		_apply()
	elif stage < WANTED_STAGE and poster != null:
		_posters.erase(poster)
		poster.portrait.queue_free()
		poster.sheet.queue_free()
		_apply()
	if poster != null or stage >= WANTED_STAGE:
		_update_texts()


func _find(agent) -> Poster:
	for poster in _posters:
		if poster.agent == agent:
			return poster
	return null


func _process(delta: float) -> void:
	if _posters.is_empty():
		return
	for poster in _posters:
		poster.timer -= delta
		if poster.timer <= 0.0:
			poster.timer = PORTRAIT_INTERVAL
			_aim_portrait(poster)
			poster.portrait.render_target_update_mode = SubViewport.UPDATE_ONCE
		# „GESUCHT“ blinkt
		poster.title.modulate.a = 1.0 if fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.55 else 0.35
		poster.bounty_label.text = "BOUNTY  ¥ %s" % _bounty(poster.agent)
	if _posters.size() > 1:
		_cycle += delta
		if _cycle >= CYCLE_TIME:
			_cycle = 0.0
			_slot += 1
			_apply()


# ==============================================================================
#  PLAKAT BAUEN
# ==============================================================================

func _create(agent) -> Poster:
	var poster := Poster.new()
	poster.agent = agent

	# Live-Porträt: Kamera vor dem Gesicht, rendert nur bei Bedarf (UPDATE_ONCE)
	poster.portrait = SubViewport.new()
	poster.portrait.name = "WantedPortrait_%d" % agent.number
	poster.portrait.size = PORTRAIT_SIZE
	poster.portrait.render_target_update_mode = SubViewport.UPDATE_ONCE
	poster.portrait.positional_shadow_atlas_size = 0
	add_child(poster.portrait)
	# teilt die 3D-Welt der Stadt (SubViewports erben sie vom übergeordneten Viewport)
	poster.camera = Camera3D.new()
	poster.camera.fov = 32.0
	poster.camera.near = 0.05
	poster.camera.far = 12.0
	poster.camera.environment = _environment
	poster.portrait.add_child(poster.camera)
	poster.camera.current = true
	_aim_portrait(poster)

	# Plakat (2D)
	poster.sheet = SubViewport.new()
	poster.sheet.name = "WantedSheet_%d" % agent.number
	poster.sheet.size = POSTER_SIZE
	poster.sheet.disable_3d = true
	poster.sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	poster.sheet.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(poster.sheet)
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.size = Vector2(POSTER_SIZE)
	poster.sheet.add_child(bg)
	# Warnbalken oben und unten
	for y: float in [0.0, POSTER_SIZE.y - 6.0]:
		var bar := ColorRect.new()
		bar.color = COL_RED
		bar.position = Vector2(0.0, y)
		bar.size = Vector2(POSTER_SIZE.x, 6.0)
		poster.sheet.add_child(bar)
	var frame := ColorRect.new()
	frame.color = COL_RED
	frame.position = Vector2(8.0, 14.0)
	frame.size = Vector2(PORTRAIT_SIZE) + Vector2(4.0, 4.0)
	poster.sheet.add_child(frame)
	var face := TextureRect.new()
	face.texture = poster.portrait.get_texture()
	face.position = frame.position + Vector2(2.0, 2.0)
	face.size = Vector2(PORTRAIT_SIZE)
	face.stretch_mode = TextureRect.STRETCH_SCALE
	poster.sheet.add_child(face)
	var x := frame.position.x + frame.size.x + 8.0
	poster.title = _label(poster.sheet, "WANTED", Vector2(x, 10.0), 22, COL_RED)
	_label(poster.sheet, "AGENT %d" % agent.number, Vector2(x, 38.0), 14, Color.WHITE)
	# Keine Namen in dieser Zukunft: gesucht wird die Hex-Kennung (dieselbe wie im Info-Kasten)
	_label(poster.sheet, "ID " + Names.agent_id(agent.number), Vector2(x, 56.0), 9, Color(0.8, 0.8, 0.9))
	poster.stage_label = _label(poster.sheet, "", Vector2(x, 70.0), 9, Color(1.0, 0.6, 0.2))
	poster.bounty_label = _label(poster.sheet, "", Vector2(x, 84.0), 9, Color(1.0, 0.9, 0.3))
	_label(poster.sheet, "TIPS TO THE POLICE", Vector2(8.0, 98.0), 9, Color(0.75, 0.75, 0.85))
	_label(poster.sheet, "ARMED · DANGEROUS", Vector2(8.0, 108.0), 9, COL_RED)

	poster.material = ShaderMaterial.new()
	poster.material.shader = SCREEN_SHADER
	poster.material.set_shader_parameter("poster", poster.sheet.get_texture())
	return poster


static func _label(parent: Node, text: String, pos: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label


## Kamera frontal vor das Gesicht des Agenten setzen.
func _aim_portrait(poster: Poster) -> void:
	var agent = poster.agent
	if not is_instance_valid(agent):
		return
	var head: Node3D = agent.rig.get("head") if not agent.rig.is_empty() else null
	if head != null and head.global_position.distance_to(agent.global_position) > 2.5:
		head = null  # abgetrennter Kopf (gore.gd): dann eben die Stelle, wo er wäre
	var face: Vector3 = head.global_position + Vector3.UP * 0.12 if head != null else agent.global_position + Vector3.UP * 1.65
	var forward: Vector3 = -agent.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = Vector3.FORWARD
	var eye := face + forward.normalized() * 1.1 + Vector3.UP * 0.08
	poster.camera.look_at_from_position(eye, face, Vector3.UP)


func _update_texts() -> void:
	for poster in _posters:
		var stage: int = _notoriety.stage(poster.agent)
		poster.stage_label.text = "LEVEL: " + Notoriety.stage_name(stage)
		poster.material.set_shader_parameter("alarm", 1.0 if stage >= 3 else 0.0)


func _bounty(agent) -> String:
	var amount := 50000 + roundi(_notoriety.level(agent)) * 2500
	return str(amount).insert(str(amount).length() - 3, ",")


# ==============================================================================
#  BILDSCHIRME UMSCHALTEN
# ==============================================================================

func _screens() -> Array:
	var result: Array = []
	result.append_array(get_tree().get_nodes_in_group("sky_ads"))
	result.append_array(get_tree().get_nodes_in_group("wanted_screens"))
	return result


## Die Fahndungs-Tafeln auf die Plakate umschalten (reihum verteilt) bzw. zurück auf die Werbung.
func _apply() -> void:
	if _posters.is_empty():
		_restore_all()
		return
	var index := 0
	for screen in _screens():
		if not (screen is MeshInstance3D) or not is_instance_valid(screen):
			continue
		if not _originals.has(screen):
			_originals[screen] = screen.material_override
			var quad := screen.mesh as QuadMesh
			if quad != null:
				screen.set_instance_shader_parameter("screen_aspect", quad.size.x / maxf(quad.size.y, 0.01))
		var poster: Poster = _posters[(index + _slot) % _posters.size()]
		screen.material_override = poster.material
		index += 1


func _restore_all() -> void:
	for screen in _originals.keys():
		if is_instance_valid(screen):
			screen.material_override = _originals[screen]
	_originals.clear()
