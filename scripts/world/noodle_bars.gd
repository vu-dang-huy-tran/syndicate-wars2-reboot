extends RefCounted
## noodle_bars.gd – DIE NUDELBARS DER STADT als Ort der Mittagspause. Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem
## Lab und essen in der Noodle Bar und kehren wieder ins Labor.“ – „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“
## Der Zeitplan steht in breaks.gd, die Haltung in break_poses.gd; hier steht, WO man isst und wer gerade welchen Platz hat.
##
## WAS EINE NUDELBAR IST: der kleine Straßentyp "nudelbar" (building_types.gd SMALL, Leuchtschrift NOODLE BAR, Lampions und
## warmes Tresenband an der Front aus building_builder._add_noodle_front). Gewürfelt im Stadtbau (Viertel mit "nudelbar" in
## small_types), als Blockvorgabe {"small": "nudelbar"} oder als freies Haus dieses Typs. Erkannt am Gebäudeeintrag
## (building_interiors.Entry.type_key) – nur ein BEGEHBARES Haus hat einen Eintrag.
##
## ZWEI SORTEN PLÄTZE (reserve_spot):
##   DRINNEN: Hocker am Nudeltresen, Stehtische, Wandleiste – eingerichtet von interior_kit._furnish_nudelbar, als Meta
##     EAT_META am Etagenknoten des Erdgeschosses (lokal; hier in die Welt gerechnet). Nur für Figuren, die drinnen laufen
##     können (Etagennavigation, NAV_LAYER_INTERIOR) UND von building_interiors beobachtet werden (watch_resident/watch_extra –
##     nur die wechseln an der Tür auf die Etagenkarte): Laborpersonal, Bewohner, Wachen der Zentralen. Fehlt das Erdgeschoss
##     noch, baut reserve_spot es (building_interiors._ensure_floor – ein kleiner Laden, ein paar Millisekunden, einmal).
##   DRAUSSEN: Stehplätze auf dem Gehweg vor der NUDELFRONT (die erste Straßenseite zur Kamera, an der das Tresenband leuchtet –
##     building_builder legt es auf detail_sides[0]; ohne sie die Haustür), STREET_OUT vor der Fassade, mindestens STREET_DOOR_GAP
##     neben der Tür, Blick zum Laden; die Schale bleibt in der Hand (kein "rest"). Für jeden – Passanten (nur Gehweg) essen
##     immer hier. Beim ersten Vergeben wird der Platz einmal auf das Gehweg-Netz geprüft (closest_point + is_walkway, je ~0,7 ms,
##     danach gemerkt).
## Ein Platz, auf dem gerade irgendwer steht (Kundschaft von floor_crowd), wird übersprungen (OCCUPIED_R).
##
## PLATZ (Rückgabe von reserve_spot, alles Welt): {"pos", "facing", "seat", "seat_h", "floor" (0), "counter" (Tresen-/Tischpunkt
## bzw. Fassadenpunkt in Tresenhöhe), "rest" (Ablage der Schale oder Vector3.INF = in der Hand), "inside", "kind" ("stool" |
## "table" | "ledge" | "street"), "entry", "key"} – genau die Form, die BreakPoses.start(person, "lunch", spot) liest.
## "pos" kann bei Hockern ein paar Dezimeter in der Aussparung des Tresens liegen: Die Navigation endet davor, BreakPoses setzt
## das Bild auf den Hocker (OFFSET_MAX) – Ankunft also mit ~0,8 m Toleranz prüfen.
##
## BUCHFÜHRUNG: je Platz höchstens eine Person (reserve/release), Esser (start_eating/stop_eating – ruft BreakPoses). Gemerkt
## werden nur instance_ids; Tote, Freigegebene und Plätze einer früheren Stadt fallen beim nächsten Vergeben heraus (_purge).
## Kein Knoten, kein _process, kein Würfel.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
## Gebäudeverwaltung (Walker.interiors), Türpunkt, Kennung – wie Pfandhaus und Labor
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
## Eine Nudelbar, die der Spieler zu seinem HQ gemacht hat (player_hq.gd), bedient keine Gäste mehr
const PlayerHq = preload("res://scripts/world/player_hq.gd")

