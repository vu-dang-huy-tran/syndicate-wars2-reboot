extends RefCounted
## swars_object_enterable.gd – ORIGINAL-GEBÄUDE ZUM BETRETEN UND DACHAUFBAUTEN (Rework 2026-10-28, Nutzer: „die müssen in meine neue
## welt reinpassen, passe beleuchtung, texturen, geometrie an“ und „auch so machen, dass man in die gebäude rein gehen kann mit etage“).
##
## BEGEHBAR: Ein Haus oder Turm aus dem Original-Spiel (swars_objects.gd, Kategorie building/tower) wird beim Stadtbau genau wie ein
## Haus der Stadt bei building_interiors angemeldet: Tür mit Leuchtrahmen und Plakette (rot privat, grün öffentlich), Erdgeschoss in der
## Stadt-Navigation, Etagen mit Einrichtung aus dem Baukasten (interior_kit), Aufzug ab zwei Etagen. Wer hineingeht, sieht die Etage –
## die Original-Hülle blendet aus wie die Fassade eines Stadthauses (interiors.link).
##
## DER KERN: Die Original-Formen sind keine Quader (Pyramidensockel, Flügel, Türme auf Füßen), building_interiors kennt aber nur
## achsparallele Kästen. Darum bekommt jedes Gebäude einen KERN aus den Kollisionsquadern des Katalogs (catalog.json "collision", aus
## Voxeln gewonnen): der größte Quader, der auf dem Boden steht, seitlich mit gleich hohen Nachbarn derselben Spannweite verschmolzen
## (die Voxel-Zerlegung schneidet einen Block gern in Scheiben) und nach oben verlängert, solange darüber ein Quader mit fast derselben
## Grundfläche anschließt (gestapelte Turmabschnitte). Der Kern ist ein unsichtbarer StaticBody3D "SwoCore_<id>", Kind von
## navigation.sidewalks wie jedes Haus, mit Navigations-Aussparung wie building_builder._add_nav_carving; seine Kollision baut
## building_interiors (Wände mit Türlücke, Etagenböden). Die übrigen Katalogquader (Flügel, Vordächer, Aufbauten) bleiben als
## "Collision" am Objekt, soweit sie nicht überwiegend im Kern stecken.
## Name NICHT "Building_…": destruction._scan_buildings und city_navigation._inflate_facade_carves nähmen ihn sonst als Stadthaus
## (eigene Gesundheit, eigener Einsturz). Zerstört wird ein Original-Gebäude als Struktur (destruction.gd, Meta "swo".core_id).
##
## Die TÜR sitzt mittig auf der Vorderseite (+Z des Objekts – die Seite mit mehr Fenstern und Leuchtreklame, tools/swars_objects_scan.py).
## Die Vorderwand des Kerns wird auf die echte Modellwand gelegt (Strahl gegen die Dreiecke), sonst steckte der Türrahmen im Modell
## oder schwebte davor.
##
## Bedingungen (sonst bleibt das Objekt, wie es war): Kategorie building/tower, fest ("static") mit Quaderkörper, auf dem Boden, nicht
## beweglich oder erst per Skript erscheinend, Drehung in 90°-Stufen (building_interiors kennt nur Achsnormalen), Kern so groß, wie
## building_builder ein begehbares Haus verlangt (Höhe >= Etage + 0,3, Türwand >= Tür + 1,4, Tiefe >= 2,5), mindestens MIN_SIDE breit,
## und er deckt mindestens MIN_COVER der Grundfläche (ein Turm auf vier Füßen hat unten keinen Raum). Mission: "enterable": false am
## Objekt schaltet es ab.
##
## DACHAUFBAUTEN: Jedes Stadthaus trägt Klimakästen, Lüfterhauben, Wassertank, Schüssel (building_builder._add_roof/_add_roof_clutter).
## Die Original-Dächer waren leer und lasen sich von oben als glatte Klötze. Auf die größte FLACHE Dachfläche eines Gebäudes kommen
## darum dieselben Teile mit denselben Materialien (hvac_box.gdshader, material_library) – deterministisch aus der Lage, kein Würfel
## aus dem Stadt-RNG, keine Kollision. Sie hängen als "RoofKit" (Meta "swo_extra") am Objekt, sinken und verschwinden also mit ihm;
## destruction._collect_visible_meshes lässt sie aus (sie kennen den Instanz-Parameter swo_damage nicht).

