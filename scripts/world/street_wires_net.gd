extends Node3D
## street_wires_net.gd – die gebauten KABEL UND WÄSCHELEINEN zur Laufzeit (geplant und gewürfelt in street_wires.gd).
##
## GEKAPPT (Nutzerwunsch 2026-10-11: "wenn ein haus kaputt geht, kabel kappen"): Stürzt ein Haus ein
## (destruction._collapse -> Gruppe "street_wires" -> cut_house), reißen alle Stränge, die an ihm hängen. Am stehenden
## Nachbarhaus bleibt die Konsole; die Leitungen schnellen ein Stück zurück, fallen als Seil herab (Verlet, Hauswand und
## Boden als Grenze), schwingen aus und hängen danach still an der Wand. Stromkabel sprühen dabei Funken. Fällt später
## auch das zweite Haus, gehen seine herabhängenden Enden mit.
## WÄSCHE einer gerissenen Leine (Nachfrage 2026-10-11 "wie sieht es mit wäscheleinen aus"): Was auf dem herabhängenden
## Stück hängt, bleibt meist an der Klammer (PIN_CHANCE), schwingt mit und dreht sich parallel zur Wand; der Rest flattert
## zu Boden (taumelnd, im Wind, Sinkgeschwindigkeit CLOTH_FALL) und bleibt dort flach liegen – in einem eigenen
## MultiMesh je Farbe OHNE Wind (FALLEN_CAP Stück je Farbe, darüber verschwindet sie). Reißt auch das Reststück, fällt alles.
##
## KOSTEN: Die Stränge liegen in Kacheln (CHUNK) zu je einem Mesh, jeder Strang behält seine fertige Geometrie
## (Packed-Arrays). Ein Riss baut nur die betroffene Kachel neu – reines Aneinanderhängen, kein Neuberechnen. Ein
## herabhängendes Ende ist ein eigenes kleines Mesh; es kostet Rechenzeit nur, solange es schwingt (SWING_TIME).

const Fx = preload("res://scripts/combat/fx.gd")

const CHUNK := 132.0                  # Kachelkante in m (zwei Blöcke): wenige Draw Calls, kleiner Neubau je Riss
const GRAVITY := 12.0                 # m/s², etwas mehr als echt – dünne Leitungen fallen sonst wie in Zeitlupe
const DAMPING := 0.985                # Verlet-Dämpfung je Schritt
const STEP := 1.0 / 60.0              # feste Schrittweite der Seilrechnung
const ITERATIONS := 4                 # Längen-Durchgänge je Schritt
const ROPE_STEP := 0.6                # Abstand der Seilpunkte in m
const SWING_TIME := 5.0               # so lange wird gerechnet, danach hängt das Ende still
const RECOIL := 4.0                   # m/s: das gespannte Ende schnellt beim Reißen zur Wand zurück
const WALL_GAP := 0.06                # Seilpunkte bleiben so weit vor der tragenden Wand
const SPARK_COLOR := Color(0.75, 0.88, 1.0)
const SPARK_TIME := 1.8               # Stromkabel sprühen so lange Funken an der Rissstelle
const SPARK_MAX_TAILS := 24           # mehr gleichzeitig sprühende Enden (Atombombe) bringen nichts fürs Bild
const PIN_CHANCE := 0.7               # Kleidung auf dem herabhängenden Stück bleibt so oft an der Leine
const CLOTH_GRAVITY := 5.0            # Stoff fällt gebremst ...
const CLOTH_FALL := 2.8               # ... und höchstens so schnell (m/s)
const FALLEN_CAP := 64                # liegende Stücke je Farbe

var material: Material
var laundry := {}                     # Farbindex -> MultiMesh der Kleidung (trägt street_wires.gd ein)
var laundry_still := {}               # Farbindex -> Material derselben Farbe OHNE Wind (für Kleidung am Boden)
var _fallen := {}                     # Farbindex -> MultiMesh der liegenden Kleidung (bei Bedarf angelegt)
var _falling: Array[Dictionary] = []  # Kleidung im Fall
var _spans: Array[Dictionary] = []
var _chunks := {}                     # Vector2i -> {"node": MeshInstance3D, "spans": Array (Strang-Indizes)}
var _by_house := {}                   # instance_id des Hauskörpers -> Array (Strang-Indizes)
var _gone := {}                       # instance_ids eingestürzter Häuser
var _tails_of := {}                   # instance_id des TRAGENDEN Hauses -> Array (herabhängende Enden, Dictionary)
var _swinging: Array[Dictionary] = []
var _clock := 0.0


