extends RefCounted
## landmark_kit.gd – Baukasten für Wahrzeichen (scripts/world/landmarks/*.gd). Alle Positionen sind WELTKOORDINATEN;
## parent ist die Gehweg-Navigation (Ursprung = Weltursprung). Feste Körper (solid_*) bekommen Kollision (Schüsse,
## Laufwege, NavMesh) und stanzen ihren Grundriss aus dem NavMesh – sonst würden Dächer als begehbare Inseln gelten.
## Dekoration (deco) hat keine Kollision. Meshes und Materialien kommen aus den Caches (MeshFactory, materials.make),
## damit der Renderer gleiche Teile zusammenfasst – gelieferte Meshes/Materialien NICHT nachträglich verändern.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")

## NIEDRIGE KLÖTZE NICHT MITBACKEN (Nutzer 2026-10-28: „Wegfindung nicht gut, steckte im Gras vor dem Haus von Voss fest“): Eine
## 0,45-m-Bank landet im 0,25-m-Höhenraster von Recast nur EINE Zelle über dem Boden – innerhalb agent_max_climb. Ihre Oberseite hängt
## dann am Bodennetz, ihre Ecken liegen auf 0,75 m, und die langen Dreiecke einer freien Wiese ziehen diese Höhe quer über die Fläche
## (ec01 Rector Park: Netz 0,63–0,68 m über dem Rasen, der nächste Wegpunkt galt nie als erreicht, der Agent pendelte). Unter dieser
## Höhe fliegt der Körper deshalb aus dem Backen (NAV_EXCLUDE_GROUP); seine Grundfläche stanzt das Hindernis (_carve) trotzdem aus.
## Dieselbe Regel wie beim Fuß der Panzersperre (barracks._hedgehog).
const NAV_LOW_SOLID := 0.6


## Massiver Quader mit Kollision; base = Mitte der Unterkante. carve = Grundriss aus dem NavMesh stanzen.
static func solid_box(parent: Node3D, box_name: String, base: Vector3, size: Vector3, material: Material, carve := true) -> StaticBody3D:
	var body := MeshFactory.static_box(box_name, size, base + Vector3(0.0, size.y / 2.0, 0.0), material, Config.LAYER_BUILDINGS)
	parent.add_child(body)
	if carve:
		_carve(body, size.x / 2.0, size.z / 2.0, size.y)
		if size.y < NAV_LOW_SOLID:
			body.add_to_group(CityNavigation.NAV_EXCLUDE_GROUP)
	return body


## Massiver Zylinder (Turm, Tank, Mast): sichtbar rund, Kollision als Quader; base = Mitte der Unterkante.
static func solid_cylinder(parent: Node3D, cyl_name: String, base: Vector3, radius: float, height: float, material: Material,
		carve := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = cyl_name
	body.position = base + Vector3(0.0, height / 2.0, 0.0)
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.add_child(MeshFactory.instance(MeshFactory.cylinder(radius, height), material, Vector3.ZERO))
	var shape := BoxShape3D.new()
	shape.size = Vector3(radius * 1.7, height, radius * 1.7)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	if carve:
		_carve(body, radius, radius, height)
	return body


static func _carve(body: Node3D, half_x: float, half_z: float, height: float) -> void:
	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	obstacle.avoidance_enabled = false
	obstacle.height = height + 1.0
	obstacle.vertices = PackedVector3Array([
		Vector3(-half_x, 0.0, -half_z), Vector3(half_x, 0.0, -half_z), Vector3(half_x, 0.0, half_z), Vector3(-half_x, 0.0, half_z)])
	obstacle.position = Vector3(0.0, -height / 2.0, 0.0)
	body.add_child(obstacle)


## ZERSTÖRBARKEIT: Anmeldung eines fertigen Körpers als Objekt bei props.gd. Der Vertrag ist Gruppe "props" plus
## Meta "kind"; props.setup() sammelt die Gruppe beim Stadtaufbau ein. Das sind reine add_to_group/set_meta-Aufrufe:
## KEIN Würfelzug, keine Kollision, keine geänderte Baureihenfolge – die Stadt bleibt Haus für Haus dieselbe
## (dieselbe Invariante, die tower_dressing.gd:14-16 für den Detailpass beschreibt).
## Der Fußpunkt ist die Fehlerquelle Nummer eins des Umbaus: solid_box/solid_cylinder setzen den Körper auf die
## HALBE Höhe (base + size.y/2), props.gd rechnet aber mit dem FUSSPUNKT. Ein um height/2 verschobener
## Trefferzylinder steckt halb im Boden und wird von vorn nicht getroffen, dafür von schräg oben. Darum gibt es
## hier zwei Helfer und keinen Handoffset am Bauplatz: einen für Körper mit Ursprung in der Mitte, einen für
## Träger-Node3D mit Ursprung am Boden. Beide schreiben "prop_foot" IMMER hin – so hängt der Zylinder nicht
## davon ab, welchen Vorgabewert die KINDS-Tabelle für die Sorte führt.


## Körper aus solid_box/solid_cylinder (Ursprung = Mitte). body_height ist die gebaute KÖRPERHÖHE und bestimmt
## allein den Fußpunkt. reach ist die Höhe des Trefferzylinders über dem Fußpunkt; leer heißt „so hoch wie der
## Körper". Auseinander gehen die beiden, wenn die Silhouette über den Körper hinausragt: der Kugeltank des
## Kraftwerks hat 1,8 m Sockel, aber 5,9 m bis zum Kugelscheitel – mit reach 1,8 schösse man durch die Kugel
## hindurch. Die Höhe wandert immer als "prop_height" mit, weil die KINDS-Tabelle nur EINE Höhe je Sorte kennt,
## dieselbe Sorte aber in mehreren Höhen gebaut wird (Tanks 3,5–6,5 m, Flutlichtmasten 20–24 m).
static func tag_prop_centered(body: Node3D, kind: String, body_height: float, reach := 0.0) -> void:
	body.add_to_group("props")
	body.set_meta("kind", kind)
	body.set_meta("prop_height", reach if reach > 0.0 else body_height)
	body.set_meta("prop_foot", Vector3(0.0, -body_height / 2.0, 0.0))


## RADARPLATZ EINER ZENTRALE (Plan H1/H2): Metas am HQ-Körper, aus denen faction_squads zur Laufzeit das Radar baut
## (hq_radar.gd). local_foot = Fußpunkt LOKAL zum Körper (x/z zur Mitte, y = Decköberkante relativ zur Körpermitte),
## yaw = Drehung um die Hochachse (lokales +Z des Radars = Bildschirm und Hack-Standplatz). Der Standplatz liegt
## HACK_REACH vor dem Mast ("radar_spot", lokal) – auf dem Wahrzeichen-Deck muss er frei und begehbar sein.
## Keine Knoten, kein Würfel.
const RADAR_HACK_REACH := 1.9   # = hq_radar.HACK_REACH = building_interiors.RADAR_REACH


static func mark_radar(body: Node3D, local_foot: Vector3, yaw: float) -> void:
	body.set_meta("radar_anchor", local_foot)
	body.set_meta("radar_yaw", yaw)
	body.set_meta("radar_spot", local_foot + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, RADAR_HACK_REACH))
	body.set_meta("radar_hackable", true)


