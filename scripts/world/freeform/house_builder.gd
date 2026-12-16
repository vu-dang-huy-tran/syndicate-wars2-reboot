extends RefCounted
## house_builder.gd – EIN HAUS EINER FREIEN KARTE (freeform_builder.gd): begehbar, mit eigenem Würfel, in 90°-Stufen.
##
## Das Haus steht im Modell (city_model.gd, houses[id]) als {p, yaw, size [w entlang der Türwand, h, d], type,
## door {side, off}, faction, district, seed, anchor, basement, sealed}. Gebaut wird es vom UNVERÄNDERTEN building_builder.gd – dieselbe
## Fassade, dieselbe Werbung, dieselben begehbaren Etagen wie in der Rasterstadt. Drei Regeln machen das möglich:
##
## 1. EIGENER WÜRFEL (wie block_builder._house_own): Für die Dauer des Baus hängt ein aus seed und SALT_HOUSE gesäter
##    Würfel in _ctx.rng. building_builder und advertising_builder lesen _ctx.rng bei jedem Aufruf neu – das Haus sieht
##    also immer gleich aus, egal wie viele Häuser davor gebaut wurden, und ein neues Haus verschiebt kein anderes.
## 2. 90°-STUFEN: building_builder kennt nur achsparallele Kästen (Türnormale exakt ±X/±Z, siehe
##    MeshFactory.facade_half_extent). Die Drehung wird deshalb nicht als Transform gebaut, sondern als Tausch von
##    Breite und Tiefe plus gedrehter Türseite. Freie Winkel kommen in Phase 2 (lokaler Rahmen).
## 3. VERTRAG DER ZERSTÖRUNG: direktes Kind von navigation.sidewalks, Name "Building_H<id>" – destruction._scan_buildings
##    findet es so wie jedes andere Haus, interiors.register (in building_builder) macht es begehbar.
##
## Abriss nur über remove(): interiors.remove_building, remove_child, queue_free – NIE free() (der Editor baut live
## neben laufender Physik, siehe big-city-performance).
##
## REIHENHÄUSER LESBAR TRENNEN (Nutzer: "die Reihe verschmilzt zu einem Block"): Eine Wand, vor der ein Nachbar näher
## als PARTY_WALL steht, ist eine BRANDWAND. Dort bekommt das Haus einen Brandwandpfeiler an jeder Ecke zu einer Front
## (fensterloser Betonstreifen vom Boden bis über die Dachkante) und – wenn das Dach nicht begehbar ist – eine
## Brandwandkappe als Grat auf der Dachkante: So sieht man die Grenze an der Straße UND von oben zwischen gleich hohen
## Dächern. Kein Würfelzug, nur Geometrie aus Grundriss und Nachbarn (wie die Fronten: hängt am MODELL).

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const GroundIndex = preload("res://scripts/world/freeform/ground_index.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const Rooftop = preload("res://scripts/world/rooftop.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")

## Türseiten im lokalen Rahmen (door.side): 0 = +Z, 1 = +X, 2 = −Z, 3 = −X. Eine Drehung um +90° macht aus Seite s
## die Seite s + 1 (Basis(UP, 90°) dreht +Z nach +X und +X nach −Z) – das Drehen ist damit reines Weiterzählen.
## Exakte Achsvektoren, keine Winkelfunktionen: facade_half_extent prüft |normal.x| > 0, ein Rest von 1e-16 aus
## cos(90°) machte aus einer Z-Wand eine X-Wand.
const SIDE_NORMALS: Array[Vector3] = [Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0)]

## Kleinstes Haus, das building_builder noch begehbar registriert: Türwand >= DOOR_WIDTH + 1,4, Tiefe >= 2,5,
## Höhe >= eine Etage + 0,6 (block_builder SMALL_*). Kleinere Maße aus dem Modell werden hier angehoben.
const MIN_FRONT := 3.4
const MIN_DEPTH := 2.6
const MIN_HEIGHT := Config.FLOOR_HEIGHT + 0.6
const MAX_SIDE := 200.0
const MAX_HEIGHT := 150.0          # wie block_builder.FORCED_HEIGHT_MAX (Kamera, Dachlandung)

