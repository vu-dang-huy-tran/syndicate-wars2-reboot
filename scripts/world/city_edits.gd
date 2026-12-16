extends RefCounted
## city_edits.gd – EINGRIFFE DES MISSIONSEDITORS IN DIE STADT. Die Stadt bleibt prozedural (city_builder.gd), eine
## Mission legt nur Änderungen darüber (mission_data.gd, Abschnitt "city"):
##   blocks   {"gx,gz": {archetype, type, height, district, small}}   Bebauung und Viertel eines Blocks vorgeben
##            (z. B. Hochhaus mit 90 m; {"archetype": "solitaer", "type": "cyberlab"} = CYBER LAB, das große zweigeschossige
##            Labor – so legt free_roam.json eins neben den Startplatz; district malt den Block einem Viertel aus districts.gd
##            zu; small macht den ersten Laden des Blocks zu diesem Straßentyp – nur JSON, siehe block_builder._small_plan;
##            sky_projector false nimmt dem Startplatz sein Himmels-Hologramm – nur JSON, free_roam.json auf Block 0,0)
##   props    [{id, kind, pos, yaw}]                  Laternen, Kisten, Bänke, Automaten … zusätzlich aufstellen
##   removed  [{kind, pos}]                            gewürfelte Straßenmöbel an dieser Stelle weglassen
##   objects  [{id, asset, pos, yaw, scale}]           Objekte aus dem Original-Spiel (swars_objects.gd),
##            dazu je Objekt indestructible (bool) und physics ("auto" | "loose" | "static" | "walkable")
##
## Dieselben Bauaufrufe nutzt der Editor, um ein gesetztes Stück sofort zu zeigen – im Spiel entsteht es beim
## Stadtbau, VOR dem Backen der Navigation (Kollision wird umlaufen) und vor dem Anmelden der Props
## (umwerfen, zerschießen). Entfernt wird im Spiel ebenfalls vor beidem, im Editor wird nur versteckt.
##
## ORIGINAL-OBJEKTE IM SPIEL (physical = true, gesetzt über city_builder.physical_objects von main.gd): Jedes
## Objekt wird nach seiner Klasse gebaut (swars_object_physics.gd) – lose Kisten als schlafende Starrkörper,
## Zäune/Absperrungen als Props (props.gd), große Formen als Strukturen (destruction.gd), Brücken/Rampen/Treppen
## mit exakter Lauffläche und EIGENER Navigation (city_navigation.add_deck), unter der man auch durchläuft. Die
## Klasse und alles, was destruction.gd und props.gd brauchen, steht als Meta "swo" an der Wurzel (Gruppe
## "swars_objects"). Der Editor baut weiter den einfachen Weg (physical = false, build_object).
## Seit dem Rework 2026-10-28 (swars_object_enterable.gd): Häuser und Türme aus dem Original werden BEGEHBAR wie Stadthäuser (Kern
## bei building_interiors, Tür vorn, Etagen, Aufzug; am Objekt "enterable": false schaltet ab), und flache Original-Dächer tragen
## die Dachaufbauten der Stadthäuser.
##
## BEWEGLICHE OBJEKTE (dynamic, MissionData.dynamic_objects – erscheinen erst per Skript, werden bewegt oder entfernt):
## Ihre feste Form backt KEIN Loch in die Navigation, sondern bekommt einen schaltbaren Durchgang (_dynamic_passage,
## city_navigation.add_passage); mission_objects.gd schaltet ihn im Spiel. Ohne solche Objekte ändert sich nichts.
## Dasselbe gilt für Straßenmöbel aus "props" (Kübel, Automat, Litfaßsäule, Bank – _dynamic_prop), die erst per Skript
## erscheinen oder entfernt werden: Ihr Loch bliebe sonst die ganze Mission über als unsichtbare Wand stehen.
##
## UNTERGRUND-DATEN FÜR DEN EDITOR (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): die statischen ug_*-Funktionen
## am Ende dieser Datei. Sie schreiben Keller, versiegelte Eingänge, Tunnel, Brücken und Kellereingänge in BEIDE Stadtarten –
## nur Daten, gebaut wird hier nichts (freie Karte: editor_city_live + CityUnderground.rebuild_live; Rasterstadt: F6).

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const SteamVent = preload("res://scripts/effects/steam_vent.gd")
const LandmarkKit = preload("res://scripts/world/landmarks/landmark_kit.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const SwarsObjectPhysics = preload("res://scripts/data/swars_object_physics.gd")
const SwarsObjectDecks = preload("res://scripts/world/swars_object_decks.gd")
const SwarsObjectEnterable = preload("res://scripts/world/swars_object_enterable.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Untergrund-Daten (ug_*): Ebenen intern <-> öffentlich (lädt nur config.gd)
const Levels = preload("res://scripts/world/levels.gd")

## Aufstellbare Sorten. "groups": Gruppen, in denen die gewürfelten Exemplare stehen (zum Entfernen);
## "clutter": Instanz eines MultiMesh-Felds (street_builder.build_clutter).
const PROP_KINDS := {
	"street_light": {"name": "STREET LIGHT", "groups": ["street_lights"]},
	"crate": {"name": "CRATE", "clutter": true},
	"bin": {"name": "BARREL", "clutter": true},
	"bag": {"name": "TRASH BAG", "clutter": true},
	"bollard": {"name": "BOLLARD", "clutter": true},
	"ad_column": {"name": "AD COLUMN", "groups": ["ad_columns"]},
	"vending": {"name": "VENDING MACHINE", "groups": ["vending_machines"]},
	"planter": {"name": "TREE PLANTER", "groups": ["trees"]},
	"bench": {"name": "BENCH", "props_kind": "bench"},
	"steam_vent": {"name": "STEAM VENT"},
}
const PROP_ORDER := ["street_light", "planter", "bench", "crate", "bin", "bag", "bollard", "ad_column", "vending",
	"steam_vent"]
## So nah muss ein gewürfeltes Stück an der gespeicherten Stelle stehen, um als "dieses" zu gelten
const MATCH_RADIUS := 0.9
const BENCH := Vector3(1.8, 0.45, 0.5)
## Eigener Würfel für alles, was hier gebaut wird (Laternenfarbe, Automatenfarbe …) – aus dem Stadt-Würfel fällt
## kein Zug, die übrige Stadt bleibt gleich
const EDIT_SEED := 9743
## DURCHGANG eines beweglichen Objekts (_passage_polygon): Grundfläche so weit nach außen – die Aussparung reicht
## mindestens SwarsObjectDecks.CARVE_WALL_REACH (0,35 m) über die Wände hinaus, das Polygon liegt damit im Loch und
## seine Kanten nah an dessen Rand (die Karte verbindet sie über EDGE_CONNECTION_MARGIN 1,0) – und so hoch über dem
## Boden wie Zebrastreifen und Fahrbahnnetz (CityNavigation.CROSSWALK_NAV_HEIGHT).
const PASSAGE_GROW := 0.25
const PASSAGE_LIFT := 0.25
## HOCH GESETZTES bewegliches Objekt (Rolltor, Fallgitter über der Straße, _dynamic_passage): So tief senkt es der
## Vorgabe-MOVE OBJECT (offset 0,-3,0 aus mission_data/Editor) – bis Kopfhöhe plus so viel (oder plus eigene Höhe, wie
## "SINK") über dem Boden bekommt es die Grundfläche am Boden als Durchgang, darüber (Dach, Schild hoch oben) nicht.
const DROP_REACH := 3.0
## Meta an der Wurzel eines beweglichen Straßenmöbels (_dynamic_prop): Index seines Durchgangs (wie "swo".passage bei
## Original-Objekten – Straßenmöbel tragen kein "swo", props.gd liest daran die Splitterfarbe ab).
const PASSAGE_META := "nav_passage"

var _ctx: BuildContext
var _streets     # StreetBuilder
var _blocks      # BlockBuilder
## Boden-Oberkante (city_builder.ground_at) – nur mit Gelände gesetzt. Stücke, die in der Mission knapp über dem
## Boden standen, werden darauf gesetzt: Die Mission kann vor einer Geländeänderung gespeichert worden sein.
var ground := Callable()
const GROUND_SNAP := 1.5
## Beim Stadtbau aufgestellte Stücke und Objekte: Missions-id -> Wurzelknoten. Der Editor übernimmt sie, statt sie
## ein zweites Mal zu bauen (sonst stand jedes Stück doppelt da – bei Laternen mit doppeltem Licht).
var built := {}
## Spiel: Original-Objekte physikalisch bauen (Klassen, Props, lose Körper, Laufflächen mit eigener Navigation).
## Der Editor lässt es aus: Er baut, verschiebt und löscht Objekte laufend, ohne Navigation und Zerstörung.
var physical := false
## CityNavigation der Stadt (city_builder setzt sie vor apply) – untypisiert, weil city_navigation.gd dieses
## Skript nicht kennen soll; gebraucht werden sidewalks, streets, add_deck, add_passage und set_deck_alive.
var navigation
## Missions-ids der Objekte, die sich im Spiel ändern (MissionData.dynamic_objects; city_builder.dynamic_objects bzw.
## der Freiform-Bauer setzen sie vor apply). Leer = jedes Objekt wird gebaut wie immer.
var dynamic: Array = []


func _init(ctx: BuildContext, streets, blocks) -> void:
	_ctx = ctx
	_streets = streets
	_blocks = blocks


static func block_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func parse_key(key: String) -> Vector2i:
	var parts := key.split(",")
	if parts.size() != 2:
		return Vector2i(9999, 9999)
	return Vector2i(int(parts[0]), int(parts[1]))


## Blockvorgaben der Mission für block_builder.overrides (Schlüssel "gx,gz" -> Vector2i)
static func block_overrides(city: Dictionary) -> Dictionary:
	var result := {}
	var blocks: Variant = city.get("blocks", {})
	if not (blocks is Dictionary):
		return result
	for key: String in blocks:
		var entry: Variant = blocks[key]
		if entry is Dictionary:
			result[parse_key(key)] = entry
	return result


## Zugemalte Viertel der Mission (Blockvorgabe "district") für Districts.block_overrides
static func district_overrides(city: Dictionary) -> Dictionary:
	var result := {}
	var blocks := block_overrides(city)
	for cell: Vector2i in blocks:
		var entry: Dictionary = blocks[cell]
		var key := String(entry.get("district", ""))
		if key != "":
			result[cell] = key
	return result


static func v3(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO


## Beim Stadtbau: erst entfernen, dann aufstellen. root = Wurzel der Stadt, sidewalks = navigation.sidewalks.
func apply(root: Node3D, sidewalks: Node3D, city: Dictionary) -> void:
	var removed: Array = city.get("removed", []) if city.get("removed") is Array else []
	if not removed.is_empty():
		remove_procedural(root, removed)
	var city_rng := _ctx.rng
	var own := RandomNumberGenerator.new()
	own.seed = hash(Vector3i(EDIT_SEED, Config.CITY_SEED, 0))
	_ctx.rng = own
	var prop_counts := {"dynamic": 0, "passages": 0}
	for entry: Variant in (city.get("props", []) if city.get("props") is Array else []):
		if entry is Dictionary:
			var prop := build_prop(root, sidewalks, String(entry.get("kind", "")), _grounded(v3(entry.get("pos"))),
				deg_to_rad(float(entry.get("yaw", 0.0))))
			if prop != null:
				var prop_id := String(entry.get("id", ""))
				built[prop_id] = prop
				# Erscheint per Skript oder wird entfernt: kein festes Loch, sondern Durchgang (spawn per get wie unten)
				if physical and prop_id != "" and dynamic.has(prop_id):
					_dynamic_prop(prop, sidewalks, prop_id, String(entry.get("spawn", "start")) == "script", prop_counts)
	_ctx.rng = city_rng
	if prop_counts["dynamic"] > 0:
		print("Bewegliche Stücke: %d ohne festes Loch, %d mit schaltbarem Durchgang" % [prop_counts["dynamic"],
			prop_counts["passages"]])
	var objects: Array = city.get("objects", []) if city.get("objects") is Array else []
	if physical:
		_apply_objects(sidewalks, objects)
		return
	for entry: Variant in objects:
		if entry is Dictionary:
			var node := build_object(String(entry.get("asset", "")))
			if node == null:
				continue
			node.position = _grounded(v3(entry.get("pos")))
			node.rotation.y = deg_to_rad(float(entry.get("yaw", 0.0)))
			node.scale = Vector3.ONE * clampf(float(entry.get("scale", 1.0)), 0.05, 20.0)
			sidewalks.add_child(node)
			built[String(entry.get("id", ""))] = node


## Punkt auf den Boden setzen, wenn er in der Mission nahe am (damaligen) Boden stand – Dächer und Etagen bleiben
func _grounded(p: Vector3) -> Vector3:
	if not ground.is_valid():
		return p
	var g := float(ground.call(p.x, p.z))
	if p.y < g + 2.5 or p.y < 1.0:
		p.y = g
	return p


## Original-Objekte: nur ANSCHNAPPEN, wenn sie knapp über (oder unter) dem Boden stehen – anders als Props
## (_grounded, 2,5 m) bleibt ein Objekt, das der Editor höher gestellt hat (Hochstraße, Röhre, Schild an der
## Wand), genau dort, wo er es zeigt. Ohne Gelände bleibt der Punkt, wie er ist.
func _grounded_object(p: Vector3) -> Vector3:
	if not ground.is_valid():
		return p
	var g := float(ground.call(p.x, p.z))
	# bis GROUND_SNAP über dem Boden gilt ebenfalls als „am Boden“: Die Freiform-Karte gleicht das Gelände an Straßen und Häusern
	# an (terrain_conform) – ein auf die ROHE Geländehöhe gesetztes Objekt schwebte dann eine Handbreit bis einen Meter darüber
	# (Relaismast nicht berührbar, Durchspieltest 2026-10-27). Höher gesetzte Stücke (Dächer, Brücken) bleiben, wo sie sind.
	if p.y < g + GROUND_SNAP:
		p.y = g
	return p


## PHYSIKALISCHER BAU aller Original-Objekte der Mission (Spiel). Je Objekt Klasse, Körper, Metas; danach
## gemeinsam Träger, Aussparungen in der Navigation und die eigenen Wege der Laufflächen (_finish_objects).
## Kein _ctx.rng (alles deterministisch), kein duplicate() (SwarsObjects._copy), kein free().
func _apply_objects(sidewalks: Node3D, list: Array) -> void:
	var t0 := Time.get_ticks_msec()
	var placed: Array = []
	var moving := {}
	for id: Variant in dynamic:
		moving[String(id)] = true
	for value: Variant in list:
		if not (value is Dictionary):
			continue
		var obj: Dictionary = value
		var asset := String(obj.get("asset", ""))
		if asset == "" or SwarsObjects.entry(asset).is_empty():
			continue
		var item := _build_physical(sidewalks, obj, placed.size())
		if item.is_empty():
			continue
		var mission_id := String(obj.get("id", ""))
		built[mission_id] = item["node"]
		# Beweglich (Durchgang statt festem Loch) und "erscheint erst per Skript" (Durchgang/Deck anfangs offen bzw.
		# aus). spawn per get: Eine Mission aus dem Editor-Testspiel muss nicht normalisiert sein.
		item["dynamic"] = moving.has(mission_id)
		item["scripted"] = String(obj.get("spawn", "start")) == "script"
		placed.append(item)
	if placed.is_empty():
		return
	var counts := _finish_objects(placed)
	var houses := 0
	for item: Dictionary in placed:
		if (item["swo"] as Dictionary).has("core_id"):
			houses += 1
	print("Original-Objekte: %d gebaut (%d begehbar, %d Gleis, %d lose, %d Props, %d Strukturen, %d Häuser mit Etagen), %d Aussparungen in %d ms"
		% [placed.size(), counts["walkable"], counts["deck"], counts["loose"], counts["prop"], counts["struct"], houses,
		counts["carves"], Time.get_ticks_msec() - t0])


## Ein Objekt bauen, einhängen und beschriften. Liefert den Eintrag für _finish_objects (Aufbau, wie ihn
## SwarsObjectDecks.find_supports erwartet, dazu node, swo, asset, yaw, scale, pos, xform, solid_world) oder {}.
func _build_physical(sidewalks: Node3D, obj: Dictionary, order: int) -> Dictionary:
	var asset := String(obj.get("asset", ""))
	var entry := SwarsObjects.entry(asset)
	var mission_id := String(obj.get("id", ""))
	var pos := _grounded_object(v3(obj.get("pos")))
	var ground_y := Terrain.ground_at(pos.x, pos.z)
	var spec := SwarsObjectPhysics.resolve(entry, obj, {"bottom": pos.y, "ground": ground_y, "on": ""})
	var size: Vector3 = spec["size"]
	var scale := float(spec["scale"])
	var yaw := deg_to_rad(float(obj.get("yaw", 0.0)))
	var physics := String(spec["physics"])
	var node: Node3D
	# BEGEHBARES ORIGINAL-GEBÄUDE (swars_object_enterable.gd): ohne die Katalogquader im Kern – die Wände mit Türlücke und die
	# Etagenböden baut building_interiors an den Kernkörper
	var enter := _ctx.interiors != null and SwarsObjectEnterable.wanted(asset, obj, spec, yaw, dynamic.has(mission_id))
	if physics == "loose":
		var body := SwarsObjects.instantiate_loose(asset, scale)
		if body == null:
			return {}
		# Körperursprung = Quadermitte; am Hang so viel höher, dass die Unterkante nicht im Boden steckt (der Körper
		# schläft – er fällt erst, wenn ihn etwas anstößt)
		var lift := size.y / 2.0 + 0.02
		if Terrain.active:
			var grad := Terrain.sample_grad(pos.x, pos.z)
			lift += Vector2(grad.y, grad.z).length() * maxf(size.x, size.z) * 0.5
		body.position = pos + Vector3.UP * lift
		body.rotation.y = yaw
		node = body
	else:
		# Lauffläche mit eigenen Wegen: zusätzlich LAYER_WALKABLE, damit der Marschklick (main.gd) sie trifft
		var deck_layer := Config.LAYER_BUILDINGS | (Config.LAYER_WALKABLE if physics == "walkable" else 0)
		node = SwarsObjects.instantiate(asset, true, "none" if enter else String(spec["body"]), deck_layer)
		if node == null:
			return {}
		if enter:
			SwarsObjectEnterable.add_outer_collision(node, asset)
		node.position = pos
		node.rotation.y = yaw
		node.scale = Vector3.ONE * scale
	sidewalks.add_child(node)

	var swo := {
		"mission_id": mission_id, "asset": asset, "category": String(entry.get("category", "")),
		"physics": physics, "body": String(spec["body"]), "smash": String(spec["smash"]),
		"route": String(spec["route"]), "kind": String(spec["kind"]), "health": float(spec["health"]),
		"explode": spec["explode"], "glass": bool(spec["glass"]), "screen": bool(spec["screen"]),
		"deck": -1, "on": "", "ground": ground_y, "bottom": pos.y, "top": pos.y + size.y,
		"elevated": bool(spec["elevated"]), "size": size, "colour": spec["colour"],
		"warning": String(spec["warning"]),
	}
	node.set_meta("swo", swo)
	node.add_to_group("swars_objects")
	if enter:
		var core := SwarsObjectEnterable.make(_ctx.interiors, sidewalks, node, asset, mission_id, pos, yaw, scale)
		if core != null:
			swo["core_id"] = core.get_instance_id()   # destruction.gd: Kern mit einstürzen lassen und abmelden
	# DACHAUFBAUTEN wie auf den Stadthäusern (Klimakästen, Wassertank, Lüfter, Schüssel) auf flachen Original-Dächern
	if physics != "loose":
		var buildings: Variant = _blocks.buildings() if _blocks != null and _blocks.has_method("buildings") else null
		var hvac: Material = null
		if buildings != null and (buildings as Object).has_method("_hvac_material"):
			hvac = buildings._hvac_material()
		SwarsObjectEnterable.add_roof_kit(node, asset, scale, buildings, _ctx.materials, hvac)
	match String(spec["route"]):
		"prop":
			# props.gd meldet alles in "props" an; Trefferzylinder und Reichweite aus den echten Maßen
			node.add_to_group("props")
			node.set_meta("kind", String(spec["kind"]))
			node.set_meta("prop_height", maxf(size.y, 0.2))
			node.set_meta("prop_radius", clampf(0.5 * minf(size.x, size.z), 0.1, 0.9))
			node.set_meta("prop_reach", clampf(0.5 * sqrt(size.x * size.x + size.z * size.z), 0.2, 8.0))
			node.set_meta("prop_foot", Vector3.ZERO)
			node.set_meta("prop_health", float(spec["health"]))
		"loose":
			node.add_to_group("props_loose")
			node.set_meta("kind", String(spec["kind"]))
			node.set_meta("swo_size", size)
			if bool(spec["indestructible"]):
				node.set_meta("prop_health", SwarsObjectPhysics.INDESTRUCTIBLE_HEALTH)
	var basis := Basis(Vector3.UP, yaw)
	var item := {
		"node": node, "id": mission_id, "asset": asset, "spec": spec, "swo": swo, "order": order,
		"yaw": yaw, "scale": scale, "pos": pos, "xform": Transform3D(basis.scaled(Vector3.ONE * scale), pos),
		"bottom": pos.y, "top": pos.y + size.y, "centre": pos + Vector3(0.0, size.y / 2.0, 0.0),
		"rect": _footprint(basis, pos, size), "loose": physics == "loose",
		"deck_world": PackedVector3Array(), "solid_world": PackedVector3Array(),
	}
	if physics == "walkable" or physics == "deck":
		# Laufflächen: Beide Körper bleiben beim Backen der Stadt-Navigation unsichtbar (city_navigation.bake) –
		# die Lauffläche bekommt ihre eigene Region, darunter schneiden die Aussparungen
		for body_name: String in ["Collision", "Deck"]:
			var body := node.get_node_or_null(body_name)
			if body != null:
				body.add_to_group(CityNavigation.NAV_EXCLUDE_GROUP)
		var xform: Transform3D = item["xform"]
		item["deck_world"] = SwarsObjectDecks.world_faces(SwarsObjects.deck_faces(asset), xform)
		item["solid_world"] = SwarsObjectDecks.world_faces(SwarsObjects.solid_faces(asset), xform)
	return item


## Waagerechte Hülle der gedrehten Grundfläche (Ursprung = Mitte der Grundfläche)
static func _footprint(basis: Basis, pos: Vector3, size: Vector3) -> Rect2:
	var rect := Rect2(pos.x, pos.z, 0.0, 0.0)
	for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]:
		var w := basis * Vector3(corner.x * size.x / 2.0, 0.0, corner.y * size.z / 2.0)
		rect = rect.expand(Vector2(pos.x + w.x, pos.z + w.z))
	return rect


## Nach dem Bau aller Objekte: Träger (wer auf wem steht), "hängt in der Luft", Aussparungen in der gebackenen
## Stadt-Navigation, Inselschutz und die eigenen Wege der Laufflächen. Liefert die Zählung für die Logzeile.
func _finish_objects(placed: Array) -> Dictionary:
	var counts := {"walkable": 0, "deck": 0, "loose": 0, "prop": 0, "struct": 0, "carves": 0, "dynamic": 0,
		"passages": 0}
	SwarsObjectDecks.find_supports(placed)
	var nav_ok: bool = navigation != null and is_instance_valid(navigation)
	var ground_fn := func(x: float, z: float) -> float: return Terrain.ground_at(x, z)
	var decks: Array = []
	for item: Dictionary in placed:
		var spec: Dictionary = item["spec"]
		var swo: Dictionary = item["swo"]
		var physics := String(spec["physics"])
		swo["on"] = String(spec.get("on", ""))
		spec["elevated"] = String(swo["on"]) == "" \
			and float(item["bottom"]) - float(swo["ground"]) > SwarsObjectPhysics.ELEVATED
		swo["elevated"] = spec["elevated"]
		match physics:
			"walkable", "deck":
				counts[physics] += 1
				decks.append(item)
			"loose":
				counts["loose"] += 1
			_:
				counts["prop" if spec["route"] == "prop" else "struct"] += 1
		if not nav_ok or physics == "loose":
			continue
		var tag := "%s_%s" % [String(item["id"]), String(item["asset"])]
		var size: Vector3 = spec["size"]
		if bool(item.get("dynamic", false)) and physics != "walkable" and physics != "deck":
			_dynamic_passage(item, tag, ground_fn, counts)
			continue
		if physics == "walkable" or physics == "deck":
			# Pfeiler, niedrige Rampenenden und alles unter Kopfhöhe aus Gehweg UND Fahrbahn schneiden – darunter
			# durchlaufen bleibt, wo Platz ist
			var faces: PackedVector3Array = (item["solid_world"] as PackedVector3Array).duplicate()
			faces.append_array(item["deck_world"] as PackedVector3Array)
			var rects := SwarsObjectDecks.carve_rects(faces, Config.WALK_UNDER_CLEARANCE, ground_fn)
			counts["carves"] += SwarsObjectDecks.add_carves(navigation.sidewalks, rects, tag)
			counts["carves"] += SwarsObjectDecks.add_carves(navigation.streets, rects, tag)
		else:
			# Feste Objekte stehen unter sidewalks und werden dort mitgebacken. Die Fahrbahn-Region backt nur ihre
			# eigenen Kinder – ein Objekt auf der Straße wird dort ausgespart (Tore und Schilder auf Stelzen nur an
			# den Stelzen). Auf Blöcken gibt es keine Fahrbahn-Navigation: Diese Zellen fragt carve_rects gar nicht.
			# Ganz auf einem Block (der Normalfall für Häuser): gar nicht erst rastern.
			var body := String(spec["body"])
			if not _inside_block(item["rect"]):
				var coll := SwarsObjectDecks.world_faces(SwarsObjects.collision_faces(String(item["asset"]), body),
					item["xform"])
				var rects := SwarsObjectDecks.carve_rects(coll, Config.WALK_UNDER_CLEARANCE, _street_ground)
				counts["carves"] += SwarsObjectDecks.add_carves(navigation.streets, rects, tag)
			if size.y > SwarsObjectDecks.ISLAND_MIN_HEIGHT:
				var lift := SwarsObjectDecks.ISLAND_LIFT_MESH if body == "mesh" else SwarsObjectDecks.ISLAND_LIFT_BOXES
				SwarsObjectDecks.island_carve(navigation.sidewalks,
					Transform3D(Basis(Vector3.UP, float(item["yaw"])), item["pos"]), size, lift)
				counts["carves"] += 1
	if counts["dynamic"] > 0:
		print("Bewegliche Objekte: %d ohne festes Loch, %d mit schaltbarem Durchgang" % [counts["dynamic"],
			counts["passages"]])
	if not nav_ok or not navigation.has_method("add_deck"):
		return counts
	# Eigene Wege: Es gibt nur Config.NAV_OBJECT_SLOTS abschaltbare Bits – Laufflächen mit Zugang und großer
	# Fläche zuerst, Gleise (ohne eigene Wege, nur zum Nachschlagen) zuletzt. Gleichstand: Reihenfolge der Mission.
	# Unter den Laufflächen zuerst die BEWEGLICHEN (erscheinen/verschwinden per Skript): Nur mit eigenem Bit lässt sich
	# ihr Deck ausblenden. Ohne solche Objekte bleibt die Reihenfolge genau wie bisher.
	for item: Dictionary in decks:
		var routed := String((item["spec"] as Dictionary)["physics"]) == "walkable"
		item["routed"] = routed
		item["feet"] = SwarsObjectDecks.feet(item["deck_world"]) if routed else []
		item["deck_area"] = SwarsObjectDecks.area(item["deck_world"])
	decks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["routed"]) != bool(b["routed"]):
			return bool(a["routed"])
		if bool(a.get("dynamic", false)) != bool(b.get("dynamic", false)):
			return bool(a.get("dynamic", false))
		var fa := not (a["feet"] as Array).is_empty()
		var fb := not (b["feet"] as Array).is_empty()
		if fa != fb:
			return fa
		if float(a["deck_area"]) != float(b["deck_area"]):
			return float(a["deck_area"]) > float(b["deck_area"])
		return int(a["order"]) < int(b["order"]))
	for item: Dictionary in decks:
		var deck_world: PackedVector3Array = item["deck_world"]
		if deck_world.is_empty():
			continue
		var index: int = navigation.add_deck(deck_world, item["solid_world"],
			Transform3D(Basis(Vector3.UP, float(item["yaw"])), item["pos"]), item["feet"], bool(item["routed"]))
		var swo: Dictionary = item["swo"]
		swo["deck"] = index
		# Erscheint erst per Skript: Deck gleich AUS, noch bevor die erste Figur ihre Layer holt (mission_objects.gd
		# blendet das Objekt beim Missionsstart aus und schaltet beides gemeinsam wieder an)
		if bool(item.get("scripted", false)) and navigation.has_method("set_deck_alive"):
			navigation.set_deck_alive(index, false)
	return counts


