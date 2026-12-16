extends Node3D
## PIPELINES VORWÄRMEN HINTER DEM LADESCHIRM (Ruckler 2026-11-15, Nutzerwunsch: „Haare und Shader hinter dem Ladeschirm
## vorwärmen und die Rechenspitzen der einzelnen Systeme verteilen“).
##
## GEMESSEN (Fensterläufe 2026-11-15, Free Roam, MSAA 8x): Die Engine übersetzt eine Pipeline erst in dem Bild, in dem ein
## Shader mit einem Netzformat zum ERSTEN MAL gezeichnet wird – je Durchgang eine sofort und blockierend (Zähler
## PIPELINE_COMPILATIONS_DRAW, rund 4–7 ms das Stück) und eine im Hintergrund (…_SPECIALIZATION). Hinter dem Schirm zeichnete
## das Einschwingen nur die Startansicht; alles, was dort nicht im Bild stand, kam erst im Spiel: das erste Bild des
## Aufdeckens (38 Stück, 89 ms), das erste Losscrollen (10–12 Pipelines in einem Bild von 52–60 ms), dazu 1–5 Bilder über
## 33 ms je Kamerafahrt, und im Gefecht der erste Rundum-Schatten einer Explosion (53 Schatten-Pipelines in einem Bild).
##
## DIE KUR: Von jeder Kombination, die im Baum hängt (Knotenart × Netzformat × Shader bzw. Schalterstand des Materials), EINE
## winzige Probe mitten ins Bild der Spielkamera stellen, unter dem Ladeschirm, während der ersten 3D-Bilder des
## Einschwingens (main._warmup_begin/_warmup_end), dann wieder weg. Die Proben teilen Netz und Material mit ihrem Vorbild
## (nichts wird kopiert oder verändert), sind auf ein Fünfhundertstel geschrumpft und hängen 9 m vor der Kamera in der Luft.
## Sie haben keine Kollision, keinen Ton, keinen Zufallszug, keine GI.
## IN GRUPPEN (GROUPS), je Bild eine dazu: Das verteilt die Übersetzungen auf mehrere Bilder – und im Log steht vor jedem
## Bild, welche Gruppe neu dabei ist (stürzt die Engine an einer Probe ab, nennt die letzte Zeile die Gruppe).
##   mesh            MeshInstance3D mit festem Netz (Stadt, Möbel, Wagen, Figurenteile, Effektnetze)
##   label, sprite   Label3D / Sprite3D (ihr Material entsteht aus den Schaltern des Knotens)
##   multimesh       MultiMeshInstance3D (dasselbe MultiMesh, geschrumpft)
##   particles …     GPUParticles3D (dieselben Zeichennetze und Prozessmaterialien, wenige Teilchen auf einen Schlag); darüber
##                   kommen auch die Effekt-Proben der Systeme (Fx.prewarm und Verwandte, 80 m unter der Stadt und damit nie
##                   im Bild) vor die Kamera – beim Einschwingen leben sie noch
##   mesh_fade …     dieselben Netze und MultiMeshes noch einmal DURCHSICHTIG (siehe AUSBLENDEN)
## GLEICH SIND zwei Vorbilder, wenn die Pipeline dieselbe wäre: Netzformat (nicht das Netz), Shader (nicht das Material) –
## bei Standardmaterialien der Stand aller Schalter und Auswahlfelder, denn daraus baut Godot den Shader.
## GEMESSEN DANACH (Fensterlauf 2026-11-15 und Nachmessung 2026-11-16, 230 Proben, Ladeschirm rund 0,5–0,7 s länger):
## blockierende Übersetzungen beim Aufdecken 44 -> 7 (erstes Bild 80–89 -> 46 ms), im Gefecht 11 -> 3; neu übersetzte
## Pipelines zwischen Aufdecken und Messbeginn 120 -> 43, im Stand 10–11 -> 1. Das Bild beim ersten Losscrollen BLIEB damit:
## in der Nachmessung 50,4 ms mit 10 Pipelines (vorher 52–54 ms; die 26 ms des ersten Laufs waren dasselbe Bild mit denselben
## 10 Pipelines in einem schnelleren Lauf).
##
## AUSBLENDEN (Ruckler 2026-11-16, Gruppe mesh_fade + multimesh_fade): Jenes Bild ist das erste GITTER eines Hauses
## (building_interiors._wire_start – Sichtblocker vor einem Agenten oder Haus unter der Maus). Übersetzt werden dabei NICHT
## die Kantenlinien (xray_edges; der Shader ist seit prewarm_wire bekannt), sondern die Teile des Hauses selbst: Sobald
## GeometryInstance3D.transparency über 0 steht, zeichnet die Engine die Instanz im Durchgang der durchsichtigen Flächen, und
## für ein deckendes Material hat sie dort vorab keine Pipeline – je Shader × Netzformat eine, blockierend in dem Bild.
## Dasselbe bei Brückenhälften (Abdeckung, Wrack) und in der Röntgen-Ansicht. Darum steht von jeder Kombination unter einem
## festen Körper der Gebäude-Ebene (_fades) eine ZWEITE Probe mit transparency FADE da.
## Gemessen (zwei Fensterläufe 2026-11-16, Free Roam, 97 Ausblend-Proben): Bild des ersten Gitters 12,7 / 15,3 ms ohne
## blockierende Übersetzung (vorher 26–50 ms mit 5), im ganzen Schwenk 1 statt 13 (der Rest: ScanFx der Polizei an einem
## Wagen, entsteht erst im Spiel, Bild 15 ms). Preis: das Bild dieser Gruppe 0,27 s hinter dem Schirm – und EINMALIG rund
## 8,5 s, wenn der Zwischenspeicher des Treibers die 48 Pipelines noch nie gesehen hat (erster Start nach dem Einbau, nach
## Shader-Änderungen oder einem neuen Treiber; im Spiel wären es dieselben Übersetzungen gewesen, einzeln als Aussetzer).
## KAMERA (2026-11-16): Die Wurzel folgt der Kamera (face). In Missionen springt sie mitten im Vorwärmen zum Trupp (gemessen
## ch01_the_awakened: 178 m im dritten Bild mit Proben; die Gruppen danach übersetzten 23 + 9 + 2 + 60 Pipelines). Vorher
## blieben sie am alten Platz hängen (am Code belegt, nicht gemessen) – vorgewärmt war dann nur die erste Gruppe.
##
## ABSTURZ-FALLE (zwei Fensterläufe 2026-11-15, beide Male Signal 11 an derselben Stelle im Schattendurchgang, im ersten Bild
## mit den Proben): Die Proben WERFEN KEINEN SCHATTEN und zeichnen immer in Detailstufe 0 (lod_bias, siehe _dress). Geschrumpft
## wählt die Engine sonst die gröbste Detailstufe – und im Schattendurchgang liest sie deren Indexliste aus dem SCHATTENNETZ
## des Netzes. Hat das weniger Stufen als das Netz selbst (mesh_lod.add_lods hängt Stufen an, ohne ein vorhandenes
## shadow_mesh anzufassen), greift sie daneben. Das ist die Erklärung, die zu beiden Abstürzen passt – am Einzelnetz belegt
## ist sie nicht. Preis: Pipelines der Schattendurchgänge wärmt das hier NICHT vor.
## NICHT ABGEDECKT: was erst im Spiel entsteht und beim Einschwingen nirgends im Baum hängt (gemessen: ScanFx der Polizei,
## Scheibe/Trümmer des Graviton – dessen erstes Bild 102 ms, davon nur 2 blockierende Pipelines); Schattendurchgänge (siehe oben);
## und die Arten in UNTESTED_GROUPS – gebaut, aber in keinem Fensterlauf geprüft, deshalb aus (SW2_PIPE_WARM_ALL=1 nimmt
## sie dazu: Teilchen mit Schweif oder CPU, Netze mit Blendformen, handgezeichnete Netze, weicher Stoff, gehäutete Netze, dazu
## ein Kegel- und ein Rundumlicht mit Schatten – den ersten Rundum-Schatten wirft im Spiel erst die erste Explosion).
## SCHALTER (Umgebungsvariablen, für Vergleichs- und Prüfläufe): SW2_PIPE_WARM=0/1 aus/an, SW2_PIPE_WARM_SKIP="multimesh,…"
## lässt einzelne Arten weg, SW2_PIPE_WARM_ALL=1 siehe oben.