## Einen geplanten Strang aufnehmen (Schlüssel siehe street_wires._span / _make_geometry).
func add_span(span: Dictionary) -> void:
	var index := _spans.size()
	span["geo"] = _span_geometry(span)
	span["cut"] = false
	var a: Vector3 = span["a"]
	var b: Vector3 = span["b"]
	var mid := (a + b) * 0.5
	var key := Vector2i(floori(mid.x / CHUNK), floori(mid.z / CHUNK))
	span["chunk"] = key
	_spans.append(span)
	if not _chunks.has(key):
		_chunks[key] = {"node": null, "spans": []}
	_chunks[key]["spans"].append(index)
	for id: int in [int(span["house_a"]), int(span["house_b"])]:
		if not _by_house.has(id):
			_by_house[id] = []
		_by_house[id].append(index)


## Nach dem letzten add_span: Kacheln bauen, für Einstürze erreichbar werden.
func finish() -> void:
	add_to_group("street_wires")
	for key: Vector2i in _chunks:
		_rebuild(key)
	set_process(false)


## Ein Haus ist eingestürzt (destruction._collapse): alles kappen, was an ihm hängt.
func cut_house(house_id: int) -> void:
	if _gone.has(house_id):
		return
	_gone[house_id] = true
	# Enden, die schon an diesem Haus herabhingen, stürzen mit; ihre Wäsche fällt
	for tail: Dictionary in _tails_of.get(house_id, []):
		if is_instance_valid(tail["node"]):
			tail["node"].queue_free()
		for pinned: Dictionary in tail["cloth"]:
			_fall(pinned)
		tail["cloth"] = []
	_tails_of.erase(house_id)
	var dirty := {}
	for index: int in _by_house.get(house_id, []):
		var span := _spans[index]
		if span["cut"]:
			continue
		span["cut"] = true
		dirty[span["chunk"]] = true
		var keep_a := int(span["house_b"]) == house_id
		var keeper: int = int(span["house_a"]) if keep_a else int(span["house_b"])
		if not _gone.has(keeper) and is_instance_valid(instance_from_id(keeper)):
			_hang(span, keep_a, keeper)
		else:
			for item: Array in span.get("cloth", []):
				_fall(_cloth_record(span, item))
		span["geo"] = []
	_by_house.erase(house_id)
	for key: Vector2i in dirty:
		_rebuild(key)


func _process(delta: float) -> void:
	_clock += minf(delta, 0.1)
	var steps := 0
	while _clock >= STEP and steps < 3:
		_clock -= STEP
		steps += 1
	if _clock > STEP:
		_clock = 0.0
	if steps == 0:
		return
	var sparks_ok := _swinging.size() <= SPARK_MAX_TAILS
	var i := _swinging.size() - 1
	while i >= 0:
		var tail := _swinging[i]
		if not is_instance_valid(tail["node"]):
			_swinging.remove_at(i)
			i -= 1
			continue
		for s in steps:
			_step(tail)
		var time: float = float(tail["time"]) + STEP * float(steps)
		tail["time"] = time
		_draw_tail(tail)
		_place_pinned(tail)
		if bool(tail["sparks"]) and sparks_ok and time < SPARK_TIME and time >= float(tail["next_spark"]):
			tail["next_spark"] = time + randf_range(0.12, 0.45)
			var wires: Array = tail["wires"]
			var w: Dictionary = wires[randi() % wires.size()]
			var pts: PackedVector3Array = w["pts"]
			Fx.sparks(self, pts[pts.size() - 1], SPARK_COLOR, 7, 3.5)
		if time >= SWING_TIME:
			_swinging.remove_at(i)
		i -= 1
	i = _falling.size() - 1
	while i >= 0:
		if _fall_step(_falling[i], steps):
			_falling.remove_at(i)
		i -= 1
	if _swinging.is_empty() and _falling.is_empty():
		set_process(false)


