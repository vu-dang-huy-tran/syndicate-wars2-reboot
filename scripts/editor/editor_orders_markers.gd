extends RefCounted
## editor_orders_markers.gd – BEFEHLE IN DER STADT (Missionseditor; Nutzer 2026-10-13: „eine Figur geht per Zeit-Trigger
## irgendwo hin, legt dort eine Bombe ab, nimmt einen Koffer mit und geht woanders hin“): je Schritt eines Befehlssatzes ein
## Marker – nummerierte Wegmarken für GO TO, kleine Zeichen (Bombe, Koffer, Blitz, Uhr …) dort, wo der Schritt geschieht –
## und Linien von der Person durch alle Wege. Man sieht den Plan der Figur in der Stadt, ohne das Skript zu lesen.
##
## Ein Teil von editor_markers.gd (sync, _draw_paths und script_roles rufen hier hinein), eigene Datei, damit die Befehle an
## EINER Stelle stehen. Lädt editor_markers.gd NICHT vor (der lädt diese Datei, ein Kreis bräche das Parsen) – die
## Marker-Instanz kommt als Argument herein und liefert ihre Bausteine (_ensure, _place, _set_label, _flat, _add_ring).
## Auswahl eines Markers: {"type": "order_step", "id": Figur, "set": Satz, "index": Schritt (0-basiert)} – das Formular
## dazu baut editor_orders.gd.

const MissionData = preload("res://scripts/mission/mission_data.gd")
const OrdersData = preload("res://scripts/mission/orders_data.gd")
const Cargo = preload("res://scripts/data/cargo.gd")

## Farbe je Befehlssatz (A, B, C, D …): Bernstein zuerst – keine Teamfarbe, damit man Befehle nie für eine Streife hält
const SET_COLORS := [Color(1.0, 0.72, 0.2), Color(1.0, 0.42, 0.82), Color(0.55, 1.0, 0.4), Color(0.45, 0.82, 1.0)]
const COL_BOMB := Color(1.0, 0.3, 0.2)
const COL_POWER := Color(1.0, 0.92, 0.25)
const COL_CLOCK := Color(0.92, 0.94, 1.0)
## Linien etwas über den Patrouillen (0,25 m), damit sich beide nicht verdecken
const LIFT := 0.35
## Zeichen, die am selben Ort geschehen (Bombe nach dem Weg, dann Uhr …), stehen im Kreis um den Wegpunkt
const AROUND_RADIUS := 1.15
const AROUND_STEP := 1.05
## GO TO ein Ding (Zone, Koffer, Person): die Wegmarke steht so weit davor, statt genau auf dessen eigenem Marker
const THING_GAP := 1.0
## Kurzwörter im Schild – die vollen Sätze stehen im Formular
const SHORT := {OrdersData.STEP_GO: "GO", OrdersData.STEP_WAIT: "WAIT", OrdersData.STEP_PLACE_BOMB: "BOMB",
	OrdersData.STEP_PICK_UP: "TAKE", OrdersData.STEP_DROP: "DROP", OrdersData.STEP_POWER_OFF: "POWER OFF",
	OrdersData.STEP_FACE: "FACE", OrdersData.STEP_LEAVE: "LEAVE MAP"}


static func set_color(index: int) -> Color:
	return SET_COLORS[posmod(index, SET_COLORS.size())]


## Schlüssel eines Schrittmarkers – dieselbe Form, die editor_markers.selection_key für "order_step" bildet
static func key_of(unit_id: String, set_id: String, index: int) -> String:
	return "ostep:%s:%s:%d" % [unit_id, set_id, index]


# ==============================================================================
#  MARKER (editor_markers.sync)
# ==============================================================================

