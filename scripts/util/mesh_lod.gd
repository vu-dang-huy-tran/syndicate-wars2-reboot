extends RefCounted
## mesh_lod.gd – DETAILSTUFEN (Mesh-LOD) für jedes Mesh der Welt (Nutzerwunsch 2026-10-26: „für jedes objekt ein level of
## detail machen“). Der Renderer wählt je Bild selbst die Stufe, deren Fehler kleiner als ein Bildpunkt bleibt
## (rendering/mesh_lod/lod_change/threshold_pixels = 1) – nah ändert sich also nichts, aus 36 m und weiter zeichnet er
## vereinfachte Fassungen. Erzeugt werden die Stufen wie bei den Figuren (figure_meshes.gd) über
## ImporterMesh.generate_lods (meshoptimizer), EINMAL je Mesh-Objekt – geteilte Meshes (MeshFactory, Möbel-Caches)
## kosten also nur einmal.
##
## ZWEI WEGE
##   ArrayMesh     IN PLACE: Flächen auslesen, Stufen rechnen, Flächen mit Stufen neu einsetzen. Das Mesh-OBJEKT bleibt
##                 dasselbe – jeder Code, der es hält (Caches, Kollision, Splitter beim Zerstören), merkt nichts. Signale
##                 sind dabei gesperrt: Sonst verlöre jede MeshInstance3D beim Leeren ihre surface_override_material.
##   PrimitiveMesh Kugel/Zylinder/Ring/Kapsel können keine Stufen tragen -> die Instanz bekommt eine ArrayMesh-KOPIE mit
##                 Stufen (eine je Grundkörper, gecacht). Typprüfungen („ist das ein CylinderMesh?“) gehen deshalb über
##                 source(mesh). Quader/Flächen (12 bzw. 2 Dreiecke) bleiben, da gibt es nichts zu vereinfachen.
##
## AUFGERUFEN aus level_of_detail.gd (Sichtweiten-Durchgang nach dem Stadtbau, Etagen, Posten, Editor) – also für alles, was
## dort ohnehin vorbeikommt. Ausgenommen wie dort: Figuren (eigene Stufen, das Gesicht bewusst ohne), Verkehr (die Autos
## bekommen ihre Stufen in vehicle_builder._model), Knoten mit Meta "keep_mesh" (Meshes, die zur Laufzeit umgebaut werden,
## z. B. der Pinsel im Editor). Laufzeit-glb (SwarsObjects) über importer_lods vor generate_scene.
##
## GEMESSEN 2026-10-26 (Free Roam, Startbild, RTX 3090): Dreiecke je Bild 1,78 Mio -> 0,53 Mio, Bildzeit unverändert –
## das Spiel hängt an Draw Calls/CPU, nicht an Dreiecken. Der Gewinn ist Luft auf der Grafikkarte, keine FPS.
## Headless liefert surface_get_arrays nichts (Dummy-Renderer) – dort bleibt alles, wie es ist.

const ENABLED := true             # Schalter; SW2_NO_MESH_LOD=1 schaltet für A/B-Läufe ab
const MIN_TRIS := 64              # darunter lohnt keine Stufe (Quader, Schilder, dünne Stangen)
const MERGE_ANGLE := 25.0         # wie figure_meshes.gd
const SPLIT_ANGLE := 60.0
## MultiMeshes bekommen ihre Stufen genauso – auch die stadtweiten (Müllsäcke, Poller, Staubwolken): Godot misst den
## Abstand zur KAMERAEBENE, nicht zur Hüllmitte, und schaltet sie aus Spielhöhe herunter. Gemessen 2026-10-26: Genau diese
## drei MultiMeshes waren der größte Teil der eingesparten Dreiecke (sie werden ganz gezeichnet, samt Schattenpässen).
const DONE := &"sw2_lod"          # Meta am Mesh: schon behandelt (auch „lohnt nicht“)
const KEEP := &"keep_mesh"        # Meta am Knoten: Mesh nicht anfassen

