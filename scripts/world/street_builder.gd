extends RefCounted
## street_builder.gd – Straßenraum: Laternen, Hochbrücke, Clutter (Kisten, Fässer, Säcke, Poller)
## und Fahrbahnmarkierungen.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const DistrictLighting = preload("res://scripts/world/district_lighting.gd")

var _ctx: BuildContext
## Boden-Oberkante an (x, z) (city_builder.ground_at) – nur mit Gelände gesetzt, sonst ungültig
var ground := Callable()


func _init(ctx: BuildContext) -> void:
	_ctx = ctx


## Laterne: Mast, leuchtender Kopf und farbiger Lichtkegel nach unten (sichtbar im Nebel).
## allow_dead = false: von Hand gesetzte Laternen (Mission) brennen immer. Sonst entscheidet der Stadtteil (district_lighting.gd):
## in ärmeren Vierteln ist ein Teil der Laternen ausgefallen (dunkler Kopf, kein Lichtkegel) oder flackert.
func build_street_light(parent: Node3D, pos: Vector3, allow_dead := true) -> void:
	# Der Wurf bleibt (RNG-Invariante der Stadt), die Farbe kommt aus der Laternentabelle des Viertels
	var color := _ctx.pick_neon()
	color = Districts.LAMP_COLORS.get(Districts.at_position(pos), color)
	var state := DistrictLighting.lamp_state(pos) if allow_dead else DistrictLighting.LAMP_OK

	var lamp := Node3D.new()
	lamp.name = "StreetLight"
	lamp.add_to_group("street_lights")
	lamp.position = pos
	parent.add_child(lamp)

	lamp.add_child(MeshFactory.instance(MeshFactory.tapered_cylinder(0.06, 0.08, 4.0),
		_ctx.materials.metal, Vector3(0.0, 2.0, 0.0)))
	if state == DistrictLighting.LAMP_DEAD:
		# Ausgefallen: dunkler Kopf, kein Lichtkegel. Der Kopf bleibt eine Kugel – die Zerstörung (props.gd "lamp") sucht sie.
		lamp.set_meta("lamp_dead", true)
		lamp.add_child(MeshFactory.instance(MeshFactory.sphere(0.18, 0.36), _ctx.materials.make(Color(0.07, 0.07, 0.08), 0.5, 0.3),
			Vector3(0.0, 4.0, 0.0), false))
		return
	lamp.add_child(MeshFactory.instance(MeshFactory.sphere(0.18, 0.36), _ctx.materials.emissive(color, 6.0), Vector3(0.0, 4.0, 0.0), false))
	var cone := SpotLight3D.new()
	cone.light_color = color
	cone.light_energy = Config.STREET_LIGHT_ENERGY * DistrictLighting.lamp_energy_scale(pos)
	cone.light_volumetric_fog_energy = 2.5
	cone.spot_range = 11.0
	cone.spot_angle = 55.0
	cone.spot_attenuation = 0.6
	cone.position = Vector3(0.0, 3.8, 0.0)
	cone.rotation_degrees.x = -90.0  # nach unten
	lamp.add_child(cone)
	if state == DistrictLighting.LAMP_FLICKER and _ctx.lights != null:
		_ctx.lights.add_flicker(cone)   # Wackelkontakt: das Licht setzt gelegentlich aus (LightAnimator)
	# Schwaches Rundumlicht für die Fassaden neben der Laterne. Standardmäßig AUS: das waren ~450 Lichter
	# extra, und Lichter sind hier der teuerste Posten auf der Render-CPU. Die Wand daneben hellt jetzt
	# SSIL auf (world_environment_builder.gd). Siehe Config.STREET_LIGHT_FILL.
	if Config.STREET_LIGHT_FILL:
		lamp.add_child(MeshFactory.omni_light(color, 0.5, 6.0, Vector3(0.0, 3.7, 0.0)))