## EINRASTEN AN STRASSEN (snap): so weit sucht der Geist nach einer Straße, in diesen Schritten rückt er zurück
const SNAP_RANGE := 25.0
const PUSH_STEP := 0.25
const PUSH_MAX := 24.0
const SAMPLE_STEP := 1.5           # Prüfpunkte entlang der Hauskanten
const EDGE_INSET := 0.05           # Kante darf die Gehweg-Hinterkante genau berühren
const TERRACE_GRADE := 0.15        # ab 15 % Gefälle unter dem Grundriss: Hinweis "Terrasse"
const MAP_LIMIT := 495.0
## Abstand, ab dem eine Hauswand als Front gilt: Liegt ein Nachbar näher, ist sie Brandwand (Reihenhaus)
const PARTY_WALL := 0.6
## Brandwandpfeiler: Breite entlang der Front, Vorsprung vor die Front (0,03 stecken in der Wand), Überstand über die
## Wandkrone (bleibt unter der Oberkante der Kappe, sonst flimmern zwei gleich hohe Deckflächen)
const PILASTER_WIDTH := 0.4
const PILASTER_DEPTH := 0.25
const PILASTER_EMBED := 0.03
const PILASTER_RISE := 0.55
## Brandwandkappe: Grat auf der Dachplatte entlang der Brandwand (Breite ins Dach, Höhe über der Platte)
const COPING_WIDTH := 0.35
const COPING_HEIGHT := 0.4
## Sichtbeton, etwas heller als die dunklen Fassaden – ohne Fenster ist der Streifen die Grenze zwischen zwei Häusern
const PARTY_COLOR := Color(0.40, 0.39, 0.37)

## Gebaute Häuser: id -> StaticBody3D
var bodies: Dictionary = {}

var _ctx
var _buildings      # BuildingBuilder (building_builder.gd) – geteilt mit der Stadt (ein Schaufenster-Cache)
var _extra := {}    # id -> Array[Node]: was der Bau NEBEN dem Körper unter parent angelegt hat


func _init(ctx, buildings) -> void:
	_ctx = ctx
	_buildings = buildings


# ==============================================================================
#  GEOMETRIE DES MODELLS (statisch – auch für Editor und Navigation)
# ==============================================================================

static func _v2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


static func _size_of(house: Dictionary) -> Vector3:
	var value: Variant = house.get("size", Vector3(8.0, 0.0, 12.0))
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3(8.0, 0.0, 12.0)


## Viertelumdrehungen der gespeicherten Drehung (Phase 1 baut round(yaw / 90) · 90)
static func quarter_turns(yaw: float) -> int:
	return posmod(roundi(yaw / 90.0), 4)


## Türseite in WELT-Richtung (Index in SIDE_NORMALS)
static func world_side(house: Dictionary) -> int:
	var door: Variant = house.get("door", {})
	var side := int((door as Dictionary).get("side", 0)) if door is Dictionary else 0
	return posmod(side + quarter_turns(float(house.get("yaw", 0.0))), 4)


static func door_normal(house: Dictionary) -> Vector3:
	return SIDE_NORMALS[world_side(house)]


## Breite entlang der Türwand und Tiefe, auf baubare Maße begrenzt
static func front_depth(house: Dictionary) -> Vector2:
	var size := _size_of(house)
	return Vector2(clampf(size.x, MIN_FRONT, MAX_SIDE), clampf(size.z, MIN_DEPTH, MAX_SIDE))


## Ausdehnung in Welt-x und Welt-z: Zeigt die Tür nach ±Z, liegt die Breite entlang x, sonst entlang z.
static func world_extents(house: Dictionary) -> Vector2:
	var fd := front_depth(house)
	return Vector2(fd.x, fd.y) if world_side(house) % 2 == 0 else Vector2(fd.y, fd.x)


static func rect_of(house: Dictionary) -> Rect2:
	var p := _v2(house.get("p"))
	var ext := world_extents(house)
	return Rect2(p - ext / 2.0, ext)