## So weit vor der Kamera (m) und so stark geschrumpft hängen die Proben
const DISTANCE := 9.0
const SHRINK := 0.002
## So viele 3D-Bilder bleiben alle Proben NACH der letzten Gruppe stehen (Teilchen zeichnen erst im Bild nach ihrem Start)
const FRAMES := 3
## Notbremse: mehr Proben plant prepare nie
const MAX_PROXIES := 4000
const Config = preload("res://scripts/config.gd")
const PARTICLE_AMOUNT := 4
## Netze ohne abfragbares Format (ImmediateMesh): so viele verschiedene je Materialkombination bekommen eine Probe
const OTHER_MESH_PROBES := 2
## Proben zeichnen immer in Detailstufe 0 (lod_bias gegen die Schrumpfung, siehe ABSTURZ-FALLE im Kopf)
const LOD_BIAS := 1000000.0
## Ruckler 2026-11-16: So durchsichtig stehen die Ausblend-Proben (GeometryInstance3D.transparency, siehe AUSBLENDEN im Kopf).
## Der Wert ist gleich – unter 0,999 Deckkraft zeichnet die Engine die Instanz im Durchgang der durchsichtigen Flächen.
const FADE := 0.5
## Reihenfolge der Gruppen (main stellt je Bild eine auf)
const GROUPS: Array[Array] = [
	["mesh"],
	["label", "sprite"],
	["multimesh"],
	["particles"],
	["particles_custom"],
	["mesh_fade", "multimesh_fade"],
]
## Gebaut, aber in keinem Fensterlauf geprüft – nur mit SW2_PIPE_WARM_ALL=1
const UNTESTED_GROUPS: Array[Array] = [
	["cpu particles"],
	["particles_trail"],
	["mesh_blend"],
	["mesh_other"],
	["mesh_soft"],
	["skin"],
	["cone"],
	["omni"],
]