## Zebrastreifen an jeder Kreuzung, einer pro Straßenarm: nur die Navigation – gezeichnet werden sie vom
## Straßen-Shader (shaders/street_surface.gdshader), ebenso Mittel- und Randlinien. Das Navigations-Rechteck
## verbindet die Gehwege auf beiden Seiten.
func build_crosswalks(_parent: Node3D, navigation: CityNavigation) -> void:
	var street_width := Config.BLOCK_SPACING - Config.SIDEWALK_SIZE
	var center_offset := street_width / 2.0 + Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH / 2.0
	# Navigation reicht über die Bordsteine hinaus bis zur Gehweg-Navigation (Agenten-Radius 0.5)
	var nav_length := street_width + 1.0
	var lines := street_lines()
	for sx in lines:
		for sz in lines:
			var junction := Vector3(sx, 0.0, sz)
			if Districts.in_superblock(junction):
				continue  # Kreuzung mitten in einem Wahrzeichen-Platz gibt es nicht
			for side: float in [-1.0, 1.0]:
				# Über die Nord-Süd-Straße (x = sx) hinweg, nördlich/südlich der Kreuzung
				var across_x := junction + Vector3(0.0, 0.0, side * center_offset)
				# über eine im Straßen-Editor geschlossene Straße führt kein Zebrastreifen (dort liegt Gehweg)
				if not Districts.in_superblock(across_x) and not StreetLayout.covered(across_x):
					navigation.add_crosswalk(across_x, nav_length, Config.CROSSWALK_WIDTH)
				# Über die Ost-West-Straße (z = sz) hinweg, westlich/östlich der Kreuzung
				var across_z := junction + Vector3(side * center_offset, 0.0, 0.0)
				if not Districts.in_superblock(across_z) and not StreetLayout.covered(across_z):
					navigation.add_crosswalk(across_z, Config.CROSSWALK_WIDTH, nav_length)


## Mittellinien der Straßen zwischen den Blöcken (Nord-Süd bei x = Wert, Ost-West bei z = Wert).
static func street_lines() -> Array[float]:
	var lines: Array[float] = []
	var half_blocks := Config.half_blocks()
	for i in range(-half_blocks, half_blocks):
		lines.append((i + 0.5) * Config.BLOCK_SPACING)
	return lines


## Erhöhter Fußgängersteg über einer Straße, getragen von Pfeilern an den Kreuzungen.
## Die Pfeiler haben Kollision und kommen unter die Fahrbahn-Navigation (werden umgangen).
func build_skywalk(parent: Node3D, navigation: Node3D) -> void:
	if Terrain.active:
		_build_skywalk_terrain(parent, navigation)
		return
	var mats := _ctx.materials
	var cyan: Color = Config.NEON_COLORS[0]
	var x := Config.BLOCK_SPACING / 2.0
	var length := Config.city_size()   # Testkarte: Straßen enden am Rand der kleinen Stadt

	var skywalk := Node3D.new()
	skywalk.name = "Skywalk"
	skywalk.position = Vector3(x, Config.SKYWALK_HEIGHT, 0.0)
	parent.add_child(skywalk)

	skywalk.add_child(MeshFactory.instance(MeshFactory.box(Vector3(3.2, 0.4, length)), mats.metal, Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		skywalk.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.08, 1.0, length)), mats.metal, Vector3(side * 1.55, 0.7, 0.0)))
		skywalk.add_child(MeshFactory.instance(
			MeshFactory.box(Vector3(0.1, 0.06, length)), mats.emissive(cyan, 3.0), Vector3(side * 1.6, -0.2, 0.0), false))

	var half_blocks := Config.half_blocks()
	for i in range(-half_blocks, half_blocks):
		var z := (i + 0.5) * Config.BLOCK_SPACING
		navigation.add_child(MeshFactory.static_box(
			"SkywalkPillar",
			Vector3(0.7, Config.SKYWALK_HEIGHT, 0.7),
			Vector3(x, Config.SKYWALK_HEIGHT / 2.0, z),
			mats.metal,
			Config.LAYER_BUILDINGS
		))
		skywalk.add_child(MeshFactory.omni_light(cyan, 2.0, 8.0, Vector3(0.0, -0.8, z + Config.BLOCK_SPACING / 2.0)))


## Sorten des Straßen-Clutters (props.gd kennt sie als "crate", "bin", "bag", "bollard")
const CLUTTER_KINDS := ["crate", "bin", "bag", "bollard"]


## Aussehen einer Clutter-Sorte: [Mesh, Material, Kollisionsgröße (ZERO = keine), Höhe des Ursprungs über dem Boden]
func clutter_look(kind: String) -> Array:
	var mats := _ctx.materials
	match kind:
		"crate":
			return [MeshFactory.box(Vector3(0.7, 0.7, 0.7)), mats.make(Color(0.35, 0.28, 0.18), 0.9, 0.0), Vector3(0.7, 0.7, 0.7), 0.35]
		"bin":
			return [MeshFactory.cylinder(0.33, 0.9), mats.make(Color(0.2, 0.25, 0.3), 0.5, 0.7), Vector3(0.66, 0.9, 0.66), 0.45]
		"bag":
			return [MeshFactory.sphere(0.4, 0.55), mats.make(Color(0.08, 0.08, 0.1), 0.95, 0.0), Vector3(0.7, 0.5, 0.7), 0.25]
	return [MeshFactory.cylinder(0.1, 0.9), mats.metal, Vector3.ZERO, Config.SIDEWALK_HEIGHT + 0.45]