## Grundriss als Viereck: (min, min), (max, min), (max, max), (min, max) in (x, z) – dieselbe Reihenfolge wie die
## Hindernis-Ecken in building_builder._add_nav_carving
static func footprint(house: Dictionary) -> PackedVector2Array:
	var r := rect_of(house)
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Punkt 0,5 m vor der Mitte der Türwand. Die genaue Türlage würfelt building_builder erst beim Bau (Schaufenster
## mittig, schlichte Tür versetzt); nach dem Bau liefert FreeformBuilder.door_points() die echten Punkte.
static func door_point(house: Dictionary) -> Vector2:
	var n := door_normal(house)
	var half := front_depth(house).y / 2.0
	return _v2(house.get("p")) + Vector2(n.x, n.z) * (half + 0.5)


## Mitte der Türwand (Fassade) – dort misst FreeformBuilder die Höhe des Hauses (wie block_builder: Eingangsseite)
static func facade_point(house: Dictionary) -> Vector2:
	var n := door_normal(house)
	return _v2(house.get("p")) + Vector2(n.x, n.z) * (front_depth(house).y / 2.0)


## Bautyp: gewöhnlich (""), einer der KLEINEN Typen oder ein großer Typ aus FREE_BIG – die übrigen großen bekommen ihre
## Masse aus block_builder (Riegel, Winkel, Kern mit Flügeln) und kommen mit FILL LOT in Phase 2.
static func type_of(house: Dictionary) -> String:
	var key := String(house.get("type", ""))
	return key if BuildingTypes.SMALL.has(key) or FREE_BIG.has(key) else ""


## Große Typen, die ein freies Haus tragen darf, weil ihre Masse EIN Haus ist: das CYBER LAB (Nutzer 2026-10-12: „Das Labor ist
## ein GROSSES Gebäude, nur ZWEI Etagen hoch“) – Grundriss vom Autor, Höhe immer FREE_LAB_FLOORS Etagen (height_of).
const FREE_BIG := ["cyberlab"]
const FREE_LAB_FLOORS := 2


## Auswahl für den Editor: [{key, name, footprint: Vector2(min, max), floors: Vector2i}], GENERIC zuerst, dann die großen
## Typen aus FREE_BIG (das Cyber Lab soll man in der Liste sofort finden), dann die kleinen
static func gallery() -> Array[Dictionary]:
	var list: Array[Dictionary] = [{"key": "", "name": "GENERIC", "footprint": Vector2(5.0, 40.0), "floors": Vector2i(2, 8)}]
	for key: String in FREE_BIG:
		var big: Dictionary = BuildingTypes.spec(key)
		if not big.is_empty():
			list.append({"key": key, "name": String(big.get("name", key.to_upper())),
				"footprint": big.get("footprint", Vector2(16.0, 30.0)), "floors": big.get("floors", Vector2i(2, 2))})
	var keys: Array = BuildingTypes.SMALL.keys()
	keys.sort()
	for key: String in keys:
		var spec: Dictionary = BuildingTypes.SMALL[key]
		list.append({"key": key, "name": String(spec.get("name", key.to_upper())),
			"footprint": spec.get("footprint", Vector2(5.0, 8.0)), "floors": spec.get("floors", Vector2i(1, 2))})
	return list


# ==============================================================================
#  BAUEN UND ABREISSEN
# ==============================================================================

## Haus bauen. top = Unterkante (begehbare Oberkante des Pflasters unter der Tür, siehe FreeformBuilder.house_top).
## neighbours: Rect2 der Nachbarhäuser – Wände, an denen einer näher als PARTY_WALL steht, bekommen keine Front.
## Die Fronten hängen damit am MODELL, nicht an der Bau-Reihenfolge.
func build(parent: Node3D, house: Dictionary, top: float, neighbours: Array = []) -> StaticBody3D:
	var id := String(house.get("id", ""))
	if id == "":
		return null
	if bodies.has(id):
		remove(id)
	var p := _v2(house.get("p"))
	var ext := world_extents(house)
	var type_key := type_of(house)
	var district_key := String(house.get("district", ""))
	if not Districts.DISTRICTS.has(district_key):
		district_key = Districts.at_position(Vector3(p.x, 0.0, p.y))

	var city_rng: RandomNumberGenerator = _ctx.rng
	var city_district: Dictionary = _ctx.district
	_ctx.rng = CityModel.rng_for(int(house.get("seed", 0)), CityModel.SALT_HOUSE)
	_ctx.district = Districts.info(district_key)
	var height := height_of(house, _ctx.rng, type_key)
	var fronts := fronts_of(house, neighbours)
	var before := parent.get_child_count()
	# KELLER: Wunsch dieses Hauses (house.basement 0..2, fehlt = AUTO) unmittelbar vor dem Bau – building_builder fragt ihn
	# beim register() über die Grundrissmitte ab. Auch beim Einzel-Neubau im Editor, der set_from_city nicht wiederholt.
	# VERSIEGELT (Etappe 4): ebenso house.sealed ("all" | [Seiten wie door.side]) – note_house dreht die Seiten mit yaw in den
	# Weltrahmen, den building_builder als Fronten kennt (sealed_for); dort entsteht statt der Tür die Stahlplatte.
	UndergroundPlan.note_house(Vector3(p.x, top, p.y), house)
	_ctx.begin_owner(id)
	var body: StaticBody3D = _buildings.build(parent, "Building_H" + id, Vector3(p.x, top, p.y),
		Vector3(ext.x, height, ext.y), fronts, true, type_key)
	_ctx.end_owner()
	_ctx.rng = city_rng
	_ctx.district = city_district

	if body != null:
		_add_party_marks(body, Vector3(ext.x, height, ext.y), party_sides(house, neighbours), fronts)

	var extra: Array[Node] = []
	for i in range(before, parent.get_child_count()):
		var node := parent.get_child(i)
		node.set_meta("terrain_placed", true)   # wie block_builder: steht schon richtig, nichts hebt es nach
		node.set_meta("layout_id", id)
		if node != body:
			extra.append(node)
	_extra[id] = extra
	if body != null:
		# Fraktionszentrale laut Editor (faction_squads bevorzugt solche Häuser) – leer = ziviler Besitz
		body.set_meta("house_faction", String(house.get("faction", "")))
		# ROOF aus dem Editor: "none" sperrt bei einer Zentrale das Dach (Radar dann nur sprengbar, building_interiors.enable_roof)
		body.set_meta("house_roof", String(house.get("roof", "auto")))
		bodies[id] = body
	return body


## Haus abreißen (Editor): abmelden, aushängen, freigeben – und seine Einträge in den Bau-Rastern vergessen.
func remove(id: String) -> void:
	_ctx.forget_owner(id)
	var body: Variant = bodies.get(id)
	bodies.erase(id)
	var extra: Array = _extra.get(id, [])
	_extra.erase(id)
	for node: Variant in extra:
		_drop(node)
	if body == null or not is_instance_valid(body):
		return
	var interiors = _ctx.interiors
	if interiors != null:
		interiors.remove_building(body)
		# remove_building lässt den Körper im Wörterbuch stehen (ein eingestürztes Haus bleibt als Schutt liegen);
		# ein abgerissenes verschwindet ganz
		if "_by_body" in interiors:
			interiors._by_body.erase(body)
	_drop(body)


static func _drop(node: Variant) -> void:
	if node == null or not is_instance_valid(node) or not (node is Node):
		return
	var n := node as Node
	var parent := n.get_parent()
	if parent != null:
		parent.remove_child(n)
	n.queue_free()


## Bauhöhe in Metern, auf ganze Etagen gerundet (der Aufzug zählt Etagen aus der Höhe). Der Wurf fällt IMMER, auch
## wenn das Modell eine Höhe vorgibt: Sonst änderte eine Höhenvorgabe Fassade und Werbung gleich mit.
func height_of(house: Dictionary, rng: RandomNumberGenerator, type_key: String) -> float:
	var spec := BuildingTypes.spec(type_key) if type_key != "" else {}
	var floors: Vector2i = spec.get("floors", Vector2i(3, 6))
	var storeys := rng.randi_range(floors.x, floors.y)
	if type_key == "":
		storeys = clampi(roundi(float(storeys) * float(_ctx.height_scale())), 2, Config.BUILD_FLOORS_MAX)
	var wanted := _size_of(house).y
	if wanted <= 0.0:
		wanted = float(storeys) * Config.FLOOR_HEIGHT
	# CYBER LAB: genau zwei Etagen, auch gegen eine Höhe im Modell (Nutzer 2026-10-12: „nur ZWEI Etagen hoch“) – der Wurf
	# oben ist trotzdem gefallen
	if FREE_BIG.has(type_key):
		wanted = float(FREE_LAB_FLOORS) * Config.FLOOR_HEIGHT
	return clampf(roundf(wanted / Config.FLOOR_HEIGHT) * Config.FLOOR_HEIGHT, MIN_HEIGHT, MAX_HEIGHT)


## Straßenseiten für building_builder: die Türseite zuerst (dort liegt die begehbare Tür), dann jede Wand in fester
## Reihenfolge, vor der kein Nachbar näher als PARTY_WALL steht. Die feste Reihenfolge hält die Würfelfolge gleich.
static func fronts_of(house: Dictionary, neighbours: Array) -> Array:
	var ws := world_side(house)
	var fronts: Array = [SIDE_NORMALS[ws]]
	var r := rect_of(house)
	for side: int in [1, 0, 3, 2]:   # +X, +Z, −X, −Z: die Kamera-Seiten (VISIBLE_SIDES) zuerst
		if side == ws:
			continue
		if not _wall_blocked(r, SIDE_NORMALS[side], neighbours):
			fronts.append(SIDE_NORMALS[side])
	return fronts


## Brandwände (Weltseiten 0..3, Index in SIDE_NORMALS): alle Wände außer der Türwand, vor denen ein Nachbar steht
static func party_sides(house: Dictionary, neighbours: Array) -> Array[int]:
	var out: Array[int] = []
	var ws := world_side(house)
	var r := rect_of(house)
	for side in 4:
		if side != ws and _wall_blocked(r, SIDE_NORMALS[side], neighbours):
			out.append(side)
	return out


## Brandwandpfeiler und -kappen an den Körper hängen (lokal: Körpermitte = Mitte des Hausquaders). size = gebaute
## Maße (x, Höhe, z). Pfeiler nur an Ecken zu einer Front – nur dort sieht man die Fassade; die Kappe nur auf nicht
## begehbaren Dächern (auf einem Deck stünde sie Brüstung und Aufzugshaus im Weg).
func _add_party_marks(body: StaticBody3D, size: Vector3, party: Array[int], fronts: Array) -> void:
	if party.is_empty():
		return
	var mat: Material = _ctx.materials.make(PARTY_COLOR, 0.92)
	var half := size * 0.5
	var deck := _roof_walkable(body)
	# Auf einem begehbaren Dach endet der Pfeiler unter der Dachplatte – über ihr stünde er an der Deckkante im Weg
	var rise := size.y + (0.0 if deck else PILASTER_RISE)
	for ps in party:
		var n := SIDE_NORMALS[ps]
		var half_n := half.x if absf(n.x) > 0.0 else half.z
		for q: int in [(ps + 1) % 4, (ps + 3) % 4]:
			var m := SIDE_NORMALS[q]
			if not fronts.has(m):
				continue
			var half_m := half.x if absf(m.x) > 0.0 else half.z
			var pos := n * (half_n - PILASTER_WIDTH / 2.0) + m * (half_m + PILASTER_DEPTH / 2.0 - PILASTER_EMBED) \
				+ Vector3(0.0, -half.y + rise / 2.0, 0.0)
			var pilaster := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(PILASTER_WIDTH, rise, PILASTER_DEPTH, m)),
				mat, pos)
			pilaster.name = "PartyPilaster"
			body.add_child(pilaster)
		if deck:
			continue
		# Über die ganze Wand samt Dachüberstand; 2 cm in die Platte gesenkt (keine gleich hohen Flächen)
		var length := (half.z if absf(n.x) > 0.0 else half.x) * 2.0 + 2.0 * Rooftop.PLATE_OVERHANG
		var cap_pos := n * (half_n - COPING_WIDTH / 2.0) \
			+ Vector3(0.0, half.y + Rooftop.DECK_HEIGHT - 0.02 + COPING_HEIGHT / 2.0, 0.0)
		var cap := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(length, COPING_HEIGHT, COPING_WIDTH, n)),
			mat, cap_pos)
		cap.name = "PartyCoping"
		body.add_child(cap)


