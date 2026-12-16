extends RefCounted
## dissolve_fx.gd – MOLECULAR DISSOLVER (MD-9): Das Opfer zerfällt zu Staub (Wunsch 2026-09-26: „der Auflöse-Effekt
## soll einfach geil sein“). Ablauf ab dem Stoß (combat.dissolve_now, der Tote steht erstarrt: walker.freeze_on_death):
##   0,00        STICH: greller Blitz an der Einstichstelle, eine Kugel fällt in sich zusammen, kurzes Licht. (Fx.sparks
##               flog raus: Die 5-cm-Leuchtwürfel lagen als grelle Kugeln auf dem Boden – Funken macht der Staub selbst.)
##   0,00–0,14   VERKRAMPFEN: Der Körper bäumt sich auf – Oberkörper und Kopf nach hinten, Arme gespreizt – und hebt
##               ein paar Zentimeter vom Boden ab (_seize). Die Stelle um den Einstich glüht schon.
##   0,12–1,82   ZERFALL: Die Oberfläche bricht in Molekülzellen auf (shaders/md_dissolve.gdshaderinc): Vor der Front
##               glüht das Zellgitter, an der Front brennt ein weißglühender Saum, dahinter ist nichts mehr. Die Front
##               beginnt langsam am Einstich und frisst sich dann immer schneller durch den ganzen Körper (FRONT_EASE).
##               Genau dort reißen die Staubteilchen ab (md_dust_process.gdshader): weißglühend, dann in der Farbe der
##               Kleidung, dann Asche; der Staub weht davon, die schwere Asche rieselt zu Boden, Funken spritzen.
##               Zwischendurch knistern Entladungen über den Körper (Bindungen, die brechen).
##   ~1,2        ASCHE: ein dunkler Brandfleck mit cyanfarben verglühendem Rand am Boden (Marks.scorch_mark).
##   ~1,9        Der Körper ist weg und wird aus der Welt genommen (crowd.remove_person). Staub und Asche am Boden
##               laufen noch ein paar Sekunden weiter und verglimmen.
##
## WARUM material_override UND NICHT overlay: Ein Overlay kann die Figur darunter nicht verschwinden lassen. Also bekommt
## jedes Teil für die Dauer des Zerfalls ein eigenes Material (shaders/md_figure*.gdshader), das die Figuren-Materialien
## nachbildet und dazu die Löcher ausstanzt (discard, bleibt deckend: Schatten und Umrisse folgen den Löchern). Die
## Figuren-Materialien selbst sind geteilt und gecacht – an ihnen wird nichts geändert. Je Opfer entsteht EIN
## ShaderMaterial je Grundmaterial (rund ein Dutzend), alle am selben Shader.
## Das Gesicht (face_marks, eigener Shader) und andere Teile ohne nachbildbares Material werden ausgeblendet, sobald die
## Front sie erreicht – sie sind Millimeter dünn, das Zellgitter des Kopfes darunter übernimmt.
##
## ZEITPLAN AM HOST (combat), NICHT am Opfer: Der Tote kann schlafen gelegt werden (activity_manager) und wird am Ende
## freigegeben. Jeder Schritt prüft is_instance_valid. Die Teilchen hängen ebenfalls am Host (top_level) und überleben
## das Freigeben des Körpers.

const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const FigureSkin = preload("res://scripts/characters/figure_skin.gd")
const BODY_SHADER := preload("res://shaders/md_figure.gdshader")
const BODY_SHADER_2S := preload("res://shaders/md_figure_2s.gdshader")
const DUST_PROCESS := preload("res://shaders/md_dust_process.gdshader")
const DUST_DRAW := preload("res://shaders/md_dust_draw.gdshader")

# --- Zeitplan (Sekunden ab dem Stich) ------------------------------------------------------------------------
const SEIZE_TIME := 0.14      # so schnell bäumt sich der Körper auf
const FRONT_START := 0.12     # ab hier frisst sich die Front durch
const FRONT_TIME := 1.7       # ... und ist nach so langer Zeit durch
const FRONT_EASE := 1.6       # Exponent: langsam am Einstich, dann immer schneller
const TAIL := 0.12            # danach wird der Körper entfernt
const ASH_AT := 0.65          # Anteil der Front, bei dem der Brandfleck erscheint
const CRACKLE_AT := [0.3, 0.62, 0.95, 1.3]   # Entladungen über den Körper
const LIFT := 0.05            # so weit hebt der Krampf den Körper vom Boden
const DUST_AT := 0.15         # Staubpunkte ziehen, wenn der Krampf steht (die Punkte sollen auf der Haltung liegen)

