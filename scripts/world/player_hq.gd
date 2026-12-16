extends RefCounted
## player_hq.gd – DAS EIGENE HAUPTQUARTIER: Regeln für Gründen, Ausbau, HQ-Agenten und Waffenkammer. Nutzer 2026-10-25: „Ich kann
## gegen Geld mein Hauptquartier in einem Gebäude errichten. Dazu müssen alle Eigentümer eliminiert sein oder durch einen
## Persuadertron auf meiner Seite sein. Mein HQ kann man upgraden: Privileged Access (nur mit Keycard rein, ohne wird sofort ein Alarm
## ausgelöst), Scharfschützen auf dem Dach, Patrouille um das Haus, Patrouille im Haus, Waffenkammer (Waffen replizieren gegen Geld).
## Ich kann Agents im HQ kaufen, die dort patrouillieren, drinnen und draußen. Sobald mein Radar oben auf dem Dach deaktiviert ist oder
## der Strom abgeschaltet ist, geht das nicht mehr.“
##
## Aufbau wie Cyber Lab und Pfandhaus: Diese Datei kennt nur Regeln und Buchung (statisch, kein Zustand außer dem Verweis auf den
## Laufzeitknoten). Radar, Dachposten, Wachen, Alarm und Fenster macht player_hq_site.gd („PlayerHQ“, Kind von main); das Fenster
## (ui/hq_window.gd) kauft NUR über diese Datei.
##
## WO (building_problem, Nutzer 2026-10-25: „ich kann jedes Gebäude einnehmen“): JEDES begehbare Haus (interiors.entries) – auch
## Läden, Bars, Cyber Lab, Pfandhaus, Noodle Bar, Wahrzeichen. Einzige Bedingung bei einer FRAKTIONSZENTRALE: Ihr Nachschub muss
## gekappt sein (Radar gehackt/zerstört, faction_squads.supplies) – sonst rückten ihre Wachen endlos nach. Ein HQ je Karte. Was das
## Haus vorher war, läuft weiter (Labor, Pfandhaus), nur Fremde gehen nicht mehr hinein (Nudelbar ohne Gäste, kein Gewimmel).
## EIGENTÜMER (owners_left): die Bewohner der Obergeschosse (floor_life.gd, Würfel am Ort), das Laborpersonal eines Cyber Labs, die
## Leute einer Fraktionszentrale (Meta faction_hq mit Zutritt) und Missionsfiguren mit Zutritt zu diesem Haus (Editor: access). Tot oder bekehrt (persuaded_by) zählt nicht mehr – eine Wohnung mit einem Toten oder Bekehrten bleibt
## ohnehin für immer leer (floor_life._spent). Kundschaft und Büroleute (floor_crowd.gd) sind keine Eigentümer. Damit die Zählung
## stimmt, bezieht floor_life beim Öffnen des HQ-Fensters ALLE Etagen des Hauses (populate_all) – solange noch welche fehlen, heißt
## der Grund CHECKING FLOORS.
## KEYCARD (Privileged Access): kein Gegenstand, sondern der Zutritt – alle Agenten des Trupps (auch geklont), ihr Gefolge und die
## HQ-Wachen tragen sie. Jeder andere IM Haus löst den Alarm aus (player_hq_site._check_intruders).
## WANN GEHT EIN KAUF: Agent lebt und steht, ein Profil wirkt (nie im Editor-Testlauf), die Mission läuft noch, er STEHT IM HQ (jede
## Etage, auch das Dach) und das HQ ist VERSORGT: Radar steht UND das Haus hat Strom (power_grid.gd) – sonst RADAR DESTROYED bzw.
## NO POWER (Nutzerwunsch). Gründen und REPAIR RADAR gehen auch ohne Versorgung.
## GELD wie im Cyber Lab: In einer Mission mit Ergebnis (CyberLabs.mission_open) VORLÄUFIG im Kassenbuch (Einträge "part" "hq:<was>",
## dazu EIN Schnappschuss "hq:state" mit dem ganzen Zustand) – der Sieg bucht beides (Profiles.commit_mods), eine Niederlage lässt es
## verfallen (das HQ dieser Mission bleibt dann, wie es vorher im Profil stand). FREIES SPIEL bucht sofort (Profiles.buy_hq).
## ZUSTAND (record, je Karte im Profil unter "hqs" – Schlüssel = Missionsschlüssel): {"code" (Gebäudekennung), "upgrades" [Namen aus
## UPGRADES], "agents_out", "agents_in" (lebende gekaufte HQ-Agenten), "radar_down" (Radar zerstört, noch nicht repariert)}.