## BEWEGLICHES ODER ERSCHEINENDES OBJEKT (siehe Kopf) – statt des festen Lochs, das der Gehweg sonst beim Backen um die
## Form zieht:
##   1. Seine Körper bleiben beim Backen unsichtbar (NAV_EXCLUDE_GROUP, wie die der Laufflächen) – auch keine Insel
##      auf der Oberseite, also kein Inselschutz nötig.
##   2. Wo die Form im Laufraum steht, wird Gehweg UND Fahrbahn ausgespart (dieselben Rechtecke wie unter einem Deck).
##   3. In das Loch kommt ein DURCHGANG mit eigenem Objekt-Bit (city_navigation.add_passage): zu, solange das Objekt
##      dort steht; offen, solange es versteckt (spawn "script") oder weggefahren ist – mission_objects.gd schaltet.
##      Sein Index steht in meta "swo".passage.
## RÜCKFALL (kein Objekt-Bit mehr frei, Navigation ohne add_passage): kein Loch und kein Durchgang. Die Wege führen dann
## durch das Objekt, Figuren laufen physikalisch dagegen (der Klemm-Wächter walker._watch_jam hilft weiter) – lieber das
## als ein Tor, das nach dem Öffnen für immer unpassierbar bliebe.
## HOCH GESETZT (Rolltor, Fallgitter über der Straße – die gesetzte Lage sperrt nichts, MOVE OBJECT senkt es in den
## Laufraum): ausgespart wird die auf den Boden geholte Form, der Durchgang beginnt OFFEN. mission_objects._pose_clear
## schließt ihn, sobald das Objekt in den Laufraum fährt (dieselbe Grundfläche, nur tiefer), und öffnet ihn, wenn es
## wieder hochfährt. Nur bis Kopfhöhe + DROP_REACH (bzw. + eigene Höhe) und nicht auf einem anderen Objekt; höher
## (Schild auf dem Dach) gibt es nichts zu sperren und auch kein Bit. Seitlich verschobene oder gedrehte Ziellagen kennt
## der Stadtbau nicht (die Regeln stehen außerhalb von "city") – dort bleibt nur die gesetzte Grundfläche.
func _dynamic_passage(item: Dictionary, tag: String, ground_fn: Callable, counts: Dictionary) -> void:
	var node: Node3D = item["node"]
	for body_name: String in ["Collision", "Deck"]:
		var body := node.get_node_or_null(body_name)
		if body != null:
			body.add_to_group(CityNavigation.NAV_EXCLUDE_GROUP)
	counts["dynamic"] += 1
	var spec: Dictionary = item["spec"]
	var coll := SwarsObjectDecks.world_faces(SwarsObjects.collision_faces(String(item["asset"]), String(spec["body"])),
		item["xform"])
	var rects := SwarsObjectDecks.carve_rects(coll, Config.WALK_UNDER_CLEARANCE, ground_fn)
	var open := bool(item.get("scripted", false))
	if rects.is_empty() and not coll.is_empty():
		var swo: Dictionary = item["swo"]
		var lift := float(item["bottom"]) - float(swo["ground"])
		var size: Vector3 = spec["size"]
		if lift > Config.WALK_UNDER_CLEARANCE and lift <= Config.WALK_UNDER_CLEARANCE + maxf(DROP_REACH, size.y + 0.2) \
				and String(swo["on"]) == "":
			rects = SwarsObjectDecks.carve_rects(SwarsObjectDecks.world_faces(coll,
				Transform3D(Basis.IDENTITY, Vector3(0.0, -lift, 0.0))), Config.WALK_UNDER_CLEARANCE, ground_fn)
			open = true   # oben ist der Weg frei
	if rects.is_empty() or not navigation.has_method("add_passage"):
		return
	var index: int = navigation.add_passage(_passage_polygon(item), open)
	if index < 0:
		return   # Rückfall (siehe oben) – add_passage hat schon gewarnt
	(item["swo"] as Dictionary)["passage"] = index
	counts["passages"] += 1
	counts["carves"] += SwarsObjectDecks.add_carves(navigation.sidewalks, rects, tag)
	counts["carves"] += SwarsObjectDecks.add_carves(navigation.streets, rects, tag)


