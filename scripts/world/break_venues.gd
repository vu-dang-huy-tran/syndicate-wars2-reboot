extends RefCounted
## break_venues.gd – WOHIN MAN IN DER KURZEN PAUSE GEHT: an den Getränkeautomaten (Snack) oder vor die Tür bzw. neben den Posten
## (Zigarette). Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“ Die Mittagspause in der Nudelbar
## steht in noodle_bars.gd, der Zeitplan in breaks.gd, die Haltung in break_poses.gd.
##
## SNACK – snack_near(from, max_dist := 60.0, person := null): der nächste Getränkeautomat (Gruppe "vending_machines": die Automaten
## des Stadtbaus, city_builder._build_street_ads über advertising_builder.vending_machine, und die des Editors, city_edits), der
## noch steht (props.prop_of: umgekippt oder zerschossen = weg), dessen geschätzter Fußweg (Luftlinie · WALK_FACTOR) reicht und
## an dem niemand steht. Platz vor der Front (lokal +Z, SNACK_OUT), Blick zum Automaten. Reserviert wird SOFORT: mit person für
## diese Person (release_snack(person) gibt frei), ohne für SNACK_HOLD_MS – BreakPoses.start(…, "snack", spot) bindet die
## Reservierung dann an die Person (bind_snack). Rückgabe {"pos" (auf dem Gehweg-Netz – das endet gemessen bis 1,2 m vor dem
## Automaten), "stand" (der Platz direkt davor: dorthin rückt BreakPoses das Bild, damit die Hand das Tastenfeld erreicht),
## "facing", "node", "slot" (Ausgabefach, Welt)} oder {}.
## Die freien Karten haben keine Automaten, außer der Editor stellt welche auf – dann gibt es dort eben keinen Snack.
## KOSTEN: Die Automaten liegen in einem Raster (SNACK_CELL, einmal aus der Gruppe gelesen, neu nach SNACK_RESCAN_MS oder bei
## anderer Zahl); der Stehplatz wird beim ersten Vergeben einmal auf das Gehweg-Netz geprüft und gemerkt.
##
## RAUCHEN – smoke_spot(person, entry, home): ein Platz zum Anlehnen, {"pos", "facing", "lean", "wall", "wall_n"} (Welt):
##   - mit Haus (entry, building_interiors.Entry – sein Haus, sein Labor, seine Zentrale): VOR DER TÜR, die home am nächsten liegt,
##     seitlich daneben (SMOKE_DOOR_GAP und weiter, nie vor der Tür), mit dem Rücken an der Fassade. Steht da schon einer, der
##     nächste Platz (SMOKE_SPACING).
##   - ohne Haus (Posten, Hostesse): eine Wand 0,8 bis SMOKE_WALL_REACH m vom Posten (acht Strahlen auf LAYER_BUILDINGS, die Hostesse
##     zuerst nach hinten zur Fassade), sonst ein freier Platz SMOKE_FREE m neben dem Posten mit Blick zurück (lean false).
##   Der Platz wird auf das Netz der Person gezogen (closest_point); "wall"/"wall_n" erlauben BreakPoses, das Bild an die Wand zu
##   lehnen, auch wenn das Netz ein paar Dezimeter davor endet. Merkt sich die Plätze der Raucher bis SMOKE_HOLD_MS (oder bis die
##   Person nicht mehr raucht), damit zwei nicht aufeinander stehen.
## Kein Knoten, kein _process, kein Würfel (Wahl je Person über ihre instance_id).

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
## props.gd (Walker.furniture: Automat noch da?) und building_interiors (Walker.interiors) – beide von main.gd gesetzt, dürfen null sein
const Walker = preload("res://scripts/characters/walker.gd")
## Stehplätze der Nudelbar-Gäste (kein Raucher darauf; noodle_bars.gd lädt diese Datei nicht vor – kein Ring)
const NoodleBars = preload("res://scripts/world/noodle_bars.gd")

const VENDING_GROUP := "vending_machines"
const WALK_FACTOR := 1.3
const SNACK_OUT := 0.375 + 0.6       # Körpermitte vor der Front (halbe Tiefe des Automaten + Abstand)
const SNACK_CELL := 32.0
const SNACK_RESCAN_MS := 10000
const SNACK_HOLD_MS := 90000         # ohne Person reserviert: so lange
const SNACK_SNAP := 0.7