# --- Front (muss zu md_dissolve.gdshaderinc passen) -----------------------------------------------------------
const CELLS := 7.0            # md_cells
const JITTER := 0.28          # md_jitter
const FRONT_FROM := -0.05     # Front beginnt knapp VOR dem Einstich: erst glüht die Stelle, dann öffnet sie sich

# --- Staub ------------------------------------------------------------------------------------------------------
const DENSITY := 950.0        # Teilchen je m² geschätzter Oberfläche
const MAX_PARTICLES := 2600
const TEX_WIDTH := 64
const SPARK_SHARE := 0.07
const ASH_SHARE := 0.24
const DUST_SIZE := 0.03       # m, wächst in der Ferne auf mindestens ~2 Bildpunkte (md_dust_draw.min_pixels)
const DUST_TAIL := 6.0        # so lange lebt der Staub nach der letzten Freigabe noch (das Aschehäufchen liegt so lange)

# --- Farben und Licht (Helligkeitsbudget: Gedächtnis look-lighting-pipeline) ----------------------------------
const COLOR := Color(0.3, 0.85, 1.0)          # Signatur des MD-9: elektrisches Cyan
const HOT := Vector3(0.55, 1.0, 0.95)         # linear, wie md_hot
## Licht klein halten: Nachts auf nassem Asphalt brannten 3,5 bzw. 2,0 riesige weiße Flecken ins Testbild.
const LIGHT_ENERGY := 1.3
const LIGHT_RANGE := 3.5
const STAB_LIGHT := 2.0

const META := "dissolve_fx"

static var _mesh_data := {}      # Mesh -> [Positionen, Normalen, Indizes] (die Figuren-Meshes sind geteilt)
static var _texture_color := {}  # Textur -> Durchschnittsfarbe (Flecktarn)
static var _draw_mesh: QuadMesh  # geteilt: ein Blättchen mit dem Zeichen-Material


## Den Zerfall von target abspielen. host: combat (Node3D, verarbeitet immer); wound: Einstichpunkt (Welt);
## push: Stoßrichtung (waagerecht, vom Agenten weg); crowd: crowd_spawner (remove_person), darf null sein.
static func start(host: Node3D, target: Node3D, wound: Vector3, push: Vector3, crowd) -> void:
	if host == null or not is_instance_valid(host) or target == null or not is_instance_valid(target):
		return
	if target.has_meta(META):
		return
	FigureSkin.release(target)   # gehäuteter Körperkern (figure_skin.gd): zerfallen die starren Teile
	var feet := target.global_position
	var meshes: Array = []
	_collect(target, meshes)
	var materials := {}      # Grundmaterial -> ShaderMaterial
	var hide_later: Array = []   # [Mesh, Abstand zum Einstich]: ohne nachbildbares Material
	var sample_from: Array = []  # [Mesh, Grundmaterial] für den Staub
	for item in meshes:
		var mesh := item as MeshInstance3D
		# Wärme-Markierung (Röntgen/Infrarot) und Bekehrungs-Leuchten runter: Ein Overlay zeichnet die ganze Figur
		# unabhängig vom discard darunter – der Körper stünde sonst unversehrt da und verschwände am Ende auf einmal.
		# vision_modes markiert Zerfallende nicht neu (Meta dissolving).
		mesh.material_overlay = null
		if mesh.has_meta("base_overlay"):
			mesh.remove_meta("base_overlay")
		var base: Material = mesh.material_override
		if base == null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
			base = mesh.get_active_material(0)
		if base != null and not (base is StandardMaterial3D) and mesh.has_meta("std_twin"):
			base = mesh.get_meta("std_twin") as Material   # echter Kopf (head_skin, ein Material für alle): zerfällt wie die Haut
		if base is StandardMaterial3D:
			if not materials.has(base):
				materials[base] = _dissolve_material(base as StandardMaterial3D, wound)
			mesh.material_override = materials[base]
			if mesh.is_visible_in_tree():
				sample_from.append([mesh, base])
		else:
			hide_later.append([mesh, _center(mesh).distance_to(wound)])
	var reach := _reach(meshes, wound)
	var state := {"materials": materials.values(), "hide": hide_later, "reach": reach, "points": []}
	target.set_meta(META, state)

	# STICH
	Fx.flash(host, wound, COLOR, STAB_LIGHT, 5.0, 0.25)
	Fx.sphere(host, wound, 0.26, 0.03, COLOR, 0.22, 1.6, 0.9)
	Fx.muzzle_flash(host, wound, -push, COLOR, 0.3)   # Energie spritzt aus der Wunde zurück zum Angreifer
	Fx.flash(host, wound + Vector3.UP * 0.2, COLOR, LIGHT_ENERGY, LIGHT_RANGE, FRONT_START + FRONT_TIME)
	_seize(host, target)

	var total := FRONT_START + FRONT_TIME + TAIL
	var tween := host.create_tween().set_parallel(true)
	tween.tween_method(func(t: float) -> void: _step(t, target, state, wound), 0.0, total, total)
	tween.tween_callback(func() -> void: _spawn_dust(host, target, sample_from, wound, reach, feet.y, state)) \
		.set_delay(DUST_AT)
	for at: float in CRACKLE_AT:
		tween.tween_callback(func() -> void: _crackle(host, state, at)).set_delay(at)
	tween.tween_callback(func() -> void: Marks.scorch_mark(host, feet + Vector3.UP * 0.02, Vector3.UP, 0.85, COLOR)) \
		.set_delay(FRONT_START + FRONT_TIME * ASH_AT)
	tween.chain().tween_callback(func() -> void: _finish(target, crowd))