const Config = preload("res://scripts/config.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")

const CATEGORIES := ["building", "tower"]
## Kern: kürzeste Seite (wie house_builder.MIN_FRONT – ein Kiosk ist auch begehbar), Anteil an der Grundfläche des Objekts
const MIN_SIDE := 3.4
const MIN_COVER := 0.35
## Unterkante eines Bodenquaders höchstens so hoch über dem Fuß (Voxel 0,25 m)
const GROUND_TOUCH := 0.35
## Verschmelzen: Ober-/Unterkanten und Spannweiten gleich bis auf so viel; Stapel: der obere Quader deckt so viel der Kernfläche
const MERGE_TOL := 0.35
const STACK_COVER := 0.85
## Katalogquader, die zu mehr als diesem Anteil im Kern stecken, fallen weg (sonst sperrten sie Tür und Etagen)
const INSIDE_SHARE := 0.5
## Höhe des Strahls auf die Vorderwand und wie weit die echte Wand vom Kern abweichen darf
const DOOR_PROBE_Y := 1.3
const FRONT_FIT := 1.2
## Öffentliche Häuser (grüne Plakette – hinein darf jeder) nach dem Namen; alles andere ist Privatbesitz wie ein Wohnhaus
const PUBLIC_WORDS := ["shop", "store", "bar", "club", "market", "kiosk", "restaurant", "cafe", "hall", "station", "temple",
	"church", "mall", "cinema", "arcade", "pagoda", "hotel"]
## Türseiten nach Viertelumdrehungen (wie house_builder.SIDE_NORMALS): exakte Achsen, keine Winkelfunktionen
const SIDE_NORMALS: Array[Vector3] = [Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0)]
## Dach: so flach (y der Flächennormale), so hoch (Anteil der Objekthöhe), so groß muss die Fläche sein; Lagen gleicher Höhe
const ROOF_MIN_NY := 0.95
const ROOF_MIN_SHARE := 0.6
const ROOF_MIN_AREA := 14.0
const ROOF_LEVEL_TOL := 0.15
## Anteil der Dachfläche an ihrem Rechteck: darunter (L-Formen, Ringe) stünden Aufbauten in der Luft
const ROOF_FILL := 0.7
const ROOF_SALT := 9781

static var _cores := {}   # asset -> {} oder {"min", "max", "keep"} (Objektraum, Maßstab 1)
static var _roofs := {}   # asset -> {} oder {"center": Vector3, "size": Vector2}


## Kern eines Original-Gebäudes im Objektraum (Maßstab 1): {"min": Vector3, "max": Vector3, "keep": Array der Katalogquader
## [cx, cy, cz, sx, sy, sz], die als Objekt-Kollision bleiben}. Leer, wenn das Objekt nicht begehbar wird.
static func core(asset: String) -> Dictionary:
	if _cores.has(asset):
		return _cores[asset]
	var result := _find_core(asset)
	_cores[asset] = result
	return result


## Viertelumdrehungen einer Drehung (Bogenmaß) – -1, wenn sie nicht auf 90° liegt.
static func quarter_turns(yaw: float) -> int:
	var q := yaw / (PI / 2.0)
	if absf(q - roundf(q)) > 0.01:
		return -1
	return posmod(roundi(q), 4)


## Punkt um Viertelumdrehungen um +Y drehen (exakt; Basis(UP, 90°) dreht +Z nach +X und +X nach -Z).
static func turn(v: Vector3, q: int) -> Vector3:
	match q:
		1:
			return Vector3(v.z, v.y, -v.x)
		2:
			return Vector3(-v.x, v.y, -v.z)
		3:
			return Vector3(-v.z, v.y, v.x)
	return v


## Wird dieses Objekt begehbar? obj = Missionseintrag, physics/route aus SwarsObjectPhysics.resolve, yaw im Bogenmaß.
static func wanted(asset: String, obj: Dictionary, spec: Dictionary, yaw: float, moving: bool) -> bool:
	if not bool(obj.get("enterable", true)) or moving or String(obj.get("spawn", "start")) == "script":
		return false
	# route egal: unzerstörbare Objekte (Story-Karten setzen viele so) laufen mit route "none" und bleiben trotzdem begehbar
	if String(spec.get("physics", "")) != "static" or String(spec.get("body", "")) != "boxes" or bool(spec.get("elevated", false)):
		return false
	if quarter_turns(yaw) < 0:
		return false
	return not core(asset).is_empty()


