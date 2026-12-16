extends RefCounted
## net_codec.gd – BEFEHLE ↔ DICTIONARIES (Multiplayer Stufe 1, 2026-11-17). Rein statisch, kein Knoten, keine Zufallszahl.
## Ein Befehl (command.gd) bzw. der Eingabe-Block eines Zielzustands (player_aim.gd) wird zu einem Dictionary aus einfachen
## Werten, das über @rpc geht (allow_object_decoding bleibt aus – NIE Objekte im Paket). Objekte werden zu Verweisen:
## - Eingang eines Hauses (building_interiors.entries, ohne net_id) → {"$e": Index, "$at": Lage des Hauskörpers}
## - alles andere → {"$id": NetIds.of(obj)} (nur LESEN, kein assign – eine fehlende ID bleibt 0 und löst zu null auf)
## Auf der Gegenseite löst dec die Verweise wieder auf. Multiplayer Stufe 2 (2026-11-18): Spiel-IDs vergibt jetzt der Host –
## die Puppen des Mitspielers tragen sie –, resolve nimmt sie also an; verworfen werden nur die LOKALEN Spiel-IDs des
## Mitspielers (NetIds.CLIENT_LOCAL_BIT), die es beim Host nicht gibt. Aufbau-IDs passen ohnehin auf beiden Rechnern.
## MP-PRÜFUNG (2026-11-30): Der Eingangsindex verschiebt sich nach einem Hauseinsturz (entries.erase) – NetIds.KIND_ENTRY wird
## nirgends vergeben, deshalb trägt der Verweis die Lage des Hauskörpers mit ("$at"): Zeigt der Index nicht mehr auf einen Eingang
## an dieser Stelle (≤ ENTRY_MATCH_M), wird der Eingang dort gesucht, sonst null (Protokoll 9 → 10). Dazu Typprüfung der Argumente je
## Verb (arg_ok) und der Ziel-Felder (decode_aim) – nur auf diesem Netzweg, lokale Befehle laufen unverändert.

