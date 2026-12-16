extends RefCounted
## editor_city_live.gd – Die LIVE-Stadt des Missionseditors auf Karten mit freiem Straßennetz (city.base "freeform").
## Auf der Rasterstadt baut erst REBUILD CITY (F6) neu; hier ist jede Straße und jedes Haus sofort echt: gleiche
## Materialien, gleiche Häuser, gleiche Laternen wie nach F5.
##
## ABGLEICH JE ELEMENT: Jeder Knoten, jede Straße und jedes Haus hat eine Signatur (CityModel.signature). sync()
## vergleicht sie mit dem gezeigten Stand und baut NUR das Geänderte nach:
##   Straße/Knoten geändert -> Rechteck um alten UND neuen Verlauf -> FreeformBuilder.rebuild_roads(rect) (Geometrie,
##                             Geländeanpassung, Bodenraster, Fahrbahn-/Pflasterkacheln, Boden, Laternen)
##                          -> Häuser, die an diesen Straßen hängen (anchor), rücken mit (_resnap)
##   Haus geändert          -> EIN Abgleich für alle geänderten Häuser einer Übernahme (eine ganze REIHE, ein UNDO):
##                             Straßennetz bleibt stehen, nur Hausflächen und Vorplätze werden neu gerechnet
##                             (RoadFaces.update_houses) und nur die Kacheln, deren Pflaster sich wirklich geändert hat,
##                             neu vermascht. Liegt das Haus mitten im gepflasterten Block, ändert sich am Boden nichts.
##                             Abgerissen und neu gebaut werden die geänderten Häuser und ihre Brandwand-Nachbarn.
##                             Den vollen Teil-Neubau (rebuild_roads) gibt es nur noch, wenn eine Tür eine Laterne oder
##                             einen Mittel-Zebrastreifen verschieben kann oder das Gelände Hügel hat (Hausflächen).
##                             GEMESSEN vorher: 3er-Reihe 627–826 ms (je Haus Straßen, Flächen, Kacheln und 40-m-Nachbarschaft).
## Danach bekommen neue Teile Sichtweiten (LevelOfDetail.apply_to) und neue Lichter die Lichtverwaltung
## (light_culler.add_lights / invalidate).
##
## ÜBER MEHRERE BILDER (STAGED, Aufgabe A „Straßen zeichnen ohne Ruckeln“): Die Übernahme merkt sich nur das Rechteck
## (FreeformBuilder.begin_roads). Geometrie, Flächen, Kacheln, Boden, Flächenraster und Laternen zieht _on_frame in
## Häppchen von höchstens STEP_BUDGET_USEC nach (Geometrie und Flächen je ein Bild) und tauscht die Kacheln auf einen
## Schlag aus; das Vorschauband eines neuen Strichs bleibt bis dahin liegen (clear_preview(true)). Wer den neuen Stand
## früher braucht, holt ihn sich (FreeformBuilder.ensure_logic: Häuser, Strichprüfung, Blockklick; ensure_index: Häuser
## an die Straße rücken). flush() macht sofort fertig (Gelände, Tests). Die Prüfliste folgt am Ende des Neubaus.
## Angelehnte Häuser rasten nur neu ein, wenn sich in RESNAP_REACH um sie etwas geändert hat (_may_move) – sonst
## landeten sie exakt wieder an ihrer Stelle, und die Übernahme bräuchte Geometrie, Flächen und Raster sofort.
## GEMESSEN (headless, Karte mit 14 Strichen): vorher 60–400 ms Übernahme in EINEM Bild. Jetzt ~20 ms (davon ~19 ms
## Rückgängig-Kopie, Layout und Oberfläche im Missionseditor), mit einrastenden Häusern 45–70 ms; danach 7–22 Bilder
## mit je höchstens 24 ms. Ergebnis bitgleich zum vollen Neubau (Geometrie, Prüfliste, Pflaster, Kacheln, Boden, Raster).
##
## RÜCKGÄNGIG: Die Mission bleibt die einzige Wahrheit (data.city.layout). Nach UNDO/REDO ist das Layout eine andere
## Dictionary-Instanz – sync_data() erkennt das (is_same), liest ein frisches CityModel daraus und gleicht es ab. Was
## gleich geblieben ist, bleibt stehen.
##
## ALLE Aufrufe in die Freiform-Pakete (CityModel, RoadGeometry, HouseBuilder, RoadMesher, NavCheck …) laufen über
## diese Datei und dynamisch (load + call): Die Pakete entstehen parallel, und der Editor muss auch ohne sie laden
## (dann ist diese Klasse einfach nicht bereit, ready() == false, und der Editor bleibt beim Rasterverhalten).
##
## UNTERGRUND (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): Tunnel, Brücken und Kellereingänge hängen an
## Häusern (Annex-Hälften, Öffnungen, Kiosk-Ausgänge in der Kellerwand). Ein live neu gebautes Haus ist ein NEUER Eintrag in
## building_interiors – das Register Passages zeigte weiter auf den alten (und ließe beim Abriss die Brückenhälfte fallen,
## der Tunnel bekäme eine Schuttwand). Darum baut sync() die Durchgänge neu (CityUnderground.rebuild_live, ohne Bake), sobald
## sich die Sammlungen layout.tunnels/bridges/entrances geändert haben ODER in derselben Übernahme Häuser neu gebaut wurden
## und es Durchgänge gibt – das deckt auch UNDO/REDO (frisches Modell) und Keller/Versiegeln (Haussignatur) ab.
## underground_revision zählt jeden Neuaufbau; die Werkzeuge UNDERGROUND/BRIDGES zeichnen danach neu. Was das Register
## ablehnt, steht in der Prüfliste (ISSUES), ebenso versiegelte Häuser ohne Weg hinein.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const CityUnderground = preload("res://scripts/world/underground/city_underground.gd")
## Sammlungen der Durchgänge im Layout (city_model.gd PASSAGE_COLLECTIONS)
const PASSAGE_KINDS := ["tunnels", "bridges", "entrances"]

const FREEFORM_DIR := "res://scripts/world/freeform/"
const BASE_FREEFORM := "freeform"
## Halbe Kartenkante (Karte 990 m, Mitte 0,0)
const MAP_HALF := 495.0
## Rand um einen geänderten Straßenverlauf: halbe Fahrbahn + Gehweg + Wendeschleife + Ausrundung + Lampenreihe
## (27,5 seit 9-m-Straßen mit 5,5-m-Gehweg: der Querschnitt wuchs je Seite um 3,5 m; vorher 24)
const ROAD_MARGIN := 27.5
## So weit um den Grundriss reichen Hausfläche und Vorplatz eines Hauses (RoadFaces.HOUSE_REACH): Um so viel wächst
## das Straßenrechteck, wenn in derselben Übernahme auch Häuser anders sind (RÜCKGÄNGIG über Straße und Haus)
const HOUSE_REACH := 38.0
## Nachbarn so nah an einem geänderten Haus haben eine Brandwand zu ihm (HouseBuilder.PARTY_WALL 0,6 m + Luft): Ihre
## Fronten und Brandwandpfeiler hängen an ihm, sie werden mit neu gebaut. Mehr nicht – die alte 40-m-Nachbarschaft je
## Haus war der Hauptteil der Ruckler beim Setzen einer Reihe.
const PARTY_REACH := 0.8
## Lichtverwaltung nach neu gebauten Häusern: so weit um sie herum neu verteilen
const LIGHT_MARGIN := 40.0
## Einrasten eines angelehnten Hauses liest Straße, Gehweg und Ecken in dieser Reichweite um Grundriss und Ankerpunkt
## (Gehweg-Hinterkante bis halbe Breite + 16 m, Zurückrücken, Kreuzungsecken). Ändert sich darin nichts und bleibt der
## Ankerpunkt derselbe, landet das Haus exakt wieder an seiner Stelle – dann wird gar nicht erst eingerastet.
const RESNAP_REACH := 30.0
## Sichtbares gestaffelt nachziehen (siehe Kopf) – false: alles sofort im Bild der Übernahme (wie vorher)
const STAGED := true
## Zeitbudget je Bild für die Häppchen (Kacheln); Boden+Tausch bzw. Raster+Laternen kommen je in einem eigenen Bild
const STEP_BUDGET_USEC := 10000
## Straße, falls CityModel.PRESETS fehlt (Werte wie CityModel.PRESETS street: 9 m Fahrbahn, 5,5 m Gehweg)
const FALLBACK_PRESET := {"w": 9.0, "walk": Vector2(5.5, 5.5), "lamps": 30.0, "fillet": 1.5, "mouth_gap_red": 17.5}
## SPIELFELD-RAHMEN (siehe update_field): so oft je Sekunde nachgerechnet, dunkler Verlauf außen, Linienfarbe
const FIELD_EVERY := 0.2
const FIELD_SHADE := 28.0
const FIELD_SHADE_ALPHA := 0.55
const FIELD_LINE := Color(0.6, 0.88, 1.0, 0.6)

var city             # CityBuilder
var root: Node3D     # Wurzel des Editors (Vorschau hängt hier)
var light_culler     # LightCuller
var builder          # FreeformBuilder (city.freeform) – null ohne Paket D
var model            # CityModel
## Teilbaum mit Fahrbahnkacheln und Laternen: neue Lichter werden dort nachgetragen (setzt der Editor)
var streets_root: Node
## Dauer des letzten Abgleichs in ms (Budget laut Plan ≤ 50 ms je Übernahme)
var last_commit_ms := 0.0
## Woraus sich last_commit_ms zusammensetzt (Phase -> ms): roads, houses_ground, houses_build, rest – für Messungen
var last_commit_parts := {}
var _road_parts := {}         # Stoppuhr dieser Übernahme (Vorlauf, Häuser einrasten; sofortige Neubauten: last_job_parts)
## Letzter gestaffelter Neubau (für Messungen): Summe der Häppchen, längstes Häppchen (ein Bild), Bilder, Zerlegung
var last_job_ms := 0.0
var last_job_step_max_ms := 0.0
var last_job_frames := 0
var last_job_parts := {}
var _job_ms := 0.0
var _job_max := 0.0
var _job_frames := 0
var _hooked := false
var _job_frame := -1             # Bild, in dem der Neubau angestoßen wurde – dort noch kein Häppchen (die Übernahme reicht)
var _kept_previews: Array = []   # Vorschaubänder übernommener Striche – weg, sobald die echten Kacheln stehen

var _libs := {}
var _synced_layout = null     # data.city.layout-Instanz, die gerade gezeigt wird
var _terrain_key := ""        # gezeigter Geländestand (encodierte Daten)
var _shown := {}              # "n:<id>" / "r:<id>" / "h:<id>" -> Signatur des gezeigten Stands
var _node_pos := {}           # Knoten-id -> Vector2 (gezeigt)
var _road_box := {}           # Straßen-id -> Rect2 der Mittellinie (gezeigt)
var _road_ends := {}          # Straßen-id -> [a, b] (gezeigt)
var _house_box := {}          # Haus-id -> Rect2 des Grundrisses (gezeigt) – Pflaster unter dem ALTEN Grundriss
var _house_door := {}         # Haus-id -> Vector2 Punkt vor der Tür (gezeigt) – sperrt ggf. Laternen/Zebrastreifen
var _tmp_model = null         # Einzel-Modell für das Vorschauband (einmal angelegt, je Vorschau geleert)
var _faces_key := ""
var _district_cells := PackedByteArray()   # Viertelkarte des gezeigten Standes (Zellen, freeform/district_map.gd)
var _district_published := 0               # Hash der Zellen, mit denen die Shader-Karte (DistrictDecay) zuletzt gebaut wurde
var _issues: Array = []
var _preview: Node3D
var _cache_key := []          # [Modell-Instanz, Revision] der Zwischenspeicher unten
var _lines := {}              # Straßen-id -> PackedVector2Array (Mittellinie a..b)
var _boxes := {}              # Straßen-id -> Rect2 (Mittellinie, gewachsen um halbe Breite + Gehweg)
var _prints := {}             # Haus-id -> PackedVector2Array (Grundriss)
var _shown_lines := {}        # Straßen-id -> Mittellinie (gezeigt)
var _shown_attrs := {}        # Straßen-id -> [w, walk, preset] (gezeigt)
var _shown_anchor := {}       # Haus-id -> [Ankerpunkt, Richtung] (gezeigt)
## Spielfeld nach dem aktuellen Stand (dasselbe Rechteck, das das Spiel nach F5 baut) – Rect2() solange nicht gerechnet
var field := Rect2()
var _field_wait := 0.0
var _field_mesh: MeshInstance3D   # gestrichelte Linie (ImmediateMesh)
var _field_shade: MeshInstance3D  # dunkler Verlauf außen (ArrayMesh)
var _field_drawn := ""
var _field_terrain := 0          # Geländestand, mit dem der Rahmen gezeichnet ist (Hügel: Rahmen folgt dem Boden)
var _paint_hash := -1
var _paint_box := Rect2(0.0, 0.0, -1.0, -1.0)
## UNTERGRUND (Kopf): Zähler je Neuaufbau der Durchgänge, Dauer des letzten, Stand der Sammlungen, mit dem gebaut ist, und
## die Kennungen aus dem Modell, die das Register abgelehnt hat
var underground_revision := 0
var last_underground_ms := 0.0
var _ug_sig := 0
var _ug_refused: Array = []
var _last_rebuilt: Array[String] = []   # Häuser der letzten Übernahme, die abgerissen bzw. neu gebaut wurden (samt Brandwand-Nachbarn)


func _init(city_builder, host: Node3D, culler) -> void:
	city = city_builder
	root = host
	light_culler = culler
	if city != null and city is Object:
		builder = city.get("freeform")
	if builder != null:
		model = builder.get("model")
	if model == null:
		var cm := lib("city_model.gd")
		if cm != null:
			model = cm.get("active")
	if ready():
		# Teilstücke der Fahrbahn- und Pflasterkacheln einmal rechnen und aufheben: Jeder Strich baut danach nur noch,
		# was sich wirklich ändert (RoadMesher ZWISCHENSPEICHER) – auch der erste in einer Gegend
		var mesher: Variant = builder.get("mesher")
		if mesher is Object and (mesher as Object).has_method("warm_up"):
			mesher.warm_up(builder.get("geo"), builder.get("faces"))
		_remember_all()
		_district_published = hash(_district_cells)   # der Stadtbau hat die Shader-Karte mit genau diesem Stand veroeffentlicht
		_ug_sig = underground_sig()   # der Stadtbau (Schritt 9b) hat die Durchgänge mit genau diesem Stand gebaut
		_ug_refused = _refused_passages()
		_issues = _compute_issues()


# ==============================================================================
#  PAKETE LADEN
# ==============================================================================

## Skript eines Freiform-Pakets (scripts/world/freeform/<file>) – null, solange es die Datei nicht gibt
func lib(file: String) -> Script:
	if not _libs.has(file):
		_libs[file] = load_script(file)
	return _libs[file]


static func load_script(file: String) -> Script:
	var path := FREEFORM_DIR + file
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Script


## Ist diese Stadt (data.city) eine Freiform-Karte?
static func is_freeform(city_dict: Dictionary) -> bool:
	return String(city_dict.get("base", "")) == BASE_FREEFORM


## Leeres Layout (NEU → EMPTY GROUND). Nimmt CityModel.empty_layout, sonst dieselbe Form von Hand (Datenformat v2).
static func empty_layout(ground := "concrete") -> Dictionary:
	var cm := load_script("city_model.gd")
	if cm != null:
		var made: Variant = cm.call("empty_layout", ground)
		if made is Dictionary and not (made as Dictionary).is_empty():
			return made
	return {"v": 1, "map": {"size": MAP_HALF * 2.0, "ground": ground}, "nodes": [], "roads": [], "houses": [],
		"faces": [], "lots": [], "landmarks": [], "plazas": [], "skywalks": [], "tunnels": [], "bridges": [], "entrances": []}


## Alles da, was der Live-Abgleich braucht?
func ready() -> bool:
	return builder != null and model != null


func revision() -> int:
	return int(model.get("revision")) if model != null else 0


## Nach einer Änderung, die nicht über eine CityModel-Operation lief: Revision hochzählen und die Zwischenspeicher
## des Modells verwerfen (CityModel.touch), damit Mittellinien, Signaturen und Minikarte neu rechnen
func bump() -> void:
	if model == null:
		return
	if model.has_method("touch"):
		model.touch()
	else:
		model.set("revision", revision() + 1)


func nodes() -> Dictionary:
	return _dict("nodes")


func roads() -> Dictionary:
	return _dict("roads")


func houses() -> Dictionary:
	return _dict("houses")


func _dict(key: String) -> Dictionary:
	if model == null:
		return {}
	var v: Variant = model.get(key)
	return v if v is Dictionary else {}


## Straßenvorgabe (STREET): Breite, Gehwege, Laternenabstand … aus CityModel.PRESETS
func preset(key := "street") -> Dictionary:
	var cm := lib("city_model.gd")
	if cm != null:
		var all: Variant = cm.get("PRESETS")
		if all is Dictionary and (all as Dictionary).get(key) is Dictionary:
			return (all as Dictionary)[key]
	return FALLBACK_PRESET


func ground_style() -> String:
	var style: Variant = model.get("ground_style") if model != null else null
	return String(style) if style != null else "concrete"


# ==============================================================================
#  ABGLEICH
# ==============================================================================

## Beim Start: Stand merken, mit dem die Stadt gebaut wurde (kein Neubau)
func prime(data: Dictionary) -> void:
	var c: Dictionary = data.get("city", {})
	_synced_layout = c.get("layout")
	var terrain: Variant = c.get("terrain", {})
	_terrain_key = String((terrain as Dictionary).get("data", "")) if terrain is Dictionary else ""


## Die Mission wurde ersetzt (UNDO, REDO, ÖFFNEN, WIEDERHERSTELLEN): Layout und Gelände abgleichen, falls anders
func sync_data(data: Dictionary) -> void:
	var c: Dictionary = data.get("city", {})
	var layout: Variant = c.get("layout")
	if layout is Dictionary and not is_same(layout, _synced_layout):
		var cm := lib("city_model.gd")
		if cm != null:
			var fresh: Variant = cm.call("from_city", c)
			if fresh != null:
				sync(fresh)
		_synced_layout = layout
	var terrain: Variant = c.get("terrain", {})
	var key := String((terrain as Dictionary).get("data", "")) if terrain is Dictionary else ""
	if key != _terrain_key:
		terrain_changed(Rect2(-MAP_HALF, -MAP_HALF, MAP_HALF * 2.0, MAP_HALF * 2.0), terrain)


## Nach einer Werkzeug-Änderung: dieses Layout ist geschrieben und gezeigt (kein zweiter Abgleich in _sync_city)
func mark_synced(layout: Variant) -> void:
	_synced_layout = layout


## Modell mit dem gezeigten Stand abgleichen und nur Geändertes neu bauen. new_model: anderes Modell übernehmen
## (nach UNDO), null = das aktuelle wurde verändert.
func sync(new_model = null) -> void:
	var started := Time.get_ticks_usec()
	_road_parts = {}
	if new_model != null and new_model != model:
		model = new_model
		if builder != null and builder.has_method("set_model"):
			# hängt Ausstattung und Bodenraster um und aktiviert das Modell (CityModel.active + Viertel-Raster)
			builder.set_model(new_model)
		else:
			if builder != null:
				builder.set("model", new_model)
			if new_model.has_method("activate"):
				new_model.activate()
			else:
				var cm := lib("city_model.gd")
				if cm != null:
					cm.set("active", new_model)
	if not ready():
		return
	var node_list := nodes()
	var road_list := roads()
	var changed_nodes := {}
	var changed_roads := {}
	for id: Variant in node_list:
		if _shown.get("n:" + str(id)) != _sig("node", str(id), node_list[id]):
			changed_nodes[str(id)] = true
	for id: Variant in road_list:
		if _shown.get("r:" + str(id)) != _sig("road", str(id), road_list[id]):
			changed_roads[str(id)] = true
	for key: String in _shown:
		if key.begins_with("n:") and not node_list.has(key.substr(2)):
			changed_nodes[key.substr(2)] = true
		elif key.begins_with("r:") and not road_list.has(key.substr(2)):
			changed_roads[key.substr(2)] = true
	# Straßen an geänderten Knoten: ihr Verlauf hängt an den Knotenlagen (alter und neuer Anschluss)
	for id: Variant in road_list:
		var r: Dictionary = road_list[id]
		if changed_nodes.has(str(r.get("a", ""))) or changed_nodes.has(str(r.get("b", ""))):
			changed_roads[str(id)] = true
	for id: String in _road_ends:
		var ends: Array = _road_ends[id]
		if changed_nodes.has(String(ends[0])) or changed_nodes.has(String(ends[1])):
			changed_roads[id] = true
	var rect := Rect2()
	var has_rect := false
	for id: String in changed_nodes:
		for p: Variant in [_node_pos.get(id), _node_p(node_list.get(id))]:
			if p is Vector2:
				rect = Rect2(p, Vector2.ZERO) if not has_rect else rect.expand(p)
				has_rect = true
	_refresh_cache()
	for id: String in changed_roads:
		for box: Variant in [_road_box.get(id), _boxes.get(id)]:
			if box is Rect2:
				rect = box if not has_rect else rect.merge(box)
				has_rect = true
	# STADTTEILE (CITY › DISTRICTS, auch UNDO/REDO): Zellen mit anderem Viertel -> Pflasterton und alle Häuser ohne eigenes
	# "district" in diesen Zellen (Fassade, Typ, Neon, Werbung) im Rechteck neu. Das Viertel eines Hauses kommt aus der
	# Karte unter seiner Mitte, seine Signatur kennt sie nicht – darum den gezeigten Stand vergessen.
	var district_rect := _district_change()
	if district_rect.has_area():
		rect = district_rect if not has_rect else rect.merge(district_rect)
		has_rect = true
		var painted_houses := houses()
		for hid: Variant in painted_houses:
			var hdata: Variant = painted_houses[hid]
			if hdata is Dictionary and String((hdata as Dictionary).get("district", "")) == "" 					and district_rect.has_point(_house_p(hdata)):
				_shown.erase("h:" + str(hid))
	var faces_key := var_to_str(model.get("faces"))
	if faces_key != _faces_key:
		# Füllung eines Blocks geändert: welche Fläche das ist, weiß erst RoadFaces – ganze Karte (selten)
		rect = Rect2(-MAP_HALF, -MAP_HALF, MAP_HALF * 2.0, MAP_HALF * 2.0)
		has_rect = true
	var house_list := houses()
	_road_parts["pre"] = float(Time.get_ticks_usec() - started) / 1000.0
	if has_rect:
		# Häuser, die in DERSELBEN Übernahme selbst anders sind (RÜCKGÄNGIG über Straße und Haus): ihr Pflaster
		# entsteht im selben Teil-Neubau – der rechnet die Flächen aller Häuser, vermascht aber nur das Rechteck
		var road_rect := rect.grow(ROAD_MARGIN)
		for id in _dirty_house_ids(house_list):
			for box: Variant in [_house_box.get(id), _house_rect(house_list.get(id))]:
				if box is Rect2 and (box as Rect2).has_area():
					road_rect = road_rect.merge((box as Rect2).grow(HOUSE_REACH))
		_rebuild_roads(road_rect)
		var t_snap := Time.get_ticks_usec()
		_resnap(PackedStringArray(changed_roads.keys()), changed_nodes)
		house_list = houses()
		_road_parts["resnap"] = float(Time.get_ticks_usec() - t_snap) / 1000.0
	last_commit_parts = {"roads": float(Time.get_ticks_usec() - started) / 1000.0}
	for key: String in _road_parts:
		last_commit_parts["roads." + key] = _road_parts[key]
	_road_parts = {}
	# Häuser: entfernte abreißen, geänderte (auch die eben mitgerückten) neu bauen – in Kennungsfolge wie F5
	var dirty_houses := _dirty_house_ids(house_list)
	_last_rebuilt = []
	if not dirty_houses.is_empty():
		_rebuild_houses(dirty_houses, house_list)
	# Durchgänge nach den Häusern: Sie zeigen auf deren Einträge (Kopf, UNTERGRUND)
	_sync_underground(_last_rebuilt)
	var rest_from := Time.get_ticks_usec()
	_remember_all()
	var t_issues := Time.get_ticks_usec()
	if not busy():
		_issues = _compute_issues()   # sonst am Ende des gestaffelten Neubaus (_finish_job) – die Liste liest die UI alle 0,5 s
	last_commit_parts["rest"] = float(Time.get_ticks_usec() - rest_from) / 1000.0
	last_commit_parts["rest.issues"] = float(Time.get_ticks_usec() - t_issues) / 1000.0
	if hash(_district_cells) != _district_published:
		publish_districts()   # Shader-Karte der Verfalls-Shader (Rost, Ruß, Graffiti …) auf den gezeigten Stand
	last_commit_ms = float(Time.get_ticks_usec() - started) / 1000.0


## Häuser, deren Signatur vom gezeigten Stand abweicht, und verschwundene – sortiert (Kennungsfolge)
func _dirty_house_ids(house_list: Dictionary) -> Array[String]:
	var dirty: Array[String] = []
	for id: Variant in house_list:
		if _shown.get("h:" + str(id)) != _sig("house", str(id), house_list[id]):
			dirty.append(str(id))
	for key: String in _shown:
		if key.begins_with("h:") and not house_list.has(key.substr(2)):
			dirty.append(key.substr(2))
	dirty.sort()
	return dirty


## Geänderte/entfernte Häuser nachziehen – EINMAL für alle (eine ganze Reihe ist eine Übernahme): erst der Boden
## (_house_surfaces), dann die Körper. Neu gebaut werden die geänderten Häuser und ihre Brandwand-Nachbarn (deren
## Fronten und Wandpfeiler hängen am geänderten Haus), alle erst abgerissen und dann in Kennungsfolge gebaut.
## ABWEICHUNG von F5, bewusst: Nachbarn in 40 m werden NICHT mehr mitgebaut. Neue Häuser tragen die höchsten
## Kennungen und stehen damit ohnehin zuletzt – nur ein verschobenes älteres Haus kann bis zum nächsten F5 ein anderes
## Werbemotiv zeigen als danach (Motive meiden, was schon hängt). Dafür kostet eine Reihe keine Sekunde mehr.
func _rebuild_houses(ids: Array[String], house_list: Dictionary) -> void:
	_call(builder, "ensure_logic", [])   # Unterkante (Hausflächen), Türen gegen Laternen – aus dem neuen Straßenstand
	var area := Rect2()
	var first := true
	for id in ids:
		for box: Variant in [_house_box.get(id), _house_rect(house_list.get(id))]:
			if box is Rect2 and (box as Rect2).has_area():
				area = box if first else area.merge(box)
				first = false
	var from := Time.get_ticks_usec()
	if not first:
		_house_surfaces(ids, house_list, area)
	last_commit_parts["houses_ground"] = float(Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	var todo := {}
	for id in ids:
		todo[id] = true
	for id in _party_neighbours(ids, house_list):
		todo[id] = true
	var order: Array[String] = []
	for id: Variant in todo:
		order.append(str(id))
	order.sort()
	for id in order:
		_call(builder, "remove_house", [id])
	_last_rebuilt = order.duplicate()
	var built: Array[String] = []
	for id in order:
		if house_list.has(id):
			_call(builder, "build_house", [house_list[id]])
			built.append(id)
	last_commit_parts["houses_build"] = float(Time.get_ticks_usec() - from) / 1000.0
	from = Time.get_ticks_usec()
	_after_houses(built, area)
	last_commit_parts["houses_lights"] = float(Time.get_ticks_usec() - from) / 1000.0
	last_commit_parts["houses_built"] = built.size()


## Boden unter geänderten Häusern: Hausflächen und Vorplätze (auf offenem Boden bzw. in ungepflasterten Blöcken)
## gehören zum Pflaster. Normalfall OHNE Straßen-Neubau: RoadFaces.update_houses übernimmt den Straßenteil und nennt
## das Rechteck, dessen Pflaster sich geändert hat; nur dort Flächenraster, Kacheln und Boden neu (dieselben Schritte
## wie FreeformBuilder._rebuild_surfaces ohne Geometrie, Flächenaufteilung und Geländeangleich).
## Voller Teil-Neubau (einmal, fürs ganze Rechteck) nur, wenn es nicht anders geht: Gelände mit Hügeln (Hausflächen
## werden eingeebnet) oder eine alte/neue Tür, die eine Laterne oder einen Mittel-Zebrastreifen verschieben kann
## (RoadGeometry meidet Türen – das ändert Straßenausstattung und Pflaster).
func _house_surfaces(ids: Array[String], house_list: Dictionary, area: Rect2) -> void:
	_call(builder, "ensure_logic", [])
	var road_faces := lib("road_faces.gd")
	var geo: Variant = builder.get("geo")
	var faces: Variant = builder.get("faces")
	var heights: Variant = builder.get("heights")
	var relief := heights is PackedFloat32Array and not (heights as PackedFloat32Array).is_empty()
	if relief or road_faces == null or not (geo is Object) or not (faces is Dictionary) or _doors_touch_roads(ids, house_list):
		_rebuild_roads(area.grow(HOUSE_REACH))
		return
	var fresh: Variant = road_faces.call("update_houses", faces, geo, model)
	if not (fresh is Dictionary):
		_rebuild_roads(area.grow(HOUSE_REACH))
		return
	builder.set("faces", fresh)
	_call(builder, "_refresh_pads", [])   # Unterkante neuer Häuser (house_top) aus den Hausflächen des Modells
	var rect: Rect2 = (fresh as Dictionary).get("house_dirty", Rect2())
	if not rect.has_area():
		return   # Haus mitten im gepflasterten Block: am Boden ändert sich nichts
	var nav_now: Variant = builder.get("navigation")
	if STAGED and builder.has_method("stage_visuals"):
		# Kacheln, Boden und Raster über die nächsten Bilder (ein laufender Straßen-Neubau wächst um dieses Rechteck)
		if nav_now is Object and (nav_now as Object).has_method("setup_sources"):
			nav_now.setup_sources(geo, fresh, Callable(builder, "open_faces"))
		builder.stage_visuals(rect)
		_watch_job()
		return
	var index_script := lib("ground_index.gd")
	var index: Variant = index_script.get("active") if index_script != null else null
	if index is Object:
		index.rebuild_rect(geo, rect)
	var mesher: Variant = builder.get("mesher")
	if mesher is Object:
		mesher.rebuild_rect(geo, fresh, rect)
	var ground := lib("freeform_ground.gd")
	var nav: Variant = builder.get("navigation")
	var fmats: Variant = builder.get("fmats")
	if ground != null and nav is Object and fmats is Object:
		ground.call("rebuild_rect", builder.get("ground_chunks"), nav.streets, fmats.open_ground, fresh, rect)
	if nav is Object and (nav as Object).has_method("setup_sources"):
		nav.setup_sources(geo, fresh, Callable(builder, "open_faces"))


## Kann eine alte oder neue Tür dieser Häuser die Straßenausstattung verschieben? RoadGeometry lässt vor Türen
## LAMP_DOOR_CLEAR frei (Laternen LAMP_CURB hinter dem Bordstein, auch an Kreuzungsecken) und legt Mittel-Zebrastreifen
## an die ruhigste Stelle ohne Tür (hw + Gehweg + 3 m). Eine Tür an der Gehweg-Hinterkante einer normalen Straße
## (Gehweg 3,5 m) ist von beidem weit genug weg – dann bleibt das Straßennetz stehen.
func _doors_touch_roads(ids: Array[String], house_list: Dictionary) -> bool:
	var geo: Variant = builder.get("geo")
	if not (geo is Object):
		return true
	for id in ids:
		var points: Array[Vector2] = []
		if _house_door.has(id):
			points.append(_house_door[id])
		if house_list.has(id):
			points.append(_door_of(house_list[id]))
		for p in points:
			if p != Vector2.INF and _door_matters(geo, p):
				return true
	return false


func _door_matters(geo: Object, p: Vector2) -> bool:
	var lamp_curb := float(_const("road_geometry.gd", "LAMP_CURB", 0.4))
	var clear := float(_const("road_geometry.gd", "LAMP_DOOR_CLEAR", 1.5)) + 0.25
	var hit: Variant = geo.call("stroke_at", p, 40.0)
	if hit is Dictionary and not (hit as Dictionary).is_empty():
		var strokes: Array = geo.get("strokes")
		var s: Dictionary = strokes[int(hit["stroke"])]
		var d := float(hit["distance"])
		var hw := float(s.get("hw", float(FALLBACK_PRESET["w"]) * 0.5))
		var walk := _v2(s.get("walk", FALLBACK_PRESET["walk"]))
		if absf(d - (hw + lamp_curb)) < clear:
			return true
		if d < hw + maxf(walk.x, walk.y) + 3.25 and _has_calm_spots(geo, s):
			return true
	var lamps: Variant = geo.get("lamps")
	if lamps is Array:
		for lamp: Variant in lamps:
			if lamp is Dictionary and _v2((lamp as Dictionary).get("p")).distance_to(p) < clear:
				return true
	var junctions: Variant = geo.get("junctions")
	if junctions is Dictionary:
		for j: Variant in (junctions as Dictionary).values():
			if not (j is Dictionary):
				continue
			for c: Variant in (j as Dictionary).get("corners", []):
				if c is Dictionary and (c as Dictionary).has("mid") and (c as Dictionary).has("into"):
					var q := _v2(c["mid"]) + _v2(c["into"]) * (lamp_curb + 0.2)
					if q.distance_to(p) < clear:
						return true
	return false


## Rechnet RoadGeometry für diesen Strich Mittel-Zebrastreifen (und fragt dabei die Türen)? Geschlossener Ring über
## 30 m, sonst Kreuzung an beiden Enden und mehr als MIDBLOCK_EVERY zwischen den Mündungen.
func _has_calm_spots(geo: Object, s: Dictionary) -> bool:
	if bool(s.get("closed", false)):
		return float(s.get("length", 0.0)) > 30.0
	var mv := _v2(s.get("mouth_v", Vector2.ZERO))
	if mv.y - mv.x <= float(_const("road_geometry.gd", "MIDBLOCK_EVERY", 90.0)):
		return false
	var junctions: Variant = geo.get("junctions")
	if not (junctions is Dictionary):
		return true
	var kind := int(_const("road_geometry.gd", "JUNCTION", 0))
	var ja: Variant = (junctions as Dictionary).get(String(s.get("node_a", "")))
	var jb: Variant = (junctions as Dictionary).get(String(s.get("node_b", "")))
	return ja is Dictionary and jb is Dictionary and int((ja as Dictionary).get("kind", -1)) == kind \
		and int((jb as Dictionary).get("kind", -1)) == kind


## Punkt vor der Tür eines Hauses aus dem Modell (RoadGeometry.house_rect – dieselbe Rechnung wie für die Laternen)
func _door_of(house: Variant) -> Vector2:
	if not (house is Dictionary):
		return Vector2.INF
	var rg := lib("road_geometry.gd")
	if rg != null:
		var hr: Variant = rg.call("house_rect", house)
		if hr is Dictionary and (hr as Dictionary).has("door"):
			return _v2(hr["door"])
	var p := _house_p(house)
	return door_point(p, float((house as Dictionary).get("yaw", 0.0)), _house_size(house), _door_side(house)) \
		+ door_dir(float((house as Dictionary).get("yaw", 0.0)), _door_side(house)) * 0.5


## Konstante eines Freiform-Pakets (fallback, falls es sie nicht gibt)
func _const(file: String, key: String, fallback: Variant) -> Variant:
	var script := lib(file)
	var value: Variant = script.get(key) if script != null else null
	return value if value != null else fallback


## Nachbarn, die mit einem der geänderten Häuser (alter oder neuer Grundriss) eine Brandwand teilen
func _party_neighbours(ids: Array[String], house_list: Dictionary) -> Array[String]:
	var boxes: Array[Rect2] = []
	for id in ids:
		for box: Variant in [_house_box.get(id), _house_rect(house_list.get(id))]:
			if box is Rect2 and (box as Rect2).has_area():
				boxes.append((box as Rect2).grow(PARTY_REACH))
	var out: Array[String] = []
	if boxes.is_empty():
		return out
	var dirty := {}
	for id in ids:
		dirty[id] = true
	for other: Variant in house_list:
		var oid := str(other)
		if dirty.has(oid):
			continue
		var cached: Variant = _house_box.get(oid)
		var r: Rect2 = cached if cached is Rect2 else _house_rect(house_list[other])
		for b in boxes:
			if b.intersects(r):
				out.append(oid)
				break
	return out


## Rechteck eines Hauses aus dem Modell (Grundriss) – Rect2() ohne Haus
func _house_rect(house: Variant) -> Rect2:
	if not (house is Dictionary):
		return Rect2()
	return bbox(footprint(house))


## Geländepinsel losgelassen (oder Gelände per UNDO geändert): Straßen, Pflaster, Boden und Häuser im Rechteck
## folgen dem neuen Boden. terrain = data.city.terrain.
func terrain_changed(rect: Rect2, terrain: Variant = null) -> void:
	if terrain is Dictionary:
		_terrain_key = String((terrain as Dictionary).get("data", ""))
	if not ready():
		return
	var raw := Terrain.decode(terrain) if terrain is Dictionary else PackedFloat32Array()
	var area := rect.grow(ROAD_MARGIN)
	# Neues Rohgelände, dann derselbe Teil-Neubau wie nach einer Straßenänderung: Angleichen, Raster, Kacheln, Boden –
	# Häuser, deren Unterkante sich verschoben hat, baut rebuild_roads selbst neu
	_call(builder, "set_raw_terrain", [raw])
	_rebuild_roads(area, false)   # Häuser werden im selben Zug neu gesetzt – das braucht den fertigen Boden
	var house_list := houses()
	var touched := {}
	for id: Variant in house_list:
		if area.has_point(_house_p(house_list[id])):
			touched[str(id)] = true
	if not touched.is_empty():
		_after_houses(touched.keys(), area)   # nur Sichtweiten und Lichter
	_issues = _compute_issues()


func _rebuild_roads(rect: Rect2, staged := STAGED) -> void:
	if staged and builder.has_method("begin_roads"):
		builder.begin_roads(rect)
		_watch_job()
		return
	var made: Variant = null
	if builder.has_method("rebuild_roads"):
		made = builder.rebuild_roads(rect)   # wartet einen laufenden gestaffelten Neubau mit ab
	_add_parts(builder.get("last_job_parts"))
	var t := Time.get_ticks_usec()
	var done_rect: Variant = builder.get("last_job_rect")
	_after_build(made, done_rect if done_rect is Rect2 and (done_rect as Rect2).has_area() else rect)
	_road_parts["after_build"] = float(_road_parts.get("after_build", 0.0)) + float(Time.get_ticks_usec() - t) / 1000.0
	_drop_kept_previews()


func _add_parts(parts: Variant) -> void:
	if parts is Dictionary:
		for key: Variant in parts:
			_road_parts[str(key)] = float(_road_parts.get(str(key), 0.0)) + float(parts[key])


# ==============================================================================
#  GESTAFFELTER NEUBAU (Kacheln, Boden, Raster, Laternen über mehrere Bilder)
# ==============================================================================

## Läuft noch ein gestaffelter Neubau?
func busy() -> bool:
	return builder != null and builder.has_method("busy") and bool(builder.busy())


## Laufenden Neubau sofort fertig machen (Gelände, Tests, alles, was die fertigen Kacheln braucht)
func flush() -> void:
	if not busy():
		return
	var t := Time.get_ticks_usec()
	var fresh: Variant = builder.flush_roads()
	_job_ms += float(Time.get_ticks_usec() - t) / 1000.0
	_finish_job(fresh)


## Jedes Bild ein Häppchen, bis der Neubau steht
func _watch_job() -> void:
	if not busy():
		return
	if not _hooked:
		_job_ms = 0.0
		_job_max = 0.0
		_job_frames = 0
	_job_frame = Engine.get_process_frames()
	var tree: SceneTree = root.get_tree() if root != null and is_instance_valid(root) and root.is_inside_tree() else null
	if tree == null:
		flush()
		return
	if not _hooked:
		tree.process_frame.connect(_on_frame)
		_hooked = true


func _unwatch() -> void:
	if not _hooked:
		return
	_hooked = false
	var tree: SceneTree = root.get_tree() if root != null and is_instance_valid(root) and root.is_inside_tree() else null
	if tree != null and tree.process_frame.is_connected(_on_frame):
		tree.process_frame.disconnect(_on_frame)


func _on_frame() -> void:
	if root == null or not is_instance_valid(root) or not root.is_inside_tree() or not busy():
		_unwatch()
		return
	if Engine.get_process_frames() == _job_frame:
		return   # Bild der Übernahme: die hat schon Geometrie und Flächen gerechnet
	var t := Time.get_ticks_usec()
	var fresh: Variant = builder.step_roads(STEP_BUDGET_USEC)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	_job_ms += ms
	_job_max = maxf(_job_max, ms)
	_job_frames += 1
	if not _kept_previews.is_empty() and not (String(builder.job_stage()) in ["geometry", "faces", "mesh", "ground"]):
		_drop_kept_previews()   # die echten Kacheln stehen – das Vorschauband darf weg
	if not busy():
		_finish_job(fresh)


## Neubau fertig: Sichtweiten und Lichter der neuen Teile, Vorschaubänder weg, Messwerte
func _finish_job(fresh: Variant) -> void:
	_unwatch()
	var rect: Variant = builder.get("last_job_rect")
	_after_build(fresh if fresh is Array else [], rect if rect is Rect2 else Rect2())
	_drop_kept_previews()
	_issues = _compute_issues()
	last_job_ms = _job_ms
	last_job_step_max_ms = _job_max
	last_job_frames = _job_frames
	var parts: Variant = builder.get("last_job_parts")
	last_job_parts = parts if parts is Dictionary else {}
	_job_ms = 0.0
	_job_max = 0.0
	_job_frames = 0


func _drop_kept_previews() -> void:
	for node: Variant in _kept_previews:
		if node is Node and is_instance_valid(node):
			(node as Node).queue_free()
	_kept_previews.clear()


## Nach einem Neubau: Sichtweiten und Lichter der neuen Teile. made = was rebuild_roads liefert (Knoten), sonst die
## Kacheln des Straßenbauers; Lichter werden im Straßen-Teilbaum nachgetragen (add_lights überspringt Bekannte).
func _after_build(made: Variant, rect: Rect2) -> void:
	var fresh: Array = []
	if made is Array:
		fresh = made
	else:
		var mesher: Variant = builder.get("mesher")
		var tiles: Variant = (mesher as Object).get("tiles") if mesher is Object else null
		if tiles is Dictionary:
			for key: Variant in tiles:
				var tile: Variant = tiles[key]
				if tile is Dictionary:
					fresh.append_array((tile as Dictionary).values())
	for n: Variant in fresh:
		if n is Node and is_instance_valid(n) and (n as Node).is_inside_tree():
			LevelOfDetail.apply_to(n)
	if light_culler == null:
		return
	if made is Array:
		for n: Variant in made:
			if n is Node and is_instance_valid(n):
				light_culler.add_lights(n)
	elif streets_root != null and is_instance_valid(streets_root):
		light_culler.add_lights(streets_root)
	light_culler.invalidate(rect)


## Neu gebaute Häuser: Sichtweiten und Lichter. area = Grundrisse vorher/nachher (auch abgerissener Häuser – deren
## Lichter verschwinden, die Verteilung darum herum wird neu gerechnet).
func _after_houses(ids: Array, area := Rect2()) -> void:
	var rect := area
	var first := not area.has_area()
	for id: Variant in ids:
		var body := house_body(str(id))
		if body == null or not body.is_inside_tree():
			continue
		LevelOfDetail.apply_to(body)
		if light_culler != null:
			light_culler.add_lights(body)
		var at := Vector2(body.global_position.x, body.global_position.z)
		rect = Rect2(at, Vector2.ZERO) if first else rect.expand(at)
		first = false
	if light_culler != null and not first:
		light_culler.invalidate(rect.grow(LIGHT_MARGIN))


## Häuser, die an geänderten Straßen hängen, rücken mit: gleiche Stelle entlang der Straße (anchor.s), gleiche
## Straßenseite wie vorher, Tür wieder zur Straße. Nie gelöscht – steht ein Haus danach schief, meldet es ISSUES.
func _resnap(road_ids: PackedStringArray, changed_nodes := {}) -> void:
	if road_ids.is_empty() or not model.has_method("houses_anchored_to"):
		return
	var ids: Variant = model.houses_anchored_to(road_ids)
	var hb: Variant = builder.get("houses")
	if not (ids is PackedStringArray or ids is Array) or not (hb is Object) or not (hb as Object).has_method("snap_to_anchor"):
		return
	var house_list := houses()
	# Nur Häuser, in deren Umgebung sich etwas geändert hat (RESNAP_REACH) – die anderen landeten exakt wieder dort.
	# Das spart meist den Straßen-Neubau im Bild der Übernahme: Einrasten braucht das neue Flächenraster.
	var todo: Array[String] = []
	for id: Variant in ids:
		var h: Dictionary = house_list.get(str(id), {})
		if not h.is_empty() and _may_move(str(id), h, road_ids, changed_nodes):
			todo.append(str(id))
	_road_parts["resnap_anchored"] = ids.size()
	_road_parts["resnap_checked"] = todo.size()
	if todo.is_empty():
		return
	# snap_to_anchor liest die Gehweg-Hinterkante aus dem Flächenraster – nur um diese Häuser neu rastern
	var near := Rect2()
	for i in todo.size():
		var box := _resnap_reach(todo[i], house_list.get(todo[i], {}))
		near = box if i == 0 else near.merge(box)
	if builder.has_method("ensure_index_near"):
		builder.ensure_index_near(near)
	else:
		_call(builder, "ensure_index", [])
	for id in todo:
		var h: Dictionary = house_list.get(id, {})
		# Gleiche Stelle s entlang der Straße, gleiche Seite – {} = Straße gibt es nicht mehr (Haus bleibt stehen)
		var snap: Variant = hb.snap_to_anchor(model, builder.get("geo"), h)
		if not (snap is Dictionary) or not (snap as Dictionary).has("p"):
			continue
		var fields := {"p": _v2(snap["p"]), "yaw": float((snap as Dictionary).get("yaw", h.get("yaw", 0.0)))}
		if (snap as Dictionary).get("anchor") is Dictionary and not ((snap as Dictionary)["anchor"] as Dictionary).is_empty():
			fields["anchor"] = snap["anchor"]
		if _v2(h.get("p")).distance_to(fields["p"]) < 0.005 and is_equal_approx(float(h.get("yaw", 0.0)), float(fields["yaw"])):
			continue   # unverändert: kein Neubau
		if model.has_method("update_house"):
			model.update_house(str(id), fields)


## Kann Einrasten dieses Haus verschieben? Nein, wenn sein Ankerpunkt (Straße bei s, Richtung) derselbe ist wie im
## gezeigten Stand und keine geänderte Straße (Verlauf, Breite, Gehweg) und kein geänderter Knoten in RESNAP_REACH um
## Grundriss und Ankerpunkt liegt. Im Zweifel ja.
func _may_move(id: String, h: Dictionary, road_ids: PackedStringArray, changed_nodes: Dictionary) -> bool:
	if not model.has_method("anchor_frame"):
		return true
	var frame: Variant = model.anchor_frame(id)
	var old: Variant = _shown_anchor.get(id)
	if not (frame is Dictionary) or (frame as Dictionary).is_empty():
		return false   # Straße gibt es nicht mehr: snap_to_anchor ließe das Haus ohnehin stehen
	if not (old is Array):
		return true
	var point := _v2((frame as Dictionary).get("point"))
	var tangent := _v2((frame as Dictionary).get("tangent"))
	if point.distance_to(old[0]) > 1e-4 or tangent.distance_to(old[1]) > 1e-4:
		return true
	var reach := _resnap_reach(id, h)
	var node_list := nodes()
	for nid: Variant in changed_nodes:
		for p: Variant in [_node_pos.get(str(nid)), _node_p(node_list.get(str(nid)))]:
			if p is Vector2 and reach.has_point(p):
				return true
	var road_list := roads()
	for rid in road_ids:
		var near := false
		for box: Variant in [_road_box.get(rid), _boxes.get(rid)]:
			if box is Rect2 and (box as Rect2).intersects(reach):
				near = true
		if not near:
			continue
		var a := _points_in(_shown_lines.get(rid, PackedVector2Array()), reach)
		var b := _points_in(_lines.get(rid, PackedVector2Array()), reach)
		if a != b:
			return true
		if not a.is_empty() and _shown_attrs.get(rid) != _road_attrs(road_list.get(rid)):
			return true
	return false


## Was Einrasten dieses Hauses liest: Grundriss (alt und neu) und Ankerpunkt, RESNAP_REACH drumherum
func _resnap_reach(id: String, h: Dictionary) -> Rect2:
	var reach := _house_rect(h)
	var before: Variant = _house_box.get(id)
	if before is Rect2 and (before as Rect2).has_area():
		reach = reach.merge(before) if reach.has_area() else before
	if model.has_method("anchor_frame"):
		var frame: Variant = model.anchor_frame(id)
		if frame is Dictionary and (frame as Dictionary).has("point"):
			reach = reach.expand(_v2(frame["point"]))
	return reach.grow(RESNAP_REACH)


static func _points_in(line: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var wide := r.grow(4.0)   # Stützpunkte liegen höchstens 3 m auseinander: kein Segment quert r ohne Punkt daneben
	for p in line:
		if wide.has_point(p):
			out.append(p)
	return out


static func _road_attrs(road: Variant) -> Array:
	if not (road is Dictionary):
		return []
	return [(road as Dictionary).get("w"), (road as Dictionary).get("walk"), (road as Dictionary).get("preset"),
		(road as Dictionary).get("lanes")]


## Viertelkarte (Zellen) des aktuellen Modells – leer, wenn es keine gibt
func _district_cells_now() -> PackedByteArray:
	var d: Variant = model.get("districts") if model != null else null
	if d is Object:
		var cells: Variant = (d as Object).get("cells")
		if cells is PackedByteArray:
			return (cells as PackedByteArray).duplicate()
	return PackedByteArray()


## Welt-Rechteck der Viertel-Zellen, die vom gezeigten Stand abweichen (Rect2() = nichts geändert)
func _district_change() -> Rect2:
	var now := _district_cells_now()
	if now.is_empty() or now == _district_cells:
		return Rect2()
	var whole := Rect2(-MAP_HALF, -MAP_HALF, MAP_HALF * 2.0, MAP_HALF * 2.0)
	if now.size() != _district_cells.size():
		return whole
	var n := int(round(sqrt(float(now.size()))))
	var cell := MAP_HALF * 2.0 / float(n)
	var lo := Vector2i(n, n)
	var hi := Vector2i(-1, -1)
	for idx in now.size():
		if now[idx] != _district_cells[idx]:
			var ci := idx % n
			var cj := idx / n
			lo = Vector2i(mini(lo.x, ci), mini(lo.y, cj))
			hi = Vector2i(maxi(hi.x, ci), maxi(hi.y, cj))
	return Rect2(-MAP_HALF + float(lo.x) * cell, -MAP_HALF + float(lo.y) * cell,
		float(hi.x - lo.x + 1) * cell, float(hi.y - lo.y + 1) * cell)


## Shader-Karte der Verfalls-Shader neu bauen (billig: 90 x 90 Texel). Der Pinsel ruft das waehrend des Strichs auf,
## sync() am Ende, falls der Stand abweicht (UNDO, ESC mitten im Strich).
func publish_districts() -> void:
	DistrictDecay.publish(Config.half_blocks())
	_district_published = hash(_district_cells_now())


func _remember_all() -> void:
	_district_cells = _district_cells_now()
	_shown.clear()
	_node_pos.clear()
	_road_box.clear()
	_road_ends.clear()
	var node_list := nodes()
	for id: Variant in node_list:
		_shown["n:" + str(id)] = _sig("node", str(id), node_list[id])
		_node_pos[str(id)] = _node_p(node_list[id])
	var road_list := roads()
	_refresh_cache()
	_shown_lines = _lines.duplicate()
	_shown_attrs.clear()
	for id: Variant in road_list:
		var r: Dictionary = road_list[id]
		_shown["r:" + str(id)] = _sig("road", str(id), r)
		_road_ends[str(id)] = [str(r.get("a", "")), str(r.get("b", ""))]
		_shown_attrs[str(id)] = _road_attrs(r)
		if _boxes.has(str(id)):
			_road_box[str(id)] = _boxes[str(id)]
	var house_list := houses()
	_house_box.clear()
	_house_door.clear()
	_shown_anchor.clear()
	var frames: bool = model.has_method("anchor_frame")
	for id: Variant in house_list:
		_shown["h:" + str(id)] = _sig("house", str(id), house_list[id])
		_house_box[str(id)] = _house_rect(house_list[id])
		_house_door[str(id)] = _door_of(house_list[id])
		if frames:
			var frame: Variant = model.anchor_frame(str(id))
			if frame is Dictionary and not (frame as Dictionary).is_empty():
				_shown_anchor[str(id)] = [_v2(frame.get("point")), _v2(frame.get("tangent"))]
	_faces_key = var_to_str(model.get("faces"))


func _sig(kind: String, id: String, entry: Variant) -> Variant:
	if model.has_method("signature"):
		return model.signature(kind, id)
	return hash(var_to_str(entry))


func _compute_issues() -> Array:
	var list: Array = []
	if not ready():
		return list
	var geo: Variant = builder.get("geo")
	if geo is Object:
		if (geo as Object).has_method("run_checks"):
			geo.run_checks()   # aufgeschobene Prüfliste der Geometrie (FreeformBuilder rechnet sie erst jetzt)
		var found: Variant = (geo as Object).get("issues")
		if found is Array:
			list.append_array(found)
	var nav_check := lib("nav_check.gd")
	if nav_check != null and geo != null:
		var faces: Variant = builder.get("faces")
		var extra: Variant = nav_check.call("geometric_islands", geo, faces if faces is Dictionary else {}, model)
		if extra is Array:
			list.append_array(extra)
	list.append_array(_underground_issues())
	return list


## Probleme der Karte (Fußgänger-Inseln, unerreichbare Türen, zu kurze Verbindungen, spitze Einmündungen) –
## {severity, kind, id, pos, text}. Berechnet bei jeder Übernahme, nicht je Bild.
func issues() -> Array:
	return _issues


static func issue_pos(issue: Dictionary) -> Vector2:
	return _v2(issue.get("pos", Vector2.ZERO))


# ==============================================================================
#  VORSCHAU EINES STRICHS
# ==============================================================================

## Laufender Straßenstrich: Prüfung (lokal, über die Hashes von RoadGeometry) und Vorschauband im echten Material.
## Liefert {"severity": "ok"|"amber"|"red", "issues": Array, "text": String}. fields: eigener Querschnitt des Strichs
## ({"w", "walk"} wie CityModel.connect_stroke – CITY › ROADS, Regler ROAD / SIDEWALKS); leer = Vorgabe.
func preview_stroke(pts: PackedVector2Array, sharp: PackedInt32Array, preset_key: String, fields := {}) -> Dictionary:
	var out := {"severity": "ok", "issues": [], "text": ""}
	if not ready() or pts.size() < 2:
		clear_preview()
		return out
	_call(builder, "ensure_logic", [])   # der eben übernommene Strich gehört schon dazu
	var geo: Variant = builder.get("geo")
	if geo is Object and (geo as Object).has_method("validate_stroke"):
		var list: Variant = geo.validate_stroke(model, pts, sharp, preset_key, fields)
		if list is Array:
			out["issues"] = list
			var amber := ""
			for issue: Variant in list:
				if not (issue is Dictionary):
					continue
				var severity := String((issue as Dictionary).get("severity", "amber"))
				if severity == "red":
					out["severity"] = "red"
					if String(out["text"]) == "":
						out["text"] = String((issue as Dictionary).get("text", ""))
				elif amber == "":
					amber = String((issue as Dictionary).get("text", ""))
			if String(out["severity"]) != "red" and amber != "":
				out["severity"] = "amber"
				out["text"] = amber
	_show_ribbon(pts, sharp, preset_key, fields)
	return out


## Vorschauband im echten Straßenmaterial (RoadMesher.preview auf einem Einzel-Modell nur mit diesem Strich)
func _show_ribbon(pts: PackedVector2Array, sharp: PackedInt32Array, preset_key: String, fields := {}) -> void:
	var mesher: Variant = builder.get("mesher")
	var road_geometry := lib("road_geometry.gd")
	var cm := lib("city_model.gd")
	if not (mesher is Object) or road_geometry == null or cm == null or not (mesher as Object).has_method("preview"):
		return
	# Ein Einzel-Modell, einmal angelegt (CityModel._init würfelt die Bezirkskarte – nicht 30x je Sekunde), je
	# Vorschau geleert. Die Wörterbücher direkt leeren ist erlaubt, danach touch() (siehe city_model.gd Kopf).
	if _tmp_model == null:
		_tmp_model = cm.call("from_city", {"base": BASE_FREEFORM, "layout": empty_layout(ground_style())})
	var tmp: Variant = _tmp_model
	if not (tmp is Object) or not (tmp as Object).has_method("connect_stroke"):
		return
	(tmp.get("nodes") as Dictionary).clear()
	(tmp.get("roads") as Dictionary).clear()
	if tmp.has_method("touch"):
		tmp.touch()
	tmp.connect_stroke(pts, sharp, preset_key, 0.0, false, fields)
	var local_geo: Variant = road_geometry.call("build", tmp)
	if local_geo == null:
		return
	clear_preview()
	# RoadMesher.preview hängt das Band selbst unter root und hebt es schon um seine 3 cm an
	var node: Variant = mesher.preview(root, local_geo)
	if node is Node3D:
		_preview = node
		if _preview.get_parent() == null:
			root.add_child(_preview)


## keep_until_built: Das Band liegen lassen, bis der laufende Neubau seine Kacheln getauscht hat (Strich übernommen –
## sonst sähe man ein paar Bilder lang gar keine Straße)
func clear_preview(keep_until_built := false) -> void:
	if _preview != null and is_instance_valid(_preview):
		if keep_until_built and busy():
			_kept_previews.append(_preview)
		else:
			_preview.queue_free()   # nie free() mitten im Bild – der Renderer hält das Mesh evtl. noch
	_preview = null


# ==============================================================================
#  SPIELFELD (Rahmen im Editor)
# ==============================================================================
# Nutzerwunsch 2026-09-30: Das Spielfeld (CityModel.play_field – DIESELBE Rechnung wie nach F5, siehe city_model.gd
# SPIELFELD) wächst beim Zeichnen live mit und steht als dezenter Rahmen auf dem Boden: gestrichelte Linie, immer
# obenauf, und außen ein kurzer dunkler Verlauf wie das Dunkel hinter der Mauer im Spiel (mit Tiefentest – Häuser und
# Hügel verdecken ihn richtig). Der Editor baut weiter die GANZE Karte: Außerhalb zeichnen bleibt möglich (bis zur alten
# Kartenkante), nach der Übernahme folgt das Feld. Kosten: höchstens FIELD_EVERY-getaktet gerechnet – Modellteil
# zwischengespeichert (CityModel.content_rect), Missionsteil ein Durchlauf über Trupp/Figuren/Waffen/Zonen, gemalte
# Flächen nur nach einer Änderung; neu gezeichnet nur, wenn sich Feld, Zoomstufe oder Gelände ändern.

## Aus der Oberfläche je Bild (editor_ui._process): Feld nachrechnen (getaktet) und Rahmen nachziehen
func update_field(data: Dictionary, delta: float, cam_distance: float) -> void:
	if not ready():
		return
	_field_wait -= delta
	if _field_wait <= 0.0:
		_field_wait = FIELD_EVERY
		var cm := lib("city_model.gd")
		if cm != null and cm.has_method("play_field"):
			var city: Variant = data.get("city", {})
			var got: Variant = cm.call("play_field", model, city if city is Dictionary else {}, data, _painted_box(cm))
			if got is Rect2:
				field = got
		_field_terrain = hash(_terrain_key)
	_draw_field(cam_distance)


## Hüllrechteck der gemalten Flächen (SurfacePaint.cells, im Editor live gemalt) – nur nach einer Änderung neu gezählt
func _painted_box(cm: Script) -> Rect2:
	var cells := SurfacePaint.cells
	var key := hash(cells) if not cells.is_empty() else 0
	if key != _paint_hash:
		_paint_hash = key
		_paint_box = cm.call("painted_rect", cells, SurfacePaint.SIZE, SurfacePaint.CELL, SurfacePaint.HALF_EXTENT)
	return _paint_box


## Rahmen nachziehen. Zwei Teile, damit Zoomen billig bleibt: der dunkle Verlauf (ArrayMesh) entsteht nur neu, wenn
## sich Feld oder Gelände ändern; die gestrichelte Linie (ImmediateMesh, ~100 Striche) auch bei jeder Zoomstufe, weil
## Breite und Strichlänge mitwachsen. Höhen: außerhalb des Felds liegt nur offener Boden – flach 0, sonst die
## Dreiecksebene des Geländes (FreeformGround.height_tri, reine Rechnung). Vorher ging jeder Eckpunkt über das
## Flächenraster (Terrain.ground_at): gemessen 18 ms je Neuzeichnen, jetzt Bruchteile davon.
func _draw_field(cam_distance: float) -> void:
	if not field.has_area() or root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	var zoom := roundi(log(maxf(cam_distance, 1.0)) * 10.0)
	var shade_key := "%s|%d" % [field, _field_terrain]
	var key := "%s|%d" % [shade_key, zoom]
	if key == _field_drawn and _field_mesh != null and is_instance_valid(_field_mesh):
		return
	var heights: Variant = builder.get("heights") if builder != null else null
	var h: PackedFloat32Array = heights if heights is PackedFloat32Array else PackedFloat32Array()
	var ground: Script = lib("freeform_ground.gd") if not h.is_empty() else null
	if _field_mesh == null or not is_instance_valid(_field_mesh):
		_field_mesh = MeshInstance3D.new()
		_field_mesh.name = "PlayFieldFrame"
		_field_mesh.mesh = ImmediateMesh.new()
		_field_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_field_mesh.material_override = _frame_material(true, 7)
		root.add_child(_field_mesh)
		_field_shade = MeshInstance3D.new()
		_field_shade.name = "PlayFieldShade"
		_field_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_field_shade.material_override = _frame_material(false, 6)
		root.add_child(_field_shade)
	var corners := [field.position, Vector2(field.end.x, field.position.y), field.end, Vector2(field.position.x, field.end.y)]
	# 1. dunkler Verlauf außen: je Seite ein Trapez (Ecken auf Gehrung), auf Gelände alle 6 m unterteilt
	if not _field_drawn.begins_with(shade_key + "|"):
		var verts := PackedVector3Array()
		var colors := PackedColorArray()
		var outer := field.grow(FIELD_SHADE)
		var far := [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]
		var dark := Color(0.0, 0.0, 0.0, FIELD_SHADE_ALPHA)
		var clear := Color(0.0, 0.0, 0.0, 0.0)
		for s in 4:
			var i0: Vector2 = corners[s]
			var i1: Vector2 = corners[(s + 1) % 4]
			var o0: Vector2 = far[s]
			var o1: Vector2 = far[(s + 1) % 4]
			var steps := 1 if ground == null else maxi(1, ceili(o0.distance_to(o1) / 6.0))
			for k in steps:
				var f0 := float(k) / float(steps)
				var f1 := float(k + 1) / float(steps)
				var a := i0.lerp(i1, f0)
				var b := i0.lerp(i1, f1)
				var c := o0.lerp(o1, f1)
				var d := o0.lerp(o1, f0)
				for v: Array in [[a, dark], [b, dark], [c, clear], [a, dark], [c, clear], [d, clear]]:
					var p: Vector2 = v[0]
					verts.append(Vector3(p.x, _frame_y(ground, h, p) + 0.3, p.y))
					colors.append(v[1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_field_shade.mesh = mesh
	_field_drawn = key
	# 2. gestrichelte Linie genau auf dem Feldrand, immer obenauf; Breite und Strichlänge mit dem Zoom
	var m := _field_mesh.mesh as ImmediateMesh
	m.clear_surfaces()
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := Overlay.px_width(cam_distance, 2.0) * 0.5
	var dash := maxf(3.0, cam_distance * 0.018)
	for s in 4:
		var a: Vector2 = corners[s]
		var b: Vector2 = corners[(s + 1) % 4]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var nrm := Vector2(-dir.y, dir.x) * half
		var at := 0.0
		while at < length:
			var p := a + dir * at
			var q := a + dir * minf(at + dash, length)
			var yp := _frame_y(ground, h, p) + Overlay.LIFT
			var yq := _frame_y(ground, h, q) + Overlay.LIFT
			for v: Vector3 in [Vector3(p.x + nrm.x, yp, p.y + nrm.y), Vector3(q.x + nrm.x, yq, q.y + nrm.y),
					Vector3(q.x - nrm.x, yq, q.y - nrm.y), Vector3(p.x + nrm.x, yp, p.y + nrm.y),
					Vector3(q.x - nrm.x, yq, q.y - nrm.y), Vector3(p.x - nrm.x, yp, p.y - nrm.y)]:
				m.surface_set_color(FIELD_LINE)
				m.surface_add_vertex(v)
			at += dash * 2.0
	m.surface_end()


## Bodenhöhe am Feldrand und außerhalb (nur offener Boden): flach 0, auf Gelände die Dreiecksebene
static func _frame_y(ground: Script, h: PackedFloat32Array, p: Vector2) -> float:
	if ground == null:
		return 0.0
	return float(ground.call("height_tri", h, p.x, p.y))


## Material des Rahmens: unbeleuchtet, Vertexfarben, ohne Nebel; die Linie immer obenauf, der Verlauf mit Tiefentest
static func _frame_material(on_top: bool, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.no_depth_test = on_top
	mat.render_priority = priority
	return mat


# ==============================================================================
#  ABFRAGEN (Werkzeuge, Inspektor, Minikarte)
# ==============================================================================

## Mittellinien und Grundrisse je Modellstand zwischenspeichern (Zeigerbewegung fragt je Bild)
func _refresh_cache() -> void:
	if model == null:
		return
	var key := [model.get_instance_id(), revision(), roads().size(), houses().size()]
	if key == _cache_key:
		return
	_cache_key = key
	_lines.clear()
	_boxes.clear()
	_prints.clear()
	var node_list := nodes()
	var road_list := roads()
	for id: Variant in road_list:
		var r: Dictionary = road_list[id]
		var line := PackedVector2Array()
		if model.has_method("centerline"):
			var got: Variant = model.centerline(str(id))
			if got is PackedVector2Array:
				line = got
		if line.size() < 2:
			line = _control_line(r, node_list)
		_lines[str(id)] = line
		var walk := _walk(r)
		_boxes[str(id)] = bbox(line).grow(_road_w(r) * 0.5 + maxf(walk.x, walk.y) + 1.0)
	var house_list := houses()
	for id: Variant in house_list:
		_prints[str(id)] = footprint(house_list[id])


## Mittellinie aus Knoten und Formpunkten (nur falls CityModel.centerline fehlt): Catmull-Rom wie im Modell
func _control_line(r: Dictionary, node_list: Dictionary) -> PackedVector2Array:
	var ctrl := PackedVector2Array()
	var a: Variant = _node_p(node_list.get(str(r.get("a", ""))))
	var b: Variant = _node_p(node_list.get(str(r.get("b", ""))))
	if a is Vector2:
		ctrl.append(a)
	for p: Variant in r.get("pts", []):
		ctrl.append(_v2(p))
	if b is Vector2:
		ctrl.append(b)
	var sharp := PackedInt32Array()
	for i: Variant in r.get("sharp", []):
		sharp.append(int(i) + 1)
	return sample_curve(ctrl, sharp, 2.0)


func centerline(road_id: String) -> PackedVector2Array:
	_refresh_cache()
	return _lines.get(road_id, PackedVector2Array())


func all_lines() -> Dictionary:
	_refresh_cache()
	return _lines


func all_footprints() -> Dictionary:
	_refresh_cache()
	return _prints


## Nächste Straße zu p (innerhalb halber Breite + extra): {"id", "point", "tangent", "distance", "s"} oder {}
func road_near(p: Vector2, extra := 1.0) -> Dictionary:
	_refresh_cache()
	var road_list := roads()
	var best := {}
	var best_d := INF
	for id: String in _boxes:
		if not (_boxes[id] as Rect2).grow(extra).has_point(p):
			continue
		var r: Dictionary = road_list.get(id, {})
		var hit := closest_on(_lines[id], p)
		var d := float(hit.get("distance", INF))
		if d <= _road_w(r) * 0.5 + extra and d < best_d:
			best_d = d
			best = hit
			best["id"] = id
	return best


func road_at(p: Vector3) -> String:
	return String(road_near(Vector2(p.x, p.z), 1.0).get("id", ""))


## Steht p auf Fahrbahn, Kreuzung oder Gehweg – mit der ECHTEN Gehwegbreite jeder Straße? Erst das Flächenraster des
## Bauers (HouseBuilder.on_street: dieselbe Regel, mit der eingerastete Häuser vom Gehweg bleiben, samt Wendehämmern
## und Kreuzungen), sonst die Mittellinie gegen halbe Fahrbahn + Gehweg DIESER Seite.
func on_street(p: Vector2) -> bool:
	var hb: Variant = builder.get("houses") if builder != null else null
	if hb is Object and (hb as Object).has_method("on_street"):
		_call(builder, "ensure_index", [])
		return bool(hb.on_street(builder.get("geo"), p))
	_refresh_cache()
	var road_list := roads()
	for id: String in _boxes:
		if not (_boxes[id] as Rect2).has_point(p):
			continue
		var r: Dictionary = road_list.get(id, {})
		var hit := closest_on(_lines[id], p)
		if not hit.has("point"):
			continue
		var t: Vector2 = hit["tangent"]
		var walk := _walk(r)
		# Linke Normale wie im Modell: (t.y, −t.x), walk.x links von a -> b
		var left := (p - (hit["point"] as Vector2)).dot(Vector2(t.y, -t.x)) >= 0.0
		if float(hit["distance"]) < _road_w(r) * 0.5 + (walk.x if left else walk.y):
			return true
	return false


## Knoten innerhalb radius um p ("" = keiner)
func node_near(p: Vector2, radius: float) -> String:
	var best := ""
	var best_d := radius
	var node_list := nodes()
	for id: Variant in node_list:
		var q: Variant = _node_p(node_list[id])
		if q is Vector2:
			var d := (q as Vector2).distance_to(p)
			if d <= best_d:
				best_d = d
				best = str(id)
	return best


func node_pos(id: String) -> Vector2:
	var q: Variant = _node_p(nodes().get(id))
	return q if q is Vector2 else Vector2.INF


## Wie viele Straßen treffen sich an diesem Knoten?
func degree(node_id: String) -> int:
	var n := 0
	for r: Variant in roads().values():
		if str((r as Dictionary).get("a", "")) == node_id:
			n += 1
		if str((r as Dictionary).get("b", "")) == node_id:
			n += 1
	return n


func house_at(p: Vector3) -> String:
	_refresh_cache()
	var q := Vector2(p.x, p.z)
	for id: String in _prints:
		var poly: PackedVector2Array = _prints[id]
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(q, poly):
			return id
	return ""


## Fläche (Block) unter p – Index in RoadFaces, -1 = keine / unbekannt
func face_at(p: Vector3) -> int:
	_call(builder, "ensure_logic", [])
	var road_faces := lib("road_faces.gd")
	var faces: Variant = builder.get("faces") if builder != null else null
	if road_faces == null or not (faces is Dictionary):
		return -1
	return int(road_faces.call("face_at", (faces as Dictionary).get("faces", []), Vector2(p.x, p.z)))


## Ist die Fläche unter p umschlossen (ein Block) oder die Außenfläche?
func face_enclosed(index: int) -> bool:
	_call(builder, "ensure_logic", [])
	var faces: Variant = builder.get("faces") if builder != null else null
	if index < 0 or not (faces is Dictionary):
		return false
	var list: Array = (faces as Dictionary).get("faces", [])
	if index >= list.size() or not (list[index] is Dictionary):
		return false
	return not bool((list[index] as Dictionary).get("outer", false))


## Füllung der Fläche unter p: "paved" | "ground" | "grass" (Vorgabe: umschlossen gepflastert, außen Boden)
func face_fill(p: Vector2) -> String:
	var index := face_at(Vector3(p.x, 0.0, p.y))
	for entry: Variant in (model.get("faces") if model != null else []):
		if entry is Dictionary and face_at(_v3(_v2((entry as Dictionary).get("at")))) == index and index >= 0:
			return String((entry as Dictionary).get("fill", "paved"))
	return "paved" if face_enclosed(index) else "ground"


## Füllung setzen (nur innerhalb von mission_editor.city_edit aufrufen – ändert das Modell). fill "auto" nimmt die
## Vorgabe zurück. Ältere Einträge derselben Fläche erkennt RoadFaces (same_face).
func set_face_fill(target, p: Vector2, fill: String) -> void:
	var same := func(a: Vector2, b: Vector2) -> bool:
		var fa := face_at(_v3(a))
		return fa >= 0 and fa == face_at(_v3(b))
	if target.has_method("set_face_fill"):
		target.set_face_fill(p, fill, same)


## Abtastung eines noch nicht gebauten Strichs für die Vorschau – genau wie CityModel (Ausrundung scharfer Ecken)
func sample_stroke(pts: PackedVector2Array, sharp: PackedInt32Array, preset_key := "street") -> PackedVector2Array:
	if model != null and model.has_method("sample_stroke") and pts.size() >= 2:
		var got: Variant = model.sample_stroke(pts, sharp, preset_key)
		if got is PackedVector2Array and (got as PackedVector2Array).size() >= 2:
			return got
	return sample_curve(pts, sharp, 2.0)


# ==============================================================================
#  HÄUSER
# ==============================================================================

## HouseBuilder.snap: Haus an die nächste Straße (Tür zur Straße, Front an die Gehweg-Hinterkante, 90°-Stufen mit
## Zurückschieben) – {p, yaw, anchor, ok, severity, reason, deviation_deg}
func snap_house(cursor: Vector2, size: Vector3, door_side: int, yaw_hint := 0.0, ignore_id := "") -> Dictionary:
	var hb: Variant = builder.get("houses") if builder != null else null
	if hb is Object and (hb as Object).has_method("snap"):
		_call(builder, "ensure_index", [])   # snap liest Gehweg-Hinterkanten aus dem Flächenraster
		var got: Variant = hb.snap(model, builder.get("geo"), cursor, size, door_side, yaw_hint, ignore_id)
		if got is Dictionary:
			return got
	return {"p": cursor, "yaw": 0.0, "anchor": {}, "ok": true, "severity": "ok", "reason": "", "deviation_deg": 0.0}


## Grundriss eines Hauses (Welt x/z). HouseBuilder.footprint, sonst dieselbe Rechnung hier.
func footprint(house: Dictionary) -> PackedVector2Array:
	var hb := lib("house_builder.gd")
	if hb != null:
		var got: Variant = hb.call("footprint", house)
		if got is PackedVector2Array and (got as PackedVector2Array).size() >= 3:
			return got
	return rect_footprint(_house_p(house), float(house.get("yaw", 0.0)), _house_size(house), _door_side(house))


## Rechteck-Grundriss: size = [w entlang der Türwand, h, d]; Tür 0 = lokal +Z, 1 = +X, 2 = −Z, 3 = −X.
## Phase 1 baut in 90°-Stufen (round(yaw / 90) · 90), genau wie HouseBuilder.
static func rect_footprint(p: Vector2, yaw: float, size: Vector3, door_side: int) -> PackedVector2Array:
	var half := Vector2(size.x, size.z) * 0.5 if door_side % 2 == 0 else Vector2(size.z, size.x) * 0.5
	var turn := -deg_to_rad(roundf(yaw / 90.0) * 90.0)
	var out := PackedVector2Array()
	for c: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		out.append(p + c.rotated(turn))
	return out


## Richtung aus der Tür hinaus (Welt x/z)
static func door_dir(yaw: float, door_side: int) -> Vector2:
	var local: Vector2 = [Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0)][posmod(door_side, 4)]
	return local.rotated(-deg_to_rad(roundf(yaw / 90.0) * 90.0))


## Mitte der Türwand (Welt x/z)
static func door_point(p: Vector2, yaw: float, size: Vector3, door_side: int) -> Vector2:
	return p + door_dir(yaw, door_side) * size.z * 0.5


func house_body(id: String) -> Node3D:
	var body: Variant = _house_bodies().get(id)
	return body if body is Node3D and is_instance_valid(body) else null


func _house_bodies() -> Dictionary:
	var hb: Variant = builder.get("houses") if builder != null else null
	var bodies: Variant = (hb as Object).get("bodies") if hb is Object else null
	return bodies if bodies is Dictionary else {}


## Eintrag der Innenraumverwaltung (Etagen, Zutritt) zum Haus mit dieser Kennung – null, wenn nicht gebaut
func house_entry(id: String):
	var body := house_body(id)
	var interiors: Variant = city.get("interiors") if city != null else null
	if body == null or not (interiors is Object):
		return null
	var by_body: Variant = (interiors as Object).get("_by_body")
	return (by_body as Dictionary).get(body) if by_body is Dictionary else null


## Kennung eines Freiform-Hauses zu einem Innenraum-Eintrag ("" = Haus der Rasterstadt). HouseBuilder nennt den
## Körper "Building_H<id>".
static func house_id_of(entry) -> String:
	if entry == null or not is_instance_valid(entry.body):
		return ""
	var body_name := String(entry.body.name)
	return body_name.substr(10) if body_name.begins_with("Building_H") else ""


## Häuser, deren Grundriss ein Straßenstrich (pts, sharp) samt Gehwegen berühren würde
func houses_in_corridor(pts: PackedVector2Array, sharp: PackedInt32Array, half_width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := sample_stroke(pts, sharp)
	if line.size() < 2:
		return out
	_refresh_cache()
	var box := bbox(line).grow(half_width + 1.0)
	for id: String in _prints:
		var poly: PackedVector2Array = _prints[id]
		if poly.size() < 3 or not box.intersects(bbox(poly)):
			continue
		if poly_line_distance(poly, line) < half_width:
			out.append(id)
	return out


## Was mit diesen Häusern verloren ginge: Häuser, Personen darin, Zutrittsrechte auf sie
func losses(ids: PackedStringArray, data: Dictionary) -> Dictionary:
	_refresh_cache()
	var units := 0
	var access := 0
	var polys: Array = []
	for id in ids:
		polys.append(_prints.get(id, PackedVector2Array()))
	for unit: Variant in data.get("units", []):
		if not (unit is Dictionary):
			continue
		var pos: Variant = (unit as Dictionary).get("pos", [0, 0, 0])
		var q := Vector2(float(pos[0]), float(pos[2])) if pos is Array and (pos as Array).size() >= 3 else Vector2.INF
		for poly: PackedVector2Array in polys:
			if poly.size() >= 3 and Geometry2D.is_point_in_polygon(q, poly):
				units += 1
				break
		for entry: Variant in (unit as Dictionary).get("access", []):
			if entry is Dictionary and ids.has(String((entry as Dictionary).get("house", ""))):
				access += 1
			elif entry is Array and (entry as Array).size() >= 2:
				var at := Vector2(float(entry[0]), float(entry[1]))
				for poly: PackedVector2Array in polys:
					if poly.size() >= 3 and Geometry2D.is_point_in_polygon(at, poly):
						access += 1
						break
	return {"buildings": ids.size(), "units": units, "access": access}


## Ungefähre Größe des Layouts in Bytes (Schutz des Rückgängig-Verlaufs: große Karten = weniger Schnappschüsse)
func layout_weight() -> int:
	var points := 0
	for r: Variant in roads().values():
		var pts: Variant = (r as Dictionary).get("pts")
		if pts is PackedVector2Array:
			points += (pts as PackedVector2Array).size()
		elif pts is Array:
			points += (pts as Array).size()
	return nodes().size() * 80 + roads().size() * 260 + points * 24 + houses().size() * 330


# ==============================================================================
#  UNTERGRUND (Tunnel, Brücken, Kellereingänge, versiegelte Türen – Kopf)
# ==============================================================================

## Register der Durchgänge der gebauten Stadt (passages.gd) – null, solange es keines gibt
func passages():
	var p: Variant = builder.get("passages") if builder != null else null
	if not (p is Node) or not is_instance_valid(p):
		p = city.get("passages") if city != null else null
	return p if p is Node and is_instance_valid(p) else null


## Innenraumverwaltung der Stadt (BuildingInteriors) – null ohne Stadt
func interiors():
	var found: Variant = builder.get("interiors") if builder != null else null
	if not (found is Object) and city != null:
		found = city.get("interiors")
	return found if found is Object and is_instance_valid(found) else null


## Die drei Sammlungen der Durchgänge eines Modells (nur lesen): {"tunnels": [], "bridges": [], "entrances": []}
static func passage_lists(of_model) -> Dictionary:
	var out := {}
	var extra: Variant = of_model.get("extra") if of_model != null else null
	for kind: String in PASSAGE_KINDS:
		var list: Variant = (extra as Dictionary).get(kind, []) if extra is Dictionary else []
		out[kind] = list if list is Array else []
	return out


## Fingerabdruck der Sammlungen (Vergleich mit dem gebauten Stand)
func underground_sig() -> int:
	if model == null:
		return 0
	var lists := passage_lists(model)
	return hash(var_to_str([lists["tunnels"], lists["bridges"], lists["entrances"]]))


## Nach dem Abgleich der Häuser: Durchgänge neu, wenn die Sammlungen anders sind oder ein neu gebautes Haus an einem
## Durchgang hängt (sein Eintrag ist neu) – bzw. etwas abgelehnt ist (ein neuer Keller kann es jetzt erlauben). Ein Haus
## ohne Durchgang zu verschieben baut sie NICHT neu (gemessen ~15–45 ms je Neuaufbau – beim Ziehen eines Hauses je Schritt).
func _sync_underground(rebuilt: Array[String]) -> void:
	var sig := underground_sig()
	if sig == _ug_sig and not (not rebuilt.is_empty() and (not _ug_refused.is_empty() or _touches_any(rebuilt))):
		return
	_ug_sig = sig
	rebuild_underground()


## Hängt ein gezeichneter Durchgang an einem dieser Häuser – oder steht ein gebauter auf einem Eintrag, den es nicht mehr gibt?
func _touches_any(ids: Array[String]) -> bool:
	var lists := passage_lists(model)
	for kind: String in PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if not (d is Dictionary):
				continue
			for id in ids:
				if passage_touches(d, id):
					return true
	var p = passages()
	if p != null and p.has_method("info"):
		var known: Variant = p.get("_passages")
		if known is Dictionary:
			for key: Variant in (known as Dictionary).keys():
				var info: Variant = p.info(String(key))
				if not (info is Dictionary):
					continue
				for e: Variant in (info as Dictionary).get("ends", []):
					var entry: Variant = (e as Dictionary).get("entry") if e is Dictionary else null
					if entry is Object and not is_instance_valid((entry as Object).get("body")):
						return true
	return false


## Durchgänge ohne Bake neu aufbauen (CityUnderground.rebuild_live). Die Argumente gehen nach NAMEN hinein (call_by_names) –
## die Signatur legt city_underground.gd fest; liefert es ein neues Register, übernehmen es Bauer und Stadt.
func rebuild_underground() -> void:
	if not ready():
		return
	var started := Time.get_ticks_usec()
	var ctx: Variant = builder.get("_ctx")
	var materials: Variant = (ctx as Object).get("materials") if ctx is Object else null
	var result: Variant = call_by_names(CityUnderground, "rebuild_live", {"passages": passages(), "interiors": interiors(),
		"materials": materials, "model": model, "root": builder.get("root"), "navigation": builder.get("navigation"),
		"city": city, "builder": builder})
	if result is Node and is_instance_valid(result):
		builder.set("passages", result)
		if city != null:
			city.set("passages", result)
	underground_revision += 1
	_ug_refused = _refused_passages()
	last_underground_ms = float(Time.get_ticks_usec() - started) / 1000.0


## Statische Funktion method von script aufrufen, die Argumente nach ihren NAMEN aus values (ein führender Unterstrich zählt
## nicht). Hintere Argumente mit Vorgabe, die values nicht kennt, behalten ihre Vorgabe; fehlt die Funktion: null.
static func call_by_names(script: Script, method: String, values: Dictionary) -> Variant:
	if script == null:
		return null
	for info: Dictionary in script.get_script_method_list():
		if String(info.get("name", "")) != method:
			continue
		var params: Array = info.get("args", [])
		var defaults: Array = info.get("default_args", [])
		var optional_from := params.size() - defaults.size()
		var args: Array = []
		for i in params.size():
			var key := String((params[i] as Dictionary).get("name", "")).trim_prefix("_")
			if values.has(key):
				args.append(values[key])
			elif i >= optional_from:
				break
			else:
				args.append(null)
		return script.callv(method, args)
	return null


## Gezeichnete Durchgänge, die das Register NICHT angenommen hat: [{"kind", "id", "pos": Vector2}]
func _refused_passages() -> Array:
	var out: Array = []
	if model == null:
		return out
	var p = passages()
	var lists := passage_lists(model)
	for kind: String in PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if not (d is Dictionary):
				continue
			var id := String((d as Dictionary).get("id", ""))
			var known := false
			if p != null and kind == "entrances" and p.has_method("entrance_info"):
				known = not (p.entrance_info(id) as Dictionary).is_empty()
			elif p != null and kind != "entrances" and p.has_method("info"):
				known = not (p.info(id) as Dictionary).is_empty()
			if not known:
				out.append({"kind": kind, "id": id, "pos": _passage_pos(d)})
	return out


## Abgelehnte Durchgänge des letzten Aufbaus (Werkzeuge färben sie rot)
func refused_passages() -> Array:
	return _ug_refused


func is_refused(id: String) -> bool:
	for r: Dictionary in _ug_refused:
		if String(r.get("id", "")) == id:
			return true
	return false


## Erster Ort eines Durchgangs in Datei-Form (Prüfliste: dorthin fliegen)
func _passage_pos(d: Dictionary) -> Vector2:
	if d.has("p"):
		return _v2(d["p"])
	var pts: Variant = d.get("pts")
	if pts is PackedVector2Array and not (pts as PackedVector2Array).is_empty():
		return (pts as PackedVector2Array)[0]
	if pts is Array and not (pts as Array).is_empty():
		return _v2((pts as Array)[0])
	for end_key: String in ["a", "to"]:
		var end: Variant = d.get(end_key)
		if end is Dictionary:
			var h: Variant = houses().get(String((end as Dictionary).get("house", "")))
			if h is Dictionary:
				return _house_p(h)
	return Vector2.ZERO


## Prüfliste: abgelehnte Durchgänge und versiegelte Häuser ohne Weg hinein (Nutzerwunsch 2026-10-20: „manche Gebäude nur
## durch Tunnel zu erreichen“ – ohne Tunnel, Kiosk oder Brücke wäre so ein Haus eine Attrappe)
func _underground_issues() -> Array:
	var list: Array = []
	var words := {"tunnels": "TUNNEL", "bridges": "BRIDGE", "entrances": "STREET ENTRANCE"}
	for r: Dictionary in _ug_refused:
		list.append({"severity": "red", "kind": "underground", "id": "", "pos": r["pos"],
			"text": "%s %s IS NOT BUILT – CHECK BASEMENTS, FLOORS AND ITS WAY" % [words.get(r["kind"], "PASSAGE"), r["id"]]})
	var house_list := houses()
	for id: Variant in house_list:
		var h: Variant = house_list[id]
		if not (h is Dictionary) or not (h as Dictionary).has("sealed"):
			continue
		var entry = house_entry(str(id))
		if not sealed_covers((h as Dictionary)["sealed"], door_sides(entry, float((h as Dictionary).get("yaw", 0.0)))):
			continue
		if way_in_count(str(id)) > 0:
			continue
		list.append({"severity": "red", "kind": "sealed", "id": str(id), "pos": _house_p(h),
			"text": "HOUSE %s: NO WAY IN – ADD A TUNNEL, ENTRANCE OR BRIDGE" % str(id)})
	return list


## Wie viele Durchgänge führen in dieses Haus (Tunnel, Brücken, Kellerkiosks) – abgelehnte zählen nicht
func way_in_count(house_id: String) -> int:
	var n := 0
	var lists := passage_lists(model)
	for kind: String in PASSAGE_KINDS:
		for d: Variant in lists[kind]:
			if d is Dictionary and passage_touches(d, house_id) and not is_refused(String((d as Dictionary).get("id", ""))):
				n += 1
	return n


## Hängt dieser Durchgang (Datei-Form) am Haus ref (freie Karte: Kennung, Raster: Schlüssel "x,z")?
static func passage_touches(d: Dictionary, ref: String) -> bool:
	for end_key: String in ["a", "b", "to"]:
		var end: Variant = d.get(end_key)
		if end is Dictionary and String((end as Dictionary).get("house", "")) == ref:
			return true
	return false


## Deckt sealed ("all" | [Seiten]) jede Seite mit Tür ab? Ohne bekannte Türseiten zählen alle vier.
static func sealed_covers(sealed: Variant, sides: Array) -> bool:
	if sealed is String or sealed is StringName:
		return String(sealed) == "all"
	if not (sealed is Array) or (sealed as Array).is_empty():
		return false
	var want: Array = sides if not sides.is_empty() else [0, 1, 2, 3]
	for side: Variant in want:
		var found := false
		for s: Variant in sealed:
			if (s is int or s is float) and int(s) == int(side):
				found = true
				break
		if not found:
			return false
	return true


## Seiten (wie door.side: 0 = lokal +Z, 1 = +X, 2 = −Z, 3 = −X) mit einer Straßentür am gebauten Eintrag; yaw in Grad
## (Raster: 0). Leer ohne Eintrag.
static func door_sides(entry, yaw: float) -> Array:
	var out: Array = []
	if entry == null or not is_instance_valid(entry.body):
		return out
	var normals: Array = [entry.door_normal]
	for d: Variant in entry.extra_doors:
		if d is Dictionary:
			normals.append((d as Dictionary).get("normal", Vector3.ZERO))
	var shut: Variant = entry.get("sealed_doors")   # building_interiors: zugemauerte Türen stehen nur noch hier
	if shut is Array:
		for d: Variant in shut:
			if d is Dictionary:
				normals.append((d as Dictionary).get("normal", Vector3.ZERO))
	for n: Variant in normals:
		if n is Vector3 and (n as Vector3).length_squared() > 0.01:
			var side := side_of(yaw, Vector2((n as Vector3).x, (n as Vector3).z))
			if not out.has(side):
				out.append(side)
	return out


## Seite (wie door.side) eines Hauses mit Drehung yaw (Grad), deren Außenrichtung am nächsten an n liegt
static func side_of(yaw: float, n: Vector2) -> int:
	var best := 0
	var best_dot := -INF
	var dir := n.normalized()
	for i in 4:
		var d := door_dir(yaw, i).dot(dir)
		if d > best_dot:
			best_dot = d
			best = i
	return best


# ==============================================================================
#  GEOMETRIE (reine Hilfen)
# ==============================================================================

## Zentripetale Catmull-Rom-Kurve durch pts (x/z); an den Indizes in sharp bleibt eine Ecke. step = Abstand der
## Stützpunkte in m. Nur für Vorschau/Prüfungen im Editor – die echte Kurve rechnet CityModel.
static func sample_curve(pts: PackedVector2Array, sharp: PackedInt32Array, step := 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return pts.duplicate()
	# An Ecken in Stücke teilen: jedes Stück ist ein eigener Spline
	var cuts: Array[int] = [0]
	for i in sharp:
		if i > 0 and i < pts.size() - 1:
			cuts.append(i)
	cuts.append(pts.size() - 1)
	cuts.sort()
	for c in cuts.size() - 1:
		var piece := pts.slice(cuts[c], cuts[c + 1] + 1)
		var part := _catmull(piece, step)
		if not out.is_empty() and not part.is_empty():
			part.remove_at(0)
		out.append_array(part)
	return out


static func _catmull(ctrl: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	if n < 2:
		return ctrl.duplicate()
	out.append(ctrl[0])
	for i in n - 1:
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p0 := ctrl[i - 1] if i > 0 else p1 * 2.0 - p2
		var p3 := ctrl[i + 2] if i + 2 < n else p2 * 2.0 - p1
		var t0 := 0.0
		var t1 := t0 + maxf(sqrt(p0.distance_to(p1)), 0.001)
		var t2 := t1 + maxf(sqrt(p1.distance_to(p2)), 0.001)
		var t3 := t2 + maxf(sqrt(p2.distance_to(p3)), 0.001)
		var count := maxi(1, ceili(p1.distance_to(p2) / maxf(step, 0.25)))
		for k in range(1, count + 1):
			var t := lerpf(t1, t2, float(k) / float(count))
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
	return out


## Nächster Punkt auf einer Polylinie: {"point", "tangent", "distance", "s" (Bogenlänge), "index"}
static func closest_on(line: PackedVector2Array, p: Vector2) -> Dictionary:
	var best := {"distance": INF}
	var s := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < float(best["distance"]):
			var dir := (b - a).normalized() if a.distance_squared_to(b) > 0.000001 else Vector2.RIGHT
			best = {"point": q, "tangent": dir, "distance": d, "s": s + a.distance_to(q), "index": i}
		s += a.distance_to(b)
	return best


## Punkt und Richtung bei Bogenlänge s (geklemmt)
static func point_at(line: PackedVector2Array, s: float) -> Dictionary:
	var left := maxf(s, 0.0)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		if left <= length or i == line.size() - 2:
			var dir := (b - a) / length if length > 0.0001 else Vector2.RIGHT
			return {"point": a + dir * minf(left, length), "tangent": dir}
		left -= length
	return {"point": line[0] if not line.is_empty() else Vector2.ZERO, "tangent": Vector2.RIGHT}


static func length_of(line: PackedVector2Array) -> float:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	return total


static func bbox(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## Kleinster Abstand zwischen einem Vieleck und einer Polylinie (0 = sie schneiden sich / Linie liegt darin)
static func poly_line_distance(poly: PackedVector2Array, line: PackedVector2Array) -> float:
	var best := INF
	for p in line:
		if Geometry2D.is_point_in_polygon(p, poly):
			return 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		for k in poly.size():
			var c := poly[k]
			var d := poly[(k + 1) % poly.size()]
			if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
				return 0.0
			best = minf(best, Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c))
			best = minf(best, Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a))
	return best


static func _v2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Vector3:
		return Vector2((value as Vector3).x, (value as Vector3).z)
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


static func _v3(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)


static func _node_p(node: Variant) -> Variant:
	if node is Dictionary:
		return _v2((node as Dictionary).get("p", Vector2.ZERO))
	return null


static func _walk(road: Dictionary) -> Vector2:
	var w: Variant = road.get("walk", FALLBACK_PRESET["walk"])
	return w if w is Vector2 else _v2(w)


## Fahrbahnbreite einer Straße (gespeicherte Straßen tragen sie immer; sonst die Vorgabe)
static func _road_w(road: Dictionary) -> float:
	return float(road.get("w", FALLBACK_PRESET["w"]))


static func _house_p(house: Variant) -> Vector2:
	return _v2((house as Dictionary).get("p", Vector2.ZERO)) if house is Dictionary else Vector2.ZERO


static func _house_size(house: Dictionary) -> Vector3:
	var s: Variant = house.get("size", Vector3(8.0, 0.0, 12.0))
	if s is Vector3:
		return s
	if s is Array and (s as Array).size() >= 3:
		return Vector3(float(s[0]), float(s[1]), float(s[2]))
	return Vector3(8.0, 0.0, 12.0)


static func _door_side(house: Dictionary) -> int:
	var door: Variant = house.get("door", {})
	return int((door as Dictionary).get("side", 0)) if door is Dictionary else 0


static func _call(target: Variant, method: String, args: Array) -> Variant:
	if target is Object and (target as Object).has_method(method):
		return (target as Object).callv(method, args)
	return null
