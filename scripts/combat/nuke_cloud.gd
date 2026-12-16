extends RefCounted
## nuke_cloud.gd – Der Atompilz der Atombombe als echte FORM statt als Partikelnebel.
## WARUM NEU (Wunsch 2026-10-07: „warum sieht die Explosion der Atombombe nicht wie eine typische Atombombe
## aus? da fehlt der Nuklearpilz“): Vorher waren Säule und Hut zwei Billboard-Partikelsysteme (90 + 70 Puffs,
## 1 bis 3 s Lebensdauer, zufällige Geschwindigkeit). Daraus wird eine zerfasernde orange Fahne, die nie
## als Pilz zusammenkommt – und der Hut saß 21 m hoch, wo der obere Bildrand schon abschneidet.
## JETZT: zwei Drehkörper (Profil um die Hochachse), beide mit shaders/nuke_cloud.gdshader:
##   Säule  – breiter Fuß (Staubwulst am Boden), schlanker Hals, leichte Aufweitung nach oben
##   Hut    – Wirbelring: Dom oben, eingerollter Rand, hohle Unterseite; das Rauschmuster rollt um den Wulst
## Beide wachsen über EINE Zeitfunktion (Säule schießt hoch, der Hut sitzt auf ihrer Spitze und quillt auf),
## kühlen von Weißgelb über Orange zu Ruß ab und lösen sich zuletzt im Rauschen auf.

const SHADER := preload("res://shaders/nuke_cloud.gdshader")
const SEGMENTS := 72            # Unterteilung um die Achse
const SAMPLES := 7              # Profilpunkte je Kontrollsegment

## Zeitplan in Sekunden
const GROW_TIME := 4.6          # Säule steigt, Hut quillt auf
const HEAT_STEM := 8.0          # Säule kühlt aus
const HEAT_CAP := 12.0          # Hut bleibt länger glühend
## DAS ENDE (Nutzer 2026-10-07: „optisch überzeugt mich das Ende noch nicht“). Vorher kühlte der Hut zu einer glatten
## beigen Platte ab, hing als Brocken über der zurückfahrenden Kamera und zerfiel dann auf einmal in flache Splitter.
## Jetzt steigt die Wolke beim Abklingen WEITER (die Säule streckt sich und dünnt aus, der Hut klettert, breitet sich
## flach aus und verlässt das Bild nach oben) und erodiert dabei in feine Schwaden statt in Brocken.
const DRIFT_AT := 6.0           # ab hier steigt und breitet sich die Wolke aus
const DRIFT_TIME := 17.0
const STEM_DISSOLVE_AT := 10.0
const CAP_DISSOLVE_AT := 12.0
const DISSOLVE_TIME := 9.0
const CAP_CLIMB := 1.0          # Anstieg des Huts beim Abklingen, in Säulenhöhen (zusätzlich)
const CAP_SPREAD := 0.6         # Aufweitung des Huts beim Abklingen (Anteil)
const STEM_THIN := 0.45         # Ausdünnung der Säule beim Abklingen (Anteil)

## Maße als Anteil des Sprengradius (radius 16 m: Hut 23 m Radius, Säule 32 m hoch, Hals 6,7 m Radius, insgesamt ~47 m).
## Nutzer 2026-10-07: „das muss 2 mal so groß“ – vorher 11,5 / 16 / 3,4 m. Ein echter Pilz ist ohnehin ein Vielfaches des
## tödlichen Radius; der Schaden (weapon_stats radius 16) bleibt unverändert.
const CAP_RADIUS := 1.44
const CAP_SQUASH := 0.8
const STEM_HEIGHT := 2.0
const STEM_RADIUS := 0.42

## Profil der Säule (Radius in Halsradien, Höhe 0..1): Fuß am Boden, Hals, Aufweitung unter dem Hut. Die
## Spitze reicht ins Innere des Huts und ist von außen nie zu sehen.
const STEM_CTRL := [
	Vector2(0.0, 0.0), Vector2(1.3, 0.0), Vector2(2.5, 0.01), Vector2(2.35, 0.05), Vector2(1.7, 0.11),
	Vector2(1.2, 0.24), Vector2(1.0, 0.45), Vector2(1.04, 0.7), Vector2(1.22, 0.9), Vector2(1.4, 1.0),
	Vector2(1.1, 1.06), Vector2(0.0, 1.06)]
