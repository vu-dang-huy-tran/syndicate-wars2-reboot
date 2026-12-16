extends Node
## figure_skin.gd – FIGUREN BILLIGER ZEICHNEN (Leistung Stufe 3, Hebel 11 mit Stufe-2-Hebel 6, 2026-10-27; Config.FIGURE_SKIN,
## Env SW2_NO_FIGURE_SKIN=1 = aus).
##
## Der KÖRPERKERN eines Passanten – Rumpf, Kopf, beide Ober-/Unterschenkel, Ober-/Unterarme samt Hand (lockere Hand UND Faust) –
## wird als EIN MeshInstance3D „SkinBody“ gezeichnet statt als elf bis dreizehn starre Teile. Die Häutung rechnet der Vertex-Shader
## (shaders/figure_skin.gdshaderinc in body_skin/head_skin unter `#define SW2_SKIN`): Je Bild wandern nur die Drehungen der zehn
## Gelenke und die Lage von Oberkörper und Hüften als Instanz-Uniforms zur Grafikkarte.
##
## WARUM NICHT Skeleton3D/Skin (gemessen, scratchpad perfwave/a2/entwurf.md, 150 bewegte Figuren): Godots eingebaute Häutung
## kostete je Figur so viel wie die Teile, die sie ersetzt (Knochen-Puffer + Compute je Instanz und Fläche); Zusammenbacken je
## Gelenk sparte nichts. Diese Häutung: Figurenkosten −32 %, ruhende Figuren fast kostenlos.
##
## DIE STARREN TEILE BLEIBEN im Rig, nur unsichtbar (Meta skin_hidden): Alles, was Teile liest (AABB-Messungen, Klon-Kopie,
## Gore, OP-Röhre, Röntgen-Markierung), findet sie wie bisher. Die Gelenke bleiben Node3D – walker, break_poses, Hocke, IK,
## Stützhand schreiben weiter in die Pivots; dieser Knoten liest sie spät im Bild (process_priority) und schreibt die Uniforms.
##
## RÜCKFALL auf die starren Teile (identisch zum alten Weg):
##   dauerhaft  release(): Tod (walker.knock_down), Ragdoll/Abtrennen (gore), Zerfall (dissolve_fx), Override auf dem SkinBody
##   zeitweise  sobald ein Overlay auf dem SkinBody oder den versteckten Teilen liegt (Röntgen/Infrarot vision_modes, Bekehrung
##              conversion_fx, Klon-Schimmer): Das Overlay zieht auf die Teile um (ein Overlay-Shader kennt die Häutung nicht).
##              Sind alle Overlays wieder weg, wird erneut gehäutet.
## Nicht gehäutet werden Agenten (Klon-Körper, OP-Röhre), Insassen und Vorschau-Figuren – nur wer über walker.setup als Passant
## entsteht (pedestrian, role gesetzt), und nur mit echten Körpern (Config.REAL_BODIES/REAL_HEADS).
##
## Aussehen: Fragment-Teil der Shader unverändert, obj/obj_n im Netzraum des Teils wie bisher, Halsband-Achse und Kopf-Drehpunkt
## über dieselbe Kette – Halsnaht, Brauen, Lippen, Kleidungszonen, Flecktarn bleiben. Detailstufen: generate_lods auf dem
## zusammengesetzten Netz (wie bei den Teilen 25°/60°).

const Config = preload("res://scripts/config.gd")
const BODY_SHADER := preload("res://shaders/body_skin.gdshader")
const HEAD_SHADER := preload("res://shaders/head_skin.gdshader")

const META := "figure_skin"            # am Walker: der Eintrag (Entry)
const HIDDEN_META := "skin_hidden"     # an versteckten Kernteilen (agent._clean_copy macht sie in einer Klon-Kopie wieder sichtbar)
const CORE_META := "skin_core"         # vom humanoid_builder an Kernteile gehängt
const BODY_META := "figure_skin_body"  # am SkinBody
const SLOW_EVERY := 16                 # seltene Prüfungen (tot, Override, Sichtebene, wieder häuten) je Figur so oft (Bilder)
const OFFSCREEN_STRIDE := 4            # außerhalb des Bilds (walker.anim_stride_self > 1) nur jedes so vielte Bild übertragen
## Lockerer Kasten um die Figur (Raum des Walkers, × Größe): Hocke, Sitzen, Arme hoch, Liegen nach Treffern – Culling und Schatten
const BOX := AABB(Vector3(-1.3, -0.4, -1.3), Vector3(2.6, 2.7, 2.6))