## Hat building_builder das Dach begehbar gemacht (Deck mit Aufzug, interiors-Eintrag rooftop)?
func _roof_walkable(body: StaticBody3D) -> bool:
	var interiors = _ctx.interiors
	if interiors == null or not ("_by_body" in interiors):
		return false
	var entry = interiors._by_body.get(body)
	return entry != null and bool(entry.rooftop)


## Steht vor dieser Wand (Streifen PARTY_WALL tief, Enden 0,3 m eingezogen) ein Nachbarhaus?
static func _wall_blocked(r: Rect2, n: Vector3, neighbours: Array) -> bool:
	var strip: Rect2
	if n.x > 0.0:
		strip = Rect2(r.end.x, r.position.y + 0.3, PARTY_WALL, r.size.y - 0.6)
	elif n.x < 0.0:
		strip = Rect2(r.position.x - PARTY_WALL, r.position.y + 0.3, PARTY_WALL, r.size.y - 0.6)
	elif n.z > 0.0:
		strip = Rect2(r.position.x + 0.3, r.end.y, r.size.x - 0.6, PARTY_WALL)
	else:
		strip = Rect2(r.position.x + 0.3, r.position.y - PARTY_WALL, r.size.x - 0.6, PARTY_WALL)
	for other: Variant in neighbours:
		if other is Rect2 and (other as Rect2).intersects(strip):
			return true
	return false