## Shader und Teilchen beim Start übersetzen (wie conversion_fx.prewarm): eine Sonde unter der Stadt mit dem
## Körper-Material (ein- und beidseitig, mit Schatten – die discard-Variante des Schattens soll mit) und ein kleines
## Teilchensystem mit beiden Staub-Shadern.
static func prewarm(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var probe_pos := Vector3(0.0, -80.0, 0.0)
	var base := StandardMaterial3D.new()
	base.albedo_color = Color(0.5, 0.5, 0.5)
	for shader: Shader in [BODY_SHADER, BODY_SHADER_2S]:
		var mat := _dissolve_material(base, probe_pos)
		mat.shader = shader
		mat.set_shader_parameter("md_front", 0.1)
		var probe := MeshInstance3D.new()
		probe.mesh = FigureMeshes.head()
		probe.material_override = mat
		probe.top_level = true
		probe.position = probe_pos
		parent.add_child(probe)
		var tween := probe.create_tween()
		tween.tween_interval(0.5)
		tween.tween_callback(probe.queue_free)
	var data := PackedFloat32Array()
	data.resize(TEX_WIDTH * 4)
	var img := Image.create_from_data(TEX_WIDTH, 1, false, Image.FORMAT_RGBAF, data.to_byte_array())
	var tex := ImageTexture.create_from_image(img)
	var particles := _particles(tex, tex, tex, 4, 1.0, probe_pos.y)
	parent.add_child(particles)
	particles.global_position = probe_pos
	particles.emitting = true
	var t2 := particles.create_tween()
	t2.tween_interval(0.6)
	t2.tween_callback(particles.queue_free)


# ==============================================================================
#  ABLAUF
# ==============================================================================

static func _step(t: float, target: Node3D, state: Dictionary, wound: Vector3) -> void:
	if not is_instance_valid(target):
		return
	var front := _front_at(t, float(state["reach"]))
	var heat := smoothstep(0.0, 0.12, t)
	for item in state["materials"]:
		var mat := item as ShaderMaterial
		mat.set_shader_parameter("md_front", front)
		mat.set_shader_parameter("md_heat", heat)
	for entry: Array in state["hide"]:
		var mesh = entry[0]
		if is_instance_valid(mesh) and (mesh as Node3D).visible and front >= float(entry[1]) - 0.05:
			(mesh as Node3D).visible = false
	# Zittern im Krampf: kaum sichtbar, aber der Körper wirkt nicht wie eingefroren
	var upper = target.rig.get("upper") if not target.rig.is_empty() else null
	if upper is Node3D and t > SEIZE_TIME:
		(upper as Node3D).rotation.z = sin(t * 57.0) * 0.012 + sin(t * 31.0) * 0.008


## Front in Metern vom Einstich zur Zeit t.
static func _front_at(t: float, reach: float) -> float:
	var u := clampf((t - FRONT_START) / FRONT_TIME, 0.0, 1.0)
	return FRONT_FROM + (reach - FRONT_FROM) * pow(u, FRONT_EASE)


## Wann die Front einen Punkt mit dieser Ankunft (m) erreicht – die Umkehrung von _front_at.
static func _time_of(arrival: float, reach: float) -> float:
	var u := clampf((arrival - FRONT_FROM) / maxf(reach - FRONT_FROM, 0.01), 0.0, 1.0)
	return FRONT_START + FRONT_TIME * pow(u, 1.0 / FRONT_EASE)


## Verkrampfen: Oberkörper und Kopf nach hinten, Arme auseinander und leicht zurück, Ellbogen gebeugt, der Körper
## hebt ein wenig ab. VORZEICHEN (walker.gd): Rumpf/Kopf POSITIV = zurück, hängende Arme NEGATIV = zurück, rechter
## Arm rotation.z POSITIV = nach außen (links gespiegelt).
static func _seize(host: Node3D, target: Node3D) -> void:
	var rig: Dictionary = target.rig
	if rig.is_empty():
		return
	var upper = rig.get("upper")
	var head = rig.get("head")
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	var from := {"y": target.global_position.y}
	if upper is Node3D:
		from["upper"] = (upper as Node3D).rotation.x
	if head is Node3D:
		from["head"] = (head as Node3D).rotation.x
	for i in arms.size():
		from["arm%d" % i] = Vector2((arms[i] as Node3D).rotation.x, (arms[i] as Node3D).rotation.z)
	for i in elbows.size():
		from["elbow%d" % i] = (elbows[i] as Node3D).rotation.x
	var pose := func(w: float) -> void:
		if not is_instance_valid(target):
			return
		var k := smoothstep(0.0, 1.0, w)
		if upper is Node3D and is_instance_valid(upper):
			(upper as Node3D).rotation.x = lerpf(float(from["upper"]), 0.3, k)
		if head is Node3D and is_instance_valid(head):
			(head as Node3D).rotation.x = lerpf(float(from["head"]), 0.45, k)
		for i in arms.size():
			if not is_instance_valid(arms[i]):
				continue
			var side := -1.0 if i == 0 else 1.0
			var start: Vector2 = from["arm%d" % i]
			(arms[i] as Node3D).rotation.x = lerpf(start.x, -0.35, k)
			(arms[i] as Node3D).rotation.z = lerpf(start.y, side * 0.75, k)
		for i in elbows.size():
			if is_instance_valid(elbows[i]):
				(elbows[i] as Node3D).rotation.x = lerpf(float(from["elbow%d" % i]), 0.7, k)
		target.global_position.y = float(from["y"]) + LIFT * k
	var tween := host.create_tween()
	tween.tween_method(pose, 0.0, 1.0, SEIZE_TIME)


## Entladung: ein kurzer Blitz zwischen zwei Körperpunkten, die die Front gerade erreicht (Bindungen, die brechen).
static func _crackle(host: Node3D, state: Dictionary, at: float) -> void:
	if not is_instance_valid(host):
		return
	var points: Array = state["points"]
	if points.size() < 2:
		return
	var near: Array = []
	for p: Array in points:
		if absf(float(p[1]) - at) < 0.18:
			near.append(p[0])
	if near.size() < 2:
		return
	var a: Vector3 = near[randi() % near.size()]
	var b: Vector3 = near[randi() % near.size()]
	if a.distance_to(b) < 0.25:
		b = a + Vector3(randf_range(-0.4, 0.4), randf_range(0.1, 0.5), randf_range(-0.4, 0.4))
	Fx.lightning(host, a, b, COLOR, 0.12, 1, 0.035)


## Zu Ende: alle Teile weg, der Körper verlässt die Welt. crowd.remove_person hält Passantenlisten, Leichenliste und
## Bodenschatten in Ordnung; alles andere (Innenräume, Kampf, Gefolge) räumt freigegebene Knoten selbst ab.
static func _finish(target: Node3D, crowd) -> void:
	if not is_instance_valid(target):
		return
	var meshes: Array = []
	_collect(target, meshes)
	for item in meshes:
		(item as Node3D).visible = false
	if crowd != null and is_instance_valid(crowd) and crowd.has_method("remove_person"):
		crowd.remove_person(target)
	else:
		target.queue_free()


# ==============================================================================
#  STAUB
# ==============================================================================

## Punkte auf der Oberfläche ziehen (dieselbe Haltung, die gleich zerfällt) und daraus das Teilchensystem bauen.
static func _spawn_dust(host: Node3D, target: Node3D, sources: Array, wound: Vector3, reach: float, ground_y: float,
		state: Dictionary) -> void:
	if not is_instance_valid(host) or not is_instance_valid(target):
		return
	# Anzahl je Teil nach geschätzter Fläche, zusammen höchstens MAX_PARTICLES
	var wanted: Array[float] = []
	var sum := 0.0
	for source: Array in sources:
		var mesh := source[0] as MeshInstance3D
		var n := 0.0
		if is_instance_valid(mesh) and mesh.mesh != null:
			n = _area(mesh) * DENSITY
		wanted.append(n)
		sum += n
	var squeeze := minf(1.0, float(MAX_PARTICLES) / maxf(sum, 1.0))
	var pos := PackedFloat32Array()
	var nrm := PackedFloat32Array()
	var col := PackedFloat32Array()
	var latest := 0.0
	var points: Array = state["points"]
	for i in sources.size():
		var mesh := sources[i][0] as MeshInstance3D
		var count := int(round(wanted[i] * squeeze))
		if count <= 0 or not is_instance_valid(mesh):
			continue
		var data := _data_of(mesh.mesh)
		if data.is_empty():
			continue
		var verts: PackedVector3Array = data[0]
		var normals: PackedVector3Array = data[1]
		var indices: PackedInt32Array = data[2]
		var tris := indices.size() / 3
		if tris <= 0:
			continue
		var xform := mesh.global_transform
		var basis := xform.basis
		var tint := _dust_color(sources[i][1])
		for k in count:
			var tri := randi() % tris
			var a := indices[tri * 3]
			var b := indices[tri * 3 + 1]
			var c := indices[tri * 3 + 2]
			var r1 := randf()
			var r2 := randf()
			if r1 + r2 > 1.0:
				r1 = 1.0 - r1
				r2 = 1.0 - r2
			var p_local := verts[a] + (verts[b] - verts[a]) * r1 + (verts[c] - verts[a]) * r2
			var n_local := normals[a] if normals.size() > a else Vector3.UP
			var p := xform * p_local
			var n := (basis * n_local).normalized()
			var release := maxf(_time_of(p.distance_to(wound) + randf() * JITTER, reach) - DUST_AT, 0.0)
			latest = maxf(latest, release)
			var roll := randf()
			var kind := 2.0 if roll < SPARK_SHARE else (1.0 if roll < SPARK_SHARE + ASH_SHARE else 0.0)
			pos.append(p.x)
			pos.append(p.y)
			pos.append(p.z)
			pos.append(release)
			nrm.append(n.x)
			nrm.append(n.y)
			nrm.append(n.z)
			nrm.append(randf())
			col.append(tint.r)
			col.append(tint.g)
			col.append(tint.b)
			col.append(kind)
			if k % 9 == 0:
				points.append([p, release + DUST_AT])
	var count_all := pos.size() / 4
	if count_all <= 0:
		return
	var rows := int(ceil(float(count_all) / TEX_WIDTH))
	var cells := rows * TEX_WIDTH * 4
	pos.resize(cells)
	nrm.resize(cells)
	col.resize(cells)
	var pos_tex := ImageTexture.create_from_image(Image.create_from_data(TEX_WIDTH, rows, false, Image.FORMAT_RGBAF,
		pos.to_byte_array()))
	var nrm_tex := ImageTexture.create_from_image(Image.create_from_data(TEX_WIDTH, rows, false, Image.FORMAT_RGBAF,
		nrm.to_byte_array()))
	var col_tex := ImageTexture.create_from_image(Image.create_from_data(TEX_WIDTH, rows, false, Image.FORMAT_RGBAF,
		col.to_byte_array()))
	var particles := _particles(pos_tex, nrm_tex, col_tex, count_all, latest + DUST_TAIL, ground_y)
	host.add_child(particles)
	particles.global_position = Vector3(target.global_position.x, ground_y, target.global_position.z)
	particles.emitting = true
	var cleanup := func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	var tween := host.create_tween()
	tween.tween_interval(latest + DUST_TAIL + 0.5)
	tween.tween_callback(cleanup)


static func _particles(pos_tex: Texture2D, nrm_tex: Texture2D, col_tex: Texture2D, amount: int, lifetime: float,
		ground_y: float) -> GPUParticles3D:
	var process := ShaderMaterial.new()
	process.shader = DUST_PROCESS
	process.set_shader_parameter("pos_tex", pos_tex)
	process.set_shader_parameter("nrm_tex", nrm_tex)
	process.set_shader_parameter("col_tex", col_tex)
	process.set_shader_parameter("tex_width", TEX_WIDTH)
	process.set_shader_parameter("ground_y", ground_y)
	process.set_shader_parameter("size", DUST_SIZE)
	process.set_shader_parameter("hot", HOT)
	var wind := Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
	process.set_shader_parameter("wind", wind)
	if _draw_mesh == null:
		var draw := ShaderMaterial.new()
		draw.shader = DUST_DRAW
		_draw_mesh = QuadMesh.new()
		_draw_mesh.size = Vector2.ONE
		_draw_mesh.material = draw
	var particles := GPUParticles3D.new()
	particles.name = "DissolveDust"
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.fixed_fps = 0
	particles.interpolate = false
	particles.local_coords = false
	particles.process_material = process
	particles.draw_pass_1 = _draw_mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-5.0, -1.0, -5.0), Vector3(10.0, 7.0, 10.0))
	particles.top_level = true
	return particles