## Polygon des Durchgangs: die gedrehte Grundfläche (Ursprung = Mitte der Grundfläche) um PASSAGE_GROW größer, jede Ecke
## PASSAGE_LIFT über dem Boden an ihrer Stelle (Gehweg, Fahrbahn, Hang).
static func _passage_polygon(item: Dictionary) -> PackedVector3Array:
	var size: Vector3 = (item["spec"] as Dictionary)["size"]
	var pos: Vector3 = item["pos"]
	var basis := Basis(Vector3.UP, float(item["yaw"]))
	var hx := size.x / 2.0 + PASSAGE_GROW
	var hz := size.z / 2.0 + PASSAGE_GROW
	var out := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]:
		var w := pos + basis * Vector3(corner.x * hx, 0.0, corner.y * hz)
		w.y = Terrain.ground_at(w.x, w.z) + PASSAGE_LIFT
		out.append(w)
	return out


## BEWEGLICHES STRASSENMÖBEL (city.props mit spawn "script" oder von SPAWN/REMOVE genannt) – wie _dynamic_passage:
##   1. Körper, die der Gehweg mitbackt (StaticBody3D auf GROUND/BUILDINGS unter sidewalks), in NAV_EXCLUDE_GROUP; das
##      Stanz-Hindernis der Bank (LandmarkKit._carve) backt nicht mehr mit.
##   2. Ihre Kollisionsformen (als Quader) aus Gehweg und Fahrbahn aussparen, wo sie im Laufraum stehen.
##   3. Durchgang über die Grundfläche (Kasten aller Formen im Drehrahmen des Stücks), offen bei spawn "script". Index in
##      meta PASSAGE_META – mission_objects.gd schaltet ihn wie den eines Original-Objekts.
## Laternen (ohne Kollision), loser Müll (LAYER_LOOSE) und Gullis (unter der Stadtwurzel) backen kein Loch: nichts zu tun,
## kein Bit. RÜCKFALL wie dort (kein Bit frei): ausgeblendet, ohne Loch und ohne Durchgang – man läuft physikalisch dagegen.
func _dynamic_prop(root: Node3D, sidewalks: Node3D, id: String, scripted: bool, counts: Dictionary) -> void:
	if navigation == null or not is_instance_valid(navigation) or not sidewalks.is_ancestor_of(root):
		return
	var nodes: Array[Node] = root.find_children("*", "", true, false)   # owned = false: Stadtbau ohne Besitzer
	nodes.append(root)
	var to_root := _relative(root, sidewalks).affine_inverse()
	var faces := PackedVector3Array()
	var box := AABB()
	var baked := false
	for node: Node in nodes:
		var obstacle := node as NavigationObstacle3D
		if obstacle != null and obstacle.affect_navigation_mesh:
			obstacle.affect_navigation_mesh = false
			baked = true
			continue
		var body := node as StaticBody3D
		if body == null or (body.collision_layer & (Config.LAYER_GROUND | Config.LAYER_BUILDINGS)) == 0:
			continue
		body.add_to_group(CityNavigation.NAV_EXCLUDE_GROUP)
		baked = true
		var body_xf := _relative(body, sidewalks)
		for child: Node in body.get_children():
			var shape_node := child as CollisionShape3D
			if shape_node == null or shape_node.disabled or shape_node.shape == null:
				continue
			var local := _shape_box(shape_node.shape)
			if local.size == Vector3.ZERO:
				continue
			var xf := body_xf * shape_node.transform
			var c := local.get_center()
			faces.append_array(SwarsObjectDecks.world_faces(
				SwarsObjects.box_triangles([[c.x, c.y, c.z, local.size.x, local.size.y, local.size.z]]), xf))
			var in_root := (to_root * xf) * local
			box = in_root if box.size == Vector3.ZERO else box.merge(in_root)
	if not baked:
		return
	counts["dynamic"] += 1
	if faces.is_empty() or not navigation.has_method("add_passage"):
		return
	var ground_fn := func(x: float, z: float) -> float: return Terrain.ground_at(x, z)
	var rects := SwarsObjectDecks.carve_rects(faces, Config.WALK_UNDER_CLEARANCE, ground_fn)
	if rects.is_empty():
		return
	var root_xf := _relative(root, sidewalks)
	var centre := box.get_center()
	var item := {"spec": {"size": box.size}, "pos": root_xf * Vector3(centre.x, box.position.y, centre.z),
		"yaw": root_xf.basis.orthonormalized().get_euler().y}
	var index: int = navigation.add_passage(_passage_polygon(item), scripted)
	if index < 0:
		return   # Rückfall – add_passage hat schon gewarnt
	root.set_meta(PASSAGE_META, index)
	counts["passages"] += 1
	var tag := "prop_%s" % id
	SwarsObjectDecks.add_carves(navigation.sidewalks, rects, tag)
	SwarsObjectDecks.add_carves(navigation.streets, rects, tag)