## Aus (SW2_PIPE_WARM=0) = main stellt keine Proben auf
static var enabled := OS.get_environment("SW2_PIPE_WARM") != "0"
## Arten, die nicht aufgestellt werden
static var skip_kinds: PackedStringArray = OS.get_environment("SW2_PIPE_WARM_SKIP").split(",", false)
## Auch die ungeprüften Gruppen aufstellen (Prüfläufe)
static var with_untested := OS.get_environment("SW2_PIPE_WARM_ALL") == "1"

## Proben je Art (für die Logzeile)
var stats := {}
## Dauer von prepare in ms
var plan_ms := 0.0

var _plans := {}        # Art -> Array der Vorbilder (Knoten)
var _planned := 0
var _keys := {}         # Schlüssel einer Kombination -> true
var _mat_keys := {}     # Material-ID -> Schlüssel
var _mesh_keys := {}    # Netz-ID -> Schlüssel
var _flag_props := {}   # Klasse -> [Namen der Schalter/Auswahlfelder, Namen der Objektfelder]
var _other_meshes := {} # Schlüssel -> Zahl der Proben mit handgezeichnetem Netz
var _eye := Transform3D.IDENTITY
var _camera: Camera3D            # Ruckler 2026-11-16: die Proben folgen ihr (siehe face)
var _fields: Array[GPUParticlesCollisionHeightField3D] = []   # Höhenfelder im Baum (siehe refresh_height_fields)
## So oft und so weit (m) musste die Wurzel der Kamera nachrücken (für die Logzeile; in Missionen springt die Kamera zum Trupp)
var follow_moves := 0
var follow_metres := 0.0
var _groups: Array[Array] = []   # GROUPS, mit SW2_PIPE_WARM_ALL dazu UNTESTED_GROUPS
var _kinds := {}                 # Arten, die aufgestellt werden -> true


func _init() -> void:
	name = "PipelineWarmup"
	# Ruckler 2026-11-16: als Letzter im Bild der Kamera nachrücken (_process), auch wenn der Baum pausiert
	process_priority = 4096
	process_mode = Node.PROCESS_MODE_ALWAYS
	_groups.assign(GROUPS)
	if with_untested:
		_groups.append_array(UNTESTED_GROUPS)
	for group: Array in _groups:
		for kind: String in group:
			if not skip_kinds.has(kind):
				_kinds[kind] = true