const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
## Multiplayer Stufe 4 (2026-11-18): lokaler Spieler und Trupps für die HQs je Spieler (Abschnitt am Dateiende)
const Squads = preload("res://scripts/net/squads.gd")
## = WeaponDrops.TAG_META (Missionswaffe mit Tag am Träger)
const TAG_META := "weapon_tags"

const TITLE := "HQ"
## Gold wie das Guthaben (weapon_picker COL_GOLD) – Fenster, Banner, Radarband, Minikarte
const TINT := Color(1.0, 0.8, 0.32)
const ALARM_TINT := Color(1.0, 0.28, 0.22)

## PREISE (Credits)
const ESTABLISH_COST := 6000
const AGENT_COST := 2500
const AGENTS_MAX := 6
const RADAR_REPAIR_COST := 1500
## Replizieren: so viel des Ladenpreises (Shop.price), auf REPLICATE_ROUND gerundet, mindestens REPLICATE_MIN – teurer als der
## Erlös im Pfandhaus (50 %), sonst wäre die Waffenkammer eine Gelddruckmaschine
const REPLICATE_SHARE := 0.6
const REPLICATE_ROUND := 10
const REPLICATE_MIN := 50

## AUSBAUSTUFEN in der Reihenfolge des Fensters
const UPGRADES := ["access", "snipers", "patrol_out", "patrol_in", "armory"]
const UPGRADE_COST := {"access": 2500, "snipers": 4000, "patrol_out": 3000, "patrol_in": 3000, "armory": 5000}
const UPGRADE_TITLES := {"access": "PRIVILEGED ACCESS", "snipers": "ROOF SNIPERS", "patrol_out": "OUTER PATROL",
	"patrol_in": "INNER PATROL", "armory": "ARMORY"}
const UPGRADE_TEXT := {
	"access": "Keycard only. Anyone else who steps inside sets off the alarm at once.",
	"snipers": "Two snipers with long range rifles hold the roof.",
	"patrol_out": "Two guards walk around the building.",
	"patrol_in": "Two guards patrol the ground floor.",
	"armory": "Replicate weapons for credits.",
}
## Seiten der gekauften HQ-Agenten
const SIDE_OUT := "out"
const SIDE_IN := "in"

## Kassenbuch und Profil (Kopf, GELD)
const PART_PREFIX: String = Profiles.HQ_PART_PREFIX    # "hq:"
const PART_STATE: String = Profiles.HQ_STATE_PART      # "hq:state"

## Gründe (Anzeige im Fenster, Englisch). Wo Labor/Profil denselben Grund kennen, derselbe Text.
const ERR_DOWN: String = CyberLabs.ERR_DOWN
const ERR_NO_PROFILE: String = CyberLabs.ERR_NO_PROFILE
const ERR_MISSION_OVER: String = CyberLabs.ERR_MISSION_OVER
const ERR_CREDITS: String = CyberLabs.ERR_CREDITS
const ERR_AGENT: String = CyberLabs.ERR_AGENT
const ERR_SAVE: String = Profiles.ERR_SAVE
const ERR_NO_SITE := "HQ OFFLINE"
const ERR_OUTSIDE := "NOT IN A BUILDING"
const ERR_NOT_HQ := "NOT IN YOUR HQ"
const ERR_FACTION := "FACTION HQ – CUT ITS SUPPLY FIRST (RADAR)"
const ERR_HAVE_HQ := "YOU ALREADY HAVE AN HQ"
const ERR_IS_HQ := "THIS IS YOUR HQ"
const ERR_OWNERS := "OWNERS LEFT"          # Anfang von "OWNERS LEFT: 3"
const ERR_CHECKING := "CHECKING FLOORS"
const ERR_RADAR := "RADAR DESTROYED"
const ERR_NO_POWER: String = CyberLabs.ERR_NO_POWER
const ERR_INSTALLED := "INSTALLED"
const ERR_AGENTS_MAX := "HQ FULL"
const ERR_NO_ARMORY := "NO ARMORY"
const ERR_CANT_COPY := "CAN'T REPLICATE"
const ERR_RADAR_OK := "RADAR ONLINE"