## Objekt-Kollision ohne die Quader im Kern: StaticBody3D "Collision" wie SwarsObjects._add_box_body (Layer, Meta).
static func add_outer_collision(root: Node3D, asset: String) -> void:
	var c := core(asset)
	var keep: Array = c.get("keep", [])
	if keep.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.set_meta("swars_object", asset)
	for b: Array in keep:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(float(b[3]), 0.05), maxf(float(b[4]), 0.05), maxf(float(b[5]), 0.05))
		cs.shape = box
		cs.position = Vector3(float(b[0]), float(b[1]), float(b[2]))
		body.add_child(cs)
	root.add_child(body)


## Den Kern bauen und als Haus anmelden. node = Objektwurzel (schon unter sidewalks, Lage/Drehung/Maßstab gesetzt). Liefert den
## Kernkörper oder null. interiors = building_interiors.gd der Stadt.
static func make(interiors, sidewalks: Node3D, node: Node3D, asset: String, mission_id: String, pos: Vector3, yaw: float,
		scale: float) -> StaticBody3D:
	var c := core(asset)
	var q := quarter_turns(yaw)
	if c.is_empty() or q < 0 or interiors == null:
		return null
	var lo: Vector3 = (c["min"] as Vector3) * scale
	var hi: Vector3 = (c["max"] as Vector3) * scale
	var size_obj := hi - lo
	var size := Vector3(size_obj.z, size_obj.y, size_obj.x) if q % 2 == 1 else size_obj
	var body := StaticBody3D.new()
	body.name = "SwoCore_%s" % mission_id
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.position = pos + turn((lo + hi) / 2.0, q)
	body.set_meta("swo_building", mission_id)
	var cs := CollisionShape3D.new()
	cs.name = "Collision"   # building_interiors._build_collision tauscht genau diesen Knoten gegen Wände und Etagen
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	# Navigations-Aussparung wie ein Stadthaus (building_builder._add_nav_carving): Das Erdgeschoss kommt als eigene Streifen von
	# building_interiors, der Gehweg wird drinnen und auf dem Dach nicht gebacken
	var obstacle := NavigationObstacle3D.new()
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	obstacle.avoidance_enabled = false
	obstacle.height = size.y + 1.0
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	obstacle.vertices = PackedVector3Array([
		Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)])
	obstacle.position = Vector3(0.0, -size.y / 2.0, 0.0)
	body.add_child(obstacle)
	sidewalks.add_child(body)   # VOR register: Districts.at_position liest global_position
	var label := String(SwarsObjects.entry(asset).get("name_en", "")).to_lower()
	var public := false
	for word: String in PUBLIC_WORDS:
		if label.contains(word):
			public = true
			break
	interiors.register(body, size, SIDE_NORMALS[q], 0.0, public, false, "", [], true, {}, 0)
	interiors.link(body, node)
	return body


## Größte flache Dachfläche im Objektraum (Maßstab 1): {"center": Vector3 (Mitte, y = Dachhöhe), "size": Vector2 (x, z)}; leer,
## wenn das Dach nicht flach genug, zu klein oder zu verwinkelt ist.
static func roof(asset: String) -> Dictionary:
	if _roofs.has(asset):
		return _roofs[asset]
	var result := {}
	var e := SwarsObjects.entry(asset)
	if not e.is_empty() and CATEGORIES.has(String(e.get("category", ""))):
		result = _find_roof(asset, SwarsObjects.size_of(asset).y)
	_roofs[asset] = result
	return result