## Baum unter root absuchen und je Kombination ein Vorbild vormerken; die Proben selbst stellt add_group auf. Der Knoten muss
## schon im Baum hängen (in derselben Welt wie die Kamera). Liefert die Zahl der vorgemerkten Proben.
func prepare(root: Node, camera: Camera3D) -> int:
	if root == null or camera == null or not is_inside_tree() or not camera.is_inside_tree():
		return 0
	var started := Time.get_ticks_usec()
	var world := camera.get_world_3d()
	_camera = camera
	face()
	follow_moves = 0
	follow_metres = 0.0
	var stack: Array[Node] = [root]
	# Ruckler 2026-11-16: neben dem Stapel her, je Knoten 1 = hängt unter einem Körper, den das Spiel ausblendet (_fades)
	var fades := PackedByteArray([0])
	while not stack.is_empty() and _planned < MAX_PROXIES:
		var node: Node = stack.pop_back()
		var last := fades.size() - 1
		var fade := fades[last]
		fades.resize(last)
		if node == self:
			continue
		# Fremde Welten (Porträts, Hologramme, Menüs in eigenen SubViewports) zeichnen in andere Bildpuffer – nicht unser Fall
		if node is Viewport and (node as Viewport).find_world_3d() != world:
			continue
		if fade == 0 and _fades(node):
			fade = 1
		if node is VisualInstance3D:
			_plan(node as VisualInstance3D, fade == 1)
		stack.append_array(node.get_children())
		for i in stack.size() - fades.size():
			fades.append(fade)
	plan_ms = (Time.get_ticks_usec() - started) / 1000.0
	return _planned


## Ruckler 2026-11-16 (Fund des Gegenlesens): Die Wurzel 9 m vor die AKTUELLE Kamera setzen. Früher geschah das einmal in
## prepare – in Missionen springt die Kamera aber mitten im Vorwärmen zum Trupp (mission_runner._place_squad), und alle
## später aufgestellten Gruppen hingen dann, wo niemand hinsah: nicht gezeichnet, nicht vorgewärmt. Jetzt vor jeder Gruppe
## (add_group), von main vor jedem Nachlaufbild und in jedem Bild als Letzter (_process, nach dem Kamerawagen).
func face() -> void:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree() or not is_inside_tree():
		return
	_eye = _camera.global_transform
	var want := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * SHRINK), _eye.origin - _eye.basis.z * DISTANCE)
	var now := global_transform
	if now.is_equal_approx(want):
		return
	follow_moves += 1
	follow_metres += now.origin.distance_to(want.origin)
	global_transform = want
	# Die Lichter der ungeprüften Gruppen hängen top_level – sie rücken von Hand mit
	var cone := get_node_or_null("WarmCone") as Node3D
	if cone != null:
		cone.global_transform = Transform3D(_eye.basis.orthonormalized(), want.origin + _eye.basis.z * 1.2)
	var omni := get_node_or_null("WarmOmni") as Node3D
	if omni != null:
		omni.global_transform = Transform3D(Basis.IDENTITY, want.origin + _eye.basis.y.normalized() * 0.8)


func _process(_delta: float) -> void:
	face()


## Ruckler 2026-11-16 (Fund des Gegenlesens): Das Regen-Höhenfeld (rain.gd, zeichnet sich nur neu, wenn es sich bewegt)
## kann die Proben in seine Höhenkarte gezeichnet haben – sie blieben als winzige Spur in der Luft, bis die Kamera das
## nächste Mal fährt. main ruft das NACH dem Aushängen der Proben: jedes Feld einmal neu zeichnen lassen (ein Tiefenbild).
func refresh_height_fields() -> void:
	for field in _fields:
		if is_instance_valid(field) and field.is_inside_tree():
			RenderingServer.particles_collision_height_field_update(field.get_base())


func group_count() -> int:
	return _groups.size()


func group_label(index: int) -> String:
	return "+".join(PackedStringArray(_groups[index]))


## Die Proben einer Gruppe aufstellen (zusätzlich zu den schon stehenden). Liefert ihre Zahl.
func add_group(index: int) -> int:
	if index < 0 or index >= _groups.size() or not is_inside_tree():
		return 0
	face()
	var made := 0
	for kind: String in _groups[index]:
		if not _kinds.has(kind):
			continue
		var count := 0
		if kind == "cone":
			_add_cone()
			count = 1
		elif kind == "omni":
			_add_omni()
			count = 1
		else:
			for src: Variant in _plans.get(kind, []):
				if is_instance_valid(src) and (src as Node).is_inside_tree() and _build(kind, src as VisualInstance3D):
					count += 1
		if count > 0:
			stats[kind] = count
		made += count
	return made