## Je Schritt ein Marker; alive bekommt die Schlüssel (der Abgleich räumt den Rest weg)
static func sync(markers, data: Dictionary, alive: Dictionary) -> void:
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if not (value is Dictionary) or MissionData.is_spider(value):
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		var sets := OrdersData.sets_of(unit)
		for s in sets.size():
			if not (sets[s] is Dictionary):
				continue
			var order_set: Dictionary = sets[s]
			var set_id := str(order_set.get("id", ""))
			var color := set_color(s)
			var chain := OrdersData.chain(data, unit, order_set)
			var steps := OrdersData.steps_of(order_set)
			var spot := MissionData.v3(unit.get("pos"))
			var around := 0
			for i in steps.size():
				if not (steps[i] is Dictionary) or i >= chain.size():
					continue
				var step: Dictionary = steps[i]
				var kind := str(step.get("do", ""))
				var point: Dictionary = chain[i]
				var at: Vector3 = point["pos"]
				var level := int(point["level"])
				var place := at
				if bool(point["moved"]) and at.distance_to(spot) > 0.3:
					var from := spot
					spot = at
					around = 0
					# Ziel ist ein Ding mit eigenem Marker: knapp davor, auf der Seite, von der er kommt
					if kind == OrdersData.STEP_GO and OrdersData.target_kind(step.get("to")) != OrdersData.TARGET_POS \
							and from.distance_to(at) > THING_GAP * 2.0:
						place = at + (from - at).normalized() * THING_GAP
				else:
					# Am selben Ort wie der Schritt davor: im Kreis darum (Bombe, Uhr, Koffer nicht übereinander)
					around += 1
					var angle := float(around) * AROUND_STEP
					place = at + Vector3(cos(angle), 0.0, sin(angle)) * AROUND_RADIUS
				var extra := ""
				if kind == OrdersData.STEP_PICK_UP or kind == OrdersData.STEP_DROP:
					extra = str(MissionData.find(data, "items", str(step.get("item", ""))).get("weapon", ""))
				elif kind == OrdersData.STEP_PLACE_BOMB:
					extra = str(step.get("weapon", ""))   # REMOTE EXPLOSIVE hat ein eigenes Zeichen (Paket mit Antenne)
				var key := key_of(unit_id, set_id, i)
				var sig := "ostep|%s|%s|%s" % [kind, color.to_html(), extra]
				var g = markers._ensure(key, sig, func() -> Node3D: return _marker(markers, kind, color, extra))
				var yaw := float(step.get("yaw", 0.0)) if kind == OrdersData.STEP_FACE else 0.0
				markers._place(g, place, yaw)
				g.pick = place + Vector3(0.0, 0.6, 0.0)
				g.selection = {"type": "order_step", "id": unit_id, "set": set_id, "index": i}
				var short := "%s%d" % [set_id, i + 1]
				markers._set_label(g, "%s %s %s" % [short, str(OrdersData.STEP_ICONS.get(kind, "?")), _words(data, step)],
					color, level, short)
				alive[key] = true


## Kurzform im Schild: "GO · RUN", "BOMB 10 S", "TAKE BRIEFCASE", "WAIT 5 S"
static func _words(data: Dictionary, step: Dictionary) -> String:
	var kind := str(step.get("do", ""))
	var word := str(SHORT.get(kind, kind.to_upper()))
	match kind:
		OrdersData.STEP_GO:
			return word + (" · RUN" if str(step.get("gait", "")) == OrdersData.GAIT_RUN else "")
		OrdersData.STEP_WAIT:
			return "%s %s S" % [word, OrdersData._num_text(step.get("seconds", 0.0))]
		OrdersData.STEP_PLACE_BOMB:
			if OrdersData.is_remote_step(step):
				return "REMOTE BOMB"   # kein Zünder – DETONATE BOMB einer Regel zündet sie
			return "%s %s S" % [word, OrdersData._num_text(step.get("fuse", OrdersData.DEFAULT_FUSE))]
		OrdersData.STEP_PICK_UP:
			var item := MissionData.find(data, "items", str(step.get("item", "")))
			return word + (" " + MissionData.item_name(str(item.get("weapon", ""))).to_upper() if not item.is_empty() else " ?")
	return word


