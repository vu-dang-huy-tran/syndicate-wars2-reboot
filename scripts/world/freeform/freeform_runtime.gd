extends RefCounted
## freeform_runtime.gd – Brücke der Laufzeit-Verbraucher (walker, police_patrol, props, crowd_spawner,
## faction_squads, mission_runner, minimap, main) zu den Modulen der FREIEN KARTE (city.base = "freeform").
##
## WARUM load() STATT preload: Die Verbraucher sind Kernteile des Spiels (walker.gd lädt praktisch jede Szene).
## Ein preload auf ground_index.gd & Co. machte sie vom Freiform-Verzeichnis abhängig – fehlt dort eine Datei oder
## parst sie nicht, bräche die RASTERSTADT mit (alle Missionen, freies Spiel). Über diese Brücke bleiben die
## Verbraucher auf der Rasterstadt unverändert lauffähig, und auf einer freien Karte fragen sie die statischen
## "active"-Register der Module (GroundIndex.active, CityModel.active, RoadGeometry.active), die FreeformBuilder
## beim Stadtbau setzt und Session.reset/release_all wieder leert. Dasselbe Skript-Objekt wie beim preload der
## Erbauer: load() liefert die zwischengespeicherte Ressource, die statischen Variablen sind also dieselben.
##
## Kosten: ein Wörterbuchgriff plus ein dynamischer Zugriff auf die statische Variable (gemessen ~0,07 µs). Die
## Aufrufer fragen selten (Psycho-Abprall, Polizeikontrolle alle 0,5 s, Freirücken beim Aufwecken, Aufbau).

const GROUND_INDEX_PATH := "res://scripts/world/freeform/ground_index.gd"
const CITY_MODEL_PATH := "res://scripts/world/freeform/city_model.gd"
const ROAD_GEOMETRY_PATH := "res://scripts/world/freeform/road_geometry.gd"
## Gemalte Flächen der Mission (Gras, Wasser) – nur fürs Spielfeld gelesen (compute_play_field)
const SURFACE_PAINT_PATH := "res://scripts/world/surface_paint.gd"
## Verkehr der freien Karte (Stufe 1b): Spurgraph und der Verkehr darauf (erbt von traffic.gd)
const ROAD_GRAPH_PATH := "res://scripts/vehicles/road_graph.gd"
const GRAPH_TRAFFIC_PATH := "res://scripts/vehicles/graph_traffic.gd"

## Flächenklassen des GroundIndex-Rasters – Abschrift der festen Schnittstelle (ground_index.gd: OPEN, ROAD, …).
## Hier gespiegelt, weil die Minikarte und das Freirücken sie brauchen, ohne die Datei per preload zu binden.
const CLASS_OPEN := 0
const CLASS_ROAD := 1
const CLASS_JUNCTION := 2
const CLASS_CROSSWALK := 3
const CLASS_SIDEWALK := 4
const CLASS_PAVED := 5
const CLASS_PAD := 6
const CLASS_MIXED := 128

## Name, unter dem HouseBuilder ein Haus unter navigation.sidewalks einhängt ("Building_H<id>", Scan-Vertrag von
## destruction.gd). Daraus lässt sich die Haus-ID eines Gebäudeeintrags zurückgewinnen, ohne building_interiors.gd
## (CRLF, fremdes Paket) um ein Feld zu erweitern.
const HOUSE_NODE_PREFIX := "Building_H"

## Pfad -> Script (null = Datei fehlt). Geleert von release() (main._exit_tree), damit keine Skript-Referenz in einer
## statischen Variable das Programmende überlebt (Präzedenzfall: Absturz beim Beenden durch ein statisches Callable).
static var _scripts := {}


## Script unter path – null, wenn es die Datei (noch) nicht gibt. Einmal je Pfad nachgesehen.
static func script_of(path: String) -> Script:
	if _scripts.has(path):
		return _scripts[path]
	var found: Script = null
	if ResourceLoader.exists(path):
		found = load(path) as Script
	_scripts[path] = found
	return found


## Statisches "active"-Register eines Moduls – null auf der Rasterstadt oder wenn das Modul fehlt.
static func active_of(path: String) -> Variant:
	var found := script_of(path)
	if found == null:
		return null
	return found.get("active")


## GroundIndex der freien Karte (0,5-m-Klassenraster) oder null.
static func ground_index() -> Variant:
	return active_of(GROUND_INDEX_PATH)


## CityModel der freien Karte (Straßen, Häuser, Viertel) oder null.
static func city_model() -> Variant:
	return active_of(CITY_MODEL_PATH)


## RoadGeometry der freien Karte (Striche, Kreuzungen, stats) oder null.
static func road_geometry() -> Variant:
	return active_of(ROAD_GEOMETRY_PATH)


## Läuft gerade eine freie Karte? Beide Register zählen: CityModel steht ab Schritt 2 des Aufbaus, GroundIndex ab 6.
static func is_freeform() -> bool:
	return city_model() != null or ground_index() != null


## SPIELFELD der laufenden freien Karte (CityModel.field, x/z-Rechteck) – Rect2() auf der Rasterstadt und im Editor.
## Kamera, Minikarte und Navigation begrenzen sich darauf (Nutzerwunsch 2026-09-30, siehe city_model.gd SPIELFELD).
static func play_field() -> Rect2:
	var found := script_of(CITY_MODEL_PATH)
	if found == null:
		return Rect2()
	var value: Variant = found.get("field")
	return value if value is Rect2 else Rect2()