const TYPE_KEY := "nudelbar"
const TITLE := "NOODLE BAR"
## Meta am Etagenknoten des Erdgeschosses (= interior_kit.EAT_SPOTS_META)
const EAT_META := "eat_spots"
## Luftlinie mal so viel = geschätzter Fußweg (für max_dist, ohne Wegsuche)
const WALK_FACTOR := 1.3
## Straßenseiten, die zur Kamera zeigen (= building_builder.VISIBLE_SIDES): an der ersten davon liegt die Nudelfront
const VISIBLE_SIDES := [Vector3.RIGHT, Vector3.BACK]
const STREET_OUT := 1.35         # Stehplatz vor der Fassade (Körpermitte)
const STREET_DOOR_GAP := 1.45    # mindestens so weit neben der Türmitte
const STREET_PITCH := 0.8
const STREET_BEYOND := 0.35      # so weit dürfen die äußeren Plätze über die Hausecke hinaus
const STREET_MAX := 4
const STREET_SNAP := 0.6         # Gehweg-Punkt höchstens so weit vom Wunschplatz
const BAND_H := 0.75             # Höhe des Tresenbands an der Front
const OCCUPIED_R := 0.45
const BARS_RESCAN_MS := 5000

static var _bar_ids: Array[int] = []
static var _bars_owner := 0
static var _bars_count := -1
static var _bars_at := 0
static var _street := {}         # Entry-instance_id -> Array[Dictionary] (Stehplätze draußen, Welt; "checked"/"ok" nach Prüfung)
static var _reserved := {}       # Platzschlüssel -> Person-instance_id
static var _by_person := {}      # Person-instance_id -> Platzschlüssel
static var _eating := {}         # Person-instance_id -> Platz
static var _spot_pos := {}       # Platzschlüssel -> Weltpunkt (für near_taken)


## Ist dieser Gebäudeeintrag eine Nudelbar (und steht er noch)?
static func bar_of(entry) -> bool:
	if entry == null or not is_instance_valid(entry) or not ("type_key" in entry):
		return false
	if str((entry as Object).get("type_key")) != TYPE_KEY:
		return false
	var body: Variant = (entry as Object).get("body")
	return body != null and is_instance_valid(body) and body is Node3D and not PlayerHq.is_hq(entry)


static func is_bar(entry) -> bool:
	return bar_of(entry)


## Alle Nudelbars der Stadt (Gebäudeeinträge); [] ohne Stadt. Zwischenspeicher wie Pawnshops.shops_in.
static func bars() -> Array:
	var inside: Variant = CyberLabs.interiors()
	if inside == null:
		_bar_ids.clear()
		_bars_owner = 0
		_bars_count = -1
		return []
	return bars_in(inside)


static func bars_in(inside: Object) -> Array:
	var out: Array = []
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		return out
	var entries: Array = inside.get("entries")
	var now := Time.get_ticks_msec()
	if inside.get_instance_id() != _bars_owner or entries.size() != _bars_count or now - _bars_at >= BARS_RESCAN_MS:
		if inside.get_instance_id() != _bars_owner:
			_street.clear()
		_bars_owner = inside.get_instance_id()
		_bars_count = entries.size()
		_bars_at = now
		_bar_ids.clear()
		for entry: Variant in entries:
			if bar_of(entry):
				_bar_ids.append((entry as Object).get_instance_id())
	for id: int in _bar_ids:
		var entry: Object = instance_from_id(id)
		if entry != null and bar_of(entry):
			out.append(entry)
	return out


## Haupttür (Bodenhöhe) – wie CyberLabs.door_of.
static func door_of(entry) -> Vector3:
	return CyberLabs.door_of(entry)


## Die nächste Nudelbar mit freiem Platz, deren geschätzter Fußweg (Luftlinie zur Haupttür mal WALK_FACTOR) höchstens max_dist
## ist: {"entry", "distance" (Luftlinie), "walk" (geschätzter Fußweg), "door", "code" ("3F9A")}; {} = keine.
## person (frei): nur Bars mit einem Platz, den DIESE Person nehmen kann (drinnen nur, wer drinnen laufen darf).
static func nearest(from: Vector3, max_dist := 250.0, person = null) -> Dictionary:
	var best := {}
	var best_distance := INF
	for entry: Variant in bars():
		var door := door_of(entry)
		var distance := Vector2(door.x - from.x, door.z - from.z).length()
		if distance * WALK_FACTOR > max_dist or distance >= best_distance:
			continue
		if not _has_room(entry, person):
			continue
		best_distance = distance
		best = {"entry": entry, "distance": distance, "walk": distance * WALK_FACTOR, "door": door}
	if not best.is_empty():
		best["code"] = CyberLabs.code_of(best["entry"])
	return best