## Laufzeitknoten (player_hq_site.gd) – nur als instance_id, ein statischer Verweis hielte ihn über den Szenenwechsel fest
static var _site_id := 0


## Multiplayer Stufe 4 (2026-11-18): player 0 = lokaler Knoten wie bisher; im Mehrspieler meldet jede Site ihren Spieler an
## (_net_sites, der lokale zusätzlich unter _site_id)
static func register_site(node: Node, player := 0) -> void:
	if player != 0:
		_net_register(node, player)
		if player != Squads.LOCAL_PLAYER:
			return
	elif node != null:
		_net_sites.clear()   # Einzelspieler-Site: keine Reste einer Mehrspieler-Partie (is_hq fragte sonst die alten Sites)
	_site_id = node.get_instance_id() if node != null else 0


## Der Laufzeitknoten, solange er im Baum hängt – sonst null. Multiplayer Stufe 4: player = Besitzer (0 = lokaler Spieler)
static func site(player := 0) -> Node:
	if player != 0 and player != Squads.LOCAL_PLAYER:
		return _net_site(player)
	if _site_id == 0:
		return null
	var node: Object = instance_from_id(_site_id)
	if node == null or not (node is Node) or not (node as Node).is_inside_tree():
		_site_id = 0
		return null
	return node as Node


# ==============================================================================
#  ZUSTAND
# ==============================================================================

## Leerer Zustand für ein frisch gegründetes HQ
static func new_record(code: String) -> Dictionary:
	return {"code": code, "upgrades": [], "agents_out": 0, "agents_in": 0, "radar_down": false}


## Zustand säubern (Profil von Hand bearbeitet, ältere Fassung): immer eine NEUE Kopie; {} = kein HQ
static func clean_record(value: Variant) -> Dictionary:
	if not (value is Dictionary):
		return {}
	var raw: Dictionary = value
	var code := str(raw.get("code", "")).strip_edges().to_upper()
	if code == "":
		return {}
	var out := new_record(code)
	var ups: Array = []
	var raw_ups: Variant = raw.get("upgrades", [])
	if raw_ups is Array:
		for name: Variant in raw_ups:
			if UPGRADES.has(str(name)) and not ups.has(str(name)):
				ups.append(str(name))
	out["upgrades"] = ups
	var n_out := clampi(int(raw.get("agents_out", 0)), 0, AGENTS_MAX)
	out["agents_out"] = n_out
	out["agents_in"] = clampi(int(raw.get("agents_in", 0)), 0, AGENTS_MAX - n_out)
	out["radar_down"] = bool(raw.get("radar_down", false))
	return out


## Der Zustand des HQ dieser Karte (Kopie) – {} = keins. Multiplayer Stufe 4: player = Besitzer (0 = lokal)
static func record(player := 0) -> Dictionary:
	var node := site(player)
	if node == null:
		return {}
	var value: Variant = node.get("record")
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


## Das HQ-Gebäude (Eintrag aus building_interiors) oder null
static func hq_entry(player := 0) -> Variant:
	var node := site(player)
	if node == null:
		return null
	var entry: Variant = node.get("entry")
	if entry == null or not is_instance_valid(entry) or not is_instance_valid((entry as Object).get("body")):
		return null
	return entry


## Multiplayer Stufe 4 (2026-11-18): player 0 im Mehrspieler = das HQ IRGENDEINES Spielers (Weltregeln: Passanten, Etagen, Gewimmel,
## Keycard – A15), sonst das HQ dieses Spielers. Einzelspieler: wie bisher das eine HQ.
static func is_hq(entry: Variant, player := 0) -> bool:
	if player == 0 and not _net_sites.is_empty():
		return _net_is_any_hq(entry)
	return entry != null and is_instance_valid(entry) and entry == hq_entry(player)


static func has_upgrade(name: String, player := 0) -> bool:
	return (record(player).get("upgrades", []) as Array).has(name)


static func agent_count(player := 0) -> int:
	var rec := record(player)
	return int(rec.get("agents_out", 0)) + int(rec.get("agents_in", 0))


## Schlüssel der Karte im Profil (Kopf, ZUSTAND)
static func map_key(player := 0) -> String:
	var node := site(player)
	return str(node.get("map_key")) if node != null else ""