## Lage eines Knotens relativ zu top über die Kette der lokalen Lagen (der Stadtbau hängt evtl. noch nicht im Baum).
static func _relative(node: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n := node
	while n != null and n != top:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Kasten einer Kollisionsform in ihrem eigenen Rahmen (Zylinder als umschließender Quader); Größe 0 = unbekannt.
static func _shape_box(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var size: Vector3 = (shape as BoxShape3D).size
		return AABB(-size / 2.0, size)
	if shape is CylinderShape3D:
		var cyl := shape as CylinderShape3D
		return AABB(Vector3(-cyl.radius, -cyl.height / 2.0, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height,
			cyl.radius * 2.0))
	var debug := shape.get_debug_mesh()
	return debug.get_aabb() if debug != null else AABB()


## Boden für die Fahrbahn-Aussparungen: NAN auf einem Block (dort gibt es keine Fahrbahn-Navigation, die
## Bürgersteig-Platte ist schon ausgestanzt), sonst Terrain.ground_at.
static func _street_ground(x: float, z: float) -> float:
	var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	if absf(x - bx) <= half and absf(z - bz) <= half:
		return NAN
	return Terrain.ground_at(x, z)


## Liegt die Grundfläche (waagerechte Hülle) ganz auf EINEM Block?
static func _inside_block(rect: Rect2) -> bool:
	var c := rect.get_center()
	var bx := roundf(c.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(c.y / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	return rect.position.x >= bx - half and rect.end.x <= bx + half and rect.position.y >= bz - half \
		and rect.end.y <= bz + half


## Ein Stück aufstellen. pos = Bodenpunkt (Fuß), yaw in Radiant. Liefert den Wurzelknoten (oder null).
func build_prop(root: Node3D, sidewalks: Node3D, kind: String, pos: Vector3, yaw: float) -> Node3D:
	var spec: Dictionary = PROP_KINDS.get(kind, {})
	if spec.is_empty():
		return null
	if bool(spec.get("clutter", false)):
		return _streets.build_clutter_at(root, sidewalks, kind, pos, yaw)
	var before := sidewalks.get_child_count()
	var root_before := root.get_child_count()
	match kind:
		"street_light":
			_streets.build_street_light(root, pos, false)   # von Hand gesetzt: brennt immer
			return root.get_child(root.get_child_count() - 1) if root.get_child_count() > root_before else null
		"ad_column":
			_blocks.ads().ad_column(sidewalks, pos)
		"vending":
			_blocks.ads().vending_machine(sidewalks, pos, Vector3(sin(yaw), 0.0, cos(yaw)))
		"planter":
			_blocks._planter(sidewalks, pos, _ctx.pick_neon())
		"bench":
			var body := LandmarkKit.solid_box(sidewalks, "EditorBench", pos, BENCH,
				_ctx.materials.make(Color(0.36, 0.3, 0.24), 0.8, 0.1))
			body.rotation.y = yaw
			LandmarkKit.tag_prop_centered(body, "bench", BENCH.y)
			return body
		"steam_vent":
			var holder := Node3D.new()
			holder.name = "EditorSteamVent"
			root.add_child(holder)
			SteamVent.build(holder, pos, _ctx.materials)
			return holder
	if sidewalks.get_child_count() > before:
		return sidewalks.get_child(sidewalks.get_child_count() - 1)
	return null


## Objekt aus dem Original-Spiel (swars_objects.gd, aufgewertete Fassung) – null, wenn es die Kennung nicht gibt
## (etwa im exportierten Spiel ohne den Ordner assets/swars_objects neben der exe).
static func build_object(asset: String) -> Node3D:
	if asset == "" or SwarsObjects.entry(asset).is_empty():
		return null
	return SwarsObjects.instantiate(asset)


## Für den Editor: dasselbe Objekt mit DERSELBEN Körperart wie im Spiel (Zäune als Dreiecksnetz, Brücken mit
## exakter Lauffläche; lose Kisten als Quader, weil sie im Editor stillstehen sollen). Ohne Navigation, ohne
## Aussparungen, ohne Metas außer "swars_object". null bei unbekannter Kennung.
static func build_object_for(obj: Dictionary) -> Node3D:
	var asset := String(obj.get("asset", ""))
	var entry := SwarsObjects.entry(asset) if asset != "" else {}
	if entry.is_empty():
		return null
	var spec := SwarsObjectPhysics.resolve(entry, obj)
	var body := String(spec["body"])
	if body == "loose":
		body = "boxes"
	var deck_layer := Config.LAYER_BUILDINGS | (Config.LAYER_WALKABLE if spec["physics"] == "walkable" else 0)
	return SwarsObjects.instantiate(asset, true, body, deck_layer)


## Für den Editor: Lage, Drehung und Maßstab eines Missionseintrags genau so setzen, wie er gespeichert ist
## (kein Anschnappen – das macht nur das Spiel beim Stadtbau, siehe _grounded_object).
static func place_object(node: Node3D, obj: Dictionary) -> void:
	if node == null:
		return
	if node.is_inside_tree():
		node.global_position = v3(obj.get("pos"))
	else:
		node.position = v3(obj.get("pos"))
	node.rotation = Vector3(0.0, deg_to_rad(float(obj.get("yaw", 0.0))), 0.0)
	node.scale = Vector3.ONE * clampf(float(obj.get("scale", 1.0)), SwarsObjectPhysics.SCALE_MIN,
		SwarsObjectPhysics.SCALE_MAX)


## Gewürfelte Straßenmöbel entfernen (Spiel: vor Navigation und Props). Clutter-Felder werden neu gepackt.
func remove_procedural(root: Node3D, removed: Array) -> void:
	var tree := root.get_tree()
	if tree == null:
		return
	var fields := {}   # MultiMeshInstance3D -> Array[int] (zu streichende Instanzen)
	for entry: Variant in removed:
		if not (entry is Dictionary):
			continue
		var kind := String(entry.get("kind", ""))
		var pos := v3(entry.get("pos"))
		var found := find_procedural(tree, kind, pos)
		if found.is_empty():
			continue
		if found.has("field"):
			var field: MultiMeshInstance3D = found["field"]
			if not fields.has(field):
				fields[field] = []
			(fields[field] as Array).append(int(found["index"]))
		else:
			var node: Node = found["node"]
			node.remove_from_group("props")
			for group: String in ["street_lights", "ad_columns", "vending_machines", "trees"]:
				node.remove_from_group(group)
			var parent := node.get_parent()
			if parent != null:
				parent.remove_child(node)
			node.queue_free()   # NIE free() während des Stadtbaus (siehe big-city-performance)
	for field: MultiMeshInstance3D in fields.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		_repack(field, fields[field])


## Ein gewürfeltes Stück dieser Sorte nahe pos: {"node": Node3D} oder {"field": MultiMeshInstance3D, "index": int}
## oder {}. Für Clutter zählt die Lage des Kollisionsquaders (headless liefert das MultiMesh nur Einheitsmatrizen).
static func find_procedural(tree: SceneTree, kind: String, pos: Vector3, radius := MATCH_RADIUS) -> Dictionary:
	var spec: Dictionary = PROP_KINDS.get(kind, {})
	var best := {}
	var best_d := radius
	if bool(spec.get("clutter", false)):
		for node in tree.get_nodes_in_group("clutter"):
			var field := node as MultiMeshInstance3D
			if field == null or field.multimesh == null or String(field.get_meta("kind", "")) != kind:
				continue
			var collisions: Array = field.get_meta("collisions", [])
			for i in field.multimesh.instance_count:
				var at: Vector3
				if i < collisions.size() and collisions[i] is Node3D and is_instance_valid(collisions[i]):
					at = (collisions[i] as Node3D).global_position
				else:
					at = field.global_transform * field.multimesh.get_instance_transform(i).origin
				var d := Vector2(at.x - pos.x, at.z - pos.z).length()
				if d < best_d and absf(at.y - pos.y) < 2.5:
					best_d = d
					best = {"field": field, "index": i}
		return best
	var nodes: Array = []
	for group: String in spec.get("groups", []):
		nodes.append_array(tree.get_nodes_in_group(group))
	if spec.has("props_kind"):
		for node in tree.get_nodes_in_group("props"):
			if String(node.get_meta("kind", "")) == String(spec["props_kind"]):
				nodes.append(node)
	for node: Variant in nodes:
		var n := node as Node3D
		if n == null or not n.is_inside_tree():
			continue
		var at := n.global_position
		var d := Vector2(at.x - pos.x, at.z - pos.z).length()
		if d < best_d and absf(at.y - pos.y) < 3.0:
			best_d = d
			best = {"node": n}
	return best


## Feld ohne die gestrichenen Instanzen neu packen (Transformationen und Kollisionen bleiben gepaart).
static func _repack(field: MultiMeshInstance3D, drop: Array) -> void:
	var mm := field.multimesh
	var collisions: Array = field.get_meta("collisions", [])
	var keep_xforms: Array[Transform3D] = []
	var keep_collisions: Array = []
	for i in mm.instance_count:
		var collision: Variant = collisions[i] if i < collisions.size() else null
		if drop.has(i):
			if collision is Node and is_instance_valid(collision):
				(collision as Node).queue_free()
			continue
		keep_xforms.append(mm.get_instance_transform(i))
		keep_collisions.append(collision)
	mm.instance_count = keep_xforms.size()
	for i in keep_xforms.size():
		mm.set_instance_transform(i, keep_xforms[i])
	field.set_meta("collisions", keep_collisions)


## Gefundenes Stück im Editor nur verstecken (die Laternen gehören dem Lichtverwalter, nichts freigeben).
## Liefert die alte Lage der Instanz (Clutter) für show_found – sonst Transform3D().
static func hide_found(found: Dictionary) -> Transform3D:
	if found.has("field"):
		var field: MultiMeshInstance3D = found["field"]
		var i := int(found["index"])
		var xform := field.multimesh.get_instance_transform(i)
		field.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), xform.origin - Vector3(0, 50, 0)))
		return xform
	if found.has("node"):
		(found["node"] as Node3D).visible = false
	return Transform3D()


## Gegenstück zu hide_found (Rückgängig im Editor)
static func show_found(found: Dictionary, xform: Transform3D) -> void:
	if found.has("field"):
		var field: MultiMeshInstance3D = found["field"]
		if is_instance_valid(field):
			field.multimesh.set_instance_transform(int(found["index"]), xform)
	elif found.has("node") and is_instance_valid(found["node"]):
		(found["node"] as Node3D).visible = true


# ==============================================================================
#  UNTERGRUND-DATEN FÜR DEN EDITOR (Etappe 4)
# ==============================================================================
# EINE Schnittstelle für beide Stadtarten. target ist
#   - das CityModel der freien Karte (city_live.model – nur INNERHALB von editor.city_edit(label, func(model): …) aufrufen,
#     dann gibt es genau einen Rückgängig-Schritt und den Live-Abgleich), oder
#   - der Missionsabschnitt city (data["city"], Dictionary) der Rasterstadt: Rückgängig-Schnappschuss vorher selbst, gebaut
#     wird mit F6 wie jede Rasterstadt-Änderung.
# house: freie Karte die Haus-Kennung (String); Rasterstadt die Grundrissmitte – Vector2/Vector3, [x, z] oder "x,z" (wird zu
#   "x,z" auf 0,1 m wie UndergroundPlan.house_key; der Planer findet das Haus im Umkreis von 1 m).
# EBENEN: im Speicher INTERN (Levels: B1 = 28, B2 = 29, G = 0, Etage n = n) – so hält der Editor sie nach MissionData.normalize;
#   save_file schreibt -1/-2. Wer öffentliche Werte übergibt, bekommt sie umgerechnet (Levels.from_public ist idempotent).
# Seiten (sealed): 0 = +Z, 1 = +X, 2 = −Z, 3 = −X – freie Karte LOKAL wie door.side (dreht mit yaw), Rasterstadt im Rahmen des
#   Körpers (= Welt). Kennungen: freie Karte model.new_id() (vierstellig hex), Rasterstadt T001 / S001 / E001 je Art.
# Automatik der Rasterstadt: Kennungen auto_tunnel_… / auto_bridge_… / auto_entrance_… streicht ug_remove über removed[].

const UG_KINDS := ["tunnels", "bridges", "entrances"]
const UG_PREFIX := {"tunnels": "T", "bridges": "S", "entrances": "E"}
const UG_SEALED_ALL := "all"


## Freie Karte (CityModel) oder Rasterstadt (Dictionary)?
static func ug_is_freeform(target: Variant) -> bool:
	return target is Object and (target as Object).has_method("update_house")


## Grundrissmitte -> "x,z" (0,1 m, ohne "-0.0") – Schlüssel von city.underground.houses/sealed und Haus-Ende der Rasterstadt
static func ug_house_key(at: Variant) -> String:
	var v := Vector2.INF
	if at is Vector3:
		v = Vector2((at as Vector3).x, (at as Vector3).z)
	elif at is Vector2:
		v = at
	elif at is Array and (at as Array).size() >= 2:
		v = Vector2(float(at[0]), float(at[(at as Array).size() - 1]))
	elif at is String or at is StringName:
		var parts := str(at).split(",")
		if parts.size() == 2 and parts[0].strip_edges().is_valid_float() and parts[1].strip_edges().is_valid_float():
			v = Vector2(parts[0].strip_edges().to_float(), parts[1].strip_edges().to_float())
	if v == Vector2.INF:
		return str(at)
	return "%.1f,%.1f" % [snappedf(v.x, 0.1) + 0.0, snappedf(v.y, 0.1) + 0.0]


## Ende eines Durchgangs {house, level} (level intern); house wie oben
static func ug_end(target: Variant, house: Variant, level: int) -> Dictionary:
	return {"house": _ug_house_ref(target, house), "level": Levels.from_public(level)}


## Abschnitt city.underground der Rasterstadt (wird angelegt bzw. aufgefüllt wie MissionData.new_underground)
static func ug_section(city: Dictionary) -> Dictionary:
	if not (city.get("underground") is Dictionary):
		city["underground"] = {"auto": true, "houses": {}, "sealed": {}, "tunnels": [], "bridges": [], "entrances": [],
			"removed": []}
	var ug: Dictionary = city["underground"]
	for key: String in ["houses", "sealed"]:
		if not (ug.get(key) is Dictionary):
			ug[key] = {}
	for key: String in ["tunnels", "bridges", "entrances", "removed"]:
		if not (ug.get(key) is Array):
			ug[key] = []
	return ug


## Automatik der Rasterstadt (Keller nach Bautyp, Tunnel, Brücken, Kiosks, Tresore) an/aus. Freie Karte: immer false – dort ist
## AUTO-FILL der Weg (UndergroundPlan.autofill + ug_apply_autofill).
static func ug_auto(target: Variant) -> bool:
	if ug_is_freeform(target):
		return false
	var ug: Variant = (target as Dictionary).get("underground")
	return bool((ug as Dictionary).get("auto", true)) if ug is Dictionary else true


static func ug_set_auto(target: Variant, on: bool) -> void:
	if not ug_is_freeform(target):
		ug_section(target)["auto"] = on


# ------------------------------------------------------------------------------
#  Keller und versiegelte Eingänge eines Hauses
# ------------------------------------------------------------------------------

## Kellerzahl laut Daten: 0..2, -1 = AUTO (keine Vorgabe)
static func ug_basement(target: Variant, house: Variant) -> int:
	if ug_is_freeform(target):
		var h: Variant = _ug_model_house(target, house)
		var n: Variant = (h as Dictionary).get("basement") if h is Dictionary else null
		return clampi(int(n), 0, Levels.MAX_BASEMENTS) if (n is int or n is float) else -1
	var houses: Dictionary = ug_section(target)["houses"]
	var key := ug_house_key(house)
	return clampi(int(houses[key]), 0, Levels.MAX_BASEMENTS) if houses.has(key) else -1


## Kellerzahl setzen: 0..2, n < 0 = zurück auf AUTO
static func ug_set_basement(target: Variant, house: Variant, n: int) -> void:
	if ug_is_freeform(target):
		var value: Variant = clampi(n, 0, Levels.MAX_BASEMENTS) if n >= 0 else null
		(target as Object).call("update_house", str(house), {"basement": value})
		return
	var houses: Dictionary = ug_section(target)["houses"]
	var key := ug_house_key(house)
	if n < 0:
		houses.erase(key)
	else:
		houses[key] = clampi(n, 0, Levels.MAX_BASEMENTS)


## Versiegelte Seiten laut Daten: "all" | [Seiten] ([] = offen). Rasterstadt: null = keine Vorgabe (die Tresor-Automatik
## entscheidet – UndergroundPlan.is_auto_sealed sagt, wie sie es beim letzten Bau tat).
static func ug_sealed(target: Variant, house: Variant) -> Variant:
	if ug_is_freeform(target):
		var h: Variant = _ug_model_house(target, house)
		var raw: Variant = (h as Dictionary).get("sealed") if h is Dictionary else null
		var v: Variant = _ug_sides(raw)
		return v if v != null else []
	var sealed: Dictionary = ug_section(target)["sealed"]
	var key := ug_house_key(house)
	return _ug_sides(sealed[key]) if sealed.has(key) else null


## Versiegelte Seiten setzen: "all" | [Seiten] | [] (offen). Rasterstadt: [] überstimmt die Automatik („offen“), null nimmt
## die Vorgabe weg (Automatik). Freie Karte: [] und null heißen beide offen (Feld weg).
static func ug_set_sealed(target: Variant, house: Variant, value: Variant) -> void:
	var clean: Variant = _ug_sides(value) if value != null else null
	if ug_is_freeform(target):
		var field: Variant = clean
		if clean is Array and (clean as Array).is_empty():
			field = null
		(target as Object).call("update_house", str(house), {"sealed": field})
		return
	var sealed: Dictionary = ug_section(target)["sealed"]
	var key := ug_house_key(house)
	if clean == null:
		sealed.erase(key)
	else:
		sealed[key] = clean


## Eine Seite (0..3) auf/zu. sides_of_house = die Seiten, die das Haus überhaupt als Eingang hat: Wer aus "all" eine Seite
## öffnet, behält die übrigen zu; sind alle zu, wird daraus "all". Ergebnis: der neue Wert wie ug_sealed.
static func ug_toggle_side(target: Variant, house: Variant, side: int, sides_of_house: Array = [0, 1, 2, 3]) -> Variant:
	var now: Variant = ug_sealed(target, house)
	var closed: Array = []
	if now is String:
		for h: Variant in sides_of_house:
			closed.append(posmod(int(h), 4))
	elif now is Array:
		closed = (now as Array).duplicate()
	var s := posmod(side, 4)
	if closed.has(s):
		closed.erase(s)
	else:
		closed.append(s)
	var all_closed := not sides_of_house.is_empty()
	for h: Variant in sides_of_house:
		if not closed.has(posmod(int(h), 4)):
			all_closed = false
	ug_set_sealed(target, house, UG_SEALED_ALL if all_closed else closed)
	return ug_sealed(target, house)


# ------------------------------------------------------------------------------
#  Tunnel, Brücken, Kellereingänge
# ------------------------------------------------------------------------------

## Die Liste einer Art (tunnels | bridges | entrances) – die echte Liste; ändern nur über ug_*.
static func ug_list(target: Variant, kind: String) -> Array:
	if not UG_KINDS.has(kind):
		return []
	if ug_is_freeform(target):
		var extra: Variant = (target as Object).get("extra")
		if not (extra is Dictionary):
			return []
		if not ((extra as Dictionary).get(kind) is Array):
			(extra as Dictionary)[kind] = []
		return (extra as Dictionary)[kind]
	return ug_section(target)[kind]


## Eintrag mit der Kennung id: {"kind", "index", "entry"} oder {}
static func ug_find(target: Variant, id: String) -> Dictionary:
	for kind: String in UG_KINDS:
		var list := ug_list(target, kind)
		for i in list.size():
			if list[i] is Dictionary and str((list[i] as Dictionary).get("id", "")) == id:
				return {"kind": kind, "index": i, "entry": list[i]}
	return {}


## Tunnel anlegen: a/b = ug_end(...) bzw. {"house", "level"}; b darf {"entrance": Kiosk-Kennung} sein (Platzkiosk). pts = Weg
## [[x, z] …] / PackedVector2Array / PackedVector3Array (erster und letzter Punkt an den Fassaden; leer = gerade zwischen den
## Fassaden). width <= 0 / style "" = Vorgabe des Planers. Ergebnis: die neue Kennung.
static func ug_add_tunnel(target: Variant, a: Dictionary, b: Dictionary, pts: Variant = [], width := 0.0,
		style := "") -> String:
	var entry := {"a": _ug_clean_end(target, a), "b": _ug_clean_end(target, b), "pts": _ug_points(pts)}
	if width > 0.0:
		entry["width"] = snappedf(width, 0.01)
	if style != "":
		entry["style"] = style
	return _ug_add(target, "tunnels", entry)


## Brücke anlegen (Ebenen ab Config.BRIDGE_MIN_LEVEL, nie das Dach; pts = zwei Punkte an den Fassaden). sign "" = Planer.
static func ug_add_bridge(target: Variant, a: Dictionary, b: Dictionary, pts: Variant = [], width := 0.0, style := "",
		sign := "") -> String:
	var entry := {"a": _ug_clean_end(target, a), "b": _ug_clean_end(target, b), "pts": _ug_points(pts)}
	if width > 0.0:
		entry["width"] = snappedf(width, 0.01)
	if style != "":
		entry["style"] = style
	if sign != "":
		entry["sign"] = sign
	return _ug_add(target, "bridges", entry)


## Kellereingang anlegen: kind "cellar" (to = {"house", "level"} – B1/B2 des Hauses) oder "plaza" (to = {"tunnel": id}; den
## Tunnel mit b = {"entrance": diese Kennung} legt man danach mit ug_add_tunnel an und trägt seine Kennung mit ug_update
## nach). p = TÜRSCHWELLE der Straßentür (Vector2/Vector3/[x, z]); yaw = Türblick wie Basis(UP, yaw), NAN = der Planer richtet
## die Tür aus. sign "" = Vorgabe.
static func ug_add_entrance(target: Variant, kind: String, p: Variant, yaw: float, to: Dictionary, sign := "") -> String:
	var at := _ug_points([p])
	var entry := {"kind": "plaza" if kind == "plaza" else "cellar", "p": at[0] if not at.is_empty() else [0.0, 0.0]}
	if not is_nan(yaw):
		entry["yaw"] = snappedf(yaw, 0.0001)
	entry["to"] = _ug_clean_end(target, to)
	if sign != "":
		entry["sign"] = sign
	return _ug_add(target, "entrances", entry)


## Felder eines Eintrags ändern (pts, width, style, sign, a, b, to, p, yaw – Enden und Punkte werden gesäubert; null löscht
## ein Feld). false = keiner mit dieser Kennung.
static func ug_update(target: Variant, id: String, fields: Dictionary) -> bool:
	var hit := ug_find(target, id)
	if hit.is_empty():
		return false
	var entry: Dictionary = hit["entry"]
	for key: Variant in fields:
		var value: Variant = fields[key]
		match str(key):
			"a", "b", "to":
				entry[key] = _ug_clean_end(target, value)
			"pts":
				entry["pts"] = _ug_points(value)
			"p":
				var at := _ug_points([value])
				if not at.is_empty():
					entry["p"] = at[0]
			"id":
				pass
			_:
				if value == null:
					entry.erase(key)
				else:
					entry[key] = value
	_ug_touch(target)
	return true


## Eintrag entfernen – samt allem, was an ihm hängt (Platzkiosk <-> sein Tunnel). Automatisch erzeugte Elemente der
## Rasterstadt (auto_…) landen in removed[] und entstehen beim nächsten Bau nicht mehr. Ergebnis: alle entfernten Kennungen.
static func ug_remove(target: Variant, id: String) -> Array:
	var gone: Array = []
	_ug_remove_one(target, id, gone)
	_ug_touch(target)
	return gone


## Ein Element der Automatik (removed[]) wieder zulassen. false = stand nicht drin.
static func ug_restore_auto(target: Variant, id: String) -> bool:
	if ug_is_freeform(target):
		return false
	var removed: Array = ug_section(target)["removed"]
	if not removed.has(id):
		return false
	removed.erase(id)
	return true


## Kennungen aller gezeichneten Durchgänge und Eingänge, die an diesem Haus hängen (Tunnel-/Brückenende, Kellerkiosk) – für
## die Warnung „NO WAY IN“ und zum Aufräumen beim Abriss. Die Automatik der Rasterstadt kennt erst der Bau.
static func ug_links_of(target: Variant, house: Variant) -> Array:
	var ref: Variant = _ug_house_ref(target, house)
	var out: Array = []
	for kind: String in UG_KINDS:
		for entry: Variant in ug_list(target, kind):
			if not (entry is Dictionary):
				continue
			for end_key: String in ["a", "b", "to"]:
				var end: Variant = (entry as Dictionary).get(end_key)
				if end is Dictionary and _ug_same_house(target, (end as Dictionary).get("house"), ref):
					out.append(str((entry as Dictionary).get("id", "")))
					break
	return out


## Haus abgerissen bzw. alle Vorgaben eines Hauses verwerfen: alles Gezeichnete, das an ihm hängt, und in der Rasterstadt
## Keller- und Siegel-Vorgabe. Ergebnis: entfernte Kennungen.
static func ug_forget_house(target: Variant, house: Variant) -> Array:
	var gone: Array = []
	for id: Variant in ug_links_of(target, house):
		_ug_remove_one(target, str(id), gone)
	if not ug_is_freeform(target):
		var ug := ug_section(target)
		(ug["houses"] as Dictionary).erase(ug_house_key(house))
		(ug["sealed"] as Dictionary).erase(ug_house_key(house))
	_ug_touch(target)
	return gone


## Hat das Haus LAUT DATEN einen Weg hinein? Eine offene Seite oder ein gezeichneter Tunnel / Brücke / Kellerkiosk. Für die
## Warnung im Editor (NO WAY IN); im Spiel zählt interiors.has_way_in (dort auch die Automatik der Rasterstadt).
static func ug_has_way_in(target: Variant, house: Variant) -> bool:
	if not (ug_sealed(target, house) is String):
		return true
	return not ug_links_of(target, house).is_empty()


## AUTO-FILL (freie Karte): Vorschläge von UndergroundPlan.autofill(model, interiors) übernehmen – Keller in die Häuser, Tunnel
## und Brücken mit neuen Kennungen. In EINEM editor.city_edit aufrufen. Ergebnis: {"houses": Zahl, "tunnels": [Kennungen],
## "bridges": [Kennungen]}
static func ug_apply_autofill(model: Variant, fill: Dictionary) -> Dictionary:
	var out := {"houses": 0, "tunnels": [], "bridges": []}
	if not ug_is_freeform(model):
		return out
	var houses: Variant = fill.get("houses", {})
	if houses is Dictionary:
		for id: Variant in houses:
			ug_set_basement(model, str(id), int((houses as Dictionary)[id]))
			out["houses"] = int(out["houses"]) + 1
	for kind: String in ["tunnels", "bridges"]:
		var list: Variant = fill.get(kind, [])
		for raw: Variant in (list if list is Array else []):
			if not (raw is Dictionary):
				continue
			var d: Dictionary = (raw as Dictionary).duplicate(true)
			d.erase("id")
			d["a"] = _ug_clean_end(model, d.get("a", {}))
			d["b"] = _ug_clean_end(model, d.get("b", {}))
			d["pts"] = _ug_points(d.get("pts", []))
			(out[kind] as Array).append(_ug_add(model, kind, d))
	return out


# ------------------------------------------------------------------------------
#  intern
# ------------------------------------------------------------------------------

static func _ug_add(target: Variant, kind: String, entry: Dictionary) -> String:
	var id := _ug_new_id(target, kind)
	entry["id"] = id
	ug_list(target, kind).append(entry)
	_ug_touch(target)
	return id


static func _ug_new_id(target: Variant, kind: String) -> String:
	if ug_is_freeform(target):
		return str((target as Object).call("new_id"))
	var used := {}
	var ug := ug_section(target)
	for k: String in UG_KINDS:
		for entry: Variant in ug[k]:
			if entry is Dictionary:
				used[str((entry as Dictionary).get("id", ""))] = true
	var prefix: String = UG_PREFIX.get(kind, "U")
	for n in range(1, 10000):
		var id := "%s%03d" % [prefix, n]
		if not used.has(id):
			return id
	return "%s%d" % [prefix, Time.get_ticks_usec()]


static func _ug_remove_one(target: Variant, id: String, gone: Array) -> void:
	if id == "" or gone.has(id):
		return
	var hit := ug_find(target, id)
	if hit.is_empty():
		if not ug_is_freeform(target) and id.begins_with("auto_"):
			var removed: Array = ug_section(target)["removed"]
			if not removed.has(id):
				removed.append(id)
			gone.append(id)
		return
	ug_list(target, str(hit["kind"])).remove_at(int(hit["index"]))
	gone.append(id)
	# Platzkiosk <-> Tunnel: das Gegenstück fällt mit (allein ist es ungültig)
	if str(hit["kind"]) == "entrances":
		for tunnel: Variant in ug_list(target, "tunnels").duplicate():
			if not (tunnel is Dictionary):
				continue
			for end_key: String in ["a", "b"]:
				var end: Variant = (tunnel as Dictionary).get(end_key)
				if end is Dictionary and str((end as Dictionary).get("entrance", "")) == id:
					_ug_remove_one(target, str((tunnel as Dictionary).get("id", "")), gone)
	elif str(hit["kind"]) == "tunnels":
		for entrance: Variant in ug_list(target, "entrances").duplicate():
			if not (entrance is Dictionary):
				continue
			var to: Variant = (entrance as Dictionary).get("to")
			if to is Dictionary and str((to as Dictionary).get("tunnel", "")) == id:
				_ug_remove_one(target, str((entrance as Dictionary).get("id", "")), gone)


## Ende säubern: {house, level} (level intern), {entrance: id} oder {tunnel: id} – sonst {}
static func _ug_clean_end(target: Variant, end: Variant) -> Dictionary:
	if not (end is Dictionary):
		return {}
	var d: Dictionary = end
	if d.has("entrance"):
		return {"entrance": str(d["entrance"])}
	if d.has("tunnel"):
		return {"tunnel": str(d["tunnel"])}
	var out := {"house": _ug_house_ref(target, d.get("house"))}
	var level: Variant = d.get("level")
	if level is int or level is float:
		out["level"] = Levels.from_public(int(level))
	return out


static func _ug_house_ref(target: Variant, house: Variant) -> Variant:
	if ug_is_freeform(target):
		return str(house)
	return ug_house_key(house)


## Dasselbe Haus? Freie Karte: gleiche Kennung; Rasterstadt: Grundrissmitten höchstens 1 m auseinander (Fangradius des Planers)
static func _ug_same_house(target: Variant, a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return false
	if ug_is_freeform(target):
		return str(a) == str(b)
	var pa := ug_house_key(a).split(",")
	var pb := ug_house_key(b).split(",")
	if pa.size() != 2 or pb.size() != 2:
		return false
	return Vector2(pa[0].to_float(), pa[1].to_float()).distance_to(Vector2(pb[0].to_float(), pb[1].to_float())) <= 1.0


static func _ug_model_house(model: Variant, id: Variant) -> Variant:
	var houses: Variant = (model as Object).get("houses")
	return (houses as Dictionary).get(str(id)) if houses is Dictionary else null


## "all" | sortierte Seiten | null (wie MissionData.sealed_sides – eigens hier, damit diese Datei mission_data nicht lädt)
static func _ug_sides(raw: Variant) -> Variant:
	if raw is bool:
		return UG_SEALED_ALL if raw else []
	if raw is String or raw is StringName:
		return UG_SEALED_ALL if str(raw).strip_edges().to_lower() == UG_SEALED_ALL else null
	if not (raw is Array):
		return null
	var sides: Array = []
	for v: Variant in raw:
		if v is int or v is float:
			var side := posmod(int(v), 4)
			if not sides.has(side):
				sides.append(side)
	if sides.size() == 4:
		return UG_SEALED_ALL
	sides.sort()
	return sides


## Punkte als [[x, z] …] auf 0,01 m (JSON-fertig wie city_model); [x, y, z] nimmt x und z
static func _ug_points(raw: Variant) -> Array:
	var out: Array = []
	var list: Array = []
	if raw is PackedVector2Array or raw is PackedVector3Array:
		for p: Variant in raw:
			list.append(p)
	elif raw is Array:
		list = raw
	for p: Variant in list:
		var v := Vector2.INF
		if p is Vector2:
			v = p
		elif p is Vector3:
			v = Vector2((p as Vector3).x, (p as Vector3).z)
		elif p is Array and (p as Array).size() >= 2:
			v = Vector2(float(p[0]), float(p[(p as Array).size() - 1]))
		if v != Vector2.INF:
			out.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01)])
	return out


## Freie Karte: Revision hochzählen (editor_city_live gleicht danach ab); Rasterstadt: nichts
static func _ug_touch(target: Variant) -> void:
	if ug_is_freeform(target) and (target as Object).has_method("touch"):
		(target as Object).call("touch")