## Einen Platz in dieser Nudelbar für person vergeben (eine Person hat höchstens einen; ein alter wird frei). where: "inside",
## "street" oder "" = selbst wählen (drinnen, wenn er drinnen laufen kann und beobachtet wird, sonst draußen; drinnen voll ->
## draußen). {} = voll.
static func reserve_spot(entry, person, where := "") -> Dictionary:
	if not bar_of(entry) or person == null or not is_instance_valid(person) or not (person is Node3D):
		return {}
	_purge()
	release_spot(person)
	var inside_ok := where != "street" and _may_go_inside(person)
	if where == "inside" and not inside_ok:
		return {}
	var candidates: Array = []
	if inside_ok:
		candidates.append_array(_inside_spots(entry, true))
	var spot := _first_free(entry, candidates, person)
	if spot.is_empty() and where != "inside":
		spot = _first_free_street(entry, person)
	if spot.is_empty():
		return {}
	var key := String(spot["key"])
	_reserved[key] = person.get_instance_id()
	_by_person[person.get_instance_id()] = key
	_spot_pos[key] = spot["pos"]
	return spot


## Platz der Person freigeben (nichts, wenn sie keinen hat).
static func release_spot(person) -> void:
	if person == null:
		return
	var id: int = person.get_instance_id() if is_instance_valid(person) else 0
	if id == 0 or not _by_person.has(id):
		return
	var key: String = _by_person[id]
	_by_person.erase(id)
	if int(_reserved.get(key, 0)) == id:
		_reserved.erase(key)


## Steht ein vergebener Platz (oder ein Esser) näher als radius an pos? (BreakVenues: kein Raucher auf einem Stehplatz.)
static func near_taken(pos: Vector3, radius: float) -> bool:
	for id: int in _eating.keys():
		var spot: Dictionary = _eating[id]
		var at: Variant = spot.get("pos")
		if at is Vector3 and Vector2((at as Vector3).x - pos.x, (at as Vector3).z - pos.z).length() < radius:
			return true
	for key: String in _spot_pos.keys():
		if not _reserved.has(key):
			continue
		var p: Vector3 = _spot_pos[key]
		if Vector2(p.x - pos.x, p.z - pos.z).length() < radius:
			return true
	return false


## Esser anmelden (ruft BreakPoses.start für "lunch"): für Anzeigen und Abfragen, ob er gerade isst.
static func start_eating(person, spot: Dictionary) -> void:
	if person == null or not is_instance_valid(person):
		return
	_eating[person.get_instance_id()] = spot


static func stop_eating(person) -> void:
	if person == null or not is_instance_valid(person):
		return
	_eating.erase(person.get_instance_id())


static func is_eating(person) -> bool:
	if person == null or not is_instance_valid(person):
		return false
	return _eating.has(person.get_instance_id())


## Alle Plätze einer Nudelbar (drinnen nur, wenn das Erdgeschoss schon gebaut ist) – für Prüfungen und Anzeigen.
static func spots_of(entry, with_inside := true, with_street := true) -> Array:
	var out: Array = []
	if not bar_of(entry):
		return out
	if with_inside:
		out.append_array(_inside_spots(entry, false))
	if with_street:
		for spot: Dictionary in _street_spots(entry):
			out.append(spot)
	return out


## Wie viele Plätze dieser Nudelbar gerade niemand reserviert hat (drinnen ungebaut zählt nicht).
static func free_count(entry) -> int:
	var n := 0
	for spot: Dictionary in spots_of(entry):
		if not _taken(String(spot["key"])):
			n += 1
	return n


## Szenenende: Merklisten leeren (optional – sie prüfen ihre Einträge ohnehin bei jeder Vergabe).
static func release() -> void:
	_bar_ids.clear()
	_bars_owner = 0
	_bars_count = -1
	_street.clear()
	_reserved.clear()
	_by_person.clear()
	_eating.clear()
	_spot_pos.clear()


# ==============================================================================
#  INTERN
# ==============================================================================

## Darf er drinnen essen? Etagennavigation UND beobachtet (nur beobachtete Figuren wechseln an der Tür auf die Etagenkarte).
static func _may_go_inside(person) -> bool:
	var agent: Variant = person.get("nav_agent")
	if not (agent is NavigationAgent3D) or (int((agent as NavigationAgent3D).navigation_layers) & Config.NAV_LAYER_INTERIOR) == 0:
		return false
	var inside: Variant = CyberLabs.interiors()
	if inside == null:
		return false
	var watched: Variant = (inside as Object).get("_extra")
	return watched is Array and (watched as Array).has(person)