## Das Haus, in dem der Agent gerade steht (jede Etage und das Dach) – sonst null
static func building_of(agent) -> Variant:
	if agent == null or not is_instance_valid(agent) or not (agent is Node3D):
		return null
	var inside: Variant = CyberLabs.interiors()
	if inside == null:
		return null
	var entry: Variant = inside.building_of(agent)
	if entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body):
		return null
	return entry


## Steht der Agent in seinem HQ? (Multiplayer Stufe 4: im HQ seines Besitzers)
static func in_hq(agent) -> bool:
	var entry: Variant = building_of(agent)
	return entry != null and is_hq(entry, _owner(agent))


## Kennung des Hauses ("3F9A")
static func code_of(entry: Variant) -> String:
	return CyberLabs.code_of(entry)


# ==============================================================================
#  GRÜNDEN
# ==============================================================================

## Taugt dieses Haus als HQ? "" = ja (Eigentümer und Geld prüft site_problem)
static func building_problem(entry: Variant, player := 0) -> String:
	if entry == null or not is_instance_valid(entry) or not is_instance_valid(entry.body):
		return ERR_OUTSIDE
	if not _net_sites.is_empty():
		var why := _net_building_problem(entry, player)   # Multiplayer Stufe 4: eigenes HQ bzw. HQ eines anderen Spielers
		if why != "":
			return why
	if is_hq(entry):
		return ERR_IS_HQ
	if str(entry.faction) != "":
		var node := site()
		if node == null or bool(node.call("faction_supplied", str(entry.faction))):
			return ERR_FACTION
	return ""


## Eigentümer, die noch da sind: {"left": n, "floors": [Etagen mit Bewohnern], "checking": Etagen, die noch beziehen, "units": n}
static func owners_left(entry: Variant) -> Dictionary:
	var out := {"left": 0, "floors": [], "checking": 0, "units": 0}
	var node := site()
	if node == null or entry == null:
		return out
	var info: Variant = node.call("owners_of", entry)
	return info if info is Dictionary else out


## WER SIND DIE EIGENTÜMER (Nutzer 2026-10-25: „zeig mir wer die besitzer sind“): eine Zeile je Bewohner bzw. Missionsfigur mit
## Zutritt – {"person", "id" (Hex-Kennung wie im Scan-Fenster), "level" (Etage, -1 = Missionsfigur), "state" ("open" | "dead" |
## "persuaded"), "where" (Anzeige: "FLOOR 3", "ON BREAK", "MISSION")}. Offene zuerst, dann nach Etage.
static func owner_rows(entry: Variant) -> Array:
	var node := site()
	if node == null or entry == null:
		return []
	var rows: Variant = node.call("owner_rows", entry)
	return rows if rows is Array else []


## Haus, dessen Eigentümer gerade markiert sind (Figuren, Minikarte) – null = keins
static func marked_house() -> Variant:
	var node := site()
	if node == null:
		return null
	var house: Variant = node.get("marked")
	return house if house != null and is_instance_valid(house) and is_instance_valid(house.body) else null


## Text zum Eigentümer-Rest: "OWNERS LEFT: 3 · FLOORS 2, 5" ("" = keiner mehr)
static func owners_text(info: Dictionary) -> String:
	var left := int(info.get("left", 0))
	if left <= 0:
		return ""
	var floors := PackedStringArray()
	for level: Variant in info.get("floors", []):
		floors.append("G" if int(level) == 0 else str(level))
	var text := "%s: %d" % [ERR_OWNERS, left]
	if not floors.is_empty():
		text += " · FLOOR%s %s" % ["S" if floors.size() > 1 else "", ", ".join(floors)]
	return text


## Erst was am Agenten und am Spiel liegt, dann Ort und Haus, dann die Eigentümer, zuletzt das Geld. "" = Gründen geht.
static func site_problem(agent) -> String:
	var why := _agent_problem(agent)
	if why != "":
		return why
	var entry: Variant = building_of(agent)
	if entry == null:
		return ERR_OUTSIDE
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18): 0 im Einzelspieler
	if owner != 0:
		why = _net_site_problem(agent, entry, owner)   # Spiegel des Mitspielers / gesperrtes HQ (A15)
		if why != "":
			return "" if why == NET_OK else why
	why = building_problem(entry, owner)
	if why != "":
		return why
	if hq_entry(owner) != null:
		return ERR_HAVE_HQ
	var owners := owners_left(entry)
	if int(owners.get("left", 0)) > 0:
		return owners_text(owners)
	if int(owners.get("checking", 0)) > 0:
		return ERR_CHECKING
	if CyberLabs.credits(owner) < ESTABLISH_COST:
		return ERR_CREDITS
	return ""