# ==============================================================================
#  EINRASTEN (Editor-Geist)
# ==============================================================================

## Wo landet ein Haus der Größe size (w, h, d) mit Türseite door_side, wenn der Cursor bei cursor steht?
## Liefert {p, yaw, anchor, ok, severity ("ok" | "amber" | "red"), reason, deviation_deg, note, door_normal: Vector2}.
## - Liegt eine Straße näher als SNAP_RANGE: Tür zur Straße, Front auf der Hinterkante des Gehwegs, Drehung die
##   nächste 90°-Stufe zur Straßenrichtung. Auf schrägen und krummen Straßen rückt der Geist zurück, bis keine Ecke
##   mehr den Gehweg berührt (die Lücke pflastert road_faces als Vorplatz); note nennt die Abweichung.
## - Sonst frei: Drehung aus yaw_hint (Editor: R dreht weiter), Mitte = Cursor.
## ignore_id: das Haus, das gerade verschoben wird (überlappt sich sonst selbst).
func snap(model, geo, cursor: Vector2, size: Vector3, door_side: int, yaw_hint := 0.0, ignore_id := "") -> Dictionary:
	var road := _nearest_road(model, cursor, SNAP_RANGE)
	if road.is_empty():
		var yaw := float(quarter_turns(yaw_hint) * 90)
		return _judge(model, geo, cursor, yaw, size, door_side, {}, 0.0, ignore_id)
	return _place_at_road(model, geo, road, int(road["side"]), size, door_side, ignore_id)


