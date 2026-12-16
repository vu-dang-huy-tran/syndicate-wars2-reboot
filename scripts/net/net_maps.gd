extends RefCounted
## net_maps.gd – KARTENKATALOG DER LOBBY (Multiplayer Stufe 4, 2026-11-18; Vertrag scratchpad mp4/VERTRAG.md 2.6, A1/A2).
##
## Welche Karten der Host in der Lobby wählen kann und wie ein Eintrag aussieht. Nur statische Funktionen, kein Knoten,
## keine Klasse (kein class_name). Geladen NUR per load() aus net_lobby.gd und net_session.gd – der Einzelspieler lädt dieses
## Skript nie (E1).
##
## Eintrag (genau wie lobby.map, Vertrag 2.2):
##   {"key": "free_roam" | Missionsschlüssel, "path": "res://missions/….json", "kind": "free" | "mission" | "mp" (E1),
##    "title": Titel der Datei, "size": "7 × 7" | "" (nur Rasterstädte), "faction": "" (FREE ROAM: jeder wählt) | feste
##    Fraktion der Mission (MissionData.player_faction_of), "campaign": "" | Kampagne, "order": Platz in der Kampagne (1 …,
##    0 = keine; ZUSATZ für die Liste), "desc": eine Zeile ≤ 120 Zeichen, "sum": MD5 der Datei,
##    "modes": ["coop", "versus"] (FREE ROAM) | ["coop"] (Missionen – VERSUS-Karten kommen mit V4)}
##
## KOSTEN: list_for_host liest die Missionsliste EINMAL (MissionData.list_missions parst jede Datei) und baut die Ketten daraus
## selbst – dieselbe Auswahl und Reihenfolge wie Profiles.campaign_missions/single_missions, die jede für sich wieder ALLE
## Dateien parsen würden (dreimal so teuer). "size" steht in der Liste nur bei FREE ROAM; entry_for (gewählte Karte) liest die
## Datei selbst und füllt alles. "desc" = erster Satz des Briefing-Texts – das ist summary.text (BriefingData.summary nimmt
## genau data.briefing), ohne die teure Zusammenfassung (Lagekarte, Akten) zu rechnen.
##
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 6.3: VERSUS-KARTEN – jede Datei in res://missions/mp/ und
## user://missions/mp/ (user:// überschreibt res:// mit gleichem Namen) im Format sw2-mission MIT mp.modes ist ein Eintrag
## kind "mp", modes ["versus"], faction "" (jeder wählt, wie FREE ROAM), title aus der Datei, desc = erster Satz des briefing.
## mp.modes wird hier selbst als Dictionary gelesen – OHNE mp_layer.gd (A22: das lädt nur der Versus-Zweig). Reihenfolge der
## Liste: FREE ROAM, dann die Versus-Karten (nach Titel), dann Kampagnen und Einzelmissionen. FREE ROAM bleibt ["coop", "versus"]
## (Versus dort = OPEN CITY). MissionData.list_missions liest nur die oberste Ebene von missions/ – Versus-Karten erscheinen nie
## im Einzelspieler-Menü (Invariante E8).
##
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 3.4: jeder Eintrag trägt dazu "sides" (Basenzahl; FREE ROAM
## 2, Missionen 0), "ffa" (bool), "supports" (Aufteilungen, MpLayer.supports; FREE ROAM ["1v1", "2v2", "1v2", "1v3"]),
## "players_max" (belegte Plätze höchstens; FREE ROAM und Missionen 4) und "city" (mp.defaults.city – TYCHO "off" –, FREE ROAM und
## Missionen "full"; die Spalte der Leistungsampel rechnet MpTuning.city_column). Für Versus-Karten liest net_maps.gd dafür
## mp_layer.gd per load() (Vertrag e2 1.4 – ersetzt A22 für diese eine Stelle); fehlt es, zählt ein roher Rückfall die Basen.
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.3/5.6/7.6: jeder Eintrag trägt dazu "requires": Array (Versus-Karten aus
## mp.requires über MpLayer.requires, z. B. SANCTUM ISLAND ["factions_neutral"]; sonst []). Die Kartenzeile der Lobby baut die Sitzung
## aus "sides" und "supports" (Reihenfolge MpLayer.SPLITS: 1V1 · 2V2 · 1V2 · 1V3 · FFA3 · FFA4 · 1V1V2), dazu "requires" und "city".
##
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md E2/S5: DIE KARTE BRINGT DEN MODUS MIT. Eine Datei in missions/mp/ mit
## mp.modes ["onslaught"] ist ein Eintrag kind "mp" mit "rule": "onslaught", "modes": ["coop"] (Koop 1–4 gegen die Wellen, solo = ein
## Spieler), "sides": 1, "supports": [], "players_max" aus mp.players.max, "city": "off" und "ons" = Skizzendaten für die Lobby
## {"rally": [x, z], "gates": [[x, z] …], "crates": [[x, z] …]} (aus mp.onslaught, Welt-x/z auf 0,1 m gerundet). mp_layer.gd liest
## diese Einträge NICHT (es kennt nur Versus-Basen). list_for_host stellt sie direkt hinter FREE ROAM (vor die Versus-Karten);
## onslaught_default() = DROP YARD (user:// vor res://), sonst die erste Onslaught-Karte, sonst {}. Die Kampagnen-Missionsliste sieht
## missions/mp/ weiterhin nie (Invariante E8).

const MissionData = preload("res://scripts/mission/mission_data.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")

const KIND_FREE := "free"
const KIND_MISSION := "mission"
const KIND_MP := "mp"                                   # Versus 0.9 (E1) (2026-11-22): Versus-Karte (missions/mp/)
const MP_DIRS := ["res://missions/mp/", "user://missions/mp/"]   # Reihenfolge: user:// überschreibt res://
const MP_DEFAULT_KEY := "tycho_duel"                    # Versus-Vorgabe der Lobby (ModeVersus auf einer Koop-Mission)
const FREE_KEY := "free_roam"
const FREE_TITLE := "FREE ROAM"
const FREE_DESC := "Destroy the militia barracks. Jobs, HQ and shops are on."
const DESC_MAX := 120
const MODE_COOP := "coop"
const MODE_VERSUS := "versus"
# PARTEIEN + GEFUEHL (E2) (2026-11-23): Felder der Aufstellung je Eintrag (3.4)
const MP_LAYER_PATH := "res://scripts/net/mp_layer.gd"   # nur per load() (Vertrag e2 1.4)
const SEATS_MAX := 4                                     # Plätze der Lobby (wie net_session.MAX_PLAYERS)
const FREE_SUPPORTS := ["1v1", "2v2", "1v2", "1v3"]      # FREE ROAM als OPEN CITY: zwei Seiten, bis 4 Plätze
const TWO_SIDE_SPLITS := {"1v1": 2, "2v2": 4, "1v2": 3, "1v3": 4}   # Rückfall ohne mp_layer.gd: Aufteilung → Plätze
const CITY_FULL := "full"
# ONSLAUGHT (2026-11-24), Vertrag S5: Wellenmodus-Karten (mp.modes ["onslaught"])
const RULE_ONSLAUGHT := "onslaught"                      # Wert von mp.modes und Eintrag/START "rule" (Text, nicht Modes.ONSLAUGHT)
const ONS_DEFAULT_KEY := "drop_yard"                     # Vorgabe des Menü-Chips PLAY ONSLAUGHT (DROP YARD)
const CITY_OFF := "off"                                  # E10: die Wellen sind die einzigen Gegner
const ONS_SKETCH_MAX := 16                               # Tore/Kistenpunkte je Liste in der Skizze höchstens


## Karten für den Host (A1): FREE ROAM zuerst, dann je Kampagne (PlayerFaction.CAMPAIGN_KEYS) die Missionen, die das Profil
## des HOSTS freigeschaltet hat (Profiles.is_unlocked), in Kettenreihenfolge, dann alle Einzelmissionen (Kampagne leer, auch
## Editor-Missionen aus user://missions). Kaputte Dateien fehlen. Ohne Profil: nur FREE ROAM und die Einzelmissionen.
static func list_for_host(profile: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var free_entry := entry_for(MissionData.free_roam_path())
	if not free_entry.is_empty():
		out.append(free_entry)
	# Versus 0.9 (E1) (2026-11-22): Versus-Karten direkt nach FREE ROAM. ONSLAUGHT (2026-11-24): die Onslaught-Karten davor (eigener
	# Abschnitt der Kartenwahl vor VERSUS MAPS) – die Reihenfolge der übrigen Einträge bleibt
	var mps := mp_entries()
	for e: Dictionary in mps:
		if is_onslaught(e):
			out.append(e)
	for e: Dictionary in mps:
		if not is_onslaught(e):
			out.append(e)
	var all: Array[Dictionary] = []
	for info: Dictionary in MissionData.list_missions():
		if not info.has("error"):
			all.append(info)
	if not profile.is_empty():
		for campaign: String in PlayerFaction.CAMPAIGN_KEYS:
			var chain := _chain(all, campaign)
			for i in chain.size():
				if Profiles.is_unlocked(profile, campaign, i, chain):
					var e := _list_entry(chain[i])
					if not e.is_empty():
						out.append(e)
	# Einzelmissionen in der Reihenfolge von list_missions (nach Titel) – wie Profiles.single_missions
	for info: Dictionary in all:
		if str(info.get("campaign", "")) == "":
			var e := _list_entry(info)
			if not e.is_empty():
				out.append(e)
	return out


## MENUE-MIX (2026-11-24), Nutzer „Lobby sofort“: entry_for je Pfad zwischenspeichern (gültig solange die Änderungszeit gleich
## ist) – die Lobby las sonst bei jedem Öffnen alle 40+ Missionsdateien samt md5 (≈ 0,5 s Standbild). Engine-Meta übersteht
## das Entladen dieses per load() geholten Skripts. Rückgabe immer eine Kopie.
const ENTRY_CACHE_META := "sw2_net_map_entry_cache"


static func entry_for(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var mt := FileAccess.get_modified_time(path)
	var cache: Dictionary = Engine.get_meta(ENTRY_CACHE_META, {})
	var hit: Variant = cache.get(path)
	if hit is Array and (hit as Array).size() == 2 and int(hit[0]) == mt:
		return (hit[1] as Dictionary).duplicate(true)
	var e := _entry_for_file(path)
	cache[path] = [mt, e.duplicate(true)]
	Engine.set_meta(ENTRY_CACHE_META, cache)
	return e


## Ein vollständiger Eintrag für eine Datei (Prüfung beim Mitspieler, set_map/START beim Host); {} = fehlt, kein Missionsformat
## oder kaputt. Liest die Datei roh (keine Normalisierung, keine Nebenwirkung, keine Meldung des JSON-Parsers).
static func _entry_for_file(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return {}
	var data: Dictionary = json.data
	if str(data.get("format", "")) != MissionData.FORMAT:
		return {}
	var size := ""
	var city: Variant = data.get("city")
	if city is Dictionary:
		var n := int((city as Dictionary).get("size_blocks", 0)) if typeof((city as Dictionary).get("size_blocks", 0)) in [TYPE_INT, TYPE_FLOAT] else 0
		if n > 0:
			size = "%d × %d" % [n, n]
	var is_free := path == MissionData.FREE_ROAM_PATH or MissionData.is_free_roam(data)
	if is_free:
		return _with_sides({"key": FREE_KEY, "path": path, "kind": KIND_FREE, "title": str(data.get("title", FREE_TITLE)),
			"size": size, "faction": "", "campaign": "", "order": 0, "desc": FREE_DESC, "sum": FileAccess.get_md5(path),
			"modes": [MODE_COOP, MODE_VERSUS]}, 2, false, FREE_SUPPORTS.duplicate(), SEATS_MAX, CITY_FULL)
	if _is_mp(data):
		return _mp_entry(path, data, size)   # Versus 0.9 (E1) (2026-11-22): Versus-Karte
	var campaign := PlayerFaction.sanitize_campaign(data.get("campaign", MissionData.CAMPAIGN_NONE))
	var order := int(data.get("campaign_order", 1)) if typeof(data.get("campaign_order", 1)) in [TYPE_INT, TYPE_FLOAT] else 1
	return _mission_sides({"key": Profiles.mission_key(path), "path": path, "kind": KIND_MISSION,
		"title": str(data.get("title", path.get_file().get_basename())), "size": size,
		"faction": _faction_of(campaign, data.get("player_faction", PlayerFaction.DEFAULT)), "campaign": campaign,
		"order": order if campaign != "" else 0, "desc": first_sentence(str(data.get("briefing", ""))),
		"sum": FileAccess.get_md5(path), "modes": [MODE_COOP]})


## Versus 0.9 (E1) (2026-11-22): alle Versus-Karten (res://missions/mp/, user://missions/mp/ – gleicher Dateiname: user://
## gewinnt), nur Format sw2-mission mit mp.modes, nach Titel (dann Schlüssel). Kaputte Dateien fehlen. Liest jede Datei einmal.
static func mp_entries() -> Array[Dictionary]:
	var found := {}
	for dir_path: String in MP_DIRS:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".json"):
				continue
			var e := entry_for(dir_path + file_name)
			if not e.is_empty() and str(e.get("kind", "")) == KIND_MP:
				found[file_name] = e   # eine kaputte user://-Fassung überschreibt nichts – dann bleibt die res://-Fassung
	var out: Array[Dictionary] = []
	for key: Variant in found.keys():
		out.append(found[key])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.get("title", "")) != str(b.get("title", "")):
			return str(a.get("title", "")) < str(b.get("title", ""))
		return str(a.get("key", "")) < str(b.get("key", "")))
	return out


## Versus 0.9 (E1) (2026-11-22): Versus-Vorgabe der Lobby (TYCHO DUEL, user:// vor res://) oder {} – dann nimmt die Sitzung FREE ROAM
static func versus_default() -> Dictionary:
	for i in range(MP_DIRS.size() - 1, -1, -1):
		var e := entry_for(str(MP_DIRS[i]) + MP_DEFAULT_KEY + ".json")
		if not e.is_empty() and str(e.get("kind", "")) == KIND_MP and not is_onslaught(e):
			return e
	return {}


## ONSLAUGHT (2026-11-24), Vertrag S5: Vorgabe des Wellenmodus – DROP YARD (user:// vor res://), sonst die erste Onslaught-Karte der
## Liste (nach Titel), sonst {} (der Menü-Chip zeigt dann einen Hinweis)
static func onslaught_default() -> Dictionary:
	for i in range(MP_DIRS.size() - 1, -1, -1):
		var e := entry_for(str(MP_DIRS[i]) + ONS_DEFAULT_KEY + ".json")
		if is_onslaught(e):
			return e
	for e: Dictionary in mp_entries():
		if is_onslaught(e):
			return e
	return {}


## ONSLAUGHT (2026-11-24): trägt der Eintrag den Wellenmodus (Karte mit mp.modes ["onslaught"])?
static func is_onslaught(entry: Dictionary) -> bool:
	return str(entry.get("kind", "")) == KIND_MP and str(entry.get("rule", "")) == RULE_ONSLAUGHT


## Erster Satz eines Texts, höchstens DESC_MAX Zeichen (sonst am letzten Wortende davor gekürzt, mit „…“); "" bleibt ""
static func first_sentence(text: String) -> String:
	var t := text.strip_edges().replace("\n", " ").replace("\r", " ")
	while t.contains("  "):
		t = t.replace("  ", " ")
	if t == "":
		return ""
	var cut := -1
	for mark: String in [". ", "! ", "? "]:
		var at := t.find(mark)
		if at >= 0 and (cut < 0 or at < cut):
			cut = at
	if cut >= 0:
		t = t.substr(0, cut + 1)
	if t.length() <= DESC_MAX:
		return t
	var short := t.substr(0, DESC_MAX - 1)
	var space := short.rfind(" ")
	if space > DESC_MAX / 2:
		short = short.substr(0, space)
	return short.strip_edges() + "…"


# ==============================================================================
#  INTERN
# ==============================================================================

## Kette einer Kampagne aus der schon gelesenen Liste – Auswahl und Sortierung WÖRTLICH wie Profiles.campaign_missions
## (campaign_order, dann Titel, dann Schlüssel)
static func _chain(all: Array[Dictionary], campaign: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if campaign == "":
		return out
	for entry: Dictionary in all:
		if str(entry.get("campaign", "")) == campaign:
			out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("campaign_order", 1)) != int(b.get("campaign_order", 1)):
			return int(a.get("campaign_order", 1)) < int(b.get("campaign_order", 1))
		if str(a.get("title", "")) != str(b.get("title", "")):
			return str(a.get("title", "")) < str(b.get("title", ""))
		return str(a.get("key", "")) < str(b.get("key", "")))
	return out


## Listeneintrag aus einem Eintrag von MissionData.list_missions (schon normalisiert gelesen): ohne erneutes Parsen; nur die
## Prüfsumme liest die Datei (MD5). size bleibt leer – die gewählte Karte füllt entry_for.
static func _list_entry(info: Dictionary) -> Dictionary:
	var path := str(info.get("path", ""))
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var campaign := PlayerFaction.sanitize_campaign(info.get("campaign", MissionData.CAMPAIGN_NONE))
	return _mission_sides({"key": str(info.get("key", Profiles.mission_key(path))), "path": path, "kind": KIND_MISSION,
		"title": str(info.get("title", path.get_file().get_basename())), "size": "",
		"faction": _faction_of(campaign, info.get("player_faction", PlayerFaction.DEFAULT)), "campaign": campaign,
		"order": int(info.get("campaign_order", 1)) if campaign != "" else 0,
		"desc": first_sentence(str(info.get("briefing", ""))), "sum": FileAccess.get_md5(path), "modes": [MODE_COOP]})


## Versus 0.9 (E1) (2026-11-22): Versus-Karte = roh gelesene Mission mit "mp" als Dictionary und darin "modes" als Array
## (A22: ohne mp_layer.gd – dessen genaue Prüfung macht main im Versus-Zweig)
static func _is_mp(data: Dictionary) -> bool:
	var mp: Variant = data.get("mp")
	return mp is Dictionary and (mp as Dictionary).get("modes") is Array


## Versus 0.9 (E1) (2026-11-22): Eintrag einer Versus-Karte (Felder wie jeder Eintrag, kind "mp", nur VERSUS). PARTEIEN + GEFUEHL
## (E2) (2026-11-23): dazu Basen, ffa, Aufteilungen und Plätze aus MpLayer (per load()), Stadtstufe aus mp.defaults.city
static func _mp_entry(path: String, data: Dictionary, size: String) -> Dictionary:
	if _is_ons_data(data):
		return _ons_entry(path, data, size)   # ONSLAUGHT (2026-11-24): Wellenmodus-Karte (ohne mp_layer.gd)
	var e := {"key": Profiles.mission_key(path), "path": path, "kind": KIND_MP,
		"title": str(data.get("title", path.get_file().get_basename())), "size": size, "faction": "", "campaign": "",
		"order": 0, "desc": first_sentence(str(data.get("briefing", ""))), "sum": FileAccess.get_md5(path),
		"modes": [MODE_VERSUS]}
	var mp: Dictionary = data["mp"]
	var city := CITY_FULL
	var defaults: Variant = mp.get("defaults")
	if defaults is Dictionary and typeof((defaults as Dictionary).get("city")) == TYPE_STRING:
		city = str((defaults as Dictionary)["city"])
	var layer: Variant = load(MP_LAYER_PATH) if ResourceLoader.exists(MP_LAYER_PATH) else null
	if layer is Script:
		var script: Script = layer
		var most: Variant = script.call("players", data)
		var sup: Variant = script.call("supports", data)
		var top := (most as Vector2i).y if most is Vector2i else 2
		var req: Variant = script.call("requires", data)   # E4a (2026-11-23): Anforderungen der Karte (5.3)
		e["requires"] = req if req is Array else []
		return _with_sides(e, int(script.call("base_count", data)), script.call("ffa", data) == true,
			sup if sup is Array else [], mini(top, SEATS_MAX), city)
	e["requires"] = _raw_requires(mp)   # E4a (2026-11-23): Rückfall ohne mp_layer.gd
	# Rückfall ohne mp_layer.gd: Basen (v2) bzw. Plätze (v1) roh gezählt, nur Zwei-Team-Aufteilungen bis players.max
	var bases: Variant = mp.get("bases", mp.get("slots", []))
	var n := (bases as Array).size() if bases is Array else 0
	var most_raw := 2
	var pl: Variant = mp.get("players")
	if pl is Dictionary and typeof((pl as Dictionary).get("max")) in [TYPE_INT, TYPE_FLOAT]:
		most_raw = mini(int((pl as Dictionary)["max"]), SEATS_MAX)
	var supports: Array = []
	if n >= 2:
		for key: String in ["1v1", "2v2", "1v2", "1v3"]:
			if int(TWO_SIDE_SPLITS[key]) <= most_raw:
				supports.append(key)
	return _with_sides(e, n, false, supports, most_raw, city)


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Felder der Aufstellung an einen Eintrag hängen (3.4). E4a (2026-11-23): "requires" ([] wenn
## der Eintrag keine Anforderungen trägt – FREE ROAM, Missionen)
static func _with_sides(e: Dictionary, sides: int, ffa: bool, supports: Array, players_max: int, city: String) -> Dictionary:
	e["sides"] = sides
	e["ffa"] = ffa
	e["supports"] = supports
	e["players_max"] = clampi(players_max, 1, SEATS_MAX)
	e["city"] = city
	if not (e.get("requires") is Array):
		e["requires"] = []
	return e


## E4a (2026-11-23): mp.requires roh (ohne mp_layer.gd) – nur Texte, klein, ohne Doppel, höchstens 8
static func _raw_requires(mp: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = mp.get("requires")
	if raw is Array:
		for v: Variant in (raw as Array):
			if out.size() >= 8:
				break
			if v is String or v is StringName:
				var key := str(v).strip_edges().to_lower()
				if key != "" and key.length() <= 32 and not out.has(key):
					out.append(key)
	return out


## ONSLAUGHT (2026-11-24), Vertrag E2/S5: mp.modes enthält "onslaught" (roh gelesen, ohne mp_layer.gd)
static func _is_ons_data(data: Dictionary) -> bool:
	var mp: Variant = data.get("mp")
	if not (mp is Dictionary):
		return false
	var modes: Variant = (mp as Dictionary).get("modes")
	if not (modes is Array):
		return false
	for v: Variant in (modes as Array):
		if str(v) == RULE_ONSLAUGHT:
			return true
	return false


## ONSLAUGHT (2026-11-24), Vertrag S5: Eintrag einer Onslaught-Karte – kind "mp", rule "onslaught", nur CO-OP (1–4 Spieler gegen die
## Wellen), eine Seite, keine Aufteilung, Plätze aus mp.players.max, Stadt OFF (E10), dazu die Skizzendaten "ons"
static func _ons_entry(path: String, data: Dictionary, size: String) -> Dictionary:
	var mp: Dictionary = data["mp"]
	var most := SEATS_MAX
	var pl: Variant = mp.get("players")
	if pl is Dictionary and typeof((pl as Dictionary).get("max")) in [TYPE_INT, TYPE_FLOAT]:
		most = int((pl as Dictionary)["max"])
	var e := {"key": Profiles.mission_key(path), "path": path, "kind": KIND_MP, "rule": RULE_ONSLAUGHT,
		"title": str(data.get("title", path.get_file().get_basename())), "size": size, "faction": "", "campaign": "",
		"order": 0, "desc": first_sentence(str(data.get("briefing", ""))), "sum": FileAccess.get_md5(path),
		"modes": [MODE_COOP], "requires": [], "ons": _ons_sketch(mp.get("onslaught"))}
	return _with_sides(e, 1, false, [], most, CITY_OFF)


## ONSLAUGHT (2026-11-24), Vertrag S5: Skizzendaten aus mp.onslaught (S1) – rally [x, z], gates/crates als [[x, z] …] (Punkte als
## Dictionary mit "pos" [x, y, z] oder roh [x, y, z]); fehlt etwas, bleibt die Liste leer bzw. rally (0|0)
static func _ons_sketch(raw: Variant) -> Dictionary:
	var out := {"rally": [0.0, 0.0], "gates": [], "crates": []}
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw
	var rally := _xz(d.get("rally"))
	if rally.size() == 2:
		out["rally"] = rally
	for key: String in ["gates", "crates"]:
		var list: Variant = d.get(key)
		if not (list is Array):
			continue
		var points: Array = out[key]
		for item: Variant in (list as Array):
			if points.size() >= ONS_SKETCH_MAX:
				break
			var p := _xz((item as Dictionary).get("pos") if item is Dictionary else item)
			if p.size() == 2:
				points.append(p)
	return out


## ONSLAUGHT (2026-11-24): Welt-x/z eines Punkts [x, y, z] (bzw. [x, z]) auf 0,1 m gerundet; [] = kein Punkt
static func _xz(v: Variant) -> Array:
	if not (v is Array):
		return []
	var a: Array = v
	if a.size() < 2:
		return []
	var x: Variant = a[0]
	var z: Variant = a[2] if a.size() >= 3 else a[1]
	if not (typeof(x) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(z) in [TYPE_INT, TYPE_FLOAT]):
		return []
	if not is_finite(float(x)) or not is_finite(float(z)):
		return []
	return [snappedf(float(x), 0.1), snappedf(float(z), 0.1)]


## PARTEIEN + GEFUEHL (E2): Koop-Mission – keine Basen, keine Aufteilung (nur CO-OP), bis 4 Plätze, volle Stadt
static func _mission_sides(e: Dictionary) -> Dictionary:
	return _with_sides(e, 0, false, [], SEATS_MAX, CITY_FULL)


## Wie MissionData.player_faction_of: eine Kampagnenmission spielt die Fraktion ihrer Kampagne, sonst die der Datei
static func _faction_of(campaign: String, player_faction: Variant) -> String:
	if campaign != "":
		return PlayerFaction.campaign_faction(campaign)
	return PlayerFaction.sanitize(player_faction)