const Q_NAMES: Array[StringName] = [&"sk_q0", &"sk_q1", &"sk_q2", &"sk_q3", &"sk_q4", &"sk_q5", &"sk_q6", &"sk_q7", &"sk_q8",
	&"sk_q9"]
const T_UPPER := &"sk_t0"
const T_HIP_L := &"sk_t2"
const T_HIP_R := &"sk_t4"
const FIG := &"sk_fig"


class Entry extends RefCounted:
	var walker: Node3D
	var body: MeshInstance3D
	var rid: RID
	var bones: Array[Node3D] = []
	var parts: Array[MeshInstance3D] = []
	var probe: MeshInstance3D            # Rumpfteil: dort landen Overlays/Override, wenn jemand die Teile anfasst
	var probe_mat: Material              # sein eigenes Material (ein anderes = Verkohlen, Zerfall …)
	var on := true
	var s := 1.0
	var grip := Vector2.ZERO
	var nudge := false
	var last_pos := Vector3.INF
	var t0 := Vector3.INF                # zuletzt geschickte Wurzel-Lagen (Oberkörper, Hüften)
	var t2 := Vector3.INF
	var t4 := Vector3.INF
	var slept := false                   # eingeschlafen (pedestrian.asleep) und danach einmal übertragen
	var slow := 0                        # Phase der seltenen Prüfungen (0 … SLOW_EVERY-1)
	var parked := false                  # schläft und ist übertragen: nur noch im seltenen Takt ansehen


static var _mgr: Node = null
static var _entries: Array = []      # wach: jedes Bild ansehen
static var _parked: Array = []       # schlafend und übertragen: je Phase (Entry.slow) eine Liste, nur im seltenen Takt
static var _mesh_cache := {}       # Schlüssel der Teil-Liste -> ArrayMesh
static var _arrays_cache := {}     # Teil-Mesh -> [v, n, c, i]
static var _twins := {}            # Shader -> gehäuteter Zwilling
static var _head_mat: ShaderMaterial = null
static var _off := -1              # -1 noch nicht gelesen, 0 an, 1 aus
static var _no_nudge := OS.get_environment("SW2_SKIN_NONUDGE") == "1"   # Messhilfe: Laternenschatten-Anstupsen aus
static var stats := {"attached": 0, "meshes": 0, "build_ms": 0.0, "released": 0, "suspended": 0}


static func enabled() -> bool:
	if _off < 0:
		_off = 1 if (not Config.FIGURE_SKIN or OS.get_environment("SW2_NO_FIGURE_SKIN") == "1") else 0
	return _off == 0


## Gelenke in der Reihenfolge des Shaders (siehe figure_skin.gdshaderinc), oder leer, wenn das Rig nicht passt.
static func _bones_of(walker: Node3D, rig: Dictionary) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	if legs.size() != 2 or knees.size() != 2 or arms.size() != 2 or elbows.size() != 2:
		return out
	for n in [rig.get("upper"), rig.get("head"), legs[0], knees[0], legs[1], knees[1], arms[0], elbows[0], arms[1], elbows[1]]:
		if not (n is Node3D) or not is_instance_valid(n):
			return [] as Array[Node3D]
		out.append(n)
	# Kette prüfen: Oberkörper und Hüften am Walker, Kopf/Schultern am Oberkörper, Knie an der Hüfte, Ellbogen an der Schulter
	var ok := out[0].get_parent() == walker and out[2].get_parent() == walker and out[4].get_parent() == walker \
		and out[1].get_parent() == out[0] and out[6].get_parent() == out[0] and out[8].get_parent() == out[0] \
		and out[3].get_parent() == out[2] and out[5].get_parent() == out[4] and out[7].get_parent() == out[6] \
		and out[9].get_parent() == out[8]
	return out if ok else [] as Array[Node3D]


## Passant gehäutet zeichnen (walker.setup ruft das für Figuren mit Rolle). false = bleibt bei den starren Teilen.
static func attach(walker: Node3D, rig: Dictionary) -> bool:
	if not enabled() or walker == null or not is_instance_valid(walker) or rig.is_empty() or walker.has_meta(META):
		return false
	if not walker.is_inside_tree():
		return false
	var bones := _bones_of(walker, rig)
	if bones.is_empty():
		return false
	var look: Dictionary = rig.get("look", {})
	var s := float(look.get("height", 1.8)) / 1.8
	if s <= 0.1:
		return false
	# Teile einsammeln: [Mesh, Fläche, Code, Lage im Gelenk, Gelenk im Eltern (Ebene 1), Schulter/Kopf im Oberkörper (Ebene 2)]
	var items: Array = []
	var parts: Array[MeshInstance3D] = []
	var mats: Array[Material] = []
	var probe: MeshInstance3D = null
	for b in bones.size():
		for child in bones[b].get_children():
			if not (child is MeshInstance3D) or not child.has_meta(CORE_META) or not (child as Node3D).visible:
				continue
			var part := child as MeshInstance3D
			if part.mesh == null or part.material_override == null or part.material_overlay != null:
				return false   # schon etwas darauf (Bekehrung, Röntgen …): lieber starr lassen
			var tb := part.transform.basis
			if not (tb.x.is_equal_approx(Vector3(s, 0.0, 0.0)) and tb.y.is_equal_approx(Vector3(0.0, s, 0.0))
					and tb.z.is_equal_approx(Vector3(0.0, 0.0, s))):
				continue   # gedreht oder anders skaliert: bleibt ein starres Teil
			var mat := part.material_override
			var surf := mats.find(mat)
			if surf < 0:
				surf = mats.size()
				mats.append(mat)
			var off := part.position / s
			var lvl1 := Vector3.ZERO
			var lvl2 := Vector3.ZERO
			match b:
				3, 5, 7, 9:
					lvl1 = bones[b].position / s
					if b >= 7:
						lvl2 = bones[b - 1].position / s
				1, 6, 8:
					lvl2 = bones[b].position / s
			if part.has_meta("hand_relaxed") and part.has_meta("hand_grip"):
				items.append([part.get_meta("hand_relaxed"), surf, b + 16, off, lvl1, lvl2])
				items.append([part.get_meta("hand_grip"), surf, b + 32, off, lvl1, lvl2])
			else:
				items.append([part.mesh, surf, b, off, lvl1, lvl2])
			parts.append(part)
			if b == 0 and probe == null:
				probe = part
	if parts.size() < 6 or probe == null:
		return false
	var key := ""
	for it: Array in items:
		key += "%d/%d/%d/%s/%s/%s;" % [(it[0] as Mesh).get_instance_id(), int(it[1]), int(it[2]),
			str((it[3] as Vector3).snapped(Vector3.ONE * 0.0001)), str((it[4] as Vector3).snapped(Vector3.ONE * 0.0001)),
			str((it[5] as Vector3).snapped(Vector3.ONE * 0.0001))]
	var mesh: ArrayMesh = _mesh_cache.get(key)
	if mesh == null:
		var t0 := Time.get_ticks_usec()
		mesh = _build_mesh(items, mats.size())
		if mesh == null:
			return false
		_mesh_cache[key] = mesh
		stats["meshes"] = int(stats["meshes"]) + 1
		stats["build_ms"] = float(stats["build_ms"]) + (Time.get_ticks_usec() - t0) / 1000.0
	var body := MeshInstance3D.new()
	body.name = "SkinBody"
	body.set_meta(BODY_META, true)
	body.mesh = mesh
	for i in mats.size():
		var twin := _twin_material(mats[i])
		if twin == null:
			body.free()
			return false
		body.set_surface_override_material(i, twin)
	body.custom_aabb = AABB(BOX.position * s, BOX.size * s)
	body.cast_shadow = probe.cast_shadow
	body.layers = probe.layers
	walker.add_child(body)
	body.set_instance_shader_parameter(FIG, Vector4(s, 0.0, 0.0, 0.0))
	for part in parts:
		if part.material_override is ShaderMaterial and (part.material_override as ShaderMaterial).shader == HEAD_SHADER:
			var tone: Variant = part.get_instance_shader_parameter(&"skin_tone")
			if tone is Vector4:
				body.set_instance_shader_parameter(&"skin_tone", tone)
	var e := Entry.new()
	e.walker = walker
	e.body = body
	e.rid = body.get_instance()
	e.bones = bones
	e.parts = parts
	e.probe = probe
	e.probe_mat = probe.material_override
	e.slow = posmod(walker.get_instance_id(), SLOW_EVERY)
	e.s = s
	for part in parts:
		part.visible = false
		part.set_meta(HIDDEN_META, true)
	walker.set_meta(META, e)
	_entries.append(e)
	_ensure_manager(walker.get_tree())
	# Handhaltung übernehmen (eine schon gehaltene Waffe hat die Faust gesetzt)
	for i in 2:
		var elbow := bones[7 if i == 0 else 9]
		for child in elbow.get_children():
			if child is MeshInstance3D and child.has_meta("hand_grip"):
				e.grip[i] = 1.0 if (child as MeshInstance3D).mesh == child.get_meta("hand_grip") else 0.0
	_push_fig(e)
	_sync(e)
	stats["attached"] = int(stats["attached"]) + 1
	return true


