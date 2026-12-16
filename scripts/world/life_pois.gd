extends RefCounted
## life_pois.gd – INTERESSENPUNKTE DES STADTLEBENS (Plan „Lebendige Stadt“ 2026-10-20, AP2; Nutzer: „achte drauf dass bürger
## nicht statisch die ganze zeit rumstehen, sehe laufen rum, gehen essen, gehen in bars, laufen durch, tunnel, benutzen autos,
## versammeln sich in gruppen irgendwo“). Hier steht nur, WO es etwas zu tun gibt; was die Leute dort tun, entscheidet
## city_life.gd (Besorgungen, Verstecken in Türen, Herauskommen), die Gruppen life_groups.gd, die Kiosktreppen life_kiosks.gd.
##
## ARTEN (kind) und Quellen:
##   door_public  Haustür eines Ladens, einer Bar, eines Clubs, einer Klinik (öffentlich oder Bautyp aus PUBLIC_TAGS), ohne
##                Fraktion, nicht versiegelt (Entry.no_street_door). tag = "bar" | "club" | "shop" | "clinic". Eingerastet beim
##                Laden (crowd_spawner.door_spot_cached, ~1,4 ms je Tür – über mehrere Bilder verteilt, snap_step).
##   door_home    Haustür eines Wohnhochhauses (privat, ab HOME_HEIGHT). Eingerastet erst bei Bedarf: höchstens eine je Takt,
##                die nächste zur Kamera (snap_home_near).
##   window       Schaufenster: neben einer öffentlichen Tür ± WINDOW_SHIFT an der Fassade entlang, Blick zur Fassade.
##   bar_front    vor Bar und Club neben der Tür (Gruppen, die vor der Kneipe stehen).
##   snack        vor einem Getränkeautomaten (Gruppe "vending_machines").
##   kiosk        Kellerkiosk an der Straße (passages.entrance_info: Stehpunkt "stand"), tag = Kiosk-id.
##   landmark     auf dem Gehweg vor einem Wahrzeichen (je Seite einer), Blick zum Wahrzeichen.
##   corner       Straßenecke an jeder offenen Kreuzung (je vier), Blick zur Kreuzung.
## FREIE KARTE (seit 2026-10-28, Nutzer: „Ja, einbauen“ – Türpunkte für die Story-Karten): Türen, Schaufenster, Barfronten,
##                Automaten und Kellerkiosks wie in der Rasterstadt – ihre Quellen (Gebäudeeinträge, Gruppe, passages) kennen kein
##                Raster. Ohne Türen holte der Nachschub des Stadtlebens dort niemanden ins Bild (ec01 gemessen: nur „feed:no_door“,
##                5–13 Leute im Bild trotz 288 Passanten). NICHT auf der freien Karte: Ecken (StreetLayout-Kreuzungen) und Wahrzeichen
##                (Districts) – beide rechnen mit dem 66-m-Raster der alten Stadt.
##
## PUNKT (Dictionary, geteilt – city_life zählt "users" selbst hoch und runter):
##   {"kind", "pos" (Welt; INF = noch nicht eingerastet), "facing" (Blickrichtung dort), "entry" (Gebäudeeintrag oder null),
##    "tag", "cap" (so viele gleichzeitig), "users", "dead" (Haus eingestürzt / Tür taugt nicht)}
## Raster je Block (66 m, wie der Stichprobenvorrat von city_navigation.random_point_near) und Art: query fragt nur die Blöcke im
## Umkreis und darin nur Punkte der gefragten Art.
##
## Statisch (Register für EIN Spiel): build() beim Start des Stadtlebens, release() an dessen Ende (city_life._exit_tree) –
## sonst hielten statische Listen die Gebäudeeinträge einer Stadt fest, die es nicht mehr gibt.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")

## Bautyp -> Art des Ladens. Cyber Labs fehlen bewusst: Dort führen Labor und OP-Team (cyber_labs, floor_life).
const PUBLIC_TAGS := {"nudelbar": "bar", "stripclub": "club", "arkade": "shop", "pfandhaus": "shop", "armoury": "shop", "kaufhaus": "shop",
	"klinik": "clinic", "ripperdoc": "clinic"}