## Kurzfassung des Plans für das Log: "212 Kombinationen (mesh 151, multimesh 20, …) in 104 ms"
func plan_summary() -> String:
	var parts := PackedStringArray()
	for kind: String in _plans.keys():
		parts.append("%s %d" % [kind, (_plans[kind] as Array).size()])
	return "%d Kombinationen (%s) in %.0f ms" % [_planned, ", ".join(parts), plan_ms]


# ==============================================================================
#  PLAN: welches Vorbild steht für welche Kombination?
# ==============================================================================

func _plan(node: VisualInstance3D, fade := false) -> void:
	if node is MeshInstance3D:   # auch SoftBody3D
		_plan_mesh(node as MeshInstance3D, fade)
	elif node is MultiMeshInstance3D:
		var multi := (node as MultiMeshInstance3D).multimesh
		if multi == null or multi.mesh == null or multi.instance_count == 0:
			return
		var key := "MM|%s|%d%d%d" % [_mesh_key(multi.mesh), int(multi.use_colors), int(multi.use_custom_data),
			multi.transform_format]
		key += _surface_keys(multi.mesh, (node as MultiMeshInstance3D).material_override)
		_note("multimesh", key, node)
		if fade:
			_note("multimesh_fade", "F|" + key, node)
	elif node is GPUParticlesCollisionHeightField3D:
		_fields.append(node as GPUParticlesCollisionHeightField3D)
	elif node is GPUParticles3D:
		_plan_particles(node as GPUParticles3D)
	elif node is CPUParticles3D:
		var cpu := node as CPUParticles3D
		if cpu.mesh != null:
			_note("cpu particles", "CP|" + _mesh_key(cpu.mesh) + _surface_keys(cpu.mesh, cpu.material_override), node)
	elif node is Label3D:
		var label := node as Label3D
		_note("label", "L3|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [label.billboard, label.alpha_cut, int(label.shaded),
			int(label.double_sided), int(label.no_depth_test), int(label.fixed_size), label.texture_filter,
			label.alpha_antialiasing_mode, int(label.outline_size > 0),
			label.font.get_instance_id() if label.font != null else 0], node)
	elif node is Sprite3D:
		var sprite := node as Sprite3D
		if sprite.texture != null and not (sprite.texture is ViewportTexture):
			_note("sprite", "S3|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [sprite.billboard, sprite.alpha_cut, int(sprite.shaded),
				int(sprite.double_sided), int(sprite.no_depth_test), int(sprite.fixed_size), sprite.texture_filter,
				sprite.alpha_antialiasing_mode, int(sprite.transparent)], node)


## Ruckler 2026-11-16: Blendet das Spiel aus, was unter diesem Knoten hängt? Alles unter einem festen Körper der
## Gebäude-Ebene (Häuser samt Aufsatz, Pfeiler, Kioske, Brückenhälften – building_interiors nimmt als Sichtblocker jeden
## davon, siehe _wire_root) und unter den Wahrzeichen der Röntgen-Ansicht.
func _fades(node: Node) -> bool:
	if node is CollisionObject3D:
		return ((node as CollisionObject3D).collision_layer & Config.LAYER_BUILDINGS) != 0
	return node.is_in_group("xray_buildings")


func _plan_mesh(src: MeshInstance3D, fade := false) -> void:
	var mesh := src.mesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var kind := "mesh"
	var key := "MI|" + _mesh_key(mesh)
	for i in mesh.get_surface_count():
		key += "|" + _mat_key(src.get_active_material(i))
	if src.material_overlay != null:
		key += "|ov" + _mat_key(src.material_overlay)
	if src is SoftBody3D:
		kind = "mesh_soft"
	elif _bones_of(src) != null:
		# Gehäutet zeichnet die Engine aus eigenen Puffern der Instanz – anderes Format, eigene Pipeline
		kind = "skin"
		key += "|skin"
	elif not (mesh is ArrayMesh or mesh is PrimitiveMesh):
		# Handgezeichnete Netze verraten ihr Format nicht: bis zu OTHER_MESH_PROBES verschiedene je Materialkombination
		kind = "mesh_other"
		var seen := int(_other_meshes.get(key, 0))
		if seen >= OTHER_MESH_PROBES:
			return
		_other_meshes[key] = seen + 1
		key += "#%d" % seen
	elif mesh is ArrayMesh and (mesh as ArrayMesh).get_blend_shape_count() > 0:
		kind = "mesh_blend"
	_note(kind, key, src)
	# Ruckler 2026-11-16: dieselbe Kombination noch einmal durchsichtig (siehe AUSBLENDEN im Kopf) – nur die geprüfte Art
	if fade and kind == "mesh":
		_note("mesh_fade", "F|" + key, src)