## Träger-Node3D, dessen Ursprung schon auf dem Boden sitzt (Muster street_builder.build_street_light): Offset null.
## height nur mitgeben, wenn die Sorte in mehreren Höhen vorkommt – 0.0 heißt „Höhe aus der KINDS-Tabelle".
static func tag_prop_standing(node: Node3D, kind: String, height := 0.0) -> void:
	node.add_to_group("props")
	node.set_meta("kind", kind)
	node.set_meta("prop_foot", Vector3.ZERO)
	if height > 0.0:
		node.set_meta("prop_height", height)


## MultiMesh-Feld (Gruppe "props_clutter"): ein Prop je Instanz, ein Draw Call für alle. collisions ist je Instanz
## deren CollisionShape3D oder null, in DERSELBEN Reihenfolge wie die Instanztransformationen (Muster
## street_builder.build_clutter). Die Instanzursprünge müssen in der MITTE des Objekts sitzen, nicht am Fuß –
## das ist die Konvention der bestehenden vier Clutter-Sorten (street_builder.gd:130-133).
static func tag_prop_clutter(node: MultiMeshInstance3D, kind: String, collisions: Array) -> void:
	node.add_to_group("props_clutter")
	node.set_meta("kind", kind)
	node.set_meta("collisions", collisions)


## Dekoration ohne Kollision. parent ist meist ein Körper aus solid_* (dann ist pos lokal) oder ein eigener Node3D.
static func deco(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, casts_shadow := true) -> MeshInstance3D:
	var instance := MeshFactory.instance(mesh, material, pos, casts_shadow)
	parent.add_child(instance)
	return instance