## HQ HIER GRÜNDEN: "" = gegründet (gebucht, Radar steht, Keycards ausgegeben), sonst der Grund
static func establish(agent) -> String:
	var why := site_problem(agent)
	if why != "":
		return why
	var entry: Variant = building_of(agent)
	var rec := new_record(code_of(entry))
	why = _book(agent, "establish", ESTABLISH_COST, rec)
	if why != "":
		return why
	site(_owner(agent)).call("found", entry, rec)
	return ""


# ==============================================================================
#  AUSBAU, AGENTEN, WAFFENKAMMER
# ==============================================================================

## Versorgt? "" = Radar steht und Strom ist da; sonst RADAR DESTROYED / NO POWER
static func supply_problem(player := 0) -> String:
	var node := site(player)
	if node == null or hq_entry(player) == null:
		return ERR_NO_SITE
	return str(node.call("supply_problem"))


## Gemeinsamer Anfang aller Käufe im HQ: Agent, Profil, Mission, Ort, Versorgung
static func _in_hq_problem(agent, needs_supply := true) -> String:
	var why := _agent_problem(agent)
	if why != "":
		return why
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18): 0 im Einzelspieler
	if hq_entry(owner) == null:
		return ERR_NO_SITE
	if not in_hq(agent):
		return ERR_NOT_HQ
	if needs_supply:
		return supply_problem(owner)
	return ""


static func upgrade_problem(agent, name: String) -> String:
	if not UPGRADES.has(name):
		return ERR_CANT_COPY
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18)
	if hq_entry(owner) != null and has_upgrade(name, owner):
		return ERR_INSTALLED
	var why := _in_hq_problem(agent)
	if why != "":
		return why
	if CyberLabs.credits(owner) < int(UPGRADE_COST[name]):
		return ERR_CREDITS
	return ""


static func upgrade(agent, name: String) -> String:
	var why := upgrade_problem(agent, name)
	if why != "":
		return why
	var rec := record(_owner(agent))
	(rec["upgrades"] as Array).append(name)
	why = _book(agent, name, int(UPGRADE_COST[name]), rec)
	if why != "":
		return why
	site(_owner(agent)).call("apply_record", rec, name)
	return ""


static func agent_problem(agent, side: String) -> String:
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18)
	if hq_entry(owner) != null and agent_count(owner) >= AGENTS_MAX:
		return ERR_AGENTS_MAX
	var why := _in_hq_problem(agent)
	if why != "":
		return why
	if not (side in [SIDE_OUT, SIDE_IN]):
		return ERR_CANT_COPY
	if CyberLabs.credits(owner) < AGENT_COST:
		return ERR_CREDITS
	return ""


## HQ-AGENT KAUFEN, der draußen (SIDE_OUT) bzw. drinnen (SIDE_IN) patrouilliert
static func buy_agent(agent, side: String) -> String:
	var why := agent_problem(agent, side)
	if why != "":
		return why
	var rec := record(_owner(agent))
	var key := "agents_out" if side == SIDE_OUT else "agents_in"
	rec[key] = int(rec.get(key, 0)) + 1
	why = _book(agent, "agent_" + side, AGENT_COST, rec)
	if why != "":
		return why
	site(_owner(agent)).call("apply_record", rec, "agent_" + side)
	return ""


## Was das Replizieren dieser Waffe kostet (0 = geht nicht: Gürtelstück, Koffer, unbekannt)
static func replicate_price(weapon_id: String) -> int:
	if not Weapons.has(weapon_id) or not Inventory.in_grid(weapon_id):
		return 0
	var price := Shop.price(weapon_id)
	if price <= 0:
		return 0
	return maxi(roundi(float(price) * REPLICATE_SHARE / float(REPLICATE_ROUND)) * REPLICATE_ROUND, REPLICATE_MIN)