## Angelehntes Haus nach einer Straßenänderung neu einrasten: gleicher Abstand s entlang der Straße, gleiche Seite.
## Leeres Dictionary, wenn es die Straße nicht mehr gibt (dann bleibt das Haus, wo es ist – nie still löschen).
func snap_to_anchor(model, geo, house: Dictionary) -> Dictionary:
	var anchor: Variant = house.get("anchor", {})
	if not (anchor is Dictionary) or (anchor as Dictionary).is_empty():
		return {}
	var road_id := String(anchor.get("road", ""))
	if model == null or not model.roads.has(road_id):
		return {}
	var s := clampf(float(anchor.get("s", 0.0)), 0.0, float(model.road_length(road_id)))
	var at: Dictionary = model.point_at(road_id, s)
	if at.is_empty():
		return {}
	var road := _road_info(model, road_id)
	road["point"] = at["point"]
	road["tangent"] = at["tangent"]
	road["s"] = s
	var door: Variant = house.get("door", {})
	var door_side := int((door as Dictionary).get("side", 0)) if door is Dictionary else 0
	var side := 1 if int(anchor.get("side", 1)) >= 0 else -1
	return _place_at_road(model, geo, road, side, _size_of(house), door_side, String(house.get("id", "")))


## Anker, mit dem snap_to_anchor genau diese Lage (p, yaw) wiederherstellt – für Werkzeuge, die Häuser verschoben
## haben (tools/migrate_roads.py: zurückgeschobene Häuser). Kandidaten: die Lotfußpunkte der Hausmitte auf jedem Abschnitt
## jeder Straße in Reichweite (Seite aus der Lage), die bisherige Ankerstraße zuerst. {} = keiner trifft auf tolerance
## genau – dann gehört das Haus frei (ein Anker, der es beim nächsten Straßen-Edit verrückt oder dreht, wäre schlimmer).
func anchor_for(model, geo, house: Dictionary, tolerance := 0.3) -> Dictionary:
	if model == null or model.roads.is_empty():
		return {}
	var p := _v2(house.get("p"))
	var yaw := fposmod(float(house.get("yaw", 0.0)), 360.0)
	var old: Variant = house.get("anchor", {})
	var old_road := str((old as Dictionary).get("road", "")) if old is Dictionary else ""
	var ids: Array = []
	if model.roads.has(old_road):
		ids.append(old_road)
	for rid: Variant in model.roads:
		if str(rid) != old_road:
			ids.append(str(rid))
	var reach := SNAP_RANGE + _size_of(house).length()
	var best := {}
	var best_d := tolerance
	for rid: String in ids:
		var line = model.line_of(rid)
		if not (line.box as Rect2).grow(reach).has_point(p):
			continue
		var seen := {}
		for k in line.pts.size() - 1:
			var a: Vector2 = line.pts[k]
			var seg: Vector2 = line.pts[k + 1] - a
			var seg_len := seg.length()
			if seg_len < 1e-4:
				continue
			var f := clampf((p - a).dot(seg) / (seg_len * seg_len), 0.0, 1.0)
			var s := snappedf(float(line.cum[k]) + seg_len * f, 0.01)
			var foot := a + seg * f
			if foot.distance_to(p) > reach:
				continue
			var tan := seg / seg_len
			var side := 1 if (p - foot).dot(Vector2(tan.y, -tan.x)) >= 0.0 else -1
			var key := "%d:%d" % [roundi(s * 100.0), side]
			if seen.has(key):
				continue
			seen[key] = true
			var probe := house.duplicate()
			probe["anchor"] = {"road": rid, "s": s, "side": side}
			var got := snap_to_anchor(model, geo, probe)
			if not got.has("p") or absf(angle_difference(deg_to_rad(float(got.get("yaw", 0.0))), deg_to_rad(yaw))) > 0.01:
				continue
			var d := (got["p"] as Vector2).distance_to(p)
			if d < best_d - 1e-4:
				best_d = d
				best = probe["anchor"]
	return best


