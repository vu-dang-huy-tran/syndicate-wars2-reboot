extends Node
## lod_probe.gd – MESS-SONDE für Detailstufen (Treiber für ug_boot.gd, UG_DRIVER=res://tools/lod_tests/lod_probe.gd).
## Im FENSTER starten (Bildzahlen und Draw Calls gibt es headless nicht).
##   1. wartet, bis die Welt steht, schaltet VSync aus, friert die Kamera am Startpunkt ein
##   2. Bestandsaufnahme: jedes Mesh unter der Spielszene (MeshInstance3D + MultiMesh) mit Dreiecken, Instanzen,
##      Instanzen im Startbild, vorhandenen LODs -> LOD_OUT/inventory.csv
##   3. LOD_MODE=probe: erzeugt probeweise LODs für alle ArrayMeshes/Primitive ohne LODs (Zeit je Mesh), tauscht sie ein
##      und misst abwechselnd A (alt) / B (mit LOD) / A / B: Bildzeit, Dreiecke, Draw Calls; Bilder nah (12 m) und 36 m
##      LOD_MODE=game: nichts tauschen, nur messen + Bilder (für den Vergleich vorher/nachher am echten Code)

const WAIT_FRAMES := 240
const WINDOW := 240
const MIN_TRIS := 64

var _main: Node
var _out := ""
var _mode := "probe"
var _phase := 0
var _frames := 0
var _shown_at := -1
var _orig := {}        # Mesh -> Array[Node] (alle Nutzer)
var _lod_of := {}      # Mesh -> Mesh mit LOD
var _rows: Array[String] = []
var _acc := {}
var _last_us := 0
var _windows: Array = []
var _plan: Array = []


func _ready() -> void:
	_out = OS.get_environment("LOD_OUT")
	_mode = OS.get_environment("LOD_MODE") if OS.get_environment("LOD_MODE") != "" else "probe"
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0


func _process(_delta: float) -> void:
	_main = get_tree().current_scene
	if _main == null or not _main.has_method("_build_world"):
		return
	if _shown_at < 0:
		if _main.get("_intro") == null and _main.get("camera_rig") != null:
			_shown_at = Engine.get_process_frames()
		return
	_frames += 1
	var now := Time.get_ticks_usec()
	var dt := float(now - _last_us) / 1000.0
	_last_us = now
	if _frames == WAIT_FRAMES:
		_start()
		return
	if _frames < WAIT_FRAMES or _plan.is_empty():
		return
	var step: Dictionary = _plan[0]
	step["n"] = int(step.get("n", 0)) + 1
	var n: int = step["n"]
	match step["kind"]:
		"measure":
			if n > 20:  # Einschwingen nach dem Umschalten
				step["ms"] = float(step.get("ms", 0.0)) + dt
				step["prims"] = float(step.get("prims", 0.0)) + Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				step["draws"] = float(step.get("draws", 0.0)) + Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				step["objs"] = float(step.get("objs", 0.0)) + Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
				var awake: Variant = _main.get("activity")
				if n == WINDOW + 20:
					var k := float(WINDOW - 0)
					var line := "LOD_MEASURE %s zoom=%.0f ms=%.2f prims=%.0f draws=%.0f objs=%.0f" % [step["label"],
						float(step["zoom"]), float(step["ms"]) / k, float(step["prims"]) / k,
						float(step["draws"]) / k, float(step["objs"]) / k]
					print(line)
					_windows.append(line)
					_plan.pop_front()
		"zoom":
			_set_zoom(float(step["zoom"]))
			_plan.pop_front()
		"hunt":
			_hunt()
			_plan.pop_front()
		"hide", "unhide":
			for gi: GeometryInstance3D in _groups().get(step["group"], []):
				gi.visible = step["kind"] == "unhide"
			_plan.pop_front()
		"move":
			(_main.get("camera_rig") as Node3D).position = step["to"]
			_plan.pop_front()
		"swap":
			_swap(bool(step["on"]))
			_plan.pop_front()
		"shot":
			if n == 30:
				var img := get_viewport().get_texture().get_image()
				img.save_png(_out.path_join(String(step["name"]) + ".png"))
				print("LOD_SHOT " + String(step["name"]))
				_plan.pop_front()
		"end":
			var f := FileAccess.open(_out.path_join("measure.txt"), FileAccess.WRITE)
			f.store_string("\n".join(_windows))
			f.close()
			_plan.clear()
			get_tree().quit()