## Welche Waffen die Waffenkammer für diesen Agenten nachbaut: was er trägt (ohne Missionswaffen mit Tag) und was das Profil besitzt –
## in der Reihenfolge des Ladens (Shop.catalogue), ohne Gürtelstücke
static func replicable(agent) -> Array[String]:
	var wanted := {}
	if agent != null and is_instance_valid(agent):
		var tags: Dictionary = {}
		if (agent as Object).has_meta(TAG_META) and (agent as Object).get_meta(TAG_META) is Dictionary:
			tags = (agent as Object).get_meta(TAG_META)
		if agent.has_method("carried_weapons"):
			for id: String in agent.carried_weapons():
				if str(tags.get(id, "")) == "":
					wanted[id] = true
	if Profiles.enabled():
		var owned: Variant = CyberLabs.profile_for(_owner(agent)).get("owned", [])   # Multiplayer Stufe 4: Profil des Besitzers
		if owned is Array:
			for id: Variant in owned:
				wanted[str(id)] = true
	var out: Array[String] = []
	for id: String in Shop.catalogue():
		if wanted.has(id) and replicate_price(id) > 0:
			out.append(id)
	return out


static func replicate_problem(agent, weapon_id: String) -> String:
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18)
	if hq_entry(owner) != null and not has_upgrade("armory", owner):
		return ERR_NO_ARMORY
	var why := _in_hq_problem(agent)
	if why != "":
		return why
	if replicate_price(weapon_id) <= 0 or not replicable(agent).has(weapon_id):
		return ERR_CANT_COPY
	if CyberLabs.credits(owner) < replicate_price(weapon_id):
		return ERR_CREDITS
	return ""


## REPLIZIEREN: "" = gebaut – liegt im Inventar (passt es nicht oder trägt er die Art schon: als Zweitstück, sonst vor seinen Füßen,
## Rückgabe dann trotzdem ""; site meldet, wo es ist)
static func replicate(agent, weapon_id: String) -> String:
	var why := replicate_problem(agent, weapon_id)
	if why != "":
		return why
	why = _book(agent, "replicate:" + weapon_id, replicate_price(weapon_id), record(_owner(agent)))
	if why != "":
		return why
	site(_owner(agent)).call("hand_out", agent, weapon_id)
	return ""


static func repair_problem(agent) -> String:
	var why := _in_hq_problem(agent, false)
	if why != "":
		return why
	if not bool(record(_owner(agent)).get("radar_down", false)):
		return ERR_RADAR_OK
	if CyberLabs.credits(_owner(agent)) < RADAR_REPAIR_COST:
		return ERR_CREDITS
	return ""


static func repair_radar(agent) -> String:
	var why := repair_problem(agent)
	if why != "":
		return why
	var rec := record(_owner(agent))
	rec["radar_down"] = false
	why = _book(agent, "radar", RADAR_REPAIR_COST, rec)
	if why != "":
		return why
	site(_owner(agent)).call("apply_record", rec, "radar")
	return ""


# ==============================================================================
#  BUCHUNG (Kopf, GELD)
# ==============================================================================

## Wird in dieser Mission vorläufig gebucht (Kassenbuch) – sonst sofort im Profil?
static func pending_mode() -> bool:
	return CyberLabs.mission_open()


## Kosten buchen und den neuen Zustand mitschreiben. "" = gebucht.
static func _book(agent, what: String, cost: int, rec: Dictionary) -> String:
	var owner := _owner(agent)   # Multiplayer Stufe 4 (2026-11-18): 0 im Einzelspieler – alter Weg wörtlich
	if owner != 0:
		return _net_book(agent, owner, what, cost, rec)
	var key := map_key()
	if key == "":
		return ERR_NO_SITE
	if CyberLabs.mission_open():
		if not CyberLabs.add_hq(CyberLabs.profile_slot(agent), PART_PREFIX + what, cost, key):
			return ERR_MISSION_OVER
		CyberLabs.set_hq_state(key, rec)
		return ""
	return Profiles.buy_hq(Profiles.active(), key, rec, cost)


## Zustand ohne Kosten festhalten (Wache gefallen, Radar zerstört) – Mission: Schnappschuss im Kassenbuch, freies Spiel: Profil.
static func store(rec: Dictionary, player := 0) -> void:
	if player != 0:
		_net_store(rec, player)   # Multiplayer Stufe 4 (2026-11-18): beim Besitzer der Site
		return
	var key := map_key()
	if key == "" or not CyberLabs.has_profile():
		return
	if CyberLabs.mission_open():
		CyberLabs.set_hq_state(key, rec)
	elif not CyberLabs.mission_over():
		Profiles.save_hq(Profiles.active(), key, rec)