const HOME_HEIGHT := 12.0          # = crowd_spawner.REPOP_HIGHRISE_HEIGHT: darunter wohnt niemand
const WINDOW_SHIFT := 2.5          # Schaufenster so weit neben der Tür (Körpermitte, entlang der Fassade)
const WINDOW_EDGE := 0.8           # ... und mindestens so weit vor der Hausecke
const BAR_FRONT_SHIFT := 2.2       # Gruppe vor der Bar: so weit neben der Tür
const INSIDE_DEPTH := 0.5          # Innenpunkt der Tür: so weit hinter der Fassade (Plan: Skriptbahn hinein/hinaus)
const SNACK_OUT := 0.975           # = break_venues.SNACK_OUT: Stehplatz vor dem Automaten
## Ecke: so weit (x und z) von der Kreuzungsmitte – mitten auf dem Gehwegeck (halbe Fahrbahn + halber Gehweg: 7,25, vorher 4,75)
const CORNER_IN := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + Config.SIDEWALK_SETBACK * 0.5
const LANDMARK_IN := 1.75          # Wahrzeichen: so weit vom Bordstein auf dem Gehwegstreifen
## Arten (Reihenfolge = dritte Stelle des Rasterschlüssels in _cells)
const KINDS := ["door_public", "door_home", "window", "bar_front", "snack", "kiosk", "landmark", "corner"]
const CAPS := {"door_public": 6, "door_home": 4, "window": 1, "bar_front": 5, "snack": 2, "kiosk": 3, "landmark": 5,
	"corner": 3}

static var _cells := {}            # Vector3i (Block x, Block z, Art = KINDS.find) -> Array[Dictionary]
static var _count := 0
static var _pending: Array = []    # öffentliche Türen (Punkte), noch nicht eingerastet – nächste zur Kamera zuerst
static var _homes: Array = []      # Wohnhaustüren (Punkte), noch nicht eingerastet
static var _by_body := {}          # Gebäudekörper-instance_id -> Array[Dictionary] (Tür, Fenster, Barfront)
static var _crowd_id := 0          # crowd_spawner (door_spot_cached) – nur die Kennung, kein Knoten im statischen Feld
static var _built := false


## Register neu aufbauen (city_life, sobald die Navigation steht). Rastet noch NICHTS ein: das macht snap_step über mehrere
## Bilder. center = Kamera-Pivot (die nahen Türen zuerst). passages: Register der Kellereingänge oder null.
static func build(interiors, _navigation, crowd_spawner, center := Vector3.ZERO, passages = null) -> void:
	release()
	_built = true
	_crowd_id = (crowd_spawner as Object).get_instance_id() if crowd_spawner != null and is_instance_valid(crowd_spawner) else 0
	var freeform := FreeformRuntime.is_freeform() or Districts.freeform
	if interiors != null and is_instance_valid(interiors) and ("entries" in interiors):
		for entry: Variant in interiors.get("entries"):
			_add_entry(entry)
	_pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _flat(_door_guess(a), center) < _flat(_door_guess(b), center))
	if not freeform:   # Raster der alten Stadt (siehe Kopf)
		_add_landmarks()
		_add_corners()
	if interiors != null and is_instance_valid(interiors) and (interiors as Node).is_inside_tree():
		_add_snacks((interiors as Node).get_tree())
	if passages != null and is_instance_valid(passages):
		_add_kiosks(passages)


## Alles vergessen (Ende des Stadtlebens, Szenenwechsel).
static func release() -> void:
	_cells.clear()
	_pending.clear()
	_homes.clear()
	_by_body.clear()
	_count = 0
	_crowd_id = 0
	_built = false


static func is_built() -> bool:
	return _built


## Wie viele öffentliche Türen noch auf ihr Einrasten warten.
static func pending() -> int:
	return _pending.size()