## EIN Stück Clutter an einer vorgegebenen Stelle (Missionseditor): ein eigenes MultiMesh mit einer Instanz in
## der Gruppe "clutter" – props.gd meldet es genauso an wie die Felder aus build_clutter (umwerfen, zerschießen,
## lose Körper). ground = Bodenhöhe an der Stelle. Der Quader liegt wie bei build_clutter auf LAYER_LOOSE: Er ist
## nur der Platzhalter, aus dem props.add_clutter den losen Körper macht, und stanzt KEIN Loch ins Wegenetz
## (Agenten sollen Müll wegschieben, nicht umlaufen). Entsteht das Stück erst nach props.setup (Editor), muss
## der Aufrufer props.add_clutter(instance, kind, collisions) selbst rufen.
func build_clutter_at(parent: Node3D, collider_parent: Node3D, kind: String, ground: Vector3, yaw: float) -> MultiMeshInstance3D:
	var look := clutter_look(kind)
	var xform := Transform3D(Basis(Vector3.UP, yaw), ground + Vector3(0.0, float(look[3]), 0.0))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = look[0]
	multimesh.instance_count = 1
	multimesh.set_instance_transform(0, xform)
	var collisions := [null]
	var shape_size: Vector3 = look[2]
	if shape_size != Vector3.ZERO:
		var body := StaticBody3D.new()
		body.name = "EditorClutterCollider"
		body.collision_layer = Config.LAYER_LOOSE
		body.collision_mask = 0
		collider_parent.add_child(body)
		var box := BoxShape3D.new()
		box.size = shape_size
		var collision := CollisionShape3D.new()
		collision.shape = box
		collision.transform = xform
		body.add_child(collision)
		collisions[0] = collision
	var instance := MultiMeshInstance3D.new()
	instance.name = "Clutter"
	instance.multimesh = multimesh
	instance.material_override = look[1]
	instance.set_meta("kind", kind)
	instance.set_meta("collisions", collisions)
	# Vom Editor gesetzt: props.gd lässt das Stück genau an dieser Pose (kein Anheben, Freirücken oder Weglassen)
	instance.set_meta("exact", true)
	instance.add_to_group("clutter")
	parent.add_child(instance)
	return instance


## Skywalk auf dem Gelände: Jeder Pfeiler steht auf der Fahrbahn und trägt das Deck SKYWALK_HEIGHT darüber; zwischen
## zwei Pfeilern ist das Deck ein geneigter Abschnitt. Gleiche Teile wie build_skywalk (Deck, Geländer, Leuchtstreifen,
## Rundumlichter in den Feldmitten) – es wird nicht gewürfelt.
func _build_skywalk_terrain(parent: Node3D, navigation: Node3D) -> void:
	var mats := _ctx.materials
	var cyan: Color = Config.NEON_COLORS[0]
	var x := Config.BLOCK_SPACING / 2.0
	var skywalk := Node3D.new()
	skywalk.name = "Skywalk"
	parent.add_child(skywalk)
	var half_blocks := Config.half_blocks()
	var stops: Array[float] = [-Config.city_size() / 2.0]
	for i in range(-half_blocks, half_blocks):
		stops.append((i + 0.5) * Config.BLOCK_SPACING)
	stops.append(Config.city_size() / 2.0)
	for i in stops.size() - 1:
		var a := Vector3(x, Terrain.height_at(x, stops[i]) + Config.SKYWALK_HEIGHT, stops[i])
		var b := Vector3(x, Terrain.height_at(x, stops[i + 1]) + Config.SKYWALK_HEIGHT, stops[i + 1])
		var length := a.distance_to(b)
		var span := Node3D.new()
		span.name = "Span_%d" % i
		span.position = (a + b) * 0.5
		span.rotation.x = atan2(a.y - b.y, b.z - a.z)   # Deck von a nach b geneigt (lokal +Z entlang der Achse)
		skywalk.add_child(span)
		span.add_child(MeshFactory.instance(MeshFactory.box(Vector3(3.2, 0.4, length)), mats.metal, Vector3.ZERO))
		for side: float in [-1.0, 1.0]:
			span.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.08, 1.0, length)), mats.metal, Vector3(side * 1.55, 0.7, 0.0)))
			span.add_child(MeshFactory.instance(
				MeshFactory.box(Vector3(0.1, 0.06, length)), mats.emissive(cyan, 3.0), Vector3(side * 1.6, -0.2, 0.0), false))
		if i > 0 and i < stops.size() - 2:
			span.add_child(MeshFactory.omni_light(cyan, 2.0, 8.0, Vector3(0.0, -0.8, 0.0)))
	for i in range(-half_blocks, half_blocks):
		var z := (i + 0.5) * Config.BLOCK_SPACING
		var foot := Terrain.height_at(x, z)
		navigation.add_child(MeshFactory.static_box(
			"SkywalkPillar",
			Vector3(0.7, Config.SKYWALK_HEIGHT, 0.7),
			Vector3(x, foot + Config.SKYWALK_HEIGHT / 2.0, z),
			mats.metal,
			Config.LAYER_BUILDINGS
		))


