extends RefCounted
## freeform_dressing.gd – STRASSENAUSSTATTUNG EINER FREIEN KARTE: Laternen, dampfende Gullis, Zebrastreifen-Navigation.
##
## WO etwas steht, rechnet die Geometrie aus (road_geometry.gd: lamps mit 14 m Mindestabstand über alle Straßen hinweg,
## vents, crosswalks). Hier wird nur gebaut – mit den Bausteinen der Rasterstadt, damit eine gezeichnete Straße nachts
## genauso aussieht: StreetBuilder.build_street_light (Farbe aus dem Viertel an der Laterne, Gruppe "street_lights"
## für light_culler) und SteamVent.build.
##
## EIGENER WÜRFEL JE LATERNE: build_street_light zieht genau einen Wurf aus _ctx.rng (pick_neon, danach meist von
## LAMP_COLORS des Viertels überschrieben). Er kommt aus einem Würfel, gesät aus dem Seed der Straße, SALT_DRESSING und
## dem Platz der Laterne – eine neue Straße ändert keine Laterne einer anderen, und der Stadt-Würfel bleibt unberührt.
##
## KACHELN: Alles hängt in Behältern je 128-m-Kachel (dasselbe Raster wie road_mesher). Der Editor baut nach einer
## Straßenänderung nur die berührten Kacheln neu (rebuild_rect) – remove_child + queue_free, nie free().
## Seit den Laternen überall, wo Wege sind (2026-09-30, road_geometry.place_walk_lamps), kann sich die Ausstattung auch
## WEIT weg vom geänderten Rechteck ändern (ein neu geschlossener Block bekommt Platzlaternen, ein Haus verdrängt eine):
## Jede Kachel merkt sich eine Prüfsumme ihres Inhalts, rebuild_rect baut zusätzlich jede Kachel neu, deren Inhalt
## abweicht, und nennt in last_rect, was es gebaut hat (Lichtverwaltung).
##
## KELLEREINGÄNGE (Etappe 3, 2026-10-20): In einem gezeichneten Kiosk (layout.entrances, Grundfläche aus
## UndergroundPlan.footprints) steht keine Laterne – sie fällt schon beim Einsortieren weg (_group), so ändert sich die
## Prüfsumme ihrer Kachel und der Editor baut sie neu. Weil jede Laterne mit eigenem Würfel baut, verschiebt das nichts.

const Terrain = preload("res://scripts/world/terrain.gd")
const SteamVent = preload("res://scripts/effects/steam_vent.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")

const TILE := 128.0
## Laterne fällt weg, wenn ihr Mast so nah (m) an einem Kiosk steht (Mast, Ausleger, Lichtkegel über dem Dach)
const LAMP_KIOSK_CLEAR := 1.0

## Modell der Karte (für die Seeds der Straßen) – setzt der FreeformBuilder, sonst gilt CityModel.active
var model = null
## Vector2i (Kachel) -> Node3D: Behälter der Laternen und Gullis dieser Kachel
var tiles: Dictionary = {}
## Rechteck der Kacheln, die der letzte rebuild_rect gebaut oder geleert hat (Rect2() = keine)
var last_rect := Rect2()

var _ctx
var _streets       # StreetBuilder (street_builder.gd) der Stadt
var _built_sig := {}   # Vector2i (Kachel) -> Prüfsumme des gebauten Inhalts (_sig_of)


func _init(ctx, streets) -> void:
	_ctx = ctx
	_streets = streets


## Alles bauen: Laternen und Gullis unter root, die Zebrastreifen als Navigation (navigation.add_crosswalk_quad).
func build(root: Node3D, navigation, geo) -> void:
	for key: Vector2i in tiles.keys():
		_drop(tiles[key])
	tiles.clear()
	_built_sig.clear()
	if geo == null:
		return
	var groups := _group(geo, Rect2())
	var keys: Array = groups.keys()
	keys.sort()   # feste Reihenfolge der Behälter im Baum
	for key: Vector2i in keys:
		tiles[key] = _build_tile(root, key, groups[key])
		_built_sig[key] = _sig_of(groups[key])
	if navigation != null and navigation.has_method("add_crosswalk_quad"):
		for quad: PackedVector2Array in geo.crosswalks:
			navigation.add_crosswalk_quad(quad)


## Nur die Kacheln neu bauen, die rect berühren (Editor nach einer Straßenänderung), dazu jede Kachel, deren Laternen
## oder Gullis anders sind als gebaut (auch außerhalb von rect, siehe Kopf). Liefert die neuen Behälter – der Editor
## meldet ihre Lichter mit light_culler.add_lights(node) an. Die Zebrastreifen-Navigation bleibt hier außen vor: Der
## Editor backt nie, das Spiel baut die Karte ohnehin neu.
func rebuild_rect(root: Node3D, _navigation, geo, rect: Rect2) -> Array[Node]:
	var fresh: Array[Node] = []
	last_rect = Rect2()
	if geo == null:
		return fresh
	var area := rect.grow(1.0)
	var todo := {}
	for tx in range(floori(area.position.x / TILE), floori(area.end.x / TILE) + 1):
		for tz in range(floori(area.position.y / TILE), floori(area.end.y / TILE) + 1):
			todo[Vector2i(tx, tz)] = true
	var groups := _group(geo, Rect2())
	for key: Vector2i in _changed_tiles(groups):
		todo[key] = true
	var touched: Array = todo.keys()
	touched.sort()
	for key: Vector2i in touched:
		if tiles.has(key):
			_drop(tiles[key])
			tiles.erase(key)
		_built_sig.erase(key)
		var box := Rect2(Vector2(key) * TILE, Vector2(TILE, TILE))
		last_rect = box if not last_rect.has_area() else last_rect.merge(box)
		if groups.has(key):
			var node := _build_tile(root, key, groups[key])
			tiles[key] = node
			_built_sig[key] = _sig_of(groups[key])
			fresh.append(node)
	return fresh