## Dachaufbauten der Stadthäuser auf das flache Dach setzen (building_builder._add_roof_clutter und Klimakästen wie _add_roof).
## buildings = BuildingBuilder der Stadt (Materialien und Teile aus den geteilten Caches), materials = MaterialLibrary.
static func add_roof_kit(node: Node3D, asset: String, scale: float, buildings, materials, hvac: Material) -> void:
	var r := roof(asset)
	if r.is_empty() or buildings == null:
		return
	var at: Vector3 = r["center"]
	var span: Vector2 = (r["size"] as Vector2) * scale
	if minf(span.x, span.y) < 4.0:
		return
	var kit := Node3D.new()
	kit.name = "RoofKit"
	kit.set_meta("swo_extra", true)
	kit.position = at                      # Objektraum: die Wurzel trägt Lage, Drehung und Maßstab
	kit.scale = Vector3.ONE / maxf(scale, 0.05)   # Teile in echten Metern, nicht mitskaliert
	node.add_child(kit)
	var height := SwarsObjects.size_of(asset).y * scale
	# Wassertank, Lüfterhauben, Schüssel, Banner – deterministisch aus der Weltlage des Kits
	if buildings.has_method("_add_roof_clutter"):
		buildings._add_roof_clutter(kit, Vector3(span.x, height, span.y), -Rooftop.DECK_HEIGHT)
	# Klimakästen (hvac_box.gdshader: Lamellen, drehender Lüfter, Statuspunkt) – eigener Hash statt Stadt-RNG
	if hvac != null:
		var seed_at := kit.global_position
		for i in 1 + int(_grain(seed_at, 3.0) * 2.99):
			var unit := Vector3(lerpf(0.8, 2.0, _grain(seed_at, 10.0 + i)), lerpf(0.4, 1.2, _grain(seed_at, 20.0 + i)),
				lerpf(0.8, 2.0, _grain(seed_at, 30.0 + i)))
			var spot := Vector3((_grain(seed_at, 40.0 + i) * 2.0 - 1.0) * span.x / 3.0, unit.y / 2.0,
				(_grain(seed_at, 50.0 + i) * 2.0 - 1.0) * span.y / 3.0)
			kit.add_child(MeshFactory.instance(MeshFactory.box(unit), hvac, spot))


# ---------------------------------------------------------------------------------------------------------------
# Intern
# ---------------------------------------------------------------------------------------------------------------

static func _grain(at: Vector3, salt: float) -> float:
	var h := hash(Vector3i(roundi(at.x * 10.0), roundi(at.z * 10.0), ROOF_SALT + roundi(salt * 7.0)))
	return float(posmod(h, 10007)) / 10007.0


static func _find_core(asset: String) -> Dictionary:
	var e := SwarsObjects.entry(asset)
	if e.is_empty() or not CATEGORIES.has(String(e.get("category", ""))):
		return {}
	var raw: Variant = e.get("collision", [])
	if not (raw is Array):
		return {}
	var boxes: Array[AABB] = []
	var arrays: Array = []
	for b: Variant in raw:
		if b is Array and (b as Array).size() >= 6:
			var a: Array = b
			var sz := Vector3(float(a[3]), float(a[4]), float(a[5]))
			boxes.append(AABB(Vector3(float(a[0]), float(a[1]), float(a[2])) - sz / 2.0, sz))
			arrays.append(a)
	var best := -1
	var best_area := 0.0
	for i in boxes.size():
		var box := boxes[i]
		if box.position.y > GROUND_TOUCH:
			continue
		var area := box.size.x * box.size.z
		if area > best_area:
			best_area = area
			best = i
	if best < 0:
		return {}
	var kern := boxes[best]
	var used := {best: true}
	# seitlich verschmelzen: gleich hoch, gleiche Spannweite quer dazu, Kante an Kante
	var grown := true
	while grown:
		grown = false
		for i in boxes.size():
			if used.has(i):
				continue
			var b := boxes[i]
			if absf(b.position.y - kern.position.y) > MERGE_TOL or absf(b.end.y - kern.end.y) > MERGE_TOL:
				continue
			var same_z := absf(b.position.z - kern.position.z) <= MERGE_TOL and absf(b.end.z - kern.end.z) <= MERGE_TOL
			var same_x := absf(b.position.x - kern.position.x) <= MERGE_TOL and absf(b.end.x - kern.end.x) <= MERGE_TOL
			var touch_x := absf(b.position.x - kern.end.x) <= MERGE_TOL or absf(b.end.x - kern.position.x) <= MERGE_TOL
			var touch_z := absf(b.position.z - kern.end.z) <= MERGE_TOL or absf(b.end.z - kern.position.z) <= MERGE_TOL
			if (same_z and touch_x) or (same_x and touch_z):
				kern = kern.merge(b)
				used[i] = true
				grown = true
	# nach oben verlängern: Quader direkt auf dem Kern mit fast derselben Grundfläche
	grown = true
	while grown:
		grown = false
		for i in boxes.size():
			if used.has(i):
				continue
			var b := boxes[i]
			if absf(b.position.y - kern.end.y) > MERGE_TOL:
				continue
			if _overlap_xz(kern, b) < STACK_COVER * kern.size.x * kern.size.z:
				continue
			kern.size.y = b.end.y - kern.position.y
			used[i] = true
			grown = true
	kern.position.y = 0.0 if kern.position.y < GROUND_TOUCH else kern.position.y
	kern.size.y = maxf(kern.size.y, 0.0)
	var foot := SwarsObjects.size_of(asset)
	if kern.size.y < Config.FLOOR_HEIGHT + 0.3 or minf(kern.size.x, kern.size.z) < MIN_SIDE:
		return {}
	if kern.size.x < Config.DOOR_WIDTH + 1.4 or kern.size.z < 2.5:
		return {}
	if kern.size.x * kern.size.z < MIN_COVER * foot.x * foot.z:
		return {}
	# Vorderwand auf die echte Modellwand legen (Türrahmen sitzt sonst im Modell oder schwebt davor)
	var front := _front_wall(asset, (kern.position.x + kern.end.x) / 2.0, kern.end.z)
	if not is_nan(front):
		var new_end := front - 0.01
		if new_end - kern.position.z >= 2.5:
			kern.size.z = new_end - kern.position.z
	var keep: Array = []
	for i in boxes.size():
		var b := boxes[i]
		var vol := maxf(b.size.x * b.size.y * b.size.z, 1e-6)
		var inside := kern.intersection(b)
		var share := inside.size.x * inside.size.y * inside.size.z / vol if inside.has_volume() else 0.0
		if share <= INSIDE_SHARE:
			keep.append(arrays[i])
	return {"min": kern.position, "max": kern.end, "keep": keep}


