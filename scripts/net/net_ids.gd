extends RefCounted
## net_ids.gd – NETZ-IDs (Multiplayer Stufe 0, 2026-11-17): Jede spielrelevante Einheit, die als Befehlsziel vorkommt, trägt
## eine stabile Kennung (uint32, Feld `net_id` an Walker, Car, Drop, Prop, Drone, Spider, Sentry; Schlüssel "net_id" an
## Dictionaries wie Ladungen). Zwei Sorten:
## - AUFBAU-IDs: Art-Byte << 24 | Index innerhalb der EIGENEN Schleife der Quelle (build_id). Was beim deterministischen
##   Stadtaufbau entsteht, bekommt auf zwei Rechnern dieselbe Zahl – ohne Übertragung. Nie aus einem globalen Zähler.
## - SPIEL-IDs: RUNTIME_BASE | laufender Zähler ab 1 (runtime_id) für alles, was im Spiel entsteht (später vergibt sie der Host).
## Rein statisch, kein Knoten: Das Register hält nur WeakRefs (keine Knotenverweise in statischen Feldern – Exit-139-Falle).
## Keine Zufallszahl, kein print. Iteration nur über _by_id.keys().

const KIND_NONE := 0
const KIND_AGENT := 1
const KIND_PED := 2
const KIND_HOSTESS := 3
const KIND_UNIT := 4
const KIND_CAR := 5
const KIND_PARKED := 6
const KIND_BAY := 7
const KIND_SKY := 8
const KIND_SERVICE := 9
const KIND_DRONE := 10
const KIND_SPIDER := 11
const KIND_PROP := 12
const KIND_ENTRY := 13
const KIND_ITEM := 14
const KIND_MOBJ := 15
const KIND_POST := 16

const RUNTIME_BASE := 0x80000000
## Multiplayer Stufe 2 (2026-11-18): Spiel-IDs, die der MITSPIELER nach GO selbst vergibt, tragen zusätzlich Bit 30
## (0xC000_0000 | n). Die Spiel-IDs des Hosts haben es nie (Zähler < 2^30), Aufbau-IDs auch nicht (Art-Byte ≤ 0x7F, genutzt bis 16).
## So erkennt der Mitspieler alles, was bei ihm lokal entstanden ist (Wächter des Replikators), und NetCodec löst es nie auf.
const CLIENT_LOCAL_BIT := 0x40000000

static var _by_id := {}          # int -> WeakRef
static var _next_runtime := 0    # zuletzt vergebene Spiel-ID (ohne RUNTIME_BASE)
static var _clashes := 0         # Vergaben einer ID, die schon ein ANDERES lebendes Objekt trug (Prüfung: bleibt 0)
static var _client_local := false   # Multiplayer Stufe 2: Mitspieler nach GO – runtime_id setzt CLIENT_LOCAL_BIT


## Neuer Aufbau: Register leeren, Spiel-IDs wieder ab 1. main ruft es zu Beginn jedes _build_world.
static func reset() -> void:
	_by_id.clear()
	_next_runtime = 0
	_clashes = 0
	_client_local = false


## Aufbau-ID: Art-Byte + Index der eigenen Schleife (24 Bit)
static func build_id(kind: int, index: int) -> int:
	return ((kind & 0x7F) << 24) | (index & 0xFFFFFF)


## Nächste Spiel-ID (RUNTIME_BASE | Zähler ab 1); beim Mitspieler nach GO zusätzlich CLIENT_LOCAL_BIT (Multiplayer Stufe 2)
static func runtime_id() -> int:
	_next_runtime += 1
	if _client_local:
		return RUNTIME_BASE | CLIENT_LOCAL_BIT | (_next_runtime & 0x3FFFFFFF)
	return RUNTIME_BASE | (_next_runtime & 0x7FFFFFFF)


## Multiplayer Stufe 2 (2026-11-18): Mitspieler ab GO – alle weiteren lokalen Spiel-IDs bekommen CLIENT_LOCAL_BIT.
## reset() stellt zurück. Im Einzelspieler nie gerufen.
static func set_client_local(on: bool) -> void:
	_client_local = on


## Spiel-ID (RUNTIME_BASE gesetzt, Host oder lokal)? Multiplayer Stufe 2
static func is_runtime(id: int) -> bool:
	return id != 0 and (id & RUNTIME_BASE) != 0