const Command = preload("res://scripts/net/command.gd")
const PlayerAim = preload("res://scripts/net/player_aim.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

## Größte Schachteltiefe von Arrays/Dictionaries (tiefer → null)
const MAX_DEPTH := 4
## Höchstens so viele Agenten-IDs je Befehl bzw. Zielgruppe (mehr → verworfen)
const MAX_AGENTS := 8
## Höchstens so viele Einträge je Array/Dictionary beim Auflösen (Schutz gegen aufgeblähte Pakete)
const MAX_ITEMS := 64
## Werte, die unverändert übertragen werden
const PLAIN_TYPES := [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2, TYPE_VECTOR2I,
	TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_COLOR]
## MP-PRÜFUNG (2026-11-30): so weit (m) darf die mitgesandte Lage eines Eingangs von seinem Hauskörper abweichen
const ENTRY_MATCH_M := 1.0
## MP-PRÜFUNG (2026-11-30): erwartete Art von cmd.arg je Verb (Netzbefehle des Mitspielers). Einfache Arten: "int" (ganze Zahl, auch
## endliche Kommazahl), "num" (endliche Zahl), "bool", "str"; Dictionary = Schlüssel → Art (fehlender Schlüssel erlaubt, der Handler
## nimmt seine Vorgabe), dazu "v3" (Vector3 ohne NaN, INF = „keiner“ erlaubt), "v2i" (Vector2i), "obj" (Objekt oder null).
## Ein Verb ohne Eintrag liest arg nicht. "?" vor der Art: null ist auch erlaubt.
const ARG_TYPES := {
	1: {"corpse": "obj", "entrance": "v3", "eye": "v3"},    # CLICK (null erlaubt: verbs_world nimmt dann {})
	9: {"eye": "v3"},                                         # ENTRANCE
	11: {"entry": "obj", "floor": "int", "lead": "obj"},     # RIDE_LIFT
	22: "?int",                                               # QUICK_WEAPON
	40: "bool",                                               # AGENT_DRAW
	41: "str",                                                # MEDIKIT
	42: "int",                                                # DROP_CARGO
	43: "num",                                                # STANCE (NaN/INF → agent.stance NaN)
	44: "str",                                                # TAKE_IN_HAND
	45: "int",                                                # TAKE_SPARE
	46: "int",                                                # LOAD_SPARE
	47: {"key": "str", "cell": "v2i", "loadout": "bool"},     # MOVE_ITEM
	48: "int",                                                # CARGO_TO_HAND
	49: {"what": "str", "key": "str", "index": "int"},        # DROP_ITEM
	50: "str",                                                # SELL
	51: "str",                                                # UPGRADE
	52: {"what": "str", "arg": "str"},                        # HQ
	54: "str",                                                # BUY
	53: {"what": "str", "job": "int"},                        # JOB
}
## Dictionary-Argumente, die als Ganzes fehlen (null) dürfen – ihr Handler prüft "arg is Dictionary" selbst
const ARG_DICT_NULL_OK := [1, 9]


# ==============================================================================
#  BEFEHL
# ==============================================================================

## Befehl → Dictionary. Agenten als IDs (Reihenfolge erhalten, Agenten ohne ID fallen weg).
static func encode_command(cmd, interiors) -> Dictionary:
	if cmd == null:
		return {}
	return {
		"p": int(cmd.player), "v": int(cmd.verb), "a": _ids(cmd.agents), "t": enc(cmd.target, interiors),
		"pt": cmd.point, "p2": cmd.point2, "h": cmd.hit, "rf": cmd.ray_from, "rd": cmd.ray_dir, "f": int(cmd.flags),
		"g": enc(cmd.arg, interiors), "aim": encode_aim(cmd.aim, interiors) if cmd.aim != null else null,
	}


## Dictionary → Befehl; null bei kaputtem d (fehlende/falsche Pflichtfelder, zu viele Agenten). Unbekannte Agenten fallen weg
## (Commands filtert ohnehin nach Besitzer).
static func decode_command(d: Dictionary, interiors) -> Command:
	if typeof(d.get("p")) != TYPE_INT or typeof(d.get("v")) != TYPE_INT:
		return null
	var ids: Variant = d.get("a", [])
	if not (ids is Array) or (ids as Array).size() > MAX_AGENTS:
		return null
	var agents: Array = []
	for id in ids:
		if typeof(id) != TYPE_INT:
			return null
		var obj := resolve(int(id))
		if obj != null:
			agents.append(obj)
	var cmd: Command = Command.make(int(d["p"]), int(d["v"]), agents, dec(d.get("t"), interiors))
	cmd.point = _v3(d.get("pt"), Vector3.INF)
	cmd.point2 = _v3(d.get("p2"), Vector3.INF)
	cmd.hit = _v3(d.get("h"), Vector3.INF)
	cmd.ray_from = _v3(d.get("rf"), Vector3.ZERO)
	cmd.ray_dir = _v3(d.get("rd"), Vector3.ZERO)
	cmd.flags = int(d["f"]) if typeof(d.get("f")) == TYPE_INT else 0
	cmd.arg = dec(d.get("g"), interiors)
	if not arg_ok(int(d["v"]), cmd.arg):
		return null   # MP-PRÜFUNG (2026-11-30): falsche Art des Arguments – typisierte Zuweisungen im Handler brächen sonst ab
	var aim: Variant = d.get("aim")
	if aim is Dictionary:
		cmd.aim = decode_aim(aim, interiors)
	return cmd


# ==============================================================================
#  ZIELZUSTAND (nur der EINGABE-Block – Abzug-Zustand und Lokal-Block gehen nie übers Netz)
# ==============================================================================

static func encode_aim(aim, interiors) -> Dictionary:
	if aim == null:
		return {}
	return {
		"g": _ids(aim.group), "rf": aim.ray_from, "rd": aim.ray_dir, "pt": aim.point, "n": aim.normal, "b": aim.bomb,
		"w": enc(aim.walker, interiors), "c": enc(aim.car, interiors), "d": enc(aim.drone, interiors),
		"s": enc(aim.spider, interiors), "pl": enc(aim.pillar, interiors), "r": enc(aim.radar, interiors),
		"sc": bool(aim.scope),   # ZIELFERNROHR (2026-11-25), Vertrag §6: Visier-Bit (Regler ruht, Glanz)
	}


## Dictionary → Zielzustand. into: wiederverwendetes Ziel (Host: ein PlayerAim je Spieler für die 20-Hz-Pakete), sonst neu.
## Die Gruppe wird in place gefüllt. Ein Pfeiler ohne auflösbaren Eingang wird {} (wie „kein Pfeiler“).
static func decode_aim(d: Dictionary, interiors, into = null) -> PlayerAim:
	var aim: PlayerAim = into if into != null else PlayerAim.new()
	aim.group.clear()
	var ids: Variant = d.get("g", [])
	if ids is Array and (ids as Array).size() <= MAX_AGENTS:
		for id in ids:
			if typeof(id) == TYPE_INT:
				var obj := resolve(int(id))
				if obj != null:
					aim.group.append(obj)
	aim.ray_from = _v3(d.get("rf"), Vector3.ZERO)
	aim.ray_dir = _v3(d.get("rd"), Vector3.FORWARD)
	aim.point = _v3(d.get("pt"), Vector3.ZERO)
	aim.normal = _v3(d.get("n"), Vector3.UP)
	aim.bomb = _v3(d.get("b"), Vector3.INF)
	# MP-PRÜFUNG (2026-11-30): Art je Feld prüfen – eine ID, die auf etwas anderes zeigt (Wagen als walker, Figur als radar …), liefe
	# sonst in combat.aim_body (walker.is_dead), hack_orders.request usw. ins Leere bzw. in einen Laufzeitfehler
	aim.walker = _walker(_object(dec(d.get("w"), interiors)))
	aim.car = _car(_object(dec(d.get("c"), interiors)))
	aim.drone = _plain_obj(_object(dec(d.get("d"), interiors)))     # police_drones.alive prüft „is Drone“ selbst
	aim.spider = _plain_obj(_object(dec(d.get("s"), interiors)))    # spiders.alive prüft „is Spider“ selbst
	# MP-PRÜFUNG (2026-11-30): den Pfeiler NICHT aus den Feldern des Mitspielers übernehmen (center/state … ungeprüft), sondern
	# aus Eingang + Index beim Host neu lesen (building_interiors.pillar_info – dieselbe Quelle wie combat._pillar_at_cursor)
	aim.pillar = _pillar(dec(d.get("pl"), interiors), interiors)
	aim.radar = _radar(_object(dec(d.get("r"), interiors)))
	var sc: Variant = d.get("sc", false)
	aim.scope = typeof(sc) == TYPE_BOOL and bool(sc)   # ZIELFERNROHR (2026-11-25): alte Pakete ohne "sc" (oder Unsinn) = kein Visier
	return aim


# ==============================================================================
#  WERTE
# ==============================================================================

## Wert → übertragbarer Wert. Objekt: Eingang → {"$e": i}, sonst {"$id": NetIds.of(obj)}; Array/Dictionary rekursiv (Tiefe
## ≤ MAX_DEPTH); einfache Werte unverändert; alles andere (Callable, RID, Signal, Transform …) → null.
static func enc(v, interiors, depth := 0) -> Variant:
	if depth > MAX_DEPTH:
		return null
	var t := typeof(v)
	if t in PLAIN_TYPES or (t >= TYPE_PACKED_BYTE_ARRAY and t < TYPE_MAX):
		return v   # einfache Werte und Packed*-Arrays unverändert
	if t == TYPE_OBJECT:
		if not is_instance_valid(v):
			return null
		if not (v is Node):
			var index := _entry_index(v, interiors)
			if index >= 0:
				return {"$e": index, "$at": _entry_pos(v)}   # MP-PRÜFUNG (2026-11-30): Lage zur Plausibilitätsprüfung
		return {"$id": NetIds.of(v)}
	if t == TYPE_ARRAY:
		var arr: Array = []
		for item in v:
			arr.append(enc(item, interiors, depth + 1))
		return arr
	if t == TYPE_DICTIONARY:
		var out := {}
		for k in (v as Dictionary).keys():
			out[k] = enc(v[k], interiors, depth + 1)
		return out
	return null


## Übertragener Wert → Wert. {"$e": i} → interiors.entries[i] (Bereich geprüft), {"$id": id} → resolve(id); Arrays und
## Dictionaries rekursiv (Tiefe ≤ MAX_DEPTH, ≤ MAX_ITEMS Einträge); Objekte im Paket (sollte es nie geben) → null.
static func dec(v, interiors, depth := 0) -> Variant:
	if depth > MAX_DEPTH:
		return null
	var t := typeof(v)
	if t == TYPE_DICTIONARY:
		var d: Dictionary = v
		if d.size() == 2 and d.has("$e") and d.has("$at"):
			return _entry_at(d["$e"], d["$at"], interiors)   # MP-PRÜFUNG (2026-11-30): mit Lageprüfung
		if d.size() == 1 and d.has("$id"):
			return resolve(int(d["$id"])) if typeof(d["$id"]) == TYPE_INT else null
		if d.size() > MAX_ITEMS:
			return null
		var out := {}
		for k in d.keys():
			var kt := typeof(k)
			if kt != TYPE_STRING and kt != TYPE_STRING_NAME and kt != TYPE_INT:
				continue
			out[k] = dec(d[k], interiors, depth + 1)
		return out
	if t == TYPE_ARRAY:
		if (v as Array).size() > MAX_ITEMS:
			return null
		var out: Array = []
		for item in v:
			out.append(dec(item, interiors, depth + 1))
		return out
	if t == TYPE_OBJECT:
		return null
	return v


## Netz-ID → Objekt. 0 → null; lokale Spiel-ID des Mitspielers (CLIENT_LOCAL_BIT) → null; sonst NetIds.find – Aufbau-IDs
## und (seit Multiplayer Stufe 2, 2026-11-18) die Spiel-IDs des Hosts.
static func resolve(id: int) -> Object:
	if id == 0 or NetIds.is_client_local(id):
		return null
	return NetIds.find(id)


# ==============================================================================
#  HILFEN
# ==============================================================================

## IDs einer Agentenliste (Reihenfolge erhalten, ohne ID → weg)
static func _ids(list) -> Array:
	var out: Array = []
	if list == null:
		return out
	for a in list:
		var id := NetIds.of(a)
		if id != 0:
			out.append(id)
	return out


## Index eines Eingangs in interiors.entries; -1 = kein Eingang. Vergleich je Element (kein typed find: das meldete bei
## fremden Typen einen Fehler).
static func _entry_index(obj, interiors) -> int:
	if interiors == null or not is_instance_valid(interiors):
		return -1
	var entries: Variant = interiors.get("entries")
	if not (entries is Array):
		return -1
	var list: Array = entries
	for i in list.size():
		if is_same(list[i], obj):
			return i
	return -1


## MP-PRÜFUNG (2026-11-30): Eingang zu {"$e": index, "$at": Lage}. Der Index gilt nur, wenn der Hauskörper dort noch ≤ ENTRY_MATCH_M
## von der Lage steht (nach einem Hauseinsturz rücken die Indizes nach); sonst wird der Eingang an dieser Lage gesucht, sonst null.
static func _entry_at(index, at, interiors) -> Object:
	if typeof(index) != TYPE_INT or typeof(at) != TYPE_VECTOR3 or interiors == null or not is_instance_valid(interiors):
		return null
	var p: Vector3 = at
	if not p.is_finite():
		return null
	var entries: Variant = interiors.get("entries")
	if not (entries is Array):
		return null
	var list: Array = entries
	var i := int(index)
	if i >= 0 and i < list.size() and _entry_near(list[i], p):
		return list[i]
	for e in list:
		if _entry_near(e, p):
			return e
	return null


## MP-PRÜFUNG (2026-11-30): Lage eines Eingangs = Lage seines Hauskörpers (Entry.body); INF ohne gültigen Körper
static func _entry_pos(entry) -> Vector3:
	var body: Variant = entry.get("body") if entry is Object else null
	if body is Node3D and is_instance_valid(body):
		var n: Node3D = body
		return n.global_position if n.is_inside_tree() else n.position
	return Vector3.INF


static func _entry_near(entry, p: Vector3) -> bool:
	if not (entry is Object) or not is_instance_valid(entry):
		return false
	var at := _entry_pos(entry)
	return at.is_finite() and at.distance_to(p) <= ENTRY_MATCH_M


## Nur gültige Objekte (aufgelöste Verweise); alles andere → null
static func _object(v) -> Object:
	return v if v is Object and is_instance_valid(v) else null


# ------------------------------------------------------------------------------
#  MP-PRÜFUNG (2026-11-30): Typprüfung der Netzbefehle (Argument je Verb, Ziel-Felder)
# ------------------------------------------------------------------------------

## Passt arg zur Art, die ARG_TYPES für dieses Verb erwartet? Verben ohne Eintrag: immer true (sie lesen arg nicht).
static func arg_ok(verb: int, arg) -> bool:
	if not ARG_TYPES.has(verb):
		return true
	var spec: Variant = ARG_TYPES[verb]
	if spec is Dictionary:
		if arg == null:
			return ARG_DICT_NULL_OK.has(verb)
		if not (arg is Dictionary):
			return false
		var want: Dictionary = spec
		var got: Dictionary = arg
		for k in got.keys():
			if want.has(k) and not _kind_ok(str(want[k]), got[k]):
				return false
		return true
	return _kind_ok(str(spec), arg)


## Eine Art aus ARG_TYPES prüfen ("?" vorn: null erlaubt)
static func _kind_ok(kind: String, v) -> bool:
	if kind.begins_with("?"):
		if v == null:
			return true
		kind = kind.substr(1)
	var t := typeof(v)
	match kind:
		"int":
			return t == TYPE_INT or (t == TYPE_FLOAT and is_finite(float(v)) and absf(float(v)) < 1.0e9)
		"num":
			return (t == TYPE_INT or t == TYPE_FLOAT) and is_finite(float(v))
		"bool":
			return t == TYPE_BOOL or t == TYPE_INT
		"str":
			return t == TYPE_STRING or t == TYPE_STRING_NAME
		"v3":
			if t != TYPE_VECTOR3:
				return false
			var p: Vector3 = v
			return not (is_nan(p.x) or is_nan(p.y) or is_nan(p.z))
		"v2i":
			return t == TYPE_VECTOR2I
		"obj":
			return v == null or (v is Object and is_instance_valid(v))
	return false


## Figur (walker.gd: CharacterBody3D mit is_dead/is_down – was combat.aim_body liest) oder null
static func _walker(v: Object) -> Object:
	if v is CharacterBody3D and "is_dead" in v and "is_down" in v:
		return v
	return null


## Wagen des Verkehrs (traffic.Car: kein Knoten, mit node und occupants) oder null
static func _car(v: Object) -> Object:
	if v != null and not (v is Node) and "node" in v and "occupants" in v:
		return v
	return null


## Datenobjekt (Drohne, Spinne – kein Knoten) oder null
static func _plain_obj(v: Object) -> Object:
	return v if v != null and not (v is Node) else null


## Radar (HqRadar: Node3D mit scan_base/can_hack – hack_orders.radar_under/request) oder null
static func _radar(v: Object) -> Object:
	if v is Node3D and v.has_method("scan_base"):
		return v
	return null


## Pfeiler aus {"entry", "index"} beim Host neu lesen (building_interiors.pillar_info, "body" dazu wie combat._pillar_at_cursor);
## {} ohne gültigen Eingang/Index/Körper
static func _pillar(v, interiors) -> Dictionary:
	if not (v is Dictionary) or interiors == null or not is_instance_valid(interiors) or not interiors.has_method("pillar_info"):
		return {}
	var d: Dictionary = v
	var entry: Variant = d.get("entry")
	var index: Variant = d.get("index")
	if not (entry is Object) or not is_instance_valid(entry) or typeof(index) != TYPE_INT or not ("pillars" in entry):
		return {}
	var pillars: Variant = entry.get("pillars")
	if not (pillars is Array) or int(index) < 0 or int(index) >= (pillars as Array).size():
		return {}
	var row: Variant = (pillars as Array)[int(index)]
	var body: Variant = (row as Dictionary).get("body") if row is Dictionary else null
	if not (body is Node) or not is_instance_valid(body):
		return {}
	var info: Variant = interiors.call("pillar_info", body)
	if not (info is Dictionary) or (info as Dictionary).is_empty():
		return {}
	var out: Dictionary = info
	out["body"] = body
	return out


## Vector3 aus dem Paket; kein Vector3 oder NaN → fallback (INF ist erlaubt: „kein Punkt“)
static func _v3(v, fallback: Vector3) -> Vector3:
	if typeof(v) != TYPE_VECTOR3:
		return fallback
	var p: Vector3 = v
	if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
		return fallback
	return p