static func _overlap_xz(a: AABB, b: AABB) -> float:
	var w := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var d := minf(a.end.z, b.end.z) - maxf(a.position.z, b.position.z)
	return maxf(w, 0.0) * maxf(d, 0.0)


## z der vordersten Modellwand bei (x, DOOR_PROBE_Y) nahe der Kernvorderseite, NAN ohne Treffer.
static func _front_wall(asset: String, x: float, kern_front: float) -> float:
	var f := SwarsObjects.faces(asset)
	var from := Vector3(x, DOOR_PROBE_Y, kern_front + FRONT_FIT + 0.5)
	var best := NAN
	for t in f.size() / 3:
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.FORWARD, f[3 * t], f[3 * t + 1], f[3 * t + 2])
		if hit == null:
			continue
		var z := (hit as Vector3).z
		if z < kern_front - FRONT_FIT:
			continue
		if is_nan(best) or z > best:
			best = z
	return best


static func _find_roof(asset: String, height: float) -> Dictionary:
	var f := SwarsObjects.faces(asset)
	var ny := SwarsObjects.face_ny(asset)
	var top := -INF
	for t in ny.size():
		if ny[t] >= ROOF_MIN_NY:
			top = maxf(top, f[3 * t].y)
	if top == -INF or top < height * ROOF_MIN_SHARE:
		return {}
	var area := 0.0
	var box := Rect2()
	var first := true
	for t in ny.size():
		if ny[t] < ROOF_MIN_NY:
			continue
		var a := f[3 * t]
		var b := f[3 * t + 1]
		var c := f[3 * t + 2]
		if absf((a.y + b.y + c.y) / 3.0 - top) > ROOF_LEVEL_TOL:
			continue
		area += absf((b - a).cross(c - a).y) * 0.5
		for p: Vector3 in [a, b, c]:
			if first:
				box = Rect2(p.x, p.z, 0.0, 0.0)
				first = false
			else:
				box = box.expand(Vector2(p.x, p.z))
	if area < ROOF_MIN_AREA or box.get_area() <= 0.0 or area < ROOF_FILL * box.get_area():
		return {}
	var mid := box.get_center()
	return {"center": Vector3(mid.x, top, mid.y), "size": box.size}

