extends RefCounted
## tech_holo.gd – HOLO-DIAGNOSE DER TECHNIKER (Nutzer 2026-10-13: „Der Techniker muss ein Cyberpunk-Techniker sein.“)
## Wer in Technikermontur an einem Stromkasten oder Verteiler arbeitet – Reparaturtrupp (power_repair), Wartungsrunde
## (power_maintenance), als Techniker geklonter Agent (power_orders) –, dem schwebt ein kleines Holo-Diagnosebild über dem linken
## Unterarm: ein schräg liegendes Panel (Rahmen, Balken, Messkurve, Fortschritt bzw. Suchbalken bei der Wartung) und darüber ein
## winziges, sich drehendes Drahtgitter des Kastens (shaders/tech_holo.gdshader).
##
## VOM HANDGELENK STATT VOM KOFFER (Nutzer 2026-10-13: „Techniker weniger prominent und ohne Koffer gestalten.“): Vorher stand ein
## Koffer neben dem Arbeitenden und warf ein 62-cm-Panel über den Kasten – zusammen mit den Leuchtleisten der Montur ein heller
## Blickfang. Jetzt wirft es der Isolierhandschuh (tech_gear.gauntlet): kleiner (PANEL), dunkler (GAIN), und es geht mit dem Arm
## mit – die Hände arbeiten am Kasten, das Bild ist sein Werkzeug, kein Schaufenster. Wer keinen Handschuh trägt (Fraktionsmann,
## ungetarnter Agent), arbeitet ohne Holo – wie früher ohne Koffer.
##
## WARUM EIN HERZSCHLAG: Arbeit endet auf sehr vielen Wegen (fertig, tot, betäubt, weggestoßen, Panik, Befehl, Tarnung weg, Kasten
## zerschossen, unsichtbar geworden, Szenenwechsel). Statt jede dieser Stellen aufräumen zu lassen, ruft der Arbeitende keep() JEDES
## Bild, und tick() (einmal je Bild, über power_repair.rings_tick) gibt jedes Bild frei, das länger als HOLD_FRAMES Bilder UND
## HOLD_MS nicht mehr gerufen wurde. So bleibt nie eins hängen. (Beide Fristen: bei sehr wenigen Bildern je Sekunde soll es nicht
## flackern, nach einer Pause nicht ewig stehen.)
##
## KOSTEN: ein MeshInstance3D je arbeitendem Techniker (geteiltes Mesh, ein ShaderMaterial je Bild für Fortschritt und Einblenden),
## additiv, kein Schatten, kein Licht. Alles Bewegte (Drehen, Flackern, Scanlines) macht der Shader über TIME.

const SHADER_PATH := "res://shaders/tech_holo.gdshader"
const HOLD_FRAMES := 3
const HOLD_MS := 150
const PANEL := Vector2(0.24, 0.15)      # Breite, Höhe des Panels (m) – vorher 0,62 × 0,4 über dem Kasten
const TILT_DEG := 58.0                  # Panel-Normale so weit aus der Senkrechten gekippt: liegt eher, zum Gesicht hin
const LIFT := 0.1                       # Panelmitte so hoch über dem Projektor auf der Stulpe
const AHEAD := 0.03                     # ... so weit vor ihm (zum Kasten hin) ...
## ... und so weit zur LINKEN Außenseite: Genau über dem Unterarm läge es aus der Spielkamera von hinten unter Helm und Schulter
const OUTSIDE := 0.05
const CUBE_CENTER := Vector3(0.0, 0.085, -0.075)
const CUBE_SIZE := Vector3(0.05, 0.065, 0.034)
const GAIN := 0.5                       # Helligkeit gegenüber der Koffer-Fassung (Linien bis 0,75 statt 1,5)
const FADE_IN := 0.3
const AMBER := Color(1.0, 0.62, 0.12)   # = TechGear.AMBER (Visier, Diode) und power_repair.OFF_COLOR

static var _holos := {}       # Schlüssel (instance_id des Arbeitenden) -> {"node", "frame", "ms"}
static var _mesh: ArrayMesh = null
static var _shader: Shader = null