## Dauerhaft zurück auf die starren Teile (Tod, Gore, Zerfall …). Gefahrlos mehrfach und an Figuren ohne Häutung.
static func release(walker: Node) -> void:
	if walker == null or not is_instance_valid(walker) or not walker.has_meta(META):
		return
	var e: Entry = walker.get_meta(META)
	walker.remove_meta(META)
	_entries.erase(e)
	if e.parked and e.slow < _parked.size():
		(_parked[e.slow] as Array).erase(e)
	_show_parts(e)
	if is_instance_valid(e.body):
		if e.body.get_parent() != null:
			e.body.get_parent().remove_child(e.body)
		e.body.queue_free()
	stats["released"] = int(stats["released"]) + 1


## weapon_model.set_hand: Handfassung i (0 links, 1 rechts) hat sich geändert.
static func hand_changed(elbow: Node, i: int, grip: bool) -> void:
	var walker: Node = elbow
	for k in 3:
		if walker == null:
			return
		walker = walker.get_parent()
	if walker == null or not walker.has_meta(META):
		return
	var e: Entry = walker.get_meta(META)
	var v := 1.0 if grip else 0.0
	if e.grip[i] != v:
		e.grip[i] = v
		_push_fig(e)


static func is_skinned(walker: Node) -> bool:
	return walker != null and is_instance_valid(walker) and walker.has_meta(META) and (walker.get_meta(META) as Entry).on


static func _push_fig(e: Entry) -> void:
	if is_instance_valid(e.body):
		e.body.set_instance_shader_parameter(FIG, Vector4(e.s, e.grip.x, e.grip.y, 0.0))


static func _show_parts(e: Entry) -> void:
	var overlay: Material = e.body.material_overlay if is_instance_valid(e.body) else null
	var override: Material = e.body.material_override if is_instance_valid(e.body) else null
	var base: Variant = e.body.get_meta("base_overlay") if is_instance_valid(e.body) and e.body.has_meta("base_overlay") else null
	for part in e.parts:
		if not is_instance_valid(part):
			continue
		if part.has_meta(HIDDEN_META):
			part.remove_meta(HIDDEN_META)
			part.visible = true
		# was auf dem SkinBody lag, gehört jetzt den Teilen (ein Overlay-Shader kennt die Häutung nicht)
		if overlay != null and part.material_overlay == null:
			part.material_overlay = overlay
		if base != null and not part.has_meta("base_overlay"):
			part.set_meta("base_overlay", base)
		if override != null:
			part.material_override = override


static func _suspend(e: Entry) -> void:
	e.on = false
	_show_parts(e)
	if is_instance_valid(e.body):
		e.body.visible = false
		e.body.material_overlay = null
		if e.body.has_meta("base_overlay"):
			e.body.remove_meta("base_overlay")
	stats["suspended"] = int(stats["suspended"]) + 1


static func _clean(e: Entry) -> bool:
	if e.body.material_overlay != null or e.body.material_override != null:
		return false
	for part in e.parts:
		if not is_instance_valid(part) or part.material_overlay != null or part.has_meta("base_overlay"):
			return false
	return e.probe.material_override == e.probe_mat


static func _resume(e: Entry) -> void:
	for part in e.parts:
		part.visible = false
		part.set_meta(HIDDEN_META, true)
	e.body.visible = true
	e.on = true
	_sync(e)


static func _ensure_manager(tree: SceneTree) -> void:
	if _mgr != null and is_instance_valid(_mgr):
		return
	var script: GDScript = load("res://scripts/characters/figure_skin.gd")
	_mgr = script.new()
	_mgr.name = "FigureSkin"
	_mgr.process_priority = 2000   # nach walker, break_poses, IK – dann stehen die Pivots für dieses Bild
	tree.root.add_child.call_deferred(_mgr)


func _exit_tree() -> void:
	if _mgr == self:
		_mgr = null


static var _prof := -1
var _prof_us := 0
var _prof_sync := 0
var _prof_sync_us := 0
var _prof_n := 0