const SMOKE_DOOR_GAP := 1.45         # neben der Türmitte
const SMOKE_PITCH := 0.85
const SMOKE_WALL_OUT := 0.42         # Körpermitte vor der Fassade (das Netz endet meist knapp davor)
const SMOKE_WALL_REACH := 6.0
const SMOKE_FREE := 2.6
const SMOKE_SPACING := 0.85
const SMOKE_HOLD_MS := 120000
const SMOKE_SNAP := 0.8

static var _grid := {}               # Vector2i -> Array[int] (instance_ids der Automaten)
static var _grid_count := -1
static var _grid_at := -SNACK_RESCAN_MS
static var _grid_tree := 0
static var _grid_scene := 0          # current_scene, für die das Raster gilt (siehe _refresh_grid)
static var _stand := {}              # Automat-id -> {"pos", "ok"} (geprüfter Stehplatz)
static var _snack_res := {}          # Automat-id -> {"by": Person-id (0 = noch keine), "until": msec}
static var _smokers := {}            # Person-id -> {"pos": Vector3, "until": msec}


# ==============================================================================
#  SNACK
# ==============================================================================

## Nächster freier Getränkeautomat (siehe Kopf). person (frei): Reservierung gleich auf diese Person.
static func snack_near(from: Vector3, max_dist := 60.0, person = null) -> Dictionary:
	var tree := _tree(person)
	if tree == null:
		return {}
	_refresh_grid(tree)
	var now := Time.get_ticks_msec()
	var reach := ceili(max_dist / WALK_FACTOR / SNACK_CELL)
	var cx := floori(from.x / SNACK_CELL)
	var cz := floori(from.z / SNACK_CELL)
	var candidates: Array = []
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for id: int in _grid.get(Vector2i(cx + dx, cz + dz), []):
				var machine := instance_from_id(id) as Node3D
				if machine == null or not machine.is_inside_tree():
					continue
				var at := machine.global_position
				var distance := Vector2(at.x - from.x, at.z - from.z).length()
				if distance * WALK_FACTOR <= max_dist:
					candidates.append([distance, id])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var pid: int = person.get_instance_id() if person != null and is_instance_valid(person) else 0
	for item: Array in candidates:
		var id: int = item[1]
		var machine := instance_from_id(id) as Node3D
		if not _machine_ok(machine):
			continue
		var res: Dictionary = _snack_res.get(id, {})
		if not res.is_empty() and _reservation_live(res, now) and int(res.get("by", 0)) != pid:
			continue
		var stand := _stand_of(machine, person)
		if not bool(stand.get("ok", false)):
			continue
		if pid != 0:
			release_snack(person)
		_snack_res[id] = {"by": pid, "until": now + SNACK_HOLD_MS}
		var front := (machine.global_transform.basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
		return {"pos": stand["pos"], "facing": -front, "node": machine, "stand": stand["ideal"],
			"slot": machine.global_transform * Vector3(0.0, -0.25, 0.43)}
	return {}


## Reservierung der Person freigeben.
static func release_snack(person) -> void:
	if person == null or not is_instance_valid(person):
		return
	var pid: int = person.get_instance_id()
	for id: int in _snack_res.keys():
		if int((_snack_res[id] as Dictionary).get("by", 0)) == pid:
			_snack_res.erase(id)


## BreakPoses.start(…, "snack", spot): die Reservierung dieses Automaten gehört jetzt der Person (auch wenn snack_near ohne
## Person gefragt wurde).
static func bind_snack(person, machine) -> void:
	if person == null or not is_instance_valid(person) or machine == null or not is_instance_valid(machine):
		return
	_snack_res[(machine as Object).get_instance_id()] = {"by": person.get_instance_id(), "until": Time.get_ticks_msec() + SNACK_HOLD_MS}


## BreakPoses.stop: Bindung lösen (die Reservierung selbst gibt release_snack frei – oder sie läuft ab).
static func unbind_snack(person) -> void:
	if person == null or not is_instance_valid(person):
		return
	var pid: int = person.get_instance_id()
	var now := Time.get_ticks_msec()
	for id: int in _snack_res.keys():
		var res: Dictionary = _snack_res[id]
		if int(res.get("by", 0)) == pid:
			res["until"] = mini(int(res.get("until", now)), now + 5000)


## Wie viele Automaten die Stadt hat (Prüfungen).
static func vending_count(tree: SceneTree) -> int:
	_refresh_grid(tree)
	var n := 0
	for ids: Array in _grid.values():
		n += ids.size()
	return n


static func _reservation_live(res: Dictionary, now: int) -> bool:
	var by := int(res.get("by", 0))
	if by != 0:
		var holder := instance_from_id(by)
		if holder == null or not is_instance_valid(holder) or holder.get("is_dead") == true:
			return false
	return now < int(res.get("until", 0))


## Steht der Automat noch (props.gd kennt ihn und er ist weder umgekippt noch zerstört)?
static func _machine_ok(machine: Node3D) -> bool:
	if machine == null or not is_instance_valid(machine) or not machine.is_inside_tree():
		return false
	var props: Variant = Walker.furniture
	if props == null or not is_instance_valid(props) or not (props as Object).has_method("prop_of"):
		return true
	var prop: Variant = (props as Object).call("prop_of", machine)
	if prop == null:
		return false
	return not bool((prop as Object).get("toppled")) and not bool((prop as Object).get("destroyed"))


## Stehplatz vor dem Automaten, einmal aufs Gehweg-Netz gezogen und gemerkt.
static func _stand_of(machine: Node3D, person) -> Dictionary:
	var id := machine.get_instance_id()
	if _stand.has(id):
		return _stand[id]
	var wanted := machine.global_transform * Vector3(0.0, 0.0, SNACK_OUT)
	wanted.y = machine.global_position.y - 0.95
	var out := {"pos": wanted, "ideal": wanted, "ok": true}
	var nav: Variant = _nav(person)
	if nav != null:
		var p: Vector3 = (nav as Object).call("closest_point", wanted + Vector3.UP * 0.3)
		if p == Vector3.ZERO or Vector2(p.x - wanted.x, p.z - wanted.z).length() > SNACK_SNAP:
			out["ok"] = false
		else:
			out["pos"] = p
	_stand[id] = out
	return out


static func _refresh_grid(tree: SceneTree) -> void:
	var now := Time.get_ticks_msec()
	var machines: Array = []
	var tree_id := tree.get_instance_id()
	# Die Szene zählt mit (Review 2026-10-13): Der SceneTree bleibt über einen Missionswechsel derselbe, und die neue Stadt hat
	# beim selben Seed gleich viele Automaten – das Raster hielte sonst für immer die freigegebenen Automaten der alten Stadt,
	# und es gäbe nach dem ersten Wechsel keinen Snack mehr.
	var scene_id: int = tree.current_scene.get_instance_id() if tree.current_scene != null else 0
	var same: bool = tree_id == _grid_tree and scene_id == _grid_scene
	if same and now - _grid_at < SNACK_RESCAN_MS:
		return
	machines = tree.get_nodes_in_group(VENDING_GROUP)
	if same and machines.size() == _grid_count and not _grid.is_empty():
		_grid_at = now
		return
	_grid.clear()
	_stand.clear()
	_grid_tree = tree_id
	_grid_scene = scene_id
	_grid_count = machines.size()
	_grid_at = now
	for item: Variant in machines:
		var machine := item as Node3D
		if machine == null or not machine.is_inside_tree():
			continue
		var at := machine.global_position
		var key := Vector2i(floori(at.x / SNACK_CELL), floori(at.z / SNACK_CELL))
		if not _grid.has(key):
			_grid[key] = []
		(_grid[key] as Array).append(machine.get_instance_id())


# ==============================================================================
#  RAUCHEN
# ==============================================================================

## Platz zum Rauchen (siehe Kopf). entry darf null sein; home = Posten bzw. Arbeitsplatz (Welt).
static func smoke_spot(person, entry, home: Vector3) -> Dictionary:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return {}
	_purge_smokers()
	var p := person as Node3D
	var from := home if home.is_finite() and home != Vector3.ZERO else p.global_position
	var spot := {}
	if entry != null and is_instance_valid(entry) and ("body" in entry) and is_instance_valid((entry as Object).get("body")):
		spot = _door_smoke(p, entry, from)
	if spot.is_empty():
		spot = _wall_smoke(p, from)
	if spot.is_empty():
		spot = _free_smoke(p, from)
	if not spot.is_empty():
		_smokers[p.get_instance_id()] = {"pos": spot["pos"], "until": Time.get_ticks_msec() + SMOKE_HOLD_MS}
	return spot


## Platz eines Rauchers freigeben (BreakPoses.stop ruft es nicht – er läuft nach SMOKE_HOLD_MS ab; breaks.gd kann früher).
static func release_smoke(person) -> void:
	if person != null and is_instance_valid(person):
		_smokers.erase(person.get_instance_id())


## Vor der Tür seines Hauses, seitlich daneben, Rücken an der Fassade.
static func _door_smoke(person: Node3D, entry, from: Vector3) -> Dictionary:
	var body: Node3D = (entry as Object).get("body")
	var size: Vector3 = (entry as Object).get("size")
	var doors: Array = [{"normal": (entry as Object).get("door_normal"), "offset": float((entry as Object).get("door_offset"))}]
	var extra: Variant = (entry as Object).get("extra_doors")
	if extra is Array:
		doors.append_array(extra)
	var xform := body.global_transform if body.is_inside_tree() else body.transform
	var foot := -size.y / 2.0
	# Tür, die dem Posten/Arbeitsplatz am nächsten liegt
	var best: Dictionary = doors[0]
	var best_d := INF
	for door: Variant in doors:
		if not (door is Dictionary):
			continue
		var n: Vector3 = (door as Dictionary)["normal"]
		var at := xform * (n * MeshFactory.facade_half_extent(size, n) + n.cross(Vector3.UP) * float((door as Dictionary).get("offset", 0.0)))
		var d := Vector2(at.x - from.x, at.z - from.z).length()
		if d < best_d:
			best_d = d
			best = door
	var normal: Vector3 = best["normal"]
	var tangent := normal.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var half_side := MeshFactory.side_half_length(size, normal)
	var door_t := float(best.get("offset", 0.0))
	var first := 1.0 if posmod(person.get_instance_id(), 2) == 0 else -1.0
	var nav: Variant = _nav(person)
	for k in 3:
		for flip in 2:
			var side := first * (1.0 if flip == 0 else -1.0)
			var t := door_t + side * (SMOKE_DOOR_GAP + float(k) * SMOKE_PITCH)
			if absf(t) > half_side - 0.25:
				continue
			var wall := xform * (normal * half_ext + tangent * t + Vector3(0.0, foot, 0.0))
			var wall_n := (xform.basis * normal).normalized()
			var pos := wall + wall_n * SMOKE_WALL_OUT
			if _smoker_near(pos, person):
				continue
			var snapped := _snap(nav, pos, SMOKE_SNAP)
			if not snapped.is_finite() or _smoker_near(snapped, person):
				continue
			return {"pos": snapped, "facing": wall_n, "lean": true, "wall": wall, "wall_n": wall_n}
	return {}


## Eine Wand in der Nähe des Postens (Strahlen), Rücken an die Wand.
static func _wall_smoke(person: Node3D, from: Vector3) -> Dictionary:
	if not person.is_inside_tree():
		return {}
	var space := person.get_world_3d().direct_space_state
	var dirs: Array[Vector3] = []
	var behind: Variant = person.get("home_facing")
	if behind is Vector3 and (behind as Vector3).length() > 0.1:
		var b := -(behind as Vector3)
		dirs.append(Vector3(b.x, 0.0, b.z).normalized())
	var start := float(posmod(person.get_instance_id(), 8))
	for i in 8:
		var a := (start + float(i)) * TAU / 8.0
		dirs.append(Vector3(sin(a), 0.0, cos(a)))
	var origin := from + Vector3.UP * 1.0
	var nav: Variant = _nav(person)
	var best := {}
	var best_d := INF
	for dir in dirs:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * SMOKE_WALL_REACH, Config.LAYER_BUILDINGS)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var at: Vector3 = hit["position"]
		var hn: Vector3 = hit["normal"]
		var flat := Vector3(hn.x, 0.0, hn.z)
		if flat.length() < 0.7:
			continue   # Dach, Schräge
		flat = flat.normalized()
		var d := Vector2(at.x - from.x, at.z - from.z).length()
		if d < 0.8 or d >= best_d:
			continue
		var wall := Vector3(at.x, from.y, at.z)
		var pos := wall + flat * SMOKE_WALL_OUT
		if _smoker_near(pos, person):
			continue
		var snapped := _snap(nav, pos, SMOKE_SNAP)
		if not snapped.is_finite() or _smoker_near(snapped, person):
			continue
		best_d = d
		best = {"pos": snapped, "facing": flat, "lean": true, "wall": wall, "wall_n": flat}
		if not dirs.is_empty() and dir == dirs[0] and behind is Vector3:
			break   # Hostesse: die Fassade hinter ihr ist die richtige
	return best