func _place_at_road(model, geo, road: Dictionary, side: int, size: Vector3, door_side: int, ignore_id: String) -> Dictionary:
	var t: Vector2 = road["tangent"]
	var point: Vector2 = road["point"]
	# Linke Normale wie im Modell (city_model.point_at: left = (t.y, −t.x), side +1 = links von a -> b)
	var away := Vector2(t.y, -t.x) * float(side)          # von der Straße weg, zur Hausseite
	# Tür zeigt zur Straße: die Achse, die -away am nächsten liegt
	var want := -away
	var best := 0
	var best_dot := -INF
	for i in 4:
		var n := Vector2(SIDE_NORMALS[i].x, SIDE_NORMALS[i].z)
		var d := n.dot(want)
		if d > best_dot:
			best_dot = d
			best = i
	var deviation := rad_to_deg(acos(clampf(best_dot, -1.0, 1.0)))
	var yaw := float(posmod(best - door_side, 4) * 90)
	var door_n := Vector2(SIDE_NORMALS[best].x, SIDE_NORMALS[best].z)
	var depth := clampf(size.z, MIN_DEPTH, MAX_SIDE)
	# Front auf die Hinterkante des Gehwegs, Mitte eine halbe Tiefe dahinter (entgegen der Türnormale) – und zwar auf der
	# Senkrechten durch point: Auf schrägen Straßen fällt der Längsanteil dieses Versatzes weg. Vorher blieb er stehen, die
	# Hausmitte lag depth/2 · sin(Abweichung) neben s, und jedes Neu-Einrasten schob das Haus um dieses Stück die Straße
	# entlang (dead_end 16C1: 1,3 m je Straßenänderung). So liegt der Lotfußpunkt der Mitte genau bei s.
	var edge := _sidewalk_back(road, side, point, away)
	var center := point + away * edge - door_n * (depth / 2.0)
	center -= t * (center - point).dot(t)
	# Zurückrücken, bis keine Kante mehr Fahrbahn oder Gehweg berührt
	var probe := {"p": center, "yaw": yaw, "size": size, "door": {"side": door_side}}
	var pushed := 0.0
	while pushed < PUSH_MAX and _touches_road(geo, probe):
		center += away * PUSH_STEP
		pushed += PUSH_STEP
		probe["p"] = center
	# Anker = die Stelle s, auf deren Senkrechter die Hausmitte jetzt steht (= Lotfußpunkt der Mitte wie in
	# city_model._reanchor_houses). Bewusst NICHT neu über die ganze Straße projiziert: An einer L-Straße liegt die Mitte
	# eines tiefen Eckhauses oft näher am ANDEREN Schenkel, der Anker spränge dorthin, und das nächste Einrasten drehte
	# das Haus um 90° (dead_end A690, 2026-10-21). Mit derselben s und derselben Straße liefert snap_to_anchor dieselbe Lage.
	var road_id := String(road.get("road", ""))
	var s := float(road.get("s", 0.0))
	var anchor := {"road": road_id, "s": snappedf(s, 0.01), "side": side}
	var result := _judge(model, geo, center, yaw, size, door_side, anchor, deviation, ignore_id)
	if deviation > 0.5:
		result["note"] = "GRID-ALIGNED · %d° OFF THE ROAD (FREE ANGLES: PHASE 2)" % roundi(deviation)
	return result


## Gültigkeit am Ende: rot = kann nicht gesetzt werden, gelb = geht, aber mit Hinweis
func _judge(model, geo, center: Vector2, yaw: float, size: Vector3, door_side: int, anchor: Dictionary,
		deviation: float, ignore_id: String) -> Dictionary:
	var house := {"p": center, "yaw": yaw, "size": size, "door": {"side": door_side}}
	var r := rect_of(house)
	var n := door_normal(house)
	var result := {"p": Vector2(snappedf(center.x, 0.01), snappedf(center.y, 0.01)), "yaw": yaw, "anchor": anchor,
		"ok": true, "severity": "ok", "reason": "", "deviation_deg": deviation, "note": "",
		"door_normal": Vector2(n.x, n.z)}
	if absf(r.position.x) > MAP_LIMIT or absf(r.end.x) > MAP_LIMIT or absf(r.position.y) > MAP_LIMIT or absf(r.end.y) > MAP_LIMIT:
		return _fail(result, "OUTSIDE THE MAP")
	if model != null:
		for id: String in model.houses:
			if id == ignore_id:
				continue
			var other := rect_of(model.houses[id]).grow(-0.02)   # Wand an Wand (Reihenhaus) ist erlaubt
			if other.intersects(r):
				return _fail(result, "OVERLAPS A HOUSE")
	if _touches_road(geo, house):
		return _fail(result, "OVERLAPS A ROAD OR SIDEWALK")
	if Terrain.active:
		var span := Terrain.range_under(Vector3(center.x, 0.0, center.y), r.size.x / 2.0, r.size.y / 2.0)
		if (span.y - span.x) / maxf(r.size.x, r.size.y) > TERRACE_GRADE:
			result["severity"] = "amber"
			result["reason"] = "HOUSE SITS ON A TERRACE"
	return result