## Lokal beim Mitspieler entstandene Spiel-ID (RUNTIME_BASE und CLIENT_LOCAL_BIT gesetzt)?
static func is_client_local(id: int) -> bool:
	return (id & (RUNTIME_BASE | CLIENT_LOCAL_BIT)) == (RUNTIME_BASE | CLIENT_LOCAL_BIT)


## ID an ein Objekt hängen und registrieren. id 0 = neue Spiel-ID. Das Objekt MUSS ein Feld net_id haben (sonst 0 zurück,
## nichts registriert). Ein Objekt mit gesetzter net_id behält sie (Leiche, Wrack) – es wird nur nachregistriert.
static func assign(obj: Object, id := 0) -> int:
	if obj == null or not is_instance_valid(obj):
		return 0
	var have: Variant = obj.get("net_id")
	if have == null:
		return 0
	if int(have) != 0:
		var kept := int(have)
		if not _by_id.has(kept):
			_by_id[kept] = weakref(obj)
		return kept
	if id == 0:
		id = runtime_id()
	if _by_id.has(id):
		var other: Variant = (_by_id[id] as WeakRef).get_ref()
		if other != null and other != obj:
			_clashes += 1
	obj.set("net_id", id)
	_by_id[id] = weakref(obj)
	return id


## ID in einem Dictionary (Schlüssel "net_id"). NICHT registriert – der Besitzer sucht selbst (z. B. combat.charge_by_id).
## Ein Dictionary mit ID behält sie.
static func assign_dict(d: Dictionary, id := 0) -> int:
	var have := int(d.get("net_id", 0))
	if have != 0:
		return have
	if id == 0:
		id = runtime_id()
	d["net_id"] = id
	return id


## Vorhandene ID, sonst eine neue Spiel-ID (für Ziele aus Quellen, die noch keine ID vergeben). Objekte ohne Feld net_id: 0.
static func ensure_id(obj) -> int:
	if obj is Dictionary:
		return assign_dict(obj)
	if obj is Object and is_instance_valid(obj):
		var have: Variant = (obj as Object).get("net_id")
		if have == null:
			return 0
		if int(have) != 0:
			return int(have)
		return assign(obj)
	return 0


## ID eines Objekts oder Dictionaries; 0 = keine (null, freigegeben, ohne Feld)
static func of(obj) -> int:
	if obj is Dictionary:
		return int((obj as Dictionary).get("net_id", 0))
	if obj is Object and is_instance_valid(obj):
		var have: Variant = (obj as Object).get("net_id")
		return int(have) if have != null else 0
	return 0


## Objekt zur ID; null, wenn unbekannt oder freigegeben (der Eintrag fällt dann weg)
static func find(id: int) -> Object:
	if not _by_id.has(id):
		return null
	var obj: Variant = (_by_id[id] as WeakRef).get_ref()
	if obj == null or not is_instance_valid(obj):
		_by_id.erase(id)
		return null
	return obj


## Eintrag entfernen (an den Entfernen-Stellen; in Stufe 0 freiwillig, Pflicht ab Stufe 2). Die net_id am Objekt bleibt.
static func release(obj_or_id) -> void:
	var id := int(obj_or_id) if (obj_or_id is int) else of(obj_or_id)
	if id != 0:
		_by_id.erase(id)


## Art-Byte einer ID; Spiel-IDs und 0: KIND_NONE
static func kind_of(id: int) -> int:
	if id == 0 or (id & RUNTIME_BASE) != 0:
		return KIND_NONE
	return (id >> 24) & 0x7F


## Zahl der Einträge (auch noch nicht geräumte freigegebene Objekte)
static func count() -> int:
	return _by_id.size()


## Prüfhilfe (Treiber): lebende Einträge je Art, Schlüssel = Art als Text ("0" = Spiel-IDs)
static func per_kind() -> Dictionary:
	var out := {}
	for id in _by_id.keys():
		if (_by_id[id] as WeakRef).get_ref() == null:
			continue
		var k := str(kind_of(int(id)))
		out[k] = int(out.get(k, 0)) + 1
	return out


## Prüfhilfe (Treiber): wie oft eine ID vergeben wurde, die schon ein anderes lebendes Objekt trug (soll 0 sein)
static func clashes() -> int:
	return _clashes