## Hat diese Bar einen freien Platz für person? (Drinnen ungebaut zählt als frei – der Laden hat fast immer Hocker.)
static func _has_room(entry, person) -> bool:
	var inside_ok := person != null and is_instance_valid(person) and _may_go_inside(person)
	if inside_ok:
		var storey: Variant = _ground(entry)
		if storey == null:
			return true
		for spot: Dictionary in _inside_spots(entry, false):
			if not _taken(String(spot["key"])):
				return true
	for spot: Dictionary in _street_spots(entry):
		if bool(spot.get("checked", false)) and not bool(spot.get("ok", false)):
			continue
		if not _taken(String(spot["key"])):
			return true
	return false


## Erdgeschoss-Etage (building_interiors.Floor) oder null.
static func _ground(entry) -> Variant:
	var floors: Variant = (entry as Object).get("floors")
	if not (floors is Dictionary):
		return null
	var storey: Variant = (floors as Dictionary).get(0)
	if storey == null or not is_instance_valid(storey):
		return null
	var node: Variant = (storey as Object).get("node")
	if node == null or not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
		return null
	return storey


## Plätze drinnen in Weltkoordinaten (aus EAT_META des Erdgeschosses). build = das Erdgeschoss bauen, falls es fehlt.
static func _inside_spots(entry, build: bool) -> Array:
	var out: Array = []
	var storey: Variant = _ground(entry)
	if storey == null and build:
		var inside: Variant = CyberLabs.interiors()
		if inside != null and (inside as Object).has_method("_ensure_floor"):
			(inside as Object).call("_ensure_floor", entry, 0)
			storey = _ground(entry)
	if storey == null:
		return out
	var node: Node3D = (storey as Object).get("node")
	if not node.has_meta(EAT_META):
		return out
	var list: Variant = node.get_meta(EAT_META)
	if not (list is Array):
		return out
	var xform := node.global_transform
	var prefix := "%d:" % (entry as Object).get_instance_id()
	for item: Variant in list:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var p: Vector2 = d.get("p", Vector2.ZERO)
		var face: Vector2 = d.get("face", Vector2(0.0, 1.0))
		var pos := xform * Vector3(p.x, 0.0, p.y)
		var facing := (xform.basis * Vector3(face.x, 0.0, face.y)).normalized()
		var rest := Vector3.INF
		var rest_local: Variant = d.get("rest")
		if rest_local is Vector3:
			rest = xform * (rest_local as Vector3)
		out.append({"pos": pos, "facing": facing, "seat": bool(d.get("seat", false)), "seat_h": float(d.get("seat_h", 0.0)),
			"floor": 0, "counter": rest if rest.is_finite() else pos + facing * 0.45 + Vector3.UP * 1.0, "rest": rest,
			"inside": true, "kind": String(d.get("kind", "stool")), "entry": entry, "key": prefix + String(d.get("key", ""))})
	return out


## Stehplätze draußen vor der Nudelfront (gemerkt je Haus; Prüfung auf das Gehweg-Netz erst beim Vergeben).
static func _street_spots(entry) -> Array:
	var id: int = (entry as Object).get_instance_id()
	if _street.has(id):
		return _street[id]
	var out: Array = []
	var body: Node3D = (entry as Object).get("body")
	var size: Vector3 = (entry as Object).get("size")
	var main_n: Vector3 = (entry as Object).get("door_normal")
	var fronts: Array = [{"normal": main_n, "offset": float((entry as Object).get("door_offset"))}]
	var extra: Variant = (entry as Object).get("extra_doors")
	if extra is Array:
		fronts.append_array(extra)
	var front: Dictionary = fronts[0]
	for door: Variant in fronts:
		if door is Dictionary and VISIBLE_SIDES.has((door as Dictionary).get("normal")):
			front = door
			break
	var n: Vector3 = front["normal"]
	var door_t := float(front.get("offset", 0.0))
	var tangent := n.cross(Vector3.UP)
	var half_ext := MeshFactory.facade_half_extent(size, n)
	var half_side := MeshFactory.side_half_length(size, n)
	var foot := -size.y / 2.0
	var xform := body.global_transform if body.is_inside_tree() else body.transform
	var along: Array[float] = []
	for k in STREET_MAX:
		for side: float in [-1.0, 1.0]:
			var t := door_t + side * (STREET_DOOR_GAP + float(k) * STREET_PITCH)
			if absf(t) <= half_side + STREET_BEYOND:
				along.append(t)
	along.sort_custom(func(a: float, b: float) -> bool: return absf(a - door_t) < absf(b - door_t))
	var prefix := "%d:" % id
	for i in mini(along.size(), STREET_MAX):
		var t: float = along[i]
		var local := n * (half_ext + STREET_OUT) + tangent * t + Vector3(0.0, foot, 0.0)
		var pos := xform * local
		var counter := xform * (n * (half_ext + 0.03) + tangent * clampf(t, -half_side + 0.2, half_side - 0.2) + Vector3(0.0, foot + BAND_H, 0.0))
		var facing := (xform.basis * -n).normalized()
		out.append({"pos": pos, "facing": Vector3(facing.x, 0.0, facing.z).normalized(), "seat": false, "seat_h": 0.0,
			"floor": 0, "counter": counter, "rest": Vector3.INF, "inside": false, "kind": "street", "entry": entry,
			"key": prefix + "street%d" % i, "checked": false, "ok": false})
	_street[id] = out
	return out