## Punkte im Register (alle Arten, auch noch nicht eingerastete).
static func count() -> int:
	return _count


## Öffentliche Türen einrasten, bis budget_usec verbraucht ist (mindestens eine). Rückgabe: wie viele noch warten.
static func snap_step(budget_usec: int) -> int:
	var crowd = _crowd()
	if crowd == null:
		_pending.clear()
		return 0
	var t0 := Time.get_ticks_usec()
	while not _pending.is_empty():
		var poi: Dictionary = _pending.pop_front()
		_snap(poi, crowd)
		if Time.get_ticks_usec() - t0 >= budget_usec:
			break
	return _pending.size()


## Höchstens EINE Wohnhaustür einrasten: die nächste zu center, die höchstens max_dist entfernt ist (Takt des Stadtlebens).
## true = eine gerastet.
static func snap_home_near(center: Vector3, max_dist: float) -> bool:
	var crowd = _crowd()
	if crowd == null or _homes.is_empty():
		return false
	var best := -1
	var best_d := max_dist
	for i in _homes.size():
		var d := _flat(_door_guess(_homes[i]), center)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return false
	var poi: Dictionary = _homes[best]
	_homes.remove_at(best)
	_snap(poi, crowd)
	return true


## Eingerastete, lebende Punkte einer Art im Umkreis, nächste zuerst (höchstens max_n).
static func query(kind: String, center: Vector3, radius: float, max_n := 8) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _cells.is_empty():
		return out
	var found: Array = []
	var reach := ceili(radius / Config.BLOCK_SPACING)
	var cx := roundi(center.x / Config.BLOCK_SPACING)
	var cz := roundi(center.z / Config.BLOCK_SPACING)
	var code := KINDS.find(kind)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			# Raster je Block UND Art: eine Abfrage sieht nur Punkte ihrer Art (vorher alle ~20 je Block – zwei Türabfragen des
			# Feeds kosteten zusammen ~0,65 ms, gemessen in der Integration)
			var list: Variant = _cells.get(Vector3i(cx + dx, cz + dz, code))
			if list == null:
				continue
			for poi: Dictionary in list:
				if bool(poi["dead"]):
					continue
				var at: Vector3 = poi["pos"]
				if not at.is_finite():
					continue
				var d := _flat(at, center)
				if d <= radius:
					found.append([d, poi])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(max_n, found.size()):
		out.append(found[i][1])
	return out


## Tür-Punkt eines Gebäudes ({} = keiner bzw. noch nicht eingerastet oder untauglich).
static func door_poi(entry) -> Dictionary:
	if entry == null or not is_instance_valid(entry):
		return {}
	var body = entry.get("body")
	if body == null or not is_instance_valid(body):
		return {}
	for poi: Dictionary in _by_body.get((body as Object).get_instance_id(), []):
		if String(poi["kind"]).begins_with("door_") and not bool(poi["dead"]) and (poi["pos"] as Vector3).is_finite():
			return poi
	return {}


## Innenpunkt der Haustür: INSIDE_DEPTH hinter der Fassade, auf der BODENHÖHE vor der Tür (ground_y – der eingerastete Netzpunkt
## liegt bis zu 0,5 m über dem Gehweg, eine Skriptbahn hat keine Schwerkraft). Ziel der Skriptbahn beim Hineingehen, Start beim
## Herauskommen. INF = Haus weg.
static func door_inside_point(entry) -> Vector3:
	if entry == null or not is_instance_valid(entry):
		return Vector3.INF
	var body = entry.get("body")
	if body == null or not is_instance_valid(body) or not (body as Node).is_inside_tree():
		return Vector3.INF
	var normal: Vector3 = entry.get("door_normal")
	var size: Vector3 = entry.get("size")
	var tangent := normal.cross(Vector3.UP)
	var at: Vector3 = (body as Node3D).global_position + tangent * float(entry.get("door_offset")) \
		+ normal * (MeshFactory.facade_half_extent(size, normal) - INSIDE_DEPTH)
	var door := door_poi(entry)
	var outside: Vector3 = door["pos"] if not door.is_empty() else at
	at.y = ground_y(outside.x, outside.z)
	return at