# ------------------------------------------------------------------------------------------------------------------
#  Kacheln
# ------------------------------------------------------------------------------------------------------------------

func _rebuild(key: Vector2i) -> void:
	var chunk: Dictionary = _chunks[key]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for index: int in chunk["spans"]:
		var span := _spans[index]
		if span["cut"]:
			continue
		var geo: Array = span["geo"]
		verts.append_array(geo[Mesh.ARRAY_VERTEX])
		normals.append_array(geo[Mesh.ARRAY_NORMAL])
		colors.append_array(geo[Mesh.ARRAY_COLOR])
	var node: MeshInstance3D = chunk["node"]
	if verts.is_empty():
		if node != null:
			node.queue_free()
			chunk["node"] = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if node == null:
		node = _mesh_node("Wires_%d_%d" % [key.x, key.y])
		chunk["node"] = node
	node.mesh = mesh


func _mesh_node(node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.set_meta("keep_visible", true)
	add_child(node)
	return node


# ------------------------------------------------------------------------------------------------------------------
#  Wäsche einer gerissenen Leine
# ------------------------------------------------------------------------------------------------------------------

## Ein Kleidungsstück als Arbeitsdatensatz. item = [Farbindex, Instanz, t entlang der Leine ab A, Breite, Höhe]
## (street_wires._hang_cloth).
func _cloth_record(span: Dictionary, item: Array) -> Dictionary:
	var a: Vector3 = span["a"]
	var b: Vector3 = span["b"]
	var t: float = item[2]
	return {"color": int(item[0]), "index": int(item[1]), "t": t, "w": float(item[3]), "h": float(item[4]),
		"dir": Vector3(b.x - a.x, 0.0, b.z - a.z).normalized(),
		"ground": lerpf(float(span["ground_a"]), float(span["ground_b"]), t)}


## Das Stück fällt ab seiner jetzigen Lage zu Boden.
func _fall(cloth: Dictionary) -> void:
	var mm: MultiMesh = laundry.get(cloth["color"])
	if mm == null:
		return
	var now := mm.get_instance_transform(int(cloth["index"]))
	var x := now.basis.x
	cloth["xdir"] = Vector3(x.x, 0.0, x.z).normalized() if Vector2(x.x, x.z).length() > 0.01 else Vector3(cloth["dir"])
	cloth["pos"] = now.origin
	cloth["vel"] = Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.3), randf_range(-0.6, 0.6))
	cloth["drift"] = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	cloth["spin"] = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	cloth["phase"] = randf() * TAU
	cloth["time"] = 0.0
	_falling.append(cloth)
	set_process(true)


## Ein Fallschritt; true = ist gelandet (liegt jetzt im MultiMesh ohne Wind).
func _fall_step(cloth: Dictionary, steps: int) -> bool:
	var mm: MultiMesh = laundry[cloth["color"]]
	var pos: Vector3 = cloth["pos"]
	var vel: Vector3 = cloth["vel"]
	var time: float = cloth["time"]
	var w: float = cloth["w"]
	var h: float = cloth["h"]
	var ground: float = cloth["ground"]
	var phase: float = cloth["phase"]
	var drift: Vector3 = cloth["drift"]
	var xdir: Vector3 = cloth["xdir"]
	for s in steps:
		time += STEP
		vel.y = maxf(vel.y - CLOTH_GRAVITY * STEP, -CLOTH_FALL)
		vel.x *= 0.98
		vel.z *= 0.98
		# Flattern: seitliches Pendeln wie ein fallendes Blatt
		pos += (vel + drift * sin(time * 3.3 + phase) * 1.1) * STEP
	cloth["pos"] = pos
	cloth["vel"] = vel
	cloth["time"] = time
	if pos.y - h * 0.5 > ground + 0.05:
		var tumble := Basis(Vector3(cloth["spin"]), sin(time * 2.6 + phase) * 0.7)
		var hanging := Basis(xdir * w, Vector3.UP * h, xdir.cross(Vector3.UP))
		mm.set_instance_transform(int(cloth["index"]), Transform3D(tumble * hanging, pos))
		return false
	# gelandet: flach hinlegen, zufällig gedreht
	mm.set_instance_transform(int(cloth["index"]), Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), pos))
	var x := xdir.rotated(Vector3.UP, randf_range(-0.8, 0.8))
	var flat := Basis(x * w, Vector3.UP.cross(x) * h, Vector3.UP * 0.4)
	_lay_down(int(cloth["color"]), Transform3D(flat, Vector3(pos.x, ground + 0.02, pos.z)))
	return true