static func _fail(result: Dictionary, reason: String) -> Dictionary:
	result["ok"] = false
	result["severity"] = "red"
	result["reason"] = reason
	return result


## Berührt der Grundriss Fahrbahn, Kreuzung, Zebrastreifen oder Gehweg? Prüfpunkte auf allen vier Kanten, knapp
## nach innen gezogen – bündig an der Gehweg-Hinterkante ist erlaubt.
func _touches_road(geo, house: Dictionary) -> bool:
	var r := rect_of(house).grow(-EDGE_INSET)
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var steps := maxi(1, ceili(a.distance_to(b) / SAMPLE_STEP))
		for k in steps:
			if _blocked(geo, a.lerp(b, float(k) / float(steps))):
				return true
	return _blocked(geo, r.get_center())


func _blocked(geo, p: Vector2) -> bool:
	var index = GroundIndex.active
	if index != null:
		if index.is_road(p.x, p.y):
			return true
		return (int(index.class_at(p.x, p.y)) & 127) == GroundIndex.SIDEWALK
	# ohne Flächenraster (noch keine Straße gebaut): Abstand zur Mittellinie gegen halbe Breite + Gehweg
	if geo == null:
		return false
	var hit: Dictionary = geo.stroke_at(p, 20.0)
	if hit.is_empty():
		return false
	var stroke: Dictionary = geo.strokes[int(hit["stroke"])]
	var walk: Vector2 = stroke.get("walk", _street_walk())
	return float(hit["distance"]) < float(stroke.get("hw", _street_hw())) + maxf(walk.x, walk.y)


## Abstand der Gehweg-Hinterkante von der Mittellinie auf der Hausseite. Aus dem Flächenraster gelesen (in 0,25-m-
## Schritten nach außen, bis weder Fahrbahn noch Gehweg), sonst halbe Breite + Gehweg dieser Seite (walk = [links,
## rechts] bezogen auf a -> b, links wie im Modell).
func _sidewalk_back(road: Dictionary, side: int, point: Vector2, away: Vector2) -> float:
	var hw := float(road.get("hw", _street_hw()))
	var walk: Vector2 = road.get("walk", _street_walk())
	var fallback := hw + (walk.x if side > 0 else walk.y)
	var index = GroundIndex.active
	if index == null:
		return fallback
	var d := hw
	while d < hw + 16.0:
		var q := point + away * d
		if not index.is_road(q.x, q.y) and (int(index.class_at(q.x, q.y)) & 127) != GroundIndex.SIDEWALK:
			return d
		d += 0.25
	return fallback


## Nächste Straße im Umkreis reach: {road, s, point, tangent, side, distance, hw, walk} – über die Mittellinien des
## Modells (Kasten-Vorfilter, zwischengespeicherte Linien), damit Anker und Seite dieselbe Regel haben wie dort.
func _nearest_road(model, p: Vector2, reach: float) -> Dictionary:
	if model == null or model.roads.is_empty():
		return {}
	var hit: Dictionary = model.nearest_road(p, reach)
	if hit.is_empty():
		return {}
	var road := _road_info(model, String(hit["road"]))
	road.merge(hit, true)
	return road


static func _road_info(model, road_id: String) -> Dictionary:
	var road: Dictionary = model.roads[road_id]
	var walk: Variant = road.get("walk", _street_walk())
	return {"road": road_id, "hw": float(road.get("w", _street_hw() * 2.0)) / 2.0,
		"walk": walk if walk is Vector2 else _street_walk()}


## Rückfälle nur für Straßen ohne eigene Maße (gespeicherte Straßen tragen w/walk immer): die Vorgabe STREET
## (CityModel.PRESETS, seit 2026-10-21 9 m Fahrbahn / 5,5 m Gehweg)
static func _street_hw() -> float:
	return float(CityModel.PRESETS[CityModel.DEFAULT_PRESET]["w"]) * 0.5


static func _street_walk() -> Vector2:
	return CityModel.PRESETS[CityModel.DEFAULT_PRESET]["walk"]


## Steht p auf Fahrbahn oder Gehweg (Flächenraster, sonst Mittellinie gegen halbe Breite + Gehweg)? Für den Editor
## (HOUSES, frei setzen mit UMSCHALT): dieselbe Regel, mit der das Einrasten Häuser vom Gehweg fernhält.
func on_street(geo, p: Vector2) -> bool:
	return _blocked(geo, p)