## Farbe des Staubs aus dem Grundmaterial (linear): Stofffarbe, beim Flecktarn der Durchschnitt der Textur, bei
## Leuchtteilen (Visier, Leuchtstreifen) die Leuchtfarbe.
static func _dust_color(base: Material) -> Color:
	var mat := base as StandardMaterial3D
	if mat == null:
		return Color(0.2, 0.2, 0.2)
	var c := mat.albedo_color
	if mat.albedo_texture != null:
		c = c * _average(mat.albedo_texture)
	elif c.get_luminance() < 0.02 and mat.emission_enabled:
		c = mat.emission
	return c.srgb_to_linear()


static func _average(tex: Texture2D) -> Color:
	if _texture_color.has(tex):
		return _texture_color[tex]
	var result := Color(0.3, 0.3, 0.25)
	var img := tex.get_image()
	if img != null:
		img = img.duplicate() as Image
		if img.is_compressed():
			img.decompress()
		img.resize(1, 1, Image.INTERPOLATE_LANCZOS)   # BILINEAR auf 1x1 ist nur der Mittelpunkt, nicht der Durchschnitt
		result = img.get_pixel(0, 0)
	_texture_color[tex] = result
	return result


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

## Auflöse-Material, das ein Figuren-Material nachbildet (siehe md_figure_body.gdshaderinc).
static func _dissolve_material(base: StandardMaterial3D, wound: Vector3) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BODY_SHADER_2S if base.cull_mode == BaseMaterial3D.CULL_DISABLED else BODY_SHADER
	mat.set_shader_parameter("albedo", base.albedo_color)
	mat.set_shader_parameter("use_texture", base.albedo_texture != null)
	if base.albedo_texture != null:
		mat.set_shader_parameter("texture_albedo", base.albedo_texture)
	mat.set_shader_parameter("triplanar_sharpness", base.uv1_triplanar_sharpness)
	mat.set_shader_parameter("uv1_scale", base.uv1_scale)
	mat.set_shader_parameter("roughness", base.roughness)
	mat.set_shader_parameter("metallic", base.metallic)
	if base.emission_enabled:
		mat.set_shader_parameter("emission", base.emission)
		mat.set_shader_parameter("emission_energy", base.emission_energy_multiplier)
		mat.set_shader_parameter("emission_from_texture",
			base.emission_texture != null and base.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY)
	if base.rim_enabled:
		mat.set_shader_parameter("rim", base.rim)
		mat.set_shader_parameter("rim_tint", base.rim_tint)
	mat.set_shader_parameter("md_origin", wound)
	mat.set_shader_parameter("md_front", FRONT_FROM)
	mat.set_shader_parameter("md_cells", CELLS)
	mat.set_shader_parameter("md_jitter", JITTER)
	return mat