## Gespeicherter Zustand dieser Karte im aktiven Profil ({} = keins, kein Profil, Editor-Testlauf)
static func saved_record(key: String, player := 0) -> Dictionary:
	if key == "" or not Profiles.enabled():
		return {}
	if player != 0:
		return clean_record(Profiles.hq_record(CyberLabs.profile_for(player), key))   # Multiplayer Stufe 4: Wallet des Besitzers
	return clean_record(Profiles.hq_record(Profiles.active(), key))


## Agent lebt, steht, Profil wirkt, Mission läuft
static func _agent_problem(agent) -> String:
	if agent == null or not is_instance_valid(agent) or agent.get("is_dead") == true \
			or (agent.has_method("is_alive") and not agent.is_alive()) or agent.get("is_down") == true:
		return ERR_DOWN
	if not CyberLabs.has_profile(agent):
		return ERR_NO_PROFILE
	if CyberLabs.mission_over():
		return ERR_MISSION_OVER
	if CyberLabs.profile_slot(agent) < 0:
		return ERR_AGENT
	return ""


# ==============================================================================
#  MEHRSPIELER: EIN HQ JE SPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6, A7/A15)
# ==============================================================================
## Besitzer = owner_player des Agenten (CyberLabs.owner_of – 0 im Einzelspieler, dann läuft oben überall der alte Code wörtlich).
## SITES JE SPIELER: Jede Site (player_hq_site.gd) meldet sich mit ihrem Spieler an (register_site(node, player)); site(player)
## liefert sie, site() bzw. site(0) die lokale. Der HOST hat eine Site je Spieler (die eigene + je Mitspieler eine ohne Fenster) und
## rechnet Radar, Wachen und Eindringlinge für alle; der MITSPIELER hat nur den SPIEGEL seiner eigenen (Nachricht "hq" vom Host).
## Geprüft wird gegen das Profil des Besitzers (CyberLabs.profile_for/credits(owner) – beim Host die Kopie seiner Wallet), gebucht beim
## Besitzer: freies Spiel net_wallets.book(owner, {"k": "hq", "key", "record", "cost"}) (cost 0 = save_hq), in einer Mission das
## Kassenbuch mit "player". A15: Beansprucht ein Mitspieler laut Profil dasselbe Haus wie ein anderer Spieler, gilt das des Hosts
## (bzw. des früheren); seine Site bleibt dann offline (ERR_OFFLINE), sein Profil unberührt. Keycard = alle Agenten + Gefolge des TEAMS.

const ERR_TAKEN := "HQ OF PLAYER %d"
const ERR_OFFLINE := "YOUR HQ BUILDING IS TAKEN – HQ OFFLINE THIS GAME"
## Spiegel des Mitspielers: der Host hat das Gründen hier schon geprüft und erlaubt (site_problem gibt dann "" zurück)
const NET_OK := "OK"

## Spieler -> instance_id seiner Site (nur im Mehrspieler gefüllt; ein statischer Verweis hielte Knoten über den Szenenwechsel)
static var _net_sites := {}


static func _net_register(node: Node, player: int) -> void:
	if node == null:
		_net_sites.erase(player)
		return
	_net_sites[player] = node.get_instance_id()


## Site eines Spielers, solange sie im Baum hängt – sonst null (und der Eintrag fällt weg)
static func _net_site(player: int) -> Node:
	if not _net_sites.has(player):
		return null
	var node: Object = instance_from_id(int(_net_sites[player]))
	if node == null or not (node is Node) or not (node as Node).is_inside_tree():
		_net_sites.erase(player)
		return null
	return node as Node


## Besitzer des Agenten im Mehrspieler (owner_player), 0 im Einzelspieler
static func _owner(agent) -> int:
	return CyberLabs.owner_of(agent)


## Lokaler Spieler im Mehrspieler (Squads.LOCAL_PLAYER), 0 im Einzelspieler – für Fenster und Anzeigen
static func me() -> int:
	return Squads.LOCAL_PLAYER if CyberLabs.net_wallets() != null else 0


## Ist dieses Haus das HQ irgendeines Spielers?
static func _net_is_any_hq(entry: Variant) -> bool:
	if entry == null or not is_instance_valid(entry):
		return false
	for p: Variant in _net_sites.keys():
		var node := _net_site(int(p))
		if node != null and node.get("entry") == entry:
			return true
	return false