## Straßen-Clutter: Optik als MultiMesh (ein Draw-Call pro Typ), Kollision als Shapes an
## einem StaticBody unter der NavigationRegion.
## LOSER MÜLL (2026-09-27): Kiste, Tonne und Sack macht props.gd zu Jolt-Körpern, die Figuren beim Laufen
## wegschieben (KINDS["loose"]). Die Quader hier tragen nur noch den PLATZ jedes Körpers und werden danach
## freigegeben. Sie liegen deshalb auf Config.LAYER_LOOSE statt LAYER_BUILDINGS: Das NavMesh backt nur
## GROUND | BUILDINGS (city_navigation, geometry_collision_mask) und stanzt so KEINE Löcher mehr um den Müll –
## mit Löchern liefen Agenten und Passanten um jede Kiste herum und schöben nie etwas (gemessen: ein Agent,
## quer über eine Kiste geschickt, ging außen herum, die Kiste schlief weiter).
func build_clutter(parent: Node3D, navigation: Node3D) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var half_blocks := Config.half_blocks()

	var colliders := StaticBody3D.new()
	colliders.name = "ClutterColliders"
	colliders.collision_layer = Config.LAYER_LOOSE
	colliders.collision_mask = 0
	navigation.add_child(colliders)

	# Alles steht im Gehweg-Streifen zwischen Bordstein und Hausfassade,
	# die Blockecken (Zebrastreifen-Zugänge) bleiben frei.
	var curb := Config.SIDEWALK_SIZE / 2.0
	var along_limit := curb - Config.CROSSWALK_OFFSET - Config.CROSSWALK_WIDTH - 1.5
	const KINDS := CLUTTER_KINDS  # für die Zerstörung (props.gd)
	# [Mesh, Material, Kollisionsgröße (ZERO = keine), Anzahl, Abstand vom Blockzentrum, Höhe des Ursprungs]
	# Stückzahlen gelten für die GANZE Stadt und sind mit ihr mitgewachsen (Blockraster 33 -> 66 m).
	# Alles davon steckt in je EINEM MultiMesh, kostet also je einen Draw Call. Aussehen aus clutter_look –
	# dieselbe Quelle nutzt der Missionseditor für einzeln gesetzte Stücke.
	var counts := {"crate": [420, curb - 1.0], "bin": [310, curb - 1.1], "bag": [460, curb - 1.35], "bollard": [690, curb - 0.35]}
	var types := []
	for kind: String in KINDS:
		var look := clutter_look(kind)
		types.append([look[0], look[1], look[2], counts[kind][0], counts[kind][1], look[3]])
	for type_index in types.size():
		var type: Array = types[type_index]
		var collisions := []  # je Instanz ihre Kollision (oder null)
		var shape_size: Vector3 = type[2]
		var count: int = type[3]
		var edge_dist: float = type[4]
		var y: float = type[5]

		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = type[0]
		multimesh.instance_count = count
		for i in count:
			var gx := rng.randi_range(-half_blocks, half_blocks)
			var gz := rng.randi_range(-half_blocks, half_blocks)
			if gx == 0 and gz == 0:
				gx = 1  # Startplatz des Agenten frei lassen
			if not Districts.landmark_at(gx, gz).is_empty():
				gx = 1  # Wahrzeichen-Plätze bleiben frei
				gz = 0
			var along := rng.randf_range(-along_limit, along_limit)
			var offset: Vector3
			match rng.randi() % 4:
				0: offset = Vector3(edge_dist, 0.0, along)
				1: offset = Vector3(-edge_dist, 0.0, along)
				2: offset = Vector3(along, 0.0, edge_dist)
				_: offset = Vector3(along, 0.0, -edge_dist)
			var pos := Vector3(gx * Config.BLOCK_SPACING, y, gz * Config.BLOCK_SPACING) + offset
			if ground.is_valid():
				pos.y += float(ground.call(pos.x, pos.z)) - Config.SIDEWALK_HEIGHT   # Gelände: auf die Gehwegplatte
			var xform := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos)
			multimesh.set_instance_transform(i, xform)
			collisions.append(null)
			if shape_size != Vector3.ZERO:
				var box := BoxShape3D.new()
				box.size = shape_size
				var collision := CollisionShape3D.new()
				collision.shape = box
				collision.transform = xform
				colliders.add_child(collision)
				collisions[i] = collision

		var instance := MultiMeshInstance3D.new()
		instance.name = "Clutter"
		instance.multimesh = multimesh
		instance.material_override = type[1]
		instance.set_meta("kind", KINDS[type_index])
		instance.set_meta("collisions", collisions)
		instance.add_to_group("clutter")
		parent.add_child(instance)