## Kein Haus, keine Wand: ein Platz SMOKE_FREE neben dem Posten, Blick zurück zum Posten.
static func _free_smoke(person: Node3D, from: Vector3) -> Dictionary:
	var nav: Variant = _nav(person)
	var start := float(posmod(person.get_instance_id(), 6))
	for i in 6:
		var a := (start + float(i)) * TAU / 6.0
		var dir := Vector3(sin(a), 0.0, cos(a))
		var pos := from + dir * SMOKE_FREE
		if _smoker_near(pos, person):
			continue
		var snapped := _snap(nav, pos, SMOKE_SNAP + 0.4)
		if not snapped.is_finite() or _smoker_near(snapped, person):
			continue
		return {"pos": snapped, "facing": -dir, "lean": false}
	return {"pos": person.global_position, "facing": Vector3.ZERO, "lean": false}


static func _smoker_near(pos: Vector3, person: Node3D) -> bool:
	if NoodleBars.near_taken(pos, SMOKE_SPACING):
		return true
	var pid := person.get_instance_id()
	for id: int in _smokers.keys():
		if id == pid:
			continue
		var at: Vector3 = (_smokers[id] as Dictionary)["pos"]
		if Vector2(at.x - pos.x, at.z - pos.z).length() < SMOKE_SPACING:
			return true
	return false