static var _copies := {}          # PrimitiveMesh -> ArrayMesh mit Stufen (oder die PrimitiveMesh selbst, wenn es nicht lohnt)
static var _source := {}          # Kopie -> PrimitiveMesh
static var _on := -1
## Zähler für Messläufe: behandelte Meshes, davon mit Stufen, Zeit in µs, Dreiecke vorher, Dreiecke der ersten Stufe
static var stats := {"meshes": 0, "lod": 0, "usec": 0, "tris": 0, "lod1": 0}


static func enabled() -> bool:
	if _on < 0:
		_on = 1 if ENABLED and DisplayServer.get_name() != "headless" and OS.get_environment("SW2_NO_MESH_LOD") != "1" else 0
	return _on == 1


## Statische Verweise vor dem Beenden freigeben (combat._exit_tree, neben MeshFactory.release).
static func release() -> void:
	_copies.clear()
	_source.clear()


## Ursprungsform eines Meshes: für eine LOD-Kopie die PrimitiveMesh, sonst das Mesh selbst. Für Typprüfungen.
static func source(mesh: Mesh) -> Mesh:
	if mesh != null and _source.has(mesh):
		return _source[mesh]
	return mesh


## Eine MeshInstance3D oder ein MultiMeshInstance3D mit Stufen versehen.
static func apply_node(node: GeometryInstance3D) -> void:
	if not enabled() or node.has_meta(KEEP):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh is ArrayMesh:
			add_lods(mi.mesh as ArrayMesh)
		elif mi.mesh is PrimitiveMesh:
			var copy := lod_copy(mi.mesh as PrimitiveMesh)
			if copy != mi.mesh:
				mi.mesh = copy
	elif node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			return
		if mm.mesh is ArrayMesh:
			add_lods(mm.mesh as ArrayMesh)
		elif mm.mesh is PrimitiveMesh:
			var copy := lod_copy(mm.mesh as PrimitiveMesh)
			if copy != mm.mesh:
				mm.mesh = copy


## Kopie einer runden Grundform mit Stufen (gecacht). Liefert die Grundform selbst, wenn es nichts zu vereinfachen gibt.
static func lod_copy(prim: PrimitiveMesh) -> Mesh:
	if _copies.has(prim):
		return _copies[prim]
	var out: Mesh = prim
	if enabled() and (prim is SphereMesh or prim is CylinderMesh or prim is TorusMesh or prim is CapsuleMesh):
		var t0 := Time.get_ticks_usec()
		var arrays := prim.get_mesh_arrays()   # rechnet auf der CPU
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		var tris := (index as PackedInt32Array).size() / 3 if index is PackedInt32Array else 0
		if tris >= MIN_TRIS:
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, prim.material)
			im.generate_lods(MERGE_ANGLE, SPLIT_ANGLE, [])
			if im.get_surface_lod_count(0) > 0:
				var copy := im.get_mesh()
				copy.custom_aabb = prim.custom_aabb
				copy.resource_name = prim.resource_name
				_source[copy] = prim
				out = copy
				_count(tris, im, t0)
	_copies[prim] = out
	return out