func _process(_delta: float) -> void:
	if _prof < 0:
		_prof = 1 if OS.get_environment("SW2_SKIN_STATS") == "1" else 0
	var t_start := Time.get_ticks_usec() if _prof == 1 else 0
	_tick()
	if _prof == 1:
		_prof_us += Time.get_ticks_usec() - t_start
		_prof_n += 1
		if _prof_n >= 600:
			print("FSKIN avg_us=%.0f sync_us=%.0f syncs/frame=%.1f entries=%d stats=%s" % [_prof_us / 600.0,
				_prof_sync_us / 600.0, _prof_sync / 600.0, _entries.size() + _parked_count(), str(stats)])
			_prof_sync_us = 0
			_prof_us = 0
			_prof_sync = 0
			_prof_n = 0


static func _parked_count() -> int:
	var n := 0
	for b: Array in _parked:
		n += b.size()
	return n


func _tick() -> void:
	var frame := Engine.get_process_frames()
	var slow := frame % SLOW_EVERY
	if _parked.is_empty():
		for k in SLOW_EVERY:
			_parked.append([])
	# Schlafende dieser Phase kommen zur Prüfung zurück (schlafen sie noch, parken sie gleich wieder)
	var bucket: Array = _parked[slow]
	if not bucket.is_empty():
		for e: Entry in bucket:
			e.parked = false
		_entries.append_array(bucket)
		bucket.clear()
	var i := _entries.size() - 1
	while i >= 0:
		var e: Entry = _entries[i]
		i -= 1
		var body := e.body
		if not is_instance_valid(body):   # hängt am Walker: weg mit ihm
			_entries.remove_at(i + 1)
			continue
		# Overlay JEDES Bild prüfen: ein Overlay-Shader kennt die Häutung nicht und zeichnete die Ruhelage
		if e.on and body.material_overlay != null:
			_suspend(e)
			continue
		if e.slow == slow:
			# seltene Prüfungen gestaffelt: tot, Override (Verkohlen, Zerfall), Sichtebene, zeitweise Abgeschaltete
			if not is_instance_valid(e.walker) or not is_instance_valid(e.probe):
				_entries.remove_at(i + 1)
				continue
			if e.walker.get("is_dead") == true or body.material_override != null or e.probe.material_override != e.probe_mat:
				release(e.walker)
				continue
			if not e.on:
				if _clean(e):
					_resume(e)
				continue
			if e.on and e.probe.material_overlay != null:
				_suspend(e)
				continue
			if body.layers != e.probe.layers:
				body.layers = e.probe.layers
		if not e.on or not body.is_visible_in_tree():
			continue
		# Schlafende Passanten posieren nicht mehr (pedestrian.set_asleep stellt EINMAL die Ruhelage): einmal übertragen, dann ruhen
		var asleep: bool = e.walker.get("asleep") == true
		if asleep and e.slept:
			# Schläft (außerhalb des Bilds, pedestrian.asleep) und ist übertragen: bis zur nächsten Runde dieser Phase parken
			e.parked = true
			_entries.remove_at(i + 1)
			(_parked[e.slow] as Array).append(e)
			continue
		var st: Variant = e.walker.get("anim_stride_self")
		if st != null and int(st) > 1 and (frame + e.slow) % OFFSCREEN_STRIDE != 0:
			continue
		if _prof == 1:
			var ts := Time.get_ticks_usec()
			_sync(e)
			_prof_sync_us += Time.get_ticks_usec() - ts
		else:
			_sync(e)
		e.slept = asleep
		_prof_sync += 1