func _lay_down(color_index: int, xform: Transform3D) -> void:
	if not _fallen.has(color_index):
		if not laundry_still.has(color_index) or not laundry.has(color_index):
			return
		var source: MultiMesh = laundry[color_index]
		var fresh := MultiMesh.new()
		fresh.transform_format = MultiMesh.TRANSFORM_3D
		fresh.mesh = source.mesh
		fresh.instance_count = FALLEN_CAP
		fresh.visible_instance_count = 0
		var inst := MultiMeshInstance3D.new()
		inst.name = "LaundryFallen_%d" % color_index
		inst.multimesh = fresh
		inst.material_override = laundry_still[color_index]
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		inst.set_meta("keep_visible", true)
		add_child(inst)
		_fallen[color_index] = fresh
	var mm: MultiMesh = _fallen[color_index]
	if mm.visible_instance_count >= FALLEN_CAP:
		return
	mm.set_instance_transform(mm.visible_instance_count, xform)
	mm.visible_instance_count += 1


## Wäsche, die am herabhängenden Stück geblieben ist, an ihre Seilstelle setzen. Sie dreht sich dabei von der alten
## Leinenrichtung parallel zur Wand, damit breite Laken nicht in die Mauer ragen.
func _place_pinned(tail: Dictionary) -> void:
	var list: Array = tail["cloth"]
	if list.is_empty():
		return
	var wires: Array = tail["wires"]
	var pts: PackedVector3Array = wires[0]["pts"]
	var n := pts.size()
	var out: Vector3 = tail["out"]
	var along_wall := out.cross(Vector3.UP).normalized()
	var blend := smoothstep(0.0, 0.8, float(tail["time"]))
	for cloth: Dictionary in list:
		var mm: MultiMesh = laundry[cloth["color"]]
		var f: float = cloth["f"]
		var i0 := clampi(floori(f), 0, n - 1)
		var i1 := mini(i0 + 1, n - 1)
		var p := pts[i0].lerp(pts[i1], f - float(i0))
		var dir: Vector3 = cloth["dir"]
		var side := along_wall if dir.dot(along_wall) >= 0.0 else -along_wall   # auf kürzestem Weg drehen
		var x := dir.lerp(side, blend).normalized()
		var w: float = cloth["w"]
		var h: float = cloth["h"]
		var basis := Basis(x * w, Vector3.UP * h, x.cross(Vector3.UP))
		mm.set_instance_transform(int(cloth["index"]), Transform3D(basis, p + Vector3(0.0, -h * 0.5 + 0.03, 0.0) + out * (0.1 * blend)))


# ------------------------------------------------------------------------------------------------------------------
#  Herabhängende Enden
# ------------------------------------------------------------------------------------------------------------------

