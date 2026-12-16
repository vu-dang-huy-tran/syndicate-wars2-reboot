extends RefCounted
## names.gd – Kennungen für Passanten, Polizisten, Autofahrer und Agenten sowie Kennzeichen (Info-Kasten beim
## Überfahren mit der Maus, Fahndungsplakate). In dieser Zukunft hat niemand mehr einen Namen: Jede Person
## ist eine vierstellige Hex-Kennung wie "3F9A". Aus einer Zahl (z. B. der Objekt-ID) abgeleitet, damit jede Figur
## ihre Kennung behält.

const PLATE_LETTERS := "ABCDEFGHKLMNPRSTVXYZ"
const HEX_DIGITS := "0123456789ABCDEF"   # target_info lässt eine Kennung beim Scannen in diesen Zeichen flackern
const AGENT_SEED := 0x5D1C47E   # Agenten: fester Ursprung, damit Agent 1 in jedem Spiel dieselbe Kennung trägt


## Hex-Kennung einer Person, z. B. "3F9A" (vier Stellen, 16 Bit).
static func person_id(seed: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return "%04X" % (rng.randi() & 0xFFFF)


## Kennung eines eigenen Agenten – hängt nur an seiner Nummer, nicht an der Objekt-ID. player (Multiplayer Stufe 0,
## 2026-11-17): Spieler 1 wie bisher, andere Spieler bekommen eigene Kennungen (AGENT_SEED + player · 16 + number).
static func agent_id(number: int, player := 1) -> String:
	if player == 1:
		return person_id(AGENT_SEED + number)
	return person_id(AGENT_SEED + player * 16 + number)


## Saat der Anzeige-Kennung einer Figur, eines Wagens, eines Gegenstands (Multiplayer Stufe 0, 2026-11-17): die stabile
## Netz-ID (net_ids.gd), wenn das Objekt eine trägt – auf jedem Rechner dieselbe Kennung –, sonst wie bisher
## get_instance_id(). Dasselbe wie NetIds.of(obj), hier ohne preload (agent.gd lädt names.gd, aber keinen Netz-Baustein).
static func seed_of(obj) -> int:
	if obj is Dictionary:
		return int((obj as Dictionary).get("net_id", 0))
	if not (obj is Object) or not is_instance_valid(obj):
		return 0
	var id: Variant = (obj as Object).get("net_id")
	if id != null and int(id) != 0:
		return int(id)
	return (obj as Object).get_instance_id()


## Kennung eines GEBÄUDES, z. B. "7A21" (Anzeige "BLDG 7A21"): aus der Lage des Hauses (Mitte der Grundfläche,
## auf den Meter gerundet) – dieselbe Zahl im Missionseditor und im Spiel, bei jedem Start.
static func building_id(pos: Vector3) -> String:
	return person_id(hash(Vector2i(roundi(pos.x), roundi(pos.z))) ^ 0x3B1D)


## Kennzeichen wie "NK-4821".
static func plate(seed: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var letters := ""
	for i in 2:
		letters += PLATE_LETTERS[rng.randi() % PLATE_LETTERS.length()]
	return "%s-%04d" % [letters, rng.randi() % 10000]