## Eigener Knoten für Dekoration an einer Weltposition (Kinder dann in lokalen Koordinaten).
static func group(parent: Node3D, group_name: String, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = group_name
	node.position = pos
	parent.add_child(node)
	return node


static func omni(parent: Node3D, color: Color, energy: float, light_range: float, pos: Vector3) -> OmniLight3D:
	var light := MeshFactory.omni_light(color, energy, light_range, pos)
	parent.add_child(light)
	return light


## Strahler: direction = Blickrichtung (lokal), fog = sichtbarer Kegel im Nebel.
static func spot(parent: Node3D, color: Color, energy: float, light_range: float, angle: float, pos: Vector3, direction: Vector3,
		fog := 2.0) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.spot_range = light_range
	light.spot_angle = angle
	light.spot_attenuation = 0.6
	light.light_volumetric_fog_energy = fog
	light.position = pos
	parent.add_child(light)
	var dir := direction.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	light.basis = Basis.looking_at(dir, up)
	return light


## Sichtbarer Lichtstrahl nach oben (additiv, shaders/light_beam.gdshader): unten schmal, oben weit.
static func sky_beam(parent: Node3D, color: Color, pos: Vector3, height: float, bottom_radius: float, top_radius: float,
		intensity := 0.7) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = top_radius
	cone.bottom_radius = bottom_radius
	cone.height = height
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var material := ShaderMaterial.new()
	material.shader = BEAM_SHADER
	material.set_shader_parameter("beam_color", color)
	material.set_shader_parameter("intensity", intensity)
	var beam := MeshFactory.instance(cone, material, pos + Vector3(0.0, height / 2.0, 0.0), false)
	# Der Shader erwartet das helle Ende bei UV.y = 1 (Zylinder-Unterseite) – passt für einen Strahl vom Boden
	parent.add_child(beam)
	return beam


## Große Leuchtschrift (zur Kamera gedreht), z. B. Name über dem Eingang.
static func neon_text(parent: Node3D, text: String, color: Color, pos: Vector3, pixel_size := 0.02, font_size := 64) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 14
	label.outline_modulate = Color(color.r * 0.2, color.g * 0.2, color.b * 0.2, 0.9)
	label.position = pos
	parent.add_child(label)
	return label


## Macht einen mit solid_box gebauten Körper zum begehbaren Gebäude (Erdgeschoss mit Tür, Innenraum-Navigation,
## Durchsichtig-Schalten beim Betreten) und setzt ein sichtbares Portal an die Türseite. Für Zentralen der Fraktionen:
## Diesen Körper als "hq_body" zurückgeben. door_normal muss eine der vier Achsen sein (am besten Vector3.RIGHT oder
## Vector3.BACK – die Seiten, die zur Kamera zeigen); vor der Tür müssen etwa 6 m frei bleiben (Wachposten).
## size mindestens 10 x 4 x 10 m. Weitere Aufbauten mit ctx.interiors.link(body, anderer_koerper) mit ausblenden.
## public: Wahrzeichen sind Bauwerke der Stadt (Kino, Kasino, Arena, Park, Kraftwerk, Turm, Holo-Plaza) – da darf
## jeder hinein. Wird das Bauwerk später zur Zentrale einer Fraktion, stellt faction_squads.gd das wieder um.
## roof: ROOF SPEC – das begehbare Dach einer Zentrale (Plan H2). Leer = kein Dachzugang (alle übrigen Wahrzeichen).
## Reine Konstanten aus dem Bauskript, KEIN Würfel. Alle Rechtecke {"center": Vector2, "half": Vector2} lokal zur
## Körpermitte in x/z, Höhen über der UNTERKANTE des Körpers:
##   "deck":     begehbares Rechteck (Deckbox); an seiner Kante steht ein unsichtbares Geländer
##   "y":        Fußboden des Dachs (Terrassenboden, Oberkante des Aufbaus)
##   "lift":     [Wand (Vector3-Achse), Lage entlang der Wand] im Liftrahmen
##   "lift_box": Liftrahmen, falls der Schacht nicht an einer Deckkante steht (Kiosk am Turmschaft); sonst die Deckbox
##   "blockers": Aufbauten auf dem Deck (roh, building_interiors wächst sie um Rooftop.NAV_INSET)
##   "posts":    Dachposten [[Vector3(x, Höhe über Unterkante, z), Blickrichtung], ...] (lookouts.gd); fehlt = übliche Wahl
##   "landing":  Landeplatz für Flugwagen {"center", "half", "rest" = Höhe der Landefläche über dem Deck}; fehlt = keiner
## Den Radarplatz setzt mark_radar (Metas am Körper), nicht die Spec.
static func make_enterable(ctx, body: StaticBody3D, size: Vector3, door_normal: Vector3, door_color: Color,
		public := true, roof: Dictionary = {}) -> void:
	ctx.interiors.register(body, size, door_normal, 0.0, public, false, "", [], true, roof)
	var tangent := door_normal.cross(Vector3.UP)
	var half_extent := MeshFactory.facade_half_extent(size, door_normal)
	var bottom := -size.y / 2.0
	var at := door_normal * (half_extent + 0.06)
	# dunkle Türöffnung, Leuchtrahmen links/rechts/oben
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(Config.DOOR_WIDTH, 2.6, 0.08, door_normal)),
		ctx.materials.make(Color(0.02, 0.02, 0.03), 0.4, 0.2), at + Vector3(0.0, bottom + 1.3, 0.0), false))
	var glow: Material = ctx.materials.emissive(door_color, 4.0)
	for side: float in [-1.0, 1.0]:
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.14, 2.75, 0.14, door_normal)), glow,
			at + tangent * side * (Config.DOOR_WIDTH / 2.0 + 0.07) + Vector3(0.0, bottom + 1.375, 0.0), false))
	body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(Config.DOOR_WIDTH + 0.28, 0.14, 0.14, door_normal)), glow,
		at + Vector3(0.0, bottom + 2.75, 0.0), false))
	body.add_child(MeshFactory.omni_light(door_color, 2.0, 6.0, at + door_normal * 1.2 + Vector3(0.0, bottom + 2.2, 0.0)))