## Alle Meshes der Figur außer der Waffe ("Weapon_…", die fällt nach dem Tod aus der Hand – weapon_drops.spill).
static func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		if String(child.name).begins_with("Weapon_"):
			continue
		if child is SoftBody3D:
			# Weicher Mantel (soft_coat.gd): sein Netz ändert sich jedes Bild und läge nur per Rücklesen von der Grafikkarte vor
			# (11-16 ms Stillstand) – er verschwindet einfach, der Rest der Figur wird zu Staub
			(child as SoftBody3D).visible = false
			continue
		if child is MeshInstance3D:
			out.append(child)
		_collect(child, out)


## Größter Abstand eines Körperteils vom Einstich (Ecken der Hüllquader) plus Zellversatz: So weit muss die Front.
static func _reach(meshes: Array, wound: Vector3) -> float:
	var reach := 0.3
	for item in meshes:
		var mesh := item as MeshInstance3D
		if mesh.mesh == null:
			continue
		var box := mesh.mesh.get_aabb()
		var xform := mesh.global_transform
		for k in 8:
			reach = maxf(reach, (xform * box.get_endpoint(k)).distance_to(wound))
	return reach + JITTER + 0.03


## Mitte eines Teils in Welt-Koordinaten.
static func _center(mesh: MeshInstance3D) -> Vector3:
	if mesh.mesh == null:
		return mesh.global_position
	return mesh.global_transform * mesh.mesh.get_aabb().get_center()