## Der Strang ist am anderen Haus gerissen: Seile von der tragenden Wand (keep_a: an A) aus anlegen.
func _hang(span: Dictionary, keep_a: bool, keeper: int) -> void:
	var a: Vector3 = span["a"] if keep_a else span["b"]
	var b: Vector3 = span["b"] if keep_a else span["a"]
	var out_a: Vector3 = span["out"]
	var out := out_a if keep_a else -out_a                      # zeigt von der tragenden Wand weg
	var ground: float = float(span["ground_a"]) if keep_a else float(span["ground_b"])
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var sag: float = span["sag"]
	var away := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var wires := []
	for w: Dictionary in span["wires"]:
		var off: Vector3 = w["offset"]
		var start := a + off
		# Rissstelle irgendwo im Strang; das Ende darf höchstens bis knapp über den Boden reichen
		var reach := minf(length * randf_range(0.3, 0.75), start.y - ground - 0.3)
		if reach < 0.8 or length < 0.1:
			continue
		var count := clampi(ceili(reach / ROPE_STEP), 3, 18)
		var frac := reach / length
		var wire_sag: float = sag * float(w["sag"])
		var pts := PackedVector3Array()
		var prev := PackedVector3Array()
		for k in count + 1:
			var t := frac * float(k) / float(count)
			var p := start.lerp(b + off, t)
			p.y -= wire_sag * 4.0 * t * (1.0 - t)
			pts.append(p)
			# Rückschlag: Das gespannte Ende schnellt zur Wand zurück (Verlet: Geschwindigkeit = pts - prev)
			prev.append(p + away * (RECOIL * STEP * float(k) / float(count)))
		wires.append({"pts": pts, "prev": prev, "rest": pts[0].distance_to(pts[1]), "anchor": start,
			"radius": w["radius"], "color": w["color"], "frac": frac, "count": count})
	# Wäsche: auf dem herabhängenden Stück bleibt das meiste an der Leine, alles andere fällt
	var pinned := []
	for item: Array in span.get("cloth", []):
		var cloth := _cloth_record(span, item)
		var t_keep: float = float(cloth["t"]) if keep_a else 1.0 - float(cloth["t"])
		if not wires.is_empty() and t_keep <= float(wires[0]["frac"]) and randf() < PIN_CHANCE:
			cloth["f"] = t_keep / float(wires[0]["frac"]) * float(wires[0]["count"])
			pinned.append(cloth)
		else:
			_fall(cloth)
	var console: Dictionary = span["console"]
	var inset: float = console["inset"]
	var node := _mesh_node("WireTail")
	node.mesh = ArrayMesh.new()
	var tail := {"node": node, "wires": wires, "wall": a, "out": out, "ground": ground, "time": 0.0,
		"console_at": a + out * inset, "console_size": console["size"], "console_color": console["color"],
		"sparks": not bool(span["laundry"]) and not wires.is_empty(), "next_spark": 0.0, "cloth": pinned}
	_draw_tail(tail)
	if not _tails_of.has(keeper):
		_tails_of[keeper] = []
	_tails_of[keeper].append(tail)
	if wires.is_empty():
		return
	_swinging.append(tail)
	set_process(true)
	if tail["sparks"] and _swinging.size() <= SPARK_MAX_TAILS:
		var first: PackedVector3Array = wires[0]["pts"]
		Fx.sparks(self, first[first.size() - 1], SPARK_COLOR, 18, 6.0)


## Ein Verlet-Schritt für alle Leitungen eines Endes. Punkt 0 hängt fest an der Konsole.
static func _step(tail: Dictionary) -> void:
	var wall: Vector3 = tail["wall"]
	var out: Vector3 = tail["out"]
	var floor_y: float = float(tail["ground"]) + 0.04
	var drop := Vector3(0.0, -GRAVITY * STEP * STEP, 0.0)
	for w: Dictionary in tail["wires"]:
		var pts: PackedVector3Array = w["pts"]
		var prev: PackedVector3Array = w["prev"]
		var anchor: Vector3 = w["anchor"]
		var rest: float = w["rest"]
		var n := pts.size()
		for k in range(1, n):
			var p := pts[k]
			var v := (p - prev[k]) * DAMPING
			prev[k] = p
			pts[k] = p + v + drop
		for it in ITERATIONS:
			pts[0] = anchor
			for k in n - 1:
				var d := pts[k + 1] - pts[k]
				var dist := d.length()
				if dist < 0.0001:
					continue
				var fix := d * ((dist - rest) / dist)
				if k == 0:
					pts[k + 1] -= fix
				else:
					pts[k] += fix * 0.5
					pts[k + 1] -= fix * 0.5
			for k in range(1, n):
				var p := pts[k]
				var into := (p - wall).dot(out)
				if into < WALL_GAP:
					p += out * (WALL_GAP - into)
				if p.y < floor_y:
					p.y = floor_y
					var q := prev[k]
					prev[k] = Vector3(lerpf(q.x, p.x, 0.4), floor_y, lerpf(q.z, p.z, 0.4))   # Reibung am Boden
				pts[k] = p
		w["pts"] = pts
		w["prev"] = prev


