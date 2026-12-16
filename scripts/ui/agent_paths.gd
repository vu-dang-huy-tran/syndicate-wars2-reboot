extends Node3D
## agent_paths.gd – Zeigt für jeden laufenden Agenten die Wegstrecke zum Zielpunkt: eine leuchtende
## Strichlinie am Boden entlang des berechneten NavMesh-Pfads, mit Punkten an den Knicken und am Ziel.
## Die Linie beginnt immer beim Agenten, wird also beim Laufen kürzer. Ausgewählte Agenten leuchten heller.
## Ausblendbar: SETTINGS → HUD → AGENT PATHS (graphics_settings.gd, Ziel „static“ wie COMBAT BOXES). Der Zielring des
## Klicks (target_marker.gd) gehört nicht dazu – er bestätigt den Befehl, die Linie zeigt nur den Weg.

## Wegelinien zeigen? Aus: Die Linien werden nicht mehr gebaut (auch keine Bodenstrahlen), vorhandene sofort geleert.
static var lines_enabled := true

const Config = preload("res://scripts/config.gd")
const Squad = preload("res://scripts/characters/squad.gd")
const SHADER := preload("res://shaders/path_line.gdshader")

## Breite der Strichlinie in Metern. Bewusst schmal: Das Bild wird in halber Auflösung gerendert und
## hochskaliert, ein 12-cm-Strich wurde dadurch zum Balken quer über die Straße.
const LINE_WIDTH := 0.055
const CORNER_SIZE := 0.14
const TARGET_SIZE := 0.32
const GROUND_OFFSET := 0.06
## GEHEN ODER RENNEN (Nutzer 2026-10-04: „anhand der Laufline farblich zeigen, ob man geht oder rennt“): Gehen = das ruhige
## Cyan wie bisher, Rennen = glühendes Orange (additive Mischung, bleibt auf dunklem Asphalt gut lesbar). Der Übergang folgt
## agent.gait – der Doppelklick (3 → 6 m/s in ~0,12 s) blendet die Farbe mit, statt zu springen.
const COLOR := Color(0.3, 0.95, 1.0)
const COLOR_RUN := Color(1.0, 0.52, 0.12)
const SELECTED_STRENGTH := 1.0
const IDLE_STRENGTH := 0.45

var _squad: Squad
var _meshes: Array[ImmediateMesh] = []


func _init() -> void:
	name = "AgentPaths"


func setup(squad: Squad) -> void:
	_squad = squad
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = Material.RENDER_PRIORITY_MAX  # auch in Röntgen/Infrarot über dem Bild
	for agent in squad.agents:
		var mesh := ImmediateMesh.new()
		var instance := MeshInstance3D.new()
		instance.name = "Path_%d" % agent.number
		instance.top_level = true  # Eckpunkte in Weltkoordinaten
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		instance.extra_cull_margin = 200.0
		add_child(instance)
		_meshes.append(mesh)


func _process(_delta: float) -> void:
	if _squad == null:
		return
	for i in _squad.agents.size():
		var agent = _squad.agents[i]
		var mesh := _meshes[i]
		mesh.clear_surfaces()
		if not lines_enabled:
			continue
		# Insassen eines Autos zeichnen keine Wegstrecke (sonst zieht sich die Linie vom Wagen quer durch die Stadt)
		if not agent.is_alive() or agent.is_down or agent.in_vehicle != null or agent.nav_agent.is_navigation_finished():
			continue
		var points := _remaining_path(agent)
		if points.size() < 2:
			continue
		var color := _gait_color(agent)
		color.a = SELECTED_STRENGTH if agent.selected else IDLE_STRENGTH
		_draw_path(mesh, points, color)


## Farbe der Linie nach dem Tempo des Agenten: 0 = Gehtempo (agent.walk_gait), 1 = Rennen. Wer nicht rennen darf (stark
## verletzt, agent.can_run) geht, auch wenn sein Befehl ein Renn-Befehl ist – dasselbe zeigt das Zielsymbol (main._show_walk_target).
func _gait_color(agent) -> Color:
	if not agent.can_run():
		return COLOR
	var run := clampf(inverse_lerp(agent.walk_gait(), 1.0, agent.gait), 0.0, 1.0)
	return COLOR.lerp(COLOR_RUN, run)


## Restlicher Pfad: Position des Agenten, dann alle noch nicht erreichten Pfadpunkte – auf den Boden gelegt.
func _remaining_path(agent) -> PackedVector3Array:
	var path: PackedVector3Array = agent.nav_agent.get_current_navigation_path()
	var index: int = agent.nav_agent.get_current_navigation_path_index()
	var result := PackedVector3Array([agent.global_position])
	for k in range(index, path.size()):
		result.append(path[k])
	var space := get_world_3d().direct_space_state
	for k in result.size():
		result[k] = _on_ground(space, result[k])
	return result


static func _on_ground(space: PhysicsDirectSpaceState3D, point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.0, point + Vector3.DOWN * 2.0, Config.LAYER_GROUND)
	var hit := space.intersect_ray(query)
	var ground: Vector3 = hit["position"] if not hit.is_empty() else point
	return ground + Vector3.UP * GROUND_OFFSET


func _draw_path(mesh: ImmediateMesh, points: PackedVector3Array, color: Color) -> void:
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Strichmuster vom Ziel aus gezählt, damit die Striche beim Laufen nicht springen
	var total := 0.0
	for k in range(1, points.size()):
		total += points[k - 1].distance_to(points[k])
	var remaining := total
	for k in range(1, points.size()):
		var a := points[k - 1]
		var b := points[k]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var across := (b - a).cross(Vector3.UP).normalized() * LINE_WIDTH * 0.5
		var v_a := -remaining
		var v_b := -(remaining - length)
		_vertex(mesh, a - across, Vector2(0.0, v_a), color)
		_vertex(mesh, b - across, Vector2(0.0, v_b), color)
		_vertex(mesh, b + across, Vector2(1.0, v_b), color)
		_vertex(mesh, a - across, Vector2(0.0, v_a), color)
		_vertex(mesh, b + across, Vector2(1.0, v_b), color)
		_vertex(mesh, a + across, Vector2(1.0, v_a), color)
		remaining -= length
		if k < points.size() - 1:
			_dot(mesh, b, CORNER_SIZE, color)
	_dot(mesh, points[points.size() - 1], TARGET_SIZE, color)
	mesh.surface_end()


## Runder Punkt flach am Boden (COLOR.a negativ = Punkt-Form im Shader).
func _dot(mesh: ImmediateMesh, center: Vector3, size: float, color: Color) -> void:
	var dot_color := Color(color.r, color.g, color.b, -color.a)
	var h := size * 0.5
	var corners := [center + Vector3(-h, 0.0, -h), center + Vector3(h, 0.0, -h), center + Vector3(h, 0.0, h), center + Vector3(-h, 0.0, h)]
	var uvs := [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		_vertex(mesh, corners[k], uvs[k], dot_color)


static func _vertex(mesh: ImmediateMesh, pos: Vector3, uv: Vector2, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_set_uv(uv)
	mesh.surface_add_vertex(pos)