## Profil des Huts (Radius in Hutradien, Höhe in Hutradien, von der Unterseite über den Rand zum Scheitel)
const CAP_CTRL := [
	Vector2(0.0, -0.14), Vector2(0.2, -0.13), Vector2(0.45, -0.2), Vector2(0.72, -0.32), Vector2(0.92, -0.33),
	Vector2(1.04, -0.2), Vector2(1.07, 0.0), Vector2(1.0, 0.2), Vector2(0.85, 0.38), Vector2(0.62, 0.52),
	Vector2(0.3, 0.6), Vector2(0.0, 0.63)]

static var _meshes := {}


## Setzt den Pilz an pos (Boden). Räumt sich nach ~30 s selbst weg.
static func spawn(parent: Node3D, pos: Vector3, radius: float) -> void:
	_ensure_meshes()
	var cap_r := radius * CAP_RADIUS
	var stem_r := radius * STEM_RADIUS
	var stem_h := radius * STEM_HEIGHT

	var root := Node3D.new()
	root.top_level = true
	parent.add_child(root)
	root.global_position = pos

	var stem_mat := _material(0.22, 0.45, 0.0, 1.2)
	var cap_mat := _material(0.2, 0.2, 0.8, 0.0)
	cap_mat.set_shader_parameter("ring", Vector2(0.82, 0.03))
	var stem := _body(_meshes["stem"], stem_mat)
	var cap := _body(_meshes["cap"], cap_mat)
	root.add_child(stem)
	root.add_child(cap)

	# Zustand von Wachsen (t) und Abklingen (u), beide 0..1; die Lambdas teilen sich dieses Wörterbuch
	var state := {"t": 0.0, "u": 0.0}
	var apply := func() -> void:
		if not is_instance_valid(stem) or not is_instance_valid(cap):
			return
		var t: float = state["t"]
		var u: float = state["u"]
		u = u * u * (3.0 - 2.0 * u)   # weich an- und auslaufen
		# Säule: schießt hoch und bremst (Kubik), Hals wird beim Aufstieg dicker
		var rise := 1.0 - pow(1.0 - t, 3.0)
		# Hut: bleibt zuerst klein auf der Spitze und quillt dann auf
		var open := smoothstep(0.1, 1.0, t)
		open = 1.0 - pow(1.0 - open, 2.0)
		# Abklingen: Säule streckt sich mit dem steigenden Hut und dünnt aus, der Hut wird breiter und flacher
		var h := maxf(stem_h * (rise + CAP_CLIMB * u), 0.5)
		var sr := stem_r * (0.5 + 0.5 * open) * (1.0 - STEM_THIN * u)
		stem.scale = Vector3(sr, h, sr)
		var cs := cap_r * (0.15 + 0.85 * open) * (1.0 + CAP_SPREAD * u)
		cap.scale = Vector3(cs, cs * CAP_SQUASH * (1.0 - 0.3 * u), cs)
		cap.position = Vector3.UP * h
		stem_mat.set_shader_parameter("world_scale", stem.scale)
		cap_mat.set_shader_parameter("world_scale", cap.scale)

	apply.call()
	root.create_tween().tween_method(func(v: float) -> void:
		state["t"] = v
		apply.call(), 0.0, 1.0, GROW_TIME)
	var drift := root.create_tween()
	drift.tween_interval(DRIFT_AT)
	drift.tween_method(func(v: float) -> void:
		state["u"] = v
		apply.call(), 0.0, 1.0, DRIFT_TIME)
	_cool(root, stem_mat, HEAT_STEM, STEM_DISSOLVE_AT)
	_cool(root, cap_mat, HEAT_CAP, CAP_DISSOLVE_AT)
	var end := root.create_tween()
	end.tween_interval(maxf(CAP_DISSOLVE_AT + DISSOLVE_TIME, DRIFT_AT + DRIFT_TIME) + 0.5)
	end.tween_callback(root.queue_free)