## Marker eines Schritts: Ring in der Farbe des Satzes (die Auswahl leuchtet daran) und ein kleines Zeichen der Schrittart
static func _marker(markers, kind: String, color: Color, extra: String) -> Node3D:
	var holder := Node3D.new()
	markers._add_ring(holder, color, 0.42)
	match kind:
		OrdersData.STEP_GO:
			# Raute wie ein Wegpunkt, aber kantig – eine Streife hat runde Perlen
			var gem := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.24
			sphere.height = 0.48
			sphere.radial_segments = 4
			sphere.rings = 2
			gem.mesh = sphere
			gem.material_override = markers._flat(color, 0.95)
			gem.position = Vector3(0.0, 0.55, 0.0)
			holder.add_child(gem)
		OrdersData.STEP_PLACE_BOMB when extra == OrdersData.REMOTE_BOMB:
			# REMOTE EXPLOSIVE (2026-10-19): flaches Paket mit schräger Antenne statt Kugel mit Lunte – kein Zünder, Funk
			var pack := MeshInstance3D.new()
			var block := BoxMesh.new()
			block.size = Vector3(0.5, 0.2, 0.32)
			pack.mesh = block
			pack.material_override = markers._flat(COL_BOMB, 0.95)
			pack.position = Vector3(0.0, 0.2, 0.0)
			holder.add_child(pack)
			var antenna := MeshInstance3D.new()
			var rod := CylinderMesh.new()
			rod.top_radius = 0.025
			rod.bottom_radius = 0.025
			rod.height = 0.45
			rod.radial_segments = 5
			antenna.mesh = rod
			antenna.material_override = markers._flat(COL_POWER, 0.95)
			antenna.position = Vector3(0.12, 0.48, 0.0)
			antenna.rotation = Vector3(0.0, 0.0, -0.45)
			holder.add_child(antenna)
		OrdersData.STEP_PLACE_BOMB:
			var bomb := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = 0.24
			ball.height = 0.48
			ball.radial_segments = 10
			ball.rings = 5
			bomb.mesh = ball
			bomb.material_override = markers._flat(COL_BOMB, 0.95)
			bomb.position = Vector3(0.0, 0.3, 0.0)
			holder.add_child(bomb)
			var fuse := MeshInstance3D.new()
			var wick := CylinderMesh.new()
			wick.top_radius = 0.03
			wick.bottom_radius = 0.03
			wick.height = 0.22
			wick.radial_segments = 5
			fuse.mesh = wick
			fuse.material_override = markers._flat(COL_POWER, 0.95)
			fuse.position = Vector3(0.06, 0.6, 0.0)
			fuse.rotation = Vector3(0.0, 0.0, -0.4)
			holder.add_child(fuse)
		OrdersData.STEP_PICK_UP, OrdersData.STEP_DROP:
			_case(markers, holder, extra, color)
			# Pfeil hoch = aufheben, runter = ablegen
			var arrow := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.32, 0.3, 0.06)
			arrow.mesh = prism
			arrow.material_override = markers._flat(color, 0.95)
			arrow.position = Vector3(0.0, 1.0, 0.0)
			if kind == OrdersData.STEP_DROP:
				arrow.rotation = Vector3(0.0, 0.0, PI)
			holder.add_child(arrow)
		OrdersData.STEP_POWER_OFF:
			# Blitz aus drei schrägen Balken
			var parts := [[Vector3(0.05, 0.85, 0.0), 0.5], [Vector3(-0.02, 0.62, 0.0), -0.9], [Vector3(-0.08, 0.4, 0.0), 0.5]]
			for part: Array in parts:
				var bar := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.07, 0.3, 0.07)
				bar.mesh = box
				bar.material_override = markers._flat(COL_POWER, 0.95)
				bar.position = part[0]
				bar.rotation = Vector3(0.0, 0.0, float(part[1]))
				holder.add_child(bar)
		OrdersData.STEP_WAIT:
			# Uhr: Zifferblatt und zwei Zeiger
			var face := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 0.28
			disc.bottom_radius = 0.28
			disc.height = 0.04
			disc.radial_segments = 16
			face.mesh = disc
			face.material_override = markers._flat(COL_CLOCK, 0.9)
			face.position = Vector3(0.0, 0.6, 0.0)
			face.rotation = Vector3(PI / 2.0, 0.0, 0.0)
			holder.add_child(face)
			for hand: Array in [[Vector3(0.0, 0.68, 0.03), 0.0, 0.17], [Vector3(0.05, 0.6, 0.03), PI / 2.0, 0.12]]:
				var pointer := MeshInstance3D.new()
				var stick := BoxMesh.new()
				stick.size = Vector3(0.035, float(hand[2]), 0.02)
				pointer.mesh = stick
				pointer.material_override = markers._flat(Color(0.1, 0.1, 0.15), 0.95)
				pointer.position = hand[0]
				pointer.rotation = Vector3(0.0, 0.0, float(hand[1]))
				holder.add_child(pointer)
		OrdersData.STEP_FACE:
			var arrow := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.4, 0.5, 0.05)
			arrow.mesh = prism
			arrow.material_override = markers._flat(color, 0.9)
			arrow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
			arrow.position = Vector3(0.0, 0.12, -0.7)
			holder.add_child(arrow)
		OrdersData.STEP_LEAVE:
			# Pfeil nach oben aus dem Ring heraus: er verschwindet von der Karte
			var arrow := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.45, 0.5, 0.08)
			arrow.mesh = prism
			arrow.material_override = markers._flat(color, 0.95)
			arrow.position = Vector3(0.0, 0.75, 0.0)
			holder.add_child(arrow)
			var shaft := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.12, 0.4, 0.06)
			shaft.mesh = box
			shaft.material_override = markers._flat(color, 0.95)
			shaft.position = Vector3(0.0, 0.32, 0.0)
			holder.add_child(shaft)
	for child: Node in holder.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