## Geschätzte Oberfläche (m²): Hüllquader in Welt-Maßen, etwas abgeschlagen (Rundungen).
static func _area(mesh: MeshInstance3D) -> float:
	var box := mesh.mesh.get_aabb()
	var scale := mesh.global_transform.basis.get_scale()
	var size := Vector3(box.size.x * scale.x, box.size.y * scale.y, box.size.z * scale.z)
	return 2.0 * (size.x * size.y + size.y * size.z + size.z * size.x) * 0.55


## Eckpunkte, Normalen und Dreiecke eines Meshes (erste Fläche), einmal je Mesh gemerkt.
## NICHT surface_get_arrays auf einem fertigen Mesh, wenn es sich vermeiden lässt: Das liest die Daten von der
## Grafikkarte zurück (gemessen 11–16 ms je Figurenteil, 20–40 ms beim ersten Zerfall jeder Figur). Die Figuren-Lofts
## bewahrt figure_meshes.build auf, einfache Formen (Kugel, Zylinder, Quader) rechnet PrimitiveMesh auf der CPU.
static func _data_of(mesh: Mesh) -> Array:
	if _mesh_data.has(mesh):
		return _mesh_data[mesh]
	if FigureMeshes.arrays_of.has(mesh):
		_mesh_data[mesh] = FigureMeshes.arrays_of[mesh]
		return _mesh_data[mesh]
	var result: Array = []
	if mesh != null and mesh.get_surface_count() > 0:
		var arrays: Array = (mesh as PrimitiveMesh).get_mesh_arrays() if mesh is PrimitiveMesh \
			else mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals = arrays[Mesh.ARRAY_NORMAL]
		var indices = arrays[Mesh.ARRAY_INDEX]
		if not (normals is PackedVector3Array):
			normals = PackedVector3Array()
		if not (indices is PackedInt32Array) or (indices as PackedInt32Array).is_empty():
			indices = PackedInt32Array()
			for i in verts.size() - verts.size() % 3:
				indices.append(i)
		result = [verts, normals, indices]
	_mesh_data[mesh] = result
	return result