## Ein Bild Arbeit: Holo für key (instance_id des Arbeitenden) zeigen bzw. halten. projector: Weltpunkt auf der Stulpe des linken
## Handschuhs (tech_gear.projector_point), facing: wohin der Arbeitende schaut (zum Kasten, waagerecht genügt), progress 0..1
## (unter 0 = nur prüfen), bar: Farbe des Fortschritts. host: Elternknoten (Kampfknoten wie Funken und Ring).
static func keep(host: Node3D, key: int, projector: Vector3, facing: Vector3, progress: float, bar: Color) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var entry: Dictionary = _holos.get(key, {})
	var node: MeshInstance3D = null
	if not entry.is_empty() and is_instance_valid(entry.get("node")):
		node = entry["node"]
	if node == null:
		node = _make(host, key)
		entry = {"node": node, "bar": Color(-1.0, -1.0, -1.0)}
		_holos[key] = entry
	entry["frame"] = Engine.get_process_frames()
	entry["ms"] = Time.get_ticks_msec()
	var ahead := Vector3(facing.x, 0.0, facing.z)
	ahead = ahead.normalized() if ahead.length_squared() > 0.0001 else Vector3.FORWARD
	var left := Vector3.UP.cross(ahead)   # linke Hand des Arbeitenden (er schaut nach ahead)
	var at := projector + Vector3.UP * LIFT + ahead * AHEAD + left * OUTSIDE
	# -Z zeigt zum Kasten, das Panel schaut (+Z, gekippt) zum Arbeitenden und nach oben – er sieht es von oben auf dem Arm
	node.global_transform = Transform3D(Basis.looking_at(ahead, Vector3.UP), at)
	var mat := node.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("progress", progress)
		var shown: Color = entry["bar"]
		if shown != bar:
			entry["bar"] = bar
			mat.set_shader_parameter("bar", bar)


## Einmal je Bild (power_repair.rings_tick): Holos, die nicht mehr gehalten werden, freigeben.
static func tick() -> void:
	if _holos.is_empty():
		return
	var frame := Engine.get_process_frames()
	var now := Time.get_ticks_msec()
	for key: Variant in _holos.keys():
		var entry: Dictionary = _holos[key]
		var node: Variant = entry.get("node")
		var valid := is_instance_valid(node) and (node as Node).is_inside_tree()
		var stale := frame - int(entry.get("frame", 0)) > HOLD_FRAMES and now - int(entry.get("ms", 0)) > HOLD_MS
		if not valid or stale:
			if is_instance_valid(node):
				(node as Node).queue_free()
			_holos.erase(key)


## Wie viele Holos gerade stehen (Prüfskripte)
static func count() -> int:
	return _holos.size()


## Szenenende (power_repair.release): alles weg, geteilte Ressourcen los.
static func release() -> void:
	for entry: Variant in _holos.values():
		var node: Variant = (entry as Dictionary).get("node")
		if is_instance_valid(node):
			(node as Node).queue_free()
	_holos.clear()
	_mesh = null
	_shader = null


static func _make(host: Node3D, key: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Weapon_TechHolo"   # „Weapon_…“: Klon-, Bekehrungs- und Staubeffekte lassen solche Teilbäume aus
	mi.mesh = _mesh_get()
	var mat := ShaderMaterial.new()
	if _shader == null:
		_shader = load(SHADER_PATH)
	mat.shader = _shader
	mat.render_priority = 4
	mat.set_shader_parameter("seed", float(absi(key) % 97) * 0.37)
	mat.set_shader_parameter("fade", 0.0)
	mat.set_shader_parameter("tint", AMBER)
	mat.set_shader_parameter("cube_center", CUBE_CENTER)
	mat.set_shader_parameter("gain", GAIN)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	host.add_child(mi)
	# Einblenden über den Tween des Knotens (stirbt mit ihm)
	mi.create_tween().tween_property(mat, "shader_parameter/fade", 1.0, FADE_IN)
	return mi


## Panel (COLOR.a 0, UV) und Drahtgitter-Würfel (COLOR.a 1, COLOR.rgb = Ecke) in EINEM Mesh, Knoten-Koordinaten: -Z = zum Kasten.
static func _mesh_get() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var tilt := deg_to_rad(TILT_DEG)
	var normal := Vector3(0.0, sin(tilt), cos(tilt))
	var up := Vector3(0.0, cos(tilt), -sin(tilt))   # in der Panelebene nach oben (vom Arbeitenden weg)
	var hw := PANEL.x * 0.5
	var hh := PANEL.y * 0.5
	for corner: Vector2 in [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]:
		v.append(Vector3.RIGHT * lerpf(-hw, hw, corner.x) + up * lerpf(hh, -hh, corner.y))
		n.append(normal)
		c.append(Color(0.0, 0.0, 0.0, 0.0))
		uv.append(corner)
	idx.append_array(PackedInt32Array([0, 1, 2, 0, 2, 3]))
	for i in 8:
		var b := Vector3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1))
		v.append(CUBE_CENTER + (b - Vector3.ONE * 0.5) * CUBE_SIZE)
		n.append(Vector3.UP)
		c.append(Color(b.x, b.y, b.z, 1.0))
		uv.append(Vector2.ZERO)
	for face: Array in [[0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6]]:
		idx.append_array(PackedInt32Array([4 + int(face[0]), 4 + int(face[1]), 4 + int(face[2]), 4 + int(face[0]), 4 + int(face[2]),
			4 + int(face[3])]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh
