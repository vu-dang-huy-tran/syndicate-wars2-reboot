extends RefCounted
## editor_world.gd – Was der Missionseditor über die gebaute Stadt wissen muss: Welches Haus steht an einer Stelle,
## wie viele Etagen hat es, wo liegt ein Fußboden, was trifft der Mauszeiger. Und die ETAGENANSICHT: ein Haus
## aufschneiden und eine Etage zeigen, ohne dass ein Agent darin steht.
##
## Etagen-Konvention der Mission (mission_data.gd): level 0 = Straße/Erdgeschoss, 1..floor_count-1 = Etagen,
## floor_count = Dach. Die Höhe steht trotzdem immer in pos.y – level sagt nur, WO das Ding gemeint ist.
##
## Die Etagenansicht nutzt building_interiors direkt (_show_floor, _set_cutaway). Das Haus kommt dabei NICHT in
## dessen Belegungsliste (_occupied): Deren 0,1-s-Takt schließt alles, was nicht von einem Agenten belegt ist –
## ohne Agenten läuft er im Editor gar nicht, und so bleibt die Ansicht allein in der Hand des Editors.
## AUSNAHME KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): Eine gezeigte Kellerebene steht für die
## Dauer der Ansicht in _occupied – nur so liefert building_interiors.underground_spaces() sie, und nur dann öffnet die
## UndergroundView des Editors (mission_editor, Editorkamera) den Boden darüber. Der Takt, der das wieder schließen würde,
## läuft im Editor nicht (keine Agenten, siehe oben); close_level trägt das Haus selbst wieder aus.
##
## KELLER IM EDITOR: Im Speicher stehen sie INTERN (levels.gd: B1 = 28, B2 = 29 – MissionData.normalize rechnet beim Laden
## um, save_file beim Speichern zurück auf -1/-2). Deshalb heißt „nichts offen“ nicht mehr -1 (das ist auf Platte und in
## der Anzeige BASEMENT 1), sondern CLOSED. Wer aus Versehen eine öffentliche Kellernummer (-1/-2) übergibt, landet über
## Levels.from_public trotzdem im richtigen Keller (clamp_level).

const Config = preload("res://scripts/config.gd")
const BuildingInteriors = preload("res://scripts/world/building_interiors.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Names = preload("res://scripts/data/names.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Levels = preload("res://scripts/world/levels.gd")
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")

## Treffer-Arten eines Klicks
const HIT_GROUND := "ground"
const HIT_ROOF := "roof"
const HIT_FLOOR := "floor"

## „Kein Haus offen“ (shown_level) und „schließen“ (mission_editor.show_level). Bewusst NICHT -1: das ist die öffentliche
## Nummer von BASEMENT 1. Jede Prüfung „shown_level >= 0“ (= etwas offen) bleibt richtig, weil alle Ebenen intern >= 0 sind.
const CLOSED := -99

var interiors: BuildingInteriors
var root: Node3D
## Haus, dessen Etage gerade gezeigt wird (null = keines) und welche (CLOSED = keine)
var shown_entry = null
var shown_level := CLOSED
## Haus, das wegen einer gezeigten Kellerebene in interiors._occupied steht (siehe Kopf) – null = keins
var _ug_entry = null


func _init(host: Node3D, building_interiors: BuildingInteriors) -> void:
	root = host
	interiors = building_interiors


# ==============================================================================
#  HÄUSER
# ==============================================================================

## Begehbares Haus, dessen Grundriss den Punkt enthält (nur x/z) – oder null.
func building_at(p: Vector3):
	var cell := Vector2i(roundi(p.x / Config.BLOCK_SPACING), roundi(p.z / Config.BLOCK_SPACING))
	var best = null
	for entry in interiors._by_cell.get(cell, []):
		if not is_instance_valid(entry.body):
			continue
		var c: Vector3 = entry.body.global_position
		if absf(p.x - c.x) < entry.size.x / 2.0 and absf(p.z - c.z) < entry.size.z / 2.0:
			# ineinander stehende Häuser (Turm auf Sockel): das höhere gewinnt
			if best == null or entry.size.y > best.size.y:
				best = entry
	return best


## Haus zu einem getroffenen Körper (Fassade, Dach, Aufsatz) – oder null
func building_of_body(collider: Object):
	var node := collider as Node
	for i in 4:
		if node == null:
			return null
		if interiors._by_body.has(node):
			return interiors._by_body[node]
		node = node.get_parent()
	return null


func base_y(entry) -> float:
	return entry.body.global_position.y - entry.size.y / 2.0


func top_y(entry) -> float:
	return entry.body.global_position.y + entry.size.y / 2.0


## Fußboden einer Etage in Weltkoordinaten. Das Dach (level >= floor_count) liegt auf der Dachplatte, ein Keller
## (intern 28/29) dort, wo building_interiors ihn baut (floor_world_y: Unterkante - 3,5 m bzw. - 6,5 m).
func level_y(entry, level: int) -> float:
	if Levels.is_basement(level):
		return interiors.floor_world_y(entry, level)
	if level >= int(entry.floor_count):
		if entry.rooftop:
			return interiors._floor_world_y(entry, level)
		return top_y(entry)
	return base_y(entry) + float(level) * Config.FLOOR_HEIGHT


## DIE EBENEN, die der Editor bei einem Haus anbietet, von unten nach oben: die Keller (tiefster zuerst, wie
## interiors.lift_stops – B2, B1), Erdgeschoss .. oberste Etage und immer das Dach (auch ohne Dachzugang: Wachposten).
## Etagenleiste, BILD AUF/AB, Inspektor und Prüfung gehen alle über diese eine Liste.
func levels(entry) -> Array[int]:
	var out: Array[int] = []
	if entry == null:
		return out
	for level: int in interiors.lift_stops(entry):
		if Levels.is_basement(level):
			out.append(level)
	for level: int in range(int(entry.floor_count) + 1):
		out.append(level)
	return out


## Wie viele Ebenen der Editor anbietet: Keller, Erdgeschoss .. oberste Etage, dazu das Dach
func level_count(entry) -> int:
	return levels(entry).size()


## Gibt es diese Ebene im Haus (für den Editor – das Dach immer)?
func has_level(entry, level: int) -> bool:
	if entry == null:
		return false
	if Levels.is_basement(level):
		return Levels.depth(level) <= interiors.basements_of(entry)
	return level >= 0 and level <= int(entry.floor_count)


## Eine gewünschte Ebene auf eine, die es gibt: öffentliche Kellernummer (-1/-2) -> intern, ein Keller, den das Haus nicht
## (mehr) hat -> der tiefste vorhandene, ohne Keller das Erdgeschoss; sonst Erdgeschoss .. Dach. CLOSED gibt es hier nicht
## (das fängt mission_editor.show_level vorher ab) – es wird wie jede andere negative Zahl als Keller gelesen.
func clamp_level(entry, level: int) -> int:
	if level < 0:
		level = Levels.from_public(level)
	if Levels.is_basement(level):
		var have := interiors.basements_of(entry) if entry != null else 0
		if have <= 0:
			return 0
		return Levels.basement(mini(Levels.depth(level), have))
	return clampi(level, 0, int(entry.floor_count) if entry != null else 0)


## DAS Etagenwort für jede Anzeige (Etagenleiste, 3D-Beschriftung, Inspektor, Zeiger, Statuszeile, Objektliste).
## Außerhalb eines Hauses heißt es STREET; drinnen ist level 0 das Erdgeschoss – nicht "STREET", sonst sah eine
## Person im Erdgeschoss aus, als stünde sie draußen (und verschwand im geschlossenen Haus).
## Keller (intern 28/29) heißen BASEMENT 1/2 (Levels.label) – vorher hätte die Dachregel „>= floor_count“ sie ROOF genannt.
static func level_name(entry, level: int) -> String:
	if entry == null:
		return "STREET"
	if Levels.is_basement(level):
		return Levels.label(level)
	if level <= 0:
		return "GROUND FLOOR"
	if level >= int(entry.floor_count):
		return "ROOF"
	return "FLOOR %d" % level


## Kennung eines Hauses wie im Spiel ("BLDG 7A21") – aus der Lage, also bei jedem Start dieselbe
func building_code(entry) -> String:
	if entry == null or not is_instance_valid(entry.body):
		return ""
	return "BLDG " + Names.building_id(entry.body.global_position)


## Ort eines Dings in Worten: "STREET" oder "BLDG 7356 · FLOOR 3" (Inspektor, Statuszeile, Missionsprüfung).
## In einem Tunnel (Kellerebene, außerhalb jedes Grundrisses): "BLDG 7356 · BASEMENT 1 · TUNNEL" – der Tunnel gehört zur
## Hälfte seines Hauses (building_for).
func place_text(pos: Vector3, level: int) -> String:
	var entry = building_at(pos)
	if entry == null:
		entry = building_for(pos, level)
		if entry == null:
			return "STREET"
		return building_code(entry) + " · " + level_name(entry, level) + " · TUNNEL"
	return building_code(entry) + " · " + level_name(entry, level)


## Haus, zu dem ein Ding mit dieser Ebene gehört: das Haus, dessen Grundriss den Punkt enthält – auf einer Kellerebene
## auch die Tunnelhälfte (Annex) eines Hauses, die ihn enthält. null = draußen.
func building_for(pos: Vector3, level: int):
	var entry = building_at(pos)
	if entry != null or not Levels.is_basement(level):
		return entry
	for candidate in interiors._by_cell.get(cell_at(pos), []):
		if is_instance_valid(candidate.body) and not tunnel_at(candidate, pos, level).is_empty():
			return candidate
	return null


## Steht ein Ding dieser Ebene IN diesem Haus – im Grundriss oder (Keller) in einer seiner Tunnelhälften?
func holds(entry, pos: Vector3, level: int) -> bool:
	if entry == null or not is_instance_valid(entry.body):
		return false
	var c: Vector3 = entry.body.global_position
	if absf(pos.x - c.x) < entry.size.x / 2.0 and absf(pos.z - c.z) < entry.size.z / 2.0:
		return true
	return Levels.is_basement(level) and not tunnel_at(entry, pos, level).is_empty()


## Tunnelhälfte (Annex aus building_interiors.add_annex) dieses Hauses auf dieser Ebene, die den Punkt enthält – {} = keine.
## Dieselbe Prüfung wie die Einordnung der Figuren im Spiel (_annex_holds: gedrehtes Rechteck, Höhenband um den Fußboden).
func tunnel_at(entry, pos: Vector3, level: int) -> Dictionary:
	if entry == null:
		return {}
	for annex: Dictionary in entry.annexes:
		if String(annex.get("kind", "")) == "tunnel" and int(annex.get("level", Levels.OUTSIDE)) == level \
				and BuildingInteriors._annex_holds(annex, pos):
			return annex
	return {}


## Kommen Agenten auf dieses Dach? Nur mit Dachzugang und Aufzug (building_interiors: entry.rooftop). Auf allen
## anderen Dächern sitzt fest, wer hinaufgestellt wird – für Wachposten gewollt, für Waffen und Zonen eine Falle.
func roof_reachable(entry) -> bool:
	return entry != null and bool(entry.rooftop)


## Kurzbeschreibung eines Hauses für Statuszeile und Inspektor ("BLDG 7356 · HIGH-RISE · 32 M · 10 FLOORS")
func describe(entry) -> String:
	if entry == null:
		return ""
	var type_key := String(entry.type_key)
	var kind := String(BuildingTypes.spec(type_key).get("name", "")) if type_key != "" else ""
	if kind == "":
		# Häuser ohne Bautyp (gewöhnliche Blockbebauung) oder ein Typ, den die Tabelle nicht kennt
		var names := {"TURM": "HIGH-RISE", "WOHNSILO": "HAB BLOCK", "KAUFHAUS": "DEPARTMENT STORE", "KLINIK": "CLINIC",
			"DATENFESTUNG": "DATA VAULT"}
		kind = String(names.get(type_key.to_upper(), type_key.to_upper())) if type_key != "" else "BUILDING"
	var roof := " + WALKABLE ROOF" if entry.rooftop else ""
	var floors := int(entry.floor_count)
	var below := interiors.basements_of(entry)
	if below > 0:
		roof += " + %d BASEMENT%s" % [below, "" if below == 1 else "S"]
	var text := "%s · %d M · %d FLOOR%s%s" % [kind, roundi(entry.size.y), floors, "" if floors == 1 else "S", roof]
	var code := building_code(entry)
	return code + " · " + text if code != "" else text


# ==============================================================================
#  ETAGENANSICHT
# ==============================================================================

## Etage level des Hauses zeigen (0 = Erdgeschoss, floor_count = Dach, intern 28/29 = Keller). Ein anderes offenes Haus
## schließt. Eine Ebene, die es nicht gibt, wird auf die nächste vorhandene geklemmt (clamp_level).
func show_level(entry, level: int) -> void:
	if entry == null:
		close_level()
		return
	if shown_entry != null and shown_entry != entry:
		close_level()
	level = clamp_level(entry, level)
	interiors._show_floor(entry, level)
	entry.occupied = true
	interiors._set_cutaway(entry, true)
	shown_entry = entry
	shown_level = level
	_sync_underground(entry if Levels.is_basement(level) else null, level)


func close_level() -> void:
	if shown_entry == null:
		_sync_underground(null, CLOSED)
		return
	var entry = shown_entry
	shown_entry = null
	shown_level = CLOSED
	_sync_underground(null, CLOSED)   # auch für ein abgerissenes Haus: der Schnitt im Boden geht zu
	# Abgerissenes Haus (freie Karte: jeder Abgleich baut Häuser NEU, HouseBuilder hängt den alten Körper aus und gibt
	# ihn erst am Bildende frei): nicht mehr zuklappen – das Zuklappen startete einen Überblend-Tween über Teile, die
	# im selben Bild verschwinden, und der liefe danach auf freigegebene Knoten.
	if not is_instance_valid(entry.body) or not (entry.body as Node).is_inside_tree():
		return
	entry.occupied = false
	interiors._set_cutaway(entry, false)
	if entry.shown_floor >= 0 and entry.floors.has(entry.shown_floor):
		interiors._park_detail(entry.floors[entry.shown_floor])


## Gezeigte Kellerebene bei building_interiors anmelden (entry = null: abmelden), damit underground_spaces() sie liefert und
## die UndergroundView des Editors den Boden darüber aufschneidet (siehe Kopf). underground_changed feuert über
## _check_underground nur, wenn sich die Menge der Räume wirklich geändert hat.
func _sync_underground(entry, level: int) -> void:
	if entry == null and _ug_entry == null:
		return   # nichts angemeldet und nichts anzumelden (gewöhnliche Etagen)
	if _ug_entry != null and _ug_entry != entry:
		interiors._occupied.erase(_ug_entry)
	_ug_entry = entry
	if entry != null:
		interiors._occupied[entry] = {level: true}
	interiors._check_underground()


## Etage bauen, ohne sie zu zeigen (Wegpunkte/Waffen in Etagen brauchen den Fußboden zum Anzeigen nicht, aber
## die Ansicht beim Auswählen)
func ensure_level(entry, level: int) -> void:
	if entry != null and level > 0:
		interiors._ensure_floor(entry, clamp_level(entry, level))


# ==============================================================================
#  WAS TRIFFT DER ZEIGER?
# ==============================================================================

## Platzierungspunkt unter dem Mauszeiger. Liefert {} oder
## {"pos": Vector3, "level": int, "entry": Entry|null, "kind": HIT_*, "normal": Vector3}.
## Ist ein Haus aufgeschnitten, liegt jeder Klick auf seinen Grundriss auf der gezeigten Etage.
## Zusätzliche Schlüssel (pos/level/kind bleiben davon unberührt, Ziehen und Stadtwerkzeuge merken nichts):
##   "reachable": bool          bei Dachtreffern – kommen Agenten da hinauf? (roof_reachable)
##   "facade": Entry, "facade_level": int   Klick auf eine Hauswand oberhalb des Erdgeschosses: welche Etage dahinter
##                              liegt. Die Platzier-Werkzeuge öffnen damit diese Etage, statt die Figur vor die Tür
##                              auf den Gehweg zu stellen.
##   "tunnel": String           Treffer im aufgeschnittenen Teil einer Tunnelhälfte des gezeigten Kellers (Kennung des
##                              Durchgangs); level ist dann die Kellerebene, entry das Haus, dem die Hälfte gehört.
## KELLER (intern 28/29): Ist einer offen, liegt sein Fußboden unter der Straße – Schritt 1 trifft ihn trotzdem zuerst.
## Ein Bodentreffer, der für die Kamera weggeschnitten ist (Grube, UndergroundView.is_cut), zählt dann nicht.
func pick(camera: Camera3D, screen: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var cellar := false   # eine Kellerebene ist offen: Bodentreffer im Schnitt zählen nicht (siehe 2.)
	# 1. Aufgeschnittenes Haus: Ebene der gezeigten Etage. Ein KELLER genauso – die Ebene liegt 3,5 / 6,5 m unter der Straße
	# (level_y), der Strahl trifft sie also durch den aufgeschnittenen Boden hindurch, bevor die Stadtgeometrie gefragt wird.
	if shown_entry != null and is_instance_valid(shown_entry.body) and shown_level >= 0:
		cellar = Levels.is_basement(shown_level)
		var y := level_y(shown_entry, shown_level)
		if absf(dir.y) > 0.0001:
			var t := (y - from.y) / dir.y
			if t > 0.0:
				var p := from + dir * t
				var c: Vector3 = shown_entry.body.global_position
				var hx: float = shown_entry.size.x / 2.0 - 0.4
				var hz: float = shown_entry.size.z / 2.0 - 0.4
				if absf(p.x - c.x) <= hx and absf(p.z - c.z) <= hz:
					var kind := HIT_ROOF if not cellar and shown_level >= int(shown_entry.floor_count) else HIT_FLOOR
					var inside := {"pos": Vector3(p.x, y, p.z), "level": shown_level, "entry": shown_entry, "kind": kind,
						"normal": Vector3.UP}
					if kind == HIT_ROOF:
						inside["reachable"] = roof_reachable(shown_entry)
					return inside
		if cellar:
			# TUNNELHÄLFTEN des gezeigten Kellers: nur der Teil, der gerade aufgeschnitten zu sehen ist (UndergroundView.is_cut –
			# ein langer Tunnel zeigt nur ein Fenster), auf der Fußbodenhöhe der Hälfte. "tunnel" = Kennung des Durchgangs.
			var hit_tunnel := _pick_tunnel(from, dir)
			if not hit_tunnel.is_empty():
				return hit_tunnel
	# 2. Stadtgeometrie
	var space := root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var exclude: Array[RID] = []
	var facade := {}   # Etage hinter einer getroffenen Wand (siehe oben), wird an den Bodentreffer gehängt
	for attempt in 6:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var at: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		var collider: Object = hit["collider"]
		var entry = building_of_body(collider)
		if entry != null and entry == shown_entry:
			# das aufgeschnittene Haus selbst ist durchsichtig – weiter durch
			exclude.append(hit["rid"])
			continue
		if normal.y > 0.7:
			if entry != null and at.y > base_y(entry) + 2.0:
				return {"pos": at, "level": int(entry.floor_count), "entry": entry, "kind": HIT_ROOF, "normal": normal,
					"reachable": roof_reachable(entry)}
			var holder = building_at(at)
			if holder != null and at.y > base_y(holder) + 2.0 and absf(at.y - top_y(holder)) < 1.5:
				return {"pos": at, "level": int(holder.floor_count), "entry": holder, "kind": HIT_ROOF, "normal": normal,
					"reachable": roof_reachable(holder)}
			if cellar and UndergroundView.is_cut(at):
				# Der Boden ist hier für die Kamera weggeschnitten (man sieht in die Grube, auf Grubenwand oder Erde): Die
				# Kollision der Straße liegt noch da, aber ein Klick dorthin meinte nicht die unsichtbare Straße.
				return {}
			return {"pos": at, "level": 0, "entry": null, "kind": HIT_GROUND, "normal": normal}
		# Fassade oder Wand: Fußpunkt vor der Wand auf dem Boden (dorthin will man etwas stellen, nicht in die Luft).
		# Liegt der Treffer über dem Erdgeschoss eines begehbaren Hauses, meinte der Klick eher die Etage dahinter –
		# das sagt der Treffer zusätzlich (ein Klick unten an der Wand setzt weiter vor die Tür).
		var wall = entry if entry != null else building_at(at - normal * 0.3)
		if wall != null and wall != shown_entry and at.y > base_y(wall) + Config.FLOOR_HEIGHT:
			facade = {"facade": wall, "facade_level": _facade_level(wall, at.y)}
		var foot := at + Vector3(normal.x, 0.0, normal.z).normalized() * 0.8
		var down := PhysicsRayQueryParameters3D.create(Vector3(foot.x, at.y + 0.5, foot.z), Vector3(foot.x, -50.0, foot.z),
			Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
		var ground := space.intersect_ray(down)
		if not ground.is_empty():
			var result := {"pos": ground["position"], "level": 0, "entry": null, "kind": HIT_GROUND, "normal": Vector3.UP}
			result.merge(facade)
			return result
		break
	# 3. Nichts getroffen (außerhalb der Stadt): Ebene in Geländehöhe unter dem Stadtmittelpunkt – grob, aber nie im Hang
	if absf(dir.y) > 0.0001:
		var t := (Terrain.height_at(0.0, 0.0) - from.y) / dir.y
		if t > 0.0:
			var p := from + dir * t
			p.y = Terrain.ground_at(p.x, p.z)
			var result := {"pos": p, "level": 0, "entry": null, "kind": HIT_GROUND, "normal": Vector3.UP}
			result.merge(facade)
			return result
	return {}


## Treffer auf dem Boden einer Tunnelhälfte des gezeigten Kellers (siehe pick, Schritt 1) – {} = keiner. Je Hälfte die Ebene
## ihres Fußbodens; zählt nur, was die UndergroundView gerade aufgeschnitten zeigt. Der nächste Treffer gewinnt.
func _pick_tunnel(from: Vector3, dir: Vector3) -> Dictionary:
	if absf(dir.y) <= 0.0001:
		return {}
	var best := {}
	var best_t := INF
	for annex: Dictionary in shown_entry.annexes:
		if String(annex.get("kind", "")) != "tunnel" or int(annex.get("level", Levels.OUTSIDE)) != shown_level:
			continue
		var y := float(annex.get("floor_y", 0.0))
		var t := (y - from.y) / dir.y
		if t <= 0.0 or t >= best_t:
			continue
		var p := from + dir * t
		if not BuildingInteriors._annex_holds(annex, p) or not UndergroundView.is_cut(p):
			continue
		best_t = t
		best = {"pos": Vector3(p.x, y, p.z), "level": shown_level, "entry": shown_entry, "kind": HIT_FLOOR,
			"normal": Vector3.UP, "tunnel": String(annex.get("passage", ""))}
	return best


## Bodenpunkt unter dem Zeiger OHNE Häuser (Straßen zeichnen, Häuser setzen auf Freiform-Karten): nur LAYER_GROUND
## (Boden, Pflaster) – ein Haus im Weg verdeckt den Punkt dahinter nicht. Liefert {} oder {"pos", "normal"}.
## Ohne Treffer (Kartenrand, Asphalt ohne Kollision über einem Loch): Ebene in Geländehöhe.
func pick_ground(camera: Camera3D, screen: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var space := root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0, Config.LAYER_GROUND)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		at.y = maxf(at.y, Terrain.ground_at(at.x, at.z))
		return {"pos": at, "normal": hit["normal"], "level": 0, "entry": null, "kind": HIT_GROUND}
	if absf(dir.y) > 0.0001:
		var t := (Terrain.height_at(0.0, 0.0) - from.y) / dir.y
		if t > 0.0:
			var p := from + dir * t
			p.y = Terrain.ground_at(p.x, p.z)
			return {"pos": p, "normal": Vector3.UP, "level": 0, "entry": null, "kind": HIT_GROUND}
	return {}


## Etage hinter einer Wandhöhe. Über der obersten Etage (massiver Aufsatz der Türme über 72 m) bleibt es die
## oberste – das Dach öffnet nur ein Klick aufs Dach selbst.
func _facade_level(entry, y: float) -> int:
	return clampi(floori((y - base_y(entry)) / Config.FLOOR_HEIGHT), 0, int(entry.floor_count) - 1)


## Haus unter dem Zeiger (Fassade oder Dach) – für die Auswahl eines Hauses (Etagenansicht)
func pick_building(camera: Camera3D, screen: Vector2):
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var space := root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0, Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return null
	var entry = building_of_body(hit["collider"])
	if entry == null:
		entry = building_at(hit["position"])
	return entry


## Wie pick_building, sagt aber auch, WO das Haus getroffen wurde: {"entry", "at", "level"} oder {} bei keinem Haus.
## level = floor_count bei einem Dachtreffer, die Etage hinter der Wand bei einem Fassadentreffer, sonst 0 –
## so öffnet ein Klick auf die Wand im 5. Stock gleich den 5. Stock statt des Erdgeschosses.
func pick_building_hit(camera: Camera3D, screen: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var space := root.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0, Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {}
	var at: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var entry = building_of_body(hit["collider"])
	if entry == null:
		# Der Trefferpunkt liegt genau auf der Wand – ein Stück hinein, damit der Grundriss ihn sicher enthält
		entry = building_at(at - normal * 0.3)
	if entry == null:
		entry = building_at(at)
	if entry == null:
		return {}
	var level := 0
	if at.y > top_y(entry) - 1.0:
		level = int(entry.floor_count)
	elif normal.y <= 0.7:
		level = _facade_level(entry, at.y)
	return {"entry": entry, "at": at, "level": level}


## Block (gx, gz) unter einem Weltpunkt
static func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / Config.BLOCK_SPACING), roundi(p.z / Config.BLOCK_SPACING))


static func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * Config.BLOCK_SPACING, 0.0, cell.y * Config.BLOCK_SPACING)


## Liegt die Zelle im bebaubaren Stadtraster und ist kein Wahrzeichen?
static func cell_editable(cell: Vector2i) -> bool:
	var half := Config.half_blocks()
	if absi(cell.x) > half or absi(cell.y) > half:
		return false
	return Districts.landmark_at(cell.x, cell.y).is_empty()
