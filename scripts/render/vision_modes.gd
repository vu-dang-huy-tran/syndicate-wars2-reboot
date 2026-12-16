extends Node
## vision_modes.gd – Sichtmodi der Agenten:
##   Röntgen:     alle Gebäude als feine Umrisse, Bild cyan-monochrom, Lebewesen und Autos leuchten hell
##   Sichtkegel:  (Taste I, Nutzer 2026-10-11: „mach mir den sichtkegel sichtbar. das soll das infrarot view ersetzen.“)
##                Das Bild bleibt normal; auf dem Boden erscheinen die Sichtkegel aller Leute in der Nähe
##                (scripts/ui/vision_cones.gd fragt dafür mode == CONES). Die frühere Infrarot-Ansicht gibt es nicht mehr;
##                ihr Zweig im Post-Process (view_mode 2) wird nie mehr gesetzt.
## Im Röntgen bekommen Menschen und Autos eine Wärme-Markierung (material_overlay), die der
## Post-Process-Shader erkennt und einfärbt. Leuchtreklamen sind dadurch nicht fälschlich "heiß".
##
## Umschalten ist animiert: Bildstörung schwillt an, auf dem Höhepunkt wird der Modus getauscht,
## dann klingt die Störung ab und ein Abtastbalken läuft über das Bild. Im Röntgen bleiben leichte
## Dauerstörungen (Scanlines, Rauschen, kurze Aussetzer); die Sichtkegel-Ansicht bleibt ein sauberes Bild.

const Config = preload("res://scripts/config.gd")

signal mode_changed(mode: int)

const NORMAL := 0
const XRAY := 1
const CONES := 2   # ersetzt die Infrarot-Ansicht (gleicher Wert, gleiche Taste I, gleicher Balken in der Säule)

const HEAT_SHADER := preload("res://shaders/heat_marker.gdshader")
const PEOPLE_HEAT := 1.0
const CAR_HEAT := 0.55
const XRAY_OUTLINE := Color(0.3, 0.95, 1.0)
const SWEEP_COLORS := {NORMAL: Color(0.8, 0.8, 1.0), XRAY: Color(0.4, 1.0, 1.0), CONES: Color(1.0, 0.7, 0.25)}

const GLITCH_IN := 0.12        # Sekunden bis zur vollen Störung
const GLITCH_OUT := 0.5        # Sekunden bis die Störung abgeklungen ist
const SWEEP_DURATION := 0.55   # Abtastbalken von oben nach unten
const INTERFERENCE := 0.30      # Stärke der Dauerstörung im Röntgen (die Sichtkegel-Ansicht bleibt ein sauberes Bild)

## Gewählter Modus (wechselt sofort, die Knöpfe folgen ihm)
var mode := NORMAL

var _applied_mode := NORMAL    # tatsächlich dargestellter Modus (wechselt auf dem Höhepunkt der Störung)
var _post: ShaderMaterial
var _interiors
var _squad
var _crowd
var _traffic
var _sfx
var _people_heat := ShaderMaterial.new()
var _car_heat := ShaderMaterial.new()
var _glitch := 0.0
var _tween: Tween
var _marked := {}      # Node -> true: Figuren/Autos, die gerade eine Wärme-Markierung tragen
var _mark_tick := 0.0
const MARK_TICK := 0.3
## Meta am Mesh: Overlay, das beim Zurückschalten auf NORMAL statt null wieder aufgelegt wird (siehe _mark).
## Gesetzt von effects/conversion_fx.gd (dort META_BASE) – beide Namen müssen gleich bleiben.
const BASE_OVERLAY_META := "base_overlay"


func _init() -> void:
	name = "VisionModes"
	_people_heat.shader = HEAT_SHADER
	_people_heat.set_shader_parameter("heat", PEOPLE_HEAT)
	_car_heat.shader = HEAT_SHADER
	_car_heat.set_shader_parameter("heat", CAR_HEAT)


## post_material: Material des Post-Process-Quads (Umrisse/Dithering). sound_effects: für den Umschalt-Sound.
func setup(post_material: ShaderMaterial, interiors, squad, crowd, traffic, sound_effects = null) -> void:
	_post = post_material
	_interiors = interiors
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_sfx = sound_effects


## Modus an/aus: gleicher Modus nochmal = zurück zur Normalansicht.
func toggle(new_mode: int) -> void:
	set_mode(NORMAL if mode == new_mode else new_mode)


func set_mode(new_mode: int) -> void:
	if new_mode == mode:
		return
	mode = new_mode
	mode_changed.emit(mode)
	if _sfx != null:
		_sfx.play(Config.SFX_VISION_SWITCH)
	if _post == null:
		_apply_mode()  # ohne Post-Process keine Animation möglich
		return

	if _tween != null and _tween.is_valid():
		_tween.kill()  # schnelles Umschalten: von der aktuellen Störung aus weiter
	_post.set_shader_parameter("sweep", -1.0)
	_tween = create_tween()
	_tween.tween_method(_set_glitch, _glitch, 1.0, GLITCH_IN * (1.0 - _glitch)).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_apply_mode)
	_tween.tween_method(_set_glitch, 1.0, 0.0, GLITCH_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_method(_set_sweep, 0.0, 1.05, SWEEP_DURATION).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_set_sweep.bind(-1.0))