func _set_zoom(z: float) -> void:
	var rig: Node3D = _main.get("camera_rig")
	rig.set_process(false)
	rig.set("distance", z)
	rig.call("_update_offset")


func _start() -> void:
	var rig: Node3D = _main.get("camera_rig")
	rig.set_process(false)
	_inventory()
	var near := 12.0
	var far := 36.0
	if _mode == "probe":
		var t0 := Time.get_ticks_msec()
		_generate()
		print("LOD_GENERATE total_ms=%d meshes=%d" % [Time.get_ticks_msec() - t0, _lod_of.size()])
		for rep in 2:
			for on in [false, true]:
				_plan.append({"kind": "swap", "on": on})
				_plan.append({"kind": "zoom", "zoom": far})
				_plan.append({"kind": "measure", "label": ("B_lod" if on else "A_alt") + str(rep), "zoom": far})
		for on in [false, true]:
			_plan.append({"kind": "swap", "on": on})
			for z in [near, far, 60.0]:
				_plan.append({"kind": "zoom", "zoom": z})
				_plan.append({"kind": "shot", "name": "%s_z%d" % ["lod" if on else "alt", int(z)]})
	else:
		print("LOD_STATS %s" % str(load("res://scripts/util/mesh_lod.gd").stats))
		var traffic := _main.get_node_or_null(^"Traffic")
		var body: MeshInstance3D = traffic.find_child("Body", true, false) as MeshInstance3D if traffic != null else null
		if body != null and body.mesh is ArrayMesh:
			var am := body.mesh as ArrayMesh
			var im := ImporterMesh.new()
			for s in am.get_surface_count():
				im.add_surface(Mesh.PRIMITIVE_TRIANGLES, am.surface_get_arrays(s))
			im.generate_lods(25.0, 60.0, [])
			print("LOD_CARBODY %s done=%s tris=%d lods_now=%d trial_lods=%d" % [am.resource_name, am.has_meta(&"sw2_lod"),
				_tris(am), _lod_count(am), im.get_surface_lod_count(0)])
		var tag := OS.get_environment("LOD_TAG")
		for rep in 2:
			_plan.append({"kind": "zoom", "zoom": far})
			_plan.append({"kind": "measure", "label": "%s_start%d" % [tag, rep], "zoom": far})
		for z in [near, far, 60.0]:
			_plan.append({"kind": "zoom", "zoom": z})
			_plan.append({"kind": "shot", "name": "%s_start_z%d" % [tag, int(z)]})
		_plan.append({"kind": "move", "to": Vector3(33.0, 0.0, 10.0)})
		if OS.get_environment("LOD_HUNT") == "1":
			_plan.append({"kind": "zoom", "zoom": far})
			_plan.append({"kind": "shot", "name": "hunt_all"})
			_plan.append({"kind": "hunt"})
			for g in ["arr", "prim", "multi"]:
				_plan.append({"kind": "hide", "group": g})
				_plan.append({"kind": "shot", "name": "hunt_no_" + g})
				_plan.append({"kind": "unhide", "group": g})
			_plan.append({"kind": "end"})
		_plan.append({"kind": "zoom", "zoom": far})
		_plan.append({"kind": "measure", "label": "%s_street" % tag, "zoom": far})
		for z in [near, far, 60.0]:
			_plan.append({"kind": "zoom", "zoom": z})
			_plan.append({"kind": "shot", "name": "%s_street_z%d" % [tag, int(z)]})
	_plan.append({"kind": "end"})


# ------------------------------------------------------------------ Bestandsaufnahme

func _collect(node: Node, list: Array) -> void:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		list.append(node)
	for c in node.get_children():
		_collect(c, list)