## Spielfeld einer Mission ausrechnen und zur laufenden Karte machen (main.gd, VOR city.build: der Boden entsteht nur
## im Feld). Rasterkarte oder fehlendes Modul: Rect2() und kein Feld. Liest das Layout ein zweites Mal ein (CityModel
## .from_city, ~ms) – der Erbauer braucht das Feld schon, bevor er sein eigenes Modell hat, und so bleibt
## freeform_builder.gd unberührt.
static func compute_play_field(mission: Dictionary) -> Rect2:
	var cm := script_of(CITY_MODEL_PATH)
	if cm == null:
		return Rect2()
	var city: Dictionary = mission.get("city", {}) if mission.get("city") is Dictionary else {}
	if not bool(cm.call("is_freeform", city)):
		cm.set("field", Rect2())
		return Rect2()
	var model: Variant = cm.call("from_city", city)
	var paint := Rect2(0.0, 0.0, -1.0, -1.0)   # CityModel.EMPTY_BOX
	var sp := script_of(SURFACE_PAINT_PATH)
	var raw: Variant = city.get("surface", {})
	if sp != null and raw is Dictionary and not (raw as Dictionary).is_empty():
		var cells: PackedByteArray = sp.call("decode", raw)
		var consts := sp.get_script_constant_map()
		paint = cm.call("painted_rect", cells, int(consts.get("SIZE", 0)), float(consts.get("CELL", 2.0)),
			float(consts.get("HALF_EXTENT", 495.0)))
	var result: Rect2 = cm.call("play_field", model, city, mission, paint)
	cm.set("field", result)
	return result


## Haus-ID (CityModel.houses) eines Gebäudeeintrags aus building_interiors – "" für Rasterhäuser und Unbekanntes.
## Reihenfolge: ein Feld layout_id am Eintrag (falls ein späteres Paket es anlegt), Meta "layout_id"/"house_id" am
## Gebäudekörper, zuletzt der Knotenname "Building_H<id>".
static func house_id_of(entry) -> String:
	if entry == null or not (entry is Object):
		return ""
	var direct: Variant = entry.get("layout_id")
	if direct != null and str(direct) != "":
		return str(direct)
	var body: Variant = entry.get("body")
	if body == null or not is_instance_valid(body) or not (body is Node):
		return ""
	for key: String in ["layout_id", "house_id"]:
		if (body as Node).has_meta(key):
			return str((body as Node).get_meta(key))
	var node_name := String((body as Node).name)
	if node_name.begins_with(HOUSE_NODE_PREFIX):
		return node_name.substr(HOUSE_NODE_PREFIX.length())
	return ""


## Hausdatensatz des Modells zu einem Gebäudeeintrag ({} ohne freie Karte oder ohne Treffer).
static func house_of(entry) -> Dictionary:
	var model: Variant = city_model()
	if model == null:
		return {}
	var id := house_id_of(entry)
	if id == "":
		return {}
	var houses: Variant = model.get("houses")
	if not (houses is Dictionary):
		return {}
	var house: Variant = (houses as Dictionary).get(id)
	return house if house is Dictionary else {}


## Fraktionsfahne eines freien Hauses ("" = ziviler Besitz): aus dem Modell (house.faction), sonst aus der Meta
## "house_faction", die HouseBuilder an den Gebäudekörper schreibt. Rasterhäuser haben nie eine.
static func house_faction(entry) -> String:
	var key := str(house_of(entry).get("faction", ""))
	if key != "" or house_id_of(entry) == "":
		return key
	var body: Variant = entry.get("body")
	if body is Node and is_instance_valid(body) and (body as Node).has_meta("house_faction"):
		return str((body as Node).get_meta("house_faction"))
	return ""


## Spurgraph der laufenden freien Karte (RoadGraph.active) oder null.
static func road_graph() -> Variant:
	return active_of(ROAD_GRAPH_PATH)


## Spurgraph aus dem Freiform-Aufbau bauen und zur laufenden Karte machen (main.gd direkt nach city.build). builder =
## FreeformBuilder (geo, model, door_points) oder null (dann die aktiven Register). null = Modul fehlt oder keine Karte.
static func build_road_graph(builder) -> Variant:
	var script: Variant = script_of(ROAD_GRAPH_PATH)
	if script == null:
		return null
	var geo: Variant = builder.get("geo") if builder != null else null
	if geo == null:
		geo = road_geometry()
	if geo == null:
		return null
	var model: Variant = builder.get("model") if builder != null else null
	if model == null:
		model = city_model()
	var doors := PackedVector2Array()
	if builder != null and (builder as Object).has_method("door_points"):
		doors = builder.door_points()
	var lamps: Array = []
	var got: Variant = geo.get("lamps")
	if got is Array:
		lamps = got
	var graph: Variant = script.build(model, geo, doors, lamps)
	script.activate(graph)
	return graph


## Script des Verkehrs der freien Karte (graph_traffic.gd) – null, wenn die Datei fehlt oder nicht lädt. main.gd nimmt
## dann den Rasterverkehr (ohne Wagen), die Karte bleibt spielbar.
static func graph_traffic_script() -> Script:
	return script_of(GRAPH_TRAFFIC_PATH)


## Spurgraph loslassen (main._exit_tree, VOR release): nur, wenn er je geladen wurde – beim Beenden nichts neu laden.
static func release_graph() -> void:
	var script: Variant = _scripts.get(ROAD_GRAPH_PATH)
	if script != null:
		script.release()


## Zwischenspeicher leeren (main._exit_tree, nach Session.release_all).
static func release() -> void:
	_scripts.clear()