func _set_glitch(value: float) -> void:
	_glitch = value
	_post.set_shader_parameter("glitch", value)


func _set_sweep(value: float) -> void:
	_post.set_shader_parameter("sweep", value)


## Den gewählten Modus wirklich darstellen: Shader, Gebäude, Wärme-Markierungen.
## SICHTKEGEL färbt nichts um: Für den Post-Process ist das die Normalansicht (view_mode 0, schwarze Umrisse, keine
## Dauerstörung, Priorität wie normal). Nur der Umschalt-Effekt (Störung + Abtastbalken) läuft wie bei jedem Moduswechsel.
func _apply_mode() -> void:
	if mode == _applied_mode:
		return
	var was_xray := _applied_mode == XRAY
	_applied_mode = mode
	if _post != null:
		var xray := mode == XRAY
		_post.set_shader_parameter("view_mode", XRAY if xray else NORMAL)
		_post.set_shader_parameter("outline_color", XRAY_OUTLINE if xray else Color.BLACK)
		_post.set_shader_parameter("interference", INTERFERENCE if xray else 0.0)
		_post.set_shader_parameter("sweep_color", SWEEP_COLORS[mode])
		# Im Röntgen fast zuletzt zeichnen: Durchsichtiges (Regen, Schilder, Hologramme) verschwindet
		# unter dem eingefärbten Bild, nur die Röntgen-Gebäudekanten (Priorität 127) liegen noch darüber
		_post.render_priority = Material.RENDER_PRIORITY_MAX - 1 if xray else Material.RENDER_PRIORITY_MIN
	if was_xray != (mode == XRAY):
		_interiors.set_xray(mode == XRAY)

	_update_marks()


## Wärme-Markierungen nur für wache Figuren und Autos (die übrigen sind weit außerhalb des Bildes) – in der großen
## Stadt wäre das Markieren aller auf einmal ein spürbarer Hänger. Wer aufwacht, wird beim nächsten Tick markiert.
## Nur im Röntgen: Die Sichtkegel-Ansicht ist ein normales Bild, eine Markierung würde dort nur die Overlays belegen.
func _update_marks() -> void:
	if _applied_mode != XRAY:
		for node in _marked.keys():
			if is_instance_valid(node):
				_mark(node, null)
		_marked.clear()
		return
	# Agenten JEDEN Takt neu (vier Stück, kostet nichts): Ein Agent im geklonten Körper (Clone Shield) trägt neue
	# Meshes, die das einmalige Markieren nie erreichte – er stand im Sichtmodus ohne Wärmebild da.
	for agent in _squad.agents:
		_marked[agent] = true
		_mark(agent, _people_heat)
	for person in _crowd.awake:
		# Wer gerade zu Staub zerfällt (Molecular Dissolver), bekommt kein Wärmebild: Das Overlay zeichnete die
		# ganze Figur über die Löcher hinweg (dissolve_fx nimmt es beim Start ab).
		if person.has_meta("dissolving"):
			continue
		# Versenkte Leiche (corpse_haul.gd: ins Wasser geworfen, sinkt durch den Boden): Das Wärmebild zeichnet über alles
		# hinweg – der Tote leuchtete durch Wasser und Platte. Eine schon markierte bekommt ihr Grund-Overlay zurück.
		if person.has_meta("sunk"):
			if _marked.has(person):
				_mark(person, null)
				_marked.erase(person)
			continue
		_mark_once(person, _people_heat)
	for car in _traffic.awake:
		if is_instance_valid(car.node):
			_mark_once(car.node, _car_heat)


func _mark_once(node: Node, overlay: Material) -> void:
	if not _marked.has(node):
		_marked[node] = true
		_mark(node, overlay)


func _process(delta: float) -> void:
	if _applied_mode != XRAY:
		return
	_mark_tick -= delta
	if _mark_tick > 0.0:
		return
	_mark_tick = MARK_TICK
	for node in _marked.keys():
		if not is_instance_valid(node):
			_marked.erase(node)
	_update_marks()


## Wärme-Markierung auf alle schattenwerfenden Meshes legen (Körper, Karosserie) bzw. entfernen.
## Leuchtteile ohne Schatten (Visier, Auswahlring, Scheinwerfer) bleiben unverändert.
## ENTFERNEN HEISST "GRUND-OVERLAY ZURÜCK", NICHT "null": Bekehrte Gefolgsleute tragen auf Rumpf und Kopf eine
## Dauer-Markierung als Overlay (effects/conversion_fx.gd), während der Bekehrung sogar auf allen Teilen. Früher
## löschte jedes Aus- und Einschalten des Röntgens sie für immer. conversion_fx legt deshalb an jedes
## Mesh, dem es ein Overlay gibt, die Meta "base_overlay" – die wird hier wiederhergestellt. Im Sichtmodus selbst
## gewinnt weiterhin die Wärme-Markierung: Der Post-Process erkennt Menschen an ihr.
static func _mark(node: Node, overlay: Material) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			var mesh := child as MeshInstance3D
			if overlay == null and mesh.has_meta(BASE_OVERLAY_META):
				mesh.material_overlay = mesh.get_meta(BASE_OVERLAY_META) as Material
			else:
				mesh.material_overlay = overlay
		_mark(child, overlay)