func _plan_particles(src: GPUParticles3D) -> void:
	if src.process_material == null or src.draw_passes <= 0:
		return
	var key := "GP|%d|%s" % [int(src.trail_enabled), _process_key(src.process_material)]
	var any := false
	for i in src.draw_passes:
		var mesh := src.get_draw_pass_mesh(i)
		if mesh == null:
			continue
		any = true
		key += "|" + _mesh_key(mesh) + _surface_keys(mesh, src.material_override)
	if not any:
		return
	var kind := "particles"
	if src.trail_enabled:
		kind = "particles_trail"
	elif not (src.process_material is ParticleProcessMaterial):
		kind = "particles_custom"
	_note(kind, key, src)


func _note(kind: String, key: String, src: Node) -> void:
	# Eine Art, die nicht aufgestellt wird, belegt den Schlüssel nicht – ein Vorbild anderer Art darf ihn noch bekommen
	if not _kinds.has(kind) or _keys.has(key):
		return
	_keys[key] = true
	if not _plans.has(kind):
		_plans[kind] = []
	(_plans[kind] as Array).append(src)
	_planned += 1


## Skelett eines gehäuteten Netzes – null, wenn das Netz keine Knochen trägt oder keines dranhängt
func _bones_of(src: MeshInstance3D) -> Skeleton3D:
	var mesh := src.mesh
	if not (mesh is ArrayMesh) or src.skeleton.is_empty():
		return null
	if ((mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES) == 0:
		return null
	return src.get_node_or_null(src.skeleton) as Skeleton3D


# ==============================================================================
#  PROBEN
# ==============================================================================

func _build(kind: String, src: VisualInstance3D) -> bool:
	if src is MeshInstance3D:
		return _mesh_probe(src as MeshInstance3D, kind == "skin", kind == "mesh_fade")
	if src is MultiMeshInstance3D:
		return _multimesh_probe(src as MultiMeshInstance3D, kind == "multimesh_fade")
	if src is GPUParticles3D:
		return _particles_probe(src as GPUParticles3D)
	if src is CPUParticles3D:
		return _cpu_particles_probe(src as CPUParticles3D)
	if src is Label3D:
		return _label_probe(src as Label3D)
	if src is Sprite3D:
		return _sprite_probe(src as Sprite3D)
	return false


func _mesh_probe(src: MeshInstance3D, skinned: bool, faded := false) -> bool:
	var mesh := src.mesh
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	var bones: Skeleton3D = _bones_of(src) if skinned else null
	if skinned and bones == null:
		return false
	var probe := MeshInstance3D.new()
	probe.mesh = mesh
	if src.material_override != null:
		probe.material_override = src.material_override
	else:
		for i in mini(src.get_surface_override_material_count(), mesh.get_surface_count()):
			var own := src.get_surface_override_material(i)
			if own != null:
				probe.set_surface_override_material(i, own)
	probe.material_overlay = src.material_overlay
	_dress(probe, src)
	if faded:
		probe.transparency = FADE
	add_child(probe)
	if bones != null:
		probe.skin = src.skin
		probe.skeleton = probe.get_path_to(bones)
	return true


func _multimesh_probe(src: MultiMeshInstance3D, faded := false) -> bool:
	if src.multimesh == null:
		return false
	var probe := MultiMeshInstance3D.new()
	probe.multimesh = src.multimesh
	probe.material_override = src.material_override
	_dress(probe, src)
	if faded:
		probe.transparency = FADE
	add_child(probe)
	return true


func _particles_probe(src: GPUParticles3D) -> bool:
	if src.process_material == null:
		return false
	var probe := GPUParticles3D.new()
	probe.emitting = false
	probe.process_material = src.process_material
	probe.draw_passes = src.draw_passes
	for i in src.draw_passes:
		probe.set_draw_pass_mesh(i, src.get_draw_pass_mesh(i))
	probe.draw_skin = src.draw_skin
	probe.material_override = src.material_override
	probe.amount = mini(maxi(src.amount, 1), PARTICLE_AMOUNT)
	probe.lifetime = 2.0
	probe.explosiveness = 1.0   # alle Teilchen sofort – in drei Bildern käme sonst keines
	probe.one_shot = false
	probe.local_coords = true   # bleiben bei der Probe (und damit geschrumpft im Bild)
	probe.trail_enabled = src.trail_enabled
	probe.trail_lifetime = src.trail_lifetime
	probe.transform_align = src.transform_align
	probe.visibility_aabb = AABB(Vector3(-200.0, -200.0, -200.0), Vector3(400.0, 400.0, 400.0))
	_dress(probe, src)
	add_child(probe)
	probe.emitting = true
	return true


func _cpu_particles_probe(src: CPUParticles3D) -> bool:
	if src.mesh == null:
		return false
	var probe := CPUParticles3D.new()
	probe.emitting = false
	probe.mesh = src.mesh
	probe.material_override = src.material_override
	probe.amount = PARTICLE_AMOUNT
	probe.lifetime = 2.0
	probe.explosiveness = 1.0
	probe.one_shot = false
	probe.local_coords = true
	_dress(probe, src)
	add_child(probe)
	probe.emitting = true
	return true


func _label_probe(src: Label3D) -> bool:
	var probe := Label3D.new()
	probe.text = "8"
	probe.font = src.font
	probe.font_size = src.font_size
	probe.outline_size = src.outline_size
	probe.pixel_size = src.pixel_size
	probe.billboard = src.billboard
	probe.alpha_cut = src.alpha_cut
	probe.alpha_scissor_threshold = src.alpha_scissor_threshold
	probe.alpha_antialiasing_mode = src.alpha_antialiasing_mode
	probe.shaded = src.shaded
	probe.double_sided = src.double_sided
	probe.no_depth_test = src.no_depth_test
	probe.fixed_size = src.fixed_size
	probe.texture_filter = src.texture_filter
	probe.render_priority = src.render_priority
	probe.outline_render_priority = src.outline_render_priority
	_dress(probe, src)
	add_child(probe)
	return true


func _sprite_probe(src: Sprite3D) -> bool:
	if src.texture == null:
		return false
	var probe := Sprite3D.new()
	probe.texture = src.texture
	probe.pixel_size = src.pixel_size
	probe.billboard = src.billboard
	probe.alpha_cut = src.alpha_cut
	probe.alpha_scissor_threshold = src.alpha_scissor_threshold
	probe.alpha_antialiasing_mode = src.alpha_antialiasing_mode
	probe.transparent = src.transparent
	probe.shaded = src.shaded
	probe.double_sided = src.double_sided
	probe.no_depth_test = src.no_depth_test
	probe.fixed_size = src.fixed_size
	probe.texture_filter = src.texture_filter
	probe.render_priority = src.render_priority
	_dress(probe, src)
	add_child(probe)
	return true


## Was für jede Probe gilt: die Sichtebenen ihres Vorbilds; KEIN Schattenwurf und immer Detailstufe 0 (ABSTURZ-FALLE im
## Kopf); nie GI – die Probe soll in keiner SDFGI-Kaskade landen.
func _dress(probe: GeometryInstance3D, src: GeometryInstance3D) -> void:
	probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	probe.lod_bias = LOD_BIAS
	probe.layers = src.layers
	probe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## Schwaches Kegellicht mit Schatten (wie die Laternen), blickt entlang der Kamera auf die Proben. top_level – die
## Schrumpfung gilt nicht für das Licht. Reichweite 2,5 m, mitten in der Luft: Es trifft nur die Proben.
func _add_cone() -> void:
	var cone := SpotLight3D.new()
	cone.name = "WarmCone"
	cone.top_level = true
	cone.spot_range = 2.5
	cone.spot_angle = 40.0
	cone.light_energy = 0.01
	cone.light_specular = 0.0
	cone.light_volumetric_fog_energy = 0.0
	cone.shadow_enabled = true
	add_child(cone)
	cone.global_transform = Transform3D(_eye.basis.orthonormalized(), global_position + _eye.basis.z * 1.2)


## Schwaches Rundumlicht mit Schatten (Würfelkarte wie Fx.shadow_flash) dicht über den Proben.
func _add_omni() -> void:
	var omni := OmniLight3D.new()
	omni.name = "WarmOmni"
	omni.top_level = true
	omni.omni_range = 2.5
	omni.light_energy = 0.01
	omni.light_specular = 0.0
	omni.light_volumetric_fog_energy = 0.0
	omni.shadow_enabled = true
	add_child(omni)
	omni.global_transform = Transform3D(Basis.IDENTITY, global_position + _eye.basis.y.normalized() * 0.8)


# ==============================================================================
#  SCHLÜSSEL: wann wäre die Pipeline dieselbe?
# ==============================================================================

## Netz: sein FORMAT je Fläche (welche Felder, wie gepackt) und die Grundform – nicht das Netz selbst.
func _mesh_key(mesh: Mesh) -> String:
	var id := mesh.get_instance_id()
	if _mesh_keys.has(id):
		return _mesh_keys[id]
	var key := ""
	if mesh is ArrayMesh:
		var array_mesh := mesh as ArrayMesh
		for i in array_mesh.get_surface_count():
			key += "%x.%d," % [array_mesh.surface_get_format(i), array_mesh.surface_get_primitive_type(i)]
		if array_mesh.get_blend_shape_count() > 0:
			key += "b"
		if array_mesh.shadow_mesh != null and array_mesh.shadow_mesh != array_mesh:
			key += "s(" + _mesh_key(array_mesh.shadow_mesh) + ")"
	elif mesh is PrimitiveMesh:
		key = mesh.get_class() + ("+uv2" if (mesh as PrimitiveMesh).add_uv2 else "")
	else:
		key = mesh.get_class()   # Format unbekannt, siehe OTHER_MESH_PROBES in _plan_mesh
	_mesh_keys[id] = key
	return key


## Materialien aller Flächen eines Netzes (override schlägt das Material der Fläche)
func _surface_keys(mesh: Mesh, override: Material) -> String:
	var key := ""
	for i in mesh.get_surface_count():
		key += "|" + _mat_key(override if override != null else mesh.surface_get_material(i))
	return key


## Material: sein SHADER. ShaderMaterial = das Shader-Objekt; Standardmaterial = Stand aller Schalter und Auswahlfelder
## (daraus baut Godot den Shader – Farben, Zahlen und Texturen ändern ihn nicht); dazu die Kette der next_pass.
func _mat_key(mat: Material) -> String:
	if mat == null:
		return "-"
	var id := mat.get_instance_id()
	if _mat_keys.has(id):
		return _mat_keys[id]
	var key := ""
	if mat is ShaderMaterial:
		var shader := (mat as ShaderMaterial).shader
		key = "S%d" % (shader.get_instance_id() if shader != null else 0)
	elif mat is BaseMaterial3D:
		key = "B" + _flags_of(mat, "BaseMaterial3D", false)
	else:
		key = "%s%d" % [mat.get_class(), id]
	if mat.next_pass != null and mat.next_pass != mat:
		key += ">" + _mat_key(mat.next_pass)
	_mat_keys[id] = key
	return key


## Prozessmaterial der Teilchen: eigener Shader = sein Objekt; ParticleProcessMaterial = Schalter, Auswahlfelder und WELCHE
## Kurven/Texturen gesetzt sind (jede schaltet ein Stück Code zu).
func _process_key(mat: Material) -> String:
	var id := mat.get_instance_id()
	if _mat_keys.has(id):
		return _mat_keys[id]
	var key := ""
	if mat is ShaderMaterial:
		var shader := (mat as ShaderMaterial).shader
		key = "S%d" % (shader.get_instance_id() if shader != null else 0)
	elif mat is ParticleProcessMaterial:
		key = "P" + _flags_of(mat, "ParticleProcessMaterial", true)
	else:
		key = "%s%d" % [mat.get_class(), id]
	_mat_keys[id] = key
	return key


## Stand aller bool- und int-Felder einer Klasse (ohne geerbte), auf Wunsch dazu „gesetzt/leer“ je Objektfeld – als Hash.
func _flags_of(res: Object, cls: String, with_objects: bool) -> String:
	if not _flag_props.has(cls):
		var flags: Array[StringName] = []
		var objects: Array[StringName] = []
		for info: Dictionary in ClassDB.class_get_property_list(cls, true):
			var type := int(info.get("type", TYPE_NIL))
			if type == TYPE_BOOL or type == TYPE_INT:
				flags.append(StringName(str(info.get("name", ""))))
			elif type == TYPE_OBJECT:
				objects.append(StringName(str(info.get("name", ""))))
		_flag_props[cls] = [flags, objects]
	var lists: Array = _flag_props[cls]
	var values: Array = []
	for pname: StringName in lists[0]:
		values.append(res.get(pname))
	if with_objects:
		for pname: StringName in lists[1]:
			values.append(res.get(pname) != null)
	return str(values.hash())