## Koffer (oder Datenkern …) aufrecht im Ring – das echte Modell aus cargo.gd; ohne Missionsgegenstand ein schlichter Kasten
static func _case(markers, holder: Node3D, cargo_id: String, color: Color) -> void:
	if Cargo.has(cargo_id) and markers.editor != null and markers.editor.materials != null:
		var model: Node3D = Cargo.build(cargo_id, markers.editor.materials)
		if model != null:
			model.position = Vector3(0.0, 0.1, 0.0)
			holder.add_child(model)
			return
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.45, 0.32, 0.12)
	box.mesh = mesh
	box.material_override = markers._flat(color.darkened(0.3), 0.95)
	box.position = Vector3(0.0, 0.3, 0.0)
	holder.add_child(box)


# ==============================================================================
#  LINIEN (editor_markers._draw_paths)
# ==============================================================================

## Wege aller Befehle: [[von, nach, Farbe, gestrichelt], …] – von der Person durch jeden GO TO / PICK UP; danach, wenn der
## Satz mit BACK TO POST endet, gestrichelt zurück. Hell, wenn die Person oder einer ihrer Schritte gewählt ist.
static func path_segments(markers, data: Dictionary) -> Array:
	var out: Array = []
	var highlight := str(markers._highlight)
	var lift := Vector3(0.0, LIFT, 0.0)
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if not (value is Dictionary) or MissionData.is_spider(value):
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		var sets := OrdersData.sets_of(unit)
		if sets.is_empty():
			continue
		var mine := highlight == "unit:" + unit_id or highlight.begins_with("ostep:%s:" % unit_id)
		var home := MissionData.v3(unit.get("pos"))
		for s in sets.size():
			if not (sets[s] is Dictionary):
				continue
			var order_set: Dictionary = sets[s]
			var color := set_color(s)
			color.a = 0.95 if mine else 0.5
			var prev := home
			for point: Variant in OrdersData.chain(data, unit, order_set):
				if not (point is Dictionary) or not bool((point as Dictionary)["moved"]):
					continue
				var b: Vector3 = (point as Dictionary)["pos"]
				if prev.distance_to(b) > 0.3:
					out.append([prev + lift, b + lift, color, false])
				prev = b
			if str(order_set.get("then", "")) == OrdersData.THEN_RESUME and prev.distance_to(home) > 0.3:
				var back := color
				back.a *= 0.6
				out.append([prev + lift, home + lift, back, true])
	return out


# ==============================================================================
#  ROLLEN IM SKRIPT (goldene Zeilen unter den Schildern, editor_markers.script_roles)
# ==============================================================================

## "▶ ORDERS A" unter der Person, "▣ TAKEN BY 5F75" unter dem Koffer, "▸ 5F75 GOES HERE" unter Zone/Objekt
static func add_roles(data: Dictionary, tags: Dictionary) -> void:
	for value: Variant in (data.get("units", []) if data.get("units") is Array else []):
		if not (value is Dictionary) or MissionData.is_spider(value):
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		for entry: Variant in OrdersData.sets_of(unit):
			if not (entry is Dictionary):
				continue
			var order_set: Dictionary = entry
			var at_start := str(order_set.get("start", "")) == OrdersData.START_AT_START
			_add_tag(tags, "unit:" + unit_id, "▶ ORDERS %s%s" % [OrdersData.set_label(order_set), " (AT START)" if at_start else ""])
			for step: Variant in OrdersData.steps_of(order_set):
				if not (step is Dictionary):
					continue
				match str((step as Dictionary).get("do", "")):
					OrdersData.STEP_PICK_UP:
						_add_tag(tags, "item:" + str((step as Dictionary).get("item", "")), "▣ TAKEN BY " + unit_id)
					OrdersData.STEP_GO:
						var to: Variant = (step as Dictionary).get("to")
						var id := OrdersData.target_id(to)
						match OrdersData.target_kind(to):
							OrdersData.TARGET_ZONE:
								_add_tag(tags, "zone:" + id, "▸ %s GOES HERE" % unit_id)
							OrdersData.TARGET_OBJECT:
								var prefix := "prop:" if MissionData.object_list_of(data, id) == "props" else "object:"
								_add_tag(tags, prefix + id, "▸ %s GOES HERE" % unit_id)


static func _add_tag(tags: Dictionary, key: String, text: String) -> void:
	if key.ends_with(":"):
		return
	var list: PackedStringArray = tags.get(key, PackedStringArray())
	if not list.has(text):
		list.append(text)
	tags[key] = list