static func _purge_smokers() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _smokers.keys():
		var holder := instance_from_id(id)
		if holder == null or not is_instance_valid(holder) or now > int((_smokers[id] as Dictionary)["until"]):
			_smokers.erase(id)


# ==============================================================================
#  HILFEN
# ==============================================================================

static func _tree(person) -> SceneTree:
	if person != null and is_instance_valid(person) and (person as Node).is_inside_tree():
		return (person as Node).get_tree()
	var inside: Variant = Walker.interiors
	if inside != null and is_instance_valid(inside) and (inside as Node).is_inside_tree():
		return (inside as Node).get_tree()
	var loop := Engine.get_main_loop()
	return loop as SceneTree


## CityNavigation der Person (walker.navigation) oder null.
static func _nav(person) -> Variant:
	if person == null or not is_instance_valid(person):
		return null
	var nav: Variant = person.get("navigation")
	if nav == null or not is_instance_valid(nav) or not (nav as Object).has_method("closest_point"):
		return null
	return nav


## Punkt aufs Netz ziehen; Vector3.INF, wenn das Netz weiter als reach weg ist. Ohne Netz: der Punkt selbst.
static func _snap(nav: Variant, pos: Vector3, reach: float) -> Vector3:
	if nav == null:
		return pos
	var p: Vector3 = (nav as Object).call("closest_point", pos + Vector3.UP * 0.3)
	if p == Vector3.ZERO or Vector2(p.x - pos.x, p.z - pos.z).length() > reach:
		return Vector3.INF
	return p


## Szenenende: Merklisten leeren (optional).
static func release() -> void:
	_grid.clear()
	_grid_count = -1
	_grid_at = -SNACK_RESCAN_MS
	_grid_tree = 0
	_grid_scene = 0
	_stand.clear()
	_snack_res.clear()
	_smokers.clear()