## Stufen IN PLACE an ein ArrayMesh hängen. true = es hat jetzt Stufen.
static func add_lods(mesh: ArrayMesh) -> bool:
	if mesh == null or mesh.has_meta(DONE):
		return false
	mesh.set_meta(DONE, true)
	if not enabled():
		return false
	var count := mesh.get_surface_count()
	if count == 0 or mesh.get_blend_shape_count() > 0:
		return false
	var tris := 0
	for s in count:
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES \
				or (mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE) != 0:
			return false
		var indices := mesh.surface_get_array_index_len(s)
		tris += (indices if indices > 0 else mesh.surface_get_array_len(s)) / 3
	if tris < MIN_TRIS or _has_lods(mesh):
		return false
	var t0 := Time.get_ticks_usec()
	var im := ImporterMesh.new()
	var flags: Array[int] = []
	for s in count:
		var arrays := mesh.surface_get_arrays(s)
		var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not (verts is PackedVector3Array) or (verts as PackedVector3Array).is_empty() \
				or arrays[Mesh.ARRAY_NORMAL] == null:
			return false   # Dummy-Renderer (headless) oder Fläche ohne Normalen: nicht anfassen
		if arrays[Mesh.ARRAY_INDEX] == null:
			var plain := PackedInt32Array()
			plain.resize((verts as PackedVector3Array).size())
			for i in plain.size():
				plain[i] = i
			arrays[Mesh.ARRAY_INDEX] = plain
		var flag := _keep_flags(mesh.surface_get_format(s))
		flags.append(flag)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s), flag)
	im.generate_lods(MERGE_ANGLE, SPLIT_ANGLE, [])
	var any := false
	for s in count:
		any = any or im.get_surface_lod_count(s) > 0
	if not any:
		return false
	# Neu einsetzen, ohne dass die Instanzen zwischendurch eine leere Fläche sehen (Signale aus, am Ende EIN changed)
	mesh.set_block_signals(true)
	mesh.clear_surfaces()
	for s in count:
		var lods := {}
		for l in im.get_surface_lod_count(s):
			lods[im.get_surface_lod_size(s, l)] = im.get_surface_lod_indices(s, l)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, im.get_surface_arrays(s), [], lods, flags[s])
		mesh.surface_set_material(s, im.get_surface_material(s))
		mesh.surface_set_name(s, im.get_surface_name(s))
	mesh.set_block_signals(false)
	mesh.emit_changed()
	_count(tris, im, t0)
	return true


## Laufzeit-glb (GLTFDocument): Stufen an die ImporterMeshes hängen, BEVOR generate_scene die ArrayMeshes baut. Der
## Godot-Import macht das für importierte .glb selbst (meshes/generate_lods), GLTFDocument nicht.
static func importer_lods(state: GLTFState) -> void:
	if not enabled():
		return
	for gm: GLTFMesh in state.get_meshes():
		var im := gm.mesh
		if im == null or im.get_surface_count() == 0 or im.get_blend_shape_count() > 0 or im.get_surface_lod_count(0) > 0:
			continue
		var tris := 0
		for s in im.get_surface_count():
			var index: Variant = im.get_surface_arrays(s)[Mesh.ARRAY_INDEX]
			tris += (index as PackedInt32Array).size() / 3 if index is PackedInt32Array else 0
		if tris < MIN_TRIS:
			continue
		var t0 := Time.get_ticks_usec()
		im.generate_lods(MERGE_ANGLE, SPLIT_ANGLE, [])
		_count(tris, im, t0)


## Trägt das Mesh schon Stufen (Godot-Import, figure_meshes, Spinne …)? Nur die erste Fläche fragen.
static func _has_lods(mesh: ArrayMesh) -> bool:
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	return not (data.get("lods", []) as Array).is_empty()


## Formatbits, die add_surface_from_arrays mitbekommen muss: Formate der Custom-Kanäle und 8 Knochengewichte.
static func _keep_flags(format: int) -> int:
	var mask := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for c in 4:
		mask |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	return format & mask


static func _count(tris: int, im: ImporterMesh, t0: int) -> void:
	stats["meshes"] = int(stats["meshes"]) + 1
	stats["usec"] = int(stats["usec"]) + Time.get_ticks_usec() - t0
	stats["tris"] = int(stats["tris"]) + tris
	var first := 0
	var any := false
	for s in im.get_surface_count():
		if im.get_surface_lod_count(s) > 0:
			first += im.get_surface_lod_indices(s, 0).size() / 3
			any = true
		else:
			var index: Variant = im.get_surface_arrays(s)[Mesh.ARRAY_INDEX]
			first += (index as PackedInt32Array).size() / 3 if index is PackedInt32Array else 0
	stats["lod1"] = int(stats["lod1"]) + first
	if any:
		stats["lod"] = int(stats["lod"]) + 1
