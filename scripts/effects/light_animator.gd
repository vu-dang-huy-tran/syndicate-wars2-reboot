extends Node
## light_animator.gd – Lässt registrierte Lichter blinken (Warnlichter) oder flackern (kaputte Reklamen).
## In der großen Stadt sind das tausende Einträge; pro Frame werden nur die in Kameranähe bearbeitet. Feste
## Einträge liegen dafür in Zellen (ein Block), bewegliche (Schulterlampen der Polizei) laufen immer mit.
## Flackern wird nur jeden dritten Frame gewürfelt, und light_energy nur geschrieben, wenn es sich ändert –
## jede Änderung kostet den Renderer etwas.

const Config = preload("res://scripts/config.gd")

const BLINK_PERIOD := 2.0
const BLINK_ON_TIME := 0.15
const FLICKER_CHANCE := 0.15      # Wahrscheinlichkeit je Flacker-Tick (alle 3 Frames) für einen Aussetzer
const FLICKER_EVERY := 3          # Blinken und Flackern laufen versetzt nur jeden dritten Frame
const NEAR_RANGE := 140.0         # nur Einträge so nah an der Kamera werden bewegt (weiter sieht man nie)
const CELL := Config.BLOCK_SPACING

## Kamera für die Nähe-Prüfung; ohne Kamera wird alles bearbeitet (Tests)
var camera: Camera3D

var _cells := {}                        # Vector2i -> {"blink": [], "flick": []}
var _dynamic_blinkers: Array[Dictionary] = []   # {mesh, light, offset} an Figuren
var _rng := RandomNumberGenerator.new()
var _frame := 0


func _init() -> void:
	name = "LightAnimator"
	_rng.randomize()


## Mesh (und optional Licht) kurz aufleuchten lassen, versetzt um offset Sekunden.
## dynamic = true für Einträge an beweglichen Figuren/Autos (immer bearbeitet).
func add_blink(mesh: Node3D, light: Node3D, offset: float, dynamic := false) -> void:
	var entry := {"mesh": mesh, "light": light, "offset": offset}
	if light != null:
		light.set_meta("blink", true)  # die Lichtverwaltung (light_culler.gd) lässt Blinklichter in Ruhe
	if dynamic:
		_dynamic_blinkers.append(entry)
	else:
		_cell_for(mesh)["blink"].append(entry)


## Licht gelegentlich aussetzen lassen und danach zur Ursprungshelligkeit zurückkehren.
func add_flicker(light: Light3D) -> void:
	_cell_for(light)["flick"].append({"light": light, "energy": light.light_energy})


func _cell_for(node: Node3D) -> Dictionary:
	# Beim Bau hängen die Knoten oft noch nicht im Baum -> Position über die Elternkette aufsummieren
	var pos := _tree_position(node)
	var key := Vector2i(roundi(pos.x / CELL), roundi(pos.z / CELL))
	var cell: Dictionary = _cells.get(key, {})
	if cell.is_empty():
		cell = {"center": Vector2(key.x * CELL, key.y * CELL), "blink": [], "flick": [], "active": false}
		_cells[key] = cell
	return cell


static func _tree_position(node: Node3D) -> Vector3:
	if node.is_inside_tree():
		return node.global_position
	var pos := Vector3.ZERO
	var current: Node = node
	while current is Node3D:
		pos = (current as Node3D).transform * pos
		current = current.get_parent()
	return pos


func _process(_delta: float) -> void:
	_frame += 1
	var t := Time.get_ticks_msec() / 1000.0
	var flicker_now := _frame % FLICKER_EVERY == 0
	var blink_now := _frame % FLICKER_EVERY == 1
	_blink(_dynamic_blinkers, t)
	if not flicker_now and not blink_now:
		return
	var cam := Vector2.ZERO
	var reach := INF
	if camera != null:
		cam = Vector2(camera.global_position.x, camera.global_position.z)
		reach = NEAR_RANGE + CELL
	for cell in _cells.values():
		if cam.distance_to(cell["center"]) > reach:
			if cell["active"]:
				cell["active"] = false
				_blink(cell["blink"], -1.0)  # außer Reichweite: alle Blinklichter aus
			continue
		cell["active"] = true
		if blink_now:
			_blink(cell["blink"], t)
		else:
			_flicker(cell["flick"])


func _blink(entries: Array, t: float) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		# Lichter an Figuren/Autos verschwinden, wenn diese entfernt werden
		if not is_instance_valid(entry["mesh"]) or (entry["light"] != null and not is_instance_valid(entry["light"])):
			entries.remove_at(i)
			continue
		var mesh := entry["mesh"] as Node3D
		# Abschaltbare Blinker (Blaulicht der Polizei): Meta "blink_enabled" = false -> dunkel und in Ruhe lassen
		if mesh.has_meta("blink_enabled") and not bool(mesh.get_meta("blink_enabled")):
			if mesh.visible:
				mesh.visible = false
				if entry["light"] != null:
					(entry["light"] as Node3D).visible = false
			continue
		var on := t >= 0.0 and fmod(t + float(entry["offset"]), BLINK_PERIOD) < BLINK_ON_TIME
		if mesh.visible != on:
			mesh.visible = on
			if entry["light"] != null:
				(entry["light"] as Node3D).visible = on


func _flicker(entries: Array) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		if not is_instance_valid(entry["light"]):
			entries.remove_at(i)
			continue
		var light: Light3D = entry["light"]
		if not light.visible:
			continue  # ausgeschaltet (light_culler.gd)
		var energy: float = entry["energy"]
		if _rng.randf() < FLICKER_CHANCE:
			light.light_energy = energy * _rng.randf_range(0.0, 1.2)
		elif absf(light.light_energy - energy) > 0.02:
			light.light_energy = lerpf(light.light_energy, energy, 0.5)