## Weicht die Ausstattung von geo irgendwo von der gebauten ab? (FreeformBuilder.stage_visuals: dann Laternen mit)
func pending(geo) -> bool:
	return geo != null and not _changed_tiles(_group(geo, Rect2())).is_empty()


## Kacheln, deren Inhalt nach groups anders ist als gebaut (neu, geändert oder leer geworden)
func _changed_tiles(groups: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for key: Vector2i in groups:
		if not _built_sig.has(key) or int(_built_sig[key]) != _sig_of(groups[key]):
			out.append(key)
	for key: Vector2i in _built_sig:
		if not groups.has(key):
			out.append(key)
	return out


## Prüfsumme einer Kachel: Lage, Straße und Platz jeder Laterne (daraus Farbe und Würfel), Lage jedes Gullis
static func _sig_of(group: Dictionary) -> int:
	var parts: Array = []
	for lamp: Dictionary in group["lamps"]:
		parts.append(lamp.get("p", Vector2.ZERO))
		parts.append(String(lamp.get("road", "")))
		parts.append(int(lamp.get("slot", 0)))
	for v: Vector2 in group["vents"]:
		parts.append(v)
	return hash(parts)


## Laternen und Gullis nach Kachel sortieren. only: nur Kacheln, die dieses Rechteck berühren (leer = alle).
func _group(geo, only: Rect2) -> Dictionary:
	var groups := {}
	var limit := {}
	if only.has_area():
		for tx in range(floori(only.position.x / TILE), floori(only.end.x / TILE) + 1):
			for tz in range(floori(only.position.y / TILE), floori(only.end.y / TILE) + 1):
				limit[Vector2i(tx, tz)] = true
	var prints := _kiosk_prints()
	for lamp: Dictionary in geo.lamps:
		var p: Vector2 = lamp.get("p", Vector2.ZERO)
		if not prints.is_empty() and UndergroundPlan.in_kiosk(p, LAMP_KIOSK_CLEAR, prints):
			continue
		var key := _tile_of(p)
		if limit.is_empty() or limit.has(key):
			_bucket(groups, key)["lamps"].append(lamp)
	for v: Vector2 in geo.vents:
		var key := _tile_of(v)
		if limit.is_empty() or limit.has(key):
			_bucket(groups, key)["vents"].append(v)
	return groups


## Grundflächen der gezeichneten Kiosks des Modells (Kopf) – leer ohne Modell oder Eingänge
func _kiosk_prints() -> Array:
	var the_model = model if model != null else CityModel.active
	if the_model == null:
		return []
	var extra: Variant = the_model.get("extra")
	if not (extra is Dictionary):
		return []
	return UndergroundPlan.footprints((extra as Dictionary).get("entrances", []))


static func _bucket(groups: Dictionary, key: Vector2i) -> Dictionary:
	if not groups.has(key):
		groups[key] = {"lamps": [], "vents": []}
	return groups[key]


static func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func _build_tile(root: Node3D, key: Vector2i, group: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = "FreeformDressing_%d_%d" % [key.x, key.y]
	root.add_child(node)
	var the_model = model if model != null else CityModel.active
	var city_rng: RandomNumberGenerator = _ctx.rng
	for lamp: Dictionary in group["lamps"]:
		var p: Vector2 = lamp.get("p", Vector2.ZERO)
		var road := String(lamp.get("road", ""))
		var road_seed := hash(road)
		if the_model != null and the_model.roads.has(road):
			road_seed = int(the_model.roads[road].get("seed", road_seed))
		var own := RandomNumberGenerator.new()
		own.seed = hash(Vector3i(road_seed, CityModel.SALT_DRESSING, int(lamp.get("slot", 0))))
		_ctx.rng = own
		# Boden-Oberkante am Mast: auf dem Gehweg 0,1 über dem (angeglichenen) Gelände (GroundIndex über Terrain.ground_at)
		_streets.build_street_light(node, Vector3(p.x, Terrain.ground_at(p.x, p.y), p.y))
	_ctx.rng = city_rng
	for v: Vector2 in group["vents"]:
		SteamVent.build(node, Vector3(v.x, Terrain.ground_at(v.x, v.y), v.y), _ctx.materials)
	return node


static func _drop(node: Variant) -> void:
	if node == null or not is_instance_valid(node) or not (node is Node):
		return
	var n := node as Node
	var parent := n.get_parent()
	if parent != null:
		parent.remove_child(n)
	n.queue_free()