## Auskühlen (heat 1 -> 0,12) und danach Auflösen (dissolve 0 -> 1) als zwei hintereinander laufende Tweens.
static func _cool(root: Node3D, mat: ShaderMaterial, cool_time: float, dissolve_at: float) -> void:
	root.create_tween().tween_method(func(v: float) -> void:
		mat.set_shader_parameter("heat", v), 1.0, 0.12, cool_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var tween := root.create_tween()
	tween.tween_interval(dissolve_at)
	tween.tween_method(func(v: float) -> void:
		mat.set_shader_parameter("dissolve", v), 0.0, 1.0, DISSOLVE_TIME)


static func _material(lump: float, bump: float, roll: float, flow: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("seed", randf() * 50.0)
	mat.set_shader_parameter("lump", lump)
	mat.set_shader_parameter("bump", bump)
	mat.set_shader_parameter("roll_speed", roll)
	mat.set_shader_parameter("flow_up", flow)
	return mat


static func _body(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.extra_cull_margin = 90.0   # Beulen im Shader verschieben Eckpunkte über die AABB hinaus
	return instance


static func _ensure_meshes() -> void:
	if not _meshes.is_empty():
		return
	_meshes["stem"] = _lathe(PackedVector2Array(STEM_CTRL), AABB(Vector3(-3.2, -0.3, -3.2), Vector3(6.4, 1.8, 6.4)))
	_meshes["cap"] = _lathe(PackedVector2Array(CAP_CTRL), AABB(Vector3(-1.4, -0.7, -1.4), Vector3(2.8, 1.8, 2.8)))


static func release() -> void:
	_meshes.clear()


## Profil (Radius, Höhe) per Catmull-Rom glätten und um die Hochachse drehen. Normalen aus dem Profil,
## Dreiecksrichtung gegen die Normale geprüft (Godot: im Uhrzeigersinn = vorne).
static func _lathe(ctrl: PackedVector2Array, aabb: AABB) -> ArrayMesh:
	var pts := _spline(ctrl)
	var n := pts.size()
	var profile_normals := PackedVector2Array()
	profile_normals.resize(n)
	for i in n:
		var tangent: Vector2 = pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		profile_normals[i] = Vector2(tangent.y, -tangent.x).normalized()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in n:
		for j in SEGMENTS + 1:
			var phi := TAU * float(j) / float(SEGMENTS)
			var c := cos(phi)
			var s := sin(phi)
			verts.append(Vector3(pts[i].x * c, pts[i].y, pts[i].x * s))
			norms.append(Vector3(profile_normals[i].x * c, profile_normals[i].y, profile_normals[i].x * s))
			uvs.append(Vector2(float(j) / float(SEGMENTS), float(i) / float(n - 1)))
	var indices := PackedInt32Array()
	var row := SEGMENTS + 1
	for i in n - 1:
		for j in SEGMENTS:
			var a := i * row + j
			var b := a + 1
			var c2 := a + row
			var d := c2 + 1
			_add_tri(indices, verts, norms, a, b, c2)
			_add_tri(indices, verts, norms, b, d, c2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = aabb
	return mesh


static func _add_tri(indices: PackedInt32Array, verts: PackedVector3Array, norms: PackedVector3Array, a: int, b: int, c: int) -> void:
	var face := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	var outward := norms[a] + norms[b] + norms[c]
	if (-face).dot(outward) < 0.0:
		var t := b
		b = c
		c = t
	indices.append(a)
	indices.append(b)
	indices.append(c)


static func _spline(ctrl: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := ctrl.size()
	for i in m - 1:
		var p0 := ctrl[maxi(i - 1, 0)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(i + 2, m - 1)]
		for k in SAMPLES:
			var t := float(k) / float(SAMPLES)
			var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t \
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
			out.append(Vector2(maxf(p.x, 0.0), p.y))
	out.append(ctrl[m - 1])
	return out