func _draw_tail(tail: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w: Dictionary in tail["wires"]:
		tube(st, w["pts"], float(w["radius"]), w["color"])
	box(st, tail["console_at"], tail["console_size"], tail["console_color"])
	var node: MeshInstance3D = tail["node"]
	var mesh: ArrayMesh = node.mesh
	mesh.clear_surfaces()
	st.commit(mesh)


# ------------------------------------------------------------------------------------------------------------------
#  Geometrie
# ------------------------------------------------------------------------------------------------------------------

## Fertige Geometrie eines ganzen Strangs (Leitungen + beide Konsolen) als Mesh-Arrays.
static func _span_geometry(span: Dictionary) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a: Vector3 = span["a"]
	var b: Vector3 = span["b"]
	var sag: float = span["sag"]
	for w: Dictionary in span["wires"]:
		var off: Vector3 = w["offset"]
		tube(st, catenary(a + off, b + off, sag * float(w["sag"])), float(w["radius"]), w["color"])
	var console: Dictionary = span["console"]
	var out: Vector3 = span["out"]
	var inset: float = console["inset"]
	box(st, a + out * inset, console["size"], console["color"])
	box(st, b - out * inset, console["size"], console["color"])
	return st.commit_to_arrays()


## Durchhängende Linie von a nach b (Parabel), sag = tiefster Punkt unter der Sehne.
static func catenary(a: Vector3, b: Vector3, sag: float) -> PackedVector3Array:
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var segments := clampi(int(length / 3.0), 5, 12)
	var pts := PackedVector3Array()
	for i in segments + 1:
		var t := float(i) / float(segments)
		var p := a.lerp(b, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		pts.append(p)
	return pts


## Vierkant-Röhre entlang pts (glatte Normalen). Kein Backface-Culling im Material, die Windung ist deshalb unkritisch.
static func tube(st: SurfaceTool, pts: PackedVector3Array, radius: float, color: Color) -> void:
	var n := pts.size()
	if n < 2:
		return
	var rings: Array = []
	for i in n:
		var d: Vector3
		if i == 0:
			d = pts[1] - pts[0]
		elif i == n - 1:
			d = pts[n - 1] - pts[n - 2]
		else:
			d = pts[i + 1] - pts[i - 1]
		d = d.normalized()
		var s := d.cross(Vector3.UP)
		if s.length() < 0.01:
			s = d.cross(Vector3.RIGHT)
		s = s.normalized()
		var u := s.cross(d).normalized()
		rings.append([(s + u).normalized(), (s - u).normalized(), (-s - u).normalized(), (-s + u).normalized()])
	st.set_color(color)
	for i in n - 1:
		for k in 4:
			var k2 := (k + 1) % 4
			var n00: Vector3 = rings[i][k]
			var n01: Vector3 = rings[i][k2]
			var n10: Vector3 = rings[i + 1][k]
			var n11: Vector3 = rings[i + 1][k2]
			var v00 := pts[i] + n00 * radius
			var v01 := pts[i] + n01 * radius
			var v10 := pts[i + 1] + n10 * radius
			var v11 := pts[i + 1] + n11 * radius
			_tri(st, v00, n00, v11, n11, v01, n01)
			_tri(st, v00, n00, v10, n10, v11, n11)


static func _tri(st: SurfaceTool, p0: Vector3, n0: Vector3, p1: Vector3, n1: Vector3, p2: Vector3, n2: Vector3) -> void:
	st.set_normal(n0)
	st.add_vertex(p0)
	st.set_normal(n1)
	st.add_vertex(p1)
	st.set_normal(n2)
	st.add_vertex(p2)


## Achsparalleler Quader mit flachen Normalen (Konsolen an den Wänden).
static func box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	st.set_color(color)
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]
	for f: Array in faces:
		var nrm: Vector3 = f[0]
		var ta: Vector3 = f[1]
		var tb: Vector3 = f[2]
		var c := center + nrm * (h * nrm.abs()).length()
		var ea := ta * (h * ta.abs()).length()
		var eb := tb * (h * tb.abs()).length()
		var p00 := c - ea - eb
		var p10 := c + ea - eb
		var p11 := c + ea + eb
		var p01 := c - ea + eb
		_tri(st, p00, nrm, p11, nrm, p10, nrm)
		_tri(st, p00, nrm, p01, nrm, p11, nrm)