## Bodenhöhe für gesetzte Figuren (Skriptbahnen haben keine Schwerkraft): Gehweg ohne Gelände, sonst der Boden dort.
static func ground_y(x: float, z: float) -> float:
	if not Terrain.active:
		return Config.SIDEWALK_HEIGHT
	return Terrain.ground_at(x, z) + 0.02


## Ein Haus ist weg (Einsturz): seine Punkte fallen heraus.
static func forget_body(body: Object) -> void:
	if body == null:
		return
	var id := body.get_instance_id()
	for poi: Dictionary in _by_body.get(id, []):
		poi["dead"] = true
	_by_body.erase(id)


# ==============================================================================
#  AUFBAU
# ==============================================================================

static func _add_entry(entry: Variant) -> void:
	if entry == null or not is_instance_valid(entry):
		return
	var body = entry.get("body")
	if body == null or not is_instance_valid(body) or not (body is Node3D):
		return
	if String(entry.get("faction")) != "" or bool(entry.get("no_street_door")):
		return
	var type_key := String(entry.get("type_key"))
	if type_key == "cyberlab":
		return
	var normal: Vector3 = entry.get("door_normal")
	if normal == Vector3.ZERO:
		return
	var size: Vector3 = entry.get("size")
	var public := bool(entry.get("public")) or PUBLIC_TAGS.has(type_key)
	if public:
		var poi := _make("door_public", Vector3.INF, -normal, entry, String(PUBLIC_TAGS.get(type_key, "shop")))
		_pending.append(poi)
		_index_body(poi)
	elif size.y >= HOME_HEIGHT:
		var poi := _make("door_home", Vector3.INF, -normal, entry, "home")
		_homes.append(poi)
		_index_body(poi)


## Tür einrasten (crowd_spawner: gemerkt je Gebäude, geteilt mit dem Nachschub) und ihre Begleiter (Fenster, Barfront) setzen.
static func _snap(poi: Dictionary, crowd) -> void:
	var entry = poi["entry"]
	if entry == null or not is_instance_valid(entry) or bool(poi["dead"]):
		return
	var body = entry.get("body")
	if body == null or not is_instance_valid(body):
		poi["dead"] = true
		return
	var spot: Vector3 = crowd.door_spot_cached(entry, true) if crowd.has_method("door_spot_cached") else Vector3.INF
	if not spot.is_finite():
		poi["dead"] = true
		return
	poi["pos"] = spot
	_insert(poi)
	if String(poi["kind"]) != "door_public":
		return
	var normal: Vector3 = entry.get("door_normal")
	var size: Vector3 = entry.get("size")
	var tangent := normal.cross(Vector3.UP)
	var half := MeshFactory.side_half_length(size, normal)
	var offset := float(entry.get("door_offset"))
	for side: float in [-1.0, 1.0]:
		var along := offset + side * WINDOW_SHIFT
		if absf(along) > half - WINDOW_EDGE:
			continue
		var win := _make("window", spot + tangent * side * WINDOW_SHIFT, -normal, entry, String(poi["tag"]))
		_insert(win)
		_index_body(win)
	var tag := String(poi["tag"])
	if tag == "bar" or tag == "club":
		var side := 1.0 if absf(offset + BAR_FRONT_SHIFT) <= half - WINDOW_EDGE else -1.0
		var front := _make("bar_front", spot + tangent * side * BAR_FRONT_SHIFT + normal * 0.6, -normal, entry, tag)
		_insert(front)
		_index_body(front)


static func _add_landmarks() -> void:
	for landmark: Dictionary in Districts.landmarks():
		var center := Districts.landmark_center(landmark)
		var slab := Districts.landmark_slab(landmark)
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var at := center + side * (slab / 2.0 - LANDMARK_IN)
			at.y = ground_y(at.x, at.z)
			var poi := _make("landmark", at, -side, null, String(landmark.get("key", "")))
			_insert(poi)