## Haus taugt nicht: eigenes HQ (THIS IS YOUR HQ) bzw. HQ eines anderen Spielers (HQ OF PLAYER n); "" = kein HQ
static func _net_building_problem(entry: Variant, player: int) -> String:
	for p: Variant in _net_sites.keys():
		var node := _net_site(int(p))
		if node == null or node.get("entry") != entry:
			continue
		if int(p) == (player if player != 0 else Squads.LOCAL_PLAYER):
			return ERR_IS_HQ
		return ERR_TAKEN % int(p)
	return ""


## Gründen im Mehrspieler: Site fehlt/offline (A15) – beim Mitspieler entscheidet der Host (Spiegel "est": dessen Grund für genau
## dieses Haus; NET_OK = erlaubt). "" = weiter mit den gewöhnlichen Prüfungen.
static func _net_site_problem(_agent, entry: Variant, owner: int) -> String:
	var node := site(owner)
	if node == null:
		return ERR_NO_SITE
	if node.get("net_taken") == true:
		return ERR_OFFLINE
	if int(node.get("net_role")) != 2:
		return ""
	var est: Variant = node.get("net_est")
	if not (est is Dictionary) or str((est as Dictionary).get("code", "")) != code_of(entry):
		return ERR_CHECKING
	var why := str((est as Dictionary).get("why", ERR_CHECKING))
	return NET_OK if why == "" else why


## Kosten beim Besitzer buchen (Mission: Kassenbuch mit "player"; freies Spiel: Buchung "hq"). "" = gebucht bzw. geschickt.
static func _net_book(agent, owner: int, what: String, cost: int, rec: Dictionary) -> String:
	var key := map_key(owner)
	if key == "":
		return ERR_NO_SITE
	if CyberLabs.mission_open():
		if not CyberLabs.add_hq(CyberLabs.profile_slot(agent), PART_PREFIX + what, cost, key, owner):
			return ERR_MISSION_OVER
		CyberLabs.set_hq_state(key, rec, owner)
		return ""
	var w: Object = CyberLabs.net_wallets()
	if w == null or not w.has_method("book"):
		return ERR_NO_PROFILE
	var res: Variant = w.call("book", owner, {"k": "hq", "key": key, "record": rec.duplicate(true), "cost": cost})
	if res is Dictionary and not bool((res as Dictionary).get("ok", false)):
		var why := str((res as Dictionary).get("why", ""))
		return why if why != "" else ERR_SAVE
	return ""


## Zustand ohne Kosten beim Besitzer festhalten (Wache gefallen, Radar zerstört, HQ verloren). Nie beim Mitspieler (nur Spiegel).
static func _net_store(rec: Dictionary, player: int) -> void:
	var key := map_key(player)
	var w: Object = CyberLabs.net_wallets()
	if key == "" or w == null or CyberLabs.profile_for(player).is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.current_scene != null and tree.current_scene.get("net_client") == true:
		return
	if CyberLabs.mission_open():
		CyberLabs.set_hq_state(key, rec, player)
	elif not CyberLabs.mission_over() and w.has_method("book"):
		w.call("book", player, {"k": "hq", "key": key, "record": rec.duplicate(true), "cost": 0})


## Befehl HQ (verbs_agent._hq, Host): what = establish | upgrade | agent | replicate | repair | mark, arg = Ausbau/Seite/Waffe bzw.
## "open" (Fenster des Mitspielers offen: der Host bezieht die Etagen und schickt den Gründen-Spiegel). Danach bekommt ein
## Mitspieler-Besitzer seinen Spiegel samt Ergebnis ("last"). {"ok", "why"}.
static func net_command(agent, what: String, arg: String) -> Dictionary:
	var why := ""
	match what:
		"establish":
			why = establish(agent)
		"upgrade":
			why = upgrade(agent, arg)
		"agent":
			why = buy_agent(agent, arg)
		"replicate":
			why = replicate(agent, arg)
		"repair":
			why = repair_radar(agent)
		"mark":
			var node := site(_owner(agent))
			if node != null and node.has_method("net_window_ping"):
				node.call("net_window_ping", agent)
			return {"ok": true, "why": ""}
		_:
			why = ERR_CANT_COPY
	var owner := _owner(agent)
	if owner != 0 and owner != Squads.LOCAL_PLAYER:
		var node := site(owner)
		if node != null and node.has_method("net_send"):
			node.call("net_send", {"what": what, "arg": arg, "why": why})
	return {"ok": why == "", "why": why}