## Gelenke -> Instanz-Uniforms. Steht die Figur (Wurzel unbewegt), wird der SkinBody um 0,1 mm angestupst: Positionelle Schatten
## (Laternen) zeichnet Godot nur neu, wenn sich in ihrer Reichweite eine Instanz bewegt – sonst blieben Armschwung und Kopfdrehen
## im Laternenschatten stehen.
static func _sync(e: Entry) -> void:
	var rid := e.rid
	var b := e.bones
	for k in 10:
		var q: Quaternion = b[k].quaternion
		RenderingServer.instance_geometry_set_shader_parameter(rid, Q_NAMES[k], Vector4(q.x, q.y, q.z, q.w))
	# Wurzel-Lagen ändern sich selten (Atmen, Hocke, Sitzen): nur bei Änderung schicken
	var t := b[0].position
	if t != e.t0:
		e.t0 = t
		RenderingServer.instance_geometry_set_shader_parameter(rid, T_UPPER, Vector4(t.x, t.y, t.z, 0.0))
	t = b[2].position
	if t != e.t2:
		e.t2 = t
		RenderingServer.instance_geometry_set_shader_parameter(rid, T_HIP_L, Vector4(t.x, t.y, t.z, 0.0))
	t = b[4].position
	if t != e.t4:
		e.t4 = t
		RenderingServer.instance_geometry_set_shader_parameter(rid, T_HIP_R, Vector4(t.x, t.y, t.z, 0.0))
	if _no_nudge:
		return
	var pos := e.walker.global_position
	if pos == e.last_pos:
		e.nudge = not e.nudge
		var xf := e.body.global_transform
		if e.nudge:
			xf.origin.y += 0.0001
		RenderingServer.instance_set_transform(rid, xf)
	e.last_pos = pos


## Gehäuteter Zwilling eines Figuren-Materials: body_skin je Look (am Material gemerkt), head_skin geteilt.
static func _twin_material(mat: Material) -> Material:
	if not (mat is ShaderMaterial):
		return null
	var sm := mat as ShaderMaterial
	if sm.shader == HEAD_SHADER:
		if _head_mat == null:
			_head_mat = sm.duplicate() as ShaderMaterial
			_head_mat.shader = _twin_shader(HEAD_SHADER)
		return _head_mat
	if sm.shader != BODY_SHADER:
		return null
	if sm.has_meta("skin_twin"):
		return sm.get_meta("skin_twin")
	var twin := sm.duplicate() as ShaderMaterial
	twin.shader = _twin_shader(BODY_SHADER)
	sm.set_meta("skin_twin", twin)
	return twin


static func _twin_shader(base: Shader) -> Shader:
	if _twins.has(base):
		return _twins[base]
	var sh := Shader.new()
	sh.code = base.code.replace("shader_type spatial;", "shader_type spatial;\n#define SW2_SKIN")
	_twins[base] = sh
	return sh


static func _arrays(mesh: Mesh) -> Array:
	if _arrays_cache.has(mesh):
		return _arrays_cache[mesh]
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if n.size() != v.size():
		n.resize(v.size())
	if c.size() != v.size():
		c.resize(v.size())
		c.fill(Color.WHITE)
	if idx.is_empty():
		idx.resize(v.size())
		for k in v.size():
			idx[k] = k
	var out := [v, n, c, idx]
	_arrays_cache[mesh] = out
	return out


## values n-mal hintereinander (Verdoppeln statt Schleife je Eckpunkt).
static func _repeat(values: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var out := values.duplicate()
	var want := values.size() * n
	while out.size() < want:
		out.append_array(out)
	out.resize(want)
	return out


static func _build_mesh(items: Array, surfaces: int) -> ArrayMesh:
	var im := ImporterMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	for surf in surfaces:
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var cc := PackedColorArray()
		var ii := PackedInt32Array()
		var c0 := PackedFloat32Array()
		var c1 := PackedFloat32Array()
		var c2 := PackedFloat32Array()
		for it: Array in items:
			if int(it[1]) != surf:
				continue
			var src := _arrays(it[0] as Mesh)
			var off := v.size()
			var cnt: int = (src[0] as PackedVector3Array).size()
			v.append_array(src[0])
			nn.append_array(src[1])
			cc.append_array(src[2])
			var o: Vector3 = it[3]
			var l1: Vector3 = it[4]
			var l2: Vector3 = it[5]
			c0.append_array(_repeat(PackedFloat32Array([o.x, o.y, o.z, float(it[2])]), cnt))
			c1.append_array(_repeat(PackedFloat32Array([l1.x, l1.y, l1.z, l2.z]), cnt))
			c2.append_array(_repeat(PackedFloat32Array([l2.x, l2.y]), cnt))
			var src_idx: PackedInt32Array = src[3]
			var base := ii.size()
			ii.resize(base + src_idx.size())
			for k in src_idx.size():
				ii[base + k] = src_idx[k] + off
		if v.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = nn
		arrays[Mesh.ARRAY_COLOR] = cc
		arrays[Mesh.ARRAY_CUSTOM0] = c0
		arrays[Mesh.ARRAY_CUSTOM1] = c1
		arrays[Mesh.ARRAY_CUSTOM2] = c2
		arrays[Mesh.ARRAY_INDEX] = ii
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", flags)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()