static func _tris(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh:
			var am := mesh as ArrayMesh
			var ic := am.surface_get_array_index_len(s)
			t += (ic if ic > 0 else am.surface_get_array_len(s)) / 3
		else:
			var arr := mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			t += ((idx as PackedInt32Array).size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


static func _lod_count(mesh: Mesh) -> int:
	if mesh.get_surface_count() == 0:
		return 0
	var d := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	return (d.get("lods", []) as Array).size()


func _aabb_in_frustum(planes: Array[Plane], box: AABB) -> bool:
	for p in planes:
		# Ecke, die am weitesten auf der Innenseite liegt (Godot-Ebenen zeigen nach außen)
		var v := Vector3(box.position.x if p.normal.x > 0 else box.end.x,
			box.position.y if p.normal.y > 0 else box.end.y,
			box.position.z if p.normal.z > 0 else box.end.z)
		if p.distance_to(v) > 0.0:
			return false
	return true


func _owner_tag(node: Node) -> String:
	var parts: PackedStringArray = []
	var n := node
	var depth := 0
	while n != null and n != _main and depth < 12:
		parts.append(String(n.name).left(24))
		n = n.get_parent()
		depth += 1
	parts.reverse()
	var tag := "/".join(parts.slice(0, mini(3, parts.size())))
	return tag


func _under_character(node: Node) -> bool:
	var n := node.get_parent()
	while n != null and n != _main:
		if n is CharacterBody3D:
			return true
		n = n.get_parent()
	return false


func _inventory() -> void:
	var list: Array = []
	_collect(_main, list)
	var cam: Camera3D = (_main.get("camera_rig") as Node).get("camera")
	var planes: Array[Plane] = cam.get_frustum()
	var info := {}
	for node: Node in list:
		var mesh: Mesh = null
		var inst := 1
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		else:
			var mm := (node as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		if mesh == null:
			continue
		if not info.has(mesh):
			info[mesh] = {"inst": 0, "vis": 0, "nodes": 0, "tag": _owner_tag(node), "char": _under_character(node),
				"multi": node is MultiMeshInstance3D, "range": 0.0}
			_orig[mesh] = []
		var e: Dictionary = info[mesh]
		e["inst"] = int(e["inst"]) + inst
		e["nodes"] = int(e["nodes"]) + 1
		(_orig[mesh] as Array).append(node)
		var gi := node as GeometryInstance3D
		e["range"] = maxf(float(e["range"]), gi.visibility_range_end)
		if gi.is_visible_in_tree():
			var box: AABB = gi.global_transform * gi.get_aabb()
			if _aabb_in_frustum(planes, box) and (gi.visibility_range_end <= 0.0
					or cam.global_position.distance_to(box.get_center()) < gi.visibility_range_end):
				e["vis"] = int(e["vis"]) + inst
	_rows.append("tris;inst;nodes;vis_start;vis_tris;lods;class;multi;char;range;name;tag")
	var total_tris := 0
	var total_vis := 0
	for mesh: Mesh in info:
		var e: Dictionary = info[mesh]
		var t := _tris(mesh)
		e["tris"] = t
		total_tris += t * int(e["inst"])
		total_vis += t * int(e["vis"])
		_rows.append("%d;%d;%d;%d;%d;%d;%s;%s;%s;%.0f;%s;%s" % [t, e["inst"], e["nodes"], e["vis"], t * int(e["vis"]),
			_lod_count(mesh), mesh.get_class(), e["multi"], e["char"], e["range"],
			mesh.resource_name.replace(";", ","), String(e["tag"]).replace(";", ",")])
	var f := FileAccess.open(_out.path_join("inventory.csv"), FileAccess.WRITE)
	f.store_string("\n".join(_rows))
	f.close()
	print("LOD_INVENTORY meshes=%d nodes=%d tris_all=%d tris_start_view=%d" % [info.size(), list.size(), total_tris, total_vis])
	_info = info


var _info := {}


# ------------------------------------------------------------------ Probe-LODs

func _custom_flags(format: int) -> int:
	var mask := 0
	for c in 4:
		mask |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	return format & mask


func _generate() -> void:
	var rows: Array[String] = ["tris;lod_tris;ms;class;tag"]
	for mesh: Mesh in _info:
		var e: Dictionary = _info[mesh]
		if bool(e["char"]) or _lod_count(mesh) > 0 or int(e["tris"]) < MIN_TRIS:
			continue
		if not (mesh is ArrayMesh or mesh is PrimitiveMesh):
			continue
		var t0 := Time.get_ticks_usec()
		var im := ImporterMesh.new()
		var ok := true
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var prim := Mesh.PRIMITIVE_TRIANGLES
			var flags := 0
			var mat: Material = mesh.surface_get_material(s)
			if mesh is ArrayMesh:
				prim = (mesh as ArrayMesh).surface_get_primitive_type(s)
				flags = _custom_flags((mesh as ArrayMesh).surface_get_format(s))
				if (mesh as ArrayMesh).get_blend_shape_count() > 0:
					ok = false
			else:
				mat = (mesh as PrimitiveMesh).material
			if prim != Mesh.PRIMITIVE_TRIANGLES:
				ok = false
			im.add_surface(prim, arrays, [], {}, mat, "", flags)
		if not ok:
			continue
		im.generate_lods(25.0, 60.0, [])
		var lod_tris := ""
		for s in im.get_surface_count():
			var parts: PackedStringArray = []
			for l in im.get_surface_lod_count(s):
				parts.append(str(im.get_surface_lod_indices(s, l).size() / 3))
			lod_tris += "/".join(parts) + " "
		var out := im.get_mesh()
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		_lod_of[mesh] = out
		rows.append("%d;%s;%.2f;%s;%s" % [e["tris"], lod_tris.strip_edges(), ms, mesh.get_class(), e["tag"]])
	var f := FileAccess.open(_out.path_join("generated.csv"), FileAccess.WRITE)
	f.store_string("\n".join(rows))
	f.close()


func _swap(on: bool) -> void:
	for mesh: Mesh in _lod_of:
		var target: Mesh = _lod_of[mesh] if on else mesh
		for node: Node in _orig[mesh]:
			if not is_instance_valid(node):
				continue
			if node is MeshInstance3D:
				(node as MeshInstance3D).mesh = target
			elif (node as MultiMeshInstance3D).multimesh != null:
				(node as MultiMeshInstance3D).multimesh.mesh = target


# ------------------------------------------------------------------ Fehlersuche: welche LOD-Knoten liegen wo im Bild?

var _group_cache := {}


func _groups() -> Dictionary:
	if not _group_cache.is_empty():
		return _group_cache
	var lod := load("res://scripts/util/mesh_lod.gd")
	var list: Array = []
	_collect(_main, list)
	var arr: Array = []
	var prim: Array = []
	var multi: Array = []
	for node: Node in list:
		if not (node as Node3D).is_visible_in_tree():
			continue
		var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else ((node as MultiMeshInstance3D).multimesh.mesh if (node as MultiMeshInstance3D).multimesh != null else null)
		if mesh == null or _lod_count(mesh) == 0:
			continue
		if node is MultiMeshInstance3D:
			multi.append(node)
		elif lod.source(mesh) != mesh:
			prim.append(node)
		elif mesh.has_meta(&"sw2_lod"):
			arr.append(node)
	_group_cache = {"arr": arr, "prim": prim, "multi": multi}
	print("LOD_HUNT groups arr=%d prim=%d multi=%d" % [arr.size(), prim.size(), multi.size()])
	return _group_cache


func _hunt() -> void:
	var cam: Camera3D = (_main.get("camera_rig") as Node).get("camera")
	var region := Rect2(Vector2(900, 400), Vector2(450, 650))
	var vp_size := cam.get_viewport().get_visible_rect().size
	var k := Vector2(1920, 1080) / vp_size
	for g: String in _groups():
		for gi: GeometryInstance3D in _groups()[g]:
			var box: AABB = gi.global_transform * gi.get_aabb()
			var r := Rect2()
			var first := true
			for i in 8:
				var c := box.get_endpoint(i)
				if cam.is_position_behind(c):
					continue
				var s := cam.unproject_position(c) * k
				if first:
					r = Rect2(s, Vector2.ZERO)
					first = false
				else:
					r = r.expand(s)
			if first or not r.intersects(region):
				continue
			var mesh: Mesh = (gi as MeshInstance3D).mesh if gi is MeshInstance3D else (gi as MultiMeshInstance3D).multimesh.mesh
			var mat: Material = gi.material_override
			if mat == null and mesh.get_surface_count() > 0:
				mat = mesh.surface_get_material(0)
			var shader := ""
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
				shader = (mat as ShaderMaterial).shader.resource_path
			elif mat != null:
				shader = mat.get_class() + (" alpha" if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != 0 else "")
			print("LOD_HUNT %s %s tris=%d surf=%d size=%s rect=%s mat=%s range=%.0f/%.0f" % [g, _main.get_path_to(gi), _tris(mesh),
				mesh.get_surface_count(), str(box.size.snapped(Vector3.ONE * 0.1)), str(r.position.snapped(Vector2.ONE)) + str(r.size.snapped(Vector2.ONE)), shader,
				gi.visibility_range_begin, gi.visibility_range_end])