static func _add_corners() -> void:
	var n := StreetLayout.line_count()
	for i in n:
		for j in n:
			var cell := Vector2i(i, j)
			if StreetLayout.junction_closed(cell):
				continue
			var junction := StreetLayout.junction(cell)
			if Districts.in_superblock(junction):
				continue
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var at := junction + Vector3(sx * CORNER_IN, 0.0, sz * CORNER_IN)
					at.y = ground_y(at.x, at.z)
					var poi := _make("corner", at, Vector3(-sx, 0.0, -sz).normalized(), null, "%d,%d" % [i, j])
					_insert(poi)


static func _add_snacks(tree: SceneTree) -> void:
	if tree == null:
		return
	for machine: Node in tree.get_nodes_in_group("vending_machines"):
		if not (machine is Node3D) or not machine.is_inside_tree():
			continue
		var node := machine as Node3D
		var front := (node.global_transform.basis.z * Vector3(1.0, 0.0, 1.0))
		if front.length_squared() < 0.0001:
			continue
		front = front.normalized()
		var at := node.global_position + front * SNACK_OUT
		at.y = ground_y(at.x, at.z)
		_insert(_make("snack", at, -front, null, ""))


static func _add_kiosks(passages) -> void:
	if not passages.has_method("entrance_ids") or not passages.has_method("entrance_info"):
		return
	for id: String in passages.entrance_ids():
		var info: Dictionary = passages.entrance_info(id)
		if info.is_empty() or not bool(info.get("alive", true)) or not bool(info.get("usable", true)):
			continue
		var stand: Variant = info.get("stand")
		var door: Variant = info.get("door")
		var at: Vector3 = stand if stand is Vector3 and (stand as Vector3).is_finite() else \
			(door if door is Vector3 else Vector3.INF)
		if not at.is_finite():
			continue
		var forward: Variant = info.get("forward")
		var facing: Vector3 = -(forward as Vector3) if forward is Vector3 else Vector3.ZERO
		_insert(_make("kiosk", at, facing, null, id))


static func _make(kind: String, pos: Vector3, facing: Vector3, entry, tag: String) -> Dictionary:
	_count += 1
	return {"kind": kind, "pos": pos, "facing": facing, "entry": entry, "tag": tag, "cap": int(CAPS.get(kind, 2)),
		"users": 0, "dead": false}


static func _insert(poi: Dictionary) -> void:
	var at: Vector3 = poi["pos"]
	var key := Vector3i(roundi(at.x / Config.BLOCK_SPACING), roundi(at.z / Config.BLOCK_SPACING), KINDS.find(String(poi["kind"])))
	if not _cells.has(key):
		_cells[key] = []
	(_cells[key] as Array).append(poi)


static func _index_body(poi: Dictionary) -> void:
	var entry = poi["entry"]
	var body = entry.get("body") if entry != null else null
	if body == null or not is_instance_valid(body):
		return
	var id := (body as Object).get_instance_id()
	if not _by_body.has(id):
		_by_body[id] = []
	(_by_body[id] as Array).append(poi)


## Ungefähre Lage einer noch nicht eingerasteten Tür (Gebäudemitte + Türversatz) – nur zum Sortieren.
static func _door_guess(poi: Dictionary) -> Vector3:
	var at: Vector3 = poi["pos"]
	if at.is_finite():
		return at
	var entry = poi["entry"]
	var body = entry.get("body") if entry != null and is_instance_valid(entry) else null
	if body == null or not is_instance_valid(body):
		return Vector3(1.0e6, 0.0, 1.0e6)
	var normal: Vector3 = entry.get("door_normal")
	var size: Vector3 = entry.get("size")
	return (body as Node3D).global_position + normal * MeshFactory.facade_half_extent(size, normal)


static func _crowd():
	if _crowd_id == 0:
		return null
	var crowd: Object = instance_from_id(_crowd_id)
	if crowd == null or not is_instance_valid(crowd):
		return null
	return crowd


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