## Erster freier Platz der Liste (nicht reserviert, niemand steht darauf).
static func _first_free(entry, spots: Array, person) -> Dictionary:
	for spot: Dictionary in spots:
		if _taken(String(spot["key"])):
			continue
		if _occupied(entry, spot["pos"], person):
			continue
		return spot
	return {}


## Erster freie Stehplatz draußen, der auf dem Gehweg-Netz liegt (einmal geprüft, dann gemerkt).
static func _first_free_street(entry, person) -> Dictionary:
	for spot: Dictionary in _street_spots(entry):
		if _taken(String(spot["key"])):
			continue
		if not bool(spot.get("checked", false)):
			_check_street(spot, person)
		if not bool(spot.get("ok", false)):
			continue
		var out := spot.duplicate()
		out.erase("checked")
		out.erase("ok")
		return out
	return {}


## Stehplatz auf das Gehweg-Netz der Person ziehen (closest_point, is_walkway). Ohne Navigation: so nehmen, wie er ist.
static func _check_street(spot: Dictionary, person) -> void:
	spot["checked"] = true
	var nav: Variant = person.get("navigation") if person != null and is_instance_valid(person) else null
	if nav == null or not is_instance_valid(nav) or not (nav as Object).has_method("closest_point"):
		spot["ok"] = true
		return
	var wanted: Vector3 = spot["pos"]
	var p: Vector3 = (nav as Object).call("closest_point", wanted + Vector3.UP * 0.3)
	if p == Vector3.ZERO or Vector2(p.x - wanted.x, p.z - wanted.z).length() > STREET_SNAP:
		spot["ok"] = false
		return
	if (nav as Object).has_method("is_walkway") and not bool((nav as Object).call("is_walkway", p)):
		spot["ok"] = false
		return
	spot["pos"] = p
	spot["ok"] = true


static func _taken(key: String) -> bool:
	if not _reserved.has(key):
		return false
	var holder: Object = instance_from_id(int(_reserved[key]))
	if holder == null or not is_instance_valid(holder) or holder.get("is_dead") == true:
		_reserved.erase(key)
		return false
	return true


## Steht schon jemand (nicht er selbst) auf dem Platz? Nur die Figuren im Haus (Kundschaft) – draußen regelt die Vergabe.
static func _occupied(entry, pos: Vector3, person) -> bool:
	var inside: Variant = CyberLabs.interiors()
	if inside == null or not (inside as Object).has_method("walkers_in"):
		return false
	for other: Variant in (inside as Object).call("walkers_in", entry):
		if other == person or other == null or not is_instance_valid(other) or not (other is Node3D):
			continue
		var at: Vector3 = (other as Node3D).global_position
		if Vector2(at.x - pos.x, at.z - pos.z).length() < OCCUPIED_R and absf(at.y - pos.y) < 1.5:
			return true
	return false


## Reservierungen und Esser von Toten und Freigegebenen löschen.
static func _purge() -> void:
	for id: int in _by_person.keys():
		var holder: Object = instance_from_id(id)
		if holder == null or not is_instance_valid(holder) or holder.get("is_dead") == true:
			var key: String = _by_person[id]
			_by_person.erase(id)
			if int(_reserved.get(key, 0)) == id:
				_reserved.erase(key)
	for id: int in _eating.keys():
		var eater: Object = instance_from_id(id)
		if eater == null or not is_instance_valid(eater):
			_eating.erase(id)
